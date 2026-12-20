# RESULT inventory73 — interp getlogin mirror (2026-12-20)

Segment: muse 72303 ruling, per-name interp mirror of the
libc-direct names; this segment is getlogin, the last name
in that order (64 calloc, 65 strchr, 66 getenv, 67 atoi,
68 strtod, 69 time, 70 getcwd, 71 chdir, 72 readlink).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory73`,
  branch `ruili-c-inventory73`, baseline inventory72 head
  `001b4bbabd8e915cea990afb23d77bb6ab560bf7` (isolation
  branch pushed and read back, suite 996/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 + resweep99
  RESULT uncommitted) untouched throughout; remote
  `ruili-c` still f7ae4a0. Merge into ruili-c waits for
  the resweep99 release (72303).
- OCaml 5.3.0 / dune 3.25.0, TMPDIR under the worktree,
  no 25027, SAB untouched. Repo AGENTS.md read; its C
  deferred note conflicts with the dispatch, dispatch
  followed (as in prior segments).

## Measured glibc shape (host glibc 2.39)

Independent C probe first: this host has no controlling
terminal, so getlogin returns NULL with errno ENOTTY (25),
repeatably; opening /dev/tty fails the same way. With a
login session glibc returns the utmp login name and leaves
errno untouched. Unix.getlogin reads the same utmp source
but reports the no-login case as ENOENT, so the mirror
re-derives the failure errno glibc's way: no controlling
terminal (/dev/tty open fails) is ENOTTY, otherwise the
Unix error code stands.

## Implementation

- `lib/interp.ml` +48: getlogin arm after readlink.
  Success returns a fresh NUL-terminated copy block per
  call (a store through it does not write into glibc's
  static buffer; the getenv divergence shape). Failure
  returns NULL with the re-derived errno above.
- `lib/emit_c.ml` +19/-7: preamble self-declares
  `extern char *getlogin(void);` beside getcwd/chdir/
  readlink under the same !_WIN32 guard. Without it the
  call was implicit (measured); the env helper chunk's
  own declaration only appears with an sa_env_* name.
  Windows has no getlogin, registered.
- `test/test_sci.ml` +42: dual-end pin, the environment
  shape (two calls, both NULL, preset errno 42
  overwritten to 25 both times).

## Verification

- Fail-before: probe interpreter rc1
  `unknown extern 'getlogin'`; generated C failed
  `-Werror=implicit-function-declaration`.
- Pass-after: probe both ends rc0, byte-identical
  `null1=1 null2=1 e=25,25`; generated C compiles under
  `-Werror=implicit-function-declaration`.
- Full suite: **998 passed; 0 failed; 0 skipped**
  (996 + 2 new pins), `emit_c getlogin` / `interp
  getlogin` both ok, no failing names.

## Commits

- checkpoint `505cd36908454f9affa8240c2ddda4ddeee7245e`
  (interp getlogin + emit_c decl + dual-end pin)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. The muse-ordered
libc-direct interp list is now exhausted at getlogin;
next segment awaits muse ruling. resweep99 closing and
ococ hello still await the user's own release.
