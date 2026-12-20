# RESULT inventory89 — interp floor mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements floor only, the fourth name
(exp inventory86, log inventory87, sin inventory88),
released by the user in person on 2026-12-20 21:40
after an execution-risk stop. The other 18
(log2/hypot/sqrt/frexp/acos/asin/atan/atan2/ceil/cos/
cosh/expm1/log10/log1p/pow/sinh/tan/tanh) are
registered only, not implemented; next name is log2.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory89`,
  branch `ruili-c-inventory89`, baseline inventory88
  head `9d804754870f7e4a35d4afa75d761b3e721edc66`
  (sin implemented, suite 1037/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-88; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: floor

- `lib/interp.ml` +36: floor arm beside exp/log/sin
  (sa_math_floor is a different mirror name and is
  unchanged). One OCaml Float.floor forward, errno
  never touched, per the host glibc C probe measured
  before implementing (errno preset 42,
  math_errhandling=3): floor(+-0)=+-0 sign preserved,
  floor(0.5)=floor(1-2^-53)=0, floor(1.5)=1,
  floor(-0.5)=-1, floor(-1.5)=-2,
  floor(123456789.123)=123456789,
  floor(-123456789.123)=-123456790, integral inputs
  return themselves (2^52, 2^52+1, 2^53, +-1e308),
  floor(+-inf)=+-inf, floor(nan)=nan with sign/payload
  preserved on the C end, positive subnormal and
  minimum-normal inputs give +0 and negative ones -1,
  all errno untouched (floor sets no errno on any
  probed point).
- `lib/emit_c.ml` +6/-5: floor was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin (inventory86-88), so a
  floor-only program's generated C carried no
  <math.h> and floor was implicitly declared (measured
  under -Werror=implicit-function-declaration).
  math_present now counts floor as well.
- `test/test_sci.ml` +149: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 einf=42 eneginf=42 enan=42 esub=42`).
  Exact points: floor(+-0)=+-0 with the sign checked
  via the reciprocal, floor(0.5)=floor(1-2^-53)=0,
  floor(1.5)=1, floor(-0.5)=-1, floor(-1.5)=-2,
  floor(+-123456789.123), integral 2^52+1 and +-1e308
  return themselves, floor(+-inf)=+-inf; floor(nan)
  nan relation only, payload not pinned; positive
  minimum subnormal gives 0, negative gives -1; errno
  untouched readings for every batch.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN,
bits ...0001 vs ...0000 measured; input-payload and
sign preservation through floor is not pinned — glibc
preserves both, the pin checks the nan relation only);
fenv FE_INEXACT for non-integral inputs (measured
fe=32 on the C end) — the interpreter does not model
it. Ulp: OCaml Float.floor bit-matched glibc floor on
every probed point (+-0, 0.5, 1-2^-53, 1, 1.5, 2,
-0.5, -1, -1.5, -2, +-123456789.123, 2^52, 2^52+1,
2^53, +-1e308, +-inf, minimum subnormal both signs,
1e-320 both signs, minimum normal both signs; same
host libm), and floor is exact by definition, so no
tolerance pin was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'floor'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of floor). The standalone
  glibc/OCaml probe readings are in the
  implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line; generated C now includes <math.h> and
  compiles under -Werror=implicit-function-
  declaration. Full suite, single run:
  **1039 passed; 0 failed; 0 skipped** (1037 + 2 new
  pins; `emit_c floor` / `interp floor` ok, exp/log/
  sin pins still ok; no flaky name fired this run).
  Suite and probe residue under the worktree cleaned,
  tree clean at closing.

## Commits

- checkpoint `a234e9862ff887305cc3cdc774f4b6da4030e7d1`
  (interp floor + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +191/-5)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 86
(87 - 1; floor now present). Remaining libm names:
18, next is log2 (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
