# RESULT inventory123 — interp setsockopt mirror (2026-12-21)

Segment: muse relay 74375 order, rank 16 (ococ call
frequency 25, after listen). One name only: setsockopt.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory123`,
  branch `ruili-c-inventory123`, baseline inventory122
  head `e326444ffd1c46bf710dc6f889ea6f3052211cdf`
  (listen implemented, suite 1111/0, pushed/read back).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-122;
  the main session pushes the isolation branch and
  reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`.tmp123/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probe, errno preset 42, -fno-builtin:

- Success returns 0, errno untouched, and the option
  really takes (a following getsockopt reads back the
  set SO_REUSEADDR value; SO_RCVBUF/SO_PRIORITY/
  SO_KEEPALIVE/SO_BROADCAST/TCP_NODELAY/linger/timeval
  shapes likewise set).
- The fd is validated before the optval is touched:
  bad/negative fd -1/EBADF (9), regular file
  -1/ENOTSOCK (88), even with a NULL optval, a
  negative length or an unknown level/opt.
- Order after the fd: unknown level -1/ENOPROTOOPT
  (92) ahead of a NULL optval; unknown SOL_SOCKET opt
  with NULL optval -1/EFAULT (14), with a real optval
  -1/ENOPROTOOPT; read-only SO_ERROR/SO_TYPE/
  SO_ACCEPTCONN -1/ENOPROTOOPT.
- Length: short for an int option (0..3) -1/EINVAL
  (22) ahead of the NULL check, sign-bit length
  (negative, 2^31) -1/EINVAL, extra length past the
  option struct ignored (len 5/8/100/100000 and even
  INT_MAX with a 4-byte value succeed -- the kernel
  reads only the bytes its option needs). NULL optval
  with len 4 -1/EFAULT, wild optval likewise.
- TCP_NODELAY on a unix socket -1/EOPNOTSUPP (95), on
  a datagram -1/ENOPROTOOPT (92); SO_REUSEADDR on
  unix/datagram succeeds.

## Implementation

- `lib/pty_stubs.c` +54: generic stub
  `sa_setsockopt_bytes` / `sa_setsockopt_null`
  (0 on success, -errno on failure, the pty stub
  convention). OCaml's Unix module only has typed
  setsockopt variants for a fixed option set, so the
  generic (level, opt, optval, optlen) form goes
  through the stub and the kernel keeps its own
  validation order and errno. The buffer handed to
  the kernel is zero-filled to max(bytes given,
  min(optlen, 65536)) with the original optlen passed
  through unchanged.
- `lib/interp.ml` +109: external declarations beside
  the pty stubs, setsockopt arm after listen. fd,
  level, opt and len truncate to i32. An fstat kind
  pre-check shapes EBADF/ENOTSOCK ahead of the optval
  (the bind shape; the kernel rechecks in the stub
  call, check/use window registered). A NULL optval
  goes to the kernel as NULL so its
  EFAULT/EINVAL/ENOPROTOOPT order is preserved; a
  non-positive len passes a dummy buffer so the
  kernel order stands; otherwise the first
  min(len, 65536) optval bytes are copied (bytes past
  64KiB are not forwarded, registered -- the kernel
  reads only its option struct, measured). A wild
  optval pointer raises Runtime_error after the fd
  check, loud safe side (the accept shape), a
  past-cap offset Panic 101 in check_bounds; a short
  optval block grows zero-filled (the slack model)
  where C reads adjacent memory. The fd is a raw
  host number (the socket shape), registered in no
  table. Windows has setsockopt in winsock only,
  registered.
- `lib/emit_c.ml` +16/-1: preamble self-declaration
  `extern int setsockopt(int, int, int, const void *,
  unsigned int);`, !_WIN32 guard, setsockopt added
  to the declaration gate list (the net helper
  chunk's <sys/socket.h> prototype beside it is
  compatible, socklen_t is unsigned int).
- `test/test_sci.ml` +150: dual-end pin.
  SO_REUSEADDR set (r=0 e=42), short len 3
  (-1 EINVAL 22), NULL optval (-1 EFAULT 14),
  unknown SOL_SOCKET opt (-1 ENOPROTOOPT 92),
  unknown level with NULL (-1 ENOPROTOOPT 92),
  TCP_NODELAY on inet stream (r=0 e=42), on unix
  (-1 EOPNOTSUPP 95), /dev/null (-1 ENOTSOCK 88),
  bad fd with NULL and negative len (-1 EBADF 9);
  errno preset before each call and read back after,
  all fds closed.

## Tests

- Fail-before: minimal setsockopt-only probe,
  interpreter rc1 `unknown extern 'setsockopt'`,
  generated C had no setsockopt declaration and
  failed `-Werror=implicit-function-declaration`.
- Pass-after: same probe both ends rc0, verbatim
  `r=-1 e=9` (C end -O1 and -O2), minimal probe
  compiles under `-Werror=implicit-function-declaration`.
  Pin both ends `fails=0 e=42,22,14,92,92,42,95,88,9`.
- Full suite: **1113 passed; 0 failed; 0 skipped**
  (1111 + new pin 2, `emit_c setsockopt` /
  `interp setsockopt` both ok), no flaky names.
  Suite residue removed, worktree clean.

## Commits and artifacts

- Checkpoint `2e3833ac9d9c8958011e1b7a88e7fdc73ebabb8a`
  (interp setsockopt + C stub + emit_c setsockopt
  decl + dual-end pin, 4 files +328/-1), then this
  RESULT commit.
- Bundle `~/workspace/ocaml-sci-inventory123.bundle`
  updated at closing (prerequisite 30b3d93).
- df available recorded at closing check in the
  segment report.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  52 (53-1). Next in muse 74375 order: lstat
  (rank 17, frequency 22).
- resweep99 closing and ococ hello still wait for
  the user's own release.
