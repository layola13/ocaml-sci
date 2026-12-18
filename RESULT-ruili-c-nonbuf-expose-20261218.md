# RESULT ruili-c non-buffer exposed pointer registration (2026-12-18)

Baseline: `ruili-c` head
`d55fd6d3c274caed183dbde35145b91c19fe1fa7` (pushed to
remote, full suite 707 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, TMPDIR
under workspace, no 25027, no SAB / repo AGENTS.md /
emit_asm / interpreter changes. Residual taken from cut3
and fixed-out-slot RESULTs: non-buffer exposed pointers
(http body / json string / cookie intern data arms).

## Inventory

Audit of every pointer-exposing arm in `lib/emit_c.ml`:
`sa_cx_slotptr` sites and `void *`-returning helpers.
Already registered via `sa_cx_fs_intern` (cut3):
http resp body/slice, header name/val, ws payloads,
unix addr path/abstract, net addr host, fs dir entry
names, fs buffer data, ai text/calls/usage/reasoning.
Buffer data arms registered in cut3. Unregistered
expose sites found and fixed here (10):

- `sa_cx_mp_part_body`: part `body`/`body_len`.
- `sa_cx_rx_group_ptr` / `sa_cx_rx_split_ptr`: lazily
  materialised group/piece copies, semantic length.
- `sa_cx_json_object_key_at`: `jo_keys[idx]`/key lens.
- `sa_cx_json_object_get_string`: child `js`/`js_len`.
- `sa_cx_json_string_ptr`: node `js`/`js_len`.
- `sa_cx_json_stream_slice_ptr`: `slice`/`slice_len`.
- `sa_cx_toml_intern`, `sa_cx_yaml_intern`,
  `sa_cx_ck_intern`: register on create and cache-hit
  paths, mirroring `sa_cx_fs_intern`.

## Implementation

Register-on-expose with semantic length (`sa_reg_add`),
so cut1 staging, cut2 out-guard, cut4a load zero-return
and cut4b store panic all cover these pointers with no
call-site changes. No unregister path: intern tables are
never freed, and multipart/regex/json tables retain bytes
after their free arms mark entries dead (pointer-identity
mirror of the interpreter, same as cut3 retained tables),
so registrations deliberately outlive free arms.
`lib/emit_c.ml` +19/-3.

## Probe and readings

Probe `core_alloc_registry_nonbuf`, 28 checks: json
get_string (len 3), json key_at (len 1), toml
get_string, yaml get_string, cookie value, regex
group_ptr (all len 3), multipart part_body (len 5);
each arm checks return code, exposed length,
`sa_esc_html` need 100 into the exposed pointer → 0,
need = length → length.

- Fail-before full suite: **707 passed; 1 failed** —
  exactly the new probe (`code=134`, heap over-write
  abort), no other failure names, no flaky.
- Manual pass-after: build-c
  `cc -std=c99 -pedantic-errors -Wall -Wextra -O1 -lm
  -ldl` prints `ok`, exit 0 (one pre-existing
  `-Wmaybe-uninitialized` warning in
  `sa_cx_json_object_get_string`'s `code`, untouched);
  ASan/UBSan (`detect_leaks=0`) `ok`, exit 0.
- Interpreter: `err`, exit 1 — esc_html overshoot
  sentinel is the registered cut2 safe-side divergence
  (interpreter zero-grows and succeeds); no clean
  whole-probe differential claimed.
- Pass-after full suite, two rounds: **707 passed;
  1 failed; 0 skipped** both rounds, sole failure
  `tls server asm 1302 mtls openssl` (pre-existing
  flaky), probe ok; no all-green round obtained, no
  new failure names.

## Residuals (registered, not fixed here)

- Unknown-pointer hole unchanged: past-end arithmetic
  pointers, host/libc/stack_alloc bases fall back bare;
  closing that needs provenance, not intervals.
- stack_alloc registration, slot skip-write divergence,
  slack-store divergence (cut 4b), same-page interior
  scan cost: unchanged.
- Helper-internal allocations never exposed (dup copies,
  writer buffers) stay unregistered by design.
- SA_MAX_BLOCK_BYTES override, narrow-declaration
  truncation, partial override, abort-vs-sentinel, repo
  AGENTS.md C-backend-deferred note, emit_asm
  divergences, json get_* empty-key: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).

Not pushed by this worker; main session pushes
incrementally from `d55fd6d` and reads back the remote ref.
