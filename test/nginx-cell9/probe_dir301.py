#!/usr/bin/env python3
"""Segment N probe: directory trailing-slash behavior differential.

Runs a fixed request battery against one slanginx arm and prints
one JSON record per case: status, location, content-length,
body length + body prefix. Usage: probe_dir301.py <port> <label>
"""
import json
import socket
import sys

PORT = int(sys.argv[1])
LABEL = sys.argv[2]

CASES = [
    ("get_root", "GET", "/"),
    ("get_file", "GET", "/hello.txt"),
    ("get_sub_noslash", "GET", "/sub"),
    ("get_sub_slash", "GET", "/sub/"),
    ("head_sub_noslash", "HEAD", "/sub"),
    ("get_sub_query", "GET", "/sub?x=1&y=2"),
    ("get_deep_noslash", "GET", "/sub/deep"),
    ("get_empty_noslash", "GET", "/empty"),
    ("get_empty_slash", "GET", "/empty/"),
    ("get_assets_noslash", "GET", "/assets"),
    ("get_assets_slash", "GET", "/assets/"),
    ("get_assets_file", "GET", "/assets/a.txt"),
    ("get_missing", "GET", "/nonexistent"),
    ("get_missing_dirlike", "GET", "/nodir/"),
    ("post_sub_noslash", "POST", "/sub"),
]


def one(method, path):
    s = socket.create_connection(("127.0.0.1", PORT), timeout=5)
    req = (
        f"{method} {path} HTTP/1.1\r\nhost: 127.0.0.1\r\n"
        "connection: close\r\ncontent-length: 0\r\n\r\n"
    )
    s.sendall(req.encode())
    s.settimeout(5)
    data = b""
    try:
        while True:
            chunk = s.recv(65536)
            if not chunk:
                break
            data += chunk
            if len(data) > 200000:
                break
    except socket.timeout:
        pass
    s.close()
    head, _, body = data.partition(b"\r\n\r\n")
    lines = head.decode("latin1").split("\r\n")
    status = lines[0] if lines else ""
    headers = {}
    for ln in lines[1:]:
        if ":" in ln:
            k, v = ln.split(":", 1)
            headers[k.strip().lower()] = v.strip()
    return {
        "status": status,
        "location": headers.get("location"),
        "content-length": headers.get("content-length"),
        "content-type": headers.get("content-type"),
        "body_len": len(body),
        "body_prefix": body[:40].decode("latin1"),
        "raw_head_len": len(head),
    }


def main():
    out = {"arm": LABEL, "port": PORT, "cases": {}}
    for name, method, path in CASES:
        try:
            out["cases"][name] = one(method, path)
        except Exception as e:  # noqa: BLE001
            out["cases"][name] = {"error": repr(e)}
        print(name, json.dumps(out["cases"][name]), flush=True)
    with open(f"probe_dir301_{LABEL}.json", "w") as f:
        json.dump(out, f, indent=1)
    print("WROTE", f"probe_dir301_{LABEL}.json")


if __name__ == "__main__":
    main()
