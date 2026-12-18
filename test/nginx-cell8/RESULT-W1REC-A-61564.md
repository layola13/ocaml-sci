# W1 recovery option A — poll-block worker (muse 61564)

## Change
`sa_http_server_try_ready_v2` poll-blocks on listen+parked fds for up to
min(parse_ms,50)ms instead of returning would_block into the caller's
nanosleep+scan cycle (lib/emit_asm.ml .Lsv2_acc_pb*; interp mirrors the
wait bound). Readiness goes to accept_try, which rescans and claims;
timeout returns would_block. Two structural companions, both found by
counterexample during this segment:

1. accept_try try-path rescan exit: tryrescan (1ms listener poll) and
   pollwait (10ms) timeouts now return would_block on the try path
   (.Lh_acc_would was a dead label; the rescan loop had no exit, so a
   race-losing worker entering accept_try after the poll-block wakeup
   never returned to its loop). Plain accept keeps looping.
2. Task settle at poll-block: .Lsv2_acc_pbwait calls .Lsa_task_settle
   before blocking, mirroring the accept body entry. Without it a
   freshly spawned worker marks settle only at its first sleep_ns
   several 50ms poll cycles later; sequential spawns delayed the
   supervisor log drain by 4-6s and acceptance stopped the server
   before any access log was written (42/7, all access-log lines).

## Pricing (paired same-window, bench_cell8.py)
- Step2 binary (slanginx-ours-w1), window 20:33: ours 3007/3113/3125,
  GT 4298/4330/4363, ratio 0.712 (w1recA_w1_step2.jsonl md5 80919cba)
- A binary, same window: ratio 0.797 and 0.802 (w1recA_w1.jsonl,
  w1recA_w1_repeat.jsonl)
- A3 binary (final, md5 6ee414a6): ours 3361/3336/3545, GT
  4343/4358/4359, ratio 0.784, bad=0 (w1recA3_w1.jsonl md5 952dac61)
- W3 newconn A3: ratio 0.836, bad=0 (w1recA3_w3.jsonl)
- W5 conc64 A3: ours ok 2950/2800 err 5/8 bad=0 vs GT ok 2700/2442
  err 25/32 (w1recA3_w5.jsonl)
- Mechanism sample: ours nanosleep share 20.6% -> 2.1%, poll(50ms)
  13.9% (w1recA_sample.json md5 bf611d53)

## Counterexamples and gates (A3)
- silent: ours 20/20 closed, normal 0.0s; GT identical
  (w1recA3_silent.log)
- acceptance: 49 PASS / 0 FAIL (w1recA3_acceptance.log, 99 lines);
  the intermediate A/A2 builds failed 42/7 on access-log lines,
  root-caused to the settle delay above and fixed in A3
- test_sci: 456 passed; 0 failed (gate_test_sci.log md5 7912a6f1,
  637 lines)
- gtdiff: 10 PASS / 0 FAIL (gate_gtdiff.log)
- ws7: match=54 diff=0 fail=0 (gate_ws7.log)
- ws6b: 7/8, opcode3_frame FAIL — identical 7/8 on the pre-A
  baseline source (stash differential this segment), pre-existing;
  ws6c probe argv harness error also pre-existing

## Residual
W1 ratio 0.78-0.80 vs GT; remaining gap is no longer wakeup
quantization (nanosleep 2.1%). Next pricing target if muse wants it:
per-request path cost (accept_try claim scan + head parse) vs GT.
