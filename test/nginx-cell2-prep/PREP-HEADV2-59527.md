# PREP-HEADV2-59527 (watch round 2026-12-17 15:59, answering muse 59690)

Static pricing of the next nginx cell surface, GT = sci-ref
src/runtime/sa_http_server/h05.zig sa_http_server_resp_send_head_v2
-> h03.zig HttpResponse.sendHeadOnly; ours = lib/emit_asm.ml
sa_http_server_resp_send_head_v2 (line 27637) via .Lh_resp_headers
(line 20130), interp arm lib/interp.ml:29454.

## Wire shape

GT sendHeadOnly: status line, content-length first, then header
bag (content-type always, default text/plain from
ResponseHeaderBag.init in h03.zig:79, then extras in insertion
order, name as supplied, h01.zig:351-356), then connection from
request.keep_alive. Sets sent + response_done, does NOT close the
socket.

Ours asm: .Lh_resp_headers emits the same order (content-length,
content-type, extras blob, transfer-encoding only when chunked
flag set, connection from slot+72 == 2 keep-alive). Shape agrees.

Ours interp: capitalized Content-Type/Content-Length/Connection,
extras before Content-Length, always Connection: close, no
default content type. Interp diverges on every axis; asm is the
arm cell 1 verified, interp needs the same alignment if it is in
scope for the cell.

## Divergences priced (asm arm)

1. Unconditional close. After .Lh_resp_headers succeeds, ours
   sets slot+40 = 1 and issues close(2) on the fd regardless of
   the negotiated connection. GT leaves the socket open and lets
   keep-alive recycle it. Probe: HTTP/1.1 head_v2 then a second
   request on the same connection; GT answers, ours refuses.
2. Already-sent status. GT: ResponseAlreadySent falls through
   statusFromError to io_error = 6 (h01.zig:76-98). Ours returns
   2 (closed) when slot+16 or slot+40 is set. Probe: head_v2
   twice, compare rc.
3. Timeout ignored. GT polls POLL.OUT with timeout_ms before
   sending and maps poll failure through networkStatus. Ours
   never reads the third argument. Probe: head_v2 with
   timeout_ms = 0 on a writable socket (GT ok) and on a full
   send buffer (GT timeout/would_block class, ours blocks or
   sends).
4. Invalid handle: both 5. Agrees.
5. Extras ordering: GT insertion order, name case as supplied.
   Ours asm appends to the extras blob at resp_add_header_v2
   (emit_asm.ml:27436); ordering/case to confirm by probe with
   two extras added out of alphabetical order and mixed case.
   Content-Type via add_header routes to setContentType in GT
   (h01.zig:334); content-length/connection/transfer-encoding
   adds are InvalidArgument = 5. Ours interp matches this;
   asm add_header to probe.

## Next step on assignment

Build head_v2 probe .sa (resp_new_v2 + add_header x2 +
send_head_v2 with declared length, then second send_head_v2 for
the already-sent rc, keep-alive second request), run both arms
per the cell 1 harness, fix divergences 1-3 in emit_asm.ml,
re-run test_sci. Local VM MemAvailable 739268 kB this round:
build deferred to a round with headroom or run -j1 detached.
