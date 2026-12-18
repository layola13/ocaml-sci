#!/usr/bin/env python3
"""Pipelined variant probe for wsv2b.sa (either arm, port 18094).

GT read_v2 is non-blocking (would_block when no complete frame),
so the client pipelines text+ping+binary300+close in one send
right after the handshake, then collects every frame until EOF
or a 3s quiet timeout, then reads the status report.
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

def read_frame(s, buf=b'', timeout=3):
    s.settimeout(timeout)
    try:
        while len(buf) < 2:
            d = s.recv(65536)
            if not d:
                return (None, b'', buf, 'eof')
            buf += d
    except socket.timeout:
        return ('timeout', b'', buf, 'timeout')
    except Exception as e:
        return ('err', b'', buf, repr(e))
    b0, b1 = buf[0], buf[1]
    opcode = b0 & 0x0f
    ln = b1 & 0x7f
    off = 2
    try:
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
    except Exception as e:
        return ('err', b'', buf, repr(e))
    payload = buf[off:off+ln]
    if b1 & 0x80:
        mk = buf[off-4:off]
        payload = bytes(b ^ mk[i % 4] for i, b in enumerate(payload))
    return (opcode, payload, buf[off+ln:], 'ok')

def http_get(path):
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(f"GET {path} HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n".encode())
    buf = b''
    while b'\r\n\r\n' not in buf:
        d = s.recv(65536)
        if not d:
            break
        buf += d
    head = buf.split(b'\r\n\r\n', 1)[0]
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

try:
    st, hdrs = http_get('/plain')
    up = len(hdrs.get(b'x-up', b'')) - 1
    cell('plain_upgrade_status', st == b'HTTP/1.1 200 OK' and up >= 0,
         f"status={st} upgrade_v2={up}")
except Exception as e:
    cell('plain_upgrade_status', False, repr(e))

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

    payload = bytes(i % 251 for i in range(300))
    s.sendall(frame(1, b'hello') + frame(9, b'p1') + frame(2, payload) +
              frame(8, struct.pack('>H', 1000) + b'bye'))
    seen = []
    end = 'timeout'
    for _ in range(10):
        op, pl, left, stt = read_frame(s, left, timeout=3)
        if stt != 'ok':
            end = stt
            break
        seen.append((op, pl))
    desc = [(o, (len(p), p[:12])) for o, p in seen]
    print(f"FRAMES {desc} end={end}", flush=True)
    cell('echo_text', any(o == 1 and p == b'hello' for o, p in seen), f"{desc}")
    cell('opcode3_frame', any(o == 3 for o, p in seen), f"{desc}")
    cell('ping_pong', any(o == 10 and p == b'p1' for o, p in seen), f"{desc}")
    cell('echo_binary300', any(o == 2 and p == payload for o, p in seen), f"{desc}")
    closes = [(struct.unpack('>H', p[:2])[0] if len(p) >= 2 else None, p[2:])
              for o, p in seen if o == 8]
    cell('close_echo', len(closes) > 0, f"closes={closes}")
    s.close()
except Exception as e:
    cell('ws_session', False, repr(e))

try:
    st, hdrs = http_get('/report')
    names = [b'x-s1', b'x-s2', b'x-s3', b'x-s4', b'x-s5', b'x-s6',
             b'x-s7', b'x-s8', b'x-s9', b'x-t1', b'x-t2', b'x-t3',
             b'x-t4', b'x-ev', b'x-o2', b'x-o3', b'x-o4', b'x-o5']
    vals = {n.decode(): len(hdrs.get(n, b'')) - 1 for n in names}
    print(f"STATUSES {vals}", flush=True)
    cell('status_report', st == b'HTTP/1.1 200 OK', f"{vals}")
except Exception as e:
    cell('status_report', False, repr(e))

npass = sum(1 for _, ok in results if ok)
print(f"SUMMARY {npass}/{len(results)}", flush=True)
sys.exit(0 if npass == len(results) else 1)
