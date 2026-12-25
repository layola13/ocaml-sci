# Definition-level SA incremental cache (duck-db)

2026-12-23, user order: refine the incremental cache from
module/chunk level to definition level, storage via ugly
duckling's (chouxiaoya) duck-db.  duck-db phase41 `a1a98fb` was
BEAR-verified usable first (real graph 935 defs / 3040 call edges:
cold open ~0, reverse closure 0.0002s vs sqlite 0.0085s,
upsert+save faster, lookup tied; torn-tail load ok, mid-file byte
flip detected by checksum, garbage tail errors loudly).

## What this unit is / is not

Real in this unit:

- `lib/def_cache.ml`: SA source split into top-level definitions
  (`@const` / `@extern` / `@name(...)` functions / other `@word`
  directives / preamble), sections partition the source
  byte-for-byte.
- Per-definition hash (Digest hex of the section).
- Reference graph: `call @name` = Call edge; any other `@name`
  mention = Inline edge (**approximation**: SA text has no
  explicit inline marker here, so address-of / table / tail
  references count as inline; conservative over-approximation,
  closure only ever widens); `&CONST` or a bare token naming a
  `@const` = Const_ref edge.
- Invalidation closure = changed/new/deleted definitions plus
  reverse dependents over the union of stored and current edges
  (an edge removed in this edit still invalidates once).
- Replaceable storage (`Def_cache.STORE` module type):
  `Duck_store` (production; vendored `lib/duck_db.ml`, phase41
  `a1a98fb`, unmodified below the provenance header; tables
  `defs(name,hash,section)` + `edges(src,dst,kind)`, indexes on
  `defs.name`, `edges.dst`, `edges.src`; only the closure is
  upserted via `upsert_changed_rows`, reuse fetched via
  `lookup_many_by`, reverse dependents via `lookup_many_by` on
  `edges.dst`) and `File_store` (naive Marshal whole-state file,
  correctness witness that the interface is not duck-shaped).
- Opt-in CLI: `sa def-cache <file.sa> --def-cache-dir DIR -o
  out.sa [--store duck|file]`.  Default `build-asm` behaviour and
  output are untouched.  Stats line on stderr:
  `[def-cache] store=duck defs=N edges=N changed=N deleted=N
  closure=N reused=N wall=Ts`.

**Unit boundary (not claimed):** a cached section is the SA
definition block, not a per-definition ASM/object section.
Assembly concatenates reused (hash-verified, fetched from duck)
+ rebuilt sections in source order and is byte-identical to the
input source.  Reuse therefore does not yet skip ASM emit work;
per-definition ASM section emit + assembly is the next unit, and
that is where the compile-time saving lands.  End-to-end today,
def-cache + build-asm on a one-definition change is *not* faster
than the module cache (numbers below) — the invalidation
granularity and the duck storage path are what this unit proves.

## Real-unit validation (2026-12-23, BEAR local)

Unit: `sla-native/out/tool_updates.sa`, 5,349,201 bytes,
290 definitions (98 @const + 56 @extern + 135 functions +
preamble), 640 edges.

- Cold: changed=290 closure=290 reused=0; assembled SA
  byte-identical to source (`cmp` clean).
- Hot (unchanged): changed=0 closure=0 reused=290; assembled
  byte-identical.
- One definition changed (`@run_folds` body immediate 8 -> 9):
  changed=1, **closure=2** (`run_folds` + its caller `@main`),
  reused=288/290 sections fetched from duck; assembled SA
  byte-identical to the modified source; `build-asm` of the
  assembled SA byte-identical to `build-asm` of the modified
  source directly (16.1 MB `.s`, `cmp` clean).
- duck file: 5,424,261 bytes for the 5.35 MB unit.

Probe: `test/def_cache_test.exe` (synthetic unit, both backends
must agree: cold/hot/leaf-change closure=3/const-change
closure=3, partition exactness, edge classification) — 37/0.

## Timing vs module cache (same unit, wall clock, median of 3)

Module cache = `build-asm big.sa --cache-dir DIR --out-dir DIR`
(whole-chunk key; one changed definition recompiles the chunk).
Def-cache = `def-cache` assemble only (no ASM emit — see
boundary above); add ~0.95s build-asm for end-to-end `.s`.

| tier | module cache | def-cache (assemble only) |
|---|---|---|
| cold | 0.985s | 0.130s |
| hot (unchanged) | 0.076s | 0.149s |
| one def changed | 0.929s (whole chunk) | ~0.13-0.23s, closure 2/290 |

