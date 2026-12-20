# RESULT inventory90 — interp log2 mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements log2 only, the fifth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89). The other 17
(hypot/sqrt/frexp/acos/asin/atan/atan2/ceil/cos/cosh/
expm1/log10/log1p/pow/sinh/tan/tanh) are registered
only, not implemented; next name is hypot.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory90`,
  branch `ruili-c-inventory90`, baseline inventory89
  head `8042597370a712b804cfe4f76098761da173214d`
  (floor implemented, suite 1039/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-89; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: log2

- `lib/interp.ml` +46: log2 arm beside exp/log/sin/
  floor (sa_math_log2 is a different mirror name,
  defined as log(x)/log(2), and is unchanged). One
  OCaml Float.log2 forward plus errno modelled
  exactly where glibc sets it, per the host glibc C
  probe measured before implementing (errno preset
  42, math_errhandling=3, EDOM=33, ERANGE=34):
  log2(1)=+0, log2(2)=1, log2(0.5)=-1, powers of two
  exact (8, 1024, 2^-10, 2^53), log2(3),
  log2(10)=-log2(0.1), log2(e), log2(+inf)=+inf,
  log2(nan)=nan with sign/payload preserved on the C
  end, subnormal and other positive inputs finite
  (minimum subnormal -1074, minimum normal -1022,
  maximum finite 1024), all errno untouched;
  log2(0)=log2(-0)=-inf with errno ERANGE 34; log2 of
  a negative input (log2(-1), log2(-inf)) is nan with
  errno EDOM 33. The arm sets ERANGE for x = 0
  (either sign) and EDOM for x < 0 (including -inf;
  nan compares false).
- `lib/emit_c.ml` +7/-5: log2 was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor (inventory86-89), so a
  log2-only program's generated C carried no
  <math.h> and log2 was implicitly declared (measured
  under -Werror=implicit-function-declaration).
  math_present now counts log2 as well.
- `test/test_sci.ml` +158: one dual-end pin (emit_c +
  interp, same line `fails=0 e1=42 ezero=34
  enegzero=34 eneg=33 eneginf=33 einf=42 enan=42
  esub=42`). Exact points: log2(1)=+0 with the sign
  checked via the reciprocal, log2(2)=1, log2(0.5)=-1,
  log2(8)=3, log2(1024)=10, log2(2^-10)=-10, log2(3)
  and log2(10)=-log2(0.1) exact at the probed bits,
  log2(2^53)=53, log2(maxfinite)=1024, errno
  untouched; log2(0)=log2(-0)=-inf with ERANGE 34;
  log2(-1)=log2(-inf)=nan relation with EDOM 33;
  log2(+inf)=+inf and log2(nan)=nan relation, errno
  untouched, payload not pinned; minimum subnormal
  gives -1074 and minimum normal -1022, errno
  untouched.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN,
bits ...0001 vs ...0000 measured; input-payload and
sign preservation through log2 is not pinned — glibc
preserves both, the pin checks the nan relation only);
fenv flags (FE_DIVBYZERO for +-0, FE_INVALID for
negative inputs, FE_INEXACT) — the interpreter does
not model them. Ulp: OCaml Float.log2 bit-matched
glibc log2 on every probed non-nan point (1, 2, 0.5,
4, 8, 1024, 2^-10, 3, 10, e, +-0, -1, -inf, +inf,
minimum subnormal, 1e-320, minimum normal, maximum
finite, 1+2^-52, 1-2^-53, 0.1, 123456789, 2^53,
3*2^-1074; same host libm), so no tolerance pin was
needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'log2'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of log2). The standalone
  glibc/OCaml probe readings are in the
  implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line; generated C now includes <math.h> and
  compiles under -Werror=implicit-function-
  declaration. Full suite first run 1038/3: the two
  new log2 pins failed on a pin-source escape defect
  (double-escaped newline in the @const format, so
  both ends printed a literal backslash-n; values and
  errno readings were already correct), plus the
  pre-existing flaky name `tls server asm 1302 mtls
  openssl`. Escape fixed (checkpoint amended), full
  suite second run: **1041 passed; 0 failed;
  0 skipped** (1039 + 2 new pins; `emit_c log2` /
  `interp log2` ok, exp/log/sin/floor pins still ok;
  no flaky name fired this run). Suite and probe
  residue under the worktree cleaned, tree clean at
  closing.

## Commits

- checkpoint `910899a3a00faeb120dfa0ea97201cd700b5acd7`
  (interp log2 + emit_c math.h + dual-end pin,
  unproven at commit time, amended once for the pin
  escape fix above; 3 files, +211/-5)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 85
(86 - 1; log2 now present). Remaining libm names:
17, next is hypot (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
