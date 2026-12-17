# nginx cell 5: multi-slot recycled pool + per-connection carry

Base: cell6 head 1cc0d867 (remote), local fe41c55.
Assignment: muse 60337 booked cell4 and queued cell5 after
websocket v2; cell5 closes the cell4 residual (single-slot
recycled pool and single carry slot per server; GT pools 64).

## What changed (lib/emit_asm.ml)

- Recycled pool: 64 slots per server (index server*64+i).
  req_free parks the fd in any free slot of the server pool;
  all 64 busy closes the connection. Accept scans the pool
  (.Lh_acc_scanpool) and claims a ready slot before polling
  the listen fd; try_ready_v2 likewise.
- Per-connection carry: pipelined leftover bytes are parked
  per connection (carry slot bound to the recycled fd), so a
  second pipelined connection no longer closes for lack of a
  carry slot (cell4 residual).
- Allocator recycling: json/fmt/growvec bump helpers routed
  through .Lsa_alloc/.Lsa_free free lists; SIGPIPE ignored
  process-wide at startup.
- sa_fmt_buffer_write_to reads the len slot [rdi], not the
  cap slot [rdi+8] (a4d9ccc; producers set cap==len today,
  latent over-write removed; aligns asm with interp).
- Static review + fmt-layout consumer audit:
  STATIC-REVIEW-176fe80.md, FMT-LAYOUT-AUDIT-176fe80.md
  (handle-relative layout unchanged; double-free magic-zero
  safety verified statically).

## Differential readings (2026-12-17 evening)

Ours arm (slanginx built from this tree, port 18090):
- probe_multislot: concurrent_recycle4 PASS (4/4 second
  GETs 200), concurrent_pipeline2 PASS, recycle_churn8x5
  PASS bad=0/40, carry_after_churn PASS. SUMMARY 4/4.
- probe_cell5_counter: pipeline8x3 PASS bad=0/24,
  churn16x4 PASS bad=0/64, overflow70 PASS
  first_ok=70/70 second_ok=70/70. SUMMARY 3/3.
- seq128 burst: first=128 second=109 (pool cap 64 closes
  overflow idle connections, same shape as GT).
- seq3000 single-connection GETs: bad=0, RSS 16072 kB
  (no cursor growth wedge; cell4-era 256KiB/request bump
  leak class closed by allocator recycling).
- cell4 probe_gtdiff regression: 9/9 PASS.
- slanginx acceptance: FAIL count = 0 (49 checks).
- test_sci: 456 passed / 0 failed (cell5-testsci-2222.log
  TEST_RC=0; one 455/1 run was the tls-mtls load flake).

GT arm (25027, GT LLVM slanginx, accept_v2 substitution):
- probe_multislot: 4/4 PASS, readings identical to ours.
- probe_cell5_counter: pipeline8x3 PASS; churn16x4 PASS
  on rerun (first run hit a connection reset); overflow70
  first_ok=70/70, second_ok=28/70 then 34/70 across runs.

## Residuals

- Overflow second_ok count is claim-timing dependent on
  both arms (GT 28-34/70, ours 70/70 at 70 and 109/128 at
  128): both cap the idle pool at 64 per server and close
  overflow connections; GT's claim sweep claims fewer
  burst-idle connections before the probe's second round.
  Registered as a timing residual, not a semantic
  divergence: no connection is answered incorrectly, and
  overflow connections close cleanly on both arms.
- try_ready_v2 remains priced only via the accept_v2
  substitution (cell4 residual, unchanged).
- GT asm arm still cannot start slanginx (buffer_data
  &ptr returns ptr-to-ptr in GT asm link; cell4 pricing).

## Self-checks

1. Differential: GT LLVM arm ran the same probe_multislot
   and probe_cell5_counter; multislot readings identical,
   counter readings priced above.
2. Counterexamples: probe_cell5_counter covers
   pipeline8x3 (carry under concurrency), churn16x4
   (recycle churn), overflow70 (pool overflow); seq128
   burst prices the cap on ours.
3. Corpus hygiene: probe expectations are status-line
   based (200/EOF), not copied from current behavior;
   overflow expectation is first_ok only, second_ok
   recorded as a reading.
4. Harness in repo: test/nginx-cell5/probe_multislot.py,
   probe_cell5_counter.py, fmtwrite.sa; GT copies ran from
   /media/vdb/xiaohuoji-work/nginx-cell3-gt/ on 25027.
5. Claim surface: multi-slot recycle (concurrent_recycle4,
   churn), per-connection carry (concurrent_pipeline2,
   pipeline8x3, carry_after_churn), pool cap (overflow70,
   seq128), allocator recycling (seq3000 + RSS), SIGPIPE
   (churn with client resets in counter probe).
