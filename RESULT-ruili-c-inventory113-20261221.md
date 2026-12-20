# RESULT inventory113 — interp stat mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 6,
stat (freq 74), after kill (inventory112).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory113`,
  branch `ruili-c-inventory113`, baseline inventory112
  head `5619c1829a1af456e86a66e2edfe8e46982b2688`
  (kill implemented, suite 1088/0; the 68-name
  ordered table is in the inventory108 RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-112. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- `sizeof(struct stat)` 144; offsets st_dev 0,
  st_ino 8, st_nlink 16, st_mode 24, st_uid 28,
  st_gid 32, st_rdev 40, st_size 48, st_blksize 56,
  st_blocks 64, st_atim 72, st_mtim 88, st_ctim 104.
- Regular file (0640, 5 bytes): 0, errno 42 untouched,
  mode 0100640, size 5, nlink 1, blksize 4096,
  blocks 8, pad at 36 and reserved 120..144 zeroed
  over an 0xAA preset. Symlink to it follows (same
  mode/size); directory mode 040700.
- Missing path: -1/ENOENT (2), buffer untouched.
  Empty path -1/ENOENT; through a regular file
  -1/ENOTDIR (20); dangling symlink -1/ENOENT;
  symlink loop -1/ELOOP (40); overlong path
  -1/ENAMETOOLONG (36).
- NULL path -1/EFAULT (14). NULL buffer is checked
  after the path: existing path + NULL buffer is
  -1/EFAULT, missing path + NULL buffer is
  -1/ENOENT.
- /dev/null: mode 020666, rdev 259, size 0.

## Implementation

- `lib/interp.ml` +115: stat arm beside kill. One
  `Unix.LargeFile.stat` on the file_cstr path
  (symlinks followed, st_size i64); success fills
  the 144-byte glibc x86-64 struct stat at the
  measured offsets -- dev/ino/nlink/rdev/size/
  blksize/blocks as u64, mode (kind bits over
  st_perm)/uid/gid as u32, pad and reserved zeroed,
  atim/mtim/ctim as sec/nsec i64 pairs -- returns 0,
  errno untouched; failure returns -1 with the
  syscall's modelled errno via unix_errno_code and
  leaves the buffer untouched. st_blksize/st_blocks
  come from the existing fs_blksize_blocks helper
  (the core metadata shape, 4096/0 fallback); the
  nsec fields are split from OCaml's float seconds,
  so they carry float resolution (~250 ns at the
  current epoch), registered. A NULL path raises
  the loud trap (file_cstr, the chdir shape; glibc
  -1/EFAULT). A NULL buffer fails -1/EFAULT after
  the syscall, preserving the measured
  path-before-buffer order; a wild buffer follows
  the loud trap on the write, likewise only after a
  successful stat. Windows has _stat with a
  different struct, registered.
- `lib/emit_c.ml` +19/-1: stat was already in
  libc_externs but no preamble header declared it
  (the fs helper chunk's own declaration only
  arrives with an sa_fs_*/sa_std_fs_* name), so a
  stat-only program's generated C carried an
  implicit declaration (measured under
  -Werror=implicit-function-declaration). emit_c now
  self-declares `extern int stat(const char *,
  struct stat *);` beside kill with a guarded
  <sys/stat.h> include (the select shape; the fs
  chunk's identical declaration beside it is
  compatible; Windows has _stat, registered).
- `test/test_sci.ml` +245: dual-end pin (emit_c +
  interp, same line) plus an interp loud check.
  The pin stats /dev/null for exact fields (mode
  8630, size 0, rdev 259, nlink 1, uid/gid 0,
  blksize 4096, blocks 0, pad/reserved zeroed over
  a preset; dev/ino/mtim relation-checked, nsec
  range-checked), / for the directory kind bits,
  /proc/self/exe for the symlink-follow regular
  kind and positive size, and the failure shapes
  (missing/empty ENOENT with the buffer sentinel
  untouched, through-file ENOTDIR) and NULL-buffer
  order (existing EFAULT, missing ENOENT). The
  loud check pins a wild buffer as Runtime_error.

## Verification

- Fail-before: minimal stat probe interpreter rc1
  `unknown extern 'stat'`; generated C had no stat
  declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of stat).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `r=0 e=42 mode=8630 size=0`
  (C end at both -O1 and -O2); generated C now
  carries the self-declaration and compiles under
  -Werror=implicit-function-declaration.
- Full suite: **1090 passed; 1 failed; 0 skipped**
  (1091 = 1088 baseline + 3 new: `emit_c stat`,
  `interp stat`, `interp stat loud`, all ok; the
  sole failure name is `tls server asm 1302 mtls
  openssl`, the known flaky family). One earlier
  suite run died at the loud check on a stray
  backslash in the pin source and was rerun in
  full after the fix. Suite/probe residue under
  the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `2f510275643f39bbe1d1248c62fe1a1564b60b09`
  (interp stat + emit_c self-declaration +
  dual-end pin, unproven at commit time; 3 files,
  +379/-1) on `ruili-c-inventory113`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 62
(63 - 1; stat now present). Next name in the
muse 74375 order: **dup2** (rank 7, freq 68).
resweep99 closing and ococ hello still await the
user's own release.
