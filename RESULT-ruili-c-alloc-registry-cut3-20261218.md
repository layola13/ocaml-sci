# RESULT ruili-c allocation registry cut 3 — helper-buffer registration (2026-12-18)

Baseline: branch `ruili-c` head
`fb4e1f5e14a860344f498c2e200abe9223ed6cb8` (cut 2, pushed to
`layola13/ocaml-sci` branch `ruili-c` and read back), suite
681 passed; 0 failed. Muse approved all four cuts by relay
62506. This segment is cut 3 of
`RESULT-ruili-c-alloc-registry-eval-20261218.md`: helper
buffers register as their tables are touched. Local only; the
main session pushes and reads back the remote ref. OCaml
5.3.0/dune 3.25.0, no 25027, TMPDIR under workspace, single
test cap 10 minutes.

Commits (local, not pushed by this worker):
- `4d11281` probe checkpoint (fail-before; message says
  12 checks, the probe has 11 — count corrected in the
  implementation commit)
- implementation (lib/emit_c.ml + probe count fix)
- this RESULT commit

## Implementation

Register-on-expose at every buffer table's data arm: the
moment a helper-buffer pointer reaches user code it enters
the registry with its semantic length, so cut 1 staging and
cut 2 sentinel guards cover it exactly like an `alloc`
block. Re-exposing after growth re-registers the new
pointer/size (`sa_reg_add` updates in place).

- `sa_fmt_data` registers (buf, len) — covers fmt/env/io/
  time buffer families sharing the fmt table.
  `sa_fmt_free` unregisters before the real `free`.
- `sa_cx_probe_data` registers (data, len) — covers the
  eight protocol buffer families (quic/dtls/tls/http2/ws/
  ssh). `sa_cx_probe_free` unregisters before `free`.
- `sa_cx_mp_buffer_data`, `sa_cx_rx_buffer_data`,
  `sa_cx_json_buffer_data`, `sa_cx_comp_buffer_data`,
  `sa_cx_st_bbuf_data` register (data, len). Their free
  arms only mark the entry dead and retain the bytes
  (pointer identity survives free, mirroring the
  interpreter intern model), so the registration is
  deliberately kept: the allocation is still live and the
  exposed pointer still readable. Bytes-buffer append
  allocates a fresh block and leaks the old, so a stale
  exposed pointer stays a valid registered allocation;
  clear likewise leaks the old block.
- `sa_cx_fs_intern` registers interned copies (create and
  cache-hit paths) — covers fs read/dir buffer data, which
  returns interned copies. Interns are never freed.
- `sa_cx_st_gv_data_ptr` registers (data, rsv);
  `sa_cx_st_gv_free` unregisters before `free`.

Not registered (registered residuals): interior pointers
into helper buffers, helper-internal allocations never
exposed (dup copies, writer buffers, node strings),
http resp body / json string / cookie intern pointers
exposed by non-buffer arms, fixed-size out slots,
instruction-level load/store/memcpy (cut 4, separate
ruling).

## Probe and readings

Probe `core_alloc_registry_cut3`, 11 checks: fmt buffer
len 3, esc_html need 100 into its data → 0, need 3 → 3;
bytes_buffer append/data esc_html 100 → 0, append again
len 6, esc_html 6 → 6, esc_html 100 → 0; growvec
data_ptr esc_html 8192 → 0 (rsv 4096), esc_html 100 → 100.

- Fail-before full suite: 681 passed; 1 failed (the new
  probe; failing name not captured in tail, probe err by
  construction — helper data was unregistered, oversized
  esc_html wrote through).
- Manual pass-after: generated C builds clean with
  `cc -std=c99 -pedantic-errors -Wall -Wextra -O1 -lm -ldl`,
  prints `ok`, exit 0; ASan/UBSan (`detect_leaks=0`) `ok`,
  exit 0.
- Pass-after full suite first run: 681 passed; 1 failed,
  sole failure `ssh server openssh pubkey interop`
  (pre-existing flaky, seen in funnel segment), probe ok.
  Rerun: **682 passed; 0 failed; 0 skipped**.
- Interpreter differential: sentinel arms are the cut 2
  registered safe-side divergence; interpreter prints
  `err`, exit 1, on the probe (zero-grows and succeeds).
  No clean whole-probe interpreter differential claimed.

## Residuals (registered, not fixed here)

- Interior/unknown pointers, stack_alloc unregistered,
  non-buffer exposed pointers (http body, json string,
  cookie intern), fixed-size out slots, instruction-level
  load/store/memcpy (cut 4, separate ruling).
- Retained-table registrations outlive free arms by
  design (bytes retained); registry entries accumulate
  one per exposed helper buffer.
- `SA_MAX_BLOCK_BYTES` override divergence, narrow extern
  ABI truncation, partial core override, abort-vs-sentinel,
  repo AGENTS.md C-backend-deferred note, emit_asm
  divergences, json get_* empty-key crash-vs-return-3.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).

Not pushed by this worker; main session pushes
incrementally from `fb4e1f5` and reads back the remote ref.
