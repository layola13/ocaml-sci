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
echo "K1 dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recK_dune.log" 2>&1
echo "K1 dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1K1.s" > "$CELL8/w1recK_slangbuild.log" 2>&1
echo "K1 build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1K1.o" "$RUN/slanginx-ours-w1K1.s" && ld -o "$RUN/slanginx-ours-w1K1" "$RUN/slanginx-ours-w1K1.o"
echo "K1 link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1K1"
cd "$CELL8" || exit 99
echo "K price start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 1800 python3 w1recK1_price.py > w1recK1_price.log 2>&1
echo "K price rc=$? $(date +%T)"; tail -n 20 w1recK1_price.log
echo "K BUILD PRICE DONE $(date +%T)"
