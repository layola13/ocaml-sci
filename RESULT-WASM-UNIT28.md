# WASM unit 28 — size, third round (Muse DM 61764)

Base `f6533ad0` (unit27), census 1942/1942 all pass,
test_wasm 60/60. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. Size口径: examples 20 + corpus
every-8th sample 243 (same as wasm_bench/wasm_size_audit).

## 28a quantification — remote `1c61b60a`, DM 61802

`tools/wasm_size_audit.py` extended: unused/set-only locals
(per-function reference sets vs declared), const value census,
adjacent-pattern census (const0;set, const;add, get;eqz,
eqz;branch, cmp;extend, eqz;eqz, eqz;extend), local-index
width, dead-stub bytes, import module-name / export name bytes.

Baseline (unit27 perf fast paths cost some size): corpus
sample total 134633B, median 531B, p90 895B, max 3095B,
gzip median 394B; examples total 30867B, median 1249B.
Composition: code 77.0%, export 5.2%, import 4.5%, data
3.1%, type 2.8%, global 2.3%.

Headroom found:
- unused locals 1568/4515 declared (35%; examples
  586/1521): forwarded/dead-eliminated registers, the pc
  local in dispatch-free bodies, unused aux scratch.
- heap magic const 416 sites x 11B (i64const_big_bytes
  4675 is nearly all magic): a 32-bit tag saves 5B/site.
- dead-function stubs 88 x 5B = 440B, concentrated in
  81_kv_store (60) and 963 (26).
- export names memory/heap/main cost 23B/module and the
  import module name "env" 4B/import: 1-char names would
  save ~3200B on the sample, but that is a host-contract
  change; not done here, recorded for a ruling.
- eqz;eqz 678 and eqz;extend 136 have no single-opcode
  form; extend;eqz occurs once. const0;set 433 is mostly
  semantic re-initialization (alloc dst/prev, source
  assigns), not droppable zero-init.

## 28b dead defined-function elimination — remote `3680a516`, DM 61810

`build_layout` filters defined functions to the reachable
set before assigning indices, exactly like the unit-17
extern trim: direct calls, vtable const bytes, the element
segment and exports all remap through `func_index`, and
vtable slots are roots so no vtable byte names a dropped
function. The unit-16 4-byte unreachable stub and
`emit_stub` are gone; dead-only types drop out too.

Corpus sample 134633 -> 134161B (-472), max 3095 ->
2771B (81_kv_store), 963 2068 -> 1930B; examples have no
dead functions, unchanged. test_wasm 61/61 (+1 pin: source
with a dead function is byte-equal to the same source
without it).

## 28c local compaction — remote `e4b60b79`, DM 61823

The `peephole_body` post-pass now also compacts locals
(defined functions and the $alloc/$release helpers alike):
unreferenced non-param locals drop out of the declaration
and the rest renumber; set-only locals rewrite
`local.set` -> `drop`; get-only i32/i64 locals are the
zero-init constant, so `local.get` -> `const 0`. Param
indices never move; unknown opcodes abort the pass for
that body and return it unchanged.

Corpus sample 134161 -> 132692B (-1469), median 531 ->
521B, max 2771 -> 2748B; examples 30867 -> 30785B.
Audit unused_locals/setonly both reach 0; locals_decl
3409 -> 1877B. test_wasm 62/62 (+1 pin: set-only register
byte-equal to explicit discard; seven exact-length pins
-2..5B each, magic counts unchanged).

## 28d 32-bit heap magic — remote `20cf6cbc`, DM 61824

`heap_magic` 0x5a17f00d12345678 (sleb 10B) -> 0x5a17f00d
(5B). The tag only distinguishes a live block header from
freed/stale/interior pointers alongside the range/size/
alignment validation in emit_release; freeing overwrites
it with the free-list link, so double-release detection
does not depend on tag width.

Corpus sample 132692 -> 130612B (-2080 = 416 sites x 5B
exactly), median 521 -> 514B, p90 895 -> 869B, max
2748 -> 2728B, gzip median 394 -> 378B; examples
30785 -> 30515B (-270). Unit total: corpus sample
134633 -> 130612B (-4021B, -3.0%), examples -352B
(-1.1%). test_wasm 62/62 (length pins -20B each).

## Verification

dune build -j2 rc0, test_wasm 62/62. Census rerun:
1942/1942 all pass (build_fail/oracle_fail/mismatch/
host_missing/wasm_trap all 0), no regression.

Remaining size headroom: export/import name shortening
(~3200B on the sample, host-contract change, needs a
ruling); code is still 77% with local.get (11728) and
i64.const (6571) the top opcodes — further wins need
value-model changes (i32 narrowing, memory64 to drop
i32.wrap_i64 before loads/stores), not encoding tweaks.
