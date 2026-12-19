#!/usr/bin/env python3
import socket, sys, json, hashlib, re, subprocess, time, os, signal
C21="/home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell21"
FIX="/home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell10/fixture"
BIN=C21+"/slanginx-AA-watch"
CASES={
 "huge_multi":(b"bytes=0-8999999,10000000-19999999",b"GET"),
 "huge_multi3":(b"bytes=0-5999999,6000000-11999999,12000000-19999999",b"GET"),
 "huge_single":(b"bytes=0-19999999",b"GET"),
 "huge_head_multi":(b"bytes=0-8999999,10000000-19999999",b"HEAD"),
 "small_multi":(b"bytes=0-99,200-299",b"GET"),
 "edge_16mb":(b"bytes=0-8388607,8388608-16777216",b"GET"),
 "over_16mb":(b"bytes=0-8388607,8388608-16777217",b"GET"),
}
def run_one(rng, method):
    s=socket.create_connection(("127.0.0.1",18093),timeout=15)
    s.sendall(method+b" /huge.bin HTTP/1.1\r\nHost: 127.0.0.1\r\nRange: "+rng+b"\r\nConnection: close\r\n\r\n")
    buf=b""; s.settimeout(15)
    try:
        while True:
            d=s.recv(262144)
            if not d: break
            buf+=d
    except OSError: pass
    s.close()
    head,_,body=buf.partition(b"\r\n\r\n")
    lines=head.decode("latin1").split("\r\n")
    hd={}
    for l in lines[1:]:
        if ":" in l:
            k,v=l.split(":",1); hd[k.strip().lower()]=v.strip()
    ct=hd.get("content-type","")
    m=re.search(r"boundary=([^\s;]+)",ct)
    bnd=m.group(1).encode() if m else b""
    norm=body.replace(bnd,b"BND") if bnd else body
    return {"status":lines[0],"cl":hd.get("content-length"),"te":hd.get("transfer-encoding"),
            "ct_shape":re.sub(r"boundary=[^\s;]+","boundary=BND",ct),
            "bnd":bnd.decode(),"body_len":len(body),"md5":hashlib.md5(body).hexdigest(),
            "md5_norm":hashlib.md5(norm).hexdigest()}
R={}
for name,(rng,method) in CASES.items():
    env=dict(os.environ); env["SLANGINX_CONFIG"]="ours.toml"
    p=subprocess.Popen([BIN],cwd=FIX,env=env,stdout=open(C21+f"/aav_iso_{name}.log","wb"),stderr=subprocess.STDOUT,start_new_session=True)
    time.sleep(2)
    try:
        R[name]=run_one(rng,method)
        R[name]["alive_after"]= (p.poll() is None)
        # second request on same server: plain hello
        try:
            s=socket.create_connection(("127.0.0.1",18093),timeout=5)
            s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
            d=s.recv(4096); s.close()
            R[name]["second_hello"]=d.split(b"\r\n")[0].decode("latin1")
        except OSError as e:
            R[name]["second_hello"]=f"ERR {e}"
    except Exception as e:
        R[name]={"error":str(e),"alive_after":(p.poll() is None)}
    rc=p.poll()
    R[name]["server_rc"]=rc
    if rc is None:
        p.kill()
    p.wait()
    time.sleep(1)
    print(name, R[name], flush=True)
json.dump(R,open(C21+"/aa_ours_iso_watch.json","w"),indent=1)
print("ISO DONE")
