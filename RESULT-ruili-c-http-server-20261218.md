# RESULT ruili-c http_server whole family (IO backbone)

Date: 2026-12-18. Branch `ruili-c`, baseline
`f43813263e1888a8fc418a886f2bcfaddb705d9c` (std_net+net_plain
226 closed, suite 657 passed; 0 failed). Segment per muse
61117 order (fs -> process -> std_net+net_plain ->
http_server -> http_client). Worker does not push; main
session pushes and reads back.

## Scope

All 54 `sa_http_server_*` names from the F inventory enter
the core surface, semantics mirrored verbatim from
`lib/interp.ml` (arms + http_* helpers): server/req/resp/
websocket tables on the shared `next_handle` counter
(base 100000, `sa_nh_alloc`), request text interned through
the shared fs intern table (same-content pointer identity,
survives free), `SA_CORE_LINK`, zero new link dependencies.
The `sa_cx_hs_*` helper block is appended after the shared
fs/proc/net block (socket declarations, `sa_cx_fs_intern`,
`sa_cx_fs_i63` reused) and emitted only when an http_server
extern is declared; `inet_addr` joined `libc_externs`
(hijack class). Arity-short declarations fall back to the
weak stub as before.

Names (54): new/new_v2, start/start_v2, accept/accept_v2/
try_ready_v2, req_get_method/path/body/target_v2/query_v2/
header/peer_addr_v2, req_free/req_free_v2, resp_new/
resp_new_v2, resp_stream_new/resp_stream_new_v2,
resp_add_header_v2/resp_stream_add_header_v2,
resp_send_head_v2, resp_set_content_type,
resp_stream_write/write_v2/flush/flush_v2/end/end_v2,
resp_send/send_v2, resp_send_file_v2, resp_free/free_v2,
resp_stream_free/free_v2, hist_v2, hist_reset_v2, free/
free_v2, set_max_body_bytes, stop_serving, serve_threaded,
websocket_upgrade/upgrade_v2/read/read_v2/write/write_v2/
poll_v2/close_v2/free/free_v2. Mechanical check: dispatch
names in interp.ml = 54, probe-covered = 54, core arms = 54.

## Semantics pinned

- new/start: v2 null out / empty-or-null host -> 5 before
  lookup; miss v2 5 else 2; resolve inet_addr (exact
  255.255.255.255 special-cased) else gethostbyname first
  IPv4 (v4-only, same divergence class as net resolve);
  SO_REUSEADDR, backlog 16; failure v2 6 else 2; a second
  start leaks the old listen fd, stopped flag unchanged.
- accept/try_ready: v2 null out -> 5; try_ready timeout 0
  -> 5 before out clear; v2 clears out; miss/no fd 5/2;
  plain accept blocks; v2 select timeout_ms/1000 (try_ready
  0, negative select error = not ready); not ready ->
  try_ready or timeout 0 ? 1 : 3. Parse: read to CRLFCRLF
  (EOF -> 6/2, accepted fd leaked); request line trim
  space/tab, split space drop empties, method/target/path
  defaults "" / "/" / before '?'; header list over the
  whole head including the request line, first
  case-insensitive match; chunked iff transfer-encoding
  value contains 'c' anywhere; content-length via OCaml
  int_of_string shape (sign, 0x/0o/0b, underscores,
  overflow -> 0); chunked decode hex size int_of_string
  "0x"+token-before-';', trailer CRLF not validated;
  max_body stored but never enforced on accept.
- req getters: miss -> 2 outs untouched; target/query v2
  either out null -> 5 no clear, else clear both, miss 5,
  query after first '?' or ""; peer_addr_v2 clear len/port
  first, cap<len -> 4 with buf untouched, dotted IPv4 text
  no NUL, unix peer 5, error 6; req_free removes entry,
  fd deliberately not closed.
- resp_new/stream_new: v2 status outside 100..599 or null
  out -> 5 with out slot untouched (probe pins slot stays
  77); else v2 clears out; miss req 5/2; resp shares req
  fd. add_header_v2: empty/null name or null value with
  vlen>0 -> 5; miss 5; sent/ended 2; token/value char
  classes verbatim (tab or >=space except DEL, >=0x80 ok);
  content-type replaces ct; content-length/connection/
  transfer-encoding -> 5; else append in order.
  set_content_type sets even when sent/ended.
- send_head_v2: miss 5, ended/sent 2, Content-Length i64
  as-is, sent=ended, shutdown+close, send failure 6 flags
  unchanged. stream_write v2 >16MiB -> 4, null buf -> 5,
  ended 2, sent not checked. stream_flush head if unsent
  (chunked TE line, no content-length), chunked buffer
  sent as one lowercase-hex chunk and cleared, non-chunked
  buffer retained. stream_end head (TE or Content-Length
  buf len), chunk + 0-terminator or raw buffer, ended,
  shutdown+close. resp_send Content-Length body len, ended
  set but sent flag not set. send_file_v2: null out 5,
  clear out, fd range check, lseek SEEK_SET before head
  (failure 6 head unsent), head Content-Length count,
  8192 copy, EOF stops, out_sent written, ended,
  sent!=count -> 6; mid-loop error -> 6 out stays 0.
  resp/stream free remove only, cross-free same table.
