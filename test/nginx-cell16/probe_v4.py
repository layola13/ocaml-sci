import socket, json
def raw(data):
    s=socket.create_connection(("127.0.0.1",18093),timeout=5); s.settimeout(3)
    s.sendall(data); buf=b""
    try:
        while len(buf)<262144:
            c=s.recv(16384)
            if not c: break
            buf+=c
            if b"\r\n\r\n" in buf:
                h,b=buf.split(b"\r\n\r\n",1)
                cl=None
                for line in h.split(b"\r\n")[1:]:
                    if line.lower().startswith(b"content-length:"):
                        try: cl=int(line.split(b":",1)[1].strip())
                        except Exception: cl=None
                if cl is not None and len(b)>=cl: break
    except Exception: pass
    s.close(); return buf
def summ(name, rng):
    data=b"GET /big.txt HTTP/1.1\r\nHost: x\r\nRange: "+rng+b"\r\n\r\n"
    buf=raw(data)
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
    nparts = body.count(b"Content-Range:") if b"multipart" in (hdrs.get("content-type","").encode()) else 0
    return {"case":name,"range":rng.decode(),"code":code,"cr":hdrs.get("content-range"),"ct":hdrs.get("content-type"),"cl":hdrs.get("content-length"),"parts":nparts}
cases=[
 ("ov_notwhole",b"bytes=0-3000,2000-4000"),
 ("touch1_whole",b"bytes=0-3000,3000-4999"),
 ("adjacent_whole2",b"bytes=0-4998,4999-4999"),
 ("ov_miss_last",b"bytes=0-3000,2000-4998"),
 ("ov_whole_shuffled",b"bytes=2000-4999,0-3000"),
 ("ov_whole_b",b"bytes=0-100,50-4999"),
 ("ov_whole_c",b"bytes=1-4999,0-100"),
 ("ov_chain3",b"bytes=0-1000,500-2000,1500-4999"),
 ("ov_gap1",b"bytes=0-1000,1001-4999"),
 ("ov_exact_touch",b"bytes=0-1000,1000-4999"),
 ("ov_small_notwhole",b"bytes=0-99,50-149"),
 ("ov_whole_rev_order",b"bytes=2500-4999,0-2600"),
 ("dup_whole_halves",b"bytes=0-2499,0-2499,2500-4999"),
 ("whole_via_3_adjacent",b"bytes=0-999,1000-2999,3000-4999"),
 ("whole_via_3_ov",b"bytes=0-1000,999-2999,3000-4999"),
 ("start_not_zero_ov",b"bytes=100-3000,2000-4999"),
 ("end_not_last_ov",b"bytes=0-3000,2000-4900"),
 ("ov_whole_d",b"bytes=0-4999,2500-4999"),
 ("contained",b"bytes=0-4999,100-200"),
 ("contained2",b"bytes=100-200,0-4999"),
]
res=[summ(n,r) for n,r in cases]
for r in res: print(r["case"],repr(r["range"][:40]),r["code"],"parts=",r["parts"],"cl=",r["cl"])
json.dump(res,open("v4_ours.json","w"),indent=1)
