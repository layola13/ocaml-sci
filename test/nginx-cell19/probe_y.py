#!/usr/bin/env python3
# Segment Y: HTTP-date formats (RFC850/asctime) in IMS/IUS/If-Range.
import socket, sys, json
port=int(sys.argv[1]); out=sys.argv[2]
def req(method,path,hdrs=b""):
    s=socket.create_connection(("127.0.0.1",port),timeout=5)
    s.sendall(method+b" "+path+b" HTTP/1.1\r\nHost: 127.0.0.1\r\n"+hdrs+b"Connection: close\r\n\r\n")
    buf=b""
    try:
        while True:
            d=s.recv(16384)
            if not d: break
            buf+=d
    except OSError: pass
    s.close()
    head=buf.split(b"\r\n\r\n",1)[0].decode("latin1")
    lines=head.split("\r\n")
    hd={}
    for l in lines[1:]:
        if ":" in l:
            k,v=l.split(":",1); hd[k.strip().lower()]=v.strip()
    return {"status":lines[0],"headers":hd,"body_len":len(buf.split(b"\r\n\r\n",1)[1]) if b"\r\n\r\n" in buf else 0}
base=req(b"GET",b"/hello.txt")
lm=base["headers"].get("last-modified","")
etag=base["headers"].get("etag","")
print("base",base["status"],"lm",lm,"etag",etag)
# lm like "Fri, 18 Dec 2026 09:55:06 GMT" -> derive other formats
import datetime
dt=datetime.datetime.strptime(lm,"%a, %d %b %Y %H:%M:%S GMT")
rfc850=dt.strftime("%A, %d-%b-%y %H:%M:%S GMT")
asctime=dt.strftime("%a %b %e %H:%M:%S %Y")
past=datetime.datetime(2020,1,1)
past850=past.strftime("%A, %d-%b-%y %H:%M:%S GMT")
pastasc=past.strftime("%a %b %e %H:%M:%S %Y")
fut=datetime.datetime(2031,1,1)
fut850=fut.strftime("%A, %d-%b-%y %H:%M:%S GMT")
futasc=fut.strftime("%a %b %e %H:%M:%S %Y")
R={}
def C(name,hdrs): R[name]=req(b"GET",b"/hello.txt",hdrs)
C("ims_imf_exact",("If-Modified-Since: "+lm+"\r\n").encode())
C("ims_850_exact",("If-Modified-Since: "+rfc850+"\r\n").encode())
C("ims_asc_exact",("If-Modified-Since: "+asctime+"\r\n").encode())
C("ims_850_past",("If-Modified-Since: "+past850+"\r\n").encode())
C("ims_asc_past",("If-Modified-Since: "+pastasc+"\r\n").encode())
C("ims_850_fut",("If-Modified-Since: "+fut850+"\r\n").encode())
C("ims_asc_fut",("If-Modified-Since: "+futasc+"\r\n").encode())
C("iums_850_past",("If-Unmodified-Since: "+past850+"\r\n").encode())
C("iums_asc_past",("If-Unmodified-Since: "+pastasc+"\r\n").encode())
C("iums_850_exact",("If-Unmodified-Since: "+rfc850+"\r\n").encode())
C("iums_asc_exact",("If-Unmodified-Since: "+asctime+"\r\n").encode())
C("ifrange_850",("If-Range: "+rfc850+"\r\nRange: bytes=0-2\r\n").encode())
C("ifrange_asc",("If-Range: "+asctime+"\r\nRange: bytes=0-2\r\n").encode())
C("ifrange_850_past",("If-Range: "+past850+"\r\nRange: bytes=0-2\r\n").encode())
C("ims_850_wrongday",("If-Modified-Since: "+dt.strftime("%A, %d-%b-%y %H:%M:%S GMT").replace("day","day",1)+"\r\n").encode())
C("ims_850_shortday",("If-Modified-Since: "+dt.strftime("%a, %d-%b-%y %H:%M:%S GMT")+"\r\n").encode())
C("ims_asc_2sp",("If-Modified-Since: "+dt.strftime("%a %b  %d %H:%M:%S %Y")+"\r\n").encode())
C("ims_850_99",("If-Modified-Since: "+dt.strftime("%A, %d-%b-99 %H:%M:%S GMT")+"\r\n").encode())
C("ims_850_70",("If-Modified-Since: "+dt.strftime("%A, %d-%b-70 %H:%M:%S GMT")+"\r\n").encode())
C("ims_850_nogmt",("If-Modified-Since: "+dt.strftime("%A, %d-%b-%y %H:%M:%S")+"\r\n").encode())
C("ims_asc_gmt",("If-Modified-Since: "+asctime+" GMT\r\n").encode())
C("ims_imf_lower",("If-Modified-Since: "+lm.lower()+"\r\n").encode())
json.dump(R,open(out,"w"),indent=1)
for k,v in R.items(): print(k,v["status"])
