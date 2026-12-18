# RESULT-NGINX-CELL6-60337

Cell 6 of the ocaml-sci nginx target (muse 60337: websocket v2
unit). Server-side websocket v2 surface differentially priced
against GT and brought to parity: upgrade_v2, poll_v2, read_v2,
write_v2, close_v2, free_v2. GT arm: sci Zig arm on 25027,
LLVM build (`sa build`, /media/vdb/cb-seg94-land), same .sa
servers and same raw-socket probes on both arms; readings
reported on the wire as x-run header lengths (status+1).

GT asm arm is unusable for this surface (priced, GT-side):
`sa build-asm` links, but the binary segfaults in
upgrade_v2 findHeader with req=<_start> (the GT asm &ptr ABI
defect already priced in cell 4). All GT readings below are
the LLVM arm, as in cell 4.

## Differential readings (identical on both arms after fixes)

- wsv2b (pipelined text/ping/binary300/close): frames
  [(1,hello),(10,p1),(2,300B),(8,1000 srv)] byte-identical;
  statuses identical: plain upgrade 5, upgrade 0, poll 0 ev1,
  read 0, echo write 0, write opcode3 = 5 (no frame),
  rd2 0/op2 (ping auto-ponged, not surfaced), rd3 0/op8
  (close delivered), rd4/rd5 2, close_v2 after peer close
  = 0 with close frame (1000,srv) echoed, write/read after
  close 2, free 0. 101 head bytes identical (lowercase
  upgrade/connection/sec-websocket-accept, RFC sample key
  accept s3pPLMBiTxaQ9kYGzzhZRbK+xOo=).
- wsv2c (would_block/timeout/unmasked): read with no data
  = 1, poll(1,0) = 1 ev0, poll(1,300) = 3 ev0, poll then
  unmasked frame read = 5, next read 2, write 2, poll 2 ev4,
  close_v2 2, free 0.
- wsv2d (fragmentation/RSV): fragmented text he+llo delivered
  as one text message, echoed; RSV1 frame read = 5.
- wsv2e (write/close validation): write text invalid UTF-8
  = 5, write ping 126B = 4, write opcode8 = 5, close(1015)
  = 5, close(2000) = 0 (close frame 2000 ok on wire), write
  after close_sent = 2, poll 0, read peer close = 0/op8,
  close_v2 after close_sent = 2, free 0.
- wsv2f (upgrade rejections): missing key 5, version 12 → 5,
  non-base64 key 5, Connection: xupgrade 5, valid → 101 +
  close frame.
- wsv2g..wsv2m (invalid frames): binary 20B vs max_len 10
  → 4; close payload len1 → 5; non-minimal 126-form length
  → 5; text invalid UTF-8 → 5; close code 1006 on wire → 5;
  fragmented ping → 5; continuation first → 5. free 0 each.
- wsv2n: 70000-byte binary (127-form) echo byte-identical.
- wsv2o: poll(2,0) = 0 ev2; close_v2 = 0; poll after
  close_sent = 0 ev1; read = 0/op8; poll after close_received
  = 2 ev4; free 0.

## Divergences found and fixed (emit_asm server ws v2)

1. write_v2 accepted any opcode (masked to 4 bits) and
   emitted reserved-opcode frames (opcode3 frame on wire,
   status 0). GT writeFrameV2: opcode must be 1/2/9/10 else
   invalid 5; ping/pong payload >125 → too_large 4; text
   payload must be valid UTF-8 else 5. All three checks
   added, GT check order preserved (closed → len → opcode
   → ping/pong len → UTF-8).
2. read_v2 blocked until a full frame arrived. GT v2 socket
   is non-blocking (enableV2): read returns would_block 1
   when no complete frame is buffered, with incoming bytes
   and fragmented-message state preserved across calls.
   Rewrote server read_v2 GT-style: mmap incoming buffer
   (16MiB+14), decode-from-buffer (RSV, mask bit, minimal
   length forms, payload>max_len → too_large, control
   fin/125, opcode set), MSG_DONTWAIT recv, EOF → closed,
   EAGAIN → would_block. Slot fields: [40] split into
   peer_closed/close_sent/close_received flag bits,
   [48]/[56] incoming ptr/len, [8]/[16]/[24] fragmented
   buf/len/opcode. v1 read keeps the blocking path.
3. Close handling conflated peer-close with local close:
   read of a close frame set the single closed flag, so
   close_v2 after peer close returned 2 and no close reply
   was sent. GT: close_received does not block close_v2
   (reply sent, status 0); peer_closed/close_sent do.
   Flag split fixes close_v2, write_v2 (close_received →
   closed), poll_v2 (peer_closed/close_received → closed
   event) and read entry (peer_closed/close_received → 2).
4. Read-side validation gaps vs GT decode/readFrameV2:
   non-minimal length encodings accepted; text UTF-8 not
   validated; close payload len1 delivered; close code
   and close-reason UTF-8 not validated. All now invalid 5
   with peer_closed set, matching GT. New strict UTF-8
   validator (.Lws_utf8_valid, RFC3629 incl. overlong /
   surrogate / >U+10FFFF rejection).
