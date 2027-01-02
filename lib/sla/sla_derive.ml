(* [@derive(...)] synthesis (unit 21 S4d), shared by the
   parser (plain structs/enums, generic-struct validation)
   and monomorphization (generic-struct instantiations over
   concrete field types).

   Derives: [Clone] and [Copy] generate no code ([Clone] is
   the existing builtin deep-copy [.clone()] lowering; every
   SLA value already copies at binding boundaries, so [Copy]
   is a validated marker: primitive/raw-ptr/array/Option/
   Result-of-Copy fields only).  [Debug]/[PartialEq]/[Eq]
   synthesize [debug(self) -> string] / [eq(self, other) ->
   bool] ([Eq] is the [PartialEq] synthesis; both together
   emit one [eq]), [Hash] synthesizes [hash(self) -> i64]
   (31-combining fields, djb2 byte loop for strings, variant
   index seed for enums; float fields are loud, as for [Eq]),
   and [Default] synthesizes the associated function
   [default() -> Self] over field/payload defaults (an enum
   defaults to its first variant; [Result] defaults to [Ok]).

   Field/payload types recurse: primitives, string, raw ptr,
   struct/enum/generic-instantiation (through their own
   derived methods; a missing derive there is a loud
   unknown-method error at lowering), [Vec<T>] (elementwise
   loop eq/hash, recursive assoc-helper debug because string
   assignment inside a loop is outside the subset),
   [[T; N]] (unrolled), [Box<T>]/[RefCell<T>] (through the
   deref), [Option<T>]/[Result<T, E>] (nested [match]),
   [&[T]] slices (elementwise like [Vec]; [Copy] always,
   [Default] is the empty slice), and map/set fields
   ([HashMap<K, i32>]/[BTreeMap<K, i32>]/[HashSet<K>]/
   [BTreeSet<K>], [K] = string or [i32], B-tree [i32] keys
   excluded as everywhere: order-insensitive [eq]/[hash]
   over the entries through the [__derive_coll_*] entry
   intrinsics the lowering provides, insertion-order
   [debug] [{k: v, ...}] / [{k, ...}], [Default] is the
   empty collection, [Copy] is loud).  Anything else
   (iter/closure/ref fields) is a loud error naming the
   field.  A user-written method with
   a synthesized name collides as a duplicate method at
   lowering.

   The parser and monomorphization see [Option]/[Result]
   differently (generic application vs synthetic enum
   instantiation), so the caller supplies the classification
   and constructor/pattern shapes through [ctx]. *)

open Sla_ast

type ctx = {
  opt_payload : ty -> ty option;
  res_payloads : ty -> (ty * ty) option;
  opt_ty : ty -> ty;
  res_ty : ty -> ty -> ty;
  some_pat : ty -> string -> pattern_desc;
  none_pat : ty -> pattern_desc;
  ok_pat : ty -> ty -> string -> pattern_desc;
  err_pat : ty -> ty -> string -> pattern_desc;
  copy_field_ok : ty -> bool;
  (* whether a struct/enum/generic field type may sit in a
     [derive(Copy)] type (parser: declared [derive(Copy)]
     in this file, or any type under [@rattle_compat;]
     where Rattle already checked the derive; mono:
     recursive layout check over concrete fields) *)
  some_ctor : ty -> expr -> expr_desc;
  none_ctor : ty -> expr_desc;
  ok_ctor : ty -> ty -> expr -> expr_desc;
  err_ctor : ty -> ty -> expr -> expr_desc;
  tuple_fields : ty -> (string * ty) list option;
  (* shardAD (L6): fields of a tuple type, which has no
     declared [eq]/[debug]/[hash] method to dispatch to
     (parser: [Generic_ty ("__SlaTuple", tys)]; mono: the
     generated [__SlaPair2_*]/[__SlaTuple*] struct), so
     derive synthesis recurses fieldwise instead
     ([Vec<(String, Json)>] payload of a derived enum,
     ococrt json).  [None] for every non-tuple type. *)
}

let is_float_prim = function Sa_types.F32 | Sa_types.F64 -> true | _ -> false

let rec supported ctx derive ty =
  if derive = "PartialOrd" then
    (* slabob P0-B: derived ordering synthesizes
       [lt]/[le]/[gt]/[ge] lexicographically over the fields
       (the lowering sugars [<]/[<=]/[>]/[>=] on a struct to
       those methods, as [==] sugars to [eq]).  Only field
       types with a total-or-partial order in this subset:
       numeric/bool primitives (floats included: NaN makes
       every comparison false, matching Rust's derived
       [partial_cmp] returning [None]), strings ([Prim Ptr],
       lexicographic byte order through the lowering's string
       comparison, Z1), fixed arrays of those, and
       struct/enum/generic fields through their own derived
       [lt]/[eq] (a missing derive there is a loud
       unknown-method error at lowering).
       shardBA: [Vec]/slice fields order lexicographically
       elementwise (shorter-is-less on a common prefix, the
       Rust [Vec] order), [Option] orders [None] below every
       [Some] and [Result] [Ok] below [Err] (payloads
       recurse, so [Option<(i64, String)>] pair payloads
       order), [Box]/[Rc]/[RefCell] order through the
       deref, and a tuple field recurses over its element
       types instead of passing unconditionally.
       Map/set fields stay loud rejections ([HashMap] has
       no order in Rust; [BTreeMap] ordering is not
       modelled yet), never a silent annotation. *)
    match ty with
    | Prim (Sa_types.Void | Sa_types.Blob_handle | Sa_types.V128) ->
        false
    | Prim _ | Ty_var _ -> true
    | Array_ty (elem, _) -> supported ctx derive elem
    | Vec_ty elem | Slice_ty elem -> supported ctx derive elem
    | Box_ty elem | Refcell_ty elem | Rc_ty (_, elem) ->
        supported ctx derive elem
    | Struct_ty _ | Enum_ty _ | Generic_ty _ -> (
        match ctx.opt_payload ty with
        | Some payload -> supported ctx derive payload
        | None -> (
            match ctx.res_payloads ty with
            | Some (t, e) ->
                supported ctx derive t && supported ctx derive e
            | None -> (
                match ctx.tuple_fields ty with
                | Some fields ->
                    List.for_all
                      (fun (_, fty) -> supported ctx derive fty)
                      fields
                | None -> true)))
    | _ -> false
  else
  match ty with
  | Prim (Sa_types.Void | Sa_types.Blob_handle | Sa_types.V128) -> false
  | Prim t when (derive = "Eq" || derive = "Hash") && is_float_prim t ->
      false
  | Prim Sa_types.Ptr ->
      (* slabob R6: a [&str] field ([Xml<'a>(pub &'a str)])
         is a non-owning (ptr, len) pair and Copy, but it
         shares [Prim Ptr] with owning [String]; under
         rattle compat the source derive was already
         checked, which [copy_field_ok] reports.  Plain
         SLA and mono layout checks still reject. *)
      derive <> "Copy" || ctx.copy_field_ok ty
  | Prim _ | Raw_ptr -> true
  | Ty_var _ -> true (* conditional: checked per instantiation *)
  | Vec_ty elem -> derive <> "Copy" && supported ctx derive elem
  | Array_ty (elem, _) -> supported ctx derive elem
  | Box_ty elem | Refcell_ty elem | Rc_ty (_, elem) ->
      derive <> "Copy" && supported ctx derive elem
  | Struct_ty _ | Enum_ty _ | Generic_ty _ -> (
      match ctx.opt_payload ty with
      | Some payload -> supported ctx derive payload
      | None -> (
          match ctx.res_payloads ty with
          | Some (t, e) ->
              supported ctx derive t && supported ctx derive e
          | None ->
              derive <> "Copy"
              || (ctx.copy_field_ok ty
                  && (match ty with
                      | Generic_ty (_, args) ->
                          List.for_all (supported ctx derive) args
                      | _ -> true))))
  | Slice_ty elem ->
      (* A slice is a non-owning (ptr, len) pair: [Copy]
         always, [Default] is the empty slice regardless of
         the element; the other derives recurse. *)
      derive = "Copy" || derive = "Default"
      || supported ctx derive elem
  | Map_ty (kind, key, valty) ->
      (* shardF + shardAA: an aggregate-valued map field
         derives Default (empty map), Clone (through the map
         clone method), and now Eq/Debug when the value type
         itself derives them (the entry intrinsics return a
         value copy; ococrt media_limit Service).  shardBA:
         Hash recurses over the aggregate value copy too
         (the [BTreeMap] Hash shape; scalar-map Hash already
         derived here). *)
      derive <> "Copy"
      && (derive = "Default"
          || !valty = None
          || ((derive = "PartialEq" || derive = "Eq"
               || derive = "Debug" || derive = "Hash")
              && (match !valty with
                  | Some v -> supported ctx derive v
                  | None -> true)))
      &&
      (match !key with
       | Some I32_key | Some I32_key_i64 | Some I64_key
       | Some (Pair_key _) ->
           kind = Hash
       | Some Str_key | Some Str_key_i64 -> true
       | None -> false)
  | Set_ty (kind, key) ->
      derive <> "Copy"
      &&
      (match !key with
       | Some I32_key | Some I32_key_i64 | Some I64_key
       | Some (Pair_key _) ->
           kind = Hash
       | Some Str_key | Some Str_key_i64 -> true
       | None -> false)
  | Ref_ty _ | Mut_ref_ty _ ->
      (* slabob R6: a shared-reference field
         ([TokText<'a>(&'a Tok)], lang.rt) is Copy; under
         rattle compat the source derive was checked
         ([copy_field_ok]), plain SLA/mono still reject. *)
      derive = "Copy" && ctx.copy_field_ok ty
  | Iter_ty _ | Closure_ty _ | Future_ty _ | Task_ty _ -> false

