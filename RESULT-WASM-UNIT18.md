# WASM unit 18 — startup optimization (Muse 61103)

Base `191e4704` (unit17), census 1942/1942 all pass,
test_wasm 40/40. Tool: `tools/wasm_startup.py` (in repo).
Machine: 4-core x86_64, node v24.22.1, ocaml 4.14.1/dune
3.14.0. External wall = ABAB-interleaved process medians,
21 reps after warmup, so drift hits every case alike.
Note: node empty-process wall here is ~156-158ms vs 82.7ms
in unit16a (machine slower this session, load ~0.5);
ratios/deltas are the comparable figures.

## 18a segment data — remote `4a0c055c`, DM 61121

External: `node -e ''` 157.9ms; `import wasm_net_host.mjs`
171.2ms (+13.3); `wasm_run hello.wasm` 183.2ms (+25.3 over
empty); `sa run hello.sa` 25.6ms.
In-process: net host first import 12.7ms (4754 lines
parse+eval), zlib first import 0.5ms, makeNetEnv
construction 0.44ms, hello read 0.05ms, compile+instantiate
async 0.25ms, 17KB module compile+instantiate 0.46ms.
Startup = Node process (~158) + net host parse (~13, over
half the host overhead) + wasm_run own parse/env build
(~12). Wasm compile/instantiate/@const/heap init are
negligible at these sizes.

## 18b lazy host load

`tools/wasm_run.mjs`: net host, zlib and os no longer load
statically. The env Proxy returns a wrapper for names the
base env does not provide; first call to such a name
synchronously `require("./wasm_net_host.mjs")` (require(esm),
Node 24) and dispatches into the real net env, so semantics
are unchanged and instantiation needs no net parse.
Compress/os helpers `require` zlib/os on first use.
Instantiation is now synchronous
(`WebAssembly.Module` + `Instance`), dropping the
top-level await.

After (two runs): wasm_run hello 164.3 / 162.0ms vs
183.2ms before (-19 to -21ms, about -11%); overhead over
node empty 25.3 -> 5.4-8.4ms. Net programs pay the same
net-host parse once, at first net call instead of at
import; no added cost. Verified live: hello, fib, vtable,
loop_mem, host_text, std_net_misc, std_net_tcp, http2_misc,
quic_misc all rc=0 through the lazy path.

Verify: dune build -j2 rc0, test_wasm 40/40, census rerun
**1942/1942 pass** (jobs 4, 7m09s), all failure classes 0,
no regression. Remaining startup is Node itself
(~156ms here); the host now adds only ~5-8ms.
