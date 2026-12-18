#!/usr/bin/env python3
# Segment V probe: multi-range multipart/byteranges.
# Usage: probe_v.py <port> <out.json>
import socket, sys, json, re

port = int(sys.argv[1]); out = sys.argv[2]

def raw(data, wait=3.0):
    s = socket.create_connection(("127.0.0.1", port), timeout=5)
    s.settimeout(wait)
    try: s.sendall(data)
    except OSError: pass
    buf = b""; closed=False; timed=False
    try:
        while len(buf) < 262144:
            chunk = s.recv(16384)
            if not chunk: closed=True; break
            buf += chunk
            if b"\r\n\r\n" in buf:
                head, body = buf.split(b"\r\n\r\n",1)
                cl=None
                for line in head.split(b"\r\n")[1:]:
                    if line.lower().startswith(b"content-length:"):
                        try: cl=int(line.split(b":",1)[1].strip())
                        except Exception: cl=None
                if cl is not None and len(body)>=cl: break
    except socket.timeout: timed=True
    except OSError: closed=True
    try: s.close()
    except OSError: pass
    return buf, closed, timed

def summarize(name, data):
    buf, closed, timed = raw(data)
    head = buf.split(b"\r\n\r\n",1)[0] if b"\r\n\r\n" in buf else buf[:200]
    lines = head.split(b"\r\n") if head else []
    status = lines[0].decode("latin1") if lines else ""
    hdrs = {}
    order = []
    for line in lines[1:]:
        if b":" in line:
            k,v = line.split(b":",1)
            k=k.strip().lower().decode("latin1"); v=v.strip().decode("latin1")
            hdrs[k]=v; order.append(k)
    body = buf.split(b"\r\n\r\n",1)[1] if b"\r\n\r\n" in buf else b""
    code=None
    p=status.split(" ")
    if len(p)>=2:
        try: code=int(p[1])
        except Exception: pass
    ct = hdrs.get("content-type","")
    parts=None; boundary=None
    m = re.search(r"boundary=([^\s;]+)", ct)
    if m:
        boundary = m.group(1)
        bnd = boundary.encode()
        segs = body.split(b"--"+bnd)
        parts=[]
        for seg in segs[1:]:
            if seg.startswith(b"--"):
                parts.append({"end":True, "tail": seg[:20].decode("latin1")})
                continue
            seg2 = seg[2:] if seg.startswith(b"\r\n") else seg
            if b"\r\n\r\n" in seg2:
                ph, pb = seg2.split(b"\r\n\r\n",1)
                phdrs={}
                porder=[]
                for line in ph.split(b"\r\n"):
                    if b":" in line:
                        k,v=line.split(b":",1)
                        k=k.strip().lower().decode("latin1"); v=v.strip().decode("latin1")
                        phdrs[k]=v; porder.append(k)
                # strip trailing CRLF belonging to delimiter
                pb2 = pb[:-2] if pb.endswith(b"\r\n") else pb
                parts.append({"hdrs":phdrs,"order":porder,"body_len":len(pb2),
                              "body_head":pb2[:40].decode("latin1"),"body_tail":pb2[-20:].decode("latin1")})
            else:
                parts.append({"raw":seg2[:80].decode("latin1")})
    return {"case":name,"code":code,"status_line":status,"hdr_order":order,
            "content_type":ct,"content_length":hdrs.get("content-length"),
            "content_range":hdrs.get("content-range"),"etag":hdrs.get("etag"),
            "accept_ranges":hdrs.get("accept-ranges"),"connection":hdrs.get("connection"),
            "body_len":len(body),"boundary_len":len(boundary) if boundary else None,
            "boundary_shape": re.sub(r"[0-9a-fA-F]","x",boundary) if boundary else None,
            "parts":parts,"body_head":body[:60].decode("latin1") if not parts else None,
            "closed":closed,"timeout":timed,"resp_bytes":len(buf)}

H=b"Host: x\r\n"
def req(method, path, extra=b""):
    return method+b" "+path+b" HTTP/1.1\r\n"+H+extra+b"\r\n"
def rng(v): return b"Range: "+v+b"\r\n"