Reading: module-cache hot is just a `.s` copy, so it wins the
unchanged tier.  On a one-definition change the module cache
pays a full recompile; def-cache pays only split/hash/closure/
fetch/store for 2/290 definitions — but until per-definition ASM
sections exist, the subsequent build-asm still emits the whole
unit, so end-to-end changed-tier is not yet a win.  Next unit:
per-definition ASM section emit keyed by definition hash +
closure, assembled from duck, which converts the 2/290 rebuild
set into skipped emit work.

Known costs/observations: hot def-cache (0.149s) is dominated by
hashing the whole source, `select_all` hash listing (materializes
sections), fetching + hash-verifying all reused sections, and
writing the assembled SA.  A hash-only listing path in duck-db
and skipping the assembled-SA write would cut this; not done
here.  duck-db garbage-tail load error and large-graph first
index parse (~0.43s at 32k defs) remain observation items from
the phase41 verification.

## Unit 2: per-definition ASM sections (2026-12-23)

`sa def-cache-asm <file.sa> --def-cache-dir DIR -o out.s
[--store duck|file]` — object mode.  Each function's exact ASM
byte slice (COMDAT wrapper / bare alias included) plus the text
literals and panic stubs it introduced is stored in duck-db
(`asm_defs` table; `asm_meta` holds the regime envtag).  On a
change, only the invalidation closure is re-emitted; the rest is
spliced from the store, and the suffix panic/text regions are
rebuilt as the union over reused + re-emitted sections.

Route: in-process emit.  The module is parsed and verified
whole and module-level emit facts (inline plan, pure-callee
closure) are computed on the full module; `Emit_asm.emit_asm`
gained `?only_funcs` / `?capture` / `?hash_text_labels` for
this.  Text-literal labels are content-hash derived in this
regime (default emit unchanged, byte-identical), so a section
references the same label whether emitted alone or in a full
emit.  A spliced result is therefore byte-identical to a full
emit in the same regime — verified by `cmp`, by `as` object
identity, and by linked-run output identity on the real unit.

SA version retention (2026-12-24, user order): the cache
database retains the SA version (`lib/sa_version.ml`:
version + cache epoch, bump epoch on any SA semantics/emit/
stored-format change).  It is stored as global meta
`sa_version` plus a per-unit stamp `sa_version:<unit-id>`,
folded explicitly into the envtag digest (the exe stat
fingerprint alone misses an upgrade/downgrade preserving
size/timestamps, and the version string alone never moved),
and written as the `batch_state.tsv` header line.  A missing
(pre-version database) or mismatched per-unit stamp ignores
that unit's manifest/layout/hot record and rebuilds full; a
mismatched batch_state header ignores every record (no
stat-skip).  The per-unit stamp, not the global one, is the
gate: a global stamp overwritten by the first rebuilt unit
would falsely bless the rest after an interrupted upgrade.

Fallback to full emit (reason reported on stderr, never
hidden): cold/envtag mismatch (envtag digests SA version +
cache epoch + backend build fingerprint + all `SA_*`
switches), closure covers all
functions, @test functions, duplicate function names,
regalloc/density regime, missing/mismatched cached section,
text-label conflict, suffix markers absent.

Real unit `tool_updates.sa` (290 defs / 135 funcs, 16.0MB `.s`),
wall clock, BEAR local:

| tier | def-cache-asm | module cache |
|---|---|---|
| cold | 1.12s (full emit + store 135 sections) | 0.98s |
| hot unchanged | 0.69s (splice, closure 0, reused 135) | 0.084s |
| one def changed | **0.66s (closure 2/135, reused 133)** | 0.99s (whole chunk) |

Changed-tier is a real end-to-end win (~1.5x vs module cache,
~1.7x vs full emit 1.09s) and the output is byte-identical to
full emit.  Honest limits: unchanged-hot still loses to the
module cache (which is just a `.s` copy), because route A pays
whole-module parse+verify (~0.49s of the 0.66s) plus fetching
16MB of sections from duck.  Skipping verify for hash-unchanged
definitions is a referee-semantics question, not done here.
Cold pays section storage on top of full emit.  Whole mode is
not spliced (object + runtime link is the unit posture);
density/regalloc sections are not spliced yet.

Probe: `test/def_cache_test.exe` 67/0 (both stores; ASM cold /
hot / leaf+text change closure=2 / revert / const change, each
byte-identical to full emit, panic-stub + text-literal union
exercised under SA_IMM32_MOV/SA_PANIC_STUB).

