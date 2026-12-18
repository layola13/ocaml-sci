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
echo "D dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recD_prof6_dune.log" 2>&1
echo "D dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1Dprof6.s" > "$CELL8/w1recD_prof6_slangbuild.log" 2>&1
echo "D build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1Dprof6.o" "$RUN/slanginx-ours-w1Dprof6.s" && ld -o "$RUN/slanginx-ours-w1Dprof6" "$RUN/slanginx-ours-w1Dprof6.o"
echo "D link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1Dprof6"
nm "$RUN/slanginx-ours-w1Dprof6" | grep -E "sa_prof_cyc|sa_prof_n"
echo "D BUILD DONE"
