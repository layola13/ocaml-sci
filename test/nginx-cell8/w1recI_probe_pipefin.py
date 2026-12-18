#!/usr/bin/env python3
# Segment I probe: pipelined requests + FIN class, ours vs GT9.
# Cases:
#  A pipe2_fin: send req1+req2 pipelined, shutdown(WR), count responses.
#  B pipe3_fin: req1+req2+req3 pipelined, shutdown(WR), count.
#  C pipe2_rst: req1+req2 pipelined, RST (SO_LINGER 0), count responses readable.
#  D drip: req1, read resp1, send partial req2 head, wait 80ms (>50ms try bound
#     is per-recv idle on try path; plain accept 30s), complete req2, count.
#  E silent_recycled: req1, read resp1, send nothing 200ms, then req2, count
#     (recycled claim bound class: served or closed).
import os, socket, struct, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bench_cell8 as B

REQ = B.req_bytes("/hello.txt")

def count_resps(s, timeout=3.0):
    s.settimeout(timeout)
    buf = b""
    n = 0
    try:
        while True:
            d = s.recv(65536)
            if not d:
                break
            buf += d
            while b"\r\n\r\n" in buf:
                head, rest = buf.split(b"\r\n\r\n", 1)
                clen = None
                for line in head.split(b"\r\n")[1:]:
                    if line.lower().startswith(b"content-length:"):
                        clen = int(line.split(b":", 1)[1])
                if clen is None or len(rest) < clen:
                    break
                body, buf = rest[:clen], rest[clen:]
                if head.startswith(b"HTTP/") and B.check("/hello.txt", int(head.split(b" ", 2)[1]), body):
                    n += 1
                else:
                    n += 100  # bad marker
    except (socket.timeout, ConnectionResetError, BrokenPipeError):
        pass
    return n

def case_pipe(port, k, rst=False):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.sendall(REQ * k)
    if rst:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
        s.close()
        return "rst-closed"
    s.shutdown(socket.SHUT_WR)
    n = count_resps(s)
    s.close()
    return n

def case_drip(port):
    c = B.Conn(port)
    st, body = c.get("/hello.txt")
    assert B.check("/hello.txt", st, body)
    c.s.sendall(REQ[:20])
    time.sleep(0.08)
    c.s.sendall(REQ[20:])
    try:
        st, body = c.read_resp()
        ok = B.check("/hello.txt", st, body)
    except Exception as e:
        ok = f"err:{type(e).__name__}"
    c.close()
    return ok

def case_silent(port):
    c = B.Conn(port)
    st, body = c.get("/hello.txt")
    assert B.check("/hello.txt", st, body)
    time.sleep(0.2)
    try:
        st, body = c.get("/hello.txt")
        ok = B.check("/hello.txt", st, body)
    except Exception as e:
        ok = f"err:{type(e).__name__}"
    c.close()
    return ok

def run_arm(name, arm, binpath):
    B.ARMS[arm]["bin"] = binpath
    p = B.start_server(arm)
    try:
        port = B.ARMS[arm]["port"]
        out = {}
        out["pipe2_fin"] = case_pipe(port, 2)
        out["pipe3_fin"] = case_pipe(port, 3)
        out["pipe2_rst"] = case_pipe(port, 2, rst=True)
        out["drip80ms"] = case_drip(port)
        out["silent200ms"] = case_silent(port)
        print(name, out, flush=True)
        return out
    finally:
        B.stop_server(p)

if __name__ == "__main__":
    ours_bin = sys.argv[1] if len(sys.argv) > 1 else f"{B.RUN}/slanginx-ours-clock"
    run_arm("OURS", "ours", ours_bin)
    run_arm("GT9", "gt", f"{B.RUN}/slanginx-gt-baseline9")
    print("PIPEFIN DONE")
