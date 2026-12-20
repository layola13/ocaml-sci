# RESULT inventory122 — interp listen mirror (2026-12-21)

Segment: muse relay 74375 order, rank 15 (ococ call
frequency 25, after getsockname). One name only: listen.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory122`,
  branch `ruili-c-inventory122`, baseline inventory121
  head `4f61b137e59c98c30278db886ab2f29e0aaff348`
  (getsockname implemented, suite 1109/0, pushed/read
  back).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-121;
  the main session pushes the isolation branch and
  reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`.tmp122/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probe, errno preset 42, -fno-builtin,
plus an OCaml-side probe:

- Success returns 0, errno untouched. The backlog is
  clamped by the kernel: 0, -1 and 100000 all succeed.
  Re-listen on a listening socket succeeds again.
- An unbound inet stream socket listens successfully
  and is auto-bound to an ephemeral port on the any
  address (measured via getsockname afterwards).
- An unbound unix stream socket fails -1/EINVAL (22),
  as do a socketpair end, a connected socket and an
  accepted socket. A bound unix abstract name listens
  and re-listens successfully.
- A datagram socket fails -1/EOPNOTSUPP (95), a
  regular file (/dev/null) -1/ENOTSOCK (88), a
  bad/negative fd -1/EBADF (9).
- OCaml side: `Unix.listen` mirrors every shape above
  (bound/re-listen-negative/unbound-inet succeed;
  datagram, unbound unix, /dev/null and bad fd raise
  the matching Unix_error), so one Unix.listen keeps
  the kernel order and errno its own.

## Implementation

- `lib/interp.ml` +48: listen arm after getsockname.
  fd and backlog truncate to i32. One Unix.listen;
  success returns 0 with errno untouched, a
  Unix_error maps through unix_errno_code to -1 with
  that errno. The fd is a raw host number (the socket
  shape), registered in no table. Windows has listen
  in winsock only, registered.
- `lib/emit_c.ml` +11/-1: preamble self-declaration
  `extern int listen(int, int);`, !_WIN32 guard, and
  listen added to the declaration gate list.
- `test/test_sci.ml` +143: dual-end pin. Binds inet
  127.0.0.1 port 0, listens (r=0 e=42), re-listens
  with backlog -1 (r=0 e=42), listens on an unbound
  inet socket (r=0 e=42), then probes datagram
  (-1 EOPNOTSUPP 95), unbound unix (-1 EINVAL 22),
  /dev/null (-1 ENOTSOCK 88) and bad fd (-1 EBADF 9);
  errno preset before each call and read back after,
  all fds closed.

## Tests

- Fail-before: minimal listen-only probe, interpreter
  rc1 `unknown extern 'listen'`, generated C had no
  listen declaration and failed
  `-Werror=implicit-function-declaration`.
- Pass-after: same probe both ends rc0, verbatim
  `r=-1 e=9` (C end -O1 and -O2), minimal probe
  compiles under `-Werror=implicit-function-declaration`.
  Pin both ends `fails=0 e=42,42,42,95,22,88,9`.
- Full suite: **1111 passed; 0 failed; 0 skipped**
  (1109 + new pin 2, `emit_c listen` /
  `interp listen` both ok), no flaky names.
  Suite residue removed, worktree clean.

## Commits and artifacts

- Checkpoint `28b301bfb8f512f50ec159de79c8ac94b650f8cc` (interp listen + emit_c listen
  decl + dual-end pin, 3 files +201/-1), then this
  RESULT commit.
- Bundle `~/workspace/ocaml-sci-inventory122.bundle`
  updated at closing (prerequisite 30b3d93).
- df available recorded at closing check in the
  segment report.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  53 (54-1). Next in muse 74375 order: setsockopt
  (rank 16, frequency 25).
- resweep99 closing and ococ hello still wait for
  the user's own release.
