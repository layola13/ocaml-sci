# RESULT ruili-c zext source-width alignment (2026-12-17)

Segment: emit_c zext mask width aligned to the interpreter
(registered residual from RESULT-ruili-c-20261217.md). Self-taken
under user order 2026-12-17 16:45 "不用等，主动点", reported to
muse relay 59776. No 25027, no expansion, AGENTS.md untouched.

## Baseline

- Branch `ruili-c` head `1667ed33265c4142fce7287150713866072df6f9`
  (extern runtime linking PASS), local `~/workspace/ocaml-sci`,
  OCaml 5.3.0 / dune 3.25.0.
- Suite baseline 466 passed; 0 failed (tls mtls pre-existing flaky).

## Defect

Interpreter `Op_zext` masks to the lhs tracked source width
(`mask_for_bits (prim_type_bits lhs_ty)`, lib/interp.ml); emit_c
masked to the target width. A slot holding dirty high bits above
the source width computed silently wrong in generated C: i8 load
of 0xff sign-extends to -1 in the slot, `zext b as u64` must yield
255 (interpreter) but yielded 0xffffffffffffffff (C). Same for a
u8 parameter passed 511, and assign-propagated i8 zext to u32.

## Probes (fail-before)

Four new `test_emit_c` cases, differential against the interpreter
(manual .sa runs first: interpreter rc=0, generated C rc=1 on the
three zext cases):

- `zext_i8`: i8 load 0xff, zext to u64, expect 255 — FAIL code=1.
- `zext_param_u8`: u8 param passed 511, zext to u64, expect 255 —
  FAIL code=1.
- `zext_track`: u8 load 200, add 100, zext to u64 expect 300
  (interpreter widens tracked type to u64 on add); assign-propagated
  i8, zext to u32 expect 255 — FAIL code=1.
- `conv_sext_trunc`: sext i8 -1 to i64 = -1, trunc 511 to u8 = 255,
  trunc 511 to i8 = -1, sext 511 to i8 = -1 — ok before the fix:
  sext/trunc are target-width based in both interpreter and emit_c,
  already consistent; pinned against regression.

Checkpoint `a0b55c7` (probes only).

## Fix

Implementation `c80654a` (lib/emit_c.ml +84/-6):

- `emit_function` pre-scans the body building per-register tracked
  types with the interpreter's frame_ty rules verbatim: params,
  alloc/load/atomic/cmpxchg/rmw types, borrow (const -> ptr),
  assign propagation, op result types (float/compare/conversion
  rules, plain ops widen to u64/i64 by lhs signedness), ptr_add,
  call return type + fallible payload, call_indirect i64, try_op
  payload, raw_cast/assume_* ptr, rdtsc u64.
- `op_expr` takes `~lhs_ty`; `Op_zext` masks to
  `prim_type_bits lhs_ty` (>=64 identity, <=0 yields 0, matching
  interpreter mask_for_bits). sext/trunc unchanged.

## Pass-after

- emit_c probes 17/17 ok (13 previous + 4 new).
- Manual differential: zext2/zext3/zext4/conv .sa via build-c + cc
  -Wall -Wextra, rc=0; only pre-existing unused-label warnings.
- Examples hello/fib/vtable via build-c + cc, rc=0.
- Full suite: 469 passed; 1 failed; 0 skipped (4m58s) — sole FAIL
  `tls server asm 1302 mtls openssl`, the registered pre-existing
  flaky; 466 baseline + 4 new probes, no new failure names.
  First pass-after run died at 335 ok with Sys_error "No space left
  on device": /tmp tmpfs (512M) full of suite temp dirs from
  earlier runs; cleaned own-suite residue and reran with TMPDIR
  under ~/workspace. Not a code failure.

## Residuals

- Tracked-type scan is linear text order (same approximation as
  emit_asm): a register redefined with different types on merging
  branches takes the textually last definition, where the
  interpreter follows the executed path. zext after such a merge
  can still diverge; not probed, no case in tree.
- emit_asm tracked types do not widen plain-op results to u64/i64
  (dst = lhs type verbatim), so asm zext after u8 add masks to 8
  where the interpreter masks to 64 — potential asm/interpreter
  divergence, registered here, not probed or fixed in this segment
  (out of scope).
- Unchanged: atomic ordering collapsed to seq-cst, min/max rmw
  loud reject; weak stub sentinel is a linking surface, not sa_std
  semantics; sa_fmt_f64_shortest approximation; core static
  definitions not overridden by runtime strong symbols; release
  does not free; generated C is GNU-flavoured; unused-label
  warnings; repo AGENTS.md still records C backend deferred,
  muse ruling pending.

## Push

No git object push route in this shell (fine-token connector ref
API cannot upload objects). Bundle updated at
`~/workspace/ocaml-sci-ruili-c.bundle`; please muse proxy-push
branch `ruili-c` (head = RESULT commit) and ls-remote read back.
