# WASM unit 37 — size, sixth round (Muse DM 62344)

Base `2053e227` (unit36), census 1942/1942 all pass,
test_wasm 70/70. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. Size口径: examples 20 + corpus
every-8th sample 243 (same as wasm_bench/wasm_size_audit).
Contract items (export/import name shortening, memory64)
untouched, still awaiting a ruling.

## 37a quantification — remote `e51b6671`, DM 62374

`tools/wasm_size_audit.py` extended: fresh-release site
distribution, magic-body sizes, const-0-set position/zone/
peephole eligibility, eqz chains and next-op, if/else-assign
select candidates, data segment gaps, global op split,
const-add values, type signature tally.

Baseline (unit36 fresh inline included): corpus sample
total 124540B, median 483B, p90 848B, max 2539B, gzip
median 360B; examples total 30526B, median 1212B.
Composition: code 75.3%, export 5.6%, import 4.8%, data
3.4%, type 3.0%, global 2.5%.

Headroom found:
- const 0; local.set 458 sites corpus, of which 287 are
  peephole-deletable (non-param local, no prior reference
  in the body, not inside a loop construct -- wasm locals
  are zero-initialized): ~1148B. Examples 29 sites.
  403 of the 458 target scratch locals (alloc/release
  dst/prev initializers), 55 user registers.
- data segment alignment gaps 183B + extra segment
  headers ~174B (28 modules with 2 segments, 1 with 3):
  byte consts and text literals were 8-aligned for no
  reason.
- magic bodies (alloc/release inline or helper) 189,
  75900B of the 93754B code section, median body 322B:
  the alloc/release bodies remain the bulk.
- eqz;if-else swap priced impossible: the eqz is the
  i64->i32 conversion, deleting it leaves an i64 condition.
  eqz;eqz before if/br_if is 332 sites (branch on i64
  truthiness); a wrap would need a proven-small register
  classification -- not taken this unit.
- fresh sites per module: 1 site in 44 modules, >=2 in
  only 5, so extracting a fresh-release helper would save
  little and cost the unit-36 churn speed; not done.
- if/else-assign select candidates 0, dup bodies ~0,
  data suffix overlap 1B: negligible.

## 37b const-0 set/tee deletion — remote `74c8d5eb`, DM 62377

`peephole_once` precomputes eligibility per instruction:
const 0 followed by local.set/tee of a non-param local
with no prior reference in the body and loop depth 0.
Set deletes both instructions; tee keeps the const. The
fixpoint iteration re-checks, so a second const-0 set
exposed by deleting the first also deletes when nothing
wrote the local between them; local compaction then drops
newly get-only declarations.

Corpus sample 124540 -> 123131B (-1409), median
483 -> 470B, p90 848 -> 844B, gzip median 360 -> 352B;
examples 30526 -> 30406B (-120). Eligible sites reach 0.
test_wasm 71/71 (+1 const0 byte-equal pin; length pins
-8B each: alloc/release helper prev initializers).

## 37c tight data packing — remote `98166ddf`, DM 62379

Data layout aligns by kind: vtable/struct consts keep
8-byte alignment (i64 slots/fields), byte consts
(utf8/hex/repeat) and text literals align 1. Aligned
kinds are laid out first (vtable bytes are a multiple of
8, so struct follows gap-free), then byte consts and
texts; the segment table is sorted by address before the
merge fold. Every module now has a single data segment
with zero gaps. Unaligned i64 loads are valid wasm (the
memarg align is a hint only); addresses are internal and
consumed through const_addr/text_addr consistently.

Corpus sample 123131 -> 122601B (-530), p90 844 -> 840B;
examples 30406 -> 30118B (-288).

## 37d alloc dst=0 removal — remote `4a9e008d`, DM 62388

The alloc slow path no longer initializes dst = 0 (the
peephole could not delete it: the fast path writes dst
first). The bump condition tests cur instead -- cur is 0
exactly when the search found no fit, and every path
(fast fit, search fit, bump) sets dst before it is read.

Corpus sample 122601 -> 122229B (-372), median
470 -> 469B, p90 840 -> 836B, max 2539 -> 2501B;
examples 30118 -> 30054B (-64). Length pins -4B each.

Unit total: corpus sample 124540 -> 122229B (-2311B,
-1.9%), median 483 -> 469B, p90 848 -> 836B, max
2539 -> 2501B, gzip median 360 -> 351B; examples
30526 -> 30054B (-472B, -1.5%), median 1212 -> 1178B.

## Verification

dune build -j2 rc0, test_wasm 71/71, examples
hello/fib/vtable/loop_mem/host_text/release_provenance
node rc=0. Census rerun: 1942/1942 all pass (3m45s, jobs 4,
no regression).

Remaining size headroom is still contract-bound:
export/import name shortening (~3200B on the sample),
memory64 to drop 4154 i32.wrap_i64 sites, and the i64
value model itself (local.get 11303 + i64.const 6188
are the top opcodes). Non-contract items left: the
alloc/release bodies (75900B of code), eqz;eqz truthiness
branches (332 sites, needs a proven-small register
classification), and dispatch skeletons (24 br_table
bodies).
