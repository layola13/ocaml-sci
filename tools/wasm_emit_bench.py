#!/usr/bin/env python3
"""WASM emitter compile-speed pricing (unit 93).

Times `sa check` (load+verify) vs `sa build-wasm` (load+verify+emit)
per input, median of REPS, so emit share = build - check. Inputs:
examples/*.sa (all) + corpus demos every-8th main.sa (same sample
shape as wasm_inline_pricing). Also reports the slowest inputs and
total wall for a full-corpus-style sweep estimate.
Usage: wasm_emit_bench.py [reps] [corpus_root]
Env: SA_STD_PATH defaults to <corpus>/sa_std.
"""
import glob
import os
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.path.join(ROOT, "_build/default/bin/main.exe")
REPS = int(sys.argv[1]) if len(sys.argv) > 1 else 3
CORPUS = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser(
    "~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
OUT = os.path.join(tempfile.gettempdir(), "wasm_emit_bench.wasm")


def timed(cmd):
    ts = []
    rc = None
    for _ in range(REPS):
        t0 = time.perf_counter()
        p = subprocess.run(cmd, env=ENV, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL)
        ts.append(time.perf_counter() - t0)
        rc = p.returncode
    return statistics.median(ts), rc


def bench(paths, label):
    rows = []
    for path in paths:
        tc, _ = timed([SA, "check", path])
        tb, rc = timed([SA, "build-wasm", path, "-o", OUT])
        rows.append((path, tc * 1e3, tb * 1e3, rc))
    ok = [r for r in rows if r[3] == 0]
    fail = [r for r in rows if r[3] != 0]
    def dist(vals):
        s = sorted(vals)
        return (f"med {statistics.median(s):.1f} p90 "
                f"{s[int(len(s) * 0.9)]:.1f} max {s[-1]:.1f} "
                f"sum {sum(s):.0f}")
    print(f"[{label}] n={len(rows)} build_ok={len(ok)} build_fail={len(fail)}")
    if ok:
        print(f"  check ms: {dist([r[1] for r in ok])}")
        print(f"  build ms: {dist([r[2] for r in ok])}")
        print(f"  emit  ms: {dist([r[2] - r[1] for r in ok])}")
        print("  slowest build:")
        for r in sorted(ok, key=lambda r: -r[2])[:8]:
            print(f"    {r[2]:8.1f}ms check {r[1]:8.1f} emit "
                  f"{r[2] - r[1]:8.1f} {os.path.relpath(r[0], ROOT)}")
    return rows


def main():
    examples = sorted(glob.glob(os.path.join(ROOT, "examples", "*.sa")))
    demos = sorted(glob.glob(os.path.join(
        CORPUS, "demos", "*", "*", "main.sa")))
    sample = demos[::8]
    print(f"reps={REPS} examples={len(examples)} demos={len(demos)} "
          f"sample={len(sample)}")
    # process floor: trivial hello
    hello = os.path.join(ROOT, "examples", "hello.sa")
    tc, _ = timed([SA, "check", hello])
    tb, _ = timed([SA, "build-wasm", hello, "-o", OUT])
    print(f"floor hello: check {tc * 1e3:.1f}ms build {tb * 1e3:.1f}ms")
    bench(examples, "examples")
    bench(sample, "corpus-every8")


if __name__ == "__main__":
    main()
