# wasm unit 6 — host surface completion (2026-12-17)

Branch `xiaohuoche-wasm`. Unit 5 pushed `18ea39bb` (DM Muse 60018).

## Census 3 (after unit 6)

`tools/wasm_census.py ~/workspace/sci-corpus` (rosetta 968 + js 974 =
1942, interp oracle, stdout+rc compared):

| class | unit 5 | unit 6 |
|---|---|---|
| pass | 1880 (96.8%) | **1927 (99.2%)** |
| host_missing | 44 | **0** |
| wasm_trap | 4 | **0** |
| mismatch | 2 | 3 |
| build_fail | 8 | 8 |
| oracle_fail | 4 | 4 |

Remaining non-pass, none a wasm miscompile:

- build_fail 8: 2× native escape loud by design (117 rosetta+js),
  6 flatten/referee expected-rejects (205/226 import cycle,
  207/227 duplicate #def, 243 capability mismatch, 502 unresolved
  import).
- oracle_fail 4: 301/302 http client/server (rosetta+js) — interp
  oracle times out; wasm host still throws loud on net externs.
- mismatch 3: js support_hashmap_probe/support_hashset_probe (interp
  oracle panics rc 233, wasm prints ok output — oracle defect);
  js 973_math_surface (sa_math_random verdict line: oracle draw not
  always on the 53-bit grid, wasm Math.random is; nondeterministic
  oracle, not a miscompile).

## Host surface added (`tools/wasm_run.mjs`, interp stub semantics)

- fmt: sa_fmt_i64/u64/f64/f64_shortest/bool/bytes + buffer_data/len/free
  (handle map, bases 16/8/10, u64 unsigned).
- malloc/free/realloc/sa_mem_free/sa_mem_realloc/mmap/munmap/mprotect
  (hostAlloc-backed, realloc copies min(old,new)).
- fd_open/fd_read/fd_close, signal, sqlite3_prepare/step/finalize,
  dlopen/dlsym/dlclose (interp stub values).
- npm_totalmem/parallelism/isabs/iseq + ns variants (node os).
- ee_new/ee_on/ee_emit/ee_max_listeners, sa_js_make_callback/
  callback_poll/value_release, os_user_info/ui_username,
  hash_new/update/digest, buf_length.
- Threads/tasks, synchronous model mirroring interp: pthread_spawn,
  sa_task_spawn(+supervised)/join/detach/current/live_count/yield/
  sleep_ms/sleep_ns, sa_coop_run_main/take_result/finish. Entry is a
  table index; host calls back through the exported table.
- Channels: sa_chan_make/send/recv/len/cap/close/destroy/select
  (u64-pair queue, interp codes).
- Sync: mutex(+try_lock)/waitgroup/rwlock/once/destroy.
- Globals: sa_global_u64_add/set/set_once/get, bytes_set/get.
- Compress: sa_std_compress_supported/encode/decode/buffer_*
  (node zlib; fmt 1=gzip 2=zlib 3=deflate-raw, interp error codes).
- Multipart: parse/count/part_name/filename/content_type/header/body,
  builder new/add_field/add_file/boundary/content_type/finish,
  buffer_* (interp boundary/body shapes, write-out code 9 on cap).
- Math: sa_math_pow/random/frexp.

Emitter change: table + element sections now always emitted and the
table exported (`table`), so host callbacks work even when the
program itself has no call_indirect/vtable. test_wasm 17/17,
dune build -j2 rc=0.

## Missing / next

- net/http host surface (301/302; oracle itself times out).
- Call-returned pointer provenance in release; free-list split/coalesce.
- test_sci full rerun after unit 6: 474 passed / 0 failed / 0 skipped, rc=0.
