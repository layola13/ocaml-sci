(* Shared CLI core for the slim binaries [sa_check] and
   [sa_wasm] (unit 103, Muse DM 67257 ruling on the unit 102
   pricing/trial).

   ocamlopt links only referenced units from sci.cmxa, so a slim
   binary is just another executable stanza over the same library:
   [sa_check] pulls Flattener+Referee (~2.3MB vs full sa 24MB),
   [sa_wasm] adds Emit_wasm (~3.0MB).  Startup drops from
   ~14.5ms/process (module init + frametable registration of
   Emit_asm/Interp) to ~1.5ms, which dominates census-scale
   check/build walls (unit 101a: startup ~82% of check wall).

   This module deliberately mirrors the corresponding pieces of
   bin/main.ml (GC minor heap, --json diagnostics, --fn-size-*
   guard flags, SA_PROFILE marks, trap printing, exit codes) so
   the slim commands are drop-in for [sa check] / [sa build-wasm].
   It must NOT reference Interp/Emit_asm/Emit_js/Emit_llvm --
   even an exception pattern would link those units back in.
   bin/main.ml (full sa) is untouched. *)

let version_string = "ocaml-sci 0.1.0"

(* Same GC tuning as bin/main.ml (unit 101b); explicit
   OCAMLRUNPARAM always wins. *)
let () =
  match Sys.getenv_opt "OCAMLRUNPARAM" with
  | Some _ -> ()
  | None ->
      Gc.set { (Gc.get ()) with Gc.minor_heap_size = 1_048_576 }

let json_mode = ref false

let print_trap r =
  if !json_mode then
    Printf.eprintf "%s\n%!" (Trap.trap_json r)
  else
    Printf.eprintf "error[%s]: %s\n%!" (Trap.name r.Trap.trap) r.Trap.message;
  if not !json_mode then
    (match r.Trap.register with
     | Some reg -> Printf.eprintf "  register: %s\n%!" reg
     | None -> ());
  if not !json_mode then
    (match r.Trap.hint with
     | Some h -> Printf.eprintf "  hint: %s\n%!" h
     | None -> ());
  ()

let write_file path content =
  let oc = open_out_bin path in
  output_string oc content;
  close_out oc

(* SA_PROFILE=1 phase timing (stderr, CPU seconds), as main.ml *)
let profile_on = Sys.getenv_opt "SA_PROFILE" <> None
let profile_last = ref (Sys.time ())
let profile_mark name =
  if profile_on then begin
    let now = Sys.time () in
    Printf.eprintf "PROFILE %-16s %8.1fms\n%!" name
      ((now -. !profile_last) *. 1000.0);
    profile_last := now
  end

let load_and_verify path =
  profile_last := Sys.time ();
  let m = Compile.load_path path in
  profile_mark "load";
  let gas = Compile.verify m in
  profile_mark "verify";
  (m, gas)

let replace_extension path ext =
  let n = String.length path in
  if n > 3 && String.sub path (n - 3) 3 = ".sa" then
    String.sub path 0 (n - 3) ^ ext
  else path ^ ext

(* Option splitting, subset of main.ml's recognising the options
   the slim commands take: -o/--out, --emit-sab, --dump-ir. *)
let split_options args =
  let value_opts = ref [] in
  let flags = ref [] in
  let pos = ref [] in
  let rec go = function
    | [] -> ()
    | "--" :: rest ->
        List.iter (fun x -> pos := x :: !pos) rest
    | "-o" :: v :: rest ->
        value_opts := ("o", v) :: !value_opts; go rest
    | "--out" :: v :: rest ->
        value_opts := ("o", v) :: !value_opts; go rest
    | "--emit-sab" :: v :: rest ->
        value_opts := ("emit-sab", v) :: !value_opts; go rest
    | "--dump-ir" :: rest -> flags := "dump-ir" :: !flags; go rest
    | x :: rest -> pos := x :: !pos; go rest
  in
  go args;
  (!value_opts, !flags, List.rev !pos)

