#!/usr/bin/env python3
# Segment F (muse 62283): fresh GT-arm price with baseline-CPU GT
# (slanginx-gt-baseline9, bin9) vs E4 ours, same-window ABBA pairs.
# c8 + c32 fixed workloads (/hello.txt); cpu_s/1k utime/stime split,
# ctxt/1k, rps. Every response byte-checked by fixed_workload.
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload, ctxt_switches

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

def measure(arm, binpath, conns, per):
    B.ARMS[arm]["bin"] = binpath
    p = B.start_server(arm)
    try:
        w = fixed_workload(B.ARMS[arm]["port"], 2, 200)
        assert w["bad"] == 0 and w["err"] == 0, f"warmup {arm} {w}"
        u0, s0 = cpu_split(p.pid); x0 = ctxt_switches(p.pid)
        r = fixed_workload(B.ARMS[arm]["port"], conns, per)
        u1, s1 = cpu_split(p.pid); x1 = ctxt_switches(p.pid)
        n = r["ok"]
        return {"ok": n, "bad": r["bad"], "err": r["err"],
                "rps": round(n / r["wall"]),
                "cpu_s_per_1k": round(((u1-u0)+(s1-s0)) / HZ / n * 1000, 4),
                "utime_s_per_1k": round((u1-u0) / HZ / n * 1000, 4),
                "stime_s_per_1k": round((s1-s0) / HZ / n * 1000, 4),
                "ctxt_per_1k": round((x1-x0) / n * 1000)}
    finally:
        B.stop_server(p)

RUN = B.RUN
ARMS = {"GT9": ("gt", f"{RUN}/slanginx-gt-baseline9"),
        "E4": ("ours", f"{RUN}/slanginx-ours-w1E4")}
out = {}
for conns, per in ((8, 3000), (32, 1500)):
    rows = []
    for pair in range(2):
        order = ["GT9", "E4"] if pair % 2 == 0 else ["E4", "GT9"]
        for name in order:
            arm, binpath = ARMS[name]
            m = measure(arm, binpath, conns, per)
            m["arm"] = name; m["pair"] = pair
            rows.append(m)
            print(f"c{conns} pair{pair} {name}: {json.dumps(m)}", flush=True)
    out[f"c{conns}"] = rows
json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                 "w1recF_gt_price.json"), "w"), indent=1)
print("F GT PRICE DONE")
