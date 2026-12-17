#!/usr/bin/env python3
"""Reproduce sustained-load stall; dump server threads at stall."""
import os, subprocess, sys, threading, time
import bench_cell8 as B

arm = sys.argv[1] if len(sys.argv) > 1 else "ours"
p = B.start_server(arm)
# find serving pid via ss (main may fork)
out = subprocess.run(["ss", "-tlnp"], capture_output=True, text=True).stdout
spid = p.pid
for line in out.splitlines():
    if f":{B.ARMS[arm]['port']}" in line and "pid=" in line:
        spid = int(line.split("pid=")[1].split(",")[0])
print("popen pid", p.pid, "serving pid", spid)

def dump(pid):
    print(f"--- dump pid={pid} ---")
    try:
        for tid in sorted(os.listdir(f"/proc/{pid}/task")):
            try:
                w = open(f"/proc/{pid}/task/{tid}/wchan").read()
                st = open(f"/proc/{pid}/task/{tid}/stat").read().split()
                print(f"  tid={tid} state={st[2]} wchan={w} utime={st[13]}")
            except OSError:
                pass
        fds = sorted(os.listdir(f"/proc/{pid}/fd"))
        print(f"  nfds={len(fds)}")
        for f in fds:
            try: print("   ", f, os.readlink(f"/proc/{pid}/fd/{f}"))
            except OSError: pass
    except OSError as e:
        print("  dump failed:", e)
    out = subprocess.run(["ss", "-tnp"], capture_output=True, text=True).stdout
    for line in out.splitlines():
        if "18094" in line or "18095" in line:
            print("  ss:", line)

bad = []
done = [0] * 8
stop = threading.Event()
def w(i):
    n = 0
    try:
        c = B.Conn(B.ARMS[arm]["port"])
        c.s.settimeout(5)
        while not stop.is_set():
            st, body = c.get("/hello.txt")
            if B.check("/hello.txt", st, body):
                done[i] += 1; n += 1
            else:
                bad.append((i, n, st)); stop.set(); return
        c.close()
    except Exception as e:
        bad.append((i, n, type(e).__name__, str(e)[:100])); stop.set()

ts = [threading.Thread(target=w, args=(i,)) for i in range(8)]
for t in ts: t.start()
while not stop.is_set() and sum(done) < 40000:
    time.sleep(0.5)
print("done", sum(done), "bad", bad[:3])
dump(spid)
# can a fresh conn get served during stall?
try:
    c = B.Conn(B.ARMS[arm]["port"]); c.s.settimeout(3)
    st, body = c.get("/hello.txt")
    print("fresh conn during stall:", B.check("/hello.txt", st, body))
    c.close()
except Exception as e:
    print("fresh conn during stall:", type(e).__name__, e)
stop.set()
for t in ts: t.join()
B.stop_server(p)
