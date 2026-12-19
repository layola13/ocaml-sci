#!/usr/bin/env python3
# Segment AC round 3: trailing dot-segment scope.
import socket, sys, json, hashlib
port = int(sys.argv[1]); out = sys.argv[2]
def run(method, path):
    s = socket.create_connection(("127.0.0.1", port), timeout=8)
    s.sendall(method + b" " + path + b" HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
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
    loc = hd.get("location"); loc_path = None
    if loc:
        rest = loc.split("://", 1)[-1]
        loc_path = "/" + rest.split("/", 1)[-1] if "/" in rest else rest
    return {"status": lines[0] if lines else "", "cl": hd.get("content-length"),
            "ct": hd.get("content-type"), "loc_path": loc_path,
            "body_len": len(b), "md5": hashlib.md5(b).hexdigest()}
R = {}
R["sub_dot"] = run(b"GET", b"/sub/.")
R["noidx_dot"] = run(b"GET", b"/noidx/.")
R["assets_dotdot"] = run(b"GET", b"/assets/..")
R["assets_dotdot_slash"] = run(b"GET", b"/assets/../")
R["root_dot"] = run(b"GET", b"/.")
R["root_dotdot"] = run(b"GET", b"/..")
R["file_dot"] = run(b"GET", b"/hello.txt/.")
R["sub_dotdot"] = run(b"GET", b"/sub/..")
R["assets_enc_dot"] = run(b"GET", b"/assets/%2e")
R["assets_enc_dotdot_seg"] = run(b"GET", b"/assets/%2e%2e")
R["assets_dot_query"] = run(b"GET", b"/assets/.?x=1")
R["post_assets_dot"] = run(b"POST", b"/assets/.")
R["head_assets_dot"] = run(b"HEAD", b"/assets/.")
R["assets_dot2"] = run(b"GET", b"/assets/./.")
R["empty_seg_dot"] = run(b"GET", b"//.")
json.dump(R, open(out, "w"), indent=1)
for k, v in R.items(): print(k, v)
