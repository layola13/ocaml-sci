# WASM unit 13 — build_fail 8 triage (Muse 60837)

Base `4f8968c1` (unit12), census 1929/1942, build_fail 8.
Composition: 2 native-escape (117_inline_assembly rosetta+js) +
6 expected-reject demos. Each subsection pushed and reported
to Muse.

## 13a 117_inline_assembly x2 — remote `ded2da2a`, DM 60863

`$call void asm sideeffect "", ""()$` is an empty-template native
escape. The interpreter and the asm backend both treat an empty
template as a no-op; the wasm emitter refused every Native —
a real inconsistency, wasm-side. Fix: `emit_wasm` mirrors the
empty-template check (no-op), non-empty inline asm still raises
Emit_error loudly. Both demos now print `7` rc0 under wasm,
byte-equal to oracle. `examples/native_empty.sa` added;
test_wasm 31 -> 34 (empty no-op / deterministic / non-empty loud).

## 13b 6 expected-reject demos — remote `ff54056c`, DM 60867

205_pkg_cyclic_dependency_reject, 207_pkg_multiple_versions_conflict,
226_mod_cyclic_import_detect, 227_mod_shadowing_prevention,
243_contract_sig_mismatch_link, 502_bare_crossdir_import_reject:
oracle rc1 and build-wasm fail with byte-identical front-end
errors (ForbiddenSyntax / DuplicateDef / CapabilityMismatch /
ImportResolutionFailed). Both-reject is correct behavior; the
census misclassified it build_fail. Fix `tools/wasm_census.py`:
build failure + oracle nonzero rc + byte-identical stderr
classifies pass (note "both reject, identical front-end error");
differing errors remain build_fail, so real defects are not masked.

## Census

Rerun (jobs 4, corpus ~/workspace/sci-corpus, 4m08s):
**1937/1942 pass, build_fail 0, oracle_fail 5, mismatch 0,
host_missing 0, wasm_trap 0.**

Differential vs unit12 (`/tmp/wasm_census12.jsonl`): exactly the
8 build_fail cases transition to pass, nothing else moves, no
regression. Remaining non-pass is oracle_fail only: http 301/302
in both suites (oracle itself times out; wasm side verified
loopback in unit7) plus js/963_stringbuf_mem_free oracle 6s
timeout under parallel load (single run rc0, 2.0s, output
1600/777 — flake, as in unit12).

dune build -j2 rc0; test_wasm 34/34.
