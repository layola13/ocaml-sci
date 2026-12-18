#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL13=$SCI/test/nginx-cell13
CELL12=$SCI/test/nginx-cell12
CELL11=$SCI/test/nginx-cell11
FIX=$CELL12/fixture
LOG=$CELL13/r_strand.log
echo "RSTRAND start $(date +%T)" > "$LOG"
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL12/slanginx-Q" > "$CELL13/r_strand_server.log" 2>&1 & echo $! > "$CELL13/r_strand.pid"
sleep 3
PID=$(cat "$CELL13/r_strand.pid")
echo "server pid $PID fds_before=$(ls /proc/$PID/fd | wc -l)" >> "$LOG"
python3 "$CELL11/slowhead_probe.py" 18093 8 "$CELL13/r_strand_slowhead.json" >> "$LOG" 2>&1; echo "slowhead rc=$?" >> "$LOG"
sleep 3
echo "fds_after_probe_plus3s=$(ls /proc/$PID/fd | wc -l)" >> "$LOG"
ss -tnp 2>/dev/null | grep 18093 >> "$LOG" 2>&1
sleep 5
echo "fds_after_plus8s=$(ls /proc/$PID/fd | wc -l)" >> "$LOG"
ss -tnp 2>/dev/null | grep 18093 >> "$LOG" 2>&1
kill "$PID" 2>/dev/null; sleep 1
md5sum "$CELL13/r_strand_slowhead.json" >> "$LOG" 2>&1
echo "RSTRAND DONE $(date +%T)" >> "$LOG"
