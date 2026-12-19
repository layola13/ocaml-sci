#!/usr/bin/env python3
# Segment AC round 2: alias edge counterexamples.
import socket, sys, json, hashlib
port = int(sys.argv[1]); out = sys.argv[2]
def run_raw(req):
    s = socket.create_connection(("127.0.0.1", port), timeout=8)
    s.sendall(req)
    buf = b""; s.settimeout(8)
    try:
        while True:
            d = s.recv(262144)
            if not d: break
            buf += d
    except OSError: pass
    s.close()
    return buf
def parse(buf):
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
def run(method, path, extra=b"", body=b""):
    req = method + b" " + path + b" HTTP/1.1\r\nHost: x\r\nConnection: close\r\n" + extra
    if body: req += b"Content-Length: " + str(len(body)).encode() + b"\r\n"
    req += b"\r\n" + body
    return parse(run_raw(req))
R = {}
R["get_assets_dotseg"] = run(b"GET", b"/assets/.")
R["get_assets_dotseg2"] = run(b"GET", b"/assets/./a.txt")
R["get_assets_enc_dotdot"] = run(b"GET", b"/assets/%2e%2e/hello.txt")
R["get_assets_enc_slash"] = run(b"GET", b"/assets%2fa.txt")
R["get_assets_upper"] = run(b"GET", b"/ASSETS")
R["get_assets_upper_file"] = run(b"GET", b"/ASSETS/a.txt")
R["get_assets_file_slash"] = run(b"GET", b"/assets/a.txt/")
R["get_assets_sub_missing"] = run(b"GET", b"/assets/sub")
R["get_assets_sub_missing_slash"] = run(b"GET", b"/assets/sub/")
R["get_assets_absform"] = run(b"GET", b"http://x/assets")
R["get_assets_star"] = run(b"GET", b"/assets/*")
R["get_assets_trail_dot"] = run(b"GET", b"/assets.")
R["head_assets_nope"] = run(b"HEAD", b"/assets/nope")
R["range_assets_nope"] = run(b"GET", b"/assets/nope", b"Range: bytes=0-3\r\n")
R["ifmatch_assets_nope"] = run(b"GET", b"/assets/nope", b'If-Match: *\r\n')
R["inm_assets_nope"] = run(b"GET", b"/assets/nope", b'If-None-Match: *\r\n')
R["ifrange_assets_file"] = run(b"GET", b"/assets/a.txt", b'Range: bytes=0-3\r\nIf-Range: "bogus"\r\n')
buf = run_raw(b"GET /assets HTTP/1.1\r\nHost: x\r\n\r\nGET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
codes = [l for l in buf.decode("latin1").split("\r\n") if l.startswith("HTTP/")]
R["pipelined_assets_hello"] = {"status": "|".join(codes), "cl": None, "ct": None, "loc_path": None,
                               "body_len": len(buf), "md5": hashlib.md5(buf).hexdigest()}
json.dump(R, open(out, "w"), indent=1)
for k, v in R.items(): print(k, v)
