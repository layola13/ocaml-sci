# Loop guard exit cleanup (epoch144)

Sync rewriting previously unlocked Mutex guards only on lexical fallthrough
or return. A break/continue bypassed that code, leaving the real mutex
locked. Unchanged bob some_frames could not acquire the next frame's lock.

Track the nearest loop's entry binding identities. Before break/continue,
unlock only VGuard/LPlain owners not present at entry. Preserve outer
locks and LGuardAlias; nested loops use their own entry set. Closure and
function rewriting reset the context. No bob, backend, heap or drop policy
changes; existing real mutex operations remain in use.

Evidence:
- Sixteen registered compat/native cases: break, continue, range for,
  nested loops, outer guards, shadowed names, try_lock alias and 300-round
  content updates. Five adjacent controls; default/move0 each21/21.
- Owner-container runtime32/32; compiler build, AST/YAML, diff checks pass.
- Final unchanged bob cold build exit0, epoch144, existing fsin fallback1.
- Original two-frame32x16 PNG script exit0 in a single0.46s observation
  (previously12s timeout); two decoded frames exist and are equal.
- Original adjacent tests31/31; six geometry scenes + decoded emissive
  PNG7/7. This is not oracle parity for all PNGs.
- Original frame collision explicitly checks FAILS: two failed checks,
  two passed checks. First combined GLB+PNG animation still reports no
  renderable part. Do NOT count a returning test function as acceptance.
- epoch143 compiler GHA52918338946 completed/success, unchanged bob
  sweep52918338899 completed/failure. Full144 suites belong in GHA.

Remaining: combined animated export/render scene restoration, moving
animation buffers, invalid bone GLB JSON, read error paths and previously
recorded ownership/render differences. This section fixes deadlocking
loop exits, not complete bob acceptance.
