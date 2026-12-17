# RESULT-NGINX-CELL1-59527

Cell 1 of the ocaml-sci nginx target (muse 59527 pivot, slanginx
2f9f8e2 reference). Ground truth: sci (Zig) sa build-asm linked
with libsa_asm.a + libsa_std.a on machine 25027. Ours: ocaml-sci
build-asm, as + ld, on the local VM. Same .sa input both arms,
raw-socket requests, response bytes compared.

## Findings fixed in lib/emit_asm.ml

1. Response header casing and order. Ours emitted capitalized
   Content-Type / Transfer-Encoding / Content-Length and always
   Connection: close, content-type before content-length. GT
   (src/runtime/sa_http_server/h03.zig) emits lowercase names,
   content-length first on send, then content-type and extra
   headers, transfer-encoding on stream heads, and connection
   from request negotiation.
2. Default content types. Stream responses default to
   text/event-stream and plain responses to text/plain in GT
   (ResponseHeaderBag.init). Ours emitted none unless
   resp_set_content_type was called.
3. Keep-alive negotiation. GT: HTTP/1.1 defaults to keep-alive,
   HTTP/1.0 only with a keep-alive token, a close token wins,
   header names and tokens are case-insensitive, tokens match
   on boundaries (xclose is not close). Ours always closed.
   Implemented .Lh_keep_alive + .Lh_tok_scan; result packed into
   the resp valid slot (1 = close, 2 = keep-alive).
4. Crash found by counterexample: token scan with token longer
   than the header value underflowed the length subtraction and
   scanned out of bounds (Connection: xclose killed the server).
   Guarded toklen > len.

## Cells

- check 302 main.sa: both arms accept (rc 0). Instruction
  counts differ by counter definition (118 vs 133), verdicts
  agree.
- stream 302 /stream, 6 request shapes (HTTP/1.1, HTTP/1.0,
  1.1+close, 1.0+keep-alive, 1.1+xclose, 1.1+Close): response
  heads byte-identical both arms after the fix; body
  data: first / data: second identical. Both servers exit
  after one accept (demo shape), second request refused both
  arms.
- resp_send probe (test/nginx-cell1/respsend.sa, 201 +
  set_content_type text/html), same 6 shapes: full response
  bytes identical both arms.
- resp_send default content-type probe
  (respsend-defct.sa): text/plain both arms, full bytes
  identical.
- Regression: test_sci 456 passed, 0 failed (before and after;
  after-run log /tmp/test_sci2.log on the local VM).

## Harness

test/nginx-cell1/probe_http.py runs one server binary per case
and prints the response head. Port is a module constant: 18091
for the 302 stream cell, 18092 for the resp_send cells. GT arm
commands (25027): sa build-asm with SA_STD_PATH at a sci tree,
as, then gcc -nostartfiles with libsa_asm.a libsa_std.a
-ldl -lpthread -lm -licuuc -licui18n.

## Residuals

- Header bag extras (resp_add_header_v2) ordering against GT
  bag write order not yet probed.
- HEAD send_head_v2 and threaded serve not yet probed.
- slanginx .sla inputs need the sla front end before ocaml-sci
  check; next cell prices that pipeline on src/main.sla.
