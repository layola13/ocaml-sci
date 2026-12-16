(* Small, individually selected positives for the x86-64 syntax changes.
   This does not run the interpreter, assembler, or generated program. *)

let parse text =
  let ir = Flattener.parse_string text in
  ignore (Compile.verify ir);
  ir

let expect_same_asm actual expected =
  if Emit_asm.emit_asm actual <> Emit_asm.emit_asm expected then
    failwith "ASM differs from the equivalent ordinary program"

let inline_comment () =
  let body = "@main() -> i32:\nL_ENTRY:\n    return COUNT\n" in
  let plain = parse ("#def COUNT = (2 + 3) * 4\n" ^ body) in
  let commented =
    parse ("#def COUNT = (2 + 3) * 4 // four groups\n" ^ body)
  in
  (match commented.Syntax.insts with
   | [| { Syntax.body = Syntax.Label "L_ENTRY"; _ };
        { Syntax.body = Syntax.Return (Some (Syntax.Imm 20L)); _ } |] -> ()
   | _ -> failwith "the definition did not become the integer 20");
  expect_same_asm commented plain

let numeric_boundary () =
  let source operands =
    "#def x10 = 42\n@main() -> i32:\nL_ENTRY:\n    value = add "
    ^ operands ^ "\n    return value\n"
  in
  let parsed = parse (source "0x10, x10") in
  (match parsed.Syntax.insts with
   | [| _; { Syntax.body =
               Syntax.Op { a = Syntax.Imm 16L; b = Some (Syntax.Imm 42L); _ }; _ };
        _ |] -> ()
   | _ -> failwith "the hex literal and the standalone name were not distinct");
  expect_same_asm parsed (parse (source "16, 42"))

let () =
  let name, run =
    match Array.to_list Sys.argv with
    | [_; "inline-comment"] -> ("inline-comment", inline_comment)
    | [_; "numeric-boundary"] -> ("numeric-boundary", numeric_boundary)
    | _ -> invalid_arg "choose inline-comment or numeric-boundary"
  in
  run ();
  Printf.printf "PASS %s\n%!" name
