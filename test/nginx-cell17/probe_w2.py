#!/usr/bin/env python3
# Segment W counterexamples: error classes outside probe_w set.
# Usage: probe_w2.py <port> <out.json>
import socket, sys, json, hashlib

port = int(sys.argv[1]); out = sys.argv[2]

def raw(data, wait=3.0, read2=False):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.settimeout(wait)
    try: s.sendall(data)
    except OSError: pass
    buf = b""; closed = False; timed = False
    try:
        while len(buf) < 262144:
            chunk = s.recv(16384)
            if not chunk: closed = True; break
            buf += chunk
            if b"\r\n\r\n" in buf:
                head, body = buf.split(b"\r\n\r\n", 1)
                cl = None
                for line in head.split(b"\r\n")[1:]:
                    if line.lower().startswith(b"content-length:"):
                        try: cl = int(line.split(b":", 1)[1].strip())
                        except Exception: cl = None
                if cl is not None and len(body) >= cl:
                    if read2 and body.count(b"HTTP/1.1") < 1 and len(buf) < 100000:
                        # keep reading for second response briefly
                        s.settimeout(1.0)
                        continue
                    break
    except socket.timeout: timed = True
    except OSError: closed = True
    try: s.close()
    except OSError: pass
    return buf, closed, timed

def summarize(name, data, read2=False):
    buf, closed, timed = raw(data, read2=read2)
    head = buf.split(b"\r\n\r\n", 1)[0] if b"\r\n\r\n" in buf else buf[:400]
    lines = head.split(b"\r\n") if head else []
    status = lines[0].decode("latin1") if lines else ""
    hdrs = []
    for line in lines[1:]:
        if b":" in line:
            k, v = line.split(b":", 1)
            hdrs.append([k.strip().lower().decode("latin1"), v.strip().decode("latin1")])
    body = buf.split(b"\r\n\r\n", 1)[1] if b"\r\n\r\n" in buf else b""
    return {"name": name, "status": status, "headers": hdrs,
            "body": body.decode("latin1"), "body_len": len(body),
            "body_md5": hashlib.md5(body).hexdigest(),
            "closed": closed, "timed": timed,
            "raw_tail": buf[-120:].decode("latin1")}

H = b"Host: 127.0.0.1\r\n"
def req(method, path, extra=b"", ver=b"HTTP/1.1", body=b""):
    return method + b" " + path + b" " + ver + b"\r\n" + H + extra + b"\r\n" + body

cases = [
    ("head416", req(b"HEAD", b"/hello.txt", b"Range: bytes=999999-\r\n"), False),
    ("post404", req(b"POST", b"/nope.txt", b"Content-Length: 0\r\n"), False),
    ("r416bad", req(b"GET", b"/hello.txt", b"Range: bytes=abc-def\r\n"), False),
    ("head412", req(b"HEAD", b"/hello.txt", b'If-Match: "nope"\r\n'), False),
    ("e400cl", req(b"POST", b"/hello.txt", b"Content-Length: abc\r\n"), False),
    ("e301q", req(b"GET", b"/sub?x=1&y=2"), False),
    ("r206", req(b"GET", b"/hello.txt", b"Range: bytes=1-3\r\n"), False),
    ("head304", req(b"HEAD", b"/hello.txt", b'If-None-Match: *\r\n'), False),
    ("get304star", req(b"GET", b"/hello.txt", b'If-None-Match: *\r\n'), False),
    ("e404ka", req(b"GET", b"/nope.txt") + req(b"GET", b"/hello.txt"), True),
    ("e405ka", req(b"POST", b"/hello.txt", b"Content-Length: 0\r\n") + req(b"GET", b"/hello.txt"), True),
    ("e403file", req(b"GET", b"/noidx/inner/"), False),
    ("e301deep", req(b"GET", b"/sub/deep"), False),
    ("del404", req(b"DELETE", b"/nope.txt"), False),
    ("opt405", req(b"OPTIONS", b"/hello.txt"), False),
    ("e400te", req(b"POST", b"/hello.txt", b"Transfer-Encoding: chunked\r\nContent-Length: 5\r\n", b"HTTP/1.1", b"0\r\n\r\n"), False),
]

results = [summarize(n, d, r2) for n, d, r2 in cases]
json.dump(results, open(out, "w"), indent=1)
print("wrote", out, len(results))
