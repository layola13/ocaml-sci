# Segment AD: proxy header passthrough, HTTP/1.0 upstream, client timeout

Binary: slanginx-AD md5 8d760ac8047a486a15ef550c735474f9,
.sa md5 5528e12584555bf13ccdcd1a253b830f.
GT: real nginx 1.24.0 /p2/ -> echo upstream 18098
(proxy_read_timeout 2s); echo upstream returns the
request line and headers it received.

## Pricing (ad_gt.json vs pre-AD ours)

- Upstream request was HTTP/1.1 with Content-Length: 0
  on bodyless GET; nginx default sends HTTP/1.0 and no
  Content-Length.
- Forwarding was a named whitelist plus added
  X-Forwarded-For (appended), X-Real-IP and
  X-Forwarded-Proto; nginx passes client headers
  through verbatim (client XFF unchanged), strips
  hop-by-hop, rewrites Host to the upstream authority.
- The 3000 ms per-attempt timeout was inert (the
  runtime setter stored nothing): a slow upstream was
  relayed after 8 s instead of 504.

## Change

- Runtime: sa_http_server_req_get_header_at_v2
  enumerates request headers over the raw head;
  sa_http_client_req_set_http10_v2 opts a client
  request into HTTP/1.0 (and omits Content-Length for
  bodyless non-POST/PUT/PATCH); set_timeout_v2 now
  stores the value and send applies SO_RCVTIMEO /
  SO_SNDTIMEO, returning 3 on timeout (propagated
  through send_v2; the retry wrapper no longer retries
  timeouts).
- slanginx proxy: forwards all client headers except
  hop-by-hop (connection, keep-alive, proxy-connection,
  te, trailer, transfer-encoding, upgrade, host,
  content-length, expect), sets HTTP/1.0 upstream;
  falls back to the old whitelist where header_at is
  unavailable (GT arm stub returns 2, registered
  GT-arm-only divergence). acceptance.sh XFF case now
  sends a client XFF and expects it present.
- GT plumbing: new extern declarations in both sci and
  sci-gtbuild sa_std copies (the sla frontend resolves
  from the SA_STD_PATH tree, the verifier from the
  gtbuild copy); C stubs in libsa_std_x.a.

## Differential vs real nginx

probe_ad 7/7 equal modulo the path prefix (slanginx
forwards the full /p2/... path; nginx proxy_pass with
a URI strips it -- config semantics, normalized in
comparison): echo plain/custom/XFF bodies equal,
chunked and 200 KB chunked relay chunked, 301 relay,
slow upstream 504 page (ours at its configured 3 s,
GT at 2 s). Counterexamples (ad_counter): POST body +
Content-Length upstream, hop-by-hop stripping,
duplicate headers preserved -- all equal.

## Gates

acceptance 48/0 both arms (one assertion merged),
test_sci 456/0 (serial rerun; tls mtls single FAIL is
the known load flake), gtdiff PASS, silent 20/20,
counter GT-equal, churn 0/4000 x2, slowhead 6/6,
t/t2/t3/t4/t5 0 code diffs, cond2/sfix 0.

Residuals: mid-body upstream timeout truncates like
EOF (nginx closes mid-body too; not separately
probed); GT arm keeps whitelist forwarding.
