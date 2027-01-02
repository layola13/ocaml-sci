# ruili-sart segment40 DESIGN (2027-01-02)

Deep command matrix on seg39 -O2 stripped
ococ194, isolated HOME, stdin /dev/null,
5s timeout, no network/credentials.

## Matrix findings (pre-fix)

- Real subcommands (from --help): upgrade,
  uninstall, acp, api, debug, auth, mcp,
  plugin, models, stats, mini, run, session,
  service, reload, machine, pair, serve.
  agent/export/import/web/attach/github/pr
  are not in this build: root help fallback,
  program-side, not a defect.
- All --help forms rc0. session list rc0
  (empty), stats rc0, auth list rc0,
  mcp list rc0, plugin list rc0,
  service status rc0 "stopped",
  debug config/paths rc0, --completions
  bash rc0 33080B, -v/-h rc0.
- run (no message) rc1 loud "You must
  provide a message". Unknown flag/cmd,
  help, version rc1 loud. machine list rc1
  experimental-disabled loud.
- run --model nosuch/model-xyz hi rc1
  "Standalone server exited before
  reporting readiness": child
  serve --stdio --port 0 segfaults.
- serve --stdio --port 0 and
  serve --hostname 127.0.0.1 --port 0
  both rc139 segfault, deterministic.

## Crash root cause

Fault handler (seg34 handler.so) on
unstripped -O2 bin: addr=0xf4268
(=1000040), rip sa_ocaml_u_pair+0x8f,
backtrace u_pair <- Unix socket <-
Http_server listen <- Service
listen_serve <- Cli serve_with_events.

u_pair (komodo runtime SA) contract:
extern sa_std_net_unix_pair(out, out+8);
then b1=*out; r=*b1. I.e. fd-out slot
must contain pointer to box {handle},
handle = fd+1000000 (bear shape).
Native arm sa_cx_net_unix_pair writes
mirror-table handle integer directly
into *out (sa_fs_alloc from 1000000);
caller dereferences 1000040 as pointer.
Same contract class as seg34
(canonicalize/read_link desc) and
seg31 bear-shape fd overrides: the
fd-out net names were not in the
15-name override list.

Box-deref callers in runtime.c:
u_pair (unix_pair), u_tcp_listen,
u_tcp_connect, u_unix_listen,
u_unix_connect, u_accept
(tcp_accept_addr + unix_accept).
Datagram pair has same native shape;
include it for symmetry.

## Fix plan (provider mode only)

Add 8 names to ec_body_af overrides:
sa_std_net_unix_pair,
sa_std_net_unix_datagram_pair,
sa_std_net_tcp_listen,
sa_std_net_tcp_connect,
sa_std_net_unix_listen,
sa_std_net_unix_connect,
sa_std_net_tcp_accept_addr,
sa_std_net_unix_accept.

Helpers in ec_helpers_au shard:
- sa_cx_prov_fd_box(out, mirror_handle):
  find mirror ent (kind wildcard), malloc
  8B box, *box = fd+1000000, *out = box.
- Wrappers call existing native helpers
  (sa_cx_net_unix_pair / _listen /
  _connect / _unix_listen_path /
  _unix_connect_path / _accept_addr4 /
  _unix_accept) with temp slot, then box
  the resulting mirror handle. Bound-port
  out (tcp_listen) and peer-addr out
  (tcp_accept_addr) pass through native
  unchanged: caller reads them as plain
  i32 / addr handle, verified in u_*
  bodies.
- Accept input is bear handle: register
  mirror ent for raw fd
  (sa_cx_net_fd_add(fd,1)) then native
  accept. Mirror ents for boxed fds stay
  registered (handle never reused,
  sa_fs_alloc monotonic); closing via
  bear handle closes raw fd, stale ent
  is inert. Registered, not hidden.

Default mode untouched (ec_body_af is
provider-gated): 478/default bytes
unchanged. Windows branch -38 as with
existing overrides.

## Verification plan

- Cold build compiler, hello/fib/vtable
  default bytes unchanged, cc run rc0.
- Probe: provider-mode SA calling
  unix_pair + tcp_listen/accept shapes
  via build-c on a small .sa? If probe
  SA construction is costly, verify via
  ococ194 rebuild of runtime TU only
  (units containing the 8 arms) + relink
  with seg39 obj cache, then serve
  --hostname 127.0.0.1 --port 0 under
  timeout: expect startup line / listening
  (timeout kill) not rc139; curl
  localhost health if port discoverable;
  run --model nosuch/... expect model
  error not server-exit; four base
  commands rc0 outputs unchanged.
- 478 spot-check 15 same as seg35-39
  sample, DIFF0.
