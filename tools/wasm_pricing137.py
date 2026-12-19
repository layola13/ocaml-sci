#!/usr/bin/env python3
"""Unit 137 pricing (self-selected hotspot): full SA_PROFILE stage
breakdown for 963_check/si_check/si_build/963_build, profile
medians15 + plain wall median21.  Parses PROFILE lines, [profile]
delta lines, and k=v seconds inside emit/fn_phases/sub lines.
--hash: examples186 emitted total + aggregate sha256.
--ab BIN_A BIN_B CASE: interleaved plain-wall A/B median21."""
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
OUT = "/tmp/wasm_pricing137.wasm"
CASES = {
    "963_check": ("sa_check.exe", ["check", D963]),
    "si_check": ("sa_check.exe", ["check", SI]),
    "si_build": ("sa_wasm.exe", ["build-wasm", SI, "-o", OUT]),
    "963_build": ("sa_wasm.exe", ["build-wasm", D963, "-o", OUT]),
}
KV_S = re.compile(r"(\w+)=([0-9.]+)s\b")
KV_MS = re.compile(r"(\w+)=([0-9.]+)(?=[\s]|$)")
DELTA = re.compile(r"\[profile\] (\S+) ([0-9.]+)s\b")
PROF = re.compile(r"PROFILE (\S+)\s+([0-9.]+)ms")


def run(binpath, args, env=ENV):
    t0 = time.perf_counter()
    p = subprocess.run([binpath] + args, env=env,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                       text=True)
    wall = (time.perf_counter() - t0) * 1e3
    stages = {}
    for line in p.stderr.splitlines():
        m = PROF.match(line)
        if m:
            stages[m.group(1)] = float(m.group(2))
            continue
        m = DELTA.match(line)
        if m:
            stages[m.group(1)] = float(m.group(2)) * 1e3
        if "[profile]" in line or "PROFILE" in line:
            for k, v in KV_S.findall(line):
                stages.setdefault(k, float(v) * 1e3)
            if "fn_phases" in line or "PROFILE sub" in line:
                for k, v in KV_MS.findall(line):
                    stages.setdefault(k, float(v))
            if "PROFILE counts" in line:
                for k, v in KV_MS.findall(line):
                    stages.setdefault("cnt_" + k, float(v))
    return wall, stages


def examples_hash(binpath=None):
    files = sorted(glob.glob(os.path.join(ROOT, "examples/*.sa")))
    env = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
    tmp = tempfile.mkdtemp(prefix="hash137_")
    out = os.path.join(tmp, "o.wasm")
    h = hashlib.sha256()
    tot = 0
    fails = []
    for f in files:
        r = subprocess.run([binpath or os.path.join(BIN, "sa_wasm.exe"),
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


def ab(bin_a, bin_b, case):
    _, args = CASES[case]
    plain = {k: v for k, v in ENV.items() if k != "SA_PROFILE"}
    wa, wb = [], []
    for _ in range(21):
        wa.append(run(bin_a, args, env=plain)[0])
        wb.append(run(bin_b, args, env=plain)[0])
    ma, mb = statistics.median(wa), statistics.median(wb)
    print(f"{case} A/B interleaved median21: A {ma:.1f}ms B {mb:.1f}ms "
          f"delta {mb-ma:+.1f}ms ({(mb/ma-1)*100:+.1f}%)")


def main():
    plain = {k: v for k, v in ENV.items() if k != "SA_PROFILE"}
    for cname, (exe, args) in CASES.items():
        walls = [run(os.path.join(BIN, exe), args, env=plain)[0]
                 for _ in range(21)]
        print(f"{cname}: plain wall median21 "
              f"{statistics.median(walls):.1f}ms")
    for cname, (exe, args) in CASES.items():
        allstages = {}
        walls = []
        for _ in range(15):
            wall, stages = run(os.path.join(BIN, exe), args)
            walls.append(wall)
            for k, v in stages.items():
                allstages.setdefault(k, []).append(v)
        med = {k: statistics.median(v) for k, v in allstages.items()}
        print(f"{cname}: profile wall median15 "
              f"{statistics.median(walls):.1f}ms")
        for k, v in sorted(med.items(), key=lambda kv: -kv[1]):
            if v >= 0.5:
                print(f"  {k:<22} {v:8.1f}ms")


if __name__ == "__main__":
    if "--hash" in sys.argv:
        examples_hash(sys.argv[2] if len(sys.argv) > 2 else None)
    elif "--ab" in sys.argv:
        i = sys.argv.index("--ab")
        ab(sys.argv[i + 1], sys.argv[i + 2], sys.argv[i + 3])
    else:
        main()
