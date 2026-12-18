#!/usr/bin/env python3
import os, subprocess, sys, time
import bench_cell8 as B
from repro_w2hang import dump_threads

for rnd in range(30):
    p = B.start_server("ours")
    port = B.ARMS["ours"]["port"]
    try:
        B.WARMUP["W2_latency_c1"](port)
        c = B.Conn(port)
        t0 = time.time()
        for i in range(1000):
            st, body = c.get("/hello.txt")
            assert B.check("/hello.txt", st, body), f"bad {st}"
        print(f"round{rnd} OK wall={time.time()-t0:.2f}", flush=True)
        c.close()
    except Exception as e:
        print(f"round{rnd} EXC {type(e).__name__}: {e}", flush=True)
        dump_threads(p.pid, "hang")
        out = subprocess.run(["ss", "-tnp"], capture_output=True, text=True).stdout
        print("\n".join(l for l in out.splitlines() if "18094" in l), flush=True)
        try:
            c2 = B.Conn(port); st2, b2 = c2.get("/hello.txt")
            print(f"second conn st={st2} ok={B.check('/hello.txt', st2, b2)}", flush=True); c2.close()
        except Exception as e2:
            print(f"second conn EXC {type(e2).__name__}: {e2}", flush=True)
        time.sleep(1)
        dump_threads(p.pid, "after-second")
        break
    finally:
        B.stop_server(p)
