# WASM unit 27 — performance, second round (Muse DM 61612)

Base `3c582f15` (unit26), census 1942/1942 all pass,
test_wasm 57/57. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. Perf口径: `tools/wasm_perf.py`
synthetic cases + `tools/wasm_perf.mjs` in-process ABAB
interleaved, median of 15, each run self-checks its result;
A/A control 0.990–1.032. Load ~0.25 unless noted; absolute
times drift with machine load, ratios are within-run.

## 27a quantification — remote `a23e02ec`, DM 61692

Baseline (unit26 code): fib28 4.00/4.12ms, loop20m
13.57/13.58ms, alloc500k 2.81/2.78ms, mem20 12.41/12.54ms.
Unit26 size work did not hurt perf. Synthetic sizes:
alloc500k 780B, fib28 233B, hello 135B, loop20m 224B,
mem20 821B.

Cost-split probes (500k iterations): empty loop 0.55ms,
alloc+release pair alone 3.46ms → ~5.8ns/pair, the fattest
single item; variable size 4.29ms. Loop bodies already tight
(structured br, offset-folded loads); fib keeps tee+set pairs
around calls; the main check `i64.eq; extend; tee; eqz;
i32.eqz; i32.eqz; if` survives because an intervening
release blocks the unit-21 cmp-br fusion.

Audit (`WASM_PERF_AUDIT` in emit_wasm + `tools/
wasm_perf_audit.py`, examples 20 + corpus every-8th 243):
alloc sites const-size 215 / reg-size 4 (98% foldable);
release 3603 total, 237 owning-emitted; dead producer dst 62;
single-use producer consumed by next instruction 1545;
br 400, of which single-use compare in same segment 118.

## 27b alloc/release fast paths — remote `4c1abd67`, DM 61698

- Const-size alloc normalize folded at compile time
  (align16(max(n,16))), inline sites and `$alloc` helper
  call sites both pass the folded size.
- Alloc exact-fit head fast path: freehead block of exactly
  the wanted size pops directly, skipping the search loop,
  split and prev checks (the alloc/release churn pattern).
- Release empty-list fast path: after full validation,
  freehead==0 links the block as head directly, skipping
  the insertion walk and coalesce checks. Validation is
  unchanged (range/magic/size), so double-release and
  stale-alias semantics are preserved.

ABAB median15 (A=27a): alloc500k 2.90→1.84ms (0.636x);
fib28 0.984x, loop20m 1.000x, mem20 1.016x (noise).
Size cost: alloc500k 780→842B, mem20 821→883B (+62B per
inline alloc/release pair; helper-shared sites pay once).
test_wasm 57/57 (magic pin 3→4, length pins +82B).

## 27c single-use stack forwarding — remote `1af8121d`, DM 61739

A producer whose dst has exactly one operand use, in the
next instruction, emits straight into the consumer's operand
slot instead of set/get through a local. Producers: Op,
Load, Atomic_load, Ptr_add, Assign, Borrow, Raw_cast,
Assume_safe/borrow, non-fallible Call/Call_indirect,
helper Alloc. Consumer slots: Op a/b, Call/Call_indirect
args and fn, Load/Store/Atomic base and store value,
Return, Br/Br_null cond, Alloc size, Ptr_add base/off,
Memcpy/Memmove/Memset operands. Owning, fallible and
status-carrying dsts are excluded (a later release or
status read still needs the local). A producer that cannot
trap (pure Op, Ptr_add, copies) may forward across
release/move of unrelated registers; the unit-21 cmp-br
fusion gained the same skip, killing the main-check
extend/eqz chain. Dead pure producers (no uses, not
owning, no status) are eliminated; div/load/call keep
their trap/side-effect semantics. Consumer slots whose
other operands are pure local gets keep evaluation order
unchanged; the consumer is probe-emitted into a scratch
buffer so a missing slot emits nothing.

ABAB median15 cumulative A(27a)→C(27c): fib28
4.10→1.79ms (0.436x — call arg/result set/get pairs gone),
alloc500k 2.88→1.82ms (0.631x), loop20m 1.004x and
mem20 0.999x (flat, inside A/A control). Sizes: fib28
233→225B, loop20m 224→215B, alloc500k 842→833B,
mem20 883→878B. test_wasm 60/60 (+3 forwarding pins incl. bitcast regression;
trunc/borrow/try pins updated for the new encoding),
examples loop_mem/release_provenance/hello/fib/vtable/
host_text/std_net_misc/http2_misc/quic_misc rc=0.

## Closing

Census rerun: 1942/1942 all pass (build_fail/oracle_fail/
mismatch/host_missing/wasm_trap all 0), no regression.
dune build -j2 rc=0, test_wasm 60/60.

Remaining perf headroom: loop20m/mem20 are at the
structured-loop floor (one compare+br and the arithmetic
per iteration; V8 already merges the remaining get/set);
alloc/release churn is ~3.6ns/pair after the fast paths,
dominated by validation and header stores that provenance
semantics require. Next candidates if assigned: host-call
batching for print-heavy programs, i64→i32 narrowing where
the value range is provably small.
