# WASM unit 33 — performance, fourth round (Muse DM 62102)

Base `4f472e0e` (unit32), census 1942/1942 all pass,
test_wasm 65/65. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. Perf口径: `tools/wasm_perf.py`
synthetic cases + `tools/wasm_perf.mjs` in-process ABAB
interleaved, median of 15/21, each run self-checks its result.
Absolute times drift with machine load; ratios are within-run.

## 33a quantification + regression fix — remote `874bb614`, DM 62132

Baseline re-measured after the fix below: fib28 1.71ms,
loop20m 13.50ms, alloc500k 1.68ms, mem20 12.36ms;
A/A control 0.988–1.016.

Regression found while re-baselining: the unit-31 peephole
decoder read two index operands for memory.fill (fc 11, one
memidx byte). The decode desynced and the dead-code filter
then deleted the rest of the function body — the mem20
synthetic case and examples/loop_mem both exited rc=0 with
no output (census corpus has no memset, so 1942/1942 did
not expose it). Fixed the fc sub-opcode arity table
(two operands: 8/10/12/14 memory.init/copy, table.init/copy;
one: 9/11/13/15/16/17). Also found forwarded memmove
emitting fc 12 (table.init) instead of memory.copy; fixed.
test_wasm 67/67 (+2 regression pins: memset keeps following
code, forwarded memmove emits memory.copy).

Audit extended (`call/load/store/ptr_add/memop` counters in
`WASM_PERF_AUDIT` + `tools/wasm_perf_audit.py`): corpus
sample call=668 load=306 store=380 ptr_add=15 memop=2,
if_br=353, alloc const=136 reg=4, release owning=202.

Priced negative: loop rotation (do-while source variant)
1.003x — V8 already folds the head-test shape; not
implemented.

## 33b negated branch condition — remote `90c24fec`, DM 62137

`emit_br2`'s push_cond takes a negated flag: integer
compare fusion inverts the opcode (eq<->ne, lt<->ge,
gt<->le; float keeps the eqz, NaN makes inversion inexact),
br drops an eqz, br_null's negated form adds one. Peephole
gains i32.eqz;i32.eqz cancellation.

ABAB median15 (A=33a): fib28 0.974x (1.80->1.75ms, module
200->197B: slt+eqz+br_if becomes sge+br_if), loop20m
0.990x, alloc500k 0.999x, mem20 1.015x (noise).
test_wasm 68/68 (+negated-cmp pin).

## 33c alloc/release fast-path trims — remote `63d082ee`, DM 62144

- alloc: dst = 0 deferred until the exact-fit fast path
  misses (search/bump still see it).
- release: fast path no longer rewrites the size word
  (sz unchanged there, only the link word changes).
- release: separate r == 0 check dropped — r < 16 wraps
  blk to a huge unsigned value the heap-top check rejects,
  16 <= r < heap_base + 16 fails the heap-base check; the
  range checks already subsume it.

ABAB median21 (A=33b): alloc500k 0.966x (1.70->1.65ms,
module 800->787B), fib28 0.974x, loop/mem flat.
test_wasm 68/68 (length pins -13B per module).

## Closing

Cumulative ABAB median21 (33a baseline -> 33c): fib28
0.964x, alloc500k 0.967x, loop20m/mem20 flat within A/A.
Census rerun **1942/1942 all pass** (3m39s, jobs 4, five
failure classes 0), dune build -j2 rc=0, test_wasm 68/68,
examples hello/fib/loop_mem/host_text/release_provenance
run rc=0 (loop_mem ok again after the 33a fix).
