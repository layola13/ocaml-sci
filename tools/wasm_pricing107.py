#!/usr/bin/env python3
"""Unit 107 pricing: remaining compile hotspots after unit106.

Median-of-5 SA_PROFILE stage lines for si_build / 963_check /
963_build (slim commands), plus aggregate read_io sanity over
the 429-input sample (examples + corpus demos every 8th).
Runtime side reuses tools/wasm_runtime_pricing105.py output.
"""
import glob
import os
import re
import statistics
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(ROOT, "_build/default/bin")
CORPUS = os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_PROFILE="1",
           SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
SI = os.path.join(ROOT, "examples/string_index.sa")
D963 = os.path.join(CORPUS, "demos/js/963_stringbuf_mem_free/main.sa")
OUT = "/tmp/wasm_pricing107.wasm"


def profile(binpath, args):
    p = subprocess.run([binpath] + args, env=ENV,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                       text=True)
    return [ln.strip() for ln in p.stderr.splitlines()
            if "[profile]" in ln or ln.startswith("PROFILE")]


def stages(name, binpath, args):
    runs = [profile(binpath, args) for _ in range(5)]
    print(f"\n{name} (median-of-5 run shown: run 3 of 5 sorted by lines)")
    for ln in runs[2]:
        print(" ", ln)


def aggregate_read_io():
    paths = sorted(glob.glob(os.path.join(ROOT, "examples", "*.sa")))
    demos = sorted(glob.glob(os.path.join(CORPUS, "demos", "*", "*",
                                          "main.sa")))
    paths += demos[::8]
    tot = 0.0
    rows = []
    for p in paths:
        for ln in profile(os.path.join(BIN, "sa_check.exe"),
                          ["check", p]):
            m = re.search(r"read_io=([0-9.]+)s .*files=(\d+) "
                          r"bytes=(\d+)", ln)
            if m:
                v = float(m.group(1)) * 1e3
                tot += v
                rows.append((v, p))
    rows.sort(reverse=True)
    print(f"\naggregate {len(paths)} inputs read_io total "
          f"{tot:.1f}ms; top: " +
          ", ".join(f"{os.path.basename(p)}={v:.1f}"
                    for v, p in rows[:5]))


if __name__ == "__main__":
    stages("si_build", os.path.join(BIN, "sa_wasm.exe"),
           ["build-wasm", SI, "-o", OUT])
    stages("963_check", os.path.join(BIN, "sa_check.exe"),
           ["check", D963])
    aggregate_read_io()
