import socket, hashlib, json, sys
CASES = [
 ("r_a_b", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=0-3\r\nConnection: close\r\n\r\n"),
 ("r_a_open", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=5-\r\nConnection: close\r\n\r\n"),
 ("r_suffix", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=-4\r\nConnection: close\r\n\r\n"),
 ("r_suffix_big", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=-9999\r\nConnection: close\r\n\r\n"),
 ("r_exact_end", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=0-9999\r\nConnection: close\r\n\r\n"),
 ("r_start_eq_len", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=100000-100001\r\nConnection: close\r\n\r\n"),
 ("r_unsat", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=999-1000\r\nConnection: close\r\n\r\n"),
 ("r_suffix0", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=-0\r\nConnection: close\r\n\r\n"),
 ("r_a_gt_b", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=5-2\r\nConnection: close\r\n\r\n"),
 ("r_nondigit", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=a-b\r\nConnection: close\r\n\r\n"),
 ("r_wrongunit", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: items=0-3\r\nConnection: close\r\n\r\n"),
 ("r_multi", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=0-1,3-4\r\nConnection: close\r\n\r\n"),
 ("r_head", b"HEAD /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=0-3\r\nConnection: close\r\n\r\n"),
 ("r_head_unsat", b"HEAD /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=999-1000\r\nConnection: close\r\n\r\n"),
 ("r_404", b"GET /nope.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=0-3\r\nConnection: close\r\n\r\n"),
 ("r_dir301", b"GET /internal HTTP/1.1\r\nHost: x\r\nRange: bytes=0-3\r\nConnection: close\r\n\r\n"),
 ("r_bigfile", b"GET /big.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=1000-1999\r\nConnection: close\r\n\r\n"),
 ("r_bin", b"GET /blob.bin HTTP/1.1\r\nHost: x\r\nRange: bytes=10-19\r\nConnection: close\r\n\r\n"),
 ("r_unit_case", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: Bytes=0-3\r\nConnection: close\r\n\r\n"),
 ("r_empty_both", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=-\r\nConnection: close\r\n\r\n"),
 ("plain200", b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"),
]
def one(port, req):
    s=socket.create_connection(("127.0.0.1",port),timeout=5)
    s.sendall(req); data=b""; s.settimeout(3)
    try:
        while True:
            c=s.recv(65536)
            if not c: break
            data+=c
            if len(data)>400000: break
    except socket.timeout: pass
    s.close()
    head,_,body=data.partition(b"\r\n\r\n")
    lines=head.decode("latin1").split("\r\n")
    hdrs={}
    for l in lines[1:]:
        if ":" in l:
            k,v=l.split(":",1); hdrs[k.strip().lower()]=v.strip()
    for vol in ("date","last-modified","etag","server"): hdrs.pop(vol,None)
    return {"status":lines[0] if lines else "","hdrs":hdrs,"body_len":len(body),"body_md5":hashlib.md5(body).hexdigest()[:12]}
port=int(sys.argv[1]); tag=sys.argv[2]
out={}
for name,req in CASES:
    try: out[name]=one(port,req)
    except Exception as e: out[name]={"error":str(e)}
# keep-alive: 206 then plain GET on same connection
try:
    s=socket.create_connection(("127.0.0.1",port),timeout=5); s.settimeout(3)
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nRange: bytes=0-3\r\n\r\n")
    data=b""
    while b"\r\n\r\n" not in data or len(data.split(b"\r\n\r\n",1)[1])<4:
        c=s.recv(65536)
        if not c: break
        data+=c
    first=data.split(b"\r\n")[0].decode("latin1")
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    data2=b""
    try:
        while True:
            c=s.recv(65536)
            if not c: break
            data2+=c
    except socket.timeout: pass
    s.close()
    out["r_keepalive"]={"first":first,"second":data2.split(b"\r\n")[0].decode("latin1"),"second_len":len(data2.split(b"\r\n\r\n",1)[1]) if b"\r\n\r\n" in data2 else -1}
except Exception as e:
    out["r_keepalive"]={"error":str(e)}
json.dump(out, open(f"probe_range_{tag}.json","w"), indent=1, sort_keys=True)
for k in sorted(out): print(k, out[k].get("status", out[k]))
