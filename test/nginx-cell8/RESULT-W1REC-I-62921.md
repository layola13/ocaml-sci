# W1 recovery segment I (muse 62921) — accept/parse utime

## Pricing (prof11/prof12, clock head, 24000 req bad=0)
- parse body is small: parse_total 665ns/req (find_sub_crlf
  170, hv_cl 183, hv_te 145, store_parse 106, residual 168);
  qclaim 84ns/req at 2.13 iters; get_header 144ns/req;
  acc_scanbody build 63ns/req (bitmap since segment E).
  w1recI_prof11.json md5 8b8e43c3, w1recI_prof12.json
  md5 065384a9.
- The reducible density is poll syscalls: sv2_poll0
  1.47/req, acc poll_probe 1.0/req, req_free 6.4us/req
  rdtsc including its poll(0), sv2_build 64-slot scan
  0.47us/req at 100 iters/req.

## Change (lib/emit_asm.ml only, I1)
1. recv-first: recycled claims recv(MSG_DONTWAIT) at once;
   the poll probe (50ms try / 30s plain, same bound, same
   .Lh_acc_eof timeout path) runs only on EAGAIN.
2. sv2 try path: poll0 + pbwait merged into one
   poll(min(ms,50)) after task settle (settle is once-only
   and the worker is executing either way). Plain path
   keeps poll0 + listenonly.
3. sv2 build iterates parked-bitmap bits (mirrors the
   accept-body build); a stale bit reads recycled <= 0
   and is skipped, the claimer serves that fd.
- req_free poll(0) kept: removing it would widen the
  pre-existing pipe+FIN class gap below.

## Counterexample probes (w1recI_probe_pipefin.py)
Baseline (clock) and I1 identical on every case:
- pipe2_fin / pipe3_fin: ours serves 2/3, GT9 serves 1/1
  (pre-existing class gap, unchanged by I1; reported for
  muse ruling, not folded into this segment).
- drip80ms (partial head, 80ms idle): both arms err
  (50ms try bound class held under recv-first).
- silent200ms: both arms served.
- counter classes ours = GT (oversized/drip closed-reset,
  conn65 served, pipeline_burst served-50).

## Gates (w1recI1_verify.log, binary 2bf484b7)
- test_sci 456/0 (rerun; first run 455/1 tls mtls openssl,
  the known load-flake class, off the accept path)
- acceptance 49/0, gtdiff 10/0
- silent ours 20/20 = GT 20/20, stallrepro rc=0

## Price (w1recI1_price.json + w1recI1_price_c32.json, ABBA vs CLK, bad=0)
- c8 cpu: I1 0.1854/0.1850 vs CLK 0.2017/0.1900
  (-8.1% / -2.6%, both pairs); vol 2548/1977 vs 2798/2477.
- c32: first price pair0 -10.5%, pair1 +9.7% (I1 err=1);
  reprice pair0 -3.0%, pair1 +0.2%. Claimed neutral;
  c32 conn err=1..2 appears on both arms under load
  (bad=0 everywhere), priced as load flake.
- strace counts per 24000 req (w1recI1_strace2.log):
  poll 108995 -> 86924 (4.54 -> 3.62/req); futex
  11353 -> 21537 (herdwait entries up as merged poll
  wakes racers into accept_try; net price still wins c8).
  recvfrom/sendto/sendfile unchanged at 1.0/req.

Verdict: semantics-preserving on every probed class, c8
win in both pair orders, c32 neutral. Remaining poll
density 3.62/req (req_free poll + pbwait + pollwait +
claim verify polls) and the futex rise are the next
candidates; pipe+FIN GT class gap awaits muse ruling.
