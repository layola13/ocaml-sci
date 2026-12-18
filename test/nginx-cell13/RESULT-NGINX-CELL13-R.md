# Segment R (slowhead drip, muse 64550) landing

Date: 2026-12-18 23:05 CST. Runtime-only change (lib/emit_asm.ml):
the 1s total head deadline is now armed and enforced on the plain
accept path as well as the try path (removed the [rsp+848] gates at
allocbuf2 arm and recvloop enforce; sweep segment mechanism reused,
no second deadline system).

Baseline (ce87f6ba): slowhead ours 4 eof + 2 survived_drip vs GT 6/6
eof; survived drip conns stranded fds (r_strand). GT deadline probe
(rx_deadline_probe.py, rx_gt_deadline.json): GT close timing is a
claim-path race (0.4/0.6s completions served, others closed
0.1-0.85s); no deterministic GT total deadline exists to align
per-case, so parity is by class at the P-priced 1s bound.

Gates on binary 621994402f8c2dcdfc7cf674985d911d (q_run rebuild):
- slowhead: 6/6 eof at 0.96-1.02s, normal 15/15
- drip_extra: head_complete_0.9s served 200 (registered GT-race
  residual: GT race-closes some 0.9s heads but serves 0.4/0.6s
  completions), head_complete_1.5s closed, slow_body closed 0.6s
- range probe differential 0/22; acceptance 49/0; gtdiff rc=0
- churn 0/4000 x2; silent 20/20 both arms; stallrepro rc=0
- counter classes GT-equal (drip_feed closed-reset 1.1s)
- test_sci 456/0 on clean serial rerun (first q_verify run showed
  5 dtls openssl e2e failures under concurrent watch-round load;
  priced as load flake after clean 456/0 rerun, /tmp/r_test_sci2.log)

Evidence: rx_scope_prep.md, r_base_*.json, rx_gt_deadline.json,
/tmp/r_slowhead.json, /tmp/r_drip.json, q_run/q_verify logs
(test/nginx-cell12).