- hist_v2 always 0 (args ignored); hist_reset_v2 exists 0
  else 5; server free removes + closes listen fd;
  set_max_body miss 2, <=0 or >1GiB -> 2; stop_serving
  stopped=true + shutdown (not close) listen fd.
- serve_threaded: synchronous model, num_threads ignored,
  handler invoked inline as uint64_t (*)(uint64_t,
  uint64_t); miss or zero handler -> 2, no fd -> 2; loop
  while !failed && !stopped && (max=0 || served<max);
  accept/parse failure swallowed iff stopped else return
  2. Nonzero data pointer as handler entry is the same
  registered divergence as the task group (interpreter
  returns 2, C cannot distinguish).
- websocket upgrade: null out fail 5/2 both; v2 clears
  out; checks upgrade=websocket, connection token list
  contains upgrade, key len 24 and base64-decoded length
  16 (decoder shape mirrored: strict 4-groups, '=' only
  in c2/c3), version 13; 101 with lowercase header names,
  self-contained SHA-1+base64 accept key; req removed, ws
  allocated; send failure v2 6 else 2.
- websocket read: any out null 5/2; v2 clears
  opcode/ptr/len; closed -> 2; max_len min(i63, 16MiB);
  RSV/unmasked/control-fragmented-or->125 invalid; 126/127
  length forms (127 raw negative or >max_len too-large
  before mask read); ping -> pong same payload and loop,
  pong loop, close delivers opcode 8 + closed, text/binary
  fragmentation state machine, continuation without frag
  invalid; empty data ptr=0 len=0 else interned; too-large
  closed v2 4 else 2; invalid closed v2 5 else 2; EOF
  closed 2; leftover buffered bytes persist across reads.
- websocket write: v2 null out 5, clear out, >16MiB 4;
  null buf 5/2; miss 5/2; closed 2; opcode &0xf FIN set;
  negative plen 6/2 after miss/closed; v2 out=plen.
  Frame header+payload and chunk assembled into a single
  send like the interpreter (separate sends segmented the
  close frame on loopback and broke the differential).
- poll_v2: null out 5, clear u32; miss 5; closed out=4
  return 2; interests 0 or outside 3 -> 5; read interest +
  buffered -> out=1; select (negative timeout -> 6);
  events 0 -> timeout 0 ? 1 : 3. close_v2: rlen>123 -> 4
  before miss; null reason 5; miss 5; closed 2; code
  1000-1014 except 1004/1005/1006 or 3000-4999 else 5;
  send close frame, closed=true; failure 6. ws_free
  removes + closes fd.

## Probes

Three loopback differential cases in test_emit_c, client
via already-core sa_std_net_tcp_* + sa_std_close, connect
and write request first (backlog queues), then accept:

- core_http_server: 283 checks, port 39411 (new/hist/
  max_body/start conflict/try_ready/accept timeouts, POST
  query+headers+body, getters/peer, add_header validation,
  resp_send wire bytes, chunked request + stream chunked
  wire, send_head 404, non-chunked flush retains buffer,
  stop/free).
- core_http_server_ws: 222 checks, port 39412 (upgrade RFC
  key/accept, ping->pong + masked text, write/poll/
  fragmented read/close, bad upgrade, send_file,
  serve_threaded handler via vtable).
- core_http_server_err: 50 checks (miss/invalid arms for
  nearly all names).

555 checks total. Interpreter: all three ok exit 0 before
implementation. Fail-before full suite: 657 passed;
3 failed, exactly the three new probes (weak-stub
sentinels), no other names. Checkpoint commit before
implementation.

Pass-after: manual build-c three cases
`-std=c99 -pedantic-errors -Wall -Wextra` cc clean except
unused-parameter for ignored args (hist/serve/send_file
ignored slots) and one unused probe const; each binary ok
exit 0, repeated 3x stable. ASan/UBSan
(-fno-sanitize-recover=all) ok exit 0 with
detect_leaks=0; with leak detection only the probe's own
alloc slots leak (pre-existing shape). Arity-short
declaration (0-arg new_v2) falls back to SA_WEAK stub,
sentinel -1 verified. Undeclared program emits zero
sa_cx_hs_ symbols. Full suite pass-after: 660 passed; 0 failed; 0 skipped (657 baseline + 3 new probes, tls mtls and pty flaky both passed this round).

## Residuals

- Name resolution gethostbyname IPv4-only (net segment
  divergence class); embedded NUL in host truncates as C
  string; port truncates via htons.
- Null out pointers where the interpreter crashes on
  mem_store: C guards the store and returns the success
  code (safe side). Null data pointer with positive len:
  zero-filled instead of interpreter crash.
- fd >= FD_SETSIZE in accept/poll select: C reports
  not-ready / 6; interpreter select raises (unprobed).
- Windows: tables work, every socket arm fails
  (unverified), same as net segments.
- serve_threaded nonzero data pointer handler divergence
  (task-group class). Handler panic exits the process;
  interpreter catches and returns 2 unless stopped.
- resp_send head/body and send_file head/chunks are
  separate sends exactly as the interpreter; a client
  single-recv read can still segment (probe shape pins
  the common loopback case only).
- Remaining stub after this segment: http_client 62 next
  (https waits tls strong symbol); tui/term/pty 32;
  protocol families ruled strong-symbol (tls 42/ssh 23/
  quic group 45/db 61); C-class 15, ts 23, keyring 4 ruled
  not mirrored.
