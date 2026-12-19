#!/usr/bin/env python3
"""Compile-speed pricing round 2 (unit 101).

Interleaved A/B wall-clock medians for the big compile cases
(string_index / 963_stringbuf / small hello) under GC-parameter
variants, plus process startup. Stage aggregates come from
wasm_load_pricing.py (423 inputs) and wasm_emit_bench.py; this
script prices the per-process floor and GC knobs those miss.

Usage: wasm_compile_pricing.py [reps] [corpus_root]
Env: SA_BIN overrides the compiler binary (e.g. release profile).
"""
import os
import statistics
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SA = os.environ.get("SA_BIN", os.path.join(ROOT, "_build/default/bin/main.exe"))
REPS = int(sys.argv[1]) if len(sys.argv) > 1 else 11
CORPUS = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser(
    "~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))

CASES = [
    ("help", ["--help"]),
    ("hello", ["check", os.path.join(ROOT, "examples/num_checked.sa")]),
    ("string_index", ["check", os.path.join(ROOT, "examples/string_index.sa")]),
    ("963", ["check", os.path.join(
        CORPUS, "demos/js/963_stringbuf_mem_free/main.sa")]),
    ("si_build", ["build-wasm", os.path.join(ROOT, "examples/string_index.sa"),
                  "-o", "/tmp/wasm_compile_pricing.wasm"]),
]
VARIANTS = [
    ("default", None),
    ("s=512k", "s=512k"),
    ("s=768k", "s=768k"),
    ("s=1M", "s=1M"),
    ("s=4M", "s=4M"),
    ("o=60", "o=60"),
]


def main():
    res = {(v, c): [] for v, _ in VARIANTS for c, _ in CASES}
    for _ in range(REPS):
        for vname, vv in VARIANTS:
            env = dict(ENV)
            if vv:
                env["OCAMLRUNPARAM"] = vv
            for cname, args in CASES:
                t0 = time.perf_counter()
                subprocess.run([SA] + args, stdout=subprocess.DEVNULL,
                               stderr=subprocess.DEVNULL, env=env)
                res[(vname, cname)].append((time.perf_counter() - t0) * 1e3)
    print(f"bin={SA} reps={REPS} (interleaved medians, ms)")
    print("variant      " + " ".join(f"{c:>12}" for c, _ in CASES))
    for vname, _ in VARIANTS:
        print(f"{vname:<12} " + " ".join(
            f"{statistics.median(res[(vname, c)]):12.1f}" for c, _ in CASES))


if __name__ == "__main__":
    main()
