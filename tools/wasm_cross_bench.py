#!/usr/bin/env python3
"""Cross-backend same-case bench (unit 88): wasm host vs bear
build-asm native vs sunny-js build-js, on the wasm_perf.py
synthetic cases. Process-level medians, interleaved rounds;
hello baseline per backend (net = case - hello). JS cases that
fail (i64 precision / alloc surface) print FAIL and nan.
Sunny worktree: ~/workspace/ocaml-sci-sunnyjs (read-only).
Usage: python3 tools/wasm_cross_bench.py [workdir]"""
import os, statistics, subprocess, time

import sys, tempfile
D = sys.argv[1] if len(sys.argv) > 1 else tempfile.mkdtemp(prefix="wasm_cross_")
os.makedirs(D, exist_ok=True)
SA = os.path.expanduser("~/workspace/ocaml-sci/_build/default/bin/main.exe")
SUNNY = os.path.expanduser("~/workspace/ocaml-sci-sunnyjs/_build/default/bin/main.exe")
HOST = os.path.expanduser("~/workspace/ocaml-sci/tools/wasm_run.mjs")
ENV = dict(os.environ, SA_STD_PATH=os.path.expanduser("~/workspace/sci-corpus/sa_std"))
CASES = ["hello", "fib28", "loop20m", "call20m", "alloc500k", "mem20"]

def build():
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "wp", os.path.join(os.path.dirname(os.path.abspath(__file__)),
                           "wasm_perf.py"))
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    m.build_all(D)
    src = {"hello": os.path.expanduser("~/workspace/ocaml-sci/examples/hello.sa")}
    for c in CASES:
        s = src.get(c, f"{D}/{c}.sa")
        subprocess.run([SA, "build-asm", s, "-o", f"{D}/{c}.s"], env=ENV, check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run(["gcc", "-nostdlib", "-static", f"{D}/{c}.s", "-o", f"{D}/{c}_native"],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run([SUNNY, "build-js", s, "-o", f"{D}/{c}.mjs"], env=ENV, check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if c == "hello":
            subprocess.run([SA, "build-wasm", s, "-o", f"{D}/hello.wasm"], env=ENV, check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def cmds(c):
    return {
        "wasm": ["node", HOST, f"{D}/{c}.wasm"],
        "asm": [f"{D}/{c}_native"],
        "js": ["node", f"{D}/{c}.mjs"],
    }

def main():
    build()
    for c in CASES:
        print(c, "sizes wasm/asm-bin/js:",
              os.path.getsize(f"{D}/{c}.wasm"),
              os.path.getsize(f"{D}/{c}_native"),
              os.path.getsize(f"{D}/{c}.mjs"))
    reps = 15
    times = {(c, b): [] for c in CASES for b in ("wasm", "asm", "js")}
    for r in range(reps):
        for c in CASES:
            for b, cmd in cmds(c).items():
                t0 = time.perf_counter()
                p = subprocess.run(cmd, env=ENV, stdout=subprocess.PIPE,
                                   stderr=subprocess.DEVNULL)
                dt = (time.perf_counter() - t0) * 1000
                if p.returncode != 0:
                    print("FAIL", c, b, p.returncode, p.stdout)
                    times[(c, b)] = None
                    continue
                if times[(c, b)] is not None:
                    times[(c, b)].append(dt)
    print(f"{'case':10} {'wasm':>9} {'asm':>9} {'js':>9}   net-of-hello wasm/asm/js")
    base = {b: statistics.median(times[("hello", b)]) for b in ("wasm", "asm", "js")}
    for c in CASES:
        med = {b: (statistics.median(times[(c, b)]) if times[(c, b)] else float("nan"))
               for b in ("wasm", "asm", "js")}
        net = {b: med[b] - base[b] for b in med}
        print(f"{c:10} {med['wasm']:9.2f} {med['asm']:9.2f} {med['js']:9.2f}   "
              f"{net['wasm']:.2f} / {net['asm']:.2f} / {net['js']:.2f}")

if __name__ == "__main__":
    main()
