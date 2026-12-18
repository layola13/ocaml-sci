# W1 recovery clock segment (muse 62873) — clock_gettime residual

## Change
- lib/emit_asm.ml: sa_time_instant_ns stub now runs a rdtsc fast
  path calibrated once against CLOCK_MONOTONIC (16ms window,
  lock-guarded, hz/tsc0/ns0 in sa_ti_* slots), with the original
  raw-syscall body preserved as .Lti_sys fallback (negative
  delta or uncalibrated). Monotonic semantics unchanged.
- sa_time_unix_s/ms/ns stay on syscall: wall clock may step and
  they are not on the W1 hot path (1.56/req was instant_ns:
  merged_now_second per request + supervisor tick).

## Counterexample probes
- w1rec-clock-probe.sa (exit-code probe, no http runtime):
  120ms and 60ms sleep deltas in band, 200k samples
  non-decreasing, 1M calls < 100ms. Exit 0.
- strace on probe: 144 clock_gettime for 1.2M calls
  (calibration window only).
- strace on slanginx W1 c8 24k req: 0 clock_gettime lines
  (was 1.56/req at H close).
- repro_counter classes identical ours vs GT (drip_feed
  closed-reset, pipeline_burst served-50; only wall differs).

## Gates (w1recClock_verify.log, binary a9781f3b)
- test_sci 456 passed / 0 failed
- acceptance 49 PASS / 0 FAIL
- gtdiff 10 PASS / 0 FAIL
- silent ours 20/20 closed, normal served (GT class)
- stallrepro rc=0

## Price (w1recClock_price.json, ABBA vs H binary d0837588, bad=0)
- c8 cpu CLK 0.1833/0.1888 vs H 0.1862/0.1888 (-1.6% / 0.0%)
- c32 cpu CLK 0.2306/0.2413 vs H 0.2275/0.2432 (+1.4% / -0.8%)
- Reading: syscall elimination is real (strace 1.56 -> 0/req)
  but its cpu effect (~0.5us/req) sits inside this VM's noise
  band; no regression beyond band in either pair order.
  Load at price start 2.97 noted.
