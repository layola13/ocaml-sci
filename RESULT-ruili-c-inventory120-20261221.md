# RESULT inventory120 — interp bind mirror (2026-12-21)

Segment: muse relay 74375 order, rank 13 (ococ call
frequency 26, after isatty). One name only: bind.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory120`,
  branch `ruili-c-inventory120`, baseline inventory119
  head `e716ac9aa1bc12d8cacb02df595f13116b2049b3`
  (isatty implemented, suite 1105/0, pushed/read back).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-119;
  the main session pushes the isolation branch and
  reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`.tmp120/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probes, errno preset 42, -fno-builtin,
plus OCaml-side probes:

- Success returns 0, errno untouched: unix pathname,
  abstract name, addrlen 2 autobind, all-zero unix
  path (abstract name of zero bytes; a second such
  bind is EADDRINUSE 98), inet/inet6 loopback and
  any port 0, unix dgram.
- The fd is validated before the address: bad or
  negative fd -1/EBADF (9), regular file
  -1/ENOTSOCK (88), even with a NULL address or a
  negative length.
- addrlen negative, below 2, or above 128
  (sockaddr_storage) is -1/EINVAL (22); NULL address
  with a valid length -1/EFAULT (14), wild address
  likewise. inet needs addrlen >= 16, inet6 >= 24,
  shorter EINVAL. A unix pathname given with exact
  length and no NUL binds that path.
- Rebind: unix -1/EADDRINUSE (98), inet -1/EINVAL
  (22); second socket on a bound unix path or inet
  port -1/EADDRINUSE (98); nonlocal inet address
  -1/EADDRNOTAVAIL (99); missing unix parent
  -1/ENOENT (2); family mismatch unix socket/inet
  address -1/EINVAL (22), inet socket/unix address
  -1/EAFNOSUPPORT (97).
- Family 0 binds any:0 only on an inet socket with
  an all-zero address (nonzero bytes 97, unix socket
  EINVAL, inet6 socket 97); unknown family 999 is
  EINVAL on a unix socket, 97 on inet/inet6.
- OCaml side: `Unix.bind` with ADDR_UNIX "" autobinds,
  a leading-NUL string is an exact abstract name
  (second bind EADDRINUSE), but a pathname or
  abstract name of 108+ bytes fails ENAMETOOLONG
  where glibc binds it (measured both ends).

## Implementation

- `lib/interp.ml` +180: bind arm after isatty. fd
  and addrlen truncate to i32. An fstat kind
  pre-check shapes EBADF/ENOTSOCK before the address
  is touched (kernel rechecks in Unix.bind; the
  check/use window class registered elsewhere).
  Length and NULL checks next (EINVAL/EFAULT), a
  wild address raises Runtime_error (the accept
  loud shape). Raw sockaddr bytes parse by family
  (u16 LE): unix pathname to first NUL or length,
  leading NUL abstract of exactly addrlen-2 bytes,
  addrlen 2 autobind, 108+ byte pathname/abstract
  raises Runtime_error (loud safe side, the socket
  shape); inet/inet6 port big-endian, address as
  written, inet6 scope bytes not recovered (the
  accept registered shape); family 0 and unknown
  families shaped by the socket domain read back
  with getsockname. Everything else is one
  Unix.bind on the constructed sockaddr, so rebind,
  in-use, nonlocal, missing-parent and mismatch
  errnos are the kernel's own via unix_errno_code.
  The fd is a raw host number, registered in no
  table (the socket shape). Windows has bind in
  winsock only, registered.
- `lib/emit_c.ml` +21/-1: preamble self-declaration
  `extern int bind(int, const struct sockaddr *,
  unsigned int);` with a guarded <sys/socket.h>
  include (the accept shape), !_WIN32 guard.
- `test/test_sci.ml` +167: dual-end pin. Binds an
  inet stream socket to 127.0.0.1 port 0 (r=0
  e=42), rebinds it (-1 EINVAL 22), probes bad fd
  with NULL address (-1 EBADF 9), /dev/null
  (-1 ENOTSOCK 88), NULL address (-1 EFAULT 14),
  negative and short lengths (-1 EINVAL 22), then
  a unix abstract name (r=0 e=42) and a second
  socket on the same name (-1 EADDRINUSE 98);
  errno preset before each call and read back
  after, all fds closed.

## Tests

- Fail-before: minimal bind-only probe, interpreter
  rc1 `unknown extern 'bind'`, generated C had no
  bind declaration and failed
  `-Werror=implicit-function-declaration`.
- Pass-after: same probe both ends rc0, verbatim
  `r=-1 e=9` (C end -O1 and -O2), minimal probe
  compiles under `-Werror=implicit-function-declaration`.
  Pin both ends `fails=0 e=42,22,9,88,14,22,22,42,98`
  (C end -O1 and -O2 standalone as well). First
  full run caught the pin's own memcpy-to-offset
  form segfaulting the C end (emit_c parses that
  destination as a literal); the pin now stores the
  abstract name bytes directly, checkpoint amended.
- Full suite: **1107 passed; 0 failed; 0 skipped**
  (1105 + new pin 2, `emit_c bind` / `interp bind`
  both ok), no flaky names. An earlier full run was
  interrupted by a runtime restart and rerun whole;
  the interrupted run's partial log showed no bind
  failure. Suite residue removed, worktree clean.

## Commits and artifacts

- Checkpoint `76675c45f0d6b03f8cab8ffcde1b02a70c396fd0`
  (interp bind + emit_c bind decl + dual-end pin,
  3 files +368/-1), then this RESULT commit.
- Bundle `~/workspace/ocaml-sci-inventory120.bundle`
  updated at closing (prerequisite 30b3d93).
- df available 128,980,652,032 B (20%) at closing
  check.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  55 (56-1). Next in muse 74375 order: getsockname
  (rank 14, frequency 26).
- resweep99 closing and ococ hello still wait for
  the user's own release.
