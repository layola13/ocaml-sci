# RESULT ruili-c extern linking 2026-12-17 — ocaml-sci C extern runtime linking

Segment: muse relay 59691 dispatch, user exact-scope release
2026-12-17 16:10 CST (probes build test commit report, no 25027,
no expansion). Branch `ruili-c` stacked on c frontend head
`6ad1d9490b208951e8e1d64a510bc2b604beef49`. Local machine only,
no 25027. OCaml 5.3.0 / dune 3.25.0 (`~/workspace/tools/ocaml/env.sh`).

## Commits

- checkpoint `9a43431` — extern linking probes (fail-before)
- implementation `44632b3` — weak stubs + core inline surface +
  libc resolve + variadic call fix (`lib/emit_c.ml` 711 -> 953 lines)
- this RESULT commit on top (see git log)

## Baseline (6ad1d949, fresh this segment)

- `dune build` OK (cached)
- `test_sci.exe` 460 passed; 0 failed; 0 skipped in 4m46s
  (the previously registered sole FAIL `tls server asm 1302 mtls
  openssl` passed this run — pre-existing flaky; task baseline was
  459 passed; 1 failed with that name)

## Fail-before (checkpoint 9a43431)

6 new emit_c extern probes added. Run stopped early:
`emit_c extern_override` ok (a strong runtime symbol already linked),
`emit_c extern_weak_stub` FAIL (cc link failed, undefined reference —
non-builtin extern was declaration-only), then the suite crashed with
`Invalid_argument("List.map2")` on the variadic extern call
(pre-existing emit_c bug: cast_args map2 over params vs all args).

## Implementation shape

Externs are classified at emission (deduped by name, first sig wins):

- Builtin (unchanged): sa_print_bytes/sys_print, sys_exit/sa_sys_exit,
  sys_argc, sys_argv — static inline definitions.
- Core (new): sa_std_println, sa_modstate_get_u64/set_u64, and the
  sa_fmt_* family (i64/u64/f64/f64_shortest/bool/bytes producers,
  buffer_data/len/free, *_into variants) — static definitions
  generated from the declared signature with interpreter semantics
  (lib/interp.ml): fmt buffer handle table (handle 0 invalid,
  data NULL / len 0 / free 0 on unknown handle), modstate map
  default 0, println appends newline and returns fallible status 0.
  An unexpected arity falls back to a weak stub, never broken C.
- Libc (new): malloc/realloc/free/memcpy/memmove/memset/memcmp/
  strlen/printf — no declaration or stub emitted (a typed
  redeclaration conflicts with the libc prototype, e.g. strlen);
  the link step resolves them against libc.
- Other (new): `__attribute__((weak))` stub definition with the
  declared typed signature (variadic and fallible included). A call
  prints `sa: unimplemented extern <name> (weak stub; link the
  sa_std runtime to override)` to stderr and returns an error
  sentinel (-1 signed, 0 unsigned/ptr/float, fallible status 1),
  never a silent success. Generated C links standalone; linking the
  real sa_std runtime overrides each stub with its strong symbol.
- Variadic extern call fix: cast_args now maps over declared params
  only (truncate/pad), extra args pass raw.

## Pass-after

- emit_c probes 13/13 ok (7 previous + extern_override,
  extern_weak_stub, extern_variadic_stub, extern_fallible_stub,
  extern_core, extern_libc) — generated C compiled with
  `cc -std=c99 -O1 -lm` (override case plus a runtime .c with the
  strong symbol) and run, exit/output checked. extern_core output
  `hi\n42\n` (println + modstate + fmt_i64 buffer print);
  extern_fallible_stub exits 1 via fallible main status propagation.
- Manual differential: examples hello/fib/vtable via `sa build-c`
  + cc -Wall -Wextra run, rc=0; standalone program calling
  sa_std_println + missing extern + ext_add links and runs with
  loud stub diagnostics (rc=1 on sentinel path), and rc=0 with the
  runtime override linked. No new -Wall -Wextra warning classes
  (pre-existing unused-label etc. remain).
- Full suite: 466 passed; 0 failed; 0 skipped in 4m56s
  (460 fresh baseline + 6 new probes, no new failure names; first
  pass-after run was 464/2 with the two new probes failing on
  probe-source capability prefixes, fixed in the implementation
  commit: ^h move arg, &p/&d borrow args, fallible println result
  consumed with ?).

## Residuals

- Weak stub sentinel is a linking surface, not sa_std semantics:
  programs that ignore the error sentinel still compute wrong
  results after the stderr diagnostic. Real sa_std coverage needs
  the runtime archive linked (strong symbols override stubs).
- sa_fmt_f64_shortest uses a %.*g round-trip search, not the
  interpreter's exact shortest-text algorithm; formatting may
  differ in edge cases (not probed).
- Core inline definitions are static: a linked runtime's strong
  sa_fmt_*/sa_modstate_* symbols do not override them in the
  generated TU (same convention as builtin externs).
- Libc extern call args are cast to declared param types; variadic
  libc calls (printf) pass extra args as uint64 slots.
- Unchanged from previous segment: zext masks to target width;
  atomic ordering collapsed to seq-cst, min/max rmw loud reject;
  release does not free; generated C is GNU-flavoured
  (__attribute__((weak)) now included); unused-label warnings;
  test suite leaves untracked `bear_sysfile_test.txt` (deleted,
  not committed).
- Repo AGENTS.md still records the C backend as deferred/out of
  scope; this segment ran under muse 59691 dispatch + user release.
  Updating AGENTS.md is outside the released scope, registered here.

## Push

No git object push route in this shell (fine-token connector ref API
cannot upload objects). Bundle updated at
`~/workspace/ocaml-sci-ruili-c.bundle`; please muse proxy-push branch
`ruili-c` (head = RESULT commit) and ls-remote read back.
