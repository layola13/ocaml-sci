# ruili-sart segment47 DESIGN (2027-01-02)

Provider stream write/read/close overrides, fixing
seg46 accept_src provider hang. Provider-gated only,
defaults unchanged. Base c3bf99a3 (seg46).

## Problem

Seg40 fd-out overrides (unix/tcp listen/connect/pair/
accept) write a box pointer {raw fd} into the out
slot. Programs mixing those producers with native
sa_std_net_tcp_stream_write/read/peek or sa_std_close
pass the box pointer as handle; native arms look it up
as a mirror handle, find nothing, write nothing /
close nothing. accept_src (281fbab89b) then blocks in
raw read: provider match354 vs default/weak match355,
timeout_sart1, deterministic (seg46).

## Fix shape

Add to ec_body_af (provider only, p01.rt) 4 names:
sa_std_net_tcp_stream_write/read/peek (n>=4) and
sa_std_close (n>=1), forwarding to new helpers in
ec_helpers_au (p02.rt) after the seg40 box wrappers.

Handle resolution in provider mode, three shapes:
- box pointer (h > 0xffffffff): deref {raw fd},
  validate fd <= INT32_MAX else loud 2.
- native mirror handle (net fd ent kind2 present;
  for close kinds 1/2/3 or fs ent): native helper,
  preserving programs whose producer is outside the
  override set (try_clone, from_raw_fd, udp, fs).
- bear handle (1000000 <= h, raw = h-1000000):
  raw fd ops, same shape shutdown/set_nonblocking
  overrides already assume (komodo u_*).
Otherwise native fallback (close: std 1..3 -> 0,
else 2; write/read/peek: 2).

Mirror-first for small ints: mirror and bear numeric
domains overlap (both base 1000000); an existing
mirror ent is unambiguous evidence of mirror shape.
Bear handle colliding with a live mirror ent of a
different fd remains a registered ambiguity, same
class as seg44 mixed-mode TU.

Semantics mirror native arms: write len via
sa_cx_i63, cap 1GiB, null buf with len>0 -> 6,
single write(2), out slot = n, null out -> 6 after
write; read via sa_cx_fs_read_into (cap<=0 -> 0,
null buf consumes), null out -> 6; peek recv
MSG_PEEK, null buf via temp. Close: box/bear ->
close(raw), remove mirror ents holding that fd
(stale-ent double-close hazard), rc 0, already
closed -> 2 (native second-close shape).

## Verification

Cold build 17/17; hello/fib/vtable default C byte
identical to seg45/46; accept_src provider rc0
stdout == OCaml/weak; probe SA: unix pair box
write/read/peek/close + bear write/read/close +
mirror write/close shapes; 478 spot-check 15 default
+ provider spot-check incl accept_src, no regression.
RESULT + commit on ruili-sart, no push (main pushes).
