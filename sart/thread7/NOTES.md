# thread7 sart transcription — NOTES (C/WASM/JS emit)

Source: `~/workspace/bear-ocaml/wasm-replay-20261231/repo/lib/{emit_c,emit_wasm,emit_js}.ml`
Target: `~/workspace/bear-ocaml/sart-copy-20261231/thread7/{emit_c,emit_wasm,emit_js}.rt` (+ reserved `.rti` companions)

## Rules applied
- Header on each `.rt`: default immutable, explicit `let mut` for mutability, interface shape, rattle+.rti reservation.
- Body: mechanical verbatim copy of source after header marker; original comments/structure unchanged. No semantic rewrite (OCaml `ref`/`:=` etc. left as-is in body, to be mapped to `let mut` in a later real port).
- Rattle / `.rti`: structure reserves a `.rti` precompiled-interface reuse slot per unit (`emit_c.rti`/`emit_wasm.rti`/`emit_js.rti`, same stem beside `.rt`). Each `.rti` is a commented interface-shape placeholder only — not generated/consumed/proved, pending rattle/.rti interface definition. Future consumers may reuse the precompiled interface instead of recompiling the body.
- **Not compiled, not run.** No compilation/execution proof claimed (explicitly forbidden for this task). Verification limited to line counts and verbatim-suffix byte comparison.
- `emit_js.ml` is only a 2-line deferred stub (raises `Emit_error`); transcribed as-is, no JS backend invented.

## Interface shape (summary; full in each .rt/.rti header)
- emit_c: `open Sa_types; open Syntax; exception Emit_error of string`; `emit_c: module_->string`, `emit_c_opt ~shrink ~constpool`, `emit_c_files_opt ~shrink ~constpool ~out_name -> (string*string) list`, `emit_c_stream130_dir`/`emit_c_stream131_dir ~shrink ~constpool ~dir ~out_dir -> string`. No `.mli` in repo.
- emit_wasm: `open Syntax; exception Emit_error of string`; `emit_wasm`/`emit_wasm_stage`/`emit_wasm_try_table`/`emit_glue`/`emit_glue_stage`/`emit_glue_try_table: ...->string`, `emit_authfs_chunk: module_->string option`, `emit_wasm_and_glue_files_stage_exn: int->bool->module_->string*(string*string option)`. No `.mli` in repo.
- emit_js: `exception Emit_error of string; emit_js _m ~format:_` always raises (deferred).

## Mutable-point census (mechanical grep, occurrences; includes comments/strings, not semantic proof)

| pattern | emit_c.ml | emit_wasm.ml | emit_js.ml | total |
|---|---:|---:|---:|---:|
| `ref keyword` | 291 | 89 | 0 | 380 |
| `:= assignment` | 258 | 109 | 0 | 367 |
| `mutable keyword` | 0 | 0 | 0 | 0 |
| `let mut (source)` | 0 | 0 | 0 | 0 |
| `let x = ref bindings` | 257 | 64 | 0 | 321 |
| `incr/decr` | 221 | 48 | 0 | 269 |
| `Hashtbl.` | 229 | 268 | 0 | 497 |
| `Buffer.` | 176 | 371 | 0 | 547 |
| `Bytes.` | 10 | 0 | 0 | 10 |
| `Array.set/fill/blit` | 0 | 1 | 0 | 1 |
| `field assign <-` | 13 | 26 | 0 | 39 |
| `Obj.magic` | 0 | 0 | 0 | 0 |

- emit_c.ml: 71071 lines, 221 top-level `let`, 20 top-level `type`.
- emit_wasm.ml: 29168 lines, 62 top-level `let`, 3 top-level `type`.
- emit_js.ml: 2 lines, 1 top-level `let`, 0 top-level `type`.

Reading: no `mutable` fields and no source `let mut` anywhere; mutability is via `ref`+`:=`/`incr`/`decr` (emit_c 291 ref/258 `:=`/221 incr-decr; emit_wasm 89/109/48; emit_js 0) plus in-place `Hashtbl.`/`Buffer.` (emit_c 229/176; emit_wasm 268/371) and `<-` field assigns (13/26/0). In sart/rattle each such binding/container must become explicit `let mut` (or an explicitly mutable container) — count above is the porting workload, not yet applied to the verbatim body.
