#!/usr/bin/env python3
"""Cell8 silent-connection counterexample probe, both arms.

Open N silent TCP connections (connect, send nothing, hold), then
issue one normal request and measure how long until it is served
byte-exact. Then check how many silent conns the server closed.
GT class: normal served immediately, silent conns closed by
server head-parse timeout without starving the normal request.
"""
import socket, sys, time
import bench_cell8 as B

def run_arm(arm, n_silent=20, normal_timeout=65):
    p = B.start_server(arm)
    port = B.ARMS[arm]["port"]
    silent = []
    try:
        for _ in range(n_silent):
            s = socket.create_connection(("127.0.0.1", port), timeout=10)
            silent.append(s)
        time.sleep(0.5)
        t0 = time.time()
        try:
            c = B.Conn(port)
            c.s.settimeout(normal_timeout)
            st, body = c.get("/hello.txt")
            ok = B.check("/hello.txt", st, body)
            print(f"SILENT arm={arm} normal st={st} ok={ok} wait={time.time()-t0:.1f}s", flush=True)
            c.close()
        except Exception as e:
            print(f"SILENT arm={arm} normal EXC {type(e).__name__}: {str(e)[:80]} wait={time.time()-t0:.1f}s", flush=True)
        # give server a bounded window to close silent conns
        deadline = time.time() + 35
        closed = 0
        pending = list(silent)
        while pending and time.time() < deadline:
            still = []
            for s in pending:
                s.setblocking(False)
                try:
                    d = s.recv(1)
                    if d == b"":
                        closed += 1
                    else:
                        still.append(s)
                except BlockingIOError:
                    still.append(s)
                except (ConnectionResetError, BrokenPipeError):
                    closed += 1
            pending = still
            if pending:
                time.sleep(0.5)
        print(f"SILENT arm={arm} silent_closed={closed}/{n_silent} alive={p.poll() is None}", flush=True)
    finally:
        for s in silent:
            try: s.close()
            except Exception: pass
        B.stop_server(p)

if __name__ == "__main__":
    arms = sys.argv[1:] or ["ours", "gt"]
    for a in arms:
        run_arm(a)
    print("SILENT DONE", flush=True)
