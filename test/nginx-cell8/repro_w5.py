#!/usr/bin/env python3
"""Reproduce W5 response misalignment: 64 conns x N GET /hello.txt.
Prints the first bad-head bytes verbatim when framing breaks."""
import sys, threading
import bench_cell8 as B

arm = sys.argv[1] if len(sys.argv) > 1 else "ours"
rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 3
per = int(sys.argv[3]) if len(sys.argv) > 3 else 50

for rnd in range(rounds):
    p = B.start_server(arm)
    bad = []
    done = [0] * 64
    def worker(i):
        try:
            c = B.Conn(B.ARMS[arm]["port"])
            for _ in range(per):
                st, body = c.get("/hello.txt")
                if B.check("/hello.txt", st, body):
                    done[i] += 1
                else:
                    bad.append((i, st, body[:60]))
                    return
            c.close()
        except Exception as e:
            bad.append((i, type(e).__name__, str(e)[:200]))
    ts = [threading.Thread(target=worker, args=(i,)) for i in range(64)]
    for t in ts: t.start()
    for t in ts: t.join()
    print(f"round{rnd} arm={arm} ok={sum(done)}/{64*per} bad={len(bad)} "
          f"alive={p.poll() is None} rss={B.rss_kb(p.pid)}")
    for b in bad[:5]:
        print("  BAD:", b)
    B.stop_server(p)
