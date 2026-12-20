# RESULT inventory97 — interp atan2 mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements atan2 only, the twelfth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91, sqrt inventory92, frexp inventory93,
acos inventory94, asin inventory95, atan
inventory96). The other 10 (ceil/cos/cosh/expm1/
log10/log1p/pow/sinh/tan/tanh) are registered only,
not implemented; next name is ceil.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory97`,
  branch `ruili-c-inventory97`, baseline inventory96
  head `f9d82a4e69164124ce4d248a6895ba2f837bdce4`
  (atan implemented, suite 1052/1 tls flaky).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-96; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: atan2

- `lib/interp.ml` +40: atan2 arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan
  (sa_math_atan2 is a different mirror name and is
  unchanged). One OCaml atan2 forward, errno never
  touched, per the host glibc C probe measured before
  implementing (errno preset 42, math_errhandling=3):
  quadrants atan2(+-1,+-1)=+-pi/4 / +-3pi/4,
  atan2(+-0,-1)=+-pi, atan2(+-1,+-0)=+-pi/2,
  atan2(+-0,+-0) signed pi/zero forms,
  atan2(0.5,0.5), atan2(+-2,+-3), atan2(0.1,0.2),
  atan2(10,1), atan2(1,10), atan2(+-100,-1),
  atan2(3,0.5), atan2(+-0.75,-0.25),
  atan2(1e308,+-1e308), atan2(1e-308,1e-308),
  atan2(minimum subnormal,1)=minimum subnormal,
  atan2(1,minimum subnormal)=pi/2, atan2(+-inf,
  finite)=+-pi/2, atan2(finite,+inf) signed zero,
  atan2(finite,-inf) signed pi, atan2(+-inf,+-inf)=
  +-pi/4 / +-3pi/4, all errno untouched (atan2 has
  no domain or range error); atan2(nan,x) and
  atan2(y,nan) nan with errno untouched.
- `lib/emit_c.ml` +5/-4: atan2 was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan (inventory86-96), so an atan2-only
  program's generated C carried no <math.h> and atan2
  was implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts atan2 as well.
- `test/test_sci.ml` +271: one dual-end pin (emit_c +
  interp, same line `fails=0 e1=42 einf=42 enan=42`).
  Exact points: the finite list above, errno
  untouched, signed zero/pi forms pinned via 1/r
  sign where the value is zero; inf combinations
  exact with errno untouched; atan2(nan,1) and
  atan2(1,nan) nan relation, errno untouched,
  payload not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_INEXACT) — the interpreter does not model them.
Ulp: OCaml atan2 bit-matched glibc atan2 on every
probed point (the list above; same host libm), so no
tolerance pin was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'atan2'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of atan2). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line, at both -O1 and -O2; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1055 passed; 0 failed; 0 skipped**
  (1055 total = 1053 + 2 new pins; `emit_c atan2` /
  `interp atan2` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin/atan pins still ok, tls flaky
  passed this run). Suite and probe residue under the
  worktree cleaned, tree clean at closing.

## Commits

- checkpoint `816c852` full hash in the segment
  report (interp atan2 + emit_c math.h + dual-end
  pin, unproven at commit time; 3 files, +316/-4)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 78
(79 - 1; atan2 now present). Remaining libm names:
10, next is ceil (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
