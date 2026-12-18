#!/usr/bin/env python3
# Segment T probe 3. Usage: probe_t3.py <port> <out.json>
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

def pipelined(name):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.settimeout(3)
    s.sendall(b"HEAD /sub HTTP/1.1\r\nHost: x\r\n\r\nGET /hello.txt HTTP/1.1\r\nHost: x\r\n\r\n")
    buf = b""
    try:
        while len(buf) < 65536:
            c = s.recv(8192)
            if not c: break
            buf += c
            if buf.count(b"HTTP/1.1") >= 2 and b"hello\n" in buf: break
    except socket.timeout: pass
    except OSError: pass
    s.close()
    codes = []
    for part in buf.split(b"HTTP/1.1 ")[1:]:
        try: codes.append(int(part[:3]))
        except Exception: pass
    return {"case": name, "code": codes[0] if codes else None, "codes": codes,
            "resp_bytes": len(buf), "body_head": buf[:120].decode("latin1")}

H = b"Host: x\r\n"
def total_head(n):
    # build head of exactly n bytes incl final CRLF: request line + Host + pad headers + blank
    line = b"GET /hello.txt HTTP/1.1\r\n" + H
    tail = b"\r\n"
    pad_total = n - len(line) - len(tail)
    hdrs = b""
    i = 0
    while pad_total > 0:
        chunk = min(pad_total, 100)
        if chunk < 12:
            # extend previous header value instead
            hdrs = hdrs[:-2] + b"v"*chunk + b"\r\n"
            pad_total = 0
            break
        hdr = b"X-P%d: " % i + b"v"*(chunk - len(b"X-P%d: \r\n" % i)) + b"\r\n"
        hdrs += hdr
        pad_total -= len(hdr)
        i += 1
    data = line + hdrs + tail
    assert len(data) == n, (len(data), n)
    return data

cases = [
 ("put_missing", b"PUT /nope.txt HTTP/1.1\r\n"+H+b"Content-Length: 0\r\n\r\n"),
 ("delete_missing", b"DELETE /nope.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("post_dir_slash", b"POST /sub/ HTTP/1.1\r\n"+H+b"Content-Length: 0\r\n\r\n"),
 ("post_noidx_slash", b"POST /noidx/ HTTP/1.1\r\n"+H+b"Content-Length: 0\r\n\r\n"),
 ("post_noidx_noslash", b"POST /noidx HTTP/1.1\r\n"+H+b"Content-Length: 0\r\n\r\n"),
 ("delete_dir_noslash", b"DELETE /sub HTTP/1.1\r\n"+H+b"\r\n"),
 ("post_file", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: 0\r\n\r\n"),
 ("ver_101", b"GET /hello.txt HTTP/10.1\r\n"+H+b"\r\n"),
 ("ver_1_01", b"GET /hello.txt HTTP/1.01\r\n"+H+b"\r\n"),
 ("ver_2_1", b"GET /hello.txt HTTP/2.1\r\n"+H+b"\r\n"),
 ("method_lead_hyphen", b"-GET /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("method_trail_hyphen", b"GET- /hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("header_name_dot", b"GET /hello.txt HTTP/1.1\r\n"+H+b"X.Bad: 1\r\n\r\n"),
 ("header_name_ctrl", b"GET /hello.txt HTTP/1.1\r\n"+H+b"X\x01Bad: 1\r\n\r\n"),
 ("header_name_tab", b"GET /hello.txt HTTP/1.1\r\n"+H+b"X\tBad: 1\r\n\r\n"),
 ("cl_empty", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length:\r\n\r\n"),
 ("cl_huge", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: 99999999999999999999\r\n\r\n"),
 ("cl_plus", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: +0\r\n\r\n"),
 ("cl_inner_space", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: 0 0\r\n\r\n"),
 ("te_cl_both", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Content-Length: 4\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n"),
 ("total_32760", total_head(32760)),
 ("total_32768", total_head(32768)),
 ("total_32770", total_head(32770)),
 ("total_33000", total_head(33000)),
 ("get09_missing", b"GET /nope.txt\r\n\r\n"),
 ("get09_noidx_slash", b"GET /noidx/\r\n\r\n"),
 ("get09_single_crlf", b"GET /hello.txt\r\n"),
 ("abs_userinfo", b"GET http://u:p@127.0.0.1/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("abs_https", b"GET https://127.0.0.1/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("abs_ftp", b"GET ftp://127.0.0.1/hello.txt HTTP/1.1\r\n"+H+b"\r\n"),
 ("target_query_only", b"GET ?a=b HTTP/1.1\r\n"+H+b"\r\n"),
 ("host_10_dup", b"GET /hello.txt HTTP/1.0\r\nHost: a\r\nHost: b\r\n\r\n"),
 ("host_10_empty", b"GET /hello.txt HTTP/1.0\r\nHost:\r\n\r\n"),
 ("ver_12_nohost", b"GET /hello.txt HTTP/1.2\r\n\r\n"),
 ("chunked_ok", b"POST /hello.txt HTTP/1.1\r\n"+H+b"Transfer-Encoding: chunked\r\n\r\n0\r\n\r\n"),
 ("lf_head_get", b"GET /hello.txt HTTP/1.1\nHost: x\nX-A: 1\n\n"),
 ("mixed_head", b"GET /hello.txt HTTP/1.1\r\nHost: x\n\r\n"),
 ("get_assets_root", b"GET /assets HTTP/1.1\r\n"+H+b"\r\n"),
 ("head_assets_root", b"HEAD /assets HTTP/1.1\r\n"+H+b"\r\n"),
 ("post_assets_root", b"POST /assets HTTP/1.1\r\n"+H+b"Content-Length: 0\r\n\r\n"),
]

results = []
for name, data in cases:
    r = summarize(name, data)
    results.append(r)
    print("%-24s code=%s loc=%s cl=%s body=%d closed=%s timeout=%s %r" % (
        name, r["code"], r["location"], r["content_length"], r["body_len"], r["closed"], r["timeout"], r["body_head"][:40]))
    time.sleep(0.05)
r = pipelined("pipelined_head301_get")
results.append(r)
print("pipelined_head301_get codes=%s bytes=%d" % (r.get("codes"), r["resp_bytes"]))
json.dump(results, open(out, "w"), indent=1)
print("WROTE", out, len(results))
