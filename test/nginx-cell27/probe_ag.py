#!/usr/bin/env python3
import socket, sys, json, hashlib, time
port=int(sys.argv[1]); out=sys.argv[2]
def run(raw,timeout=10):
    s=socket.create_connection(("127.0.0.1",port),timeout=timeout)
    t0=time.time(); s.sendall(raw); buf=b""; s.settimeout(timeout); closed=False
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
    return {"status":lines[0] if lines else "","headers":[l for l in lines[1:] if l],"body":b.decode("latin1"),"closed":closed,"wall":round(time.time()-t0,1)}
R={}
for name in ("cookies","hopresp","casing","dupresp","expect","status201","nobody204","ct204","s205","s304","srvdate","refresh","locrel","locother","locnopath"):
    R[name]=run(b"GET /p3/"+name.encode()+b" HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["chunkreq"]=run(b"POST /p3/chunkreq HTTP/1.1\r\nHost: example.org\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n5\r\nhello\r\n0\r\n\r\n")
R["expectpost"]=run(b"POST /p3/expect HTTP/1.1\r\nHost: example.org\r\nContent-Length: 3\r\nExpect: 100-continue\r\nConnection: close\r\n\r\nabc")
R["expectchunk"]=run(b"POST /p3/chunkreq HTTP/1.1\r\nHost: example.org\r\nTransfer-Encoding: chunked\r\nExpect: 100-continue\r\nConnection: close\r\n\r\n5\r\nhello\r\n0\r\n\r\n")
R["head204"]=run(b"HEAD /p3/ct204 HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
json.dump(R,open(out,"w"),indent=1)
for k,v in R.items(): print(k,v["status"],"hdrs",len(v["headers"]),"body",repr(v["body"][:40]))
