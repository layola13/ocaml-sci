# RESULT ruili-c allocation registry cut 4a (2026-12-18)

Instruction-level load/atomic_load checked-zero + memcpy
source staging, exact-base only (cut 4a of
RESULT-ruili-c-alloc-registry-cut4-eval-20261218.md;
muse approved all four cuts by relay 62506, cuts 1-3
landed, cut 4 evaluation priced 4a/4b/4c).

Baseline: `ruili-c` head
`7742910499f691a30d31bce1840353178022e01d` (cut 4 eval,
pushed, suite 682 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no
25027, SAB / repo AGENTS.md / emit_asm / interpreter
untouched. Not pushed; main session pushes.

Commits: checkpoint
`250674f` (probe) -> implementation `5c28f1c` -> this
RESULT. Full hashes in the worker report.

## Implementation

Registry prelude gains two helpers next to the cut 1
staging / cut 2 out-guard:

- `sa_cx_load_bits(base, off, width)`: exact-base
  registered block reads the in-bounds part raw and
  zero-fills the past-end part (interpreter zero-grow,
  bit-exact); negative or past-cap (off/width over
  SA_CX_DATA_MAX) offsets panic 101 like check_bounds;
  null base panics 101 (interpreter raises a runtime
  error exit 1 for a non-pointer base: safe-side
  divergence, registered). Interior/unknown bases fall
  back to the bare memcpy dereference (registered hole,
  cut 4c).
- `sa_cx_atomic_load_bits(base, off, width, ord)`:
  in-bounds and unknown bases keep `__atomic_load_n`
  (width-typed uint8/16/32/64); straddling/overshoot
  registered loads read the in-bounds part
  non-atomically through the checked path (slack bytes
  are zero in the interpreter; a racing store into the
  slack is the cut 4b store side).

Codegen: `load_expr` / `atomic_load_expr` emit the
helpers and convert raw bits (signed via sa_sext at the
type width, f32 via new sa_f32 bits helper, f64/ptr
bits direct). Every emitted load now pays one registry
lookup (priced 2.4x exact-base hit / 3.5x interior miss
in the cut 4 evaluation; interior loads pay the miss
and stay unprotected until 4c).

Memcpy/Memmove instructions stage the source through
cut 1 `sa_cx_stage` (source overshoot zero-pads, exact;
memmove staged source is a snapshot, matching the
interpreter tmp copy) and panic 101 on negative-as-i64
or past-cap n like check_bounds. Destination overshoot
remains cut 4b.

Latent defect exposed by the layout shift and fixed in
the same segment: @const byte arrays carried no NUL
terminator, so C-string consumers (printf format)
read into the adjacent const array (printf_floats /
printf_narrow / merge_printf_* printed the format, then
"ok" plus garbage). Byte consts now emit a trailing 0
not counted in the registered size; SA-visible length
stays exact.

## Probe and readings

`core_alloc_registry_cut4a`, 13 checks, expectations
verified against the interpreter first (scratch
`~/workspace/ocaml-sci-tmp/alloc-reg-cut4a/probe.sa`):
overshoot i64/u8/f64 loads read 0, straddling i64/i16
loads zero-fill past-end bytes, signed straddle stays
positive (255), in-bounds sign extension unchanged,
atomic overshoot 0 / straddle partial, memcpy src
overshoot zero-pads into an 8192 dst. Plus an emit-text
check pinning sa_cx_load_bits / sa_cx_atomic_load_bits /
sa_cx_stage call sites in generated C.

- Manual fail-before: interpreter ok exit 0; build-c +
  ASan heap-buffer-overflow READ 8 at load p+4096
  (alloc 8), abort. Pre-fix generated C has no
  sa_cx_load_bits (grep 0).
- Fail-before full suite: 683 passed; 0 failed -- the
  runtime probe passed pre-fix in the suite environment
  (heap slack happened to read zero); the ASan manual
  run is the fail-before evidence, registered honestly.
- Manual pass-after: build-c `cc -std=c99
  -pedantic-errors -Wall -Wextra` clean, ok exit 0;
  ASan/UBSan (detect_leaks=0) ok exit 0.
- Manual side pins: past-cap load p+1073741824 panic
  101 exit 229 both sides; @const overshoot load reads
  0, in-bounds byte exact, ok both sides; null-base
  load C panic 101 exit 229 vs interpreter runtime
  error exit 1 (above).
- Pass-after full suite first run: 680 passed;
  4 failed, all printf cases above (const terminator,
  fixed). Second run after the
  terminator fix: 684 passed; 0 failed; 0 skipped, no
  new failing names (682 baseline + cut4a probe +
  emit-text check).

## Residuals

- Store side (store/atomic_store/rmw/cmpxchg/memset/
  memcpy dst overshoot) unchanged: cut 4b panic-101
  pricing stands, not implemented here.
- Interior/unknown-pointer loads and memcpy sources
  fall back bare: cut 4c interval lookup would close
  funnel and instruction holes together.
- Straddling atomic load reads in-bounds part
  non-atomically (above).
- Null-base load exit-code divergence (above).
- Fixed-size out slots, non-buffer exposed pointers,
  stack_alloc: unchanged from cut 3.
- SA_MAX_BLOCK_BYTES override, narrow-declaration
  truncation, partial override, abort-vs-sentinel, repo
  AGENTS.md deferred, emit_asm divergences, json
  empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
