# Segment W: nginx error-page body parity (muse 65450)

Date: 2026-12-19. Ground truth: real nginx 1.24 on 25027
(/media/vdb/xiaohuoji-work/nginx-cell15-gt, port 18096).
Ours binary slanginx-W md5 f02e4a051e63bb09e808d0267a874bc4,
built from slanginx 95758e7 via .sa da11b297 (flattened on
25027) and ocaml-sci emit_asm at d81bb07.

## Scope (muse 65450, per proposal wprep-xhj0427)

Error-page body parity with real nginx (the 44 error-body
diffs registered in segment V), including the 301 body and
the server version string in the page footer; riders: 304
drops the runtime default content-type, mime table
residuals. Out of scope: >16MB multipart chunked framing,
RFC850/asctime dates, Server/Date header parity.

## Findings (probe_w.py, 42 cases, w_gt/w_ours)

- GT error page is uniform: HTML page, title and h1 both
  "{code} {reason}", footer "nginx/1.24.0 (Ubuntu)",
  content-type text/html, content-length follows the body
  (136 + 2*len("{code} {reason}")). The oversized-header
  400 has a special page (title "400 Request Header Or
  Cookie Too Large", h1 "400 Bad Request", extra center
  line, 242 bytes).
- Ours answered short text bodies ("not found\n" etc) with
  text/plain. Ownership: slanginx send_simple_h for
  400/403/404/412, direct resp_send_v2 for 405/301/416;
  runtime canned responses for 400 (bad Host), 414, 505,
  oversized header, 501.
- Runtime reason table covered only 404/500/201/204/405;
  206/301/304/403/412/416 fell back to "OK".
- 304 carried runtime-default content-type text/plain and
  content-length 0; GT sends neither.
- 405 carried an Allow header; GT sends none.
- GT mime table: the GT nginx.conf has no mime.types
  include, so GT answers with the three compiled-in types
  only (html, gif, jpg); css/js/png/json/htm/jpeg all
  text/plain (probed). Ours mapped 17 extensions.

## Implementation

Runtime (lib/emit_asm.ml): reason table += 206/301/304/
400/403/412/416; canned 400/400-big/414/505/501 responses
replaced with the nginx pages (text/html, exact lengths
259/335/289/304/271); head builder suppresses
content-length and content-type for 304.

Slanginx (src/main.sla): ErrPage builder (byte-built,
CRLF explicit) + send_err_h; send_simple_h delegates to
it; 405/301/416 sites send the page with text/html; 405
Allow header dropped; 500 sites use the 500 page.
src/webpath.sla: mime table shrunk to html/gif/jpg +
default text/plain, matching the GT referee as configured
(muse may re-rule: include mime.types in the GT fixture
and match the full table instead).
scripts/acceptance.sh: style.css expectation and access-log
byte counts re-based to GT readings (162).

## Differential (w_diff2.txt, w2_diff.txt)

- probe_w 42 cases: status line, body, content-type and
  content-length all equal to GT. Remaining diffs are
  header-class only (see residuals).
- probe_w2 counterexamples 16/16 status+body equal: HEAD
  416/412/304, POST 404, bad Range, bad Content-Length
  (slanginx 400 page path), TE+CL, 301 with query, 206
  reason, keep-alive error-then-200, DELETE 404 (405
  both arms), OPTIONS 405.
- Segment V regression: diff_v 145 compared, 0 diffs
  (the 44 error-body diffs are closed); v6 18/18.
- Segment S conditional regression vs real nginx
  (probe_cond/cond2/s_fix on GT): 46 compared, 45 equal;
  one pre-existing residual below. (The S-era sci-GT
  readings for inm_star/iums_past (200) are superseded:
  real nginx answers 304/412, ours matches, and the V
  binary already did.)

## Gates (slanginx-W f02e4a05)

- acceptance 49/0 (after expectation re-base; first run
  46/3 was the three stale expectations)
- test_sci 456/0, gtdiff 10 PASS, silent 20/20 both arms
- churn 0/4000 x2, slowhead 6/6 eof + 20/20 normal
- stallrepro clean; counter readings identical to V
  (oversized_head ours 400 vs sci-GT closed-reset,
  pre-existing)

## Residuals

- Server and Date headers: GT sends "Server:
  nginx/1.24.0 (Ubuntu)" and Date on every response, ours
  sends neither; header order also differs (GT
  server,date,ct,cl,...; ours cl,ct,extras,connection;
  GT puts content-range after connection on 416 and
  etag after connection on 200/304). Runtime head-builder
  work, priced as its own segment candidate.
- HEAD 412 keep-alive: GT closes the connection after a
  HEAD 412 (header still says keep-alive), ours answers
  the next request. Pre-existing (V binary identical);
  HEAD 404/200 and GET 404 keep-alive match GT.
- Proxy-path 405 (proxy.sla) still sends the short body;
  no proxy location in the GT fixture, unprobed.
- Runtime 501 canned page updated to nginx format but
  unprobed (GT answers 405 for unknown methods on the
  static fixture).
- >16MB multipart chunked framing, RFC850/asctime dates
  (earlier residual list, unchanged).

Evidence in test/nginx-cell17/: probe_w.py, probe_w2.py,
diff_w.py, w_gt.json, w_ours.json, w_ours2.json,
w_diff1.txt, w_diff2.txt, w2_gt.json, w2_ours.json,
w2_diff.txt, wreg_*.json, wcond*_gt.json, wsfix_gt.json,
w_verify.sh, w_verify.log, wv_*.log, slanginx-W.sa.
