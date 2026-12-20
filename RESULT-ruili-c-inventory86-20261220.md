# RESULT inventory86 — interp exp mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements exp only, the first name.
The other 21 (log/sin/floor/log2/hypot/sqrt/frexp/
acos/asin/atan/atan2/ceil/cos/cosh/expm1/log10/
log1p/pow/sinh/tan/tanh) are registered only, not
implemented; next name is log.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory86`,
  branch `ruili-c-inventory86`, baseline inventory85
  head `99b7ca467c7394efc1e24994c7c6d8abf7854064`
  (setsid implemented, suite 1031/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-85; the dispatcher pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: exp

- `lib/interp.ml` +35: exp arm beside sa_math_exp
  (the sa_math_* mirror is a different name and is
  unchanged). One OCaml exp forward, plus the errno
  model measured on the host glibc with a C probe
  before implementing (errno preset 42,
  math_errhandling=3, ERANGE=34): exp(0)=exp(-0)=1,
  exp(1)=e, exp(+inf)=+inf, exp(-inf)=0, exp(nan)=nan,
  all errno untouched; finite overflow (exp(1000))
  returns +inf with errno ERANGE; underflow to zero
  (exp(-1000)) returns 0 with ERANGE; a nonzero
  subnormal result (exp(-745), the minimum subnormal
  4.9406564584124654e-324) leaves errno untouched.
  The arm sets errno 34 exactly where glibc does:
  finite input whose result is +inf (overflow) or 0
  (underflow to zero; exp(x)>0 for finite x, so a zero
  result is always underflow).
- `lib/emit_c.ml` +9/-3: exp was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names, so an exp-only program's generated C carried
  no <math.h> and exp was implicitly declared
  (measured under -Werror=implicit-function-
  declaration). math_present now counts exp; the
  emitted -lm link-note comment is reworded to cover
  libm-direct names as the family advances.
- `test/test_sci.ml` +122: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e0=42 e1=42 eover=34 eunder=34 esub=42 enan=42 einf=42`).
  Exact points: exp(0)=exp(-0)=1, exp(-inf)=0,
  overflow/underflow/subnormal shapes above with
  errno readings; exp(1) and exp(-2) are tolerance
  pins (within 1e-12 of e / e^-2), no false ulp
  precision; exp(nan) is relation-only
  (fcmp_eq r,r = 0), payload not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
input-payload preservation through exp is not pinned);
fenv flags FE_OVERFLOW/FE_UNDERFLOW/FE_INEXACT (the C
end sets them, the interpreter does not model them).
Ulp: OCaml exp bit-matched glibc exp on every probed
finite/inf point (0, -0, 1, -2, 0.5, 10, -10, 100,
700, 709, 709.7, 709.78, 710, 1000, -700, -708,
-708.39, -708.4, -709, -740, -744, -745, -745.13,
-746, -1000, +inf, -inf; same host libm), but the pin
deliberately uses tolerance at non-exact points, so
cross-libm ulp differences are not claimed away.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'exp'`; generated C had no <math.h> and failed
  -Werror=implicit-function-declaration (plain cc
  still ran the expected line via the compiler's
  builtin recognition). The standalone glibc/OCaml
  probe readings are in the implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line; generated C now includes <math.h> and
  compiles under -Werror=implicit-function-
  declaration. First full suite run: 1030 passed,
  3 failed — the two new exp pins failed on a
  pin-format escape (literal \n in the output vs a
  newline in the expected string; the values and
  errno readings were already the expected line),
  fixed in the pin and amended into the checkpoint,
  plus `tls server asm 1302 mtls openssl`, the known
  tls flaky name (inventory84; it passed in the
  second run). Second full suite run: 1031 passed,
  2 failed (`emit_c core_http_client`,
  `emit_c core_http_client_sse`, both ok in the first
  run; the exp pins both ok). Third full suite run:
  **1032 passed; 1 failed; 0 skipped**, the one
  failure `tls server asm 1302 mtls openssl` again
  (it passed in the second run, as http_client/sse
  passed in the first and third): the failing set
  rotates across runs on identical code, all three
  names are the known tls/http flaky class, none
  touches exp (`emit_c exp` / `interp exp` ok in
  runs two and three; 1031 + 2 new pins = 1033
  total). Suite and probe residue under the worktree
  cleaned, tree clean at closing.

## Commits

- checkpoint `f8027ae` (interp exp + emit_c math.h +
  dual-end pin, unproven at commit time; 3 files,
  +166/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 89
(90 - 1; exp now present). Remaining libm names:
21, next is log (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