(* The collection key type of a map/set field type;
   [supported] has already rejected unresolved and B-tree
   [i32] keys before synthesis. *)
let coll_key_of = function
  | Map_ty (_, key, _) | Set_ty (_, key) -> (
      match !key with Some k -> k | None -> Str_key)
  | _ -> Str_key

(* shardBH: the entry intrinsic that reads a key of this
   variant back out of a collection, pair keys included. *)
let coll_key_call = function
  | Str_key | Str_key_i64 -> "__derive_coll_key_str"
  | I32_key | I32_key_i64 -> "__derive_coll_key_i32"
  | I64_key -> "__derive_coll_key_i64"
  | Pair_key _ -> "__derive_coll_key_pair"

(* shardBH: a pair key's type in the spelling derive
   synthesis recurses over fieldwise (the parser's
   [tuple_fields] reads [__SlaTuple]; mono's also reads the
   generated pair struct). *)
let rec coll_key_derive_ty = function
  | Pair_key (a, b) ->
      Generic_ty
        ("__SlaTuple", [ coll_key_derive_ty a; coll_key_derive_ty b ])
  | k -> coll_key_ty k

let coll_name = function
  | Map_ty (Hash, _, _) -> "HashMap"
  | Map_ty (Btree, _, _) -> "BTreeMap"
  | Set_ty (Hash, _) -> "HashSet"
  | Set_ty (Btree, _) -> "BTreeSet"
  | _ -> "HashMap"

let is_map_ty = function Map_ty _ -> true | _ -> false

(* Synthesis state: deterministic fresh names and the debug
   helper methods collected while generating [debug]. *)
type gen = {
  ctx : ctx;
  span : Sla_error.span;
  self_name : string;
      (* impl type name: assoc-helper/default call target *)
  mutable counter : int;
  mutable helpers : (func_decl * self_kind) list;
}

let expr g edesc = { edesc; espan = g.span }
let stmt g sdesc = { sdesc; sspan = g.span }
let ident g name = expr g (Ident name)
let int_lit g n = expr g (Int_lit (string_of_int n, None))

let fresh g prefix =
  let n = g.counter in
  g.counter <- n + 1;
  Printf.sprintf "__derive_%s%d" prefix n

let mk_method _g fname params ret_ty body has_self =
  ( { fname; ftparams = []; params; ret_ty;
      ret_borrow_origin = None; body; fpub = false;
      is_extern = false; is_proto = false; fno_mangle = false;
      is_variadic = false;
      va_name = None; fcaps = None; ffails = None; is_async = false;
      fspan = _g.span },
    has_self )

let param pname pty = { pname; pty; pborrow = false; pref = false; pmut = false; pstr = false }

let if_stmt g cond body_stmts =
  stmt g
    (Expr_stmt
       (expr g
          (If_expr (cond, { stmts = body_stmts; tail = None }, None))))

let assign g name value =
  stmt g (Place_assign (ident g name, None, value))

let return_stmt g value = stmt g (Return (Some value))

let format_call g fmt args =
  expr g (Call ("format", expr g (String_lit fmt) :: args))

let len_call g v = expr g (Call ("len", [ v ]))

let lt_len g i v =
  expr g
    (Binary
       (Lt, ident g i, expr g (Cast (len_call g v, Prim Sa_types.I32))))

let combine g acc mul h =
  expr g
    (Binary
       (Add, expr g (Binary (Mul, acc, int_lit g mul)), h))

let incr g i =
  assign g i (expr g (Binary (Add, ident g i, int_lit g 1)))

(* ---- eq ---- *)

