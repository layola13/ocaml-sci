#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
CELL8=$ROOT/ocaml-sci/test/nginx-cell8
RUN=$ROOT/cell8-run
cd "$CELL8" || exit 99
echo "AB step2-binary W1 start $(date +%T)"
cp "$RUN/slanginx-ours-w1" "$RUN/slanginx-ours-cell8"
timeout 900 python3 bench_cell8.py 3 W1_ka_small_c8 w1recA_w1_step2.jsonl > w1recA_w1_step2.log 2>&1
echo "AB step2 w1 rc=$? $(date +%T)"
echo "AB A-binary W1 repeat start $(date +%T)"
cp "$RUN/slanginx-ours-w1A" "$RUN/slanginx-ours-cell8"
timeout 900 python3 bench_cell8.py 3 W1_ka_small_c8 w1recA_w1_repeat.jsonl > w1recA_w1_repeat.log 2>&1
echo "AB A w1 repeat rc=$? $(date +%T)"
cp "$RUN/slanginx-ours-cell8.bak" "$RUN/slanginx-ours-cell8"
echo "AB DONE $(date +%T)"
