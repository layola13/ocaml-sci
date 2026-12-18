#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL10=$SCI/test/nginx-cell10
echo "G2 start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
cp "$CELL10/slanginx-O" "$ROOT/slanginx/slanginx"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL10/ov2_acceptance.log" 2>&1
echo "G2 acceptance rc=$? pass=$(grep -c '^PASS' "$CELL10/ov2_acceptance.log") fail=$(grep -c '^FAIL' "$CELL10/ov2_acceptance.log")"
grep '^FAIL' "$CELL10/ov2_acceptance.log" | head -5
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL10/ov2_gtdiff_server.log" 2>&1 & echo $! > /tmp/ov2_gtdiff.pid )
sleep 3
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL10/ov2_gtdiff.log" 2>&1
echo "G2 gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL10/ov2_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL10/ov2_gtdiff.log")"
grep FAIL "$CELL10/ov2_gtdiff.log" | head -3
pkill -f "^\./slanginx$" 2>/dev/null; sleep 1
echo "G2 DONE $(date +%T)"
