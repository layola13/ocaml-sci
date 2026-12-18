#!/usr/bin/env python3
# Segment T probe 5: Host shapes for absolute Location (muse 65027 ruling).
# Usage: probe_t5.py <port> <out.json>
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

def G(path, host=None, ver=b"HTTP/1.1", extra=b""):
    h = b"Host: " + host + b"\r\n" if host is not None else b""
    return b"GET " + path + b" " + ver + b"\r\n" + h + extra + b"\r\n"

cases = [
 ("host_plain", G(b"/sub", b"x")),
 ("host_with_port", G(b"/sub", b"x:9999")),
 ("host_with_serverport", G(b"/sub", b"x:%d" % port)),
 ("host_upper", G(b"/sub", b"X.COM")),
 ("host_trailing_dot", G(b"/sub", b"x.")),
 ("host_double_dot", G(b"/sub", b"x..")),
 ("host_underscore", G(b"/sub", b"x_y")),
 ("host_hyphen_lead", G(b"/sub", b"-x")),
 ("host_ipv4", G(b"/sub", b"10.0.0.9")),
 ("host_ipv4_port", G(b"/sub", b"10.0.0.9:8080")),
 ("host_ipv6", G(b"/sub", b"[::1]")),
 ("host_ipv6_port", G(b"/sub", b"[2001:DB8::1]:9999")),
 ("host_ipv6_nobracket", G(b"/sub", b"::1")),
 ("host_at", G(b"/sub", b"a@b")),
 ("host_colon_colon", G(b"/sub", b"x:9999:8888")),
 ("host_port_alpha", G(b"/sub", b"x:abc")),
 ("host_port_empty", G(b"/sub", b"x:")),
 ("host_port_huge", G(b"/sub", b"x:99999")),
 ("host_leading_dot", G(b"/sub", b".x")),
 ("host_pct", G(b"/sub", b"x%20y")),
 ("host_space_inside", G(b"/sub", b"x y")),
 ("host_tab_inside", G(b"/sub", b"x\ty")),
 ("host_ctrl", G(b"/sub", b"x\x01y")),
 ("host_highbyte", G(b"/sub", "xéy".encode("utf-8"))),
 ("host_long_200", G(b"/sub", b"a"*200)),
 ("host_long_4000", G(b"/sub", b"a"*4000)),
 ("host_long_8000", G(b"/sub", b"a"*8000)),
 ("http10_host", G(b"/sub", b"y", ver=b"HTTP/1.0")),
 ("http10_nohost", G(b"/sub", None, ver=b"HTTP/1.0")),
 ("http10_host_port", G(b"/sub", b"y:1234", ver=b"HTTP/1.0")),
 ("abs_form_dir", b"GET http://foo:1234/sub HTTP/1.1\r\nHost: x\r\n\r\n"),
 ("abs_form_nohost10", b"GET http://foo:1234/sub HTTP/1.0\r\n\r\n"),
 ("dir_query_host_port", G(b"/sub?a=b&c=d", b"x:9999")),
 ("dir_encoded_host_upper", G(b"/s%75b", b"X.COM")),
 ("head_host_port", b"HEAD /sub HTTP/1.1\r\nHost: x:9999\r\n\r\n"),
 ("post_host_port", b"POST /sub HTTP/1.1\r\nHost: x:9999\r\nContent-Length: 0\r\n\r\n"),
 ("file_host_at", G(b"/hello.txt", b"a@b")),
 ("file_host_colon2", G(b"/hello.txt", b"x:1:2")),
 ("file_host_upper", G(b"/hello.txt", b"X.COM")),
 ("dir_noidx_host_port", G(b"/noidx", b"x:9999")),
 ("dir_deep_host", G(b"/sub/deep", b"x")),
 ("host_ows", b"GET /sub HTTP/1.1\r\nHost:\tx:9999 \t\r\n\r\n"),
 ("host_case_name", b"GET /sub HTTP/1.1\r\nhOsT: x\r\n\r\n"),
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
