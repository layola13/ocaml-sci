# Segment S — conditional requests (ETag / Last-Modified / 304 / 412)

Assignment: muse 64640 (ack 64643, progress 64646). Date: 2026-12-18.

## Baseline
Both arms ignored all conditional headers and emitted no ETag or
Last-Modified (s_base_ours.json / s_base_gt.json, 0 diffs). nginx
serves validators and answers 304/412.

## Change (slanginx src/main.sla, both arms rebuilt from it)
- Static 200/206 responses now carry `etag` (nginx form: quoted
  lowercase hex "<mtime>-<size>") and `last-modified` (mtime as
  IMF-fixdate). 416 unchanged (Q parity kept).
- mtime via sa_std_fs_metadata + sa_fs_metadata_st_mtime (seconds);
  metadata failure skips conditionals and validators, serves as before.
- Evaluation order RFC 9110 13.2.2: If-Match (strong comparison,
  "*" matches the existing representation) -> If-Unmodified-Since
  (only without If-Match; mtime > IUMS -> 412) -> If-None-Match
  (weak comparison, comma list, "*"; match -> 304) ->
  If-Modified-Since (only without If-None-Match; mtime <= IMS -> 304).
  Conditionals run before Range (304/412 win over 206/416); missing
  file answers 404 first. The static face is GET/HEAD only (405 gate),
  so If-None-Match match answers 304.
- 304: resp_new_v2(304) + etag + last-modified + send_head(0), no body.
  Reason phrase is the runtime default "OK" on both arms (same class
  as the 206/416 phrase residual vs nginx).
- 412: send_simple "precondition failed\n" (20 bytes).
- Dates: IMF-fixdate only (fixed positions, days-from-civil);
  RFC 850 and asctime forms are ignored like an invalid date
  (registered residual; nginx accepts all three).
- If-Range remains the Q-registered residual (ignored, full 200).

## Differential (GT rebuilt on 25027 from the same source)
- probe_cond.py 14 cases: ours vs GT status-identical (etag/lm values
  differ only by fixture mtime): plain 200 with validators;
  ims_future/exact 304, ims_past/invalid 200; inm_star/match/weak 304,
  inm_nomatch 200; head_ims_future 304; iums_past 412; im_nomatch 412;
  missing file 404 for both conditional forms.
- probe_cond2.py 17 counterexamples, identical on both arms:
  inm list match/nomatch, spaces trimmed, im_match/im_star 200,
  im_weak 412 (strong comparison rejects weak tag), iums_future 200,
  inm_nomatch+ims_future 200 (IMS ignored when INM present),
  im_match+inm_match 304, ims+range 304 (conditional beats Range),
  inm_nomatch+range 206, rfc850/asctime IMS ignored 200,
  206 carries etag, 416 carries no etag, POST+INM 405 (method gate),
  keepalive second request after 304 served 200.
- probe_range 22 cases: status diffs vs GT Q readings = 0.

## Gates (ours binary 5acd0400, slanginx-S.sa 607595c0)
- acceptance: ours 49 PASS / 0 FAIL; GT 49 PASS (25027).
- churn 0/4000 x2 (fds flat 6); slowhead 6/6 eof.
- gtdiff 10 PASS; silent 20/20 both arms; counter classes GT-equal
  (oversized closed-reset, drip closed-reset, conn65 served,
  pipeline served-50); stallrepro shape unchanged.
- test_sci 456/0 serial rerun (first run 455/1: tls mtls under
  concurrent acceptance load, known flake class; serial 456/0).

## Build notes
- sla type checker rejects bool casts and ternaries here; if-forms used.
- 25027 zig0170-fixed was missing lib/std/Build/Cache (3 files);
  restored from the dot-db tarball. GT manual link needs
  sci-gtbuild/artifacts/sa_std/libsa_std.a (prefix2 std lacks
  sa_http_server_try_ready_v2). GT server needs SA_POLICY_ALLOW_ALL=1
  or fs reads are policy-denied ("no config file found").

## Fix round (watch counterexamples, muse report 64784)
Two counterexamples held the first landing:
1. HEAD 412 carried the 20-byte body (HEAD must not return a body;
   on keep-alive it would corrupt the next response). Fix:
   send_simple_h for HEAD-capable error sites (403/400/404/412 and
   post-method 404/500 sites): HEAD answers send_head with the
   would-be content-length and zero body bytes; GET unchanged.
2. If-Range was ignored (206 on validator mismatch). Fix: If-Range
   gate after Range parsing — etag form (quoted or W/) uses strong
   comparison (weak never matches), date form matches when mtime
   is not after the IMF-fixdate; any mismatch (including garbage
   or missing mtime) ignores Range entirely, including would-be
   416, answering plain 200.

Fix verification (ours slanginx-Sfix 376f224f, .sa e1b444b3;
GT rebuilt on 25027 from the same source, acceptance 49):
- probe_s_fix.py 15 cases identical on both arms: HEAD 412/404
  cl preserved with 0 body bytes; GET 412 body 20; If-Range etag
  match 206 / mismatch 200 / weak 200; date match 206 / old 200;
  unsat+mismatch 200 / unsat+match 416; garbage 200; no-Range
  200; HEAD range+mismatch 200 cl 6 body 0; keepalive HEAD 412
  then GET 200 intact.
- probe_cond 14 + probe_cond2 17 regression: identical statuses.
- Gates: acceptance ours 49/0 (rerun after clearing stale 18093
  listeners), churn 0/4000 x2, slowhead 6/6 eof, gtdiff 10 PASS,
  silent 20/20 both arms, counter GT-equal classes, test_sci
  456/0 (rerun3; earlier runs hit ssh/dtls/pty e2e load flakes).
