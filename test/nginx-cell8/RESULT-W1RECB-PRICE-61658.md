# W1 recovery segment B — per-request path cost pricing (muse 61658)

Baseline: ours A3 binary (slanginx-ours-w1A3, md5 6ee414a6, f190b71
source) vs GT LLVM. Probe w1recB_price.py: fixed request counts,
server CPU = sum utime+stime over all server threads (/proc task
stats), ctxt switches summed over threads, strace -f -c counts from
launch (structural counts only), /proc syscall sampling on the main
variant. Raw data w1recB_price.json (md5 d758b5ac), w1recB_strace_*.txt.
Every response byte-checked; bad=0 in all variants. GT dropped a few
connections (err 2-3 per 24000 at c8, 16 per 32000 at c32; priced,
not hidden).

## CPU per 1000 requests (seconds, lower is better)

| variant | ours | GT | gap |
|---|---|---|---|
| c8 small (2 runs) | 0.2417 / 0.2229 | 0.1591 / 0.1559 | 0.075 |
| c8 bighead (+~1400B) | 0.2271 | 0.1638 | 0.063 |
| c1 small | 0.1833 | 0.1633 | 0.020 |
| c32 small | 0.2748 | 0.1732 | 0.102 |

Context switches per 1000 req at c8: ours 4515/4010, GT 1915/1614.
RPS at c8: ours 3299/3983, GT 4046/4486 (ratio ~0.82-0.89 this window).

## Split of the two candidate costs

- Head parse: priced out. Adding ~1400B of headers moved CPU/1k by
  ~0 (ours 0.227 vs 0.232 small-head mean; GT +0.006). The head
  parse slope cannot explain a 0.075 s/1k gap.
- Claim scan: dominant. The gap grows with connection count
  (0.020 at c1 -> 0.075 at c8 -> 0.102 at c32) while GT CPU/1k is
  flat; ours rises 0.183 -> 0.232 -> 0.275. Per-request cost scales
  with parked-fd count and scanner contention, exactly the
  accept_try claim-scan shape.

## Syscall counts per 1000 requests (strace, c4)

Ours (16.7k calls/1k): poll 5440, clock_gettime 1724, close 1002,
recvfrom 1002, open 1001, sendfile 1000, sendto 1000, newfstatat
1000, getpeername 1000, flock 1000, nanosleep 752, write 499,
futex 129.
GT (21.5k calls/1k): poll 4106, setsockopt 3002, read 2726, write
2469, fcntl 2001, openat 1005, close 1004, statx 1001, sendfile
1000, getpeername 1000, recvfrom 957, nanosleep 793, clock_gettime
138, futex 87.

GT makes more syscalls per request yet burns 1.47x less CPU: the
gap is not syscall count, it is userspace scan work plus herd
contention (33 threads, ~17 active scanners racing scanpool after
each poll-block wakeup; ctxt/req 4.5 vs GT 1.9). Ours-specific
per-request extras: poll probes 5.4/req (per-fd poll in recscan +
recvloop probe), clock_gettime 1.72/req vs GT 0.14.

## Structural reading (lib/emit_asm.ml accept_try / req_free)

- recscan: for each parked fd, one poll(fd,1,0) syscall; on
  not-readable, carrychk scans all 64 carry slots (carry slots are
  parked independently of recycled slots, so no index shortcut).
- carrytake: another 64-slot scan per claim.
- pollbuild already builds a pollfd array for the pollwait path;
  the hot scan path does not reuse that shape.
- req_free parks carry and fd in two independent slot scans.

## Options

B1. Same-index parking: one slot index owns fd+carry (claim slot
    with a parking sentinel, fill carry, publish fd). carrychk and
    carrytake become O(1) slot reads; claim checks carry_len[slot]
    before polling.
B2. Single poll array scan: recscan builds the parked pollfd array
    and polls once, then claims a ready slot; replaces up to N
    per-fd poll syscalls per scan pass.
B3. Anti-herd scan token: one scanner at a time, others stay in
    poll-block; cuts redundant scans and ctxt switches, but
    changes wakeup semantics (silent/starvation parity risk).

Recommendation: B1+B2 together (same code region, semantics
preserved), reprice same-window; B3 only if ctxt residual stays
dominant after B1+B2. Gates before any landing claim: same-window
W1 AB vs A3, silent 20/20 both arms, acceptance 49/0, test_sci
456/0, gtdiff 10/0, plus pipelined-carry and overflow counterexamples
re-probed (parking restructure touches carry ownership).
