#!/usr/bin/env node
// Run an ocaml-sci build-wasm module under Node.
// Host contract (docs/WASM.md): imports from "env", memory exported as
// "memory", pointers/i64 values cross the boundary as BigInt.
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
const env = new Proxy(
  {
    sa_print_bytes(ptr, len) {
      const buf = new Uint8Array(memory.buffer, Number(ptr), Number(len));
      process.stdout.write(Buffer.from(buf));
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
const fn = instance.exports[entry];
if (typeof fn !== "function") {
  console.error(`no exported function ${entry}`);
  process.exit(2);
}
const rc = fn();
process.exit(typeof rc === "bigint" ? Number(rc) : (rc ?? 0));
