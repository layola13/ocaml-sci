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
   [Ord]/[PartialOrd] synthesize [cmp(self, other) -> i64]
   returning [-1]/[0]/[1] (both together emit one [cmp]):
   lexicographic over fields in declaration order, enum
   variant index first then payloads, [None] before [Some],
   [Ok] before [Err], strings lexicographic, [Vec]/slice
   elementwise then length, arrays unrolled.  Float and
   map/set fields are loud for [Ord]/[PartialOrd] (no total
   order), as float fields are for [Eq]/[Hash].  The
   [<]/[<=]/[>]/[>=] operators are sugar for [cmp] against
   zero when the type has a [cmp] method (lowering).

   Field/payload types recurse: primitives, string, raw ptr,
   struct/enum/generic-instantiation (through their own
   derived methods; a missing derive there is a loud
   unknown-method error at lowering), [Vec<T>] (elementwise
   loop eq/hash/cmp, recursive assoc-helper debug because
   string assignment inside a loop is outside the subset;
   collection elements such as [Vec<HashMap<string, i32>>]
   derive like any other element type),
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
   empty collection, [Copy] is loud, and [Ord]/[PartialOrd]
   are loud: a hash collection has no total order consistent
   with its order-insensitive [eq], as in Rust).  Anything else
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
  some_ctor : ty -> expr -> expr_desc;
  none_ctor : ty -> expr_desc;
  ok_ctor : ty -> ty -> expr -> expr_desc;
  err_ctor : ty -> ty -> expr -> expr_desc;
}

let is_float_prim = function Sa_types.F32 | Sa_types.F64 -> true | _ -> false

let rec supported ctx derive ty =
  match ty with
  | Prim (Sa_types.Void | Sa_types.Blob_handle | Sa_types.V128) -> false
  | Prim t
    when (derive = "Eq" || derive = "Hash" || derive = "Ord"
          || derive = "PartialOrd")
         && is_float_prim t ->
      false
  | Prim Sa_types.Ptr -> derive <> "Copy"
  | Prim _ | Raw_ptr -> true
  | Ty_var _ -> true (* conditional: checked per instantiation *)
  | Vec_ty elem -> derive <> "Copy" && supported ctx derive elem
  | Array_ty (elem, _) -> supported ctx derive elem
  | Box_ty elem | Refcell_ty elem ->
      derive <> "Copy" && supported ctx derive elem
  | Struct_ty _ | Enum_ty _ | Generic_ty _ -> (
      match ctx.opt_payload ty with
      | Some payload -> supported ctx derive payload
      | None -> (
          match ctx.res_payloads ty with
          | Some (t, e) ->
              supported ctx derive t && supported ctx derive e
          | None -> derive <> "Copy"))
  | Slice_ty elem ->
      (* A slice is a non-owning (ptr, len) pair: [Copy]
         always, [Default] is the empty slice regardless of
         the element; the other derives recurse. *)
      derive = "Copy" || derive = "Default"
      || supported ctx derive elem
  | Map_ty (kind, key) | Set_ty (kind, key) ->
      derive <> "Copy" && derive <> "Ord" && derive <> "PartialOrd"
      &&
      (match !key with
       | Some I32_key -> kind = Hash
       | Some Str_key -> true
       | None -> false)
  | Iter_ty _ | Ref_ty _ | Closure_ty _ -> false

(* The collection key type of a map/set field type;
   [supported] has already rejected unresolved and B-tree
   [i32] keys before synthesis. *)
let coll_key_of = function
  | Map_ty (_, key) | Set_ty (_, key) -> (
      match !key with Some k -> k | None -> Str_key)
  | _ -> Str_key

let coll_name = function
  | Map_ty (Hash, _) -> "HashMap"
  | Map_ty (Btree, _) -> "BTreeMap"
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
  mutable helpers : (func_decl * bool) list;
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
      ret_borrow_origin = None; body;
      is_extern = false; is_proto = false; is_variadic = false;
      va_name = None; fspan = _g.span },
    has_self )

