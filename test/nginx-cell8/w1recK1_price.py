#!/usr/bin/env python3
# Segment K1 (muse 63071): J2 vs K1 paired utime split + RSS slope soak.
import os, sys, json, time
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
def rss_kb(pid):
    for line in open(f"/proc/{pid}/status"):
        if line.startswith("VmRSS:"): return int(line.split()[1])
    return 0
def measure(arm, binpath, conns, per):
    B.ARMS[arm]["bin"] = binpath
    p = B.start_server(arm)
    try:
        w = fixed_workload(B.ARMS[arm]["port"], 2, 200)
        assert w["bad"] == 0 and w["err"] == 0, f"warmup {arm} {w}"
        u0, s0 = cpu_split(p.pid)
        r = fixed_workload(B.ARMS[arm]["port"], conns, per)
        u1, s1 = cpu_split(p.pid)
        n = r["ok"]
        return {"ok": n, "bad": r["bad"], "err": r["err"], "rps": round(n / r["wall"]),
                "cpu_s_per_1k": round(((u1-u0)+(s1-s0)) / HZ / n * 1000, 4),
                "utime_s_per_1k": round((u1-u0) / HZ / n * 1000, 4),
                "stime_s_per_1k": round((s1-s0) / HZ / n * 1000, 4)}
    finally: B.stop_server(p)
HERE = os.path.dirname(os.path.abspath(__file__)); RUN = B.RUN
ARMS = {"J2": f"{RUN}/slanginx-ours-w1J2", "K1": f"{RUN}/slanginx-ours-w1K1"}
out = {}
for conns, per in ((8, 3000), (32, 1500)):
    rows = []
    for pair in range(2):
        order = ["J2", "K1"] if pair % 2 == 0 else ["K1", "J2"]
        for name in order:
            m = measure("ours", ARMS[name], conns, per); m["arm"] = name; m["pair"] = pair
            rows.append(m); print(f"c{conns} pair{pair} {name}: {json.dumps(m)}", flush=True)
    out[f"c{conns}"] = rows
# RSS slope: 5 x 24k c8 on K1, leak check for elided frees
B.ARMS["ours"]["bin"] = ARMS["K1"]
p = B.start_server("ours")
try:
    fixed_workload(B.ARMS["ours"]["port"], 2, 200)
    samples = [rss_kb(p.pid)]
    for i in range(5):
        r = fixed_workload(B.ARMS["ours"]["port"], 8, 3000)
        samples.append(rss_kb(p.pid))
        print(f"rss round{i} ok={r['ok']} rss_kb={samples[-1]}", flush=True)
    out["rss_kb_K1"] = samples
finally: B.stop_server(p)
json.dump(out, open(os.path.join(HERE, "w1recK1_price.json"), "w"), indent=1)
print("DONE")
