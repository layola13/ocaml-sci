# RESULT wasm unit 3 (xiaohuoche)

Date: 2026-12-17. Branch `xiaohuoche-wasm` (unit 2 + bear
b2d9582 merge pushed as 133d66c4, DM Muse 59911).

## Unit 3: fallible try lowering + release free-list

- Fallible sigs return wasm multi-value (i64 status, payload;
  void payload = i64 0). Fallible call dst carries a companion
  status local (propagated through assign/borrow/raw_cast/
  assume); load r+0 = status, load r+8 = payload (asm parity).
  try: status<>0 propagates (status,payload) from a fallible
  caller, bare status from a plain caller. early_return:
  (1,0) fallible / 1 plain-int. call_indirect fallible via
  carried_sig. Try on a non-fallible register is a loud
  Emit_error.
- Alloc: 16B header blocks [size][magic/next], first-fit
  free-list (global 1), bump fallback + memory.grow, align16,
  min 16. Release: conservative provenance (bear F4 parity) —
  only alloc/assign-chain owning registers recycle, with heap
  range + header magic validation; borrowed/interior pointers,
  float registers, double-release are no-ops. Call-returned
  pointers leak for now (never mis-freed).
- Bug found+fixed en route: float->i64 trunc opcodes were
  i32 forms (0xaa/0xa8) since unit 1; now i64 forms
  (0xb0/0xae) in convert + fptosi. Also loop_mem regression
  caught interior-pointer release freeing the whole block —
  that is what the provenance rule fixes.

## Verification

- dune build -j 2 rc=0; test_wasm 14/14 (2 new).
- Node via wasm_run: hello/fib/vtable/loop_mem/host_text/
  try_release (new example: try success, status/payload loads,
  alloc->release->alloc same-address reuse with contents kept)
  all rc=0.
- Error propagation: no SA source form produces nonzero status
  today (early_return line rejected by flattener, pre-existing;
  std fallible externs need fs host surface), so verified with
  a /tmp probe: @extern probe_err() -> i64! with a custom node
  host returning [7n,0n]; mid (fallible) propagates status 7,
  plain caller returns 7, main rc=0.

## Missing / next

rosetta/js corpus survey via node, argv + fs host surface
(then std fallible externs run end-to-end), call-returned
pointer provenance, free-list splitting/coalescing.
