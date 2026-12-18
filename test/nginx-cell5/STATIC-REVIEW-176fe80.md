# Cell5 WIP static review (checkpoint 176fe80, 2026-12-17 22:0x round)

Build deferred: own-VM MemAvailable ~330MB (below build gate; cell3-era
precedent deferred at 257MB, ran at ~1.4G). Static review only; no
number below is a measured reading.

## What the WIP changes
- Multi-slot recycled pool: index = server*64+i (32 servers x 64).
  Data arrays sa_hs_recycled / sa_hs_carry_{buf,len,fd} sized
  .skip 16384 = 2048 entries. Confirmed in source.
- Accept side: scan pool, claim only a parked fd that is ready
  (carry pending for that fd, or poll-readable with 0 timeout);
  claim via lock cmpxchg on the recycled slot. If none ready but
  some parked: poll(listen + parked, -1), rescan; listen-ready
  falls to fresh accept.
- Carry take: scan this server's 64 carry slots for the claimed fd,
  xchg buf out, then read len, zero len/fd.
- req_free side: park leftover in any free carry slot (cmpxchg
  claim on buf, then len, then fd — x86 store order means fd
  visible implies len stored); [rsp+8]=2 ownership decided before
  fd publish; park fd in any free recycled slot; pool-full drops
  the carry slot and closes.
- Recycled-EOF: close, return buffer to cache under lock (lock ptr
  in r9 across the yield syscall, which clobbers rcx), re-enter
  pool scan instead of raw fresh accept.
- sa_hs_next / sa_hq_next allocation made atomic (lock xadd).
- Allocator recycling: json/fmt/growvec allocations moved to
  .Lsa_alloc, frees call .Lsa_free (fmt payload layout changed
  [len][cap][bytes] at +0/+8/+16, was +8-shifted bump layout).
- SIGPIPE ignored at startup (rt_sigaction 13 -> SIG_IGN), GT parity.

## Points the probes must price (not yet verified)
1. Carry-claim race: buf xchg precedes len read; a second worker's
   carrychk may see len>0 for a buf already claimed. The recycled
   cmpxchg serializes fd claim before carrytake, so only one worker
   reaches carryclaim per fd. pipeline8x3 should expose violations.
2. pollwait EINTR (rax<=0) falls to fresh accept — acceptable, but
   a signal-heavy run could starve parked fds; churn16x4 covers.
3. fmt layout change: every consumer of fmt strings must agree on
   the new +0 base (old code returned rax+8). grep consumers of
   .Lsa_fmt_finish results before landing; test_sci 456/0 is the
   first gate.
4. .Lsa_free additions on json/time buffer frees: double-free risk
   if a path frees the same buffer twice (magic check in .Lsa_free
   should no-op; verify).
5. overflow70 prices pool depth vs GT 64; PASS floor 32 in probe.

## Next step when memory recovers
dune build -j1 (TMPDIR on disk), test_sci, slanginx rebuild,
probe_multislot + probe_cell5_counter vs new build, GT arm on
25027 (slanginx-gt2 recipe), cell4/cell6 regressions, land.
