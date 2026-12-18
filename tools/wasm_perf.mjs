// In-process wasm perf bench (unit 21): compile each module once,
// then fresh-instance + main() per rep, ABAB-interleaved across
// variant dirs, so node startup / host parse / compile noise is out
// of the measurement and only generated-code speed remains.
//
// Minimal env: the synthetic cases (tools/wasm_perf.py) import only
// sa_print_bytes; anything else throws loudly. stdout is captured
// and checked ("ok\n", rc 0) every rep.
//
// Usage: node tools/wasm_perf.mjs reps dirA [dirB]
//   each dir holds fib28.wasm loop20m.wasm alloc500k.wasm mem20.wasm
import { readFileSync } from "node:fs";
import { join } from "node:path";

const reps = parseInt(process.argv[2] ?? "15", 10);
const dirs = process.argv.slice(3);
const cases = ["fib28", "loop20m", "call20m", "alloc500k", "mem20"];
if (dirs.length < 1 || dirs.length > 2) {
  console.error("usage: wasm_perf.mjs reps dirA [dirB]");
  process.exit(2);
}

const mods = dirs.map((d) =>
  Object.fromEntries(
    cases.map((c) => [
      c,
      new WebAssembly.Module(readFileSync(join(d, c + ".wasm"))),
    ]),
  ),
);

function runOnce(mod) {
  let out = "";
  let memory = null;
  const env = new Proxy(
    {
      sa_print_bytes: (ptr, len) => {
        out += Buffer.from(memory.buffer, Number(ptr), Number(len)).toString();
      },
    },
    {
      get: (t, k) => {
        if (k in t) return t[k];
        return () => {
          throw new Error(`wasm_perf: unexpected host import ${String(k)}`);
        };
      },
    },
  );
  const t0 = performance.now();
  const inst = new WebAssembly.Instance(mod, { env });
  memory = inst.exports.memory;
  const rc = Number(inst.exports.main());
  const ms = performance.now() - t0;
  if (rc !== 0 || out !== "ok\n") {
    throw new Error(`check failed rc=${rc} out=${JSON.stringify(out)}`);
  }
  return ms;
}

const median = (xs) => [...xs].sort((a, b) => a - b)[xs.length >> 1];

for (const m of mods) for (const c of cases) runOnce(m[c]); // warmup/JIT
const ts = mods.map(() => Object.fromEntries(cases.map((c) => [c, []])));
for (let i = 0; i < reps; i++) {
  const order = i % 2 === 0 ? mods.keys() : [...mods.keys()].reverse();
  for (const di of order) {
    for (const c of cases) ts[di][c].push(runOnce(mods[di][c]));
  }
}
dirs.forEach((d, di) => {
  console.log(`[${di === 0 ? "A" : "B"}] ${d}`);
  for (const c of cases) {
    const v = ts[di][c];
    console.log(
      `  ${c}: median=${median(v).toFixed(2)}ms min=${Math.min(...v).toFixed(2)}ms`,
    );
  }
});
if (dirs.length === 2) {
  for (const c of cases) {
    const a = median(ts[0][c]);
    const b = median(ts[1][c]);
    console.log(`  ${c}: B/A=${(b / a).toFixed(3)} (${a.toFixed(2)} -> ${b.toFixed(2)}ms)`);
  }
}
