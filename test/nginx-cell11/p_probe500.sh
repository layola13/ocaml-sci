#!/bin/bash
# Segment P probe500 (muse 63694 a): WORKER_ACCEPT_MS 50->500 test build.
# Patch only the two .sa immediates feeding sa_http_server_try_ready_v2
# in sla__merged_worker (tmp_11909, tmp_11936), build-asm with ours,
# then paired same-window churn: baseline O (50) 4000, probe500 4000,
# probe500 repeat 4000 if first probe run is clean.
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL10=$SCI/test/nginx-cell10
CELL11=$SCI/test/nginx-cell11
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/ocaml-nginx/tmp-build
LOG=$CELL11/p_probe500.log
echo "P500 start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" >> "$LOG"

# 1. patch .sa copy
python3 - "$CELL10/slanginx-O.sa" "$CELL11/slanginx-P500.sa" >> "$LOG" 2>&1 <<'PY'
import sys
src=open(sys.argv[1]).read()
for old,new in [("tmp_11909 = 50","tmp_11909 = 500"),("tmp_11936 = 50","tmp_11936 = 500")]:
    assert src.count(old)==1, (old, src.count(old))
    src=src.replace(old,new)
open(sys.argv[2],'w').write(src)
print("PATCH ok 2 sites")
PY
echo "patch rc=$?" >> "$LOG"
md5sum "$CELL10/slanginx-O.sa" "$CELL11/slanginx-P500.sa" >> "$LOG" 2>&1
diff "$CELL10/slanginx-O.sa" "$CELL11/slanginx-P500.sa" >> "$LOG" 2>&1

# 2. build probe binary with ours
cd "$SCI" || exit 99
./_build/default/bin/main.exe build-asm "$CELL11/slanginx-P500.sa" -o "$CELL11/slanginx-P500.s" > "$CELL11/p500_build.log" 2>&1
echo "build-asm rc=$? $(date +%T)" >> "$LOG"
as -o "$CELL11/slanginx-P500.o" "$CELL11/slanginx-P500.s" && ld -o "$CELL11/slanginx-P500" "$CELL11/slanginx-P500.o"
echo "link rc=$?" >> "$LOG"
md5sum "$CELL11/slanginx-P500" >> "$LOG" 2>&1

run_churn() {
  BIN=$1; TAG=$2; N=$3
  cd "$CELL10/fixture" || return 99
  SLANGINX_CONFIG=ours.toml setsid nohup "$BIN" > "$CELL11/p_${TAG}_server.log" 2>&1 &
  SRVPID=$!
  echo "$SRVPID" > "$CELL11/p_${TAG}.pid"
  READY=0
  for i in $(seq 1 50); do
    if python3 -c "import socket;s=socket.create_connection(('127.0.0.1',18093),timeout=2);s.sendall(b'GET /hello.txt HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n');d=s.recv(4096);s.close();exit(0 if d.startswith(b'HTTP') else 1)" 2>/dev/null; then READY=1; break; fi
    sleep 0.2
  done
  echo "$TAG ready=$READY pid=$SRVPID" >> "$LOG"
  if [ "$READY" != "1" ]; then kill "$SRVPID" 2>/dev/null; return 1; fi
  python3 "$CELL11/churn_repro.py" 18093 "$SRVPID" "$N" "$CELL11/p_${TAG}_churn.json" > "$CELL11/p_${TAG}_churn.log" 2>&1
  echo "$TAG churn rc=$? $(head -1 "$CELL11/p_${TAG}_churn.log")" >> "$LOG"
  kill "$SRVPID" 2>/dev/null; sleep 1; kill -9 "$SRVPID" 2>/dev/null
  sleep 1
}

# 3. paired same-window: baseline 50 then probe 500
run_churn "$CELL10/slanginx-O" base50w 4000
run_churn "$CELL11/slanginx-P500" probe500 4000
FAILS=$(python3 -c "import json;print(len(json.load(open('$CELL11/p_probe500_churn.json'))['fails']))" 2>/dev/null || echo "?")
echo "probe500 fails=$FAILS" >> "$LOG"
if [ "$FAILS" = "0" ]; then
  run_churn "$CELL11/slanginx-P500" probe500b 4000
fi
md5sum "$CELL11"/p_base50w_churn.json "$CELL11"/p_probe500_churn.json "$CELL11"/p_probe500b_churn.json >> "$LOG" 2>&1
echo "P500 DONE $(date +%T)" >> "$LOG"