let rec gen_eq g ty a b : stmt list * expr =
  match ty with
  | Prim Sa_types.Ptr -> ([], expr g (Call ("str_eq", [ a; b ])))
  | Prim _ | Raw_ptr | Ty_var _ ->
      ([], expr g (Binary (Eq, a, b)))
  | Struct_ty _ | Enum_ty _ | Generic_ty _ -> (
      match g.ctx.opt_payload ty with
      | Some payload -> gen_eq_opt g payload a b
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) -> gen_eq_res g t e a b
          | None -> (
              match g.ctx.tuple_fields ty with
              | Some fields ->
                  let parts =
                    List.map
                      (fun (fname, fty) ->
                         gen_eq g fty
                           (expr g (Field (a, fname)))
                           (expr g (Field (b, fname))))
                      fields
                  in
                  let tail =
                    match List.map snd parts with
                    | [] -> expr g (Bool_lit true)
                    | first :: rest ->
                        List.fold_left
                          (fun acc e ->
                             expr g (Binary (And, acc, e)))
                          first rest
                  in
                  (List.concat_map fst parts, tail)
              | None ->
                  ([], expr g (Method_call (a, "eq", [ b ]))))))
  | Vec_ty elem | Slice_ty elem ->
      let ok = fresh g "e" in
      let i = fresh g "e" in
      let idx v = expr g (Index (v, ident g i)) in
      let (elem_stmts, elem_eq) = gen_eq g elem (idx a) (idx b) in
      let cond =
        expr g (Binary (And, lt_len g i a, lt_len g i b))
      in
      let body =
        { stmts =
            elem_stmts
            @ [ if_stmt g
                  (expr g (Unary (Not, elem_eq)))
                  [ assign g ok (expr g (Bool_lit false)) ];
                incr g i ];
          tail = None }
      in
      let stmts =
        [ stmt g
            (Let (ok, None, expr g (Binary (Eq, len_call g a, len_call g b))));
          stmt g (Let (i, None, int_lit g 0));
          stmt g (While (cond, body)) ]
      in
      (stmts, ident g ok)
  | Array_ty (elem, n) ->
      let parts =
        List.init n (fun i ->
            gen_eq g elem
              (expr g (Index (a, int_lit g i)))
              (expr g (Index (b, int_lit g i))))
      in
      let stmts = List.concat_map fst parts in
      let tail =
        match List.map snd parts with
        | [] -> expr g (Bool_lit true)
        | first :: rest ->
            List.fold_left
              (fun acc e -> expr g (Binary (And, acc, e)))
              first rest
      in
      (stmts, tail)
  | Box_ty elem -> gen_eq g elem (expr g (Deref a)) (expr g (Deref b))
  | Rc_ty (_, elem) -> gen_eq g elem (expr g (Deref a)) (expr g (Deref b))
  | Refcell_ty elem ->
      let borrow v =
        expr g (Deref (expr g (Method_call (v, "borrow", []))))
      in
      gen_eq g elem (borrow a) (borrow b)
  | (Map_ty _ | Set_ty _) as ty ->
      (* Order-insensitive: equal lengths and every entry of
         [a] present in [b] with the same value.  Entries are
         read through the lowering's [__derive_coll_*]
         intrinsics (there is no source-level iteration). *)
      let ok = fresh g "e" in
      let i = fresh g "e" in
      let key_call = coll_key_call (coll_key_of ty) in
      let key = expr g (Call (key_call, [ a; ident g i ])) in
      let contains =
        expr g (Call ("__derive_coll_contains", [ b; key ]))
      in
      let checks =
        [ if_stmt g
            (expr g (Unary (Not, contains)))
            [ assign g ok (expr g (Bool_lit false)) ] ]
      in
      let checks =
        match ty with
        | Map_ty (_, _, valty) -> (
            match !valty with
            | Some vty ->
                (* shardAA: aggregate value: bind a copy from
                   [a] and the looked-up copy from [b] (the
                   default is a second copy of [a]'s value, so
                   a missing key -- already flagged by the
                   contains check -- compares equal here and
                   does not mask it), then recurse. *)
                let va = fresh g "e" in
                let vb = fresh g "e" in
                let val_call () =
                  expr g (Call ("__derive_coll_val", [ a; ident g i ]))
                in
                let (eq_stmts, eq_expr) =
                  gen_eq g vty (ident g va) (ident g vb)
                in
                checks
                @ [ stmt g (Let (va, None, val_call ()));
                    stmt g
                      (Let
                         ( vb,
                           None,
                           expr g
                             (Call
                                ( "__derive_coll_get",
                                  [ b; key; val_call () ] )) )) ]
                @ eq_stmts
                @ [ if_stmt g
                      (expr g (Unary (Not, eq_expr)))
                      [ assign g ok (expr g (Bool_lit false)) ] ]
            | None ->
                checks
                @ [ if_stmt g
                      (expr g
                         (Binary
                            ( Ne,
                              expr g
                                (Call ("__derive_coll_get", [ b; key ])),
                              expr g
                                (Call
                                   ( "__derive_coll_val",
                                     [ a; ident g i ] )) )))
                      [ assign g ok (expr g (Bool_lit false)) ] ])
        | _ -> checks
      in
      let body =
        { stmts = checks @ [ incr g i ]; tail = None }
      in
      let stmts =
        [ stmt g
            (Let (ok, None, expr g (Binary (Eq, len_call g a, len_call g b))));
          stmt g (Let (i, None, int_lit g 0));
          stmt g (While (lt_len g i a, body)) ]
      in
      (stmts, ident g ok)
  | Iter_ty _ | Ref_ty _ | Mut_ref_ty _ | Closure_ty _ | Future_ty _ | Task_ty _ ->
      (* rejected by [supported] before synthesis *)
      ([], expr g (Bool_lit false))

and gen_eq_opt g payload a b =
  let x = fresh g "e" in
  let y = fresh g "e" in
  let (stmts, inner_eq) = gen_eq g payload (ident g x) (ident g y) in
  let arm pat body = { pat; guard = None; body } in
  let pat desc = { pdesc = desc; pspan = g.span } in
  let inner =
    expr g
      (Match_expr
         ( b,
           [ arm
               (pat (g.ctx.some_pat payload y))
               { stmts; tail = Some inner_eq };
             arm
               (pat (g.ctx.none_pat payload))
               { stmts = []; tail = Some (expr g (Bool_lit false)) } ] ))
  in
  ( [],
    expr g
      (Match_expr
         ( a,
           [ arm
               (pat (g.ctx.some_pat payload x))
               { stmts = []; tail = Some inner };
             arm
               (pat (g.ctx.none_pat payload))
               { stmts = [];
                 tail =
                   Some
                     (expr g
                        (Match_expr
                           ( b,
                             [ arm
                                 (pat (g.ctx.some_pat payload y))
                                 { stmts = [];
                                   tail =
                                     Some (expr g (Bool_lit false)) };
                               arm
                                 (pat (g.ctx.none_pat payload))
                                 { stmts = [];
                                   tail =
                                     Some (expr g (Bool_lit true)) } ] )))
               } ] )) )

and gen_eq_res g t e a b =
  let x = fresh g "e" in
  let y = fresh g "e" in
  let (ok_stmts, ok_eq) = gen_eq g t (ident g x) (ident g y) in
  let (err_stmts, err_eq) = gen_eq g e (ident g x) (ident g y) in
  let arm pat body = { pat; guard = None; body } in
  let pat desc = { pdesc = desc; pspan = g.span } in
  let inner_ok =
    expr g
      (Match_expr
         ( b,
           [ arm
               (pat (g.ctx.ok_pat t e y))
               { stmts = ok_stmts; tail = Some ok_eq };
             arm
               (pat (g.ctx.err_pat t e y))
               { stmts = []; tail = Some (expr g (Bool_lit false)) } ] ))
  in
  let inner_err =
    expr g
      (Match_expr
         ( b,
           [ arm
               (pat (g.ctx.ok_pat t e y))
               { stmts = []; tail = Some (expr g (Bool_lit false)) };
             arm
               (pat (g.ctx.err_pat t e y))
               { stmts = err_stmts; tail = Some err_eq } ] ))
  in
  ( [],
    expr g
      (Match_expr
         ( a,
           [ arm
               (pat (g.ctx.ok_pat t e x))
               { stmts = []; tail = Some inner_ok };
             arm
               (pat (g.ctx.err_pat t e x))
               { stmts = []; tail = Some inner_err } ] )) )

(* ---- debug ---- *)

(* String-valued debug rendering of a value of type [ty].
   [Vec]/[Option]/[Result] go through generated assoc helper
   methods (collected in [g.helpers], named pre-order,
   listed post-order). *)
