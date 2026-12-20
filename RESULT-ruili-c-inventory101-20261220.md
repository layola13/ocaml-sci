# RESULT inventory101 — interp expm1 mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements expm1 only, the sixteenth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91, sqrt inventory92, frexp inventory93,
acos inventory94, asin inventory95, atan
inventory96, atan2 inventory97, ceil inventory98,
cos inventory99, cosh inventory100). The other 6
(log10/log1p/pow/sinh/tan/tanh) are registered only,
not implemented; next name is log10.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory101`,
  branch `ruili-c-inventory101`, baseline inventory100
  head `32669012ded4fcd19432b5fe9e9bfa468d6850ac`
  (cosh implemented, suite 1061/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-100; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: expm1

- `lib/interp.ml` +51: expm1 arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil/cos/cosh (sa_math_expm1 is a different mirror
  name and is unchanged). One OCaml Float.expm1
  forward, errno modelled exactly where glibc sets
  it, per the host glibc C probe measured before
  implementing (errno preset 42, math_errhandling=3,
  ERANGE=34, compiled -fno-builtin so the libm entry
  itself is measured): expm1(+-0)=+-0 sign preserved,
  expm1(1)=1.7182818284590451,
  expm1(-1)=-0.63212055882855767,
  expm1(0.5)=0.64872127070012819,
  expm1(2)=6.3890560989306504,
  expm1(10)=22025.465794806718,
  expm1(-10)=-0.99995460007023751, expm1(100),
  expm1(700), expm1(709) finite,
  expm1(709.782712893384) finite near max, subnormal
  inputs pass through exactly (minimum subnormal and
  its negation, 1e-320), expm1(+-1e-10) near +-1e-10,
  expm1(-1000)=-1, expm1(-maxfinite)=-1, all errno
  untouched; expm1(+inf)=+inf, expm1(-inf)=-1, errno
  untouched; expm1(nan)=nan sign/payload preserved on
  the C end, errno untouched; finite overflow
  (expm1(710), expm1(711), expm1(maxfinite)) returns
  +inf with errno ERANGE 34.
- `lib/emit_c.ml` +4/-3: expm1 was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2/ceil/cos/cosh (inventory86-100),
  so an expm1-only program's generated C carried no
  <math.h> and expm1 was implicitly declared (measured
  under -Werror=implicit-function-declaration).
  math_present now counts expm1 as well.
- `test/test_sci.ml` +119: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 eovf=34 einf=42 enan=42 esub=42`).
  Exact points: expm1(+-0)=0, minimum subnormal
  passes through, expm1(-inf)=-1, errno untouched;
  expm1(1), expm1(-1) and expm1(2) within 1e-12 of
  the probed values; expm1(1000) +inf relation with
  errno ERANGE 34; expm1(+inf)=+inf with errno
  untouched; expm1(-nan) nan relation, errno
  untouched, payload not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_OVERFLOW, FE_INEXACT) — the interpreter does not
model them. Ulp: OCaml Float.expm1 bit-matched glibc
expm1 on every probed point (the list above; same
host libm), so no tolerance beyond the pin's 1e-12
bands was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'expm1'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of expm1). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line, at both -O1 and -O2; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1063 passed; 0 failed; 0 skipped**
  (1063 total = 1061 + 2 new pins; `emit_c expm1` /
  `interp expm1` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin/atan/atan2/ceil/cos/cosh pins
  still ok, no flaky this run). Suite and probe
  residue under the worktree cleaned, tree clean at
  closing.

## Commits

- checkpoint `40483d74dea8e4f8c21990a44303e36f055c0a6f`
  (interp expm1 + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +174/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 74
(75 - 1; expm1 now present). Remaining libm names:
6, next is log10 (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
