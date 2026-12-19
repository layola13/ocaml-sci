import socket, threading, time, json, sys
port=int(sys.argv[1]); uport=int(sys.argv[2]); out=sys.argv[3]
def serve_once(payload):
    s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
    s.bind(('127.0.0.1',uport)); s.listen(5)
    def h():
        c,_=s.accept(); c.recv(4096); c.sendall(payload); c.close(); s.close()
    threading.Thread(target=h,daemon=True).start()
    time.sleep(0.2)
def req(raw):
    c=socket.create_connection(('127.0.0.1',port),timeout=8)
    c.sendall(raw); buf=b''
    try:
        while True:
            d=c.recv(4096)
            if not d: break
            buf+=d
    except OSError: pass
    c.close(); return buf.decode('latin1')
R={}
for name,payload,raw in [
 ("g_only", b'GARBAGE', b'GET /p3/x HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'),
 ("g_icy", b'ICY 200 OK\r\n\r\nstreamdata', b'GET /p3/x HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'),
 ("g_abc", b'HTTP/1.1 abc\r\n\r\nx', b'GET /p3/x HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'),
 ("g_99", b'HTTP/9.9 200 OK\r\n\r\nx', b'GET /p3/x HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'),
 ("g_head", b'GARBAGE NOT HTTP\r\n\r\n', b'HEAD /p3/x HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'),
 ("g_keepalive", b'HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\n0123456789', b'GET /p3/x HTTP/1.1\r\nHost: x\r\n\r\nGET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'),
]:
    serve_once(payload)
    R[name]=req(raw)
    time.sleep(0.3)
json.dump(R,open(out,'w'),indent=1)
for k,v in R.items(): print(k, repr(v[:140]))
