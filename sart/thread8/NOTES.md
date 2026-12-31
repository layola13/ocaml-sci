# sart copy thread8/8 — CLI/test shape

Source root: `~/workspace/bear-ocaml/wasm-replay-20261231/repo`
Output: `~/workspace/bear-ocaml/sart-copy-20261231/thread8/`

Mechanical verbatim transcription only. Each `.rt` = 11-line header + source
`.ml` body byte-for-byte unmodified (body sha256 == source sha256, checked by
the copying script). Nothing was compiled or run; no compile/run proof is
claimed for sart/rattle, and the copied bodies are still OCaml-shaped text,
not yet converted sart.

## Header convention (all four files)

- sart defaults: bindings immutable by default; mutation only via explicit
  `let mut x = ...` (then `x = ...` reassignment).
- Source OCaml `ref` / `:=` / `mutable` fields / array `<-` are NOT rewritten
  in this pass; they are inventoried below as `let mut` conversion points.
- rattle+.rti: structure reserves `.rti` precompiled-interface reuse — each
  `.rt` unit is to expose/consume a `.rti` interface artifact (precompiled
  interface, reused instead of re-parsing/re-checking the unit) once the sart
  toolchain defines it. No `.rti` is generated or validated here; the
  reservation is header/NOTES-level only, no interface files in thread8.

## Files / line counts

| source | source lines | .rt | .rt lines (incl. 11-line header) |
|---|---:|---|---:|
| `bin/main.ml` | 3692 | `main.rt` | 3703 |
| `test/test_sci.ml` | 39782 | `test_sci.rt` | 39793 |
| `test/test_sla.ml` | 8177 | `test_sla.rt` | 8188 |
| `test/test_wasm.ml` | 11374 | `test_wasm.rt` | 11385 |
| **total** | **63025** |  | **63069** |

## Mutable-point inventory (grep/regex counts over source text)

Counts are textual occurrences, not a semantic analysis: hits inside string
literals / embedded SA/SLA test text are included. In particular all 4 textual
`mutable` hits are inside test-name strings (`test_sci.ml`: "double mutable
borrow"; `test_sla.ml`: 3 test names) — no `mutable` record-field declaration
was observed, and `<-` occurs 0 times in all four files. `!x` deref counts are
omitted: embedded test text inflates them beyond use (e.g. test_sci).

| file | let x = ref | ref token | := | incr | decr | mutable (textual) | <- (field/array assign) | Bytes/String set|blit*|fill | Hashtbl add|replace|remove|clear|reset | Buffer add_*|clear|reset|truncate | Queue/Stack mutate | Lazy.force |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| main.rt | 44 | 61 | 118 | 24 | 0 | 0 | 0 | 0 | 13 | 1 | 0 | 3 |
| test_sci.rt | 24 | 30 | 29 | 22 | 1 | 1 | 0 | 10 | 0 | 126 | 0 | 0 |
| test_sla.rt | 4 | 11 | 0 | 5 | 0 | 3 | 0 | 0 | 0 | 3 | 0 | 0 |
| test_wasm.rt | 2 | 7 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 13 | 0 | 0 |
| **total** | **74** | **109** | **147** | **53** | **1** | **4** | **0** | **10** | **13** | **143** | **0** | **3** |

### Conversion reading

- Primary `let mut` candidates: the `let x = ref` bindings (74 creations)
  plus their `:=` (147) / `incr` (53) / `decr` (1) update sites.
  `main.rt` is the dense one (CLI flags/state refs); the three test files are
  mostly top-level `passed`/`failed`(/`skipped`) counters updated by `incr`.
- Container mutation that `let mut` alone does not cover (needs sart
  container/ownership story, or stays interior-mutable): Hashtbl
  13 sites (all `Hashtbl.replace`, all in main),
  Buffer add_* 143 sites (mostly test_sci harness output capture),
  Bytes/String set|blit*|fill 10 sites (9 `Bytes.set` + 1 `Bytes.blit_string`, all test_sci).
- `Lazy.force` 3 sites (all main: build fingerprint / builtin sets) —
  memoized-cell mutation, separate from `let mut`.

### Distinct names

- `main.rt`: distinct `let x = ref` names 36 (asm_bytes, bypass, debug, direct_units, done_results, enc_secs, expect_epoch, failures, fb_src_bytes, fb_units, file, flags, hits, i, j, json_mode, keys, last_bucket, manifest_debug, n, name, package, parts, passed, pending, pos, running, runtime_fb, sa_total, src_bytes, timing_mode, tt3, value_opts, wanted, window, window_bytes); top-level refs 2 (json_mode, timing_mode); distinct `:=` targets 40 (asm_bytes, asm_total, attempted_src_bytes, backend, bypass, debug, done_results, enc_secs, entry, expect_epoch, expect_version, fb_src_bytes, file, flags, format, json, json_mode, keys, last_bucket, manifest_debug, name, ok, other, out, out_total, package, parts, pending, pos, running, runtime_fb, sa_total, src_bytes, timing_mode, tt3, units, value_opts, wanted, window, window_bytes).
- `test_sci.rt`: distinct `let x = ref` names 21 (acc, back, body, ca, checks, cur, failed, got, j, labels, n, names, out_buf, passed, req_sid, server, skipped, status, stored, stored_path, uid); top-level refs 3 (failed, passed, skipped); distinct `:=` targets 18 (acc, back, back_fin, body, body_fin, ca, cur, got, got_fin, labels, names, null_code, out_buf, req_sid, server, status, stored, stored_path).
- `test_sla.rt`: distinct `let x = ref` names 4 (failed, failures, ok_count, passed); top-level refs 2 (failed, passed); distinct `:=` targets 0 (-).
- `test_wasm.rt`: distinct `let x = ref` names 2 (failed, passed); top-level refs 2 (failed, passed); distinct `:=` targets 0 (-).
