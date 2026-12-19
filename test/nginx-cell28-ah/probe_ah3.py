#!/usr/bin/env python3
import socket, sys, json, time, hashlib, re
port=int(sys.argv[1]); out=sys.argv[2]
def run(raw,timeout=4,read_all=True):
    s=socket.create_connection(("127.0.0.1",port),timeout=timeout)
    t0=time.time(); sent_ok=True; sent=0
    s.settimeout(timeout)
    try:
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
    heads=re.findall(rb"HTTP/1\.[01] \d{3}[^\\r]*",buf)
    head=buf.split(b"\r\n\r\n",1)[0].decode("latin1")
    body=buf.split(b"\r\n\r\n",1)[1] if b"\r\n\r\n" in buf else b""
    return {"heads":[h.decode("latin1") for h in heads],
            "head":head, "body_len":len(body),
            "body_md5":hashlib.md5(body).hexdigest(),
            "upstream_echo": (b"HEAD:" in buf or b"CHUNKEDHEAD:" in buf),
            "closed":closed,"sent_ok":sent_ok,"sent":sent,
            "wall":round(time.time()-t0,2)}
def chunked(path,total,chunk,extra=b"",method=b"POST"):
    parts=[(method+b" "+path+b" HTTP/1.1\r\nHost: example.org\r\nTransfer-Encoding: chunked\r\n"+extra+b"\r\n")]
    left=total
    while left>0:
        n=min(chunk,left)
        parts.append((b"%x\r\n"%n)+b"x"*n+b"\r\n")
        left-=n
    parts.append(b"0\r\n\r\n")
    return b"".join(parts)
def cl(path,total,extra=b"",method=b"POST",ver=b"1.1"):
    return (method+b" "+path+b" HTTP/"+ver+b"\r\nHost: example.org\r\nContent-Length: "+str(total).encode()+b"\r\n"+extra+b"\r\n")+b"x"*total
GET=b"GET /index.html HTTP/1.1\r\nHost: example.org\r\n\r\n"
cases=[
 ("cum300k_1k", chunked(b"/p3/echo",300*1024,1024)),
 ("cum1100k_1k", chunked(b"/p3/echo",1100*1024,1024)),
 ("cum2m_64k", chunked(b"/p3/echo",2*1024*1024,64*1024)),
 ("single300k", chunked(b"/p3/echo",300*1024,300*1024)),
 ("single2m", chunked(b"/p3/echo",2*1024*1024,2*1024*1024)),
 ("cl300k", cl(b"/p3/echo",300*1024)),
 ("cl250k", cl(b"/p3/echo",256000)),
 ("cl2m", cl(b"/p3/echo",2*1024*1024)),
 ("cl1m_exact", cl(b"/p3/echo",1048576)),
 ("cum1m_exact_1k", chunked(b"/p3/echo",1048576,1024)),
 ("cum1mp1_1k", chunked(b"/p3/echo",1048577,1024)),
 ("cum1m_1byte", chunked(b"/p3/echo",1048576,1)),
 ("cum300k_static", chunked(b"/index.html",300*1024,1024)),
 ("cum2m_static", chunked(b"/index.html",2*1024*1024,64*1024)),
 ("cl300k_static", cl(b"/index.html",300*1024)),
 ("cl2m_static", cl(b"/index.html",2*1024*1024)),
 ("cl2m_missing", cl(b"/nope.html",2*1024*1024)),
 ("get_cl2m", cl(b"/index.html",2*1024*1024,method=b"GET")),
 ("head_cl2m", cl(b"/index.html",2*1024*1024,method=b"HEAD")),
 ("pipe_static_cum300k", chunked(b"/index.html",300*1024,1024)+GET),
 ("pipe_proxy_cum300k", chunked(b"/p3/echo",300*1024,1024)+GET),
 ("pipe_cl1m_get", cl(b"/p3/echo",1048576)+GET),
 ("pipe_cl2m_get", cl(b"/index.html",2*1024*1024)+GET),
 ("expect_cl2m", cl(b"/p3/echo",2*1024*1024,extra=b"Expect: 100-continue\r\n")),
 ("expect_cum300k", chunked(b"/p3/echo",300*1024,1024,extra=b"Expect: 100-continue\r\n")),
 ("cl2m_http10", cl(b"/index.html",2*1024*1024,ver=b"1.0")),
 ("get_cl300k_pipe", cl(b"/index.html",307200,method=b"GET")+GET),
]
R={}
for name,raw in cases:
    try:
        R[name]=run(raw)
    except Exception as e:
        R[name]={"exc":str(e)}
    r=R[name]
    print(name, r.get("heads"), "body",r.get("body_len"),"echo",r.get("upstream_echo"),"closed",r.get("closed"),"sent_ok",r.get("sent_ok"),"wall",r.get("wall"), r.get("exc",""), flush=True)
json.dump(R,open(out,"w"),indent=1)
print("WROTE",out)
