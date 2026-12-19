#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C22=$SCI/test/nginx-cell22
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/tmpdir
mkdir -p "$TMPDIR"
LOG=$C22/ab_build.log
echo "AB_BUILD start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
cd "$SCI" || exit 99
dune build -j1 >> "$LOG" 2>&1; echo "dune rc=$?" >> "$LOG"
md5sum "$C22/slanginx-AB.sa" >> "$LOG"
./_build/default/bin/main.exe build-asm "$C22/slanginx-AB.sa" -o "$C22/slanginx-AB.s" >> "$LOG" 2>&1; echo "build-asm rc=$?" >> "$LOG"
as -o "$C22/slanginx-AB.o" "$C22/slanginx-AB.s" >> "$LOG" 2>&1; echo "as rc=$?" >> "$LOG"
ld -o "$C22/slanginx-AB" "$C22/slanginx-AB.o" >> "$LOG" 2>&1; echo "ld rc=$?" >> "$LOG"
md5sum "$C22/slanginx-AB" >> "$LOG" 2>&1
echo "AB_BUILD DONE $(date +%T)" >> "$LOG"
