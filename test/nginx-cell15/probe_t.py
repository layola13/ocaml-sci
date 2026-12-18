#!/usr/bin/env python3
# Segment T probe: malformed request line / oversize head / HEAD dir 301.
# Usage: probe_t.py <port> <out.json>
import socket, sys, json, time

port = int(sys.argv[1]); out = sys.argv[2]

def raw(data, wait=2.5):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.settimeout(wait)
    try:
        s.sendall(data)
    except OSError:
        pass
    buf = b""; closed = False; timed = False
    try:
        while len(buf) < 65536:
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
                if cl is not None and len(body) >= cl:
                    break
                if cl is None and len(body) > 0:
                    break
    except socket.timeout:
        timed = True
    except OSError:
        closed = True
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
            "body_len": len(body), "closed": closed, "timeout": timed,
            "resp_bytes": len(buf)}

H = b"Host: x\r\n"
cases = [
 ("garbage_nospace", b"GARBAGE\r\n\r\n"),
 ("only_method_path", b"GET /\r\n\r\n"),
 ("bad_version_99", b"GET / HTTP/9.9\r\n"+H+b"\r\n"),
 ("bad_version_20", b"GET / HTTP/2.0\r\n"+H+b"\r\n"),
 ("version_garbage", b"GET / XYZ\r\n"+H+b"\r\n"),
 ("version_lower", b"GET / http/1.1\r\n"+H+b"\r\n"),
 ("double_space", b"GET  /hello.txt  HTTP/1.1\r\n"+H+b"\r\n"),
 ("tab_sep", b"GET\t/hello.txt\tHTTP/1.1\r\n"+H+b"\r\n"),
 ("leading_space", b" GET /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("trailing_junk", b"GET /hello.txt HTTP/1.1 EXTRA\r\n"+H+b"\r\n"),
 ("method_badchar", b"G@T /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("method_lower", b"get /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("method_unknown", b"FOO /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("target_noslash", b"GET hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("target_star_options", b"OPTIONS * HTTP/1.1\r\n"+H+b"\r\n"),
 ("target_absolute", b"GET http://127.0.0.1/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("target_empty", b"GET  HTTP/1.1\r\n"+H+b"\r\n"),
 ("ctrl_in_target", b"GET /hel\x01lo.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("del_in_method", b"GE\x7fT /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("no_host_11", b"GET /hello.txt HTTP/1.1\r\n\r\n"),
 ("http10_nohost", b"GET /hello.txt HTTP/1.0\r\n\r\n"),
 ("lf_only", b"GET /hello.txt HTTP/1.1\nHost: x\n\n"),
 ("header_nocolon", b"GET /hello.txt HTTP/1.1\r\n"+H+b"BadHeaderLine\r\n\r\n"),
 ("header_space_colon", b"GET /hello.txt HTTP/1.1\r\nHost : x\r\n\r\n"),
 ("long_uri_9000", b"GET /"+b"a"*9000+b" HTTP/1.1\r\n"+H+b"\r\n"),
 ("long_header_9000", b"GET /hello.txt HTTP/1.1\r\n"+H+b"X-Big: "+b"b"*9000+b"\r\n\r\n"),
 ("long_method_9000", b"A"*9000+b" /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("many_headers", b"GET /hello.txt HTTP/1.1\r\n"+H+b"".join(b"X-H%d: "%i + b"v"*80 + b"\r\n" for i in range(200))+b"\r\n"),
 ("version_10_ok", b"GET /hello.txt HTTP/1.0\r\n\r\n"),
 ("empty_line_first", b"\r\nGET /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("nul_in_line", b"GET /\x00 HTTP/1.1\r\n"+H+b"\r\n"),
 ("version_1_only", b"GET /hello.txt HTTP/1\r\n"+H+b"\r\n"),
 ("version_01", b"GET /hello.txt HTTP/0.1\r\n"+H+b"\r\n"),
 ("head_dir_noslash", b"HEAD /sub HTTP/1.1\r\n"+H+b"\r\n"),
 ("get_dir_noslash", b"GET /sub HTTP/1.1\r\n"+H+b"\r\n"),
 ("head_dir_noslash_q", b"HEAD /sub?a=b HTTP/1.1\r\n"+H+b"\r\n"),
 ("head_noidx_noslash", b"HEAD /noidx HTTP/1.1\r\n"+H+b"\r\n"),
 ("post_dir_noslash", b"POST /sub HTTP/1.1\r\n"+H+b"Content-Length: 0\r\n\r\n"),
 ("head_file_ctrl", b"HEAD /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("get_file_ctrl", b"GET /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("head_missing", b"HEAD /nope.txt HTTP/1.1\r\n"+H+b"\r\n"),
]

results = []
for name, data in cases:
    r = summarize(name, data)
    results.append(r)
    print("%-24s code=%s loc=%s cl=%s body=%d closed=%s timeout=%s" % (
        name, r["code"], r["location"], r["content_length"], r["body_len"], r["closed"], r["timeout"]))
    time.sleep(0.05)

json.dump(results, open(out, "w"), indent=1)
print("WROTE", out, len(results))
