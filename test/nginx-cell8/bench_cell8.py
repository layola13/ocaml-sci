#!/usr/bin/env python3
"""Cell8 paired perf bench: ours slanginx vs GT LLVM slanginx.

Same VM, same www/config shape, ABBA alternation per workload.
Every response is byte-checked (status + body md5) against the
fixture bytes; mismatches/errors are counted and priced, never
silently dropped. Server RSS and loadavg recorded per run.
Servers are restarted per measured run (fresh allocator state)
under an RLIMIT_AS cap; a run whose server RSS exceeds the cap
threshold is aborted and priced as a memory residual.
"""
import hashlib, json, os, resource, socket, subprocess, sys, threading, time

RUN = os.path.expanduser("~/workspace/ocaml-nginx/cell8-run")
ARMS = {
    "ours": {"bin": f"{RUN}/slanginx-ours-cell8", "cfg": "ours.toml",
             "port": 18094, "env": {}},
    "gt": {"bin": f"{RUN}/slanginx-gt-llvm", "cfg": "gt.toml",
           "port": 18095, "env": {"LD_LIBRARY_PATH": RUN}},
}
WWW = {"/hello.txt": open(f"{RUN}/www/hello.txt", "rb").read(),
       "/big.txt": open(f"{RUN}/www/big.txt", "rb").read(),
       "/big8m.bin": open(f"{RUN}/www/big8m.bin", "rb").read(),
       "/": open(f"{RUN}/www/index.html", "rb").read(),
       "/api/hello": b"hello from upstream benchup\n"}
WWW_MD5 = {k: hashlib.md5(v).hexdigest() for k, v in WWW.items()}
RSS_ABORT = 3_000_000  # KB

def req_bytes(path, close=False):
    c = "Connection: close\r\n" if close else ""
    return (f"GET {path} HTTP/1.1\r\nHost: 127.0.0.1\r\n{c}\r\n").encode()

class Conn:
    def __init__(self, port):
        self.s = socket.create_connection(("127.0.0.1", port), timeout=10)
        self.s.settimeout(10)
        self.buf = b""
    def read_resp(self):
        while b"\r\n\r\n" not in self.buf:
            d = self.s.recv(65536)
            if not d: raise IOError("eof in head")
            self.buf += d
        head, self.buf = self.buf.split(b"\r\n\r\n", 1)
        if not head.startswith(b"HTTP/"):
            raise IOError(f"bad head: {head[:80]!r} bufnext={self.buf[:40]!r}")
        status = int(head.split(b" ", 2)[1])
        clen = None
        for line in head.split(b"\r\n")[1:]:
            if line.lower().startswith(b"content-length:"):
                clen = int(line.split(b":", 1)[1])
        if clen is None: raise IOError("no content-length")
        while len(self.buf) < clen:
            d = self.s.recv(262144)
            if not d: raise IOError("eof in body")
            self.buf += d
        body, self.buf = self.buf[:clen], self.buf[clen:]
        return status, body
    def get(self, path, close=False):
        self.s.sendall(req_bytes(path, close))
        return self.read_resp()
    def close(self):
        try: self.s.close()
        except Exception: pass

def check(path, status, body):
    return status == 200 and hashlib.md5(body).hexdigest() == WWW_MD5[path]

def rss_kb(pid):
    try:
        for line in open(f"/proc/{pid}/status"):
            if line.startswith("VmRSS:"):
                return int(line.split()[1])
    except Exception:
        return -1
    return -1

def start_server(arm):
    a = ARMS[arm]
    env = dict(os.environ); env.update(a["env"]); env["SLANGINX_CONFIG"] = a["cfg"]
    def cap():
        resource.setrlimit(resource.RLIMIT_AS, (6 << 30, 6 << 30))
    log = open(f"{RUN}/logs/bench-{arm}-server.log", "ab")
    p = subprocess.Popen([a["bin"]], cwd=RUN, env=env, stdout=log,
                         stderr=subprocess.STDOUT, preexec_fn=cap,
                         start_new_session=True)
    for _ in range(100):
        if p.poll() is not None:
            raise RuntimeError(f"{arm} server exited rc={p.poll()}")
        try:
            c = Conn(a["port"])
            st, body = c.get("/hello.txt")
            c.close()
            if st == 200 and check("/hello.txt", st, body):
                p._arm = arm
                return p
        except (OSError, IOError):
            time.sleep(0.05)
    stop_server(p); raise RuntimeError(f"{arm} server did not listen")

def stop_server(p):
    try:
        os.killpg(os.getpgid(p.pid), 15)
    except (ProcessLookupError, PermissionError):
        pass
    try: p.wait(timeout=5)
    except subprocess.TimeoutExpired:
        try: os.killpg(os.getpgid(p.pid), 9)
        except (ProcessLookupError, PermissionError): pass
        p.wait()
    # clone threads can outlive a zombie main and keep holding
    # REUSEPORT listen queues; verify the port is really free
    port = ARMS[p._arm]["port"] if hasattr(p, "_arm") else None
    if port:
        for _ in range(50):
            out = subprocess.run(["ss", "-tnl", "sport", "=", str(port)],
                                 capture_output=True, text=True).stdout
            if "LISTEN" not in out:
                break
            time.sleep(0.1)
        else:
            subprocess.run(["sh", "-c",
                            f"for t in /proc/[0-9]*/task/*; do :; done; "
                            f"ss -tnlp sport = {port} | grep -o 'pid=[0-9]*' | cut -d= -f2 | sort -u | xargs -r kill -9"],
                           capture_output=True)
            time.sleep(0.5)

