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
