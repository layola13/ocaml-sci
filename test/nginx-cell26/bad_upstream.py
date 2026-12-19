import socket, threading, time, sys
port=int(sys.argv[1])
def handle(c):
    c.settimeout(15)
    buf=b""
    try:
        while b"\r\n\r\n" not in buf:
            d=c.recv(65536)
            if not d: c.close(); return
            buf+=d
        path=buf.split(b" ")[1].decode()
        if "/closebody" in path:
            c.sendall(b"HTTP/1.0 200 OK\r\nContent-Type: text/plain\r\n\r\nclose-delimited-body")
            c.close(); return
        if "/midstall" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 100\r\n\r\n0123456789")
            time.sleep(8)
            try: c.sendall(b"x"*90)
            except OSError: pass
            c.close(); return
        if "/garbage" in path:
            c.sendall(b"GARBAGE NOT HTTP\r\n\r\n")
            c.close(); return
        if "/midreset" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 100\r\n\r\n0123456789")
            c.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, b"\x01\x00\x00\x00\x00\x00\x00\x00")
            c.close(); return
        if "/chunkstall" in path:
            c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n")
            time.sleep(8)
            try: c.sendall(b"0\r\n\r\n")
            except OSError: pass
            c.close(); return
        c.sendall(b"HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n")
    except OSError:
        pass
    c.close()
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
s.bind(("127.0.0.1",port)); s.listen(64)
while True:
    c,_=s.accept()
    threading.Thread(target=handle,args=(c,),daemon=True).start()
