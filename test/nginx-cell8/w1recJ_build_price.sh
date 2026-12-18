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

build_variant() {
  name=$1; cap=$2; wake=$3
  CAP=$cap WAKE_ONCE=$wake python3 "$CELL8/w1recJ-apply.py" || exit 98
  echo "J $name dune start $(date +%T) memavail_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')"
  dune build -j1 > "$CELL8/w1recJ_${name}_dune.log" 2>&1
  echo "J $name dune rc=$? $(date +%T)"
  ./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1${name}.s" > "$CELL8/w1recJ_${name}_slangbuild.log" 2>&1
  echo "J $name build-asm rc=$? $(date +%T)"
  as -o "$RUN/slanginx-ours-w1${name}.o" "$RUN/slanginx-ours-w1${name}.s" && ld -o "$RUN/slanginx-ours-w1${name}" "$RUN/slanginx-ours-w1${name}.o"
  echo "J $name link rc=$? $(date +%T)"
  md5sum "$RUN/slanginx-ours-w1${name}"
  git -C "$SCI" checkout -- lib/emit_asm.ml
  echo "J $name emit_asm reverted"
}

build_variant J1 16 0
build_variant J2 16 1

cd "$CELL8" || exit 99
echo "J price start $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg)"
timeout 1800 python3 w1recJ_price.py > w1recJ_price.log 2>&1
echo "J price rc=$? $(date +%T)"; tail -n 30 w1recJ_price.log
echo "J BUILD PRICE DONE $(date +%T)"
