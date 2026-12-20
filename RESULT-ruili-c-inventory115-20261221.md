# RESULT inventory115 — interp getpid mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 8,
getpid (freq 62), after dup2 (inventory114).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory115`,
  branch `ruili-c-inventory115`, baseline inventory114
  head `fd6f8113fc197178dabde47c8a8be8fcfd5890ca`
  (dup2 implemented, suite 1093/0; the 68-name
  ordered table is in the inventory108 RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-114. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- `getpid()` returns the calling process's pid,
  always positive, the same value on repeated calls,
  errno 42 untouched both times.
- `kill(pid, 0)` on the returned pid succeeds
  (returns 0, errno untouched): the identity is a
  live process, the caller itself.
- It never fails and sets no errno.

## Implementation

- `lib/interp.ml` +25: getpid arm beside dup2. One
  `Unix.getpid ()` on the host process, returned as
  VInt, errno untouched, no failure path. Under the
  interpreter the identity is the interpreter
  process's own pid, exactly as the C end's is the
  generated program's; the pin therefore checks
  positivity, stability, existence via kill(pid, 0),
  and distinctness from a spawned child's pid rather
  than a fixed number. Windows has _getpid,
  registered.
- `lib/emit_c.ml` +11/-1: getpid was already in
  libc_externs but no preamble header declared it
  (the task helper chunk's guarded <unistd.h> only
  arrives with an sa_task_* name), so a getpid-only
  program's generated C carried an implicit
  declaration (measured under
  -Werror=implicit-function-declaration). emit_c now
  self-declares `extern int getpid(void);` beside
  dup2 (the proc helper chunk's identical declaration
  beside it is compatible; Windows has _getpid,
  registered).
- `test/test_sci.ml` +135: dual-end pin (emit_c +
  interp, same line). The pin covers positivity,
  repeated-call stability, kill(pid, 0) existence,
  stability across a core spawn, distinctness from
  the spawned child's pid, and the child reaped by
  waitpid (status 15), with errno read back at each
  step; the core handle is closed by the pin.

## Verification

- Fail-before: minimal getpid probe interpreter rc1
  `unknown extern 'getpid'`; generated C had no
  getpid declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of getpid).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `pos=1 e=42` (C end -O1/-O2);
  generated C now carries the self-declaration and
  compiles under -Werror=implicit-function-declaration.
- Full suite: **1095 passed; 0 failed; 0 skipped**
  (1095 = 1093 baseline total + 2 new: `emit_c
  getpid`, `interp getpid`, both ok). Suite/probe
  residue under the worktree cleaned, tree clean at
  closing.

## Commits

- checkpoint `5d55be3` (full hash in the segment
  report; interp getpid + emit_c self-declaration +
  dual-end pin, unproven at commit time; 3 files,
  +171/-1) on `ruili-c-inventory115`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 60
(61 - 1; getpid now present). Next name in the
muse 74375 order: **chmod** (rank 9, freq 52).
resweep99 closing and ococ hello still await the
user's own release.
