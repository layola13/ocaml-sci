#!/usr/bin/env python3
"""Compile-speed pricing round 3 (unit 106).

After unit101 (GC/classify/collect) and unit103 (slim sa_check /
sa_wasm), price what remains:
 1. interleaved wall medians, full sa vs slim commands
    (help / hello / string_index / 963 check + build-wasm);
 2. SA_PROFILE stage breakdown of the big cases (slim);
 3. aggregate stage sums over examples + corpus demos every-8th
    (423 inputs, same sample as units 93-101) via sa_check.

Usage: wasm_compile_pricing106.py [reps] [corpus_root] [--skip-agg]
"""
import glob
import os
import re
import statistics
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(ROOT, "_build/default/bin")
FULL = os.path.join(BIN, "main.exe")
CHECK = os.path.join(BIN, "sa_check.exe")
WASM = os.path.join(BIN, "sa_wasm.exe")
REPS = int(sys.argv[1]) if len(sys.argv) > 1 else 21
CORPUS = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser(
    "~/workspace/sci-corpus")
ENV = dict(os.environ, SA_STD_PATH=os.path.join(CORPUS, "sa_std"))
SI = os.path.join(ROOT, "examples/string_index.sa")
HELLO = os.path.join(ROOT, "examples/num_checked.sa")
D963 = os.path.join(CORPUS, "demos/js/963_stringbuf_mem_free/main.sa")
OUT = "/tmp/wasm_compile_pricing106.wasm"

CASES = [
    ("help", FULL, ["--help"], CHECK, ["--help"]),
    ("hello_check", FULL, ["check", HELLO], CHECK, ["check", HELLO]),
    ("si_check", FULL, ["check", SI], CHECK, ["check", SI]),
    ("963_check", FULL, ["check", D963], CHECK, ["check", D963]),
    ("si_build", FULL, ["build-wasm", SI, "-o", OUT],
     WASM, ["build-wasm", SI, "-o", OUT]),
    ("963_build", FULL, ["build-wasm", D963, "-o", OUT],
     WASM, ["build-wasm", D963, "-o", OUT]),
]


def wall():
    res = {(c, k): [] for c, *_ in CASES for k in ("full", "slim")}
    for _ in range(REPS):
        for cname, fb, fa, sb, sa in CASES:
            for kind, b, a in (("full", fb, fa), ("slim", sb, sa)):
                t0 = time.perf_counter()
                subprocess.run([b] + a, stdout=subprocess.DEVNULL,
                               stderr=subprocess.DEVNULL, env=ENV)
                res[(cname, kind)].append((time.perf_counter() - t0) * 1e3)
    print(f"interleaved wall medians ms, reps={REPS}")
    print(f"{'case':<12} {'full':>9} {'slim':>9} {'delta%':>8}")
    for cname, *_ in CASES:
        f = statistics.median(res[(cname, "full")])
        s = statistics.median(res[(cname, "slim")])
        print(f"{cname:<12} {f:9.1f} {s:9.1f} {(s/f-1)*100:7.1f}%")


STAGE = re.compile(r"\[profile\] (\S+) ([0-9.]+)s")
START = re.compile(r"startup_cpu\s+([0-9.]+)ms")
PROF = re.compile(r"^PROFILE (\S+)\s+([0-9.]+)ms")
DETAIL = re.compile(
    r"classify=([0-9.]+)s/\d+ collect_read=([0-9.]+)s resolve=([0-9.]+)s "
    r"read_io=([0-9.]+)s read_split=([0-9.]+)s import_scan=([0-9.]+)s "
    r"files=(\d+) bytes=(\d+) fold=([0-9.]+)s find_assign=([0-9.]+)s "
    r"classify_body=([0-9.]+)s assign_call=([0-9.]+)s "
    r"assign_op=([0-9.]+)s assign_other=([0-9.]+)s direct=([0-9.]+)s")
DETAIL_KEYS = ["classify", "collect_read", "resolve", "read_io",
               "read_split", "import_scan", "files", "bytes", "fold",
               "find_assign", "classify_body", "assign_call",
               "assign_op", "assign_other", "direct"]
VERIFY = re.compile(r"verify-body total ([0-9.]+)s .*process=([0-9.]+)s")


def profile(binpath, args):
    env = dict(ENV, SA_PROFILE="1")
    p = subprocess.run([binpath] + args, env=env,
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                       text=True)
    d = {}
    lines = []
    for line in p.stderr.splitlines():
        if "[profile]" in line or line.startswith("PROFILE"):
            lines.append(line.strip())
        m = START.search(line)
        if m:
            d["startup"] = float(m.group(1))
            continue
        m = PROF.match(line)
        if m and m.group(1) not in ("fn_phases", "sub", "counts"):
            d["P:" + m.group(1)] = float(m.group(2))
        m = STAGE.search(line)
        if m:
            d[m.group(1)] = d.get(m.group(1), 0.0) + float(m.group(2)) * 1e3
        m = DETAIL.search(line)
        if m:
            for k, v in zip(DETAIL_KEYS, m.groups()):
                d[k] = float(v) * (1 if k in ("files", "bytes") else 1e3)
        m = VERIFY.search(line)
        if m:
            d["verify-body"] = float(m.group(1)) * 1e3
            d["verify_process"] = float(m.group(2)) * 1e3
    return d, lines


def stages():
    for name, b, a in [("si_check", CHECK, ["check", SI]),
                       ("963_check", CHECK, ["check", D963]),
                       ("si_build", WASM, ["build-wasm", SI, "-o", OUT]),
                       ("963_build", WASM, ["build-wasm", D963, "-o", OUT])]:
        runs = [profile(b, a) for _ in range(5)]
        keys = sorted({k for d, _ in runs for k in d})
        med = {k: statistics.median([d.get(k, 0.0) for d, _ in runs])
               for k in keys}
        print(f"\n{name} SA_PROFILE median-of-5 ms: " +
              " ".join(f"{k}={med[k]:.1f}" for k in keys))
        for line in runs[0][1]:
            if line.startswith("PROFILE fn_phases") or \
               line.startswith("PROFILE sub") or \
               line.startswith("PROFILE counts"):
                print("   ", line)


def aggregate():
    examples = sorted(glob.glob(os.path.join(ROOT, "examples", "*.sa")))
    demos = sorted(glob.glob(os.path.join(
        CORPUS, "demos", "*", "*", "main.sa")))
    paths = examples + demos[::8]
    tot = {}
    t0 = time.perf_counter()
    for path in paths:
        d, _ = profile(CHECK, ["check", path])
        for k, v in d.items():
            tot[k] = tot.get(k, 0.0) + v
    wall_s = time.perf_counter() - t0
    print(f"\naggregate {len(paths)} inputs via sa_check, "
          f"wall {wall_s:.1f}s, stage sums ms:")
    for k in sorted(tot, key=lambda k: -tot[k]):
        print(f"  {k:<16} {tot[k]:9.1f}  per-proc {tot[k]/len(paths):6.2f}")


if __name__ == "__main__":
    wall()
    stages()
    if "--skip-agg" not in sys.argv:
        aggregate()
