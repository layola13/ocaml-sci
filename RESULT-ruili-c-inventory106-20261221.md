# RESULT inventory106 — interp tan mirror (2026-12-21)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements tan only, the twenty-first
name (exp inventory86, log inventory87, sin
inventory88, floor inventory89, log2 inventory90,
hypot inventory91, sqrt inventory92, frexp
inventory93, acos inventory94, asin inventory95,
atan inventory96, atan2 inventory97, ceil
inventory98, cos inventory99, cosh inventory100,
expm1 inventory101, log10 inventory102, log1p
inventory103, pow inventory104, sinh inventory105).
The other 1 (tanh) is registered only, not
implemented; next name is tanh.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory106`,
  branch `ruili-c-inventory106`, baseline inventory105
  head `837e44f9d9da6422d60fcc1b69e37a496dcdac04`
  (sinh implemented, suite 1071/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-105; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: tan

- `lib/interp.ml` +49: tan arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil/cos/cosh/expm1/log10/log1p/pow/sinh
  (sa_math_tan is a different mirror name and is
  unchanged). One OCaml tan forward, errno modelled
  exactly where glibc sets it, per the host glibc C
  probe measured before implementing (errno preset 42,
  math_errhandling=3, EDOM=33, compiled -fno-builtin
  so the libm entry itself is measured):
  tan(+-0)=+-0 signed, tan(1)=1.5574077246549023,
  tan(-1) negated, tan(0.5)=0.54630248984379048,
  tan(2)=-2.1850398632615189,
  tan(pi/4 approx)=0.99999999999999989,
  tan(pi/2 approx)=16331239353195370 finite,
  tan(10)=0.64836082745908663,
  tan(100)=-0.58721391515692911, large arguments
  reduce (tan(1e10), tan(1e100),
  tan(+-maxfinite)=-/+0.0049620158744448951),
  subnormal inputs return themselves (minimum
  subnormal signed, 1e-320), tan(+-1e-10)=+-1e-10,
  all errno untouched; tan(nan)=nan with sign/payload
  preserved on the C end, errno untouched;
  tan(+inf)=tan(-inf)=nan with errno EDOM 33.
  The arm models errno: infinite input (either sign)
  sets EDOM.
- `lib/emit_c.ml` +5/-3: tan was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2/ceil/cos/cosh/expm1/log10/
  log1p/pow/sinh (inventory86-105), so a tan-only
  program's generated C carried no <math.h> and tan
  was implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts tan as well.
- `test/test_sci.ml` +124: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 einf=33 enan=42 esub=42`).
  Exact points: tan(+-0)=+-0 signed (reciprocal sign
  pinned), errno untouched; tan(1) within 1e-12 of
  the probed value, tan(-1) negated, tan(pi/4 approx)
  within 1e-12 of 1; tan(+-inf)=nan relation with
  errno EDOM 33; tan(nan) nan relation, errno
  untouched, nan payload not pinned; minimum
  subnormal returns itself signed exact.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_INVALID for +-inf, FE_INEXACT) — the interpreter
does not model them. Ulp: OCaml tan forwards to the
same host libm and bit-matched glibc on every probed
point, so no tolerance beyond the pin's 1e-12 band
was needed.

## Verification

- Fail-before: minimal tan-only probe interpreter
  rc1 `unknown extern 'tan'`; generated C had no
  <math.h> (grep count 0) and failed
  -Werror=implicit-function-declaration (implicit
  declaration of tan). The standalone glibc probe
  readings are in the implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line `fails=0 e1=42 einf=33 enan=42 esub=42`
  (C end at both -O1 and -O2); generated C now
  includes <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1073 passed; 0 failed; 0 skipped**
  (1073 total = 1071 + 2 new pins; `emit_c tan` /
  `interp tan` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin/atan/atan2/ceil/cos/cosh/
  expm1/log10/log1p/pow/sinh pins still ok, no flaky
  this run). Suite and probe residue under the
  worktree cleaned, tree clean at closing.

## Commits

- checkpoint `689be69be0615648ce0762951def1de6bd53d808`
  (interp tan + emit_c math.h
  + dual-end pin, unproven at commit time;
  3 files, +178/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 69
(70 - 1; tan now present). Remaining libm names:
1, next is tanh (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
