# RESULT inventory112 — interp kill mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 5,
kill (freq 85), after waitpid (inventory111).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory112`,
  branch `ruili-c-inventory112`, baseline inventory111
  head `14809ea1ac95c09defec143e434960976b23989c`
  (waitpid implemented, suite 1086/0; the 68-name
  ordered table is in the inventory108 RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-111. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- Child sig 0: 0, errno 42 untouched. Child SIGTERM:
  0, errno untouched, wait status 15. Sig 0 on the
  reaped pid: -1/ESRCH (3). A zombie child still
  counts as existing: sig 0 and SIGKILL both 0.
- Nonexistent pid 999999 sig 0: -1/ESRCH. Signal
  validity is checked after existence:
  kill(999999, 999), kill(999999, -1), and
  kill(999999, 65) are all -1/ESRCH, while an
  existing child with sig 999, 65, or -1 is
  -1/EINVAL (22).
- Sig 1..64 all deliver, the glibc-reserved 32/33
  included (child dies by them, status 32/33);
  65 and 128 are -1/EINVAL on an existing target.
- pid 0 (own group), -1 (every process), and
  -getpgrp() with sig 0 all return 0; -999999 is
  -1/ESRCH; pid 0 / -1 with sig 999 are -1/EINVAL.
- EPERM not measurable here (suite runs as root;
  kill(1, 0) returns 0).
- OCaml check: `Unix.kill` passes raw positive
  signal numbers through (15 kills, 999/65 raise
  EINVAL, nonexistent raises ESRCH even with sig
  999), but a negative number is read as an abstract
  Sys signal (`Unix.kill pid (-1)` delivers SIGHUP),
  so the interpreter must guard negative sig itself.

## Implementation

- `lib/interp.ml` +62: kill arm beside waitpid.
  Pid and sig are truncated to i32 first. One
  `Unix.kill` on the host process -- pid 0, -1, and
  -pgid pass through to the kernel exactly as in C;
  success returns 0, errno untouched; failure
  returns -1 with the syscall's modelled errno via
  unix_errno_code (ESRCH/EPERM/EINVAL). A negative
  sig first probes existence with sig 0 and then
  fails -1/EINVAL, preserving the measured
  ESRCH-before-EINVAL order (and never letting
  OCaml read it as an abstract Sys signal); sig
  > 64 passes through and the kernel keeps the
  same order. Signalling the caller's own group or
  every process is the caller's own act, exactly
  as in C. Windows has no kill, registered.
- `lib/emit_c.ml` +10/-1: kill was already in
  libc_externs but no preamble header declared it
  (the proc helper chunk's declaration only arrives
  with an sa_std_process_* name), so a kill-only
  program's generated C carried an implicit
  declaration (measured under
  -Werror=implicit-function-declaration). emit_c now
  self-declares `extern int kill(int, int);` beside
  waitpid (compatible with the proc chunk's
  identical declaration; Windows has no kill,
  registered).
- `test/test_sci.ml` +167: dual-end pin (emit_c +
  interp, same line). The pin spawns /bin/sleep
  through the core sa_std_process_spawn/child_id
  names and signals that specific pid only: sig 0
  (0, errno 42), sig 999 and -1 (-1/EINVAL), a
  nonexistent pid sig 0/999/-1 (all -1/ESRCH, the
  existence-before-validity order), SIGTERM (0,
  errno 42) then waitpid reaps it (status 15), and
  sig 0 on the reaped pid (-1/ESRCH); the core
  handle is closed by the pin. The group /
  every-process forms and the reserved 32/33
  delivery are C-probe measured only (the group
  forms would signal suite processes); EPERM is
  not pinned (root).

## Verification

- Fail-before: minimal kill probe interpreter rc1
  `unknown extern 'kill'`; generated C had no kill
  declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of kill).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `r=-1 e=3` (C end at both
  -O1 and -O2); generated C now carries the
  self-declaration and compiles under
  -Werror=implicit-function-declaration.
- Full suite: **1088 passed; 0 failed; 0 skipped**
  (1088 = 1086 baseline + 2 new: `emit_c kill`,
  `interp kill`; no flaky failure this run; one
  earlier suite run was interrupted by a runtime
  restart at 803 ok and was rerun in full).
  Suite/probe residue under the worktree cleaned,
  tree clean at closing.

## Commits

- checkpoint `344d04f70d00d07d1cb1d5292422d3a2cf4c2c3c`
  (interp kill + emit_c self-declaration +
  dual-end pin, unproven at commit time; 3 files,
  +239/-1) on `ruili-c-inventory112`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 63
(64 - 1; kill now present). Next name in the
muse 74375 order: **stat** (rank 6, freq 74).
resweep99 closing and ococ hello still await the
user's own release.
