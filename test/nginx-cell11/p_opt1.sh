#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL10=$SCI/test/nginx-cell10
CELL11=$SCI/test/nginx-cell11
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/ocaml-nginx/tmp-build
LOG=$CELL11/p_opt1.log
echo "OPT1 start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
python3 - "$CELL10/slanginx-O.sa" "$CELL11/slanginx-P5000.sa" >> "$LOG" 2>&1 <<'PY'
import sys
src=open(sys.argv[1]).read()
for old,new in [("tmp_11909 = 50","tmp_11909 = 5000"),("tmp_11936 = 50","tmp_11936 = 5000")]:
    assert src.count(old)==1,(old,src.count(old)); src=src.replace(old,new)
open(sys.argv[2],'w').write(src); print("PATCH5000 ok")
PY
cd "$SCI" || exit 99
./_build/default/bin/main.exe build-asm "$CELL11/slanginx-P5000.sa" -o "$CELL11/slanginx-P5000.s" > "$CELL11/p5000_build.log" 2>&1
echo "build rc=$?" >> "$LOG"
as -o "$CELL11/slanginx-P5000.o" "$CELL11/slanginx-P5000.s" && ld -o "$CELL11/slanginx-P5000" "$CELL11/slanginx-P5000.o"
echo "link rc=$?" >> "$LOG"; md5sum "$CELL11/slanginx-P5000" >> "$LOG" 2>&1
run_srv() {
  BIN=$1; TAG=$2
  cd "$CELL10/fixture" || return 99
  SLANGINX_CONFIG=ours.toml setsid nohup "$BIN" > "$CELL11/p_${TAG}_server.log" 2>&1 &
  SRVPID=$!; echo "$SRVPID" > "$CELL11/p_${TAG}.pid"
  READY=0
  for i in $(seq 1 50); do
    if python3 -c "import socket;s=socket.create_connection(('127.0.0.1',18093),timeout=2);s.sendall(b'GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n');d=s.recv(4096);s.close();exit(0 if d.startswith(b'HTTP') else 1)" 2>/dev/null; then READY=1; break; fi
    sleep 0.2
  done
  echo "$TAG ready=$READY pid=$SRVPID" >> "$LOG"
  [ "$READY" = "1" ] || { kill "$SRVPID" 2>/dev/null; return 1; }
  python3 "$CELL11/churn_repro.py" 18093 "$SRVPID" 4000 "$CELL11/p_${TAG}_churn.json" > "$CELL11/p_${TAG}_churn.log" 2>&1
  echo "$TAG churn $(head -1 "$CELL11/p_${TAG}_churn.log")" >> "$LOG"
  python3 "$CELL11/slowhead_probe.py" 18093 8 "$CELL11/p_${TAG}_slowhead.json" >> "$LOG" 2>&1
  echo "$TAG slowhead done" >> "$LOG"
  kill "$SRVPID" 2>/dev/null; sleep 1; kill -9 "$SRVPID" 2>/dev/null; sleep 1
}
run_srv "$CELL10/slanginx-O" base50s
run_srv "$CELL11/slanginx-P5000" opt5000
md5sum "$CELL11"/p_base50s_churn.json "$CELL11"/p_base50s_slowhead.json "$CELL11"/p_opt5000_churn.json "$CELL11"/p_opt5000_slowhead.json >> "$LOG" 2>&1
echo "OPT1 DONE $(date +%T)" >> "$LOG"
