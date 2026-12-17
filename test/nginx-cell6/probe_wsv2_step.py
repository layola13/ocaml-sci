#!/usr/bin/env python3
"""Stepwise variant of probe_wsv2.py: pauses between steps and
reports server liveness after each, to locate a crash point
on either arm. Same wsv2.sa sequence on 127.0.0.1:18094."""
import socket, struct, sys, time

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

def alive(s):
    # peek with zero-length send is unreliable; use MSG_PEEK nonblocking
    s.setblocking(False)
    try:
        d = s.recv(1, socket.MSG_PEEK)
        if d == b'':
            return 'closed-by-peer'
        return 'data-pending'
    except BlockingIOError:
        return 'open-no-data'
    except Exception as e:
        return f'err:{e!r}'
    finally:
        s.setblocking(True)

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

def step(name, fn):
    try:
        r = fn()
        print(f"STEP {name} OK {r}", flush=True)
        return r
    except Exception as e:
        print(f"STEP {name} FAIL {e!r}", flush=True)
        return None

st, hdrs = step('plain', lambda: http_get('/plain'))
if st:
    print(f"  upgrade_v2={len(hdrs.get(b'x-up', b''))-1}", flush=True)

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
print(f"STEP handshake {head.split(bytes([13,10]))[0]} accept_ok={b's3pPLMBiTxaQ9kYGzzhZRbK+xOo=' in head}", flush=True)

step('send_text', lambda: s.sendall(frame(1, b'hello')))
op, pl, left, stt = read_frame(s, left)
print(f"STEP echo_text op={op} pl={pl} st={stt}", flush=True)
time.sleep(2)
print(f"STEP after_opcode3_window alive={alive(s)}", flush=True)
op, pl, left, stt = read_frame(s, left, timeout=2)
print(f"STEP opcode3_frame op={op} pl={pl} st={stt}", flush=True)

step('send_ping', lambda: s.sendall(frame(9, b'p1')))
time.sleep(1)
print(f"STEP after_ping alive={alive(s)}", flush=True)
op, pl, left, stt = read_frame(s, left, timeout=2)
print(f"STEP ping_reply op={op} pl={pl} st={stt}", flush=True)

payload = bytes(i % 251 for i in range(300))
step('send_binary300', lambda: s.sendall(frame(2, payload)))
op, pl, left, stt = read_frame(s, left, timeout=3)
print(f"STEP echo_binary op={op} len={len(pl)} match={pl==payload} st={stt}", flush=True)
op, pl, left, stt = read_frame(s, left, timeout=2)
print(f"STEP extra_frame op={op} pl={pl[:20]} st={stt}", flush=True)

step('send_close', lambda: s.sendall(frame(8, struct.pack('>H', 1000) + b'bye')))
time.sleep(1)
op, pl, left, stt = read_frame(s, left, timeout=2)
code = struct.unpack('>H', pl[:2])[0] if isinstance(pl, bytes) and len(pl) >= 2 else None
print(f"STEP close_reply op={op} code={code} reason={pl[2:] if isinstance(pl,bytes) else pl} st={stt}", flush=True)
s.close()

def report():
    st, hdrs = http_get('/report')
    names = [b'x-s1', b'x-s2', b'x-s3', b'x-s4', b'x-s5', b'x-s6',
             b'x-s7', b'x-s8', b'x-s9', b'x-t1', b'x-t2', b'x-t3',
             b'x-t4', b'x-ev', b'x-o2', b'x-o3', b'x-o4', b'x-o5']
    vals = {n.decode(): len(hdrs.get(n, b'')) - 1 for n in names}
    print(f"STATUSES {vals}", flush=True)
    return st
step('report', report)
print("STEP_DONE", flush=True)
