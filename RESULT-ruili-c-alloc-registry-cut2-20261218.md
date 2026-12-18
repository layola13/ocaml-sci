# RESULT ruili-c allocation registry cut 2 — write/recv/out sentinel (2026-12-18)

Baseline: branch `ruili-c` head
`08015883f48ee26ad5932f15e58c08780ea7c56e` (cut 1, pushed to
`layola13/ocaml-sci` branch `ruili-c` and read back), suite
680 passed; 0 failed. Muse approved all four cuts by relay
62506. This segment is cut 2 of
`RESULT-ruili-c-alloc-registry-eval-20261218.md`: destinations
of write/recv/out funnels sentinel on overshoot, write-from
sources stage. Local only; the main session pushes and reads
back the remote ref. OCaml 5.3.0/dune 3.25.0, no 25027,
TMPDIR under workspace, single test cap 10 minutes.

Commits (local, not pushed by this worker):
- `4ea035b` probe checkpoint (fail-before)
- `4571b49` implementation (lib/emit_c.ml only,
  +85/-19)
- this RESULT commit

## Implementation

One helper in the registry prelude, after `sa_cx_stage`:

```c
static SA_UNUSED int sa_cx_out_ok(const void *p, int64_t need) {
  int64_t avail;
  if (!p || need <= 0) return 1;
  avail = sa_reg_lookup((void *)p);
  return avail < 0 || need <= avail;
}
```

Unknown/interior/stack pointers pass (registered fallback
hole). A registered destination smaller than the cap or the
exact need returns the arm's sentinel before any byte moves.
Writing into a registered `@const` array therefore sentinels
(safe divergence; the interpreter grows its block copy).

### A. Recv/read cap funnels — sentinel when cap > registered size

Muse-approved option (a): sentinel on cap overshoot even if
the actual data would fit. The interpreter zero-grows and
succeeds; registered divergence, safe side. For datagram
arms the datagram stays unconsumed (guard runs before recv;
recv_msg guard runs after its truncation peek, before the
real recv).

- `sa_cx_fs_read_into` cap → -1 (callers map to 6);
  cap<=0 shape unchanged. Covers fs/std/proc/http reads.
- `sa_cx_fs_read_exact_fd` want → 6, before malloc/read.
- `sa_cx_fs_std_file_read_exact_at` inline copy want → 6.
- `sa_cx_io_read` cap → out_len=0, return 6;
  `sa_cx_io_read_exact` want → 6.
- `sa_cx_net_stream_peek` cap → 6 / plain -6.
- `sa_cx_net_udp_recv`, `sa_cx_net_udp_recv_from`
  cap → 6 / -6; std cap<=0 datagram-keeping shape unchanged.
- `sa_cx_net_udp_recv_msg` cap → 6, datagram unconsumed.
- `sa_cx_net_udp_recv_multi` guards `buf` need `bc`, plus
  `lens`/`addrs` need `mm*8` → 6.
- UDP vectored mode 2 segment recvfrom blen → 6
  (mode 1 segments go through `sa_cx_fs_read_into`).
- `sa_cx_net_unix_datagram_recv_from` cap → 6; null-buf
  scratch shape unchanged (`sa_cx_out_ok(NULL,…)` passes).
- `sa_cx_pty_read` need `min(cap,65536)` → 6.
- `sa_cx_tm_epoll_wait` need `max*16`, also caps
  `max > SA_CX_DATA_MAX/16` → 6. Family codes are 1 (bad
  buf/out/max<=0) and 2 (bad ep); 6 chosen as the generic
  overshoot sentinel, registered for ruling.
- `sa_cx_hc_sse_read` exact `n=min(cap,avail)` known before
  copy; guard need=n → return 1, out=0, offset not advanced.

### B. Explicit-cap / exact-need out funnels

Sentinel when the exact need exceeds the registered size;
cap may exceed the allocation if the actual need fits
(exact-need, not sentinel-on-cap):

- `sa_fmt_into` need `n=min(cap,len)` → 9, out_len still
  set to len first. Covers fmt i64/u64/f64/bool/bytes
  `_into` family.
- `sa_cx_format_out` need `min(cap,len)` → 0 without
  copying (truncated shape; registered divergence).
- `sa_cx_base64url_encode` / `sa_cx_base64url_decode`
  need → 9 with the existing `need > cap` branch.
- `sa_cx_b64dec` / `sa_cx_hexdec` now decode into a temp
  buffer and copy out only if registered out >= decoded
  length, else return 0 (previously wrote as they decoded).
- `sa_cx_esc_html` exact written length m checked before
  the copy → 0.
