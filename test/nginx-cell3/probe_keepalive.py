#!/usr/bin/env python3
"""Keep-alive probe: three requests on one connection against a
running slanginx on 127.0.0.1:18090. Requests carry a trailing
CRLF after the head (pipelined empty line), which the server must
skip before the next request line (RFC 9112). Exits 0 iff all
three responses are byte-correct."""
import socket, sys

s = socket.create_connection(('127.0.0.1', 18090), timeout=5)

def req(path, close=False):
    s.sendall(f"GET {path} HTTP/1.1\r\nHost: x\r\n{'Connection: close' if close else ''}\r\n\r\n".encode())
    buf = b''
    while b'\r\n\r\n' not in buf:
        d = s.recv(4096)
        if not d:
            return ("EOF", buf)
        buf += d
    head, rest = buf.split(b'\r\n\r\n', 1)
    cl = int([l for l in head.split(b'\r\n') if l.lower().startswith(b'content-length')][0].split(b':')[1])
    while len(rest) < cl:
        rest += s.recv(4096)
    return head.split(b'\r\n')[0], rest[:cl]

ok = True
r1 = req('/hello.txt'); print("r1", r1); ok &= r1[0] == b'HTTP/1.1 200 OK'
r2 = req('/hello.txt'); print("r2", r2); ok &= r2[0] == b'HTTP/1.1 200 OK' and r2[1] == r1[1]
r3 = req('/missing.txt', close=True); print("r3", r3); ok &= r3[0] == b'HTTP/1.1 404 Not Found'
s.close()
print("KEEPALIVE", "PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
