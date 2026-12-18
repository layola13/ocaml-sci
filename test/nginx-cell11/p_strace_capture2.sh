#!/bin/bash
# Segment P strace capture v2: SLANGINX_CONFIG env, O binary, churn 3000
set -u
cd /home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell10/fixture || exit 1
CELL11=/home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell11
BIN=/home/hatch/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell10/slanginx-O
rm -f "$CELL11/p_strace2.log" "$CELL11/p_strace2_churn.json"
SLANGINX_CONFIG=ours.toml strace -f -tt -s 80 -e trace=accept,accept4,recvfrom,recvmsg,read,sendto,sendmsg,sendfile,close,shutdown,epoll_pwait,epoll_ctl,clone,clone3 \
  -o "$CELL11/p_strace2.log" "$BIN" > "$CELL11/p_strace2_server.log" 2>&1 &
SPID=$!
echo "$SPID" > "$CELL11/p_strace2.pid"
READY=0
for i in $(seq 1 50); do
  if python3 -c "import socket;s=socket.create_connection(('127.0.0.1',18093),timeout=2);s.sendall(b'GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n');d=s.recv(4096);s.close();exit(0 if d.startswith(b'HTTP') else 1)" 2>/dev/null; then READY=1; break; fi
  sleep 0.2
done
SRVPID=$(pgrep -P "$SPID" | head -1)
echo "strace_pid=$SPID server_pid=$SRVPID ready=$READY" >> "$CELL11/p_strace2_server.log"
if [ "$READY" != "1" ]; then echo "NOT_READY" >> "$CELL11/p_strace2_server.log"; kill "$SPID" 2>/dev/null; exit 1; fi
python3 "$CELL11/churn_repro.py" 18093 "${SRVPID:-$SPID}" 3000 "$CELL11/p_strace2_churn.json" > "$CELL11/p_strace2_churn.log" 2>&1
echo "churn_rc=$?" >> "$CELL11/p_strace2_server.log"
sleep 1
kill "$SPID" 2>/dev/null
sleep 1
kill -9 "$SPID" 2>/dev/null
echo "CAPTURE_DONE" >> "$CELL11/p_strace2_server.log"
ls -la "$CELL11/p_strace2.log" "$CELL11/p_strace2_churn.json" >> "$CELL11/p_strace2_server.log" 2>&1
