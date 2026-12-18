#!/bin/bash
# W1 recovery step1 smoke: silent counterexample + W1 paired pricing
set -u
ROOT=$HOME/workspace/ocaml-nginx
CELL8=$ROOT/ocaml-sci/test/nginx-cell8
RUN=$ROOT/cell8-run
cp "$RUN/slanginx-ours-cell8" "$RUN/slanginx-ours-cell8.bak"
cp "$RUN/slanginx-ours-w1" "$RUN/slanginx-ours-cell8"
cd "$CELL8" || exit 99
echo "W1REC silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours > w1rec_silent.log 2>&1
echo "W1REC silent rc=$? $(date +%T)"
timeout 600 python3 bench_cell8.py 2 W1_ka_small_c8 w1rec_w1.jsonl > w1rec_w1.log 2>&1
echo "W1REC w1 rc=$? $(date +%T)"
cp "$RUN/slanginx-ours-cell8.bak" "$RUN/slanginx-ours-cell8"
echo "W1REC SMOKE DONE $(date +%T)"
