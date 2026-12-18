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
def summ(name, rng, method=b"GET", path=b"/big.txt"):
    data=method+b" "+path+b" HTTP/1.1\r\nHost: x\r\nRange: "+rng+b"\r\n\r\n"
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
    return {"case":name,"range":rng.decode(),"code":code,"cr":hdrs.get("content-range"),"ct":hdrs.get("content-type"),"cl":hdrs.get("content-length"),"blen":len(body)}
cases=[
 ("comma_space_end",b"bytes=0-9, "),("only_space",b"bytes= "),("spaces_only",b"bytes=   "),
 ("ovf_start_max",b"bytes=9223372036854775807-9223372036854775807"),
 ("ovf_start_over",b"bytes=9223372036854775808-9223372036854775809"),
 ("ovf_end_max",b"bytes=0-9223372036854775807"),
 ("ovf_end_over",b"bytes=0-9223372036854775808"),
 ("lead_zeros_many",b"bytes=0000000000000000000005-0000000000000000000009"),
 ("together_whole",b"bytes=0-2499,2500-4999"),
 ("whole_plus_unsat",b"bytes=0-,99999-"),
 ("whole_exact_plus_unsat",b"bytes=0-4999,99999-"),
 ("whole_second",b"bytes=0-9,0-4999"),
 ("suf_whole_multi",b"bytes=-5000,0-9"),
 ("suf_whole_multi2",b"bytes=-5001,0-9"),
 ("two_halves_rev",b"bytes=2500-4999,0-2499"),
 ("overlap_whole_union",b"bytes=0-3000,2000-4999"),
 ("space_tab_mix",b"bytes=0-9, \t20-29"),
 ("dash_space_end",b"bytes=5- "),
 ("suf_space",b"bytes=- 5"),
 ("start_space_dash_space",b"bytes= 5 - 9 "),
 ("elem_just_dash_space",b"bytes=0-9, - ,20-29"),
 ("huge_digits_zeros_val",b"bytes=0000000000000000000000000000000000000000000000005-9"),
 ("end_eq_start",b"bytes=5-5"),
 ("multi_same_whole_thrice",b"bytes=0-,0-,0-"),
 ("range_300",b"bytes="+b",".join(b"0-1" for _ in range(300))),
]
res=[summ(n,r) for n,r in cases]
for r in res: print(r["case"],repr(r["range"][:44]),r["code"],"cr=",r["cr"],"ct=",(r["ct"] or "")[:44],"cl=",r["cl"])
json.dump(res,open("v3_ours.json","w"),indent=1)
