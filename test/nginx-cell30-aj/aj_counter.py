#!/usr/bin/env python3
# AJ counterexamples vs nginx expectations (priced classes from AG/AH).
import socket, threading, time, json, sys
PORT = 18232

def read_resp(s, timeout):
    s.settimeout(timeout); data = b""
    try:
        while True:
            d = s.recv(4096)
            if not d: return data, "eof"
            data += d
            if b"\r\n\r\n" in data:
                head, _, body = data.partition(b"\r\n\r\n")
                cl = None
                for ln in head.split(b"\r\n"):
                    if ln.lower().startswith(b"content-length:"): cl = int(ln.split(b":")[1])
                if cl is not None and len(body) >= cl: return data, "complete"
    except socket.timeout:
        return data, "timeout"
    except OSError as e:
        return data, "err:%s" % e

def one(name, payload, mode="open", wait=8):
    s = socket.create_connection(("127.0.0.1", PORT), timeout=5)
    s.sendall(payload)
    if mode == "eof": s.shutdown(socket.SHUT_WR)
    data, how = read_resp(s, wait)
    s.close()
    st = data.split(b"\r\n")[0].decode("latin1") if data else None
    return {"case": name, "status": st, "how": how, "bytes": len(data)}

P = b"/proxy/echo"
big = b"x" * (1024 * 1024 + 10)
cases = [
    ("get_badchunk", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\nhello\r\n0\r\n\r\n", "open"),
    ("get_cl_over1m", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 2000000\r\n\r\n", "open"),
    ("get_ck_over1m", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n100000\r\n" + big[:1048576] + b"\r\n1\r\nx\r\n0\r\n\r\n", "open"),
    ("head_badchunk", b"HEAD " + P + b" HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\nhello\r\n0\r\n\r\n", "open"),
    ("get_cl_bad_trailer", b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhelloXX0\r\n\r\n", "open"),
]
rows = [one(n, p, m) for n, p, m in cases]

# pipelined: GET with body then second GET on same connection
s = socket.create_connection(("127.0.0.1", PORT), timeout=5)
s.sendall(b"GET " + P + b" HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\n\r\nhelloGET " + P + b" HTTP/1.1\r\nHost: x\r\n\r\n")
d1, h1 = read_resp(s, 8)
s.settimeout(5); data2 = b""
try:
    while b"\r\n\r\n" not in data2:
        d = s.recv(4096)
        if not d: break
        data2 += d
except OSError:
    pass
s.close()
rows.append({"case": "pipelined_get_body", "status": d1.split(b"\r\n")[0].decode("latin1") if d1 else None,
             "how": h1, "second_status": data2.split(b"\r\n")[0].decode("latin1") if data2 else None,
             "first_body": d1.partition(b"\r\n\r\n")[2][:10].decode("latin1")})

# static pipelined: GET static with complete body then second request
s = socket.create_connection(("127.0.0.1", PORT), timeout=5)
s.sendall(b"GET /index.html HTTP/1.1\r\nHost: x\r\nContent-Length: 5\r\n\r\nhelloGET /index.html HTTP/1.1\r\nHost: x\r\n\r\n")
d1, h1 = read_resp(s, 8)
s.settimeout(5); data2 = b""
try:
    while b"\r\n\r\n" not in data2:
        d = s.recv(4096)
        if not d: break
        data2 += d
except OSError:
    pass
s.close()
rows.append({"case": "pipelined_static_get_body", "status": d1.split(b"\r\n")[0].decode("latin1") if d1 else None,
             "how": h1, "second_status": data2.split(b"\r\n")[0].decode("latin1") if data2 else None})

EXPECT = {
    "get_badchunk": "HTTP/1.1 400 Bad Request",
    "get_cl_over1m": "HTTP/1.1 413 Request Entity Too Large",
    "get_ck_over1m": "HTTP/1.1 413 Request Entity Too Large",
    "head_badchunk": "HTTP/1.1 400 Bad Request",
    "get_cl_bad_trailer": "HTTP/1.1 400 Bad Request",
}
diffs = []
for r in rows:
    exp = EXPECT.get(r["case"])
    if exp and r["status"] != exp:
        diffs.append({"case": r["case"], "expect": exp, "got": r["status"]})
    if r["case"].startswith("pipelined") and r.get("second_status") != "HTTP/1.1 200 OK":
        diffs.append({"case": r["case"], "expect": "second 200", "got": r.get("second_status")})
print(json.dumps({"diffs": diffs, "rows": rows}, indent=1))
with open(sys.argv[1], "w") as f: json.dump({"diffs": diffs, "rows": rows}, f, indent=1)
print("DIFFS", len(diffs))
