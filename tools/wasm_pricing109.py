#!/usr/bin/env python3
"""Unit 109 pricing: remaining compile hotspots after unit108.

SA_PROFILE stage medians (9 runs, slim commands) for 963_check,
si_check, si_build, 963_build, plus interleaved wall medians.
Stage lines parsed generically: [profile] NAME Xs k=v...
"""
import os
import re
import statistics
import subprocess
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(ROOT, "_build/default/bin")
CORPUS = os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_PROFILE="1",
           SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
SI = os.path.join(ROOT, "examples/string_index.sa")
D963 = os.path.join(CORPUS, "demos/js/963_stringbuf_mem_free/main.sa")
OUT = "/tmp/wasm_pricing109.wasm"
CASES = [
    ("963_check", os.path.join(BIN, "sa_check.exe"), ["check", D963]),
    ("si_check", os.path.join(BIN, "sa_check.exe"), ["check", SI]),
    ("si_build", os.path.join(BIN, "sa_wasm.exe"),
     ["build-wasm", SI, "-o", OUT]),
    ("963_build", os.path.join(BIN, "sa_wasm.exe"),
     ["build-wasm", D963, "-o", OUT]),
]
STAGE = re.compile(r"\[profile\] (\S+) ([0-9.]+)s(.*)")
KV = re.compile(r"(\w+)=([0-9.]+)s")
PROF = re.compile(r"PROFILE (\S+)\s+([0-9.]+)ms")
PROFKV = re.compile(r"PROFILE (fn_phases|sub|sub2) (.*) ms")
KVM = re.compile(r"(\w+)=([0-9.]+)")


def run(binpath, args):
    t0 = time.perf_counter()
    p = subprocess.run([binpath] + args, env=ENV,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                       text=True)
    wall = (time.perf_counter() - t0) * 1e3
    stages = {}
    for line in p.stderr.splitlines():
        mp = PROF.match(line)
        if mp:
            stages[f"P.{mp.group(1)}"] = float(mp.group(2))
            continue
        mk = PROFKV.match(line)
        if mk:
            for k, v in KVM.findall(mk.group(2)):
                stages[f"{mk.group(1)}.{k}"] = float(v)
            continue
        m = STAGE.match(line)
        if not m:
            continue
        name, secs, rest = m.group(1), float(m.group(2)) * 1e3, m.group(3)
        stages[name] = secs
        for k, v in KV.findall(rest):
            stages[f"{name}.{k}"] = float(v) * 1e3
    return wall, stages


def main(reps=9):
    for cname, binpath, args in CASES:
        walls, allstages = [], {}
        for _ in range(reps):
            wall, stages = run(binpath, args)
            walls.append(wall)
            for k, v in stages.items():
                allstages.setdefault(k, []).append(v)
        med = {k: statistics.median(v) for k, v in allstages.items()}
        top = sorted(med.items(), key=lambda kv: -kv[1])[:12]
        print(f"{cname}: wall median {statistics.median(walls):.1f}ms")
        for k, v in top:
            if v >= 0.5:
                print(f"  {k:<28} {v:7.1f}ms")


if __name__ == "__main__":
    main()
