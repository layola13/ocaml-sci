#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL14=$SCI/test/nginx-cell14
CELL8=$SCI/test/nginx-cell8
LOG=$CELL14/sfix_gates.log
echo "SG start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
md5sum "$CELL14/slanginx-Sfix" >> "$LOG" 2>&1
cp "$ROOT/slanginx/slanginx" "$CELL14/slanginx-preSfix-backup" 2>/dev/null
cp "$CELL14/slanginx-Sfix" "$ROOT/slanginx/slanginx"
echo "SG acceptance start $(date +%T)" >> "$LOG"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL14/sfix_acceptance.log" 2>&1
echo "SG acceptance rc=$? pass=$(grep -c '^PASS' "$CELL14/sfix_acceptance.log") fail=$(grep -c '^FAIL' "$CELL14/sfix_acceptance.log")" >> "$LOG"
grep '^FAIL' "$CELL14/sfix_acceptance.log" | head -5 >> "$LOG"
echo "SG gtdiff start $(date +%T)" >> "$LOG"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL14/sfix_gtdiff_server.log" 2>&1 & echo $! > /tmp/sfix_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL14/sfix_gtdiff.log" 2>&1
echo "SG gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL14/sfix_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL14/sfix_gtdiff.log")" >> "$LOG"
kill "$(cat /tmp/sfix_gtdiff.pid)" 2>/dev/null; sleep 1
cd "$CELL8" || exit 99
echo "SG silent start $(date +%T)" >> "$LOG"
timeout 300 python3 probe_silent.py ours gt > "$CELL14/sfix_silent.log" 2>&1
echo "SG silent rc=$?" >> "$LOG"; tail -3 "$CELL14/sfix_silent.log" >> "$LOG"
echo "SG counter start $(date +%T)" >> "$LOG"
timeout 300 python3 repro_counter.py ours > "$CELL14/sfix_counter_ours.log" 2>&1
echo "SG counter ours rc=$?" >> "$LOG"; tail -4 "$CELL14/sfix_counter_ours.log" >> "$LOG"
cp "$CELL14/slanginx-preSfix-backup" "$ROOT/slanginx/slanginx" 2>/dev/null
echo "SG restored preS binary" >> "$LOG"
echo "SG DONE $(date +%T)" >> "$LOG"
