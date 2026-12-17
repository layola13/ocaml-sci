# RESULT-NGINX-CELL7-60767

Cell 7 of the ocaml-sci nginx target (muse 60767: client
websocket v2 differential). The client-side websocket v2
surface (connect_v2 / connect_unix_v2 / req connect variants,
poll_v2, read_v2, write_v2, close_v2, free_v2,
req_add_header_v2) was differentially priced against GT and
brought to parity on both of our arms (x86-64 asm backend and
the OCaml interpreter). GT arm: sci Zig arm on 25027, LLVM
build (`sa build`, /media/vdb/cb-seg94-land), same .sa client
programs and same scripted raw-socket websocket server on
both arms (probe_wsc7.py, port 18095; unix scenarios on
/tmp/wsc7.sock; wss scenario over a self-signed TLS server,
cert wsc7cert.pem). Client steps print one line each:
S<idx>=<status> plus op/len/byte-sum for reads, events for
polls, written for writes; the probe also records the
normalized request head and every client frame
(fin/opcode/form/masked/payload).

GT semantics were read from GT source first
(src/runtime/sa_http_client/v2_frames.zig, v2_websocket.zig,
v2_core.zig) and every status class below was priced on the
GT arm before implementation. Statuses: ok 0, would_block 1,
closed 2, timeout 3, too_large 4, invalid 5, io_error 6.

## Pre-fix pricing (ours, recorded in ours_*_pre.log)

- read_v2 blocked (v1 wrapper): no would_block, no buffered
  decode; peer close delivered as an op8 message with
  status 0 and no close echo; writes after peer close = 0.
- write_v2 accepted opcode 3, invalid-UTF-8 text, ping 126;
  close_v2 accepted bad codes/reasons and double close.
- poll_v2 accepted interests 0/4/7 and returned 0 ev2.
- connect accepted substring handshakes (subaccept,
  xwebsocket, xupgrade, status 1010), http:// and fragment
  URLs; rejected HTTP/1.0 101; every failure class = 6;
  garbage head segfaulted (rc -11); query-no-path sent
  target / with Host including the query; req path sent
  duplicate Sec-WebSocket-Key and a forged Host header.
- frame decode accepted non-minimal 126/127 lengths,
  bad-UTF-8 text, close codes 1006/1015/2000 and 1-byte
  close; oversize/EOF/masked/RSV/unknown-op all = 6.

## Implementation

