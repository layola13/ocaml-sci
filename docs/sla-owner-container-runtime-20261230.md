# Owner-container runtime repair (epoch 89)

Follow-up to 52ec3a5. SA/backend, bob and Rattle inputs unchanged.

## Root causes and fixes

1. `resolve_ty` erased `Ref_ty (Prim Ptr)` inside Vec to owned String. Preserve the reference element so returned vectors do not deep-free their borrowed strings.
2. Borrowed Rc/Box parameters are handle slots. Reading `&*r` as a String must load the handle, then Rc payload offset 16 / Box payload offset 0. Compat generic computed-reference coercion must not intercept that shape.
3. Compat let cleanup adopted the newest nested format buffer as the whole Rc/Box binding's drop, suppressing the owner drop. Only String bindings adopt computed string buffers; buffers inside copied owner payloads drain normally.
4. Reading `*v[0]` from Vec<&String> uses the stored pair and its registered length, not a pointer-to-pair load. This preserves actual stdout, not just Vec length.

## Evidence

Local small subsets: owner-container runtime and content 28/28, existing views 59/59, packed 42/42, mutable return gates 28/28. Four previously documented runtime failures are cleared. Four added Rc/Box native/compat stdout tests require exact `alive\n` and exit 42. Owner tests now execute positive cases by default, including in the full suite. Full suite and OCaml 4.14 remain GHA verification.

Commands from repository root:

```sh
dune build -j1 bin/main.exe test/test_sla.exe
./_build/default/test/test_sla.exe --only-owner-container-borrow
./_build/default/test/test_sla.exe --only-views
./_build/default/test/test_sla.exe --only-packed-borrow
ocaml -I +unix unix.cma tools/slafix_mutret_regressions.ml
```

bob default function-size outlining and memory overage remain open; no claim that bob is fully accepted yet.
