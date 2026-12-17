# wasm unit 10 — http2/3 + netx (2026-12-17)

Branch `xiaohuoche-wasm`. Muse DM 60590 next unit http2/3, restore
dune first, ack 60594; DM 60613 hurry, ack 60618. Per user order
2026-12-17 19:57 CST each subsection pushed and reported to Muse
separately. Inventory: interp http2 is a real h2c client plus pure
settings/handshake/JSON surface (lib/hpack.ml codec); quic/http3 is
a real protocol machine behind dlopen'd ngtcp2/nghttp3/GnuTLS
(lib/quic_stubs.c), unsupported with -1 constructors when libraries
are missing; netx is a reactor (accept + http/ws/raw classify +
ticket queue).

## 10a dune restore — DM 60617, no code change

Local ocaml/dune had vanished (VM environment change). Reinstalled
apt ocaml 4.14.1-1ubuntu1 + ocaml-dune 3.14.0-1 (user release
2026-12-17 16:57). `dune clean` + `dune build -j 2` rc=0 (40.2s),
test_wasm 29/29 — unit 9 build debt repaid.

## 10b http2 pure surface — remote `d80a0296`, DM 60642

sa_std_http2_supported, status/constants/default-settings/
sensitive-headers JSON (byte-identical strings), nghttp2_version
(-22, out cleared), buffer_data/len/free (family-tagged probe
buffers), get_packed_settings / get_unpacked_settings_json
(settings JSON dialect, append order custom → numeric → maxHeader
→ boolean), perform_server_handshake (preface + SETTINGS frame
validation, outbound SETTINGS+ACK, meta JSON). Validation order
and -22 codes mirror interp arms.
`examples/http2_misc.sa` 52 checks, wasm + interp both ok.
test_wasm 31/31 (http2 import/determinism checks added).

## 10c http2 h2c client — remote `34b17b13`, DM 60655

sa_std_http2_client_request(+with_settings): real h2c over the
worker socket bridge — preface, SETTINGS, HEADERS (HPACK literal),
DATA chunking; response SETTINGS/PING ack, HEADERS+CONTINUATION
(padding/priority/push-promise strip), DATA with WINDOW_UPDATE at
32 KiB, GOAWAY/RST termination. HPACK decoder with Huffman table
mechanically generated from lib/hpack.ml plus dynamic table.
URL/connect failure returns the error-JSON buffer handle as the
i32 result (sci quirk); other failures -22 with out cleared;
settings validated after connect, as interp.
`examples/http2_client.sa` 19 checks against a node:http2 h2c
loopback server, wasm + interp both ok.

## 10d quic/http3 — remote `e09832a9`, DM (heartbeat step failed)

Node has no QUIC stack (node:quic unknown module), so the wasm
host mirrors interp's missing-library path exactly: supported=0,
capabilities JSON names the gap, constructors -1 with out cleared,
handle ops take the stub bad-handle codes (mostly -22;
destroy/close of 0 is 0), constants JSON byte-identical, wrapper
validation (null outs, string bounds, port range) per interp.
`examples/quic_misc.sa` 46 checks, wasm + interp (this machine
lacks libngtcp2.so.9) both ok. Real QUIC needs a host stack node
does not provide; not faked.

## 10e netx reactor — remote `344cab30`, DM 60675

sa_netx_init/listen/recv_ticket/push_outbound/broadcast/
close_slot/shutdown over the worker bridge: accept tickets,
http/ws-upgrade/ws-frame (unmask, 16/64-bit lengths, over-cap
reject)/raw classification, ticket struct layout, capacity-full
close, payload cap 4096. Blocking recv_ticket capped at 120 s
(interp blocks forever).
`examples/netx_server.sa` 24 checks + node client loopback,
wasm + interp both ok.

## Verification

- dune build -j 2 rc=0 each subsection; test_wasm 31/31.
- Census rerun 1927/1942 (build_fail 8, oracle_fail 4,
  mismatch 3, host_missing 0, wasm_trap 0) — same non-pass set
  as units 6–9, no regression.
- bear head `510b21c` still unmerged (fetch execution-risk notice
  in unit 9; not retried this unit).

## Remaining gaps

- Real QUIC/HTTP3 transport (no node stack); surface semantics
  only, as interp without libraries.
- http2 server side beyond perform_server_handshake (interp has
  none either).
- native/va_*/rdtsc/v128/@sys_exit loud errors; heap top does
  not shrink.
