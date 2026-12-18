# RESULT ruili-c tui/term/pty whole family

Date: 2026-12-18. Branch `ruili-c`, baseline
`fbe8ee826328e7134b4c8227ebaf774d58f1e35e` (http_client
whole family, IO backbone complete, suite 663 passed;
0 failed). Segment: last unruled mirror family in the
remaining stub surface (protocol strong symbols
tls/ssh/quic/db and C/ts/keyring ruled not mirrored,
muse 61117). Worker does not push; main session pushes
and reads back.

## Scope

All 32 tui/term/pty names from the F inventory enter the
core surface, semantics mirrored verbatim from
`lib/interp.ml` arms + `lib/tui.ml`: tui sessions, term
raw sessions and epoll tables on the shared `next_handle`
counter (base 100000, `sa_nh_alloc`), pty handles on
their own `pty_next` counter (base 1), both append-only,
never reused. `SA_CORE_LINK`, zero new link dependencies
(pty spawn mirrors the interpreter `/dev/ptmx` path, no
openpty, so no `-lutil`). The `sa_cx_tm_*`/`sa_cx_pty_*`/
`sa_cx_tui_*` helper block is appended after the
http_client block and emitted only when a tui/term/pty
extern is declared; it shares the fs/proc/net block
(fs/net fd tables for `term_fd_of_handle`, `sa_cx_fs_i63`).
Arity-short declarations fall back to the weak stub as
before (helper block still emitted by name, definitions
weak). Undeclared programs emit zero `sa_cx_tm_`/
`sa_cx_pty_`/`sa_cx_tui_` symbols.

Names (32): pty spawn/read/write/poll/resize/winsize/
pid/kill/try_wait/close (10); term raw_enter/raw_leave/
winsize/epoll_create/epoll_ctl/epoll_wait/epoll_close
(7); tui supported/create/destroy/enter/leave/resize/
size/clear/invalidate/set_cell/write_text/render/flush/
feed/poll_event (15, `sa_std_tui_*`).

## Semantics pinned

pty: argv entries `{ptr,len}` stride 16 validated before
opening anything; spawn validation order and out-zeroing
as interpreter; child setsid, slave dup2 0/1/2,
TIOCSCTTY arg 0, execvpe with environ, any child failure
exit 127 (embedded NUL in file/argv also 127, matching
the interpreter stub raising); parent-side failure 6, no
handle consumed. read single `min(cap,65536)`, EIO/EINTR
EOF 0; write-all with EINTR retry, out=written on
failure; poll POLLIN, bits 1=POLLIN 2=POLLHUP|POLLERR,
EINTR ok-zero; winsize outs not zeroed, validated before
handle; kill ESRCH 6; try_wait exited code / signaled
128+sig / stopped raw status, already-reaped 6; close
does not kill or reap the child.

term: `term_fd_of_handle` 1/2/3 stdio, then fs files,
net streams, listeners, udps in interpreter order.
raw_enter raw termios form verbatim (named iflag/oflag/
lflag bits cleared, CS8, PARENB off, CREAD on, VMIN 1
VTIME 0, other fields preserved), TCSAFLUSH, ENOTTY 8,
EBADF 2; raw_leave restores the saved termios. winsize
isatty gate 8, rows/cols from LINES/COLUMNS env else
24/80. epoll is a pure table over select exactly as the
interpreter (no real epoll fd): flags mask 524288, ctl
op/events validation order, add-exists 11, mod/del
missing 3, target key is the raw int64 handle, wait
16-byte records got/data truncated to max, select error
empty ready.

tui: `lib/tui.ml` verbatim — 512x256 caps, 16 sessions
(17th create 5), default/invalid cells, diff render
(cursor move + SGR reset/attrs/truecolor + UTF-8,
trailing reset iff any changed), render peek-then-commit
(cap too small 9 with out_len written, no commit),
write_text UTF-8 decode with invalid byte = byte value,
newline/CR/control handling, feed queue cap 4096 (5),
poll_event parser (plain UTF-8 with incomplete-tail
wait, ctrl mods, CSI finals and `~` codes, SGR mouse,
SS3, alt+key, incomplete CSI flushed as ESC key on
timeout, stdin select/read with EOF kind 4, select/read
error 6). enter/leave alt-screen + mouse sequences and
raw termios on stdin, ENOTTY 8.

## Probes

Three `run_case` differentials vs the interpreter
(probe sources first run under `main.exe run`, ok):
`core_tui` 165 checks (memory session: supported,
create caps, size, write_text/render byte pins,
set_cell validation, clear/invalidate, resize,
feed/poll event sequence incl. SGR mouse and incomplete
CSI flush, destroy, 16-session cap), `core_term` 67
checks (epoll create/ctl/wait/close incl. stdout-writable
and fs-file-readable targets, winsize/raw bad-handle and
null arms, /dev/null not-a-tty 8s, /dev/ptmx raw
enter/leave + winsize), `core_pty` 65 checks (invalid
spawns, bad-handle arms, /bin/echo spawn + winsize/
resize/pid/read/try_wait, missing program exit 127,
/bin/cat write/read/kill SIGTERM 143). Total 297 checks.

Fail-before (checkpoint `f7e3563`): full suite
663 passed; 3 failed — exactly the three new cases
(`emit_c core_tui/core_term/core_pty`, err). Pass-after:
666 passed; 0 failed; 0 skipped.

Manual: each probe `build-c` + `cc -std=c99
-pedantic-errors -Wall -Wextra` clean (only unused
probe-helper warnings), runs ok; ASan/UBSan runs ok
(LeakSanitizer reports only the pre-existing sa_main
alloc-slot leaks, no helper leaks or errors).
Arity-short `sa_std_tui_create(cols)`/`sa_pty_close()`
weak-stub and run ok.

## Residuals

- epoll wait entry order is insertion order; the
  interpreter folds a hashtable, so multi-entry ready
  order may differ (probe pins single-entry).
- winsize LINES/COLUMNS and CSI param parsing use strict
  decimal; interpreter `int_of_string` also accepts
  0x/0o/0b and underscores — divergence on those forms.
- tui enter success path (real tty stdin) not
  probe-pinned (suite stdin is not a tty); enter
  bad-handle and leave-not-entered are pinned, raw
  enter/leave success is pinned via /dev/ptmx.
- Oversized length / small buffer over-read class as
  before; narrow-declaration truncation ABI as before.
- Windows form: tables and tui memory session kept,
  tty/pty arms fail, unverified.
- Remaining stub surface after this segment is only the
  ruled-not-mirrored set: protocol strong symbols
  (tls/ssh/quic/db) and C/ts/keyring. Next direction
  needs a muse ruling.
