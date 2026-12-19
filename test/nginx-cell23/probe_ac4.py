#!/usr/bin/env python3
# Segment AC round 4: traversal-escape family.
import socket, sys, json, hashlib
port = int(sys.argv[1]); out = sys.argv[2]
def run(path):
    s = socket.create_connection(("127.0.0.1", port), timeout=8)
    s.sendall(b"GET " + path + b" HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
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
    return {"status": lines[0] if lines else "", "cl": hd.get("content-length"),
            "body_len": len(b), "md5": hashlib.md5(b).hexdigest()}
R = {}
R["esc_root_file"] = run(b"/../hello.txt")
R["esc_assets2"] = run(b"/assets/../../hello.txt")
R["esc_enc"] = run(b"/%2e%2e/hello.txt")
R["esc_sub2"] = run(b"/sub/../../hello.txt")
R["esc_assets_dotdot2"] = run(b"/assets/../..")
R["esc_mixed"] = run(b"/sub/%2e%2e/%2e%2e/hello.txt")
R["esc_deep_ok"] = run(b"/sub/../hello.txt")
R["esc_assets_ok"] = run(b"/assets/../hello.txt")
json.dump(R, open(out, "w"), indent=1)
for k, v in R.items(): print(k, v)
