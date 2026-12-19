# Segment X (muse 65526): Server/Date headers and header order

Binary: slanginx-X5 md5 7867ba3a2700aee97f8092b8167acbdf, built from
slanginx-X.sa md5 208acbfac9dac44337a6dce7564d69d3 (slanginx 5884d48)
with ocaml-sci emit_asm at this commit. GT: real nginx 1.24.0 (Ubuntu)
readings in x_gt.json .. x5_gt.json.

## Changes

- Runtime head builder (emit_asm.ml): every response carries
  Server: nginx/1.24.0 (Ubuntu) and a live Date (IMF-fixdate);
  header order Server, Date, Content-Type, Content-Length, Location,
  Last-Modified, Connection, ETag, Accept-Ranges (200 only),
  Content-Range; header names Title-Case; extras reordered into
  slots; canned 400/414/505/501 and 101 heads carry Server/Date too.
- 100-continue (slanginx 5884d48 + runtime): request body discarded
  after file lookup, before conditionals, so 200/206/304/412/416
  carry the interim 100 head while 403/404/405 do not; chunked
  bodies fully decoded/discarded, pipelined requests stay alive
  (probe_gtdiff8 pipeline_chunked expectation updated to match).

## Differential vs real nginx

- x: 37 cases, 2 diffs (ka2, ka_err2: second response Date second
  crossed between arms; lengths equal 251/407, heads identical
  after Date normalization)
- x2: 26 cases, 0 diffs
- x3: 11 cases, 0 diffs (100-continue shapes)
- x4: 10 cases, 0 diffs (delayed-body 100-continue)
- x5: 11 cases, 0 diffs (chunked/drip bodies, Expect on errors)
- W regression: probe_w 42/0; probe_w2 16 cases, 2 diffs
  (e404ka, e405ka: same Date-second artifact, lengths 412/416)
- V regression: compared 145, diffs 0
- S regression: cond/cond2/s_fix statuses nginx-consistent;
  IMS 2031 answers 200 in both arms (x2 http10_304pre GT 200),
  IMS exact-equality 304 is the segment V nginx rule, not a
  regression. The x_verify5 cond comparator used the pre-V
  s_probe_gt.json baseline and is superseded by this reading.

## Gates (X5 binary)

- test_sci 456/0 (xv2_test_sci.log; first run 455/1 was the
  tls mtls openssl flake, rerun serial green)
- acceptance 49 PASS, FAIL 0 (xv4_acceptance.log)
- gtdiff 10 PASS, silent 20/20 both arms, stallrepro rc 0,
  counter GT-equal classes, churn 0/4000 x2 (fds 3, RSS flat),
  slowhead 6/6 eof
- crash check: x4/x5 probes two rounds, server alive both rounds

Evidence: x_verify5.log, x_rerun_gates.log, xv2_test_sci.log,
xv4_acceptance.log, x*_diff6.txt, xreg_*.json/log in this directory.
