#!/usr/bin/env python3
# Segment AA differential with boundary-normalized body md5.
import socket, sys, json, hashlib, re
port=int(sys.argv[1]); out=sys.argv[2]
def run(rng, method=b"GET"):
    s=socket.create_connection(("127.0.0.1",port),timeout=15)
    s.sendall(method+b" /huge.bin HTTP/1.1\r\nHost: 127.0.0.1\r\nRange: "+rng+b"\r\nConnection: close\r\n\r\n")
    buf=b""; s.settimeout(15)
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
    ct=hd.get("content-type","")
    m=re.search(r"boundary=([^\s;]+)",ct)
    bnd=m.group(1).encode() if m else b""
    norm=body.replace(bnd,b"BND") if bnd else body
    return {"status":lines[0],"cl":hd.get("content-length"),"te":hd.get("transfer-encoding"),
            "ct_shape":re.sub(r"boundary=[^\s;]+","boundary=BND",ct),
            "bnd":bnd.decode(),"body_len":len(body),"md5":hashlib.md5(body).hexdigest(),
            "md5_norm":hashlib.md5(norm).hexdigest()}
R={}
R["huge_multi"]=run(b"bytes=0-8999999,10000000-19999999")
R["huge_multi3"]=run(b"bytes=0-5999999,6000000-11999999,12000000-19999999")
R["huge_single"]=run(b"bytes=0-19999999")
R["huge_head_multi"]=run(b"bytes=0-8999999,10000000-19999999",b"HEAD")
R["small_multi"]=run(b"bytes=0-99,200-299")
R["edge_16mb"]=run(b"bytes=0-8388607,8388608-16777216")
R["over_16mb"]=run(b"bytes=0-8388607,8388608-16777217")
json.dump(R,open(out,"w"),indent=1)
for k,v in R.items(): print(k,v)
