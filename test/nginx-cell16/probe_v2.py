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
 ("s_abc",b"bytes=abc"),("s_rev",b"bytes=50-20"),("s_suf0",b"bytes=-0"),
 ("s_empty",b"bytes="),("s_dash",b"bytes=-"),("s_whole_open",b"bytes=0-"),
 ("s_whole_exact",b"bytes=0-4999"),("s_whole_over",b"bytes=0-99999"),
 ("s_space_after_eq",b"bytes= 0-9"),("s_space_before_dash",b"bytes=0 -9"),
 ("s_space_after_dash",b"bytes=0- 9"),("s_lead_zero",b"bytes=007-009"),
 ("s_huge",b"bytes=99999999999999999999999-999999999999999999999999"),
 ("s_huge_end",b"bytes=0-99999999999999999999999"),
 ("s_nodash_elem",b"bytes=0-9,20"),("s_dash_elem",b"bytes=0-9,-"),
 ("s_tab_comma",b"bytes=0-9,\t20-29"),("s_spaces_elem",b"bytes=0-9,  20-29"),
 ("s_space_end",b"bytes=0-9 "),("s_multi_space_mid",b"bytes=0-9 ,20-29"),
 ("s_plus",b"bytes=+5-9"),("s_dot",b"bytes=5.5-9"),("s_two_dash",b"bytes=5--9"),
 ("s_dash_dash",b"bytes=--5"),("s_suf_huge",b"bytes=-99999999999999999999999"),
 ("s_elem_space_only",b"bytes=0-9, ,20-29"),("s_leading_comma",b"bytes=,0-9"),
 ("s_unit_upper",b"BYTES=0-9"),("s_eq_space",b"bytes=0-9,20-29 "),
 ("s_empty_file_range",b"bytes=0-9"),("s_last_byte",b"bytes=4999-4999"),
 ("s_at_eof",b"bytes=5000-5000"),("s_suf_exact",b"bytes=-5000"),
 ("s_suf_over",b"bytes=-5001"),("s_whole_multi_exact",b"bytes=0-4999,0-9"),
 ("s_two_whole",b"bytes=0-,0-"),("s_rev_and_good",b"bytes=50-20,100-109"),
 ("s_unsat_and_rev",b"bytes=99999-,50-20"),("s_60_ranges",b"bytes="+b",".join(str(i*80).encode()+b"-"+str(i*80+9).encode() for i in range(60))),
]
res=[summ(n,r) for n,r in cases]
res.append(summ("s_emptyfile",b"bytes=0-9",path=b"/empty/x.txt"))
for r in res: print(r["case"],repr(r["range"][:40]),r["code"],"cr=",r["cr"],"ct=",(r["ct"] or "")[:40],"cl=",r["cl"])
json.dump(res,open("v2_ours.json","w"),indent=1)
