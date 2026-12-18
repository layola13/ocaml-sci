#!/usr/bin/env python3
# Futex-rise investigation (muse 62996), 24k paired raw-strace rerun:
# settle whether I1 truly raised futex/req vs CLK or the -c window
# was load variance. Alternating CLK,I1,CLK,I1 same window.
import os, re, sys, time, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload

HERE = os.path.dirname(os.path.abspath(__file__))
RQ_LO, RQ_HI = 0x2183b360, 0x2183b460

def parse(raw):
    pend = {}
    agg = {}
    polls = 0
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
                k = (addr, op, err or ret); agg[k] = agg.get(k, 0) + 1
            continue
        m = pat_full.match(line)
        if m:
            pid, addr, op, ret, err = m.groups()
            k = (addr, op, err or ret); agg[k] = agg.get(k, 0) + 1
            continue
        m = pat_start.match(line)
        if m and "unfinished" in line:
            pid, addr, op = m.groups(); pend[pid] = (addr, op)
    fold = {}
    for (a, op, r), v in agg.items():
        ai = int(a, 16)
        sym = "rq_count" if RQ_LO <= ai < RQ_HI else a
        fold[(sym, op, r)] = fold.get((sym, op, r), 0) + v
    return polls, fold

def run(tag, binpath):
    wrap = f"/tmp/futex24-{tag}.sh"
    raw = f"/tmp/futex24-{tag}.raw"
    with open(wrap, "w") as f:
        f.write(f"#!/bin/bash\nexec strace -f -o {raw} -e trace=futex,poll {binpath} \"$@\"\n")
    os.chmod(wrap, 0o755)
    orig = B.ARMS["ours"]["bin"]
    B.ARMS["ours"]["bin"] = wrap
    p = B.start_server("ours")
    t0 = time.time()
    try:
        r = fixed_workload(B.ARMS["ours"]["port"], 8, 3000)
    finally:
        B.stop_server(p)
        B.ARMS["ours"]["bin"] = orig
    wall = time.time() - t0
    time.sleep(1)
    polls, fold = parse(raw)
    tot = sum(fold.values())
    print(f"== {tag} ok {r['ok']} bad {r['bad']} err {r['err']} wall {wall:.1f}s futex {tot} ({tot/r['ok']:.3f}/req) poll {polls} ({polls/r['ok']:.2f}/req)", flush=True)
    for k in sorted(fold, key=lambda k: -fold[k])[:10]:
        print(f"   {fold[k]:7d} {k}", flush=True)
    return {"tag": tag, "ok": r["ok"], "wall_s": round(wall, 1), "futex": tot,
            "polls": polls, "breakdown": {f"{k[0]}|{k[1]}|{k[2]}": v for k, v in fold.items()}}

results = []
for i in range(2):
    results.append(run(f"CLK{i}", f"{B.RUN}/slanginx-ours-clock"))
    results.append(run(f"I1-{i}", f"{B.RUN}/slanginx-ours-w1I1"))
with open(os.path.join(HERE, "w1recFutex_probe24k.json"), "w") as f:
    json.dump(results, f, indent=1)
print("FUTEX 24K DONE")
