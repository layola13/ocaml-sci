# RESULT inventory80 — interp rmdir mirror (2026-12-20)

Segment: muse relay 73199 ruling, census order
continued: rmdir, then socket/link/select/accept;
libm deferred. This segment implements rmdir only.
socket/link/select/accept verified armless in
lib/interp.ml (no dispatch arm for any of the four,
grep clean) and registered only, not implemented;
libm untouched.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory80`,
  branch `ruili-c-inventory80`, baseline inventory79
  head `723ebb1c4583af1a070a9a193f173069ffdab8d3`
  (dup implemented, suite 1013/0). rmdir is the
  inventory74 census rank-5 remaining name, next after
  the fd family (read 75, write 76, close 77, open 78,
  dup 79).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout
  (status re-read at closing: same single untracked
  RESULT); remote `ruili-c` still f7ae4a0 per the
  dispatch baseline, nothing pushed by this segment.
  Merge into ruili-c waits for the resweep99 release,
  together with inventory63-79; the dispatcher pushes
  the isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: rmdir

- `lib/interp.ml` +40: rmdir arm after dup, the chdir
  shape — one Unix.rmdir on the file_cstr path.
  Success removes the empty directory, returns 0,
  errno untouched (absolute, relative and
  trailing-slash spellings alike). Failure is -1 with
  the modelled errno from the syscall via
  unix_errno_code. Semantics measured on the host
  glibc with a C probe before implementing (errno
  preset 42 throughout): empty dir 0/42; missing and
  empty string -1/ENOENT (2); regular file, file with
  trailing slash, path through a regular file, symlink
  to a directory and dangling symlink -1/ENOTDIR (20),
  the link itself never removed; nonempty directory
  (with or without trailing slash) -1/ENOTEMPTY (39);
  "." and a trailing "/." -1/EINVAL (22); "/"
  -1/EBUSY (16); over PATH_MAX -1/ENAMETOOLONG (36);
  relative path 0/42 with the directory gone.
  EACCES/ELOOP/EROFS ride the same mapping. No state
  is registered anywhere; the removal is the host
  filesystem's, exactly as in C.
- `lib/emit_c.ml` +11/-7: preamble self-declaration
  `extern int rmdir(const char *);` when rmdir is
  declared (the dup shape, !WIN32 guard; windows
  _rmdir registered — the fs helper chunk maps
  SA_CX_FS_RMDIR to _rmdir there), comment updated.
  Without it the C end was an implicit declaration
  whenever no sa_fs_* name pulled in the fs helper
  chunk (measured on a minimal probe); with it the
  probe compiles under
  -Werror=implicit-function-declaration. The fs helper
  chunk's own identical declaration beside it (when
  an sa_fs_* name is declared) is compatible (the
  readlink/dup shape; the full pin's generated C
  carries both and compiles under -Werror).
- `test/test_sci.ml` +191: one dual-end pin (emit_c +
  interp, same line) plus a null loud check.
  Directories are made with sa_fs_make_dir (mkdir
  itself is still an unimplemented name). Removing an
  empty directory returns 0 with errno at the preset
  42 and the directory is gone (second rmdir and a
  never-existing path fail -1/ENOENT); a regular file
  and a path through it fail -1/ENOTDIR with the file
  still readable; a nonempty directory fails
  -1/ENOTEMPTY with its file still readable and
  succeeds once emptied; the empty string fails
  -1/ENOENT, "." -1/EINVAL; a trailing-slash empty
  directory succeeds and is gone; a relative path
  under a chdir to /tmp succeeds and is gone, cwd
  restored (restore rc pinned 0). Every created
  directory and file is removed by the pin itself;
  /tmp/ocaml_sci_rmdir80_* verified absent after both
  probe runs and after the suite.

## Registered divergences

Not dual-pinned, not claimed consistent: NULL and
wild paths return -1/EFAULT (14) in glibc
(kernel-validated copy, measured) but follow the
file_cstr loud trap here (null string Runtime_error,
pinned loud; wild block Panic in block_bytes), the
chdir divergence shape. A symlink to a directory and
a dangling symlink fail -1/ENOTDIR in glibc
(measured); neither end can create a symlink here
(link/symlink still unimplemented names), so this is
registered on the strength of the identical syscall,
not pinned. Windows has no rmdir declaration in the
preamble guard (_rmdir exists in the fs helper chunk
only).

## Verification

- Fail-before: probe interpreter rc1
  `unknown extern 'rmdir'`; generated C from a minimal
  rmdir-only probe failed
  -Werror=implicit-function-declaration (implicit
  rmdir, no declaration in the file), and without
  -Werror ran rc0 `r=-1 e=2`; the full pin's C end
  (fs helper chunk declaration present via
  sa_fs_make_dir) ran rc0 with the pin's expected
  line, so the expected line is glibc-measured, not
  modelled. The standalone glibc probe readings are
  in the implementation section above.
- Pass-after: probe both ends rc0, identical line
  `mk=0,0,0,0 r1=0 r2=-1 r3=-1 r4=-1 fnull=0 r5=-1
  r6=-1 xnull=0 r7=-1 r8=-1 r9=0 r10=-1 r11=0 r12=-1
  restore=0 r13=0 rmf=0
  e=42,2,2,20,20,39,2,22,42,2,42,2,42`; the minimal
  C probe now carries the preamble declaration and
  compiles under -Werror=implicit-function-declaration
  (`r=-1 e=2` rc0), and the full pin's C compiles
  under -Werror too (preamble + helper declarations
  compatible); no /tmp residue afterwards either end.
- Full suite, first run: **1016 passed; 0 failed;
  0 skipped** (1013 + 3 new pins, `emit_c rmdir` /
  `interp rmdir` / `interp rmdir loud` all ok).
  No flaky failure this segment, no rerun needed.

## Commits

- checkpoint `d0d9ad76a33182ba76288fd20c9f34d0c9cd8d20`
  (interp rmdir + emit_c decl + dual-end pin, committed
  before the long suite run, unproven at commit time;
  3 files, +242/-7)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 95
(96 - 1; rmdir now present, socket/link/select/accept
verified still armless). Next per muse 73199 census
order: socket, then link/select/accept; libm family
(22 names) stays deferred. resweep99 closing and ococ
hello still await the user's own release.
