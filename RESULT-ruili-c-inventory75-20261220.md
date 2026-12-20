# RESULT inventory75 — fd family model pricing + interp read mirror (2026-12-20)

Segment: muse relay 72954 ruling: price the fd family
(read/write/open/close/dup) first, then implement read;
the libm family waits.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory75`,
  branch `ruili-c-inventory75`, baseline inventory74 head
  `783458bf45910871e6543d46cf35d9f6c05f4bb8` (census 102,
  exit implemented, suite 1000/0).
- Main tree `~/workspace/ocaml-sci` (ee5ca90 + resweep99
  RESULT uncommitted) untouched throughout; remote
  `ruili-c` still f7ae4a0. Merge into ruili-c waits for
  the resweep99 release, together with inventory63-74.
  Not pushed by this segment; the dispatcher pushes the
  isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## fd family: current-state evidence

Emit_c three tables (baseline): builtin_externs 8
(lib/emit_c.ml:197), core_externs 1135 (line 232),
libc_externs 172 (line 2636). All five names are
libc_externs: read/write (io+time_rest helper chunk),
open/close (fs segment-one), dup (fs segment-three).
None is builtin or core, so emit_c emits no definition
and no weak stub for them: a declared SA extern resolves
against true libc, call arguments cast to the declared
SA types (fd i32 truncates, count u64 passes through,
return i64 sign-extends). Census (inventory74): read
rank 2 (quoted=1, emit_c=50), dup 3, open 4, close 6
(emit_c=60), write 7 (emit_c=45); zero SA call sites
for all five at baseline, and zero interp arms
(`"read" ->` etc. absent from lib/interp.ml), so the
interpreter rejected all five as unknown externs
(loud safe-side) while emit_c ran them.

Declaration gap (measured this segment): the emit_c
preamble self-declares POSIX names with no ISO C
prototype (fileno/fdopen/getline/getdelim/mkstemp/
__errno_location/getcwd/chdir/readlink/getlogin,
lib/emit_c.ml ~2955) but none of the five. The fs/thr
helper chunks self-declare open/close/read/write/dup
for their own generated code, but only when an sa_std
family name pulls the chunk in. A program declaring
only read therefore compiled with an implicit
declaration (measured: cc -std=c99
-Werror=implicit-function-declaration fails on the
probe). Each of the five needs the same one-line
preamble self-declaration when implemented (read gets
it this segment; the identical redeclaration beside a
helper chunk's own is compatible, the readlink shape).

Interp fd model already in place (the pricing basis):

- Raw fd numbers are host fd numbers. fileno returns
  `Obj.magic fd` (the real number), mkstemp returns
  the real fd, fdopen takes a real fd number (fstat
  probe, /proc/self/fdinfo access-mode check),
  sa_std_fd_from_raw/into_raw/as_raw/dup_raw/close_raw
  and sa_std_fs_file_from_raw_fd all pass real numbers
  through, sa_fd_write writes the real fd (1/2 routed
  to the stdout/stderr capture callbacks instead).
  There is no virtual fd table and no number
  translation anywhere.
- The handle space is separate: fopen/fdopen and the
  sa_std_fs family return handles from fs_next
  (starting 1000000) keyed in fs_files to
  (Unix.file_descr, path), with per-handle EOF/error
  flags, ungetc pushback and append state. A handle
  number passed where a raw fd is expected is just a
  (usually invalid) host fd number; fileno is the
  bridge.
- Standard streams: fd 0 is the host stdin (scanf,
  getchar and sa_io_read all Unix.read Unix.stdin;
  the test harness redirects fd 0 to a temp file for
  stdin pins). fd 1/2 output normally goes through
  stdout_cb/stderr_cb capture (printf, sa_print_bytes,
  sa_fd_write 1/2, sa_io_write handles 2/3), so raw
  host fd 1/2 writes would bypass capture. sa_io
  handles are a third numbering (1=stdin, 2=stdout,
  3=stderr), not fd numbers.
- errno is the modelled numeric slot
  (__errno_location, errno-loc A): failures write the
  Linux code via unix_errno_code, success and EOF
  leave it unchanged, perror/strerror/sa_last_errno
  read it. Every fd-family failure below uses it.
- Buffer discipline: file_buf (fread/fwrite/getline)
  requires the whole span inside the destination
  block, null/wild/too-small loud Runtime_error
  (glibc EFAULT/UB, safe side). check_bounds instead
  grows slack. Pointer values decode via decode_ptr
  (VPtr or u64-encoded block id); overlay entries in
  the written span are cleared (readlink shape).
- Streams are unbuffered host fds: fopen is
  Unix.openfile, fread is a Unix.read loop, fclose is
  Unix.close plus table removal. scanf/getchar keep a
  stdin pushback slot (handle -1) that raw fd-0 reads
  cannot see (registered at scanf B).

## Model pricing: the five names

Shared model (no new skeleton needed): raw fd = host
fd, single Unix syscall per call, modelled errno on
failure (-1 return), success/EOF leave errno, fd
argument truncated to i32 (the C declared-ABI cast),
count is size_t (u64 slot). Because the kernel owns
the fd table, allocation (lowest free), aliasing
(shared offset and status flags), close-then-reuse
and partial transfer are inherited exactly, not
simulated. The observable divergences are the ones
registered per name below; none needs a virtual table,
and building one would break fileno/mkstemp/fdopen/
sa_std_fd_* interoperability that already exposes
host numbers.

### read(fd, buf, count) -> ssize_t — implemented here

- Normal/EOF/partial: one Unix.read into the block;
  returns bytes read, 0 at EOF, short counts as the
  kernel gives them (pipe/file partial transfer is
  the syscall's, not a loop — fread's loop is stdio
  semantics, not read's). Offset advances in the
  kernel, shared with dup aliases and FILE streams
  on the same fd, except stdio pushback (ungetc/
  scanf slot) is invisible to raw read, matching
  glibc where the pushback lives in the FILE buffer.
- count=0: a real zero-length syscall, so fd
  validation matches glibc exactly (measured: valid
  fd 0/errno untouched, invalid or write-only fd
  -1/EBADF 9, directory fd -1/EISDIR 21; NULL buf
  with count 0 returns 0 on a valid fd). Buf is not
  validated at count 0, as in glibc.
- Invalid/negative/write-only fd: -1/EBADF 9 from
  the syscall; directory fd -1/EISDIR 21; nonblocking
  empty -1/EAGAIN 11; all via unix_errno_code.
  Blocking fds block, as in C (the interpreter is
  synchronous; a blocking read on an empty pipe
  waits, same observable as the C end).
- Huge count: count >= 2^63 (signed-negative slot)
  is -1/EFAULT 14 after fd validation (measured
  glibc: bad/write-only fd still EBADF first,
  directory fd EFAULT not EISDIR, valid fd EFAULT
  even at EOF and with NULL buf). Implemented as a
  zero-length probe syscall (EBADF wins) then
  EFAULT. Counts below that are capped by the kernel
  (MAX_RW_COUNT) in C; here the transfer is capped
  at the destination block's remaining bytes instead
  (see buffer rule), so a huge-but-positive count at
  EOF returns 0 and with little data returns the
  data, matching C.
- Buffer rule: buf must decode to a live block with
  at least one byte remaining, else loud
  Runtime_error (null/wild/at-end; glibc -1/EFAULT,
  or 0 at EOF with NULL — registered divergence,
  the file_buf safe side). The transfer caps at the
  block remainder: never writes past the block
  (guard bytes pinned). Where C would write past
  the SA allocation (UB, or fortify abort), the
  interpreter returns a legal short read and the
  next call continues — registered divergence,
  safe side, and exact whenever available data fits
  the remainder (the normal case).
- EINTR: a Unix_error EINTR surfaces as -1/errno 4;
  the C end may instead restart (SA_RESTART) —
  registered, unpinned (no signal source in pins).
- Cost: one interp arm (~60 lines with comment) +
  one emit_c preamble declaration + one dual-end
  pin. No table, no skeleton.

### write(fd, buf, count) -> ssize_t — priced, not done

- Mirror of read: one Unix.write (not file_write_all's
  loop — partial writes must surface), -1/errno on
  failure, count=0 zero-length syscall fd validation,
  huge count EFAULT after EBADF, buf span capped at
  block remainder (source over-read past the block
  is the divergence to avoid; short write is legal).
- The one real decision: fd 1/2. Raw host write
  bypasses stdout/stderr capture (dual-end pins and
  run_module consumers would see nothing; the C end
  writes its real stdout). sa_fd_write precedent
  routes 1/2 through the callbacks and returns the
  full length. Pricing recommends the sa_fd_write
  route for write(1)/write(2), registering the
  divergences: after dup2/close redirection of fd 1
  the interpreter still captures where C writes the
  redirected target, and a closed fd 1 still
  "succeeds" in capture where C returns EBADF.
  Other fds are raw. (read(1) needs no such rule:
  it is EBADF on a write-only stdout both ends,
  but if the host stdout were readable the raw
  syscall is still the honest mirror.)
- SIGPIPE: C default disposition kills the process
  on a broken pipe; Unix.write raises EPIPE, so the
  interpreter returns -1/errno 32 and lives —
  registered divergence (sa_fd_write has it too).
- Cost: small, same shape as read (~60 lines + decl
  + pin); pin must cover capture routing, partial
  (pipe capacity is environment-shaped, so pin
  count>block-remainder short write or a regular
  file via fdopen/fileno), EBADF, count 0.

### open(path, flags[, mode]) -> int — priced, not done

- Variadic: SA declarations may carry 2 or 3
  parameters; the interpreter reads mode only when
  present (default 0o666 before umask, the fopen
  shape), emit_c passes declared arguments through
  the variadic prototype `int open(const char *,
  int, ...)`. A 2-parameter declaration with O_CREAT
  is UB in C (garbage mode); the interpreter's
  defined default is a registered divergence.
- Flags are Linux values; map access mode
  (0/1/2, 3 is invalid -1/EINVAL in glibc, measured
  class) plus O_CREAT 64, O_EXCL 128, O_TRUNC 512,
  O_APPEND 1024, O_NONBLOCK 2048, O_DIRECTORY
  65536, O_NOFOLLOW 131072, O_CLOEXEC 524288
  (Unix.set_close_on_exec), O_SYNC/O_DSYNC/O_RSYNC,
  O_DIRECT/O_LARGEFILE/O_NOATIME/O_PATH/O_TMPFILE
  have no Unix.open_flag: price unknown/unsupported
  bits as loud Runtime_error (safe side) vs glibc
  honouring them — registered; fs_open_flags (the
  sa_std_fs custom-flag mapper) is the precedent to
  reuse in shape, not in values.
- Path: file_cstr (null loud vs glibc EFAULT,
  registered); failure -1 with errno (ENOENT 2,
  EACCES 13, EISDIR 21 for write-open of a directory,
  ENOTDIR 20, EEXIST 17 with O_CREAT|O_EXCL, ELOOP
  40 with O_NOFOLLOW). Success returns the lowest
  free host fd (kernel allocation; the number itself
  is process-state-shaped, pins must be relational:
  >= 0, read/write back through it, distinct from
  simultaneously open fds).
- The returned fd is not registered in fs_files:
  it is a raw fd, usable by read/write/close/dup/
  fdopen/fileno-family bridges exactly as in C.
  Leaking it leaks a host fd in the interpreter
  process (same as C, but the suite process is
  long-lived — pins must close what they open,
  which prices close before or with open).
- Cost: medium (~80-100 lines: flag mapping is the
  bulk + decl + pin with temp files; pin cleanup
  needs close or fdopen+fclose).

### close(fd) -> int — priced, not done

- One Unix.close: 0 on success, -1/EBADF 9 on
  invalid or double close, errno untouched on
  success. Closing 0/1/2 is honoured (next open/dup
  reuses the number, kernel allocation both ends);
  interpreter capture callbacks are unaffected, so
  printf after close(1) still captures where C
  printf fails/loses output — registered divergence
  of the capture model, same family as write(1).
- Stale-handle hazard (the real cost): if the fd
  backs an fs_files stream or a net handle, the
  table entry still points at the now-closed (and
  possibly reused) number; a later fclose would
  close someone else's fd. Pricing: close must
  reverse-scan fs_files/net_streams/net_listeners/
  net_udps for the number and drop those entries
  (their flags/pushback too), so later stream use
  is the loud bad-stream error. That scan is the
  only non-trivial part. EINTR: Linux close always
  releases the fd even when returning EINTR; OCaml
  Unix.close raising EINTR likewise leaves it
  closed — return -1/errno 4, do not retry.
- Cost: small-medium (~40 lines with the reverse
  scan + decl + pin: double close, close-then-open
  reuse needs open, close of a dup alias leaves the
  other alias working).

### dup(fd) -> int — priced, not done

- One Unix.dup: lowest free host fd, shared offset
  and status flags (kernel aliasing exact: read via
  one alias advances the other, pinned via stdin),
  FD_CLOEXEC cleared on the new fd (kernel), -1/
  EBADF 9 on invalid/negative fd, errno untouched
  on success. dup(0/1/2) works; a dup of fd 1 is a
  raw fd, so write to the alias bypasses capture
  unless write's capture rule keys on the number
  only (it does — registered under write).
- No registry: the alias is a raw fd; if the source
  backed a stream, fclose of the stream closes only
  its own number, the alias stays valid (kernel).
- Cost: smallest of the four (~20 lines + decl +
  pin); pin cleanup wants close.

Recommended order after read: write (read's mirror,
one capture decision), close (unlocks clean pins and
fd hygiene for the rest, stale-handle scan decided
once), open (flag mapping, pins then self-cleaning),
dup (trivial once close exists). Census order was
dup/open/close/write; pricing order differs because
open/dup pins leak host fds without close. rmdir
(rank 5) is not fd-family and stays where it was.
libm (22 names) remains after the fd family per
72954.

## Implementation: read

- `lib/interp.ml` +87: read arm after exit, exactly
  the priced model — i32-truncated host fd, one
  Unix.read capped at the block remainder, overlay
  cleared over the bytes written, zero-length probe
  syscall for count 0 and for the signed-negative
  count EFAULT path, modelled errno on failure,
  loud Runtime_error for null/wild/at-end buf with
  count>0. No fd table or skeleton added; write/
  open/close/dup remain unknown externs in the
  interpreter (verified: no arms), priced only.
- `lib/emit_c.ml` +18/-7: preamble self-declaration
  `extern long read(int, void *, size_t);` when read
  is declared (the readlink shape, !WIN32 guard;
  windows _read registered), comment updated.
  Without it the C end was an implicit declaration
  (measured); with it the probe compiles under
  -Werror=implicit-function-declaration.
- `test/test_sci.ml` +155: dual-end pin on stdin
  "abcdefghij" (run_case ~stdin for emit_c,
  expect_run_stdin for interp), covering count 0
  no-consume, normal read, interior buf, guards past
  the span, partial/short read, EOF, invalid and
  negative fd EBADF, count-0-on-invalid-fd EBADF
  with NULL buf, fd 2^32 truncation to 0, count
  2^64-1 EFAULT, NULL buf count 0, and errno preset
  42 untouched on every success/EOF/count-0 path.

Registered divergences (not pinned, not claimed
consistent): null/wild/at-end buf with count>0 loud
vs glibc EFAULT/0-at-EOF; count past the block
remainder short-reads vs C overrun UB; EINTR
surfaces -1/4 vs possible C restart; stdio pushback
invisible to raw read (matches glibc); windows has
no read declaration in the preamble guard.

## Verification

- Fail-before: probe interpreter rc1
  `unknown extern 'read'`; generated C failed
  -Werror=implicit-function-declaration (implicit
  read), and without -Werror ran rc0 with the pin's
  expected line. Host glibc boundary measurements
  (count 0 / invalid / write-only / directory /
  huge count ordering) taken with small C probes
  before modelling.
- Pass-after: probe both ends rc0, identical line
  `r0=0 r1=3 c1=1 g1=1 r2=4 c2=1 g2=2 r3=3 c3=1
  g3=1 eof=0 bad=-1 neg=-1 bad0=-1 wrap=0 huge=-1
  null0=0 e=42,42,42,42,42,9,9,9,42,14,42`;
  C probe now compiles under
  -Werror=implicit-function-declaration.
- Full suite: first run **1001 passed; 1 failed;
  0 skipped**, the one failure by name
  `tls server asm 1302 mtls openssl` (server err,
  openssl client failed — TLS timing surface, no
  relation to read; `emit_c read` / `interp read`
  both ok). Rerun: **1002 passed; 0 failed;
  0 skipped** (1000 + 2 new pins), so the first
  failure is flaky, judged by name.

## Commits

- checkpoint `520ff471e24962fc14c2f6d79570e1d0ae22b21f`
  (interp read + emit_c decl + dual-end pin,
  committed before the long suite run)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 100
(101 - 1; recounted by dispatch-arm extraction:
libc 172, missing 100, write/open/close/dup still
missing). Next by the pricing order is write, then
close, open, dup; libm after the fd family per
72954. resweep99 closing and ococ hello still await
the user's own release.
