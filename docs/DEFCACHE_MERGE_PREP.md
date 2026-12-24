# defcache merge prep / default-enable ruling material

Branch `xiaomao-defcache-sla-20261224`, head at prep time `3ad9b2c`
(layer2b-68 envtag+lock, probe 687/0). Merge owner: muse. Not merged,
not scored by this prep.

## Gate
`tools/defcache_gate.sh` — build + full `sla_def_cache_test` probe +
`test_sla`, native only, no `--run-file`, 120s bound per step.

## Default-enable ruling inputs
- Default OFF: `SLA_DEFCACHE` unset/disabled keeps the whole-compile
  path; disabled path creates no lock/cache files (probe-covered,
  layer2b-68). Byte-unchanged vs pre-defcache frontend is the
  layer2b-16/36/38 evidence line (gate-off = whole original).
- Enabled equivalence: splice output byte-equal to whole compile over
  the probe corpus incl. 400-def successive-edit chain, @import
  fresh-byte-equal minting, impl-method edits; allocation-total
  sentinel guards silent mis-splice (layer2b-25/26), any doubt falls
  back to whole compile.
- Corruption fallback: forged/mismatched envtag, damaged prev-pair
  and entries refuse splice, whole-compile, then re-mint/heal
  (probe-covered).
- Lock timeout fallback: `.defcache.lock` flock whole transaction,
  50ms poll, `SLA_DEFCACHE_LOCK_TIMEOUT_MS` default 5000 (BEAR same
  value); timeout/unavailable = whole compile, no cache read/write.
- Envtag: build fingerprint + codegen switches digest; switch change
  rekeys/refuses, cache plumbing vars excluded by design.

## Recommendation
Merge behind default-OFF gate first; enable by default only after
BEAR-side batch lock + corruption-degradation e2e and the 3
cross-module .o semantic-equivalence samples land, plus a whole-
program (274-crate) acceptance run.

## Unproven
- BEAR batch lock / corruption e2e / 3 .o samples (BEAR owed).
- 274-crate whole-program acceptance; ococ whole-build wall clock.
- envtag switch list covers switches known in lib today; a future
  codegen switch must be added or it will not rekey.
- lockf is same-host POSIX; not NFS-safe proof.
