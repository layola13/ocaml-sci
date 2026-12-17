# WASM unit 26 — size, second round (Muse via ack 61580)

Base `fa34d8fd` (unit25), census 1942/1942 all pass,
test_wasm 55/55. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. Size口径: examples 20 + corpus
every-8th sample 243 (same as wasm_bench/wasm_size_audit).

## 26a quantification — remote `2aa0b797`, DM 61595

`tools/wasm_size_audit.py` extended: import/export names and
per-name export bytes, globals, type entries (unused/duplicate
bytes), element entries, stub positions, a code decoder with
opcode histogram and adjacent-pattern census, and a
table-omission estimate.

Baseline: corpus sample total 144123B, median 574B, p90 930B,
max 3331B (81_kv_store), gzip median 422B; examples total
34874B, median 1403B, max 4080B. Composition: code 75.0%,
export 6.0%, import 4.2%, data 2.9%, type 2.6%, global 2.2%,
element 1.6%, table 0.8%, function 0.8%, memory 0.7%.
Types have no unused/duplicate bytes; locals grouping and
data merging have no headroom left (unit 20).

Headroom found:
- table+element+"table" export in modules with no
  call_indirect and no host-callback import: 209/243 corpus
  modules, 4691B (3.25%); examples 18/20, 383B (1.10%).
- adjacent local.set x; local.get x pairs: corpus 1354,
  examples 208 (local.tee saves 2B each).
- const+add+wrap before load/store: corpus 906, examples
  111 (memarg offset fold saves ~2B each).
- i64.const 0; i64.eq: corpus 168, examples 242
  (i64.eqz saves 2B each).

## 26b table/element omission — remote `8ad782ea`, DM 61599

`has_table` now requires a reachable call_indirect, a vtable
const, or a host-callback extern import (pthread_spawn,
sa_task_spawn(_supervised), sa_coop_run_main, sa_sync_once_do,
sa_http_server_serve_threaded — mirroring the host's callEntry
users in wasm_host_ext.mjs/wasm_net_host.mjs). Otherwise the
table section, element section and "table" export are not
emitted; the host already tolerates a missing table
(`?? null`). sa_js_make_callback does not enter through the
table host-side, so it is not a trigger.

Corpus sample 144123 -> 139014B (-5109B, -3.54%), median
574 -> 547B, p90 930 -> 908B, max 3331 -> 3237B. Examples
34874 -> 34455B (-419B), median 1403 -> 1380B.
test_wasm 57/57 (+2 table pins; six exact-length pins each
-23..24B, magic count still 3).

## 26c offset folding + tee/eqz peephole — this commit

- Non-negative load/store offsets fold into the memarg
  immediate instead of i64.const+i64.add before the wrap:
  emit_addr returns the memarg offset (negative/huge offsets
  keep the add), covering emit_load/emit_store, Atomic_rmw,
  the Ptr_add fused load/store, and the alloc/release
  helpers' load_i64_at/store_i64_at.
- `peephole_body` post-pass over each emitted function body
  (defined functions and the $alloc/$release helpers):
  local.set x; local.get x -> local.tee x, and
  i64.const 0; i64.eq -> i64.eqz (i64.ne -> eqz;eqz).
  Adjacency is in the decoded instruction stream, so a pair
  split by end/else never rewrites; unknown opcodes abort
  the rewrite for that body.

Corpus sample 139014 -> 129974B (-9040B this step; unit
total 144123 -> 129974B, -14149B, -9.8%), median
547 -> 519B, p90 908 -> 834B, max 3237 -> 3050B, gzip
median 422 -> 390B. Examples 34455 -> 32868B (-1587B;
unit total -2006B, -5.8%), median 1380 -> 1314B, max
4057 -> 3914B. Pattern census after: set_get 0,
const0_eq 0, addconst_wrap_mem 0.

## Verification

dune build -j2 rc0. test_wasm 57/57 (store opcode pins now
carry the folded memarg offsets \x3d\x01\x02 / \x3e\x02\x04;
borrow-copy pin is the tee form; six exact-length pins
-55..67B from helper offset folding + peephole, magic
count still 3). Census rerun 1942/1942 all pass (jobs 4,
3m37s), no regression.
