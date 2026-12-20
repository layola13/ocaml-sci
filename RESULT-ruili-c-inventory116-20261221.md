# RESULT inventory116 — interp chmod mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 9,
chmod (freq 52), after getpid (inventory115).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory116`,
  branch `ruili-c-inventory116`, baseline inventory115
  head `624b67450747225385ee0bf6d5dd51a48d854a81`
  (getpid implemented, suite 1095/0; the 68-name
  ordered table is in the inventory108 RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-115. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- Success returns 0, errno untouched, permission
  bits set exactly; umask not consulted (0666 under
  umask 077 stays 0666).
- Setuid and sticky bits preserved (04755 -> 04755,
  01755 on a directory -> 01755); the setgid bit was
  cleared by the kernel on this host (02755 -> 0755,
  07777 -> 05777); bits above 07777 dropped
  (0100644 -> 0644); mode 0 and mode -1 succeed.
- A symlink is followed: the target's mode changes.
- Missing path, empty string and dangling symlink
  fail -1/ENOENT (2); a path through a regular file
  fails -1/ENOTDIR (20); a path past PATH_MAX fails
  -1/ENAMETOOLONG (36); NULL and wild paths fail
  -1/EFAULT (14).

## Implementation

- `lib/interp.ml` +61: chmod arm beside getpid. One
  `Unix.chmod` on the file_cstr path, the mkdir
  shape; the fs family carries no
  host-authority/policy gate in the interpreter, so
  none is added. Mode truncates to i32 like the C
  declared-ABI cast (unsigned int; the OCaml stub
  cast restores the bits). Failure errno is the
  syscall's own via unix_errno_code, and one
  Unix.chmod is the same syscall, so kernel
  bit-clearing (setgid above) mirrors by
  construction. NULL and wild paths follow the
  file_cstr loud trap (null string Runtime_error,
  wild block Panic), the same safe-side divergence
  as mkdir/rmdir/chdir, against glibc's -1/EFAULT.
  Windows has _chmod, registered.
- `lib/emit_c.ml` +11/-1: chmod was already in
  libc_externs but no preamble header declared it
  (the fs helper chunk's own declaration only
  arrives with an sa_fs_* name), so a chmod-only
  program's generated C carried an implicit
  declaration (measured under
  -Werror=implicit-function-declaration). emit_c now
  self-declares
  `extern int chmod(const char *, unsigned int);`
  beside getpid (the fs helper chunk's identical
  declaration beside it is compatible; Windows has
  _chmod, registered).
- `test/test_sci.ml` +195: dual-end pin (emit_c +
  interp, same line) plus the loud check. The pin
  creates and removes its own file and directory
  under /tmp and reads modes back through stat
  (mode at +24, masked 07777): 0600, 04755 setuid
  preserved, 0, back to 0644, sticky 01755 on the
  directory, missing/empty -1/ENOENT, through-file
  -1/ENOTDIR, 0100644 -> 0644, with errno read back
  at each step.

## Verification

- Fail-before: minimal chmod probe interpreter rc1
  `unknown extern 'chmod'`; generated C had no
  chmod declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of chmod).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `r=-1 e=2` (C end -O1/-O2);
  generated C now carries the self-declaration and
  compiles under -Werror=implicit-function-declaration.
- Full suite: **1097 passed; 1 failed; 0 skipped**
  (1098 total = 1095 baseline + 3 new: `emit_c
  chmod`, `interp chmod`, `interp chmod loud`, all
  ok). Sole failure name
  `tls server asm 1302 mtls openssl`, the known
  pre-existing flaky family. Suite/probe residue
  under the worktree cleaned, tree clean at
  closing.

## Commits

- checkpoint `9cdb675` (full hash in the segment
  report; interp chmod + emit_c self-declaration +
  dual-end pin, unproven at commit time; 3 files,
  +266/-1) on `ruili-c-inventory116`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 59
(60 - 1; chmod now present). Next name in the
muse 74375 order: **unlink** (rank 10, freq 41).
resweep99 closing and ococ hello still await the
user's own release.
