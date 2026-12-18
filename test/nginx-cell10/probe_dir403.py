#!/usr/bin/env python3
"""Segment O probe: no-index directory slash-form behavior.

nginx parity target: a directory requested in slash form that
has no index file answers 403; missing paths stay 404;
index-ful directories stay 200; POST stays 405; the segment-N
no-slash 301 stays. Runs a fixed battery against one slanginx
arm. Usage: probe_dir403.py <port> <label>
"""
import json
import socket
import sys

PORT = int(sys.argv[1])
LABEL = sys.argv[2]

CASES = [
    ("get_root", "GET", "/"),
    ("get_file", "GET", "/hello.txt"),
    ("get_noidx_slash", "GET", "/noidx/"),
    ("head_noidx_slash", "HEAD", "/noidx/"),
    ("get_noidx_inner_slash", "GET", "/noidx/inner/"),
    ("get_empty_slash", "GET", "/empty/"),
    ("head_empty_slash", "HEAD", "/empty/"),
    ("get_noidx_file", "GET", "/noidx/f.txt"),
    ("get_sub_slash", "GET", "/sub/"),
    ("get_deep_slash", "GET", "/sub/deep/"),
    ("get_assets_slash", "GET", "/assets/"),
    ("get_missing_slash", "GET", "/nodir/"),
    ("get_missing", "GET", "/nonexistent"),
    ("get_noidx_missing_slash", "GET", "/noidx/nodir/"),
    ("post_noidx_slash", "POST", "/noidx/"),
    ("get_noidx_noslash", "GET", "/noidx"),
    ("get_noidx_slash_query", "GET", "/noidx/?x=1"),
    ("get_traversal_slash", "GET", "/noidx/../"),
    ("get_file_slash", "GET", "/hello.txt/"),
    ("get_noidx_file_slash", "GET", "/noidx/f.txt/"),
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
    with open(f"probe_dir403_{LABEL}.json", "w") as f:
        json.dump(out, f, indent=1)
    print("WROTE", f"probe_dir403_{LABEL}.json")


if __name__ == "__main__":
    main()
