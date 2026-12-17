(* JS backend for ocaml-sci (sunny-js segment, user order 2026-12-17:
   sa six-end paused, ocaml-sci concentrated, Sunny = js).

   Input is the existing flat IR ([Syntax.module_], "zero AST"): the
   same module the ASM backend and the interpreter consume.  No
   parallel pipeline: [bin/main.ml] [build-js] already loads, verifies
   (Referee) and hands the module here; this file only lowers it.

   Lowering model (deliberately small, loud on the rest):
   - One JS function per SA function with a body.  Labels become
     blocks of a [while]/[switch] state machine, so [jmp]/[br] keep
     their exact IR meaning without restructuring control flow.
   - Registers are JS locals.  Scalar values are JS numbers: i64/u64
     are exact up to 2^53 (disclosed limit of this first segment;
     wider exactness needs a BigInt value model).
   - Pointers are offsets into a 16 MiB linear memory ([Uint8Array]
     + [DataView], little-endian).  [@const] blobs and text literals
     are interned into it at startup; [alloc]/[stack_alloc] bump it
     (no free, mirroring the arena the ASM backend uses).  [load]/
     [store] go through the DataView at the instruction's type.
   - Ownership instructions ([borrow]/move/release/transfer) are
     no-ops: the Referee has already verified capabilities before
     emission, exactly as the interpreter treats them.
   - Externals: [sa_print_bytes]/[sys_print], [sa_std_println] and
     [sys_exit]/[sa_sys_exit] are provided (same small set the
     interpreter supports first); any other extern, and any IR form
     outside the supported set, fails loudly -- unsupported forms at
     emit time ([Emit_error] naming the instruction), unknown
     externs at run time -- never a silent fallback. *)

open Sa_types
open Syntax

exception Emit_error of string

let sanitize s =
  let b = Buffer.create (String.length s + 2) in
  String.iter
    (fun c ->
      if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
         || (c >= '0' && c <= '9') || c = '_' || c = '$'
      then Buffer.add_char b c
      else Buffer.add_char b '_')
    s;
  Buffer.contents b

let reg_name r = "r_" ^ sanitize r
let fn_name f = "f_" ^ sanitize f

