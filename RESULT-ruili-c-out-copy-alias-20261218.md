# RESULT ruili-c out_copy arm input/destination alias
# audit + alignment (2026-12-18)

Registered residual (out_begin RESULT): broader funnel
alias (out_copy arms whose input aliases the destination)
was not audited; most compute into a temp before copying.
Audit verdict: temp-source and slot-first shapes already
matched the interpreter; three shape classes diverged and
are now aligned by input snapshot on range overlap, the
same rule the base64url arms got last segment.

Baseline: `ruili-c` head
`a3488d0ab369aab2b7089d5acbacdf13e8fdcb73` (resweep11,
pushed, suite 736 passed; 1 failed tls flaky), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no
25027, SAB / repo AGENTS.md / emit_asm / interpreter
untouched (AGENTS.md C-deferred note read; dispatch
governs, as in prior segments). Not pushed; main
session pushes.

Commits: checkpoint `c47126a` (probe) -> implementation
-> this RESULT. Full hashes in the worker report.

## Audit (43 sa_cx_out_copy sites)

Already matched, probe-pinned:

- Temp-source arms (hash/hmac digests, esc_html,
  b64/hex decode, aes_gcm body+tag, bcrypt text,
  unicode result, der sig/spki temps, ed/ecdsa sig,
  pem dec, oaep, keygen spki/pkcs8, tui rendered,
  sse body): input is staged/consumed and the result
  computed into a distinct temp before the single
  out_copy, so in==out and partial overlap are safe.
  sha256 in==out and esc_html in==out (expanding)
  pinned.
- Slot-first arms (aes_gcm, hmac_hex, bcrypt_hash,
  timing_safe_equal, url copy_out len slot, fmt_into,
  der/mp/st write_out): the out_len/out slot store
  before the input read mirrors the interpreter store
  order exactly, so out_len==input corrupts identically
  on both ends. timing out==a, fmt out_len==out,
  hmac_hex out_len==key, aes out_len==key pinned.
- Internal-source direct copies (fmt text, format_out
  text, der e->full, mp part fields, st map/global
  values, ui username): source is an internal buffer;
  the only caller-reachable alias is via a previously
  exposed data pointer, covered by the out_copy
  snapshot below.

Diverged, now aligned:

- Chunk copies re-reading input between chunks:
  pbkdf2 (pw/salt re-read per 32-byte block) and hkdf
  (info re-read per block; salt/ikm are consumed into
  prk before the first copy and were already safe).
  out==pw/salt/info with out_len 64 corrupted block 2.
  The interpreter snapshots all inputs upfront and
  copies the finished string once.
- Url component copies: scheme/host/path sources point
  into the staged input buffer, so a sibling destination
  aliasing the input (scheme_out = url+8 overwriting the
  host source, scheme_len = url+8 zeroing it) corrupted
  a not-yet-copied component. The interpreter extracted
  substrings from its snapshot first.
- Direct-content copies with partial overlap: der
  ed spki/seed copy 32 bytes straight from the staged
  der content; out = der+20 forward-overlaps the source
  in shadow_write's memcpy. The interpreter copies from
  a snapshot substring.

## Alignment

- `sa_cx_out_copy` snapshots an overlapping source
  (stage first, so a slack source merges shadow bytes
  instead of over-reading; malloc failure falls back to
  the bare copy, OOM only). Non-alias calls pay one
  range compare. This covers every direct-content arm,
  including exposed-pointer alias into internal buffers.
- pbkdf2 snapshots pw and salt when either overlaps the
  destination range; hkdf snapshots info likewise
  (snapshot malloc failure returns 1).
- url_parse snapshots the whole input when any of the
  seven destinations (three component outs bounded by
  cap/ulen, three len slots, port slot) overlaps it;
  freed on every exit.
- `sa_cx_overlap`/`sa_cx_alias_snapshot` moved above
  out_copy in the prelude; no new reserved names.

## Probe and readings

`core_out_copy_alias`, 45 checks: pbkdf2 out==pw and
out==salt (rc, block1/block2 bytes), hkdf out==info and
out==salt, url scheme_out=url+8 and scheme_len=url+8
(host/path/len read-back), sha in==out, esc in==out,
timing out==a, fmt out_len==out, hmac_hex out_len==key,
aes out_len==key, der spki out=der+20. Expectations
verified against the interpreter first (ok exit 0);
manual fail-before C err (cnt 35/45 at the 42-check
stage). Fail-before full suite: 737 passed; 1 failed,
exactly the new probe.

Manual pass-after: build-c `cc -std=c99
-pedantic-errors -Wall -Wextra` clean, ok exit 0;
ASan/UBSan (detect_leaks=0) ok. Extra manual shapes
11 checks, both ends ok: pbkdf2 out=pw+4, hkdf
out=info+2, url host_out=url with port_out=url+8,
der out=der+8.

- Pass-after full suite: 737 passed; 1 failed;
  0 skipped, sole `tls server asm 1302 mtls openssl`
  pre-existing flaky, no new failing names (737 baseline
  cases + probe).

## Residuals

- Snapshot malloc failure: out_copy falls back to the
  bare copy; pbkdf2/hkdf/url return 1 (OOM only,
  interpreter would proceed).
- Recv/read cap sentinel-on-cap remains (muse 63269);
  const recv destination priced with that conversion.
- Unknown-pointer hole (provenance), abort-vs-sentinel,
  repo AGENTS.md deferred, emit_asm divergences:
  unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
