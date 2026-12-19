# AG counterexample: bad chunk size crashes the server

Date: 2026-12-19 13:21-13:24 CST (watch round)

Case (probe_ag2 chunkbad): POST /p3/echo with
Transfer-Encoding: chunked and body "zz\r\nhello\r\n0\r\n\r\n".

- Real nginx 1.24.0 (GT, ag2_gt.json): 400 Bad Request,
  connection close, server unaffected.
- slanginx-AF (md5 c46b0dfa, pre-AG): no response within
  8s (timeout), server survives (GET /hello.txt 200 after).
- slanginx-AG watch copy (md5 3167226f, built 05:21Z from
  slanginx-AG.sa 26257602): no response, server process
  gone (GET /hello.txt connection refused after).
  Reproduced twice (probe_ag2 run 05:21Z and isolated
  rerun 05:23Z with a copied binary, so not a link-time
  truncation artifact).

Suspect: the AG deferred-body chunked decode path
(.Lh_req_fetch_body in lib/emit_asm.ml, added this
segment): an invalid chunk-size line likely drives an
unbounded copy. AF has no such path and survives.

Landing implication: hold AG landing until bad chunk
sizes answer 400 (or at minimum close without taking
the server down), then rerun ag2 chunkbad + chunkboth
+ chunkstatic_ka + chunkproxy_ka.

Evidence: test/nginx-cell27/ag2/probe2_ours.log (first
crash), ag2_gt.json chunkbad, this file. Server logs:
ag2/server_watch.log, ag2/server_af.log.