let rec gen_debug g ty a : expr =
  match ty with
  | Prim Sa_types.Ptr ->
      (* shardAQ (L6b): String/str Debug is quoted and
         escaped, not bare ([Some("hi")], not [Some(hi)]).
         Compat only: the helper lives in the char runtime,
         which native SLA programs do not splice. *)
      if Sla_error.is_rattle_compat () then
        expr g (Call ("__sla_str_debug", [ a ]))
      else a
  | Prim (Sa_types.F64 | Sa_types.F32)
    when Sla_error.is_rattle_compat () ->
      (* shardBK: a float field renders through [{:?}]
         (Rust Debug [1e21]/[3.0]), not [{}] (Display
         [1000000000000000000000]/[3]).  Native keeps [{}]
         below, where both holes are the shortest form. *)
      format_call g "{:?}" [ a ]
  | Prim _ | Raw_ptr | Ty_var _ -> format_call g "{}" [ a ]
  | Struct_ty _ | Enum_ty _ | Generic_ty _ -> (
      match g.ctx.opt_payload ty with
      | Some payload -> gen_debug_opt g payload a
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) -> gen_debug_res g t e a
          | None -> (
              match g.ctx.tuple_fields ty with
              | Some fields ->
                  let fmt =
                    match fields with
                    | [] -> "()"
                    | [ _ ] -> "({},)"
                    | _ ->
                        "("
                        ^ String.concat ", "
                            (List.map (fun _ -> "{}") fields)
                        ^ ")"
                  in
                  format_call g fmt
                    (List.map
                       (fun (fname, fty) ->
                          gen_debug_arg g fty
                            (expr g (Field (a, fname))))
                       fields)
              | None -> expr g (Method_call (a, "debug", [])))))
  | (Vec_ty elem | Slice_ty elem) as ty ->
      let helper = fresh g "debug_" in
      let elem_debug =
        gen_debug_arg g elem (expr g (Index (ident g "xs", ident g "i")))
      in
      let recurse =
        expr g
          (Assoc_call
             ( g.self_name, helper,
               [ ident g "xs";
                 expr g (Binary (Add, ident g "i", int_lit g 1)) ] ))
      in
      let body =
        { stmts =
            [ if_stmt g
                (expr g
                   (Binary
                      ( Ge, ident g "i",
                        expr g
                          (Cast
                             ( expr g (Call ("len", [ ident g "xs" ])),
                               Prim Sa_types.I32 )) )))
                [ return_stmt g (expr g (String_lit "]")) ];
              if_stmt g
                (expr g (Binary (Gt, ident g "i", int_lit g 0)))
                [ return_stmt g
                    (format_call g ", {}{}" [ elem_debug; recurse ]) ];
              return_stmt g
                (format_call g "{}{}" [ elem_debug; recurse ]) ];
          tail = None }
      in
      g.helpers <-
        mk_method g helper
          [ param "xs" ty; param "i" (Prim Sa_types.I32) ]
          (Prim Sa_types.Ptr) body No_self
        :: g.helpers;
      format_call g "[{}"
        [ expr g (Assoc_call (g.self_name, helper, [ a; int_lit g 0 ])) ]
  | Array_ty (elem, n) ->
      let args =
        List.init n (fun i ->
            gen_debug_arg g elem (expr g (Index (a, int_lit g i))))
      in
      let fmt =
        "[" ^ String.concat ", " (List.init n (fun _ -> "{}")) ^ "]"
      in
      format_call g fmt args
  | Box_ty elem -> gen_debug g elem (expr g (Deref a))
  | Rc_ty (_, elem) -> gen_debug g elem (expr g (Deref a))
  | Refcell_ty elem ->
      gen_debug g elem
        (expr g (Deref (expr g (Method_call (a, "borrow", [])))))
  | (Map_ty _ | Set_ty _) as ty ->
      (* Insertion-order [{k: v, ...}] / [{k, ...}] through a
         recursive assoc helper over the entry intrinsics,
         like the [Vec] debug helper. *)
      let helper = fresh g "debug_" in
      let key_call = coll_key_call (coll_key_of ty) in
      let key =
        expr g (Call (key_call, [ ident g "m"; ident g "i" ]))
      in
      (* shardAA: an aggregate value renders through
         [gen_debug_arg] on the value copy, like a Vec
         element; the legacy scalar value passes through. *)
      let val_arg =
        let raw =
          expr g
            (Call ("__derive_coll_val", [ ident g "m"; ident g "i" ]))
        in
        match ty with
        | Map_ty (_, _, valty) -> (
            match !valty with
            | Some vty -> gen_debug_arg g vty raw
            | None -> raw)
        | _ -> raw
      in
      let entry =
        (* shardBA: a string key renders through [{:?}] so
           quotes/backslashes/control bytes escape like the
           Rust [Debug] of the key; native SLA [{:?}] on a
           string is bare, so native keeps the quoted [{}]
           spelling. *)
        match (is_map_ty ty, coll_key_of ty) with
        | true, Str_key | true, Str_key_i64 ->
            if Sla_error.is_rattle_compat () then
              format_call g "{:?}: {}" [ key; val_arg ]
            else format_call g "\"{}\": {}" [ key; val_arg ]
        | true, I32_key | true, I32_key_i64 | true, I64_key ->
            format_call g "{}: {}" [ key; val_arg ]
        | true, Pair_key _ ->
            format_call g "{:?}: {}" [ key; val_arg ]
        | false, Str_key | false, Str_key_i64 ->
            if Sla_error.is_rattle_compat () then
              format_call g "{:?}" [ key ]
            else format_call g "\"{}\"" [ key ]
        | false, I32_key | false, I32_key_i64 | false, I64_key -> format_call g "{}" [ key ]
        | false, Pair_key _ -> format_call g "{:?}" [ key ]
      in
      let recurse =
        expr g
          (Assoc_call
             ( g.self_name, helper,
               [ ident g "m";
                 expr g (Binary (Add, ident g "i", int_lit g 1)) ] ))
      in
      let body =
        { stmts =
            [ if_stmt g
                (expr g
                   (Binary
                      ( Ge, ident g "i",
                        expr g
                          (Cast
                             ( expr g (Call ("len", [ ident g "m" ])),
                               Prim Sa_types.I32 )) )))
                [ return_stmt g (expr g (String_lit "}")) ];
              if_stmt g
                (expr g (Binary (Gt, ident g "i", int_lit g 0)))
                [ return_stmt g
                    (format_call g ", {}{}" [ entry; recurse ]) ];
              return_stmt g
                (format_call g "{}{}" [ entry; recurse ]) ];
          tail = None }
      in
      g.helpers <-
        mk_method g helper
          [ param "m" ty; param "i" (Prim Sa_types.I32) ]
          (Prim Sa_types.Ptr) body No_self
        :: g.helpers;
      format_call g "{{{}"
        [ expr g (Assoc_call (g.self_name, helper, [ a; int_lit g 0 ])) ]
  | Iter_ty _ | Ref_ty _ | Mut_ref_ty _ | Closure_ty _ | Future_ty _ | Task_ty _ -> format_call g "{}" [ a ]

(* Debug rendering in a [format] hole: primitives and strings
   pass through directly (the pre-container shape), aggregates
   render through [gen_debug]. *)
and gen_debug_arg g ty a : expr =
  match ty with
  | Prim Sa_types.Ptr -> gen_debug g ty a
  | Prim (Sa_types.F64 | Sa_types.F32)
    when Sla_error.is_rattle_compat () ->
      (* shardBK: see [gen_debug]; the outer hole is [{}],
         so the float must pre-render as a Debug string. *)
      gen_debug g ty a
  | Prim _ | Raw_ptr -> a
  | _ -> gen_debug g ty a

and gen_debug_opt g payload a =
  let helper = fresh g "debug_" in
  let arm pat body = { pat; guard = None; body } in
  let pat desc = { pdesc = desc; pspan = g.span } in
  let body =
    { stmts =
        [ stmt g
            (Expr_stmt
               (expr g
                  (Match_expr
                     ( ident g "o",
                       [ arm
                           (pat (g.ctx.some_pat payload "v"))
                           { stmts =
                               [ return_stmt g
                                   (format_call g "Some({})"
                                      [ gen_debug_arg g payload
                                          (ident g "v") ]) ];
                             tail = None };
                         arm
                           (pat (g.ctx.none_pat payload))
                           { stmts =
                               [ return_stmt g
                                   (format_call g "None" []) ];
                             tail = None } ] ))));
          return_stmt g (expr g (String_lit "")) ];
      tail = None }
  in
  g.helpers <-
    mk_method g helper
      [ param "o" (g.ctx.opt_ty payload) ]
      (Prim Sa_types.Ptr) body No_self
    :: g.helpers;
  expr g (Assoc_call (g.self_name, helper, [ a ]))

and gen_debug_res g t e a =
  let helper = fresh g "debug_" in
  let arm pat body = { pat; guard = None; body } in
  let pat desc = { pdesc = desc; pspan = g.span } in
  let body =
    { stmts =
        [ stmt g
            (Expr_stmt
               (expr g
                  (Match_expr
                     ( ident g "o",
                       [ arm
                           (pat (g.ctx.ok_pat t e "v"))
                           { stmts =
                               [ return_stmt g
                                   (format_call g "Ok({})"
                                      [ gen_debug_arg g t (ident g "v") ]) ];
                             tail = None };
                         arm
                           (pat (g.ctx.err_pat t e "v"))
                           { stmts =
                               [ return_stmt g
                                   (format_call g "Err({})"
                                      [ gen_debug_arg g e (ident g "v") ]) ];
                             tail = None } ] ))));
          return_stmt g (expr g (String_lit "")) ];
      tail = None }
  in
  g.helpers <-
    mk_method g helper
      [ param "o" (g.ctx.res_ty t e) ]
      (Prim Sa_types.Ptr) body No_self
    :: g.helpers;
  expr g (Assoc_call (g.self_name, helper, [ a ]))