## Unit 3: hot unchanged fast path + std hot package

User priority 2026-12-23 23:08: hot-cache incremental and the
std precompiled hot-package direction.

Hot unchanged: each unit stores a hot record in meta (source
digest, envtag, prefix, final suffix, ordered section keys)
under `asm_hot:<unit-id>`; a digest+envtag match reassembles
prefix+sections+suffix with no split/parse/verify and no store
write (reason=hot).  Per-unit manifest (`asm_manifest:<unit-id>`)
keeps changed/closure accounting separate when several units
share one directory.  Persistence is batched: one duck save at
close per assemble.

Content-addressed sections (asm_sections keyed by fingerprint,
not name): fingerprint = digest(envtag, name, normalized own
hash, sorted transitive dependency fingerprints over
call/inline/const_ref edges; cycle back-edge contributes own
hash).  Emit set = functions with no fingerprint hit, so a
section seeded by another unit (std hot package:
`def-cache-pack std.sa --def-cache-dir DIR`, then app units use
the same DIR) is reused on first compile.  Deleted definitions
no longer evict sections.  Normalization for cross-unit hits:
const identity is content (emit regime labels consts by content
hash COMDAT, `sa_k_*`), const names in bodies hash by content,
frontend-generated `sla_tNNNN` temps and `L_..._NNNN` labels
canonicalize by first appearance.  Reused sections may differ
from a fresh emit only in local label numbering; the assembled
object is byte-identical (verified below).

Real units, BEAR local, wall clock (validate_hot.sh in
defcache-asm-evidence): seed `tool_updates.sa` (290 defs/135
funcs) 1.28-1.70s cold full; hot unchanged 0.105-0.153s process
wall vs module-cache hot 0.115-0.129s (parity, was 0.69s).
Cross-unit: `ai_job_outcomes.sa` (292 defs/101 funcs) first
compile in the seeded package reused 63/101 sections, 0.533s vs
0.571s fresh-dir full; assembled `.o` byte-identical to fresh,
linked run output byte-identical (45 lines, same rc).  One-def
changed splice closure 2/135 reused 133, byte-identical to full
emit; wall readings 0.86-1.01s under shared load vs module
changed ~1.01s (unit-2 reading was 0.66s on a quieter machine;
parse+verify+fingerprint+fetch of 16MB sections is the floor).
Revert is a pure section hit (closure 0, reused 135).

Probe: 83/0 (adds hot reason=hot, cross-unit package seed/app
reuse 2/3 with closure=1, per-unit hot records, both stores).

## Unit 4: skeleton splice -- parse+verify only the closure

User order 2026-12-24: cut the parse+verify floor; verify only
the invalidation closure, unchanged definitions skip parse/verify
by hash, the std hot package skips std parse.

Route: when every top-level form is splitter-exact
(@const/@extern/@name(...) functions/preamble; @export/@test/
@import/macro directives keep the whole-module path, as do
duplicate names and regalloc/zero-elide density), the splice no
longer parses the whole module.  It builds a skeleton module:
consts/externs/preamble verbatim, every function header line,
full bodies only for the emit closure plus small callees within
two call hops (the only bodies inline expansion can reach; a
larger callee is never inlineable and its stripped dummy body --
1MiB stack_alloc + panic -- is rejected by the inline stack-byte
gate, so inline verdicts match the full module).  Only that
skeleton is parsed and verified: unchanged definitions were
verified when their section was stored under this envtag and are
trusted by section hash.  Pure-callee and recursive facts, which
stripped bodies cannot carry, are recomputed from per-section
impure seeds stored with each ASM section plus current call
edges, and passed to emit as overrides (defaults unchanged for
every other caller).  Any doubt falls back to the whole-module
splice, which re-raises a genuine error in a changed definition.
Reason is reported as `splice-skeleton`, never hidden.

Supporting cuts: manifest v2 caches edge kinds + normalized
definition hashes, so unchanged definitions are neither
re-scanned for edges nor re-normalized (only the section Digest
is recomputed); split no longer materializes non-@ lines;
profile switches no longer rekey the envtag.

