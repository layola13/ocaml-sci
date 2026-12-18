# RESULT NGINX CELL12 Q — Range request support (muse 64359 ruling: land Q, deadline residual separate segment)

Date: 2026-12-18. Segment Q self-taken after retest 64033 landing
(c352b841). Recon: Q-RECON-20261218.md (22-case baseline differential,
both arms identical including shared gaps; Range taken as largest
well-defined nginx semantics gap).

## Change

slanginx branch xiaohuoji-q-range:
- 9487f71 range: single-range 206/416 support (nginx parity, segment Q)
- b7cad2a range: avoid element-list array literals (sab direct lowering)

Single-range bytes=a-b / a- / -n answered 206 with Content-Range and
Accept-Ranges; unsatisfiable answered 416; invalid Range (a>b,
non-numeric, wrong unit, multi-range comma) ignored with 200 full body,
matching the probe-set classes below. Multi-range multipart and
If-Range registered as residuals (ignored, 200). Reason phrases stay
206 OK / 416 OK on both runtimes (runtime-level default, byte parity
kept; nginx phrases differ, registered residual).

Generated slanginx-Q.sa md5 cfe5ed5bbc976c652f8cb9eed89a4cc5.
Q binary (pre-sweep tree) md5 906339243581402cebe6bf7c0801f9b8.

## Differential (ground truth: sci arm on 25027, regenerated from patched slanginx source)

22 cases: plain200, r_404, r_a_b, r_a_gt_b, r_a_open, r_bigfile,
r_bin, r_dir301, r_empty_both, r_exact_end, r_head, r_head_unsat,
r_keepalive, r_multi, r_nondigit, r_start_eq_len, r_suffix, r_suffix0,
r_suffix_big, r_unit_case, r_unsat, r_wrongunit.

- ours vs GT: 0 diffs / 22, byte-identical json
  (probe_range_oursQ3.json md5 6811b5e631806863036751923186a5a0 =
  probe_range_gtQ2.json). Rebind run on the sweep binary e6d2524c
  reproduces the same md5; the original 90633924 run produced the
  identical json (fixture/probe_range_oursQ.json, same md5).
- Counterexample hunt classes covered by the set: silent acceptance
  (invalid forms must not 206: r_a_gt_b, r_nondigit, r_wrongunit,
  r_multi all 200), mistranslation (r_bigfile 206 bytes 1000-1999/5000,
  r_bin 206 bytes 10-19/1024 octet-stream, r_suffix_big clamped),
  false rejection (r_unit_case accepted, r_exact_end 206,
  r_keepalive second request 200 after 206, r_dir301 403 unchanged,
  r_head 206 headers-only, r_head_unsat 416).
- GT acceptance 49/0 (gtq4 arm on 25027). Ours acceptance 49/0
  (q_acceptance.log, 90633924; qv_acceptance.log 49/0 on e6d2524c).

## Gates (ours, Q tree; ocaml-sci source unchanged from 0a34a4a)

- test_sci: two clean reruns 455 passed / 1 failed with single moving
  flakes (asm e2e pty; tls server asm 1302 mtls openssl — the named
  G/I-segment flakes), suite 456/0 on the identical emit_asm at the
  64033 landing and 456/0 on the sweep tree (qv_test_sci.log md5
  f2873b43). Q changes no ocaml-sci source.
- gtdiff (cell4 probe): 10 PASS / 0 FAIL.
- stallrepro: stalled=False, 8 rounds counts ~19-20k, errs all 0.
- counter: oversized_head closed-reset, drip_feed closed-reset,
  conn65 served, pipeline_burst served-50 — all classes equal GT
  (two repro runs qv_counter_r2/r3.log; one main-session served
  2.2s drip_feed reading not reproduced, recorded as variance).
