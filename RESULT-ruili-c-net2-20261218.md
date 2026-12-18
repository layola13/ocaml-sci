# RESULT ruili-c std_net+net_plain segment two (IO backbone cut 2/4, udp both generations)

Date: 2026-12-18. Branch `ruili-c`, baseline `61cd8216ffdf49e5d71083e1838276c98978a8c4`
(segment one tcp, pushed to layola13/ocaml-sci and read back).
Proactive self-taken segment under the user order of 2026-12-17 16:45;
a muse order, if it arrives, supersedes. Worker did not push; the main
session pushes and reads back.

## Scope

72 names into the core surface, semantics mirrored verbatim from
lib/interp.ml: std 51 (`sa_std_net_udp_*`: bind, broadcast, connect,
connect_addr, from_raw_fd, join_multicast_v4, join_multicast_v6,
leave_multicast_v4, leave_multicast_v6, local_addr, multicast_hops_v6,
multicast_if_v4, multicast_if_v6, multicast_loop_v4, multicast_loop_v6,
multicast_ttl_v4, only_v6, peek, peek_from, peer_addr, read_timeout,
recv, recv_buffer_size, recv_from, recv_from_vectored, recv_msg,
recv_multi, send, send_buffer_size, send_to, send_to_addr,
send_to_vectored, send_vectored, set_broadcast, set_multicast_hops_v6,
set_multicast_if_v4, set_multicast_if_v6, set_multicast_loop_v4,
set_multicast_loop_v6, set_multicast_ttl_v4, set_nonblocking,
set_only_v6, set_read_timeout, set_recv_buffer_size,
set_send_buffer_size, set_ttl, set_write_timeout, take_error, try_clone,
ttl, write_timeout) and plain 21 (`sa_net_udp_*`: bind, close, connect,
join_multicast_v4, join_multicast_v6, leave_multicast_v4,
leave_multicast_v6, local_addr, peek, peek_from, recv, recv_from, send,
send_to, set_broadcast, set_multicast_loop_v4, set_multicast_ttl_v4,
set_nonblocking, set_read_timeout, set_ttl, set_write_timeout).

Udp handles are kind 3 in the shared segment-one net fd table over
`sa_fs_alloc` (base 1000000); addr/opt tables shared as registered.
No fallible udp names exist in the interpreter (plain bind/local_addr
return handle-or-error-code, data arms n/-2/-6, control 0/2/6), so no
`sa_fr` status additions. SA_CORE_LINK override unchanged; zero new
link dependencies (libc socket calls only; `send`/`sendto`/`recvfrom`
added to the libc_externs anti-hijack list).

Cross-table completion in scope: `sa_cx_fs_std_close` now consults
kind 3 after listener, before fs files (interpreter order stream,
listener, udp, fs); `sa_cx_fd_dup`/`sa_cx_fd_into_raw`/`sa_cx_fd_as_raw`
now consult the net table after fs files (interpreter
net_fd_of_handle order stream, listener, udp), closing the same gap
for tcp handles. `fd_is_terminal` stays fs-only, as in the interpreter.

## Semantics mirrored (interpreter quirks kept verbatim)

- bind: out cleared first (std), empty/0.0.0.0 wildcard, resolve
  failure 3, NUL in host 3, null host with len>0 6, SOCK_DGRAM, no
  SO_REUSEADDR, bind error through fs_err_code (address-in-use 6);
  plain returns the handle or the positive error code.
- connect/connect_addr: either handle miss 2, resolve/host failure 6
  (not 3), connect failure 6.
- send/send_to/send_to_addr: std out form codes 0/2/6, plain return
  n/-2/-6; negative len or null buf with len>0 is 6/-6; len 0 sends an
  empty datagram.
- recv/peek: std recv is the fs_read_into shape (cap<=0 returns out 0,
  rc 0, datagram kept, after the miss check); std peek and plain
  recv/peek negative cap 6/-6; cap 0 plain recv consumes the datagram,
  peek returns 0. recv_from/peek_from always allocate the addr handle
  (std) / only on success and only when declared (plain).
- local_addr/peer_addr/try_clone/from_raw_fd/set_nonblocking/
  take_error reuse the kind-parameterised segment-one helpers
  (peer_addr and the opt-set check generalised to a kind argument;
  tcp plain opt arms now pass kind 2). take_error on udp checks the
  handle, unlike the tcp stream form.
- Opt set/get pairs over keys rtime/wtime/bcast/ttl/rcvbuf/sndbuf/
  mloop4/mttl4/mloop6/mhops6/onlyv6/mif4/mif6. Std forms never check
  the handle; plain set_read_timeout/set_write_timeout/set_broadcast/
  set_ttl check kind 3 (miss 2); plain set_multicast_loop_v4 and
  set_multicast_ttl_v4 share the std arm and do not check. Std
  join/leave always return 0 unchecked; plain join/leave check
  (0/2). set_multicast_if_v4 packs 4 bytes little-endian, null ptr 6,
  unchecked; get writes 4 bytes when the ptr is non-null.
  multicast_if_v6 get is a U32 store (upper bytes of the slot kept).