Real unit `tool_updates.sa`, BEAR local, load ~3 (parallel
queue; ratios are the reading, absolutes are inflated):
one-def changed interleaved paired median def-cache-asm 0.573s
vs module cache 2.433s (0.24x; previously ~0.9x), closure 2/135
reused 133, splice byte-identical to fresh full emit.  Cross-unit
std package: `ai_job_outcomes.sa` first compile in the seeded
package 0.696s vs 1.230s fresh full (0.57x; previously 0.93x),
reused 63/101, assembled `.o` byte-identical to fresh (`.s`
differs only in local label numbering inside reused sections).
Hot unchanged parity with module cache (0.307 vs 0.297s).
Profile of a changed splice: split+edges+closure 0.09s,
fingerprint ~0, fetch 0.03-0.11s, skeleton parse+verify 0.07s
(was parse+verify+fingerprint 0.81s); the remaining floor is
fetching/writing 16MB of sections plus duck save.

Probe: 87/0 (adds splice-skeleton reason checks on leaf-change
and cross-unit package app, both byte-identical to full emit).

## Unit 5: splice direct .o (fragment merge)

`sa def-cache-obj <file.sa> --def-cache-dir DIR -o out.o
[--unit-id ID]` -- reused definitions merge their stored
encoded fragments, only the invalidation closure is re-emitted
and fragment-encoded; no whole .s is written and no `as` runs
on the hit path.  Encoder rejection falls back honestly to
whole-encode/`as` with the reason reported.  Fallback .s
completeness (fetch reused section text before rendering),
fragment self-heal, stale-fragment clear, and @import/INCLUDE
cache bypass are guarded.

Real unit `tool_updates.sa`, loaded machine: hot 0.146-0.186s;
one definition changed closure 2/135 reused 133,
0.345-0.410s vs module-cache obj ~4.0s; seeded-package app
first compile 0.766s vs 1.287s fresh; changed/revert/app .o
byte-identical to fresh full.  The 100-module gradient then
exposed the unchanged-unit floor that unit 6 cuts.

## Unit 6: batch single process + stat/manifest hot skip

User order 2026-12-24: 1-second target -- changing 1 definition
in a 100-module project, rebuild-all posture, must land under
1s.  The gradient curve (k = 1/10/20/50/100 cumulative changed
definitions, rebuild all 100) exposed the floor: at k=1 the
per-module def-cache-obj path cost 11.18s, slower than the
module cache (5.08s), because every unchanged unit paid a fresh
process, a duck load, fragment fetch/merge and a whole .o
rewrite (~110ms/unit).  Emit was never the floor.

`sa def-cache-obj-batch --def-cache-dir DIR manifest.tsv
[--store duck|file]` -- manifest lines
`unit-id<TAB>src.sa<TAB>out.o` (or `src.sa<TAB>out.o`).  One
process for the whole project: the store opens lazily on the
first unit that needs work and closes once at the end (one duck
load, one journal save).  A unit whose source stat
(size/mtime/ctime/inode) and .o stat still match its record in
`DIR/batch_state.tsv` under the same envtag is stat-skipped:
no source read, no duck open, no fragment fetch, no .o
rewrite.  Stat moved but content identical (touch, checkout
refresh) is digest-skipped after a source digest proof, and
the record stat is refreshed.  A deleted/tampered .o, a changed
source, or an envtag change always reprocesses; @import/INCLUDE
units are never recorded cacheable.  Trust model is git's
racy-stat model (see the racy fix below): a record whose
source mtime/ctime is within 2s of when the record was
captured/last digest-proven is racy and digest-proves
instead of stat-trusting; aged records pure stat-skip.
`SA_DEFCACHE_BATCH_DIGEST=1` forces a content digest proof
before every skip.  Duplicate unit-ids/outputs are rejected.

Gradient retest, same 100-module simulated project (22 real SLA
units rotated), load ~1.1-1.8, rebuild-all end-to-end to .o,
def-batch vs module cache (per-module process, its only
interface):

| changed defs k | def-batch | module cache | ratio |
|---|---|---|---|
| hot unchanged | 0.104s (99 skip + 1 processed) | 4.35s | 0.024x |
| 1 | **0.41s** (99 skip) | 5.32s | 0.076x |
| 10 | 1.47s | 7.83s | 0.19x |
| 20 | 1.98s | 8.60s | 0.23x |
| 50 | 7.39s | 19.18s | 0.39x |
| 100 | 10.30s | 26.44s | 0.39x |

Each gradient round processes only the newly changed units
(previously changed units stat-skip), which is the real
edit-rebuild posture.  Seed: def batch 33.0s vs module 49.5s.
After the gradient, a further unchanged batch stat-skips
100/100 in 0.016s process wall.  Skipped units' .o hashes were
verified byte-untouched every round.  Correctness sample
(batch .o vs fresh-dir full .o) 7/10 byte-identical, same as
the per-module path: the 3 differences are cross-module reused
sections (local label numbering / stack slots / register
choice), semantic equivalence not byte-proven -- unchanged
caveat, not introduced by batch.

