# WASM unit 22 — structured loop transform (Muse 61369)

Base `d59a5051` (unit21), census 1942/1942 all pass,
test_wasm 50/50. Machine: 4-core x86_64, node v24.22.1,
load ~1.2-1.8 throughout.

## 22a loop audit — remote `802df347`, DM 61395

`SA_WASM_AUDIT=1` gains a `WASM_LOOP_AUDIT` stderr line;
`tools/wasm_loop_audit.py` aggregates examples 20 + corpus
every-8th sample 243 (same set as bench size), reachable
defined functions only. A loop header (back-edge target,
extent = furthest back-edge segment) is a candidate when its
extent is single-entry (no branch from outside into the
interior).

- examples: 29 funcs / 80 segs, 3 back edges / 3 headers,
  candidates 3/3, clean 3, forward-structuring needed 0
- corpus sample: 505 funcs / 1314 segs, 20 back edges /
  20 headers (18/243 modules have loops), candidates 20/20
  (100%), candidate segs 50 (3.8%), clean 18, forward 2,
  multi-entry 0

Every sampled loop header is single-entry, so the transform
covers all of them; 2 candidates also need forward-join
structuring. test_wasm 50/50, audit does not change output.

## 22b structured region emission — this commit

`emit_range` lowers a segment range recursively: a loop
header at the range start (back edge from within,
single-entry extent) wraps `block{loop{...}}` — back/continue
branches br the loop, exit branches and end-of-body
fallthrough br the block; a forward branch wraps the skipped
range in join block(s); otherwise segments emit plainly with
unit-21 fallthrough/peephole. Claimed targets are structured
br/br_if (a claimed side wins over fallthrough: loop exit is
the next segment but must br out, not fall into the back
edge); unclaimed branches outside the current unit dispatch;
an unclaimed branch into the unit interior raises
`Region_fail` and the candidate is abandoned.

Emission order per function: (1) whole-function structured
trial with dispatch forbidden — success means no skeleton at
all; (2) otherwise partition into units (single-entry loop
extents that dry-run clean become region units, the rest
single segments) under the pc+br_table dispatch skeleton,
which now runs over units; a structured last unit wraps the
skeleton in a block so region-exit fallthrough reaches the
epilogue instead of redispatching on a stale pc.

Perf (in-process ABAB median15 vs unit21 head, A/A control
0.986-0.998): loop20m 49.2 -> 23.9ms (**0.486x**), mem20
95.2 -> 32.3ms (**0.339x**, nested loops), alloc500k
8.76 -> 7.48ms (0.853x), fib28 flat (forward-join structured,
recursion-bound). Synth wasm also smaller: loop20m
294 -> 257B, mem20 962 -> 913B, alloc500k 903 -> 868B,
fib28 310 -> 267B, hello unchanged.

Size (wasm_size_audit, same sample): corpus total
150295 -> 144123B (-4.1%), median 595 -> 574B, p90
951 -> 930B, max 3459 -> 3331B, gzip median 433 -> 422B;
examples total 35388 -> 34898B (-1.4%), median
1426 -> 1405B.

test_wasm 52/52 (+2 structured-loop pins; one exact-length
pin 859 -> 838, forward-join structuring). Census rerun (jobs 4, 7m02s):
**1942/1942 all pass**, no regression.

Remaining known costs: assign copy pairs (acc = acc2) not
renamed; multi-entry / irreducible CFGs still dispatch
(none in the sampled corpus); pc local still declared even
when the whole function structures.
