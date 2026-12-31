# Smart-pointer reference branch tails (epoch143)

## Root and repair

Unchanged bob's `unread` returns an `&Expr` from a borrowed `Stmt`
match. The `Rc<Expr>` payload binder aliases the owner's handle slot.
The branch lowered that binder to its handle value, but then called
`deref_pointer` on the original binding, returning the slot again.
`reads` interpreted an allocation pointer as an enum tag and exited229
with `non-exhaustive match`. Box has the same independent reproducer.

The compat reference-tail coercion now uses the already-lowered handle:
Rc/Arc skip their16-byte header; Box/RefCell already name the payload.
Explicit `&Rc<T>`/`&Arc<T>` value operands first load the handle slot.
RefCell's slot conversion follows the existing Box conversion. No second
evaluation, no clone/drop suppression, no bob/backend/heap changes.
Weak cannot dereference without upgrade and is now loudly rejected.
Native and wrong-pointee conversions remain rejected.

## Evidence

- Eighteen new + sixteen adjacent cases, default/move0 each34/34;
  owner-container runtime32/32; build, AST/YAML/diff checks pass.
- Rc/Arc/Box/RefCell borrowed enum payloads, direct parameters, explicit
  references, computed reference returns (exactly one evaluation), fields,
  inline alternative, native scalar control and negative gates.
-300-iteration Rc/Arc cleanup checks inside2/after1. Pressure160 rounds
  of131072 i32 Vec items (>80MiB cumulative8-byte slots) verifies contents
  and nested witness Rc inside2/after1 with the unchanged heap.
- Final unchanged bob cold build exit0, single9.43s concurrent observation,
  existing fsin fallback only; pivot/instances/SVG/version/material/render
  related original tests31/31. Six geometry scenes + decoded PNG7/7.
- Two-frame static GLB: epoch142229 -> epoch143exit0, valid GLB, artifact
  byte-identical to original-STD oracle and JSON parts exactly equal.
- Moving-frame GLB229 -> exit0/valid, JSON parts equal, but animation
  accessors/buffers differ: NOT full acceptance. Bound-film GLB229 -> exit0
  but JSON chunk invalid: NOT acceptance. Original Formats.test_glb now
  gets frame2 group error rather than229: still fails.
- Five fresh16x12 decoded PNGs unchanged from142; cube/pocket oracle
  MAE.005208/.010417 still failures; three emissive scenes exact.
- epoch141/142 compiler GHA independently completed/success; their bob
  unchanged sweeps completed/failure. Full143 suites run only in GHA.

## Remaining independent defects

Original batch frame collision and single PNG movies time out12s. Emitted
`some_frames` breaks out of a live Mutex guard without unlocking: next
frame cannot acquire. Investigate this generic early-edge cleanup next.
Explicitly borrowed RefCell parameter control still returns wrong content,
although the enum payload control passes; do not claim arbitrary RefCell
parameter dispatch repaired. General owned aggregate argument move
tracking, borrowed-enum String/Box extraction cleanup, automatic Mutex
holder cleanup, copy-tail/array leaks and read error paths remain open.
