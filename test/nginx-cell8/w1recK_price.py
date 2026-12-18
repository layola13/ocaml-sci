#!/usr/bin/env python3
# Segment K (muse 63071): utime residual. J2 vs GT paired utime/stime split
# + full syscall counts per req (strace -c style via raw count).
import os, re, sys, time, json, collections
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
        return {"ok": n, "bad": r["bad"], "err": r["err"], "rps": round(n / r["wall"]),
                "cpu_s_per_1k": round(((u1-u0)+(s1-s0)) / HZ / n * 1000, 4),
                "utime_s_per_1k": round((u1-u0) / HZ / n * 1000, 4),
                "stime_s_per_1k": round((s1-s0) / HZ / n * 1000, 4),
                "ctxt_vol_per_1k": round((v1-v0) / n * 1000),
                "ctxt_inv_per_1k": round((i1-i0) / n * 1000)}
    finally: B.stop_server(p)

HERE = os.path.dirname(os.path.abspath(__file__)); RUN = B.RUN
ARMS = {"J2": ("ours", f"{RUN}/slanginx-ours-w1J2"), "GT": ("gt", f"{RUN}/slanginx-gt-llvm")}
out = {}
for conns, per in ((8, 3000), (32, 1500)):
    rows = []
    for pair in range(2):
        order = ["J2", "GT"] if pair % 2 == 0 else ["GT", "J2"]
        for name in order:
            arm, bp = ARMS[name]
            m = measure(arm, bp, conns, per); m["arm"] = name; m["pair"] = pair
            rows.append(m); print(f"c{conns} pair{pair} {name}: {json.dumps(m)}", flush=True)
    out[f"c{conns}"] = rows

# syscall census 24k c8 via strace -f -c? raw count by name (entry lines)
def census(tag, arm, binpath):
    wrap = f"/tmp/kcensus-{tag}.sh"; raw = f"/tmp/kcensus-{tag}.raw"
    with open(wrap, "w") as f:
        f.write(f"#!/bin/bash\nexec strace -f -o {raw} {binpath} \"$@\"\n")
    os.chmod(wrap, 0o755)
    orig = B.ARMS[arm]["bin"]; B.ARMS[arm]["bin"] = wrap
    p = B.start_server(arm)
    try: r = fixed_workload(B.ARMS[arm]["port"], 8, 3000)
    finally: B.stop_server(p); B.ARMS[arm]["bin"] = orig
    time.sleep(1)
    cnt = collections.Counter()
    pat = re.compile(r"^\d+\s+(\w+)\(")
    for line in open(raw, errors="ignore"):
        m = pat.match(line)
        if m: cnt[m.group(1)] += 1
    n = r["ok"]
    per = {k: round(v / n, 3) for k, v in cnt.most_common(20)}
    print(f"census {tag} ok={n} per_req={json.dumps(per)}", flush=True)
    return {"ok": n, "per_req": per}
out["census"] = [census("J2", "ours", ARMS["J2"][1]), census("GT", "gt", ARMS["GT"][1])]
json.dump(out, open(os.path.join(HERE, "w1recK_price.json"), "w"), indent=1)
print("DONE")
