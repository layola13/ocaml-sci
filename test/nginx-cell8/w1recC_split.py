#!/usr/bin/env python3
# utime/stime split at c8/c32: ours (OURS_BIN) vs GT.
import os, sys, time, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload, HZ

def ticks(pid):
    u = s = 0
    for tid in os.listdir(f"/proc/{pid}/task"):
        try:
            t = open(f"/proc/{pid}/task/{tid}/stat").read()
            f = t[t.rindex(")") + 2:].split()
            u += int(f[11]); s += int(f[12])
        except Exception:
            pass
    return u, s

def run(arm, name, conns, per):
    p = B.start_server(arm)
    try:
        fixed_workload(B.ARMS[arm]["port"], 4, 250)
        time.sleep(0.3)
        u0, s0 = ticks(p.pid)
        r = fixed_workload(B.ARMS[arm]["port"], conns, per)
        u1, s1 = ticks(p.pid)
        k = r["ok"] / 1000
        out = {"arm": arm, "variant": name, "ok": r["ok"], "bad": r["bad"],
               "err": r["err"], "rps": round(r["ok"] / r["wall"]),
               "utime_1k": round((u1 - u0) / HZ / k, 4),
               "stime_1k": round((s1 - s0) / HZ / k, 4)}
        print(json.dumps(out), flush=True)
        return out
    finally:
        B.stop_server(p)

B.ARMS["ours"]["bin"] = os.environ.get("OURS_BIN", B.ARMS["ours"]["bin"])
res = []
for conns, per in [(8, 3000), (32, 1000)]:
    for arm in ["ours", "gt", "gt", "ours"]:
        res.append(run(arm, f"c{conns}", conns, per))
json.dump(res, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "w1recC_split.json"), "w"), indent=1)
print("SPLIT DONE")
