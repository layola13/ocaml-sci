# WASM unit 29 — host startup, third round (Muse 61841)

Base `edd3fa57` (unit28), census 1942/1942 all pass,
test_wasm 62/62. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. External wall = ABAB-interleaved
process medians (41 reps), drift hits every case alike.

## 29a segment rerun — remote `294b2a59`, DM 61860

`tools/wasm_startup.py` extended: ext/net first-call example
paths, `--no-warnings` variants, in-process createRequire /
proxy / ext first import. Data (load 0.63): node empty
84.0ms, wasm_run hello 86.6ms (host overhead ~2.6ms),
host_text 85.0ms (core path only), http2_misc 100.1ms,
std_net_misc 193.3ms (the program's own DNS/interface
enumeration dominates, not host load), sa run hello 17.2ms.
`--no-warnings` hello 84.8ms — inside noise and not settable
from inside the script. Compile cache this session inside
noise (plain 83.7 / ccache 84.4). In-process: wasm_run parse
0.30ms (10667B), ext first import 1.37ms, net first import
6.85ms (parse 4.42ms / 190606B), makeNetEnv 0.20ms,
makeExtEnv 0.011ms, createRequire 0.011ms, proxy 0.001ms,
hello compile+instantiate ~0.03ms. Remaining controllable
item: the net host's full parse, paid even by programs that
only call the http2 pure surface or the quic/http3
missing-library surface.

## 29b pure surface split — remote `3f74ac2e`, DM 61880

http2 pure surface (unit 10b) + quic/http3 missing-library
surface (unit 10d) moved verbatim from `wasm_net_host.mjs`
to `tools/wasm_host_pure.mjs` (17.8KB), lazy-loaded on first
call to `sa_std_quic_*` / `sa_std_http3_*` /
`sa_std_http2_*` except `client_request*` (real h2c, stays
net); the other files are always tried before the loud
"not provided" error, semantics unchanged. Probe-buffer
handle state moved to the core (`wasm_run.mjs` owns the map,
passed via H to pure and net), so handles registered by the
net http2 client still read back through pure `buffer_*`;
`packSettings` is shared by the pure surface and the client
and is passed lazily through the core (a first cut missed
this and the http2_client probe caught it: with_settings
-22, fixed and re-verified ok against a node:http2 server).

ABAB old vs new, http2_misc median 41: 99.2ms -> 85.1 /
86.8ms (two new runs), about -13ms — the net parse plus
module eval no longer paid. hello/host_text/http2_misc/
quic_misc/std_net_misc/std_net_tcp examples rc=0.

## Closing

dune build -j2 rc0, test_wasm 62/62, census rerun
**1942/1942 pass** (3m36s, jobs 4), no regression.
Remaining startup is Node itself (~84ms here); the host
adds ~1-3ms on the core path, ~1.4ms first ext call, and
the net parse (~7ms first import) only for programs that
actually call net/http/std_net names.
