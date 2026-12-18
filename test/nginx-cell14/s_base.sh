#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL14=$SCI/test/nginx-cell14
CELL13=$SCI/test/nginx-cell13
CELL12=$SCI/test/nginx-cell12
FIX=$CELL12/fixture
GTBIN=$HOME/workspace/ocaml-nginx/cell8-run/slanginx-gt-baseline9
LOG=$CELL14/s_base.log
echo "SBASE start $(date +%T)" > "$LOG"
md5sum "$CELL13/slanginx-R" "$GTBIN" >> "$LOG" 2>&1
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL13/slanginx-R" > "$CELL14/s_base_ours_server.log" 2>&1 & echo $! > "$CELL14/s_base_ours.pid"
sleep 3
python3 "$CELL14/probe_cond.py" 18093 "$CELL14/s_base_ours.json" >> "$LOG" 2>&1; echo "ours rc=$?" >> "$LOG"
kill "$(cat "$CELL14/s_base_ours.pid")" 2>/dev/null; sleep 1
SLANGINX_CONFIG=gt.toml setsid nohup "$GTBIN" > "$CELL14/s_base_gt_server.log" 2>&1 & echo $! > "$CELL14/s_base_gt.pid"
sleep 3
python3 "$CELL14/probe_cond.py" 18094 "$CELL14/s_base_gt.json" >> "$LOG" 2>&1; echo "gt rc=$?" >> "$LOG"
kill "$(cat "$CELL14/s_base_gt.pid")" 2>/dev/null; sleep 1
md5sum "$CELL14"/s_base_*.json >> "$LOG" 2>&1
echo "SBASE DONE $(date +%T)" >> "$LOG"
