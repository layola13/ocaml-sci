#!/usr/bin/env python3
# Streaming full-body hash for huge multipart (chunked or CL framing).
# Usage: probe_huge.py <port>
import socket, sys, hashlib, re
port=int(sys.argv[1])
def fetch(path, rng):
    s=socket.create_connection(("127.0.0.1",port),timeout=10); s.settimeout(30)
    s.sendall(b"GET "+path+b" HTTP/1.1\r\nHost: x\r\nRange: "+rng+b"\r\n\r\n")
    buf=b""
    while b"\r\n\r\n" not in buf:
        c=s.recv(65536)
        if not c: break
        buf+=c
    head,body=buf.split(b"\r\n\r\n",1)
    cl=None; chunked=False
    for line in head.split(b"\r\n")[1:]:
        if line.lower().startswith(b"content-length:"): cl=int(line.split(b":",1)[1].strip())
        if line.lower().startswith(b"transfer-encoding:") and b"chunked" in line.lower(): chunked=True
    h=hashlib.md5(); total=0
    def feed(b):
        nonlocal total
        b=re.sub(rb"--[0-9]{20}",b"--B",b)
        h.update(b); total+=len(b)
    if chunked:
        data=body
        while True:
            while b"\r\n" not in data:
                c=s.recv(65536)
                if not c: break
                data+=c
            j=data.find(b"\r\n")
            n=int(data[:j].strip(),16)
            if n==0: break
            while len(data)<j+2+n+2:
                c=s.recv(65536)
                if not c: break
                data+=c
            feed(data[j+2:j+2+n]); data=data[j+2+n+2:]
    else:
        feed(body); got=len(body)
        while got<cl:
            c=s.recv(65536)
            if not c: break
            feed(c); got+=len(c)
    s.close()
    code=int(head.split(b" ")[1])
    return code, cl, chunked, total, h.hexdigest()[:12]
for name,rng in [("huge_multi",b"bytes=0-9000000,10000000-19000000"),("huge_single",b"bytes=0-9000000"),("huge_multi3",b"bytes=0-100,5000000-5000099,19999900-")]:
    print(name, fetch(b"/huge.bin", rng))
