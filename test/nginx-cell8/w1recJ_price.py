#!/usr/bin/env python3
# Futex spin candidate price (muse 62996): I1 vs SPIN256, ABBA c8+c32
# cpu/ctxt split, plus 24k raw-strace futex counts c8.
import os, re, sys, time, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload
HZ = os.sysconf("SC_CLK_TCK")
def cpu_split(pid):
    u = s = 0
    for tid in os.listdir(f"/proc/{pid}/task"):
        try:
            st = open(f"/proc/{pid}/task/{tid}/stat").read()
            f = st[st.rindex(")") + 2:].split()
            u += int(f[11]); s += int(f[12])
        except Exception: pass
    return u, s
def ctxt_split(pid):
    vol = inv = 0
    for tid in os.listdir(f"/proc/{pid}/task"):
        try:
            for line in open(f"/proc/{pid}/task/{tid}/status"):
                if line.startswith("voluntary_ctxt_switches:"): vol += int(line.split()[1])
                elif line.startswith("nonvoluntary_ctxt_switches:"): inv += int(line.split()[1])
        except Exception: pass
    return vol, inv
def measure(arm, binpath, conns, per):
    B.ARMS[arm]["bin"] = binpath
    p = B.start_server(arm)
    try:
        w = fixed_workload(B.ARMS[arm]["port"], 2, 200)
        assert w["bad"] == 0 and w["err"] == 0, f"warmup {arm} {w}"
        u0, s0 = cpu_split(p.pid); v0, i0 = ctxt_split(p.pid)
        r = fixed_workload(B.ARMS[arm]["port"], conns, per)
        u1, s1 = cpu_split(p.pid); v1, i1 = ctxt_split(p.pid)
        n = r["ok"]
        return {"ok": n, "bad": r["bad"], "err": r["err"],
                "rps": round(n / r["wall"]),
                "cpu_s_per_1k": round(((u1-u0)+(s1-s0)) / HZ / n * 1000, 4),
                "utime_s_per_1k": round((u1-u0) / HZ / n * 1000, 4),
                "stime_s_per_1k": round((s1-s0) / HZ / n * 1000, 4),
                "ctxt_vol_per_1k": round((v1-v0) / n * 1000),
                "ctxt_inv_per_1k": round((i1-i0) / n * 1000),
                "threads": len(os.listdir(f"/proc/{p.pid}/task"))}
    finally: B.stop_server(p)

HERE = os.path.dirname(os.path.abspath(__file__))
RUN = B.RUN
ARMS = {"I1": f"{RUN}/slanginx-ours-w1I1", "J1": f"{RUN}/slanginx-ours-w1J1", "J2": f"{RUN}/slanginx-ours-w1J2"}

out = {}
for conns, per in ((8, 3000), (32, 1500)):
    rows = []
    for pair in range(2):
        order = ["I1", "J1", "J2"] if pair % 2 == 0 else ["J2", "J1", "I1"]
        for name in order:
            m = measure("ours", ARMS[name], conns, per)
            m["arm"] = name; m["pair"] = pair
            rows.append(m)
            print(f"c{conns} pair{pair} {name}: {json.dumps(m)}", flush=True)
    out[f"c{conns}"] = rows

RQ_LO, RQ_HI = 0x2183b360, 0x2183b460
def futex_run(tag, binpath):
    wrap = f"/tmp/futexspin-{tag}.sh"; raw = f"/tmp/futexspin-{tag}.raw"
    with open(wrap, "w") as f:
        f.write(f"#!/bin/bash\nexec strace -f -o {raw} -e trace=futex,poll {binpath} \"$@\"\n")
    os.chmod(wrap, 0o755)
    orig = B.ARMS["ours"]["bin"]; B.ARMS["ours"]["bin"] = wrap
    p = B.start_server("ours")
    try:
        r = fixed_workload(B.ARMS["ours"]["port"], 8, 3000)
    finally:
        B.stop_server(p); B.ARMS["ours"]["bin"] = orig
    time.sleep(1)
    pend = {}; agg = {}
    pat_start = re.compile(r"^(\d+)\s+futex\(0x([0-9a-f]+), ([A-Z_]+)")
    pat_res = re.compile(r"^(\d+)\s+<\.\.\. futex resumed>\)\s+=\s+(-?\d+)(?:\s+(\w+))?")
    pat_full = re.compile(r"^(\d+)\s+futex\(0x([0-9a-f]+), ([A-Z_]+).*?\)\s+=\s+(-?\d+)(?:\s+(\w+))?")
    polls = 0
    for line in open(raw, errors="replace"):
        if "poll(" in line: polls += 1
        m = pat_res.match(line)
        if m:
            pid, ret, err = m.groups()
            if pid in pend:
                a, op = pend.pop(pid); k = (a, op, err or ret); agg[k] = agg.get(k, 0) + 1
            continue
        m = pat_full.match(line)
        if m:
            pid, a, op, ret, err = m.groups(); k = (a, op, err or ret); agg[k] = agg.get(k, 0) + 1
            continue
        m = pat_start.match(line)
        if m and "unfinished" in line:
            pid, a, op = m.groups(); pend[pid] = (a, op)
    fold = {}
    for (a, op, r_), v in agg.items():
        sym = "rq_count" if RQ_LO <= int(a, 16) < RQ_HI else a
        fold[(sym, op, r_)] = fold.get((sym, op, r_), 0) + v
    tot = sum(fold.values())
    print(f"== {tag} ok {r['ok']} futex {tot} ({tot/r['ok']:.3f}/req) poll {polls}", flush=True)
    return {"tag": tag, "ok": r["ok"], "futex": tot, "polls": polls,
            "breakdown": {f"{k[0]}|{k[1]}|{k[2]}": v for k, v in fold.items()}}

fx = []
for i in range(2):
    fx.append(futex_run(f"I1-{i}", ARMS["I1"]))
    fx.append(futex_run(f"J1-{i}", ARMS["J1"]))
    fx.append(futex_run(f"J2-{i}", ARMS["J2"]))
out["futex24k"] = fx
json.dump(out, open(os.path.join(HERE, "w1recJ_price.json"), "w"), indent=1)
print("J PRICE DONE")
