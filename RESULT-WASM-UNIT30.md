# WASM unit 30 — performance, third round (Muse DM 61890)

Base `2966c888` (unit29), census 1942/1942 all pass,
test_wasm 62/62. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. Perf口径: `tools/wasm_perf.py`
synthetic cases + `tools/wasm_perf.mjs` in-process ABAB
interleaved, median of 15, each run self-checks its result.
Load ~0.45; absolute times drift with machine load, ratios
are within-run.

## 30a quantification — remote `5393adad`, DM 61920

Baseline (unit29 code): fib28 1.83ms, loop20m 13.71ms,
alloc500k 1.81ms, mem20 13.99ms; A/A control 0.979–1.016.
Unit28/29 size/startup work did not hurt perf.

Disassembly of the hot loops: bodies already tight
(structured br, offset-folded loads, single-use forwarding),
but branch exits are普遍 cmp+eqz+if{br} (fib guard, loop
exit). Audit (`if_br` counter added to `WASM_PERF_AUDIT` +
`tools/wasm_perf_audit.py`, examples 20 + corpus every-8th
243): if_br 353 corpus / 27 examples — nearly every br.
alloc const=136 reg=4, release owning=202, dead_dst=55,
single_adj=1013, br_cmp_single=113.

Cost-split probes (500k iterations): empty loop 0.41ms,
alloc+release pair alone 1.48ms → ~2.1ns/pair, still the
fattest single item.

## 30b if-br fold — remote `b3b01af1`, DM 61925

`emit_br2` fallthrough sides whose jump target is claimed
fold if{br} into br_if (fall_t side keeps the eqz);
unclaimed targets keep if+dispatch. All 353 corpus /
27 example sites fold.

ABAB median15 (A=30a): fib28 1.026x, loop20m 0.999x,
alloc500k 1.004x, mem20 0.994x — perf flat (V8 already
folds the shape), gain is size: synthetic modules −6..−9B
(fib 221→215, loop 213→207, mem 854→845, alloc 809→803).
test_wasm 62/62 (try-release length pin 803→800).

## 30c chain forwarding — remote `c069657f`, DM 61937;
## fix `d31ca52a`, DM 61940

Priced negative first: release heap-top rewind (block
ending exactly at heap_top rewinds instead of free-listing)
made alloc500k 1.142x slower — the bump path's grow check
plus two header stores costs more than the exact-fit pop.
Reverted.

Chain stack forwarding instead: previously ptr_add
forwarding into a load skipped past the load, so the load's
dst never became a producer and the mem inner loop still
set/get through a local. Now a consumer whose own dst is
single-use forwards into the next consumer in turn
(ptr_add→load→op, call→add), each link emitted at the
final consumer's operand slot so operand order is
unchanged; `emit_consumer_slot` gained keep_stack (result
left on the stack instead of set_reg). A release that
emits no code (float / non-owning) may be skipped even for
a trapping producer; an owning release only when the
producer cannot trap (unit 27 rule).

First census run 1938/1942, mismatch 4
(189_protobuf_varint_decode, 81_kv_store, both suites):
an owning release in a later chain gap was emitted before
the intermediate consumer it originally followed, freeing
the block that consumer loads/calls through. Fixed: gaps
after the first link skip only no-op releases. The 4 cases
re-run individually match the oracle (6/5).

ABAB median15 (A=30b): fib28 0.952x, loop20m 1.000x,
alloc500k 1.000x, mem20 0.999x; size fib 215→205B,
mem 845→841B. test_wasm 63/63 (+chain pin).

## Closing

Census rerun **1942/1942 all pass** (3m41s, jobs 4, five
failure classes 0), dune build -j2 rc=0, examples run
rc=0. Remaining hot costs are at the V8 floor for this
value model: loop/mem bodies are minimal instruction
streams, alloc/release pair ~2.1ns with exact-fit +
empty-list fast paths; heap-top rewind priced negative.
