#!/bin/bash
# AJ pricing setup on 25027: echo upstream 18220 + nginx 18221 (body_timeout 2s)
set -x
D=/media/vdb/xiaohuoji-work/aj-gt
mkdir -p $D/logs $D/tmp $D/www
echo hello-aj > $D/www/index.html
cat > $D/nginx.conf << 'EOF'
worker_processes 1;
pid /media/vdb/xiaohuoji-work/aj-gt/nginx.pid;
error_log /media/vdb/xiaohuoji-work/aj-gt/logs/error.log warn;
events { worker_connections 64; }
http {
  access_log /media/vdb/xiaohuoji-work/aj-gt/logs/access.log;
  client_body_temp_path /media/vdb/xiaohuoji-work/aj-gt/tmp/cb;
  proxy_temp_path /media/vdb/xiaohuoji-work/aj-gt/tmp/proxy;
  fastcgi_temp_path /media/vdb/xiaohuoji-work/aj-gt/tmp/fcgi;
  uwsgi_temp_path /media/vdb/xiaohuoji-work/aj-gt/tmp/uwsgi;
  scgi_temp_path /media/vdb/xiaohuoji-work/aj-gt/tmp/scgi;
  client_body_timeout 2s;
  server {
    listen 127.0.0.1:18221;
    root /media/vdb/xiaohuoji-work/aj-gt/www;
    location / { proxy_pass http://127.0.0.1:18220; proxy_http_version 1.1; }
    location /static/ { alias /media/vdb/xiaohuoji-work/aj-gt/www/; }
  }
}
EOF
cat > $D/echo_up.py << 'PYEOF'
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
s.bind(("127.0.0.1",18220)); s.listen(64)
while True:
    c,_=s.accept(); threading.Thread(target=h,args=(c,),daemon=True).start()
PYEOF
# echo upstream for ours arm too (18210 was AI upstream; restart simple echo there if free)
cat > $D/echo_up18210.py << 'PYEOF'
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
s.bind(("127.0.0.1",18210)); s.listen(64)
while True:
    c,_=s.accept(); threading.Thread(target=h,args=(c,),daemon=True).start()
PYEOF
ss -ltn | grep -q 18220 || nohup python3 $D/echo_up.py > $D/echo_up.log 2>&1 &
ss -ltn | grep -q 18210 || nohup python3 $D/echo_up18210.py > $D/echo_up18210.log 2>&1 &
[ -f $D/nginx.pid ] && kill $(cat $D/nginx.pid) 2>/dev/null; sleep 1
nginx -t -c $D/nginx.conf -p $D && nginx -c $D/nginx.conf -p $D
sleep 1
ss -ltn | grep -E '182(10|12|20|21)'
python3 $D/aj_price.py $D/aj_price.json > $D/aj_price.log 2>&1
echo PRICE_RC=$?
cat $D/aj_price.json