let js_string s =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 0x20 || Char.code c >= 0x7f ->
          Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let runtime = {js|
const __mem = new Uint8Array(16 * 1024 * 1024);
const __dv = new DataView(__mem.buffer);
let __heap = 1024;
function __alloc(n) {
  n = Math.max(8, (Math.trunc(n) + 7) & ~7);
  const p = __heap;
  __heap += n;
  if (__heap > __mem.length) throw new Error("sa-js: out of memory");
  return p;
}
function __intern(bytes) {
  const p = __alloc(Math.max(1, bytes.length));
  __mem.set(bytes, p);
  return p;
}
const __decoder = new TextDecoder();
function __print(ptr, len) {
  const s = __decoder.decode(__mem.subarray(ptr, ptr + len));
  if (typeof process !== "undefined" && process.stdout) process.stdout.write(s);
  else console.log(s);
}
function __exit(code) {
  if (typeof process !== "undefined" && process.exit) process.exit(code | 0);
  throw new Error("sa-js: exit " + code);
}
function __panic(code, msg) {
  throw new Error("sa-js: panic " + code + (msg ? ": " + msg : ""));
}
let __fns = [];
function __call_indirect(fn, args) {
  const f = __fns[fn - 1];
  if (!f) throw new Error("sa-js: call_indirect target is not a function pointer");
  return f(...args);
}
function __sdiv(a, b) { if (b === 0) __panic(100, "division by zero"); return Math.trunc(a / b); }
function __srem(a, b) { if (b === 0) __panic(100, "division by zero"); return a % b; }
function __u(a) { return a < 0 ? a + 18446744073709551616 : a; }
function __udiv(a, b) { if (b === 0) __panic(100, "division by zero"); return Math.trunc(__u(a) / __u(b)); }
function __urem(a, b) { if (b === 0) __panic(100, "division by zero"); return __u(a) % __u(b); }
function __band(a, b) { return Number(BigInt(Math.trunc(a)) & BigInt(Math.trunc(b))); }
function __bor(a, b) { return Number(BigInt(Math.trunc(a)) | BigInt(Math.trunc(b))); }
function __bxor(a, b) { return Number(BigInt(Math.trunc(a)) ^ BigInt(Math.trunc(b))); }
function __bnot(a) { return Number(~BigInt(Math.trunc(a))); }
function __trunc(v, bits) {
  if (bits >= 64) return v;
  const m = 2 ** bits;
  let x = Math.trunc(v) % m;
  if (x < 0) x += m;
  return x;
}
function __sext(v, bits) {
  if (bits >= 64) return v;
  const x = __trunc(v, bits);
  return x >= 2 ** (bits - 1) ? x - 2 ** bits : x;
}
function __load(ptr, ty) {
  switch (ty) {
    case "i1": case "i8": return __dv.getInt8(ptr);
    case "u8": return __dv.getUint8(ptr);
    case "i16": return __dv.getInt16(ptr, true);
    case "u16": return __dv.getUint16(ptr, true);
    case "i32": return __dv.getInt32(ptr, true);
    case "u32": return __dv.getUint32(ptr, true);
    case "i64": return Number(__dv.getBigInt64(ptr, true));
    case "u64": case "ptr": return Number(__dv.getBigUint64(ptr, true));
    case "f32": return __dv.getFloat32(ptr, true);
    case "f64": return __dv.getFloat64(ptr, true);
    default: throw new Error("sa-js: load of unsupported type " + ty);
  }
}
function __store(ptr, ty, v) {
  switch (ty) {
    case "i1": case "i8": case "u8": __dv.setUint8(ptr, v); return;
    case "i16": case "u16": __dv.setUint16(ptr, v, true); return;
    case "i32": case "u32": __dv.setUint32(ptr, v, true); return;
    case "i64": __dv.setBigInt64(ptr, BigInt(Math.trunc(v)), true); return;
    case "u64": case "ptr": __dv.setBigUint64(ptr, BigInt(Math.trunc(__u(v))), true); return;
    case "f32": __dv.setFloat32(ptr, v, true); return;
    case "f64": __dv.setFloat64(ptr, v, true); return;
    default: throw new Error("sa-js: store of unsupported type " + ty);
  }
}
|js}

type ctx = {
  m : module_;
  const_addr : (string, string) Hashtbl.t; (* const name -> JS expr *)
  text_addr : (string, string) Hashtbl.t;
  mutable text_count : int;
  out : Buffer.t;
}

let emit ctx s = Buffer.add_string ctx.out s

let value_js ctx = function
  | Reg "null" -> "0"
  | Reg r ->
      (match Hashtbl.find_opt ctx.const_addr r with
       | Some e -> e
       | None -> reg_name r)
  | Const_ref name ->
      (match Hashtbl.find_opt ctx.const_addr name with
       | Some e -> e
       | None -> raise (Emit_error ("build-js: unknown @const '" ^ name ^ "'")))
  | Imm n | Imm_u n -> Int64.to_string n
  | Float_lit f ->
      if Float.is_nan f then "NaN"
      else if Float.is_infinite f then (if f > 0.0 then "Infinity" else "-Infinity")
      else Printf.sprintf "%.17g" f
  | Text_lit s ->
      (match Hashtbl.find_opt ctx.text_addr s with
       | Some e -> e
       | None ->
           let name = Printf.sprintf "__text%d" ctx.text_count in
           ctx.text_count <- ctx.text_count + 1;
           Hashtbl.replace ctx.text_addr s name;
           name)

let need_b op = function
  | Some v -> v
  | None ->
      raise (Emit_error ("build-js: op " ^ op_kind_name op ^ " missing operand"))

