# RESULT inventory84 — interp accept mirror (2026-12-20)

Segment: muse relay 73199 census order continued:
rmdir (inventory80), socket (inventory81), link
(inventory82) and select (inventory83) done, then
accept; setsid next, libm deferred. This segment
implements accept only. accept4 verified armless in
lib/interp.ml (no dispatch arm) and registered only,
not implemented -- a different name, not expanded;
libm untouched.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory84`,
  branch `ruili-c-inventory84`, baseline inventory83
  head `d56935ccd19ea1f2fbf11c0a142ab3c67639e6f2`
  (select implemented, suite 1026/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-83; the dispatcher pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: accept

- `lib/interp.ml` +163: accept arm after select. The
  fd argument truncates to i32 like the C declared-ABI
  cast; one Unix.accept on the raw host fd (the socket
  shape: bare fd, registered in no table, usable by
  read/write/close/dup, leaking it leaks a host fd;
  neither O_NONBLOCK nor FD_CLOEXEC is inherited,
  measured). Semantics measured on the host glibc with
  C probes before implementing (errno preset 42
  throughout): success returns the new fd, errno
  untouched; failure is -1 with the modelled errno
  from the syscall -- EBADF 9 (negative/unopened,
  checked before the address pointers), ENOTSOCK 88
  for a regular file, EINVAL 22 for an unbound or
  bound-but-not-listening stream socket, EOPNOTSUPP
  95 for a dgram socket, EAGAIN 11 for a nonblocking
  listener with no pending connection (also ahead of
  wild address pointers). The peer address is written
  as raw sockaddr bytes the SA program reads with byte
  loads: unix family u16 LE 1 plus the pathname bytes
  with no NUL (an unbound client yields just the
  family, addrlen 2, guard byte past it untouched; a
  bound client 2+strlen), inet 16 bytes (family 2,
  port big-endian, address, zero tail), inet6 28
  (family 10, port big-endian, zero flowinfo, address,
  scope). At most *addrlen bytes are written (addrlen
  0 writes nothing, 1 writes the family low byte) and
  *addrlen is then set to the actual length even when
  truncated. A NULL addr ignores addrlen entirely (a
  wild addrlen included, measured) and leaves it
  untouched. A non-NULL addr with a NULL addrlen fails
  -1/EFAULT 14, and a negative addrlen (the i32 view,
  2^31 included) -1/EINVAL 22 with buffer and addrlen
  untouched; both dequeue and discard the pending
  connection (measured: a following nonblocking accept
  is EAGAIN), mirrored here by closing the accepted fd.
- `lib/emit_c.ml` +12/-1: preamble self-declaration
  `extern int accept(int, struct sockaddr *,
  unsigned int *);` with a guarded <sys/socket.h>
  include when accept is declared (!WIN32 guard;
  windows has no accept declaration in the preamble
  guard, registered). Without it the C end was an
  implicit declaration whenever no sa_net_* name pulled
  in a helper chunk's <sys/socket.h> (measured on a
  minimal accept-only probe under
  -Werror=implicit-function-declaration); the net
  chunk's identical prototype beside the header's
  restrict form is the precedent for compatibility.
- `test/test_sci.ml` +306: one dual-end pin (emit_c +
  interp, same line) plus one loud check. bind/listen/
  connect are still armless names, so the listening
  socket is set up through the core unix listener: a
  raw socket() fd is closed and the core listen that
  follows reuses its number (lowest-free allocation
  both ends), which is then the accept fd; clients
  connect through the core unix connect. The pin
  covers EBADF (negative/unopened), ENOTSOCK,
  EINVAL (unbound unix/inet stream), EOPNOTSUPP
  (dgram), full addr buffer (family 1,0, addrlen 2,
  guard untouched, read/write on the accepted fd
  live), NULL addr (addrlen untouched), addrlen 0/1
  truncation shapes, NULL addrlen EFAULT, addrlen -1
  EINVAL untouched, fd i32 truncation (fd + 2^32
  accepts), and EBADF after closing the listener.
  The socket file is removed by the pin itself.

## Registered divergences

Not dual-pinned, not claimed consistent: wild
addr/addrlen pointers raise Runtime_error before
accepting where glibc returns -1/EFAULT and dequeues
the connection (pinned loud), the select loud shape,
so the connection stays queued here. The NULL-addrlen
and negative-addrlen dequeue-and-discard is
implemented and C-probe measured but not observable
in the pin without a nonblocking listener; EAGAIN on
a nonblocking empty listener, bound-client pathname
and inet/inet6 sockaddr writeback are likewise
C-probe measured and implemented but not dual-pinned
(no bind/listen/connect arms to set them up). The
inet6 scope is written from the modelled address (0
for a loopback peer; a link-local scope is not
recovered). An addr buffer shorter than the write
grows zero-filled (slack model) where C writes
adjacent memory. Windows has no accept declaration in
the preamble guard. accept4 and setsid remain
unimplemented names.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'accept'`; generated C rc0 with the pin's expected
  line (the listener-fd reuse trick measured working
  on the C end); a minimal accept-only probe's
  generated C failed
  -Werror=implicit-function-declaration. The
  standalone glibc probe readings are in the
  implementation section above.
- Pass-after: probe both ends rc0, byte-identical
  line; minimal probe compiles under
  -Werror=implicit-function-declaration and runs rc0.
  Full suite first run: **1028 passed; 1 failed;
  0 skipped** (1026 + 3 new pins, `emit_c accept` /
  `interp accept` / `interp accept loud` all ok); the
  unique failure name is `tls server asm 1302 mtls
  openssl`, the known flaky family. Suite and probe
  residue under the worktree cleaned, tree clean at
  closing.

## Commits

- checkpoint `e7f5b26` (interp accept + emit_c decl +
  dual-end pin, unproven at commit time; 3 files,
  +480/-1)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 91
(92 - 1; accept now present, accept4/setsid verified
still armless). Next per muse 73199 census order:
setsid; libm family (22 names) stays deferred.
resweep99 closing and ococ hello still await the
user's own release.
