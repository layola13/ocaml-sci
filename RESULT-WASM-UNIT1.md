# RESULT wasm unit 1 (xiaohuoche)

Date: 2026-12-17. Branch `xiaohuoche-wasm` from bear-ocaml-asm
`a8401979d88b` (layola13/ocaml-sci), own machine, no 25027.

## Toolchain (installed locally after user release 16:57 CST)

- apt (Ubuntu 24.04 noble/universe): `ocaml` 4.14.1-1ubuntu1,
  `ocaml-dune` 3.14.0-1. `ocaml -version` = 4.14.1,
  `dune --version` = 3.14.0 (matches Sunny 56361's 27 readings).
- Node v24.22.1 pre-existing, used as wasm host for verification.
- Referee cloned read-only: layola13/sci main `c0dd0c1` sparse `src/`
  (emit_wasm encoder/sections/opcodes numbering; sci build-wasm
  itself routes LLVM/C -> zig cc, ocaml-sci emits directly).

## Baseline (bear head a840197, before wasm changes)

- `dune build -j 2`: rc=0, 68.8s wall (memory tight, -j2).
- `./_build/default/test/test_sci.exe`: **471 passed, 0 failed,
  0 skipped**, rc=0, 6m50s wall.

## Unit 1: direct wasm emitter (lib/emit_wasm.ml, 2 -> 1119 lines)

Replaces the deferred stub. wasm32 + bulk-memory, i64 value model
(ptr/i64 as BigInt across host boundary, wrap to i32 at memory ops),
dispatch-loop CFG (pc + br_table), @const data segments from 1024,
bump heap with memory.grow (release no-op this unit), env imports
for @extern, funcref table for call_indirect (table index =
function index), vtable slots store function index. Unsupported
(try/native/va_*/rdtsc/v128/ctsel/text-literal/@sys_exit) raise
Emit_error loudly. Details: docs/WASM.md.

## Verification

- `test/test_wasm.exe` (new, test/dune stanza): 9 passed, 0 failed.
- Node execution via tools/wasm_run.mjs, all rc=0:
  hello.wasm 139B "hello, saasm"; fib.wasm 322B "ok";
  vtable.wasm 395B "ok" (call_indirect through vtable);
  loop_mem.wasm 586B "ok" (new examples/loop_mem.sa: loop +
  alloc + ptr_add + load/store + memcpy/memset, sum sq 0..9=285;
  interpreter agrees rc=0).
- Full dune build after changes: rc=0 (bin/main.exe relink ~4s
  incremental). Baseline test_sci not re-run after unit 1 (only
  emit_wasm/test/dune/.gitignore/docs/examples/tools touched;
  test_wasm covers the new code path).

## Missing / next

- sa_std extern surface on wasm (host env contract beyond
  sa_print_bytes), fallible try lowering, free-list for release,
  text-literal consts, corpus survey (rosetta/js demos via node),
  wasm64 option. Push: see branch head in relay report.
