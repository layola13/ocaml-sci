# RESULT-NGINX-CELL10-63583 (segment O: no-index directory 403)

Muse 63583 booked segment N (ba04a398) and ordered a
self-taken new nginx completeness gap. Self-picked gap: a
directory without an index file, requested in slash form,
must answer 403 (nginx parity); both arms answered 404.
Muse 63694 ruled (a): land O at GT parity, churn reset as a
separate segment.

## Base defect (both arms, N head)

probe_dir403.py battery (18 cases, fixture/): ours
(probe_dir403_ours.json) and GT baseline9
(probe_dir403_gt.json) readings identical. No-index slash
forms /noidx/, /noidx/inner/, /empty/ answered 404 where
nginx answers 403; missing paths 404, index-ful dirs 200,
POST 405, traversal normalizes to the root index. Prep
commit 330805a.

## Fix (app layer)

slanginx src/main.sla commit 42f7abc on branch
xiaohuoji-o-dir403: the need_index 404 branch probes
directory-ness as dir + "/." and answers 403 on a hit,
keeping 404 for genuinely missing paths. Regenerated
slanginx-O.sa md5 a04483c795db88fa1497df89d9e599ed (41254
instructions, GT sla frontend via sa build direct after the
v1/v2 regen chain hit InvalidPermissionSet; gt_regen.sh,
gt_regen2.sh kept as the chain record).

## Differential and gates (checkpoint 48c34e3)

- dir403 probe differential vs GT: 20 cases, 0 diffs
  (probe_dir403_oursO.json md5 cad70b73117acbfb87b8a6da59b79055,
  probe_dir403_gtO.json md5 2ab7e8e86cb4a0d7b029e86042c71b6d,
  ov_probe_diff.log).
- test_sci 456 passed, 0 failed (ov_test_sci.log).
- acceptance 49/0 on rerun (ov2_acceptance.log).
- silent 20/20, stallrepro rc0, counter GT-class parity
  (ov_silent.log, ov_stallrepro.log, ov_counter_ours.log,
  ov_counter_gt.log).
- gtdiff: 8 PASS, only longrun200 FAIL
  ConnectionResetError (ov_gtdiff.log, ov2_gtdiff.log).

## Residual taken as its own segment (muse 63694 a)

longrun200 churn reset, priced in ov_lr_price.log: ours O
5/10 runs reset, ours N 0/10, GT O 5/5, GT N 5/5 on 25027.
The reset class exists on the GT arm at both heads, so O
lands at GT parity and the churn defect is priced and fixed
as the next segment, not folded into O.

## Landing

ocaml-sci branch xiaohuoji-nginx: prep 330805a, regen chain
df1383d, checkpoint 48c34e3, this RESULT commit on top;
slanginx branch xiaohuoji-o-dir403 head 42f7abc. Remote
heads read back after push (see relay report).
