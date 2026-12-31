(* OCaml oracle for round4 thread7: prints the same dump as the
   rattle probe PROBE_DUMP=1, using lib/{trap,compile,...} copied
   verbatim by diff_check.py into a temp dir (sart-wt untouched).
   Run with cwd = thread7 dir so cases/ paths match. *)

let read_case name =
  let ic = open_in_bin ("cases/" ^ name) in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic; s

let dump_module tag m =
  let gas = Compile.verify m in
  Printf.printf "CASE %s sigs=%d consts=%d insts=%d gas=%d\n" tag
    (List.length m.Syntax.sigs) (List.length m.Syntax.consts)
    (Array.length m.Syntax.insts) gas;
  List.iter
    (fun s ->
       Printf.printf
         "SIG %s kindtag=%d ret=%s entry=%d ignored=%b should_panic=%b has_body=%b header=%s\n"
         s.Syntax.fname (Sa_types.func_kind_tag s.Syntax.fkind)
         (Sa_types.prim_type_name s.Syntax.return_ty) s.Syntax.entry
         s.Syntax.ignored s.Syntax.should_panic (Syntax.has_body s)
         (Syntax.write_header s))
    m.Syntax.sigs;
  List.iter
    (fun c ->
       Printf.printf "CONST %s bytes=%s srcline=%d\n" c.Syntax.cname
         (Trap.json_escape c.Syntax.cbytes) c.Syntax.const_source_line)
    m.Syntax.consts;
  Array.iter
    (fun it ->
       Printf.printf "INST %s src=%d exp=%d origin=%s raw=%s\n"
         (Syntax.inst_kind_name (Syntax.kind_tag it.Syntax.body))
         it.Syntax.source_line it.Syntax.expanded_line
         it.Syntax.origin_file (Trap.json_escape it.Syntax.raw_text))
    m.Syntax.insts

let () =
  Printf.printf "TRAPCOUNT %d\n" (List.length Trap.all);
  List.iter
    (fun t ->
       Printf.printf "TRAP %s %d %s\n" (Trap.name t) (Trap.code t)
         (Trap.explain t);
       match Trap.of_name (Trap.name t) with
       | Some u -> Printf.printf "OFNAME %s %d\n" (Trap.name t) (Trap.code u)
       | None -> Printf.printf "OFNAME %s none\n" (Trap.name t))
    Trap.all;
  (match Trap.of_name "NoSuchTrap" with
   | Some u -> Printf.printf "OFNAME NoSuchTrap %d\n" (Trap.code u)
   | None -> Printf.printf "OFNAME NoSuchTrap none\n");
  let r1 =
    Trap.make Trap.Borrow_conflict ~message:"locked \"x\"\\y\n\tz"
      ~file:"a.sa" ~line:9 ~source_line:7 ~register:"p"
      ~func:"@main() -> i32:" ~is_ffi_wrapper:false ~expected_mask:1
      ~actual_mask:4 ~hint:"release !view" ()
  in
  Printf.printf "JSON1 %s\n" (Trap.trap_json r1);
  Printf.printf "HUMAN1 %s\n" (Trap.trap_human r1);
  let r2 =
    Trap.make Trap.Phi_state_conflict ~message:"join"
      ~registers:["a"; "b\"c"] ~upstream_file:"up.sa" ~upstream_line:3
      ~upstream_col:5 ()
  in
  Printf.printf "JSON2 %s\n" (Trap.trap_json r2);
  Printf.printf "HUMAN2 %s\n" (Trap.trap_human r2);
  let r3 = Trap.make Trap.Gas_exceeded ~message:"gas" ~file:"only.sa" () in
  Printf.printf "JSON3 %s\n" (Trap.trap_json r3);
  Printf.printf "HUMAN3 %s\n" (Trap.trap_human r3);
  Printf.printf "ESC %s\n" (Trap.json_escape "a\"b\\c\nd\re\tf\001g");
  List.iter
    (fun name ->
       let m = Compile.load_source ~filename:"<probe>" (read_case name) in
       dump_module name m)
    ["hello.sa"; "alloc.sa"; "helper.sa"; "testhdr.sa"; "loop.sa"];
  dump_module "main_import.sa" (Compile.load_path "cases/main_import.sa");
  dump_module "default_filename"
    (Compile.load_source "@main() -> i32:\nL_M:\n    return 0\n");
  Printf.printf "FNSIZE default_warn=%d default_limit=%d warn=%d limit=%d\n"
    Compile.default_fn_size_warn Compile.default_fn_size_limit
    (Compile.fn_size_warn ()) (Compile.fn_size_limit ());
  (try Compile.set_fn_size_warn 0; Printf.printf "SETERR warn0 ok\n"
   with Invalid_argument e -> Printf.printf "SETERR warn0 %s\n" e);
  (try Compile.set_fn_size_limit (-3); Printf.printf "SETERR limit-3 ok\n"
   with Invalid_argument e -> Printf.printf "SETERR limit-3 %s\n" e);
  Printf.printf "FNSIZE after_err warn=%d limit=%d\n"
    (Compile.fn_size_warn ()) (Compile.fn_size_limit ());
  (try Compile.set_fn_size_warn 1234;
       Printf.printf "SET warn1234 ok warn=%d\n" (Compile.fn_size_warn ())
   with Invalid_argument e -> Printf.printf "SET warn1234 err %s\n" e);
  (try Compile.set_fn_size_limit 4321;
       Printf.printf "SET limit4321 ok limit=%d\n" (Compile.fn_size_limit ())
   with Invalid_argument e -> Printf.printf "SET limit4321 err %s\n" e)
