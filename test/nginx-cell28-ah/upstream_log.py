import socket, threading, sys, json, time
port=int(sys.argv[1]); logf=sys.argv[2]
def handle(c):
    c.settimeout(10); buf=b""
    try:
        while b"\r\n\r\n" not in buf:
            d=c.recv(65536)
            if not d: c.close(); return
            buf+=d
        head,_,body=buf.partition(b"\r\n\r\n")
        cl=0; chunked=False
        for l in head.decode("latin1").split("\r\n")[1:]:
            ll=l.lower()
            if ll.startswith("content-length:"): cl=int(l.split(":")[1])
            if ll.startswith("transfer-encoding:") and "chunked" in ll: chunked=True
        eof=False
        if chunked:
            while b"\r\n0\r\n" not in body and not body.startswith(b"0\r\n"):
                d=c.recv(65536)
                if not d: eof=True; break
                body+=d
            got=len(body)
        else:
            while len(body)<cl:
                d=c.recv(65536)
                if not d: eof=True; break
                body+=d
            got=len(body)
        with open(logf,"a") as f:
            f.write(json.dumps({"path":head.split(b" ")[1].decode(),"cl":cl,"chunked":chunked,"got":got,"eof":eof,"ts":round(time.time(),2)})+"\n")
        info=("HEAD:"+head.decode("latin1").replace("\r\n","|")+" BODY:"+body.decode("latin1")).encode()
        c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: "+str(len(info)).encode()+b"\r\n\r\n"+info)
    except OSError:
        pass
    c.close()
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(("127.0.0.1",port)); s.listen(64)
while True:
    c,_=s.accept()
    threading.Thread(target=handle,args=(c,),daemon=True).start()
