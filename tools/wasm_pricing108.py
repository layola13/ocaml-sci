#!/usr/bin/env python3
"""Unit 108 pricing: check_forbidden composition and stage time.

Median-of-9 SA_PROFILE check_forbidden stage for 963_check and
si_check (slim command), plus aggregate over examples/*.sa.
Composition counters (lines/skip/scan_bytes) come from the
profile line added in unit 108.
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
FB = re.compile(r"check_forbidden ([0-9.]+)s lines=(\d+) skip=(\d+) "
                r"scan_bytes=(\d+)")


def fb(binpath, args):
    p = subprocess.run([binpath] + args, env=ENV,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                       text=True)
    m = FB.search(p.stderr)
    if not m:
        return None
    return (float(m.group(1)) * 1e3, int(m.group(2)),
            int(m.group(3)), int(m.group(4)))


def stage(name, binpath, args, runs=9):
    rows = [fb(binpath, args) for _ in range(runs)]
    rows = [r for r in rows if r]
    med = statistics.median(r[0] for r in rows)
    _, lines, skip, scan = rows[0]
    print(f"{name}: check_forbidden median {med:.1f}ms "
          f"lines={lines} skip={skip} scan_bytes={scan} "
          f"ns/byte={med * 1e6 / max(scan, 1):.1f}")


def aggregate():
    paths = sorted(glob.glob(os.path.join(ROOT, "examples", "*.sa")))
    tot = 0.0
    scan = 0
    for p in paths:
        r = fb(os.path.join(BIN, "sa_check.exe"), ["check", p])
        if r:
            tot += r[0]
            scan += r[3]
    print(f"aggregate examples {len(paths)}: check_forbidden "
          f"total {tot:.1f}ms scan_bytes={scan} "
          f"ns/byte={tot * 1e6 / max(scan, 1):.1f}")


if __name__ == "__main__":
    stage("963_check", os.path.join(BIN, "sa_check.exe"),
          ["check", D963])
    stage("si_check", os.path.join(BIN, "sa_check.exe"),
          ["check", SI])
    aggregate()
