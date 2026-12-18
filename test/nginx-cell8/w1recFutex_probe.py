#!/usr/bin/env python3
# Futex-rise investigation (muse 62996): per-address/op/return futex
# breakdown for CLK vs I1 vs GT under a small W1 workload.
import os, re, subprocess, sys, time, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload

HERE = os.path.dirname(os.path.abspath(__file__))

def symbols(binpath):
    out = subprocess.run(["nm", binpath], capture_output=True, text=True).stdout
    syms = {}
    for line in out.splitlines():
        parts = line.split()
        if len(parts) == 3:
            try:
                syms[int(parts[0], 16)] = parts[2]
            except ValueError:
                pass
    return syms

def run(name, binpath, arm="ours"):
    wrap = f"/tmp/futexprobe-{name}.sh"
    raw = f"/tmp/futexprobe-{name}.raw"
    with open(wrap, "w") as f:
        f.write(f"#!/bin/bash\nexec strace -f -o {raw} -e trace=futex,poll {binpath} \"$@\"\n")
    os.chmod(wrap, 0o755)
    orig = B.ARMS[arm]["bin"]
    B.ARMS[arm]["bin"] = wrap
    p = B.start_server(arm)
    try:
        r = fixed_workload(B.ARMS[arm]["port"], 8, 500)
        print(name, "workload", r["ok"], r["bad"], r["err"], flush=True)
    finally:
        B.stop_server(p)
        B.ARMS[arm]["bin"] = orig
    time.sleep(1)
    syms = symbols(binpath)
    # futex(0xADDR, OP, VAL, ...) = RET  /  = -1 EAGAIN (...)
    pat = re.compile(r"futex\(0x([0-9a-f]+), ([A-Z_]+)(?:, (\d+))?.*?\)\s+=\s+(-?\d+)(?:\s+(\w+))?")
    agg = {}
    polls = 0
    with open(raw, errors="replace") as f:
        for line in f:
            if "poll(" in line:
                polls += 1
                continue
            m = pat.search(line)
            if not m:
                continue
            addr, op, val, ret, err = m.groups()
            a = int(addr, 16)
            sym = syms.get(a, f"0x{addr}")
            key = (sym, op, err or ret)
            agg[key] = agg.get(key, 0) + 1
    total = sum(agg.values())
    print(f"== {name} futex total {total} polls {polls} ok {r['ok']}")
    for k in sorted(agg, key=lambda k: -agg[k]):
        print(f"  {agg[k]:7d}  {k[0]:32s} {k[1]:24s} ret={k[2]}")
    return {"arm": name, "ok": r["ok"], "futex_total": total, "polls": polls,
            "breakdown": {f"{k[0]}|{k[1]}|{k[2]}": v for k, v in agg.items()}}

results = []
results.append(run("CLK", f"{B.RUN}/slanginx-ours-clock"))
results.append(run("I1", f"{B.RUN}/slanginx-ours-w1I1"))
results.append(run("GT", f"{B.RUN}/slanginx-gt-baseline9", arm="gt"))
with open(os.path.join(HERE, "w1recFutex_probe.json"), "w") as f:
    json.dump(results, f, indent=1)
print("FUTEX PROBE DONE")
