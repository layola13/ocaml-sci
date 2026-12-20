# RESULT inventory88 — interp sin mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements sin only, the third name
(exp was inventory86, log inventory87). The other 19
(floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
ceil/cos/cosh/expm1/log10/log1p/pow/sinh/tan/tanh)
are registered only, not implemented; next name is
floor.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory88`,
  branch `ruili-c-inventory88`, baseline inventory87
  head `86fc3a79dbc8dfa2b89e3f7de0073e148d1bce90`
  (log implemented, suite 1035/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-87; the dispatcher pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: sin

- `lib/interp.ml` +41: sin arm beside exp/log
  (sa_math_sin is a different mirror name and is
  unchanged). One OCaml sin forward, plus the errno
  model measured on the host glibc with a C probe
  before implementing (errno preset 42,
  math_errhandling=3, EDOM=33): sin(0)=0,
  sin(-0)=-0 (sign preserved), sin(pi/2)=1,
  sin(-pi/2)=-1, sin(pi)=1.2246467991473532e-16,
  sin(1)=-sin(-1)=0.8414709848078965, sin(0.5),
  sin(2), sin(10), large arguments sin(1e10),
  sin(1e15), sin(1e22)=-0.85220084976718879,
  sin(1e100), sin(+-maxfinite), sin(100), 2pi and
  3pi/2 all reduce and return finite values, and
  subnormal inputs (minimum subnormal, 1e-320) and
  1e-300 return themselves, all errno untouched;
  sin(nan)=nan with sign/payload preserved on the C
  end, errno untouched; sin(+inf)=sin(-inf)=nan with
  errno EDOM 33. The arm sets errno exactly where
  glibc does: infinite input (either sign) sets 33.
- `lib/emit_c.ml` +6/-4: sin was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log (inventory86/87), so a sin-only
  program's generated C carried no <math.h> and sin
  was implicitly declared (measured under
  -Werror=implicit-function-declaration; the exp/log
  math_present extension did not cover sin).
  math_present now counts sin as well.
- `test/test_sci.ml` +138: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 einf=33 eneginf=33 enan=42 esub=42`).
  Exact points: sin(+-0)=+-0 with the sign checked
  via the reciprocal, minimum subnormal returns
  itself; sin(pi/2)=1, sin(1) and sin(-1) are
  tolerance pins (within 1e-12), sin(pi) positive
  below 1e-15, the large argument sin(1e22) within
  1e-12 of -0.85220084976718879 (argument reduction),
  no false ulp precision; sin(+-inf) nan
  relation-only with EDOM readings, sin(nan)
  relation-only, payload not pinned, errno untouched
  readings for the finite/nan/subnormal batches.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN,
bits ...0001 vs ...0000 measured; input-payload and
sign preservation through sin is not pinned — glibc
returns -nan (bits fff8...0) for both +-inf, the pin
checks the nan relation only); fenv flags FE_INVALID
(+-inf), FE_INEXACT (most finite points) and
FE_UNDERFLOW (subnormal results, measured fe=48
with FE_INEXACT) — the C end sets them, the
interpreter does not model them. Ulp: OCaml sin
bit-matched glibc sin on every probed point (+-0,
pi/2, pi, -pi/2, 1, -1, 0.5, 2, 10, +-inf nan bits,
nan payload inputs, minimum subnormal, 1e-320,
1e10, 1e15, 1e22, 1e100, +-maxfinite, 2pi, +-100,
1e-300, 3pi/2; same host libm), but the pin
deliberately uses tolerance at non-exact points, so
cross-libm ulp / large-argument reduction differences
are not claimed away.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'sin'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (plain cc still ran the expected line via the
  compiler's builtin recognition). The standalone
  glibc/OCaml probe readings are in the
  implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line; generated C now includes <math.h> and
  compiles under -Werror=implicit-function-
  declaration. Full suite, single run:
  **1037 passed; 0 failed; 0 skipped** (1035 + 2 new
  pins; `emit_c sin` / `interp sin` ok, exp/log pins
  still ok; no flaky name fired this run). Suite and
  probe residue under the worktree cleaned, tree
  clean at closing.

## Commits

- checkpoint `3e6083c` (interp sin + emit_c math.h +
  dual-end pin, unproven at commit time; 3 files,
  +185/-4)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 87
(88 - 1; sin now present). Remaining libm names:
19, next is floor (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
