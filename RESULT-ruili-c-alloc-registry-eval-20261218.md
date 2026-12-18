# RESULT ruili-c allocation registry evaluation (2026-12-18)

Sub-cap over-read scope pricing for muse (registered in
RESULT-ruili-c-data-overread-20261218.md, carried through
funnel/recv segments). Read-only evaluation, no semantic
change, no code change.

Baseline: `ruili-c` head
`500a55daaadc89cac08bf78c84441e719e4019f4` (resweep4,
pushed), local `~/workspace/ocaml-sci`, OCaml
5.3.0/dune 3.25.0, no 25027, SAB / repo AGENTS.md /
emit_asm / interpreter untouched.

## What sub-cap means semantically

Interpreter `check_bounds` (lib/interp.ml) does not trap
on overshoot within a live block: it zero-grows the block
up to `max_block_bytes` (1 GiB, SA_MAX_BLOCK_BYTES
override). `bytes_of_ptr` (458 call sites) and
`mem_copy_in` (65) therefore succeed on a small buffer
with an oversized sub-cap length, reading zeros past the
allocation / growing it on write. The 1 GiB funnel caps
landed earlier align only the >1 GiB shape, where the
interpreter itself panics 101 or catch-alls to sentinel.
Sub-cap, generated C has no bounds table and reads/writes
raw heap.

Measured minimal probes (scratch
`~/workspace/ocaml-sci-tmp/alloc-reg-eval/`, sub-cap
length 1048576 on 3-8 byte buffers, interpreter vs
build-c + ASan/UBSan):

- `sa_sha256(&S, 1048576, &slot)`, S="abc": interpreter
  ok (digest over "abc"+zeros); C SEGV READ inside
  sa_cx_cr_sha256.
- direct `load p+4096`, p=alloc 8: interpreter ok
  (zero-grown, v=0); C heap-buffer-overflow READ 8.
- `sa_fs_file_read(h, buf, 1048576)`, buf=alloc 8,
  4096-byte file: interpreter ok status 0 (block grown);
  C heap-buffer-overflow WRITE 4096 in read, plain build
  aborts `malloc(): corrupted top size`.

So exposure is three classes, not one: (1) read funnels
(data/funnel segments' entry points), (2) write/recv/out
funnels, (3) instruction-level load/store/memcpy/memset.
A registry at funnels does not close (3).

## Registry mechanics pricing

Pointer sources in generated C:

- `alloc N` -> one codegen site, `calloc(1, N)`;
  release-free sites already computed by the existing
  alias/escape analysis. Register/unregister = 2 codegen
  sites. Cheap.
- `stack_alloc` -> SA_ALLOCA, function scope; unregister
  on every return path is the messy part. Option: do not
  register stack blocks (fallback below).
- `@const` -> static byte arrays; a static
  {ptr,size} table + range check covers them, emitted
  once per program.
- Core helper buffers returned via data/len arms (fmt,
  probe, multipart, http dup tables...): each table
  allocator/free pair would need register/unregister;
  tables already track lengths internally, so the data
  is at hand, but the sites are many (emit_c has 331
  malloc/calloc/realloc emit sites and 735 free emit
  sites total, most internal-only).
- Unknown pointers (host params, libc extern returns,
  unregistered helper buffers): no entry. Fallback must
  be current behaviour (no check), or legit host-pointer
  programs break. That leaves a documented hole.

Lookup shape: exact-base hash (open addressing,
ptr->size) is ~100-150 lines of generated C, one lookup
per funnel call, negligible against funnel work.
Interior pointers (base+off, common: ptr_add results
passed to funnels) miss an exact hash; closing that
needs interval lookup (sorted array + binary search with
insert/delete cost, or a radix/range tree) — the single
biggest complexity step. A header word before the
allocation does not help interior pointers (offset
unknown at lookup).

## Semantic alignment options

Read funnels: exact alignment is possible. On overshoot
(len > registered remaining), stage a zero-filled copy
of len bytes (memcpy avail + memset 0) and run the
funnel on the staging buffer; digest/parse results match
the interpreter bit for bit. Cost lands in the shared
snapshot funnels already carrying SA_CX_DATA_MAX guards
(100 guard mentions in emit_c.ml across ~60 funnels);
only funnels that read in place need the staging path,
copying funnels just change their copy source. No cost
when len fits (one hash lookup + compare).

Write/recv/out funnels: exact alignment is not possible
without moving the user's pointer (interpreter grows the
block in place; C realloc may relocate and the program
holds the old address). Options: (a) sentinel when
cap > registered remaining — safe, consistent with the
>1 GiB sentinel shape, but turns interpreter-success
into error and breaks programs that pass cap > alloc
while actual data fits; (b) clamp the write to remaining
and report the full count — safe, success-shaped, but
readback past the allocation diverges (interpreter sees
the grown data, C sees whatever was there); (c) clamp
and report clamped count — diverges in the count.
(a) is the honest safe side; (b) is closest observable
behaviour for programs that never read the slack back.

Instruction level: a check per load/store/memcpy is a
hash lookup per memory access plus codegen at every
site — performance and diff size both large, and
referee-verified programs only reach it via slack-layout
demos the interpreter deliberately tolerates. Recommend
registering as its own scope decision, not bundling.

## Recommended cuts

1. Registry core + alloc/@const registration + read
   funnels clamp-zero-fill staging (exact alignment,
   biggest exposed surface: every data-arm entry).
   Interior-pointer interval lookup decided in this cut:
   exact-base only first, interior falls back, measure
   how often probes/examples pass interior pointers.
2. Write/recv/out funnels sentinel-on-overshoot (option
   a), registered divergence vs interpreter growth.
3. Helper-buffer registration at table allocators, as
   tables are touched; unknown-pointer fallback stays
   documented.
4. Instruction-level: defer, separate ruling.

Perf: funnel-call hash lookup only; no per-byte or
per-access cost in cuts 1-3. Memory: one entry per live
registered allocation.

## Readings

- Probes: 3/3 interpreter ok, C+ASan fault as above.
- Full suite: first run 678 passed; 1 failed (failing
  name not captured in tail), second run 679 passed;
  0 failed; 0 skipped. No code change, so no new
  failing names by construction; count matches the
  resweep4 baseline (679 cases).
- No code change; RESULT-only commit.

## Residuals

- Sub-cap exposure remains until muse rules scope;
  this segment only prices it.
- SA_MAX_BLOCK_BYTES override programs already diverge
  at the 1 GiB cap (registered earlier), unchanged.
- Narrow-declaration truncation, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred, emit_asm
  divergences, json empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