Probe: def_cache_test 135/0 (adds batch cold / stat-skip /
touch digest-skip / one-change closure=2 / deleted-.o rebuild /
envtag rekey, both stores).

## Unit 7: changed-unit slope (k=50 under 3s)

User order 2026-12-24: the fine gradient (k = 1/2/5/10/20/30/50
independent rounds) showed k=50 at 10.70s -- passing at k=1-2
is not passing.  Target: 50 changed definitions rebuild-all
under 3s, marginal slope from ~0.21s/changed module to under
0.05.  Per-changed-module profile (50 units, aggregate marks)
found the slope was not emit:

1. `@import`/`INCLUDE` bypass scan was a naive
   `String.sub`-per-position substring search over the whole
   source, run twice per changed unit (assemble + batch
   cacheable check): ~0.16s of a 0.26s unit wall.  Now a
   memchr-anchored scan, once; cacheability is read off the
   assemble reason.  Source digest computed once per unit
   instead of up to three times.
2. Duck journal: hex-encoded Marshal meta/texts doubled
   journal bytes, manifest v1 was written alongside its v2
   superset, and batch rewrote the hot prefix/suffix record
   per changed unit.  Meta/texts now ride raw in binary-safe
   cells (legacy hex decodes), v1 is read-only legacy, and
   batch does not store hot records (stat-skip supersedes
   them; a stale hot record stays digest-valid for a revert,
   a deleted .o rebuilds via splice).  Duck auto-compaction
   threshold raised 8MiB -> 64MiB for this store: a def-cache
   directory is rebuildable, and the ~150MB snapshot rewrite
   at batch close (~1s) dwarfed the append it saved; the
   bounded cost is journal replay on open.
3. In-process caches: content-addressed section/fragment
   entries, meta (write-through), decoded fragments and
   prefix/suffix text encodings repeat across units in a
   batch and are cached by key/digest.
4. Skeleton inline-callee inclusion was bounded by 64KiB
   section size; inlineability is bounded by instruction
   count (SA_INLINE_MAX_BODY, default 128), so inclusion is
   now line-count bounded (max_body + slack).  Skeleton
   parse+verify aggregate over 50 changed units fell
   1.05s -> 0.37s.
5. Batch parallelism: `--jobs N` (default 2; measured best
   on this 1.5-CPU box, jobs=1 k=50 3.46s, jobs=2 2.33s,
   jobs=4 2.97s in interleaved trials).  Stat-skip stays in
   the parent; changed units run in forked workers on a
   copy-on-write store snapshot, store mutations are
   recorded and replayed by the parent in chunk order, and
   a dead worker's chunk is redone serially (mutations not
   replayed).  Cold seed loses some cross-worker section
   reuse (seed 16.3s here vs 21s serial earlier runs under
   different load; not a controlled comparison).

Gradient retest, same 100-module simulated project, independent
rounds from hot seed, rebuild-all to .o, load ~1.6:

| changed defs k | def-batch |
|---|---|
| hot unchanged | 0.180s (96 skip + 4 processed) |
| 1 | 0.15s |
| 2 | 0.17s |
| 5 | 0.33s |
| 10 | 0.47s |
| 20 | 0.99s |
| 30 | 1.67s |
| 50 | **2.51s** |

Marginal slope k=1..50 ~0.048s/changed module (was ~0.21).
Skipped .o byte-untouched every round.  Correctness sample
(batch .o vs fresh-dir full .o) 5/10 byte-identical this run
(7/10 in serial runs): parallel seed changes which reused
sections a unit splices, and cross-module reused sections
differ in local label numbering / stack slots / register
choice; semantic equivalence is still not byte-proven -- the
standing caveat, widened by parallelism, stated plainly.
Hot rounds still reprocess a few units whose recorded .o stat
does not match on the immediately following batch (also seen
serially); the next batch stat-skips them.

Probe: def_cache_test 135/0 (batch now exercised at
parallel=2 on both stores, covering worker mutation replay:
cold parallel, stat-skip, touch digest-skip, one-change
closure=2, deleted-.o rebuild, envtag rekey).

## Slope round 2: incremental .o patch + scale curve

