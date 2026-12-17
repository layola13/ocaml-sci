#!/usr/bin/env python3
"""Stall repro for W1recB: W1 c8 with per-conn progress tracking.

On stall (a conn makes no progress for >2.5s while others do),
dump server thread syscalls/wchan, ss socket queues, and the
stalled conn's last actions, then keep running to see recovery.
"""
import os, socket, subprocess, sys, threading, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B

BIN = os.environ.get("OURS_BIN", f"{B.RUN}/slanginx-ours-w1B2")
B.ARMS["ours"]["bin"] = BIN
DUR = float(os.environ.get("DUR", "90"))
CONNS = 8

def sym_addr(binpath, name):
    out = subprocess.run(["nm", binpath], capture_output=True, text=True).stdout
    for line in out.splitlines():
        p = line.split()
        if len(p) == 3 and p[2] == name:
            return int(p[0], 16)
    return None

def read_mem(pid, addr, n):
    with open(f"/proc/{pid}/mem", "rb") as f:
        f.seek(addr)
        return f.read(n)

def dump_slots(pid):
    import struct
    for name in ("sa_hs_recycled", "sa_hs_carry_len", "sa_hs_carry_fd"):
        a = sym_addr(BIN, name)
        if a is None:
            print(f"{name}: no symbol", flush=True); continue
        try:
            raw = read_mem(pid, a, 2048 * 8)
            vals = struct.unpack("<2048q", raw)
            nz = [(i, v) for i, v in enumerate(vals) if v != 0]
            print(f"{name}@{a:#x} nonzero={nz}", flush=True)
        except Exception as e:
            print(f"{name} read fail {e}", flush=True)

def dump_server(pid, tag):
    print(f"=== DUMP {tag} {time.strftime('%H:%M:%S')} pid={pid} ===", flush=True)
    dump_slots(pid)
    try:
        out = subprocess.run(["ss", "-tnp", "sport", "=", str(B.ARMS["ours"]["port"])],
                             capture_output=True, text=True, timeout=10).stdout
        print(out, flush=True)
    except Exception as e:
        print("ss fail", e, flush=True)
    try:
        for tid in sorted(os.listdir(f"/proc/{pid}/task"), key=int):
            try:
                sc = open(f"/proc/{pid}/task/{tid}/syscall").read().strip()
                wc = open(f"/proc/{pid}/task/{tid}/wchan").read().strip()
                st = open(f"/proc/{pid}/task/{tid}/stat").read()
                f = st[st.rindex(")") + 2:].split()
                extra = ""
                parts = sc.split()
                if len(parts) >= 3 and parts[0] == "7":
                    try:
                        import struct
                        nfds = int(parts[2], 16)
                        raw = read_mem(pid, int(parts[1], 16), nfds * 8)
                        fds = [(struct.unpack_from("<i", raw, k * 8)[0],
                                struct.unpack_from("<h", raw, k * 8 + 6)[0]) for k in range(nfds)]
                        extra = f" pollfds={fds}"
                    except Exception as e:
                        extra = f" pollread_fail={e}"
                print(f"tid={tid} state={f[0]} utime={f[11]} stime={f[12]} syscall={sc} wchan={wc}{extra}", flush=True)
            except Exception:
                pass
    except Exception as e:
        print("proc fail", e, flush=True)

def main():
    p = B.start_server("ours")
    print(f"server pid={p.pid} bin={BIN}", flush=True)
    progress = [time.time()] * CONNS
    counts = [0] * CONNS
    errs = [0] * CONNS
    stop = time.time() + DUR
    stalled = [False]
    def worker(i):
        try:
            c = B.Conn(B.ARMS["ours"]["port"])
            while time.time() < stop:
                st, body = c.get("/hello.txt")
                if B.check("/hello.txt", st, body):
                    counts[i] += 1
                    progress[i] = time.time()
                else:
                    errs[i] += 1
                    print(f"conn{i} bad st={st}", flush=True)
            c.close()
        except Exception as e:
            errs[i] += 1
            print(f"conn{i} err {type(e).__name__}: {e} after {counts[i]} ok", flush=True)
    ts = [threading.Thread(target=worker, args=(i,), daemon=True) for i in range(CONNS)]
    for t in ts: t.start()
    while time.time() < stop:
        time.sleep(0.5)
        now = time.time()
        for i in range(CONNS):
            if now - progress[i] > 2.5 and not stalled[0]:
                stalled[0] = True
                print(f"STALL conn{i} no progress {now-progress[i]:.1f}s counts={counts}", flush=True)
                dump_server(p.pid, "stall")
                time.sleep(3)
                dump_server(p.pid, "stall+3s")
    for t in ts: t.join(timeout=15)
    print(f"END counts={counts} errs={errs} stalled={stalled[0]}", flush=True)
    B.stop_server(p)

if __name__ == "__main__":
    main()
