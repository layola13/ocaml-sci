#!/usr/bin/env python3
# Segment AI differential: ours (slanginx-AI) vs real nginx 1.24,
# streaming proxy relay past 32MB. Runs on 25027.
import socket, threading, time, hashlib, json, struct, sys

UP_PORT = 18210
BLOCK = bytes(range(256)) * 256
TOTAL = 40 * 1024 * 1024
HALF = 20 * 1024 * 1024
BODY_MD5 = hashlib.md5(BLOCK * (TOTAL // len(BLOCK))).hexdigest()
sent_stats = {}
stats_lock = threading.Lock()

def note_sent(path, n):
    with stats_lock:
        sent_stats[path] = sent_stats.get(path, 0) + n

def send_body(conn, path, nbytes, chunked=False, drip=False, ext=False):
    sent = 0
    while sent < nbytes:
        blk = BLOCK[: min(len(BLOCK), nbytes - sent)]
        if chunked:
            hdr = b"%x;ext=1\r\n" % len(blk) if ext else b"%x\r\n" % len(blk)
            conn.sendall(hdr + blk + b"\r\n")
        else:
            conn.sendall(blk)
        sent += len(blk)
        note_sent(path, len(blk))
        if drip and sent % (256 * 1024) == 0:
            time.sleep(0.064)
    return sent

def handle_up(conn):
    try:
        req = b""
        while b"\r\n\r\n" not in req:
            d = conn.recv(4096)
            if not d:
                return
            req += d
        method = req.split(b" ")[0].decode()
        path = req.split(b" ")[1].decode()
        if path == "/cl40":
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\n\r\n" % TOTAL)
            send_body(conn, path, TOTAL)
        elif path == "/chunked40":
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nTransfer-Encoding: chunked\r\n\r\n")
            send_body(conn, path, TOTAL, chunked=True)
            conn.sendall(b"0\r\n\r\n")
        elif path == "/drip40":
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\n\r\n" % TOTAL)
            send_body(conn, path, TOTAL, drip=True)
        elif path == "/timeout20":
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\n\r\n" % TOTAL)
            send_body(conn, path, HALF)
            time.sleep(75)
        elif path == "/reset20":
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nTransfer-Encoding: chunked\r\n\r\n")
            send_body(conn, path, HALF, chunked=True)
            conn.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
            conn.close()
            return
        elif path == "/premeof":
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: 10485760\r\n\r\n")
            send_body(conn, path, 3 * 1024 * 1024)
        elif path == "/chunkext":
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nTransfer-Encoding: chunked\r\n\r\n")
            send_body(conn, path, 1024 * 1024, chunked=True, ext=True)
            conn.sendall(b"0\r\nX-Trailer: t\r\n\r\n")
        elif path == "/headbig":
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\n\r\n" % TOTAL)
        elif path == "/interim":
            conn.sendall(b"HTTP/1.1 100 Continue\r\n\r\n")
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\n\r\n" % TOTAL)
            send_body(conn, path, TOTAL)
        elif path == "/small":
            body = b"small-body-" + b"x" * 100
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: %d\r\n\r\n" % len(body) + body)
        elif path == "/smallchunked":
            body = b"chunked-small-" + b"y" * 50
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nTransfer-Encoding: chunked\r\n\r\n%x\r\n%s\r\n0\r\n\r\n" % (len(body), body))
        elif path == "/slow5":
            conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: 5242880\r\n\r\n")
            send_body(conn, path, 5 * 1024 * 1024)
        else:
            conn.sendall(b"HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n")
    except OSError:
        pass
    finally:
        try:
            conn.close()
        except OSError:
            pass

def upstream():
    s = socket.socket()
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(("127.0.0.1", UP_PORT))
    s.listen(16)
    while True:
        c, _ = s.accept()
        threading.Thread(target=handle_up, args=(c,), daemon=True).start()

def dechunk(raw):
    out = b""
    i = 0
    complete = False
    while True:
        j = raw.find(b"\r\n", i)
        if j < 0:
            break
        try:
            n = int(raw[i:j].split(b";")[0], 16)
        except ValueError:
            break
        if n == 0:
            complete = True
            break
        start = j + 2
        if start + n > len(raw):
            out += raw[start:]
            break
        out += raw[start:start + n]
        i = start + n + 2
    return out, complete

def read_response(s, timeout=100, slow=False, head_only=False):
    t0 = time.time()
    s.settimeout(timeout)
    buf = b""
    head = None
    marks = {}
    end = "timeout"
    try:
        while True:
            d = s.recv(262144)
            if not d:
                end = "fin"
                break
            now = time.time() - t0
            if head is None:
                buf += d
                k = buf.find(b"\r\n\r\n")
                if k >= 0:
                    head = buf[:k].decode("latin1")
                    buf = buf[k + 4:]
                    if head_only:
                        end = "head"
                        break
                continue
            buf += d
            for mb in (1, 5, 10, 20, 30, 40):
                if mb not in marks and len(buf) >= mb * 1024 * 1024:
                    marks[mb] = round(now, 2)
            if len(buf) > 50 * 1024 * 1024:
                end = "cap"
                break
            if slow:
                time.sleep(0.05)
    except (socket.timeout, TimeoutError):
        end = "timeout"
    except ConnectionResetError:
        end = "rst"
    total_t = round(time.time() - t0, 2)
    chunked = head is not None and "transfer-encoding: chunked" in head.lower()
    cl = None
    if head:
        for line in head.split("\r\n")[1:]:
            if line.lower().startswith("content-length:"):
                try:
                    cl = int(line.split(":", 1)[1].strip())
                except ValueError:
                    pass
    if chunked:
        body, complete = dechunk(buf)
    else:
        body, complete = buf, None
    return {
        "status": head.split("\r\n")[0] if head else None,
        "chunked": chunked, "cl": cl, "body_bytes": len(body),
        "body_md5": hashlib.md5(body).hexdigest(),
        "md5_full_ok": hashlib.md5(body).hexdigest() == BODY_MD5,
        "chunked_complete": complete, "end": end,
        "marks": marks, "total_s": total_t, "body_head": body[:20].decode("latin1"),
    }

def req(port, path, method="GET", timeout=100, slow=False, head_only=False, close=True):
    s = socket.create_connection(("127.0.0.1", port), timeout=10)
    conn_hdr = "close" if close else "keep-alive"
    s.sendall(("%s %s HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: %s\r\n\r\n" % (method, path, conn_hdr)).encode())
    r = read_response(s, timeout=timeout, slow=slow, head_only=head_only)
    s.close()
    return r

def run_arm(port):
    out = {}
    for name, kw in [("cl40", {}), ("chunked40", {}), ("drip40", {}), ("reset20", {}),
                     ("premeof", {}), ("chunkext", {}),
                     ("headbig", {"method": "HEAD", "head_only": True}),
                     ("interim", {}), ("slowclient", {"slow": True})]:
        path = "/slow5" if name == "slowclient" else "/" + name
        print("case", port, name, flush=True)
        out[name] = req(port, path, **kw)
    # keep-alive: two requests on one connection, CL/chunked bounded reads
    def read_bounded(s):
        s.settimeout(10)
        buf = b""
        while b"\r\n\r\n" not in buf:
            d = s.recv(65536)
            if not d:
                return None, b""
            buf += d
        head, rest = buf.split(b"\r\n\r\n", 1)
        head = head.decode("latin1")
        cl = None
        chunked = "transfer-encoding: chunked" in head.lower()
        for line in head.split("\r\n")[1:]:
            if line.lower().startswith("content-length:"):
                cl = int(line.split(":", 1)[1].strip())
        body = rest
        if chunked:
            while True:
                b2, complete = dechunk(body)
                if complete:
                    return head.split("\r\n")[0], b2
                d = s.recv(65536)
                if not d:
                    return head.split("\r\n")[0], b2
                body += d
        while cl is not None and len(body) < cl:
            d = s.recv(65536)
            if not d:
                break
            body += d
        return head.split("\r\n")[0], body[:cl] if cl is not None else body
    s = socket.create_connection(("127.0.0.1", port), timeout=10)
    s.sendall(b"GET /small HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: keep-alive\r\n\r\n")
    st1, b1 = read_bounded(s)
    s.sendall(b"GET /smallchunked HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
    st2, b2 = read_bounded(s)
    s.close()
    out["keepalive2"] = {"status": st2, "chunked": False, "cl": None,
                         "body_bytes": len(b2), "body_md5": hashlib.md5(b2).hexdigest(),
                         "md5_full_ok": False, "chunked_complete": None, "end": "fin",
                         "marks": {}, "total_s": 0, "body_head": b2[:20].decode("latin1"),
                         "first_status": st1, "first_body": b1[:20].decode("latin1")}
    # disconnect: read 1MB of drip40 then close, then /small must work
    with stats_lock:
        before = sent_stats.get("/drip40", 0)
    s = socket.create_connection(("127.0.0.1", port), timeout=10)
    s.sendall(b"GET /drip40 HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
    got = 0
    s.settimeout(10)
    try:
        while got < 1024 * 1024:
            d = s.recv(262144)
            if not d:
                break
            got += len(d)
    except OSError:
        pass
    s.close()
    time.sleep(1.5)
    with stats_lock:
        after = sent_stats.get("/drip40", 0)
    alive = req(port, "/small", timeout=10)
    out["disconnect"] = {"client_got": got, "upstream_sent_delta": after - before, "alive_status": alive["status"]}
    out["timeout20"] = req(port, "/timeout20", timeout=90)
    return out

def cls(r):
    if r["md5_full_ok"]:
        return "full"
    if r["body_bytes"] == 0:
        return "empty"
    return "partial"

def compare(gt, ours):
    diffs = []
    for k in gt:
        if k == "keepalive2":
            g, o = gt[k], ours[k]
            if (g["first_status"], g["first_body"], g["status"], g["body_head"]) != (o["first_status"], o["first_body"], o["status"], o["body_head"]):
                diffs.append((k, "ka", (g["first_status"], g["first_body"], g["status"], g["body_head"]), (o["first_status"], o["first_body"], o["status"], o["body_head"])))
            continue
        g, o = gt[k], ours[k]
        if k == "disconnect":
            if g["alive_status"] != o["alive_status"]:
                diffs.append((k, "alive", g["alive_status"], o["alive_status"]))
            continue
        if (g["status"] or "")[:12] != (o["status"] or "")[:12]:
            diffs.append((k, "status", g["status"], o["status"]))
        if g["chunked"] != o["chunked"]:
            diffs.append((k, "chunked", g["chunked"], o["chunked"]))
        if g["cl"] != o["cl"]:
            diffs.append((k, "cl", g["cl"], o["cl"]))
        if cls(g) != cls(o):
            diffs.append((k, "class", (cls(g), g["body_bytes"]), (cls(o), o["body_bytes"])))
        if cls(g) == "full" and g["body_md5"] != o["body_md5"]:
            diffs.append((k, "md5", g["body_md5"], o["body_md5"]))
        if k in ("premeof", "chunkext", "slowclient"):
            if g["body_bytes"] != o["body_bytes"]:
                diffs.append((k, "bytes", g["body_bytes"], o["body_bytes"]))
            elif g["body_md5"] != o["body_md5"]:
                diffs.append((k, "md5", g["body_md5"], o["body_md5"]))
        if k == "drip40":
            gp = g["marks"].get(20, 999) < g["total_s"] - 1.0
            op = o["marks"].get(20, 999) < o["total_s"] - 1.0
            if gp != op:
                diffs.append((k, "progressive", (gp, g["marks"]), (op, o["marks"])))
        if k == "timeout20":
            if not (55 <= o["total_s"] <= 75):
                diffs.append((k, "timeout_window", g["total_s"], o["total_s"]))
    return diffs

def main():
    threading.Thread(target=upstream, daemon=True).start()
    time.sleep(0.5)
    gt_port = int(sys.argv[1]); ours_port = int(sys.argv[2])
    print("GT arm", gt_port, flush=True)
    gt = run_arm(gt_port)
    print("OURS arm", ours_port, flush=True)
    ours = run_arm(ours_port)
    diffs = compare(gt, ours)
    res = {"gt": gt, "ours": ours, "diffs": diffs}
    with open("/media/vdb/xiaohuoji-work/ai-gt/ai_diff.json", "w") as f:
        json.dump(res, f, indent=1)
    print("DIFFS", json.dumps(diffs), flush=True)
    print("DONE", flush=True)

if __name__ == "__main__":
    main()
