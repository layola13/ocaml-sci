# RESULT-NGINX-CELL2-59527

Cell 2 of the ocaml-sci nginx target (muse 59527): the v2
response surface — send_head_v2, send_v2, add_header_v2,
set_content_type, stream write/end v2 — differentially verified
against GT (sci Zig arm on 25027, libsa_asm/libsa_std link as in
cell 1). Harness in this directory: headv2.sa + probe_headv2.py
(head_v2 keep-alive recycle, already-sent rc, extras order/case,
content-length add rejection, timeout-0 writable), headv2b.sa +
probe_headv2b.py (content-type routing, connection/TE add
rejection, after-sent statuses, stream end/write statuses).
Statuses are reported on the wire as x-run lengths (status+1)
because GT's stdout digit channel and exit-code channel are
unreliable in the GT asm arm (see residuals).

## Fixes landed in this cell

1. Referee silent acceptance: an @const ref used as an op
   operand (add &B, x / add buf, &B) was accepted; GT traps
   UnknownRegister. Const refs remain valid as assignment RHS,
   call arguments, memcpy source and return values (all
   GT-probed). lib/referee.ml Op and Ptr_add cases.
2. stream_end closed the socket unconditionally, breaking
   keep-alive recycle after a chunked stream. GT endChunked
   marks response_done only; req_free recycles. Close removed
   from sa_http_server_resp_stream_end.
3. add_header_v2 after sent returned 2 (closed); GT setHeader
   raises ResponseAlreadySent, which statusFromError maps to
   io_error 6. Now 6.
4. resp_set_content_type (v1) returned ok unconditionally. GT
   returns AbiStatus.failed (2) for an invalid resp, a null
   pointer, an invalid header value, or an already-sent
   response. Now checks all four, with GT's validHeaderValue
   rule (HTAB allowed, other C0 controls and DEL rejected).
5. stream_write_v2 and stream_end_v2 ignored timeout_ms. Both
   now poll POLLOUT with the GT status mapping (would_block 1
   at timeout 0, timeout 3, io_error 6, closed 2 on HUP),
   matching send_v2/send_head_v2 which already polled.

## Differential readings (both arms, same .sa)

headv2: resp1 head byte-identical (content-length 5,
content-type text/plain, extras X-Zeta then x-alpha in
insertion order with supplied case, keep-alive); second
request on the same connection answered 204 by both arms;
ahcl (content-length add) = 5, head1 = 0, head2
(already-sent) = 6, head3 (timeout_ms 0, writable) = 0.

headv2b: resp1 content-type routed to text/html via
add_header "cOnTeNt-TyPe" in both arms; resp2 chunked stream
byte-identical (2/ab/0 chunks, X-Late extra). Statuses
(s1..sc): 0, 5, 5, 0, 6, 2, 6, 0, 0, 0, 2, 2 — s1 content-type
add, s2 connection add, s3 transfer-encoding add, s4 send_v2,
s5 add after sent, s6 set_content_type after sent (v1
AbiStatus.failed), s7 send_v2 twice, s8 stream add_header,
s9 stream write, sa stream end, sb write after end, sc end
twice. GT wire-confirmed 9 of 12 (s2, s4, s5, s6, s8, s9, sa,
sb, sc); s1, s3, s7 match GT source semantics (h01 add /
h03 send) and ours, but the GT arm's report headers for
exactly those three calls are deterministically dropped by
the GT probe channel (see residuals).

## Hark self-checks

1. Differential: GT arm built from the same .sa with the cell 1
   link line; response bytes compared directly, statuses via
   wire length channel on both arms.
2. Counterexamples: silent acceptance (const-ref op operand,
   set_content_type after sent, stream_end close) each caught
   by a probe before the fix and green after; mistranslation
   (already-sent 2 vs 6, AbiStatus 1 vs 2) pinned by wire
   statuses; false rejection (bare ptr var to &param) probed
   both arms — both reject, no divergence.
3. Corpus hygiene: expected statuses taken from GT wire
   readings and GT source (h01/h03/h04/h05), not from our
   prior behavior; the two places where our prior behavior
   disagreed (s5, s6) were changed to GT.
4. Harness in-repo: this directory; GT arm reproduction uses
   the cell 1 link line on 25027.
5. Claim surface: every v2 entry point exercised above has a
   probe cell; timeout behavior probed at timeout_ms 0 on a
   writable socket (full-send-buffer timeout cell not probed —
   registered below).

## Residuals

- GT probe channels: GT asm arm returns exit code 216 for
  `return 0` and for `return head1*16+head2` (6), prints
  garbage for DIGITS-indexed bytes, and deterministically
  drops three report headers in headv2b (s1, s3, s7) while
  reporting the other nine. Wire length headers and GT source
  agree everywhere else; treated as GT-side channel artifacts,
  not http divergences. A GT-side look at u32 return width /
  regalloc liveness across calls is suggested to muse.
- Poll-before-sent-check ordering: GT send_head_v2/send_v2
  poll before the already-sent check; ours checks sent first.
  Observable only on an unwritable socket with an
  already-sent response; not probed.
- Full-send-buffer timeout cell (poll timeout 3 /
  would_block 1 on a stalled peer) not probed; mapping copied
  from GT pollStream.
- Interp arm http surface still diverges (capitalized heads,
  always close); asm arm is the target per AGENTS.md.
- Pipelined requests (two requests in one recv) on a recycled
  connection: leftover bytes are not carried into the next
  accept; sequential keep-alive is verified.
- 302 demo with a request lacking the content-type header:
  get_header fails on both arms leaving the out slots
  untouched (GT contract), and the demo then dereferences the
  untouched hdr_ptr slot. GT survives on leftover stack
  content and prints error; ours faults on the zero page.
  Program-level UB on a missing header, identical API
  contract; with the header present both arms print ok and
  exit clean (ours exit 0 verified).
- Regression: test_sci 456 passed / 0 failed after this cell;
  cell 1 302 six-shape probe re-run byte-identical to cell 1
  readings.

## Next

Cell 3: slanginx .sla pipeline — src/main.sla through the sla
frontend to .sa, then ocaml-sci check/build-asm against GT,
per NGINX-PREP-59527.md.