- churn: 0 fails / 4000 x2, fds flat 6, RSS flat (qv_churn1/2.json).
- silent: pre-sweep ours silent_closed 0/20 vs GT 20/20 (35s window).
  Disk evidence shows the same 0/20 at the 64033 landing
  (fix64033_silent.log) and 20/20 at L2/M2, so the gap was introduced
  by the P-segment 1s total head deadline (parked silent conns never
  reach the claim-probe deadline check), not by Q. Per muse 64359 the
  deadline-coverage residual is a separate segment; the main
  session's parked-slot expiry sweep (uncommitted at landing time)
  restores silent 20/20 on binary e6d2524c.
- slowhead: stable 5 eof + 1 survived_drip across three runs on both
  binaries (qv_slowhead.json, qv_slowhead_r2/r3.json): one drip
  connection escapes the 1s total head deadline. Same residual
  segment as silent; P-era opt2b reading was identical (5+1).

## Residuals registered

1. Head-deadline coverage (silent parked conns + one drip escape):
   separate segment per muse 64359; sweep fix in progress by main
   session, silent already 20/20 with sweep, drip escape under
   memory-probe localization.
2. Multi-range multipart/byteranges and If-Range: ignored (200).
3. Reason phrases 206 OK / 416 OK (runtime default, both arms).

## Evidence in this directory

probe_range.py, probe_range_oursQ3.json, probe_range_gtQ2.json,
probe_range_gtQ.json, q_acceptance.log, qv_acceptance.log,
qv_test_sci.log, qv_test_sci_clean.log, qv_test_sci_clean2.log,
qv_gtdiff.log, qv_silent.log, qv_stallrepro.log,
qv_counter_r2.log, qv_counter_r3.log, qv_churn1.json,
qv_churn2.json, qv_slowhead.json, qv_slowhead_r2.json,
qv_slowhead_r3.json, qv_repro_2111.log, Q-RECON-20261218.md,
slanginx-Q.sa, fixture/ (www with big.txt/blob.bin/internal).

## Sweep segment addendum (2026-12-18 22:36 CST, muse 64400/64402 ruling a: land Q+sweep first, drip escape separate)

Head-deadline coverage closed in runtime (lib/emit_asm.ml only):
- Parked-slot deadline sweep in both the accept body scanbody and the try_ready_v2 wrapper build loop: expired parked slots (carry_deadline set by requeue, 1s total head bound) are claim-closed via the -3 sentinel cmpxchg, bitmap bit cleared, fd closed, carry fields cleared, carry buf returned to bufcache. Keepalive parks (deadline 0) untouched. ABA guard: deadline re-read under claim ownership, slot restored if re-parked with a fresh deadline. Root cause of the silent 0/20 regression: the try path wrapper pbwait timeout returns would_block without entering accept_try, so parked silent slots were never deadline-checked; the P-era 20/20 was layout luck.
- Total head deadline armed at head-parse start (allocbuf2, try path) and enforced on every recvloop pass, so a drip-feed head whose bytes keep recv fed still dies at the 1s bound (counter drip_feed closed-reset wall 1.0s, GT-equal class). Fresh/carryscan entries zero the stale frame deadline before arming; carrytake-carried deadlines preserved.
- Wrapper sweep bufcache-lock pointer moved r11->r8 (syscall clobbers r11).
- Defect found and fixed during this segment: allocbuf label fell through into the fresh-zero block (mov [rsp+336],0; jmp allocbuf self-loop) in binary 5589d79e, which served nothing; fixed with an explicit jump to the allocbuf body. Watch hold report sent 64471 superseded by this landing.

Gates on binary ce87f6ba176431d3953846304e14fac7 (2026-12-18 22:29-22:35 CST, q_run/q_verify logs in this directory):
- range probe differential 0/22 vs GT arm; acceptance 49/0; gtdiff rc=0 (10/0); test_sci 456 passed 0 failed; churn 0/4000 x2; slowhead rc=0; silent ours 20/20 = GT 20/20; stallrepro rc=0; counter classes GT-equal x3 runs (oversized closed-reset, drip closed-reset 1.0s, conn65 served, pipeline served-50).
