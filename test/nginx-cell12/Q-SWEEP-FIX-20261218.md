# Q sweep fix landing (muse 64481 ruling a, watch round 2026-12-18 22:22 CST)

## Root cause correction
The 5589d79e no-serve defect was NOT Lh_now_ms register clobbering.
The sweep source (emit_asm md5 4edbf339) placed `.Lh_acc_allocbuf_fresh:`
immediately after `.Lh_acc_allocbuf:`, and the fresh block ends with
`jmp .Lh_acc_allocbuf` — an infinite fallthrough loop on every
allocbuf entry (fresh accept fallthrough, carryscan fallback, and
carrytake-null all reach it). Workers spun in the loop and never
served; clients piled up in CLOSE-WAIT. This matches the HOLD
counterexample exactly (accepts, never responds).

## Register audit (muse 64481 asked for call-site register safety)
Lh_now_ms clobber set, all paths: rax/rcx/rdx/r10 fast path;
r8/r9/r11/rdi/rsi added on calibration and clock_gettime paths
(syscall also destroys rcx/r11). Preserved: rbx, rbp, r12-r15.
- Lh_acc_scanbody call: entries (tokgo fallthrough, polltimeout,
  post-poll rescan, tryrescan) carry no live clobbered register;
  rcx/rdx/rax are reloaded from [rsp+240] immediately after, r13/r14
  are set after, r15 is preserved. Safe.
- Lh_acc_allocbuf2 call: rcx/rax dead at entry (slot free store
  done), rdi/rsi dead (setsockopt done, reloaded in recvgo),
  r15 preserved, downstream state is memory-resident. Safe.
- Lh_acc_recvloop call: loop state is memory-resident
  ([rsp+32]/[rsp+40]/[rsp+56]/[rsp+64]) plus r12 (preserved).
  Chunked re-entries (r8/r9/r10 live mid-parse) reparse from
  [rsp+40] via Lh_acc_checkchunked after every recv, so the
  clobber is not observable. rdi/rsi/rdx/r10/r8/r9 are all set
  fresh in Lh_acc_recvgo. Safe.
- Wrapper (Lsv2) call: rbx/r12 copies are made before the call,
  r15=now is the intended result, loop registers set after. Safe.
No register save/restore change was needed; the fix is the
fallthrough below.

## Fix
- emit_asm md5 afb4dbe34420b9b1e7c235ad8bf47764 (247 insertions,
  3 deletions vs HEAD 0571d55): `.Lh_acc_allocbuf:` now jumps to
  `.Lh_acc_allocbuf_body:` (the [rsp+248] recycled-claim check);
  fresh/fresh2 zero [rsp+336] then enter body/allocbuf2.
  Entry semantics verified: fresh accept ([rsp+248]=0) zeroes and
  arms; carrytake with carried deadline ([rsp+248]=1, [rsp+336]
  set from slot) preserves; carryscan fallback zeroes and arms.
- Binary slanginx-Q md5 ce87f6ba176431d3953846304e14fac7
  (dune rc=0, build-asm rc=0, deterministic rebuild).

## Gates (this round, binary ce87f6ba; log qs_fix_gates.log md5 df4fbacf)
- Isolated smoke (qs_iso, port 18193): plain 200, range 206, root 200.
- Range differential vs GT baseline probe_range_gtQ2.json:
  22 cases, 0 diffs; probe_range_oursQfix.json md5 6811b5e6,
  byte-identical to GT json.
- test_sci: 456 passed, 0 failed (qv_test_sci.log md5 7912a6f1).
- acceptance: 49 pass, 0 fail (qv_acceptance.log md5 7f81f9f5).
- gtdiff: 10 pass, 0 fail (qv_gtdiff.log md5 7d0a8258).
- silent: ours silent_closed=20/20, GT 20/20 (qv_silent.log md5
  0bee6b3c). Pre-sweep ours was 0/20; the sweep closes silent
  conns at the 1s head deadline.
- stallrepro: rc=0, fresh conn during stall served.
- counter: ours classes GT-equal on all four classes
  (oversized_head closed-reset, drip_feed closed-reset wall 1.1s
  vs GT 0.1s, conn65 served, pipeline_burst served-50).
- churn: 0/4000 x2 (qv_churn.json md5 ce7ef01f, qv_churn2.json
  md5 6a9f258c; fds flat at 6, rss flat). One intermediate churn
  attempt lost its server to a launch-form harness artifact
  (no core, no crash output, server log clean); the rerun with a
  script-launched server completed 0/4000 with the server alive
  throughout (qs_fix_churn2b.log).
- slowhead: normal 20/20 max 133ms; slow outcomes 5 eof at
  0.97-1.09s + 1 survived_drip at 8.03s (qv_slowhead.json md5
  37d664f9).

## Residuals (registered, not landing blockers per muse 64402)
- slowhead 1 drip escape persists with the same shape as the
  pre-sweep Q landing: the survivor routes through the plain
  accept path ([rsp+848]=0) where the try-path deadline enforce
  does not apply. Drip escape remains the separate segment
  registered under muse 64402.
- counter drip_feed wall 1.1s vs GT 0.1s: class equal
  (closed-reset), ours closes at the 1s head deadline.

## Self-checks
1. Differential: range 22/22 byte-identical vs GT json; silent
   20/20 = GT; counter classes GT-equal; gtdiff 10/0.
2. Counterexamples hunted: silent (never-readable) now closed
   20/20; drip-feed closed-reset; oversized head closed-reset;
   churn fd/rss slopes flat over 4000x2; slowhead escape priced
   above as residual, not hidden.
3. Corpus hygiene: GT range json is the 25027-regenerated
   baseline from the Q landing, unchanged this round.
4. Harness in repo: run_gates_q.sh + probe_range.py +
   cell8/cell11 probes, all under test/ in this repo.
5. Claim surface: sweep claims silent-deadline closure (silent
   20/20 probe), try-path drip bound (counter drip_feed +
   slowhead 5 eof at ~1s probes), no serving regression
   (range differential + acceptance + churn probes).
