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


let qualified_numeric_defs () =
  let m = Flattener.parse_file "test/fixtures/qualified_numeric_defs/main.sa" in
  ignore (Compile.verify m);
  let adds = Array.to_list m.Syntax.insts |> List.filter_map (fun i ->
    match i.Syntax.body with
    | Syntax.Op { op = Syntax.Op_add; a; b = Some b; _ } -> Some (a, b)
    | _ -> None)
  in
  if adds <> [(Syntax.Imm 3L, Syntax.Imm 4L); (Syntax.Reg "items", Syntax.Imm 14L)] then
    failwith "qualified names must resolve declared values independently before lowering"

let operator_spelled_register () =
  let m = Flattener.parse_file "test/fixtures/operator_spelled_register/main.sa" in
  ignore (Compile.verify m);
  let uses = Array.to_list m.Syntax.insts |> List.filter_map (fun i ->
    match i.Syntax.body with
    | Syntax.Op { op = Syntax.Op_rem; dst = "rem"; a = Syntax.Reg "source";
                  b = Some (Syntax.Imm 5L); _ } -> Some `Remainder
    | Syntax.Assign { dst = "saved"; src = Syntax.Reg "rem" } -> Some `Assign
    | _ -> None)
  in
  if uses <> [`Remainder; `Assign] then
    failwith "the opcode and the same-spelled register must remain distinct"

let signed_fptosi_i32 () =
  let m = Flattener.parse_file "test/fixtures/signed_fptosi_i32/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let rec after_conversion = function
    | "cvttsd2si rax, xmm0" :: "movsxd rax, eax" :: rest -> rest
    | _ :: rest -> after_conversion rest
    | [] -> failwith "the i32 conversion must produce a signed word slot"
  in
  if not (List.mem "mov rcx, 4294967295" (after_conversion lines)) then
    failwith "the in-block widening must use the actual i32 source width"

let private_macro_temporary () =
  let m = Flattener.parse_file "test/fixtures/private_macro_temporary/main.sa" in
  ignore (Compile.verify m);
  let initializers = Array.to_list m.Syntax.insts |> List.filter_map (fun i ->
    match i.Syntax.body with
    | Syntax.Op { op = Syntax.Op_add; dst; a = Syntax.Reg src;
                  b = Some (Syntax.Imm 2L); _ } -> Some (dst, src)
    | _ -> None)
  in
  match initializers with
  | [(first, "_subtotal"); (second, "quote")]
      when first <> "_subtotal" && second <> "_subtotal" && first <> second -> ()
  | _ -> failwith "private temporary renaming captured a caller argument"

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




let nested_byte_constant () =
  let m = Flattener.parse_file "test/fixtures/nested_byte_constant/main.sa" in
  ignore (Compile.verify m);
  let frame = List.find (fun c -> c.Syntax.cname = "FRAME") m.Syntax.consts in
  if frame.Syntax.ckind <> Syntax.Struct_
     || frame.Syntax.cbytes <> "ID!new." || frame.Syntax.vtable_slots <> [] then
    failwith "nested byte fields must compose in order without padding or relocation"

let nested_repeat_constant () =
  let m = Compile.load_path ~asm_text:true "test/fixtures/nested_repeat_constant/main.sa" in
  ignore (Compile.verify m);
  let frame = List.find (fun c -> c.Syntax.cname = "FRAME") m.Syntax.consts in
  (match frame.Syntax.ckind, frame.Syntax.cbytes with
   | Syntax.Struct_segments [Syntax.Const_bytes "A"; Syntax.Const_fill (3, 46);
                             Syntax.Const_bytes "!?"] , "" -> ()
   | _ -> failwith "the nested repeat was not kept as a compact ordered fill");
  if not (Util.contains (Emit_asm.emit_asm m)
            "sa_const_FRAME:\n    .ascii \"A\"\n    .fill 3, 1, 46\n    .ascii \"!?\"\n") then
    failwith "the assembler did not emit the packed fields in declaration order"

let direct_constant_field_load () =
  let m = Flattener.parse_file "test/fixtures/direct_constant_field_load/main.sa" in
  ignore (Compile.verify m);
  let fsig = Option.get (Syntax.find_sig m "main") in
  let (lo, hi) = Syntax.func_range m fsig in
  let (_, locals) = Referee.collect_reg_names m fsig lo hi in
  let result = Array.to_list m.Syntax.insts |> List.filter_map (fun inst ->
    match inst.Syntax.body with
    | Syntax.Load { base; offset; ty; is_take = false; _ } ->
        Some (Referee.resolve_const_load m locals ~base ~offset ~ty)
    | _ -> None
  ) in
  if result <> [Ok (Some "TOTALS")] then
    failwith "a direct read must select the imported constant, not a local stack slot";
  if not (Util.contains (Emit_asm.emit_asm m)
            "    lea rax, [rip + sa_const_TOTALS]\n    mov eax, dword ptr [rax + 4]\n") then
    failwith "the native load must use the constant's exact field address and width"

let direct_packed_constant_load () =
  let m = Compile.load_path ~asm_text:true "test/fixtures/direct_packed_constant_load/main.sa" in
  ignore (Compile.verify m);
  let pick name = List.find (fun c -> c.Syntax.cname = name) m.Syntax.consts in
  let header = pick "HEADER" and frame = pick "FRAME" in
  (match frame.Syntax.ckind with
   | Syntax.Struct_segments [Syntax.Const_bytes "S"; Syntax.Const_fill (3, 17);
                             Syntax.Const_bytes "B'"]
     when frame.Syntax.cbytes = "" -> ()
   | _ -> failwith "the packed read must not materialize a compact fill");
  if Referee.constant_byte_extent header <> Some 4L ||
     Referee.constant_byte_extent frame <> Some 6L then
    failwith "materialized and compact structures must have exact native byte extents";
  let asm = Emit_asm.emit_asm m in
  if not (Util.contains asm "    lea rax, [rip + sa_const_HEADER]\n    movsx rax, word ptr [rax + 1]\n" &&
          Util.contains asm "    lea rax, [rip + sa_const_FRAME]\n    mov eax, dword ptr [rax + 2]\n" &&
          Util.contains asm "sa_const_FRAME:\n    .ascii \"S\"\n    .fill 3, 1, 17\n") then
    failwith "both bounded packed reads must use their declared offsets and widths"


let explicit_macro_rest () =
  let m = Flattener.parse_file "test/fixtures/explicit_macro_rest/main.sa" in
  ignore (Compile.verify m);
  let calls = Array.to_list m.Syntax.insts |> List.filter_map (fun i ->
    match i.Syntax.body with
    | Syntax.Call { dst; func; args } ->
        Some (dst, func, List.map (fun a -> a.Syntax.aval) args)
    | _ -> None)
  in
  match calls with
  | [(Some "pair_value", "decimal_pair", [Syntax.Imm 4L; Syntax.Imm 2L]);
     (Some "marker_value", "marker", [])] -> ()
  | _ -> failwith "the textual rest list did not preserve argument order or emptiness"

let macro_delimiter_comments () =
  let source header_note end_note =
    "[MACRO] TOTAL %out, %input" ^ header_note ^ {|
    subtotal = add %input, 2
    %out = mul subtotal, 3
    !subtotal
[END_MACRO]|} ^ end_note ^ {|
@main() -> i32:
entry:
    EXPAND TOTAL amount, 4
    return amount
|}
  in
  expect_same_asm
    (parse (source " // add fee, then scale" " // end of the subtotal recipe"))
    (parse (source "" ""))

let macro_module_call () =
  let m = parse {|[MACRO] ADJUST %out, %input
    base = add %input, 2
    %out = call @base(base)
    !base
[END_MACRO]
@base(value: i64) -> i64:
entry:
    return value
@main() -> i32:
entry:
    base = 5
    EXPAND ADJUST first, 4
    EXPAND ADJUST second, 9
    !first
    !second
    return 0
|} in
  let calls = Array.to_list m.Syntax.insts |> List.filter_map (fun i ->
    match i.Syntax.body with
    | Syntax.Call { dst = Some d; func; args = [{ aval = Syntax.Reg r; _ }] } ->
        Some (d, func, r)
    | _ -> None)
  in
  match calls with
  | [("first", "base", a); ("second", "base", b)]
      when a <> "base" && b <> "base" && a <> b -> ()
  | _ -> failwith "module calls must preserve the callee and use independent macro locals"

let repeat_constructed_scalar_names () =
  let source body = {|@quote_components() -> i64:
entry:
    scratch = add 2, 7
|} ^ body ^ {|    subtotal = add part0, part1
    components = add subtotal, part2
    total = add components, scratch
    return total
@main() -> i32:
entry:
    return 0
|} in
  let repeated = parse (source {|    [REP 3]
    scratch = add %i, 4
    part%i = add scratch, 1
    !scratch
    [END_REP]
|}) in
  let expanded =
    List.init 3 (fun i ->
      Printf.sprintf "    tmp%d = add %d, 4\n    part%d = add tmp%d, 1\n    !tmp%d\n" i i i i i)
    |> String.concat "" |> source |> parse
  in
  let parts = Array.to_list repeated.Syntax.insts |> List.filter_map (fun inst ->
    match inst.Syntax.body with
    | Syntax.Op { dst; a = Syntax.Reg local; _ } when String.starts_with ~prefix:"part" dst ->
        Some (dst, local)
    | _ -> None)
  in
  (match parts with
   | [("part0", a); ("part1", b); ("part2", c)]
     when List.for_all (fun n -> n <> "scratch") [a; b; c] &&
          List.length (List.sort_uniq String.compare [a; b; c]) = 3 -> ()
   | _ -> failwith "repetition must export constructed names but keep each scratch private");
  expect_same_asm repeated expanded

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
  let target =
    match List.find_opt (String.starts_with ~prefix:"jne ") lines with
    | Some line -> String.sub line 4 (String.length line - 4)
    | None -> failwith "the branch did not emit a conditional jump"
  in
  let definition = target ^ ":" in
  if not (String.ends_with ~suffix:"ret" target) ||
     List.length (List.filter (String.equal definition) lines) <> 1 then
    failwith "the branch must target one source label, not the function epilogue"

