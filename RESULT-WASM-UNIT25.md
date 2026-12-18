# WASM unit 25 — host startup, second round (Muse 61513)

Base `d1c35110` (unit24), census 1942/1942 all pass,
test_wasm 55/55. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. External wall = ABAB-interleaved
process medians, so drift hits every case alike. Node
empty-process wall this session ~81-87ms (unit18: ~158ms;
machine load differs, deltas are the comparable figures).

## 25a segment rerun — remote `f20ba988`, DM 61546

`tools/wasm_startup.py` extended: parse-only cost per host
script (vm.SourceTextModule) and a NODE_COMPILE_CACHE ABAB
case. Data (load 0.41, median 25): node empty 86.7ms,
wasm_run hello 88.3ms — host overhead is now only ~1.6ms
after the unit 18 lazy net load; sa run hello 17.2ms.
wasm_run.mjs parse 0.75ms (30354B, about half the overhead),
net host parse 4.14ms / first import 7.42ms (lazy, not paid),
hello read 0.016ms, compile 0.004ms, instantiate 0.025ms.
Compile cache ABAB: hello plain 86.1ms -> ccache 84.4ms.

## 25b ext host split + compile cache in tools

The unit 6 host surface (fmt/malloc/fd/npm/ee/hash/task/chan/
sync/global/compress/multipart, ~20KB) moved verbatim from
wasm_run.mjs to `tools/wasm_host_ext.mjs` (`makeExtEnv(H)`,
shared core helpers/state passed in; handle counter and the
realloc size hook stay core-owned). Core keeps print/time/env/
modstate/math/argv/fs. Both ext and net load lazily on first
call to a name the core does not provide; a name-prefix route
(sa_http_/sa_net_/sa_netx_/sa_std_ except compress/multipart
-> net, else ext) avoids parsing the wrong file first, and
the other file is always tried before the loud
"not provided" error, so semantics are unchanged.
wasm_run.mjs 30354B -> 10638B, parse 0.75ms -> 0.26ms;
ext parse 0.33ms paid only by programs that call it.

ABAB old vs new (median 41, load 0.30): hello 85.7 -> 84.9ms
(-0.8ms); std_net_misc 196.7 -> 196.0ms (net path unchanged,
ext not parsed); host_text min 79.4 -> 77.3ms.
Compile cache on the new core (median 41): plain 84.3 ->
ccache 83.3ms (-1.0ms). census/js_diff/bench now spawn node
with NODE_COMPILE_CACHE=<tmp>/wasm_node_ccache, so repeated
tool runs skip host-script parse; node keys the cache by
content, stale entries are not served.

Verify: dune build -j2 rc0, test_wasm 55/55, examples
hello/fib/vtable/loop_mem/host_text/argv_fs/try_release/
release_provenance/std_net_{misc,tcp,udp,unix}/http2_misc/
quic_misc all rc=0 through core/ext/net lazy paths, census
rerun **1942/1942 pass**, no regression. Remaining startup
is Node itself (~84ms here); the host adds ~1ms, and ~0ms
of parse under compile cache.
