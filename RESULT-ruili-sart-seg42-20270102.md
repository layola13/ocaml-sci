# ruili-sart segment42 RESULT (2027-01-02)

Acceptance freeze 2: full 478 rerun +
ococ194 units373 clean full rebuild
(provider+weak-state, cc -O2, strip),
purging old signal-handler copies.
Base 1cc8a2c5 seg41, no code change.
Artifacts ~/workspace/rattle-refactor/
seg42-out/.

## Compiler

Cold build rattle+.rti 17/17 rc0 3.648s,
bin 11,709,536B sha256 e7aa4891...
hello/fib/vtable C 10,115/11,920/12,497B
md5 identical to seg37, cc+run rc0.

## Full 478 (same calibre, 3 slices)

match355 / both_reject115 / cc_fail0 /
mismatch1 / ocaml_reject0 /
timeout_both4 / timeout_ocaml3 / silent0.
Identical to seg37/seg29 item for item:
mismatch http2settings_src 9457cd26d3
calibre diff (sart rc0, OCaml weak stub
rc233); timeouts all classified seg29.
Slices 38.5/47.5/37.4s. No unclassified
differential.

## ococ194 clean rebuild (no cached .c/.o)

Fresh seg42-out/units asserted empty,
provider+weak-state:
- build-c 373/373 bad0, wall 285.6s
  (4 parallel), C total 626,711,199B,
  child maxrss 72MB.
- cc -O2 -w 373/373 bad0 in 3 slices
  177.5+188.4+265.4=631.3s (2 parallel),
  .o total 64,963,720B, maxrss 406MB.
- Link rc0 4.2s, bin 44,066,624B
  (same as seg40/41 relink), strip
  36,611,800B (same as seg39).
- Old handler purge verified: only
  runtime.c/runtime-prelude.c retain
  sa_cx_sig_handler (shrink), both carry
  seg41 sig-1 text; no unit has old
  1<<sig body.

## Command matrix + serve signals

Fresh isolated HOME, stripped bin:
--version rc0 16B opencode v2.6.6;
--help rc0 2,741B; no-args rc0 stderr
585B; models rc0 344B; session list
rc0; stats rc0 86B; auth list rc0 30B.
opencode.db 458,752B.
serve GET / 200 (1,583B) then signal x4:
SIGTERM x2 rc143 in 0.063/0.114s;
SIGINT x2 rc130 in 0.114/0.114s.
No SIGKILL needed on clean-rebuilt bin.

Freeze point: 1cc8a2c5 + this RESULT.

## Registered, not fixed

- Real model/session/TUI interactive
  paths untested.
- provider+weak-state still default
  off; whole-SA 64MiB cap unchanged.
- OCaml emit_c signal off-by-one and
  O_CREAT mask bugs, read-only tree.
