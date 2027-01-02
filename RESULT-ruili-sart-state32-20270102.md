# ruili-sart segment32 RESULT (2027-01-02)

Per-TU state fragmentation: inventory, weak-linkage
evaluation with small-sample validation, ococ194
deeper run. Base 1e63b9cd. No emitter change this
segment (evaluation only). Artifacts
~/workspace/rattle-refactor/state32-out/.

## Inventory (generated C, noshrink hello 903,389B)

- 211 unique static state variables (218 defs):
  handle tables + counters (sa_cx_fs_ents/_n,
  sa_cx_net_fds/_n, sa_cx_procs/_n, hc/hcam/hsrv/
  ws/sse/js/json/regex/pty/tui tables, sa_cx2_*
  mirror set, guard tables, thr/tk tls+mutexes,
  prov restore state, sa_argc_g/sa_argv_g,
  sa_fs_next=1000000, sa_nh_next=100000, ...).
- 1,335 static helper functions (1,322 unique).
- Every TU gets its own copy of all of it: a
  handle created in unit A is invisible to the
  same-named table in unit B. sa_argc_g/argv_g
  set only in the main TU. This is the registered
  segment31 fragmentation, now quantified.

## Fragmentation reproduced (SA-level, 2 units)

Unit A exports make_handle(): sa_bytes_buffer_new
+ append_byte x3. Unit B @main calls it, checks
sa_bytes_buffer_len(h)==3.
- Current emitter: link rc0, run rc3 (len != 3,
  B's buffer table is empty). Fragmentation real.
- Weak-vars transform on generated C only
  (top-level `static <var>` -> `__attribute__
  ((weak)) <var>`, functions untouched):
  shrink TUs 5+4 vars transformed, run rc0.
  Noshrink TUs 217+217 vars (incl. initialized
  sa_fs_next/sa_nh_next), link+run rc0. ELF weak
  initialized definitions merge to one instance.
- 478 sample (every 32nd, 15 cases): weak
  transform vs plain, rc+stdout identical 11/11
  runnable, 4 reject both. Single-TU weak vars
  show no behavioural change in sample.

## Evaluation / recommended fix shape

- Weak variables only, not functions: state
  becomes process-singleton; static helpers stay
  per-TU (code duplication/size only, they read
  the merged vars). Struct layouts are identical
  across TUs (same emitter/shards), so merged
  table ABI is consistent.
- Emitter point: post-process emitted module
  text (line-level static-var rewrite, same rule
  as validated) or shard emission; line rule is
  proven on shrink+noshrink shapes.
- Risks/gates: weak is ELF/GNU; MSVC/Windows has
  no equivalent (provider Windows already -38
  unverified). Symbol visibility changes (state
  names become global weak). Core vs mirror
  duplicate tables (sa_cx_* vs sa_cx2_*) merge
  separately; semantic duplication remains.
  Recommend landing behind --weak-state /
  SA_EMIT_C_WEAK_STATE=1 for multi-unit first,
  full 478 + units373 relink, then default.
- Not adopted this segment: evaluation only,
  per task scope. ococ194 binary below is the
  segment31 build (fragmented state).

## ococ194 deeper run (segment31 binary)

278,419,056B, isolated HOME, stdin /dev/null,
timeout 5s each, no network, writes only under
fake HOME (log + deps-checked marker).
- rc0: --version (opencode v2.6.6), --help
  2,740B, run/models/agent/serve/auth/stats/mcp/
  plugin/upgrade/uninstall/session --help
  (1,322-2,740B each). export/import/web/attach/
  github/pr --help rc0 but print root help
  2,740B (subcommand help not reached).
- rc1 loud: help (2,786B), version (2,789B),
  --unknown-flag-xyz (2,807B), run without
  message (Error: You must provide a message).
- rc139 segfault: no-args (584B first-run deps
  output then crash) and models (0B). Deeper
  paths crash on the fragmented-state build;
  consistent with, not proven to be, the per-TU
  state cause. Weak-state relink is the next
  test to confirm or refute.

## Registered

- Full 478 not rerun (15-case sample only).
- units373 not relinked with weak state; that
  plus no-args/models rerun is segment33 scope.
