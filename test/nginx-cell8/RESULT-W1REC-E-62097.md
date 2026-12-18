# W1 recovery segment E (muse 62097): accept scan reduction (E4)

Date: 2026-12-18. Machine: assistant VM (ocaml-sci, branch xiaohuoji-nginx). Baseline: segment D remote f000e6ef.

## Pricing (prof7b, w1recE_prof7b.json)
scan_total 36.2us/req: herd futex 11.5us, pollwait_cpu 6.2us, carry_alloc 8.8us, recvparse 8.2us.

## Change (E4, lib/emit_asm.ml)
Parked bitmap + token-free direct claim in the accept scan path, cutting herd futex wakeups and full-pool scans.

## Gates (w1recE4_verify2.log, VERIFY2 DONE)
- stallrepro 3/3 stalled=False, errs 0
- test_sci 456/0, acceptance 49/0, gtdiff 10/0, silent ours 20/20, counter parity

## Price (w1recE4_price.log, paired vs D1)
- c8: neutral — pair0 E4 cpu 0.2533 vs D1 0.2175 (worse), pair1 E4 0.2108 vs D1 0.2179 (better); rps mixed. No c8 win claimed.
- c32: marginal win — cpu 0.2402/0.2427 vs D1 0.2475/0.2642, rps 3148/3114 vs 3062/2903.
- ctxt unchanged class (~2800-3400/1k both arms).

## Residual
Accept scan cost reduced at c32 only; c8 neutral within pair variance. GT-arm rerun still blocked by host AVX512 SIGILL (GT classes on record from C; gt_acceptance.log on 25027 from cell4 era). Remaining userspace gap priced in sendto/sendfile phases (D prof6) and stime ~0.13-0.15 s/1k.
