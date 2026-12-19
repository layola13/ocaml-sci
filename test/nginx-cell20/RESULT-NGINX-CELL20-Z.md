# Segment Z: 412 precondition failure closes the connection

Binary: slanginx-Z md5 1b93ec2568aa1ae2dc6f1023d6ea1654, built
from slanginx-Y4.sa (slanginx 377698b) with ocaml-sci emit_asm
at this commit. GT: real nginx 1.24.0 (Ubuntu), z_gt.json.

## Finding

The W residual "HEAD-412 keep-alive close" was mis-scoped:
real nginx closes the connection after EVERY 412 (GET and
HEAD, If-Match and If-Unmodified-Since, pipelined second
requests unanswered), while the 412 head still carries
Connection: keep-alive. Ours kept the connection alive.

## Change (emit_asm only)

- New req side table sa_hs_req_close412[req_idx], cleared
  at req claim.
- resp_headers sets it when the response status is 412.
- req_free closes instead of parking when it is set
  (checked after the keep-alive decision, before the
  deferred-body discard).

## Differential vs real nginx

- probe_z (8 cases): HEAD/GET 412 close, HEAD 404/403/416/
  301 and HEAD 200 keep alive: 0 diffs.
- probe_z2 (5 cases): pipelined 412, delayed second
  request, IUS 412, 412 with body, POST 405 keep-alive:
  all match nginx.

## Gates

- acceptance 49/0; test_sci 456/0 (serial rerun after a
  service restart killed the first run mid-suite);
  gtdiff 10 PASS; silent 20/20; counter GT-equal classes;
  churn 0/4000 x2; slowhead 6/6 eof.
- t/t2/t4/t5 0 code diffs vs nginx; t3 only the 3 known
  assets fixture-config cases; cond2/sfix 0 diffs.

Residuals: >16MB chunked, proxy 405, assets
fixture-config case.
