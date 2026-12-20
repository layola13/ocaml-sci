# RESULT inventory103 — interp log1p mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements log1p only, the eighteenth
name (exp inventory86, log inventory87, sin
inventory88, floor inventory89, log2 inventory90,
hypot inventory91, sqrt inventory92, frexp
inventory93, acos inventory94, asin inventory95,
atan inventory96, atan2 inventory97, ceil
inventory98, cos inventory99, cosh inventory100,
expm1 inventory101, log10 inventory102). The other 4
(pow/sinh/tan/tanh) are registered only, not
implemented; next name is pow.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory103`,
  branch `ruili-c-inventory103`, baseline inventory102
  head `520add7da05bfd072967d11cb3fbb4b23d2d16f5`
  (log10 implemented, suite 1065/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-102; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: log1p

- `lib/interp.ml` +50: log1p arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil/cos/cosh/expm1/log10 (sa_math_log1p is a
  different mirror name and is unchanged). One OCaml
  Float.log1p forward, errno modelled exactly where
  glibc sets it, per the host glibc C probe measured
  before implementing (errno preset 42,
  math_errhandling=3, ERANGE=34, EDOM=33, compiled
  -fno-builtin so the libm entry itself is measured):
  log1p(+-0)=+-0 sign preserved,
  log1p(1)=0.69314718055994529,
  log1p(2)=1.0986122886681096,
  log1p(0.5)=0.40546510810816438,
  log1p(-0.5)=-0.69314718055994529,
  log1p(10)=2.3978952727983707,
  log1p(1e308)=709.19620864216608,
  log1p(1e-10)=9.9999999995000007e-11,
  log1p(-1e-10)=-1.00000000005e-10, subnormal inputs
  pass through exactly (minimum subnormal and its
  negation), log1p(+inf)=+inf, all errno untouched;
  log1p(-1)=-inf with errno ERANGE 34 (pole);
  log1p(-2), log1p(-1.0000000001), log1p(-inf) are nan
  with errno EDOM 33; log1p(+-nan)=nan sign preserved
  on the C end, errno untouched. The arm models
  errno: x = -1 sets ERANGE, x < -1 (including -inf,
  excluding nan) sets EDOM.
- `lib/emit_c.ml` +6/-3: log1p was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2/ceil/cos/cosh/expm1/log10
  (inventory86-102), so a log1p-only program's
  generated C carried no <math.h> and log1p was
  implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts log1p as well.
- `test/test_sci.ml` +112: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 epole=34 eneg=33 einf=42 enan=42`).
  Exact points: log1p(0)=0, errno untouched;
  log1p(1), log1p(-0.5), log1p(2) within 1e-12 of the
  probed values; log1p(-1)=-inf relation with errno
  ERANGE 34; log1p(-2) nan relation with errno EDOM
  33; log1p(+inf)=+inf with errno untouched;
  log1p(-nan) nan relation, errno untouched, payload
  not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_DIVBYZERO, FE_INVALID, FE_INEXACT) — the
interpreter does not model them. Ulp: OCaml
Float.log1p forwards to the same host libm and
bit-matched glibc on every probed point, so no
tolerance beyond the pin's 1e-12 bands was needed.

## Verification

- Fail-before: minimal log1p-only probe interpreter
  rc1 `unknown extern 'log1p'`; generated C had no
  <math.h> (grep count 0) and failed
  -Werror=implicit-function-declaration (implicit
  declaration of log1p). The standalone glibc probe
  readings are in the implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line `r=0.693147`; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1067 passed; 0 failed; 0 skipped**
  (1067 total = 1065 + 2 new pins; `emit_c log1p` /
  `interp log1p` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin/atan/atan2/ceil/cos/cosh/
  expm1/log10 pins still ok, no flaky this run).
  Suite and probe residue under the worktree cleaned,
  tree clean at closing.

## Commits

- checkpoint `a8b2b52795da5eac0e57571fbf74076d8c7a8e2c`
  (interp log1p + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +167/-4)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 72
(73 - 1; log1p now present). Remaining libm names:
4, next is pow (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
