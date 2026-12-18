# RESULT ruili-c allocation registry cut 1 (2026-12-18)

Registry core + alloc/@const registration + read-funnel
zero-fill staging, per the evaluation cut 1 in
RESULT-ruili-c-alloc-registry-eval-20261218.md.

Baseline: `ruili-c` head
`c30129080defbe3d1664de61bc5e36ae8d246855` (pushed,
suite 679 passed; 0 failed), local `~/workspace/ocaml-sci`,
OCaml 5.3.0/dune 3.25.0, no 25027, SAB / repo AGENTS.md /
emit_asm / interpreter untouched. Not pushed; main session
pushes.

## Implementation

- Exact-base open-addressing hash registry in the generated
  C prelude (`sa_reg_tab`, ptr -> size, tombstone removal,
  grow at load 1/2; old tables leaked, grows logarithmic).
  Symbols registered in the emitted-symbol collision check.
- `alloc` codegen now calls `sa_reg_alloc` (calloc +
  register, size evaluated once); proven release-free sites
  call `sa_reg_free` (unregister + free). `stack_alloc`
  not registered (evaluation option).
- `@const` arrays (byte and vtable, size = cbytes /
  slots*8) registered lazily on first lookup via
  `sa_reg_init`, defined after the const tables.
- `sa_cx_stage(ptr, len)`: unknown pointer, null,
  len <= 0, or len <= registered size returns ptr
  unchanged (one hash lookup). Overshoot copies the
  registered bytes into a zero-filled ring buffer (4 slots,
  grown by realloc, never freed) and returns it, so the
  funnel reads exactly the interpreter zero-grown bytes.
  Multi-input funnels consume distinct slots; staged
  pointers must not be held across more than 3 nested
  staging calls.
- Staging inserted at read-funnel entries (65 `sa_cx_stage`
  mentions in emit_c.ml): builtin print/sys_write_file/
  sys_read_file, sa_fmt_new, net address parse x4,
  base64url encode/decode, b64dec, hexdec, mfind u8/u32,
  esc_html, ws_frame_parse, url_parse, DER entries x5,
  AES-GCM key/aad/data, RSA verify/sign, bcrypt hash/
  verify pw, unicode_normalize, Ed/ECDSA sign/verify msg
  x4, json_bytes, toml/yaml snapshot, regex rx_input,
  compress encode/decode, cookie ck_bytes, string st_in,
  env env_in, fs_path, proc_str, crypto_rest hash, hmac
  entry/hex, pbkdf2, hkdf, timing_equal, pem_decode.
  Slice-returning funnels (st_in/env_in/ck_bytes) point
  into the ring; simultaneous slices are bounded by the
  4 slots in practice.

## Probe and readings

New `core_alloc_registry`, 13 checks, expectations first
verified against the interpreter (`main.exe run` ok):
sha256 @const "abc" len 1048576 digest over abc+zeros
(bytes pinned), sha256 alloc-8 len 100, esc_html alloc-8
len 100 writes 100 zero-padded, toml_parse overshoot
handle 0, alloc/release/realloc sha256 overshoot.

- Manual fail-before: interpreter ok, build-c segfault
  exit 139.
- Fail-before suite: 677 passed; 3 failed; 0 skipped
  (new probe code=139, tls mtls flaky, core_http_client_ws
  code=1 flaky).
- Pass-after suite: 680 passed; 0 failed; 0 skipped
  (one interrupted run near the end discarded, rerun
  complete). No new failing names.
- Manual pass-after: probe build-c
  `-std=c99 -pedantic-errors -Wall -Wextra` ok (only the
  scratch probe's unused chkge warning; suite probe has
  none), ASan/UBSan ok (detect_leaks=0).
- Multi-input manual: hmac key len 100000 + msg len
  200000 both overshoot, interpreter and C both ok,
  first digest byte matches Python hmac over zero-padded
  inputs (ring slots distinct).
- Interior-pointer manual: alloc 64, ptr_add 8, sha256
  len 1048576: interpreter ok, C ASan heap-buffer-overflow
  READ - exact-base miss falls back as registered.
- Tiny no-alloc/no-core program: registry prelude always
  emitted (~4.8 KB C), pedantic clean, exit 0.

First pass-after suite run exposed the release_free
--wrap probes counting calloc/free: the registry table
calloc (+1 live, never freed) broke live= counts in 11
cases (669 passed; 11 failed, all release_*). Fixed by
allocating the table with malloc+memset and leaking old
tables on grow, keeping alloc/free accounting exact.

## Residuals

- Interior pointers (base+off) and unknown pointers
  (host/libc/helper buffers) fall back to raw reads:
  sub-cap overshoot there still over-reads (measured
  above). Interval lookup is the next complexity step.
- Write/recv/out funnels unchanged (cut 2 sentinel);
  helper-buffer registration unchanged (cut 3);
  instruction-level load/store/memcpy unchanged (cut 4,
  separate ruling).
- Ring staging: >4 simultaneously live staged slices, or
  a staged pointer held across >3 nested staging calls,
  can be overwritten. Slice funnels are the exposed
  shape; no suite/example case hits it.
- Registry prelude emitted unconditionally; dead code in
  programs with no alloc/core/builtin-data externs.
- SA_MAX_BLOCK_BYTES override, narrow-declaration
  truncation, partial override, abort-vs-sentinel, repo
  AGENTS.md deferred, emit_asm divergences, json
  empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
