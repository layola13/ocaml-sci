import socket, threading
def h(c):
    try:
        req=b""
        while b"\r\n\r\n" not in req:
            d=c.recv(4096)
            if not d: return
            req+=d
        head,_,rest=req.partition(b"\r\n\r\n")
        cl=0
        for ln in head.split(b"\r\n"):
            if ln.lower().startswith(b"content-length:"): cl=int(ln.split(b":")[1])
        body=rest
        while len(body)<cl:
            d=c.recv(4096)
            if not d: break
            body+=d
        c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: %d\r\nConnection: close\r\n\r\n"%len(body)+body)
    except OSError: pass
    finally: c.close()
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(("127.0.0.1",18230)); s.listen(64)
while True:
    c,_=s.accept(); threading.Thread(target=h,args=(c,),daemon=True).start()
