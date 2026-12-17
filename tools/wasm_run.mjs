#!/usr/bin/env node
// Run an ocaml-sci build-wasm module under Node.
// Host contract (docs/WASM.md): imports from "env", memory exported as
// "memory", pointers/i64 values cross the boundary as BigInt, f64 as
// Number. Fallible exports return [status, payload]; exit code is the
// status when non-zero, else the payload (interp/asm convention).
// Usage: node tools/wasm_run.mjs prog.wasm [exportName]
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
// Unit 18 startup: net host (4754 lines, ~13ms parse), zlib and os
// load lazily on first use; a hello-class program pays none of it.
// require(esm) loads the .mjs net host synchronously at first net
// call, which is the only point the wasm side can observe it.
const require = createRequire(import.meta.url);
let zlib = null, osMod = null;
const Z = () => (zlib ??= require("node:zlib"));
const OS = () => (osMod ??= require("node:os"));

const path = process.argv[2];
let entry = "main";
let progArgs = [];
{
  const rest = process.argv.slice(3);
  const dd = rest.indexOf("--");
  if (dd >= 0) {
    if (dd > 0) entry = rest[0];
    progArgs = rest.slice(dd + 1);
  } else if (rest.length > 0) entry = rest[0];
}
if (!path) {
  console.error("usage: wasm_run.mjs prog.wasm [exportName]");
  process.exit(2);
}
const bytes = readFileSync(path);
let memory = null;
let heapGlobal = null;
let table = null;
// Host-side allocation for argv strings / fs buffers: grow memory,
// write at the old end, then bump the exported heap global past the
// region so program alloc never overwrites it. Leaked on free.
const hostAlloc = (buf) => {
  const oldPages = memory.buffer.byteLength / 65536;
  const needPages = Math.max(1, Math.ceil((buf.length + 16) / 65536));
  memory.grow(needPages);
  const ptr = oldPages * 65536 + 16;
  new Uint8Array(memory.buffer).set(buf, ptr);
  const end = BigInt(ptr + buf.length + 16) & ~15n;
  if (heapGlobal && heapGlobal.value < end) heapGlobal.value = end;
  return BigInt(ptr);
};
let argvPtrs = null;
const buildArgv = () => {
  if (argvPtrs) return argvPtrs;
  argvPtrs = [path, ...progArgs].map((a) =>
    hostAlloc(Buffer.concat([Buffer.from(a, "utf8"), Buffer.from([0])])));
  return argvPtrs;
};
const fsBuffers = new Map(); // ptr(BigInt) -> length
const fsErr = (e) =>
  e.code === "ENOENT" ? 3n : e.code === "EACCES" || e.code === "EPERM" ? 4n
  : e.code === "EINVAL" ? 1n : e.code === "EBADF" ? 2n
  : e.code === "ENOMEM" ? 5n : 6n;
const memBytes = (ptr, len) =>
  Buffer.from(new Uint8Array(memory.buffer, Number(ptr), Number(len)));
const memStr = (ptr, len) => memBytes(ptr, len).toString("utf8");
const sleepMs = (ms) => {
  if (ms > 0) Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
  return 0n;
};

// ---- unit 6 host surface (interp stub semantics) ----
let nextHandle = 1;
const handles = new Map();      // id -> string (fmt/hash/ui/mp buffers)
const allocSizes = new Map();   // ptr(BigInt) -> length
const chans = new Map();        // id -> {q:[], cap, closed}
const mutexes = new Map(), waitgroups = new Map(), rwlocks = new Map(),
      onces = new Map(), eeListeners = new Map(), cbHandles = new Map(),
      globalsU64 = new Map(), globalsBytes = new Map(),
      mpParsed = new Map(), mpBuilders = new Map(), tasksDone = new Set();
let cbQueue = [];
let mpBndCounter = 0;
const storeU64 = (ptr, v) =>
  new DataView(memory.buffer).setBigUint64(Number(ptr), BigInt(v), true);
const storeU32 = (ptr, v) =>
  new DataView(memory.buffer).setUint32(Number(ptr), Number(v) >>> 0, true);
const loadU64 = (ptr) =>
  new DataView(memory.buffer).getBigUint64(Number(ptr), true);
const loadU32 = (ptr) =>
  new DataView(memory.buffer).getUint32(Number(ptr), true);
