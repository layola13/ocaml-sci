#!/usr/bin/env python3
"""W1 recovery step3: thread syscall/wait sampling on step2 build vs GT.
For each arm: start server (bench_cell8 start_server), attach strace -f -c,
sample /proc/<pid>/task/* wchan+state every 50ms during 3x W1 workload,
report per-thread wait distribution + syscall counts + rps."""
import os, sys, time, subprocess, threading, json, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B

CELL8 = os.path.dirname(os.path.abspath(__file__))

def sample_threads(pid, dur, out):
    t_end = time.time() + dur
    counts = collections.Counter()
    n = 0
    while time.time() < t_end:
        try:
            tids = os.listdir(f"/proc/{pid}/task")
        except Exception:
            break
        for tid in tids:
            try:
                w = open(f"/proc/{pid}/task/{tid}/wchan").read().strip()
                st = open(f"/proc/{pid}/task/{tid}/stat").read().split()[2]
                counts[(tid, st, w)] += 1
                n += 1
            except Exception:
                pass
        time.sleep(0.05)
    out["samples"] = n
    out["dist"] = {f"{k[0]}:{k[1]}:{k[2]}": v for k, v in counts.most_common(40)}

def run_arm(arm):
    p = B.start_server(arm)
    res = {"arm": arm, "pid": p.pid}
    try:
        B.WARMUP["W1_ka_small_c8"](B.ARMS[arm]["port"])
        strace_out = f"{CELL8}/w1rec3_strace_{arm}.log"
        st = subprocess.Popen(["strace", "-f", "-c", "-p", str(p.pid), "-o", strace_out],
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        samp = {}
        th = threading.Thread(target=sample_threads, args=(p.pid, 26, samp))
        th.start()
        runs = []
        for i in range(3):
            r = B.WORKLOADS["W1_ka_small_c8"](B.ARMS[arm]["port"])
            runs.append(r)
            print(f"{arm} run{i}: {r}", flush=True)
        th.join()
        st.terminate()
        try: st.wait(timeout=5)
        except Exception: st.kill()
        res["runs"] = runs
        res["sample"] = samp
        # thread count + per-thread utime/stime snapshot
        try:
            res["nthreads"] = len(os.listdir(f"/proc/{p.pid}/task"))
        except Exception:
            res["nthreads"] = -1
    finally:
        B.stop_server(p)
    return res

def main():
    print("STEP3 sample start", time.strftime("%T"), flush=True)
    results = {}
    for arm in ["ours", "gt"]:
        results[arm] = run_arm(arm)
        print(f"STEP3 {arm} done", time.strftime("%T"), flush=True)
    with open(f"{CELL8}/w1rec3_sample.json", "w") as f:
        json.dump(results, f, indent=1, default=str)
    for arm, r in results.items():
        rps = [x.get("rps", 0) for x in r["runs"]]
        print(f"SUMMARY {arm} rps={[round(x) for x in rps]} nthreads={r['nthreads']} samples={r['sample'].get('samples')}")
        for k, v in list(r["sample"].get("dist", {}).items())[:15]:
            print(f"  {arm} {k} x{v}")
    print("STEP3 SAMPLE DONE", time.strftime("%T"), flush=True)

if __name__ == "__main__":
    main()
