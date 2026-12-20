# RESULT inventory96 — interp atan mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements atan only, the eleventh name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91, sqrt inventory92, frexp inventory93,
acos inventory94, asin inventory95). The other 11
(atan2/ceil/cos/cosh/expm1/log10/log1p/pow/sinh/tan/
tanh) are registered only, not implemented; next
name is atan2.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory96`,
  branch `ruili-c-inventory96`, baseline inventory95
  head `24fb52fe867276e7bd6f76200d66bd78f864c0a0`
  (asin implemented, suite 1051/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-95; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: atan

- `lib/interp.ml` +38: atan arm beside exp/log/sin/
  floor/log2/hypot/sqrt/frexp/acos/asin (sa_math_atan
  is a different mirror name and is unchanged). One
  OCaml atan forward, errno never touched, per the
  host glibc C probe measured before implementing
  (errno preset 42, math_errhandling=3): atan(1)=pi/4,
  atan(-1)=-pi/4, atan(+-0)=+-0 (sign preserved),
  atan(0.5), atan(-0.5), atan(0.1), atan(-0.1),
  atan(+-2), atan(+-10), atan(+-100), atan(+-1e10),
  atan(+-1e100)=+-pi/2, atan(+-1e308)=+-pi/2,
  atan(+-inf)=+-pi/2, atan(+-1e-10),
  atan(+-minimum subnormal)=+-minimum subnormal,
  atan(+-minimum normal)=+-minimum normal, atan(0.25),
  atan(+-0.75), atan(+-1.7320508075688772)=+-pi/3,
  atan(1.5574077246549023)=1, atan(+-3), all errno
  untouched (atan has no domain or range error);
  atan(nan)=nan with errno untouched.
- `lib/emit_c.ml` +7/-6: atan was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt/frexp/
  acos/asin (inventory86-95), so an atan-only
  program's generated C carried no <math.h> and atan
  was implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts atan as well.
- `test/test_sci.ml` +212: one dual-end pin (emit_c +
  interp, same line `fails=0 e1=42 einf=42 enan=42`).
  Exact points: the finite list above, errno
  untouched, signed zero pinned via 1/r sign;
  +-inf exact +-pi/2 with errno untouched;
  atan(nan) nan relation, errno untouched, payload
  not pinned.

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN;
the pin checks the nan relation only); fenv flags
(FE_INEXACT) — the interpreter does not model them.
Ulp: OCaml atan bit-matched glibc atan on every
probed point (the list above; same host libm), so no
tolerance pin was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'atan'`; generated C had no <math.h> (grep count 0)
  and failed -Werror=implicit-function-declaration
  (implicit declaration of atan). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line, at both -O1 and -O2; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1052 passed; 1 failed; 0 skipped**
  (1053 total = 1051 + 2 new pins; `emit_c atan` /
  `interp atan` ok, exp/log/sin/floor/log2/hypot/
  sqrt/frexp/acos/asin pins still ok; sole failure
  name `tls server asm 1302 mtls openssl`, the known
  pre-existing flaky family). Suite and probe residue
  under the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `ddc27ceef1f0e7167c57495f7c3ecfb686a2e412`
  (interp atan + emit_c math.h + dual-end pin,
  unproven at commit time; 3 files, +257/-6)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 79
(80 - 1; atan now present). Remaining libm names:
11, next is atan2 (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