- Vectored: count 0 clears out and returns 1 before the handle check;
  miss 2. send_vectored writes each segment as its own datagram
  (negative segment len is an empty segment); send_to_vectored
  resolves first, then sendto per segment (negative len 6);
  recv_from_vectored recvfrom per segment, stops at the first short
  segment, allocates the addr handle once at the end from the last
  peer; a mid-loop error returns 6 with no outs written.
- recv_msg (9 args): null out_n returns 1 before anything; outs
  cleared (out_n, o6 U32, o7 U64, o8 U32); miss 2; a 70000-byte peek
  decides the truncation flag (peeked > cap sets flag 8); negative cap
  returns 6 after the peek with the datagram kept; cap 0 is peek-only
  (n=0); addr handle allocated before the local handle (numbering
  order); o6/o7 cleared and never written; flag written last; a
  getsockname failure returns 6 after out/addr are written with the
  flag unwritten (interpreter-identical partial writes).
- recv_multi (8 args): null out 1, out cleared, null lens 1,
  max_msgs <=0 or >64 is 1, slot <=0 is 1, buf_cap < slot*max_msgs
  is 1 (overflow-safe comparison); miss 2; first recv blocks, the
  rest poll with select-0; U64 lens per message; one addr handle per
  message only when addrs is non-null; a mid-loop error returns 6
  with out still 0 and partial lens/addrs/consumption standing.

## Probes

Two differential cases in test/test_sci.ml, verified against the
interpreter first (`sa run` ok, exit 0 for both), loopback only:
`core_net_udp_std` 271 checks, `core_net_udp_plain` 68 checks, 339
total. Fixed loopback ports 49317 (std) / 49318 (plain) because udp
bind has no bound-port out. This environment returns EPERM for
unconnected sendto and for a second connect on a connected udp
socket, and connected receivers filter other senders; interpreter and
C hit the same syscalls, but the probes do not pin EPERM: they connect
before send_to, use fresh sockets for connect_addr, and run the
connect_addr test before the receiver connects to a peer.

Coverage: bind/conflict/wildcard/v6 ::1, local/peer addr handle
numbering, send_to/peek/peek_from/recv_from/send_to_addr reply,
truncation, cap-0 recv keeps (std) vs consumes (plain), negative cap,
empty datagram, negative send len, all miss arms (std 2, plain data
-2, plain control 2), try_clone, from_raw_fd negative, fd_as_raw/
fd_dup/fd_into_raw/fd_close_raw on a udp handle, every opt set/get
round-trip plus miss-handle opt set/get, std join/leave 0 on miss,
multicast_if_v4 packed bytes and null ptr 6, multicast_if_v6 U32
store with upper bytes preserved, nonblocking would-block 6/-6,
vectored send/send_to/recv_from including count-0 returning 1 with
out cleared and short-segment stop, recv_msg truncation flag 8,
addr+local allocation order, cap-0 peek-only, null out 1, miss clears
outs, negative cap 6, recv_multi three datagrams with lens/addrs/
bytes plus validation (max 0/65, slot 0, small buf_cap, null lens,
null out, miss) and the addrs-null form, closes via sa_std_close
(repeat 2), sa_fs_file_close, and plain close (repeat 2).

Fail-before (probes checkpoint, weak stubs): 647 passed; 2 failed,
exactly the two new cases. Pass-after: 649 passed; 0 failed; 0 skipped.

Manual checks: build-c + `cc -std=c99 -pedantic-errors -Wall -Wextra`
both probes ok exit 0 (only unused-parameter/const/helper warnings);
ASan/UBSan (detect_leaks=0) both ok exit 0; arity-mismatch
declarations fall back to the weak-stub sentinel (abort, stderr
message); a program declaring no net/fs names emits zero `sa_cx_net`
and zero `sa_cx_fs` symbols.

## Residuals

- Remaining cuts: unix both generations 46, addr/error/socket/misc/
  netx 38, then http_server 54, http_client 62 (https waits on the tls
  strong symbol). tls/ssh/quic/db/keyring/ts/C-class not mirrored per
  muse rulings.
- Windows forms unverified (tables exist, socket arms fail 6/2, plain
  data -6/-2), same as segment one. Oversized cap/len single-call
  truncation at 1GiB, null-out safe-side guards, partial override,
  abort-vs-sentinel, repo AGENTS.md C-backend-deferred note, emit_asm
  divergences, json empty-key crash alignment: unchanged, rulings
  pending as registered before.
- Name resolution stays gethostbyname (v4 only; v6-only hostname
  diverges, registered in segment one); v6 addr host text read arms
  land in cut 4. Opt entries are never removed on close (interpreter
  identical). from_raw_fd is unchecked (interpreter identical).
