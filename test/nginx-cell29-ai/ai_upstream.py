import socket, threading, sys, time
PORT=18221
def pat(n, seed=0):
    return bytes(((i+seed) % 251) for i in range(n))
def handle(c):
    try:
        req=b""
        while b"\r\n\r\n" not in req:
            d=c.recv(4096)
            if not d: return
            req+=d
        path=req.split(b" ")[1].decode()
        method=req.split(b" ")[0].decode()
        if path=="/cl":
            body=pat(100000)
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: 100000\r\nConnection: close\r\n\r\n"+body)
        elif path=="/chunked":
            c.sendall(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n")
            for k in range(10):
                chunk=pat(1000, k*7)
                c.sendall(b"3e8;ext=1\r\n"+chunk+b"\r\n")
            c.sendall(b"0\r\nX-Trailer: t\r\n\r\n")
        elif path=="/close":
            c.sendall(b"HTTP/1.0 200 OK\r\n\r\n"+pat(5000,3))
        elif path=="/premeof":
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: 10000\r\nConnection: close\r\n\r\n"+pat(3000,5))
        elif path=="/stall":
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: 10000\r\nConnection: close\r\n\r\n"+pat(3000,9))
            time.sleep(4)
        elif path=="/head":
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: 5000\r\nConnection: close\r\n\r\n")
        elif path=="/raw":
            c.sendall(b"HELLO-RAW\r\n\r\nxyz")
        elif path=="/interim":
            c.sendall(b"HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 200 OK\r\nContent-Length: 5\r\nConnection: close\r\n\r\nhello")
        elif path=="/chunkpremeof":
            c.sendall(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n")
            c.sendall(b"3e8\r\n"+pat(1000,11)+b"\r\n")
            c.sendall(b"3e8\r\n"+pat(500,13))
        elif path=="/chunk64":
            BLOCK=bytes(range(256))*256
            c.sendall(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n")
            for k in range(4):
                c.sendall(b"%x\r\n"%len(BLOCK)+BLOCK+b"\r\n")
            c.sendall(b"0\r\n\r\n")
        elif path=="/clbig":
            body=pat(40000000)
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: 40000000\r\nConnection: close\r\n\r\n")
            mv=memoryview(body)
            while mv:
                n=c.send(mv[:1048576]); mv=mv[n:]
    except Exception as e:
        print("upstream err", e, flush=True)
    finally:
        try: c.close()
        except: pass
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR,1)
s.bind(("127.0.0.1",PORT)); s.listen(16)
print("up", flush=True)
while True:
    c,_=s.accept(); threading.Thread(target=handle,args=(c,),daemon=True).start()
