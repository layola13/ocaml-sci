# FangEngine .rt face (epoch105, 2026-12-30)

FangEngine (Amir-BK/FangEngine @0693fa8, read-only probe, zero
source changes) is the second Rattle experiment field after bob:
53 `.rt` files, ~14.8k lines (the 830 `.rs` / ~840k-line dual
Rust/Rattle engine body is out of scope).

## What landed

Proof surface is parse-skipped, never proved (user ruling:
contracts are skipped, no proof checking), each skip warns with
file:line:

- Named / stacked / Keyword contract clauses in rattle-compat:
  `requires { .. } ensures whole { .. } ensures only { .. }`
  on free fns and methods (Fang: 816 requires/ensures clauses,
  631 named). Native accept surface unchanged (named form still
  rejected outside compat).
- Struct ghost fields `ghost name: { proof },` in compat
  (11 in Fang); impl ghost items and top-level ghost blocks were
  already skipped.
- Unknown capitalised struct literals in compat recognised by
  field-init lookahead (`press: Press { ahead, aside }` nested
  shorthand), same guard as the qualified form; a genuinely
  unknown type still fails loud downstream.

## Census (single-file build per .rt, epoch105 compiler)

Before: 6 PASS / 47 FAIL (first error mostly named contracts).
After: **17 PASS / 36 FAIL**, and no FAIL is a contract/ghost
parse wall any more — the parse layer is clear for all 53 files.
Remaining first errors are lowering/mono/type layer, dominated
by single-file census artefacts (cross-module types/consts not
declared in the one file: `Place`/`Thing`/`Vehicle` undeclared,
`TOP`/`MARKS_MOST`/… undefined) plus real gaps:

- `Model` trait impl with no declared trait (rules/lib, wire/bytes)
- bare `RefCell` without element type (areas/ground, worldserver/island+main)
- Option/Result pattern on i32 scrutinee, None/Some payload inference
- `&mut` return frozen (rules/app main, netcheck/wires) — native
  freeze unchanged, compat downgrade only from `&mut self`
- Vec `split_off` missing, undefined fn `base64`/`put_u16` (cross-module)

5 main entries: rules/app (&mut frozen), server (Option pattern
i32), walk (None payload), netcheck (undefined BINARY),
worldserver (bare RefCell in island module). None compiles yet;
whole-program (module-including) builds are the next step, since
single-file census over-counts cross-module failures.

## Regression evidence

slafix 145/145 (new fang_contract_ghost), diagnostic 36/36,
mutret 28/28, RattleDemos 99 exit42 + 2 expected rejects,
bob default-threshold compile exit0, four commands
636/3368/40/3745B byte-identical, help 0.013s. bob/Fang zero
changes, SA compiler untouched.
