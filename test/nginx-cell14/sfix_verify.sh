#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL12=$SCI/test/nginx-cell14
CELL11=$SCI/test/nginx-cell11
CELL8=$SCI/test/nginx-cell8
FIX=$SCI/test/nginx-cell10/fixture
RUN=$HOME/workspace/ocaml-nginx/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/tmpdir
mkdir -p "$TMPDIR" "$FIX/logs"
LOG=$CELL12/sfix_verify.log
echo "SV start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
md5sum "$CELL12/slanginx-Sfix" "$CELL12/slanginx-Sfix.sa" >> "$LOG" 2>&1
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.preS" 2>/dev/null
cp "$CELL12/slanginx-Sfix" "$RUN/slanginx-ours-cell8"
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL12/slanginx-Sfix" > "$CELL12/sfv_server.log" 2>&1 & echo $! > "$CELL12/sfv_server.pid"
sleep 3
QPID=$(cat "$CELL12/sfv_server.pid")
python3 "$CELL11/churn_repro.py" 18093 "$QPID" 4000 "$CELL12/sfv_churn1.json" > "$CELL12/sfv_churn1.log" 2>&1; echo "churn1 rc=$?" >> "$LOG"; tail -1 "$CELL12/sfv_churn1.log" >> "$LOG"
python3 "$CELL11/churn_repro.py" 18093 "$QPID" 4000 "$CELL12/sfv_churn2.json" > "$CELL12/sfv_churn2.log" 2>&1; echo "churn2 rc=$?" >> "$LOG"; tail -1 "$CELL12/sfv_churn2.log" >> "$LOG"
python3 "$CELL11/slowhead_probe.py" 18093 8 "$CELL12/sfv_slowhead.json" > "$CELL12/sfv_slowhead.log" 2>&1; echo "slowhead rc=$?" >> "$LOG"; cat "$CELL12/sfv_slowhead.json" >> "$LOG" 2>&1
kill "$QPID" 2>/dev/null
cd "$SCI" || exit 99
echo "test_sci start $(date +%T)" >> "$LOG"
TMPDIR=$HOME/workspace/tmpdir ./_build/default/test/test_sci.exe > "$CELL12/sfv_test_sci.log" 2>&1; echo "test_sci rc=$?" >> "$LOG"; tail -2 "$CELL12/sfv_test_sci.log" >> "$LOG"
cd "$CELL8" || exit 99
python3 run_gtdiff8.py > "$CELL12/sfv_gtdiff.log" 2>&1; echo "gtdiff rc=$?" >> "$LOG"; grep -c PASS "$CELL12/sfv_gtdiff.log" >> "$LOG"; grep FAIL "$CELL12/sfv_gtdiff.log" >> "$LOG" 2>&1
python3 probe_silent.py > "$CELL12/sfv_silent.log" 2>&1; echo "silent rc=$?" >> "$LOG"; grep SILENT "$CELL12/sfv_silent.log" >> "$LOG"
OURS_BIN="$RUN/slanginx-ours-cell8" DUR=30 python3 w1recB_stallrepro.py > "$CELL12/sfv_stallrepro.log" 2>&1; echo "stallrepro rc=$?" >> "$LOG"; tail -2 "$CELL12/sfv_stallrepro.log" >> "$LOG"
python3 repro_counter.py ours > "$CELL12/sfv_counter_ours.log" 2>&1; echo "counter ours rc=$?" >> "$LOG"; grep COUNTER "$CELL12/sfv_counter_ours.log" >> "$LOG"
python3 repro_counter.py gt > "$CELL12/sfv_counter_gt.log" 2>&1; echo "counter gt rc=$?" >> "$LOG"; grep COUNTER "$CELL12/sfv_counter_gt.log" >> "$LOG"
cp "$RUN/slanginx-ours-cell8.preS" "$RUN/slanginx-ours-cell8" 2>/dev/null
echo "SV DONE $(date +%T)" >> "$LOG"
