#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
RUN=$ROOT/cell8-run
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99
echo "B1 dune start $(date +%T)"
dune build -j1 > "$CELL8/w1recB1_dune.log" 2>&1
echo "B1 dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1B1.s" > "$CELL8/w1recB1_slangbuild.log" 2>&1
echo "B1 build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1B1.o" "$RUN/slanginx-ours-w1B1.s" && ld -o "$RUN/slanginx-ours-w1B1" "$RUN/slanginx-ours-w1B1.o"
echo "B1 link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1B1"
cp "$RUN/slanginx-ours-w1B1" "$RUN/slanginx-ours-cell8"
cd "$CELL8" || exit 99
echo "B1 smoke w1 start $(date +%T)"
timeout 300 python3 bench_cell8.py 1 W1_ka_small_c8 w1recB1_smoke_w1.jsonl > w1recB1_smoke_w1.log 2>&1
echo "B1 smoke w1 rc=$? $(date +%T)"
cat w1recB1_smoke_w1.jsonl
cp "$RUN/slanginx-ours-cell8.bak" "$RUN/slanginx-ours-cell8"
echo "B1 BUILD+SMOKE DONE $(date +%T)"
