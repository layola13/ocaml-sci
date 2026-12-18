#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
CELL14=$SCI/test/nginx-cell14
FIX=$SCI/test/nginx-cell12/fixture
GTBIN=$HOME/workspace/ocaml-nginx/cell8-run/slanginx-gt-baseline9
LOG=$CELL14/s_probe.log
echo "SPROBE start $(date +%T)" > "$LOG"
md5sum "$CELL14/slanginx-S" "$GTBIN" >> "$LOG" 2>&1
cd "$FIX" || exit 99
SLANGINX_CONFIG=ours.toml setsid nohup "$CELL14/slanginx-S" > "$CELL14/s_probe_ours_server.log" 2>&1 & echo $! > "$CELL14/s_probe_ours.pid"
sleep 3
python3 "$CELL14/probe_cond2.py" 18093 "$CELL14/s_probe_ours.json" >> "$LOG" 2>&1; echo "ours rc=$?" >> "$LOG"
kill "$(cat "$CELL14/s_probe_ours.pid")" 2>/dev/null; sleep 1
SLANGINX_CONFIG=gt.toml setsid nohup "$GTBIN" > "$CELL14/s_probe_gt_server.log" 2>&1 & echo $! > "$CELL14/s_probe_gt.pid"
sleep 3
python3 "$CELL14/probe_cond2.py" 18094 "$CELL14/s_probe_gt.json" >> "$LOG" 2>&1; echo "gt rc=$?" >> "$LOG"
kill "$(cat "$CELL14/s_probe_gt.pid")" 2>/dev/null; sleep 1
echo "SPROBE DONE $(date +%T)" >> "$LOG"
