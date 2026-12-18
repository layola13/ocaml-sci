# RESULT ruili-c allocation registry cut 4b (2026-12-18)

Instruction-level store-side panic 101 on registered
overshoot, exact-base only (cut 4b of
RESULT-ruili-c-alloc-registry-cut4-eval-20261218.md;
muse approved all four cuts by relay 62506, cuts 1-3
and 4a landed).

Baseline: `ruili-c` head
`746dca09f1625ee68b324dd545b4b0b0da6df22f` (cut 4a,
pushed, suite 684 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no
25027, SAB / repo AGENTS.md / emit_asm / interpreter
untouched. Not pushed; main session pushes.

Commits: checkpoint `f8d70b3` (probes) ->
implementation `c5c6ccb` -> this RESULT. Full hashes
in the worker report.

## Implementation

Registry prelude gains `sa_cx_store_check(base, off,
need)` next to the cut 4a load helpers: exact-base
registered block with `off + need` past the registered
size panics 101 before any byte moves; negative or
past-cap (off/need over SA_CX_DATA_MAX) offsets panic
101 like check_bounds; null base panics 101 like cut
4a load; zero-length dst arms are a no-op.
Interior/unknown bases fall back bare (registered
hole, cut 4c).

Exact alignment is impossible in place (interpreter
zero-grows and the grown bytes read back; realloc may
relocate, aliases hold the old address, @const arrays
are read-only), so this is the safe side: the
interpreter's own past-cap shape, registered
divergence same family as cut 2 sentinel. Slack-store
programs that run under the interpreter die under C
instead of corrupting heap; shadow overflow table
(option b) only on explicit muse ruling that slack
stores are a supported surface.

Codegen sites (all exact-base, width =
prim_type_bytes): `store_stmt`, `atomic_store_stmt`,
cmpxchg, atomic_rmw (fetch builtins and min/max CAS
loop), Memcpy/Memmove destination (source staging
unchanged from cut 4a), Memset destination (also gains
the past-cap / negative-as-i64 n panic 101 Memcpy
already had). Every emitted store now pays one
registry lookup, priced in the cut 4 evaluation
(2.4x exact-base hit / 3.5x interior miss on
load+store pairs; interior stores pay the miss and
stay unprotected until 4c).

## Probe and readings

`core_alloc_registry_cut4b`, 10 checks, expectations
verified against the interpreter first (scratch
`~/workspace/ocaml-sci-tmp/alloc-reg-cut4b/probe.sa`):
in-bounds store/atomic_store/rmw_add/cmpxchg/memset/
memcpy/memmove legit arms unchanged. Eight overshoot
panic cases (exit 229): store +4096, store straddle
+4 i64 on alloc 8, atomic_store, rmw_add, cmpxchg,
memset 4096, memcpy dst 4096, memmove dst 4096.
Interpreter runs every overshoot arm ok exit 0
(zero-grow, verified main.exe run before encoding);
C panic 101 is the registered safe-side divergence,
not claimed as clean differential. Plus an emit-text
check pinning sa_cx_store_check call sites.

- Manual fail-before: interpreter ok exit 0 all arms;
  build-c + ASan heap-buffer-overflow WRITE 8 (store
  +4096), WRITE 4096 (memset/memcpy dst), abort.
  Pre-fix generated C has no sa_cx_store_check (grep 0).
- Fail-before full suite: 684 passed; 10 failed --
  the 8 panic probes (code=0 store-side arms, code=134
  memset/memcpy/memmove heap corruption), the
  emit-text check, and pre-existing flaky
  `tls server asm 1302 mtls openssl`. Legit probe ok.
- Manual pass-after: build-c `cc -std=c99
  -pedantic-errors -Wall -Wextra` clean all nine
  programs; legit ok exit 0, eight overshoot arms
  panic 101 exit 229. ASan/UBSan (detect_leaks=0)
  legit ok exit 0, store/memset panic exit 229.
- Pass-after full suite: 694 passed; 0 failed;
  0 skipped, no new failing names (684 baseline + 10
  new cases).

## Residuals

- Interior/unknown-pointer stores fall back bare:
  cut 4c interval lookup would close funnel and
  instruction holes together (page radix priced
  cheapest in the cut 4 evaluation).
- Slack-store divergence above: shadow table only on
  explicit muse ruling.
- Straddling atomic load reads in-bounds part
  non-atomically (cut 4a, unchanged); a racing store
  into the slack now panics on the store side when
  exact-base registered.
- Null-base store exit-code divergence mirrors cut 4a
  load (C panic 101 exit 229; interpreter traps null
  101 for store, runtime error exit 1 for non-pointer
  base).
- Fixed-size out slots, non-buffer exposed pointers,
  stack_alloc: unchanged from cut 3.
- SA_MAX_BLOCK_BYTES override, narrow-declaration
  truncation, partial override, abort-vs-sentinel,
  repo AGENTS.md deferred, emit_asm divergences, json
  empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
