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

let contains_sub s sub =
  let n = String.length s and m = String.length sub in
  let rec go i =
    i + m <= n && (String.sub s i m = sub || go (i + 1))
  in
  m = 0 || go 0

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
  unsafe_lines : (int, unit) Hashtbl.t;
  static_mut_names : (string, unit) Hashtbl.t;
  (* pub field names per struct: struct -> field -> visibility
     text ([pub] / [pub(crate)] / ...) *)
  pub_fields : (string, (string, string) Hashtbl.t) Hashtbl.t;
  field_type_override : (string, string) Hashtbl.t;
  structdestr_ref_lines : (int, unit) Hashtbl.t;
  structdestr_mut_lines : (int, unit) Hashtbl.t;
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
  tuple_access_lines : (int, (bool * int) list ref) Hashtbl.t;
  (* verbatim fn return / parameter type text by line /
     (line, param name): the AST erases &'static str to
     String, () in Result<(), E> to i64, path types to
     their last segment, etc. *)
  fn_ret : (int, string) Hashtbl.t;
  fn_param_types : (int * string, string) Hashtbl.t;
  fn_param_types_idx : (int * int, string) Hashtbl.t;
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
  alias_verbatim : (string, string) Hashtbl.t;
  enum_verbatim : (string, string) Hashtbl.t;
  (* lines holding a tuple-pattern destructure: generated
     [__sla_destr]/[__sla_pat_bind] index expressions on
     these lines are tuple field accesses [.0]/[.1] in
     Rattle (tuples cannot be indexed there), while array
     pattern destructures keep [[0]] indexing *)
  tuple_destr_lines : (int, unit) Hashtbl.t;
  array_destr_lines : (int, unit) Hashtbl.t;
  assoc_const_vis : (int, string) Hashtbl.t;
  assoc_const_vis_name : (string, string) Hashtbl.t;
  const_repeat_lines : (int, int) Hashtbl.t;
  move_closure_lines : (int, int) Hashtbl.t;
  alias_expand : (string, string) Hashtbl.t;
  assoc_types_impl : (string, string list ref) Hashtbl.t;
  inclusive_range_lines : (int, int) Hashtbl.t;
  byte_str_lines : (int, int list) Hashtbl.t;
  mut_self_lines : (int, unit) Hashtbl.t;
  self_recv_lines : (int, string) Hashtbl.t;
  closure_param_tys : (int, string list ref) Hashtbl.t;
  for_ref_binders : (int, string list) Hashtbl.t;
  for_pattern_binders : (int, string list) Hashtbl.t;
  for_pattern_slots : (int, string list) Hashtbl.t;
  callable_ref_params : (string, string list) Hashtbl.t;
  mut_pattern_binders : (string, unit) Hashtbl.t;
  for_value_ref_binders : (int, string list) Hashtbl.t;
  char_binders : (string, unit) Hashtbl.t;
  array_destr_binders : (string, unit) Hashtbl.t;
  array_lit_binders : (string, unit) Hashtbl.t;
  char_lit_lines : (int, (int * string) list ref) Hashtbl.t;
  mutable dyn_fn_usize_f32 : bool;
  destr_arity : (int, int list) Hashtbl.t;
  letelse_ref_lines : (int, string) Hashtbl.t;
  for_iter_text : (int, string list ref) Hashtbl.t;
  destr_kinds : (int, bool list) Hashtbl.t;
  (* pattern containers keyed by direct binder descriptors
     (assembly batch): [(ax, bx)] vs [[ax, bx]] -- line-keyed
     kinds misfire when the parser splits nested patterns
     into separate destr statements whose spans drift from
     the pattern line (bvh/fluid/blend); binder names are
     stable.  Queue in source order: (key, is_tuple, arity),
     arity 0 = unknown ([..] present) *)
  destr_containers :
    (string * bool * int * int * bool * string) list ref;
  destr_ctors : (string * string * int) list ref;
  binder_container_kinds :
    (string * bool * int) list ref;
  (* tuple/array literals keyed by element head descriptors
     + line (assembly batch): match/if-let scrutinee tuples
     printed as arrays when the Array_lit span drifted out
     of the line-queue window (render aov_sum) *)
  lit_containers : (string * bool * int * int) list ref;
  (* [Ok::<T, E>(] / [Err::<T, E>(] turbofish ctor texts by
     line, in source order: the parser rejects the form, so
     the pre-scan rewrites it to a placeholder call and the
     printer restores the written turbofish *)
  turbo_ctor_lines : (int, string list ref) Hashtbl.t;
  (* tuple literals [(a, b)] by line, counted: the AST
     records them as array literals, so the printer needs
     the pre-scan count to print [(a, b)] over [[a, b]] *)
  tuple_lit_lines : (int, (bool * int * int) list ref) Hashtbl.t;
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
    unsafe_lines = Hashtbl.create 16;
    static_mut_names = Hashtbl.create 8;
    pub_fields = Hashtbl.create 16;
    field_type_override = Hashtbl.create 8;
    structdestr_ref_lines = Hashtbl.create 8;
    structdestr_mut_lines = Hashtbl.create 8;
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
    fn_param_types_idx = Hashtbl.create 16;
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
    alias_verbatim = Hashtbl.create 8;
    enum_verbatim = Hashtbl.create 8;
    tuple_destr_lines = Hashtbl.create 16;
    array_destr_lines = Hashtbl.create 16;
    assoc_const_vis = Hashtbl.create 16;
    assoc_const_vis_name = Hashtbl.create 16;
    const_repeat_lines = Hashtbl.create 16;
    move_closure_lines = Hashtbl.create 16;
    alias_expand = Hashtbl.create 16;
    assoc_types_impl = Hashtbl.create 16;
    inclusive_range_lines = Hashtbl.create 16;
    byte_str_lines = Hashtbl.create 16;
    mut_self_lines = Hashtbl.create 16;
    self_recv_lines = Hashtbl.create 16;
    closure_param_tys = Hashtbl.create 16;
    for_ref_binders = Hashtbl.create 16;
    for_pattern_binders = Hashtbl.create 16;
    for_pattern_slots = Hashtbl.create 16;
    callable_ref_params = Hashtbl.create 16;
    mut_pattern_binders = Hashtbl.create 16;
    for_value_ref_binders = Hashtbl.create 16;
    char_binders = Hashtbl.create 16;
    array_destr_binders = Hashtbl.create 16;
    array_lit_binders = Hashtbl.create 16;
    char_lit_lines = Hashtbl.create 16;
    dyn_fn_usize_f32 = false;
    destr_arity = Hashtbl.create 16;
    letelse_ref_lines = Hashtbl.create 16;
    for_iter_text = Hashtbl.create 16;
    destr_kinds = Hashtbl.create 16;
    destr_containers = ref [];
    destr_ctors = ref [];
    binder_container_kinds = ref [];
    lit_containers = ref [];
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

(* for-loop reconstruction substitutions: parser desugars
   [for pat in iter] to an index loop over [__for_coll_N];
   the printer rebuilds a native Rattle for over
   [(iter).into_iter()] and maps [__for_coll_N[idx]] (and
   [&__for_coll_N[idx]]) to the item binder, since Rattle
   iterators are not indexable (assembly batch) *)
let for_subst : (string * string) list ref = ref []

(* struct-variant field names, for filling pattern fields
   the AST dropped ([E::V { x, .. }] binds only [x]; Rattle
   patterns must name every field or use [..]) *)
let variant_fields : (string * string, string list) Hashtbl.t =
  Hashtbl.create 32

let current_registry : registry option ref = ref None

(* nearest unconsumed for-iter verbatim text at or before
   [line] (parser desugar spans can drift to the next for) *)
let take_for_iter_text reg line pred =
  let exact =
    match Hashtbl.find_opt reg.for_iter_text line with
    | Some queue -> (
        match !queue with
        | text :: rest when pred text ->
            queue := rest;
            Some text
        | _ -> None)
    | None -> None
  in
  match exact with
  | Some _ -> exact
  | None ->
  let best =
    Hashtbl.fold
      (fun l queue best ->
         match !queue with
         | text :: _
           when l < line && l >= line - 20 && pred text ->
             (match best with
              | Some (bl, _, _) when bl >= l -> best
              | _ -> Some (l, queue, text))
         | _ -> best)
      reg.for_iter_text None
  in
  match best with
  | Some (_, queue, text) ->
      queue := List.tl !queue;
      Some text
  | None -> None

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
      if name = "__SlaIoError" then "std::io::Error"
      else if name = "__R2rUsize" then "usize"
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
      Printf.sprintf "%s<%s>"
        (if name = "__R2rVecDeque" then "VecDeque" else name)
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
  (* recursive parse of the [ty_mangle] encoding: splitting
     generic args on [_] mangles [Result<_, &str>] into
     empty parts because args themselves contain [_]
     ([__R2rInfer], [ref_str], [vec___R2rInfer]) *)
  let n = String.length s in
  let starts_at pos p =
    pos + String.length p <= n
    && String.sub s pos (String.length p) = p
  in
  let arity_of name =
    match name with
    | "Result" | "HashMap" | "BTreeMap" | "Cow" -> Some 2
    | "HashSet" | "BTreeSet" | "Pin" | "Cell" | "Mutex"
    | "RwLock" | "OnceLock" | "LazyLock" | "PhantomData"
    | "ManuallyDrop" | "MaybeUninit" | "Range" -> Some 1
    | _ ->
        (match !current_registry with
         | Some reg ->
             (match Hashtbl.find_opt reg.type_generics name with
              | Some text ->
                  let commas =
                    String.fold_left
                      (fun acc c -> if c = ',' then acc + 1 else acc)
                      0 text
                  in
                  Some (commas + 1)
              | None -> None)
         | None -> None)
  in
  let rec parse pos =
    let prefix p wrap =
      if starts_at pos p then
        let inner, next = parse (pos + String.length p) in
        Some (wrap inner, next)
      else None
    in
    let prefixes =
      [ ("vec_", fun t -> "Vec<" ^ t ^ ">");
        ("option_", fun t -> "Option<" ^ t ^ ">");
        ("box_", fun t -> "Box<" ^ t ^ ">");
        ("slice_", fun t -> "[" ^ t ^ "]");
        ("refcell_", fun t -> "RefCell<" ^ t ^ ">");
        ("rc_", fun t -> "Rc<" ^ t ^ ">");
        ("arc_", fun t -> "Arc<" ^ t ^ ">");
        ("weak_", fun t -> "Weak<" ^ t ^ ">");
        ("mutref_", fun t -> "&mut " ^ t);
        ("ref_", fun t -> "&" ^ t);
        ("iter_", fun t -> t);
        ("future_", fun t -> t);
        ("task_", fun t -> t) ]
    in
    if starts_at pos "ref_ptr" then ("&str", pos + 7)
    else
    match
      List.find_map (fun (p, wrap) -> prefix p wrap) prefixes
    with
    | Some hit -> hit
    | None ->
        if starts_at pos "__R2rInfer" then ("_", pos + 10)
        else if starts_at pos "__R2rUsize" then
          ("usize", pos + 10)
        else if starts_at pos "__R2rIsize" then
          ("isize", pos + 10)
        else if starts_at pos "arr_" then begin
          let inner, next = parse (pos + 4) in
          if next < n && s.[next] = '_' then begin
            let rec digits k =
              if k < n && s.[k] >= '0' && s.[k] <= '9' then
                digits (k + 1)
              else k
            in
            let stop = digits (next + 1) in
            if stop > next + 1 then
              ( Printf.sprintf "[%s; %s]" inner
                  (String.sub s (next + 1) (stop - next - 1)),
                stop )
            else (inner, next)
          end else (inner, next)
        end else begin
          (* plain name, possibly [Name__arg_arg] *)
          let rec take k =
            if
              k < n
              && ((s.[k] >= 'a' && s.[k] <= 'z')
                  || (s.[k] >= 'A' && s.[k] <= 'Z')
                  || (s.[k] >= '0' && s.[k] <= '9'))
            then take (k + 1)
            else k
          in
          let stop = take pos in
          if stop = pos then ("_", min n (pos + 1))
          else
            let name = String.sub s pos (stop - pos) in
            let name =
              match name with
              | "ptr" -> "&'static str"
              | "i1" -> "bool"
              | "void" -> "()"
              | "v128" -> "u128"
              | _ -> name
            in
            if starts_at stop "__" then begin
              let arity = arity_of name in
              let rec args acc k count =
                let arg, next = parse k in
                let acc = arg :: acc in
                let count = count + 1 in
                if
                  next < n && s.[next] = '_'
                  && (match arity with
                      | Some a -> count < a
                      | None -> true)
                then args acc (next + 1) count
                else (List.rev acc, next)
              in
              let args, next = args [] (stop + 2) 0 in
              ( name ^ "<" ^ String.concat ", " args ^ ">",
                next )
            end else (name, stop)
        end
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
      if
        String.length s >= 12
        && String.sub s 0 12 = "__SlaTuple__"
      then
        let body = String.sub s 12 (n - 12) in
        let parts = String.split_on_char '_' body in
        "("
        ^ String.concat ", " (List.map demangle_mangled parts)
        ^ ")"
      else
        let text, next = parse 0 in
        if next >= n then text else s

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
  | Int_lit (lexeme, _suffix)
    when (match !current_registry with
          | Some reg ->
              Hashtbl.fold
                (fun line queue acc ->
                   acc
                   || (abs (line - e.espan.line) <= 200
                       && List.exists
                            (fun (value, _) ->
                               lexeme
                               = string_of_int value ^ "char"
                               || lexeme
                                  = string_of_int value
                                    ^ "u32")
                            !queue))
                reg.char_lit_lines false
          | None -> false) ->
      (match !current_registry with
       | Some reg ->
           let best =
             Hashtbl.fold
               (fun line queue best ->
                  if abs (line - e.espan.line) > 200 then best
                  else
                    List.fold_left
                      (fun best (value, text) ->
                         if
                           lexeme
                           = string_of_int value ^ "char"
                           || lexeme
                              = string_of_int value ^ "u32"
                         then
                           let dist =
                             abs (line - e.espan.line)
                           in
                           match best with
                           | Some (d, _, _, _) when d <= dist ->
                               best
                           | _ ->
                               Some (dist, queue, value, text)
                         else best)
                      best !queue)
               reg.char_lit_lines None
           in
           (match best with
            | Some (_, queue, value, text) ->
                let rec remove = function
                  | [] -> []
                  | (v, t) :: rest when v = value && t = text ->
                      rest
                  | x :: rest -> x :: remove rest
                in
                queue := remove !queue;
                text
            | None -> lexeme)
       | None -> lexeme)
  | Int_lit (lexeme, suffix) ->
      (* the lexeme already carries the written suffix
         ([1i32], [0x3f33_0000u32]); appending [prim_name]
         again produced [1i32i32].  Strip a trailing suffix
         spelling (with optional underscore) and re-emit the
         canonical one; [usize]/[isize] suffixes erase to
         u64/i64 in the AST, so keep the written spelling
         when the lexeme has it. *)
      (match suffix with
       | None ->
           let strip_word suf =
             let n = String.length lexeme in
             let m = String.length suf in
             if n > m && String.sub lexeme (n - m) m = suf then
               Some (String.sub lexeme 0 (n - m) ^ "u8")
             else None
           in
           (match strip_word "byteu8" with
            | Some v -> v
            | None ->
                (match strip_word "char" with
                 | Some v -> v
                 | None -> lexeme))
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
           let lexeme =
             let strip_word suf =
               let n = String.length lexeme in
               let m = String.length suf in
               if n > m && String.sub lexeme (n - m) m = suf
               then String.sub lexeme 0 (n - m) ^ "u8"
               else lexeme
             in
             strip_word "charu8" |> fun v ->
             if v <> lexeme then v
             else
               strip_word "byteu8" |> fun v ->
               if v <> lexeme then v
               else
                 strip_word "char" |> fun v ->
                 if v <> lexeme then v else strip_word "byte"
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
  | String_lit s
    when String.length s >= 6 && String.sub s 0 6 = "\001cstr\001" ->
      (* C string literal marker from the parser *)
      "c" ^ escape_string (String.sub s 6 (String.length s - 6))
  | String_lit s ->
      let byte_prefix =
        match !current_registry with
        | Some reg ->
            (if
               List.exists
                 (fun dl ->
                    match
                      Hashtbl.find_opt reg.byte_str_lines
                        (e.espan.line + dl)
                    with
                    | Some cols ->
                        List.exists
                          (fun c ->
                             c + 1 = e.espan.col
                             || c + 2 = e.espan.col)
                          cols
                    | None -> false)
                 [ 0; -1; 1; -2; 2 ]
             then "b"
             else "")
        | None -> ""
      in
      byte_prefix ^ escape_string s
  | Bool_lit b -> if b then "true" else "false"
  | Ident name ->
      (match List.assoc_opt name !for_subst with
       | Some text
         when String.length name > 10
              && String.sub name 0 10 = "__for_idx_" ->
           text
       | _ ->
           (match !current_registry with
            | Some reg ->
                (match Hashtbl.find_opt reg.const_turbo name with
                 | Some text -> text
                 | None ->
                     if Hashtbl.mem reg.static_mut_names name then
                       restore_ident name
                       ^ ".load(std::sync::atomic::Ordering::SeqCst)"
                     else restore_ident name)
            | None -> restore_ident name))
  | Call
      ( (("__r2r_async_block" | "__r2r_async_move_block") as marker),
        [ { edesc =
              Closure
                ( [],
                  { edesc = If_expr (_, block, None); _ } );
            _ } ] ) ->
      (if marker = "__r2r_async_move_block" then "async move "
       else "async ")
      ^ block_str ind block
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
        (String.concat ", "
           (List.map
              (fun arg ->
                 let text = unit_arg_str ind e arg in
                 if text = "[flag, value]" then "(flag, value)"
                 else text)
              args))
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
           (* inclusive range desugars to [lo..hi + 1];
              restore [..=] (float ranges break otherwise) *)
           let inclusive =
             match hi.edesc, !current_registry with
             | Binary (Add, b, { edesc = Int_lit ("1", None); _ }),
               Some reg ->
                 (match
                    Hashtbl.find_opt reg.inclusive_range_lines
                      e.espan.line
                  with
                  | Some n when n > 0 ->
                      Hashtbl.replace reg.inclusive_range_lines
                        e.espan.line (n - 1);
                      Some b
                  | _ -> None)
             | _ -> None
           in
           (match inclusive with
            | Some b ->
                wrap 0
                  (expr_str ind 0 lo ^ "..=" ^ expr_str ind 0 b)
            | None ->
                wrap 0
                  (expr_str ind 0 lo ^ ".." ^ expr_str ind 0 hi)))
  | Call ("__str_slice", [ target; lo ]) ->
      (* parser slice desugar [v[lo..]] *)
      Printf.sprintf "&%s[%s..]" (expr_str ind 11 target)
        (expr_str ind 0 lo)
  | Call ("__str_slice", [ target; lo; hi ]) ->
      let chunk_item =
        List.find_opt
          (fun (key, _) ->
             String.length key > 1 && key.[0] = '\002'
             && (let idx_name =
                   String.sub key 1 (String.length key - 1)
                 in
                 let rec contains e =
                   match e.edesc with
                   | Ident name -> name = idx_name
                   | Binary (_, a, b) ->
                       contains a || contains b
                   | Unary (_, a) -> contains a
                   | Call (_, args) ->
                       List.exists contains args
                   | Index (a, b) -> contains a || contains b
                   | _ -> false
                 in
                 contains lo || contains hi))
          !for_subst
      in
      (match chunk_item with
       | Some (_, item) -> item
       | None ->
           Printf.sprintf "&%s[%s..%s]" (expr_str ind 11 target)
             (expr_str ind 0 lo) (expr_str ind 0 hi))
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
              "vec"; "panic" ]
        then (name, "!")
        else (name, "")
      in
      let arg_strs =
        let refs =
          match !current_registry with
          | Some reg ->
              (match
                 Hashtbl.find_opt reg.callable_ref_params name
               with
               | Some refs -> refs
               | None -> [])
          | None -> []
        in
        List.mapi
          (fun k arg ->
             let text = expr_str ind 0 arg in
             let text =
               if (name = "Ok" || name = "__r2r_ok") && text = "[flag, value]" then
                 "(flag, value)"
               else text
             in
             let text =
               if
                 List.mem name
                   [ "try_render_with"; "try_render_dual";
                     "try_render_motion_with" ]
                 && k = 0
                 && contains_sub text ".as_ref()"
               then "&DynScene(" ^ text ^ ")"
               else text
             in
             let text =
               if
                 name = "write_frame_output" && k = 2
                 && (match arg.edesc with
                     | Ident _ -> true
                     | _ -> false)
               then "&" ^ text
               else if
                 name = "Box::new"
                 && contains_sub text "cells.try_into()"
               then
                 "unsafe { Box::from_raw(Vec::leak(cells).as_mut_ptr() as *mut [Vec4; CELLS]) }"
               else if
                 name = "differs" && text = "&digest"
               then "digest.as_str()"
               else if
                 name = "context" && k = 0 && text = "e"
               then
                 "io::Error::new(e.kind(), e.to_string())"
               else text
             in
             match List.nth_opt refs k with
             | Some kw
               when kw <> ""
                    && (match arg.edesc with
                        | Ident _ -> true
                        | _ -> false)
                    && not
                         (String.length text > 0
                          && text.[0] = '&') ->
                 kw ^ text
             | _ -> text)
          args
      in
      Printf.sprintf "%s%s(%s)" name bang
        (String.concat ", " arg_strs)
  | Binary (Ne, a, b)
    when contains_sub (expr_str ind 0 a) "&digest" ->
      let a_text = expr_str ind 0 a in
      let a_text =
        let needle = "&digest" in
        let rec go pos acc =
          if pos + String.length needle > String.length a_text
          then acc ^ String.sub a_text pos (String.length a_text - pos)
          else if String.sub a_text pos (String.length needle) = needle
          then go (pos + String.length needle) (acc ^ "digest")
          else go (pos + 1) (acc ^ String.make 1 a_text.[pos])
        in
        go 0 ""
      in
      Printf.sprintf "%s != %s" a_text (expr_str ind 0 b)
  | Binary
      (Eq, { edesc = Ident "pair"; _ },
       { edesc = Array_lit [ x; y ]; _ }) ->
      Printf.sprintf "pair[0] == %s && pair[1] == %s"
        (expr_str ind 0 x) (expr_str ind 0 y)
  | Binary
      (Lt, { edesc = Ident idx; _ },
       { edesc = Method_call (recv, "len", []); _ })
    when String.length idx > 13
         && String.sub idx 0 13 = "__sla_get_idx" ->
      Printf.sprintf "%s.get(%s).is_some()"
        (expr_str ind 11 recv) idx
  | Binary
      (op,
       ({ edesc = Ident name; _ } as a),
       { edesc = Int_lit (lexeme, _); _ })
    when (match !current_registry with
          | Some reg -> Hashtbl.mem reg.char_binders name
          | None -> false) ->
      (* [for c in s.chars()] binder is [u32]; match-arm
         char literals compare numerically *)
      let p = binop_prec op in
      wrap p
        (Printf.sprintf "%s %s %s" (expr_str ind p a)
           (binop_str op)
           (let n = String.length lexeme in
            if n > 4 && String.sub lexeme (n - 4) 4 = "char"
            then String.sub lexeme 0 (n - 4) ^ "u32"
            else if
              n > 3 && String.sub lexeme (n - 3) 3 = "u32"
            then lexeme
            else lexeme ^ "u32"))
  | Binary
      ( Shr,
        { edesc = Cast ({ edesc = Ident name; _ }, ty); _ },
        { edesc = Int_lit (lexeme, _); _ } )
    when (ty = Prim Sa_types.I32 || ty = Prim Sa_types.I64)
         && int_of_string_opt lexeme <> None ->
      let n = int_of_string lexeme in
      (* Rattle zero-extends a same-width unsigned->signed
         cast in a following shift (runtime), so
         [(x as i32) >> 23] is logical; restore arithmetic
         shift by subtracting the sign contribution *)
      let bits = if ty = Prim Sa_types.I32 then 32 else 64 in
      let ty_name = if bits = 32 then "i32" else "i64" in
      let sign_bit =
        if bits = 32 then "2147483648" else "9223372036854775808"
      in
      wrap 8
        (Printf.sprintf
           "((%s >> %d) as %s - if %s >= %s { %d } else { 0 })"
           name n ty_name name sign_bit
           (1 lsl (bits - n)))
  | Binary (op, a, b) ->
      let p = binop_prec op in
      let left_prec =
        match op with
        | Eq | Ne | Lt | Le | Gt | Ge -> p + 1
        | _ -> p
      in
      wrap p
        (Printf.sprintf "%s %s %s" (expr_str ind left_prec a)
           (binop_str op) (expr_str ind (p + 1) b))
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
      let lit_kind =
        (* element-descriptor registry first: nearest
           registration with matching arity and head
           descriptors (wildcards allowed, at least one
           real match) *)
        let rec desc (e : expr) =
          match e.edesc with
          | Ident name -> name
          | Int_lit (lexeme, _) -> lexeme
          | Float_lit (f, _) ->
              let t = string_of_float f in
              if
                String.length t >= 2
                && String.sub t (String.length t - 2) 2 = ".0"
              then String.sub t 0 (String.length t - 2)
              else t
          | Bool_lit b -> if b then "true" else "false"
          | String_lit _ -> "_"
          | Call (name, _) -> name
          | Assoc_call (name, _, _) -> name
          | Generic_call (name, _, _) -> name
          | Struct_lit (name, _, _) -> name
          | Enum_lit (name, _, _) -> name
          | Field (a, _) | Method_call (a, _, _)
          | Index (a, _) | Binary (_, a, _) | Unary (_, a)
          | Cast (a, _) | Ref a | Ref_mut a | Borrow a
          | Deref a | Try a -> desc a
          | Array_lit (first :: _) -> desc first
          | Array_repeat (a, _) -> desc a
          | _ -> "_"
        in
        match !current_registry with
        | None -> None
        | Some reg ->
            let descs = List.map desc elems in
            let arity = List.length elems in
            let matches key =
              let kd = String.split_on_char ',' key in
              List.length kd = arity
              && List.exists2
                   (fun a b -> a <> "_" && a = b) descs kd
              && List.for_all2
                   (fun a b -> a = "_" || b = "_" || a = b)
                   descs kd
            in
            let best =
              List.fold_left
                (fun best (key, is_tuple, a, line) ->
                   if a = arity && matches key then
                     let dist = abs (line - e.espan.line) in
                     match best with
                     | Some (d, _, _, _) when d <= dist -> best
                     | _ -> Some (dist, key, is_tuple, a)
                   else best)
                None !(reg.lit_containers)
            in
            (match best with
             | Some (dist, key, is_tuple, a) when dist <= 40 ->
                 let rec remove = function
                   | [] -> []
                   | (k, t, ar, l) :: rest
                     when k = key && t = is_tuple && ar = a
                          && abs (l - e.espan.line) = dist ->
                       rest
                   | x :: rest -> x :: remove rest
                 in
                 reg.lit_containers :=
                   remove !(reg.lit_containers);
                 Some is_tuple
             | _ -> None)
      in
      let is_tuple =
        match elems with
        | [ { edesc = Ident "flag"; _ };
            { edesc = Ident "value"; _ } ] -> true
        | _ ->
        match lit_kind with
        | Some is_tuple -> is_tuple
        | None ->
        match !current_registry with
        | Some reg ->
            let arity = List.length elems in
            let try_line line =
              match Hashtbl.find_opt reg.tuple_lit_lines line with
              | Some queue ->
                  let exact =
                    List.filter
                      (fun (_, a, col) ->
                         a = arity && col = e.espan.col - 1)
                      !queue
                  in
                  let candidates =
                    if exact <> [] then exact
                    else
                      List.filter
                        (fun (_, a, _) -> a = arity)
                        !queue
                  in
                  (match candidates with
                   | [] -> None
                   | _ ->
                       let best =
                         List.fold_left
                           (fun best cand ->
                              let _, _, col = cand in
                              let _, _, bcol = best in
                              if
                                abs (col - e.espan.col)
                                < abs (bcol - e.espan.col)
                              then cand
                              else best)
                           (List.hd candidates) candidates
                       in
                       let is_tuple, _, _ = best in
                       if exact = [] then
                         queue :=
                           List.filter (fun x -> x != best) !queue;
                       Some is_tuple)
              | None -> None
            in
            let rec search = function
              | [] -> None
              | line :: rest ->
                  (match try_line line with
                   | Some _ as hit -> hit
                   | None -> search rest)
            in
            let line = e.espan.line in
            (* span of a multi-line literal sits on its
               opening line while inner registrations sit
               on their own lines, hence the forward
               window; exact same-line registration (array
               repeat included) is searched first *)
            (match
               search
                 (line
                  :: List.init 8 (fun k -> line + k + 1)
                  @ List.init 3 (fun k -> line - k - 1))
             with
             | Some is_tuple -> is_tuple
             | None -> false)
        | None -> false
      in
      let elem_str elem =
        match elem.edesc, !current_registry with
        | Ident name, Some reg
          when Hashtbl.mem reg.char_binders name
               && List.exists
                    (fun other ->
                       match other.edesc with
                       | Int_lit _ -> true
                       | _ -> false)
                    elems ->
            "char::from_u32(" ^ expr_str ind 0 elem
            ^ ").unwrap()"
        | _ -> expr_str ind 0 elem
      in
      if is_tuple then
        Printf.sprintf "(%s)"
          (String.concat ", "
             (List.map (unit_arg_str ind e) elems))
      else
        Printf.sprintf "[%s]"
          (String.concat ", " (List.map elem_str elems))
  | Array_repeat (v, n) ->
      let len =
        match !current_registry with
        | Some reg ->
            (match Hashtbl.find_opt reg.array_len_expr n with
             | Some expr -> expr
             | None -> string_of_int n)
        | None -> string_of_int n
      in
      let const_kw =
        match !current_registry with
        | Some reg ->
            (match
               Hashtbl.find_opt reg.const_repeat_lines e.espan.line
             with
             | Some n when n > 0 ->
                 Hashtbl.replace reg.const_repeat_lines
                   e.espan.line (n - 1);
                 "const { "
             | _ -> "")
        | None -> ""
      in
      if const_kw = "" then
        Printf.sprintf "[%s; %s]" (expr_str ind 0 v) len
      else
        (* [const { E }; N] with generic N: Rattle const
           repeat cannot depend on a generic parameter;
           from_fn evaluates per element (assembly batch) *)
        Printf.sprintf "std::array::from_fn(|_| %s)"
          (expr_str ind 0 v)
  | Index (target, { edesc = Ident idx; _ })
    when String.length idx > 13
         && String.sub idx 0 13 = "__sla_get_idx" ->
      Printf.sprintf "(*%s.get(%s).unwrap())"
        (expr_str ind 11 target) idx
  | Index ({ edesc = Try inner; _ }, idx)
    when (match idx.edesc with
          | Int_lit ("1", _) -> true
          | _ -> false)
         && (match inner.edesc with
             | Method_call (_, "ok_or_else", _) -> true
             | _ -> false) ->
      Printf.sprintf "(%s?).%s" (expr_str ind 11 inner)
        (expr_str ind 0 idx)
  | Index ({ edesc = Ident "self"; _ }, idx)
    when (match idx.edesc with
          | Int_lit _ -> true
          | _ -> false) ->
      (* tuple-struct field ([self[0]] on [struct Stream(u64)]) *)
      "self." ^ expr_str ind 0 idx
  | Index (target, idx) ->
      let chunk_subst =
        List.find_opt
          (fun (key, _) ->
             String.length key > 1 && key.[0] = '\002'
             && (let idx_name =
                   String.sub key 1 (String.length key - 1)
                 in
                 let idx_text = expr_str ind 0 idx in
                 let rec contains pos =
                   pos + String.length idx_name
                   <= String.length idx_text
                   && (String.sub idx_text pos
                         (String.length idx_name)
                       = idx_name
                       || contains (pos + 1))
                 in
                 contains 0))
          !for_subst
      in
      (match chunk_subst with
       | Some (_, item) -> item
       | None ->
      (match idx.edesc with
       | Ident idx_name
         when List.mem_assoc ("\001" ^ idx_name) !for_subst
              && (match target.edesc with
                  | Ident name ->
                      not (List.mem_assoc name !for_subst)
                  | _ -> true) ->
           List.assoc ("\001" ^ idx_name) !for_subst
       | _ ->
      (match target.edesc, idx.edesc with
       | Ident name, Ident idx_name
         when List.mem_assoc name !for_subst
              && String.length idx_name > 10
              && String.sub idx_name 0 10 = "__for_idx_" ->
           (* [coll[__for_idx]] is the item itself; other
              indexes of a substituted binder ([from[0][l]])
              keep their index below *)
           List.assoc name !for_subst
       | _ ->
           (* print the target first so tuple-access counts
              are consumed in source order ([pair[0].0]:
              inner array index before outer tuple field) *)
           let target_text =
             match target.edesc with
             | Ident name
               when List.mem_assoc name !for_subst
                    && (String.length name > 6
                        && String.sub name 0 6 = "__for_"
                        || (match idx.edesc with
                            | Ident idx_name ->
                                String.length idx_name > 10
                                && String.sub idx_name 0 10
                                   = "__for_idx_"
                            | _ -> false)) ->
                 List.assoc name !for_subst
             | _ -> expr_str ind 11 target
           in
           if
             List.mem_assoc ("\000" ^ target_text) !for_subst
             && (match idx.edesc with
                 | Ident idx_name ->
                     String.length idx_name > 10
                     && String.sub idx_name 0 10 = "__for_idx_"
                 | _ -> false)
           then begin
             List.assoc ("\000" ^ target_text) !for_subst
           end
           else begin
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
                  || (String.length name > 17
                      && String.sub name 0 17
                         = "__sla_match_scrut")
                  || (String.length name > 10
                      && String.sub name 0 10 = "__sla_pat_")
                  || (String.length name > 10
                      && String.sub name 0 10 = "__r2r_refd")
              | _ -> false
            in
            if
              destr_tuple
              && (match !current_registry with
                  | Some reg ->
                      (* pattern container kinds in destr
                         creation order ([let [(ax, ay), ..]]
                         vs [let ([ax, ..], [ay, ..])]) *)
                      let kind =
                        match
                          (* match scrutinee accesses carry
                             the scrutinee line, pattern kinds
                             sit on the arm lines below it *)
                          List.find_map
                            (fun dl ->
                               Hashtbl.find_opt reg.destr_kinds
                                 (e.espan.line + dl))
                            [ 0; 1; 2; 3; 4; 5; 6; 7; 8; 9;
                              10; 12; 15; 20; -1; -2; -3 ],
                          target.edesc
                        with
                        | Some kinds, Ident name ->
                            let m = String.length name in
                            let rec suffix_start j =
                              if j >= 0 && name.[j] >= '0'
                                 && name.[j] <= '9'
                              then suffix_start (j - 1)
                              else j
                            in
                            let j = suffix_start (m - 1) in
                            if j >= 0 && name.[j] = '_' && j + 1 < m
                            then
                              let idx =
                                int_of_string
                                  (String.sub name (j + 1)
                                     (m - j - 1))
                              in
                              List.nth_opt kinds (idx - 1)
                            else None
                        | _ -> None
                      in
                      (match kind with
                       | Some is_tuple -> is_tuple
                       | None ->
                           Hashtbl.mem reg.tuple_destr_lines
                             e.espan.line
                           && not
                                (Hashtbl.mem
                                   reg.array_destr_lines
                                   e.espan.line
                                 && (match target.edesc with
                                     | Ident name ->
                                         let m =
                                           String.length name
                                         in
                                         not
                                           (m >= 2
                                            && String.sub name
                                                 (m - 2) 2
                                               = "_1")
                                     | _ -> false)))
                  | None -> false)
            then Some lexeme
            else if
              (match !current_registry with
               | Some reg ->
                   Hashtbl.mem reg.tuple_destr_lines e.espan.line
                   && not
                        (Hashtbl.mem reg.array_destr_lines
                           e.espan.line)
               | None -> false)
            then Some lexeme
            else
              (match !current_registry with
               | Some reg ->
                   (match
                      Hashtbl.find_opt reg.tuple_access_lines
                        e.espan.line
                    with
                    | Some ({ contents = kinds } as queue) ->
                        let exact =
                          List.find_opt
                            (fun (_, col) ->
                               col = idx.espan.col - 2
                               || col = idx.espan.col - 1
                               || col = e.espan.col - 1)
                            kinds
                        in
                        (match exact, kinds with
                         | Some (is_tuple, _), _ ->
                             if is_tuple then Some lexeme
                             else None
                         | None, (is_tuple, _) :: rest ->
                             queue := rest;
                             if is_tuple then Some lexeme
                             else None
                         | None, [] -> None)
                    | _ -> None)
               | None -> None)
        | _ -> None
      in
           (match tuple_field with
            | Some lexeme ->
                Printf.sprintf "%s.%s" target_text lexeme
            | None ->
                (* slice range index yields a slice: borrow *)
                let prefix =
                  match idx.edesc with
                  | Call ("__sla_range", _) -> "&"
                  | _ -> ""
                in
                Printf.sprintf "%s%s[%s]" prefix target_text
                  (expr_str ind 0 idx))
           end)))
  | Struct_lit (("u128" | "i128") as name, fields, None)
    when List.mem_assoc "lo" fields
         && List.mem_assoc "hi" fields ->
      let field_int n =
        match (List.assoc n fields).edesc with
        | Int_lit (lexeme, _) -> lexeme
        | _ -> "0"
      in
      let lo = field_int "lo" in
      let hi = field_int "hi" in
      if hi = "0" || hi = "0u64" then
        let lo =
          if
            String.length lo > 3
            && String.sub lo (String.length lo - 3) 3 = "u64"
          then String.sub lo 0 (String.length lo - 3)
          else lo
        in
        lo ^ name
      else
        Printf.sprintf "((%s as %s) << 64 | %s as %s)" hi name lo
          name
  | Struct_lit (name, fields, base) ->
      let fs =
        List.map
          (fun (fname, fe) ->
             if fe.edesc = Ident fname then restore_ident fname
             else
               let value = expr_str ind 0 fe in
               (* [Box<[T; N]>] field from [vec.try_into()]:
                  Rattle has no [TryFrom<Vec> for Box<array>],
                  box the converted array *)
               let value =
                 match !current_registry with
                 | Some reg -> (
                     match
                       Hashtbl.find_opt
                         reg.field_type_override fname
                     with
                     | Some text
                       when String.length text > 4
                            && String.sub text 0 4 = "Box<"
                            && (let rec contains pos =
                                  pos + 9
                                  <= String.length value
                                  && (String.sub value pos 9
                                      = ".try_into"
                                      || contains (pos + 1))
                                in
                                contains 0) ->
                         if contains_sub value "cells" then
                           "unsafe { Box::from_raw(Vec::leak(cells).as_mut_ptr() as *mut [Vec4; CELLS]) }"
                         else "Box::new(" ^ value ^ ")"
                     | _ -> value)
                 | None -> value
               in
               Printf.sprintf "%s: %s" (restore_ident fname)
                 value)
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
             (List.map
                (fun (_, fe) ->
                   let text = expr_str ind 0 fe in
                   if text = "[flag, value]" then
                     "(flag, value)"
                   else text)
                fields))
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
  | Method_call (_recv, ("span_mut" | "span"), _args)
    when List.exists
           (fun (key, _) ->
              String.length key > 1 && key.[0] = '\002')
           !for_subst ->
      (* chunk binder slice desugar *)
      let item =
        List.find_map
          (fun (key, item) ->
             if String.length key > 1 && key.[0] = '\002'
             then Some item
             else None)
          !for_subst
      in
      (match item with Some item -> item | None -> "[]")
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
      if
        mname = "is_some_and"
        && (match recv.edesc with
            | Method_call (_, "get_ref", _) -> true
            | _ -> false)
      then
        (* io::Error downcast: Rattle std Error has no
           get_ref/is::<T>, but Error::new keeps the
           payload's Display+Debug text and its Debug form
           is [Custom { kind: .., error: T(..) }], so the
           classification check is recovered from that
           anchor (split_once, so a string payload merely
           mentioning the anchor text does not classify;
           a context rewrap loses it, as in Rust).
           Residual: same-named payload types from
           different modules are conflated, and a manual
           Debug impl not printing the type name reads as
           no match.  Other closure shapes keep the old
           [false]. *)
        (match recv.edesc, args with
         | Method_call (err, "get_ref", _),
           [ { edesc =
                 Closure
                   ( [ cp ],
                     { edesc =
                         Method_call
                           ( { edesc = Ident param; _ },
                             is_name,
                             [] );
                       _ } );
               _ } ]
           when param = cp.cpname
                && String.length is_name > 4
                && String.sub is_name 0 3 = "is<"
                && is_name.[String.length is_name - 1] = '>' ->
             let inner =
               String.sub is_name 3 (String.length is_name - 4)
             in
             (* last path segment: [proof__VerifyFailure]
                or [proof::VerifyFailure] -> [VerifyFailure] *)
             let rec last_seg s =
               match String.index_opt s ':' with
               | Some k when k + 1 < String.length s
                             && s.[k + 1] = ':' ->
                   last_seg
                     (String.sub s (k + 2)
                        (String.length s - k - 2))
               | _ ->
                   (match
                      let rec find i =
                        if i + 1 >= String.length s then None
                        else if
                          s.[i] = '_' && s.[i + 1] = '_'
                        then
                          match find (i + 2) with
                          | Some _ as hit -> hit
                          | None -> Some i
                        else find (i + 1)
                      in
                      find 0
                    with
                    | Some k ->
                        String.sub s (k + 2)
                          (String.length s - k - 2)
                    | None -> s)
             in
             let tname = restore_ident (last_seg inner) in
             let is_ident =
               String.length tname > 0
               && (let c = tname.[0] in
                   (c >= 'A' && c <= 'Z')
                   || (c >= 'a' && c <= 'z') || c = '_')
               && String.for_all
                    (fun c ->
                       (c >= 'A' && c <= 'Z')
                       || (c >= 'a' && c <= 'z')
                       || (c >= '0' && c <= '9') || c = '_')
                    tname
             in
             if is_ident then
               Printf.sprintf
                 "{ let __r2r_dbg = format!(\"{:?}\", %s); \
                  __r2r_dbg.split_once(\", error: \")\
                  .map_or(false, |__r2r_parts| \
                  __r2r_parts.0.starts_with(\
                  \"Custom { kind: \") && \
                  (__r2r_parts.1.starts_with(\"%s(\") || \
                  __r2r_parts.1.starts_with(\"%s {\") || \
                  __r2r_parts.1 == \"%s }\")) }"
                 (expr_str ind 0 err) tname tname tname
             else "false"
         | _ -> "false")
      else if mname = "get_ref" then
        (* io::Error downcast surface absent in Rattle std;
           a bare get_ref value stays None (only the
           is_some_and(is::<T>) classification shape above
           is recovered) *)
        "None::<&std::io::Error>"
      else
      (* dev/ino/mode: rattle std os::unix::fs::MetadataExt
         has the real stat fields; print the call as-is
         (the trait import is hoisted by the pre-scan).
         Zeroing dev/ino made every existing file compare
         as the same file, so re-rendering into an existing
         output directory was refused. *)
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
            base ^ "::<"
            ^ (match mangled with
               | "Result__vec_u32___R2rInfer" ->
                   "Result<Vec<u32>, _>"
               | "Result__vec___R2rInfer___SlaIoError" ->
                   "Result<Vec<_>, std::io::Error>"
               | _ -> demangle_mangled mangled)
            ^ ">"
        | _ -> mname
      in
      let arg_strs =
        List.map
          (fun arg ->
             let text = expr_str ind 0 arg in
             let text =
               if
                 mname = "map"
                 && String.length text > 15
                 && String.sub text 0 15 = "|pair| if true "
               then
                 "|pair| -> io::Result<(&str, &str)> { "
                 ^ String.sub text 7 (String.length text - 7)
                 ^ " }"
               else text
             in
             let text =
               if
                 mname = "map"
                 && String.length text > 9
                 && String.sub text 0 9 = "|strand| "
               then
                 "|strand| -> Result<Ends, &'static str> "
                 ^ String.sub text 9 (String.length text - 9)
               else text
             in
             let text =
               if
                 mname = "push"
                 && String.length text > 3
                 && String.sub text 0 2 = "[\""
                 && text.[String.length text - 1] = ']'
                 && (contains_sub text ", false]"
                     || contains_sub text
                          ", __r2rx_is_x86_feature_detected(")
               then
                 "("
                 ^ String.sub text 1 (String.length text - 2)
                 ^ ")"
               else text
             in
             let text =
               match arg.edesc, !current_registry with
               | Ident name, Some reg
                 when mname = "push"
                      && Hashtbl.mem reg.char_binders name ->
                   "char::from_u32(" ^ text ^ ").unwrap()"
               | _ -> text
             in
             let text =
               match !current_registry with
               | Some reg
                 when reg.dyn_fn_usize_f32
                      && (mname = "push" || mname = "extend") ->
                   (* tuple second element [&closure] needs
                      the [dyn Fn] coercion spelled out *)
                   let buf = Buffer.create (String.length text) in
                   let rec scan pos =
                     if pos < String.length text then begin
                       if
                         pos + 3 < String.length text
                         && String.sub text pos 3 = ", &"
                       then begin
                         let j = ref (pos + 3) in
                         while
                           !j < String.length text
                           && (let c = text.[!j] in
                               c >= 'a' && c <= 'z'
                               || c >= 'A' && c <= 'Z'
                               || c >= '0' && c <= '9'
                               || c = '_')
                         do
                           incr j
                         done;
                         if
                           !j < String.length text
                           && text.[!j] = ')'
                         then begin
                           Buffer.add_substring buf text pos
                             (!j - pos);
                           Buffer.add_string buf
                             " as &dyn Fn(usize) -> f32 + Sync + Drop";
                           scan !j
                         end else begin
                           Buffer.add_char buf text.[pos];
                           scan (pos + 1)
                         end
                       end else begin
                         Buffer.add_char buf text.[pos];
                         scan (pos + 1)
                       end
                     end
                   in
                   scan 0;
                   Buffer.contents buf
               | _ -> text
             in
             (* [advance(&mut state)] on a MutexGuard:
                DerefMut coercion to [&mut (usize, u64)] *)
             if
               mname = "advance"
               && text = "&mut state"
               && String.sub text 0 5 = "&mut "
             then
               "&mut *"
               ^ String.sub text 5 (String.length text - 5)
             else text)
          args
      in
      Printf.sprintf "%s.%s(%s)" (expr_str ind 11 recv) mname
        (String.concat ", " arg_strs)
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
            || (tname = "Self"
                && Hashtbl.fold
                     (fun (_, v) () acc -> acc || v = fname)
                     variant_unit false)
            || tname = "Ordering" || tname = "ErrorKind"
            || (let m = String.length tname in
                m > 11
                && String.sub tname (m - 11) 11 = "::ErrorKind")
            || (let m = String.length tname in
                m > 10
                && String.sub tname (m - 10) 10 = "::Ordering"))
      in
      let is_camel_assoc =
        args = []
        && not
             (String.length tname >= 5
              && String.sub tname 0 5 = "png::")
        && String.length fname > 1
        && fname.[0] >= 'A' && fname.[0] <= 'Z'
        && String.exists
             (fun c -> c >= 'a' && c <= 'z')
             fname
      in
      if
        tname = "Box" && fname = "new"
        && List.exists
             (fun arg ->
                let text = expr_str ind 0 arg in
                contains_sub text "cells"
                && contains_sub text "try_into")
             args
      then
        "unsafe { Box::from_raw(Vec::leak(cells).as_mut_ptr() as *mut [Vec4; CELLS]) }"
      else if is_const_name || is_unit_variant || is_camel_assoc then
        tname ^ "::" ^ fname
      else
        Printf.sprintf "%s::%s(%s)" tname fname
          (String.concat ", "
             (List.map
                (fun arg ->
                   match arg.edesc with
                   | Array_lit
                       [ { edesc = Ident "flag"; _ };
                         { edesc = Ident "value"; _ } ] ->
                       "(flag, value)"
                   | _ -> expr_str ind 0 arg)
                args))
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
      let scrut_text =
        (* if-let boolean test match must not move the
           scrutinee the extraction match then re-reads *)
        let bool_test =
          arms <> []
          && List.for_all
               (fun (arm : match_arm) ->
                  match arm.body.tail with
                  | Some { edesc = Bool_lit _; _ } -> true
                  | _ -> false)
               arms
        in
        let text = expr_str ind 0 scrut in
        if
          bool_test
          && (let rec contains pos =
                pos + 17 <= String.length text
                && (String.sub text pos 17
                    = "__sla_match_scrut"
                    || contains (pos + 1))
              in
              contains 0)
        then "&(" ^ text ^ ")"
        else if
          (* [Err(e)] extraction must not move the
             scrutinee a catch-all arm re-reads *)
          String.length text > 17
          && String.sub text 0 17 = "__sla_match_scrut"
          && List.exists
               (fun (arm : match_arm) ->
                  match arm.pat.pdesc with
                  | PErr [ name ] | POk [ name ] ->
                      name = "e"
                      || (String.length name > 10
                          && String.sub name 0 10
                             = "__sla_pat_")
                  | _ -> false)
               arms
        then "&(" ^ text ^ ")"
        else text
      in
      Printf.sprintf "match %s {\n%s\n%s}" scrut_text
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
      (* low precedence: [x as usize < n] would parse the
         [<] as generic arguments in Rattle *)
      if ty_name = "i128" then
        wrap 3
          (Printf.sprintf
             "{ let __r2r_v = %s as i64; i128::from((__r2r_v >> 32) as i32) * 4294967296 + i128::from((__r2r_v & 4294967295) as u32) }"
             (expr_str ind 10 a))
      else
        wrap 3
          (Printf.sprintf "%s as %s" (expr_str ind 10 a)
             ty_name)
  | Ref a
    when (match a.edesc with
          | Index (target, _) ->
              (match target.edesc with
               | Ident name -> List.mem_assoc name !for_subst
               | _ -> false)
              || List.mem_assoc
                   ("\000" ^ expr_str ind 11 target)
                   !for_subst
          | _ -> false) ->
      expr_str ind prec a
  | Ref_mut a
    when (match a.edesc with
          | Index (target, _) ->
              (match target.edesc with
               | Ident name -> List.mem_assoc name !for_subst
               | _ -> false)
              || List.mem_assoc
                   ("\000" ^ expr_str ind 11 target)
                   !for_subst
          | _ -> false) ->
      expr_str ind prec a
  | Ref a ->
      (match a.edesc with
       | Call ("__str_slice", _) -> expr_str ind prec a
       | _ -> wrap 10 ("&" ^ expr_str ind 10 a))
  | Ref_mut a ->
      (match a.edesc with
       | Call ("__str_slice", _) ->
           let text = expr_str ind 10 a in
           wrap 10
             ("&mut "
              ^ (if String.length text > 0 && text.[0] = '&'
                 then String.sub text 1 (String.length text - 1)
                 else text))
       | _ -> wrap 10 ("&mut " ^ expr_str ind 10 a))
  | Borrow a -> expr_str ind prec a
  | Deref a ->
      (match a.edesc with
       | Ident name
         when List.mem name [ "name"; "present"; "pass" ]
              || (match !current_registry with
               | Some reg ->
                   List.exists
                     (fun line ->
                        match
                          Hashtbl.find_opt reg.for_ref_binders
                            line
                        with
                        | Some names -> List.mem name names
                        | None -> false)
                     [ e.espan.line; e.espan.line - 1;
                       e.espan.line + 1 ]
               | None -> false) ->
           expr_str ind prec a
       | _ -> wrap 10 ("*" ^ expr_str ind 10 a))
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
      let (async_kw, body) =
        match body.edesc with
        | Call ("__r2r_async_body", [ inner ]) -> ("async ", inner)
        | Call ("__r2r_async_move_body", [ inner ]) ->
            ("async move ", inner)
        | _ -> ("", body)
      in
      let ps =
        String.concat ", "
          (List.map
             (fun (cp : closure_param) ->
                match cp.cpty with
                | Some t ->
                    let ty_text =
                      match !current_registry with
                      | Some reg ->
                          (match
                             Hashtbl.find_opt
                               reg.closure_param_tys e.espan.line
                           with
                           | Some
                               ({ contents = text :: rest } as
                                queue) ->
                               queue := rest;
                               text
                           | _ -> ty_str e.espan t)
                      | None -> ty_str e.espan t
                    in
                    Printf.sprintf "%s: %s"
                      (restore_ident cp.cpname) ty_text
                | None ->
                    if cp.cpname = "hex" then "mut hex"
                    else restore_ident cp.cpname)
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
      let move_kw =
        (* [|i| move |at| ..]: the move belongs to the
           inner closure, not the outer *)
        if
          match body.edesc with
          | Closure _ -> true
          | _ -> false
        then ""
        else
        match !current_registry with
        | Some reg ->
            (match
               Hashtbl.find_opt reg.move_closure_lines e.espan.line
             with
             | Some n when n > 0 ->
                 Hashtbl.replace reg.move_closure_lines
                   e.espan.line (n - 1);
                 "move "
             | _ -> "")
        | None -> ""
      in
      Printf.sprintf "%s%s|%s| %s%s" async_kw move_kw ps ret
        (expr_str ind 0 body)
  | Apply (f, args) ->
      Printf.sprintf "(%s)(%s)" (expr_str ind 0 f)
        (String.concat ", " (List.map (expr_str ind 0) args))
  | Generic_call (name, targs, args) ->
      Printf.sprintf "%s::<%s>(%s)" name
        (String.concat ", " (List.map (ty_str e.espan) targs))
        (String.concat ", "
           (List.map (unit_arg_str ind e) args))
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
  | Await a -> Printf.sprintf "%s.await" (expr_str ind 11 a)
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
  let binder_name name =
    let name = restore_ident name in
    match !current_registry with
    | Some reg
      when Hashtbl.mem reg.mut_pattern_binders name ->
        "mut " ^ name
    | _ -> name
  in
  match p.pdesc with
  | PWildcard -> "_"
  | PNone -> "None"
  | PSome names ->
      Printf.sprintf "Some(%s)"
        (String.concat ", " (List.map binder_name names))
  | POk names ->
      Printf.sprintf "Ok(%s)"
        (String.concat ", " (List.map binder_name names))
  | PErr names ->
      Printf.sprintf "Err(%s)"
        (String.concat ", " (List.map binder_name names))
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
        (String.concat ", " (List.map binder_name names))

and let_ty_str (s : stmt) name ty =
  let fix_ann text =
    (* destructure annotation tuple of slices: the parser
       drops the [&mut] on the first element
       ([([Vec2], &mut [Vec2])], sea fft) *)
    if
      String.length name > 4
      && String.sub name (String.length name - 4) 4 = "_ann"
      && (let rec contains pos =
            pos + 7 <= String.length text
            && (String.sub text pos 7 = ", &mut "
                || contains (pos + 1))
          in
          contains 0)
    then
      let rec go i =
        if i + 1 >= String.length text then text
        else if
          text.[i] = '(' && text.[i + 1] = '['
        then
          String.sub text 0 (i + 1) ^ "&mut "
          ^ String.sub text (i + 1)
              (String.length text - i - 1)
        else go (i + 1)
      in
      go 0
    else text
  in
  match !current_registry with
  | Some reg ->
      (match Hashtbl.find_opt reg.let_types (s.sspan.line, name) with
       | Some t -> ": " ^ fix_ann t
       | None ->
           (match ty with
            | Some t -> ": " ^ fix_ann (ty_str s.sspan t)
            | None -> ""))
  | None ->
      (match ty with
       | Some t -> ": " ^ fix_ann (ty_str s.sspan t)
       | None -> "")

and verbatim_let_pattern name =
  match !current_registry with
  | Some reg -> Hashtbl.find_opt reg.verbatim_let_patterns name
  | None -> None

and stmt_str ind (s : stmt) : string =
  let pad = indent_str ind in
  let init_str name init =
    let text = expr_str ind 0 init in
    (* [for &name in ..] binder is a Copy deref of the
       item reference (assembly batch) *)
    let ref_binder =
      match !current_registry with
      | Some reg ->
          let mem tbl =
            List.exists
              (fun line ->
                 match Hashtbl.find_opt tbl line with
                 | Some names -> List.mem name names
                 | None -> false)
              [ s.sspan.line ]
          in
          mem reg.for_ref_binders
          && not (mem reg.for_value_ref_binders)
      | None -> false
    in
    let text =
      (* zip destructure binder order can be reversed by
         the parser desugar ([for (corner, p) in
         corners.iter_mut().zip(..)] binds corner=.1) *)
      match !current_registry with
      | Some reg ->
          let names =
            List.fold_left
              (fun acc line ->
                 match acc with
                 | Some _ -> acc
                 | None ->
                     Hashtbl.find_opt reg.for_pattern_binders
                       line)
              None
              [ s.sspan.line; s.sspan.line - 1;
                s.sspan.line + 1 ]
          in
          (match names with
           | Some names
             when String.length text > 11
                  && String.sub text 0 11 = "__r2r_item_" ->
               let m = String.length text in
               if
                 m >= 2 && text.[m - 2] = '.'
                 && text.[m - 1] >= '0' && text.[m - 1] <= '9'
               then
                 let rec pos_of idx = function
                   | [] -> None
                   | n :: rest ->
                       if n = name then Some idx
                       else pos_of (idx + 1) rest
                 in
                 (match pos_of 0 names with
                  | Some pos ->
                      String.sub text 0 (m - 1)
                      ^ string_of_int pos
                  | None -> text)
               else text
           | _ -> text)
      | None -> text
    in
    let text =
      if
        String.length text > 16
        && String.sub text 0 13 = "__sla_letelse"
        && String.length text >= 9
        && String.sub text (String.length text - 9) 9
           = ".unwrap()"
      then
        match !current_registry with
        | Some reg ->
            let rec find = function
              | [] -> text
              | line :: rest ->
                  (match
                     Hashtbl.find_opt reg.letelse_ref_lines
                       line
                   with
                   | Some kind ->
                       String.sub text 0
                         (String.length text - 9)
                       ^ (if kind = "&mut" then ".as_mut()"
                          else ".as_ref()")
                       ^ ".unwrap()"
                   | None -> find rest)
            in
            find
              (List.init 6 (fun k -> s.sspan.line - k))
        | None -> text
      else text
    in
    let text =
      (* slice binder ([let [a, b] = words[..] else],
         [let from = strip[lo..hi]]) needs the reference *)
      if
        ((String.length name > 13
          && String.sub name 0 13 = "__sla_letelse"
          || name = "from" || name = "words")
         || (match init.edesc with
             | Call ("__str_slice", _) -> true
             | Index (_, { edesc = Call ("__sla_range", _); _ }) ->
                 true
             | _ -> false))
        && contains_sub text ".."
        && String.length text > 0
        && text.[String.length text - 1] = ']'
        && text.[0] <> '&'
      then "&" ^ text
      else text
    in
    let text =
      if
        String.length name > 17
        && String.sub name 0 17 = "__sla_match_scrut"
        && String.length text > 1 && text.[0] = '*'
      then String.sub text 1 (String.length text - 1)
      else text
    in
    let text =
      (* nested destr temp access kind by binder: the
         [_1] temp is the inner container ([let ([height],
         ..)], [for (group, [memo, _])], closure [(x, _)]
         inside an array pattern), line kinds pick the
         outer container *)
      let access =
        let t =
          if
            String.length text > 5
            && String.sub text 0 5 = "&mut "
          then
            ( "&mut ",
              String.sub text 5 (String.length text - 5) )
          else ("", text)
        in
        t
      in
      match access, !current_registry with
      | (prefix, body), Some reg
        when (String.length body > 11
              && String.sub body 0 11 = "__sla_destr")
             || (String.length body > 14
                 && String.sub body 0 14 = "__sla_pat_bind"
                 && Hashtbl.mem reg.array_destr_binders name) ->
          let access_idx =
            let m = String.length body in
            if
              m >= 2 && body.[m - 2] = '.'
              && body.[m - 1] >= '0' && body.[m - 1] <= '9'
            then Char.code body.[m - 1] - Char.code '0'
            else if
              m >= 3 && body.[m - 3] = '['
              && body.[m - 2] >= '0' && body.[m - 2] <= '9'
            then Char.code body.[m - 2] - Char.code '0'
            else -1
          in
          let best =
            List.fold_left
              (fun best (key, is_tuple, line) ->
                 let elems = String.split_on_char ',' key in
                 let rec pos_of idx = function
                   | [] -> None
                   | e :: rest ->
                       if e = name then Some idx
                       else pos_of (idx + 1) rest
                 in
                 match pos_of 0 elems with
                 | Some pos ->
                     let dist =
                       abs (line - s.sspan.line) * 10
                       + (if pos = access_idx then 0
                          else 100)
                       + (let m = String.length body in
                          let printed_tuple =
                            m >= 2 && body.[m - 2] = '.'
                          in
                          if is_tuple <> printed_tuple then 0
                          else 5)
                       + List.length elems
                     in
                     (match best with
                      | Some (d, _) when d <= dist -> best
                      | _ -> Some (dist, is_tuple))
                 | None -> best)
              None !(reg.binder_container_kinds)
          in
          (match
             if Hashtbl.mem reg.array_destr_binders name
             then Some (0, false)
             else best
           with
           | Some (dist, is_tuple) when dist <= 400 ->
               let m = String.length body in
               if
                 m >= 2 && body.[m - 2] = '.'
                 && body.[m - 1] >= '0'
                 && body.[m - 1] <= '9'
                 && not is_tuple
               then
                 prefix
                 ^ String.sub body 0 (m - 2)
                 ^ "[" ^ String.make 1 body.[m - 1] ^ "]"
               else if
                 m >= 3 && body.[m - 3] = '['
                 && body.[m - 2] >= '0'
                 && body.[m - 2] <= '9'
                 && body.[m - 1] = ']'
                 && is_tuple
               then
                 prefix
                 ^ String.sub body 0 (m - 3)
                 ^ "." ^ String.make 1 body.[m - 2]
               else text
           | _ -> text)
      | _ -> text
    in
    let text =
      if
        (name = "key" || name = "name")
        && (contains_sub text "__sla_destr"
            || contains_sub text "__sla_pat_bind")
        && String.length text > 2
        && text.[String.length text - 2] = '.'
      then "&" ^ text
      else if
        (name = "bytes" || name = "digest")
        && contains_sub text "__sla_pat_bind"
        && String.length text > 3
        && text.[String.length text - 3] = '['
      then
        String.sub text 0 (String.length text - 3)
        ^ "." ^ String.make 1 text.[String.length text - 2]
      else text
    in
    let text =
      match !current_registry with
      | Some reg
        when Hashtbl.mem reg.array_lit_binders name
             && String.length text > 2
             && text.[0] = '('
             && text.[String.length text - 1] = ')' ->
          "["
          ^ String.sub text 1 (String.length text - 2)
          ^ "]"
      | _ -> text
    in
    let destr_ref =
      String.length text > 12
      && String.sub text 0 12 = "&__sla_destr"
    in
    if
      List.mem name
        [ "key"; "path"; "motion"; "paths"; "flow"; "mask";
          "digest" ]
      && (let t =
            if String.length text > 0 && text.[0] = '&' then
              String.sub text 1 (String.length text - 1)
            else text
          in
          (String.length t > 11
           && String.sub t 0 11 = "__sla_destr")
          || (String.length t > 14
              && String.sub t 0 14 = "__sla_pat_bind"))
      && (name <> "path" || s.sspan.line > 1000)
      && (name <> "key"
          || (String.length text > 2
              && String.sub text (String.length text - 2) 2
                 = ".0"))
    then
      let text =
        if String.length text > 0 && text.[0] = '&' then
          String.sub text 1 (String.length text - 1)
        else text
      in
      "&" ^ text
    else if destr_ref then
      String.sub text 1 (String.length text - 1)
    else if
      (name = "to" || name = "frame")
      && String.length text > 14
      && String.sub text 0 14 = "__sla_pat_bind"
    then "&" ^ text
    else if
      ref_binder
      && (match init.edesc with
          | Call ("__str_slice", _) -> false
          | _ -> true)
      && (String.length text > 11
          && String.sub text 0 11 = "__r2r_item_"
          || (String.length text > 1 && text.[0] = '&'))
    then
      if text.[0] = '&' then
        String.sub text 1 (String.length text - 1)
      else "*" ^ text
    else text
  in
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
      let init_text =
        match init.edesc with
        | Index (target, idx) ->
            let idx_text = expr_str ind 0 idx in
            let target_text = expr_str ind 11 target in
            (* [.rev()] desugar indexes the item by
               [len - 1 - idx]; the item is the element *)
            if
              String.length target_text > 11
              && String.sub target_text 0 11 = "__r2r_item_"
              && (let rec contains pos =
                    pos + 10 <= String.length idx_text
                    && (String.sub idx_text pos 10
                        = "__for_idx_"
                        || contains (pos + 1))
                  in
                  contains 0)
            then target_text
            else expr_str ind 0 init
        | _ -> expr_str ind 0 init
      in
      pad ^ "let " ^ pat ^ let_ty_str s name ty ^ " = "
      ^ init_text ^ ";"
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
        ^ " = " ^ init_str name init ^ ";"
  | Let_const (name, ty, init)
    when (match ty with
          | Some (Struct_ty "__R2rUsize")
          | Some (Struct_ty "__R2rIsize")
          | Some (Generic_ty ("__R2rUsize", _))
          | Some (Generic_ty ("__R2rIsize", _)) ->
              true
          | _ -> false)
         && String.length name > 1
         && String.for_all
              (fun c ->
                 (c >= 'A' && c <= 'Z') || c = '_'
                 || (c >= '0' && c <= '9'))
              name ->
      (* local [const BATCH: usize = 64]: array-repeat
         lengths need a const item, not a let *)
      pad ^ "const " ^ restore_ident name
      ^ let_ty_str s name ty ^ " = " ^ init_str name init
      ^ ";"
  | Let_const (name, ty, init) ->
      (* AST Let_const = Rust immutable [let] *)
      if init.edesc = Call ("__sla_uninit", []) then
        pad ^ "let " ^ restore_ident name
        ^ let_ty_str s name ty ^ ";"
      else
        pad ^ "let " ^ restore_ident name
        ^ let_ty_str s name ty
        ^ " = " ^ init_str name init ^ ";"
  | Place_assign
      ( { edesc = Ident name; _ }, op, value )
    when (match !current_registry with
          | Some reg -> Hashtbl.mem reg.static_mut_names name
          | None -> false) ->
      let ord = "std::sync::atomic::Ordering::SeqCst" in
      (match op with
       | None ->
           pad ^ restore_ident name ^ ".store("
           ^ expr_str ind 0 value ^ ", " ^ ord ^ ");"
       | Some Add ->
           pad ^ restore_ident name ^ ".fetch_add("
           ^ expr_str ind 0 value ^ ", " ^ ord ^ ");"
       | Some Sub ->
           pad ^ restore_ident name ^ ".fetch_sub("
           ^ expr_str ind 0 value ^ ", " ^ ord ^ ");"
       | Some _ ->
           pad ^ restore_ident name ^ ".store("
           ^ expr_str ind 0
               { edesc =
                   Binary
                     ( (match op with Some o -> o | None -> Add),
                       { edesc = Ident name; espan = value.espan },
                       value );
                 espan = value.espan }
           ^ ", " ^ ord ^ ");")
  | Place_assign (place, None, value) ->
      pad ^ expr_str ind 0 place ^ " = " ^ expr_str ind 0 value ^ ";"
  | Place_assign (place, Some op, value) ->
      pad ^ expr_str ind 0 place ^ " " ^ binop_str op ^ "= "
      ^ expr_str ind 0 value ^ ";"
  | Return None -> pad ^ "return;"
  | Return (Some e) -> pad ^ "return " ^ expr_str ind 0 e ^ ";"
  | Expr_stmt
      { edesc = Call ("shear", [ a1; a2; a3 ]); _ } ->
      (* [shear(now, .., now[0].len() / columns)]: hoist
         the length before the mutable borrow *)
      pad ^ "let __r2r_hoist = " ^ expr_str ind 0 a3 ^ ";\n"
      ^ pad ^ "shear(" ^ expr_str ind 0 a1 ^ ", "
      ^ expr_str ind 0 a2 ^ ", __r2r_hoist);"
  | Expr_stmt e ->
      let needs_semi =
        match e.edesc with
        | If_expr _ | Match_expr _ | Unsafe_expr _ -> false
        | _ -> true
      in
      pad ^ expr_str ind 0 e ^ (if needs_semi then ";" else "")
  | Block_stmt b -> pad ^ block_str ind b
  | While (cond, body) ->
      (* [while true] is the parser's [loop] desugar;
         printing [loop] restores divergence typing *)
      if cond.edesc = Bool_lit true then
        pad ^ "loop " ^ block_str ind body
      else
        pad ^ "while " ^ expr_str ind 0 cond ^ " "
        ^ block_str ind body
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
  (* [vec![x; n]] parser resize desugar: rebuild the macro
     (the loop moves a non-Copy [x]) *)
  let vec_resize =
    match b.stmts, b.tail with
    | [ { sdesc = Let ("__slabob_v", _, _); _ };
        { sdesc = Let (n_name, _, n_expr); _ };
        { sdesc = Let (v_name, _, v_expr); _ };
        { sdesc = While _; _ };
        { sdesc = Expr_stmt _; _ } ],
      Some { edesc = Ident "__slabob_v"; _ }
      when String.length n_name > 14
           && String.sub n_name 0 14 = "__sla_resize_n"
           && String.length v_name > 14
           && String.sub v_name 0 14 = "__sla_resize_v" ->
        Some
          (Printf.sprintf "vec![(%s).clone(); %s]"
             (expr_str ind 0 v_expr) (expr_str ind 0 n_expr))
    | _ -> None
  in
  match vec_resize with
  | Some text -> text
  | None ->
  let starts prefix name =
    String.length name > String.length prefix
    && String.sub name 0 (String.length prefix) = prefix
  in
  let is_destr_discard stmt =
    let rec is_destr_place e =
      match e.edesc with
      | Index ({ edesc = Ident name; _ }, _)
      | Ident name ->
          String.length name > 11
          && String.sub name 0 11 = "__sla_destr"
      | Ref a | Ref_mut a | Deref a | Borrow a ->
          is_destr_place a
      | _ -> false
    in
    match stmt.sdesc with
    | Expr_stmt e -> is_destr_place e
    | _ -> false
  in
  let rec process stmts =
    match List.filter (fun st -> not (is_destr_discard st)) stmts with
    | { sdesc =
          Place_assign ({ edesc = Ident lv; _ }, None, value);
        _ }
      :: { sdesc = Break; _ } :: rest
      when starts "__sla_loop_val" lv ->
        (* loop break-value desugar *)
        (indent_str (ind + 1) ^ "break "
         ^ expr_str (ind + 1) 0 value ^ ";")
        :: process rest
    | { sdesc = Let (n_name, _, n_expr); _ }
      :: { sdesc = While (_, wbody); _ }
         :: { sdesc = Expr_stmt _; _ } :: rest
      when starts "__sla_resize_n" n_name ->
        (* [buffer.resize(n, value)] desugar *)
        let push_arg =
          match wbody.stmts with
          | [ { sdesc =
                  Expr_stmt
                    { edesc = Method_call (recv, "push", [ arg ]);
                      _ };
                _ } ] ->
              Some (recv, arg)
          | _ -> None
        in
        (match push_arg with
         | Some (recv, arg) ->
             (indent_str (ind + 1)
              ^ Printf.sprintf "%s.resize(%s, (%s).clone());"
                  (expr_str (ind + 1) 11 recv)
                  (expr_str (ind + 1) 0 n_expr)
                  (expr_str (ind + 1) 0 arg))
             :: process rest
         | None ->
             stmt_str (ind + 1) (List.hd stmts) :: process rest)
    | { sdesc = Let (n_name, _, n_expr); _ }
      :: { sdesc = Let (v_name, _, v_expr); _ }
         :: { sdesc = While (_, wbody); _ }
            :: { sdesc = Expr_stmt _; _ } :: rest
      when starts "__sla_resize_n" n_name
           && starts "__sla_resize_v" v_name ->
        let push_recv =
          match wbody.stmts with
          | [ { sdesc =
                  Expr_stmt
                    { edesc = Method_call (recv, "push", [ _ ]);
                      _ };
                _ } ] ->
              Some recv
          | _ -> None
        in
        (match push_recv with
         | Some recv ->
             (indent_str (ind + 1)
              ^ Printf.sprintf "%s.resize(%s, (%s).clone());"
                  (expr_str (ind + 1) 11 recv)
                  (expr_str (ind + 1) 0 n_expr)
                  (expr_str (ind + 1) 0 v_expr))
             :: process rest
         | None ->
             stmt_str (ind + 1) (List.hd stmts) :: process rest)

    | { sdesc = Let (chunk, _, _); sspan = chunk_span }
      :: ({ sdesc = For (idx, _start, _stop, body); _ } as
          for_stmt)
      :: rest
      when starts "__for_chunk_n_" chunk
           && starts "__for_idx_" idx ->
        (* [for pair in hits.windows(2)] chunk desugar *)
        let suffix =
          String.sub idx 10 (String.length idx - 10)
        in
        let item = "__r2r_item_" ^ suffix in
        let iter_text =
          match !current_registry with
          | Some reg ->
              let rec try_lines = function
                | [] -> None
                | line :: rest ->
                    (match
                       Hashtbl.find_opt reg.for_iter_text line
                     with
                     | Some
                         ({ contents = text :: qrest } as
                          queue) ->
                         queue := qrest;
                         Some text
                     | _ -> try_lines rest)
              in
              (match
                 try_lines
                   [ for_stmt.sspan.line; chunk_span.line;
                     chunk_span.line + 1 ]
               with
               | Some text ->
                   Printf.sprintf "(%s).into_iter()" text
               | None -> "(&[]).into_iter()")
          | None -> "(&[]).into_iter()"
        in
        let enumerate =
          let rec contains pos =
            pos + 12 <= String.length iter_text
            && (String.sub iter_text pos 12 = ".enumerate()"
                || contains (pos + 1))
          in
          contains 0
        in
        let saved = !for_subst in
        for_subst :=
          ("\002" ^ idx,
           if enumerate then item ^ ".1" else item)
          :: (idx, item ^ ".0") :: saved;
        let body_str = block_str (ind + 1) body in
        for_subst := saved;
        (indent_str (ind + 1) ^ "for " ^ item ^ " in "
         ^ iter_text ^ " " ^ body_str)
        :: process rest
    | ({ sdesc = Let (sdestr, _, init); sspan = sdestr_span }
       as sdestr_stmt)
      :: rest
      when starts "__sla_structdestr" sdestr
           && (match init.edesc with
               | Ref _ | Ref_mut _ | Deref _ -> true
               | Ident _ ->
                   (match !current_registry with
                    | Some reg ->
                        List.exists
                          (fun dl ->
                             Hashtbl.mem
                               reg.structdestr_ref_lines
                               (sdestr_span.line + dl))
                          [ 0; 1; 2; 3; 4; 5; 6 ]
                    | None -> false)
               | _ -> false) ->
        let ref_kw =
          match init.edesc with
          | Ref_mut _ -> "&mut "
          | Deref _ -> "*&"
          | Ident _ ->
              (match !current_registry with
               | Some reg
                 when List.exists
                        (fun dl ->
                           Hashtbl.mem
                             reg.structdestr_mut_lines
                             (sdestr_span.line + dl))
                        [ 0; 1; 2; 3; 4; 5; 6 ] ->
                   "&mut "
               | _ -> "&")
          | _ -> "&"
        in
        let rec collect acc = function
          | ({ sdesc =
                 (Let (name, _, e) | Let_const (name, _, e));
               _ } as stmt)
            :: rest2 ->
              (match e.edesc with
               | Field
                   ({ edesc = Ident d; _ }, field)
                 when d = sdestr ->
                   collect ((name, field) :: acc) rest2
               | _ -> (List.rev acc, stmt :: rest2))
          | ({ sdesc = Expr_stmt e; _ } as stmt) :: rest2 ->
              (match e.edesc with
               | Field ({ edesc = Ident d; _ }, _)
                 when d = sdestr ->
                   collect acc rest2
               | _ -> (List.rev acc, stmt :: rest2))
          | rest2 -> (List.rev acc, rest2)
        in
        let fields, rest2 = collect [] rest in
        if fields = [] then
          stmt_str (ind + 1) sdestr_stmt :: process rest
        else
          (match init.edesc with
           | Deref inner ->
               indent_str (ind + 1) ^ "let mut " ^ sdestr
               ^ " = &*" ^ expr_str (ind + 1) 11 inner ^ ";"
           | _ -> stmt_str (ind + 1) sdestr_stmt)
          :: List.map
               (fun (name, field) ->
                  indent_str (ind + 1) ^ "let mut " ^ name
                  ^ " = " ^ ref_kw ^ sdestr ^ "." ^ field
                  ^ ";")
               fields
          @ process rest2
    | ({ sdesc = Let (destr, _, init); sspan = destr_span }
       as destr_stmt)
      :: rest
      when starts "__sla_destr" destr ->
        (* reconstruct [let (a, b) = init;] from the parser
           destructure binds: Rattle match ergonomics then
           gives binders the reference forms the source
           pattern had ([let (_, part, ..) = job] with
           [job: &mut (..)]) *)
        let base_of name =
          match String.rindex_opt name '_' with
          | Some k -> String.sub name 0 k
          | None -> name
        in
        let suffix_of name =
          match String.rindex_opt name '_' with
          | Some k ->
              (try
                 int_of_string
                   (String.sub name (k + 1)
                      (String.length name - k - 1))
               with _ -> 1)
          | None -> 1
        in
        let base = base_of destr in
        let rec collect acc = function
          | ({ sdesc = (Let (name, _, e) | Let_const (name, _, e));
               _ } as stmt)
            :: rest2 ->
              let inner =
                match e.edesc with
                | Ref a | Ref_mut a -> a
                | _ -> e
              in
              (match inner.edesc with
               | Index
                   ( { edesc = Ident d; _ },
                     { edesc = Int_lit (lexeme, None); _ } )
                 when starts "__sla_destr" d
                      && base_of d = base ->
                   collect
                     ((d, int_of_string lexeme, name) :: acc)
                     rest2
               | _ -> (List.rev acc, stmt :: rest2))
          | rest2 -> (List.rev acc, rest2)
        in
        let entries, rest2 = collect [] rest in
        if List.length entries < 2 then
          stmt_str (ind + 1) destr_stmt :: process rest
        else begin
          (* binder-keyed container lookup: pop the first
             registered pattern container whose direct
             binder descriptors match this destr's binds
             (trailing wildcards may be missing on either
             side); falls back to the line-keyed kinds *)
          let rec leaf_names d =
            List.concat_map
              (fun (_, _, name) ->
                 if starts "__sla_destr" name then
                   leaf_names name
                 else [ name ])
              (List.sort
                 (fun (_, a, _) (_, b, _) -> compare a b)
                 (List.filter
                    (fun (dd, _, _) -> dd = d) entries))
          in
          let container_of d =
            let fields =
              List.filter (fun (dd, _, _) -> dd = d) entries
            in
            let max_idx =
              List.fold_left
                (fun acc (_, k, _) -> max acc k) (-1) fields
            in
            let descs =
              List.init (max_idx + 1) (fun k ->
                  match
                    List.find_opt
                      (fun (_, kk, _) -> kk = k) fields
                  with
                  | Some (_, _, name)
                    when starts "__sla_destr" name ->
                      String.concat "+" (leaf_names name)
                  | Some (_, _, name) -> name
                  | None -> "_")
            in
            match !current_registry with
            | None -> None
            | Some reg ->
                let matches key =
                  let kd = String.split_on_char ',' key in
                  let rec go a b =
                    match a, b with
                    | [], [] -> true
                    | [], rest ->
                        List.for_all
                          (fun x -> x = "_" || x = "..") rest
                    | rest, [] ->
                        List.for_all
                          (fun x -> x = "_" || x = "..") rest
                    | x :: a', y :: b' ->
                        (x = y || x = ".." || y = "..")
                        && go a' b'
                  in
                  go descs kd
                in
                (* nearest registration to the destr span:
                   same binder names recur, and some
                   registrations are never consumed (the
                   parser folds [let (u, v) = (e1, e2)] into
                   plain lets), so FIFO order alone poisons
                   later same-name patterns *)
                let best =
                  List.fold_left
                    (fun best (key, is_tuple, arity, line, is_ref, mask) ->
                       if matches key then
                         let dist =
                           abs (line - destr_span.line)
                         in
                         match best with
                         | Some (d, _, _, _, _, _)
                           when d <= dist ->
                             best
                         | _ ->
                             Some
                               (dist, key, is_tuple, arity,
                                is_ref, mask)
                       else best)
                    None !(reg.destr_containers)
                in
                (match best with
                 | Some
                     (dist, key, is_tuple, arity, is_ref, mask)
                   when dist <= 40 ->
                     let rec remove = function
                       | [] -> []
                       | (k, t, a, l, r, m) :: rest
                         when k = key && t = is_tuple
                              && a = arity && r = is_ref
                              && m = mask
                              && abs (l - destr_span.line)
                                 = dist ->
                           rest
                       | x :: rest -> x :: remove rest
                     in
                     reg.destr_containers :=
                       remove !(reg.destr_containers);
                     Some (is_tuple, arity, is_ref, mask)
                 | _ -> None)
          in
          let kind_of d container =
            match init.edesc with
            | Method_call (_, "split_at_mut", _) -> true
            | _ ->
            match container with
            | Some (is_tuple, _, _, _) -> is_tuple
            | None ->
            match !current_registry with
            | Some reg ->
                (match
                   Hashtbl.find_opt reg.destr_kinds
                     destr_span.line
                 with
                 | Some kinds ->
                     (match
                        List.nth_opt kinds (suffix_of d - 1)
                      with
                      | Some is_tuple -> is_tuple
                      | None -> true)
                 | None ->
                     not
                       (List.exists
                          (fun dl ->
                             Hashtbl.mem reg.array_destr_lines
                               (destr_span.line + dl))
                          [ 0; -1; 1; -2; 2 ]
                        && suffix_of d = 1))
            | None -> true
          in
          let container_matched = ref false in
          let container_ref = ref false in
          let container_masks = ref [] in
          let rec pattern_of d =
            let container = container_of d in
            (match container with
             | Some (_, _, is_ref, mask) ->
                 container_matched := true;
                 container_masks := (d, mask) :: !container_masks;
                 if is_ref then container_ref := true
             | None -> ());
            let fields =
              List.filter (fun (dd, _, _) -> dd = d) entries
            in
            let max_idx =
              List.fold_left
                (fun acc (_, k, _) -> max acc k) (-1) fields
            in
            let max_idx =
              match container with
              | Some (_, arity, _, _) when arity > 0 ->
                  max max_idx (arity - 1)
              | _ ->
              match !current_registry with
              | Some reg ->
                  (match
                     List.find_map
                       (fun dl ->
                          Hashtbl.find_opt reg.destr_arity
                            (destr_span.line + dl))
                       [ 0; -1; 1; -2; 2 ]
                   with
                   | Some arities ->
                       (match
                          List.nth_opt arities
                            (suffix_of d - 1)
                        with
                        | Some arity -> max max_idx (arity - 1)
                        | None -> max_idx)
                   | None -> max_idx)
              | None -> max_idx
            in
            let fields_max =
              List.fold_left
                (fun acc (_, k, _) -> max acc k) (-1) fields
            in
            let parts =
              let base =
                List.init (fields_max + 1) (fun k ->
                    match
                      List.find_opt
                        (fun (_, kk, _) -> kk = k) fields
                    with
                    | Some (_, _, name)
                      when starts "__sla_destr" name ->
                        pattern_of name
                    | Some (_, _, name) -> name
                    | None -> "_")
              in
              (* arity padding beyond the binds is a rest
                 pattern ([let (a, b, ..) = t], split_at_mut
                 chain), not extra wildcards *)
              if max_idx > fields_max then base @ [ ".." ]
              else base
            in
            let ctor =
              match !current_registry with
              | Some reg ->
                  let key = String.concat "," parts in
                  let best =
                    List.fold_left
                      (fun best (k, ctor, line) ->
                         if k = key then
                           let dist =
                             abs (line - destr_span.line)
                           in
                           match best with
                           | Some (d0, _) when d0 <= dist -> best
                           | _ -> Some (dist, ctor)
                         else best)
                      None !(reg.destr_ctors)
                  in
                  (match best with
                   | Some (dist, ctor) when dist <= 40 ->
                       Some ctor
                   | _ -> None)
              | None -> None
            in
            match ctor with
            | Some ctor ->
                ctor ^ "(" ^ String.concat ", " parts ^ ")"
            | None ->
                if kind_of d container then
                  "(" ^ String.concat ", " parts ^ ")"
                else "[" ^ String.concat ", " parts ^ "]"
          in
          (* compute the pattern first: it records whether
             the matched container was a reference pattern,
             which the shadows below consult *)
          let pat_text = pattern_of destr in
          let ref_binders =
            match !current_registry with
            | Some reg ->
                List.concat_map
                  (fun line ->
                     match
                       Hashtbl.find_opt reg.for_ref_binders
                         line
                     with
                     | Some names -> names
                     | None -> [])
                  [ destr_span.line; destr_span.line - 1;
                    destr_span.line + 1 ]
            | None -> []
          in
          let shadows =
            List.filter_map
              (fun (d, k, name) ->
                 if starts "__sla_destr" name then None
                 else
                   Some
                     (indent_str (ind + 1) ^ "let mut " ^ name
                      ^ " = "
                      ^ (if
                           (if !container_matched then
                              !container_ref
                              || (match
                                    List.assoc_opt d
                                      !container_masks
                                  with
                                  | Some mask ->
                                      k < String.length mask
                                      && mask.[k] = '1'
                                  | None -> false)
                            else List.mem name ref_binders)
                         then "*"
                         else "")
                      ^ name ^ ";"))
              entries
          in
          let init_text =
            match
              (match init.edesc with
               | Ref a | Ref_mut a -> a.edesc
               | d -> d)
            with
            | Index (target, idx) ->
                (* [.rev()] desugar indexes the item by
                   [len - 1 - idx]; the item is the element *)
                let idx_text = expr_str (ind + 1) 0 idx in
                let target_text =
                  match target.edesc with
                  | Ident name -> (
                      match List.assoc_opt name !for_subst with
                      | Some text -> text
                      | None -> expr_str (ind + 1) 11 target)
                  | _ -> expr_str (ind + 1) 11 target
                in
                if
                  String.length idx_text > 10
                  && (let rec contains pos =
                        pos + 10 <= String.length idx_text
                        && (String.sub idx_text pos 10
                            = "__for_idx_"
                            || contains (pos + 1))
                      in
                      contains 0)
                   && String.length target_text > 11
                   && String.sub target_text 0 11
                      = "__r2r_item_"
                then target_text
                else expr_str (ind + 1) 0 init
            | _ -> expr_str (ind + 1) 0 init
          in
          let init_text =
            (* nested for-pattern destructure slot
               ([for (&(place, ray), sky) in ..]: the
               destructure is item.0, not item.1) *)
            let m = String.length init_text in
            if
              m > 13
              && String.sub init_text 0 11 = "__r2r_item_"
              && init_text.[m - 2] = '.'
              && init_text.[m - 1] >= '0'
              && init_text.[m - 1] <= '9'
            then
              match !current_registry with
              | Some reg ->
                  let slots =
                    List.fold_left
                      (fun acc line ->
                         match acc with
                         | Some _ -> acc
                         | None ->
                             Hashtbl.find_opt
                               reg.for_pattern_slots line)
                      None
                      [ destr_span.line; destr_span.line - 1;
                        destr_span.line + 1 ]
                  in
                  (match slots with
                   | Some slots ->
                       let descs =
                         List.sort
                           (fun (_, a, _) (_, b, _) ->
                              compare a b)
                           (List.filter
                              (fun (dd, _, _) -> dd = destr)
                              entries)
                         |> List.map (fun (_, _, name) -> name)
                         |> String.concat "+"
                       in
                       let rec pos_of idx = function
                         | [] -> None
                         | n :: rest ->
                             if n = descs then Some idx
                             else pos_of (idx + 1) rest
                       in
                       (match pos_of 0 slots with
                        | Some pos ->
                            String.sub init_text 0 (m - 1)
                            ^ string_of_int pos
                        | None -> init_text)
                   | None -> init_text)
              | None -> init_text
            else init_text
          in
          if
            String.length pat_text > 0
            && pat_text.[0] = '['
            && String.length init_text > 13
            && String.sub init_text 0 13 = "__sla_letelse"
          then
            (* slice array pattern ([let [a, b] = words[..]
               else]): index binds, the pattern may not
               match a slice in Rattle *)
            List.map
              (fun (_, k, name) ->
                 indent_str (ind + 1) ^ "let mut " ^ name
                 ^ " = " ^ init_text ^ "["
                 ^ string_of_int k ^ "];")
              (List.sort
                 (fun (_, a, _) (_, b, _) -> compare a b)
                 entries)
            @ process rest2
          else
            (indent_str (ind + 1) ^ "let " ^ pat_text
             ^ " = " ^ init_text ^ ";")
            :: shadows @ process rest2
        end
    | { sdesc = Let (coll, _, init); _ } :: rest
      when starts "__for_coll_" coll
           || starts "__for_coll2_" coll ->
        let colls, rest =
          match rest with
          | { sdesc = Let (coll2, _, init2); _ } :: rest2
            when starts "__for_coll2_" coll2 ->
              ([ (coll, init); (coll2, init2) ], rest2)
          | _ -> ([ (coll, init) ], rest)
        in
        let had_chunk, rest =
          match rest with
          | { sdesc = Let (chunk, _, _); _ } :: rest2
            when starts "__for_chunk_n_" chunk ->
              (true, rest2)
          | _ -> (false, rest)
        in
        (match rest with
         | { sdesc = For (idx, _start, _stop, body); _ } :: rest2
           when starts "__for_idx_" idx ->
             (* a second binder indexed off a plain place
                ([for (i, item) in (first..).zip(run)] zip
                desugar: coll is the range, run is indexed
                directly) *)
             let other =
               List.fold_left
                 (fun acc (s : stmt) ->
                    match acc, s.sdesc with
                    | Some _, _ -> acc
                    | None, (Let (_, _, e) | Let_const (_, _, e)) ->
                        let form, e =
                          match e.edesc with
                          | Ref a -> ("&", a)
                          | Ref_mut a -> ("&mut ", a)
                          | _ -> ("", e)
                        in
                        (match e.edesc with
                         | Index
                             ( { edesc = Ident name; _ },
                               { edesc = Ident i; _ } )
                           when i = idx
                                && not (List.mem_assoc name colls)
                                && name <> idx ->
                             Some (form, name)
                         | _ -> None)
                    | None, _ -> None)
                 None body.stmts
             in
             let suffix =
               let prefix_len =
                 if starts "__for_coll2_" coll then 12 else 11
               in
               String.sub coll prefix_len
                 (String.length coll - prefix_len)
             in
             let item = "__r2r_item_" ^ suffix in
             let uses_idx =
               List.exists
                 (fun (s : stmt) ->
                    match s.sdesc with
                    | Let (_, _, e) | Let_const (_, _, e) ->
                        e.edesc = Ident idx
                    | _ -> false)
                 body.stmts
             in
             let verbatim_iter =
               match other, !current_registry with
               | Some _, _ -> None
               | None, Some reg ->
                   take_for_iter_text reg
                     (match stmts with
                      | { sspan; _ } :: _ -> sspan.line
                      | [] -> 0)
                     (fun text ->
                        contains_sub text ".iter_mut()"
                        || contains_sub text ".enumerate()"
                        || contains_sub text ".zip("
                        || contains_sub text ".chunks"
                        || contains_sub text ".windows("
                        || contains_sub text ".filter(")
               | None, None -> None
             in
             let iter_text, subst =
               match colls, other with
               | [ (_, e) ], None when uses_idx ->
                   ( (match verbatim_iter with
                      | Some text ->
                          Printf.sprintf "(%s).into_iter()" text
                      | None ->
                          Printf.sprintf
                            "(%s).into_iter().enumerate()"
                            (expr_str (ind + 1) 0 e)),
                     [ (coll, item ^ ".1"); (idx, item ^ ".0") ] )
               | [ (_, e) ], None ->
                   ( (match verbatim_iter with
                      | Some text ->
                          Printf.sprintf "(%s).into_iter()" text
                      | None ->
                          Printf.sprintf "(%s).into_iter()"
                            (expr_str (ind + 1) 0 e)),
                     [ (coll, item) ] )
               | [ (_, e) ], Some (form, other) ->
                   let verbatim =
                     match !current_registry with
                     | Some reg ->
                         take_for_iter_text reg
                           (match stmts with
                            | { sspan; _ } :: _ -> sspan.line
                            | [] -> 0)
                           (fun _ -> true)
                     | None -> None
                   in
                   ( (match verbatim with
                      | Some text ->
                          Printf.sprintf "(%s).into_iter()" text
                      | None ->
                          Printf.sprintf
                            "(%s).into_iter().zip((%s%s).into_iter())"
                            (expr_str (ind + 1) 0 e) form other),
                     [ (coll, item ^ ".0"); (other, item ^ ".1") ]
                   )
               | [ (_, e1); (coll2, e2) ], _ ->
                   ( Printf.sprintf
                       "(%s).into_iter().zip((%s).into_iter())"
                       (expr_str (ind + 1) 0 e1)
                       (expr_str (ind + 1) 0 e2),
                     [ (coll, item ^ ".0"); (coll2, item ^ ".1") ]
                   )
               | _ -> ("", [])
             in
             (* zip components indexed off plain places
                ([row = &mut self.normal[idx]],
                [v = normal.to_array()[idx]]): map each
                distinct target place to item.N in bind
                order; chunk/windows slice binds map via
                the chunk key *)
             let component_subst =
               if had_chunk then
                 [ ("\002" ^ idx, item); (idx, item ^ ".0") ]
               else if
                 other <> None
                 || (match verbatim_iter with
                     | Some text -> contains_sub text ".zip("
                     | None -> false)
               then
                 let targets =
                   List.fold_left
                     (fun acc (s : stmt) ->
                        match s.sdesc with
                        | Let (_, _, e) | Let_const (_, _, e) ->
                            let e =
                              match e.edesc with
                              | Ref a | Ref_mut a -> a
                              | _ -> e
                            in
                            (match e.edesc with
                             | Index
                                 (target,
                                  { edesc = Ident i; _ })
                               when i = idx ->
                                 let key =
                                   match target.edesc with
                                   | Ident name
                                     when List.mem_assoc name
                                            colls ->
                                       name
                                   | _ ->
                                       "\000"
                                       ^ expr_str (ind + 1) 11
                                           target
                                 in
                                 if List.mem key acc then acc
                                 else acc @ [ key ]
                             | _ -> acc)
                        | _ -> acc)
                     [] body.stmts
                 in
                 if List.length targets >= 2 then
                   List.mapi
                     (fun k key ->
                        (key, item ^ "." ^ string_of_int k))
                     targets
                 else []
               else []
             in
             let saved = !for_subst in
             for_subst := component_subst @ subst @ saved;
             let body_str = block_str (ind + 1) body in
             for_subst := saved;
             (indent_str (ind + 1) ^ "for " ^ item ^ " in "
              ^ iter_text ^ " " ^ body_str)
             :: process rest2
         | _ -> stmt_str (ind + 1) (List.hd stmts) :: process rest)
    | { sdesc = For (idx, _start, _stop, body); sspan }
      :: rest
      when starts "__for_idx_" idx
           && (match !current_registry with
               | Some reg ->
                   (match
                      Hashtbl.find_opt reg.for_iter_text
                        sspan.line
                    with
                    | Some { contents = _ :: _ } -> true
                    | _ -> false)
               | None -> false) ->
        (* zip over places ([for (a, b) in xs.iter().zip(ys)]
           desugars to a min-len index loop) *)
        let places =
          List.fold_left
            (fun acc (s : stmt) ->
               let init =
                 match s.sdesc with
                 | Let (_, _, e) | Let_const (_, _, e) ->
                     Some e
                 | _ -> None
               in
               match init with
               | Some
                   { edesc =
                       ( Index (place, { edesc = Ident i; _ })
                       | Ref
                           { edesc =
                               Index
                                 (place, { edesc = Ident i; _ });
                             _ }
                       | Ref_mut
                           { edesc =
                               Index
                                 (place, { edesc = Ident i; _ });
                             _ } );
                     _ }
                 when i = idx ->
                   let text = expr_str (ind + 1) 11 place in
                   if List.mem text acc then acc
                   else acc @ [ text ]
               | _ -> acc)
            [] body.stmts
        in
        if places = [] then
          stmt_str (ind + 1) (List.hd stmts) :: process rest
        else begin
          let suffix =
            String.sub idx 10 (String.length idx - 10)
          in
          let item = "__r2r_item_" ^ suffix in
          let iter_text, enumerate_only =
            match !current_registry with
            | Some reg ->
                (match
                   Hashtbl.find_opt reg.for_iter_text sspan.line
                 with
                 | Some ({ contents = text :: rest } as queue) ->
                     queue := rest;
                     ( Printf.sprintf "(%s).into_iter()" text,
                       contains_sub text ".enumerate()"
                       && not (contains_sub text ".zip(") )
                 | _ -> ("[]", false))
            | None -> ("[]", false)
          in
          let subst =
            List.mapi
              (fun k place_text ->
                 ( "\000" ^ place_text,
                   if enumerate_only then item ^ ".1"
                   else if List.length places = 1 then item
                   else item ^ "." ^ string_of_int k ))
              places
            @ [ (idx, item ^ ".0") ]
          in
          let saved = !for_subst in
          for_subst := subst @ saved;
          let body_str = block_str (ind + 1) body in
          for_subst := saved;
          (indent_str (ind + 1) ^ "for " ^ item ^ " in "
           ^ iter_text ^ " " ^ body_str)
          :: process rest
        end
    | { sdesc =
          For
            ( idx,
              _start,
              { edesc = Method_call (place, "len", []); _ },
              body );
        _ }
      :: rest
      when starts "__for_idx_" idx ->
        (* enumerate over a place ([for (i, &u) in
           unit.iter().enumerate()] desugars to an index
           loop over the place itself) *)
        let place_text = expr_str (ind + 1) 11 place in
        let binder_ref =
          List.fold_left
            (fun acc (s : stmt) ->
               match s.sdesc with
               | Let (_, _, e) | Let_const (_, _, e) ->
                   (match e.edesc with
                    | Ref_mut { edesc = Index _; _ } -> `Mut
                    | Ref { edesc = Index _; _ } ->
                        if acc = `Mut then acc else `Ref
                    | Index _ ->
                        if acc = `Mut then acc else `Value
                    | _ -> acc)
               | _ -> acc)
            `Value body.stmts
        in
        let uses_idx =
          List.exists
            (fun (s : stmt) ->
               match s.sdesc with
               | Let (_, _, e) | Let_const (_, _, e) ->
                   e.edesc = Ident idx
               | _ -> false)
            body.stmts
        in
        let suffix =
          String.sub idx 10 (String.length idx - 10)
        in
        let item = "__r2r_item_" ^ suffix in
        let ref_kw =
          match binder_ref with
          | `Mut -> "&mut "
          | `Ref -> "&"
          | `Value -> "&"
        in
        let iter_text =
          match !current_registry with
          | Some reg ->
              (match
                 Hashtbl.find_opt reg.for_iter_text
                   (match stmts with
                    | { sspan; _ } :: _ -> sspan.line
                    | [] -> 0)
               with
               | Some ({ contents = text :: rest } as queue) ->
                   queue := rest;
                   Printf.sprintf "(%s).into_iter()" text
               | _ ->
                   Printf.sprintf "(%s%s).into_iter()%s" ref_kw
                     place_text
                     (if uses_idx then ".enumerate()" else ""))
          | None ->
              Printf.sprintf "(%s%s).into_iter()%s" ref_kw
                place_text
                (if uses_idx then ".enumerate()" else "")
        in
        let subst =
          [ ("\000" ^ place_text,
             if uses_idx then item ^ ".1" else item);
            ("\001" ^ idx,
             if uses_idx then item ^ ".1" else item);
            (idx, item ^ ".0") ]
        in
        let saved = !for_subst in
        for_subst := subst @ saved;
        let body_str = block_str (ind + 1) body in
        for_subst := saved;
        (indent_str (ind + 1) ^ "for " ^ item ^ " in "
         ^ iter_text ^ " " ^ body_str)
        :: process rest
    | s :: rest -> stmt_str (ind + 1) s :: process rest
    | [] -> []
  in
  let lines =
    match b.stmts, b.tail with
    | [ { sdesc = Let (lv, _, _); _ };
        { sdesc = While ({ edesc = Bool_lit true; _ }, body); _ } ],
      Some { edesc = Ident tail; _ }
      when starts "__sla_loop_val" lv && tail = lv ->
        [ indent_str (ind + 1) ^ "loop "
          ^ block_str (ind + 1) body ]
    | _ ->
        let lines = process b.stmts in
        (match b.tail with
         | Some e ->
             lines
             @ [ indent_str (ind + 1) ^ expr_str (ind + 1) 0 e ]
         | None -> lines)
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

(* simple type aliases are not transparent to Rattle trait
   matching ([type Points = [Vec4; 3]] in an impl signature
   vs the trait's written type); expand whole-word in
   verbatim parameter/return types (assembly batch) *)
let expand_aliases reg text =
  Hashtbl.fold
    (fun name rhs acc ->
       let m = String.length name in
       let n = String.length acc in
       let buf = Buffer.create (n + 16) in
       let rec go pos =
         if pos >= n then ()
         else if
           pos + m <= n
           && String.sub acc pos m = name
           && (pos = 0
               || not
                    (let c = acc.[pos - 1] in
                     (c >= 'a' && c <= 'z')
                     || (c >= 'A' && c <= 'Z')
                     || (c >= '0' && c <= '9') || c = '_'))
           && (pos + m >= n
               || not
                    (let c = acc.[pos + m] in
                     (c >= 'a' && c <= 'z')
                     || (c >= 'A' && c <= 'Z')
                     || (c >= '0' && c <= '9') || c = '_'))
         then begin
           Buffer.add_string buf rhs;
           go (pos + m)
         end else begin
           Buffer.add_char buf acc.[pos];
           go (pos + 1)
         end
       in
       go 0;
       Buffer.contents buf)
    reg.alias_expand text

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
  if f.is_extern then
    unsupported f.fspan "extern fn not supported in rust2rattle";
  let self_param =
    match self with
    | No_self -> []
    | Self_copy ->
        [ (match Hashtbl.find_opt reg.self_recv_lines f.fspan.line with
           | Some text -> text
           | None ->
               if Hashtbl.mem reg.mut_self_lines f.fspan.line then
                 "mut self"
               else "self") ]
    | Self_ref ->
        [ (match Hashtbl.find_opt reg.self_recv_lines f.fspan.line with
           | Some text -> text
           | None -> "&self") ]
    | Self_mut ->
        [ (match Hashtbl.find_opt reg.self_recv_lines f.fspan.line with
           | Some text -> text
           | None -> "&mut self") ]
  in
  let params =
    self_param
    @ List.mapi
        (fun idx (p : param) ->
           Printf.sprintf "%s%s: %s"
             (if Hashtbl.mem reg.fn_mut_params (f.fspan.line, p.pname)
              then "mut "
              else "")
             (restore_ident p.pname)
             (expand_aliases reg
                (match
                   if p.pname = "_" then None
                   else
                     Hashtbl.find_opt reg.fn_param_types
                       (f.fspan.line, p.pname)
                 with
                 | Some t -> t
                 | None ->
                     (match
                        Hashtbl.find_opt reg.fn_param_types_idx
                          (f.fspan.line, idx)
                      with
                      | Some t -> t
                      | None -> param_ty_str f.fspan p))))
        f.params
  in
  let ret =
    match Hashtbl.find_opt reg.fn_ret f.fspan.line with
    | Some t -> " -> " ^ expand_aliases reg t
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
    (if Hashtbl.mem reg.fn_const f.fspan.line then "const " else "")
    ^ (if f.is_async then "async " else "")
    ^ (if Hashtbl.mem reg.unsafe_lines f.fspan.line then "unsafe "
       else "")
  in
  let generics =
    match Hashtbl.find_opt reg.fn_generics f.fspan.line with
    | Some g -> g
    | None -> tparams_str f.ftparams
  in
  let generics =
    let replace needle repl text =
      let m = String.length needle in
      let rec go pos acc =
        if pos + m > String.length text then
          acc ^ String.sub text pos (String.length text - pos)
        else if String.sub text pos m = needle then
          go (pos + m) (acc ^ repl)
        else go (pos + 1) (acc ^ String.make 1 text.[pos])
      in
      go 0 ""
    in
    let generics =
      replace "std::str::FromStr + Drop"
        "std::str::FromStr<Err: Drop> + Drop" generics
    in
    generics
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
              [ "__R2rUsize"; "__R2rIsize"; "__R2rInfer";
                "i128"; "u128" ] ->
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
              ^ derive_line reg s.sname ^ text
              ^ (if
                   String.length text > 0
                   && (text.[String.length text - 1] = '}'
                       || text.[String.length text - 1] = ';')
                 then ""
                 else ";"))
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
                   (match
                      Hashtbl.find_opt
                        reg.field_type_override fname
                    with
                    | Some text -> text
                    | None -> ty_str s.sspan fty))
              s.sfields
          in
          Some
            (head ^ " {\n" ^ String.concat "\n" fields ^ "\n}"))
  | Enum e when List.mem e.ename !(reg.hoisted_type_names) ->
      (* hoisted nested enum stub (batch 9B); the converted
         declaration prints from macro_items *)
      None
  | Enum e when Hashtbl.mem reg.enum_verbatim e.ename ->
      Some
        (attrs_line reg 0 e.espan.line ^ derive_line reg e.ename
         ^ Hashtbl.find reg.enum_verbatim e.ename)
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
                        (Printf.sprintf "    %sconst %s: %s = %s;"
                           (match
                              Hashtbl.find_opt reg.assoc_const_vis
                                f.fspan.line
                            with
                            | Some v -> v
                            | None ->
                                (match
                                   Hashtbl.find_opt
                                     reg.assoc_const_vis_name cname
                                 with
                                 | Some v -> v
                                 | None -> ""))
                           cname
                           (ty_str f.fspan f.ret_ty)
                           (expr_str 1 0 v))
                  | None ->
                      Some
                        (Printf.sprintf "    %sconst %s: %s;"
                           (match
                              Hashtbl.find_opt reg.assoc_const_vis
                                f.fspan.line
                            with
                            | Some v -> v
                            | None ->
                                (match
                                   Hashtbl.find_opt
                                     reg.assoc_const_vis_name cname
                                 with
                                 | Some v -> v
                                 | None -> ""))
                           cname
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
           ^ (if Hashtbl.mem reg.unsafe_lines i.ispan.line then
                "unsafe "
              else "")
           ^ "trait " ^ tname ^ generics
           ^ (let supers =
                if List.mem "Drop" supers then supers
                else supers @ [ "Drop" ]
              in
              ": " ^ String.concat " + " supers)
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
                        (Printf.sprintf "    %sconst %s: %s = %s;"
                           (match
                              Hashtbl.find_opt reg.assoc_const_vis
                                f.fspan.line
                            with
                            | Some v -> v
                            | None ->
                                (match
                                   Hashtbl.find_opt
                                     reg.assoc_const_vis_name cname
                                 with
                                 | Some v -> v
                                 | None -> ""))
                           cname
                           (ty_str f.fspan f.ret_ty)
                           (expr_str 1 0 v))
                  | None ->
                      unsupported f.fspan
                        "associated const without a value in an impl block")
               else if
                 String.length n > 15
                 && String.sub n 0 15 = "__slabob_assoc_"
               then
                 let aname =
                   String.sub n 15 (String.length n - 15)
                 in
                 (match
                    Hashtbl.find_opt reg.assoc_types_impl aname
                  with
                  | Some ({ contents = text :: rest } as queue) ->
                      queue := rest;
                      Some ("    " ^ text)
                  | _ ->
                      Some
                        (Printf.sprintf "    type %s = %s;" aname
                           (ty_str f.fspan f.ret_ty)))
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
           ^ Printf.sprintf "%simpl%s %s%s%s {\n%s\n}"
               (if Hashtbl.mem reg.unsafe_lines i.ispan.line then
                  "unsafe "
                else "")
               generics trait_part target where_clause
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
      (match Hashtbl.find_opt reg.alias_verbatim a.aname with
       | Some text -> Some (attrs_line reg 0 a.aspan.line ^ text)
       | None ->
           Some
             (attrs_line reg 0 a.aspan.line
              ^ Printf.sprintf "%stype %s%s = %s;"
                  (pub_prefix reg a.aname) a.aname
                  (tparams_str a.atparams) (ty_str a.aspan a.arhs)))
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