let op_js ctx dst op a b c target_ty =
  let a = value_js ctx a in
  let b () = value_js ctx (need_b op b) in
  let bits =
    match target_ty with Some t -> prim_type_bits t | None -> 64
  in
  let trunc e =
    if bits >= 64 then e else Printf.sprintf "__trunc(%s, %d)" e bits
  in
  let expr =
    match op with
    | Op_add -> trunc (Printf.sprintf "(%s + %s)" a (b ()))
    | Op_sub -> trunc (Printf.sprintf "(%s - %s)" a (b ()))
    | Op_mul -> trunc (Printf.sprintf "(%s * %s)" a (b ()))
    | Op_sdiv | Op_div -> trunc (Printf.sprintf "__sdiv(%s, %s)" a (b ()))
    | Op_udiv -> trunc (Printf.sprintf "__udiv(%s, %s)" a (b ()))
    | Op_srem | Op_rem -> trunc (Printf.sprintf "__srem(%s, %s)" a (b ()))
    | Op_urem -> trunc (Printf.sprintf "__urem(%s, %s)" a (b ()))
    | Op_neg -> trunc (Printf.sprintf "(-%s)" a)
    | Op_and -> trunc (Printf.sprintf "__band(%s, %s)" a (b ()))
    | Op_or -> trunc (Printf.sprintf "__bor(%s, %s)" a (b ()))
    | Op_xor -> trunc (Printf.sprintf "__bxor(%s, %s)" a (b ()))
    | Op_not -> trunc (Printf.sprintf "__bnot(%s)" a)
    | Op_shl ->
        trunc (Printf.sprintf "(%s * 2 ** (%s & 63))" a (b ()))
    | Op_lshr ->
        Printf.sprintf "Math.floor(__u(%s) / 2 ** (%s & 63))" a (b ())
    | Op_ashr | Op_shr ->
        trunc (Printf.sprintf "Math.floor(%s / 2 ** (%s & 63))" a (b ()))
    | Op_eq -> Printf.sprintf "(%s === %s ? 1 : 0)" a (b ())
    | Op_ne -> Printf.sprintf "(%s !== %s ? 1 : 0)" a (b ())
    | Op_slt | Op_lt -> Printf.sprintf "(%s < %s ? 1 : 0)" a (b ())
    | Op_sle -> Printf.sprintf "(%s <= %s ? 1 : 0)" a (b ())
    | Op_sgt | Op_gt -> Printf.sprintf "(%s > %s ? 1 : 0)" a (b ())
    | Op_sge -> Printf.sprintf "(%s >= %s ? 1 : 0)" a (b ())
    | Op_ult -> Printf.sprintf "(__u(%s) < __u(%s) ? 1 : 0)" a (b ())
    | Op_ule -> Printf.sprintf "(__u(%s) <= __u(%s) ? 1 : 0)" a (b ())
    | Op_ugt -> Printf.sprintf "(__u(%s) > __u(%s) ? 1 : 0)" a (b ())
    | Op_uge -> Printf.sprintf "(__u(%s) >= __u(%s) ? 1 : 0)" a (b ())
    | Op_fadd -> Printf.sprintf "(%s + %s)" a (b ())
    | Op_fsub -> Printf.sprintf "(%s - %s)" a (b ())
    | Op_fmul -> Printf.sprintf "(%s * %s)" a (b ())
    | Op_fdiv -> Printf.sprintf "(%s / %s)" a (b ())
    | Op_fneg -> Printf.sprintf "(-%s)" a
    | Op_fcmp_eq -> Printf.sprintf "(%s === %s ? 1 : 0)" a (b ())
    | Op_fcmp_ne -> Printf.sprintf "(%s !== %s ? 1 : 0)" a (b ())
    | Op_fcmp_lt -> Printf.sprintf "(%s < %s ? 1 : 0)" a (b ())
    | Op_fcmp_le -> Printf.sprintf "(%s <= %s ? 1 : 0)" a (b ())
    | Op_fcmp_gt -> Printf.sprintf "(%s > %s ? 1 : 0)" a (b ())
    | Op_fcmp_ge -> Printf.sprintf "(%s >= %s ? 1 : 0)" a (b ())
    | Op_trunc ->
        let signed =
          match target_ty with
          | Some (I1 | I8 | I16 | I32 | I64) -> true
          | _ -> false
        in
        if signed then Printf.sprintf "__sext(%s, %d)" a bits
        else Printf.sprintf "__trunc(%s, %d)" a bits
    | Op_zext -> a
    | Op_sext -> Printf.sprintf "__sext(%s, %d)" a bits
    | Op_fptosi -> trunc (Printf.sprintf "Math.trunc(%s)" a)
    | Op_sitofp | Op_uitofp | Op_fpext -> a
    | Op_fptrunc ->
        if target_ty = Some F32 then Printf.sprintf "Math.fround(%s)" a else a
    | Op_bitcast -> a
    | Op_ctsel ->
        let cond = a and x = b () in
        let y = value_js ctx (need_b op c) in
        Printf.sprintf "(%s ? %s : %s)" cond x y
    | Op_add_v128 | Op_sub_v128 | Op_mul_v128 | Op_shuffle_v128
    | Op_extract_lane | Op_insert_lane | Op_ctsel_mask ->
        raise
          (Emit_error
             ("build-js: unsupported op " ^ op_kind_name op
              ^ " (SIMD not in the js first segment)"))
  in
  Printf.sprintf "%s = %s;" (reg_name dst) expr

