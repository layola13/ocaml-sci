# RESULT-NGINX-CELL8-61096 — nginx perf comparison (ours vs GT LLVM slanginx)

Assignment: muse 61096. Tree: ocaml-sci branch xiaohuoji-nginx,
base ac11823 (cell7). GT arm: slanginx-gt-llvm (md5
9bd3d3c8c449483c3cd859a7d72a782f). Ours arm final:
slanginx-ours-cell8 md5 be8c68fb73babd7a70bf4afe2f8e9fcd
(main.exe 723feb3719613c0bf0f02c260d482367). Bench harness
bench_cell8.py: paired ABBA, servers restarted per run,
every response byte-checked (status + body md5), RSS and
loadavg recorded per run. Evidence in this directory.

## Defects fixed in this cell (each differentially priced)

1. Nagle stall: TCP_NODELAY on accepted/claimed sockets.
2. Slot steal: atomic cmpxchg claim on recycled pool slots,
   pool widened 32 -> 64 (sa_hs_carry_off/tot, req_server,
   req_sent, resp_req tables 256 -> 512).
3. req_free recycle race: recycle decision reads req-local
   sent flag (sa_hs_req_sent via .Lh_mark_sent /
   sa_hs_resp_req) instead of scanning resp slots that
   resp_free + reclaim could rewrite mid-scan.
4. Poll lost-wakeup: bounded 10ms poll rescan of the
   recycled-pool snapshot.
5. Referee borrow-untrack arena leak (borrow-untrack
   follows GT MemoryLeak per muse 61370 ruling; 17 fixture
   FAILs were fixtures' own unreleased allocs, GT reports
   MemoryLeak on the same unpatched fixtures).
6. Head limit: oversized request heads bounded (8192).
7. W2 hang: fixed; repro_w2hang_fix.log 6 rounds
   hang=False + 30 rounds OK (md5 c85017f0).
8. Silent-connection starvation (acceptfix1-3 +
   tryrescan): listener non-blocking (GT parity),
   accept4 EAGAIN -> 1ms listener poll + pool rescan
   (try path) / 10ms poll + rescan (plain path),
   SO_RCVTIMEO on fresh accepts (try: caller parse_ms,
   plain: 30s) and on recycled claims (try: 50ms, GT
   probe-claim parity). Before: ours normal request
   TimeoutError, silent_closed 20/20 wait=49.6s vs GT
   0.0s (counter_silent.log md5 3d08fdcb). After:
   ours normal st=200 ok=True wait=0.0s,
   silent_closed=20/20, 5/5 runs identical class to GT
   (counter_silent4.log md5 5ac562ed, counter_silent5.log
   md5 3b46f97c, counter_silent6.log md5 5ac562ed;
   GT silent_smoke_gt.log md5 15b8565c). Harness:
   probe_silent.py (in-repo).

## Gates on final build

- test_sci: 456 passed; 0 failed; 0 skipped
  (gate_test_sci6.log md5 7912a6f16da5d5ef02fab85c083b2200,
  637 lines; two earlier runs on the same build failed
  only tls server asm 1302 mtls openssl, gate_test_sci4/5
  md5 4743a243 — mtls timing flake, emitted tls code is
  unaffected by the http accept change; clean rerun
  456/0 at low load).
- Cell4 GT differential: 9/9 ALLPASS, readings identical
  to cell4 landing (gate_gtdiff4.log md5
  7d0a825809391fae088c33f8da6a65f3; harness
  probe_gtdiff8.py + run_gtdiff8.py).
- Counterexamples (repro_counter.py, both arms):
  oversized_head closed-reset, drip_feed closed-reset,
  conn65 served, pipeline_burst served-50 — ours class =
  GT class on all four (counter_acceptfix3_ours.log md5
  eaa123c9, counter_acceptfix3_gt.log md5 c5e5a5d3).
- Slanginx acceptance (49 checks): PASS 49/FAIL 0 on the
  final build (gate_acceptance3.log md5
  e4103da35e6ba45b9c50ab4ce6e3750c, exit 0; run after
  muse 61465 release).

## Bench pricing (paired same-window, ratios ours/GT)

Full run pre-acceptfix (bench_full_run.log md5 64db9e29,
3 pairs each): W1 rps 3857/4475 = 0.86 (err 0/1);
W2 p50 0.257/0.164ms; W3 cps 1444/1815 = 0.80 (err 0/8);
W4a 178/193 MB/s = 0.92; W4b 185/186 = 0.99;
W4c 267/303 = 0.88; W5 ok 9600 err0 vs GT ok 7727
err82 (ours serves all 64x50, GT drops conns);
W6 proxy: both arms bad (ok 0 both) — harness/upstream
口径 invalid, excluded from pricing.
bad=0 in every W1-W5 run both arms (no byte corruption).

Post-acceptfix windows (bench_acceptfix3.jsonl md5
70909b2d, bench_acceptfix3_w2.jsonl md5 36807f81,
bench_tryrescan.jsonl md5 731f0cab; GT stable across
windows): W1 3118/4435 = 0.70 (err 6/0 over 6 runs);
W2 p50 0.270/0.167ms; W3 1339/1878 = 0.71 (err 40/2
over 5 runs, ~0.2% of conns); W5 ours ok 11250 err31
vs GT ok 10139 err143 (ours still serves more with
fewer errors). bad=0 throughout.

## Residuals priced for muse ruling

R1. W1 throughput regression from the silent-starvation
fix: ratio 0.86 -> 0.70 across two post windows (GT
unchanged), W3 gains small conn-error counts (pre 0,
post ~0.2%). Thread syscall sampling during W1 shows
workers concentrated in futex/nanosleep/poll waits
(202:3185, 35:1851, 7:889 of ~6600 samples), i.e. the
try_ready worker loop, not byte-path work. The EAGAIN
would_block -> rescan change (tryrescan) did not
recover W1 (3148-3220 rps), so the cost sits elsewhere
in the accept/try_ready path (RCVTIMEO-bounded claim
parse is the remaining delta vs the pre-fix build).
Correctness trade is explicit: pre-fix build starved
normal requests 49.6s behind 20 silent conns (GT 0.0s);
final build matches GT silent class exactly and pays
~16 points of W1 ratio. Options for muse: (a) land
cell8 with R1 priced and open a W1-recovery segment;
(b) hold landing and iterate the claim-parse path
(poll-probe claim without per-claim setsockopt) first.

R2. W6 proxy workload invalid on both arms (upstream
benchup not served by either arm's config in this
harness); needs harness口径 ruling before pricing.

R3. Closed: acceptance rerun on final build PASS 49/0
after muse 61465 release. Muse 61465 ruled (a): cell8
lands with R1 priced; W1 recovery opens as its own
segment (first step: poll-probe recycled claim without
per-claim setsockopt, priced against the 0.70 window).

## Self-check notes (user five-check口径)

(1) Differential: every claim above is paired against
the GT LLVM arm in the same window; silent and counter
classes compared per-arm. (2) Counterexamples hunted:
silent conns, oversized head, drip feed, conn65,
pipeline burst, W2 hang, W5 64-conn pressure — classes
recorded per arm, R1 found by pricing, not by gates.
(3) Corpus hygiene: bench byte-checks against fixture
bytes on disk, never against our own output.
(4) Harnesses in repo: bench_cell8.py, repro_counter.py,
probe_silent.py, probe_gtdiff8.py, run_gtdiff8.py,
run_bench_acceptfix3.sh. (5) Claim surface: each fixed
defect has a named probe/log above; W6 and acceptance
rerun explicitly unclaimed.