(* ---- hash ---- *)

let rec gen_hash g ty a : stmt list * expr =
  match ty with
  | Prim Sa_types.Ptr ->
      let acc = fresh g "h" in
      let s = fresh g "h" in
      let i = fresh g "h" in
      let byte =
        (* Compiler-synthesized raw read over a string this
           generated body owns: trusted, under [unsafe]. *)
        expr g
          (Unsafe_expr
             { stmts = [];
               tail =
                 Some
                   (expr g
                      (Cast
                         ( expr g
                             (Call
                                ( "PTR_BYTE_AT",
                                  [ expr g
                                      (Call ("STR_PTR", [ ident g s ]));
                                    ident g i ] )),
                           Prim Sa_types.I64 ))) })
      in
      let body =
        { stmts =
            [ assign g acc (combine g (ident g acc) 33 byte); incr g i ];
          tail = None }
      in
      let stmts =
        [ stmt g
            (Let (acc, Some (Prim Sa_types.I64), int_lit g 5381));
          stmt g (Let (s, None, format_call g "{}" [ a ]));
          stmt g (Let (i, None, int_lit g 0));
          stmt g (While (lt_len g i (ident g s), body)) ]
      in
      (stmts, ident g acc)
  | Prim _ | Raw_ptr | Ty_var _ ->
      ([], expr g (Cast (a, Prim Sa_types.I64)))
  | Struct_ty _ | Enum_ty _ | Generic_ty _ -> (
      match g.ctx.opt_payload ty with
      | Some payload ->
          let x = fresh g "h" in
          let (stmts, h) = gen_hash g payload (ident g x) in
          let arm pat body = { pat; guard = None; body } in
          let pat desc = { pdesc = desc; pspan = g.span } in
          ( [],
            expr g
              (Match_expr
                 ( a,
                   [ arm
                       (pat (g.ctx.some_pat payload x))
                       { stmts;
                         tail =
                           Some
                             (expr g
                                (Binary
                                   ( Add,
                                     expr g
                                       (Binary (Mul, h, int_lit g 31)),
                                     int_lit g 1 ))) };
                     arm
                       (pat (g.ctx.none_pat payload))
                       { stmts = []; tail = Some (int_lit g 0) } ] )) )
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) ->
              let x = fresh g "h" in
              let (ok_stmts, ok_h) = gen_hash g t (ident g x) in
              let (err_stmts, err_h) = gen_hash g e (ident g x) in
              let arm pat body = { pat; guard = None; body } in
              let pat desc = { pdesc = desc; pspan = g.span } in
              let combine h tag =
                expr g
                  (Binary
                     ( Add,
                       expr g (Binary (Mul, h, int_lit g 31)),
                       int_lit g tag ))
              in
              ( [],
                expr g
                  (Match_expr
                     ( a,
                       [ arm
                           (pat (g.ctx.ok_pat t e x))
                           { stmts = ok_stmts;
                             tail = Some (combine ok_h 1) };
                         arm
                           (pat (g.ctx.err_pat t e x))
                           { stmts = err_stmts;
                             tail = Some (combine err_h 2) } ] )) )
          | None -> (
              match g.ctx.tuple_fields ty with
              | Some fields ->
                  let parts =
                    List.map
                      (fun (fname, fty) ->
                         gen_hash g fty
                           (expr g (Field (a, fname))))
                      fields
                  in
                  let tail =
                    match List.map snd parts with
                    | [] -> int_lit g 0
                    | first :: rest ->
                        List.fold_left
                          (fun acc h -> combine g acc 31 h)
                          first rest
                  in
                  (List.concat_map fst parts, tail)
              | None ->
                  ([], expr g (Method_call (a, "hash", []))))))
  | Vec_ty elem | Slice_ty elem ->
      let acc = fresh g "h" in
      let i = fresh g "h" in
      let (elem_stmts, elem_h) =
        gen_hash g elem (expr g (Index (a, ident g i)))
      in
      let body =
        { stmts =
            elem_stmts
            @ [ assign g acc (combine g (ident g acc) 31 elem_h);
                incr g i ];
          tail = None }
      in
      let stmts =
        [ stmt g
            (Let
               ( acc, Some (Prim Sa_types.I64),
                 expr g (Cast (len_call g a, Prim Sa_types.I64)) ));
          stmt g (Let (i, None, int_lit g 0));
          stmt g (While (lt_len g i a, body)) ]
      in
      (stmts, ident g acc)
  | Array_ty (elem, n) ->
      let parts =
        List.init n (fun i ->
            gen_hash g elem (expr g (Index (a, int_lit g i))))
      in
      let stmts = List.concat_map fst parts in
      let tail =
        List.fold_left
          (fun acc h ->
             expr g
               (Binary
                  (Add, expr g (Binary (Mul, acc, int_lit g 31)), h)))
          (int_lit g 5381) (List.map snd parts)
      in
      (stmts, tail)
  | Box_ty elem -> gen_hash g elem (expr g (Deref a))
  | Rc_ty (_, elem) -> gen_hash g elem (expr g (Deref a))
  | Refcell_ty elem ->
      gen_hash g elem
        (expr g (Deref (expr g (Method_call (a, "borrow", [])))))
  | (Map_ty _ | Set_ty _) as ty ->
      (* Order-insensitive: the length plus the sum of the
         per-entry hashes, so equal collections hash equally
         whatever their insertion order. *)
      let acc = fresh g "h" in
      let i = fresh g "h" in
      let key_variant = coll_key_of ty in
      let key_ty = coll_key_derive_ty key_variant in
      let key_call = coll_key_call key_variant in
      let key = expr g (Call (key_call, [ a; ident g i ])) in
      let (key_stmts, key_h) = gen_hash g key_ty key in
      (* shardBA: an aggregate value hashes through
         [gen_hash] on the entry copy, like a Vec element;
         the legacy scalar value casts to i64. *)
      let (val_stmts, entry_h) =
        match ty with
        | Map_ty (_, _, valty) -> (
            match !valty with
            | Some vty ->
                let (v_stmts, v_h) =
                  gen_hash g vty
                    (expr g
                       (Call ("__derive_coll_val", [ a; ident g i ])))
                in
                (v_stmts, combine g key_h 31 v_h)
            | None ->
                ( [],
                  combine g key_h 31
                    (expr g
                       (Cast
                          ( expr g
                              (Call
                                 ("__derive_coll_val", [ a; ident g i ])),
                            Prim Sa_types.I64 ))) ))
        | _ -> ([], key_h)
      in
      let body =
        { stmts =
            key_stmts @ val_stmts
            @ [ assign g acc
                  (expr g (Binary (Add, ident g acc, entry_h)));
                incr g i ];
          tail = None }
      in
      let stmts =
        [ stmt g
            (Let
               ( acc, Some (Prim Sa_types.I64),
                 expr g (Cast (len_call g a, Prim Sa_types.I64)) ));
          stmt g (Let (i, None, int_lit g 0));
          stmt g (While (lt_len g i a, body)) ]
      in
      (stmts, ident g acc)
  | Iter_ty _ | Ref_ty _ | Mut_ref_ty _ | Closure_ty _ | Future_ty _ | Task_ty _ -> ([], int_lit g 0)

(* ---- default ---- *)

