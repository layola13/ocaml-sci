# RESULT inventory145 — interp _Exit mirror (2026-12-21)

Segment: muse relay 74375 order, rank 38 (ococ call
frequency 0, after mkfifo; frequency-0 names run
name by name from here). One name only: _Exit.
Routine segment under the user's 2026-12-17 proactive
order and 2026-12-20 decide-it-yourself instruction;
no release prompt needed or asked.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory145`,
  branch `ruili-c-inventory145`, baseline inventory144
  head `6e825be08d28890dcf9509e4ea2fa9292bc51535`
  (mkfifo implemented, suite 1168/0, pushed/read back
  on `ruili-c-inventory144`).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-144
  (muse 72303); the main session pushes the isolation
  branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`tmp145/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probe, atexit handler registered,
buffered stdout (pipe) written before the call,
unbuffered stderr as control:

- `_Exit(42)`: rc 42, buffered stdout lost (empty),
  atexit handler did not run. The process ends at
  the call; nothing after it executes.
- Exit code keeps the low 8 bits at the wait-status
  boundary: `_Exit(300)` rc 44, `_Exit(-1)` rc 255,
  `_Exit(256)` rc 0, `_Exit(0)` rc 0.
- Identical to `_exit` on all three shapes
  (`_exit(42)` rc 42, buffer lost, no atexit);
  contrast `exit(42)` / `exit(300)`: rc 42 / 44
  (same truncation), buffered stdout flushed,
  atexit handler ran.
- Fork shape: parent buffers output, forks, child
  buffers more and calls `_Exit(7)`; parent wait
  status is exited/7, the child's copy of the
  buffered output is dropped, the parent flushes
  its own once on normal return (atexit ran once,
  in the parent).

## Implementation

- `lib/interp.ml` +36: new `"_Exit"` arm beside the
  _exit arm (inventory125), same shape: raise
  Exit_exn with the full code, so execution stops
  at the call and run_module reports the code.
  Registered divergences, all pre-existing shapes:
  the C end truncates to 8 bits at the process
  boundary where the interpreter reports the full
  code (the exit/sys_exit divergence); interpreter
  stdout and streams are unbuffered, so glibc's
  dropped-buffer half has no observable counterpart
  (the file-model registered divergence) and no
  atexit registry is reachable from SA externs,
  making _Exit, _exit and exit indistinguishable
  in the interpreter. Fork child (inventory118):
  Exit_exn reaches run_module, whose forked_child
  path ends the child with Unix._exit, so a child
  calling _Exit never resumes the host or flushes
  its copy of buffered host output.
- emit_c unchanged, measured: `_Exit` was already
  in libc_externs (no weak stub could hijack it)
  and is ISO C99, declared by the preamble
  `<stdlib.h>`; an _Exit-only program's generated
  C compiles under
  `-Werror=implicit-function-declaration` at both
  -O1 and -O2, so no self-declaration is needed
  (the exit inventory74 shape, unlike POSIX _exit
  which needed one). Windows likewise declares
  _Exit in <stdlib.h>, registered.
- `test/test_sci.ml` +34: dual-end pin beside the
  _exit pin. The print before the call lands on
  both ends (sa_print_bytes unbuffered), `_Exit(42)`
  stops execution before the second print, both
  ends rc 42 with `before` only. The buffered-drop,
  atexit and 8-bit-truncation shapes are not pinned
  because the ends diverge there by registration
  (above); they are measured in the probe instead.

## Tests

- Fail-before: minimal _Exit-only probe, interpreter
  printed `before` then rc1
  `unknown extern '_Exit'`; generated C already
  carried the stdlib.h declaration, compiled under
  `-Werror=implicit-function-declaration` and ran
  rc 42 with `before` (the loud safe-side mismatch
  was interpreter-only).
- Pass-after: same probe both ends rc 42, verbatim
  `before` (C end at both -O1 and -O2).
- Full suite: **1169 passed; 1 failed; 0 skipped**
  (1168 baseline + 2 new: `emit_c _Exit`,
  `interp _Exit`, both ok). The one failure name is
  `tls server asm 1302 mtls openssl`, the known
  flaky, unrelated to this segment. Suite and probe
  residue under the worktree removed, tree clean at
  closing.

## Commits and artifacts

- Checkpoint `29d8eb6` (interp _Exit + dual-end pin,
  unproven at commit time; 2 files, +70) on
  `ruili-c-inventory145`, then this RESULT commit.
- Bundle and df are recorded by the main session at
  its closing check, as in prior segments.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  30 (31-1; _Exit now present). Next in muse 74375
  order: _getpid (rank 39, frequency 0).
- resweep99 closing and ococ hello still wait for
  the user's own release.
