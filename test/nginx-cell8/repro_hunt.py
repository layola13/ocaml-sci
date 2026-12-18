#!/usr/bin/env python3
"""Cell8 residual hunt: mixed keep-alive + churn + pipelined load.

Records per-connection error type/phase/count so a rare timeout or
server-side close is priced by class, and dumps server thread/fd
state at the first error.
"""
import subprocess, sys, threading, time
import bench_cell8 as B

arm = sys.argv[1] if len(sys.argv) > 1 else "ours"
p = B.start_server(arm)
port = B.ARMS[arm]["port"]
errors = []
lock = threading.Lock()
dumped = threading.Event()

def dump(tag):
    if dumped.is_set():
        return
    dumped.set()
    print(f"--- dump at {tag} pid={p.pid} ---", flush=True)
    try:
        out = subprocess.run(["ss", "-tnp"], capture_output=True, text=True).stdout
        for line in out.splitlines():
            if str(port) in line:
                print("  ss:", line, flush=True)
        out = subprocess.run(["ps", "-o", "pid,nlwp,rss,stat,etime", "-p", str(p.pid)],
                             capture_output=True, text=True).stdout
        print(out, flush=True)
    except Exception as e:
        print("  dump failed:", e, flush=True)

def record(kind, i, n, phase, e):
    with lock:
        errors.append((kind, i, n, phase, type(e).__name__, str(e)[:160]))
    print(f"ERR {kind} conn{i} after {n} phase={phase} {type(e).__name__}: {e}", flush=True)
    dump(f"{kind}{i}")

counts = {}

def ka_worker(i, total):
    n = 0
    try:
        c = B.Conn(port)
        for _ in range(total):
            st, body = c.get("/hello.txt")
            if B.check("/hello.txt", st, body):
                n += 1
            else:
                record("ka", i, n, "check", IOError(f"status={st} body={body[:40]!r}"))
                return
        c.close()
    except Exception as e:
        record("ka", i, n, "get", e)
    counts[("ka", i)] = n

def churn_worker(i, total):
    n = 0
    for k in range(total):
        try:
            c = B.Conn(port)
            st, body = c.get("/hello.txt", close=True)
            if B.check("/hello.txt", st, body):
                n += 1
            else:
                record("churn", i, n, "check", IOError(f"status={st}"))
                return
            c.close()
        except Exception as e:
            record("churn", i, n, "get", e)
            return
    counts[("churn", i)] = n

def pipe_worker(i, rounds, burst):
    n = 0
    try:
        c = B.Conn(port)
        for _ in range(rounds):
            c.s.sendall(B.req_bytes("/hello.txt") * burst)
            for _ in range(burst):
                st, body = c.read_resp()
                if B.check("/hello.txt", st, body):
                    n += 1
                else:
                    record("pipe", i, n, "check", IOError(f"status={st}"))
                    return
        c.close()
    except Exception as e:
        record("pipe", i, n, "read", e)
    counts[("pipe", i)] = n

threads = []
for i in range(8):
    threads.append(threading.Thread(target=ka_worker, args=(i, 3000)))
for i in range(8):
    threads.append(threading.Thread(target=churn_worker, args=(i, 400)))
for i in range(4):
    threads.append(threading.Thread(target=pipe_worker, args=(i, 150, 10)))
t0 = time.time()
for t in threads:
    t.start()
for t in threads:
    t.join()
wall = time.time() - t0
total_ok = sum(counts.values())
expected = 8 * 3000 + 8 * 400 + 4 * 150 * 10
print(f"hunt arm={arm} ok={total_ok}/{expected} errors={len(errors)} wall={wall:.1f}s "
      f"alive={p.poll() is None} rss={B.rss_kb(p.pid)}")
for e in errors[:20]:
    print("  ", e)
B.stop_server(p)
