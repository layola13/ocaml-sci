#!/usr/bin/env python3
# Segment AA: large multipart framing (Content-Length vs chunked).
import socket, sys, json, hashlib
port=int(sys.argv[1]); out=sys.argv[2]
def run(name, rng, method=b"GET"):
    s=socket.create_connection(("127.0.0.1",port),timeout=10)
    s.sendall(method+b" /huge.bin HTTP/1.1\r\nHost: 127.0.0.1\r\nRange: "+rng+b"\r\nConnection: close\r\n\r\n")
    buf=b""; s.settimeout(10)
    try:
        while True:
            d=s.recv(262144)
            if not d: break
            buf+=d
    except OSError: pass
    s.close()
    head,_,body=buf.partition(b"\r\n\r\n")
    lines=head.decode("latin1").split("\r\n")
    hd={}
    for l in lines[1:]:
        if ":" in l:
            k,v=l.split(":",1); hd[k.strip().lower()]=v.strip()
    return {"status":lines[0],"cl":hd.get("content-length"),"te":hd.get("transfer-encoding"),"ct":hd.get("content-type","")[:60],"body_len":len(body),"md5":hashlib.md5(body).hexdigest()}
R={}
R["huge_multi"]=run("huge_multi",b"bytes=0-8999999,10000000-19999999")
R["huge_multi3"]=run("huge_multi3",b"bytes=0-5999999,6000000-11999999,12000000-19999999")
R["huge_single"]=run("huge_single",b"bytes=0-19999999")
R["huge_head_multi"]=run("huge_head_multi",b"bytes=0-8999999,10000000-19999999",b"HEAD")
json.dump(R,open(out,"w"),indent=1)
for k,v in R.items(): print(k,v)
