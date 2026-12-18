#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
CELL8=$ROOT/ocaml-sci/test/nginx-cell8
RUN=$ROOT/cell8-run
cp "$RUN/slanginx-ours-w1B1" "$RUN/slanginx-ours-cell8"
cd "$CELL8" || exit 99
echo "B1V w1 start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 600 python3 bench_cell8.py 3 W1_ka_small_c8 w1recB1_w1.jsonl > w1recB1_w1.log 2>&1
echo "B1V w1 rc=$? $(date +%T)"
cat w1recB1_w1.jsonl
echo "B1V silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recB1_silent.log 2>&1
echo "B1V silent rc=$? $(date +%T)"
tail -n 6 w1recB1_silent.log
echo "B1V price start $(date +%T)"
OURS_BIN="$RUN/slanginx-ours-w1B1" timeout 600 python3 w1recB_price.py > w1recB1_price.log 2>&1
cp w1recB_price.json w1recB1_price.json 2>/dev/null; cp w1recB_strace_ours.txt w1recB1_strace_ours.txt 2>/dev/null; cp w1recB_strace_gt.txt w1recB1_strace_gt.txt 2>/dev/null
echo "B1V price rc=$? $(date +%T)"
tail -n 14 w1recB1_price.log
cp "$RUN/slanginx-ours-cell8.bak" "$RUN/slanginx-ours-cell8"
echo "B1V DONE $(date +%T)"
