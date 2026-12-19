# Segment AJ — GET/HEAD request-body fetch + forwarding (proxy)

Self-taken 2026-12-19 after AI landing (sent 67919), watch round 17:41 CST.
Residual priced: "fetch timeout/EOF maps 400 vs GT 408".

## Pricing (real nginx 1.24 on 25027, client_body_timeout 2s)

Evidence: 27:/media/vdb/xiaohuoji-work/aj-gt/aj_price.json,
aj_price2.json (scripts aj_price.py md5 a9cb551e, aj_price2.py 6b74c3db).

- Proxy POST CL/chunked incomplete body, EOF and idle-timeout classes:
  nginx closes silently with 0 response bytes in both classes (access
  log records 400 / 408, 0 bytes sent). Ours (AH grc4 silent close,
  60s idle = nginx default client_body_timeout) is wire-equal.
- Real wire diff found: GET/HEAD with a body. nginx fetches and
  forwards complete GET and HEAD bodies to the upstream, closes
  silently on incomplete ones, and emits 100-continue for GET Expect
  before closing on EOF. Ours exempted methods 1/5 from get_body:
  complete bodies were dropped (upstream saw CL0), incomplete ones
  proxied bodyless to a 200.
- Static face: nginx serves 200 immediately for GET with an
  incomplete body (discard after response) and 405 for POST;
  ours already matched (discard mode 2).

## Fix

slanginx src/proxy.sla: proxy_attempt fetches the request body for
every method (method 1/5 exemption removed); complete bodies forward
via set_body, incomplete ones take the existing grc4 silent-close
path, bad framing 400, over-1m 413. No emit_asm change (the runtime
fetch already distinguishes the classes).

Build: slanginx-AJ.sa md5 80dba90f (27 regen, proxy.sla md5
23505aed), slanginx-AJ md5 4e7ac595, slanginx-AJ.s md5 09ab219c.

## Differential vs real nginx (aj_diff.py, 18 cases)

DIFFS 0: cl/ck EOF silent, GET/HEAD complete CL+chunked forwarded
(echo body hello), GET/HEAD incomplete silent, GET Expect EOF
100-then-close, GET/POST Expect complete 100+200+hello, no-body and
CL0 GET/HEAD 200, static GET incomplete/complete 200 hello-aj,
static POST incomplete 405, static GET chunked-incomplete 200.

Counterexamples (aj_counter.py, GT-confirmed on 27): GET bad chunk
400 (327B), GET CL>1m 413 Request Entity Too Large (366B), GET
chunked cumulative >1m 413, HEAD bad chunk 400 head-only (161B),
bad chunk trailer 400, pipelined GET-with-body then second GET both
200 (proxy and static). DIFFS 0 after fixing the harness 413 phrase
to nginx's own wording.

## Gates (aj_verify.sh)

probe t/t2/t4/t5 status-diffs 0; t3 3 diffs = stale GT assets
fixture (identical in AI run); cond/cond2/sfix rc0; churn 0 fails
x2; slowhead 6/6 eof; acceptance 48 PASS rc0; gtdiff8 10 PASS;
silent 20/20 both arms; stallrepro rc0 errs 0; counter parity.
test_sci: run1 455/1 (mtls flake), rerun2 455/1 (ssh flake),
rerun3 456/0 (aj_test_sci_rerun3.log). range probe: harness tag-arg
bug (also rc1 in AI verify) rerun with tag; AJ vs AI binary on the
same cell10 fixture 22 cases 0 diffs (ajv_range.json).

## Residuals

- GT-arm (sci-gtbuild) bad-upstream relay stubs and whitelist
  forwarding remain GT-arm-only residuals (unchanged).
- Bear retest chain still held pending user release.