let param pname pty = { pname; pty; pborrow = false; pref = false }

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
          | None -> ([], expr g (Method_call (a, "eq", [ b ])))))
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
      let key_call =
        match coll_key_of ty with
        | Str_key -> "__derive_coll_key_str"
        | I32_key -> "__derive_coll_key_i32"
      in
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
        if is_map_ty ty then
          checks
          @ [ if_stmt g
                (expr g
                   (Binary
                      ( Ne,
                        expr g (Call ("__derive_coll_get", [ b; key ])),
                        expr g
                          (Call ("__derive_coll_val", [ a; ident g i ]))
                      )))
                [ assign g ok (expr g (Bool_lit false)) ] ]
        else checks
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
  | Iter_ty _ | Ref_ty _ | Closure_ty _ ->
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

(* ---- cmp (Ord/PartialOrd) ---- *)

let neg_one g = expr g (Unary (Neg, int_lit g 1))

let if_expr g cond then_e else_e =
  expr g
    (If_expr
       ( cond, { stmts = []; tail = Some then_e },
         Some { stmts = []; tail = Some else_e } ))

(* [-1]/[0]/[1] from the [<]/[>] operators, which the
   lowering already gives primitives and strings
   (lexicographic byte order). *)
let cmp3 g a b =
  if_expr g
    (expr g (Binary (Lt, a, b)))
    (neg_one g)
    (if_expr g (expr g (Binary (Gt, a, b))) (int_lit g 1) (int_lit g 0))

let rec gen_cmp g ty a b : stmt list * expr =
  match ty with
  | Prim Sa_types.Ptr -> ([], cmp3 g a b)
  | Prim _ | Ty_var _ -> ([], cmp3 g a b)
  | Raw_ptr ->
      (* Address order, unsigned. *)
      ( [],
        cmp3 g
          (expr g (Cast (a, Prim Sa_types.U64)))
          (expr g (Cast (b, Prim Sa_types.U64))) )
  | Struct_ty _ | Enum_ty _ | Generic_ty _ -> (
      match g.ctx.opt_payload ty with
      | Some payload -> gen_cmp_opt g payload a b
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) -> gen_cmp_res g t e a b
          | None -> ([], expr g (Method_call (a, "cmp", [ b ])))))
  | Vec_ty elem | Slice_ty elem ->
      (* Lexicographic: first differing element decides,
         then the shorter sequence is smaller. *)
      let result = fresh g "c" in
      let i = fresh g "c" in
      let idx v = expr g (Index (v, ident g i)) in
      let (elem_stmts, elem_cmp) = gen_cmp g elem (idx a) (idx b) in
      let cond =
        expr g
          (Binary
             ( And,
               expr g (Binary (And, lt_len g i a, lt_len g i b)),
               expr g (Binary (Eq, ident g result, int_lit g 0)) ))
      in
      let body =
        { stmts =
            elem_stmts @ [ assign g result elem_cmp; incr g i ];
          tail = None }
      in
      let stmts =
        [ stmt g
            (Let (result, Some (Prim Sa_types.I64), int_lit g 0));
          stmt g (Let (i, None, int_lit g 0));
          stmt g (While (cond, body)) ]
      in
      let tail =
        if_expr g
          (expr g (Binary (Ne, ident g result, int_lit g 0)))
          (ident g result)
          (cmp3 g (len_call g a) (len_call g b))
      in
      (stmts, tail)
  | Array_ty (elem, n) ->
      let result = fresh g "c" in
      let stmts =
        ref
          [ stmt g
              (Let (result, Some (Prim Sa_types.I64), int_lit g 0)) ]
      in
      for i = 0 to n - 1 do
        let (elem_stmts, elem_cmp) =
          gen_cmp g elem
            (expr g (Index (a, int_lit g i)))
            (expr g (Index (b, int_lit g i)))
        in
        stmts :=
          !stmts
          @ [ if_stmt g
                (expr g (Binary (Eq, ident g result, int_lit g 0)))
                (elem_stmts @ [ assign g result elem_cmp ]) ]
      done;
      (!stmts, ident g result)
  | Box_ty elem -> gen_cmp g elem (expr g (Deref a)) (expr g (Deref b))
  | Refcell_ty elem ->
      let borrow v =
        expr g (Deref (expr g (Method_call (v, "borrow", []))))
      in
      gen_cmp g elem (borrow a) (borrow b)
  | Map_ty _ | Set_ty _ | Iter_ty _ | Ref_ty _ | Closure_ty _ ->
      (* rejected by [supported] before synthesis *)
      ([], int_lit g 0)

