# RESULT inventory99 — interp cos mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements cos only, the fourteenth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91, sqrt inventory92, frexp inventory93,
acos inventory94, asin inventory95, atan
inventory96, atan2 inventory97, ceil inventory98).
The other 8 (cosh/expm1/log10/log1p/pow/sinh/tan/
tanh) are registered only, not implemented; next
name is cosh.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory99`,
  branch `ruili-c-inventory99`, baseline inventory98
  head `1ada4df6df6ff89b85457adf2d518d7145c71b97`
  (ceil implemented, suite 1056/1 tls flaky).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-98; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: cos

- `lib/interp.ml` +43: cos arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil (sa_math_cos is a different mirror name and is
  unchanged). One OCaml cos forward, errno modelled
  exactly where glibc sets it, per the host glibc C
  probe measured before implementing (errno preset
  42, math_errhandling=3, EDOM=33, compiled
  -fno-builtin so the libm entry itself is measured;
  a plain -O2 builtin expansion masked the EDOM
  setting): cos(+-0)=1, cos(pi/2)=6.123233995736766e-17,
  cos(pi)=-1, cos(2pi)=1,
  cos(1)=cos(-1)=0.54030230586813977,
  cos(0.5)=0.87758256189037276, large arguments
  reduce (cos(1e10), cos(1e15),
  cos(1e22)=0.52321478539513899, cos(1e100),
  cos(maxfinite)), subnormal inputs give 1 (minimum
  subnormal, 1e-320, negative minimum), all errno
  untouched; cos(nan)=nan sign/payload preserved on
  the C end, errno untouched; cos(+inf)=cos(-inf)=nan
  with errno EDOM 33.
- `lib/emit_c.ml` +4/-3: cos was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2/ceil (inventory86-98), so a
  cos-only program's generated C carried no <math.h>
  and cos was implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts cos as well.
- `test/test_sci.ml` +128: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 einf=33 eneginf=33 enan=42 esub=42`).
  Exact points: cos(+-0)=1, cos(pi)=-1, cos(2pi)=1,
  minimum subnormal gives 1, errno untouched;
  cos(pi/2) positive below 1e-15, cos(+-1) and
  cos(1e22) within 1e-12 of the probed values;
  cos(+-inf) nan relation with errno EDOM 33;
  cos(-nan) nan relation, errno untouched, payload
  not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_INVALID for +-inf, FE_INEXACT) — the interpreter
does not model them. Ulp: OCaml cos bit-matched glibc
cos on every probed point (the list above; same host
libm), so no tolerance beyond the pin's 1e-12 bands
was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'cos'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of cos). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line, at both -O1 and -O2; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1059 passed; 0 failed; 0 skipped**
  (1059 total = 1057 + 2 new pins; `emit_c cos` /
  `interp cos` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin/atan/atan2/ceil pins still ok,
  tls flaky passed this run). Suite and probe residue
  under the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `074b2a264adc61555ab606e1b58e3eafebf7a65c`
  (interp cos + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +175/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 76
(77 - 1; cos now present). Remaining libm names:
8, next is cosh (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
