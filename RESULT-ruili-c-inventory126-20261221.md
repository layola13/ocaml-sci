# RESULT inventory126 — interp tcsetattr mirror (2026-12-21)

Segment: muse relay 74375 order, rank 19 (ococ call
frequency 18, after _exit). One name only: tcsetattr.
Routine segment under the user's 2026-12-17 proactive
order and 2026-12-20 decide-it-yourself instruction;
no release prompt needed or asked.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory126`,
  branch `ruili-c-inventory126`, baseline inventory125
  head `9ecb411273430825ef46a182744378e5fc4e2834`
  (_exit implemented, suite 1118/0, pushed/read back
  on `ruili-c-inventory125`).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0, nothing pushed by
  this segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-125
  (muse 72303); the main session pushes the isolation
  branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree (`.tmp126/`, removed at
  closing), no 25027, SAB untouched. Repo AGENTS.md
  read; its C deferred note conflicts with the
  dispatch, dispatch followed (prior segments).

## Semantics measured first (host glibc 2.39, x86-64)

Independent C probes on a pty pair (posix_openpt +
slave), errno preset 42 before every call, -fno-builtin:

- `struct termios` is 60 bytes, align 4: c_iflag/
  c_oflag/c_cflag/c_lflag at 0/4/8/12, c_line at 16,
  c_cc[32] at 17, c_ispeed/c_ospeed at 52/56. No
  tcgetattr direct arm exists yet (rank 25), so there
  is no existing termios fill shape to reuse; the
  emit_c term helper chunk uses the host struct
  directly. Default slave image measured: iflag
  1280, oflag 5, cflag 191 (B38400|CS8|CREAD), lflag
  35387, speeds 15/15.
- TCSANOW/TCSADRAIN/TCSAFLUSH (0/1/2) on slave and
  master return 0, errno untouched, and the settings
  really take: ECHO and VMIN/VTIME round-trip through
  tcgetattr, TCSAFLUSH discards pending input
  (measured: queued bytes gone, read EAGAIN).
- A zeroed or all-0xff image succeeds under TCSANOW,
  the kernel sanitising what it must (zeroed c_cflag
  reads back 176, speeds 0; 0xff speeds clamp to
  4111). After a zeroed TCSANOW the sanitised B0
  c_cflag makes a following TCSADRAIN/TCSAFLUSH fail
  -1/EINVAL (22) -- both ends, measured; a minimal
  sane image (c_cflag 191, speeds 15, VMIN 1) makes
  the whole trio succeed repeatably.
- Valid non-terminal fd (/dev/null): -1/ENOTTY (25).
  Bad/negative/closed fd: -1/EBADF (9).
- The action is validated before anything else: any
  value outside 0..2 (-1, 3, 4, 16, 0x40000000,
  INT_MIN measured) fails -1/EINVAL (22) ahead of
  the fd and ahead of the termios pointer, so an
  invalid action with a NULL or wild pointer still
  returns EINVAL.
- With a valid action glibc dereferences the termios
  before validating the fd: NULL or wild pointer
  segfaults (exit 139) even on a bad or non-terminal
  fd. The interpreter raises Runtime_error instead,
  loud safe side, never a silent wrong value.

## Implementation

- `lib/pty_stubs.c` +28: generic `sa_tcsetattr_bytes`
  stub (the setsockopt shape). The 60-byte termios
  image arrives as an OCaml string, is copied into a
  zero-filled host `struct termios` (truncated or
  zero-padded to the host sizeof), and handed to
  tcsetattr so the kernel keeps its own validation
  and errno. Unix.tcsetattr's terminal_io record
  would drop fields the image carries.
- `lib/interp.ml` +91: external declaration beside
  the setsockopt stub, new `"tcsetattr"` arm after
  setsockopt. Action range-checked first (-1/EINVAL
  ahead of fd and pointer, glibc order mirrored
  exactly); valid action with NULL/wild termios
  raises Runtime_error (glibc segfaults, registered
  safe-side divergence); otherwise the 60-byte image
  is read (short block grows zero-filled, the slack
  model; bytes past 60 ignored) and forwarded raw
  through the stub, errno set from -rc on failure,
  untouched on success. The fd is a raw host number
  (the isatty shape), registered in no table.
  Windows has no tcsetattr, registered.
- `lib/emit_c.ml` +24/-1: `tcsetattr` added to the
  declaration gate list and self-declared beside
  _exit with a guarded `<termios.h>` include (the
  bind shape; the prototype needs struct termios).
  The term helper chunk's identical declaration
  beside the header's is compatible. `tcsetattr` was
  already in libc_externs, so no weak stub could
  hijack it. Windows has no tcsetattr and the
  declaration is under the !defined(_WIN32) guard,
  registered.
- `test/test_sci.ml` +187: dual-end pin after the
  setsockopt pin. A minimal sane termios image on a
  /dev/ptmx master: TCSANOW/TCSADRAIN/TCSAFLUSH and
  an interior pointer succeed with errno preset 42
  untouched; /dev/null fails ENOTTY 25; bad,
  negative and closed fds EBADF 9; invalid actions
  3, -1 (NULL termios) and 16 (bad fd + NULL) fail
  EINVAL 22, pinning the action-first order. Both
  ends verbatim `fails=0 e=42,42,42,42,25,9,9,22,22,22,9`.
  Valid-action NULL/wild is not pinned (glibc
  segfault vs interpreter loud raise, registered).

## Tests

- Fail-before: minimal tcsetattr-only probe (zeroed
  image, TCSANOW/TCSADRAIN/TCSAFLUSH, invalid action
  with NULL), interpreter rc1
  `unknown extern 'tcsetattr'`; generated C had no
  tcsetattr declaration and failed
  `-Werror=implicit-function-declaration`.
- Pass-after: same probe both ends verbatim
  `now=0 drain=-1 flush=-1 badact=-1 e=42,22,22,22`
  (the zeroed-image drain/flush EINVAL shape above;
  C end at both -O1 and -O2); generated C now
  carries the self-declaration and compiles under
  `-Werror=implicit-function-declaration`.
- Full suite: **1120 passed; 0 failed; 0 skipped**
  (1118 baseline + 2 new: `emit_c tcsetattr`,
  `interp tcsetattr`, both ok), no flaky names.
  Suite and probe residue under the worktree
  removed, tree clean at closing.

## Commits and artifacts

- Checkpoint `c30077d` (interp tcsetattr + stub +
  emit_c self-declaration + dual-end pin, unproven
  at commit time; 4 files, +329/-1) on
  `ruili-c-inventory126`, then this RESULT commit.
- Bundle and df are recorded by the main session at
  its closing check, as in prior segments.

## Residuals and next

- Residuals 19, item by item unchanged.
- Remaining unimplemented interp libc direct names
  49 (50-1; tcsetattr now present). Next in muse
  74375 order: access (rank 20, frequency 17).
- resweep99 closing and ococ hello still wait for
  the user's own release.
