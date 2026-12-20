# RESULT inventory104 — interp pow mirror (2026-12-21)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements pow only, the nineteenth
name (exp inventory86, log inventory87, sin
inventory88, floor inventory89, log2 inventory90,
hypot inventory91, sqrt inventory92, frexp
inventory93, acos inventory94, asin inventory95,
atan inventory96, atan2 inventory97, ceil
inventory98, cos inventory99, cosh inventory100,
expm1 inventory101, log10 inventory102, log1p
inventory103). The other 3 (sinh/tan/tanh) are
registered only, not implemented; next name is sinh.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory104`,
  branch `ruili-c-inventory104`, baseline inventory103
  head `e274285b4eee7d47b4a37be09888be1b902303c4`
  (log1p implemented, suite 1067/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-103; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: pow

- `lib/interp.ml` +69: pow arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil/cos/cosh/expm1/log10/log1p (sa_math_pow is a
  different mirror name and is unchanged). One OCaml
  ** forward, errno modelled exactly where glibc
  sets it, per the host glibc C probe measured before
  implementing (errno preset 42, math_errhandling=3,
  ERANGE=34, EDOM=33, compiled -fno-builtin so the
  libm entry itself is measured):
  pow(2,10)=1024, pow(2,0.5)=1.4142135623730951,
  pow(9,0.5)=3, pow(0,0)=1, pow(+-0,3/2) signed zero,
  pow(-2,3)=-8, pow(-2,2)=4, pow(1,nan)=pow(nan,0)=1,
  pow(+-1,+-inf)=1, pow(0.5,inf)=pow(2,-inf)=
  pow(inf,-2)=0, pow(2,inf)=pow(0.5,-inf)=
  pow(inf,2)=inf, pow(-inf,3)=-inf, pow(-inf,-3)=-0,
  pow(0,inf)=0, pow(2,-1074)=minimum subnormal,
  subnormal result pow(1e-160,2) inexact, all errno
  untouched; pole pow(0,-1)=inf, pow(-0,-3)=-inf,
  pow(-0,-2)=inf with errno ERANGE 34; overflow
  pow(10,400)=pow(2,1024)=inf, pow(-2,1025)=-inf
  ERANGE; underflow to zero pow(10,-400)=
  pow(2,-1075)=pow(0.5,2000)=0, pow(-10,-401)=-0
  ERANGE (subnormal-nonzero results do not set it,
  measured); domain pow(-2,0.5)=pow(-8,1/3)=
  pow(-1,+-0.5)=nan with errno EDOM 33, but
  pow(-inf,0.5)=inf and pow(-2,nan)=nan leave errno
  untouched. The arm models errno: finite x < 0 with
  finite non-integer y sets EDOM; finite x and y with
  an infinite result (pole or overflow) or a zero
  result from nonzero x (underflow) sets ERANGE.
- `lib/emit_c.ml` +5/-3: pow was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2/ceil/cos/cosh/expm1/log10/log1p
  (inventory86-103), so a pow-only program's
  generated C carried no <math.h> and pow was
  implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts pow as well.
- `test/test_sci.ml` +134: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 epole=34 edom=33 eover=34 eunder=34 einf=42 enan=42`).
  Exact points: pow(2,10)=1024, pow(-2,3)=-8,
  pow(0,0)=1, errno untouched; pow(2,0.5) within
  1e-12 of the probed value; pole pow(0,-1)=inf
  relation with errno ERANGE 34 (pole zero derived
  from the loaded errno value, see divergences);
  pow(-2,0.5) nan relation with errno EDOM 33;
  overflow pow(10,400)=inf ERANGE; underflow
  pow(10,-400)=0 ERANGE; pow(1,inf)=1, pow(inf,-2)=0,
  pow(1,nan)=pow(nan,0)=1, errno untouched, nan
  payload not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_DIVBYZERO, FE_INVALID, FE_OVERFLOW, FE_UNDERFLOW,
FE_INEXACT) — the interpreter does not model them.
Constant-argument pole errno on the C end: gcc
-O1/-O2 constant-folds pow(0,-1) to inf without
setting errno (measured; -O0 and runtime arguments
set ERANGE, and the interpreter always sets it), so
the pin derives its pole zero from a loaded errno
value. Ulp: OCaml ** forwards to the same host libm
and bit-matched glibc on every probed point, so no
tolerance beyond the pin's 1e-12 band was needed.

## Verification

- Fail-before: minimal pow-only probe interpreter
  rc1 `unknown extern 'pow'`; generated C had no
  <math.h> (grep count 0) and failed
  -Werror=implicit-function-declaration (implicit
  declaration of pow). The standalone glibc probe
  readings are in the implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line `fails=0 e1=42 epole=34 edom=33 eover=34 eunder=34 einf=42 enan=42`
  (C end at both -O1 and -O2); generated C now
  includes <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first completed run: **1069 passed; 0 failed;
  0 skipped** (1069 total = 1067 + 2 new pins;
  `emit_c pow` / `interp pow` ok, exp/log/sin/floor/
  log2/hypot/sqrt/frexp/acos/asin/atan/atan2/ceil/cos/
  cosh/expm1/log10/log1p pins still ok, no flaky this
  run). An earlier suite attempt was cut by a service
  restart before any result landed; the suite was
  rerun in the background with logs on disk. Suite
  and probe residue under the worktree cleaned, tree
  clean at closing.

## Commits

- checkpoint `803d498bcc6e4f232d03cc786e78cf464a025695`
  (interp pow + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +208/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 71
(72 - 1; pow now present). Remaining libm names:
3, next is sinh (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
