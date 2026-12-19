#!/usr/bin/env python3
# Segment X counterexample probe: edge head classes.
# Usage: probe_x2.py <port> <out.json>
import socket, sys, json, hashlib, time

port = int(sys.argv[1]); out = sys.argv[2]

def raw(data, wait=3.0):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.settimeout(wait)
    try: s.sendall(data)
    except OSError: pass
    buf = b""; closed = False; timed = False
    try:
        while len(buf) < 4194304:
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
    t0 = time.time()
    buf, closed, timed = raw(data)
    heads = []
    rest = buf
    while b"\r\n\r\n" in rest and len(heads) < 3:
        h, rest = rest.split(b"\r\n\r\n", 1)
        lines = h.split(b"\r\n")
        status = lines[0].decode("latin1") if lines else ""
        hdrs = []
        for line in lines[1:]:
            if b":" in line:
                k, v = line.split(b":", 1)
                hdrs.append([k.decode("latin1"), v.strip().decode("latin1")])
        heads.append({"status": status, "headers": hdrs})
        cl = 0
        for k, v in hdrs:
            if k.lower() == "content-length":
                try: cl = int(v)
                except Exception: cl = 0
        if status.split(" ")[1:2] == ["100"]:
            continue
        rest = rest[cl:]
        break
    body = buf.split(b"\r\n\r\n", 1)[1] if b"\r\n\r\n" in buf else buf
    return {"name": name, "heads": heads, "body": body.decode("latin1"),
            "body_len": len(body), "closed": closed, "timed": timed, "t0": t0}

H = b"Host: 127.0.0.1\r\n"
def req(method, path, extra=b"", ver=b"HTTP/1.1", body=b""):
    return method + b" " + path + b" " + ver + b"\r\n" + H + extra + b"\r\n" + body

cases = []
cases.append(("v09bad", b"FOO /hello.txt\r\n"))
cases.append(("v09post", b"POST /hello.txt\r\n"))
cases.append(("e501te", b"FOO /hello.txt HTTP/1.1\r\n" + H + b"Transfer-Encoding: chunked\r\n\r\n0\r\n\r\n"))
cases.append(("expect100", req(b"POST", b"/hello.txt", b"Content-Length: 3\r\nExpect: 100-continue\r\n", b"HTTP/1.1", b"abc")))
cases.append(("expect100get", req(b"GET", b"/hello.txt", b"Expect: 100-continue\r\n")))
cases.append(("http10_404", req(b"GET", b"/nope.txt", b"", b"HTTP/1.0")))
cases.append(("http10_301", req(b"GET", b"/sub", b"", b"HTTP/1.0")))
cases.append(("http10_304pre", req(b"GET", b"/hello.txt", b"If-Modified-Since: Wed, 01 Jan 2031 00:00:00 GMT\r\n", b"HTTP/1.0")))
cases.append(("absform", b"GET http://127.0.0.1/hello.txt HTTP/1.1\r\n" + H + b"\r\n"))
cases.append(("r_empty416", req(b"GET", b"/hello.txt", b"Range: bytes=6-6\r\n")))
cases.append(("r_full206", req(b"GET", b"/hello.txt", b"Range: bytes=0-\r\n")))
cases.append(("r_neg0", req(b"GET", b"/hello.txt", b"Range: bytes=-0\r\n")))
cases.append(("r_multi_head", req(b"HEAD", b"/big.txt", b"Range: bytes=0-9,100-109\r\n")))
cases.append(("r_multi_ims304", req(b"GET", b"/big.txt", b"Range: bytes=0-9,100-109\r\nIf-Modified-Since: Wed, 01 Jan 2031 00:00:00 GMT\r\n")))
cases.append(("inm_star404", req(b"GET", b"/nope.txt", b"If-None-Match: *\r\n")))
cases.append(("iums412", req(b"GET", b"/hello.txt", b"If-Unmodified-Since: Wed, 01 Jan 2020 00:00:00 GMT\r\n")))
cases.append(("ifrange_miss200", req(b"GET", b"/hello.txt", b'If-Range: "zzz"\r\nRange: bytes=0-2\r\n')))
cases.append(("conn_multi", req(b"GET", b"/hello.txt", b"Connection: keep-alive, close\r\n")))
cases.append(("big200", req(b"GET", b"/big.txt")))
cases.append(("huge_range", req(b"GET", b"/big.txt", b"Range: bytes=0-99\r\n")))
cases.append(("dir_slash_idx", req(b"GET", b"/sub/")))
cases.append(("encoded301", req(b"GET", b"/sub%2fdeep")))
cases.append(("trace405", req(b"TRACE", b"/hello.txt")))
cases.append(("opt_star", req(b"OPTIONS", b"*")))
cases.append(("get_qs200", req(b"GET", b"/hello.txt?a=b&c=d")))
cases.append(("head_big", req(b"HEAD", b"/big.txt")))

results = []
for name, data in cases:
    results.append(summarize(name, data))

json.dump(results, open(out, "w"), indent=1)
print("wrote", out, len(results), "cases")
