# Local aggregate reference rebinding (epoch142)

## Root and generic repair

Reference lets store an independent non-owning pointee pointer, but the
assignment path treated the normalised aggregate type as an owned value.
`let mut m = a; m = b` with `a/b: &Struct` deep-copied `b` into `a`.
In unchanged bob's GLB exporter, `m = copy.source.as_ref()` overwrote the
world-space part mesh with the local instance source. The GLB remained
correct, but the later JSON bounds were local instead of world-space.

For local aggregate borrow registers, a reference-valued assignment
rebinds the pointer rather than storing bytes into the former pointee.
Preserve independent aliases, by-value assignment and explicit dereference
writes. Rc/Arc `as_ref` static identity now matches its existing lowering;
the existing compat Ref<Box<T>> to Ref<T> coercion loads the handle slot
before rebinding. Recognise identical reference-valued if tails without
changing the global legacy aggregate/tuple type rules. Direct borrow
creation/reassignment checks stay; identifier aliases inherit their
source borrow origin/group. No backend/heap/bob changes, no dropped release.

## Acceptance

- Fifteen new plus seventeen adjacent cases: default and `SLA_MOVE=0`
  each32/32; owner-container runtime32/32; build, AST/YAML/diff pass.
- Native/compat direct and Vec-held struct references, enum, alias,
  branch/loop, explicit borrow, Rc/Arc<Box> coercion; owned and deref-write
  controls. Rc-owned struct references300 iterations keep inside2/after1.
- Native BorrowConflict negatives remain loud; computed-borrow readonly,
  mixed and native mutable-branch gates unchanged.
- Final unchanged bob cold compile exit0, single9.44s observation under
  concurrent subset work, existing fsin fallback only.
- Original pivot10/10, instance7/7, SVG4/4, version/help7/7 and three
  fills-picture/material-name/picture-that-shines tests:31/31.
- Ordinary replacement, instance replacement, reused names, two-copy
  and grid scenes: all ten GLB/OBJ artifact pairs byte-identical to the
  original-STD oracle, valid GLB, all JSON parts/bounds exactly equal.
  This closes the independently recorded local-vs-world GLB JSON defect.
- Six other geometry scenes and decoded emissive PNG7/7 in
  `/mnt/e/projects/bob-models-20261230/epoch142`.
- Five fresh small decoded PNGs equal epoch141. Cube/pocket oracle
  MAE0.0052083333/0.0104166667 remain failures, three emissive scenes exact.

## Scope and remaining gaps

Do not claim arbitrary computed reference provenance or all smart-pointer
local borrowing/conditional replacement is repaired. External controls
from epoch141 remain independently unresolved. Automatic Mutex and owned
copy-tail/array leaks, original batch/Unicode/geometry/timeouts and nonexact
PNG acceptance remain open. Full compiler and unchanged bob sweeps run in
GHA after the independent commit, not locally.
