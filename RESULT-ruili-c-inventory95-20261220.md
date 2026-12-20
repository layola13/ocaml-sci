# RESULT inventory95 — interp asin mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements asin only, the tenth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91, sqrt inventory92, frexp inventory93,
acos inventory94). The other 12 (atan/atan2/ceil/cos/
cosh/expm1/log10/log1p/pow/sinh/tan/tanh) are
registered only, not implemented; next name is atan.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory95`,
  branch `ruili-c-inventory95`, baseline inventory94
  head `b4ed9d74d2e2b6ffb3f1dd1045fb4dfe8cf47ffb`
  (acos implemented, suite 1049/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-94; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: asin

- `lib/interp.ml` +42: asin arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos (sa_math_asin is a
  different mirror name and is unchanged). One OCaml
  asin forward, errno modelled exactly where glibc
  sets it (x > 1 or x < -1, including +-inf, sets
  EDOM 33; nan compares false), per the host glibc C
  probe measured before implementing (errno preset
  42, math_errhandling=3, EDOM=33): asin(1)=pi/2,
  asin(-1)=-pi/2, asin(+-0)=+-0 (sign preserved),
  asin(0.5)=pi/6, asin(-0.5)=-pi/6, asin(0.1),
  asin(-0.1), asin(0.9), asin(-0.9), asin(0.99),
  asin(-0.99), asin(1-2^-53), asin(-1+2^-53),
  asin(0.7071067811865476), asin(+-1e-10),
  asin(+-minimum subnormal)=+-minimum subnormal,
  asin(minimum normal)=minimum normal, asin(0.25),
  asin(0.75), asin(-0.75), all errno untouched;
  |x|>1 (1+2^-52, -1-2^-52, 2, -2, +-1e308) and
  asin(+-inf) are nan with errno EDOM 33;
  asin(nan)=nan with errno untouched.
- `lib/emit_c.ml` +6/-5: asin was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos (inventory86-94), so an asin-only program's
  generated C carried no <math.h> and asin was
  implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts asin as well.
- `test/test_sci.ml` +184: one dual-end pin (emit_c +
  interp, same line `fails=0 e1=42 edom=33 enan=42`).
  Exact points: the finite list above, errno
  untouched, signed zero pinned via 1/r sign;
  |x|>1 and +-inf nan relation with EDOM 33;
  asin(nan) nan relation, errno untouched, payload
  not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN,
and the domain-error nan sign is not pinned; the pin
checks the nan relation only); fenv flags
(FE_INVALID for domain errors, FE_INEXACT) — the
interpreter does not model them. Ulp: OCaml asin
bit-matched glibc asin on every probed finite point
(the list above; same host libm), so no tolerance
pin was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'asin'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of asin). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line, at both -O1 and -O2; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1051 passed; 0 failed; 0 skipped**
  (1051 total = 1049 + 2 new pins; `emit_c asin` /
  `interp asin` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos pins still ok, tls flaky passed
  this run). Suite and probe residue under the
  worktree cleaned, tree clean at closing.

## Commits

- checkpoint `9412774d06ac21f794310fc1c25630e3c44ad839`
  (interp asin + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +232/-5)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 80
(81 - 1; asin now present). Remaining libm names:
12, next is atan (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
