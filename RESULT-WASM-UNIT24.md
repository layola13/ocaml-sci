# WASM unit 24 — wasm vs js differential rerun (Muse 61481)

Base `d918d31c` (unit23), census 1942/1942 all pass,
test_wasm 55/55. Same tool/caliber as unit19
(`tools/wasm_js_diff.py`: wasm vs js stdout+rc, interp
oracle tiebreak, mismatch re-run for nondeterminism,
301/302 local peers). Js side is sunny-js latest head
`aefe310e`, built read-only in the detached worktree
(`eaa6a1b` at unit19; +10 commits since, all host-surface
extern packs: term/fd/pidfd, task, thread/coop/modstate,
npm/os/ui/dl/fd/sqlite/signal, pty + net ascii codecs,
net address handles, process core/stream/command_ext,
net unix addr). Sunny's branch was not modified.
Node v24.22.1, ocaml 4.14.1/dune 3.14.0.

## 24a full differential rerun

Total 1942 (jobs 4, 7m12s):

- agree 1895, agree_both_reject 3 → **1898 agree**
  (unit19: 1865, **+33**)
- js_wrong 23, js_unsupported_extern **8** (unit19: 41),
  js_build_fail 10, both_build_fail_diff 3
- **wasm_wrong 0, both_wrong 0, nondeterministic 0,
  timeout 0, wasm_build_fail 0, wasm_host_missing 0**

Per-case movement vs unit19 is exactly the +33: every
newly-agree case came out of js_unsupported_extern as
Sunny's extern packs landed (fd/signal/pthread/dlopen/
sqlite, npm/ee/os/hash, task/coop surfaces now run on
js and agree with wasm+oracle). No case moved the other
way; no new mismatch class. The other classes are
case-for-case identical to unit19:

- js_wrong 23, same 11 distinct demos: 338/343/347/
  372/383/384/388/399/400/402/529 ×2 + js 973. Numeric
  width/conversion silent rc1, 372 `r_null` undeclared,
  973 i64 bit-patterns rounded through JS Number —
  unchanged at sunny-js aefe310e; wasm matches oracle.
- js_build_fail 10, same set: 108/109/117/363 ×2 +
  support_mpsc/once probes (atomic/native/fence loud
  reject; 117 empty-template native still js-rejected,
  wasm no-op per unit13 — semantics call still Sunny's).
- both_build_fail_diff 3, same 205/226/502 hint-line
  cosmetic difference.

Remaining js_unsupported_extern 8: 182 mmap ×2,
301/302 http client/server ×2, rosetta
967_npm_handle_bytes_view, js 964_growvec_mem_free.
Wasm host covers all eight (301/302 verified against
local peers in this run, agree-side wasm output ok).

No wasm defect found, so no emitter/host change this
unit; the remaining js-side list above is the evidence
for Sunny's line.

## 24b census rerun + close

Census rerun **1942/1942 all pass** (jobs 4, 3m38s), all
five failure classes 0, no regression. test_wasm
55/55. No code change this unit beyond this RESULT.
