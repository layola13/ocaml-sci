# WASM unit 38 — perf, allocator churn (Muse DM 62395/62462)

Base `9bc8cd75` (unit37), census 1942/1942 all pass,
test_wasm 71/71. Machine: node v24.22.1, ocaml 4.14.1 /
dune 3.14.0. Perf口径: tools/wasm_perf.mjs in-process ABAB
median21, fresh instance per rep.

## 38a quantification — remote `5a25fe4b`, DM 62483

Baseline: fib28 1.71 / loop20m 13.57 / call20m 12.22 /
alloc500k 1.32 / mem20 ~12.7ms; A/A 0.99-1.00.
Audit counters added (store_load_fwd, load_load_red,
select_cand, br_const, mul_pow2, div_pow2, cmp_imm_left).
Corpus sample: store_load_fwd=62, mul_pow2=6, rest 0.
Pricing: alloc load-removal variant 0.936x; mem20 manual
address-IV 0.928x, unroll4 0.764x (ptr_add corpus only 15,
not taken first).

## 38b store-load forwarding — remote `6e228024`, DM 62490

IR rewrite after rewrite_copies: same segment, 64-bit,
non-fallible base/value, no intervening barrier/redefinition.
alloc500k 0.935x (matches pricing), audit fwd 62->31,
test_wasm 73/73. Census later exposed U64 load forwarding
losing the unsigned prim (388/389, rem lowered signed);
fixed in 38c: I64 loads only, pin added.

## 38c allocator churn — remote `16357bb1`, DM 62584

Discovery: two-alloc-per-iter synthetic (256+128, store/load
both, release both, 500k) 9.48ms vs single-alloc 1.29ms.
Root cause: second fresh release fell back to validated
address-ordered insertion + coalescing; next alloc exact-fit
missed the merged block and split — split/merge churn every
iteration. Also $alloc helper body is too big for V8 to
inline: helper-path single alloc/iter 2.90ms vs inline 1.22.

Allocator policy change (disclosed to Muse):
- fresh release never coalesces: empty list inline link 0,
  non-empty calls new $release_fresh head-link helper.
  Adjacent fresh blocks stay separate exact-fit entries;
  double-release still caught (link overwrites magic).
- validated release: validation unchanged, then whole-list
  scan (already-free check, physical prev/next neighbours),
  O(1) unlink via recorded predecessors, coalesce both,
  merged block links at head. Free list no longer
  address-ordered; alloc exact-fit/first-fit/split-remainder
  are order-agnostic.
- $alloc call sites inline a depth-2 exact pop (head +
  second node, alternating size classes), miss falls back
  to the helper; helper exact-scans 4 nodes before search.
- release-helper threshold now counts validated sites only.

Results ABAB median21 vs 38b: fib28 1.004 / loop20m 1.000 /
call20m 0.993 / mem20 0.995 (flat); two-alloc 9.48->2.66ms
(0.28x); helper-path single alloc 2.90->1.40ms; single-site
inline alloc500k 1.22->1.34ms (1.097x regression, layout
sensitive across variants 1.40-1.65, best form kept;
alloc-helper-at-1-site variant measured 0.915x single but
corpus size +13%, not taken).
Size disclosed: corpus sample 122229->125569B (+2.7%,
median 469->492B) from inline pop (~70B/site) +
$release_fresh helper.
examples/release_provenance expectations updated for the
policy (fresh pieces no longer coalesce into the 256 span;
validated release coalesces across the adjacent fresh
piece, q splits the merged span from below).
Census 1942/1942, test_wasm 74/74, examples rc0.
