#!/usr/bin/env python3
# F1 counterexamples (muse 62283): byte-identity F1 vs E4; slow-reader
# 8MiB sendfile EAGAIN resume (E4 short-io6 truncates, F1 completes);
# peer FIN pre-send; keepalive reuse after big file; HEAD promptness.
import os, sys, socket, time, hashlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B
RUN = B.RUN
PORT = B.ARMS["ours"]["port"]
fails = 0
def check(name, ok, detail=""):
    global fails
    print(f"{name}: {'OK' if ok else 'FAIL'} {detail}", flush=True)
    if not ok: fails += 1

def raw_req(req, read_body=True, timeout=5.0):
    s = socket.create_connection(("127.0.0.1", PORT), timeout=timeout)
    t0 = time.time(); s.sendall(req); buf = b""; first = None
    s.settimeout(timeout)
    try:
        while b"\r\n\r\n" not in buf:
            d = s.recv(65536)
            if not d: break
            if first is None: first = time.time() - t0
            buf += d
        head, _, rest = buf.partition(b"\r\n\r\n")
        cl = 0
        for line in head.split(b"\r\n")[1:]:
            if line.lower().startswith(b"content-length:"):
                cl = int(line.split(b":", 1)[1])
        body = rest
        if read_body:
            while len(body) < cl:
                d = s.recv(65536)
                if not d: break
                body += d
    finally:
        s.close()
    return head + b"\r\n\r\n", body[:cl] if read_body else b"", first

CASES = [
    ("get_hello", b"GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n", True),
    ("get_empty", b"GET /empty.txt HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n", True),
    ("get_big", b"GET /big.txt HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n", True),
    ("head_hello", b"HEAD /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n", False),
    ("get_404", b"GET /nope.txt HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n", True),
    ("get_index", b"GET /index.html HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n", True),
]
def run_arm(binpath):
    B.ARMS["ours"]["bin"] = binpath
    p = B.start_server("ours"); out = {}
    try:
        for name, req, rb in CASES: out[name] = raw_req(req, rb)
    finally: B.stop_server(p)
    return out

e = run_arm(f"{RUN}/slanginx-ours-w1E4")
f = run_arm(f"{RUN}/slanginx-ours-w1F1")
for name, _, _ in CASES:
    eh, eb, _ = e[name]; fh, fb, ff = f[name]
    same = (eh == fh and eb == fb)
    prompt = ff is not None and ff < 0.05
    check(f"bytes_{name}", same and prompt, f"same={same} f1_first={None if ff is None else round(ff,4)}")

big8m = open(f"{RUN}/www/big8m.bin","rb").read()
want_md5 = hashlib.md5(big8m).hexdigest()

def slow_reader(binpath, label):
    B.ARMS["ours"]["bin"] = binpath
    p = B.start_server("ours")
    try:
        s = socket.create_connection(("127.0.0.1", PORT), timeout=10)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4096)
        s.sendall(b"GET /big8m.bin HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
        s.settimeout(20)
        buf = b""; t0 = time.time()
        try:
            while True:
                d = s.recv(8192)
                if not d: break
                buf += d
                time.sleep(0.002)
                if time.time() - t0 > 60: break
        except socket.timeout:
            pass
        s.close()
        head, _, body = buf.partition(b"\r\n\r\n")
        ok = (len(body) == len(big8m) and hashlib.md5(body).hexdigest() == want_md5)
        print(f"slow_{label}: body={len(body)}/{len(big8m)} md5_ok={hashlib.md5(body).hexdigest()==want_md5} elapsed={round(time.time()-t0,2)}", flush=True)
        return ok
    finally: B.stop_server(p)

e_slow = slow_reader(f"{RUN}/slanginx-ours-w1E4", "e4")
f_slow = slow_reader(f"{RUN}/slanginx-ours-w1F1", "f1")
check("slow_reader_f1_completes", f_slow, f"e4_complete={e_slow}")

# peer FIN pre-send + keepalive reuse on F1
B.ARMS["ours"]["bin"] = f"{RUN}/slanginx-ours-w1F1"
p = B.start_server("ours")
try:
    s = socket.create_connection(("127.0.0.1", PORT), timeout=5)
    s.sendall(b"GET /big8m.bin HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
    s.shutdown(socket.SHUT_RDWR); s.close()
    time.sleep(0.3)
    h, b, _ = raw_req(b"GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
    check("peer_fin_then_serve", b == open(f"{RUN}/www/hello.txt","rb").read(), f"status={h.splitlines()[0] if h else None}")
    # keepalive: big then hello on same conn
    s = socket.create_connection(("127.0.0.1", PORT), timeout=10)
    s.settimeout(10)
    s.sendall(b"GET /big.txt HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: keep-alive\r\n\r\n")
    buf = b""
    while b"\r\n\r\n" not in buf: buf += s.recv(65536)
    head, _, rest = buf.partition(b"\r\n\r\n")
    cl = int([l for l in head.split(b"\r\n") if l.lower().startswith(b"content-length:")][0].split(b":")[1])
    body = rest
    while len(body) < cl: body += s.recv(65536)
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
    buf2 = body[cl:]
    while b"\r\n\r\n" not in buf2: buf2 += s.recv(65536)
    head2, _, rest2 = buf2.partition(b"\r\n\r\n")
    cl2 = int([l for l in head2.split(b"\r\n") if l.lower().startswith(b"content-length:")][0].split(b":")[1])
    body2 = rest2
    while len(body2) < cl2: body2 += s.recv(65536)
    s.close()
    check("keepalive_big_then_hello", body2[:cl2] == open(f"{RUN}/www/hello.txt","rb").read(), f"big_cl={cl}")
finally:
    B.stop_server(p)

print(f"F1_PROBES_DONE fails={fails}")
sys.exit(1 if fails else 0)
