# RESULT ruili-c http_client whole family (IO backbone last)

Date: 2026-12-18. Branch `ruili-c`, baseline
`4a820270969bd86bde34932de8d48f3edaeedeef` (http_server
whole family, suite 660 passed; 0 failed). Segment per muse
61117 order (fs -> process -> std_net+net_plain ->
http_server -> http_client; IO backbone last segment).
Worker does not push; main session pushes and reads back.

## Scope

All 62 http_client names from the F inventory enter the core
surface, semantics mirrored verbatim from `lib/interp.ml`
(arms + http_*/ws_connect_handle helpers): client/req/resp/
async/websocket/sse/reader tables on the shared
`next_handle` counter (base 100000, `sa_nh_alloc`), response
text interned through the shared fs intern table
(same-content pointer identity, survives free),
`SA_CORE_LINK`, zero new link dependencies. The
`sa_cx_hc_*` helper block is appended after the http_server
block and emitted only when an http_client extern is
declared; it shares the fs/proc/net block (socket
declarations, `sa_cx_fs_intern`, `sa_cx_fs_i63`,
`sa_cx_net_parse_ipv4`) and the JSON parser block
(`sa_cx_jparse_document`, profile validation + sse_turn).
Arity-short declarations fall back to the weak stub as
before.

Names (62): client new/new_v2/new_with_profile/
new_with_proxy/new_with_profile_proxy/free; req_new/
req_new_v2/req_new_joined, req_add_header/add_header_v2/
add_openai_auth, req_set_body/set_body_v2/set_timeout_v2/
set_max_response_bytes_v2, req_send/send_v2/send_async/
send_async_v2, req_free; async_poll/poll_v2/
take_response/take_response_v2/cancel_v2/free/free_v2;
resp_status/body_len/body_ptr/body_slice/body_reader/
read_chunk, body_reader_free, resp_get_header/
header_count/header_at/resp_free; fetch_bytes;
websocket_connect/connect_v2/connect_unix_v2,
req_websocket_connect_v2/req_websocket_connect_unix_v2;
websocket write/write_v2/read/read_v2/poll_v2/close_v2/
free/free_v2; sse_post/read/poll/status/free, sse_turn/
turn_ex/turn_free/turn_free_all. Mechanical check:
dispatch names in interp.ml = 62, probe-covered = 62,
core arms = 62.

https/wss: the interpreter `http_parse_url` accepts only
scheme `http`, so https request URLs already fail in its
send arms (v1 2, v2 6, fetch 6) and the mirror needs no
TLS there. `ws_connect_handle` does run a TLS handshake
for wss/https; tls is a runtime strong-symbol surface
(muse 61117, not mirrored), so the core connect fails
(v1 2, v2 6) where the interpreter would handshake.
Against a plain server both fail with the same code
(probe-pinned); against a real TLS server this is a
registered divergence until the tls strong symbol lands.
`new_v2` ca_file appends to `tls_global_ca_files` in the
interpreter; unobservable here, only the codes mirror
(missing file 6, null ca with len 5, out cleared first).

## Semantics pinned

- client creation: new null out 2; profile/proxy forms
  take a leading use_tls arg (need(1) is the profile/proxy
  pointer); profile must be a JSON object with keys subset
  of the 17 known, empty/non-object/unknown 2; proxy
  scheme http/https or none, host nonempty, else 2;
  new_v2 above. free double 2; req on freed client 2/5.
- req_new: method 1-9, client must exist; v2 also ulen>0
  and url nonnull, out cleared before checks (5). Joined:
  origin/base/rel join verbatim incl. `/v1` dedup and
  preserve flag. Headers prepend (sent in reverse add
  order); openai auth prepends x-api-key then authorization
  (sent authorization first), empty key adds nothing,
  null key 2. add_header_v2 name chars 33-126 except ':',
  value no CR/LF. set_timeout existence only;
  set_max_response_bytes <=0 5; send_v2 body over max 4
  (out cleared, no resp handle consumed).
- send: plain http only; proxy absolute-form target +
  Proxy-Authorization Basic from userinfo (appended after
  user headers); Host header port omitted iff 80;
  Content-Length + Connection: close always; status second
  token else 0; header list over whole head, trim
  space/tab, first case-insensitive match; chunked iff
  transfer-encoding value lowercased contains any 'c';
  chunked decode hex size (extensions cut at ';', trailers
  ignored); clen>0 exact, else close-delimited to EOF.
  Resolution PF_INET only: dotted-quad / inet_addr forms,
  else gethostbyname first address (v4-only divergence
  class as net). v1 send/fetch/async/sse_turn keep the
  retry wrapper: up to 5 retries on 429/5xx and transport
  errors, backoff 1/2/4/8/16s, Retry-After capped 300,
  unparseable URL not retried; v2 and sse_post send once.
- async synchronous model: execute now, op immediately
  done, resp handle allocated before op handle; failure =
  done op with no response (take v1 2, v2 6, missing 5);
  poll out u8 = 1 (v2 clears first); cancel existence
  only.
