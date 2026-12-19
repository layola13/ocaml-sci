#!/usr/bin/env python3
"""Unit 114 pricing: register-name intern.

Register names are strings in every per-function analysis table
(prims / collect / owning / escaped / fresh / defscan / fallible /
uses) and in the fctx emission tables (local_index / reg_prim /
status / owning / fresh / fallible / defined), so each register
occurrence is string-hashed once per table it touches.  This
prices the stages that do that work: SA_PROFILE fn_phases + sub
+ sub2 medians (15 runs, slim commands) for si_build / 963_build,
plus plain wall medians (21).  --hash prints examples186 emitted
total + aggregate sha256."""
import glob
import hashlib
import os
import re
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(ROOT, "_build/default/bin")
CORPUS = os.path.expanduser("~/workspace/sci-corpus")
ENV = dict(os.environ, SA_PROFILE="1",
           SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
SI = os.path.join(ROOT, "examples/string_index.sa")
D963 = os.path.join(CORPUS, "demos/js/963_stringbuf_mem_free/main.sa")
OUT = "/tmp/wasm_pricing114.wasm"
CASES = [
    ("si_build", os.path.join(BIN, "sa_wasm.exe"),
     ["build-wasm", SI, "-o", OUT]),
    ("963_build", os.path.join(BIN, "sa_wasm.exe"),
     ["build-wasm", D963, "-o", OUT]),
    ("si_check", os.path.join(BIN, "sa_check.exe"), ["check", SI]),
]
PROF = re.compile(r"PROFILE (\S+)\s+([0-9.]+)ms")
PROFKV = re.compile(r"PROFILE (fn_phases|sub|sub2) (.*) ms")
KVM = re.compile(r"(\w+)=([0-9.]+)")


def run(binpath, args, env=ENV):
    t0 = time.perf_counter()
    p = subprocess.run([binpath] + args, env=env,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                       text=True)
    wall = (time.perf_counter() - t0) * 1e3
    stages = {}
    for line in p.stderr.splitlines():
        if line.startswith("PROFILE counts "):
            for k, v in KVM.findall(line):
                stages[f"cnt.{k}"] = float(v)
            continue
        mk = PROFKV.match(line)
        if mk:
            for k, v in KVM.findall(mk.group(2)):
                stages[f"{mk.group(1)}.{k}"] = float(v)
            continue
        mp = PROF.match(line)
        if mp:
            stages[f"P.{mp.group(1)}"] = float(mp.group(2))
    return wall, stages


def examples_hash():
    files = sorted(glob.glob(os.path.join(ROOT, "examples/*.sa")))
    env = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
    tmp = tempfile.mkdtemp(prefix="hash114_")
    out = os.path.join(tmp, "o.wasm")
    h = hashlib.sha256()
    tot = 0
    fails = []
    for f in files:
        r = subprocess.run([os.path.join(BIN, "sa_wasm.exe"),
                            "build-wasm", f, "-o", out], env=env,
                           capture_output=True, text=True)
        if r.returncode != 0:
            fails.append(os.path.basename(f))
            continue
        d = open(out, "rb").read()
        tot += len(d)
        h.update(d)
    print(f"examples{len(files)} total={tot} sha256={h.hexdigest()[:16]}"
          f" fails={fails}")


def main(reps=15):
    plain_env = {k: v for k, v in ENV.items() if k != "SA_PROFILE"}
    for cname, binpath, args in CASES:
        walls = []
        for _ in range(21):
            wall, _ = run(binpath, args, env=plain_env)
            walls.append(wall)
        print(f"{cname}: plain wall median21 {statistics.median(walls):.1f}ms")
    for cname, binpath, args in CASES[:2]:
        walls, allstages = [], {}
        for _ in range(reps):
            wall, stages = run(binpath, args)
            walls.append(wall)
            for k, v in stages.items():
                allstages.setdefault(k, []).append(v)
        med = {k: statistics.median(v) for k, v in allstages.items()}
        print(f"{cname}: profile wall median {statistics.median(walls):.1f}ms")
        for k in sorted(med):
            if k.startswith("cnt."):
                print(f"  {k:<28} {med[k]:7.0f}")
            elif med[k] >= 0.3:
                print(f"  {k:<28} {med[k]:7.1f}ms")


if __name__ == "__main__":
    if "--hash" in sys.argv:
        examples_hash()
    else:
        main()
