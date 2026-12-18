# RESULT ruili-c recv-shaped cap over-write repair (2026-12-18)

Next cut registered in RESULT-ruili-c-funnel-overread-20261218.md:
recv-shaped caps (stream_read/peek, io_read/read_exact,
pty_read, epoll_wait max) stayed chunk-capped; a huge cap
over a small buffer could still over-write if that much
data arrived.

Baseline: `ruili-c` head
`cbe76d07568c0f8c776ef21068dd057a91b28315` (generated-C
surface fixes, suite 677 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no 25027,
SAB / repo AGENTS.md / emit_asm / interpreter untouched.

Commits:
- checkpoint `bd5ba40` (1 probe into test_sci, +277 lines)
- implementation `4a7964a` (lib/emit_c.ml +19/-13)
- this RESULT (new head)

## Audit

Interpreter recv arms stage through `Bytes.create cap`
(fs_read_into and the peek/recv_from/recv_msg shapes) or
`Buffer.create len` (io_read_exact): a 2^40 cap fails the
allocation before any byte moves, caught as sentinel 6
(plain forms -6), and the datagram/stream bytes stay
queued. Generated C read/recv'd directly into the user
buffer chunk-capped at 1 GiB, so a huge cap returned ok
consuming the data, and with enough data arriving would
over-write a small buffer up to the chunk. Every arm
below was measured against the interpreter (`main.exe
run`, 2^40 cap) before encoding its sentinel.

Exceptions measured legit, unchanged: pty_read (interpreter
caps staging at min cap 65536, C identical), epoll_wait
max (writes only ready entries, both sides), sse_read
(copies min cap avail, write_bytes bounds-checked),
io_read_line maxb (grows by actual input). Their sub-cap
small-buffer shape is the registered allocation-registry
class, unchanged.

io_read/io_read_exact huge cap: interpreter dies with
uncaught Out_of_memory (exit 2, measured); C now returns
sentinel 6, registered divergence on the safe side (same
shape as json empty-key / global null crash alignment).
io arms are manual-only probes: suite stdin has no EOF,
so the fail-before C read would block the suite.

Fix shape unchanged: cap at `SA_CX_DATA_MAX` = 1073741824
in the shared entry funnels, sentinel 6 / plain -6,
before any byte is consumed (recv_msg after its peek,
mirroring the interpreter allocation order).

## Fix

- `sa_cx_fs_read_into` funnel: cap > bound returns -1,
  mapped 6 by every caller (fs file_read/std_read/
  std_file_read/read_at, tcp stream_read both
  generations, std udp_recv, proc pipe read, vectored
  read segments already capped).
- `sa_cx_fs_read_exact_fd` and the read_exact_at inline
  copy: len > bound returns 6 before malloc.
- `sa_cx_io_read` (out cleared) / `sa_cx_io_read_exact`:
  cap/len > bound returns 6.
- `sa_cx_net_stream_peek`: cap > bound 6 / plain -6.
- `sa_cx_net_udp_recv` / `sa_cx_net_udp_recv_from`
  (peek forms share): cap > bound 6 / plain -6; std
  cap <= 0 datagram-keeping shape unchanged.
- `sa_cx_net_udp_recv_msg`: cap > bound 6 after the
  truncation peek, datagram unconsumed.
- `sa_cx_net_udp_recv_multi`: slot > bound 6 after the
  handle check (interpreter Bytes.create slot order).
- `sa_cx_net_unix_datagram_recv_from` (peek shares):
  cap > bound 6.

## Probes and readings

One case, expectations verified against the interpreter
before encoding: `core_recv_huge_cap` 37 checks (fs
file_read/std_read/std_file_read/read_at/read_exact/
read_exact_at on /dev/null, unix-pair stream peek/plain
peek/read, udp peek/recv_from/recv_msg/plain recv/recv,
unix datagram peek_from/recv_from, each consuming arm
fed a fresh ping first so fail-before cannot block, legit
64-byte reads echo 4 after).

- Manual fail-before: probe err exit 1; io_read C exit 0
  and io_read_exact exit 6-on-EOF vs interpreter fatal
  Out_of_memory exit 2. First suite attempt with io arms
  in-probe hung on suite stdin (no EOF), timed out at
  540s with the probe as the next case; io arms moved to
  manual-only, registered in the probe comment.
- Fail-before full suite: **676 passed; 2 failed;
  0 skipped** (new probe code=1 + `tls server asm 1302
  mtls openssl` pre-existing flaky).
- Pass-after full suite: **678 passed; 0 failed;
  0 skipped**, no new failing names (677 baseline + 1
  probe).
- Manual pass-after: probe build-c `-std=c99
  -pedantic-errors -Wall -Wextra` zero warnings, ok;
  io_read/io_read_exact exit 6 (only unused-const warnings
  in scratch programs); ASan/UBSan probe clean
  (detect_leaks=0).

## Residuals

- Sub-cap oversized caps (small buffer, cap under 1 GiB)
  still over-write in C if that much data arrives,
  including pty_read 64 KiB chunk, epoll_wait ready
  entries, sse_read avail; closing that needs an
  allocation registry in generated C; registered, scope
  for muse (unchanged).
- io_read/read_exact huge cap sentinel 6 vs interpreter
  fatal Out_of_memory exit 2; registered divergence.
- Narrow-declaration truncation, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred, emit_asm
  divergences, json empty-key crash alignment: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
