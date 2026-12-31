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
  (* trait/generic surface the AST drops (batch 4), recovered
     by the pre-scan from the source text:
     fn signature-only lines, verbatim generic parameter
     lists and where clauses by decl line, type generics by
     name, impl heads by line, associated-type declaration
     text by (trait, name), impl-Trait placeholder types,
     unit struct names *)
  fn_proto : (int, unit) Hashtbl.t;
  fn_body : (int, unit) Hashtbl.t;
  fn_generics : (int, string) Hashtbl.t;
  decl_where : (int, string) Hashtbl.t;
  type_generics : (string, string) Hashtbl.t;
  impl_head : (int, string option * string option * string) Hashtbl.t;
  assoc_types : (string * string, string) Hashtbl.t;
  impl_trait_types : (string, string) Hashtbl.t;
  unit_structs : (string, unit) Hashtbl.t;
  (* [mut name: T] parameters by (fn line, name) *)
  fn_mut_params : (int * string, unit) Hashtbl.t;
  (* lines containing tuple field access [.0]/[.1]/...:
     the AST records it as Index, like array indexing;
     counted per line like the usize cast registry *)
  tuple_access_lines : (int, int) Hashtbl.t;
  (* verbatim fn return / parameter type text by line /
     (line, param name): the AST erases &'static str to
     String, () in Result<(), E> to i64, path types to
     their last segment, etc. *)
  fn_ret : (int, string) Hashtbl.t;
  fn_param_types : (int * string, string) Hashtbl.t;
  (* lines containing Ok(())/Err(())/Some(()) *)
  unit_ctor_lines : (int, int) Hashtbl.t;
  (* verbatim let type annotations by (line, name) *)
  let_types : (int * string, string) Hashtbl.t;
  usize_cast_lines : (int, int) Hashtbl.t;
  isize_cast_lines : (int, int) Hashtbl.t;
  (* verbatim const declarations by name (batch 5): consts
     the parser cannot const-evaluate (assoc-call / aggregate
     initializers) are placeholder-declared for the parser
     and re-emitted verbatim *)
  const_verbatim : (string, string) Hashtbl.t;
  (* inline [mod name { ... }] blocks extracted by the
     pre-scan: (visibility text, name, inner source, line);
     the driver converts the inner source recursively and
     appends the wrapped module to [macro_items] *)
  inline_mods : (string * string * string * int) list ref;
  (* nested [fn] items hoisted out of a function body
     (batch 8): (renamed item source, line); the driver
     converts each recursively (its own body may hold
     further nested items / pattern residuals) and
     appends the result to [macro_items].  Fn-local and
     module [static] items are hoisted verbatim into
     [macro_items] directly: the parser drops statics
     silently, so they must never enter the cleaned
     source. *)
  hoisted_fns : (string * int) list ref;
  (* renamed nested-fn names: a stub declaration is
     prepended to the cleaned source so the parser
     knows the name is a function (turbofish calls),
     and the printer skips the stub *)
  hoisted_fn_names : (string, string) Hashtbl.t;
  (* nested struct/enum declarations hoisted out of a
     function body (batch 9B): the renamed declaration text
     is prepended to the cleaned source as a stub so the
     parser knows the type (struct literals, patterns);
     the printer skips the stub and the recursively
     converted declaration prints from macro_items *)
  hoisted_type_stubs : string list ref;
  (* renamed nested struct/enum names whose stub declaration
     the printer skips (the recursive conversion of the
     hoisted declaration has an empty list, so the real
     declaration prints) *)
  hoisted_type_names : string list ref;
  (* verbatim tuple-struct declarations with lifetime
     generics by name (batch 9B): the AST drops field
     lifetimes ([struct Leave<'a>(&'a AtomicUsize);] prints
     [&AtomicUsize], which Rattle rejects) *)
  struct_verbatim : (string, string) Hashtbl.t;
  (* lines holding a tuple-pattern destructure: generated
     [__sla_destr]/[__sla_pat_bind] index expressions on
     these lines are tuple field accesses [.0]/[.1] in
     Rattle (tuples cannot be indexed there), while array
     pattern destructures keep [[0]] indexing *)
  tuple_destr_lines : (int, unit) Hashtbl.t;
  (* [Ok::<T, E>(] / [Err::<T, E>(] turbofish ctor texts by
     line, in source order: the parser rejects the form, so
     the pre-scan rewrites it to a placeholder call and the
     printer restores the written turbofish *)
  turbo_ctor_lines : (int, string list ref) Hashtbl.t;
  (* tuple literals [(a, b)] by line, counted: the AST
     records them as array literals, so the printer needs
     the pre-scan count to print [(a, b)] over [[a, b]] *)
  tuple_lit_lines : (int, int) Hashtbl.t;
  (* const generic argument placeholders (batch 6/7):
     [walk::<true>], [springs::<LANES>], [Fbm3Batch<4>] --
     the parser takes type arguments only, so the pre-scan
     rewrites each const argument to a placeholder type
     [__R2rConst<N>] and the printer restores the written
     const text wherever the placeholder surfaces (generic
     call type argument, method/assoc turbofish demangle,
     generic type argument) *)
  const_turbo : (string, string) Hashtbl.t;
  (* closure return type texts by closure line, in source
     order (batch 6): [|| -> Result<T, E> { .. }] -- the
     parser rejects the annotation, Rattle needs it for
     inference, so the pre-scan registers and deletes it
     and the printer re-emits it *)
  closure_ret_lines : (int, string list ref) Hashtbl.t;
  (* array length expression sentinels (batch 7): a length
     the parser cannot const-evaluate ([0; 3 * BLOCK],
     [[u32; N]], [f64; DEGREE + 1]) is rewritten to a
     sentinel literal near the parser limit and the
     printer restores the written expression *)
  array_len_expr : (int, string) Hashtbl.t;
  (* verbatim let patterns by dummy binder name (batch
     9A): a tuple pattern with a middle [..]
     ([((at, lane), .., branch)], bvh:808) has an arity
     the text does not carry, so the parser sees a dummy
     binder and the printer re-emits the written pattern
     (Rattle accepts middle [..], probed) *)
  verbatim_let_patterns : (string, string) Hashtbl.t;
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
    fn_proto = Hashtbl.create 16;
    fn_body = Hashtbl.create 16;
    fn_generics = Hashtbl.create 16;
    decl_where = Hashtbl.create 16;
    type_generics = Hashtbl.create 16;
    impl_head = Hashtbl.create 16;
    assoc_types = Hashtbl.create 16;
    impl_trait_types = Hashtbl.create 16;
    unit_structs = Hashtbl.create 16;
    fn_mut_params = Hashtbl.create 16;
    tuple_access_lines = Hashtbl.create 16;
    fn_ret = Hashtbl.create 16;
    fn_param_types = Hashtbl.create 16;
    unit_ctor_lines = Hashtbl.create 16;
    let_types = Hashtbl.create 16;
    usize_cast_lines = Hashtbl.create 16;
    isize_cast_lines = Hashtbl.create 16;
    const_verbatim = Hashtbl.create 8;
    inline_mods = ref [];
    hoisted_fns = ref [];
    hoisted_fn_names = Hashtbl.create 8;
    hoisted_type_stubs = ref [];
    hoisted_type_names = ref [];
    struct_verbatim = Hashtbl.create 8;
    tuple_destr_lines = Hashtbl.create 16;
    turbo_ctor_lines = Hashtbl.create 8;
    tuple_lit_lines = Hashtbl.create 16;
    const_turbo = Hashtbl.create 16;
    closure_ret_lines = Hashtbl.create 8;
    array_len_expr = Hashtbl.create 16;
    verbatim_let_patterns = Hashtbl.create 8 }

(* enum variant shapes from the program being printed:
   (enum, variant) -> is_struct_variant.  The AST pattern node
   carries binding names only, so the printer needs the decl
   to choose [Rect { w, h }] over [Rect(w, h)]. *)
let variant_struct : (string * string, bool) Hashtbl.t =
  Hashtbl.create 32

(* unit variants of declared enums: [Kind::Spray] parses as
   a zero-arg assoc call like an associated constant, and
   must print as the bare path (batch 9B) *)
let variant_unit : (string * string, unit) Hashtbl.t =
  Hashtbl.create 32

(* struct-variant field names, for filling pattern fields
   the AST dropped ([E::V { x, .. }] binds only [x]; Rattle
   patterns must name every field or use [..]) *)
let variant_fields : (string * string, string list) Hashtbl.t =
  Hashtbl.create 32

let current_registry : registry option ref = ref None

(* batch 8B: bare [union] binder/use is renamed
   [__r2r_union] for the parser; restore it everywhere a
   local identifier is printed (Rattle accepts [union]) *)
let restore_ident name =
  if name = "__r2r_union" then "union"
  else if name = "__r2r_var" then "var"
  else if name = "__r2r_select" then "select"
  else if name = "__r2r_switch" then "switch"
  else name

(* type names declared by the program being printed *)
let declared_types : (string, unit) Hashtbl.t = Hashtbl.create 32

(* fn names declared by the program being printed *)
let declared_fns : (string, unit) Hashtbl.t = Hashtbl.create 32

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

(* Type in a dyn position (Box<dyn X>, &dyn X): the parser
   records both dyn and impl Trait as [__BtDyn_X]; the
   position decides. *)
let rec dyn_ty_str span = function
  | Struct_ty name | Enum_ty name | Ty_var name
    when String.length name > 8
         && String.sub name 0 8 = "__BtDyn_" ->
      "dyn " ^ String.sub name 8 (String.length name - 8) ^ " + Drop"
  | t -> ty_str span t

and ty_str span = function
  | Prim p -> prim_name p
  | Raw_ptr -> "*mut u8"
  | Array_ty (elem, n) ->
      let len =
        match !current_registry with
        | Some reg ->
            (match Hashtbl.find_opt reg.array_len_expr n with
             | Some expr -> expr
             | None -> string_of_int n)
        | None -> string_of_int n
      in
      Printf.sprintf "[%s; %s]" (ty_str span elem) len
  | Struct_ty name | Enum_ty name | Ty_var name ->
      (* the AST keeps only the last path segment of a type;
         [fmt::Arguments] (format_args! parameter type) has
         no prelude name in Rattle, restore its full path
         unless the program declares its own [Arguments].
         [__BtDyn_X] is the parser's trait-object/impl-Trait
         type: bare position is [impl X] (dyn positions are
         handled at Box/Ref below).  [__R2rImplTraitN] is a
         pre-scan placeholder for an impl-Trait type with
         associated bindings/bounds. *)
      (* batch-5 placeholder types: the pre-scan rewrites
         [usize]/[isize]/[_] in type positions to placeholder
         struct names the parser accepts (its prim types
         erase usize->u64, isize->i64 and reject [_]);
         restore the written type here *)
      if name = "__R2rUsize" then "usize"
      else if name = "__R2rIsize" then "isize"
      else if name = "__R2rInfer" then "_"
      else if name = "Arguments" && not (Hashtbl.mem declared_types name)
      then "std::fmt::Arguments"
      else if
        String.length name > 8 && String.sub name 0 8 = "__BtDyn_"
      then "impl " ^ String.sub name 8 (String.length name - 8)
      else
        (match !current_registry with
         | Some reg ->
             (match Hashtbl.find_opt reg.const_turbo name with
              | Some text -> text
              | None ->
                  (match
                     Hashtbl.find_opt reg.impl_trait_types name
                   with
                   | Some text -> text
                   | None -> name))
         | None -> name)
  | Vec_ty elem -> Printf.sprintf "Vec<%s>" (ty_str span elem)
  | Slice_ty elem -> Printf.sprintf "[%s]" (ty_str span elem)
  | Ref_ty elem -> "&" ^ dyn_ty_str span elem
  | Mut_ref_ty elem -> "&mut " ^ dyn_ty_str span elem
  | Box_ty elem -> Printf.sprintf "Box<%s>" (dyn_ty_str span elem)
  | Refcell_ty elem -> Printf.sprintf "RefCell<%s>" (ty_str span elem)
  | Rc_ty (kind, elem) ->
      Printf.sprintf "%s<%s>" (rc_kind_name kind) (ty_str span elem)
  | Generic_ty ("__SlaTuple", args) ->
      (* parser tuple type: restore [(A, B)] *)
      Printf.sprintf "(%s)"
        (String.concat ", " (List.map (ty_str span) args))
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

(* Demangle a parser [ty_mangle] type encoding riding in a
   method/assoc name ([collect<vec_i32>], [make@i32],
   [sum<u64>]): restore the written type.  Const generic
   placeholders restore their const text (batch 6). *)
let rec demangle_mangled s =
  let starts p =
    String.length s >= String.length p
    && String.sub s 0 (String.length p) = p
  in
  let rest p =
    String.sub s (String.length p) (String.length s - String.length p)
  in
  let const_text =
    match !current_registry with
    | Some reg ->
        (match Hashtbl.find_opt reg.const_turbo s with
         | Some _ as hit -> hit
         | None -> Hashtbl.find_opt reg.impl_trait_types s)
    | None -> None
  in
  match const_text with
  | Some text -> text
  | None ->
      if starts "vec_" then "Vec<" ^ demangle_mangled (rest "vec_") ^ ">"
      else if starts "option_" then
        "Option<" ^ demangle_mangled (rest "option_") ^ ">"
      else if starts "box_" then
        "Box<" ^ demangle_mangled (rest "box_") ^ ">"
      else if starts "slice_" then
        "[" ^ demangle_mangled (rest "slice_") ^ "]"
      else if starts "refcell_" then
        "RefCell<" ^ demangle_mangled (rest "refcell_") ^ ">"
      else if starts "rc_" then "Rc<" ^ demangle_mangled (rest "rc_") ^ ">"
      else if starts "arc_" then
        "Arc<" ^ demangle_mangled (rest "arc_") ^ ">"
      else if starts "weak_" then
        "Weak<" ^ demangle_mangled (rest "weak_") ^ ">"
      else if starts "mutref_" then
        "&mut " ^ demangle_mangled (rest "mutref_")
      else if starts "ref_" then "&" ^ demangle_mangled (rest "ref_")
      else if starts "arr_" then
        (* [arr_<elem>_<n>]: length is the trailing number *)
        let body = rest "arr_" in
        (match String.rindex_opt body '_' with
         | Some k ->
             let len =
               String.sub body (k + 1) (String.length body - k - 1)
             in
             if
               len <> ""
               && String.for_all (fun c -> c >= '0' && c <= '9') len
             then
               Printf.sprintf "[%s; %s]"
                 (demangle_mangled (String.sub body 0 k)) len
             else s
         | None -> s)
      else if starts "__SlaTuple__" then
        let parts = String.split_on_char '_' (rest "__SlaTuple__") in
        "(" ^ String.concat ", " (List.map demangle_mangled parts) ^ ")"
      else if s = "__R2rInfer" then "_"
      else if s = "__R2rUsize" then "usize"
      else if s = "__R2rIsize" then "isize"
      else if s = "ptr" then "String"
      else if s = "i1" then "bool"
      else if s = "void" then "()"
      else if s = "v128" then "u128"
      else
        (* generic application [Name__arg_arg] *)
        let rec find_dd i =
          if i + 1 >= String.length s then None
          else if s.[i] = '_' && s.[i + 1] = '_' then Some i
          else find_dd (i + 1)
        in
        (match find_dd 0 with
         | Some k when k > 0 ->
             let name = String.sub s 0 k in
             let args =
               String.split_on_char '_'
                 (String.sub s (k + 2) (String.length s - k - 2))
             in
             name ^ "<"
             ^ String.concat ", " (List.map demangle_mangled args)
             ^ ">"
         | _ -> s)

(* Decode a parser [ty_encode] encoding riding in an assoc
   qualifier ([Vec<p4>::new], [Fbm2Batch<s<__R2rConst1>>::default]):
   restore the written type argument list.  Returns [None]
   when the qualifier is not an encoded turbofish. *)
let decode_assoc_qualifier tname =
  match String.index_opt tname '<' with
  | Some k
    when String.length tname > k + 1
         && tname.[String.length tname - 1] = '>' ->
      let base = String.sub tname 0 k in
      let inner =
        String.sub tname (k + 1) (String.length tname - k - 2)
      in
      let n = String.length inner in
      let pos = ref 0 in
      let prim_of_tag = function
        | 0 -> "()" | 1 -> "bool" | 2 -> "i8" | 3 -> "i16"
        | 4 -> "i32" | 5 -> "i64" | 6 -> "u8" | 7 -> "u16"
        | 8 -> "u32" | 9 -> "u64" | 10 -> "f32" | 11 -> "f64"
        | 12 -> "String" | 14 -> "u128"
        | t -> Printf.sprintf "p%d" t
      in
      let rec decode () =
        if !pos >= n then None
        else
          let tag = inner.[!pos] in
          incr pos;
          match tag with
          | 'p' ->
              let start = !pos in
              while
                !pos < n && inner.[!pos] >= '0' && inner.[!pos] <= '9'
              do
                incr pos
              done;
              if !pos = start then None
              else
                Some
                  (prim_of_tag
                     (int_of_string
                        (String.sub inner start (!pos - start))))
          | 'r' -> Some "*mut u8"
          | ('s' | 'e' | 't') when !pos < n && inner.[!pos] = '<' ->
              incr pos;
              let start = !pos in
              while !pos < n && inner.[!pos] <> '>' do
                incr pos
              done;
              if !pos >= n then None
              else begin
                let name =
                  String.sub inner start (!pos - start)
                in
                incr pos;
                Some (demangle_mangled name)
              end
          | ('v' | 'b' | 'c' | 'k' | 'K' | 'w' | 'l')
            when !pos < n && inner.[!pos] = '<' ->
              incr pos;
              (match decode () with
               | Some elem when !pos < n && inner.[!pos] = '>' ->
                   incr pos;
                   let wrap =
                     match tag with
                     | 'v' -> "Vec<" ^ elem ^ ">"
                     | 'b' -> "Box<" ^ elem ^ ">"
                     | 'c' -> "RefCell<" ^ elem ^ ">"
                     | 'k' -> "Rc<" ^ elem ^ ">"
                     | 'K' -> "Arc<" ^ elem ^ ">"
                     | 'w' -> "Weak<" ^ elem ^ ">"
                     | _ -> "[" ^ elem ^ "]"
                   in
                   Some wrap
               | _ -> None)
          | 'a' when !pos < n && inner.[!pos] = '<' ->
              incr pos;
              (match decode () with
               | Some elem when !pos < n && inner.[!pos] = ',' ->
                   incr pos;
                   let start = !pos in
                   while !pos < n && inner.[!pos] <> '>' do
                     incr pos
                   done;
                   if !pos >= n then None
                   else begin
                     let len =
                       String.sub inner start (!pos - start)
                     in
                     incr pos;
                     Some (Printf.sprintf "[%s; %s]" elem len)
                   end
               | _ -> None)
          | 'g' when !pos < n && inner.[!pos] = '<' ->
              incr pos;
              let start = !pos in
              while
                !pos < n && inner.[!pos] <> ';' && inner.[!pos] <> '>'
              do
                incr pos
              done;
              let name = String.sub inner start (!pos - start) in
              let rec args acc =
                if !pos < n && inner.[!pos] = ';' then begin
                  incr pos;
                  match decode () with
                  | Some a -> args (a :: acc)
                  | None -> None
                end else if !pos < n && inner.[!pos] = '>' then begin
                  incr pos;
                  Some (List.rev acc)
                end else None
              in
              (match args [] with
               | Some [] -> Some name
               | Some es ->
                   Some (name ^ "<" ^ String.concat ", " es ^ ">")
               | None -> None)
          | _ -> None
      in
      let rec all acc =
        match decode () with
        | Some a ->
            if !pos < n && inner.[!pos] = ';' then begin
              incr pos;
              all (a :: acc)
            end else if !pos = n then Some (List.rev (a :: acc))
            else None
        | None -> None
      in
      (match all [] with
       | Some args ->
           Some (base ^ "::<" ^ String.concat ", " args ^ ">")
       | None -> None)
  | _ -> None

let rec expr_str ind prec (e : expr) : string =
  let wrap p s = if p < prec then "(" ^ s ^ ")" else s in
  match e.edesc with
  | Int_lit (lexeme, suffix) ->
      (* the lexeme already carries the written suffix
         ([1i32], [0x3f33_0000u32]); appending [prim_name]
         again produced [1i32i32].  Strip a trailing suffix
         spelling (with optional underscore) and re-emit the
         canonical one; [usize]/[isize] suffixes erase to
         u64/i64 in the AST, so keep the written spelling
         when the lexeme has it. *)
      (match suffix with
       | None -> lexeme
       | Some p ->
           let spellings =
             [ "usize"; "isize"; "u128"; "i128"; "u64"; "i64";
               "u32"; "i32"; "u16"; "i16"; "u8"; "i8" ]
           in
           let strip_suffix s =
             let n = String.length s in
             List.fold_left
               (fun acc suf ->
                  match acc with
                  | Some _ -> acc
                  | None ->
                      let m = String.length suf in
                      if
                        n > m
                        && String.sub s (n - m) m = suf
                        && (let c = s.[n - m - 1] in
                            (c >= '0' && c <= '9')
                            || (c >= 'a' && c <= 'f')
                            || (c >= 'A' && c <= 'F') || c = '_')
                      then
                        let base = String.sub s 0 (n - m) in
                        let base =
                          if
                            String.length base > 0
                            && base.[String.length base - 1] = '_'
                          then
                            String.sub base 0
                              (String.length base - 1)
                          else base
                        in
                        Some (base, suf)
                      else None)
               None spellings
           in
           (match strip_suffix lexeme with
            | Some (base, ("usize" | "isize" as suf)) -> base ^ suf
            | Some (base, _) -> base ^ prim_name p
            | None -> lexeme ^ prim_name p))
  | Float_lit (f, suffix) ->
      float_str f
      ^ (match suffix with
         | Some Sa_types.F32 -> "f32"
         | Some Sa_types.F64 -> "f64"
         | _ -> "")
  | String_lit s -> escape_string s
  | Bool_lit b -> if b then "true" else "false"
  | Ident name ->
      (match !current_registry with
       | Some reg ->
           (match Hashtbl.find_opt reg.const_turbo name with
            | Some text -> text
            | None -> restore_ident name)
       | None -> restore_ident name)
  | Call ("__r2r_none_str", []) -> "None::<&str>"
  | Call ("__r2r_turbo_none", []) ->
      (match !current_registry with
       | Some reg ->
           (match
              Hashtbl.find_opt reg.turbo_ctor_lines e.espan.line
            with
            | Some ({ contents = text :: rest } as queue) ->
                queue := rest;
                text
            | _ -> "None")
       | None -> "None")
  | Call (("__r2r_ok" | "__r2r_err") as placeholder, args) ->
      (* [Ok::<T, E>(x)] placeholder: restore written text *)
      let head =
        match !current_registry with
        | Some reg ->
            (match
               Hashtbl.find_opt reg.turbo_ctor_lines e.espan.line
             with
             | Some ({ contents = text :: rest } as queue) ->
                 queue := rest;
                 text
             | _ ->
                 if placeholder = "__r2r_ok" then "Ok" else "Err")
        | None -> if placeholder = "__r2r_ok" then "Ok" else "Err"
      in
      Printf.sprintf "%s(%s)" head
        (String.concat ", " (List.map (expr_str ind 0) args))
  | Call ("str_eq", [ a; b ])
    when not (Hashtbl.mem declared_fns "str_eq") ->
      (* parser string-match desugar; Rattle has no str_eq
         in scope, [==] is the same test (batch 9C) *)
      wrap 3
        (expr_str ind 4 a ^ " == " ^ expr_str ind 4 b)
  | Call ("__sla_range", [ lo; hi ]) ->
      (* range expression in value position *)
      (match hi.edesc with
       | Call ("__sla_range_end", []) ->
           wrap 0 (expr_str ind 0 lo ^ "..")
       | _ ->
           wrap 0
             (expr_str ind 0 lo ^ ".." ^ expr_str ind 0 hi))
  | Call ("__str_slice", [ target; lo ]) ->
      (* parser slice desugar [v[lo..]] *)
      Printf.sprintf "%s[%s..]" (expr_str ind 11 target)
        (expr_str ind 0 lo)
  | Call ("__str_slice", [ target; lo; hi ]) ->
      Printf.sprintf "%s[%s..%s]" (expr_str ind 11 target)
        (expr_str ind 0 lo) (expr_str ind 0 hi)
  | Call (name, args) ->
      (* the parser lowers bang macros to plain calls; restore
         the [!] for the known std macro surface.  Macros the
         parser does not know (write!/assert_eq!/...) are
         renamed by the pre-scan to [__r2r_<name>] placeholder
         calls and restored here verbatim. *)
      let name, bang =
        if name = "__r2r_union" then ("union", "")
        else if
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
      let is_tuple =
        match !current_registry with
        | Some reg ->
            (match
               Hashtbl.find_opt reg.tuple_lit_lines e.espan.line
             with
             | Some count when count > 0 ->
                 Hashtbl.replace reg.tuple_lit_lines e.espan.line
                   (count - 1);
                 true
             | _ -> false)
        | None -> false
      in
      if is_tuple then
        Printf.sprintf "(%s)"
          (String.concat ", " (List.map (expr_str ind 0) elems))
      else
        Printf.sprintf "[%s]"
          (String.concat ", " (List.map (expr_str ind 0) elems))
  | Array_repeat (v, n) ->
      let len =
        match !current_registry with
        | Some reg ->
            (match Hashtbl.find_opt reg.array_len_expr n with
             | Some expr -> expr
             | None -> string_of_int n)
        | None -> string_of_int n
      in
      Printf.sprintf "[%s; %s]" (expr_str ind 0 v) len
  | Index (target, idx) ->
      let tuple_field =
        match idx.edesc with
        | Int_lit (lexeme, None) ->
            (* generated tuple-pattern destructure binds:
               Rattle tuples take [.0], not [[0]] *)
            let destr_tuple =
              match target.edesc with
              | Ident name ->
                  (String.length name > 11
                   && String.sub name 0 11 = "__sla_destr")
                  || (String.length name > 14
                      && String.sub name 0 14 = "__sla_pat_bind")
                  || (String.length name > 13
                      && String.sub name 0 13 = "__sla_tassign")
              | _ -> false
            in
            if
              destr_tuple
              && (match !current_registry with
                  | Some reg ->
                      Hashtbl.mem reg.tuple_destr_lines e.espan.line
                  | None -> false)
            then Some lexeme
            else
              (match !current_registry with
               | Some reg ->
                   (match
                      Hashtbl.find_opt reg.tuple_access_lines
                        e.espan.line
                    with
                    | Some n when n > 0 ->
                        Hashtbl.replace reg.tuple_access_lines
                          e.espan.line (n - 1);
                        Some lexeme
                    | _ -> None)
               | None -> None)
        | _ -> None
      in
      (match tuple_field with
       | Some lexeme ->
           Printf.sprintf "%s.%s" (expr_str ind 11 target) lexeme
       | None ->
           Printf.sprintf "%s[%s]" (expr_str ind 11 target)
             (expr_str ind 0 idx))
  | Struct_lit (name, fields, base) ->
      let fs =
        List.map
          (fun (fname, fe) ->
             if fe.edesc = Ident fname then restore_ident fname
             else
               Printf.sprintf "%s: %s" (restore_ident fname)
                 (expr_str ind 0 fe))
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
                   Printf.sprintf "%s: %s" (restore_ident fname)
                     (expr_str ind 0 fe))
                fields))
  | Field (target, fname) ->
      Printf.sprintf "%s.%s" (expr_str ind 11 target)
        (restore_ident fname)
  | Method_call (recv, mname, args) ->
      (* [select] is a parser reserved word; the pre-scan
         renames it to [__r2r_select] and we restore it.
         Method turbofish arrives mangled into the name
         ([collect<vec_i32>], [sum<u64>],
         [collect<vec___R2rInfer>]); demangle to
         [collect::<Vec<i32>>()] form. *)
      let mname =
        if mname = "__r2r_select" then "select"
        else restore_ident mname
      in
      let mname =
        match String.index_opt mname '<' with
        | Some k
          when String.length mname > k + 1
               && mname.[String.length mname - 1] = '>' ->
            let base = String.sub mname 0 k in
            let mangled =
              String.sub mname (k + 1)
                (String.length mname - k - 2)
            in
            base ^ "::<" ^ demangle_mangled mangled ^ ">"
        | _ -> mname
      in
      Printf.sprintf "%s.%s(%s)" (expr_str ind 11 recv) mname
        (String.concat ", " (List.map (expr_str ind 0) args))
  | Assoc_call (tname, fname, args) ->
      let fname =
        if fname = "__r2r_select" then "select"
        else restore_ident fname
      in
      (* assoc turbofish rides in the member name as
         [make@<ty_mangle>] ([S::make::<i32>(x)], batch 6) *)
      let fname =
        match String.index_opt fname '@' with
        | Some k ->
            String.sub fname 0 k ^ "::<"
            ^ demangle_mangled
                (String.sub fname (k + 1)
                   (String.length fname - k - 1))
            ^ ">"
        | None -> fname
      in
      let tname =
        match tname with
        | "__R2rUsize" -> "usize"
        | "__R2rIsize" -> "isize"
        | _ ->
            (* qualifier turbofish rides encoded in the type
               name ([Vec<p4>::new], batch 6) *)
            (match decode_assoc_qualifier tname with
             | Some decoded -> decoded
             | None -> tname)
      in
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
      let is_unit_variant =
        args = []
        && String.length fname > 0
        && fname.[0] >= 'A' && fname.[0] <= 'Z'
        && (Hashtbl.mem variant_unit (tname, fname)
            || tname = "Ordering" || tname = "ErrorKind")
      in
      if is_const_name || is_unit_variant then
        tname ^ "::" ^ fname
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
  | Closure (params, body)
    when (match params, body.edesc with
          | [ cp ], Assoc_call (_, _, [ arg ]) ->
              String.length cp.cpname > 13
              && String.sub cp.cpname 0 13 = "__sla_assocfn"
              && arg.edesc = Ident cp.cpname
          | _ -> false) ->
      (* parser desugar of an associated-fn path in value
         position ([Self::scaled] passed as [fn(&Self, T)]);
         the one-parameter wrapper has the wrong arity and
         closure type, restore the written path *)
      (match body.edesc with
       | Assoc_call (tname, fname, _) ->
           let tname =
             match decode_assoc_qualifier tname with
             | Some decoded -> decoded
             | None -> tname
           in
           tname ^ "::" ^ restore_ident fname
       | _ -> assert false)
  | Closure (params, body) ->
      let ps =
        String.concat ", "
          (List.map
             (fun (cp : closure_param) ->
                match cp.cpty with
                | Some t ->
                    Printf.sprintf "%s: %s"
                      (restore_ident cp.cpname)
                      (ty_str e.espan t)
                | None -> restore_ident cp.cpname)
             params)
      in
      let ret =
        match !current_registry with
        | Some reg ->
            (match
               Hashtbl.find_opt reg.closure_ret_lines e.espan.line
             with
             | Some ({ contents = text :: rest } as queue) ->
                 queue := rest;
                 text ^ " "
             | _ -> "")
        | None -> ""
      in
      Printf.sprintf "|%s| %s%s" ps ret (expr_str ind 0 body)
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
  | Some_ctor a -> Printf.sprintf "Some(%s)" (unit_arg_str ind e a)
  | None_ctor -> "None"
  | Ok_ctor a -> Printf.sprintf "Ok(%s)" (unit_arg_str ind e a)
  | Err_ctor a -> Printf.sprintf "Err(%s)" (unit_arg_str ind e a)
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

