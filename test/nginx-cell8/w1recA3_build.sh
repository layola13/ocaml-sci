#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99
echo "A3 dune start $(date +%T)"
dune build -j1 > "$CELL8/w1recA3_dune.log" 2>&1
echo "A3 dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$ROOT/cell8-run/slanginx-ours-w1A3.s" > "$CELL8/w1recA3_slangbuild.log" 2>&1
echo "A3 build-asm rc=$? $(date +%T)"
as -o "$ROOT/cell8-run/slanginx-ours-w1A3.o" "$ROOT/cell8-run/slanginx-ours-w1A3.s" && ld -o "$ROOT/cell8-run/slanginx-ours-w1A3" "$ROOT/cell8-run/slanginx-ours-w1A3.o"
echo "A3 link rc=$? $(date +%T)"
md5sum "$ROOT/cell8-run/slanginx-ours-w1A3"
cp "$ROOT/cell8-run/slanginx-ours-w1A3" "$ROOT/slanginx/slanginx"
echo "A3 acceptance start $(date +%T)"
( cd "$ROOT/slanginx" && timeout 600 bash scripts/acceptance.sh ) > "$CELL8/w1recA3_acceptance.log" 2>&1
echo "A3 acceptance rc=$? pass=$(grep -c '^PASS' "$CELL8/w1recA3_acceptance.log") fail=$(grep -c '^FAIL' "$CELL8/w1recA3_acceptance.log")"
cp "$ROOT/cell8-run/slanginx-ours-w1A3" "$ROOT/cell8-run/slanginx-ours-cell8"
cd "$CELL8" || exit 99
echo "A3 silent start $(date +%T)"
timeout 300 python3 probe_silent.py ours gt > w1recA3_silent.log 2>&1
echo "A3 silent rc=$? $(date +%T)"
timeout 900 python3 bench_cell8.py 3 W1_ka_small_c8 w1recA3_w1.jsonl > w1recA3_w1.log 2>&1
echo "A3 w1 rc=$? $(date +%T)"
timeout 600 python3 bench_cell8.py 2 W3_newconn w1recA3_w3.jsonl > w1recA3_w3.log 2>&1
echo "A3 w3 rc=$? $(date +%T)"
timeout 600 python3 bench_cell8.py 2 W5_conc_c64 w1recA3_w5.jsonl > w1recA3_w5.log 2>&1
echo "A3 w5 rc=$? $(date +%T)"
cp "$ROOT/cell8-run/slanginx-ours-cell8.bak" "$ROOT/cell8-run/slanginx-ours-cell8"
echo "A3 DONE $(date +%T)"
