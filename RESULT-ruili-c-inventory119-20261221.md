# RESULT inventory119 — interp isatty mirror (2026-12-21)

Segment: muse relay 74375 order, rank 12 (ococ call
frequency 36, after fork). One name only: isatty.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory119`,
  branch `ruili-c-inventory119`, baseline inventory118
  head `0e842fbb38bf3f1ce86be1161bf4582f458a76c8`
  (fork implemented, suite 1103/0, pushed/read back).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-118;
  the main session pushes the isolation branch and
  reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`.tmp119/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probe, errno preset 42, -fno-builtin:

- Terminal fd returns 1, errno untouched: pty slave
  and master (openpty), /dev/ptmx master, and 0/1/2
  under a real tty (script).
- Valid non-terminal fd returns 0 — never -1 — with
  errno ENOTTY (25): /dev/null, both pipe ends,
  directory fd, and 0/1/2 redirected to /dev/null.
- Invalid fd returns 0 with errno EBADF (9):
  negative, 9999, and an already-closed number.
- OCaml side measured separately: `Unix.isatty` is a
  bare bool and answers false for the invalid case
  too, so it cannot alone distinguish ENOTTY from
  EBADF.

## Implementation

- `lib/interp.ml` +50: isatty arm after fork. The fd
  truncates to i32 (the dup shape) and is a raw host
  number. `Unix.isatty` true returns 1, errno
  untouched; false distinguishes the two errno
  shapes with one `Unix.fstat`: success means a
  valid non-terminal, errno ENOTTY (25); its
  Unix_error is the modelled errno via
  unix_errno_code (EBADF 9 in practice). Return is
  0 on both failure shapes, never -1. Registered:
  the isatty/fstat pair is not atomic (a concurrent
  close/reuse between them could misclassify, the
  usual check/use window class; no state changes);
  isatty(0/1/2) answers for the host streams where
  the C end answers for its own (capture visibility,
  the close(1) registered divergence); Windows has
  _isatty.
- `lib/emit_c.ml` +12/-1: preamble self-declaration
  `extern int isatty(int);` under the existing
  !_WIN32 guard, gated on an isatty extern (gate
  list extended). The fs helper chunk's identical
  declaration beside it is compatible.
- `test/test_sci.ml` +137: dual-end pin. Opens
  /dev/ptmx (master is a terminal, r=1, e=42),
  closes it (r=0, e=9), opens /dev/null (r=0, e=25),
  pipes (both ends r=0, e=25), probes -1 and 9999
  (r=0, e=9); errno preset 42 before each call and
  read back after, all handles closed. Standard fds
  are not probed: their tty-ness differs between
  the suite process and the captured C run.

## Verification

- Fail-before: minimal isatty probe interpreter rc1
  `unknown extern 'isatty'`; generated C had no
  isatty declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of isatty).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `r=0 e=9` (C end -O1/-O2);
  generated C now carries the self-declaration and
  compiles under -Werror=implicit-function-declaration.
- Full suite: **1105 passed; 0 failed; 0 skipped**
  (1105 total = 1103 baseline + 2 new: `emit_c
  isatty`, `interp isatty`, both ok). Suite/probe
  residue under the worktree cleaned, tree clean at
  closing.

## Commits

- checkpoint `af3111f5676a760c63fa06ea394a5c14b9b40ac9`
  (interp isatty + emit_c self-declaration +
  dual-end pin, unproven at commit time; 3 files,
  +198/-1) on `ruili-c-inventory119`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 56
(57 - 1; isatty now present). Next name in the
muse 74375 order: **bind** (rank 13, freq 26).
resweep99 closing and ococ hello still await the
user's own release.
