# RESULT ruili-c core-bool-bytes 2026-12-17 — bool/bytes fmt + core differential

Segment: user order 2026-12-17 16:45 CST "不用等，主动点"; ruili
self-took the registered residual (sa_fmt_bool / sa_fmt_bytes core
definitions untouched/unprobed), previewed to muse in relay 59973.
Branch `ruili-c` stacked on
`63966f46ae536c5342e2a1de1b04639422529a3d`. Local machine only, no
25027. OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/env.sh`),
TMPDIR under workspace. No SAB, no repo AGENTS.md, no emit_asm, no
GitHub push.

## Commits

- checkpoint `f940c8c` — bool/bytes/buffer/println/modstate probes
  (fail-before)
- implementation `4b74df9` — signed cap/len clamps in core
  definitions (`lib/emit_c.ml`) plus f64_into probe
- this RESULT commit on top (see git log)

## Interpreter rules (lib/interp.ml, referee)

- `sa_fmt_bool(v)`: `"true"` iff `v <> 0` as int64, else `"false"`.
- `sa_fmt_bytes(ptr, len)`: `bytes_of_ptr` verbatim copy, NULs
  included; `len <= 0` (as int64) is the empty string, pointer not
  dereferenced.
- `_into` plumbing: full text length always stored to out_len,
  `min cap slen` bytes copied with `cap <= 0` copying nothing,
  return 0. This closes the negative-cap residual registered in
  the fmt-f64 segment.
- Buffer trio: handles start at 1, increment, never reused.
  Invalid handle (0, never-issued, negative, already freed):
  len 0, data null, free returns 0; double free is a no-op.
- `sa_std_println(ptr, len)`: bytes plus one newline, fallible
  status 0; `len <= 0` prints just the newline. Same
  `bytes_of_ptr` rule for builtin `sa_print_bytes` / `sys_print`.
- `sa_modstate_get_u64` defaults 0 for unset keys, set overwrites
  and returns 0; keys/values are raw int64 bit patterns.

## Fail-before (checkpoint f940c8c)

New probes `emit_c fmt_bool` (6 producer values incl 2/-1/INT64_MIN/
256, 6 bool_into cap cases incl 0/-1/-5 with X-prefilled out
buffer), `emit_c fmt_bytes` (len 5/3/0/-1/-100, binary NUL/0xff
payload, 5 bytes_into len/cap cases), `emit_c fmt_buffer_invalid`
(12 checks: invalid len/data/free, double free, handle non-reuse),
`emit_c core_println_modstate` (println len 2/-1/0, binary payload,
7 modstate/println checks). Full suite: 491 passed; 3 failed —
exactly the three new probes below (baseline 489/1, tls mtls
passed this run; fmt_buffer_invalid already ok, pinned).

- fmt_bool: negative cap copied the full text (`trueX|4`,
  `false|5` instead of `XXXXX|4` / `XXXXX|5`): cap was cast to
  uint64 in `sa_fmt_into`.
- fmt_bytes: segfault (code 139) at len -1: len cast to uint64,
  huge malloc/memcpy in `sa_fmt_new`.
- core_println_modstate: `fwrite` with `(size_t)-1` count dumped
  process memory to stdout.

## Implementation

`lib/emit_c.ml` only. `sa_fmt_into` and `sa_fmt_f64_into_cap` take
`int64_t cap`; `cap <= 0` copies nothing, out_len still stored.
All `_into` callers cast cap to int64 (bit pattern preserved
whatever the declared type). `sa_fmt_bytes` / `sa_fmt_bytes_into`
clamp len to 0 when `(int64_t)len <= 0`. `sa_std_println` and
builtin `sa_print_bytes` / `sys_print` clamp the fwrite count the
same way. One probe line (print_bytes len -1) and one probe case
(`emit_c fmt_f64_into`: f64_into + f64_shortest_into cap 64/-1/0)
added with the fix; the f64_into case also pins the last two
previously unprobed core definitions. A probe miscount
(`eq cnt, 8` for 7 checks, interpreter and C agreeing on 7) was
corrected during pass-after.

## Pass-after

- `emit_c fmt_bool`, `fmt_bytes`, `fmt_buffer_invalid`,
  `fmt_f64_into`, `core_println_modstate` all ok.
- Full suite: 494 passed; 1 failed; 0 skipped (489 baseline + 5
  new probes). The one failure is the pre-existing flaky
  `tls server asm 1302 mtls openssl`, no new failure names.

## Core surface coverage (core_externs, 17 definitions)

Probed (differential vs interpreter, generated C compiled and run):

- `sa_std_println` — extern_core, core_println_modstate
- `sa_modstate_get_u64`, `sa_modstate_set_u64` — extern_core,
  core_println_modstate
- `sa_fmt_i64`, `sa_fmt_u64`, `sa_fmt_i64_into`, `sa_fmt_u64_into`
  — fmt_int
- `sa_fmt_f64` — fmt_f64; `sa_fmt_f64_into` — fmt_f64_into
- `sa_fmt_f64_shortest` — fmt_f64_shortest;
  `sa_fmt_f64_shortest_into` — fmt_f64_into
- `sa_fmt_bool`, `sa_fmt_bool_into` — fmt_bool
- `sa_fmt_bytes`, `sa_fmt_bytes_into` — fmt_bytes
- `sa_fmt_buffer_data`, `sa_fmt_buffer_len`, `sa_fmt_buffer_free`
  — extern_core, fmt_buffer_invalid, every producer probe

Unprobed: none of the 17. No-precedent notes: `_into` signatures
follow the interpreter arity (bool/shortest 4-arg, bytes/f64/int
5-arg); no declared signature precedent exists in tree for any
`_into` variant.

## Residuals

- Interpreter `sa_fmt_bytes_into` groups bytes with the 4-arg
  bool/shortest `_into` layout (out = arg1, which is also len), so
  the interpreter itself cannot run the 5-arg form that emit_asm
  (rdi/rsi/rdx/rcx/r8) and emit_c implement. Registered for muse;
  interp not touched this segment.
- emit_asm `sa_fmt_bool_into` expects a 5-arg layout (dummy second
  register, out in rdx); interpreter and emit_c use 4-arg.
  Registered, emit_asm not touched.
- `sa_fmt_buffer_data` pointer identity: interpreter returns an
  interned text block (same content, same pointer; writes through
  it mutate the intern cache), emit_c returns the buffer itself
  (distinct per handle). Text/len/free semantics match; pointer
  identity not aligned.
- Oversized positive len/cap beyond the actual buffer: interpreter
  bounds-checks and raises; generated C reads/writes out of
  bounds. Not probed (UB in C).
- `sa_fmt_buffer_write_to` exists in the interpreter but is not in
  core_externs; emit_c gives it a weak stub. Not expanded.
- Prior residuals unchanged: weak stub is link surface not sa_std
  semantics, core static definitions not overridden by runtime
  strong symbols, printf variadic extra args as uint64 slots,
  GNU-flavoured generated C, release of non-provable roots,
  repo AGENTS.md still records C backend deferred (muse ruling
  pending).

## Proxy-push request

Please proxy-push branch `ruili-c` (head = this RESULT commit, see
git log) and ls-remote read back. Bundle updated at
`~/workspace/ocaml-sci-ruili-c.bundle`. Fine-token ref API cannot
upload objects; not pushed by ruili.
