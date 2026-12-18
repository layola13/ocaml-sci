#!/usr/bin/env python3
# Segment X probe: Server/Date headers + header order/case.
# Captures RAW response heads (case preserved).
# Usage: probe_x.py <port> <out.json>
import socket, sys, json, hashlib, time

port = int(sys.argv[1]); out = sys.argv[2]

def raw(data, wait=3.0, read2=False):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.settimeout(wait)
    try: s.sendall(data)
    except OSError: pass
    buf = b""; closed = False; timed = False
    try:
        while len(buf) < 1048576:
            chunk = s.recv(16384)
            if not chunk: closed = True; break
            buf += chunk
            if read2:
                if buf.count(b"\r\n\r\n") >= 2 and len(buf) > buf.rfind(b"\r\n\r\n") + 4:
                    # crude: second head complete + some body
                    pass
                if buf.count(b"HTTP/1.1") >= 2 and buf.rstrip().endswith(b"hello"):
                    break
                continue
            if b"\r\n\r\n" in buf:
                head, body = buf.split(b"\r\n\r\n", 1)
                cl = None; chunked = False
                for line in head.split(b"\r\n")[1:]:
                    ll = line.lower()
                    if ll.startswith(b"content-length:"):
                        try: cl = int(line.split(b":", 1)[1].strip())
                        except Exception: cl = None
                    if ll.startswith(b"transfer-encoding:") and b"chunked" in ll:
                        chunked = True
                if cl is not None and len(body) >= cl: break
                if chunked and body.endswith(b"0\r\n\r\n"): break
                if cl is None and not chunked and head.split(b"\r\n")[0].split(b" ")[1:2] == [b"304"]:
                    break
    except socket.timeout: timed = True
    except OSError: closed = True
    try: s.close()
    except OSError: pass
    return buf, closed, timed

def summarize(name, data, read2=False):
    t0 = time.time()
    buf, closed, timed = raw(data, read2=read2)
    t1 = time.time()
    heads = []
    rest = buf
    # split up to two heads for ka case
    parts = []
    while b"\r\n\r\n" in rest and len(parts) < 2:
        h, rest = rest.split(b"\r\n\r\n", 1)
        parts.append(h)
        if not read2: break
        # skip body by CL of this head
        cl = 0
        for line in h.split(b"\r\n")[1:]:
            if line.lower().startswith(b"content-length:"):
                try: cl = int(line.split(b":", 1)[1].strip())
                except Exception: cl = 0
        rest = rest[cl:]
    for h in parts:
        lines = h.split(b"\r\n")
        status = lines[0].decode("latin1") if lines else ""
        hdrs = []
        for line in lines[1:]:
            if b":" in line:
                k, v = line.split(b":", 1)
                hdrs.append([k.decode("latin1"), v.strip().decode("latin1")])
        heads.append({"status": status, "headers": hdrs})
    body = buf.split(b"\r\n\r\n", 1)[1] if b"\r\n\r\n" in buf else buf
    return {"name": name, "heads": heads, "raw_head": (parts[0].decode("latin1") if parts else buf[:200].decode("latin1")),
            "body": body.decode("latin1"),
            "body_len": len(body), "body_md5": hashlib.md5(body).hexdigest(),
            "closed": closed, "timed": timed, "t0": t0, "t1": t1}

H = b"Host: 127.0.0.1\r\n"
def req(method, path, extra=b"", ver=b"HTTP/1.1", body=b"", host=True):
    return method + b" " + path + b" " + ver + b"\r\n" + (H if host else b"") + extra + b"\r\n" + body

