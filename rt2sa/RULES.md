# rt2sa shared rules (pinned 2027-01-01)

Chain: .rt -> [OCaml translator rt2sla] -> .sla (@rattle_compat;) -> OCaml SLA frontend (xiaomao-sla 37e8404, bin sla-frontend/_build/default/bin/main.exe, `build X.sla --dump-sa`) -> SA -> sart cc0653a (~/workspace/projects/sart-build/bin/sa-cold build-asm) -> as/ld -> binary.
No proof anywhere. Translator in OCaml only, no Python. Shell only chains.

Translator rules v1:
R1 prepend `@rattle_compat;` if absent.
R2 strip inner attributes `#![...]` lines.
R3 strip contract clauses: requires/ensures/decreases/invariant lines (count them).
R4 everything else verbatim; gaps are frontend errors, classified, never silently rewritten.

Error classes: SYNTAX / STD (missing std surface) / TRAIT-GENERIC / MACRO / CONTRACT / MODULE-IMPORT / TYPE / OTHER.
Each shard: real .rt snippet(s) in work/shardN/, run frontend build --dump-sa, record rc, first errors verbatim, class counts, whether sart compiles SA and runs, output vs expected.
Memory: builds are small; do not run dune/rattle heavy builds in parallel.
