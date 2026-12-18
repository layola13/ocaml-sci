# Segment J: holder batching (muse 63026 ruling b)

## Change

The H2 holder batching existed but capped at 2 rq pushes per token
tenure (rsp+1464 at three sites: build-loop qpush_b, ready-loop
qpush_r, fresh loop), each push doing its own futex WAKE(1).

J2 (landed): cap 2 -> 16; per-push WAKEs removed; token release
sites WAKE (pushes+1) waiters in one futex call. Pushes always exit
via a release site (pushes require an own claim first, so tenure
ends at serveown/accepted), so no queued fd loses its wakeup;
stallrepro + silent confirm.

## Price (same-window, w1recJ_price.json)

24k raw-strace futex/req c8: I1 1.010/0.974, J1 (cap16 only)
0.647/0.897, J2 0.603/0.802. J2 WAKE-returns-0 collapsed
2206/2203 -> 142/397; multi-wake calls 1286/1694. Poll/req I1
3.72/3.71 -> J2 3.35/3.60.

CPU c8: J2 vs I1 -11.2%/+1.5% pairs (ctxt_vol 1930 vs 2872 pair0);
c32 neutral within +/-3% window variance. J1 priced between.

## Gates (J2 binary f0daaf9a, w1recJ2_verify.sh)

test_sci 456/0, acceptance 49/0, gtdiff 10/0, silent 20/20 = GT,
stallrepro rc0, counter parity (oversized/drip/conn65/pipeline all
GT class), pipefin identical to baseline (pre-existing pipe+FIN
gap unchanged).
