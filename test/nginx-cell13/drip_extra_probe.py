import socket, time, sys, json
PORT=int(sys.argv[1]); OUT=sys.argv[2]
res={}
def read_resp(s, timeout=6):
    s.settimeout(timeout); d=b""
    try:
        while True:
            c=s.recv(4096)
            if not c: break
            d+=c
            if b"\r\n\r\n" in d and len(d)>60: break
    except socket.timeout: return ("timeout", d[:40])
    except OSError as e: return (f"err{e.errno}", d[:40])
    return ("eof" if not d else "resp", d[:40])
# case A: head drips then completes at ~0.9s
def case_head_complete(delay_total):
    t0=time.time()
    try:
        s=socket.create_connection(("127.0.0.1",PORT),timeout=3)
        s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x")
        # drip X every 0.3s until delay_total, then complete head
        while time.time()-t0 < delay_total:
            time.sleep(0.3)
            try: s.sendall(b"X")
            except OSError as e: return {"outcome":f"send_err{e.errno}","secs":round(time.time()-t0,2)}
        s.sendall(b"\r\nConnection: close\r\n\r\n")
        st,d=read_resp(s)
        s.close()
        return {"outcome":st,"head":d.decode('latin1')[:30],"secs":round(time.time()-t0,2)}
    except OSError as e:
        return {"outcome":f"conn_err{e.errno}","secs":round(time.time()-t0,2)}
# case B: fast head, slow body (POST with CL=10, body dripped over ~3s)
def case_slow_body():
    t0=time.time()
    try:
        s=socket.create_connection(("127.0.0.1",PORT),timeout=3)
        s.sendall(b"POST /hello.txt HTTP/1.1\r\nHost: x\r\nContent-Length: 10\r\nConnection: close\r\n\r\n")
        for i in range(10):
            time.sleep(0.3)
            try: s.sendall(b"a")
            except OSError as e: return {"outcome":f"send_err{e.errno}","at_byte":i,"secs":round(time.time()-t0,2)}
        st,d=read_resp(s)
        s.close()
        return {"outcome":st,"head":d.decode('latin1')[:30],"secs":round(time.time()-t0,2)}
    except OSError as e:
        return {"outcome":f"conn_err{e.errno}","secs":round(time.time()-t0,2)}
res["head_complete_0.9s"]=case_head_complete(0.9)
res["head_complete_1.5s"]=case_head_complete(1.5)
res["slow_body_3s"]=case_slow_body()
json.dump(res,open(OUT,"w"),indent=1)
print(json.dumps(res))
