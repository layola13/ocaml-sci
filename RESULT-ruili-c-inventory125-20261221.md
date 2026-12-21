# RESULT inventory125 — interp _exit mirror (2026-12-21)

Segment: muse relay 74375 order, rank 18 (ococ call
frequency 18, after lstat). One name only: _exit.
Routine segment under the user's 2026-12-17 proactive
order and 2026-12-20 decide-it-yourself instruction;
no release prompt needed or asked.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory125`,
  branch `ruili-c-inventory125`, baseline inventory124
  head `2026d3fa7ad3238e07d5e62be527b3e69b38a452`
  (lstat implemented, suite 1116/0, pushed/read back
  on `ruili-c-inventory124`).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-124
  (muse 72303); the main session pushes the isolation
  branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`tmp125/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probe, atexit handler registered,
buffered stdout (pipe) written before the call,
unbuffered stderr as control:

- `_exit(42)`: rc 42, buffered stdout lost (empty),
  atexit handler did not run. The process ends at
  the call; nothing after it executes.
- Exit code keeps the low 8 bits at the wait-status
  boundary: `_exit(300)` rc 44, `_exit(-1)` rc 255,
  `_exit(256)` rc 0, `_exit(0)` rc 0.
- Contrast `exit(42)` / `exit(300)`: rc 42 / 44 (same
  truncation), buffered stdout flushed, atexit
  handler ran. `_Exit(42)` matches `_exit` on all
  three shapes (rc 42, buffer lost, no atexit);
  _Exit itself is a later name, not implemented
  here.

## Implementation

- `lib/interp.ml` +28: new `"_exit"` arm beside the
  exit arm (inventory74), same shape: raise Exit_exn
  with the full code, so execution stops at the call
  and run_module reports the code. Registered
  divergences, all pre-existing shapes: the C end
  truncates to 8 bits at the process boundary where
  the interpreter reports the full code (the
  exit/sys_exit divergence); interpreter stdout and
  streams are unbuffered, so glibc's dropped-buffer
  half has no observable counterpart (the
  file-model registered divergence) and no atexit
  registry is reachable from SA externs, making
  _exit and exit indistinguishable in the
  interpreter. Fork child (inventory118):
  Exit_exn reaches run_module, whose forked_child
  path ends the child with Unix._exit, so a child
  calling _exit never resumes the host or flushes
  its copy of buffered host output.
- `lib/emit_c.ml` +13/-1: `_exit` added to the
  declaration gate list and self-declared
  `extern void _exit(int);` beside setsockopt
  (POSIX name, no ISO C declaration; stdlib.h
  declares _Exit, not _exit). The proc helper
  chunk's identical declaration beside it is
  compatible. Windows declares _exit in
  <process.h>, already included in the preamble,
  registered. `_exit` was already in libc_externs,
  so no weak stub could hijack it.
- `test/test_sci.ml` +33: dual-end pin beside the
  exit pin. The print before the call lands on both
  ends (sa_print_bytes unbuffered), `_exit(42)`
  stops execution before the second print, both
  ends rc 42 with `before` only. The buffered-drop,
  atexit and 8-bit-truncation shapes are not pinned
  because the ends diverge there by registration
  (above); they are measured in the probe instead.

## Tests

- Fail-before: minimal _exit-only probe, interpreter
  printed `before` then rc1
  `unknown extern '_exit'`; generated C had no
  _exit declaration and failed
  `-Werror=implicit-function-declaration` (implicit
  declaration of _exit).
- Pass-after: same probe both ends rc 42, verbatim
  `before` (C end at both -O1 and -O2); generated C
  now carries the self-declaration and compiles
  under `-Werror=implicit-function-declaration`.
- Full suite: **1118 passed; 0 failed; 0 skipped**
  (1116 baseline + 2 new: `emit_c _exit`,
  `interp _exit`, both ok), no flaky names. Suite
  and probe residue under the worktree removed,
  tree clean at closing.

## Commits and artifacts

- Checkpoint `fb7de3c` (interp _exit + emit_c
  self-declaration + dual-end pin, unproven at
  commit time; 3 files, +73/-1) on
  `ruili-c-inventory125`, then this RESULT commit.
- Bundle and df are recorded by the main session at
  its closing check, as in prior segments.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  50 (51-1; _exit now present). Next in muse 74375
  order: tcsetattr (rank 19, frequency 18).
- resweep99 closing and ococ hello still wait for
  the user's own release.
