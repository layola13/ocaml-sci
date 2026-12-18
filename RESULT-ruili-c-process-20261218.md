# RESULT ruili-c process whole-family expansion (IO backbone)

Date: 2026-12-18. Branch `ruili-c`, stacked on fs segment three
head `7dd7e4424565e09def4a98a4cfc803a223442e9a` (fs family
closed at 139, pushed). OCaml 5.3.0 / dune 3.25.0, local
`~/workspace/ocaml-sci`, no 25027. Not pushed by the worker;
main session pushes and reads back.

## Commits

- checkpoint `7ea65e66bab2514367c0a8c688303f2ef88b7443`
  (4 probes into test_sci, +2433 lines)
- implementation `17f078720c68fbbfb40e378d7926acf1f0975406`
  (lib/emit_c.ml +1303/-11)
- RESULT commit on top (this file)

## Surface: 56 names, core mirror, SA_CORE_LINK

Inventory process 56 = process 50 + pidfd 6, recounted
against lib/interp.ml dispatch: exactly the 56
`sa_std_process_*` / `sa_std_pidfd_*` names, set difference
against emit_c empty. Zero new link dependencies (libc
only; fork/pipe/dup2/execvpe/waitpid/kill/setsid/setgroups/
setgid/setuid/getppid/getuid/getgid/fcntl added to
libc_externs anti-hijack, self-declared for strict C99).

- spawn shapes 8: run/spawn, run_cwd/spawn_cwd,
  spawn_stream(+cwd), spawn_bidi(+cwd)
- child/wait 7: child_id, wait, wait_raw, try_wait,
  try_wait_raw, read_stdout, read_stderr
- signal 4: kill, send_signal, send_process_group_signal,
  kill_process_group
- pidfd 8: process_pidfd, process_into_pidfd, pidfd_kill,
  pidfd_send_signal, pidfd_wait, pidfd_wait_raw,
  pidfd_try_wait, pidfd_try_wait_raw
- capture/ext 18: exec_capture(+cwd), exec_command_ext,
  run/spawn/spawn_stream_command_ext x
  plain/pidfd/uid_gid/groups/chroot (15)
- status/id 9: exit_status_code/signal/core_dumped/
  stopped_signal/continued, id, parent_id, user_id,
  group_id
- close, abort

Handles from the shared `sa_fs_alloc` counter (base
1000000): proc and pidfd tables mirror interpreter
proc_procs/proc_pidfds, stream/bidi file handles allocate
from the same sequence after the proc handle (and after
the pidfd handle when create_pidfd). The fs helper block
is now emitted when fs or process names are declared, and
the proc/pidfd tables live in it so the fs segment-three
fd arms consult them, closing that residual:
fd_dup_raw of a pidfd/process handle dups to a fresh pidfd
handle, fd_from_raw also registers the file handle as a
pidfd, fd_into_raw/fd_as_raw of a pidfd yield the process
handle (into keeps the entry). fd_dup still misses on
proc/pidfd handles (2), fd_close_raw still closes the raw
number.

## Semantics mirrored verbatim

- Spawn is fork/execvpe (PATH search) with a CLOEXEC error
  pipe: child setup in interpreter order (pipe dup2,
  setsid or pgid==0 setsid, setgroups, setgid, setuid,
  chroot+chdir("/"), chdir cwd, exec), failures report an
  errno code byte mapped through fs_err_code (ENOENT 3,
  EACCES/EPERM 4, EINVAL 1, else 6); no handle consumed on
  failure, out slots cleared first. Empty argv fails 1,
  missing program 3, bad cwd 3, embedded NUL in any
  argv/cwd/arg0/chroot string fails ENOENT 3 at the child
  step that uses it.
- Quirks kept: run forms use stream pipes and wait without
  draining; bidi dup2s the pipe write end onto child stdin
  and the parent closes its write end, so the stdin file
  handle is a closed fd (write fails 6) and cat exits 1;
  a nonzero pgid is only recorded, never setpgid'd, while
  pgid 0 and the setsid flag both setsid (setsid flag
  leaves pp_pgid -1, group arms fail 2); exec_capture
  reads stdout to EOF before stderr, stores the raw status
  as the code, returns fmt buffer handles, removes the
  proc entry and leaks the pipe fds; exec_command_ext
  waits, removes the entry and returns the exit code.
- Wait status is cached; raw drops the core-dump bit;
  exit code 128+signal, stopped 130/127 forms, pure
  exit_status field decoders pinned on synthetic raws.
- kill swallows ESRCH and waits (repeat kill returns 0);
  pidfd_kill does neither; send_signal 999 fails 1;
  group arms fail 2 without a recorded pgid; try_wait
  leaves the code slot untouched when not ready;
  read_stdout/stderr fail 2 without pipes (spawn mode 0),
  EOF reads 0; close removes a pidfd entry first, else
  closes the three pipe fds and the recorded pidfd;
  into_pidfd resets the recorded pidfd so the next pidfd
  call allocates a fresh one; abort panics 134 (exit 134).

## Probes and readings

4 cases in test_sci, expectations verified against the
interpreter (`sa run`) first, deterministic targets only
(/bin/true, /bin/false, /bin/echo, /bin/cat, /bin/sh -c,
/bin/sleep 5 killed): core_proc_spawn 213 checks,
core_proc_ext 160, core_proc_status 41, core_proc_abort
exit 134. groups/chroot pins admit the EPERM arm
(capability-dropped root), branch check counts constant.

- fail-before full suite: **639 passed; 4 failed;
  0 skipped**, failures exactly the four new probes
  (baseline 638/1 with tls mtls flaky; that run tls
  passed).
- pass-after full suite: **642 passed; 1 failed;
  0 skipped**, sole failure `tls server asm 1302 mtls
  openssl` pre-existing flaky, four new probes ok, no
  new failing names.
- Manual build-c four cases `-std=c99 -pedantic-errors
  -Wall -Wextra`: all pass, warnings only probe-unused
  helpers/consts. ASan/UBSan (detect_leaks=0) three cases
  clean. Arity mismatch falls back to the weak stub
  (sentinel -1); undeclared program emits zero
  sa_cx_proc_/sa_cx_fs_ symbols; env+process program links
  (single environ declaration).

## Residuals

- Process-only programs also emit the fs helper block
  (shared tables); fs-only programs emit the proc/pidfd
  table prelude. Symbol-registered, unused-static only.
- Pipe fd numbers stored after parent close (bidi stdin,
  capture leak, proc close) can be reused by later opens
  and then acted on by stale handles; the interpreter has
  the same hazard shape.
- run/stream capture deadlock shapes (undrained pipes,
  stdout-before-stderr) mirror the interpreter.
- Bogus uid/gid success arm is privilege-dependent and
  unprobed; groups/chroot success arms pinned only as
  {0,4}. Windows form untested: spawn shapes fail 6,
  table arms miss, id via _getpid, parent/user/group 0.
- Null out slots are guarded in C where the interpreter
  panics (existing safer-side class); oversized argv
  counts over-read in C where the interpreter bounds-checks
  (existing class); narrow-declaration truncation, partial
  override, abort-vs-sentinel, repo AGENTS.md deferred,
  emit_asm divergences, json empty-key crash alignment
  unchanged. Net tables still missing in generated C:
  sa_fs_file_close/sa_std_close miss on net handles until
  the net segment.

Next per inventory order: std_net+net_plain (shared net_*
tables), then http_server, http_client; tls/ssh/quic/db
strong symbols, keyring/ts/C-class not mirrored.
