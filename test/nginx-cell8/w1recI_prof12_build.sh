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
python3 "$CELL8/w1recI-prof12-patch.py" || exit 98
echo "Iprof12 dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recI_prof12_dune.log" 2>&1
echo "Iprof12 dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1Iprof12.s" > "$CELL8/w1recI_prof12_slangbuild.log" 2>&1
echo "Iprof12 build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1Iprof12.o" "$RUN/slanginx-ours-w1Iprof12.s" && ld -o "$RUN/slanginx-ours-w1Iprof12" "$RUN/slanginx-ours-w1Iprof12.o"
echo "Iprof12 link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1Iprof12"
nm "$RUN/slanginx-ours-w1Iprof12" | grep -E "sa_prof_cyc|sa_prof_n"
git -C "$SCI" checkout -- lib/emit_asm.ml
echo "Iprof12 emit_asm reverted"
echo "IPROF12 BUILD DONE"
