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
    return {"status":hl[0] if hl else "","headers":{k:hdrs.get(k) for k in ("etag","last-modified","content-length","content-range") if k in hdrs},"body_len":len(body),"body":body.decode('latin1')}
res={}
base=req("GET","/hello.txt"); res["plain_get"]=base
lm=base["headers"].get("last-modified"); et=base["headers"].get("etag")
FUT="Wed, 01 Jan 2031 00:00:00 GMT"; PAST="Wed, 01 Jan 2020 00:00:00 GMT"
res["ims_future"]=req("GET","/hello.txt",{"If-Modified-Since":FUT})
res["ims_past"]=req("GET","/hello.txt",{"If-Modified-Since":PAST})
if lm: res["ims_exact"]=req("GET","/hello.txt",{"If-Modified-Since":lm})
res["ims_invalid"]=req("GET","/hello.txt",{"If-Modified-Since":"not-a-date"})
res["inm_star"]=req("GET","/hello.txt",{"If-None-Match":"*"})
if et:
    res["inm_match"]=req("GET","/hello.txt",{"If-None-Match":et})
    res["inm_weak"]=req("GET","/hello.txt",{"If-None-Match":"W/"+et})
    res["inm_list"]=req("GET","/hello.txt",{"If-None-Match":'"zzz", '+et})
    res["im_match"]=req("GET","/hello.txt",{"If-Match":et})
res["im_star"]=req("GET","/hello.txt",{"If-Match":"*"})
res["inm_nomatch"]=req("GET","/hello.txt",{"If-None-Match":'"deadbeef"'})
res["head_ims_future"]=req("HEAD","/hello.txt",{"If-Modified-Since":FUT})
res["head_inm_star"]=req("HEAD","/hello.txt",{"If-None-Match":"*"})
res["head_im_nomatch"]=req("HEAD","/hello.txt",{"If-Match":'"deadbeef"'})
res["head_iums_past"]=req("HEAD","/hello.txt",{"If-Unmodified-Since":PAST})
res["iums_past"]=req("GET","/hello.txt",{"If-Unmodified-Since":PAST})
res["iums_future"]=req("GET","/hello.txt",{"If-Unmodified-Since":FUT})
res["im_nomatch"]=req("GET","/hello.txt",{"If-Match":'"deadbeef"'})
res["inm_missing_file"]=req("GET","/nope.txt",{"If-None-Match":"*"})
res["ims_missing_file"]=req("GET","/nope.txt",{"If-Modified-Since":FUT})
res["im_missing_file"]=req("GET","/nope.txt",{"If-Match":"*"})
res["inm_precedence"]=req("GET","/hello.txt",{"If-None-Match":'"deadbeef"',"If-Modified-Since":FUT})
res["range_plain"]=req("GET","/hello.txt",{"Range":"bytes=0-2"})
if et:
    res["ifrange_etag_match"]=req("GET","/hello.txt",{"Range":"bytes=0-2","If-Range":et})
    res["ifrange_etag_weak"]=req("GET","/hello.txt",{"Range":"bytes=0-2","If-Range":"W/"+et})
res["ifrange_etag_nomatch"]=req("GET","/hello.txt",{"Range":"bytes=0-2","If-Range":'"deadbeef"'})
if lm: res["ifrange_date_match"]=req("GET","/hello.txt",{"Range":"bytes=0-2","If-Range":lm})
res["ifrange_date_past"]=req("GET","/hello.txt",{"Range":"bytes=0-2","If-Range":PAST})
res["ifrange_date_future"]=req("GET","/hello.txt",{"Range":"bytes=0-2","If-Range":FUT})
res["ifrange_unsat_nomatch"]=req("GET","/hello.txt",{"Range":"bytes=99-100","If-Range":'"deadbeef"'})
if et: res["ifrange_unsat_match"]=req("GET","/hello.txt",{"Range":"bytes=99-100","If-Range":et})
res["ifrange_star"]=req("GET","/hello.txt",{"Range":"bytes=0-2","If-Range":"*"})
res["ifrange_garbage"]=req("GET","/hello.txt",{"Range":"bytes=0-2","If-Range":"garbage"})
if et: res["head_ifrange_nomatch"]=req("HEAD","/hello.txt",{"Range":"bytes=0-2","If-Range":'"deadbeef"'})
res["head_missing_file"]=req("HEAD","/nope.txt")
res["head_plain"]=req("HEAD","/hello.txt")
res["post_inm_star"]=req("POST","/hello.txt",{"If-None-Match":"*"})
json.dump(res,open(OUT,"w"),indent=1)
for k,v in res.items(): print(k, v["status"], v["headers"], "body", v["body_len"])
