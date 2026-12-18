# RESULT ruili-c weak stub inventory 2026-12-17 — ocaml-sci C weak stub sentinel surface

Segment: user 2026-12-17 16:45 "不用等，主动点", ruili self-taken
registered residual, previewed to muse relay 60064. Branch `ruili-c`
stacked on `be9327f2f8d690637d8bb6f7ea4ba9057028366c`. Local machine
only, no 25027. OCaml 5.3.0 / dune 3.25.0
(`~/workspace/tools/ocaml/env.sh`), TMPDIR under workspace.
Baseline suite 499 passed; 0 failed (tls mtls pre-existing flaky).

## Commits

- checkpoint `0edb50a` — weak stub surface probes (fail-before)
- implementation `6f5c88f` — libc self-names resolve to libc,
  C symbol collisions loud Emit_error (`lib/emit_c.ml` +57/-3)
- this RESULT commit on top (see git log)

## Inventory: who gets a weak stub

Interpreter dispatch is `call_builtin` in lib/interp.ml, main match
on the extern name (arms at lib/interp.ml:14219-31766): **1300
extern names implemented**. emit_c classifies declared externs as:

| class | names | interpreter | generated C |
|---|---|---|---|
| builtin inline | 6: sa_print_bytes, sys_print, sys_exit, sa_sys_exit, sys_argc, sys_argv | implemented | static inline, aligned |
| core inline | 18: sa_std_println, sa_modstate_get/set_u64, sa_fmt_* producers/buffer trio/*_into | 15 implemented; sa_fmt_bool_into, sa_fmt_bytes_into, sa_fmt_f64_shortest_into NOT in interpreter (trap) | static definitions; reverse divergence for the 3 _into names, registered |
| libc resolve | 20 after this segment (was 9) | 8 implemented (malloc, realloc, free, memcpy, memmove, memset, memcmp, strlen); printf/exit/calloc/... trap as unknown | no decl/stub, real libc; declaring a libc name is a C-ABI intent, divergence vs interpreter by design |
| weak stub, interpreter-implemented | **1271** | real semantics | sentinel + stderr diagnostic |
| weak stub, unknown | any other name | Runtime_error trap, CLI exit 1, `error[Runtime]: unknown extern ...` | sentinel + diagnostic, program continues |

1271 stubbed-but-implemented names by prefix (reproduce: arms of
the `match name` in `call_builtin`, minus builtin/core/libc lists
in lib/emit_c.ml): sa_std 410, sa_http 116, sa_fs 103, sa_net 61,
sa_json 46, sa_cookie 43, sa_yaml 31, sa_mysql 30, sa_toml 29,
sa_pg 28, sa_env 23, sa_math 23, sa_regex 22, sa_time 22,
sa_string 20, sa_ts 19, sa_sync 16, sa_io 15, sa_task 13,
sa_str 10, sa_idmap 10, sa_pty 10, sa_growvec 9, sa_chan 8,
sa_term 7, sa_thread 7, sa_bytes 7, sa_idset 7, sa_netx 7,
npm 6, sa_global 6, sa_rsa 6, sa_ecdsa 6, sa_ed25519 5,
sa_hmac 5, sa_x509 5, sa_mem 4, sa_keyring 4, ee 4, sa_coop 3,
sqlite3 3, sa_num 3, fd 3, sa_js 3, sa_deno 3, pthread 3,
hash 3, sa_b64dec 2, sa_crypto 2, sa_mfind 2, sa_aes 2,
sa_base64url 2, sa_assert 2, sys 2 (sys_read_file,
sys_write_file), sa_hexdec 2, sa_test 2, sa_bcrypt 2, and 1 each:
ui, sa_md5, sa_sha384, dlopen, sa_sha1, buf, sa_parse, os,
signal, sa_hkdf, sa_pthread, sa_sha512, sa_fmt
(sa_fmt_buffer_write_to), sa_unicode, sa_pbkdf2, sa_host, munmap,
dlclose, mprotect, sa_pem, dlsym, sa_sha256, mmap, sa_esc.

Sentinel table (weak stub return, always after a stderr
diagnostic `sa: unimplemented extern <name> (weak stub; ...)`):

| return type | sentinel | collision risk |
|---|---|---|
| void | (continues) | no signal at all in-band |
| signed int | -1 | collides with interpreter error returns (-1, -22, positive SA_STD_ERR family); `< 0` checks catch it, specific-code checks misclassify |
| unsigned int / v128 | 0 | 0 is success / valid value in most sa_std APIs |
| ptr / blob handle | NULL | usually error-checked, safest class |
| f32 / f64 | 0.0 | valid value, silent |
| fallible | status 1, value 0 | propagates via `?`, generic code |

Differential classes (manual .sa, interpreter vs generated C):

1. Unknown extern, sentinel ignored: interpreter exit 1 trap;
   C prints ok, exit 0. emit_asm precedent: stub exits 99 loudly.
2. Implemented extern: sa_math_sqrt(16.0) interpreter 4.0 exit 0;
   C sentinel 0.0, program checking the value exits 1, program
   ignoring it computes wrongly after the diagnostic.
3. Core name, too few declared params (sa_fmt_i64()): interpreter
   traps `sa_fmt_i64: missing argument` exit 1; C falls back to
   weak stub, sentinel 0 accepted, exit 0. Pin probe
   stub_core_arity_fallback; registered.
4. Libc self-name hijack (fixed, below).
5. C symbol collision (fixed, below).

## Fail-before (checkpoint 0edb50a)

11 new probes in test_emit_c: 6 sentinel/divergence pins pass
(stub_void_continues, stub_unsigned_zero, stub_ptr_null,
stub_float_zero, stub_impl_sqrt_sentinel,
stub_core_arity_fallback; signed/fallible/variadic were already
pinned by extern_weak_stub/extern_fallible_stub/
extern_variadic_stub), 5 FAIL:

- stub_libc_exit: `@extern exit(i32) -> void`, call exit(3).
  The weak stub overrides libc exit program-wide: sa_panic's
  exit, libc teardown and the diagnostic path itself recurse
  through the stub — diagnostic flood, then segfault (code=139).
- stub_libc_calloc: stub calloc returns NULL; SA alloc itself is
  calloc(1, size), so the stub also nulls every SA allocation.
  FAIL code=1 on the null check.
- stub_libc_putchar: stub returns -1 instead of the character;
  core println also calls putchar. FAIL code=1.
- stub reserved name fails loudly: `@extern sa_panic` emitted a
  weak stub redefining the static helper; cc redefinition error,
  no Emit_error.
- stub defined-name collision fails loudly: `@extern sa_foo`
  plus defined `@foo` (emitted sa_foo) — cc conflicting types.

Full suite fail-before: **505 passed; 5 failed; 0 skipped**
(499 baseline + 11 probes, exactly the 5 new FAILs, tls passed).

## Fix (emit_c-internal, decidable)

- libc_externs 9 -> 20: added every libc name generated C itself
  calls (exit, calloc, fprintf, fwrite, fflush, putchar,
  snprintf, atoi, strtod) plus noreturn terminators abort,
  _exit, _Exit. Declaring one resolves against real libc, same
  class as printf/malloc before; no stub can hijack the runtime
  helpers, SA alloc, or the stub diagnostic. No new core surface.
- C symbol collision check before emission: always-emitted
  helpers (main, sa_f64, sa_bits, sa_sext, sa_panic, sa_argc_g,
  sa_argv_g), core helpers when core present (sa_fmt_* internals,
  sa_modstate_get/set, tables), extern emitted names (libc
  excluded, emits nothing), defined sa_<name>, const
  sa_const_<name>. Any duplicate (including sanitize collisions)
  is a loud Emit_error naming the symbol, never broken C.

## Pass-after

- emit_c stub probes 11/11 ok; manual differential: hijack_exit
  now exits 3 with no output, collide_sapanic fails at build-c
  with `error: build-c: emit_c: C symbol sa_panic would be
  emitted more than once ...` exit 1; unknown/impl/core-arity
  manual cases unchanged (registered divergences).
- examples hello/fib/vtable via build-c + cc -Wall -Wextra,
  rc=0, no new warnings.
- Full suite: **510 passed; 0 failed; 0 skipped** (499 + 11,
  no new failure names; tls mtls passed this run).

## Residuals / for muse ruling

- **Abort-vs-sentinel is the open semantic ruling.** Options:
  (a) keep sentinel (fallible recovery and partial programs keep
  running; ignoring programs compute wrongly after diagnostic);
  (b) stub prints diagnostic then aborts/exits nonzero, aligning
  with interpreter trap (exit 1) and emit_asm stub (exit 99),
  breaking sentinel-checking programs that currently recover.
  Not changed here; pins document current behaviour.
- 1271 interpreter-implemented names remain weak-stubbed in C;
  real coverage needs the sa_std runtime archive linked (strong
  symbols override) or core-surface expansion segments, which
  this segment was barred from.
- Core arity fallback (class 3) and the 3 core _into names the
  interpreter lacks: registered divergences, pins in test.
- Libc-class names trap in the interpreter but run real libc in
  C (printf, exit, calloc, ...): by-design C-ABI divergence,
  registered.
- Unchanged: weak stub sentinel is a linking surface, not
  sa_std semantics; core static definitions not overridden by a
  linked runtime; generated C GNU-flavoured; repo AGENTS.md
  still records C backend deferred, muse ruling pending.

## Push

No git object push route in this shell (fine-token connector ref
API cannot upload objects). Bundle updated at
`~/workspace/ocaml-sci-ruili-c.bundle`; please muse proxy-push
branch `ruili-c` (head = RESULT commit) and ls-remote read back.
