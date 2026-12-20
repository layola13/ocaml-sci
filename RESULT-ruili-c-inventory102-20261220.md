# RESULT inventory102 — interp log10 mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements log10 only, the seventeenth
name (exp inventory86, log inventory87, sin
inventory88, floor inventory89, log2 inventory90,
hypot inventory91, sqrt inventory92, frexp
inventory93, acos inventory94, asin inventory95,
atan inventory96, atan2 inventory97, ceil
inventory98, cos inventory99, cosh inventory100,
expm1 inventory101). The other 5
(log1p/pow/sinh/tan/tanh) are registered only, not
implemented; next name is log1p.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory102`,
  branch `ruili-c-inventory102`, baseline inventory101
  head `9a6995b2919ba572d37627b4562a971459d36050`
  (expm1 implemented, suite 1063/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-101; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: log10

- `lib/interp.ml` +47: log10 arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil/cos/cosh/expm1 (sa_math_log10 is a different
  mirror name and is unchanged). One OCaml log10
  forward, errno modelled exactly where glibc sets
  it, per the host glibc C probe measured before
  implementing (errno preset 42, math_errhandling=3,
  ERANGE=34, EDOM=33, compiled -fno-builtin so the
  libm entry itself is measured): log10(1)=0,
  log10(10)=1, log10(100)=2, log10(0.1)=-1,
  log10(2)=0.3010299956639812,
  log10(0.5)=-0.3010299956639812,
  log10(3)=0.47712125471966244,
  log10(7)=0.84509804001425681, log10(1e308)=308,
  log10(1e-308)=-308,
  log10(min subnormal)=-323.30621534311581,
  log10(+inf)=+inf, all errno untouched;
  log10(+-0)=-inf with errno ERANGE 34 (pole);
  log10(-1), log10(-10), log10(-inf) are nan with
  errno EDOM 33; log10(+-nan)=nan sign preserved on
  the C end, errno untouched. The arm models errno:
  x = 0 (either sign) sets ERANGE, x < 0 (including
  -inf, excluding nan) sets EDOM.
- `lib/emit_c.ml` +6/-3: log10 was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2/ceil/cos/cosh/expm1
  (inventory86-101), so a log10-only program's
  generated C carried no <math.h> and log10 was
  implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts log10 as well.
- `test/test_sci.ml` +117: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 ezero=34 eneg=33 einf=42 enan=42`).
  Exact points: log10(1)=0, log10(10)=1,
  log10(100)=2, log10(0.1)=-1, errno untouched;
  log10(2) and log10(0.5) within 1e-12 of the probed
  values; log10(0)=-inf relation with errno ERANGE
  34; log10(-1) nan relation with errno EDOM 33;
  log10(+inf)=+inf with errno untouched;
  log10(-nan) nan relation, errno untouched, payload
  not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_DIVBYZERO, FE_INVALID, FE_INEXACT) — the
interpreter does not model them. Ulp: OCaml log10
forwards to the same host libm, so no tolerance
beyond the pin's 1e-12 bands was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'log10'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of log10). The standalone
  glibc probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line `r=2.000000`; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1065 passed; 0 failed; 0 skipped**
  (1065 total = 1063 + 2 new pins; `emit_c log10` /
  `interp log10` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin/atan/atan2/ceil/cos/cosh/expm1
  pins still ok, no flaky this run). Suite and probe
  residue under the worktree cleaned, tree clean at
  closing.

## Commits

- checkpoint `8c2ef2589f6db352efad44719d072bed71caaac0`
  (interp log10 + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +170/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 73
(74 - 1; log10 now present). Remaining libm names:
5, next is log1p (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
