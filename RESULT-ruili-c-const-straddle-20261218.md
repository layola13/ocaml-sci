# RESULT ruili-c @const straddle/prefix write alignment (2026-12-18)

## Verdict

PASS (evaluation conclusion: the registered shape is wider
than recorded and safely alignable; aligned in this
segment).  Byte @const destinations now write wholly
through the shadow buffer and never touch the .rodata
array; reads merge the shadow back.  No sentinel, no new
ruling needed for the aligned shapes.  Recv/read targets
that are const blocks stay registered (below).

## Baseline and chain

- Baseline `ruili-c` head
  `9e0e10b4129e7f964c4dc820e2209555deb3fe16` (pushed,
  suite 731 passed; 0 failed), local `~/workspace/ocaml-sci`,
  OCaml 5.3.0/dune 3.25.0, TMPDIR under workspace.
- Probe checkpoint
  `cefc53984000c2a9603d1f0babd9ad4d372648fc`
  (core_const_straddle, 30 checks, +282 lines test_sci.ml).
- Implementation
  `0ceef43d661e4c6cf0be26d3c977cadf96b3c9c0`
  (lib/emit_c.ml + test emit-text check), then this RESULT
  commit.  Main session pushes; worker does not push.

## Evaluation: measured shapes

Registered text (slack-shadow / funnel-out RESULTs) said a
straddling store / funnel write into a @const array writes
its in-bounds prefix into the const array, unreachable on
the checked surface because the referee forbids const
stores.  Measured (scratch
`~/workspace/ocaml-sci-tmp/const-straddle-eval/`):

- Direct borrow store: referee rejects ConstMutation both
  ends.  That part of the registration holds.
- One alias hop reaches the block on the checked surface,
  interpreter ok exit 0, C segfault 139 in every shape:
  ptr_add straddle store, alloc-slot pointer store,
  function-parameter store, memset dst, atomic_store
  straddle, fully in-bounds store, funnel sha256 out into
  an 8-byte const (straddle) and into a 32-byte const
  (in-bounds).  Byte consts emit `static const unsigned
  char`, so the prefix write hits .rodata.
- Pure slack store at exact base + 4096: both ends ok
  (shadow only), registration holds.  Past-tail arithmetic
  pointer (ptr_add 4096, store at offset 0) still segfaults
  in C: that is the unknown-pointer provenance hole, not
  this shape.
- sa_mem_free of a const pointer: referee rejects
  (InteriorPtrEscape), unreachable.
- Recv/read into a const block inside cap (fs file_read
  buf=@const cap 8): interpreter ok, C returns the arm
  error (kernel EFAULT on the .rodata page, no segfault).
  Full alignment is the recv temp-staging conversion
  already priced and muse-ruled sentinel-on-cap for the
  overshoot shape; the const-target-inside-cap shape is
  priced with it and stays registered for ruling, not
  expanded here.
- Vtable consts emit writable `uint64_t` arrays: in-bounds
  writes land in real memory like the interpreter, slack
  shadows.  Left unmarked, unchanged.

## Alignment

- New const table (`sa_const_tab`, base -> size) in the
  registry prelude; `sa_reg_init` marks byte consts
  (Utf8/Hex/Repeat/Struct_), not vtables.  Reserved-name
  table extended (+7 names incl. sa_shadow_memset).
- `sa_shadow_ensure`: a const block shadow is at least the
  const size and pre-fills the const bytes on first buffer
  allocation, so reads merge from the buffer alone.
- Write paths route const blocks wholly through the
  shadow: `sa_shadow_write` (store/out_copy/slot/memcpy
  dst/rmw/cmpxchg/atomic straddle), new `sa_shadow_memset`
  (out_zero and memset dst now share it),
  `sa_cx_atomic_store_bits` in-bounds, rmw/cmpxchg
  in-bounds takeover, `sa_cx_out_begin` forced shadow path
  with no prefix copy-in (the buffer already holds current
  bytes) and `sa_cx_out_end` no sync-back.
- Read paths merge: `sa_shadow_read` const branch (load,
  rmw/cmpxchg current value), `sa_cx_atomic_load_bits`
  const blocks take the checked load path, `sa_cx_stage`
  stages a written const block even inside its size
  (funnel reads and memcpy sources see written bytes).
- Cost: one small-hash probe per shadow read/write and
  per atomic/stage resolve; const table empty only in
  programs with no byte consts.  No call-site changes in
  core arms.

## Probe and readings

- `core_const_straddle` 30 checks, expectations verified
  against the interpreter first (scratch probe.sa ok exit
  0): funnel straddle/in-bounds sha256 byte 31/0, ptr_add
  straddle store + untouched prefix bytes, alloc/param
  alias store, memset, atomic straddle/in-bounds,
  rmw/cmpxchg in-bounds, memcpy dst, ipv4 parse into a
  2-byte const (out_zero + out_copy), base64url encode
  into 4-byte (out_begin straddle) and 8-byte (in-bounds)
  consts, esc_html staging read of a written const, pure
  slack store.  Emit-text check pins sa_const_add /
  sa_const_size.
- Manual fail-before: interpreter ok exit 0, build-c
  segfault 139 (all nine alias shapes above likewise).
- Fail-before suite: 731 passed; 1 failed; 0 skipped,
  exactly the new probe (code=139).
- Manual pass-after: build-c `cc -std=c99
  -pedantic-errors -Wall -Wextra` clean, ok exit 0;
  ASan/UBSan (detect_leaks=0) ok; nine alias shapes ok;
  recv-const shape still err exit 1 (registered).
- Pass-after suite: 733 passed; 0 failed; 0 skipped, no
  failure names (731 baseline + new probe + emit-text
  check).

## Residuals

- Recv/read cap sentinel unchanged (muse 63269); const
  recv target inside cap returns the arm error in C vs
  interpreter success, priced with the recv staging
  conversion, awaiting ruling.
- Unknown-pointer hole unchanged (past-tail arithmetic,
  host/libc bases, escaped stack pointers).
- Const atomic writes/rmw/cmpxchg are not hardware-atomic
  (shadow path, same registration as slack atomics;
  single-threaded exact).
- A const block shadow, once created, holds at least the
  const size; huge consts written once pay that buffer.
- abort-vs-sentinel, AGENTS.md deferred note, emit_asm
  divergences unchanged.  Remaining stub surface is only
  the ruled strong-symbol / not-mirrored set
  (tls/ssh/quic/db + C/ts/keyring).
