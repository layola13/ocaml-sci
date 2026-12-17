# WASM unit 21 — performance optimization (Muse 61290)

Base `7d7260e5` (unit20), census 1942/1942 all pass,
test_wasm 44/44. Machine: 4-core x86_64, node v24.22.1,
load ~2.0 throughout.

## 21a bench + baseline — remote `126a50b3`, DM 61314

Process-level timing is startup/noise dominated (hello median
swings 159-166ms between runs), so the bench moved in-process:
`tools/wasm_perf.py` builds scaled synthetic cases (fib28 /
loop20m / alloc500k / mem20, self-checking ok/rc0) and
`tools/wasm_perf.mjs` compiles once, then times fresh-instance
+ main() per rep, ABAB-interleaved across variant dirs.

Baseline (median 15, A/A control B/A 0.989-0.996):
fib28 6.2ms, loop20m 131ms (6.6ns/iter), alloc500k 9.6ms
(19ns per alloc+release pair), mem20 145ms (6.9ns/load).

Hotspot: every segment transition paid set-pc + br + br_table
dispatch; loop bodies paid 2 dispatches/iter (head br to body,
body jmp back to head).

## 21b fallthrough dispatch elimination — remote `e2002af4`, DM 61327/61328

Segment layout is sequential, so a tail jmp to segment i+1 (or
no terminator) falls through the block end into i+1: emit
nothing. A tail br with one side = i+1 becomes a conditional
if-goto to the other side. Single-segment branch-free
functions skip the dispatch loop entirely (straight-line;
return exits, fallthrough reaches the epilogue). Exact-length
test pins updated (modules 12-25B smaller).

In-process ABAB median15: loop20m 130.2 -> 60.7ms (-53%),
mem20 142.7 -> 95.1ms (-33%), alloc500k 9.45 -> 8.53ms
(-10%), fib28 6.18 -> 5.95ms (-4%). Synth wasm also smaller
(loop 336->299B, mem 1039->978B, hello 170->158B).
test_wasm 48/48.

## 21c peephole fusion + census — this commit

Segment-local peephole in `emit_segment`:
- cmp whose only use is the following br: compare straight
  into the branch condition (no extend/set/get/eqz/eqz).
- ptr_add whose only use is the following load/store base:
  address computed inline (no set/get of the interior reg;
  release of it was already a no-op).

ABAB median15 vs 21b: loop20m 61.9 -> 51.4ms (-17%, cmp+br),
mem20 ~flat (ptr_add fusion; V8 already coalesced the local),
fib28/alloc500k within run noise. Cumulative vs 21a baseline
(same-session A/C): loop20m 131.5 -> 49.9ms (0.379x),
mem20 144.5 -> 96.7ms (0.669x), alloc500k 9.63 -> 8.96ms
(0.930x), fib28 6.29 -> 6.28ms (1.00x; recursion/call-bound,
dispatch was never its cost).

Remaining known costs: back-edge jmp to a loop head still
dispatches once per iteration (structured-loop transform not
attempted); assign copy pairs (acc = acc2) not renamed.
test_wasm 50/50 (+2 peephole). Census rerun (jobs 4, 6m56s):
1942/1942 pass, per-case diff vs unit20 zero move.
