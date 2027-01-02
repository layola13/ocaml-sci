# ruili-sart segment33 RESULT (2027-01-02)

--weak-state gate landed (default off) + ococ194
units373 provider+weak-state relink/retest.
Base 0129d377. Artifacts
~/workspace/rattle-refactor/weak33-out/.

## Gate

- `--weak-state`/`--weak-state=1` on,
  `--weak-state=0`/`--no-weak-state` off,
  `SA_EMIT_C_WEAK_STATE=1` env on, default OFF,
  last explicit flag wins over env.
- Emitter: `ec_emit_module(..., weak_state)`
  post-processes assembled text with the segment32
  validated line rule (column-0 `static ` var, no
  `(` before first `=`, `sa_` token ->
  `__attribute__((weak)) `). Functions untouched.
- Cold build rattle+.rti 17/17 rc0 4.266s,
  bin 11,697,248B.

## Validation

- 2-unit probe: default rc3 (fragmentation
  unchanged), `--weak-state` rc0, env rc0,
  `--weak-state=0` over env rc3, noshrink+weak
  rc0 (218 weak lines/TU incl. pre-existing stub).
- Default output byte-identical to segment32
  (a.c/b.c md5 same); weak output byte-identical
  to segment32 python transform (a-weak/b-weak
  md5 same). Emitter rule == validated rule.
- hello/fib/vtable default 10,115/11,920/12,497B
  (hello md5 == xunit31), weak
  10,205/12,025/12,617B, cc+run rc0 both.
- 478 sample every-32nd 15 cases via emitter
  gate: same 11, reject 4, DIFF 0. No regression.

## ococ194 relink (provider + weak-state)

- build-c 373/373 bad0 (294.6s, C total
  626,700,711B), cc -O0 373/373 bad0 (2 parallel;
  first run hit 570s cap mid-cc at 337 .o, cached
  resume finished), link rc0 -lm -lssl -lcrypto.
- Binary 278,308,584B (segment31 278,419,056B).
  Weak lines in units C 86,577 total, mostly
  unique-per-unit sa_const_* (harmless, no merge);
  shared state names merged (nm: sa_argc_g single
  V symbol).
- Isolated HOME, stdin /dev/null, timeout 10s:
  --version rc0 `opencode v2.6.6`, --help rc0
  2,741B, no-args rc139 (585B deps output first),
  models rc139 (0B). Same as segment32:
  weak-state does NOT fix the deeper-path crash;
  per-TU state fragmentation is refuted as the
  (sole) cause.
- strace models: crash after config-dir readlink
  walk (~/.config/opencode), SIGSEGV
  SEGV_MAPERR si_addr=0x1 (null+1 deref), 3
  threads up. Next segment: locate that deref
  (no gdb/core in this env; instrument or
  bisect units).

## Registered

- Gate stays default off pending crash fix +
  full 478; weak is ELF/GNU only.
- sa_const_* weak bloat: 81,592 unique weak
  symbols; could exclude sa_const_ from the rule
  later (names already unique per unit).
