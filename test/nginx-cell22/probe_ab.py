#!/usr/bin/env python3
# Segment AB: proxy-path error bodies.
import socket, sys, json, hashlib
port=int(sys.argv[1]); out=sys.argv[2]
def run(method,path,body=b""):
    s=socket.create_connection(("127.0.0.1",port),timeout=8)
    req=method+b" "+path+b" HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n"
    if body: req+=b"Content-Length: "+str(len(body)).encode()+b"\r\n"
    req+=b"\r\n"+body
    s.sendall(req)
    buf=b""; s.settimeout(8)
    try:
        while True:
            d=s.recv(262144)
            if not d: break
            buf+=d
    except OSError: pass
    s.close()
    head,_,b=buf.partition(b"\r\n\r\n")
    lines=head.decode("latin1").split("\r\n")
    hd={}
    for l in lines[1:]:
        if ":" in l:
            k,v=l.split(":",1); hd[k.strip().lower()]=v.strip()
    return {"status":lines[0],"cl":hd.get("content-length"),"ct":hd.get("content-type"),"body_len":len(b),"md5":hashlib.md5(b).hexdigest()}
R={}
R["proxy_get"]=run(b"GET",b"/proxy/hello.txt")
R["proxy_post"]=run(b"POST",b"/proxy/hello.txt",b"abc")
R["proxy_brew"]=run(b"BREW",b"/proxy/hello.txt")
R["proxy_head"]=run(b"HEAD",b"/proxy/hello.txt")
R["proxy_404"]=run(b"GET",b"/proxy/nope.txt")
R["dead_get"]=run(b"GET",b"/dead/hello.txt")
R["dead_head"]=run(b"HEAD",b"/dead/hello.txt")
R["dead_post"]=run(b"POST",b"/dead/hello.txt",b"abc")
json.dump(R,open(out,"w"),indent=1)
for k,v in R.items(): print(k,v)
