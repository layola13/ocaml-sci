# RESULT inventory78 — interp open mirror (2026-12-20)

Segment: muse relay 73044 ruling, pricing order
write->close->open->dup. This segment implements
open only (fourth in the order); dup is registered,
not implemented (verified below).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory78`,
  branch `ruili-c-inventory78`, baseline inventory77
  head `c4022c31eee85e3bc656262f73e0b9abba7d43e7`
  (close implemented, suite 1007/0). The open pricing
  section of
  `~/workspace/ocaml-sci-inventory75/RESULT-ruili-c-inventory75-20261220.md`
  is the implementation basis, followed as priced with
  two evidence corrections (access mode 3 and
  O_DIRECTORY|O_CREAT, below).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout
  (status re-read at closing: same single untracked
  RESULT); remote `ruili-c` still f7ae4a0 per the
  dispatch baseline, nothing pushed by this segment.
  Merge into ruili-c waits for the resweep99 release,
  together with inventory63-77; the dispatcher pushes
  the isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Flag mapping and unsupported bits

Flags are Linux values, truncated to i32 (the C
declared-ABI cast), mapped onto Unix.open_flag in one
Unix.openfile call, so kernel allocation (lowest free
fd), offset/aliasing and error codes are inherited,
not simulated:

| Linux flag | value | interp |
|---|---|---|
| O_RDONLY/O_WRONLY/O_RDWR | 0/1/2 | Unix.O_RDONLY/O_WRONLY/O_RDWR |
| access mode 3 | 3 | -1/EINVAL (divergence, below) |
| O_CREAT | 64 | Unix.O_CREAT |
| O_EXCL | 128 | Unix.O_EXCL |
| O_NOCTTY | 256 | Unix.O_NOCTTY |
| O_TRUNC | 512 | Unix.O_TRUNC |
| O_APPEND | 1024 | Unix.O_APPEND |
| O_NONBLOCK | 2048 | Unix.O_NONBLOCK |
| O_DSYNC | 4096 | Unix.O_DSYNC |
| O_DIRECTORY | 65536 | stat/lstat pre-check |
| O_NOFOLLOW | 131072 | lstat pre-check |
| O_CLOEXEC | 524288 | Unix.O_CLOEXEC (atomic) |
| O_SYNC/O_RSYNC | 1052672 | Unix.O_SYNC |
| sync bit alone | 1048576 | Unix.O_SYNC (kernel-normalised, measured) |

O_DIRECTORY and O_NOFOLLOW have no Unix.open_flag and
are emulated by a pre-check (the fs_open_flags shape
precedent, not its values): DIRECTORY|CREAT is
-1/EINVAL with nothing created; a non-directory target
is -1/ENOTDIR (lstat kind under NOFOLLOW, so a symlink
to a directory is ENOTDIR there); a final symlink under
NOFOLLOW is -1/ELOOP, or -1/EEXIST under CREAT|EXCL
(dangling included); a missing target falls through to
the openfile so ENOENT comes from the syscall itself.
The pre-check races a concurrent rename where the
kernel check is atomic — registered.

Unmapped bits fail loudly with Runtime_error (safe
side, registered; glibc honours or ignores every one,
probe-measured): O_ASYNC 8192, O_DIRECT 16384, the
kernel O_LARGEFILE bit 32768 (glibc's O_LARGEFILE is 0
on this 64-bit host, so a program passing the bit
named it explicitly), O_NOATIME 262144, O_PATH
2097152, O_TMPFILE 4259840, and every unknown bit
(including negative flag words).

Evidence corrections to the pricing, from host glibc
probes run this segment before modelling:

- Access mode 3 is not -1/EINVAL in glibc: the kernel
  accepts it and returns an fd that reads and writes
  EBADF (lseek/fstat still work; a directory gives
  EISDIR, a missing path ENOENT). No Unix.open_flag
  expresses it, so the priced -1/EINVAL is kept as a
  registered safe-side divergence and pinned
  interp-only, not dual-end.
- O_DIRECTORY|O_CREAT is -1/EINVAL (existing file,
  missing path and CREAT|EXCL alike) and creates
  nothing; modelled as such above.
- Errno surface probe-measured: ENOENT 2, EACCES 13
  (mode-0000 file; not suite-pinned, uid/sandbox
  shaped), EEXIST 17 (CREAT|EXCL, dangling symlink
  included), ENOTDIR 20, EISDIR 21 (write-open of a
  directory), ELOOP 40 (NOFOLLOW symlink), EINVAL 22
  (DIRECTORY|CREAT). Success leaves errno untouched
  throughout the probes.

## Implementation: open

- `lib/interp.ml` +148: open arm after close.
  Variadic: mode is read only when a third argument is
  present, defaulting to 0o666 before umask (the fopen
  shape); a 2-argument O_CREAT call is UB in C (garbage
  mode), so the defined default is a registered
  divergence, exact for every non-creating call.
  Arguments past mode are ignored, as glibc ignores
  them. Mode passes through unmasked (probe: perm -1
  and 0o777777 both land 0o5770 through Unix.openfile,
  identical to glibc). Path goes through file_cstr
  (null loud vs glibc -1/EFAULT, registered). Success
  returns the lowest free host fd, errno untouched;
  the fd is raw, not registered in fs_files, usable by
  read/write/close/dup/fdopen exactly as in C.
  Failure is -1 with the modelled errno from the
  syscall via unix_errno_code.
- `lib/emit_c.ml` +13/-6: preamble self-declaration
  `extern int open(const char *, int, ...);` when open
  is declared (the read/write/close shape, !WIN32
  guard; windows _open registered), comment updated.
  Without it the C end was an implicit declaration
  (measured); with it the probe compiles under
  -Werror=implicit-function-declaration, and both the
  2- and 3-argument calls go through the variadic
  prototype.
- `test/test_sci.ml` +279: dual-end pin (emit_c +
  interp, same line) plus two interp-only pins. The
  dual pin declares open variadic and covers:
  O_CREAT|O_WRONLY|O_TRUNC creating with mode 0600
  (perm 384 read back through sa_fs_metadata; a umask
  touching the owner bits would move it, registered),
  write and read back through the raw fd, lowest-free
  reuse after close (relational, no absolute number),
  O_APPEND, two simultaneously open fds distinct with
  reuse of the lower after both close, O_CREAT|O_EXCL
  on an existing file -1/EEXIST, missing -1/ENOENT,
  directory O_RDONLY and O_DIRECTORY success against
  O_WRONLY -1/EISDIR, O_DIRECTORY on a file and a
  file-as-directory path -1/ENOTDIR, O_NOFOLLOW on a
  symlink -1/ELOOP with the plain follow succeeding,
  O_CLOEXEC/O_NONBLOCK/O_SYNC/O_DSYNC/O_NOCTTY opens
  succeeding (the bits themselves are not observable
  without fcntl; the O_CLOEXEC mapping was verified by
  an OCaml fdinfo probe, flags 02100000 octal against
  0100002 plain), and O_TRUNC emptying the file.
  Every opened fd is closed and the temp file and link
  removed (verified absent after both probe runs);
  errno preset 42 is untouched on success. The
  interp-only pins cover access mode 3 (-1/EINVAL,
  divergence above) and the loud shapes (O_DIRECT,
  O_PATH, O_TMPFILE, O_NOATIME, kernel O_LARGEFILE
  bit, O_ASYNC, an unknown bit, negative flags, null
  path).

Registered divergences (not dual-pinned, not claimed
consistent): access mode 3 -1/EINVAL vs kernel success
with an EBADF fd; unmapped flag bits loud vs glibc
honouring/ignoring them; 2-argument O_CREAT defined
0o666 default vs C UB (probe under umask 022: created
perm 644, the 0666-before-umask shape); null path loud
vs -1/EFAULT; DIRECTORY/NOFOLLOW pre-check rename
race; windows has no open declaration in the preamble
guard.

## dup: not implemented, verified

No `"dup" ->` arm exists in lib/interp.ml (grep; only
the new `"open" ->` arm); dup remains an unknown
extern in the interpreter and true libc on the emit_c
end, priced in inventory75. It is the last name in
the pricing order; libm after the fd family.

## Verification

- Fail-before: probe interpreter rc1
  `unknown extern 'open'`; generated C failed
  -Werror=implicit-function-declaration (implicit
  open), and without -Werror ran rc0 with the probe's
  expected line (so the expected line, including
  reuse=1, is glibc-measured, not modelled). Host
  glibc boundary measurements (flag values, errno
  surface, access mode 3, DIRECTORY|CREAT, NOFOLLOW
  orderings, mode masking, unknown-bit acceptance)
  taken with small C probes before modelling, plus an
  OCaml probe for Unix.openfile cloexec/perm shapes.
- Pass-after: minimal probe both ends rc0, identical
  line `fdp=1 w=5 c=0 reuse=1 n=5 b0=104 b4=111 eof=0
  c2=0 rm=0 e=42,42`; C probe now compiles under
  -Werror=implicit-function-declaration. Dual pin
  probe both ends rc0, identical line `fdp=1 w=5 c=0
  reuse=1 n=5 b0=104 b4=111 eof=0 c2=0 perm=384 w2=1
  n2=6 b5=33 same=0 reuseA=1 excl=-1 enoent=-1 dirp=1
  dirw=-1 filedir=-1 notdir=-1 sl=0 nofollow=-1
  followp=1 cloexp=1 nonblockp=1 syncp=1 dsyncp=1
  nocttyp=1 n3=0 rm=0 e=42,42,17,2,42,21,20,20,40,42`,
  temp files absent afterwards. Interp-only probe:
  acc3=-1/22, DIRECTORY|CREAT=-1/22 with nothing
  created, 2-argument O_CREAT created perm 644 under
  umask 022; each unmapped flag word and the null
  path raised the loud error.
- Full suite, first run: **1011 passed; 0 failed;
  0 skipped** (1007 + 4 new pins, `emit_c open` /
  `interp open` / `interp open accmode3` /
  `interp open loud` all ok). No flaky failure this
  segment, no rerun needed.

## Commits

- checkpoint `7efe0124d33bae82a22c15ffce427ed929088c2e`
  (interp open + emit_c variadic decl + dual-end and
  interp-only pins, committed before the long suite
  run, unproven at commit time; 3 files, +440/-6)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 97
(98 - 1; recounted by dispatch-arm extraction:
libc 172, missing 97, dup still missing).
Next by the pricing order is dup, the last fd-family
name; libm after the fd family. resweep99 closing and
ococ hello still await the user's own release.
