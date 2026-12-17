#!/usr/bin/env python3
"""Counterexample client probe for wsv2c..wsv2o servers (either arm).
Usage: probe_wsv2c.py <scenario>   scenario in c d e f g h i j k l m n o
Prints FRAMES / STATUSES lines; exit 0 always (diffing is external).
"""
import socket, struct, sys, time

HOST = ('127.0.0.1', 18094)
MASK = b'\x37\xfa\x21\x3d'
SC = sys.argv[1]

def frame(opcode, payload, masked=True, fin=True, rsv=0, force_len=None):
    b0 = (0x80 if fin else 0) | (rsv << 4) | opcode
    ln = len(payload)
    form = force_len or (0 if ln < 126 else (126 if ln < 65536 else 127))
    if form == 0:
        hdr = bytes([b0, (0x80 if masked else 0) | ln])
    elif form == 126:
        hdr = bytes([b0, (0x80 if masked else 0) | 126]) + struct.pack('>H', ln)
    else:
        hdr = bytes([b0, (0x80 if masked else 0) | 127]) + struct.pack('>Q', ln)
    if masked:
        mp = bytes(b ^ MASK[i % 4] for i, b in enumerate(payload))
        return hdr + MASK + mp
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

def handshake(s, key=b'dGhlIHNhbXBsZSBub25jZQ==', version=b'13',
              conn=b'Upgrade', upgrade=b'websocket', send_key=True):
    req = b"GET /ws HTTP/1.1\r\nHost: x\r\n"
    req += b"Upgrade: " + upgrade + b"\r\n"
    req += b"Connection: " + conn + b"\r\n"
    if send_key:
        req += b"Sec-WebSocket-Key: " + key + b"\r\n"
    req += b"Sec-WebSocket-Version: " + version + b"\r\n\r\n"
    s.sendall(req)
    buf = b''
    s.settimeout(5)
    while b'\r\n\r\n' not in buf:
        d = s.recv(65536)
        if not d:
            break
        buf += d
    head, left = buf.split(b'\r\n\r\n', 1) if b'\r\n\r\n' in buf else (buf, b'')
    hdrs = {}
    for l in head.split(b'\r\n')[1:]:
        if b':' in l:
            k, v = l.split(b':', 1)
            hdrs[k.strip().lower()] = v.strip()
    return head, left, hdrs

def report():
    s = socket.create_connection(HOST, timeout=10)
    s.sendall(b"GET /report HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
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
    names = [b'x-s%d' % i for i in range(1, 11)] + \
            [b'x-o%d' % i for i in range(1, 5)] + \
            [b'x-e%d' % i for i in range(1, 5)]
    vals = {n.decode(): len(hdrs.get(n, b'')) - 1 for n in names if n in hdrs}
    print(f"STATUSES {vals}", flush=True)

def collect(s, left, n=8, timeout=3):
    seen = []
    end = 'timeout'
    for _ in range(n):
        op, pl, left, stt = read_frame(s, left, timeout=timeout)
        if stt != 'ok':
            end = stt
            break
        seen.append((op, pl))
    desc = [(o, (len(p), p[:16])) for o, p in seen]
    print(f"FRAMES {desc} end={end}", flush=True)
    return seen, left

def ws_conn():
    s = socket.create_connection(HOST, timeout=10)
    head, left, _ = handshake(s)
    ok = head.split(b'\r\n')[0] == b'HTTP/1.1 101 Switching Protocols'
    print(f"HANDSHAKE ok={ok} head={head!r}", flush=True)
    return s, left

try:
    if SC == 'c':
        s, left = ws_conn()
        time.sleep(1.0)
        s.sendall(frame(1, b'hi', masked=False))
        seen, left = collect(s, left, timeout=2)
        s.close()
        report()
    elif SC == 'd':
        s, left = ws_conn()
        s.sendall(frame(1, b'he', fin=False) + frame(0, b'llo', fin=True))
        seen, left = collect(s, left, n=1)
        s.sendall(frame(1, b'rsv', rsv=1))
        time.sleep(0.5)
        s.close()
        report()
    elif SC == 'e':
        s, left = ws_conn()
        s.sendall(frame(2, b'\xff\xfe'))
        seen, left = collect(s, left, n=1, timeout=4)
        s.sendall(frame(8, struct.pack('>H', 1000) + b'bye'))
        time.sleep(0.5)
        s.close()
        report()
    elif SC == 'f':
        cases = [
            ('missing_key', dict(send_key=False)),
            ('version12', dict(version=b'12')),
            ('bad_key_b64', dict(key=b'!!!!!!!!!!!!!!!!!!!!!!==')),
            ('conn_xupgrade', dict(conn=b'xupgrade')),
            ('valid', dict()),
        ]
        for name, kw in cases:
            s = socket.create_connection(HOST, timeout=10)
            head, left, hdrs = handshake(s, **kw)
            st = head.split(b'\r\n')[0]
            up = len(hdrs.get(b'x-s1', b'')) - 1 if b'x-s1' in hdrs else None
            extra = b''
            if st.startswith(b'HTTP/1.1 101'):
                op, pl, left, stt = read_frame(s, left, timeout=2)
                extra = f" frame_op={op} pl={pl!r} st={stt}".encode()
            print(f"CASE {name} status={st} upgrade_v2={up}{extra.decode()}", flush=True)
            s.close()
    elif SC == 'g':
        s, left = ws_conn()
        s.sendall(frame(2, b'x' * 20))
        time.sleep(0.5)
        s.close()
        report()
    elif SC == 'h':
        s, left = ws_conn()
        s.sendall(frame(8, b'\x03'))
        time.sleep(0.5)
        s.close()
        report()
    elif SC == 'i':
        s, left = ws_conn()
        s.sendall(frame(1, b'hello', force_len=126))
        time.sleep(0.5)
        s.close()
        report()
    elif SC == 'j':
        s, left = ws_conn()
        s.sendall(frame(1, b'\xff\xfe'))
        time.sleep(0.5)
        s.close()
        report()
    elif SC == 'k':
        s, left = ws_conn()
        s.sendall(frame(8, struct.pack('>H', 1006) + b'x'))
        time.sleep(0.5)
        s.close()
        report()
    elif SC == 'l':
        s, left = ws_conn()
        s.sendall(frame(9, b'p', fin=False))
        time.sleep(0.5)
        s.close()
        report()
    elif SC == 'm':
        s, left = ws_conn()
        s.sendall(frame(0, b'orphan'))
        time.sleep(0.5)
        s.close()
        report()
    elif SC == 'n':
        s, left = ws_conn()
        payload = bytes(i % 251 for i in range(70000))
        s.sendall(frame(2, payload))
        seen, left = collect(s, left, n=3, timeout=5)
        match = any(o == 2 and p == payload for o, p in seen)
        print(f"ECHO70000 match={match}", flush=True)
        s.close()
        report()
    elif SC == 'o':
        s, left = ws_conn()
        seen, left = collect(s, left, n=1, timeout=3)
        time.sleep(0.3)
        s.sendall(frame(8, struct.pack('>H', 1000) + b'bye'))
        time.sleep(0.5)
        s.close()
        report()
    print("PROBE_DONE", flush=True)
except Exception as e:
    print(f"PROBE_ERROR {e!r}", flush=True)
