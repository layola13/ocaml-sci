#!/usr/bin/env python3
"""W2 hang repro: single KA conn sequential GETs; on timeout dump
server thread syscalls and probe a second conn."""
import os, socket, subprocess, sys, time
import bench_cell8 as B

def dump_threads(pid, tag):
    print(f"--- thread dump {tag} pid={pid}", flush=True)
    try:
        tids = os.listdir(f"/proc/{pid}/task")
    except Exception as e:
        print("no proc", e, flush=True); return
    for tid in tids:
        def rd(name):
            try: return open(f"/proc/{pid}/task/{tid}/{name}").read().strip()
            except Exception as e: return f"<{e}>"
        print(f"tid={tid} stat={rd('stat')[:60]} syscall={rd('syscall')} wchan={rd('wchan')}", flush=True)

arm = sys.argv[1] if len(sys.argv) > 1 else "ours"
rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 6
per = int(sys.argv[3]) if len(sys.argv) > 3 else 20000
for rnd in range(rounds):
    p = B.start_server(arm)
    port = B.ARMS[arm]["port"]
    c = B.Conn(port)
    t0 = time.time(); hang = False
    for i in range(per):
        try:
            st, body = c.get("/hello.txt")
            if not B.check("/hello.txt", st, body):
                print(f"round{rnd} req{i} BAD st={st}", flush=True); hang = True; break
        except Exception as e:
            print(f"round{rnd} req{i} EXC {type(e).__name__}: {e} after {time.time()-t0:.1f}s", flush=True)
            dump_threads(p.pid, "on-exc")
            try:
                c2 = B.Conn(port); st2, b2 = c2.get("/hello.txt")
                print(f"second conn: st={st2} ok={B.check('/hello.txt', st2, b2)}", flush=True); c2.close()
            except Exception as e2:
                print(f"second conn EXC {type(e2).__name__}: {e2}", flush=True)
            time.sleep(2)
            dump_threads(p.pid, "after-2s")
            hang = True; break
    print(f"round{rnd} done hang={hang} wall={time.time()-t0:.1f}s alive={p.poll() is None}", flush=True)
    c.close(); B.stop_server(p)
