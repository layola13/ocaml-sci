# RESULT inventory94 — interp acos mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements acos only, the ninth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91, sqrt inventory92, frexp inventory93).
The other 13 (asin/atan/atan2/ceil/cos/cosh/expm1/
log10/log1p/pow/sinh/tan/tanh) are registered only,
not implemented; next name is asin.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory94`,
  branch `ruili-c-inventory94`, baseline inventory93
  head `7b37aa5ffd1535742323d2cd1e8317503f605760`
  (frexp implemented, suite 1046/1 tls flaky).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-93; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: acos

- `lib/interp.ml` +42: acos arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp (sa_math_acos is a
  different mirror name and is unchanged). One OCaml
  acos forward, errno modelled exactly where glibc
  sets it (x > 1 or x < -1, including +-inf, sets
  EDOM 33; nan compares false), per the host glibc C
  probe measured before implementing (errno preset
  42, math_errhandling=3, EDOM=33): acos(1)=0,
  acos(-1)=pi, acos(+-0)=pi/2, acos(0.5)=pi/3,
  acos(-0.5)=2pi/3, acos(0.1), acos(-0.1), acos(0.9),
  acos(-0.9), acos(0.99), acos(1-2^-53),
  acos(-1+2^-53), acos(0.7071067811865476),
  acos(+-1e-10), acos(minimum subnormal)=acos(minimum
  normal)=pi/2, acos(0.25), acos(0.75), all errno
  untouched; |x|>1 (1+2^-52, -1-2^-52, 2, -2, 1e308)
  and acos(+-inf) are nan with errno EDOM 33;
  acos(nan)=nan with errno untouched.
- `lib/emit_c.ml` +6/-4: acos was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp
  (inventory86-93), so an acos-only program's
  generated C carried no <math.h> and acos was
  implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts acos as well.
- `test/test_sci.ml` +166: one dual-end pin (emit_c +
  interp, same line `fails=0 e1=42 edom=33 enan=42`).
  Exact points: the finite list above, errno
  untouched; |x|>1 and +-inf nan relation with EDOM
  33; acos(nan) nan relation, errno untouched,
  payload not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN,
and the domain-error nan sign is not pinned; the pin
checks the nan relation only); fenv flags
(FE_INVALID for domain errors, FE_INEXACT) — the
interpreter does not model them. Ulp: OCaml acos
bit-matched glibc acos on every probed finite point
(the list above; same host libm), so no tolerance
pin was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'acos'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of acos). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line, at both -O1 and -O2; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1049 passed; 0 failed; 0 skipped**
  (1049 total = 1047 + 2 new pins; `emit_c acos` /
  `interp acos` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp pins still ok, tls flaky passed this
  run). Suite and probe residue under the worktree
  cleaned, tree clean at closing.

## Commits

- checkpoint `c7dc4c8d84458acd2b10ef719ddfdda910a35fa2`
  (interp acos + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +214/-4)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 81
(82 - 1; acos now present). Remaining libm names:
13, next is asin (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
