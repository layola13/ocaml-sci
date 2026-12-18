# Segment R watch-round supplement (muse 64550)

Landing commit 6b5945b / remote 40d8fc11 (tree 1b44a564) carries
two emit_asm fixes; the landing report (sent 64635) describes the
plain-path deadline gates. This supplement records the second
mechanism and the watch round's independent readings.

## Stranded-slot mechanism (entry-init fix)
.Lh_acc_body never initialized [rsp+248] (recycled-claim flag),
[rsp+336] (total head deadline) or [rsp+1384] (claimed slot).
The rqfresh entry into .Lh_acc_accepted bypasses freshgo's
[rsp+248]=0, so a stale 248=1 from the previous accept call on
the same stack made allocbuf_body free the stale slot. A parked
drip conn in that slot kept its bitmap bit with recycled=0, so
the sweep and the claim paths both skipped it forever: the fd
stranded (slowhead survived_drip). slanginx never calls plain
accept (only accept_v2/try_ready_v2), so this, not the plain
path, produced the slanginx-visible escapes. Fix: initialize
248/336/1384 at body entry.

Pre-fix evidence (r_strand.log): 1 survived_drip; after the
probe the server held fd=8 CLOSE-WAIT with 10 unread bytes,
fds 6->8, still held 8s later. A blocking recv would have
woken on FIN; persistent CLOSE-WAIT is stranding.

## Watch-round gates (binary fbcfbb8c, .s byte-identical to the
## landed tree rebuild)
- GT baseline differential (r_base_*.json): GT slowhead 6/6
  eof 0.06-0.16s; ours pre-fix 4 eof + 2 survived_drip.
- slowhead x3 post-fix: 6/6 eof each, normal 20/20,
  fds_after=6 (r_slowhead1-3.json, r_verify.log).
- extra probes (r_extra.json): head completing at 0.9s served
  200 (inside the 1s bound; GT race-closes some such heads,
  registered residual), 1.5s closed, slow body closed 0.6s
  GT-equal.
- range differential md5 6811b5e6 = GT json; churn 0/4000 x2
  fds/rss flat; acceptance 49/0; gtdiff 10/0; silent 20/20;
  stallrepro fresh conn served; counter GT-equal classes.
- test_sci 456/0 clean single run (r_test_sci3.log); two
  concurrent-load runs flaked on disjoint service-e2e cells
  (453/3 ssh+pg, 451/5 dtls), priced load flake.
- Wiring note: first silent/stall/counter attempt ran the
  stale cell8 binary 5589d79e (pre-sweep-fix); rerun with the
  R binary in r_gates2.log is the valid reading.
