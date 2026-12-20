# RESULT inventory92 — interp sqrt mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements sqrt only, the seventh name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91). The other 15 (frexp/acos/asin/atan/
atan2/ceil/cos/cosh/expm1/log10/log1p/pow/sinh/tan/
tanh) are registered only, not implemented; next
name is frexp.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory92`,
  branch `ruili-c-inventory92`, baseline inventory91
  head `cff9edc119bfb1c97a7be7b768d9d8f6a0e706fd`
  (hypot implemented, suite 1043/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-91; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: sqrt

- `lib/interp.ml` +42: sqrt arm beside exp/log/sin/
  floor/log2/hypot (sa_math_sqrt is a different mirror
  name and is unchanged). One OCaml sqrt forward plus
  errno modelled exactly where glibc sets it, per the
  host glibc C probe measured before implementing
  (errno preset 42, math_errhandling=3, EDOM=33):
  sqrt(+-0)=+-0 sign preserved, sqrt(1)=1, sqrt(4)=2,
  sqrt(2), sqrt(3), sqrt(0.25)=0.5, sqrt(0.5),
  sqrt(10), sqrt(100)=10, sqrt(0.1), sqrt(123456789),
  sqrt(1e308)=1e154, sqrt(maxfinite), sqrt(minimum
  subnormal), sqrt(3 minimum subnormals), sqrt(minimum
  normal), sqrt(1e-308), sqrt(2^53), sqrt(1+2^-52)=1,
  sqrt(+inf)=+inf and sqrt(nan)=nan, all errno
  untouched; sqrt of a negative input (sqrt(-1),
  sqrt(-inf), sqrt of a negative subnormal) is nan
  with errno EDOM 33. The arm sets EDOM only for
  x < 0 (including -inf and negative subnormals; -0
  and nan compare false).
- `lib/emit_c.ml` +7/-5: sqrt was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot
  (inventory86-91), so a sqrt-only program's generated
  C carried no <math.h> and sqrt was implicitly
  declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts sqrt as well.
- `test/test_sci.ml` +161: one dual-end pin (emit_c +
  interp, same line `fails=0 e1=42 einf=42 enan=42
  eneg=33 esub=42`). Exact points: sqrt(0)=+0 and
  sqrt(-0)=-0 with the sign checked via the
  reciprocal, sqrt(1)=1, sqrt(4)=2, sqrt(2), sqrt(3),
  sqrt(0.25)=0.5, sqrt(0.5), sqrt(10), sqrt(100)=10,
  sqrt(0.1), sqrt(123456789), sqrt(1e308)=1e154 and
  sqrt(maxfinite) exact at the probed bits, errno
  untouched; sqrt(+inf)=+inf and sqrt(nan)=nan
  relation, errno untouched, payload not pinned;
  sqrt(-1), sqrt(-inf) and sqrt of a negative
  subnormal are nan relation with EDOM 33;
  sqrt(minimum subnormal) and sqrt(minimum normal)
  exact, errno untouched.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN,
bits ...0001 vs ...0000 measured; the negative-input
nan sign/payload through sqrt is not pinned — the pin
checks the nan relation only); fenv flags (FE_INVALID
for negative inputs, FE_INEXACT) — the interpreter
does not model them. Ulp: OCaml sqrt bit-matched
glibc sqrt on every probed non-nan point (+-0, 1, 4,
2, 3, 0.25, 0.5, 10, 100, 0.1, 123456789, 1e308,
maxfinite, minimum subnormal, 3 minimum subnormals,
minimum normal, 1e-308, +inf, 2^53, 1+2^-52; same
host libm), so no tolerance pin was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'sqrt'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of sqrt). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line; generated C now includes <math.h> and compiles
  under -Werror=implicit-function-declaration. Full
  suite first completed run: **1043 passed; 2 failed;
  0 skipped** (1045 total = 1043 + 2 new pins;
  `emit_c sqrt` / `interp sqrt` ok, exp/log/sin/
  floor/log2/hypot pins still ok). The two failing
  names are both pre-existing flaky family:
  `emit_c core_http_client` and `tls server asm 1302
  mtls openssl`. An earlier suite attempt was cut by a
  service restart mid-run and rerun in full; the
  reading above is the rerun. Suite and probe residue
  under the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `f7d7b558a690e1f5849506acdc5b8abc3bdee659`
  (interp sqrt + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +210/-5)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 83
(84 - 1; sqrt now present). Remaining libm names:
15, next is frexp (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
