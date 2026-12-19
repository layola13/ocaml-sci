import socket,sys,threading,time,json
port=int(sys.argv[1]); out=sys.argv[2]
R={}
def recv_all(s,timeout=75):
    s.settimeout(timeout); buf=b""; closed=False; t0=time.time()
    try:
        while True:
            d=s.recv(65536)
            if not d: closed=True; break
            buf+=d
    except OSError: pass
    return buf,closed,round(time.time()-t0,1)
def case_stall_chunked(name,path):
    s=socket.create_connection(("127.0.0.1",port),timeout=10)
    s.sendall(b"POST "+path+b" HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\n\r\n")
    s.sendall(b"400\r\n"+b"x"*1024+b"\r\n")
    buf,closed,wall=recv_all(s)
    R[name]={"head":buf[:120].decode("latin1"),"closed":closed,"wall":wall,"len":len(buf)}
    s.close()
def case_stall_cl(name,path):
    s=socket.create_connection(("127.0.0.1",port),timeout=10)
    s.sendall(b"POST "+path+b" HTTP/1.1\r\nHost: a\r\nContent-Length: 307200\r\n\r\n"+b"x"*1024)
    buf,closed,wall=recv_all(s)
    R[name]={"head":buf[:120].decode("latin1"),"closed":closed,"wall":wall,"len":len(buf)}
    s.close()
def case_fin_cl(name,path):
    s=socket.create_connection(("127.0.0.1",port),timeout=10)
    s.sendall(b"POST "+path+b" HTTP/1.1\r\nHost: a\r\nContent-Length: 307200\r\n\r\n"+b"x"*1024)
    s.shutdown(socket.SHUT_WR)
    buf,closed,wall=recv_all(s,timeout=10)
    R[name]={"head":buf[:120].decode("latin1"),"closed":closed,"wall":wall,"len":len(buf)}
    s.close()
def case_fin_chunked(name,path):
    s=socket.create_connection(("127.0.0.1",port),timeout=10)
    s.sendall(b"POST "+path+b" HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\n\r\n400\r\n"+b"x"*512)
    s.shutdown(socket.SHUT_WR)
    buf,closed,wall=recv_all(s,timeout=10)
    R[name]={"head":buf[:120].decode("latin1"),"closed":closed,"wall":wall,"len":len(buf)}
    s.close()
ts=[
 threading.Thread(target=case_stall_chunked,args=("stall_chunked_proxy",b"/p3/echo")),
 threading.Thread(target=case_stall_cl,args=("stall_cl_proxy",b"/p3/echo")),
 threading.Thread(target=case_stall_chunked,args=("stall_chunked_static",b"/index.html")),
 threading.Thread(target=case_fin_cl,args=("fin_cl_proxy",b"/p3/echo")),
 threading.Thread(target=case_fin_chunked,args=("fin_chunked_proxy",b"/p3/echo")),
]
for t in ts: t.start()
for t in ts: t.join()
json.dump(R,open(out,"w"),indent=1)
print(json.dumps(R,indent=1))
