# ruili-sart segment45 RESULT (2027-01-02)

weak-state guarded macro + --no-provider escape +
--provider implies weak-state. No default flipped.
Base 207648de (seg44), DESIGN 1c4baf96.
Artifacts ~/workspace/rattle-refactor/seg45-out/
(matrix.py, spot15.py/jsonl, generated C/bins).

## Changes (3 files)

- sa_ec_d/p02.rt ec_weak_state_text: rewritten
  lines emit SA_WEAK_STATE instead of raw
  __attribute__((weak)); definition prepended in
  weak mode only:
  GNU/clang -> weak attribute, else -> static,
  with a loud comment that non-GNU degrades to
  per-TU static (fragmentation returns).
- app/glue/p02.rt split_options: --provider /
  --provider=1 -> provider, --provider=0 /
  --no-provider -> no-provider.
- app/glue/p06.rt do_build_c: provider env is the
  default, last explicit flag wins (env now
  escapable); provider implies weak-state unless
  weak-state explicitly set by flag or
  SA_EMIT_C_WEAK_STATE env (explicit off wins).
- sa_emit/consts/p01.rt help line documents
  [--provider[=0|1]] and the implication.

## Measured

- Cold build 17/17 rc0 3.808s, bin 11,709,408B
  (seg44 11,709,536B).
- hello/fib/vtable default C byte-identical to
  seg44 (10115/11920/12497B). Weak C: macro
  header + SA_WEAK_STATE lines (hello 10413B vs
  seg44 weak 10205B), cc -O2 + run rc0, stdout
  unchanged all three.
- Non-GNU degrade simulated: header + one state
  line under cc -U__GNUC__ -U__clang__ preprocesses
  to `static long sa_x = 1;`, compiles, rc0.
  MSVC itself not tested (no MSVC in env).
- Switch matrix (matrix.py, all PASS):
  --provider alone hello C == --weak-state C
  (implication); --provider --no-weak-state ==
  default; --provider + env weak=0 == default;
  env provider=1 alone == weak C; env provider=1
  + --no-provider == default.
- fd probe (seg35 probe.sa, missing file):
  default st=3 errno=0, provider st=1 errno=2;
  env-provider+--no-provider, --provider
  --provider=0, --provider --no-provider all
  default semantics; --provider=0 --provider and
  --no-provider --provider=1 provider semantics.
  Last explicit flag wins both directions.
- 478 spot 15 (every 32nd): match10 /
  both_reject4 / timeout_both1 (server_src,
  classified) / silent0, identical to seg35-44
  sample. Full 478 not rerun this segment.

## Registered, not done

- No default flipped: weak-state default-on
  still needs full-478 confirm + ruling (seg44
  conditions 1 done here, 2 partly: weak C byte
  change registered above); provider stays
  opt-in, provider-mode full 478 still not run.
- Mixed-mode TU linking still no diagnostic;
  explicit --provider --no-weak-state remains
  an incoherent multi-unit caller choice.
- sa_const_* exclusion from weak rule (seg44
  optional) not taken.
