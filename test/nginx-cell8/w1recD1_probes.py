#!/usr/bin/env python3
# D1 counterexample probes: byte-identity D1 vs C baseline + promptness
# where MSG_MORE must NOT hold a segment (empty file, HEAD, empty body).
import os, sys, socket, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B

RUN = B.RUN
# empty-file fixture
open(f"{RUN}/www/empty.txt", "wb").close()

def raw_req(port, req, read_body=True, timeout=3.0):
    s = socket.create_connection(("127.0.0.1", port), timeout=timeout)
    t0 = time.time()
    s.sendall(req)
    buf = b""
    first = None
    s.settimeout(timeout)
    try:
        while b"\r\n\r\n" not in buf:
            d = s.recv(65536)
            if not d:
                break
            if first is None:
                first = time.time() - t0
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
                if not d:
                    break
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
    p = B.start_server("ours")
    out = {}
    try:
        for name, req, rb in CASES:
            out[name] = raw_req(B.ARMS["ours"]["port"], req, rb)
    finally:
        B.stop_server(p)
    return out

c = run_arm(f"{RUN}/slanginx-ours-w1C")
d = run_arm(f"{RUN}/slanginx-ours-w1D1")
fails = 0
for name, _, _ in CASES:
    ch, cb, cf = c[name]
    dh, db, df = d[name]
    same = (ch == dh and cb == db)
    prompt = df is not None and df < 0.05
    ok = same and prompt
    if not ok:
        fails += 1
    print(f"{name}: bytes_same={same} d1_first_byte_s={df if df is None else round(df,4)} "
          f"c_first_byte_s={cf if cf is None else round(cf,4)} headlen={len(dh)} bodylen={len(db)} {'OK' if ok else 'FAIL'}")
    if not same:
        print("  C head:", ch[:200])
        print("  D head:", dh[:200])
        print("  C body[:80]:", cb[:80])
        print("  D body[:80]:", db[:80])
print("PROBES", "PASS" if fails == 0 else f"FAIL {fails}")
sys.exit(1 if fails else 0)
