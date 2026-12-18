#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL13=$SCI/test/nginx-cell13
CELL12=$SCI/test/nginx-cell12
CELL11=$SCI/test/nginx-cell11
FIX=$CELL12/fixture
GTBIN=$HOME/workspace/ocaml-nginx/cell8-run/slanginx-gt-baseline9
LOG=$CELL13/r_base.log
echo "RBASE start $(date +%T)" > "$LOG"
md5sum "$CELL12/slanginx-Q" "$GTBIN" >> "$LOG" 2>&1
cd "$FIX" || exit 99
# ours arm
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL12/slanginx-Q" > "$CELL13/r_base_ours_server.log" 2>&1 & echo $! > "$CELL13/r_base_ours.pid"
sleep 3
python3 "$CELL11/slowhead_probe.py" 18093 8 "$CELL13/r_base_ours_slowhead.json" >> "$LOG" 2>&1; echo "ours slowhead rc=$?" >> "$LOG"
python3 "$CELL13/drip_extra_probe.py" 18093 "$CELL13/r_base_ours_extra.json" >> "$LOG" 2>&1; echo "ours extra rc=$?" >> "$LOG"
kill "$(cat "$CELL13/r_base_ours.pid")" 2>/dev/null; sleep 1
# GT arm
SLANGINX_CONFIG=gt.toml setsid nohup "$GTBIN" > "$CELL13/r_base_gt_server.log" 2>&1 & echo $! > "$CELL13/r_base_gt.pid"
sleep 3
python3 "$CELL11/slowhead_probe.py" 18094 8 "$CELL13/r_base_gt_slowhead.json" >> "$LOG" 2>&1; echo "gt slowhead rc=$?" >> "$LOG"
python3 "$CELL13/drip_extra_probe.py" 18094 "$CELL13/r_base_gt_extra.json" >> "$LOG" 2>&1; echo "gt extra rc=$?" >> "$LOG"
kill "$(cat "$CELL13/r_base_gt.pid")" 2>/dev/null; sleep 1
md5sum "$CELL13"/r_base_*.json >> "$LOG" 2>&1
echo "RBASE DONE $(date +%T)" >> "$LOG"
