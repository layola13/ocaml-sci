# RESULT ruili-c unknown-pointer provenance evaluation (2026-12-18)

Evaluation only, no code change, no semantic change. Baseline
`ruili-c` head `a383fa03249ec11b17877e06eec5a0e5e77d7017`
(pushed, suite 746/1 tls flaky), local `~/workspace/ocaml-sci`,
OCaml 5.3.0 / dune 3.25.0, TMPDIR under workspace, no 25027,
no SAB / repo AGENTS.md / emit_asm / interpreter changes.
Registered hole read first: cut4c RESULT (past-end arithmetic,
host/libc/stack_alloc bases fall back bare; "closing that
needs provenance, not intervals"), slack-shadow RESULT
(past-end pointer dereferenced at offset 0), stack-registry
RESULT (escaped stack pointers join the set after return).

## Why the hole exists

The interpreter pointer is a fat value `VPtr (block_id,
offset)`; `check_bounds` zero-grows the live block to
`max_block_bytes` (1 GiB) and panics 101 only for negative
offset or growth past the cap. Pointer identity survives
`ptr_add`, `add` on a pointer, function parameters, memory
round-trips (overlay), and even integer round-trips:
`to_int64` encodes `id << 40 | offset`, and `decode_ptr`
accepts an integer whose high bits name a live block.
Generated C pointers are raw addresses; the allocation
registry resolves exact-base and interior addresses only.
An address past the block end, before the base, freed, or
minted outside the registry is indistinguishable from a
host pointer, so every checked path (load/store/atomic/
memcpy/memset, funnel stage/out) falls back bare.

## Measured shapes (23 probes, scratch
`~/workspace/ocaml-sci-tmp/unknown-ptr-eval/`)

Interpreter (`main.exe run`) vs build-c plain `-O2` vs
ASan/UBSan (`detect_leaks=0`). "ok" = probe expectation met.

Past-tail arithmetic on a registered 8-byte block,
`q = ptr_add p, 4096`, dereferenced at offset 0:

- `past_load`: interp ok (reads 0); C plain ok by heap
  slack luck; ASan heap-buffer-overflow.
- `past_store` (store 77 via q, read back via `p+4096`
  and via q): interp ok; C plain err (bare store lands in
  heap slack, checked load reads shadow 0); ASan overflow.
- `past_funnel_in` (esc_html reads q, len 8): interp ok;
  C plain ok by luck; ASan overflow in staging fallback.
- `past_funnel_out` (esc_html writes q, read `p+4096`):
  interp ok; C plain err; ASan overflow.
- `param_past` (q passed to a defined function, loaded
  there), `mem_roundtrip` (q stored to a heap slot, loaded
  as ptr, dereferenced), `int_roundtrip` (p stored, loaded
  as u64, +4096 integer add, stored, loaded as ptr):
  interp ok all three; C plain ok by luck; ASan overflow
  all three.
- `add_ptr` (`q = add p, 4096`): same as past_load.
- `alloc0_past`, `const_reg_past` (past-tail of a @const
  via a register): interp ok; C ASan overflow / plain err
  (reads nonzero .rodata slack) respectively.
- `roundtrip` (q = p+4096, r = q-4096, load r): ok on all
  three ends; provenance is not needed when arithmetic
  returns inside the block.
- `end_ptr` (q = p+8): ok all ends (cut4c interior).

Other unknown bases:

- `before_base` (q = p-4096, load): interp panic 101
  exit 229; C segfault 139; ASan SEGV. Safe-side shape:
  alignment means panic, not zero-fill.
- `malloc_in` / `malloc_past`: interp malloc is a block,
  both ok; C libc malloc is unregistered, in-bounds ok,
  past-tail plain ok by luck, ASan overflow. The base
  itself is unknown in C, not only its past-tail form.
- `getenv_in` / `getenv_past`: interp has no getenv
  (unknown extern, exit 1); C host pointer reads fine
  in-bounds, past-tail segfaults. Host pointers exist
  only on the C side (libc returns, runtime strong
  symbols); the interpreter has no host-pointer semantics
  to mirror, so any provenance scheme must keep bare
  fallback for them or break the strong-symbol route.
- `escaped_stack` (return stack_alloc pointer): rejected
  by the referee, StackEscape, both ends; checked surface
  unreachable in direct form.
- `escape_heap` (stack pointer stored into a heap slot by
  a callee, loaded and dereferenced after return): interp
  ok (block stays live); C plain err (dangling alloca
  clobbered); ASan ok by luck. One alias hop defeats the
  referee shape, same pattern as const straddle.
- `freed_load` (load after sa_mem_free): interp panic 105
  exit 233; C plain err; ASan heap-use-after-free.
