#!/usr/bin/env python3
"""Segment P per-connection churn repro (muse 63694 a).

Loop separate-connection GET /hello.txt with iteration index
recorded; on failure capture exact iteration and reset phase:
connect / before-head / mid-head / mid-body / after-full.
Also samples server fd count + RSS every 200 iterations.
Usage: churn_repro.py <port> <server_pid> <n> <out_json>
"""
import socket, sys, json, time, os

PORT = int(sys.argv[1]); PID = int(sys.argv[2])
N = int(sys.argv[3]); OUT = sys.argv[4]
HELLO = open(os.path.expanduser(
    '~/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell10/fixture/www/hello.txt'), 'rb').read()
REQ = b'GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'

def sample():
    try:
        fds = len(os.listdir(f'/proc/{PID}/fd'))
        rss = [l for l in open(f'/proc/{PID}/status') if l.startswith('VmRSS')][0].split()[1]
        return {'fds': fds, 'rss_kb': int(rss)}
    except Exception as e:
        return {'err': repr(e)}

fails = []; samples = []
t0 = time.time()
for i in range(N):
    phase = 'connect'
    try:
        s = socket.create_connection(('127.0.0.1', PORT), timeout=5)
        phase = 'send'
        s.sendall(REQ)
        phase = 'before-head'
        buf = b''
        while b'\r\n\r\n' not in buf:
            d = s.recv(65536)
            if not d:
                phase = 'eof-mid-head' if buf else 'eof-before-head'
                raise IOError(f'eof headlen={len(buf)}')
            buf += d
            phase = 'mid-head'
        head, rest = buf.split(b'\r\n\r\n', 1)
        cl = 0
        for l in head.split(b'\r\n'):
            if l.lower().startswith(b'content-length'):
                cl = int(l.split(b':')[1])
        phase = 'mid-body'
        while len(rest) < cl:
            d = s.recv(65536)
            if not d:
                raise IOError(f'eof body {len(rest)}/{cl}')
            rest += d
        phase = 'after-full'
        if not head.startswith(b'HTTP/1.1 200') or rest[:len(HELLO)] != HELLO:
            fails.append({'i': i, 'phase': 'bad-content',
                          'head': head[:80].decode('latin1'), 'bodylen': len(rest)})
        s.close()
    except Exception as e:
        fails.append({'i': i, 'phase': phase, 'err': repr(e),
                      't_s': round(time.time() - t0, 3)})
        try: s.close()
        except Exception: pass
    if i % 200 == 199:
        samples.append({'i': i, **sample()})

res = {'n': N, 'fails': fails, 'samples': samples,
       'elapsed_s': round(time.time() - t0, 2), 'pid': PID}
json.dump(res, open(OUT, 'w'), indent=1)
print(f"CHURN n={N} fails={len(fails)} elapsed={res['elapsed_s']}s")
for f in fails[:20]:
    print('FAIL', f)
print('SAMPLES', samples)
