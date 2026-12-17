# RESULT ruili-c atomic ordering alignment (2026-12-17)

Segment: emit_c atomic ordering mapping + min/max RMW (registered
residual from RESULT-ruili-c-20261217.md / zext RESULT). Self-taken
under user order 2026-12-17 16:45 "不用等，主动点", announced to
muse relay 59802. No 25027, no expansion, AGENTS.md untouched,
emit_asm untouched.

## Baseline

- Branch `ruili-c` head `cdc6e186be5320234065832db8a3e375eba51738`
  (zext source-width PASS), local `~/workspace/ocaml-sci`,
  OCaml 5.3.0 / dune 3.25.0.
- Suite baseline 469 passed; 1 failed (tls mtls pre-existing flaky).

## Surface (referee: interpreter + flattener)

- Ordering words: relaxed / acquire / release / acq_rel / seq_cst
  (lib/sa_types.ml). Defaults: load/store/rmw seq_cst; cmpxchg
  none -> (seq_cst, acquire), one X -> (X, acquire), two as written,
  invalid pairs trap Invalid_atomic_ordering in the flattener;
  bare fence = seq_cst.
- Interpreter ignores ordering (single thread) and supports every
  RMW op including min/max/umin/umax: current value loaded at ty
  and extended (sign for signed ty, zero for unsigned), operand
  compared at full 64 bits (not truncated to ty first), winner
  stored truncated to ty, dst is the old extended value.
- emit_c before: every ordering collapsed to __ATOMIC_SEQ_CST,
  atomic_load/store were plain non-atomic accesses, min/max/umin/
  umax loud Emit_error. emit_asm lowers atomics to plain x86
  instructions + mfence (ordering ignored, TSO); not touched here.

## Probes (fail-before)

Manual differential first (interpreter rc=0 on all three):
minmax build-c failed with the min/max Emit_error; ordering
generated C contained only __ATOMIC_SEQ_CST (7x) and plain
load/store. Five new test_emit_c checks, checkpoint `35a3dd1`:

- `atomic_minmax`: min/max/umin/umax at i64/u64 incl. negatives,
  plus narrow pins: i32 cell 10 min 4294967301 stays 10 (operand
  not truncated), u32 cell 10 umin 4294967301 stays 10, i32 cell
  -1 max 5 becomes 5 with old -1 (sign extension). FAIL emit_error.
- `atomic_ordering`: release store, acquire/relaxed/seq_cst load,
  acq_rel rmw_add, relaxed xchg, cmpxchg acq_rel/acquire, fence
  acquire / bare / relaxed. Functional ok before (seq_cst collapse
  is functionally invisible single-threaded).
- `atomic_ordering_strengthen`: acquire/acq_rel store and
  release/acq_rel load (SA surface allows, C has no such model).
  Functional ok before.
- `emit_c atomic ordering words` (generated-C text): __atomic_load_n
  / __atomic_store_n present, all five __ATOMIC_* constants,
  fence acquire/relaxed, cmpxchg "__ATOMIC_ACQ_REL,
  __ATOMIC_ACQUIRE". FAIL condition false.
- `emit_c atomic ordering strengthen` (text): load/store via
  __atomic_*_n with SEQ_CST only, no RELEASE/ACQUIRE/ACQ_REL.
  FAIL condition false.

Fail-before suite: 472 passed; 3 failed; 0 skipped — the three
FAILs are exactly the new minmax/words/strengthen checks (tls mtls
passed this run).

## Fix

Implementation `215ac89` (lib/emit_c.ml +146/-24):

- `atomic_order` maps each SA word to its __ATOMIC_* constant.
  Load/store go through __atomic_load_n/__atomic_store_n (int, ptr
  and float tys; void/v128 stay loud). C-invalid combinations
  strengthen to seq_cst: release/acq_rel load, acquire/acq_rel
  store (strengthening is sound, more synchronization).
- RMW fetch/exchange builtins take the written ordering. cmpxchg
  success/failure as written with flattener defaults. Fence maps
  via __atomic_thread_fence, bare fence seq_cst.
- min/max/umin/umax: CAS loop with interpreter semantics verbatim
  (ty-extended current vs full-64-bit operand, signed compare for
  min/max, unsigned for umin/umax, winner truncated to ty, dst =
  old extended value). Failure ordering derived from success
  (relaxed/release -> relaxed, acquire/acq_rel -> acquire,
  seq_cst -> seq_cst), never stronger, never release/acq_rel.

## Pass-after

- Manual differential: minmax/ordering/strengthen via build-c +
  cc -Wall -Wextra, rc=0, only pre-existing unused-label warnings.
  Ordering C constants: ACQUIRE 4, ACQ_REL 2, RELAXED 3, RELEASE 1,
  SEQ_CST 3. Strengthen C: SEQ_CST 4, nothing else.
- Examples hello/fib/vtable via build-c + cc, rc=0.
- emit_c probes 22/22 (17 previous + 5 new).
- Full suite: 474 passed; 1 failed; 0 skipped (4m48s) — sole
  FAIL `tls server asm 1302 mtls openssl`, the registered
  pre-existing flaky (passed in the fail-before run); 469 baseline
  + 5 new checks, no new failure names.

## Residuals

- Ordering is only text-pinned; no multi-threaded differential
  exists in tree to observe synchronization strength. Mapping is
  the C11 name-for-name correspondence, strengthening only where C
  has no model.
- CAS loop always CASes even when the winner equals the current
  value (keeps release/acq_rel synchronization); contention
  behaviour unprobed.
- emit_asm still ignores ordering (plain x86 + mfence) and its
  zext widen divergence stays registered for muse ruling; neither
  touched in this segment.
- Unchanged: weak stub sentinel is a linking surface, not sa_std
  semantics; sa_fmt_f64_shortest approximation; core static
  definitions not overridden by runtime strong symbols; release
  does not free; generated C is GNU-flavoured; unused-label
  warnings; repo AGENTS.md still records C backend deferred,
  muse ruling pending.

## Push

No git object push route in this shell (fine-token connector ref
API cannot upload objects). Bundle updated at
`~/workspace/ocaml-sci-ruili-c.bundle`; please muse proxy-push
branch `ruili-c` (head = RESULT commit) and ls-remote read back.
