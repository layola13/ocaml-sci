#!/bin/sh
# defcache merge gate: full probe + test_sla, native only (no --run-file).
# Each step bounded by 120s. Run from repo root.
set -eu
cd "$(dirname "$0")/.."
echo "== toolchain =="; ocaml -version; dune --version
echo "== build =="
timeout 120 dune build test/sla_def_cache_test.exe test/test_sla.exe
echo "== probe (sla_def_cache_test) =="
timeout 120 ./_build/default/test/sla_def_cache_test.exe
echo "== test_sla =="
timeout 120 ./_build/default/test/test_sla.exe
echo "DEFCACHE_GATE_PASS"
