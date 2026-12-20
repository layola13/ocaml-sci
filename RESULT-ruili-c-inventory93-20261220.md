# RESULT inventory93 — interp frexp mirror (2026-12-20)

Segment: muse relay 73487 ruling: the libm family
(22 names) advances one name per segment, each a real
implementation with tests on an isolation branch.
This segment implements frexp only, the eighth name
(exp inventory86, log inventory87, sin inventory88,
floor inventory89, log2 inventory90, hypot
inventory91, sqrt inventory92). The other 14 (acos/
asin/atan/atan2/ceil/cos/cosh/expm1/log10/log1p/pow/
sinh/tan/tanh) are registered only, not implemented;
next name is acos.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory93`,
  branch `ruili-c-inventory93`, baseline inventory92
  head `69a4c957cc21571c98aea34ddf19dec583c8db59`
  (sqrt implemented, suite 1043/2 flaky).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-92; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: frexp

- `lib/interp.ml` +56: frexp arm beside exp/log/sin/
  floor/log2/hypot/sqrt (sa_math_frexp is a different
  mirror name and is unchanged). One OCaml frexp
  forward, exponent stored as i32 through the out
  pointer exactly like sa_math_frexp, errno never
  touched, per the host glibc C probe measured before
  implementing (errno preset 42, exponent slot preset
  777, math_errhandling=3): frexp(+-0)=+-0 sign
  preserved exponent 0, frexp(1)=-frexp(-1)=0.5 e1,
  frexp(0.5)=0.5 e0, frexp(0.75)=0.75 e0,
  frexp(1.5)=0.75 e1, frexp(8)=0.5 e4,
  frexp(12)=-frexp(-12)=0.75 e4, frexp(0.1)=0.8 e-3,
  frexp(123456789) e27, frexp(2^53)=0.5 e54,
  frexp(1+2^-52) e1, frexp(1-2^-53) mantissa itself
  e0, frexp(0.5-2^-54) e-1, subnormal inputs
  normalise (minimum subnormal 0.5 e-1073, 3 minimum
  subnormals 0.75 e-1072, 1e-320 e-1063), minimum
  normal 0.5 e-1021, maximum finite e1024,
  frexp(1e308) e1024, frexp(1e-308) e-1023,
  frexp(+-inf)=+-inf, frexp(nan)=nan sign preserved
  on the C end, exponent slot overwritten on every
  probed point including the zero-exponent ones, and
  errno untouched everywhere (frexp sets no errno on
  any probed point).
- `lib/emit_c.ml` +5/-4: frexp was already in
  libc_externs (resolves against libm, never weak-
  stubbed), but math_present only matched sa_math_*
  names plus exp/log/sin/floor/log2/hypot/sqrt
  (inventory86-92), so a frexp-only program's
  generated C carried no <math.h> and frexp was
  implicitly declared (measured under
  -Werror=implicit-function-declaration).
  math_present now counts frexp as well.
- `test/test_sci.ml` +309: one dual-end pin (emit_c +
  interp, same line `fails=0 e1=42 einf=42 enan=42`).
  Exponent slot preset 777 before every call so the
  overwrite is pinned, including zero exponents.
  Exact points: the finite list above with mantissa
  and exponent both checked, +-0 sign checked via
  the reciprocal, errno untouched; frexp(+-inf)=+-inf
  and frexp(nan)=nan relation, errno untouched,
  payload and exponent not pinned there (below).

## Registered divergences

Not dual-pinned, not claimed consistent: NaN payload
(the OCaml nan constant's payload differs from C NAN,
bits ...0001 vs ...0000 measured; the pin checks the
nan relation only); the exponent stored for inf/nan
input — the C standard leaves it unspecified, the
glibc runtime and this interpreter store 0, but GCC
-O2 builtin folding of a constant inf/nan argument
drops the store entirely (measured: the pin's first
form failed 3 on the C end at -O2, passed at -O0/-O1
and with -fno-builtin; the exponent check there was
removed rather than forcing a wrapper); a wild or
null exponent pointer traps loudly through mem_store
in the interpreter where glibc would fault, safe-side;
fenv flags — the interpreter does not model them.
Ulp: OCaml frexp bit-matched glibc frexp on every
probed point except the nan constant payload (the
finite list above plus +-inf; same host libm), so no
tolerance pin was needed.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'frexp'`; generated C had no <math.h> (grep count
  0) and failed -Werror=implicit-function-declaration
  (implicit declaration of frexp). The standalone
  glibc/OCaml probe readings are in the implementation
  section.
- Pass-after: probe both ends rc0, byte-identical
  line, at both -O1 and -O2; generated C now includes
  <math.h> and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1046 passed; 1 failed; 0 skipped**
  (1047 total = 1045 + 2 new pins; `emit_c frexp` /
  `interp frexp` ok, exp/log/sin/floor/log2/hypot/
  sqrt pins still ok). The one failing name is the
  pre-existing flaky family: `tls server asm 1302
  mtls openssl`. Suite and probe residue under the
  worktree cleaned, tree clean at closing.

## Commits

- checkpoint `ac1e1d2` (full hash in the segment
  report; interp frexp + emit_c math.h + dual-end
  pin, unproven at commit time; 3 files, +370/-4)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 82
(83 - 1; frexp now present). Remaining libm names:
14, next is acos (muse 73487, one name per segment).
resweep99 closing and ococ hello still await the
user's own release.
