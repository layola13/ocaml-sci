#!/usr/bin/env python3
"""JS corpus differential runner for ocaml-sci.

Runs the sci reference corpus (read-only .sa inputs) through both
ocaml-sci paths and byte-compares stdout + exit code:

  interp:  sa run <file.sa>
  js:      sa build-js <file.sa> -o prog.mjs && node prog.mjs

The sci (Zig) implementation itself is never compiled or executed;
only its .sa demo/test files are used as input programs.  This is the
JS counterpart of tools/corpus_runner.py (ASM), with the same suites:

  rosetta  demos/rosetta/*/main.sa
  js       demos/js/*/main.sa
  support  demos/support/*.sa      (mostly expected-reject fixtures)
  tests    tests/**/*.sa

Classification per case:
  ok              both sides ran, stdout bytes and exit code agree
                  (exit recorded; non-zero agreement still counts ok)
  diff_mismatch   both sides ran, stdout or exit code disagree
  emit_fail       build-js rejected a program the interpreter ran
                  (or would run): a JS-backend coverage divergence
  check_reject    load/verify rejected the program (shared front end,
                  so both sides reject identically; not run)
  no_main         source has no @main (typical @test unit); not run
  interp_timeout  interpreter exceeded --timeout (js side recorded)
  js_timeout      node exceeded --timeout (interp side recorded)
  both_timeout    both sides exceeded --timeout (e.g. servers)

Nondeterministic programs (wall clock, randomness, bound ports, pids,
http retry against absent services) can legitimately land in
diff_mismatch / *_timeout; those are classified by hand from the
JSONL record, not by this runner.  stdin is closed for both sides,
cwd is a fresh temp dir per side, TZ=UTC.

Exit code is 1 when any diff_mismatch or emit_fail is present.

Examples:
  python3 tools/js_corpus_runner.py --sci-root ../sci --suites rosetta --limit 50
  python3 tools/js_corpus_runner.py --sci-root ../sci \\
      --suites rosetta,js,support --jobs 4 \\
      --out /tmp/js-corpus.jsonl --summary /tmp/js-corpus-summary.json
  python3 tools/js_corpus_runner.py --sci-root ../sci --only 301_http
"""

import argparse
import concurrent.futures
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

SUITES = {
    "rosetta": ("demos/rosetta", "main.sa", True),
    "js": ("demos/js", "main.sa", True),
    "support": ("demos/support", "*.sa", False),
    "tests": ("tests", "*.sa", True),
}


def collect(sci_root, suites):
    cases = []
    for suite in suites:
        rel, pattern, recursive = SUITES[suite]
        base = os.path.join(sci_root, rel)
        found = []
        if recursive:
            for dirpath, _dirnames, filenames in os.walk(base):
                for name in filenames:
                    if pattern == "main.sa" and name == "main.sa":
                        found.append(os.path.join(dirpath, name))
                    elif pattern == "*.sa" and name.endswith(".sa"):
                        found.append(os.path.join(dirpath, name))
        else:
            if os.path.isdir(base):
                for name in os.listdir(base):
                    if name.endswith(".sa"):
                        found.append(os.path.join(base, name))
        for path in sorted(found):
            cases.append((suite, os.path.relpath(path, sci_root), path))
    return cases


def run_cmd(argv, timeout, env=None, cwd=None):
    """Returns (returncode|None-on-timeout, stdout bytes, stderr bytes).

    Each stage runs in its own session; on timeout the whole
    process group is killed, because node programs spawn python3
    supervisors (net/tls/pty) that would otherwise survive holding
    bound ports (302's 18091) and poison later cases."""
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


def first_diff(a, b):
    n = min(len(a), len(b))
    for i in range(n):
        if a[i] != b[i]:
            return i
    return n if len(a) != len(b) else None


def run_case(case, args, env):
    suite, rel, path = case
    started = time.time()
    rec = {"suite": suite, "case": rel, "status": None}
    work = tempfile.mkdtemp(prefix="sunny-jscorpus-")
    try:
        # Shared front end: build-js loads + verifies exactly like run,
        # so a build-js front-end reject is a check_reject for both.
        # Emit_error (exit 1 with "error: build-js:") is distinguished
        # from load/verify traps by the stderr prefix.
        mjs_path = os.path.join(work, "prog.mjs")
        rc, out, err = run_cmd(
            [args.sa_bin, "build-js", path, "-o", mjs_path],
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
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            if "@main" not in f.read():
                rec.update(status="no_main")
                return rec
        idir = os.path.join(work, "interp")
        jdir = os.path.join(work, "node")
        os.mkdir(idir)
        os.mkdir(jdir)
        irc, iout, ierr = run_cmd([args.sa_bin, "run", path],
                                  args.timeout, env=env, cwd=idir)
        jrc, jout, jerr = run_cmd([args.node, mjs_path],
                                  args.timeout, env=env, cwd=jdir)
        rec["interp_exit"] = irc
        rec["js_exit"] = jrc
        rec["interp_stdout_len"] = len(iout)
        rec["js_stdout_len"] = len(jout)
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
            rec.update(status="ok", exit=irc)
            return rec
        rec.update(status="diff_mismatch",
                   first_diff_offset=first_diff(iout, jout),
                   interp_stdout_tail=tail(iout, 300),
                   js_stdout_tail=tail(jout, 300),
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
    ap.add_argument("--suites", default="rosetta,js,support",
                    help="comma list of rosetta,js,support,tests")
    ap.add_argument("--sa-bin",
                    default=os.path.join(os.path.dirname(__file__), "..",
                                         "_build/default/bin/main.exe"),
                    help="ocaml-sci CLI binary")
    ap.add_argument("--node", default="node", help="node binary")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--timeout", type=float, default=10,
                    help="per-stage timeout seconds")
    ap.add_argument("--limit", type=int, default=0,
                    help="run at most N cases (after sampling)")
    ap.add_argument("--stride", type=int, default=1,
                    help="take every Nth case (sampling)")
    ap.add_argument("--offset", type=int, default=0,
                    help="sampling offset within stride")
    ap.add_argument("--only", action="append", default=[],
                    help="only cases whose path contains this substring "
                         "(repeatable)")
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

    suites = [s.strip() for s in args.suites.split(",") if s.strip()]
    # absolute: both sides run with cwd in a temp dir
    cases = collect(os.path.abspath(args.sci_root), suites)
    if args.only:
        cases = [c for c in cases
                 if any(o in c[1] for o in args.only)]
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

    summary = {"elapsed_s": elapsed, "total": len(records), "suites": {}}
    for r in records:
        s = summary["suites"].setdefault(r["suite"], {"total": 0})
        s["total"] += 1
        s[r["status"]] = s.get(r["status"], 0) + 1
        if r["status"] == "ok" and r.get("exit"):
            s["ok_nonzero_exit"] = s.get("ok_nonzero_exit", 0) + 1
    if args.summary:
        with open(args.summary, "w", encoding="utf-8") as f:
            json.dump(summary, f, indent=2, ensure_ascii=False)
            f.write("\n")

    print(f"total {len(records)} cases in {elapsed}s")
    for suite in suites:
        s = summary["suites"].get(suite)
        if not s:
            continue
        parts = " ".join(f"{k}={v}" for k, v in sorted(s.items()))
        print(f"{suite}: {parts}")
    bad = [r for r in records
           if r["status"] in ("diff_mismatch", "emit_fail")]
    for r in bad:
        print(f"{r['status']}: {r['suite']} {r['case']} "
              f"interp_exit={r.get('interp_exit')} js_exit={r.get('js_exit')}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