let unsupported body =
  raise
    (Emit_error
       ("build-js: unsupported instruction "
        ^ inst_kind_name (kind_tag body)
        ^ " (not in the js first segment)"))

let call_js ctx dst func args =
  let argv = List.map (fun a -> value_js ctx a.aval) args in
  let arg i =
    match List.nth_opt argv i with
    | Some v -> v
    | None ->
        raise (Emit_error ("build-js: call to " ^ func ^ " missing argument"))
  in
  let assign e =
    match dst with
    | Some d -> Printf.sprintf "%s = %s;" (reg_name d) e
    | None -> e ^ ";"
  in
  match find_sig ctx.m func with
  | Some s when has_body s ->
      assign (Printf.sprintf "%s(%s)" (fn_name func) (String.concat ", " argv))
  | _ ->
      (match func with
       | "sa_print_bytes" | "sys_print" ->
           Printf.sprintf "__print(%s, %s);" (arg 0) (arg 1)
       | "sa_std_println" ->
           Printf.sprintf "__print(%s, %s); __print(%s, 1); %s"
             (arg 0) (arg 1)
             (value_js ctx (Text_lit "\n"))
             (assign "0")
       | "sys_exit" | "sa_sys_exit" ->
           Printf.sprintf "__exit(%s);" (arg 0)
       | other ->
           Printf.sprintf
             "throw new Error(%s);"
             (js_string
                ("sa-js: unsupported extern '" ^ other
                 ^ "' (js first segment provides sa_print_bytes/sys_print, \
                    sa_std_println, sys_exit)")))

(* One instruction -> JS statement(s).  [jump] maps a label to the
   block index assignment; terminators return [true]. *)
