# Segment Y: RFC850/asctime HTTP-date parsing

Binary: slanginx-Y4 md5 8fe934cc252cd0234654db8744a0e6bd, built from
slanginx-Y4.sa md5 2d141f0416942308bae1f62829c7dd90 (slanginx
377698b) with ocaml-sci emit_asm at segment X head. GT: real
nginx 1.24.0 (Ubuntu) readings in y_gt.json / y2_gt.json.

## Changes (slanginx only)

- cond_http_date_parse now tries IMF-fixdate, RFC850, and
  asctime for If-Modified-Since, If-Unmodified-Since, and
  If-Range (was IMF only, the segment S residual).
- RFC850: full or abbreviated weekday, DD-Mon-YY, two-digit
  year window >= 70 -> 19xx else 20xx (nginx), zone suffix
  optional/unchecked, weekday name not cross-checked.
- asctime: Www Mon day HH:MM:SS YYYY; day field skips spaces
  then 1-2 digits (space-padded, zero-padded, extra spaces);
  trailing GMT tolerated.
- IMF-fixdate: trailing zone name now optional/unchecked
  (GMT, UTC, or absent all parse, as nginx).

## Differential vs real nginx

- probe_y (22 cases): IMS/IUS/If-Range in all three formats,
  exact/past/future, short weekday, no-GMT, asctime+GMT,
  lowercase rejected: 0 diffs.
- probe_y2 (15 counterexamples): year window 69/00, day
  padding variants, UTC suffixes, bad month, day 32, hour
  24, 1-digit 850 day, lowercase forms: 0 diffs.
- Counterexamples caught before landing: asctime extra
  space before day (fixed), IMF without GMT / with UTC
  (fixed).

## Gates

- acceptance ours 49/0 (y_acceptance4.log); GT arm 49/0
  after syncing the full slanginx src tree to the GT repo
  (an earlier 47/49 was a stale pre-W webpath.sla on the GT
  side, not a code divergence).
- cond2/sfix regressions 0 status diffs vs S-landed
  readings; churn 0/4000.
- test_sci unchanged (no emit_asm change in this segment).

Residuals: HEAD-412 keep-alive close, >16MB chunked,
proxy 405, assets fixture-config case.
