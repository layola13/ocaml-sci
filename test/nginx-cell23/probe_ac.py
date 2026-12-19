#!/usr/bin/env python3
# Segment AC: alias-surface differential (assets fixture alignment + alias parity).
import socket, sys, json, hashlib
port = int(sys.argv[1]); out = sys.argv[2]
def run(method, path, extra=b"", body=b""):
    s = socket.create_connection(("127.0.0.1", port), timeout=8)
    req = method + b" " + path + b" HTTP/1.1\r\nHost: x\r\nConnection: close\r\n" + extra
    if body: req += b"Content-Length: " + str(len(body)).encode() + b"\r\n"
    req += b"\r\n" + body
    s.sendall(req)
    buf = b""; s.settimeout(8)
    try:
        while True:
            d = s.recv(262144)
            if not d: break
            buf += d
    except OSError: pass
    s.close()
    head, _, b = buf.partition(b"\r\n\r\n")
    lines = head.decode("latin1").split("\r\n")
    hd = {}
    for l in lines[1:]:
        if ":" in l:
            k, v = l.split(":", 1); hd[k.strip().lower()] = v.strip()
    loc = hd.get("location")
    loc_path = None
    if loc:
        rest = loc.split("://", 1)[-1]
        loc_path = "/" + rest.split("/", 1)[-1] if "/" in rest else rest
    return {"status": lines[0] if lines else "", "cl": hd.get("content-length"),
            "ct": hd.get("content-type"), "loc_path": loc_path,
            "body_len": len(b), "md5": hashlib.md5(b).hexdigest()}
R = {}
R["get_assets"] = run(b"GET", b"/assets")
R["head_assets"] = run(b"HEAD", b"/assets")
R["post_assets"] = run(b"POST", b"/assets", body=b"abc")
R["put_assets"] = run(b"PUT", b"/assets", body=b"abc")
R["brew_assets"] = run(b"BREW", b"/assets")
R["delete_assets"] = run(b"DELETE", b"/assets")
R["get_assets_slash"] = run(b"GET", b"/assets/")
R["head_assets_slash"] = run(b"HEAD", b"/assets/")
R["post_assets_slash"] = run(b"POST", b"/assets/", body=b"abc")
R["get_assets_file"] = run(b"GET", b"/assets/a.txt")
R["head_assets_file"] = run(b"HEAD", b"/assets/a.txt")
R["post_assets_file"] = run(b"POST", b"/assets/a.txt", body=b"abc")
R["get_assets_index"] = run(b"GET", b"/assets/index.html")
R["get_assets_nope"] = run(b"GET", b"/assets/nope")
R["post_assets_nope"] = run(b"POST", b"/assets/nope", body=b"abc")
R["get_assets_sibling"] = run(b"GET", b"/assetsa.txt")
R["get_assets_sibling2"] = run(b"GET", b"/assets2")
R["get_assets_query"] = run(b"GET", b"/assets?x=1")
R["get_assets_file_query"] = run(b"GET", b"/assets/a.txt?x=1")
R["get_assets_dslash"] = run(b"GET", b"/assets//a.txt")
R["get_assets_dotdot"] = run(b"GET", b"/assets/../hello.txt")
R["range_assets"] = run(b"GET", b"/assets", b"Range: bytes=0-3\r\n")
R["range_assets_file"] = run(b"GET", b"/assets/a.txt", b"Range: bytes=0-3\r\n")
R["ifmatch_assets"] = run(b"GET", b"/assets", b'If-Match: *\r\n')
R["inm_assets"] = run(b"GET", b"/assets", b'If-None-Match: *\r\n')
R["ims_assets"] = run(b"GET", b"/assets", b"If-Modified-Since: Wed, 01 Jan 2031 00:00:00 GMT\r\n")
R["ifmatch_assets_file"] = run(b"GET", b"/assets/a.txt", b'If-Match: "bogus"\r\n')
R["inm_assets_file"] = run(b"GET", b"/assets/a.txt", b'If-None-Match: *\r\n')
json.dump(R, open(out, "w"), indent=1)
for k, v in R.items(): print(k, v)
