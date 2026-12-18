#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx; SCI=$ROOT/ocaml-sci; CELL8=$SCI/test/nginx-cell8; RUN=$ROOT/cell8-run
kill 9127 2>/dev/null; sleep 1
cp "$RUN/slanginx-ours-w1B3" "$ROOT/slanginx/slanginx" && echo "cp rc=0 $(md5sum $ROOT/slanginx/slanginx)"
echo "reaccept start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recB3_acceptance2.log" 2>&1
echo "reaccept rc=$? pass=$(grep -c '^PASS' $CELL8/w1recB3_acceptance2.log) fail=$(grep -c '^FAIL' $CELL8/w1recB3_acceptance2.log)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recB3_gtdiff2_server.log" 2>&1 & echo $! > /tmp/w1recB3_gtdiff2.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recB3_gtdiff2.log" 2>&1
echo "regtdiff rc=$? pass=$(grep -c 'PASS' $CELL8/w1recB3_gtdiff2.log) fail=$(grep -c 'FAIL' $CELL8/w1recB3_gtdiff2.log)"
kill "$(cat /tmp/w1recB3_gtdiff2.pid)" 2>/dev/null
echo "REACCEPT DONE $(date +%T)"
