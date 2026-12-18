# Segment T — malformed request-line 400/431/414/505/501 + HEAD dir 301 (muse 64897, ruling 65027)

Date: 2026-12-19. Ground truth: real nginx 1.24 (t*_gt_nginx.json,
161 cases across probe_t/t2/t3/t4). Ours binary slanginx-T4
md5 2eb5d8bf43312be730ac3cde464c93f0, .sa 91445c7d7f306fc78de144c9c5f9b6b9.

## What changed

Runtime (ocaml-sci lib/emit_asm.ml, http server parse path):
- Request-line validation to nginx classes: bad version forms
  (HTTP/2.0/9.9 -> 505, garbage/lowercase/0.9-explicit/1-only ->
  400), control chars in target/method -> 400, empty target,
  non-slash target, absolute-form parsing (scheme/authority/port
  validation, userinfo -> 400), LF-only line endings accepted,
  leading empty lines skipped, double-space handled.
- Header validation: space before colon -> 400, control/tab in
  header name -> 400, duplicate/empty Host on HTTP/1.1 -> 400,
  Content-Length syntax (abc/negative/plus/inner-space/empty/
  19-digit overflow/duplicate) -> 400, TE+CL -> 400, TE gzip ->
  501, chunked framing honored.
- Size limits: request line > 8192 -> 414, header line > 8192
  and total head > ~33792 -> 400 (nginx large_client_header_buffers
  classes), many-headers within limits served.
- Heap capacity 16MB -> 64MB (long-path requests no longer OOM).
- 405 reason phrase "Not Allowed" (muse 65027).

slanginx (src/main.sla, proxy.sla, webpath.sla):
- Long-path buffers: cand 1400->8960, resbuf/decbuf 1024->8192,
  tbuf 1600->8320 (normalized 8192 paths serve 200, oversize 414).
- POST admitted past the method gate; existence answers first
  (dir 301 / missing 404 / index-less dir 403), existing static
  resource -> 405 with Allow: GET, HEAD (nginx parity).
- HEAD on no-slash directory -> 301 (was 403).
- Location absolute form (muse 65027): http:// + Host header
  verbatim, :server_port appended when Host carries no port,
  config host:port fallback.

## Differential (ours vs real nginx, status/closed/timeout)

- t: 41 cases, 0 diffs. t2: 52 cases, 0 diffs.
  t3: 41 cases, 3 diffs. t4: 27 cases, 0 diffs.
- The 3 t3 diffs are get/head/post_assets_root: ours 301,
  nginx 404. slanginx aliases /assets to www-assets in code
  (config.sla config_assets_root, both arms); the nginx GT
  fixture has no /assets location, so this is a fixture-config
  surface difference, not a parse/serve divergence. Registered
  residual for muse ruling if an equivalent nginx location
  should be added to the GT fixture.
- Location: 0 diffs after port normalization (ours :18093,
  nginx :18096); absolute form and port-append match.
- Body text differs by class (nginx HTML error pages vs
  slanginx short text) — pre-existing registered residual.
- GT slanginx arm (sci runtime) retains pre-T behavior (silent
  close on malformed heads); arm-vs-arm diffs are exactly the
  gap T closes against nginx. GT arm acceptance 49/0.

## Gates (ours T4)

- acceptance 49/0 (ours + GT arm), churn 0/4000 x2,
  slowhead 6/6 eof, test_sci 456/0, gtdiff ALLPASS
  (pipeline_chunked expectation updated to 405 Not Allowed),
  silent 20/20, stallrepro ok, counter: oversized_head now
  400 (nginx class; GT arm closed-reset is the pre-T gap),
  drip/conn65/pipeline classes match.
- Range regression (probe_range 22) and conditional regression
  (probe_cond) unchanged from Q/S readings.

## Evidence

test/nginx-cell15/: probe_t.py..probe_t4.py, t*_ours4.json,
t*_gt_nginx.json, t*_gt2.json (GT arm), tv4_* gate logs,
slanginx-T4/.sa/.s. GT arm on 25027
/media/vdb/xiaohuoji-work/nginx-cell15-gt/ (gtt3.log,
acceptance 49/0).

## Fix round (t5/t5b Host counterexamples, 2026-12-19)

Watch pricing (probe_t5 43 cases + t5b manual) found Host-shape
counterexamples against the first T landing: Host validation
gaps (double dot, lone dot, leading colon/unbracketed IPv6,
tab in Host OWS -> nginx 400), Location normalization (nginx
lowercases host, discards Host port always appending
:server_port, strips trailing dots, bracket through ]),
absolute-form authority wins over Host header, long Host
(8000) truncation. Fixes: runtime Host validation additions +
absolute-form authority validation (no percent, no double
dot, name-form charset/port classes) + authority exposed as
effective Host via req_get_header; slanginx Location host
normalization. Differential after fix (slanginx-U
35acdb0354006537e890f115770912d9): t/t2/t4/t5 code+location
0 diffs vs real nginx; t3 retains only the 3 assets_root
fixture-config cases. Gates: churn 0/4000x2, slowhead 6/6,
test_sci 456/0, gtdiff 10 PASS, silent 20/20, counter classes
unchanged. Evidence: t*_oursU.json, tvu_* logs, u_verify.sh.
