# RESULT inventory91 — interp hypot mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements hypot only, the sixth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90). The other 16
(sqrt/frexp/acos/asin/atan/atan2/ceil/cos/cosh/
expm1/log10/log1p/pow/sinh/tan/tanh) are registered
only, not implemented; next name is sqrt.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory91`,
  branch `ruili-c-inventory91`, baseline inventory90
  head `5bd70b47ac62ed942e9f8d8343ab8c52eb6d8080`
  (log2 implemented, suite 1041/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-90; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: hypot

- `lib/interp.ml` +47: hypot arm beside exp/log/sin/
  floor/log2 (sa_math_hypot is a different mirror
  name, defined as sqrt(x*x+y*y) with overflow to
  inf, and is unchanged; libm hypot avoids undue
  overflow and underflow). One OCaml Float.hypot
  forward plus errno modelled exactly where glibc
  sets it, per the host glibc C probe measured before
  implementing (errno preset 42, math_errhandling=3,
  ERANGE=34): hypot(3,4)=hypot(-3,4)=hypot(3,-4)=5,
  hypot(+-0,+-0)=+0, hypot(0,5)=5, hypot(1,1),
  hypot(2,3), hypot(0.1,0.2), hypot(1e308,1e308)
  finite, hypot(maxfinite,0)=maxfinite,
  hypot(1e200,1e200), hypot(1e-200,1e-200), subnormal
  inputs (minimum subnormal with 0 or itself, 3/4
  minimum subnormals giving 5, minimum normal),
  hypot(+-inf,anything)=+inf including a nan other
  argument, and hypot(nan,finite)=nan, all errno
  untouched; finite inputs whose true result
  overflows (hypot(maxfinite,maxfinite)) return +inf
  with errno ERANGE 34. The arm sets ERANGE only for
  both inputs finite and the result +inf (hypot never
  underflows to zero for nonzero inputs).
- `lib/emit_c.ml` +5/-4: hypot was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2 (inventory86-90),
  so a hypot-only program's generated C carried no
  <math.h> and hypot was implicitly declared (measured
  under -Werror=implicit-function-declaration).
  math_present now counts hypot as well.
- `test/test_sci.ml` +173: one dual-end pin (emit_c +
  interp, same line `fails=0 e1=42 einf=42 enan=42
  ebig=42 eover=34 esub=42`). Exact points:
  hypot(3,4)=hypot(-3,4)=hypot(3,-4)=5,
  hypot(0,0)=hypot(-0,-0)=+0 with the sign checked
  via the reciprocal, hypot(0,5)=5, hypot(1,1),
  hypot(2,3) and hypot(0.1,0.2) exact at the probed
  bits, errno untouched; hypot(+-inf, nan or finite)
  =+inf and hypot(nan,finite)=nan relation both
  ways, errno untouched, payload not pinned;
  hypot(1e308,1e308) finite (no undue overflow),
  hypot(maxfinite,0)=maxfinite, hypot(1e200,1e200)
  and hypot(1e-200,1e-200) exact, errno untouched;
  hypot(maxfinite,maxfinite)=+inf with ERANGE 34;
  minimum subnormal with 0 or itself and minimum
  normal exact, errno untouched.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN,
bits ...0001 vs ...0000 measured; input-payload and
sign preservation through hypot is not pinned — the
pin checks the nan relation only); fenv flags
(FE_OVERFLOW for the overflow point, FE_INEXACT) —
the interpreter does not model them. Ulp: OCaml
Float.hypot bit-matched glibc hypot on every probed
non-nan point ((3,4) sign variants, (+-0,+-0), (0,5),
(1,1), (2,3), (0.1,0.2), (+-inf,nan/finite),
(1e308,1e308), (maxfinite,0), (maxfinite,maxfinite),
(1.3e308,0), (1e200,1e200), (1e-200,1e-200),
minimum subnormal with 0/itself, 3/4 minimum
subnormals, minimum normal, (123456789,987654321);
same host libm), so no tolerance pin was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'hypot'`; generated C had no <math.h> (grep count
  0) and failed -Werror=implicit-function-declaration
  (implicit declaration of hypot). The standalone
  glibc/OCaml probe readings are in the
  implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line; generated C now includes <math.h> and
  compiles under -Werror=implicit-function-
  declaration. Full suite first run: **1043 passed;
  0 failed; 0 skipped** (1041 + 2 new pins;
  `emit_c hypot` / `interp hypot` ok, exp/log/sin/
  floor/log2 pins still ok; no flaky name fired this
  run). Suite and probe residue under the worktree
  cleaned, tree clean at closing.

## Commits

- checkpoint `8ed1d6a729e9aa2b8fbb759b147aaa76075cf5d7`
  (interp hypot + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +225/-4)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 84
(85 - 1; hypot now present). Remaining libm names:
16, next is sqrt (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
