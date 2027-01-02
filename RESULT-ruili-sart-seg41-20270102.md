# ruili-sart segment41 RESULT (2027-01-02)

serve SIGTERM/SIGINT clean exit. Base
983a5d88 seg40, DESIGN 74a0d657.
Artifacts ~/workspace/rattle-refactor/
seg41-out/ (sigtest, threadstat,
strace log, probe, ococ194-seg41).

## Pre-fix: not clean, 6/6

seg40 bin, isolated HOME, serve
127.0.0.1 port0, GET / 200, then signal:
SIGTERM x3 and SIGINT x3 all still
alive after 10s, needed SIGKILL
(rc -9). Confirms seg40 registration.

Thread state: main thread SigBlk
fffffffe7ffbfeff (all blocked), worker
threads unblocked, handlers caught
(SigCgt ...fa07). Signal delivered to
a worker, handler ran, no pending left
after 2s, process stayed up.

## Root cause: pending bit off by one

Consumer contract (generated runtime):
signal_install stores closure at index
sig-1 and watched bit 1<<(sig-1);
signal_poll walks i=0..63, hit =
pending & (1<<i), dispatches closure i.
Interp r11 handler likewise sets
1<<(sig-1).

Emit helper sa_cx_sig_handler set
1<<sig. SIGTERM(15) set bit15, poll
looked up closure 15 = signal 16's
slot (empty), shutdown closure never
dispatched. Same for SIGINT(2)->bit2.
Inherited shape: OCaml emit_c b0c908d
handler also 1<<sig (read-only check,
not modified).

## Fix

sa_ec_d/p01.rt handler: guard
sig>=1 && sig<=64, set 1<<(sig-1).
One helper text, all modes (not
provider-gated; pending contract is
core). Compiler cold build 17/17 rc0
4.8s, bin 11,709,536B.

Probe SA: signal_watch(15), kill self
SIGTERM, signal_pending = 16384 =
1<<14 as expected, rc0.

## Verification

- ococ194: rebuilt runtime +
  runtime-prelude units (provider+
  weak-state), cc -O2, relink 371
  seg39 obj + 2 new, bin 44,066,624B.
  Note other TU still carry old static
  handler copies; weak sa_signal_watch
  resolved to a rebuilt TU in this link
  order. Full units rebuild would be
  needed to purge old copies everywhere
  (registered).
- serve matrix rerun x6 (fresh signal
  timing, GET / 200 first): SIGTERM x3
  exit rc143 in 0.064/0.114/0.114s;
  SIGINT x3 exit rc130 in
  0.214/0.114/0.116s. No SIGKILL needed.
- hello/fib/vtable default C md5
  identical to seg37 (10115/11920/
  12497B), cc run rc0 (handler text
  not retained by shrink in these).
- 478 spot-check 15 (every 32nd):
  match10/both_reject4/timeout_both1
  (server_src, classified seg29),
  silent0, same as seg35-40 sample.
  Corpus signal_pending entries only
  assert pending==0, bit change does
  not affect them.

## Registered, not fixed

- Old handler copies in non-rebuilt
  units (above); clean full rebuild
  at next acceptance freeze.
- OCaml emit_c same off-by-one,
  read-only tree untouched.
- Real model/session/TUI interactive
  paths untested.
- provider+weak-state still default
  off; whole-SA 64MiB cap unchanged.
