#!/usr/bin/env python3
# Segment W probe: error-page bodies, 304 headers, mime table.
# Usage: probe_w.py <port> <out.json>
import socket, sys, json, hashlib

port = int(sys.argv[1]); out = sys.argv[2]

def raw(data, wait=3.0):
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
    except socket.timeout: timed = True
    except OSError: closed = True
    try: s.close()
    except OSError: pass
    return buf, closed, timed

def summarize(name, data):
    buf, closed, timed = raw(data)
    head = buf.split(b"\r\n\r\n", 1)[0] if b"\r\n\r\n" in buf else buf[:400]
    lines = head.split(b"\r\n") if head else []
    status = lines[0].decode("latin1") if lines else ""
    hdrs = []; hdict = {}
    for line in lines[1:]:
        if b":" in line:
            k, v = line.split(b":", 1)
            k = k.strip().lower().decode("latin1"); v = v.strip().decode("latin1")
            hdrs.append([k, v]); hdict[k] = v
    body = buf.split(b"\r\n\r\n", 1)[1] if b"\r\n\r\n" in buf else b""
    return {"name": name, "status": status, "headers": hdrs,
            "body": body.decode("latin1"), "body_len": len(body),
            "body_md5": hashlib.md5(body).hexdigest(),
            "closed": closed, "timed": timed, "_hdict": hdict}

H = b"Host: 127.0.0.1\r\n"
def req(method, path, extra=b"", ver=b"HTTP/1.1", body=b""):
    return method + b" " + path + b" " + ver + b"\r\n" + H + extra + b"\r\n" + body

cases = []
cases.append(("e404", req(b"GET", b"/nope.txt")))
cases.append(("e403dir", req(b"GET", b"/noidx/")))
cases.append(("e405post", req(b"POST", b"/hello.txt", b"Content-Length: 0\r\n")))
cases.append(("e405put", req(b"PUT", b"/hello.txt", b"Content-Length: 0\r\n")))
cases.append(("e416", req(b"GET", b"/hello.txt", b"Range: bytes=999999-\r\n")))
cases.append(("e301dir", req(b"GET", b"/sub")))
cases.append(("e400hdr", b"GET /hello.txt HTTP/1.1\r\nBadHeaderLine\r\n" + H + b"\r\n"))
cases.append(("e400host", b"GET /hello.txt HTTP/1.1\r\nHost: bad host\r\n\r\n"))
cases.append(("e505", req(b"GET", b"/hello.txt", b"", b"HTTP/2.0")))
cases.append(("e414", req(b"GET", b"/" + b"a" * 9000)))
cases.append(("e501", req(b"FOO", b"/hello.txt")))
cases.append(("e411", req(b"POST", b"/hello.txt")))
cases.append(("head404", req(b"HEAD", b"/nope.txt")))
cases.append(("head403", req(b"HEAD", b"/noidx/")))
cases.append(("head301", req(b"HEAD", b"/sub")))
cases.append(("e431big", req(b"GET", b"/hello.txt", b"X-Big: " + b"b" * 20000 + b"\r\n")))
cases.append(("ok200", req(b"GET", b"/hello.txt")))
for e in ["md","json","css","js","png","gif","jpg","svg","xml","pdf","xyz","woff2","ico","mp4","zip","gz","wasm","avif","webp","txt","html","bin"]:
    cases.append(("mime_" + e, req(b"GET", ("/m." + e).encode())))

results = []
etag = None; lm = None
for name, data in cases:
    r = summarize(name, data)
    if name == "ok200":
        etag = r["_hdict"].get("etag"); lm = r["_hdict"].get("last-modified")
    results.append(r)

# 304 via If-None-Match using captured etag
if etag:
    r = summarize("c304inm", req(b"GET", b"/hello.txt", ("If-None-Match: " + etag + "\r\n").encode()))
    results.append(r)
if lm:
    r = summarize("c304ims", req(b"GET", b"/hello.txt", ("If-Modified-Since: " + lm + "\r\n").encode()))
    results.append(r)
# 412 via If-Match mismatch
r = summarize("c412", req(b"GET", b"/hello.txt", b'If-Match: "nope"\r\n'))
results.append(r)

for r in results:
    r.pop("_hdict", None)
json.dump(results, open(out, "w"), indent=1)
print("wrote", out, len(results), "cases; etag=", etag)
