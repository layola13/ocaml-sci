(* [sa_check] -- slim check-only binary (unit 103, Muse DM
   67257).  Drop-in for [sa check]: same output, diagnostics,
   --json / --fn-size-* / --dump-ir / --emit-sab surface and exit
   codes, at ~2.3MB and ~1.5ms startup instead of full sa's
   24MB / ~14.5ms (unit 102 pricing).  Other commands live in
   full [sa]. *)

let prog = "sa_check"

let usage =
  "usage: sa_check <command> [options]\n\
  \n\
  commands:\n\
  \  check <file.sa> [--emit-sab <path>] [--dump-ir]\n\
  \                                           flatten + verify (.sa)\n\
  \  version | help\n\
  \n\
  global: --json  (structured diagnostics)\n\
  \        --fn-size-warn N   warn above N instructions/function (default 2000)\n\
  \        --fn-size-error N  reject above N instructions/function (default 5000)\n\
  \n\
  slim binary: run/build-*/test/layout/explain are in full `sa`.\n"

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
       | _ -> Cli_common.unknown_command ~prog ~usage cmd)

let () = Cli_common.main ~prog ~usage run
