# RESULT ruili-c fmt-f64-shortest 2026-12-17 — sa_fmt_f64_shortest alignment

Segment: user order 2026-12-17 16:45 CST "不用等，主动点"; ruili
self-took the registered residual (core sa_fmt_f64_shortest used a
%.*g round-trip approximation of the interpreter shortest text),
previewed to muse in relay 59886. Branch `ruili-c` stacked on
`625a0304639178f8d6e2e0967296db7771b981c2`. Local machine only, no
25027. OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/env.sh`).
No SAB, no repo AGENTS.md, no emit_asm, no GitHub push.

## Commits

- checkpoint `0eb28cb` — fmt_f64_shortest probe (fail-before)
- implementation `80ece7d` — sa_fmt_shortest mirrors interpreter
  f64_shortest_text (`lib/emit_c.ml`, +45/-4)
- this RESULT commit on top (see git log)

## Interpreter rule (lib/interp.ml f64_shortest_text, referee)

- nan (any sign/payload) -> `nan`; +inf -> `inf`; -inf -> `-inf`.
- Else sign from the bit pattern (-0 -> `-0.0`); smallest ndig in
  1..17 whose `%.*e` (ndig-1) rendering of |v| parses back to the
  exact |v| bits; trailing zeros stripped from the digit string.
- Fixed notation for -4 <= exp10 < 16, scientific outside it
  (`d[.frac]e±XX`, exponent signed, at least two digits).
- Bare integer bodies get a `.0` suffix.

## Differential corpus (scratch, outside repo)

Corpus built in `~/workspace/ocaml-sci-probe-fmt/`: 65 directed
values (zero/-0, integers, 1e13..1e21, 2^53, max/min-normal,
subnormals incl. 5e-324, 0.0001/0.00001 boundary, inf/nan/-nan/
signaling-nan bits, pi, 0.1/0.3/0.30000000000000004) + 200000
random bit patterns (deterministic LCG) + 267147 structured values
(powers of ten ±2 ulp over 1e-320..1e308, subnormal ladder,
100000 random mantissas biased to the fixed/sci threshold
exponents, 50000 random integers as f64, 10000 short decimals).
Total 467212 values, expected text from the interpreter rule.

Old C core (`%.*g` prec 1..17 round-trip): 2610 mismatches in four
classes, digit selection itself never differed:

- missing `.0` suffix on bare integers (e.g. `42` vs `42.0`)
- C fixed vs interpreter scientific at exp10 >= 16 with 17 digits
  (e.g. `12345678901234568` vs `1.2345678901234568e+16`)
- C scientific vs interpreter fixed when ndig <= exp10 < 16
  (e.g. `1e+15` vs `1000000000000000.0`)
- `-nan` vs `nan`

## Fail-before (checkpoint 0eb28cb)

New probe `emit_c fmt_f64_shortest` in test/test_sci.ml: 48-value
corpus unrolled through sa_fmt_f64_shortest + buffer trio, expected
output computed from `Interp.f64_shortest_text`. Full suite:
486 passed; 2 failed — the new probe plus the pre-existing flaky
`tls server asm 1302 mtls openssl` (task baseline 486/1).

## Implementation

`sa_fmt_shortest` in the emit_c core prelude rewritten to mirror
the interpreter algorithm exactly, bit-level (no math.h): nan/inf
by magnitude bits, `%.*e` digit search with strtod bit compare,
trailing-zero strip, fixed/scientific formatting per the exp10
rule, `.0` suffix. Both sa_fmt_f64_shortest and
sa_fmt_f64_shortest_into share this helper; only the producer has a
probe (no declared _into signature precedent in tree).

## Pass-after

- `emit_c fmt_f64_shortest` ok (48/48 values byte-identical).
- Repo-extracted sa_fmt_shortest compiled standalone
  (-std=c99 -Wall -Wextra, clean) over the full scratch corpus:
  0 mismatches / 467212.
- Full suite: 488 passed; 0 failed; 0 skipped (baseline 486/1 with
  tls mtls flaky, which passed this run; +1 new probe, no new
  failure names).

## Residuals

- Digit search relies on libc snprintf %e / strtod being correctly
  rounded (glibc is); a libc with sloppy %e could pick a longer
  digit string than the interpreter. Same assumption the old %.*g
  core already made.
- sa_fmt_f64 (fixed %.*f) untouched; not probed this segment.
- Prior residuals unchanged: weak stub is link surface not sa_std
  semantics, core static definitions not overridden by runtime
  strong symbols, printf variadic extra args as uint64 slots,
  GNU-flavoured generated C, release of non-provable roots.

## Proxy-push request

Please proxy-push branch `ruili-c` (head = this RESULT commit, see
git log) and ls-remote read back. Bundle updated at
`~/workspace/ocaml-sci-ruili-c.bundle`. Fine-token ref API cannot
upload objects; not pushed by ruili.
