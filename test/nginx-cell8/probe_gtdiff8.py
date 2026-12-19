#!/usr/bin/env python3
"""GT differential probes against a running slanginx on
127.0.0.1:18090 (either arm). Prints one line per cell:
CELL <name> <PASS|FAIL> <detail>. Cells:
- keepalive3: 3 sequential requests, one connection
- pipeline2: 2 requests in ONE send, expect 2 responses
- longrun200: 200 separate-connection GETs, byte-exact
- keepalive30: 30 requests on one connection
- shapes: method/version/header shapes vs expected status
"""
import socket, sys

HOST = ('127.0.0.1', 18094)
import os
HELLO = open(os.path.expanduser('~/workspace/ocaml-nginx/cell8-run/www/hello.txt'), 'rb').read()

def read_resp(s):
    buf = b''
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

def get(path, close=False, version='HTTP/1.1', extra=b''):
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(f"GET {path} {version}\r\nHost: x\r\n".encode() + extra +
              (b'Connection: close\r\n' if close else b'') + b'\r\n')
    r, _ = read_resp(s)
    s.close()
    return r

results = []
def cell(name, ok, detail=''):
    results.append((name, ok))
    print(f"CELL {name} {'PASS' if ok else 'FAIL'} {detail}", flush=True)

# keepalive3
try:
    s = socket.create_connection(HOST, timeout=10)
    ok = True; bodies = []
    for i, p in enumerate(['/hello.txt', '/hello.txt', '/missing.txt']):
        s.sendall(f"GET {p} HTTP/1.1\r\nHost: x\r\n\r\n".encode())
        r, _ = read_resp(s); bodies.append(r)
    ok = bodies[0][0] == b'HTTP/1.1 200 OK' and bodies[1][0] == b'HTTP/1.1 200 OK' \
        and bodies[0][2] == bodies[1][2] and bodies[2][0] == b'HTTP/1.1 404 Not Found'
    cell('keepalive3', ok, f"{[b[0] for b in bodies]}")
    s.close()
except Exception as e:
    cell('keepalive3', False, repr(e))

# pipeline2: both requests in one send
try:
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\n\r\n"
              b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    r1, left = read_resp(s)
    # second response may already be in leftover; read more if needed
    if b'\r\n\r\n' in left:
        head, rest = left.split(b'\r\n\r\n', 1)
        cl = int([l for l in head.split(b'\r\n') if l.lower().startswith(b'content-length')][0].split(b':')[1])
        while len(rest) < cl:
            rest += s.recv(65536)
        r2 = (head.split(b'\r\n')[0], head, rest[:cl])
    else:
        r2, _ = read_resp(s)
    ok = r1[0] == b'HTTP/1.1 200 OK' and r2[0] == b'HTTP/1.1 200 OK' and r1[2] == r2[2]
    cell('pipeline2', ok, f"r1={r1[0]} r2={r2[0]}")
    s.close()
except Exception as e:
    cell('pipeline2', False, repr(e))

# longrun200
try:
    ok = True; bad = 0
    base = get('/hello.txt', close=True)
    for i in range(200):
        r = get('/hello.txt', close=True)
        if r[0] != b'HTTP/1.1 200 OK' or r[2] != base[2]:
            ok = False; bad += 1
    cell('longrun200', ok, f"bad={bad}")
except Exception as e:
    cell('longrun200', False, repr(e))

# keepalive30
try:
    s = socket.create_connection(HOST, timeout=15)
    ok = True; n = 0
    for i in range(30):
        s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\n\r\n")
        r, _ = read_resp(s)
        if r[0] == b'HTTP/1.1 200 OK':
            n += 1
        else:
            ok = False
    cell('keepalive30', ok and n == 30, f"ok={n}/30")
    s.close()
except Exception as e:
    cell('keepalive30', False, repr(e))

# shapes
try:
    cases = [
        ('http10', get('/hello.txt', close=True, version='HTTP/1.0')),
        ('missing', get('/missing.txt', close=True)),
        ('traversal', get('/../slanginx.toml', close=True)),
        ('big', get('/big.txt', close=True)),
    ]
    ok = cases[0][1][0].endswith(b'200 OK') and cases[1][1][0] == b'HTTP/1.1 404 Not Found' \
        and cases[2][1][0] != b'HTTP/1.1 200 OK' and cases[3][1][0] == b'HTTP/1.1 200 OK'
    cell('shapes', ok, f"{[(n, r[0]) for n, r in cases]}")
