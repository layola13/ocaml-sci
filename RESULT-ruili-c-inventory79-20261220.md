# RESULT inventory79 — interp dup mirror (2026-12-20)

Segment: muse relay 73044 ruling, pricing order
write->close->open->dup. This segment implements dup
only, the last fd-family name; the fd family is now
complete (read inventory75, write 76, close 77, open
78, dup 79).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory79`,
  branch `ruili-c-inventory79`, baseline inventory78
  head `350be4e616b1f71f29cc3771b2d8ee08bab6b927`
  (open implemented, suite 1011/0). The dup pricing
  section of
  `~/workspace/ocaml-sci-inventory75/RESULT-ruili-c-inventory75-20261220.md`
  is the implementation basis, followed as priced.
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout
  (status re-read at closing: same single untracked
  RESULT); remote `ruili-c` still f7ae4a0 per the
  dispatch baseline, nothing pushed by this segment.
  Merge into ruili-c waits for the resweep99 release,
  together with inventory63-78; the dispatcher pushes
  the isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: dup

- `lib/interp.ml` +51: dup arm after open, exactly the
  priced model — one Unix.dup on the i32-truncated fd.
  Success returns the lowest free host fd (kernel
  allocation, relational pins only), errno untouched;
  the alias shares the open file description with the
  source, so offset and status flags are the kernel's
  (a write via one alias advances the other's offset,
  pinned; FD_CLOEXEC cleared on the new fd by the
  kernel, not observable without fcntl/exec). Failure
  is -1 with the modelled errno from the syscall via
  unix_errno_code (EBADF 9 on invalid, negative or
  truncated-to-invalid fds; EMFILE/EINTR likewise).
  The alias is a raw fd, not registered in fs_files
  or any other table; leaking it leaks a host fd in
  this process, as in C. No fd table or skeleton added.
- `lib/emit_c.ml` +5/-2: preamble self-declaration
  `extern int dup(int);` when dup is declared (the
  read/write/close/open shape, !WIN32 guard; windows
  _dup registered), comment updated. Without it the
  C end was an implicit declaration (measured); with
  it the probe compiles under
  -Werror=implicit-function-declaration. The fs/thr
  helper chunks' own identical declaration beside it
  is compatible (the readlink shape).
- `test/test_sci.ml` +232: one dual-end pin (emit_c +
  interp, same line). An O_RDWR file fd takes 8 bytes;
  dup returns a distinct alias with errno at the
  preset 42; writing 2 bytes via the alias advances
  the shared offset, so reading the source with no
  rewind is EOF (a copied offset would read the 2
  bytes back — the shared-offset pin). Closing the
  source leaves the alias writable and at EOF;
  double-closing the source is -1/EBADF; a fresh open
  reuses the closed source number (relational eq,
  lowest-free both ends) and reads all 11 bytes.
  Lowest-free for dup itself: with two read fds open,
  closing the lower and dup-ing the upper reuses the
  lower number; closing that alias leaves the upper
  fd readable, double-closing the alias is -1/EBADF.
  Invalid, negative and 2^32-truncated-to-invalid fds
  fail -1/EBADF; a 2^32-plus-alias argument truncates
  to the alias and dups it successfully. Every opened
  or dup-ed fd is closed (final alias double close
  pinned -1/EBADF) and the temp file removed
  (verified absent after both probe runs); errno
  preset 42 is untouched on every success.

## Interaction with close's invalidation scan

Registered and pinned: the inventory77 scan keys on
the number being closed, and dup registers nothing,
so closing a dup alias of a tmpfile stream's fd
leaves the stream untouched (readable after rewind;
the stream holds the source number, the scan saw
only the alias number), while closing the source
number invalidates the stream to the -1 sentinel
(fread 0, ferror set, fclose -1/EBADF, glibc's
FILE-after-close(fd) observable both ends) and the
alias stays valid — writable at the shared offset,
EOF on read. A stream created over the alias itself
(fdopen) would hold the alias number and be scanned
by closing it, the ordinary shape.

Registered divergences (not dual-pinned, not claimed
consistent): dup(1)/dup(2) aliases are raw fds, so
write to the alias goes to the real host stream and
bypasses the stdout/stderr capture callbacks (the
write arm keys capture on the numbers 1 and 2 only)
where the C end writes its real stdout — same
destination, different capture visibility, the
write(1) family; dup(0)'s alias reads the host stdin
raw, bypassing the scanf pushback slot; windows has
no dup declaration in the preamble guard.

## fd family complete

read (75), write (76), close (77), open (78), dup
(79) all have interp arms mirroring true libc on the
emit_c end, each with its preamble self-declaration
and dual-end pin: raw fd = host fd, single syscall
per call, i32-truncated fd argument, modelled errno
on failure (-1 return), success/EOF leave errno,
kernel allocation/aliasing/reuse inherited rather
than simulated, no virtual fd table. The registered
divergences are the capture-model family (write(1/2)
routing, printf/write after close(1), dup(1/2) alias
capture bypass), stdio pushback invisibility to raw
read, close's fileno-on-invalidated-stream -1 vs
glibc's stale number, open's access-mode-3 and
unmapped-flag loud shapes, and the windows
declaration gaps — each in its segment RESULT.

## Verification

- Fail-before: probe interpreter rc1
  `unknown extern 'dup'`; generated C failed
  -Werror=implicit-function-declaration (implicit
  dup), and without -Werror ran rc0 with the pin's
  expected line (so the expected line, including
  rd0=0 shared offset, reuse=1, reuseA=1 and the
  stream-invalidation shapes, is glibc-measured, not
  modelled).
- Pass-after: probe both ends rc0, identical line
  `fdp=1 w=8 alp=1 distinct=1 wal=2 rd0=0 c1=0 wal2=1
  ral=0 c2=-1 reuse=1 n=11 b0=97 b10=75 cf2=0
  reuseA=1 cal2=0 nB=4 bb0=97 cB=0 cal2b=-1 tfn=0
  wtf=4 ctal=0 fr=4 fb0=97 cto=0 fr2=0 fe=1 fc=-1
  wtal=1 rtal=0 ctal2=0 ctal2b=-1 bad=-1 neg=-1
  wrap=-1 alwp=1 distinctw=1 calw=0 cal=0 calb=-1
  rm=0 e=42,42,42,9,42,9,42,9,9,9,9,42,9`; C probe
  now compiles under
  -Werror=implicit-function-declaration; temp file
  absent afterwards both ends.
- Full suite, first run: **1013 passed; 0 failed;
  0 skipped** (1011 + 2 new pins, `emit_c dup` /
  `interp dup` both ok). No flaky failure this
  segment, no rerun needed.

## Commits

- checkpoint `a454096fab311e8d4d4100af18c6eb6142003664`
  (interp dup + emit_c decl + dual-end pin, committed
  before the long suite run, unproven at commit time;
  3 files, +288/-2)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 96
(97 - 1; recounted by dispatch-arm extraction
including or-pattern arms: libc 172, missing 96,
dup now present). The fd family is complete; next
is muse's call between the inventory74 census order
(next remaining name rmdir, rank 5, then socket/link/
select/accept...) and the libm family (22 names,
pure f64 forwards) — suggestion only, not self-taken.
resweep99 closing and ococ hello still await the
user's own release.
