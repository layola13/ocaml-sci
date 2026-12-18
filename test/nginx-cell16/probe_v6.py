#!/usr/bin/env python3
# Segment V counterexample probe: full-body hashes + keep-alive + odd forms.
# Usage: probe_v6.py <port> <out.json>
import socket, sys, json, hashlib, re
port=int(sys.argv[1]); out=sys.argv[2]
def raw(data, wait=4.0):
    s=socket.create_connection(("127.0.0.1",port),timeout=5); s.settimeout(wait)
    try: s.sendall(data)
    except OSError: pass
    buf=b""; closed=False; timed=False
    try:
        while len(buf)<2000000:
            c=s.recv(65536)
            if not c: closed=True; break
            buf+=c
            if b"\r\n\r\n" in buf:
                h,b=buf.split(b"\r\n\r\n",1)
                cl=None; chunked=False
                for line in h.split(b"\r\n")[1:]:
                    if line.lower().startswith(b"content-length:"):
                        try: cl=int(line.split(b":",1)[1].strip())
                        except Exception: cl=None
                    if line.lower().startswith(b"transfer-encoding:") and b"chunked" in line.lower(): chunked=True
                if cl is not None and len(b)>=cl: break
                if chunked and b.endswith(b"0\r\n\r\n"): break
    except socket.timeout: timed=True
    except OSError: closed=True
    try: s.close()
    except OSError: pass
    return buf,closed,timed
def dechunk(b):
    out=b""; i=0
    while True:
        j=b.find(b"\r\n",i)
        if j<0: break
        try: n=int(b[i:j].strip(),16)
        except Exception: break
        if n==0: break
        out+=b[j+2:j+2+n]; i=j+2+n+2
    return out
def summ(name, data):
    buf,closed,timed=raw(data)
    head=buf.split(b"\r\n\r\n",1)[0] if b"\r\n\r\n" in buf else b""
    lines=head.split(b"\r\n")
    code=None
    if lines:
        p=lines[0].split(b" ")
        if len(p)>=2:
            try: code=int(p[1])
            except Exception: pass
    hdrs={}
    for line in lines[1:]:
        if b":" in line:
            k,v=line.split(b":",1); hdrs[k.strip().lower().decode()]=v.strip().decode()
    body=buf.split(b"\r\n\r\n",1)[1] if b"\r\n\r\n" in buf else b""
    if hdrs.get("transfer-encoding","").lower()=="chunked": body=dechunk(body)
    # normalize boundary digits for hashing
    nb=re.sub(rb"boundary=[0-9]+",b"boundary=B",body)
    nb=re.sub(rb"--[0-9]{20}",b"--B",nb)
    return {"case":name,"code":code,"cl":hdrs.get("content-length"),"te":hdrs.get("transfer-encoding"),
            "ct":re.sub(r"boundary=\S+","boundary=B",hdrs.get("content-type","")),
            "cr":hdrs.get("content-range"),"blen":len(body),"bhash":hashlib.md5(nb).hexdigest()[:12],
            "closed":closed,"timeout":timed}
H=b"Host: x\r\n"
def R(rng,path=b"/big.txt",extra=b"",method=b"GET"):
    return method+b" "+path+b" HTTP/1.1\r\n"+H+b"Range: "+rng+b"\r\n"+extra+b"\r\n"
cases=[
 ("semicolon",R(b"bytes=0-9;20-29")),
 ("fullbody_two",R(b"bytes=0-499,1000-1499")),
 ("fullbody_overlap",R(b"bytes=0-999,500-1499")),
 ("fullbody_suf",R(b"bytes=-500,0-499")),
 ("query_multi",R(b"bytes=0-9,20-29",path=b"/big.txt?x=1")),
 ("index_multi",R(b"bytes=0-3,5-9",path=b"/index.html")),
 ("ifmatch_fail_multi",R(b"bytes=0-9,20-29",extra=b'If-Match: "deadbeef-0"\r\n')),
 ("ims_future_multi",R(b"bytes=0-9,20-29",extra=b"If-Modified-Since: Wed, 01 Jan 2031 00:00:00 GMT\r\n")),
 ("iums_past_multi",R(b"bytes=0-9,20-29",extra=b"If-Unmodified-Since: Wed, 01 Jan 2020 00:00:00 GMT\r\n")),
 ("head_fullbody",R(b"bytes=0-499,1000-1499",method=b"HEAD")),
 ("range_on_slash",R(b"bytes=0-9,20-29",path=b"/sub/")),
 ("huge_multi_chunked",R(b"bytes=0-9000000,10000000-19000000",path=b"/huge.bin")),
 ("single_huge",R(b"bytes=0-9000000",path=b"/huge.bin")),
 ("multi_1000",R(b"bytes="+b",".join(str(i*5).encode()+b"-"+str(i*5+1).encode() for i in range(1000)))),
 ("crlf_in_range",b"GET /big.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=0-9,\r\n 20-29\r\n\r\n"),
 ("range_empty_val",b"GET /big.txt HTTP/1.1\r\nHost: x\r\nRange:\r\n\r\n"),
 ("range_space_val",b"GET /big.txt HTTP/1.1\r\nHost: x\r\nRange: \r\n\r\n"),
]
res=[summ(n,d) for n,d in cases]
# keep-alive: two requests on one connection, multipart first
s=socket.create_connection(("127.0.0.1",port),timeout=5); s.settimeout(4)
s.sendall(b"GET /big.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=0-9,20-29\r\n\r\n")
buf=b""
try:
    while b"\r\n\r\n" not in buf or len(buf)<500:
        c=s.recv(65536)
        if not c: break
        buf+=c
        if b"\r\n\r\n" in buf:
            h,b=buf.split(b"\r\n\r\n",1)
            m=re.search(rb"Content-Length: (\d+)",h,re.I)
            if m and len(b)>=int(m.group(1)): break
except Exception: pass
first_len=len(buf)
s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\n\r\n")
buf2=b""
try:
    while len(buf2)<4096:
        c=s.recv(4096)
        if not c: break
        buf2+=c
        if b"\r\n\r\n" in buf2 and len(buf2)>100: break
except Exception: pass
s.close()
res.append({"case":"keepalive_after_multi","code":200 if buf2.startswith(b"HTTP/1.1 200") else None,
            "cl":None,"te":None,"ct":"","cr":None,"blen":len(buf2),
            "bhash":hashlib.md5(buf2.split(b"\r\n\r\n",1)[1] if b"\r\n\r\n" in buf2 else b"").hexdigest()[:12],
            "closed":False,"timeout":False})
json.dump(res,open(out,"w"),indent=1)
for r in res: print(r["case"],r["code"],"cl=",r["cl"],"te=",r["te"],"blen=",r["blen"],"hash=",r["bhash"])
