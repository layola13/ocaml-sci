#!/usr/bin/env python3
# Segment Z: HEAD error-response keep-alive behavior.
import socket, sys, json
port=int(sys.argv[1]); out=sys.argv[2]
def conn():
    return socket.create_connection(("127.0.0.1",port),timeout=5)
def read_head(s):
    buf=b""
    s.settimeout(2)
    try:
        while b"\r\n\r\n" not in buf:
            d=s.recv(16384)
            if not d: break
            buf+=d
    except OSError: pass
    return buf
def read_body(s,n):
    buf=b""; s.settimeout(2)
    try:
        while len(buf)<n:
            d=s.recv(16384)
            if not d: break
            buf+=d
    except OSError: pass
    return buf
def case(name, first, follow=True):
    s=conn(); s.sendall(first)
    h1=read_head(s)
    lines=h1.split(b"\r\n\r\n",1)[0].decode("latin1").split("\r\n")
    hd={}
    for l in lines[1:]:
        if ":" in l:
            k,v=l.split(":",1); hd[k.strip().lower()]=v.strip()
    cl=int(hd.get("content-length","0") or 0)
    rest=h1.split(b"\r\n\r\n",1)[1] if b"\r\n\r\n" in h1 else b""
    second=None; closed=False
    if follow:
        try:
            s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
            h2=read_head(s)
            if h2:
                second=h2.split(b"\r\n",1)[0].decode("latin1")
            else:
                closed=True
        except OSError:
            closed=True
    s.close()
    return {"status":lines[0],"conn":hd.get("connection"),"cl":cl,"extra_body":len(rest),"second":second,"closed":closed}
R={}
R["head_412"]=case("head_412",b"HEAD /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\nIf-Match: \"zzz\"\r\n\r\n")
R["head_404"]=case("head_404",b"HEAD /nope.txt HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
R["head_403"]=case("head_403",b"HEAD /empty/ HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
R["head_416"]=case("head_416",b"HEAD /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\nRange: bytes=99-100\r\n\r\n")
R["head_405"]=case("head_405",b"HEAD /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
R["get_412"]=case("get_412",b"GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\nIf-Match: \"zzz\"\r\n\r\n")
R["head_304"]=case("head_304",b"HEAD /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\nIf-Modified-Since: Fri, 18 Dec 2026 09:55:06 GMT\r\n\r\n")
R["head_301"]=case("head_301",b"HEAD /empty HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
json.dump(R,open(out,"w"),indent=1)
for k,v in R.items(): print(k,v)
