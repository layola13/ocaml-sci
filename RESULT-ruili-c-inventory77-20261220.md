# RESULT inventory77 — interp close mirror (2026-12-20)

Segment: muse relay 73044 ruling, pricing order
write->close->open->dup. This segment implements
close only (third in the order); open/dup are
registered, not implemented (verified below).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory77`,
  branch `ruili-c-inventory77`, baseline inventory76
  head `9d864fd613b9fccc88abdff3e4db4c1ec777605a`
  (write implemented, suite 1005/0). The close pricing
  section of
  `~/workspace/ocaml-sci-inventory75/RESULT-ruili-c-inventory75-20261220.md`
  is the implementation basis, followed as priced with
  one refinement (sentinel shape, below).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0. Merge into ruili-c
  waits for the resweep99 release, together with
  inventory63-76. Not pushed by this segment; the
  dispatcher pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Held-fd table inventory and invalidation shape

Every interp table holding a host fd number was
inventoried before deciding (state record plus the
global tls tables):

- Sentinel-rewritten (entry kept, fd replaced by -1):
  fs_files (flags/pushback/append state kept),
  net_streams, net_listeners, net_udps, netx_slots,
  http_sreqs, http_sresps, http_sws, term_sessions
  (termios kept), ptys (master), tls_server_sessions
  (global).
- Option/ref cleared: netx_listener, http_servers
  hs_fd, proc_procs pipe ends (pp_in/pp_out/pp_err)
  and pp_pidfd (set -1).
- Entry dropped: http_ws (its send/recv/close
  closures capture the fd, so no sentinel can guard
  them), epolls registrations (the kernel shape),
  proc_pidfds entries naming the fd, ssh_binds.
- Dead/closed flag set (the tables' own shape):
  pg_conns pg_dead, my_conns my_dead (fd also
  sentinel), global tls_conns t_dead, ssh_sessions /
  ssh_server_sessions session closed, ssh_channels
  ch_closed plus its session closed.
- Not scannable, registered: dtls_sessions
  (Dtls.session is abstract in dtls.mli, its d_fd is
  unreachable from interp, so a raw close of a DTLS
  fd leaves the stale hazard); tuis (no fd field,
  drives host stdin/stdout directly, so close(0/1)
  reaches it through the host fds themselves);
  thr/chan/mutex/task tables (no fds); the stdin
  pushback slot (kept deliberately: buffered bytes
  survive close(0), as in glibc's FILE buffer).
  sa_std_fd_close_raw keeps its pre-existing no-scan
  shape (registered, not this segment).

Refinement of the priced shape: pricing said drop
the fs_files/net entries so later stream use is the
loud bad-stream error. The sentinel keeps the entry
instead, which matches glibc's FILE-after-close(fd)
observable exactly: fread/fwrite return 0 with
errno EBADF and the error indicator set, fclose
returns -1/EBADF, ferror/feof/clearerr keep working
on the preserved flags, ungetc pushback is still
consumed first (glibc's buffer). The one divergence
this buys is fileno on an invalidated stream
returning -1 where glibc returns the stale number
(registered, not pinned). fseek/ftell on an
invalidated stream also diverge in errno only
(interp maps the lseek failure to EINVAL / leaves
errno, glibc EBADF; registered, not pinned).

## Implementation: close

- `lib/interp.ml` +219: close arm after write,
  exactly the priced model — i32-truncated host fd,
  one Unix.close, 0 on success with errno untouched,
  -1/modelled errno on failure (EBADF 9 invalid and
  double close). Closing 0/1/2 is honoured for real;
  capture callbacks are unaffected (registered
  divergence, probed below). The invalidation scan
  above runs only when the fd was actually released:
  success, or EINTR (Linux releases the fd even when
  close returns EINTR, so scan then return -1/errno
  4, never retry). A failed close changes nothing.
- `lib/emit_c.ml` +8/-4: preamble self-declaration
  `extern int close(int);` when close is declared
  (the read/write shape, !WIN32 guard; windows
  _close registered), comment updated. Without it
  the C end was an implicit declaration (measured);
  with it the probe compiles under
  -Werror=implicit-function-declaration.
- `test/test_sci.ml` +145: dual-end pin (emit_c +
  interp, same line). A tmpfile stream is set
  _IONBF first (so the C stream is unbuffered like
  the interpreter's; without it C fwrite after
  close(fd) would buffer 4 bytes and report success
  where interp reports 0 — a buffering divergence,
  not a close one). The pin covers: raw write 8 via
  fileno, close 0 with errno preset 42 untouched,
  double close -1/EBADF, raw read/write on the
  closed number -1/EBADF, stream invalidation
  (fread 0/EBADF, ferror 1, fwrite 0/EBADF, fclose
  -1/EBADF), number reuse by a fresh tmpfile
  (relational eq fd2=fd, lowest-free allocation both
  ends, no absolute number pinned), write/close on
  the reused number, its fclose again -1/EBADF, and
  invalid / negative / 2^32-truncated-to-invalid
  fds -1/EBADF. Success leaves errno at 42
  throughout.

Closing 0/1/2 is not in the suite pin (the interp
end would close the suite process's own standard
streams); it was probed in isolated subprocesses
both ends instead (sa run vs compiled C, same SA
source per probe):

- close(0), stdin a pipe: identical line both ends
  `r1=1 c0=0 rd=-1 reuse0=1 wf=8 c3=0 fc=-1
  e=42,9,42,9` rc0 — read after close EBADF, tmpfile
  reuses 0, fclose of the invalidated stream -1.
- close(1): identical report line on stderr both
  ends `c1=0 reuse1=1 fw=8 fr=8 c3=0 fc=-1 e=42,9`
  (tmpfile reuses 1, fwrite/fread through the stream
  work on the reused number). Tail divergence as
  registered: a following write(1)/printf is lost
  silently in C (rc0), while the interp capture route
  still "succeeds" at the model level and the CLI's
  stdout callback then fails on the really-closed
  fd 1 (rc1, Bad file descriptor).
- close(2): identical report line on stdout both
  ends `c2=0 reuse2=1 fw=8 fr=8 c3=0 fc=-1 e=42,9`;
  tail write(2) lost silently in C (rc0), interp
  stderr capture callback fails on the closed fd 2
  (rc2).

Registered divergences (not pinned, not claimed
consistent): printf/write(1)/write(2) capture after
close(1)/close(2) (above); fileno on an invalidated
stream -1 vs glibc's stale number; fseek/ftell
errno on an invalidated stream; dtls_sessions not
scannable (abstract session); sa_std_fd_close_raw
no-scan (pre-existing); EINTR surfaces -1/4 after
releasing the fd (glibc same return, restart is
never correct for close); windows has no close
declaration in the preamble guard.

## open/dup: not implemented, verified

No `"open" ->` or `"dup" ->` arm exists in
lib/interp.ml (grep; only the new `"close" ->` arm);
both remain unknown externs in the interpreter and
true libc on the emit_c end, priced in inventory75.
Next in the pricing order is open (flag mapping;
its pins can now clean up with close), then dup;
libm after the fd family.

## Verification

- Fail-before: probe interpreter rc1
  `unknown extern 'close'`; generated C failed
  -Werror=implicit-function-declaration (implicit
  close), and without -Werror ran rc0 with the pin's
  expected line (so the expected line, including
  reuse=1 and fclose -1/EBADF, is glibc-measured,
  not modelled).
- Pass-after: probe both ends rc0, identical line
  `tfn=0 fdp=1 wf=8 c1=0 c2=-1 rd=-1 wr=-1 fr=0
  fe=1 fw=0 fc=-1 reuse=1 wf2=8 c3=0 fc2=-1 bad=-1
  neg=-1 wrap=-1 e=42,42,9,9,9,9,9,9,42,42,9,9,9,9`;
  C probe now compiles under
  -Werror=implicit-function-declaration. The 0/1/2
  subprocess probes above.
- Full suite, first run: **1007 passed; 0 failed;
  0 skipped** (1005 + 2 new pins, `emit_c close` /
  `interp close` both ok). No flaky failure this
  segment, no rerun needed.

## Commits

- checkpoint `51c024b1b366cc411c6f680d20226b8b7e0f4d5a`
  (interp close + invalidation scan + emit_c decl +
  dual-end pin, committed before the long suite run,
  unproven at commit time)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 98
(99 - 1; recounted by dispatch-arm extraction:
libc 172, missing 98, open/dup still missing).
Next by the pricing order is open, then dup; libm
after the fd family. resweep99 closing and ococ
hello still await the user's own release.
