#!/usr/bin/env python3
# AJ differential: ours slanginx-AJ (18232) vs recorded real-nginx readings.
# Proxy cases hit /proxy/echo (route strips to /echo upstream).
import socket, threading, time, json, sys

PORT = 18232

def read_resp(s, timeout, head_only=False):
    s.settimeout(timeout); data = b""; t0 = time.time()
    try:
        while True:
            d = s.recv(4096)
            if not d: return data, "eof", time.time() - t0
            data += d
            if b"\r\n\r\n" in data:
                head, _, body = data.partition(b"\r\n\r\n")
                if head.startswith(b"HTTP/1.1 100"):
                    if b"\r\n\r\n" not in body: continue
                    head, _, body = body.partition(b"\r\n\r\n")
                cl = None
                for ln in head.split(b"\r\n"):
                    if ln.lower().startswith(b"content-length:"): cl = int(ln.split(b":")[1])
                if head_only: return data, "head", time.time() - t0
                if cl is not None and len(body) >= cl: return data, "complete", time.time() - t0
    except socket.timeout:
        return data, "timeout", time.time() - t0
    except OSError as e:
        return data, "err:%s" % e, time.time() - t0

def case(name, payload, mode, wait=10, head_only=False):
    s = socket.create_connection(("127.0.0.1", PORT), timeout=5)
    s.sendall(payload)
    if mode == "eof": s.shutdown(socket.SHUT_WR)
    data, how, dt = read_resp(s, wait, head_only)
    s.close()
    st = data.split(b"\r\n")[0].decode("latin1") if data else None
    if data.startswith(b"HTTP/1.1 100"):
        rest = data.partition(b"\r\n\r\n")[2]
        body = rest.partition(b"\r\n\r\n")[2][:40] if rest else b""
    else:
        body = data.partition(b"\r\n\r\n")[2][:40] if data else b""
    return {"case": name, "status": st, "how": how, "dt": round(dt, 2),
            "bytes": len(data), "body": body.decode("latin1")}

P = b"/proxy/echo"
CASES = [
    ("cl_eof", b"POST " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 10, False),
    ("ck_eof", b"POST " + P + b" HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n5\r\nwor", "eof", 10, False),
    ("get_cl_complete", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\n\r\nhello", "open", 8, False),
    ("get_ck_complete", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n0\r\n\r\n", "open", 8, False),
    ("get_cl_eof", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 10, False),
    ("get_ck_eof", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhel", "eof", 10, False),
    ("head_cl_complete", b"HEAD " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\n\r\nhello", "open", 8, True),
    ("head_cl_eof", b"HEAD " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 10, True),
    ("get_expect_eof", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\nExpect: 100-continue\r\n\r\n", "eof", 10, False),
    ("get_expect_complete", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\nExpect: 100-continue\r\n\r\nhello", "open", 8, False),
    ("post_expect_complete", b"POST " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\nExpect: 100-continue\r\n\r\nhello", "open", 8, False),
    ("get_nobody", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\n\r\n", "open", 8, False),
    ("head_nobody", b"HEAD " + P + b" HTTP/1.1\r\nHost: x\r\n\r\n", "open", 8, True),
    ("get_cl0", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 0\r\n\r\n", "open", 8, False),
    ("static_get_cl_eof", b"GET /index.html HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 8, False),
    ("static_get_cl_complete", b"GET /index.html HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\n\r\nhello", "open", 8, False),
    ("static_post_cl_eof", b"POST /index.html HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\n0123456789", "eof", 8, False),
    ("static_get_ck_eof", b"GET /index.html HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhel", "eof", 8, False),
]

# expected from real nginx 1.24 pricing (aj_price.json / aj_price2.json):
# (status-or-None, body-or-None); None status = silent close 0 bytes
EXPECT = {
    "cl_eof": (None, ""), "ck_eof": (None, ""),
    "get_cl_complete": ("HTTP/1.1 200 OK", "hello"),
    "get_ck_complete": ("HTTP/1.1 200 OK", "hello"),
    "get_cl_eof": (None, ""), "get_ck_eof": (None, ""),
    "head_cl_complete": ("HTTP/1.1 200 OK", ""),
    "head_cl_eof": (None, ""),
    "get_expect_eof": ("HTTP/1.1 100 Continue", ""),
    "get_expect_complete": ("HTTP/1.1 100 Continue", "hello"),
    "post_expect_complete": ("HTTP/1.1 100 Continue", "hello"),
    "get_nobody": ("HTTP/1.1 200 OK", ""),
    "head_nobody": ("HTTP/1.1 200 OK", ""),
    "get_cl0": ("HTTP/1.1 200 OK", ""),
    "static_get_cl_eof": ("HTTP/1.1 200 OK", "hello-aj\n"),
    "static_get_cl_complete": ("HTTP/1.1 200 OK", "hello-aj\n"),
    "static_post_cl_eof": ("HTTP/1.1 405 Not Allowed", None),
    "static_get_ck_eof": ("HTTP/1.1 200 OK", "hello-aj\n"),
}

results = {}
def w(c): results[c[0]] = case(c[0], c[1], c[2], c[3], c[4])
ths = [threading.Thread(target=w, args=(c,)) for c in CASES]
for t in ths: t.start()
for t in ths: t.join()

diffs = []
rows = []
for c in CASES:
    r = results[c[0]]
    exp_st, exp_body = EXPECT[c[0]]
    ok = (r["status"] == exp_st) and (exp_body is None or r["body"] == exp_body)
    if exp_st is None and r["bytes"] != 0: ok = False
    rows.append(r)
    if not ok: diffs.append({"case": c[0], "expect_status": exp_st, "expect_body": exp_body, "got": r})
print(json.dumps({"diffs": diffs, "rows": rows}, indent=1))
with open(sys.argv[1], "w") as f: json.dump({"diffs": diffs, "rows": rows}, f, indent=1)
print("DIFFS", len(diffs))
