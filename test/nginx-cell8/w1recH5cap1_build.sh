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
echo "H5cap1 dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
dune build -j1 > "$CELL8/w1recH5_dune.log" 2>&1
echo "H5cap1 dune rc=$? $(date +%T)"
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1H5cap1.s" > "$CELL8/w1recH5_slangbuild.log" 2>&1
echo "H5cap1 build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1H5cap1.o" "$RUN/slanginx-ours-w1H5cap1.s" && ld -o "$RUN/slanginx-ours-w1H5cap1" "$RUN/slanginx-ours-w1H5cap1.o"
echo "H5cap1 link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1H5cap1"
echo "H5cap1 BUILD DONE"
