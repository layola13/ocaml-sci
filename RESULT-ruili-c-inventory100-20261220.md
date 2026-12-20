# RESULT inventory100 — interp cosh mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements cosh only, the fifteenth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91, sqrt inventory92, frexp inventory93,
acos inventory94, asin inventory95, atan
inventory96, atan2 inventory97, ceil inventory98,
cos inventory99). The other 7 (expm1/log10/log1p/
pow/sinh/tan/tanh) are registered only, not
implemented; next name is expm1.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory100`,
  branch `ruili-c-inventory100`, baseline inventory99
  head `362f16b440f23746987edb51caee49f371cffef6`
  (cos implemented, suite 1059/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-99; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: cosh

- `lib/interp.ml` +46: cosh arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2/
  ceil/cos (sa_math_cosh is a different mirror name
  and is unchanged). One OCaml cosh forward, errno
  modelled exactly where glibc sets it, per the host
  glibc C probe measured before implementing (errno
  preset 42, math_errhandling=3, ERANGE=34, compiled
  -fno-builtin so the libm entry itself is measured):
  cosh(+-0)=1, cosh(1)=cosh(-1)=1.5430806348152437,
  cosh(0.5)=1.1276259652063807,
  cosh(2)=3.7621956910836314,
  cosh(10)=11013.232920103324, cosh(100), cosh(700),
  cosh(710)=1.1169973830808557e308 finite, subnormal
  inputs give 1 (minimum subnormal, 1e-320),
  cosh(1e-10)=1, all errno untouched;
  cosh(+inf)=cosh(-inf)=+inf, errno untouched;
  cosh(nan)=nan sign/payload preserved on the C end,
  errno untouched; finite overflow (cosh(711),
  cosh(+-1000), cosh(maxfinite), and the boundary
  cosh(710.475860073944)) returns +inf with errno
  ERANGE 34.
- `lib/emit_c.ml` +4/-3: cosh was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2/ceil/cos (inventory86-99), so a
  cosh-only program's generated C carried no <math.h>
  and cosh was implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts cosh as well.
- `test/test_sci.ml` +123: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 eovf=34 einf=42 enan=42 esub=42`).
  Exact points: cosh(+-0)=1, minimum subnormal gives
  1, errno untouched; cosh(+-1) and cosh(2) within
  1e-12 of the probed values; cosh(+-1000) +inf
  relation with errno ERANGE 34; cosh(+-inf)=+inf
  with errno untouched; cosh(-nan) nan relation,
  errno untouched, payload not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_OVERFLOW, FE_INEXACT) — the interpreter does not
model them. Ulp: OCaml cosh bit-matched glibc cosh
on every probed point (the list above; same host
libm), so no tolerance beyond the pin's 1e-12 bands
was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'cosh'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of cosh). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line, at both -O1 and -O2; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1061 passed; 0 failed; 0 skipped**
  (1061 total = 1059 + 2 new pins; `emit_c cosh` /
  `interp cosh` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin/atan/atan2/ceil/cos pins still
  ok, no flaky this run). Suite and probe residue
  under the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `0b9c6aa3d0c25def1633d73ce43988b066ae4c19`
  (interp cosh + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +173/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 75
(76 - 1; cosh now present). Remaining libm names:
7, next is expm1 (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