- `wild_int` (forged integer 2^48 loaded as ptr,
  dereferenced): interp runtime error exit 1 ("load base
  is not a pointer"); C segfault 139.

Summary: every past-tail form is defined interpreter
behaviour (zero-grow), not UB the referee rejects; the C
side is bare memory access whose plain-build result is
heap-layout luck and whose ASan result is a hard overflow.
Before-base, freed and wild forms are interpreter traps
that C turns into segfault / use-after-free.

## Options priced

A. Status quo, keep registered. Zero cost. Exposure is
   hand-written .sa that dereferences past-tail arithmetic
   pointers, heap-escaped stack pointers, or freed/wild
   pointers; referee-verified programs do not rely on
   slack addressing, and corpus resweep13 shows match 93 /
   mismatch 0 with no such shape. Plain builds often read
   heap slack zeros and appear to work, which hides it.

B. Derived-pointer registration. `ptr_add` (and pointer
   `add`/`sub`) codegen currently emits a bare add
   (emit_c.ml Ptr_add arm); route it through a helper that,
   when the base resolves to a registered block, inserts
   the derived address with (base, size, generation) into a
   hash the lookup consults after exact/interior. Closes
   past_load/store/funnel/param/mem_roundtrip/add_ptr/
   alloc0/const past-tail and before_base (negative
   remaining -> panic 101, matching the interpreter).
   Does not close int_roundtrip (integer add), wild,
   freed deref of the base itself, escape_heap (no
   arithmetic), malloc/getenv/host bases.
   Costs measured (scratch bench.c, cc -O2): derived hash
   insert ~70-78 ns vs bare add ~0; every ptr_add pays a
   helper call plus lookup of the base. Entries are never
   naturally removed: a loop forming q = p+i inserts one
   entry per iteration (200k iterations = 200k entries,
   4 MiB table at cap 524288 in the bench), unbounded
   growth in long-running programs. Invalidation needs a
   generation counter validated against the base
   registration, or free must sweep derived entries of the
   block; address reuse otherwise resurrects stale
   provenance for an unrelated allocation. Estimated
   150-250 lines generated C plus codegen and reserved
   names; the growth/invalidation protocol is the hard
   part, not the insert.

C. Static provenance analysis in emit_c. Track each
   register's origin (allocation site / const / unknown)
   through the CFG, reusing the tracked-type may-analysis
   and alias machinery already in emit_c; a deref whose
   base register has a known origin emits the checked path
   against the origin block expression plus total offset.
   Closes same-function past_load/store/funnel/add_ptr/
   alloc0/const forms with zero runtime cost when it
   applies. Loses provenance at memory round-trips,
   integer arithmetic, calls (param_past needs
   interprocedural summaries or specialisation), merges of
   different origins, and every extern/host return.
   Corpus ptr_add frequency is tiny (1 in examples/*.sa;
   150 mentions in test_sci, mostly registry probes), so
   the covered surface is exactly the hand-written slack
   shape. Estimated 200-400 lines OCaml, no generated-C
   cost, partial closure only.

D. Arena reservation. Allocate SA blocks from 1 GiB-stride
   mmap reservations (MAP_NORESERVE, writable): past-tail
   load/store/funnel then hit real zero pages, readback is
   real memory, no shadow needed for arena blocks, and the
   address range itself is the provenance. Measured
   (bench.c/bench2.c): mmap+munmap 1 GiB ~4.0-5.4 us/pair
   vs calloc/free 8 B ~19-22 ns/pair, roughly 200x alloc
   cost; slot reuse via madvise DONTNEED over the whole
   reservation ~9.5 us (VMA walk), reuse needs touched-
   range tracking to be cheaper. 20000 live 1 GiB
   reservations succeed here (vm.max_map_count 1048576 on
   this machine, typically 65530), so live-block count is
   capped by mappings, not VA. Helper-buffer and internal
   malloc sites (hundreds in generated C) stay on the
   registry/shadow unless also arena-routed; stack, const,
   malloc/libc and host pointers unchanged. Windows needs
   VirtualAlloc reserve/commit spelling; ASan no longer
   poisons slack (intended semantics, but loses the
   diagnostic). Largest behavioural change, closes the
   alloc-block shapes completely including int_roundtrip
   and mem_roundtrip.

E. Fat pointers. Mirror the interpreter encoding
   (id << 40 | offset) in every slot and materialise real
   addresses only at extern boundaries. Exact closure of
   every shape including wild/freed traps, but it breaks
   the C ABI surface the whole core/extern layer is built
   on (1119 core arms take raw pointers, strong-symbol
   runtime, printf %p, pointer comparison/hashing in user
   code, stored pointer bytes). Not priced further;
   disproportionate.

F. Cheap partial: register libc malloc/realloc/free.
   Wrap the three libc-direct names so malloc blocks enter
   the registry (calloc semantics already match the
   interpreter zero-fill; realloc must migrate shadow and
   re-register; free of an unknown pointer stays bare
   free). Closes malloc_past and gives malloc blocks the
   full cut1-4 treatment. ~30-60 lines generated C plus
   removing three names from libc_externs. Risk: host code
   freeing an SA malloc pointer or SA freeing a host
   pointer still works (unknown remove is a no-op), but a
   strong-symbol runtime that interposes malloc would be
   bypassed. Independent of B/C/D.

## Recommendation

Ask muse to rule. Suggested: A (keep registered) plus F
(register malloc family, small and independent) now; B
only if past-tail arithmetic deref is ruled supported
surface, accepting the derived-table growth protocol as
its price; D only as part of a deliberate allocator
redesign, not as a provenance patch. C is the zero-runtime
-cost middle option if partial same-function closure is
worth 200-400 lines of analysis. E not recommended.
Escape_heap and freed/wild traps stay registered under
every option except D/E; if those shapes matter, they are
referee/interpreter-semantics questions, not registry
questions.

## Suite and artefacts

Full suite unchanged (evaluation only, no code change):
747 passed; 0 failed; 0 skipped, no failing names
(baseline total 747 = 746 passed + 1 tls flaky failed;
tls green this round).
Probes and benches: `~/workspace/ocaml-sci-tmp/unknown-ptr-eval/`
(mk.py, run.sh, bench.c, bench2.c, 23 .sa probes).

## Residuals

- Unknown-pointer hole unchanged pending muse ruling
  (options A-F above).
- recv/read cap sentinel unchanged (63269); const recv
  target pricing registered.
- AGENTS.md deferred, emit_asm divergences unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
