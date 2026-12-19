#!/usr/bin/env python3
import socket, sys, json, hashlib, time
port=int(sys.argv[1]); out=sys.argv[2]
def run(raw,timeout=15):
    s=socket.create_connection(("127.0.0.1",port),timeout=timeout)
    t0=time.time(); s.sendall(raw); buf=b""; s.settimeout(timeout)
    try:
        while True:
            d=s.recv(262144)
            if not d: break
            buf+=d
            head,_,b=buf.partition(b"\r\n\r\n")
            hd={}
            for l in head.decode("latin1").split("\r\n")[1:]:
                if ":" in l:
                    k,v=l.split(":",1); hd[k.strip().lower()]=v.strip()
            if "content-length" in hd and len(b)>=int(hd["content-length"]): break
            if hd.get("transfer-encoding")=="chunked" and buf.endswith(b"0\r\n\r\n"): break
    except OSError: pass
    s.close()
    head,_,b=buf.partition(b"\r\n\r\n")
    lines=head.decode("latin1").split("\r\n")
    hd={}
    for l in lines[1:]:
        if ":" in l:
            k,v=l.split(":",1); hd[k.strip().lower()]=v.strip()
    body=b
    if hd.get("transfer-encoding")=="chunked":
        body=b""; rest=b
        while rest:
            i=rest.find(b"\r\n")
            if i<0: break
            n=int(rest[:i],16)
            if n==0: break
            body+=rest[i+2:i+2+n]; rest=rest[i+2+n+2:]
    return {"status":lines[0],"cl":hd.get("content-length"),"te":hd.get("transfer-encoding"),"loc":hd.get("location"),"body_len":len(body),"md5":hashlib.md5(body).hexdigest(),"body":body.decode("latin1") if len(body)<4000 else "","wall":round(time.time()-t0,1)}
R={}
R["echo_plain"]=run(b"GET /p2/echo HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["echo_custom"]=run(b"GET /p2/echo HTTP/1.1\r\nHost: example.org\r\nX-Custom-Header: abc123\r\nUser-Agent: probe/1.0\r\nConnection: close\r\n\r\n")
R["echo_xff"]=run(b"GET /p2/echo HTTP/1.1\r\nHost: example.org\r\nX-Forwarded-For: 203.0.113.9\r\nConnection: close\r\n\r\n")
R["chunked"]=run(b"GET /p2/chunked HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["chunkedbig"]=run(b"GET /p2/chunkedbig HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["redir"]=run(b"GET /p2/redir HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["slow"]=run(b"GET /p2/slow HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n",timeout=20)
json.dump(R,open(out,"w"),indent=1)
for k,v in R.items(): print(k,v["status"],"cl",v["cl"],"te",v["te"],"len",v["body_len"],"wall",v["wall"])
