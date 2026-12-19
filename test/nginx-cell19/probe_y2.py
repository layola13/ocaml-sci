#!/usr/bin/env python3
import socket, sys, json, datetime
port=int(sys.argv[1]); out=sys.argv[2]
def req(hdrs):
    s=socket.create_connection(("127.0.0.1",port),timeout=5)
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1\r\n"+hdrs+b"Connection: close\r\n\r\n")
    buf=b""
    try:
        while True:
            d=s.recv(16384)
            if not d: break
            buf+=d
    except OSError: pass
    s.close()
    return buf.split(b"\r\n",1)[0].decode("latin1")
base=req(b"")
s=socket.create_connection(("127.0.0.1",port),timeout=5); s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"); buf=b""
while True:
    d=s.recv(16384)
    if not d: break
    buf+=d
lm=[l.split(":",1)[1].strip() for l in buf.split(b"\r\n\r\n")[0].decode().split("\r\n") if l.lower().startswith("last-modified")][0]
dt=datetime.datetime.strptime(lm,"%a, %d %b %Y %H:%M:%S GMT")
R={}
def C(n,h): R[n]=req(h)
C("ims_850_69",("If-Modified-Since: "+dt.strftime("%A, %d-%b-69 %H:%M:%S GMT")+"\r\n").encode())
C("ims_850_00",("If-Modified-Since: "+dt.strftime("%A, %d-%b-00 %H:%M:%S GMT")+"\r\n").encode())
C("iums_850_69",("If-Unmodified-Since: "+dt.strftime("%A, %d-%b-69 %H:%M:%S GMT")+"\r\n").encode())
C("ims_asc_day8",("If-Modified-Since: "+dt.strftime("%a %b  8 %H:%M:%S %Y")+"\r\n").encode())
C("ims_asc_day08",("If-Modified-Since: "+dt.strftime("%a %b 08 %H:%M:%S %Y")+"\r\n").encode())
C("ims_850_utc",("If-Modified-Since: "+dt.strftime("%A, %d-%b-%y %H:%M:%S UTC")+"\r\n").encode())
C("ims_imf_nogmt",("If-Modified-Since: "+dt.strftime("%a, %d %b %Y %H:%M:%S")+"\r\n").encode())
C("ims_imf_utc",("If-Modified-Since: "+dt.strftime("%a, %d %b %Y %H:%M:%S UTC")+"\r\n").encode())
C("ims_850_badmon",("If-Modified-Since: "+dt.strftime("%A, %d-Xxx-%y %H:%M:%S GMT")+"\r\n").encode())
C("ims_850_day32",("If-Modified-Since: "+dt.strftime("%A, 32-%b-%y %H:%M:%S GMT")+"\r\n").encode())
C("ims_asc_h24",("If-Modified-Since: "+dt.strftime("%a %b %e 24:00:00 %Y")+"\r\n").encode())
C("ims_850_1digday",("If-Modified-Since: "+dt.strftime("%A, 8-%b-%y %H:%M:%S GMT")+"\r\n").encode())
C("ims_850_lowerday",("If-Modified-Since: "+dt.strftime("%A, %d-%b-%y %H:%M:%S GMT").lower()+"\r\n").encode())
C("ims_asc_lower",("If-Modified-Since: "+dt.strftime("%a %b %e %H:%M:%S %Y").lower()+"\r\n").encode())
C("ifrange_asc_past",("If-Range: "+dt.strftime("%a %b %e %H:%M:%S 2020")+"\r\nRange: bytes=0-2\r\n").encode())
json.dump(R,open(out,"w"),indent=1)
for k,v in R.items(): print(k,v)
