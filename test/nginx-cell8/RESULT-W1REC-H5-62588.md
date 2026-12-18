# W1 recovery H (muse 62588) — H5 priced, options for ruling

## Path taken
- H1 spin+transfer: priced negative (vol unchanged, utime up).
  Checkpoint 4ded8b4.
- strace localization: futex 1.63/req, poll 5.37/req vs GT
  futex 0.09/req (w1recH_strace_g1.txt).
- H2 ready queue (spinlock ring): c8 cpu -5.6/-8.8%, vol
  1943/2268 vs G1 2632/2802; c32 vol +11%, cpu +2/+4%.
  Stall found+fixed: own flag not reset on serve-phase
  scanpool re-entry (holder queued new claims, served stale fd).
- H3 lock-free Vyukov ring: c8 win lost (vol back to G1 level).
  Queue usage identical (4603 vs 4750 pops/24k): H2 c8 win came
  from futex-EAGAIN busy loop acting as spin, not the queue alone.
- H4 = H2 + pop count fast-path: c8 vol -6/-9%, c32 still bad.
- H5 = H4 + extras cap 2/tenure: below.

## H5 price (w1recH5_price.json, ABBA vs G1, bad=0)
- c8 cpu 0.1921/0.1879 vs G1 0.1942/0.1983 (-1.1/-5.2%)
- c8 vol 2566/2448 vs 2644/2751; rps +3.3/+8.7%
- c32 cpu 0.2298/0.2292 vs 0.2263/0.2285 (neutral)
- c32 vol 3272/3467 vs 3350/3063; inv 753/766 vs 537/528
- inv ctxt consistently +150..240/1k in all H variants
  (wake bursts preempted on 1.5-CPU VM)
- stallrepro 45s: stalled=False errs all 0

## Residuals / options
- GT vol 1636-1683/1k still below H5 c8 2448-2566.
- Residual raw clock_gettime 1.56/req (strace) not yet priced.
- Options: (a) land H5 as c8 win / c32 neutral; (b) cap=1
  variant pricing; (c) close H, keep G1, next segment on
  clock_gettime sites or accept/parse utime.

## cap1 variant priced 2026-12-18 12:33 round (option b evidence)
- Patch: extras cap cmp [rsp+1464],2 -> 1 at 3 emit sites.
  Binary slanginx-ours-w1H5cap1 md5 c2debac39f07fd36c7c7619b8809fc6c.
- Same-window 3-arm ABBA (w1recH5cap1_price.json md5
  8e09c1e5fc8f915c4f910270208d2c66), bad=0 all cells:
  c8 cpu cap1 0.1963/0.1946 vs cap2 0.1850/0.2000 vs G1
  0.2017/0.2004; cap1 vol 2539/2510 lowest of three.
  c32 cpu cap1 0.2331/0.2429 vs cap2 0.2398/0.2387 vs G1
  0.2331/0.2258 (neutral band); inv +130..230 vs G1 persists
  in both caps.
- stallrepro 45s cap1: stalled=False errs all 0
  (w1recH5cap1_stallrepro.log).
- Reading: cap1 dominates cap2 on vol and c32 cpu, c8 cpu
  within noise of cap2; if H lands, cap1 is the better cap.
  Landing still muse ruling (a/b/c from 62724).

## Landing (muse 62753 ruling a) + counterexample fix
- Full gates on cap2 tree found silent 19/20 (G1 20/20):
  last silent conn stranded in ready queue because
  try_ready readiness (listen+parked poll) never sees
  queued fds; all workers returned would_block and
  nobody popped. Fix 3ca8686: readiness includes
  rq_count (poll0 + post-poll-block recheck).
- Gates on fixed binary d0837588: stallrepro 3/3 clean,
  test_sci 456/0, acceptance 49/0, gtdiff 10/0,
  silent 20/20=GT, counter parity.
- Reprice (w1recHfix_price.log): c8 cpu split vs G1
  (0.1862/0.1942 vs 0.1875/0.1850), c32 +3-5% band;
  fix cost is one load per try_ready call.
