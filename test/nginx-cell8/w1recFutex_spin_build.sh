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
SPIN_N=256 python3 "$CELL8/w1recFutex_spin-apply.py" || exit 98
echo "SPIN dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recFutex_spin_dune.log" 2>&1
echo "SPIN dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1Fspin256.s" > "$CELL8/w1recFutex_spin_slangbuild.log" 2>&1
echo "SPIN build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1Fspin256.o" "$RUN/slanginx-ours-w1Fspin256.s" && ld -o "$RUN/slanginx-ours-w1Fspin256" "$RUN/slanginx-ours-w1Fspin256.o"
echo "SPIN link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1Fspin256"
git -C "$SCI" checkout -- lib/emit_asm.ml
echo "SPIN emit_asm reverted rc=$?"
cd "$CELL8" || exit 99
echo "SPIN price start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 1200 python3 w1recFutex_spin_price.py > w1recFutex_spin_price.log 2>&1
echo "SPIN price rc=$? $(date +%T)"; tail -n 20 w1recFutex_spin_price.log
echo "SPIN BUILD DONE $(date +%T)"
