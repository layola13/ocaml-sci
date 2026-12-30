#!/bin/sh
# Rebuild the wasm module from the verbatim kernel C.
# Source: mainline bear-ocaml-asm=2f15a922 lib/c_float.ml kernel_source
# (byte-identical to bear-c-float-20261230=cdccb84 copy). Output name
# dot.wasm reproduces BEAR's 646-byte module size.
set -eu
clang --target=wasm32 -O3 -fno-fast-math -ffp-contract=off \
  -fno-stack-protector -nostdlib \
  -Wl,--import-memory -Wl,--no-entry -Wl,--export=sa_c_f64_dot \
  -o dot.wasm sa_c_f64_dot.c
sha256sum dot.wasm
