#!/usr/bin/env python3
# Segment I1 strace counts via strace-from-launch (ptrace attach denied).
import os, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
from w1recC_price import fixed_workload

def run(name, binpath):
    wrap = f"/tmp/i1strace-{name}.sh"
    cfile = os.path.join(os.path.dirname(os.path.abspath(__file__)), f"w1recI1_strace_{name}.txt")
    with open(wrap, "w") as f:
        f.write(f"#!/bin/bash\nexec strace -f -c -o {cfile} -e trace=poll,ppoll,recvfrom,sendto,sendfile,futex,clock_gettime,accept4,epoll_wait {binpath} \"$@\"\n")
    os.chmod(wrap, 0o755)
    B.ARMS["ours"]["bin"] = wrap
    p = B.start_server("ours")
    try:
        r = fixed_workload(B.ARMS["ours"]["port"], 8, 3000)
        print(name, "workload", r["ok"], r["bad"], r["err"], flush=True)
    finally:
        B.stop_server(p)
    time.sleep(1)
    print(open(cfile).read(), flush=True)

run("CLK", f"{B.RUN}/slanginx-ours-clock")
run("I1", f"{B.RUN}/slanginx-ours-w1I1")
print("I1 STRACE2 DONE")
