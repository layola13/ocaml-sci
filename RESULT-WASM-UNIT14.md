# WASM unit 14 — oracle_fail 5 triage (Muse 60877)

Base `3b03e7a8` (unit13), census 1937/1942, oracle_fail 5:
http 301/302 in both suites + js/963_stringbuf_mem_free.
Each subsection pushed and reported to Muse.

## 14a http 301/302 x2 — remote `13416b97`, DM 60910

Root cause: census supplied no network peer. 301 POSTs to
`http://127.0.0.1:18090/echo`; 302 listens on 18091 and blocks in
accept. Oracle and wasm both blocked and timed out — no verdict,
not a defect on either side. Verified first-hand with local peers:
301 against an echo server and 302 against a curl POST /stream
(content-type text/plain) both print `ok` rc0 under oracle and
wasm alike.

Fix `tools/wasm_census.py`: `peer(name)` context manager supplies
a peer per stage (oracle run and wasm run separately) — an echo
HTTP server on 18090 for 301, a retrying POST /stream client for
302. A lock serializes peer cases so the rosetta/js copies never
contend for the fixed ports. All four cases pass via census
`one()` directly (oracle_rc 0, wasm_rc 0).

## 14b js/963_stringbuf_mem_free — remote `cdf39bbd`, DM 60916

Root cause: the oracle itself is slow — ~2.0s CPU alone (output
1600/777 rc0), exceeding the census 6s per-stage timeout under
4-job parallel load. Same 2.0s at the unit11 head `5981b74`, so
not a unit12 escape-analysis slowdown; wasm side runs in ~0.24s.

Fix `tools/wasm_census.py`: an oracle timeout retries once at 3x
the stage timeout, recorded as `oracle_retry` in the census
record. A truly hung oracle still times out and stays
oracle_fail, so real hangs are not masked. Probe with T=1 forces
the first oracle run to time out and the retry to pass; at the
normal timeout the case passes directly.

## Census

Rerun (jobs 4, corpus ~/workspace/sci-corpus, 4m17s):
**1942/1942 pass, build_fail 0, oracle_fail 0, mismatch 0,
host_missing 0, wasm_trap 0.**

Differential vs unit13 (`/tmp/wasm_census13.jsonl`): exactly the
5 oracle_fail cases transition to pass, nothing else moves, no
regression. js/963 carries `oracle_retry: true` in this run —
the retry path fired under parallel load as designed.

dune build -j2 rc0; test_wasm 34/34.
