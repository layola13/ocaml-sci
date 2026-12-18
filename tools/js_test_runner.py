#!/usr/bin/env python3
"""JS @test differential runner for ocaml-sci.

Runs every .sa file in the sci tests suite through both ocaml-sci
@test paths and byte-compares stdout + exit code:

  interp:  sa test <file.sa>
  js:      sa build-js --test <file.sa> -o prog.mjs && node prog.mjs

The JS harness (Emit_js ~test_mode) mirrors interp do_test: sig
order, module state persists across tests in one process, test
stdout/stderr discarded, pass/fail/panic classification with
should_panic inversion and ignored skipping, identical
"test NAME ... ok|FAILED" lines and "P passed; F failed; S skipped"
summary, exit 0 iff no failures.  Disclosed divergence: raw fd
writes in a test body bypass the JS stdout patch (interp discards
its print callbacks; raw fd writes reach the real fd on both sides
in the interpreter too, but only the JS side patches process.stdout).

Classification per case:
  ok              both sides ran, stdout bytes and exit code agree
                  (includes agreed failures: exit 1 with FAILED lines)
  no_tests        both sides report 0 passed; 0 failed; 0 skipped
  diff_mismatch   both sides ran, stdout or exit code disagree
  emit_fail       build-js rejected a program the interpreter tests
  check_reject    load/verify rejected the program (shared front
                  end, so both sides reject identically; not run)
  interp_timeout / js_timeout / both_timeout

Nondeterministic tests (wall clock, randomness, bound ports, pids,
filesystem state shared across the two runs) can legitimately land
in diff_mismatch / *_timeout; those are classified by hand from the
JSONL record.  stdin is closed for both sides, cwd is a fresh temp
dir per side, TZ=UTC.  Timeout kills the whole process group so
node-spawned python3 supervisors cannot survive holding ports.

Exit code is 1 when any diff_mismatch or emit_fail is present.

Examples:
  python3 tools/js_test_runner.py --sci-root ../sci --jobs 4 \
      --out /tmp/js-test.jsonl --summary /tmp/js-test-summary.json
  python3 tools/js_test_runner.py --sci-root ../sci --only panic_macro
"""

import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

SUMMARY_RE = re.compile(rb"(\d+) passed; (\d+) failed; (\d+) skipped\n?$")


def collect(sci_root):
    base = os.path.join(sci_root, "tests")
    found = []
    for dirpath, _dirnames, filenames in os.walk(base):
        for name in filenames:
            if name.endswith(".sa"):
                found.append(os.path.join(dirpath, name))
    return [("tests", os.path.relpath(p, sci_root), p) for p in sorted(found)]


def run_cmd(argv, timeout, env=None, cwd=None):
    p = subprocess.Popen(argv, stdout=subprocess.PIPE,
                         stderr=subprocess.PIPE, env=env, cwd=cwd,
                         stdin=subprocess.DEVNULL, start_new_session=True)
    try:
        out, err = p.communicate(timeout=timeout)
        return p.returncode, out, err
    except subprocess.TimeoutExpired:
        try:
            os.killpg(p.pid, 9)
        except (ProcessLookupError, PermissionError):
            p.kill()
        out, err = p.communicate()
        return None, out or b"", err or b""


def tail(data, limit=400):
    text = (data or b"").decode("utf-8", errors="replace").strip()
    return text[-limit:] if len(text) > limit else text


def summary_counts(out):
    m = SUMMARY_RE.search(out or b"")
    if not m:
        return None
    return [int(m.group(1)), int(m.group(2)), int(m.group(3))]


