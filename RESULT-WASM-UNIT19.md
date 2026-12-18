# WASM unit 19 — wasm vs js differential (Muse 61145)

Base `6f4752e2` (unit18), census 1942/1942 all pass,
test_wasm 40/40. Tool: `tools/wasm_js_diff.py` (in repo).
This branch's `build-js` is a deferred stub, so the js side
is the sunny-js branch at `eaa6a1b`, built read-only in a
detached worktree; Sunny's branch was not modified.
Node v24.22.1, ocaml 4.14.1/dune 3.14.0.

## 19a tool + caliber — remote `15875538`, DM 61160

Corpus rosetta+js, 1942 cases. Per case: interp oracle
(`sa run`), wasm (`build-wasm` + `tools/wasm_run.mjs`),
js (`build-js` + `node out.mjs`). Primary comparison is
wasm vs js stdout+rc (both-nonzero same-stdout counts as
agree, census rule); the oracle is the tiebreak attributing
a mismatch to wasm_wrong / js_wrong / both_wrong. A
mismatch re-runs each side once; self-disagreement is
nondeterministic (random/time), not a defect. 301/302 get
the census local peers; js `unsupported extern` is its own
class. Smoke 13 cases incl. 301 classified correctly.

## 19b full differential + triage

Total 1942 (jobs 4, 14m16s):

- agree 1862, agree_both_reject 3 → **1865 agree**
- js_wrong 23, js_unsupported_extern 41, js_build_fail 10,
  both_build_fail_diff 3
- **wasm_wrong 0, both_wrong 0, nondeterministic 0,
  timeout 0, wasm_build_fail 0, wasm_host_missing 0**

Every non-agree case is js-side or cosmetic; no wasm
defect found, so no emitter/host change this unit.

js_wrong 23 = 11 distinct demos (rosetta/js mirrors ×2,
plus js-only 973):

- Numeric width/conversion, js exits 1 with empty stdout
  where oracle+wasm print the case number: 338 zext
  i32→i64, 343 bitcast i32/u32, 347 lshr u32, 383/384
  zext i8/i16 load, 388 rem u64max, 399 zext narrow
  targets, 400 sitofp f32 bits, 402 bitcast i32/f32,
  529 precision_code. Verified first-hand on 338/529:
  js rc=1 silent, oracle rc=0 prints. (338's own header
  claims "The JS backend implements the specified
  semantics" — at sunny-js eaa6a1b it does not.)
- 372 try_br_null_combo ×2: js emits `r_null = 0;`
  without declaring `r_null` → ReferenceError at runtime.
- js 973_math_surface: i64 bit-patterns of floats print
  rounded through JS Number (e.g. …7736 vs oracle …7685);
  wasm matches oracle exactly. Verdict tail 1 1 1 0 0
  agrees; only the raw-bit lines lose precision.

js_unsupported_extern 41: host surface js has not grown
yet — fd_open/signal/pthread_spawn/dlopen/sqlite3_prepare,
sa_http_client_new/sa_http_server_new (301/302),
npm_*/ee_new/os_user_info/hash_new, mmap, sa_task_spawn
(×7 js-suite), sa_coop_run_main. Wasm host covers all.

js_build_fail 10: loud `unsupported instruction … (not in
the js first segment)` — atomic_load/atomic_rmw/native/
fence (108/109/117/363 ×2, support_mpsc/once probes).
Note 117 empty-template native: wasm treats as no-op
(unit13), js rejects loudly; semantics call for Sunny.

both_build_fail_diff 3 (205/226/502): both reject with
the same error line; this branch appends a `hint:` line
the sunny-js base does not have. Cosmetic, neither wrong.

## Verification

Census rerun **1942/1942 all pass** (jobs 4, 7m17s), no
regression. No code change in 19b beyond this RESULT;
the js-side list above is the evidence handed to Muse
for Sunny's line.
