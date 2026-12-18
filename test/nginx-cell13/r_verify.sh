#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL13=$SCI/test/nginx-cell13
CELL12=$SCI/test/nginx-cell12
CELL11=$SCI/test/nginx-cell11
CELL8=$SCI/test/nginx-cell8
FIX=$CELL12/fixture
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
LOG=$CELL13/r_verify.log
echo "RV start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
cd "$SCI" || exit 99
dune build -j1 > "$CELL13/r_dune.log" 2>&1; echo "RV dune rc=$? $(date +%T)" >> "$LOG"
./_build/default/bin/main.exe build-asm "$CELL12/slanginx-Q.sa" -o "$CELL13/slanginx-R.s" > "$CELL13/r_buildasm.log" 2>&1 || { echo "RV build-asm FAILED" >> "$LOG"; tail -5 "$CELL13/r_buildasm.log" >> "$LOG"; exit 1; }
as -o "$CELL13/slanginx-R.o" "$CELL13/slanginx-R.s" && ld -o "$CELL13/slanginx-R" "$CELL13/slanginx-R.o" || { echo "RV link FAILED" >> "$LOG"; exit 1; }
md5sum "$CELL13/slanginx-R" "$CELL12/slanginx-Q" >> "$LOG" 2>&1
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL13/slanginx-R" > "$CELL13/r_server.log" 2>&1 & echo $! > "$CELL13/r_server.pid"
sleep 3
PID=$(cat "$CELL13/r_server.pid")
echo "RV server pid $PID fds_before=$(ls /proc/$PID/fd | wc -l)" >> "$LOG"
for i in 1 2 3; do
  python3 "$CELL11/slowhead_probe.py" 18093 8 "$CELL13/r_slowhead$i.json" >> "$LOG" 2>&1; echo "RV slowhead$i rc=$?" >> "$LOG"
done
python3 "$CELL13/drip_extra_probe.py" 18093 "$CELL13/r_extra.json" >> "$LOG" 2>&1; echo "RV extra rc=$?" >> "$LOG"
sleep 3
echo "RV fds_after=$(ls /proc/$PID/fd | wc -l)" >> "$LOG"
ss -tnp 2>/dev/null | grep 18093 >> "$LOG" 2>&1
python3 "$CELL12/probe_range.py" 18093 oursR > "$CELL13/r_range.log" 2>&1; echo "RV range rc=$?" >> "$LOG"
cp "$FIX/probe_range_oursR.json" "$CELL13/" 2>/dev/null
md5sum "$CELL13/probe_range_oursR.json" "$CELL12/probe_range_gtQ2.json" >> "$LOG" 2>&1
python3 "$CELL11/churn_repro.py" 18093 "$PID" 4000 "$CELL13/r_churn1.json" > "$CELL13/r_churn1.log" 2>&1; echo "RV churn1 rc=$?" >> "$LOG"; tail -1 "$CELL13/r_churn1.log" >> "$LOG"
python3 "$CELL11/churn_repro.py" 18093 "$PID" 4000 "$CELL13/r_churn2.json" > "$CELL13/r_churn2.log" 2>&1; echo "RV churn2 rc=$?" >> "$LOG"; tail -1 "$CELL13/r_churn2.log" >> "$LOG"
kill "$PID" 2>/dev/null; sleep 1
cd "$SCI" || exit 99
echo "RV test_sci start $(date +%T)" >> "$LOG"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL13/r_test_sci.log" 2>&1; echo "RV test_sci rc=$? $(tail -n 3 "$CELL13/r_test_sci.log" | tr '\n' ' ')" >> "$LOG"
cp "$CELL13/slanginx-R" "$ROOT/slanginx/slanginx"
echo "RV acceptance start $(date +%T)" >> "$LOG"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL13/r_acceptance.log" 2>&1
echo "RV acceptance rc=$? pass=$(grep -c '^PASS' "$CELL13/r_acceptance.log") fail=$(grep -c '^FAIL' "$CELL13/r_acceptance.log")" >> "$LOG"
grep '^FAIL' "$CELL13/r_acceptance.log" | head -5 >> "$LOG"
echo "RV gtdiff start $(date +%T)" >> "$LOG"
( cd "$ROOT/slanginx" && setsid nohup ./slanginx > "$CELL13/r_gtdiff_server.log" 2>&1 & echo $! > /tmp/r_gtdiff.pid )
sleep 2
( cd "$ROOT/slanginx" && timeout 300 python3 "$SCI/test/nginx-cell4/probe_gtdiff.py" ) > "$CELL13/r_gtdiff.log" 2>&1
echo "RV gtdiff rc=$? pass=$(grep -c 'PASS' "$CELL13/r_gtdiff.log") fail=$(grep -c 'FAIL' "$CELL13/r_gtdiff.log")" >> "$LOG"
pkill -f "^\./slanginx$" 2>/dev/null; sleep 1
cd "$CELL8" || exit 99
echo "RV silent start $(date +%T)" >> "$LOG"
timeout 300 python3 probe_silent.py ours gt > "$CELL13/r_silent.log" 2>&1; echo "RV silent rc=$?" >> "$LOG"; tail -3 "$CELL13/r_silent.log" >> "$LOG"
echo "RV stall start $(date +%T)" >> "$LOG"
timeout 300 python3 repro_stall.py ours > "$CELL13/r_stallrepro.log" 2>&1; echo "RV stall rc=$?" >> "$LOG"; tail -3 "$CELL13/r_stallrepro.log" >> "$LOG"
echo "RV counter start $(date +%T)" >> "$LOG"
timeout 300 python3 repro_counter.py ours > "$CELL13/r_counter_ours.log" 2>&1; echo "RV counter ours rc=$?" >> "$LOG"; tail -4 "$CELL13/r_counter_ours.log" >> "$LOG"
timeout 300 python3 repro_counter.py gt > "$CELL13/r_counter_gt.log" 2>&1; echo "RV counter gt rc=$?" >> "$LOG"; tail -4 "$CELL13/r_counter_gt.log" >> "$LOG"
md5sum "$CELL13"/r_slowhead*.json "$CELL13/r_extra.json" "$CELL13"/r_churn*.json >> "$LOG" 2>&1
echo "RV DONE $(date +%T)" >> "$LOG"
