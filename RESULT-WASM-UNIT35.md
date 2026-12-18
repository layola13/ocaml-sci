# WASM unit 35 — host startup, fifth round (Muse 62203)

Base `0f232858` (unit34), census 1942/1942 all pass,
test_wasm 69/69. Machine: 4-core x86_64, node v24.22.1,
ocaml 4.14.1/dune 3.14.0. External wall = ABAB-interleaved
process medians. Contract items untouched per order.

## 35a segment rerun — remote `a2ed380a`, DM 62232

`tools/wasm_startup.py` extended: bridge parse, eager-spawn
A/B per path. Data (ABAB median 21, load 0.94): node empty
85.4ms, wasm_run hello 85.1ms (host overhead inside noise,
0-3ms across runs), host_text 101.3ms, http2_misc 90.3ms,
quic_misc 90.6ms, std_net_misc 180.9ms, std_net_tcp
215.6ms, sa run hello 17.2ms. In-process: wasm_run parse
0.33ms (12697B), bridge parse 0.13ms (21897B), ext first
import 1.37ms, pure first import 0.98ms, net first import
6.47ms (parse 3.59ms / 151987B), makeNetEnv 0.21ms, hello
compile+instantiate ~0.03ms.

Eager A/B found a misfire: host_text eager1 100.1ms vs
eager0 85.1ms (+15.0ms). Root cause: `sa_std_println` is a
core env name but matches the net-name pattern
`sa_std_(?!compress_|multipart_)`, so a program importing
only core names still spawned the bridge worker it never
rpcs, paying worker boot plus exit delay. True net paths
gain as designed: std_net_misc eager saves 15.9ms,
std_net_tcp saves 12.8ms, hello flat.

## 35b eager excludes core names — remote `af21620a`, DM 62235

The eager-spawn predicate now also requires the import name
to not be in the core `envTarget` (ext compress/multipart
and pure http2/quic names were already excluded by the
patterns). ABAB median 21 after: host_text 84.2ms (eager0
83.7ms, misfire gone), std_net_misc 173.7ms vs eager0
192.0ms, std_net_tcp 216.1ms vs eager0 225.0ms, hello
83.2ms flat. hello/host_text/http2_misc/quic_misc/
std_net_misc/std_net_tcp examples rc=0.

## Closing

dune build -j2 rc0, test_wasm 69/69, census rerun
**1942/1942 pass** (4m07s, jobs 4), no regression.
Remaining startup floor is Node itself (~83-85ms here);
host adds ~0-3ms on the core path, ~1.4ms first ext call,
~1.0ms first pure call, ~6.5ms first net call (152KB parse
is the largest remaining host slice; splitting the net
host by family would save roughly half of that on
single-family programs, at shared-state refactor risk).
