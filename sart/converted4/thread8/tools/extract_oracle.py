#!/usr/bin/env python3
"""Extract OCaml-original byte oracle for the tail subset.

Verbatim copies: dyn_loader_asm.ml, tui_asm.ml, dlcodec_asm.ml,
quic_h3_asm.ml (whole files, sha manifest).
tail_oracle.ml assembled from verbatim slices of emit_asm.ml:
  sanitize 76..95, is_crate_mangled/fn_label_in/fn_label 135..149,
  builtin_externs_raw 6289..6795, builtin_extern_set 6797..6816,
  dispatch 135359..135410, tui+stub 145454..145491.
Adaptations (asserted, byte-neutral): sig record/variant types
redeclared (syntax.ml 56..61 predicates verbatim), prologue
declared/defined/exists_undef/tui_needed recomputed with the same
boolean semantics, stub slice `mode <> Runtime` -> `not runtime`,
`m.sigs` -> `sigs`. Source read-only.
"""
import hashlib, json, pathlib

B = pathlib.Path(__file__).resolve().parent.parent
LIB = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/lib"
SRC = B / "oracle/src"
SRC.mkdir(parents=True, exist_ok=True)
manifest = {}

def sha(b): return hashlib.sha256(b).hexdigest()

for f in ["dyn_loader_asm.ml", "tui_asm.ml", "dlcodec_asm.ml", "quic_h3_asm.ml"]:
    data = (LIB / f).read_bytes()
    (SRC / f).write_bytes(data)
    manifest[f] = {"sha256": sha(data), "bytes": len(data),
                   "lines": data.decode().count("\n")}

emit = (LIB / "emit_asm.ml").read_text(encoding="utf-8").split("\n")
def sl(a, b):  # 1-based inclusive
    return "\n".join(emit[a - 1:b])

stub = sl(145454, 145491)
assert stub.count("mode <> Runtime") == 1
assert stub.count("m.sigs") == 1
stub = stub.replace("mode <> Runtime", "not runtime").replace("m.sigs", "sigs")
dispatch = sl(135359, 135410)

tail = f'''(* Byte oracle: OCaml-original tail subset (see extract_oracle.py).
   Verbatim slices of lib/emit_asm.ml; adaptations documented there. *)

type fkind = Normal | External | Exported_decl | Test_func | Exported
           | Ffi_wrapper | Gpu
type fsig = {{ fid : int; fname : string; fkind : fkind }}

(* syntax.ml 56..61 verbatim *)
let is_extern s = s.fkind = External
let is_export_decl s = s.fkind = Exported_decl
let has_body s = s.fkind <> External && s.fkind <> Exported_decl

(* emit_asm.ml 76..95 verbatim *)
{sl(76, 95)}

(* emit_asm.ml 135..149 verbatim *)
{sl(135, 149)}

(* emit_asm.ml 6289..6795 verbatim *)
{sl(6289, 6795)}

(* emit_asm.ml 6797..6816 verbatim *)
{sl(6797, 6816)}

let emit_tail_subset ~dynamic ~runtime sigs buf =
  let declared name = List.exists (fun s -> s.fname = name) sigs in
  let defined name =
    (not runtime)
    && List.exists (fun s -> s.fname = name && has_body s) sigs in
  let exists_undef raw =
    List.exists
      (fun w -> w <> "" && declared w && not (defined w))
      (String.split_on_char ' '
         (String.map (fun c -> if c = '\\n' then ' ' else c) raw)) in
  let tui_needed =
    List.exists
      (fun s ->
         String.length s.fname > 11
         && String.sub s.fname 0 11 = "sa_std_tui_"
         && s.fname <> "sa_std_tui_supported")
      sigs in
  let e s = Buffer.add_string buf s; Buffer.add_char buf '\\n' in
  (* emit_asm.ml 135359..135410 verbatim *)
{dispatch}
  (* emit_asm.ml 145454..145491 verbatim modulo mode/m.sigs *)
{stub}
  tui_needed
'''
(SRC / "tail_oracle.ml").write_text(tail, encoding="utf-8")
manifest["tail_oracle.ml"] = {"sha256": sha(tail.encode()),
                              "bytes": len(tail.encode()),
                              "lines": tail.count("\n")}
(B / "oracle/manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
print("oracle extracted:", manifest)
