# WASM unit 12 — mismatch 3 triage (Muse 60784)

Base `5981b74` (unit11 bear merge), census 1927/1942, mismatch 3.
All three root-caused oracle-side; wasm output was correct in each
case. Oracle (interp) fixed per case, each subsection pushed and
reported to Muse.

## 12a js/973_math_surface — remote `fd50eee8`, DM 60809

Verdict line differed: oracle `1 0 1 0 0`, wasm `1 1 1 0 0`.
Interp `sa_math_random` used OCaml `Random.State.float` (seed
[42;2048]); its draws are not on the 53-bit grid (draw 2 fails the
demo verdict), while the demo contract (JS backend, Math.random)
is [0,1) on the 53-bit grid. Fix: interp `rand53` draws 30+23
bits scaled by 2^-53, seed unchanged. Oracle tail now
`1 1 1 0 0`, byte-equal to wasm.

## 12b js/support_hashmap_probe — remote `6390aa5e`, DM 60812

Oracle panicked 105 rc233, wasm printed `alpha/bravo/map ok`.
Interp `Release` freed alloc-root blocks unconditionally with no
escape analysis: hashmap rehash stores `new_slots` into the map
slot then `!new_slots`, interp freed the block, later slot load
failed pointer decode -> panic 105. Wasm unit8 escape rule already
handled this. Fix: interp alloc_roots escape analysis mirroring
wasm `escaped_regs_of` (store/atomic/cmpxchg/rmw values, non-borrow
call args, transfer mark; assign/try/raw-cast/borrow alias
propagation); escaped roots are not freed on Release.

## 12c js/support_hashset_probe — same root as 12b

Oracle panicked 105 rc233, wasm printed `set ok`. Same interp
Release escape defect; fixed by 12b. Oracle now `set ok` rc0.

## Census

Rerun (jobs 4, corpus ~/workspace/sci-corpus):
**1929/1942 pass, build_fail 8, oracle_fail 5, mismatch 0,
host_missing 0, wasm_trap 0.**

Diff vs unit11 census: the three mismatches -> pass.
One extra oracle_fail: js/963_stringbuf_mem_free pass ->
oracle_fail (oracle timeout at the census 6s stage under parallel
load; standalone oracle run rc0 in 1.97s printing 1600/777, wasm
rc0 — load flake, not a regression from the interp changes).

Verify per subsection: dune build -j2 rc=0, test_wasm 31/31.

## Remaining gaps

- build_fail 8 (2 native loud + 6 expected refusals), oracle_fail
  http 301/302 x2 suites (interp timeout) + 963 flake above.
- True QUIC/HTTP3 transport: node has no stack (unit10).
- native/va_*/rdtsc/v128/@sys_exit loud errors; heap top does
  not shrink.