(* Ok(()) argument: the AST records unit as integer 0 *)
and unit_arg_str ind (e : expr) (a : expr) : string =
  match a.edesc with
  | Int_lit ("0", None) ->
      (match !current_registry with
       | Some reg ->
           (match Hashtbl.find_opt reg.unit_ctor_lines e.espan.line with
            | Some n when n > 0 ->
                Hashtbl.replace reg.unit_ctor_lines e.espan.line
                  (n - 1);
                "()"
            | _ -> expr_str ind 0 a)
       | None -> expr_str ind 0 a)
  | _ -> expr_str ind 0 a

and pattern_str (p : pattern) : string =
  match p.pdesc with
  | PWildcard -> "_"
  | PNone -> "None"
  | PSome names ->
      Printf.sprintf "Some(%s)"
        (String.concat ", " (List.map restore_ident names))
  | POk names ->
      Printf.sprintf "Ok(%s)"
        (String.concat ", " (List.map restore_ident names))
  | PErr names ->
      Printf.sprintf "Err(%s)"
        (String.concat ", " (List.map restore_ident names))
  | PEnum (ename, vname, names) ->
      let names = List.map restore_ident names in
      if names = [] then ename ^ "::" ^ vname
      else if
        match Hashtbl.find_opt variant_struct (ename, vname) with
        | Some true -> true
        | _ -> false
      then
        let filled =
          match Hashtbl.find_opt variant_fields (ename, vname) with
          | Some fields ->
              (* [_] binders in [names] are wildcard fields
                 ([area: _] records binder [_]); map them to
                 the missing fields in order, then append any
                 still-missing fields as [f: _] *)
              let missing =
                List.filter
                  (fun f -> not (List.mem f names)) fields
              in
              let missing = ref missing in
              let mapped =
                List.map
                  (fun nm ->
                     if nm = "_" then
                       match !missing with
                       | f :: rest ->
                           missing := rest;
                           f ^ ": _"
                       | [] -> nm
                     else nm)
                  names
              in
              mapped
              @ List.map (fun f -> f ^ ": _") !missing
          | None -> names
        in
        Printf.sprintf "%s::%s { %s }" ename vname
          (String.concat ", " filled)
      else
        Printf.sprintf "%s::%s(%s)" ename vname
          (String.concat ", " names)
  | PGenericEnum (ename, targs, vname, names) ->
      Printf.sprintf "%s::<%s>::%s(%s)" ename
        (String.concat ", " (List.map (ty_str p.pspan) targs))
        vname
        (String.concat ", " (List.map restore_ident names))

