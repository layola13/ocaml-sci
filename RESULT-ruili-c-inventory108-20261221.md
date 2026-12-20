# RESULT inventory108 — 68-name order + interp gettimeofday mirror (2026-12-21)

Segment: muse relay 74375 ruling: the remaining 68
interp-unimplemented libc-direct names are ordered by
ococ actual call frequency first, then string/memory
family, and worked name by name without waiting.
This segment computes the full ordered 68-name table
from disk and implements the first name only
(gettimeofday).

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory108`,
  branch `ruili-c-inventory108`, baseline inventory107
  head `4120e4f0313d49458c513520789fcac88de82e04`
  (tanh implemented, suite 1074/1 ws flaky, libm
  22-name family complete).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout;
  remote `ruili-c` still f7ae4a0 per the dispatch
  baseline, nothing pushed by this segment. Merge into
  ruili-c waits for the resweep99 release, together
  with inventory63-107; the main session pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## The 68 names: method (reproducible)

- libc-direct list: the string literals of
  `libc_externs` in `lib/emit_c.ml` at baseline
  4120e4f: 172 names.
- interp-implemented names: quoted arm alternatives
  on lines starting with `|` (text before `->`) inside
  `call_builtin` in `lib/interp.ml` at baseline
  (lines 15351-37391, ending at the unknown-extern
  raise). Multi-name arms count every alternative
  (e.g. `"memcpy" | "memmove"`).
- Difference: 172 - 104 implemented = **68**,
  exactly the dispatched count. Cross-check: none of
  the 68 appears as a quoted string anywhere else in
  interp.ml except `abort` as a panic label, so none
  is implemented by another route.
- Frequency (ococ actual call frequency): in
  `~/workspace/ococ` at head
  `508f351de2f4b9d1257947b265e6f2074e0f7c08`,
  excluding `.git/` and `_build/`, count per name
  (a) occurrences of `Unix.<name>` in the 848
  `.ml`/`.mli` files (the OCaml call sites of the
  corresponding Unix function; the lookbehind
  excludes `Foo.Unix.<name>`), plus (b) bare
  `<name>(` calls in the 6 `.c`/`.h` files.
  Raw word occurrence was measured and rejected as
  themeasure: it counts OCaml's own vocabulary, not
  libc calls (bind 922 as a word vs 26 Unix.bind;
  access 429 vs 17; fork 467 vs 37; send 375 vs 0).
  Known limits of the chosenmeasure, registered: calls
  through `open Unix`, local aliases, or differently
  named OCaml wrappers (e.g. readdir via
  Unix.readdir is absent because ococ uses its own
  wrapper) count 0; comments/strings containing
  `Unix.<name>` would count (none audited out).
- Tie-break: string/memory family first, then name
  order. None of the 68 is a str*/mem* string/memory
  name (that family is already implemented), so all
  ties, including the 31 zero-frequency names, fall
  through to plain name order.

| # | name | freq | # | name | freq |
|---|---|---|---|---|---|
| 1 | gettimeofday | 478 | 2 | mkdir | 310 |
| 3 | pipe | 107 | 4 | waitpid | 97 |
| 5 | kill | 85 | 6 | stat | 74 |
| 7 | dup2 | 68 | 8 | getpid | 62 |
| 9 | chmod | 52 | 10 | unlink | 41 |
| 11 | fork | 37 | 12 | isatty | 36 |
| 13 | bind | 26 | 14 | getsockname | 26 |
| 15 | listen | 25 | 16 | setsockopt | 25 |
| 17 | lstat | 22 | 18 | _exit | 18 |
| 19 | tcsetattr | 18 | 20 | access | 17 |
| 21 | realpath | 17 | 22 | symlink | 16 |
| 23 | lseek | 14 | 24 | connect | 13 |
| 25 | tcgetattr | 8 | 26 | socketpair | 7 |
| 27 | utimes | 6 | 28 | shutdown | 4 |
| 29 | execvpe | 3 | 30 | fsync | 3 |
| 31 | getuid | 3 | 32 | gethostbyname | 2 |
| 33 | gethostname | 2 | 34 | recv | 2 |
| 35 | fcntl | 1 | 36 | ioctl | 1 |
| 37 | mkfifo | 1 | 38 | _Exit | 0 |
| 39 | _getpid | 0 | 40 | abort | 0 |
| 41 | chown | 0 | 42 | chroot | 0 |
| 43 | clock_gettime | 0 | 44 | closedir | 0 |
| 45 | fchown | 0 | 46 | freeifaddrs | 0 |
| 47 | getgid | 0 | 48 | gethostbyaddr | 0 |
| 49 | getifaddrs | 0 | 50 | getpeername | 0 |
| 51 | getppid | 0 | 52 | getsockopt | 0 |
| 53 | htons | 0 | 54 | if_nametoindex | 0 |
| 55 | inet_addr | 0 | 56 | inet_ntop | 0 |
| 57 | nanosleep | 0 | 58 | ntohs | 0 |
| 59 | opendir | 0 | 60 | poll | 0 |
| 61 | readdir | 0 | 62 | recvfrom | 0 |
| 63 | send | 0 | 64 | sendto | 0 |
| 65 | setgid | 0 | 66 | setgroups | 0 |
| 67 | setuid | 0 | 68 | truncate | 0 |

## Implementation: gettimeofday (rank 1, freq 478)

- `lib/interp.ml` +62: gettimeofday arm beside time.
  Semantics measured on the host glibc 2.39 with a C
  probe before implementing (errno preset 42,
  -fno-builtin so the libc entry itself is measured):
  success returns 0, errno untouched; non-null tv
  receives tv_sec/tv_usec as i64 LE (usec 0..999999),
  interior pointers included, neighbouring bytes
  untouched; NULL tv accepted, writes nothing;
  non-null tz receives tz_minuteswest=0,
  tz_dsttime=0 as i32 each (also under
  TZ=America/New_York), with or without tv;
  successive calls non-decreasing; wild tv and wild
  tz both segfault in glibc (rc 139). The arm reads
  the real wall clock (Unix.gettimeofday, the time
  shape), writes tv before tz, never touches errno;
  wild pointers follow the time loud trap
  (non-pointer non-null Runtime_error, wild block
  Panic 105/101 in mem_store), registered divergence
  from the glibc segfault, safe side.
- `lib/emit_c.ml` +20/-1: gettimeofday was already in
  libc_externs (resolves against libc, never weak-
  stubbed), but no preamble header declared it, so a
  gettimeofday-only program's generated C carried an
  implicit declaration (measured under
  -Werror=implicit-function-declaration). emit_c now
  self-declares it beside select/accept: guarded
  <sys/time.h> include plus
  `extern int gettimeofday(struct timeval *, void *);`
  (compatible beside the header's restrict form and
  the tui chunk's identical local declaration;
  Windows has no gettimeofday, registered).
- `test/test_sci.ml` +166: one dual-end pin (emit_c +
  interp, same line `fails=0 e=42,42,42`).
  Relational, since wall-clock values cannot pin
  literally: return 0, tv_sec in a sane window and
  within 2s of time(0), tv_usec in range, interior
  tv pointer with guard bytes untouched, tz zeroed
  with guard untouched, NULL tv/tz accepted, NULL tv
  with tz still zeroes tz, successive calls
  non-decreasing within 60s, errno preset 42
  untouched throughout.

## Verification

- Fail-before: minimal gettimeofday probe interpreter
  rc1 `unknown extern 'gettimeofday'`; generated C
  had no <sys/time.h> (grep count 0) and failed
  -Werror=implicit-function-declaration (implicit
  declaration of gettimeofday). The standalone glibc
  probe readings are in the implementation section.
- Pass-after: probe both ends rc0, byte-identical
  line `fails=0 e=42,42,42` (C end at both -O1 and
  -O2); generated C now includes <sys/time.h> and
  the self-declaration and compiles under
  -Werror=implicit-function-declaration. Full suite
  first run: **1077 passed; 0 failed; 0 skipped**
  (1077 = 1075 baseline total + 2 new pins;
  `emit_c gettimeofday` / `interp gettimeofday` ok;
  the inventory107 ws flaky name
  `emit_c core_http_client_ws` passed this run, so
  no failure to attribute). Suite and probe residue
  under the worktree cleaned, tree clean at closing.

## Commits

- checkpoint `2e862ac262ad2f10e336c35b9cc0077f314b16c4`
  (interp gettimeofday + emit_c self-declaration +
  dual-end pin, unproven at commit time;
  3 files, +248/-1)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 67
(68 - 1; gettimeofday now present). Next name in
the muse 74375 order: **mkdir** (rank 2, freq 310).
resweep99 closing and ococ hello still await the
user's own release.
