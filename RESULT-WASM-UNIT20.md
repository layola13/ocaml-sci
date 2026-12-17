# WASM unit 20 — size optimization (Muse 61228)

Base `7ed13abd` (unit19), census 1942/1942 all pass,
test_wasm 40/40. Tool: `tools/wasm_size_audit.py` (in repo).
口径 same as unit16/17: examples (20) + corpus sample every
8th demo (243), `sa build-wasm` bytes.

## 20a composition audit — remote `214c4873`, DM 61237

Corpus sample total 200655B, median 727B, p90 1299B,
max 8767B (81_kv_store), gzip median 462B. Sections: code
82.1%, export 4.3%, import 3.0%, data 2.2%, type 1.7%.
Examples total 67580B, median 2750B, max 17102B
(release_provenance).

Quantified headroom:
- Inline alloc/release bodies dominate code: probe pair
  (alloc+owning release) inlines +605B per pair.
  81_kv_store: 30 heap-magic sites, code 8296B of 8767B;
  963: 18 sites, code 5033B of 5472B; release_provenance:
  75 sites, code 16929B of 17102B.
- Locals declaration one run per local: corpus median
  53B/module; grouping same-type runs saves 9172B total
  (4.57%), 243/243 modules.
- Adjacent data-segment merging saves 214B corpus / 119B
  examples; signed-trunc 6B -> extend 1B and u32 mask 6B ->
  wrap+extend 2B exist at only 4+6 corpus sites.

## 20b shared alloc/release helpers — remote `47186bc3`, DM 61253

With >= 2 alloc sites / >= 2 owning-release sites in
reachable functions, the body is emitted once as a shared
helper appended after the defined functions (not exported,
table slot null, direct calls only); a single site stays
inline (helper + call overhead would grow the module).
Callers declare scratch locals (aux/tmp/tmp32) only when
they still emit an inline body or cmpxchg-ok. Magic-count
test pins updated to the helper contract (3 consts + exact
module length pinning call-site count, so borrowed/arena/
escaped release no-op pins are not lost).

Size after 20b: corpus total 200655 -> 164081B (-18.2%),
median 727 -> 642B, p90 1299 -> 1011B, max 8767 -> 4251B,
963 5472 -> 2870B; examples total 67580 -> 38583B
(-42.9%), median 2750 -> 1548B, release_provenance
17102 -> 2444B. test_wasm 42/42.

## 20c locals grouping + data merge + trunc short forms

- Adjacent same-type locals share one run entry.
- A data segment merges into the previous one (zero-filled
  alignment gap) when the gap is smaller than the header
  saved; order preserved, overlaps never merged.
- Signed trunc to 8/16/32 emits i64.extend{8,16,32}_s
  (1B); unsigned 32 emits wrap+extend_i32_u (2B).

Final size: corpus total **158374B (-21.1% vs unit19)**,
median **620B**, p90 977B, max **4048B** (81_kv_store,
gzip 2698 -> 1992B), 963 2746B, gzip median 453B;
examples total **35828B (-47.0%)**, median 1437B,
max 4116B, release_provenance 2201B.

Verify: dune build -j2 rc0, test_wasm **44/44** (+2 helper,
+2 trunc), census rerun **1942/1942 pass**, all failure
classes 0, no regression. Remaining size is mostly real
code + import/export names (host contract names kept:
env/memory/heap/table/main unchanged).
