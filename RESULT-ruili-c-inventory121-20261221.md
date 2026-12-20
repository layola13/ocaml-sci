# RESULT inventory121 — interp getsockname mirror (2026-12-21)

Segment: muse relay 74375 order, rank 14 (ococ call
frequency 26, after bind). One name only: getsockname.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory121`,
  branch `ruili-c-inventory121`, baseline inventory120
  head `49e0208358b5becdf277d96481d6133cae1c2cd8`
  (bind implemented, suite 1107/0, pushed/read back).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-120;
  the main session pushes the isolation branch and
  reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`.tmp121/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probes, errno preset 42, -fno-builtin,
plus an OCaml-side probe:

- Success returns 0, errno untouched. At most
  *addrlen sockaddr bytes are written and *addrlen is
  then set to the actual length even when truncated
  (cap 0 writes nothing, cap 1 the family low byte;
  bytes past the write are untouched). A length of
  100000 is accepted as-is.
- The fd is validated before the pointers or the
  length: bad/negative fd -1/EBADF (9), regular file
  -1/ENOTSOCK (88), even with NULL pointers or a
  negative length, *addrlen untouched.
- A NULL addrlen pointer then fails -1/EFAULT (14).
  A length with the i32 sign bit set (negative, 2^31)
  fails -1/EINVAL (22) with buffer and length
  untouched, ahead of a wild or NULL address.
- A NULL address with cap 0 succeeds (0, errno
  untouched) and still sets *addrlen to the actual
  length; with cap > 0 it fails -1/EFAULT (14) and
  *addrlen is still set to the actual length. A wild
  address is likewise -1/EFAULT with the length set;
  a wild addrlen pointer is -1/EFAULT.
- Address shapes: unbound unix is just the family,
  addrlen 2 (socketpair likewise); an abstract or
  autobind name is the family plus the raw name bytes
  including the leading NUL; a pathname adds a
  trailing NUL (addrlen 3+strlen, unlike accept's
  peer form); inet is 16 bytes (family 2, port
  big-endian, address, zero tail; unbound is
  0.0.0.0 port 0), inet6 28 (family 10, port
  big-endian, zero flowinfo, address, scope;
  unbound is :: port 0). A connected inet socket
  reports its local address.
- OCaml side: `Unix.getsockname` returns ADDR_UNIX
  "" unbound, the exact leading-NUL string for
  abstract/autobind names, the pathname without a
  trailing NUL, and ADDR_INET for inet/inet6
  (unbound 0.0.0.0/:: port 0); bad fd and regular
  file raise the EBADF/ENOTSOCK errors.

## Implementation

- `lib/interp.ml` +161: getsockname arm after bind.
  fd truncates to i32. One Unix.getsockname first, so
  EBADF/ENOTSOCK precede every pointer and length
  check with the kernel's own errno via
  unix_errno_code. Then NULL addrlen is EFAULT, a
  sign-bit length EINVAL untouched, a NULL address
  sets *addrlen to the actual length and succeeds
  only at cap 0 (EFAULT above), and a wild
  address/addrlen pointer raises Runtime_error after
  the fd check, loud safe side (the accept shape).
  Raw sockaddr bytes are built from the returned
  sockaddr (unix pathname gains its trailing NUL,
  abstract/autobind raw, inet 16 / inet6 28 with
  scope 0, a link-local scope not recovered, the
  accept registered shape), at most cap bytes
  written, *addrlen set to the actual length. A
  buffer shorter than the write grows zero-filled
  (slack model) where C writes adjacent memory. The
  fd is a raw host number (the socket shape),
  registered in no table. Windows has getsockname
  in winsock only, registered.
- `lib/emit_c.ml` +24/-1: preamble self-declaration
  `extern int getsockname(int, struct sockaddr *,
  unsigned int *);` with a guarded <sys/socket.h>
  include (the bind shape), !_WIN32 guard.
- `test/test_sci.ml` +294: dual-end pin. Binds inet
  127.0.0.1 port 0 and reads it back (r=0 e=42,
  len 16, family 2, nonzero port, address, zero
  tail, byte past the write untouched), truncates
  at cap 4 and cap 0 (len still 16), probes NULL
  address at cap 0 (r=0, len 16) and cap 128
  (-1 EFAULT 14, len 16), NULL addrlen (-1 EFAULT),
  negative length (-1 EINVAL 22, length untouched),
  bad fd with NULL pointers (-1 EBADF 9), /dev/null
  (-1 ENOTSOCK 88, length untouched), then a unix
  abstract name read back byte for byte (len 13)
  and an unbound unix socket (len 2); errno preset
  before each call and read back after, all fds
  closed.

## Tests

- Fail-before: minimal getsockname-only probe,
  interpreter rc1 `unknown extern 'getsockname'`,
  generated C had no getsockname declaration and
  failed `-Werror=implicit-function-declaration`.
- Pass-after: same probe both ends rc0, verbatim
  `r=-1 e=9` (C end -O1 and -O2), minimal probe
  compiles under `-Werror=implicit-function-declaration`.
  Pin both ends
  `fails=0 e=42,42,42,42,14,14,22,9,88,42,42`.
  First full run caught the pin's own 170 fill byte
  failing its i8-load checks on both ends alike
  (fails=4, sign extension; the fill is now 85) and
  one `emit_c core_http_client_ws` flaky; checkpoint
  amended and the suite rerun whole.
- Full suite: **1109 passed; 0 failed; 0 skipped**
  (1107 + new pin 2, `emit_c getsockname` /
  `interp getsockname` both ok), no flaky names.
  Suite residue removed, worktree clean.

## Commits and artifacts

- Checkpoint `742538955af135e5484bc4ec45587c4e860b249e`
  (interp getsockname + emit_c getsockname decl +
  dual-end pin, 3 files +478/-1), then this RESULT
  commit.
- Bundle `~/workspace/ocaml-sci-inventory121.bundle`
  updated at closing (prerequisite 30b3d93).
- df available 128,914,432,000 B (20%) at closing
  check.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  54 (55-1). Next in muse 74375 order: listen
  (rank 15, frequency 25).
- resweep99 closing and ococ hello still wait for
  the user's own release.
