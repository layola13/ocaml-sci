#!/bin/sh
# Build OCaml-original tail-subset byte oracle (verbatim slices).
set -e
cd "$(dirname "$0")"
python3 ../tools/extract_oracle.py
mkdir -p ../bin build
ocamlopt -w -a -I src -o ../bin/oracle \
  src/dlcodec_asm.ml src/quic_h3_asm.ml src/dyn_loader_asm.ml \
  src/tui_asm.ml src/tail_oracle.ml main.ml
echo "oracle built: ../bin/oracle"
