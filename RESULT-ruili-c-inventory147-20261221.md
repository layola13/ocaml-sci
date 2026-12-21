# RESULT inventory147 — interp abort mirror (2026-12-21)

Segment: muse relay 74375 order, rank 40 (ococ call
frequency 0, after _getpid; frequency-0 names run
name by name). One name only: abort.
Routine segment under the user's 2026-12-17 proactive
order and 2026-12-20 decide-it-yourself instruction;
no release prompt needed or asked.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory147`,
  branch `ruili-c-inventory147`, baseline inventory146
  head `d984f38789742feaa4d3eb70f342fdedde7f4713`
  (_getpid implemented, suite 1171/1 tls flaky,
  pushed/read back on `ruili-c-inventory146`).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-146
  (muse 72303); the main session pushes the isolation
  branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`tmp147/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39)

Independent C probe, atexit handler registered,
buffered stdout (pipe) written before the call,
unbuffered stderr as control:

- `abort()`: the process dies by SIGABRT at the
  call (shell rc 134 = 128+6), buffered stdout
  lost (empty), atexit handler did not run,
  nothing after the call executes.
- SIGABRT handler installed: the handler runs
  first and may end the process itself (measured
  handler `_exit(99)`, rc 99); if the handler
  returns, glibc still terminates by SIGABRT
  (rc 134, nothing after abort executes).
- SIGABRT ignored (SIG_IGN): still dies by
  SIGABRT, rc 134 (glibc resets the disposition).
- Fork shape: parent buffers output, forks, child
  buffers more and calls `abort()`; parent wait
  status is signaled, sig 6, the child's copy of
  the buffered output is dropped, the parent
  flushes its own once on normal return (atexit
  ran once, in the parent).

## Implementation

- `lib/interp.ml` +43: new `"abort"` arm beside the
  _Exit arm (inventory145), the
  sa_std_process_abort shape: raise
  Panic_exn (134, "abort"), so execution stops at
  the call, run_module prints the PANIC line on
  stderr and reports 128 + (134 land 0x7F) = 134,
  the SIGABRT shell code. This is the libc direct
  name, distinct from the muse 63932 abort hybrid,
  which is the weak-stub shape for unknown externs
  (diagnostic, then exit(1)); that shape is
  untouched. Registered divergences: the embedding
  host survives where the C end dies by signal (the
  panic shape generally); interpreter stdout and
  streams are unbuffered, so glibc's dropped-buffer
  half has no observable counterpart (the
  file-model registered divergence); no atexit
  registry or SIGABRT handler is reachable from SA
  externs, so the handler-runs-first shape has no
  counterpart; in a fork child (inventory118)
  Panic_exn reaches run_module, whose forked_child
  path ends the child with Unix._exit 134
  (exited/134) where glibc's child dies signaled
  by SIGABRT (sig 6).
- emit_c unchanged, measured: `abort` was already
  in libc_externs (the noreturn hijack class, no
  weak stub could hijack it) and is ISO C, declared
  by the preamble `<stdlib.h>`; an abort-only
  program's generated C compiles under
  `-Werror=implicit-function-declaration` at both
  -O1 and -O2 and dies rc 134, so no
  self-declaration is needed (the exit/_Exit shape).
  Windows likewise declares abort in <stdlib.h>,
  registered.
- `test/test_sci.ml` +42: dual-end pin beside the
  _Exit pin. The print before the call lands on
  both ends (sa_print_bytes unbuffered), `abort()`
  stops execution before the second print, both
  ends rc 134 with `before` only. The
  buffered-drop, atexit, handler, host-survival and
  fork-signaled shapes are not pinned because the
  ends diverge there by registration (above); they
  are measured in the probe instead.

## Tests

- Fail-before: minimal abort-only probe, interpreter
  printed `before` then rc1
  `unknown extern 'abort'`; generated C already
  carried the stdlib.h declaration, compiled under
  `-Werror=implicit-function-declaration` and died
  rc 134 with `before` at both -O1 and -O2 (the
  loud safe-side mismatch was interpreter-only).
- Pass-after: same probe both ends rc 134, verbatim
  `before` on stdout (interpreter adds the
  `PANIC: code=134 abort` line on stderr, the
  panic shape; C end at both -O1 and -O2).
- Full suite: **1174 passed; 0 failed; 0 skipped**
  (1171 baseline + 2 new: `emit_c abort`,
  `interp abort`, both ok; the baseline tls flaky
  passed this run, no failure names). Suite and
  probe residue under the worktree removed, tree
  clean at closing.

## Commits and artifacts

- Checkpoint `342a670` (interp abort + dual-end pin,
  unproven at commit time; 2 files, +85) on
  `ruili-c-inventory147`, then this RESULT commit.
- Local disk available 126,614,601,728 B at closing
  check. Bundle is recorded by the main session at
  its closing check, as in prior segments.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  28 (29-1; abort now present). Next in muse 74375
  order: chown (rank 41, frequency 0).
- resweep99 closing and ococ hello still wait for
  the user's own release.
