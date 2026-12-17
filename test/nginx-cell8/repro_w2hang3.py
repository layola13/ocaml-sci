#!/usr/bin/env python3
import os, subprocess, time
import bench_cell8 as B
for rnd in range(30):
    p = B.start_server("ours")
    port = B.ARMS["ours"]["port"]
    try:
        B.WARMUP["W2_latency_c1"](port)
        c = B.Conn(port)
        for i in range(1000):
            st, body = c.get("/hello.txt")
            assert B.check("/hello.txt", st, body)
        print(f"round{rnd} OK", flush=True)
        c.close()
    except Exception as e:
        print(f"round{rnd} EXC {type(e).__name__}: {e} pid={p.pid}", flush=True)
        print(subprocess.run(["ss","-tnlp"],capture_output=True,text=True).stdout, flush=True)
        print(subprocess.run(["ss","-tnp"],capture_output=True,text=True).stdout, flush=True)
        fds = subprocess.run(["ls","-l",f"/proc/{p.pid}/fd"],capture_output=True,text=True).stdout
        print(fds, flush=True)
        for tid in os.listdir(f"/proc/{p.pid}/task"):
            try:
                sc = open(f"/proc/{p.pid}/task/{tid}/syscall").read().strip()
                print(f"tid={tid} syscall={sc}", flush=True)
            except Exception as ex:
                print(tid, ex, flush=True)
        break
    finally:
        B.stop_server(p)
