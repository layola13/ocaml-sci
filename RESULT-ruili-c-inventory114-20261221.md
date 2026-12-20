# RESULT inventory114 — interp dup2 mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 7,
dup2 (freq 68), after stat (inventory113).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory114`,
  branch `ruili-c-inventory114`, baseline inventory113
  head `83bcbed9da5472ad4a695d4c94fcdc2061c6584c`
  (stat implemented, suite 1090/1 tls flaky; the
  68-name ordered table is in the inventory108
  RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-113. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- Success onto an open fd: returns newfd, errno 42
  untouched, newfd's old description atomically
  closed; the alias shares the open file description
  (write via newfd advances the shared offset, read
  via oldfd then returns 0/EOF).
- `dup2(fd, fd)` on an open fd: returns fd, errno
  untouched. On a closed/invalid number
  (`dup2(9999, 9999)`): -1/EBADF (9).
- Bad oldfd onto a valid newfd: -1/EBADF, newfd
  untouched on its old description.
- Negative newfd and newfd 1<<20 (RLIMIT_NOFILE
  4096): both -1/EBADF. Negative oldfd: -1/EBADF.
- FD_CLOEXEC is cleared on newfd even when both
  ends had it set. Onto a closed number: returns
  that number, errno untouched.
- OCaml side measured separately: `Unix.dup2`
  short-circuits the same-number case without
  validating (`dup2 9999 9999` succeeds), while
  negative/huge newfd raise EBADF as in glibc.

## Implementation

- `lib/interp.ml` +69: dup2 arm beside dup. Both
  numbers truncate to i32 first (the dup shape);
  one `Unix.dup2 ~cloexec:false` (glibc clears
  FD_CLOEXEC on newfd, measured; OCaml's default
  would set it), success returns newfd with errno
  untouched, failure returns -1 with the modelled
  errno via unix_errno_code and leaves newfd on its
  old description. The same-number case is
  validated with `Unix.fstat` first, since
  `Unix.dup2` would silently succeed on a closed
  number where glibc returns -1/EBADF; an open
  same-number fd returns itself unchanged. The
  result is a raw fd registered in no table (the
  open/dup/socket shape); close's stale-handle scan
  keys on the number being closed. dup2 onto 0/1/2
  replaces the host stream description raw (capture
  visibility registered, the dup alias shape, not
  pinned); dup2 onto a stream's fileno number
  replaces its description under the FILE, both
  ends kernel-shaped, registered not pinned.
  Windows has _dup2, no dup2, registered.
- `lib/emit_c.ml` +10/-1: dup2 was already in
  libc_externs but no preamble header declared it
  (the proc and tui helper chunks' own declarations
  only arrive with their sa_* names), so a dup2-only
  program's generated C carried an implicit
  declaration (measured under
  -Werror=implicit-function-declaration). emit_c now
  self-declares `extern int dup2(int, int);` beside
  dup (the proc/tui chunks' identical declarations
  beside it are compatible; Windows has _dup2,
  registered).
- `test/test_sci.ml` +238: dual-end pin (emit_c +
  interp, same line). The pin covers onto-open with
  shared offset, same-open, same-bad, bad-old with
  newfd still readable on its old description,
  negative and huge newfd, negative oldfd,
  onto-closed, i32-truncated oldfd, and double
  close, with errno read back at each step.

## Verification

- Fail-before: minimal dup2 probe interpreter rc1
  `unknown extern 'dup2'`; generated C had no dup2
  declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of dup2).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `r=1`; generated C now carries
  the self-declaration and compiles under
  -Werror=implicit-function-declaration.
- Full suite: **1093 passed; 0 failed; 0 skipped**
  (1093 = 1091 baseline total + 2 new: `emit_c
  dup2`, `interp dup2`, both ok; the inventory113
  tls flaky passed this run). Suite/probe residue
  under the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `171f9a2` (full hash in the segment
  report; interp dup2 + emit_c self-declaration +
  dual-end pin, unproven at commit time; 3 files,
  +317/-1) on `ruili-c-inventory114`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 61
(62 - 1; dup2 now present). Next name in the
muse 74375 order: **getpid** (rank 8, freq 62).
resweep99 closing and ococ hello still await the
user's own release.
