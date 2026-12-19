#!/usr/bin/env python3
import socket, json, time, hashlib, re, os, subprocess, sys, signal
D=os.path.dirname(os.path.abspath(__file__))
def run(raw,timeout=12):
    s=socket.create_connection(("127.0.0.1",18086),timeout=timeout)
    t0=time.time(); sent_ok=True; sent=0; s.settimeout(timeout)
    try:
        while sent<len(raw):
            n=s.send(raw[sent:sent+65536]); sent+=n
    except OSError: sent_ok=False
    buf=b""; closed=False
    try:
        while True:
            d=s.recv(262144)
            if not d: closed=True; break
            buf+=d
    except OSError: pass
    s.close()
    heads=re.findall(rb"HTTP/1\.[01] \d{3}[^\r]*",buf)
    body=buf.split(b"\r\n\r\n",1)[1] if b"\r\n\r\n" in buf else b""
    return {"heads":[h.decode("latin1") for h in heads],"raw_len":len(buf),
            "body_len":len(body),"body_md5":hashlib.md5(body).hexdigest(),
            "body_head":body[:100].decode("latin1"),
            "upstream_echo":(b"HEAD:" in buf or b"CHUNKEDHEAD:" in buf),
            "closed":closed,"sent_ok":sent_ok,"sent":sent,"wall":round(time.time()-t0,2)}
def chunked(path,total,chunk):
    parts=[("POST %s HTTP/1.1\r\nHost: example.org\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n"%path).encode()]
    left=total
    while left>0:
        n=min(chunk,left); parts.append(("%x\r\n"%n).encode()+b"x"*n+b"\r\n"); left-=n
    parts.append(b"0\r\n\r\n"); return b"".join(parts)
def cl(path,total):
    return ("POST %s HTTP/1.1\r\nHost: example.org\r\nContent-Length: %d\r\nConnection: close\r\n\r\n"%(path,total)).encode()+b"x"*total
GET=b"GET /index.html HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n"
cases=[
 ("cl300k", cl("/p3/echo",300*1024)),
 ("cl2m", cl("/p3/echo",2*1024*1024)),
 ("cl100k", cl("/p3/echo",100*1024)),
 ("cum300k_1k", chunked("/p3/echo",300*1024,1024)),
 ("cum300k_static", chunked("/index.html",300*1024,1024)),
 ("cum2m_static", chunked("/index.html",2*1024*1024,64*1024)),
 ("cl300k_static", cl("/index.html",300*1024)),
]
R={}
env=dict(os.environ); env["SLANGINX_CONFIG"]=D+"/ours.toml"
for name,raw in cases:
    log=open(D+"/logs/iso_"+name+".log","wb")
    p=subprocess.Popen([D+"/slanginx-AG"],env=env,stdout=log,stderr=log,cwd=D)
    time.sleep(1.2)
    entry={}
    try:
        entry["pre_get"]=run(GET,5)
        entry["case"]=run(raw)
        entry["alive_after_case"]=p.poll() is None
        if entry["alive_after_case"]:
            try: entry["post_get"]=run(GET,5)
            except Exception as e: entry["post_get"]={"exc":str(e)}
            try: entry["post_small"]=run(chunked("/p3/echo",5,5),5)
            except Exception as e: entry["post_small"]={"exc":str(e)}
        entry["alive_final"]=p.poll() is None
        entry["rc"]=p.poll()
    except Exception as e:
        entry["exc"]=str(e); entry["alive_final"]=p.poll() is None; entry["rc"]=p.poll()
    R[name]=entry
    print(name, entry.get("case",{}).get("heads"), "alive_after", entry.get("alive_after_case"), "rc", entry.get("rc"), "post_get", (entry.get("post_get") or {}).get("heads"), flush=True)
    if p.poll() is None: p.kill()
    p.wait(); log.close()
json.dump(R,open(D+"/ah_isolate.json","w"),indent=1)
print("WROTE ah_isolate.json")
