import socket, sys, json
PORT=int(sys.argv[1]); OUT=sys.argv[2]
def req(method, path, headers=None):
    s=socket.create_connection(("127.0.0.1",PORT),timeout=5)
    lines=[f"{method} {path} HTTP/1.1","Host: x","Connection: close"]
    for k,v in (headers or {}).items(): lines.append(f"{k}: {v}")
    s.sendall(("\r\n".join(lines)+"\r\n\r\n").encode())
    d=b""
    try:
        while True:
            c=s.recv(8192)
            if not c: break
            d+=c
    except OSError: pass
    s.close()
    head,_,body=d.partition(b"\r\n\r\n")
    hl=head.decode('latin1').split("\r\n")
    hdrs={}
    for h in hl[1:]:
        if ":" in h:
            k,v=h.split(":",1); hdrs[k.strip().lower()]=v.strip()
    return {"status":hl[0] if hl else "","headers":{k:hdrs.get(k) for k in ("etag","last-modified","content-length","date","cache-control") if k in hdrs},"body_len":len(body)}
res={}
base=req("GET","/hello.txt")
res["plain_get"]=base
lm=base["headers"].get("last-modified"); et=base["headers"].get("etag")
res["ims_future"]=req("GET","/hello.txt",{"If-Modified-Since":"Wed, 01 Jan 2031 00:00:00 GMT"})
res["ims_past"]=req("GET","/hello.txt",{"If-Modified-Since":"Wed, 01 Jan 2020 00:00:00 GMT"})
if lm: res["ims_exact"]=req("GET","/hello.txt",{"If-Modified-Since":lm})
res["ims_invalid"]=req("GET","/hello.txt",{"If-Modified-Since":"not-a-date"})
res["inm_star"]=req("GET","/hello.txt",{"If-None-Match":"*"})
if et:
    res["inm_match"]=req("GET","/hello.txt",{"If-None-Match":et})
    res["inm_weak"]=req("GET","/hello.txt",{"If-None-Match":"W/"+et})
res["inm_nomatch"]=req("GET","/hello.txt",{"If-None-Match":'"deadbeef"'})
res["head_ims_future"]=req("HEAD","/hello.txt",{"If-Modified-Since":"Wed, 01 Jan 2031 00:00:00 GMT"})
res["iums_past"]=req("GET","/hello.txt",{"If-Unmodified-Since":"Wed, 01 Jan 2020 00:00:00 GMT"})
res["im_nomatch"]=req("GET","/hello.txt",{"If-Match":'"deadbeef"'})
res["inm_missing_file"]=req("GET","/nope.txt",{"If-None-Match":"*"})
res["ims_missing_file"]=req("GET","/nope.txt",{"If-Modified-Since":"Wed, 01 Jan 2031 00:00:00 GMT"})
json.dump(res,open(OUT,"w"),indent=1)
for k,v in res.items(): print(k, v["status"], v["headers"], "body", v["body_len"])
