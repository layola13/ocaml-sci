# RESULT inventory98 — interp ceil mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements ceil only, the thirteenth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91, sqrt inventory92, frexp inventory93,
acos inventory94, asin inventory95, atan
inventory96, atan2 inventory97). The other 9
(cos/cosh/expm1/log10/log1p/pow/sinh/tan/tanh) are
registered only, not implemented; next name is cos.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory98`,
  branch `ruili-c-inventory98`, baseline inventory97
  head `d344b26522e5aebd80b2b1f12d79357cfe4ba472`
  (atan2 implemented, suite 1055/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-97; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: ceil

- `lib/interp.ml` +37: ceil arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin/atan/atan2
  (sa_math_ceil is a different mirror name and is
  unchanged). One OCaml Float.ceil forward, errno
  never touched, per the host glibc C probe measured
  before implementing (errno preset 42,
  math_errhandling=3): ceil(+-0)=+-0 sign preserved,
  ceil(0.5)=ceil(1-2^-53)=1, ceil(1.5)=2,
  ceil(-0.5)=-0, ceil(-1.5)=-1,
  ceil(123456789.123)=123456790,
  ceil(-123456789.123)=-123456789, integral inputs
  return themselves (2^52+1, +-1e308, +-2),
  ceil(+-inf)=+-inf, ceil(nan)=nan sign/payload
  preserved on the C end, positive subnormal/
  minimum-normal inputs give 1 and negative ones -0,
  all errno untouched (ceil sets no errno on any
  probed point).
- `lib/emit_c.ml` +5/-3: ceil was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin/atan/atan2 (inventory86-97), so a
  ceil-only program's generated C carried no <math.h>
  and ceil was implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts ceil as well.
- `test/test_sci.ml` +158: one dual-end pin (emit_c +
  interp, same line
  `fails=0 e1=42 einf=42 eneginf=42 enan=42 esub=42`).
  Exact points: the finite list above, errno
  untouched, signed zero forms pinned via 1/r sign
  where the value is zero; inf exact with errno
  untouched; ceil(-nan) nan relation, errno
  untouched, payload not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_INEXACT for non-integral inputs) — the
interpreter does not model them. Ulp: OCaml
Float.ceil bit-matched glibc ceil on every probed
point (the list above; same host libm), so no
tolerance pin was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'ceil'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of ceil). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line, at both -O1 and -O2; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1056 passed; 1 failed; 0 skipped**
  (1057 total = 1055 + 2 new pins; `emit_c ceil` /
  `interp ceil` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin/atan/atan2 pins still ok);
  the sole failure name is the pre-existing flaky
  `tls server asm 1302 mtls openssl`. Suite and probe
  residue under the worktree cleaned, tree clean at
  closing.

## Commits

- checkpoint `dc809e1` full hash in the segment
  report (interp ceil + emit_c math.h + dual-end
  pin, unproven at commit time; 3 files, +200/-3)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 77
(78 - 1; ceil now present). Remaining libm names:
9, next is cos (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
