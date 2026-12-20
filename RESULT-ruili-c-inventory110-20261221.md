# RESULT inventory110 — interp pipe mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 3,
pipe (freq 107), after gettimeofday (inventory108)
and mkdir (inventory109).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory110`,
  branch `ruili-c-inventory110`, baseline inventory109
  head `0a5163dfb57535afcc74c943f86f47e90468ca82`
  (mkdir implemented, suite 1080/0; the 68-name
  ordered table is in the inventory108 RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-109. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- Success: r=0, errno 42 untouched, fds 3 (read end)
  and 4 (write end) written as two i32s, guard values
  either side untouched; FD_CLOEXEC clear on both
  ends, O_NONBLOCK clear on both, access modes
  O_RDONLY (0) / O_WRONLY (1).
- write "hello" to the write end: 5, errno untouched;
  read from the read end: 5, "hello", errno untouched.
- Read on the write end: -1/EBADF (9); write on the
  read end: -1/EBADF (9).
- After closing the write end, read drains then
  returns 0 (EOF), errno 42 untouched.
- Writing with no read end under SIG_IGN: -1/EPIPE
  (32); the default disposition kills the process.
- Interior pointer (arr+1): r=0, guards untouched,
  ends distinct, reusing the just-closed numbers 3,4
  (lowest-free kernel allocation).
- NULL and wild (0x12345) arrays: -1/EFAULT (14),
  kernel-validated copy.
- At a lowered RLIMIT_NOFILE with one free slot:
  -1/EMFILE (24), array left untouched (-7,-7).

## Implementation

- `lib/interp.ml` +86: pipe arm beside dup (fd
  family). The array pointer is validated before the
  syscall (non-pointer Runtime_error, wild block
  Panic 105, negative/past-cap offset Panic 101) so a
  trapping store can never leak the two fds; then one
  `Unix.pipe ~cloexec:false ()` — explicit, because
  OCaml's Unix.pipe defaults cloexec to true while
  glibc pipe clears FD_CLOEXEC (measured). Success
  stores read end then write end as i32s (interior
  pointers and guard bytes as measured), returns 0,
  errno untouched; failure returns -1 with the
  syscall's modelled errno via unix_errno_code
  (EMFILE/ENFILE/EINTR) and leaves the array
  untouched. The ends are raw host fds registered in
  no table (the open/dup/socket shape), usable by
  read/write/close/dup exactly as in C; close's
  stale-handle scan keys on the number, so closing
  an end invalidates any stream holding that number
  while the other end stays valid; leaking an end
  leaks a host fd, as in C. No new fd ownership or
  closing rule is invented. NULL/wild arrays follow
  the loud trap, registered safe-side divergence
  from glibc -1/EFAULT, the gettimeofday/mkdir shape.
- `lib/emit_c.ml` +11/-1: pipe was already in
  libc_externs but no preamble header declared it
  (the proc helper chunk's declaration only arrives
  with an sa_proc_* name), so a pipe-only program's
  generated C carried an implicit declaration
  (measured under -Werror=implicit-function-
  declaration). emit_c now self-declares
  `extern int pipe(int *);` beside dup (compatible
  with the proc chunk's `int [2]` declaration,
  adjusted to a pointer; Windows has _pipe, no pipe,
  registered).
- `test/test_sci.ml` +238: dual-end pin (emit_c +
  interp, same line) plus interp loud NULL check.
  Relational fd assertions (lowest-free numbers are
  process state, not pinnable): return 0, ends
  non-negative and distinct at an interior pointer
  with guards untouched, write/read "hello",
  wrong-direction read/write -1/EBADF, dup alias of
  the write end writes "!" and its close leaves the
  original valid, closing the write end drains "!"
  then reads 0/EOF, double close -1/EBADF, a second
  pipe with distinct ends; errno preset 42
  throughout (success/EOF untouched, EBADF where
  measured). The pin closes every end it creates.
  EPIPE is not pinned (default disposition kills the
  C end; the write arm's registered divergence) and
  EMFILE is not pinned (same syscall errno path).

## Verification

- Fail-before: minimal pipe probe interpreter rc1
  `unknown extern 'pipe'`; generated C had no pipe
  declaration (grep count 0) and failed
  -Werror=implicit-function-declaration (implicit
  declaration of pipe).
- Pass-after: probe both ends rc0, byte-identical
  line `fails=0 e=42,42,42,9,9,42,9` (C end at both
  -O1 and -O2); generated C now carries the
  self-declaration and compiles under
  -Werror=implicit-function-declaration.
- Full suite: **1083 passed; 0 failed; 0 skipped**
  (1083 = 1080 baseline + 3 new: `emit_c pipe`,
  `interp pipe`, `interp pipe loud`; no flaky
  failure this run). Suite/probe residue under the
  worktree cleaned, tree clean at closing.

## Commits

- checkpoint `390a7bf` (interp pipe + emit_c
  self-declaration + dual-end pin, unproven at
  commit time; 3 files, +335/-1), then `12a15e2`
  fixing a comment terminator inside the emit_c
  pipe note (still unproven), both on
  `ruili-c-inventory110`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 65
(66 - 1; pipe now present). Next name in the
muse 74375 order: **waitpid** (rank 4, freq 97).
resweep99 closing and ococ hello still await the
user's own release.
