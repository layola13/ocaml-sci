#!/usr/bin/env node
// Run an ocaml-sci build-wasm module under Node.
// Host contract (docs/WASM.md): imports from "env", memory exported as
// "memory", pointers/i64 values cross the boundary as BigInt, f64 as
// Number. Fallible exports return [status, payload]; exit code is the
// status when non-zero, else the payload (interp/asm convention).
// Usage: node tools/wasm_run.mjs prog.wasm [exportName]
import { readFileSync } from "node:fs";

const path = process.argv[2];
const entry = process.argv[3] ?? "main";
if (!path) {
  console.error("usage: wasm_run.mjs prog.wasm [exportName]");
  process.exit(2);
}
const bytes = readFileSync(path);
let memory = null;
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
const fn = instance.exports[entry];
if (typeof fn !== "function") {
  console.error(`no exported function ${entry}`);
  process.exit(2);
}
let rc = fn();
if (Array.isArray(rc)) rc = rc[0] !== 0n && rc[0] !== 0 ? rc[0] : rc[1];
process.exit(typeof rc === "bigint" ? Number(rc) : (rc ?? 0));
