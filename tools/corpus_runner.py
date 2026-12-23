#!/usr/bin/env python3
"""ASM corpus regression runner for ocaml-sci.

Runs the sci reference corpus (read-only .sa inputs) through ocaml-sci:
check -> build-asm -> as -> ld -> native run, with optional interpreter
differential.  The sci (Zig) implementation itself is never compiled or
executed; only its .sa demo/test files are used as input programs.

Suites (relative to --sci-root):
  rosetta  demos/rosetta/*/main.sa
  js       demos/js/*/main.sa
  support  demos/support/*.sa      (mostly expected-reject trap fixtures)
  tests    tests/**/*.sa

Classification per case:
  ok             native run exited 0
  check_reject   ocaml-sci check/build-asm rejected the program
  asm_fail       GNU as rejected the emitted assembly
  link_fail      ld failed
  run_exit       native run exited non-zero (code recorded; 99 = stub)
  timeout        a stage exceeded --timeout
  no_main        assembled and linked, but the source has no @main
                 (typical for @test unit files; native run is skipped)
  diff_mismatch  --diff: interpreter and native exit/output disagree

Exit-99 loud stubs emitted for unknown externs are detected in the
generated assembly and reported as stub_externs even when the program
never calls them.

Examples:
  python3 tools/corpus_runner.py --sci-root ../sci --suites support
  python3 tools/corpus_runner.py --sci-root ../sci --suites rosetta --limit 50
  python3 tools/corpus_runner.py --sci-root ../sci --suites rosetta,js \\
      --jobs 4 --out /tmp/corpus.jsonl --summary /tmp/corpus-summary.json
  python3 tools/corpus_runner.py --sci-root ../sci --suites tests --diff
"""

import argparse
import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

STUB_RE = re.compile(r"# ocaml-sci stub for extern (\S+): exits 99")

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
    try:
        p = subprocess.run(argv, capture_output=True, text=True,
                           timeout=timeout, env=env, cwd=cwd)
        return p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as e:
        out = e.stdout.decode() if isinstance(e.stdout, bytes) else (e.stdout or "")
        err = e.stderr.decode() if isinstance(e.stderr, bytes) else (e.stderr or "")
        return None, out, err


def tail(text, limit=400):
    text = (text or "").strip()
    return text[-limit:] if len(text) > limit else text


_KF = {"reg": None, "consumer": None}


def known_fork_judge(case_path, args, endpoints, original_status):
    """known-fork 正式判定叠加层（回退开关已移除 84256，唯一路径）：
    只经加载器接口判定，原 status 保留双记。适用面：判定形需
    interp+emit_c 双端形齐备（即 --diff 且 --emit-c 的跑次）且
    双端分叉或任一端 timeout（对账面 mismatch/timeout 人群）；
    无双端形或双端一致的 match 例不判定、不入计数（返回 None），
    不冒充判定、不污染未解释列。"""
    if not ("interp" in endpoints and "emit_c" in endpoints):
        return None
    i, c = endpoints["interp"], endpoints["emit_c"]
    fork = (i.get("rc") is None or c.get("rc") is None
            or any(i.get(k) != c.get(k) for k in ("rc", "stdout", "stderr")))
    if not fork:
        return None
    if _KF["consumer"] is None:
        import importlib.util
        spec = importlib.util.spec_from_file_location(
            "known_fork_consumer",
            os.path.join(os.path.dirname(__file__), "known_fork_consumer.py"))
        consumer = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(consumer)
        _KF["consumer"] = consumer
        _KF["reg"] = consumer.load_registry(args.known_fork_registry)
    consumer = _KF["consumer"]
    with open(case_path, "rb") as f:
        key = consumer.hash_key(f.read())
    face = "timeout" if original_status == "timeout" else "mismatch"
    shape = consumer.shape_record(key, "hash", face, endpoints,
                                  name=os.path.basename(case_path))
    return consumer.judge(_KF["reg"], shape,
                          original_status=original_status)


