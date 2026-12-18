#!/bin/bash
# L2 gates portion: acceptance + gtdiff + silent on L2 binary, restore L1 after.
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
RUN=$ROOT/cell8-run
cp "$RUN/slanginx-ours-w1L2" "$ROOT/slanginx/slanginx" || { echo "L2G cp FAILED"; exit 1; }
md5sum "$ROOT/slanginx/slanginx"
echo "L2G acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recL2_acceptance.log" 2>&1
echo "L2G acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recL2_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recL2_acceptance.log")"
grep '^FAIL' "$CELL8/w1recL2_acceptance.log" | head -5
echo "L2G gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recL2_gtdiff_server.log" 2>&1 & echo $! > /tmp/l2g_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recL2_gtdiff.log" 2>&1
echo "L2G gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recL2_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recL2_gtdiff.log")"
pkill -f "^\./slanginx$" 2>/dev/null; sleep 1
cd "$CELL8" || exit 99
echo "L2G silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recL2_silent.log 2>&1
echo "L2G silent rc=$?"; tail -4 w1recL2_silent.log
echo "L2G counter start $(date +%T)"
timeout 300 python3 repro_counter.py ours > w1recL2_counter_ours.log 2>&1
echo "L2G counter rc=$?"; tail -6 w1recL2_counter_ours.log
cp "$RUN/slanginx-ours-cell8.l2bak" "$RUN/slanginx-ours-cell8"
cp "$RUN/slanginx-ours-w1L1" "$ROOT/slanginx/slanginx"
md5sum "$ROOT/slanginx/slanginx" "$RUN/slanginx-ours-cell8"
echo "L2G DONE $(date +%T)"
