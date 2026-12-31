# Compat fixed-array Vec copies (epoch140)

## Root and generic repair

Homogeneous tuple values can use fixed-array layout in compat mode.
`array_copy` accepted a Vec element via `check_array_elem_ty` but emitted
no copy for it. A tuple returned by a match/if therefore lost both Vec
descriptors. In unchanged bob, the two instance-placement closure results
had the correct lengths inside the arm but became empty on extraction,
then the first copy bounds-panicked with exit160.

Copy the complete descriptors and use existing `deep_fixup` to clone each
buffer. This is the same layout and buffer-copy machinery as aggregate
fields; no business-name test, backend change, heap expansion or suppressed
release. Native arrays of Vec remain rejected.

## Verification

- Twelve new regressions plus sixteen adjacent cases: default and
  `SLA_MOVE=0` each28/28. Owner-container runtime32/32; build, AST/YAML
  and diff checks pass.
- Covers direct if/match, Option/Result payloads, same-scope shadow names,
  two closure calls, explicit arrays, struct fields, real scalar contents,
  native scalar/Vec controls and the native array-of-Vec rejection.
- Pressure validates600 pairs of8192-element i32 rows (over64MiB
  cumulative payloads) with the heap unchanged. Borrowed Holder Vecs keep
  Rc count2 while the owner lives and1 after scope exit for300 iterations;
  borrowing warnings remain.
- Final unchanged bob cold compile exit0, single8.85s observation under
  concurrent subset tests (not a benchmark), existing fsin fallback only.
- Original pivot10/10 and instance5/7; adjacent SVG4/4, version/help7/7,
  fills-picture and material-name2/2. Combined30tests,28pass,2errors:
  instance replacement/reused-name still SIGSEGV. No assertions changed.
- Fresh one/two/grid instance GLB and OBJ outputs are byte-identical to
  the original-STD oracle (six artifact pairs), including valid GLB
  geometry and node matrices. Two/grid GLB JSON summaries still report
  local rather than world bounds, unlike the oracle; OBJ JSON matches.
- Six further geometry scenes and decoded emissive PNG pass7/7 in
  `/mnt/e/projects/bob-models-20261230/epoch140`.
- Five fresh small PNG scenes equal epoch139 output: cube/pocket oracle
  MAE0.0052083333/0.0104166667, three emissive scenes exact. These two
  nonzero comparisons remain failures, not substituted tolerances.

## Independent remaining defects and full CI

An owned Rc Vec branch-tail control still returns count3 after scope exit;
the existing owned-array/copy-tail cleanup defects remain separate. Native
move-from-array tracking and nested array-of-Vec constant-stride support
also remain unproved; no false negative regression is registered.

Epoch139 full compiler GHA52906318759 was independently read as success.
Unchanged bob sweep52906318712 completed/failure: original test-file
shards20/55 (two optional files explicitly excluded), corpus169/214 and
artifacts7/7. Actual report zip bytes were inspected through `gh api` and
saved in `bob-sweep-139-gha-evidence`. Full epoch140 validation belongs in
GHA after this independent commit, not a local full sweep.
