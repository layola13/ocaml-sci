import socket,sys,json
PORT=int(sys.argv[1]); OUT=sys.argv[2]
def req(method,path,hdrs=None,conn=None):
    s=conn or socket.create_connection(("127.0.0.1",PORT),timeout=5)
    lines=[f"{method} {path} HTTP/1.1","Host: x","Connection: close" if conn is None else "Connection: keep-alive"]
    for k,v in (hdrs or {}).items(): lines.append(f"{k}: {v}")
    s.sendall(("\r\n".join(lines)+"\r\n\r\n").encode())
    buf=b""
    while b"\r\n\r\n" not in buf:
        d=s.recv(4096)
        if not d: break
        buf+=d
    head,_,rest=buf.partition(b"\r\n\r\n")
    hs={}
    for ln in head.decode('latin1').split("\r\n")[1:]:
        if ":" in ln:
            k,v=ln.split(":",1); hs[k.strip().lower()]=v.strip()
    cl=int(hs.get("content-length","0")) if method!="HEAD" else 0
    body=rest
    while len(body)<cl:
        d=s.recv(4096)
        if not d: break
        body+=d
    if conn is None: s.close()
    return head.decode('latin1').split("\r\n")[0],hs,body[:cl],s
res={}
st,hs,body,_=req("GET","/hello.txt"); etag=hs.get("etag"); lm=hs.get("last-modified")
res["base"]=(st,etag,lm)
cases=[
 ("inm_list_match","GET",{"If-None-Match":f'"zzz", {etag}'}),
 ("inm_list_nomatch","GET",{"If-None-Match":'"zzz", "yyy"'}),
 ("inm_spaces","GET",{"If-None-Match":f'  {etag}  '}),
 ("im_match","GET",{"If-Match":etag}),
 ("im_star","GET",{"If-Match":"*"}),
 ("im_weak","GET",{"If-Match":f'W/{etag}'}),
 ("iums_future","GET",{"If-Unmodified-Since":"Wed, 01 Jan 2031 00:00:00 GMT"}),
 ("inm_nomatch_ims_future","GET",{"If-None-Match":'"zzz"',"If-Modified-Since":"Wed, 01 Jan 2031 00:00:00 GMT"}),
 ("im_match_inm_match","GET",{"If-Match":etag,"If-None-Match":etag}),
 ("ims_range","GET",{"If-Modified-Since":"Wed, 01 Jan 2031 00:00:00 GMT","Range":"bytes=0-2"}),
 ("inm_range_nomatch","GET",{"If-None-Match":'"zzz"',"Range":"bytes=0-2"}),
 ("ims_rfc850","GET",{"If-Modified-Since":"Wednesday, 01-Jan-31 00:00:00 GMT"}),
 ("ims_asctime","GET",{"If-Modified-Since":"Wed Jan  1 00:00:00 2031"}),
 ("range_etag_present","GET",{"Range":"bytes=0-2"}),
 ("range416_etag","GET",{"Range":"bytes=99-100"}),
 ("post_inm","POST",{"If-None-Match":"*"}),
]
for name,m,h in cases:
    st,hs,body,_=req(m,"/hello.txt",h)
    res[name]=(st,sorted(hs.keys()),len(body))
    print(name,st,sorted(hs.keys()),len(body))
# keepalive after 304
s=socket.create_connection(("127.0.0.1",PORT),timeout=5)
st1,hs1,b1,_=req("GET","/hello.txt",{"If-None-Match":etag},conn=s)
st2,hs2,b2,_=req("GET","/hello.txt",None,conn=s)
s.close()
res["keepalive_304"]=(st1,st2,len(b2)); print("keepalive_304",st1,st2,len(b2))
json.dump(res,open(OUT,"w"),indent=1)