and gen_cmp_opt g payload a b =
  let x = fresh g "c" in
  let y = fresh g "c" in
  let (stmts, inner_cmp) = gen_cmp g payload (ident g x) (ident g y) in
  let arm pat body = { pat; guard = None; body } in
  let pat desc = { pdesc = desc; pspan = g.span } in
  let inner_some =
    expr g
      (Match_expr
         ( b,
           [ arm
               (pat (g.ctx.some_pat payload y))
               { stmts; tail = Some inner_cmp };
             arm
               (pat (g.ctx.none_pat payload))
               { stmts = []; tail = Some (int_lit g 1) } ] ))
  in
  let inner_none =
    expr g
      (Match_expr
         ( b,
           [ arm
               (pat (g.ctx.some_pat payload y))
               { stmts = []; tail = Some (neg_one g) };
             arm
               (pat (g.ctx.none_pat payload))
               { stmts = []; tail = Some (int_lit g 0) } ] ))
  in
  ( [],
    expr g
      (Match_expr
         ( a,
           [ arm
               (pat (g.ctx.some_pat payload x))
               { stmts = []; tail = Some inner_some };
             arm
               (pat (g.ctx.none_pat payload))
               { stmts = []; tail = Some inner_none } ] )) )

and gen_cmp_res g t e a b =
  let x = fresh g "c" in
  let y = fresh g "c" in
  let (ok_stmts, ok_cmp) = gen_cmp g t (ident g x) (ident g y) in
  let (err_stmts, err_cmp) = gen_cmp g e (ident g x) (ident g y) in
  let arm pat body = { pat; guard = None; body } in
  let pat desc = { pdesc = desc; pspan = g.span } in
  let inner_ok =
    expr g
      (Match_expr
         ( b,
           [ arm
               (pat (g.ctx.ok_pat t e y))
               { stmts = ok_stmts; tail = Some ok_cmp };
             arm
               (pat (g.ctx.err_pat t e y))
               { stmts = []; tail = Some (neg_one g) } ] ))
  in
  let inner_err =
    expr g
      (Match_expr
         ( b,
           [ arm
               (pat (g.ctx.ok_pat t e y))
               { stmts = []; tail = Some (int_lit g 1) };
             arm
               (pat (g.ctx.err_pat t e y))
               { stmts = err_stmts; tail = Some err_cmp } ] ))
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
  | Prim Sa_types.Ptr -> a
  | Prim _ | Raw_ptr | Ty_var _ -> format_call g "{}" [ a ]
  | Struct_ty _ | Enum_ty _ | Generic_ty _ -> (
      match g.ctx.opt_payload ty with
      | Some payload -> gen_debug_opt g payload a
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) -> gen_debug_res g t e a
          | None -> expr g (Method_call (a, "debug", []))))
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
          (Prim Sa_types.Ptr) body false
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
  | Refcell_ty elem ->
      gen_debug g elem
        (expr g (Deref (expr g (Method_call (a, "borrow", [])))))
  | (Map_ty _ | Set_ty _) as ty ->
      (* Insertion-order [{k: v, ...}] / [{k, ...}] through a
         recursive assoc helper over the entry intrinsics,
         like the [Vec] debug helper. *)
      let helper = fresh g "debug_" in
      let key_call =
        match coll_key_of ty with
        | Str_key -> "__derive_coll_key_str"
        | I32_key -> "__derive_coll_key_i32"
      in
      let key =
        expr g (Call (key_call, [ ident g "m"; ident g "i" ]))
      in
      let entry =
        match (is_map_ty ty, coll_key_of ty) with
        | true, Str_key ->
            format_call g "\"{}\": {}"
              [ key;
                expr g
                  (Call ("__derive_coll_val", [ ident g "m"; ident g "i" ])) ]
        | true, I32_key ->
            format_call g "{}: {}"
              [ key;
                expr g
                  (Call ("__derive_coll_val", [ ident g "m"; ident g "i" ])) ]
        | false, Str_key -> format_call g "\"{}\"" [ key ]
        | false, I32_key -> format_call g "{}" [ key ]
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
          (Prim Sa_types.Ptr) body false
        :: g.helpers;
      format_call g "{{{}"
        [ expr g (Assoc_call (g.self_name, helper, [ a; int_lit g 0 ])) ]
  | Iter_ty _ | Ref_ty _ | Closure_ty _ -> format_call g "{}" [ a ]

