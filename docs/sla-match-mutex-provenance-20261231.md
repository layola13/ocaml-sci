# Match payload type provenance (epoch139)

## Root and repair

Before monomorphization, the async/sync transform rewrites real Mutex locks.
The parser desugars nested `Some((mutex, rows))` patterns into identity
matches that extract the tuple, then numeric field bindings. `rw_expr`
classified every ordinary match result as an unknown integer. The extracted
tuple therefore lost its field types; a borrowed Mutex field reached lower's
serial fallback instead of real lock rewriting. That fallback read the Rc
allocation base as the Vec payload, omitting the holder's sixteen-byte header.

Keep the declared payload type for Option, both Result alternatives, plain
and generic enums, and named variant fields. Keep result identity only for
payload-extraction matches (binder tails and trapping fallback); arbitrary
match alternatives do not manufacture provenance. Pattern environments are
arm-local. The existing future and try-lock guard paths remain intact.

This changes no SA backend, heap limits or release policy. Mutex locking,
payload addressing and unlocking use their existing async transform paths;
borrowed into_inner remains a loud error. Native scalar Mutex borrowing
works; native Vec.at still rejects, while compat retains its warnings.

## Related verification

- Sixteen new regressions plus sixteen adjacent cases: default and
  SLA_MOVE=0 each32/32; owner-container runtime32/32.
- Covers nested Option/Result/tuple, success and error payloads, plain/generic
  enums, named fields, shadows, early-return unlock, lock exclusion and
  successful reacquisition. The pressure case takes and validates64 rows
  of131072 f32 values (over32MiB cumulative buffers), with the heap unchanged.
- Rc cleanup after explicit into_inner returns the outer count to1, on both
  move modes. A separate direct borrowed-Mutex control without into_inner
  also leaves count2; automatic Mutex holder cleanup is an independent
  unresolved defect, not accepted or hidden by changing its expected count.
- Unchanged bob original80x60/spp16 fills-picture assertions pass for all
  three original shapes; no thread/denoise/size overrides. Final geometry
  and fresh PNG acceptance are recorded outside this source document.
- Large-render decoded oracle comparison is not exact: sphere/thin/wide
  MAE0.0339583333/0.0099305556/0.0161805556, respectively. No tolerance was
  substituted for equality; a repeated default-thread render is not pixel
  identical either. Fresh16x12/spp1/bloom0 cube/pocket differ from oracle by
  MAE0.0052083333/0.0104166667, while three emissive shapes match exactly.
  All five match freshly rerun epoch138 output using that same script; no
  new pixel regression. Historical epoch138 oracle artifacts do not replace
  fresh acceptance (the complete original scene settings must be preserved).

## Full unchanged sweep baseline

GHA52904086118 at2a56d7f completed with failure (before this repair): original
test-file shards19/55, corpus169/214 and decoded artifacts7/7. Two optional
test scripts are explicitly excluded. Artifacts are downloaded using `gh api`
zip bytes: `gh run download` in this environment sometimes returns success
without a local directory, so that output is not evidence of inspection.
Full compiler GHA52904085913 at the same commit completed successfully.
Remaining original failures include instance/pivot exit160, batch JSON,
Unicode bones crash, geometry assertions and timeouts. This repair does not
claim all bob tests pass; the next full sweep belongs in GHA.
