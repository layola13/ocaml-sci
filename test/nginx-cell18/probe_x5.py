#!/usr/bin/env python3
# Segment X round-5: body-delay / drip classes.
import socket, sys, json, time
sys.path.insert(0, ".")
from probe_x3 import summarize, req, heads_of, read_resp

def delayed2(name, head, chunks, gap=0.6):
    t0 = time.time()
    s = socket.create_connection(("127.0.0.1", int(sys.argv[1])), timeout=5)
    s.sendall(head)
    interim = b""
    for c in chunks:
        time.sleep(gap)
        s.settimeout(0.3)
        try:
            d = s.recv(16384)
            if d: interim += d
        except (socket.timeout, OSError):
            pass
        try: s.sendall(c)
        except OSError: break
    buf, closed, timed = read_resp(s)
    try: s.close()
    except OSError: pass
    full = interim + buf
    body_out = full.split(b"\r\n\r\n", 1)[1] if b"\r\n\r\n" in full else full
    return {"name": name, "heads": heads_of(full), "body": body_out.decode("latin1"),
            "body_len": len(body_out), "closed": closed, "timed": timed, "t0": t0,
            "interim": interim.decode("latin1")}

results = []
results.append(delayed2("chunked_body_1p5s",
                        req(b"POST", b"/hello.txt", b"Transfer-Encoding: chunked\r\n"),
                        [b"3\r\nabc\r\n0\r\n\r\n"], gap=1.5))
results.append(delayed2("chunked_drip",
                        req(b"POST", b"/hello.txt", b"Transfer-Encoding: chunked\r\n"),
                        [b"3\r\nab", b"c\r\n", b"0\r\n\r\n"], gap=0.4))
results.append(delayed2("cl_body_1p5s",
                        req(b"POST", b"/hello.txt", b"Content-Length: 3\r\n"),
                        [b"abc"], gap=1.5))
results.append(delayed2("get_chunked_1p5s",
                        req(b"GET", b"/hello.txt", b"Transfer-Encoding: chunked\r\nExpect: 100-continue\r\n"),
                        [b"3\r\nabc\r\n0\r\n\r\n"], gap=1.5))
results.append(delayed2("chunked_trailers",
                        req(b"POST", b"/hello.txt", b"Transfer-Encoding: chunked\r\n"),
                        [b"3\r\nabc\r\n0\r\nX-T: 1\r\n\r\n"], gap=0.4))
results.append(summarize("te_gzip", req(b"POST", b"/hello.txt", b"Transfer-Encoding: gzip\r\nContent-Length: 3\r\n", b"HTTP/1.1", b"abc")))
results.append(summarize("te_chunked_cl", req(b"POST", b"/hello.txt", b"Transfer-Encoding: chunked\r\nContent-Length: 3\r\n", b"HTTP/1.1", b"3\r\nabc\r\n0\r\n\r\n")))
results.append(summarize("exp_get403", req(b"GET", b"/noidx/", b"Expect: 100-continue\r\n")))
results.append(summarize("exp_get304", req(b"GET", b"/hello.txt", b"If-Modified-Since: Wed, 01 Jan 2031 00:00:00 GMT\r\nExpect: 100-continue\r\n")))
results.append(summarize("exp_get416", req(b"GET", b"/hello.txt", b"Range: bytes=999-\r\nExpect: 100-continue\r\n")))
results.append(summarize("exp_get412", req(b"GET", b"/hello.txt", b'If-Match: "nope"\r\nExpect: 100-continue\r\n')))

json.dump(results, open(sys.argv[2], "w"), indent=1)
print("wrote", sys.argv[2], len(results))
for r in results:
    print(r["name"], [h["status"] for h in r["heads"]], "closed", r["closed"])
