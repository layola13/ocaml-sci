# RESULT ruili-c std_net+net_plain segment three (IO backbone cut 3/4)

Date: 2026-12-18. Branch `ruili-c`, base
`5299c5af63344ccab2d5e796734769c2b1449ab6` (segment two
udp, pushed). OCaml 5.3.0 / dune 3.25.0, local
`~/workspace/ocaml-sci`, no 25027. Suite baseline
649 passed; 0 failed.

Commits:

- checkpoint `b61d6f2` (3 probes into test_sci, +1572 lines)
- implementation `08bd922` (lib/emit_c.ml +806/-5)
- this RESULT (new head, worktree clean after suite
  residue cleanup)

## Cut

std_net (166) + net_plain/netx (60) = 226 names, cut by
sub-family (segment one registration): tcp 70 done,
udp 72 done, **unix both generations 46 (this segment:
std 39 + plain 7)**, addr/error/socket/misc/netx 38
remaining.

## Expansion (46 core, SA_CORE_LINK, zero new link deps)

- std unix stream/listener 20: listen/accept/accept_addr/
  connect/pair, addr_from_abstract_name/addr_from_pathname,
  listen_addr/connect_addr, listener_local_addr/
  listener_try_clone/listener_from_raw_fd,
  stream_local_addr/stream_peer_addr/stream_try_clone/
  stream_from_raw_fd, stream_set_passcred/stream_passcred/
  stream_set_mark/stream_peer_cred.
- std unix datagram 19: unbound/bind/bind_addr/pair/
  connect/connect_addr/try_clone/from_raw_fd/local_addr/
  peer_addr/set_passcred/passcred/set_mark/shutdown/
  send_to/send_to_addr/recv_from/peek_from/peer_cred.
- plain unix addr 7: addr_kind/addr_is_unnamed/
  addr_path_ptr/addr_path_len/addr_abstract_ptr/
  addr_abstract_len/addr_free (fallible, real status
  through sa_fr).

Names/arms mechanically checked: the 46 interpreter
dispatch names each appear once in core_externs, once in
net_externs, one emit arm each, no missing, no duplicate.
Unix listener/stream/datagram handles reuse net kinds
1/2/3 (the interpreter net_listeners/net_streams/
net_udps tables are shared across generations), so the
fs close and fd arms consult them unchanged; unix addr
handles (kind 0 unnamed, 1 pathname, 2 abstract, bytes
verbatim incl. embedded NULs) get their own table beside
net_addrs over the shared sa_fs_alloc counter (base
1000000). socketpair joined libc_externs against hijack;
path/abstract text pointers intern through the shared
sa_cx_fs_intern, so same-content pointers are identical
and survive addr_free, like the interpreter text cache.

Semantics mirrored: address conversion follows the
OCaml Unix stubs — an abstract peer/local address comes
back as kind 1 with a leading NUL byte (the interpreter
net_unix_of_sockaddr only sees the ADDR_UNIX string;
listener_local_addr on an abstract listener pins kind 1,
path_len 15 for a 14-byte name), and such a handle
binds/connects abstract again; pathname bytes with any
other embedded NUL fail ENOENT (3), over-long path or
abstract strings fail 6 (stub limit is a 107-byte
string: pathname 107 ok / 108 fails, abstract name 106
ok / 107 fails, all pinned against the interpreter);
the empty pathname autobinds on listen/bind and fails
EINVAL (1) on connect; listen backlog 128, no
SO_REUSEADDR; out slots cleared before the handle check
on every out arm, miss returns 2; passcred/mark are
pure opt-table ops and peer_cred answers the process
pid/uid/gid, both with no handle check; datagram
send_to/recv_from failures collapse to 6 (catch-all
arms), recv_from cap 0 consumes and still allocates the
peer addr, a null buffer with a nonempty datagram fails
6 after the recv with neither out written; shutdown
how 0/1/other maps receive/send/all. Cross-generation
sharing pinned: tcp stream write/read arms move bytes
over unix stream handles.

## Probes and readings

3 cases in test_sci, expectations verified against the
interpreter first (`sa run` ok / exit 2 in a clean dir),
socket paths relative in the suite cwd and removed at
probe start/end: core_net_unix_std (209 checks),
core_net_unix_addr (76), fallible addr_free double-free
exit 2.

- fail-before suite: **648 passed; 4 failed; 0
  skipped**, failures exactly the three new probes plus
  the pre-existing `tls server asm 1302 mtls openssl`
  flaky.
- pass-after suite: **652 passed; 0 failed; 0 skipped**
  (649+3 new probes, tls flaky passed), no new failing
  names.
- Manual build-c three cases
  `-std=c99 -pedantic-errors -Wall -Wextra` all pass
  (warnings only the pre-existing fallible shape and an
  unused probe helper); ASan/UBSan (detect_leaks=0)
  both main cases clean; arity mismatch falls back to
  the weak stub; an undeclared program emits zero
  sa_cx_net_unix/sa_cx_net_uaddr symbols.

## Residuals

- Remaining cut: addr/error/socket/misc/netx 38 names,
  then http_server 54, http_client 62 (https waits on
  the tls strong symbol); tls/ssh/quic/db/keyring/ts/
  C-class not mirrored per muse ruling.
- Windows: tables exist, every socket arm fails 6/2,
  peer_cred answers pid/0/0, unverified (same as cuts
  1-2).
- Autobind generated abstract names come back kind 1
  with the leading NUL, interpreter-identical; the
  generated name itself is not pinned.
- Oversized cap/len single-call truncation at 1GiB,
  null out safe-side guards, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred, emit_asm
  divergences, json empty-key crash alignment
  unchanged. Name resolution gethostbyname divergence
  from cut 1 unchanged.

Next: cut 4 addr/error/socket/misc/netx (38 names),
unless muse orders otherwise. IO backbone then
http_server -> http_client.
