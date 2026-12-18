# Retest 64033: same-window GT perf c8/c32/c50 (2026-12-18 20:07-20:12 CST)

Harness: test/nginx-cell8/retest64033.py (bench_cell8 primitives), keep-alive GET /hello.txt, 8s runs, ABBA pairs, every response byte-checked (status+body md5). Ours = slanginx-P md5 be7c7c70 (segment P landing, remote 8213fc92). GT = slanginx-gt-baseline9 md5 18d02f7f. Reference arm L2f = slanginx-ours-w1L2f (L2 landing binary) same window, 2 pairs.

## P vs GT (3 pairs, median)
- c8: ours 1798 rps cpu 0.740 s/1k | GT 3791 rps cpu 0.210 | rps ratio 0.474, cpu 3.52x | bad 0/0, err 0/0
- c32: ours 2096 rps cpu 0.627 | GT 3167 rps cpu 0.236 | ratio 0.662, cpu 2.65x | bad 0/0, err 0/7
- c50: ours 1657 rps cpu 0.807 | GT 3210 rps cpu 0.230 | ratio 0.516, cpu 3.51x | bad 0/0, err 0/16

## L2f reference (2 pairs, median)
- c8: ours 5368 rps cpu 0.129 | GT 3552 cpu 0.236 | ratio 1.512, cpu 0.55x | bad 0/0
- c32: ours 3917 cpu 0.165 | GT 3107 cpu 0.241 | ratio 1.261, cpu 0.69x | bad 0/0, err 0/4
- c50: ours 3603 cpu 0.185 | GT 3027 cpu 0.244 | ratio 1.190, cpu 0.76x | bad 0/0, err 2/13

## Verdict
Correctness held: bad=0 on every run both arms (per-response byte check); GT-side client err counts at c32/c50 are GT conn errors, ours ~0.
Performance: segment P binary regressed hard vs L2f same window (cpu/1k ~5x at c8: 0.740 vs 0.129). GT readings stable across both windows (cpu 0.21-0.25), so the regression is in the P binary, not the window. Bisect in progress: current emit_asm + N-era .sa (cell1/slanginx-main.sa f0bc8cbb) vs P .sa (test/nginx-cell10/slanginx-O.sa); P emit_asm diff vs L2 is confined to timeout/requeue paths plus find_sub guard, so the .sa regeneration route (N sab-chain regen f0bc8cbb replacing L2 .sa 2c725076) is the prime suspect.

Evidence: retest64033.jsonl (18 runs), retest64033_l2ref.jsonl (12 runs), retest64033_run.log.
