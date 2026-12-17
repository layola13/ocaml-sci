# RESULT ruili-c std_net+net_plain segment one (IO backbone cut 1/4)

Date: 2026-12-18. Branch `ruili-c`, base
`defd36ebbd6782ea52f7985af8fd50c37968acea` (process whole
family, pushed). OCaml 5.3.0 / dune 3.25.0, local
`~/workspace/ocaml-sci`, no 25027. Suite baseline
642 passed; 1 failed (`tls server asm 1302 mtls openssl`
pre-existing flaky).

Commits:

- checkpoint `668c821` (4 probes into test_sci, +1380 lines)
- implementation `3fff545` (lib/emit_c.ml +1362/-14)
- stub pin replacement `feb9f65` + declaration shape
  `65efb91`/`ccc4993`
- this RESULT (new head, worktree clean after suite
  residue cleanup)

## Cut

std_net (166) + net_plain/netx (60) = 226 names over the
shared net_* tables, cut by sub-family so each cut is a
complete subset and the handle numbering is fixed by the
first cut:

1. **tcp both generations, 70 names (this segment)**:
   std 51 + plain 19.
2. udp both generations, 72 names (std 51 + plain 21).
3. unix both generations, 46 names (std 39 + plain 7).
4. addr/error/socket/misc/netx, 38 names (addr std 6 +
   plain 6, error 6, socket 4, misc 9, netx 7).

70+72+46+38 = 226. The addr and opt tables are built in
full here (local/peer/accept_addr produce addr handles,
connect_timeout_addr reads them); their read arms land
in cut 4.

## Expansion (70 core, SA_CORE_LINK, zero new link deps)

- std tcp 51: listen/accept/accept_addr/
  listener_local_addr/connect/connect_timeout/
  connect_timeout_addr/connect_timeout_all/stream_read/
  peek/write/read_vectored/write_vectored/
  stream_local_addr/peer_addr/try_clone x2/
  from_raw_fd x2/set_nonblocking x2, opt set/get
  (read/write timeout, nodelay, ttl, recv/send buffer
  size, linger, quickack, deferaccept, keepalive,
  keepalive_params, listener reuseaddr/reuseport/
  only_v6/ttl), take_error x2, send_file.
- plain tcp 19: listener_bind/connect/listener_accept/
  listener_local_addr/listener_close/stream_close/
  flush/peek/peer_addr/read/read_exact/set_nodelay/
  set_nonblocking/set_read_timeout/set_ttl/
  set_write_timeout/shutdown/write/write_all.

Handles from the shared `sa_fs_alloc` counter (base
1000000); listener/stream/addr/opt tables mirror the
interpreter net_listeners/net_streams/net_addrs/
net_stream_opts. The fs close arms now consult the net
tables (fs segment-one residual closed): file_close
removes every table entry for the handle, std_close
checks stream, listener, then fs file, then 1..3.
Socket libc names joined libc_externs against hijack.

Semantics mirrored: listen ""/0.0.0.0 wildcard, resolve
failure 3 (listen) vs 6 (connect), SO_REUSEADDR,
backlog 128, bound port out; connect_timeout port>65535
or timeout 0 -> 1 (checked before the addr lookup),
refused -> 3, nonblock+select+SO_ERROR; opt set/get are
pure table ops with no handle check on the std names
(the interpreter net_try_setsockopt_int is a no-op),
plain set arms check the stream and return 2; stream
take_error never checks, listener take_error does;
vectored count 0 -> 1 with out cleared, read_vectored
stops at the first short segment; send_file out null
-> 1, miss -> 2, offset out tracked, file position
restored; plain peek/write miss -> -2, failure -> -6;
plain peer_addr returns the addr handle or 2/6; plain
fallible nine carry a real status through sa_fr.

Resolution mirrors net_resolve order (ipv4 literal,
ipv6 scoped literal, then name lookup) but the name
step is gethostbyname: struct addrinfo is hidden under
strict C99 (`-std=c99 -pedantic-errors` rejects it), so
a v6-only hostname diverges. Bad-host arms are not
pinned in probes: this environment resolves wildcard
DNS, so the interpreter itself succeeds on invented
names; failure arms are pinned via port conflict and
refused loopback instead.

## Probes and readings

4 cases in test_sci, expectations verified against the
interpreter first (`sa run`, loopback only):
core_net_tcp_std (188 checks), core_net_tcp_plain (43),
fallible status exits 6 (bind conflict) and 2 (close
twice). Plain fallible names are declared plain u64 in
the main probe (value form); the status form is pinned
by the two exit cases.

- fail-before suite: **643 passed; 4 failed; 0
  skipped**, failures exactly the four new probes (tls
  flaky passed that round).
- pass-after suite: **647 passed; 0 failed; 0 skipped**
  (642+4 new probes, stub_f_net_listen pin replaced by
  the core mirror, tls flaky passed; two earlier rounds
  were cut by runtime restarts and rerun).
- Manual build-c four cases
  `-std=c99 -pedantic-errors -Wall -Wextra` all pass
  (warnings only unused probe helpers/const, the flush
  unused parameter, and the pre-existing fallible
  shape); ASan/UBSan (detect_leaks=0) both main cases
  clean; arity mismatch falls back to the weak stub;
  an undeclared program emits zero sa_cx_net/sa_cx_fs
  symbols.

## Residuals

- Name resolution is gethostbyname (v4 only) where the
  interpreter uses getaddrinfo first-result: v6-only
  hostnames and multi-family ordering diverge.
- Addr host text for v6 comes from inet_ntop, the
  interpreter stores the string_of_inet_addr text;
  read arms land in cut 4 and will pin the difference.
- Opt table entries are never removed on close (the
  interpreter net_stream_opts likewise); a reused handle
  number cannot occur (append-only counter).
- from_raw_fd registers the raw fd unchecked (negative
  -> 2 only), interpreter-identical; closing such a
  handle closes the real fd.
- Windows: tables exist, every socket arm fails 6/2,
  unverified.
- Oversized cap/len single-call truncation at 1GiB,
  null out safe-side guards, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred, emit_asm
  divergences, json empty-key crash alignment
  unchanged.

Next: cut 2 udp both generations (72 names), unless
muse orders otherwise. IO backbone then http_server ->
http_client.
