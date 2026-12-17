# RESULT ruili-c release/free + unused-label (2026-12-17)

Segment: emit_c release/free semantics alignment + unused-label
cleanup (registered residuals from RESULT-ruili-c-20261217.md).
Self-taken under user order 2026-12-17 16:45 "不用等，主动点",
announced to muse relay 59850. No 25027, no expansion, SAB
untouched, AGENTS.md untouched, emit_asm untouched, no GitHub push.

## Baseline

- Branch `ruili-c` head `11cebd8b5a9393867aa2b12c2786b134d94e9409`
  (atomic ordering PASS), local `~/workspace/ocaml-sci`,
  OCaml 5.3.0 / dune 3.25.0, TMPDIR under workspace.
- Suite baseline 474 passed; 1 failed (tls mtls pre-existing flaky).

## Surface (referee / interpreter / emit_asm probes)

- Interpreter: `Release` is a no-op (lib/interp.ml `Release _ ->
  incr pc`); alloc blocks live in a table forever, so a value read
  through an interior alias after the root release still returns
  the stored bytes (probe p03b exit 0). emit_asm: alloc never
  frees, Release is a machine-level no-op. Nothing frees anywhere
  today; freeing in emit_c is only unobservable where the block
  provably cannot be reached after the release.
- Referee traps: use-after-release (UseAfterMove), double release
  ("already released/moved (double free)"), release while borrowed
  (BorrowConflict), view use after unlock, ptr_add from released
  root, re-release in a loop and release-in-branch-plus-join
  (PhiStateConflict), realloc without release
  (RegisterRedefinition), assign `q = a` consumes `a` (move, not
  alias; releasing either afterwards traps).
- Referee allows (the holes freeing must not fall into):
  dereferencing an interior alias after the root release
  (ptr_add alias, return-interior-after-release, alias as borrow
  call arg after release); storing the root pointer to memory,
  releasing, loading it back and dereferencing; storing a borrow
  view likewise; moving an interior pointer into an owned param
  whose release then looks like an owner release; alloc in a loop
  with release after the loop (earlier iterations leak);
  branch allocs joined into one release; malloc/call-result/
  owned-param release (origin unknown: heap root, interior,
  static or runtime handle are indistinguishable here).
- emit_c before: release/move/transfer all no-ops (every calloc
  leaks), every label emitted (entry labels warn -Wunused-label
  under -Wall -Wextra, the only warning class on examples), and
  stack_alloc emitted plain `alloca`, which does not link under
  -std=c99 (implicit declaration, undefined reference; no earlier
  probe compiled a stack_alloc).

## Probes (fail-before)

Checkpoint `f7783d79805bf5bc8c2ed5aee9f9bee8c50a6110`: 11 run_cases
counting live calloc blocks via `-Wl,--wrap,calloc/free` at -O0
(at -O1 the C compiler deletes dead allocs, hiding the leak; ASan
LeakSanitizer also misses it because pointers stay reachable in
stack slots) plus 1 generated-C text check.

- FAIL `release_free` live=2 (want 0), `release_free_loop`
  live=3, `release_free_cond` live=1, `release_free_borrow_view`
  live=1, `release_no_free_escape_store` live=2 (want 1: slot
  freed, escaped root not), `release_no_free_stack` cc link fail
  (alloca), `unused label omitted` condition false.
- Guards already passing: `release_no_free_interior_after`
  live=1, `release_no_free_borrow_call` live=1,
  `release_no_free_param` live=1, `release_no_free_call_result`
  live=1, `release_no_free_assign_move` live=1.
- Fail-before suite: 479 passed; 8 failed; 0 skipped (4m46s) —
  the 7 new FAILs above plus the pre-existing tls mtls name.

## Fix

Implementation `070bae7ba3870a32951da42f2dc087a3ac3b6881`
(lib/emit_c.ml only):

- A `Release r` emits `free((void *)(uintptr_t)r)` only when r is
  defined exactly once in the function, by a heap `alloc`, and
  neither r nor any alias of it (ptr_add / borrow / assign /
  raw_cast / assume_* / try_op closure) escapes — stored to memory
  (store/atomic_store value, cmpxchg expected/new, atomic_rmw
  value), call or call_indirect argument, return, transfer,
  non-compare op operand, ptr_add offset of a foreign base — or
  is dereferenced at or after the first release site (load/store/
  atomic base, memcpy/memmove/memset operand, panic_msg message).
  The referee guarantees cover the rest. Everything else
  (param, call result, assign-move, stack alloc, multi-definition
  root, escaped root) keeps leaking, never guessed.
- Labels no jump targets (entry labels) are omitted; targeted
  labels stay. Generated C is clean under -Wall -Wextra.
- stack_alloc emits `__builtin_alloca` so it links under -std=c99
  (GNU flavour, same class as __attribute__/__atomic__).

## Pass-after

- emit_c probes 34/34 (22 previous + 12 new); live counts as
  probed above (free paths live=0, guard paths live=1, stack
  live=0).
- Manual differential: examples hello/fib/vtable via build-c +
  cc -Wall -Wextra -Werror=unused-label, no warnings, rc=0;
  mem-pattern program live 2 -> 0; interior-after-release program
  live=1, rc=0 matching the interpreter; ASan (-O0 -g) clean on
  free/loop/cond/escape/borrow-call/interior/stack programs, no
  UAF or double-free (alloc-in-loop-release-after reports only
  the earlier iterations' leaks, see residuals).
- Full suite: 486 passed; 1 failed; 0 skipped (4m56s) — sole FAIL
  `tls server asm 1302 mtls openssl`, the registered pre-existing
  flaky name, no new failure names.

## Residuals

- Roots that escape (borrow/raw call argument, stored to memory),
  assign-move roots, multi-definition roots (branch allocs,
  release-then-realloc loops), owned params and call results
  (including malloc) still leak; freeing them needs provenance
  the referee does not currently export to emit_c.
- Alloc in a loop released after the loop frees only the last
  block; earlier iterations leak (referee loop_locals exemption).
- Alias dereference textually after a conditional release blocks
  freeing even on paths where that release did not execute
  (conservative; leak, never UAF).
- Weak-stub extern semantics, sa_fmt_f64_shortest approximation,
  core static definitions not overridden by runtime strong
  symbols, generated C GNU-flavoured; repo AGENTS.md still records
  C backend deferred, muse ruling pending. Test suite leaves
  untracked `bear_sysfile_test.txt` (deleted, not committed).

## Push

- Please muse proxy-push branch `ruili-c` head (RESULT commit on
  top of `070bae7ba3870a32951da42f2dc087a3ac3b6881`) and read back
  with ls-remote; the fine-token ref API cannot upload objects, so
  no self-push was attempted. Bundle refreshed at
  `~/workspace/ocaml-sci-ruili-c.bundle`.
