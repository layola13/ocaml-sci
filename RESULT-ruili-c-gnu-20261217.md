# RESULT ruili-c GNU flavour portability probes (2026-12-17)

Segment: generated-C GNU flavour inventory + guards (self-taken
residual, relay 60097). Baseline ruili-c
3acc4ab3390da2f1afbce100cf8dab35bb21615e, local ~/workspace/ocaml-sci,
no 25027, OCaml 5.3.0/dune 3.25.0, TMPDIR under workspace.
Suite baseline 510 passed; 0 failed.

## GNU extension inventory (generated C)

Probed with cc 13.3.0 and clang 23.1.8, -std=c11/-std=c99
-pedantic-errors -Wall -Wextra, on examples hello/fib/vtable plus a
hand probe hitting weak stub + atomic rmw/load/store/cmpxchg/fence +
stack_alloc + rdtsc.

| surface | pedantic-errors | disposition |
|---|---|---|
| weak stub definition omitting parameter names | ERROR both compilers, both std (pre-C23 extension) | FIXED: named sa_pN params + (void) casts |
| __attribute__((unused)) (helpers, fmt/modstate state, status slots) | accepted (reserved namespace) | SA_UNUSED guard macro, empty off GNU/Clang |
| __attribute__((weak)) weak stubs | accepted | SA_WEAK guard macro; off GNU/Clang stubs go strong and runtime link fails loudly (duplicate symbol), override semantics documented in generated header |
| __builtin_alloca (stack_alloc) | accepted | SA_ALLOCA: POSIX alloca via <alloca.h> __has_include, MSVC _alloca, else __builtin_alloca |
| __atomic_* builtins + __ATOMIC_* orders | accepted | REGISTERED GNU/Clang surface, #error guard off GNU/Clang; no semantics-identical C11 <stdatomic.h> spelling for atomic access through unqualified pointers, not translated |
| __builtin_ia32_rdtsc | accepted on x86 | REGISTERED x86 GNU/Clang surface, #error guard elsewhere |
| everything else (struct fallible, designated-free initializers, LL literals, variadic printf extras, core fmt/modstate) | clean | ISO C99/C11 as emitted |

Pre-existing -Wall -Wextra warning classes (unused-but-set register
slots, sa_argc_g/sa_argv_g) silenced by extending SA_UNUSED to
register slots and the argc/argv globals; no semantic change.

## Commits

- checkpoint fe64915 (3 pedantic probes in test_emit_c, run_case
  gains ?ccflags)
- implementation 85b1707 (lib/emit_c.ml +106/-29)
- RESULT head: this commit

## fail-before

Suite 512 passed; 1 failed; 0 skipped. Sole FAIL
emit_c gnu_pedantic_weak (cc failed: omitted parameter names).
gnu_pedantic_atomic_stack and gnu_pedantic_core_c99 passed already,
pinning the accepted surface. Manual matrix before the fix: only
the weak-stub line errored, both compilers, c99 and c11.

## pass-after

- emit_c probes: 60 ok lines in suite log (incl. 3 new gnu_pedantic_*)
- manual matrix: cc/clang x c11/c99 x hello/fib/vtable/gnu_probe
  = 16/16 rc=0, zero warnings under -pedantic-errors -Wall -Wextra
- weak semantics unchanged: standalone probe prints the stub
  diagnostic and exits 0 via sentinel path; linked with a strong
  my_ext runtime definition it overrides and exits 0
- examples hello/fib/vtable build-c + cc -std=c11 -pedantic-errors
  run rc=0
- full suite: 513 passed; 0 failed; 0 skipped (510 + 3 new probes, no new failure names; tls mtls passed this round)

## Residuals

- __atomic builtins and rdtsc remain GNU/Clang (x86 for rdtsc)
  target surface by registration; a C11 stdatomic translation
  would need _Atomic-qualified casts on arbitrary memory, which
  is not semantics-identical by construction.
- Off GNU/Clang, SA_WEAK is empty: weak-stub override becomes a
  loud duplicate-symbol link error, never silent.
- MSVC path (SA_ALLOCA _alloca, empty attributes) is guard-only,
  untested: no MSVC on this machine.
- Registered while probing, out of scope: an assign with an
  unrecognized RHS form (c = atomic_cmpxchg ...) flattens to a
  Text_lit of the whole line and emit_c emits a string-literal
  cast that compiles; flattener-level, not touched here.
- weak stub sentinel semantics, core static not runtime-overridden,
  repo AGENTS.md C-backend-deferred ruling: unchanged, pending.

Proxy-push request: ruili-c head after RESULT commit, ls-remote
readback (fine-token ref API cannot upload objects).
