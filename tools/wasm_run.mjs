#!/usr/bin/env node
// Run an ocaml-sci build-wasm module under Node.
// Host contract (docs/WASM.md): imports from "env", memory exported as
// "memory", pointers/i64 values cross the boundary as BigInt, f64 as
// Number. Fallible exports return [status, payload]; exit code is the
// status when non-zero, else the payload (interp/asm convention).
// Usage: node tools/wasm_run.mjs prog.wasm [exportName]
import { readFileSync, writeFileSync } from "node:fs";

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
const modstate = new Map();
const env = new Proxy(
  {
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
    sa_fs_read_buffer_data: (h) => (fsBuffers.has(h) ? h : 0n),
    sa_fs_read_buffer_len: (h) => BigInt(fsBuffers.get(h) ?? 0),
    sa_fs_read_buffer_free(h) { fsBuffers.delete(h); return 0n; },
    sa_fs_write_file(ptr, len, dptr, dlen) {
      try {
        writeFileSync(memStr(ptr, len), memBytes(dptr, dlen));
        return 0n;
      } catch (e) { return fsErr(e); }
    },
  },
  {
    get(target, name) {
      if (name in target) return target[name];
      return (...args) => {
        throw new Error(`env.${String(name)} not provided by wasm_run host`);
      };
    },
  },
);
const { instance } = await WebAssembly.instantiate(bytes, { env });
memory = instance.exports.memory;
heapGlobal = instance.exports.heap ?? null;
const fn = instance.exports[entry];
if (typeof fn !== "function") {
  console.error(`no exported function ${entry}`);
  process.exit(2);
}
let rc = fn();
if (Array.isArray(rc)) rc = rc[0] !== 0n && rc[0] !== 0 ? rc[0] : rc[1];
process.exit(typeof rc === "bigint" ? Number(rc) : (rc ?? 0));
