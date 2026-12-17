# WASM unit 17 — extern import trimming (Muse 61069)

Base `d8d4edad` (unit16b), census 1942/1942 all pass,
test_wasm 36/36. Unit 16b DCE kept every extern import for index
stability; 963 still carried 75 imports (1855B import section).

## 17a quantification — remote `ceb0aea5`, DM 61080

Emitter gained an env-gated audit line (`SA_WASM_AUDIT=1`, one
stderr line: imports total vs reachable-from-DCE-roots, entry
bytes as emitted) and `tools/wasm_import_audit.py` (examples 20 +
corpus sample every 8th demo = 243, same set as wasm_bench size).

Corpus sample: imports 344, used 263, unused 81 (23.5% of
imports); unused entry bytes 1984B (0.98% of wasm bytes); only
6/243 modules carry any unused import, median unused/module 0.
Concentrated: js/963_stringbuf_mem_free 75 imports, 6 used,
1724B unused = 23.7% of its 7281B module; rosetta/81_kv_store
7 imports, 1 used, 120B unused. Examples: unused 7/254 imports,
201B across 6/20 modules (http/std_net/http2 host surfaces
declare more than each example calls).

## 17b trim

`compute_reachable` moved ahead of `build_layout`; layout now
filters the extern list to reachable imports before assigning
function indices. Every index consumer (direct call emission,
vtable const bytes, element segment offset/entries, export
section, table size) already went through the layout
`func_index`, so the remap is consistent by construction.
call_indirect type registration also restricted to reachable
functions (dead bodies emit stubs). Host side needed no change:
`tools/wasm_run.mjs` provides env via Proxy and throws on a
missing import at instantiation, so a trimmed module only ever
asks for imports it actually calls. Audit line now reports
pre-trim totals vs post-trim kept, so the audit tool doubles as
the before/after check. Three test_wasm host-surface checks
updated to the new contract (called extern present, uncalled
declared externs trimmed); +4 trim checks, test_wasm 40/40.

Size after: 963 7281 -> 5472B (-24.8%; 1724B import entries +
~85B now-unreferenced types), 81_kv_store 8888 -> 8767B;
corpus sample max 8888 -> 8767B, median unchanged 727B,
wasm/src median 1.03; examples median unchanged 2750B, the 6
affected examples shrink by exactly their unused entry bytes.

Verify: dune build -j2 rc0, test_wasm 40/40, census rerun
**1942/1942 pass** (jobs 4, 7m45s under load), per-case class
diff vs unit16 census zero movement, no regression.
