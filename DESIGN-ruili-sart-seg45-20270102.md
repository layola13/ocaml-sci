# ruili-sart segment45 DESIGN (2027-01-02)

Scope (from seg44 recommendation, no default flip):
1. weak-state guarded macro emission.
2. --no-provider / --provider=0 escape, symmetric
   with weak-state (last explicit flag wins over env).
3. --provider implies weak-state.

## 1. Guarded macro

ec_weak_state_text emits raw __attribute__((weak))
today, which breaks MSVC/non-GNU cc outright.
Change: rewritten lines use SA_WEAK_STATE; the
weak-state pass prepends its definition to the
generated C:

  /* weak-state: ... non-GNU degrades to static,
     per-TU state fragmentation returns */
  #if defined(__GNUC__) || defined(__clang__)
  #define SA_WEAK_STATE __attribute__((weak))
  #else
  #define SA_WEAK_STATE static
  #endif

Prepended only when weak-state is on, so default
generated C stays byte-identical (hello/fib/vtable
gate). Weak-mode C bytes change (macro name +
header block); GNU semantics unchanged. The
comment is the loud note seg44 asked for: on
non-GNU the mode silently degrades to per-TU
static, now stated in the artifact itself.

## 2. Provider escape

split_options: --provider / --provider=1 ->
"provider", --provider=0 / --no-provider ->
"no-provider" (explicit branches like weak-state;
the flag_keys entry becomes unreachable, left as
is). do_build_c: env SA_EMIT_C_PROVIDER is the
default, last explicit flag wins -- same shape
as weak-state. Previously flag OR env, env could
not be escaped.

## 3. Provider implies weak-state

provider without weak-state is incoherent
multi-unit (seg44: errno slot per-TU). Rule:
if provider resolves on and weak-state was not
explicitly set (neither flag nor
SA_EMIT_C_WEAK_STATE env present), weak-state
turns on. Explicit --no-weak-state / env=0
still wins (caller escape, incoherence is then
the caller's stated choice). Order-independent.

## Gates

- Cold build 17/17 rc0.
- hello/fib/vtable default C byte-identical to
  seg44/37; weak C cc+run rc0, SA_WEAK_STATE
  lines present, no raw weak attribute from the
  rewrite; provider-only C == weak C on hello
  (implication), provider+no-weak == default.
- Switch matrix probe (fd probe seg44 fdprobe.sa):
  env provider=1 + --no-provider -> default
  semantics; --provider --provider=0 -> default;
  --provider=0 --provider -> provider;
  env weak=0 + --provider -> weak stays off
  (C has no SA_WEAK_STATE); --provider alone ->
  weak on.
- 478 spot 15 (every 32nd, seg35-44 sample)
  same categories, silent0.
- RESULT committed on ruili-sart, not pushed.

## Registered, not done

- No default flipped (weak default-on still
  needs full-478 confirm + ruling; provider
  stays opt-in per seg44).
- MSVC compile not tested (no MSVC in env);
  macro shape is code-read only.
- Mixed-mode TU linking still no diagnostic.