and let_ty_str (s : stmt) name ty =
  match !current_registry with
  | Some reg ->
      (match Hashtbl.find_opt reg.let_types (s.sspan.line, name) with
       | Some t -> ": " ^ t
       | None ->
           (match ty with
            | Some t -> ": " ^ ty_str s.sspan t
            | None -> ""))
  | None ->
      (match ty with
       | Some t -> ": " ^ ty_str s.sspan t
       | None -> "")

and verbatim_let_pattern name =
  match !current_registry with
  | Some reg -> Hashtbl.find_opt reg.verbatim_let_patterns name
  | None -> None

and stmt_str ind (s : stmt) : string =
  let pad = indent_str ind in
  match s.sdesc with
  | Let (name, ty, init) | Let_const (name, ty, init)
    when verbatim_let_pattern name <> None ->
      (* dummy binder for a middle-[..] tuple pattern:
         re-emit the written pattern (batch 9A) *)
      let pat =
        match verbatim_let_pattern name with
        | Some p -> p
        | None -> name
      in
      pad ^ "let " ^ pat ^ let_ty_str s name ty ^ " = "
      ^ expr_str ind 0 init ^ ";"
  | Let (name, ty, init) ->
      (* AST Let = Rust [let mut] under rattle_compat;
         [__sla_uninit()] is the parser's uninitialized-let
         desugar: print the bare declaration (Rattle
         accepts it, assignment follows before any read) *)
      if init.edesc = Call ("__sla_uninit", []) then
        pad ^ "let mut " ^ restore_ident name
        ^ let_ty_str s name ty ^ ";"
      else
        pad ^ "let mut " ^ restore_ident name
        ^ let_ty_str s name ty
        ^ " = " ^ expr_str ind 0 init ^ ";"
  | Let_const (name, ty, init) ->
      (* AST Let_const = Rust immutable [let] *)
      if init.edesc = Call ("__sla_uninit", []) then
        pad ^ "let " ^ restore_ident name
        ^ let_ty_str s name ty ^ ";"
      else
        pad ^ "let " ^ restore_ident name
        ^ let_ty_str s name ty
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
         desugars other iterables before this node.  An
         open-ended range ([for i in first..], batch 9B:
         parenthesized by the pre-scan so the parser takes
         it) carries the [__sla_range_end] marker as stop. *)
      let stop_str =
        match stop.edesc with
        | Call ("__sla_range_end", []) -> ""
        | _ -> expr_str ind 0 stop
      in
      pad ^ "for " ^ restore_ident var ^ " in " ^ expr_str ind 0 start ^ ".."
      ^ stop_str ^ " " ^ block_str ind body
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

