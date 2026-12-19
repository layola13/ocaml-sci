#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C21=$SCI/test/nginx-cell21
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/tmpdir
mkdir -p "$TMPDIR"
LOG=$C21/aa_build_watch.log
echo "AA_BUILD start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
cd "$SCI" || exit 99
dune build -j1 >> "$LOG" 2>&1; echo "dune rc=$?" >> "$LOG"
md5sum "$C21/slanginx-AA.sa" >> "$LOG"
./_build/default/bin/main.exe build-asm "$C21/slanginx-AA.sa" -o "$C21/slanginx-AA-watch.s" >> "$LOG" 2>&1; echo "build-asm rc=$?" >> "$LOG"
as -o "$C21/slanginx-AA-watch.o" "$C21/slanginx-AA-watch.s" >> "$LOG" 2>&1; echo "as rc=$?" >> "$LOG"
ld -o "$C21/slanginx-AA-watch" "$C21/slanginx-AA-watch.o" >> "$LOG" 2>&1; echo "ld rc=$?" >> "$LOG"
md5sum "$C21/slanginx-AA-watch" >> "$LOG" 2>&1
echo "AA_BUILD DONE $(date +%T)" >> "$LOG"
