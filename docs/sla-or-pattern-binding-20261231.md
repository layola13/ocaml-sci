# Or-pattern payload selection (epoch136)

## Generic repairs

- Extended or-patterns select each binder from the first matching alternative;
  they no longer extract from the first written variant unconditionally.
  Enum alternatives retain the match AST and source borrow provenance. Repeated
  variants remain ordered, the arm body stays shared, and inconsistent binder
  sets fail compilation.
- Direct borrowed enum parameters retain non-owning payload slots. Each nested
  match determines ownership from its own scrutinee, rather than inheriting an
  enclosing borrowed match's payload mode.
- Smart-pointer arguments deref-coerced from borrowed payload slots load the
  handle before addressing the pointee (Rc/Arc also skip their 16-byte header).
  Smart Vec indexing resolves the same dereferenced home as len/slice reads.

## Verification

- 14 new cases and 25 adjacent cases: default and `SLA_MOVE=0` each 39/39.
- Owner-container borrow runtime 32/32; dune build and diff check pass.
- Unchanged bob cold build exit0, one 9.27s observation, existing fsin fallback1.
- Original SVG 4/4, version/help 7/7, selected empty-render expectations 2/2.
- Plain cube, arithmetic cube, shorthand pocket, cut pocket, material sphere,
  and multi-part scene retain their actual content. Pocket faces14/volume22.
- Six model commands parse full successful JSON with nonempty watertight parts;
  twelve fresh GLB/OBJ artifacts pass decoded geometry validation.
  Evidence: `/mnt/e/projects/bob-models-20261230/commands-136.json` and
  `geometry-validation-136.json`.
- Script-only 16x12/spp1 cube/pocket/sphere all render valid PNGs. Decoded pixels
  still differ from the unchanged oracle: MAE18.203125/16.90625/38.611111.
  These are not pixel acceptance. Full bob corpus and larger render cases are
  not claimed complete; full compiler suites remain in GHA.

## Constraints

Bob and the SA backend are unchanged. No heap expansion, skipped releases,
business-name special cases, or relaxed safety gates. Native/compat isolation,
BorrowEscape/UseAfterMove rejection and existing downgrade warnings remain.
