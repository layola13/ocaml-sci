# Futex investigation (muse 62996)

Segment I booked (remote 27a75c4). Muse ruled: investigate the futex
rise first (strace -c had shown futex 0.47 -> 0.90/req CLK -> I1).

## Verdict: I1 did not raise futex

24k paired raw-strace runs (CLK,I1,CLK,I1 same window, c8):

| run | futex/req | poll/req | wall |
|-----|-----------|----------|------|
| CLK0 | 0.924 | 4.82 | 16.0s |
| I1-0 | 0.677 | 3.58 | 14.5s |
| CLK1 | 0.686 | 4.71 | 15.7s |
| I1-1 | 0.956 | 3.70 | 16.0s |

Means: futex CLK 0.805 vs I1 0.817; same-binary window swing
+/-0.14..0.28. Poll cut is real (-1.1/req). The earlier strace -c
delta was a counting artifact: -c misses blocking WAITs
inconsistently (raw line count 22181 vs -c 11353 on the same class
of run). Evidence: w1recFutex_probe24k.json, w1recFutex_probe.json.

## Composition

~85% of futex is rq_count herd WAIT/WAKE (segment C scan-token
handoff). Successful handoff pairs 0.25-0.36/req; WAKE returning 0
(woke nobody) 0.05-0.08/req; WAIT EAGAIN 0.034-0.04/req; task timer
ETIMEDOUT waits ~0.13/req. GT baseline9: 0.094 futex/req total, no
herd structure. I1 and CLK share all 27 futex call sites; the token
release already gates WAKE on herd_waiters > 0.

## Spin-then-park candidate: priced negative

Token cmpxchg failure spins 256 pause iterations (retry token, bail
to rq pop when rq_count > 0) before futex herdwait
(w1recFutex_spin-apply.py; emit_asm reverted after pricing).

ABBA price (window load 8-14, noted): c32 cpu +3.9%/+7.9% both
pairs, utime +0.012..0.014/1k spin burn, ctxt_vol not reduced; c8
split (-5.4%/+11%); 24k futex/req rose both pairs (I1 0.489/0.680
vs SPIN 0.665/1.006), handoff pairs increased. Mechanism: 32
workers contend for 1 token; spinning keeps more workers awake
cycling accept, so handoffs scale with awake workers (convoy).
Evidence: w1recFutex_spin_price.json.

## Options reported to muse

- A accept: futex ~0.8/req is token-handoff cost; I1 c8 cpu -8%
  vs CLK already nets it, and futex itself did not rise.
- B holder batching: token holder pushes extra ready fds to rq
  per tenure before release; attacks handoffs/req directly,
  larger change, needs a new segment ruling.
- C smaller spin bound (e.g. 32) reprice; mechanism argues weak.
