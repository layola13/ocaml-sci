# RESULT ruili-c allocation registry cut 4 evaluation (2026-12-18)

Instruction-level load/store/memcpy pricing for muse
(cut 4 of RESULT-ruili-c-alloc-registry-eval-20261218.md,
deferred there for separate ruling; muse approved all four
cuts by relay 62506, cuts 1-3 landed). Read-only
evaluation, no semantic change, no code change.

Baseline: `ruili-c` head
`20188012f65d642ba455fb2250eaa6d886321774` (cut 3,
pushed, suite 682 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no
25027, SAB / repo AGENTS.md / emit_asm / interpreter
untouched. Not pushed; main session pushes.

## Exposure, measured

Interpreter pointers are (block, offset) pairs;
`check_bounds` zero-grows a live block up to 1 GiB on any
overshoot access and traps panic 101 only for null /
negative / past-cap. Generated C pointers are raw
addresses; instruction codegen is a bare dereference at
`base + static offset` (load_expr / store_stmt / atomic
pair / cmpxchg / rmw in lib/emit_c.ml; Memcpy/Memset
instructions emit bare memcpy/memset). Cuts 1-3 guard
funnels only.

Minimal probes (scratch
`~/workspace/ocaml-sci-tmp/alloc-reg-cut4-eval/`, alloc 8
or 64, access at +4096, interpreter vs build-c + ASan):

- store p+4096 = 42, load back: interpreter ok (grown,
  reads 42); C heap-buffer-overflow WRITE 8.
- memcpy p, &SRC(8), 4096: interpreter ok (src zero-grown,
  dst grown, bytes pinned); C global-buffer-overflow
  READ 4096 (also a compile-time -Wstringop-overread
  warning, error under default flags on this cc).
- memset p, 65, 4096, load p+4095: interpreter ok;
  C heap-buffer-overflow WRITE 4096.
- atomic_store/load p+4096: interpreter ok; C
  heap-buffer-overflow WRITE 8.
- interior: q = add p, 8 (alloc 64), store q+4096:
  interpreter ok; C heap-buffer-overflow WRITE 8.

5/5 interpreter ok, C faults. Unlike funnel overshoot,
store-side overshoot is *observable*: the grown bytes
read back, so a guard cannot silently drop the write
without diverging.

## Semantic alignment, per instruction class

- Load / atomic_load overshoot: exact alignment is
  possible. The interpreter reads zero-grown bytes, i.e.
  0 (or partial bytes straddling the end). A checked load
  returning the in-bounds part zero-extended matches bit
  for bit; the growth side effect is unobservable through
  later loads (still zeros) and later funnel reads (cut 1
  staging zero-fills the same range). Only a later store
  into the slack makes growth observable, and that store
  is the store-side problem below.
- Memcpy source overshoot: exact via cut 1 staging
  (zero-fill), same as read funnels.
- Store / atomic_store / rmw / cmpxchg / memset /
  memcpy destination overshoot: exact alignment is not
  possible in place. The interpreter grows the block and
  the bytes persist at the same logical address; C
  realloc may relocate, aliases hold the old address,
  @const arrays are read-only, helper-buffer tables hold
  their own pointers. Options:
  (a) panic 101 on overshoot — the interpreter's own
      past-cap shape, safe side, registered divergence
      (slack-layout programs that run under the
      interpreter die under C instead of corrupting heap);
  (b) shadow overflow table: overshoot writes land in a
      side table keyed by (base, offset), every load
      checks it first — exact, but it is a full
      memory-translation layer: aliasing between interior
      pointers, memcpy/memset ranges, funnel reads of the
      slack, and free/realloc invalidation all have to
      agree; largest complexity step of the four cuts;
  (c) realloc-and-update-registry: only sound when the
      pointer is uniquely held, which codegen cannot
      prove in general (the release-free analysis proves
      non-escape for free sites, not unique ownership at
      arbitrary store sites).
  (a) is the honest safe side, consistent with cut 2's
  sentinel choice; (b) only if slack-store programs are
  a supported surface, which is a muse ruling.
- Null / wild / unknown pointers: interpreter traps 101
  for null and non-pointer values; C dereferences raw.
  A registry check cannot distinguish a wild integer
  from a host pointer, so unknown pointers must fall
  back (documented hole, same as cuts 1-3): host params,
  libc returns, stack_alloc blocks.

## Per-access lookup cost, measured

Microbench (scratch bench.c, generated-C registry shape
copied from the cut 1 prelude; 1024 live 4 KiB blocks,
1e8 load+store pairs rotating blocks, cc -O2, two runs
agree within noise):

- raw dereference:            1.89 ns/pair
- + exact-base hash hit:      4.5-4.7 ns/pair (2.4x)
- + exact-base interior miss: 6.7 ns/pair (3.5x)
- + interval binary search:   11.1-11.4 ns/pair (5.9x)
- + page radix (4 KiB page):  3.8 ns/pair (2.0x)
- 1-entry memo, locality:     2.1 ns/pair (1.13x)

So a check on every access makes memory-bound loops
2-6x slower depending on shape; funnel cuts paid one
lookup per call, this pays one per access. The memo
shape is cheap only with locality and needs an
invalidation protocol (free / realloc / re-register /
helper-buffer growth) before it is sound; a stale memo
entry is a wrong-size answer, worse than a miss.

Codegen surface is small (8 expression sites: load,
store, atomic load/store, cmpxchg, rmw, memcpy, memset)
but every emitted access grows, and the check needs the
registered size *at the access address*: exact-base hash
answers only when base is the allocation base. The
common shape is base = ptr_add result (interior), which
misses exact-base by construction — measured above as
the miss row, and semantically it falls back, i.e. pays
3.5x for no protection on exactly the accesses that
need it. Closing interior needs interval lookup:

- Sorted-array binary search: 5.9x, insert/delete O(n)
  memmove per alloc/free — alloc-heavy programs pay
  quadratically unless batched.
- Page radix: 2.0x and interior-capable, but every page
  of a large block needs an entry, a page holding two
  small blocks needs chaining, cross-page blocks and
  sub-page helper buffers complicate registration, and
  free must clear all pages. Registration cost moves
  from per-access to per-alloc-per-page.
- Balanced interval tree in generated C: lookup
  ~log n pointer chases, worst cache behaviour of the
  three, most generated code.

Interior lookup also retroactively closes the cut 1-3
interior funnel hole, so it should be ruled once for
both, not built twice.

## Recommended cuts

4a. Load/atomic_load checked-zero + memcpy source
    staging, exact-base only, interior falls back
    (registered). Exact alignment, no divergence.
    Cost: 2.4x on load-heavy loops where base is exact;
    interior loads pay the miss and stay unprotected.
4b. Store-side panic 101 on registered overshoot
    (option a), exact-base only. Safe-side divergence,
    same family as cut 2 sentinel. Shadow table (b)
    only on explicit muse ruling that slack stores are
    supported.
4c. Interior interval lookup (page radix shape priced
    cheapest) as its own cut, covering funnels and
    instructions together; registration rework for
    multi-page blocks is the bulk.
Or defer 4a/4b whole: referee-verified programs reach
overshoot only via slack-layout demos the interpreter
deliberately tolerates; the exposure is hand-written
.sa, same class as the pre-cut-1 funnel exposure.
Pricing either way: 4a+4b is a small codegen diff
(8 sites + 2 prelude helpers) with a 2.4-3.5x
memory-loop cost; 4c is the large step.

## Readings

- Probes: 5/5 interpreter ok, C+ASan fault as above.
- Microbench: table above, two runs.
- Full suite: 682 passed; 0 failed; 0 skipped, matching
  the cut 3 baseline; no code change, so no new failing
  names by construction.
- No code change; RESULT-only commit.

## Residuals

- Instruction-level exposure remains until muse rules
  4a/4b/4c or deferral; this segment only prices it.
- Interior/unknown-pointer funnel hole (cuts 1-3)
  unchanged; 4c would close both.
- Fixed-size out slots, non-buffer exposed pointers,
  stack_alloc: unchanged from cut 3.
- SA_MAX_BLOCK_BYTES override, narrow-declaration
  truncation, partial override, abort-vs-sentinel, repo
  AGENTS.md deferred, emit_asm divergences, json
  empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
