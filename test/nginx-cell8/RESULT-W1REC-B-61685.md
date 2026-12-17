# W1 recovery segment B (muse 61685): B1 same-index parking, B2 single poll array, B3 claim/repark race fix

Date: 2026-12-18. Machine: assistant VM (ocaml-sci, branch xiaohuoji-nginx). GT: sci LLVM slanginx on 25027 / local GT arm.

## Pricing (13055b5)
Per-request CPU ours 0.232 vs GT 0.158 s/1k at c8; head-parse slope ~0 (bighead priced out); gap grows with conns (0.020 c1 -> 0.102 c32), claim scan dominant. strace: poll 5.4/req, clock_gettime 1.72/req, ctxt 4.5 vs GT 1.9.

## B1 same-index parking (6138b11)
Sentinel claim, carry in slot index, publish fd+1; O(1) carry reads in accept_try/try_ready scans; post-claim verify reparks ABA losers; carrytake slot fast path with scan fallback. W1 ratio 0.806 (3492 vs GT 4333), CPU/1k 0.224 vs A3 0.232, silent 20/20 both arms, bad=0.

## B2 single poll array scan + B3 race fix (this landing)
B2 gates were green but a W1 stall counterexample appeared: fd leak race in B1 claim/repark vs parker sentinel (reported to muse, sent 61758). B3 fix: claim sentinel -3, cmpxchg repark, free-slot after publish ordering.

## B3 verification (w1recB3_build_verify.log, DONE 22:24:39)
- stallrepro 3 rounds: stalled=False, errs all 0 (counts ~39-40k per client, w1recB3_stallrepro1-3.log)
- test_sci: 456 passed / 0 failed (w1recB3_test_sci.log)
- acceptance: pass=49 fail=0 (w1recB3_acceptance.log)
- gtdiff: pass=10 fail=0 (w1recB3_gtdiff.log)
- W1 paired: ours 3426/3395/3529 rps vs GT 4115/4146/4390 rps (ratio ~0.82), bad=0 both arms
- price: c1 ours cpu 0.1783 vs GT 0.1750 s/1k (near parity); c8 ours 0.2338 vs GT 0.1595; c32 ours 0.2709 vs GT 0.1815 — residual gap grows with conns, priced in claim/ctxt path (ctxt/1k ours 3749-5223 vs GT 1664-1845)

## Landing
muse 61761: land after B3 all-green. This commit lands B2+B3 (lib/emit_asm.ml) with evidence above. Residual: c32 CPU gap 0.089 s/1k priced, not claimed closed; next segment candidates are ctxt reduction in the claim path.
