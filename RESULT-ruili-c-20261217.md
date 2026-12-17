# RESULT ruili-c 2026-12-17 — ocaml-sci C frontend (emit_c)

Branch `ruili-c` from bear-ocaml-asm `30b3d935d95574019946d80625965bfe5998c7df`
(bear relay 59571 baseline update; initially branched at 09b7df47 with no
commits, reset to 30b3d93 before any checkpoint). Local machine only, no
25027. OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/env.sh`).

## Commits

- checkpoint `d8a1d80` — emit_c probe tests (fail-before)
- implementation `cae2b71a5eea2ed068c04e884737392446cd78db` — C backend
  scalar/ptr subset (`lib/emit_c.ml` 711 lines) + `build-c` CLI wiring
- this RESULT commit on top (see git log)

## Baseline (30b3d93, before changes)

- `dune build` 29.1s OK
- `test_sci.exe` 452 passed; 1 failed; 0 skipped
  (sole FAIL `tls server asm 1302 mtls openssl`, bear reported 453 passed
  on his machine — flaky/external openssl mtls, pre-existing)

## Fail-before (checkpoint d8a1d80)

6 new emit_c probes FAIL with
`emit_error C backend is deferred in ocaml-sci ...`;
`emit_c native fails loudly` ok. (hello/fib/mem/fallible/vtable/float)

## Implementation shape

- Every SA register is a `uint64_t` slot; pointers via `uintptr_t`,
  floats as f64 bit patterns (ASM backend internal convention).
- Fallible functions return `struct sa_fallible { status; value }`
  (ASM rax=status/rdx=payload); call result `r` gets shadow `r__status`
  consumed by `?` (Try_op/Try_bare); fallible `@main` wrapper returns
  payload on success, status otherwise.
- `@const` -> static byte arrays; vtable consts -> function-pointer
  arrays; defined fns `sa_<name>`; externs keep C name + typed decl.
- Builtin externs implemented inline when declared:
  sa_print_bytes/sys_print, sys_exit/sa_sys_exit, sys_argc, sys_argv.
  Other externs left to link step (sa_std runtime).
- Ops: integer/float/compare/conversions, div-by-zero panic 100,
  panic exit 128+(code&127); alloc calloc/alloca; load/store typed
  widths with sign extension; memcpy/memmove/memset; atomics via
  `__atomic_*` seq-cst; call/call_indirect; labels/goto.
- Release/move/transfer no-ops (allocations leak; Referee proved
  ownership). Native asm / va_* / v128 fail loudly with Emit_error.

## Pass-after

- emit_c probes 7/7 ok (hello, fib, mem, fallible, vtable, float,
  native fails loudly) — each generated C compiled with
  `cc -std=c99 -O1 -lm` and run, exit/output checked.
- examples differential: hello/fib/vtable via `sa build-c` + cc run,
  all rc=0 (`hello, saasm` / `ok` / `ok`); only `-Wunused-label`
  warnings remain under `-Wall -Wextra`.
- Full suite: 459 passed; 1 failed; 0 skipped — same sole pre-existing
  FAIL `tls server asm 1302 mtls openssl`, no new failure names
  (452 baseline + 7 new emit_c).

## Residuals

- zext masks to target width (interpreter masks to lhs tracked source
  width; C subset has no per-register type tracking).
- Atomic ordering collapsed to seq-cst; atomic min/max rmw loud reject.
- Non-builtin externs (sa_std surface) declared but not implemented;
  linking a full sa_std program needs the runtime archive.
- Release does not free; stack alloc uses alloca (no lifetime end).
- Generated C is GNU-flavoured (`__attribute__((unused))`,
  `__atomic_*`, alloca, rdtsc builtin) — cc/gcc/clang, not strict ISO.
- Unused-label warnings for entry labels.
- Test suite leaves untracked `bear_sysfile_test.txt` in tree root
  (pre-existing test artifact, not committed).

## Push

No git push credential in this shell at segment start; GitHub fine-token
connector `custom.github-fine` connected 2026-12-17 (muse 59568) but ref
create/update and git object push route unverified. Bundle at
`~/workspace/ocaml-sci-ruili-c.bundle`; please muse proxy-push branch
`ruili-c` (head = RESULT commit) and ls-remote read back, or rule on
connector push route.
