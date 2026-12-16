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


let duplicate_repeat () =
  let line repeat = "@const FILL = repeat:" ^ repeat ^ "\n" in
  let main = "@main() -> i32:\nL_ENTRY:\n    return 0\n" in
  let source a b = line a ^ line b ^ main in
  let same = parse (source "2 of 65" "2 of 0x41") in
  if List.length same.Syntax.consts <> 1 then failwith "duplicate was not merged";
  expect_same_asm same (parse (line "2 of 65" ^ main));
  expect_same_asm (parse (source "0 of 65" "0 of 66"))
    (parse (line "0 of 65" ^ main));
  let refuse b =
    match Flattener.parse_string (source "2 of 65" b) with
    | _ -> failwith "different repeat data was accepted as a duplicate"
    | exception Trap.Trap_exn r when r.Trap.trap = Trap.Duplicate_def -> ()
  in
  refuse "3 of 65";
  refuse "2 of 66"


let branch_return_label () =
  let m = parse {|@main() -> i32:
L_ENTRY:
    condition = eq 2, 2
    br condition -> ret, other
ret:
    !condition
    return 0
other:
    !condition
    return 1
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let definition = ".Lmain_ret:" in
  if List.length (List.filter (String.equal definition) lines) <> 1 then
    failwith "a source return label collided with the function epilogue";
  if not (List.mem "jne .Lmain_ret" lines) then
    failwith "the branch no longer targets the source label"

let () =
  let name, run =
    match Array.to_list Sys.argv with
    | [_; "inline-comment"] -> ("inline-comment", inline_comment)
    | [_; "numeric-boundary"] -> ("numeric-boundary", numeric_boundary)
    | [_; "duplicate-repeat"] -> ("duplicate-repeat", duplicate_repeat)
    | [_; "branch-ret-label"] -> ("branch-ret-label", branch_return_label)
    | _ -> invalid_arg "choose inline-comment, numeric-boundary, duplicate-repeat or branch-ret-label"
  in
  run ();
  Printf.printf "PASS %s\n%!" name
