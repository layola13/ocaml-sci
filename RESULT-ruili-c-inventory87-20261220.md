# RESULT inventory87 — interp log mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements log only, the second name
(exp was inventory86). The other 20 (sin/floor/log2/
hypot/sqrt/frexp/acos/asin/atan/atan2/ceil/cos/cosh/
expm1/log10/log1p/pow/sinh/tan/tanh) are registered
only, not implemented; next name is sin.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory87`,
  branch `ruili-c-inventory87`, baseline inventory86
  head `30bfd02df41e930f0d82cdd0eab41a3e80420496`
  (exp implemented, suite 1032/1 tls mtls flaky).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-86; the dispatcher pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: log

- `lib/interp.ml` +39: log arm beside sa_math_log
  (the sa_math_* mirror is a different name and is
  unchanged). One OCaml log forward, plus the errno
  model measured on the host glibc with a C probe
  before implementing (errno preset 42,
  math_errhandling=3, EDOM=33, ERANGE=34): log(1)=0,
  log(e)=1, log(2)=-log(0.5)=ln2, log(10),
  log(+inf)=+inf, log(nan)=nan, subnormal inputs
  (minimum subnormal, 1e-320), minimum normal,
  maximum finite, 1e-300, 1+2^-52 and 1-2^-53 all
  finite with errno untouched; log(0)=log(-0)=-inf
  with errno ERANGE 34; log of a negative input
  (log(-1), log(-inf)) is nan with errno EDOM 33.
  The arm sets errno exactly where glibc does:
  x = 0 (either sign) sets 34, x < 0 (including -inf;
  nan compares false) sets 33.
- `lib/emit_c.ml` +5/-4: log was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp (inventory86), so a log-only
  program's generated C carried no <math.h> and log
  was implicitly declared (measured under
  -Werror=implicit-function-declaration; exp's
  math_present extension did not cover log).
  math_present now counts log as well.
- `test/test_sci.ml` +133: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 ezero=34 enegzero=34 eneg=33 eneginf=33 enan=42 einf=42 esub=42`).
  Exact point: log(1)=0; log(e)=1, log(2) and
  log(0.5) are tolerance pins (within 1e-12 of 1 /
  ln2 / -ln2), the minimum-subnormal input within
  1e-9 of -744.4400719213812, no false ulp precision;
  log(+-0)=-inf shape with ERANGE readings, log(-1)
  and log(-inf) nan relation-only with EDOM readings,
  log(nan) relation-only, payload not pinned;
  log(+inf)=+inf shape, errno untouched.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN,
bits ...0001 vs ...0000 measured; input-payload and
sign preservation through log is not pinned — glibc
returns -nan for negative inputs, the pin checks the
nan relation only); fenv flags FE_DIVBYZERO /
FE_INVALID / FE_INEXACT (the C end sets them, the
interpreter does not model them). Ulp: OCaml log
bit-matched glibc log on every probed non-nan point
(1, e, 2, 0.5, 10, +-0, -1, -inf, +inf, minimum
subnormal, 1e-320, minimum normal, maximum finite,
1e-300, 1+2^-52, 1-2^-53; same host libm), but the
pin deliberately uses tolerance at non-exact points,
so cross-libm ulp differences are not claimed away.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'log'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (plain cc still ran the expected line via the
  compiler's builtin recognition). The standalone
  glibc/OCaml probe readings are in the
  implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line; generated C now includes <math.h> and
  compiles under -Werror=implicit-function-
  declaration. Full suite, single run:
  **1035 passed; 0 failed; 0 skipped** (1033 + 2 new
  pins; `emit_c log` / `interp log` ok, exp pins
  still ok; no flaky name fired this run). Suite and
  probe residue under the worktree cleaned, tree
  clean at closing.

## Commits

- checkpoint `e681f3f` (interp log + emit_c math.h +
  dual-end pin, unproven at commit time; 3 files,
  +177/-4)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 88
(89 - 1; log now present). Remaining libm names:
20, next is sin (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
