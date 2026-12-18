# RESULT ruili-c process argv/str over-read repair (2026-12-18)

Registered residual from RESULT-ruili-c-sleep-overread-20261218.md:
process argv/str copy helpers kept the huge-length over-read
shape. Self-taken under the 2026-12-17 proactive order.

Baseline: `ruili-c` head
`3c4c1ac750eb77287135463ef941014d2a033417` (sleep/over-read
repair, suite 671 passed; 0 failed), local
`~/workspace/ocaml-sci`, OCaml 5.3.0/dune 3.25.0, no 25027,
SAB / repo AGENTS.md / emit_asm / interpreter untouched.

Commits:
- checkpoint `55a8c53` (probe into test_sci, +102 lines)
- implementation `ba58103` (lib/emit_c.ml +25/-5, probe
  TRUE const restored, see readings note)
- this RESULT (new head)

## Audit

Copy helpers taking caller ptr+len into memchr/malloc/memcpy
without a length cap, by shape:

- Fixed this segment (path/argv-shaped, interpreter
  bounds-catch returns 6): `sa_cx_proc_parse_argv` (entry
  count and per-entry slen), `sa_cx_proc_str` (cwd/arg0/
  chroot), process groups count, `sa_pty_spawn` (file len,
  argv count, per-entry slen — same shape, found in audit),
  cookie jar `sa_cx_ck_path_arg` (save/load path), unix
  sockaddr helper (memchr ran before the len > 107 check).
- Already capped: fs path helper + canonicalize (previous
  segment, 1 MiB).
- Registered unchanged: data arms generally (crypto/string/
  json/http/net payload ptr+len copies) keep the oversized
  positive length / small buffer over-read class; capping
  those needs per-arm interpreter catch codes, not done here.

## Fix

Caps fail with the interpreter catch-all code 6 instead of
over-reading: per-string 1 MiB (same as fs path cap), argv
count and groups count 65536. Malloc results checked in the
touched helpers. Legit argv/path strings past 1 MiB diverge:
interpreter accepts up to its bounds, C returns 6 (exec
would fail E2BIG/ENAMETOOLONG past ARG_MAX/PATH_MAX in
practice; registered). Unix sockaddr huge len now returns
err 6 before memchr (was memchr over-read, then 6; a huge
len containing an early NUL previously returned 3).

## Probes and readings

One differential case `core_proc_huge_argv`, 9 checks,
expectations verified against the interpreter
(`main.exe run` ok) before encoding: 2^40 slen on spawn,
2^40 cwd len on spawn_cwd, 2^40 file len on pty_spawn —
each rc 6 with out slot 0 — plus legit run/wait echo.
Huge argv count is not probed: the interpreter loops on
zeroed entries past the allocation (non-terminating,
measured 60s timeout), C caps and returns 6; registered
divergence.

- Manual fail-before (build-c, `-std=c99 -pedantic-errors
  -Wall -Wextra`): segfault exit 139. Interpreter ok.
- Fail-before full suite: **671 passed; 1 failed;
  0 skipped** — the new probe, but as trap UnknownRegister:
  probe insertion dropped the TRUE const, so the suite
  fail-before did not exercise the segfault; the manual
  fail-before above is the segfault evidence. TRUE const
  restored in the implementation commit, checks unchanged.
- Pass-after full suite: **672 passed; 0 failed;
  0 skipped**, no new failing names (671 baseline + 1).
- Manual pass-after: probe build-c `-std=c99
  -pedantic-errors -Wall -Wextra` clean, run ok;
  ASan/UBSan (`-fno-sanitize-recover=all`, detect_leaks=0)
  ok.

## Residuals

- Data-arm over-read class (above) unchanged, ruling/scope
  pending with muse.
- Huge argv count: interpreter non-terminating vs C rc 6.
- Legit >1 MiB argv/path strings rc 6 vs interpreter
  accept, registered above.
- Narrow-declaration truncation, partial override,
  abort-vs-sentinel, repo AGENTS.md deferred, emit_asm
  divergences, json empty-key crash alignment: unchanged.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
