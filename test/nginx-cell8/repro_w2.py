#!/usr/bin/env python3
"""Reproduce W2 stall: warmup conn (300 reqs) closes, next conn stalls.
On stall, dump server thread wchans + fd table."""
import os, socket, subprocess, sys, time
import bench_cell8 as B

arm = sys.argv[1] if len(sys.argv) > 1 else "ours"
rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 20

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

p = B.start_server(arm)
stalls = 0
for rnd in range(rounds):
    c = B.Conn(B.ARMS[arm]["port"])
    for _ in range(300):
        st, body = c.get("/hello.txt")
        assert B.check("/hello.txt", st, body)
    c.close()
    c2 = B.Conn(B.ARMS[arm]["port"])
    c2.s.settimeout(3)
    t0 = time.time()
    try:
        st, body = c2.get("/hello.txt")
        ok = B.check("/hello.txt", st, body)
        print(f"round{rnd}: ok={ok} dt={time.time()-t0:.3f}")
    except Exception as e:
        stalls += 1
        print(f"round{rnd}: STALL {type(e).__name__} {e}")
        dump(p.pid)
        # does a second fresh conn work while first stalls?
        try:
            c3 = B.Conn(B.ARMS[arm]["port"]); c3.s.settimeout(3)
            st, body = c3.get("/hello.txt")
            print(f"  second conn during stall: ok={B.check('/hello.txt', st, body)}")
            c3.close()
        except Exception as e2:
            print(f"  second conn during stall: {type(e2).__name__} {e2}")
    c2.close()
print(f"stalls={stalls}/{rounds}")
B.stop_server(p)