(* Debug rendering in a [format] hole: primitives and strings
   pass through directly (the pre-container shape), aggregates
   render through [gen_debug]. *)
and gen_debug_arg g ty a : expr =
  match ty with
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
      (Prim Sa_types.Ptr) body false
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
      (Prim Sa_types.Ptr) body false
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
        expr g
          (Cast
             ( expr g
                 (Call
                    ( "PTR_BYTE_AT",
                      [ expr g (Call ("STR_PTR", [ ident g s ]));
                        ident g i ] )),
               Prim Sa_types.I64 ))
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
          | None -> ([], expr g (Method_call (a, "hash", [])))))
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
  | Refcell_ty elem ->
      gen_hash g elem
        (expr g (Deref (expr g (Method_call (a, "borrow", [])))))
  | (Map_ty _ | Set_ty _) as ty ->
      (* Order-insensitive: the length plus the sum of the
         per-entry hashes, so equal collections hash equally
         whatever their insertion order. *)
      let acc = fresh g "h" in
      let i = fresh g "h" in
      let (key_ty, key_call) =
        match coll_key_of ty with
        | Str_key -> (Prim Sa_types.Ptr, "__derive_coll_key_str")
        | I32_key -> (Prim Sa_types.I32, "__derive_coll_key_i32")
      in
      let key = expr g (Call (key_call, [ a; ident g i ])) in
      let (key_stmts, key_h) = gen_hash g key_ty key in
      let entry_h =
        if is_map_ty ty then
          combine g key_h 31
            (expr g
               (Cast
                  ( expr g (Call ("__derive_coll_val", [ a; ident g i ])),
                    Prim Sa_types.I64 )))
        else key_h
      in
      let body =
        { stmts =
            key_stmts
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
  | Iter_ty _ | Ref_ty _ | Closure_ty _ -> ([], int_lit g 0)

(* ---- default ---- *)

let rec gen_default g ty : expr =
  match ty with
  | Prim Sa_types.I1 -> expr g (Bool_lit false)
  | Prim Sa_types.Ptr -> expr g (String_lit "")
  | Prim t when is_float_prim t -> expr g (Float_lit 0.0)
  | Prim _ | Ty_var _ -> int_lit g 0
  | Raw_ptr -> expr g (Cast (int_lit g 0, Raw_ptr))
  | Struct_ty name | Enum_ty name -> (
      match g.ctx.opt_payload ty with
      | Some payload -> expr g (g.ctx.none_ctor payload)
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) ->
              expr g (g.ctx.ok_ctor t e (gen_default g t))
          | None -> expr g (Assoc_call (name, "default", []))))
  | Generic_ty _ -> (
      match g.ctx.opt_payload ty with
      | Some payload -> expr g (g.ctx.none_ctor payload)
      | None -> (
          match g.ctx.res_payloads ty with
          | Some (t, e) ->
              expr g (g.ctx.ok_ctor t e (gen_default g t))
          | None ->
              expr g (Assoc_call (ty_mangle ty, "default", []))))
  | Vec_ty _ -> expr g (Assoc_call ("Vec", "new", []))
  | Array_ty (elem, n) -> expr g (Array_repeat (gen_default g elem, n))
  | Box_ty elem ->
      expr g (Assoc_call ("Box", "new", [ gen_default g elem ]))
  | Refcell_ty elem ->
      expr g (Assoc_call ("RefCell", "new", [ gen_default g elem ]))
  | (Map_ty _ | Set_ty _) as ty ->
      expr g (Assoc_call (coll_name ty, "new", []))
  | Slice_ty _ -> expr g (Call ("__derive_empty_slice", []))
  | Iter_ty _ | Ref_ty _ | Closure_ty _ -> int_lit g 0

