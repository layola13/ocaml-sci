# RESULT ruili-c funnel-out shadow alignment (2026-12-18)

Exact-need funnel-out destinations and fixed-size out slots
now shadow-write their overshoot instead of returning the
cut 2 sentinel / skip-write, aligning the interpreter
zero-grow semantics: the in-bounds prefix lands in real
memory, the overshoot in the shadow table, and loads plus
funnel staging reads merge both (shadow segment machinery).
Recv/read cap destinations keep the muse-ruled
sentinel-on-cap (datagram retained) unchanged; that class
is priced below, not converted.

Baseline: `ruili-c` head
`6f18dea0e17046445e05cd313b8452c030f581af` (resweep6,
pushed, suite 723 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no
25027, SAB / repo AGENTS.md / emit_asm / interpreter
untouched. Not pushed; main session pushes.

Commits: checkpoint `83e9812` (probe) -> implementation
`f18a3b3` -> this RESULT. Full hashes in the worker report.

## Pricing (56 sa_cx_out_ok arm sites audited)

- Fixed-size slots (570 call sites): prelude-only.
  `sa_cx_slot64/32/8/f64/ptr` now route through
  `sa_cx_out_copy`; a too-small registered block
  shadow-writes instead of skipping. NULL still skips,
  unknown pointers write bare.
- Exact-need out (41 sites): converted. New prelude
  helpers `sa_cx_out_copy` (single-copy arms),
  `sa_cx_out_zero` (net parse memset), and
  `sa_cx_out_begin`/`sa_cx_out_end` (in-place writers:
  base64url enc/dec, sock parse; begin returns the shadow
  buffer at the block offset with the real prefix copied
  in, end syncs the prefix back, error paths end too so
  partial-write visibility is preserved). Cap checks
  (cap < need -> 9) and NULL codes are unchanged; only
  the registered-too-small sentinel is gone. Arms:
  fmt_into, format_out, net ipv4/ipv6/sock parse x4,
  base64url enc/dec, b64dec, hexdec, esc_html,
  url_copy_out, der_write_out, der ecdsa/ed spki + ed
  seed, rsa_pkcs1_sign, bcrypt_hash, unicode_normalize,
  mp_write_out, aes_gcm enc/dec, ed_public_key, ed_sign,
  ecdsa_sign, cr hash/hmac (temp digest), hmac_hex,
  pbkdf2, hkdf (chunk copies), random_bytes
  (begin/fread/end), timing_safe_equal, pem_decode,
  ecdsa der_to_raw, rsa_oaep decrypt, rsa keygen
  pub/priv, st_copy_out, ui_username, sse_read,
  tui_render.
- Recv/read cap (15 sites): NOT converted. Cut 2
  sentinel-on-cap was muse-approved option (a) (datagram
  retained, not consumed); shadow alignment would consume
  the datagram like the interpreter, reversing that
  ruling, so it needs a new ruling. Priced shape if
  ruled: temp staging of cap bytes (cap up to the 1 GiB
  funnel bound; malloc failure falls back to sentinel),
  recv into temp, `sa_cx_out_copy` of the n read.
  Sites: io_read, io_read_exact, fs_read_into funnel,
  read_exact x2 (already temp-staged; only the final
  copy would change), stream_peek, udp recv/recv_from,
  udp vectored mode2, recv_msg, recv_multi (buf + lens/
  addrs), unix datagram recv_from, pty_read, epoll_wait.

## Probe and readings

`core_alloc_registry_funnel_out`, 17 checks: sha256 into
alloc 8 (rc 0, bytes 0/31 read back), ipv4 parse into
alloc 2 (rc 1, byte 3), time_parse_iso into alloc 4 slot
(i64 read back), fmt_i64_into alloc 4 buf + alloc 4
out_len, esc_html alloc 4 (rc 9, bytes 0/8), aes_gcm
alloc 8 cap 64 (rc 0, out_len slot alloc 4), base64url
alloc 2. Expectations verified against the interpreter
first for sha/ipv4/iso arms (ok); the fmt_into small-
buffer arm crashes the interpreter with uncaught
Invalid_argument (registered since cut 2), C aligned
behavior pinned without claiming a clean differential
there.

- Fail-before full suite: 723 passed; 1 failed, exactly
  the new probe.
- Manual pass-after: build-c `cc -std=c99
  -pedantic-errors -Wall -Wextra` clean, ok exit 0;
  ASan/UBSan (detect_leaks=0) ok exit 0.
- 29 former sentinel/skip expectations flipped in
  cut2/cut3/cut4c/fixed_out/nonbuf/stack probes (esc_html
  overshoot returns m, digest/sig/aes/bcrypt rc 0, slot
  values read back); recv sentinel expectations in cut2
  unchanged.
- Pass-after full suite: 724 passed; 0 failed; 0 skipped,
  no new failing names (723 baseline + funnel_out probe).
  An earlier pass-after run was interrupted by a runtime
  restart after showing exactly the six old-probe FAIL
  names; the completed rerun above is the reading of
  record.

## Residuals

- Recv/read cap sentinel-on-cap remains (muse-ruled);
  conversion priced above, awaiting ruling.
- Unknown pointers still fall back bare (provenance
  hole, unchanged). A funnel write into a @const array
  now writes its in-bounds prefix into the const array
  and the overshoot to shadow, same shape as the
  instruction-level straddle store; the interpreter
  referee forbids const stores on the checked surface.
- `sa_cx_out_begin` nesting on the same block (an arm
  funnel-writing into its own destination) would copy
  the real prefix over un-synced shadow prefix bytes;
  no converted arm nests same-out, registered.
- format_out with NULL out and len <= cap previously
  memcpy-crashed; out_copy no-ops and returns 1
  (safe-side, registered).
- Narrow-declaration truncation, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred, emit_asm
  divergences, json empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
