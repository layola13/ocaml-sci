#!/usr/bin/env python3
"""W1 step3b: /proc syscall sampling (numbers+args) + comm names, full dist."""
import os, sys, time, threading, json, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
CELL8 = os.path.dirname(os.path.abspath(__file__))
SYS = {0:"read",1:"write",2:"open",3:"close",7:"poll",17:"pread64",35:"nanosleep",
       41:"socket",42:"connect",43:"accept",44:"sendto",45:"recvfrom",46:"sendmsg",
       47:"recvmsg",54:"setsockopt",55:"getsockopt",202:"futex",230:"clock_nanosleep",
       232:"epoll_wait",257:"openat",270:"pselect6",271:"ppoll",288:"accept4",
       302:"prlimit64",435:"clone3",56:"clone",186:"gettid",218:"set_tid_address",
       273:"set_robust_list",262:"newfstatat",5:"fstat",21:"access",9:"mmap",
       10:"mprotect",12:"brk",14:"rt_sigprocmask",13:"rt_sigaction",158:"arch_prctl",
       318:"getrandom",334:"rseq",435:"clone3",24:"sched_yield",162:"sync",281:"epoll_pwait"}

def sample(pid, dur, out):
    counts = collections.Counter()
    comms = {}
    t_end = time.time() + dur
    n = 0
    while time.time() < t_end:
        try: tids = os.listdir(f"/proc/{pid}/task")
        except Exception: break
        for tid in tids:
            try:
                if tid not in comms:
                    comms[tid] = open(f"/proc/{pid}/task/{tid}/comm").read().strip()
                sc = open(f"/proc/{pid}/task/{tid}/syscall").read().split()
                if not sc: continue
                if sc[0] == "running":
                    counts[(tid, "running", "")] += 1
                else:
                    num = int(sc[0])
                    name = SYS.get(num, str(num))
                    arg = ""
                    if name in ("poll", "ppoll", "epoll_wait", "epoll_pwait") and len(sc) > 3:
                        arg = "timeout=" + sc[3]
                    if name in ("nanosleep", "clock_nanosleep") and len(sc) > 2:
                        arg = "reqptr"
                    counts[(tid, name, arg)] += 1
                n += 1
            except Exception:
                pass
        time.sleep(0.02)
    out["samples"] = n
    out["comms"] = comms
    out["dist"] = {f"{k[0]}|{k[1]}|{k[2]}": v for k, v in counts.items()}

def run_arm(arm):
    p = B.start_server(arm)
    res = {"arm": arm, "pid": p.pid}
    try:
        B.WARMUP["W1_ka_small_c8"](B.ARMS[arm]["port"])
        samp = {}
        th = threading.Thread(target=sample, args=(p.pid, 17, samp))
        th.start()
        runs = []
        for i in range(2):
            r = B.WORKLOADS["W1_ka_small_c8"](B.ARMS[arm]["port"])
            runs.append(r); print(f"{arm} run{i}: {r}", flush=True)
        th.join()
        res["runs"] = runs; res["sample"] = samp
        try: res["nthreads"] = len(os.listdir(f"/proc/{p.pid}/task"))
        except Exception: res["nthreads"] = -1
    finally:
        B.stop_server(p)
    return res

def main():
    print("STEP3B start", time.strftime("%T"), flush=True)
    results = {}
    for arm in ["ours", "gt"]:
        results[arm] = run_arm(arm)
        print(f"STEP3B {arm} done", time.strftime("%T"), flush=True)
    with open(f"{CELL8}/w1rec3b_sample.json", "w") as f:
        json.dump(results, f, indent=1, default=str)
    for arm, r in results.items():
        dist = r["sample"]["dist"]
        agg = collections.Counter()
        for k, v in dist.items():
            tid, name, arg = k.split("|", 2)
            agg[name + (" " + arg if arg else "")] += v
        tot = sum(agg.values())
        print(f"SUMMARY {arm} rps={[round(x.get('rps',0)) for x in r['runs']]} nthreads={r['nthreads']} samples={r['sample']['samples']}")
        print(f"  comms: {collections.Counter(r['sample']['comms'].values())}")
        for k, v in agg.most_common(14):
            print(f"  {arm} {k} x{v} ({100*v/tot:.1f}%)")
    print("STEP3B DONE", time.strftime("%T"), flush=True)

if __name__ == "__main__":
    main()
