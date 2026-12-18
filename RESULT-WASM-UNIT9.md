# wasm unit 9 — sa_std_net large surface, small steps (2026-12-17)

Branch `xiaohuoche-wasm`. Muse DM 60311 next unit (sa_std_net
large surface in small steps), ack 60316. Per user order
2026-12-17 19:57 CST each subsection pushed and reported to Muse
separately. Inventory: interp dispatches 166 `sa_std_net_*` names
plus `sa_std_close` / `sa_std_last_error`; split into five
subsections by family. Handles share the `sa_net_*` maps (interp
kinds are shared: unix stream handles are tcp-stream kind, unix
datagram handles are udp kind). Status codes, validation order
and out-parameter writes mirror interp arms.

## 9a misc/addr — remote `0dfba926`, DM 60382

error_code_from_status/posix/wsa/native, error_platform,
error_code_name, sha256_hex/ja3_hash/ja4_hash12, hostname,
interface_addresses_json (os.networkInterfaces, interp schema;
fmt handle readable via sa_fs_read_buffer_*), to_socket_addr_
first/list + addr_list_next/remaining/reset/free, addr_format
(v6 eight uncompressed groups + %scope), addr_reverse_lookup,
sa_std_close, sa_std_last_error (finish_std semantics). Worker
gains dns resolve/reverse ops; parseIpv4 aligned to interp
(any digit width, saturate past 255).
`examples/std_net_misc.sa` 57 checks, wasm + interp both ok.

## 9b tcp core — remote `97e2b1cd`, DM 60401

connect/connect_timeout/connect_timeout_addr/connect_timeout_all
(port/timeout validation, resolve fail 6, connect fail 3),
listen (bound port U32), accept/accept_addr, listener/stream
local/peer addr, read/peek/write/read_vectored/write_vectored,
poll_wait (worker poll_multi; count 0 sleeps, unknown handle 2,
ready masks U32). Close goes through refcounted closeEntry.
EOF read returns 0 (readMore EOF no longer throws).
`examples/std_net_tcp.sa` 41 checks, both ok.

## 9c tcp opts/clone/raw_fd/send_file — remote `57169776`, DM 60421

Stream opts (read/write timeout, nodelay with real setNoDelay,
ttl, linger, quickack, deferaccept, keepalive with real
setKeepAlive + params idle, recv/send buffer size) and listener
reuseaddr/reuseport/only_v6/ttl stored per handle without handle
validation, always 0, exactly like interp. set_nonblocking
validates (unknown 2); nonblocking read/accept with no data
returns 6. take_error (stream always 0, listener validates).
try_clone aliases the entry with a refcount (node cannot dup;
closing the original leaves the clone writable). from_raw_fd:
negative fd 2, otherwise a handle with no real socket (I/O
fails, close 0 — interp would use the real fd; host divergence,
never faked). send_file validates in interp order (null
out_sent 1, sent zeroed, next = offset) then returns 2: the
wasm host has no fs file handle surface.
`examples/std_net_tcp_opts.sa` 75 checks, both ok.

## 9d udp + sockopt + raw_socket — remote `7ca14174`, DM 60458

bind/connect/connect_addr/send/send_to/send_to_addr/recv/peek/
recv_from/peek_from, three vectored forms (send_to one datagram
per iov, recv_from one recvfrom per iov, per interp),
local/peer addr, opts (timeout/broadcast/ttl/buffers/multicast
loop/ttl/hops/only_v6 stored), join/leave multicast always 0
per interp, multicast_if_v4 packed 4 bytes / if_v6 U32,
set_nonblocking, take_error, try_clone, from_raw_fd, recv_msg
(peek full length, trunc flag 8, cap 0 peeks only, dest =
getsockname, ifindex/timestamp 0), recv_multi (interp
validation order, wait first then drain queue), socket
setsockopt/getsockopt/int byte passthrough store, raw_socket
validates in interp order then loud permission status 4 (node
cannot create raw sockets; no fake handle).
`examples/std_net_udp.sa` 60 checks, both ok. Sandbox IP udp
send is EPERM, so send_to asserts 0-or-6; recv success paths
are covered through unix datagram handles in 9e.

## 9e unix stream+datagram — remote `0483c198`, DM 60567

Stream listen/connect/accept(_addr)/pair (abstract names work
natively in node; pair emulated via abstract listen+connect),
addr_from_abstract_name/pathname (kind 2/1/0 per interp),
listen_addr/connect_addr, listener/stream local/peer addr,
try_clone/from_raw_fd, passcred/mark stored, peer_cred (own
pid/uid/gid per interp). Datagram unbound/bind/bind_addr/pair/
connect/connect_addr/try_clone/from_raw_fd/local/peer addr/
passcred/mark/shutdown/send_to/send_to_addr/recv_from/
peek_from/peer_cred: node has no unix dgram and no FFI, so a
python3 helper subprocess inside the worker owns those sockets
(JSON lines, base64 paths/payloads, abstract byte-exact;
python3 missing fails loud EIO). Udp-family functions on unix
datagram handles route to the helper (shared interp table):
send/recv/recv_msg/recv_multi/poll_wait included.
`examples/std_net_unix.sa` 71 checks, both ok.

## Verification

- Census rerun after 9e: **1927/1942 pass**, build_fail 8,
  oracle_fail 4, mismatch 3, host_missing 0, wasm_trap 0 —
  identical non-pass set to units 6–8, no regression.
- test_wasm 29/29 (std-net import/determinism checks added in
  9a). Examples std_net_misc/tcp/tcp_opts/udp/unix all ok on
  wasm and interp.
- dune build -j2 rc=0 through 9d; at 9e the local dune was no
  longer on PATH (environment change), so 9e verified with the
  prebuilt main.exe/test_wasm.exe — host JS changes do not
  depend on dune. Re-run dune build when the toolchain returns.
- Bear branch advanced (fetch saw `510b21c`); not merged this
  unit — merge needs a clean checkout/build cycle and is left
  for Muse direction. test_sci environment failures (quic/tls
  missing libngtcp2.so.9) remain non-wasm.

## Still loud / divergent

http2/3 and netx still throw loud. raw_socket returns
permission status 4 after interp-order validation.
from_raw_fd handles have no real socket (I/O fails, close 0).
send_file returns 2 (no fs file handle surface). Blocking
accept/read/recv cap at BLOCK_CAP_MS (default 120s) where
interp blocks forever; poll_wait count 0 with negative timeout
is capped the same way. IP udp loopback success unasserted in
this sandbox (EPERM); unix datagram covers the recv paths.
