# RESULT ruili-c allocation registry cut 4c (2026-12-18)

Interior interval lookup closing the funnel and
instruction interior holes together (cut 4c of
RESULT-ruili-c-alloc-registry-cut4-eval-20261218.md;
muse approved all four cuts by relay 62506, cuts 1-3
and 4a/4b landed).

Baseline: `ruili-c` head
`b639fb8b804e18527408123966dce5d76aab44d8` (cut 4b,
pushed, suite 694 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no
25027, SAB / repo AGENTS.md / emit_asm / interpreter
untouched. Not pushed; main session pushes.

Commits: checkpoint `891cbaa` (probes) ->
implementation `be2bfef` -> this RESULT. Full hashes
in the worker report.

## Implementation

`sa_reg_lookup(p)` now answers remaining bytes for any
pointer inside, or at the end of, a registered block,
not only the exact base. Every existing consumer
inherits interior coverage with no call-site change:
cut 1 read staging, cut 2 write/recv/out guard, cut 4a
load/atomic_load checked-zero, cut 4b store-side
panic 101, memcpy source staging and destination
check.

Index shape as priced in the cut 4 evaluation (page
radix cheapest: 2.0x vs 5.9x sorted-array binary
search, 3.5x exact-base interior miss):

- Exact-base hash unchanged, stays the fast path, and
  wins over an interval end match (adjacent blocks:
  end of one is base of the next).
- Blocks up to 64 KiB register one entry per spanned
  4 KiB page, end page included so end pointers
  resolve, in an open-addressing page hash (tombstone
  delete, load 1/2 grow). A page holding many small
  blocks chains them in the probe sequence; lookup
  scans that page's entries for a containing interval.
- Blocks over 64 KiB go to a base-sorted list
  (binary-search predecessor, memmove insert/delete),
  so registration never pays per page on a huge block;
  the list is empty in programs without large blocks
  and costs one test on an exact miss.
- `sa_reg_add` / `sa_reg_remove` keep the interval
  index in sync, including size-change re-register
  (helper-buffer growth, page<->large threshold
  crossing removes the old interval first). Retained
  dead helper buffers (cut 3) stay allocated, so their
  intervals stay valid; real frees unregister both
  indexes. Registry tables are malloc'd and old tables
  leaked on grow, same alloc/free accounting as the
  exact table (release_* --wrap counts stay exact).
- Live registered intervals are disjoint except
  identical base (distinct allocations / const arrays),
  so the first containing entry is the block.
- Reserved-symbol list gains the cut 4c names, plus
  sa_cx_out_ok / sa_cx_load_bits /
  sa_cx_atomic_load_bits / sa_cx_store_check, which
  cuts 2/4a/4b had not registered there.

Unknown pointers still fall back bare (host params,
libc returns, stack_alloc). A past-end pointer formed
by arithmetic (base + 4096 on an 8-byte block, then
dereferenced at offset 0) is indistinguishable from a
host pointer and remains the registered hole; the
common interior shape (ptr_add result plus offset, or
interior pointer into a funnel) is now covered.

Measured cost, this bench shape only (helper-call
load+store pairs, volatile sink, rotating 1024 live
4 KiB blocks, cc -O2, two runs): exact-base pair
~20 ns, interior pair ~31 ns (1.55x exact), unknown
pair ~14 ns. Absolute numbers are not comparable to
the cut 4 evaluation's simplified bench; the ratio is
the datapoint. Scratch
`~/workspace/ocaml-sci-tmp/alloc-reg-cut4c/bench.c`.

## Probe and readings

`core_alloc_registry_cut4c`, 20 checks, expectations
verified against the interpreter first (scratch
`~/workspace/ocaml-sci-tmp/alloc-reg-cut4c/probe.sa`):
19 exact -- interior load/atomic_load overshoot read
0, interior straddles zero-fill, in-bounds interior
rmw/cmpxchg unchanged, memcpy from interior source
zero-pads, end-pointer load reads 0, esc_html
interior-in stages zero-fill (returns 103), multi-page
(8192) and large (200000, large-list path) interior
overshoot/straddle. One cut 2 sentinel divergence:
esc_html into a too-small interior out pointer,
interpreter zero-grows and returns 8, C returns 0.
Nine interior store-side overshoot panic cases exit
229 (store, straddle, atomic_store, rmw, cmpxchg,
memset, memcpy dst, end-pointer store, large-block
interior store); interpreter zero-grows every arm ok
exit 0, verified main.exe run before encoding. Plus
an emit-text check pinning sa_reg_interior.

- Manual fail-before: build-c + ASan
  heap-buffer-overflow on the legit probe (interior
  overshoot load), store, memset and memcpy arms;
  pre-fix generated C has no sa_reg_interior (grep 0).
- Fail-before full suite: 694 passed; 11 failed --
  exactly the 11 new cut4c cases (legit probe err,
  nine panic arms code 0/139, emit-text check), no
  other failing names, no flaky this round.
- Manual pass-after: build-c `cc -std=c99
  -pedantic-errors -Wall -Wextra` clean all ten
  programs; legit ok exit 0, nine overshoot arms
  panic 101 exit 229. ASan/UBSan (detect_leaks=0)
  legit ok, store/memset/large panic exit 229.
- Stress side pins (scratch, interpreter + C + ASan
  all ok): 2000 alloc/free cycles with interior
  overshoot load each; 2000 live 64-byte blocks held
  in a pointer array, interior load + overshoot load
  each (crowded-page scan); 100 live-path 100000-byte
  blocks (large list).
- Pass-after full suite: 705 passed; 0 failed;
  0 skipped, no new failing names (694 baseline + 11
  new cases).

## Residuals

- Unknown-pointer hole above: past-end arithmetic
  pointers, host/libc/stack_alloc bases fall back
  bare. Closing that needs provenance, not intervals.
- Slack-store divergence unchanged (cut 4b): shadow
  table only on explicit muse ruling.
- Interior lookup scans same-page entries; a page
  crowded with many small live blocks makes interior
  accesses pay that scan (exact-base accesses do
  not). 1-entry memo priced in the evaluation needs
  an invalidation protocol, not built.
- Fixed-size out slots, non-buffer exposed pointers,
  stack_alloc: unchanged from cut 3.
- SA_MAX_BLOCK_BYTES override, narrow-declaration
  truncation, partial override, abort-vs-sentinel,
  repo AGENTS.md deferred, emit_asm divergences, json
  empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
