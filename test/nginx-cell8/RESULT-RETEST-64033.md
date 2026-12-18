# Retest 64033 + futex alignment fix (2026-12-18)

Assignment (muse 64033): same-window paired perf retest vs GT at
c8/c32/c50, report numbers, guard correctness.

## Retest verdict (segment P binary vs GT9)

Harness test/nginx-cell8/retest64033.py, keep-alive GET /hello.txt,
8 s runs, ABBA pairs, every response byte-checked. Ours =
slanginx-P be7c7c70 (segment P landing), GT = slanginx-gt-baseline9
18d02f7f. Medians of 3 pairs:

- c8: ours 1798 rps cpu 0.740 s/1k, GT 3791 cpu 0.210, ratio 0.474
- c32: ours 2096 cpu 0.627, GT 3167 cpu 0.236, ratio 0.662
- c50: ours 1657 cpu 0.807, GT 3210 cpu 0.230, ratio 0.516
- correctness: bad=0 on all 30 runs both arms; ours err 0,
  GT err 7/16 at c32/c50.

Same-window L2f reference (L2 landing binary, 2 pairs): c8 5368 rps
cpu 0.129, c32 3917/0.165, c50 3603/0.185 (ratios 1.51/1.26/1.19).
Segment P binary had regressed ~5x cpu vs L2f.

## Root cause

Bisect chain (all same-window, GT stable cpu 0.21-0.25):
current emit_asm + N .sa fast (c8 cpu 0.126); current emit_asm +
O .sa slow (0.59); N .sa + O handle_request spliced slow (0.62);
N .sa + frame pad 10432 fast (0.124); N .sa + O 403-probe block
excised slow (0.56-0.74); probe moved to own function fast, then
slow again after shrinking the probe by ~50 lines. Layout flips
the regime; the mechanism is futex alignment:

strace single-conn 2000 req: O build futex 484274 (242/req) vs
N build 152. futex trace: O build FUTEX_WAIT on 0x217944de
returns EINVAL; nm shows sa_task_state at 0x217944de in the O
build (2 mod 4, misaligned) vs aligned in the N build. App const
data ahead of .bss shifts the section start by a non-multiple
of 8 (O build sa_task_tab at 0x1792ed6 vs N 0x1792ec0), so
futex words land misaligned, WAIT returns EINVAL instantly, and
task-join waiters spin. The O segment's .sa regeneration changed
const layout and crossed the alignment boundary; any future
layout change could flip it back.

## Fix

lib/emit_asm.ml: emit .balign 8 before the futex-word .bss
arrays (sa_chan_head block, sa_task_state, sa_hs_scan_token
block). All intervening .skip sizes are multiples of 8, so the
three anchors keep every futex word 8-aligned under any app
const layout.

## Verification (O .sa + fixed emit_asm, slanginx-Pfix)

- nm: sa_task_state 0x217944e0, sa_task_tab 0x1792ed8,
  sa_hs_rq_count 0x21827398, sa_hs_scan_token 0x21826d58,
  sa_chan_head 0x16918d0 — all 8-aligned.
- Retest 3 pairs: c8 ours 5271 rps cpu 0.123 (GT 3700/0.214,
  ratio 1.425), c32 3708/0.167 (GT 3237/0.225, 1.146),
  c50 3712/0.174 (GT 3093/0.235, 1.200); bad=0 everywhere,
  ours err 0.
- dir403 probe diff vs GT-O: 0/20. churn 0/4000 x2.
  slowhead6 15/15 max 56 ms, drips EOF. test_sci 456/0.
  acceptance 49/0. gtdiff 10/0. silent 20/20. stallrepro rc0.
  counter parity.
- N .sa counterexample check with fixed emit_asm: see
  fix64033_ncheck.log (alignment + c8 reprice).

Evidence: retest64033.jsonl, retest64033_l2ref.jsonl,
retest64033_fix.jsonl, bisect64033*.log, fix64033.log,
fix64033_churn*.json, fix64033_slowhead.json,
test/nginx-cell10/probe_dir403_pfix.json.