Batch changed units no longer re-merge the whole .o when the
new fragment list is structure-identical to the layout stored
at the previous render (same sections/sizes/labels/relocs/
fixups/aligns; only payload bytes and rela addends may move,
call fixups kind 0 only).  The patch is a list of byte ranges
plus rela addend deltas applied in place to the previous .o;
the layout meta now also stores the ELF section table, so the
normal path never reads or rewrites the whole .o.  Any doubt
(structure drift, totals mismatch, duplicate patched section,
NOBITS payload, jmp/jcc fixup) falls back to the full merge.
Changed-ness is judged on payload digests, not content keys:
a same-key fragment overwritten by another unit copy must not
be mistaken for the payload already in the .o.
SA_DEFCACHE_PATCH_VERIFY=1 full-merges and byte-compares the
patch result (failwith on diff); verified over the full
100-module gradient, patch == full merge every round.
Also: batch no longer MD5s the whole source per changed unit
(touch detection is definition-hash based: changed=0 with a
matching layout is an empty patch, reason digest-skip), new
sections encode their fragment once, and the batch process
raises its minor heap (whole-source allocation was GC-bound;
job-read 0.86s -> 0.14s per 100 changed units).

100-module gradient, independent rounds, load ~1.1-1.6:
k=1 0.17, 5 0.28, 10 0.38, 20 0.91, 30 1.30, 50 2.09,
60 3.07, 70 3.57, 80 3.90, 90 4.12, 100 4.86s.
k=100 is still above the 3s target -- stated plainly.
Remaining per-100 CPU: obj-render 1.55, emit-closure 1.39,
split+edges+closure 1.37, skeleton-load 0.76, frag-decode
0.48, skeleton-verify 0.33 (jobs=2, wall 4.92s profile round).

Scale curve, samebench rules, k changed definitions in k modules:

| N modules | hot | k=1 | k=5 | k=10 | k=50 | seed |
|---|---|---|---|---|---|---|
| 100 | 0.077 | 0.15 | 0.28 | 0.48 | 2.97 | 14.1s |
| 200 | 0.043 | 0.15 | 0.28 | 0.35 | 2.86 | 22.3s |
| 300 | 0.118 | 0.16 | 0.29 | 0.63 | 1.89 | 30.7s |
| 500 | 0.163 | 0.16 | 0.29 | 0.55 | 2.04 | 47.7s |
| 1000 | 0.345 | 0.16 | 0.29 | 0.41 | 1.90 | 86.5s |

Load 1.2-2.5 across the run, so k=50 spread (1.89-2.97) is
mostly load noise.  Reading: wall depends on k, not N --
k=1/5 are flat 0.15/0.29s from 100 to 1000 modules, the
stat scan is not the floor.  Fit wall ~= 0.12 + 0.037k
(k=50 median ~2.0s); extrapolated k=100 ~= 3.8-4.9s,
k=200 ~= 7.5-9.5s at any N in this range; the 3s line sits
near k=75.  Hot scan grows slowly (1000 modules 0.35s,
including 43 reprocessed units whose recorded .o stat moved).
Skipped .o untouched every round.  Correctness sample still
3/10 byte-identical vs fresh full (cross-module reused
section caveat unchanged; patch itself is byte-equal to the
full merge of the same fragments, verify-proven).

Probe: def_cache_test 139/0 (new: imm-only batch change
obj-patches and lands byte-identical to a fresh full encode,
both stores), obj_encode all pass.

## Slope3 + semantic gate (2026-12-24, bear-defcache-slope3)

Allocation-context key (ctx4): a caller fingerprint carries
its own normalized hash, recursive flag, and per callee only
what emit reads -- small/tainted callee bodies recursively,
large callee header + pure flag + exact est_cost bucket
("unk" until exact est is captured).  Closure per 100
changed modules 297 -> 207, emit-closure CPU 0.97 -> 0.60s,
context computation ~0.10s.  Exact est_cost is captured from
emit, persisted in manifest v5 (only v2+v5 written), shared
across units by definition hash; skeleton dummy bodies carry
real stack_bytes plus a dynamic stack_alloc reject marker,
and unknown exact est for a stripped inner callee falls back
to the whole-module splice.  Self-edges are kept (manifest
v3+), and emit stack-area/pin/slot-share ordering is by body
discovery order, not generated names or Hashtbl buckets, so
a section depends on body structure alone.

Gradient (100 modules, rebuild all): k=1 0.08-0.10, k=10
0.35-0.48, k=50 1.70-2.17, k=100 3.60-4.14s loaded --
100 changes within 3s NOT reached on this machine.
Semantic gate expanded to all 100 modules vs fresh full:
81/100 byte-identical (sample was 10/10; the full sweep
exposed inline-verdict flips the sample missed, localized
by normalized disassembly diff).  Duck index-checksum
corruption reproduced twice at 248-282MB journal size;
corruption degrade-to-full and concurrent same-dir locking
remain unimplemented.  def_cache_test 142/0.

