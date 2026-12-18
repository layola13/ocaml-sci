#!/usr/bin/env python3
"""Reproduce W2 stall under bench-like conditions: fresh server per
round (start_server probe + warmup 300 + measured), CPU load on."""
import os, subprocess, sys, time
import bench_cell8 as B

def dump(pid):
    print(f"--- dump server pid={pid} ---")
    try:
        for tid in sorted(os.listdir(f"/proc/{pid}/task")):
            try:
                w = open(f"/proc/{pid}/task/{tid}/wchan").read()
                st = open(f"/proc/{pid}/task/{tid}/stat").read().split()
                print(f"  tid={tid} state={st[2]} wchan={w}")
            except OSError:
                pass
        fds = sorted(os.listdir(f"/proc/{pid}/fd"))
        print("  fds:", [(f, os.readlink(f"/proc/{pid}/fd/{f}")) for f in fds])
    except OSError as e:
        print("  dump failed:", e)
    out = subprocess.run(["ss", "-tnp"], capture_output=True, text=True).stdout
    for line in out.splitlines():
        if "18094" in line or "18095" in line:
            print("  ss:", line)

arm = sys.argv[1] if len(sys.argv) > 1 else "ours"
rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 10

load = [subprocess.Popen(["python3", "-c", "while True: pass"],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(3)]
stalls = 0
try:
    for rnd in range(rounds):
        p = B.start_server(arm)
        try:
            B.WARMUP["W2_latency_c1"](B.ARMS[arm]["port"])
            c = B.Conn(B.ARMS[arm]["port"])
            c.s.settimeout(3)
            n = 0
            try:
                for _ in range(1000):
                    st, body = c.get("/hello.txt")
                    assert B.check("/hello.txt", st, body)
                    n += 1
                print(f"round{rnd}: ok n={n}")
            except Exception as e:
                stalls += 1
                print(f"round{rnd}: STALL at n={n} {type(e).__name__} {e}")
                dump(p.pid)
            c.close()
        finally:
            B.stop_server(p)
finally:
    for l in load: l.kill()
print(f"stalls={stalls}/{rounds}")
