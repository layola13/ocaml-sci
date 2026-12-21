# RESULT inventory146 — interp _getpid mirror (2026-12-21)

Segment: muse relay 74375 ruling, remaining names in
ococ call-frequency order; this segment is rank 39,
_getpid (freq 0), after _Exit (inventory145).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory146`,
  branch `ruili-c-inventory146`, baseline inventory145
  head `3d921a6d963b2daa98ea9bc496f7fe8475bd19a3`
  (_Exit implemented, suite 1169/1 tls flaky; the
  68-name ordered table is in the inventory108
  RESULT).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched; remote
  `ruili-c` still f7ae4a0 per dispatch, nothing pushed
  by this segment; merge waits for the resweep99
  release together with inventory63-145. The main
  session pushes the isolation branch and reads it
  back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).
- Local disk available 126,693,969,920 B at closing.

## Host glibc probe (before implementing)

C probe, `-fno-builtin`, errno preset 42, glibc 2.39:

- Host glibc exports **no `_getpid` symbol at all**:
  a direct call fails to link (`undefined reference
  to '_getpid'`); `nm -D` on libc.so.6 shows only
  `getpid@@GLIBC_2.2.5`. `_getpid` is the Windows
  CRT spelling, declared in `<process.h>`, which
  the emit_c preamble already includes under
  `_WIN32` for the helper chunks' windows pid sites
  (the name was already in libc_externs for those).
- Its semantics are getpid's (inventory115, measured
  there and rechecked by the pin below): returns the
  calling process's pid, always positive, the same
  on repeated calls and equal to getpid's value,
  errno untouched, `kill(pid, 0)` on it succeeds,
  never fails; a forked child reads its own new pid.

## Implementation

- `lib/interp.ml` +27: `_getpid` arm beside getpid.
  One `Unix.getpid ()` on the host process, returned
  as VInt, errno untouched, no failure path.
  Identity is the caller's own, exactly as getpid:
  the interpreter process's pid under interp, the
  generated program's under emit_c.
- `lib/emit_c.ml` +19/-1: `_getpid` added to the
  self-declaration gate; inside the existing
  `!defined(_WIN32)` block, beside getpid's
  declaration, emit_c now self-declares a static
  forwarder
  `static int _getpid(void) { extern int getpid(void); return getpid(); }`
  because glibc has no such symbol to declare
  against. On Windows the CRT name is called
  directly via `<process.h>`. Registered divergence:
  a strong-symbol runtime `_getpid` cannot override
  the static forwarder on non-Windows (its semantics
  would be the same pid anyway).
- `test/test_sci.ml` +136: dual-end pin (emit_c +
  interp, same line). The pin covers positivity,
  repeated-call stability, equality with getpid,
  kill(pid, 0) existence, errno read back at each
  step, and a forked child's distinct positive pid
  with errno untouched (reported via its exit
  status, waitpid status 0).

## Verification

- Fail-before: minimal _getpid probe interpreter rc1
  `unknown extern '_getpid'`; generated C had no
  _getpid declaration and failed
  -Werror=implicit-function-declaration (implicit
  declaration of _getpid); a hand-written C call
  also fails to link against glibc (undefined
  reference, above).
- Pass-after: minimal probe both ends rc0,
  byte-identical line `pos=1 eq=1 e=42` (C end
  -O1/-O2, both under
  -Werror=implicit-function-declaration); generated
  C carries the static forwarder.
- Pin line, both ends byte-identical:
  `fails=0 e=42,42,42,42 st=0`.
- Full suite: **1171 passed; 1 failed; 0 skipped**
  (1171 = 1169 baseline passed + 2 new: `emit_c
  _getpid`, `interp _getpid`, both ok). The single
  failure name is `tls server asm 1302 mtls openssl`,
  the known flaky, unrelated to this segment.
  Suite/probe residue under the worktree cleaned,
  tree clean at closing.

## Commits

- checkpoint `2190948e4bab58381151d3c2d7079a49e56b7eaa`
  (interp _getpid + emit_c static forwarder +
  dual-end pin, unproven at commit time; 3 files,
  +181/-1) on `ruili-c-inventory146`.
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 29
(30 - 1; _getpid now present). Next name in the
muse 74375 order: **abort** (rank 40, freq 0).
resweep99 closing and ococ hello still await the
user's own release.
