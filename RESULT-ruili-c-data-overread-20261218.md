# RESULT ruili-c data-arm over-read repair (2026-12-18)

Muse relay 62170: data-arm over-read class (registered in
RESULT-ruili-c-proc-overread-20261218.md) to be done.

Baseline: `ruili-c` head
`82b3e35b1cadb273a81bead2b24d7ef74109d6dc` (zig cc eval,
suite 672 passed; 0 failed), local `~/workspace/ocaml-sci`,
OCaml 5.3.0/dune 3.25.0, no 25027, SAB / repo AGENTS.md /
emit_asm / interpreter untouched.

Commits:
- checkpoint `cc9c2dc` (2 probes into test_sci, +116 lines)
- implementation `87115fb` (lib/emit_c.ml +56/-25)
- this RESULT (new head)

## Audit

Interpreter `bytes_of_ptr` bounds-checks ptr+len against
`max_block_bytes` (default 1 GiB): past it, Panic 101
(exit 229), unless the arm has a catch-all returning its
sentinel. Generated C has no bounds table, so a huge
positive length (2^40 probe) on a small buffer over-read
in memcpy/malloc/parser loops. Measured fail-before,
interpreter vs C: sha256 r=1 vs segfault; json/toml/yaml/
regex/string_concat handle 0 vs segfault; fmt_bytes and
compress_encode panic 101 vs segfault; cookie/esc_html
already returned 0 (malloc-failure luck, now explicit);
base64url r=1 vs C 9 (cap check first).

Fix shape: cap data lengths at the interpreter bound
`SA_CX_DATA_MAX` = 1073741824 in the shared entry
funnels, not per arm. Sentinel funnels fail with their
existing bad-input code; panic arms `sa_panic(101)`.

## Fix

- Sentinel: json_bytes (0), toml_parse (0 + err text),
  yaml_parse_common (0 + err text), rx_input (0),
  ck_bytes (0), cr_hash/cr_hmac_entry/cr_hmac_hex/
  cr_pbkdf2 (1), st_in/env_in slice bad flag (each arm's
  existing bad sentinel), base64url encode/decode (1),
  b64dec/hexdec (0), mfind_u8/u32 (not-found sentinel),
  esc_html (0), fs_write_all (failure, callers 6),
  net stream_write/udp_send/udp_send_to (6 / -6),
  sys_write_file (-1), sys_read_file (null).
- Panic 101: sa_fmt_new (fmt_bytes), comp_encode/decode,
  print_bytes/sys_print, toml/yaml snapshot (path arms),
  mp_dup, hs_dup/hc_dup (http body/header inputs;
  interpreter catch shape unverified, safe side).
- Legit data up to 1 GiB unchanged; the cap is the
  interpreter's own bound, so no legit interpreter
  program diverges except SA_MAX_BLOCK_BYTES overrides
  and internally accumulated >1 GiB buffers (http/
  multipart dup, fs_write_all), registered below.

## Probes and readings

Two cases, expectations verified against the interpreter
(`main.exe run` ok) before encoding:
`core_data_huge_len` 11 checks (2^40 on sha256/json/
toml/yaml/cookie/regex/string_concat/esc_html sentinel
arms + legit sha256/json/concat echo),
`core_data_huge_panic` (fmt_bytes 2^40, exit 229).

- Manual fail-before: probe segfault exit 139;
  interpreter ok. Representative arms as audited above.
- Fail-before full suite: **671 passed; 3 failed;
  0 skipped** (two new probes code=139 + pre-existing
  tls mtls flaky).
- Pass-after full suite: **674 passed; 0 failed;
  0 skipped**, no new failing names (672 baseline + 2).
- Manual pass-after: probe and 11 representative arms
  build-c `-std=c99 -pedantic-errors -Wall -Wextra`
  (only unused-const warnings in scratch programs),
  exits match interpreter (ok / 1 / 42-handle-0 / 229);
  ASan/UBSan probe clean (detect_leaks=0).

## Residuals

- Sub-cap oversized lengths (small buffer, len under
  1 GiB) still over-read in C; the interpreter zero-grows
  its block and succeeds. Closing that needs an
  allocation registry in generated C; registered, scope
  for muse.
- Entry funnels not capped this segment: DER/AES/Ed/
  ECDSA/RSA/bcrypt/unicode key/message arms, url/iso/
  net-address parsers, js/task/term payload arms, vectored
  iov entries, recv caps (already chunk-capped at 1 GiB).
  Same shape, next cut if muse rules.
- Internally accumulated >1 GiB buffers now panic/fail
  in mp_dup/hs_dup/hc_dup/fs_write_all where the
  interpreter string model would accept; registered.
- Narrow-declaration truncation, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred, emit_asm
  divergences, json empty-key crash alignment: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
