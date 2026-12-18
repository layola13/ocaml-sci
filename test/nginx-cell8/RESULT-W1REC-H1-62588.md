# W1 recovery H1 (muse 62588) — priced negative, held

## Change tried
herdwait spin-then-park (600 pauses, plain-load gate) + token
transfer state 2 on release-with-waiters (direct handoff, no
cmpxchg race vs finishing workers). Patch: w1recH-apply.py.

## Price (w1recH1_price.json, same-window ABBA vs G1, bad=0)
- c8 cpu_s/1k: H1 0.2296/0.2183 vs G1 ~0.194-0.204 (worse)
- c8 ctxt_vol/1k: H1 2668/2527 vs G1 2697/2618 (unchanged)
- c32 ctxt_vol/1k: H1 3372/3298 vs G1 3348/3346 (unchanged)
- utime +0.02..0.037 (spin burn on 1.5-CPU VM)

Verdict: counterexample to the spin hypothesis. The spin window
cannot cover the token holder tenure, which includes a pollwait
sleep; the waiter still futex-sleeps once per handoff.

## Localization (w1recH_strace_g1.txt vs w1recH_strace_gt9.txt,
## strace -f -c, c8 24k req)
- ours futex 39698 (1.63/req, 6038 EAGAIN) vs GT 1660 (0.09/req)
- ours poll 130961 (5.37/req) vs GT 84300 (4.6/req)
- ours clock_gettime 38172 (1.56/req raw) vs GT 1897
- recvfrom/sendto/sendfile 1.0/req both arms

Per-request voluntary switches (ours 2.62 vs GT 1.65): herd
futex sleep ~1.38/req + holder pollwait sleep ~1/req + io
sleeps. GT pays one queue wake per request and no herd.

## H2 plan
Ready queue: token holder claims ALL ready fds from one poll
snapshot, pushes extras to a ring, wakes one waiter per item;
waiters pop and serve directly (no pollwait tenure). Finishing
workers pop before contending for the token. Expected vol
~1.6-1.8/req. Also price the residual 1.56 raw clock_gettime
per req (deadline sites outside now_ms path).