(* ---- struct / enum synthesis ---- *)

let subset_note =
  "(primitive, string, raw ptr, struct, enum, Vec, array, \
   Box, RefCell, Option, Result, slice, map or set fields \
   only; Eq/Hash/Ord/PartialOrd exclude float fields, \
   Ord/PartialOrd exclude map/set fields, Copy excludes \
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

let wants_cmp names = List.mem "Ord" names || List.mem "PartialOrd" names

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
        true
      :: !methods
  end;
  if wants_cmp names then begin
    let stmts =
      ref
        [ stmt g
            (Let
               ("__derive_cmp", Some (Prim Sa_types.I64), int_lit g 0)) ]
    in
    List.iter
      (fun (fname, fty) ->
         let (field_stmts, field_cmp) =
           gen_cmp g fty (field_of "self" fname) (field_of "other" fname)
         in
         stmts :=
           !stmts
           @ [ if_stmt g
                 (expr g
                    (Binary (Eq, ident g "__derive_cmp", int_lit g 0)))
                 (field_stmts
                  @ [ assign g "__derive_cmp" field_cmp ]) ])
      fields;
    methods :=
      mk_method g "cmp"
        [ param "other" self_ty ]
        (Prim Sa_types.I64)
        { stmts = !stmts; tail = Some (ident g "__derive_cmp") }
        true
      :: !methods
  end;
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
        true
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
        true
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
        false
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
            if fname = "__derive_other" && (wants_eq names || wants_cmp names) then
              Sla_error.error span
                (Printf.sprintf
                   "@derive(PartialEq/Ord) on enum '%s': payload field \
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
        (Prim Sa_types.I1) body true
      :: !methods
  end;
  if wants_cmp names then begin
    (* Variant index decides first: the inner [match] has an
       arm per variant, returning the index comparison for a
       different variant and the lexicographic payload [cmp]
       for the same one. *)
    let arm idx (v : enum_variant) =
      let a_binds = bindings "a" v in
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
      let inner_arm jdx (w : enum_variant) =
        let b_binds = bindings "b" w in
        if jdx <> idx then
          { pat = pat w b_binds; guard = None;
            body =
              { stmts = [];
                tail =
                  Some (if idx < jdx then neg_one g else int_lit g 1) } }
        else begin
          let stmts =
            ref
              [ stmt g
                  (Let
                     ( "__derive_cmp", Some (Prim Sa_types.I64),
                       int_lit g 0 )) ]
          in
          List.iteri
            (fun i (_, fty) ->
               let (field_stmts, field_cmp) =
                 gen_cmp g fty
                   (ident g (Printf.sprintf "__derive_a%d" i))
                   (ident g (List.nth b_binds i))
               in
               stmts :=
                 !stmts
                 @ [ if_stmt g
                       (expr g
                          (Binary
                             (Eq, ident g "__derive_cmp", int_lit g 0)))
                       (field_stmts
                        @ [ assign g "__derive_cmp" field_cmp ]) ])
            v.vfields;
          { pat = pat w b_binds; guard = None;
            body =
              { stmts = !stmts; tail = Some (ident g "__derive_cmp") } }
        end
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
      | [] -> { stmts = []; tail = Some (int_lit g 0) }
      | variants ->
          { stmts =
              [ stmt g
                  (Let ("__derive_other", None, ident g "other")) ];
            tail =
              Some
                (expr g
                   (Match_expr
                      (ident g "self", List.mapi arm variants))) }
    in
    methods :=
      mk_method g "cmp" [ param "other" self_ty ]
        (Prim Sa_types.I64) body true
      :: !methods
  end;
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
      mk_method g "debug" [] (Prim Sa_types.Ptr) body true :: !methods;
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
      mk_method g "hash" [] (Prim Sa_types.I64) body true :: !methods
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
        false
      :: !methods
  end;
  List.rev !methods
