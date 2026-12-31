(* OCaml oracle for negative cases: prints caught trap_human /
   Deferred message per case, same sources as rattle probe. *)
let run case f =
  try f (); Printf.printf "%s NO-TRAP\n" case
  with
  | Trap.Trap_exn r -> Printf.printf "%s %s\n" case (String.concat "\\n" (String.split_on_char '\n' (Trap.trap_human r)))
  | Sab.Deferred m -> Printf.printf "%s DEFERRED %s\n" case m
  | Sys_error m -> Printf.printf "%s SYS_ERROR %s\n" case m

let () =
  run "forbidden_syntax" (fun () ->
    ignore (Compile.load_source ~filename:"bad.sa"
      "@main() -> i32:\nL_M:\n    if x { return 0 }\n"));
  run "duplicate_def" (fun () ->
    ignore (Compile.load_source ~filename:"bad.sa"
      "#def K = 1\n#def K = 2\n@main() -> i32:\nL_M:\n    return 0\n"));
  run "unknown_register" (fun () ->
    let m = Compile.load_source ~filename:"bad.sa"
      "@main() -> i64:\nL_M:\n    return q\n" in
    ignore (Compile.verify m));
  run "memory_leak" (fun () ->
    let m = Compile.load_source ~filename:"bad.sa"
      "@main() -> i32:\nL_M:\n    p = alloc 64\n    return 0\n" in
    ignore (Compile.verify m));
  run "fn_size_limit" (fun () ->
    Compile.set_fn_size_limit 2;
    let m = Compile.load_source ~filename:"bad.sa"
      "@main() -> i32:\nL_M:\n    x = add 1, 2\n    !x\n    return 0\n" in
    ignore (Compile.verify m));
  run "import_missing" (fun () ->
    ignore (Compile.load_path "cases/no_such_file.sa"));
  run "import_unresolved" (fun () ->
    ignore (Compile.load_source ~filename:"bad.sa"
      "@import \"no_such_dep.sa\"\n@main() -> i32:\nL_M:\n    return 0\n"));
  run "sab_deferred" (fun () ->
    ignore (Compile.load_path "cases/probe.sab"))
