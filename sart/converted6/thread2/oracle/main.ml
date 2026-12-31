(* Byte oracle driver: run OCaml-original emit_builtins (verbatim
   subset, see manifest.json) on a scenario file and write the exact
   emitted bytes to stdout. tui_needed + byte count go to stderr.

   Scenario format (shared with the rattle probe generator):
     link static|dynamic
     mode whole|object|runtime
     env xmm15 0|1          (informational here; harness sets
                             SA_XMM15_ZERO for this process)
     sig <name> <normal|extern|export_decl|exported|test|ffi|gpu>
         <nparams> <void|i64> <fallible 0|1>
     call <name>
   Sig order is preserved (first-match main/mmap captures, stub order).
   Duplicate sig names are allowed (declared+defined suppression). *)

open Syntax
open Sa_types
open Emit_builtins

let kind_of = function
  | "normal" -> Normal
  | "extern" -> External
  | "export_decl" -> Exported_decl
  | "exported" -> Exported
  | "test" -> Test_func
  | "ffi" -> Ffi_wrapper
  | "gpu" -> Gpu
  | s -> failwith ("bad kind " ^ s)

let () =
  let path = Sys.argv.(1) in
  let ic = open_in path in
  let link = ref Static in
  let mode = ref Whole in
  let sigs = ref [] in
  let calls = ref [] in
  let fid = ref 0 in
  (try
     while true do
       let line = String.trim (input_line ic) in
       if line <> "" && line.[0] <> '#' then
         match String.split_on_char ' ' line with
         | ["link"; "static"] -> link := Static
         | ["link"; "dynamic"] -> link := Dynamic
         | ["mode"; "whole"] -> mode := Whole
         | ["mode"; "object"] -> mode := Object
         | ["mode"; "runtime"] -> mode := Runtime
         | ["env"; "xmm15"; _] -> ()
         | ["sig"; name; kind; nparams; ty; fallible] ->
             incr fid;
             let params =
               List.init (int_of_string nparams)
                 (fun i -> { pname = "p" ^ string_of_int i; pty = I64;
                             pcap = By_value; pnominal = None })
             in
             sigs := { fid = !fid; fname = name; params;
                       fkind = kind_of kind; return_cap = None;
                       return_ty = (if ty = "void" then Void else I64);
                       return_nominal = None;
                       return_fallible = fallible = "1";
                       fails_declared = None; entry = 0;
                       is_variadic = false; ignored = false;
                       should_panic = false } :: !sigs
         | ["call"; name] -> calls := name :: !calls
         | _ -> failwith ("bad scenario line: " ^ line)
     done
   with End_of_file -> ());
  close_in ic;
  let insts =
    Array.of_list
      (List.rev_map
         (fun func ->
            { body = Call { dst = None; func; args = [] };
              source_line = 0; expanded_line = 0; upstream = None;
              origin_file = ""; raw_text = ""; from_macro = false })
         !calls)
  in
  let m = { sigs = List.rev !sigs; consts = []; insts } in
  let buf = Buffer.create 1048576 in
  let tui = emit_builtins ~link:!link ~mode:!mode m (Text buf) in
  Printf.eprintf "tui_needed=%b bytes=%d\n%!" tui (Buffer.length buf);
  output_string stdout (Buffer.contents buf);
  flush stdout
