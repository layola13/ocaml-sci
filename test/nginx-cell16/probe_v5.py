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
def summ(name, data):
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
    return {"case":name,"code":code,"cr":hdrs.get("content-range"),"ct":hdrs.get("content-type"),"cl":hdrs.get("content-length"),"blen":len(body)}
def R(rng, path=b"/big.txt", extra=b"", method=b"GET"):
    return method+b" "+path+b" HTTP/1.1\r\nHost: x\r\nRange: "+rng+b"\r\n"+extra+b"\r\n"
cases=[
 ("sum_eq_len_ov", R(b"bytes=0-2999,2000-3999")),
 ("sum_over_dup", R(b"bytes=0-3999,0-3999")),
 ("sum_over_triple", R(b"bytes=0-2000,0-2000,0-2000")),
 ("sum_eq_len_adj", R(b"bytes=0-1999,2000-4999")),
 ("zero_abc", R(b"bytes=abc", path=b"/zero.txt")),
 ("zero_unsat", R(b"bytes=99999-", path=b"/zero.txt")),
 ("zero_rev", R(b"bytes=50-20", path=b"/zero.txt")),
 ("ifrange_mismatch_invalid", R(b"bytes=abc", extra=b'If-Range: "deadbeef-0"\r\n')),
 ("ifrange_mismatch_unsatmulti", R(b"bytes=99999-,88888-", extra=b'If-Range: "deadbeef-0"\r\n')),
 ("ifrange_match_invalid", None),
 ("head_unsat", R(b"bytes=99999-", method=b"HEAD")),
 ("head_invalid", R(b"bytes=abc", method=b"HEAD")),
 ("head_sum_over", R(b"bytes=0-3999,0-3999", method=b"HEAD")),
 ("get_sum_over_body", R(b"bytes=0-3999,0-3999")),
 ("range_twice_hdr", b"GET /big.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=0-9\r\nRange: bytes=20-29\r\n\r\n"),
 ("suf_then_open", R(b"bytes=-10,4995-")),
 ("open_then_suf", R(b"bytes=4995-,-10")),
 ("elem_5dash_space_comma", R(b"bytes=5- ,0-9")),
 ("unit_bytesx", R(b"bytesx=0-9")),
 ("unit_byte", R(b"byte=0-9")),
 ("eq_only", R(b"=")),
 ("bytes_eq_eq", R(b"bytes==0-9")),
 ("dash_in_end", R(b"bytes=0-9-10")),
 ("suf_huge_ok", R(b"bytes=-9223372036854775807")),
 ("suf_ovf", R(b"bytes=-9223372036854775808")),
 ("start_ovf_zeros", R(b"bytes=0009223372036854775808-9")),
]
buf0=raw(b"GET /big.txt HTTP/1.1\r\nHost: x\r\n\r\n")
etag=None
for line in buf0.split(b"\r\n\r\n",1)[0].split(b"\r\n")[1:]:
    if line.lower().startswith(b"etag:"): etag=line.split(b":",1)[1].strip()
cases=[(n,(R(b"bytes=abc", extra=b"If-Range: "+etag+b"\r\n") if d is None else d)) for n,d in cases]
res=[summ(n,d) for n,d in cases]
for r in res: print(r["case"],r["code"],"cr=",r["cr"],"ct=",(r["ct"] or "")[:44],"cl=",r["cl"],"blen=",r["blen"])
json.dump(res,open("v5_ours.json","w"),indent=1)
