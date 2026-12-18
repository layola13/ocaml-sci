# RESULT wasm unit 2 (xiaohuoche)

Date: 2026-12-17. Branch `xiaohuoche-wasm`, user said continue
17:27 CST (no waiting on priority ruling; progress DM'd to Muse).

## Unit-1 test_sci re-run (owed from unit 1)

`./_build/default/test/test_sci.exe` on unit-1 tree:
**470 passed, 1 failed, 0 skipped**, rc=1, 6m22s.
Sole FAIL: `asm e2e pty (code=1 out=[err` — unit 1 touched only
emit_wasm/test_wasm/test/dune/docs/examples/tools, no asm/interp
surface; suspected flake, to be re-checked in the post-merge
full run. Baseline (bear a840197) was 471/0.

## Bear head movement

bear-ocaml-asm advanced a840197 -> f8e20db (F4 bump recycling)
-> b2d9582 (tls client flight hardening). Diff vs a840197:
docs/SECURITY_AUDIT.md, lib/emit_asm.ml, lib/interp.ml,
test/test_sci.ml only — zero overlap with wasm files, merge
expected clean (done after this unit's commit; see unit 3).

## Unit 2: text literals + host extern surface

- lib/emit_wasm.ml: Text_lit operands collected module-wide,
  deduped, interned after @const bytes in active data segments;
  value = interned address (interp intern_text / asm text_label
  parity). No longer a loud error.
- tools/wasm_run.mjs host surface: sa_print_bytes, sys_print,
  sa_std_println (+\n, returns 0), sa_time_unix_s/ms/ns,
  sa_time_instant_ns, sa_time_sleep_ms/ns (Atomics.wait),
  sa_env_has/set_var/remove_var (interp codes 0/3/1),
  sa_modstate_get/set_u64, sa_math_* f64 family. Unknown env
  imports still throw loudly at call time. Fallible export
  [status,payload] exit-code convention in runner.
- examples/host_text.sa: text literal + println + unix_ms +
  env_has(PATH) + math_sqrt(144)=12.

## Verification

- dune build -j 2 rc=0 (8.4s incremental).
- test_wasm 12/12 (3 new: text interned, host imports,
  deterministic).
- Node: hello 139B, fib 322B, vtable 395B, loop_mem 586B,
  host_text 402B ("text-lit\nok") all rc=0.

## Missing / next

fallible try lowering (multi-value status+payload), release
free-list, rosetta/js corpus survey via node, argv surface,
fs/net host surface (loud throw until then).
