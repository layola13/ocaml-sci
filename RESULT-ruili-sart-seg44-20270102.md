# ruili-sart segment44 RESULT (2027-01-02)

provider+weak-state default-on evaluation only;
no switch flipped, no code change. Base 33956699
(seg43). Artifacts ~/workspace/rattle-refactor/
seg44-out/ (4-mode hello/fib/vtable + fd probes).

## What each switch actually does (code-read)

- provider (app/glue/p06.rt:645, sa_ec_d/p01.rt
  ec_extern_def): only swaps 23 fd names
  (ec_body_af 15 seg31 + 8 seg40) from core
  mirror-table arms to bear-shape arms
  (handle = raw fd + 1000000, boxed fd-out).
  No --no-provider / --provider=0 escape:
  flag OR SA_EMIT_C_PROVIDER (!=0) turns it on,
  nothing turns it off against a set env.
- weak-state (p06.rt:653, sa_ec_d/p02.rt
  ec_weak_state_text): line rewrite static var
  -> raw `__attribute__((weak))`, functions
  untouched. Has --weak-state=0/--no-weak-state
  escape, last flag wins over env.

## Measured (sa-cold 11,709,536B = seg42 bin)

hello/fib/vtable x {default,provider,weak,both}:
- provider C byte-identical to default on all
  three (10115/11920/12497B; no fd names used).
- weak C +90/+105/+120B (7/8/9 weak lines),
  both == weak. All 12 cc -O2 + run rc0,
  stdout unchanged.
- nm: weak hello exports 7 global weak sa_
  symbols (sa_argc_g V) vs default 1; state
  names become link-visible (collision surface
  if user C defines same names; SA symbol
  collision check does not cover foreign C).

fd probe (seg35 probe.sa, open_options):
- missing file: default st=3 out=0 errno=0
  (core mirror mapped status, errno slot
  untouched); provider st=1 out=0 errno=2
  (bear contract). Observable semantics differ.
- existing file: default out=1000000 (mirror
  table first handle), provider out=1000003
  (raw fd 3 + 1000000). Same numeric range,
  different meaning: TUs compiled in different
  modes silently compute wrong fds (seg31
  EBADF/close(1) class). No link-time marker
  distinguishes modes.
- 478 corpus exposure: only 3/478 prog.sa touch
  the 23 override names, so a provider-default
  flip would move few corpus readings, but
  every fd-using SA program's status/errno/
  handle contract changes. 478 calibre was
  calibrated in default mode (seg29/37/42
  match355); provider-mode full 478 never run.

## Coupling

- provider without weak-state, multi-unit:
  sa_cx2_errno and prov/mirror state are
  static per TU; seg31 provider-only passed
  --version/--help, deep paths needed seg33+
  weak-state. Provider alone is not a coherent
  multi-unit mode.
- weak-state without provider is coherent:
  seg32 2-unit probe rc3 -> rc0, mirror tables
  merge to one instance.
- ococ194 working route is provider+weak-state
  together (seg36-43); neither alone suffices.

## Platform

- SA_WEAK macro is already guarded
  (__GNUC__/__clang__ -> weak, else empty),
  but ec_weak_state_text emits the raw
  attribute unguarded: weak-state default-on
  breaks MSVC/non-GNU cc outright, where
  default mode compiles (weak stubs degrade
  to strong). Fix shape: emit via a guarded
  SA_WEAK_STATE macro; on non-GNU it degrades
  to static and multi-unit fragmentation
  returns silently -- needs a loud note.
- Provider Windows branch returns -38
  (unverified, seg31 registered); provider
  default-on makes that the default fd path
  on Windows instead of mirror arms.

## Recommendation

- weak-state: default-on is defensible after
  (1) guarded macro emission, (2) registering
  the default-C byte change (hello +90B class;
  478 behaviour calibre unaffected per seg32/
  33 samples, full 478 rerun to confirm),
  optionally (3) excluding sa_const_* from
  the rule (81,592 unique weak symbols seg33).
  Single-TU semantics unchanged in samples;
  multi-unit correctness strictly improves.
- provider: keep opt-in. It is a caller-contract
  choice (bear/komodo runtime shape vs SA core
  mirror), not a bug fix; flipping default
  silently redefines fd status/errno/handles
  for SA-native programs and needs a ruling +
  provider-mode full 478 first. Before any
  flip, add --no-provider escape symmetric
  with weak-state.
- Bundle: --provider should imply weak-state
  (or warn) for multi-unit coherence; today
  the pairing is caller discipline only.

## Registered, not done

- No default flipped, no code change this
  segment (evaluation scope).
- Provider-mode full 478 not run; MSVC compile
  not tested (no MSVC in env, code-read only).
- Mixed-mode TU linking has no diagnostic.
