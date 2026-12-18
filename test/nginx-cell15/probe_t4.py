#!/usr/bin/env python3
import socket, sys, json, time
port = int(sys.argv[1]); out = sys.argv[2]
def raw(data, wait=2.5):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.settimeout(wait)
    try: s.sendall(data)
    except OSError: pass
    buf = b""; closed = False; timed = False
    try:
        while len(buf) < 262144:
            chunk = s.recv(8192)
            if not chunk:
                closed = True; break
            buf += chunk
            if b"\r\n\r\n" in buf:
                head, body = buf.split(b"\r\n\r\n", 1)
                cl = None
                for line in head.split(b"\r\n")[1:]:
                    if line.lower().startswith(b"content-length:"):
                        try: cl = int(line.split(b":",1)[1].strip())
                        except Exception: cl = None
                if cl is not None and len(body) >= cl: break
                if cl is None and len(body) > 0: break
    except socket.timeout: timed = True
    except OSError: closed = True
    try: s.close()
    except OSError: pass
    return buf, closed, timed
def summarize(name, data):
    buf, closed, timed = raw(data)
    head = buf.split(b"\r\n\r\n",1)[0] if b"\r\n\r\n" in buf else buf[:200]
    lines = head.split(b"\r\n") if head else []
    status = lines[0].decode("latin1") if lines else ""
    body = buf.split(b"\r\n\r\n",1)[1] if b"\r\n\r\n" in buf else b""
    code = None
    parts = status.split(" ")
    if len(parts) >= 2:
        try: code = int(parts[1])
        except Exception: code = None
    return {"case": name, "code": code, "status_line": status, "body_len": len(body),
            "body_head": body[:60].decode("latin1"), "closed": closed, "timeout": timed, "resp_bytes": len(buf)}
H = b"Host: x\r\n"
def total_head(n):
    line = b"GET /hello.txt HTTP/1.1\r\n" + H
    tail = b"\r\n"
    pad_total = n - len(line) - len(tail)
    hdrs = b""; i = 0
    while pad_total > 0:
        chunk = min(pad_total, 100)
        if chunk < 12:
            hdrs = hdrs[:-2] + b"v"*chunk + b"\r\n"; pad_total = 0; break
        hdr = b"X-P%d: " % i + b"v"*(chunk - len(b"X-P%d: \r\n" % i)) + b"\r\n"
        hdrs += hdr; pad_total -= len(hdr); i += 1
    data = line + hdrs + tail
    assert len(data) == n
    return data
def line_of_len(n):
    base = b"GET / HTTP/1.1\r\n"; k = n - len(base)
    return b"GET /" + b"a"*k + b" HTTP/1.1\r\n" + H + b"\r\n"
def hline_of_len(n):
    k = n - len(b"X-Big: \r\n")
    return b"GET /hello.txt HTTP/1.1\r\n" + H + b"X-Big: " + b"b"*k + b"\r\n\r\n"
cases = [
 ("ver_09explicit", b"GET /hello.txt HTTP/0.9\r\n\r\n"),
 ("ver_009", b"GET /hello.txt HTTP/00.9\r\n\r\n"),
 ("ver_1_00", b"GET /hello.txt HTTP/1.00\r\n\r\n"),
 ("ver_19", b"GET /hello.txt HTTP/1.9\r\n"+H+b"\r\n"),
 ("ver_19_nohost", b"GET /hello.txt HTTP/1.9\r\n\r\n"),
 ("ver_0_10", b"GET /hello.txt HTTP/0.10\r\n\r\n"),
 ("abs_badport", b"GET http://127.0.0.1:abc/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("abs_bigport", b"GET http://127.0.0.1:99999/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("abs_empty_auth", b"GET http:///hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("abs_scheme_digit", b"GET 1http://127.0.0.1/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("abs_ipv6", b"GET http://[::1]/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("total_33780", total_head(33780)),
 ("total_33792", total_head(33792)),
 ("total_33794", total_head(33794)),
 ("total_33800", total_head(33800)),
 ("total_34000", total_head(34000)),
 ("total_35000", total_head(35000)),
 ("te_gzip", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Transfer-Encoding: gzip\r\n\r\n"),
 ("host_value_ctrl", b"GET /hello.txt HTTP/1.1\r\nHost: a\x01b\r\n\r\n"),
 ("host_value_space", b"GET /hello.txt HTTP/1.1\r\nHost: a b\r\n\r\n"),
 ("line_8193", line_of_len(8193)),
 ("hline_8193", hline_of_len(8193)),
 ("cl_19digits", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: 9999999999999999999\r\n\r\n"),
 ("get09_abs", b"GET http://127.0.0.1/hello.txt\r\n\r\n"),
 ("head09_file", b"HEAD /hello.txt\r\n\r\n"),
 ("options09", b"OPTIONS /hello.txt\r\n\r\n"),
 ("get09_query", b"GET /hello.txt?a=b\r\n\r\n"),
]
results = []
for name, data in cases:
    r = summarize(name, data); results.append(r)
    print("%-20s code=%s body=%d resp=%d closed=%s timeout=%s %r" % (name, r["code"], r["body_len"], r["resp_bytes"], r["closed"], r["timeout"], r["body_head"][:35]))
    time.sleep(0.05)
json.dump(results, open(out, "w"), indent=1)
print("WROTE", out, len(results))
