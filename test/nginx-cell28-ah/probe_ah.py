#!/usr/bin/env python3
import socket, sys, json, time, hashlib, re
port=int(sys.argv[1]); out=sys.argv[2]
def run(raw,timeout=12):
    s=socket.create_connection(("127.0.0.1",port),timeout=timeout)
    t0=time.time(); sent_ok=True; sent=0
    s.settimeout(timeout)
    try:
        # send in 64KB slices so a server that stops reading surfaces as partial send
        while sent<len(raw):
            n=s.send(raw[sent:sent+65536]); sent+=n
    except OSError:
        sent_ok=False
    buf=b""; closed=False
    try:
        while True:
            d=s.recv(262144)
            if not d: closed=True; break
            buf+=d
    except OSError: pass
    s.close()
    heads=re.findall(rb"HTTP/1\.[01] \d{3}[^\r]*",buf)
    head=buf.split(b"\r\n\r\n",1)[0].decode("latin1")
    body=buf.split(b"\r\n\r\n",1)[1] if b"\r\n\r\n" in buf else b""
    return {"heads":[h.decode("latin1") for h in heads],
            "head":head, "body_len":len(body),
            "body_md5":hashlib.md5(body).hexdigest(),
            "body_head":body[:120].decode("latin1"),
            "upstream_echo": (b"HEAD:" in buf or b"CHUNKEDHEAD:" in buf),
            "closed":closed,"sent_ok":sent_ok,"sent":sent,
            "wall":round(time.time()-t0,2)}
def chunked(path,total,chunk):
    parts=[("POST %s HTTP/1.1\r\nHost: example.org\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n"%path).encode()]
    left=total; i=0
    while left>0:
        n=min(chunk,left)
        parts.append(("%x\r\n"%n).encode()+b"x"*n+b"\r\n")
        left-=n; i+=1
    parts.append(b"0\r\n\r\n")
    return b"".join(parts)
def cl(path,total):
    return ("POST %s HTTP/1.1\r\nHost: example.org\r\nContent-Length: %d\r\nConnection: close\r\n\r\n"%(path,total)).encode()+b"x"*total
cases=[
 ("small_chunked", chunked("/p3/echo",5,5)),
 ("cum300k_1k", chunked("/p3/echo",300*1024,1024)),
 ("cum1100k_1k", chunked("/p3/echo",1100*1024,1024)),
 ("cum2m_64k", chunked("/p3/echo",2*1024*1024,64*1024)),
 ("single300k", chunked("/p3/echo",300*1024,300*1024)),
 ("single2m", chunked("/p3/echo",2*1024*1024,2*1024*1024)),
 ("cl300k", cl("/p3/echo",300*1024)),
 ("cl2m", cl("/p3/echo",2*1024*1024)),
 ("cum300k_static", chunked("/index.html",300*1024,1024)),
 ("cum2m_static", chunked("/index.html",2*1024*1024,64*1024)),
]
R={}
for name,raw in cases:
    R[name]=run(raw)
    print(name, R[name]["heads"], "body_len",R[name]["body_len"],"echo",R[name]["upstream_echo"],"closed",R[name]["closed"],"sent_ok",R[name]["sent_ok"],"wall",R[name]["wall"], flush=True)
json.dump(R,open(out,"w"),indent=1)
print("WROTE",out)
