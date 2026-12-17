# RESULT ruili-c std_net+net_plain segment four (IO backbone cut 4/4)

Date: 2026-12-18. Branch `ruili-c`, base
`5b09eebf5e4eeefc31536cf5bcc108ab024c87cc` (segment three
unix, pushed). OCaml 5.3.0 / dune 3.25.0, local
`~/workspace/ocaml-sci`, no 25027. Suite baseline
652 passed; 0 failed.

Commits:

- checkpoint `d402b5e1159e7bea5cf7fb976e6c800385c2fc48`
  (5 probes into test_sci, +4169 lines)
- implementation `53fff33dd3b075595d9f6e8ce13be679d06200a8`
  (lib/emit_c.ml +1556/-12)
- this RESULT (new head, worktree clean after suite
  residue cleanup)

## Cut

std_net (166) + net_plain/netx (60) = 226 names, cut by
sub-family (segment one registration): tcp 70 done,
udp 72 done, unix 46 done, **addr/error/socket/misc/
netx 38 (this segment)**. The std_net+net_plain whole
family is closed: net_externs mechanically counts 226
distinct names, all in core_externs (958 distinct).

## Expansion (38 core, SA_CORE_LINK, zero new link deps)

- addr std 6: addr_format, addr_list_next,
  addr_list_remaining, addr_list_reset, addr_list_free,
  addr_reverse_lookup.
- addr plain 6: addr_host, addr_host_len, addr_port,
  addr_family, addr_scope_id, addr_free (fallible, real
  status through sa_fr).
- error 6: error_code_from_status,
  error_code_from_posix_errno, error_code_from_wsa_error,
  error_code_from_native_error, error_platform,
  error_code_name.
- socket 4: socket_setsockopt, socket_getsockopt,
  socket_setsockopt_int, socket_getsockopt_int.
- misc 9: hostname, interface_addresses_json,
  sha256_hex, ja3_hash, ja4_hash12, poll_wait,
  raw_socket, to_socket_addr_first, to_socket_addr_list.
- netx 7: netx_init, netx_listen, netx_recv_ticket,
  netx_push_outbound, netx_broadcast, netx_close_slot,
  netx_shutdown.

Addr/list handles come from the shared sa_fs_alloc
counter (base 1000000); the std last-error state is now
also emitted for net-only programs (the io+time block
keeps sole ownership when present, verified one
definition in a mixed io+net program). Plain addr read
arms derive host text from the stored ip — v6 eight
uncompressed lowercase hex groups plus %scope when
nonzero, the segment-one residual pinned here (::1 host
len 15, fe80::1%lo scope 1 host len 20, mapped
::ffff:127.0.0.1 host len 21) — interned through the
shared sa_cx_fs_intern, so same-text pointers are
identical and survive addr_free. A plain-read miss sets
last-error 2, a hit does not reset it; addr_free
hit/miss sets 0/2. Zone scope resolution now also
accepts interface names via if_nametoindex (interpreter
parse_scope_zone), and sockaddr-created addrs keep their
sin6_scope_id. gethostname/gethostbyaddr/getifaddrs/
freeifaddrs/if_nametoindex joined libc_externs against
hijack; gethostname is self-declared (glibc unistd.h
hides it under strict C99), ifaddrs/net-if are guarded
includes.