let inst_js ctx jump body =
  match body with
  | Label _ -> ("", false)
  | Alloc { dst; size; stack = _ } ->
      (Printf.sprintf "%s = __alloc(%s);" (reg_name dst) (value_js ctx size),
       false)
  | Load { dst; base; offset; ty; is_take = _ } ->
      (Printf.sprintf "%s = __load(%s + %Ld, %s);"
         (reg_name dst) (reg_name base) offset
         (js_string (prim_type_name ty)),
       false)
  | Store { base; offset; value; ty } ->
      let ty = match ty with Some t -> t | None -> I64 in
      (Printf.sprintf "__store(%s + %Ld, %s, %s);"
         (reg_name base) offset (js_string (prim_type_name ty))
         (value_js ctx value),
       false)
  | Borrow { dst; src; mut = _ } ->
      (Printf.sprintf "%s = %s;" (reg_name dst) (reg_name src), false)
  | Move_inst _ | Release _ | Transfer _ -> ("", false)
  | Assign { dst; src } ->
      (Printf.sprintf "%s = %s;" (reg_name dst) (value_js ctx src), false)
  | Op { dst; op; a; b; c; target_ty } ->
      (op_js ctx dst op a b c target_ty, false)
  | Ptr_add { dst; base; off } ->
      (Printf.sprintf "%s = %s + %s;"
         (reg_name dst) (reg_name base) (value_js ctx off),
       false)
  | Jmp label -> (jump label, true)
  | Br { cond; then_label; else_label } ->
      (Printf.sprintf "if (%s) { %s } else { %s }"
         (reg_name cond) (jump then_label) (jump else_label),
       true)
  | Br_null { reg; null_label; notnull_label } ->
      (Printf.sprintf "if (!%s) { %s } else { %s }"
         (reg_name reg) (jump null_label) (jump notnull_label),
       true)
  | Call { dst; func; args } -> (call_js ctx dst func args, false)
  | Call_indirect { dst; fn; args; carried_sig = _ } ->
      (* Function values are 1-based indices into [__fns] (0 = null),
         the same values vtable consts store in their slots. *)
      let argv =
        String.concat ", " (List.map (fun a -> value_js ctx a.aval) args)
      in
      let call =
        Printf.sprintf "__call_indirect(%s, [%s])" (value_js ctx fn) argv
      in
      (match dst with
       | Some d -> (Printf.sprintf "%s = %s;" (reg_name d) call, false)
       | None -> (call ^ ";", false))
  | Try_op _ | Try_bare _ -> unsupported body
  | Early_return -> ("return 1;", true)
  | Panic code ->
      (Printf.sprintf "__panic(%s);" (value_js ctx code), true)
  | Panic_msg { code; msg; len } ->
      (match (msg, len) with
       | Some mv, Some lv ->
           (Printf.sprintf
              "__panic(%s, __decoder.decode(__mem.subarray(%s, %s + %s)));"
              (value_js ctx code) (value_js ctx mv) (value_js ctx mv)
              (value_js ctx lv),
            true)
       | _ -> (Printf.sprintf "__panic(%s);" (value_js ctx code), true))
  | Return None -> ("return 0;", true)
  | Return (Some v) ->
      (Printf.sprintf "return %s;" (value_js ctx v), true)
  | Raw_cast { dst; src } | Assume_safe { dst; src }
  | Assume_borrow { dst; src; mut = _ } ->
      (Printf.sprintf "%s = %s;" (reg_name dst) (reg_name src), false)
  | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
      (Printf.sprintf "__mem.copyWithin(%s, %s, %s + %s);"
         (value_js ctx dst) (value_js ctx src) (value_js ctx src)
         (value_js ctx n),
       false)
  | Memset { dst; val_byte; n } ->
      (Printf.sprintf "__mem.fill(%s, %s, %s + %s);"
         (value_js ctx val_byte) (value_js ctx dst) (value_js ctx dst)
         (value_js ctx n),
       false)
  | Atomic_load _ | Atomic_store _ | Cmpxchg _ | Atomic_rmw _ | Fence _
  | Va_op _ | Rdtsc _ | Native _ ->
      unsupported body

let collect_regs sig_ insts =
  let seen = Hashtbl.create 64 in
  let acc = ref [] in
  let add r =
    if r <> "null" && not (Hashtbl.mem seen r) then begin
      Hashtbl.replace seen r ();
      acc := r :: !acc
    end
  in
  List.iter (fun p -> add p.pname) sig_.params;
  Array.iter
    (fun inst ->
      match inst.body with
      | Alloc { dst; _ } | Load { dst; _ } | Borrow { dst; _ }
      | Assign { dst; _ } | Op { dst; _ } | Ptr_add { dst; _ }
      | Raw_cast { dst; _ } | Assume_safe { dst; _ }
      | Assume_borrow { dst; _ } ->
          add dst
      | Call { dst = Some dst; _ } -> add dst
      | Call_indirect { dst = Some dst; _ } -> add dst
      | _ -> ())
    insts;
  List.rev !acc

