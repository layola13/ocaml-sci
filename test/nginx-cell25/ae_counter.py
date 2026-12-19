#!/usr/bin/env python3
import socket, sys, json, time
port=int(sys.argv[1])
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
    body=b
    hd={}
    for l in lines[1:]:
        if ":" in l:
            k,v=l.split(":",1); hd[k.strip().lower()]=v.strip()
    if hd.get("transfer-encoding")=="chunked":
        body=b""; rest=b
        while rest:
            i=rest.find(b"\r\n")
            if i<0: break
            n=int(rest[:i],16)
            if n==0: break
            body+=rest[i+2:i+2+n]; rest=rest[i+2+n+2:]
    return {"status":lines[0],"body":body.decode("latin1"),"wall":round(time.time()-t0,1)}
R={}
R["exact_prefix"]=run(b"GET /p2/ HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["bare_prefix"]=run(b"GET /p2 HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["bare_query"]=run(b"GET /p2?x=1 HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["bare_head"]=run(b"HEAD /p2 HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["similar_no_match"]=run(b"GET /p2x/echo HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["query_strip"]=run(b"GET /p2/echo?a=1&b=2 HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
R["deep_path"]=run(b"GET /p2/a/b/c HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n")
print(json.dumps(R,indent=1))