(* Types with a manual [impl Drop] in this file: no
   derive(Drop) may be added for them. *)
let drop_impl_types : (string, unit) Hashtbl.t = Hashtbl.create 8

let derive_line reg name =
  (* Rust values drop by default; Rattle requires an
     explicit Drop derive/bound.  Add [Drop] to every
     struct/enum derive list that lacks Copy/Drop and has
     no manual Drop impl (registered mapping, README). *)
  let names =
    match Hashtbl.find_opt reg.derives name with
    | Some names -> names
    | None -> []
  in
  let names =
    if
      List.mem "Copy" names || List.mem "Drop" names
      || Hashtbl.mem drop_impl_types name
    then names
    else names @ [ "Drop" ]
  in
  match names with
  | [] -> ""
  | _ -> Printf.sprintf "#[derive(%s)]\n" (String.concat ", " names)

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

let func_str_gen ind reg (f : func_decl) (self : self_kind)
    (proto : bool) : string =
  if f.is_async then
    unsupported f.fspan "async fn not supported (async excluded)";
  if f.is_extern then
    unsupported f.fspan "extern fn not supported in rust2rattle";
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
           Printf.sprintf "%s%s: %s"
             (if Hashtbl.mem reg.fn_mut_params (f.fspan.line, p.pname)
              then "mut "
              else "")
             (restore_ident p.pname)
             (match
                Hashtbl.find_opt reg.fn_param_types
                  (f.fspan.line, p.pname)
              with
              | Some t -> t
              | None -> param_ty_str f.fspan p))
        f.params
  in
  let ret =
    match Hashtbl.find_opt reg.fn_ret f.fspan.line with
    | Some t -> " -> " ^ t
    | None ->
        (match f.ret_ty with
         | Prim Sa_types.Void -> ""
         | Mut_ref_ty _ ->
             unsupported f.fspan
               "&mut return not supported (frozen; symplect3d has none)"
         | t -> " -> " ^ ty_str f.fspan t)
  in
  let vis =
    match Hashtbl.find_opt reg.fn_vis f.fspan.line with
    | Some v -> v ^ " "
    | None -> if f.fpub then "pub " else ""
  in
  let const_kw =
    if Hashtbl.mem reg.fn_const f.fspan.line then "const " else ""
  in
  let generics =
    match Hashtbl.find_opt reg.fn_generics f.fspan.line with
    | Some g -> g
    | None -> tparams_str f.ftparams
  in
  let where_clause =
    match Hashtbl.find_opt reg.decl_where f.fspan.line with
    | Some w -> " " ^ w
    | None -> ""
  in
  if proto then
    Printf.sprintf "%s%s%s%sfn %s%s(%s)%s%s;"
      (attrs_line reg ind f.fspan.line) (indent_str ind) vis const_kw
      f.fname generics (String.concat ", " params) ret where_clause
  else
    Printf.sprintf "%s%s%s%sfn %s%s(%s)%s%s %s"
      (attrs_line reg ind f.fspan.line) (indent_str ind) vis const_kw
      f.fname generics (String.concat ", " params) ret where_clause
      (block_str ind f.body)

