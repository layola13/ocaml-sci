(* Byte oracle driver: OCaml-original tail subset on a scenario.
   Scenario: link static|dynamic / mode whole|object|runtime /
   sig <name> <kind> <nparams> <void|i64> <fallible> (order kept,
   duplicates allowed). Stdout = emitted bytes; stderr tui/bytes. *)
open Tail_oracle

let kind_of = function
  | "normal" -> Normal | "extern" -> External
  | "export_decl" -> Exported_decl | "exported" -> Exported
  | "test" -> Test_func | "ffi" -> Ffi_wrapper | "gpu" -> Gpu
  | s -> failwith ("bad kind " ^ s)

let () =
  let ic = open_in Sys.argv.(1) in
  let dynamic = ref false and runtime = ref false in
  let sigs = ref [] and fid = ref 0 in
  (try while true do
     let line = String.trim (input_line ic) in
     if line <> "" && line.[0] <> '#' then
       match String.split_on_char ' ' line with
       | ["link"; "dynamic"] -> dynamic := true
       | ["link"; "static"] -> dynamic := false
       | ["mode"; "runtime"] -> runtime := true
       | ["mode"; _] -> runtime := false
       | ["sig"; name; kind; _; _; _] ->
           incr fid;
           sigs := { fid = !fid; fname = name; fkind = kind_of kind } :: !sigs
       | _ -> failwith ("bad scenario line: " ^ line)
   done with End_of_file -> ());
  close_in ic;
  let buf = Buffer.create 1048576 in
  let tui = emit_tail_subset ~dynamic:!dynamic ~runtime:!runtime
              (List.rev !sigs) buf in
  Printf.eprintf "tui_needed=%b bytes=%d\n%!" tui (Buffer.length buf);
  output_string stdout (Buffer.contents buf);
  flush stdout
