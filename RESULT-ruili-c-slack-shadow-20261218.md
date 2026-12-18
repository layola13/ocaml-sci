# RESULT ruili-c slack-store shadow overflow table (2026-12-18)

Instruction-level overshoot stores now land in a per-block
shadow overflow buffer and read back, aligning the
interpreter zero-grow semantics exactly and closing the
cut 4b panic-101 divergence (muse ruled shadow table do;
resweep5 slack_ok / growth_capped corpus mismatch arms are
the motivating shape).

Baseline: `ruili-c` head
`75fffbfcbc6dad13b9249a5c99922710640b4b53` (interior memo,
pushed, suite 719 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no
25027, SAB / repo AGENTS.md / emit_asm / interpreter
untouched. Not pushed; main session pushes.

Commits: checkpoint `6f86617` (probes) ->
implementation `e298de2` -> this RESULT. Full hashes in
the worker report.

## Implementation

Registry prelude gains a shadow table keyed by block base
(open addressing, tombstones, old tables leaked on grow,
same accounting as the registry tables). The shadow buffer
is indexed by absolute block offset and grows zero-filled
(doubling, 4 KiB floor); bytes below the registered size
are unused there, real memory stays authoritative
in-bounds. `sa_reg_lookup_ex` / `sa_reg_interior_ex` now
also answer the block base and registered size so every
access resolves to a block-relative offset;
`sa_cx_resolve` centralises null / negative / past-cap
panic 101 (the interpreter check_bounds shape) and the
unknown-pointer fallback.

Write paths: `sa_cx_store_bits` (store, f32 via new
`sa_bits32`), `sa_cx_atomic_store_bits` (hardware
`__atomic_store_n` when fully in-bounds, shadow when
straddling/slack), `sa_cx_rmw_slack` /
`sa_cx_cmpxchg_slack` (return handled only for
straddle/slack, caller emits the bare atomic form
otherwise; old value extends like the typed result,
min/max compare the extended old against the full 64-bit
operand and store the winner truncated, mirroring the
interpreter), `sa_cx_memcpy_dst` (memcpy/memmove dst,
snapshot when src overlaps the block real/shadow range,
mirroring the interpreter temp copy), `sa_cx_memset_dst`.
`sa_cx_mem_copy` now routes through staging +
`sa_cx_memcpy_dst` with the past-cap panic 101
(interpreter bytes_of_ptr + mem_copy_in), closing its
bare-memmove hole.

Read paths: `sa_cx_load_bits` merges in-bounds bytes,
shadow bytes, and zero past the grown end;
atomic_load overshoot already routed through it.
Funnel staging `sa_cx_stage` copies the slack part from
the shadow instead of zero-filling, so funnel reads
(esc_html probe arm) see slack-stored bytes. Funnel out
destinations keep the cut 2 sentinel and fixed-size out
slots keep skip-write: funnel writes do not land in the
shadow (registered divergence unchanged).

Free cleanup: `sa_reg_remove` drops the shadow entry, so
release-free, `sa_mem_free`, helper frees and stack
frame-pop all clear slack bytes and address reuse cannot
resurrect them (probe arms pin sa_mem_free reuse and
repeated stack frames). A size-change re-register (helper
growth) keeps the entry: reads below the new size use
real memory, slack above it stays live.

Fortified string.h wrappers warned (and can abort) when
inlining proved a length past the known allocation, which
is exactly the slack shape; the shadow helpers copy
through volatile raw libc function pointers
(`sa_raw_memcpy/memset/memmove`).

## Probe and readings

`core_alloc_registry_shadow`, 28 checks, expectations
verified against the interpreter first (scratch
`~/workspace/ocaml-sci-tmp/alloc-reg-shadow/probe.sa` ok
exit 0; build-c panic 101 exit 229 before): exact /
interior / straddle store readback, gap zeros, atomic
store/load, rmw add, cmpxchg hit/miss, rmw max/min,
memset overshoot, memcpy src-from-slack and dst
overshoot, `sa_mem_copy` dst overshoot, esc_html funnel
read of slack bytes (length 4107, `&lt;` at the slack
offset), sa_mem_free cleanup + reuse, stack frame-pop
cleanup across two calls, shadow growth preservation
(+100 then +100000). The 23 former store-side panic
probes (cut4b 8, cut4c 9, stack 2, resweep5 2, memo 2)
now expect ok. Past-cap store (+1073741824) still panics
101 exit 229 both ends. Emit-text checks pin
`sa_shadow_write` / `sa_cx_store_bits`. Extra manual arms
(slack_ok/growth_capped shapes, overlap memmove dst
interior src base, narrow signed rmw slack) ok on
interpreter, C and ASan.

- Fail-before full suite: 696 passed; 26 failed -- the
  new shadow probe, the 23 converted probes and the two
  emit-text checks, exactly the predicted set; past-cap
  arm already passed.
- Manual pass-after: build-c `cc -std=c99
  -pedantic-errors -Wall -Wextra` clean, ok exit 0;
  ASan/UBSan (detect_leaks=0) ok exit 0.
- Pass-after full suite: 722 passed; 0 failed; 0 skipped,
  no new failing names (719 baseline + shadow probe +
  past-cap arm + emit-text check).

## Residuals

- Unknown pointers still fall back bare, including a
  past-end pointer formed by arithmetic then dereferenced
  at offset 0 (provenance hole, unchanged).
- Funnel out destinations keep the cut 2 sentinel and
  fixed-size out slots keep skip-write; only
  instruction-level stores shadow-write.
- Slack atomic writes/rmw/cmpxchg are not
  hardware-atomic; racing threads on slack bytes can tear
  (single-threaded exact).
- A straddling store into a @const array still writes its
  in-bounds part to the const array; the interpreter
  referee forbids const stores (ConstMutation), so that
  shape is unreachable on the checked surface. Pure slack
  const stores shadow-write harmlessly.
- Shadow buffer is indexed by absolute block offset, so a
  huge registered block with a slack store allocates past
  its size again (OOM panics 101); mem-family blocks stay
  unregistered by design, and realloc of a registered
  block drops its shadow (bytes past the old size do not
  migrate).
- Narrow-declaration truncation, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred, emit_asm
  divergences, json empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
