# ruili-sart segment47 RESULT (2027-01-02)

Provider stream write/read/peek/close overrides;
seg46 accept_src provider hang fixed. Provider-gated
only, defaults unchanged. Base c3bf99a3 (seg46),
DESIGN f330302b. Artifacts
~/workspace/rattle-refactor/seg47-out/ (diff47.py,
default/ and provider/ sweep jsonl + per-case dirs,
probe.sa, accept/).

## Change (2 files)

ec_body_af (p01.rt) +4 provider-only names:
sa_std_net_tcp_stream_write/read/peek (n>=4),
sa_std_close (n>=1). Helpers in ec_helpers_au
(p02.rt) after seg40 box wrappers:
sa_cx_prov_stream_fd/write/read/peek,
sa_cx_prov_std_close.

Handle resolution: box pointer (h > 0xffffffff,
deref {raw fd}, validate <= INT32_MAX) -> raw fd;
live mirror ent (kind2; close kinds 1/2/3 or fs)
-> native helper; bear handle raw+1000000 -> raw
fd; else native fallback (write/read/peek 2,
close std 1..3 -> 0 else 2). Mirror-first for
small ints since mirror/bear domains overlap at
base 1000000. Semantics mirror native arms (i63
len, 1GiB cap, single write, fs_read_into read,
MSG_PEEK peek, null-out 6 after IO). Box/bear
close closes raw fd, drops mirror ents holding
that fd (stale-ent double-close hazard), second
close -> 2.

## Verification

Cold build 17/17 rc0 3.398s, bin 11,713,504B.
hello/fib/vtable default C byte-identical to
seg42 (10115/11920/12497B, md5 same), cc+run rc0.

accept_src provider: build-c/cc/run rc0, stdout
byte-identical to OCaml/weak (wr=0 rd=2 hb=104,105
cl=0 ...), was deterministic timeout seg46.

Probe (provider, probe.sa): box pair write/peek/
read/close all rc0 n=2 bytes hi, second close 2;
bear socketpair write/peek/read/close rc0,
second close 2; mirror from_raw_fd write/close
rc0; bad handle 42 write/close 2; std close(1) 0.

Full 478 both modes (seg42/46 calibre, 3 slices):
default match355 / both_reject115 / mismatch1
(http2settings calibre) / timeout_both4 /
timeout_ocaml3 / cc_fail0 / silent0 (39.1/46.1/
37.5s); provider identical totals (38.8/47.7/
37.8s). Per-case category diff provider vs
default 0; vs seg46 provider exactly one:
281fbab89b accept_src timeout_sart -> match.

## Registered, not done

- Defaults unchanged; weak default flip still
  pending ruling, provider stays opt-in (seg44).
  Provider full-478 now equals default baseline;
  that removes the seg46 contract-gap blocker but
  is not itself a default ruling.
- Bear handle colliding with a live mirror ent of
  a different fd: mirror wins, registered
  ambiguity (mixed-mode class, seg44). Other
  handle-taking names outside override set (e.g.
  stream try_clone/set_* opts, udp family) still
  native-only on box handles; not measured.
- ococ194 not rebuilt this segment; units contain
  no sa_std_close/stream_write callers (seg42
  units grep), retest candidate at next freeze.
- Mixed-mode TU linking no diagnostic; whole-SA
  64MiB cap unchanged; real model/session
  dialogue untested.
