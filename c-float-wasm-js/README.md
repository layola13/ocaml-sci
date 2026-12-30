# C float kernel -> wasm -> JS glue

Kernel source: mainline `bear-ocaml-asm` head
`2f15a9226e1c334b6fadc71a7db12a2138483758` (`--c-float` merged),
`lib/c_float.ml` `kernel_source`, extracted verbatim to
`sa_c_f64_dot.c` (includes the `sa_rattle_f64_dot` alias; only
`sa_c_f64_dot` is exported from the wasm module). Mainline
`lib/c_float.ml` verified byte-identical (5319B) to the earlier
temporary branch `bear-c-float-20261230=cdccb84` copy.

## Build

`./build.sh` — clang 23.1.8 `--target=wasm32 -O3 -fno-fast-math
-ffp-contract=off -fno-stack-protector -nostdlib
-Wl,--import-memory -Wl,--no-entry -Wl,--export=sa_c_f64_dot`.

Module: `dot.wasm`, 646 bytes,
sha256 `ea474eef8cbc843cc229569ef15bcb2cc9e9c638c0ba494a6ff3646a2e1c4edd`.
Rebuild is byte-identical on this toolchain and matches BEAR's
original 646-byte size. (Output named `sa_c_f64_dot.wasm` gives
655 bytes, sha256 `cf5e9479...481d`; the 9-byte difference is
only the name section carrying the output filename — verified
byte-diff, code identical.)

**BEAR sha not reproduced (2026-12-30 correction pack):** BEAR's
`kernel.wasm` is 646 bytes, sha256
`f114df75e7f47c1da0c515332aa883081f9d201b2bd7fad7abb64103f45358cd`.
Rebuild attempts on clang 23.1.8 (Ubuntu build) did **not**
reproduce that sha, and this module is **not** claimed identical
to BEAR's. Tried: output names `kernel.wasm` (649B — name
section carries the 11-char filename, +3 vs `dot.wasm`),
`dot.wasm`/`kern.wasm`/etc.; plain `-O3` (646B,
`31b53326...`), `-ffp-contract=off` (646B, `ea474eef...`, the
shipped module), `-ffast-math` (646B, `6830847f...`); two-step
clang `-c` + `wasm-ld`; source variants (alias dropped, `int`
n/reps, `restrict`, while-loop); feature flags
(simd128/bulk-memory/mutable-globals/sign-ext/
nontrapping-fptoint/atomics); linker extras
(strip-debug/strip-all/gc-sections/initial-memory/stack-size/
export-memory/lto); `-flto`/`-fno-ident`/`-mcpu` variants;
target triples wasm32/wasm32-unknown-unknown/wasm32-wasi; and
byte-patching the module name over all 3-char stems + `.wasm`
(46,681 candidates × 3 code variants). None matched. The
remaining difference is presumably BEAR's exact clang build
(producers section string), module name, or a flag/source form
outside this matrix — BEAR to confirm build provenance if
byte-identity is required. Functional equivalence is verified
by the three-way sample below, not by sha.

## ABI (as built, verified from the type section)

`sa_c_f64_dot: (i32, i32, i32, i32) -> f64` — a/b are i32 offsets
into linear memory, shared n, f64 returned directly.

**Correction to the handoff ABI:** n/reps are **i32, not i64**.
C `long` is 32-bit on wasm32; the kernel rejects BigInt arguments
(`TypeError: Cannot convert a BigInt value to a number`). The
SA-side declaration takes i64, so values narrow at this boundary;
the glue range-checks `[0, 2^31)` and throws instead of wrapping.
If i64 n/reps are required, the kernel source needs `long long`
(or wasm64, which would also widen the pointers) — BEAR decision.

Import table (fixed by this glue): `{ env: { memory } }` — the
module's only import. Memory is caller-allocated and
caller-kept-alive: the glue owns the `WebAssembly.Memory`,
allocates 8-byte-aligned bump offsets, grows on demand, and
re-fetches views from `memory.buffer` after any grow (the old
buffer detaches). Allocations stay valid until `reset()`.

## Sample (BEAR original, correction pack 2026-12-30)

BEAR's original sample, run verbatim:

- a[i] = 1.5, b[i] = 2.0, n = 4096, reps = 20000
- total = 4096 * 20000 * 3.0 = 245760000.0, all binary-exact

(An earlier delivery used a constructed same-value sample —
n=81920, reps=1000, a[i]=((i%4)+1)*0.75, b[i]=(i%2)+1 — because
the original fill was then unrecorded; superseded by the above.)

## Verification (Node v24.22.1; browser NOT verified)

`node test.mjs` — red probe first (glue missing, rc1), then:

- three-way: JS pure sequential = wasm glue = expected 245760000
- grow: 200000-element allocation past the initial 64KiB page,
  re-fetched view intact, dot over grown memory correct
- guards: misaligned pointer and out-of-bounds throw in glue,
  no silent trap/wrap

Real-browser run is still owed; do not claim browser support.
