#!/usr/bin/env python3
# AJ pricing round 2: GET/HEAD body handling + static discard path.
import socket, threading, time, json, sys

def read_resp(s, timeout):
    s.settimeout(timeout); data = b""; t0 = time.time()
    try:
        while True:
            d = s.recv(4096)
            if not d: return data, "eof", time.time() - t0
            data += d
            if b"\r\n\r\n" in data:
                head, _, body = data.partition(b"\r\n\r\n")
                cl = None
                for ln in head.split(b"\r\n"):
                    if ln.lower().startswith(b"content-length:"): cl = int(ln.split(b":")[1])
                if cl is not None and len(body) >= cl:
                    return data, "complete", time.time() - t0
    except socket.timeout:
        return data, "timeout", time.time() - t0
    except OSError as e:
        return data, "err:%s" % e, time.time() - t0

def case(port, name, payload, mode, wait=12):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.sendall(payload)
    if mode == "eof": s.shutdown(socket.SHUT_WR)
    data, how, dt = read_resp(s, wait)
    s.close()
    st = data.split(b"\r\n")[0].decode("latin1") if data else None
    body = data.partition(b"\r\n\r\n")[2][:40] if data else b""
    return {"case": name, "status": st, "how": how, "dt": round(dt, 2),
            "bytes": len(data), "body": body.decode("latin1")}

CASES = [
    ("get_cl_complete", b"GET /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\n\r\nhello", "open", 8),
    ("get_ck_complete", b"GET /echo HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n0\r\n\r\n", "open", 8),
    ("get_ck_eof", b"GET /echo HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhel", "eof", 8),
    ("head_cl_complete", b"HEAD /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\n\r\nhello", "open", 8),
    ("head_cl_eof", b"HEAD /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 8),
    ("put_cl_eof", b"PUT /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 8),
    ("get_expect_eof", b"GET /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\nExpect: 100-continue\r\n\r\n", "eof", 8),
    ("static_get_cl_eof", b"GET /static/index.html HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 8),
    ("static_get_cl_idle", b"GET /static/index.html HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "idle", 12),
    ("static_get_cl_complete", b"GET /static/index.html HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\n\r\nhello", "open", 8),
    ("static_post_cl_eof", b"POST /static/index.html HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 8),
    ("static_get_ck_eof", b"GET /static/index.html HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhel", "eof", 8),
]

def run_arm(port, label):
    results = {}
    def w(c): results[c[0]] = case(port, c[0], c[1], c[2], c[3])
    ths = [threading.Thread(target=w, args=(c,)) for c in CASES]
    for t in ths: t.start()
    for t in ths: t.join()
    return {"arm": label, "port": port, "cases": [results[c[0]] for c in CASES]}

out = [run_arm(18221, "nginx"), run_arm(18212, "ours-proxyall")]
print(json.dumps(out, indent=1))
with open(sys.argv[1], "w") as f: json.dump(out, f, indent=1)
