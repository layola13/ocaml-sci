# RESULT inventory118 — interp fork mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 11,
fork (freq 37), after unlink (inventory117).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory118`,
  branch `ruili-c-inventory118`, baseline inventory117
  head `e8dbd9de2beb76f84e0d00994374c0dcf63cae14`
  (unlink implemented, suite 1101/0; the 68-name
  ordered table is in the inventory108 RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-117. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- The parent gets the child's positive pid, the child
  gets 0, errno untouched in both.
- Child memory is a copy: the child sets var=99 and
  _exit(42)s, the parent still reads var=7.
- waitpid reaps the child by pid with raw status
  10752 (42<<8), errno untouched.

## Implementation

- `lib/interp.ml`: fork arm beside unlink. One
  `Unix.fork`, the same syscall, so the shape mirrors
  by construction. Failure is -1 with the syscall's
  errno (EAGAIN/ENOMEM) via unix_errno_code, no child
  created. The child is a copy of the interpreter
  process, so it must never fall back into the
  embedding host (that would duplicate the host, e.g.
  the test suite): a new `forked_child` flag on the
  interp state is set in the child copy only, and
  `run_module` _exits the child with the program's
  code on main return, exit/sys_exit (Exit_exn),
  panic and runtime error alike — the C process
  boundary. _exit also means the child never flushes
  its copy of buffered host output.
- Registered divergences: a fork reached through
  call_named/call_function (no run_module boundary)
  still duplicates the host on child return; only the
  calling thread survives in the child (POSIX, host
  OCaml threads not restarted); buffered host stdout
  is not flushed before the fork; interpreter printf
  is an unbuffered callback into the child's own copy
  of the host sink, so child printf output is lost
  where C writes the real stdout (child write(1,...)
  on the raw fd does reach it, shared offset
  included); atexit handlers not modelled (none
  reachable, the exit shape). Windows has no fork,
  registered.
- `lib/emit_c.ml` +11/-1: fork was already in
  libc_externs but no preamble header declared it
  (implicit, measured; the proc helper chunk's own
  declaration only arrives with an sa_proc_* name);
  emit_c now self-declares `extern int fork(void);`
  under the !_WIN32 guard beside unlink, compatible
  with the chunk's identical declaration.
- `test/test_sci.ml` +134: dual-end pin. The program
  forks twice: the first child stores 99 over the
  parent's 7 and exit(42)s, the second child returns
  43 from main; the parent checks pid positivity,
  waitpid identity, raw statuses 10752/11008, errno
  42 at both forks, and that its 7 survived.

## Verification

- Fail-before: minimal fork probe interpreter rc1
  `unknown extern 'fork'`; generated C had no fork
  declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of fork).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `pos=1 st=10752 e=42` (C end
  -O1/-O2); generated C now carries the
  self-declaration and compiles under
  -Werror=implicit-function-declaration.
- Full suite: **1103 passed; 0 failed; 0 skipped**
  (1103 total = 1101 baseline + 2 new: `emit_c
  fork`, `interp fork`, both ok). Suite/probe residue
  under the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `70eff99` (full hash in the segment
  report; interp fork + emit_c self-declaration +
  dual-end pin, unproven at commit time; 3 files,
  +233/-11) on `ruili-c-inventory118`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 57
(58 - 1; fork now present). Next name in the
muse 74375 order: **isatty** (rank 12, freq 36).
resweep99 closing and ococ hello still await the
user's own release.
