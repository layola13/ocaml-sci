# RESULT inventory117 — interp unlink mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 10,
unlink (freq 41), after chmod (inventory116).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory117`,
  branch `ruili-c-inventory117`, baseline inventory116
  head `7f4bf8c907fcec054a05d110f23c7799a61ea61b`
  (chmod implemented, suite 1097/1 tls flaky; the
  68-name ordered table is in the inventory108 RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-116. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- Success removes the name, returns 0, errno
  untouched; a still-open file unlinks fine and the
  descriptor stays writable.
- A symlink unlinks as the link itself (target
  stays, stat still succeeds); a dangling symlink
  unlinks fine.
- Missing path and empty string fail -1/ENOENT (2);
  an empty directory, "." and "/" fail -1/EISDIR
  (21) with no rmdir fallback (unlike remove); a
  path through a regular file fails -1/ENOTDIR
  (20); a path past PATH_MAX fails -1/ENAMETOOLONG
  (36); NULL and wild paths fail -1/EFAULT (14).

## Implementation

- `lib/interp.ml` +51: unlink arm beside chmod. One
  `Unix.unlink` on the file_cstr path, the rmdir
  shape; the fs family carries no
  host-authority/policy gate in the interpreter, so
  none is added. No rmdir fallback (that is
  remove's shape, not unlink's). Failure errno is
  the syscall's own via unix_errno_code, and one
  Unix.unlink is the same syscall, so the shape
  mirrors by construction. NULL and wild paths
  follow the file_cstr loud trap (null string
  Runtime_error, wild block Panic), the same
  safe-side divergence as rmdir/chmod, against
  glibc's -1/EFAULT. Windows has _unlink,
  registered.
- `lib/emit_c.ml` +11/-1: unlink was already in
  libc_externs but no preamble header declared it
  (the fs helper chunk's own declaration only
  arrives with an sa_fs_* name), so an unlink-only
  program's generated C carried an implicit
  declaration (measured under
  -Werror=implicit-function-declaration). emit_c now
  self-declares `extern int unlink(const char *);`
  beside chmod (the fs helper chunk's identical
  declaration beside it is compatible; Windows has
  _unlink, registered).
- `test/test_sci.ml` +127: dual-end pin (emit_c +
  interp, same line) plus the loud check. The pin
  creates and removes its own file and directory
  under /tmp: unlink file 0, unlink again
  -1/ENOENT, unlink empty directory -1/EISDIR,
  empty string -1/ENOENT, through-file
  -1/ENOTDIR, final unlink 0, with errno read back
  at each step and the directory cleaned by rmdir.

## Verification

- Fail-before: minimal unlink probe interpreter rc1
  `unknown extern 'unlink'`; generated C had no
  unlink declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of unlink).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `r=-1 e=2` (C end -O1/-O2);
  generated C now carries the self-declaration and
  compiles under -Werror=implicit-function-declaration.
- Full suite: **1101 passed; 0 failed; 0 skipped**
  (1101 total = 1098 baseline + 3 new: `emit_c
  unlink`, `interp unlink`, `interp unlink loud`,
  all ok; the inventory116 tls flaky passed this
  run). Suite/probe residue under the worktree
  cleaned, tree clean at closing.

## Commits

- checkpoint `0573296` (full hash in the segment
  report; interp unlink + emit_c self-declaration +
  dual-end pin, unproven at commit time; 3 files,
  +189/-1) on `ruili-c-inventory117`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 58
(59 - 1; unlink now present). Next name in the
muse 74375 order: **fork** (rank 11, freq 37).
resweep99 closing and ococ hello still await the
user's own release.