5. close_v2 code range: ours rejected 1016-2999. GT
   validCloseCode is 1000-4999 excluding 1004/1005/1006/
   1015; close(2000) now accepted. Reason UTF-8 validated.
6. poll_v2 revents mapping: POLLERR/POLLNVAL now io_error 6
   with events 0 (GT pollStream); POLLIN|POLLHUP now
   status 0 with events readable|closed (was closed 2);
   poll syscall error → 6 (was treated as timeout).
7. upgrade_v2: Connection header was substring-matched
   (xupgrade accepted); now comma-token matched
   case-insensitively (GT headerContainsToken).
   Sec-WebSocket-Key now base64-validated (24 chars,
   alphabet, == padding, canonical pad bits → 16 bytes;
   GT validWebSocketKey). 101 head bytes already matched GT.
8. Shared .Lws_read_exact TLS dispatch tested slot[40]!=0;
   server slot[40] is now flag bits (<=7) while client
   slot[40] is a TLS pointer. Threshold raised to >=4096
   so v1 server reads after close_sent stay on the plain
   recv path; client behavior unchanged.

## GT-side findings (priced, not patched over)

- GT LLVM arm segfaults (free of 0x10a4) in req_free of the
  websocket request after free_v2, in every scenario; the
  report is delivered first by probe design, then the
  process dies (exit 139). Ours exits 0. GT v1 upgrade calls
  request.freeResources() at upgrade time; req_free later
  double-frees. Recorded for muse; slanginx never upgrades,
  so the GT slanginx differential is unaffected.
- GT parser rejects \xff escapes inside utf8 consts
  (InvalidUtf8 at flattening); ours accepts them and emits
  the raw bytes. Parser-surface divergence outside this
  cell's runtime scope; probes were rewritten to construct
  invalid UTF-8 at runtime. Flagged for a parser cell.

## Hark self-checks

1. Differential: GT LLVM arm ran the identical .sa servers
   and probes; frame bytes and every status compared across
   arms. GT source (h03/h04/h05 decodeV2Frame, readFrameV2,
   writeFrameV2, closeWebSocketV2, pollStream,
   validWebSocketKey) confirmed each priced behavior is
   deliberate GT semantics, not GT accidents.
2. Counterexamples: silent acceptance (opcode3 write,
   non-minimal lengths, invalid UTF-8 text, len1 close,
   1006 close code, xupgrade connection, non-base64 key)
   each priced by a named probe before the fix;
   mistranslation (blocking read vs would_block, missing
   close reply, poll HUP mapping) priced by wsv2c/o and
   wsv2b; false rejection guarded by wsv2d fragmented echo,
   wsv2n 70000-byte echo, close(2000) acceptance.
3. Corpus hygiene: expected readings taken from GT arm
   output and GT source, never from our prior behavior;
   the one probe-expectation change (opcode3_frame) records
   GT's rejection, with the pre-fix ours reading kept in
   ours-run2-20261217-2022.log.
4. Harness in-repo: this directory (wsv2*.sa, probe_wsv2*.py,
   gen_wsv2c.py, ours_* and gt_* logs). GT reproduction:
   /media/vdb/xiaohuoji-work/nginx-cell6-gt/ on 25027
   (run_b.sh, run_c.sh, gt_c_run.log md5 d6295a81).
5. Claim surface: upgrade (5 rejection shapes + valid),
   poll (would_block/timeout/writable/after-close states),
   read (would_block, fragmentation, RSV, unmasked,
   oversized, non-minimal, UTF-8, close-code shapes),
   write (opcode set, ping length, UTF-8, after-close),
   close (code range, reply after peer close, after
   close_sent), free — each has a probe cell above.

## Residuals

- Client websocket v2 (sa_http_websocket_*_v2) not priced
  this cell: GT client is a separate implementation
  (sa_http_client/v2_frames.zig, non-blocking poll-based
  fill, masked-server-frame rejection). Ours client read
  blocks and client write lacks the text UTF-8 check.
  Next-unit candidate.
- Write stall behavior: GT queues pending writes on a
  non-blocking socket (write returns ok, poll writable
  flushes); ours send_all blocks on the fd. Observable only
  against a stalled peer; not priced this cell.
- Mixing v1 and v2 reads on one handle: GT v1 read bypasses
  the v2 incoming buffer (bytes can be lost GT-side too);
  ours v1/v2 share slot fields differently. Pathological;
  not priced.
- Payload allocation still uses the 16MiB bump heap
  (.Lh_alloc_raw); a near-16MiB single frame can fail
  allocation where GT malloc succeeds. Incoming buffer is
  mmap'd; payload path unchanged from v1.
- Regression: test_sci 456 passed / 0 failed
  (test_sci_cell6.log); cell2 headv2/headv2b probes green;
  cell4 probe_gtdiff 9/9 and slanginx acceptance 49/0 on
  the rebuilt binary.

## Next

Cell 5 multi-slot recycled pool + per-connection carry
(probe checkpoint 9d7a39c), then client websocket v2
differential.
