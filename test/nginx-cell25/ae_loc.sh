#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C25=$SCI/test/nginx-cell25
C24=$SCI/test/nginx-cell24
cd "$C24/fixture" || exit 99
python3 "$C24/echo_upstream.py" 18098 > "$C25/ae_upstream3.log" 2>&1 &
UPID=$!
SLANGINX_CONFIG=ours.toml setsid nohup "$C25/slanginx-AE" > "$C25/ae_server4.log" 2>&1 &
SPID=$!
sleep 3
python3 - > "$C25/ae_loc.log" 2>&1 <<'PYEOF'
import socket
for raw in [b"GET /p2 HTTP/1.1\r\nHost: example.org\r\nConnection: close\r\n\r\n", b"GET /p2?x=1 HTTP/1.1\r\nHost: Example.ORG:9999\r\nConnection: close\r\n\r\n"]:
    s=socket.create_connection(("127.0.0.1",18093),timeout=5); s.sendall(raw); buf=b""
    try:
        while True:
            d=s.recv(65536)
            if not d: break
            buf+=d
    except OSError: pass
    s.close()
    print(buf.split(b"\r\n\r\n")[0].decode("latin1")); print("---")
PYEOF
echo "loc rc=$?"
kill $SPID 2>/dev/null
kill $UPID 2>/dev/null
cat "$C25/ae_loc.log"
