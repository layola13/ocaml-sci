# RESULT inventory111 — interp waitpid mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 4,
waitpid (freq 97), after gettimeofday (inventory108),
mkdir (inventory109) and pipe (inventory110).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory111`,
  branch `ruili-c-inventory111`, baseline inventory110
  head `58abd92590e029033b37609b1bb2939275d70450`
  (pipe implemented, suite 1083/0; the 68-name
  ordered table is in the inventory108 RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-110. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- No children: waitpid(-1, &st, WNOHANG) = -1/ECHILD
  (10), status untouched (-777). A non-child pid (1)
  likewise -1/ECHILD, status untouched.
- Invalid options 0x10000000 and 4, with no child:
  -1/EINVAL (22), status untouched, so options are
  validated before the child check.
- Child _exit(3): returns the child pid, errno 42
  untouched, status 768 (3 << 8). Waiting on the same
  pid again: -1/ECHILD, status untouched.
- NULL status pointer: returns the child pid, errno
  untouched.
- WNOHANG on a running child: 0, errno and status
  untouched; after SIGKILL the blocking wait returns
  the pid with status 9.
- Stopped child under WUNTRACED: status 4991
  (0x7f | 19 << 8); a second WNOHANG|WUNTRACED returns
  0, status untouched; after SIGCONT, WCONTINUED
  returns the pid with status 65535 (0xffff), and the
  later exit is reaped normally.
- pid 0, -getpgrp(), and -1 each reap the matching
  child with its exit status.
- Wild status pointer (0x12345) with a ready child:
  -1/EFAULT (14) and the child is still reaped (the
  next wait is -1/ECHILD); with a running child under
  WNOHANG it returns 0.
- __WALL (0x40000000) is accepted. A SIGABRT child
  reports status 6 here (no core-dump bit set).

## Implementation

- `lib/interp.ml` +110: waitpid arm beside pipe. Pid
  and options are truncated to i32 first. Options
  outside WNOHANG|WUNTRACED|WCONTINUED|__WNOTHREAD|
  __WALL|__WCLONE fail -1/EINVAL before any child
  check, status untouched. A non-NULL status pointer
  is validated before the syscall (non-pointer
  Runtime_error, wild block Panic 105, negative or
  past-cap offset Panic 101) so a trapping store can
  never reap a child whose status is then lost; NULL
  is accepted and stores nothing. Then one
  `Unix.waitpid` with WNOHANG/WUNTRACED as given --
  pid 0, -1, and -pgid pass through to the kernel
  exactly as in C (measured in OCaml too). Success
  returns the child pid, errno untouched, and stores
  the raw status from proc_raw_of_status (exit code
  << 8, signal number, 0x7f | stop signal << 8);
  WNOHANG with nothing ready returns 0 untouched;
  failure returns -1 with the syscall's modelled
  errno via unix_errno_code (ECHILD/EINTR), status
  untouched. Registered divergences: OCaml has no
  WCONTINUED flag, so that bit and the GNU
  clone/thread bits are accepted and ignored (a
  continued child is not reported; the interpreter
  never creates clone children); the raw status
  carries no core-dump bit (0x80); a wild status
  pointer follows the loud trap instead of glibc
  -1/EFAULT with the child reaped, the pipe
  safe-side shape. Reaping a child spawned through
  the sa_std_process_* core names is the caller's own
  act, exactly as in C: the core handle's later wait
  then has no child. Windows has no waitpid,
  registered.
- `lib/emit_c.ml` +11/-1: waitpid was already in
  libc_externs but no preamble header declared it
  (the proc helper chunk's declaration only arrives
  with an sa_std_process_* name), so a waitpid-only
  program's generated C carried an implicit
  declaration (measured under
  -Werror=implicit-function-declaration). emit_c now
  self-declares `extern int waitpid(int, int *, int);`
  beside setsid (compatible with the proc chunk's
  identical declaration; Windows has no waitpid,
  registered).
- `test/test_sci.ml` +233: dual-end pin (emit_c +
  interp, same line) plus interp loud wild-status
  check. Children are spawned through the core
  sa_std_process_spawn/child_id names (fork has no
  interp arm) and waited on by specific pid only, so
  the interp end never reaps suite children:
  /bin/false reaped blocking (return = pid, status
  256, errno 42), the same pid again -1/ECHILD (10)
  with status untouched, invalid options 4
  -1/EINVAL (22) with status untouched, /bin/sleep
  WNOHANG 0 with errno/status untouched then core
  send_signal 9 and a blocking reap (status 9), a
  second /bin/false reaped with a NULL status
  pointer; every core handle is closed by the pin.
  WUNTRACED/WCONTINUED and the pid 0/-1/-pgid forms
  are C-probe measured only (the group/any forms
  would reap suite children; WCONTINUED is the
  registered ignore above).

## Verification

- Fail-before: minimal waitpid probe interpreter rc1
  `unknown extern 'waitpid'`; generated C had no
  waitpid declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of waitpid).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `r=-1 e=10 st=-777` (C end at
  both -O1 and -O2); generated C now carries the
  self-declaration and compiles under
  -Werror=implicit-function-declaration. The pin
  source alone also ran both ends rc0,
  byte-identical `fails=0 e=42,10,22,42,42,42`
  (C end at -O1 and -O2) before the full suite.
- Full suite: **1086 passed; 0 failed; 0 skipped**
  (1086 = 1083 baseline + 3 new: `emit_c waitpid`,
  `interp waitpid`, `interp waitpid loud`; no flaky
  failure this run). Suite/probe residue under the
  worktree cleaned, tree clean at closing.

## Commits

- checkpoint `27eb667135a16dfecf3b3d3982cce065bbef3e57`
  (interp waitpid + emit_c self-declaration +
  dual-end pin, unproven at commit time; 3 files,
  +354/-1) on `ruili-c-inventory111`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 64
(65 - 1; waitpid now present). Next name in the
muse 74375 order: **kill** (rank 5, freq 85).
resweep99 closing and ococ hello still await the
user's own release.
