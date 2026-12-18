# RESULT wasm unit 5 (xiaohuoche): corpus census + miscompile fixes

Date: 2026-12-17. Branch `xiaohuoche-wasm` (unit 4 head 3316b6b).
User released the sci corpus (demos+sa_std sparse clone at
~/workspace/sci-corpus) 17:48 CST; census run same evening.
Muse 59966 progress DM 59972.

## Census (tools/wasm_census.py, new)

rosetta 968 + js 974 = 1942 programs; oracle = interp
(`sa run`, SA_STD_PATH=<corpus>/sa_std), subject = build-wasm +
node tools/wasm_run.mjs; compare stdout bytes + rc. Classes:
pass / mismatch (silent wrong output) / wasm_trap / host_missing /
build_fail (loud) / oracle_fail (interp timeout).

- Census 1 (before fixes): pass 1628 (83.8%), wasm_trap 229,
  host_missing 43, mismatch 29, build_fail 8, oracle_fail 5.
- Census 2 (after fixes below): **pass 1880 (96.8%)**,
  host_missing 44, build_fail 8, oracle_fail 4, wasm_trap 4,
  mismatch 2. The 2 mismatch are js support_hash{map,set}_probe
  where the interp oracle itself panics (rc 233, empty stdout)
  while wasm prints the ok output — oracle defect, not wasm.
  build_fail: 2 native-escape (loud, by design) + 6 flatten/
  referee rejects (import cycle / duplicate #def / capability /
  unresolved import — expected-reject demos). oracle_fail:
  301/302 http client/server interp timeout (net surface).
  Remaining wasm_trap at census 2: 469/472 callback chain/f32,
  fixed after census 2 (see below), verified individually rc=0.

## Bugs found by census, fixed in lib/emit_wasm.ml

1. i64.store8/16/32 opcodes were the i32 variants
   (0x3a/0x3b/0x3c -> 0x3c/0x3d/0x3e): narrow stores were
   CompileError (04_loop/05_struct/...).
2. fcmp_le/gt opcodes swapped (f64.gt=0x64, f64.le=0x65):
   silent miscompile, 14 mismatch demos (410/545/...).
3. Borrow of a @const (`t = &VT` flattens to Borrow src=VT):
   emitted a read of the never-defined VT local (0), so every
   vtable-via-borrow call_indirect trapped on table[0].
   Now: src in const table and not a defined register ->
   emit const address (interp frame-then-const resolution).
   This was 225 of 229 traps.
4. call_indirect typing: params/results were all-i64; float
   params/results now typed from argument prims / inferred dst
   prim (carried sig, return/store/call-param/float-op usage,
   float-arg prim). 462 vtable f64 result etc.
5. bitcast: f32.reinterpret_i32 is 0xbe (was 0xbc
   i32.reinterpret_f32, CompileError); f32->int now
   i32.reinterpret_f32 + extend, float->float converts.

test_wasm 14 -> 17 (narrow store opcodes, borrow-const addr,
indirect f64 result type). dune build -j 2 rc=0.
Spot node checks rc=0: 334/402/403/410/456/462/469/472,
29_const_data, 190_base64_encode_simd.

Note: local OCaml/dune toolchain vanished mid-unit (environment
reset); reinstalled apt ocaml 4.14.1 / dune 3.14.0 under the
user's earlier release. test_sci full rerun pending unit 6.

## Missing / next

- host_missing 44: fd_*/signal/pthread/dlopen/sqlite stubs,
  npm_os/path/util, ee_*/hash_*/os_user_info handles,
  sa_task_*/sa_chan_*/sa_sync_*/sa_coop_*, sa_fmt_*,
  malloc/realloc/mmap/sa_mem_free, compress/multipart,
  sa_global_u64_*. Unit 6: implement in tools/wasm_run.mjs
  with interp stub semantics where deterministic.
- net/http host surface (301/302 oracle timeout; host throws).
- call-returned pointer provenance, free-list split/coalesce.
