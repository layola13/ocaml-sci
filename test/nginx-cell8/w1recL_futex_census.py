#!/usr/bin/env python3
# Segment L (muse 63159): post-J futex residual census on K1 binary.
# Raw strace -f, fold futex by uaddr -> nearest nm symbol, c8 + c32.
import os, re, sys, time, json, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = f"{B.RUN}/slanginx-ours-w1L1"

syms = []
for line in subprocess.run(["nm", BIN], capture_output=True, text=True).stdout.splitlines():
    p = line.split()
    if len(p) == 3:
        try:
            syms.append((int(p[0], 16), p[2]))
        except ValueError:
            pass
syms.sort()

def symname(addr):
    lo, hi = 0, len(syms) - 1
    best = None
    while lo <= hi:
        mid = (lo + hi) // 2
        if syms[mid][0] <= addr:
            best = syms[mid]
            lo = mid + 1
        else:
            hi = mid - 1
    if best and addr - best[0] < 0x1000:
        return f"{best[1]}+{addr - best[0]:#x}"
    return hex(addr)

def parse(raw):
    pend, agg, polls = {}, {}, 0
    pat_start = re.compile(r"^(\d+)\s+futex\(0x([0-9a-f]+), ([A-Z_]+)")
    pat_res = re.compile(r"^(\d+)\s+<\.\.\. futex resumed>\)\s+=\s+(-?\d+)(?:\s+(\w+))?")
    pat_full = re.compile(r"^(\d+)\s+futex\(0x([0-9a-f]+), ([A-Z_]+).*?\)\s+=\s+(-?\d+)(?:\s+(\w+))?")
    for line in open(raw, errors="replace"):
        body = line.split(" ", 1)[-1]
        if body.startswith("poll("):
            polls += 1
            continue
        m = pat_res.match(line)
        if m:
            pid, ret, err = m.groups()
            if pid in pend:
                addr, op = pend.pop(pid)
                k = (symname(int(addr, 16)), op, err or ret)
                agg[k] = agg.get(k, 0) + 1
            continue
        m = pat_full.match(line)
        if m:
            pid, addr, op, ret, err = m.groups()
            k = (symname(int(addr, 16)), op, err or ret)
            agg[k] = agg.get(k, 0) + 1
            continue
        m = pat_start.match(line)
        if m and "unfinished" in line:
            pid, addr, op = m.groups()
            pend[pid] = (addr, op)
    return polls, agg

def run(tag, conc, per):
    wrap = f"/tmp/futexL-{tag}.sh"
    raw = f"/tmp/futexL-{tag}.raw"
    with open(wrap, "w") as f:
        f.write(f"#!/bin/bash\nexec strace -f -o {raw} -e trace=futex,poll {BIN} \"$@\"\n")
    os.chmod(wrap, 0o755)
    orig = B.ARMS["ours"]["bin"]
    B.ARMS["ours"]["bin"] = wrap
    p = B.start_server("ours")
    t0 = time.time()
    try:
        r = fixed_workload(B.ARMS["ours"]["port"], conc, per)
    finally:
        B.stop_server(p)
        B.ARMS["ours"]["bin"] = orig
    wall = time.time() - t0
    time.sleep(1)
    polls, fold = parse(raw)
    tot = sum(fold.values())
    print(f"== {tag} ok {r['ok']} bad {r['bad']} err {r['err']} wall {wall:.1f}s futex {tot} ({tot/r['ok']:.3f}/req) poll {polls} ({polls/r['ok']:.2f}/req)", flush=True)
    for k in sorted(fold, key=lambda k: -fold[k])[:14]:
        print(f"   {fold[k]:7d} {fold[k]/r['ok']:.3f}/req {k}", flush=True)
    return {"tag": tag, "conc": conc, "ok": r["ok"], "bad": r["bad"], "err": r["err"],
            "wall_s": round(wall, 1), "futex": tot, "polls": polls,
            "breakdown": {f"{k[0]}|{k[1]}|{k[2]}": v for k, v in fold.items()}}

results = [run("L1-c8", 8, 3000), run("L1-c32", 32, 1500)]
with open(os.path.join(HERE, "w1recL1_futex_census.json"), "w") as f:
    json.dump(results, f, indent=1)
print("FUTEX CENSUS DONE")
