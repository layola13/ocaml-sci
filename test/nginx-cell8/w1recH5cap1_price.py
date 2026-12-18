#!/usr/bin/env python3
# prof10 prep (post-G, awaiting muse ruling): G1 head vs GT baseline9,
# same-window ABBA c8+c32, cpu split + voluntary/involuntary ctxt split.
import os, sys, json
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
RUN = B.RUN
ARMS = {"G1": ("ours", f"{RUN}/slanginx-ours-w1G1"),
        "H5cap2": ("ours", f"{RUN}/slanginx-ours-w1H5"),
        "H5cap1": ("ours", f"{RUN}/slanginx-ours-w1H5cap1")}
out = {}
for conns, per in ((8, 3000), (32, 1500)):
    rows = []
    for pair in range(2):
        order = ["G1", "H5cap2", "H5cap1"] if pair % 2 == 0 else ["H5cap1", "H5cap2", "G1"]
        for name in order:
            arm, binpath = ARMS[name]
            m = measure(arm, binpath, conns, per)
            m["arm"] = name; m["pair"] = pair
            rows.append(m)
            print(f"c{conns} pair{pair} {name}: {json.dumps(m)}", flush=True)
    out[f"c{conns}"] = rows
json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "w1recH5cap1_price.json"), "w"), indent=1)
print("H5CAP1 PRICE DONE")
