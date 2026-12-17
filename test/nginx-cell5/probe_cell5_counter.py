#!/usr/bin/env python3
"""Cell5 counterexample probes vs slanginx on 127.0.0.1:18090.

- pipeline8x3: 8 connections each pipeline 3 GETs in one send;
  every connection must deliver 3 byte-identical 200s. Stresses
  per-connection carry under concurrency (single carry slot
  closes or starves the overflow connections).
- churn16x4: 16 connections x 4 interleaved keep-alive rounds.
- overflow70: 70 connections complete one keep-alive GET each
  sequentially, then all send a second GET; reports how many
  second responses are 200 (pool depth pricing: GT pools 64,
  single-slot parks ~1 + in-accept workers). PASS floor is 32;
  the exact count is the differential reading.
"""
import socket, sys

HOST = ('127.0.0.1', 18090)

def read_resp(s, left=b''):
    buf = left
    while b'\r\n\r\n' not in buf:
        d = s.recv(65536)
        if not d:
            return (b'EOF', buf, b''), b''
        buf += d
    head, rest = buf.split(b'\r\n\r\n', 1)
    cl = 0
    for l in head.split(b'\r\n'):
        if l.lower().startswith(b'content-length'):
            cl = int(l.split(b':')[1])
    while len(rest) < cl:
        d = s.recv(65536)
        if not d:
            break
        rest += d
    return (head.split(b'\r\n')[0], head, rest[:cl]), rest[cl:]

results = []
def cell(name, ok, detail=''):
    results.append((name, ok))
    print(f"CELL {name} {'PASS' if ok else 'FAIL'} {detail}", flush=True)

GET = b"GET /hello.txt HTTP/1.1\r\nHost: x\r\n\r\n"
GET_CLOSE = b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"

try:
    socks = [socket.create_connection(HOST, timeout=15) for _ in range(8)]
    for s in socks:
        s.sendall(GET + GET + GET_CLOSE)
    bad = 0
    base = None
    for s in socks:
        left = b''
        for _ in range(3):
            r, left = read_resp(s, left)
            if base is None:
                base = r[2]
            if r[0] != b'HTTP/1.1 200 OK' or r[2] != base:
                bad += 1
    cell('pipeline8x3', bad == 0, f"bad={bad}/24")
    for s in socks:
        s.close()
except Exception as e:
    cell('pipeline8x3', False, repr(e))

try:
    socks = [socket.create_connection(HOST, timeout=15) for _ in range(16)]
    base = None
    bad = 0
    for rnd in range(4):
        req = GET_CLOSE if rnd == 3 else GET
        for s in socks:
            s.sendall(req)
        for s in socks:
            r, _ = read_resp(s)
            if base is None:
                base = r[2]
            if r[0] != b'HTTP/1.1 200 OK' or r[2] != base:
                bad += 1
    cell('churn16x4', bad == 0, f"bad={bad}/64")
    for s in socks:
        s.close()
except Exception as e:
    cell('churn16x4', False, repr(e))

try:
    socks = []
    first_ok = 0
    for _ in range(70):
        s = socket.create_connection(HOST, timeout=15)
        s.sendall(GET)
        r, _ = read_resp(s)
        if r[0] == b'HTTP/1.1 200 OK':
            first_ok += 1
        socks.append(s)
    second_ok = 0
    for s in socks:
        try:
            s.sendall(GET_CLOSE)
            r, _ = read_resp(s)
            if r[0] == b'HTTP/1.1 200 OK':
                second_ok += 1
        except OSError:
            pass
    cell('overflow70', first_ok == 70 and second_ok >= 32,
         f"first_ok={first_ok}/70 second_ok={second_ok}/70")
    for s in socks:
        s.close()
except Exception as e:
    cell('overflow70', False, repr(e))

npass = sum(1 for _, ok in results if ok)
print(f"SUMMARY {npass}/{len(results)}", flush=True)
sys.exit(0 if npass == len(results) else 1)
