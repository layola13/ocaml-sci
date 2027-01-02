# ruili-sart segment33 DESIGN (2027-01-02)

Land segment32's evaluated weak-state fix behind a
gate, then relink ococ194 units373 with it and rerun
the segment32 crash paths.

## Gate surface

- `--weak-state` / `--weak-state=1`: on.
- `--weak-state=0` / `--no-weak-state`: off.
- Env `SA_EMIT_C_WEAK_STATE=1` (any non-"0"): on.
- Default OFF. Last explicit flag wins over env,
  same precedence shape as shrink/provider.
- Usage line gains `[--weak-state[=0|1]]`.

## Emitter point

`ec_emit_module(m, shrink, provider, weak_state)`:
when weak_state, post-process the assembled module
text line by line with exactly the segment32
validated rule (weak_vars.py):

- line starts with `static ` at column 0,
- no `(` before the first `=` (variable, not
  function; function-pointer vars excluded by the
  same rule as validated),
- line contains a `sa_` token,
- rewrite prefix `static ` ->
  `__attribute__((weak)) `.

Functions untouched (stay per-TU static). Default
off path must stay byte-identical to segment32 head
0129d377 output.

## Validation

1. Cold build rattle+.rti 17/17.
2. 2-unit probe (state32 a.sa/b.sa): default rc3
   (fragmentation, unchanged), `--weak-state`
   shrink+noshrink rc0, env form rc0,
   `--weak-state=0` over env rc3.
3. hello/fib/vtable default byte-identical vs
   segment32 readings; weak on cc+run rc0.
4. 478 sample (every 32nd, 15 cases, segment32
   calibre): weak vs plain rc+stdout identical.
5. ococ194: all 373 units build-c
   `--provider --weak-state`, cc -O0 (2 parallel,
   memory), link -lssl -lcrypto, isolated HOME
   rerun --version/--help/no-args/models
   (segment32: rc0/rc0/rc139/rc139).
