import socket, threading, sys
port=int(sys.argv[1])
BODY=b"y"*20971520
def handle(c):
    c.settimeout(15)
    buf=b""
    try:
        while b"\r\n\r\n" not in buf:
            d=c.recv(65536)
            if not d: c.close(); return
            buf+=d
        head,_,body=buf.partition(b"\r\n\r\n")
        cl=0
        for l in head.decode("latin1").split("\r\n")[1:]:
            if l.lower().startswith("content-length:"): cl=int(l.split(":")[1])
        while len(body)<cl:
            d=c.recv(65536)
            if not d: break
            body+=d
        resp=b"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: 20971520\r\nConnection: close\r\n\r\n"+BODY
        c.sendall(resp)
    except OSError:
        pass
    c.close()
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(("127.0.0.1",port)); s.listen(64)
while True:
    c,_=s.accept(); threading.Thread(target=handle,args=(c,),daemon=True).start()