Semantics mirrored: addr_format/reverse_lookup
finish_std arms verbatim (null out_len 1 before lookup,
miss 2 without clearing out_len on reverse, cap 9 with
out_len still 0 on format but full name length on
reverse, lookup failure 6); to_socket_addr_first/list
port range 1, resolve failure 6, list is a singleton on
resolve success with the gethostbyname address-list
fallback only on resolve miss, list_next allocates a
fresh addr handle per call, exhausted clears both outs,
miss leaves outs untouched, list_free always 0; error
mapping tables and code names copied verbatim (native =
posix table, platform 1, name partial copy 9, cap 0
returns 0 even with null buf, unknown codes "unknown");
sockopt bytes in their own (handle, level, opt) table
with no handle check, setsockopt also writes the
stream-opt "level:opt" entry 0 (opt key buffer widened
16 -> 48 so large level/opt keys stay exact),
setsockopt_int stores low 4 bytes little-endian without
the stream-opt write, getsockopt_int assembles them
back (high-bit value pinned), negative vlen stores
empty; hostname cap 9 with out_len cleared,
interface_addresses_json mirrors the interpreter
getifaddrs helper schema/cap into the shared sa_fmt
table; sha256/ja3/ja4 use self-contained digest cores
in the net block (crypto block is gated on crypto
names), cap checked before input read; poll_wait
resolves fs file -> stream -> listener -> udp like
net_fd_of_handle, interest bits 1/2, masks from ready
membership, EINTR retry, count 0 sleeps; raw_socket
validates domain/type/proto then registers kind 3 with
cloexec; netx slot counter from 1 per init, capacity
closes overflow accepts without a ticket, http/ws/raw
classification and websocket unmasking verbatim
(upgrade op3/proto2/flags2, frame op4 masked flag 8,
close op6 flags4), ticket layout u32/u16/u8/u8/ptr/
u32/u32, push/broadcast reactor check before message
validation, broadcast continues past bad slots and
returns 2, negative reactors init succeeds and every
reactor check then fails 2.

## Probes and readings

5 cases in test_sci, expectations verified against the
interpreter first (`sa run` ok / exit 2): 
core_net_addr_misc (435 checks), core_net_error_socket
(187), core_net_poll_raw (52), core_netx (159),
fallible addr_free double-free exit 2. Loopback only;
netx listens on fixed port 39117; reverse lookup pins
localhost for 127.0.0.1 and interface json pins
127.0.0.1/::1/scope_id presence on this machine;
raw_socket pins the environment arm {0 with handle,
4 with out cleared} (this machine denies raw: EPERM).

- fail-before suite: **652 passed; 5 failed; 0
  skipped**, failures exactly the five new probes.
- pass-after suite: **657 passed; 0 failed; 0 skipped**
  (652+5 new probes), no new failing names. (First
  pass-after run caught fs/proc-only programs missing
  the last-error definition, 641/16; emission condition
  widened to fs/proc/net and the suite re-run clean.)
- Manual build-c five cases
  `-std=c99 -pedantic-errors -Wall -Wextra` all pass
  (warnings only the pre-existing fallible shape and
  unused probe helpers); ASan/UBSan (detect_leaks=0)
  four main cases clean; arity mismatch falls back to
  the weak stub; an undeclared program emits zero
  sa_cx_net symbols; mixed io+net program carries one
  last-error definition.

## Residuals

- IO backbone next: http_server 54, then http_client
  62 (https waits on the tls strong symbol);
  tls/ssh/quic/db/keyring/ts/C-class not mirrored per
  muse ruling.
- Windows: tables and pure arms exist, socket arms
  fail 6/7, hostname empty, interface json 6,
  unverified (same as cuts 1-3).
- Name resolution stays gethostbyname (v6-only hostname
  and multi-family ordering diverge, cut 1 residual);
  reverse lookup uses gethostbyaddr on the numeric ip
  like the interpreter, results are resolver-dependent.
- Null out/buf safe-side guards where the interpreter
  crashes (hostname/digest/sockopt/reverse/error-name
  negative cap); poll fd >= FD_SETSIZE returns 6;
  netx simultaneous-event ticket order is listener then
  slot insertion order (interpreter hashtbl order);
  netx payload blocks are retained (no free API);
  send returning 0 marks the slot bad instead of the
  interpreter retry loop.
- Oversized cap/len truncation class, partial
  override, abort-vs-sentinel, repo AGENTS.md deferred,
  emit_asm divergences, json empty-key crash alignment
  unchanged.

Next: http_server whole family (54 names), unless muse
orders otherwise. IO backbone then http_client.
