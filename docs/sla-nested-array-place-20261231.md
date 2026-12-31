# Nested array place homes (epoch137)

## Root and repair

`grid.cells[i][j]` resolved the first index as an aggregate value read,
copying its row into a zero-initialised temporary. Writes, mutable borrows,
field writes and mutating method receivers then changed the temporary.
Resolve each field/index/dereference through the original place instead;
finish each intermediate bounds branch before descending. Value reads keep
their existing snapshot/read-zero semantics. Both outer and inner write
misses still panic87 (native status215).

## Evidence

- Twelve new cases plus thirteen adjacent cases: default and `SLA_MOVE=0`
  each 25/25. Native one-dimensional method receivers remain valid; native
  nested-array rejection, const rejection and UseAfterMove remain loud.
- Owner-container borrow runtime 32/32; build and diff check pass.
- Same-source diagnostic `render::meet` gives mask15/u0.2/v0.2/t1 on both
  compilers. Before repair `Bvh::widen` bounds stayed zero and leaf returned0;
  afterwards bounds match the original-STD `--unproved` oracle and leaf33/hit1.
  Diagnostic files are outside unchanged bob and are not acceptance sources.
- Unchanged bob: original SVG4/4 and version/help7/7. Script-only16x12/spp1
  cube and pocket PNGs now decode **identically** to oracle (MAE0, previously
  18.203125/16.90625). Sphere still all-black (MAE38.611111); not accepted.
- Six model commands and twelve fresh GLB/OBJ geometry checks are recorded
  in `/mnt/e/projects/bob-models-20261230/commands-137.json` and
  `geometry-validation-137.json`.

## Remaining defects

Original80x60/spp16 fills-picture cases were independently rechecked on
epoch136 and all three still exited160. Sphere pixels and full bob corpus
remain unfinished. A separate owned nested-array construction/copy cleanup
probe leaks Rc retains even without any write (`array-pressure-base-137`);
this is not repaired or hidden by this place-home change. The pressure
regression here checks 300 iterations with an adjacent Rc owner, count2
inside the scope and count1 after cleanup. No SA/heap/release suppression,
business special case or bob-source edit.
