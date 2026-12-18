#!/bin/bash
cd ~/workspace/ocaml-nginx/ocaml-sci/test/nginx-cell8
python3 bench_cell8.py 2 W1_ka_small_c8 bench_acceptfix3.jsonl
python3 bench_cell8.py 1 W2_latency_c1 bench_acceptfix3.jsonl
python3 bench_cell8.py 1 W5_conc_c64 bench_acceptfix3.jsonl
python3 bench_cell8.py 1 W3_newconn bench_acceptfix3.jsonl
echo BENCH_ACCEPTFIX3 DONE
