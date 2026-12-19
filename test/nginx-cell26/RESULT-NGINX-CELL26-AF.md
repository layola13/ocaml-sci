# Segment AF: bad-upstream relay semantics

Binary: slanginx-AF md5 c46b0dfad61e5198ace1d29ba5b81ae6,
.sa md5 a6cbd99ac122df49ca9484500bdb9cb7.
GT: real nginx 1.24.0 /p3/ -> bad upstream 18099
(proxy_read_timeout 2s).

## Pricing (ae_gt.json vs pre-AF ours)

- Mid-body stall (CL 100, 10 bytes, then silence):
  nginx sends the head only, discards the buffered
  partial, closes at timeout. Ours relayed the 10
  bytes.
- Mid-body reset: nginx head only + close; ours
  relayed 10 bytes.
- Premature clean close (CL 100, 10 bytes, FIN):
  nginx relays the partial body then closes (byte
  count race-prone on its abortive close).
- Chunked stall after one chunk: nginx relays the
  decoded chunk, closes without the terminator.
  Ours dropped the partial chunked body entirely
  (decode-fail zeroed it) and sent a terminator.
- Unparseable upstream status line (garbage, ICY,
  "HTTP/1.1 abc", no CRLFCRLF): nginx relays the
  upstream byte stream verbatim (HTTP/0.9
  passthrough). Ours closed with zero bytes.
  "HTTP/9.9 200" parses normally on both.
- HEAD against a garbage upstream: nginx closes
  with zero bytes.

## Change

- Runtime client: responses are marked incomplete
  (resp slot +40): 1 = ended by timeout/reset, 2 =
  clean premature EOF; exposed as
  sa_http_client_resp_incomplete_v2. Chunked decode
  keeps the decoded prefix (bounds-checked) instead
  of zeroing. A status line not starting with HTTP/
  (or a non-numeric code, or EOF before a complete
  head with bytes present) yields status 0 with the
  whole buffer as body (raw response).
- Runtime server: status 0 is the raw relay mode —
  resp_headers emits no synthesized head and marks
  the connection to close; stream_new/resp_new accept
  status 0. Declared-length streams track written
  bytes; an unsatisfied declaration at stream end
  closes the connection. New
  sa_http_server_resp_stream_abort_v2 ends a chunked
  stream without the terminator and closes.
- slanginx proxy: incomplete=1 with a declared
  length relays the head only; incomplete=2 relays
  the partial body (close follows from the
  unsatisfied declaration); incomplete chunked
  relays the prefix then aborts; status 0 relays
  raw; HEAD + status 0 closes with no bytes.
- GT plumbing: declarations in both sci sa_std
  copies; C stubs (incomplete -> 0, abort -> 0) in
  libsa_std_x.a; GT arm keeps pre-AF relay behavior
  for bad upstreams (registered GT-arm divergence).

## Differential vs real nginx

probe_ae 5/5 equal (closebody chunked relay,
midstall head-only close, garbage verbatim,
midreset head-only close, chunkstall prefix +
close; walls differ by configured timeouts 3s/2s).
Counterexamples equal: garbage-only, ICY verbatim,
HTTP/1.1 abc verbatim, HTTP/9.9 200 synthesized,
HEAD garbage zero bytes, premature-close partial
relay with keep-alive head then close.

## Gates

acceptance 48/0 both arms, test_sci 456/0, gtdiff
PASS, silent 20/20, counter GT-equal, churn
0/4000 x2, slowhead 6/6, t/t2/t3/t4/t5 0 code
diffs, cond2/sfix 0.