def w_throughput(port, path, conns, dur):
    counts = [0] * conns; errs = [0] * conns; bad = [0] * conns
    deadline = time.time() + dur
    def worker(i):
        try:
            c = Conn(port)
            while time.time() < deadline:
                st, body = c.get(path)
                if check(path, st, body): counts[i] += 1
                else: bad[i] += 1
            c.close()
        except Exception:
            errs[i] += 1
    ts = [threading.Thread(target=worker, args=(i,)) for i in range(conns)]
    t0 = time.time()
    for t in ts: t.start()
    for t in ts: t.join()
    wall = time.time() - t0
    return {"rps": sum(counts) / wall, "ok": sum(counts),
            "err": sum(errs), "bad": sum(bad), "wall": wall}

def w_latency(port, path, n):
    c = Conn(port); lat = []; bad = 0
    for _ in range(n):
        t0 = time.time()
        st, body = c.get(path)
        lat.append((time.time() - t0) * 1000)
        if not check(path, st, body): bad += 1
    c.close(); lat.sort()
    q = lambda f: lat[min(len(lat) - 1, int(f * len(lat)))]
    return {"p50": q(0.5), "p95": q(0.95), "p99": q(0.99),
            "mean": sum(lat) / len(lat), "bad": bad, "n": n}

def w_newconn(port, path, n, conns=8):
    per = n // conns; done = [0] * conns; errs = [0] * conns; bad = [0] * conns
    def worker(i):
        for _ in range(per):
            try:
                c = Conn(port)
                st, body = c.get(path, close=True)
                if check(path, st, body): done[i] += 1
                else: bad[i] += 1
                c.close()
            except Exception:
                errs[i] += 1
    ts = [threading.Thread(target=worker, args=(i,)) for i in range(conns)]
    t0 = time.time()
    for t in ts: t.start()
    for t in ts: t.join()
    wall = time.time() - t0
    return {"cps": sum(done) / wall, "ok": sum(done),
            "err": sum(errs), "bad": sum(bad), "wall": wall}

def w_large(port, path, conns, per_conn):
    done = [0] * conns; errs = [0] * conns; bad = [0] * conns
    def worker(i):
        try:
            c = Conn(port)
            for _ in range(per_conn):
                st, body = c.get(path)
                if check(path, st, body): done[i] += 1
                else: bad[i] += 1
            c.close()
        except Exception:
            errs[i] += 1
    ts = [threading.Thread(target=worker, args=(i,)) for i in range(conns)]
    t0 = time.time()
    for t in ts: t.start()
    for t in ts: t.join()
    wall = time.time() - t0
    mb = sum(done) * len(WWW[path]) / 1e6
    return {"mbps": mb / wall, "ok": sum(done), "err": sum(errs),
            "bad": sum(bad), "wall": wall}

WORKLOADS = {
    "W1_ka_small_c8": lambda port: w_throughput(port, "/hello.txt", 8, 8),
    "W2_latency_c1": lambda port: w_latency(port, "/hello.txt", 1000),
    "W3_newconn": lambda port: w_newconn(port, "/hello.txt", 4000),
    "W4a_big_c1": lambda port: w_large(port, "/big.txt", 1, 300),
    "W4b_big8m_c1": lambda port: w_large(port, "/big8m.bin", 1, 30),
    "W4c_big_c4": lambda port: w_large(port, "/big.txt", 4, 300),
    "W5_conc_c64": lambda port: w_large(port, "/hello.txt", 64, 50),
    "W6_proxy_c8": lambda port: w_throughput(port, "/api/hello", 8, 8),
}
WARMUP = {
    "W1_ka_small_c8": lambda port: w_throughput(port, "/hello.txt", 4, 2),
    "W2_latency_c1": lambda port: w_latency(port, "/hello.txt", 300),
    "W3_newconn": lambda port: w_newconn(port, "/hello.txt", 400),
    "W4a_big_c1": lambda port: w_large(port, "/big.txt", 1, 30),
    "W4b_big8m_c1": lambda port: w_large(port, "/big8m.bin", 1, 3),
    "W4c_big_c4": lambda port: w_large(port, "/big.txt", 4, 30),
    "W5_conc_c64": lambda port: w_large(port, "/hello.txt", 16, 20),
    "W6_proxy_c8": lambda port: w_throughput(port, "/api/hello", 4, 2),
}

def run_one(arm, wl):
    p = start_server(arm)
    try:
        WARMUP[wl](ARMS[arm]["port"])
        rss0 = rss_kb(p.pid)
        la0 = os.getloadavg()
        try:
            r = WORKLOADS[wl](ARMS[arm]["port"])
        except Exception as e:
            r = {"error": f"{type(e).__name__}: {e}"}
        rss1 = rss_kb(p.pid)
        la1 = os.getloadavg()
        r.update({"arm": arm, "wl": wl, "rss0_kb": rss0, "rss1_kb": rss1,
                  "load0": la0, "load1": la1,
                  "server_alive": p.poll() is None,
                  "rss_abort": rss1 > RSS_ABORT})
        return r
    finally:
        stop_server(p)

def main():
    pairs = int(sys.argv[1]) if len(sys.argv) > 1 else 3
    only = sys.argv[2] if len(sys.argv) > 2 else None
    out = open(sys.argv[3], "a") if len(sys.argv) > 3 else sys.stdout
    for wl in WORKLOADS:
        if only and wl != only: continue
        for pair in range(pairs):
            order = ["ours", "gt"] if pair % 2 == 0 else ["gt", "ours"]
            for arm in order:
                r = run_one(arm, wl)
                r["pair"] = pair; r["ts"] = time.strftime("%H:%M:%S")
                out.write(json.dumps(r) + "\n"); out.flush()
                print(f"{wl} pair{pair} {arm}: {r}", flush=True)

if __name__ == "__main__":
    main()
