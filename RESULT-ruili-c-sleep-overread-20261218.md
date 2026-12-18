# RESULT ruili-c sleep strict-C99 + missing over-read repair (2026-12-18)

Muse relay 62033 ruling: esc_html expand (done, previous
segment), sleep_ms fix, missing over-read fix; json empty
key and abort/AGENTS/emit_asm stay registered.

Baseline: `ruili-c` head
`68bf23ef425458ff92820ed10a4bd26b9e0baece` (sa_esc_html,
suite 669 passed; 0 failed), local `~/workspace/ocaml-sci`,
OCaml 5.3.0/dune 3.25.0, no 25027, SAB / repo AGENTS.md /
emit_asm / interpreter untouched.

Commits:
- checkpoint `66f218135300e91a243165dd3d79159922f2f253`
  (2 probes into test_sci, +208 lines)
- implementation `377039f3ab202b179e54259837aa1b565c468f59`
  (lib/emit_c.ml +99/-15)
- this RESULT (new head)

## Sleep strict-C99 repair

Root cause: under `-std=c99` glibc hides `CLOCK_MONOTONIC` /
`CLOCK_REALTIME` and the `clock_gettime`/`nanosleep`
prototypes, so the io_time and task helper blocks took the
`SA_CX_HAVE_CLOCK 0` fallback: `sa_time_sleep_ms/ns` and
`sa_task_sleep_ms/ns` were no-ops and `sa_time_instant_ns`
fell back to `time(0)` second resolution (registered in
RESULT-ruili-c-http-client-20261218.md; the http_client
probe busy-waited around it).

Fix: one identical clock block in both helper blocks. When
the `CLOCK_*` macros are visible, the header prototypes and
`struct timespec` are used as before. When they are absent
on a known POSIX target (Linux/macOS/FreeBSD/NetBSD/
OpenBSD), `clock_gettime`/`nanosleep` are self-declared over
an ABI-identical `struct sa_cx_timespec { long tv_sec; long
tv_nsec; }` (time_t and long are both long on the LP64
POSIX targets) with the platform clock ids (REALTIME 0
everywhere; MONOTONIC Linux 1, macOS 6, FreeBSD 4,
NetBSD/OpenBSD 3). Macro redefinitions between the two
blocks are identical and the struct definition is guarded,
so a TU emitting both blocks compiles clean. Unknown
targets keep the old fallback. No new link dependencies;
`clock_gettime`/`nanosleep` were already in libc_externs.

## Missing over-read repair

Root cause (RESULT-ruili-c-resweep3-20261218.md): the
missing-template example passes a pointer value as
`path_len`; the interpreter `bytes_of_ptr` bounds-catch
returns 6, generated C segfaulted in
`memchr`/`malloc`/`memcpy` at huge length in
`sa_cx_fs_canonicalize` (its own copy logic) and in the
shared `sa_cx_fs_path` helper behind the other fs path arms.

Fix: cap path lengths at 1 MiB (`SA_CX_FS_PATH_MAX`) in
both places and fail with the interpreter catch-all codes
instead of over-reading; malloc results are now checked.
Legit paths past the cap fail ENAMETOOLONG in the
interpreter, which `fs_err_code` also maps to 6, so the cap
aligns on every syscall arm (exists 3 / try_exists 0+out 0
via the shared helper, read_link 6, canonicalize 6 with
out 0). Scope is the registered arm plus the shared fs
path helper; the process argv/str copy helpers keep the
same over-read shape (registered residual below).

## Probes and readings

Two differential cases, expectations verified against the
interpreter (`main.exe run`, both ok) before encoding:
`core_sleep_real` (8 checks: 30ms sleeps on
sa_time_sleep_ms/ns and sa_task_sleep_ms/ns each pin
>= 20ms elapsed on sa_time_instant_ns) and
`core_fs_huge_path` (11 checks: 2^40 path_len on
canonicalize/read_link/exists/try_exists plus legit
exists/canonicalize-echo arms).

- Manual fail-before (build-c, `-std=c99 -pedantic-errors
  -Wall -Wextra`): sleep probe `err` exit 1 in 0.001s;
  huge-path probe segfault exit 139. Interpreter both ok
  (sleep probe 0.22s wall including startup).
- Fail-before full suite: **668 passed; 3 failed;
  0 skipped** — the two new probes plus the pre-existing
  `tls server asm 1302 mtls openssl` flaky.
- Pass-after full suite: **671 passed; 0 failed;
  0 skipped**, no new failing names (669 baseline + 2).
- Manual pass-after: both probes build-c
  `-std=c99 -pedantic-errors -Wall -Wextra` zero warnings,
  run ok (sleep probe 0.122s wall = 4 x 30ms real sleep);
  default gnu17 compile also clean and ok (macro-visible
  path); ASan/UBSan (`-fno-sanitize-recover=all`,
  detect_leaks=0) both ok.

## Residuals

- Canonicalize no-root echo of a legit input past 1 MiB
  returns 6 here vs verbatim echo rc 0 in the interpreter
  (registered in code comment); every other capped arm
  aligns via ENAMETOOLONG -> 6.
- Process argv/str copy helpers (`sa_cx_proc_argv`,
  `sa_cx_proc_str`) keep the huge-length over-read shape;
  outside the registered arm, not touched.
- The self-declared clock prototypes assume the libc hides
  them exactly when it hides `CLOCK_*` (glibc strict mode);
  a libc declaring them with `struct timespec *` while
  hiding the macros would conflict — none known among the
  listed targets. Windows keeps the no-clock fallback
  (sleep no-op, second-resolution instant), unverified.
- Oversized positive length / small buffer over-read in
  data arms, narrow-declaration truncation, partial
  override, abort-vs-sentinel, repo AGENTS.md deferred,
  emit_asm divergences, json empty-key crash alignment:
  unchanged, rulings pending with muse.
- Remaining stub is only the ruled strong-symbol /
  not-mirrored set (tls/ssh/quic/db + C/ts/keyring).
