# Segment AB: proxy-path error pages and relay framing

Binary: slanginx-AB md5 060bc0ca679b91f4c4a5a4a12174f32c,
.sa md5 c0898867cb3a45f73ec06e932f8772d7.
GT: real nginx 1.24.0 with /proxy/ -> static upstream
18097 and /dead/ -> 127.0.0.1:19999 (ab_gt.json).

## Change

- slanginx proxy.sla: proxy-path 405/502/504 send the
  nginx HTML error page (proxy_send_err, duplicated
  builder); HEAD keeps would-be Content-Length, no body.
  Relay frames by the upstream Content-Length when the
  upstream declared one (setlen), chunked otherwise.
- slanginx main.sla: err_page titles for 502/504.
- Runtime: reason phrases for 501/502/504 (502 was
  "502 OK" before).
- acceptance.sh: dead-upstream case expects the HTML
  502 page.

## Differential vs real nginx

probe_ab 8/8 equal (status, CL, CT, body length, md5):
proxy GET 200, POST 405 (upstream page), BREW 405
(local page), HEAD 200, 404 relay, dead GET/POST 502
page, dead HEAD 502 head-only.

First pricing round caught two more gaps beyond the
short bodies: the 502 reason phrase and chunked relay
framing (+11 bytes vs nginx CL relay).

## Gates

acceptance 49/0 both arms, test_sci 456/0, gtdiff
PASS, silent 20/20, counter GT-equal, churn 0/4000 x2,
slowhead 6/6, t/t2/t4/t5 0 code diffs (t3 only the 3
assets fixture cases), cond2/sfix 0.

Residuals: assets fixture-config case.
