import socket, threading, sys
port=int(sys.argv[1])
def handle(c):
    c.settimeout(10)
    buf=b""
    try:
        while b"\r\n\r\n" not in buf:
            d=c.recv(65536)
            if not d: c.close(); return
            buf+=d
        head,_,body=buf.partition(b"\r\n\r\n")
        # read body if CL
        cl=0
        for l in head.decode("latin1").split("\r\n")[1:]:
            if l.lower().startswith("content-length:"): cl=int(l.split(":")[1])
        while len(body)<cl:
            d=c.recv(65536)
            if not d: break
            body+=d
        path=head.split(b" ")[1].decode()
        if "/cookies" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nSet-Cookie: a=1; Path=/\r\nSet-Cookie: b=2; Path=/x\r\nContent-Length: 2\r\n\r\nok")
        elif "/hopresp" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nConnection: keep-alive\r\nKeep-Alive: timeout=5\r\nProxy-Connection: keep-alive\r\nTE: trailers\r\nTrailer: X-T\r\nUpgrade: h2c\r\nX-Custom: v\r\nContent-Length: 2\r\n\r\nok")
        elif "/casing" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\ncOnTeNt-TyPe: text/plain\r\nX-UPPER: U\r\nx-lower: l\r\nContent-Length: 2\r\n\r\nok")
        elif "/dupresp" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nX-Dup: one\r\nX-Dup: two\r\nContent-Length: 2\r\n\r\nok")
        elif "/expect" in path:
            c.sendall(b"HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\n\r\nok")
        elif "/status201" in path:
            c.sendall(b"HTTP/1.1 201 Created\r\nContent-Type: text/plain\r\nLocation: http://127.0.0.1:18099/new\r\nContent-Length: 2\r\n\r\nok")
        elif "/ct204" in path:
            c.sendall(b"HTTP/1.1 204 No Content\r\nContent-Type: application/json\r\nContent-Length: 5\r\nX-A: 1\r\n\r\n")
        elif "/s205" in path:
            c.sendall(b"HTTP/1.1 205 Reset Content\r\nContent-Type: text/plain\r\nContent-Length: 5\r\n\r\nhello")
        elif "/s304" in path:
            c.sendall(b"HTTP/1.1 304 Not Modified\r\nContent-Type: text/plain\r\nETag: \"abc\"\r\n\r\n")
        elif "/srvdate" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\nServer: Apache/2.4\r\nDate: Mon, 01 Jan 1990 00:00:00 GMT\r\nContent-Type: text/plain\r\nContent-Length: 2\r\n\r\nok")
        elif "/refresh" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nRefresh: 5; url=http://127.0.0.1:18099/next\r\nContent-Length: 2\r\n\r\nok")
        elif "/locrel" in path:
            c.sendall(b"HTTP/1.1 302 Found\r\nLocation: /elsewhere\r\nContent-Length: 0\r\n\r\n")
        elif "/locother" in path:
            c.sendall(b"HTTP/1.1 302 Found\r\nLocation: http://other.example:9999/x\r\nContent-Length: 0\r\n\r\n")
        elif "/locnopath" in path:
            c.sendall(b"HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:18099\r\nContent-Length: 0\r\n\r\n")
        elif "/nobody204" in path:
            c.sendall(b"HTTP/1.1 204 No Content\r\nX-A: 1\r\n\r\n")
        elif "/chunkreq" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: "+str(len(body)).encode()+b"\r\n\r\n"+body)
        else:
            c.sendall(b"HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n")
    except OSError:
        pass
    c.close()
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(("127.0.0.1",port)); s.listen(64)
while True:
    c,_=s.accept()
    threading.Thread(target=handle,args=(c,),daemon=True).start()