cases = []
cases.append(("get200", req(b"GET", b"/hello.txt")))
cases.append(("head200", req(b"HEAD", b"/hello.txt")))
cases.append(("get200empty", req(b"GET", b"/empty")))
cases.append(("getindex", req(b"GET", b"/")))
cases.append(("r206", req(b"GET", b"/hello.txt", b"Range: bytes=1-3\r\n")))
cases.append(("r206suffix", req(b"GET", b"/hello.txt", b"Range: bytes=-2\r\n")))
cases.append(("r206multi", req(b"GET", b"/big.txt", b"Range: bytes=0-9,100-109,200-209\r\n")))
cases.append(("head206", req(b"HEAD", b"/hello.txt", b"Range: bytes=1-3\r\n")))
cases.append(("r416", req(b"GET", b"/hello.txt", b"Range: bytes=999999-\r\n")))
cases.append(("head416", req(b"HEAD", b"/hello.txt", b"Range: bytes=999999-\r\n")))
cases.append(("e404", req(b"GET", b"/nope.txt")))
cases.append(("head404", req(b"HEAD", b"/nope.txt")))
cases.append(("e403dir", req(b"GET", b"/noidx/")))
cases.append(("e301dir", req(b"GET", b"/sub")))
cases.append(("e301q", req(b"GET", b"/sub?x=1&y=2")))
cases.append(("head301", req(b"HEAD", b"/sub")))
cases.append(("e405", req(b"POST", b"/hello.txt", b"Content-Length: 0\r\n")))
cases.append(("post404", req(b"POST", b"/nope.txt", b"Content-Length: 0\r\n")))
cases.append(("e400host", b"GET /hello.txt HTTP/1.1\r\nHost: bad host\r\n\r\n"))
cases.append(("e400hdr", b"GET /hello.txt HTTP/1.1\r\nBadHeaderLine\r\n" + H + b"\r\n"))
cases.append(("e414", req(b"GET", b"/" + b"a" * 9000)))
cases.append(("e505", req(b"GET", b"/hello.txt", b"", b"HTTP/2.0")))
cases.append(("e431big", req(b"GET", b"/hello.txt", b"X-Big: " + b"b" * 20000 + b"\r\n")))
cases.append(("foo405", req(b"FOO", b"/hello.txt")))
cases.append(("http10", req(b"GET", b"/hello.txt", b"", b"HTTP/1.0")))
cases.append(("http10ka", req(b"GET", b"/hello.txt", b"Connection: keep-alive\r\n", b"HTTP/1.0")))
cases.append(("http11close", req(b"GET", b"/hello.txt", b"Connection: close\r\n")))
cases.append(("v09", b"GET /hello.txt\r\n"))
cases.append(("c412", req(b"GET", b"/hello.txt", b'If-Match: "nope"\r\n')))
cases.append(("head412", req(b"HEAD", b"/hello.txt", b'If-Match: "nope"\r\n')))
cases.append(("inm_miss200", req(b"GET", b"/hello.txt", b'If-None-Match: "zzz"\r\n')))

results = []
etag = None; lm = None
for name, data in cases:
    r = summarize(name, data)
    if name == "get200" and r["heads"]:
        for k, v in r["heads"][0]["headers"]:
            if k.lower() == "etag": etag = v
            if k.lower() == "last-modified": lm = v
    results.append(r)

if etag:
    results.append(summarize("c304inm", req(b"GET", b"/hello.txt", ("If-None-Match: " + etag + "\r\n").encode())))
    results.append(summarize("head304", req(b"HEAD", b"/hello.txt", ("If-None-Match: " + etag + "\r\n").encode())))
    results.append(summarize("ifrange206", req(b"GET", b"/hello.txt", ("If-Range: " + etag + "\r\nRange: bytes=0-2\r\n").encode())))
if lm:
    results.append(summarize("c304ims", req(b"GET", b"/hello.txt", ("If-Modified-Since: " + lm + "\r\n").encode())))

# keep-alive: two requests on one connection (pipelined send)
ka = req(b"GET", b"/hello.txt") + req(b"GET", b"/hello.txt", b"Connection: close\r\n")
results.append(summarize("ka2", ka, read2=True))
# keep-alive after error
ka2 = req(b"GET", b"/nope.txt") + req(b"GET", b"/hello.txt", b"Connection: close\r\n")
results.append(summarize("ka_err2", ka2, read2=True))

json.dump(results, open(out, "w"), indent=1)
print("wrote", out, len(results), "cases; etag=", etag)
