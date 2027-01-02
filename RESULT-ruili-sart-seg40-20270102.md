# ruili-sart segment40 RESULT (2027-01-02)

Deep command matrix on seg39 -O2 stripped
ococ194 + serve segfault fix. Base
c55b0a0f (seg39), DESIGN 87d06156.
Artifacts ~/workspace/rattle-refactor/
seg40-out/ (matrix json, servetest,
strace logs, ococ194-seg40 relink).

## Matrix (isolated HOME, stdin /dev/null,
5s timeout, no network/credentials)

Real subcommands per --help: upgrade,
uninstall, acp, api, debug, auth, mcp,
plugin, models, stats, mini, run,
session, service, reload, machine,
pair, serve. agent/export/import/web/
attach/github/pr not in this build:
root-help fallback, program-side.

- Every --help form rc0 (run/serve/
  session/stats/auth/models/mcp/plugin/
  upgrade/uninstall/acp/api/debug/mini/
  service/reload/machine/pair + nested
  session list/auth login/mcp add).
- Real data paths rc0: session list
  (empty), stats 86B, auth list
  "No authenticated integrations",
  models 344B, mcp list, plugin list,
  service status "stopped",
  debug config/paths, --completions
  bash 33080B, -v/-h, --version/--help.
- Loud rc1: run no message ("You must
  provide a message"), help, version,
  unknown flag/cmd, agent list
  (unexpected positional), machine list
  (experimental disabled).
- Pre-fix crash: serve --stdio --port 0
  and serve --hostname 127.0.0.1
  --port 0 rc139 segfault deterministic;
  run --model nosuch/model-xyz hi rc1
  "Standalone server exited before
  reporting readiness" (child serve
  segfault).

## Root cause

Fault handler: addr=0xf4268 (=1000040),
rip sa_ocaml_u_pair+0x8f, backtrace
u_pair <- Unix socket <- Http_server
listen <- Service listen_serve <- Cli
serve_with_events.

Komodo runtime u_* fd-out contract:
b=*out; fd=*b, i.e. slot holds pointer
to box {fd}, fd raw Unix file_descr
(wrappers add 1000000 only when calling
bear-handle externs: u_nonblock,
u_shutdown, u_dup, u_epoll, u_accept
v=fd+1000000). Native net helpers
write mirror-table handle integer
(sa_fs_alloc from 1000000) directly
into slot; caller dereferenced 1000040.
Same class as seg34 desc contract;
fd-out net names missing from seg31
15-name bear override list.

Box-deref callers: u_pair, u_tcp_listen,
u_tcp_connect, u_unix_listen,
u_unix_connect, u_accept
(tcp_accept_addr + unix_accept).

## Fix (provider mode only)

ec_body_af +8 overrides:
sa_std_net_unix_pair,
sa_std_net_unix_datagram_pair,
sa_std_net_tcp_listen,
sa_std_net_tcp_connect,
sa_std_net_unix_listen,
sa_std_net_unix_connect,
sa_std_net_tcp_accept_addr,
sa_std_net_unix_accept.
Helpers in ec_helpers_au
(sa_cx_prov_fd_box + 7 wrappers):
native helper on temp slot, then box
raw fd (malloc 8B). Bound-port out
(tcp_listen) and peer-addr out
(tcp_accept_addr) pass through native
unchanged. Accept input is bear handle
(u_accept v=fd+1000000): subtract,
register mirror ent, native accept,
box raw client fd. Mirror ents stay
registered (monotonic handle, never
reused); bear/raw close closes fd,
stale ent inert. Windows -38 as with
existing overrides. Default mode
untouched.

Two contract corrections during
bring-up, both strace-proven:
box=bear handle gave close(1000007)/
fcntl(1000006) EBADF (box must be raw);
accept input raw gave accept(1000003)
EBADF (input must subtract 1000000).

## Verification

- Compiler cold build 17/17 rc0 3.4s,
  bin 11,709,536B.
- hello/fib/vtable default C byte-
  identical to seg37 (10115/11920/
  12497B), cc run rc0.
- ococ194: rebuilt runtime +
  runtime-prelude units only
  (provider+weak-state), cc -O2,
  relink 371 seg39 obj + 2 new,
  bin 44,066,624B.
- serve --hostname 127.0.0.1 --port 0:
  "server listening on
  http://127.0.0.1:<port>", GET /
  200 HTML, process stays up
  (killed by test harness; SIGTERM
  alone did not exit within 3s in one
  run, registered).
- run --model nosuch/model-xyz hi:
  rc1 loud "Model unavailable:
  nosuch/model-xyz" (server child now
  starts; >5s, within 15s).
- Full matrix rerun on seg40 bin: same
  rc/outputs as pre-fix except serve/
  run paths above.
- 478 spot-check 15 (every 32nd):
  match10/both_reject4/timeout_both1
  (server_src, classified seg29),
  silent0, same as seg35-39 sample.

## Registered, not fixed

- serve SIGTERM shutdown not verified
  clean (one run needed SIGKILL).
- run with real model / session / TUI
  interactive paths untested (no
  credentials/network by design).
- Box allocations leak per fd-out call
  (8B, same style as desc registry);
  mirror ents accumulate.
- provider+weak-state still default
  off; whole-SA 64MiB cap unchanged.
