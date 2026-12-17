#!/usr/bin/env python3
"""Cell8 counterexample probes, run per arm, class-compared vs GT.

Classes: served (200 byte-exact), closed (EOF/reset before a full
response), timeout (no full response in budget), other-status.
- oversized_head: 64KiB header value in one request head
- drip_feed: request head dripped 1 byte / 50ms, then completed
- conn65: 64 keep-alive conns held open, 65th sends a request
- pipeline_burst: 50 requests in one send on one conn
"""
import socket, sys, threading, time
import bench_cell8 as B

arm = sys.argv[1] if len(sys.argv) > 1 else "ours"
p = B.start_server(arm)
port = B.ARMS[arm]["port"]

def classify(fn):
    try:
        return fn()
    except (TimeoutError, socket.timeout):
        return "timeout"
    except (ConnectionResetError, BrokenPipeError):
        return "closed-reset"
    except Exception as e:
        return f"error:{type(e).__name__}:{str(e)[:60]}"

def read_one(s, timeout=10):
    s.settimeout(timeout)
    buf = b""
    while b"\r\n\r\n" not in buf:
        d = s.recv(65536)
        if not d:
            return ("closed", buf)
        buf += d
    head, rest = buf.split(b"\r\n\r\n", 1)
    cl = None
    for line in head.split(b"\r\n")[1:]:
        if line.lower().startswith(b"content-length:"):
            cl = int(line.split(b":", 1)[1])
    if cl is None:
        return (f"other-status:{head.split(b' ')[1].decode()}", head)
    while len(rest) < cl:
        d = s.recv(65536)
        if not d:
            return ("closed", rest)
        rest += d
    status = head.split(b" ")[1].decode()
    if status == "200" and B.check("/hello.txt", 200, rest[:cl]):
        return ("served", rest[:cl])
    return (f"other-status:{status}", rest[:cl])

def oversized():
    s = socket.create_connection(("127.0.0.1", port), timeout=10)
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nX-Big: " + b"A" * 65536 + b"\r\n\r\n")
    r = read_one(s)
    s.close()
    return r[0]

def drip():
    s = socket.create_connection(("127.0.0.1", port), timeout=10)
    req = B.req_bytes("/hello.txt")
    for i in range(len(req)):
        s.sendall(req[i:i+1])
        time.sleep(0.05)
    r = read_one(s)
    s.close()
    return r[0]

def conn65():
    held = []
    try:
        for _ in range(64):
            c = B.Conn(port)
            st, body = c.get("/hello.txt")
            if not B.check("/hello.txt", st, body):
                return "held-setup-bad"
            held.append(c)
        s = socket.create_connection(("127.0.0.1", port), timeout=10)
        s.sendall(B.req_bytes("/hello.txt"))
        r = read_one(s, timeout=6)
        s.close()
        return r[0]
    finally:
        for c in held:
            c.close()

def burst():
    s = socket.create_connection(("127.0.0.1", port), timeout=10)
    s.sendall(B.req_bytes("/hello.txt") * 50)
    n = 0
    s.settimeout(10)
    buf = b""
    try:
        while n < 50:
            while b"\r\n\r\n" not in buf:
                d = s.recv(65536)
                if not d:
                    return f"closed-after-{n}"
                buf += d
            head, buf = buf.split(b"\r\n\r\n", 1)
            cl = int([l for l in head.split(b"\r\n") if l.lower().startswith(b"content-length:")][0].split(b":", 1)[1])
            while len(buf) < cl:
                d = s.recv(65536)
                if not d:
                    return f"closed-after-{n}"
                buf += d
            body, buf = buf[:cl], buf[cl:]
            if not B.check("/hello.txt", 200, body):
                return f"bad-body-at-{n}"
            n += 1
        return "served-50"
    finally:
        s.close()

for name, fn in [("oversized_head", oversized), ("drip_feed", drip),
                 ("conn65", conn65), ("pipeline_burst", burst)]:
    t0 = time.time()
    cls = classify(fn)
    print(f"COUNTER arm={arm} {name} class={cls} wall={time.time()-t0:.1f}s alive={p.poll() is None}", flush=True)

B.stop_server(p)
