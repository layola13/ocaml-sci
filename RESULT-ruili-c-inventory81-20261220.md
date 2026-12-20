# RESULT inventory81 — interp socket mirror (2026-12-20)

Segment: muse relay 73199 ruling, census order
continued: rmdir (inventory80, done), then socket;
link/select/accept next, libm deferred. This segment
implements socket only. link/select/accept verified
armless in lib/interp.ml (no dispatch arm for any of
the three, grep clean) and registered only, not
implemented; libm untouched.

## Baseline and isolation

- Isolated worktree `~/workspace/ocaml-sci-inventory81`,
  branch `ruili-c-inventory81`, baseline inventory80
  head `42291d19e666dcf0d3b479eb38f61255b36673e3`
  (rmdir implemented, suite 1016/0), created with
  git worktree add from the inventory80 worktree.
- Main tree `~/workspace/ocaml-sci` (ee5ca90 +
  resweep99 RESULT uncommitted) untouched throughout
  (status re-read at closing: same single untracked
  RESULT); remote `ruili-c` still f7ae4a0 per the
  dispatch baseline, nothing pushed by this segment.
  Merge into ruili-c waits for the resweep99 release,
  together with inventory63-80; the dispatcher pushes
  the isolation branch and reads it back after checking.
- OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/`),
  TMPDIR under the worktree, no 25027, SAB untouched.
  Repo AGENTS.md read; its C deferred note conflicts
  with the dispatch, dispatch followed (prior segments).

## Implementation: socket

- `lib/interp.ml` +108: socket arm after rmdir.
  Arguments truncate to i32 like the C declared-ABI
  cast. Supported shape passes through to one
  Unix.socket: domains AF_UNIX 1 / AF_INET 2 /
  AF_INET6 10 (the only Unix.socket_domain variants),
  base types SOCK_STREAM 1 / SOCK_DGRAM 2 /
  SOCK_RAW 3 / SOCK_SEQPACKET 5, protocol as given.
  Success returns the lowest free bare host fd
  (kernel allocation, relational pins only), errno
  untouched, registered in no table (the open/dup
  shape, not fs_files), usable by read/write/close/
  dup exactly as in C; leaking it leaks a host fd.
  No sockaddr modelling is involved (socket takes no
  address); the existing sa_net_*/sa_std_net_* surface
  keeps its own handle tables, untouched.
  SOCK_CLOEXEC 524288 maps to Unix.socket ~cloexec
  (atomic, the open O_CLOEXEC shape); SOCK_NONBLOCK
  2048 is Unix.set_nonblock after creation.
  Semantics measured on the host glibc with a C probe
  before implementing (errno preset 42 throughout):
  inet/inet6/unix stream and dgram, unix seqpacket
  and raw, inet stream tcp (proto 6), inet dgram udp
  (proto 17), cloexec/nonblock/both (F_GETFD=1,
  F_GETFL O_NONBLOCK set) all succeed errno 42;
  lowest-fd reuse after close; read on an unconnected
  stream and write on an unconnected unix dgram
  -1/ENOTCONN (107), read on an unconnected
  nonblocking unix dgram -1/EAGAIN (11), write on an
  unconnected stream dies by SIGPIPE (probe killed,
  signal 13; with SIGPIPE ignored -1/EPIPE 32).
  Kernel validation order, measured: unknown type
  flag bits (outside base mask 0xf | CLOEXEC |
  NONBLOCK) or base type above SOCK_PACKET 10 fail
  -1/EINVAL (22) before the domain is looked at
  (socket(9999,99,0) is EINVAL, not EAFNOSUPPORT);
  domain 0, negative or >= AF_MAX 46 fails
  -1/EAFNOSUPPORT (97); a supported domain with base
  type 0/4/6/7/8/9 fails -1/ESOCKTNOSUPPORT (94;
  measured inet 0/4/6/7/8/9, unix 0/4/6, inet6 0);
  the rest of the supported shape is the syscall's
  own errno via unix_errno_code — EPROTONOSUPPORT
  (93) for stream/udp, dgram/tcp, inet raw proto 0,
  unix stream proto -1; EINVAL for inet protocol
  9999/-1; ESOCKTNOSUPPORT for inet seqpacket;
  EPERM (1) for inet raw icmp and inet6 raw icmp6
  on this host (capability-dependent, passed
  through, not pinned). The synthesized EINVAL /
  EAFNOSUPPORT / ESOCKTNOSUPPORT cases follow the
  measured kernel order exactly, so no unsupported
  shape returns a silent wrong value.
- `lib/emit_c.ml` +15/-5: preamble self-declaration
  `extern int socket(int, int, int);` when socket is
  declared (the dup/rmdir shape, !WIN32 guard;
  windows has no socket declaration, registered).
  Without it the C end was an implicit declaration
  whenever no sa_net_* name pulled in the net helper
  chunk's <sys/socket.h> (measured on this pin);
  with it the pin compiles under
  -Werror=implicit-function-declaration, and the
  self-declaration beside the chunk's prototype
  (when an sa_net_* name is declared) is compatible.
  socket was already in the weak-stub hijack-exclusion
  list (net segment one), so no stub ever shadowed it.
- `test/test_sci.ml` +362: one dual-end pin (emit_c +
  interp, same line) plus two loud checks. Success
  shapes above fd 2 with errno at the preset 42:
  inet stream, inet dgram udp, inet6 stream, unix
  dgram, inet stream|SOCK_CLOEXEC tcp, unix
  dgram|SOCK_NONBLOCK, inet6 dgram, unix stream,
  unix seqpacket, unix raw; distinct while both
  live, the number freed by close is the next
  socket's (reuse), a dup alias is distinct and
  outlives closing the original. Unconnected io:
  write on the unix dgram and read on the inet6
  stream fail -1/ENOTCONN, read on the nonblocking
  unix dgram -1/EAGAIN. Twenty-one failure shapes
  pinned -1 with modelled errno: domain
  9999/-1/0/46 EAFNOSUPPORT; base type 0/4 inet,
  6 unix, 0 inet6 and inet seqpacket
  ESOCKTNOSUPPORT; type 99/-1/32769/11 and
  domain+type both bad (9999/99) EINVAL, ahead of
  the domain check; protocol mismatches
  EPROTONOSUPPORT (stream/udp, dgram/tcp, unix
  stream proto -1, inet raw proto 0), inet protocol
  9999/-1 EINVAL; type 2^32+99 truncates to 99
  EINVAL. Truncation success: domain, type and
  protocol each plus 2^32 succeed as inet stream
  tcp. Every opened or dup-ed fd is closed by the
  pin itself (final double closes pinned -1/EBADF);
  no bind/listen/connect, no external network.

## Registered divergences

Not dual-pinned, not claimed consistent: real domains
3..45 except 10 have no Unix.socket_domain variant
and raise Runtime_error here (loud, pinned for
AF_NETLINK 16) where glibc returns a value —
AF_NETLINK raw succeeds, AF_PACKET 17 and domain 44
fail EPERM on this host but are capability/host
dependent, domain 45 fails ESOCKTNOSUPPORT, domain 3
EAFNOSUPPORT (all measured). Base type SOCK_PACKET
10 likewise raises (loud, pinned) where glibc gives
inet EPERM (capability-dependent) / unix
ESOCKTNOSUPPORT. SOCK_CLOEXEC is set atomically but
unobservable here without fcntl/exec (neither name
implemented); SOCK_NONBLOCK is set after creation
where the kernel sets it atomically, so a concurrent
fork/exec window differs — the flag itself is pinned
via EAGAIN. Write on an unconnected stream raises
SIGPIPE in C (measured) and is not pinned; the
interpreter write arm would return -1/EPIPE.
Windows has no socket declaration in the preamble
guard.

## Verification

- Fail-before: pin interpreter rc1
  `unknown extern 'socket'`; generated C failed
  -Werror=implicit-function-declaration (implicit
  socket, no declaration in the file), and without
  -Werror ran rc0 with the pin's expected line, so
  the expected line is glibc-measured, not modelled.
  The standalone glibc probe readings are in the
  implementation section above.
- Pass-after: probe both ends rc0, identical line
  `p1=1 d12=1 c1=0 reuse=1 w3=-1 r4=-1 c4=0 rnb=-1
  cnb=0 dal=1 cce=0 cal=0 cal2=-1 pu6=1 cu6=0 pus=1
  cus=0 puq=1 cuq=0 pur=1 cur=0 f1=-1 f2=-1 f3=-1
  f4=-1 f5=-1 f6=-1 f7=-1 f8=-1 f9=-1 f10=-1 f11=-1
  f12=-1 f13=-1 f14=-1 f15=-1 f16=-1 f17=-1 f18=-1
  f19=-1 f20=-1 f21=-1 ptw=1 ctw=0 c2=0 c3=0 c3b=-1
  e=42,42,42,42,107,42,107,42,42,11,42,42,42,42,42,9,
  42,42,42,42,42,42,42,42,97,97,97,97,94,94,94,94,22,
  22,22,22,22,93,93,22,22,93,94,93,22,42,42,42,42,9`;
  the generated C now carries the preamble
  declaration at line 48 and compiles under
  -Werror=implicit-function-declaration; loud probe
  socket(16,3,0) rc1 `socket: unsupported domain 16`.
- Full suite, first run: **1020 passed; 0 failed;
  0 skipped** (1016 + 4 new pins, `emit_c socket` /
  `interp socket` / `interp socket loud` /
  `interp socket packet loud` all ok).
  No flaky failure this segment, no rerun needed.
  Suite residue under the worktree cleaned, tree
  clean at closing.

## Commits

- checkpoint `dbc86410e8a8d87cb2b00ca0695b5f28b1f72561`
  (interp socket + emit_c decl + dual-end pin,
  committed before the long suite run, unproven at
  commit time; 3 files, +485/-5)
- RESULT commit on top (this file).

## Residuals and next

Residuals 19 unchanged item by item. Remaining
interp-unimplemented libc-direct names: 94
(95 - 1; socket now present, link/select/accept
verified still armless). Next per muse 73199 census
order: link, then select/accept; libm family
(22 names) stays deferred. resweep99 closing and ococ
hello still await the user's own release.
