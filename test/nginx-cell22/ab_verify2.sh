#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C22=$SCI/test/nginx-cell22
C12=$SCI/test/nginx-cell12
FIX=$SCI/test/nginx-cell10/fixture
RUN=$HOME/workspace/ocaml-nginx/cell8-run
export TMPDIR=$HOME/workspace/tmpdir
LOG=$C22/ab_verify.log
cp "$C22/slanginx-AB" "$RUN/slanginx-ours-cell8"
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid bash -c "echo \$\$ > $C22/abv2_reg.pid; exec $C22/slanginx-AB" > "$C22/abv2_reg_server.log" 2>&1 &
sleep 3
python3 -u "$C12/probe_range.py" 18093 abv2 > "$C22/abv2_range.log" 2>&1; echo "range2 rc=$?" >> "$LOG"; tail -3 "$C22/abv2_range.log" >> "$LOG"
kill "$(cat $C22/abv2_reg.pid)" 2>/dev/null; sleep 1
cd "$SCI/test/nginx-cell8" || exit 99
python3 run_gtdiff8.py > "$C22/abv_gtdiff.log" 2>&1; echo "gtdiff rc=$?" >> "$LOG"; grep -c PASS "$C22/abv_gtdiff.log" >> "$LOG"; grep FAIL "$C22/abv_gtdiff.log" >> "$LOG" 2>&1
python3 probe_silent.py > "$C22/abv_silent.log" 2>&1; echo "silent rc=$?" >> "$LOG"; grep SILENT "$C22/abv_silent.log" >> "$LOG"
OURS_BIN="$RUN/slanginx-ours-cell8" DUR=30 python3 w1recB_stallrepro.py > "$C22/abv_stallrepro.log" 2>&1; echo "stallrepro rc=$?" >> "$LOG"; tail -2 "$C22/abv_stallrepro.log" >> "$LOG"
python3 repro_counter.py ours > "$C22/abv_counter_ours.log" 2>&1; echo "counter ours rc=$?" >> "$LOG"; grep COUNTER "$C22/abv_counter_ours.log" >> "$LOG"
python3 repro_counter.py gt > "$C22/abv_counter_gt.log" 2>&1; echo "counter gt rc=$?" >> "$LOG"; grep COUNTER "$C22/abv_counter_gt.log" >> "$LOG"
cp "$RUN/slanginx-ours-cell8.preAB" "$RUN/slanginx-ours-cell8" 2>/dev/null
echo "ABV DONE $(date +%T)" >> "$LOG"
