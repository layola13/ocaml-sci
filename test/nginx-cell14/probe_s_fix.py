import socket,sys,json
PORT=int(sys.argv[1]); OUT=sys.argv[2]
def raw_req(s,method,path,hdrs,close):
    lines=[f"{method} {path} HTTP/1.1","Host: x","Connection: close" if close else "Connection: keep-alive"]
    for k,v in (hdrs or {}).items(): lines.append(f"{k}: {v}")
    s.sendall(("\r\n".join(lines)+"\r\n\r\n").encode())
def read_resp(s,method):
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
    cl=int(hs.get("content-length","0"))
    body=rest
    if method!="HEAD":
        while len(body)<cl:
            d=s.recv(4096)
            if not d: break
            body+=d
    return head.decode('latin1').split("\r\n")[0],hs,body[:cl] if method!="HEAD" else body,rest
def req(method,path,hdrs=None):
    s=socket.create_connection(("127.0.0.1",PORT),timeout=5)
    raw_req(s,method,path,hdrs,True)
    st,hs,body,_=read_resp(s,method); s.close()
    return st,hs,body
res={}
st,hs,body=req("GET","/hello.txt"); etag=hs.get("etag"); lm=hs.get("last-modified")
res["base"]=(st,etag,lm)
cases=[
 ("head_412_im","HEAD",{"If-Match":'"zzz"'}),
 ("head_412_iums","HEAD",{"If-Unmodified-Since":"Wed, 01 Jan 2020 00:00:00 GMT"}),
 ("head_404","HEAD",None),
 ("get_412","GET",{"If-Match":'"zzz"'}),
 ("ifrange_etag_match","GET",{"Range":"bytes=0-2","If-Range":etag}),
 ("ifrange_etag_mismatch","GET",{"Range":"bytes=0-2","If-Range":'"zzz"'}),
 ("ifrange_weak","GET",{"Range":"bytes=0-2","If-Range":f"W/{etag}"}),
 ("ifrange_date_match","GET",{"Range":"bytes=0-2","If-Range":lm}),
 ("ifrange_date_old","GET",{"Range":"bytes=0-2","If-Range":"Wed, 01 Jan 2020 00:00:00 GMT"}),
 ("ifrange_unsat_mismatch","GET",{"Range":"bytes=99-100","If-Range":'"zzz"'}),
 ("ifrange_unsat_match","GET",{"Range":"bytes=99-100","If-Range":etag}),
 ("ifrange_garbage","GET",{"Range":"bytes=0-2","If-Range":"garbage"}),
 ("ifrange_no_range","GET",{"If-Range":'"zzz"'}),
 ("head_range_ifrange_mismatch","HEAD",{"Range":"bytes=0-2","If-Range":'"zzz"'}),
]
for name,m,h in cases:
    path="/hello.txt" if name!="head_404" else "/nope.txt"
    st,hs,body=req(m,path,h)
    res[name]=(st,hs.get("content-length"),len(body),hs.get("content-range"))
    print(name,st,"cl=",hs.get("content-length"),"body=",len(body),"cr=",hs.get("content-range"))
# keepalive integrity: HEAD 412 then GET on same connection
s=socket.create_connection(("127.0.0.1",PORT),timeout=5)
raw_req(s,"HEAD","/hello.txt",{"If-Match":'"zzz"'},False)
st1,hs1,b1,rest1=read_resp(s,"HEAD")
raw_req(s,"GET","/hello.txt",None,True)
st2,hs2,b2,_=read_resp(s,"GET")
s.close()
res["keepalive_head412"]=(st1,st2,len(b2)); print("keepalive_head412",st1,st2,len(b2))
json.dump(res,open(OUT,"w"),indent=1)
