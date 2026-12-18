#!/bin/bash
# Segment Q ours stage2 gates: test_sci, acceptance, gtdiff,
# silent, stallrepro, counter, P churn/slowhead regression.
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL12=$SCI/test/nginx-cell12
CELL8=$SCI/test/nginx-cell8
CELL11=$SCI/test/nginx-cell11
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99
echo "QG test_sci start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL12/qv_test_sci.log" 2>&1
echo "QG test_sci rc=$? $(tail -n 3 "$CELL12/qv_test_sci.log" | tr '\n' ' ')"
cp "$CELL12/slanginx-Q" "$ROOT/slanginx/slanginx"
echo "QG acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL12/qv_acceptance.log" 2>&1
echo "QG acceptance rc=$? pass=$(grep -c '^PASS' "$CELL12/qv_acceptance.log") fail=$(grep -c '^FAIL' "$CELL12/qv_acceptance.log")"
grep '^FAIL' "$CELL12/qv_acceptance.log" | head -5
echo "QG gtdiff start $(date +%T)"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL12/qv_gtdiff_server.log" 2>&1 & echo $! > /tmp/qv_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL12/qv_gtdiff.log" 2>&1
echo "QG gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL12/qv_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL12/qv_gtdiff.log")"
pkill -f "^\./slanginx$" 2>/dev/null; sleep 1
cd "$CELL8" || exit 99
echo "QG silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > "$CELL12/qv_silent.log" 2>&1
echo "QG silent rc=$?"; tail -3 "$CELL12/qv_silent.log"
echo "QG stallrepro start $(date +%T)"
timeout 300 python3 repro_stall.py ours > "$CELL12/qv_stallrepro.log" 2>&1
echo "QG stallrepro rc=$?"; tail -3 "$CELL12/qv_stallrepro.log"
echo "QG counter start $(date +%T)"
timeout 300 python3 repro_counter.py ours > "$CELL12/qv_counter_ours.log" 2>&1
echo "QG counter ours rc=$?"; tail -4 "$CELL12/qv_counter_ours.log"
timeout 300 python3 repro_counter.py gt > "$CELL12/qv_counter_gt.log" 2>&1
echo "QG counter gt rc=$?"; tail -4 "$CELL12/qv_counter_gt.log"
echo "QG churn/slowhead start $(date +%T)"
cd "$CELL12/fixture" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL12/slanginx-Q" > "$CELL12/qv_churn_server.log" 2>&1 &
SRVPID=$!
echo $SRVPID > "$CELL12/qv_churn_server.pid"
sleep 3
python3 "$CELL11/churn_repro.py" 18093 "$SRVPID" 4000 "$CELL12/qv_churn.json" > "$CELL12/qv_churn.log" 2>&1
echo "QG churn rc=$?"; tail -3 "$CELL12/qv_churn.log"
python3 "$CELL11/slowhead_probe.py" 18093 8 "$CELL12/qv_slowhead.json" > "$CELL12/qv_slowhead.log" 2>&1
echo "QG slowhead rc=$?"; tail -3 "$CELL12/qv_slowhead.log"
kill "$SRVPID" 2>/dev/null; sleep 1
md5sum "$CELL12/qv_churn.json" "$CELL12/qv_slowhead.json" 2>/dev/null
echo "QG DONE $(date +%T)"