let scoped_source_labels () =
  let m = parse {|@rate_by_day() -> i64:
entry:
    jmp ready
ready:
    return 4
@rate_by() -> i64:
entry:
    jmp day_ready
day_ready:
    return 7
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let definitions = List.filter
    (fun line -> String.starts_with ~prefix:".L" line && String.ends_with ~suffix:":" line)
    lines
  in
  if List.length definitions <> List.length (List.sort_uniq String.compare definitions) then
    failwith "separate functions emitted the same assembler label"



let native_quoted_labels () =
  let m = Flattener.parse_file "test/fixtures/quoted_function_labels/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let tests = List.filter Syntax.is_test m.Syntax.sigs in
  if List.length tests <> 2 then failwith "expected two distinct quoted functions";
  List.iter
    (fun sig_ ->
       let label suffix = Printf.sprintf ".L.sa.test_tmp.%d.%s" sig_.Syntax.fid suffix in
       let check branch suffix =
         let target = label suffix in
         if List.length (List.filter (String.equal (target ^ ":")) lines) <> 1 ||
            not (List.mem (branch ^ " " ^ target) lines) then
           failwith "the branch and definition must agree on this declaration's temporary"
       in
       check "jns" "uitofp_ok.1";
       check "jmp" "uitofp_done.2")
    tests


let ordinary_fallthrough () =
  let m = parse {|@price(units: i64) -> i64:
entry:
    premium = sgt units, 0
    br premium -> add_premium, add_standard
add_premium:
    !premium
    subtotal = add units, 8
    jmp total
add_standard:
    !premium
    subtotal = add units, 4
total:
    amount = add subtotal, 1
    return amount
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec until_label name seen = function
    | label :: rest when String.starts_with ~prefix:".L" label &&
                         String.ends_with ~suffix:("." ^ name ^ ":") label ->
        (List.rev seen, String.sub label 0 (String.length label - 1), rest)
    | line :: rest -> until_label name (line :: seen) rest
    | [] -> failwith ("missing source label " ^ name)
  in
  let transfers = List.filter (fun line -> String.starts_with ~prefix:"j" line) in
  let _, _, after_entry = until_label "entry" [] lines in
  let entry, premium, after_premium = until_label "add_premium" [] after_entry in
  let first, standard, after_standard = until_label "add_standard" [] after_premium in
  let second, total, _ = until_label "total" [] after_standard in
  if transfers entry <> ["jne " ^ premium; "jmp " ^ standard] ||
     transfers first <> ["jmp " ^ total] || transfers second <> [] then
    failwith "explicit and fallthrough paths must reach the same scalar continuation"

let ordered_alias_signedness () =
  let m = parse {|@shift_values() -> i64:
entry:
    value = -8
    first = shr value, 1
    !value
    value = trunc 12 as u8
    second = shr value, 1
    !value
    combined = add first, second
    !first
    !second
    return combined
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec find_function = function
    | "sa_f_shift_values:" :: body -> collect [] body
    | _ :: rest -> find_function rest
    | [] -> failwith "missing shift function in assembly"
  and collect shifts = function
    | [] | "sa_f_main:" :: _ -> List.rev shifts
    | ("sar rax, cl" | "shr rax, cl" as shift) :: rest ->
        collect (shift :: shifts) rest
    | _ :: rest -> collect shifts rest
  in
  if find_function lines <> ["sar rax, cl"; "shr rax, cl"] then
    failwith "a later scalar definition changed the earlier alias operation"





let ordered_explicit_width () =
  let m = parse {|@values() -> i64:
entry:
    quantity = trunc -17 as i8
    first = zext quantity as u64
    first_half = lshr quantity, 1
    !quantity
    quantity = trunc 900 as u16
    second = zext quantity as u64
    second_half = lshr quantity, 1
    result = add first, second
    return result
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let masks = List.filter (String.starts_with ~prefix:"and rax, ") lines in
  if masks <> ["and rax, 255"; "and rax, 255"; "and rax, 255";
               "and rax, 65535"; "and rax, 65535"; "and rax, 65535"] then
    failwith "explicit zext and lshr must read the operand type at their own use"


let base64_bulk_quanta () =
  let m = Flattener.parse_file "test/fixtures/base64_bulk_quanta/main.sa" in
  ignore (Compile.verify m);
  let asm = Emit_asm.emit_asm m in
  if not (Util.contains asm "sa_b64dec_simd:\n" &&
          Util.contains asm ".Lsa_b64bulk_table:" &&
          not (Util.contains asm "stub for extern sa_b64dec_simd")) then
    failwith "the standard bulk decoder must emit its actual alphabet table"

let base64url_caller_buffer () =
  let m = Flattener.parse_file "test/fixtures/base64url_caller_buffer/main.sa" in
  ignore (Compile.verify m);
  let asm = Emit_asm.emit_asm m in
  if not (Util.contains asm "sa_base64url_encode:\n" &&
          Util.contains asm "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_" &&
          not (Util.contains asm "stub for extern sa_base64url_encode")) then
    failwith "the caller-buffer URL-safe encoder must not be stubbed"

let unicode_normalization () =
  let m = Flattener.parse_file "test/fixtures/unicode_normalization/main.sa" in
  ignore (Compile.verify m);
  let asm = Emit_asm.emit_asm m in
  if not (Util.contains asm "sa_unicode_normalize:\n" &&
          Util.contains asm ".Lsa_unorm_pairs:" &&
          not (Util.contains asm "stub for extern sa_unicode_normalize")) then
    failwith "the real normalizer and its tables must be emitted together";
  let ordinary = parse "@main() -> i32:\nentry:\n    return 0\n" in
  if Util.contains (Emit_asm.emit_asm ordinary) ".Lsa_unorm_entries:" then
    failwith "the normalization tables should be opt-in by the existing declaration"

let sign_extension_of_unsigned_input () =
  let m = Flattener.parse_file "test/fixtures/sign_extension_of_unsigned_input/main.sa" in
  ignore (Compile.verify m);
  if not (Util.contains (Emit_asm.emit_asm m)
          "    mov rcx, 56\n    shl rax, cl\n    sar rax, cl\n") then
    failwith "sext of a proved u8 must extend the source sign bit"

let comparison_after_integer_extension () =
  let m = parse {|@dispatch_delta(units: i64, mode: i64) -> i64:
entry:
    is_credit = eq mode, 1
    br is_credit -> signed_items, unsigned_items
signed_items:
    !is_credit
    signed_byte = trunc units as i8
    amount = sext signed_byte as i16
    below_zero = lt amount, 0
    br below_zero -> credit, regular
credit:
    !below_zero
    return -5
regular:
    !below_zero
    return 7
unsigned_items:
    !is_credit
    quantity_byte = trunc units as u8
    amount = zext quantity_byte as u16
    above_bulk = gt amount, 32
    br above_bulk -> bulk, single
bulk:
    !above_bulk
    return 22
single:
    !above_bulk
    return 11
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec find_function = function
    | "sa_f_dispatch_delta:" :: body -> collect [] body
    | _ :: rest -> find_function rest
    | [] -> failwith "missing adjustment function"
  and collect conditions = function
    | [] | "sa_f_main:" :: _ -> List.rev conditions
    | line :: rest when String.starts_with ~prefix:"set" line ->
        collect (line :: conditions) rest
    | _ :: rest -> collect conditions rest
  in
  if find_function lines <> ["sete al"; "setl al"; "seta al"] then
    failwith "each ordinary comparison must use the signedness of its own explicit widening"

let block_local_integer_width () =
  let m = parse {|@encode(flag: i64) -> u64:
entry:
    signed = eq flag, 1
    br signed -> credit, standard
credit:
    !signed
    quantity = trunc -17 as i8
    widened = zext quantity as u64
    half = lshr quantity, 1
    result = add widened, half
    return result
standard:
    !signed
    quantity = trunc 900 as u16
    widened = zext quantity as u64
    half = lshr quantity, 1
    result = add widened, half
    return result
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let is_local_label name line =
    String.starts_with ~prefix:".L" line && String.ends_with ~suffix:("." ^ name ^ ":") line
  in
  let rec masks_until name counts = function
    | line :: rest when is_local_label name line -> (List.rev counts, rest)
    | line :: rest when String.starts_with ~prefix:"and rax, " line ->
        masks_until name (line :: counts) rest
    | _ :: rest -> masks_until name counts rest
    | [] -> failwith ("missing basic block " ^ name)
  in
  let _, after_credit = masks_until "credit" [] lines in
  let credit, _ = masks_until "standard" [] after_credit in
  if credit <> ["and rax, 255"; "and rax, 255"; "and rax, 255"] ||
     List.length (List.filter (String.equal "and rax, 65535") lines) <> 3 then
    failwith "an explicit truncation in the other branch must not set this block's operand width"


let forward_join_integer_width () =
  let m = parse {|@subtotal(flag: i64) -> u64:
entry:
    credit = eq flag, 1
    br credit -> first, second
first:
    !credit
    amount = trunc -17 as i8
    jmp shared
second:
    !credit
    amount = trunc -9 as i8
    jmp shared
shared:
    zero_extended = zext amount as u64
    half = lshr amount, 1
    !amount
    amount = trunc 900 as u16
    normal = zext amount as u64
    adjusted = add zero_extended, half
    total = add adjusted, normal
    return total
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec find_join = function
    | label :: rest when String.starts_with ~prefix:".L" label &&
                         String.ends_with ~suffix:".shared:" label -> masks rest
    | _ :: rest -> find_join rest
    | [] -> failwith "missing explicit join"
  and masks = function
    | "sa_f_main:" :: _ | [] -> []
    | line :: rest when String.starts_with ~prefix:"and rax, " line -> line :: masks rest
    | _ :: rest -> masks rest
  in
  if find_join lines <> ["and rax, 255"; "and rax, 255"; "and rax, 65535"; "and rax, 65535"] then
    failwith "the common integer width must come from the two actual predecessors"


let three_forward_predecessors () =
  let m = Flattener.parse_file "test/fixtures/three_forward_predecessors/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec first_mask = function
    | [] -> None
    | line :: _ when String.starts_with ~prefix:"and rax, " line -> Some line
    | _ :: rest -> first_mask rest
  in
  let rec shared_block = function
    | [] -> None
    | label :: rest when String.ends_with ~suffix:".shared:" label -> first_mask rest
    | _ :: rest -> shared_block rest
  in
  if shared_block lines <> Some "and rax, 255" then
    failwith "the common value must keep its actual type on all three incoming jumps"

let copied_width_after_nested_join () =
  let m = parse {|@adjusted_total(units: i64, offer: i64) -> u64:
entry:
    present = sgt units, 0
    br present -> choose, empty
choose:
    !present
    preferred = eq offer, 1
    br preferred -> premium, standard
premium:
    !preferred
    adjustment = trunc -17 as i8
    jmp summarize
standard:
    !preferred
    adjustment = trunc -9 as i8
    jmp summarize
summarize:
    component = adjustment
    normalized = zext component as u64
    half = lshr component, 1
    !component
    component = trunc 900 as u16
    base = zext component as u64
    adjusted = add normalized, half
    total = add adjusted, base
    return total
empty:
    !present
    return 0
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let has_label name line =
    String.starts_with ~prefix:".L" line && String.ends_with ~suffix:("." ^ name ^ ":") line
  in
  let rec after_join = function
    | line :: rest when has_label "summarize" line -> masks rest
    | _ :: rest -> after_join rest
    | [] -> failwith "missing nested join"
  and masks = function
    | line :: _ when has_label "empty" line -> []
    | line :: rest when String.starts_with ~prefix:"and rax, " line -> line :: masks rest
    | _ :: rest -> masks rest
    | [] -> failwith "missing the independent empty path"
  in
  if after_join lines <> ["and rax, 255"; "and rax, 255"; "and rax, 65535"; "and rax, 65535"] then
    failwith "ordinary scalar assignment must retain the joined width until its redefinition"

let ordinary_counted_loop () =
  let m = parse {|@accumulate(limit: i64) -> i64:
entry:
    index = 0
    total = 0
    jmp head
head:
    more = slt index, limit
    br more -> step, done
step:
    !more
    index = add index, 1
    total = add total, index
    jmp head
done:
    !more
    return total
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec section name seen = function
    | label :: rest when String.starts_with ~prefix:".L" label &&
                         String.ends_with ~suffix:("." ^ name ^ ":") label ->
        (List.rev seen, String.sub label 0 (String.length label - 1), rest)
    | line :: rest -> section name (line :: seen) rest
    | [] -> failwith ("missing loop label " ^ name)
  in
  let _, head, after_head = section "head" [] lines in
  let condition, step, after_step = section "step" [] after_head in
  let updates, done_, _ = section "done" [] after_step in
  let transfers = List.filter (fun line -> String.starts_with ~prefix:"j" line) in
  if transfers condition <> ["jne " ^ step; "jmp " ^ done_] ||
     transfers updates <> ["jmp " ^ head] ||
     List.length (List.filter (String.equal "add rax, rcx") updates) <> 2 then
    failwith "counted loop must retain its two updates and explicit backedge"

let loop_local_word_total () =
  let m = Flattener.parse_file "test/fixtures/loop_local_word_total/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let has_label name line =
    String.starts_with ~prefix:".L" line && String.ends_with ~suffix:("." ^ name ^ ":") line
  in
  let rec section name = function
    | line :: rest when has_label name line -> rest
    | _ :: rest -> section name rest
    | [] -> failwith ("missing total block " ^ name)
  in
  let rec masks_until stop = function
    | [] -> []
    | line :: _ when stop line -> []
    | line :: rest when String.starts_with ~prefix:"and rax, " line ->
        line :: masks_until stop rest
    | _ :: rest -> masks_until stop rest
  in
  if masks_until (has_label "done") (section "row" lines) <> ["and rax, 65535"] ||
     masks_until (String.equal "sa_f_main:") (section "done" lines) <>
       ["and rax, 255"; "and rax, 255"] then
    failwith "the loop result is a word, while the reused exit binding is a byte"

let selected_scalar_width () =
  let m = parse {|@selected(flag: i64) -> i64:
entry:
    choose = eq flag, 1
    first = ctsel choose, 4, 7
    second = ctsel_mask choose, 8, 13
    half_first = lshr first, 1
    half_second = lshr second, 1
    result = add half_first, half_second
    return result
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec after_selected = function
    | "sa_f_selected:" :: rest -> before_main rest
    | _ :: rest -> after_selected rest
    | [] -> failwith "missing scalar selection assembly"
  and before_main = function
    | "sa_f_main:" :: _ | [] -> []
    | line :: rest -> line :: before_main rest
  in
  let body = after_selected lines in
  if List.length (List.filter (String.equal "shr rax, cl") body) <> 2
     || List.mem "and rax, 1" body then
    failwith "a full-width selected scalar was reduced to the condition width"


let word_arithmetic_width () =
  let m = parse {|@scaled() -> i64:
entry:
    units = trunc 20 as u8
    added = add units, 400
    reduced = sub units, -400
    multiplied = mul units, 21
    a = lshr added, 1
    b = lshr reduced, 1
    c = lshr multiplied, 1
    ab = add a, b
    total = add ab, c
    return total
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec inside = function
    | "sa_f_scaled:" :: rest -> before_main rest
    | _ :: rest -> inside rest
    | [] -> failwith "missing word arithmetic assembly"
  and before_main = function
    | "sa_f_main:" :: _ | [] -> []
    | line :: rest -> line :: before_main rest
  in
  let body = inside lines in
  if List.length (List.filter (String.equal "shr rax, cl") body) <> 3 ||
     List.filter (String.starts_with ~prefix:"and rax, ") body <> ["and rax, 255"] then
    failwith "only the explicit input truncation may mask the word result"


let word_bitwise_result () =
  let m = parse {|@shipping_flags() -> u64:
entry:
    low = trunc 6 as u8
    flags = or low, 256
    widened = zext flags as u64
    return widened
@byte_flags() -> u64:
entry:
    low = trunc 6 as u8
    flags = or low, 256 as u8
    widened = zext flags as u64
    return widened
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec after symbol = function
    | line :: rest when line = symbol -> rest
    | _ :: rest -> after symbol rest
    | [] -> failwith ("missing flag function " ^ symbol)
  in
  let rec masks until acc = function
    | line :: _ when line = until -> List.rev acc
    | "and rax, 255" :: rest -> masks until (255 :: acc) rest
    | _ :: rest -> masks until acc rest
    | [] -> failwith ("missing following function " ^ until)
  in
  if masks "sa_f_byte_flags:" [] (after "sa_f_shipping_flags:" lines) <> [255] ||
     masks "sa_f_main:" [] (after "sa_f_byte_flags:" lines) <> [255; 255; 255] then
    failwith "word flags must keep the added high bit; byte-qualified flags must stay narrow"

let in_range_local_fields () =
  let m = parse {|@main() -> i32:
entry:
    row = stack_alloc 8
    store row+0, -17 as i8
    store row+1, 201 as u8
    store row+2, 1200 as u16
    store row+4, -600 as i32
    r0 = load row+0 as i8
    r1 = load row+1 as u8
    r2 = load row+2 as u16
    r4 = load row+4 as i32
    !row
    good0 = eq r0, -17
    good1 = eq r1, 201
    good2 = eq r2, 1200
    good4 = eq r4, -600
    first = and good0, good1
    last = and good2, good4
    ok = and first, last
    br ok -> yes, no
yes:
    return 0
no:
    return 1
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let ordered = [
    "mov [rax], cl"; "mov [rax + 1], cl";
    "mov [rax + 2], cx"; "mov [rax + 4], ecx";
    "movsx rax, byte ptr [rax]"; "movzx rax, byte ptr [rax + 1]";
    "movzx rax, word ptr [rax + 2]"; "movsx rax, dword ptr [rax + 4]";
  ] in
  if List.filter (fun line -> List.mem line ordered) lines <> ordered then
    failwith "fixed-width local fields used the wrong offset, width, or extension"


let local_module_sidecars () =
  (* The fixture includes ordinary same-directory sidecars. Run this
     named case with the repository as the working directory. *)
  let m = Flattener.parse_file "test/fixtures/local_module/main.sa" in
  ignore (Compile.verify m);
  (match List.filter (fun fn -> fn.Syntax.fname = "price") m.Syntax.sigs with
   | [{ Syntax.fkind = Sa_types.Exported; return_ty = Sa_types.I64; _ }] -> ()
   | _ -> failwith "a matching sidecar and definition must form one local function");
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  if List.length (List.filter (String.equal "sa_f_price:") lines) <> 1 ||
     not (List.mem "call sa_f_price" lines) then
    failwith "the ordinary sidecar-backed function must be called in the same ASM module"


let conditional_layout_sidecar () =
  let m = Flattener.parse_file "test/fixtures/conditional_layout_sidecar/main.sa" in
  ignore (Compile.verify m);
  let relevant = Array.to_list m.Syntax.insts |> List.filter_map (fun i ->
    match i.Syntax.body with
    | Syntax.Alloc { stack = true; size = Syntax.Imm n; _ } -> Some ("size", n)
    | Syntax.Store { offset; _ } -> Some ("store", offset)
    | Syntax.Load { offset; _ } -> Some ("load", offset)
    | Syntax.Op { op = Syntax.Op_eq; b = Some (Syntax.Imm n); _ } -> Some ("expect", n)
    | _ -> None)
  in
  if relevant <> ["size", 16L; "store", 0L; "store", 8L;
                  "load", 0L; "load", 8L; "expect", 34L] then
    failwith "only the chosen layout may define size, offsets, and dependent constants"

let native_target_local_import () =
  let source imports =
    let main = {|@main() -> i32:
entry:
    price = call @shared_quote(QUOTE_ITEMS)
    ok = eq price, 43
    !price
    br ok -> pass, mismatch
pass:
    return 0
mismatch:
    return 1
|} in
    let m = Flattener.parse_string ~filename:"examples/shared-quote/target_selection.sa"
        (imports ^ main) in
    ignore (Compile.verify m);
    m
  in
  let selected = source {|// @target-begin
// @target wasm32
@import "parts/quote"
#def QUOTE_ITEMS = 2
// @target native
@import "./parts/quote.sa"
@import "parts/quote"
#def QUOTE_ITEMS = 4
// @target-end
|} in
  let plain = source {|@import "parts/quote"
#def QUOTE_ITEMS = 4
|} in
  if List.length (List.filter (fun fn -> fn.Syntax.fname = "shared_quote") selected.Syntax.sigs) <> 1 then
    failwith "only the active native imports should participate in local deduplication";
  expect_same_asm selected plain


let module_header_comments () =
  let source interface_comment body_comment =
    "@export invoice_price(units: i64, factor: i64) -> i64" ^ interface_comment ^
    "\n@export local_fee(units: i64) -> i64\n" ^
    "@export invoice_price(count: i64, multiplier: i64) -> i64:" ^ body_comment ^ {|
entry:
    subtotal = call @local_fee(count)
    total = mul subtotal, multiplier
    return total
@export local_fee(quantity: i64) -> i64:
entry:
    subtotal = add quantity, 3
    return subtotal
@main() -> i32:
entry:
    order = call @invoice_price(8, 5)
    fee = call @local_fee(4)
    !order
    !fee
    return 0
|}
  in
  let noted = parse (source " // public order: units, factor" " // compute a normal order") in
  let params name =
    List.filter_map (fun fn ->
      if fn.Syntax.fname = name then
        Some (fn.Syntax.fkind, List.map (fun p -> p.Syntax.pname) fn.Syntax.params)
      else None) noted.Syntax.sigs
  in
  if params "invoice_price" <> [(Sa_types.Exported, ["count"; "multiplier"])] ||
     params "local_fee" <> [(Sa_types.Exported, ["quantity"])] then
    failwith "commented declarations must pair with the real bodies and their formals";
  expect_same_asm noted (parse (source "" ""))

let caller_integer_across_two_calls () =
  let m = parse {|@service_fee(units: i64) -> i64:
entry:
    subtotal = add units, 5
    return subtotal
@packing_cost(boxes: i64) -> i64:
entry:
    subtotal = mul boxes, 3
    return subtotal
@main() -> i32:
entry:
    subtotal = add 31, 49
    fee = call @service_fee(7)
    packing = call @packing_cost(3)
    subtotal_ok = eq subtotal, 80
    fee_ok = eq fee, 12
    packing_ok = eq packing, 9
    retained_ok = and subtotal_ok, fee_ok
    ok = and retained_ok, packing_ok
    !fee
    !packing
    br ok -> pass, mismatch
pass:
    return 0
mismatch:
    return 1
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec after mark = function
    | line :: rest when line = mark -> rest
    | _ :: rest -> after mark rest
    | [] -> failwith ("missing caller instruction " ^ mark)
  in
  let slot_after mark lines =
    match after mark lines with
    | line :: rest ->
        (match String.split_on_char ',' line with
         | [lhs; " rax"] when String.starts_with ~prefix:"mov [rbp-" lhs ->
             (String.sub lhs 4 (String.length lhs - 4), rest)
         | _ -> failwith ("missing frame store after " ^ mark))
    | [] -> failwith ("missing frame store after " ^ mark)
  in
  let subtotal, rest = slot_after "add rax, rcx" (after "sa_f_main:" lines) in
  let fee, rest = slot_after "call sa_f_service_fee" rest in
  let packing, rest = slot_after "call sa_f_packing_cost" rest in
  let slots = [subtotal; fee; packing] in
  if List.length (List.sort_uniq String.compare slots) <> 3 ||
     not (List.for_all (fun slot -> List.mem ("mov rax, " ^ slot) rest) slots) then
    failwith "the caller must retain and read three independent integer frame slots"



let integer_width_across_scalar_leaves () =
  let m = parse {|@service_fee(units: i64) -> i64:
entry:
    result = add units, 5
    return result
@packing_cost(boxes: i64) -> i64:
entry:
    result = mul boxes, 3
    return result
@main() -> i32:
entry:
    kept = trunc -17 as i8
    result = trunc -6 as i8
    result = call @service_fee(895)
    packing = call @packing_cost(3)
    widened = zext kept as u64
    half = lshr kept, 1
    returned = zext result as u64
    !kept
    kept = trunc 900 as u16
    later = zext kept as u64
    !result
    !packing
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec after_calls = function
    | "call sa_f_packing_cost" :: rest -> rest
    | _ :: rest -> after_calls rest
    | [] -> failwith "missing the second scalar leaf call"
  in
  let masks = List.filter (String.starts_with ~prefix:"and rax, ") (after_calls lines) in
  if masks <> ["and rax, 255"; "and rax, 255"; "and rax, 65535"; "and rax, 65535"] then
    failwith "leaf calls must keep the untouched width, but clear the overwritten destination"


let branch_call_result_width () =
  let m = parse {|@line_adjustment(mode: i64) -> i8:
entry:
    credit = eq mode, 1
    br credit -> refund, regular
refund:
    !credit
    adjustment = trunc -17 as i8
    return adjustment
regular:
    !credit
    adjustment = trunc 25 as i8
    return adjustment
@line_count(input: i64) -> u16:
entry:
    quantity = trunc input as u16
    return quantity
@classify_line(mode: i64, boxes: i64) -> i64:
entry:
    value = call @line_adjustment(mode)
    below = lt value, 0
    br below -> refund, charge
refund:
    !below
    return -50
charge:
    !below
    !value
    value = call @line_count(boxes)
    above = gt value, 40
    br above -> bulk, single
bulk:
    !above
    return 12
single:
    !above
    return 7
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec find_function = function
    | "sa_f_classify_line:" :: body -> collect [] body
    | _ :: rest -> find_function rest
    | [] -> failwith "missing settlement classifier"
  and collect seen = function
    | [] | "sa_f_main:" :: _ -> List.rev seen
    | line :: rest when String.starts_with ~prefix:"call " line ||
                        String.starts_with ~prefix:"set" line ->
        collect (line :: seen) rest
    | _ :: rest -> collect seen rest
  in
  if find_function lines <>
     ["call sa_f_line_adjustment"; "setl al"; "call sa_f_line_count"; "seta al"] then
    failwith "a local comparison must use the declared type of the call that wrote its operand"

let local_stack_after_fallible () =
  let m = Flattener.parse_file "test/fixtures/local_stack_after_fallible/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let rec locate = function
    | "sa_f_restocked_total:" :: rest -> count [] rest
    | _ :: rest -> locate rest
    | [] -> []
  and count seen = function
    | [] | "sa_f_main:" :: _ -> List.rev seen
    | ("mov rax, [rax]" | "mov rax, [rax + 8]" as line) :: rest ->
        count (line :: seen) rest
    | _ :: rest -> count seen rest
  in
  if not (List.mem "call sa_f_unit_price" lines) ||
     locate lines <> ["mov rax, [rax]"; "mov rax, [rax + 8]"] then
    failwith "a fresh stack binding must read its actual two fields"


let fallible_local_scalar_payload () =
  let m = parse {|@discount_delta() -> i8!:
entry:
    delta = trunc -17 as i8
    return delta
@shipping_weight() -> u16!:
entry:
    grams = trunc 900 as u16
    return grams
@local_quote(mode: i64) -> i64!:
entry:
    discount = eq mode, 1
    br discount -> discounted, shipped
discounted:
    !discount
    response = call @discount_delta()
    payload = ? response
    !response
    reduces_price = lt payload, 0
    !payload
    br reduces_price -> credit, ordinary
credit:
    return 31
ordinary:
    return 48
shipped:
    !discount
    response = call @shipping_weight()
    payload = ? response
    !response
    plus_box = add payload, 20
    !payload
    return plus_box
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  if not (List.mem "call sa_f_discount_delta" lines &&
          List.mem "call sa_f_shipping_weight" lines &&
          List.mem "setl al" lines) || List.mem "setb al" lines then
    failwith "the successful signed payload must retain its own local comparison type"

let mixed_stack_formal_width () =
  let m = Flattener.parse_file "test/fixtures/mixed_stack_formal_width/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let label name line =
    String.starts_with ~prefix:".L" line && String.ends_with ~suffix:("." ^ name ^ ":") line
  in
  let rec formals = function
    | "mov rax, [rbp + 16]" :: "mov [rbp-56], rax" ::
      "mov rax, [rbp + 24]" :: "mov [rbp-64], rax" :: entry ::
      "mov rax, [rbp-56]" :: "and rax, 255" :: _
      when label "entry" entry -> true
    | _ :: rest -> formals rest
    | [] -> false
  in
  let rec local = function
    | start :: "mov rax, 900" :: "and rax, 65535" :: "mov [rbp-56], rax" ::
      "mov rax, [rbp-56]" :: "and rax, 65535" :: _
      when label "shipment" start -> true
    | _ :: rest -> local rest
    | [] -> false
  in
  if not (formals lines && local lines) then
    failwith "the incoming byte and the later word in that slot must stay distinct"

let local_f64_call_result () =
  let m = parse {|@portion(price: f64, count: i64) -> f64:
entry:
    units = sitofp count as f64
    total = fmul price, units
    eighth = fmul total, 0.125
    return eighth
@main() -> i32:
entry:
    offset = fadd 0.25, 0.5
    eighth = call @portion(37.5, 4)
    adjusted = fadd eighth, offset
    eighth_ok = fcmp_eq eighth, 18.75
    adjusted_ok = fcmp_eq adjusted, 19.5
    ok = and eighth_ok, adjusted_ok
    !eighth
    br ok -> pass, mismatch
pass:
    return 0
mismatch:
    return 1
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec after mark = function
    | line :: rest when line = mark -> rest
    | _ :: rest -> after mark rest
    | [] -> failwith ("missing native call marker " ^ mark)
  in
  let rec f64_return = function
    | "sa_f_main:" :: _ | [] -> false
    | "movq xmm0, rax" :: jump :: _ when String.starts_with ~prefix:"jmp .L.sa.ret." jump -> true
    | _ :: rest -> f64_return rest
  in
  if not (f64_return (after "sa_f_portion:" lines)) then
    failwith "a local f64 return must place its result in xmm0";
  match after "call sa_f_portion" (after "sa_f_main:" lines) with
  | "movq rax, xmm0" :: _ -> ()
  | _ -> failwith "the local caller must take the f64 result from xmm0"

let local_call_definition_argument () =
  let source name =
    "#def " ^ name ^ {| = (2 + 3) * 4
#def adjustment = -(3 + (2 * 2))
@quote(unit_price: i64, delta: i64) -> i64:
entry:
    subtotal = mul unit_price, 3
    total = add subtotal, delta
    return total
@main() -> i32:
entry:
    amount = call @quote(|} ^ name ^ {|, adjustment as i64)
    !amount
    return 0
|}
  in
  let same_name = parse (source "quote") in
  let calls = Array.to_list same_name.Syntax.insts |> List.filter_map (fun inst ->
    match inst.Syntax.body with
    | Syntax.Call { func; args; _ } ->
        Some (func, List.map (fun a -> a.Syntax.acap, a.Syntax.aval) args)
    | _ -> None)
  in
  (match calls with
   | [("quote", [(Sa_types.By_value, Syntax.Imm 20L);
                 (Sa_types.By_value, Syntax.Imm n)])] when n = -7L -> ()
   | _ -> failwith "the explicit callee must retain its name, and both arguments their values");
  expect_same_asm same_name (parse (source "base_price"))

let unsigned_to_f64_rounds_once () =
  let m = parse {|@as_counter_value(units: u64) -> f64:
entry:
    value = uitofp units as f64
    return value
@main() -> i32:
entry:
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec rounded = function
    | "mov rcx, rax" :: "and ecx, 1" :: "shr rax, 1" :: "or rax, rcx" ::
      "cvtsi2sd xmm0, rax" :: "addsd xmm0, xmm0" :: _ -> true
    | "sa_f_main:" :: _ | [] -> false
    | _ :: rest -> rounded rest
  in
  if not (rounded lines) then
    failwith "unsigned f64 conversion must preserve the sticky bit and round only once"

let signed_to_f32_rounds_at_conversion () =
  let m = Flattener.parse_file "test/fixtures/signed_to_f32_rounds_at_conversion/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec single_then_widen = function
    | "cvtsi2ss xmm0, rax" :: "cvtss2sd xmm0, xmm0" :: "movq rax, xmm0" :: _ -> true
    | _ :: rest -> single_then_widen rest
    | [] -> false
  in
  let double_conversions = List.filter (String.equal "cvtsi2sd xmm0, rax") lines in
  if not (single_then_widen lines) || List.length double_conversions <> 1 then
    failwith "signed f32 must round directly, while f64 keeps the direct double conversion"

let native_checked_i64 () =
  let m = Flattener.parse_file "test/fixtures/native_checked_i64/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec begins prefix all =
    match prefix, all with
    | [], _ -> true
    | x :: xs, y :: ys when x = y -> begins xs ys
    | _ -> false
  in
  let rec has prefix all =
    begins prefix all ||
    match all with [] -> false | _ :: rest -> has prefix rest
  in
  let trap = ".Lsa_checked_i64_overflow" in
  List.iter (fun (name, op) ->
    let public = "sa_num_" ^ name ^ "_checked" in
    let sig_ = Syntax.find_sig m public in
    let direct = Emit_asm.direct_callable_label public sig_ in
    if direct = public || Emit_asm.callable_label public sig_ <> public ||
       not (List.mem ("call " ^ direct) lines) ||
       not (has [direct ^ ":"; "mov rax, rdi"; op ^ " rax, rsi"; "jo " ^ trap; "ret"] lines)
    then failwith "the typed direct signed operation must check OF before returning")
    ["add", "add"; "sub", "sub"; "mul", "imul"];
  (* Static proof only: the fixture contains no operands that overflow. *)
  if not (has [trap ^ ":"; "mov rax, 9001"; "add rax, 128"; "mov edi, eax";
               "mov eax, 60"; "syscall"; "ud2"] lines)
  then failwith "checked arithmetic must use the published panic code"

let native_fmt_uppercase_hex () =
  let m = Flattener.parse_file "test/fixtures/native_fmt_uppercase_hex/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec divides_in_hex = function
    | "mov rcx, rsi" :: "cmp rcx, 17" :: "jne .Lfmt_core_base_default" ::
      "mov ecx, 16" :: ".Lfmt_core_base_default:" :: _ -> true
    | _ :: rest -> divides_in_hex rest
    | [] -> false
  in
  let rec chooses_case = function
    | "cmp rsi, 17" :: "jne .Lfmt_core_lower" :: "add dl, 55" ::
      "jmp .Lfmt_core_store" :: ".Lfmt_core_lower:" :: "add dl, 87" :: _ -> true
    | _ :: rest -> chooses_case rest
    | [] -> false
  in
  if not (divides_in_hex lines && chooses_case lines) then
    failwith "the documented selector must select both radix 16 and upper-case letters"

let native_multipart_growing_records () =
  let m = Flattener.parse_file "test/fixtures/native_multipart_growing_records/main.sa" in
  ignore (Compile.verify m);
  let asm = Emit_asm.emit_asm m in
  if not (Util.contains asm "    call .Lmp_record_append\n    test rax, rax\n    jz .Lmp_parse_fail5\n") ||
     not (Util.contains asm "    call .Lmp_record_at\n    test rax, rax\n    jz .Lmp_pb_notfound\n") ||
     not (Util.contains asm "    call .Lmp_record_at\n    test rax, rax\n    jz .Lmp_pt_notfound_sa_std_multipart_part_name\n") ||
     not (Util.contains asm "    call .Lmp_release_parsed\n    mov eax, r12d\n") ||
     not (Util.contains asm "sa_std_multipart_free:\n    jmp .Lmp_release_parsed\n") then
    failwith "parsed multipart records must share checked lookup, append, and release paths"

let native_multipart_parse_admission () =
  let m = Flattener.parse_file "test/fixtures/native_multipart_admission/main.sa" in
  ignore (Compile.verify m);
  let asm = Emit_asm.emit_asm m in
  let guard =
    "    mov qword ptr [rsp+464], 0\n" ^
    "    test r8, r8\n    jz .Lmp_parse_fail1\n" ^
    "    mov qword ptr [r8], 0\n" ^
    "    cmp rsi, 536870912\n    ja .Lmp_parse_fail1\n" ^
    "    test rdi, rdi\n    jz .Lmp_parse_fail1\n" ^
    "    test rdx, rdx\n    jz .Lmp_parse_fail1\n" ^
    "    mov [rsp], rdi\n"
  in
  if not (Util.contains asm guard) ||
     not (Util.contains asm "    call sa_std_multipart_parse\n") ||
     not (Util.contains asm ".Lmp_parse_fail1:\n    mov eax, 1\n") then
    failwith "the multipart parser must enforce its published input contract before touching the input"

let native_math_hypot () =
  let m = Flattener.parse_file "test/fixtures/native_math_hypot/main.sa" in
  ignore (Compile.verify m);
  let symbol = "sa_math_hypot" in
  let sig_ = Syntax.find_sig m symbol in
  let direct = Emit_asm.direct_callable_label symbol sig_ in
  if direct = symbol || Emit_asm.callable_label symbol sig_ <> symbol then
    failwith "the float-returning helper is available only to checked direct calls";
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec checked_calls = function
    | label :: "movq rax, xmm0" :: rest when label = "call " ^ direct ->
        1 + checked_calls rest
    | _ :: rest -> checked_calls rest
    | [] -> 0
  in
  let rec body = function
    | "fld qword ptr [rsp]" :: "fmul st(0), st(0)" ::
      "fld qword ptr [rsp+8]" :: "fmul st(0), st(0)" :: "faddp st(1), st(0)" ::
      "fsqrt" :: "fstp qword ptr [rsp]" :: "movsd xmm0, qword ptr [rsp]" :: _ -> true
    | _ :: rest -> body rest
    | [] -> false
  in
  if checked_calls lines <> 4 || not (body lines) then
    failwith "native hypot must keep both squares and the square root extended until the binary64 return"


let native_math_circular_inverse () =
  let m = Flattener.parse_file "test/fixtures/native_math_circular_inverse/main.sa" in
  ignore (Compile.verify m);
  let asm = Emit_asm.emit_asm m in
  let direct name =
    let sig_ = Syntax.find_sig m name in
    let target = Emit_asm.direct_callable_label name sig_ in
    if target = name || Emit_asm.callable_label name sig_ <> name ||
       not (Util.contains asm ("call " ^ target ^ "\n    movq rax, xmm0\n")) then
      failwith "circular inverse must use the existing direct binary64 ABI";
    target
  in
  let asin = direct "sa_math_asin" in
  let acos = direct "sa_math_acos" in
  let sqrt_count =
    String.split_on_char '\n' asm |> List.filter (fun line -> String.trim line = "fsqrt")
    |> List.length
  in
  if asin = acos || sqrt_count <> 1 ||
     not (Util.contains asm "    fxch st(1)\n.Lsa_math_circular_angle:\n    fpatan\n") then
    failwith "asin and acos must share the complement but choose their own quadrant"

let native_math_log () =
  let m = Flattener.parse_file "test/fixtures/native_math_log/main.sa" in
  ignore (Compile.verify m);
  let name = "sa_math_log" in
  let sig_ = Syntax.find_sig m name in
  let target = Emit_asm.direct_callable_label name sig_ in
  let asm = Emit_asm.emit_asm m in
  if target = name || Emit_asm.callable_label name sig_ <> name ||
     not (Util.contains asm ("call " ^ target ^ "\n    movq rax, xmm0\n")) ||
     not (Util.contains asm "    fldln2\n    fld qword ptr [rsp]\n    fyl2x\n    fstp qword ptr [rsp]\n") then
    failwith "natural log must use the shared direct binary64 ABI and ln(2) scale"

let native_math_hyperbolic_pair () =
  let m = Flattener.parse_file "test/fixtures/native_math_hyperbolic_pair/main.sa" in
  ignore (Compile.verify m);
  let asm = Emit_asm.emit_asm m in
  let direct name =
    let sig_ = Syntax.find_sig m name in
    let target = Emit_asm.direct_callable_label name sig_ in
    if target = name || Emit_asm.callable_label name sig_ <> name ||
       not (Util.contains asm ("call " ^ target ^ "\n    movq rax, xmm0\n")) then
      failwith "hyperbolic helpers must use the checked direct binary64 ABI";
    target
  in
  let sinh = direct "sa_math_sinh" in
  let cosh = direct "sa_math_cosh" in
  if sinh = cosh || Syntax.find_sig m "sa_math_expm1" <> None ||
     Util.contains asm ("call " ^ Emit_asm.native_expm1_label) ||
     not (Util.contains asm "    f2xm1\n    cmp dword ptr [rsp+8], 0\n    je .Lsa_hyperbolic_ratio\n") ||
     not (Util.contains asm ".Lsa_hyperbolic_ratio:\n    fld st(0)\n    fld1\n    fadd st(0), st(1)\n    fdivp st(1), st(0)\n") ||
     not (Util.contains asm ".Lsa_expm1_ln2_hi:\n    .quad 0x3fe62e42fee00000\n") then
    failwith "sinh/cosh must share an extended result, without calling a binary64 expm1"

let native_math_tanh () =
  let m = Flattener.parse_file "test/fixtures/native_math_tanh/main.sa" in
  ignore (Compile.verify m);
  let name = "sa_math_tanh" in
  let sig_ = Syntax.find_sig m name in
  let target = Emit_asm.direct_callable_label name sig_ in
  let asm = Emit_asm.emit_asm m in
  if Syntax.find_sig m "sa_math_expm1" <> None || target = name ||
     Emit_asm.callable_label name sig_ <> name ||
     not (Util.contains asm ("call " ^ target ^ "\n    movq rax, xmm0\n")) ||
     not (Util.contains asm (Emit_asm.native_expm1_label ^ ":\n")) ||
     not (Util.contains asm
            ("    call " ^ Emit_asm.native_expm1_label ^
             "\n    movsd qword ptr [rsp+8], xmm0\n")) ||
     not (Util.contains asm "    fadd st(0), st(1)\n    fdivp st(1), st(0)\n    fstp qword ptr [rsp+8]\n") then
    failwith "tanh must use the private expm1 and form the ratio before rounding"

let native_math_exp () =
  let m = Flattener.parse_file "test/fixtures/native_math_exp/main.sa" in
  ignore (Compile.verify m);
  let name = "sa_math_exp" in
  let sig_ = Syntax.find_sig m name in
  let target = Emit_asm.direct_callable_label name sig_ in
  let asm = Emit_asm.emit_asm m in
  if target = name || Emit_asm.callable_label name sig_ <> name ||
     Syntax.find_sig m "sa_math_expm1" <> None ||
     Util.contains asm ("call " ^ Emit_asm.native_expm1_label) ||
     not (Util.contains asm ("call " ^ target ^ "\n    movq rax, xmm0\n")) ||
     not (Util.contains asm
            "    f2xm1\n    fld1\n    faddp st(1), st(0)\n    fild dword ptr [rsp+8]\n    fxch st(1)\n    fscale\n    fstp st(1)\n") then
    failwith "exp must form the reduced exponential before scaling and narrowing"

let native_math_expm1 () =
  let m = Flattener.parse_file "test/fixtures/native_math_expm1/main.sa" in
  ignore (Compile.verify m);
  let name = "sa_math_expm1" in
  let sig_ = Syntax.find_sig m name in
  let target = Emit_asm.direct_callable_label name sig_ in
  let asm = Emit_asm.emit_asm m in
  if target = name || Emit_asm.callable_label name sig_ <> name ||
     not (Util.contains asm ("call " ^ target ^ "\n    movq rax, xmm0\n")) ||
     not (Util.contains asm "    fmul qword ptr [rip + .Lsa_expm1_ln2_hi]\n    fsubp st(1), st(0)\n") ||
     not (Util.contains asm "    fmul qword ptr [rip + .Lsa_expm1_ln2_lo]\n    fsubp st(1), st(0)\n") ||
     not (Util.contains asm "    f2xm1\n    cmp dword ptr [rsp+8], 0\n    je .Lsa_expm1_store\n") ||
     not (Util.contains asm "    fscale\n    fstp st(1)\n    fmul st(1), st(0)\n") then
    failwith "expm1 must preserve the small remainder and reconstruct the reduced result"

let native_math_log1p () =
  let m = Flattener.parse_file "test/fixtures/native_math_log1p/main.sa" in
  ignore (Compile.verify m);
  let name = "sa_math_log1p" in
  let sig_ = Syntax.find_sig m name in
  let target = Emit_asm.direct_callable_label name sig_ in
  let sum = target ^ "_sum" and store = target ^ "_store" in
  let asm = Emit_asm.emit_asm m in
  if target = name || Emit_asm.callable_label name sig_ <> name ||
     not (Util.contains asm ("call " ^ target ^ "\n    movq rax, xmm0\n")) ||
     not (Util.contains asm
            ("    btr rax, 63\n    mov rcx, 0x3fd0000000000000\n    cmp rax, rcx\n    ja " ^
             sum ^ "\n    fld qword ptr [rsp]\n    fyl2xp1\n    jmp " ^ store ^ "\n" ^
             sum ^ ":\n    fld1\n    fadd qword ptr [rsp]\n    fyl2x\n" ^
             store ^ ":\n    fstp qword ptr [rsp]\n")) then
    failwith "log1p must use FYL2XP1 only in its defined range and otherwise log 1+x in extended precision"

let native_math_log10 () =
  let m = Flattener.parse_file "test/fixtures/native_math_log10/main.sa" in
  ignore (Compile.verify m);
  let symbol = "sa_math_log10" in
  let sig_ = Syntax.find_sig m symbol in
  let direct = Emit_asm.direct_callable_label symbol sig_ in
  let asm = Emit_asm.emit_asm m in
  if direct = symbol || Emit_asm.callable_label symbol sig_ <> symbol ||
     not (Util.contains asm ("call " ^ direct ^ "\n    movq rax, xmm0\n")) ||
     not (Util.contains asm "    fldlg2\n    fld qword ptr [rsp]\n    fyl2x\n    fstp qword ptr [rsp]\n") then
    failwith "base-ten log must use the shared direct binary64 ABI and log10(2) scale"

let native_math_log2 () =
  let m = Flattener.parse_file "test/fixtures/native_math_log2/main.sa" in
  ignore (Compile.verify m);
  let symbol = "sa_math_log2" in
  let sig_ = Syntax.find_sig m symbol in
  let direct = Emit_asm.direct_callable_label symbol sig_ in
  let asm = Emit_asm.emit_asm m in
  if direct = symbol || Emit_asm.callable_label symbol sig_ <> symbol ||
     not (Util.contains asm ("call " ^ direct ^ "\n    movq rax, xmm0\n")) ||
     not (Util.contains asm "    fld1\n    fld qword ptr [rsp]\n    fyl2x\n    fstp qword ptr [rsp]\n") then
    failwith "base-two log must consume its actual direct argument and return binary64"

let native_math_atan () =
  let m = Flattener.parse_file "test/fixtures/native_math_atan/main.sa" in
  ignore (Compile.verify m);
  let name = "sa_math_atan" in
  let sig_ = Syntax.find_sig m name in
  let target = Emit_asm.direct_callable_label name sig_ in
  let asm = Emit_asm.emit_asm m in
  if Syntax.find_sig m "sa_math_atan2" <> None || target = name ||
     Emit_asm.callable_label name sig_ <> name ||
     not (Util.contains asm ("call " ^ target ^ "\n    movq rax, xmm0\n")) ||
     not (Util.contains asm
            ("    mov rsi, 0x3ff0000000000000\n    jmp " ^
             Emit_asm.native_atan2_label ^ "\n" ^ Emit_asm.native_atan2_label ^ ":\n")) then
    failwith "unary atan must use atan2(x, +1) via the private binary64 helper";
  if Util.contains asm "    movq [rsp], rdi\n" then
    failwith "the public unary math fallback must use the standard Intel integer spill"

let native_math_atan2 () =
  let m = Flattener.parse_file "test/fixtures/native_math_atan2/main.sa" in
  ignore (Compile.verify m);
  let symbol = "sa_math_atan2" in
  let sig_ = Syntax.find_sig m symbol in
  let direct = Emit_asm.direct_callable_label symbol sig_ in
  if direct = symbol || Emit_asm.callable_label symbol sig_ <> symbol then
    failwith "native atan2 is a direct call only, not a new function-address ABI";
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec direct_call = function
    | call :: "movq rax, xmm0" :: _ when call = "call " ^ direct -> true
    | _ :: rest -> direct_call rest
    | [] -> false
  in
  let rec ordered_xy = function
    | label :: "sub rsp, 16" :: "mov [rsp], rdi" :: "mov [rsp+8], rsi" ::
      "fld qword ptr [rsp]" :: "fld qword ptr [rsp+8]" :: "fpatan" ::
      "fstp qword ptr [rsp]" :: "movsd xmm0, qword ptr [rsp]" ::
      "add rsp, 16" :: "ret" :: _ when label = direct ^ ":" -> true
    | _ :: rest -> ordered_xy rest
    | [] -> false
  in
  if not (direct_call lines && ordered_xy lines) then
    failwith "atan2 must keep y/x order and use the existing binary64 return";
  if List.mem "movq [rsp], rdi" lines || List.mem "movq [rsp+8], rsi" lines then
    failwith "the public binary math fallback must use standard Intel integer spills"

let native_positive_power_fraction () =
  let m = parse {|@extern sa_math_pow(base: f64, exponent: f64) -> f64
@main() -> i32:
entry:
    scaled = call @sa_math_pow(16.0, 0.5)
    !scaled
    return 0
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec scaling = function
    | "fld qword ptr [rsp+8]" :: "fld qword ptr [rsp]" :: "fyl2x" ::
      "fld st(0)" :: "frndint" :: "fxch st(1)" :: "fsub st(0), st(1)" ::
      "f2xm1" :: "fld1" :: "faddp" :: "fscale" :: "fstp st(1)" :: _ -> true
    | ".Lsa_pow_legacy:" :: _ | [] -> false
    | _ :: rest -> scaling rest
  in
  if not (List.mem "call sa_math_pow" lines && scaling lines) then
    failwith "native power must separate the fraction from its integer scaling"

let native_signed_power () =
  let m = parse {|@extern sa_math_pow(base: f64, exponent: f64) -> f64
@main() -> i32:
entry:
    odd = call @sa_math_pow(-3.0, 3.0)
    even = call @sa_math_pow(-3.0, 4.0)
    inverse = call @sa_math_pow(-2.0, -3.0)
    unit = call @sa_math_pow(-3.0, 0.0)
    a = fcmp_eq odd, -27.0
    b = fcmp_eq even, 81.0
    c = fcmp_eq inverse, -0.125
    d = fcmp_eq unit, 1.0
    ab = and a, b
    cd = and c, d
    ok = and ab, cd
    status = sub 1, ok
    return status
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec has_magnitude = function
    | "mov [rsp], rax" :: "mov [rsp+8], rsi" ::
      "fld qword ptr [rsp+8]" :: "fld qword ptr [rsp]" :: "fyl2x" :: _ -> true
    | _ :: rest -> has_magnitude rest
    | [] -> false
  in
  if List.length (List.filter (String.equal "call sa_math_pow") lines) <> 4 ||
     not (has_magnitude lines) ||
     not (List.for_all (fun line -> List.mem line lines)
       ["btr rax, 63"; "bts rdx, 52"; "shl r10, 63"; "or rax, r10"]) then
    failwith "native signed powers must scale the magnitude and restore only the odd sign"

let native_f32_return_boundary () =
  let m = Flattener.parse_file "test/fixtures/native_f32_return_boundary/main.sa" in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let widened = ["cvtsd2ss xmm0, xmm0"; "cvtss2sd xmm0, xmm0"] in
  let body name =
    let rec seek = function
      | h :: rest when h = "sa_f_" ^ name ^ ":" ->
          let rec collect acc = function
            | [] | "ret" :: _ -> List.rev acc
            | v :: next -> collect (v :: acc) next
          in
          collect [] rest
      | _ :: rest -> seek rest
      | [] -> failwith ("missing fixture body: " ^ name)
    in
    seek lines
  in
  let rec includes pattern body =
    let rec prefix a b = match a, b with
      | [], _ -> true
      | x :: xs, y :: ys -> x = y && prefix xs ys
      | _, [] -> false
    in
    match body with
    | [] -> false
    | _ :: rest -> prefix pattern body || includes pattern rest
  in
  if not (includes ("movq xmm0, rax" :: widened) (body "plain32")) ||
     not (includes (["movq xmm0, rdx"] @ widened @ ["movq rdx, xmm0"; "xor eax, eax"])
       (body "checked32")) || includes widened (body "wide64") then
    failwith "f32 success returns must round within their existing lanes; f64 must stay wide"

let native_float_relations () =
  let m = Flattener.parse_file "test/fixtures/native_float_relations/main.sa" in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec prefix expected actual =
    match expected, actual with
    | [], _ -> true
    | x :: xs, y :: ys -> x = y && prefix xs ys
    | _, [] -> false
  in
  let rec contains expected = function
    | [] -> false
    | _ :: rest as actual -> prefix expected actual || contains expected rest
  in
  (* Check the generated flag predicates, without constructing any
     unordered floating-point input. SETcc leaves the flags intact. *)
  let predicates =
    [ ["sete al"; "setnp cl"; "and al, cl"];
      ["setne al"; "setp cl"; "or al, cl"];
      ["setb al"; "setnp cl"; "and al, cl"];
      ["setbe al"; "setnp cl"; "and al, cl"];
      ["seta al"]; ["setae al"] ]
  in
  if not (List.for_all (fun predicate ->
    contains (["ucomisd xmm0, xmm1"] @ predicate @ ["movzx rax, al"]) lines) predicates) then
    failwith "native floating relations must use the appropriate unordered policy"

let native_f64_literal_cast () =
  let path = "test/fixtures/native_f64_literal_cast/main.sa" in
  let ordinary = Flattener.parse_file path in
  let m = Flattener.parse_file ~asm_text:true path in
  let _, proof = Compile.verify_asm m in
  let count_casts m =
    Array.fold_left (fun count instruction ->
      match instruction.Syntax.body with
      | Syntax.Op { op = Syntax.Op_sitofp; target_ty = Some Sa_types.F64; _ } -> count + 1
      | _ -> count) 0 m.Syntax.insts
  in
  let lines = Emit_asm.emit_asm ~asm_calls:proof m |> String.split_on_char '\n' |> List.map String.trim in
  if count_casts ordinary <> 0 || count_casts m <> 2 ||
     List.length (List.filter (String.equal "cvtsi2sd xmm0, rax") lines) <> 2 then
    failwith "only explicit signed-decimal as f64 must use native numeric conversion"

let native_f64_register_cast () =
  let path = "test/fixtures/native_f64_register_cast/main.sa" in
  let portable = Flattener.parse_file path in
  let m = Flattener.parse_file ~asm_text:true path in
  let _, proof = Compile.verify_asm m in
  let count_marked m =
    Array.fold_left (fun count instruction ->
      if instruction.Syntax.asm_value_cast = Some Sa_types.F64 then count + 1 else count) 0 m.Syntax.insts
  in
  let lines = Emit_asm.emit_asm ~asm_calls:proof m |> String.split_on_char '\n' |> List.map String.trim in
  if count_marked portable <> 0 || count_marked m <> 3 ||
     List.length (List.filter (String.equal "cvtsi2sd xmm0, rax") lines) <> 3 ||
     List.length (List.filter (String.equal "addsd xmm0, xmm0") lines) <> 1 then
    failwith "local signed and unsigned loads must select their conversion; an unknown carrier must not"

let native_f64_to_integer_cast () =
  let path = "test/fixtures/native_f64_to_integer_cast/main.sa" in
  let portable = Flattener.parse_file path in
  let m = Flattener.parse_file ~asm_text:true path in
  let _, proof = Compile.verify_asm m in
  if Array.exists (fun i -> i.Syntax.asm_value_cast <> None) portable.Syntax.insts then
    failwith "native numeric casts must not alter non-ASM parsing";
  let lines = Emit_asm.emit_asm ~asm_calls:proof m |> String.split_on_char '\n' |> List.map String.trim in
  if List.length (List.filter (String.equal "bts rax, 63") lines) <> 2 ||
     List.length (List.filter (String.equal "cvttsd2si rax, xmm0") lines) <> 5 ||
     List.length (List.filter (String.equal "cvtsi2sd xmm0, rax") lines) <> 1 then
    failwith "f64 assignment casts must truncate and preserve the full unsigned range"

let native_complete_bytes_copy_out () =
  let path = "test/fixtures/native_complete_bytes_copy_out/main.sa" in
  let m = Flattener.parse_file path in
  let _, proof = Compile.verify_asm m in
  let lines = Emit_asm.emit_asm ~asm_calls:proof m |> String.split_on_char '\n' |> List.map String.trim in
  let rec checked_copy = function
    | ".Lsa_bytes_copy_out:" :: "mov [r8], rdx" :: "cmp rdx, rcx" ::
      "ja .Lsa_bytes_copy_out_trunc" :: "test rdx, rdx" ::
      "jz .Lsa_bytes_copy_out_done" :: "test rdi, rdi" ::
      "jz .Lsa_bytes_copy_out_invalid" :: "mov rcx, rdx" :: "cld" ::
      "rep movsb" :: _ -> true
    | _ :: rest -> checked_copy rest
    | [] -> false
  in
  if List.length (List.filter (String.equal "call .Lsa_bytes_copy_out") lines) <> 2 ||
     not (checked_copy lines) then
    failwith "both byte getters must publish length, then decide before touching the caller buffer"

let native_shared_bytes_reservation () =
  let path = "test/fixtures/native_complete_bytes_copy_out/main.sa" in
  let m = Flattener.parse_file path in
  let _, proof = Compile.verify_asm m in
  let lines = Emit_asm.emit_asm ~asm_calls:proof m |> String.split_on_char '\n' |> List.map String.trim in
  let count line = List.length (List.filter (String.equal line) lines) in
  let rec planned = function
    | ".Lsa_bytes_reserve_plan:" :: cap :: "cmp rax, rcx" ::
      "ja .Lsa_bytes_reserve_full" :: "sub rcx, rax" :: "cmp rdx, rcx" ::
      "jae .Lsa_bytes_reserve_full" :: "lea rcx, [rax+rdx+8]" ::
      "and rcx, -8" :: "clc" :: "ret" :: ".Lsa_bytes_reserve_full:" ::
      "stc" :: "ret" :: _ ->
        List.exists (fun line ->
          let prefix = "sa_glob_bytes_arena: .skip " in
          if String.starts_with ~prefix line then
            cap = "mov rcx, " ^ String.sub line (String.length prefix)
              (String.length line - String.length prefix)
          else false) lines
    | _ :: rest -> planned rest
    | [] -> false
  in
  let rec guarded n = function
    | "call .Lsa_bytes_reserve_plan" :: ("jc .Lsa_gbset_full" | "jc .Lsa_idmap_set_full") :: rest ->
        guarded (n + 1) rest
    | _ :: rest -> guarded n rest
    | [] -> n
  in
  if not (planned lines) || guarded 0 lines <> 3 ||
     count "call .Lsa_idmap_store_bytes" <> 1 ||
     count "mov [rip + sa_glob_bytes_cursor], r8" <> 2 then
    failwith "all native byte mutations must reserve checked space before publishing"

let native_bounded_byte_replacement () =
  let path = "test/fixtures/native_complete_bytes_copy_out/main.sa" in
  let m = Flattener.parse_file path in
  let _, proof = Compile.verify_asm m in
  let lines = Emit_asm.emit_asm ~asm_calls:proof m |> String.split_on_char '\n' |> List.map String.trim in
  let rec equal_length_reuse = function
    | "cmp [r9+32], r15" :: "jne .Lsa_gbset_fresh_value" :: "mov rax, [r9+24]" ::
      "mov rdx, r15" :: "mov rsi, r14" :: "call .Lsa_bytes_reuse_plan" ::
      "jc .Lsa_gbset_fresh_value" :: "mov rdx, rax" ::
      "mov r8, [rip + sa_glob_bytes_cursor]" :: rest -> 1 + equal_length_reuse rest
    | "cmp [r10+24], r15" :: "jne .Lsa_idmap_set_store" :: "mov rax, [r10+16]" ::
      "mov rdx, r15" :: "mov rsi, r14" :: "call .Lsa_bytes_reuse_plan" ::
      "jc .Lsa_idmap_set_store" :: "mov rdx, rax" ::
      "mov r8, [rip + sa_glob_bytes_cursor]" :: rest -> 1 + equal_length_reuse rest
    | _ :: rest -> equal_length_reuse rest
    | [] -> 0
  in
  let rec check_span = function
    | ".Lsa_bytes_reuse_plan:" :: "mov rcx, [rip + sa_glob_bytes_cursor]" ::
      _cap :: "ja .Lsa_bytes_reuse_no" :: "mov rdi, rax" ::
      "lea r8, [rip + sa_glob_bytes_arena]" :: "sub rdi, r8" ::
      "jc .Lsa_bytes_reuse_no" :: "cmp rdi, rcx" :: "ja .Lsa_bytes_reuse_no" ::
      "sub rcx, rdi" :: "cmp rdx, rcx" :: "ja .Lsa_bytes_reuse_no" ::
      "mov rdi, rsi" :: "sub rdi, rax" :: "jnc .Lsa_bytes_reuse_distance" ::
      "neg rdi" :: ".Lsa_bytes_reuse_distance:" :: "cmp rdi, rdx" ::
      "jb .Lsa_bytes_reuse_no" :: "clc" :: "ret" :: _ -> true
    | _ :: rest -> check_span rest
    | [] -> false
  in
  if equal_length_reuse lines <> 2 || not (check_span lines) then
    failwith "an equal-length live replacement can reuse only a checked, nonoverlapping committed span"

let native_growable_bytes_buffer () =
  let path = "test/fixtures/native_growable_bytes_buffer/main.sa" in
  let m = Flattener.parse_file path in
  let _, proof = Compile.verify_asm m in
  let asm = Emit_asm.emit_asm ~asm_calls:proof m in
  List.iter (fun name ->
    if not (Util.contains asm ("\n" ^ name ^ ":\n")) ||
       not (Util.contains asm ("    call " ^ name ^ "\n")) then
      failwith ("missing native byte-buffer operation: " ^ name))
    Emit_bytes_buffer.public_names;
  if not (Util.contains asm ".Lsa_bb_append_grow:\n") ||
     not (Util.contains asm "    jnz .Lsa_bb_append_discard\n") ||
     not (Util.contains asm ".Lsa_bb_close:\n    sub rsp, 24\n") ||
     Util.contains asm "65528" || Util.contains asm ".Lsa_net_alloc:" then
    failwith "the private buffer must grow and close independently of the fixed network arena";
  let close_m = parse
    "@extern sa_bytes_buffer_new() -> u64\n@extern sa_std_close(^handle: u64) -> i32\n" in
  let dispatch = Emit_asm.emit_asm close_m in
  if not (Util.contains dispatch
      "sa_std_close:\n    mov rax, rdi\n    shr rax, 40\n    cmp eax, 0x424246\n    je .Lsa_bb_close\n") ||
     not (Util.contains dispatch ".Lsa_bb_close:\n") then
    failwith "the standard close must route the opaque buffer kind before interpreting fd handles"

let decimal_exponent_in_mixed_call () =
  let source price = {|#def e1 = 2
@remaining_charge(price: f64, items: i64, unit_fee: f64) -> f64:
entry:
    count_as_float = sitofp items as f64
    total_fee = fmul unit_fee, count_as_float
    due = fsub price, total_fee
    return due
@main() -> i32:
entry:
    due = call @remaining_charge(|} ^ price ^ {|, e1, 1.5)
    !due
    return 0
|} in
  let scientific = parse (source "2.e1") in
  let arguments = Array.to_list scientific.Syntax.insts |> List.filter_map (fun inst ->
    match inst.Syntax.body with
    | Syntax.Call { func = "remaining_charge"; args; _ } ->
        Some (List.map (fun a -> a.Syntax.aval) args)
    | _ -> None)
  in
  (match arguments with
   | [[Syntax.Float_lit 20.0; Syntax.Imm 2L; Syntax.Float_lit 1.5]] -> ()
   | _ -> failwith "a decimal exponent is part of its f64 literal, not a #def name");
  expect_same_asm scientific (parse (source "20.0"))

let quoted_store_operand () =
  let caption = {|"A  \"//\" @item 2.e1 as data"|} in
  let source instruction = {|#def item = 4
#def e1 = 2
[MACRO] SAVE_LABEL %field, %body
    store %field+0, %body as ptr
[END_MACRO]
@main() -> i32:
entry:
    box = stack_alloc 8
|} ^ instruction ^ {|
    !box
    return 0
|} in
  let direct = parse (source ("    store box+0, " ^ caption ^ " as ptr // direct comment")) in
  let expanded = parse (source ("    EXPAND SAVE_LABEL box, " ^ caption ^ " // macro comment")) in
  let check m =
    let stores = Array.to_list m.Syntax.insts |> List.filter_map (fun inst ->
      match inst.Syntax.body with
      | Syntax.Store { base = "box"; offset = 0L; value = Syntax.Text_lit text;
                       ty = Some Sa_types.Ptr } -> Some text
      | _ -> None)
    in
    if stores <> [{|A  "//" @item 2.e1 as data|}] then
      failwith "the typed store parser must preserve all bytes inside its quoted operand"
  in
  check direct;
  check expanded;
  expect_same_asm direct expanded

let stringify_literal_bytes () =
  let m = Flattener.parse_file "test/fixtures/stringify_literal_bytes/main.sa" in
  ignore (Compile.verify m);
  let literal = List.find (fun c ->
    String.starts_with ~prefix:"__STRINGIFY_LIT_" c.Syntax.cname) m.Syntax.consts in
  let expected = {|invoice("paid",  RATE)|} in
  if literal.Syntax.cbytes <> expected then
    failwith "STRINGIFY! must keep the source bytes, not the evaluated or rejoined expression";
  let layout = Array.to_list m.Syntax.insts |> List.filter_map (fun i ->
    match i.Syntax.body with
    | Syntax.Store { base = "summary"; offset; value; ty } -> Some (offset, value, ty)
    | _ -> None
  ) in
  if layout <> [ (0L, Syntax.Const_ref literal.Syntax.cname, Some Sa_types.Ptr);
                 (8L, Syntax.Imm (Int64.of_int (String.length expected)), Some Sa_types.U64) ] then
    failwith "STRINGIFY! must store the readonly pointer and byte length through the Slice layout"

let source_position_macros () =
  let m = Flattener.parse_file "test/fixtures/source_position_macros/main.sa" in
  ignore (Compile.verify m);
  let positions = Array.to_list m.Syntax.insts |> List.filter_map (fun inst ->
    match inst.Syntax.body with
    | Syntax.Op { dst; op = Syntax.Op_add; a = Syntax.Imm 0L;
                  b = Some (Syntax.Imm n); _ } ->
        let location = Option.map (fun u -> (u.Syntax.uline, u.Syntax.ucol)) inst.Syntax.upstream in
        Some (dst, n, location)
    | _ -> None
  ) in
  if positions <> ["origin_line", 27L, Some (27, 5);
                   "origin_column", 5L, None;
                   "physical_column", 1L, None] then
    failwith "location macros must see the immediately previous annotation without carrying it forward"

let annotated_text_pointer () =
  let m = Flattener.parse_file "test/fixtures/annotated_text_pointer/main.sa" in
  ignore (Compile.verify m);
  let operands =
    Array.to_list m.Syntax.insts |> List.filter_map (fun inst ->
      match inst.Syntax.body with
      | Syntax.Assign { dst = "title"; src = Syntax.Text_lit bytes } -> Some bytes
      | Syntax.Call { func = "title_parts";
                      args = [{ acap = Sa_types.By_value; aval = Syntax.Text_lit bytes }]; _ } ->
          Some bytes
      | _ -> None)
  in
  let expected = {|phase  "ok", v2|} in
  if operands <> [expected; expected] then
    failwith "assignments and direct arguments must see the same literal bytes"

let atomic_rmw_declared_width () =
  (* Classify a symbolic operand only: no program or memory access is emitted. *)
  let cases = [
    Some Sa_types.I1, "movzx rax, byte ptr", "dl";
    Some Sa_types.I8, "movsx rax, byte ptr", "dl";
    Some Sa_types.U8, "movzx rax, byte ptr", "dl";
    Some Sa_types.I16, "movsx rax, word ptr", "dx";
    Some Sa_types.U16, "movzx rax, word ptr", "dx";
    Some Sa_types.I32, "movsxd rax, dword ptr", "edx";
    Some Sa_types.U32, "mov eax, dword ptr", "edx";
    Some Sa_types.I64, "mov rax,", "rdx";
    None, "mov rax,", "rdx";
  ] in
  List.iter (fun (ty, read, written_reg) ->
    let addr = "[field]" in
    let expected = ("    " ^ read ^ " " ^ addr, "    mov " ^ addr ^ ", " ^ written_reg) in
    if Emit_asm.atomic_rmw_memory_ops ty addr <> expected then
      failwith "the abstract RMW load and store must match their declared field"
  ) cases;
  List.iter (fun ty ->
    match Emit_asm.atomic_rmw_memory_ops (Some ty) "[field]" with
    | _ -> failwith "an unsupported RMW type must not fall back to a word access"
    | exception Emit_asm.Emit_error _ -> ()
  ) [Sa_types.Void; Sa_types.F32; Sa_types.V128]


let signed_local_cmpxchg () =
  let m = Flattener.parse_file "test/fixtures/signed_local_cmpxchg/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec exchange = function
    | "movsx rax, word ptr [rdi]" :: "mov rcx, -17" :: "cmp ax, cx" :: _ -> true
    | _ :: rest -> exchange rest
    | [] -> false
  in
  if not (exchange lines && List.mem "mov [rdi], dx" lines) then
    failwith "the local i16 exchange must return a signed old value and compare/write a word"


let native_format_module_dependencies () =
  let m = Flattener.parse_file "test/fixtures/native_format_module/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  if not (List.mem "call sa_f_sa_fmt_f64_shortest_into" lines) ||
     List.exists
       (fun marker -> List.mem marker lines)
       [".Lsa_fmt_f64_core:"; ".Lsa_f64_shortest_core:"; "call .Lsa_fmt_core"] then
    failwith "a local formatter must not emit the unused native dependency chain"


let native_fmt_bool_into () =
  let m = Flattener.parse_file "test/fixtures/native_fmt_bool_into/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec check = function
    | "sa_fmt_bool_into:" :: "mov r8, rcx" :: "mov rcx, rdx" ::
      "mov rdx, rsi" :: "test rdi, rdi" :: _ -> true
    | _ :: rest -> check rest
    | [] -> false
  in
  if not (check lines) ||
     List.length (List.filter (String.equal "call sa_fmt_bool_into") lines) <> 2 then
    failwith "the four-argument boolean formatter must use its declared output slots"


let native_std_fmt_bool_contract () =
  let m = parse {|@extern sa_fmt_bool_into(value: i1, out: ptr, out_cap: u64, &out_len: ptr) -> i32
@main() -> i32:
entry:
    return 0
|} in
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let rec check_entry = function
    | "sa_fmt_bool_into:" :: "mov r8, rcx" :: "mov rcx, rdx" :: "mov rdx, rsi" ::
      "test rdi, rdi" :: "jnz .Lfmt_bool_into_true" ::
      "lea rdi, [rip + sa_fmt_false_str]" :: "mov esi, 5" :: "jmp .Lfmt_checked_into" ::
      ".Lfmt_bool_into_true:" :: "lea rdi, [rip + sa_fmt_true_str]" ::
      "mov esi, 4" :: "jmp .Lfmt_checked_into" :: _ -> true
    | _ :: rest -> check_entry rest
    | [] -> false
  in
  if not (check_entry lines && List.mem ".Lfmt_checked_into:" lines)
     || List.mem ".Lfmt_into_copy:" lines ||
        List.mem "sa_fmt_bytes_into:" lines
  then failwith "the public boolean layout alone needs the checked caller buffer copy"


let native_utf8_result_slots () =
  let m = Flattener.parse_file "test/fixtures/native_utf8_result_slots/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let rec starts p lines = match p, lines with
    | [], _ -> true
    | a :: rest, b :: tail -> String.equal a b && starts rest tail
    | _ -> false
  in
  let rec contains p = function
    | [] -> false
    | _ :: rest as lines -> starts p lines || contains p rest
  in
  List.iter (fun (name, paired, frame) ->
    let expected = [name ^ ":"; "test rcx, rcx"; "jz .Lutf8_missing_result"] @
      (if paired then ["test r8, r8"; "jz .Lutf8_missing_result"] else []) @ [frame] in
    if not ((contains expected) lines && List.mem ("call " ^ name) lines) then
      failwith ("the required result slots must be checked before writing: " ^ name))
    ["sa_str_utf8_char_at", false, "sub rsp, 56";
     "sa_str_utf8_char_at_byte", true, "sub rsp, 48";
     "sa_str_utf8_lossy_next", true, "sub rsp, 48";
     "sa_str_utf8_char_range_at", true, "sub rsp, 56"];
  if not ((contains [".Lutf8_missing_result:"; "mov eax, 1"; "ret"]) lines) then
    failwith "a missing public UTF-8 result slot must return INVALID_ARGUMENT"


let native_packed_string_region () =
  let m = Flattener.parse_file "test/fixtures/native_packed_string_region/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let rec at_scan = function
    | "mov rsi, rax" :: "add rsi, [rsp+24]" :: ".Lirn_scan:" ::
      "mov rdi, [rsp]" :: "mov rdx, [rsp+16]" :: "xor ecx, ecx" ::
      "call .Lsa_str_find_byte" :: "mov rcx, [rsp+32]" ::
      "test rax, rax" :: "js .Lirn_return" :: "bts rcx, 32" :: _ -> true
    | _ :: rest -> at_scan rest
    | [] -> false
  in
  if List.length (List.filter (String.equal "call sa_string_index_rel_nul") lines) <> 5
     || not (at_scan lines && List.mem "call .Lsa_str_indexof" lines &&
             List.mem ".Lsa_str_find_byte:" lines) ||
        List.mem "sa_string_index_byte:" lines
  then failwith "the packed search needs the same bounded match and NUL region"


let native_read_byte_range () =
  let m = Flattener.parse_file "test/fixtures/native_read_byte_range/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let rec shared_loop = function
    | "sa_string_index_byte_range:" :: "test rdi, rdi" :: "jz .Fib_m1" ::
      "cmp rcx, rsi" :: "cmovb rsi, rcx" :: "mov rcx, r8" ::
      "jmp .Lsa_str_find_byte" :: "sa_string_index_byte:" ::
      ".Lsa_str_find_byte:" :: "and ecx, 255" :: _ -> true
    | _ :: rest -> shared_loop rest
    | [] -> false
  in
  if not (shared_loop lines) ||
     List.length (List.filter (String.equal "call sa_string_index_byte_range") lines) <> 3 ||
     not (List.mem "call sa_string_index_byte" lines) then
    failwith "byte windows must clamp their exclusive end and share relative search"


let native_ipv4_text_parse () =
  let m = Flattener.parse_file "test/fixtures/native_ipv4_text_parse/main.sa" in
  let _, proof = Compile.verify_asm m in
  let asm = Emit_asm.emit_asm ~asm_calls:proof m in
  let direct = "    lea rdx, [rsp+8]\n    call .Lsa_net_parse4\n    test eax, eax\n    jz .Lnpa4_done\n" in
  let socket = "    lea rdx, [rsp+40]\n    call .Lsa_net_parse4\n    test eax, eax\n    jz .Lnsa4_fail\n" in
  let port = "    add r8, rax\n    cmp r8, 65535\n    ja .Lnpp_fail\n    inc rcx\n" in
  let commit = "    call .Lsa_net_parse_port\n    cmp rax, 0\n    jl .Lnsa4_fail\n    mov rcx, [rsp+16]\n    mov edx, dword ptr [rsp+40]\n    mov [rcx], edx\n    mov [rcx+4], ax\n" in
  if not (List.for_all (Util.contains asm) [direct; socket; port; commit]) then
    failwith "only validated IPv4 and bounded decimal port data may reach the public output"

let native_ipv6_fixed_ascii () =
  let m = Flattener.parse_file "test/fixtures/native_ipv6_fixed_ascii/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let rec socket_formatter = function
    | "sa_net_socket_addr_v6_format_ascii:" :: rest -> scope_before_close false rest
    | _ :: rest -> socket_formatter rest
    | [] -> false
  and scope_before_close saw_scope = function
    | "mov byte ptr [rcx], 37" :: rest -> scope_before_close true rest
    | "mov byte ptr [rcx], 93" :: _ -> saw_scope
    | "ret" :: _ | [] -> false
    | _ :: rest -> scope_before_close saw_scope rest
  in
  if List.length (List.filter (String.equal "call .Lsa_net_fmt6_segments") lines) <> 2
     || not (List.mem ".Lsa_net_fmt6:" lines && socket_formatter lines) then
    failwith "fixed IPv6 text needs hexadecimal segments and scope inside the brackets"


let native_decimal_prefix_rounding () =
  let m = Flattener.parse_file "test/fixtures/native_parse_decimal/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  if List.length (List.filter (String.equal "call sa_parse_float") lines) <> 6
     || not (List.for_all (fun line -> List.mem line lines)
               ["sa_parse_float:"; "jz .Lpf_nan"; ".Lpf_division_bit:";
                "sbb rax, [rsi+r8*8]"; "test r12b, 1"; "movq xmm0, rax"])
  then failwith "the public decimal parser must produce its rounded binary64 result"


let native_fixed_f64_output () =
  let m = Flattener.parse_file "test/fixtures/native_fixed_f64_output/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let has = fun line -> List.mem line lines in
  if not (has "call .Locf_shortest" && has "call .Lfmt_checked_into" &&
          has ".Locf_placeholder:" && has "cmp rax, 347" && has "mov eax, 256") ||
     List.length (List.filter (String.equal "call sa_fmt_f64_into") lines) <> 6 ||
     has ".Lsa_fmt_f64_core:" then
    failwith "public fixed f64 output must use the shortest decimal and both capacity checks"


let native_shortest_f64_output () =
  let m = Flattener.parse_file "test/fixtures/native_shortest_f64_output/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let has = fun line -> List.mem line lines in
  if not (has "call .Locf_shortest" && has "call .Lfmt_checked_into" &&
          has "mov r9d, 1" && has "cmp rax, 347" && has "mov r10d, 512") ||
     List.length (List.filter (String.equal "call sa_fmt_f64_shortest_into") lines) <> 5 ||
     has ".Lsa_f64_shortest_core:" || has "sa_fmt_f64_into:" then
    failwith "public shortest formatting must share the checked exact decimal core"


let native_integer_checked_output () =
  let m = Flattener.parse_file "test/fixtures/native_integer_checked_output/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let rec checked_bases expected = function
    | cmp :: "je .Lfmt_checked_int_valid" :: rest ->
        (match expected with
         | base :: bases when cmp = "cmp esi, " ^ string_of_int base -> checked_bases bases rest
         | _ -> false)
    | "mov eax, 1" :: "ret" :: ".Lfmt_checked_int_valid:" :: _ -> expected = []
    | _ -> false
  in
  let rec find_entry = function
    | ".Lfmt_checked_int:" :: "mov esi, esi" :: rest -> checked_bases [2; 8; 10; 16; 17] rest
    | _ :: rest -> find_entry rest
    | [] -> false
  in
  if not (find_entry lines && List.mem "lea r10, [rsp+112]" lines &&
          List.mem "call .Lfmt_checked_into" lines &&
          List.mem ".Lfmt_checked_into_truncated:" lines) ||
     List.length (List.filter (String.equal "call sa_fmt_i64_into") lines) <> 2 ||
     not (List.mem "call sa_fmt_u64_into" lines) then
    failwith "the public integer formatters must share validated complete output"


let native_fmt_bytes_sizing () =
  let m = Flattener.parse_file "test/fixtures/native_fmt_bytes_sizing/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let rec starts_with expected actual =
    match expected, actual with
    | [], _ -> true
    | first :: rest, head :: tail -> first = head && starts_with rest tail
    | _, [] -> false
  in
  let rec includes expected = function
    | [] -> false
    | _ :: rest as lines -> starts_with expected lines || includes expected rest
  in
  if List.length (List.filter (String.equal "call sa_fmt_bytes_into") lines) <> 2
     || not (includes [
         "test r8, r8"; "jz .Lfmt_checked_into_output"; "mov [r8], rsi";
         ".Lfmt_checked_into_output:"; "test rcx, rcx"; "jz .Lfmt_checked_into_ok";
         "test rdx, rdx"; "jz .Lfmt_checked_into_invalid"; "cmp rcx, rsi";
         "jb .Lfmt_checked_into_truncated"; "mov rcx, rsi"; "mov rsi, rdi";
         "mov rdi, rdx"; "cld"; "rep movsb"
       ] lines)
     || not (includes [".Lfmt_checked_into_truncated:"; "mov eax, 9"; "ret"] lines)
  then failwith "the byte format copy must size first and reject partial output"


let native_record_copy () =
  let m = Flattener.parse_file "test/fixtures/native_record_copy/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec move = function
    | "sa_mem_copy:" :: "mov rax, rdi" :: "mov rcx, rdx" ::
      "cmp rdi, rsi" :: "jbe .Lmemmove_fwd" :: _ -> true
    | _ :: rest -> move rest
    | [] -> false
  in
  let rec forward = function
    | "sa_mem_copy_nonoverlapping:" :: "mov rax, rdi" :: "test rdx, rdx" :: _ -> true
    | _ :: rest -> forward rest
    | [] -> false
  in
  if not (move lines && forward lines &&
          List.mem "call sa_mem_copy" lines &&
          List.mem "call sa_mem_copy_nonoverlapping" lines) then
    failwith "the declared overlap-safe and nonoverlapping helpers need distinct entries"


let native_container_module () =
  let m = Flattener.parse_file "test/fixtures/native_container_module/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let one symbol =
    List.length (List.filter (String.equal (symbol ^ ":")) lines) = 1 &&
    List.mem ("call " ^ symbol) lines
  in
  if not (List.for_all one
            ["sa_f_sa_growvec_len"; "sa_growvec_capacity";
             "sa_growvec_is_empty"; "sa_growvec_free"]) ||
     List.mem "sa_growvec_len:" lines then
    failwith "a local vector method must not suppress the native companions"


let native_owned_growvec () =
  let m = Flattener.parse_file "test/fixtures/owned_growvec/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let helpers = ["sa_growvec_new"; "sa_growvec_push"; "sa_growvec_data_ptr"; "sa_growvec_free"] in
  if not (List.for_all (fun sym -> List.mem (sym ^ ":") lines &&
    List.mem ("call " ^ sym) lines) helpers) ||
    List.length (List.filter (String.equal "call sa_growvec_push") lines) <> 3 then
    failwith "the owned vector must initialize, write and release through native helpers";
  let loads = ["mov eax, dword ptr [rax]"; "mov eax, dword ptr [rax + 4]";
               "mov eax, dword ptr [rax + 8]"] in
  if List.filter (fun line -> List.mem line loads) lines <> loads then
    failwith "the fixture must read exactly the three initialized u32 elements"


let native_module_borrow_source () =
  let m = Flattener.parse_file "test/fixtures/module_borrow_source/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec body name = function
    | label :: rest when label = name ^ ":" -> take_body rest
    | _ :: rest -> body name rest
    | [] -> failwith ("missing function " ^ name)
  and take_body = function
    | [] -> []
    | s :: _ when String.starts_with ~prefix:".globl " s -> []
    | s :: rest -> s :: take_body rest
  in
  let default_body = body "sa_f_default_invoice" lines in
  let local_body = body "sa_f_local_invoice" lines in
  let constant = "lea rax, [rip + sa_const_invoice_row]" in
  if not (List.mem constant default_body) || List.mem constant local_body then
    failwith "an explicit local borrow must use the same source as the verifier"


let native_calendar_module_getters () =
  let m = Flattener.parse_file "test/fixtures/calendar_module_getters/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let one symbol =
    List.length (List.filter (String.equal (symbol ^ ":")) lines) = 1 &&
    List.mem ("call " ^ symbol) lines
  in
  if not (List.for_all one
            ["sa_f_sa_time_get_seconds"; "sa_time_get_date"; "sa_time_get_day"]) ||
     List.mem "sa_time_get_seconds:" lines then
    failwith "a local calendar getter must not suppress independent runtime symbols"


let iso_minute_preserves_seconds () =
  let m = Flattener.parse_file "test/fixtures/iso_minute_update/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec after_minute = function
    | ".Ltime_sf_min:" :: rest -> divisors rest
    | _ :: rest -> after_minute rest
    | [] -> failwith "the standalone minute update is missing"
  and divisors = function
    | ".Ltime_sf_sec:" :: _ -> []
    | line :: rest when String.starts_with ~prefix:"mov rsi, " line ->
        line :: divisors rest
    | _ :: rest -> divisors rest
    | [] -> failwith "the standalone second update is missing"
  in
  if after_minute lines <> ["mov rsi, 3600000"; "mov rsi, 60000"] then
    failwith "updating minutes must keep the full remainder of the original minute"


let local_float_bitcast_source () =
  let m = Flattener.parse_file "test/fixtures/local_float_bitcast/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec before_wide = function
    | ".L.sa.label.0.wide:" :: _ -> false
    | "cvtsd2ss xmm0, xmm0" :: "movd eax, xmm0" :: _ -> true
    | _ :: rest -> before_wide rest
    | [] -> false
  in
  if not (before_wide lines) then
    failwith "the converted f32 source must use its actual single-precision field"


let local_float_field_representation () =
  let m = Flattener.parse_file "test/fixtures/local_float_field_representation/main.sa" in
  ignore (Compile.verify m);
  let lines = Emit_asm.emit_asm m |> String.split_on_char '\n' |> List.map String.trim in
  let field_encoding = function
    | "cvtsd2ss xmm0, xmm0" :: "movd eax, xmm0" :: _ -> true
    | _ -> false
  in
  let rec single_then_double saw_extract = function
    | "movsd xmm0, qword ptr [rax + 8]" :: _ -> saw_extract
    | _ :: rest as lines -> single_then_double (saw_extract || field_encoding lines) rest
    | [] -> false
  in
  let rec starts_with_real_load = function
    | "movss xmm0, dword ptr [rax + 4]" :: rest -> single_then_double false rest
    | _ :: rest -> starts_with_real_load rest
    | [] -> false
  in
  if not (starts_with_real_load lines) then
    failwith "an ordinary binary32 field must retain its width until the current bitcast"


let check_verified_local_f64_vtable path target =
  let m = Flattener.parse_file path in
  let _, asm_calls = Compile.verify_asm m in
  let calls = Array.to_list m.Syntax.insts |> List.mapi (fun i inst -> i, inst) |>
    List.filter_map (fun (i, inst) -> match inst.Syntax.body with
      | Syntax.Call_indirect _ -> Some i
      | _ -> None) in
  (match calls with
   | [site] ->
       if not (Referee.Asm_call_returns.uses_f64_lane asm_calls m site) ||
          Referee.Asm_call_returns.uses_f64_lane asm_calls (Flattener.parse_file path) site
       then failwith "the selected read-only slot must supply evidence only to its own module"
   | _ -> failwith "expected one verified local vtable call");
  let lines = Emit_asm.emit_asm ~asm_calls m |> String.split_on_char '\n' |> List.map String.trim in
  let rec takes_xmm0 = function
    | "call rax" :: "movq rax, xmm0" :: _ -> true
    | _ :: rest -> takes_xmm0 rest
    | [] -> false
  in
  if not (takes_xmm0 lines && List.mem (".quad " ^ target) lines) then
    failwith "the selected slot must use the existing floating return lane"


let verified_local_f64_vtable () =
  check_verified_local_f64_vtable "test/fixtures/verified_local_f64_vtable/main.sa" "sa_f_scale"


let verified_local_f64_vtable_values () =
  check_verified_local_f64_vtable "test/fixtures/verified_local_f64_vtable_values/main.sa" "sa_f_scale"


let vtable_callable_symbols () =
  let m = Flattener.parse_file "test/fixtures/vtable_callable_symbols/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec table = function
    | "sa_const_HANDLERS:" :: ".quad strlen" :: ".quad sa_f_length_with_markers" :: _ -> true
    | _ :: rest -> table rest
    | [] -> false
  in
  if not (table lines && List.mem "strlen:" lines &&
          List.mem "call strlen" lines && List.mem "sa_f_length_with_markers:" lines) then
    failwith "the function table must use the native runtime and local body symbols"


let combined_stdout_helpers () =
  let m = Flattener.parse_file "test/fixtures/combined_stdout_helpers/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  List.iter (fun name ->
    if not (List.mem ("call " ^ name) lines) ||
       List.length (List.filter (String.equal (name ^ ":")) lines) <> 1 then
      failwith ("the combined stdout program needs its own " ^ name ^ " symbol")
  ) ["sa_print_bytes"; "sys_print"];
  let rec begins expected actual =
    match expected, actual with
    | [], _ -> true
    | e :: et, a :: at when e = a -> begins et at
    | _ -> false
  in
  let rec contains expected actual =
    begins expected actual ||
    match actual with [] -> false | _ :: rest -> contains expected rest
  in
  (* Check the progress transitions in emitted code, without forcing a short
     write, a write error or a signal in the native program. *)
  if not (contains
    ["sa_print_bytes:"; "mov rdx, rsi"; "mov rsi, rdi"; "mov edi, 1";
     ".Lsa_print_bytes_write:"; "test rdx, rdx"; "je .Lsa_print_bytes_done";
     "mov eax, 1"; "syscall"; "cmp rax, -4"; "je .Lsa_print_bytes_write";
     "test rax, rax"; "jle .Lsa_print_bytes_done"; "add rsi, rax"; "sub rdx, rax";
     "jmp .Lsa_print_bytes_write"; ".Lsa_print_bytes_done:"; "ret"] lines)
  then failwith "native sa_print_bytes must continue with the unconsumed stdout bytes";
  if not (contains
    ["sys_print:"; "mov rdx, rsi"; "mov rsi, rdi"; "mov edi, 1";
     "mov eax, 1"; "syscall"; "ret"] lines)
  then failwith "sys_print must keep its raw single-write behavior"


let native_main_exit_status () =
  let void = Flattener.parse_file "test/fixtures/void_main_status/main.sa" in
  ignore (Compile.verify void);
  let value = parse {|@main() -> i32:
entry:
    return 7
|} in
  let check m expected =
    let lines =
      List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m))
    in
    let rec start = function
      | "call sa_f_main" :: operation :: "mov eax, 60" :: "syscall" :: _ ->
          operation = expected
      | _ :: rest -> start rest
      | [] -> false
    in
    if not (start lines) then
      failwith "native entry must choose the process status from the declared return"
  in
  check void "xor edi, edi";
  check value "mov edi, eax"


let native_fallible_main_payload () =
  let m = Flattener.parse_file "test/fixtures/fallible_main_payload/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec dispatch = function
    | "call sa_f_main" :: "mov edi, eax" :: "test eax, eax" ::
      "cmove edi, edx" :: "mov eax, 60" :: "syscall" :: _ -> true
    | _ :: rest -> dispatch rest
    | [] -> false
  in
  if not (dispatch lines) then
    failwith "a successful fallible integer main must exit using its payload"


let native_program_arguments () =
  let m = Flattener.parse_file "test/fixtures/native_program_arguments/main.sa" in
  ignore (Compile.verify m);
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  if not (List.for_all (fun line -> List.mem line lines)
    ["_start:"; "sys_argc:"; "sys_argv:"; "call sys_argc"]) ||
    List.length (List.filter (String.equal "call sys_argv") lines) <> 2 then
    failwith "the fixture must use the standalone startup's argument helpers"


let native_exact_byte_key () =
  let m = Flattener.parse_file "test/fixtures/exact_byte_key/main.sa" in
  ignore (Compile.verify m);
  let input_sizes = List.map (fun c ->
    let size = String.length c.Syntax.cbytes in
    if size = 0 || c.Syntax.cbytes.[size - 1] <> '\000' then
      failwith "each initialized input must contain its own terminator";
    (c.Syntax.cname, size)) m.Syntax.consts in
  if input_sizes <> ["WANTED", 12; "EXACT", 12; "OTHER", 12; "LONGER", 18] then
    failwith "the exact-key controls must have the expected local lengths";
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  if not (List.for_all
    (fun helper -> List.mem (helper ^ ":") lines && List.mem ("call " ^ helper) lines)
    ["strlen"; "memcmp"]) then
    failwith "the exact-key fixture must call the two standalone ASM helpers"


let readonly_utf8_bytes () =
  let m = parse {|@const LABEL = utf8:"猫//A"
@main() -> i32:
entry:
    base = &LABEL
    index = 0
    length = 6
    total = 0
    slashes = 0
    jmp head
head:
    more = slt index, length
    br more -> scan, done
scan:
    !more
    current = ptr_add base, index
    byte = load current+0 as u8
    !current
    is_slash = eq byte, 47
    slashes = add slashes, is_slash
    total = add total, byte
    index = add index, 1
    jmp head
done:
    !more
    !base
    total_ok = eq total, 701
    slashes_ok = eq slashes, 2
    ok = and total_ok, slashes_ok
    br ok -> pass, mismatch
pass:
    return 0
mismatch:
    return 1
|} in
  (match m.Syntax.consts with
   | [{ Syntax.cname = "LABEL"; ckind = Syntax.Utf8; cbytes = "\231\140\171//A"; _ }] -> ()
   | _ -> failwith "UTF-8 bytes and literal slashes must survive parsing");
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec has_constant = function
    | "sa_const_LABEL:" :: {|.ascii "\347\214\253//A"|} :: _ -> true
    | _ :: rest -> has_constant rest
    | [] -> false
  in
  if not (has_constant lines && List.mem "movzx rax, byte ptr [rax]" lines) then
    failwith "the read-only constant must retain its bytes and use an unsigned byte load"


let readonly_integer_load_width () =
  let m = parse {|@const TABLE = hex:\xef\x00\x84\x03
@main() -> i32:
entry:
    data = &TABLE
    item = load data+0 as i8
    first = zext item as u64
    half = lshr item, 1
    !item
    item = load data+2 as u16
    second = zext item as u64
    !item
    !data
    result = add first, half
    value = add result, second
    return value
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let observed =
    List.filter (function
      | "movsx rax, byte ptr [rax]" | "movzx rax, word ptr [rax + 2]"
      | "and rax, 255" | "and rax, 65535" -> true
      | _ -> false) lines
  in
  if observed <> ["movsx rax, byte ptr [rax]"; "and rax, 255"; "and rax, 255";
                  "movzx rax, word ptr [rax + 2]"; "and rax, 65535"] then
    failwith "a subsequent local use must read the actual fixed-width load type"


let caller_owned_result_buffer () =
  let m = parse {|@write_result(&out: ptr, amount: i32, count: u16) -> void:
entry:
    store out+0, amount as i32
    store out+4, count as u16
    !out
    return
@main() -> i32:
entry:
    buffer = stack_alloc 8
    store buffer+0, 19 as i32
    store buffer+4, 2 as u16
    store buffer+6, 4242 as u16
    call @write_result(&mut buffer, -305, 257)
    amount = load buffer+0 as i32
    count = load buffer+4 as u16
    marker = load buffer+6 as u16
    !buffer
    amount_ok = eq amount, -305
    count_ok = eq count, 257
    marker_ok = eq marker, 4242
    fields_ok = and amount_ok, count_ok
    ok = and fields_ok, marker_ok
    br ok -> pass, mismatch
pass:
    return 0
mismatch:
    return 1
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec after mark = function
    | line :: rest when line = mark -> rest
    | _ :: rest -> after mark rest
    | [] -> failwith ("missing result-buffer instruction " ^ mark)
  in
  let rec before_main = function
    | "sa_f_main:" :: _ | [] -> []
    | line :: rest -> line :: before_main rest
  in
  let callee = before_main (after "sa_f_write_result:" lines) in
  let writes = List.filter (String.starts_with ~prefix:"mov [rax") callee in
  if writes <> ["mov [rax], ecx"; "mov [rax + 4], cx"] then
    failwith "the callee must write exactly the caller's two fixed-width fields";
  let caller = after "call sa_f_write_result" (after "sa_f_main:" lines) in
  let reads = ["movsx rax, dword ptr [rax]";
               "movzx rax, word ptr [rax + 4]"; "movzx rax, word ptr [rax + 6]"] in
  if not (List.for_all (fun read -> List.mem read caller) reads) then
    failwith "the caller must read the two results and the untouched neighbor"


let mixed_padded_layout_stride () =
  let fields = Layout.parse_fields "tag:u8,count:u16,amount:u64,flags:u8" in
  let rows, size, align = Layout.layout ~target_bits:64 fields in
  if size <> 24 || align <> 8 ||
     rows <> ["tag", 0, 1, 1; "count", 2, 2, 2;
              "amount", 8, 8, 8; "flags", 16, 1, 1] then
    failwith "the 64-bit layout must include both interior and trailing padding";
  let sidecar = Layout.render_text ~name:"MixedRow" ~target_bits:64 fields in
  let m = parse (sidecar ^ {|#def EntryPair_SIZE = (MixedRow_SIZE * 2)
@main() -> i32:
entry:
    records = stack_alloc EntryPair_SIZE
    memset records, 90, EntryPair_SIZE
    second = ptr_add records, MixedRow_SIZE
    store records+MixedRow_tag, 17 as u8
    store records+MixedRow_count, 513 as u16
    store records+MixedRow_amount, 0x0102030405060708 as u64
    store records+MixedRow_flags, 23 as u8
    store second+MixedRow_tag, 29 as u8
    store second+MixedRow_count, 769 as u16
    store second+MixedRow_amount, 0x1112131415161718 as u64
    store second+MixedRow_flags, 47 as u8
    tail = load records+23 as u8
    !second
    !records
    return 0
|}) in
  let insts = Array.to_list m.Syntax.insts in
  let stride = List.exists (fun i ->
    match i.Syntax.body with
    | Syntax.Ptr_add { dst = "second"; base = "records"; off = Syntax.Imm 24L } -> true
    | _ -> false) insts
  in
  let slots = List.filter_map (fun i ->
    match i.Syntax.body with
    | Syntax.Store { base; offset; ty; _ } -> Some (base, offset, ty)
    | _ -> None) insts
  in
  let expected base = List.map (fun (offset, ty) -> base, offset, Some ty)
    [0L, Sa_types.U8; 2L, Sa_types.U16; 8L, Sa_types.U64; 16L, Sa_types.U8]
  in
  if not stride || slots <> expected "records" @ expected "second" then
    failwith "generated offsets and array stride must reach the actual tagged stores";
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  if not (List.mem "mov rcx, 24" lines && List.mem "mov [rax + 8], rcx" lines) then
    failwith "the native array address and word store must use the generated layout"


let layout_json_field_types () =
  let fields = Layout.parse_fields "debit:i32,credit:u32" in
  let json = Layout.render_json ~name:"Totals" ~target_bits:64 fields in
  let expected = {|{"name":"Totals","size":8,"align":4,"target_bits":64,"fields":[{"name":"debit","offset":0,"size":4,"align":4,"ty":"i32"}, {"name":"credit","offset":4,"size":4,"align":4,"ty":"u32"}]}|} in
  if json <> expected then
    failwith "same-width fields need their own declared SA types in the layout JSON"

let layout_dict_fields () =
  let fields = Layout.parse_fields ~primitive_only:true "id:u16, ready:bool, score:f64, rank:i8" in
  let expected = {|#def LAYOUT_Metric_SIZE = 24
#def LAYOUT_Metric_ALIGN = 8
#def LAYOUT_Metric_id_OFFSET = +0
#def LAYOUT_Metric_id_SIZE = 2
#def LAYOUT_Metric_id_ALIGN = 2
// LAYOUT_Metric_id_TYPE = u16
#def LAYOUT_Metric_ready_OFFSET = +2
#def LAYOUT_Metric_ready_SIZE = 1
#def LAYOUT_Metric_ready_ALIGN = 1
// LAYOUT_Metric_ready_TYPE = i1
#def LAYOUT_Metric_score_OFFSET = +8
#def LAYOUT_Metric_score_SIZE = 8
#def LAYOUT_Metric_score_ALIGN = 8
// LAYOUT_Metric_score_TYPE = f64
#def LAYOUT_Metric_rank_OFFSET = +16
#def LAYOUT_Metric_rank_SIZE = 1
#def LAYOUT_Metric_rank_ALIGN = 1
// LAYOUT_Metric_rank_TYPE = i8
|} in
  if Layout.render_dict ~name:"Metric" fields <> expected then
    failwith "the dictionary must preserve the public names, primitive types and padding"


let normal_integer_division_and_remainder () =
  let m = parse {|@signed_digits(n: i64) -> i64:
entry:
    q = sdiv n, 10
    r = srem n, 10
    alias_q = div n, 10
    alias_r = rem n, 10
    exact_q = eq q, -73
    exact_r = eq r, -1
    same_q = eq q, alias_q
    same_r = eq r, alias_r
    exact = and exact_q, exact_r
    aliases = and same_q, same_r
    ok = and exact, aliases
    return ok
@unsigned_digits(n: u64) -> i64:
entry:
    q = udiv n, 10
    r = urem n, 10
    alias_q = div n, 10
    alias_r = rem n, 10
    exact_q = eq q, 1000000000000000000
    exact_r = eq r, 3
    same_q = eq q, alias_q
    same_r = eq r, alias_r
    exact = and exact_q, exact_r
    aliases = and same_q, same_r
    ok = and exact, aliases
    return ok
@main() -> i32:
entry:
    signed_ok = call @signed_digits(-731)
    unsigned_ok = call @unsigned_digits(10000000000000000003)
    ok = and signed_ok, unsigned_ok
    !signed_ok
    !unsigned_ok
    br ok -> pass, mismatch
pass:
    return 0
mismatch:
    return 1
|} in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec after name = function
    | line :: rest when line = name -> rest
    | _ :: rest -> after name rest
    | [] -> failwith ("missing ordinary division function " ^ name)
  in
  let rec divide_steps stop = function
    | line :: _ when line = stop -> []
    | ("cqo" | "xor edx, edx" | "idiv rcx" | "div rcx" | "mov rax, rdx" as line) :: rest ->
        line :: divide_steps stop rest
    | _ :: rest -> divide_steps stop rest
    | [] -> failwith ("missing end of ordinary division function " ^ stop)
  in
  let steps prepare op =
    [prepare; op; prepare; op; "mov rax, rdx";
     prepare; op; prepare; op; "mov rax, rdx"]
  in
  if divide_steps "sa_f_unsigned_digits:" (after "sa_f_signed_digits:" lines)
       <> steps "cqo" "idiv rcx" ||
     divide_steps "sa_f_main:" (after "sa_f_unsigned_digits:" lines)
       <> steps "xor edx, edx" "div rcx" then
    failwith "normal explicit and alias division must use the correct sign and return the remainder"

let stack_argument_alignment ~indirect () =
  let tables, addresses, calls, cleanup, first_fn, second_fn =
    if indirect then
      ({|@const VT7 = vtable { call = @pick7 }
@const VT8 = vtable { call = @pick8 }
|}, {|    base7 = &VT7
    base8 = &VT8
    target7 = load base7+0 as ptr
    target8 = load base8+0 as ptr
|}, {|    a = call_indirect target7(1, 2, 3, 4, 5, 6, 7) : (i64, i64, i64, i64, i64, i64, i64) -> i64
    b = call_indirect target8(1, 2, 3, 4, 5, 6, 7, 8) : (i64, i64, i64, i64, i64, i64, i64, i64) -> i64
|}, {|    !base7
    !base8
    !target7
    !target8
|}, "rax", "rax")
    else
      ("", "", {|    a = call @pick7(1, 2, 3, 4, 5, 6, 7)
    b = call @pick8(1, 2, 3, 4, 5, 6, 7, 8)
|}, "", "sa_f_pick7", "sa_f_pick8")
  in
  let m = parse (tables ^ {|@pick7(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64, g: i64) -> i64:
entry:
    return g
@pick8(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64, g: i64, h: i64) -> i64:
entry:
    return h
@main() -> i32:
entry:
|} ^ addresses ^ calls ^ cleanup ^ {|    !a
    !b
    return 0
|}) in
  let lines = List.map String.trim (String.split_on_char '\n' (Emit_asm.emit_asm m)) in
  let rec after_main = function
    | "sa_f_main:" :: body -> body
    | _ :: lines -> after_main lines
    | [] -> failwith "missing caller assembly"
  in
  let rec before_call label seen = function
    | line :: rest when line = "call " ^ label -> (List.rev seen, rest)
    | line :: rest -> before_call label (line :: seen) rest
    | [] -> failwith ("missing call to " ^ label)
  in
  let check_frame label expected lines =
    let before, after = before_call label [] lines in
    let actions = List.filter
      (function "push rax" | "sub rsp, 8" | "mov rax, 7" | "mov rax, 8" -> true
              | _ -> false)
      before
    in
    if actions <> expected then failwith ("wrong stack argument order or padding for " ^ label);
    match after with
    | "add rsp, 16" :: rest -> rest
    | _ -> failwith ("wrong argument cleanup for " ^ label)
  in
  if indirect &&
     not (List.mem ".quad sa_f_pick7" lines && List.mem ".quad sa_f_pick8" lines) then
    failwith "the immutable vtables are not bound to the known targets";
  let after_seven = check_frame first_fn ["sub rsp, 8"; "mov rax, 7"; "push rax"] (after_main lines) in
  ignore (check_frame second_fn ["mov rax, 8"; "push rax"; "mov rax, 7"; "push rax"] after_seven)

let () =
  let name, run =
    match Array.to_list Sys.argv with
    | [_; "inline-comment"] -> ("inline-comment", inline_comment)
    | [_; "numeric-boundary"] -> ("numeric-boundary", numeric_boundary)
    | [_; "qualified-numeric-defs"] -> ("qualified-numeric-defs", qualified_numeric_defs)
    | [_; "operator-spelled-register"] -> ("operator-spelled-register", operator_spelled_register)
    | [_; "signed-fptosi-i32"] -> ("signed-fptosi-i32", signed_fptosi_i32)
    | [_; "private-macro-temporary"] -> ("private-macro-temporary", private_macro_temporary)
    | [_; "duplicate-repeat"] -> ("duplicate-repeat", duplicate_repeat)
    | [_; "nested-byte-constant"] -> ("nested-byte-constant", nested_byte_constant)
    | [_; "nested-repeat-constant"] -> ("nested-repeat-constant", nested_repeat_constant)
    | [_; "direct-packed-constant-load"] ->
        ("direct-packed-constant-load", direct_packed_constant_load)
    | [_; "direct-constant-field-load"] -> ("direct-constant-field-load", direct_constant_field_load)
    | [_; "layout-dict-fields"] -> ("layout-dict-fields", layout_dict_fields)
    | [_; "layout-json-field-types"] -> ("layout-json-field-types", layout_json_field_types)
    | [_; "macro-module-call"] -> ("macro-module-call", macro_module_call)
    | [_; "explicit-macro-rest"] -> ("explicit-macro-rest", explicit_macro_rest)
    | [_; "macro-delimiter-comments"] -> ("macro-delimiter-comments", macro_delimiter_comments)
    | [_; "repeat-constructed-scalar-names"] ->
        ("repeat-constructed-scalar-names", repeat_constructed_scalar_names)
    | [_; "branch-ret-label"] -> ("branch-ret-label", branch_return_label)
    | [_; "scoped-source-labels"] -> ("scoped-source-labels", scoped_source_labels)
    | [_; "native-quoted-labels"] -> ("native-quoted-labels", native_quoted_labels)
    | [_; "ordinary-fallthrough"] -> ("ordinary-fallthrough", ordinary_fallthrough)
    | [_; "ordinary-counted-loop"] -> ("ordinary-counted-loop", ordinary_counted_loop)
    | [_; "loop-local-word-total"] -> ("loop-local-word-total", loop_local_word_total)
    | [_; "ordered-alias-signedness"] -> ("ordered-alias-signedness", ordered_alias_signedness)
    | [_; "ordered-explicit-width"] -> ("ordered-explicit-width", ordered_explicit_width)
    | [_; "comparison-after-integer-extension"] ->
        ("comparison-after-integer-extension", comparison_after_integer_extension)
    | [_; "block-local-integer-width"] -> ("block-local-integer-width", block_local_integer_width)
    | [_; "forward-join-integer-width"] -> ("forward-join-integer-width", forward_join_integer_width)
    | [_; "three-forward-predecessors"] -> ("three-forward-predecessors", three_forward_predecessors)
    | [_; "unicode-normalization"] -> ("unicode-normalization", unicode_normalization)
    | [_; "base64url-caller-buffer"] -> ("base64url-caller-buffer", base64url_caller_buffer)
    | [_; "base64-bulk-quanta"] -> ("base64-bulk-quanta", base64_bulk_quanta)
    | [_; "sign-extension-of-unsigned-input"] ->
        ("sign-extension-of-unsigned-input", sign_extension_of_unsigned_input)
    | [_; "copied-width-after-nested-join"] ->
        ("copied-width-after-nested-join", copied_width_after_nested_join)
    | [_; "selected-scalar-width"] -> ("selected-scalar-width", selected_scalar_width)
    | [_; "word-arithmetic-width"] -> ("word-arithmetic-width", word_arithmetic_width)
    | [_; "word-bitwise-result"] -> ("word-bitwise-result", word_bitwise_result)
    | [_; "in-range-local-fields"] -> ("in-range-local-fields", in_range_local_fields)
    | [_; "local-module-sidecars"] -> ("local-module-sidecars", local_module_sidecars)
    | [_; "conditional-layout-sidecar"] -> ("conditional-layout-sidecar", conditional_layout_sidecar)
    | [_; "native-target-local-import"] ->
        ("native-target-local-import", native_target_local_import)
    | [_; "module-header-comments"] -> ("module-header-comments", module_header_comments)
    | [_; "caller-owned-result-buffer"] ->
        ("caller-owned-result-buffer", caller_owned_result_buffer)
    | [_; "mixed-padded-layout-stride"] ->
        ("mixed-padded-layout-stride", mixed_padded_layout_stride)
    | [_; "normal-integer-division-and-remainder"] ->
        ("normal-integer-division-and-remainder", normal_integer_division_and_remainder)
    | [_; "caller-integer-across-two-calls"] ->
        ("caller-integer-across-two-calls", caller_integer_across_two_calls)
    | [_; "quoted-store-operand"] -> ("quoted-store-operand", quoted_store_operand)
    | [_; "annotated-text-pointer"] -> ("annotated-text-pointer", annotated_text_pointer)
    | [_; "stringify-literal-bytes"] -> ("stringify-literal-bytes", stringify_literal_bytes)
    | [_; "source-position-macros"] -> ("source-position-macros", source_position_macros)
    | [_; "atomic-rmw-declared-width"] -> ("atomic-rmw-declared-width", atomic_rmw_declared_width)
    | [_; "signed-local-cmpxchg"] -> ("signed-local-cmpxchg", signed_local_cmpxchg)
    | [_; "native-format-module-dependencies"] ->
        ("native-format-module-dependencies", native_format_module_dependencies)
    | [_; "native-fmt-bool-into"] -> ("native-fmt-bool-into", native_fmt_bool_into)
    | [_; "native-std-fmt-bool-contract"] ->
        ("native-std-fmt-bool-contract", native_std_fmt_bool_contract)
    | [_; "native-fmt-bytes-sizing"] ->
        ("native-fmt-bytes-sizing", native_fmt_bytes_sizing)
    | [_; "native-fixed-f64-output"] -> ("native-fixed-f64-output", native_fixed_f64_output)
    | [_; "native-shortest-f64-output"] ->
        ("native-shortest-f64-output", native_shortest_f64_output)
    | [_; "native-integer-checked-output"] ->
        ("native-integer-checked-output", native_integer_checked_output)
    | [_; "native-decimal-prefix-rounding"] ->
        ("native-decimal-prefix-rounding", native_decimal_prefix_rounding)
    | [_; "native-ipv4-text-parse"] -> ("native-ipv4-text-parse", native_ipv4_text_parse)
    | [_; "native-ipv6-fixed-ascii"] ->
        ("native-ipv6-fixed-ascii", native_ipv6_fixed_ascii)
    | [_; "native-read-byte-range"] ->
        ("native-read-byte-range", native_read_byte_range)
    | [_; "native-utf8-result-slots"] -> ("native-utf8-result-slots", native_utf8_result_slots)
    | [_; "native-packed-string-region"] ->
        ("native-packed-string-region", native_packed_string_region)
    | [_; "native-fmt-uppercase-hex"] -> ("native-fmt-uppercase-hex", native_fmt_uppercase_hex)
    | [_; "native-record-copy"] -> ("native-record-copy", native_record_copy)
    | [_; "native-container-module"] -> ("native-container-module", native_container_module)
    | [_; "native-owned-growvec"] -> ("native-owned-growvec", native_owned_growvec)
    | [_; "native-module-borrow-source"] ->
        ("native-module-borrow-source", native_module_borrow_source)
    | [_; "native-calendar-module-getters"] ->
        ("native-calendar-module-getters", native_calendar_module_getters)
    | [_; "iso-minute-preserves-seconds"] -> ("iso-minute-preserves-seconds", iso_minute_preserves_seconds)
    | [_; "local-float-bitcast-source"] -> ("local-float-bitcast-source", local_float_bitcast_source)
    | [_; "local-float-field-representation"] ->
        ("local-float-field-representation", local_float_field_representation)
    | [_; "verified-local-f64-vtable"] -> ("verified-local-f64-vtable", verified_local_f64_vtable)
    | [_; "verified-local-f64-vtable-values"] ->
        ("verified-local-f64-vtable-values", verified_local_f64_vtable_values)
    | [_; "vtable-callable-symbols"] -> ("vtable-callable-symbols", vtable_callable_symbols)
    | [_; "combined-stdout-helpers"] -> ("combined-stdout-helpers", combined_stdout_helpers)
    | [_; "native-main-exit-status"] -> ("native-main-exit-status", native_main_exit_status)
    | [_; "native-fallible-main-payload"] ->
        ("native-fallible-main-payload", native_fallible_main_payload)
    | [_; "native-program-arguments"] -> ("native-program-arguments", native_program_arguments)
    | [_; "native-exact-byte-key"] -> ("native-exact-byte-key", native_exact_byte_key)
    | [_; "readonly-utf8-bytes"] -> ("readonly-utf8-bytes", readonly_utf8_bytes)
    | [_; "readonly-integer-load-width"] ->
        ("readonly-integer-load-width", readonly_integer_load_width)
    | [_; "local-call-definition-argument"] ->
        ("local-call-definition-argument", local_call_definition_argument)
    | [_; "native-multipart-parse-admission"] ->
        ("native-multipart-parse-admission", native_multipart_parse_admission)
    | [_; "native-multipart-growing-records"] ->
        ("native-multipart-growing-records", native_multipart_growing_records)
    | [_; "native-math-hypot"] -> ("native-math-hypot", native_math_hypot)
    | [_; "native-math-atan2"] -> ("native-math-atan2", native_math_atan2)
    | [_; "native-math-atan"] -> ("native-math-atan", native_math_atan)
    | [_; "native-math-log2"] -> ("native-math-log2", native_math_log2)
    | [_; "native-math-log10"] -> ("native-math-log10", native_math_log10)
    | [_; "native-math-log"] -> ("native-math-log", native_math_log)
    | [_; "native-math-log1p"] -> ("native-math-log1p", native_math_log1p)
    | [_; "native-math-exp"] -> ("native-math-exp", native_math_exp)
    | [_; "native-math-expm1"] -> ("native-math-expm1", native_math_expm1)
    | [_; "native-math-tanh"] -> ("native-math-tanh", native_math_tanh)
    | [_; "native-math-hyperbolic-pair"] ->
        ("native-math-hyperbolic-pair", native_math_hyperbolic_pair)
    | [_; "native-math-circular-inverse"] -> ("native-math-circular-inverse", native_math_circular_inverse)
    | [_; "native-checked-i64"] -> ("native-checked-i64", native_checked_i64)
    | [_; "native-signed-power"] -> ("native-signed-power", native_signed_power)
    | [_; "native-f32-return-boundary"] ->
        ("native-f32-return-boundary", native_f32_return_boundary)
    | [_; "native-float-relations"] -> ("native-float-relations", native_float_relations)
    | [_; "native-f64-literal-cast"] -> ("native-f64-literal-cast", native_f64_literal_cast)
    | [_; "native-f64-register-cast"] -> ("native-f64-register-cast", native_f64_register_cast)
    | [_; "native-f64-to-integer-cast"] -> ("native-f64-to-integer-cast", native_f64_to_integer_cast)
    | [_; "native-complete-bytes-copy-out"] -> ("native-complete-bytes-copy-out", native_complete_bytes_copy_out)
    | [_; "native-shared-bytes-reservation"] -> ("native-shared-bytes-reservation", native_shared_bytes_reservation)
    | [_; "native-bounded-byte-replacement"] -> ("native-bounded-byte-replacement", native_bounded_byte_replacement)
    | [_; "native-growable-bytes-buffer"] -> ("native-growable-bytes-buffer", native_growable_bytes_buffer)
    | [_; "native-positive-power-fraction"] ->
        ("native-positive-power-fraction", native_positive_power_fraction)
    | [_; "signed-to-f32-rounds-at-conversion"] ->
        ("signed-to-f32-rounds-at-conversion", signed_to_f32_rounds_at_conversion)
    | [_; "unsigned-to-f64-rounds-once"] ->
        ("unsigned-to-f64-rounds-once", unsigned_to_f64_rounds_once)
    | [_; "decimal-exponent-in-mixed-call"] ->
        ("decimal-exponent-in-mixed-call", decimal_exponent_in_mixed_call)
    | [_; "branch-call-result-width"] ->
        ("branch-call-result-width", branch_call_result_width)
    | [_; "fallible-local-scalar-payload"] ->
        ("fallible-local-scalar-payload", fallible_local_scalar_payload)
    | [_; "local-stack-after-fallible"] ->
        ("local-stack-after-fallible", local_stack_after_fallible)
    | [_; "local-f64-call-result"] -> ("local-f64-call-result", local_f64_call_result)
    | [_; "mixed-stack-formal-width"] -> ("mixed-stack-formal-width", mixed_stack_formal_width)
    | [_; "integer-width-across-scalar-leaves"] ->
        ("integer-width-across-scalar-leaves", integer_width_across_scalar_leaves)
    | [_; "stack-argument-alignment"] ->
        ("stack-argument-alignment", stack_argument_alignment ~indirect:false)
    | [_; "indirect-stack-arguments"] ->
        ("indirect-stack-arguments", stack_argument_alignment ~indirect:true)
    | _ -> invalid_arg "choose a named ASM foundation test"
  in
  run ();
  Printf.printf "PASS %s\n%!" name
