# WASM unit 32 — host startup, fourth round (Muse 62026)

Base `3e96cdeb` (unit31), census 1942/1942 all pass,
test_wasm 65/65. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. External wall = ABAB-interleaved
process medians, drift hits every case alike. Contract items
(export/import name shortening, memory64) untouched per order.

## 32a segment rerun — remote `4eee16ee`, DM 62073

`tools/wasm_startup.py` extended: quic/tcp/fib example paths,
pure surface parse + first import. Data (ABAB median 41,
load 0.11): node empty 83.3ms, wasm_run hello 86.3ms (host
overhead ~3.0ms), host_text 86.6ms, fib 86.4ms, http2_misc
91.4ms, quic_misc 88.9ms, std_net_misc 192.4ms (the program's
own DNS/interface enumeration), std_net_tcp 225.4ms (the
program's own waits), sa run hello 16.7ms. Compile cache
inside noise (plain 86.3 / ccache 85.0). In-process: wasm_run
parse 0.28ms (12067B), ext first import 1.31ms, pure first
import 1.01ms, net first import 6.16ms (parse 3.47ms /
172967B), makeNetEnv 0.21ms, hello compile+instantiate
~0.03ms.

New item: the first net rpc pays worker bridge boot
93-120ms (tcp_listen first call; second call 2.4ms). An
empty worker still boots in 70-93ms and requiring
net/dgram/tls/dns is nearly free — it is Node isolate
startup itself, not source size, so it cannot shrink. It can
only overlap program execution.

## 32b eager bridge spawn — remote `18270547`, DM 62091

Bridge (worker source + rpc) split verbatim from
`wasm_net_host.mjs` to `tools/wasm_net_bridge.mjs` (21.9KB,
.gitignore exception added). The core inspects
`WebAssembly.Module.imports` before instantiate and starts
the bridge when the module imports net names (pure-only
imports do not count), so isolate boot overlaps execution up
to the first rpc. Net host parse stays lazy on first net
call; the worker is unref'd, so a program that never rpcs
still exits promptly; `WASM_NET_EAGER=0` restores lazy start
(A/B measurement). require(esm) and ESM import share one
module instance (verified), so bridge state is shared
between core preload and net host.

ABAB median 21, eager vs lazy: sleep60+listen probe
264.6 -> 188.7ms (-76ms, full overlap), immediate listen
203.6 -> 187.4ms (-16ms), std_net_tcp 233.9 -> 217.4ms
(-16.5ms), hello 86.8ms unchanged (no net import, no spawn).
hello/host_text/http2_misc/quic_misc/std_net_misc/
std_net_tcp examples rc=0; http2_client without a peer is
rc=1 under both eager and lazy (not a regression).

## Closing

dune build -j2 rc0, test_wasm 65/65, census rerun
**1942/1942 pass** (3m41s, jobs 4), no regression. Remaining
startup floor is Node itself (~83ms here); host adds ~3ms
on the core path, ~1.3ms first ext call, ~1.0ms first pure
call, ~6.2ms first net call (parse), and bridge boot now
overlaps execution instead of serializing at first rpc.
