# WASM unit 16 — size/perf bench + DCE (Muse 60980, 61002, 61010)

Base `0154fa21` (unit15), census 1942/1942 all pass,
test_wasm 34/34. Tool: `tools/wasm_bench.py` (in repo).
Machine: 4-core x86_64, node v24.22.1, ocaml 4.14.1/dune 3.14.0.
Perf = process wall, median of 7 after 1 warmup; net = median
minus own-runtime hello baseline. Network examples are in the
size set, excluded from perf (peer-dependent).

## 16a bench data — remote `582c935f`, DM 61009

Size, examples (20) + corpus sample every 8th demo (243):
corpus wasm median 727B, p90 1299B, gzip median 462B,
wasm/src median 1.05; examples median 2750B, gzip median 933B.
Anomalies: rosetta/81_kv_store 42497B (src 878B, 48.4x),
js/963_stringbuf_mem_free 20831B (14.3x),
examples/release_provenance 17102B (2.78x, own unrolled
checks, gzip 2098B).

Perf baselines: `node -e ''` 82.7ms, node host hello.wasm
107.2ms, `sa run hello.sa` 17.0ms, `sa build-wasm hello.sa`
16.9ms. Examples as-is: wasm/interp ~6x, entirely node
startup. Synthetic compute (stdout/rc cross-checked both
sides): fib26 net wasm 4.9ms vs interp 912ms (187x),
loop_sum 2M net 7.3 vs 3326 (458x), alloc_churn 50k net
3.2 vs 165 (52x), mem_scan 2MiB net 27.2 vs 5032 (185x).
Compute wasm is 50-460x interp; short programs lose to
~90ms node startup. (16b rerun under load: baselines ~2x,
ratios same order.)

## 16b DCE

Quantification first: 81_kv_store defines 72 functions, code
section 39718B of 42497B; only 2 were unreachable under
conservative roots because sa_std marks its whole library
surface `@export` (65 of 72) and Exported was a root.
963: 33 defined, 0 dead, code 18047B of 20831B, plus 75
extern imports (1855B import section).

Fix in `lib/emit_wasm.ml`: reachability from roots main +
Test_func/Ffi_wrapper/Gpu + every @const vtable slot (the
sanctioned function-index materialization for
call_indirect/spawn/coop); edges direct Call +
call_indirect carried_sig. Exported functions are roots
only when the module has no main (library module); in a
program module sa_std @export is a link-time symbol, not a
host entry. Unreachable defined functions keep their index
(table/vtable bytes unchanged) and emit a 4-byte
unreachable stub; dead export entries are dropped. Extern
imports are kept even when unreachable, for index
stability (963's 75 imports remain; host Proxy already
tolerates/provides them).

Size after: 81_kv_store 42497 -> 8888B (-79%, gzip
11316 -> 2769), 963 20831 -> 7281B (-65%, gzip
6939 -> 2513); corpus sample max 42497 -> 8888B, median
unchanged 727B (most demos import no library), wasm/src
median 1.05 -> 1.03, max ratio 48.4 -> 10.12. Examples
unchanged (no dead library surface).
release_provenance unchanged 17102B (reachable own code).

Verify: dune build -j2 rc0, test_wasm 36/36 (34 + 2 DCE:
dead alloc body stubbed, deterministic), census rerun
**1942/1942 pass**, all failure classes 0, no regression.
Note: dune/ocaml vanished from PATH mid-unit again
(environment reset); restored from cached apt debs
(ocaml 4.14.1, dune 3.14.0) before final build/census.
