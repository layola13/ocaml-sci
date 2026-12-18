# RESULT ruili-c -0.0 literal sign fix (2026-12-18)

Segment: emit_c -0.0 literal argument sign loss (registered
residual from RESULT-ruili-c-json-20261217.md). Self-taken under
user order 2026-12-17 16:45 "不用等，主动点". No 25027, no
expansion, AGENTS.md untouched, emit_asm/interpreter untouched.

## Baseline

- Branch `ruili-c` head `b92869bfd3055ba0c08b39d7985204fe5ce84f78`
  (yaml whole-family PASS, pushed), local `~/workspace/ocaml-sci`,
  worktree clean, OCaml 5.3.0 / dune 3.25.0.
- Suite baseline 593 passed; 0 failed (tls mtls pre-existing flaky).

## Defect

`value_expr` in lib/emit_c.ml spelled every finite `Float_lit f`
as `sa_bits(%.17g)`. For f = -0.0, %.17g prints `-0`, an integer
literal in C; conversion to double yields +0.0, so the sign bit
was silently dropped in every emission position (assign, return,
call argument, fadd operand, store f64/f32 all route through the
single `value_expr` site). Interpreter printed `{"f":-0}` for the
json writer probe, generated C printed `{"f":0}`.

Same-class sweep:

- Non-finite literals already emitted exact bit patterns
  (FP_infinite/FP_nan branch): `-inf`, `1.0e999`, `-1.0e999`
  (overflow to infinity) and `-nan` verified differential-ok
  before the fix. Bare `inf`/`nan` are identifiers, not literals
  (interpreter UnknownRegister), so no positive-inf/NaN literal
  spelling exists to fix.
- Negative-literal folding is not involved: the flattener parses
  `-0.0` via `float_of_string`, sign preserved (interpreter
  reciprocal of literal -0.0 is -inf in all positions).
- Normal/subnormal %.17g spellings round-trip exactly and never
  spell as a bare signed integer except zero; integral values
  below 1e17 print as integer literals that fit int64 and convert
  back exactly, at/above 1e17 they print in exponent form.
- emit_asm has no such defect: it emits `Int64.bits_of_float f`
  directly (lib/emit_asm.ml:104). Registered as checked, no change.

## Probes (fail-before)

Two new `test_emit_c` cases, expectations verified against the
interpreter (`sa run` ok) before encoding; sign observed via
reciprocal (`fdiv 1.0, x` is -inf iff x is -0.0):

- `float_neg_zero`: -0.0 in assign/return/call-arg/fadd-operand/
  store-f64/load/store-f32/load positions all negative, `fneg
  -0.0` and `+0.0` positive — FAIL code=1 out=[err] before fix.
- `float_nonfinite_lit`: `-inf`, `1.0e999`, `-1.0e999` compare as
  infinities, `-nan` unequal to itself — ok before fix (pin).

Fail-before checkpoint
`cd30aff3631c499b2ab247bdd4b60c74e8749bea`: full suite
594 passed; 1 failed; 0 skipped, the only FAIL being
`emit_c float_neg_zero`.

## Fix

`137979db25e3d5c8923578675b503e8e0df479d4`: FP_zero joins
FP_infinite/FP_nan in the exact-bit-pattern branch of
`value_expr` (`((uint64_t)0x8000000000000000ULL)` for -0.0,
`0x0ULL` for +0.0); normal/subnormal keep `sa_bits(%.17g)`.
lib/emit_c.ml +5/-3. No other emission site formats a float
literal (grep %.17g: single site).

## Verification (pass-after)

- Manual differential: three standalone probes (positions,
  store f64/f32 + -nan, non-finite) interpreter ok and generated
  C ok, `cc -std=c99 -pedantic-errors -Wall -Wextra -O1`;
  ASan+UBSan (-fno-sanitize-recover=all, detect_leaks=0) all ok.
  No `sa_bits(-0)` remains in generated C.
- Full suite: 595 passed; 0 failed; 0 skipped (593 baseline + 2
  new cases; tls mtls passed this round). No new failure names.

## Commits

- `cd30aff3631c499b2ab247bdd4b60c74e8749bea` probes checkpoint
  (fail-before).
- `137979db25e3d5c8923578675b503e8e0df479d4` fix(emit_c): -0.0
  literal keeps its sign via exact bit pattern.
- This RESULT commit on top. Not pushed; main session pushes and
  read-backs.

## Residuals

- The json writer probe still builds -0.0 via `fmul -1.0, 0.0`
  (workaround now unnecessary, left as-is; either form is pinned
  by float_neg_zero).
- get_bool/get_i64/get_f64 empty-key interpreter crash vs C
  return 3 (json segment) still awaits ruling.
- Partial core override split, abort-vs-sentinel, AGENTS.md
  C-deferred note, emit_asm divergences unchanged.
