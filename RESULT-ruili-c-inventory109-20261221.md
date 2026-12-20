# RESULT inventory109 — interp mkdir mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 2,
mkdir (freq 310), after gettimeofday (inventory108).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory109`,
  branch `ruili-c-inventory109`, baseline inventory108
  head `1c4764cc1d83f293ace8b62e47b5690336c02193`
  (68-name ordered table + gettimeofday, suite 1077/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-108. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, umask set
per case, stat read back (parent dir setgid, so a
2xxx mode component is inheritance, not mkdir's):

- 0755 under umask 022: r=0, errno 42 untouched,
  mode 2755, isdir.
- Again on the same path: r=-1, errno 17 (EEXIST).
- 0777 under umask 022 -> 2755; under umask 077 ->
  2700; under umask 0 -> 2777. 0700 -> 2700,
  0 -> 2000: created mode is mode & ~umask.
- Missing parent: -1/2 (ENOENT); empty string:
  -1/2; "." and "/": -1/17; existing regular file:
  -1/17; through a regular file: -1/20 (ENOTDIR);
  trailing-slash new directory: r=0.
- Sticky 01755 -> 3755 (preserved); setuid 04755 ->
  2755 (dropped); 0100755 and 07777777 high bits
  dropped (2755 / 3777); mode -1 -> 3755.
- Symlink to a directory and dangling symlink
  destinations: -1/17. Past PATH_MAX: -1/36
  (ENAMETOOLONG). NULL and wild (0x12345) paths:
  -1/14 (EFAULT), kernel-validated copy.

Policy check: the interpreter fs family carries no
host-authority/policy gate (rmdir/link/chdir/open all
pass straight to the syscall), so mkdir follows the
same shape and no new rule is invented.

## Implementation

- `lib/interp.ml` +56: mkdir arm beside rmdir. One
  Unix.mkdir on the file_cstr path; mode truncates
  to i32 like the C declared-ABI cast (unsigned int;
  the OCaml stub cast restores the bits). Success
  returns 0, errno untouched; failure -1 with the
  syscall's modelled errno via unix_errno_code.
  NULL/wild paths follow the file_cstr loud trap
  (null Runtime_error, wild Panic in block_bytes),
  registered safe-side divergence from glibc
  -1/EFAULT, the rmdir/chdir shape.
- `lib/emit_c.ml` +11/-1: mkdir was already in
  libc_externs but no preamble header declared it,
  so a mkdir-only program's generated C carried an
  implicit declaration (measured under
  -Werror=implicit-function-declaration). emit_c now
  self-declares `extern int mkdir(const char *,
  unsigned int);` beside rmdir (compatible with the
  fs helper chunk's identical declaration; Windows
  has _mkdir in the chunk, mode ignored, registered).
- `test/test_sci.ml` +294: dual-end pin (emit_c +
  interp, same line) plus interp loud NULL check.
  Relational mode assertions via sa_fs_metadata
  (host umask is not the pin's to set): 0777 owner
  bits kept, 0700 no group/other bits, 0 no perm
  bits, sticky 01755 preserved, setuid 04755
  dropped; errno preset 42 throughout: success
  untouched, EEXIST for existing dir/file/".",
  ENOENT missing parent/empty, ENOTDIR through a
  file, trailing-slash success, relative path under
  chdir to /tmp with cwd restored. The pin removes
  every directory/file it creates (clean codes
  printed, all 0); nothing left in /tmp.

## Verification

- Fail-before: minimal mkdir probe interpreter rc1
  `unknown extern 'mkdir'`; generated C had no mkdir
  declaration (grep count 0) and failed
  -Werror=implicit-function-declaration.
- Pass-after: minimal probe both ends rc0 `r=0`,
  directory created and removed; generated C now
  carries the self-declaration and compiles under
  -Werror=implicit-function-declaration.
- Full suite: **1080 passed; 0 failed; 0 skipped**
  (1080 = 1077 baseline + 3 new: `emit_c mkdir`,
  `interp mkdir`, `interp mkdir loud`; no flaky
  failure this run). Suite/probe residue under the
  worktree cleaned, tree clean at closing.

## Commits

- checkpoint `dc81d5c9ee095cca27315a47e7ec1cb4c99060ed`
  (interp mkdir + emit_c self-declaration + dual-end
  pin, unproven at commit time; 3 files, +361/-1)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 66
(67 - 1; mkdir now present). Next name in the
muse 74375 order: **pipe** (rank 3, freq 107).
resweep99 closing and ococ hello still await the
user's own release.
