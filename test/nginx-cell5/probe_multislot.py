#!/usr/bin/env python3
"""Multi-slot recycled-pool differential probes against a running
slanginx on 127.0.0.1:18090 (either arm). Prices the cell4
residual: our recycled pool and pipelined-carry slot are single
per server (sa_hs_recycled / sa_hs_carry_* in emit_asm), GT
pools 64 (h01/h02). Cells:

- concurrent_recycle4: 4 connections each complete a keep-alive
  GET, then all 4 send a second GET; every connection must
  answer 200. Single-slot recycle closes the overflow
  connections after the first response, so their second read
  hits EOF.
- concurrent_pipeline2: 2 connections each pipeline 2 GETs in
  one send; both must deliver both responses. Single carry
  slot closes the second pipelined connection instead of
  carrying its leftover bytes.
- recycle_churn8x5: 8 connections x 5 interleaved rounds of
  keep-alive GETs, byte-identical bodies, no EOF before the
  final Connection: close round.
- carry_after_churn: after churn, a fresh pipelined pair must
  still carry (carry slot released, not wedged).

Prints one line per cell: CELL <name> <PASS|FAIL> <detail>.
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

# concurrent_recycle4
try:
    socks = [socket.create_connection(HOST, timeout=10) for _ in range(4)]
    first = []
    for s in socks:
        s.sendall(GET)
    for s in socks:
        r, _ = read_resp(s)
        first.append(r)
    second = []
    for s in socks:
        try:
            s.sendall(GET_CLOSE)
        except OSError:
            pass
    for s in socks:
        try:
            r, _ = read_resp(s)
        except OSError as e:
            r = (b'ERR', b'', b'')
        second.append(r)
    ok = all(r[0] == b'HTTP/1.1 200 OK' for r in first) and \
        all(r[0] == b'HTTP/1.1 200 OK' and r[2] == first[0][2] for r in second)
    cell('concurrent_recycle4', ok,
         f"first={[r[0] for r in first]} second={[r[0] for r in second]}")
    for s in socks:
        s.close()
except Exception as e:
    cell('concurrent_recycle4', False, repr(e))

# concurrent_pipeline2
try:
    socks = [socket.create_connection(HOST, timeout=10) for _ in range(2)]
    for s in socks:
        s.sendall(GET + GET_CLOSE)
    per = []
    for s in socks:
        r1, left = read_resp(s)
        r2, _ = read_resp(s, left)
        per.append((r1[0], r2[0]))
    ok = all(p == (b'HTTP/1.1 200 OK', b'HTTP/1.1 200 OK') for p in per)
    cell('concurrent_pipeline2', ok, f"{per}")
    for s in socks:
        s.close()
except Exception as e:
    cell('concurrent_pipeline2', False, repr(e))

# recycle_churn8x5
try:
    socks = [socket.create_connection(HOST, timeout=15) for _ in range(8)]
    base = None
    bad = 0
    for rnd in range(5):
        req = GET_CLOSE if rnd == 4 else GET
        for s in socks:
            s.sendall(req)
        for s in socks:
            r, _ = read_resp(s)
            if base is None:
                base = r[2]
            if r[0] != b'HTTP/1.1 200 OK' or r[2] != base:
                bad += 1
    cell('recycle_churn8x5', bad == 0, f"bad={bad}/40")
    for s in socks:
        s.close()
except Exception as e:
    cell('recycle_churn8x5', False, repr(e))

# carry_after_churn
try:
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(GET + GET_CLOSE)
    r1, left = read_resp(s)
    r2, _ = read_resp(s, left)
    ok = r1[0] == b'HTTP/1.1 200 OK' and r2[0] == b'HTTP/1.1 200 OK'
    cell('carry_after_churn', ok, f"r1={r1[0]} r2={r2[0]}")
    s.close()
except Exception as e:
    cell('carry_after_churn', False, repr(e))

npass = sum(1 for _, ok in results if ok)
print(f"SUMMARY {npass}/{len(results)}", flush=True)
sys.exit(0 if npass == len(results) else 1)
