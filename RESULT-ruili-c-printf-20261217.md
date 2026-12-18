# RESULT ruili-c printf variadic uint64 slot differential (2026-12-17)

Segment: printf-class variadic extern calls from generated C. Self-taken
residual (user order 2026-12-17 16:45, relay 60019 notice to muse).

## Baseline

- Branch `ruili-c` head `11bf9e2328cd1dd4ea6b9759d32a1b63a41cf19d`,
  local `~/workspace/ocaml-sci`, clean tree, no 25027.
- OCaml 5.3.0 / dune 3.25.0, TMPDIR under workspace.
- Suite baseline 494 passed; 1 failed (tls mtls pre-existing flaky).

## Surface

SA declares `@extern printf(&fmt: ptr, ...) -> i32`; extra args are
untyped at the call site. emit_c cast declared params by signature
type but passed variadic extras as raw uint64 slots. On SysV x86-64 a
float slot in a GP register is invisible to `%f` (reads XMM): prints
0.000000 and shifts every later GP argument (x=0 u=255 c=* instead of
x=ff u=42 c=A). Integer extras were already correct: `%d` reads the
low 32 bits of the slot, `%ld` the full slot, narrow slots are
sign/zero extended at load. f32 slots hold f64 bits (load F32 emits
sa_bits((double)float)), so one conversion covers F32 and F64.

## Commits

- checkpoint `caeebd7` probes (test/test_sci.ml +48)
- implementation `5b3cdbd` lib/emit_c.ml +18/-1
- RESULT head (this file)

## Probes (test_emit_c, emit_c -> cc -> run)

- `printf_mix` %d %ld %s %f %x %u %c with f64 register mid-list.
- `printf_floats` f32 load, float literals 2.5 / -0.25, %d after
  floats (shift check), %.2f / %.1f / %g.
- `printf_narrow` i8 -1, u8 200, i32 -3, u32 4294967295, i16 -2
  (already correct, pinned).
- `printf_variadic_stub_float` weak-stub variadic with float extra
  still links and returns the -1 sentinel.

fail-before suite: 496 passed; 3 failed; 0 skipped. New FAILs exactly
printf_mix (f=0.000000 x=0 u=255 c=*) and printf_floats (f32=0.00
lit=0.0 d=0 g=2.42843e-319); printf_narrow and stub float ok; third
FAIL tls mtls same name. Manual differential agreed (p.sa/p2.sa).

Fix: variadic extras convert by tracked type (value_ty_of, the linear
text-order scan shared with zext): F32/F64 -> sa_f64(slot), Ptr/
Blob_handle -> (void *)(uintptr_t)slot, integers keep the uint64
slot. Declared params unchanged.

pass-after: 4/4 printf probes ok; manual p.sa/p2.sa byte-exact
(d=-7 ld=1234567890123 s=hi f=1.500000 x=ff u=42 c=A;
f32=1.00 i8=-1 u8=200 i32=-3 u32=4294967295 lit=2.5).
Full suite 499 passed; 0 failed; 0 skipped (tls mtls passed this
round; 494+4 probes, no new failure names). One pre-existing
-Wformat warning remains because the fmt argument is cast through
void* (declared param cast), not introduced here.

## Residuals

- Tracked type is text-order last definition; a register redefined
  with a different type on merging branches can convert wrong at a
  variadic call (same approximation as zext, no in-tree case).
- Type-unknown extras (call_indirect results, raw_cast products
  tracked as Ptr) keep slot form; a float bit pattern arriving
  through an untyped path still prints 0 under %f. Not guessed.
- emit_asm passes variadic args in GP registers the same way, so
  asm printf %f has the identical defect; emit_asm ownership is
  with muse (registered earlier with the zext widen divergence),
  not touched.
- Weak stub sentinel semantics, core static not overridden by
  runtime, GNU-flavoured generated C, repo AGENTS.md still records
  C backend deferred (muse ruling pending): unchanged.

## Proxy-push request

Please muse proxy-push branch `ruili-c` head (RESULT commit) and
ls-remote read back; bundle at ~/workspace/ocaml-sci-ruili-c.bundle
updated. Fine-token ref API cannot upload objects; not pushed here.