## Expert review v2 fixes (2026-12-24, bear-defcache-expert2)

Verified item by item; adopted and fixed: @export/@test/
@ffi_wrapper/@gpu bodies were classified Other and hidden
from fingerprint (stale reuse on body edit) -- now Func with
real name, skeleton still excludes them; // comment lines no
longer count as instructions in small_callee; bare `call g(x)`
creates a call edge; identical consts emit one sa_k_ COMDAT
definition; ENV!/OPTION_ENV! units bypass the cache like
@import (environment value is outside every key/stat record);
project lock is flock(2)+O_CLOEXEC on every entry (SLA/SA
share one .defcache.lock; lockf would not exclude flock);
batch patch only onto the exact .o stat the record describes
-- tampered/replaced .o or worker-death redo falls back to
full fragment merge + atomic replace (also makes addend
deltas non-replayable); syncfs ctime refresh no longer
touches the source record.  tools/defcache_gradient.py is
the reproducible synthetic all100 gate (cache-on vs
fresh-full byte compare); real-unit curve unchanged.

Not yet closed, not claimed: def-cache emit inlines less
than default build-asm (gate baseline is def-cache cold, not
default); parent serial tail/fetch-all-fragments;
length-changing edits fall back to full
merge.  Opt-in only; k=100 3s target still not reached.

## Racy stat-skip fix (2026-12-24, bear-defcache-expert2)

Expert repro: same-size rewrite inside a coarse fs
timestamp tick left a stale .o 26-28/30 (stat tuple
unchanged).  Reproduced here under coarse-tick semantics
(recorded mtime restored, record ctime = live ctime, as a
1s/2s-granularity fs reports): 30/30 stale stat-skip
before, 0/30 after; on this ns-granularity fs the rapid
rewrite loop was already 0/30 (ctime moves).  Fix is git's
racy model: each batch record carries `recorded_at` (wall
time its stat was captured / last digest-proven, 15th
field; pre-racy 14-field records parse as recorded_at=0,
always racy, digest-prove or reprocess once).  A record is
racy when max(src mtime, src ctime) >= recorded_at - 2s
(FAT tick, the coarsest defended granularity): only then
could a later same-size edit land in the recorded tick.
Racy units never stat-skip; the parent reads+digests the
source against the recorded digest (recorded at build time
for young sources only -- an old source's record can never
become racy and pays no digest) and digest-skips on match
(refreshing recorded_at, no store open, no .o rewrite, no
syncfs) or reprocesses on mismatch.  Future-dated sources
stay racy until wall time passes them, as in git.  Once
recorded_at is >2s past both timestamps any edit moves a
tick, so unchanged old sources keep pure stat-skip (no
source read): synthetic gradient hot 0.02s and k=1
0.02-0.03s, byte-identical 100/100, same as pre-fix
baseline (hot 0.02, k=1 0.04, same machine/load noise).
Residual: timestamp granularity >2s, and same-tick
tampering of the .o itself (patch/stat still trust the
recorded .o stat tuple), are not defended.
def_cache_test 199/0 (adds aged pure stat-skip, coarse-tick
same-size rewrite reprocess + fresh-encode equality, racy
hot digest-skip, pre-racy migration, both stores).

## Storage bounds: journal growth, eviction, seed RSS (2026-12-24)

Expert remainder: duck journal growth (25 rounds wall up 7x,
~1MB/unit, 1.03GB compaction OOM, seed RSS 3.69GB).
Reproduced locally at 83fb033 on 10 distinct real SLA units,
seed + 25 rounds changing 1 definition in every unit per
round, jobs=1: duck file grew a constant 178,769 journal
bytes per unit-round; live snapshot grew ~107KB per
unit-round (35.5MB seed -> 56.9MB at the round-20
compaction).  Mechanisms, all structural, none bounded:

- Content-addressed asm_sections/asm_fragments rows were
  never evicted; every edit's closure sections/fragments
  accumulate forever, so live size, journal replay on open,
  and index builds all grow with total edit history.
- Both manifest v2 (downgrade) and v5 were journaled whole
  per unit per round.
- Duck's journal-outgrows-snapshot compaction rule fired
  below the explicitly raised 64MiB threshold (round 20
  above, journal 35.8MB), rewriting the whole snapshot;
  snapshot_plan materializes every table plus all segment
  payloads resident, ~2-3x file size RSS, so a 1.03GB
  cache compacts into OOM.
