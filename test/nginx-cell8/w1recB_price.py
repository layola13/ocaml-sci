#!/usr/bin/env python3
"""W1 recovery segment B pricing (muse 61658): per-request path cost.

Prices, per arm (ours A3 binary vs GT LLVM), under W1 keep-alive:
- server CPU seconds per 1000 requests (sum utime+stime over all
  server threads from /proc/<pid>/task/*/stat, fixed request count)
- voluntary context switches per 1000 requests (sum over threads)
- syscall counts per 1000 requests via strace -f -c from launch
  (structural counts; strace timing distortion does not affect counts)
- /proc syscall sampling shares during the main variant (round-B method)
Sensitivity variants split the two candidate costs:
- big-head variant (+~1400B headers) prices head-parse slope
- c1 / c32 variants price claim-scan scaling with parked-fd count
Every response byte-checked via bench_cell8.check; bad/err counted.
"""
import collections, hashlib, json, os, resource, socket, subprocess, sys, threading, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B

CELL8 = os.path.dirname(os.path.abspath(__file__))
RUN = B.RUN
B.ARMS["ours"]["bin"] = os.environ.get("OURS_BIN", f"{RUN}/slanginx-ours-w1A3")
HZ = os.sysconf("SC_CLK_TCK")

BIGHEAD = b"".join(b"X-Pad-%02d: %s\r\n" % (i, b"p" * 90) for i in range(14))

def req_bytes2(path, big=False):
    pad = BIGHEAD if big else b""
    return (f"GET {path} HTTP/1.1\r\nHost: 127.0.0.1\r\n".encode() + pad + b"\r\n")

def cpu_ticks(pid):
    tot = 0
    for tid in os.listdir(f"/proc/{pid}/task"):
        try:
            s = open(f"/proc/{pid}/task/{tid}/stat").read()
            f = s[s.rindex(")") + 2:].split()
            tot += int(f[11]) + int(f[12])  # utime+stime (fields 14,15 -> idx 11,12 after comm)
        except Exception:
            pass
    return tot

def ctxt_switches(pid):
    tot = 0
    for tid in os.listdir(f"/proc/{pid}/task"):
        try:
            for line in open(f"/proc/{pid}/task/{tid}/status"):
                if line.startswith("voluntary_ctxt_switches:"):
                    tot += int(line.split()[1])
        except Exception:
            pass
    return tot

def fixed_workload(port, conns, per_conn, big=False, path="/hello.txt"):
    ok = [0] * conns; bad = [0] * conns; err = [0] * conns
    def worker(i):
        try:
            c = B.Conn(port)
            for _ in range(per_conn):
                c.s.sendall(req_bytes2(path, big))
                st, body = c.read_resp()
                if B.check(path, st, body): ok[i] += 1
                else: bad[i] += 1
            c.close()
        except Exception:
            err[i] += 1
    ts = [threading.Thread(target=worker, args=(i,)) for i in range(conns)]
    t0 = time.time()
    for t in ts: t.start()
    for t in ts: t.join()
    return {"ok": sum(ok), "bad": sum(bad), "err": sum(err), "wall": time.time() - t0}

SYS = {0:"read",1:"write",7:"poll",17:"pread64",35:"nanosleep",44:"sendto",
       45:"recvfrom",46:"sendmsg",47:"recvmsg",54:"setsockopt",202:"futex",
       230:"clock_nanosleep",232:"epoll_wait",270:"pselect6",271:"ppoll",
       288:"accept4",281:"epoll_pwait",24:"sched_yield",3:"close",257:"openat",
       5:"fstat",262:"newfstatat",21:"access"}

def sample(pid, dur, out):
    counts = collections.Counter(); n = 0
    t_end = time.time() + dur
    while time.time() < t_end:
        try: tids = os.listdir(f"/proc/{pid}/task")
        except Exception: break
        for tid in tids:
            try:
                sc = open(f"/proc/{pid}/task/{tid}/syscall").read().split()
                if not sc: continue
                if sc[0] == "running":
                    counts["running"] += 1
                else:
                    counts[SYS.get(int(sc[0]), sc[0])] += 1
                n += 1
            except Exception:
                pass
        time.sleep(0.02)
    out["samples"] = n; out["dist"] = dict(counts)