const writeOut = (value, out, cap, lenPtr) => {
  const buf = Buffer.isBuffer(value) ? value : Buffer.from(value, "utf8");
  storeU64(lenPtr, BigInt(buf.length));
  if (Number(cap) < buf.length) return 9n;
  if (buf.length) new Uint8Array(memory.buffer).set(buf, Number(out));
  return 0n;
};
const callEntry = (idx, ...args) => {
  const fn = table?.get(Number(idx));
  if (typeof fn !== "function") return null;
  return fn(...args);
};
const fmtHandle = (text) => {
  const h = nextHandle++;
  handles.set(h, text);
  return BigInt(h);
};
const hostMalloc = (n) => {
  const len = Math.max(0, Number(n));
  const p = hostAlloc(Buffer.alloc(len));
  allocSizes.set(p, len);
  return p;
};
const modstate = new Map();
const envTarget = {
    sa_print_bytes(ptr, len) { process.stdout.write(memBytes(ptr, len)); },
    sys_print(ptr, len) { process.stdout.write(memBytes(ptr, len)); },
    sa_std_println(ptr, len) {
      process.stdout.write(memBytes(ptr, len));
      process.stdout.write("\n");
      return 0n;
    },
    sa_time_unix_s: () => BigInt(Math.floor(Date.now() / 1000)),
    sa_time_unix_ms: () => BigInt(Date.now()),
    sa_time_unix_ns: () => BigInt(Date.now()) * 1000000n,
    sa_time_instant_ns: () => process.hrtime.bigint(),
    sa_time_sleep_ms: (ms) => sleepMs(Number(ms)),
    sa_time_sleep_ns: (ns) => sleepMs(Number(ns) / 1e6),
    sa_env_has(ptr, len) {
      const key = memStr(ptr, len);
      if (key === "" || key.includes("\0") || key.includes("=")) return 1n;
      return key in process.env ? 0n : 3n;
    },
    sa_env_set_var(kptr, klen, vptr, vlen) {
      const key = memStr(kptr, klen);
      if (key === "" || key.includes("\0") || key.includes("=")) return 1n;
      process.env[key] = memStr(vptr, vlen);
      return 0n;
    },
    sa_env_remove_var(ptr, len) {
      const key = memStr(ptr, len);
      if (key === "" || key.includes("\0") || key.includes("=")) return 1n;
      delete process.env[key];
      return 0n;
    },
    sa_modstate_get_u64: (k) => modstate.get(k) ?? 0n,
    sa_modstate_set_u64(k, v) { modstate.set(k, v); return 0n; },
    sa_math_floor: Math.floor, sa_math_ceil: Math.ceil,
    sa_math_sqrt: Math.sqrt, sa_math_sin: Math.sin, sa_math_cos: Math.cos,
    sa_math_tan: Math.tan, sa_math_asin: Math.asin, sa_math_acos: Math.acos,
    sa_math_atan: Math.atan, sa_math_atan2: Math.atan2,
    sa_math_hypot: Math.hypot, sa_math_sinh: Math.sinh,
    sa_math_cosh: Math.cosh, sa_math_tanh: Math.tanh, sa_math_exp: Math.exp,
    sa_math_log: Math.log, sa_math_log10: Math.log10, sa_math_log2: Math.log2,
    sa_math_expm1: Math.expm1, sa_math_log1p: Math.log1p,
    // argv (interp sys_argc/sys_argv; argv[0] is the wasm path,
    // extra args after -- ; strings NUL-terminated)
    sys_argc: () => BigInt(buildArgv().length),
    sys_argv: (i) => buildArgv()[Number(i)] ?? 0n,
    // fs scalar subset (interp codes; read returns fallible
    // [status, handle], handle = data ptr in wasm memory)
    sa_fs_read_file(ptr, len, maxb) {
      try {
        const data = readFileSync(memStr(ptr, len));
        if (data.length > Number(maxb)) return [6n, 0n];
        const p = hostAlloc(data);
        fsBuffers.set(p, data.length);
        return [0n, p];
      } catch (e) { return [fsErr(e), 0n]; }
    },
    sa_fs_read_to_string(ptr, len, maxb) {
      try {
        const data = readFileSync(memStr(ptr, len));
        if (data.length > Number(maxb)) return [6n, 0n];
        new TextDecoder("utf-8", { fatal: true }).decode(data);
        const p = hostAlloc(data);
        fsBuffers.set(p, data.length);
        return [0n, p];
      } catch (e) { return [e instanceof TypeError ? 1n : fsErr(e), 0n]; }
    },
    sa_fs_read_buffer_data(h) {
      if (fsBuffers.has(h)) return h;
      const v = handles.get(Number(h));
      return v === undefined ? 0n
        : hostAlloc(Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8"));
    },
    sa_fs_read_buffer_len(h) {
      if (fsBuffers.has(h)) return BigInt(fsBuffers.get(h));
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0
        : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
    },
    sa_fs_read_buffer_free(h) {
      fsBuffers.delete(h);
      handles.delete(Number(h));
      return 0n;
    },
    sa_fs_write_file(ptr, len, dptr, dlen) {
      try {
        writeFileSync(memStr(ptr, len), memBytes(dptr, dlen));
        return 0n;
      } catch (e) { return fsErr(e); }
    },
    // math extras
    sa_math_pow: Math.pow,
    sa_math_random: () => Math.random(),
    sa_math_frexp(x, outExp) {
      if (x === 0) { storeU32(outExp, 0); return x; }
      const e = Math.floor(Math.log2(Math.abs(x))) + 1;
      storeU32(outExp, e);
      return x / 2 ** e;
    },
    // fmt family (interp fmt_new handles)
    sa_fmt_i64(v, base) {
      return fmtHandle(base === 16n ? v.toString(16)
        : base === 8n ? v.toString(8) : v.toString(10));
    },
    sa_fmt_u64(v, base) {
      const u = BigInt.asUintN(64, v);
      return fmtHandle(base === 16n ? u.toString(16) : u.toString(10));
    },
    sa_fmt_f64(v, prec) { return fmtHandle(v.toFixed(Number(prec ?? 6n))); },
    sa_fmt_f64_shortest: (v) => fmtHandle(String(v)),
    sa_fmt_bool: (v) => fmtHandle(v !== 0n ? "true" : "false"),
    sa_fmt_bytes(ptr, len) {
      const h = nextHandle++;
      handles.set(h, memBytes(ptr, len));
      return BigInt(h);
    },
    sa_fmt_buffer_data(h) {
      const v = handles.get(Number(h));
      return v === undefined ? 0n
        : hostAlloc(Buffer.isBuffer(v) ? v : Buffer.from(v, "utf8"));
    },
    sa_fmt_buffer_len(h) {
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0
        : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
    },
    sa_fmt_buffer_free(h) { handles.delete(Number(h)); return 0n; },
    // malloc family (hostAlloc-backed, leaked on free)
    malloc: (n) => hostMalloc(n),
    free() {},
    sa_mem_free() {},
    realloc(ptr, n) {
      const p = hostMalloc(n);
      const old = allocSizes.get(ptr) ?? 0;
      const copy = Math.min(old, Number(n));
      if (copy > 0 && ptr !== 0n)
        new Uint8Array(memory.buffer).set(
          memBytes(ptr, copy), Number(p));
      return p;
    },
    sa_mem_realloc(ptr, n) { return env.realloc(ptr, n); },
    mmap(_addr, n) { return Number(n) < 0 ? 0n : hostMalloc(n); },
    munmap: () => 0n,
    mprotect: () => 0n,
    // fd / signal / sqlite / dl stubs (interp values)
    fd_open: () => 3n,
    fd_read: () => 3n,
    fd_close: () => 0n,
    signal: (sig) => sig,
    sqlite3_prepare: () => 0n,
    sqlite3_step: () => 1n,
    sqlite3_finalize: () => 0n,
    dlopen: () => hostMalloc(8),
    dlsym: () => hostMalloc(8),
    dlclose: () => 0n,
    // npm os/path/util (interp semantics)
    npm_totalmem: () => BigInt(OS().totalmem()),
    npm_parallelism: () => BigInt(OS().availableParallelism()),
    npm_isabs(ptr, len) {
      return len > 0n && memBytes(ptr, 1)[0] === 0x2f ? 1n : 0n;
    },
    npm_ns_isabs(ptr, len) { return env.npm_isabs(ptr, len); },
    npm_iseq(ap, alen, bp, blen) {
      return alen === blen && memBytes(ap, alen).equals(memBytes(bp, blen))
        ? 1n : 0n;
    },
    npm_ns_iseq(ap, alen, bp, blen) { return env.npm_iseq(ap, alen, bp, blen); },
    // event emitter + js callbacks (interp handles)
    ee_new() {
      const h = nextHandle++;
      handles.set(h, "");
      eeListeners.set(h, []);
      return BigInt(h);
    },
    ee_max_listeners: () => 10n,
    ee_on(self, evPtr, evLen, cb) {
      const ev = memStr(evPtr, evLen);
      const cur = eeListeners.get(Number(self)) ?? [];
      cur.push([ev, Number(cb)]);
      eeListeners.set(Number(self), cur);
      return self;
    },
    ee_emit(self, evPtr, evLen, arg) {
      const ev = memStr(evPtr, evLen);
      let fired = 0;
      for (const [name, cb] of eeListeners.get(Number(self)) ?? []) {
        if (name === ev && cbHandles.has(cb)) {
          cbQueue.push([cbHandles.get(cb), arg]);
          fired++;
        }
      }
      return BigInt(fired);
    },
    sa_js_make_callback(fnIdx) {
      const h = nextHandle++;
      cbHandles.set(h, fnIdx);
      return BigInt(h);
    },
    sa_js_callback_poll(outFn, outHas, outArg) {
      if (!cbQueue.length) return 0n;
      const [fnIdx, arg] = cbQueue.shift();
      storeU64(outFn, fnIdx);
      storeU64(outHas, 1n);
      new DataView(memory.buffer).setFloat64(Number(outArg), arg, true);
      return 1n;
    },
    sa_js_value_release(h) {
      handles.delete(Number(h));
      eeListeners.delete(Number(h));
      cbHandles.delete(Number(h));
      return 0n;
    },
    os_user_info() {
      const h = nextHandle++;
      let uname = "user";
      try { uname = OS().userInfo().username || "user"; } catch {}
      handles.set(h, uname);
      return BigInt(h);
    },
    ui_username(self, buf, cap, lenPtr) {
      const uname = handles.get(Number(self)) ?? "user";
      storeU64(lenPtr, BigInt(Buffer.byteLength(uname)));
      if (Number(cap) < Buffer.byteLength(uname)) return 1n;
      new Uint8Array(memory.buffer).set(Buffer.from(uname), Number(buf));
      return 0n;
    },
    hash_new() {
      const h = nextHandle++;
      handles.set(h, Buffer.alloc(0));
      return BigInt(h);
    },
    hash_update(self, ptr, len) {
      const cur = handles.get(Number(self)) ?? Buffer.alloc(0);
      const h = nextHandle++;
      handles.set(h, Buffer.concat(
        [Buffer.isBuffer(cur) ? cur : Buffer.from(cur), memBytes(ptr, len)]));
      return BigInt(h);
    },
    hash_digest() {
      const h = nextHandle++;
      handles.set(h, Buffer.alloc(32));
      return BigInt(h);
    },
    buf_length(self) {
      const v = handles.get(Number(self));
      return BigInt(v === undefined ? 0
        : Buffer.isBuffer(v) ? v.length : Buffer.byteLength(v));
    },
    // threads/tasks: synchronous model, entry = table index
    pthread_spawn(entry, arg) {
      callEntry(entry, arg);
      return BigInt(nextHandle++);
    },
    sa_pthread_join: () => 0n,
    pthread_drop() {},
    sa_task_spawn(entry, arg, outp) {
      const h = nextHandle++;
      storeU64(outp, BigInt(h));
      if (callEntry(entry, arg) === null) return 2n;
      tasksDone.add(h);
      return 0n;
    },
    sa_task_spawn_supervised(entry, arg, _a, _b, outp) {
      return env.sa_task_spawn(entry, arg, outp);
    },
    sa_task_join: () => 0n,
    sa_task_detach(h) {
      if (tasksDone.has(Number(h))) { tasksDone.delete(Number(h)); return 0n; }
      return 2n;
    },
    sa_task_current(outp) { storeU64(outp, 0n); return 0n; },
    sa_task_live_count(outp) { storeU64(outp, 0n); return 0n; },
    sa_task_deadlock_guard_arm: () => 0n,
    sa_task_trap_info: () => 2n,
    sa_task_yield: () => 0n,
    sa_task_sleep_ms(ms) {
      if (BigInt.asUintN(64, ms) > 18446744073709n) return 1n;
      return sleepMs(Number(ms));
    },
    sa_task_sleep_ns(ns) { return sleepMs(Number(ns) / 1e6); },
    sa_coop_run_main(entry, arg) { callEntry(entry, arg); return 0n; },
    sa_coop_take_result(outp) { storeU32(outp, 0); return 1n; },
    sa_coop_finish: () => 0n,
    // channels (interp queue of u64 pairs)
    sa_chan_make(cap, outp) {
      const h = nextHandle++;
      chans.set(h, { q: [], cap: Number(cap), closed: false });
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_chan_send(h, ptr) {
      const c = chans.get(Number(h));
      if (!c) return 3n;
      if (c.closed) throw new Error("sa_task: send on closed channel");
      c.q.push([loadU64(ptr), loadU64(ptr + 8n)]);
      return 0n;
    },
    sa_chan_recv(h, outv, outc) {
      const c = chans.get(Number(h));
      if (!c || !c.q.length) {
        storeU64(outv, 0n); storeU64(outv + 8n, 0n); storeU64(outc, 1n);
        return 0n;
      }
      const [v, second] = c.q.shift();
      storeU64(outv, v); storeU64(outv + 8n, second); storeU64(outc, 0n);
      return 0n;
    },
    sa_chan_len(h, outp) {
      const c = chans.get(Number(h));
      if (!c) return 3n;
      storeU64(outp, BigInt(c.q.length));
      return 0n;
    },
    sa_chan_cap(h, outp) {
      const c = chans.get(Number(h));
      if (!c) return 3n;
      storeU64(outp, BigInt(c.cap));
      return 0n;
    },
    sa_chan_close(h) {
      if (h === 0n) return 1n;
      const c = chans.get(Number(h));
      if (!c) return 3n;
      c.closed = true;
      return 0n;
    },
    sa_chan_destroy(h) {
      if (h === 0n) return 1n;
      return chans.delete(Number(h)) ? 0n : 3n;
    },
    sa_chan_select(cases, ops, slots, count, hasDefault, _timeout,
                   outIndex, outClosed) {
      for (let i = 0; i < Number(count); i++) {
        const ch = Number(loadU64(cases + BigInt(i * 8)));
        const op = loadU32(ops + BigInt(i * 4));
        const c = chans.get(ch);
        if (!c) continue;
        if (op === 0) {
          if (c.q.length) {
            const [v, second] = c.q.shift();
            storeU64(slots + BigInt(i * 16), v);
            storeU64(slots + BigInt(i * 16 + 8), second);
            storeU64(outIndex, BigInt(i));
            storeU64(outClosed, 0n);
            return 0n;
          }
        } else {
          c.q.push([loadU64(slots + BigInt(i * 16)),
                    loadU64(slots + BigInt(i * 16 + 8))]);
          storeU64(outIndex, BigInt(i));
          storeU64(outClosed, 0n);
          return 0n;
        }
      }
      if (hasDefault !== 0n) {
        storeU64(outIndex, -1n);
        return 0n;
      }
      return 1073741824n;
    },
    // sync primitives (single-threaded interp state)
    sa_sync_mutex_new(outp) {
      const h = nextHandle++;
      mutexes.set(h, false);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_sync_mutex_lock(h) { mutexes.set(Number(h), true); return 0n; },
    sa_sync_mutex_unlock(h) { mutexes.set(Number(h), false); return 0n; },
    sa_sync_mutex_try_lock(h, outp) {
      if (mutexes.get(Number(h))) { storeU32(outp, 0); return 0n; }
      mutexes.set(Number(h), true);
      storeU32(outp, 1);
      return 0n;
    },
    sa_sync_waitgroup_new(outp) {
      const h = nextHandle++;
      waitgroups.set(h, 0);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_sync_waitgroup_add(h, delta) {
      waitgroups.set(Number(h),
        Math.max(0, (waitgroups.get(Number(h)) ?? 0) + Number(delta)));
      return 0n;
    },
    sa_sync_waitgroup_done(h) {
      waitgroups.set(Number(h),
        Math.max(0, (waitgroups.get(Number(h)) ?? 0) - 1));
      return 0n;
    },
    sa_sync_waitgroup_wait: () => 0n,
    sa_sync_rwlock_new(outp) {
      const h = nextHandle++;
      rwlocks.set(h, 0);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_sync_rwlock_rlock(h) {
      if (!rwlocks.has(Number(h))) return 3n;
      if (rwlocks.get(Number(h)) >= 0)
        rwlocks.set(Number(h), rwlocks.get(Number(h)) + 1);
      return 0n;
    },
    sa_sync_rwlock_runlock(h) {
      if (!rwlocks.has(Number(h))) return 3n;
      if (rwlocks.get(Number(h)) > 0)
        rwlocks.set(Number(h), rwlocks.get(Number(h)) - 1);
      return 0n;
    },
    sa_sync_rwlock_lock(h) {
      if (!rwlocks.has(Number(h))) return 3n;
      rwlocks.set(Number(h), -1);
      return 0n;
    },
    sa_sync_rwlock_unlock(h) {
      if (!rwlocks.has(Number(h))) return 3n;
      rwlocks.set(Number(h), 0);
      return 0n;
    },
    sa_sync_once_new(outp) {
      const h = nextHandle++;
      onces.set(h, false);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_sync_once_do(h, entry, arg) {
      if (!onces.has(Number(h))) return 3n;
      if (onces.get(Number(h))) return 0n;
      onces.set(Number(h), true);
      return callEntry(entry, arg) === null ? 2n : 0n;
    },
    sa_sync_destroy(h) {
      if (h === 0n) return 1n;
      const had = mutexes.delete(Number(h)) | rwlocks.delete(Number(h))
        | onces.delete(Number(h)) | waitgroups.delete(Number(h));
      return had ? 0n : 3n;
    },
    // globals
    sa_global_u64_add(ptr, len, delta, outp) {
      const key = memStr(ptr, len);
      const nv = (globalsU64.get(key) ?? 0n) + delta;
      globalsU64.set(key, nv);
      storeU64(outp, nv);
      return 0n;
    },
    sa_global_u64_set(ptr, len, v) {
      globalsU64.set(memStr(ptr, len), v);
      return 0n;
    },
    sa_global_u64_set_once(ptr, len, v, outp) {
      const key = memStr(ptr, len);
      const already = globalsU64.has(key);
      if (!already) globalsU64.set(key, v);
      storeU64(outp, already ? 1n : 0n);
      return 0n;
    },
    sa_global_u64_get(ptr, len, outp) {
      const key = memStr(ptr, len);
      if (!globalsU64.has(key)) { storeU64(outp, 0n); return 3n; }
      storeU64(outp, globalsU64.get(key));
      return 0n;
    },
    sa_global_bytes_set(ptr, len, vptr, vlen) {
      globalsBytes.set(memStr(ptr, len), memBytes(vptr, vlen));
      return 0n;
    },
    sa_global_bytes_get(ptr, len, out, cap, lenPtr) {
      const v = globalsBytes.get(memStr(ptr, len));
      if (v === undefined) { storeU64(lenPtr, 0n); return 3n; }
      return writeOut(v, out, cap, lenPtr);
    },
    // compress (node zlib; fmt 1=gzip 2=zlib 3=deflate-raw, interp codes)
    sa_std_compress_supported(outp) { storeU32(outp, 1); return 0n; },
    sa_std_compress_encode(fmt, ptr, len, outp) {
      const data = memBytes(ptr, len);
      let out;
      if (fmt === 1n) out = Z().gzipSync(data);
      else if (fmt === 2n) out = Z().deflateSync(data);
      else if (fmt === 3n) out = Z().deflateRawSync(data);
      else if (fmt === 4n) return 8n;
      else return 1n;
      const h = nextHandle++;
      handles.set(h, out);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_std_compress_decode(fmt, ptr, len, outp) {
      const data = memBytes(ptr, len);
      let out;
      try {
        if (fmt === 1n) out = Z().gunzipSync(data);
        else if (fmt === 2n) out = Z().inflateSync(data);
        else if (fmt === 3n) out = Z().inflateRawSync(data);
        else if (fmt === 4n) return 8n;
        else return 1n;
      } catch { return 1n; }
      const h = nextHandle++;
      handles.set(h, out);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_std_compress_buffer_data(h) {
      const v = handles.get(Number(h));
      return v === undefined ? 0n : hostAlloc(v);
    },
    sa_std_compress_buffer_len(h) {
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0 : v.length);
    },
    sa_std_compress_buffer_free(h) {
      return handles.delete(Number(h)) ? 0n : 2n;
    },
    // multipart parse/builder (interp shapes; boundary from content-type)
    sa_std_multipart_parse(ptr, len, ctPtr, ctLen, outp) {
      const body = memBytes(ptr, len);
      const ct = memStr(ctPtr, ctLen);
      storeU64(outp, 0n);
      const m = ct.match(/boundary=([^;]+)/);
      const boundary = m ? m[1].trim().replace(/^"|"$/g, "")
        : (!ct.includes("/") && !ct.includes(";") ? ct : null);
      if (!boundary || boundary.length > 200) return 1n;
      const delim = Buffer.from("--" + boundary);
      const parts = [];
      let idx = body.indexOf(delim);
      if (idx < 0) return 1n;
      idx += delim.length;
      while (true) {
        if (body.subarray(idx, idx + 2).toString() === "--") break;
        if (body.subarray(idx, idx + 2).toString() === "\r\n") idx += 2;
        const headEnd = body.indexOf("\r\n\r\n", idx);
        if (headEnd < 0) return 1n;
        const head = body.subarray(idx, headEnd).toString("utf8");
        const bodyStart = headEnd + 4;
        const next = body.indexOf(delim, bodyStart);
        if (next < 0) return 1n;
        let bodyEnd = next;
        if (body.subarray(bodyEnd - 2, bodyEnd).toString() === "\r\n")
          bodyEnd -= 2;
        const headers = head.split("\r\n").map((line) => {
          const c = line.indexOf(":");
          return c < 0 ? [line.trim(), ""]
            : [line.slice(0, c).trim(), line.slice(c + 1).trim()];
        });
        const disp = headers.find(([k]) =>
          k.toLowerCase() === "content-disposition")?.[1] ?? "";
        const param = (n) =>
          disp.match(new RegExp(n + '="([^"]*)"'))?.[1] ?? null;
        parts.push({
          name: param("name"), filename: param("filename"),
          ct: headers.find(([k]) =>
            k.toLowerCase() === "content-type")?.[1] ?? null,
          headers, body: body.subarray(bodyStart, bodyEnd),
        });
        idx = next + delim.length;
      }
      const h = nextHandle++;
      mpParsed.set(h, parts);
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_std_multipart_free(h) {
      return mpParsed.delete(Number(h)) ? 0n : 2n;
    },
    sa_std_multipart_count(h) {
      return BigInt(mpParsed.get(Number(h))?.length ?? 0);
    },
    sa_std_multipart_part_name(h, idx, out, cap, lenPtr) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      if (p.name === null) { storeU64(lenPtr, 0n); return 100n; }
      return writeOut(p.name, out, cap, lenPtr);
    },
    sa_std_multipart_part_filename(h, idx, out, cap, lenPtr) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      if (p.filename === null) { storeU64(lenPtr, 0n); return 100n; }
      return writeOut(p.filename, out, cap, lenPtr);
    },
    sa_std_multipart_part_content_type(h, idx, out, cap, lenPtr) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      if (p.ct === null) { storeU64(lenPtr, 0n); return 100n; }
      return writeOut(p.ct, out, cap, lenPtr);
    },
    sa_std_multipart_part_header(h, idx, nPtr, nLen, out, cap, lenPtr) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      const name = memStr(nPtr, nLen).toLowerCase();
      const v = p.headers.find(([k]) => k.toLowerCase() === name)?.[1];
      if (v === undefined) return 3n;
      return writeOut(v, out, cap, lenPtr);
    },
    sa_std_multipart_part_body(h, idx, outPtr, outLen) {
      const p = mpParsed.get(Number(h))?.[Number(idx)];
      if (!p) return 3n;
      storeU64(outPtr, hostAlloc(p.body));
      storeU64(outLen, BigInt(p.body.length));
      return 0n;
    },
    sa_std_multipart_builder_new(outp) {
      const boundary =
        `----sa-std-multipart-${process.pid}-${mpBndCounter++}`;
      const h = nextHandle++;
      mpBuilders.set(h, { boundary, body: Buffer.alloc(0), finished: false });
      storeU64(outp, BigInt(h));
      return 0n;
    },
    sa_std_multipart_builder_free(h) {
      return mpBuilders.delete(Number(h)) ? 0n : 2n;
    },
    sa_std_multipart_builder_add_field(h, nPtr, nLen, vPtr, vLen) {
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      if (b.finished) return 1n;
      const esc = (x) => x.replace(/"/g, '\\"');
      b.body = Buffer.concat([b.body, Buffer.from(
        `--${b.boundary}\r\nContent-Disposition: form-data; ` +
        `name="${esc(memStr(nPtr, nLen))}"\r\n\r\n`), memBytes(vPtr, vLen),
        Buffer.from("\r\n")]);
      return 0n;
    },
    sa_std_multipart_builder_add_file(h, nPtr, nLen, fPtr, fLen,
                                      ctPtr, ctLen, dPtr, dLen) {
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      if (b.finished) return 1n;
      const esc = (x) => x.replace(/"/g, '\\"');
      b.body = Buffer.concat([b.body, Buffer.from(
        `--${b.boundary}\r\nContent-Disposition: form-data; ` +
        `name="${esc(memStr(nPtr, nLen))}"; ` +
        `filename="${esc(memStr(fPtr, fLen))}"\r\n` +
        `Content-Type: ${memStr(ctPtr, ctLen)}\r\n\r\n`),
        memBytes(dPtr, dLen), Buffer.from("\r\n")]);
      return 0n;
    },
    sa_std_multipart_builder_boundary(h, out, cap, lenPtr) {
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      return writeOut(b.boundary, out, cap, lenPtr);
    },
    sa_std_multipart_builder_content_type(h, out, cap, lenPtr) {
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      return writeOut(`multipart/form-data; boundary=${b.boundary}`,
                      out, cap, lenPtr);
    },
    sa_std_multipart_builder_finish(h, outp) {
      storeU64(outp, 0n);
      const b = mpBuilders.get(Number(h));
      if (!b) return 2n;
      if (b.finished) return 1n;
      b.finished = true;
      const bytes = Buffer.concat(
        [b.body, Buffer.from(`--${b.boundary}--\r\n`)]);
      const bh = nextHandle++;
      handles.set(bh, bytes);
      storeU64(outp, BigInt(bh));
      return 0n;
    },
    sa_std_multipart_buffer_data(h) {
      const v = handles.get(Number(h));
      return v === undefined ? 0n : hostAlloc(v);
    },
    sa_std_multipart_buffer_len(h) {
      const v = handles.get(Number(h));
      return BigInt(v === undefined ? 0 : v.length);
    },
    sa_std_multipart_buffer_free(h) {
      return handles.delete(Number(h)) ? 0n : 2n;
    },

};
// net/http host surface (unit 7): real sockets via worker bridge,
// interp semantics; see tools/wasm_net_host.mjs. Loaded on first
// call to a name envTarget does not provide (unit 18 lazy load);
// instantiation only needs a callable per import, so the proxy
// wrapper below satisfies it without parsing the net host.
let netLoaded = false;
const loadNet = () => {
  if (netLoaded) return;
  netLoaded = true;
  const { makeNetEnv } = require("./wasm_net_host.mjs");
  Object.assign(envTarget, makeNetEnv({
    memBytes, memStr, hostAlloc, storeU64, storeU32,
    loadU64,
    allocHandle: () => nextHandle++,
    allocFmt: (text) => fmtHandle(text),
    callEntry,
    sleepMs,
    dataView: () => new DataView(memory.buffer),
    writeMem: (ptr, buf) =>
      new Uint8Array(memory.buffer).set(buf, Number(ptr)),
    stdoutWrite: (text) => process.stdout.write(text),
  }));
};
const env = new Proxy(envTarget, {
  get(target, name) {
    if (name in target) return target[name];
    return (...args) => {
      loadNet();
      const fn = envTarget[name];
      if (typeof fn === "function") return fn(...args);
      throw new Error(`env.${String(name)} not provided by wasm_run host`);
    };
  },
});
const instance = new WebAssembly.Instance(
  new WebAssembly.Module(bytes), { env });
memory = instance.exports.memory;
heapGlobal = instance.exports.heap ?? null;
table = instance.exports.table ?? null;
const fn = instance.exports[entry];
if (typeof fn !== "function") {
  console.error(`no exported function ${entry}`);
  process.exit(2);
}
let rc = fn();
if (Array.isArray(rc)) rc = rc[0] !== 0n && rc[0] !== 0 ? rc[0] : rc[1];
process.exit(typeof rc === "bigint" ? Number(rc) : (rc ?? 0));