Asm (lib/emit_asm.ml): shared connect gained GT error
classes (dial/socket/EOF -> 2, validation/scheme/port -> 5,
head > 64KiB -> 4, send/recv-error/TLS/alloc -> 6), strict
101 validation (status token == 101, Upgrade value exactly
websocket case-insensitive, Connection token upgrade,
Sec-WebSocket-Accept exact 28-char match), host-only Host
header in v2 mode (v1 keeps the port rule), userinfo
stripping, query-no-path target /?query, strict port parse,
bracketed IPv6 dial (sockaddr_in6 built in asm), v2 user
headers emitted before sec-websocket-key with reserved
headers (connection/host/upgrade/sec-websocket-key/
sec-websocket-version) filtered and name/value validated
before dialing. New v2 state per slot (16MiB incoming
buffer seeded with handshake leftover, fragment state,
closed/close_sent flags): non-blocking buffered read with
GT parse order (RSV/masked/non-minimal/control/unknown-op
-> 5 + markClosed; payload > limit -> 4 + markClosed;
ping auto-ponged; close validated against the client code
set {1000-1014 minus 1004/1005/1006, 3000-4999} + UTF-8
reason, echoed verbatim, returns 2; bad-UTF-8 text -> 5
without consuming the frame; fragmentation reassembled
with cumulative limit; pipelined frames after a close frame
still delivered, matching GT's quirk), GT write/close
validation order, GT poll (interest validation, closed ->
2 ev4, would_block 1 vs timeout 3). v1 free now also
releases v2 state; slot fill zeroes it.

Interp (lib/interp.ml): same semantics mirrored —
ws_connect_handle returns GT error classes, v2 read/write/
close/poll rewritten to the GT state machine, SIGPIPE
ignored at interp start (TLS close_notify write after peer
close previously killed the process with rc -13).

test/test_sci.ml expectations moved to GT ground truth:
httpwsv2 closed-port connect 6 -> 2; httpwsunix bad-path /
req_connect / req_unix 6 -> 2; wss bad101 6 -> 5.

## Differential readings (66 scenarios, both our arms)

54 of 66 scenarios are byte-identical to GT on both arms
(statuses, op/len/sum, events, request heads, client
frames). The 12 differences are priced below; none is an
ours-side semantic divergence.

Exact-match families: a (full session incl. pipelined text
after close_sent, close echo, poll ev4), b (close echo +
pipelined text after peer close delivered, GT quirk
confirmed on GT arm), c_* frame-decode matrix (masked,
RSV1/RSV3, non-minimal 126/127, opcode 3, fragmented ping,
continuation-first, bad UTF-8 incl. overlong form with
double-read 5/5, oversize, limit equality 4096 delivers /
4097 -> 4, close payload len 1, close codes 1006/1015/
2000/5000 -> 5 and 1014/4999/empty -> 2 with verbatim
echo, bad close reason, fragmented text, data-after-
fragment-start, cumulative fragment overflow, ping 126,
max_len 0 -> 16MiB, partial-frame EOF, EOF, 70000-byte
binary, ping/pong interleave, 127-form length with MSB
set -> 5, empty text, ping interleaved mid-fragment),
d (write/close validation matrix), d_bigwrite (>16MiB -> 4),
e (poll matrix incl. buffered-readable and post-close
ev4), g (req headers: X-Custom retained, reserved
Sec-WebSocket-Key/Host dropped, GT header order), h (unix
connect), f_* connect matrix (HTTP/1.0 101 accepted,
closed port 2, bad port/port-abc 5, http URL 5, fragment
5, userinfo stripped, query-no-path target /?x=1,
pipelined frame after 101 head delivered, localhost),
h_badpath 2, h_wss 5, h_empty 5.

Priced differences:

1. GT connect error cleanup double-free (9 scenarios:
   f_200, f_badaccept, f_subaccept, f_xwebsocket,
   f_xupgrade, f_1010, f_garbage, f_bighead, f_eof): the GT
   client aborts with rc -6 (free(): double free detected
   in tcache 2) instead of returning the status its source
   intends (5 invalid / 4 too_large / 2 closed). Ours
   returns 5/4/6 per GT source classes (f_eof: server
   closes with the request unread, RST -> recv error ->
   6, matching GT rawRead error -> Io). GT-side defect;
   matching a crash is not parity.
2. GT wss connect double-free (scenario w): GT aborts
   rc -6 (double free or corruption) after the TLS
   handshake request reaches the server; ours completes
   the full wss session (connect 0, read wss1, write hi,
   close -> 2, free 0) on both arms. GT-side defect.
3. GT bracketed-IPv6 dial (f_ipv6): GT returns 2 (Closed)
   for ws://[::1]:18095/chat although ::1 is up on 25027;
   GT dialHost receives the bracketed host_slice and
   IpAddress.parse/HostName.init both reject it. Ours
   connects (Host: [::1]). GT-side defect; ours follows
   the RFC form.
4. f_pipeline server-side event line only: statuses and
   frames identical; the probe server records client-eof
   on GT and client-err:104 (RST) on ours when the client
   frees with the pipelined frame unread. Transport
   artifact of close timing, not a status divergence.

Residuals (ours, priced, not probed to parity):

- Write stall: GT poll-writable would_block plus a pending
  pong queue; ours send_all blocks (asm) / blocking send
  (interp). A full-send-buffer stall probe is timing-bound
  and was not priced; behavior differs only when the peer
  stops reading with a full buffer.
- DNS: GT dialHost resolves arbitrary hostnames
  (HostName.connect); ours resolves numeric IPv4/IPv6 and
  localhost only, other names fail dial -> 2. Pre-existing
  http-client-wide gap, unchanged by this cell.
- v1/v2 mixing on one handle is not differentially priced
  (GT keeps separate handle types; ours shares slots).
- Payload delivery allocation differs (bump heap vs GT
  malloc); observable only via out_ptr values, which the
  probe does not compare.

## Regressions

- test_sci: 456 passed / 0 failed (test_sci_cell7_final5.log,
  md5 7912a6f16da5d5ef02fab85c083b2200). Two priced
  non-cell7 items surfaced on the way: (a) wss verify interp
  failed in early cell7 runs because the rewritten
  ws_connect_handle collapsed Tls_fail to -6 (v1 surface
  then returned -5, expected -100); fixed by preserving the
  Tls_fail code on the v1 path (v2 still maps to 6), after
  which wss verify interp/asm both pass; the interp v2
  scenario log was rerun with the fixed binary and is
  byte-identical (interp_final2.log == interp_final.log).
  (b) tls server asm 1302 mtls openssl is timing-flaky
  (openssl s_client sleeps against a 0.5s server start):
  ok in cell6 (456/0), test_sci_cell7.log, final3 and
  final5; FAIL in final2/final4 under load. Not a cell7
  code path (TLS server asm untouched by this cell).
- cell6 server probes wsv2b/wsv2c rebuilt with the cell7
  compiler: readings identical to the cell6 records
  (cell7reg_b_probe.log / cell7reg_c_probe.log vs
  ours_b2_probe.log / ours_c-probe.log).
- cell4 probe_gtdiff on rebuilt slanginx: 9/9 PASS
  (gtdiff_cell7.log).
- slanginx acceptance on rebuilt binary: PASS 49 / FAIL 0
  (slanginx_acceptance_cell7.log).
- Three test_sci failures in the first cell7 run
  (asm e2e x509, asm e2e rsajwk, http retry asm) traced to
  summary-era global replaces that had stray-edited
  non-ws emit_asm code (rsp+72 -> rsp+64 in date/RSA/
  structured-text code, r13/r14 32-bit masking in an io
  wrapper, [rsp-8] -> [rsp] in netx send); each stray hunk
  was reverted against the cell5 base and the three tests
  re-verified green singly before the final full run.

## Hark self-checks

1. Differential: GT arm is sci's own Zig implementation
   built with sa build (LLVM) on 25027; identical .sa
   clients and identical scripted server on both arms;
   statuses, heads and frames compared byte-wise, never
   against our own expectations. GT readings in
   gt_probes*.log, ours in ours_final.log / ours_new.log,
   interp in interp_final.log / interp_new.log.
2. Counterexamples: silent acceptance hunted via substring
   handshakes (subaccept/xwebsocket/xupgrade/1010),
   non-minimal lengths, masked server frames, RSV bits,
   reserved-header injection (g), garbage head (pre-fix
   segfault); mistranslation via frame forms (126/127
   minimality, 300-byte and 70000-byte payloads), header
   order and Host forms (port/query/userinfo/IPv6);
   false rejection via HTTP/1.0 101, userinfo, query-no-
   path, localhost, limit-equality payload, close codes
   at set boundaries (1014/4999 valid, 5000 invalid),
   empty text, ping mid-fragment.
3. Corpus hygiene: every expected status was taken from
   the GT arm run or GT source, not from our behavior;
   pre-fix pricing (ours_*_pre.log) was recorded before
   implementation and the post-fix logs are separate
   files.
4. Harness in repo: gen_wsc7.py + probe_wsc7.py +
   wsc7*.sa + wsc7cert.pem in this directory reproduce
   both arms (GT: run_gt.sh on 25027 builds the same .sa
   with sa build; ours: build-asm + as/ld, interp: sa run).
5. Claim surface: connect (plain/unix/req/wss/IPv6/DNS-
   localhost), poll, read, write, close, free,
   req_add_header validation each have probes above;
   residuals (write stall, DNS, v1/v2 mixing) are named
   with the reason they are not claimed.
