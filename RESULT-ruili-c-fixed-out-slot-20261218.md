# RESULT ruili-c fixed-size out slot guard (2026-12-18)

Baseline: branch `ruili-c` head
`b05067bbbe4f17c59aa52a12cf203eb4d5eab6d8` (allocation
registry cut 4c, pushed to `layola13/ocaml-sci` branch
`ruili-c` and read back), suite 705 passed; 0 failed. This
segment closes the cut 2 / cut 4c registered residual:
fixed-size out slots (digest/signature/key/struct writes,
4/8-byte out_len/out slots) were still unguarded — a
registered block smaller than the fixed write over-wrote
past the block. Local only; the main session pushes and
reads back the remote ref. OCaml 5.3.0/dune 3.25.0, no
25027, TMPDIR under workspace, single test cap 10 minutes.

Commits (local, not pushed by this worker):
- `9d97e6d` probe checkpoint (fail-before)
- implementation (lib/emit_c.ml + test emit-text check)
- this RESULT commit

## Implementation

Two shapes, by site class:

### A. Fixed-length out writes — arm sentinel

`sa_cx_out_ok(out, need)` at the entry funnel, returning
the arm's existing error code before any byte moves
(interpreter zero-grows and succeeds; registered safe-side
divergence, same family as cut 2):

- net parse: ipv4 need 4 → 0, ipv6 need 16 → 0,
  sock_v4 need 8 → 0, sock_v6 need 32 → 0 (guard before
  the zeroing memset).
- DER: ecdsa_from_spki need 64 → 1, ed_from_spki need
  32 → 1, ed_seed_pkcs8 need 32 → 1.
- cap-shaped writes gain the registered-size check beside
  the cap check, same code 9: rsa_pkcs1_sign (k),
  bcrypt_hash (60), aes_gcm (olen), pem_decode (dlen),
  rsa_oaep_decrypt (plaintext need), rsa_keygen
  (pub_len_v/priv_len_v).
- ed25519_public_key need 32 → 1, ed25519_sign need 64
  → 1, ecdsa_sign need 64 → 1.
- crypto_rest: hash digest need digest_len (16/20/32/
  48/64 by alg) → 1, hmac need digest_len → 1,
  timing_safe_equal need 4 → 1,
  ecdsa_signature_der_to_raw need 64 → 1.
- copy-out funnels: url_copy_out need len → return 0
  (its failure shape), st_copy_out need to_copy → 9,
  unicode_normalize writes only when the registered
  block holds `needed` (its cap-short shape returns
  needed without writing; same shape here).
- Already guarded before this segment, verified
  untouched: der_write_out / mp_write_out (cut 2) cover
  x509 spki/subject/cn/public_key and
  ecdsa_signature_raw_to_der.

### B. 4/8-byte out/out_len slots — skip-write helper

570 slot-write sites (`*(uint64_t *)out = ...` and kin)
across ~227 entry functions; per-arm sentinel would
change hundreds of return-code surfaces. Instead the
write itself is guarded:

```c
static SA_UNUSED void sa_cx_slot64(void *p, uint64_t v) {
  if (p && sa_cx_out_ok(p, 8)) *(uint64_t *)p = v;
}
```

plus slot32/slot8/slotf64/slotptr. A registered block
smaller than the slot width skips the write (the slot
keeps its prior bytes; alloc blocks are zeroed, so it
reads 0); return codes are unchanged. The interpreter
zero-grows and the write lands — registered safe-side
divergence. Unknown/interior/stack pointers write as
before (registered fallback hole). NULL slots previously
crashed on the bare write; skipping is the safe side.

All 570 sites converted mechanically (567 single-line
forms by script, 8 multi-line forms and 6 yaml
memcpy-shaped slot writes by hand); the only remaining
bare slot writes are inside the five helpers themselves.
Offset slot writes (`lens + count*8` in recv_multi,
already out_ok-guarded for mm*8 in cut 2; `tok + 16`
internal) are unchanged. Reserved-name table gains the
five slot names.

## Probe and readings

Probe `core_alloc_registry_fixed_out`, 20 checks, plus an
emit-text check pinning `sa_cx_slot64` in generated C.
Arms (sentinel/skip pins + legit exact-size arms):

1. sha256 out alloc8 rc1; out alloc64 rc0, first byte
   186. (3)
2. ed25519_sign out alloc8 rc1. (1)
3. ipv4_parse out alloc2 rc0; ipv6_parse out alloc8
   rc0. (2)
4. aes_gcm_encrypt cap64 out alloc8 rc9. (1)
5. bcrypt_hash cap128 out alloc8 rc9. (1)
6. ecdsa_signature_der_to_raw out alloc8 rc1. (1)
7. timing_safe_equal out alloc2 rc1; out alloc8 rc0,
   slot value 1. (3)
8. time_parse_iso slot alloc4 rc0, slot reads 0
   (write skipped); slot alloc8 rc0, value
   1735689600000. (4)
9. fmt_i64_into out_len alloc4 rc0, out_len reads 0;
   out_len alloc8 rc0, value 5. (4)

Expectations verified against the interpreter first with
legit-size blocks (ok, exit 0); with the small blocks the
interpreter zero-grows and succeeds, so the probe prints
err, exit 1 there — the sentinel/skip arms are the
registered divergence, no clean whole-probe interpreter
differential is claimed.

Readings:
- Manual fail-before: build-c + ASan heap-buffer-overflow
  WRITE (sha256 into alloc8), abort.
- Fail-before full suite: 705 passed; 1 failed — exactly
  the new probe, no other failure names, no flaky.
- Manual pass-after: build-c
  `cc -std=c99 -pedantic-errors -Wall -Wextra -O1 -lm
  -ldl` clean, prints ok, exit 0. ASan/UBSan
  (detect_leaks=0) also ok, exit 0.
- Pass-after full suite first run: 706 passed; 1 failed
  (only pre-existing flaky `tls server asm 1302 mtls
  openssl`). Rerun: **707 passed; 0 failed; 0 skipped**
  (705 baseline + probe + emit-text check), no new
  failure names.

## Residuals (registered, not fixed here)

- Unknown-pointer hole unchanged: past-end arithmetic
  pointers, host/libc/stack_alloc bases fall back bare;
  closing that needs provenance, not intervals.
- Slot skip-write divergence: return code stays success
  while the slot keeps prior bytes (interpreter
  zero-grow lands the value); per-arm sentinel for the
  570 slot sites not built.
- Non-buffer exposed pointers (http body / json string /
  cookie intern data arms), stack_alloc registration:
  unchanged from cut 3.
- Slack-store divergence (cut 4b), same-page interior
  scan cost: unchanged.
- SA_MAX_BLOCK_BYTES override, narrow-declaration
  truncation, partial override, abort-vs-sentinel, repo
  AGENTS.md C-backend-deferred note, emit_asm
  divergences, json get_* empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).

Not pushed by this worker; main session pushes
incrementally from `b05067b` and reads back the remote
ref.
