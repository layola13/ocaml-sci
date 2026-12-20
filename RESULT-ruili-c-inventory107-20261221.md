# RESULT inventory107 — interp tanh mirror (2026-12-21)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements tanh only, the twenty-second
and last name (exp inventory86, log inventory87, sin
inventory88, floor inventory89, log2 inventory90,
hypot inventory91, sqrt inventory92, frexp
inventory93, acos inventory94, asin inventory95,
atan inventory96, atan2 inventory97, ceil
inventory98, cos inventory99, cosh inventory100,
expm1 inventory101, log10 inventory102, log1p
inventory103, pow inventory104, sinh inventory105,
tan inventory106). The libm family is complete
here; no libm name remains.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory107`,
  branch `ruili-c-inventory107`, baseline inventory106
  head `8344f6a4aae31b7dddc8445d42ab7126199db946`
  (tan implemented, suite 1073/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-106; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: tanh

- `lib/interp.ml` +40: tanh arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil/cos/cosh/expm1/log10/log1p/pow/sinh/tan
  (sa_math_tanh is a different mirror name and is
  unchanged). One OCaml tanh forward, errno never
  touched, per the host glibc C probe measured before
  implementing (errno preset 42, math_errhandling=3,
  compiled -fno-builtin so the libm entry itself is
  measured): tanh(+-0)=+-0 signed,
  tanh(1)=0.76159415595576485, tanh(-1) negated,
  tanh(0.5)=0.46211715726000974,
  tanh(2)=0.9640275800758169,
  tanh(10)=0.99999999587769273,
  tanh(20)=tanh(100)=tanh(1e10)=tanh(1e100)=
  tanh(maxfinite)=1 exact (negatives -1 exact),
  subnormal inputs return themselves (minimum
  subnormal signed, 1e-320), tanh(+-1e-10)=+-1e-10,
  tanh(+inf)=1, tanh(-inf)=-1, tanh(nan)=nan, all
  errno untouched on every probed point.
- `lib/emit_c.ml` +4/-3: tanh was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2/ceil/cos/cosh/expm1/log10/
  log1p/pow/sinh/tan (inventory86-106), so a tanh-only
  program's generated C carried no <math.h> and tanh
  was implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts tanh as well.
- `test/test_sci.ml` +128: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 einf=42 enan=42 esub=42`).
  Exact points: tanh(+-0)=+-0 signed (reciprocal sign
  pinned), tanh(+-20)=+-1 exact, tanh(+-inf)=+-1
  exact, minimum subnormal returns itself signed
  exact, errno untouched everywhere; tanh(1) within
  1e-12 of the probed value, tanh(-1) negated;
  tanh(nan) nan relation, errno untouched, nan
  payload not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_INEXACT) — the interpreter does not model them.
Ulp: OCaml tanh forwards to the same host libm, so
no tolerance beyond the pin's 1e-12 band was needed.

## Verification

- Fail-before: minimal tanh-only probe interpreter
  rc1 `unknown extern 'tanh'`; generated C had no
  <math.h> (grep count 0) and failed
  -Werror=implicit-function-declaration (implicit
  declaration of tanh). The standalone glibc probe
  readings are in the implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line `fails=0 e1=42 einf=42 enan=42 esub=42`
  (C end at both -O1 and -O2); generated C now
  includes <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1074 passed; 1 failed; 0 skipped**
  (1075 total = 1073 + 2 new pins; `emit_c tanh` /
  `interp tanh` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin/atan/atan2/ceil/cos/cosh/
  expm1/log10/log1p/pow/sinh/tan pins still ok).
  The single failure is `emit_c core_http_client_ws`,
  a pre-existing flaky name (http_client ws family),
  unrelated to tanh. Suite and probe residue under
  the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `dd635e1077dfbb05d62f21a3c9a54153c6dfc500`
  (interp tanh + emit_c math.h
  + dual-end pin, unproven at commit time;
  3 files, +172/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 68
(69 - 1; tanh now present). Remaining libm names:
0 — the muse 73487 libm family (22 names) is
complete; next segment order awaits muse ruling
(census remainder). resweep99 closing and ococ
hello still await the user's own release.
