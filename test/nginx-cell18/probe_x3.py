#!/usr/bin/env python3
# Segment X round-3 probe: Expect / TRACE / chunked-discard classes.
import socket, sys, json, time

port = int(sys.argv[1]); out = sys.argv[2]

def read_resp(s, wait=3.0):
    s.settimeout(wait)
    buf = b""; closed = False; timed = False
    try:
        while len(buf) < 262144:
            chunk = s.recv(16384)
            if not chunk: closed = True; break
            buf += chunk
            if b"\r\n\r\n" in buf:
                head, body = buf.split(b"\r\n\r\n", 1)
                cl = None
                for line in head.split(b"\r\n")[1:]:
                    if line.lower().startswith(b"content-length:"):
                        try: cl = int(line.split(b":", 1)[1].strip())
                        except Exception: cl = None
                if head.startswith(b"HTTP/1.1 100"):
                    # interim head: keep reading until the final
                    # head (and its body) is complete; a deferred
                    # 100 may arrive in its own segment
                    rest = body
                    if b"\r\n\r\n" not in rest: continue
                    h2, b2 = rest.split(b"\r\n\r\n", 1)
                    cl2 = None
                    for line in h2.split(b"\r\n")[1:]:
                        if line.lower().startswith(b"content-length:"):
                            try: cl2 = int(line.split(b":", 1)[1].strip())
                            except Exception: cl2 = None
                    if cl2 is not None and len(b2) >= cl2: break
                    continue
                if cl is not None and len(body) >= cl: break
    except socket.timeout: timed = True
    except OSError: closed = True
    return buf, closed, timed

def heads_of(buf):
    heads = []
    rest = buf
    while b"\r\n\r\n" in rest and len(heads) < 3:
        h, rest = rest.split(b"\r\n\r\n", 1)
        lines = h.split(b"\r\n")
        status = lines[0].decode("latin1") if lines else ""
        hdrs = []
        for line in lines[1:]:
            if b":" in line:
                k, v = line.split(b":", 1)
                hdrs.append([k.decode("latin1"), v.strip().decode("latin1")])
        heads.append({"status": status, "headers": hdrs})
        cl = 0
        for k, v in hdrs:
            if k.lower() == "content-length":
                try: cl = int(v)
                except Exception: cl = 0
        if status.split(" ")[1:2] == ["100"]:
            continue
        rest = rest[cl:]
        break
    return heads

def summarize(name, data):
    t0 = time.time()
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    try: s.sendall(data)
    except OSError: pass
    buf, closed, timed = read_resp(s)
    # if first head is 100, read the final response too
    if buf.startswith(b"HTTP/1.1 100"):
        b2, c2, t2 = read_resp(s)
        buf += b2; closed = closed or c2; timed = timed or t2
    try: s.close()
    except OSError: pass
    body = buf.split(b"\r\n\r\n", 1)[1] if b"\r\n\r\n" in buf else buf
    return {"name": name, "heads": heads_of(buf), "body": body.decode("latin1"),
            "body_len": len(body), "closed": closed, "timed": timed, "t0": t0}

def delayed(name, head, body):
    t0 = time.time()
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.sendall(head)
    time.sleep(0.6)
    s.settimeout(0.5)
    interim = b""
    try:
        interim = s.recv(16384)
    except (socket.timeout, OSError):
        interim = b""
    try: s.sendall(body)
    except OSError: pass
    buf, closed, timed = read_resp(s)
    try: s.close()
    except OSError: pass
    full = interim + buf
    body_out = full.split(b"\r\n\r\n", 1)[1] if b"\r\n\r\n" in full else full
    return {"name": name, "heads": heads_of(full), "body": body_out.decode("latin1"),
            "body_len": len(body_out), "closed": closed, "timed": timed, "t0": t0,
            "interim": interim.decode("latin1")}

H = b"Host: 127.0.0.1\r\n"
def req(method, path, extra=b"", ver=b"HTTP/1.1", body=b""):
    return method + b" " + path + b" " + ver + b"\r\n" + H + extra + b"\r\n" + body

cases = []
cases.append(("expect417", req(b"GET", b"/hello.txt", b"Expect: banana\r\n")))
cases.append(("expect100_10", req(b"GET", b"/hello.txt", b"Expect: 100-continue\r\n", b"HTTP/1.0")))
cases.append(("expect100_case", req(b"GET", b"/hello.txt", b"Expect: 100-Continue\r\n")))
cases.append(("expect100_sp", req(b"GET", b"/hello.txt", b"Expect:  100-continue \r\n")))
cases.append(("expect100_chunked_full", req(b"POST", b"/hello.txt", b"Transfer-Encoding: chunked\r\nExpect: 100-continue\r\n", b"HTTP/1.1", b"3\r\nabc\r\n0\r\n\r\n")))
cases.append(("trace_body", req(b"TRACE", b"/hello.txt", b"Content-Length: 3\r\n", b"HTTP/1.1", b"abc")))
cases.append(("chunked405_pipe", req(b"FOO", b"/hello.txt", b"Transfer-Encoding: chunked\r\n", b"HTTP/1.1", b"3\r\nabc\r\n0\r\n\r\n") + req(b"GET", b"/hello.txt", b"Connection: close\r\n")))
cases.append(("chunked_post405_pipe", req(b"POST", b"/hello.txt", b"Transfer-Encoding: chunked\r\n", b"HTTP/1.1", b"3\r\nabc\r\n0\r\n\r\n") + req(b"GET", b"/hello.txt", b"Connection: close\r\n")))

results = [summarize(n, d) for n, d in cases]
results.append(delayed("expect100_post_delayed",
                       req(b"POST", b"/hello.txt", b"Content-Length: 3\r\nExpect: 100-continue\r\n"),
                       b"abc"))
results.append(delayed("expect100_get_delayed",
                       req(b"GET", b"/hello.txt", b"Expect: 100-continue\r\n"),
                       b""))
results.append(delayed("expect100_chunked_delayed",
                       req(b"POST", b"/hello.txt", b"Transfer-Encoding: chunked\r\nExpect: 100-continue\r\n"),
                       b"3\r\nabc\r\n0\r\n\r\n"))

json.dump(results, open(out, "w"), indent=1)
print("wrote", out, len(results), "cases")
for r in results:
    print(r["name"], [h["status"] for h in r["heads"]], "interim=", repr(r.get("interim", ""))[:40])
