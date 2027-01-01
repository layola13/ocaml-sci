# rattle-sla: OCaml SLA compiler transcribed to Rattle

User order 2027-01-01: pause other work, 8 threads, first completely
transcribe (抄袭) the OCaml SLA compiler (lib/sla, epoch115 37e84042,
118,495 lines, 19 .ml) into Rattle (.rt), then automatically start
fixing compile errors. Rattle + precompiled std .rti
(Abreto build-3237c1496), --unproved, no proofs, no rustc.
BEAR rewrote SA in Rattle (heck 16.8MB vs 31.7MB OCaml); this is the
SLA frontend counterpart. Rattle/SA questions go to BEAR via parent.

## Module map (denominator)
sla_lower 49999, sla_import 13881, sla_mono 13599, sla_parser 12043,
sla_async 10303, sla_def_cache 7357, sla_cli 3476, sla_rattle_mod 1989,
sla_ast 1387, sla_derive 1350, sla_const_eval 1116, sla_lexer 707,
sla_sublanguage 408, sla_check_hooks 237, sla_packed_borrow 193,
sla_decl_target 190, sla_frontend 122, sla_error 101, sla_link 37.
Total 118,495 lines / 19 modules.

## Transcription conventions (all threads)
- One .rt per .ml under rattle-sla/src/, same base name.
- Preserve every type/function/logic branch; no stubbing, no dropping.
  Unconvertible constructs: keep faithful pseudo-Rattle + `// TODO-RS:`
  marker with OCaml source line, counted in report.
- OCaml -> Rattle mapping: variant -> enum, record -> struct,
  `let rec f x =` -> `fn f(x: ..) -> ..`, match -> match,
  ref -> Cell/&mut local, Hashtbl -> HashMap, Buffer -> String push,
  List.map/fold -> iterators or loops, Printf.sprintf -> format!,
  exception/raise -> Result/panic per site (note choice), option/result
  keep, string -> String, int -> i64 (note width), Int64 -> i64,
  Digest -> shim note, Unix/Filename/Sys -> std::fs/env note.
- Script-assisted mechanical conversion allowed; output must be
  reviewable Rattle-shaped code, not commented-out OCaml.
- Compile check per module where feasible:
  RATTLE=~/workspace/goals/goal/hidden_files/slabob-exp/rattle-oracle/rattle
  STD=~/workspace/goals/goal/hidden_files/rattle-prebuilt-std-20261231/stdlib-prebuilt
  interface step with 7 std .rti/.rtc, --unproved where applicable.
- Report: lines transcribed/total, TODO-RS count, compile status,
  BEAR question list.
