# RESULT inventory124 — interp lstat mirror (2026-12-21)

Segment: muse relay 74375 order, rank 17 (ococ call
frequency 22, after setsockopt). One name only: lstat.
Released by the user in the main session
2026-12-21 13:11 CST (label
「放行继续inventory124 lstat段」) after the segment
had been held at an execution-risk check since
2026-12-21 05:11 CST; muse relay 75061's default-consent
claim was not executed on.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory124`,
  branch `ruili-c-inventory124`, baseline inventory123
  head `7e4a47149a8bb78aacd0da9158a475a82b9a4313`
  (setsockopt implemented, suite 1113/0, pushed/read
  back on `ruili-c-inventory123`).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-123
  (muse 72303); the main session pushes the isolation
  branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`tmp124/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probe, errno preset 42, -fno-builtin,
fixture tree under the worktree (regular file 0640
5 bytes, symlink to it, dangling symlink, symlink
loop):

- Same 144-byte struct stat and offsets as stat
  (inventory113): st_dev 0, st_ino 8, st_nlink 16,
  st_mode 24, st_uid 28, st_gid 32, pad 36, st_rdev
  40, st_size 48, st_blksize 56, st_blocks 64,
  st_atim 72, st_mtim 88, st_ctim 104, reserved
  120..144 zeroed over an 0xAA preset. Success
  returns 0, errno 42 untouched.
- A symlink reports itself, not its target: link to
  the 0640 5-byte file is mode 0o120777, size 4
  (target path length) under lstat, against
  0o100640 size 5 under stat. A dangling symlink
  succeeds under lstat (0o120777, size 14) where
  stat fails -1/ENOENT (2); a symlink loop succeeds
  under lstat (0o120777, size 5) where stat fails
  -1/ELOOP (40). /proc/self/exe is 0o120777 size 0.
- Regular file, directory (0o040700 fixture,
  0o040755 for /), and /dev/null (0o020666, rdev
  259, size 0, nlink 1, uid/gid 0, blksize 4096,
  blocks 0) match the stat shapes.
- Failure returns -1 with the modelled errno and
  leaves the buffer untouched: missing path and
  empty path -1/ENOENT (2), through a regular file
  -1/ENOTDIR (20), overlong path -1/ENAMETOOLONG
  (36). A trailing slash on a symlink to a file is
  -1/ENOTDIR; on a directory it succeeds with the
  directory kind.
- NULL path -1/EFAULT (14). NULL buffer is checked
  after the path: existing path + NULL buffer is
  -1/EFAULT, missing path + NULL buffer is
  -1/ENOENT, NULL + NULL is -1/EFAULT.

## Implementation

- `lib/interp.ml` +41/-1: the stat arm is now
  `"stat" | "lstat"`, one shared fill path; only the
  syscall differs (`Unix.LargeFile.lstat` against
  `Unix.LargeFile.stat`, chosen by name), so the
  144-byte layout, kind-bits-over-perm mode,
  fs_blksize_blocks helper (GNU `stat -c` reports
  the link itself, measured blocks 8 for the fixture
  link, matching the C lstat), float-split nsec
  fields, NULL-path loud trap (file_cstr, the stat
  shape; glibc -1/EFAULT), path-before-buffer NULL
  order (-1/EFAULT after a successful lstat), wild
  buffer loud trap after a successful lstat, and
  failure errno/buffer-untouched shapes are the
  stat shapes verbatim. Windows has no lstat
  (_stat only, different struct), registered.
- `lib/emit_c.ml` +14/-11: lstat added to the
  declaration gate list; the stat self-declaration
  block now covers stat and lstat together, one
  guarded <sys/stat.h> include (the select shape)
  and `extern int lstat(const char *, struct stat *);`
  beside the stat declaration, each emitted only
  when its name is declared. The fs helper chunk's
  identical lstat declaration beside it is
  compatible. Windows has no lstat, registered.
- `test/test_sci.ml` +244: dual-end pin (emit_c +
  interp, same line) plus an interp loud check,
  mirroring the stat pin. The pin lstats /dev/null
  for exact fields (mode 8630, size 0, rdev 259,
  nlink 1, uid/gid 0, blksize 4096, blocks 0,
  pad/reserved zeroed over a preset; dev/ino/mtim
  relation-checked, nsec range-checked), / for the
  directory kind bits, /proc/self/exe for the link
  kind (40960) with size 0 where stat follows it to
  a regular file, and the failure shapes
  (missing/empty ENOENT with the buffer sentinel
  untouched, through-file ENOTDIR) and NULL-buffer
  order (existing EFAULT, missing ENOENT). The loud
  check pins a wild buffer as Runtime_error.

## Tests

- Fail-before: minimal lstat-only probe, interpreter
  rc1 `unknown extern 'lstat'`; generated C had no
  lstat declaration and failed
  `-Werror=implicit-function-declaration` (implicit
  declaration of lstat).
- Pass-after: same probe both ends rc0, verbatim
  `r=0 e=42 mode=8630 size=0` (C end at both -O1
  and -O2); generated C now carries the
  self-declaration and compiles under
  `-Werror=implicit-function-declaration`. Pin both
  ends `fails=0 e=42,42,42,2,2,20,14,2`.
- Full suite: **1116 passed; 0 failed; 0 skipped**
  (1113 baseline + 3 new: `emit_c lstat`,
  `interp lstat`, `interp lstat loud`, all ok), no
  flaky names. Suite/probe residue under the
  worktree removed, tree clean at closing.

## Commits and artifacts

- Checkpoint `8efb5b0265199e3be1b2f7d6adfe2e020612e686`
  (interp lstat + emit_c self-declaration + dual-end
  pin, unproven at commit time; 3 files, +299/-12)
  on `ruili-c-inventory124`, then this RESULT commit.
- Bundle and df are recorded by the main session at
  its closing check, as in prior segments.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  51 (52-1; lstat now present). Next in muse 74375
  order: _exit (rank 18, frequency 18).
- resweep99 closing and ococ hello still wait for
  the user's own release.