def run_case(case, args, env):
    suite, rel, path = case
    started = time.time()
    rec = {"suite": suite, "case": rel, "status": None}
    work = tempfile.mkdtemp(prefix="sunny-jstest-")
    try:
        mjs_path = os.path.join(work, "prog.mjs")
        rc, out, err = run_cmd(
            [args.sa_bin, "build-js", "--test", path, "-o", mjs_path],
            args.timeout, env=env)
        if rc is None:
            rec.update(status="js_timeout", stage="build-js")
            return rec
        if rc != 0:
            if err.startswith(b"error: build-js:"):
                rec.update(status="emit_fail", detail=tail(err))
            else:
                rec.update(status="check_reject", stage="build-js",
                           detail=tail(err or out))
            return rec
        idir = os.path.join(work, "interp")
        jdir = os.path.join(work, "node")
        os.mkdir(idir)
        os.mkdir(jdir)
        irc, iout, ierr = run_cmd([args.sa_bin, "test", path],
                                  args.timeout, env=env, cwd=idir)
        jrc, jout, jerr = run_cmd([args.node, mjs_path],
                                  args.timeout, env=env, cwd=jdir)
        rec["interp_exit"] = irc
        rec["js_exit"] = jrc
        rec["interp_counts"] = summary_counts(iout)
        rec["js_counts"] = summary_counts(jout)
        rec["interp_stdout_sha256"] = hashlib.sha256(iout).hexdigest()
        rec["js_stdout_sha256"] = hashlib.sha256(jout).hexdigest()
        if irc is None and jrc is None:
            rec.update(status="both_timeout",
                       interp_stdout_tail=tail(iout, 200),
                       js_stdout_tail=tail(jout, 200))
            return rec
        if irc is None:
            rec.update(status="interp_timeout",
                       js_stdout_tail=tail(jout, 200),
                       detail=tail(ierr))
            return rec
        if jrc is None:
            rec.update(status="js_timeout", stage="node",
                       interp_stdout_tail=tail(iout, 200),
                       js_stdout_tail=tail(jout, 200),
                       detail=tail(jerr))
            return rec
        if irc == jrc and iout == jout:
            if rec["interp_counts"] == [0, 0, 0]:
                rec.update(status="no_tests", exit=irc)
            else:
                rec.update(status="ok", exit=irc)
            return rec
        rec.update(status="diff_mismatch",
                   interp_stdout_tail=tail(iout, 600),
                   js_stdout_tail=tail(jout, 600),
                   interp_stderr_tail=tail(ierr, 300),
                   js_stderr_tail=tail(jerr, 300))
        return rec
    finally:
        rec["elapsed_s"] = round(time.time() - started, 3)
        shutil.rmtree(work, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--sci-root", required=True,
                    help="path to the sci reference checkout (read-only)")
    ap.add_argument("--sa-bin",
                    default=os.path.join(os.path.dirname(__file__), "..",
                                         "_build/default/bin/main.exe"),
                    help="ocaml-sci CLI binary")
    ap.add_argument("--node", default="node", help="node binary")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--timeout", type=float, default=20,
                    help="per-stage timeout seconds")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--stride", type=int, default=1)
    ap.add_argument("--offset", type=int, default=0)
    ap.add_argument("--only", action="append", default=[],
                    help="only cases whose path contains this substring")
    ap.add_argument("--cases-file",
                    help="file with one case relpath per line to run")
    ap.add_argument("--out", help="JSONL output path")
    ap.add_argument("--summary", help="summary JSON output path")
    args = ap.parse_args()

    args.sa_bin = os.path.abspath(args.sa_bin)
    if not os.path.isfile(args.sa_bin):
        print(f"error: sa binary not found: {args.sa_bin} (run dune build)",
              file=sys.stderr)
        return 2
    if shutil.which(args.node) is None:
        print(f"error: node not found: {args.node}", file=sys.stderr)
        return 2

    cases = collect(os.path.abspath(args.sci_root))
    if args.only:
        cases = [c for c in cases if any(o in c[1] for o in args.only)]
    if args.cases_file:
        with open(args.cases_file, encoding="utf-8") as f:
            wanted = {ln.strip() for ln in f if ln.strip()}
        cases = [c for c in cases if c[1] in wanted]
    if args.stride > 1 or args.offset:
        cases = cases[args.offset::args.stride]
    if args.limit:
        cases = cases[:args.limit]

    env = dict(os.environ)
    env["SA_STD_PATH"] = os.path.abspath(args.sci_root)
    env["TZ"] = "UTC"
    env.setdefault("LANG", "C.UTF-8")

    started = time.time()
    records = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
        futs = [ex.submit(run_case, c, args, env) for c in cases]
        for fut in concurrent.futures.as_completed(futs):
            records.append(fut.result())
    records.sort(key=lambda r: (r["suite"], r["case"]))
    elapsed = round(time.time() - started, 1)

    if args.out:
        with open(args.out, "w", encoding="utf-8") as f:
            for r in records:
                f.write(json.dumps(r, ensure_ascii=False) + "\n")

    counts = {}
    test_totals = {"interp": [0, 0, 0], "js": [0, 0, 0]}
    for r in records:
        counts[r["status"]] = counts.get(r["status"], 0) + 1
        for side in ("interp", "js"):
            c = r.get(side + "_counts")
            if c:
                for i in range(3):
                    test_totals[side][i] += c[i]
    summary = {
        "cases": len(records),
        "elapsed_s": elapsed,
        "counts": counts,
        "test_totals": test_totals,
        "diff_mismatch": [r["case"] for r in records
                          if r["status"] == "diff_mismatch"],
        "emit_fail": [r["case"] for r in records
                      if r["status"] == "emit_fail"],
    }
    if args.summary:
        with open(args.summary, "w", encoding="utf-8") as f:
            json.dump(summary, f, ensure_ascii=False, indent=1)
    print(json.dumps(summary, ensure_ascii=False, indent=1))
    bad = counts.get("diff_mismatch", 0) + counts.get("emit_fail", 0)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
