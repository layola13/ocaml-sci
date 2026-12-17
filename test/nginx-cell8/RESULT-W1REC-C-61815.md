# W1 recovery segment C (muse 61815): claim ctxt reduction v2 (futex parking)

Date: 2026-12-18. Machine: assistant VM (ocaml-sci, branch xiaohuoji-nginx).

## Change
v2 futex parking in the claim path (lib/emit_asm.ml, +127/-3): parked workers wait on futex instead of poll/sleep scan churn, cutting context switches in the recycled-claim path.

## Gates (w1recC_verify2.log, VERIFY DONE)
- stallrepro 3/3 no stall
- test_sci 456/0, acceptance 49/0, gtdiff 10/0, silent 20/20, counter parity both arms

## Pricing (w1recC_price2.log vs B3 w1recB3_price.log)
- c8: cpu_s/1k ours 0.2304/0.2108 (B3 0.2338/0.2325), ctxt/1k 3092/2783 (B3 4936/3749) — ctxt down ~30%
- c32: cpu 0.2559 (B3 0.2709), ctxt 3310 (B3 5223)
- c1: cpu 0.1967 vs GT 0.1750 (near parity, unchanged class)
- utime/stime split (w1recC_split.json): gap is userspace — utime/1k ours ~0.099 vs GT ~0.035 at all conns; stime near parity (0.128-0.160 vs 0.120-0.128). The remaining gap is not syscall/ctxt cost but userspace work per request.

## Residual / next
Userspace utime gap ~0.064 s/1k priced, not claimed closed. rdtsc phase instrumentation built (w1recC-prof3-patch.py, profbuild9) to locate the userspace phase (claim scan vs head parse vs send path); phase run is the next step, then a targeted segment.
