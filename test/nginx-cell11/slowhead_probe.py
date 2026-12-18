import socket, threading, time, sys, json
PORT=int(sys.argv[1]); DUR=float(sys.argv[2]); OUT=sys.argv[3]
res={"slow":[],"normal":[]}
def slow(idx):
    t0=time.time(); outcome="open"
    try:
        s=socket.create_connection(("127.0.0.1",PORT),timeout=3)
        s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x")
        s.settimeout(0.5)
        while time.time()-t0<DUR:
            try:
                s.sendall(b"X")
            except OSError as e:
                outcome=f"send_err_{e.errno}"; break
            try:
                d=s.recv(4096)
                if d: outcome="resp:"+d[:12].decode('latin1'); break
                outcome="eof"; break
            except socket.timeout: pass
            except OSError as e: outcome=f"recv_err_{e.errno}"; break
            time.sleep(0.3)
        else: outcome="survived_drip"
        s.close()
    except OSError as e: outcome=f"conn_err_{e.errno}"
    res["slow"].append({"idx":idx,"outcome":outcome,"secs":round(time.time()-t0,2)})
def normal():
    t_end=time.time()+DUR
    while time.time()<t_end:
        t0=time.time()
        try:
            s=socket.create_connection(("127.0.0.1",PORT),timeout=6)
            s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
            d=b""
            while True:
                c=s.recv(4096)
                if not c: break
                d+=c
            s.close()
            res["normal"].append({"ms":round((time.time()-t0)*1000),"ok":d.startswith(b"HTTP")})
        except OSError as e:
            res["normal"].append({"ms":round((time.time()-t0)*1000),"ok":False,"err":e.errno})
        time.sleep(0.4)
ts=[threading.Thread(target=slow,args=(i,)) for i in range(6)]
for t in ts: t.start()
time.sleep(0.3); normal()
for t in ts: t.join()
ms=[n["ms"] for n in res["normal"]]
res["summary"]={"normal_n":len(ms),"normal_ok":sum(1 for n in res["normal"] if n["ok"]),"max_ms":max(ms) if ms else None,"slow_outcomes":[s["outcome"] for s in res["slow"]]}
json.dump(res,open(OUT,"w"),indent=1)
print(json.dumps(res["summary"]))
