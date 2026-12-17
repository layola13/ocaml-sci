#!/bin/bash
# W1 recovery step1: poll-probe recycled claim build + smoke
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99
echo "W1REC dune build start $(date +%T)"
dune build -j1 > "$CELL8/w1rec_dune.log" 2>&1
echo "W1REC dune rc=$? $(date +%T)"
MAIN=$SCI/_build/default/bin/main.exe
$MAIN build-asm "$ROOT/slanginx/src/main.sla" -o "$ROOT/cell8-run/slanginx-ours-w1.s" > "$CELL8/w1rec_slangbuild.log" 2>&1
echo "W1REC build-asm rc=$? $(date +%T)"
as -o "$ROOT/cell8-run/slanginx-ours-w1.o" "$ROOT/cell8-run/slanginx-ours-w1.s" && ld -o "$ROOT/cell8-run/slanginx-ours-w1" "$ROOT/cell8-run/slanginx-ours-w1.o"
echo "W1REC link rc=$? $(date +%T)"
md5sum "$ROOT/cell8-run/slanginx-ours-w1" "$ROOT/cell8-run/slanginx-ours-cell8"
echo "W1REC DONE $(date +%T)"
