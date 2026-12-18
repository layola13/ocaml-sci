# wasm unit 8 — call-return provenance + free-list split/coalesce (2026-12-17)

Branch `xiaohuoche-wasm`. Muse DM 60210 next unit
(provenance+free-list), ack 60215. Unit 7 + bear merge pushed
`3321ae32`. Per user order 2026-12-17 19:57 CST each subsection
pushes and reports to Muse separately: provenance DM 60298,
free-list DM 60299, this RESULT pushed and reported on its own.

## Subsection 1 — call-return provenance

Release provenance is now a must-owning analysis
(`owning_regs_of` in `lib/emit_wasm.ml`): a register recycles
only when it is not a parameter and *every* definition of it
produces an owned heap block —

- `alloc` (stack_alloc is heap-backed in this backend and
  recycles like alloc; arena_alloc ownership already left to the
  arena and never recycles);
- assign / try / raw-cast / assume-safe chains from an owning
  register, and null assigns;
- call results that transfer ownership: callee declared `^ptr`
  (Move), a defined callee that must-return-owning (every return
  yields an owning register or null; least fixpoint over the call
  graph, so recursion alone never proves ownership — this covers
  `ptr!` fallible results unpacked with `?`), or an untracked
  extern ptr result (host pointers carry no wasm header, so the
  runtime check decides);
- call_indirect results (the referee binds them active), unless
  a carried signature names a borrowed-return callee.

Borrowed (`&ptr` return / borrow / assume-borrow), interior
(ptr_add), load, arena and float registers emit no release code
at all. Emitted release still validates heap range, header
magic and block size (below), so double-release, const-pointer
and stale-alias release are no-ops.

Escape rule (found by census, see below): storing an owning
register as a value, passing it by value/move/raw, or
transferring it moves ownership to the escape target, so a later
release of the register — or an assign/try/raw-cast/borrow alias
of it — emits nothing. SA code routinely stores a call-returned
handle in a slot, releases the register, and loads it back
later; freeing on that release corrupts the slot's block
(js 962_vec_mem_free / 964_growvec_mem_free printed `200\0`
instead of `19900` before the escape rule, correct after).
Returning an owning register is the one escape that transfers
ownership to the caller and still proves must-return-owning.

## Subsection 2 — free-list split/coalesce

The free list is now address-ordered (was LIFO):

- alloc first-fit splits an oversized block when the remainder
  holds a header + minimum payload (remainder >= 32): the
  remainder stays free, linked in place of the carved block,
  allocated block size shrinks to the request; otherwise the
  whole block is taken as before.
- release inserts at the address-ordered position and coalesces
  with physically adjacent free neighbours on both sides.
- release validation hardened: the whole 16-byte header must lie
  below the heap top, payload size must be >= 16, 16-aligned and
  end at or below the heap top, and an already-free block is
  rejected — corrupted or stale headers leak instead of
  corrupting the list.

## Verification

- `examples/release_provenance.sa` (new, node `ok` rc=0): exact
  split offsets (256 carved 32+32+160), coalesce of
  middle/head/tail releases back to the whole 256, `^ptr` /
  `ptr!` try / call_indirect return release-and-reuse, borrowed
  `&ptr` / interior / loaded stale alias / arena / float release
  no-ops with the owner still valid, stack_alloc recycle,
  fallible r/v double release, 500 rounds of two live blocks
  whose releases coalesce and whose next allocs split the span.
- `test/test_wasm.ml` 19 -> 27 checks: heap-magic site counts pin
  the provenance analysis (^ptr recycle, &ptr no-op, indirect
  recycle, ptr! try recycle, stack recycle vs arena no-op,
  escaped call return no-op, split/coalesce determinism).
- All examples node rc=0: hello, fib, vtable, loop_mem,
  host_text, try_release, argv_fs, release_provenance, and the
  http_loopback server/client pair (both `ok`).
- Census re-run (`tools/wasm_census.py`, rosetta+js):
  **1927/1942 pass**, build_fail 8, oracle_fail 4 (301/302
  oracle timeout), mismatch 3 (js 973_math_surface random draw,
  support_hashmap_probe / support_hashset_probe interp panic),
  host_missing 0, wasm_trap 0 — identical non-pass set to
  unit 6/7, no regression. (First census run before the escape
  rule: 1926 with 962/964 mismatch; escape rule restored them.)
- bear-ocaml-asm advanced `47b6f6a` -> `510b21c` (asm dynamic
  loader U0-U5, zero wasm-file overlap), merged clean.
  `dune build -j 2` rc=0, test_wasm 27/27, test_sci
  **491 passed / 7 failed / 0 skipped** — all 7 are bear
  quic/tls environment failures (missing libngtcp2.so.9 and
  friends), none wasm.

## Pushed

- unit 8 commit remote `79d2927e` (tree `040a3972` = local),
- bear merge remote `5b053487` (tree `41130321` = local),
- this RESULT commit pushed separately after test_sci readings.

Untracked `bear_sysfile_test.txt` and `wasm_probe.txt` remain
uncommitted. sa six-end not resumed, 25027 not used.

## Missing / next

- sa_std_net_* large surface, http2/3, netx (loud throw, unit 7).
- native/va_*/rdtsc/v128/@sys_exit loud errors (unit 1).
- Heap top never shrinks back to the bump pointer on release of
  the top block (coalesced free block is reused by first-fit
  instead); host-reserved regions are never recycled.
- Next unit priority requested from Muse in the RESULT DM.
