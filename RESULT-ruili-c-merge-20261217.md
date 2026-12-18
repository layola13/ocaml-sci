# RESULT ruili-c tracked-type merge conflict (2026-12-17)

Segment: branch-merge heterogeneous tracked-type redefinition
probes + fix (registered residual from the zext and printf
segments). Self-taken under user order 2026-12-17 16:45
"不用等，主动点", reported to muse relay 60247. No 25027, no
expansion, AGENTS.md untouched, emit_asm/interpreter/flattener
untouched.

## Baseline

- Branch `ruili-c` head `7448627a260ec7006bb7f1bba5d8da1c6c0239f2`
  (stub pure-function inventory PASS), local `~/workspace/ocaml-sci`,
  clean tree, OCaml 5.3.0 / dune 3.25.0, TMPDIR under workspace.
- Suite baseline 530 passed; 0 failed (tls mtls pre-existing flaky).

## Defect

Tracked types were a linear text-order scan: a register redefined
with different types on merging branches took the textually last
definition for every use in the function, where the interpreter
follows the executed path. Manual differential (merge_zext.sa):
branch A `x = load p+0 as i8` (slot -1), branch B
`x = load p+0 as u64` (511), merge `w = zext x as u64` —
interpreter 255/511 rc=0, generated C `w = x` (mask 64) rc=1,
silent wrong answer on the i8 path. printf float/int merge
likewise passed the slot form on both paths (v=0.000000, later GP
args shifted). Straight-line redefinition had the same defect:
the first zext masked to the later redefinition's width.

No conservative single emission exists for a real conflict: no
one mask width is correct for both 255 and 511, and no one
variadic argument form serves both %f (XMM) and %d (GP). Per the
segment ruling the fix is loud Emit_error on conflict, exact
emission when the paths agree on the relevant projection.

## Probes (fail-before)

Seven new test_emit_c cases (checkpoint `4da2627`, test only):

- `merge_zext_same_bits` i8/u8 merge, zext 255 both paths — ok
  before (guard: same mask width stays emittable).
- `merge_printf_int_widths` i8/u32 merge, %ld -1/4294967295 — ok
  before (guard: integer slot form both paths).
- `merge_printf_float_widths` f32/f64 merge, %f 1.0/2.5 — ok
  before (guard: sa_f64 both paths).
- `zext_redefine_track` straight-line i8 zext then u64 redefine
  zext — FAIL code=1 before.
- `merge zext diff bits fails loudly` i8/u64 merge zext — FAIL
  before (emitted silently).
- `merge printf float/int fails loudly` f64/i64 merge printf
  extra — FAIL before.
- `loop-carried zext diff bits fails loudly` i8 before loop, u64
  in loop body, zext after — FAIL before.

Fail-before suite: 533 passed; 4 failed; 0 skipped — exactly the
4 new FAILs above (tls mtls passed this round).

## Fix

Implementation `9c313a1` (lib/emit_c.ml +193/-62):

- Tracked types are now a flow-sensitive may-analysis over the
  CFG: env_in per instruction maps a register to the set of
  types it may carry on some reaching path (join = union,
  definition = strong update, worklist fixpoint; fallible
  payload types tracked the same way). Transfer rules mirror the
  interpreter frame_ty rules set-wise, unchanged from the scan.
- zext consumer: mask width must agree across the lhs type set
  (i8/u8 merge still masks 8); disagreement raises Emit_error
  naming the conflicting types.
- printf variadic extra: all-float set converts via sa_f64,
  all-ptr set casts void*, integer/ptr mix keeps the uint64 slot
  (identical GP register bits); float mixed with non-float
  raises Emit_error.
- Per-point environments also fix straight-line redefinition
  (each zext masks to the width in force at that point).

## Pass-after

- All 7 new probes ok; manual merge_zext/merge/loop/printf-only
  .sa via build-c all fail loudly rc=1 with the conflict named
  (u64/i8, i64/f64).
- Full suite: 537 passed; 0 failed; 0 skipped (530 baseline + 7
  probes, no new failure names; tls mtls passed this round).

## Residuals

- A merge conflict is now a loud compile-time reject, not a
  correct emission: programs the interpreter runs fine (hetero-
  geneous merge feeding zext/printf) no longer build via C until
  a normalization-at-merge or referee provenance export exists.
  Registered, not guessed.
- May-analysis is path-insensitive: a conflict on infeasible
  path combinations also rejects (conservative direction only).
- emit_asm keeps the text-order scan and its registered zext
  widen / printf %f divergences; ownership with muse, untouched.
- Unchanged: weak stub sentinel semantics, core static override
  surface, GNU-flavoured generated C, repo AGENTS.md still
  records C backend deferred, muse ruling pending.

## Push

No git object push route in this shell (fine-token connector ref
API cannot upload objects). Bundle updated at
`~/workspace/ocaml-sci-ruili-c.bundle`; please muse proxy-push
branch `ruili-c` (head = RESULT commit) and ls-remote read back.