except Exception as e:
    cell('shapes', False, repr(e))

# pipeline3: three requests in one send
try:
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\n\r\n"
              b"GET /missing.txt HTTP/1.1\r\nHost: x\r\n\r\n"
              b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    rs = []
    left = b''
    for i in range(3):
        if b'\r\n\r\n' in left:
            head, rest = left.split(b'\r\n\r\n', 1)
            cl = int([l for l in head.split(b'\r\n') if l.lower().startswith(b'content-length')][0].split(b':')[1])
            while len(rest) < cl:
                rest += s.recv(65536)
            rs.append((head.split(b'\r\n')[0], head, rest[:cl])); left = rest[cl:]
        else:
            r, left = read_resp(s); rs.append(r)
    ok = [r[0] for r in rs] == [b'HTTP/1.1 200 OK', b'HTTP/1.1 404 Not Found', b'HTTP/1.1 200 OK']
    cell('pipeline3', ok, f"{[r[0] for r in rs]}")
    s.close()
except Exception as e:
    cell('pipeline3', False, repr(e))

# pipeline_post: POST with CL body + pipelined GET in one send
try:
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(b"POST /hello.txt HTTP/1.1\r\nHost: x\r\nContent-Length: 4\r\n\r\nWiki"
              b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    r1, left = read_resp(s)
    if b'\r\n\r\n' in left:
        head, rest = left.split(b'\r\n\r\n', 1)
        cl = int([l for l in head.split(b'\r\n') if l.lower().startswith(b'content-length')][0].split(b':')[1])
        while len(rest) < cl:
            rest += s.recv(65536)
        r2 = (head.split(b'\r\n')[0], head, rest[:cl])
    else:
        r2, _ = read_resp(s)
    cell('pipeline_post', r2[0] == b'HTTP/1.1 200 OK', f"r1={r1[0]} r2={r2[0]}")
    s.close()
except Exception as e:
    cell('pipeline_post', False, repr(e))

# pipeline_chunked: chunked POST with trailer + pipelined GET
# (405 reason phrase per muse 65027 ruling, segment T)
try:
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(b"POST /hello.txt HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\n"
              b"4\r\nWiki\r\n0\r\nX-T: v\r\n\r\n"
              b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    r1, left = read_resp(s)
    if b'\r\n\r\n' in left:
        head, rest = left.split(b'\r\n\r\n', 1)
        cl = int([l for l in head.split(b'\r\n') if l.lower().startswith(b'content-length')][0].split(b':')[1])
        while len(rest) < cl:
            rest += s.recv(65536)
        r2 = (head.split(b'\r\n')[0], head, rest[:cl])
    else:
        r2, _ = read_resp(s)
    # real-nginx parity (segment X): the chunked body is
    # fully decoded/discarded before the handler, so the
    # connection stays alive and the pipelined GET answers
    cell('pipeline_chunked', r1[0] == b'HTTP/1.1 405 Not Allowed' and b'connection: keep-alive' in r1[1].lower() and r2[0] == b'HTTP/1.1 200 OK', f"r1={r1[0]} r2={r2[0]}")
    s.close()
except Exception as e:
    cell('pipeline_chunked', False, repr(e))

# pipeline_split: second request head split across two sends
try:
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\n\r\nGET /hel")
    r1, _ = read_resp(s)
    s.sendall(b"lo.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    r2, _ = read_resp(s)
    cell('pipeline_split', r1[0] == b'HTTP/1.1 200 OK' and r2[0] == b'HTTP/1.1 200 OK', f"r1={r1[0]} r2={r2[0]}")
    s.close()
except Exception as e:
    cell('pipeline_split', False, repr(e))

fails = [n for n, ok in results if not ok]
print("GTDIFF", "ALLPASS" if not fails else f"FAIL {fails}")
sys.exit(0 if not fails else 1)
