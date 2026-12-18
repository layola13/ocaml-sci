# RESULT ruili-c sa-fmt-f64 2026-12-17 — sa_fmt_f64 + fmt_int differential

Segment: user order 2026-12-17 16:45 CST "不用等，主动点"; ruili
self-took the registered residual (sa_fmt_f64 fixed %.*f surface
untouched/unprobed, _into variants without signature precedent),
previewed to muse in relay 59924. Branch `ruili-c` stacked on
`439dca7d30524edbd17d2d358601a59ab0e850d2`. Local machine only, no
25027. OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/env.sh`),
TMPDIR under workspace. No SAB, no repo AGENTS.md, no emit_asm, no
GitHub push.

## Commits

- checkpoint `67743f1` — sa_fmt_f64 + fmt_int probes (fail-before)
- implementation `3748b18` — sa_fmt_f64 mirrors interpreter %.*f
  (abs prec, sized buffer), i64_into no octal (`lib/emit_c.ml`,
  +58/-13)
- this RESULT commit on top (see git log)

## Interpreter rules (lib/interp.ml, referee)

- `sa_fmt_f64(v, prec?)`: `Printf.sprintf "%.*f" prec v`, prec
  default 6. OCaml takes **abs of a negative precision**
  (prec -2 renders 2 decimals; C treats negative as omitted = 6).
  Rounding is round-half-even on the exact binary value; -0 keeps
  its sign; inf/nan render `inf`/`-inf`/`nan`/`-nan` (sign kept,
  unlike shortest). Huge precision allocates the full string
  (prec 2^30 produced a 1GB string in scratch).
- `sa_fmt_i64(v, base?)`: base 16 -> `%Lx` (two's complement for
  negatives), base 8 -> `%Lo`, any other base -> decimal.
- `sa_fmt_i64_into`: base 16 -> `%Lx`, else decimal. **No octal
  branch** — producer/_into diverge in the interpreter itself.
- `sa_fmt_u64` / `_into`: base 16 -> `%Lx`, else unsigned decimal.
- `_into` plumbing: full text length always stored to out_len,
  `min cap slen` bytes copied, return 0.

## Differential corpus (scratch, outside repo)

`~/workspace/ocaml-sci-probe-fmt2/`: directed corpus 584 cases
(38 values x 13 precisions incl -2/-1/0/400/600, inf/nan/-nan,
subnormal, 1e308; 11 int values x 7 bases x i64/i64_into/u64)
plus 36004 cases (20000 random bit patterns x prec -17..80,
16004 short-decimal ties). Expected text from OCaml Printf, the
interpreter referee.

Old C core mismatches, three classes:

- negative precision: C rendered 6 decimals, interpreter abs
  (68/584 directed)
- fixed 512-byte stack buffer: prec 600 / 1e308 prec 400
  truncated, and snprintf's would-be length was copied out of
  bounds into the fmt buffer (36/584 directed)
- `sa_fmt_i64_into` base 8: emit_c rendered octal, interpreter
  decimal (9/584 directed)

Everything else matched byte for byte, including rounding ties,
-0, inf/nan sign, subnormal at prec 100, huge magnitude fixed
expansion, hex/octal two's complement, non-8/16 bases decimal.

## Fail-before (checkpoint 67743f1)

New probes `emit_c fmt_f64` (35 value/prec pairs unrolled through
producer + buffer trio) and `emit_c fmt_int` (17 value/base pairs
x i64/u64 producer + _into, _into declared
`(v, base, out, cap, out_len)` per emit_core/interp arity) in
test/test_sci.ml. Full suite: 488 passed; 2 failed — exactly the
two new probes (baseline 488/0, tls mtls passed this run).

## Implementation

Core prelude gains `sa_fmt_f64_text` (abs precision with
INT64_MIN-safe negation, buffer sized from `snprintf(0,0,...)`,
precision magnitude above INT_MAX saturates), `sa_fmt_f64_handle`
(producer) and `sa_fmt_f64_into_cap` (_into), both freeing the
text after copying. `sa_fmt_i64_into` core definition drops the
octal branch to match the interpreter. No other surface touched.

## Pass-after

- `emit_c fmt_f64` and `emit_c fmt_int` ok.
- Scratch fixed-helper corpus: 0 mismatches / 584 directed and
  0 / 36004 random+ties.
- Full suite: 489 passed; 1 failed; 0 skipped. The one failure
  is the pre-existing flaky `tls server asm 1302 mtls openssl`
  (baseline 488/0 with it passing; +2 new probes, no new failure
  names).

## Residuals

- Precision magnitude above INT_MAX saturates in generated C;
  the interpreter would attempt a multi-GB allocation. Not
  probed (would OOM the referee itself).
- `_into` negative cap: interpreter stores length and copies
  nothing (min cap slen < 0); generated C treats cap as uint64
  and copies the full text. Registered, not probed this segment
  (cap is declared u64 in the _into signature precedent).
- sa_fmt_bool / sa_fmt_bytes core definitions unchanged (trivial
  surfaces, covered by extern segment probes).
- Prior residuals unchanged: weak stub is link surface not sa_std
  semantics, core static definitions not overridden by runtime
  strong symbols, printf variadic extra args as uint64 slots,
  GNU-flavoured generated C, release of non-provable roots,
  repo AGENTS.md still records C backend deferred (muse ruling
  pending).

## Proxy-push request

Please proxy-push branch `ruili-c` (head = this RESULT commit, see
git log) and ls-remote read back. Bundle updated at
`~/workspace/ocaml-sci-ruili-c.bundle`. Fine-token ref API cannot
upload objects; not pushed by ruili.