let rec gen_default g ty : expr =
  match ty with
  | Prim Sa_types.I1 -> expr g (Bool_lit false)
  | Prim Sa_types.Ptr -> expr g (String_lit "")
  | Prim t when is_float_prim t -> expr g (Float_lit (0.0, None))
  | Prim _ | Ty_var _ -> int_lit g 0
  | Raw_ptr -> expr g (Cast (int_lit g 0, Raw_ptr))
  | Struct_ty name | Enum_ty name -> (
      match g.ctx.opt_payload ty with
      | Some payload -> expr g (g.ctx.none_ctor payload)
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) ->
              expr g (g.ctx.ok_ctor t e (gen_default g t))
          | None -> (
              match g.ctx.tuple_fields ty with
              | Some fields ->
                  expr g
                    (Struct_lit
                       ( name,
                         List.map
                           (fun (fname, fty) ->
                              (fname, gen_default g fty))
                           fields,
                         None ))
              | None ->
                  expr g (Assoc_call (name, "default", [])))))
  | Generic_ty _ -> (
      match g.ctx.opt_payload ty with
      | Some payload -> expr g (g.ctx.none_ctor payload)
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) ->
              expr g (g.ctx.ok_ctor t e (gen_default g t))
          | None -> (
              match g.ctx.tuple_fields ty with
              | Some fields ->
                  expr g
                    (Array_lit
                       (List.map
                          (fun (_, fty) -> gen_default g fty)
                          fields))
              | None ->
                  expr g
                    (Assoc_call (ty_mangle ty, "default", [])))))
  | Vec_ty _ -> expr g (Assoc_call ("Vec", "new", []))
  | Array_ty (elem, n) -> expr g (Array_repeat (gen_default g elem, n))
  | Box_ty elem ->
      expr g (Assoc_call ("Box", "new", [ gen_default g elem ]))
  | Refcell_ty elem ->
      expr g (Assoc_call ("RefCell", "new", [ gen_default g elem ]))
  | Rc_ty ((Rc | Arc) as kind, elem) ->
      expr g
        (Assoc_call
           (rc_kind_name kind, "new", [ gen_default g elem ]))
  | Rc_ty (Weak, _) -> int_lit g 0
  | (Map_ty _ | Set_ty _) as ty ->
      expr g (Assoc_call (coll_name ty, "new", []))
  | Slice_ty _ -> expr g (Call ("__derive_empty_slice", []))
  | Iter_ty _ | Ref_ty _ | Mut_ref_ty _ | Closure_ty _ | Future_ty _ | Task_ty _ -> int_lit g 0

(* ---- struct / enum synthesis ---- *)

let subset_note =
  "(primitive, string, raw ptr, struct, enum, Vec, array, \
   Box, RefCell, Rc, Arc, Weak, Option, Result, slice, map or set fields \
   only; Eq/Hash exclude float fields, Copy excludes \
   owning fields)"

let validate_fields ctx span ~kind ~type_name ~variant fields names =
  List.iter
    (fun derive ->
       if derive <> "Clone" then
         List.iter
           (fun (fname, fty) ->
              if not (supported ctx derive fty) then
                Sla_error.error span
                  (Printf.sprintf
                     "@derive(%s) on %s '%s': field '%s'%s has a \
                      type outside the sla unit 21 S4d derive \
                      subset %s"
                     derive kind type_name fname
                     (match variant with
                      | Some v -> Printf.sprintf " of variant '%s'" v
                      | None -> "")
                     subset_note))
           fields)
    names

let wants_eq names = List.mem "PartialEq" names || List.mem "Eq" names

(* Derived ordering (slabob P0-B): [lt]/[le]/[gt]/[ge] over
   the fields in declaration order.  The lexicographic fold
   is [strict f0 || (f0 == o0 && rest)], with the last field
   taking the operator itself; a NaN float field makes both
   the strict test and the equality false, so every derived
   comparison is false, as in Rust.  shardBA: the fold is
   statement-collecting like [gen_eq], because [Vec]/slice
   ordering (and [Vec] equality inside the fold) needs a
   loop; every collected statement is a pure read with
   length-guarded indices, so running them ahead of the
   fold expression does not change the result. *)
let ord_method_name = function
  | Lt -> "lt" | Le -> "le" | Gt -> "gt" | Ge -> "ge"
  | _ -> assert false

let rec gen_ord g op ty a b : stmt list * expr =
  let strict = match op with Lt | Le -> Lt | _ -> Gt in
  match ty with
  | Vec_ty elem | Slice_ty elem ->
      (* Lexicographic: the first differing element decides
         by the strict operator; a common prefix falls back
         to the length comparison under [op] itself
         (shorter is less). *)
      let res = fresh g "o" in
      let i = fresh g "o" in
      let done_ = fresh g "o" in
      let idx v = expr g (Index (v, ident g i)) in
      let (eq_stmts, elem_eq) = gen_eq g elem (idx a) (idx b) in
      let (ord_stmts, elem_ord) =
        gen_ord g strict elem (idx a) (idx b)
      in
      let cond =
        expr g
          (Binary
             ( And,
               expr g (Binary (And, lt_len g i a, lt_len g i b)),
               expr g (Unary (Not, ident g done_)) ))
      in
      let body =
        { stmts =
            eq_stmts
            @ [ if_stmt g
                  (expr g (Unary (Not, elem_eq)))
                  (ord_stmts
                   @ [ assign g res elem_ord;
                       assign g done_ (expr g (Bool_lit true)) ]);
                incr g i ];
          tail = None }
      in
      let stmts =
        [ stmt g
            (Let
               ( res,
                 None,
                 expr g (Binary (op, len_call g a, len_call g b)) ));
          stmt g (Let (i, None, int_lit g 0));
          stmt g (Let (done_, None, expr g (Bool_lit false)));
          stmt g (While (cond, body)) ]
      in
      (stmts, ident g res)
  | Array_ty (elem, n) ->
      gen_ord_fields g op
        (List.init n (fun i ->
             ( elem,
               expr g (Index (a, int_lit g i)),
               expr g (Index (b, int_lit g i)) )))
  | Box_ty elem -> gen_ord g op elem (expr g (Deref a)) (expr g (Deref b))
  | Rc_ty (_, elem) ->
      gen_ord g op elem (expr g (Deref a)) (expr g (Deref b))
  | Refcell_ty elem ->
      let borrow v =
        expr g (Deref (expr g (Method_call (v, "borrow", []))))
      in
      gen_ord g op elem (borrow a) (borrow b)
  | Struct_ty _ | Enum_ty _ | Generic_ty _ -> (
      match g.ctx.opt_payload ty with
      | Some payload ->
          (* [None] below every [Some]; payloads recurse. *)
          let x = fresh g "o" in
          let y = fresh g "o" in
          let (stmts, inner_ord) =
            gen_ord g op payload (ident g x) (ident g y)
          in
          let arm pat body = { pat; guard = None; body } in
          let pat desc = { pdesc = desc; pspan = g.span } in
          let const_arm desc value =
            arm (pat desc)
              { stmts = []; tail = Some (expr g (Bool_lit value)) }
          in
          let inner =
            expr g
              (Match_expr
                 ( b,
                   [ arm
                       (pat (g.ctx.some_pat payload y))
                       { stmts; tail = Some inner_ord };
                     const_arm (g.ctx.none_pat payload)
                       (op = Gt || op = Ge) ] ))
          in
          ( [],
            expr g
              (Match_expr
                 ( a,
                   [ arm
                       (pat (g.ctx.some_pat payload x))
                       { stmts = []; tail = Some inner };
                     arm
                       (pat (g.ctx.none_pat payload))
                       { stmts = [];
                         tail =
                           Some
                             (expr g
                                (Match_expr
                                   ( b,
                                     [ const_arm
                                         (g.ctx.some_pat payload y)
                                         (op = Lt || op = Le);
                                       const_arm
                                         (g.ctx.none_pat payload)
                                         (op = Le || op = Ge) ] ))) }
                   ] )) )
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) ->
              (* [Ok] below [Err] (the Rust [Result] order);
                 payloads recurse per arm. *)
              let x = fresh g "o" in
              let y = fresh g "o" in
              let (ok_stmts, ok_ord) =
                gen_ord g op t (ident g x) (ident g y)
              in
              let (err_stmts, err_ord) =
                gen_ord g op e (ident g x) (ident g y)
              in
              let arm pat body = { pat; guard = None; body } in
              let pat desc = { pdesc = desc; pspan = g.span } in
              let const_arm desc value =
                arm (pat desc)
                  { stmts = []; tail = Some (expr g (Bool_lit value)) }
              in
              let inner_ok =
                expr g
                  (Match_expr
                     ( b,
                       [ arm
                           (pat (g.ctx.ok_pat t e y))
                           { stmts = ok_stmts; tail = Some ok_ord };
                         const_arm (g.ctx.err_pat t e y)
                           (op = Lt || op = Le) ] ))
              in
              let inner_err =
                expr g
                  (Match_expr
                     ( b,
                       [ const_arm (g.ctx.ok_pat t e y)
                           (op = Gt || op = Ge);
                         arm
                           (pat (g.ctx.err_pat t e y))
                           { stmts = err_stmts; tail = Some err_ord }
                       ] ))
              in
              ( [],
                expr g
                  (Match_expr
                     ( a,
                       [ arm
                           (pat (g.ctx.ok_pat t e x))
                           { stmts = []; tail = Some inner_ok };
                         arm
                           (pat (g.ctx.err_pat t e x))
                           { stmts = []; tail = Some inner_err } ] )) )
          | None -> (
              match g.ctx.tuple_fields ty with
              | Some fields ->
                  gen_ord_fields g op
                    (List.map
                       (fun (fname, fty) ->
                          ( fty,
                            expr g (Field (a, fname)),
                            expr g (Field (b, fname)) ))
                       fields)
              | None ->
                  ( [],
                    expr g
                      (Method_call (a, ord_method_name op, [ b ])) ))))
  | _ -> ([], expr g (Binary (op, a, b)))

