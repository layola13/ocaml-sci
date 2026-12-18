# Segment P prep: longrun200 churn reset (muse 63694 ruling a)

Muse 63694 landed segment O at GT parity and ordered the
churn reset as its own segment. This file opens that segment
with the repro evidence gathered in the landing round
(2026-12-18 18:20 CST watch round).

## Repro (own VM, fresh server per arm, probe_gtdiff.py x6)

- O binary (test/nginx-cell10/slanginx-O, md5 efbfc7e3):
  longrun200 FAIL 3/6 (run1 bad=1, run2/run5
  ConnectionResetError 104), plus single-cell flakes
  pipeline_split (run3) and keepalive3 (run4, run5).
  Logs churn4_run1..6.log.
- N binary (slanginx/slanginx, md5 da04dc51): longrun200
  PASS 6/6, GTDIFF ALLPASS 6/6. Logs churnN_run1..6.log.
- Earlier pricing on 25027 (ov_lr_price.log): ours O 5/10
  runs reset, ours N 0/10, GT O 5/5, GT N 5/5.

## What the readings rule out

- Not a resource ratchet: during the O soak, server fds
  stayed 4 and RSS flat (3564 -> 3596 kB) across runs.
- Not the O app change itself: the 42f7abc probe runs only
  in the need_index + fs_len-fail branch; GET /hello.txt
  (the longrun200 target) never reaches it. The O .sa
  (41254 instr) vs N .sa (41801 instr) layout/timing shift
  exposes a pre-existing accept/claim/recycle race in our
  runtime at a low per-connection rate; the GT arm shows
  the same class at a higher rate (5/5 both heads).

## Next steps

1. Per-connection repro harness: loop separate-connection
   GETs with iteration index recorded, capture the exact
   failing iteration and whether the reset arrives before
   response head, mid-body, or after full response.
2. Server-side state at failure: slot/claim counters or
   strace around the failing connection (accept, recv,
   sendfile, close ordering; close with unread pipelined
   bytes is the prime RST suspect).
3. Differential vs N binary under identical harness to
   price whether the race is absent or only rarer on N.
4. Fix at the structural layer (claim/recycle ordering),
   then gates: longrun200 soak x20 clean, gtdiff, test_sci
   456/0, acceptance 49/0, silent 20/20, counter parity.
