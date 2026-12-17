#!/bin/bash
set -u
ROOT=$HOME/workspace/ocaml-nginx
SCI=$ROOT/ocaml-sci
CELL8=$SCI/test/nginx-cell8
export PATH=$HOME/.opam/5.3.0/bin:$PATH
export SA_STD_PATH=$ROOT/sci-ref
export TMPDIR=$ROOT/tmp-build
mkdir -p "$TMPDIR"
cd "$SCI" || exit 99
echo "STEP3 dune start $(date +%T)"
dune build -j1 > "$CELL8/w1rec3_dune.log" 2>&1
echo "STEP3 dune rc=$? $(date +%T)"
echo "STEP3 test_sci start $(date +%T)"
./_build/default/test/test_sci.exe > "$CELL8/w1rec3_test_sci.log" 2>&1
echo "STEP3 test_sci rc=$? $(date +%T)"
tail -n 3 "$CELL8/w1rec3_test_sci.log"
echo "STEP3 sample start $(date +%T)"
python3 "$CELL8/w1rec_sample3.py" > "$CELL8/w1rec3_sample.log" 2>&1
echo "STEP3 sample rc=$? $(date +%T)"
tail -n 40 "$CELL8/w1rec3_sample.log"
echo "STEP3 DONE $(date +%T)"
