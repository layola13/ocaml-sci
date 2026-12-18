# Segment S fix verification (watch round 2026-12-19 00:00 CST, muse 64640 follow-up)

Fixes the two counterexamples that held the S landing in
RESULT-NGINX-CELL14-S-WATCH.md. slanginx commit b2306eb
(src/main.sla): send_simple_h gives HEAD error responses the
would-be content-length with zero body bytes (412/404/403/400
sites); an If-Range gate ignores Range on validator mismatch
(strong etag comparison, or IMF-fixdate with mtime <= date),
including would-be 416.

Binary under test: slanginx-Sfix md5 376f224f510927b56a100c214026011e
(.sa e1b444b36b22dc31cd2b0e115dc75bce via 27 sa sla frontend,
ocaml-sci build-asm + as/ld on own VM).

## Probe (probe_s_fix.py, 39 cases, sfix_probe.log md5 d2b125a3)
All match nginx semantics. Counterexamples closed:
- head_im_nomatch / head_iums_past: 412, content-length 20,
  body 0 (was 20 body bytes). Keep-alive: HEAD 412 then GET on
  the same connection parses cleanly (200, body hello).
- ifrange_etag_nomatch / ifrange_date_past: 200 full body
  (was 206). Match cases stay 206. Extras: weak etag 200,
  unsat+nomatch 200, unsat+match 416, If-Range star/garbage
  200, HEAD missing-file 404 body 0.
If-Range date reading: mtime <= date matches (future date
206), the nginx/Apache comparison.

## Gates on slanginx-Sfix
- acceptance 49/0, gtdiff 10/0 (sfix_gates.log)
- churn1/churn2 rc=0, slowhead rc=0 (normal 20/20, slow 6 eof),
  gtdiff rc=0, silent 20/20 both arms, stallrepro rc=0,
  counter ours/gt classes equal (sfix_verify.log, sfv_*)
- test_sci 447 passed / 9 failed: the 9 are the ssh/dtls
  openssl interop cluster under host load; ocaml-sci source
  is unchanged by this fix (slanginx .sla only), R-round
  456/0 stands for the compiler tree. Registered residual,
  not an S regression.
- silent/counter first attempt timed out at rc124 under host
  load (loadavg 13-39); rerun in sfix_verify completed green.
  A stale spinning cell8 server from the timed-out attempt
  was killed before the rerun.

cell8-run/slanginx-ours-cell8 restored as found (5589d79e).

## State
S fix verified. Landing: slanginx b2306eb to
xiaohuoji-q-range, ocaml-sci evidence to xiaohuoji-nginx.
