#!/bin/sh
# Build OCaml-original emit_builtins byte oracle (verbatim subset).
set -e
cd "$(dirname "$0")"
python3 ../tools/extract_oracle.py
mkdir -p ../bin build
# dependency order: sa_types util syntax unicode_data tui_asm hpack
# dlcodec_asm quic_h3_asm dyn_loader_asm sa_regalloc emit_builtins main
ocamlopt -w -a -I src -o ../bin/oracle \
  src/sa_types.ml src/util.ml src/syntax.ml src/unicode_data.ml \
  src/tui_asm.ml src/hpack.ml src/dlcodec_asm.ml src/quic_h3_asm.ml \
  src/dyn_loader_asm.ml src/sa_regalloc.ml src/emit_builtins.ml main.ml
echo "oracle built: ../bin/oracle"
