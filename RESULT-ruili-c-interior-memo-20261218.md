# RESULT ruili-c interior memo (2026-12-18)

1-entry memo for the cut 4c interior interval lookup,
closing the registered residual "interior lookup scans
same-page entries; 1-entry memo priced in the evaluation
needs an invalidation protocol, not built"
(RESULT-ruili-c-alloc-registry-cut4c-20261218.md).

Baseline: `ruili-c` head
`1856b13e47dd454c0b36f58774db7fc6dc11be60` (resweep5,
pushed, suite 714 passed; 1 failed tls flaky), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no
25027, SAB / repo AGENTS.md / emit_asm / interpreter
untouched. Not pushed; main session pushes.

Commits: checkpoint `27b48c0` (probes) ->
implementation `35ba959` -> this RESULT. Full hashes
in the worker report.

## Implementation

`sa_reg_memo_base` / `sa_reg_memo_size` hold the last
interior (or exact) hit block. Lookup order in
`sa_reg_lookup`: exact-base hash first (unchanged fast
path; adjacent blocks keep exact-wins over an interval
end match), then memo (strict interior through end
pointer, remaining bytes), then the cut 4c interval
scan, whose page and large-list hits refill the memo.
An exact hit also fills the memo, so the common
alloc-then-interior pattern hits immediately. Semantics
are unchanged everywhere: cut 1 staging, cut 2
out-guard, cut 4a load-zero, cut 4b store panic,
memcpy src/dst all read the same remaining-bytes
answer, only faster.

Invalidation protocol: every registry mutation goes
through `sa_reg_add` / `sa_reg_remove`.

- Add at the memo base updates the memo size in place
  (helper-buffer growth re-register, page<->large
  threshold crossing).
- Any other add or remove whose interval (old size on
  re-register/remove, new size on add) overlaps the
  memo interval clears the memo
  (`sa_reg_memo_invalidate`).
- Unrelated mutations leave the memo, so alloc/free
  churn elsewhere does not evict a hot block.
- Address reuse is safe wherever the tables are: a
  freed memo block passes through remove (clearing the
  memo) before its address can be re-registered.

Protocol audit finding, fixed in this segment:
`sa_cx_mem_release` and the `sa_cx_mem_realloc` free
paths freed memory without `sa_reg_remove`, so an
alloc block freed through `sa_mem_free` left stale
exact/interval entries (pre-existing) and would have
left a stale memo. All three free paths now call
`sa_reg_remove` before `free`/`realloc` (no-op for
mem-family blocks, which stay unregistered by design).
Reserved-symbol list gains the three memo names.

Measured cost, bench shape only (helper-call
load+store pairs on one pointer, volatile sink, 4096
live 64-byte blocks so pages are crowded with small
blocks, cc -O2, repeated runs; scratch
`~/workspace/ocaml-sci-tmp/alloc-reg-memo/bench.c`
including generated C before/after):

- Same-block interior pair: 107-110 ns before,
  15.5-18.4 ns after (~6-7x), level with the
  same-block exact pair (12.7-16.7 ns).
- Rotating interior pair over all 4096 blocks:
  113-129 ns before, 83-94 ns after. The pair is two
  lookups on the same pointer, so the scan hit fills
  the memo and the second lookup hits it; a single
  rotating lookup still pays the scan.
- Rotating exact pair unchanged within noise
  (20.2-23.9 ns both sides); same-block exact pair
  pays two memo-fill stores.

## Probe and readings

`core_alloc_registry_memo`, 15 checks, expectations
verified against the interpreter first (scratch
`probe.sa`, ok exit 0): memo fill / overshoot-zero
repeat, switch to a second block and back, straddle
tail, end pointer, esc_html interior-in staging
repeat (103 twice), large-block (200000) interior
repeat, `sa_mem_free` then larger realloc interior
store in bounds, 100 alloc/free cycles with interior
overshoot load each (sum 4950). Two store-side panic
arms exit 229 (store after memo fill; free 8192 then
alloc 64 interior overshoot store); interpreter
zero-grows both ok exit 0, verified before encoding.
Plus an emit-text check pinning `sa_reg_memo_base`.

- Fail-before full suite: 717 passed; 2 failed --
  the emit-text memo check (condition false) and
  `ssh server openssh pubkey interop` pre-existing
  flaky. The semantic probe and both panic arms pass
  before: memo is performance-only, registered
  honestly. (First fail-before run 716/3 included the
  probe failing trap UnknownRegister for a missing
  ERR_MSG const in the probe itself; fixed in the
  probe, checks unchanged, rerun above.)
- Manual pass-after: build-c `cc -std=c99
  -pedantic-errors -Wall -Wextra` clean, probe ok
  exit 0; ASan/UBSan (detect_leaks=0) ok exit 0;
  both panic arms panic 101 exit 229.
- Protocol harness (scratch `harness.c`, direct
  `sa_reg_lookup/add/remove` calls against generated
  C): 17/17 ok -- fill/repeat/end/exact, same-base
  grow/shrink size update, adjacent exact wins,
  remove invalidates, re-add smaller, memo survives
  unrelated alloc/remove, large-block fill/repeat/
  remove.
- Pass-after full suite: 719 passed; 0 failed;
  0 skipped, no new failing names (714 baseline + 3
  new cases + emit-text check, tls/ssh flaky absent
  this round).

## Residuals

- Alternating interior accesses across two or more
  blocks thrash the 1-entry memo and pay the scan
  each time (plus one memo compare); a wider memo was
  not priced. Single rotating lookups still scan.
- Unknown-pointer hole unchanged (past-end arithmetic
  pointers, host/libc bases fall back bare; closing
  needs provenance). Mem-family blocks
  (`sa_mem_realloc` allocations) stay unregistered by
  design, and `sa_mem_copy` remains a bare memmove
  with no registry check on either side.
- Slack-store divergence, slot skip-write divergence,
  narrow-declaration truncation, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred,
  emit_asm divergences, json empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
