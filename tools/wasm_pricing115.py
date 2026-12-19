#!/usr/bin/env python3
"""Unit 115 pricing: read_split span. SA_PROFILE stage medians;
collect_file/read_io/read_split/import_scan are the priced stages
(read_split = line-record + String.sub build in read_file_lines).

SA_PROFILE stage medians (15 runs, slim commands) for 963_check,
si_check, si_build, 963_build; non-profile wall medians (21 runs,
profile gettimeofday/Sys.time overhead excluded); examples186
aggregate check stage sums; --hash prints examples186 emitted
total + aggregate sha256 (sorted file order, bytes concatenated)."""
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
OUT = "/tmp/wasm_pricing115.wasm"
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


def examples_hash():
    files = sorted(glob.glob(os.path.join(ROOT, "examples/*.sa")))
    env = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
    tmp = tempfile.mkdtemp(prefix="hash115_")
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
    for cname, binpath, args in CASES:
        walls, allstages = [], {}
        for _ in range(reps):
            wall, stages = run(binpath, args)
            walls.append(wall)
            for k, v in stages.items():
                allstages.setdefault(k, []).append(v)
        med = {k: statistics.median(v) for k, v in allstages.items()}
        top = sorted(((k, v) for k, v in med.items()
                      if not k.startswith("cnt.")),
                     key=lambda kv: -kv[1])[:14]
        print(f"{cname}: wall median {statistics.median(walls):.1f}ms")
        for k, v in top:
            if v >= 0.5:
                print(f"  {k:<28} {v:7.1f}ms")
        cnts = {k[4:]: int(v) for k, v in sorted(med.items())
                if k.startswith("cnt.")}
        if cnts:
            print(f"  counts {cnts}")
    # examples186 aggregate check stage sums (one pass)
    files = sorted(glob.glob(os.path.join(ROOT, "examples/*.sa")))
    agg = {}
    t0 = time.perf_counter()
    for f in files:
        _, stages = run(os.path.join(BIN, "sa_check.exe"), ["check", f])
        for k, v in stages.items():
            agg[k] = agg.get(k, 0.0) + v
    print(f"examples{len(files)} check aggregate wall "
          f"{(time.perf_counter() - t0) * 1e3:.0f}ms")
    for k, v in sorted(agg.items(), key=lambda kv: -kv[1])[:14]:
        print(f"  {k:<28} {v:7.1f}ms")


if __name__ == "__main__":
    if "--hash" in sys.argv:
        examples_hash()
    else:
        main()
