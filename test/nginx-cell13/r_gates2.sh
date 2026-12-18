#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL13=$SCI/test/nginx-cell13
CELL12=$SCI/test/nginx-cell12
CELL8=$SCI/test/nginx-cell8
RUN=$ROOT/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
LOG=$CELL13/r_gates2.log
echo "RG2 start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.preR" 2>/dev/null
cp "$CELL13/slanginx-R" "$RUN/slanginx-ours-cell8"
md5sum "$RUN/slanginx-ours-cell8" >> "$LOG" 2>&1
cd "$CELL8" || exit 99
echo "RG2 silent start $(date +%T)" >> "$LOG"
timeout 300 python3 probe_silent.py ours gt > "$CELL13/r_silent2.log" 2>&1; echo "RG2 silent rc=$?" >> "$LOG"; tail -3 "$CELL13/r_silent2.log" >> "$LOG"
echo "RG2 stall start $(date +%T)" >> "$LOG"
timeout 300 python3 repro_stall.py ours > "$CELL13/r_stall2.log" 2>&1; echo "RG2 stall rc=$?" >> "$LOG"; tail -3 "$CELL13/r_stall2.log" >> "$LOG"
echo "RG2 counter start $(date +%T)" >> "$LOG"
timeout 300 python3 repro_counter.py ours > "$CELL13/r_counter2_ours.log" 2>&1; echo "RG2 counter ours rc=$?" >> "$LOG"; tail -4 "$CELL13/r_counter2_ours.log" >> "$LOG"
timeout 300 python3 repro_counter.py gt > "$CELL13/r_counter2_gt.log" 2>&1; echo "RG2 counter gt rc=$?" >> "$LOG"; tail -4 "$CELL13/r_counter2_gt.log" >> "$LOG"
cp "$CELL12/slanginx-Q" "$RUN/slanginx-ours-cell8"
echo "RG2 cell8 binary restored to Q $(md5sum "$RUN/slanginx-ours-cell8" | cut -d' ' -f1)" >> "$LOG"
cd "$SCI" || exit 99
echo "RG2 test_sci rerun start $(date +%T)" >> "$LOG"
timeout 900 ./_build/default/test/test_sci.exe > "$CELL13/r_test_sci2.log" 2>&1; echo "RG2 test_sci rc=$? $(tail -n 3 "$CELL13/r_test_sci2.log" | tr '\n' ' ')" >> "$LOG"
grep '^FAIL' "$CELL13/r_test_sci2.log" >> "$LOG" 2>&1
echo "RG2 DONE $(date +%T)" >> "$LOG"
