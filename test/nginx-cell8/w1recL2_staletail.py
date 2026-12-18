#!/usr/bin/env python3
# L2 stale-tail counterexample probe: long fields then short fields
# on the SAME keepalive connection (same slot Outcome reused).
# If any reader were not len-bounded, the short request's access
# log line would carry tail bytes from the long request.
import socket, subprocess, time, os, sys

SLANG = "/home/hatch/workspace/ocaml-nginx/slanginx"
L2 = "/home/hatch/workspace/ocaml-nginx/cell8-run/slanginx-ours-w1L2"
PORT = 18090

def req(s, method, path, ua):
    s.sendall(f"{method} {path} HTTP/1.1\r\nHost: x\r\nUser-Agent: {ua}\r\n\r\n".encode())
    buf = b""
    while b"\r\n\r\n" not in buf:
        d = s.recv(65536)
        if not d: break
        buf += d
    head, _, rest = buf.partition(b"\r\n\r\n")
    clen = 0
    for line in head.split(b"\r\n"):
        if line.lower().startswith(b"content-length:"):
            clen = int(line.split(b":")[1])
    while len(rest) < clen:
        d = s.recv(65536)
        if not d: break
        rest += d
    return head.split(b"\r\n")[0].decode()

log = os.path.join(SLANG, "logs/access.log")
before = open(log).read().count("\n") if os.path.exists(log) else 0
p = subprocess.Popen([L2], cwd=SLANG, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    for _ in range(50):
        try:
            s = socket.create_connection(("127.0.0.1", PORT), timeout=5); break
        except OSError:
            time.sleep(0.2)
    long_path = "/" + "a" * 300 + ".txt"
    long_ua = "LONGUA-" + "z" * 200
    r1 = req(s, "DELETE", long_path, long_ua)
    r2 = req(s, "GET", "/hello.txt", "X")
    r3 = req(s, "GET", "/missing.txt", "Y")
    s.close()
    time.sleep(0.5)
finally:
    p.terminate()
    try: p.wait(timeout=5)
    except Exception: p.kill()

lines = open(log).read().splitlines()[before:]
print("responses:", r1, "|", r2, "|", r3)
for ln in lines: print("LOG:", ln)
ok = True
short_lines = [ln for ln in lines if "/hello.txt" in ln]
if not short_lines: ok = False; print("FAIL no hello line")
for ln in short_lines:
    if "aaa" in ln or "LONGUA" in ln or "zzz" in ln or "DELETE" in ln:
        ok = False; print("FAIL stale tail in:", ln)
    if '"X"' not in ln:
        ok = False; print("FAIL short UA not exact in:", ln)
miss = [ln for ln in lines if "/missing.txt" in ln]
if not miss or any("aaa" in ln or "LONGUA" in ln for ln in miss):
    ok = False; print("FAIL missing line stale/absent")
print("STALETAIL", "PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