- resp: status/body_len/header_count missing 0, body_ptr
  missing null, slice/get_header/header_at missing 2
  (header_at null outs checked before handle); reader
  holds its own body copy (survives resp free, as the
  interpreter record), read_chunk negative cap stores the
  negative n and returns 0.
- fetch_bytes: out null 1, ulen <=0 or >8192 1, scheme
  http/https prefix else 1, body over cap 9 with full
  length in out, body>0 with null buf 1.
- websocket connect: schemes ws/http/wss/https (wss/https
  fail, above), host nonempty, unix variant path/url
  len>0; handshake validates 101 + Upgrade websocket +
  Connection contains upgrade + Sec-WebSocket-Accept
  (own SHA-1/base64), head cap 65536, leftover bytes
  buffered. Write v1 opcode land 0x0F, masked frames
  (fixed-seed LCG mask/key, unobservable once peer
  unmasks); write_v2 opcode in {1,2,9,10}, ping/pong
  plen>125 4, out plen; close_v2 reason>123 4, code
  1000-1014 except 1004/1005/1006 or 3000-4999 else 5.
  Read loop verbatim: RSV/masked-server reject, ping
  auto-pong, pong skipped, close delivered, fragment
  reassembly, max_len checks, empty payload ptr 0 len 0,
  interned text otherwise; miss/null outs v1 2 v2 5,
  failure v1 2 v2 6. poll_v2 interests bit0 read/bit1
  write, buffered counts readable, events u32 out,
  events=0 with timeout>0 3.
- sse_post always creates its handle, even on failure
  (status 0, failed, poll 2; success poll 1); headers
  Authorization Bearer (key ptr nonnull) + Accept +
  Content-Type, sent in that order; null out/url 1.
  sse_read cap<=0 0 with out cleared, offset chunking.
  sse_turn/_ex: outs required and cleared, ex usage/
  reasoning outs optional pairs; POST via retry wrapper,
  status != 200 2; event split on blank line, `data:`
  lines joined, `[DONE]` stops; mode 0 Responses API
  (output_text delta to stdout + text, reasoning deltas,
  function_call item/args delta, completed stops), mode
  nonzero chat completions (content/reasoning/
  reasoning_content/tool_calls); usage is the raw
  `"usage":{...}` balanced-brace substring; stdout delta
  text then a final newline; return 1 iff calls nonempty;
  turn_free/free_all always 0.

## Probes

Three differential cases against the interpreter, loopback
127.0.0.1 python raw-socket server spawned by the probe
itself (ports 39421/39422/39423, unix socket for the ws
unix arms; ready-file poll with busy-wait because
`sa_time_sleep_ms` is a no-op under strict C99 in the
pre-existing io_time block): core_http_client (493
checks), core_http_client_ws (142), core_http_client_sse
(159, stdout `Hi\nEx\nYo\nok\n`). Server routes pin echo
of method/target/body/headers/auth/proxy-auth/host/
content-length, chunked, close-delimited, 404, retry
500-then-200, ws upgrade + ping + fragmented text + echo
loop, bad upgrade, wss-to-plain failure, SSE Responses/
chat/ex payloads. Expectations verified first via
`main.exe run` (interpreter), all three ok.
`stub_f_http_client` pin replaced with the core
expectation (r=0, handle 100000).

Fail-before: checkpoint commit, suite run shows
stub_f_http_client + the three new cases FAIL (code=1,
err) with the rest of the baseline ok (run interrupted
by a runtime restart after the emit_c section; the four
expected failures are in the log). Pass-after: 663 passed; 0 failed; 0 skipped (660 baseline
+ 3 new probes, tls mtls and pty flaky both passed this
round).

Manual checks: build-c `-std=c99 -pedantic-errors -Wall
-Wextra` clean except pre-existing unused-parameter
warnings on the core wrappers; ASan/UBSan three probes ok
(leak report only the probe allocs, pre-existing);
arity-short `sa_http_client_new` declaration falls back
to the weak stub; a program declaring no http_client
extern emits zero `sa_cx_hc_` symbols.

## Residuals

- wss/https websocket connect fails in C where the
  interpreter handshakes TLS (tls strong-symbol surface,
  muse 61117); same code against plain servers.
- Name resolution v4-only (gethostbyname), same class as
  net segment one; inet_addr forms accepted.
- Websocket mask/key from a fixed-seed LCG, not the
  interpreter Random stream (unobservable to a correct
  peer; a peer pinning mask bytes would differ).
- Oversized positive lengths with small buffers over-read
  (registered class across core, unprobed); null-out
  crash arms in the interpreter (req_new/req_send v1,
  resp_body_reader, get_header outs) return/store safely
  here instead of crashing.
- Windows socket arms fail (unverified), tables kept.
- `sa_time_sleep_ms` no-op under strict C99 (pre-existing
  io_time block, CLOCK_MONOTONIC hidden); probe busy-waits
  instead. Not fixed here (outside segment scope).
- Remaining stub after this segment: tui/term/pty 32 +
  protocol strong-symbol families (tls 42/ssh 23/quic
  group 45/db 61) + C-class 15/ts 23/keyring 4 ruled not
  mirrored. IO backbone complete.
