# WASM unit 23 — assign copy elimination (Muse 61432)

Base `de15f3f9` (unit22), census 1942/1942 all pass,
test_wasm 52/52. Machine: 4-core x86_64, node v24.22.1,
load ~1.6-2.3 throughout.

## 23a copy audit — remote `ecb62b73`, DM 61450

`SA_WASM_AUDIT=1` gains a `WASM_COPY_AUDIT` stderr line;
`tools/wasm_copy_audit.py` aggregates examples 20 + corpus
every-8th sample 243 (same set as bench size), reachable
defined functions only. Copies classified: assigns (reg-src /
self / dead-dst), producer-adjacent single-use assigns and the
eligible subset (same wty, no release/move of source), other
copies (borrow/raw_cast/assume_safe/assume_borrow/try) with
eligible subset, fallible status copies.

- examples: assigns=18 reg_src=6 self=0 dead_dst=1 prod_adj=0
  elig=0; other=7 other_elig=0 status=0
- corpus sample: assigns=546 reg_src=2 self=0 dead_dst=4
  prod_adj=0 elig=0; other=64 other_elig=0 status=0
- corpus full (1936 built, 6 build_fail): assigns=4444
  reg_src=48 self=0 dead_dst=20 prod_adj=5 elig=5;
  other=495 other_elig=16 status=0

Corpus assigns are overwhelmingly immediate assignments; reg
copies are rare (543 in the full corpus, ~41 eliminable). The
hot pattern is synthetic-loop code: `acc2 = add acc, sq` /
`!acc` / `acc = acc2` and `i2 = add i, 1` / `!i` / `i = i2`
per iteration — producer and copy separated by release of the
destination itself, which the first adjacency definition
missed; 23b allows release/move of unrelated registers (and
release of a non-owning dst, which emits nothing) between
producer and copy.

## 23b copy elimination — this commit

`rewrite_copies` runs in `emit_function` before segmentation
and every per-function analysis, so provenance / escape /
fallible / prim inference all see the rewritten form:

- producer-adjacent copy: P defines r, copy `dst = r`
  (assign / raw_cast / assume_safe — the copies owning and
  fallible status already propagate through), r's only operand
  use is the copy, same wty, no release/move of r anywhere:
  rename P's dst to dst, drop the copy. Between P and the
  copy only release/move of other registers may sit, plus
  release of dst when dst is not must-owning (that release
  emits nothing; owning dst is invariant under the rename for
  these consumers, so an owning release still blocks).
  Borrow / assume_borrow copies are excluded (renaming would
  make dst owning where the borrow made it not); try_op is
  excluded as a consumer (it checks status) but works as a
  producer. Adjacency in the instruction list keeps the pair
  in one segment — a label between them blocks the rename —
  so the copy executes exactly when the producer does.
- self copy `dst = dst` drops.
- dead copy: assign / borrow / raw / assume dst never used
  and never released/moved drops (status uses count as uses
  via try/return/copy sources, so a live status keeps it).

Passes repeat until stable: chains collapse, newly-dead
copies drop. The renamed-away register also leaves the locals
declaration.

Tests: test_wasm 52 -> 55 (+3: copy form byte-equal to direct
form, copy behind release eliminated, borrow copy kept with
release no-op pin).

## Size

- synthetic: loop20m 257 -> 249B, alloc500k 868 -> 860B,
  mem20 913 -> 901B, fib28/hello unchanged
- examples total 34898 -> 34874B (-24B, 3 modules changed:
  loop_mem -12B, release_provenance -8B, netx_server -4B),
  median 1405 -> 1403B, max 4080B unchanged
- corpus sample total/median/max unchanged (144123B / 574B /
  3331B, 0 modules changed) — matches the audit: the sampled
  corpus has no eligible copies

## Perf (in-process ABAB, reps 15, A/A control 0.999-1.029)

- fib28 6.29 -> 6.28ms (0.999x)
- loop20m 23.97 -> 24.04ms (1.003x)
- alloc500k 7.59 -> 7.75ms (1.021x)
- mem20 32.66 -> 32.38ms (0.992x)

Flat within A/A noise: V8 already coalesces the get/set pair
in register allocation, so the win is code size and one fewer
local per eliminated copy, not speed on this engine. Process-
level timing was startup-noise dominated and is not reported.

## Verify

- dune build -j 2 rc0, test_wasm 55/55
- census rerun 1942/1942 all pass (jobs 4, 7m04s), no
  regression vs unit22
