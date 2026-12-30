// Three-way check: JS pure vs wasm glue vs expected 245760000.
// BEAR original sample (correction pack 2026-12-30):
//   a[i]=1.5, b[i]=2.0, n=4096, reps=20000
//   total = 4096*20000*3.0 = 245760000.0, all values binary-exact.
import { readFileSync } from "node:fs";
import { createDot } from "./sa_c_f64_dot.mjs";

const N = 4096, REPS = 20000, EXPECT = 245760000;
const a = new Float64Array(N).fill(1.5), b = new Float64Array(N).fill(2.0);

let js = 0;
for (let r = 0; r < REPS; r++) for (let i = 0; i < N; i++) js += a[i] * b[i];

const bytes = readFileSync(new URL("./dot.wasm", import.meta.url));
const dot = await createDot(bytes);
const wasm = dot.dotArrays(a, b, REPS);

console.log(`js=${js} wasm=${wasm} expect=${EXPECT}`);
if (js !== EXPECT || wasm !== EXPECT) { console.error("FAIL three-way"); process.exit(1); }

// Grow path: allocate past initial 64KiB, view must be re-fetched after grow.
const big = dot.allocF64(new Float64Array(200000).fill(1.5));
const v = big.view();
if (v.length !== 200000 || v[199999] !== 1.5) { console.error("FAIL grow view"); process.exit(1); }
const g = dot.dot(big.ptr, big.ptr, 200000, 2);
console.log(`grow dot=${g} expect=${200000 * 2.25 * 2}`);
if (g !== 200000 * 2.25 * 2) { console.error("FAIL grow dot"); process.exit(1); }

// Guards: misaligned pointer and out-of-bounds must throw, not trap silently.
for (const [name, fn] of [
  ["align", () => dot.dot(4, 0, 1, 1)],
  ["bounds", () => dot.dot(0, 0, 10 ** 9, 1)],
]) {
  try { fn(); console.error(`FAIL guard ${name}`); process.exit(1); }
  catch (e) { console.log(`guard ${name}: ${e.message}`); }
}
console.log("PASS three-way (BEAR original sample) + grow + guards");