let opt_value opts key =
  let rec go = function [] -> None | (k, v) :: r -> if k = key then Some v else go r in
  go opts

let file_arg usage pos cmd =
  match pos with
  | [] ->
      Printf.eprintf "error: %s requires a file argument\n%!" cmd;
      Printf.eprintf "%s%!" usage;
      exit 2
  | f :: _ -> f

let do_check usage opts flags pos =
  let path = file_arg usage pos "check" in
  let m = Compile.load_path path in
  if List.mem "dump-ir" flags then
    Array.iteri
      (fun i inst ->
         Printf.printf "%d: %s [%s]\n%!" i (Syntax.raw_text_string inst) inst.Syntax.origin_file)
      m.Syntax.insts;
  let gas = Compile.verify m in
  (match opt_value opts "emit-sab" with
   | Some out -> ignore (Sab.encode m); ignore out
   | None -> ());
  if !json_mode then
    Printf.printf
      "{\"file\":\"%s\",\"ok\":true,\"instructions\":%d,\"gas\":%d,\"trap\":null}\n%!"
      (Trap.json_escape path) (Array.length m.Syntax.insts) gas
  else
    Printf.printf "%s: OK (%d instructions, gas %d)\n%!" path
      (Array.length m.Syntax.insts) gas;
  0

(* Fn-size guard flags, identical policy to main.ml. *)
let strip_fn_size_flag argv =
  let set flag v =
    match int_of_string_opt v with
    | Some n when n > 0 ->
        if flag = "--fn-size-warn" then Compile.set_fn_size_warn n
        else Compile.set_fn_size_limit n
    | _ ->
        invalid_arg
          (Printf.sprintf
             "%s expects a positive integer threshold (got '%s'); the fn-size guard cannot be disabled"
             flag v)
  in
  let rec go acc = function
    | [] -> List.rev acc
    | ("--fn-size-warn" | "--fn-size-error") as flag :: v :: rest ->
        set flag v;
        go acc rest
    | [ ("--fn-size-warn" | "--fn-size-error") as flag ] ->
        invalid_arg (flag ^ " expects a positive integer threshold")
    | a :: rest
      when Util.starts_with a "--fn-size-warn="
           || Util.starts_with a "--fn-size-error=" ->
        let eq = String.index a '=' in
        set (String.sub a 0 eq)
          (String.sub a (eq + 1) (String.length a - eq - 1));
        go acc rest
    | a :: rest -> go (a :: acc) rest
  in
  let argv = go [] argv in
  if Compile.fn_size_warn () >= Compile.fn_size_limit () then
    invalid_arg
      (Printf.sprintf
         "fn-size thresholds must satisfy warn < error (got warn=%d error=%d)"
         (Compile.fn_size_warn ()) (Compile.fn_size_limit ()));
  argv

(* Top-level driver: strips --json and --fn-size-*, dispatches
   via [run], maps exceptions to the same exit codes as main.ml.
   No Interp/Emit_asm handlers here by design (see header). *)
let main ~prog ~usage run =
  if profile_on then
    Printf.eprintf "PROFILE %-16s %8.1fms\n%!" "startup_cpu"
      (Sys.time () *. 1000.0);
  let argv =
    List.filter
      (fun a ->
         if a = "--json" then begin json_mode := true; false end else true)
      (List.tl (Array.to_list Sys.argv))
  in
  let code =
    try run (strip_fn_size_flag argv) with
    | Invalid_argument msg ->
        Printf.eprintf "error: %s\n%!" msg;
        2
    | Trap.Trap_exn r ->
        print_trap r;
        1
    | Sab.Deferred msg ->
        Printf.eprintf "error: %s\n%!" msg;
        1
    | Sys_error msg ->
        Printf.eprintf "error: %s\n%!" msg;
        1
  in
  ignore prog;
  ignore usage;
  exit code

let unknown_command ~prog ~usage cmd =
  Printf.eprintf
    "error: unknown command '%s' for %s (slim binary; use full `sa` for other commands)\n%!"
    cmd prog;
  prerr_string usage;
  2
