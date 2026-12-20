# RESULT inventory85 — interp setsid mirror (2026-12-20)

Segment: muse relay 73199 census order continued:
rmdir (inventory80), socket (inventory81), link
(inventory82), select (inventory83) and accept
(inventory84) done, then setsid; libm deferred. This
segment implements setsid only; libm untouched.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory85`,
  branch `ruili-c-inventory85`, baseline inventory84
  head `4dc15a66cc4b7929b94de64341fc12974d2c6742`
  (accept implemented, suite 1028/1 tls flaky).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-84; the dispatcher pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: setsid

- `lib/interp.ml` +36: setsid arm after accept. One
  Unix.setsid on the host process; the session change
  is real and irreversible, exactly as in the C end.
  Semantics measured on the host glibc with a C probe
  before implementing (errno preset 42): a non-leader
  caller creates a new session, becomes its leader,
  and returns its pid (= the new pgid), errno
  untouched; a process-group leader (including the
  same caller on a second call) fails -1 with errno
  EPERM 1 and keeps its session. Failure errno comes
  from the modelled Unix error code.
- `lib/emit_c.ml` +5/-1: preamble self-declaration
  `extern int setsid(void);` when setsid is declared
  (!WIN32 guard; windows has no setsid declaration in
  the preamble guard, registered). Without it the C
  end was an implicit declaration whenever no
  process-helper name pulled in that chunk's
  <unistd.h> and its identical prototype (measured on
  a minimal setsid-only probe under
  -Werror=implicit-function-declaration); the chunk's
  identical prototype beside it is the precedent for
  compatibility.
- `test/test_sci.ml` +64: one dual-end pin (emit_c +
  interp, same line). The pin is relation-shaped: eq
  pins the first return to sa_std_process_id with
  errno preset 42 untouched, then the second call
  fails -1/EPERM. Both ends start as non-leaders: the
  C end is a fresh subprocess, and the interpreter
  end runs in a forked child (its pid differs from
  the suite's process group), so the suite process
  keeps its own session.

## Registered divergences

Not dual-pinned, not claimed consistent: an
interpreter caller that is already a process-group
leader takes the same -1/EPERM path (C-probe measured
shape, second call in the pin); windows has no
setsid declaration in the preamble guard. accept4
remains an unimplemented name.

## Verification

- Fail-before: pin interpreter rc1 `unknown extern
  'setsid'`; generated C rc0 with the pin's expected
  line `eq=1 e1=42 r2=-1 e2=1` (the process-helper
  chunk declared setsid beside sa_std_process_id); a
  minimal setsid-only probe's generated C failed
  -Werror=implicit-function-declaration. The
  standalone glibc probe readings are in the
  implementation section above.
- Pass-after: probe both ends rc0, byte-identical
  line; minimal probe compiles under
  -Werror=implicit-function-declaration and runs rc0.
  Full suite first run: **1031 passed; 0 failed;
  0 skipped** (1028 + 2 new pins, `emit_c setsid` /
  `interp setsid` both ok, the tls flaky passed this
  run). Suite and probe residue under the worktree
  cleaned, tree clean at closing.

## Commits

- checkpoint `b97ba28` (interp setsid + emit_c decl +
  dual-end pin, unproven at commit time; 3 files,
  +104/-1)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 90
(91 - 1; setsid now present). Next per muse 73199
census order after setsid is the libm family
(22 names), still deferred pending muse's ruling.
resweep99 closing and ococ hello still await the
user's own release.
