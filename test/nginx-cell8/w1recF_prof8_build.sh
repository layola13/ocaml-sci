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
echo "Fprof8 dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recF_prof8_dune.log" 2>&1
echo "Fprof8 dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1Fprof8.s" > "$CELL8/w1recF_prof8_slangbuild.log" 2>&1
echo "Fprof8 build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1Fprof8.o" "$RUN/slanginx-ours-w1Fprof8.s" && ld -o "$RUN/slanginx-ours-w1Fprof8" "$RUN/slanginx-ours-w1Fprof8.o"
echo "Fprof8 link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1Fprof8"
nm "$RUN/slanginx-ours-w1Fprof8" | grep -E "sa_prof_cyc|sa_prof_n|sa_prof_anom"
echo "FPROF8 BUILD DONE"
