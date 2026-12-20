# RESULT inventory105 — interp sinh mirror (2026-12-21)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements sinh only, the twentieth
name (exp inventory86, log inventory87, sin
inventory88, floor inventory89, log2 inventory90,
hypot inventory91, sqrt inventory92, frexp
inventory93, acos inventory94, asin inventory95,
atan inventory96, atan2 inventory97, ceil
inventory98, cos inventory99, cosh inventory100,
expm1 inventory101, log10 inventory102, log1p
inventory103, pow inventory104). The other 2
(tan/tanh) are registered only, not implemented;
next name is tan.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory105`,
  branch `ruili-c-inventory105`, baseline inventory104
  head `e7cd1f64d61d386f944432d4993009e72882eb27`
  (pow implemented, suite 1069/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-104; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: sinh

- `lib/interp.ml` +49: sinh arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil/cos/cosh/expm1/log10/log1p/pow (sa_math_sinh
  is a different mirror name and is unchanged). One
  OCaml sinh forward, errno modelled exactly where
  glibc sets it, per the host glibc C probe measured
  before implementing (errno preset 42,
  math_errhandling=3, ERANGE=34, compiled -fno-builtin
  so the libm entry itself is measured):
  sinh(+-0)=+-0 signed, sinh(1)=1.1752011936438014,
  sinh(-1) negated, sinh(0.5)=0.52109530549374738,
  sinh(2)=3.626860407847019,
  sinh(10)=11013.232874703393, sinh(100), sinh(700),
  sinh(710)=1.1169973830808557e308 finite, subnormal
  inputs return themselves (minimum subnormal signed,
  1e-320), sinh(+-1e-10)=+-1e-10, all errno
  untouched; sinh(+inf)=+inf, sinh(-inf)=-inf, errno
  untouched; sinh(nan)=nan with sign/payload
  preserved on the C end, errno untouched; finite
  overflow (sinh(+-711), sinh(+-1000),
  sinh(+-maxfinite), and the boundary
  sinh(710.475860073944)) returns +-inf with the
  input's sign and errno ERANGE 34. The arm models
  errno: finite input whose result is +-inf
  (overflow) sets ERANGE.
- `lib/emit_c.ml` +4/-3: sinh was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2/ceil/cos/cosh/expm1/log10/
  log1p/pow (inventory86-104), so a sinh-only
  program's generated C carried no <math.h> and sinh
  was implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts sinh as well.
- `test/test_sci.ml` +138: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 eovf=34 einf=42 enan=42 esub=42`).
  Exact points: sinh(+-0)=+-0 signed (reciprocal sign
  pinned), errno untouched; sinh(1) and sinh(2)
  within 1e-12 of the probed values, sinh(-1)
  negated; overflow sinh(+-1000)=+-inf with errno
  ERANGE 34; sinh(+-inf)=+-inf, errno untouched;
  sinh(nan) nan relation, errno untouched, nan
  payload not pinned; minimum subnormal returns
  itself signed exact.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_OVERFLOW, FE_INEXACT) — the interpreter does not
model them. Ulp: OCaml sinh forwards to the same
host libm and bit-matched glibc on every probed
point, so no tolerance beyond the pin's 1e-12 band
was needed.

## Verification

- Fail-before: minimal sinh-only probe interpreter
  rc1 `unknown extern 'sinh'`; generated C had no
  <math.h> (grep count 0) and failed
  -Werror=implicit-function-declaration (implicit
  declaration of sinh). The standalone glibc probe
  readings are in the implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line `fails=0 e1=42 eovf=34 einf=42 enan=42 esub=42`
  (C end at both -O1 and -O2); generated C now
  includes <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: 1069 passed, 2 failed — both new sinh
  pins, caused by a double-escaped newline in the
  pin's @const format string (output carried a literal
  backslash-n); fixed and the checkpoint amended.
  Full suite rerun: **1071 passed; 0 failed;
  0 skipped** (1071 total = 1069 + 2 new pins;
  `emit_c sinh` / `interp sinh` ok, exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil/cos/cosh/expm1/log10/log1p/pow pins still ok,
  no flaky this run). Suite and probe residue under
  the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `27884b7270ebdd5f339da9300810d83c62248c77`
  (interp sinh + emit_c math.h
  + dual-end pin, unproven at commit time, amended
  once for the pin escape fix; 3 files, +191/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 70
(71 - 1; sinh now present). Remaining libm names:
2, next is tan (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