let emit_function ctx sig_ =
  let lo, hi = func_range ctx.m sig_ in
  let insts = Array.sub ctx.m.insts lo (hi - lo) in
  (* Split into label blocks; block 0 is the entry fallthrough. *)
  let blocks = ref [ [] ] in
  let label_block = Hashtbl.create 16 in
  Array.iter
    (fun inst ->
      match inst.body with
      | Label name ->
          blocks := [] :: !blocks;
          Hashtbl.replace label_block name (List.length !blocks - 1)
      | _ ->
          (match !blocks with
           | cur :: rest -> blocks := (inst :: cur) :: rest
           | [] -> ()))
    insts;
  let blocks =
    Array.of_list (List.rev_map List.rev !blocks)
  in
  (* Label indices were counted from the end while building; rebuild
     them against the final order by rescanning. *)
  Hashtbl.clear label_block;
  let bi = ref 0 in
  Array.iter
    (fun inst ->
      match inst.body with
      | Label name ->
          incr bi;
          Hashtbl.replace label_block name !bi
      | _ -> ())
    insts;
  let jump label =
    match Hashtbl.find_opt label_block label with
    | Some i -> Printf.sprintf "__pc = %d; break;" i
    | None ->
        raise
          (Emit_error
             ("build-js: jump to unknown label '" ^ label ^ "' in @"
              ^ sig_.fname))
  in
  let params =
    List.map (fun p -> reg_name p.pname) sig_.params
  in
  let regs =
    collect_regs sig_ insts
    |> List.filter (fun r ->
           not (List.exists (fun p -> p.pname = r) sig_.params))
  in
  emit ctx
    (Printf.sprintf "function %s(%s) {\n" (fn_name sig_.fname)
       (String.concat ", " params));
  if regs <> [] then
    emit ctx
      ("  let "
       ^ String.concat ", " (List.map (fun r -> reg_name r ^ " = 0") regs)
       ^ ";\n");
  emit ctx "  let __pc = 0;\n  for (;;) {\n    switch (__pc) {\n";
  Array.iteri
    (fun i block ->
      emit ctx (Printf.sprintf "      case %d: {\n" i);
      let terminated = ref false in
      List.iter
        (fun inst ->
          if not !terminated then begin
            let stmt, term = inst_js ctx jump inst.body in
            if stmt <> "" then emit ctx ("        " ^ stmt ^ "\n");
            if term then terminated := true
          end)
        block;
      if not !terminated then
        emit ctx (Printf.sprintf "        __pc = %d; break;\n" (i + 1));
      emit ctx "      }\n")
    blocks;
  emit ctx
    "      default: throw new Error(\"sa-js: bad pc \" + __pc);\n    }\n  }\n}\n"

let bytes_js s =
  let parts =
    List.init (String.length s) (fun i -> string_of_int (Char.code s.[i]))
  in
  "[" ^ String.concat "," parts ^ "]"

