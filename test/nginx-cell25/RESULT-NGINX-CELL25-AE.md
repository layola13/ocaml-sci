# Segment AE: proxy route uri strip + timeout_ms, exact-slash route match, bare-form 301

Binary: slanginx-AE md5 d527ddb577df4cffbc05f746e5f48459,
.sa md5 bffe2d1a97499fab15694b0cb54af828.
GT: real nginx 1.24.0 /p2/ -> echo upstream 18098
(proxy_pass http://127.0.0.1:18098/, proxy_read_timeout 2s).

## Pricing (AD residuals)

Segment AD registered two config-semantics residuals: ours
forwarded the full /p2/... path (nginx proxy_pass with a URI
strips the location prefix) and answered slow upstreams at
its hard-coded 3000 ms (GT fixture: 2 s). The route config
had no way to express either.

## Change

- Route config gains two optional fields, nginx semantics:
  uri (proxy_pass URI part: strip the matched prefix,
  prepend the URI) and timeout_ms (per-attempt upstream
  timeout). Defaults preserve prior behavior exactly: no
  uri forwards the full path, no timeout_ms means 3000.
- Route matching now honors the exact slash form: the
  normalized path drops the trailing slash, so /p2/ never
  matched prefix /p2/ and 404ed. A slash-terminated prefix
  matches when the request ended with '/' (nginx location
  /p2/ matches URI /p2/).
- Bare form: /p2 for a slash-terminated proxy location now
  gets the nginx 301 to the slash form (absolute Location,
  normalized Host, query preserved, HEAD body-free), reusing
  the directory-301 builder, extracted as send_slash_301.

## Differential vs real nginx

probe_ad 7/7 exact (was 7/7 modulo prefix): echo
plain/custom/XFF bodies equal with GET /echo upstream,
chunked and 200 KB chunked relay chunked, 301 relay, slow
upstream 504 at wall 2.0 both arms (ae_ours.json md5
b8484e52, ae_diff2.log). Counterexamples vs real nginx
(ae_counter_gt.json md5 18b23b0e vs ae_counter_uri.json
5c9f1b10): exact prefix /p2/ -> upstream GET / 200;
bare /p2 and /p2?x=1 -> 301 with Location
http://example.org:<port>/p2/ (query preserved); HEAD bare
301 body-free; /p2x/echo 404 (no false prefix match);
query and deep paths strip correctly. No-uri route arm
preserves defaults: full /p2/echo path, slow 504 at 3.0 s.

## Gates

acceptance 48/0 both arms (ours ae_acceptance2.log md5
0a577dc1; GT arm link rc0 + 48 PASS rc0, ae_gtbuild.log
on 27, GT binary slanginx-AE-gt md5 cab35a99), test_sci
456/0, gtdiff ALLPASS (10 PASS), silent 20/20, churn
0/4000 x2, slowhead 6/6 eof, cond/cond2/sfix rc0, counter
classes AD-identical. t/t2/t3/t4/t5: AE output identical
to AD output on every case (modulo Date); vs the GT
baseline only the registered classes remain (Location
server port, stale pre-assets t3 baseline, ver_12/ver_1_01
connection close). Range vs real nginx (cell12 fixture,
probe_range_gtAE.json): 20/22 equal; r_dir301 is the
pre-existing code-layer /internal deny (AD-identical 403;
GT conf has no deny location), r_multi differs only in
the multipart boundary counter (segment V class). First
ae_verify run had acceptance rc98 from an occupied 18093
(stale AD server pid 60728 under reuseport); the holder
was stopped and every server-based gate rerun serially
clean (ae_rerun.log md5 14ad3edb). The inherited verify
script's range call and t-diff snippet were broken in AD
too (missing tag argument, wrong key); both were fixed
and rerun (ae_range12_diff.log, ae_tdiff.log).

Residuals: mid-body upstream timeout truncation (from AD,
still unprobed); GT-arm whitelist forwarding (AD).
