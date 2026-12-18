#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL14=$SCI/test/nginx-cell14
CELL8=$SCI/test/nginx-cell8
RUN=$HOME/workspace/ocaml-nginx/cell8-run
LOG=$CELL14/sfix_sc.log
echo "SC start $(date +%T) load=$(cut -d' ' -f1 /proc/loadavg)" > "$LOG"
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.preSfix"
cp "$CELL14/slanginx-Sfix" "$RUN/slanginx-ours-cell8"
md5sum "$RUN/slanginx-ours-cell8" >> "$LOG"
cd "$CELL8" || exit 99
timeout 900 python3 -u probe_silent.py ours gt > "$CELL14/sfix_silent.log" 2>&1; echo "silent rc=$?" >> "$LOG"; tail -3 "$CELL14/sfix_silent.log" >> "$LOG"
timeout 900 python3 -u repro_counter.py ours > "$CELL14/sfix_counter_ours.log" 2>&1; echo "counter ours rc=$?" >> "$LOG"; tail -4 "$CELL14/sfix_counter_ours.log" >> "$LOG"
timeout 900 python3 -u repro_counter.py gt > "$CELL14/sfix_counter_gt.log" 2>&1; echo "counter gt rc=$?" >> "$LOG"; tail -4 "$CELL14/sfix_counter_gt.log" >> "$LOG"
cp "$RUN/slanginx-ours-cell8.preSfix" "$RUN/slanginx-ours-cell8"
md5sum "$RUN/slanginx-ours-cell8" >> "$LOG"
echo "SC DONE $(date +%T)" >> "$LOG"
