import socket, time, sys, json
PORT=int(sys.argv[1]); OUT=sys.argv[2]
res={"drip_close_s":[],"complete_at":{}}
def drip_close():
    t0=time.time()
    s=socket.create_connection(("127.0.0.1",PORT),timeout=3)
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x")
    s.settimeout(0.05)
    while time.time()-t0 < 6:
        try:
            d=s.recv(4096)
            if d==b"": break
        except socket.timeout: pass
        except OSError: break
        try: s.sendall(b"X")
        except OSError: break
        time.sleep(0.05)
    s.close()
    return round(time.time()-t0,2)
def complete_at(delay):
    t0=time.time()
    s=socket.create_connection(("127.0.0.1",PORT),timeout=3)
    s.sendall(b"GET /hello.txt HTTP/1.1\r\nHost: x")
    while time.time()-t0 < delay:
        time.sleep(0.05)
        try: s.sendall(b"X")
        except OSError as e: s.close(); return f"closed@{round(time.time()-t0,2)}"
    try: s.sendall(b"\r\nConnection: close\r\n\r\n")
    except OSError as e: s.close(); return f"closed@{round(time.time()-t0,2)}"
    s.settimeout(3); d=b""
    try:
        while b"\r\n\r\n" not in d:
            c=s.recv(4096)
            if not c: break
            d+=c
    except OSError: pass
    s.close()
    return "served200" if d.startswith(b"HTTP/1.1 200") else ("closed" if not d else d[:20].decode('latin1'))
for _ in range(3): res["drip_close_s"].append(drip_close())
for d in [0.3,0.4,0.5,0.6,0.7,0.8,0.9,1.0,1.2,1.5]:
    res["complete_at"][str(d)]=complete_at(d)
json.dump(res,open(OUT,"w"),indent=1)
print(json.dumps(res))
