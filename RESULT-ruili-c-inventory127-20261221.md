# RESULT inventory127 — interp access mirror (2026-12-21)

Segment: muse relay 74375 order, rank 20 (ococ call
frequency 17, after tcsetattr). One name only: access.
Routine segment under the user's 2026-12-17 proactive
order and 2026-12-20 decide-it-yourself instruction;
no release prompt needed or asked.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory127`,
  branch `ruili-c-inventory127`, baseline inventory126
  head `05b2b8f9a1935aa976c1067e7de1d0af29d85d5c`
  (tcsetattr implemented, suite 1120/0, pushed/read
  back on `ruili-c-inventory126`).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-126
  (muse 72303); the main session pushes the isolation
  branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`.tmp127/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39, x86-64)

Independent C probes, errno preset 42 before every
call, -fno-builtin. The host runs as root (uid/euid
0), so permission-denial shapes were also measured in
a forked child after setgid/setuid to nobody (65534):

- F_OK=0, R_OK=4, W_OK=2, X_OK=1. Success returns 0,
  errno untouched: F_OK/R_OK/W_OK/R_OK|W_OK and mode 0
  on an existing 0644 file, R_OK|W_OK|X_OK on a 0755
  directory, F_OK/R_OK through a symlink (followed),
  "/" and "." F_OK and "/" RWX.
- Missing path, empty string and dangling symlink
  fail -1/ENOENT (2); a path through a regular file
  -1/ENOTDIR (20); a 4999-byte path -1/ENAMETOOLONG
  (36). ELOOP/EROFS likewise the syscall's own errno.
- Permission denial is -1/EACCES (13). As nobody:
  W_OK and X_OK on a 0644 file, F_OK on a file inside
  a 0700 directory (directory search permission),
  X_OK/R_OK on that 0700 directory, R_OK and RWX on
  a 0000 file (F_OK there still succeeds). As root:
  R_OK/W_OK on a 0000 file succeed (root bypass),
  X_OK fails EACCES with no execute bit anywhere
  (0644 and 0000), X_OK succeeds on 0100. access
  checks the real uid/gid, not the effective; one
  Unix.access is the same syscall, so this mirrors
  by construction.
- Any mode bit outside R_OK|W_OK|X_OK (8, 16, -1,
  R_OK|8 measured) fails -1/EINVAL (22), validated
  before the path: a missing path, the empty string
  and even NULL with mode 8 all return EINVAL, so
  the mode check runs ahead of file_cstr here
  exactly. Mode truncates to i32 (the C declared-ABI
  cast; 0x100000004 measured as R_OK success).
- With a valid mode, NULL returns -1/EFAULT (14) in
  glibc (kernel-validated copy); wild paths likewise.
  Here they follow the file_cstr loud trap (null
  string Runtime_error, wild block Panic in
  block_bytes), the same safe-side divergence as
  stat/lstat/chmod, never a silent wrong value.

## Implementation

- `lib/interp.ml` +82: new `"access"` arm after
  tcsetattr. Mode truncated to i32 and range-checked
  first (bits outside 7 -> -1/EINVAL ahead of the
  path, glibc order mirrored exactly, so NULL with a
  bad mode returns EINVAL on both ends); otherwise
  one Unix.access on the file_cstr path with the
  R_OK/W_OK/X_OK permission list (F_OK when mode is
  0), the chmod shape -- the fs family carries no
  host-authority/policy gate in the interpreter, so
  none is added here. Errno set from unix_errno_code
  on failure, untouched on success. Windows has
  _access with different mode bits (0/2/4/6),
  registered.
- `lib/emit_c.ml` +11/-1: `access` added to the
  declaration gate list and self-declared beside
  tcsetattr. The fs helper chunk's identical
  declaration beside it is compatible. `access` was
  already in libc_externs, so no weak stub could
  hijack it. Windows _access mode bits differ and
  the declaration is under the !defined(_WIN32)
  guard, registered.
- `test/test_sci.ml` +212: dual-end pin after the
  tcsetattr pin, on a file and directory it creates
  and removes itself under /tmp. Shapes are
  uid-independent: F_OK/R/W/RW succeed on a 0644
  file, X and RWX fail EACCES (root and owner
  alike), missing/empty fail ENOENT, through-file
  ENOTDIR, bad mode 8 on the file, on a missing path
  and on NULL all fail EINVAL (pinning the
  mode-first order), directory RWX and F_OK
  succeed, X succeeds after chmod 0755. Both ends
  verbatim
  `fails=0 clean=0,0 e=42,42,42,13,42,2,2,20,22,22,22,42,13,42`.
  Valid-mode NULL is pinned loud on the interpreter
  (`interp access loud`); the C end returns
  -1/EFAULT there, registered divergence.

## Tests

- Fail-before: minimal access-only probe
  (`access("/etc/hosts", R_OK)`), interpreter rc1
  `unknown extern 'access'`; generated C had no
  access declaration and failed
  `-Werror=implicit-function-declaration`.
- Pass-after: same probe both ends verbatim `r=0`
  rc0; generated C now carries the self-declaration
  and compiles under
  `-Werror=implicit-function-declaration`.
- Full suite: **1123 passed; 0 failed; 0 skipped**
  (1120 baseline + 3 new: `emit_c access`,
  `interp access`, `interp access loud`, all ok),
  no flaky names. Suite and probe residue under the
  worktree removed, tree clean at closing.

## Commits and artifacts

- Checkpoint `6772a35` (interp access + emit_c
  self-declaration + dual-end pin, unproven at
  commit time; 3 files, +304/-1) on
  `ruili-c-inventory127`, then this RESULT commit.
- Bundle and df are recorded by the main session at
  its closing check, as in prior segments.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  48 (49-1; access now present). Next in muse
  74375 order: rank 21 (see inventory108 RESULT
  order table).
- resweep99 closing and ococ hello still wait for
  the user's own release.
