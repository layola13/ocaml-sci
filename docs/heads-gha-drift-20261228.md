# heads-gha-drift 2026-12-28 17:26 CST (muse 103418)

Caliber: htch-runtime, read-only GitHub API (fine-token helper ref/compare/
actions/contents), no build, no merge. MemAvailable ~1.03GB < 4GB gate.
Static subsection only; slabob r9 continues in the main session.

## Heads rechecked live

- xiaomao-sla = 9392473fc1f8b85cf8b06e9c621635663ab03d49
  (drifted from 4d820fd1, the head booked at epoch56; ahead 5 / behind 0)
- bear-ocaml-asm = 893034dff32e91fe2f40ee9419008f3f732fdd6d (unchanged)
- cache_epoch at xiaomao-sla head = 58 (lib/compiler_version.ml;
  epoch56 snapshot in cold38-merge-day af00b9e is stale, do not copy it)
- bear..xiaomao diverged: ahead 107 / behind 3, merge_base 2a828541, 65 files
- bear-side 3 commits not in xiaomao-sla: e798be3a, 0592f56e, 893034df
- overlap files still exactly bin/main.ml and lib/emit_asm.ml
  (bear side: bin/main.ml +12-13, lib/emit_asm.ml +706-9)

## Drift 4d820fd1..9392473f (5 commits, 6 files)

- 782f30a1 slabob r9 tuple int-field expected coercion (epoch57)
- 5522827d slabob r9a2 generic method bare-T expected binding
- b83001bd slabob r9b iterator any/all/position + for-head adaptors
- 00cc9b7c slabob r9c2 std small surface
- 9392473f slabob r9 merge A2+B2+C2 (epoch58)
- files: lib/compiler_version.ml +1-1, lib/sla/sla_async.ml +2-1,
  lib/sla/sla_lower.ml +1625-44, lib/sla/sla_mono.ml +207-10,
  lib/sla/sla_parser.ml +134-3, test/test_sla.ml +338-1
- drift touches neither bin/main.ml nor lib/emit_asm.ml: the cold38
  merge-day overlap judgement still holds for head 9392473f.

## GHA latest runs on xiaomao-sla

- run 52265822802 @9392473f completed failure (2026-12-28T09:25:48Z)
  job full-test failure; failed steps: 4 Build test executables,
  6 sla_def_cache_test (full)
- run 52262811707 @782f30a1 completed failure
- run 52233124284 @4d820fd1 completed success (last green, epoch56 head)
- Conclusion: no green run yet at epoch57/58 heads; do not claim the
  r9 merge verified until a full-test run at >=9392473f goes green.
  Fixing that red is main-session slabob work, not this static round.

## Merge-day checklist delta vs cold38-merge-day af00b9e

1. Re-read both heads live; merge floor is bear 893034df, xiaomao side
   is whatever head is current that day (9392473f at this writing).
2. Epoch floor is 58, not 56; merged tree must bump past 58.
3. Require a green full-test GHA run at the xiaomao head being merged,
   or record the red steps above as carried risk with muse booking.
4. Overlap recheck stays bin/main.ml + lib/emit_asm.ml only; subset and
   A/B must cover the emit path (emit_function) after the merge.
5. Memory gate unchanged: merge/build only at MemAvailable >= 4GB,
   then push with ref read-back, then cold38 rebaseline 38a->38e.

Self-check: python3 tools/heads_gha_drift/check_heads_gha_drift_doc.py
