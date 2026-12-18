# wasm unit 7 — net/http host surface (2026-12-17)

Branch `xiaohuoche-wasm`. Muse DM 60111 next unit. Unit 6 +
bear merge pushed `3bf0ad00`.

## Design

`tools/wasm_net_host.mjs` (new; `.gitignore` exception added —
`*.mjs` was ignoring it), merged into the `wasm_run.mjs` env.
Real sockets live in a worker thread (node net/dgram/tls); the
wasm main thread blocks in `Atomics.wait` while the worker does
async I/O and answers over a 16 MiB SharedArrayBuffer
(half-duplex JSON, payloads base64, 1 MiB chunks). The worker
polls the request flag on a 1 ms interval: `Atomics.waitAsync`
does not wake on notify under Node 24 workers (verified with a
minimal repro), and a blocking wait would stall its socket
events. Semantics and error codes mirror `lib/interp.ml`
http/net dispatch. Blocking ops are capped (default 120 s,
`WASM_NET_TIMEOUT_MS`) where interp would block forever; on cap
the bridge is torn down and the op fails loud. `WASM_NET_DEBUG=1`
logs rpc ops.

## Surface added

- HTTP client: new/new_v2/profile/proxy/profile_proxy,
  req_new/new_v2/new_joined, add_header(+v2 validation),
  add_openai_auth, set_body(+v2), set_timeout_v2,
  set_max_response_bytes_v2, send (interp retry wrapper: 5
  retries on 429/5xx + transport, backoff 1/2/4/8/16 s,
  Retry-After capped 300 s), send_v2 (once, max-bytes code 4),
  async send/poll/take/cancel/free (synchronous model),
  resp status/body_ptr/body_len/body_slice/body_reader/
  read_chunk/get_header/header_count/header_at, fetch_bytes,
  all frees. http only (interp `http_parse_url` rejects https;
  fetch_bytes https prefix then fails io, mirrored). Proxy
  absolute-form + Proxy-Authorization mirrored.
- SSE: sse_post/read/poll/status/free; sse_turn/sse_turn_ex
  (both api modes: text/reasoning deltas echoed to stdout,
  tool-call accumulation, usage capture, calls_json shape,
  rc 1 when calls present).
- WebSocket client: connect/connect_v2/connect_unix_v2/
  req_websocket_connect(_unix)_v2 (handshake verified: 101 +
  upgrade/connection/accept; wss via worker TLS), write(+v2),
  read(+v2) with fragmentation + ping→pong, poll_v2,
  close_v2 (code+reason, >123 code 4), free(+v2).
- HTTP server: new(+v2), start(+v2), accept/accept_v2/
  try_ready_v2 (timeout codes 1/3), req get_method/path/
  target_v2/query_v2/header/body/peer_addr_v2, resp
  new/stream_new(+v2), add_header_v2 (token/value validation,
  reserved names code 5), set_content_type, send_head_v2,
  stream_write/flush/end(+v2, chunked), send(+v2),
  send_file_v2 (real fd read), frees, hist_v2/hist_reset_v2,
  set_max_body_bytes, stop_serving, serve_threaded (inline
  handler via exported table, max_requests/stop honoured),
  websocket_upgrade(+v2), server ws read/write/poll_v2/
  close_v2/free(+v2) (masked-frame enforcement).
- net: tcp connect/listener_bind/accept/local_addr/close,
  stream read/read_exact/write/write_all/peek/flush/shutdown/
  close/peer_addr, set_read/write_timeout/ttl/nodelay
  (nodelay applied, others stored as interp), set_nonblocking
  (accepted, blocking model kept); udp bind/connect/local_addr/
  send/send_to/recv/peek/recv_from/peek_from, option setters,
  multicast join/leave (interp no-op), close; addr
  host/host_len/port/family/scope_id/free; unix_addr
  kind/is_unnamed/path/abstract/free; ipv4/ipv6/socket_addr
  parse+format ascii (interp byte layouts, port little-endian).
  Fallible forms return [status, payload]; legacy scalar forms
  keep interp negative-code shapes.

Not provided (loud throw, unchanged): `sa_std_net_*` large
surface, `sa_std_http2_*`/`http3_*`, `sa_std_ws_client_*`,
`sa_netx_*`, cookie jar. Census does not reach them
(host_missing stays 0).

## Verification (loopback, no external net)

- Corpus 301 (http client → 127.0.0.1:18090/echo) against a
  node echo server: `ok` rc 0. Corpus 302 (http server
  18091, chunked stream) against curl POST /stream: both
  chunks received, server `ok` rc 0.
- New `examples/http_loopback_server.sa` +
  `examples/http_loopback_client.sa` wasm↔wasm on
  127.0.0.1:18092: fetch_bytes body check, websocket
  upgrade+echo (masked client frames), udp bind/close,
  ipv4 + socket_addr parse/format round-trip: both `ok` rc 0.
  UDP send/recv success not asserted: this sandbox returns
  EPERM on UDP send even for plain node dgram loopback
  (verified); bind/send-error/recv-timeout paths exercised.
- SSE turn probe against node SSE server: delta echoed,
  text/calls outs correct, `ok` rc 0.
- Examples hello/fib/vtable/loop_mem/host_text/try_release/
  argv_fs all rc 0. test_wasm 19/19 (2 new http structural).
- Census rerun: **1927/1942 pass, host_missing 0, trap 0** —
  identical non-pass set to unit 6 (build_fail 8,
  oracle_fail 4 = 301/302 oracle timeout, mismatch 3).
  301/302 wasm side now runs real loopback; the oracle still
  times out with no peer, so the class is unchanged.

## Missing / next

- Call-returned pointer provenance in release; free-list
  split/coalesce (from unit 6 list).
- `sa_std_net_*` / http2 / http3 / netx host surface if a
  segment calls for it.
- bear advanced to `47b6f6a` (quic QI0-QI2, arena_alloc,
  fn-size guard); merged clean (zero wasm-file overlap), one
  emit_wasm pattern fix for Alloc.arena. dune build -j2 rc=0,
  test_wasm 19/19, loopback pair re-verified post-merge.
  test_sci full: 479 passed / 6 failed / 0 skipped — all 6
  are bear quic cases failing on this machine for missing
  libngtcp2.so.9 (apt install libngtcp2-9), not wasm.