- `sa_cx_der_write_out` need=len → 9.
- `sa_cx_mp_write_out` need=len → 9.
- `sa_cx_cr_hmac_hex` need 40/64 → 9.
- `sa_cx_cr_pbkdf2` need=out_len → 1.
- `sa_cx_cr_hkdf` need=out_len → 1.
- `sa_cx_cr_random` need=len → 6 (len==0 returns 0 first,
  null out returns 1 first).
- `sa_cx_ui_username` need=len → 1, out_len written first.
- `sa_cx_tui_render_arm` need=rendered length → 9,
  out_len written first.

### C. Write-from source staging (exact alignment)

Source staged with `sa_cx_stage` (zero-fill beyond the
registered size, same as cut 1 read funnels; no sentinel
divergence) at shared write funnels not covered by cut 1:

- `sa_cx_fs_write_all` (covers fs write/write_file/
  append/write_at arms), `sa_cx_io_write`,
  `sa_cx_io_writev_all` (iov array + each segment),
  `sa_cx_io_writev_pairs` (base + pairs array),
  `sa_cx_net_stream_write`, `sa_cx_net_udp_send`,
  `sa_cx_net_udp_send_to_na`,
  `sa_cx_net_unix_datagram_send_common` (also gained the
  missing `len > SA_CX_DATA_MAX` → 6 cap),
  `sa_cx_pty_write`, `sa_cx_fs_std_file_write`,
  `sa_cx_fs_std_file_write_at`, websocket write arms
  `sa_cx_hs_ws_write` / `sa_cx_hc_ws_write` /
  `sa_cx_hc_ws_write_v2` (payload staged before the dup
  copy), `sa_cx_netx_push` (also gained the 1 GiB cap → 1).
- Net/UDP vectored iovs arrays staged (`cnt*16`); segment
  sources already flow through the guarded funnels above.
- Staging ring pointers are never held across nested
  staging calls in these paths; internal unknown buffers
  pass through lookup-miss unchanged.

## Probe and readings

Probe `core_alloc_registry_cut2`, 20 checks, inserted before
`emit_c merge zext diff bits fails loudly`. Arms (sentinel
pins + legit exact-size arms; UDP legit recv runs first so
fail-before cannot block):

1. fs: open `/dev/null` rc0; `sa_fs_file_read` alloc8
   cap64 rc6; cap8 rc0. (3)
2. esc_html: in `ABC` len100, out alloc8 return 0;
   out alloc256 return 100. (2)
3. fmt_i64_into 12345: out alloc1 cap64 rc9, out_len 5;
   out alloc256 rc0. (3)
4. base64url_encode alloc8 len30: out alloc8 cap64 rc9,
   out_len 40; out alloc256 rc0. (3)
5. crypto_random_bytes: out alloc8 len64 rc6;
   out alloc256 len64 rc0. (2)
6. UDP self-send port 49401: bind rc0, connect rc0,
   send ping rc0, recv alloc256 cap64 rc0 out_len 4,
   send ping rc0, recv alloc8 cap64 rc6. (7)

Readings:
- Fail-before full suite: 679 passed; 2 failed — the new
  probe (`err`, exit 1) plus pre-existing flaky
  `tls server asm 1302 mtls openssl`.
- Manual pass-after: generated C builds clean with
  `cc -std=c99 -pedantic-errors -Wall -Wextra -O1 -lm -ldl`,
  prints `ok`, exit 0. ASan/UBSan build
  (`detect_leaks=0`) also `ok`, exit 0.
- Pass-after full suite first run: 680 passed; 1 failed
  (only the tls flaky). Rerun: **681 passed; 0 failed**.
- Interpreter differential: sentinel arms are a registered
  safe-side divergence from interpreter zero-grow success.
  Measured: `main.exe run probe.sa` dies
  `Fatal error: exception Invalid_argument("String.blit /
  Bytes.blit_string")`, exit 2, at the fmt_into tiny-buffer
  arm (removing that arm, the interpreter prints `err`,
  exit 1 — the sentinel checks fail there because it
  grows and succeeds). No clean whole-probe interpreter
  differential is claimed.

## Residuals (registered, not fixed here)

- Fixed-size out slots (digest/signature/key/struct writes,
  4/8-byte out_len/out slots) still unguarded.
- Interior/unknown pointers, stack_alloc unregistered,
  helper-buffer registration (cut 3), instruction-level
  load/store/memcpy (cut 4, separate ruling).
- `@const` destination sentinel divergence; recv
  sentinel-on-cap divergence (datagram retained);
  epoll sentinel code 6 choice; format_out return-0 shape.
- `SA_MAX_BLOCK_BYTES` override divergence, narrow extern
  ABI truncation, partial core override, abort-vs-sentinel,
  repo AGENTS.md C-backend-deferred note, emit_asm
  divergences, json get_* empty-key crash-vs-return-3.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).

Not pushed by this worker; main session pushes
incrementally from `0801588` and reads back the remote ref.
