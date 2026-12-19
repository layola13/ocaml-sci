import socket, threading, time, sys
port=int(sys.argv[1])
def handle(c):
    c.settimeout(10)
    buf=b""
    try:
        while b"\r\n\r\n" not in buf:
            d=c.recv(65536)
            if not d: c.close(); return
            buf+=d
        head,_,rest=buf.partition(b"\r\n\r\n")
        lines=head.decode("latin1").split("\r\n")
        path=lines[0].split(" ")[1]
        cl=0
        for l in lines[1:]:
            if l.lower().startswith("content-length:"): cl=int(l.split(":",1)[1])
        while len(rest)<cl:
            rest+=c.recv(65536)
        if "/slow" in path:
            time.sleep(8)
            body=b"slow-ok"
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 7\r\n\r\n"+body)
        elif "/chunkedbig" in path:
            body=b"x"*200000
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nTransfer-Encoding: chunked\r\n\r\n")
            for i in range(0,len(body),10000):
                ch=body[i:i+10000]
                c.sendall(("%x\r\n"%len(ch)).encode()+ch+b"\r\n")
            c.sendall(b"0\r\n\r\n")
        elif "/chunked" in path:
            body=b"chunked-body-0123456789"
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nTransfer-Encoding: chunked\r\n\r\n")
            c.sendall(("%x\r\n"%len(body)).encode()+body+b"\r\n0\r\n\r\n")
        elif "/redir" in path:
            c.sendall(b"HTTP/1.1 301 Moved Permanently\r\nLocation: http://example.com/target\r\nContent-Length: 0\r\n\r\n")
        else:
            hdrs=sorted(l.lower() for l in lines[1:] if l)
            body=(lines[0]+"\n"+"\n".join(hdrs)+"\n").encode()
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: "+str(len(body)).encode()+b"\r\n\r\n"+body)
    except OSError:
        pass
    c.close()
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(("127.0.0.1",port)); s.listen(64)
while True:
    c,_=s.accept()
    threading.Thread(target=handle,args=(c,),daemon=True).start()
