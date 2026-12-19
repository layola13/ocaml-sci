#!/bin/bash
set -u
SCI=$HOME/workspace/ocaml-nginx/ocaml-sci
C23=$SCI/test/nginx-cell23
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$HOME/workspace/ocaml-nginx/sci-ref
export TMPDIR=$HOME/workspace/tmpdir
mkdir -p "$TMPDIR"
LOG=$C23/ac_build.log
echo "AC_BUILD start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')" > "$LOG"
cd "$SCI" || exit 99
dune build -j1 >> "$LOG" 2>&1; echo "dune rc=$?" >> "$LOG"
md5sum "$C23/slanginx-AC.sa" >> "$LOG"
./_build/default/bin/main.exe build-asm "$C23/slanginx-AC.sa" -o "$C23/slanginx-AC.s" >> "$LOG" 2>&1; echo "build-asm rc=$?" >> "$LOG"
as -o "$C23/slanginx-AC.o" "$C23/slanginx-AC.s" >> "$LOG" 2>&1; echo "as rc=$?" >> "$LOG"
ld -o "$C23/slanginx-AC" "$C23/slanginx-AC.o" >> "$LOG" 2>&1; echo "ld rc=$?" >> "$LOG"
md5sum "$C23/slanginx-AC" >> "$LOG" 2>&1
echo "AC_BUILD DONE $(date +%T)" >> "$LOG"