and gen_ord_fields g op fields : stmt list * expr =
  match fields with
  | [] -> ([], expr g (Bool_lit (op = Le || op = Ge)))
  | [ (ty, a, b) ] -> gen_ord g op ty a b
  | (ty, a, b) :: rest ->
      let strict = match op with Lt | Le -> Lt | _ -> Gt in
      let (eq_stmts, field_eq) = gen_eq g ty a b in
      let (ord_stmts, strict_ord) = gen_ord g strict ty a b in
      let (rest_stmts, rest_ord) = gen_ord_fields g op rest in
      ( eq_stmts @ ord_stmts @ rest_stmts,
        expr g
          (Binary
             ( Or,
               strict_ord,
               expr g (Binary (And, field_eq, rest_ord)) )) )

let synthesize_struct ctx span ~validate ~display ~self_name ~self_ty
    ~fields names =
  if validate then
    validate_fields ctx span ~kind:"struct" ~type_name:display
      ~variant:None fields names;
  let g =
    { ctx; span; self_name; counter = 0; helpers = [] }
  in
  let field_of who fname = expr g (Field (ident g who, fname)) in
  let methods = ref [] in
  if wants_eq names then begin
    let stmts = ref [ stmt g (Let ("__derive_ok", None, expr g (Bool_lit true))) ] in
    List.iter
      (fun (fname, fty) ->
         let (field_stmts, field_eq) =
           gen_eq g fty (field_of "self" fname) (field_of "other" fname)
         in
         stmts :=
           !stmts @ field_stmts
           @ [ if_stmt g
                 (expr g (Unary (Not, field_eq)))
                 [ assign g "__derive_ok" (expr g (Bool_lit false)) ] ])
      fields;
    methods :=
      mk_method g "eq"
        [ param "other" self_ty ]
        (Prim Sa_types.I1)
        { stmts = !stmts; tail = Some (ident g "__derive_ok") }
        Self_copy
      :: !methods
  end;
  if List.mem "PartialOrd" names then
    List.iter
      (fun op ->
         let (ord_stmts, body) =
           gen_ord_fields g op
             (List.map
                (fun (fname, fty) ->
                   (fty, field_of "self" fname, field_of "other" fname))
                fields)
         in
         methods :=
           mk_method g (ord_method_name op)
             [ param "other" self_ty ]
             (Prim Sa_types.I1)
             { stmts = ord_stmts; tail = Some body }
             Self_copy
           :: !methods)
      [ Lt; Le; Gt; Ge ];
  if List.mem "Debug" names then begin
    let fmt =
      match fields with
      | [] -> display ^ " {{}}"
      | _ ->
          display ^ " {{ "
          ^ String.concat ", "
              (List.map (fun (fname, _) -> fname ^ ": {}") fields)
          ^ " }}"
    in
    let args =
      List.map
        (fun (fname, fty) ->
           gen_debug_arg g fty (field_of "self" fname))
        fields
    in
    methods :=
      mk_method g "debug" [] (Prim Sa_types.Ptr)
        { stmts = []; tail = Some (format_call g fmt args) }
        Self_copy
      :: !methods;
    (* helpers collected during debug generation, post-order *)
    methods := List.rev g.helpers @ !methods;
    g.helpers <- []
  end;
  if List.mem "Hash" names then begin
    let stmts =
      ref
        [ stmt g
            (Let
               ("__derive_h", Some (Prim Sa_types.I64), int_lit g 5381)) ]
    in
    List.iter
      (fun (fname, fty) ->
         let (field_stmts, field_h) =
           gen_hash g fty (field_of "self" fname)
         in
         stmts :=
           !stmts @ field_stmts
           @ [ assign g "__derive_h"
                 (expr g
                    (Binary
                       ( Add,
                         expr g
                           (Binary
                              (Mul, ident g "__derive_h", int_lit g 31)),
                         field_h ))) ])
      fields;
    methods :=
      mk_method g "hash" [] (Prim Sa_types.I64)
        { stmts = !stmts; tail = Some (ident g "__derive_h") }
        Self_copy
      :: !methods
  end;
  if List.mem "Default" names then begin
    let lit =
      expr g
        (Struct_lit
           ( self_name,
             List.map
               (fun (fname, fty) -> (fname, gen_default g fty))
               fields,
             None ))
    in
    methods :=
      mk_method g "default" [] self_ty
        { stmts = [ return_stmt g lit ]; tail = None }
        No_self
      :: !methods
  end;
  List.rev !methods

(* Enum synthesis: nested-[match] bodies exactly as a
   hand-written impl would spell them.  Struct-variant pattern
   bindings must be the payload field names, so [eq] first
   copies the outer bindings (and [other], which a payload
   field may shadow) into fresh [__derive_*] locals before the
   inner [match]; a string payload copies through [format], a
   plain [let] would move it.  [debug] returns from each arm
   because string-valued [match] arms may not end in a
   [format] call. *)
