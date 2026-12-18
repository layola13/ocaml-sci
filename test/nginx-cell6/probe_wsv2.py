#!/usr/bin/env python3
"""Websocket v2 differential client probe against wsv2.sa
server on 127.0.0.1:18094 (either arm). Prints CELL lines.

Sequence:
- plain GET: X-Up x-run = upgrade_v2-on-plain status+1
- ws handshake with RFC sample key: 101 + accept value
- masked text "hello" -> echo frame byte-check
- masked ping "p1" -> pong (runtime or read-visible)
- masked binary 300B -> echo (16-bit length path)
- masked close 1000 "bye" -> close echo
- plain GET: X-S1..X-S9/X-Ev/X-Op x-run statuses
"""
import socket, struct, sys

HOST = ('127.0.0.1', 18094)
MASK = b'\x37\xfa\x21\x3d'

def frame(opcode, payload, masked=True):
    b0 = 0x80 | opcode
    ln = len(payload)
    if ln < 126:
        hdr = bytes([b0, (0x80 if masked else 0) | ln])
    elif ln < 65536:
        hdr = bytes([b0, (0x80 if masked else 0) | 126]) + struct.pack('>H', ln)
    else:
        hdr = bytes([b0, (0x80 if masked else 0) | 127]) + struct.pack('>Q', ln)
    if masked:
        masked_payload = bytes(b ^ MASK[i % 4] for i, b in enumerate(payload))
        return hdr + MASK + masked_payload
    return hdr + payload

def read_frame(s, buf=b''):
    while len(buf) < 2:
        d = s.recv(65536)
        if not d:
            return (None, b'', buf)
        buf += d
    b0, b1 = buf[0], buf[1]
    opcode = b0 & 0x0f
    ln = b1 & 0x7f
    off = 2
    if ln == 126:
        while len(buf) < off + 2:
            buf += s.recv(65536)
        ln = struct.unpack('>H', buf[off:off+2])[0]; off += 2
    elif ln == 127:
        while len(buf) < off + 8:
            buf += s.recv(65536)
        ln = struct.unpack('>Q', buf[off:off+8])[0]; off += 8
    if b1 & 0x80:
        off += 4
    while len(buf) < off + ln:
        d = s.recv(65536)
        if not d:
            break
        buf += d
    payload = buf[off:off+ln]
    if b1 & 0x80:
        mk = buf[off-4:off]
        payload = bytes(b ^ mk[i % 4] for i, b in enumerate(payload))
    return (opcode, payload, buf[off+ln:])

def http_get(path):
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(f"GET {path} HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n".encode())
    buf = b''
    while b'\r\n\r\n' not in buf:
        d = s.recv(65536)
        if not d:
            break
        buf += d
    head, rest = buf.split(b'\r\n\r\n', 1) if b'\r\n\r\n' in buf else (buf, b'')
    hdrs = {}
    for l in head.split(b'\r\n')[1:]:
        if b':' in l:
            k, v = l.split(b':', 1)
            hdrs[k.strip().lower()] = v.strip()
    s.close()
    return head.split(b'\r\n')[0], hdrs

results = []
def cell(name, ok, detail=''):
    results.append((name, ok))
    print(f"CELL {name} {'PASS' if ok else 'FAIL'} {detail}", flush=True)

# plain upgrade attempt
try:
    st, hdrs = http_get('/plain')
    up = len(hdrs.get(b'x-up', b'')) - 1
    cell('plain_upgrade_status', st == b'HTTP/1.1 200 OK' and up >= 0,
         f"status={st} upgrade_v2={up}")
except Exception as e:
    cell('plain_upgrade_status', False, repr(e))

# ws session
try:
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(b"GET /ws HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\n"
              b"Connection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n"
              b"Sec-WebSocket-Version: 13\r\n\r\n")
    buf = b''
    while b'\r\n\r\n' not in buf:
        d = s.recv(65536)
        if not d:
            break
        buf += d
    head, left = buf.split(b'\r\n\r\n', 1)
    ok101 = head.split(b'\r\n')[0] == b'HTTP/1.1 101 Switching Protocols' and \
        b's3pPLMBiTxaQ9kYGzzhZRbK+xOo=' in head
    cell('handshake101', ok101, f"{head.split(bytes([13,10]))[0]}")

    seen = []
    def until(want, left):
        # read frames until opcode in want; log skipped frames
        for _ in range(6):
            op, pl, left = read_frame(s, left)
            seen.append((op, pl[:20]))
            if op in want or op is None:
                return op, pl, left
        return op, pl, left

    s.sendall(frame(1, b'hello'))
    op, pl, left = until({1}, left)
    cell('echo_text', op == 1 and pl == b'hello', f"op={op} pl={pl}")

    s.sendall(frame(9, b'p1'))
    payload = bytes(i % 251 for i in range(300))
    s.sendall(frame(2, payload))
    op, pl, left = until({2}, left)
    cell('echo_binary300', op == 2 and pl == payload,
         f"op={op} len={len(pl)} seen={seen}")
    pong_seen = any(o == 10 and p == b'p1' for o, p in seen)
    cell('ping_pong', pong_seen, f"seen={seen}")

    s.sendall(frame(8, struct.pack('>H', 1000) + b'bye'))
    op, pl, left = until({8}, left)
    code = struct.unpack('>H', pl[:2])[0] if len(pl) >= 2 else None
    cell('close_echo', op == 8, f"op={op} code={code} reason={pl[2:]} seen={seen}")
    s.close()
except Exception as e:
    cell('ws_session', False, repr(e))

# status report
try:
    st, hdrs = http_get('/report')
    def xr(name):
        return len(hdrs.get(name, b'')) - 1
    names = [b'x-s1', b'x-s2', b'x-s3', b'x-s4', b'x-s5', b'x-s6',
             b'x-s7', b'x-s8', b'x-s9', b'x-t1', b'x-t2', b'x-t3',
             b'x-t4', b'x-ev', b'x-o2', b'x-o3', b'x-o4', b'x-o5']
    vals = {n.decode(): xr(n) for n in names}
    print(f"STATUSES {vals}", flush=True)
    ok = vals['x-s1'] == 0 and vals['x-s3'] == 0 and vals['x-s4'] == 0
    cell('status_report', st == b'HTTP/1.1 200 OK' and ok, f"{vals}")
except Exception as e:
    cell('status_report', False, repr(e))

npass = sum(1 for _, ok in results if ok)
print(f"SUMMARY {npass}/{len(results)}", flush=True)
sys.exit(0 if npass == len(results) else 1)