let func_str ind reg f self = func_str_gen ind reg f self false

let is_derive_marker (i : impl_decl) =
  List.exists
    (fun (f, _) ->
       let n = f.fname in
       String.length n > 9 && String.sub n 0 9 = "__derive_")
    i.imethods

let decl_str reg (d : decl) : string option =
  match d with
  | Func f ->
      if Hashtbl.mem reg.hoisted_fn_names f.fname then None
      else Some (func_str 0 reg f No_self)
  | Struct s
    when (String.length s.sname > 14
          && String.sub s.sname 0 14 = "__R2rImplTrait")
         || (String.length s.sname > 10
             && String.sub s.sname 0 10 = "__R2rConst")
         || (String.length s.sname > 11
             && String.sub s.sname 0 11 = "__R2rFnType")
         || (String.length s.sname > 14
             && String.sub s.sname 0 14 = "__R2rClosureTy")
         || (String.length s.sname > 9
             && String.sub s.sname 0 9 = "__R2rType")
         || List.mem s.sname !(reg.hoisted_type_names)
         (* parser-synthesized atomic slot struct (batch 9B):
            when the source imports the real type, the
            synthesized declaration collides with the use *)
         || (List.mem s.sname
               [ "AtomicUsize"; "AtomicU64"; "AtomicIsize";
                 "AtomicI64"; "AtomicU32"; "AtomicI32";
                 "AtomicBool" ]
             && List.exists
                  (fun u ->
                     let m = String.length s.sname in
                     let rec go j =
                       j + m <= String.length u
                       && (String.sub u j m = s.sname || go (j + 1))
                     in
                     go 0)
                  !(reg.use_lines))
         || List.mem s.sname
              [ "__R2rUsize"; "__R2rIsize"; "__R2rInfer" ] ->
      (* pre-scan placeholder declaration for an impl-Trait
         type, a const generic argument or a
         usize/isize/[_] type position; the written type
         prints at use sites *)
      None
  | Struct s ->
      if s.sunion then
        unsupported s.sspan "union not supported in rust2rattle";
      (match Hashtbl.find_opt reg.struct_verbatim s.sname with
       | Some text ->
           Some
             (attrs_line reg 0 s.sspan.line
              ^ derive_line reg s.sname ^ text ^ ";")
       | None ->
      let generics =
        match Hashtbl.find_opt reg.type_generics s.sname with
        | Some g -> g
        | None -> tparams_str s.stparams
      in
      let where_clause =
        match Hashtbl.find_opt reg.decl_where s.sspan.line with
        | Some w -> " " ^ w
        | None -> ""
      in
      let head =
        attrs_line reg 0 s.sspan.line ^ derive_line reg s.sname
        ^ pub_prefix reg s.sname ^ "struct " ^ s.sname ^ generics
        ^ where_clause
      in
      if Hashtbl.mem reg.unit_structs s.sname then
        Some (head ^ ";")
      else if s.sopaque then
        unsupported s.sspan
          "opaque struct not supported in rust2rattle"
      else
        let pub_fields =
          match Hashtbl.find_opt reg.pub_fields s.sname with
          | Some t -> t
          | None -> Hashtbl.create 1
        in
        let is_tuple =
          s.sfields <> []
          && List.for_all
               (fun (fname, _) ->
                  fname <> ""
                  && String.for_all
                       (fun c -> c >= '0' && c <= '9') fname)
               s.sfields
        in
        if is_tuple then
          Some
            (head ^ "("
             ^ String.concat ", "
                 (List.map
                    (fun (fname, fty) ->
                       (match Hashtbl.find_opt pub_fields fname with
                        | Some vis -> vis ^ " "
                        | None -> "")
                       ^ ty_str s.sspan fty)
                    s.sfields)
             ^ ");")
        else
          let fields =
            List.map
              (fun (fname, fty) ->
                 Printf.sprintf "    %s%s: %s,"
                   (match Hashtbl.find_opt pub_fields fname with
                    | Some vis -> vis ^ " "
                    | None -> "")
                   (restore_ident fname)
                   (ty_str s.sspan fty))
              s.sfields
          in
          Some
            (head ^ " {\n" ^ String.concat "\n" fields ^ "\n}"))
  | Enum e when List.mem e.ename !(reg.hoisted_type_names) ->
      (* hoisted nested enum stub (batch 9B); the converted
         declaration prints from macro_items *)
      None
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
                       Printf.sprintf "%s: %s"
                         (restore_ident fname)
                         (ty_str v.vspan fty))
                    v.vfields))
              disc
        in
        attrs_line reg 1 v.vspan.line ^ body
      in
      let generics =
        match Hashtbl.find_opt reg.type_generics e.ename with
        | Some g -> g
        | None -> tparams_str e.etparams
      in
      let where_clause =
        match Hashtbl.find_opt reg.decl_where e.espan.line with
        | Some w -> " " ^ w
        | None -> ""
      in
      Some
        (attrs_line reg 0 e.espan.line ^ derive_line reg e.ename
         ^ pub_prefix reg e.ename ^ "enum " ^ e.ename ^ generics
         ^ where_clause ^ " {\n"
         ^ String.concat "\n" (List.map variant_str e.evariants)
         ^ "\n}")
  | Impl i ->
      if is_derive_marker i then
        (* derive synthesis markers: stripped; the derive itself
           is re-registered from the pre-scan and re-emitted as
           #[derive(...)] on the type *)
        None
      else if
        (String.length i.itype > 10
         && String.sub i.itype 0 10 = "__BtTrait_")
        || (String.length i.itype > 14
            && String.sub i.itype 0 14 = "__SlabobTrait_")
      then begin
        (* trait declaration: the parser desugars it to a
           marker impl on [__BtTrait_<Name>] (generic trait:
           [__SlabobTrait_<Name>]) with [__bt_super_<Super>]
           supertrait markers, [__slabob_assoc_<Name>]
           associated-type markers and plain method
           signatures/default bodies. *)
        let tname =
          if String.sub i.itype 0 10 = "__BtTrait_" then
            String.sub i.itype 10 (String.length i.itype - 10)
          else String.sub i.itype 14 (String.length i.itype - 14)
        in
        let supers =
          List.filter_map
            (fun (f, _) ->
               if
                 String.length f.fname > 11
                 && String.sub f.fname 0 11 = "__bt_super_"
               then
                 Some
                   (String.sub f.fname 11
                      (String.length f.fname - 11))
               else None)
            i.imethods
        in
        let generics =
          match Hashtbl.find_opt reg.type_generics tname with
          | Some g -> g
          | None -> ""
        in
        let where_clause =
          match Hashtbl.find_opt reg.decl_where i.ispan.line with
          | Some w -> " " ^ w
          | None -> ""
        in
        let items =
          List.filter_map
            (fun (f, self) ->
               let n = f.fname in
               if
                 String.length n > 11
                 && String.sub n 0 11 = "__bt_super_"
               then None
               else if n = "__slabob_trait_params" then None
               else if
                 String.length n > 21
                 && String.sub n 0 21 = "__slabob_assoc_const_"
               then
                 let cname = String.sub n 21 (String.length n - 21) in
                 (match f.body.tail with
                  | Some v ->
                      Some
                        (Printf.sprintf "    const %s: %s = %s;" cname
                           (ty_str f.fspan f.ret_ty)
                           (expr_str 1 0 v))
                  | None ->
                      Some
                        (Printf.sprintf "    const %s: %s;" cname
                           (ty_str f.fspan f.ret_ty)))
               else if
                 String.length n > 15
                 && String.sub n 0 15 = "__slabob_assoc_"
               then
                 let aname = String.sub n 15 (String.length n - 15) in
                 (match
                    Hashtbl.find_opt reg.assoc_types (tname, aname)
                  with
                  | Some text -> Some ("    " ^ text)
                  | None ->
                      (match f.ret_ty with
                       | Prim Sa_types.Void ->
                           Some (Printf.sprintf "    type %s;" aname)
                       | t ->
                           Some
                             (Printf.sprintf "    type %s = %s;" aname
                                (ty_str f.fspan t))))
               else
                 (* signature-only (pre-scan registered, or an
                    empty body the source wrote with [;]) vs
                    default method body *)
                 let proto =
                   Hashtbl.mem reg.fn_proto f.fspan.line
                   || (f.body.stmts = [] && f.body.tail = None
                       && not (Hashtbl.mem reg.fn_body f.fspan.line))
                 in
                 Some (func_str_gen 1 reg f self proto))
            i.imethods
        in
        Some
          (attrs_line reg 0 i.ispan.line ^ pub_prefix reg tname
           ^ "trait " ^ tname ^ generics
           ^ (match supers with
              | [] -> ""
              | _ -> ": " ^ String.concat " + " supers)
           ^ where_clause ^ " {\n" ^ String.concat "\n\n" items
           ^ "\n}")
      end else
        (* impl block.  The parser mangles trait-impl methods
           as [__bt_dyn_<Trait>_<method>] (plain trait) or
           [__slabob_trait_<Trait>__<method>] plus a
           [__slabob_trait_<Trait>____args] marker (generic
           trait: From<T>, Iterator, ...), with
           [__slabob_assoc_<Name>] associated-type stubs;
           inherent impls keep plain names. *)
        let head = Hashtbl.find_opt reg.impl_head i.ispan.line in
        let is_trait_impl =
          match head with
          | Some (_, Some _, _) -> true
          | Some (_, None, _) -> false
          | None ->
              List.exists
                (fun (f, _) ->
                   (String.length f.fname > 9
                    && String.sub f.fname 0 9 = "__bt_dyn_")
                   || (String.length f.fname > 15
                       && String.sub f.fname 0 15 = "__slabob_trait_"))
                i.imethods
        in
        (* trait name encoded in mangled method names, for
           macro-generated impls with no head line *)
        let encoded_trait =
          List.find_map
            (fun (f, _) ->
               let n = f.fname in
               if
                 String.length n > 15
                 && String.sub n 0 15 = "__slabob_trait_"
               then begin
                 let rest = String.sub n 15 (String.length n - 15) in
                 match String.index_opt rest '_' with
                 | Some k -> Some (String.sub rest 0 k)
                 | None -> Some rest
               end else if
                 String.length n > 9
                 && String.sub n 0 9 = "__bt_dyn_"
               then begin
                 let rest = String.sub n 9 (String.length n - 9) in
                 let rest =
                   match String.rindex_opt rest ':' with
                   | Some k ->
                       String.sub rest (k + 1)
                         (String.length rest - k - 1)
                   | None -> rest
                 in
                 match String.index_opt rest '_' with
                 | Some k -> Some (String.sub rest 0 k)
                 | None -> Some rest
               end else None)
            i.imethods
        in
        let trait_last_seg trait_path =
          let t =
            match String.index_opt trait_path '<' with
            | Some j -> trim (String.sub trait_path 0 j)
            | None -> trim trait_path
          in
          match String.rindex_opt t ':' with
          | Some k -> trim (String.sub t (k + 1) (String.length t - k - 1))
          | None -> t
        in
        let consume_registration trait_name_opt =
          let matches (tname, trait_path) =
            tname = i.itype
            && (match trait_name_opt with
                | Some tn -> trait_last_seg trait_path = tn
                | None -> true)
          in
          match List.find_opt matches !(reg.trait_impls) with
          | Some (_, trait_path) ->
              reg.trait_impls :=
                (let rec drop = function
                   | [] -> []
                   | ((t, p) as entry) :: rest
                     when t = i.itype && p = trait_path
                          && matches entry ->
                       rest
                   | x :: rest -> x :: drop rest
                 in
                 drop !(reg.trait_impls));
              Some trait_path
          | None -> None
        in
        let trait_part, target, generics =
          match head with
          | Some (gen, trait_opt, tgt) ->
              (* consume this impl's registration so the
                 queue stays aligned for macro-generated
                 impls (batch 9C) *)
              (match trait_opt with
               | Some t ->
                   ignore
                     (consume_registration
                        (Some (trait_last_seg t)))
               | None -> ());
              ( (match trait_opt with
                 | Some t -> t ^ " for "
                 | None -> ""),
                tgt,
                (match gen with Some g -> g | None -> "") )
          | None ->
              let trait_part =
                if not is_trait_impl then ""
                else
                  match consume_registration encoded_trait with
                  | Some trait_path -> trait_path ^ " for "
                  | None ->
                      (match encoded_trait with
                       | Some tn -> tn ^ " for "
                       | None ->
                           unsupported i.ispan
                             "trait impl without pre-scan registration (impl head not at line start?)")
              in
              let target =
                i.itype
                ^ (match i.itype_args with
                   | [] -> ""
                   | args ->
                       "<"
                       ^ String.concat ", "
                           (List.map (ty_str i.ispan) args)
                       ^ ">")
              in
              (trait_part, target, "")
        in
        let trait_name =
          (* last path segment of the trait, sans generic args *)
          let t = trim trait_part in
          let t =
            if
              String.length t > 4
              && String.sub t (String.length t - 4) 4 = " for"
            then trim (String.sub t 0 (String.length t - 4))
            else t
          in
          let t =
            match String.index_opt t '<' with
            | Some j -> trim (String.sub t 0 j)
            | None -> t
          in
          match String.rindex_opt t ':' with
          | Some idx ->
              trim (String.sub t (idx + 1) (String.length t - idx - 1))
          | None -> t
        in
        let methods =
          List.filter_map
            (fun (f, self) ->
               let n = f.fname in
               if
                 String.length n > 21
                 && String.sub n 0 21 = "__slabob_assoc_const_"
               then
                 let cname = String.sub n 21 (String.length n - 21) in
                 (match f.body.tail with
                  | Some v ->
                      Some
                        (Printf.sprintf "    const %s: %s = %s;" cname
                           (ty_str f.fspan f.ret_ty)
                           (expr_str 1 0 v))
                  | None ->
                      unsupported f.fspan
                        "associated const without a value in an impl block")
               else if
                 String.length n > 15
                 && String.sub n 0 15 = "__slabob_assoc_"
               then
                 Some
                   (Printf.sprintf "    type %s = %s;"
                      (String.sub n 15 (String.length n - 15))
                      (ty_str f.fspan f.ret_ty))
               else if
                 String.length n > 15
                 && String.sub n 0 15 = "__slabob_trait_"
               then
                 (* __slabob_trait_<Trait>__<method> / ____args *)
                 let rest = String.sub n 15 (String.length n - 15) in
                 let prefix = trait_name ^ "__" in
                 if
                   String.length rest > String.length prefix
                   && String.sub rest 0 (String.length prefix) = prefix
                 then
                   let mname =
                     String.sub rest (String.length prefix)
                       (String.length rest - String.length prefix)
                   in
                   if mname = "__args" then None
                   else
                     Some
                       (func_str 1 reg { f with fname = mname } self)
                 else
                   unsupported f.fspan
                     (Printf.sprintf
                        "generic trait impl method %s does not match trait %s"
                        n trait_name)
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
                   (* path trait: [__bt_dyn_fmt::Display_fmt] *)
                   let rest =
                     match String.rindex_opt rest ':' with
                     | Some k ->
                         String.sub rest (k + 1)
                           (String.length rest - k - 1)
                     | None -> rest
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
        let where_clause =
          match Hashtbl.find_opt reg.decl_where i.ispan.line with
          | Some w -> " " ^ w
          | None -> ""
        in
        Some
          (attrs_line reg 0 i.ispan.line
           ^ Printf.sprintf "impl%s %s%s%s {\n%s\n}" generics
               trait_part target where_clause
               (String.concat "\n\n" methods))
  | Const c ->
      (match Hashtbl.find_opt reg.const_verbatim c.cname with
       | Some text ->
           (* placeholder-declared for the parser; re-emit the
              written declaration (visibility included) *)
           Some (attrs_line reg 0 c.cspan.line ^ text)
       | None ->
           Some
             (attrs_line reg 0 c.cspan.line
              ^ Printf.sprintf "%sconst %s: %s = %s;"
                  (pub_prefix reg c.cname) c.cname
                  (ty_str c.cspan c.cty)
                  (expr_str 0 0 c.cvalue)))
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
  Hashtbl.clear drop_impl_types;
  List.iter
    (fun (tname, trait_path) ->
       let last =
         match String.rindex_opt trait_path ':' with
         | Some k ->
             String.sub trait_path (k + 1)
               (String.length trait_path - k - 1)
         | None -> trait_path
       in
       if trim last = "Drop" then
         Hashtbl.replace drop_impl_types tname ())
    !(reg.trait_impls);
  Hashtbl.clear declared_types;
  Hashtbl.clear declared_fns;
  List.iter
    (fun d ->
       match d with
       | Struct s -> Hashtbl.replace declared_types s.sname ()
       | Enum e -> Hashtbl.replace declared_types e.ename ()
       | Type_alias a -> Hashtbl.replace declared_types a.aname ()
       | Func f -> Hashtbl.replace declared_fns f.fname ()
       | _ -> ())
    prog.decls;
  Hashtbl.clear variant_struct;
  Hashtbl.clear variant_fields;
  Hashtbl.clear variant_unit;
  List.iter
    (fun d ->
       match d with
       | Enum e ->
           List.iter
             (fun v ->
                if v.vfields = [] then
                  Hashtbl.replace variant_unit (e.ename, v.vname)
                    ();
                Hashtbl.replace variant_struct (e.ename, v.vname)
                  (v.vfields <> [] && not v.vtuple);
                if v.vfields <> [] && not v.vtuple then
                  Hashtbl.replace variant_fields
                    (e.ename, v.vname)
                    (List.map fst v.vfields))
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
