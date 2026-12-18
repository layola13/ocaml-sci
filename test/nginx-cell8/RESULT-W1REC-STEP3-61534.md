# W1 recovery step3 — thread syscall sampling (muse 61534)

Checkpoint push: local 760c3f0 -> remote xiaohuoji-nginx a8a7e20 (checkpoint
commit) + 8cdf16d (exec-mode restore on run_bench_acceptfix3.sh, content
unchanged). Remote tree 7a4612b0 == local 760c3f0 tree, 427 files verified
path-by-path via REST tree read-back.

## Gates on step2 source
- dune build -j1 rc=0 (w1rec3_dune.log)
- test_sci rerun on step2 source: 456 passed; 0 failed; 0 skipped
  (w1rec3_test_sci.log md5 7912a6f1, 637 lines)

## Sampling method
W1_ka_small_c8 workload (8 keep-alive conns), both arms, server started via
bench_cell8.start_server. Round A: /proc/<pid>/task/*/wchan+state every 50ms
(w1rec3_sample.json md5 49a1a356). Round B: /proc/<pid>/task/*/syscall every
20ms, full distribution (w1rec3b_sample.json md5 697183a4).
strace -f -c attach produced empty logs (no summary flushed on terminate);
syscall sampling is the evidence of record.

## Readings (round B, syscall share)
Ours (33 threads, 6072 samples, rps 2374/2269 under sampling):
- futex 48.3%, running 23.8%, nanosleep 20.6%, poll(1ms) 5.5%, poll(10ms) 1.8%
- Per-thread: 16 threads 98-100% futex (parked pool); 17 active split into
  ~8 poll-class (poll 23-30%, nanosleep 22-33%, running ~45%) and ~9
  sleep-scan class (nanosleep 42-65%, running 35-48%, poll 0-7%)

GT (6 threads, 2106 samples, rps 3138/3493):
- poll(~50ms) 37.6% + shorter poll variants, running 26.7%, futex 16.2%,
  nanosleep 13.0%
- Per-thread: 4 workers poll 63-69% + running 31-37% (nanosleep ~0%),
  1 timer thread nanosleep 78%, 1 main thread futex 97%

## Pricing
Residual is structural, in the try_ready worker cycle: GT workers block in
poll(50ms) on claimed fds and wake on readability; ours inserts nanosleep
between scans even on poll-class threads (22-33% of samples) and keeps ~9
extra threads in a sleep-scan loop. Wakeup latency is quantized by the
sleep+scan cycle. setsockopt and carry-scan were already priced out in
steps 1-2 (0.736 -> 0.769); the remaining gap to GT is this cycle.

## Next-step options (for muse ruling)
A. Poll-block worker: claimed-fd workers block in poll(50ms) instead of
   nanosleep+scan; keep rescan on timeout for silent-conn parity.
B. Bounded sleep shrink: cut nanosleep quantum, keep scan structure;
   cheaper change, likely partial recovery, more CPU spin.
Recommendation: A (matches GT structure), priced same-window vs 0.769,
silent 20/20 and gates rerun before any landing claim.
