# SLA safety integration, 2026-12-30

Branch: `xiaomao-sla-audit-fix-20261230`. Integrates expert `b519a16` and upstream `6e05534` without replacing the newer string cleanup fixes. SA/backend, bob, and Rattle inputs are unchanged. Swarm workers stopped; retained packed patch reviewed and integrated by coordinator.

## Safety fixes

- Upstream rejects direct Rc/Box owned-parameter borrow returns and deeper-scope stores, but `fn leak(r: Rc<String>) -> Vec<&String> { let v: Vec<&String> = Vec::new(); v.push(&*r); return v; }` still compiled before this patch. It now reports `error.BorrowEscape` at return.
- Record origins carried by container stores and assignments. Check aggregate explicit returns and function tails, including aliases. Keep the deepest (shortest-lived) stored origin. Use declaration depth, not payload depth, to judge subsequent stores.
- This is conservative name-based syntactic tracking, not a complete lifetime proof. Shadowing collisions can reject safe code. General call forwarding, alias mutations, nested block results, and control-flow provenance still require further audit; no claim of universal escape safety.
- Upstream classified mutable-reference parameters as owned, breaking the expert compat self-return positives after integration. Mutable borrow parameters now share borrowed origin classification. Native mutable-return gates remain frozen.
- Packed argument copies: reject calls whose return or borrow output may retain the call-scoped packed temporary. Includes plain/method/associated and dyn call lowering. Unknown prototypes reject. Mutable/readonly/`^` output parameters participate. Conservative rejection may include independent owned results. Does not extend buffer lifetimes.
- Cache epoch bumped once, 87 -> 88.

## Local evidence (OCaml 5.2.1)

Only subsets run locally; full suites belong to GitHub Actions.

- `--only-owner-container-borrow`: 24 passed, 0 failed. **Compile acceptance/rejection only**: 16 Rc/Box native/compat negative return/tail/alias/assignment cases, 8 safe compile-positive cases.
- `--only-owner-container-borrow-runtime`: 20 passed, **4 failed**. Native borrowed Rc and Box container returns exit 233 (expected 42). Compat Rc and Box local-use cases trigger SA referee `MemoryLeak`. These are explicit unresolved execution defects, not skipped or counted as safety/runtime passes. Separate GHA step deliberately remains failing until fixed.
- Mutable receiver return runner: 28 passed, 0 failed; includes native frozen rejection and warned compat self/alias execution exit 42.
- Packed-call subset: 42 passed, 0 failed (prior and integrated runs); existing view subset: 59 passed, 0 failed.

Reproduce from repository root:

```sh
dune build -j1 bin/main.exe test/test_sla.exe
./_build/default/test/test_sla.exe --only-owner-container-borrow
./_build/default/test/test_sla.exe --only-owner-container-borrow-runtime
./_build/default/test/test_sla.exe --only-packed-borrow
./_build/default/test/test_sla.exe --only-views
ocaml -I +unix unix.cma tools/slafix_mutret_regressions.ml
```

## Remaining acceptance blockers

Four runtime failures above; prior GHA full-suite failure has not been cleared. OCaml 4.14.1 compatibility awaits GHA. bob default outlining walls and >1 GiB peak RSS remain unresolved; no heavy bob rebuild performed this round. No mainline merge/push or PR is authorized by this integration itself; only the existing independent audit branch is pushed.
