# RESULT ruili-c unknown-pointer A+F: libc malloc registry (2026-12-18)

PASS. Muse 64169 ruled A+F first, B deferred: A (status
quo, hole stays registered) plus F (register the libc
malloc family). Baseline `ruili-c` head
`59a48b12d2c4ac0ccc4a0c22ae359fdbf5fea866` (pushed, suite
746/1), local `~/workspace/ocaml-sci`, OCaml 5.3.0 /
dune 3.25.0, TMPDIR under workspace, no 25027, no SAB /
repo AGENTS.md / emit_asm / interpreter changes. The
provenance evaluation RESULT was read in full first.

## Commits

- checkpoint `9b94a369ff5097fb3f7dded61fbfa89e6831ed1e`
  (probe into test_sci, +327 lines)
- implementation `14e7819e704a58ffd7aa59049ae3237fec5a5714`
  (lib/emit_c.ml +197/-7, test emit-text check +16)
- this RESULT (new head, see report)

## Implementation

Call-site redirect, not a definition under the libc
names: a weak `malloc` definition would hijack the host
program and recurse through the generated C's own malloc
calls, so `malloc`/`realloc`/`free` stay in
`libc_externs` (no stub, no weak/core definition, vtable
slots and host code still resolve against libc) and SA
call sites whose declared arity covers the interpreter
arguments route to `sa_cx_libc_malloc` /
`sa_cx_libc_realloc` / `sa_cx_libc_free` in the
`sa_cx_mem_*` helper block, now also emitted when only
the malloc family is declared. Extra declared/variadic
arguments drop (the interpreter reads only its own); a
short declaration keeps the bare libc call. Integer
arguments pass the full u64 slot, so a narrow `i32`
declaration with -1 panics like the interpreter instead
of truncating (manual probe, both exit 235).

Helpers mirror lib/interp.ml: zero-fill (calloc),
63-bit size truncation, negative size panics 107
(malloc) / 1704 (realloc), malloc(0) a distinct
registered zero block whose slack stores shadow,
realloc shrink/zero keeps pointer identity and drops
slack above the new size, realloc grow copies
min(old,new), zero-fills the tail and migrates shadow
bytes into the new real prefix, interior/dead realloc
returns a fresh zero block with the old block untouched,
interior/end free removes the whole block, double free
and free(NULL) are no-ops. Malloc blocks register in
both the tracked mem table and the allocation registry,
so load/store/atomic/memcpy/memset, funnel stage/out
and the shadow all apply exactly as for `alloc` blocks;
`malloc_past` from the evaluation (past-tail load via
the base offset) is closed. Alloc/helper blocks freed
or realloc'd through the family resolve through the
registry the same way. Unknown host pointers (runtime
strong symbol, vtable-obtained libc malloc) free and
realloc bare, then register on realloc, as before.
Reserved names +4. No new link dependency.

## Probes and readings

`core_libc_malloc_registry` 35 checks (zero-fill, slack
store/readback, realloc grow shadow migration + zero
tail, shrink/zero identity, shrink slack drop, realloc
NULL, malloc(0) slack, interior free, double free,
free NULL, interior/dead realloc fresh, alloc-block
free/realloc with shadow migration, esc_html funnel
into a 4-byte malloc) plus `core_libc_malloc_neg_panic`
exit 235 and `core_libc_realloc_neg_panic` exit 168,
plus an emit-text check pinning the redirect and the
absence of a weak/core `malloc` definition.
Expectations verified against the interpreter first
(ok exit 0; one expectation corrected from interpreter
measurement: esc_html byte 8 is 59, not 62).

- Manual fail-before: interpreter ok exit 0, build-c
  plain panic 101 exit 229 (unregistered slack store),
  ASan heap-buffer-overflow; negative arms interpreter
  235/168, C ok exit 0.
- Fail-before suite: 747 passed; 3 failed; 0 skipped,
  exactly the three new probes, no flaky.
- Manual pass-after: build-c
  `cc -std=c99 -pedantic-errors -Wall -Wextra` clean, ok;
  ASan/UBSan (detect_leaks=0) ok; negative arms 235/168;
  narrow-declaration malloc(-1) 235 both ends.
- Pass-after suite: 751 passed; 0 failed; 0 skipped, no
  failing names (total 751 = baseline 747 + 3 probes +
  1 emit-text check; tls mtls flaky green this round).

Scratch: `~/workspace/ocaml-sci-tmp/libc-malloc-reg/`
(probe.sa, neg arms, const_stack.sa, narrow.sa, logs).

## Residuals

- A stands: past-tail arithmetic dereferenced at offset
  0 (`ptr_add p, 4096` then load q+0), integer
  round-trips, heap-escaped stack pointers, freed/wild
  derefs stay bare fallback, registered, B deferred by
  muse 64169. Registering the base does not close the
  derived-pointer form.
- Const/stack blocks are never freed or moved by the
  family: free is a no-op and realloc copies out leaving
  the original registered. Measured divergence:
  interpreter free of a @const removes the block and the
  next load panics 105 exit 233; C reads the const back
  ok (manual const_stack probe, plain + ASan ok).
  Safe side, registered.
- A malloc pointer obtained via vtable slot or host code
  bypasses registration until a family realloc registers
  it; a strong-symbol runtime interposing malloc is
  bypassed at SA call sites (evaluation F risk, now
  live). Helper-buffer blocks freed through the family
  leave the helper table dangling, same as sa_mem_free.
- recv/read cap sentinel unchanged (63269); AGENTS.md
  deferred, emit_asm divergences unchanged; remaining
  stub is only the ruled strong-symbol / not-mirrored
  set (tls/ssh/quic/db + C/ts/keyring).
