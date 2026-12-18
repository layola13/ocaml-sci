# RESULT ruili-c uncapped-funnel over-read repair (2026-12-18)

Next cut registered in RESULT-ruili-c-data-overread-20261218.md:
entry funnels not capped by the data-arm segment.

Baseline: `ruili-c` head
`c77769cf5e5b01e156e74dec3afd24d6f7719374` (data-arm
over-read, suite 674 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no 25027,
SAB / repo AGENTS.md / emit_asm / interpreter untouched.

Commits:
- checkpoint `ddb1be6` (2 probes into test_sci, +170 lines)
- implementation `c768657` (lib/emit_c.ml +65/-35)
- this RESULT (new head)

## Audit

Same shape as the data-arm segment: interpreter
`bytes_of_ptr` bounds-checks ptr+len against its 1 GiB
`max_block_bytes`, Panic 101 (exit 229) unless the arm has
a catch-all returning its sentinel; generated C entry
funnels without a cap over-read (or over-write, random/
ws_unmask) on a huge positive length over a small buffer,
or survived only by malloc-failure luck (Ed/ECDSA message
snapshot, js btoa/atob). Every arm below was measured
against the interpreter (`main.exe run`, 2^40 length)
before encoding its sentinel.

Fix shape unchanged: cap data lengths at
`SA_CX_DATA_MAX` = 1073741824 in the shared entry
funnels; sentinel funnels fail with their existing
bad-input code, panic arms `sa_panic(101)`. Count-shaped
entries (vectored iov, chan_select) cap count at
`SA_CX_DATA_MAX / 16` (16-byte entries).

## Fix

- Sentinel 1: DER entries (ecdsa/ed spki, ed seed pkcs8,
  rsa jwk<->spki, x509 spki/subject/subject_cn/public_key,
  x509_validity, ecdsa sig der_to_raw), AES-GCM key/aad/
  data (data cap after the olen/cap check: interpreter
  returns 9 there first, measured), Ed25519 sign/verify
  msg, ECDSA sign/verify msg, RSA pkcs1 verify key/digest/
  sig and sign key/digest, url_parse, ws_unmask, hkdf
  salt/ikm/info, timing_safe_equal (1 even on length
  mismatch, measured), pem_decode pem/label, rsa_oaep
  key/label/ct.
- Sentinel other: net ipv4/ipv6/socket-addr parse 0,
  ws_frame_parse 9, crypto_random_bytes 6, test_debug 0
  (catch-all swallow), writev_pairs base_len/count 6,
  net/udp vectored count and recv segment len 6,
  pty_write len 6 (after the handle check, bad handle
  still 2), writev_all count 2, chan_select count
  1073741824 (timeout code; interpreter zero-grows entry
  blocks and loops on huge count, measured timeout, so
  the C count cap is a registered divergence).
- Panic 101: bcrypt hash/verify pw, unicode_normalize
  text, time_parse_iso text, hash_update data, deno
  btoa/atob, ee_on/ee_emit event, io_write data (before
  the handle check, as the interpreter reads bytes first),
  writev_all per-entry len.
- Already capped, verified untouched: tui write_text/feed
  (1 MiB, return 1), net host via fs_path (1 MiB),
  recv_multi (max_msgs <= 64), fs_write_all / udp
  send_to segment lens (data-arm segment).

## Probes and readings

Two cases, expectations verified against the interpreter
before encoding: `core_data_huge_len2` 18 checks (2^40 on
der/aes-alen/ed/ecdsa/rsa-slen/url/ipv4/ws-frame/
ws-unmask/hkdf/timing/pem/random/test_debug/writev_pairs/
chan_select sentinel arms + legit ipv4/ws_unmask echo),
`core_data_huge_panic2` (bcrypt_hash 2^40, exit 229).

- Manual fail-before: sentinel probe segfault exit 139 in
  suite; panic probe exit 0 (bcrypt read the password
  cyclically, no crash). Representative arms measured
  interpreter-vs-C as audited above.
- Fail-before full suite: **673 passed; 3 failed;
  0 skipped** (two new probes code=139/0 + ssh openssh
  pubkey interop flaky).
- Pass-after full suite: **675 passed; 1 failed;
  0 skipped**, sole failure `tls server asm 1302 mtls
  openssl` pre-existing flaky, no new failing names
  (674 baseline + 2 probes - 1 flaky).
- Manual pass-after: 22 representative arms build-c
  `-std=c99 -pedantic-errors -Wall -Wextra` (only unused-
  const warnings in scratch programs), exits match the
  interpreter (1 / 9 / 0 / 6 / 2 / 229); ASan/UBSan
  ws_unmask/random/writev_pairs/bcrypt clean
  (detect_leaks=0).

## Residuals

- Sub-cap oversized lengths (small buffer, len under
  1 GiB) still over-read in C; closing that needs an
  allocation registry in generated C; registered, scope
  for muse (unchanged from the data-arm segment).
- Count caps (chan_select/writev/vectored) return a bad/
  timeout code where the interpreter zero-grows entry
  blocks and loops; registered divergence, safe side.
- Recv-shaped caps (stream_read/peek, io_read/read_exact,
  pty_read, epoll_wait max) stay chunk-capped at the
  existing 64 KiB-1 GiB reads; a huge cap over a small
  buffer can still over-write if that much data arrives.
  Same class, next cut if muse rules.
- Narrow-declaration truncation, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred, emit_asm
  divergences, json empty-key crash alignment: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
