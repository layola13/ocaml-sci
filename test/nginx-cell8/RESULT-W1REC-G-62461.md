# RESULT W1 recovery G (muse 62461 ruling a): glue_gap + poll

Base: c50fb24 (F1 head; remote F1 03354ce0). F2 checkpoint
2e23c17 kept on branch f2-checkpoint-2e23c17, not pushed.
Binary: slanginx-ours-w1G1 md5 12e19f196b8d73d8098d09c566d7e959.

## prof9 pricing (w1recG_prof9.json, rdtsc, plain adds, TSC 1.199GHz)

24000 req bad=0. Empty bracket 29cyc/24ns (instrumentation clean).

- total 80.6us/req (rdtsc incl. off-CPU in syscalls)
- pre 1.98us, of which now_ms 1.89us (raw clock_gettime syscall)
- rh_call 9.84: build 0.17, senddl 9.54 (sendto syscall 9.46),
  epi_free 0.02, rh_glue 0.10
- sf_loop 68.7 (syscall 68.6 rdtsc; CPU part priced in prof8)
- mark 0.035, post_residual 0.11
- sendto/sendfile 1.0 calls/req: poll 0/req (F1 removed upfront
  poll; no EAGAIN retries in window)

Verdict: prof8 glue_gap 11.0us was mostly instrumentation
artifact (16 CLOCK_THREAD_CPUTIME syscalls + lock counters;
prof8 file_mark 1.57us vs prof9 0.035us). Real glue totals
~0.33us/req. The reducible item is now_ms 1893ns/req.

## Change (lib/emit_asm.ml only)

.Lh_now_ms: rdtsc fast path; first call calibrates TSC Hz
against CLOCK_MONOTONIC over a 16ms window under a spinlock
(concurrent first callers wait), stores tsc0/ms0/hz; negative
delta falls back to the syscall path. Deadline semantics
unchanged (calibration error <0.1%, <5ms on a 5s deadline).
Clobber set is a subset of the old syscall version on the fast
path; r8/r9 extra clobbers on the calibration path are dead at
all three call sites (checked).

## Gates (w1recG1_verify.log + reruns)

- stallrepro 3/3 stalled=False errs all 0
- test_sci 456/0 (third run; runs 1-2 each 455/1 with moving
  failures asm e2e pty then ssh interop, both off the now_ms
  path — load/timing flake, priced as such, not landed on)
- acceptance 49/0, gtdiff 10/0
- silent ours 20/20 = GT 20/20 (deadline timing class held)
- counter ours = GT on all 4 classes

## Price (w1recG1_price.json, same-window ABBA vs F1, bad=0)

- c8 cpu_s/1k: G1 0.1996/0.1938 vs F1 0.2042/0.1975
  (-2.3%/-1.9%, both pairs; rps +1.8%/+5.6%; stime -3.3%/-2.3%)
- c32: pair0 G1 0.2296 vs F1 0.2313 (F1 err=3), pair1 G1
  0.2471 vs F1 0.2396 (G1 err=2) — split, claimed neutral
  within pair variance, no c32 win claimed.

Verdict: semantics-preserving, c8 win consistent with removing
one raw syscall per request. Remaining file-path cost is the
sendto/sendfile syscalls themselves (prof8 CPU: 27.1+7.0us);
F2 priced the writev alternative negative. Next candidates
for muse: accept/parse userspace (utime gap), ctxt gap
2700-3400 vs GT 1650-1740.
