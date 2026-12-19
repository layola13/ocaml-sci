#!/usr/bin/env python3
import socket, sys, json, hashlib, time
port=int(sys.argv[1]); out=sys.argv[2]
def run(path,timeout=15):
    s=socket.create_connection(("127.0.0.1",port),timeout=timeout)
    t0=time.time(); s.sendall(b"GET "+path+b" HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
    buf=b""; s.settimeout(timeout); closed=False
    try:
        while True:
            d=s.recv(262144)
            if not d: closed=True; break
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
            try: n=int(rest[:i],16)
            except ValueError: break
            if n==0: break
            body+=rest[i+2:i+2+n]; rest=rest[i+2+n+2:]
    return {"status":lines[0] if lines else "","cl":hd.get("content-length"),"te":hd.get("transfer-encoding"),"body_len":len(body),"md5":hashlib.md5(body).hexdigest(),"body":body.decode("latin1") if len(body)<400 else "","closed":closed,"wall":round(time.time()-t0,1)}
R={}
for name in ("closebody","midstall","garbage","midreset","chunkstall"):
    R[name]=run(b"/p3/"+name.encode())
json.dump(R,open(out,"w"),indent=1)
for k,v in R.items(): print(k,v["status"],"cl",v["cl"],"te",v["te"],"len",v["body_len"],"closed",v["closed"],"wall",v["wall"])
