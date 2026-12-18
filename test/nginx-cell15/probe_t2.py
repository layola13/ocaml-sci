#!/usr/bin/env python3
# Segment T probe 2: boundary + extra malformed cases. Usage: probe_t2.py <port> <out.json>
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
    hdrs = {}
    for line in lines[1:]:
        if b":" in line:
            k, v = line.split(b":",1)
            hdrs[k.strip().lower().decode("latin1")] = v.strip().decode("latin1")
    body = buf.split(b"\r\n\r\n",1)[1] if b"\r\n\r\n" in buf else b""
    code = None
    parts = status.split(" ")
    if len(parts) >= 2:
        try: code = int(parts[1])
        except Exception: code = None
    return {"case": name, "code": code, "status_line": status,
            "location": hdrs.get("location"), "content_length": hdrs.get("content-length"),
            "connection": hdrs.get("connection"), "allow": hdrs.get("allow"),
            "body_len": len(body), "body_head": body[:80].decode("latin1"),
            "closed": closed, "timeout": timed, "resp_bytes": len(buf)}

H = b"Host: x\r\n"
def line_of_len(n):
    # request line total length incl CRLF = n: "GET /" + a*k + " HTTP/1.1\r\n"
    base = b"GET / HTTP/1.1\r\n"
    k = n - len(base)
    return b"GET /" + b"a"*k + b" HTTP/1.1\r\n" + H + b"\r\n"
def hline_of_len(n):
    # header line "X-Big: " + b*k + "\r\n" total n
    k = n - len(b"X-Big: \r\n")
    return b"GET /hello.txt HTTP/1.1\r\n" + H + b"X-Big: " + b"b"*k + b"\r\n\r\n"

cases = [
 ("ver_trailing_space", b"GET /hello.txt HTTP/1.1 \r\n"+H+b"\r\n"),
 ("ver_12", b"GET /hello.txt HTTP/1.2\r\n"+H+b"\r\n"),
 ("ver_30", b"GET /hello.txt HTTP/3.0\r\n"+H+b"\r\n"),
 ("ver_011", b"GET /hello.txt HTTP/01.1\r\n"+H+b"\r\n"),
 ("ver_110", b"GET /hello.txt HTTP/1.10\r\n"+H+b"\r\n"),
 ("get_alone", b"GET\r\n\r\n"),
 ("head_09", b"HEAD /hello.txt\r\n\r\n"),
 ("post_09", b"POST /hello.txt\r\n\r\n"),
 ("get09_headers", b"GET /hello.txt\r\nHost: x\r\n\r\n"),
 ("get09_noslash", b"GET hello.txt\r\n\r\n"),
 ("get09_dir", b"GET /sub\r\n\r\n"),
 ("abs_nopath", b"GET http://127.0.0.1 HTTP/1.1\r\n"+H+b"\r\n"),
 ("abs_upper_scheme", b"GET HTTP://127.0.0.1/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("abs_query_only", b"GET http://127.0.0.1?a=b HTTP/1.1\r\n"+H+b"\r\n"),
 ("abs_port", b"GET http://127.0.0.1:9999/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("dup_host", b"GET /hello.txt HTTP/1.1\r\nHost: a\r\nHost: b\r\n\r\n"),
 ("empty_host", b"GET /hello.txt HTTP/1.1\r\nHost:\r\n\r\n"),
 ("host_spaces", b"GET /hello.txt HTTP/1.1\r\nHost:   \r\n\r\n"),
 ("obs_fold", b"GET /hello.txt HTTP/1.1\r\n"+H+b"X-A: 1\r\n 2\r\n\r\n"),
 ("ctrl_header_value", b"GET /hello.txt HTTP/1.1\r\n"+H+b"X-A: a\x01b\r\n\r\n"),
 ("cl_abc", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: abc\r\n\r\n"),
 ("cl_dup_same", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: 0\r\nContent-Length: 0\r\n\r\n"),
 ("cl_dup_diff", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: 0\r\nContent-Length: 3\r\n\r\nabc"),
 ("cl_negative", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: -1\r\n\r\n"),
 ("cl_space_val", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: 0 \r\n\r\n"),
 ("post_missing", b"POST /nope.txt HTTP/1.1\r\n"+H+b"Content-Length: 0\r\n\r\n"),
 ("put_dir_noslash", b"PUT /sub HTTP/1.1\r\n"+H+b"Content-Length: 0\r\n\r\n"),
 ("options_dir_noslash", b"OPTIONS /sub HTTP/1.1\r\n"+H+b"\r\n"),
 ("options_file", b"OPTIONS /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("method_hyphen", b"M-SEARCH /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("method_digit", b"G3T /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("target_pct01", b"GET /hel%01lo.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("target_fragment", b"GET /hello.txt#frag HTTP/1.1\r\n"+H+b"\r\n"),
 ("target_backslash", b"GET /hel\\lo.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("target_utf8", "GET /héllo.txt HTTP/1.1\r\n".encode("utf-8")+H+b"\r\n"),
 ("header_name_underscore", b"GET /hello.txt HTTP/1.1\r\n"+H+b"X_Bad: 1\r\n\r\n"),
 ("header_name_at", b"GET /hello.txt HTTP/1.1\r\n"+H+b"X@Bad: 1\r\n\r\n"),
 ("empty_header_name", b"GET /hello.txt HTTP/1.1\r\n"+H+b": v\r\n\r\n"),
 ("total_head_40000", b"GET /hello.txt HTTP/1.1\r\n"+H+b"".join(b"X-H%d: "%i + b"v"*90 + b"\r\n" for i in range(400))+b"\r\n"),
 ("line_8185", line_of_len(8185)),
 ("line_8190", line_of_len(8190)),
 ("line_8192", line_of_len(8192)),
 ("line_8194", line_of_len(8194)),
 ("line_8200", line_of_len(8200)),
 ("hline_8185", hline_of_len(8185)),
 ("hline_8192", hline_of_len(8192)),
 ("hline_8194", hline_of_len(8194)),
 ("hline_8200", hline_of_len(8200)),
 ("hline_9000_body", hline_of_len(9000)),
 ("head_http10_dir", b"HEAD /sub HTTP/1.0\r\n\r\n"),
 ("get_dir_encoded", b"GET /s%75b HTTP/1.1\r\n"+H+b"\r\n"),
 ("head_dir_encoded", b"HEAD /s%75b HTTP/1.1\r\n"+H+b"\r\n"),
]

results = []
for name, data in cases:
    r = summarize(name, data)
    results.append(r)
    print("%-24s code=%s loc=%s cl=%s body=%d closed=%s timeout=%s body_head=%r" % (
        name, r["code"], r["location"], r["content_length"], r["body_len"], r["closed"], r["timeout"], r["body_head"][:40]))
    time.sleep(0.05)
json.dump(results, open(out, "w"), indent=1)
print("WROTE", out, len(results))