def run_case(case, args, env):
    suite, rel, path = case
    started = time.time()
    rec = {"suite": suite, "case": rel, "status": None}
    endpoints = None
    work = tempfile.mkdtemp(prefix="bear-corpus-")
    try:
        asm_path = os.path.join(work, "prog.s")
        rc, out, err = run_cmd(
            [args.sa_bin, "build-asm", path, "-o", asm_path],
            args.timeout, env=env)
        if rc is None:
            rec.update(status="timeout", stage="build-asm")
            return rec
        if rc != 0:
            rec.update(status="check_reject", stage="build-asm",
                       detail=tail(err or out))
            return rec
        with open(asm_path, "r", encoding="utf-8", errors="replace") as f:
            asm_text = f.read()
        stubs = sorted(set(STUB_RE.findall(asm_text)))
        if stubs:
            rec["stub_externs"] = stubs
        obj_path = os.path.join(work, "prog.o")
        rc, out, err = run_cmd(["as", "-o", obj_path, asm_path], args.timeout)
        if rc is None:
            rec.update(status="timeout", stage="as")
            return rec
        if rc != 0:
            rec.update(status="asm_fail", detail=tail(err or out))
            return rec
        exe_path = os.path.join(work, "prog")
        rc, out, err = run_cmd(["ld", "-o", exe_path, obj_path], args.timeout)
        if rc is None:
            rec.update(status="timeout", stage="ld")
            return rec
        if rc != 0:
            rec.update(status="link_fail", detail=tail(err or out))
            return rec
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            if "@main" not in f.read():
                rec.update(status="no_main")
                return rec
        rc, out, err = run_cmd([exe_path], args.timeout, cwd=work)
        if rc is None:
            rec.update(status="timeout", stage="run")
            return rec
        rec["exit"] = rc
        rec["stdout_tail"] = tail(out, 200)
        # 段三采集面：stderr 全文入形记录（判定用，detail 截尾不参与判定）
        endpoints = {"asm": {"rc": rc, "wait": None, "stdout": out, "stderr": err}}
        if getattr(args, "emit_c", False):
            c_path = os.path.join(work, "prog.c")
            crc, cout, cerr = run_cmd(
                [args.sa_bin, "build-c", path, "-o", c_path], args.timeout, env=env)
            if crc == 0:
                exe_c = os.path.join(work, "prog_c")
                crc, cout, cerr = run_cmd(
                    ["cc", "-std=c99", "-o", exe_c, c_path, "-lm"], args.timeout)
            if crc == 0:
                crc, cout, cerr = run_cmd([exe_c], args.timeout, cwd=work)
                endpoints["emit_c"] = {"rc": crc, "wait": None,
                                       "stdout": cout, "stderr": cerr}
            else:
                endpoints["emit_c"] = {"rc": crc, "wait": None,
                                       "stdout": cout, "stderr": cerr}
        if args.diff:
            # also diff run_exit cases: record interp exit/stdout so
            # expected-failure fixtures can be told from real divergence
            irc, iout, ierr = run_cmd([args.sa_bin, "run", path],
                                      args.timeout, env=env, cwd=work)
            rec["interp_exit"] = irc
            rec["interp_stdout_tail"] = tail(iout, 200)
            endpoints["interp"] = {"rc": irc, "wait": None,
                                   "stdout": iout, "stderr": ierr}
            rec["diff"] = not (irc == rc and iout == out)
            if rc == 0 and irc is None:
                rec.update(status="timeout", stage="interp")
                return rec
            if rc == 0 and rec["diff"]:
                rec.update(status="diff_mismatch", detail=tail(ierr))
                return rec
        if rc != 0:
            rec.update(status="run_exit", detail=tail(err))
            return rec
        rec["status"] = "ok"
        return rec
    finally:
        if endpoints is not None:
            verdict = known_fork_judge(path, args, endpoints, rec.get("status"))
            if verdict is not None:
                rec["known_fork"] = verdict
        rec["elapsed_s"] = round(time.time() - started, 3)
        shutil.rmtree(work, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--sci-root", required=True,
                    help="path to the sci reference clone (read-only)")
    ap.add_argument("--sa-bin",
                    default=os.path.join(os.path.dirname(__file__), "..",
                                         "_build/default/bin/main.exe"),
                    help="ocaml-sci CLI binary")
    ap.add_argument("--suites", default="support",
                    help="comma list of rosetta,js,support,tests")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--offset", type=int, default=0)
    ap.add_argument("--match", default="",
                    help="only cases whose relative path contains this")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--timeout", type=float, default=10.0,
                    help="per-stage timeout in seconds")
    ap.add_argument("--diff", action="store_true",
                    help="also run the interpreter and compare exit/stdout")
    ap.add_argument("--known-fork-registry",
                    default=os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                         "..", "known-fork-registry.json"),
                    help="known-fork registry (default: repo-root file, cwd-independent)")
    ap.add_argument("--emit-c", action="store_true",
                    help="also collect emit_c endpoint shape (build-c + cc + run)")
    ap.add_argument("--out", default="",
                    help="write per-case JSONL results here")
    ap.add_argument("--summary", default="",
                    help="write summary JSON here")
    args = ap.parse_args()

    args.sa_bin = os.path.abspath(args.sa_bin)
    if not os.path.isfile(args.sa_bin):
        print(f"error: sa binary not found: {args.sa_bin} (run dune build)",
              file=sys.stderr)
        return 2
    sci_root = os.path.abspath(args.sci_root)
    suites = [s.strip() for s in args.suites.split(",") if s.strip()]
    for s in suites:
        if s not in SUITES:
            print(f"error: unknown suite {s}", file=sys.stderr)
            return 2

    cases = collect(sci_root, suites)
    if args.match:
        cases = [c for c in cases if args.match in c[1]]
    if args.offset:
        cases = cases[args.offset:]
    if args.limit:
        cases = cases[:args.limit]

    env = dict(os.environ)
    env["SA_STD_PATH"] = sci_root

    started = time.time()
    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = [pool.submit(run_case, c, args, env) for c in cases]
        for fut in concurrent.futures.as_completed(futures):
            results.append(fut.result())
    results.sort(key=lambda r: (r["suite"], r["case"]))

    if args.out:
        with open(args.out, "w", encoding="utf-8") as f:
            for rec in results:
                f.write(json.dumps(rec, ensure_ascii=False) + "\n")

    summary = {"total": len(results),
               "elapsed_s": round(time.time() - started, 1),
               "suites": {}}
    for rec in results:
        bucket = summary["suites"].setdefault(rec["suite"], {})
        bucket[rec["status"]] = bucket.get(rec["status"], 0) + 1
        if rec.get("stub_externs"):
            bucket["with_stub_externs"] = bucket.get("with_stub_externs", 0) + 1
    verdicts = [r["known_fork"] for r in results if r.get("known_fork")]
    if verdicts and _KF["consumer"] is not None:
        summary["known_fork_counts"] = _KF["consumer"].count_export(verdicts)
    if args.summary:
        with open(args.summary, "w", encoding="utf-8") as f:
            json.dump(summary, f, ensure_ascii=False, indent=2)
            f.write("\n")

    for suite in suites:
        bucket = summary["suites"].get(suite, {})
        parts = " ".join(f"{k}={v}" for k, v in sorted(bucket.items()))
        print(f"{suite}: {parts}")
    print(f"total={summary['total']} elapsed_s={summary['elapsed_s']}")
    bad = [r for r in results
           if r["status"] in ("asm_fail", "link_fail", "diff_mismatch")]
    for rec in bad[:20]:
        print(f"  {rec['status']} {rec['case']}: {rec.get('detail', '')[:160]}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