cases=[
 ("two_ranges", req(b"GET",b"/big.txt",rng(b"bytes=0-9,20-29"))),
 ("overlap", req(b"GET",b"/big.txt",rng(b"bytes=0-99,50-149"))),
 ("unordered", req(b"GET",b"/big.txt",rng(b"bytes=100-199,0-49"))),
 ("suffix_prefix", req(b"GET",b"/big.txt",rng(b"bytes=-100,0-49"))),
 ("mixed_unsat", req(b"GET",b"/big.txt",rng(b"bytes=0-9,99999-100000"))),
 ("all_unsat", req(b"GET",b"/big.txt",rng(b"bytes=99999-,88888-99999"))),
 ("adjacent", req(b"GET",b"/big.txt",rng(b"bytes=0-9,10-19"))),
 ("duplicate", req(b"GET",b"/big.txt",rng(b"bytes=0-9,0-9"))),
 ("open_closed", req(b"GET",b"/big.txt",rng(b"bytes=4990-,0-9"))),
 ("head_multi", req(b"HEAD",b"/big.txt",rng(b"bytes=0-9,20-29"))),
 ("space_after_comma", req(b"GET",b"/big.txt",rng(b"bytes=0-9, 20-29"))),
 ("invalid_elem", req(b"GET",b"/big.txt",rng(b"bytes=0-9,abc"))),
 ("empty_elem", req(b"GET",b"/big.txt",rng(b"bytes=0-9,,20-29"))),
 ("trailing_comma", req(b"GET",b"/big.txt",rng(b"bytes=0-9,20-29,"))),
 ("tiny_multi", req(b"GET",b"/hello.txt",rng(b"bytes=0-1,3-4"))),
 ("blob_multi", req(b"GET",b"/blob.bin",rng(b"bytes=0-3,100-103"))),
 ("clamp_multi", req(b"GET",b"/big.txt",rng(b"bytes=4990-99999,0-9"))),
 ("whole_plus", req(b"GET",b"/big.txt",rng(b"bytes=0-,0-9"))),
 ("suffix_zero_multi", req(b"GET",b"/big.txt",rng(b"bytes=-0,0-9"))),
 ("rev_elem_multi", req(b"GET",b"/big.txt",rng(b"bytes=50-20,0-9"))),
 ("many_ranges", req(b"GET",b"/big.txt",rng(b"bytes="+b",".join(str(i*100).encode()+b"-"+str(i*100+9).encode() for i in range(30))))),
 ("range_dir", req(b"GET",b"/sub",rng(b"bytes=0-9,20-29"))),
 ("range_404", req(b"GET",b"/nope.txt",rng(b"bytes=0-9,20-29"))),
 ("single_still", req(b"GET",b"/big.txt",rng(b"bytes=0-9"))),
 ("post_multi", req(b"POST",b"/big.txt",rng(b"bytes=0-9,20-29"))),
 ("ifrange_date_match", None),  # filled below after etag/lm fetch
 ("ifnone_star_multi", req(b"GET",b"/big.txt",rng(b"bytes=0-9,20-29")+b"If-None-Match: *\r\n")),
 ("unit_case_multi", req(b"GET",b"/big.txt",rng(b"Bytes=0-9,20-29"))),
 ("unit_other_multi", req(b"GET",b"/big.txt",rng(b"items=0-9,20-29"))),
 ("ows_eq_multi", req(b"GET",b"/big.txt",rng(b"bytes =0-9,20-29"))),
 ("big_suffix_multi", req(b"GET",b"/big.txt",rng(b"bytes=-99999,0-9"))),
 ("three_ranges", req(b"GET",b"/big.txt",rng(b"bytes=0-9,100-109,200-209"))),
]

# fetch etag/last-modified for If-Range cases
buf,_,_ = raw(req(b"GET",b"/big.txt"))
head = buf.split(b"\r\n\r\n",1)[0]
etag=None; lm=None
for line in head.split(b"\r\n")[1:]:
    if line.lower().startswith(b"etag:"): etag=line.split(b":",1)[1].strip()
    if line.lower().startswith(b"last-modified:"): lm=line.split(b":",1)[1].strip()
meta={"etag":etag.decode("latin1") if etag else None,"last_modified":lm.decode("latin1") if lm else None}
if etag:
    cases.append(("ifrange_etag_match", req(b"GET",b"/big.txt",rng(b"bytes=0-9,20-29")+b"If-Range: "+etag+b"\r\n")))
    cases.append(("ifrange_etag_mismatch", req(b"GET",b"/big.txt",rng(b"bytes=0-9,20-29")+b'If-Range: "deadbeef-0"\r\n')))
if lm:
    cases.append(("ifrange_date_match2", req(b"GET",b"/big.txt",rng(b"bytes=0-9,20-29")+b"If-Range: "+lm+b"\r\n")))

results=[summarize(n,d) for n,d in cases if d is not None]
json.dump({"meta":meta,"results":results}, open(out,"w"), indent=1, ensure_ascii=False)
for r in results:
    np = len([p for p in (r["parts"] or []) if not p.get("end")]) if r["parts"] else "-"
    print(r["case"], r["code"], "cl=",r["content_length"], "ct=",r["content_type"][:50], "parts=",np, "blen=",r["body_len"])
