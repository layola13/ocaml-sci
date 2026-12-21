# RESULT inventory157 — interp getpeername mirror (2026-12-22)

Segment: muse relay 74375 order, rank 50 (ococ call
frequency 0, after getifaddrs). One name only:
getpeername.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory157`,
  branch `ruili-c-inventory157`, baseline inventory156
  head `54379aea4865c766ac129242981c38837bd5bbd2`
  (getifaddrs implemented, suite 1201/0, pushed/read
  back).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-156;
  the main session pushes the isolation branch and
  reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`tmp157/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probes, errno preset 42, -fno-builtin,
plus an OCaml-side probe; the getsockname
(inventory121) shape with the peer address:

- Success returns 0, errno untouched. At most
  *addrlen sockaddr bytes are written and *addrlen is
  then set to the actual length even when truncated
  (cap 0 writes nothing, cap 1 the family low byte;
  bytes past the write are untouched). A length of
  100000 is accepted as-is. The connected inet client
  reads its peer as 127.0.0.1 with the bound port,
  len 16; the accepted side reads the client's
  ephemeral port; a connected udp socket succeeds.
- The fd and its connection state are validated
  before the pointers or the length: bad/negative/
  closed fd -1/EBADF (9), regular file -1/ENOTSOCK
  (88), and an unconnected or listening socket
  (inet, unix or udp) -1/ENOTCONN (107), even with
  NULL pointers or a negative length, *addrlen
  untouched.
- A NULL addrlen pointer then fails -1/EFAULT (14).
  A length with the i32 sign bit set (negative, 2^31)
  fails -1/EINVAL (22) with buffer and length
  untouched, ahead of a NULL address.
- A NULL address with cap 0 succeeds (0, errno
  untouched) and still sets *addrlen to the actual
  length; with cap > 0 it fails -1/EFAULT (14) and
  *addrlen is still set to the actual length.
- Address shapes: a socketpair or unnamed unix peer
  is just the family, addrlen 2; an abstract name is
  the family plus the raw name bytes including the
  leading NUL; a pathname adds a trailing NUL
  (addrlen 3+strlen, the getsockname shape); inet is
  16 bytes (family 2, port big-endian, address, zero
  tail), inet6 28 (family 10, port big-endian, zero
  flowinfo, address, scope).
- OCaml side: `Unix.getpeername` raises the ENOTCONN
  error unconnected and returns ADDR_UNIX "" for a
  socketpair peer.

## Implementation

- `lib/interp.ml` +166: getpeername arm after
  getifaddrs, the getsockname shape. fd truncates to
  i32. One Unix.getpeername first, so EBADF/ENOTSOCK/
  ENOTCONN precede every pointer and length check
  with the kernel's own errno via unix_errno_code.
  Then NULL addrlen is EFAULT, a sign-bit length
  EINVAL untouched, a NULL address sets *addrlen to
  the actual length and succeeds only at cap 0
  (EFAULT above), and a wild address/addrlen pointer
  raises Runtime_error after the fd check, loud safe
  side (the getsockname shape). Raw sockaddr bytes
  are built from the returned sockaddr (unix pathname
  gains its trailing NUL, abstract raw, inet 16 /
  inet6 28 with scope 0, a link-local scope not
  recovered, the accept registered shape), at most
  cap bytes written, *addrlen set to the actual
  length. A buffer shorter than the write grows
  zero-filled (slack model) where C writes adjacent
  memory. The fd is a raw host number (the socket
  shape), registered in no table. Windows has
  getpeername in winsock only, registered.
- `lib/emit_c.ml` +25/-1: outer declaration gate
  gains getpeername; preamble self-declaration
  `extern int getpeername(int, struct sockaddr *,
  unsigned int *);` with a guarded <sys/socket.h>
  include beside getifaddrs (the getsockname shape),
  !_WIN32 guard.
- `test/test_sci.ml` +301: dual-end pin. A socketpair
  peer read back (r=0 e=42, len 2, family 1, byte
  past the write untouched), NULL address at cap 0
  (r=0, len 2) and cap 128 (-1 EFAULT 14, len 2),
  NULL addrlen (-1 EFAULT), negative length (-1
  EINVAL 22, length untouched), an unconnected inet
  socket (-1 ENOTCONN 107, length untouched, and
  again with NULL pointers), a listening socket (-1
  ENOTCONN 107), then a connected inet client whose
  peer is the bound 127.0.0.1 port read back byte for
  byte (len 16, family 2, port, address, zero tail)
  plus a cap-4 truncation (len still 16), bad fd
  with NULL pointers (-1 EBADF 9), /dev/null (-1
  ENOTSOCK 88, length untouched); errno preset before
  each call and read back after, all fds closed.

## Tests

- Fail-before: minimal getpeername-only probe,
  interpreter rc1 `unknown extern 'getpeername'`,
  generated C had no getpeername declaration and
  failed `-Werror=implicit-function-declaration`.
- Pass-after: same probe both ends rc0, verbatim
  `r=-1 e=9` (C end -O1 and -O2), minimal probe
  compiles under `-Werror=implicit-function-declaration`.
  Pin both ends
  `fails=0 e=42,42,14,14,22,107,107,107,42,42,9,88`.
- Full suite: **1202 passed; 1 failed; 0 skipped**
  (1201 + new pin 2, `emit_c getpeername` /
  `interp getpeername` both ok); the one failure
  name is `tls server asm 1302 mtls openssl`, known
  flaky, unrelated to this segment. Suite residue
  removed, worktree clean.

## Commits and artifacts

- Checkpoint `a81176966be63b3217a2cf8cf79dfd224e63a597`
  (unproven label; interp getpeername + emit_c
  getpeername decl + dual-end pin, 3 files +491/-1),
  then this RESULT commit.
- Bundle `~/workspace/ocaml-sci-inventory157.bundle`
  updated at closing by the main session.
- df available 125,817,434,112 B at closing check.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  18 (19-1). Next in muse 74375 order: getppid
  (rank 51, frequency 0).
- resweep99 closing and ococ hello still wait for
  the user's own release.
