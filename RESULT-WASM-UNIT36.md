# WASM unit 36 — performance, fifth round (Muse DM 62262)

Base `46f34fa5` (unit35), census 1942/1942 all pass,
test_wasm 69/69. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0 (dune disappeared mid-unit again,
restored by apt replay). Perf口径: `tools/wasm_perf.py`
synthetic cases + `tools/wasm_perf.mjs` in-process ABAB
interleaved, median of 21, each run self-checks its result.
Absolute times drift with machine load; ratios are within-run.

## 36a quantification — remote `a25d9ff3`, DM 62303

Baseline re-measured: fib28 1.70ms, loop20m 13.54ms,
call20m 12.21ms (new synthetic case: small leaf helper
called per iteration), alloc500k 1.67ms, mem20 12.42ms;
A/A control 0.996–1.008 (mem noisier under load).

Audit extended (`rel_fresh/call_defined/call_leaf_small/
mul_const/div_const/extern_call/tail_call_cand` counters in
`WASM_PERF_AUDIT` + `tools/wasm_perf_audit.py`): corpus
sample rel_fresh=55 of 202 owning releases,
call_defined=278 of which call_leaf_small=157,
extern_call=352, mul_const=14, div_const=2,
tail_call_cand=3; examples rel_fresh=23 of 35.

Priced negative: leaf inlining — the source-inlined
call20m variant runs 1.003x, V8 already inlines small
leaves; not implemented. mul/div-const strength reduction
and tail calls have too few sites.

## 36b fresh-release fast path — remote `94b961d0`, DM 62321

A fresh release is an owning register whose every
definition is a non-arena Alloc, with exactly one release
site, an Alloc of the register earlier in the same segment
(each execution of the release is preceded, in that same
straight-line segment execution, by a fresh allocation into
the register), and no alias copy / call-arg / return /
store-value / transfer use (nobody else can hold or free
the block; owning already excludes escaped registers).
Such a release skips the range/magic/size validation when
the free list is empty and links the block straight as
head — the header is valid by construction and the block
cannot already be on an empty list. A non-empty list falls
back to the full validated release (shared helper or
inline), so double-release / coalesce behaviour is exactly
the pre-unit-36 path.

Alloc exact-fit fast path restructured to br_if-to-slow
instead of nested ifs; a folded size is no longer stored
to tmp before the fast path — the exact-fit compare uses
the immediate, tmp is set only on the slow path.

ABAB median21 (A=36a): alloc500k 1.69 -> 1.28ms
(**0.754x**), fib28/loop20m/call20m flat 1.000–1.003,
mem20 within noise. Size trade disclosed: the fresh
inline fast path adds ~26B per fresh site (alloc500k
module 774 -> 799B); corpus sample has 55 fresh sites.
test_wasm 70/70 (+fresh-release pin, length pins updated
for the fresh sites in the provenance modules), examples
hello/fib/loop_mem/host_text/release_provenance rc=0.

## 36c validated-release trim — priced negative, not landed

Merging the size checks (sz>=16 + payload-end into one
unsigned compare via a top-32 header bound, alignment
eqz;eqz -> i32.wrap) shrinks emit_release by ~5B but the
non-fresh release churn probe (alloc and release in
different segments, 500k iterations) ran 1.067–1.078x
slower across three ABAB runs, and the wrap alone was
also slower — V8 code layout beats instruction count
here. Reverted byte-identical; no code change.

## Closing

Cumulative vs 36a baseline: alloc500k **0.754x**, other
synthetic cases flat. Census rerun **1942/1942 all pass**
(3m38s, jobs 4, five failure classes 0), dune build -j2
rc=0, test_wasm 70/70.
