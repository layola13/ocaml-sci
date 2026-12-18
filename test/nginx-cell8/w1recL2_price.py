#!/usr/bin/env python3
# L2 candidate prep (awaiting muse ruling): outcome_init zero-loop removal.
# Paired cpu split, L2base (unmodified main.sla, sla route) vs L2.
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
        except Exception:
            pass
    return u, s

def measure(binpath, conns, per):
    B.ARMS["ours"]["bin"] = binpath
    p = B.start_server("ours")
    try:
        w = fixed_workload(B.ARMS["ours"]["port"], 2, 200)
        assert w["bad"] == 0 and w["err"] == 0, f"warmup {w}"
        u0, s0 = cpu_split(p.pid)
        r = fixed_workload(B.ARMS["ours"]["port"], conns, per)
        u1, s1 = cpu_split(p.pid)
        n = r["ok"]
        return {"ok": n, "bad": r["bad"], "err": r["err"], "rps": round(n / r["wall"]),
                "cpu_s_per_1k": round(((u1-u0)+(s1-s0)) / HZ / n * 1000, 4),
                "utime_s_per_1k": round((u1-u0) / HZ / n * 1000, 4),
                "stime_s_per_1k": round((s1-s0) / HZ / n * 1000, 4)}
    finally:
        B.stop_server(p)

HERE = os.path.dirname(os.path.abspath(__file__)); RUN = B.RUN
ARMS = {"L2base": f"{RUN}/slanginx-ours-w1L2base", "L2": f"{RUN}/slanginx-ours-w1L2"}
out = {}
for conns, per in ((8, 3000), (32, 1500)):
    rows = []
    for pair in range(2):
        order = ["L2base", "L2"] if pair % 2 == 0 else ["L2", "L2base"]
        for name in order:
            m = measure(ARMS[name], conns, per); m["arm"] = name; m["pair"] = pair
            rows.append(m); print(f"c{conns} pair{pair} {name}: {json.dumps(m)}", flush=True)
    out[f"c{conns}"] = rows
with open(os.path.join(HERE, "w1recL2_price.json"), "w") as f:
    json.dump(out, f, indent=1)
print("L2 PRICE DONE")
