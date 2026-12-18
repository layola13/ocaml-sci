#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
CELL8=$ROOT/ocaml-sci/test/nginx-cell8
RUN=$ROOT/cell8-run
cp "$RUN/slanginx-ours-w1" "$RUN/slanginx-ours-cell8"
cd "$CELL8" || exit 99
echo "W1REC2 silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1rec_silent2.log 2>&1
echo "W1REC2 silent rc=$? $(date +%T)"
timeout 900 python3 bench_cell8.py 3 W1_ka_small_c8 w1rec_w1b.jsonl > w1rec_w1b.log 2>&1
echo "W1REC2 w1 rc=$? $(date +%T)"
timeout 600 python3 bench_cell8.py 2 W3_newconn w1rec_w3.jsonl > w1rec_w3.log 2>&1
echo "W1REC2 w3 rc=$? $(date +%T)"
cp "$RUN/slanginx-ours-cell8.bak" "$RUN/slanginx-ours-cell8"
echo "W1REC2 DONE $(date +%T)"