let emit_js m ~format =
  let ctx =
    {
      m;
      const_addr = Hashtbl.create 32;
      text_addr = Hashtbl.create 32;
      text_count = 0;
      out = Buffer.create 8192;
    }
  in
  (* Pre-scan text literals so their interned addresses exist before
     any function body references them. *)
  Array.iter
    (fun inst ->
      let scan_value = function
        | Text_lit s -> ignore (value_js ctx (Text_lit s))
        | _ -> ()
      in
      match inst.body with
      | Assign { src; _ } -> scan_value src
      | Op { a; b; c; _ } ->
          scan_value a;
          Option.iter scan_value b;
          Option.iter scan_value c
      | Call { args; _ } -> List.iter (fun a -> scan_value a.aval) args
      | Return (Some v) -> scan_value v
      | Store { value; _ } -> scan_value value
      | _ -> ())
    m.insts;
  ignore (value_js ctx (Text_lit "\n"));
  emit ctx
    "// Generated by ocaml-sci `sa build-js` (js backend, sunny-js).\n\
     // Values are JS numbers (i64/u64 exact to 2^53); pointers are\n\
     // offsets into a 16 MiB linear memory.\n\"use strict\";\n";
  emit ctx runtime;
  List.iter
    (fun c ->
      let name = "__const_" ^ sanitize c.cname in
      Hashtbl.replace ctx.const_addr c.cname name;
      if c.ckind = VTable then
        (* Slots hold function indices; filled after [__fns] exists. *)
        emit ctx (Printf.sprintf "let %s = 0;\n" name)
      else
        match c.crepeat_count with
        | Some n ->
            let rb = match c.crepeat_byte with Some b -> b | None -> 0 in
            emit ctx
              (Printf.sprintf
                 "const %s = (() => { const p = __alloc(%d); \
                  __mem.fill(%d, p, p + %d); __mem.set(new Uint8Array(%s), p); \
                  return p; })();\n"
                 name (String.length c.cbytes + n) rb
                 (String.length c.cbytes + n) (bytes_js c.cbytes))
        | None ->
            emit ctx
              (Printf.sprintf "const %s = __intern(new Uint8Array(%s));\n"
                 name (bytes_js c.cbytes)))
    m.consts;
  Hashtbl.iter
    (fun s name ->
      emit ctx
        (Printf.sprintf
           "const %s = __intern(new TextEncoder().encode(%s));\n" name
           (js_string s)))
    ctx.text_addr;
  let bodies = List.filter has_body m.sigs in
  List.iter (emit_function ctx) bodies;
  emit ctx
    ("__fns = ["
     ^ String.concat ", " (List.map (fun s -> fn_name s.fname) bodies)
     ^ "];\n");
  List.iter
    (fun c ->
      if c.ckind = VTable then begin
        let name = "__const_" ^ sanitize c.cname in
        emit ctx
          (Printf.sprintf "%s = __alloc(%d);\n" name
             (8 * max 1 (List.length c.vtable_slots)));
        List.iteri
          (fun idx (_slot, fname) ->
            let fn_idx =
              let rec find i = function
                | [] ->
                    raise
                      (Emit_error
                         ("build-js: vtable slot names unknown function @"
                          ^ fname))
                | s :: _ when s.fname = fname -> i + 1
                | _ :: rest -> find (i + 1) rest
              in
              find 0 bodies
            in
            emit ctx
              (Printf.sprintf "__store(%s + %d, \"ptr\", %d);\n" name
                 (8 * idx) fn_idx))
          c.vtable_slots
      end)
    m.consts;
  let has_main =
    List.exists (fun s -> s.fname = "main" && has_body s) m.sigs
  in
  (match format with
   | `Esm ->
       List.iter
         (fun s ->
           if s.fkind = Exported || s.fname = "main" then
             emit ctx
               (Printf.sprintf "export { %s as %s };\n" (fn_name s.fname)
                  (sanitize s.fname)))
         bodies
   | `Cjs ->
       emit ctx "module.exports = {";
       emit ctx
         (String.concat ", "
            (List.filter_map
               (fun s ->
                 if s.fkind = Exported || s.fname = "main" then
                   Some
                     (Printf.sprintf "%s: %s" (sanitize s.fname)
                        (fn_name s.fname))
                 else None)
               bodies));
       emit ctx "};\n");
  if has_main then
    (match format with
     | `Esm ->
         emit ctx
           "if (typeof process !== \"undefined\" && process.argv && \
            process.argv[1] && \
            import.meta.url.endsWith(process.argv[1].split(\"/\").pop())) {\n\
            \  __exit(f_main());\n}\n"
     | `Cjs ->
         emit ctx
           "if (typeof require !== \"undefined\" && typeof module !== \
            \"undefined\" && require.main === module) {\n\
            \  __exit(f_main());\n}\n");
  Buffer.contents ctx.out
