#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
RUN=$ROOT/cell8-run
cd "$CELL8" || exit 99
echo "Hfix price already done v2 (w1recHfix_price2.log)"
for i in 1 2 3; do
  echo "Hfix stallrepro$i start $(date +%T)"
  OURS_BIN="$RUN/slanginx-ours-w1H5" DUR=90 timeout 130 python3 w1recB_stallrepro.py > "w1recHfix_stallrepro$i.log" 2>&1
  echo "Hfix stallrepro$i rc=$? $(grep -E 'END' "w1recHfix_stallrepro$i.log")"
done
cp "$RUN/slanginx-ours-w1H5" "$RUN/slanginx-ours-cell8"
echo "Hfix test_sci start $(date +%T)"
timeout 900 "$SCI/_build/default/test/test_sci.exe" > "$CELL8/w1recHfix_test_sci.log" 2>&1
echo "Hfix test_sci rc=$? $(tail -n 3 "$CELL8/w1recHfix_test_sci.log" | tr '\n' ' ')"
cp "$RUN/slanginx-ours-w1H5" "$ROOT/slanginx/slanginx"
echo "Hfix acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recHfix_acceptance.log" 2>&1
echo "Hfix acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recHfix_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recHfix_acceptance.log")"
grep '^FAIL' "$CELL8/w1recHfix_acceptance.log" | head -n 10
echo "Hfix gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL8/w1recHfix_gtdiff_server.log" 2>&1 & echo $! > /tmp/w1recHfix_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL8/w1recHfix_gtdiff.log" 2>&1
echo "Hfix gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL8/w1recHfix_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL8/w1recHfix_gtdiff.log")"
kill "$(cat /tmp/w1recHfix_gtdiff.pid)" 2>/dev/null; sleep 1
echo "Hfix silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recHfix_silent.log 2>&1
echo "Hfix silent rc=$? $(date +%T)"; tail -n 6 w1recHfix_silent.log
echo "Hfix counter ours start $(date +%T)"
timeout 300 python3 repro_counter.py ours > w1recHfix_counter_ours.log 2>&1
echo "Hfix counter ours rc=$?"; cat w1recHfix_counter_ours.log
echo "Hfix counter gt start $(date +%T)"
timeout 300 python3 repro_counter.py gt > w1recHfix_counter_gt.log 2>&1
echo "Hfix counter gt rc=$?"; cat w1recHfix_counter_gt.log
echo "Hfix VERIFY DONE $(date +%T)"
