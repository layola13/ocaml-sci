(* [sa_wasm] -- slim check + build-wasm binary (unit 103, Muse
   DM 67257).  Drop-in for [sa check] / [sa build-wasm]: same
   output, diagnostics, --json / --fn-size-* surface, exit codes
   and byte-identical wasm emission, at ~3.0MB and ~1.5ms
   startup instead of full sa's 24MB / ~14.5ms (unit 102
   pricing).  Other commands live in full [sa]. *)

let prog = "sa_wasm"

let usage =
  "usage: sa_wasm <command> [options]\n\
  \n\
  commands:\n\
  \  check <file.sa> [--emit-sab <path>] [--dump-ir]\n\
  \                                           flatten + verify (.sa)\n\
  \  build-wasm <file.sa> [-o out.wasm]       WebAssembly binary\n\
  \  version | help\n\
  \n\
  global: --json  (structured diagnostics)\n\
  \        --fn-size-warn N   warn above N instructions/function (default 2000)\n\
  \        --fn-size-error N  reject above N instructions/function (default 5000)\n\
  \n\
  slim binary: run/build-asm/build-js/build-ll/test/layout/explain are in full `sa`.\n"

let do_build_wasm opts pos =
  let path = Cli_common.file_arg usage pos "build-wasm" in
  let (m, _gas) = Cli_common.load_and_verify path in
  let out =
    match Cli_common.opt_value opts "o" with
    | Some o -> o
    | None -> Cli_common.replace_extension path ".wasm"
  in
  (try Cli_common.write_file out (Emit_wasm.emit_wasm m)
   with Emit_wasm.Emit_error msg ->
     Printf.eprintf "error: build-wasm: %s\n%!" msg;
     exit 1);
  0

let run argv =
  match argv with
  | [] ->
      prerr_string usage;
      2
  | "--version" :: _
  | "version" :: _ ->
      Printf.printf "%s %s\n%!" prog Cli_common.version_string;
      0
  | "--help" :: _ | "-h" :: _ | "help" :: _ ->
      print_string usage;
      0
  | cmd :: rest ->
      let (opts, flags, pos) = Cli_common.split_options rest in
      (match cmd with
       | "check" -> Cli_common.do_check usage opts flags pos
       | "build-wasm" -> do_build_wasm opts pos
       | _ -> Cli_common.unknown_command ~prog ~usage cmd)

let () = Cli_common.main ~prog ~usage run
