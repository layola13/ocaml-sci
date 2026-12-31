(* rust2rattle: Sla_ast.program -> .rt source printer.
   First batch: module/struct/enum/fn/impl/const/alias decls,
   let mut mapping, use mapping (recovered by the pre-scan in
   R2r_convert, since the SLA parser records and skips [use]),
   derive stripped from the AST and re-registered from the
   pre-scan, unsupported constructs rejected loudly with
   file:line.  The output dialect is Rattle .rt, which is
   Rust-shaped: [let mut] stays [let mut], immutable [let]
   stays [let] (the SLA-internal let/const mapping is undone
   here: AST [Let] came from [let mut], [Let_const] from
   [let]). *)

open Sla_ast

exception Unsupported of Sla_error.span * string

let unsupported span msg = raise (Unsupported (span, msg))

let trim = String.trim

(* ---- registry filled by R2r_convert's source pre-scan ---- *)

type registry = {
  (* struct/enum name -> derive names in written order *)
  derives : (string, string list) Hashtbl.t;
  (* (type name, trait path) pairs for [impl Trait for Type] *)
  trait_impls : (string * string) list ref;
  (* mapped [use] lines to emit at the top, in source order *)
  use_lines : string list ref;
  (* [pub mod name;] / [mod name;] declarations, in order *)
  mod_decls : string list ref;
  (* names declared [pub] at top level (struct/enum/const/alias);
     the AST only records [pub] on functions *)
  pub_names : (string, unit) Hashtbl.t;
  (* restricted visibility by decl name: [pub(crate)] /
     [pub(super)] / [pub(in path)], re-emitted verbatim
     (Rattle accepts all three forms; widening to [pub]
     would change the public API surface) *)
  vis_names : (string, string) Hashtbl.t;
  (* restricted visibility of a fn, by its source line *)
  fn_vis : (int, string) Hashtbl.t;
  (* attributes to re-emit before the item starting on a
     source line (repr/non_exhaustive/inline/cold/
     track_caller/must_use/allow/default/...), in order *)
  line_attrs : (int, string list) Hashtbl.t;
  (* [const fn] by source line (the AST drops [const]) *)
  fn_const : (int, unit) Hashtbl.t;
  (* pub field names per struct: struct -> field -> visibility
     text ([pub] / [pub(crate)] / ...) *)
  pub_fields : (string, (string, string) Hashtbl.t) Hashtbl.t;
  (* warnings to report (derive stripped etc.), file:line text *)
  notes : string list ref;
  (* lines containing [as usize] / [as isize]: the AST prim
     type erases usize->u64 and isize->i64, so the pre-scan
     registers cast sites by line and the printer restores
     the written cast target (counted per line) *)
  (* verbatim macro items hoisted to module level
     (thread_local! blocks), in source order *)
  macro_items : string list ref;
  usize_cast_lines : (int, int) Hashtbl.t;
  isize_cast_lines : (int, int) Hashtbl.t;
}

let make_registry () =
  { derives = Hashtbl.create 16;
    trait_impls = ref [];
    use_lines = ref [];
    mod_decls = ref [];
    pub_names = Hashtbl.create 16;
    vis_names = Hashtbl.create 16;
    fn_vis = Hashtbl.create 16;
    line_attrs = Hashtbl.create 16;
    fn_const = Hashtbl.create 16;
    pub_fields = Hashtbl.create 16;
    notes = ref [];
    macro_items = ref [];
    usize_cast_lines = Hashtbl.create 16;
    isize_cast_lines = Hashtbl.create 16 }

(* enum variant shapes from the program being printed:
   (enum, variant) -> is_struct_variant.  The AST pattern node
   carries binding names only, so the printer needs the decl
   to choose [Rect { w, h }] over [Rect(w, h)]. *)
let variant_struct : (string * string, bool) Hashtbl.t =
  Hashtbl.create 32

let current_registry : registry option ref = ref None

(* type names declared by the program being printed *)
let declared_types : (string, unit) Hashtbl.t = Hashtbl.create 32

(* ---- types ---- *)

let prim_name = function
  | Sa_types.Void -> "()"
  | Sa_types.I1 -> "bool"
  | Sa_types.I8 -> "i8" | Sa_types.I16 -> "i16"
  | Sa_types.I32 -> "i32" | Sa_types.I64 -> "i64"
  | Sa_types.U8 -> "u8" | Sa_types.U16 -> "u16"
  | Sa_types.U32 -> "u32" | Sa_types.U64 -> "u64"
  | Sa_types.F32 -> "f32" | Sa_types.F64 -> "f64"
  | Sa_types.Ptr -> "String"
  | Sa_types.Blob_handle -> "u64"
  | Sa_types.V128 -> "u128"

let rec ty_str span = function
  | Prim p -> prim_name p
  | Raw_ptr -> "*mut u8"
  | Array_ty (elem, n) -> Printf.sprintf "[%s; %d]" (ty_str span elem) n
  | Struct_ty name | Enum_ty name | Ty_var name ->
      (* the AST keeps only the last path segment of a type;
         [fmt::Arguments] (format_args! parameter type) has
         no prelude name in Rattle, restore its full path
         unless the program declares its own [Arguments] *)
      if name = "Arguments" && not (Hashtbl.mem declared_types name)
      then "std::fmt::Arguments"
      else name
  | Vec_ty elem -> Printf.sprintf "Vec<%s>" (ty_str span elem)
  | Slice_ty elem -> Printf.sprintf "[%s]" (ty_str span elem)
  | Ref_ty elem -> "&" ^ ty_str span elem
  | Mut_ref_ty elem -> "&mut " ^ ty_str span elem
  | Box_ty elem -> Printf.sprintf "Box<%s>" (ty_str span elem)
  | Refcell_ty elem -> Printf.sprintf "RefCell<%s>" (ty_str span elem)
  | Rc_ty (kind, elem) ->
      Printf.sprintf "%s<%s>" (rc_kind_name kind) (ty_str span elem)
  | Generic_ty (name, args) ->
      Printf.sprintf "%s<%s>" name
        (String.concat ", " (List.map (ty_str span) args))
  | Map_ty (Hash, _) -> "std::collections::HashMap<String, i32>"
  | Map_ty (Btree, _) -> "std::collections::BTreeMap<String, i32>"
  | Set_ty (Hash, _) -> "std::collections::HashSet<String>"
  | Set_ty (Btree, _) -> "std::collections::BTreeSet<String>"
  | Closure_ty (params, ret) ->
      Printf.sprintf "fn(%s) -> %s"
        (String.concat ", " (List.map (ty_str span) params))
        (ty_str span ret)
  | Iter_ty _ | Future_ty _ | Task_ty _ ->
      unsupported span "iterator/future/task type not supported in rust2rattle first batch"

(* Parameter type: undo the parser's borrow unwrapping.
   [pref] params carry the pointee in [pty] (or a Ref_ty);
   [&str] params are Prim Ptr with [pstr]. *)
let param_ty_str span (p : param) =
  if p.pstr then "&str"
  else if p.pmut then
    "&mut "
    ^ (match p.pty with Mut_ref_ty t -> ty_str span t | t -> ty_str span t)
  else if p.pref then
    "&"
    ^ (match p.pty with Ref_ty t -> ty_str span t | t -> ty_str span t)
  else ty_str span p.pty

(* ---- expressions ---- *)

let binop_str = function
  | Add -> "+" | Sub -> "-" | Mul -> "*" | Div -> "/" | Rem -> "%"
  | Eq -> "==" | Ne -> "!=" | Lt -> "<" | Le -> "<=" | Gt -> ">"
  | Ge -> ">=" | And -> "&&" | Or -> "||"
  | Bit_and -> "&" | Bit_or -> "|" | Bit_xor -> "^"
  | Shl -> "<<" | Shr -> ">>"

(* Precedence levels for parenthesization (Rust-shaped). *)
let binop_prec = function
  | Or -> 1 | And -> 2
  | Eq | Ne | Lt | Le | Gt | Ge -> 3
  | Bit_or -> 4 | Bit_xor -> 5 | Bit_and -> 6
  | Shl | Shr -> 7 | Add | Sub -> 8 | Mul | Div | Rem -> 9

let escape_string s =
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
       | '\000' -> Buffer.add_string b "\\0"
       | c when Char.code c < 0x20 ->
           Buffer.add_string b (Printf.sprintf "\\u{%x}" (Char.code c))
       | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let float_str f =
  if Float.is_nan f then "f64::NAN"
  else if Float.is_infinite f then
    if f > 0.0 then "f64::INFINITY" else "f64::NEG_INFINITY"
  else
    let s = Printf.sprintf "%.17g" f in
    (* keep it a float literal *)
    if String.contains s '.' || String.contains s 'e' then s
    else s ^ ".0"

let indent_str n = String.make (n * 4) ' '

let rec expr_str ind prec (e : expr) : string =
  let wrap p s = if p < prec then "(" ^ s ^ ")" else s in
  match e.edesc with
  | Int_lit (lexeme, suffix) ->
      lexeme
      ^ (match suffix with
         | Some p -> prim_name p
         | None -> "")
  | Float_lit (f, suffix) ->
      float_str f
      ^ (match suffix with
         | Some Sa_types.F32 -> "f32"
         | Some Sa_types.F64 -> "f64"
         | _ -> "")
  | String_lit s -> escape_string s
  | Bool_lit b -> if b then "true" else "false"
  | Ident name -> name
  | Call ("__r2r_none_str", []) -> "None::<&str>"
  | Call (name, args) ->
      (* the parser lowers bang macros to plain calls; restore
         the [!] for the known std macro surface.  Macros the
         parser does not know (write!/assert_eq!/...) are
         renamed by the pre-scan to [__r2r_<name>] placeholder
         calls and restored here verbatim. *)
      let name, bang =
        if
          String.length name > 6
          && String.sub name 0 6 = "__r2r_"
        then (String.sub name 6 (String.length name - 6), "!")
        else if
          List.mem name
            [ "println"; "print"; "eprintln"; "eprint"; "format";
              "vec"; "assert"; "assert_eq"; "assert_ne"; "panic";
              "write"; "writeln"; "todo"; "unimplemented" ]
        then (name, "!")
        else (name, "")
      in
      Printf.sprintf "%s%s(%s)" name bang
        (String.concat ", " (List.map (expr_str ind 0) args))
  | Binary (op, a, b) ->
      let p = binop_prec op in
      wrap p
        (Printf.sprintf "%s %s %s" (expr_str ind p a) (binop_str op)
           (expr_str ind (p + 1) b))
  | Unary (Neg, a) -> wrap 10 ("-" ^ expr_str ind 10 a)
  | Unary (Not, a) -> wrap 10 ("!" ^ expr_str ind 10 a)
  | Unary (Bit_not, a) -> wrap 10 ("!" ^ expr_str ind 10 a)
  | If_expr ({ edesc = Bool_lit true; _ }, then_b, None) ->
      (* parser desugar shape (vec![...]): [if true { ... }]
         without else is unit-typed in Rattle; emit the
         block alone *)
      block_str ind then_b
  | If_expr (cond, then_b, else_b) ->
      let s =
        Printf.sprintf "if %s %s" (expr_str ind 0 cond)
          (block_str ind then_b)
      in
      let s =
        match else_b with
        | Some b -> s ^ " else " ^ block_str ind b
        | None -> s
      in
      wrap 0 s
  | Array_lit elems ->
      Printf.sprintf "[%s]"
        (String.concat ", " (List.map (expr_str ind 0) elems))
  | Array_repeat (v, n) ->
      Printf.sprintf "[%s; %d]" (expr_str ind 0 v) n
  | Index (target, idx) ->
      Printf.sprintf "%s[%s]" (expr_str ind 11 target)
        (expr_str ind 0 idx)
  | Struct_lit (name, fields, base) ->
      let fs =
        List.map
          (fun (fname, fe) ->
             if fe.edesc = Ident fname then fname
             else Printf.sprintf "%s: %s" fname (expr_str ind 0 fe))
          fields
      in
      let fs =
        match base with
        | Some b -> fs @ [ ".." ^ expr_str ind 0 b ]
        | None -> fs
      in
      Printf.sprintf "%s { %s }" name (String.concat ", " fs)
  | Enum_lit (ename, vname, fields) ->
      let path = ename ^ "::" ^ vname in
      if fields = [] then path
      else if List.for_all (fun (n, _) -> n = "0" || n = "1" || n = "2" || n = "3" || n = "4" || n = "5" || n = "6" || n = "7") fields then
        Printf.sprintf "%s(%s)" path
          (String.concat ", "
             (List.map (fun (_, fe) -> expr_str ind 0 fe) fields))
      else
        Printf.sprintf "%s { %s }" path
          (String.concat ", "
             (List.map
                (fun (fname, fe) ->
                   Printf.sprintf "%s: %s" fname (expr_str ind 0 fe))
                fields))
  | Field (target, fname) ->
      Printf.sprintf "%s.%s" (expr_str ind 11 target) fname
  | Method_call (recv, mname, args) ->
      Printf.sprintf "%s.%s(%s)" (expr_str ind 11 recv) mname
        (String.concat ", " (List.map (expr_str ind 0) args))
  | Assoc_call (tname, fname, args) ->
      (* associated constants (Vec3::ZERO, Vec3::X) parse as
         zero-arg assoc calls; restore the bare path *)
      let is_const_name =
        args = []
        && String.length fname > 0
        && (let c = fname.[0] in c >= 'A' && c <= 'Z')
        && String.for_all
             (fun c ->
                (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
                || c = '_')
             fname
      in
      if is_const_name then tname ^ "::" ^ fname
      else
        Printf.sprintf "%s::%s(%s)" tname fname
          (String.concat ", " (List.map (expr_str ind 0) args))
  | Match_expr (scrut, arms) ->
      let arm_str (arm : match_arm) =
        let guard =
          match arm.guard with
          | Some g -> " if " ^ expr_str (ind + 1) 0 g
          | None -> ""
        in
        Printf.sprintf "%s%s%s => %s" (indent_str (ind + 1))
          (pattern_str arm.pat) guard (block_str (ind + 1) arm.body)
      in
      Printf.sprintf "match %s {\n%s\n%s}" (expr_str ind 0 scrut)
        (String.concat ",\n" (List.map arm_str arms))
        (indent_str ind)
  | Cast (a, ty) ->
      let ty_name =
        let restore tbl prim written =
          match !current_registry with
          | Some reg when ty = Prim prim ->
              let t = tbl reg in
              (match Hashtbl.find_opt t e.espan.line with
               | Some n when n > 0 ->
                   Hashtbl.replace t e.espan.line (n - 1);
                   written
               | _ -> ty_str e.espan ty)
          | _ -> ty_str e.espan ty
        in
        match ty with
        | Prim Sa_types.U64 ->
            restore (fun r -> r.usize_cast_lines) Sa_types.U64 "usize"
        | Prim Sa_types.I64 ->
            restore (fun r -> r.isize_cast_lines) Sa_types.I64 "isize"
        | _ -> ty_str e.espan ty
      in
      wrap 10
        (Printf.sprintf "%s as %s" (expr_str ind 10 a) ty_name)
  | Ref a -> wrap 10 ("&" ^ expr_str ind 10 a)
  | Ref_mut a -> wrap 10 ("&mut " ^ expr_str ind 10 a)
  | Borrow a -> expr_str ind prec a
  | Deref a -> wrap 10 ("*" ^ expr_str ind 10 a)
  | Try a -> Printf.sprintf "%s?" (expr_str ind 11 a)
  | Closure (params, body) ->
      let ps =
        String.concat ", "
          (List.map
             (fun (cp : closure_param) ->
                match cp.cpty with
                | Some t ->
                    Printf.sprintf "%s: %s" cp.cpname
                      (ty_str e.espan t)
                | None -> cp.cpname)
             params)
      in
      Printf.sprintf "|%s| %s" ps (expr_str ind 0 body)
  | Apply (f, args) ->
      Printf.sprintf "(%s)(%s)" (expr_str ind 0 f)
        (String.concat ", " (List.map (expr_str ind 0) args))
  | Generic_call (name, targs, args) ->
      Printf.sprintf "%s::<%s>(%s)" name
        (String.concat ", " (List.map (ty_str e.espan) targs))
        (String.concat ", " (List.map (expr_str ind 0) args))
  | Generic_struct_lit (name, targs, fields, base) ->
      let fs =
        List.map
          (fun (fname, fe) ->
             Printf.sprintf "%s: %s" fname (expr_str ind 0 fe))
          fields
      in
      let fs =
        match base with
        | Some b -> fs @ [ ".." ^ expr_str ind 0 b ]
        | None -> fs
      in
      Printf.sprintf "%s::<%s> { %s }" name
        (String.concat ", " (List.map (ty_str e.espan) targs))
        (String.concat ", " fs)
  | Generic_enum_lit (ename, targs, vname, fields) ->
      let path =
        Printf.sprintf "%s::<%s>::%s" ename
          (String.concat ", " (List.map (ty_str e.espan) targs))
          vname
      in
      if fields = [] then path
      else
        Printf.sprintf "%s(%s)" path
          (String.concat ", "
             (List.map (fun (_, fe) -> expr_str ind 0 fe) fields))
  | Some_ctor a -> Printf.sprintf "Some(%s)" (expr_str ind 0 a)
  | None_ctor -> "None"
  | Ok_ctor a -> Printf.sprintf "Ok(%s)" (expr_str ind 0 a)
  | Err_ctor a -> Printf.sprintf "Err(%s)" (expr_str ind 0 a)
  | Unsafe_expr b -> "unsafe " ^ block_str ind b
  | Switch_expr _ ->
      unsupported e.espan "switch expression not supported in rust2rattle first batch"
  | Await _ ->
      unsupported e.espan "await not supported (async excluded)"
  | Opt_chain _ ->
      unsupported e.espan "optional chaining ?. not supported in rust2rattle first batch"
  | Go_spawn _ ->
      unsupported e.espan "go spawn not supported in rust2rattle first batch"
  | Nullish _ ->
      unsupported e.espan "nullish ?? not supported in rust2rattle first batch"

and pattern_str (p : pattern) : string =
  match p.pdesc with
  | PWildcard -> "_"
  | PNone -> "None"
  | PSome names -> Printf.sprintf "Some(%s)" (String.concat ", " names)
  | POk names -> Printf.sprintf "Ok(%s)" (String.concat ", " names)
  | PErr names -> Printf.sprintf "Err(%s)" (String.concat ", " names)
  | PEnum (ename, vname, names) ->
      if names = [] then ename ^ "::" ^ vname
      else if
        match Hashtbl.find_opt variant_struct (ename, vname) with
        | Some true -> true
        | _ -> false
      then
        Printf.sprintf "%s::%s { %s }" ename vname
          (String.concat ", " names)
      else
        Printf.sprintf "%s::%s(%s)" ename vname
          (String.concat ", " names)
  | PGenericEnum (ename, targs, vname, names) ->
      Printf.sprintf "%s::<%s>::%s(%s)" ename
        (String.concat ", " (List.map (ty_str p.pspan) targs))
        vname (String.concat ", " names)

and stmt_str ind (s : stmt) : string =
  let pad = indent_str ind in
  match s.sdesc with
  | Let (name, ty, init) ->
      (* AST Let = Rust [let mut] under rattle_compat *)
      pad ^ "let mut " ^ name
      ^ (match ty with
         | Some t -> ": " ^ ty_str s.sspan t
         | None -> "")
      ^ " = " ^ expr_str ind 0 init ^ ";"
  | Let_const (name, ty, init) ->
      (* AST Let_const = Rust immutable [let] *)
      pad ^ "let " ^ name
      ^ (match ty with
         | Some t -> ": " ^ ty_str s.sspan t
         | None -> "")
      ^ " = " ^ expr_str ind 0 init ^ ";"
  | Place_assign (place, None, value) ->
      pad ^ expr_str ind 0 place ^ " = " ^ expr_str ind 0 value ^ ";"
  | Place_assign (place, Some op, value) ->
      pad ^ expr_str ind 0 place ^ " " ^ binop_str op ^ "= "
      ^ expr_str ind 0 value ^ ";"
  | Return None -> pad ^ "return;"
  | Return (Some e) -> pad ^ "return " ^ expr_str ind 0 e ^ ";"
  | Expr_stmt e ->
      let needs_semi =
        match e.edesc with
        | If_expr _ | Match_expr _ | Unsafe_expr _ -> false
        | _ -> true
      in
      pad ^ expr_str ind 0 e ^ (if needs_semi then ";" else "")
  | Block_stmt b -> pad ^ block_str ind b
  | While (cond, body) ->
      pad ^ "while " ^ expr_str ind 0 cond ^ " " ^ block_str ind body
  | For (var, start, stop, body) ->
      (* AST For is the exclusive range form; the parser
         desugars other iterables before this node *)
      pad ^ "for " ^ var ^ " in " ^ expr_str ind 0 start ^ ".."
      ^ expr_str ind 0 stop ^ " " ^ block_str ind body
  | Break -> pad ^ "break;"
  | Continue -> pad ^ "continue;"
  | Defer _ ->
      unsupported s.sspan "defer not supported in rust2rattle first batch"
  | For_keys _ ->
      unsupported s.sspan "for-keys iteration not supported in rust2rattle first batch"
  | Arena_block _ ->
      unsupported s.sspan "arena block not supported in rust2rattle first batch"
  | Nullish_assign _ ->
      unsupported s.sspan "??= not supported in rust2rattle first batch"
  | Handle_fails _ | Select_stmt _ | Using_stmt _ ->
      unsupported s.sspan "SLA-only statement not supported in rust2rattle"

and block_str ind (b : block) : string =
  let lines = List.map (stmt_str (ind + 1)) b.stmts in
  let lines =
    match b.tail with
    | Some e -> lines @ [ indent_str (ind + 1) ^ expr_str (ind + 1) 0 e ]
    | None -> lines
  in
  if lines = [] then "{}"
  else
    "{\n" ^ String.concat "\n" lines ^ "\n" ^ indent_str ind ^ "}"

(* ---- declarations ---- *)

let tparams_str = function
  | [] -> ""
  | ps -> "<" ^ String.concat ", " ps ^ ">"

let derive_line reg name =
  match Hashtbl.find_opt reg.derives name with
  | Some (_ :: _ as names) ->
      Printf.sprintf "#[derive(%s)]\n" (String.concat ", " names)
  | _ -> ""

let pub_prefix reg name =
  match Hashtbl.find_opt reg.vis_names name with
  | Some vis -> vis ^ " "
  | None -> if Hashtbl.mem reg.pub_names name then "pub " else ""

(* Registered attributes for the item starting on [line],
   one per line at indent [ind], each newline-terminated. *)
let attrs_line reg ind line =
  match Hashtbl.find_opt reg.line_attrs line with
  | Some (_ :: _ as attrs) ->
      String.concat ""
        (List.map (fun a -> indent_str ind ^ a ^ "\n") attrs)
  | _ -> ""

let func_str ind reg (f : func_decl) (self : self_kind) : string =
  if f.is_async then
    unsupported f.fspan "async fn not supported (async excluded)";
  if f.is_extern || f.is_proto then
    unsupported f.fspan "extern fn not supported in rust2rattle first batch";
  let self_param =
    match self with
    | No_self -> []
    | Self_copy -> [ "self" ]
    | Self_ref -> [ "&self" ]
    | Self_mut -> [ "&mut self" ]
  in
  let params =
    self_param
    @ List.map
        (fun (p : param) ->
           Printf.sprintf "%s: %s" p.pname (param_ty_str f.fspan p))
        f.params
  in
  let ret =
    match f.ret_ty with
    | Prim Sa_types.Void -> ""
    | Mut_ref_ty _ ->
        unsupported f.fspan
          "&mut return not supported (frozen; symplect3d has none)"
    | t -> " -> " ^ ty_str f.fspan t
  in
  let vis =
    match Hashtbl.find_opt reg.fn_vis f.fspan.line with
    | Some v -> v ^ " "
    | None -> if f.fpub then "pub " else ""
  in
  let const_kw =
    if Hashtbl.mem reg.fn_const f.fspan.line then "const " else ""
  in
  Printf.sprintf "%s%s%s%sfn %s%s(%s)%s %s"
    (attrs_line reg ind f.fspan.line) (indent_str ind) vis const_kw
    f.fname (tparams_str f.ftparams)
    (String.concat ", " params) ret (block_str ind f.body)

let is_derive_marker (i : impl_decl) =
  List.exists
    (fun (f, _) ->
       let n = f.fname in
       String.length n > 9 && String.sub n 0 9 = "__derive_")
    i.imethods

let decl_str reg (d : decl) : string option =
  match d with
  | Func f -> Some (func_str 0 reg f No_self)
  | Struct s ->
      if s.sunion then
        unsupported s.sspan "union not supported in rust2rattle first batch";
      if s.sopaque then
        unsupported s.sspan "opaque struct not supported in rust2rattle first batch";
      let pub_fields =
        match Hashtbl.find_opt reg.pub_fields s.sname with
        | Some t -> t
        | None -> Hashtbl.create 1
      in
      let fields =
        List.map
          (fun (fname, fty) ->
             Printf.sprintf "    %s%s: %s,"
               (match Hashtbl.find_opt pub_fields fname with
                | Some vis -> vis ^ " "
                | None -> "")
               fname (ty_str s.sspan fty))
          s.sfields
      in
      Some
        (attrs_line reg 0 s.sspan.line ^ derive_line reg s.sname
         ^ pub_prefix reg s.sname ^ "struct "
         ^ s.sname ^ tparams_str s.stparams ^ " {\n"
         ^ String.concat "\n" fields ^ "\n}")
  | Enum e ->
      let variant_str (v : enum_variant) =
        (* explicit discriminants are semantic (repr(u8) enums
           are cast [v as u8]); the AST carries them in vdisc *)
        let disc =
          match v.vdisc with
          | Some d -> Printf.sprintf " = %Ld" d
          | None -> ""
        in
        let body =
          if v.vfields = [] then "    " ^ v.vname ^ disc ^ ","
          else if v.vtuple then
            Printf.sprintf "    %s(%s)%s," v.vname
              (String.concat ", "
                 (List.map (fun (_, t) -> ty_str v.vspan t) v.vfields))
              disc
          else
            Printf.sprintf "    %s { %s }%s," v.vname
              (String.concat ", "
                 (List.map
                    (fun (fname, fty) ->
                       Printf.sprintf "%s: %s" fname
                         (ty_str v.vspan fty))
                    v.vfields))
              disc
        in
        attrs_line reg 1 v.vspan.line ^ body
      in
      Some
        (attrs_line reg 0 e.espan.line ^ derive_line reg e.ename
         ^ pub_prefix reg e.ename ^ "enum "
         ^ e.ename ^ tparams_str e.etparams ^ " {\n"
         ^ String.concat "\n" (List.map variant_str e.evariants)
         ^ "\n}")
  | Impl i ->
      if is_derive_marker i then
        (* derive synthesis markers: stripped; the derive itself
           is re-registered from the pre-scan and re-emitted as
           #[derive(...)] on the type *)
        None
      else
        (* the parser mangles trait-impl methods as
           [__bt_dyn_<Trait>_<method>] plus a [__marker] and
           [__slabob_assoc_<Name>] associated-type stubs;
           inherent impls keep plain names.  Only a mangled
           impl consumes a trait registration. *)
        let is_trait_impl =
          List.exists
            (fun (f, _) ->
               String.length f.fname > 9
               && String.sub f.fname 0 9 = "__bt_dyn_")
            i.imethods
        in
        let trait_part =
          if not is_trait_impl then ""
          else
          match
            List.find_opt (fun (tname, _) -> tname = i.itype)
              !(reg.trait_impls)
          with
          | Some (_, trait_path) ->
              (* consume one registration per impl block *)
              reg.trait_impls :=
                (let rec drop = function
                   | [] -> []
                   | (t, p) :: rest when t = i.itype && p = trait_path ->
                       rest
                   | x :: rest -> x :: drop rest
                 in
                 drop !(reg.trait_impls));
              trait_path ^ " for "
          | None ->
              unsupported i.ispan
                "trait impl without pre-scan registration (impl head not at line start?)"
        in
        let methods =
          List.filter_map
            (fun (f, self) ->
               let n = f.fname in
               if
                 String.length n > 16
                 && String.sub n 0 15 = "__slabob_assoc_"
               then
                 (* associated type stub: ret_ty carries the RHS *)
                 Some
                   (Printf.sprintf "    type %s = %s;"
                      (String.sub n 15 (String.length n - 15))
                      (ty_str f.fspan f.ret_ty))
               else if
                 String.length n > 9
                 && String.sub n 0 9 = "__bt_dyn_"
               then
                 let rest = String.sub n 9 (String.length n - 9) in
                 if
                   String.length rest >= 9
                   && String.sub rest (String.length rest - 9) 9
                      = "___marker"
                 then None
                 else
                   (* strip <Trait>_ prefix: trait name is the
                      last path segment of the registered trait *)
                   let trait_name =
                     match String.rindex_opt trait_part ':' with
                     | Some idx ->
                         let seg =
                           String.sub trait_part (idx + 1)
                             (String.length trait_part - idx - 1)
                         in
                         trim seg
                     | None -> trim trait_part
                   in
                   let trait_name =
                     (* trait_part is "<path> for " *)
                     let tn = trait_name in
                     if
                       String.length tn > 4
                       && String.sub tn (String.length tn - 4) 4
                          = " for"
                     then String.sub tn 0 (String.length tn - 4)
                     else tn
                   in
                   let prefix = trait_name ^ "_" in
                   let mname =
                     if
                       String.length rest > String.length prefix
                       && String.sub rest 0 (String.length prefix)
                          = prefix
                     then
                       String.sub rest (String.length prefix)
                         (String.length rest - String.length prefix)
                     else rest
                   in
                   Some
                     (func_str 1 reg { f with fname = mname } self)
               else Some (func_str 1 reg f self))
            i.imethods
        in
        Some
          (attrs_line reg 0 i.ispan.line
           ^ Printf.sprintf "impl%s %s%s {\n%s\n}"
             (tparams_str
                (match i.imethods with
                 | (f, _) :: _ -> f.ftparams
                 | [] -> []))
             trait_part i.itype
             (String.concat "\n\n" methods))
  | Const c ->
      Some
        (attrs_line reg 0 c.cspan.line
         ^ Printf.sprintf "%sconst %s: %s = %s;"
             (pub_prefix reg c.cname) c.cname (ty_str c.cspan c.cty)
             (expr_str 0 0 c.cvalue))
  | Type_alias a ->
      Some
        (attrs_line reg 0 a.aspan.line
         ^ Printf.sprintf "%stype %s%s = %s;" (pub_prefix reg a.aname)
             a.aname (tparams_str a.atparams) (ty_str a.aspan a.arhs))
  | Import (path, span) ->
      unsupported span
        (Printf.sprintf "@import %s not supported in rust2rattle" path)
  | Test t ->
      unsupported t.tspan
        "#[test] not converted in rust2rattle first batch (cfg(test) stripped by pre-scan)"
  | Macro m ->
      unsupported m.mspan
        "macro_rules not supported in rust2rattle first batch"
  | Using (path, span) ->
      unsupported span
        (Printf.sprintf "using %s not supported in rust2rattle" path)
  | Sublanguage_reg (kind, span) ->
      unsupported span
        (Printf.sprintf "@sublanguage %s not supported in rust2rattle" kind)
  | Shader sh ->
      unsupported sh.shspan "shader decl not supported in rust2rattle"
  | Check_hook (name, span) ->
      unsupported span
        (Printf.sprintf "@check_hook %s not supported in rust2rattle" name)

let print_program reg (prog : program) : string =
  current_registry := Some reg;
  Hashtbl.clear declared_types;
  List.iter
    (fun d ->
       match d with
       | Struct s -> Hashtbl.replace declared_types s.sname ()
       | Enum e -> Hashtbl.replace declared_types e.ename ()
       | Type_alias a -> Hashtbl.replace declared_types a.aname ()
       | _ -> ())
    prog.decls;
  Hashtbl.clear variant_struct;
  List.iter
    (fun d ->
       match d with
       | Enum e ->
           List.iter
             (fun v ->
                Hashtbl.replace variant_struct (e.ename, v.vname)
                  (v.vfields <> [] && not v.vtuple))
             e.evariants
       | _ -> ())
    prog.decls;
  let header =
    "// Generated by rust2rattle from Rust source. Do not edit."
  in
  let mods = !(reg.mod_decls) in
  let uses = !(reg.use_lines) in
  let decls =
    List.filter_map (decl_str reg) prog.decls
  in
  let parts =
    [ header ]
    @ (if mods = [] then [] else [ String.concat "\n" mods ])
    @ (if uses = [] then [] else [ String.concat "\n" uses ])
    @ !(reg.macro_items)
    @ decls
  in
  String.concat "\n\n" parts ^ "\n"
