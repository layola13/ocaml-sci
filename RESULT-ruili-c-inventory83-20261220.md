# RESULT inventory83 — interp select mirror (2026-12-20)

Segment: muse relay 73199 ruling, census order
continued: rmdir (inventory80), socket
(inventory81) and link (inventory82) done, then
select; accept next, libm deferred. This segment
implements select only. accept/pselect verified
armless in lib/interp.ml (no dispatch arm for
either) and registered only, not implemented --
pselect is a different name and was not expanded;
libm untouched.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory83`,
  branch `ruili-c-inventory83`, baseline inventory82
  head `478a2f5` (link implemented, suite 1023/0).
  A prior worker checkpointed the implementation
  (`0104f13`) then timed out before the full suite,
  RESULT and bundle; this continuation verified the
  checkpoint, cleaned the `.tmp/` residue, ran the
  full suite and closed the segment.
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched
  throughout; remote `ruili-c` still f7ae4a0 per
  the dispatch baseline, nothing pushed by this
  segment. Merge into ruili-c waits for the
  resweep99 release, together with inventory63-82;
  the dispatcher pushes the isolation branch and
  reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: select

- `lib/interp.ml` +302: select arm after link.
  fd_set is a 128-byte bitmap in the block memory
  model (FD_SETSIZE 1024, fd at byte fd/8 bit fd%8,
  the glibc layout measured: FD_SET(9) is byte 1
  value 2, FD_SET(63) byte 7 value 128, FD_SET(64)
  byte 8 value 1); the SA program builds and reads
  it with ordinary byte loads/stores. timeval is
  two i64 LE at +0/+8. Semantics measured on the
  host glibc with a C probe before implementing
  (errno preset 42 throughout): success returns
  the ready count summed over the three sets (the
  same fd ready in read and write counts twice),
  errno untouched, result bits written back over
  8*ceil(min(nfds, fdtable)/64) bytes (nfds 0
  writes nothing, bits past that range keep their
  input values); timeout expiry returns 0 with
  the timeval written back 0,0; a ready return
  writes back the remaining time, and so do the
  EBADF and nfds<0 EINVAL errors with the sets
  untouched. A negative tv_sec or tv_usec is
  -1/EINVAL 22 with sets and timeval untouched,
  checked before nfds and before bad fds;
  tv_usec >= 1000000 is normalised and waited out,
  not an error. nfds truncates to i32 like the C
  declared-ABI cast; nfds above FD_SETSIZE works
  (2048 and 100000 measured with a big enough
  buffer). The kernel only examines fds below
  the process fdtable size: a set bit for an
  unopened fd below that bound is -1/EBADF 9
  (sets untouched, even beside a ready fd), at
  or above it the bit is silently ignored and
  preserved -- mirrored by reading FDSize from
  /proc/self/status when nfds or a bad fd reaches
  past 64 (64 where /proc is unavailable).
  Readiness itself is one Unix.select over the
  verified-open fds (fstat openness check).
  NULL sets are empty, NULL timeval blocks until
  ready (all NULL with a zero timeval returns 0).
- `lib/emit_c.ml` +28/-5: preamble self-declaration
  `extern int select(int, fd_set *, fd_set *,
  fd_set *, struct timeval *);` with a guarded
  <sys/select.h> include when select is declared
  (!WIN32 guard; windows has no select declaration
  in the preamble guard, registered). Without it
  the C end was an implicit declaration whenever
  no sa_net_*/sa_term_* name pulled in a helper
  chunk's <sys/select.h> (measured on a minimal
  select-only probe); the term chunk's identical
  prototype beside the header's restrict form is
  the precedent for compatibility.
- `test/test_sci.ml` +628: one dual-end pin
  (emit_c + interp, same line) plus one loud check.
  The pin covers nfds 0 (sets/timeval shapes),
  all-NULL sets with zero timeval, ready read/
  write/except counting, NULL timeval blocking
  until ready, timeout expiry, nfds truncation
  (2^32+ff+1 selects ff), nfds 2048 over a
  512-byte zeroed set, except-only with the bit
  cleared, a dup alias selectable, bad-fd EBADF
  below the fdtable bound and ignored above it,
  negative timeval EINVAL, nfds<0 EINVAL, and an
  80ms wait. Every created file is removed by the
  pin itself.

## Registered divergences

Not dual-pinned, not claimed consistent: an open
fd at or above FD_SETSIZE in a set raises
Runtime_error where glibc waits on it (Unix.select
rejects fd >= 1024 with EINVAL), the socket loud
safe-side shape; nfds above FD_SETSIZE with only
low fds set works. The fdtable bound is this host
process's table, which host baseline fds may have
grown past the standalone C program's. The wait
float is capped at 1e9 seconds (Unix.select
rejects larger timeouts with EINVAL; glibc accepts
tv_sec up to LONG_MAX and caps internally) while
the timeval writeback is computed from the
original value minus monotonic elapsed, so only a
wait past the cap diverges. EINTR returns -1 with
the modelled errno and the remaining timeval,
sets untouched (kernel leaves them undefined; not
probe-measured). Wild set/timeval pointers raise
Runtime_error where glibc returns -1/EFAULT 14
(pinned loud), the file_cstr loud shape; a set
buffer shorter than the writeback range grows
zero-filled (slack model) where C reads and writes
adjacent memory. Windows has no select declaration
in the preamble guard. accept and pselect remain
unimplemented names.

## Verification

- Fail-before (prior worker, recorded in the
  checkpoint comments): pin interpreter rejected
  select as an unknown extern; generated C for a
  minimal select-only probe carried no declaration
  (implicit) whenever no sa_net_*/sa_term_* name
  pulled in a helper chunk's <sys/select.h>. The
  standalone glibc probe readings are in the
  implementation section above.
- Pass-after: full suite re-run this continuation,
  first run: **1026 passed; 0 failed; 0 skipped**
  (1023 + 3 new pins, `emit_c select` /
  `interp select` / `interp select loud` all ok).
  No flaky failure this segment, no rerun needed.
  Suite and probe residue under the worktree
  cleaned, tree clean at closing.

## Commits

- checkpoint `0104f13e6a2135cadaf2b0ccf04051618adec215`
  (interp select + emit_c decl + dual-end pin,
  prior worker, unproven at commit time;
  3 files, +953/-5)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 92
(93 - 1; select now present, accept/pselect
verified still armless). Next per muse 73199
census order: accept; libm family (22 names)
stays deferred. resweep99 closing and ococ hello
still await the user's own release.
