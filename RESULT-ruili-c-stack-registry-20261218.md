# RESULT ruili-c stack_alloc registry (2026-12-18)

Baseline: `ruili-c` head
`151adc6a29e53b3d82f92b8c007a85d0be44446b` (pushed, suite
707 passed; 1 failed sole tls mtls flaky). Local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, TMPDIR
under workspace. No 25027, no SAB, no repo AGENTS.md, no
emit_asm/interpreter changes.

Commits (local, worktree clean after residue removal):

- checkpoint `901d5f8e8c5d4c81ee09b29761dbd4cc18b002a2`
  (probe into test_sci, +166 lines)
- implementation `c80b4d2da73c37289cfff66bf510131577585854`
  (lib/emit_c.ml +72/-9)
- this RESULT (new head, see report)

## Evaluation

The eval RESULT priced stack_alloc as "unregister on every
return path is the messy part; option: do not register".
Return paths in emit_c are in fact enumerable at four
codegen sites: `ret_stmt` (Return instruction + function
tail), Try_op/Try_bare fallible early return, Early_return.
Panic exits the process and needs no unregister. There is
no tail-call emission. So registration is safe with a
frame stack:

- Prelude: `sa_reg_frame_tab/n/cap` (malloc growth, old
  table leaked, alloc/free count exactness as the registry
  tables), `sa_reg_frame_mark/pop`, `sa_reg_stack(p,size)`
  (memset zero, `sa_reg_add`, push), `sa_reg_stack_check`.
- Codegen: a function containing a stack Alloc emits
  `uint64_t sa_frame_mark = sa_reg_frame_mark();` in the
  prologue and `sa_reg_frame_pop(sa_frame_mark);` before
  every return at the four sites. Return value expressions
  read no memory, so pop-before-return is safe.
- Alloc stack emission:
  `sa_reg_stack_check(size); dst = sa_reg_stack(SA_ALLOCA(size?size:1), size);`
  SA_ALLOCA still executes in the caller frame; only the
  pointer crosses into the helper.
- Reserved-name table gains the seven new names plus
  `sa_frame_mark`.

Semantics aligned with the interpreter in the same cut:

- Zero-init: interpreter stack blocks are `Bytes.make n 0`
  like heap blocks; alloca contents were previously
  uninitialised in C (unregistered divergence). `sa_reg_stack`
  memsets, closing it.
- Size guard: interpreter panics 107 outside [0, 1 GiB]
  for both alloc kinds; C previously alloca'd a huge size
  and crashed. `sa_reg_stack_check` panics 107, exit 235
  both ends measured.
- Overshoot: read funnel staging, out-guard sentinel,
  load zero-return, store panic 101 and interior lookup
  now cover stack bases with zero call-site changes
  (sentinel/panic arms are the registered safe-side
  divergence family; interpreter zero-grows).

Escape: a returned stack pointer unregisters at the pop
and falls back bare afterwards — dangling alloca exactly
as before this segment, no worse. The interpreter keeps
the block live; that divergence is pre-existing and
unchanged. Recursion nests by mark; loop alloca pushes
per iteration and pops all at return (alloca accumulates
in C, addresses do not reuse within a frame under normal
codegen; a same-address re-register would replace the
size and the first block would fall back — registered).

## Probe and readings

`core_alloc_registry_stack` 10 checks (zero-init load,
in-bounds store/load, overshoot load reads 0, esc_html
100->0 / 3->3 into stack 8, sha256 rc 1 into stack 8,
interior q=p+4 overshoot load 0, recursion depth 10 sum
55 with per-frame stack block + overshoot load, post-
recursion esc_html 100->0 proving the caller frame entry
survived the callee pops, 100-iteration loop stack_alloc
16 with overshoot load and sum 4950) + 3 panic arms
(store p+4096 exit 229, memset 4096 exit 229, negative
size exit 235) + emit-text check. Legal-arm expectations
verified against the interpreter first (sentinel arms
adjusted: interpreter zero-grows, esc 100 / sha rc 0,
probe err exit 1 there, divergence registered).

- Manual fail-before: build-c + ASan
  dynamic-stack-buffer-overflow WRITE 100 in sa_esc_html
  memcpy into stack_alloc 8; generated C had no
  sa_reg_stack (grep 0).
- Fail-before suite: **707 passed; 6 failed** — exactly
  the 5 new cases plus `tls server asm 1302 mtls openssl`
  pre-existing flaky, no other failure names.
- Manual pass-after: build-c
  `cc -std=c99 -pedantic-errors -Wall -Wextra` clean ok
  exit 0; ASan/UBSan (detect_leaks=0) ok exit 0; store
  panic arm exit 229 (interpreter ok exit 0, safe-side
  divergence), negative size exit 235 both ends.
- Pass-after suite: **713 passed; 0 failed; 0 skipped**,
  no new failure names (707 baseline + 5 new cases + tls
  flaky green this round).

## Residuals (registered, not fixed here)

- Unknown-pointer hole unchanged: past-end arithmetic
  pointers and host/libc bases fall back bare; closing
  that needs provenance, not intervals. Escaped stack
  pointers join that set after return (above).
- Slot skip-write divergence, slack-store divergence
  (cut 4b), same-page interior scan cost: unchanged.
- Helper-internal allocations never exposed stay
  unregistered by design.
- SA_MAX_BLOCK_BYTES override, narrow-declaration
  truncation, partial override, abort-vs-sentinel, repo
  AGENTS.md C-backend-deferred note, emit_asm
  divergences, json get_* empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).

Not pushed by this worker; main session pushes
incrementally from `151adc6` and reads back the remote ref.
