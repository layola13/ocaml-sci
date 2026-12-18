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
./_build/default/bin/main.exe build-asm "$ROOT/cell1/slanginx-main.sa" -o "$RUN/slanginx-ours-w1F1.s" > "$CELL8/w1recF1_slangbuild.log" 2>&1
echo "F1 build-asm rc=$? $(date +%T)"
as -o "$RUN/slanginx-ours-w1F1.o" "$RUN/slanginx-ours-w1F1.s" && ld -o "$RUN/slanginx-ours-w1F1" "$RUN/slanginx-ours-w1F1.o"
echo "F1 link rc=$? $(date +%T)"
md5sum "$RUN/slanginx-ours-w1F1" "$RUN/slanginx-ours-w1E4" 2>/dev/null
nm "$RUN/slanginx-ours-w1F1" | grep -E "resp_send_file_v2" | head -3
grep -c "Lh_send_all_dl" "$RUN/slanginx-ours-w1F1.s"
echo "F1 BUILD DONE"
