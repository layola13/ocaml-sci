# PLAN-NGINX-CELL7-WSC2 (muse 60767: client websocket v2 differential)

Scope: client websocket v2 surface differentially priced against GT
(sci Zig arm, 25027): sa_http_client_websocket_connect_v2 /
connect_unix_v2 / req_websocket_connect_v2 /
req_websocket_connect_unix_v2, sa_http_websocket_poll_v2 /
read_v2 / write_v2 / close_v2 / free_v2. GT semantics from
src/runtime/sa_http_client/v2_frames.zig + v2_websocket.zig +
v2_core.zig (statuses ok0 would_block1 closed2 timeout3 too_large4
invalid5 io_error6; PollEvent readable1 writable2 closed4;
max_v2_message_bytes 16MiB).

Ours today (pre-fix survey): client v2 is thin wrappers over v1.
read_v2 calls blocking v1 read and maps every failure to 6;
write_v2 lacks text UTF-8 check and closed-state tracking;
close_v2 lacks reason UTF-8 check and close_sent tracking;
poll_v2 returns ok on timeout-0/no-events and accepts closed
interest; connect_v2 maps every failure to 6, accepts http://
urls, validates the 101 head by substring, sends Host with port.

GT semantics to price (from source, verified on GT arm):
- connect: url must start ws:// or wss:// (else 5), fragment 5,
  bad port 5, dial failure 2, head EOF 2, head >64KiB 4,
  status !=101 5, Upgrade value != websocket 5, Connection
  token missing 5, accept mismatch 5, request Host host-only,
  target path+query ("/" default), pipelined bytes after head
  preserved into frame buffer.
- read: non-blocking buffered decode. would_block 1 when no
  complete frame; RSV/masked-server/non-minimal-length/control
  fin+125/unknown opcode -> 5 with markClosed; payload>limit
  (max_len 0 -> 16MiB, else min(max_len,16MiB)) -> 4 with
  markClosed; ping auto-ponged not surfaced; pong consumed;
  close frame validated (len1 5, code in client set
  {1000,1001,1002,1003,1007,1008,1009,1010,1011,1012,1013,1014,
  3000-4999}, reason UTF-8) then payload echoed verbatim if
  close not sent, returns 2; text UTF-8 invalid -> 5 without
  consuming the frame and without markClosed; fragmentation
  reassembled, data-during-fragment 5, cumulative>limit 4;
  EOF -> 2. Buffered frames still parse after markClosed
  (pipelined text after close) - price GT quirk.
- write: opcode in {1,2,9,10} else 5; ping/pong >125 -> 4;
  text UTF-8 -> 5; closed/close_sent -> 2; payload >16MiB -> 4;
  frames masked, minimal length forms.
- close: code in client set else 5; reason >123 -> 4 (wins
  over bad code); reason UTF-8 -> 5; closed/close_sent -> 2.
- poll: interests 0 or bits outside {1,2} -> 5; closed handle
  -> 2 ev4; buffered data -> readable; timeout0 no-events -> 1;
  timeout>0 no-events -> 3; HUP -> closed event (status 2 if
  only closed, 0 if readable/writable also set); ERR/NVAL -> 6.

Harness: gen_wsc7.py emits .sa client programs (statuses printed
to stdout via sa_print_bytes decimal helper; read steps also
print op/len/byte-sum). probe_wsc7.py is a scripted raw-socket
ws server: records request head + client frames (mask bit,
length form, payload), plays per-scenario server frame scripts,
runs the client binary with timeout, merges readings.
GT arm: same .sa + probe on 25027, GT `sa build` (LLVM) in
/media/vdb/xiaohuoji-work/nginx-cell7-gt/.

Scenarios: a basic+close_sent reads; b server close + pipelined
text-after-close; c invalid frames (masked, RSV, non-minimal
126/127, opcode3, fragmented ping, continuation-first, bad
UTF-8 text x2 reads, oversized vs max_len, close len1/1006/
1015/2000/bad-reason-utf8, fragmented text, data-during-frag,
cumulative oversized, ping126, max_len0, partial+EOF, clean EOF);
d write/close validation; e poll matrix; f connect rejections
(200, bad accept, substring accept, xwebsocket, xupgrade,
1010, HTTP/1.0 101 valid, closed port, EOF, big head, garbage,
http url, fragment url, bad port, userinfo, query-no-path,
Host recording); g req_connect headers (custom + reserved);
h unix connect (valid, bad path, wss url, empty path).

Fix plan (emit_asm, v1 untouched except shared connect):
new client v2 state (sa_ws2c_state: mmap incoming buffer,
fragment buffer, closed/close_sent flags); GT-style read/poll/
write/close; connect error classes via sa_ws2c_conn_err set in
shared connect (dial/EOF 2, validation 5, big head 4, io 6),
strict 101 validation (GT v1 is equally strict), v2 Host
host-only via sa_ws_v2_mode flag, scheme/fragment pre-checks in
v2 wrappers, req header reserved-filter + validation.
test_sci wss bad101 expectation 6 -> 5 (GT ground truth).

Regression: test_sci full; cell6 server probes (wsv2b/c) and
cell4 gtdiff re-run; slanginx acceptance.