def run_variant(arm, name, conns, per_conn, big=False, do_sample=False):
    p = B.start_server(arm)
    try:
        fixed_workload(B.ARMS[arm]["port"], 4, 250, big)
        time.sleep(0.3)
        c0 = cpu_ticks(p.pid); s0 = ctxt_switches(p.pid)
        samp = {}
        th = None
        if do_sample:
            th = threading.Thread(target=sample, args=(p.pid, 25, samp)); th.start()
        r = fixed_workload(B.ARMS[arm]["port"], conns, per_conn, big)
        c1 = cpu_ticks(p.pid); s1 = ctxt_switches(p.pid)
        if th: th.join()
        cpu_s = (c1 - c0) / HZ
        per1k = cpu_s / (r["ok"] / 1000) if r["ok"] else -1
        sw1k = (s1 - s0) / (r["ok"] / 1000) if r["ok"] else -1
        r.update({"arm": arm, "variant": name, "cpu_s": cpu_s,
                  "cpu_s_per_1k": per1k, "ctxt_per_1k": sw1k,
                  "rps": r["ok"] / r["wall"] if r["wall"] else 0,
                  "nthreads": len(os.listdir(f"/proc/{p.pid}/task"))})
        if samp:
            tot = sum(samp["dist"].values())
            r["sample"] = {"samples": samp["samples"],
                           "shares": {k: round(100 * v / tot, 1) for k, v in
                                      sorted(samp["dist"].items(), key=lambda x: -x[1])}}
        print(f"{arm} {name}: ok={r['ok']} bad={r['bad']} err={r['err']} "
              f"rps={r['rps']:.0f} cpu_s/1k={per1k:.4f} ctxt/1k={sw1k:.0f}", flush=True)
        return r
    finally:
        B.stop_server(p)

def strace_counts(arm, conns=4, per_conn=1000):
    a = B.ARMS[arm]
    env = dict(os.environ); env.update(a["env"]); env["SLANGINX_CONFIG"] = a["cfg"]
    outf = f"{CELL8}/w1recB_strace_{arm}.txt"
    def cap():
        resource.setrlimit(resource.RLIMIT_AS, (6 << 30, 6 << 30))
    log = open(f"{RUN}/logs/bench-{arm}-server.log", "ab")
    p = subprocess.Popen(["strace", "-f", "-c", "-o", outf, a["bin"]],
                         cwd=RUN, env=env, stdout=log, stderr=subprocess.STDOUT,
                         preexec_fn=cap, start_new_session=True)
    p._arm = arm
    try:
        for _ in range(200):
            try:
                c = B.Conn(a["port"]); st, body = c.get("/hello.txt"); c.close()
                if st == 200: break
            except Exception:
                time.sleep(0.05)
        r = fixed_workload(a["port"], conns, per_conn, False)
        time.sleep(0.3)
        B.stop_server(p)
        time.sleep(0.5)
        counts = {}
        for line in open(outf):
            parts = line.split()
            if len(parts) >= 6 and parts[-1] not in ("syscall", "total") and parts[3].isdigit():
                counts[parts[-1]] = int(parts[3])
        per1k = {k: round(v / (r["ok"] / 1000), 1) for k, v in
                 sorted(counts.items(), key=lambda x: -x[1])[:14]} if r["ok"] else {}
        print(f"{arm} strace: ok={r['ok']} bad={r['bad']} per1k={per1k}", flush=True)
        return {"arm": arm, "ok": r["ok"], "bad": r["bad"], "err": r["err"],
                "counts": counts, "per_1k": per1k, "file": outf}
    finally:
        try: B.stop_server(p)
        except Exception: pass

def main():
    smoke = "--smoke" in sys.argv
    results = {"ts": time.strftime("%F %T"), "hz": HZ,
               "ours_bin_md5": hashlib.md5(open(B.ARMS["ours"]["bin"], "rb").read()).hexdigest(),
               "variants": [], "strace": []}
    if smoke:
        for arm in ["ours", "gt"]:
            results["variants"].append(run_variant(arm, "smoke_c2", 2, 200))
        print(json.dumps(results, indent=1)); return
    plan = [("ours", "c8_small", 8, 3000, False, True),
            ("gt", "c8_small", 8, 3000, False, True),
            ("gt", "c8_small_r2", 8, 3000, False, False),
            ("ours", "c8_small_r2", 8, 3000, False, False),
            ("ours", "c8_bighead", 8, 3000, True, False),
            ("gt", "c8_bighead", 8, 3000, True, False),
            ("ours", "c1_small", 1, 6000, False, False),
            ("gt", "c1_small", 1, 6000, False, False),
            ("ours", "c32_small", 32, 1000, False, False),
            ("gt", "c32_small", 32, 1000, False, False)]
    for arm, name, conns, per, big, smp in plan:
        results["variants"].append(run_variant(arm, name, conns, per, big, smp))
    for arm in ["ours", "gt"]:
        results["strace"].append(strace_counts(arm))
    out = f"{CELL8}/w1recB_price.json"
    json.dump(results, open(out, "w"), indent=1)
    print(f"PRICE DONE {out} md5={hashlib.md5(open(out,'rb').read()).hexdigest()}", flush=True)
    for v in results["variants"]:
        print(f"  {v['arm']} {v['variant']}: cpu_s/1k={v['cpu_s_per_1k']:.4f} "
              f"ctxt/1k={v['ctxt_per_1k']:.0f} rps={v['rps']:.0f} ok={v['ok']} bad={v['bad']}")

if __name__ == "__main__":
    main()
