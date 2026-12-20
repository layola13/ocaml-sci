# RESULT inventory76 — interp write mirror (2026-12-20)

Segment: muse relay 73044 ruling, pricing order
write->close->open->dup. This segment implements
write only (first in the order); close/open/dup are
registered, not implemented (verified below).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory76`,
  branch `ruili-c-inventory76`, baseline inventory75
  head `7b3f375e7bbd47396c53ceba991764244ac9f411`
  (fd family pricing + read, suite 1002/0). The write
  pricing section of
  `~/workspace/ocaml-sci-inventory75/RESULT-ruili-c-inventory75-20261220.md`
  is the implementation basis, followed as priced.
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0. Merge into ruili-c
  waits for the resweep99 release, together with
  inventory63-75. Not pushed by this segment; the
  dispatcher pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: write

- `lib/interp.ml` +114: write arm after read, exactly
  the priced model — i32-truncated host fd, one
  Unix.write (not file_write_all's loop, partial
  writes surface), transfer capped at the source
  block remainder (short write legal, never reads
  past the block), modelled errno on failure,
  success leaves errno, loud Runtime_error for
  null/wild/at-end buf with count>0. fd 1/2 route
  through the stdout/stderr capture callbacks and
  return the capped length, the sa_fd_write
  precedent; other fds are raw.
- Boundary order measured against glibc before
  modelling (small C probe): count=0 on a valid fd
  returns 0 with errno untouched and buf unvalidated
  (NULL included); count=0 on invalid, read-only or
  directory fd is -1/EBADF 9; write to read-only or
  directory fd is -1/EBADF; a huge count (2^64-1) is
  -1/EFAULT 14 on a valid fd (NULL buf included) but
  EBADF still wins on invalid, read-only and
  directory fds — the read order, with directory
  giving EBADF here rather than read's EISDIR.
- One deviation from the read shape, measured:
  OCaml's Unix.write shortcuts a zero length without
  the syscall (invalid fd returns 0), so the
  zero-length probe read used cannot validate the
  fd. count=0 and the huge-count path instead
  validate by fstat plus the /proc/self/fdinfo
  access mode (the fdopen precedent, file_fd_flags):
  access mode 1/2 writable, 0 (read-only/directory)
  and 3 (O_PATH class) EBADF, fstat failure EBADF.
  Where /proc is unavailable the access check is
  unverified (registered, fdopen's fallback).
- `lib/emit_c.ml` +9/-6: preamble self-declaration
  `extern long write(int, const void *, size_t);`
  when write is declared (the read shape, !WIN32
  guard; windows _write registered), comment updated.
  Without it the C end was an implicit declaration
  (measured); with it the probe compiles under
  -Werror=implicit-function-declaration.
- `test/test_sci.ml` +181: dual-end pin (emit_c +
  interp, stdin fixture for the read-only fd) plus an
  interp-only short-write pin. The dual pin covers
  capture routing (write(1) "HELLO" prefix, fd 2^32+1
  truncating to 1 adds "W", write(2) return pinned
  with content invisible both ends), count 0 (buf and
  NULL on fd 1, NULL on invalid fd EBADF), invalid /
  negative / read-only fd EBADF, huge count EFAULT
  on fd 1 with EBADF winning on invalid and read-only
  fds, a tmpfile fd via fileno (write 8, count 0,
  rewind+fread readback), /dev/full -1/ENOSPC 28, and
  errno preset 42 untouched on every success/count-0
  path. The short write (count 10 at block offset 60
  of 64 returns 4, captures "abcd") is interp-only:
  the C end would over-read the allocation (UB), so
  it cannot share the line.

Registered divergences (not pinned, not claimed
consistent): capture routing after dup2/close
redirection of fd 1 (interp still captures, C writes
the redirected target) and closed fd 1 (interp
"succeeds" in capture, C EBADF); SIGPIPE (C default
kills the process on a broken pipe, interp returns
-1/EPIPE 32 and lives, sa_fd_write has it too);
count past the block remainder short-writes vs C
over-read UB; null/wild/at-end buf with count>0 loud
vs glibc EFAULT; EINTR surfaces -1/4 vs possible C
restart; count-0/huge access-mode check unverified
where /proc is unavailable; windows has no write
declaration in the preamble guard.

## close/open/dup: not implemented, verified

No `"close" ->`, `"open" ->` or `"dup" ->` arm exists
in lib/interp.ml (grep, only `"write" ->` at the new
arm); all three remain unknown externs in the
interpreter and true libc on the emit_c end, priced
in inventory75. Next in the pricing order is close
(stale-handle reverse scan decided there), then
open, then dup; libm after the fd family.

## Verification

- Fail-before: probe interpreter rc1
  `unknown extern 'write'`; generated C failed
  -Werror=implicit-function-declaration (implicit
  write), and without -Werror ran rc0 with the pin's
  expected line. Host glibc boundary measurements
  (count 0 / invalid / read-only / directory / huge
  count ordering) taken with a small C probe before
  modelling; the OCaml zero-length Unix.write
  shortcut was measured on the first pass-after run
  (bad0=0, huge-count EBADF order lost) and fixed by
  the fstat+fdinfo validation above.
- Pass-after: probe both ends rc0, identical line
  `HELLOWw1=5 w2=1 w0=0 w0n=0 bad0=-1 bad=-1 neg=-1
  ro=-1 huge=-1 hugebad=-1 hugero=-1 wrap=1 tfn=0
  fdp=1 wf=8 wf0=0 fr=8 c=1 fc=0 wfull=-1 ffc=0
  e=42,42,42,42,9,9,9,9,14,9,9,42,42,42,28`;
  C probe now compiles under
  -Werror=implicit-function-declaration.
- Full suite: first run **1004 passed; 1 failed;
  0 skipped**, the one failure by name
  `emit_c core_http_client_sse` (code=1, HTTP client
  SSE timing surface, no relation to write;
  `emit_c write` / `interp write` /
  `interp write short` all ok). Rerun: **1005 passed;
  0 failed; 0 skipped** (1002 + 3 new pins), so the
  first failure is flaky, judged by name.

## Commits

- checkpoint `2e65ee33682d5bbb38e431c000c7d656bfde2502` (interp write +
  emit_c decl + dual-end pin, committed before the
  long suite run; amended once for the fdinfo
  validation fix, still unproven at commit time)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 99
(100 - 1; recounted by dispatch-arm extraction:
libc 172, missing 99, close/open/dup still missing).
Next by the pricing order is close, then open, dup;
libm after the fd family. resweep99 closing and ococ
hello still await the user's own release.
