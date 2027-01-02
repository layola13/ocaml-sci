# ruili-sart segment31 RESULT (2027-01-02)

Cross-unit extern declaration fix + ococ194 units link/run.
Base bb6510eb, DESIGN 8f904478. Tree
~/workspace/rattle-refactor/sart branch ruili-sart.
Artifacts ~/workspace/rattle-refactor/xunit31-out/
(units/, ococ194-sart, units31.py, sample478.py).

## Changes (4 files, +600/-12)

sa_ec_d/p01.rt, p02.rt; app/glue/p02.rt, p06.rt.

1. `@export` declaration (syntax::is_export_decl): no
   weak stub; forward-decl loop emits
   `extern <ret> sa_<name>(<params>);`; call sites treat
   export decl like a defined fn. Previously export
   decls got raw-name weak stubs, calls went to an
   exit(1) stub, and the definition was
   `static sa_<name>`, invisible cross-unit.
2. Defined fns: dropped `static` from forward decl
   and definition (external linkage), so other units
   can link against them.
3. Const VT slots naming a fn neither defined nor
   export-declared in the TU: emit
   `extern uint64_t sa_<name>();` before consts
   (deduped). This was the stress30 38-unit cc
   failure surface.
4. sa_thr_create arm: was detach + out slot = 1
   (bool), so bootstrap pthread_join(1) segfaulted.
   Now OCaml sa_cx_thr_create shape: joinable, out
   slot = tid, stack_bytes attr (default 8388608),
   return 0 / -rc / -22 / -12.
5. Math direct arms: OCaml math_direct_externs 20
   names forward to libm (floor/ceil/sqrt/sin/cos/
   tan/asin/acos/atan/atan2/sinh/cosh/tanh/exp/log/
   log10/expm1/log1p/frexp/pow). Previously weak
   stubs exit(1).
6. Segment145 provider 29 names as real arms
   (ec_body_ae + ec_helpers_au shard), ported from
   OCaml emit_c provider bodies (read-only对照,
   head b0c908d): access/alarm/chmod/dup2/fchmod/
   fcntl/fstat/ioctl/lstat/pipe/pty_master_fd/
   pty_spawn_cwd/signal_default/signal_ignore/
   signal_watch/stat/term_restore_install/
   term_restore_set_active/thr_detach/thr_exit/
   unix_execve/unix_fork/unix_getpgid/unix_getsid/
   unix_kill/unix_lockf/unix_setpgid/unix_setsid/
   unix_waitpid. fd_close/fd_read already had arms.
7. Bear-shape fd-handle overrides (ec_body_af, 15
   names: std_fs_open_options/std_fs_file_seek/
   fs_file_sync/fs_file_truncate/std_fd_dup_raw/
   std_fd_is_terminal/term_winsize/term_raw_enter/
   term_raw_leave/term_epoll_create/ctl/wait/close/
   net_tcp_stream_shutdown/
   std_net_tcp_stream_set_nonblocking), provider
   mode only: runtime contract handle = fd+1000000;
   core mirror table handles made runtime compute
   wrong fds (stdout write EBADF, close(1)/close(2)).
   Gated like OCaml stream145 shadow: `--provider`
   flag or SA_EMIT_C_PROVIDER=1, default off, so
   default/478 bytes keep core mirror behaviour.

## Readings

- Compiler cold build 17/17 rc0 ~3.9s, bin
  11,697,152B sha256 69eb7b04...
- hello/fib build-c + cc + run rc0
  (`hello, saasm` / `ok`); hello C 10,115B,
  fib C 11,920B.
- Escape: `--shrink=0` and SA_EMIT_C_SHRINK=0 hello
  md5 both 0faf997c3b8cbc11900489ebec21b846
  (903,395B), identical to each other; differs from
  pre-segment31 baseline due linkage/provider-shard
  changes (registered).
- 38 previously cc-failing units: build-c 38/38,
  cc 38/38.
- All 373 units, provider mode: build-c 373/373
  rc0 (wall 292.8s, C total 625,407,651B), cc
  373/373 rc0 segmented (.o total 301,504,440B).
- Link rc0: cc -O0 -w units/*.o -lm -lpthread -ldl
  -lssl -lcrypto -> ococ194-sart 278,419,056B.
- Run: `--version` rc0, stdout `opencode v2.6.6`
  (16B); `--help` rc0, 2,741B, first lines
  `DESCRIPTION / OpenCode command line interface
  (opencode-fast 0.1.194)`. Matches OCaml shadow
  calibre (segment145). stdin /dev/null.
- 478抽查: sample 63 (every 8th + hello/fib/vtable),
  build-c->cc->run vs OCaml, categories match46 /
  both_reject15 / timeout_ocaml1 / timeout_both1,
  category diff vs diff29 baseline = 0.

## Registered, not fixed

- Whole-SA 64MiB cap unchanged (stress30 reading
  stands); units path is the working route.
- Helper/state tables still static per TU (state
  fragmentation); weak-static experiment was tried
  on generated C only, not adopted in emitter.
  --version/--help pass without it; deeper TUI/
  session paths unverified.
- Provider arms Windows branch returns -38,
  unverified (POSIX only, same as OCaml port
  source shapes).
- Provider mode is opt-in; default build-c output
  keeps core mirror fd handles. Which mode becomes
  default for multi-unit is a ruling question, not
  decided here.
- Differential full 478 not rerun; sample63 only.