let synthesize_enum ctx ?(validate = true) ?display ?self_name
    ?self_ty (ed : enum_decl) names =
  let span = ed.espan in
  let display = Option.value display ~default:ed.ename in
  let self_name = Option.value self_name ~default:ed.ename in
  let self_ty = Option.value self_ty ~default:(Enum_ty ed.ename) in
  List.iter
    (fun (v : enum_variant) ->
       List.iter
         (fun (fname, _) ->
            if
              fname = "__derive_other"
              && (wants_eq names || List.mem "PartialOrd" names)
            then
              Sla_error.error span
                (Printf.sprintf
                   "@derive(PartialEq) on enum '%s': payload field \
                    '%s' of variant '%s' collides with the sla \
                    unit 21 S4d derive synthesis"
                   display fname v.vname))
         v.vfields;
       if validate then
         validate_fields ctx span ~kind:"enum" ~type_name:display
           ~variant:(Some v.vname) v.vfields names)
    ed.evariants;
  if List.mem "Default" names && ed.evariants = [] then
    Sla_error.error span
      (Printf.sprintf
         "@derive(Default) on enum '%s': an empty enum has no \
          default variant in the sla unit 21 S4d derive subset"
         display);
  let g =
    { ctx; span; self_name; counter = 0; helpers = [] }
  in
  let bindings prefix (v : enum_variant) =
    if v.vtuple then
      List.mapi
        (fun i _ -> Printf.sprintf "__derive_%s%d" prefix i)
        v.vfields
    else List.map fst v.vfields
  in
  let pat v binds =
    { pdesc = PEnum (self_name, v.vname, binds); pspan = span }
  in
  let wildcard_arm tail =
    { pat = { pdesc = PWildcard; pspan = span }; guard = None;
      body = { stmts = []; tail = Some tail } }
  in
  let methods = ref [] in
  if wants_eq names then begin
    let arm (v : enum_variant) =
      let a_binds = bindings "a" v in
      let b_binds = bindings "b" v in
      let copies =
        if v.vtuple then []
        else
          List.mapi
            (fun i bind ->
               let (_, fty) = List.nth v.vfields i in
               let init =
                 match fty with
                 | Prim Sa_types.Ptr -> format_call g "{}" [ ident g bind ]
                 | _ -> ident g bind
               in
               stmt g
                 (Let (Printf.sprintf "__derive_a%d" i, None, init)))
            a_binds
      in
      let parts =
        List.mapi
          (fun i (_, fty) ->
             gen_eq g fty
               (ident g (Printf.sprintf "__derive_a%d" i))
               (ident g (List.nth b_binds i)))
          v.vfields
      in
      let inner_stmts = List.concat_map fst parts in
      let inner_tail =
        match List.map snd parts with
        | [] -> expr g (Bool_lit true)
        | first :: rest ->
            List.fold_left
              (fun acc e -> expr g (Binary (And, acc, e)))
              first rest
      in
      let inner =
        expr g
          (Match_expr
             ( ident g "__derive_other",
               [ { pat = pat v b_binds; guard = None;
                   body = { stmts = inner_stmts; tail = Some inner_tail } };
                 wildcard_arm (expr g (Bool_lit false)) ] ))
      in
      { pat = pat v a_binds; guard = None;
        body = { stmts = copies; tail = Some inner } }
    in
    let body =
      match ed.evariants with
      | [] -> { stmts = []; tail = Some (expr g (Bool_lit false)) }
      | variants ->
          { stmts =
              [ stmt g
                  (Let ("__derive_other", None, ident g "other")) ];
            tail =
              Some
                (expr g
                   (Match_expr (ident g "self", List.map arm variants))) }
    in
    methods :=
      mk_method g "eq" [ param "other" self_ty ]
        (Prim Sa_types.I1) body Self_copy
      :: !methods
  end;
  if List.mem "PartialOrd" names then
    (* Z1 derived enum ordering (Rust [PartialOrd] derive
       shape, the rattle surface): variant declaration order
       first, then payload fields lexicographically within
       the same variant.  Nested [match] exactly like [eq]
       above; the inner match has one arm per variant, so a
       cross-variant comparison is a constant and only the
       same-variant arm reads payloads.  Payload field types
       were validated by [supported] (string payloads order
       lexicographically; Vec/Option/Result payloads stay
       loud; shardBA lifts Vec/Option/Result payloads). *)
    List.iter
      (fun op ->
         let arm i (v : enum_variant) =
           let a_binds = bindings "a" v in
           let copies =
             if v.vtuple then []
             else
               List.mapi
                 (fun k bind ->
                    let (_, fty) = List.nth v.vfields k in
                    let init =
                      match fty with
                      | Prim Sa_types.Ptr ->
                          format_call g "{}" [ ident g bind ]
                      | _ -> ident g bind
                    in
                    stmt g
                      (Let
                         ( Printf.sprintf "__derive_a%d" k,
                           None, init )))
                 a_binds
           in
           let inner_arm j (w : enum_variant) =
             let b_binds = bindings "b" w in
             let (ord_stmts, tail) =
               if j < i then
                 ([], expr g (Bool_lit (op = Gt || op = Ge)))
               else if j > i then
                 ([], expr g (Bool_lit (op = Lt || op = Le)))
               else
                 gen_ord_fields g op
                   (List.mapi
                      (fun k (_, fty) ->
                         ( fty,
                           ident g
                             (Printf.sprintf "__derive_a%d" k),
                           ident g (List.nth b_binds k) ))
                      v.vfields)
             in
             { pat = pat w b_binds; guard = None;
               body = { stmts = ord_stmts; tail = Some tail } }
           in
           let inner =
             expr g
               (Match_expr
                  ( ident g "__derive_other",
                    List.mapi inner_arm ed.evariants ))
           in
           { pat = pat v a_binds; guard = None;
             body = { stmts = copies; tail = Some inner } }
         in
         let body =
           match ed.evariants with
           | [] ->
               { stmts = [];
                 tail =
                   Some (expr g (Bool_lit (op = Le || op = Ge))) }
           | variants ->
               { stmts =
                   [ stmt g
                       (Let
                          ( "__derive_other", None,
                            ident g "other" )) ];
                 tail =
                   Some
                     (expr g
                        (Match_expr
                           ( ident g "self",
                             List.mapi arm variants ))) }
         in
         methods :=
           mk_method g (ord_method_name op)
             [ param "other" self_ty ]
             (Prim Sa_types.I1) body Self_copy
           :: !methods)
      [ Lt; Le; Gt; Ge ];
  if List.mem "Debug" names then begin
    let arm (v : enum_variant) =
      let binds = bindings "a" v in
      let fmt =
        if v.vfields = [] then v.vname
        else if v.vtuple then
          v.vname ^ "("
          ^ String.concat ", " (List.map (fun _ -> "{}") v.vfields)
          ^ ")"
        else
          v.vname ^ " {{ "
          ^ String.concat ", "
              (List.map (fun (fname, _) -> fname ^ ": {}") v.vfields)
          ^ " }}"
      in
      let args =
        List.map2
          (fun (_, fty) bind -> gen_debug_arg g fty (ident g bind))
          v.vfields binds
      in
      { pat = pat v binds; guard = None;
        body =
          { stmts = [ return_stmt g (format_call g fmt args) ];
            tail = None } }
    in
    let body =
      match ed.evariants with
      | [] -> { stmts = []; tail = Some (expr g (String_lit "")) }
      | variants ->
          { stmts =
              [ stmt g
                  (Expr_stmt
                     (expr g
                        (Match_expr
                           (ident g "self", List.map arm variants)))) ];
            tail = Some (expr g (String_lit "")) }
    in
    methods :=
      mk_method g "debug" [] (Prim Sa_types.Ptr) body Self_copy :: !methods;
    methods := List.rev g.helpers @ !methods;
    g.helpers <- []
  end;
  if List.mem "Hash" names then begin
    let arm idx (v : enum_variant) =
      let binds = bindings "a" v in
      let stmts =
        ref
          [ stmt g
              (Let
                 ("__derive_h", Some (Prim Sa_types.I64), int_lit g idx)) ]
      in
      List.iter2
        (fun (_, fty) bind ->
           let (field_stmts, field_h) = gen_hash g fty (ident g bind) in
           stmts :=
             !stmts @ field_stmts
             @ [ assign g "__derive_h"
                   (expr g
                      (Binary
                         ( Add,
                           expr g
                             (Binary
                                (Mul, ident g "__derive_h", int_lit g 31)),
                           field_h ))) ])
        v.vfields binds;
      { pat = pat v binds; guard = None;
        body = { stmts = !stmts; tail = Some (ident g "__derive_h") } }
    in
    let body =
      match ed.evariants with
      | [] -> { stmts = []; tail = Some (int_lit g 5381) }
      | variants ->
          { stmts = [];
            tail =
              Some
                (expr g
                   (Match_expr
                      (ident g "self", List.mapi arm variants))) }
    in
    methods :=
      mk_method g "hash" [] (Prim Sa_types.I64) body Self_copy :: !methods
  end;
  if List.mem "Default" names then begin
    let v = List.hd ed.evariants in
    let lit =
      expr g
        (Enum_lit
           ( self_name, v.vname,
             List.map
               (fun (fname, fty) -> (fname, gen_default g fty))
               v.vfields ))
    in
    methods :=
      mk_method g "default" [] self_ty
        { stmts = [ return_stmt g lit ]; tail = None }
        No_self
      :: !methods
  end;
  List.rev !methods