- Seed RSS: in-process caches were count-bounded (16384
  entries at ~100KB/section is not a bound; section +
  fragment + decoded + digest + encoded-text caches each
  held the corpus) and batch set Gc.space_overhead=200
  (heap target 3x live).  Local seed HWM 195MiB at 10 units
  jobs=1 extrapolates to the expert's 3.69GB at 100 units
  jobs=2 (not re-run at that scale here: shared box).

Fixes on bear-defcache-storage-20261224 (based 83fb033;
integrated onto the racy line 2026-12-25 on
bear-defcache-integrate-20261225):

- Eviction cap at store close: past SA_DEFCACHE_MAX_BYTES
  (default 384MiB, 0 disables; above the measured 100-module
  seed working set ~294MB), prune section/fragment rows no
  stored layout/hot record or in-process cache references,
  plus stale manifest v1-v4 meta.  Key enumeration reads
  only persisted index segments (new Duck_db.index_keys_
  with_len); deletes are chunked keyed batches (journal
  carries keys only).  Deleting a content-addressed row is
  correctness-safe (miss + re-emit).  Reclaim forces a
  one-save compaction when dead bytes are large or the
  file overshoots cap+16MiB; a reachable working set over
  cap is kept whole.  File_store mirrors the contract.
- Explicit journal-compaction thresholds now disable
  duck's outgrows-snapshot rule (default-threshold users
  unchanged), so the 64MiB bound actually amortizes.
- Manifest v2 no longer written (reader kept;
  SA_DEFCACHE_MANIFEST2=1 restores).  A downgraded binary's
  envtag differs and forces full emit; stale/absent v2
  costs changed-set precision only.
- All in-process caches byte-budgeted at 96MiB wholesale
  clear; batch space_overhead 200 -> 80 (heap 1.8x live);
  close drops store caches + full_major before a big save
  so they do not stack on the compaction peak.

Retest, same 10-unit 25-round bench: journal 151,150
bytes/unit-round (-15.5%); no round-20 compaction spike,
round wall flat 0.49-0.61s (was 0.44-0.94 with 1.14-1.52s
spikes, load differed); seed child maxrss HWM 195 ->
150MiB.  With cap forced to 40MiB the file peaked at
57.9MB and compactions dropped it to the 36.3MB reachable
live set (rounds 16/20/24) instead of growing unbounded.
def_cache_test 197/0 (new storage probe both stores:
cap=1 eviction revert/changed byte-identical to fresh,
manifest2 not written, planted stale v2 pruned); synthetic
gradient all100 byte-identical 100/100 at k=1/10/50/100.

Not claimed: streaming snapshot_plan (compaction RSS is
still ~2-3x live file; the cap bounds live, it does not
make compaction O(1) memory); reachable working set over
cap still compacts at its size; dead-unit meta (layout/hot/
manifest of units removed from the project) is not pruned,
so their keys stay reachable; 100-unit seed RSS and the
expert's exact 1MB/unit-round edit shape not re-measured
on this shared box.

## all100 fixed-input gate (2026-12-25, expert validation record)

Expert checked db072a1 (pre-generator) and correctly found no
reusable 100-unit gradient generator/fixed inputs in-repo; the
synthetic gate added in 83fb033 closed the existence gap but used
same-length immediate edits only (patch best case) with unpinned
inputs and no CI wiring.  tools/defcache_gradient.py now:
deterministic pinned-seed corpus (100 modules, varied sizes,
const/@export/small-callee/chain), aggregate input SHA-256 pins
per state (seed 991a5cb4..., k=100 7b2cc0f2...; generator change
fails loudly), per-unit inputs-<state>.tsv audit manifest, six
change kinds cycling (same-length imm, length-changing imm,
const, @export body, small-callee body, added definition),
cache-on vs fresh empty-cache byte gate at k=1/10/50/100,
tamper-one-byte restore + safe stat-skip phase, and a reported
(not gated) default build-asm identity count -- 0/100 here, the
const-COMDAT regime difference, not an equivalence verdict.
Wired as the defcache_all100 job in bear-ci (7 matrix jobs).
Local run: seed 1.45s hot 0.03s k=1 0.08s k=10 0.13s
k=50 0.43s k=100 0.97s, 100/100 byte-identical every k,
tamper restored.  Synthetic corpus only: real-unit k=100
4.10-4.40s / 3s target and default-regime equivalence remain
open, opt-in unchanged.
