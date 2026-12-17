# RESULT-W1REC-61465 W1 recovery segment (muse 61465 ruling a)

Baseline: cell8 landed e521eeec, W1 ratio 0.70 window
(3118/4435), pre-fix 0.86. GT arm slanginx-gt-llvm.

## Step1: poll-probe recycled claim (no per-claim setsockopt)
- Recycled claim drops NODELAY + RCVTIMEO setsockopts;
  head-parse bound enforced by poll probe (50ms try /
  30s plain) before each recv + MSG_DONTWAIT, timeout
  takes the old RCVTIMEO-expiry .Lh_acc_eof path.
- Counterexample found by pricing: first build W1
  collapsed to 194 rps, keep-alive probe 41ms/req.
  Root cause: fresh-accept NODELAY setsockopt loaded
  rdi from rax after the RCVTIMEO syscall (rax=return
  0), so NODELAY hit fd 0; the old claim-site NODELAY
  masked it. Fixed to reload fd from [rsp+16].
- After fix: ka probe 0.2ms/req; silent ours 0.0s
  20/20 = GT (w1rec_silent2.log); W1 3 pairs ours
  2953/3267/3129 vs GT 4313/4122/4307 (w1rec_w1b.jsonl).
- Gates (w1rec_gates.log): test_sci 456/0, acceptance
  49/0, gtdiff 10 pass 0 fail; WS7 53/54, b diff was
  frame-order timing flake (rerun matches baseline,
  w1rec_ws7b_rerun.log); cell6ws b/c rc=1 identical
  to gates_run3.log (pre-existing harness argv issue).

## Step2: claim scan poll-first
- recscan probes poll before the 64-slot carry scan;
  carry scan only for poll-unreadable fds.
- Silent ours 20/20 0.0s (w1rec_silent3.log).
- Same-window paired pricing: cell8 baseline binary
  ratio 0.736 (ours 2643/2540/2486, GT 3474/3493/3451,
  w1rec_w1base.jsonl) vs step1+2 binary 0.769
  (ours 2610/2737/2605, GT 3381/3475/3483,
  w1rec_w1c.jsonl). bad=0 both. Gain ~+3 points,
  not a full recovery to 0.86.

## Residual / next step
Per-claim setsockopt and carry scan were not the main
cost. Remaining delta sits in the try_ready worker
loop structure (cell8 sampling: futex/nanosleep/poll).
Next: thread syscall sampling on the step2 build
during W1 to locate the remaining wait, then price
pollwait/rescan structure vs GT. test_sci rerun on
step2 source pending (step1 source 456/0).
Binaries: slanginx-ours-w1 md5 37d4ce29 (step2),
cell8 baseline be8c68fb.
