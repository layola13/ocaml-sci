(* rust2rattle CLI: rust2rattle <in.rs> -o <out.rt>
   [--dump-decls] [--quiet]

   Converts one Rust source file to Rattle .rt source.
   Notes (strips/mappings/parser warnings) go to stderr
   unless --quiet.  Unsupported constructs exit 1 with a
   file:line message; nothing is silently dropped. *)

let usage () =
  prerr_endline
    "usage: rust2rattle <in.rs> -o <out.rt> [--dump-decls] [--quiet] [--keep-self-crate]";
  exit 2

let read_file path =
  let ic = open_in_bin path in
  let len = in_channel_length ic in
  let buf = Bytes.create len in
  really_input ic buf 0 len;
  close_in ic;
  Bytes.to_string buf

let write_file path text =
  let oc = open_out_bin path in
  output_string oc text;
  close_out oc

let () =
  let input = ref None in
  let output = ref None in
  let dump = ref false in
  let quiet = ref false in
  let keep_self_crate = ref false in
  let args = Array.to_list Sys.argv |> List.tl in
  let rec parse = function
    | [] -> ()
    | "-o" :: path :: rest ->
        output := Some path;
        parse rest
    | "--dump-decls" :: rest ->
        dump := true;
        parse rest
    | "--quiet" :: rest ->
        quiet := true;
        parse rest
    | "--keep-self-crate" :: rest ->
        keep_self_crate := true;
        parse rest
    | ("-h" | "--help") :: _ -> usage ()
    | path :: rest ->
        (match !input with
         | None -> input := Some path
         | Some _ -> usage ());
        parse rest
  in
  parse args;
  let input = match !input with Some p -> p | None -> usage () in
  let src = read_file input in
  try
    if !dump then
      List.iter print_endline
        (R2r_convert.dump_decls ~filename:input src)
    else begin
      let output = match !output with Some p -> p | None -> usage () in
      let result =
        R2r_convert.convert ~filename:input
          ~keep_self_crate:!keep_self_crate src
      in
      if not !quiet then
        List.iter (fun n -> prerr_endline ("note: " ^ n)) result.notes;
      write_file output result.output
    end
  with
  | R2r_convert.Convert_error msg ->
      prerr_endline ("rust2rattle: " ^ msg);
      exit 1
  | Sla_error.Error (span, msg) ->
      prerr_endline
        (Printf.sprintf "rust2rattle: %s:%d:%d: %s" input span.line
           span.col msg);
      exit 1
