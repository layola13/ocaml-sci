#!/usr/bin/env python3
# Segment AJ pricing: incomplete request-body fetch semantics.
# Arms: real nginx (18221, client_body_timeout 2s) vs ours (18212).
import socket, threading, time, json, sys

def read_resp(s, timeout):
    s.settimeout(timeout)
    data = b""
    t0 = time.time()
    try:
        while True:
            d = s.recv(4096)
            if not d:
                return data, "eof", time.time() - t0
            data += d
            if len(data) > 65536:
                return data, "cap", time.time() - t0
    except socket.timeout:
        return data, "timeout", time.time() - t0
    except OSError as e:
        return data, "err:%s" % e, time.time() - t0

def status_of(data):
    if not data:
        return None
    first = data.split(b"\r\n")[0].decode("latin1")
    return first

def case(port, name, payload, mode, wait=75):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.sendall(payload)
    if mode == "eof":
        s.shutdown(socket.SHUT_WR)
    data, how, dt = read_resp(s, wait)
    s.close()
    return {"case": name, "status": status_of(data), "how": how,
            "dt": round(dt, 2), "bytes": len(data),
            "head": data[:200].decode("latin1")}

CASES = [
    ("cl_eof", b"POST /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 10),
    ("cl_idle", b"POST /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "idle", 75),
    ("ck_eof", b"POST /echo HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n5\r\nwor", "eof", 10),
    ("ck_idle", b"POST /echo HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n5\r\nwor", "idle", 75),
    ("ck_size_eof", b"POST /echo HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n", "eof", 10),
    ("get_cl_eof", b"GET /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 10),
    ("cl_eof_zero", b"POST /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n", "eof", 10),
]

def run_arm(port, label):
    results = {}
    def worker(c):
        results[c[0]] = case(port, c[0], c[1], c[2], c[3])
    ths = [threading.Thread(target=worker, args=(c,)) for c in CASES]
    for t in ths: t.start()
    for t in ths: t.join()
    return {"arm": label, "port": port, "cases": [results[c[0]] for c in CASES]}

out = [run_arm(18221, "nginx"), run_arm(18212, "ours")]
print(json.dumps(out, indent=1))
with open(sys.argv[1], "w") as f:
    json.dump(out, f, indent=1)
