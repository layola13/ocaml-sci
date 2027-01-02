# ruili-sart segment46 RESULT (2027-01-02)

Provider-mode full 478 + weak-mode full 478 readings.
No default flipped, no code change.
Base 0434edcb (seg45). Artifacts
~/workspace/rattle-refactor/seg46-out/ (diff46.py,
weak/ and provider/ sweep jsonl + per-case dirs).

## Method

Same calibre as seg42 full 478: 475 corpus + hello/
fib/vtable, both versions build-c -> cc -O1 -> run,
rc/stdout compare, 3 slices 0-160/160-320/320-478,
4 workers, SA_EMIT_C_* env stripped. Only sart
build-c flags differ per mode: weak = --weak-state,
provider = --provider (implies weak-state, seg45).
Cold build 17/17 rc0 3.614s, bin 11,709,408B
(seg45 size).

## Weak mode: identical to default baseline

Slices 38.7/48.2/37.1s. Totals: match355 /
both_reject115 / mismatch1 (http2settings_src
calibre diff) / timeout_both4 / timeout_ocaml3 /
cc_fail0 / silent0. Per-case category diff vs seg42
default: 0. Sart rc/stdout diff vs default: 0.
Sart C total 7,825,502B vs default 7,708,515B
(+116,987B macro header + SA_WEAK_STATE lines).
Seg44 weak-default condition (full-478 confirm)
is now met on readings; flipping still needs
ruling.

## Provider mode: one category diff, registered

Slices 38.4/46.3/38.7s. Totals: match354 /
both_reject115 / mismatch1 (same http2settings) /
timeout_both4 / timeout_ocaml3 / timeout_sart1 /
cc_fail0 / silent0. Sart C total 7,827,268B.

Only per-case diff vs seg42 default:
281fbab89b accept_src match -> timeout_sart.
Deterministic: provider bin rerun x2 both timeout
(rc124 at 5s), weak bin and OCaml bin rc0 same
stdout. Strace: unix_listen/connect/accept all
succeed (listener fd3 reused, accept=5), then
hang in read(5). Cause: program mixes provider
fd-out names (sa_std_net_unix_listen/connect,
box handle) with native sa_std_net_tcp_stream_write
on the box handle; write arm is not in the
provider override set, interprets box pointer as
mirror handle, writes nothing, raw read blocks.
Provider contract gap for stream write/read/close
family on box handles, registered not fixed here;
provider stays opt-in (seg44/45), no silent wrong
answer (loud hang, timeout category).

## Registered, not done

- No default flipped. Weak readings support
  default-on pending ruling; provider keep opt-in.
- accept_src provider hang above: candidate
  override family sa_std_net_tcp_stream_write/read
  (+close already covered?) needs its own segment
  with probe; not measured beyond this case.
- Mixed-mode TU linking still no diagnostic;
  whole-SA 64MiB cap unchanged; real model/session
  dialogue still untested.
