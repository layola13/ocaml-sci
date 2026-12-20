# RESULT inventory82 — interp link mirror (2026-12-20)

Segment: muse relay 73199 ruling, census order
continued: rmdir (inventory80) and socket
(inventory81) done, then link; select/accept next,
libm deferred. This segment implements link only.
symlink/select/accept verified armless in
lib/interp.ml (no dispatch arm for any of the three,
grep clean) and registered only, not implemented --
symlink is a different name and was not expanded;
libm untouched.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory82`,
  branch `ruili-c-inventory82`, baseline inventory81
  head `29fc2476ec4ca6bc58fb8c4fe87e4f5d7a274d97`
  (socket implemented, suite 1020/0), created with
  git worktree add from the inventory81 worktree.
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout
  (status re-read at closing: same single untracked
  RESULT); remote `ruili-c` still f7ae4a0 per the
  dispatch baseline, nothing pushed by this segment.
  Merge into ruili-c waits for the resweep99 release,
  together with inventory63-81; the dispatcher pushes
  the isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: link

- `lib/interp.ml` +52: link arm after socket. One
  Unix.link on the two file_cstr paths, the rename
  shape. Success creates a hard link (same inode,
  nlink 2, content shared both ways, the name
  outlives removing the original), returns 0, errno
  untouched, absolute and relative spellings alike.
  Failure returns -1 with the modelled errno from
  the syscall via unix_errno_code. Semantics
  measured on the host glibc with a C probe before
  implementing (errno preset 42 throughout):
  existing destination (file, the source itself, a
  directory, a dangling symlink) -1/EEXIST (17);
  missing source, missing destination parent, either
  empty string and a trailing-slash new destination
  -1/ENOENT (2); directory source (plain, trailing
  slash and "." alike) -1/EPERM (1); a path through
  a regular file on either side and a trailing-slash
  file source -1/ENOTDIR (20); across filesystems
  (/tmp st_dev 90 to /dev/shm st_dev 87) -1/EXDEV
  (18); past PATH_MAX -1/ENAMETOOLONG (36);
  EACCES/EMLINK/ENOSPC/EROFS likewise via the same
  syscall. A symlink source is not dereferenced on
  Linux: the new name is a hard link to the symlink
  itself (is_symlink, its own inode, nlink 2),
  dangling and self-loop sources alike, and a fifo
  source succeeds -- all measured, the same syscall
  here. No unsupported shape returns a silent wrong
  value: everything is the one syscall.
- `lib/emit_c.ml` +7/-5: preamble self-declaration
  `extern int link(const char *, const char *);`
  when link is declared (the rmdir/socket shape,
  !WIN32 guard; windows has no link declaration,
  registered). Without it the C end was an implicit
  declaration whenever no sa_fs_* name pulled in the
  fs helper chunk's own identical declaration
  (measured on a minimal link-only probe); with it
  the probe compiles under
  -Werror=implicit-function-declaration, and the
  self-declaration beside the chunk's prototype
  (when an sa_fs_* name is declared) is compatible.
  link was already in the weak-stub hijack-exclusion
  list (fs segment three), so no stub ever shadowed
  it.
- `test/test_sci.ml` +339: one dual-end pin (emit_c +
  interp, same line) plus one loud check. Success
  with errno at the preset 42: same inode, nlink
  2,2, content read through the new name, appended
  through it and read back through the original
  (hello!), and the new name still reads hello!
  after the original is removed. Sixteen failure
  shapes pinned -1 with modelled errno: existing
  destination file/itself/directory/dangling-symlink
  EEXIST; missing source (no destination created),
  missing destination parent, empty source, empty
  destination and trailing-slash new destination
  ENOENT; directory source plain/trailing-slash/"."
  EPERM; through-a-file on either side and
  trailing-slash file source ENOTDIR; /tmp to
  /dev/shm EXDEV (no destination created; different
  filesystems on this host, measured st_dev 90 vs
  87). Symlink source not dereferenced (destination
  is_symlink, nlink 2, inode differs from the target
  file), dangling source likewise. Relative source
  and destination under a chdir to /tmp succeed,
  cwd restored. Every created file, link and
  directory is removed by the pin itself; nothing
  left in /tmp or /dev/shm (verified after both
  probe runs).

## Registered divergences

Not dual-pinned, not claimed consistent: NULL and
wild paths return -1/EFAULT (14) in glibc
(kernel-validated copy, measured for both
arguments) where here they follow the file_cstr
loud trap (null string Runtime_error, pinned loud;
wild block Panic in block_bytes), the same safe-side
divergence as rmdir/chdir. A self-loop symlink
source and a fifo source succeed in glibc and are
the same syscall here but are not pinned (no fifo
creation on either end); ENAMETOOLONG past PATH_MAX
is probe-measured only. Windows has no link
declaration in the preamble guard. symlink, select
and accept remain unimplemented names.

## Verification

- Fail-before: pin interpreter rc1
  `unknown extern 'link'`; generated C for a minimal
  link-only probe failed
  -Werror=implicit-function-declaration (implicit
  link, no declaration in the file), and without
  -Werror ran rc0 r=-1; the full pin's C end ran
  rc0 with the pin's expected line, so the expected
  line is glibc-measured, not modelled. The
  standalone glibc probe readings are in the
  implementation section above.
- Pass-after: probe both ends rc0, identical line
  `mk=0 r1=0 nl=2,2 same=1 rd=hello rd2=hello!
  r2=-1 r3=-1 r4=-1 r5=-1 gnull=1 r6=-1 r7=-1 r8=-1
  r9=-1 r10=-1 r11=-1 r12=-1 r13=-1 r14=-1 sl=0,0
  r15=0 symdst=1,2 neq=1 r16=0 dangdst=1 r17=-1
  r18=-1 xnull=1 r19=0 r20=-1 r21=-1 restore=0
  rm1=0 rd3=hello! rm2=0 rm3=0
  e=42,17,17,17,2,2,1,2,2,20,20,20,2,1,42,42,17,18,
  42,17,1`; the minimal probe's generated C now
  carries the preamble declaration at line 43 and
  compiles under -Werror=implicit-function-declaration,
  both ends r=-1 on a missing source.
- Full suite, first run: **1023 passed; 0 failed;
  0 skipped** (1020 + 3 new pins, `emit_c link` /
  `interp link` / `interp link loud` all ok).
  No flaky failure this segment, no rerun needed.
  Suite and probe residue under the worktree
  cleaned, tree clean at closing.

## Commits

- checkpoint `02a955286ec95a22f32ecf5b66b8f67c79b65beb`
  (interp link + emit_c decl + dual-end pin,
  committed before the long suite run, unproven at
  commit time; 3 files, +398/-5)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 93
(94 - 1; link now present, symlink/select/accept
verified still armless). Next per muse 73199 census
order: select, then accept; libm family (22 names)
stays deferred. resweep99 closing and ococ hello
still await the user's own release.
