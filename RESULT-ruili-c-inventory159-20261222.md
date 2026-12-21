# RESULT inventory159 — interp getsockopt mirror (2026-12-22)

Segment: muse relay 74375 order, rank 52 (ococ call
frequency 0, after getppid). One name only: getsockopt.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory159`,
  branch `ruili-c-inventory159`, baseline inventory158
  head `52879887730e80a00794cc0d80719030381d8498`
  (getppid implemented, suite 1205/0, pushed/read back).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-158;
  the main session pushes the isolation branch and
  reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`tmp159/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).
- The first worker on this segment was stopped by an
  execution-risk check at worktree creation (worktree
  created at the baseline, no code changes); the main
  session re-dispatched under the user's 2026-12-20
  standing instruction (no authorization prompts
  unless necessary, decide itself) plus the muse
  74375 order, and this run continued from the
  existing worktree.

## Semantics measured first (host glibc 2.39)

Independent C probe, errno preset 42, -fno-builtin:

- Success returns 0, errno untouched, writes
  min(cap, actual) option bytes and sets *optlen to
  the byte count written: SO_TYPE 1, SO_ERROR 0,
  SO_RCVBUF 131072, SO_ACCEPTCONN 0, each *optlen 4;
  cap 2 of SO_TYPE writes 2 bytes (guard bytes
  untouched) and leaves *optlen 2, cap 0 writes
  nothing, cap 100 leaves *optlen 4. A set
  SO_REUSEADDR reads back set; SO_LINGER is 8 bytes,
  SO_RCVTIMEO a 16-byte timeval.
- The fd is validated before anything else: bad/
  negative fd -1/EBADF (9), regular file -1/ENOTSOCK
  (88), even with NULL pointers or an unknown
  level/opt.
- Order after the fd: unknown level -1/EOPNOTSUPP
  (95, where setsockopt gave ENOPROTOOPT) ahead of
  NULL pointers and a sign-bit cap; then the optlen
  deref (NULL optlen -1/EFAULT 14, sign-bit cap
  -1/EINVAL 22); then an unknown SOL_SOCKET opt
  -1/ENOPROTOOPT (92) even with a NULL optval (where
  setsockopt gave EFAULT); then the optval copy
  (NULL optval with a positive cap -1/EFAULT, with
  cap 0 success).
- TCP_NODELAY on a unix or datagram socket
  -1/EOPNOTSUPP (95). On failure optval and *optlen
  are untouched.

## Implementation

- `lib/pty_stubs.c` +85: generic stubs
  `sa_getsockopt_bytes` / `sa_getsockopt_null` /
  `sa_getsockopt_nulllen`. OCaml's Unix module only
  has typed getsockopt variants for a fixed option
  set, so the generic (level, opt, optval, optlen)
  form goes through the stubs and the kernel keeps
  its own validation order and errno. The bytes form
  returns (rc, bytes, len_out); its buffer and the
  optlen handed to the kernel are capped at 64KiB
  for a non-negative cap, so an option value past
  64KiB would come back truncated with *optlen
  65536 (registered; no stock option is that large),
  while a negative cap passes through unchanged so
  the kernel's sign-bit EINVAL stands.
- `lib/interp.ml` +152: external declarations beside
  the setsockopt stubs, getsockopt arm after getppid.
  fd, level and opt truncate to i32. An fstat kind
  pre-check shapes EBADF/ENOTSOCK ahead of the
  pointers (the setsockopt shape; the kernel
  rechecks in the stub call, check/use window
  registered). A NULL optlen goes to the kernel as
  NULL (with a dummy or NULL optval as spelled) so
  its level-before-deref order is preserved, and a
  wild optval with a NULL optlen still takes that
  form, which never dereferences it. A NULL optval
  goes to the kernel as NULL; success there is the
  cap-0 shape and *optlen is written 0. Otherwise
  the stub's bytes are written back (len_out bytes,
  overlay cleared) and *optlen set to len_out; on
  failure neither is touched. A wild optval/optlen
  pointer raises Runtime_error after the fd check,
  loud safe side (the accept shape), a past-cap
  offset Panic 101 in check_bounds; a short optval
  block grows zero-filled (the slack model) where C
  writes adjacent memory. The fd is a raw host
  number (the socket shape), registered in no
  table. Windows has getsockopt in winsock only,
  registered.
- `lib/emit_c.ml` +17/-1: preamble self-declaration
  `extern int getsockopt(int, int, int, void *,
  unsigned int *);`, getsockopt added to the
  declaration gate list (the net helper chunk's
  <sys/socket.h> prototype beside it is compatible,
  socklen_t is unsigned int).
- `test/test_sci.ml` +199: dual-end pin. SO_TYPE
  (r=0 v=1 len=4 e=42), SO_ERROR (v=0), cap-2
  truncation (len=2, guard bytes untouched), NULL
  optval cap 4 (-1 EFAULT 14, *optlen untouched),
  NULL optval cap 0 (r=0 e=42), NULL optlen (-1
  EFAULT), unknown level with NULL optval (-1
  EOPNOTSUPP 95), unknown SOL_SOCKET opt with NULL
  optval (-1 ENOPROTOOPT 92), sign-bit cap (-1
  EINVAL 22, *optlen untouched), TCP_NODELAY on
  unix (-1 EOPNOTSUPP 95), /dev/null (-1 ENOTSOCK
  88), bad fd with NULL pointers (-1 EBADF 9);
  errno preset before each call and read back after,
  all fds closed.

## Tests

- Fail-before: minimal getsockopt-only probe,
  interpreter rc1 `unknown extern 'getsockopt'`,
  generated C had no getsockopt declaration and
  failed `-Werror=implicit-function-declaration`.
- Pass-after: same probe both ends rc0, verbatim
  `r=-1 e=9` (C end -O1 and -O2), minimal probe
  compiles under `-Werror=implicit-function-declaration`.
  Pin both ends
  `fails=0 e=42,42,42,14,42,14,95,92,22,95,88,9`.
- Full suite: **1207 passed; 0 failed; 0 skipped**
  (1205 + new pin 2, `emit_c getsockopt` /
  `interp getsockopt` both ok), no flaky names.
  Suite residue removed, worktree clean.

## Commits and artifacts

- Checkpoint `1bf2d4f87121ae31ad4166f7e3ea84f1608f7ab7`
  (interp getsockopt + C stubs + emit_c getsockopt
  decl + dual-end pin, 4 files +452/-1), then this
  RESULT commit.
- Bundle `~/workspace/ocaml-sci-inventory159.bundle`
  updated at closing by the main session.
- df available 125,619,118,080 B at closing check.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  16 (17-1). Next in muse 74375 order: htons
  (rank 53, frequency 0).
- resweep99 closing and ococ hello still wait for
  the user's own release.
