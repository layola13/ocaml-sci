(* Monomorphization for the unit-13 generic surface: generic
   functions, generic structs, and the builtin [Option<T>].

   The pass rewrites a parsed program into the concrete
   subset the lowering already handles:

   - [Option<T>] becomes a synthetic enum instantiation
     ([__sla_opt_<T>] with variants [None] = 0 and
     [Some(T)] = 1, mirroring the SA stdlib tag order);
     [Some(v)] / [None] constructors and [Some(v)] / [None]
     match patterns become plain enum literals/patterns of
     that instantiation.  [Option] method calls stay as
     method calls and are lowered by the [Option] method
     surface in the lowering.
   - A generic struct [Box<T>] becomes one concrete struct
     per distinct type-argument tuple ([Box__i64], ...), and
     a generic enum [E<T>] (unit 21 S4d) one concrete enum
     per tuple the same way; [E<int>::A(v)] literals,
     expected-type [E::A(v)] literals, scrutinee-driven
     [E::A(v)] patterns, explicit [E<int>::A(v)] patterns,
     and [E<int>::default()] all resolve to the
     instantiation.  [@derive] marker impls on either expand
     per instantiation over the concrete field/payload
     types.
   - A generic function [id<T>] becomes one concrete
     function per distinct instantiation; explicit
     [id<int>(5)] calls take their type arguments as
     written, plain [id(7)] calls infer them by unifying
     the parameter types against the argument types.
   - [Result<T, E>] becomes a synthetic enum instantiation
     ([__sla_res_<T>__<E>] with variants [Ok(T)] = 0 and
     [Err(E)] = 1, mirroring the SA stdlib tag order);
     [Ok(v)] / [Err(v)] constructors and [Ok(v)] / [Err(v)]
     match patterns become plain enum literals/patterns of
     that instantiation.  [Result] method calls stay as
     method calls and are lowered by the [Result] method
     surface in the lowering (unit 14).

   Generic templates are also rewritten once under the
   identity substitution as a validation pass, so an
   uninstantiated template with an undefined variable or
   an undeclared type still fails loudly instead of being
   silently dropped.

   Type inference here is deliberately small: it only has
   to type the expressions that feed generic calls,
   [Option] constructors, and [Option] method results.
   Everything it cannot type is a loud error naming the
   construct, never a silent default (the one default is
   the frontend's integer-literal type [i32], matching the
   lowering's literal default). *)

open Sla_ast

let err span msg = Sla_error.error span msg

(* [fn_out] key for one concrete declaration: byte extent
   plus the declaration's original (pre-mangling) name.
   Overload members are stored under their group name, not
   their mangled member key, so the lookup by the original
   declaration hits. *)
let fn_out_key name (f : func_decl) =
  (f.fspan.start, f.fspan.stop, name)

(* Slabob r9d: a let-bound plain closure literal with the
   type environment and the closure scope in force at its
   definition point.  The scope snapshot is what a [dyn Fn]
   coercion of an outer closure that captures this one
   resolves the capture against, so a later rebinding of
   the same name cannot substitute a different closure
   body (bob mesh.rt [holds] captured by the [g.first]
   argument closure). *)
type closure_binding = {
  cb_params : closure_param list;
  (* shardM2: written return annotation, unresolved;
     resolved at a dyn Fn coercion site. *)
  cb_ret : ty option;
  cb_body : expr;
  cb_env : (string * ty) list;
  cb_scope : closure_scope;
}

and closure_scope = (string * closure_binding option) list

type ctx = {
  gstructs : (string, struct_decl) Hashtbl.t;
  genums : (string, enum_decl) Hashtbl.t;
  gfns : (string, func_decl) Hashtbl.t;
  plain_structs : (string, struct_decl) Hashtbl.t;
  opaque_structs : (string, unit) Hashtbl.t;
      (* face8 [struct S;] names (plain and generic),
         collected before any [resolve_ty] so by-value use
         is rejected regardless of declaration order *)
  plain_enums : (string, enum_decl) Hashtbl.t;
  aliases : (string, alias_decl) Hashtbl.t;
      (* slabob r8a: [type Name<T> = RHS;] declarations;
         [resolve_ty] expands uses whose RHS fully
         resolves, otherwise keeps the opaque name with a
         recorded warning *)
  alias_warned : (string, unit) Hashtbl.t;
  alias_depth : int ref;
  plain_struct_names : (string, unit) Hashtbl.t;
  plain_enum_names : (string, unit) Hashtbl.t;
      (* slabob r7 merge: every plain (non-generic, incl.
         lifetime-only) struct/enum name, collected before
         any field resolution so a lifetime-only application
         [Place<'a>] -- parsed as [Generic_ty (name, [])]
         because lifetime arguments are dropped -- resolves
         to the plain type regardless of declaration order;
         [plain_structs]/[plain_enums] alone are populated
         in declaration order during field resolution *)
  fn_sigs : (string, func_decl) Hashtbl.t;
  ov_sets : (string, func_decl list) Hashtbl.t;
  fn_out : (int * int * string, string option) Hashtbl.t;
      (* output name per concrete declaration (keyed by
         [(fspan.start, fspan.stop, original name)], unit 21
         S1c2; the composite key replaces the bare
         [fspan.start] key, whose byte offsets collide
         across [@import] files and made two declarations
         share one output name): [Some key] renames an
         overload member, [Some name] keeps a singleton, and
         [None] drops a prototype paired with its
         definition *)
      (* plain overload sets (unit 21 S1c1): set name -> member
         declarations with mangled member keys in [fname]; the
         members are also registered in [fn_sigs] under those
         keys, and the plain name itself is not in [fn_sigs] *)
  methods : (string * string, func_decl * self_kind) Hashtbl.t;
  const_tys : (string, ty) Hashtbl.t;
  inst_structs : (string, struct_decl) Hashtbl.t;
  inst_enums : (string, enum_decl) Hashtbl.t;
  derive_templates : (string, string list) Hashtbl.t;
      (* generic struct/enum name -> derived method names
         (["eq"]/["debug"]/["hash"]/["default"]/["Copy"],
         unit 21 S4d @derive marker impls); expanded per
         instantiation by [derive_instantiation] /
         [derive_enum_instantiation] *)
  inst_impls : impl_decl list ref;
  gen_impl_templates : (string, impl_decl list) Hashtbl.t;
      (* slabob R5-D: [impl<T> Wrap<T>] / [impl<T> Trait for
         Wrap<T>] templates keyed by generic type name;
         expanded per instantiation like derive templates *)
  pending_gen_impls :
    (string * ty * (string * ty) list * impl_decl) list ref;
      (* concrete generic-impl instantiations awaiting body
         rewrite (mangled name, self type, substitution,
         template), drained by [monomorphize] *)
  none_anns : (string * ty) list ref;
  gen_anns : (string * ty) list ref;
      (* slabob r8a: [let mut out = room(n)] return-only
         generic inference from later push/tail uses,
         scoped by [rewrite_block] like [none_anns] *)
      (* slabob R5-D: [let mut x = None] payload types
         inferred from later assignments in the block,
         scoped by [rewrite_block] *)
      (* synthesized derive impls for generic struct/enum
         instantiations, newest first *)
  inst_info : (string, string * ty list) Hashtbl.t;
  opt_enums : (string, enum_decl) Hashtbl.t;
  res_enums : (string, enum_decl) Hashtbl.t;
  inst_fns : (string, func_decl) Hashtbl.t;
  fn_queue : (string * ty list * Sla_error.span) Queue.t;
  fn_started : (string, unit) Hashtbl.t;
  struct_in_progress : (string, unit) Hashtbl.t;
  user_option : bool;
  user_result : bool;
  validate : bool;
  mutable cur_ret : ty;
  using_global : string list;
      (* top-level [using] module prefixes in declaration
         order (BI using static extension) *)
  using_scopes : string list ref;
  gmethods :
    (string * string, func_decl * self_kind * ty) Hashtbl.t;
      (* slabob R7-B generic method templates
         ([fn fail<T>(&self, x: T) -> T], lang.rt) keyed by
         (target, method); instantiated per call site with
         [T] bound from the arguments, like generic
         functions.  The template params exclude [self]. *)
  gmethod_queue :
    (string * string * func_decl * self_kind * ty
     * (string * ty) list)
    Queue.t;
  gmethod_started : (string * string, unit) Hashtbl.t;
  dyn_queue :
    (func_decl * (string * (ty list * ty)) list) Queue.t;
  vec_spec_queue : (string * func_decl * func_decl) Queue.t;
      (* bob --help speed: [&Vec<Prim>] argument against a
         [&[Prim]] parameter clones awaiting body rewrite
         (clone name, original decl, retyped clone decl);
         see [vec_spec_clone]. *)
      (* slabob R8-C [dyn Fn] (fn, env) pair helpers and
         per-signature invoke wrappers awaiting body
         rewrite, with the captured [dyn Fn] signatures
         in force.  A [dyn Fn] type position lowers to
         the pair struct [__SlaDynFn { __fn: u64,
         __env: u64 }]: coercion of a closure synthesizes
         a helper [__slabob_dyn_N(env, args...)] plus an
         environment struct holding the captures, a fn
         item coerces with env = null, and a call through
         the pair goes to the invoke wrapper, which the
         lowering emits as SA [call_indirect] over the
         vtable-loaded fn pointer (extern+cap boundary:
         the wrapper declares [fails unknown]).  This
         replaces the R7-B defunctionalization, which
         could not carry a [dyn Fn] value through a
         nested closure capture ([let clock = || clock
         (start)] in render.rt), storage, or a thread
         boundary. *)
  dyn_counter : int ref;
  cfs_counter : int ref;
      (* shardCD: unique suffix per range copy_from_slice
         rewrite, so sites in one function (or nested in a
         source expression) never share __cfs_* bindings *)
  dyn_subst : (string * (ty list * ty)) list ref;
      (* in-scope [dyn Fn] bindings (parameters, locals,
         helper captures): name -> signature.  A call of
         such a name rewrites to the invoke wrapper; the
         name as a value is the pair itself.  Block-scoped
         like [closure_env]; an ordinary closure literal
         binding of the same name shadows it. *)
  dyn_invoke_cache : (string, string) Hashtbl.t;
      (* signature mangle -> invoke wrapper name *)
  mutable cur_dyn_ret : (ty list * ty) option;
      (* [dyn Fn] return signature of the function being
         rewritten, for return-position coercion *)
  borrow_params : (string * bool) list ref;
      (* slabob r8c GHA fix: [&]/[&mut] parameters of the
         function being rewritten (name -> is_mut).  The
         body environment stores the pointee type only, so
         a [dyn Fn] capture of such a parameter would
         otherwise be modelled as an owned copy; the
         capture slot must hold the borrow word. *)
  closure_env : closure_scope ref;
      (* let-bound closure literals in scope, so passing
         [&g] to a [dyn Fn] parameter can defunctionalize
         and a [dyn Fn] closure capturing a plain closure
         can model the capture as an inner pair;
         [None] tombstones a shadowed name *)
  bt_templates : (string * string * string * func_decl) list;
      (* slabob P0-E builtin-target trait templates:
         (target shape, trait, method, template fn) from the
         [__slabob_bt_<shape>__<Trait>__<method>] free
         functions the lowering rewrite emits *)
      (* block-scoped [using] prefixes, innermost first;
         pushed by [Using_stmt], saved/restored at every
         [rewrite_block] boundary and reset per function *)
}

type env = (string * ty) list

let mangle_args name args =
  name ^ "__" ^ String.concat "_" (List.map ty_mangle args)

let opt_payload_of ctx = function
  | Enum_ty m when is_opt_enum_name m ->
      (match Hashtbl.find_opt ctx.inst_info m with
       | Some ("Option", [ p ]) -> Some p
       | _ -> None)
  | _ -> None

(* work-a 63/64: the Option/Result enum name is computed
   from the storage type (dyn Fn payloads store the
   [__SlaDynFn] pair), matching the lowering's pop/get
   construction over the storage element type; the
   recorded payload stays the source type so match
   binders keep the dyn signature.  Mirrors
   [dyn_storage_ty] below, which is defined later. *)
let rec dyn_mentions_closure_early = function
  | Closure_ty _ -> true
  | Vec_ty t | Slice_ty t | Box_ty t | Refcell_ty t
  | Ref_ty t | Mut_ref_ty t | Array_ty (t, _) | Iter_ty t
  | Future_ty t | Task_ty t | Rc_ty (_, t) ->
      dyn_mentions_closure_early t
  | Generic_ty (_, args) ->
      List.exists dyn_mentions_closure_early args
  | _ -> false

let dyn_storage_ty_early ty =
  if not (dyn_mentions_closure_early ty) then ty
  else
  let rec go = function
  | Closure_ty _ -> Struct_ty "__SlaDynFn"
  | Ref_ty (Closure_ty _) | Mut_ref_ty (Closure_ty _) ->
      Struct_ty "__SlaDynFn"
  (* rt2sa shardI: preserve [&mut] here (unlike the capture
     storage [dyn_storage_ty] below): this early form only
     computes Option/Result enum names, and the lowering
     names [Option<&mut Box<dyn Fn>>] (from [as_mut] on
     [Mutex<Option<Box<dyn FnMut>>]>, sqrequest
     register_close) with the [mutref] mangle over the
     storage payload.  Collapsing to [&] registered a
     [ref] enum the lowering never looks up. *)
  | Mut_ref_ty t -> Mut_ref_ty (go t)
  | Ref_ty t -> Ref_ty (go t)
  | Vec_ty t -> Vec_ty (go t)
  | Slice_ty t -> Slice_ty (go t)
  | Box_ty t -> Box_ty (go t)
  | Refcell_ty t -> Refcell_ty (go t)
  | Rc_ty (k, t) -> Rc_ty (k, go t)
  | Array_ty (t, n) -> Array_ty (go t, n)
  | Generic_ty (n, args) -> Generic_ty (n, List.map go args)
  | t -> t
  in
  go ty

(* rt2sla cluster26: [Option<T>.as_deref()] payload type:
   [Box<T>]/[Rc<T>]/[Arc<T>] -> [&T], [String] -> [&str]
   (both ride the ptr+len pair, [Prim Ptr]), [Vec<T>] ->
   [&[T]].  Anything else is returned unchanged and the
   lowering rejects it loudly. *)
let as_deref_payload_ty = function
  | Box_ty t | Rc_ty (_, t) -> Ref_ty t
  | Prim Sa_types.Ptr -> Prim Sa_types.Ptr
  | Vec_ty t -> Slice_ty t
  | Ref_ty t -> Ref_ty t
  | t -> t

(* shardF: a map's value type -- the explicit third
   component, or the legacy scalar ([i32], [i64] for the
   [_i64] key variants). *)
let coll_val_ty key valty =
  match !valty with
  | Some v -> v
  | None ->
      Prim
        (match !key with
         | Some k when coll_val_is_i64 k -> Sa_types.I64
         | _ -> Sa_types.I32)

(* shardAW: the key variant a concrete key type carries,
   and back (for binding a generic key variable in unify). *)
let rec coll_key_of_ty = function
  | Prim Sa_types.Ptr -> Some Str_key
  | Prim Sa_types.I32 -> Some I32_key
  | Prim (Sa_types.I64 | Sa_types.U64) -> Some I64_key
  | Generic_ty ("__SlaTuple", [ a; b ]) -> (
      (* shardBH: tuple/pair key type. *)
      match (coll_key_of_ty a, coll_key_of_ty b) with
      | Some ka, Some kb -> Some (Pair_key (ka, kb))
      | _ -> None)
  | Struct_ty name -> coll_key_of_pair_struct_name name
  | _ -> None

let ty_of_coll_key = coll_key_ty

let register_opt ctx payload =
  let m = opt_enum_name (dyn_storage_ty_early payload) in
  (* shardAE: the enum name keys on the storage payload,
     so [Option<Box<dyn Fn(&str)>>] and
     [Option<Box<dyn Fn()>>] share one enum
     ([Box<__SlaDynFn>] either way, identical layout)
     but carry different signatures.  First-registration
     wins made every later [Some(Box::new(|..|))] coerce
     against the first signature (ae03 arity error).
     Latest registration wins instead: [resolve_ty] of an
     [Option<..>] annotation re-registers its payload
     immediately before the construction/match that
     reads it back, so sequential uses see their own
     signature.  Truly interleaved live Options of
     different dyn signatures in one function still
     share the recorded payload -- a recorded limit,
     loud at the call arity check. *)
  let ed =
    { ename = m; etparams = [];
      evariants =
        [ { vname = "None"; vfields = []; vtuple = false;
            vdisc = None; vspan = Sla_error.dummy_span };
          { vname = "Some"; vfields = [ ("0", payload) ];
            vtuple = true; vdisc = None;
            vspan = Sla_error.dummy_span } ];
      espan = Sla_error.dummy_span }
  in
  (* A storage-form re-registration ([Box<__SlaDynFn>]
     from a pop/get construction) must not clobber a
     recorded source signature. *)
  let keep_existing =
    match Hashtbl.find_opt ctx.inst_info m with
    | Some ("Option", [ old ]) ->
        dyn_mentions_closure_early old
        && not (dyn_mentions_closure_early payload)
    | _ -> false
  in
  if not keep_existing then begin
    Hashtbl.replace ctx.opt_enums m ed;
    Hashtbl.replace ctx.inst_info m ("Option", [ payload ])
  end;
  m

(* slabob r8a: pair struct for iterator zip/enumerate
   element types, same generated name the async tuple
   rewrite uses. *)
let register_pair ctx a b =
  let m =
    "__SlaPair2_" ^ Sla_ast.ty_mangle a ^ "_"
    ^ Sla_ast.ty_mangle b
  in
  if
    not
      (Hashtbl.mem ctx.plain_structs m
       || Hashtbl.mem ctx.inst_structs m)
  then begin
    let sd =
      { sname = m; stparams = [];
        sfields = [ ("0", a); ("1", b) ]; sopaque = false; sunion = false;
        sspan = Sla_error.dummy_span }
    in
    Hashtbl.add ctx.inst_structs m sd;
    Hashtbl.replace ctx.plain_structs m sd
  end;
  m

(* shardBH: register the generated pair struct(s) a pair
   key's value type names, so [keys()]/iteration/derive key
   values have a layout even when the key type arrived only
   through a generic instantiation ([HashMap<K, V>] with
   [K := (String, String)]) and no written tuple type ever
   registered it.  Idempotent via [register_pair]. *)
let rec register_coll_key_struct ctx = function
  | Pair_key (a, b) ->
      register_coll_key_struct ctx a;
      register_coll_key_struct ctx b;
      ignore
        (register_pair ctx (ty_of_coll_key a) (ty_of_coll_key b))
  | _ -> ()

let register_tuple ctx tys =
  match tys with
  | [ a; b ] -> register_pair ctx a b
  | _ ->
      let m =
        Printf.sprintf "__SlaTuple%d_%s" (List.length tys)
          (String.concat "_" (List.map Sla_ast.ty_mangle tys))
      in
      if
        not
          (Hashtbl.mem ctx.plain_structs m
           || Hashtbl.mem ctx.inst_structs m)
      then begin
        let sd =
          { sname = m; stparams = [];
            sfields =
              List.mapi (fun i t -> (string_of_int i, t)) tys;
            sopaque = false; sunion = false; sspan = Sla_error.dummy_span }
        in
        Hashtbl.add ctx.inst_structs m sd;
        Hashtbl.replace ctx.plain_structs m sd
      end;
      m

(* slabob r9r: [Vec<[T; N]>] element container.  Declared
   container-of-array types already rewrite to the generated
   numeric-field struct ([__SlaArr3_u32]) in the async
   transform, but types mono itself creates -- a generic
   instantiation binding [T := [u32; 4]] ([filled(n, [0; 4])],
   bob csg.rt:2688 / render.rt:4704), a [vec![[..], [..]]]
   push hint, a [map]/[collect] element -- reached lowering
   as [Vec<[T; N]>] and hit the unit-8 loud.  Normalise every
   container element position the same way here, registering
   the struct decl when the async transform never saw the
   type.  A standalone [[T; N]] (variable, parameter, field,
   [&[T; N]] borrow) stays a fixed array; the two shapes share
   one layout (fields [0..N-1] at the element stride), so
   value/borrow conversions between them are fieldwise. *)
let register_arr ctx elem n =
  let m =
    Printf.sprintf "__SlaArr%d_%s" n (Sla_ast.ty_mangle elem)
  in
  if
    not
      (Hashtbl.mem ctx.plain_structs m
       || Hashtbl.mem ctx.inst_structs m)
  then begin
    let sd =
      { sname = m; stparams = [];
        sfields = List.init n (fun i -> (string_of_int i, elem));
        sopaque = false; sunion = false; sspan = Sla_error.dummy_span }
    in
    Hashtbl.add ctx.inst_structs m sd;
    Hashtbl.replace ctx.plain_structs m sd
  end;
  m

let is_arr_struct_name n =
  String.length n > 8 && String.sub n 0 8 = "__SlaArr"

let rec normalize_container_ty ctx ty =
  match ty with
  | Vec_ty t -> Vec_ty (container_elem_ty ctx t)
  | Slice_ty t -> Slice_ty (container_elem_ty ctx t)
  | Box_ty t -> Box_ty (container_elem_ty ctx t)
  | Refcell_ty t -> Refcell_ty (container_elem_ty ctx t)
  | Rc_ty (kind, t) -> Rc_ty (kind, container_elem_ty ctx t)
  | Future_ty t -> Future_ty (container_elem_ty ctx t)
  | Task_ty t -> Task_ty (container_elem_ty ctx t)
  | Iter_ty t -> Iter_ty (container_elem_ty ctx t)
  | Array_ty (t, n) -> Array_ty (normalize_container_ty ctx t, n)
  | Ref_ty t -> Ref_ty (normalize_container_ty ctx t)
  | Mut_ref_ty t -> Mut_ref_ty (normalize_container_ty ctx t)
  | Generic_ty (name, args) ->
      Generic_ty (name, List.map (container_elem_ty ctx) args)
  | Closure_ty (ps, r) ->
      Closure_ty
        ( List.map (normalize_container_ty ctx) ps,
          normalize_container_ty ctx r )
  | _ -> ty

and container_elem_ty ctx ty =
  match normalize_container_ty ctx ty with
  | Array_ty (elem, n) -> Struct_ty (register_arr ctx elem n)
  | Prim Sa_types.Void ->
      (* [Result<(), E>] / [Option<()>] payload: the unit
         value rides a dummy i64 slot (bob Result<(), Fail>
         family; a void field has no layout). *)
      Prim Sa_types.I64
  | t -> t

(* Slabob P0-D: primitive impl targets and primitive
   inherent methods.  [slabob_prim_of_name] accepts the
   canonical names plus the [usize]/[isize]/[int]/[float]/
   [bool] aliases (impl targets are normalised by the
   parser, associated calls like [usize::MAX] are not). *)
let slabob_prim_of_name = function
  | "i1" | "bool" -> Some Sa_types.I1
  | "i8" -> Some Sa_types.I8 | "i16" -> Some Sa_types.I16
  | "i32" -> Some Sa_types.I32
  | "i64" | "int" | "isize" -> Some Sa_types.I64
  | "u8" -> Some Sa_types.U8 | "u16" -> Some Sa_types.U16
  | "u32" | "char" -> Some Sa_types.U32
  | "u64" | "usize" -> Some Sa_types.U64
  | "f32" -> Some Sa_types.F32
  | "f64" | "float" -> Some Sa_types.F64
  | _ -> None

let slabob_is_integer_prim = function
  | Sa_types.I8 | Sa_types.I16 | Sa_types.I32 | Sa_types.I64
  | Sa_types.U8 | Sa_types.U16 | Sa_types.U32 | Sa_types.U64 ->
      true
  | _ -> false

let slabob_is_signed_prim = function
  | Sa_types.I8 | Sa_types.I16 | Sa_types.I32 | Sa_types.I64 ->
      true
  | _ -> false

let slabob_unsigned_counterpart = function
  | Sa_types.I8 -> Sa_types.U8 | Sa_types.I16 -> Sa_types.U16
  | Sa_types.I32 -> Sa_types.U32 | _ -> Sa_types.U64

(* Return type of a builtin primitive inherent method
   (checked/wrapping/saturating/overflowing arithmetic, unsigned_abs,
   abs/min/max/clamp/rotate, f64 abs/min/max/clamp and
   NaN/finite queries), or [None] when [mname] is not one.
   The lowering implements the same surface; a user impl
   method of the same name takes precedence in both. *)
let slabob_prim_method_ret ctx (t : Sa_types.prim_type) mname :
    ty option =
  (* shardAC + shardAB (epoch123 dedup): [clone] on a
     primitive is the identity (AC: qr interleave's
     [row[i].clone()] inside the filter_map desugar, without
     this arm map-result inference over the desugared
     accumulator fails; AB L3: [value.clone()] at [V = i64]
     in table_lookup).  AC gated this on rattle-compat, AB
     did not; the lowering arm is ungated, so mono is too
     -- one copy, same semantics in both modes. *)
  if mname = "clone" && t <> Sa_types.Void then Some (Prim t)
  else if
    mname = "as_ref" && t = Sa_types.Ptr
    && Sla_error.is_rattle_compat ()
  then
    (* shardAC: [String::as_ref] identity; without this
       arm [let k = k.as_ref()] in a generic [AsRef<str>]
       body infers i32 and poisons the nested generic
       instantiation (x25519 derive_public_key). *)
    Some (Prim Sa_types.Ptr)
  else if slabob_is_integer_prim t then
    match mname with
    | "checked_add" | "checked_sub" | "checked_mul"
    | "checked_div" | "checked_rem" | "checked_shl"
    | "checked_shr" | "checked_neg" | "checked_pow" ->
        Some (Enum_ty (register_opt ctx (Prim t)))
    | "checked_abs" when slabob_is_signed_prim t ->
        Some (Enum_ty (register_opt ctx (Prim t)))
    | ("checked_add_signed" | "checked_sub_signed")
      when not (slabob_is_signed_prim t) ->
        Some (Enum_ty (register_opt ctx (Prim t)))
    | ("checked_add_unsigned" | "checked_sub_unsigned")
      when slabob_is_signed_prim t ->
        Some (Enum_ty (register_opt ctx (Prim t)))
    | "wrapping_add" | "wrapping_sub" | "wrapping_mul"
    | "wrapping_div" | "wrapping_rem" | "wrapping_neg"
    | "wrapping_shl" | "wrapping_shr" | "wrapping_pow"
    | "saturating_add" | "saturating_sub" | "saturating_mul"
    | "saturating_div" | "saturating_rem" | "saturating_pow"
    | "min" | "max" | "clamp" | "rotate_left" | "rotate_right" ->
        Some (Prim t)
    | ("wrapping_abs" | "saturating_neg" | "saturating_abs")
      when slabob_is_signed_prim t -> Some (Prim t)
    | ( "wrapping_add_signed" | "wrapping_sub_signed"
      | "saturating_add_signed" | "saturating_sub_signed" )
      when not (slabob_is_signed_prim t) -> Some (Prim t)
    | ( "wrapping_add_unsigned" | "wrapping_sub_unsigned"
      | "saturating_add_unsigned" | "saturating_sub_unsigned" )
      when slabob_is_signed_prim t -> Some (Prim t)
    | "overflowing_add" | "overflowing_sub" | "overflowing_mul"
    | "overflowing_div" | "overflowing_rem" | "overflowing_shl"
    | "overflowing_shr" | "overflowing_neg" | "overflowing_pow" ->
        Some
          (Struct_ty (register_pair ctx (Prim t) (Prim Sa_types.I1)))
    | "overflowing_abs" when slabob_is_signed_prim t ->
        Some
          (Struct_ty (register_pair ctx (Prim t) (Prim Sa_types.I1)))
    | ("overflowing_add_signed" | "overflowing_sub_signed")
      when not (slabob_is_signed_prim t) ->
        Some
          (Struct_ty (register_pair ctx (Prim t) (Prim Sa_types.I1)))
    | ("overflowing_add_unsigned" | "overflowing_sub_unsigned")
      when slabob_is_signed_prim t ->
        Some
          (Struct_ty (register_pair ctx (Prim t) (Prim Sa_types.I1)))
    | "cmp" when Sla_error.is_rattle_compat () ->
        Some (Prim Sa_types.I64)
    | "unsigned_abs" when slabob_is_signed_prim t ->
        Some (Prim (slabob_unsigned_counterpart t))
    | "cast_unsigned" when slabob_is_signed_prim t ->
        Some (Prim (slabob_unsigned_counterpart t))
    | "cast_signed" when not (slabob_is_signed_prim t) ->
        Some
          (Prim
             (match t with
              | Sa_types.U8 -> Sa_types.I8
              | Sa_types.U16 -> Sa_types.I16
              | Sa_types.U32 -> Sa_types.I32
              | _ -> Sa_types.I64))
    | "abs" | "signum" when slabob_is_signed_prim t ->
        Some (Prim t)
    | "is_ascii_digit" | "is_ascii_alphabetic"
    | "is_ascii_alphanumeric" | "is_ascii_lowercase"
    | "is_ascii_uppercase" | "is_ascii_whitespace"
    | "is_ascii_hexdigit" | "is_ascii_control"
    | "is_ascii_graphic" | "is_ascii_punctuation"
    | "is_ascii"
    (* shardX char surface: Unicode properties, digit and
       case/escape iterators ride the integer (char = u32)
       receiver like the ASCII family above. *)
    | "is_alphabetic" | "is_alphanumeric" | "is_control"
    | "is_lowercase" | "is_uppercase" | "is_numeric"
    | "is_whitespace" | "is_digit" | "eq_ignore_ascii_case" ->
        Some (Prim Sa_types.I1)
    | "to_ascii_lowercase" | "to_ascii_uppercase" ->
        Some (Prim t)
    | "make_ascii_lowercase" | "make_ascii_uppercase" ->
        Some (Prim Sa_types.Void)
    | "to_digit" ->
        Some (Enum_ty (register_opt ctx (Prim Sa_types.U32)))
    | "to_lowercase" | "to_uppercase" | "escape_default"
    | "escape_debug" | "escape_unicode" ->
        Some (Iter_ty (Prim Sa_types.U32))
    | "len_utf8" | "len_utf16" -> Some (Prim Sa_types.U64)
    | "encode_utf8" -> Some (Prim Sa_types.Ptr)
    | "encode_utf16" -> Some (Slice_ty (Prim Sa_types.U16))
    | "to_le_bytes" | "to_be_bytes" ->
        Some
          (Array_ty
             (Prim Sa_types.U8, Sa_types.prim_type_bits t / 8))
    | _ -> None
  else if t = Sa_types.F64 then
    match mname with
    | "abs" | "min" | "max" | "clamp" -> Some (Prim t)
    | "is_nan" | "is_finite" | "is_infinite" ->
        Some (Prim Sa_types.I1)
    | _ -> None
  else None

(* Expected argument types of a builtin primitive method. *)
let slabob_prim_method_args (t : Sa_types.prim_type) mname :
    ty list option =
  match mname with
  | "checked_shl" | "checked_shr" | "wrapping_shl"
  | "wrapping_shr" | "overflowing_shl" | "overflowing_shr"
  | "checked_pow" | "wrapping_pow" | "saturating_pow"
  | "overflowing_pow" | "rotate_left" | "rotate_right" ->
      Some [ Prim Sa_types.U32 ]
  | "clamp" -> Some [ Prim t; Prim t ]
  | ( "checked_add_signed" | "checked_sub_signed"
    | "wrapping_add_signed" | "wrapping_sub_signed"
    | "saturating_add_signed" | "saturating_sub_signed"
    | "overflowing_add_signed" | "overflowing_sub_signed" )
    when not (slabob_is_signed_prim t) ->
      Some
        [ Prim
            (match t with
             | Sa_types.U8 -> Sa_types.I8
             | Sa_types.U16 -> Sa_types.I16
             | Sa_types.U32 -> Sa_types.I32
             | _ -> Sa_types.I64) ]
  | ( "checked_add_unsigned" | "checked_sub_unsigned"
    | "wrapping_add_unsigned" | "wrapping_sub_unsigned"
    | "saturating_add_unsigned" | "saturating_sub_unsigned"
    | "overflowing_add_unsigned" | "overflowing_sub_unsigned" )
    when slabob_is_signed_prim t ->
      Some [ Prim (slabob_unsigned_counterpart t) ]
  | "wrapping_neg" | "checked_neg" | "saturating_neg"
  | "overflowing_neg" | "checked_abs" | "wrapping_abs"
  | "saturating_abs" | "overflowing_abs" | "unsigned_abs"
  | "abs" | "signum"
  | "is_ascii_digit" | "is_ascii_alphabetic"
  | "is_ascii_alphanumeric" | "is_ascii_lowercase"
  | "is_ascii_uppercase" | "is_ascii_whitespace"
  | "is_ascii_hexdigit" | "is_ascii_control"
  | "is_ascii_graphic" | "is_ascii_punctuation" | "is_ascii"
  | "is_alphabetic" | "is_alphanumeric" | "is_control"
  | "is_lowercase" | "is_uppercase" | "is_numeric"
  | "is_whitespace"
  | "to_ascii_lowercase" | "to_ascii_uppercase"
  | "make_ascii_lowercase" | "make_ascii_uppercase"
  | "to_lowercase" | "to_uppercase" | "escape_default"
  | "escape_debug" | "escape_unicode" | "len_utf8" | "len_utf16"
  | "to_le_bytes" | "to_be_bytes"
  | "cast_unsigned" | "cast_signed"
  | "is_nan" | "is_finite" | "is_infinite" | "clone" -> Some []
  | "to_digit" | "is_digit" -> Some [ Prim Sa_types.U32 ]
  | "eq_ignore_ascii_case" -> Some [ Ref_ty (Prim t) ]
  | "encode_utf8" -> Some [ Mut_ref_ty (Slice_ty (Prim Sa_types.U8)) ]
  | "encode_utf16" ->
      Some [ Mut_ref_ty (Slice_ty (Prim Sa_types.U16)) ]
  | "checked_add" | "checked_sub" | "checked_mul"
  | "checked_div" | "checked_rem" | "wrapping_add"
  | "wrapping_sub" | "wrapping_mul" | "wrapping_div"
  | "wrapping_rem" | "saturating_add" | "saturating_sub"
  | "saturating_mul" | "saturating_div" | "saturating_rem"
  | "overflowing_add" | "overflowing_sub" | "overflowing_mul"
  | "overflowing_div" | "overflowing_rem" | "min" | "max" ->
      Some [ Prim t ]
  | "cmp" when Sla_error.is_rattle_compat () ->
      Some [ Ref_ty (Prim t) ]
  | _ -> None

(* User method on a primitive receiver: exact inherent name,
   or the unique trait-renamed [__bt_dyn_<Trait>_<mname>]
   (the async rename normally already resolved the call to
   the renamed form; this covers self calls and any path
   where it did not).  Ambiguity returns [None] here and is
   loud in the lowering. *)
let slabob_user_method ctx tname mname =
  match Hashtbl.find_opt ctx.methods (tname, mname) with
  | Some _ as hit -> hit
  | None ->
      let cands =
        Hashtbl.fold
          (fun (tt, fname) v acc ->
             if
               tt = tname
               && String.length fname > String.length mname + 9
               && String.sub fname 0 9 = "__bt_dyn_"
               && String.sub fname
                    (String.length fname - String.length mname - 1)
                    (String.length mname + 1)
                  = "_" ^ mname
             then v :: acc
             else acc)
          ctx.methods []
      in
      (match cands with [ v ] -> Some v | _ -> None)

let slabob_prim_user_method ctx (t : Sa_types.prim_type) mname =
  match slabob_user_method ctx (Sa_types.prim_type_name t) mname with
  | Some _ as hit -> hit
  | None ->
      let aliases =
        match t with
        | Sa_types.U64 -> [ "usize" ]
        | Sa_types.I64 -> [ "isize"; "int" ]
        | Sa_types.F64 -> [ "float" ]
        | Sa_types.I1 -> [ "bool" ]
        | _ -> []
      in
      List.fold_left
        (fun acc alias ->
           match acc with
           | Some _ -> acc
           | None -> slabob_user_method ctx alias mname)
        None aliases

let res_payloads_of ctx = function
  | Enum_ty m when is_res_enum_name m ->
      (match Hashtbl.find_opt ctx.inst_info m with
       | Some ("Result", [ t; e ]) -> Some (t, e)
       | _ -> None)
  | _ -> None

let register_res ctx ok_ty err_ty =
  let m =
    res_enum_name (dyn_storage_ty_early ok_ty)
      (dyn_storage_ty_early err_ty)
  in
  (* shardAE: latest-wins like [register_opt] -- the
     name keys on storage, dyn signatures differ. *)
  let keep_existing =
    match Hashtbl.find_opt ctx.inst_info m with
    | Some ("Result", [ old_ok; old_err ]) ->
        (dyn_mentions_closure_early old_ok
         || dyn_mentions_closure_early old_err)
        && not
             (dyn_mentions_closure_early ok_ty
              || dyn_mentions_closure_early err_ty)
    | _ -> false
  in
  if not keep_existing then begin
    let ed =
      { ename = m; etparams = [];
        evariants =
          [ { vname = "Ok"; vfields = [ ("0", ok_ty) ];
              vtuple = true; vdisc = None;
              vspan = Sla_error.dummy_span };
            { vname = "Err"; vfields = [ ("0", err_ty) ];
              vtuple = true; vdisc = None;
              vspan = Sla_error.dummy_span } ];
        espan = Sla_error.dummy_span }
    in
    Hashtbl.replace ctx.res_enums m ed;
    Hashtbl.replace ctx.inst_info m ("Result", [ ok_ty; err_ty ])
  end;
  m

(* ---- @derive on generic structs/enums (unit 21 S4d) ----

   The parser emits a marker [impl] whose methods are named
   [__derive_eq]/[__derive_debug]/[__derive_hash]/
   [__derive_default]/[__derive_copy]; [make_ctx] registers
   the template in [derive_templates] before any
   instantiation can happen, and [instantiate_struct] /
   [instantiate_enum] expand it here over the concrete
   field/payload types through [Sla_derive] (a [T] field
   compares/formats differently per instantiation, so
   parse-time synthesis cannot; [Copy] likewise validates
   per instantiation and emits no method).  A concrete
   field outside the subset is a loud error naming the
   instantiation and field.  An instantiation still
   mentioning a type variable (only reachable from the
   validation pass over templates) registers method
   signatures only and emits no impl. *)
let derive_marker_method = function
  | "__derive_eq" -> Some "eq"
  | "__derive_debug" -> Some "debug"
  | "__derive_hash" -> Some "hash"
  | "__derive_default" -> Some "default"
  | "__derive_copy" -> Some "Copy"
  | "__derive_partialord" -> Some "PartialOrd"
  | _ -> None

let rec ty_mentions_ty_var = function
  | Ty_var _ -> true
  | Array_ty (t, _) | Vec_ty t | Iter_ty t | Slice_ty t | Ref_ty t | Mut_ref_ty t
  | Box_ty t | Refcell_ty t | Future_ty t | Task_ty t | Rc_ty (_, t) ->
      ty_mentions_ty_var t
  | Closure_ty (ps, r) ->
      List.exists ty_mentions_ty_var ps || ty_mentions_ty_var r
  | Generic_ty (_, args) -> List.exists ty_mentions_ty_var args
  | Map_ty (_, _, valty) -> (
      match !valty with
      | Some v -> ty_mentions_ty_var v
      | None -> false)
  | Prim _ | Raw_ptr | Struct_ty _ | Enum_ty _ | Set_ty _ -> false

let derive_ctx ctx : Sla_derive.ctx =
  { copy_field_ok =
      (fun ty ->
         (* slabob R5-D: recursive layout check over the
            concrete struct/enum fields (owning containers
            reject); unknown/opaque names reject. *)
         let visiting = Hashtbl.create 8 in
         let rec go ty =
           match ty with
           | Prim (Sa_types.Void | Sa_types.Blob_handle
                  | Sa_types.V128 | Sa_types.Ptr) -> false
           | Prim _ | Raw_ptr | Ty_var _ -> true
           | Array_ty (elem, _) | Slice_ty elem -> go elem
           | Struct_ty name ->
               if Hashtbl.mem visiting name then true
               else begin
                 Hashtbl.replace visiting name ();
                 let fields =
                   match Hashtbl.find_opt ctx.plain_structs name with
                   | Some sd -> Some sd.sfields
                   | None -> (
                       match
                         Hashtbl.find_opt ctx.inst_structs name
                       with
                       | Some sd -> Some sd.sfields
                       | None -> None)
                 in
                 match fields with
                 | Some fields ->
                     List.for_all (fun (_, t) -> go t) fields
                 | None -> false
               end
           | Enum_ty name -> (
               match opt_payload_of ctx ty with
               | Some payload -> go payload
               | None -> (
                   match res_payloads_of ctx ty with
                   | Some (t, e) -> go t && go e
                   | None ->
                       if Hashtbl.mem visiting name then true
                       else begin
                         Hashtbl.replace visiting name ();
                         let variants =
                           match
                             Hashtbl.find_opt ctx.plain_enums name
                           with
                           | Some ed -> Some ed.evariants
                           | None -> (
                               match
                                 Hashtbl.find_opt ctx.inst_enums
                                   name
                               with
                               | Some ed -> Some ed.evariants
                               | None -> None)
                         in
                         match variants with
                         | Some variants ->
                             List.for_all
                               (fun (v : enum_variant) ->
                                  List.for_all
                                    (fun (_, t) -> go t)
                                    v.vfields)
                               variants
                         | None -> false
                       end))
           | Generic_ty (_, args) -> List.for_all go args
           | _ -> false
         in
         go ty);
    opt_payload =
      (function
       | Enum_ty m -> (
           match Hashtbl.find_opt ctx.inst_info m with
           | Some ("Option", [ p ]) -> Some p
           | _ -> None)
       | _ -> None);
    res_payloads =
      (function
       | Enum_ty m -> (
           match Hashtbl.find_opt ctx.inst_info m with
           | Some ("Result", [ t; e ]) -> Some (t, e)
           | _ -> None)
       | _ -> None);
    opt_ty = (fun t -> Enum_ty (opt_enum_name t));
    res_ty = (fun t e -> Enum_ty (res_enum_name t e));
    some_pat =
      (fun t b -> PEnum (opt_enum_name t, "Some", [ b ]));
    none_pat = (fun t -> PEnum (opt_enum_name t, "None", []));
    ok_pat =
      (fun t e b -> PEnum (res_enum_name t e, "Ok", [ b ]));
    err_pat =
      (fun t e b -> PEnum (res_enum_name t e, "Err", [ b ]));
    some_ctor =
      (fun t e -> Enum_lit (opt_enum_name t, "Some", [ ("0", e) ]));
    none_ctor = (fun t -> Enum_lit (opt_enum_name t, "None", []));
    ok_ctor =
      (fun t e v -> Enum_lit (res_enum_name t e, "Ok", [ ("0", v) ]));
    err_ctor =
      (fun t e v -> Enum_lit (res_enum_name t e, "Err", [ ("0", v) ]));
    tuple_fields =
      (function
       | Generic_ty ("__SlaTuple", tys) ->
           Some
             (List.mapi (fun i t -> (string_of_int i, t)) tys)
       | Struct_ty name
         when (String.length name > 11
               && String.sub name 0 11 = "__SlaPair2_")
              || (String.length name > 10
                  && String.sub name 0 10 = "__SlaTuple") -> (
           match Hashtbl.find_opt ctx.plain_structs name with
           | Some sd -> Some sd.sfields
           | None -> (
               match Hashtbl.find_opt ctx.inst_structs name with
               | Some sd -> Some sd.sfields
               | None -> None))
       | _ -> None) }

let derive_instantiation ctx span name mangled fields =
  match Hashtbl.find_opt ctx.derive_templates name with
  | None -> ()
  | Some derives ->
      let concrete =
        not
          (List.exists
             (fun (_, fty) -> ty_mentions_ty_var fty)
             fields)
      in
      let names =
        List.map
          (function
           | "eq" -> "PartialEq"
           | "debug" -> "Debug"
           | "hash" -> "Hash"
           | "default" -> "Default"
           | other -> other)
          derives
      in
      if concrete then
        List.iter
          (fun derive ->
             List.iter
               (fun (fname, fty) ->
                  if
                    not
                      (Sla_derive.supported (derive_ctx ctx) derive
                         fty)
                  then
                    err span
                      (Printf.sprintf
                         "@derive(%s) on generic struct '%s': \
                          field '%s' of instantiation '%s' has a \
                          type outside the sla unit 21 S4d \
                          derive subset %s"
                         derive name fname mangled
                         Sla_derive.subset_note))
               fields)
          names;
      let methods =
        Sla_derive.synthesize_struct (derive_ctx ctx) span
          ~validate:false ~display:name ~self_name:mangled
          ~self_ty:(Struct_ty mangled) ~fields names
      in
      List.iter
        (fun ((m : func_decl), has_self) ->
           let full =
             { m with
               params =
                 with_self_param has_self (Struct_ty mangled) m.params }
           in
           Hashtbl.replace ctx.methods (mangled, m.fname)
             (full, has_self))
        methods;
      if concrete && methods <> [] then
        ctx.inst_impls :=
          { itype = mangled; itype_args = []; imethods = methods; ispan = span }
          :: !(ctx.inst_impls)

let derive_enum_instantiation ctx span name mangled variants =
  match Hashtbl.find_opt ctx.derive_templates name with
  | None -> ()
  | Some derives ->
      let concrete =
        not
          (List.exists
             (fun (v : enum_variant) ->
                List.exists
                  (fun (_, fty) -> ty_mentions_ty_var fty)
                  v.vfields)
             variants)
      in
      let names =
        List.map
          (function
           | "eq" -> "PartialEq"
           | "debug" -> "Debug"
           | "hash" -> "Hash"
           | "default" -> "Default"
           | other -> other)
          derives
      in
      if concrete then
        List.iter
          (fun derive ->
             List.iter
               (fun (v : enum_variant) ->
                  List.iter
                    (fun (fname, fty) ->
                       if
                         not
                           (Sla_derive.supported (derive_ctx ctx)
                              derive fty)
                       then
                         err span
                           (Printf.sprintf
                              "@derive(%s) on generic enum '%s': \
                               field '%s' of variant '%s' of \
                               instantiation '%s' has a type \
                               outside the sla unit 21 S4d \
                               derive subset %s"
                              derive name fname v.vname mangled
                              Sla_derive.subset_note))
                    v.vfields)
               variants)
          names;
      let template =
        { ename = name; etparams = []; evariants = variants;
          espan = span }
      in
      let methods =
        Sla_derive.synthesize_enum (derive_ctx ctx) ~validate:false
          ~display:name ~self_name:mangled
          ~self_ty:(Enum_ty mangled) template names
      in
      List.iter
        (fun ((m : func_decl), has_self) ->
           let full =
             { m with
               params =
                 with_self_param has_self (Enum_ty mangled) m.params }
           in
           Hashtbl.replace ctx.methods (mangled, m.fname)
             (full, has_self))
        methods;
      if concrete && methods <> [] then
        ctx.inst_impls :=
          { itype = mangled; itype_args = []; imethods = methods; ispan = span }
          :: !(ctx.inst_impls)

let closure_sig_of_ty = function
  | Closure_ty (ps, r)
  | Ref_ty (Closure_ty (ps, r))
  | Mut_ref_ty (Closure_ty (ps, r)) ->
      Some (ps, r)
  | _ -> None

(* gapfix-c: [Box<dyn Fn(..) -> ..>] carries the same
   signature one container deep.  Its storage type is
   [Box<__SlaDynFn>] (the pair rides inline in the heap
   block, [dyn_storage_ty] already maps it), construction
   coerces the [Box::new] argument to the pair, a call
   through the binding dispatches on [*f], and forwarding
   it where a plain [dyn Fn] is expected dereferences the
   box.  The environment home stays owned by the coercion
   site's frame, exactly like an unboxed pair; the box
   drop frees the block holding the pair words. *)
(* shardAE: [Arc<dyn Fn>] / [Rc<dyn Fn>] are the same
   holder shape one container deep (census ococrt src:
   Arc 783, Box 593, Rc 118 of 2026 dyn Fn sites): the
   pair rides in the refcounted payload
   ([Rc_ty (kind, __SlaDynFn)] via [dyn_storage_ty]),
   construction coerces the [Arc::new]/[Rc::new]
   argument to the pair, a call through the binding
   dispatches on [*f], and forwarding dereferences the
   handle.  [Weak<dyn Fn>] stays out (0 census sites;
   upgrade-then-call is a different surface). *)
let boxed_dyn_sig_of_ty = function
  | Box_ty t -> closure_sig_of_ty t
  | Rc_ty ((Rc | Arc), t) -> closure_sig_of_ty t
  | _ -> None

let is_dyn_template (f : func_decl) =
  f.ftparams = []
  && (List.exists
        (fun (p : param) -> closure_sig_of_ty p.pty <> None)
        f.params
      || closure_sig_of_ty f.ret_ty <> None)

(* slabob R8-C: the [dyn Fn] (fn, env) pair handle.  One
   struct for every signature; the signature lives in the
   mono side tables ([dyn_subst], invoke wrappers), the
   SA value is two words: vtable pointer (fn at +0 of the
   vtable) and environment pointer (null for a fn item). *)
let dyn_pair_ty = Struct_ty "__SlaDynFn"

let register_dyn_pair ctx span =
  if not (Hashtbl.mem ctx.inst_structs "__SlaDynFn") then
    Hashtbl.replace ctx.inst_structs "__SlaDynFn"
      { sname = "__SlaDynFn"; stparams = [];
        sfields =
          [ ("__fn", Prim Sa_types.U64);
            ("__env", Prim Sa_types.U64) ];
        sopaque = false; sunion = false; sspan = span }

(* Storage type of a captured value inside an environment
   struct (or a [dyn Fn] struct/enum field): a closure
   type becomes the pair, [&mut T] becomes [&T] (the
   pointer word is identical; exclusivity of the capture
   slot is the recorded downgrade, warned at the
   coercion site -- the &mut return freeze is untouched,
   no &mut value is returned). *)
let rec dyn_storage_ty = function
  | Closure_ty _ -> dyn_pair_ty
  | Ref_ty (Closure_ty _) | Mut_ref_ty (Closure_ty _) ->
      dyn_pair_ty
  | Mut_ref_ty t -> Ref_ty (dyn_storage_ty t)
  | Ref_ty t -> Ref_ty (dyn_storage_ty t)
  | Vec_ty t -> Vec_ty (dyn_storage_ty t)
  | Slice_ty t -> Slice_ty (dyn_storage_ty t)
  | Box_ty t -> Box_ty (dyn_storage_ty t)
  | Refcell_ty t -> Refcell_ty (dyn_storage_ty t)
  | Rc_ty (k, t) -> Rc_ty (k, dyn_storage_ty t)
  | Array_ty (t, n) -> Array_ty (dyn_storage_ty t, n)
  | Generic_ty (n, args) ->
      Generic_ty (n, List.map dyn_storage_ty args)
  | t -> t

let dyn_sig_is_placeholder (_, ret) =
  ret = Ty_var "__dyn_ret"

(* Emitted struct/enum declarations store [dyn Fn] fields
   as the pair; mono keeps the closure signature in its
   own tables so coercion/call sites still see it. *)
let rec dyn_ty_mentions_closure = function
  | Closure_ty _ -> true
  | Vec_ty t | Slice_ty t | Box_ty t | Refcell_ty t
  | Ref_ty t | Mut_ref_ty t | Rc_ty (_, t)
  | Array_ty (t, _) | Iter_ty t | Future_ty t | Task_ty t ->
      dyn_ty_mentions_closure t
  | Generic_ty (_, args) ->
      List.exists dyn_ty_mentions_closure args
  | _ -> false

let dyn_storage_struct ctx (sd : struct_decl) =
  if
    List.exists
      (fun (_, t) -> dyn_ty_mentions_closure t)
      sd.sfields
  then begin
    register_dyn_pair ctx sd.sspan;
    { sd with
      sfields =
        List.map
          (fun (n, t) -> (n, dyn_storage_ty t))
          sd.sfields }
  end else sd

let dyn_storage_enum ctx (ed : enum_decl) =
  if
    List.exists
      (fun (v : enum_variant) ->
         List.exists
           (fun (_, t) -> dyn_ty_mentions_closure t)
           v.vfields)
      ed.evariants
  then begin
    register_dyn_pair ctx ed.espan;
    { ed with
      evariants =
        List.map
          (fun (v : enum_variant) ->
             { v with
               vfields =
                 List.map
                   (fun (n, t) -> (n, dyn_storage_ty t))
                   v.vfields })
          ed.evariants }
  end else ed

let ty_var_names ty =
  let rec go acc = function
    | Ty_var n -> if List.mem n acc then acc else n :: acc
    | Generic_ty (_, args) -> List.fold_left go acc args
    | Vec_ty t | Slice_ty t | Ref_ty t | Mut_ref_ty t
    | Box_ty t | Refcell_ty t | Future_ty t | Task_ty t
    | Iter_ty t ->
        go acc t
    | Rc_ty (_, t) -> go acc t
    | Array_ty (t, _) -> go acc t
    | Closure_ty (ps, r) -> List.fold_left go (go acc r) ps
    | Map_ty (_, _, valty) -> (
        match !valty with Some v -> go acc v | None -> acc)
    | Prim _ | Raw_ptr | Struct_ty _ | Enum_ty _ | Set_ty _ -> acc
  in
  go [] ty

(* The type parameters a method actually mentions in its
   signature; an [impl<T>] parameter the method never uses
   does not make it a generic method. *)
let gmethod_tparams (f : func_decl) =
  let mentioned =
    List.fold_left
      (fun acc (p : param) -> ty_var_names p.pty @ acc)
      (ty_var_names f.ret_ty) f.params
  in
  List.filter (fun tp -> List.mem tp mentioned) f.ftparams


(* Slabob r8a: a type alias expands only when its
   right-hand side fully resolves to declared types;
   otherwise the historic opaque-name reading stands and
   the downgrade is warned once per alias (file:line). *)
let alias_rhs_resolvable ctx (ad : alias_decl) : bool =
  let rec go tparams seen = function
    | Prim _ | Raw_ptr | Map_ty _ | Set_ty _ -> true
    | Ty_var n -> List.mem n tparams
    | Struct_ty n | Enum_ty n ->
        simd_lane_ty n <> None
        || Hashtbl.mem ctx.plain_struct_names n
        || Hashtbl.mem ctx.plain_enum_names n
        || Hashtbl.mem ctx.plain_structs n
        || Hashtbl.mem ctx.plain_enums n
        || Hashtbl.mem ctx.gstructs n
        || Hashtbl.mem ctx.genums n
        || Hashtbl.mem ctx.opaque_structs n
        || (match Hashtbl.find_opt ctx.aliases n with
            | Some ad' when not (List.mem n seen) ->
                go ad'.atparams (n :: seen) ad'.arhs
            | _ -> false)
    | Generic_ty (n, args) ->
        (List.mem n [ "Option"; "Result"; "__SlaTuple"; "Mutex"; "Chan" ]
         || Hashtbl.mem ctx.gstructs n
         || Hashtbl.mem ctx.genums n
         || (match Hashtbl.find_opt ctx.aliases n with
             | Some ad' when not (List.mem n seen) ->
                 go ad'.atparams (n :: seen) ad'.arhs
             | _ -> false))
        && List.for_all (go tparams seen) args
    | Vec_ty t | Iter_ty t | Slice_ty t | Ref_ty t
    | Mut_ref_ty t | Box_ty t | Refcell_ty t | Future_ty t
    | Task_ty t | Rc_ty (_, t) | Array_ty (t, _) ->
        go tparams seen t
    | Closure_ty (ps, r) ->
        List.for_all (go tparams seen) ps && go tparams seen r
  in
  go ad.atparams [ ad.aname ] ad.arhs

let rec resolve_ty ctx subst span ty =
  let expand_alias name args fallback =
    match Hashtbl.find_opt ctx.aliases name with
    | None -> None
    | Some ad ->
        if alias_rhs_resolvable ctx ad then begin
          if !(ctx.alias_depth) > 32 then
            err span
              (Printf.sprintf
                 "type alias '%s' expands recursively" name);
          let args' = List.map (resolve_ty ctx subst span) args in
          let subst' =
            if List.length args' = List.length ad.atparams then
              List.combine ad.atparams args' @ subst
            else if args' = [] then subst
            else
              err span
                (Printf.sprintf
                   "type alias '%s' takes %d type argument(s), \
                    got %d"
                   name (List.length ad.atparams)
                   (List.length args'))
          in
          incr ctx.alias_depth;
          let r =
            try resolve_ty ctx subst' span ad.arhs
            with e ->
              decr ctx.alias_depth;
              raise e
          in
          decr ctx.alias_depth;
          Some r
        end else begin
          if not (Hashtbl.mem ctx.alias_warned name) then begin
            Hashtbl.replace ctx.alias_warned name ();
            Sla_error.warn ad.aspan
              (Printf.sprintf
                 "type alias '%s' right-hand side does not \
                  fully resolve; kept as an opaque type name \
                  (downgrade)"
                 name)
          end;
          Some fallback
        end
  in
  match ty with
  | Ty_var n ->
      (match List.assoc_opt n subst with
       | Some t -> t
       | None ->
           if n = "__dyn_ret" then Ty_var n
           else if ctx.validate then Ty_var n
           else if n = "Self" || String.contains n ':' then
             err span
               (Printf.sprintf
                  "associated type '%s' is not resolved in the \
                   slabob subset (Self/Self::Assoc resolve only \
                   inside a trait impl; a generic T::Assoc \
                   projection is not modelled yet)"
                  n)
           else
             err span
               (Printf.sprintf
                  "type variable '%s' is not bound in this scope \
                   in sla unit 13"
                  n))
  | Generic_ty ("Result", args) ->
      (match args with
       | [ t; e ] ->
           let ok_ty = container_elem_ty ctx (resolve_ty ctx subst span t) in
           let err_ty = container_elem_ty ctx (resolve_ty ctx subst span e) in
           if ctx.user_result then
             Struct_ty
               (instantiate_struct ctx span "Result" [ ok_ty; err_ty ])
           else Enum_ty (register_res ctx ok_ty err_ty)
       | _ ->
           err span
             (Printf.sprintf
                "Result takes exactly two type arguments, got %d"
                (List.length args)))
  | Generic_ty ("Option", args) ->
      (match args with
       | [ t ] ->
           let payload = container_elem_ty ctx (resolve_ty ctx subst span t) in
           if ctx.user_option then
             Struct_ty (instantiate_struct ctx span "Option" [ payload ])
           else Enum_ty (register_opt ctx payload)
       | _ ->
           err span
             (Printf.sprintf
                "Option takes exactly one type argument, got %d"
                (List.length args)))
  | Generic_ty
      ( (("HashMap" | "BTreeMap" | "HashSet" | "BTreeSet") as name),
        args )
    when Sla_error.is_rattle_compat ()
         && not (Hashtbl.mem ctx.gstructs name)
         && not (Hashtbl.mem ctx.plain_structs name)
         && not (Hashtbl.mem ctx.plain_enums name) ->
      (* shardAD (L6): a qualified collection type
         ([std::collections::HashMap<String, Json>]) reaches
         mono as [Generic_ty] (the parser's builtin-collection
         arm only matches the bare name); normalise it to the
         same [Map_ty]/[Set_ty] the bare spelling produces,
         legacy scalar values included. *)
      let is_map = name = "HashMap" || name = "BTreeMap" in
      let coll_kind =
        if name = "BTreeMap" || name = "BTreeSet" then Btree
        else Hash
      in
      let key_of k =
        match resolve_ty ctx subst span k with
        | Ty_var _ ->
            (* shardAW: generic key not yet substituted
               (template validation); unresolved until the
               instantiated body's first key use. *)
            None
        | kty -> (
            match coll_key_of_ty kty with
            | Some key ->
                if coll_kind = Btree && key <> Str_key then
                  err span
                    (Printf.sprintf
                       "%s with integer or tuple keys is not \
                        in the sla subset"
                       name);
                register_coll_key_struct ctx key;
                Some key
            | None ->
                err span
                  (Printf.sprintf
                     "%s keys must be str or i32 or i64 or a tuple \
                      of those in the sla subset"
                     name))
      in
      (match (is_map, args) with
       | true, [ k; v ]
         when (match resolve_ty ctx subst span k with
               | Ty_var _ -> true
               | _ -> false) ->
           (* shardAY: template-validation pass over
              [HashMap<K, V>]: the key is still a type
              variable, so the generic application stands
              until an instantiation resolves it. *)
           Generic_ty
             ( name,
               [ resolve_ty ctx subst span k;
                 resolve_ty ctx subst span v ] )
       | false, [ k ]
         when (match resolve_ty ctx subst span k with
               | Ty_var _ -> true
               | _ -> false) ->
           Generic_ty (name, [ resolve_ty ctx subst span k ])
       | true, [ k; v ] ->
           let key = key_of k in
           let (key, valty) =
             match v with
             | Prim Sa_types.I32 -> (key, None)
             | Prim Sa_types.I64 -> (
                 match key with
                 | Some Str_key -> (Some Str_key_i64, None)
                 | Some I32_key -> (Some I32_key_i64, None)
                 | k -> (k, Some (Prim Sa_types.I64)))
             | _ ->
                 ( key,
                   Some
                     (container_elem_ty ctx
                        (resolve_ty ctx subst span v)) )
           in
           Map_ty (coll_kind, ref key, ref valty)
       | false, [ k ] ->
           Set_ty (coll_kind, ref (key_of k))
       | _ ->
           err span
             (Printf.sprintf
                "%s takes %s type argument(s), got %d" name
                (if is_map then "two" else "one")
                (List.length args)))
  | Generic_ty ("__SlaTuple", args) ->
      (* shardAB (L3): a tuple type mentioning a type
         variable stays generic through the async transform
         (materialising [__SlaPair2_i64_V] there would lose
         [V]); resolve the elements under [subst] and
         register the concrete numeric-field struct, the
         same name the async transform gives a concrete
         tuple, so both spellings share one layout. *)
      Struct_ty
        (register_tuple ctx
           (List.map
              (fun a ->
                 container_elem_ty ctx (resolve_ty ctx subst span a))
              args))
  | Generic_ty (name, args) -> (
      match expand_alias name args ty with
      | Some t -> t
      | None ->
      if Hashtbl.mem ctx.opaque_structs name then
        err span
          (Printf.sprintf
             "opaque struct '%s' cannot be used by value \
              (face8: its layout is external; pass a *%s / ptr \
              handle instead)"
             name name)
      else if Hashtbl.mem ctx.gstructs name then begin
        let args' = List.map (fun a -> container_elem_ty ctx (resolve_ty ctx subst span a)) args in
        Struct_ty (instantiate_struct ctx span name args')
      end else if Hashtbl.mem ctx.genums name then begin
        let args' = List.map (fun a -> container_elem_ty ctx (resolve_ty ctx subst span a)) args in
        Enum_ty (instantiate_enum ctx span name args')
      end else if
        args = []
        && (Hashtbl.mem ctx.plain_structs name
            || Hashtbl.mem ctx.plain_struct_names name)
      then
        (* slabob r7 merge: lifetime-only application
           [Place<'a>] (lifetime arguments dropped by the
           parser, leaving an empty argument list) is the
           plain struct type; the lifetime itself was
           warned about at parse time. *)
        Struct_ty name
      else if
        args = []
        && (Hashtbl.mem ctx.plain_enums name
            || Hashtbl.mem ctx.plain_enum_names name)
      then Enum_ty name
      else if
        Hashtbl.mem ctx.plain_structs name
        || Hashtbl.mem ctx.plain_enums name
        || Hashtbl.mem ctx.plain_struct_names name
        || Hashtbl.mem ctx.plain_enum_names name
      then
        err span
          (Printf.sprintf
             "type '%s' is not generic in sla unit 13 (it takes \
              no type arguments)"
             name)
      else
        err span
          (Printf.sprintf
             "generic type '%s' is not declared in this program \
              in sla unit 13"
             name))
  | Struct_ty
      ( "TryFromSliceError" | "std::array::TryFromSliceError"
      | "core::array::TryFromSliceError" ) ->
      Struct_ty "__SlaTryFromSliceError"
  | Struct_ty
      ( "TryFromIntError" | "std::num::TryFromIntError"
      | "core::num::TryFromIntError" ) ->
      Struct_ty "__SlaTryFromIntError"
  | Struct_ty ("Infallible" | "std::convert::Infallible"
              | "core::convert::Infallible") ->
      Struct_ty "__SlaInfallible"
  | Struct_ty name -> (
      match expand_alias name [] ty with
      | Some t -> t
      | None ->
      if Hashtbl.mem ctx.opaque_structs name then
        err span
          (Printf.sprintf
             "opaque struct '%s' cannot be used by value \
              (face8: its layout is external; pass a *%s / ptr \
              handle instead)"
             name name)
      else if Hashtbl.mem ctx.gstructs name then
        err span
          (Printf.sprintf
             "generic struct '%s' needs type arguments in sla \
              unit 13 (write %s<T>)"
             name name)
      else ty)
  | Enum_ty name -> (
      match expand_alias name [] ty with
      | Some t -> t
      | None ->
      if Hashtbl.mem ctx.genums name then
        err span
          (Printf.sprintf
             "generic enum '%s' needs type arguments in sla \
              unit 21 S4d (write %s<T>)"
             name name)
      else ty)
  | Vec_ty t ->
      (* A String borrow stored in a Vec remains non-owning. The
         top-level string ABI normalization must not turn it into an
         owned String element (which deep cleanup would free). *)
      let elem = match t with
        | Ref_ty inner -> Ref_ty (resolve_ty ctx subst span inner)
        | _ -> resolve_ty ctx subst span t
      in
      Vec_ty (container_elem_ty ctx elem)
  | Future_ty t -> Future_ty (container_elem_ty ctx (resolve_ty ctx subst span t))
  | Task_ty t -> Task_ty (container_elem_ty ctx (resolve_ty ctx subst span t))
  | Box_ty t -> Box_ty (container_elem_ty ctx (resolve_ty ctx subst span t))
  | Refcell_ty t -> Refcell_ty (container_elem_ty ctx (resolve_ty ctx subst span t))
  | Rc_ty (kind, t) -> Rc_ty (kind, container_elem_ty ctx (resolve_ty ctx subst span t))
  | Slice_ty t -> Slice_ty (container_elem_ty ctx (resolve_ty ctx subst span t))
  | Ref_ty t -> (
      match resolve_ty ctx subst span t with
      | Prim Sa_types.Ptr -> Prim Sa_types.Ptr
      | t' -> Ref_ty t')
  | Mut_ref_ty t -> Mut_ref_ty (resolve_ty ctx subst span t)
  | Iter_ty t -> Iter_ty (container_elem_ty ctx (resolve_ty ctx subst span t))
  | Closure_ty (ps, r) ->
      Closure_ty
        (List.map (resolve_ty ctx subst span) ps,
         resolve_ty ctx subst span r)
  | Array_ty (elem, n) -> Array_ty (resolve_ty ctx subst span elem, n)
  | Map_ty (kind, key, valty) ->
      (* shardF: substitute the explicit value type into a
         fresh ref (the template's refs are shared across
         instantiations and must not be mutated); a borrow
         value keeps its [Ref_ty] like a Vec element.
         shardAW: a generic key ([HashMap<K, V>]) fixes its
         variant from the substitution, so an instantiated
         [rt_hashtbl_create::<String, i64>] result carries
         [Str_key] before any insert (a later
         [rt_hashtbl_length] can then bind [K] back). *)
      let valty' =
        match !valty with
        | None -> None
        | Some (Ref_ty inner) ->
            Some (Ref_ty (resolve_ty ctx subst span inner))
        | Some v ->
            Some (container_elem_ty ctx (resolve_ty ctx subst span v))
      in
      let key' =
        match (!key, map_key_var_of key) with
        | Some k, _ -> Some k
        | None, Some kname -> (
            match List.assoc_opt kname subst with
            | Some (Ty_var _) | None -> None
            | Some kty -> (
                match coll_key_of_ty kty with
                | Some k ->
                    if kind = Btree && k <> Str_key then
                      err span
                        "BTreeMap with integer or tuple keys is \
                         not in the sla subset";
                    Some k
                | None ->
                    err span
                      "map key type must be str or i32 or i64 or a \
                       tuple of those in the sla subset"))
        | None, None -> None
      in
      (match key' with
       | Some k -> register_coll_key_struct ctx k
       | None -> ());
      Map_ty (kind, ref key', ref valty')
  | Set_ty (kind, key) ->
      (* shardAW: fresh key ref per instantiation (the
         template ref was shared), generic key fixed from
         the substitution like the map arm. *)
      let key' =
        match (!key, map_key_var_of key) with
        | Some k, _ -> Some k
        | None, Some kname -> (
            match List.assoc_opt kname subst with
            | Some (Ty_var _) | None -> None
            | Some kty -> (
                match coll_key_of_ty kty with
                | Some k ->
                    if kind = Btree && k <> Str_key then
                      err span
                        "BTreeSet with integer or tuple keys is \
                         not in the sla subset";
                    Some k
                | None ->
                    err span
                      "set key type must be str or i32 or i64 or a \
                       tuple of those in the sla subset"))
        | None, None -> None
      in
      (match key' with
       | Some k -> register_coll_key_struct ctx k
       | None -> ());
      Set_ty (kind, ref key')
  | Prim _ | Raw_ptr -> ty

and resolve_param ctx subst span (p : param) : param =
  match p.pty with
  | Ref_ty (Prim Sa_types.Ptr) ->
      { p with pty = Prim Sa_types.Ptr; pref = true }
  | _ -> { p with pty = resolve_ty ctx subst span p.pty }

and instantiate_struct ctx span name args =
  let mangled = mangle_args name args in
  if Hashtbl.mem ctx.inst_structs mangled then mangled
  else if Hashtbl.mem ctx.struct_in_progress mangled then
    err span
      (Printf.sprintf
         "generic struct '%s' instantiates itself by value; \
          recursive generic structs have no finite layout in \
          sla unit 13"
         name)
  else begin
    let template =
      match Hashtbl.find_opt ctx.gstructs name with
      | Some sd -> sd
      | None ->
          err span
            (Printf.sprintf "struct '%s' is not declared" name)
    in
    if List.length args <> List.length template.stparams then
      err span
        (Printf.sprintf
           "generic struct '%s' takes %d type argument(s), got %d"
           name
           (List.length template.stparams)
           (List.length args));
    Hashtbl.replace ctx.struct_in_progress mangled ();
    let subst = List.combine template.stparams args in
    let fields =
      List.map
        (fun (fname, fty) -> (fname, resolve_ty ctx subst span fty))
        template.sfields
    in
    Hashtbl.remove ctx.struct_in_progress mangled;
    let decl =
      { sname = mangled; stparams = []; sfields = fields;
        sopaque = template.sopaque; sunion = template.sunion; sspan = template.sspan }
    in
    Hashtbl.add ctx.inst_structs mangled decl;
    Hashtbl.replace ctx.inst_info mangled (name, args);
    derive_instantiation ctx template.sspan name mangled fields;
    gen_impl_instantiation ctx span name mangled args
      (Struct_ty mangled);
    mangled
  end

and instantiate_enum ctx span name args =
  let mangled = mangle_args name args in
  if Hashtbl.mem ctx.inst_enums mangled then mangled
  else begin
    let template =
      match Hashtbl.find_opt ctx.genums name with
      | Some ed -> ed
      | None -> err span (Printf.sprintf "enum '%s' is not declared" name)
    in
    if List.length args <> List.length template.etparams then
      err span
        (Printf.sprintf
           "generic enum '%s' takes %d type argument(s), got %d"
           name
           (List.length template.etparams)
           (List.length args));
    (* Pre-register a placeholder so a payload mentioning the
       same instantiation through a container ([Vec<E<T>>],
       [Option<E<T>>]) resolves to this instantiation instead
       of recursing; a by-value self payload still has no
       finite layout and the lowering's layout recursion
       rejects it loudly. *)
    Hashtbl.add ctx.inst_enums mangled
      { ename = mangled; etparams = []; evariants = [];
        espan = template.espan };
    Hashtbl.replace ctx.inst_info mangled (name, args);
    let subst = List.combine template.etparams args in
    let variants =
      List.map
        (fun (v : enum_variant) ->
           { v with
             vfields =
               List.map
                 (fun (fname, fty) ->
                    (fname, resolve_ty ctx subst span fty))
                 v.vfields })
        template.evariants
    in
    Hashtbl.replace ctx.inst_enums mangled
      { ename = mangled; etparams = []; evariants = variants;
        espan = template.espan };
    derive_enum_instantiation ctx template.espan name mangled
      variants;
    gen_impl_instantiation ctx span name mangled args
      (Enum_ty mangled);
    mangled
  end

(* slabob R5-D: expand [impl<T> Wrap<T>] (inherent or trait)
   templates over one instantiation: register resolved
   method signatures now (call sites rewrite against them)
   and queue concrete bodies for [monomorphize] to rewrite
   once [rewrite_func] is available.  A template whose
   target arguments do not match this instantiation (a
   specialization like [impl Wrap<i64>] spelled with the
   impl parameter elsewhere) is skipped. *)
and gen_impl_instantiation ctx span name mangled args self_ty =
  match Hashtbl.find_opt ctx.gen_impl_templates name with
  | None -> ()
  | Some templates ->
      let concrete =
        not (List.exists ty_mentions_ty_var args)
      in
      List.iter
        (fun (im : impl_decl) ->
           if List.length im.itype_args = List.length args then
             let subst = ref [] in
             let matches = ref true in
             List.iter2
               (fun targ arg ->
                  match targ with
                  | Ty_var n ->
                      (match List.assoc_opt n !subst with
                       | Some prev when prev <> arg ->
                           matches := false
                       | Some _ -> ()
                       | None -> subst := (n, arg) :: !subst)
                  | _ ->
                      if resolve_ty ctx [] span targ <> arg then
                        matches := false)
               im.itype_args args;
             if !matches then begin
               List.iter
                 (fun ((m : func_decl), has_self) ->
                    (* slabob R7-B: a generic method inside a
                       generic impl keeps its own type
                       parameters as a template over this
                       instantiation. *)
                    let leftover =
                      List.filter
                        (fun tp ->
                           not (List.mem_assoc tp !subst))
                        (gmethod_tparams m)
                    in
                    if leftover <> [] then begin
                      let subst_id =
                        !subst
                        @ List.map
                            (fun tp -> (tp, Ty_var tp))
                            leftover
                      in
                      let params =
                        List.map
                          (fun (pp : param) ->
                             { pp with
                               pty =
                                 resolve_ty ctx subst_id
                                   m.fspan pp.pty })
                          m.params
                      in
                      let ret_ty =
                        resolve_ty ctx subst_id m.fspan m.ret_ty
                      in
                      Hashtbl.replace ctx.gmethods
                        (mangled, m.fname)
                        ( { m with
                            ftparams = leftover; params;
                            ret_ty },
                          has_self, self_ty )
                    end else begin
                    let params =
                      List.map
                        (fun (pp : param) ->
                           { pp with
                             pty =
                               resolve_ty ctx !subst m.fspan
                                 pp.pty })
                        m.params
                    in
                    let ret_ty =
                      resolve_ty ctx !subst m.fspan m.ret_ty
                    in
                    let full =
                      { m with
                        ftparams = [];
                        params =
                          with_self_param has_self self_ty
                            params;
                        ret_ty }
                    in
                    Hashtbl.replace ctx.methods
                      (mangled, m.fname) (full, has_self)
                    end)
                 im.imethods;
               if concrete && im.imethods <> [] then
                 ctx.pending_gen_impls :=
                   (mangled, self_ty, !subst, im)
                   :: !(ctx.pending_gen_impls)
             end)
        templates

(* Generic associated call [Box<int>::default()] (unit 21
   S4d): the parser carries the type arguments encoded in the
   [Assoc_call] type name ([Name<enc;enc>], see
   [Sla_ast.ty_encode]); decode, instantiate (struct or
   enum), and return the mangled instantiation name.  [None]
   for a plain type name. *)
let assoc_mangled ctx subst span tname =
  (* slabob r9j: a builtin container turbofish
     ([Vec::<u8>::new()]) is not a user generic
     instantiation; [builtin_assoc_ty] below decodes it
     and the encoded qualifier rides to lowering. *)
  match builtin_turbofish_ty tname with
  | Some (name, _)
    when not (Hashtbl.mem ctx.gstructs name)
         && not (Hashtbl.mem ctx.genums name)
         && not (Hashtbl.mem ctx.plain_structs name)
         && not (Hashtbl.mem ctx.plain_enums name) ->
      ignore subst;
      None
  | _ -> (
  match String.index_opt tname '<' with
  | None -> None
  | Some i ->
      let name = String.sub tname 0 i in
      let rest =
        String.sub tname (i + 1) (String.length tname - i - 1)
      in
      if rest = "" || rest.[String.length rest - 1] <> '>' then
        err span
          (Printf.sprintf
             "malformed generic associated call on '%s' in sla \
              unit 21 S4d"
             tname);
      let inner = String.sub rest 0 (String.length rest - 1) in
      let args =
        List.map
          (fun enc ->
             match ty_decode enc with
             | Some ty -> resolve_ty ctx subst span ty
             | None ->
                 err span
                   (Printf.sprintf
                      "malformed type argument in generic \
                       associated call on '%s' in sla unit 21 S4d"
                      tname))
          (String.split_on_char ';' inner)
      in
      Some
        (if Hashtbl.mem ctx.genums name then
           instantiate_enum ctx span name args
         else instantiate_struct ctx span name args))

(* slabob r9j: turbofish associated call on a builtin
   container ([Vec::<u8>::new()], bob render.rt:5394).
   The encoded qualifier stays in the [Assoc_call] so
   lowering reads the element type off it; a
   user-declared type claiming the name keeps the
   generic instantiation path above. *)
let builtin_assoc_ty ctx subst span tname =
  match builtin_turbofish_ty tname with
  | Some (name, ty)
    when not (Hashtbl.mem ctx.gstructs name)
         && not (Hashtbl.mem ctx.genums name)
         && not (Hashtbl.mem ctx.plain_structs name)
         && not (Hashtbl.mem ctx.plain_enums name) ->
      Some (name, resolve_ty ctx subst span ty)
  | _ -> None

let struct_fields_of ctx name =
  match Hashtbl.find_opt ctx.plain_structs name with
  | Some sd -> Some sd.sfields
  | None ->
      (match Hashtbl.find_opt ctx.inst_structs name with
       | Some sd -> Some sd.sfields
       | None -> None)

(* slabob r9c2: [as_flattened] element shape -- a fixed
   array element, or the generated numeric-field struct an
   array element becomes in element position
   ([__SlaArr3_u32] for [Vec<[u32; 3]>], bob csg.rt
   [ts.as_flattened()]); homogeneous fields only. *)
let flatten_inner_ty ctx elem =
  match elem with
  | Array_ty (inner, _) -> Some inner
  | Struct_ty name -> (
      match struct_fields_of ctx name with
      | Some ((_, t) :: rest)
        when List.for_all (fun (_, ft) -> ft = t) rest ->
          Some t
      | _ -> None)
  | _ -> None

let enum_variants_of ctx name =
  match Hashtbl.find_opt ctx.plain_enums name with
  | Some ed -> Some ed.evariants
  | None ->
      (match Hashtbl.find_opt ctx.inst_enums name with
       | Some ed -> Some ed.evariants
       | None ->
      (match Hashtbl.find_opt ctx.opt_enums name with
       | Some ed -> Some ed.evariants
       | None ->
           (match Hashtbl.find_opt ctx.res_enums name with
            | Some ed -> Some ed.evariants
            | None -> None)))

(* shardBE: the declared variant [vname] of enum [ename]
   (plain, instantiated, synthetic Option/Result, or a
   generic template), for reading a bare tuple-variant
   constructor used as a function value
   ([.map(PrivateKey::RsaKey)]).  [None] when the enum or
   the variant is undeclared; callers keep their loud
   rejection for that shape. *)
let ctor_variant_of ctx ename vname =
  let variants =
    match enum_variants_of ctx ename with
    | Some _ as vs -> vs
    | None ->
        Option.map
          (fun (ed : enum_decl) -> ed.evariants)
          (Hashtbl.find_opt ctx.genums ename)
  in
  Option.bind variants (fun vs ->
      List.find_opt (fun (v : enum_variant) -> v.vname = vname) vs)

(* shardBE: a variant constructor spelled as an associated
   path ([m::Key::Rsa], turbofish [G::<i64>::V]) parses to
   [Assoc_call (qual, member, [])] -- the associated-const
   node -- because the parser's enum table only keys the
   bare name.  Resolve [qual] back to a declared enum
   (last path segment; turbofish type arguments ride
   encoded in [qual], see [Sla_ast.ty_encode]) when
   [member] is one of its variants. *)
let assoc_ctor_of ctx qual member =
  let last_segment s =
    match String.rindex_opt s ':' with
    | Some i when i > 0 && s.[i - 1] = ':' ->
        String.sub s (i + 1) (String.length s - i - 1)
    | _ -> s
  in
  match String.index_opt qual '<' with
  | Some i ->
      let ename = last_segment (String.sub qual 0 i) in
      let rest =
        String.sub qual (i + 1) (String.length qual - i - 1)
      in
      if
        rest = "" || rest.[String.length rest - 1] <> '>'
        || not (Hashtbl.mem ctx.genums ename)
        || ctor_variant_of ctx ename member = None
      then None
      else
        let inner = String.sub rest 0 (String.length rest - 1) in
        let targs =
          List.map ty_decode (String.split_on_char ';' inner)
        in
        if List.exists Option.is_none targs then None
        else Some (ename, Some (List.map Option.get targs))
  | None ->
      let ename = last_segment qual in
      if ctor_variant_of ctx ename member = None then None
      else Some (ename, None)

let is_int_lit = function
  | { edesc = Int_lit _; _ } -> true
  | { edesc = Unary (Neg, { edesc = Int_lit _; _ }); _ } -> true
  | _ -> false

(* ---- plain overload sets (unit 21 S1c1) ----

   Same-name concrete functions form one overload set when
   their parameter signatures differ; calls resolve in mono
   by exact-after-inference matching, with untyped literals
   adapting to any same-class member parameter.  Members are
   renamed to member keys [<name>__ov_<tag>] (the referee's
   [overloadMemberKey] encoding) so the lowering still sees
   unique names. *)

type lit_class = Int_class | Float_class | No_class

(* An unsuffixed integer/float literal (optionally negated)
   carries no concrete type of its own and adapts to any
   same-class member parameter; a suffixed literal ([7i64])
   is an annotation and matches exactly. *)
let literal_class_of (e : expr) : lit_class =
  match e.edesc with
  | Int_lit (_, None) -> Int_class
  | Unary (Neg, { edesc = Int_lit (_, None); _ }) -> Int_class
  | Float_lit _ -> Float_class
  | Unary (Neg, { edesc = Float_lit _; _ }) -> Float_class
  | _ -> No_class

let is_integer_class_ty = function
  | Prim
      ( Sa_types.I8 | Sa_types.I16 | Sa_types.I32 | Sa_types.I64
      | Sa_types.U8 | Sa_types.U16 | Sa_types.U32 | Sa_types.U64 ) ->
      true
  | _ -> false

let is_float_class_ty = function
  | Prim (Sa_types.F32 | Sa_types.F64) -> true
  | _ -> false

(* Canonical type tag for member keys: primitive spelling
   ([bool] for i1, [ptr] for the string/raw pointer pair),
   [a<n>_...] arrays, [u<len><Name>] user types with
   generic arguments appended. *)
let rec ov_ty_tag = function
  | Prim Sa_types.I1 -> "bool"
  | Prim t -> Sa_types.prim_type_name t
  | Raw_ptr -> "ptr"
  | Array_ty (elem, n) -> Printf.sprintf "a%d_%s" n (ov_ty_tag elem)
  | Struct_ty name | Enum_ty name ->
      Printf.sprintf "u%d%s" (String.length name) name
  | Vec_ty elem -> "u3Vec_" ^ ov_ty_tag elem
  | Future_ty elem -> "u6future_" ^ ov_ty_tag elem
  | Task_ty elem -> "u4Task_" ^ ov_ty_tag elem
  | Box_ty elem -> "u3Box_" ^ ov_ty_tag elem
  | Refcell_ty elem -> "u7RefCell_" ^ ov_ty_tag elem
  | Rc_ty (kind, elem) ->
      (match kind with
       | Rc -> "u2Rc_"
       | Arc -> "u3Arc_"
       | Weak -> "u4Weak_")
      ^ ov_ty_tag elem
  | Slice_ty elem -> "s_" ^ ov_ty_tag elem
  | Ref_ty elem | Mut_ref_ty elem -> "r_" ^ ov_ty_tag elem
  | Iter_ty elem -> "u4Iter_" ^ ov_ty_tag elem
  | Map_ty (kind, key, valty) ->
      let base = match kind with Hash -> "u7HashMap" | Btree -> "u8BTreeMap" in
      (match !key with
       | Some Str_key -> base ^ "_u6String"
       | Some I32_key -> base ^ "_i32"
       | Some I64_key -> base ^ "_i64k"
       | Some Str_key_i64 -> base ^ "_u6String_i64"
       | Some I32_key_i64 -> base ^ "_i32_i64"
       | Some (Pair_key _ as k) ->
           base ^ "_pair_" ^ coll_key_mangle k
       | None -> base)
      ^ (match !valty with
         | Some v -> "_v_" ^ ov_ty_tag v
         | None -> "")
  | Set_ty (kind, key) ->
      let base = match kind with Hash -> "u7HashSet" | Btree -> "u8BTreeSet" in
      (match !key with
       | Some Str_key | Some Str_key_i64 -> base ^ "_u6String"
       | Some I32_key | Some I32_key_i64 -> base ^ "_i32"
       | Some I64_key -> base ^ "_i64k"
       | Some (Pair_key _ as k) ->
           base ^ "_pair_" ^ coll_key_mangle k
       | None -> base)
  | Closure_ty (ptys, ret) ->
      "f" ^ String.concat "_" (List.map ov_ty_tag ptys) ^ "_e"
      ^ ov_ty_tag ret
  | Ty_var name -> name
  | Generic_ty (name, args) ->
      Printf.sprintf "u%d%s" (String.length name) name
      ^ String.concat "" (List.map (fun a -> "_" ^ ov_ty_tag a) args)

(* A borrow ([^name]) parameter appends [b]; plain parameters
   append nothing (this frontend has no move-parameter
   marker, so the referee's [m] suffix cannot arise). *)
let ov_param_tag (p : param) =
  ov_ty_tag p.pty ^ if p.pborrow then "b" else ""

let ov_member_key name (params : param list) is_variadic =
  name ^ "__ov_"
  ^ (match params with
     | [] -> "v"
     | _ -> String.concat "_" (List.map ov_param_tag params))
  ^ (if is_variadic then "_va_list" else "")

let contains_ov_marker name =
  let marker = "__ov_" in
  let nl = String.length name and ml = String.length marker in
  let rec go i =
    i + ml <= nl
    && (String.sub name i ml = marker || go (i + 1))
  in
  go 0

(* Source-spelling type rendering for overload diagnostics:
   [bool] for i1 and [String] for the string primitive. *)
let rec ov_ty_name = function
  | Prim Sa_types.I1 -> "bool"
  | Prim Sa_types.Ptr -> "String"
  | Prim t -> Sa_types.prim_type_name t
  | Raw_ptr -> "ptr"
  | Array_ty (elem, n) -> Printf.sprintf "[%s; %d]" (ov_ty_name elem) n
  | Struct_ty n -> n
  | Enum_ty n -> n
  | Vec_ty t -> Printf.sprintf "Vec<%s>" (ov_ty_name t)
  | Future_ty t -> Printf.sprintf "future<%s>" (ov_ty_name t)
  | Task_ty t -> Printf.sprintf "Task<%s>" (ov_ty_name t)
  | Box_ty t -> Printf.sprintf "Box<%s>" (ov_ty_name t)
  | Refcell_ty t -> Printf.sprintf "RefCell<%s>" (ov_ty_name t)
  | Rc_ty (kind, t) ->
      Printf.sprintf "%s<%s>" (rc_kind_name kind) (ov_ty_name t)
  | Iter_ty t -> Printf.sprintf "Iter<%s>" (ov_ty_name t)
  | Slice_ty t -> Printf.sprintf "&[%s]" (ov_ty_name t)
  | Ref_ty t | Mut_ref_ty t -> Printf.sprintf "&%s" (ov_ty_name t)
  | Map_ty (Hash, _, _) -> "HashMap<...>"
  | Map_ty (Btree, _, _) -> "BTreeMap<...>"
  | Set_ty (Hash, _) -> "HashSet<...>"
  | Set_ty (Btree, _) -> "BTreeSet<...>"
  | Closure_ty (ptys, ret) ->
      Printf.sprintf "fn(%s) -> %s"
        (String.concat ", " (List.map ov_ty_name ptys))
        (ov_ty_name ret)
  | Ty_var n -> n
  | Generic_ty (n, args) ->
      Printf.sprintf "%s<%s>" n
        (String.concat ", " (List.map ov_ty_name args))

let ov_candidate_name name (f : func_decl) =
  Printf.sprintf "%s(%s) -> %s" name
    (String.concat ", "
       (List.map (fun (p : param) -> ov_ty_name p.pty) f.params
        @ (if f.is_variadic then [ "..." ] else [])))
    (ov_ty_name f.ret_ty)

let ov_candidate_list name fs =
  String.concat "; " (List.map (ov_candidate_name name) fs)

(* Unit 16: an unsuffixed literal past i32 range infers as
   [i64], matching the lowering's value-aware literal typing
   (the referee reads literals as i64).  The lexeme carries
   no suffix here ([suf = None] means the parser found none),
   so a plain magnitude scan suffices. *)
let int_lit_fits_i32 lexeme =
  let clean =
    let b = Buffer.create (String.length lexeme) in
    String.iter (fun c -> if c <> '_' then Buffer.add_char b c) lexeme;
    Buffer.contents b
  in
  let is_hex =
    String.length clean > 2 && clean.[0] = '0'
    && (clean.[1] = 'x' || clean.[1] = 'X')
  in
  let bits =
    let acc = ref 0L in
    if is_hex then
      String.iter
        (fun c ->
           let d =
             if c >= '0' && c <= '9' then Char.code c - Char.code '0'
             else if c >= 'a' && c <= 'f' then Char.code c - Char.code 'a' + 10
             else if c >= 'A' && c <= 'F' then Char.code c - Char.code 'A' + 10
             else -1
           in
           if d >= 0 then
             acc := Int64.add (Int64.mul !acc 16L) (Int64.of_int d))
        (String.sub clean 2 (String.length clean - 2))
    else
      String.iter
        (fun c ->
           if c >= '0' && c <= '9' then
             acc := Int64.add (Int64.mul !acc 10L)
                      (Int64.of_int (Char.code c - Char.code '0')))
        clean;
    !acc
  in
  Int64.unsigned_compare bits 2147483647L <= 0


(* slabob P0-E builtin-target trait dispatch: candidate
   template for a method call on a Vec/slice/array/str
   receiver.  Category order prefers the exact receiver
   shape, then a slice view of it; among same-shape
   candidates the shortest trait name wins (an outer trait
   over a same-named module trait, whose name carries the
   module prefix), and a true tie is a loud ambiguity at
   the call site. *)
let rec bt_shapes_of_ty = function
  | Vec_ty _ -> [ "Vec"; "RefSlice"; "Slice"; "RefMutSlice" ]
  | Ref_ty (Vec_ty _) | Mut_ref_ty (Vec_ty _) ->
      [ "Vec"; "RefSlice"; "Slice"; "RefMutSlice" ]
  | Slice_ty _ -> [ "RefSlice"; "Slice"; "RefMutSlice"; "Array" ]
  | Ref_ty (Slice_ty _) | Mut_ref_ty (Slice_ty _) ->
      [ "RefSlice"; "Slice"; "RefMutSlice"; "Array" ]
  | Array_ty _ -> [ "Array"; "RefSlice"; "Slice" ]
  | Ref_ty (Array_ty _) | Mut_ref_ty (Array_ty _) ->
      [ "Array"; "RefSlice"; "Slice" ]
  | Prim Sa_types.Ptr ->
      (* A [String]/[&str] receiver (both [Prim Ptr] here)
         derefs to the [&str] impl first: preferring
         [&String] made its delegation
         ([let s: &str = self.as_str(); s.put_to(..)],
         bob text.rt) self-recursive.  The [&str] self
         parameter is a (ptr, len) borrow, so a [String]
         receiver stays usable after the call. *)
      [ "Ref"; "Ref_String"; "RefRef" ]
  | Ref_ty (Prim Sa_types.Ptr) ->
      (* [&str] receiver: the [&str] impl wins over
         [&String] (bob text.rt Piece for &String delegates
         via [let s: &str = self.as_str(); s.put_to(..)];
         preferring Ref_String made that self-recursive). *)
      [ "Ref"; "Ref_String"; "RefRef" ]
  | Mut_ref_ty (Prim Sa_types.Ptr) ->
      [ "RefMut_String"; "Ref_String"; "Ref"; "RefMutRef"; "RefRef" ]
  | Ref_ty (Struct_ty n | Enum_ty n) -> [ "Ref_" ^ n ]
  | Mut_ref_ty (Struct_ty n | Enum_ty n) ->
      [ "RefMut_" ^ n; "Ref_" ^ n ]
  | Struct_ty n | Enum_ty n ->
      (* Borrow parameters store their pointee in the body env;
         owned places can also autoref to a readonly reference. *)
      [ "Ref_" ^ n ]
  | Box_ty t | Rc_ty (_, t) | Refcell_ty t ->
      (* slabob bob-feed: [Box<String>] receiver auto-derefs
         to the [&String]/[&str] impls (bob [words!(.., e)]
         with [e: Fail = Box<String>]). *)
      bt_shapes_of_ty t
      @ (match t with
         | Struct_ty n | Enum_ty n -> [ "Ref_" ^ n ]
         | Prim Sa_types.Ptr -> [ "Ref_String"; "Ref" ]
         | _ -> [])
  | _ -> []

let bt_receiver_ty ctx (recv : expr) ty =
  match recv.edesc, ty with
  | Ident name, (Struct_ty _ | Enum_ty _) -> (
      match List.assoc_opt name !(ctx.borrow_params) with
      | Some true -> Mut_ref_ty ty
      | Some false -> Ref_ty ty
      | None -> ty)
  | _ -> ty

let bt_candidate ctx span recv_ty mname trait_filter =
  let shapes = bt_shapes_of_ty recv_ty in
  if shapes = [] then None
  else begin
    let rank shape =
      let rec go i = function
        | [] -> 99
        | s :: _ when s = shape -> i
        | _ :: rest -> go (i + 1) rest
      in
      go 0 shapes
    in
    let trait_ok trait =
      match trait_filter with
      | None -> true
      | Some (want, exact) ->
          trait = want
          || ((not exact)
              && String.length trait > String.length want + 2
              && String.sub trait
                   (String.length trait - String.length want - 2)
                   (String.length want + 2)
                 = "__" ^ want)
    in
    let cands =
      List.filter
        (fun (shape, trait, m, _) ->
           m = mname && rank shape < 99 && trait_ok trait)
        ctx.bt_templates
    in
    match cands with
    | [] -> None
    | _ ->
        let self_mismatch (f : func_decl) =
          match f.params with
          | (p : param) :: _ ->
              if p.pty = recv_ty then 0
              else
                (match (p.pty, recv_ty) with
                 | Prim Sa_types.Ptr, Ref_ty (Prim Sa_types.Ptr) -> 1
                 | Ref_ty t, t' when t = t' -> 1
                 | Mut_ref_ty t, t' when t = t' -> 1
                 | Ref_ty t, Mut_ref_ty t' when t = t' -> 1
                 | _ -> 2)
          | [] -> 2
        in
        let sorted =
          List.sort
            (fun (s1, t1, _, f1) (s2, t2, _, f2) ->
               compare
                 (rank s1, self_mismatch f1, String.length t1, t1)
                 (rank s2, self_mismatch f2, String.length t2, t2))
            cands
        in
        (match sorted with
         | (s1, t1, _, f1) :: (s2, t2, _, f2) :: _
           when rank s1 = rank s2
                && self_mismatch f1 = self_mismatch f2
                && String.length t1 = String.length t2
                && t1 <> t2 ->
             err span
               (Printf.sprintf
                  "method '%s' is ambiguous between trait \
                   impls '%s' and '%s' on this receiver \
                   (slabob P0-E recorded blocker: qualify the \
                   call as Trait::%s(recv, ...))"
                  mname t1 t2 mname)
         | (_, _, _, f) :: _ -> Some f
         | [] -> None)
  end

let rec soft_unify subst_ref pat aty =
  match pat with
  | Ty_var n -> (
      match List.assoc_opt n !subst_ref with
      | Some bound -> bound = aty
      | None ->
          subst_ref := (n, aty) :: !subst_ref;
          true)
  | Vec_ty p -> (
      match aty with
      | Vec_ty at -> soft_unify subst_ref p at
      | _ -> false)
  | Ref_ty p | Mut_ref_ty p -> (
      match aty with
      | Ref_ty at | Mut_ref_ty at -> soft_unify subst_ref p at
      | _ -> soft_unify subst_ref p aty)
  | Slice_ty p -> (
      match aty with
      | Slice_ty at | Vec_ty at | Array_ty (at, _) ->
          soft_unify subst_ref p at
      | Ref_ty (Vec_ty at) | Mut_ref_ty (Vec_ty at)
      | Ref_ty (Array_ty (at, _)) | Mut_ref_ty (Array_ty (at, _))
      | Ref_ty (Slice_ty at) | Mut_ref_ty (Slice_ty at) ->
          soft_unify subst_ref p at
      | _ -> false)
  | Array_ty (p, _) -> (
      match aty with
      | Array_ty (at, _) -> soft_unify subst_ref p at
      | _ -> false)
  | Generic_ty (_, pargs) -> (
      match aty with
      | Generic_ty (_, aargs)
        when List.length pargs = List.length aargs ->
          List.for_all2 (soft_unify subst_ref) pargs aargs
      | _ -> false)
  | _ -> pat = aty

(* ---- try_into (slabob r9m): [recv.try_into()] is the
   blanket [TryInto] conversion.  The target type is not
   in the call, so it binds from, in order: a turbofish
   ([try_into::<&mut [f32; 64]>()], riding in the method
   name as [try_into<mangled>]), the expected [Result]
   type (annotation / return / argument / assignment),
   the [Ok] binder's uses in a match/if-let arm
   ([self.near(.., a, ..)] binds [a: &mut Near]), a
   let-bound result's later match, or the source type
   alone for the identity-shaped forms ([&[T; N]] to
   itself).  Modelled conversions: slice/array borrows to
   array borrows (length checked at runtime, [Err] is the
   modelled [__SlaTryFromSliceError]), integer to integer
   (range checked, [__SlaTryFromIntError]), and identity
   ([__SlaInfallible]).  Anything else, a readonly source
   upgraded to [&mut], an element-type mismatch, or a
   target nothing binds is loud.  A [&mut [T; N]] payload
   is a stored [&mut] in the [Result]: rattle-compat
   downgrade with a file:line warning, native freeze
   unchanged (the unified &mut rule). *)
let try_into_is_name mname =
  mname = "try_into"
  || (String.length mname > 9
      && String.sub mname 0 9 = "try_into<")

let rec try_into_ty_name = function
  | Mut_ref_ty t -> "&mut " ^ try_into_ty_name t
  | Ref_ty t -> "&" ^ try_into_ty_name t
  | Slice_ty t -> "&[" ^ try_into_ty_name t ^ "]"
  | Array_ty (t, n) ->
      Printf.sprintf "[%s; %d]" (try_into_ty_name t) n
  | Vec_ty t -> "Vec<" ^ try_into_ty_name t ^ ">"
  | Prim Sa_types.I1 -> "bool"
  | Prim Sa_types.Ptr -> "String"
  | Prim t -> Sa_types.prim_type_name t
  | Struct_ty n | Enum_ty n -> n
  | t -> ov_ty_name t

(* Decode a turbofish target from its [ty_mangle] form
   ([mutref_arr_f32_64], [u32], [vec_i32], a plain struct
   name).  Ambiguous struct names with prefix-like
   spellings decode as the prefix form; the source check
   then rejects loudly instead of silently converting. *)
let try_into_turbofish_target mname =
  if
    String.length mname > 10
    && String.sub mname 0 9 = "try_into<"
    && mname.[String.length mname - 1] = '>'
  then
    let inner =
      String.sub mname 9 (String.length mname - 10)
    in
    let prim_of = function
      | "i8" -> Some Sa_types.I8
      | "i16" -> Some Sa_types.I16
      | "i32" -> Some Sa_types.I32
      | "i64" | "isize" -> Some Sa_types.I64
      | "u8" -> Some Sa_types.U8
      | "u16" -> Some Sa_types.U16
      | "u32" -> Some Sa_types.U32
      | "u64" | "usize" -> Some Sa_types.U64
      | "f32" -> Some Sa_types.F32
      | "f64" -> Some Sa_types.F64
      | "bool" -> Some Sa_types.I1
      | "ptr" -> Some Sa_types.Ptr
      | _ -> None
    in
    let rec decode s =
      let strip prefix =
        let lp = String.length prefix in
        if String.length s > lp && String.sub s 0 lp = prefix
        then Some (String.sub s lp (String.length s - lp))
        else None
      in
      match strip "mutref_" with
      | Some rest -> Option.map (fun t -> Mut_ref_ty t) (decode rest)
      | None -> (
          match strip "ref_" with
          | Some rest -> Option.map (fun t -> Ref_ty t) (decode rest)
          | None -> (
              match strip "slice_" with
              | Some rest ->
                  Option.map (fun t -> Slice_ty t) (decode rest)
              | None -> (
                  match strip "vec_" with
                  | Some rest ->
                      Option.map (fun t -> Vec_ty t) (decode rest)
                  | None -> (
                      match strip "box_" with
                      | Some rest ->
                          Option.map (fun t -> Box_ty t) (decode rest)
                      | None -> (
                          match strip "arr_" with
                          | Some rest -> (
                              (* [arr_<elem>_<n>]: the length is
                                 the trailing digit run *)
                              let lr = String.length rest in
                              let rec digits i =
                                if
                                  i > 0
                                  && rest.[i - 1] >= '0'
                                  && rest.[i - 1] <= '9'
                                then digits (i - 1)
                                else i
                              in
                              let di = digits lr in
                              if
                                di = lr || di < 2
                                || rest.[di - 1] <> '_'
                              then None
                              else
                                match
                                  ( decode
                                      (String.sub rest 0 (di - 1)),
                                    int_of_string_opt
                                      (String.sub rest di (lr - di)) )
                                with
                                | Some elem, Some n ->
                                    Some (Array_ty (elem, n))
                                | _ -> None)
                          | None -> (
                              match prim_of s with
                              | Some t -> Some (Prim t)
                              | None ->
                                  if s = "rawptr" then Some Raw_ptr
                                  else Some (Struct_ty s)))))))
    in
    decode inner
  else None

type try_into_plan =
  | Ti_slice_array of ty * int * bool
      (* element, length, mutable payload *)
  | Ti_int of Sa_types.prim_type * Sa_types.prim_type
  | Ti_identity of ty

let try_into_err_ty = function
  | Ti_slice_array _ -> Struct_ty "__SlaTryFromSliceError"
  | Ti_int _ -> Struct_ty "__SlaTryFromIntError"
  | Ti_identity _ -> Struct_ty "__SlaInfallible"

let try_into_int_prim = function
  | Prim
      (( Sa_types.I8 | Sa_types.I16 | Sa_types.I32 | Sa_types.I64
       | Sa_types.U8 | Sa_types.U16 | Sa_types.U32 | Sa_types.U64 )
       as t) ->
      Some t
  | _ -> None

(* Classify [source -> target]; [source] may be [None]
   when the receiver type itself is uninferrable (bob's
   [to] from [chunks_exact_mut(..).enumerate()]), in which
   case the bound target alone decides and the runtime
   length/range check still runs in lowering.  Returns
   [Error msg] for a conversion outside the modelled
   surface. *)
let try_into_plan_of source target =
  let slice_source = function
    | Slice_ty elem -> Some (elem, false)
    | Ref_ty (Slice_ty elem) -> Some (elem, false)
    | Mut_ref_ty (Slice_ty elem) -> Some (elem, true)
    | Ref_ty (Array_ty (elem, _)) -> Some (elem, false)
    | Mut_ref_ty (Array_ty (elem, _)) -> Some (elem, true)
    | _ -> None
  in
  match target with
  | Ref_ty (Array_ty (elem, n)) | Mut_ref_ty (Array_ty (elem, n)) ->
      let want_mut =
        match target with Mut_ref_ty _ -> true | _ -> false
      in
      (match source with
       | None -> Ok (Ti_slice_array (elem, n, want_mut))
       | Some sty -> (
           match slice_source sty with
           | Some (selem, smut) ->
               if selem <> elem then
                 Error
                   (Printf.sprintf
                      "try_into element type mismatch: source \
                       %s cannot convert to %s in the slabob \
                       subset"
                      (try_into_ty_name sty)
                      (try_into_ty_name target))
               else if want_mut && not smut then
                 Error
                   (Printf.sprintf
                      "try_into cannot upgrade a readonly \
                       source %s to %s in the slabob subset"
                      (try_into_ty_name sty)
                      (try_into_ty_name target))
               else Ok (Ti_slice_array (elem, n, want_mut))
           | None ->
               Error
                 (Printf.sprintf
                    "try_into from %s to %s is not modelled \
                     in the slabob subset (slice/array \
                     borrows convert to array borrows)"
                    (try_into_ty_name sty)
                    (try_into_ty_name target))))
  | _ -> (
      match (source, try_into_int_prim target) with
      | Some sty, Some dst -> (
          match try_into_int_prim sty with
          | Some src -> Ok (Ti_int (src, dst))
          | None ->
              Error
                (Printf.sprintf
                   "try_into from %s to %s is not modelled \
                    in the slabob subset (integer sources \
                    convert to integer targets)"
                   (try_into_ty_name sty)
                   (try_into_ty_name target)))
      | None, Some _ ->
          Error
            "try_into integer target is bound but the \
             source type cannot be inferred in the slabob \
             subset (annotate the receiver)"
      | _ ->
          (match source with
           | Some sty when sty = target -> Ok (Ti_identity target)
           | Some sty ->
               Error
                 (Printf.sprintf
                    "try_into from %s to %s is not modelled \
                     in the slabob subset (modelled: \
                     slice/array borrow to array borrow, \
                     integer to integer, identity)"
                    (try_into_ty_name sty)
                    (try_into_ty_name target))
           | None ->
               Error
                 (Printf.sprintf
                    "try_into target %s is bound but the \
                     source type cannot be inferred in the \
                     slabob subset"
                    (try_into_ty_name target))))

(* A borrow parameter's env type is the pointee ([&mut
   [T]] records [Slice_ty] with the mutability in
   [borrow_params]); restore the borrow wrapper so the
   source classification sees [&[T]] / [&mut [T; N]]. *)
let try_into_source_ty ctx (recv : expr) rty =
  match (recv.edesc, rty) with
  | Ident name, Some ty -> (
      match List.assoc_opt name !(ctx.borrow_params) with
      | Some true -> (
          match ty with
          | Mut_ref_ty _ -> rty
          | _ -> Some (Mut_ref_ty ty))
      | Some false -> (
          match ty with
          | Ref_ty _ | Mut_ref_ty _ | Slice_ty _
          | Prim Sa_types.Ptr ->
              rty
          | _ -> Some (Ref_ty ty))
      | None -> rty)
  | _ -> rty

(* The target a source alone determines, if any: an
   array borrow converts to itself. *)
let try_into_source_target = function
  | Some (Ref_ty (Array_ty _) as t) -> Some t
  | Some (Mut_ref_ty (Array_ty _) as t) -> Some t
  | _ -> None

(* ---- first_chunk/last_chunk (slabob r9n): [recv.first_chunk()]
   is [Option<&[T; N]>] (bob uv.rt:252
   [b.get(from / 8..).and_then(|x| x.first_chunk())] then
   [u64::from_le_bytes] of [x]).  [N] is not in the call, so it
   binds from, in order: a const turbofish
   ([first_chunk::<8>()], riding in the method name as
   [first_chunk<8>]), the expected [Option<&[T; N]>] type
   (annotation / return / argument / assignment, propagated
   through [and_then]/[map] closure bodies), or the [Some]
   binder's uses in a match/if-let arm ([*x] against
   [from_le_bytes]'s [[u8; 8]]).  The length check runs at
   runtime ([None] when the slice is shorter than [N]);
   [last_chunk] views the tail.  A [&mut [T; N]] payload is a
   stored [&mut]: rattle-compat downgrade with a file:line
   warning, native freeze unchanged.  A readonly receiver
   upgraded to a [_mut] chunk, an element mismatch, or an
   [N] nothing binds is loud.  A user [first_chunk] method
   still wins. *)
let chunk_bases =
  [ "first_chunk"; "last_chunk"; "first_chunk_mut";
    "last_chunk_mut" ]

let chunk_base_name mname =
  match
    List.find_opt
      (fun base ->
         mname = base
         || (String.length mname > String.length base + 2
             && String.sub mname 0 (String.length base + 1)
                = base ^ "<"
             && mname.[String.length mname - 1] = '>'))
      chunk_bases
  with
  | Some _ as b -> b
  | None -> None

let chunk_is_name mname = chunk_base_name mname <> None

let chunk_turbofish_n mname =
  match chunk_base_name mname with
  | Some base when mname <> base ->
      let inner =
        String.sub mname (String.length base + 1)
          (String.length mname - String.length base - 2)
      in
      int_of_string_opt inner
  | _ -> None

let chunk_is_mut base =
  base = "first_chunk_mut" || base = "last_chunk_mut"

let chunk_is_last base =
  base = "last_chunk" || base = "last_chunk_mut"

(* Element type and receiver mutability ([`Mut] / [`Read] /
   [`View]: a plain slice view carries no mutability in this
   frontend, so a [_mut] chunk over it downgrades with a
   warning instead of upgrading silently). *)
let rec chunk_elem_of_ty = function
  | Slice_ty elem -> Some (elem, `Read)
  | Vec_ty elem -> Some (elem, `Mut)
  | Array_ty (elem, _) -> Some (elem, `Mut)
  | Mut_ref_ty t -> (
      match chunk_elem_of_ty t with
      | Some (elem, _) -> Some (elem, `Mut)
      | None -> None)
  | Ref_ty t -> (
      match chunk_elem_of_ty t with
      | Some (elem, _) -> Some (elem, `Read)
      | None -> None)
  | Prim Sa_types.Ptr -> Some (Prim Sa_types.U8, `Read)
  | _ -> None

let chunk_payload_ty base elem n =
  if chunk_is_mut base then Mut_ref_ty (Array_ty (elem, n))
  else Ref_ty (Array_ty (elem, n))

(* Does [e] contain a chunk call whose length nothing in
   the call binds (no const turbofish)?  Such a call's
   [Option<&[T; N]>] must come from an expected type or a
   [Some] binder's uses. *)
let rec expr_has_unbound_chunk (e : expr) : bool =
  match e.edesc with
  | Method_call (recv, mname, args) ->
      (chunk_is_name mname && chunk_turbofish_n mname = None)
      || expr_has_unbound_chunk recv
      || List.exists expr_has_unbound_chunk args
  | Closure (_, _cret, body) -> expr_has_unbound_chunk body
  | Call (_, args) | Generic_call (_, _, args)
  | Assoc_call (_, _, args) | Array_lit args ->
      List.exists expr_has_unbound_chunk args
  | Binary (_, a, b) | Index (a, b) | Nullish (a, b) ->
      expr_has_unbound_chunk a || expr_has_unbound_chunk b
  | Unary (_, a) | Field (a, _) | Cast (a, _) | Ref a
  | Ref_mut a | Borrow a | Deref a | Try a | Await a
  | Some_ctor a | Ok_ctor a | Err_ctor a
  | Array_repeat (a, _) | Go_spawn (_, a) ->
      expr_has_unbound_chunk a
  | If_expr (c, t, el) ->
      expr_has_unbound_chunk c
      || block_has_unbound_chunk t
      || (match el with
          | Some b -> block_has_unbound_chunk b
          | None -> false)
  | Match_expr (scrut, arms) ->
      expr_has_unbound_chunk scrut
      || List.exists
           (fun (arm : match_arm) ->
              block_has_unbound_chunk arm.body)
           arms
  | Unsafe_expr b -> block_has_unbound_chunk b
  | Struct_lit (_, fields, update) ->
      List.exists (fun (_, fe) -> expr_has_unbound_chunk fe) fields
      || (match update with
          | Some u -> expr_has_unbound_chunk u
          | None -> false)
  | Enum_lit (_, _, fields) ->
      List.exists (fun (_, fe) -> expr_has_unbound_chunk fe) fields
  | _ -> false

and block_has_unbound_chunk (b : block) : bool =
  List.exists
    (fun (s : stmt) ->
       match s.sdesc with
       | Let (_, _, v) | Let_const (_, _, v) | Expr_stmt v
       | Defer v | Nullish_assign (_, v) ->
           expr_has_unbound_chunk v
       | Place_assign (p, _, v) ->
           expr_has_unbound_chunk p || expr_has_unbound_chunk v
       | Return (Some v) -> expr_has_unbound_chunk v
       | Block_stmt blk | Arena_block blk ->
           block_has_unbound_chunk blk
       | While (c, blk) ->
           expr_has_unbound_chunk c
           || block_has_unbound_chunk blk
       | _ -> false)
    b.stmts
  || (match b.tail with
      | Some t -> expr_has_unbound_chunk t
      | None -> false)

let rec infer_ty ctx subst env (e : expr) : ty option =
  match e.edesc with
  | Int_lit (lexeme, suf) ->
      Some
        (Prim
           (match suf with
            | Some t -> t
            | None ->
                if int_lit_fits_i32 lexeme then Sa_types.I32
                else Sa_types.I64))
  | Float_lit (_, suf) ->
      Some (Prim (Option.value suf ~default:Sa_types.F64))
  | String_lit _ -> Some (Prim Sa_types.Ptr)
  | Bool_lit _ -> Some (Prim Sa_types.I1)
  | Ident name ->
      (match List.assoc_opt name env with
       | Some t -> Some t
       | None ->
           (match Hashtbl.find_opt ctx.plain_structs name with
            | Some sd when sd.sfields = [] && not sd.sopaque ->
                Some (Struct_ty name)
            | _ ->
           (match Hashtbl.find_opt ctx.const_tys name with
            | Some _ as t -> t
            | None ->
                (* A function name used as a value (including an
                   overload member symbol) types as a closure
                   over its signature; a bare overload-set name
                   is rejected in [rewrite_expr]. *)
                (match Hashtbl.find_opt ctx.fn_sigs name with
                 | Some f ->
                     Some
                       (Closure_ty
                          ( List.map (fun (p : param) -> p.pty) f.params,
                            f.ret_ty ))
                 | None -> None))))
  | Call ("__sla_range", [ lo; hi ]) ->
      (* slabob r9b: a range value is an iterator over its
         bounds' integer type ([usize] by default), so
         [(0..n).any(...)] registers like any iterator
         terminal (pair/Option instantiations included). *)
      let int_ty x =
        (* cluster24: an unsuffixed literal bound takes the
           lowering's [usize] default, not mono's i32 literal
           default, or [find] registers [__sla_opt_ref_i32]
           while lowering builds [__sla_opt_ref_u64]. *)
        match x.edesc with
        | Int_lit (_, None)
        | Unary (Neg, { edesc = Int_lit (_, None); _ }) -> None
        | _ -> (
            match infer_ty ctx subst env x with
            | Some (Prim t)
              when t = Sa_types.I8 || t = Sa_types.I16
                   || t = Sa_types.I32 || t = Sa_types.I64
                   || t = Sa_types.U8 || t = Sa_types.U16
                   || t = Sa_types.U32 || t = Sa_types.U64 ->
                Some (Prim t)
            | _ -> None)
      in
      Some
        (Iter_ty
           (match int_ty hi with
            | Some t -> t
            | None -> (
                match int_ty lo with
                | Some t -> t
                | None -> Prim Sa_types.U64)))
  | Call ("str_eq", _) -> Some (Prim Sa_types.I1)
  | Call (("println" | "print" | "eprintln" | "eprint"), _) ->
      Some (Prim Sa_types.Void)
  | Call ("panic", _) -> Some (Prim Sa_types.Void)
  | Call ("__sla_char_str", _) -> Some (Prim Sa_types.Ptr)
  | Call ("__sla_str_from_bytes", _) -> Some (Prim Sa_types.Ptr)
  | Call ("__sla_string_from", _) -> Some (Prim Sa_types.Ptr)
  | Call ("__sla_from_utf8", _) ->
      Some
        (Enum_ty
           (register_res ctx (Prim Sa_types.Ptr)
              (Struct_ty "__SlaUtf8Error")))
  | Call ("format", _) -> Some (Prim Sa_types.Ptr)
  | Call (name, _)
    when String.length name > 21
         && String.sub name 0 21 = "__sla_try_into_slice:" ->
      Some
        (Enum_ty
           (String.sub name 21 (String.length name - 21)))
  | Call (name, _)
    when String.length name > 18
         && (String.sub name 0 18 = "__sla_first_chunk:"
             || String.sub name 0 18 = "__sla_last_chunk_:") ->
      (* [__sla_first_chunk:<opt-enum>] / [__sla_last_chunk_:
         <opt-enum>] (mono desugar, slabob r9n) *)
      Some
        (Enum_ty
           (String.sub name 18 (String.length name - 18)))
  | Call ("len", _) -> Some (Prim Sa_types.I32)
  | Call ("__str_slice", base :: _) -> (
      match infer_ty ctx subst env base with
      | Some (Prim Sa_types.Ptr)
      | Some (Ref_ty (Prim Sa_types.Ptr))
      | Some (Mut_ref_ty (Prim Sa_types.Ptr))
        when Sla_error.is_rattle_compat () ->
          (* shardK: [String]/[&str] slice is a [&str] view,
             not [&[u8]] (see sla_lower static_ty). *)
          Some (Prim Sa_types.Ptr)
      | Some (Vec_ty e) -> Some (Slice_ty e)
      | Some (Array_ty (e, _)) -> Some (Slice_ty e)
      | Some (Slice_ty e) -> Some (Slice_ty e)
      | Some (Ref_ty (Vec_ty e)) | Some (Mut_ref_ty (Vec_ty e))
      | Some (Ref_ty (Array_ty (e, _)))
      | Some (Mut_ref_ty (Array_ty (e, _)))
      | Some (Ref_ty (Slice_ty e)) | Some (Mut_ref_ty (Slice_ty e)) ->
          Some (Slice_ty e)
      | _ -> Some (Slice_ty (Prim Sa_types.U8)))
  | Call ("va_next_i32", _) -> Some (Prim Sa_types.I32)
  | Call ("va_next_i64", _) -> Some (Prim Sa_types.I64)
  | Call ("va_next_f64", _) -> Some (Prim Sa_types.F64)
  | Call ("va_next_ptr", _) -> Some Raw_ptr
  | Call ("stack_alloc", _) -> Some Raw_ptr
  | Call ("PTR_NULL", _) -> Some Raw_ptr
  | Call ("PTR_READ_U64", _) -> Some (Prim Sa_types.U64)
  | Call ("PTR_READ_U8", _) -> Some (Prim Sa_types.U8)
  | Call ("PTR_BYTE_ADD", _) -> Some Raw_ptr
  | Call ("PTR_BYTE_AT", _) -> Some (Prim Sa_types.U8)
  | Call ("STR_PTR", _) -> Some Raw_ptr
  | Call ("STR_LEN", _) -> Some (Prim Sa_types.U64)
  | Call ("VEC_AS_PTR", _) -> Some Raw_ptr
  | Call ("__derive_coll_key_str", _) -> Some (Prim Sa_types.Ptr)
  | Call ("__derive_coll_key_i32", _) -> Some (Prim Sa_types.I32)
  | Call (("__derive_coll_val" | "__derive_coll_get"), m :: _) ->
      (* shardAA: aggregate-valued map derive reads the value
         type off the map argument. *)
      (match infer_ty ctx subst env m with
       | Some (Map_ty (_, key, valty)) -> (
           match !valty with
           | Some v -> Some v
           | None ->
               Some
                 (Prim
                    (match !key with
                     | Some k when coll_val_is_i64 k -> Sa_types.I64
                     | _ -> Sa_types.I32)))
       | _ -> Some (Prim Sa_types.I32))
  | Call ("__derive_coll_contains", _) -> Some (Prim Sa_types.I1)
  | Call ("__derive_empty_slice", _) ->
      Some (Slice_ty (Prim Sa_types.U8))
  | Call ("__sla_slice_from_ref", [ a ]) -> (
      match infer_ty ctx subst env a with
      | Some (Ref_ty elem | Mut_ref_ty elem) -> Some (Slice_ty elem)
      | Some elem -> Some (Slice_ty elem)
      | None -> None)
  | Call ("fstat", [ _; _ ])
    when Sla_error.is_rattle_compat ()
         && not (Hashtbl.mem ctx.fn_sigs "fstat") ->
      Some (Prim Sa_types.I32)
  | Call (name, args) ->
      (match
         ( List.assoc_opt name !(ctx.dyn_subst),
           List.assoc_opt name !(ctx.closure_env) )
       with
       | Some (_, ret), Some None | Some (_, ret), None ->
           Some ret
       | _ -> (
      match List.assoc_opt name env with
       | Some (Closure_ty _) -> closure_result_ty ctx subst env name args
       | _ ->
           if Hashtbl.mem ctx.gfns name then
             Some (instantiate_inferred ctx subst env e name args)
           else if Hashtbl.mem ctx.ov_sets name then
             Some (resolve_overload ctx subst env e.espan name args).ret_ty
           else
             (match Hashtbl.find_opt ctx.fn_sigs name with
              | Some f ->
                  Some (resolve_ty ctx subst e.espan f.ret_ty)
              | None ->
                  (* slabob P0-E: operator dispatch calls the
                     mangled method name directly *)
                  if
                    String.length name > 8
                    && String.sub name 0 8 = "__sla_m_"
                  then
                    let rest =
                      String.sub name 8 (String.length name - 8)
                    in
                    let found = ref None in
                    Hashtbl.iter
                      (fun (tname, mname) (f, _) ->
                         if rest = tname ^ "_" ^ mname then
                           found := Some f.ret_ty)
                      ctx.methods;
                    !found
                  else None)))
  | Generic_call (("None" | "Some") as _name, [ t ], _) ->
      (* shardAW: ctor turbofish payload ([None::<i64>]). *)
      let payload =
        container_elem_ty ctx (resolve_ty ctx subst e.espan t)
      in
      if ctx.user_option then None
      else Some (Enum_ty (register_opt ctx payload))
  | Generic_call ("Ok", [ t ], _) ->
      let ok_ty =
        container_elem_ty ctx (resolve_ty ctx subst e.espan t)
      in
      if ctx.user_result then None
      else Some (Enum_ty (register_res ctx ok_ty (Prim Sa_types.I64)))
  | Generic_call ("Err", [ t ], _) ->
      let err_ty =
        container_elem_ty ctx (resolve_ty ctx subst e.espan t)
      in
      if ctx.user_result then None
      else Some (Enum_ty (register_res ctx (Prim Sa_types.I64) err_ty))
  | Generic_call (name, targs, _) ->
      let targs' = List.map (resolve_ty ctx subst e.espan) targs in
      let mangled = instantiate_fn ctx e.espan name targs' in
      (match Hashtbl.find_opt ctx.fn_sigs mangled with
       | Some f -> Some f.ret_ty
       | None -> None)
  | Some_ctor v ->
      (match infer_ty ctx subst env v with
       | Some p ->
           if ctx.user_option then None
           else Some (Enum_ty (register_opt ctx p))
       | None -> None)
  | None_ctor -> None
  | Ok_ctor _ | Err_ctor _ -> None
  | Struct_lit (name, _, _) -> Some (Struct_ty name)
  | Generic_struct_lit (name, targs, _, _) ->
      let targs' = List.map (resolve_ty ctx subst e.espan) targs in
      Some (Struct_ty (instantiate_struct ctx e.espan name targs'))
  | Enum_lit (name, _, _) ->
      (* A plain [E::A(v)] literal of a generic enum types
         only against an expected type (see [rewrite_expr]);
         inference alone cannot name the instantiation. *)
      if Hashtbl.mem ctx.genums name then None
      else Some (Enum_ty name)
  | Generic_enum_lit (name, targs, _, _) ->
      let targs' = List.map (resolve_ty ctx subst e.espan) targs in
      Some (Enum_ty (instantiate_enum ctx e.espan name targs'))
  | Field (base, fname) ->
      (match
         (let rec strip = function
            | Ref_ty t | Mut_ref_ty t | Rc_ty (_, t) | Box_ty t ->
                strip t
            | t -> t
          in
          Option.map strip (infer_ty ctx subst env base))
       with
       | Some (Struct_ty sname) ->
           (match struct_fields_of ctx sname with
            | Some fields ->
                (match List.assoc_opt fname fields with
                 | Some t -> Some t
                 | None -> None)
            | None -> None)
       | Some (Array_ty (elem, _))
         when String.length fname > 0
              && String.for_all
                   (fun c -> c >= '0' && c <= '9')
                   fname ->
           (* slabob r9r: numeric field read of a plain array
              (the array-map expansion reads container
              elements this way). *)
           Some elem
       | _ -> None)
  | Method_call (recv, mname, args) ->
      infer_method_ty ctx subst env e recv mname args
  | Assoc_call (tname, mname, args) -> (
      (* slabob r9j: [Vec::<u8>::new()] names its element
         type in the turbofish (bob render.rt:5394). *)
      match builtin_assoc_ty ctx subst e.espan tname with
      | Some (_, ty) -> (
          match mname with
          | "new" | "with_capacity" | "from_raw" -> Some ty
          | "into_raw" -> Some (Prim Sa_types.U64)
          | _ -> None)
      | None ->
      let tname =
        match assoc_mangled ctx subst e.espan tname with
        | Some mangled -> mangled
        | None -> (
            match slabob_prim_of_name tname with
            | Some t
              when not (Hashtbl.mem ctx.methods (tname, mname)) ->
                Sa_types.prim_type_name t
            | _ -> tname)
      in
      (match (tname, mname) with
       | ( ("HashMap" | "BTreeMap" | "HashSet" | "BTreeSet"),
           ("new" | "with_capacity" | "default") )
         when Sla_error.is_rattle_compat ()
              && not (Hashtbl.mem ctx.plain_structs tname)
              && not (Hashtbl.mem ctx.plain_enums tname) ->
           (* shardAZ: an unannotated collection binding (the
              translator deannotates [HashMap<String, i32>])
              still types as a map/set with unresolved
              key/value refs, mirroring lowering's let
              handling; [insert]/[get] fix the refs in
              [infer_method_ty] below, so a bare scalar
              [get] match can name [Option<&i32>].  Each
              inference mints fresh refs; the let binding
              keeps the instance it was inferred with. *)
           let kind =
             if tname = "BTreeMap" || tname = "BTreeSet" then Btree
             else Hash
           in
           Some
             (if tname = "HashMap" || tname = "BTreeMap" then
                Map_ty (kind, ref None, ref None)
              else Set_ty (kind, ref None))
       | ("std::mem" | "mem"), ("replace" | "take") -> (
           (* slabob r8a: mem::replace/take yield the place
              pointee type *)
           let pointee a =
             match infer_ty ctx subst env a with
             | Some (Ref_ty t | Mut_ref_ty t) -> Some t
             | other -> other
           in
           match args with
           | [ place; x ] -> (
               match infer_ty ctx subst env x with
               | Some _ as t -> t
               | None -> pointee place)
           | [ place ] -> pointee place
           | _ -> None)
       | ("std::mem" | "mem"), ("swap" | "forget") ->
           Some (Prim Sa_types.Void)
       | ("std::thread" | "thread"), "available_parallelism" ->
           Some
             (Generic_ty
                ( "Result",
                  [ Struct_ty "__SlaNonZeroUsize";
                    Struct_ty "__SlaIoError" ] ))
       | ("std::time::Instant" | "time::Instant" | "Instant"), "now" ->
           Some (Struct_ty "__SlaInstant")
       | ( ("std::time::SystemTime" | "time::SystemTime"
           | "SystemTime"),
           ("now" | "default") )
       | ("std::time" | "time"), "UNIX_EPOCH" ->
           (* shardP: wall-clock surface (see Sla_async). *)
           Some (Struct_ty "__SlaSystemTime")
       | ("std::time::Duration" | "time::Duration" | "Duration"), _ ->
           Some (Struct_ty "__SlaDuration")
       | ( ( "std::net::TcpStream" | "net::TcpStream"
           | "TcpStream" ),
           ("connect" | "connect_str" | "connect_timeout"
           | "connect_timeout_str") ) ->
           (* shardJ: modelled std::net assoc constructors
              (see Sla_async [rw_assoc] / io runtime).  The
              generated [__SlaNet*] spellings fall through
              to the impl method's own return type below. *)
           Some
             (Enum_ty
                (register_res ctx
                   (Struct_ty "__SlaNetTcpStream")
                   (Struct_ty "__SlaIoError")))
       | ( ( "std::net::TcpListener" | "net::TcpListener"
           | "TcpListener" ),
           ("bind" | "bind_str") ) ->
           Some
             (Enum_ty
                (register_res ctx
                   (Struct_ty "__SlaNetTcpListener")
                   (Struct_ty "__SlaIoError")))
       | ( ( "std::net::UdpSocket" | "net::UdpSocket"
           | "UdpSocket" ),
           ("bind" | "bind_str") ) ->
           Some
             (Enum_ty
                (register_res ctx
                   (Struct_ty "__SlaNetUdpSocket")
                   (Struct_ty "__SlaIoError")))
       | ( ( "std::net::TcpStream" | "net::TcpStream"
           | "TcpStream" ),
           "from_raw_fd" ) ->
           Some (Struct_ty "__SlaNetTcpStream")
       | ( ( "std::net::TcpListener" | "net::TcpListener"
           | "TcpListener" ),
           "from_raw_fd" ) ->
           Some (Struct_ty "__SlaNetTcpListener")
       | ( ( "std::net::UdpSocket" | "net::UdpSocket"
           | "UdpSocket" ),
           "from_raw_fd" ) ->
           Some (Struct_ty "__SlaNetUdpSocket")
       | ( ( "std::net::SocketAddr" | "net::SocketAddr"
           | "SocketAddr" | "__SlaNetSocketAddr" ),
           "new" ) ->
           Some (Struct_ty "__SlaNetSocketAddr")
       | ( ( "std::net::Ipv4Addr" | "net::Ipv4Addr"
           | "Ipv4Addr" | "__SlaNetIpv4Addr" ),
           _ ) ->
           Some (Struct_ty "__SlaNetIpv4Addr")
       | ( ( "std::net::Ipv6Addr" | "net::Ipv6Addr"
           | "Ipv6Addr" | "__SlaNetIpv6Addr" ),
           _ ) ->
           Some (Struct_ty "__SlaNetIpv6Addr")
       | ( ("std::net::Shutdown" | "net::Shutdown" | "Shutdown"),
           _ ) ->
           Some (Enum_ty "__SlaNetShutdown")
       | ( ("std::net::IpAddr" | "net::IpAddr" | "IpAddr"), _ ) ->
           Some (Enum_ty "__Rt2saIpAddr")
       | ( ("std::fs" | "fs"),
           ( "read" | "read_to_string" | "metadata"
           | "symlink_metadata" | "canonicalize" | "read_link"
           | "read_dir" | "exists" | "create_dir"
           | "create_dir_all" | "remove_file" | "remove_dir"
           | "remove_dir_all" | "rename" | "hard_link"
           | "copy" | "write" | "set_permissions" as mname) )
         when Sla_error.is_rattle_compat () ->
           (* shardO: modelled std::fs free functions (see
              Sla_async [rw_assoc] / io runtime); the
              rewritten [__sla_fs_*_bytes] call carries the
              same type, this arm covers inference before
              the rewrite (annotations, scrutinees). *)
           let ok_ty =
             match mname with
             | "read" -> Vec_ty (Prim Sa_types.U8)
             | "read_to_string" -> Prim Sa_types.Ptr
             | "metadata" | "symlink_metadata" ->
                 Struct_ty "__SlaFsMetadata"
             | "canonicalize" | "read_link" ->
                 Struct_ty "__SlaPathBuf"
             | "read_dir" -> Struct_ty "__SlaFsReadDir"
             | "exists" -> Prim Sa_types.I1
             | "copy" -> Prim Sa_types.U64
             | _ -> Prim Sa_types.Void
           in
           Some
             (Enum_ty
                (register_res ctx ok_ty
                   (Struct_ty "__SlaIoError")))
       | ( ("std::fs::File" | "fs::File" | "File"),
           ("open" | "create") )
         when Sla_error.is_rattle_compat ()
              && not (Hashtbl.mem ctx.plain_structs "File")
              && not (Hashtbl.mem ctx.plain_enums "File") ->
           Some
             (Enum_ty
                (register_res ctx
                   (Struct_ty "__SlaIoFile")
                   (Struct_ty "__SlaIoError")))
       | (("std::fs::File" | "fs::File" | "File"), "options")
         when Sla_error.is_rattle_compat ()
              && not (Hashtbl.mem ctx.plain_structs "File")
              && not (Hashtbl.mem ctx.plain_enums "File") ->
           Some (Struct_ty "__SlaIoOpenOptions")
       | ( ("std::fs::File" | "fs::File" | "File"),
           "from_raw_fd" )
         when Sla_error.is_rattle_compat ()
              && not (Hashtbl.mem ctx.plain_structs "File")
              && not (Hashtbl.mem ctx.plain_enums "File") ->
           Some (Struct_ty "__SlaIoFile")
       | ( ("std::fs::OpenOptions" | "fs::OpenOptions"
           | "OpenOptions"),
           "new" )
         when Sla_error.is_rattle_compat ()
              && not
                   (Hashtbl.mem ctx.plain_structs
                      "OpenOptions")
              && not
                   (Hashtbl.mem ctx.plain_enums "OpenOptions") ->
           Some (Struct_ty "__SlaIoOpenOptions")
       | ( ("std::io::SeekFrom" | "io::SeekFrom" | "SeekFrom"),
           _ )
         when Sla_error.is_rattle_compat () ->
           Some (Enum_ty "__SlaIoSeekFrom")
       | ( ("std::time::SystemTime" | "time::SystemTime"
           | "SystemTime"),
           _ )
         when Sla_error.is_rattle_compat () ->
           Some (Struct_ty "__SlaSystemTime")
       | (("std::path::Path" | "path::Path" | "Path"), "new")
         when Sla_error.is_rattle_compat () ->
           Some (Struct_ty "__SlaPathBuf")
       | (("std::os::unix::fs" | "os::unix::fs"), "symlink")
         when Sla_error.is_rattle_compat () ->
           Some
             (Enum_ty
                (register_res ctx (Prim Sa_types.Void)
                   (Struct_ty "__SlaIoError")))
       | (("std::thread" | "thread"), "sleep") | (("std::process" | "process"), "exit") ->
           Some (Prim Sa_types.Void)
       | (("std::thread" | "thread"), "yield_now")
         when Sla_error.is_rattle_compat () ->
           Some (Prim Sa_types.Void)
       | (("std::process" | "process"), "id")
         when Sla_error.is_rattle_compat () ->
           (* shardR: std::process modelled surface (see
              Sla_async [rw_assoc] / io runtime). *)
           Some (Prim Sa_types.U32)
       | (("std::process" | "process"), "abort")
         when Sla_error.is_rattle_compat () ->
           Some (Prim Sa_types.Void)
       | ( ( "std::process::Command" | "process::Command"
           | "Command" ),
           "new" )
         when Sla_error.is_rattle_compat ()
              && not (Hashtbl.mem ctx.plain_structs "Command")
              && not (Hashtbl.mem ctx.plain_enums "Command") ->
           Some (Struct_ty "__SlaProcCommand")
       | ( ( "std::process::Stdio" | "process::Stdio" | "Stdio" ),
           _ )
         when Sla_error.is_rattle_compat ()
              && not (Hashtbl.mem ctx.plain_structs "Stdio")
              && not (Hashtbl.mem ctx.plain_enums "Stdio") ->
           Some (Struct_ty "__SlaProcStdio")
       | ( ( "std::process::ExitCode" | "process::ExitCode"
           | "ExitCode" ),
           _ )
         when Sla_error.is_rattle_compat ()
              && not (Hashtbl.mem ctx.plain_structs "ExitCode")
              && not (Hashtbl.mem ctx.plain_enums "ExitCode") ->
           Some (Struct_ty "__SlaProcExitCode")
       | ("std::env" | "env"), "args" ->
           Some (Vec_ty (Prim Sa_types.Ptr))
       | ("std::env" | "env"), "var" ->
           (* shardE: std::env modelled surface (see
              Sla_async [rw_assoc] / io runtime). *)
           Some
             (Generic_ty
                ("Result", [ Prim Sa_types.Ptr; Enum_ty "__SlaVarError" ]))
       | ("std::env" | "env"), "var_os" ->
           Some
             (Generic_ty ("Option", [ Struct_ty "__SlaOsString" ]))
       | ("std::env" | "env"), ("current_exe" | "current_dir") ->
           Some
             (Generic_ty
                ( "Result",
                  [ Struct_ty "__SlaPathBuf";
                    Struct_ty "__SlaIoError" ] ))
       | ("std::env" | "env"), "temp_dir" ->
           Some (Struct_ty "__SlaPathBuf")
       | ("std::env" | "env"), "home_dir" ->
           Some
             (Generic_ty ("Option", [ Struct_ty "__SlaPathBuf" ]))
       | ("std::env::consts" | "env::consts"), _ ->
           Some (Prim Sa_types.Ptr)
       | ("std::env::VarError" | "env::VarError"), _ ->
           Some (Enum_ty "__SlaVarError")
       | ( "std::path::PathBuf" | "path::PathBuf" | "PathBuf" ), _ ->
           Some (Struct_ty "__SlaPathBuf")
       | ( "std::ffi::OsString" | "ffi::OsString" | "OsString" ), _ ->
           Some (Struct_ty "__SlaOsString")
       | ( ( "i8" | "i16" | "i32" | "i64" | "u8" | "u16" | "u32"
           | "u64" ),
           "from_str_radix" )
         when Sla_error.is_rattle_compat () ->
           (* shardBU: [<int>::from_str_radix(s, radix)] is
              [Result<T, ParseIntError>] (see Sla_async
              [rw_assoc] / io runtime); [isize]/[usize]
              normalise to [i64]/[u64] above.  This arm
              names the scrutinee type before the async
              rewrite (sq.sla:10820 [if let Ok(cp) =
              i64::from_str_radix(..)] and the [.ok()]
              shapes at 11776/12515). *)
           let prim =
             match tname with
             | "i8" -> Sa_types.I8
             | "i16" -> Sa_types.I16
             | "i32" -> Sa_types.I32
             | "i64" -> Sa_types.I64
             | "u8" -> Sa_types.U8
             | "u16" -> Sa_types.U16
             | "u32" -> Sa_types.U32
             | _ -> Sa_types.U64
           in
           Some
             (Enum_ty
                (register_res ctx (Prim prim)
                   (Struct_ty "__SlaParseIntError")))
       | ( ( "std::num::IntErrorKind" | "num::IntErrorKind"
           | "core::num::IntErrorKind" | "IntErrorKind" ),
           _ )
         when Sla_error.is_rattle_compat ()
              && (tname <> "IntErrorKind"
                  || (not
                        (Hashtbl.mem ctx.plain_structs
                           "IntErrorKind")
                      && not
                           (Hashtbl.mem ctx.plain_enums
                              "IntErrorKind"))) ->
           Some (Enum_ty "__SlaIntErrorKind")
       | ( ("std::ffi::CString" | "ffi::CString" | "CString"),
           "new" )
         when Sla_error.is_rattle_compat ()
              && (tname <> "CString"
                  || (not (Hashtbl.mem ctx.plain_structs "CString")
                      && not (Hashtbl.mem ctx.plain_enums "CString"))) ->
           (* shardBM: modelled std::ffi C-string surface
              (see Sla_async [rw_assoc] / io runtime).
              [CString::new] is [Result<CString, NulError>];
              this arm names the scrutinee type before the
              async rewrite (and for programs that reach
              mono with the assoc form intact). *)
           Some
             (Enum_ty
                (register_res ctx (Struct_ty "__SlaCString")
                   (Struct_ty "__SlaNulError")))
       | ( ("std::ffi::CString" | "ffi::CString" | "CString"),
           ("from_vec_unchecked" | "from_raw") )
         when Sla_error.is_rattle_compat ()
              && (tname <> "CString"
                  || (not (Hashtbl.mem ctx.plain_structs "CString")
                      && not (Hashtbl.mem ctx.plain_enums "CString"))) ->
           Some (Struct_ty "__SlaCString")
       | ( ("std::ffi::CStr" | "ffi::CStr" | "CStr"),
           "from_bytes_with_nul" )
         when Sla_error.is_rattle_compat ()
              && (tname <> "CStr"
                  || (not (Hashtbl.mem ctx.plain_structs "CStr")
                      && not (Hashtbl.mem ctx.plain_enums "CStr"))) ->
           Some
             (Enum_ty
                (register_res ctx (Struct_ty "__SlaCStr")
                   (Struct_ty "__SlaFromBytesWithNulError")))
       | ( ("std::ffi::CStr" | "ffi::CStr" | "CStr"),
           "from_bytes_until_nul" )
         when Sla_error.is_rattle_compat ()
              && (tname <> "CStr"
                  || (not (Hashtbl.mem ctx.plain_structs "CStr")
                      && not (Hashtbl.mem ctx.plain_enums "CStr"))) ->
           Some
             (Enum_ty
                (register_res ctx (Struct_ty "__SlaCStr")
                   (Struct_ty "__SlaFromBytesUntilNulError")))
       | ( ("std::ffi::CStr" | "ffi::CStr" | "CStr"),
           ("from_ptr" | "from_bytes_with_nul_unchecked") )
         when Sla_error.is_rattle_compat ()
              && (tname <> "CStr"
                  || (not (Hashtbl.mem ctx.plain_structs "CStr")
                      && not (Hashtbl.mem ctx.plain_enums "CStr"))) ->
           Some (Struct_ty "__SlaCStr")
       | ("std::thread" | "thread"), "scope" -> (
           (* serial downgrade: the scope result is the
              closure body result *)
           match args with
           | [ { edesc = Closure ([ p ], cret, body); _ } ] -> (
               match closure_ret_ann ctx subst e.espan cret with
               | Some _ as t -> t
               | None ->
                   infer_ty ctx subst
                     ((p.cpname, Struct_ty "__SlaThreadScope")
                      :: env)
                     body)
           | _ -> None)
       | ( "std::os::linux" | "os::linux" | "linux" | "std::os"
         | "os" ),
         "fstat" ->
           Some (Prim Sa_types.I32)
       | "String", ("new" | "with_capacity" | "from") ->
           Some (Prim Sa_types.Ptr)
       | "String", "from_utf8_lossy"
         when Sla_error.is_rattle_compat () ->
           (* shardAD (L6): [Cow<str>] modelled as the owned
              lossy [String] (prelude [__sla_utf8_lossy]);
              [into_owned] on it is the identity below. *)
           Some (Prim Sa_types.Ptr)
       | "Bytes", ("new" | "with_capacity" | "from")
         when not (Hashtbl.mem ctx.plain_structs "Bytes")
              && not (Hashtbl.mem ctx.plain_enums "Bytes") ->
           (* gapfix-d: bare Bytes constructors yield the
              Vec<u8> carrier (sla_lower). *)
           Some (Vec_ty (Prim Sa_types.U8))
       | "GrowVec", "from"
         when not (Hashtbl.mem ctx.plain_structs "GrowVec")
              && not (Hashtbl.mem ctx.plain_enums "GrowVec") -> (
           match args with
           | [ { edesc = Array_lit (first :: _); _ } ] -> (
               match infer_ty ctx subst env first with
               | Some elem -> Some (Vec_ty elem)
               | None -> None)
           | _ -> None)
       | ( ("std::str" | "str" | "String"),
           ("from_utf8" | "from_utf8_unchecked") ) ->
           Some
             (Enum_ty
                (register_res ctx (Prim Sa_types.Ptr)
                   (Struct_ty "__SlaUtf8Error")))
       | "MaybeNan", "new" -> (
           match args with
           | [ a ] -> infer_ty ctx subst env a
           | _ -> None)
       | "ManuallyDrop", ("new" | "into_inner") -> (
           match args with
           | [ a ] -> infer_ty ctx subst env a
           | _ -> None)
       | _, ("splat" | "from_array")
         when simd_lane_ty tname <> None ->
           Some (Struct_ty tname)
       | _, "new" when atomic_prim_of_name tname <> None ->
           Some (Struct_ty tname)
       | "Ordering",
         ("Relaxed" | "Acquire" | "Release" | "AcqRel" | "SeqCst") ->
           (* Z1: only the atomic spellings are the dummy u64
              tag; [Ordering::less()] etc. are the cmp.sla
              struct's associated functions. *)
           Some (Prim Sa_types.U64)
       | ("u128" | "i128"),
         ("MAX" | "MIN" | "from_le_bytes" | "from_be_bytes") ->
           Some (Struct_ty tname)
       | ("char" | "u32"), ("from_u32" | "from_digit") ->
           (* shardX: Option<char> (char normalised to u32 in
              this infer path; the written form is preserved
              by the rewrite below). *)
           Some (Enum_ty (register_opt ctx (Prim Sa_types.U32)))
       | "f64", "from_bits" -> Some (Prim Sa_types.F64)
       | "f32", "from_bits" -> Some (Prim Sa_types.F32)
       | "f64", "to_bits" -> Some (Prim Sa_types.U64)
       | "f32", "to_bits" -> Some (Prim Sa_types.U32)
       | _ -> (
      match Hashtbl.find_opt ctx.methods (tname, mname) with
       | Some (f, _) -> Some f.ret_ty
       | None ->
           (* cl2-16: a primitive inherent method used as an
              associated call ([u8::is_ascii_lowercase(&b)],
              the fn-path combinator argument the parser wraps
              as a closure) returns the method's result type;
              user impl methods above take precedence. *)
           (match slabob_prim_of_name tname with
            | Some t -> slabob_prim_method_ret ctx t mname
            | None -> None)
           |> (function
                | Some _ as hit -> hit
                | None ->
           (* Slabob P0-D: primitive associated consts and
              [from] ([u32::MAX], [f64::INFINITY],
              [f64::from(x)]). *)
           if
             (match slabob_prim_of_name tname with
              | Some _ ->
                  List.mem mname
                    [ "MAX"; "MIN"; "INFINITY"; "NEG_INFINITY";
                      "NAN"; "EPSILON"; "MIN_POSITIVE"; "from";
                      "from_le_bytes"; "from_be_bytes";
                      "REPLACEMENT_CHARACTER" ]
              | None -> false)
           then
             Some (Prim (Option.get (slabob_prim_of_name tname)))
           else if
             (* Builtin [Box] (unit 21 S2a2), only when no user
                type named [Box] claims the name. *)
             tname = "Box"
             && not (Hashtbl.mem ctx.gstructs "Box")
             && not (Hashtbl.mem ctx.plain_structs "Box")
             && not (Hashtbl.mem ctx.plain_enums "Box")
           then
             (match (mname, args) with
              | "new", [ v ] ->
                  (match infer_ty ctx subst env v with
                   | Some elem -> Some (Box_ty elem)
                   | None -> None)
              | "into_raw", [ _ ] -> Some (Prim Sa_types.U64)
              | _ -> None)
           else if
             (tname = "RefCell" || tname = "Cell")
             && not (Hashtbl.mem ctx.gstructs tname)
             && not (Hashtbl.mem ctx.plain_structs tname)
             && not (Hashtbl.mem ctx.plain_enums tname)
           then
             (* shardV: qualified receiver forms infer from
                the receiver argument's element type. *)
             let recv_elem v =
               match infer_ty ctx subst env v with
               | Some (Refcell_ty elem)
               | Some (Ref_ty (Refcell_ty elem))
               | Some (Mut_ref_ty (Refcell_ty elem)) -> Some elem
               | _ -> None
             in
             (match (mname, args) with
              | "new", [ v ] ->
                  (match infer_ty ctx subst env v with
                   | Some elem -> Some (Refcell_ty elem)
                   | None -> None)
              | "borrow", [ v ] ->
                  Option.map
                    (fun elem -> Ref_ty elem) (recv_elem v)
              | ("borrow_mut" | "get_mut"), [ v ] ->
                  Option.map
                    (fun elem -> Mut_ref_ty elem) (recv_elem v)
              | "try_borrow", [ v ] ->
                  Option.map
                    (fun elem ->
                       Enum_ty
                         (register_res ctx (Ref_ty elem)
                            (Struct_ty "__SlaBorrowError")))
                    (recv_elem v)
              | "try_borrow_mut", [ v ] ->
                  Option.map
                    (fun elem ->
                       Enum_ty
                         (register_res ctx (Mut_ref_ty elem)
                            (Struct_ty "__SlaBorrowMutError")))
                    (recv_elem v)
              | ("get" | "take" | "into_inner"), [ v ] ->
                  recv_elem v
              | "replace", [ v; _ ] -> recv_elem v
              | ("set" | "swap"), _ ->
                  Some (Prim Sa_types.Void)
              | _ -> None)
           else if
             (tname = "Rc" || tname = "Arc"
             || tname = "std::rc::Rc" || tname = "std::sync::Arc")
             && not (Hashtbl.mem ctx.gstructs tname)
             && not (Hashtbl.mem ctx.plain_structs tname)
             && not (Hashtbl.mem ctx.plain_enums tname)
           then
             (match (mname, args) with
              | "new", [ v ] ->
                  (match infer_ty ctx subst env v with
                   | Some elem ->
                       (* shardY: a closure payload stores
                          as [Box<dyn Fn(..)>] *)
                       let elem =
                         match elem with
                         | Closure_ty _ -> Box_ty elem
                         | _ -> elem
                       in
                       Some
                         (Rc_ty
                            ( (if
                                 tname = "Rc"
                                 || tname = "std::rc::Rc"
                               then Rc
                               else Arc),
                              elem ))
                   | None -> None)
              | "try_unwrap", [ v ]
                when Sla_error.is_rattle_compat () -> (
                  match infer_ty ctx subst env v with
                  | Some (Rc_ty (_, elem) as handle) ->
                      Some
                        (Enum_ty (register_res ctx elem handle))
                  | _ -> None)
              | "get_mut", [ v ]
                when Sla_error.is_rattle_compat () -> (
                  (* cl2-16: [Arc::get_mut(&mut arc)] (direct
                     and as the fn-path argument of
                     [and_then(Arc::get_mut)]) yields
                     [Option<&mut T>]. *)
                  match infer_ty ctx subst env v with
                  | Some
                      ( Rc_ty (_, elem)
                      | Ref_ty (Rc_ty (_, elem))
                      | Mut_ref_ty (Rc_ty (_, elem)) ) ->
                      Some
                        (Enum_ty
                           (register_opt ctx (Mut_ref_ty elem)))
                  | _ -> None)
              | _ -> None)
           else None))))
  | Binary (op, a, b) ->
      (match op with
       | Eq | Ne | Lt | Le | Gt | Ge | And | Or -> Some (Prim Sa_types.I1)
       | _ -> (
           (* slabob P0-E: operator trait dispatch result *)
           let opname =
             match op with
             | Add -> Some "op_add"
             | Sub -> Some "op_sub"
             | Mul -> Some "op_mul"
             | Div -> Some "op_div"
             | Rem -> Some "op_rem"
             | _ -> None
           in
           match (opname, infer_ty ctx subst env a) with
           | Some opname, Some (Struct_ty tname | Enum_ty tname) -> (
               let rhs_tag =
                 match infer_ty ctx subst env b with
                 | Some (Struct_ty n) when n = tname -> ""
                 | Some (Prim Sa_types.F64) -> "__f64"
                 | Some (Prim Sa_types.F32) -> "__f32"
                 | Some (Prim Sa_types.I64) -> "__i64"
                 | Some (Prim Sa_types.I32) -> "__i32"
                 | Some (Struct_ty n) -> "__" ^ n
                 | _ -> ""
               in
               match
                 Hashtbl.find_opt ctx.methods
                   (tname, opname ^ rhs_tag)
               with
               | Some (f, _) -> Some f.ret_ty
               | None -> (
                   match Hashtbl.find_opt ctx.methods (tname, opname) with
                   | Some (f, _) -> Some f.ret_ty
                   | None -> infer_ty ctx subst env a))
           | Some opname, Some (Prim Sa_types.F64) -> (
               let rhs_tag =
                 match infer_ty ctx subst env b with
                 | Some (Struct_ty n | Enum_ty n) -> "__" ^ n
                 | _ -> ""
               in
               match
                 (match
                    Hashtbl.find_opt ctx.fn_sigs
                      ("__slabob_op__f64__" ^ opname ^ rhs_tag)
                  with
                  | Some _ as hit -> hit
                  | None ->
                      Hashtbl.find_opt ctx.fn_sigs
                        ("__slabob_op__f64__" ^ opname))
               with
               | Some f -> Some f.ret_ty
               | None -> Some (Prim Sa_types.F64))
           | _ ->
           (* Ref-iteration arithmetic (bob cli read_image
              [for c in &im.raw { a.raw.put((c >> 24) * ..) }]):
              [c : &u32] auto-derefs for Copy prim operands, so
              the arithmetic result is the prim value type, not
              [&u32] (which the generic [put] argument check
              then rejected against its bound [u32]). *)
           let deref_prim = function
             | Ref_ty (Prim _ as p) | Mut_ref_ty (Prim _ as p) -> p
             | t -> t
           in
           (match (infer_ty ctx subst env a, infer_ty ctx subst env b) with
            | Some ta, Some tb ->
                if is_int_lit a && not (is_int_lit b) then
                  Some (deref_prim tb)
                else if is_int_lit b && not (is_int_lit a) then
                  Some (deref_prim ta)
                else Some (deref_prim ta)
            | Some t, None -> Some (deref_prim t)
            | None, Some t -> Some (deref_prim t)
            | None, None -> None)))
  | Unary (Not, _) -> Some (Prim Sa_types.I1)
  | Unary (_, e') -> (
      match infer_ty ctx subst env e' with
      | Some (Ref_ty (Prim _ as p)) | Some (Mut_ref_ty (Prim _ as p)) ->
          Some p
      | t -> t)
  | Borrow e' -> infer_ty ctx subst env e'
  | Await e' ->
      (match infer_ty ctx subst env e' with
       | Some (Future_ty elem) -> Some elem
       | _ -> None)
  | Deref e' ->
      (match infer_ty ctx subst env e' with
       | Some (Box_ty elem) | Some (Refcell_ty elem)
       | Some (Rc_ty (_, elem)) | Some (Ref_ty elem) | Some (Mut_ref_ty elem) -> Some elem
       | Some Raw_ptr -> None
       | t -> t)
  | Try e' ->
      (* The payload type is not recoverable from the
         monomorphized enum name alone; instantiation
         inference falls back to the expected type. *)
      (match infer_ty ctx subst env e' with
       | Some ty ->
           (match opt_payload_of ctx ty with
            | Some payload -> Some payload
            | None ->
                (match res_payloads_of ctx ty with
                 | Some (ok_ty, _) -> Some ok_ty
                 | None -> None))
       | None -> None)
  | Ref e' | Ref_mut e'
    when (match e'.edesc with
          | Call ("__str_slice", _) -> true
          | _ -> false) ->
      (* slabob r8c GHA fix round 2: [&stat[..16]] is the
         slice value itself, not a borrow of a slice. *)
      infer_ty ctx subst env e'
  | Ref e' ->
      (match infer_ty ctx subst env e' with
       | Some t -> Some (Ref_ty t)
       | None -> None)
  | Ref_mut e' ->
      (match infer_ty ctx subst env e' with
       | Some t -> Some (Mut_ref_ty t)
       | None -> None)
  | Unsafe_expr b -> block_tail_ty ctx subst env b
  | If_expr (_, then_b, else_b) ->
      (match block_tail_ty ctx subst env then_b with
       | Some _ as t -> t
       | None ->
           (match else_b with
            | Some b -> block_tail_ty ctx subst env b
            | None -> None))
  | Match_expr (scrut, arms) ->
      let sty = infer_ty ctx subst env scrut in
      let rec first = function
        | [] -> None
        | (arm : match_arm) :: rest ->
            let env' = arm_env ctx subst env sty arm in
            (match block_tail_ty ctx subst env' arm.body with
             | Some _ as t -> t
             | None -> first rest)
      in
      first arms
  | Switch_expr _ -> Some (Prim Sa_types.Void)
  | Cast (_, ty) -> Some (resolve_ty ctx subst e.espan ty)
  | Array_lit elems ->
      (match elems with
       | [] -> None
       | first :: _ -> (
           (* slabob r8c GHA fix round 3: a heterogeneous
              tuple literal is the generated tuple struct,
              not an array of its first element type.  This
              must live in mono, not only in the async
              transform: a program with no async/Mutex/io
              surface (Box::new((String::from(..), 40)))
              skips that transform entirely, so the payload
              reached lowering as an array expecting the
              [40] to be a string.  Same predicate as the
              heterogeneous tuple-let: rattle-only, and a
              literal one element type fits (numeric
              literals adopting it) stays an array. *)
           let tys =
             List.map
               (fun el ->
                  try infer_ty ctx subst env el with _ -> None)
               elems
           in
           (* shardAA: an array of heterogeneous tuples
              ([[(10i64, Some(20i64), 5i64), (10, None, 8)]],
              ococrt media_limit driver) is an array whose
              element is the first tuple's struct type, not
              a tuple of the element literals (the second
              tuple alone infers as [i32; 3] through its
              [None] default).  shardAP: homogeneous tuples
              too ([[("\"", "\""), ("'", "'")]], goal
              unquote pairs) -- the element otherwise infers
              as a fixed array and [pairs.iter()] materialises
              a rejected [Vec<[ptr; 2]>]. *)
           let array_of_tuples =
             if not (Sla_error.is_rattle_compat ()) then None
             else
               match elems with
               | { edesc = Array_lit first_fields; _ } :: _
                 when List.length first_fields >= 2
                      && List.for_all
                           (fun el ->
                              match el.edesc with
                              | Array_lit fs ->
                                  List.length fs
                                  = List.length first_fields
                              | _ -> false)
                           elems -> (
                   let ftys =
                     List.map
                       (fun el ->
                          try infer_ty ctx subst env el
                          with _ -> None)
                       first_fields
                   in
                   if List.for_all Option.is_some ftys then
                     Some
                       (Array_ty
                          ( Struct_ty
                              (register_tuple ctx
                                 (List.filter_map Fun.id ftys)),
                            List.length elems ))
                   else None)
               | _ -> None
           in
           match array_of_tuples with
           | Some _ as t -> t
           | None ->
           if
             Sla_error.is_rattle_compat ()
             && List.length elems >= 2
             && List.for_all Option.is_some tys
             && (let ts = List.filter_map Fun.id tys in
                 List.exists (fun t -> t <> List.hd ts) ts
                 && not
                      (List.exists
                         (fun t ->
                            List.for_all2
                              (fun el et ->
                                 et = t
                                 || (match el.edesc with
                                     | Int_lit _ ->
                                         is_integer_class_ty t
                                     | Float_lit _ ->
                                         is_float_class_ty t
                                     | _ -> false))
                              elems ts)
                         ts))
           then
             Some
               (Struct_ty
                  (register_tuple ctx
                     (List.filter_map Fun.id tys)))
           else
             (* shardAP: a literal that reads as an array
                through numeric-literal adoption ([(1, byte)]
                with [byte: i64], goal code_points) takes
                the adopted element type, not the first
                element's literal default ([i32]); the [i32]
                array type made the nested else-if branch
                lower as a pair against an array home. *)
             let adopted =
               if List.for_all Option.is_some tys then
                 let ts = List.filter_map Fun.id tys in
                 List.find_opt
                   (fun t ->
                      List.for_all2
                        (fun el et ->
                           et = t
                           || (match el.edesc with
                               | Int_lit _ ->
                                   is_integer_class_ty t
                               | Float_lit _ ->
                                   is_float_class_ty t
                               | _ -> false))
                        elems ts)
                   ts
               else None
             in
             match adopted with
             | Some elem ->
                 Some (Array_ty (elem, List.length elems))
             | None -> (
                 match infer_ty ctx subst env first with
                 | Some elem ->
                     Some (Array_ty (elem, List.length elems))
                 | None -> None)))
  | Array_repeat (v, n) ->
      (match infer_ty ctx subst env v with
       | Some elem -> Some (Array_ty (elem, n))
       | None -> None)
  | Index (target, idx) ->
      let target_ty = infer_ty ctx subst env target in
      (match
         (let rec strip = function
            | Ref_ty t | Mut_ref_ty t | Rc_ty (_, t) | Box_ty t ->
                strip t
            | t -> t
          in
          Option.map strip target_ty)
       with
       | Some (Array_ty (elem, _)) -> Some elem
       | Some (Vec_ty elem) -> Some elem
       | Some (Slice_ty elem) -> Some elem
       | Some (Iter_ty elem) -> Some elem
       | Some (Prim Sa_types.Ptr) -> Some (Prim Sa_types.U8)
       | Some (Struct_ty "__SlaFsReadDir") ->
           (* shardO: the for-loop desugar indexes the
              modelled [ReadDir] like a collection; the
              element is the iterator item. *)
           Some
             (Enum_ty
                (register_res ctx
                   (Struct_ty "__SlaFsDirEntry")
                   (Struct_ty "__SlaIoError")))
       | Some (Struct_ty name) -> (
           (* slabob P0-C: [pair[i]] / [arr[i]] over the
              generated numeric-field structs.
              shardAP: indexing a borrowed pair/struct binds a
              borrowed field ([find(..).map(|(_, v)| v)] over
              [&(String, Json)] is [Option<&Json>], goal
              json_find); the owned field type made mono
              register [Option<Json>] while the [None] arm
              took the declared [Option<&Json>].  Only
              aggregate fields wrap: a [String] field already
              rides the borrow pair ([Prim Ptr]), an
              already-borrowed field stays as written, and a
              scalar [&i64] payload has no working lowering
              (probe p3 segfaulted), so scalars keep the
              owned type and the loud mismatch.
              Epoch124 integration narrowing: only struct/Vec
              fields wrap (the AP probe shapes).  Enum/handle
              fields keep the owned copy type -- wrapping an
              [Option<String>] field made a [for (pos, cap)]
              binder [&Option<..>] and its [match cap] a
              [&&__sla_opt_ptr] scrutinee (media_limit), and
              wrapping an [Arc<Box<Mesh>>] field made
              [replace_by(&mut parts.at_mut(i).1, m)] infer
              [T = &Arc<..>] against [m: Arc<..>] (bob).
              Further narrowing: only a destructure binder
              ([let v = __sla_destrN[1]], the parser's tuple
              destructure) binds the borrowed field; a direct
              field access ([p.far(0).0], [sky.at(i).0 <= d])
              keeps the owned copy type, or every by-value
              use of a borrowed struct field (put, binary
              ops, tuple literals) mis-infers [&T] (bob). *)
           let destr_binder =
             match target.edesc with
             | Ident n ->
                 String.length n > 11
                 && String.sub n 0 11 = "__sla_destr"
             | _ -> false
           in
           let wrap_field = function
             | Some ((Struct_ty _ | Vec_ty _) as t)
               when Sla_error.is_rattle_compat ()
                    && destr_binder -> (
                 match target_ty with
                 | Some (Ref_ty (Struct_ty _)) -> Some (Ref_ty t)
                 | Some (Mut_ref_ty (Struct_ty _)) ->
                     Some (Mut_ref_ty t)
                 | _ -> Some t)
             | other -> other
           in
           match idx.edesc with
           | Int_lit (lexeme, _) -> (
               match struct_fields_of ctx name with
               | Some fields ->
                   wrap_field (List.assoc_opt lexeme fields)
               | None -> None)
           | _ -> (
               match struct_fields_of ctx name with
               | Some ((_, t) :: rest)
                 when List.for_all (fun (_, ft) -> ft = t) rest ->
                   wrap_field (Some t)
               | _ -> None))
       | _ -> None)
  | Opt_chain (recv, ph, template) ->
      (* Optional chaining (2026-12-24): the template type
         over the unwrapped payload, wrapped in [Option]
         unless it already is one (flattening) or is void. *)
      (match infer_ty ctx subst env recv with
       | Some rty -> (
           match opt_payload_of ctx rty with
           | Some payload -> (
               match
                 infer_ty ctx subst ((ph, payload) :: env) template
               with
               | Some (Prim Sa_types.Void) -> Some (Prim Sa_types.Void)
               | Some t when opt_payload_of ctx t <> None -> Some t
               | Some t ->
                   if ctx.user_option then None
                   else Some (Enum_ty (register_opt ctx t))
               | None -> None)
           | None -> None)
       | None -> None)
  | Nullish (lhs, rhs) ->
      (match infer_ty ctx subst env lhs with
       | Some lty -> (
           match opt_payload_of ctx lty with
           | Some payload -> (
               match rhs.edesc with
               | None_ctor | Some_ctor _ -> Some lty
               | _ -> (
                   match infer_ty ctx subst env rhs with
                   | Some t when t = lty -> Some lty
                   | _ -> Some payload))
           | None -> None)
       | None -> None)
  | Closure (params, cret, body) ->
      let ptys = closure_param_tys ctx subst env params None in
      let env' =
        List.map2 (fun (p : closure_param) t -> (p.cpname, t)) params ptys
        @ env
      in
      (* shardM2: a written return annotation is the result
         type (it names the [None]/[Err] payload the body
         alone cannot). *)
      let ret =
        match closure_ret_ann ctx subst e.espan cret with
        | Some t -> t
        | None -> (
            match infer_ty ctx subst env' body with
            | Some t -> t
            | None -> Prim Sa_types.I32)
      in
      Some (Closure_ty (ptys, ret))
  | Go_spawn _ -> Some (Prim Sa_types.U64)
  | Apply (callee, args) ->
      (match callee.edesc with
       | Closure (params, cret, body) ->
           (match closure_ret_ann ctx subst e.espan cret with
            | Some _ as t -> t
            | None ->
                let ptys =
                  closure_param_tys ctx subst env params (Some args)
                in
                let env' =
                  List.map2
                    (fun (p : closure_param) t -> (p.cpname, t))
                    params ptys
                  @ env
                in
                infer_ty ctx subst env' body)
       | Ident name -> (
           (* shardAA: [(replace)(..)] on a generic FnMut
              parameter -- the instantiated parameter carries a
              [Closure_ty] in env (or a dyn signature), so the
              apply result is its return type; without this a
              [match (replace)(..) { Some(..) => .. }] scrutinee
              was uninferable (ococrt media_limit
              replace_media). *)
           match List.assoc_opt name env with
           | Some (Closure_ty (_, ret)) -> Some ret
           | _ -> (
               match List.assoc_opt name !(ctx.dyn_subst) with
               | Some (_, ret) -> Some ret
               | None -> None))
       | _ -> (
           match
             try infer_ty ctx subst env callee with _ -> None
           with
           | Some ty -> (
               match closure_sig_of_ty ty with
               | Some (_, ret) -> Some ret
               | None -> (
                   match boxed_dyn_sig_of_ty ty with
                   | Some (_, ret) -> Some ret
                   | None -> None))
           | None -> None))

and block_tail_ty ctx subst env (b : block) : ty option =
  (* shardAC: a [let mut out = Vec::new()] accumulator is
     typed by its pushes, which may sit inside nested
     blocks/loops/closures (the translator's filter_map
     desugar pushes inside a for-in + if, qr interleave);
     scan each statement recursively, threading let
     bindings so the pushed value can be inferred. *)
  let let_ty env (s : stmt) ann value =
    match ann with
    | Some t -> Some (resolve_ty ctx subst s.sspan t)
    | None -> (
        match infer_ty ctx subst env value with
        | Some _ as t -> t
        | None -> (
            match value.edesc with
            | Int_lit _ | Unary (Neg, { edesc = Int_lit _; _ }) ->
                Some (Prim Sa_types.I64)
            | _ -> None))
  in
  let rec scan_expr env acc (e : expr) =
    match e.edesc with
    | Method_call
        ( { edesc = Ident name; _ },
          ( "push" | "push_back" | "push_front" | "put"
          | "push_within_capacity" ),
          [ v ] ) ->
        let acc =
          match try infer_ty ctx subst env v with _ -> None with
          | Some elem -> (name, elem) :: acc
          | None -> acc
        in
        scan_expr env acc v
    | Method_call
        ({ edesc = Ident name; _ }, "resize", [ _; v ]) ->
        let acc =
          match try infer_ty ctx subst env v with _ -> None with
          | Some elem -> (name, elem) :: acc
          | None -> acc
        in
        scan_expr env acc v
    | Method_call (recv, _, args) ->
        List.fold_left (scan_expr env)
          (scan_expr env acc recv) args
    | Assoc_call (_, _, args) | Call (_, args) ->
        List.fold_left (scan_expr env) acc args
    | Binary (_, a, b) | Index (a, b) | Nullish (a, b) ->
        scan_expr env (scan_expr env acc a) b
    | Unary (_, a) | Field (a, _) | Cast (a, _) | Ref a
    | Ref_mut a | Borrow a | Deref a | Try a | Await a
    | Some_ctor a | Ok_ctor a | Err_ctor a | Go_spawn (_, a)
    | Array_repeat (a, _) ->
        scan_expr env acc a
    | Array_lit elems ->
        List.fold_left (scan_expr env) acc elems
    | Struct_lit (_, fields, base) ->
        let acc =
          List.fold_left
            (fun acc (_, v) -> scan_expr env acc v)
            acc fields
        in
        (match base with
         | Some v -> scan_expr env acc v
         | None -> acc)
    | Enum_lit (_, _, fields) ->
        List.fold_left
          (fun acc (_, v) -> scan_expr env acc v)
          acc fields
    | If_expr (cond, then_b, else_b) ->
        let acc = scan_expr env acc cond in
        let acc = scan_block env acc then_b in
        (match else_b with
         | Some b -> scan_block env acc b
         | None -> acc)
    | Unsafe_expr blk -> scan_block env acc blk
    | Match_expr (scrut, arms) ->
        let acc = scan_expr env acc scrut in
        List.fold_left
          (fun acc (arm : match_arm) ->
             scan_block env acc arm.body)
          acc arms
    | Closure (params, _, body) ->
        let env =
          List.fold_left
            (fun env (p : closure_param) ->
               match p.cpty with
               | Some t ->
                   ( p.cpname,
                     resolve_ty ctx subst e.espan t )
                   :: env
               | None -> env)
            env params
        in
        scan_expr env acc body
    | Apply (f, args) ->
        List.fold_left (scan_expr env)
          (scan_expr env acc f) args
    | _ -> acc
  and scan_block env acc (blk : block) =
    let (env, acc') =
      List.fold_left
        (fun (env, acc) (s : stmt) ->
           match s.sdesc with
           | Let (name, ann, value)
           | Let_const (name, ann, value) ->
               let acc = scan_expr env acc value in
               let env =
                 match let_ty env s ann value with
                 | Some t -> (name, t) :: env
                 | None -> env
               in
               (env, acc)
           | _ -> (env, scan_stmt env acc s))
        (env, acc) blk.stmts
    in
    let acc' =
      match blk.tail with
      | Some t -> scan_expr env acc' t
      | None -> acc'
    in
    (* shardAR: pushes to a name let-bound in this block
       belong to that binding, not to an outer accumulator
       of the same name.  Nested [vec!] expansions reuse
       [__slabob_v] ([vec![vec![1]]]): the inner push
       leaked into the outer block's scan and shadowed
       the outer element type, so the outer literal
       inferred [Vec<i32>] instead of [Vec<Vec<i32>>]
       and a direct receiver ([vec![vec![..]].len()],
       [.into_iter().flatten().collect()]) was annotated
       one level too shallow.  Pushes to outer
       accumulators (the filter_map desugar) name no
       let in this block and still leak, as intended. *)
    let bound =
      List.filter_map
        (fun (s : stmt) ->
           match s.sdesc with
           | Let (name, _, _) | Let_const (name, _, _) ->
               Some name
           | _ -> None)
        blk.stmts
    in
    if bound = [] then acc'
    else
      let n_new = List.length acc' - List.length acc in
      let rec take n l =
        if n <= 0 then []
        else
          match l with
          | [] -> []
          | x :: rest -> x :: take (n - 1) rest
      in
      List.filter
        (fun (name, _) -> not (List.mem name bound))
        (take n_new acc')
      @ acc
  and scan_stmt env acc (s : stmt) =
    match s.sdesc with
    | Let (_, _, v) | Let_const (_, _, v) ->
        scan_expr env acc v
    | Expr_stmt e | Defer e -> scan_expr env acc e
    | Place_assign (place, _, v) ->
        scan_expr env (scan_expr env acc place) v
    | Return (Some e) -> scan_expr env acc e
    | Block_stmt blk | Arena_block blk -> scan_block env acc blk
    | While (cond, blk) ->
        scan_block env (scan_expr env acc cond) blk
    | For (_, lo, hi, blk) ->
        scan_block env
          (scan_expr env (scan_expr env acc lo) hi)
          blk
    | For_keys (_, recv, blk) ->
        scan_block env (scan_expr env acc recv) blk
    | _ -> acc
  in
  let env =
    List.fold_left
      (fun env (s : stmt) ->
         let pushes = scan_stmt env [] s in
         let env =
           List.fold_left
             (fun env (name, elem) ->
                (name, Vec_ty (container_elem_ty ctx elem))
                :: env)
             env (List.rev pushes)
         in
         match s.sdesc with
         | Let (name, ann, value) | Let_const (name, ann, value) ->
             (match let_ty env s ann value with
              | Some t -> (name, t) :: env
              | None -> env)
         | _ -> env)
      env b.stmts
  in
  match b.tail with
  | Some t ->
      (match infer_ty ctx subst env t with
       | Some _ as ty -> ty
       | None ->
           (match t.edesc with
            | Int_lit _
            | Unary (Neg, { edesc = Int_lit _; _ }) ->
                Some (Prim Sa_types.I64)
            | _ -> None))
  | None -> None

and closure_param_tys ctx subst env (params : closure_param list)
    (args : expr list option) : ty list =
  List.mapi
    (fun i (p : closure_param) ->
       match p.cpty with
       | Some ty -> resolve_ty ctx subst Sla_error.dummy_span ty
       | None ->
           (match args with
            | Some args when i < List.length args ->
                (* shardAA: an unannotated immediate-closure
                   parameter takes the argument's inferred type
                   whole, not just primitives -- the translator
                   mints [(|__arg| match __arg { .. })(x)] for
                   match-in-closure shapes, and downgrading an
                   enum/struct argument to i32 left every arm
                   binder undefined (ococrt media_limit
                   for_each_media). *)
                (match infer_ty ctx subst env (List.nth args i) with
                 | Some t -> t
                 | None -> Prim Sa_types.I32)
            | _ -> Prim Sa_types.I32))
    params

(* shardM2: the written closure return annotation,
   resolved (type variables substituted, [Option]/[Result]
   and aliases instantiated).  [None] when unwritten. *)
and closure_ret_ann ctx subst span (cret : ty option) : ty option =
  Option.map (resolve_ty ctx subst span) cret

(* shardM2: rewrite a closure body with [return]/[?]
   targeting the closure result type [ret] (the written
   annotation, or the combinator/apply expected type),
   restoring the enclosing function's afterwards. *)
and with_closure_ret ctx (ret : ty option) f =
  let saved = ctx.cur_ret in
  let saved_dyn = ctx.cur_dyn_ret in
  (match ret with
   | Some t ->
       ctx.cur_ret <- t;
       ctx.cur_dyn_ret <- closure_sig_of_ty t
   | None -> ());
  let r =
    try f ()
    with e ->
      ctx.cur_ret <- saved;
      ctx.cur_dyn_ret <- saved_dyn;
      raise e
  in
  ctx.cur_ret <- saved;
  ctx.cur_dyn_ret <- saved_dyn;
  r

and closure_result_ty ctx subst env name _args =
  match List.assoc_opt name env with
  | Some (Closure_ty (_, ret)) ->
      (* shardAW: a forwarded generic closure's return
         ([F: Fn(A) -> Option<B>], rt_option_bind) still
         names the type variables; resolve them. *)
      Some (resolve_ty ctx subst Sla_error.dummy_span ret)
  | _ -> None

and arm_env ctx _subst env sty (arm : match_arm) : env =
  (* shardBV: match ergonomics peel every reference layer,
     not one.  [let pair = &x] over an iterator binder
     [x: &Json] makes the scrutinee [&&Json] (sq
     json_headers [JArr(items) if items.len() == 2]);
     peeling one layer left [&Json], no pattern branch
     matched, and the binder never entered the guard/body
     environment (undefined variable 'items').  The binder
     type stays the payload type, exactly as the
     single-reference scrutinee already bound it. *)
  let rec peel = function
    | Some (Ref_ty t | Mut_ref_ty t) -> peel (Some t)
    | other -> other
  in
  let sty = peel sty in
  match (arm.pat.pdesc, sty) with
  | PSome [ b ], Some sty' ->
      (match opt_payload_of ctx sty' with
       | Some p when b <> "_" -> (b, p) :: env
       | _ -> env)
  | PEnum ("Option", "Some", [ b ]), Some sty' ->
      (match opt_payload_of ctx sty' with
       | Some p when b <> "_" -> (b, p) :: env
       | _ -> env)
  | POk [ b ], Some sty' ->
      (match res_payloads_of ctx sty' with
       | Some (t, _) when b <> "_" -> (b, t) :: env
       | _ -> env)
  | PErr [ b ], Some sty' ->
      (match res_payloads_of ctx sty' with
       | Some (_, e) when b <> "_" -> (b, e) :: env
       | _ -> env)
  | PEnum ("Result", "Ok", [ b ]), Some sty' ->
      (match res_payloads_of ctx sty' with
       | Some (t, _) when b <> "_" -> (b, t) :: env
       | _ -> env)
  | PEnum ("Result", "Err", [ b ]), Some sty' ->
      (match res_payloads_of ctx sty' with
       | Some (_, e) when b <> "_" -> (b, e) :: env
       | _ -> env)
  | PEnum (pe, pv, bindings), Some (Enum_ty ename)
    when pe = ename
         || (String.length ename > String.length pe + 2
             && String.sub ename
                  (String.length ename - String.length pe - 2)
                  (String.length pe + 2)
                = "__" ^ pe)
         || (match Hashtbl.find_opt ctx.inst_info ename with
             | Some (tname, _) -> tname = pe
             | None -> false) ->
      (match enum_variants_of ctx ename with
       | Some variants ->
           (match List.find_opt (fun (v : enum_variant) -> v.vname = pv) variants with
            | Some v ->
                (* shardAA: a renamed struct-variant binder
                   ([f: b]) is encoded [field ^ "\x00" ^ binder]
                   (as macro expansion already minted); the field
                   half selects the payload, the binder half is
                   the environment name. *)
                let binder_of b =
                  match String.index_opt b '\x00' with
                  | Some i ->
                      String.sub b (i + 1) (String.length b - i - 1)
                  | None -> b
                in
                let field_of b =
                  match String.index_opt b '\x00' with
                  | Some i -> String.sub b 0 i
                  | None -> b
                in
                if v.vtuple then begin
                  (* shardBV: more binders than payload fields
                     is a loud arity error (mirroring the
                     Some/Ok arms and lowering), not a
                     [List.fold_left2] crash. *)
                  if List.length bindings > List.length v.vfields
                  then
                    err arm.pat.pspan
                      (Printf.sprintf
                         "pattern for variant '%s' binds %d \
                          payload value(s) but the variant has \
                          %d (use _ to skip)"
                         pv (List.length bindings)
                         (List.length v.vfields));
                  List.fold_left2
                    (fun env b (_, fty) ->
                       if b = "_" then env
                       else (binder_of b, fty) :: env)
                    env
                    (bindings
                     @ List.init
                         (max 0 (List.length v.vfields - List.length bindings))
                         (fun _ -> "_"))
                    v.vfields
                end else
                  List.fold_left
                    (fun env b ->
                       (* [_] skips a field, exactly as in the
                          tuple branch above and in lowering;
                          the extended-pattern extraction mints
                          [field; _] / [_; field] patterns, so
                          rejecting [_] here broke every
                          struct-variant arm of an extended
                          match. *)
                       if b = "_" then env
                       else
                         match List.assoc_opt (field_of b) v.vfields with
                         | Some fty -> (binder_of b, fty) :: env
                         | None ->
                             err arm.pat.pspan
                               (Printf.sprintf
                                  "variant '%s' has no payload \
                                   field '%s' to bind"
                                  pv (field_of b)))
                    env bindings
            | None ->
                (* shardBV: a binder-bearing pattern naming a
                   variant the scrutinee enum does not have
                   used to bind nothing, so the guard/body
                   then reported the binder as an undefined
                   variable; name the real cause. *)
                if bindings = [] then env
                else
                  err arm.pat.pspan
                    (Printf.sprintf
                       "enum '%s' has no variant '%s'" ename
                       pv))
       | None -> env)
  | PEnum (pe, _pv, bindings), Some (Enum_ty ename)
    when bindings <> [] && pe <> "Option" && pe <> "Result" ->
      (* shardBV: same diagnostic for a pattern naming a
         different enum than the (reference-peeled)
         scrutinee; lowering already rejects this shape,
         but the unbound binder reported first. *)
      err arm.pat.pspan
        (Printf.sprintf
           "pattern names enum '%s' but the scrutinee has \
            type '%s'"
           pe ename)
  | _ -> env

(* rt2sa bob-next: iterator spine rooted at [iter_mut]
   through borrow-preserving adaptors yields [&mut elem];
   [find] on it is [Option<&mut elem>] (bob ops
   [work.iter_mut().skip(first).find(..)] then [b.put(i)]).
   Mirrors sla_lower iter_spine_mut. *)
and iter_spine_mut (e : expr) : bool =
  match e.edesc with
  | Method_call (_, "iter_mut", []) -> true
  | Method_call
      (recv, ("skip" | "take" | "rev" | "step_by" | "filter"), _) ->
      iter_spine_mut recv
  | _ -> false

(* rt2sa shardAM (L7): an iterator spine rooted at [into_iter]
   over an owned container (or at [cloned]/[copied], which
   yield owned items even off a borrowing spine) yields owned
   items, so [find] on it is [Option<elem>], not the borrowing
   [Option<&elem>] (ococrt protocol find_operation:
   [routes().into_iter().find(..)] against a declared
   [Option<Route>] return).  [root_is_borrow] decides the
   [into_iter] receiver: [&Vec]/[&[T]] into_iter yields [&T]
   and stays borrowing.  Mirrors sla_lower. *)
and iter_spine_owned root_is_borrow (e : expr) : bool =
  match e.edesc with
  | Method_call (recv, "into_iter", []) ->
      not (root_is_borrow recv)
  | Method_call (_, ("cloned" | "copied"), []) -> true
  | Method_call
      (recv, ("skip" | "take" | "rev" | "step_by" | "filter"), _) ->
      iter_spine_owned root_is_borrow recv
  | _ -> false

(* rt2sa shardAM (L7): the parser's [desugar_get_match]
   rewrites [match coll.get(i) { Some(x) => .., None => .. }]
   (and the if-let / while-let forms) into a bounds-checked
   index borrow without knowing the receiver type.  For a
   map/set receiver that is wrong: [m.get(key)] with a bare
   [&str] key (ococrt provider_packages get:
   [aliases.get(specifier)]) became [key < m.len()].  The
   desugared shape is recognisable ([__sla_get_idx] let +
   [idx < recv.len()] test + [&recv[idx]] binder let), so
   when the receiver is statically a map/set, reconstruct
   the plain match and let the ordinary map [get] lowering
   run.  Index receivers keep the parser desugar. *)
and get_match_map_repair is_map_recv (e : expr) : expr option =
  match e.edesc with
  | If_expr
      ( { edesc = Bool_lit true; _ },
        { stmts = [ { sdesc = Let (iname, None, idx); _ } ];
          tail =
            Some
              { edesc =
                  If_expr
                    ( { edesc =
                          Binary
                            ( Lt,
                              { edesc = Ident iname2; _ },
                              { edesc =
                                  Method_call (recv, "len", []);
                                _ } );
                        _ },
                      some_b,
                      Some none_b );
                _ } },
        None )
    when iname = iname2
         && String.length iname > 13
         && String.sub iname 0 13 = "__sla_get_idx"
         && is_map_recv recv ->
      let (binder, mname, rest) =
        match some_b.stmts with
        | { sdesc =
              Let
                ( binder,
                  None,
                  { edesc =
                      ( Ref
                          { edesc =
                              Index
                                ( _,
                                  { edesc = Ident iname3; _ } );
                            _ }
                      | Ref_mut
                          { edesc =
                              Index
                                ( _,
                                  { edesc = Ident iname3; _ } );
                            _ } ) as borrow;
                    _ } );
            _ }
          :: rest
          when iname3 = iname ->
            ( binder,
              (match borrow with
               | Ref_mut _ -> "get_mut"
               | _ -> "get"),
              rest )
        | _ -> ("_", "get", some_b.stmts)
      in
      Some
        { edesc =
            Match_expr
              ( { edesc = Method_call (recv, mname, [ idx ]);
                  espan = e.espan },
                [ { pat =
                      { pdesc = PSome [ binder ];
                        pspan = e.espan };
                    guard = None;
                    body = { stmts = rest; tail = some_b.tail } };
                  { pat = { pdesc = PNone; pspan = e.espan };
                    guard = None; body = none_b } ] );
          espan = e.espan }
  | _ -> None

(* shardAY: shared receiver classification for the
   statement-level map repairs below: strip borrow/owner
   wrappers off the receiver's inferred type (a
   [&HashMap<K, V>] parameter, a [Box<HashMap<..>>] field
   and an owned map local all classify alike). *)
and coll_recv_kind ctx subst env (recv : expr) =
  match try infer_ty ctx subst env recv with _ -> None with
  | Some ty ->
      let rec strip = function
        | Ref_ty t | Mut_ref_ty t | Box_ty t | Refcell_ty t
        | Rc_ty (_, t) ->
            strip t
        | t -> t
      in
      (match strip ty with
       | Map_ty (kind, _, _) -> `Map kind
       | Set_ty _ -> `Set
       | Generic_ty (("HashMap" | "BTreeMap") as n, _) ->
           (* shardAY: generic-template validation over
              [HashMap<K, V>] classifies like the concrete
              map it instantiates to. *)
           `Map (if n = "BTreeMap" then Btree else Hash)
       | Generic_ty (("HashSet" | "BTreeSet"), _) -> `Set
       | _ -> `Other)
  | None -> `Other

(* Syntactic equality of two place expressions, ignoring
   spans: the parser reuses the same receiver node in the
   desugared guard/bound and in the element index, so the
   repairs below can require both mentions to agree. *)
and place_expr_eq (a : expr) (b : expr) : bool =
  match (a.edesc, b.edesc) with
  | Ident x, Ident y -> x = y
  | Field (x, f), Field (y, g) -> f = g && place_expr_eq x y
  | Index (x, i), Index (y, j) ->
      place_expr_eq x y && place_expr_eq i j
  | Deref x, Deref y -> place_expr_eq x y
  | Ref x, Ref y | Ref_mut x, Ref_mut y | Borrow x, Borrow y ->
      place_expr_eq x y
  | Int_lit (x, _), Int_lit (y, _) -> x = y
  | String_lit x, String_lit y -> x = y
  | _ -> false

(* shardAY: the parser's let-else [get]/[get_mut] desugar
   (statement level, same root as shardAM's match repair):
   [let Some(v) = m.get(key) else { .. };] with a bare
   [&str] key became [let __sla_get_idxN = key;
   if __sla_get_idxN >= m.len() { .. }; let v = &m[idx];].
   For a map receiver reconstruct the plain form the
   non-[get] let-else path already emits -- bind the
   [Option<&V>] once, guard on [is_none], bind the binder
   from [unwrap] -- keeping the original destructure
   statements (tuple binders included) with only their
   head value replaced.  Returns the replacement
   statements, the unconsumed rest and how many original
   statements were consumed. *)
and letelse_map_repair ctx subst env (stmts : stmt list) :
    (stmt list * stmt list * int) option =
  let has_prefix p s =
    String.length s > String.length p
    && String.sub s 0 (String.length p) = p
  in
  match stmts with
  | { sdesc = Let (iname, None, idx); sspan = sp }
    :: { sdesc =
           Expr_stmt
             { edesc =
                 If_expr
                   ( { edesc =
                         Binary
                           ( Ge,
                             { edesc = Ident iname2; _ },
                             { edesc =
                                 Method_call (recv, "len", []);
                               _ } );
                       _ },
                     else_block,
                     None );
               _ };
         _ }
    :: rest
    when iname = iname2
         && has_prefix "__sla_get_idx" iname
         && (match coll_recv_kind ctx subst env recv with
             | `Map _ -> true
             | _ -> false) -> (
      (* The destructure head: [let v = &recv[iname]] (plain
         binder) or [let __sla_destr.. = &recv[iname]]
         followed by leaf lets over the tmp (tuple binder).
         [Ref] is [get], [Ref_mut] is [get_mut]. *)
      let head_shape (s : stmt) =
        let value =
          match s.sdesc with
          | Let (_, None, v) | Let_const (_, None, v) -> Some v
          | _ -> None
        in
        match value with
        | Some
            { edesc =
                ( Ref
                    { edesc =
                        Index
                          (recv2, { edesc = Ident iname3; _ });
                      _ }
                | Ref_mut
                    { edesc =
                        Index
                          (recv2, { edesc = Ident iname3; _ });
                      _ } ) as borrow;
              _ }
          when iname3 = iname && place_expr_eq recv recv2 ->
            Some
              (match borrow with
               | Ref_mut _ -> "get_mut"
               | _ -> "get")
        | _ -> None
      in
      match rest with
      | head :: rest2 -> (
          match head_shape head with
          | None -> None
          | Some mname ->
              (* Consume the destructure leaf statements:
                 lets (or [_] expression statements) reading
                 [Index(tmp, _)] off a tmp bound by an
                 earlier consumed statement.  The tmp names
                 are parser-synthetic, so no user statement
                 can reference them. *)
              let bound_tmp =
                match head.sdesc with
                | Let (n, _, _) | Let_const (n, _, _) -> [ n ]
                | _ -> []
              in
              let rec consume tmps acc = function
                | (s :: tl) as all ->
                    let reads_tmp v =
                      let inner =
                        match v.edesc with
                        | Ref e | Ref_mut e -> e
                        | _ -> v
                      in
                      match inner.edesc with
                      | Index ({ edesc = Ident t; _ }, _) ->
                          List.mem t tmps
                      | _ -> false
                    in
                    (match s.sdesc with
                     | Let (n, None, v) | Let_const (n, None, v)
                       when reads_tmp v ->
                         consume (n :: tmps) (s :: acc) tl
                     | Expr_stmt v when reads_tmp v ->
                         consume tmps (s :: acc) tl
                     | _ -> (List.rev acc, all))
                | [] -> (List.rev acc, [])
              in
              let (leaves, rest3) = consume bound_tmp [] rest2 in
              let tmp =
                Printf.sprintf "__sla_letelse_map%d" sp.start
              in
              let ident n = { edesc = Ident n; espan = sp } in
              let unwrap =
                { edesc = Method_call (ident tmp, "unwrap", []);
                  espan = sp }
              in
              let head' =
                match head.sdesc with
                | Let (n, ann, _) ->
                    { head with sdesc = Let (n, ann, unwrap) }
                | Let_const (n, ann, _) ->
                    { head with
                      sdesc = Let_const (n, ann, unwrap) }
                | _ -> head
              in
              Some
                ( [ { sdesc =
                        Let
                          ( tmp,
                            None,
                            { edesc =
                                Method_call (recv, mname, [ idx ]);
                              espan = sp } );
                      sspan = sp };
                    { sdesc =
                        Expr_stmt
                          { edesc =
                              If_expr
                                ( { edesc =
                                      Method_call
                                        (ident tmp, "is_none", []);
                                    espan = sp },
                                  else_block,
                                  None );
                            espan = sp };
                      sspan = sp };
                    head' ]
                  @ leaves,
                  rest3,
                  3 + List.length leaves ))
      | [] -> None)
  | _ -> None

(* shardBI: key/value types of a map receiver for the
   iterator repairs below, mirroring the shardAW map-iter
   reading (concrete [Map_ty] with a possibly-unresolved
   key ref, or the generic-template [HashMap<K, V>]
   spelling). *)
and coll_map_kv ctx subst env (recv : expr) : (ty * ty) option =
  match try infer_ty ctx subst env recv with _ -> None with
  | Some ty -> (
      let rec strip = function
        | Ref_ty t | Mut_ref_ty t | Box_ty t | Refcell_ty t
        | Rc_ty (_, t) ->
            strip t
        | t -> t
      in
      match strip ty with
      | Map_ty (_, key, valty) ->
          let kty =
            match !key with
            | Some k -> ty_of_coll_key k
            | None -> (
                match map_key_var_of key with
                | Some v ->
                    resolve_ty ctx subst recv.espan (Ty_var v)
                | None -> Prim Sa_types.Ptr)
          in
          Some (kty, coll_val_ty key valty)
      | Generic_ty (("HashMap" | "BTreeMap"), [ k; v ]) ->
          Some
            ( resolve_ty ctx subst recv.espan k,
              resolve_ty ctx subst recv.espan v )
      | _ -> None)
  | None -> None

(* shardBI: key type of a set receiver, same reading. *)
and coll_set_k ctx subst env (recv : expr) : ty option =
  match try infer_ty ctx subst env recv with _ -> None with
  | Some ty -> (
      let rec strip = function
        | Ref_ty t | Mut_ref_ty t | Box_ty t | Refcell_ty t
        | Rc_ty (_, t) ->
            strip t
        | t -> t
      in
      match strip ty with
      | Set_ty (_, key) ->
          Some
            (match !key with
             | Some k -> ty_of_coll_key k
             | None -> (
                 match map_key_var_of key with
                 | Some v ->
                     resolve_ty ctx subst recv.espan (Ty_var v)
                 | None -> Prim Sa_types.Ptr))
      | Generic_ty (("HashSet" | "BTreeSet"), [ k ]) ->
          Some (resolve_ty ctx subst recv.espan k)
      | _ -> None)
  | None -> None

(* shardAY/BI: [for (k, v) in m.iter()] (also [&m], the
   owned [m] / [m.into_iter()] forms, [m.iter_mut()] /
   [&mut m], single-binder [for pair in ..], an
   [.enumerate()] prefix on any of those, and
   [for v in m.values_mut()]) desugars in the parser to
   the generic collection index loop
   [for __for_idx in 0..m.len() { let (k, v) = &m[idx]; }],
   which has no map reading.  Snapshot [keys()] once
   (entry order for HashMap, sorted for BTreeMap -- the
   same owned-copy surface [keys()] already exposes) and
   bind off the snapshot at the loop index:
   - tuple borrowed/owned: [k]/[v] off [keys()]/[values()]
     snapshots (values in key order for both kinds);
   - tuple [iter_mut]: [k = &keys[idx]] and
     [v = m.get_mut(&keys[idx]).unwrap()], so writes
     through [v] land in the map (the epoch125 shape
     silently wrote into a collected-pairs snapshot);
   - single pair borrowed/owned: [pair] is the owned
     pair copy off [m.iter().collect()] (so [pair.1]
     arithmetic and [*pair.1] read the value, where the
     [&pairs[idx]] binding borrow-escaped);
   - single pair [iter_mut]: [pair] is the pair struct
     [(keys[idx], m.get_mut(&keys[idx]).unwrap())], so
     [*pair.1] writes land in the map;
   - [values_mut]: [v = m.get_mut(&keys[idx]).unwrap()];
   - set single binder: the existing [For_keys] loop,
     or off the collected snapshot under [enumerate].
   Iterating while structurally mutating the map is
   outside the surface (Rust's borrow checker forbids
   it; here a removed key makes the [get_mut] unwrap
   trap loudly instead of silently skipping). *)
and map_iter_repair ctx subst env (s : stmt) :
    stmt list option =
  let has_prefix p x =
    String.length x > String.length p
    && String.sub x 0 (String.length p) = p
  in
  (* [for v in m.values_mut()] / [.enumerate()] thereof:
     the parser binds the computed collection first
     ([let __for_collN = m.values_mut(); for __for_idx
     in 0..__for_collN.len() { let v = &mut
     __for_collN[idx]; .. }]). *)
  let values_mut_shape =
    match s.sdesc with
    | Block_stmt
        { stmts =
            [ { sdesc =
                  Let
                    ( cname,
                      None,
                      { edesc =
                          Method_call (recv, "values_mut", []);
                        _ } );
                _ };
              { sdesc =
                  For
                    ( idx,
                      { edesc = Int_lit ("0", _); _ },
                      { edesc =
                          Method_call
                            ( { edesc = Ident cname2; _ },
                              "len", [] );
                        _ },
                      body );
                _ } ];
          tail = None }
      when cname = cname2 && has_prefix "__for_coll" cname
           && has_prefix "__for_idx" idx -> (
        let sp = s.sspan in
        let ident n = { edesc = Ident n; espan = sp } in
        let (prefix, stmts) =
          match body.stmts with
          | ({ sdesc = Let (_, None, { edesc = Ident i; _ });
               _ } as p)
            :: rest
            when i = idx ->
              ([ p ], rest)
          | _ -> ([], body.stmts)
        in
        match stmts with
        | { sdesc = Let (vname, None, elem); _ } :: rest -> (
            match
              (match elem.edesc with
               | Ref inner | Ref_mut inner -> inner
               | _ -> elem)
            with
            | { edesc =
                  Index
                    ( { edesc = Ident cname3; _ },
                      { edesc = Ident idx2; _ } );
                _ }
              when cname3 = cname && idx2 = idx -> (
                match coll_recv_kind ctx subst env recv with
                | `Map _ ->
                    let keys_name =
                      Printf.sprintf "__sla_mapiter_keys%d"
                        sp.start
                    in
                    let bind =
                      if vname = "_" then []
                      else
                        [ { sdesc =
                              Let
                                ( vname,
                                  None,
                                  { edesc =
                                      Method_call
                                        ( { edesc =
                                              Method_call
                                                ( recv,
                                                  "get_mut",
                                                  [ { edesc =
                                                        Ref
                                                          { edesc =
                                                              Index
                                                                ( ident
                                                                    keys_name,
                                                                  ident
                                                                    idx
                                                                );
                                                            espan =
                                                              sp };
                                                      espan = sp }
                                                  ] );
                                            espan = sp },
                                          "unwrap", [] );
                                    espan = sp } );
                            sspan = sp } ]
                    in
                    Some
                      [ { sdesc =
                            Let
                              ( keys_name,
                                None,
                                { edesc =
                                    Method_call
                                      (recv, "keys", []);
                                  espan = sp } );
                          sspan = sp };
                        { sdesc =
                            For
                              ( idx,
                                { edesc =
                                    Int_lit ("0", None);
                                  espan = sp },
                                { edesc =
                                    Method_call
                                      ( ident keys_name,
                                        "len", [] );
                                  espan = sp },
                                { stmts =
                                    prefix @ bind @ rest;
                                  tail = body.tail } );
                          sspan = sp } ]
                | _ -> None)
            | _ -> None)
        | _ -> None)
    | _ -> None
  in
  match values_mut_shape with
  | Some _ as hit -> hit
  | None -> (
      match s.sdesc with
      | For (idx, { edesc = Int_lit ("0", _); _ },
             { edesc = Method_call (recv, "len", []); _ }, body)
        when has_prefix "__for_idx" idx -> (
          let sp = s.sspan in
          let ident n = { edesc = Ident n; espan = sp } in
          let stmt sdesc = { sdesc; sspan = sp } in
          let method_call r m args =
            { edesc = Method_call (r, m, args); espan = sp }
          in
          (* Element-binder wrapper: [Ref] borrowed, plain
             owned, [Ref_mut] the [iter_mut] form. *)
          let unwrap_elem (v : expr) =
            match v.edesc with
            | Ref inner -> Some (`Borrowed, inner)
            | Ref_mut inner -> Some (`Mut, inner)
            | _ -> Some (`Owned, v)
          in
          let leaf form tmp n (s : stmt) : string option =
            let value =
              match s.sdesc with
              | Let (name, None, v) | Let_const (name, None, v) ->
                  Some (name, v)
              | Expr_stmt v -> Some ("_", v)
              | _ -> None
            in
            match value with
            | Some (name, v) -> (
                match unwrap_elem v with
                | Some (form', { edesc = Index (base, at); _ })
                  when form' = form
                       && place_expr_eq base (ident tmp)
                       && (match at.edesc with
                           | Int_lit (lit, _) ->
                               lit = string_of_int n
                           | _ -> false) ->
                    Some name
                | _ -> None)
            | None -> None
          in
          (* [.enumerate()] prefix: the index binder is
             bound first ([let i = __for_idx] or an
             expression statement for [_]). *)
          let (prefix, body_stmts) =
            match body.stmts with
            | ({ sdesc =
                   Let (_, None, { edesc = Ident i; _ });
                 _ } as p)
              :: rest
              when i = idx ->
                ([ p ], rest)
            | ({ sdesc =
                   Expr_stmt { edesc = Ident i; _ };
                 _ } as p)
              :: rest
              when i = idx ->
                ([ p ], rest)
            | _ -> ([], body.stmts)
          in
          let keys_name =
            Printf.sprintf "__sla_mapiter_keys%d" sp.start
          in
          let keys_let =
            stmt
              (Let
                 ( keys_name,
                   None,
                   method_call recv "keys" [] ))
          in
          let loop_over coll_name bind_stmts rest =
            stmt
              (For
                 ( idx,
                   { edesc = Int_lit ("0", None); espan = sp },
                   method_call (ident coll_name) "len" [],
                   { stmts = prefix @ bind_stmts @ rest;
                     tail = body.tail } ))
          in
          let get_mut_unwrap =
            method_call
              (method_call recv "get_mut"
                 [ { edesc =
                       Ref
                         { edesc =
                             Index
                               (ident keys_name, ident idx);
                           espan = sp };
                     espan = sp } ])
              "unwrap" []
          in
          let bind_let name value =
            if name = "_" then []
            else [ stmt (Let (name, None, value)) ]
          in
          match body_stmts with
          | { sdesc = Let (tmp, None, elem); _ } :: leaf0
            :: leaf1 :: rest -> (
              (* Tuple binder [(k, v)]. *)
              match unwrap_elem elem with
              | Some
                  ( form,
                    { edesc =
                        Index (recv2, { edesc = Ident idx2; _ });
                      _ } )
                when idx2 = idx
                     && place_expr_eq recv recv2 -> (
                  match
                    ( coll_recv_kind ctx subst env recv,
                      leaf form tmp 0 leaf0,
                      leaf form tmp 1 leaf1 )
                  with
                  | `Map _, Some kname, Some vname -> (
                      match form with
                      | `Mut ->
                          Some
                            [ keys_let;
                              loop_over keys_name
                                (bind_let kname
                                   { edesc =
                                       Ref
                                         { edesc =
                                             Index
                                               ( ident
                                                   keys_name,
                                                 ident idx );
                                           espan = sp };
                                     espan = sp }
                                 @ bind_let vname
                                     get_mut_unwrap)
                                rest ]
                      | `Borrowed | `Owned ->
                          let vals_name =
                            Printf.sprintf
                              "__sla_mapiter_vals%d" sp.start
                          in
                          let bind name coll =
                            bind_let name
                              (let elem =
                                 { edesc =
                                     Index
                                       ( ident coll,
                                         ident idx );
                                   espan = sp }
                               in
                               match form with
                               | `Borrowed ->
                                   { edesc = Ref elem;
                                     espan = sp }
                               | _ -> elem)
                          in
                          Some
                            [ keys_let;
                              stmt
                                (Let
                                   ( vals_name,
                                     None,
                                     method_call recv
                                       "values" [] ));
                              loop_over keys_name
                                (bind kname keys_name
                                 @ bind vname vals_name)
                                rest ])
                  | _ -> None)
              | _ -> None)
          | { sdesc = Let (name, None, elem); _ } :: rest -> (
              (* Single binder: [for pair in ..] over a map,
                 [for k in s.iter()] over a set. *)
              match unwrap_elem elem with
              | Some
                  ( form,
                    { edesc =
                        Index (recv2, { edesc = Ident idx2; _ });
                      _ } )
                when idx2 = idx
                     && place_expr_eq recv recv2 -> (
                  match
                    (coll_recv_kind ctx subst env recv, form)
                  with
                  | `Set, (`Borrowed | `Owned) ->
                      if prefix = [] then
                        Some
                          [ stmt
                              (For_keys
                                 ( name,
                                   recv,
                                   { stmts = rest;
                                     tail = body.tail } )) ]
                      else
                        let pairs_name =
                          Printf.sprintf
                            "__sla_mapiter_pairs%d" sp.start
                        in
                        Some
                          [ stmt
                              (Let
                                 ( pairs_name,
                                   None,
                                   method_call
                                     (method_call recv
                                        "iter" [])
                                     "collect" [] ));
                            loop_over pairs_name
                              (bind_let name
                                 (let elem =
                                    { edesc =
                                        Index
                                          ( ident pairs_name,
                                            ident idx );
                                      espan = sp }
                                  in
                                  match form with
                                  | `Borrowed ->
                                      { edesc = Ref elem;
                                        espan = sp }
                                  | _ -> elem))
                              rest ]
                  | `Map _, `Mut -> (
                      match coll_map_kv ctx subst env recv with
                      | Some (kty, vty) ->
                          let pair_name =
                            register_pair ctx kty
                              (Mut_ref_ty vty)
                          in
                          Some
                            [ keys_let;
                              loop_over keys_name
                                (bind_let name
                                   { edesc =
                                       Struct_lit
                                         ( pair_name,
                                           [ ( "0",
                                               { edesc =
                                                   Index
                                                     ( ident
                                                         keys_name,
                                                       ident idx
                                                     );
                                                 espan = sp }
                                             );
                                             ( "1",
                                               get_mut_unwrap )
                                           ],
                                           None );
                                     espan = sp })
                                rest ]
                      | None -> None)
                  | `Map _, (`Borrowed | `Owned) ->
                      let pairs_name =
                        Printf.sprintf
                          "__sla_mapiter_pairs%d" sp.start
                      in
                      Some
                        [ stmt
                            (Let
                               ( pairs_name,
                                 None,
                                 method_call
                                   (method_call recv "iter" [])
                                   "collect" [] ));
                          loop_over pairs_name
                            (bind_let name
                               { edesc =
                                   Index
                                     ( ident pairs_name,
                                       ident idx );
                                 espan = sp })
                            rest ]
                  | _ -> None)
              | _ -> None)
          | _ -> None)
      | _ -> None)

(* shardBI: the translator's [for_each] desugar binds the
   iterator first ([let __rt2sa_r1 = m.iter_mut(); for
   (k, v) in __rt2sa_r1 { .. }]); a hand-written let-bound
   [iter_mut]/[values_mut] for-head has the same shape.
   Rewrite it to the direct for-head over the map so
   [map_iter_repair] binds [v] through [get_mut] and
   writes land in the map, instead of the value-form
   [iter_mut] bridge (which warns and snapshots).
   Returns the replacement statements, the unconsumed
   rest and the consumed count, like
   [letelse_map_repair].  The iterator name must not be
   mentioned again in the loop body or afterwards. *)
and letbound_itermut_repair ctx subst env (stmts : stmt list) :
    (stmt list * stmt list * int) option =
  let has_prefix p x =
    String.length x > String.length p
    && String.sub x 0 (String.length p) = p
  in
  let rec expr_mentions name (e : expr) =
    match e.edesc with
    | Ident n -> n = name
    | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
    | None_ctor ->
        false
    | Call (_, args) | Assoc_call (_, _, args)
    | Array_lit args | Generic_call (_, _, args) ->
        List.exists (expr_mentions name) args
    | Binary (_, a, b) ->
        expr_mentions name a || expr_mentions name b
    | Unary (_, a) | Deref a | Ref a | Ref_mut a | Borrow a
    | Cast (a, _) | Try a | Some_ctor a | Ok_ctor a
    | Err_ctor a | Await a | Array_repeat (a, _) ->
        expr_mentions name a
    | If_expr (c, t, el) ->
        expr_mentions name c || block_mentions name t
        || (match el with
            | Some b -> block_mentions name b
            | None -> false)
    | Index (a, b) ->
        expr_mentions name a || expr_mentions name b
    | Struct_lit (_, fields, base) ->
        List.exists
          (fun (_, v) -> expr_mentions name v)
          fields
        || (match base with
            | Some v -> expr_mentions name v
            | None -> false)
    | Enum_lit (_, _, fields) ->
        List.exists (fun (_, v) -> expr_mentions name v) fields
    | Field (a, _) -> expr_mentions name a
    | Method_call (r, _, args) ->
        expr_mentions name r
        || List.exists (expr_mentions name) args
    | Match_expr (scrut, arms) ->
        expr_mentions name scrut
        || List.exists
             (fun (arm : match_arm) ->
                (match arm.guard with
                 | Some g -> expr_mentions name g
                 | None -> false)
                || block_mentions name arm.body)
             arms
    | Closure (_, _, body) -> expr_mentions name body
    | Unsafe_expr b -> block_mentions name b
    | _ -> true
  and block_mentions name (b : block) =
    List.exists (stmt_mentions name) b.stmts
    || (match b.tail with
        | Some e -> expr_mentions name e
        | None -> false)
  and stmt_mentions name (s : stmt) =
    match s.sdesc with
    | Let (n, _, v) | Let_const (n, _, v) ->
        n <> name && expr_mentions name v
    | Expr_stmt e | Return (Some e) -> expr_mentions name e
    | Return None | Break | Continue | Handle_fails _
    | Using_stmt _ ->
        false
    | Place_assign (p, _, v) | Nullish_assign (p, v) ->
        expr_mentions name p || expr_mentions name v
    | Block_stmt b | Arena_block b -> block_mentions name b
    | While (c, b) ->
        expr_mentions name c || block_mentions name b
    | For (_, lo, hi, b) ->
        expr_mentions name lo || expr_mentions name hi
        || block_mentions name b
    | For_keys (_, r, b) ->
        expr_mentions name r || block_mentions name b
    | Defer e -> expr_mentions name e
    | Select_stmt _ -> true
  in
  match stmts with
  | { sdesc =
        ( Let
            ( itname,
              None,
              { edesc =
                  Method_call
                    ( coll,
                      (("iter_mut" | "values_mut") as mname),
                      [] );
                _ } )
        | Let_const
            ( itname,
              None,
              { edesc =
                  Method_call
                    ( coll,
                      (("iter_mut" | "values_mut") as mname),
                      [] );
                _ } ) );
      _ }
    :: ({ sdesc =
            For
              ( idx,
                { edesc = Int_lit ("0", _); _ },
                { edesc =
                    Method_call
                      ( { edesc = Ident itname2; _ }, "len", [] );
                  _ },
                body );
          _ } as for_stmt)
    :: rest
    when itname = itname2 && has_prefix "__for_idx" idx
         && (match coll_recv_kind ctx subst env coll with
             | `Map _ -> true
             | _ -> false)
         && not (List.exists (stmt_mentions itname) rest)
         && not
              (match body.tail with
               | Some e -> expr_mentions itname e
               | None -> false) -> (
      let sp = for_stmt.sspan in
      (* The element binder head: [let tmp = &mut it[idx]]
         (tuple/single [iter_mut]) or [let v = &mut
         it[idx]] ([values_mut]), possibly after an
         enumerate index binder.  Everything after the
         head must not mention the iterator name. *)
      let (prefix, stmts) =
        match body.stmts with
        | ({ sdesc = Let (_, None, { edesc = Ident i; _ }); _ }
           as p)
          :: rest
          when i = idx ->
            ([ p ], rest)
        | _ -> ([], body.stmts)
      in
      match stmts with
      | { sdesc = Let (bname, None, elem); _ } :: body_rest
        when not
               (List.exists (stmt_mentions itname) body_rest) ->
          (* The parser does not know a let-bound
             [iter_mut]/[values_mut] yields [&mut] elements,
             so the binder head is a plain or [&] index;
             the wrapper form is reconstructed as [Mut]
             here regardless. *)
          (match
             (match elem.edesc with
              | Ref inner | Ref_mut inner -> inner
              | _ -> elem)
           with
          | { edesc =
                Index
                  ( { edesc = Ident itname3; _ },
                    { edesc = Ident idx2; _ } );
              _ }
            when itname3 = itname && idx2 = idx ->
              (if mname = "values_mut" then
                (* Rebind under the parser's computed-coll
                   name so [map_iter_repair]'s [values_mut]
                   shape recognises it. *)
                let cname =
                  Printf.sprintf "__for_coll%d" sp.start
                in
                let block_stmt =
                  { sdesc =
                      Block_stmt
                        { stmts =
                            [ { sdesc =
                                  Let
                                    ( cname,
                                      None,
                                      { edesc =
                                          Method_call
                                            ( coll,
                                              "values_mut", [] );
                                        espan = sp } );
                                sspan = sp };
                              { sdesc =
                                  For
                                    ( idx,
                                      { edesc =
                                          Int_lit ("0", None);
                                        espan = sp },
                                      { edesc =
                                          Method_call
                                            ( { edesc =
                                                  Ident cname;
                                                espan = sp },
                                              "len", [] );
                                        espan = sp },
                                      { stmts =
                                          prefix
                                          @ [ { sdesc =
                                                  Let
                                                    ( bname,
                                                      None,
                                                      { edesc =
                                                          Ref_mut
                                                            { edesc =
                                                                Index
                                                                  ( { edesc =
                                                                        Ident
                                                                          cname;
                                                                      espan =
                                                                        sp },
                                                                    { edesc =
                                                                        Ident
                                                                          idx;
                                                                      espan =
                                                                        sp }
                                                                  );
                                                              espan =
                                                                sp };
                                                        espan = sp }
                                                    );
                                                sspan = sp } ]
                                          @ body_rest;
                                        tail = body.tail } );
                                sspan = sp } ];
                          tail = None };
                    sspan = sp }
                in
                match map_iter_repair ctx subst env block_stmt with
                | Some replacement ->
                    Some (replacement, rest, 2)
                | None -> None
              else
                (* Tuple leaves off the destructure tmp carry
                   the parser's plain/[&] wrapper (it did not
                   know the element was [&mut]); restamp the
                   first two leaf statements as [&mut] so
                   [map_iter_repair]'s tuple shape matches. *)
                let body_rest =
                  let restamp (s : stmt) =
                    let wrap v =
                      match
                        (match v.edesc with
                         | Ref inner | Ref_mut inner -> inner
                         | _ -> v)
                      with
                      | { edesc =
                            Index
                              ( { edesc = Ident t; _ },
                                { edesc = Int_lit _; _ } );
                          _ } as inner
                        when t = bname ->
                          Some
                            { edesc = Ref_mut inner;
                              espan = v.espan }
                      | _ -> None
                    in
                    match s.sdesc with
                    | Let (n, ann, v) -> (
                        match wrap v with
                        | Some v' ->
                            { s with
                              sdesc = Let (n, ann, v') }
                        | None -> s)
                    | Let_const (n, ann, v) -> (
                        match wrap v with
                        | Some v' ->
                            { s with
                              sdesc = Let_const (n, ann, v') }
                        | None -> s)
                    | Expr_stmt v -> (
                        match wrap v with
                        | Some v' ->
                            { s with sdesc = Expr_stmt v' }
                        | None -> s)
                    | _ -> s
                  in
                  match body_rest with
                  | a :: b :: tl -> restamp a :: restamp b :: tl
                  | _ -> body_rest
                in
                let direct =
                  { sdesc =
                      For
                        ( idx,
                          { edesc = Int_lit ("0", None);
                            espan = sp },
                          { edesc =
                              Method_call (coll, "len", []);
                            espan = sp },
                          { stmts =
                              prefix
                              @ [ { sdesc =
                                      Let
                                        ( bname,
                                          None,
                                          { edesc =
                                              Ref_mut
                                                { edesc =
                                                    Index
                                                      ( coll,
                                                        { edesc =
                                                            Ident idx;
                                                          espan = sp }
                                                      );
                                                  espan = sp };
                                            espan = sp } );
                                    sspan = sp } ]
                              @ body_rest;
                            tail = body.tail } );
                    sspan = sp }
                in
                match map_iter_repair ctx subst env direct with
                | Some replacement ->
                    Some (replacement, rest, 2)
                | None -> None)
          | _ -> None)
      | _ -> None)
  | _ -> None
(* shardBI: value-form map/set iterator chains.
   - [s.iter()] / [s.into_iter()] over a set materialises
     the keys snapshot (sorted for BTreeSet, the
     [For_keys] order) into a Vec and iterates that;
     elements are owned key copies, the same snapshot
     surface map [iter()] pairs already expose.
   - [m.iter_mut()] / [m.values_mut()] in value position:
     [.count()] is the length, [.for_each(f)] inlines
     the true [iter_mut] for-head (writes land in the
     map), and every other adaptor/terminal bridges to
     the readonly [iter()]/[values()] snapshot with a
     downgrade warning (writes through the [&mut]
     binder do not land; a bare let-bound [iter_mut()]
     bridges the same way, while the translator's
     let-bound for-head shape is repaired earlier by
     [letbound_itermut_repair] and never reaches here).
   - An adaptor ([map]/[filter]/[enumerate]/[rev]/
     [skip]/[take]/[step_by]/[chain]/[zip]/[flat_map])
     on a materialising iterator spine ([x.map(..)],
     [x.filter(..)], [x.filter_map(..)]) bridges through
     [collect().into_iter()]: the lowering's descriptor
     terminals accept those spines, but a second adaptor
     on one was a loud [Vec has no method] (this is what
     [m.iter().map(..)] hit, since map [iter()] is a
     [keys().into_iter().map(pair)] spine).  Option/
     Result [map] receivers infer no [Iter_ty] and are
     untouched. *)
and bi_iter_value_rewrite ctx subst env (e : expr) recv mname
    args : expr option =
  if not (Sla_error.is_rattle_compat ()) then None
  else
    let sp = e.espan in
    let ident n = { edesc = Ident n; espan = sp } in
    let stmt sdesc = { sdesc; sspan = sp } in
    let method_call r m a =
      { edesc = Method_call (r, m, a); espan = sp }
    in
    let is_place r =
      match r.edesc with
      | Ident _ | Field _ | Index _ | Deref _ -> true
      | _ -> false
    in
    (* Control flow that would change meaning if a
       [for_each] closure body were inlined into a loop:
       [return] anywhere outside a nested closure, and
       [break]/[continue] not owned by a nested loop. *)
    let rec expr_control depth (x : expr) =
      match x.edesc with
      | Closure _ -> false
      | Unsafe_expr b -> block_control depth b
      | If_expr (c, t, el) ->
          expr_control depth c || block_control depth t
          || (match el with
              | Some b -> block_control depth b
              | None -> false)
      | Match_expr (scrut, arms) ->
          expr_control depth scrut
          || List.exists
               (fun (arm : match_arm) ->
                  (match arm.guard with
                   | Some g -> expr_control depth g
                   | None -> false)
                  || block_control depth arm.body)
               arms
      | Call (_, a) | Assoc_call (_, _, a) | Array_lit a
      | Generic_call (_, _, a) | Apply (_, a) ->
          List.exists (expr_control depth) a
      | Binary (_, a, b) | Index (a, b) | Nullish (a, b) ->
          expr_control depth a || expr_control depth b
      | Unary (_, a) | Deref a | Ref a | Ref_mut a
      | Borrow a | Cast (a, _) | Try a | Some_ctor a
      | Ok_ctor a | Err_ctor a | Await a
      | Array_repeat (a, _) | Field (a, _) | Go_spawn (_, a) ->
          expr_control depth a
      | Method_call (r, _, a) ->
          expr_control depth r
          || List.exists (expr_control depth) a
      | Struct_lit (_, fields, base) ->
          List.exists
            (fun (_, v) -> expr_control depth v)
            fields
          || (match base with
              | Some v -> expr_control depth v
              | None -> false)
      | Enum_lit (_, _, fields) ->
          List.exists (fun (_, v) -> expr_control depth v) fields
      | Opt_chain (r, _, t) ->
          expr_control depth r || expr_control depth t
      | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
      | Ident _ | None_ctor ->
          false
      | _ -> true
    and block_control depth (b : block) =
      List.exists (stmt_control depth) b.stmts
      || (match b.tail with
          | Some x -> expr_control depth x
          | None -> false)
    and stmt_control depth (s : stmt) =
      match s.sdesc with
      | Return _ -> true
      | Break | Continue -> depth = 0
      | Let (_, _, v) | Let_const (_, _, v) | Expr_stmt v
      | Defer v ->
          expr_control depth v
      | Place_assign (p, _, v) | Nullish_assign (p, v) ->
          expr_control depth p || expr_control depth v
      | Block_stmt b | Arena_block b -> block_control depth b
      | While (c, b) ->
          expr_control depth c || block_control (depth + 1) b
      | For (_, lo, hi, b) ->
          expr_control depth lo || expr_control depth hi
          || block_control (depth + 1) b
      | For_keys (_, r, b) ->
          expr_control depth r || block_control (depth + 1) b
      | Handle_fails _ | Using_stmt _ -> false
      | Select_stmt _ -> true
    in
    (* Inline [recv.iter_mut().for_each(|p| body)] /
       [recv.values_mut().for_each(|v| body)] as the
       direct for-head over [recv], repaired to bind
       through [get_mut].  The closure parameter name
       (synthetic for a tuple binder, whose destructure
       pre-statements head the body) binds the pair /
       value exactly as the for-head binder would. *)
    let for_each_loop coll mname closure =
      match closure.edesc with
      | Closure ([ param ], _, body) ->
          if expr_control 0 body then
            err sp
              "iter_mut()/values_mut().for_each closure \
               body contains return/break/continue in the \
               slabob subset; write the for loop instead \
               (for (k, v) in m.iter_mut() { .. })"
          else
            let idx =
              Printf.sprintf "__for_idx_%d" sp.start
            in
            let direct =
              stmt
                (For
                   ( idx,
                     { edesc = Int_lit ("0", None);
                       espan = sp },
                     method_call coll "len" [],
                     { stmts =
                         [ stmt
                             (Let
                                ( param.cpname,
                                  None,
                                  { edesc =
                                      Ref_mut
                                        { edesc =
                                            Index
                                              ( coll,
                                                ident idx );
                                          espan = sp };
                                    espan = sp } ) );
                           stmt (Expr_stmt body) ];
                       tail = None } ))
            in
            (* [values_mut] binds through the parser's
               computed-collection shape instead. *)
            let shaped =
              if mname = "values_mut" then
                let cname =
                  Printf.sprintf "__for_coll%d" sp.start
                in
                stmt
                  (Block_stmt
                     { stmts =
                         [ stmt
                             (Let
                                ( cname,
                                  None,
                                  method_call coll
                                    "values_mut" [] ));
                           stmt
                             (For
                                ( idx,
                                  { edesc =
                                      Int_lit ("0", None);
                                    espan = sp },
                                  method_call (ident cname)
                                    "len" [],
                                  { stmts =
                                      [ stmt
                                          (Let
                                             ( param.cpname,
                                               None,
                                               { edesc =
                                                   Ref_mut
                                                     { edesc =
                                                         Index
                                                           ( ident
                                                               cname,
                                                             ident
                                                               idx
                                                           );
                                                       espan =
                                                         sp };
                                                 espan = sp } )
                                          );
                                        stmt
                                          (Expr_stmt body) ];
                                    tail = None } )) ];
                       tail = None })
              else direct
            in
            (match map_iter_repair ctx subst env shaped with
             | Some stmts ->
                 Some
                   { edesc =
                       Unsafe_expr { stmts; tail = None };
                     espan = sp }
             | None -> None)
      | _ -> None
    in
    match (mname, args) with
    | ("iter" | "into_iter"), []
      when (match coll_recv_kind ctx subst env recv with
            | `Set -> true
            | _ -> false) -> (
        match coll_set_k ctx subst env recv with
        | Some kty ->
            let vec_name =
              Printf.sprintf "__sla_set_iter_vec%d" sp.start
            in
            let key_name =
              Printf.sprintf "__sla_set_iter_k%d" sp.start
            in
            Some
              (method_call
                 { edesc =
                     Unsafe_expr
                       { stmts =
                           [ stmt
                               (Let
                                  ( vec_name,
                                    Some (Vec_ty kty),
                                    { edesc =
                                        Assoc_call
                                          ("Vec", "new", []);
                                      espan = sp } ));
                             stmt
                               (For_keys
                                  ( key_name,
                                    recv,
                                    { stmts =
                                        [ stmt
                                            (Expr_stmt
                                               (method_call
                                                  (ident
                                                     vec_name)
                                                  "push"
                                                  [ ident
                                                      key_name
                                                  ])) ];
                                      tail = None } )) ];
                         tail = Some (ident vec_name) };
                   espan = sp }
                 "into_iter" [])
        | None -> None)
    | ("iter_mut" | "values_mut"), []
      when (match coll_recv_kind ctx subst env recv with
            | `Map _ -> true
            | _ -> false) ->
        (* Bare value position (let-bound, returned,
           passed): readonly snapshot bridge. *)
        Sla_error.warn sp
          (Printf.sprintf
             "%s() in value position walks a readonly \
              snapshot copy in the slabob subset \
              (downgrade: &mut writes through the binder \
              do not land in the map; proof omitted)"
             mname);
        Some
          (if mname = "iter_mut" then
             method_call recv "iter" []
           else
             method_call (method_call recv "values" [])
               "into_iter" [])
    | _, _
      when (match recv.edesc with
            | Method_call
                (coll, (("iter_mut" | "values_mut") as im), [])
              when (match coll_recv_kind ctx subst env coll with
                    | `Map _ -> true
                    | _ -> false) ->
                ignore im;
                true
            | _ -> false) -> (
        let (coll, im) =
          match recv.edesc with
          | Method_call (coll, im, []) -> (coll, im)
          | _ -> assert false
        in
        match (mname, args) with
        | "count", [] ->
            Some
              { edesc =
                  Cast
                    ( method_call coll "len" [],
                      Prim Sa_types.U64 );
                espan = sp }
        | "for_each", [ closure ] when is_place coll ->
            for_each_loop coll im closure
        | _ ->
            Sla_error.warn sp
              (Printf.sprintf
                 "%s().%s walks a readonly snapshot copy \
                  in the slabob subset (downgrade: &mut \
                  writes through the binder do not land \
                  in the map; proof omitted)"
                 im mname);
            let readonly =
              if im = "iter_mut" then
                method_call coll "iter" []
              else
                method_call (method_call coll "values" [])
                  "into_iter" []
            in
            Some (method_call readonly mname args))
    | ( "map" | "filter" | "flat_map" | "enumerate" | "rev"
      | "skip" | "take" | "step_by" | "chain" | "zip" ),
      _
      when (match recv.edesc with
            | Method_call (coll, ("iter" | "into_iter"), [])
              when (match coll_recv_kind ctx subst env coll with
                    | `Map _ | `Set -> true
                    | _ -> false) ->
                true
            | Method_call
                ( _,
                  ("map" | "filter" | "filter_map" | "flat_map"),
                  _ ) -> (
                match
                  try infer_ty ctx subst env recv with _ -> None
                with
                | Some (Iter_ty _) -> true
                | _ -> false)
            | _ -> false) ->
        if iter_spine_mut recv then
          Sla_error.warn sp
            "iterator adaptor materialises a copy in the \
             slabob subset (downgrade: &mut writes through \
             the binder do not land in the iter_mut source; \
             proof omitted)";
        Some
          (method_call
             (method_call
                (method_call recv "collect" [])
                "into_iter" [])
             mname args)
    | _ -> None

and infer_method_ty ctx subst env e recv mname args =
  let rty = infer_ty ctx subst env recv in
  (match (rty, mname) with
   | Some (Struct_ty "__SlaFsReadDir"),
     ( "map" | "filter" | "filter_map" | "flat_map" | "for_each"
     | "any" | "all" | "find" | "fold" | "position" | "nth" )
     when Sla_error.is_rattle_compat () ->
       (* shardAW: iterator adaptors on the modelled [ReadDir]
          (rt_sys_readdir's [rd.filter_map(..).collect()] in
          every ococrt module) rewrite through [collect()]
          below; infer the materialised result here so a
          surrounding [Result.map] closure body types. *)
       let elem =
         Enum_ty
           (register_res ctx (Struct_ty "__SlaFsDirEntry")
              (Struct_ty "__SlaIoError"))
       in
       (match (mname, args) with
        | "filter_map", [ c ] -> (
            match closure_result_with ctx subst env c elem with
            | Some u -> (
                match opt_payload_of ctx u with
                | Some payload ->
                    Some (Vec_ty (container_elem_ty ctx payload))
                | None -> None)
            | None -> None)
        | "map", [ c ] -> (
            match closure_result_with ctx subst env c elem with
            | Some u -> Some (Vec_ty (container_elem_ty ctx u))
            | None -> None)
        | "filter", [ _ ] -> Some (Vec_ty elem)
        | "for_each", [ _ ] -> Some (Prim Sa_types.Void)
        | ("any" | "all"), [ _ ] -> Some (Prim Sa_types.I1)
        | "find", [ _ ] -> Some (Enum_ty (register_opt ctx elem))
        | "position", [ _ ] ->
            Some (Enum_ty (register_opt ctx (Prim Sa_types.U64)))
        | "nth", [ _ ] -> Some (Enum_ty (register_opt ctx elem))
        | "fold", [ init; c ] -> fold_acc_ty ctx subst env init c elem
        | _ -> None)
   | Some (Struct_ty "__SlaThreadScope"),
     ("spawn_with_stack" | "spawn") ->
       Some (Prim Sa_types.I64)
   | Some (Prim Sa_types.Ptr), "as_ref"
     when Sla_error.is_rattle_compat () ->
       (* shardAC: [String::as_ref] identity must win over
          the blanket-trait candidate below, whose
          unresolved return defaults to i32 and poisons
          nested generic instantiation (x25519
          derive_public_key -> scalar_mult). *)
       Some (Prim Sa_types.Ptr)
   | _ ->
  (* slabob r8a: checked-index [at_mut]/[far_mut] on a
     Vec/array/slice inlines to the element place (below),
     so no [&mut] return value ever exists; infer the
     place borrow type directly instead of instantiating
     the trait template (which the &mut freeze rejects). *)
  let at_mut_ty =
    match (mname, rty) with
    | ("at_mut" | "far_mut" | "at" | "far"), Some ty -> (
        let rec elem_of = function
          | Vec_ty elem | Array_ty (elem, _) | Slice_ty elem ->
              Some elem
          | Ref_ty t | Mut_ref_ty t | Box_ty t | Rc_ty (_, t) ->
              elem_of t
          | _ -> None
        in
        match elem_of ty with
        | Some elem ->
            Some
              (if mname = "at_mut" || mname = "far_mut" then
                 Mut_ref_ty elem
               else Ref_ty elem)
        | None -> None)
    | "span_mut", Some ty
      when Sla_error.is_rattle_compat ()
           && List.length args = 2 -> (
        (* slabob r9f: [span_mut(lo, hi)] on a Vec/array/slice
           inlines to the element-range place borrow below
           (bob render.rt [apart(a.span_mut(o, o.plus(n)), ..)],
           [let g = far.span_mut(0, n)]), so no [&mut] return
           value ever exists; infer the range borrow type
           directly instead of instantiating the SpanMut
           template (which the &mut freeze rejects).  A user
           struct receiver keeps the frozen template path. *)
        let rec elem_of = function
          | Vec_ty elem | Array_ty (elem, _) | Slice_ty elem ->
              Some elem
          | Ref_ty t | Mut_ref_ty t -> elem_of t
          | _ -> None
        in
        match elem_of ty with
        | Some elem -> Some (Mut_ref_ty (Slice_ty elem))
        | None -> None)
    | ("split_first" | "split_last"), Some ty
      when Sla_error.is_rattle_compat () && args = [] -> (
        (* shardAO: [split_first]/[split_last] desugar below
           yields [Option<(&T, &[T])>]; infer that shape so a
           match scrutinee / let binding typed before the
           rewrite sees the Option, not the i32 default. *)
        match chunk_elem_of_ty ty with
        | Some (elem, _) ->
            Some
              (Enum_ty
                 (register_opt ctx
                    (Struct_ty
                       (register_pair ctx (Ref_ty elem)
                          (Slice_ty elem)))))
        | None -> None)
    | _ -> None
  in
  match at_mut_ty with
  | Some _ as t -> t
  | None
    when Sla_error.is_rattle_compat ()
         && (mname = "find" || mname = "next")
         && (match recv.edesc with
             | Method_call
                 ( _,
                   ("chars" | "to_lowercase" | "to_uppercase"
                   | "escape_default" | "escape_debug"
                   | "escape_unicode"),
                   [] ) ->
                 true
             | _ -> false) ->
      (* shardK/shardX: [chars().find(..)] and char
         case/escape iterator find/next are [Option<char>]
         by value (lowering clones the modelled
         [Option<&u32>] payload out); register both enums. *)
      ignore (register_opt ctx (Ref_ty (Prim Sa_types.U32)));
      Some (Enum_ty (register_opt ctx (Prim Sa_types.U32)))
  | None -> (
  let gmethod_ret =
    match rty with
    | Some ty -> (
        match gmethod_target_of_ty ty with
        | Some target -> (
            match
              instantiate_gmethod ctx subst env e target mname
                args ~soft:true
            with
            | Some (_, ret_ty, _) -> Some ret_ty
            | None -> None)
        | None -> None)
    | None -> None
  in
  match gmethod_ret with
  | Some _ as t -> t
  | None -> (
  let rty = rty in
  let bt_ret =
    match rty with
    | Some ty
      when not
             (List.mem mname
                [ "len"; "is_empty"; "push"; "pop"; "get"; "get_mut";
                  "first"; "last"; "front"; "back"; "front_mut"; "back_mut"; "clone"; "iter"; "contains";
                  "clear"; "truncate"; "resize"; "extend"; "sort";
                  "remove"; "insert"; "as_slice"; "as_mut_slice";
                  "as_ptr"; "as_mut_ptr"; "as_bytes"; "capacity"; "reserve";
                  "reserve_exact"; "try_reserve";
                  "try_reserve_exact" ]) -> (
        match bt_candidate ctx e.espan (bt_receiver_ty ctx recv ty) mname None with
        | Some f ->
            let subst_ref = ref [] in
            let all_args = recv :: args in
            List.iter2
              (fun (p : param) a ->
                 match infer_ty ctx subst env a with
                 | Some aty ->
                     ignore (soft_unify subst_ref p.pty aty)
                 | None -> ())
              (List.filteri
                 (fun i _ -> i < List.length all_args)
                 f.params)
              (List.filteri
                 (fun i _ -> i < List.length f.params)
                 all_args);
            Some (resolve_ty ctx !subst_ref e.espan f.ret_ty)
        | None -> None)
    | _ -> None
  in
  match bt_ret with
  | Some _ as t -> t
  | None -> (
  (* slabob r8a: inherent method through a borrow/deref
     chain ([m.mat.bind()] with [m: &Shared]) *)
  let inherent_ret =
    match rty with
    | Some ty -> (
        let rec strip = function
          | Ref_ty t | Mut_ref_ty t | Rc_ty (_, t) | Box_ty t ->
              strip t
          | t -> t
        in
        match strip ty with
        | Struct_ty tname | Enum_ty tname
          when not
                 (mname = "clone"
                  && (match ty with
                      | Rc_ty _ | Box_ty _ | Refcell_ty _ -> true
                      | _ -> false)) -> (
            match slabob_user_method ctx tname mname with
            | Some (f, _) -> Some f.ret_ty
            | None -> None)
        | _ -> None)
    | None -> None
  in
  match inherent_ret with
  | Some _ as t -> t
  | None -> (
  (* Chunk iterators type as iterators of slice views
     ([row.chunks_exact_mut(64)] yields [&mut [f32]]), so
     a for binder over them carries the view type into
     the body (bob draw.rt [to.try_into()]); the for-head
     forms desugar in the parser to the index loop over
     [span_mut] range borrows (RattleDemos 77). *)
  let chunks_ret =
    match (mname, args, rty) with
    | ( ("chunks" | "chunks_exact" | "rchunks" | "windows"
        | "chunks_mut" | "chunks_exact_mut" | "rchunks_mut"),
        [ _ ],
        Some ty ) ->
        let rec elem_of = function
          | Vec_ty elem | Array_ty (elem, _) | Slice_ty elem ->
              Some elem
          | Ref_ty t | Mut_ref_ty t -> elem_of t
          | _ -> None
        in
        (match elem_of ty with
         | Some elem ->
             let view =
               if
                 mname = "chunks_mut"
                 || mname = "chunks_exact_mut"
                 || mname = "rchunks_mut"
               then Mut_ref_ty (Slice_ty elem)
               else Slice_ty elem
             in
             (* shardAA: [windows] materialises a Vec of
                slice views in lowering (ococrt mime
                contains_sub), so it types as that Vec and
                [.any(..)] walks slice elements. *)
             if mname = "windows" then
               Some (Vec_ty (Slice_ty elem))
             else Some (Iter_ty view)
         | None -> None)
    | _ -> None
  in
  match chunks_ret with
  | Some _ as t -> t
  | None -> (
  (* try_into: a turbofish target, or the source alone
     for an array borrow, determines the [Result] type
     here; an expected-type / [Ok]-binder-use binding is
     applied by the rewrite, which desugars the call. *)
  let try_into_ret =
    if try_into_is_name mname && args = [] then
      let rty = try_into_source_ty ctx recv rty in
      let target =
        match try_into_turbofish_target mname with
        | Some _ as t -> t
        | None -> try_into_source_target rty
      in
      match target with
      | Some target -> (
          match try_into_plan_of rty target with
          | Ok plan ->
              Some
                (Enum_ty
                   (register_res ctx target (try_into_err_ty plan)))
          | Error _ -> None)
      | None -> None
    else None
  in
  match try_into_ret with
  | Some _ as t -> t
  | None -> (
  (* first_chunk/last_chunk: a const turbofish determines
     [Option<&[T; N]>] here; an expected-type / [Some]-binder
     binding is applied by the rewrite, which desugars. *)
  let chunk_ret =
    match (chunk_base_name mname, chunk_turbofish_n mname, rty) with
    | Some base, Some n, Some ty when args = [] -> (
        match chunk_elem_of_ty ty with
        | Some (elem, _) ->
            Some
              (Enum_ty
                 (register_opt ctx (chunk_payload_ty base elem n)))
        | None -> None)
    | _ -> None
  in
  match chunk_ret with
  | Some _ as t -> t
  | None -> (
  match (rty, mname, args) with
  | Some (Prim _), ("f64" | "f32" | "i64" | "i32" | "u64" | "u32"
                    | "usize" | "isize" | "u8" | "i8"), [] ->
      (* slabob P0-E conv-trait surface: [n.f64()] etc. *)
      Some
        (Prim
           (match mname with
            | "f64" -> Sa_types.F64
            | "f32" -> Sa_types.F32
            | "i64" | "isize" -> Sa_types.I64
            | "i32" -> Sa_types.I32
            | "u64" | "usize" -> Sa_types.U64
            | "u32" -> Sa_types.U32
            | "u8" -> Sa_types.U8
            | _ -> Sa_types.I8))
  | _ -> (
  match rty with
  | Some ty ->
      (match res_payloads_of ctx ty with
       | Some (ok_ty, err_ty) ->
           (match mname with
            | "is_ok" | "is_err" -> Some (Prim Sa_types.I1)
            | "unwrap" | "unwrap_or" -> Some ok_ty
            | "unwrap_err" | "expect_err" -> Some err_ty
            | "clone" -> Some ty
            (* slabob r8a: Result combinators (rattle only;
               plain SLA keeps the unit-14 method surface and
               its loud rejection in the lowering). *)
            | "expect" when Sla_error.is_rattle_compat () ->
                Some ok_ty
            | "unwrap_or_else" when Sla_error.is_rattle_compat () ->
                Some ok_ty
            | "unwrap_or_default"
              when Sla_error.is_rattle_compat () ->
                (* shardAW: was missing, so
                   [current_dir().unwrap_or_default()
                   .to_string_lossy()] did not infer. *)
                Some ok_ty
            | "ok" when Sla_error.is_rattle_compat () ->
                Some (Enum_ty (register_opt ctx ok_ty))
            | "err" when Sla_error.is_rattle_compat () ->
                Some (Enum_ty (register_opt ctx err_ty))
            | "as_ref" when Sla_error.is_rattle_compat () ->
                Some
                  (Enum_ty
                     (register_res ctx (Ref_ty ok_ty)
                        (Ref_ty err_ty)))
            | "map" when Sla_error.is_rattle_compat () -> (
                match args with
                | [ c ] -> (
                    match
                      closure_result_with ctx subst env c ok_ty
                    with
                    | Some u ->
                        Some
                          (Enum_ty (register_res ctx u err_ty))
                    | None -> None)
                | _ -> None)
            | "map_err" when Sla_error.is_rattle_compat () -> (
                match args with
                | [ c ] -> (
                    match
                      closure_result_with ctx subst env c err_ty
                    with
                    | Some f ->
                        Some
                          (Enum_ty (register_res ctx ok_ty f))
                    | None -> None)
                | _ -> None)
            | "and_then" when Sla_error.is_rattle_compat () -> (
                match args with
                | [ c ] ->
                    closure_result_with ctx subst env c ok_ty
                | _ -> None)
            | ("and" | "or" | "or_else")
              when Sla_error.is_rattle_compat () ->
                Some ty
            | "map_or" when Sla_error.is_rattle_compat () -> (
                match args with
                | [ d; c ] -> (
                    match
                      closure_result_with ctx subst env c ok_ty
                    with
                    | Some _ as t -> t
                    | None -> infer_ty ctx subst env d)
                | _ -> None)
            | _ -> None)
       | None ->
      (match opt_payload_of ctx ty with
       | Some payload ->
           (match mname with
            | "is_some" | "is_none" -> Some (Prim Sa_types.I1)
            | "clone" -> Some ty
            | "unwrap" | "unwrap_or" | "unwrap_or_else"
            | "unwrap_or_default" -> Some payload
            | "copied" ->
                (match payload with
                 | Ref_ty elem | Mut_ref_ty elem -> Some (Enum_ty (register_opt ctx elem))
                 | _ -> Some ty)
            | "map" ->
                (match args with
                 | [ c ] ->
                     (match closure_result_with ctx subst env c payload with
                      | Some u -> Some (Enum_ty (register_opt ctx u))
                      | None -> None)
                 | _ -> None)
            | "and_then" ->
                (match args with
                 | [ c ] -> closure_result_with ctx subst env c payload
                 | _ -> None)
            (* slabob r8a: Option combinators bob uses
               (rattle only). *)
            | "expect" when Sla_error.is_rattle_compat () ->
                Some payload
            | "as_ref" when Sla_error.is_rattle_compat () ->
                Some
                  (Enum_ty (register_opt ctx (Ref_ty payload)))
            | "as_mut" when Sla_error.is_rattle_compat () ->
                Some
                  (Enum_ty
                     (register_opt ctx (Mut_ref_ty payload)))
            | ("get_or_insert" | "get_or_insert_with" | "insert")
              when Sla_error.is_rattle_compat () ->
                Some (Mut_ref_ty payload)
            | "as_deref" when Sla_error.is_rattle_compat () ->
                Some
                  (Enum_ty
                     (register_opt ctx
                        (as_deref_payload_ty payload)))
            | "filter" when Sla_error.is_rattle_compat () ->
                Some ty
            | ("is_some_and" | "is_none_or")
              when Sla_error.is_rattle_compat () ->
                Some (Prim Sa_types.I1)
            | "take" when Sla_error.is_rattle_compat () ->
                Some ty
            | "into_iter" when Sla_error.is_rattle_compat () ->
                (* shardAW: rt_option_to_list. *)
                Some (Iter_ty payload)
            | "cloned"
              when Sla_error.is_rattle_compat () -> (
                match payload with
                | Ref_ty t | Mut_ref_ty t ->
                    Some (Enum_ty (register_opt ctx t))
                | _ -> Some ty)
            | ("or" | "and" | "xor" | "or_else")
              when Sla_error.is_rattle_compat () ->
                Some ty
            | "replace" when Sla_error.is_rattle_compat () ->
                (* Rust: [replace] returns the old [Option<T>],
                   not the payload. *)
                Some ty
            | "map_or" when Sla_error.is_rattle_compat () -> (
                match args with
                | [ d; c ] -> (
                    match
                      closure_result_with ctx subst env c payload
                    with
                    | Some _ as t -> t
                    | None -> infer_ty ctx subst env d)
                | _ -> None)
            | "ok_or" when Sla_error.is_rattle_compat () -> (
                match args with
                | [ e ] -> (
                    match infer_ty ctx subst env e with
                    | Some err_ty ->
                        Some
                          (Enum_ty
                             (register_res ctx payload err_ty))
                    | None -> None)
                | _ -> None)
            | "ok_or_else" when Sla_error.is_rattle_compat () -> (
                match args with
                | [ c ] -> (
                    match
                      closure_result_with ctx subst env c
                        (Prim Sa_types.Void)
                    with
                    | Some err_ty ->
                        Some
                          (Enum_ty
                             (register_res ctx payload err_ty))
                    | None -> None)
                | _ -> None)
            | _ -> None)
       | None ->
           (match ty with
            | Struct_ty tname | Enum_ty tname ->
                (match slabob_user_method ctx tname mname with
                 | Some (f, _) -> Some f.ret_ty
                 | None when mname = "clone" -> Some ty
                 | None
                   when (tname = "u128" || tname = "i128")
                        && List.mem mname
                             [ "checked_add"; "checked_sub";
                               "checked_mul"; "checked_div";
                               "checked_rem"; "checked_shl";
                               "checked_shr"; "checked_neg";
                               "checked_pow" ] ->
                     (* slabob R7-C: bob Strict checked_* over
                        u128 registers Option<u128> *)
                     Some (Enum_ty (register_opt ctx ty))
                 | None
                   when tname = "i128"
                        && List.mem mname
                             [ "checked_abs";
                               "checked_add_unsigned";
                               "checked_sub_unsigned" ] ->
                     Some (Enum_ty (register_opt ctx ty))
                 | None
                   when tname = "u128"
                        && List.mem mname
                             [ "checked_add_signed";
                               "checked_sub_signed" ] ->
                     Some (Enum_ty (register_opt ctx ty))
                 | None
                   when (tname = "u128" || tname = "i128")
                        && List.mem mname
                             [ "wrapping_add"; "wrapping_sub";
                               "wrapping_mul"; "wrapping_div";
                               "wrapping_rem"; "wrapping_neg";
                               "wrapping_shl"; "wrapping_shr";
                               "wrapping_pow"; "saturating_add";
                               "saturating_sub"; "saturating_mul";
                               "saturating_div"; "saturating_rem";
                               "saturating_pow" ] ->
                     Some ty
                 | None
                   when tname = "i128"
                        && List.mem mname
                             [ "wrapping_abs"; "saturating_neg";
                               "saturating_abs";
                               "wrapping_add_unsigned";
                               "wrapping_sub_unsigned";
                               "saturating_add_unsigned";
                               "saturating_sub_unsigned" ] ->
                     Some ty
                 | None
                   when tname = "u128"
                        && List.mem mname
                             [ "wrapping_add_signed";
                               "wrapping_sub_signed";
                               "saturating_add_signed";
                               "saturating_sub_signed" ] ->
                     Some ty
                 | None
                   when (tname = "u128" || tname = "i128")
                        && List.mem mname
                             [ "overflowing_add"; "overflowing_sub";
                               "overflowing_mul"; "overflowing_div";
                               "overflowing_rem"; "overflowing_shl";
                               "overflowing_shr"; "overflowing_neg";
                               "overflowing_pow" ] ->
                     Some
                       (Struct_ty
                          (register_pair ctx ty (Prim Sa_types.I1)))
                 | None
                   when tname = "i128"
                        && List.mem mname
                             [ "overflowing_abs";
                               "overflowing_add_unsigned";
                               "overflowing_sub_unsigned" ] ->
                     Some
                       (Struct_ty
                          (register_pair ctx ty (Prim Sa_types.I1)))
                 | None
                   when tname = "u128"
                        && List.mem mname
                             [ "overflowing_add_signed";
                               "overflowing_sub_signed" ] ->
                     Some
                       (Struct_ty
                          (register_pair ctx ty (Prim Sa_types.I1)))
                 | None
                   when (tname = "u128" || tname = "i128")
                        && List.mem mname
                             [ "leading_zeros"; "trailing_zeros";
                               "count_ones" ] ->
                     Some (Prim Sa_types.U32)
                 | None
                   when (tname = "u128" || tname = "i128")
                        && (mname = "to_le_bytes"
                            || mname = "to_be_bytes") ->
                     Some (Array_ty (Prim Sa_types.U8, 16))
                 | None when atomic_prim_of_name tname <> None -> (
                     match mname with
                     | "load" | "swap" when tname = "AtomicBool" ->
                         Some (Prim Sa_types.I1)
                     | "load" | "fetch_add" | "fetch_sub" | "swap" ->
                         Some (Prim Sa_types.U64)
                     | "store" -> Some (Prim Sa_types.Void)
                     | _ -> None)
                 | None when simd_lane_ty tname <> None -> (
                     match simd_lane_ty tname with
                     | Some (elem, lanes) -> (
                         match mname with
                         | "to_array" ->
                             Some (Array_ty (Prim elem, lanes))
                         | "simd_eq" | "simd_ne" | "simd_lt"
                         | "simd_le" | "simd_gt" | "simd_ge" ->
                             Some (Struct_ty (simd_mask_name tname))
                         | "abs" | "floor" | "ceil" | "sqrt"
                         | "round" | "trunc" | "fract"
                         | "simd_max" | "simd_min" | "clamp" ->
                             Some ty
                         | "reduce_sum" | "reduce_min"
                         | "reduce_max" | "extract" ->
                             Some (Prim elem)
                         | "replace" -> Some ty
                         | _ -> None)
                     | None -> None)
                 | None when simd_of_mask_name tname <> None -> (
                     match simd_of_mask_name tname with
                     | Some base -> (
                         match mname with
                         | "select" -> Some (Struct_ty base)
                         | "to_bitmask" -> Some (Prim Sa_types.U64)
                         | "any" | "all" -> Some (Prim Sa_types.I1)
                         | _ -> None)
                     | None -> None)
                 | None ->
                     (match
                        resolve_using_ext ctx subst env e.espan recv
                          mname args
                      with
                      | Some (_, f) -> Some f.ret_ty
                      | None -> None))
            | Vec_ty elem ->
                (match mname with
                 | "get" | "get_mut" -> (
                     match args with
                     | [ { edesc = Call ("__sla_range", _); _ } ] ->
                         Some (Enum_ty (register_opt ctx (Slice_ty elem)))
                     | _ ->
                         (* slabob r9l: [get_mut(i)] is
                            [Option<&mut T>], not [Option<&T>]
                            (bob render/draw.rt:618
                            [while let (Some(l), true) =
                            (out.get_mut(j), ..)] then
                            [l.put(i)] through the [Put]
                            trait's [&mut self]); typing the
                            payload readonly made the trait
                            dispatch reject a mutable place.
                            The range form keeps the plain
                            slice-view payload. *)
                         Some
                           (Enum_ty
                              (register_opt ctx
                                 (if mname = "get_mut" then
                                    Mut_ref_ty elem
                                  else
                                    (* slabob r9n: element already
                                       a borrow: payload is the
                                       [&T] word itself. *)
                                    match elem with
                                    | Ref_ty _ -> elem
                                    | _ -> Ref_ty elem))))
                 | "first" | "last" | "front" | "back" | "next" ->
                     (* shardF: [m.keys().next()] -- keys()
                        lowers to a Vec, next() is its first
                        element as [Option<&K>]. *)
                     Some (Enum_ty (register_opt ctx (match elem with Ref_ty _ -> elem | _ -> Ref_ty elem)))
                 | "is_empty" -> Some (Prim Sa_types.I1)
                 | "as_slice" -> Some (Slice_ty elem)
                 | "pop" | "pop_front" | "pop_back" ->
                     if ctx.user_option then None
                     else Some (Enum_ty (register_opt ctx elem))
                 | "clear" when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.Void)
                 | "push" | "push_back" | "push_front" | "insert" | "truncate"
                 | "resize" | "extend" | "extend_from_slice"
                 | "sort" | "sort_by" | "sort_by_key" | "retain"
                 | "dedup" | "reverse" | "append" | "rotate_left" | "rotate_right" | "shrink_to_fit" | "shrink_to" | "reserve"
                 | "reserve_exact" ->
                     Some (Prim Sa_types.Void)
                 (* slabob r9j: [try_reserve_exact(n)] (bob
                    render.rt:5394) really reserves; the
                    [Result<(), TryReserveError>] error
                    payload is modelled as a [u64] word
                    (allocation failure aborts in lowering,
                    see the warning there). *)
                 | "try_reserve" | "try_reserve_exact"
                   when Sla_error.is_rattle_compat () ->
                     Some
                       (Enum_ty
                          (register_res ctx (Prim Sa_types.I64)
                             (Prim Sa_types.U64)))
                 | "len" | "capacity" -> Some (Prim Sa_types.U64)
                 | "contains" -> Some (Prim Sa_types.I1)
                 | "clone" | "split_off" -> Some (Vec_ty (container_elem_ty ctx elem))
                 | "remove" | "swap_remove" -> Some elem
                 | "swap_remove_front" | "swap_remove_back"
                   when Sla_error.is_rattle_compat () ->
                     (* shardN: VecDeque swap-remove is an
                        [Option] (None out of bounds), unlike
                        Vec [swap_remove] which panics. *)
                     if ctx.user_option then None
                     else Some (Enum_ty (register_opt ctx elem))
                 | "drain" | "range" -> Some (Iter_ty elem)
                 | "as_mut_slice" | "make_contiguous" ->
                     Some (Slice_ty elem)
                 | "as_slices" | "as_mut_slices"
                   when Sla_error.is_rattle_compat () ->
                     Some (Array_ty (Slice_ty elem, 2))
                 | "first_mut" | "last_mut" | "front_mut"
                 | "back_mut" ->
                     Some
                       (Enum_ty
                          (register_opt ctx (Mut_ref_ty elem)))
                 | "iter" | "iter_mut" | "into_iter" ->
                     Some (Iter_ty elem)
                 | "count" -> Some (Prim Sa_types.U64)
                 | "max" | "min" when Sla_error.is_rattle_compat () ->
                     Some (Enum_ty (register_opt ctx elem))
                 | "fold" when Sla_error.is_rattle_compat () -> (
                     match args with
                     | [ init; c ] ->
                         fold_acc_ty ctx subst env init c elem
                     | _ -> None)
                 | "any" | "all" -> Some (Prim Sa_types.I1)
                 | "product" when Sla_error.is_rattle_compat () ->
                     Some elem
                 | "for_each" when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.Void)
                 | "nth" when Sla_error.is_rattle_compat () ->
                     Some (Enum_ty (register_opt ctx elem))
                 | "filter_map"
                   when Sla_error.is_rattle_compat () -> (
                     match args with
                     | [ c ] -> (
                         match
                           closure_result_with ctx subst env c
                             elem
                         with
                         | Some u -> (
                             match opt_payload_of ctx u with
                             | Some payload ->
                                 Some
                                   (Vec_ty
                                      (container_elem_ty ctx
                                         payload))
                             | None -> None)
                         | None -> None)
                     | _ -> None)
                 | "position" ->
                     Some
                       (Enum_ty
                          (register_opt ctx (Prim Sa_types.U64)))
                 (* slabob r9c2 std small surface *)
                 | "binary_search" when Sla_error.is_rattle_compat () ->
                     Some
                       (Enum_ty
                          (register_res ctx (Prim Sa_types.U64)
                             (Prim Sa_types.U64)))
                 | ("starts_with" | "ends_with") when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.I1)
                 | "to_vec" | "collect" | "cloned" | "copied"
                   when Sla_error.is_rattle_compat () ->
                     (* shardK: cloned/copied after map/filter
                        materialisation is the Vec itself. *)
                     Some (Vec_ty (container_elem_ty ctx elem))
                 | "copy_from_slice"
                   when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.Void)
                 | "as_flattened" when Sla_error.is_rattle_compat () -> (
                     match flatten_inner_ty ctx elem with
                     | Some inner -> Some (Slice_ty inner)
                     | None -> None)
                 | _ -> None)
            | Iter_ty elem ->
                (match mname with
                 | "enumerate" ->
                     Some
                       (Iter_ty
                          (Struct_ty
                             (register_pair ctx
                                (Prim Sa_types.U64) elem)))
                 | "zip" -> (
                     match args with
                     | [ other ] -> (
                         (* IntoIterator argument ([zip(&look)]):
                            element is the container element. *)
                         let oelem =
                           match infer_ty ctx subst env other with
                           | Some (Iter_ty elem2) -> Some elem2
                           | Some
                               ( Vec_ty elem2 | Slice_ty elem2
                               | Array_ty (elem2, _)
                               | Ref_ty
                                   ( Vec_ty elem2 | Slice_ty elem2
                                   | Array_ty (elem2, _) )
                               | Mut_ref_ty
                                   ( Vec_ty elem2 | Slice_ty elem2
                                   | Array_ty (elem2, _) ) )
                             when Sla_error.is_rattle_compat () ->
                               Some elem2
                           | _ -> None
                         in
                         match oelem with
                         | Some elem2 ->
                             Some
                               (Iter_ty
                                  (Struct_ty
                                     (register_pair ctx elem
                                        elem2)))
                         | None -> Some (Iter_ty elem))
                     | _ -> Some (Iter_ty elem))
                 | "rev" | "skip" | "take" | "filter" | "chain"
                 | "step_by" | "cloned" | "copied" ->
                     Some (Iter_ty elem)
                 | "take_while" when Sla_error.is_rattle_compat () ->
                     Some (Vec_ty (container_elem_ty ctx elem))
                 | "flatten" when Sla_error.is_rattle_compat () -> (
                     (* shardG: [Iterator<Item = Option<T>>]
                        flatten materialises a [Vec<T>] in
                        lowering, like filter/map.  shardAC:
                        [Item = Vec<T>] (qr interleave) likewise. *)
                     match elem with
                     | Vec_ty payload ->
                         Some
                           (Vec_ty
                              (container_elem_ty ctx payload))
                     | _ -> (
                         match opt_payload_of ctx elem with
                         | Some payload ->
                             Some
                               (Vec_ty
                                  (container_elem_ty ctx payload))
                         | None -> None))
                 | "count" | "len" -> Some (Prim Sa_types.U64)
                 | "any" | "all" -> Some (Prim Sa_types.I1)
                 | "for_each" when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.Void)
                 | "filter_map"
                   when Sla_error.is_rattle_compat () -> (
                     (* shardW: closure yields [Option<U>];
                        the modelled adaptor materialises
                        [Vec<U>] like map/filter. *)
                     match args with
                     | [ c ] -> (
                         match
                           closure_result_with ctx subst env c
                             elem
                         with
                         | Some u -> (
                             match opt_payload_of ctx u with
                             | Some payload ->
                                 Some
                                   (Vec_ty
                                      (container_elem_ty ctx
                                         payload))
                             | None -> None)
                         | None -> None)
                     | _ -> None)
                 | "position" | "rposition" ->
                     Some
                       (Enum_ty
                          (register_opt ctx (Prim Sa_types.U64)))
                 | "sum" | "product" -> Some elem
                 (* rt2sla cluster24: rattle [find] yields
                    [Option<&T>] (lowering stores the element
                    address); register that enum, not
                    [Option<T>], or lowering dies on the
                    undeclared [__sla_opt_ref_*]. *)
                 | "find" when Sla_error.is_rattle_compat () ->
                     Some
                       (Enum_ty
                          (register_opt ctx
                             (match elem with
                              | Ref_ty _ | Mut_ref_ty _ -> elem
                              | _ ->
                                  if
                                    iter_spine_owned
                                      (fun root ->
                                        match root.edesc with
                                        | Ref _ | Ref_mut _ -> true
                                        | _ -> (
                                            match
                                              infer_ty ctx subst
                                                env root
                                            with
                                            | Some
                                                ( Ref_ty _
                                                | Mut_ref_ty _ ) ->
                                                true
                                            | _ -> false))
                                      recv
                                  then elem
                                  else if iter_spine_mut recv then
                                    Mut_ref_ty elem
                                  else Ref_ty elem)))
                 | "find" | "max" | "min" | "last" | "nth" | "next" ->
                     Some (Enum_ty (register_opt ctx elem))
                 | "collect" -> Some (Vec_ty (container_elem_ty ctx elem))
                 | "collect<ptr>"
                   when elem = Prim Sa_types.U8
                        || (elem = Prim Sa_types.U32
                            && Sla_error.is_rattle_compat ()) ->
                     (* shardK: char (u32) collect to String. *)
                     Some (Prim Sa_types.Ptr)
                 | _ when String.length mname > 12
                          && String.sub mname 0 12
                             = "collect<vec_"
                          && mname
                             = "collect<vec_"
                               ^ Sla_ast.ty_mangle elem ^ ">" ->
                     Some (Vec_ty (container_elem_ty ctx elem))
                 | "fold" ->
                     (match args with
                      | [ init; c ] -> fold_acc_ty ctx subst env init c elem
                      | _ -> None)
                 | "map" ->
                     (match args with
                      | [ c ] ->
                          (match closure_result_with ctx subst env c elem with
                           | Some u -> Some (Vec_ty (container_elem_ty ctx u))
                           | None -> None)
                      | _ -> None)
                 | "partition" when Sla_error.is_rattle_compat () ->
                     (* shardAW: [(Vec<Item>, Vec<Item>)]
                        (rt_list_partition). *)
                     Some
                       (Struct_ty
                          (register_pair ctx (Vec_ty elem)
                             (Vec_ty elem)))
                 | "unzip" when Sla_error.is_rattle_compat () -> (
                     (* shardAW: [(Vec<A>, Vec<B>)] over pair
                        elements (rt_list_split). *)
                     match elem with
                     | Struct_ty pname -> (
                         match struct_fields_of ctx pname with
                         | Some [ ("0", a); ("1", b) ] ->
                             Some
                               (Struct_ty
                                  (register_pair ctx (Vec_ty a)
                                     (Vec_ty b)))
                         | _ -> None)
                     | _ -> None)
                 | _ -> None)
            | Box_ty elem ->
                (match mname with
                 | "clone" -> Some (Box_ty elem)
                 | _ ->
                     infer_method_ty ctx subst env e
                       { recv with edesc = Deref recv }
                       mname args)
            | Rc_ty (kind, elem) ->
                (match mname with
                 | "clone" -> Some (Rc_ty (kind, elem))
                 | "strong_count" | "weak_count" ->
                     Some (Prim Sa_types.I32)
                 | "downgrade" when kind <> Weak ->
                     Some (Rc_ty (Weak, elem))
                 | "upgrade" when kind = Weak ->
                     Some
                       (Enum_ty
                          (register_opt ctx (Rc_ty (Rc, elem))))
                 | _ ->
                     infer_method_ty ctx subst env e
                       { recv with edesc = Deref recv }
                       mname args)
            | Array_ty (elem, _) ->
                (match mname with
                 | "iter" | "iter_mut" | "into_iter" ->
                     Some (Iter_ty elem)
                 | "len" -> Some (Prim Sa_types.U64)
                 | "is_empty" -> Some (Prim Sa_types.I1)
                 | "as_slice" | "as_mut_slice" ->
                     Some (Slice_ty elem)
                 | "get" | "get_mut" -> (
                     (* slabob bob-feed: [[u8; 16]].get(..n) is
                        [Option<&[u8]>] (bob text.rt:50
                        [b.get(..self.len()).and_then(..)]);
                        without registering the Option enum the
                        lowering dispatch rejected the chained
                        [and_then].  Mirrors the Slice branch. *)
                     match args with
                     | [ { edesc = Call ("__sla_range", _); _ } ] ->
                         Some
                           (Enum_ty
                              (register_opt ctx (Slice_ty elem)))
                     | _ ->
                         Some
                           (Enum_ty
                              (register_opt ctx
                                 (if mname = "get_mut" then
                                    Mut_ref_ty elem
                                  else
                                    match elem with
                                    | Ref_ty _ -> elem
                                    | _ -> Ref_ty elem))))
                 | "first" | "last" ->
                     Some
                       (Enum_ty
                          (register_opt ctx
                             (match elem with
                              | Ref_ty _ -> elem
                              | _ -> Ref_ty elem)))
                 | "first_mut" | "last_mut" ->
                     Some
                       (Enum_ty
                          (register_opt ctx (Mut_ref_ty elem)))
                 | "binary_search" when Sla_error.is_rattle_compat () ->
                     Some
                       (Enum_ty
                          (register_res ctx (Prim Sa_types.U64)
                             (Prim Sa_types.U64)))
                 | ("starts_with" | "ends_with") when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.I1)
                 | "to_vec" when Sla_error.is_rattle_compat () ->
                     Some (Vec_ty (container_elem_ty ctx elem))
                 | "copy_from_slice"
                   when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.Void)
                 | "as_flattened" when Sla_error.is_rattle_compat () -> (
                     match flatten_inner_ty ctx elem with
                     | Some inner -> Some (Slice_ty inner)
                     | None -> None)
                 | _ -> None)
            | Slice_ty elem ->
                (match mname with
                 | "len" -> Some (Prim Sa_types.I32)
                 | "is_empty" -> Some (Prim Sa_types.I1)
                 | "get" | "get_mut" -> (
                     match args with
                     | [ { edesc = Call ("__sla_range", _); _ } ] ->
                         Some (Enum_ty (register_opt ctx (Slice_ty elem)))
                     | _ ->
                         (* slabob r9l: [get_mut(i)] is
                            [Option<&mut T>], not [Option<&T>]
                            (bob render/draw.rt:618
                            [while let (Some(l), true) =
                            (out.get_mut(j), ..)] then
                            [l.put(i)] through the [Put]
                            trait's [&mut self]); typing the
                            payload readonly made the trait
                            dispatch reject a mutable place.
                            The range form keeps the plain
                            slice-view payload. *)
                         Some
                           (Enum_ty
                              (register_opt ctx
                                 (if mname = "get_mut" then
                                    Mut_ref_ty elem
                                  else
                                    (* slabob r9n: element already
                                       a borrow: payload is the
                                       [&T] word itself. *)
                                    match elem with
                                    | Ref_ty _ -> elem
                                    | _ -> Ref_ty elem))))
                 | "first" | "last" ->
                     Some (Enum_ty (register_opt ctx (match elem with Ref_ty _ -> elem | _ -> Ref_ty elem)))
                 | "first_mut" | "last_mut" ->
                     Some (Enum_ty (register_opt ctx (Mut_ref_ty elem)))
                 | "clone" -> Some (Slice_ty elem)
                 | "iter" | "iter_mut" | "into_iter" ->
                     Some (Iter_ty elem)
                 | "skip" | "take"
                   when Sla_error.is_rattle_compat () ->
                     Some (Iter_ty elem)
                 | "binary_search" when Sla_error.is_rattle_compat () ->
                     Some
                       (Enum_ty
                          (register_res ctx (Prim Sa_types.U64)
                             (Prim Sa_types.U64)))
                 | ("starts_with" | "ends_with") when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.I1)
                 | "to_vec" when Sla_error.is_rattle_compat () ->
                     Some (Vec_ty (container_elem_ty ctx elem))
                 | "copy_from_slice"
                   when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.Void)
                 | "as_flattened" when Sla_error.is_rattle_compat () -> (
                     match flatten_inner_ty ctx elem with
                     | Some inner -> Some (Slice_ty inner)
                     | None -> None)
                 | _ -> None)
            | Prim (Sa_types.F64 | Sa_types.F32 as ft) ->
                (match mname with
                 | "is_nan" | "is_finite" | "is_infinite"
                 | "is_sign_positive" | "is_sign_negative" ->
                     Some (Prim Sa_types.I1)
                 | "to_bits" ->
                     Some
                       (Prim
                          (if ft = Sa_types.F64 then Sa_types.U64
                           else Sa_types.U32))
                 | "abs" | "sqrt" | "floor" | "ceil" | "round" | "clamp"
                 | "trunc" | "fract" | "signum" | "sin" | "cos"
                 | "tan" | "asin" | "acos" | "atan" | "exp" | "ln"
                 | "log2" | "log10" | "powf" | "powi" | "atan2"
                 | "min" | "max" | "rem_euclid" | "hypot" ->
                     Some (Prim ft)
                 | _ -> None)
            | Prim Sa_types.Ptr ->
                (match mname with
                 | "len" -> Some (Prim Sa_types.I32)
                 | "is_empty" -> Some (Prim Sa_types.I1)
                 | "as_bytes" -> Some (Slice_ty (Prim Sa_types.U8))
                 | "bytes" -> Some (Iter_ty (Prim Sa_types.U8))
                 | "as_str" -> Some (Prim Sa_types.Ptr)
                 | "to_string" | "to_owned" | "clone" | "into" ->
                     (* shardK: [.into()] to [String]. *)
                     Some (Prim Sa_types.Ptr)
                 | ("starts_with" | "ends_with") when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.I1)
                 | "into_bytes" when Sla_error.is_rattle_compat () ->
                     Some (Vec_ty (Prim Sa_types.U8))
                 | "chars" -> Some (Iter_ty (Prim Sa_types.U32))
                 | "to_ascii_lowercase" | "to_ascii_uppercase"
                 | "to_lowercase" | "to_uppercase" ->
                     (* shardX: str/String case conversion
                        (frontend-native; the translator no
                        longer rewrites to_ascii_case). *)
                     Some (Prim Sa_types.Ptr)
                 | "is_ascii" -> Some (Prim Sa_types.I1)
                 | "repeat" when Sla_error.is_rattle_compat () ->
                     (* shardAD (L6): [str::repeat] desugars in
                        [rewrite_method_call]. *)
                     Some (Prim Sa_types.Ptr)
                 | "escape_default" when Sla_error.is_rattle_compat () ->
                     (* shardAW: [str::escape_default] desugars
                        to the prelude helper in
                        [rewrite_method_call] (the iterator
                        form is materialised as a String). *)
                     Some (Prim Sa_types.Ptr)
                 | "into_owned" when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.Ptr)
                 | "replace" when Sla_error.is_rattle_compat () ->
                     Some (Prim Sa_types.Ptr)
                 | "make_ascii_lowercase" | "make_ascii_uppercase" ->
                     Some (Prim Sa_types.Void)
                 | "get" -> (
                     match args with
                     | [ { edesc = Call ("__sla_range", _); _ } ] ->
                         Some
                           (Enum_ty
                              (register_opt ctx (Prim Sa_types.Ptr)))
                     | _ -> None)
                 | _ -> None)
            | Ref_ty inner | Mut_ref_ty inner ->
                (* method call through a borrow receiver *)
                infer_method_ty ctx subst env e
                  { recv with edesc = Deref recv } mname args
                |> (fun t ->
                     match t with
                     | Some _ -> t
                     | None ->
                         (match inner with
                          | Struct_ty tname | Enum_ty tname -> (
                              match
                                Hashtbl.find_opt ctx.methods
                                  (tname, mname)
                              with
                              | Some (f, _) -> Some f.ret_ty
                              | None -> None)
                          | _ -> None))
            | Refcell_ty elem ->
                (match mname with
                 (* shardV: mirrors sla_lower static_ty --
                    [borrow_mut]/[get_mut] guards are [&mut],
                    [try_borrow*] yield a [Result] whose Err
                    payload is the BorrowError message. *)
                 | "borrow" -> Some (Ref_ty elem)
                 | "borrow_mut" | "get_mut" ->
                     Some (Mut_ref_ty elem)
                 | "try_borrow" ->
                     Some
                       (Enum_ty
                          (register_res ctx (Ref_ty elem)
                             (Struct_ty "__SlaBorrowError")))
                 | "try_borrow_mut" ->
                     Some
                       (Enum_ty
                          (register_res ctx (Mut_ref_ty elem)
                             (Struct_ty "__SlaBorrowMutError")))
                 | "get" | "take" | "replace" | "into_inner" ->
                     Some elem
                 | "set" -> Some (Prim Sa_types.Void)
                 | _ -> None)
            | Map_ty (kind, key, valty) ->
                (* shardAZ: fix unresolved key/value refs from
                   a concrete [insert]/[get] use, mirroring
                   lowering's [coll_resolve_key] /
                   [coll_fix_valty] (legacy i32/i64 scalar
                   values keep [valty] [None]).  Only concrete
                   inferred types fix a ref, so template
                   validation cannot poison an instantiation. *)
                let fix_key arg =
                  if !key = None && Sla_error.is_rattle_compat ()
                  then begin
                    (* shardBH: a tuple literal key infers as a
                       fixed array when homogeneous, so read
                       the pair shape off the literal itself;
                       a pair-typed binding/call infers as the
                       generated pair struct. *)
                    let rec key_of_expr e =
                      match e.edesc with
                      | Ref inner | Ref_mut inner ->
                          key_of_expr inner
                      | Array_lit [ a; b ] -> (
                          match (key_of_expr a, key_of_expr b) with
                          | Some ka, Some kb ->
                              Some (Pair_key (ka, kb))
                          | _ -> None)
                      | _ -> (
                          match
                            try infer_ty ctx subst env e
                            with _ -> None
                          with
                          | Some (Ref_ty t | Mut_ref_ty t) ->
                              coll_key_of_ty t
                          | Some t -> coll_key_of_ty t
                          | None -> None)
                    in
                    match key_of_expr arg with
                    | Some k ->
                        register_coll_key_struct ctx k;
                        key := Some k
                    | None -> ()
                  end
                in
                (match (mname, args) with
                 | "insert", [ k; v ] ->
                     fix_key k;
                     if
                       !valty = None
                       && Sla_error.is_rattle_compat ()
                     then
                       (match
                          try infer_ty ctx subst env v
                          with _ -> None
                        with
                        | Some (Prim (Sa_types.I32 | Sa_types.I64)) ->
                            ()
                        | Some t
                          when not (ty_mentions_ty_var t) -> (
                            match t with
                            | Generic_ty _ | Closure_ty _
                            | Iter_ty _ | Future_ty _ | Task_ty _ ->
                                ()
                            | _ ->
                                valty :=
                                  Some
                                    (container_elem_ty ctx t))
                        | _ -> ())
                 | ( "get" | "get_mut" | "contains_key"
                   | "remove" | "entry" ),
                   k :: _ ->
                     fix_key k
                 | _ -> ());
                let vty = coll_val_ty key valty in
                (match mname with
                 | "insert" | "remove" when !valty <> None ->
                     (* shardF: [Option<V>] old/removed value
                        for aggregate values; the legacy scalar
                        surface (void insert, fused remove)
                        keeps its historic typing. *)
                     Some (Enum_ty (register_opt ctx vty))
                 | "insert" -> Some (Prim Sa_types.Void)
                 | "get"
                   when !valty <> None
                        || Sla_error.is_rattle_compat () ->
                     (* shardAZ: legacy scalar values ([valty]
                        [None]) also yield [Option<&scalar>] in
                        rattle-compat; [coll_val_ty] names the
                        legacy width.  Native SLA keeps the
                        unit-10 loud reject (test_sla negatives
                        "reject bare get" etc.). *)
                     Some
                       (Enum_ty (register_opt ctx (Ref_ty vty)))
                 | "get_mut"
                   when !valty <> None
                        || Sla_error.is_rattle_compat () ->
                     Some
                       (Enum_ty
                          (register_opt ctx (Mut_ref_ty vty)))
                 | "values" -> Some (Vec_ty vty)
                 | ("iter" | "into_iter")
                   when Sla_error.is_rattle_compat () ->
                     (* shardAW: rt_hashtbl_fold. *)
                     let kty =
                       match !key with
                       | Some k -> ty_of_coll_key k
                       | None -> Prim Sa_types.Ptr
                     in
                     Some
                       (Iter_ty
                          (Struct_ty
                             (register_pair ctx kty vty)))
                 | "iter_mut" when Sla_error.is_rattle_compat () ->
                     (* shardBI: value-form [iter_mut] (the
                        for-head binds through [get_mut];
                        see [map_iter_repair]). *)
                     let kty =
                       match !key with
                       | Some k -> ty_of_coll_key k
                       | None -> Prim Sa_types.Ptr
                     in
                     Some
                       (Iter_ty
                          (Struct_ty
                             (register_pair ctx kty
                                (Mut_ref_ty vty))))
                 | "values_mut"
                   when Sla_error.is_rattle_compat () ->
                     Some (Iter_ty (Mut_ref_ty vty))
                 | "keys" ->
                     Some
                       (Vec_ty
                          (match !key with
                           | Some k -> ty_of_coll_key k
                           | None -> Prim Sa_types.Ptr))
                 | "clear" -> Some (Prim Sa_types.Void)
                 | "contains_key" | "is_empty" ->
                     Some (Prim Sa_types.I1)
                 | "clone" -> Some (Map_ty (kind, key, valty))
                 | "len" -> Some (Prim Sa_types.I32)
                 | _ -> None)
            | Set_ty (_, key) ->
                (match mname with
                 | ("iter" | "into_iter")
                   when Sla_error.is_rattle_compat () ->
                     (* shardBI: set [iter()] materialises
                        the keys snapshot in
                        [bi_iter_value_rewrite]. *)
                     Some
                       (Iter_ty
                          (match !key with
                           | Some k -> ty_of_coll_key k
                           | None -> Prim Sa_types.Ptr))
                 | "clear" -> Some (Prim Sa_types.Void)
                 | "insert" | "contains" | "remove" ->
                     Some (Prim Sa_types.I1)
                 | "clone" -> Some ty
                 | "len" -> Some (Prim Sa_types.I32)
                 | _ -> None)
            | Prim t ->
                (* Slabob P0-D: primitive receiver dispatch
                   (borrow receivers reach here through the
                   P0-E Deref arm above)
                   (user impl method first, then the builtin
                   inherent surface). *)
                (match slabob_prim_user_method ctx t mname with
                 | Some (f, _) -> Some f.ret_ty
                 | None -> (
                     match slabob_prim_method_ret ctx t mname with
                     | Some _ as hit -> hit
                     | None ->
                         (* [using] extension on a primitive
                            receiver (BI chain:
                            [base.add_bonus(5).double()]); without
                            this the chained receiver type is
                            unknown and the outer extension never
                            resolves. *)
                         (match
                            resolve_using_ext ctx subst env e.espan
                              recv mname args
                          with
                          | Some (_, f) -> Some f.ret_ty
                          | None -> None)))
            | _ ->
                (match
                   resolve_using_ext ctx subst env e.espan recv mname
                     args
                 with
                 | Some (_, f) -> Some f.ret_ty
                 | None -> None))))
  | None ->
      (match (recv.edesc, mname) with
       | Method_call (vrecv, "pop", []), "unwrap" ->
           (match infer_ty ctx subst env vrecv with
            | Some (Vec_ty elem) -> Some elem
            | _ -> None)
       | Method_call (mrecv, "remove", [ _ ]),
         ("unwrap_or_default" | "unwrap_or") ->
           (match infer_ty ctx subst env mrecv with
            | Some (Map_ty (_, key, valty)) ->
                Some (coll_val_ty key valty)
            | _ -> None)
       | Method_call (mrecv, "entry", [ _ ]),
         ("or_insert_with" | "or_insert" | "or_default") ->
           (* shardAA: map entry API (ococrt media_limit
              set_session [sessions.entry(id)
              .or_insert_with(HashMap::new)]): the result is
              a mutable reference to the entry value. *)
           (match infer_ty ctx subst env mrecv with
            | Some (Map_ty (_, key, valty)) ->
                Some (Mut_ref_ty (coll_val_ty key valty))
            | _ -> None)
       | Method_call (grecv, "copied", []), ("unwrap_or_default" | "unwrap_or") ->
           (match grecv.edesc with
            | Method_call (mrecv, "get", [ _ ]) -> (
                match infer_ty ctx subst env mrecv with
                | Some (Map_ty (_, key, valty)) ->
                    Some (coll_val_ty key valty)
                | _ -> None)
            | _ ->
                (* Vec/slice [get(i).copied().unwrap_or(v)]
                   payload, mirroring lowering static_ty. *)
                (match infer_ty ctx subst env grecv with
                 | Some ty -> (
                     match opt_payload_of ctx ty with
                     | Some (Ref_ty elem | Mut_ref_ty elem) ->
                         Some elem
                     | Some payload -> Some payload
                     | None -> None)
                 | None -> None))
       | _ -> None))))))))))

(* Result type of a one-parameter closure applied to a
   payload of type [payload] (the [Option.map]/[and_then]
   argument shape). *)
and closure_result_with ctx subst env (c : expr) payload : ty option =
  match c.edesc with
  | Closure (params, cret, body) ->
      (match closure_ret_ann ctx subst c.espan cret with
       | Some _ as t -> t
       | None -> (
           match params with
           | [ p ] ->
               let env' = (p.cpname, payload) :: env in
               infer_ty ctx subst env' body
           | [] ->
               (* slabob r8a: zero-parameter closure
                  ([ok_or_else(|| ...)]); the payload is
                  unused. *)
               infer_ty ctx subst env body
           | _ -> None))
  | Ident name ->
      (match List.assoc_opt name env with
       | Some (Closure_ty (_, ret)) ->
           Some (resolve_ty ctx subst c.espan ret)
       | _ -> (
           match Hashtbl.find_opt ctx.fn_sigs name with
           | Some f ->
               Some (resolve_ty ctx subst c.espan f.ret_ty)
           | None -> None))
  | Enum_lit (ename, vname, []) ->
      (* shardBE: a bare one-payload tuple-variant
         constructor as the combinator function
         ([.map(Key::Rsa)]); its result is the enum.
         A generic enum name types only against an
         expected type, like the literal itself. *)
      if Hashtbl.mem ctx.genums ename then None
      else
        (match ctor_variant_of ctx ename vname with
         | Some v when v.vtuple && List.length v.vfields = 1 ->
             Some (Enum_ty ename)
         | _ -> None)
  | Generic_enum_lit (ename, targs, vname, []) ->
      (match ctor_variant_of ctx ename vname with
       | Some v when v.vtuple && List.length v.vfields = 1 ->
           let targs' =
             List.map (resolve_ty ctx subst c.espan) targs
           in
           Some
             (Enum_ty (instantiate_enum ctx c.espan ename targs'))
       | _ -> None)
  | Assoc_call (qual, member, []) -> (
      (* shardBE: qualified / turbofish variant constructor
         (see [assoc_ctor_of]). *)
      match assoc_ctor_of ctx qual member with
      | Some (ename, targs_opt) -> (
          match ctor_variant_of ctx ename member with
          | Some v when v.vtuple && List.length v.vfields = 1 -> (
              match targs_opt with
              | Some targs ->
                  let targs' =
                    List.map (resolve_ty ctx subst c.espan) targs
                  in
                  Some
                    (Enum_ty
                       (instantiate_enum ctx c.espan ename targs'))
              | None ->
                  if Hashtbl.mem ctx.genums ename then None
                  else Some (Enum_ty ename))
          | _ -> None)
      | None -> None)
  | _ -> None

(* An integer expression with no width anchor of its own: an
   unsuffixed literal that fits [i32], possibly negated or
   combined with other unanchored literals.  Mirrors the
   lowering's [static_ty] returning [None] for such
   expressions (unit 16), so mono and lowering agree on the
   [fold] accumulator type. *)
and unanchored_int_expr (e : expr) : bool =
  match e.edesc with
  | Int_lit (lexeme, None) -> int_lit_fits_i32 lexeme
  | Unary (_, e') -> unanchored_int_expr e'
  | Binary (op, a, b) ->
      (match op with
       | Eq | Ne | Lt | Le | Gt | Ge | And | Or -> false
       | _ -> unanchored_int_expr a && unanchored_int_expr b)
  | _ -> false

(* Accumulator type of [iter().fold(init, |acc, x| body)]
   (unit 20 slice D): the accumulator parameter annotation
   wins, then an anchored [init] type; an unanchored integer
   [init] takes the element type when the body combines the
   accumulator with the element (the referee typechecks the
   accumulator parameter from [init] and the body together),
   and otherwise the body type with the accumulator read as
   [i32]. *)
and fold_acc_ty ctx subst env (init : expr) (c : expr) elem : ty option =
  match c.edesc with
  | Closure (params, cret, body) ->
      (match params with
       | [ pa; px ] -> (
           (* shardM2: the fold closure returns the
              accumulator, so a written return annotation
              names it directly. *)
           match closure_ret_ann ctx subst c.espan cret with
           | Some _ as t -> t
           | None -> (
           match pa.cpty with
            | Some t -> Some (resolve_ty ctx subst c.espan t)
            | None ->
                let init_anchored =
                  if unanchored_int_expr init then None
                  else infer_ty ctx subst env init
                in
                (match init_anchored with
                 | Some _ as t -> t
                 | None ->
                     let env_e =
                       (pa.cpname, elem) :: (px.cpname, elem) :: env
                     in
                     (match infer_ty ctx subst env_e body with
                      | Some t when t = elem -> Some elem
                      | _ ->
                          let env_i =
                            (pa.cpname, Prim Sa_types.I32)
                            :: (px.cpname, elem) :: env
                          in
                          (match infer_ty ctx subst env_i body with
                           | Some (Prim Sa_types.I1) ->
                               (* An unanchored integer [init]
                                  cannot seed a bool
                                  accumulator; read the
                                  accumulator as [i32] and let
                                  the body-type check reject a
                                  bool-returning closure. *)
                               Some (Prim Sa_types.I32)
                           | Some _ as t -> t
                           | None -> Some (Prim Sa_types.I32))))))
       | _ -> None)
  | Ident name ->
      (match List.assoc_opt name env with
       | Some (Closure_ty ([ a; _ ], _)) -> Some a
       | _ -> None)
  | _ -> None

and instantiate_fn ctx span name args =
  let mangled = mangle_args name args in
  if Hashtbl.mem ctx.fn_started mangled then mangled
  else begin
    let template =
      match Hashtbl.find_opt ctx.gfns name with
      | Some f -> f
      | None ->
          err span
            (Printf.sprintf "'%s' is not a generic function" name)
    in
    if List.length args <> List.length template.ftparams then
      err span
        (Printf.sprintf
           "generic function '%s' takes %d type argument(s), got %d"
           name
           (List.length template.ftparams)
           (List.length args));
    (* slabob r8a GHA fix: [fn_started] is marked only after
       resolution and the &mut-return freeze check below have
       succeeded.  The let-lookahead scan speculatively
       instantiates calls and swallows errors; marking started
       first poisoned the set, so the real rewrite returned a
       mangled name with no registered signature and crashed
       with [Not_found] instead of the freeze rejection. *)
    let subst = List.combine template.ftparams args in
    let params =
      List.map
        (fun (p : param) ->
           resolve_param ctx subst span p)
        template.params
    in
    let ret_ty = resolve_ty ctx subst span template.ret_ty in
    (match ret_ty with
     | Mut_ref_ty elem when not (ty_mentions_ty_var elem) ->
         (* slabob P0-E: a still-generic instantiation (a
            delegation body inside another generic template,
            e.g. bob's cold [AtMut] forwarding to [super])
            defers the freeze to the concrete instantiation;
            the declaration itself compiles, any concrete
            call is rejected here *)
         err span
           (Printf.sprintf
              "generic function '%s' returns &mut: &mut return \
               values are frozen (the unified &mut rule: &mut \
               is parameter-only and never escapes the call)"
              name)
     | _ -> ());
    (* Register the signature before rewriting the body so
       recursive instantiations resolve.  [fn_started] and
       [fn_sigs] are written together with no fallible step
       between, keeping [started => signature registered]. *)
    Hashtbl.replace ctx.fn_started mangled ();
    Hashtbl.replace ctx.fn_sigs mangled
      { template with
        fname = mangled; ftparams = []; params; ret_ty };
    Queue.add (name, args, span) ctx.fn_queue;
    mangled
  end

and infer_generic_targs ?expected ctx subst env (e : expr) name args : ty list =
  let template =
    match Hashtbl.find_opt ctx.gfns name with
    | Some f -> f
    | None -> err e.espan (Printf.sprintf "'%s' is not generic" name)
  in
  if List.length args <> List.length template.params then
    err e.espan
      (Printf.sprintf "function '%s' expects %d arguments, got %d" name
         (List.length template.params) (List.length args));
  let subst_ref = ref [] in
  (* Two passes: [None]/[Some] arguments carry no standalone
     type, so defer them until sibling arguments have bound
     the type variables they mention. *)
  let deferred = ref [] in
  (* shardBJ: a closure-literal argument against an
     [F: Fn(..) -> ..] parameter (the parameter type is the
     bound's [Closure_ty]) is deferred until sibling
     arguments have bound the type variables the bound
     mentions ([fold(|k, v, acc| .., &map, init)],
     [with_memory(|m| ..)] with [FnOnce(&mut HashMap<..>)]):
     an unannotated closure parameter then takes the
     bound's parameter type instead of the standalone
     [i32] default, which used to fail unification against
     e.g. [&mut HashMap<..>] ("has type i32, expected a
     map").  Annotated parameters keep their written type
     and still bind variables through unification. *)
  let closure_deferred = ref [] in
  let is_closure_arg (p : param) a =
    match (a.edesc, p.pty) with
    | Closure (params, _, _), Closure_ty (pps, _) ->
        List.length params = List.length pps
    | _ -> false
  in
  let unify_closure_arg (p : param) a =
    match (a.edesc, p.pty) with
    | Closure (params, cret, body), Closure_ty (pps, pret) ->
        let pps' =
          List.map (resolve_ty ctx !subst_ref a.espan) pps
        in
        let ptys =
          List.mapi
            (fun i (cp : closure_param) ->
               match cp.cpty with
               | Some t -> resolve_ty ctx subst a.espan t
               | None -> List.nth pps' i)
            params
        in
        let env' =
          List.map2
            (fun (cp : closure_param) t -> (cp.cpname, t))
            params ptys
          @ env
        in
        let ret =
          match closure_ret_ann ctx subst a.espan cret with
          | Some t -> t
          | None -> (
              match infer_ty ctx subst env' body with
              | Some t -> t
              | None ->
                  let pret' =
                    resolve_ty ctx !subst_ref a.espan pret
                  in
                  if ty_var_names pret' = [] then pret'
                  else Prim Sa_types.I32)
        in
        unify ctx e.espan name subst_ref p.pty
          (Closure_ty (ptys, ret)) a
    | _ -> ()
  in
  List.iter2
    (fun (p : param) a ->
       if is_closure_arg p a then
         closure_deferred := (p, a) :: !closure_deferred
       else
       (* cl2-19: a nested generic call whose return-only
          parameter binds from this parameter's type
          ([renew(qs, room(n))]: [room<T>] from [qs:
          &mut Vec<Quad>]) cannot infer alone and raises;
          defer it like a [None]/[Some] argument -- the
          sibling parameters bind the type variables, the
          deferred pass then unifies against the concrete
          parameter type, and the rewrite passes that type
          as the nested call's expected result.  A still-
          unbound deferred argument stays loud below. *)
       match
         try infer_ty ctx subst env a
         with (Sla_error.Error _) as exn -> (
           match a.edesc with
           | Call (n, _) when Hashtbl.mem ctx.gfns n -> None
           | _ -> raise exn)
       with
       | Some aty ->
           (* slabob r8a: a [&]/[&mut] parameter is stored
              unwrapped ([pref] + pointee type), so a
              reference argument unifies through its
              pointee ([renew(&mut verts, ...)] binds
              [T = Vec<...>], not [T = &Vec<...>]). *)
           let aty =
             if p.pref then
               match aty with
               | Ref_ty t | Mut_ref_ty t -> t
               | t -> t
             else aty
           in
           unify ctx e.espan name subst_ref p.pty aty a
       | None -> deferred := (p, a) :: !deferred)
    template.params args;
  let run_deferred () =
  List.iter
    (fun ((p : param), a) ->
       let aty =
         (* shardAW: a borrowed ctor argument ([&None],
            [&Some(v)]) defers like the bare ctor; the
            parameter is stored unwrapped ([pref]). *)
         let a_desc =
           match a.edesc with
           | Ref inner | Ref_mut inner | Borrow inner -> inner.edesc
           | d -> d
         in
         match (a_desc, p.pty) with
         | None_ctor, Generic_ty ("Option", [ t ]) ->
             let t' =
               match t with
               | Ty_var n ->
                   (match List.assoc_opt n !subst_ref with
                    | Some bound -> bound
                    | None -> t)
               | _ -> t
             in
             Some (Enum_ty (register_opt ctx t'))
         | Some_ctor v, Generic_ty ("Option", _) ->
             (match infer_ty ctx subst env v with
              | Some vt -> Some (Enum_ty (register_opt ctx vt))
              | None -> None)
         | Ok_ctor v, Generic_ty ("Result", [ _; e ]) ->
             (match infer_ty ctx subst env v with
              | Some vt ->
                  let e' =
                    match e with
                    | Ty_var n ->
                        (match List.assoc_opt n !subst_ref with
                         | Some bound -> bound
                         | None -> e)
                    | _ -> e
                  in
                  Some (Enum_ty (register_res ctx vt e'))
              | None -> None)
         | Err_ctor v, Generic_ty ("Result", [ t; _ ]) ->
             (match infer_ty ctx subst env v with
              | Some vt ->
                  let t' =
                    match t with
                    | Ty_var n ->
                        (match List.assoc_opt n !subst_ref with
                         | Some bound -> bound
                         | None -> t)
                    | _ -> t
                  in
                  Some (Enum_ty (register_res ctx t' vt))
              | None -> None)
         | _ ->
             (* slabob r8a: [lots.put(Vec::new())] -- the
                argument type is already fixed by the other
                parameters; the rewrite passes it as the
                expected type *)
             let concrete =
               resolve_ty ctx !subst_ref a.espan p.pty
             in
             if ty_var_names concrete = [] then Some concrete
             else None
       in
       match aty with
       | Some aty -> unify ctx e.espan name subst_ref p.pty aty a
       | None ->
           err a.espan
             (Printf.sprintf
                "cannot infer the type of this argument (%s) \
                 to generic function '%s' in sla unit 13 \
                 (annotate the binding or write %s<T>(...) \
                 explicitly)"
                (match a.edesc with
                 | Ident n -> n
                 | Call (n, _) -> n ^ "(...)"
                 | Method_call (_, m, _) -> "." ^ m ^ "(...)"
                 | Field (_, f) -> "." ^ f
                 | _ -> "...")
                name name))
    (List.rev !deferred)
  in
  (* shardBJ: closure arguments normally run before the
     deferred pass (a [None] sibling may bind from the
     closure); when the bound still mentions an unbound
     variable and a deferred sibling exists, the deferred
     pass runs first so it can bind that variable
     ([map_opt(|v| .., None::<i64>)] shape). *)
  let run_closures () =
    List.iter
      (fun (p, a) -> unify_closure_arg p a)
      (List.rev !closure_deferred)
  in
  let closure_needs_deferred =
    !deferred <> []
    && List.exists
         (fun ((p : param), _) ->
            List.exists
              (fun v -> List.assoc_opt v !subst_ref = None)
              (ty_var_names p.pty))
         !closure_deferred
  in
  if closure_needs_deferred then begin
    run_deferred ();
    run_closures ()
  end else begin
    run_closures ();
    run_deferred ()
  end;
  (* slabob r8a: return-only type parameters ([room<T>(n)
     -> Vec<T>]) bind from the expected result type *)
  (match expected with
   | Some (Some ety) ->
       (try unify ctx e.espan name subst_ref template.ret_ty ety e
        with _ -> ())
   | _ -> ());
  let targs =
    List.map
      (fun tp ->
         match List.assoc_opt tp !subst_ref with
         | Some t -> t
         | None ->
             if ctx.validate then Ty_var tp
             else
             err e.espan
               (Printf.sprintf
                  "cannot infer type argument '%s' for generic \
                   function '%s' in sla unit 13 (write %s<%s>(...) \
                   explicitly)"
                  tp name name tp))
      template.ftparams
  in
  targs

and instantiate_inferred ctx subst env (e : expr) name args : ty =
  let targs = infer_generic_targs ctx subst env e name args in
  let mangled = instantiate_fn ctx e.espan name targs in
  match Hashtbl.find_opt ctx.fn_sigs mangled with
  | Some f -> f.ret_ty
  | None -> err e.espan "internal: generic instantiation missing"

and unify ctx span fname subst_ref pat aty (a : expr) =
  match pat with
  | Ty_var n ->
      (match List.assoc_opt n !subst_ref with
       | Some bound -> check_compat ctx span fname bound aty a
       | None -> subst_ref := (n, aty) :: !subst_ref)
  | Generic_ty ("__SlaTuple", pargs) -> (
      (* shardAB (L3): bind type variables inside a tuple
         parameter ([&Vec<(i64, V)>]) against the concrete
         numeric-field struct the argument carries
         ([__SlaPair2_i64_<V>], fields ["0"]..["n-1"]), or
         against another generic tuple spelling. *)
      match aty with
      | Generic_ty ("__SlaTuple", aargs)
        when List.length pargs = List.length aargs ->
          List.iter2
            (fun p at -> unify ctx span fname subst_ref p at a)
            pargs aargs
      | Struct_ty m -> (
          match struct_fields_of ctx m with
          | Some fields
            when List.length fields = List.length pargs ->
              List.iter2
                (fun p (_, at) ->
                   unify ctx span fname subst_ref p at a)
                pargs fields
          | _ ->
              err span
                (Printf.sprintf
                   "argument to generic function '%s' has type \
                    %s, expected a %d-tuple"
                   fname (ty_name_of aty) (List.length pargs)))
      | _ ->
          err span
            (Printf.sprintf
               "argument to generic function '%s' has type %s, \
                expected a %d-tuple"
               fname (ty_name_of aty) (List.length pargs)))
  | Generic_ty
      ( (("HashMap" | "BTreeMap" | "HashSet" | "BTreeSet") as
         name),
        pargs ) ->
      (* shardAY: [&HashMap<K, V>] parameter against a
         concrete map argument binds [K]/[V] from the
         argument's key/value refs (the legacy scalar
         value reads as its [i32]/[i64] prim); against
         another generic spelling it binds elementwise
         (template forwarding). *)
      let key_ty_of = function
        | Some k -> ty_of_coll_key k
        | None -> Prim Sa_types.Ptr
      in
      (match (pargs, aty) with
       | [ pk; pv ], Map_ty (_, key, valty) ->
           unify ctx span fname subst_ref pk (key_ty_of !key) a;
           let vty =
             match !valty with
             | Some v -> v
             | None ->
                 Prim
                   (match !key with
                    | Some (Str_key_i64 | I32_key_i64) ->
                        Sa_types.I64
                    | _ -> Sa_types.I32)
           in
           unify ctx span fname subst_ref pv vty a
       | [ pk ], Set_ty (_, key) ->
           unify ctx span fname subst_ref pk (key_ty_of !key) a
       | _, Generic_ty (aname, aargs)
         when aname = name
              && List.length pargs = List.length aargs ->
           List.iter2
             (fun p at -> unify ctx span fname subst_ref p at a)
             pargs aargs
       | _ ->
           err span
             (Printf.sprintf
                "argument to generic function '%s' has type %s, \
                 expected %s<...>"
                fname (ty_name_of aty) name))
  | Generic_ty (name, pargs) ->
      let inst =
        match aty with
        | Struct_ty m | Enum_ty m -> Hashtbl.find_opt ctx.inst_info m
        | _ -> None
      in
      (match inst with
       | Some (iname, aargs) when iname = name ->
           if List.length pargs <> List.length aargs then
             err span
               (Printf.sprintf
                  "type argument count mismatch for generic \
                   function '%s'"
                  fname);
           List.iter2
             (fun p at -> unify ctx span fname subst_ref p at a)
             pargs aargs
       | _ ->
           err span
             (Printf.sprintf
                "argument to generic function '%s' has type %s, \
                 expected %s<...>"
                fname (ty_name_of aty) name))
  | Vec_ty p ->
      (match aty with
       | Vec_ty at -> unify ctx span fname subst_ref p at a
       | _ ->
           err span
             (Printf.sprintf
                "argument to generic function '%s' has type %s, \
                 expected a Vec"
                fname (ty_name_of aty)))
  | Refcell_ty p ->
      (match aty with
       | Refcell_ty at -> unify ctx span fname subst_ref p at a
       | _ ->
           err span
             (Printf.sprintf
                "argument to generic function '%s' has type %s, \
                 expected a RefCell"
                fname (ty_name_of aty)))
  | Rc_ty (kind, p) ->
      (match aty with
       | Rc_ty (akind, at) when akind = kind ->
           unify ctx span fname subst_ref p at a
       | _ ->
           err span
             (Printf.sprintf
                "argument to generic function '%s' has type %s, \
                 expected a %s"
                fname (ty_name_of aty) (rc_kind_name kind)))
  | Box_ty p ->
      (match aty with
       | Box_ty at -> unify ctx span fname subst_ref p at a
       | _ ->
           err span
             (Printf.sprintf
                "argument to generic function '%s' has type %s, \
                 expected a Box"
                fname (ty_name_of aty)))
  | Map_ty (kind, key, valty) -> (
      (* shardAW: a generic map parameter ([&mut HashMap<K, V>],
         the rt_hashtbl_* prelude) binds [V] from the
         argument map's value type; [K] binds from the key
         argument (the key variant itself is not a type
         variable carrier).  A resolved key variant on both
         sides must agree on its base. *)
      match aty with
      | Map_ty (akind, akey, avalty) when akind = kind ->
          (match (!key, !akey) with
           | Some k, Some ak
             when coll_key_base k <> coll_key_base ak ->
               err span
                 (Printf.sprintf
                    "argument to generic function '%s' has a \
                     different map key type"
                    fname)
           | _ -> ());
          (match (map_key_var_of key, !akey) with
           | Some kname, Some ak ->
               unify ctx span fname subst_ref (Ty_var kname)
                 (ty_of_coll_key ak) a
           | _ -> ());
          (match !valty with
           | Some _ ->
               unify ctx span fname subst_ref
                 (coll_val_ty key valty)
                 (coll_val_ty akey avalty) a
           | None -> (
               match coll_val_ty akey avalty with
               | Prim (Sa_types.I32 | Sa_types.I64) -> ()
               | at ->
                   err span
                     (Printf.sprintf
                        "argument to generic function '%s' has \
                         map value type %s, expected a legacy \
                         scalar"
                        fname (ty_name_of at))))
      | Generic_ty (aname, [ ak; av ])
        when (kind = Hash && aname = "HashMap")
             || (kind = Btree && aname = "BTreeMap") ->
          (* shardBK: the bare generic spelling ([HashMap<K, V>],
             shardAY's [Generic_ty] route) forwarded to the
             qualified generic spelling
             ([std::collections::HashMap<K, V>], shardAW's
             [Map_ty] route) is the same map; bind [K]/[V]
             elementwise, mirroring the reverse direction in
             the [Generic_ty] arm above.  A concrete key
             variant against a concrete argument key must
             agree; a type-variable argument key binds
             nothing here (the caller's instantiation fixes
             it, as in the [Map_ty]/[Map_ty] arm). *)
          (match map_key_var_of key with
           | Some kname ->
               unify ctx span fname subst_ref (Ty_var kname) ak a
           | None -> (
               match (!key, ak) with
               | Some k, Prim _ ->
                   check_compat ctx span fname
                     (ty_of_coll_key k) ak a
               | _ -> ()));
          (match !valty with
           | Some v -> unify ctx span fname subst_ref v av a
           | None -> (
               match av with
               | Prim (Sa_types.I32 | Sa_types.I64) | Ty_var _ ->
                   ()
               | at ->
                   err span
                     (Printf.sprintf
                        "argument to generic function '%s' has \
                         map value type %s, expected a legacy \
                         scalar"
                        fname (ty_name_of at))))
      | _ ->
          err span
            (Printf.sprintf
               "argument to generic function '%s' has type %s, \
                expected a map"
               fname (ty_name_of aty)))
  | Set_ty (kind, key) -> (
      match aty with
      | Set_ty (akind, akey) when akind = kind ->
          (match (!key, !akey) with
           | Some k, Some ak
             when coll_key_base k <> coll_key_base ak ->
               err span
                 (Printf.sprintf
                    "argument to generic function '%s' has a \
                     different set key type"
                    fname)
           | _ -> ());
          (match (map_key_var_of key, !akey) with
           | Some kname, Some ak ->
               unify ctx span fname subst_ref (Ty_var kname)
                 (ty_of_coll_key ak) a
           | _ -> ())
      | Generic_ty (aname, [ ak ])
        when (kind = Hash && aname = "HashSet")
             || (kind = Btree && aname = "BTreeSet") ->
          (* shardBK: bare generic set spelling forwarded to
             the qualified generic spelling, as for maps. *)
          (match map_key_var_of key with
           | Some kname ->
               unify ctx span fname subst_ref (Ty_var kname) ak a
           | None -> (
               match (!key, ak) with
               | Some k, Prim _ ->
                   check_compat ctx span fname
                     (ty_of_coll_key k) ak a
               | _ -> ()))
      | _ ->
          err span
            (Printf.sprintf
               "argument to generic function '%s' has type %s, \
                expected a set"
               fname (ty_name_of aty)))
  | Ref_ty p | Mut_ref_ty p -> (
      (* slabob P0-E: [&Vec<T>] / [&T] parameters unify
         through the reference; a [&mut] argument also
         satisfies a [&] parameter (reborrow downgrade). *)
      match aty with
      | Ref_ty at | Mut_ref_ty at ->
          unify ctx span fname subst_ref p at a
      | _ -> unify ctx span fname subst_ref p aty a)
  | Slice_ty p -> (
      match aty with
      | Prim Sa_types.Ptr when p = Prim Sa_types.U8 ->
          (* shardT: a byte-string literal ([b"wv"]) is a
             [&[u8]] argument; it classifies as [ptr] here. *)
          ()
      | Slice_ty at -> unify ctx span fname subst_ref p at a
      | Vec_ty at | Array_ty (at, _) ->
          unify ctx span fname subst_ref p at a
      | Ref_ty (Vec_ty at) | Mut_ref_ty (Vec_ty at)
      | Ref_ty (Array_ty (at, _)) | Mut_ref_ty (Array_ty (at, _))
      | Ref_ty (Slice_ty at) | Mut_ref_ty (Slice_ty at) ->
          unify ctx span fname subst_ref p at a
      | _ ->
          err span
            (Printf.sprintf
               "argument to generic function '%s' has type %s, \
                expected a slice"
               fname (ty_name_of aty)))
  | Array_ty (p, _) -> (
      match aty with
      | Array_ty (at, _) -> unify ctx span fname subst_ref p at a
      | _ ->
          err span
            (Printf.sprintf
               "argument to generic function '%s' has type %s, \
                expected an array"
               fname (ty_name_of aty)))
  | Closure_ty (ps, r) -> (
      (* shardAW: forwarding a closure parameter to another
         generic function ([rt_array_map] delegating to
         [rt_list_map(f, xs)], the rt_* prelude shape);
         unify the signature componentwise so [A]/[B] bind
         from the forwarded closure's type.  A non-closure
         argument stays loud. *)
      match aty with
      | Closure_ty (aps, ar) when List.length aps = List.length ps ->
          List.iter2
            (fun p at -> unify ctx span fname subst_ref p at a)
            ps aps;
          unify ctx span fname subst_ref r ar a
      | _ ->
          err span
            (Printf.sprintf
               "generic function '%s' has a closure parameter; \
                closure parameters are not in the sla unit 13 subset"
               fname))
  | _ ->
      let resolved = resolve_ty ctx !subst_ref span pat in
      check_compat ctx span fname resolved aty a

and check_compat ctx span fname bound aty (_a : expr) =
  if bound = aty then ()
  else
    (* slabob r9: a generated tuple/pair struct whose fields
       differ only by integer (or float) width is the same
       value under the expected type: an unannotated
       [let mut pi = 0] infers [i32], so [(pi, pivot, base,
       &path)] infers [__SlaTuple4_i32_...] where the
       receiver already bound [T] to the [usize]-first tuple
       (bob export.rt movers.put).  A bare integer argument
       already coerces Prim-to-Prim in this check; the tuple case
       must agree, because the argument rewrite converts the
       literal field by field against the expected tuple
       struct and lowering coerces each Prim field store.
       Non-numeric field mismatches stay loud. *)
    let is_tuple_name n =
      String.length n > 9
      && (String.sub n 0 9 = "__SlaPair"
          || String.sub n 0 9 = "__SlaTupl"
          || String.sub n 0 8 = "__SlaArr")
    in
    let is_float_prim = function
      | Sa_types.F32 | Sa_types.F64 -> true
      | _ -> false
    in
    let field_compat b a =
      match (b, a) with
      | Prim x, Prim y ->
          if
            x = y
            || (slabob_is_integer_prim x
                && slabob_is_integer_prim y)
            || (is_float_prim x && is_float_prim y)
          then ()
          else
            err span
              (Printf.sprintf
                 "argument to generic function '%s' has type \
                  %s, expected %s"
                 fname (ty_name_of aty) (ty_name_of bound))
      | b, (Ref_ty a | Mut_ref_ty a) when b = a -> ()
      | _ -> check_compat ctx span fname b a _a
    in
    let tuple_compat b a =
      match (struct_fields_of ctx b, struct_fields_of ctx a) with
      | Some bf, Some af
        when List.length bf = List.length af ->
          List.iter2
            (fun (_, bt) (_, at) -> field_compat bt at)
            bf af;
          true
      | _ -> false
    in
    match (bound, aty) with
    | Prim _, Prim _ -> ()
    | Struct_ty b, Struct_ty a
      when is_tuple_name b && is_tuple_name a
           && tuple_compat b a ->
        ()
    | Ref_ty (Struct_ty b), (Ref_ty (Struct_ty a)
      | Mut_ref_ty (Struct_ty a))
      when is_tuple_name b && is_tuple_name a
           && tuple_compat b a ->
        ()
    | Mut_ref_ty (Struct_ty b), Mut_ref_ty (Struct_ty a)
      when is_tuple_name b && is_tuple_name a
           && tuple_compat b a ->
        ()
    | Struct_ty n, Array_ty _
      when String.length n > 9
           && (String.sub n 0 9 = "__SlaPair"
               || String.sub n 0 9 = "__SlaTupl"
               || String.sub n 0 8 = "__SlaArr") ->
        (* slabob r8a: a tuple literal infers as an array of
           its first element; the expected generated pair
           struct is the same value *)
        ()
    | Array_ty _, Struct_ty n
      when String.length n > 9
           && (String.sub n 0 9 = "__SlaPair"
               || String.sub n 0 9 = "__SlaTupl"
               || String.sub n 0 8 = "__SlaArr") ->
        ()
    | Ref_ty b, (Ref_ty a | Mut_ref_ty a) when b = a -> ()
    | Ref_ty b, aty
      when (let rec derefs = function
              | Rc_ty (_, t) | Box_ty t | Ref_ty t
              | Mut_ref_ty t ->
                  derefs t
              | t -> t
            in
            derefs aty = b) ->
        (* slabob r8a: Deref coercion ([Arc<Box<Mesh>>]
           where [&Mesh] is expected, bob cli render_image);
           the argument rewrite materialises the derefs. *)
        ()
    | Mut_ref_ty b, Mut_ref_ty a when b = a -> ()
    | Mut_ref_ty (Slice_ty b),
      Mut_ref_ty (Vec_ty a | Array_ty (a, _) | Slice_ty a) ->
        (* slabob r9f: [&mut Vec<T>] / [&mut [T; N]] coerces
           to the [&mut [T]] range borrow (the argument
           rewrite/lowering views the owner place); a
           readonly [&[T]] against [&mut [T]] stays loud. *)
        check_compat ctx span fname b a _a
    | Slice_ty b, Mut_ref_ty (Slice_ty a) ->
        (* slabob r9f: a mutable range borrow reads as the
           readonly slice where [&[T]] is expected. *)
        check_compat ctx span fname b a _a
    | Vec_ty b, Vec_ty a -> check_compat ctx span fname b a _a
    | (Struct_ty _ | Vec_ty _) as b,
      (Ref_ty a | Mut_ref_ty a)
      when b = a && Sla_error.is_rattle_compat () ->
        (* Epoch124: a borrowed aggregate field passed by
           value ([out.put(p.far(0).0)], bob) -- shardAP
           wrap_field types the field [&V3]; the argument
           rewrite/lowering copies the aggregate out of the
           borrow home, as it did when the field inferred
           owned. *)
        ()
    | Box_ty b, Box_ty a -> check_compat ctx span fname b a _a
    | Refcell_ty b, Refcell_ty a ->
        check_compat ctx span fname b a _a
    | Slice_ty b, Slice_ty a -> check_compat ctx span fname b a _a
    | _ ->
        err span
          (Printf.sprintf
             "argument to generic function '%s' has type %s, \
              expected %s"
             fname (ty_name_of aty) (ty_name_of bound))

and ty_name_of = function
  | Prim t -> Sa_types.prim_type_name t
  | Raw_ptr -> "ptr"
  | Array_ty (elem, n) ->
      Printf.sprintf "[%s; %d]" (ty_name_of elem) n
  | Struct_ty n -> n
  | Enum_ty n -> n
  | Vec_ty t -> Printf.sprintf "Vec<%s>" (ty_name_of t)
  | Future_ty t -> Printf.sprintf "future<%s>" (ty_name_of t)
  | Task_ty t -> Printf.sprintf "Task<%s>" (ty_name_of t)
  | Box_ty t -> Printf.sprintf "Box<%s>" (ty_name_of t)
  | Refcell_ty t -> Printf.sprintf "RefCell<%s>" (ty_name_of t)
  | Rc_ty (kind, t) ->
      Printf.sprintf "%s<%s>" (rc_kind_name kind) (ty_name_of t)
  | Slice_ty t -> Printf.sprintf "&[%s]" (ty_name_of t)
  | Ref_ty t | Mut_ref_ty t -> Printf.sprintf "&%s" (ty_name_of t)
  | Iter_ty t -> Printf.sprintf "Iter<%s>" (ty_name_of t)
  | Map_ty _ -> "HashMap<...>"
  | Set_ty _ -> "HashSet<...>"
  | Closure_ty _ -> "closure"
  | Ty_var n -> n
  | Generic_ty (n, args) ->
      Printf.sprintf "%s<%s>" n
        (String.concat ", " (List.map ty_name_of args))

(* Overload call resolution shared by [infer_ty] and
   [rewrite_expr] so both paths reject identically: a member
   matches when the arity is equal and every argument matches
   its parameter exactly, except that an untyped literal
   adapts to any same-class parameter.  Zero matches and
   multiple matches are loud errors naming the candidates. *)

(* slabob R7-B: [dyn Fn] defunctionalization and generic
   method instantiation.  Both live in monomorphization:
   the SA text stays direct calls only. *)

and pattern_binders (pat : pattern) =
  let clean bs =
    List.filter_map
      (fun b ->
         if b = "_" then None
         else
           match String.index_opt b '\x00' with
           | Some i ->
               Some
                 (String.sub b (i + 1)
                    (String.length b - i - 1))
           | None -> Some b)
      bs
  in
  match pat.pdesc with
  | PEnum (_, _, bs) | PSome bs | POk bs | PErr bs
  | PGenericEnum (_, _, _, bs) ->
      clean bs
  | PWildcard | PNone -> []

(* Free identifiers of a closure body (candidates for
   captures), in first-use order.  [bound] names are local
   to the body; a [Call] name is a candidate only so a
   captured closure binding is seen -- plain function names
   are filtered out by the caller environment check. *)
and dyn_free_expr bound (e : expr) acc =
  let add name acc =
    if List.mem name bound || List.mem name acc then acc
    else acc @ [ name ]
  in
  let go bound acc es =
    List.fold_left (fun a x -> dyn_free_expr bound x a) acc es
  in
  match e.edesc with
  | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
  | None_ctor ->
      acc
  | Ident name -> add name acc
  | Call (name, args) -> go bound (add name acc) args
  | Generic_call (_, _, args) | Assoc_call (_, _, args) ->
      go bound acc args
  | Binary (_, a, b) -> go bound acc [ a; b ]
  | Unary (_, a) | Cast (a, _) | Ref a | Ref_mut a
  | Borrow a | Deref a | Try a | Await a | Some_ctor a
  | Ok_ctor a | Err_ctor a | Go_spawn (_, a) ->
      dyn_free_expr bound a acc
  | If_expr (c, t, el) ->
      let acc = dyn_free_expr bound c acc in
      let acc = dyn_free_block bound t acc in
      (match el with
       | Some b -> dyn_free_block bound b acc
       | None -> acc)
  | Array_lit es -> go bound acc es
  | Array_repeat (v, _) -> dyn_free_expr bound v acc
  | Index (a, b) -> go bound acc [ a; b ]
  | Struct_lit (_, fields, update) ->
      let acc =
        go bound acc (List.map snd fields)
      in
      (match update with
       | Some u -> dyn_free_expr bound u acc
       | None -> acc)
  | Enum_lit (_, _, fields) ->
      go bound acc (List.map snd fields)
  | Generic_struct_lit (_, _, fields, update) ->
      let acc = go bound acc (List.map snd fields) in
      (match update with
       | Some u -> dyn_free_expr bound u acc
       | None -> acc)
  | Generic_enum_lit (_, _, _, fields) ->
      go bound acc (List.map snd fields)
  | Field (a, _) -> dyn_free_expr bound a acc
  | Method_call (recv, _, args) -> go bound acc (recv :: args)
  | Match_expr (scrut, arms) ->
      let acc = dyn_free_expr bound scrut acc in
      List.fold_left
        (fun acc (arm : match_arm) ->
           let bound' = pattern_binders arm.pat @ bound in
           let acc =
             match arm.guard with
             | Some g -> dyn_free_expr bound' g acc
             | None -> acc
           in
           dyn_free_block bound' arm.body acc)
        acc arms
  | Switch_expr (scrut, cases) ->
      let acc = dyn_free_expr bound scrut acc in
      List.fold_left
        (fun acc (c : switch_case) ->
           dyn_free_block bound c.sbody acc)
        acc cases
  | Closure (params, _cret, body) ->
      dyn_free_expr
        (List.map (fun (p : closure_param) -> p.cpname) params
         @ bound)
        body acc
  | Apply (callee, args) -> go bound acc (callee :: args)
  | Opt_chain (recv, ph, template) ->
      let acc = dyn_free_expr bound recv acc in
      dyn_free_expr (ph :: bound) template acc
  | Unsafe_expr b -> dyn_free_block bound b acc
  | Nullish (a, b) -> go bound acc [ a; b ]

and dyn_free_block bound (b : block) acc =
  let (bound, acc) =
    List.fold_left
      (fun (bound, acc) (s : stmt) ->
         dyn_free_stmt bound s acc)
      (bound, acc) b.stmts
  in
  match b.tail with
  | Some e -> dyn_free_expr bound e acc
  | None -> acc

and dyn_free_stmt bound (s : stmt) acc =
  match s.sdesc with
  | Let (name, _, v) | Let_const (name, _, v) ->
      (name :: bound, dyn_free_expr bound v acc)
  | Place_assign (place, _, v) ->
      (bound, dyn_free_expr bound v (dyn_free_expr bound place acc))
  | Nullish_assign (place, v) ->
      (bound, dyn_free_expr bound v (dyn_free_expr bound place acc))
  | Return (Some e) | Expr_stmt e | Defer e ->
      (bound, dyn_free_expr bound e acc)
  | Return None | Break | Continue | Handle_fails _
  | Using_stmt _ ->
      (bound, acc)
  | Block_stmt b | Arena_block b ->
      (bound, dyn_free_block bound b acc)
  | While (cond, b) ->
      ( bound,
        dyn_free_block bound b (dyn_free_expr bound cond acc) )
  | For (name, lo, hi, b) ->
      let acc = dyn_free_expr bound hi (dyn_free_expr bound lo acc) in
      (bound, dyn_free_block (name :: bound) b acc)
  | For_keys (name, recv, b) ->
      ( bound,
        dyn_free_block (name :: bound) b
          (dyn_free_expr bound recv acc) )
  | Select_stmt _ -> (bound, acc)

(* A capture assigned inside the closure would need
   write-back to the caller's place ([FnMut] state); that
   is not modelled, so it stays loud.  Reads, and mutation
   through a [&mut]/interior reference capture, are fine.
   shardAC: [captures] carries types: an explicitly
   borrowed closure ([&mut |..|] against [&mut dyn FnMut],
   qr draw_function_patterns) captures by reference, so
   element/field writes through the capture land in the
   caller's place and need no write-back; only a bare
   rebind of the capture itself stays loud. *)
and dyn_check_capture_assign span captures (e : expr) =
  (* shardAE: returns the assigned scalar captures.
     An owned scalar capture ([count: i64] in a
     [Box<dyn FnMut>]) is written back to the env slot
     at helper exit by [dyn_make_helper]; a borrowed
     scalar capture ([&mut dyn FnMut] over a plain
     closure) writes through its borrow word.  Any
     other assigned capture stays loud. *)
  let assigned = ref [] in
  let scalar_capture n =
    match List.assoc_opt n captures with
    | Some (Prim p) -> p <> Sa_types.Ptr && p <> Sa_types.Void
    | Some (Ref_ty (Prim p) | Mut_ref_ty (Prim p)) ->
        p <> Sa_types.Ptr && p <> Sa_types.Void
    | _ -> false
  in
  let root_name (place : expr) =
    let rec go (x : expr) =
      match x.edesc with
      | Ident n -> Some n
      | Field (a, _) | Index (a, _) | Deref a -> go a
      | _ -> None
    in
    go place
  in
  (* Shadowing binders inside the closure (match-arm
     pattern, [let], [for], nested closure params) rebind
     the name to a local place: assignments through it are
     not capture write-back.  Bob cli among_all:
     [Share::Fetch(.., all) => { let mut all = all.lock();
     all.1 = i; .. }] assigns the guard local, not the
     captured [&Share].  [bound] threads those binders in
     scope order (a [let] shadows only after its value). *)
  let rec expr bound (x : expr) =
    match x.edesc with
    | Closure (params, _cret, body) ->
        expr
          (List.map (fun (p : closure_param) -> p.cpname) params
           @ bound)
          body
    | If_expr (c, t, el) ->
        expr bound c;
        block bound t;
        Option.iter (block bound) el
    | Match_expr (scrut, arms) ->
        expr bound scrut;
        List.iter
          (fun (a : match_arm) ->
             let bound' = pattern_binders a.pat @ bound in
             Option.iter (expr bound') a.guard;
             block bound' a.body)
          arms
    | Switch_expr (scrut, cases) ->
        expr bound scrut;
        List.iter (fun (c : switch_case) -> block bound c.sbody) cases
    | Unsafe_expr b -> block bound b
    | _ -> ()
  and block bound (b : block) =
    let bound = List.fold_left stmt bound b.stmts in
    Option.iter (expr bound) b.tail
  and stmt bound (s : stmt) =
    match s.sdesc with
    | Place_assign (place, _, v) | Nullish_assign (place, v) ->
        (match root_name place with
         | Some n
           when List.mem_assoc n captures
                && not (List.mem n bound) -> (
             match place.edesc with
             | Deref _ -> ()
             | Ident _ when scalar_capture n ->
                 (* shardAE: bare assign of a scalar capture
                    is [FnMut] state; [dyn_make_helper]
                    writes it back to the env slot (owned)
                    or rejects it (inline [&closure]). *)
                 if not (List.mem n !assigned) then
                   assigned := n :: !assigned
             | (Index _ | Field _)
               when (match List.assoc_opt n captures with
                     | Some (Ref_ty _ | Mut_ref_ty _) -> true
                     | _ -> false) ->
                 ()
             | _ ->
                 err span
                   (Printf.sprintf
                      "dyn Fn closure assigns captured '%s': \
                       FnMut capture write-back is not \
                       modelled in the slabob subset \
                       (recorded blocker)"
                      n))
         | _ -> ());
        expr bound v;
        bound
    | Block_stmt b | Arena_block b ->
        block bound b;
        bound
    | While (c, b) ->
        expr bound c;
        block bound b;
        bound
    | For (name, lo, hi, b) ->
        expr bound lo;
        expr bound hi;
        block (name :: bound) b;
        bound
    | For_keys (name, recv, b) ->
        expr bound recv;
        block (name :: bound) b;
        bound
    | Let (name, _, v) | Let_const (name, _, v) ->
        expr bound v;
        name :: bound
    | Expr_stmt v | Return (Some v) | Defer v ->
        expr bound v;
        bound
    | _ -> bound
  in
  expr [] e;
  !assigned

and dyn_param_of name ty =
  { pname = name; pty = ty; pborrow = false;
    pref =
      (match ty with Ref_ty _ | Mut_ref_ty _ -> true | _ -> false);
    pmut = (match ty with Mut_ref_ty _ -> true | _ -> false);
    pstr = false }

(* Synthesize the helper function for one closure literal
   (or fn item) against a [dyn Fn] signature.  Returns the
   helper name and its capture parameters; the caller
   passes the capture identifiers at the call site and the
   clone passes them on to the helper. *)
(* Slabob R8-C: synthesize the helper for one closure
   literal (or fn item wrapper) against a [dyn Fn]
   signature.  The helper takes the environment pointer
   first, then the signature arguments; captures travel
   in a synthesized environment struct whose fields the
   helper binds back to the capture names.  Returns the
   helper name, the resolved signature (a [-> _]
   placeholder return inferred from the body), and the
   capture list for the coercion site's environment
   literal.  A capture that is itself a [dyn Fn] binding
   travels as its pair.  Slabob r9d: a capture of an
   ordinary let-bound closure literal (bob mesh.rt
   [holds] inside the [g.first] argument closure) is
   modelled the same way by recursing: the inner closure
   gets its own helper and environment, and the inner
   (fn, env) pair is stored in the outer environment
   slot, so the outer helper calls it through the invoke
   wrapper exactly like a captured [dyn Fn] binding.
   The inner environment home is allocated in the same
   coercion-site frame as the outer one, under the same
   frame-lifetime assumption.  A closure capture that is
   not a let-bound literal in the definition-point scope
   (a computed closure value, a closure parameter) stays
   loud.  Captures carry the value expression for the
   environment literal: the capture identifier, or the
   inner pair construction. *)
and dyn_pair_expr span helper captures env_name =
  let env_arg =
    match captures with
    | [] -> []
    | _ ->
        [ { edesc =
              Struct_lit
                ( env_name,
                  List.map
                    (fun (name, _ty, value) -> (name, value))
                    captures,
                  None );
            espan = span } ]
  in
  { edesc = Call ("__sla_dyn_pair_" ^ helper, env_arg);
    espan = span }

and dyn_make_helper ?(borrow_captures = false) ?(let_bound = false)
    ?(cret = None) ctx subst span
    (sig_ps, sig_ret) (params : closure_param list) body cap_env scope =
  if List.length params <> List.length sig_ps then
    err span
      (Printf.sprintf
         "dyn Fn closure takes %d argument(s), the dyn Fn \
          signature takes %d"
         (List.length params) (List.length sig_ps));
  let bound =
    List.map (fun (p : closure_param) -> p.cpname) params
  in
  let free = dyn_free_expr bound body [] in
  let captures =
    List.filter_map
      (fun name ->
         match List.assoc_opt name cap_env with
         | Some (Closure_ty (ps, r)) ->
             (match List.assoc_opt name !(ctx.dyn_subst) with
              | Some _ ->
                  Some
                    ( name,
                      Closure_ty (ps, r),
                      { edesc = Ident name; espan = span } )
              | None -> (
                  match List.assoc_opt name scope with
                  | Some (Some ib)
                    when not
                           (List.exists ty_mentions_ty_var ps)
                         && not (ty_mentions_ty_var r) ->
                      Sla_error.warn span
                        (Printf.sprintf
                           "dyn Fn closure captures plain \
                            closure '%s': the nested closure \
                            is modelled as an inner dyn Fn \
                            (fn, env) pair stored in the \
                            outer environment (downgrade: \
                            the inner environment is built \
                            at the coercion site; explicitly \
                            borrowed closures share capture \
                            places, owned closures copy them)"
                           name);
                      let (ihelper, isig, icaptures, ienv) =
                        dyn_make_helper ~borrow_captures
                          ~let_bound:true ~cret:ib.cb_ret ctx
                          subst span (ps, r)
                          ib.cb_params ib.cb_body ib.cb_env
                          ib.cb_scope
                      in
                      Some
                        ( name,
                          Closure_ty (fst isig, snd isig),
                          dyn_pair_expr span ihelper
                            icaptures ienv )
                  | _ ->
                      err span
                        (Printf.sprintf
                           "dyn Fn closure captures closure \
                            '%s': nested plain-closure \
                            captures are modelled only for \
                            a let-bound closure literal in \
                            scope in the slabob subset \
                            (recorded blocker)"
                           name)))
         | Some ty ->
             (* slabob r8c GHA fix: a captured [&]/[&mut]
                parameter is stored as the borrow word, not
                an owned copy of the pointee (the body
                environment carries the pointee type only). *)
             (match boxed_dyn_sig_of_ty ty with
              | Some (ps, r) ->
                  (* Forward capture of a [Box<dyn Fn>]: store
                     the (fn, env) pair by value (deepcopy +
                     retain at env fill, pair release at env
                     drop) instead of shallow-copying the box
                     pointer, which double-freed against the
                     original binding (gapfix-c). *)
                  Some
                    ( name,
                      Closure_ty (ps, r),
                      { edesc =
                          Deref { edesc = Ident name; espan = span };
                        espan = span } )
              | None ->
                  let ty =
                    match
                      (ty, List.assoc_opt name !(ctx.borrow_params))
                    with
                    | (Ref_ty _ | Mut_ref_ty _), _ -> ty
                    | _, Some true -> Mut_ref_ty ty
                    | _, Some false -> Ref_ty ty
                    | _, None -> ty
                  in
                  let ty, value =
                    match ty with
                    | Ref_ty _ | Mut_ref_ty _ ->
                        (ty, { edesc = Ident name; espan = span })
                    | Box_ty _
                      when Sla_error.is_rattle_compat () ->
                        (* shardAA: Box capture ([let mut total
                           = Box::new(0); .. |..| *total = ..],
                           ococrt media_limit measure_media):
                           store the borrow word naming the
                           caller's Box slot, so deref writes
                           land in the caller's pointee instead
                           of a deep-copied Box. *)
                        ( Ref_ty ty,
                          { edesc =
                              Ref
                                { edesc = Ident name;
                                  espan = span };
                            espan = span } )
                    | _ when borrow_captures ->
                        (Ref_ty ty,
                         { edesc = Ref { edesc = Ident name; espan = span };
                           espan = span })
                    | (Vec_ty _ | Map_ty _ | Set_ty _
                      | Struct_ty _ | Enum_ty _
                      | Prim Sa_types.Ptr)
                      when Sla_error.is_rattle_compat ()
                           && not let_bound ->
                        (* shardBJ: a plain closure captures a
                           collection/String by borrow in the
                           source semantics, so mutation
                           through the capture
                           ([each(|x| seen.push(x), ..)],
                           [log.push_str(..)]) must land in
                           the caller's home; the owned env
                           copy grew its own buffer and the
                           caller kept the empty collection
                           (index panic).  Store the borrow
                           word like [&closure] does; a
                           let-bound (move) closure keeps its
                           own state. *)
                        (Ref_ty ty,
                         { edesc = Ref { edesc = Ident name; espan = span };
                           espan = span })
                    | _ -> (ty, { edesc = Ident name; espan = span })
                  in
                  Some (name, ty, value))
         | None -> None)
      free
  in
  let assigned_captures =
    dyn_check_capture_assign span
      (List.map (fun (name, ty, _) -> (name, ty)) captures)
      body
  in
  (* shardAE: an inline [&closure] assigning a borrowed
     scalar capture writes the caller's place in native
     SLA semantics; that write-back is not modelled and
     stays loud (test_sla dyn Fn mut capture).  A
     let-bound move closure's capture is its own state
     (below), and an owned holder's capture writes back
     to the env slot. *)
  if borrow_captures && not let_bound then
    List.iter
      (fun n ->
         match
           List.find_opt (fun (name, _, _) -> name = n) captures
         with
         | Some (_, (Ref_ty (Prim _) | Mut_ref_ty (Prim _)), _) ->
             err span
               (Printf.sprintf
                  "dyn Fn closure assigns captured '%s': \
                   FnMut capture write-back is not modelled \
                   in the slabob subset (recorded blocker)"
                  n)
         | _ -> ())
      assigned_captures;
  (* shardAE: an assigned borrowed scalar capture
     ([&mut dyn FnMut] over a move closure) is the
     closure's own state, not the caller's place
     (oracle: the caller's binding is unchanged, the
     closure accumulates).  Store it as an owned copy
     in the env slot and write back there, like an
     owned capture; the borrow-word form segfaulted
     (the env field fill stored the pointee value in
     the pointer slot).  Read-only borrowed scalar
     captures take the same owned-copy form (ae14:
     the borrow-word form segfaulted there too). *)
  let captures =
    List.map
      (fun (name, ty, value) ->
         match ty with
         | Ref_ty (Prim p) | Mut_ref_ty (Prim p)
           when p <> Sa_types.Ptr && p <> Sa_types.Void
                && (match value.edesc with
                    | Ref { edesc = Ident n; _ } -> n = name
                    | _ -> false) ->
             ( name, Prim p,
               { edesc = Ident name; espan = span } )
         | _ -> (name, ty, value))
      captures
  in
  (* shardBJ: an assigned scalar capture of a plain
     closure literal coerced against a generic
     [F: FnMut(..)] parameter (or any owned dyn Fn
     coercion) is a [&mut] borrow of the caller's place
     in the source semantics: [run_mut(|d| { counter += d;
     counter })] leaves [counter] updated after the call.
     The owned-copy env slot above kept the accumulation
     inside the closure and silently lost it at drop.
     Store the borrow word instead; the helper binds the
     pointee copy and writes back through the word at
     exit ([borrowed_assigned] below).  Let-bound (move)
     closures keep their own state, [&closure] stays
     loud above, and native SLA is unchanged. *)
  let captures =
    if
      Sla_error.is_rattle_compat ()
      && (not borrow_captures) && not let_bound
    then
      List.map
        (fun (name, ty, value) ->
           match ty with
           | Prim p
             when p <> Sa_types.Ptr && p <> Sa_types.Void
                  && List.mem name assigned_captures
                  && (match value.edesc with
                      | Ident n -> n = name
                      | _ -> false) ->
               ( name, Mut_ref_ty (Prim p),
                 { edesc =
                     Ref_mut { edesc = Ident name; espan = span };
                   espan = span } )
           | _ -> (name, ty, value))
        captures
    else captures
  in
  (* shardM2: a written closure return annotation resolves
     the [-> _] placeholder; against a concrete dyn Fn
     signature a primitive/enum mismatch is loud (other
     representation differences keep the signature, which
     is the storage contract). *)
  let sig_ret =
    match cret with
    | Some ann ->
        let ann = resolve_ty ctx subst span ann in
        if sig_ret = Ty_var "__dyn_ret" then ann
        else begin
          (match (ann, sig_ret) with
           | Prim a, Prim b when a <> b ->
               err span
                 (Printf.sprintf
                    "closure return annotation %s does not \
                     match the dyn Fn return type %s"
                    (ty_name_of ann) (ty_name_of sig_ret))
           | Enum_ty a, Enum_ty b when a <> b ->
               err span
                 (Printf.sprintf
                    "closure return annotation %s does not \
                     match the dyn Fn return type %s"
                    (ty_name_of ann) (ty_name_of sig_ret))
           | _ -> ());
          sig_ret
        end
    | None -> sig_ret
  in
  let sig_ret =
    if sig_ret = Ty_var "__dyn_ret" then begin
      let env' =
        List.map2
          (fun (p : closure_param) t -> (p.cpname, t))
          params sig_ps
        @ cap_env
      in
      match infer_ty ctx subst env' body with
      | Some t when t <> Ty_var "__dyn_ret" -> t
      | _ ->
          err span
            "dyn Fn closure return type cannot be inferred \
             for the [-> _] placeholder in the slabob \
             subset (annotate the dyn Fn return type)"
    end else sig_ret
  in
  incr ctx.dyn_counter;
  let n = !(ctx.dyn_counter) in
  let helper = Printf.sprintf "__slabob_dyn_%d" n in
  let env_name = Printf.sprintf "__SlaDynEnv_%d" n in
  register_dyn_pair ctx span;
  Hashtbl.replace ctx.inst_structs env_name
    { sname = env_name; stparams = [];
      sfields =
        List.map
          (fun (name, ty, _) -> (name, dyn_storage_ty ty))
          captures;
      sopaque = false; sunion = false; sspan = span };
  List.iter
    (fun (name, ty, _) ->
       match ty with
       | Mut_ref_ty _ ->
           Sla_error.warn span
             (Printf.sprintf
                "dyn Fn capture '%s' is &mut: the \
                 environment slot stores it as a plain \
                 borrow word (downgrade: capture-slot \
                 exclusivity is not modelled; no &mut \
                 value is returned)"
                name)
       | _ -> ())
    captures;
  let env_param =
    (* The environment home is owned by the dyn pair;
       the helper only reads captures through
       it (a by-value aggregate parameter would copy the
       home, and a fn item's null environment would be
       copied from). *)
    { pname = "__dyn_env"; pty = Struct_ty env_name;
      pborrow = false; pref = true; pmut = false; pstr = false }
  in
  let sig_params =
    List.map2
      (fun (p : closure_param) ty ->
         dyn_param_of p.cpname (dyn_storage_ty ty))
      params sig_ps
  in
  let body_block =
    match body.edesc with
    | If_expr ({ edesc = Bool_lit true; _ }, b, None) -> b
    | _ -> { stmts = []; tail = Some body }
  in
  (* shardAE: owned scalar capture write-back.  The
     capture let copies the env slot; assignments in
     the body update the local, and the exit path
     stores it back so the next call sees the new
     value ([FnMut] state).  An early [return] would
     bypass the store, so that shape stays loud. *)
  let capture_ty_of n =
    match
      List.find_opt (fun (name, _, _) -> name = n) captures
    with
    | Some (_, ty, _) -> Some ty
    | None -> None
  in
  let owned_assigned =
    List.filter
      (fun n ->
         match capture_ty_of n with
         | Some (Prim _) -> true
         | _ -> false)
      assigned_captures
  in
  (* A borrowed scalar capture ([&mut dyn FnMut] over a
     plain closure) holds the caller's place as a borrow
     word in the env slot: bind the pointee copy and
     write it back through the word at exit. *)
  let borrowed_assigned =
    List.filter
      (fun n ->
         match capture_ty_of n with
         | Some (Ref_ty (Prim _) | Mut_ref_ty (Prim _)) -> true
         | _ -> false)
      assigned_captures
  in
  let body_block =
    if owned_assigned = [] && borrowed_assigned = [] then
      body_block
    else begin
      let rec has_return_expr (x : expr) =
        match x.edesc with
        | Closure _ -> false
        | If_expr (c, t, el) ->
            has_return_expr c || has_return_block t
            || (match el with
                | Some b -> has_return_block b
                | None -> false)
        | Match_expr (scrut, arms) ->
            has_return_expr scrut
            || List.exists
                 (fun (a : match_arm) ->
                    has_return_block a.body)
                 arms
        | Switch_expr (scrut, cases) ->
            has_return_expr scrut
            || List.exists
                 (fun (c : switch_case) ->
                    has_return_block c.sbody)
                 cases
        | Unsafe_expr b -> has_return_block b
        | _ -> false
      and has_return_block (b : block) =
        List.exists has_return_stmt b.stmts
        || (match b.tail with
            | Some e -> has_return_expr e
            | None -> false)
      and has_return_stmt (s : stmt) =
        match s.sdesc with
        | Return _ -> true
        | Block_stmt b | Arena_block b -> has_return_block b
        | While (c, b) -> has_return_expr c || has_return_block b
        | For (_, lo, hi, b) ->
            has_return_expr lo || has_return_expr hi
            || has_return_block b
        | Let (_, _, v) | Let_const (_, _, v)
        | Expr_stmt v | Defer v ->
            has_return_expr v
        | Place_assign (place, _, v)
        | Nullish_assign (place, v) ->
            has_return_expr place || has_return_expr v
        | _ -> false
      in
      if has_return_block body_block then
        err span
          "dyn Fn closure assigns a scalar capture and \
           returns early: FnMut capture write-back on the \
           return path is not modelled in the slabob \
           subset (recorded blocker)";
      let env_field n =
        { edesc =
            Field
              ( { edesc = Ident "__dyn_env"; espan = span }, n );
          espan = span }
      in
      let writebacks =
        List.map
          (fun n ->
             { sdesc =
                 Place_assign
                   ( env_field n, None,
                     { edesc = Ident n; espan = span } );
               sspan = span })
          owned_assigned
        @ List.map
            (fun n ->
               { sdesc =
                   Place_assign
                     ( { edesc = Deref (env_field n);
                         espan = span },
                       None,
                       { edesc = Ident n; espan = span } );
                 sspan = span })
            borrowed_assigned
      in
      match body_block.tail with
      | Some tail ->
          { stmts =
              body_block.stmts
              @ [ { sdesc =
                      Let ("__dyn_wb_ret", None, tail);
                    sspan = span } ]
              @ writebacks;
            tail =
              Some
                { edesc = Ident "__dyn_wb_ret"; espan = span } }
      | None ->
          { stmts = body_block.stmts @ writebacks; tail = None }
    end
  in
  let capture_lets =
    List.map
      (fun (name, ty, _) ->
         let env_field =
           { edesc =
               Field
                 ( { edesc = Ident "__dyn_env"; espan = span },
                   name );
             espan = span }
         in
         if
           (match ty with
            | Ref_ty (Box_ty _) ->
                Sla_error.is_rattle_compat ()
            | _ -> false)
         then
           (* shardAA: Box capture stored as borrow word;
              bind the handle itself ([*__dyn_env.total])
              so body deref writes share the caller's
              pointee instead of a deep-copied Box
              (ococrt media_limit measure_media). *)
           { sdesc =
               Let
                 ( name,
                   (match ty with
                    | Ref_ty (Box_ty _ as box_ty) ->
                        Some box_ty
                    | _ -> Some ty),
                   { edesc = Deref env_field; espan = span } );
             sspan = span }
         else if List.mem name borrowed_assigned then
           (* shardAE: bind the pointee copy; the exit
              write-back stores through the borrow word. *)
           { sdesc =
               Let
                 ( name,
                   (match ty with
                    | Ref_ty (Prim p) | Mut_ref_ty (Prim p) ->
                        Some (Prim p)
                    | _ -> Some ty),
                   { edesc = Deref env_field; espan = span } );
             sspan = span }
         else
           { sdesc =
               Let
                 ( name,
                   (match ty with
                    (* Top-level &str annotations normalize to the String
                       ABI; infer the field's non-owning pair type instead. *)
                    | Ref_ty (Prim Sa_types.Ptr)
                    | Mut_ref_ty (Prim Sa_types.Ptr) -> None
                    | Mut_ref_ty t -> Some (Ref_ty t)
                    | _ -> Some ty),
                   env_field );
             sspan = span })
      captures
  in
  let decl =
    { fname = helper; ftparams = [];
      params = env_param :: sig_params;
      ret_ty = sig_ret;
      ret_borrow_origin = None;
      body =
        { stmts = capture_lets @ body_block.stmts;
          tail = body_block.tail };
      fpub = false; is_extern = false; is_proto = false;
      fno_mangle = false; is_variadic = false; va_name = None;
      fcaps = None; ffails = None; is_async = false;
      fspan = span }
  in
  Hashtbl.replace ctx.fn_sigs helper decl;
  let capture_sigs =
    List.filter_map
      (fun (name, ty, _) ->
         match closure_sig_of_ty ty with
         | Some s -> Some (name, s)
         | None -> (
             match boxed_dyn_sig_of_ty ty with
             | Some s -> Some (name, s)
             | None -> None))
      captures
  in
  (* shardAE: a dyn-typed parameter of the closure
     itself ([|inner: Box<dyn FnOnce()>|], goal_wire
     nested shape) rides in storage form
     ([Box<__SlaDynFn>]) in [sig_params], so
     [rewrite_func]'s parameter registration cannot see
     its signature; queue it like a capture sig so calls
     through it dispatch on [*inner]. *)
  let param_sigs =
    List.filter_map
      (fun ((p : closure_param), ty) ->
         match closure_sig_of_ty ty with
         | Some s -> Some (p.cpname, s)
         | None -> (
             match boxed_dyn_sig_of_ty ty with
             | Some s -> Some (p.cpname, s)
             | None -> None))
      (List.combine params sig_ps)
  in
  Queue.add (decl, capture_sigs @ param_sigs) ctx.dyn_queue;
  (helper, (sig_ps, sig_ret), captures, env_name)

(* The per-signature invoke wrapper: takes the pair plus
   the signature arguments and performs the indirect
   call.  Its body is the [__sla_dyn_indirect] intrinsic,
   which the lowering emits as SA [call_indirect]
   through the vtable-loaded fn pointer with the
   environment word as first argument.  [fails unknown]
   is the extern+cap boundary: the callee is not known
   statically, so capability/failure accounting charges
   the unknown set here, not at every call site. *)
and dyn_invoke_name ctx span (sig_ps, sig_ret) =
  if sig_ret = Ty_var "__dyn_ret" then
    err span
      "dyn Fn signature return type is the [-> _] \
       placeholder at a call site; it resolves only at a \
       coercion site in the slabob subset (recorded \
       blocker)";
  let key =
    "f"
    ^ String.concat "_" (List.map ov_ty_tag sig_ps)
    ^ "_e" ^ ov_ty_tag sig_ret
  in
  match Hashtbl.find_opt ctx.dyn_invoke_cache key with
  | Some name -> name
  | None ->
      let name = "__sla_dyn_invoke_" ^ key in
      Hashtbl.replace ctx.dyn_invoke_cache key name;
      register_dyn_pair ctx span;
      let pair_param =
        { pname = "__dyn_pair"; pty = dyn_pair_ty;
          pborrow = false; pref = true; pmut = false; pstr = false }
      in
      let sig_params =
        List.mapi
          (fun i ty ->
             dyn_param_of
               (Printf.sprintf "__dyn_arg_%d" i) ty)
          sig_ps
      in
      let call_args =
        List.map
          (fun (p : param) ->
             { edesc = Ident p.pname; espan = span })
          (pair_param :: sig_params)
      in
      let decl =
        { fname = name; ftparams = [];
          params = pair_param :: sig_params;
          ret_ty = sig_ret;
          ret_borrow_origin = None;
          body =
            { stmts = [];
              tail =
                Some
                  { edesc =
                      Call ("__sla_dyn_indirect", call_args);
                    espan = span } };
          fpub = false; is_extern = false; is_proto = false;
          fno_mangle = false; is_variadic = false;
          va_name = None; fcaps = None;
          ffails = Some [ "unknown" ]; is_async = false;
          fspan = span }
      in
      Hashtbl.replace ctx.fn_sigs name decl;
      Queue.add (decl, []) ctx.dyn_queue;
      name

(* Coerce one value to a [dyn Fn] pair against a
   signature: a closure literal, [&closure], a let-bound
   closure, a fn item ([&since], env = null), a [dyn Fn]
   binding (the pair itself, forwarding/storage), or a
   call to a [dyn Fn]-returning function ([clock()]).
   Returns the pair expression and the resolved
   signature.  Anything else (a computed function value
   of unknown provenance) stays loud.  [rewrite] is the
   caller's [rewrite_expr ~expected:None]: this group is
   defined before the rewrite group, so it cannot call
   [rewrite_expr] directly (GHA r8c merge: unbound value
   at the stored-pair / producer-call arms below). *)
and dyn_coerce ctx subst env span sig_ ~rewrite (arg : expr) =
  (* Explicitly borrowed closures share captures with the caller, rather
     than snapshotting interior-mutable state and large containers.
     Owned dyn values keep the existing by-value capture convention. *)
  let borrow_captures =
    match arg.edesc with
    | Ref _ | Ref_mut _ | Borrow _ -> true
    | _ -> false
  in
  let rec strip (a : expr) =
    match a.edesc with
    | Ref inner | Ref_mut inner | Borrow inner -> strip inner
    | _ -> a
  in
  let from_closure ?(let_bound = false) ?cret params body cap_env
      scope =
    let (helper, sig', captures, env_name) =
      dyn_make_helper ~borrow_captures ~let_bound ?cret ctx subst
        span sig_ params body cap_env scope
    in
    (dyn_pair_expr span helper captures env_name, sig')
  in
  let a = strip arg in
  match a.edesc with
  | Closure (params, cret, body) ->
      from_closure ~cret params body env !(ctx.closure_env)
  | Ident name -> (
      match List.assoc_opt name !(ctx.closure_env) with
      | Some (Some b) ->
          from_closure ~let_bound:true ~cret:b.cb_ret b.cb_params
            b.cb_body b.cb_env b.cb_scope
      | _ -> (
          match List.assoc_opt name !(ctx.dyn_subst) with
          | Some _ ->
              (* A [Box<dyn Fn>] binding forwards as the pair
                 stored in its heap block: [*f].  An unboxed
                 pair binding forwards as itself. *)
              ( (match List.assoc_opt name env with
                 | Some (Box_ty _ | Rc_ty ((Rc | Arc), _)) ->
                     { edesc = Deref a; espan = span }
                 | _ -> a),
                sig_ )
          | None -> (
              match Hashtbl.find_opt ctx.fn_sigs name with
              | Some f when not (List.mem_assoc name env) ->
                  let (sig_ps, sig_ret) = sig_ in
                  let sig_ret =
                    if sig_ret = Ty_var "__dyn_ret" then
                      f.ret_ty
                    else sig_ret
                  in
                  let params =
                    List.mapi
                      (fun i ty ->
                         { cpname =
                             Printf.sprintf "__dyn_item_%d" i;
                           cpty = Some ty })
                      sig_ps
                  in
                  let call_args =
                    List.map
                      (fun (p : closure_param) ->
                         { edesc = Ident p.cpname;
                           espan = span })
                      params
                  in
                  from_closure params
                    { edesc = Call (name, call_args);
                      espan = span }
                    env []
                  |> fun (e, _) -> (e, (sig_ps, sig_ret))
              | _ ->
                  err span
                    (Printf.sprintf
                       "dyn Fn argument '%s' is not a closure \
                        literal, let-bound closure, dyn Fn \
                        binding, or fn item in the slabob \
                        subset (computed function values are \
                        a recorded blocker)"
                       name))))
  | Deref inner -> (
      (* gapfix-c: [&*f] against a [&dyn Fn] parameter (the
         deref-coercion wrap of a [Box<dyn Fn>] binding)
         strips to [*f], which is the pair itself. *)
      match inner.edesc with
      | Ident name
        when List.mem_assoc name !(ctx.dyn_subst) ->
          (a, sig_)
      | Field _ | Index _
        when (match
                try infer_ty ctx subst env inner
                with _ -> None
              with
              | Some ty ->
                  boxed_dyn_sig_of_ty ty <> None
                  || closure_sig_of_ty ty <> None
              | None -> false) ->
          (* shardAE: [&*holder.f] / [&*v[0]] -- the stored
             [Box]/[Arc]/[Rc<dyn Fn>] field/element
             dereferences to the pair itself, exactly like
             a holder binding. *)
          (rewrite a, sig_)
      | _ ->
          err span
            "dyn Fn argument is not a closure literal, \
             let-bound closure, dyn Fn binding, or fn item in \
             the slabob subset (computed function values are a \
             recorded blocker)")
  | Field _ | Index _ ->
      (* A stored pair (struct/enum field, environment
         slot, Vec element) forwards as-is. *)
      (rewrite arg, sig_)
  | Assoc_call (("std::mem" | "mem"), ("take" | "replace"), _) ->
      (* cl2-20: [mem::take(place)] of a stored pair yields
         the pair itself (generic [empty<T>] over a closure-
         mentioning [T]); forward like a stored pair. *)
      (rewrite arg, sig_)
  | Call ("panic", _) ->
      (* shardA: [panic] diverges (never type), so it
         coerces to any fn-pointer / [dyn Fn] type; this
         is the generated non-exhaustive-match arm under
         a fn-returning [match] (hash_fn_of_code). *)
      (rewrite arg, sig_)
  | Call (name, _) -> (
      match Hashtbl.find_opt ctx.fn_sigs name with
      | Some f when closure_sig_of_ty f.ret_ty <> None ->
          (rewrite arg, sig_)
      | _ -> (
          (* shardA: calling a fn-pointer / [dyn Fn] binding
             whose result is itself a fn value
             ([f: fn(i64) -> fn(i64) -> i64; let g = f(0)])
             yields the pair directly. *)
          let callee_sig =
            match List.assoc_opt name !(ctx.dyn_subst) with
            | Some _ as s -> s
            | None -> (
                match List.assoc_opt name env with
                | Some ty -> closure_sig_of_ty ty
                | None -> None)
          in
          match callee_sig with
          | Some (_, ret) when closure_sig_of_ty ret <> None ->
              (rewrite arg, sig_)
          | _ ->
              err span
                (Printf.sprintf
                   "dyn Fn argument is a call to '%s', which \
                    does not return a dyn Fn value, in the \
                    slabob subset (recorded blocker)"
                   name)))
  | _ -> (
      (* shardA: any other producer whose inferred type is
         a closure signature ([(h.f)(x)] returning a fn,
         a method/assoc call returning a fn value) already
         yields the pair; rewrite it as-is. *)
      match
        try infer_ty ctx subst env arg with _ -> None
      with
      | Some ty when closure_sig_of_ty ty <> None ->
          (rewrite arg, sig_)
      | _ ->
          err span
            "dyn Fn argument is not a closure literal, \
             let-bound closure, dyn Fn binding, or fn item in \
             the slabob subset (computed function values are a \
             recorded blocker)")

and gmethod_target_of_ty = function
  | Struct_ty n | Enum_ty n -> Some n
  | Ref_ty t | Mut_ref_ty t -> gmethod_target_of_ty t
  | Prim t -> Some (Sa_types.prim_type_name t)
  | _ -> None

(* Instantiate a generic method at a call site, binding its
   type parameters from the argument types (the [fail<T>]
   shape: [T] from the [x: T] argument).  [soft] inference
   probes return [None] instead of raising when [T] cannot
   be bound yet. *)
and instantiate_gmethod ?(expected : ty option) ctx subst env
    (e : expr) target mname unify_args ~soft =
  match Hashtbl.find_opt ctx.gmethods (target, mname) with
  | None -> None
  | Some (template, kind, self_ty) -> (
      let tparams = gmethod_tparams template in
      let work () =
        if List.length unify_args <> List.length template.params
        then
          err e.espan
            (Printf.sprintf
               "generic method '%s' expects %d arguments, got %d"
               mname (List.length template.params)
               (List.length unify_args));
        let subst_ref = ref [] in
        let deferred = ref [] in
        List.iter2
          (fun (p : param) a ->
             match infer_ty ctx subst env a with
             | Some aty ->
                 unify ctx e.espan mname subst_ref p.pty aty a
             | None -> deferred := (p, a) :: !deferred)
          template.params unify_args;
        List.iter
          (fun ((p : param), a) ->
             let aty =
               match (a.edesc, p.pty) with
               | None_ctor, Generic_ty ("Option", [ t ]) ->
                   let t' =
                     match t with
                     | Ty_var n ->
                         (match List.assoc_opt n !subst_ref with
                          | Some bound -> bound
                          | None -> t)
                     | _ -> t
                   in
                   Some (Enum_ty (register_opt ctx t'))
               | Some_ctor v, Generic_ty ("Option", _) ->
                   (match infer_ty ctx subst env v with
                    | Some vt ->
                        Some (Enum_ty (register_opt ctx vt))
                    | None -> None)
               | _ -> None
             in
             match aty with
             | Some aty ->
                 unify ctx e.espan mname subst_ref p.pty aty a
             | None ->
                 (* The argument type is not inferable alone;
                    if its parameter mentions no unbound type
                    variable the rewrite expected-type carries
                    it, otherwise [T] stays unbound below. *)
                 ())
          (List.rev !deferred);
        (* slabob r8a GHA fix: the expected result type
           binds return-only parameters only through a
           composite return type ([-> Vec<T>]); a bare
           [-> T] stays the recorded loud blocker below,
           not silently the caller's expected type.
           slabob r9: a bare [-> T] whose [T] also appears
           in a parameter ([fail<T>(&self, e, x: T) -> T],
           lang.rt) is not return-only: the argument is
           present but may not infer alone ([Vec::new()]
           element unknown), so the expected type (match
           sibling arm / annotated binding / function
           return) binds [T], as in Rust.  A [T] absent
           from every parameter stays loud. *)
        (match (expected, template.ret_ty) with
         | Some ety, ret
           when (match ret with
                 | Ty_var tp ->
                     List.exists
                       (fun (p : param) ->
                          List.mem tp (ty_var_names p.pty))
                       template.params
                 | _ -> true) ->
             (try
                unify ctx e.espan mname subst_ref ret ety e
              with _ -> ())
         | _ -> ());
        let targs =
          List.map
            (fun tp ->
               match List.assoc_opt tp !subst_ref with
               | Some t -> t
               | None ->
                   err e.espan
                     (Printf.sprintf
                        "cannot infer type argument '%s' for \
                         generic method '%s' from its \
                         arguments in the slabob subset \
                         (return-only type parameters are a \
                         recorded blocker)"
                        tp mname))
            tparams
        in
        let subst' = List.combine tparams targs in
        let mangled = mangle_args mname targs in
        let params =
          List.map
            (fun (p : param) ->
               { p with
                 pty = resolve_ty ctx subst' e.espan p.pty })
            template.params
        in
        let ret_ty = resolve_ty ctx subst' e.espan template.ret_ty in
        (match ret_ty with
         | Mut_ref_ty elem
           when (not (ty_mentions_ty_var elem))
                && not
                     (Sla_error.is_rattle_compat ()
                      && kind = Self_mut
                      && mut_return_sourced_from_self
                           template.body) ->
             (* Compat downgrade (user ruling 2026-12-30):
                [&mut] return sourced from a [&mut self]
                receiver passes here; the warning fires when
                the instantiated method lowers.  Native and
                non-self-sourced returns stay frozen. *)
             err e.espan
               (Printf.sprintf
                  "generic method '%s' returns &mut: &mut \
                   return values are frozen (the unified \
                   &mut rule: &mut is parameter-only and \
                   never escapes the call)"
                  mname)
         | _ -> ());
        if not (Hashtbl.mem ctx.gmethod_started (target, mangled))
        then begin
          Hashtbl.replace ctx.gmethod_started (target, mangled) ();
          let full =
            { template with
              fname = mangled; ftparams = [];
              params = with_self_param kind self_ty params;
              ret_ty }
          in
          Hashtbl.replace ctx.methods (target, mangled)
            (full, kind);
          Queue.add
            (target, mangled, template, kind, self_ty, subst')
            ctx.gmethod_queue
        end;
        Some (mangled, ret_ty, params)
      in
      if soft then
        try work () with Sla_error.Error _ -> None
      else work ())

and resolve_overload ctx subst env span name args : func_decl =
  let members = Hashtbl.find ctx.ov_sets name in
  let arg_info =
    List.map
      (fun a -> (literal_class_of a, infer_ty ctx subst env a))
      args
  in
  let param_matches (p : param) (cls, aty) =
    match cls with
    | Int_class -> is_integer_class_ty p.pty
    | Float_class -> is_float_class_ty p.pty
    | No_class ->
        (match aty with Some t -> t = p.pty | None -> false)
  in
  let member_matches (f : func_decl) =
    let nfixed = List.length f.params in
    let nargs = List.length args in
    if f.is_variadic then
      nargs >= nfixed
      && List.for_all2 param_matches f.params
           (List.filteri (fun i _ -> i < nfixed) arg_info)
    else
      nargs = nfixed && List.for_all2 param_matches f.params arg_info
  in
  let winners = List.filter member_matches members in
  match winners with
  | [ f ] -> f
  | [] ->
      let arg_desc =
        String.concat ", "
          (List.map
             (fun (_, aty) ->
                match aty with
                | Some t -> ov_ty_name t
                | None -> "unknown")
             arg_info)
      in
      err span
        (Printf.sprintf
           "no overload of `%s` matches the argument types (%s); \
            candidates: %s"
           name arg_desc (ov_candidate_list name members))
  | _ ->
      err span
        (Printf.sprintf
           "AmbiguousCall: call to `%s` matches multiple \
            overloads: %s"
           name (ov_candidate_list name winners))

(* [using] static-extension resolution (BI, mirroring the
   referee DEF-E0 checker): a method call [recv.m(args)]
   resolves to the [pub] module function [prefix__m] of a
   [using prefix;] module in scope when its first parameter
   matches the receiver type and the arity matches exactly
   (receiver included).  Resolution order is the referee's:
   inherent impl methods first, then builtin collection /
   Option / Result methods, then [using] extensions; the
   first two are guarded here and keep their existing
   lowering.  Two in-scope modules offering a matching
   extension is an [AmbiguousCall]; a non-[pub] member
   never registers.  A borrow-typed first parameter
   ([v: &Vec<T>], recorded as [pref]) matches an owned or
   already-borrowed receiver, with the auto-borrow applied
   by the caller.  Returns the call name (member key for an
   overload-set member, mangled name for a generic
   instantiation) and the resolved declaration. *)
and resolve_using_ext ctx subst env span recv mname args :
    (string * func_decl) option =
  let prefixes = !(ctx.using_scopes) @ ctx.using_global in
  if prefixes = [] then None
  else
    match infer_ty ctx subst env recv with
    | None -> None
    | Some rty ->
        let inherent =
          match rty with
          | Struct_ty tname | Enum_ty tname ->
              (match Hashtbl.find_opt ctx.methods (tname, mname) with
               | Some (_, (Self_copy | Self_ref | Self_mut)) -> true
               | _ -> mname = "clone")
          | Prim t ->
              slabob_prim_user_method ctx t mname <> None
              || slabob_prim_method_ret ctx t mname <> None
          | _ -> false
        in
        let builtin =
          match rty with
          | Struct_ty _ | Enum_ty _ | Prim _ | Raw_ptr | Ty_var _ ->
              false
          | _ ->
              List.mem mname
                [ "len"; "push"; "pop"; "insert"; "remove"; "get";
                  "contains"; "contains_key"; "clear"; "clone";
                  "reserve"; "reserve_exact"; "try_reserve";
                  "try_reserve_exact"; "capacity"; "union";
                  "keys"; "values";
                  "as_bytes"; "bytes"; "as_ptr"; "as_mut_ptr"; "del";
                  "iter"; "borrow"; "borrow_mut"; "into_raw";
                  "is_some"; "is_none"; "is_ok"; "is_err"; "unwrap";
                  "unwrap_or"; "unwrap_or_else";
                  "unwrap_or_default"; "copied"; "map"; "and_then";
                  "rev"; "skip"; "take"; "count"; "sum"; "find";
                  "max"; "fold"; "collect"; "eq"; "debug"; "hash" ]
        in
        if inherent || builtin then None
        else begin
          let base_ty =
            match rty with Ref_ty t -> t | t -> t
          in
          let recv_matches (f : func_decl) =
            match f.params with
            | [] -> false
            | p :: _ ->
                let arity_ok =
                  if f.is_variadic then
                    List.length args + 1 >= List.length f.params
                  else List.length f.params = List.length args + 1
                in
                arity_ok
                && (p.pty = base_ty || p.pty = rty
                    || (match p.pty with
                        | Ty_var _ -> true
                        | _ -> false))
          in
          (* Candidate descriptors first, so an ambiguous set
             errors before any generic instantiation. *)
          let candidates =
            List.filter_map
              (fun prefix ->
                 let symbol = prefix ^ "__" ^ mname in
                 match Hashtbl.find_opt ctx.fn_sigs symbol with
                 | Some f when f.fpub && recv_matches f ->
                     Some (symbol, `Plain f)
                 | _ ->
                     (match Hashtbl.find_opt ctx.ov_sets symbol with
                      | Some members
                        when List.exists
                               (fun (f : func_decl) ->
                                  f.fpub && recv_matches f)
                               members ->
                          Some (symbol, `Overload)
                      | _ ->
                          (match Hashtbl.find_opt ctx.gfns symbol with
                           | Some f when f.fpub && recv_matches f ->
                               Some (symbol, `Generic)
                           | _ -> None)))
              prefixes
          in
          let candidates =
            List.fold_left
              (fun acc c ->
                 if List.exists (fun (sym, _) -> sym = fst c) acc
                 then acc
                 else acc @ [ c ])
              [] candidates
          in
          match candidates with
          | [] -> None
          | [ (symbol, `Plain f) ] -> Some (symbol, f)
          | [ (symbol, `Overload) ] ->
              let f =
                resolve_overload ctx subst env span symbol
                  (recv :: args)
              in
              Some (f.fname, f)
          | [ (symbol, `Generic) ] ->
              let call_args = recv :: args in
              let fake =
                { edesc = Call (symbol, call_args); espan = span }
              in
              let targs =
                infer_generic_targs ctx subst env fake symbol
                  call_args
              in
              let mangled = instantiate_fn ctx span symbol targs in
              (match Hashtbl.find_opt ctx.fn_sigs mangled with
               | Some f -> Some (mangled, f)
               | None -> None)
          | _ ->
              err span
                (Printf.sprintf
                   "AmbiguousCall: Ambiguous static extension \
                    call `%s` for type `%s` (candidates: %s; \
                    qualify by removing one [using] module)"
                   mname (ty_name_of base_ty)
                   (String.concat ", "
                      (List.map fst candidates)))
        end

(* slabob r9k: a [ptr] closure annotation parses to [Raw_ptr]
   (sla_parser), while a string-literal element type is
   [Prim Sa_types.Ptr]; both print as "ptr" but are structurally
   unequal, so the iterator closure guards below rejected
   [|item: ptr|] over string elements with "has type ptr,
   expected ptr".  Treat the two representations as the same
   surface type at those guards only; the parser mapping stays
   (the unsafe raw-pointer boundary relies on [Raw_ptr]). *)
let rec ty_equiv a b =
  a = b
  ||
  match (a, b) with
  | Raw_ptr, Prim Sa_types.Ptr | Prim Sa_types.Ptr, Raw_ptr -> true
  (* shardAA: iterator closure parameters carry the borrow
     the source wrote ([|(k, _): &&(Kind, Window)|] over a
     by-value element, ococrt media_limit merge_counts);
     borrow nesting is not modelled, so a reference layer
     either side is equivalent here. *)
  | (Ref_ty a | Mut_ref_ty a), b -> ty_equiv a b
  | a, (Ref_ty b | Mut_ref_ty b) -> ty_equiv a b
  | _ -> false

let check_ident ctx env (e : expr) name =
  match List.assoc_opt name env with
  | Some _ -> ()
  | None ->
      if Hashtbl.mem ctx.const_tys name then ()
      else
        err e.espan (Printf.sprintf "undefined variable '%s'" name)

(* slabob R7-C: generic struct literal without explicit
   type arguments ([Near { s, v }] for [Near<'a, T>] --
   lifetimes are erased, [T] is inferred from field values
   or the expected type).  Uninferable parameters stay loud. *)
let infer_generic_struct_args ctx subst env _span name fields
    expected : ty list option =
  match Hashtbl.find_opt ctx.gstructs name with
  | None -> None
  | Some template ->
      let binds = Hashtbl.create 4 in
      let rec unify tmpl actual =
        match (tmpl, actual) with
        | Ty_var v, t ->
            (match Hashtbl.find_opt binds v with
             | Some t' -> if t' <> t then raise Exit
             | None -> Hashtbl.replace binds v t)
        | Generic_ty (n, args), Generic_ty (n', args')
          when n = n' && List.length args = List.length args' ->
            List.iter2 unify args args'
        | Vec_ty a, Vec_ty b | Box_ty a, Box_ty b
        | Slice_ty a, Slice_ty b | Ref_ty a, Ref_ty b
        | Mut_ref_ty a, Mut_ref_ty b | Iter_ty a, Iter_ty b
        | Refcell_ty a, Refcell_ty b | Future_ty a, Future_ty b
        | Task_ty a, Task_ty b ->
            unify a b
        | Array_ty (a, _), Array_ty (b, _) -> unify a b
        | Rc_ty (_, a), Rc_ty (_, b) -> unify a b
        | _ -> ()
      in
      (try
         (match expected with
          | Some (Struct_ty m) -> (
              match Hashtbl.find_opt ctx.inst_info m with
              | Some (base, args) when base = name ->
                  List.iter2
                    (fun v t -> Hashtbl.replace binds v t)
                    template.stparams args
              | _ -> ())
          | _ -> ());
         List.iter
           (fun (fname, v) ->
              match List.assoc_opt fname template.sfields with
              | Some tmpl -> (
                  match infer_ty ctx subst env v with
                  | Some actual -> unify tmpl actual
                  | None -> ())
              | None -> ())
           fields;
         let args =
           List.map
             (fun v -> Hashtbl.find_opt binds v)
             template.stparams
         in
         if List.for_all Option.is_some args then
           Some (List.map Option.get args)
         else None
       with Exit -> None)

(* slabob r9f: the expected type of a call argument against
   a parameter -- a [&mut [T]] parameter records its
   mutability in [pmut] with [pty] the plain slice, so
   restore the [&mut] wrapper for the readonly-upgrade
   check in [rewrite_expr]. *)
let param_expected_ty (p : param) : ty =
  match p.pty with
  | Slice_ty _ when p.pref && p.pmut -> Mut_ref_ty p.pty
  | _ -> p.pty

(* try_into [Ok]-binder use-site binding: the types the
   binder's uses in [blk] demand -- a call/method argument
   against a declared parameter ([self.near(.., a, ..)]
   with [a: &mut Near]), an annotated let, a place
   assignment, a struct/enum field fill, or a return.
   Slice/str parameters are coercion sites and bind
   nothing (an array borrow also fits them); generic
   parameters bind nothing.  Aliases ([let x = a]) are
   followed; a shadowing binding stops the scan. *)
let binder_use_tys ctx subst env binder (blk : block) : ty list =
  let found = ref [] in
  let aliases = ref [ binder ] in
  let record ty =
    if
      (not (ty_mentions_ty_var ty))
      && not (List.mem ty !found)
    then found := ty :: !found
  in
  let param_ty (p : param) =
    match p.pty with
    | Slice_ty _ -> None
    | Prim Sa_types.Ptr when p.pref || p.pstr -> None
    | _ ->
        Some
          (if p.pmut then Mut_ref_ty p.pty
           else if p.pref then Ref_ty p.pty
           else p.pty)
  in
  let arg_candidate (p : param) (a : expr) =
    let strip_ref = function
      | Ref_ty t | Mut_ref_ty t -> Some t
      | _ -> None
    in
    match a.edesc with
    | Ident name when List.mem name !aliases ->
        Option.iter record (param_ty p)
    | Borrow { edesc = Ident name; _ }
      when List.mem name !aliases ->
        Option.iter record (param_ty p)
    | (Ref { edesc = Ident name; _ }
      | Ref_mut { edesc = Ident name; _ })
      when List.mem name !aliases -> (
        match param_ty p with
        | Some t -> Option.iter record (strip_ref t)
        | None -> ())
    | Deref { edesc = Ident name; _ }
      when List.mem name !aliases -> (
        (* slabob r9n: [*x] against a value parameter binds
           [x] as a borrow of it ([u64::from_le_bytes] of [x]
           binds [x: &[u8; 8]] for a [first_chunk] binder). *)
        match param_ty p with
        | Some (Ref_ty _ | Mut_ref_ty _) -> ()
        | Some t -> record (Ref_ty t)
        | None -> ())
    | _ -> ()
  in
  let args_candidate params args =
    if List.length params = List.length args then
      List.iter2 arg_candidate params args
  in
  let safe_infer e =
    try infer_ty ctx subst env e with _ -> None
  in
  let rec scan_block (b : block) =
    let rec go = function
      | [] -> Option.iter scan_expr b.tail
      | (s : stmt) :: rest ->
          if scan_stmt s then go rest
    in
    go b.stmts
  and scan_stmt (s : stmt) : bool =
    match s.sdesc with
    | Let (name, ann, v) | Let_const (name, ann, v) ->
        (match (ann, v.edesc) with
         | Some t, Ident n when List.mem n !aliases -> (
             match
               try Some (resolve_ty ctx subst s.sspan t)
               with _ -> None
             with
             | Some ty -> record ty
             | None -> ())
         | Some t, Deref { edesc = Ident n; _ }
           when List.mem n !aliases -> (
             match
               try Some (resolve_ty ctx subst s.sspan t)
               with _ -> None
             with
             | Some ty -> record (Ref_ty ty)
             | None -> ())
         | None, Ident n when List.mem n !aliases ->
             aliases := name :: !aliases
         | _ -> ());
        scan_expr v;
        name <> binder
    | Place_assign (place, None, v) ->
        (match v.edesc with
         | Ident n when List.mem n !aliases -> (
             match safe_infer place with
             | Some ty -> record ty
             | None -> ())
         | _ -> ());
        scan_expr place;
        scan_expr v;
        true
    | Place_assign (place, _, v) ->
        scan_expr place;
        scan_expr v;
        true
    | Return (Some ({ edesc = Ident n; _ } as e)) ->
        if List.mem n !aliases && ctx.cur_ret <> Prim Sa_types.Void
        then record ctx.cur_ret;
        scan_expr e;
        true
    | Return (Some e) ->
        scan_expr e;
        true
    | Expr_stmt e ->
        scan_expr e;
        true
    | Block_stmt b | Arena_block b ->
        scan_block b;
        true
    | While (c, b) ->
        scan_expr c;
        scan_block b;
        true
    | For (name, lo, hi, b) ->
        scan_expr lo;
        scan_expr hi;
        if name <> binder then scan_block b;
        true
    | For_keys (name, recv, b) ->
        scan_expr recv;
        if name <> binder then scan_block b;
        true
    | Nullish_assign (place, v) ->
        scan_expr place;
        scan_expr v;
        true
    | Defer e ->
        scan_expr e;
        true
    | _ -> true
  and scan_expr (e : expr) =
    match e.edesc with
    | Call (fname, args) ->
        (match Hashtbl.find_opt ctx.fn_sigs fname with
         | Some f -> args_candidate f.params args
         | None -> (
             match Hashtbl.find_opt ctx.ov_sets fname with
             | Some fs ->
                 List.iter
                   (fun (f : func_decl) ->
                      args_candidate f.params args)
                   fs
             | None -> ()));
        List.iter scan_expr args
    | Generic_call (fname, targs, args) ->
        (match Hashtbl.find_opt ctx.gfns fname with
         | Some f
           when List.length f.ftparams = List.length targs -> (
             let subst' =
               List.combine f.ftparams
                 (List.map
                    (fun t ->
                       try resolve_ty ctx subst e.espan t
                       with _ -> t)
                    targs)
               @ subst
             in
             let params =
               List.map
                 (fun (p : param) ->
                    { p with
                      pty =
                        (try resolve_ty ctx subst' e.espan p.pty
                         with _ -> p.pty) })
                 f.params
             in
             args_candidate params args)
         | _ -> ());
        List.iter scan_expr args
    | Method_call (recv, mname, args) ->
        (match safe_infer recv with
         | Some ty -> (
             let rec strip = function
               | Ref_ty t | Mut_ref_ty t | Box_ty t
               | Rc_ty (_, t) ->
                   strip t
               | t -> t
             in
             match strip ty with
             | Struct_ty tname | Enum_ty tname -> (
                 match slabob_user_method ctx tname mname with
                 | Some (f, _) ->
                     if List.length f.params = List.length args + 1
                     then args_candidate (List.tl f.params) args
                     else args_candidate f.params args
                 | None -> ())
             | Prim t -> (
                 match slabob_prim_user_method ctx t mname with
                 | Some (f, _) ->
                     if List.length f.params = List.length args + 1
                     then args_candidate (List.tl f.params) args
                     else args_candidate f.params args
                 | None -> ())
             | _ -> ())
         | None -> ());
        scan_expr recv;
        List.iter scan_expr args
    | Assoc_call (tname, mname, args) ->
        (match Hashtbl.find_opt ctx.methods (tname, mname) with
         | Some (f, _) -> args_candidate f.params args
         | None -> (
             (* slabob r9n: [u64::from_le_bytes] demands
                [[u8; 8]]; synthesize the builtin parameter
                so the binder scan can bind [x: &[u8; 8]]. *)
             match (tname, mname) with
             | ( ("u16" | "i16" | "u32" | "i32" | "u64" | "i64"
                 | "u128" | "i128" | "usize" | "isize"),
                 ("from_le_bytes" | "from_be_bytes") ) ->
                 let width =
                   match tname with
                   | "u16" | "i16" -> 2
                   | "u32" | "i32" -> 4
                   | "u128" | "i128" -> 16
                   | _ -> 8
                 in
                 args_candidate
                   [ { pname = "__sla_bytes";
                       pty = Array_ty (Prim Sa_types.U8, width);
                       pborrow = false; pref = false;
                       pmut = false; pstr = false } ]
                   args
             | _ -> ()));
        List.iter scan_expr args
    | Struct_lit (name, fields, update) ->
        (match struct_fields_of ctx name with
         | Some sfields ->
             List.iter
               (fun (fname, fe) ->
                  match fe.edesc with
                  | Ident n when List.mem n !aliases -> (
                      match List.assoc_opt fname sfields with
                      | Some ty -> record ty
                      | None -> ())
                  | _ -> ())
               fields
         | None -> ());
        List.iter (fun (_, fe) -> scan_expr fe) fields;
        Option.iter scan_expr update
    | Enum_lit (name, vname, fields) ->
        let decl =
          match Hashtbl.find_opt ctx.plain_enums name with
          | Some _ as d -> d
          | None -> Hashtbl.find_opt ctx.inst_enums name
        in
        (match decl with
         | Some ed -> (
             match
               List.find_opt
                 (fun (v : enum_variant) -> v.vname = vname)
                 ed.evariants
             with
             | Some v ->
                 List.iter
                   (fun (fname, fe) ->
                      match fe.edesc with
                      | Ident n when List.mem n !aliases -> (
                          match List.assoc_opt fname v.vfields with
                          | Some ty -> record ty
                          | None -> ())
                      | _ -> ())
                   fields
             | None -> ())
         | None -> ());
        List.iter (fun (_, fe) -> scan_expr fe) fields
    | If_expr (c, t, el) ->
        scan_expr c;
        scan_block t;
        Option.iter scan_block el
    | Match_expr (scrut, arms) ->
        scan_expr scrut;
        List.iter
          (fun (arm : match_arm) ->
             let binds_binder =
               let pat_binds (p : pattern) =
                 match p.pdesc with
                 | PEnum (_, _, bs) | PSome bs | POk bs
                 | PErr bs ->
                     List.mem binder bs
                 | _ -> false
               in
               pat_binds arm.pat
             in
             if not binds_binder then begin
               Option.iter scan_expr arm.guard;
               scan_block arm.body
             end)
          arms
    | Closure (params, _cret, body) ->
        if
          not
            (List.exists
               (fun (p : closure_param) -> p.cpname = binder)
               params)
        then scan_expr body
    | Unsafe_expr b -> scan_block b
    | Binary (_, a, b) | Index (a, b) | Nullish (a, b) ->
        scan_expr a;
        scan_expr b
    | Unary (_, a) | Field (a, _) | Cast (a, _) | Ref a
    | Ref_mut a | Borrow a | Deref a | Try a | Await a
    | Some_ctor a | Ok_ctor a | Err_ctor a | Array_repeat (a, _)
    | Go_spawn (_, a) ->
        scan_expr a
    | Array_lit es -> List.iter scan_expr es
    | Apply (f, args) ->
        scan_expr f;
        List.iter scan_expr args
    | Generic_struct_lit (_, _, fields, update) ->
        List.iter (fun (_, fe) -> scan_expr fe) fields;
        Option.iter scan_expr update
    | Generic_enum_lit (_, _, _, fields) ->
        List.iter (fun (_, fe) -> scan_expr fe) fields
    | Switch_expr (scrut, cases) ->
        scan_expr scrut;
        List.iter
          (fun (c : switch_case) -> scan_block c.sbody)
          cases
    | Opt_chain (recv, _, template) ->
        scan_expr recv;
        scan_expr template
    | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
    | Ident _ | None_ctor ->
        ()
  in
  scan_block blk;
  List.rev !found

(* The [Result] type to rewrite a [try_into] receiver
   against when only its [Ok] payload is expected
   ([s.try_into().unwrap()], [s.try_into()?]): the error
   type is the modelled default for the conversion. *)
let try_into_result_expected ctx subst env (recv : expr) payload =
  match recv.edesc with
  | Method_call (r, mname, []) when try_into_is_name mname ->
      let source =
        try_into_source_ty ctx r
          (try infer_ty ctx subst env r with _ -> None)
      in
      let err_ty =
        match try_into_plan_of source payload with
        | Ok plan -> try_into_err_ty plan
        | Error _ -> (
            match payload with
            | Ref_ty (Array_ty _) | Mut_ref_ty (Array_ty _) ->
                Struct_ty "__SlaTryFromSliceError"
            | _ when try_into_int_prim payload <> None ->
                Struct_ty "__SlaTryFromIntError"
            | _ -> Struct_ty "__SlaInfallible")
      in
      Some (Enum_ty (register_res ctx payload err_ty))
  | _ -> None

(* bob --help speed: a [&Vec<Prim>] argument against a
   [&[Prim]] parameter materialises a packed copy of the
   whole Vec at every call ([vec_slice_pair] in lowering:
   Vec primitive slots are 8-byte words, slice elements are
   packed at their own width).  Inside bob's inflate that
   copy runs per symbol ([next(&quick, ..)] /
   [symbol(&c, ..)]) and per matched byte
   ([byte(&out, ..)]), quadratic in the output length.
   Clone the callee with those parameters retyped
   [&Vec<Prim>] instead: the body reads elements through
   the Vec slot loads directly, no copy.  Semantics are
   the snapshot-free borrow the source wrote; the packed
   copy was only a representation artifact.  Conservative
   gates: plain non-variadic non-proto functions, readonly
   borrow parameters of narrow primitive slices, no
   slice/str return (a returned view would need the copy),
   and no slice-only method anywhere in the body (the
   drain rewrite falls back to the original declaration
   renamed if the clone body still fails to rewrite, so a
   missed shape costs the copy, never correctness). *)
let vec_spec_clone ctx subst env (f : func_decl) args
    : (string * param list) option =
  let narrow = function
    | Sa_types.I1 | Sa_types.I8 | Sa_types.U8 | Sa_types.I16
    | Sa_types.U16 | Sa_types.I32 | Sa_types.U32 | Sa_types.F32 ->
        true
    | _ -> false
  in
  let slice_only =
    [ "first_chunk"; "last_chunk"; "chunks"; "chunks_exact";
      "chunks_mut"; "chunks_exact_mut"; "windows"; "split_at";
      "split_at_mut"; "split_first"; "split_last"; "split";
      "rsplit"; "binary_search"; "partition_point";
      "as_chunks"; "array_chunks" ]
  in
  (* A slice parameter used as a value ([let x: Str = s],
     stored, returned, compared) is escape-shaped: the
     packed copy is retained for it, and a [&Vec] clone
     would break the conversion.  Only method receivers,
     index targets and forwarded call arguments may name
     a slice parameter in a cloneable body. *)
  let slice_params =
    List.filter_map
      (fun (p : param) ->
         match p.pty with
         | Slice_ty (Prim t) when not p.pmut && narrow t ->
             Some p.pname
         | _ -> None)
      f.params
  in
  let bad = ref false in
  let rec scan_expr e =
    match e.edesc with
    | Ident n -> if List.mem n slice_params then bad := true
    | Method_call (recv, m, margs) ->
        if List.mem m slice_only then bad := true;
        (match recv.edesc with
         | Ident n when List.mem n slice_params -> ()
         | _ -> scan_expr recv);
        List.iter scan_expr margs
    | Index (a, b) ->
        (match a.edesc with
         | Ident n when List.mem n slice_params -> ()
         | _ -> scan_expr a);
        scan_expr b
    | If_expr (c, t, el) ->
        scan_expr c; scan_block t; Option.iter scan_block el
    | Match_expr (e, arms) ->
        scan_expr e;
        List.iter
          (fun a -> Option.iter scan_expr a.guard; scan_block a.body)
          arms
    | Switch_expr (e, cases) ->
        scan_expr e;
        List.iter (fun c -> scan_block c.sbody) cases
    | Unsafe_expr b -> scan_block b
    | Binary (_, a, b) | Nullish (a, b) ->
        scan_expr a; scan_expr b
    | Unary (_, e) | Ref e | Ref_mut e | Borrow e | Deref e
    | Cast (e, _) | Try e | Await e | Some_ctor e | Ok_ctor e
    | Err_ctor e | Field (e, _) | Array_repeat (e, _)
    | Go_spawn (_, e) -> scan_expr e
    | Call (_, cargs) | Assoc_call (_, _, cargs)
    | Generic_call (_, _, cargs) ->
        List.iter
          (fun a ->
             match a.edesc with
             | Ident n when List.mem n slice_params -> ()
             | _ -> scan_expr a)
          cargs
    | Array_lit cargs -> List.iter scan_expr cargs
    | Apply (e, cargs) -> scan_expr e; List.iter scan_expr cargs
    | Struct_lit (_, fs, base) | Generic_struct_lit (_, _, fs, base) ->
        List.iter (fun (_, e) -> scan_expr e) fs;
        Option.iter scan_expr base
    | Enum_lit (_, _, fs) | Generic_enum_lit (_, _, _, fs) ->
        List.iter (fun (_, e) -> scan_expr e) fs
    | Opt_chain (e, _, step) -> scan_expr e; scan_expr step
    | Closure _ | Int_lit _ | Float_lit _ | String_lit _
    | Bool_lit _ | None_ctor -> ()
  and scan_block b =
    List.iter
      (fun s ->
         match s.sdesc with
         | Place_assign (p, _, v) | Nullish_assign (p, v) ->
             scan_expr p; scan_expr v
         | Let (_, _, e) | Let_const (_, _, e) | Expr_stmt e
         | Defer e -> scan_expr e
         | Return e -> Option.iter scan_expr e
         | Block_stmt b | Arena_block b -> scan_block b
         | While (e, b) -> scan_expr e; scan_block b
         | For (_, a, z, b) -> scan_expr a; scan_expr z; scan_block b
         | For_keys (_, e, b) -> scan_expr e; scan_block b
         | Select_stmt arms ->
             List.iter (fun a -> scan_block a.selbody) arms
         | Break | Continue | Handle_fails _ | Using_stmt _ -> ())
      b.stmts;
    Option.iter scan_expr b.tail
  in
  if
    f.is_proto || f.is_extern || f.is_variadic || f.ftparams <> []
    || List.length f.params <> List.length args
    || (match f.ret_ty with
        | Slice_ty _ | Ref_ty _ | Mut_ref_ty _ -> true
        | _ -> false)
  then None
  else begin
    scan_block f.body;
    if !bad then None
    else
      let mask = ref [] in
      let params =
        List.mapi
          (fun i ((p : param), a) ->
             match p.pty with
             | Slice_ty (Prim t)
               when not p.pmut && narrow t -> (
                 match infer_ty ctx subst env a with
                 | Some
                     (Ref_ty (Vec_ty (Prim t'))
                     | Mut_ref_ty (Vec_ty (Prim t'))
                     | Vec_ty (Prim t'))
                   when t' = t ->
                     mask := i :: !mask;
                     { p with pty = Vec_ty (Prim t); pref = true }
                 | _ -> p)
             | _ -> p)
          (List.combine f.params args)
      in
      match !mask with
      | [] -> None
      | _ ->
          let suffix =
            "__vec"
            ^ String.concat "_"
                (List.map string_of_int (List.rev !mask))
          in
          let clone_name = f.fname ^ suffix in
          (match Hashtbl.find_opt ctx.fn_sigs clone_name with
           | Some existing ->
               if existing.params = params then
                 Some (clone_name, params)
               else None
           | None ->
               let clone = { f with fname = clone_name; params } in
               Hashtbl.replace ctx.fn_sigs clone_name clone;
               Queue.add (clone_name, f, clone) ctx.vec_spec_queue;
               Some (clone_name, params))
  end

let rec rewrite_expr ctx subst env ~expected (e : expr) : expr =
  let mk edesc = { edesc; espan = e.espan } in
  (* slabob r9r: value conversion between a standalone fixed
     array and its container element struct ([__SlaArrN_T]):
     [filled]'s [push(v)] where [v : [u32; 4]] lands in a
     [Vec<__SlaArr4_u32>], and [let a: [u32; 3] = tris[0]]
     reads the element back out.  Place expressions only --
     the place is read once per field, so a call/temporary
     would re-evaluate; those stay loud downstream.  Array
     literals already convert in the [Array_lit] arm below. *)
  let arr_place =
    let rec go = function
      | Ident _ -> true
      | Field (base, _) -> go base.edesc
      | Deref base -> go base.edesc
      | Index (base, { edesc = Int_lit _; _ }) -> go base.edesc
      | _ -> false
    in
    go e.edesc
  in
  let arr_convert =
    if not arr_place then None
    else
      match expected with
      | Some (Struct_ty name) when is_arr_struct_name name -> (
          match
            ( struct_fields_of ctx name,
              try infer_ty ctx subst env e with _ -> None )
          with
          | Some fields, Some (Array_ty (elem, n))
            when n = List.length fields
                 && List.for_all
                      (fun (_, ft) ->
                         ft = elem
                         || (match (ft, elem) with
                             | Prim x, Prim y ->
                                 (is_integer_class_ty ft
                                  && is_integer_class_ty elem)
                                 || (is_float_class_ty ft
                                     && is_float_class_ty elem)
                                 || x = y
                             | _ -> false))
                      fields ->
              Some
                (mk
                   (Struct_lit
                      ( name,
                        List.mapi
                          (fun i (fname, fty) ->
                             ( fname,
                               rewrite_expr ctx subst env
                                 ~expected:(Some fty)
                                 (mk
                                    (Index
                                       ( e,
                                         mk
                                           (Int_lit
                                              ( string_of_int i,
                                                None )) ))) ))
                          fields,
                        None )))
          | _ -> None)
      | Some (Array_ty (elem, n)) -> (
          match try infer_ty ctx subst env e with _ -> None with
          | Some (Struct_ty name) when is_arr_struct_name name -> (
              match struct_fields_of ctx name with
              | Some fields
                when List.length fields = n
                     && List.for_all
                          (fun (_, ft) -> ft = elem)
                          fields ->
                  Some
                    (mk
                       (Array_lit
                          (List.map
                             (fun (fname, fty) ->
                                rewrite_expr ctx subst env
                                  ~expected:(Some fty)
                                  (mk (Field (e, fname))))
                             fields)))
              | _ -> None)
          | _ -> None)
      | _ -> None
  in
  match arr_convert with
  | Some converted -> converted
  | None -> (
  (* shardT: [&mut place[lo..hi]] (the sqrequest
     [stream.read(&mut buf[off..off+len])] shape) is the
     mutable range borrow, exactly [span_mut(lo, hi)]:
     convert before the readonly-view check below, which
     otherwise rejects the plain [__str_slice] view.  The
     base must be an indexable place; a readonly slice
     base (a [&[T]] parameter / let-bound view, not in
     [borrow_params] as mutable) stays rejected. *)
  let mut_slice_convert =
    match (expected, e.edesc) with
    | Some (Mut_ref_ty (Slice_ty elem)),
      Ref_mut { edesc = Call ("__str_slice", base :: bounds); _ }
      when (* Not rattle-gated: the injected io runtime
              (also spliced for native [try_into]) writes
              [&mut buf[lo..hi]] over mutable places. *)
           not (ty_mentions_ty_var elem)
           && (match base.edesc with
               | Ident _ | Field _ | Index _ | Deref _ -> true
               | _ -> false)
           && (match
                 try infer_ty ctx subst env base
                 with _ -> None
               with
               | Some ty ->
                   let rec indexable = function
                     | Vec_ty _ | Array_ty _ | Slice_ty _ ->
                         true
                     | Ref_ty t | Mut_ref_ty t ->
                         indexable t
                     | _ -> false
                   in
                   indexable ty
               | None -> false)
           && (match base.edesc with
               | Ident name ->
                   (match List.assoc_opt name env with
                    | Some (Slice_ty _)
                      when List.assoc_opt name
                             !(ctx.borrow_params)
                           <> Some true ->
                        false
                    | _ -> true)
               | _ -> true) -> (
        match bounds with
        | [ lo; hi ] ->
            Some (span_mut_place_expr ctx subst env e base lo hi)
        | [ lo ] ->
            let hi =
              { edesc = Method_call (base, "len", []);
                espan = e.espan }
            in
            Some (span_mut_place_expr ctx subst env e base lo hi)
        | _ -> None)
    | Some (Mut_ref_ty (Slice_ty elem)), Ref_mut base
      when not (ty_mentions_ty_var elem)
           && (match base.edesc with
               | Ident _ | Field _ | Index _ | Deref _ -> true
               | _ -> false)
           && (match
                 try infer_ty ctx subst env base
                 with _ -> None
               with
               | Some ty ->
                   let rec is_vec = function
                     | Vec_ty _ -> true
                     | Ref_ty t | Mut_ref_ty t -> is_vec t
                     | _ -> false
                   in
                   is_vec ty
               | None -> false) ->
        (* shardV: whole-place [&mut vec] against a
           [&mut [T]] expectation is the full-range mutable
           borrow, exactly [span_mut(0, len)]: without the
           conversion the argument lowered to a readonly
           packed copy of the Vec and every write through
           the parameter was lost (the sqrequest
           [raw_read(&mut buf, ..)] closure shape, whose
           [buf: &mut [u8]] parameter then reads into a
           copy).  The range form above already converts;
           this is its whole-place sibling. *)
        let lo = { edesc = Int_lit ("0", None); espan = e.espan } in
        let hi =
          { edesc = Method_call (base, "len", []);
            espan = e.espan }
        in
        Some (span_mut_place_expr ctx subst env e base lo hi)
    | _ -> None
  in
  match mut_slice_convert with
  | Some converted -> converted
  | None -> (
  (* slabob r9f: a readonly slice view ([v.span(lo, hi)], a
     let-bound [&[T]]) never satisfies a [&mut [T]]
     expectation -- the inlined [span_mut] range borrow and
     other mutable views infer [&mut [T]] and pass, so this
     only rejects the readonly-to-mutable upgrade the plain
     slice-pair lowering would otherwise perform silently. *)
  (match expected with
   | Some (Mut_ref_ty (Slice_ty elem))
     when not (ty_mentions_ty_var elem) -> (
       match
         try infer_ty ctx subst env e with _ -> None
       with
       | Some (Slice_ty _)
         when not
                (* a [&mut [T]] parameter of the enclosing
                   function binds as the plain slice in [env]
                   with its mutability in [borrow_params]
                   (bob apart forwarding [to] to [store]) *)
                (match e.edesc with
                 | Ident name ->
                     List.assoc_opt name !(ctx.borrow_params)
                     = Some true
                 | _ -> false) ->
           err e.espan
             "readonly slice view cannot be used as &mut [T] \
              in the slabob subset (span_mut is the mutable \
              range borrow; proof omitted)"
       | _ -> ())
   | _ -> ());
  (* Slabob R8-C: [dyn Fn] coercion sites.  An expected
     closure signature (call argument, struct/enum field,
     let annotation handled in [rewrite_stmt]) coerces the
     value to the (fn, env) pair; an expected pair in
     return position coerces against the enclosing
     function's [dyn Fn] return signature.  Pair/intrinsic
     calls are already coerced and pass through. *)
  let dyn_expected_sig =
    match expected with
    | Some ty -> (
        match closure_sig_of_ty ty with
        | Some sig_ -> Some sig_
        | None ->
            if ty = dyn_pair_ty then ctx.cur_dyn_ret
            else None)
    | None -> None
  in
  let already_pair =
    match e.edesc with
    | Call (name, _) ->
        String.length name > 10
        && String.sub name 0 10 = "__sla_dyn_"
    | _ -> false
  in
  (* shardA: a [match]/[if] producing a fn-pointer (or
     [dyn Fn]) value -- [match code { 0 => sha256, _ =>
     sha512 }] in return position (sqrequest
     hash_fn_of_code) -- coerces per arm/branch: the
     [Match_expr]/[If_expr] rewrites below already pass
     [expected] into every arm/branch tail, where the
     fn item / closure coerces to the pair.  Coercing the
     whole match here would reject it as a computed
     function value. *)
  let composite_producer =
    match e.edesc with
    | Match_expr _ | If_expr _ | Unsafe_expr _ -> true
    | _ -> false
  in
  match dyn_expected_sig with
  | Some sig_ when not already_pair && not composite_producer ->
      fst
        (dyn_coerce ctx subst env e.espan sig_
           ~rewrite:(rewrite_expr ctx subst env ~expected:None)
           e)
  | _ -> (
  match e.edesc with
  | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _ -> e
  | Ident name ->
      (match List.assoc_opt name env with
       | Some _ -> e
       | None ->
           if Hashtbl.mem ctx.ov_sets name then begin
             let members = Hashtbl.find ctx.ov_sets name in
             err e.espan
               (Printf.sprintf
                  "AmbiguousCall: `%s` is an overload set and a \
                   bare function reference cannot choose a \
                   member; candidates: %s; call it with \
                   arguments, or reference one member by its \
                   member symbol (e.g. `%s`)"
                  name (ov_candidate_list name members)
                  (List.hd members).fname)
           end else if Hashtbl.mem ctx.const_tys name then e
           else if
             (match Hashtbl.find_opt ctx.plain_structs name with
              | Some sd -> sd.sfields = [] && not sd.sopaque
              | None -> false)
           then
             (* slabob r8a: unit struct value ([Sep]) *)
             mk (Struct_lit (name, [], None))
           else
             (match Hashtbl.find_opt ctx.fn_sigs name with
              | Some f ->
                  (* Function value: desugar to a closure over
                     the signature so the lowering's closure
                     binding/call surface carries it. *)
                  let params =
                    List.map
                      (fun (p : param) ->
                         { cpname = p.pname; cpty = Some p.pty })
                      f.params
                  in
                  let call_args =
                    List.map
                      (fun (p : param) ->
                         { edesc = Ident p.pname; espan = e.espan })
                      f.params
                  in
                  mk
                    (Closure
                       ( params, Some f.ret_ty,
                         { edesc = Call (name, call_args);
                           espan = e.espan } ))
              | None ->
                  check_ident ctx env e name;
                  e))
  | Some_ctor v ->
      if ctx.user_option then
        err e.espan
          "Some/None constructors need the builtin Option \
           surface; this program declares its own type Option \
           in sla unit 13 (construct it with a struct literal)";
      let payload =
        match expected with
        | Some t ->
            (match opt_payload_of ctx t with
             | Some p -> p
             | None ->
                 err e.espan
                   (Printf.sprintf
                      "Some(...) used where %s was expected (an \
                       Option value was expected)"
                      (ty_name_of t)))
        | None ->
            (match infer_ty ctx subst env v with
             | Some p -> p
             | None ->
                 err e.espan
                   (Printf.sprintf
                      "cannot infer the payload type of Some(%s) \
                       in sla unit 13 (annotate the binding, e.g. \
                       let o: Option<int> = Some(v);)"
                      (match v.edesc with
                       | Call (n, _) -> n ^ "(...)"
                       | Assoc_call (t, m, _) -> t ^ "::" ^ m ^ "(...)"
                       | Method_call (_, m, _) -> "." ^ m ^ "(...)"
                       | Ident n -> n
                       | _ -> "...")))
      in
      let m = register_opt ctx payload in
      let v' = rewrite_expr ctx subst env ~expected:(Some payload) v in
      mk (Enum_lit (m, "Some", [ ("0", v') ]))
  | None_ctor ->
      if ctx.user_option then
        err e.espan
          "Some/None constructors need the builtin Option \
           surface; this program declares its own type Option \
           in sla unit 13 (construct it with a struct literal)";
      let payload =
        match expected with
        | Some t ->
            (match opt_payload_of ctx t with
             | Some p -> p
             | None ->
                 err e.espan
                   (Printf.sprintf
                      "None used where %s was expected (an Option \
                       value was expected)"
                      (ty_name_of t)))
        | None ->
            err e.espan
              "cannot infer the payload type of None in sla \
               unit 13 (annotate the binding, e.g. let n: \
               Option<int> = None;)"
      in
      let m = register_opt ctx payload in
      mk (Enum_lit (m, "None", []))
  | Ok_ctor v | Err_ctor v ->
      let is_ok = match e.edesc with Ok_ctor _ -> true | _ -> false in
      let cname = if is_ok then "Ok" else "Err" in
      if ctx.user_result then
        err e.espan
          "Ok/Err constructors need the builtin Result \
           surface; this program declares its own type Result \
           in sla unit 14 (construct it with a struct literal)";
      let (ok_ty, err_ty) =
        match expected with
        | Some t ->
            (match res_payloads_of ctx t with
             | Some pair -> pair
             | None ->
                 err e.espan
                   (Printf.sprintf
                      "%s(...) used where %s was expected (a \
                       Result value was expected)"
                      cname (ty_name_of t)))
        | None ->
            err e.espan
              (Printf.sprintf
                 "cannot infer the %s type of %s(...) in sla \
                  unit 14 (annotate the binding, e.g. \
                  let r: Result<int, int> = %s(v);)"
                 (if is_ok then "error" else "ok") cname cname)
      in
      let payload = if is_ok then ok_ty else err_ty in
      let m = register_res ctx ok_ty err_ty in
      let v' = rewrite_expr ctx subst env ~expected:(Some payload) v in
      mk (Enum_lit (m, cname, [ ("0", v') ]))
  | Call ("fstat", [ fd; buf ])
    when Sla_error.is_rattle_compat ()
         && not (Hashtbl.mem ctx.fn_sigs "fstat")
         && not (Hashtbl.mem ctx.gfns "fstat")
         && List.assoc_opt "fstat" env = None ->
      (* slabob r8c-b: bare [fstat] imported from
         [std::os::linux] (bob cli.rt path_key) over the SA
         [sa_fstat] extern; see the qualified assoc form. *)
      let buf' =
        match buf.edesc with
        | Ref_mut place | Ref place ->
            { edesc =
                Call
                  ( "__str_slice",
                    [ place;
                      { edesc = Int_lit ("0", None);
                        espan = buf.espan } ] );
              espan = buf.espan }
        | _ -> buf
      in
      mk
        (Call
           ( "__sla_fstat",
             [ rewrite_expr ctx subst env ~expected:None fd;
               rewrite_expr ctx subst env ~expected:None buf' ] ))
  | Call ("__rt2sa_str_to_string", [ arg ])
    when Sla_error.is_rattle_compat ()
         && (match
               try infer_ty ctx subst env arg with _ -> None
             with
             | Some t ->
                 let rec strip = function
                   | Ref_ty t | Mut_ref_ty t -> strip t
                   | Prim p ->
                       p <> Sa_types.Ptr && p <> Sa_types.Void
                       && p <> Sa_types.V128
                       && p <> Sa_types.Blob_handle
                       (* [char] and [u32] share [Prim U32] and
                          an unannotated binder carries no
                          char marker, so [format] would print
                          a char binder as its codepoint;
                          keep U32 loud until char-ness is
                          modelled in the type. *)
                       && p <> Sa_types.U32
                   | _ -> false
                 in
                 strip t
             | None -> false) ->
      (* shardCF: the translator rewrites [recv.to_string()]
         to [__rt2sa_str_to_string(&(recv))] whenever it
         cannot classify the receiver (a closure binder
         like [|a| a.to_string()] over [arcs.iter()], sq
         oid_string).  Where mono knows the receiver is a
         primitive, Rust [to_string] is Display, i.e. the
         same [format!("{}", recv)] the translator emits
         for a receiver it can classify as prim; the
         [&str] helper would reject the prim argument
         loudly.  String/[&str] arguments ([Prim Ptr])
         keep the helper call, as do struct/enum
         receivers (a Display [to_string] the translator
         captured stays loud, never approximated). *)
      let inner =
        match arg.edesc with
        | Ref inner | Ref_mut inner | Borrow inner -> inner
        | _ -> arg
      in
      mk
        (Call
           ( "format",
             [ { edesc = String_lit "{}"; espan = e.espan };
               rewrite_expr ctx subst env ~expected:None inner ] ))
  | Call (name, args)
    when Sla_error.is_rattle_compat ()
         && String.length name > 8
         && String.sub name 0 8 = "__rt2sa_"
         && List.exists
              (fun a ->
                 (* [to_string_lossy()] always yields the
                    modelled Cow, even where the closure
                    payload type does not infer
                    (rt_sys_readdir). *)
                 (match a.edesc with
                  | Method_call (_, "to_string_lossy", [])
                  | Ref
                      { edesc =
                          Method_call (_, "to_string_lossy", []);
                        _ }
                  | Ref_mut
                      { edesc =
                          Method_call (_, "to_string_lossy", []);
                        _ } ->
                      true
                  | _ -> false)
                 ||
                 match
                   try infer_ty ctx subst env a with _ -> None
                 with
                 | Some (Struct_ty "__SlaCowStr")
                 | Some (Ref_ty (Struct_ty "__SlaCowStr"))
                 | Some (Mut_ref_ty (Struct_ty "__SlaCowStr")) ->
                     true
                 | _ -> false)
              args ->
      (* shardAW: the translator's string helpers take
         [&str]; a [Cow<str>] argument
         ([__rt2sa_str_to_string(&(x.to_string_lossy()))],
         rt_filename_dirname) materialises through
         [into_owned] first.  The async transform does the
         same where it can classify the argument; here the
         mono types are known (closure payloads included). *)
      let args =
        List.map
          (fun a ->
             match a.edesc with
             | Method_call (_, "to_string_lossy", []) ->
                 { edesc = Method_call (a, "into_owned", []);
                   espan = a.espan }
             | Ref
                 ({ edesc = Method_call (_, "to_string_lossy", []);
                    _ } as inner)
             | Ref_mut
                 ({ edesc = Method_call (_, "to_string_lossy", []);
                    _ } as inner) ->
                 { edesc = Method_call (inner, "into_owned", []);
                   espan = a.espan }
             | _ -> (
                 match
                   try infer_ty ctx subst env a with _ -> None
                 with
                 | Some (Struct_ty "__SlaCowStr") ->
                     { edesc = Method_call (a, "into_owned", []);
                       espan = a.espan }
                 | Some (Ref_ty (Struct_ty "__SlaCowStr"))
                 | Some (Mut_ref_ty (Struct_ty "__SlaCowStr")) ->
                     let inner =
                       match a.edesc with
                       | Ref i | Ref_mut i | Borrow i -> i
                       | _ -> a
                     in
                     { edesc =
                         Method_call (inner, "into_owned", []);
                       espan = a.espan }
                 | _ -> a))
          args
      in
      rewrite_expr ctx subst env ~expected (mk (Call (name, args)))
  | Call (name, args) -> (
      (* shardT: [io::copy] from a [&[u8]] place advances
         the slice; the async rewrite cannot always
         classify the slice binding, so intercept the
         generated copy helpers here where the source
         type is known and assign the advanced slice
         back. *)
      let io_copy_slice =
        match (name, args) with
        | (("__sla_io_copy" | "__sla_io_copy_to_vec"),
           [ src; dst ])
          when Sla_error.is_rattle_compat ()
               && (match
                     try infer_ty ctx subst env src
                     with _ -> None
                   with
                   | Some (Slice_ty (Prim Sa_types.U8))
                   | Some
                       (Ref_ty (Slice_ty (Prim Sa_types.U8)))
                   | Some
                       (Mut_ref_ty
                          (Slice_ty (Prim Sa_types.U8))) ->
                       true
                   | _ -> false) ->
            let helper =
              if name = "__sla_io_copy_to_vec" then
                "__sla_io_copy_from_slice_to_vec"
              else "__sla_io_copy_from_slice"
            in
            let tmp =
              Printf.sprintf "__io_copy_%d" e.espan.start
            in
            Some
              { edesc =
                  Unsafe_expr
                    { stmts =
                        [ { sdesc =
                              Let
                                ( tmp,
                                  None,
                                  { edesc =
                                      Call
                                        (helper, [ src; dst ]);
                                    espan = e.espan } );
                            sspan = e.espan };
                          { sdesc =
                              Place_assign
                                ( src,
                                  None,
                                  { edesc =
                                      Call
                                        ( "__str_slice",
                                          [ src;
                                            { edesc =
                                                Field
                                                  ( { edesc =
                                                        Ident tmp;
                                                      espan =
                                                        e.espan },
                                                    "1" );
                                              espan = e.espan };
                                            { edesc =
                                                Method_call
                                                  ( src,
                                                    "len",
                                                    [] );
                                              espan = e.espan } ]
                                        );
                                    espan = e.espan } );
                            sspan = e.espan } ];
                      tail =
                        Some
                          { edesc =
                              Field
                                ( { edesc = Ident tmp;
                                    espan = e.espan },
                                  "0" );
                            espan = e.espan } };
                espan = e.espan }
        | _ -> None
      in
      match io_copy_slice with
      | Some synth ->
          rewrite_expr ctx subst env ~expected synth
      | None ->
      (match
         ( List.assoc_opt name !(ctx.dyn_subst),
           List.assoc_opt name !(ctx.closure_env) )
       with
       | Some ((sig_ps, _) as sig_), (Some None | None) ->
           (* Slabob R8-C: call through the (fn, env) pair
              via the per-signature invoke wrapper.  An
              ordinary closure literal binding of the same
              name shadows the [dyn Fn] binding. *)
           if List.length args <> List.length sig_ps then
             err e.espan
               (Printf.sprintf
                  "dyn Fn value '%s' expects %d arguments, \
                   got %d"
                  name (List.length sig_ps)
                  (List.length args));
           let invoke = dyn_invoke_name ctx e.espan sig_ in
           (* The invoke wrapper borrows the pair: invoking it
              must neither retain nor drop an owning copy.
              A [Box<dyn Fn>] holds the pair in its payload,
              so borrow [*name]; otherwise borrow [name]. *)
           let pair_arg =
             match List.assoc_opt name env with
             | Some (Box_ty _ | Rc_ty ((Rc | Arc), _)) ->
                 { edesc =
                     Deref
                       { edesc = Ident name; espan = e.espan };
                   espan = e.espan }
             | _ -> { edesc = Ident name; espan = e.espan }
           in
           mk
             (Call
                ( invoke,
                  { edesc = Ref pair_arg; espan = e.espan }
                  :: List.map2
                       (fun ty a ->
                          rewrite_expr ctx subst env
                            ~expected:(Some ty) a)
                       sig_ps args ))
       | _ -> (
      (* work-a 63/64: a dyn Fn binder that never entered
         [dyn_subst] (a [pop]/match/iter element binder)
         still dispatches through the invoke wrapper when
         its environment type carries the signature and no
         plain closure literal shadows it.  A let-bound
         plain fn value ([let f = pick__ov_i32]) registers
         in [closure_env] without entering [dyn_subst] and
         is NOT a pair: it calls plainly below (overload
         member symbol regression, GHA epoch72).  Genuine
         pop/match/iter binders never register there. *)
      let binder_sig =
        match
          ( List.assoc_opt name !(ctx.closure_env),
            List.assoc_opt name env )
        with
        | Some (Some _), _ -> None
        | Some None, Some (Closure_ty _) -> None
        | _ -> (
            match List.assoc_opt name env with
            | Some ty -> (
                match closure_sig_of_ty ty with
                | Some sig_ -> Some (sig_, 0)
                | None -> (
                    (* iter binder over [Vec<Box<dyn Fn>>]
                       carries [&Box<dyn Fn>]: one deref for
                       the borrow, one for the box *)
                    let rec strip n = function
                      | Ref_ty t | Mut_ref_ty t -> strip (n + 1) t
                      | t -> (n, t)
                    in
                    let (refs, inner) = strip 0 ty in
                    match boxed_dyn_sig_of_ty inner with
                    | Some sig_ -> Some (sig_, refs + 1)
                    | None -> None))
            | None -> None)
      in
      match binder_sig with
      | Some ((sig_ps, _) as sig_, derefs) ->
          if List.length args <> List.length sig_ps then
            err e.espan
              (Printf.sprintf
                 "dyn Fn value '%s' expects %d arguments, \
                  got %d"
                 name (List.length sig_ps)
                 (List.length args));
          let pair_arg =
            let rec wrap n e =
              if n <= 0 then e
              else
                wrap (n - 1) { edesc = Deref e; espan = e.espan }
            in
            wrap derefs { edesc = Ident name; espan = e.espan }
          in
          mk
            (Call
               ( dyn_invoke_name ctx e.espan sig_,
                 { edesc = Ref pair_arg; espan = e.espan }
                 :: List.map2
                      (fun ty a ->
                         rewrite_expr ctx subst env
                           ~expected:(Some ty) a)
                      sig_ps args ))
      | None -> (
      match List.assoc_opt name env with
       | Some (Closure_ty (ptys, _)) ->
           (* shardV: plain-closure arguments rewrite against
              the parameter types, like the dyn invoke path
              above; with [expected:None] a [&mut vec]
              argument to a [&mut [u8]] parameter never got
              the mutable-view conversion and writes through
              the parameter landed in a readonly packed
              copy. *)
           mk
             (Call
                (name,
                 List.mapi
                   (fun i a ->
                      let expected =
                        if i < List.length ptys then
                          Some (List.nth ptys i)
                        else None
                      in
                      rewrite_expr ctx subst env ~expected a)
                   args))
       | _ ->
           if Hashtbl.mem ctx.gfns name then begin
             let targs =
               infer_generic_targs ~expected:expected ctx subst
                 env e name args
             in
             let mangled = instantiate_fn ctx e.espan name targs in
             let f =
               match Hashtbl.find_opt ctx.fn_sigs mangled with
               | Some f -> f
               | None ->
                   err e.espan
                     "internal: generic instantiation missing"
             in
             let args' =
               List.map2
                 (fun (p : param) a ->
                    rewrite_expr ctx subst env ~expected:(Some (param_expected_ty p))
                      (coerce_deref_param ctx subst env p a))
                 f.params args
             in
             mk (Call (mangled, args'))
           end else if Hashtbl.mem ctx.ov_sets name then begin
             let f = resolve_overload ctx subst env e.espan name args in
             let nfixed = List.length f.params in
             let args' =
               List.mapi
                 (fun i a ->
                    let expected =
                      if i < nfixed then
                        Some (param_expected_ty (List.nth f.params i))
                      else None
                    in
                    rewrite_expr ctx subst env ~expected
                      (if i < nfixed then
                         coerce_deref_param ctx subst env
                           (List.nth f.params i) a
                       else a))
                 args
             in
             mk (Call (f.fname, args'))
           end else
             (match Hashtbl.find_opt ctx.fn_sigs name with
              | Some f
                when (f.is_variadic
                      && List.length args >= List.length f.params)
                     || List.length f.params = List.length args ->
                  let nfixed = List.length f.params in
                  let (call_name, call_params) =
                    match vec_spec_clone ctx subst env f args with
                    | Some (clone_name, params) -> (clone_name, params)
                    | None -> (name, f.params)
                  in
                  let args' =
                    List.mapi
                      (fun i a ->
                         let expected =
                           if i < nfixed then
                             Some
                               (param_expected_ty
                                  (List.nth call_params i))
                           else None
                         in
                         rewrite_expr ctx subst env ~expected
                           (if i < nfixed then
                              coerce_deref_param ctx subst env
                                (List.nth call_params i) a
                            else a))
                      args
                  in
                  mk (Call (call_name, args'))
              | _ ->
                  mk
                    (Call
                       (name,
                        List.map
                          (rewrite_expr ctx subst env ~expected:None)
                          args)))))))
  | Generic_call (("None" | "Some" | "Ok" | "Err") as name, [ t ], args) ->
      (* shardAW: ctor turbofish kept through the async
         transform; the payload type comes from the
         turbofish, the other Result side from the expected
         type (i64 default, matching the async
         classification). *)
      let elem =
        container_elem_ty ctx (resolve_ty ctx subst e.espan t)
      in
      (match (name, args) with
       | "None", [] ->
           let m = register_opt ctx elem in
           mk (Enum_lit (m, "None", []))
       | "Some", [ v ] ->
           let m = register_opt ctx elem in
           let v' =
             rewrite_expr ctx subst env ~expected:(Some elem) v
           in
           mk (Enum_lit (m, "Some", [ ("0", v') ]))
       | ("Ok" | "Err"), [ v ] ->
           let (ok_ty, err_ty) =
             match expected with
             | Some ty -> (
                 match res_payloads_of ctx ty with
                 | Some pair -> pair
                 | None ->
                     if name = "Ok" then (elem, Prim Sa_types.I64)
                     else (Prim Sa_types.I64, elem))
             | None ->
                 if name = "Ok" then (elem, Prim Sa_types.I64)
                 else (Prim Sa_types.I64, elem)
           in
           let m = register_res ctx ok_ty err_ty in
           let payload = if name = "Ok" then ok_ty else err_ty in
           let v' =
             rewrite_expr ctx subst env ~expected:(Some payload) v
           in
           mk (Enum_lit (m, name, [ ("0", v') ]))
       | _ ->
           err e.espan
             (Printf.sprintf
                "%s turbofish constructor argument count in \
                 the slabob subset"
                name))
  | Generic_call (name, targs, args) ->
      if not (Hashtbl.mem ctx.gfns name) then
        err e.espan
          (Printf.sprintf
             "'%s' is not a generic function in sla unit 13 \
              (explicit type arguments need a generic fn \
              declaration)"
             name);
      let targs' = List.map (resolve_ty ctx subst e.espan) targs in
      let mangled = instantiate_fn ctx e.espan name targs' in
      let f =
        match Hashtbl.find_opt ctx.fn_sigs mangled with
        | Some f -> f
        | None ->
            err e.espan "internal: generic instantiation missing"
      in
      if List.length f.params <> List.length args then
        err e.espan
          (Printf.sprintf "function '%s' expects %d arguments, got %d"
             name (List.length f.params) (List.length args));
      let args' =
        List.map2
          (fun (p : param) a ->
             rewrite_expr ctx subst env ~expected:(Some (param_expected_ty p))
                      (coerce_deref_param ctx subst env p a))
          f.params args
      in
      mk (Call (mangled, args'))
  | Generic_struct_lit (name, targs, fields, update) ->
      if Hashtbl.mem ctx.opaque_structs name then
        err e.espan
          (Printf.sprintf
             "opaque struct '%s' cannot be constructed \
              (face8: its layout is external; obtain a *%s / \
              ptr handle from the FFI surface)"
             name name);
      let targs' = List.map (resolve_ty ctx subst e.espan) targs in
      let mangled = instantiate_struct ctx e.espan name targs' in
      let decl_fields =
        match struct_fields_of ctx mangled with
        | Some f -> f
        | None -> []
      in
      let fields' =
        List.map
          (fun (fname, v) ->
             let expected = List.assoc_opt fname decl_fields in
             (fname, rewrite_expr ctx subst env ~expected v))
          fields
      in
      let update' =
        Option.map
          (rewrite_expr ctx subst env
             ~expected:(Some (Struct_ty mangled)))
          update
      in
      mk (Struct_lit (mangled, fields', update'))
  | Struct_lit (name, fields, update) ->
      if Hashtbl.mem ctx.opaque_structs name then
        err e.espan
          (Printf.sprintf
             "opaque struct '%s' cannot be constructed \
              (face8: its layout is external; obtain a *%s / \
              ptr handle from the FFI surface)"
             name name);
      let name =
        if Hashtbl.mem ctx.gstructs name then
          match
            (* slabob r7 merge GHA fix: generic struct-literal
               type-argument inference is rattle-only; plain
               SLA keeps the loud needs-type-arguments
               rejection (unit13) *)
            if Sla_error.is_rattle_compat () then
              infer_generic_struct_args ctx subst env e.espan
                name fields expected
            else None
          with
          | Some targs -> instantiate_struct ctx e.espan name targs
          | None ->
              err e.espan
                (Printf.sprintf
                   "generic struct '%s' needs type arguments in \
                    sla unit 13 (write %s<T> { ... })"
                   name name)
        else name
      in
      let decl_fields =
        match struct_fields_of ctx name with
        | Some f -> f
        | None -> []
      in
      let fields' =
        List.map
          (fun (fname, v) ->
             let expected = List.assoc_opt fname decl_fields in
             (fname, rewrite_expr ctx subst env ~expected v))
          fields
      in
      let update' =
        Option.map
          (rewrite_expr ctx subst env ~expected:(Some (Struct_ty name)))
          update
      in
      mk (Struct_lit (name, fields', update'))
  | Enum_lit (name, vname, fields) ->
      (* A plain [E::A(v)] literal of a generic enum resolves
         against the expected type when it names an
         instantiation of [E]; without one it is loud (write
         [E<T>::A(v)] or annotate). *)
      let name =
        if Hashtbl.mem ctx.genums name then
          match expected with
          | Some (Enum_ty m)
            when (match Hashtbl.find_opt ctx.inst_info m with
                  | Some (tname, _) -> tname = name
                  | None -> false) ->
              m
          | _ ->
              err e.espan
                (Printf.sprintf
                   "generic enum '%s' literal needs type \
                    arguments in sla unit 21 S4d (write \
                    %s<T>::%s(...) or annotate the binding \
                    with %s<T>)"
                   name name vname name)
        else name
      in
      let vfields =
        match enum_variants_of ctx name with
        | Some variants ->
            (match
               List.find_opt
                 (fun (v : enum_variant) -> v.vname = vname)
                 variants
             with
             | Some v -> v.vfields
             | None -> [])
        | None -> []
      in
      let fields' =
        List.map
          (fun (fname, v) ->
             let expected = List.assoc_opt fname vfields in
             (fname, rewrite_expr ctx subst env ~expected v))
          fields
      in
      mk (Enum_lit (name, vname, fields'))
  | Generic_enum_lit (name, targs, vname, fields) ->
      let targs' = List.map (resolve_ty ctx subst e.espan) targs in
      let mangled = instantiate_enum ctx e.espan name targs' in
      let vfields =
        match enum_variants_of ctx mangled with
        | Some variants ->
            (match
               List.find_opt
                 (fun (v : enum_variant) -> v.vname = vname)
                 variants
             with
             | Some v -> v.vfields
             | None -> [])
        | None -> []
      in
      let fields' =
        List.map
          (fun (fname, v) ->
             let expected = List.assoc_opt fname vfields in
             (fname, rewrite_expr ctx subst env ~expected v))
          fields
      in
      mk (Enum_lit (mangled, vname, fields'))
  | Method_call (recv, mname, args) -> (
      (* shardT: std::io Read/Write surface on the
         non-struct carriers.  [Vec<u8>] is a Write,
         [&[u8]] is a Read that advances the slice place,
         [String] takes fmt::Write [write_str] (and
         [write_all] when a generic writer instantiates
         as String), and the generic io adapters
         ([Take]/[Chain]/[BufReader] instantiations)
         chain/take through the runtime constructors --
         their impls cannot carry self-nesting
         [take]/[chain] methods, which monomorphise
         without bound.  A user method of the same name
         on a struct receiver is untouched: only the
         carrier types above intercept. *)
      let io_synth =
        if not (Sla_error.is_rattle_compat ()) then None
        else
          let rty =
            try infer_ty ctx subst env recv with _ -> None
          in
          let rec strip_ref = function
            | Ref_ty t | Mut_ref_ty t -> strip_ref t
            | t -> t
          in
          let place =
            match recv.edesc with
            | Ref_mut inner | Ref inner | Borrow inner ->
                inner
            | _ -> recv
          in
          let call helper cargs =
            { edesc = Call (helper, cargs); espan = e.espan }
          in
          let ref_mut x =
            { edesc = Ref_mut x; espan = e.espan }
          in
          match (rty, mname, args) with
          | Some ty, _, _
            when (match strip_ref ty with
                  | Struct_ty name ->
                      String.length name > 8
                      && String.sub name 0 8 = "__BtDyn_"
                      && Hashtbl.mem ctx.fn_sigs
                           ("__bt_dyn_"
                            ^ String.sub name 8
                                (String.length name - 8)
                            ^ "_" ^ mname ^ "_dispatch")
                  | _ -> false) ->
              (* shardT: a trait method on a [dyn Trait]
                 value reached through generic
                 instantiation ([R = &mut dyn Read]): the
                 async rewrite could not see the receiver
                 type, so dispatch here over the fat
                 pointer fields. *)
              let trait =
                match strip_ref ty with
                | Struct_ty name ->
                    String.sub name 8
                      (String.length name - 8)
                | _ -> ""
              in
              let place =
                match ty with
                | Ref_ty _ | Mut_ref_ty _ ->
                    { edesc = Deref place; espan = e.espan }
                | _ -> place
              in
              Some
                (call
                   ("__bt_dyn_" ^ trait ^ "_" ^ mname
                    ^ "_dispatch")
                   ({ edesc = Field (place, "tag");
                      espan = e.espan }
                    :: { edesc = Field (place, "data");
                         espan = e.espan }
                    :: args))
          | Some ty, "write_vectored", [ parts ]
            when strip_ref ty
                 = Vec_ty (Prim Sa_types.U8) ->
              Some
                (call "__sla_io_write_vectored_to_vec"
                   [ ref_mut place; parts ])
          | Some ty, ("write_vectored" | "read_vectored"),
            [ parts ]
            when (match strip_ref ty with
                  | Struct_ty name ->
                      String.length name >= 7
                      && (String.sub name 0 7 = "__SlaIo"
                          || name = "__SlaNetTcpStream")
                  | _ -> false) ->
              Some
                (call
                   ("__sla_io_" ^ mname)
                   [ { edesc =
                         Method_call (place, "clone", []);
                       espan = e.espan };
                     parts ])
          | Some ty, ("write" | "write_all"), [ buf ]
            when strip_ref ty
                 = Vec_ty (Prim Sa_types.U8) ->
              Some
                (call
                   (if mname = "write" then
                      "__sla_io_vec_write"
                    else "__sla_io_vec_write_all")
                   [ ref_mut place; buf ])
          | Some ty, "flush", []
            when strip_ref ty
                 = Vec_ty (Prim Sa_types.U8) ->
              Some
                (call "__sla_io_vec_flush" [ ref_mut place ])
          | Some ty, "by_ref", []
            when strip_ref ty
                 = Vec_ty (Prim Sa_types.U8) ->
              Some place
          | Some ty, "write_str", [ arg ]
            when strip_ref ty = Prim Sa_types.Ptr ->
              Some
                (call "__sla_io_string_write_str"
                   [ ref_mut place; arg ])
          | Some ty, "write_all", [ buf ]
            when strip_ref ty = Prim Sa_types.Ptr ->
              Some
                (call "__sla_io_string_write_all"
                   [ ref_mut place; buf ])
          | Some ty,
            ( "read" | "read_exact" | "read_to_end"
            | "read_to_string" | "read_line" ),
            [ buf ]
            when strip_ref ty
                 = Slice_ty (Prim Sa_types.U8) ->
              (* Assign the advanced slice back to the
                 receiver place; a non-place receiver
                 (temporary slice) just drops it. *)
              let tmp =
                Printf.sprintf "__io_slice_%d" e.espan.start
              in
              let helper = "__sla_io_slice_" ^ mname in
              Some
                { edesc =
                    Unsafe_expr
                      { stmts =
                          [ { sdesc =
                                Let
                                  ( tmp,
                                    None,
                                    call helper
                                      [ place; buf ] );
                              sspan = e.espan };
                            { sdesc =
                                Place_assign
                                  ( place,
                                    None,
                                    { edesc =
                                        Call
                                          ( "__str_slice",
                                            [ place;
                                              { edesc =
                                                  Field
                                                    ( { edesc =
                                                          Ident
                                                            tmp;
                                                        espan =
                                                          e.espan
                                                      },
                                                      "1" );
                                                espan =
                                                  e.espan };
                                              { edesc =
                                                  Method_call
                                                    ( place,
                                                      "len",
                                                      [] );
                                                espan =
                                                  e.espan } ]
                                          );
                                      espan = e.espan } );
                              sspan = e.espan } ];
                        tail =
                          Some
                            { edesc =
                                Field
                                  ( { edesc = Ident tmp;
                                      espan = e.espan },
                                    "0" );
                              espan = e.espan } };
                  espan = e.espan }
          | Some ty, ("lines" | "bytes"), []
            when strip_ref ty
                 = Slice_ty (Prim Sa_types.U8) ->
              Some
                (call
                   ("__sla_io_" ^ mname)
                   [ call "__sla_io_cursor_new_slice"
                       [ place ] ])
          | Some ty, "take", [ limit ]
            when strip_ref ty
                 = Slice_ty (Prim Sa_types.U8) ->
              Some
                (call "__sla_io_take"
                   [ call "__sla_io_cursor_new_slice"
                       [ place ];
                     limit ])
          | Some ty, "chain", [ other ]
            when strip_ref ty
                 = Slice_ty (Prim Sa_types.U8) ->
              Some
                (call "__sla_io_chain"
                   [ call "__sla_io_cursor_new_slice"
                       [ place ];
                     other ])
          | Some ty, "by_ref", []
            when strip_ref ty
                 = Slice_ty (Prim Sa_types.U8) ->
              Some place
          | Some ty, "to_vec", []
            when (match strip_ref ty with
                  | Slice_ty (Prim Sa_types.U8)
                  | Array_ty (Prim Sa_types.U8, _)
                  | Prim Sa_types.Ptr ->
                      true
                  | _ -> false) ->
              Some
                (call "__sla_io_slice_to_vec" [ place ])
          | Some ty, ("write" | "write_all"), [ buf ]
            when strip_ref ty
                 = Struct_ty "__SlaIoBufWriter__vec_u8" ->
              Some
                (call
                   ("__sla_io_bw_vec_" ^ mname)
                   [ ref_mut
                       { edesc = Field (place, "inner");
                         espan = e.espan };
                     { edesc =
                           Method_call
                             ( { edesc =
                                   Field (place, "state");
                                 espan = e.espan },
                               "clone",
                               [] );
                       espan = e.espan };
                     buf ])
          | Some ty, ("flush" | "into_inner"), []
            when strip_ref ty
                 = Struct_ty "__SlaIoBufWriter__vec_u8" ->
              Some
                (call
                   ("__sla_io_bw_vec_" ^ mname)
                   [ ref_mut
                       { edesc = Field (place, "inner");
                         espan = e.espan };
                     { edesc =
                           Method_call
                             ( { edesc =
                                   Field (place, "state");
                                 espan = e.espan },
                               "clone",
                               [] );
                       espan = e.espan } ])
          | Some ty, "take", [ limit ]
            when (match strip_ref ty with
                  | Struct_ty name ->
                      let pre = "__SlaIoTake" in
                      String.length name
                      > String.length pre
                      && String.sub name 0
                           (String.length pre)
                         = pre
                  | _ -> false) ->
              Some (call "__sla_io_take" [ place; limit ])
          | Some ty, "chain", [ other ]
            when (match strip_ref ty with
                  | Struct_ty name ->
                      List.exists
                        (fun pre ->
                           String.length name
                           > String.length pre
                           && String.sub name 0
                                (String.length pre)
                              = pre)
                        [ "__SlaIoTake"; "__SlaIoChain";
                          "__SlaIoBufReader" ]
                  | _ -> false) ->
              Some (call "__sla_io_chain" [ place; other ])
          | Some ty, "take", [ limit ]
            when (match strip_ref ty with
                  | Struct_ty name ->
                      let pre = "__SlaIoChain" in
                      String.length name
                      > String.length pre
                      && String.sub name 0
                           (String.length pre)
                         = pre
                  | _ -> false) ->
              Some (call "__sla_io_take" [ place; limit ])
          | _ -> None
      in
      match io_synth with
      | Some synth ->
          rewrite_expr ctx subst env ~expected synth
      | None ->
          rewrite_method_call ?expected ctx subst env e recv
            mname args)
  | Assoc_call (tname, mname, args) -> (
      (* slabob P0-E qualified trait call [Trait::m(recv, ...)]
         / [super::Trait::m(recv, ...)]: dispatch on the
         receiver argument, builtin template or struct
         method.  [Self::m] resolves through the receiver
         binding's type. *)
      let segments = String.split_on_char ':' tname in
      let segments =
        List.filter (fun x -> x <> "") segments
      in
      let qualified =
        match segments with
        | [ "super"; trait ] -> Some (trait, true)
        | [ _; trait ]
          when not (Hashtbl.mem ctx.plain_structs trait)
               && not (Hashtbl.mem ctx.plain_enums trait)
               && not (Hashtbl.mem ctx.gstructs trait) ->
            Some (trait, false)
        | [ trait ]
          when List.exists
                 (fun (_, t, m, _) -> m = mname && t = trait)
                 ctx.bt_templates ->
            Some (trait, true)
        | _ -> None
      in
      (* slabob r9j: builtin container turbofish
         ([Vec::<u8>::new()], bob render.rt:5394): the
         encoded qualifier rides to lowering, which reads
         the element type off it; the constructor argument
         rewrites against that element type. *)
      match builtin_assoc_ty ctx subst e.espan tname with
      | Some (_, ty) ->
          let elem =
            match ty with
            | Vec_ty t | Box_ty t | Refcell_ty t | Rc_ty (_, t) ->
                Some t
            | _ -> None
          in
          let args' =
            match (mname, args) with
            | "new", [ v ] when elem <> None ->
                [ rewrite_expr ctx subst env ~expected:elem v ]
            | "with_capacity", [ v ] ->
                [ rewrite_expr ctx subst env
                    ~expected:(Some (Prim Sa_types.U64)) v ]
            | "from", [ v ]
              when Sla_error.is_rattle_compat () -> (
                (* shardN: [VecDeque::from([9])] under an
                   expected [VecDeque<i64>] (append argument):
                   the array literal elements adopt the
                   expected element width. *)
                match expected with
                | Some (Vec_ty elem') ->
                    let exp =
                      match v.edesc with
                      | Array_lit elems ->
                          Some
                            (Array_ty
                               (elem', List.length elems))
                      | _ -> Some (Vec_ty elem')
                    in
                    [ rewrite_expr ctx subst env ~expected:exp v ]
                | _ ->
                    [ rewrite_expr ctx subst env
                        ~expected:None v ])
            | _ ->
                List.map
                  (rewrite_expr ctx subst env ~expected:None)
                  args
          in
          mk (Assoc_call (tname, mname, args'))
      | None -> (
      (* gapfix-a: inline-[mod] path call
         ([crate::inner::v()] / [inner::v()] / nested
         [crate::a::b::v()]): the parser mangles inline
         module declarations to [inner__v] / [a__b__v], so a
         qualified path whose joined name is a declared
         plain/generic function is that function.  Rattle
         only; [std]/[core]/[alloc] heads keep their
         modelled-std meaning, and [super::] is not resolved
         here (mono does not know the caller's module). *)
      let mod_fn =
        if not (Sla_error.is_rattle_compat ()) then None
        else
          let segs =
            match segments with
            | ("crate" | "self") :: rest -> rest
            | s -> s
          in
          match segs with
          | [] | ("std" | "core" | "alloc" | "super") :: _ ->
              None
          | _ ->
              let cand =
                String.concat "__" (segs @ [ mname ])
              in
              if
                Hashtbl.mem ctx.fn_sigs cand
                || Hashtbl.mem ctx.gfns cand
                || Hashtbl.mem ctx.ov_sets cand
              then Some cand
              else None
      in
      match (tname, mname, args) with
      | ( ( "std::collections::HashMap"
          | "collections::HashMap" ),
          ("new" | "default"),
          [] )
        when Sla_error.is_rattle_compat () ->
          (* shardAA: qualified collection constructor
             ([std::collections::HashMap::new] as an
             [or_insert_with] fn item, ococrt media_limit
             set_session). *)
          mk (Assoc_call ("HashMap", "new", []))
      | ( ( "std::collections::BTreeMap"
          | "collections::BTreeMap" ),
          ("new" | "default"),
          [] )
        when Sla_error.is_rattle_compat () ->
          mk (Assoc_call ("BTreeMap", "new", []))
      | ( ( "std::collections::HashSet"
          | "collections::HashSet" ),
          ("new" | "default"),
          [] )
        when Sla_error.is_rattle_compat () ->
          mk (Assoc_call ("HashSet", "new", []))
      | ( ( "std::collections::BTreeSet"
          | "collections::BTreeSet" ),
          ("new" | "default"),
          [] )
        when Sla_error.is_rattle_compat () ->
          mk (Assoc_call ("BTreeSet", "new", []))
      | ( ("Cell" | "RefCell" | "Box" | "Rc" | "Arc"
          | "std::rc::Rc" | "std::sync::Arc" | "sync::Arc"
          | "rc::Rc" | "alloc::sync::Arc" | "alloc::rc::Rc"
          | "alloc::boxed::Box" | "std::boxed::Box"),
          "new",
          [ v ] ) ->
          (* shardY + shardAA: qualified spellings
             normalise to the bare builtin, like the async
             transform. *)
          let tname =
            match tname with
            | "std::rc::Rc" | "rc::Rc" | "alloc::rc::Rc" ->
                "Rc"
            | "std::sync::Arc" | "sync::Arc"
            | "alloc::sync::Arc" ->
                "Arc"
            | "alloc::boxed::Box" | "std::boxed::Box" ->
                "Box"
            | t -> t
          in
          let elem_expected =
            match expected with
            | Some (Refcell_ty t | Box_ty t | Rc_ty (_, t)) ->
                (* shardAA: storage type [Rc<__SlaDynFn>]
                   has lost the signature; the enclosing
                   dyn return signature supplies it for
                   the closure/fn-item argument (ococrt
                   media_limit Matcher). *)
                if t = dyn_pair_ty then
                  match ctx.cur_dyn_ret with
                  | Some (ps, r) -> Some (Closure_ty (ps, r))
                  | None -> Some t
                else Some t
            | Some (Generic_ty (_, [ t ])) -> Some t
            | _ -> (
                (* slabob r8c GHA fix round 3: an unannotated
                   heterogeneous tuple payload converts to
                   its generated tuple struct (the Array_lit
                   rewrite keys off the expected numeric
                   struct), matching the async transform's
                   Box/Rc tuple handling for programs that
                   skip it. *)
                match v.edesc with
                | Array_lit _ -> (
                    match
                      try infer_ty ctx subst env v
                      with _ -> None
                    with
                    | Some (Struct_ty _) as t -> t
                    | _ -> None)
                | _ -> None)
          in
          (* shardY: [Arc::new(closure)] / [Rc::new(closure)]
             reaching mono without the async transform
             stores the [Box<dyn Fn(..)>] pair, matching
             the async classification.  Epoch123 merge
             with shardAE/AA: when the expected element
             is already the closure signature (an
             [Arc<dyn Fn(..)>] holder annotation/return,
             or the storage form plus [cur_dyn_ret]), the
             payload is the pair itself
             ([Rc<__SlaDynFn>]), not a boxed pair --
             wrapping again made [Arc<Box<dyn Fn>>] and
             dyn_coerce rejected the inner [Box::new] as
             a computed function value (ococrt
             media_limit [lit] returning Matcher).  An
             already-boxed payload (async transform ran
             first) unwraps to the pair the same way.
             The Box wrap remains only for the
             unannotated form, whose inferred element is
             [Box<dyn Fn(..)>]. *)
          let closure_elem =
            match tname with
            | "Rc" | "Arc" -> (
                match
                  try infer_ty ctx subst env v with _ -> None
                with
                | Some (Closure_ty _ as t) -> Some t
                | _ -> (
                    match elem_expected with
                    | Some (Closure_ty _ as t) -> Some t
                    | _ -> None))
            | _ -> None
          in
          (match closure_elem with
           | Some elem
             when (match elem_expected with
                   | Some (Closure_ty _) -> true
                   | _ -> false) ->
               let payload =
                 match v.edesc with
                 | Assoc_call ("Box", "new", [ inner ]) ->
                     inner
                 | _ -> v
               in
               mk
                 (Assoc_call
                    ( tname, mname,
                      [ rewrite_expr ctx subst env
                          ~expected:(Some elem) payload ] ))
           | Some elem ->
               mk
                 (Assoc_call
                    ( tname, mname,
                      [ rewrite_expr ctx subst env
                          ~expected:(Some (Box_ty elem))
                          { edesc =
                              Assoc_call ("Box", "new", [ v ]);
                            espan = v.espan } ] ))
           | None ->
               mk
                 (Assoc_call
                    ( tname, mname,
                      [ rewrite_expr ctx subst env
                          ~expected:elem_expected v ] )))
      | ("core::panicking" | "panicking"), "abort_at", _ ->
          (* slabob r8a: [core::panicking::abort_at(msg, _)]
             prints the message and panics 101 *)
          mk
            (Call
               ( "__sla_abort_at",
                 List.map
                   (rewrite_expr ctx subst env ~expected:None)
                   args ))
      | ("std::thread" | "thread"), "available_parallelism", _ ->
          mk (Call ("__sla_available_parallelism", []))
      | ("std::time::Instant" | "time::Instant" | "Instant"), "now", _ ->
          mk (Call ("__sla_instant_now", []))
      | ( ("std::time::SystemTime" | "time::SystemTime"
          | "SystemTime"),
          "now",
          _ ) ->
          (* shardP: covers programs that reach mono with
             the qualified form intact (Sla_async normally
             rewrites it first). *)
          mk (Call ("__sla_system_time_now", []))
      | ( ("std::time::SystemTime" | "time::SystemTime"
          | "SystemTime"),
          "default",
          [] )
      | ("std::time" | "time"), "UNIX_EPOCH", [] ->
          mk
            (Struct_lit
               ( "__SlaSystemTime",
                 [ ( "ns",
                     { edesc = Int_lit ("0", None);
                       espan = e.espan } ) ],
                 None ))
      | ( ("std::time::Duration" | "time::Duration" | "Duration"),
          ("ZERO" | "default"),
          [] ) ->
          mk
            (Struct_lit
               ( "__SlaDuration",
                 [ ( "ns",
                     { edesc = Int_lit ("0", None);
                       espan = e.espan } ) ],
                 None ))
      | ( ("std::time::Duration" | "time::Duration" | "Duration"),
          "MAX",
          [] ) ->
          mk
            (Struct_lit
               ( "__SlaDuration",
                 [ ( "ns",
                     { edesc =
                         Int_lit
                           ( "18446744073709551615",
                             Some Sa_types.U64 );
                       espan = e.espan } ) ],
                 None ))
      | ( ("std::time::Duration" | "time::Duration" | "Duration"),
          ("from_millis" | "from_secs" | "from_micros"
          | "from_nanos" | "from_secs_f64" | "from_secs_f32"
          | "new"),
          _ ) ->
          mk
            (Assoc_call
               ( "__SlaDuration", mname,
                 List.map
                   (rewrite_expr ctx subst env ~expected:None)
                   args ))
      | ("std::thread" | "thread"), "sleep", _ ->
          mk
            (Call
               ( "__sla_thread_sleep",
                 List.map
                   (rewrite_expr ctx subst env ~expected:None)
                   args ))
      | ("std::thread" | "thread"), "yield_now", []
        when Sla_error.is_rattle_compat () ->
          mk (Call ("__sla_thread_yield_now", []))
      | ("std::process" | "process"), "exit", _
        when Sla_error.is_rattle_compat () ->
          mk
            (Call
               ( "__sla_process_exit",
                 List.map
                   (rewrite_expr ctx subst env ~expected:None)
                   args ))
      | ("std::process" | "process"), ("id" | "abort" as member), []
        when Sla_error.is_rattle_compat () ->
          (* shardR: covers programs that reach mono with
             the qualified form intact (Sla_async normally
             rewrites it first). *)
          mk (Call ("__sla_process_" ^ member, []))
      | ( ( "std::process::Stdio" | "process::Stdio" | "Stdio" ),
          (("piped" | "null" | "inherit") as member),
          [] )
        when Sla_error.is_rattle_compat ()
             && not (Hashtbl.mem ctx.plain_structs "Stdio")
             && not (Hashtbl.mem ctx.plain_enums "Stdio") ->
          mk
            (Call
               ( "__sla_proc_stdio_kind",
                 [ { edesc =
                       Int_lit
                         ( (match member with
                            | "piped" -> "1"
                            | "null" -> "2"
                            | _ -> "0"),
                           None );
                     espan = e.espan } ] ))
      | ( ( "std::process::ExitCode" | "process::ExitCode"
          | "ExitCode" ),
          (("SUCCESS" | "FAILURE") as member),
          [] )
        when Sla_error.is_rattle_compat ()
             && not (Hashtbl.mem ctx.plain_structs "ExitCode")
             && not (Hashtbl.mem ctx.plain_enums "ExitCode") ->
          mk
            (Struct_lit
               ( "__SlaProcExitCode",
                 [ ( "code",
                     { edesc =
                         Int_lit
                           ( (if member = "SUCCESS" then "0"
                              else "1"),
                             None );
                       espan = e.espan } ) ],
                 None ))
      | ("std::env" | "env"), "args", []
        when Sla_error.is_rattle_compat () ->
          (* slabob r8c-b: [std::env::args()] materialises the
             whole argv as a [Vec<String>] through the
             generated runtime helper over [sys_argc]/
             [sys_argv] (bob's only use collects it into a
             [Vec<String>], cli.rt run).  Non-UTF-8 arguments
             become empty strings there. *)
          Sla_error.warn e.espan
            "std::env::args is materialised as a Vec<String> \
             in the slabob subset (non-UTF-8 arguments \
             become empty strings)";
          mk (Call ("__sla_env_args", []))
      | ("std::env" | "env"), ("var" | "var_os" as member), [ key ]
        when Sla_error.is_rattle_compat () ->
          (* shardE: std::env lookup over the generated io
             runtime (see Sla_async [rw_assoc], which
             normally rewrites it first; this arm covers
             programs that reach mono with the qualified
             form intact). *)
          mk
            (Call
               ( "__sla_env_" ^ member,
                 [ rewrite_expr ctx subst env ~expected:None key ] ))
      | ( ("std::env" | "env"),
          ("current_exe" | "current_dir" | "temp_dir" | "home_dir"
           as member),
          [] )
        when Sla_error.is_rattle_compat () ->
          if member = "home_dir" then
            Sla_error.warn e.espan
              "std::env::home_dir reads $HOME only in the \
               slabob subset (no getpwuid fallback; unset \
               HOME is None)";
          mk (Call ("__sla_env_" ^ member, []))
      | ("std::env::consts" | "env::consts"), member, []
        when Sla_error.is_rattle_compat () -> (
          (* shardE: hosted-target consts (linux/x86_64);
             an unknown const stays loud. *)
          match member with
          | "OS" -> mk (String_lit "linux")
          | "FAMILY" -> mk (String_lit "unix")
          | "ARCH" -> mk (String_lit "x86_64")
          | "EXE_SUFFIX" | "EXE_EXTENSION" -> mk (String_lit "")
          | "DLL_PREFIX" -> mk (String_lit "lib")
          | "DLL_SUFFIX" -> mk (String_lit ".so")
          | "DLL_EXTENSION" -> mk (String_lit "so")
          | _ ->
              err e.espan
                (Printf.sprintf
                   "std::env::consts::%s is not modelled in \
                    the slabob subset"
                   member))
      | ("std::env::VarError" | "env::VarError"), "NotPresent", []
        when Sla_error.is_rattle_compat () ->
          mk (Enum_lit ("__SlaVarError", "NotPresent", []))
      | ("std::env::VarError" | "env::VarError"), "NotUnicode", [ a ]
        when Sla_error.is_rattle_compat () ->
          mk
            (Enum_lit
               ( "__SlaVarError",
                 "NotUnicode",
                 [ ( "0",
                     rewrite_expr ctx subst env ~expected:None a )
                 ] ))
      | ( ( "std::path::PathBuf" | "path::PathBuf" | "PathBuf"
          | "std::ffi::OsString" | "ffi::OsString" | "OsString" ),
          "from",
          [ a ] )
        when Sla_error.is_rattle_compat () ->
          mk
            (Call
               ( (match tname with
                  | "std::path::PathBuf" | "path::PathBuf"
                  | "PathBuf" ->
                      "__sla_path_buf_from"
                  | _ -> "__sla_os_string_from"),
                 [ rewrite_expr ctx subst env ~expected:None a ] ))
      | ( ( "std::path::PathBuf" | "path::PathBuf" | "PathBuf"
          | "std::ffi::OsString" | "ffi::OsString" | "OsString" ),
          "new",
          [] )
        when Sla_error.is_rattle_compat () ->
          mk
            (Call
               ( (match tname with
                  | "std::path::PathBuf" | "path::PathBuf"
                  | "PathBuf" ->
                      "__sla_path_buf_from"
                  | _ -> "__sla_os_string_from"),
                 [ { edesc = String_lit ""; espan = e.espan } ] ))
      | ( ("std::ffi::CString" | "ffi::CString" | "CString"),
          member,
          args )
        when Sla_error.is_rattle_compat ()
             && (tname <> "CString"
                 || (not (Hashtbl.mem ctx.plain_structs "CString")
                     && not
                          (Hashtbl.mem ctx.plain_enums "CString")))
        -> (
          (* shardBM: covers [CString::new] reaching mono
             with the assoc form intact (the async
             transform could not classify the argument, or
             the program skipped it); classification here
             sees the instantiated argument type.  An
             argument that is none of the modelled
             [Into<Vec<u8>>] shapes rejects loud. *)
          match (member, args) with
          | "new", [ a ] -> (
              let helper =
                match
                  (try infer_ty ctx subst env a
                   with _ -> None)
                with
                | Some (Prim Sa_types.Ptr) ->
                    Some "__sla_cstring_new_str"
                | Some (Vec_ty (Prim Sa_types.U8)) ->
                    Some "__sla_cstring_new_bytes"
                | Some
                    (Vec_ty
                       (Prim
                          ( Sa_types.I8 | Sa_types.I16
                          | Sa_types.I32 | Sa_types.I64
                          | Sa_types.U16 | Sa_types.U32
                          | Sa_types.U64 ))) ->
                    (* A [vec![103u8, 0]] argument against a
                       generic [T: Into<Vec<u8>>] parameter
                       infers [Vec<i32>] here (the element
                       width default); the slots are 8-byte
                       either way, so read the low byte of
                       each slot with the usual integer-width
                       downgrade warning. *)
                    Sla_error.warn e.espan
                      "CString::new argument Vec<integer> \
                       element width reinterpreted as Vec<u8> \
                       in the slabob subset (downgrade)";
                    Some "__sla_cstring_new_bytes"
                | Some
                    ( Slice_ty (Prim Sa_types.U8)
                    | Ref_ty (Slice_ty (Prim Sa_types.U8))
                    | Mut_ref_ty (Slice_ty (Prim Sa_types.U8))
                    | Ref_ty (Vec_ty (Prim Sa_types.U8))
                    | Mut_ref_ty (Vec_ty (Prim Sa_types.U8)) )
                  ->
                    Some "__sla_cstring_new_slice"
                | Some
                    ( Slice_ty
                        (Prim
                           ( Sa_types.I8 | Sa_types.I16
                           | Sa_types.I32 | Sa_types.I64
                           | Sa_types.U16 | Sa_types.U32
                           | Sa_types.U64 ))
                    | Ref_ty
                        (Slice_ty
                           (Prim
                              ( Sa_types.I8 | Sa_types.I16
                              | Sa_types.I32 | Sa_types.I64
                              | Sa_types.U16 | Sa_types.U32
                              | Sa_types.U64 )))
                    | Mut_ref_ty
                        (Slice_ty
                           (Prim
                              ( Sa_types.I8 | Sa_types.I16
                              | Sa_types.I32 | Sa_types.I64
                              | Sa_types.U16 | Sa_types.U32
                              | Sa_types.U64 ))) ) ->
                    Sla_error.warn e.espan
                      "CString::new argument slice<integer> \
                       element width reinterpreted as &[u8] \
                       in the slabob subset (downgrade)";
                    Some "__sla_cstring_new_slice"
                | _ -> (
                    match a.edesc with
                    | String_lit _ | Call ("format", _) ->
                        Some "__sla_cstring_new_str"
                    | Method_call (_, "to_string", []) ->
                        Some "__sla_cstring_new_str"
                    | _ -> None)
              in
              match helper with
              | Some h ->
                  mk
                    (Call
                       ( h,
                         [ rewrite_expr ctx subst env
                             ~expected:None a ] ))
              | None
                when ctx.validate
                     && (match
                           try infer_ty ctx subst env a
                           with _ -> None
                         with
                         | Some t -> ty_mentions_ty_var t
                         | None -> false) ->
                  (* Generic-template validation under the
                     identity substitution: the argument is
                     still a type variable ([T: Into<Vec<u8>>]
                     bound dropped at parse); the concrete
                     instantiation rewrites the body again
                     and classifies (or rejects) there. *)
                  mk
                    (Assoc_call
                       ( tname, member,
                         [ rewrite_expr ctx subst env
                             ~expected:None a ] ))
              | None ->
                  err e.espan
                    "CString::new argument is not a modelled \
                     Into<Vec<u8>> shape in the slabob \
                     subset (String/&str, Vec<u8> and &[u8] \
                     are)")
          | "from_vec_unchecked", [ a ] ->
              mk
                (Call
                   ( "__sla_cstring_from_vec_unchecked",
                     [ rewrite_expr ctx subst env
                         ~expected:None a ] ))
          | "from_raw", [ a ] ->
              mk
                (Call
                   ( "__sla_cstring_from_raw",
                     [ rewrite_expr ctx subst env
                         ~expected:None a ] ))
          | "default", [] ->
              mk (Call ("__sla_cstring_default", []))
          | _ ->
              err e.espan
                (Printf.sprintf
                   "std::ffi::CString::%s is not modelled in \
                    the slabob subset (new/\
                    from_vec_unchecked/from_raw/default are)"
                   member))
      | (("std::ffi::CStr" | "ffi::CStr" | "CStr"), member, args)
        when Sla_error.is_rattle_compat ()
             && (tname <> "CStr"
                 || (not (Hashtbl.mem ctx.plain_structs "CStr")
                     && not (Hashtbl.mem ctx.plain_enums "CStr")))
        -> (
          match (member, args) with
          | "from_bytes_with_nul", [ a ] ->
              mk
                (Call
                   ( "__sla_cstr_from_bytes_with_nul",
                     [ rewrite_expr ctx subst env
                         ~expected:None a ] ))
          | "from_bytes_until_nul", [ a ] ->
              mk
                (Call
                   ( "__sla_cstr_from_bytes_until_nul",
                     [ rewrite_expr ctx subst env
                         ~expected:None a ] ))
          | "from_bytes_with_nul_unchecked", [ a ] ->
              mk
                (Call
                   ( "__sla_cstr_from_bytes_with_nul_unchecked",
                     [ rewrite_expr ctx subst env
                         ~expected:None a ] ))
          | "from_ptr", [ a ] ->
              mk
                (Call
                   ( "__sla_cstr_from_ptr",
                     [ rewrite_expr ctx subst env
                         ~expected:None a ] ))
          | "default", [] ->
              mk (Call ("__sla_cstr_default", []))
          | _ ->
              err e.espan
                (Printf.sprintf
                   "std::ffi::CStr::%s is not modelled in the \
                    slabob subset (from_bytes_with_nul/\
                    from_bytes_until_nul/\
                    from_bytes_with_nul_unchecked/from_ptr/\
                    default are)"
                   member))
      | ("std::thread" | "thread"), "scope", [ clo ]
        when Sla_error.is_rattle_compat () -> (
          (* slabob r8c-b: [thread::scope] serial downgrade.
             The scope closure runs on the current thread;
             each [scope.spawn_with_stack(stack, move || f())]
             inside it runs its closure immediately, in
             order (see [rewrite_method_call]).  The crew
             contract (run [f] once per thread, work split
             by Mutex/Atomic) stays functionally covered,
             with no parallelism and the requested stack
             size ignored. *)
          Sla_error.warn e.espan
            "std::thread::scope is downgraded to serial \
             execution on the current thread in the slabob \
             subset (spawn_with_stack closures run \
             immediately in order; no parallelism, stack \
             size ignored)";
          match clo.edesc with
          | Closure ([ p ], cret, body) ->
              let env' =
                (p.cpname, Struct_ty "__SlaThreadScope") :: env
              in
              let cret' = closure_ret_ann ctx subst e.espan cret in
              let expected =
                match cret' with Some _ as t -> t | None -> expected
              in
              with_closure_ret ctx expected (fun () ->
                  rewrite_expr ctx subst env' ~expected body)
          | Closure _ ->
              err e.espan
                "std::thread::scope closure takes exactly \
                 one parameter (the scope) in the slabob \
                 subset"
          | _ ->
              err e.espan
                "std::thread::scope takes a closure literal \
                 in the slabob subset (recorded blocker)")
      | ( "std::os::linux" | "os::linux" | "linux" | "std::os"
        | "os" ),
        "fstat",
        [ fd; buf ]
        when Sla_error.is_rattle_compat () ->
          (* slabob r8c-b: [fstat(fd, &mut stat)] over the SA
             [sa_fstat] extern through the generated helper;
             the buffer place becomes its full slice view. *)
          let buf' =
            match buf.edesc with
            | Ref_mut place | Ref place ->
                { edesc =
                    Call
                      ( "__str_slice",
                        [ place;
                          { edesc = Int_lit ("0", None);
                            espan = buf.espan } ] );
                  espan = buf.espan }
            | _ -> buf
          in
          mk
            (Call
               ( "__sla_fstat",
                 [ rewrite_expr ctx subst env ~expected:None fd;
                   rewrite_expr ctx subst env ~expected:None buf' ] ))
      | _, "span_mut", [ recv; lo; hi ]
        when span_mut_recv_ok ctx subst env recv ->
          (* slabob r9f: qualified [SpanMut::span_mut(recv, lo,
             hi)] inlines to the element-range place borrow,
             like the method form. *)
          span_mut_place_expr ctx subst env e recv lo hi
      | _, ("at_mut" | "far_mut" | "at" | "far"), [ recv; idx ]
        when (let rec indexable = function
                | Vec_ty _ | Array_ty _ | Slice_ty _ -> true
                | Ref_ty t | Mut_ref_ty t -> indexable t
                | _ -> false
              in
              match infer_ty ctx subst env recv with
              | Some ty -> indexable ty
              | None -> false) ->
          (* slabob r8a: qualified checked-index trait call
             ([AtMut::at_mut(self, i)] in at.rt cold impls)
             inlines to the place borrow, like the method
             form; no [&mut] return value exists. *)
          let recv' =
            rewrite_expr ctx subst env ~expected:None recv
          in
          let idx' =
            rewrite_expr ctx subst env ~expected:None idx
          in
          let place =
            { edesc = Index (recv', idx'); espan = e.espan }
          in
          if mname = "at_mut" || mname = "far_mut" then
            mk (Ref_mut place)
          else mk (Ref place)
      | ("std::mem" | "mem"), ("replace" | "take" | "swap" | "forget"), _ ->
          mk
            (Assoc_call
               ( "mem", mname,
                 List.map
                   (rewrite_expr ctx subst env ~expected:None)
                   args ))
      | "String", ("new" | "with_capacity"), _ ->
          (* slabob R7-C: [String::new()] is the empty owned
             string (capacity is not observable in the subset) *)
          mk (String_lit "")
      | "String", "from_utf8_lossy", [ x ]
        when Sla_error.is_rattle_compat () ->
          (* shardAD (L6): see the infer arm; the argument
             may be [&Vec<u8>], [&[u8]] or a slice view --
             the prelude helper takes [&[u8]] and the usual
             borrow coercion applies at the call. *)
          mk
            (Call
               ( "__sla_utf8_lossy",
                 [ rewrite_expr ctx subst env ~expected:None x ] ))
      | ( ("std::str" | "str" | "String"),
          ("from_utf8" | "from_utf8_unchecked"),
          _ ) ->
          mk
            (Call
               ( "__sla_from_utf8",
                 List.map
                   (rewrite_expr ctx subst env ~expected:None)
                   args ))
      | ( ("std::cmp" | "core::cmp" | "cmp" | "Ord"),
          (("max" | "min") as member),
          [ a; b ] )
        when Sla_error.is_rattle_compat () ->
          (* shardAC (rt2sla L4 qr): [std::cmp::max(a, b)] /
             [Ord::max(a, b)] free-function form is the
             primitive [a.max(b)] method lowering already
             models (each argument evaluated once, width and
             float semantics from the method arm).  A literal
             receiver has no inferred primitive type for the
             method dispatch, so that shape lowers as a
             let-bound comparison instead (a literal is never
             NaN, so the float [max] NaN rule is preserved). *)
          (match a.edesc with
           | Int_lit _ | Float_lit _ ->
               let ta = "__slabob_cmp_a" and tb = "__slabob_cmp_b" in
               let ident n = { edesc = Ident n; espan = e.espan } in
               let cmp =
                 if member = "max" then Ge else Le
               in
               rewrite_expr ctx subst env ~expected
                 (mk
                    (If_expr
                       ( { edesc = Bool_lit true; espan = e.espan },
                         { stmts =
                             [ { sdesc = Let (ta, None, a);
                                 sspan = e.espan };
                               { sdesc = Let (tb, None, b);
                                 sspan = e.espan } ];
                           tail =
                             Some
                               (mk
                                  (If_expr
                                     ( mk
                                         (Binary
                                            ( cmp, ident ta,
                                              ident tb )),
                                       { stmts = [];
                                         tail = Some (ident ta) },
                                       Some
                                         { stmts = [];
                                           tail = Some (ident tb) }
                                     ))) },
                         None )))
           | _ ->
               rewrite_expr ctx subst env ~expected
                 (mk (Method_call (a, member, [ b ]))))
      | ("std::slice" | "slice"), ("from_ref" | "from_mut"), [ x ]
        when Sla_error.is_rattle_compat () ->
          (* slabob bob-feed: [std::slice::from_ref(only)]
             one-element slice view (bob lang.rt bind). *)
          mk
            (Call
               ( "__sla_slice_from_ref",
                 [ rewrite_expr ctx subst env ~expected:None x ] ))
      | "String", "from", [ x ] ->
          (* Owned copy, not an alias of the source bytes:
             [String::from("ab")] used to bind the [&SLA_STR]
             rodata pointer itself, so an in-place write
             through [get_mut(lo..hi)] segfaulted (and a
             write through a [from(&s)] view would have hit
             the source).  Lowering heap-copies. *)
          mk
            (Call
               ( "__sla_string_from",
                 [ rewrite_expr ctx subst env
                     ~expected:(Some (Prim Sa_types.Ptr)) x ] ))
      | ("std::fs" | "fs"), ("read" | "read_to_string" as member),
        [ path ]
        when Sla_error.is_rattle_compat () ->
          (* work-a 61/65: [std::fs::read]/[read_to_string]
             over the generated io runtime (see sla_async
             [rw_assoc], which normally rewrites it first;
             this arm covers programs that reach mono with
             the qualified form intact). *)
          mk
            (Call
               ( "__sla_fs_" ^ member,
                 [ rewrite_expr ctx subst env ~expected:None path ] ))
      | ("std::fs" | "fs"), "write", [ path; contents ]
        when Sla_error.is_rattle_compat () ->
          (* gapfix-a: [std::fs::write] free function over
             the generated io runtime (see sla_async
             [rw_assoc], which normally rewrites it first;
             this arm covers programs that reach mono with
             the qualified form intact).  String contents go
             through [.as_bytes()] (Rust [AsRef<[u8]>]). *)
          let contents =
            match contents.edesc with
            | Method_call (_, "as_bytes", []) -> contents
            | _ -> (
                match infer_ty ctx subst env contents with
                | Some (Prim Sa_types.Ptr) ->
                    { edesc =
                        Method_call (contents, "as_bytes", []);
                      espan = contents.espan }
                | _ -> contents)
          in
          mk
            (Call
               ( "__sla_fs_write",
                 [ rewrite_expr ctx subst env ~expected:None path;
                   rewrite_expr ctx subst env ~expected:None
                     contents ] ))
      | _, "default", []
        when Sla_error.is_rattle_compat ()
             && Hashtbl.mem ctx.aliases tname -> (
          (* rt2sa bob-next: derive(Default) over a field whose
             type is an alias ([Parts = Vec<...>], bob read)
             synthesises [Parts::default()]; resolve through
             the alias to the container default. *)
          match
            try Some (resolve_ty ctx subst e.espan (Struct_ty tname))
            with _ -> None
          with
          | Some (Vec_ty _) -> mk (Assoc_call ("Vec", "new", []))
          | Some (Map_ty (Hash, _, _)) ->
              mk (Assoc_call ("HashMap", "new", []))
          | Some (Map_ty (Btree, _, _)) ->
              mk (Assoc_call ("BTreeMap", "new", []))
          | Some (Set_ty (Hash, _)) ->
              mk (Assoc_call ("HashSet", "new", []))
          | Some (Set_ty (Btree, _)) ->
              mk (Assoc_call ("BTreeSet", "new", []))
          | Some (Prim Sa_types.Ptr) -> mk (String_lit "")
          | Some (Prim Sa_types.I1) -> mk (Bool_lit false)
          | Some (Prim t) when t = Sa_types.F32 || t = Sa_types.F64 ->
              mk (Float_lit (0.0, None))
          | Some (Prim _) -> mk (Int_lit ("0", None))
          | Some (Struct_ty n | Enum_ty n) ->
              mk (Assoc_call (n, "default", []))
          | _ -> mk (Assoc_call (tname, mname, [])))
      | _ when mod_fn <> None ->
          (* gapfix-a: inline-[mod] path call (see [mod_fn]
             above); plain/generic/overload handling is the
             ordinary [Call] rewrite. *)
          let cand = Option.get mod_fn in
          rewrite_expr ctx subst env ~expected
            (mk (Call (cand, args)))
      | _ -> (
      match (qualified, args) with
      | Some (("Display" | "Debug") as trait, _), _ ->
          mk
            (Assoc_call
               ( trait, mname,
                 List.map
                   (rewrite_expr ctx subst env ~expected:None)
                   args ))
      | Some (trait, exact), recv :: rest -> (
          match
            bt_dispatch ctx subst env e recv mname rest
              (Some (trait, exact))
          with
          | Some e' -> e'
          | None -> (
              (* struct receiver: ordinary method call *)
              match infer_ty ctx subst env recv with
              | Some (Struct_ty _ | Enum_ty _
                     | Ref_ty (Struct_ty _) | Mut_ref_ty (Struct_ty _)) ->
                  rewrite_method_call ctx subst env e recv mname rest
              | _ ->
                  err e.espan
                    (Printf.sprintf
                       "qualified trait call '%s::%s' has no                         impl for this receiver in the slabob                         subset (recorded blocker)"
                       trait mname)))
      | _ ->
      let tname =
        match tname with
        | "Self" -> (
            match List.assoc_opt "self" env with
            | Some (Struct_ty n) | Some (Enum_ty n)
            | Some (Ref_ty (Struct_ty n))
            | Some (Mut_ref_ty (Struct_ty n)) -> n
            | _ -> tname)
        | _ -> (
            match assoc_mangled ctx subst e.espan tname with
            | Some mangled -> mangled
            | None -> (
                (* slabob P0-D: primitive aliases normalise to
                   the canonical name (a user impl method of
                   the same name wins); slabob P0-E: a path
                   qualifier [a::b::Type] keeps its last
                   segment. *)
                match slabob_prim_of_name tname with
                | Some Sa_types.U32
                  when tname = "char"
                       && List.mem mname
                            [ "from_u32"; "from_digit"; "MAX"; "MIN";
                              "REPLACEMENT_CHARACTER" ] ->
                    (* Preserve the written Option<char> payload
                       identity (shardX: also the char associated
                       constants, whose values differ from u32's). *)
                    tname
                | Some t
                  when not (Hashtbl.mem ctx.methods (tname, mname)) ->
                    Sa_types.prim_type_name t
                | _ -> (
                    (* gapfix-a: a type declared inside an
                       inline [mod] is mangled [inner__S];
                       [crate::inner::S::new()] names it by
                       the joined path when that joined name
                       is a declared type (rattle only). *)
                    let joined =
                      let segs =
                        match segments with
                        | ("crate" | "self") :: rest -> rest
                        | s -> s
                      in
                      String.concat "__" segs
                    in
                    if
                      Sla_error.is_rattle_compat ()
                      && (Hashtbl.mem ctx.plain_structs joined
                          || Hashtbl.mem ctx.plain_enums joined
                          || Hashtbl.mem ctx.gstructs joined
                          || Hashtbl.mem ctx.genums joined)
                    then joined
                    else
                      match List.rev segments with
                      | last :: _ -> last
                      | [] -> tname)))
      in
      let gmethod =
        match
          Hashtbl.find_opt ctx.gmethods (tname, mname)
        with
        | Some (_, No_self, _) ->
            instantiate_gmethod ctx subst env e tname mname
              args ~soft:false
        | Some (_, _, _) -> (
            match args with
            | _recv :: rest ->
                instantiate_gmethod ctx subst env e tname mname
                  rest ~soft:false
            | [] -> None)
        | None -> None
      in
      match gmethod with
      | Some (mangled, _, params) ->
          let full_params =
            match Hashtbl.find_opt ctx.methods (tname, mangled) with
            | Some (f, _) -> f.params
            | None -> params
          in
          let args' =
            if List.length full_params = List.length args then
              List.map2
                (fun (pp : param) a ->
                   rewrite_expr ctx subst env
                     ~expected:(Some (param_expected_ty pp)) a)
                full_params args
            else
              List.map
                (rewrite_expr ctx subst env ~expected:None)
                args
          in
          mk (Assoc_call (tname, mangled, args'))
      | None ->
      let args' =
        match Hashtbl.find_opt ctx.methods (tname, mname) with
        | Some (f, No_self) when List.length f.params = List.length args ->
            List.map2
              (fun (p : param) a ->
                 rewrite_expr ctx subst env ~expected:(Some (param_expected_ty p))
                      (coerce_deref_param ctx subst env p a))
              f.params args
        | Some (f, (Self_copy | Self_ref | Self_mut))
          when List.length f.params = List.length args ->
            (* [Type::method(recv, ...)] inherent qualified *)
            List.map2
              (fun (p : param) a ->
                 rewrite_expr ctx subst env ~expected:(Some (param_expected_ty p))
                      (coerce_deref_param ctx subst env p a))
              f.params args
        | _ ->
            List.map (rewrite_expr ctx subst env ~expected:None) args
      in
      mk (Assoc_call (tname, mname, args')))))
  | Field (base, fname) ->
      mk (Field (rewrite_expr ctx subst env ~expected:None base, fname))
  | Index (target, idx) ->
      mk
        (Index
           ( rewrite_expr ctx subst env ~expected:None target,
             rewrite_expr ctx subst env ~expected:None idx ))
  | Binary (op, a, b) ->
      (* Operator overloads (unit 21 S1c2): a binary operator
         on a struct/enum operand with a registered [op_*]
         method (from [@overload]) dispatches statically to
         that method. *)
      let op_dispatch =
        match op with
        | Add -> Some "op_add"
        | Sub -> Some "op_sub"
        | Mul -> Some "op_mul"
        | Div -> Some "op_div"
        | Rem -> Some "op_rem"
        | _ -> None
      in
      let dispatched =
        match op_dispatch with
        | None -> None
        | Some opname ->
            (match infer_ty ctx subst env a with
             | Some ((Struct_ty tname | Enum_ty tname) as aty) ->
                 (* slabob P0-E: mixed-rhs operator impls live
                    under [op_add__f64] etc; same-type under
                    [op_add] *)
                 let rhs_tag =
                   match infer_ty ctx subst env b with
                   | Some (Struct_ty n) when n = tname -> ""
                   | Some (Prim Sa_types.F64) -> "__f64"
                   | Some (Prim Sa_types.F32) -> "__f32"
                   | Some (Prim Sa_types.I64) -> "__i64"
                   | Some (Prim Sa_types.I32) -> "__i32"
                   | Some (Prim Sa_types.U64) -> "__u64"
                   | Some (Prim Sa_types.U32) -> "__u32"
                   | Some (Struct_ty n) -> "__" ^ n
                   | Some (Enum_ty n) -> "__" ^ n
                   | _ -> ""
                 in
                 let found =
                   match
                     Hashtbl.find_opt ctx.methods
                       (tname, opname ^ rhs_tag)
                   with
                   | Some _ as hit -> Some (opname ^ rhs_tag, hit)
                   | None -> (
                       match Hashtbl.find_opt ctx.methods (tname, opname) with
                       | Some _ as hit -> Some (opname, hit)
                       | None -> None)
                 in
                 (match found with
                  | Some
                      ( mname,
                        Some (mf, (Self_copy | Self_ref | Self_mut)) ) ->
                      let mangled =
                        Printf.sprintf "__sla_m_%s_%s" tname mname
                      in
                      let a0 =
                        rewrite_expr ctx subst env ~expected:(Some aty) a
                      in
                      let a' =
                        match mf.params with
                        | (p : param) :: _ when p.pref -> (
                            match p.pty with
                            | Mut_ref_ty _ ->
                                { edesc = Ref_mut a0; espan = a.espan }
                            | Ref_ty _ ->
                                { edesc = Ref a0; espan = a.espan }
                            | _ -> a0)
                        | _ -> a0
                      in
                      let b_expected =
                        match mf.params with
                        | _ :: (p : param) :: _ -> Some p.pty
                        | _ -> None
                      in
                      let b' =
                        rewrite_expr ctx subst env
                          ~expected:b_expected b
                      in
                      Some (mk (Call (mangled, [ a'; b' ])))
                  | _ -> None)
             | Some (Prim prim) ->
                 (* [impl Add<Real> for f64] template *)
                 let prim_name =
                   match prim with
                   | Sa_types.F64 -> Some "f64"
                   | Sa_types.F32 -> Some "f32"
                   | Sa_types.I64 -> Some "i64"
                   | Sa_types.I32 -> Some "i32"
                   | Sa_types.U64 -> Some "u64"
                   | Sa_types.U32 -> Some "u32"
                   | _ -> None
                 in
                 (match prim_name with
                  | Some pn -> (
                      (* slabob r9r: [impl Add<Real> for f64]
                         registers [__slabob_op__f64__op_add__
                         real__Real]; try the rhs-tagged name
                         first, then the plain one. *)
                      let rhs_tag =
                        match infer_ty ctx subst env b with
                        | Some (Struct_ty n | Enum_ty n) -> "__" ^ n
                        | _ -> ""
                      in
                      let fname =
                        let tagged =
                          "__slabob_op__" ^ pn ^ "__" ^ opname
                          ^ rhs_tag
                        in
                        if Hashtbl.mem ctx.fn_sigs tagged then tagged
                        else "__slabob_op__" ^ pn ^ "__" ^ opname
                      in
                      match Hashtbl.find_opt ctx.fn_sigs fname with
                      | Some f ->
                          let args' =
                            List.map2
                              (fun (p : param) x ->
                                 rewrite_expr ctx subst env
                                   ~expected:(Some (param_expected_ty p)) x)
                              f.params [ a; b ]
                          in
                          Some (mk (Call (fname, args')))
                      | None -> None)
                  | None -> None)
             | _ -> None)
      in
      (match dispatched with
       | Some e' -> e'
       | None ->
      let (ea, eb) =
        match op with
        | Eq | Ne ->
            let ta = infer_ty ctx subst env a in
            let tb = infer_ty ctx subst env b in
            (* slabob r9r: [tris[0] == [1, 2, 3]] -- the
               array literal takes the element struct as
               expected and converts fieldwise. *)
            let is_arr = function
              | Some (Struct_ty n) -> is_arr_struct_name n
              | _ -> false
            in
            if is_arr ta && not (is_arr tb) then (None, ta)
            else if is_arr tb && not (is_arr ta) then (tb, None)
            else
              ( (match tb with
                 | Some t
                   when opt_payload_of ctx t <> None
                        || res_payloads_of ctx t <> None ->
                     Some t
                 | _ -> None),
                match ta with
                | Some t
                  when opt_payload_of ctx t <> None
                       || res_payloads_of ctx t <> None ->
                    Some t
                | _ -> None )
        | _ -> (None, None)
      in
      mk
        (Binary
           ( op,
             rewrite_expr ctx subst env ~expected:ea a,
             rewrite_expr ctx subst env ~expected:eb b )))
  | Unary (op, e') -> (
      let opname =
        match op with Neg -> Some "op_neg" | Not -> Some "op_not" | _ -> None
      in
      match (opname, infer_ty ctx subst env e') with
      | Some opname, Some (Struct_ty tname | Enum_ty tname)
        when Hashtbl.mem ctx.methods (tname, opname) ->
          rewrite_method_call ctx subst env e e' opname []
      | _ ->
          mk (Unary (op, rewrite_expr ctx subst env ~expected:None e')))
  | Borrow e' ->
      mk (Borrow (rewrite_expr ctx subst env ~expected:None e'))
  | Await e' ->
      mk (Await (rewrite_expr ctx subst env ~expected:None e'))
  | Deref e' -> (
      (* slabob r8c-a: [*value] where the frontend's
         value-copy iteration model already bound the
         element by value (bob csg.rt [crossings]
         [for (a, b, c) in ts] with [ts: &Vec<...>], then
         [a.min] of deref [b]: Rattle binds [b: &V3], the for
         desugar binds the tuple fields by value, so the
         written dereference is the identity on the copy
         -- [infer_ty] already reads it that way.  Strip
         it in rattle-compat programs with an explicit
         downgrade warning; a genuine borrow/box/rc
         dereference keeps the place form, and native
         SLA keeps the loud lowering rejection. *)
      match infer_ty ctx subst env e' with
      | Some ty
        when Sla_error.is_rattle_compat ()
             && (match ty with
                 | Ref_ty _ | Mut_ref_ty _ | Box_ty _
                 | Rc_ty _ | Refcell_ty _ | Raw_ptr
                 | Prim Sa_types.Ptr -> false
                 | _ -> true) ->
          Sla_error.warn e.espan
            "dereference of a by-value binding is downgraded \
             to the value itself in the slabob subset (the \
             iteration binder copies the element; proof \
             omitted)";
          rewrite_expr ctx subst env ~expected e'
      | _ ->
          mk (Deref (rewrite_expr ctx subst env ~expected:None e')))
  | Try e' ->
      let inner_expected =
        match expected with
        | Some payload -> (
            match
              try_into_result_expected ctx subst env e' payload
            with
            | Some _ as t -> t
            | None -> (
                (* shardAP: [s.parse().ok()?] and
                   [s.parse()?] take the parse target from
                   the [?] payload. *)
                match e'.edesc with
                | Method_call (_, "ok", [])
                  when Sla_error.is_rattle_compat () ->
                    Some
                      (Enum_ty (register_opt ctx payload))
                | Method_call (_, "parse", [])
                  when Sla_error.is_rattle_compat () ->
                    Some
                      (Enum_ty
                         (register_res ctx payload
                            (Prim Sa_types.I64)))
                | _ -> None))
        | None -> None
      in
      mk (Try (rewrite_expr ctx subst env ~expected:inner_expected e'))
  | Opt_chain (recv, ph, template) ->
      rewrite_opt_chain ctx subst env expected e recv ph template
  | Nullish (lhs, rhs) ->
      rewrite_nullish ctx subst env expected e lhs rhs
  | Ref e' | Ref_mut e' ->
      let inner_expected =
        match expected with
        | Some (Ref_ty t | Mut_ref_ty t) -> Some t
        | other -> other
      in
      let e'' =
        rewrite_expr ctx subst env ~expected:inner_expected e'
      in
      (match e''.edesc with
       | Call ("__str_slice", _) ->
           (* slabob r8c GHA fix round 2: [&stat[..16]]
              (bob cli path_key) is the slice value itself;
              the parser desugar already yields the borrow
              pair, so the written [&] is the identity and
              must not reach lowering as a ref-of-a-call
              place.  A written [&mut] slice keeps the same
              pair (mutability of the view is not modelled),
              so it warns. *)
           (match e.edesc with
            | Ref_mut _ ->
                Sla_error.warn e.espan
                  "&mut slice view is downgraded to a plain \
                   slice view in the slabob subset (view \
                   mutability is not modelled)"
            | _ -> ());
           e''
       | _ ->
           mk
             (match e.edesc with
              | Ref _ -> Ref e''
              | _ -> Ref_mut e''))
  | Cast (e', ty) -> (
      let ty' = resolve_ty ctx subst e.espan ty in
      match boxed_dyn_sig_of_ty ty' with
      | Some sig_ ->
          (* shardAE + shardAA: [Box::new(|..|) as
             Box<dyn Fn(..)>] (52 cast lines in ococrt
             src) / [Arc::new(boundary) as Matcher]
             (ococrt media_limit kind_patterns) is the
             holder coercion itself: rewrite the operand
             against the holder type so the closure/fn
             item becomes the pair, and drop the cast
             (storage is already [Box<__SlaDynFn>] /
             [Rc_ty (kind, pair)]).  AA also records the
             signature in [cur_dyn_ret] for the nested
             constructor's element inference. *)
          register_dyn_pair ctx e.espan;
          let saved_dyn = ctx.cur_dyn_ret in
          ctx.cur_dyn_ret <- Some sig_;
          let r =
            rewrite_expr ctx subst env ~expected:(Some ty') e'
          in
          ctx.cur_dyn_ret <- saved_dyn;
          r
      | None -> (
          match closure_sig_of_ty ty' with
          | Some sig_ ->
              fst
                (dyn_coerce ctx subst env e.espan sig_
                   ~rewrite:
                     (rewrite_expr ctx subst env
                        ~expected:None)
                   e')
          | None ->
              mk
                (Cast
                   ( rewrite_expr ctx subst env
                       ~expected:None e',
                     ty' ))))
  | Unsafe_expr b ->
      mk (Unsafe_expr (rewrite_block ctx subst env ~expected b))
  | If_expr _
    when Sla_error.is_rattle_compat ()
         && get_match_map_repair
              (fun recv ->
                match
                  try infer_ty ctx subst env recv with _ -> None
                with
                | Some ty ->
                    let rec strip = function
                      | Ref_ty t | Mut_ref_ty t | Box_ty t
                      | Refcell_ty t | Rc_ty (_, t) ->
                          strip t
                      | t -> t
                    in
                    (match strip ty with
                     | Map_ty _ | Set_ty _ -> true
                     | _ -> false)
                | None -> false)
              e
            <> None ->
      (* shardAM: parser get-match desugar over a map/set
         receiver; reconstruct the plain match (see
         get_match_map_repair). *)
      (match
         get_match_map_repair
           (fun recv ->
             match try infer_ty ctx subst env recv with _ -> None with
             | Some ty ->
                 let rec strip = function
                   | Ref_ty t | Mut_ref_ty t | Box_ty t
                   | Refcell_ty t | Rc_ty (_, t) ->
                       strip t
                   | t -> t
                 in
                 (match strip ty with
                  | Map_ty _ | Set_ty _ -> true
                  | _ -> false)
             | None -> false)
           e
       with
       | Some e' -> rewrite_expr ctx subst env ~expected e'
       | None -> assert false)
  | If_expr (cond, then_b, else_b) ->
      (* slabob r8a: branch expected type from the sibling
         branch ([if c { Ok(s) } else { render_frames(..) }]) *)
      let orig_expected = expected in
      let expected =
        match expected with
        | Some (Array_ty _) | None -> (
            (* slabob r8a: tuple branches merge element
               types: a None element takes the sibling
               Some type (get-match desugar arms) *)
            let rec branch_elems blk =
              match blk.tail with
              | Some
                  { edesc = If_expr (_, inner_then, Some inner_else);
                    _ } ->
                  (* shardAP: an else-if chain of tuple
                     branches ([let (width, code) = if .. {
                     (1, byte) } else if .. { (2, ..) } else
                     { (1, byte) }], goal code_points) merges
                     through the chain, so every branch takes
                     the pair expected type; merging only the
                     innermost if typed it as a pair against
                     the outer branches' array home. *)
                  (match
                     ( branch_elems inner_then,
                       branch_elems inner_else )
                   with
                   | Some (elems, first), Some (_, second)
                     when List.length second
                          = List.length first ->
                       Some
                         ( elems,
                           List.map2
                             (fun a b ->
                                match a with
                                | Some _ -> a
                                | None -> b)
                             first second )
                   | _ -> None)
              | Some { edesc = Array_lit elems; _ }
                when List.length elems >= 2 ->
                  let env' =
                    List.fold_left
                      (fun env (st : stmt) ->
                         match st.sdesc with
                         | Let (name, ann, value)
                         | Let_const (name, ann, value) -> (
                             let ty =
                               match ann with
                               | Some t -> (
                                   try
                                     Some
                                       (resolve_ty ctx subst
                                          st.sspan t)
                                   with _ -> None)
                               | None -> (
                                   try
                                     infer_ty ctx subst env
                                       value
                                   with _ -> None)
                             in
                             match ty with
                             | Some t -> (name, t) :: env
                             | None -> env)
                         | _ -> env)
                      env blk.stmts
                  in
                  Some
                    ( elems,
                      List.map
                        (fun el ->
                           try infer_ty ctx subst env' el
                           with _ -> None)
                        elems )
              | _ -> None
            in
            let tuple_tys =
              match (branch_elems then_b, else_b) with
              | Some (first_elems, first), Some else_blk -> (
                  match branch_elems else_blk with
                  | Some (second_elems, second)
                    when List.length second = List.length first ->
                      let merged =
                        List.map2
                          (fun a b ->
                             match a with
                             | Some _ -> a
                             | None -> b)
                          first second
                      in
                      if List.for_all Option.is_some merged then
                        Some
                          ( first_elems,
                            second_elems,
                            List.filter_map Fun.id merged )
                      else None
                  | _ -> None)
              | _ -> None
            in
            match tuple_tys with
            | Some (_first_elems, _second_elems, tys)
              when Sla_error.is_rattle_compat ()
                   && List.exists (fun t -> t <> List.hd tys) tys ->
                Some (Struct_ty (register_tuple ctx tys))
            | _ -> (
                (* slabob r8a: Ok/Err branches merge
                   ([if c { Err(f) } else { Ok(()) }]) *)
                let res_ty =
                  let branch_ctor blk =
                    match blk.tail with
                    | Some { edesc = Ok_ctor v; _ } -> (
                        match
                          try infer_ty ctx subst env v
                          with _ -> None
                        with
                        | Some t -> Some (`Ok t)
                        | None ->
                            if v.edesc = Array_lit [] then
                              Some (`Ok (Prim Sa_types.Void))
                            else None)
                    | Some { edesc = Err_ctor v; _ } -> (
                        match
                          try infer_ty ctx subst env v
                          with _ -> None
                        with
                        | Some t -> Some (`Err t)
                        | None -> None)
                    | _ -> None
                  in
                  match (branch_ctor then_b, else_b) with
                  | Some (`Ok ok), Some else_blk -> (
                      match branch_ctor else_blk with
                      | Some (`Err err) ->
                          Some
                            (Enum_ty (register_res ctx ok err))
                      | _ -> None)
                  | Some (`Err err), Some else_blk -> (
                      match branch_ctor else_blk with
                      | Some (`Ok ok) ->
                          Some
                            (Enum_ty (register_res ctx ok err))
                      | _ -> None)
                  | _ -> None
                in
                match res_ty with
                | Some _ as t -> t
                | None -> (
                match expected with
                | Some _ -> expected
                | None -> (
                    match
                      (try block_tail_ty ctx subst env then_b
                       with _ -> None)
                    with
                    | Some (Prim Sa_types.Void) | None -> (
                        match else_b with
                        | Some b -> (
                            try block_tail_ty ctx subst env b
                            with _ -> None)
                        | None -> None)
                    | Some _ as t -> t))))
        | Some _ -> expected
      in
      (* shardAP: a [vec!] expansion ([if true { let mut
         __slabob_v = Vec::new(); push..; __slabob_v }]) with
         no expected type must not derive one from the tail
         ident: [__slabob_v] leaks into the enclosing env
         from an earlier expansion, so a later [vec![Bg]]
         after [vec![Some(..), None]] derived
         [Vec<Option<String>>] and its push was rejected
         (goal harness bg).  The expansion block's own scan
         binds the element from its pushes. *)
      let expected =
        match (orig_expected, cond.edesc, else_b) with
        | None, Bool_lit true, None
          when List.exists
                 (fun (s : stmt) ->
                    match s.sdesc with
                    | Let
                        ( "__slabob_v",
                          _,
                          { edesc =
                              Assoc_call
                                ( ("Vec" | "VecDeque" | "GrowVec"),
                                  ("new" | "with_capacity"),
                                  _ );
                            _ } ) ->
                        true
                    | _ -> false)
                 then_b.stmts ->
            None
        | _ -> expected
      in
      mk
        (If_expr
           ( rewrite_expr ctx subst env ~expected:None cond,
             rewrite_block ctx subst env ~expected then_b,
             Option.map (rewrite_block ctx subst env ~expected) else_b ))
  | Match_expr (scrut, arms) ->
      (* try_into scrutinee: the [Ok] binder's uses bind
         the conversion target ([if let Ok(a) =
         to.try_into() { self.near(.., a, ..) }] binds
         [a: &mut Near] from [near]'s parameter), as does
         an arm tail returning the binder against the
         match's expected type. *)
      let scrut_expected =
        match scrut.edesc with
        | Method_call (recv, mname, [])
          when try_into_is_name mname
               && try_into_turbofish_target mname = None ->
            let source =
              try_into_source_ty ctx recv
                (try infer_ty ctx subst env recv with _ -> None)
            in
            if try_into_source_target source <> None then None
            else
              let candidates =
                List.concat_map
                  (fun (arm : match_arm) ->
                     let binder =
                       match arm.pat.pdesc with
                       | POk [ b ] | PEnum ("Result", "Ok", [ b ])
                         when b <> "_" ->
                           Some b
                       | _ -> None
                     in
                     match binder with
                     | None -> []
                     | Some b ->
                         let from_uses =
                           binder_use_tys ctx subst env b arm.body
                         in
                         let from_tail =
                           match (arm.body.tail, expected) with
                           | Some { edesc = Ident n; _ }, Some ty
                             when n = b ->
                               [ ty ]
                           | _ -> []
                         in
                         from_uses @ from_tail)
                  arms
              in
              let plausible =
                List.filter
                  (fun ty ->
                     match try_into_plan_of source ty with
                     | Ok _ -> true
                     | Error _ -> false)
                  candidates
              in
              let distinct =
                List.fold_left
                  (fun acc ty ->
                     if List.mem ty acc then acc else ty :: acc)
                  [] plausible
              in
              (match distinct with
               | [ payload ] ->
                   try_into_result_expected ctx subst env scrut
                     payload
               | [] -> None
               | many ->
                   err scrut.espan
                     (Printf.sprintf
                        "cannot infer the try_into target \
                         type: the Ok binder's uses demand \
                         conflicting types (%s) in the slabob \
                         subset (annotate the conversion with \
                         a Result<T, E> type or a \
                         try_into::<T>() turbofish)"
                        (String.concat ", "
                           (List.map try_into_ty_name
                              (List.rev many)))))
        | _ when expr_has_unbound_chunk scrut ->
            (* slabob r9n: a chunk scrutinee (directly or
               through [and_then]/[map]) binds its length
               from the [Some] binder's uses (bob uv.rt:252
               [if let Some(x) = b.get(..).and_then(|x|
               x.first_chunk())] then
               [u64::from_le_bytes] of [x] binds
               [x: &[u8; 8]]), or an arm tail returning
               the binder against the match's expected
               type. *)
            let candidates =
              List.concat_map
                (fun (arm : match_arm) ->
                   let binder =
                     match arm.pat.pdesc with
                     | PSome [ b ]
                     | PEnum ("Option", "Some", [ b ])
                       when b <> "_" ->
                         Some b
                     | _ -> None
                   in
                   match binder with
                   | None -> []
                   | Some b ->
                       let from_uses =
                         binder_use_tys ctx subst env b arm.body
                       in
                       let from_tail =
                         match (arm.body.tail, expected) with
                         | Some { edesc = Ident n; _ }, Some ty
                           when n = b ->
                             [ ty ]
                         | _ -> []
                       in
                       from_uses @ from_tail)
                arms
            in
            let plausible =
              List.filter
                (function
                  | Ref_ty (Array_ty _) | Mut_ref_ty (Array_ty _) ->
                      true
                  | _ -> false)
                candidates
            in
            let distinct =
              List.fold_left
                (fun acc ty ->
                   if List.mem ty acc then acc else ty :: acc)
                [] plausible
            in
            (match distinct with
             | [ payload ] ->
                 Some (Enum_ty (register_opt ctx payload))
             | [] -> None
             | many ->
                 err scrut.espan
                   (Printf.sprintf
                      "cannot infer the first_chunk/last_chunk \
                       length: the Some binder's uses demand \
                       conflicting types (%s) in the slabob \
                       subset (annotate the conversion with \
                       an Option<&[T; N]> type or a \
                       first_chunk::<N>() turbofish)"
                      (String.concat ", "
                         (List.map try_into_ty_name
                            (List.rev many)))))
        | _ -> None
      in
      let scrut' =
        rewrite_expr ctx subst env ~expected:scrut_expected scrut
      in
      let sty = infer_ty ctx subst env scrut' in
      let expected =
        match expected with
        | Some _ -> expected
        | None -> (
            (* slabob r8a: tuple arms merge element types:
               a None element takes the sibling Some type *)
            let tuple_tys =
              let arm_elems =
                List.filter_map
                  (fun (arm : match_arm) ->
                     match arm.body.tail with
                     | Some { edesc = Array_lit elems; _ }
                       when List.length elems >= 2 ->
                         let env' =
                           List.fold_left
                             (fun env (st : stmt) ->
                                match st.sdesc with
                                | Let (name, ann, value)
                                | Let_const (name, ann, value) -> (
                                    let ty =
                                      match ann with
                                      | Some t -> (
                                          try
                                            Some
                                              (resolve_ty ctx
                                                 subst st.sspan t)
                                          with _ -> None)
                                      | None -> (
                                          try
                                            infer_ty ctx subst env
                                              value
                                          with _ -> None)
                                    in
                                    match ty with
                                    | Some t -> (name, t) :: env
                                    | None -> env)
                                | _ -> env)
                             (arm_env ctx subst env sty arm)
                             arm.body.stmts
                         in
                         Some
                           (List.map
                              (fun el ->
                                 try
                                   infer_ty ctx subst env' el
                                 with _ -> None)
                              elems)
                     | _ -> None)
                  arms
              in
              match arm_elems with
              | first :: _
                when List.for_all
                       (fun es ->
                          List.length es = List.length first)
                       arm_elems ->
                  let merged =
                    List.mapi
                      (fun i _ ->
                         List.fold_left
                           (fun acc es ->
                              match acc with
                              | Some _ -> acc
                              | None -> List.nth es i)
                           None arm_elems)
                      first
                  in
                  if List.for_all Option.is_some merged then
                    Some (List.filter_map Fun.id merged)
                  else None
              | _ -> None
            in
            match tuple_tys with
            | Some tys
              when Sla_error.is_rattle_compat ()
                   && List.exists (fun t -> t <> List.hd tys) tys ->
                Some (Struct_ty (register_tuple ctx tys))
            | _ ->
                List.fold_left
                  (fun acc (arm : match_arm) ->
                     match acc with
                     | Some _ -> acc
                     | None -> (
                         try
                           block_tail_ty ctx subst
                             (arm_env ctx subst env sty arm)
                             arm.body
                         with _ -> None))
                  None arms)
      in
      let arms' =
        List.map
          (rewrite_arm ctx subst env sty expected
             ~scrut_shape:
               (match scrut'.edesc with
                | Call (n, _) -> n ^ "(...)"
                | Assoc_call (t, m, _) -> t ^ "::" ^ m ^ "(...)"
                | Method_call (_, m, _) -> "." ^ m ^ "(...)"
                | Ident n -> n
                | Field (_, f) -> "." ^ f
                | _ -> "..."))
          arms
      in
      mk (Match_expr (scrut', arms'))
  | Switch_expr (scrut, cases) ->
      let scrut' = rewrite_expr ctx subst env ~expected:None scrut in
      let cases' =
        List.map
          (fun (c : switch_case) ->
             { c with
               sbody = rewrite_block ctx subst env ~expected:None c.sbody })
          cases
      in
      mk (Switch_expr (scrut', cases'))
  | Array_lit elems -> (
      (* slabob P0-C: a tuple/array literal where a generated
         numeric-field struct (tuple type, [Vec<[T; n]>]
         element) is expected converts to its struct literal,
         field by field with each field's expected type. *)
      match expected with
      | Some (Struct_ty name)
        when (match struct_fields_of ctx name with
              | Some fields ->
                  List.length fields = List.length elems
                  && List.for_all
                       (fun (fname, _) ->
                          String.length fname > 0
                          && String.for_all
                               (fun c -> c >= '0' && c <= '9')
                               fname)
                       fields
              | None -> false) ->
          let fields = Option.get (struct_fields_of ctx name) in
          mk
            (Struct_lit
               ( name,
                 List.map2
                   (fun (fname, fty) elem ->
                      ( fname,
                        rewrite_expr ctx subst env
                          ~expected:(Some fty) elem ))
                   fields elems,
                 None ))
      | _ ->
          let elem_expected =
            match expected with
            | Some (Array_ty (elem, _)) -> Some elem
            | Some (Slice_ty elem) -> Some elem
            | Some (Vec_ty elem) -> Some elem
            | Some (Ref_ty (Array_ty (elem, _)))
            | Some (Mut_ref_ty (Array_ty (elem, _)))
            | Some (Ref_ty (Vec_ty elem))
            | Some (Mut_ref_ty (Vec_ty elem)) ->
                Some elem
            | _ -> None
          in
          (* shardAA: a homogeneous array literal with no
             expected element type takes it from the first
             element that infers one, so later [None]
             payloads bind ([[(10i64, Some(20i64), 5i64),
             (10, None, 8)]], ococrt media_limit driver).
             Only aggregate/Option element types propagate;
             scalar literals keep their own inference. *)
          let elem_expected =
            match elem_expected with
            | Some _ -> elem_expected
            | None -> (
                (* shardAP: array of tuples ([[("\"", "\""),
                   ("'", "'")]], goal unquote pairs) infers
                   [Array<pair>] as a whole while each element
                   alone infers a fixed array; take the whole
                   literal's element type so the tuples convert
                   to struct literals. *)
                match
                  try infer_ty ctx subst env e with _ -> None
                with
                | Some (Array_ty ((Struct_ty _ | Enum_ty _) as elem, _)) ->
                    Some elem
                | _ ->
                    let rec first = function
                      | [] -> None
                      | el :: rest -> (
                          match
                            try infer_ty ctx subst env el
                            with _ -> None
                          with
                          | Some (Struct_ty _ | Enum_ty _ | Vec_ty _
                                 | Map_ty _ | Box_ty _ | Rc_ty _) as t ->
                              t
                          | _ -> first rest)
                    in
                    first elems)
          in
          mk
            (Array_lit
               (List.map
                  (rewrite_expr ctx subst env ~expected:elem_expected)
                  elems)))
  | Array_repeat (v, n) -> (
      match expected with
      | Some (Struct_ty name)
        when (match struct_fields_of ctx name with
              | Some fields ->
                  List.length fields = n
                  && List.for_all
                       (fun (fname, _) ->
                          String.length fname > 0
                          && String.for_all
                               (fun c -> c >= '0' && c <= '9')
                               fname)
                       fields
              | None -> false) ->
          let fields = Option.get (struct_fields_of ctx name) in
          (match v.edesc with
           | Int_lit _ | Float_lit _ | Bool_lit _ | Ident _ ->
               mk
                 (Struct_lit
                    ( name,
                      List.map
                        (fun (fname, fty) ->
                           ( fname,
                             rewrite_expr ctx subst env
                               ~expected:(Some fty) v ))
                        fields,
                      None ))
           | _ ->
               (* slabob r9r: [[(V3::zero(), 0); 3]] into a
                  [Vec<Near>] element (bob ops.rt:2210):
                  evaluate the repeat value once into a
                  synthetic binding, then copy it per field
                  -- the source repeat semantics, no
                  re-evaluation. *)
               let tmp =
                 Printf.sprintf "__sla_arr_rep%d"
                   e.espan.Sla_error.start
               in
               let fty0 =
                 match fields with
                 | (_, t) :: _ -> t
                 | [] -> Prim Sa_types.I64
               in
               let v' =
                 rewrite_expr ctx subst env ~expected:(Some fty0) v
               in
               let tail =
                 mk
                   (Struct_lit
                      ( name,
                        List.map
                          (fun (fname, fty) ->
                             ( fname,
                               rewrite_expr ctx subst
                                 ((tmp, fty0) :: env)
                                 ~expected:(Some fty)
                                 { edesc = Ident tmp;
                                   espan = e.espan } ))
                          fields,
                        None ))
               in
               mk
                 (If_expr
                    ( { edesc = Bool_lit true; espan = e.espan },
                      { stmts =
                          [ { sdesc = Let (tmp, Some fty0, v');
                              sspan = e.espan } ];
                        tail = Some tail },
                      None )))
      | _ ->
          let elem_expected =
            match expected with
            | Some (Array_ty (elem, _)) -> Some elem
            | _ -> (
                (* slabob r9r: [[(0usize, from, rl(1.0)); 8]]
                   -- a heterogeneous tuple repeat element
                   is the generated tuple struct. *)
                match v.edesc with
                | Array_lit elems
                  when Sla_error.is_rattle_compat ()
                       && List.length elems >= 2 -> (
                    let tys =
                      List.map
                        (fun el ->
                           try infer_ty ctx subst env el
                           with _ -> None)
                        elems
                    in
                    if
                      List.for_all Option.is_some tys
                      && (let ts = List.filter_map Fun.id tys in
                          List.exists (fun t -> t <> List.hd ts) ts)
                    then
                      Some
                        (Struct_ty
                           (register_tuple ctx
                              (List.filter_map Fun.id tys)))
                    else None)
                | _ -> None)
          in
          mk
            (Array_repeat
               (rewrite_expr ctx subst env ~expected:elem_expected v, n)))
  | Closure (params, cret, body) ->
      (* shardAA: unannotated closure parameters take their
         types from an expected closure signature (a generic
         FnMut parameter rewritten to its bound's closure
         type, ococrt media_limit replace_media call sites
         write [|mime, name, size|] bare). *)
      let expected_sig =
        match expected with
        | Some ty -> closure_sig_of_ty ty
        | None -> None
      in
      let params' =
        List.mapi
          (fun i (p : closure_param) ->
             { p with
               cpty =
                 (match p.cpty with
                  | Some t -> Some (resolve_ty ctx subst e.espan t)
                  | None -> (
                      match expected_sig with
                      | Some (sig_ps, _)
                        when i < List.length sig_ps ->
                          Some (List.nth sig_ps i)
                      | _ -> None)) })
          params
      in
      (* shardM2: resolved written return annotation. *)
      let cret' = closure_ret_ann ctx subst e.espan cret in
      let ptys = closure_param_tys ctx subst env params' None in
      let env' =
        List.map2 (fun (p : closure_param) t -> (p.cpname, t)) params' ptys
        @ env
      in
      (* slabob r8a: returns inside a closure belong to
         the closure, not the enclosing fn ([return None]
         in a [-> Option<usize>] closure inside a
         [-> BoxMesh] fn, ops.rt); infer the closure
         result from its tail/returns for [cur_ret] *)
      let saved_ret = ctx.cur_ret in
      let ret_ty =
        let rec collect_expr acc (x : expr) =
          match x.edesc with
          | If_expr (_, t, el) ->
              let acc = collect_block acc t in
              (match el with
               | Some b -> collect_block acc b
               | None -> acc)
          | Match_expr (_, arms) ->
              List.fold_left
                (fun acc (arm : match_arm) ->
                   collect_block acc arm.body)
                acc arms
          | Unsafe_expr b -> collect_block acc b
          | _ -> acc
        and collect_block acc (blk : block) =
          let acc =
            List.fold_left
              (fun acc (st : stmt) ->
                 match st.sdesc with
                 | Return (Some e) -> e :: acc
                 | Block_stmt b | Arena_block b ->
                     collect_block acc b
                 | While (_, b) | For (_, _, _, b)
                 | For_keys (_, _, b) ->
                     collect_block acc b
                 | Expr_stmt e -> collect_expr acc e
                 | Let (_, _, v) | Let_const (_, _, v) ->
                     collect_expr acc v
                 | _ -> acc)
              acc blk.stmts
          in
          match blk.tail with
          | Some e -> e :: collect_expr acc e
          | None -> acc
        in
        let exprs = collect_expr [] body in
        (* slabob bob-feed: closure-local lets ([let xs =
           placements(..).unwrap()]) type the tail
           ([Some(xs)] against [Option<Vec<V3>>], bob
           lang.rt inst); without them [Some(vec![..])]
           alone inferred [Option<i64]]. *)
        let env'' =
          let add_lets env (blk : block) =
            List.fold_left
              (fun env (st : stmt) ->
                 match st.sdesc with
                 | Let (name, ann, v) | Let_const (name, ann, v) -> (
                     let ty =
                       match ann with
                       | Some t -> (
                           try Some (resolve_ty ctx subst st.sspan t)
                           with _ -> None)
                       | None -> (
                           try infer_ty ctx subst env v
                           with _ -> None)
                     in
                     match ty with
                     | Some t -> (name, t) :: env
                     | None -> env)
                 | _ -> env)
              env blk.stmts
          in
          match body.edesc with
          | Unsafe_expr blk -> add_lets env' blk
          | If_expr (_, blk, None) -> add_lets env' blk
          | _ -> env'
        in
        let infer e =
          try infer_ty ctx subst env'' e with _ -> None
        in
        let rec first_some = function
          | [] -> None
          | e :: rest -> (
              match e.edesc with
              | Some_ctor v -> (
                  match infer v with
                  | Some t ->
                      Some (`Ty (Enum_ty (register_opt ctx t)))
                  | None -> first_some rest)
              | Ok_ctor v -> (
                  match infer v with
                  | Some t -> Some (`Ok t)
                  | None -> first_some rest)
              | _ -> (
                  match infer e with
                  | Some t
                    when opt_payload_of ctx t <> None
                         || res_payloads_of ctx t <> None ->
                      Some (`Ty t)
                  | _ -> first_some rest))
        in
        match first_some exprs with
        | Some (`Ty t) -> Some t
        | Some (`Ok ok) -> (
            let rec first_err = function
              | [] -> None
              | e :: rest -> (
                  match e.edesc with
                  | Err_ctor v -> (
                      match infer v with
                      | Some t -> Some t
                      | None -> first_err rest)
                  | _ -> first_err rest)
            in
            match first_err exprs with
            | Some err -> Some (Enum_ty (register_res ctx ok err))
            | None -> None)
        | None -> (
            match infer body with
            | Some _ as t -> t
            | None ->
                if
                  List.exists
                    (fun e ->
                       match e.edesc with
                       | None_ctor | Some_ctor _ -> true
                       | _ -> false)
                    exprs
                then
                  Some
                    (Enum_ty
                       (register_opt ctx (Prim Sa_types.I64)))
                else if
                  List.exists
                    (fun e ->
                       match e.edesc with
                       | Ok_ctor _ | Err_ctor _ -> true
                       | _ -> false)
                    exprs
                then
                  Some
                    (Enum_ty
                       (register_res ctx (Prim Sa_types.I64)
                          (Prim Sa_types.I64)))
                else None)
      in
      (* shardM2: the annotation wins over tail inference;
         with no annotation, a closure-typed expected type
         (dyn Fn coercion / annotated binding) supplies the
         result type when inference cannot name it.  A
         primitive-class mismatch between annotation and
         inferred body type is loud (integer widths coerce;
         [None]/[Err] payload defaults do not validate). *)
      let ret_ty =
        match cret' with
        | Some ann -> (
            (match (ann, ret_ty) with
             | Prim a, Some (Prim b)
               when a <> b
                    && (a = Sa_types.I1 || b = Sa_types.I1
                        || a = Sa_types.Ptr || b = Sa_types.Ptr
                        || a = Sa_types.F64 || b = Sa_types.F64
                        || a = Sa_types.F32 || b = Sa_types.F32
                        || a = Sa_types.Void
                        || b = Sa_types.Void) ->
                 err e.espan
                   (Printf.sprintf
                      "closure body has type %s, but the \
                       return annotation is %s"
                      (ty_name_of (Prim b)) (ty_name_of ann))
             | _ -> ());
            Some ann)
        | None -> (
            (* shardAA: an expected closure signature's return
               wins over tail inference, like an annotation --
               inference defaults [None] payloads to i64
               ([vec![(pos, None)]] in an [Arc<dyn Fn(..) ->
               Vec<(i64, Option<String>)>>] closure, ococrt
               media_limit Matcher), and the body rewrite then
               rejected the [None] against that default. *)
            match expected with
            | Some ty -> (
                match
                  match closure_sig_of_ty ty with
                  | Some _ as s -> s
                  | None -> boxed_dyn_sig_of_ty ty
                with
                | Some (_, r) when r <> Ty_var "__dyn_ret" ->
                    Some r
                | _ -> ret_ty)
            | None -> ret_ty)
      in
      (match ret_ty with
       | Some t -> ctx.cur_ret <- t
       | None -> ());
      let saved_dyn_ret = ctx.cur_dyn_ret in
      ctx.cur_dyn_ret <-
        (match ret_ty with
         | Some t -> closure_sig_of_ty t
         | None -> None);
      let body' =
        rewrite_expr ctx subst env' ~expected:ret_ty body
      in
      ctx.cur_ret <- saved_ret;
      ctx.cur_dyn_ret <- saved_dyn_ret;
      mk (Closure (params', cret', body'))
  | Apply (callee, args) -> (
      (* work-a 63/64: a stored dyn Fn callee ([(v[0])(x)],
         [(h.f)(x)] for [Box<dyn Fn>] fields/elements)
         dispatches through the per-signature invoke
         wrapper; a non-dyn callee in rattle compat is a
         loud error, never a silent plain call. *)
      let dyn_callee =
        match callee.edesc with
        | Closure _ -> None
        | Ident name
          when List.mem_assoc name !(ctx.closure_env)
               && not (List.mem_assoc name !(ctx.dyn_subst))
               && (match List.assoc_opt name env with
                   | Some (Closure_ty _) -> true
                   | _ -> false) ->
            (* let-bound plain fn value, not a dyn pair *)
            None
        | _ -> (
            match
              try infer_ty ctx subst env callee with _ -> None
            with
            | Some ty -> (
                match closure_sig_of_ty ty with
                | Some sig_ -> Some (sig_, 0)
                | None -> (
                    (* iter binder over [Vec<Box<dyn Fn>>]
                       carries [&Box<dyn Fn>]: one deref for
                       the borrow, one for the box *)
                    let rec strip n = function
                      | Ref_ty t | Mut_ref_ty t -> strip (n + 1) t
                      | t -> (n, t)
                    in
                    let (refs, inner) = strip 0 ty in
                    match boxed_dyn_sig_of_ty inner with
                    | Some sig_ -> Some (sig_, refs + 1)
                    | None -> None))
            | None -> None)
      in
      match dyn_callee with
      | Some ((sig_ps, _) as sig_, derefs) ->
          if List.length args <> List.length sig_ps then
            err e.espan
              (Printf.sprintf
                 "dyn Fn value expects %d arguments, got %d"
                 (List.length sig_ps) (List.length args));
          let callee' =
            rewrite_expr ctx subst env ~expected:None callee
          in
          let pair_arg =
            let rec wrap n e =
              if n <= 0 then e
              else
                wrap (n - 1) { edesc = Deref e; espan = e.espan }
            in
            wrap derefs callee'
          in
          mk
            (Call
               ( dyn_invoke_name ctx e.espan sig_,
                 { edesc = Ref pair_arg; espan = e.espan }
                 :: List.map2
                      (fun ty a ->
                         rewrite_expr ctx subst env
                           ~expected:(Some ty) a)
                      sig_ps args ))
      | None ->
      let args' =
        List.map (rewrite_expr ctx subst env ~expected:None) args
      in
      (match callee.edesc with
       | Closure (params, cret, body) ->
           let params' =
             List.map
               (fun (p : closure_param) ->
                  { p with
                    cpty =
                      Option.map (resolve_ty ctx subst e.espan) p.cpty })
               params
           in
           (* shardM2: [(|| -> Result<T, E> { ..?.. })()] --
              the annotation (else the apply expected type)
              is the body expected type and the [return]/[?]
              target; previously the body rewrote against
              the enclosing function's return type. *)
           let cret' = closure_ret_ann ctx subst e.espan cret in
           let body_expected =
             match cret' with Some _ as t -> t | None -> expected
           in
           let ptys =
             closure_param_tys ctx subst env params' (Some args')
           in
           let env' =
             List.map2
               (fun (p : closure_param) t -> (p.cpname, t))
               params' ptys
             @ env
           in
           mk
             (Apply
                ( { callee with
                    edesc =
                      Closure
                        ( params', cret',
                          with_closure_ret ctx body_expected
                            (fun () ->
                               rewrite_expr ctx subst env'
                                 ~expected:body_expected body) )
                  },
                  args' ))
       | _ ->
           if Sla_error.is_rattle_compat () then
             err e.espan
               "call target is not a dyn Fn value in the \
                slabob subset (a stored closure element/field \
                must be typed dyn Fn / Box<dyn Fn>)"
           else
             mk
               (Apply
                  ( rewrite_expr ctx subst env ~expected:None
                      callee,
                    args' ))))
  | Go_spawn _ ->
      Sla_error.error e.espan
        "go spawn survived the async transform (internal error)")))

(* Optional chaining / nullish coalescing (2026-12-24):
   both desugar here, where the receiver's [Option]
   instantiation and the step's result type are known, to a
   plain [Match_expr] over the synthetic [Option] enum, so
   the lowering (aggregate homes, move tracking, short
   circuiting) is exactly the match machinery's.  The
   receiver evaluates once as the scrutinee; the step
   template / right operand sits in one arm only. *)
and opt_match span scrut opt_name ph some_body none_body =
  let arm vname bindings body =
    { pat = { pdesc = PEnum (opt_name, vname, bindings); pspan = span };
      guard = None; body }
  in
  { edesc =
      Match_expr
        (scrut, [ arm "Some" [ ph ] some_body; arm "None" [] none_body ]);
    espan = span }

(* Source-spelling type name for chain diagnostics: the
   synthetic [Option]/[Result] enum names render back as
   [Option<T>] / [Result<T, E>]. *)
and opt_ty_name ctx = function
  | Enum_ty n -> (
      match Hashtbl.find_opt ctx.inst_info n with
      | Some ("Option", [ p ]) ->
          Printf.sprintf "Option<%s>" (opt_ty_name ctx p)
      | Some ("Result", [ t; e ]) ->
          Printf.sprintf "Result<%s, %s>" (opt_ty_name ctx t)
            (opt_ty_name ctx e)
      | Some (name, args) ->
          Printf.sprintf "%s<%s>" name
            (String.concat ", " (List.map (opt_ty_name ctx) args))
      | None -> n)
  | Array_ty (elem, n) ->
      Printf.sprintf "[%s; %d]" (opt_ty_name ctx elem) n
  | Vec_ty t -> Printf.sprintf "Vec<%s>" (opt_ty_name ctx t)
  | Box_ty t -> Printf.sprintf "Box<%s>" (opt_ty_name ctx t)
  | Refcell_ty t -> Printf.sprintf "RefCell<%s>" (opt_ty_name ctx t)
  | Slice_ty t -> Printf.sprintf "&[%s]" (opt_ty_name ctx t)
  | Ref_ty t -> Printf.sprintf "&%s" (opt_ty_name ctx t)
  | Iter_ty t -> Printf.sprintf "Iter<%s>" (opt_ty_name ctx t)
  | t -> ty_name_of t

and opt_receiver ctx subst env (e : expr) recv' what =
  if ctx.user_option then
    err e.espan
      (Printf.sprintf
         "%s needs the builtin Option surface; this program \
          declares its own type Option (construct and match \
          it explicitly)"
         what);
  match infer_ty ctx subst env recv' with
  | Some (Enum_ty tname as rty) -> (
      match opt_payload_of ctx rty with
      | Some payload -> (tname, payload)
      | None ->
          err e.espan
            (Printf.sprintf
               "%s requires an Option operand, got %s (there \
                is no null in sla; wrap the value in \
                Option<T>)"
               what (opt_ty_name ctx rty)))
  | Some rty ->
      err e.espan
        (Printf.sprintf
           "%s requires an Option operand, got %s (there is \
            no null in sla; wrap the value in Option<T>)"
           what (opt_ty_name ctx rty))
  | None ->
      err e.espan
        (Printf.sprintf
           "cannot infer the operand type of %s (annotate \
            the binding, e.g. let o: Option<int> = ...;)"
           what)

and rewrite_opt_chain ctx subst env expected (e : expr) recv ph template =
  (match recv.edesc with
   | None_ctor ->
       err e.espan
         "optional chaining (?.) on a bare None cannot infer \
          the payload type (annotate the receiver, e.g. let \
          o: Option<Point> = None; o?.x)"
   | _ -> ());
  let recv' = rewrite_expr ctx subst env ~expected:None recv in
  (* Generic-template validation pass: a receiver whose
     payload still mentions a type variable (or is not yet
     inferable) defers to instantiation, like a plain field
     access on a type variable does. *)
  let deferred_payload =
    if not ctx.validate then None
    else
      match infer_ty ctx subst env recv' with
      | Some rty -> (
          match opt_payload_of ctx rty with
          | Some payload when ty_mentions_ty_var payload ->
              Some payload
          | Some _ -> None
          | None -> Some (Ty_var "__optchain"))
      | None -> Some (Ty_var "__optchain")
  in
  match deferred_payload with
  | Some payload ->
      { edesc =
          Opt_chain
            ( recv', ph,
              rewrite_expr ctx subst ((ph, payload) :: env)
                ~expected:None template );
        espan = e.espan }
  | None ->
  let (opt_name, payload) =
    opt_receiver ctx subst env e recv' "optional chaining (?.)"
  in
  (match template.edesc with
   | Apply _ ->
       err e.espan
         "optional call ?.() requires a callable Option \
          payload; closures are not first-class in sla unit \
          12, so no Option payload is callable in this subset"
   | _ -> ());
  let env' = (ph, payload) :: env in
  (* An expected [Option<U>] hints the template type when
     the step alone does not determine it. *)
  let template_expected =
    match infer_ty ctx subst env' template with
    | Some _ -> None
    | None -> (
        match expected with
        | Some t -> opt_payload_of ctx t
        | None -> None)
  in
  let template' =
    rewrite_expr ctx subst env' ~expected:template_expected template
  in
  let inner_ty =
    match infer_ty ctx subst env' template' with
    | Some t -> t
    | None -> (
        match template_expected with
        | Some t -> t
        | None ->
            let step =
              match template'.edesc with
              | Field (_, f) -> Printf.sprintf "'.%s'" f
              | Method_call (_, m, _) -> Printf.sprintf "'.%s()'" m
              | Index _ -> "'[...]'"
              | Call ("__str_slice", _) -> "'[lo..hi]'"
              | _ -> "step"
            in
            err e.espan
              (Printf.sprintf
                 "cannot infer the result type of optional \
                  chain step %s on %s; the field, method, or \
                  index step must exist and have a statically \
                  known type in this subset (a plain step \
                  after ?. does not unwrap an inner Option; \
                  write ?. again)"
                 step (opt_ty_name ctx payload)))
  in
  let tail_block tail = { stmts = []; tail = Some tail } in
  let none_lit name =
    { edesc = Enum_lit (name, "None", []); espan = e.espan }
  in
  match inner_ty with
  | Prim Sa_types.Void ->
      (* A void step ([o?.push(x)]): the chain is a void
         match, usable as a statement. *)
      opt_match e.espan recv' opt_name ph
        { stmts =
            [ { sdesc = Expr_stmt template'; sspan = e.espan } ];
          tail = None }
        { stmts = []; tail = None }
  | t when opt_payload_of ctx t <> None ->
      (* Flattening: a step that already yields an [Option]
         is the chain result, not [Option<Option<_>>]. *)
      let result_name =
        match t with Enum_ty n -> n | _ -> opt_name
      in
      opt_match e.espan recv' opt_name ph (tail_block template')
        (tail_block (none_lit result_name))
  | t ->
      let result_name = register_opt ctx t in
      opt_match e.espan recv' opt_name ph
        (tail_block
           { edesc =
               Enum_lit (result_name, "Some", [ ("0", template') ]);
             espan = e.espan })
        (tail_block (none_lit result_name))

and rewrite_nullish ctx subst env expected (e : expr) lhs rhs =
  (* A bare [None]/[Some] left operand takes its [Option]
     type from the right operand or the expected type:
     [None ?? p], [let x: i32 = None ?? 5]. *)
  let lhs_expected =
    match lhs.edesc with
    | None_ctor | Some_ctor _ -> (
        match infer_ty ctx subst env rhs with
        | Some t when opt_payload_of ctx t <> None -> Some t
        | Some t -> Some (Enum_ty (register_opt ctx t))
        | None -> (
            match expected with
            | Some t when opt_payload_of ctx t <> None -> Some t
            | Some t -> Some (Enum_ty (register_opt ctx t))
            | None -> None))
    | _ -> None
  in
  (match (lhs.edesc, lhs_expected) with
   | None_ctor, None ->
       err e.espan
         "cannot infer the payload type of None on the left \
          of ?? (annotate the binding, e.g. let x: i32 = \
          None ?? 5;)"
   | _ -> ());
  let lhs' = rewrite_expr ctx subst env ~expected:lhs_expected lhs in
  let deferred =
    ctx.validate
    &&
    match infer_ty ctx subst env lhs' with
    | Some lty -> (
        match opt_payload_of ctx lty with
        | Some payload -> ty_mentions_ty_var payload
        | None -> true)
    | None -> true
  in
  if deferred then
    { edesc =
        Nullish
          (lhs', rewrite_expr ctx subst env ~expected:None rhs);
      espan = e.espan }
  else
  let (opt_name, payload) =
    opt_receiver ctx subst env e lhs' "nullish coalescing (??)"
  in
  let lhs_ty = Enum_ty opt_name in
  (* [rhs : Option<T>] keeps the result an [Option<T>];
     any other [rhs] is the [T] default.  [Some]/[None]
     right operands are the [Option] form by construction. *)
  let option_form =
    match rhs.edesc with
    | None_ctor | Some_ctor _ -> true
    | _ -> (
        match infer_ty ctx subst env rhs with
        | Some t -> t = lhs_ty
        | None -> false)
  in
  let rhs' =
    rewrite_expr ctx subst env
      ~expected:(Some (if option_form then lhs_ty else payload))
      rhs
  in
  let ph = Printf.sprintf "__sla_nullish#%d" e.espan.Sla_error.start in
  let some_tail =
    if option_form then
      { edesc =
          Enum_lit
            ( opt_name, "Some",
              [ ("0", { edesc = Ident ph; espan = e.espan }) ] );
        espan = e.espan }
    else { edesc = Ident ph; espan = e.espan }
  in
  opt_match e.espan lhs' opt_name ph
    { stmts = []; tail = Some some_tail }
    { stmts = []; tail = Some rhs' }


and bt_self_arg span (f : func_decl) recv recv_ty =
  match f.params with
  | [] -> recv
  | (p : param) :: _ -> (
      match (p.pty, recv_ty) with
      | Ref_ty (Vec_ty _), Vec_ty _ ->
          { edesc = Ref recv; espan = span }
      | Ref_ty (Vec_ty _), (Ref_ty (Vec_ty _) | Mut_ref_ty (Vec_ty _)) ->
          recv
      | Mut_ref_ty (Vec_ty _), Vec_ty _ ->
          { edesc = Ref_mut recv; espan = span }
      | Mut_ref_ty (Vec_ty _), Mut_ref_ty (Vec_ty _) -> recv
      | Mut_ref_ty (Vec_ty _), Ref_ty (Vec_ty _) ->
          err span
            "cannot borrow a &Vec receiver as &mut for this              trait method (slabob P0-E: &mut self needs a              mutable receiver place)"
      | Slice_ty _, Slice_ty _ -> recv
      | Slice_ty _, (Vec_ty _ | Array_ty _ | Ref_ty (Vec_ty _)
                    | Mut_ref_ty (Vec_ty _)
                    | Ref_ty (Array_ty _) | Mut_ref_ty (Array_ty _)) ->
          { edesc =
              Call
                ( "__str_slice",
                  [ recv;
                    { edesc = Int_lit ("0", None); espan = span };
                    { edesc = Method_call (recv, "len", []);
                      espan = span } ] );
            espan = span }
      | Vec_ty _, (Box_ty (Vec_ty _) | Rc_ty (_, Vec_ty _)
                  | Refcell_ty (Vec_ty _)) ->
          (* slabob bob-feed: [Arc<Vec<Rest>>] receiver
             auto-derefs to the [Vec] trait impl. *)
          { edesc = Deref recv; espan = span }
      | Ref_ty (Vec_ty _), (Box_ty (Vec_ty _)
                           | Rc_ty (_, Vec_ty _)
                           | Refcell_ty (Vec_ty _)) ->
          { edesc =
              Ref { edesc = Deref recv; espan = span };
            espan = span }
      | Mut_ref_ty (Vec_ty _), (Box_ty (Vec_ty _)
                               | Rc_ty (_, Vec_ty _)
                               | Refcell_ty (Vec_ty _)) ->
          { edesc =
              Ref_mut { edesc = Deref recv; espan = span };
            espan = span }
      | Ref_ty t, (Box_ty t' | Rc_ty (_, t') | Refcell_ty t')
        when t = t' ->
          { edesc =
              Ref { edesc = Deref recv; espan = span };
            espan = span }
      | Mut_ref_ty t, (Box_ty t' | Rc_ty (_, t') | Refcell_ty t')
        when t = t' ->
          { edesc =
              Ref_mut { edesc = Deref recv; espan = span };
            espan = span }
      | Prim Sa_types.Ptr, (Box_ty (Prim Sa_types.Ptr)
                           | Rc_ty (_, Prim Sa_types.Ptr)) ->
          { edesc = Deref recv; espan = span }
      | Prim Sa_types.Ptr, Prim Sa_types.Ptr
        when String.length f.fname >= 9
             && (let i = ref 0 in
                 let found = ref false in
                 while !i + 9 <= String.length f.fname do
                   if String.sub f.fname !i 9 = "_bt_3_Ref" then
                     found := true;
                   i := !i + 1
                 done;
                 !found) ->
          (* [&str] impl self: borrow via [as_str] so a
             [String] field/binding receiver is not moved
             by the by-value self parameter (bob
             [m.mat.name] in words! twice). *)
          { edesc = Method_call (recv, "as_str", []);
            espan = span }
      | Prim Sa_types.Ptr, Prim Sa_types.Ptr -> recv
      | Vec_ty _, Ref_ty (Vec_ty _) -> { edesc = Deref recv; espan = span }
      | Ref_ty t, (Ref_ty _ | Mut_ref_ty _) when t = recv_ty ->
          { edesc = Ref recv; espan = span }
      | Ref_ty _, (Ref_ty _ | Mut_ref_ty _) -> recv
      | Ref_ty _, _ -> { edesc = Ref recv; espan = span }
      | Mut_ref_ty _, Ref_ty _ ->
          err span "cannot borrow a readonly receiver as &mut for this trait method"
      | Mut_ref_ty t, Mut_ref_ty _ when t = recv_ty ->
          { edesc = Ref_mut recv; espan = span }
      | Mut_ref_ty _, Mut_ref_ty _ -> recv
      | Mut_ref_ty _, _ -> { edesc = Ref_mut recv; espan = span }
      | Prim Sa_types.Ptr, Ref_ty (Prim Sa_types.Ptr) ->
          { edesc = Deref recv; espan = span }
      | _ -> recv)

and coerce_deref_arg ctx subst env expected (a : expr) =
  match expected with
  | Ref_ty b -> (
      match infer_ty ctx subst env a with
      | Some aty when aty <> expected ->
          (* slabob r9q: count every pointer layer to the
             pointee, borrow layers included -- a [&mut
             Box<Mesh>] iterator binder against [&Mesh]
             needs [**p], not [*p] (bob csg.rt union_all
             [all.take(p)]).  Only fire when a smart-pointer
             layer is present, so a plain [&Mesh] is left
             alone. *)
          let rec layers = function
            | Rc_ty (_, t) | Box_ty t ->
                let (n, smart) = layers t in
                (n + 1, smart + 1)
            | Ref_ty t | Mut_ref_ty t ->
                let (n, smart) = layers t in
                (n + 1, smart)
            | t -> if t = b then (0, 0) else (-100, 0)
          in
          let (n, smart) = layers aty in
          if n > 0 && smart > 0 then
            let rec wrap i e =
              if i = 0 then e
              else
                wrap (i - 1)
                  { edesc = Deref e; espan = a.espan }
            in
            { edesc = Ref (wrap n a); espan = a.espan }
          else a
      | _ -> a)
  | _ -> a

(* slabob r8c-b: Deref coercion against a borrow parameter
   ([eval(x)] with [x: Box<Expr>] against [&Expr], bob
   lang.rt; [f(&box)] likewise): materialise [&*x] /
   [&mut *x] through the Box/Rc layers.  An argument
   already at the pointee type, or a plain by-value
   parameter, is untouched. *)
and coerce_deref_param ctx subst env (p : param) (a : expr) =
  if not (p.pref || p.pmut) then a
  else if
    p.pstr
    && (let rec has_rc = function
          | Rc_ty _ -> true
          | Box_ty t | Refcell_ty t | Ref_ty t | Mut_ref_ty t ->
              has_rc t
          | _ -> false
        in
        match infer_ty ctx subst env a with
        | Some aty -> has_rc aty
        | None -> false)
  then
    (* [Rc<String>] does not deref-coerce to [&str] in the
       paired compatibility gate; [Box<String>] does. *)
    a
  else if
    (match a.edesc with Ref_mut _ -> true | _ -> false)
    && not p.pmut
  then
    (* An explicit [&mut place] against a readonly borrow
       parameter is not downgraded through deref coercion;
       only a mutable-borrow binder value may reborrow. *)
    a
  else
    match infer_ty ctx subst env a with
    | Some aty ->
        (* r9q: total pointer layers (see coerce_deref_arg);
           a syntactic [&place] already supplies its borrow
           layer through [inner], so it is not wrapped again. *)
        let rec layers = function
          | Rc_ty (_, t) | Box_ty t ->
              let (n, smart) = layers t in
              (n + 1, smart + 1)
          | Ref_ty t | Mut_ref_ty t ->
              let (n, smart) = layers t in
              (n + 1, smart)
          | t -> if t = p.pty then (0, 0) else (-100, 0)
        in
        let (total, smart) = layers aty in
        let stripped =
          match a.edesc with Ref _ | Ref_mut _ -> 1 | _ -> 0
        in
        let n = total - stripped in
        if n <= 0 || smart <= 0 then a
        else begin
          let inner =
            match a.edesc with
            | Ref place | Ref_mut place -> place
            | _ -> a
          in
          let rec wrap i e =
            if i = 0 then e
            else
              wrap (i - 1) { edesc = Deref e; espan = a.espan }
          in
          let place = wrap n inner in
          { edesc = (if p.pmut then Ref_mut place else Ref place);
            espan = a.espan }
        end
    | None -> a

and bt_dispatch ctx subst env (e : expr) recv mname args trait_filter =
  match
    (* slabob bob-feed: a [&T] parameter's env type is the
       pointee, so restore the borrow wrapper before shape
       matching ([impl Piece for &std::io::Error] dispatched
       from [e.put_to(..)] with [e: &Error], bob cli.rt). *)
    try_into_source_ty ctx recv (infer_ty ctx subst env recv)
  with
  | Some recv_ty
    when not
           (List.mem mname
              [ "len"; "is_empty"; "push"; "pop"; "get"; "get_mut";
                "first"; "last"; "front"; "back"; "front_mut"; "back_mut"; "clone"; "iter"; "contains";
                "clear"; "truncate"; "resize"; "extend"; "sort";
                "remove"; "insert"; "as_slice"; "as_mut_slice";
                "as_ptr"; "as_mut_ptr"; "as_bytes"; "capacity"; "reserve";
                  "reserve_exact"; "try_reserve";
                  "try_reserve_exact" ]) -> (
      let recv_ty = bt_receiver_ty ctx recv recv_ty in
      match
        (* slabob bob-feed: an owned struct/enum receiver
           auto-refs to an [impl Trait for &T] template when
           the type itself has no such method (Rust autoref;
           an own method keeps priority). *)
        match recv_ty with
        | Struct_ty n | Enum_ty n
          when slabob_user_method ctx n mname = None ->
            bt_candidate ctx e.espan (Ref_ty recv_ty) mname
              trait_filter
        | Struct_ty _ | Enum_ty _ -> None
        | Prim _ -> (
            match bt_candidate ctx e.espan recv_ty mname trait_filter with
            | Some _ as hit -> hit
            | None -> (
                (* [0xC0.plus(v)] (bob export.rt): an integer
                   literal receiver adopts the argument's
                   integer type for trait dispatch. *)
                match recv.edesc with
                | Int_lit (_, None) ->
                    List.find_map
                      (fun a ->
                         match infer_ty ctx subst env a with
                         | Some (Prim t)
                           when t <> Sa_types.Ptr
                                && t <> Sa_types.I1 ->
                             bt_candidate ctx e.espan (Prim t)
                               mname trait_filter
                         | _ -> None)
                      args
                | _ -> None))
        | _ -> bt_candidate ctx e.espan recv_ty mname trait_filter
      with
      | Some f ->
          let self_arg = bt_self_arg e.espan f recv recv_ty in
          let all_args = self_arg :: args in
          if List.length all_args <> List.length f.params then
            err e.espan
              (Printf.sprintf
                 "trait method '%s' expects %d argument(s), got %d"
                 mname
                 (List.length f.params - 1)
                 (List.length args));
          let (call_name, params) =
            if f.ftparams = [] then (f.fname, f.params)
            else begin
              let targs =
                infer_generic_targs ctx subst env e f.fname all_args
              in
              let mangled = instantiate_fn ctx e.espan f.fname targs in
              let inst =
                match Hashtbl.find_opt ctx.fn_sigs mangled with
                | Some inst -> inst
                | None ->
                    err e.espan
                      "internal: generic instantiation missing"
              in
              (mangled, inst.params)
            end
          in
          let args' =
            List.map2
              (fun (p : param) a ->
                 rewrite_expr ctx subst env ~expected:(Some (param_expected_ty p))
                   (coerce_deref_arg ctx subst env p.pty a))
              params all_args
          in
          Some { edesc = Call (call_name, args'); espan = e.espan }
      | None -> None)
  | _ -> None

(* slabob r9f: [span_mut(lo, hi)] element-range place borrow
   (the [at_mut] precedent, one range wide): the call becomes
   a bounds-checked zero-copy slice view of the receiver
   place, so element writes through it land in the receiver
   and no [&mut] return value ever exists.  The view itself
   is the plain (ptr, len) slice pair -- view mutability and
   the borrow lifetime are not modelled, hence the explicit
   downgrade warning at the call site; the trait/impl
   declaration and any user-struct [span_mut] stay frozen,
   and a [&mut [T]] return/field declaration still rejects
   under the unified &mut rule.  [lo]/[hi] evaluate once
   into synthetic lets; the receiver must be a place (the
   callers check) because it is named for both the length
   check and the view. *)
and span_mut_place_expr ctx subst env (e : expr) recv lo hi =
  Sla_error.warn e.espan
    "mutable element-range place borrow (span_mut / \
     chunks_mut / chunks_exact_mut chunk) is inlined in \
     the slabob subset (writes land in the receiver; view \
     mutability and borrow lifetime are not modelled, \
     proof omitted)";
  let recv' = rewrite_expr ctx subst env ~expected:None recv in
  let lo' =
    rewrite_expr ctx subst env
      ~expected:(Some (Prim Sa_types.U64)) lo
  in
  let hi' =
    rewrite_expr ctx subst env
      ~expected:(Some (Prim Sa_types.U64)) hi
  in
  let loname =
    Printf.sprintf "__sla_span_mut_lo%d" e.espan.Sla_error.start
  in
  let hiname =
    Printf.sprintf "__sla_span_mut_hi%d" e.espan.Sla_error.start
  in
  let ident name = { edesc = Ident name; espan = e.espan } in
  let len_expr =
    { edesc = Method_call (recv', "len", []); espan = e.espan }
  in
  let cond =
    { edesc =
        Binary
          ( And,
            { edesc = Binary (Le, ident loname, ident hiname);
              espan = e.espan },
            { edesc = Binary (Le, ident hiname, len_expr);
              espan = e.espan } );
      espan = e.espan }
  in
  let guard =
    { sdesc =
        Expr_stmt
          { edesc =
              If_expr
                ( { edesc = Unary (Not, cond); espan = e.espan },
                  { stmts = [];
                    tail =
                      Some
                        { edesc =
                            Call
                              ( "panic",
                                [ { edesc =
                                      String_lit
                                        "index out of range";
                                    espan = e.espan } ] );
                          espan = e.espan } },
                  None );
            espan = e.espan };
      sspan = e.espan }
  in
  { edesc =
      Unsafe_expr
        { stmts =
            [ { sdesc =
                  Let (loname, Some (Prim Sa_types.U64), lo');
                sspan = e.espan };
              { sdesc =
                  Let (hiname, Some (Prim Sa_types.U64), hi');
                sspan = e.espan };
              guard ];
          tail =
            Some
              { edesc =
                  Call
                    ( "__str_slice",
                      [ recv'; ident loname; ident hiname ] );
                espan = e.espan } };
    espan = e.espan }

and span_mut_recv_ok ctx subst env recv =
  Sla_error.is_rattle_compat ()
  && (match recv.edesc with
      | Ident _ | Field _ | Index _ | Deref _ -> true
      | _ -> false)
  && (match infer_ty ctx subst env recv with
      | Some ty ->
          let rec indexable = function
            | Vec_ty _ | Array_ty _ | Slice_ty _ -> true
            | Ref_ty t | Mut_ref_ty t -> indexable t
            | _ -> false
          in
          indexable ty
      | None -> false)

and rewrite_method_call ?(expected : ty option) ctx subst env
    (e : expr) recv mname args =
  match bi_iter_value_rewrite ctx subst env e recv mname args with
  | Some e' -> rewrite_expr ctx subst env ~expected e'
  | None ->
  let mk edesc = { edesc; espan = e.espan } in
  (* shardAW: [Option::into_iter] (rt_option_to_list)
     materialises the zero-or-one element Vec and iterates
     that. *)
  let opt_into_iter =
    if
      Sla_error.is_rattle_compat () && mname = "into_iter"
      && args = []
    then
      match infer_ty ctx subst env recv with
      | Some ty -> opt_payload_of ctx ty
      | None -> None
    else None
  in
  match opt_into_iter with
  | Some payload ->
      let ident name = { edesc = Ident name; espan = e.espan } in
      let stmt sdesc = { sdesc; sspan = e.espan } in
      let vec_new =
        { edesc = Assoc_call ("Vec", "new", []); espan = e.espan }
      in
      let block =
        { stmts =
            [ stmt
                (Let
                   ( "__sla_opt_vec", Some (Vec_ty payload),
                     vec_new ));
              stmt
                (Expr_stmt
                   { edesc =
                       Match_expr
                         ( recv,
                           [ { pat =
                                 { pdesc =
                                     PSome [ "__sla_opt_v" ];
                                   pspan = e.espan };
                               guard = None;
                               body =
                                 { stmts =
                                     [ stmt
                                         (Expr_stmt
                                            { edesc =
                                                Method_call
                                                  ( ident
                                                      "__sla_opt_vec",
                                                    "push",
                                                    [ ident
                                                        "__sla_opt_v" ] );
                                              espan = e.espan }) ];
                                   tail = None } };
                             { pat =
                                 { pdesc = PNone;
                                   pspan = e.espan };
                               guard = None;
                               body =
                                 { stmts = []; tail = None } } ] );
                     espan = e.espan }) ];
          tail = Some (ident "__sla_opt_vec") }
      in
      rewrite_expr ctx subst env ~expected
        (mk
           (Method_call
              ( { edesc = Unsafe_expr block; espan = e.espan },
                "into_iter", [] )))
  | None -> (
  (* shardAW: [HashMap::iter] (rt_hashtbl_fold) snapshots
     the keys and pairs each with a cloned value lookup;
     iteration order is the keys snapshot order, like
     [keys()].  Receiver must be a place (it is read for
     both the snapshot and the lookups). *)
  let map_iter =
    if
      Sla_error.is_rattle_compat ()
      && (mname = "iter" || mname = "into_iter") && args = []
      && (match recv.edesc with
          | Ident _ | Field _ | Index _ | Deref _ -> true
          | _ -> false)
    then
      match infer_ty ctx subst env recv with
      | Some (Map_ty (_, key, valty))
      | Some (Ref_ty (Map_ty (_, key, valty)))
      | Some (Mut_ref_ty (Map_ty (_, key, valty))) ->
          let kty =
            match !key with
            | Some k -> ty_of_coll_key k
            | None -> (
                match map_key_var_of key with
                | Some v ->
                    resolve_ty ctx subst e.espan (Ty_var v)
                | None -> Prim Sa_types.Ptr)
          in
          Some (kty, coll_val_ty key valty, !valty <> None)
      | _ -> None
    else None
  in
  match map_iter with
  | Some (kty, vty, aggregate_val) ->
      let ident name = { edesc = Ident name; espan = e.espan } in
      let pair_name = register_pair ctx kty vty in
      let closure =
        { edesc =
            Closure
              ( [ { cpname = "__sla_map_iter_k";
                    cpty = Some kty } ],
                Some (Struct_ty pair_name),
                { edesc =
                    Struct_lit
                      ( pair_name,
                        [ ("0", ident "__sla_map_iter_k");
                          ( "1",
                            { edesc =
                                Method_call
                                  ( { edesc =
                                        Method_call
                                          ( { edesc =
                                                Method_call
                                                  ( recv, "get",
                                                    [ { edesc =
                                                          Ref
                                                            (ident
                                                               "__sla_map_iter_k");
                                                        espan =
                                                          e.espan } ] );
                                              espan = e.espan },
                                            (if aggregate_val then
                                               "cloned"
                                             else "copied"),
                                            [] );
                                      espan = e.espan },
                                    (if aggregate_val then
                                       "unwrap"
                                     else "unwrap_or_default"),
                                    [] );
                              espan = e.espan } ) ],
                        None );
                  espan = e.espan } );
          espan = e.espan }
      in
      (* shardBI: materialise the pairs once
         ([collect().into_iter()]) so the result is an
         ordinary Vec iterator descriptor: a second
         adaptor ([m.iter().map(..)]), a let-bound
         [next()], [enumerate]/[rev]/[skip] and friends
         all ride the descriptor surface instead of
         hitting the map-spine [Vec has no method]
         wall.  The snapshot is taken at [iter()] time
         (keys and values together), where the AW spine
         read values at consumption; mutating the map
         between [iter()] and consumption is outside
         the borrow surface either way. *)
      rewrite_expr ctx subst env ~expected
        (mk
           (Method_call
              ( { edesc =
                    Method_call
                      ( { edesc =
                            Method_call
                              ( { edesc =
                                    Method_call
                                      ( { edesc =
                                            Method_call
                                              ( recv, "keys",
                                                [] );
                                          espan = e.espan },
                                        "into_iter", [] );
                                  espan = e.espan },
                                "map", [ closure ] );
                          espan = e.espan },
                        "collect", [] );
                  espan = e.espan },
                "into_iter", [] )))
  | None -> (
  (* shardAW: [place[lo..hi].copy_from_slice(src)]
     (rt_bytes_blit_string) writes through the place's
     slots; the slice view of a [Vec<u8>] is a packed copy,
     so the generic slice lowering wrote into the copy and
     the blit was lost. *)
  let range_copy =
    match (mname, args, recv.edesc) with
    | "copy_from_slice", [ src ],
      Call ("__str_slice", coll :: lo :: rest)
      when Sla_error.is_rattle_compat ()
           && (match coll.edesc with
               | Ident _ | Field _ | Index _ | Deref _ -> true
               | _ -> false)
           && (match infer_ty ctx subst env coll with
               | Some (Vec_ty _)
               | Some (Ref_ty (Vec_ty _))
               | Some (Mut_ref_ty (Vec_ty _))
               | Some (Array_ty _)
               | Some (Ref_ty (Array_ty _))
               | Some (Mut_ref_ty (Array_ty _)) ->
                   true
               | _ -> false) ->
        Some (coll, lo, (match rest with [ hi ] -> Some hi | _ -> None), src)
    | _ -> None
  in
  match range_copy with
  | Some (coll, lo, hi, src) ->
      incr ctx.cfs_counter;
      let sfx = "_" ^ string_of_int !(ctx.cfs_counter) in
      let ident name = { edesc = Ident (name ^ sfx); espan = e.espan } in
      let stmt sdesc = { sdesc; sspan = e.espan } in
      let bin op a b = { edesc = Binary (op, a, b); espan = e.espan } in
      let int_lit n =
        { edesc = Int_lit (string_of_int n, None); espan = e.espan }
      in
      let len_check =
        match hi with
        | Some _hi ->
            [ stmt
                (Expr_stmt
                   { edesc =
                       If_expr
                         ( bin Ne
                             (bin Sub (ident "__cfs_hi")
                                (ident "__cfs_lo"))
                             (ident "__cfs_n"),
                           { stmts =
                               [ stmt
                                   (Expr_stmt
                                      { edesc =
                                          Call
                                            ( "panic",
                                              [ { edesc =
                                                    String_lit
                                                      "copy_from_slice length mismatch";
                                                  espan = e.espan } ] );
                                        espan = e.espan }) ];
                             tail = None },
                           None );
                     espan = e.espan }) ]
        | None -> []
      in
      let block =
        { stmts =
            [ stmt (Let ("__cfs_src" ^ sfx, None, src));
              stmt
                (Let
                   ( "__cfs_lo" ^ sfx, None,
                     { edesc = Cast (lo, Prim Sa_types.U64);
                       espan = e.espan } )) ]
            @ (match hi with
               | Some hi ->
                   [ stmt
                       (Let
                          ( "__cfs_hi" ^ sfx, None,
                            { edesc =
                                Cast (hi, Prim Sa_types.U64);
                              espan = e.espan } )) ]
               | None -> [])
            @ [ stmt
                  (Let
                     ( "__cfs_n" ^ sfx, None,
                       { edesc =
                           Method_call
                             (ident "__cfs_src", "len", []);
                         espan = e.espan } )) ]
            @ len_check
            @ [ stmt
                  (Let
                     ( "__cfs_i" ^ sfx, Some (Prim Sa_types.U64),
                       int_lit 0 ));
                stmt
                  (While
                     ( bin Lt (ident "__cfs_i")
                         (ident "__cfs_n"),
                       { stmts =
                           [ stmt
                               (Place_assign
                                  ( { edesc =
                                        Index
                                          ( coll,
                                            bin Add
                                              (ident "__cfs_lo")
                                              (ident "__cfs_i") );
                                      espan = e.espan },
                                    None,
                                    { edesc =
                                        Index
                                          ( ident "__cfs_src",
                                            ident "__cfs_i" );
                                      espan = e.espan } ));
                             stmt
                               (Place_assign
                                  ( ident "__cfs_i", Some Add,
                                    int_lit 1 )) ];
                         tail = None } )) ];
          tail = None }
      in
      rewrite_expr ctx subst env ~expected
        (mk (Unsafe_expr block))
  | None -> (
  (* shardAA: map entry API passthrough (ococrt media_limit
     set_session): [m.entry(k).or_insert_with(HashMap::new)]
     -- the default fn item must stay an [Assoc_call] for
     lowering's fused entry dispatch, not be coerced to a
     one-parameter closure by the generic method-arg
     rewrite. *)
  if
    Sla_error.is_rattle_compat ()
    && (match (recv.edesc, mname) with
        | Method_call (_, "entry", [ _ ]),
          ("or_insert_with" | "or_insert" | "or_default") ->
            true
        | _ -> false)
  then
    mk
      (Method_call
         ( rewrite_expr ctx subst env ~expected:None recv,
           mname,
           List.map
             (rewrite_expr ctx subst env ~expected:None)
             args ))
  else
  (* slabob r8c-b: [scope.spawn_with_stack(stack, move || f())]
     / [scope.spawn(move || f())] inside the serial
     [thread::scope] downgrade runs the closure immediately
     on the current thread (captures read/write the live
     places, which is exactly the serial semantics); the
     stack argument is evaluated and discarded, and the
     result is a dummy handle word (a [.join()] on it stays
     loud). *)
  let scope_spawn =
    match (mname, args) with
    | ("spawn_with_stack" | "spawn"), _
      when Sla_error.is_rattle_compat ()
           && (match infer_ty ctx subst env recv with
               | Some (Struct_ty "__SlaThreadScope") -> true
               | _ -> false) -> (
        match (mname, args) with
        | "spawn_with_stack", [ stack; clo ] -> Some (Some stack, clo)
        | "spawn", [ clo ] -> Some (None, clo)
        | _ ->
            err e.espan
              (Printf.sprintf
                 "scope.%s argument count in the slabob subset"
                 mname))
    | _ -> None
  in
  match scope_spawn with
  | Some (stack, clo) -> (
      match clo.edesc with
      | Closure ([], cret, body) ->
          let stack_stmts =
            match stack with
            | Some s ->
                [ { sdesc =
                      Expr_stmt
                        (rewrite_expr ctx subst env ~expected:None s);
                    sspan = e.espan } ]
            | None -> []
          in
          let cret' = closure_ret_ann ctx subst e.espan cret in
          let body' =
            with_closure_ret ctx cret' (fun () ->
                rewrite_expr ctx subst env ~expected:cret' body)
          in
          mk
            (Unsafe_expr
               { stmts =
                   stack_stmts
                   @ [ { sdesc = Expr_stmt body'; sspan = e.espan } ];
                 tail =
                   Some
                     { edesc = Int_lit ("0", None);
                       espan = e.espan } })
      | Closure _ ->
          err e.espan
            "scope spawn closure takes no parameters in the \
             slabob subset"
      | _ ->
          err e.espan
            "scope spawn takes a closure literal in the \
             slabob subset (recorded blocker)")
  | None -> (
  (* shardAD (L6): [str::replace(from, to)] over the
     prelude [__sla_str_replace]; [from] may be a [char],
     a [&str], or a char-array literal (sequential passes,
     exact when [to] contains none of the pattern chars,
     as at every ococrt site). *)
  let str_replace =
    match (mname, args) with
    | "replace", [ a; b ]
      when Sla_error.is_rattle_compat ()
           && (match infer_ty ctx subst env recv with
               | Some
                   ( Prim Sa_types.Ptr
                   | Ref_ty (Prim Sa_types.Ptr)
                   | Mut_ref_ty (Prim Sa_types.Ptr) ) ->
                   true
               | _ -> false) ->
        Some (a, b)
    | _ -> None
  in
  match str_replace with
  | Some (a, b) ->
      let recv' = rewrite_expr ctx subst env ~expected:None recv in
      let b' = rewrite_expr ctx subst env ~expected:None b in
      let one acc from =
        { edesc = Call ("__sla_str_replace", [ acc; from; b' ]);
          espan = e.espan }
      in
      (match a.edesc with
       | Array_lit elems ->
           List.fold_left
             (fun acc el ->
                one acc
                  { edesc =
                      Call
                        ( "__sla_char_str",
                          [ rewrite_expr ctx subst env
                              ~expected:None el ] );
                    espan = e.espan })
             recv' elems
       | _ -> (
           match infer_ty ctx subst env a with
           | Some (Prim Sa_types.U32) ->
               one recv'
                 { edesc =
                     Call
                       ( "__sla_char_str",
                         [ rewrite_expr ctx subst env
                             ~expected:None a ] );
                   espan = e.espan }
           | _ ->
               one recv'
                 (rewrite_expr ctx subst env ~expected:None a)))
  | None -> (
  (* shardAD (L6): [Cow<str>::into_owned] where the Cow is
     modelled as an owned [String] ([from_utf8_lossy]
     above) is the identity. *)
  let cow_into_owned =
    mname = "into_owned" && args = []
    && Sla_error.is_rattle_compat ()
    && (match infer_ty ctx subst env recv with
        | Some (Prim Sa_types.Ptr) -> true
        | _ -> false)
  in
  if cow_into_owned then
    rewrite_expr ctx subst env ~expected recv
  else (
  (* shardAP: bare [str::parse()] (254 sites in ococrt,
     goal [as_float] [raw.parse().ok()]) desugars to the
     translator's parse helper for the target type named
     by the expected [Result<T, _>]; combinator parents
     ([.ok()], [.unwrap()], [.unwrap_or()], [?]) supply
     that expected type from their own.  The translator
     emits every scalar parse helper when a bare parse is
     present.  A user [parse] method on a non-string
     receiver, or a target the expected type does not
     name, falls through and stays loud. *)
  let bare_parse =
    match (mname, args, expected) with
    | "parse", [], Some exp
      when Sla_error.is_rattle_compat ()
           && (match infer_ty ctx subst env recv with
               | Some
                   ( Prim Sa_types.Ptr
                   | Ref_ty (Prim Sa_types.Ptr)
                   | Mut_ref_ty (Prim Sa_types.Ptr) ) ->
                   true
               | _ -> false) -> (
        match res_payloads_of ctx exp with
        | Some (Prim t, _) -> (
            match t with
            | Sa_types.I64 | Sa_types.I32 | Sa_types.I16
            | Sa_types.I8 ->
                Some ("__rt2sa_parse_i64", Prim Sa_types.I64)
            | Sa_types.U64 | Sa_types.U32 | Sa_types.U16
            | Sa_types.U8 ->
                Some ("__rt2sa_parse_u64", Prim Sa_types.U64)
            | Sa_types.F64 | Sa_types.F32 ->
                Some ("__rt2sa_parse_f64", Prim Sa_types.F64)
            | Sa_types.I1 ->
                Some ("__rt2sa_parse_bool", Prim Sa_types.I1)
            | _ -> None)
        | Some (Struct_ty "__Rt2saIpAddr", _) ->
            Some
              ( "__rt2sa_parse_ipaddr",
                Struct_ty "__Rt2saIpAddr" )
        | _ -> None)
    | _ -> None
  in
  match bare_parse with
  | Some (helper, ok_ty) ->
      ignore (register_res ctx ok_ty (Prim Sa_types.I64));
      mk
        (Call
           ( helper,
             [ rewrite_expr ctx subst env ~expected:None recv ] ))
  | None -> (
  (* shardAP: [[String; N].join(sep)] (goal judge_prompt
     array-literal join; 39 [join] sites in ococrt) desugars
     through [to_vec] into the modelled [Vec<String>.join].
     Slice join stays loud: [to_vec] over a [String] slice
     copies elements at the wrong stride (probe p8c). *)
  let array_join =
    mname = "join" && List.length args = 1
    && Sla_error.is_rattle_compat ()
    && (match infer_ty ctx subst env recv with
        | Some
            ( Array_ty (Prim Sa_types.Ptr, _)
            | Ref_ty (Array_ty (Prim Sa_types.Ptr, _))
            | Mut_ref_ty (Array_ty (Prim Sa_types.Ptr, _)) ) ->
            true
        | _ -> false)
  in
  if array_join then
    rewrite_expr ctx subst env ~expected
      (mk
         (Method_call
            ( { edesc = Method_call (recv, "to_vec", []);
                espan = e.espan },
              "join", args )))
  else (
  (* shardAD (L6): [str::repeat(n)] (93 sites in ococrt,
     mostly [" ".repeat(indent)] in json pretty-printing)
     desugars to an append loop over the computed-string
     concat surface; receiver and count evaluate once.
     A non-positive count yields the empty string (Rust
     takes [usize], so a negative source count has already
     wrapped at its [as usize] cast before reaching here
     in well-formed code). *)
  let str_repeat =
    match (mname, args) with
    | "repeat", [ n ]
      when Sla_error.is_rattle_compat ()
           && (match infer_ty ctx subst env recv with
               | Some
                   ( Prim Sa_types.Ptr
                   | Ref_ty (Prim Sa_types.Ptr)
                   | Mut_ref_ty (Prim Sa_types.Ptr) ) ->
                   true
               | _ -> false) ->
        Some n
    | _ -> None
  in
  (* shardAO (L6 jsonc_edit): [slice.split_first()] /
     [split_last()] (117 split_first sites in ococrt) desugar
     to an emptiness if yielding [Option<(&T, &[T])>] built
     from [&recv[0]] / [&recv[1..]] (mirrored for last).
     Place receivers only (the receiver AST is read three
     times); a computed receiver falls through to the loud
     slice-method rejection.  [chunk_elem_of_ty] only accepts
     slice/Vec/array/str shapes, so a user [split_first]
     method on a struct receiver never reaches here. *)
  let split_fl =
    match (mname, args) with
    | ("split_first" | "split_last"), []
      when Sla_error.is_rattle_compat ()
           && (match recv.edesc with
               | Ident _ | Field _ | Index _ | Deref _ -> true
               | _ -> false) -> (
        match infer_ty ctx subst env recv with
        | Some ty -> (
            match chunk_elem_of_ty ty with
            | Some (elem, _) -> Some elem
            | None -> None)
        | None -> None)
    | _ -> None
  in
  (* shardAW (L5b whole json): [std::iter::repeat(x).take(n)
     .collect()] (the rt_string_make prelude shape in every
     ococrt module) desugars to a push loop when the collect
     target is a String of chars; [x] and [n] evaluate once.
     Other collect targets fall through to the loud
     qualified-trait-call blocker. *)
  let iter_repeat_collect =
    match (mname, args, recv.edesc) with
    | "collect", [],
      Method_call
        ( { edesc = Assoc_call (tname, "repeat", [ x ]); _ },
          "take", [ n ] )
      when Sla_error.is_rattle_compat ()
           && List.mem tname
                [ "std::iter"; "core::iter"; "iter" ]
           && (match expected with
               | Some (Prim Sa_types.Ptr) | None -> true
               | _ -> false) ->
        Some (x, n)
    | _ -> None
  in
  (* shardAW: iterator adaptors on the modelled [ReadDir]
     go through its [collect()] (entries are already
     materialised inside the handle, so adaptor closure
     side effects run after the directory read either way). *)
  let readdir_adaptor =
    Sla_error.is_rattle_compat ()
    && List.mem mname
         [ "map"; "filter"; "filter_map"; "flat_map"; "for_each";
           "any"; "all"; "find"; "fold"; "position"; "nth";
           "skip"; "take"; "rev"; "enumerate"; "step_by";
           "cloned"; "copied"; "flatten"; "take_while" ]
    && (match infer_ty ctx subst env recv with
        | Some (Struct_ty "__SlaFsReadDir") -> true
        | _ -> false)
  in
  let str_escape =
    Sla_error.is_rattle_compat ()
    && mname = "escape_default" && args = []
    && (match infer_ty ctx subst env recv with
        | Some
            ( Prim Sa_types.Ptr
            | Ref_ty (Prim Sa_types.Ptr)
            | Mut_ref_ty (Prim Sa_types.Ptr) ) ->
            true
        | _ -> false)
  in
  match (str_repeat, split_fl, iter_repeat_collect, readdir_adaptor, str_escape) with
  | _, _, _, _, true ->
      mk
        (Call
           ( "__sla_str_escape_default",
             [ rewrite_expr ctx subst env ~expected:None recv ] ))
  | _, _, _, true, _ ->
      rewrite_expr ctx subst env ~expected
        (mk
           (Method_call
              ( { edesc =
                    Method_call
                      ( { edesc = Method_call (recv, "collect", []);
                          espan = e.espan },
                        "into_iter", [] );
                  espan = e.espan },
                mname, args )))
  | _, _, Some (x, n), _, _ ->
      let ident name = { edesc = Ident name; espan = e.espan } in
      let stmt sdesc = { sdesc; sspan = e.espan } in
      let block =
        { stmts =
            [ stmt (Let ("__sla_repeat_x", None, x));
              stmt
                (Let
                   ( "__sla_repeat_n", None,
                     { edesc = Cast (n, Prim Sa_types.U64);
                       espan = e.espan } ));
              stmt
                (Let
                   ( "__sla_repeat_s", None,
                     { edesc = Assoc_call ("String", "new", []);
                       espan = e.espan } ));
              stmt
                (Let
                   ( "__sla_repeat_i",
                     Some (Prim Sa_types.U64),
                     { edesc = Int_lit ("0", None);
                       espan = e.espan } ));
              stmt
                (While
                   ( { edesc =
                         Binary
                           ( Lt, ident "__sla_repeat_i",
                             ident "__sla_repeat_n" );
                       espan = e.espan },
                     { stmts =
                         [ stmt
                             (Expr_stmt
                                { edesc =
                                    Method_call
                                      ( ident "__sla_repeat_s",
                                        "push",
                                        [ ident "__sla_repeat_x" ] );
                                  espan = e.espan });
                           stmt
                             (Place_assign
                                ( ident "__sla_repeat_i",
                                  Some Add,
                                  { edesc =
                                      Int_lit ("1", None);
                                    espan = e.espan } )) ];
                       tail = None } )) ];
          tail = Some (ident "__sla_repeat_s") }
      in
      rewrite_expr ctx subst env ~expected
        (mk (Unsafe_expr block))
  | Some n, _, _, _, _ ->
      (* prelude helper call: an inline append loop at each
         site pushed json pretty-printing over the fn-size
         limit (6019 > 5000 instructions). *)
      let recv' = rewrite_expr ctx subst env ~expected:None recv in
      let n' = rewrite_expr ctx subst env ~expected:None n in
      mk
        (Call
           ( "__sla_str_repeat",
             [ recv';
               { edesc = Cast (n', Prim Sa_types.U64);
                 espan = e.espan } ] ))
  | None, Some elem, None, _, _ ->
      let recv' = rewrite_expr ctx subst env ~expected:None recv in
      let pair_name =
        register_pair ctx (Ref_ty elem) (Slice_ty elem)
      in
      let opt_name = register_opt ctx (Struct_ty pair_name) in
      let int_lit n =
        { edesc = Int_lit (string_of_int n, None); espan = e.espan }
      in
      let len_e =
        { edesc = Method_call (recv', "len", []); espan = e.espan }
      in
      let last_idx =
        { edesc = Binary (Sub, len_e, int_lit 1); espan = e.espan }
      in
      let (head_idx, slice_args) =
        if mname = "split_first" then (int_lit 0, [ recv'; int_lit 1 ])
        else (last_idx, [ recv'; int_lit 0; last_idx ])
      in
      let pair =
        { edesc =
            Struct_lit
              ( pair_name,
                [ ( "0",
                    { edesc =
                        Ref
                          { edesc = Index (recv', head_idx);
                            espan = e.espan };
                      espan = e.espan } );
                  ( "1",
                    { edesc =
                        Ref
                          { edesc = Call ("__str_slice", slice_args);
                            espan = e.espan };
                      espan = e.espan } ) ],
                None );
          espan = e.espan }
      in
      mk
        (If_expr
           ( { edesc = Binary (Eq, len_e, int_lit 0); espan = e.espan },
             { stmts = [];
               tail =
                 Some
                   { edesc = Enum_lit (opt_name, "None", []);
                     espan = e.espan } },
             Some
               { stmts = [];
                 tail =
                   Some
                     { edesc =
                         Enum_lit (opt_name, "Some", [ ("0", pair) ]);
                       espan = e.espan } } ))
  | None, None, None, _, false -> (
  (* first_chunk/last_chunk desugar (slabob r9n, see
     [chunk_base_name]): bind [N] from the const turbofish
     or the expected [Option<&[T; N]>]; the match/if-let
     form supplies the expected type from the [Some]
     binder's uses.  A user [first_chunk] method on the
     receiver type wins and falls through. *)
  let chunk_desugar =
    match chunk_base_name mname with
    | None -> None
    | Some base ->
        let rty0 =
          try infer_ty ctx subst env recv with _ -> None
        in
        let user_method =
          match rty0 with
          | Some ty ->
              let rec strip = function
                | Ref_ty t | Mut_ref_ty t | Box_ty t
                | Rc_ty (_, t) ->
                    strip t
                | t -> t
              in
              (match strip ty with
               | Struct_ty tname | Enum_ty tname ->
                   slabob_user_method ctx tname base <> None
                   || bt_candidate ctx e.espan ty base None
                      <> None
               | Prim t ->
                   slabob_prim_user_method ctx t base <> None
               | _ -> false)
          | None -> false
        in
        if user_method then None else Some (base, rty0)
  in
  match chunk_desugar with
  | Some (base, rty0) ->
      if args <> [] then
        err e.espan
          (base ^ " takes no arguments in the slabob subset");
      let (elem, recv_mut) =
        match rty0 with
        | Some ty -> (
            match chunk_elem_of_ty ty with
            | Some pair -> pair
            | None ->
                err e.espan
                  (Printf.sprintf
                     "%s receiver of type %s is not a slice,                       Vec, array or str in the slabob subset"
                     base (try_into_ty_name ty)))
        | None ->
            err e.espan
              ("cannot infer the " ^ base
               ^ " receiver element type in the slabob subset")
      in
      let expected_payload =
        match expected with
        | Some ty -> opt_payload_of ctx ty
        | None -> None
      in
      let n_of_payload = function
        | Ref_ty (Array_ty (e2, n)) when not (chunk_is_mut base) ->
            if e2 <> elem then
              err e.espan
                (Printf.sprintf
                   "%s element type mismatch: receiver element                     %s, expected array element %s in the                     slabob subset"
                   base (try_into_ty_name elem)
                   (try_into_ty_name e2));
            Some n
        | Mut_ref_ty (Array_ty (e2, n)) when chunk_is_mut base ->
            if e2 <> elem then
              err e.espan
                (Printf.sprintf
                   "%s element type mismatch: receiver element                     %s, expected array element %s in the                     slabob subset"
                   base (try_into_ty_name elem)
                   (try_into_ty_name e2));
            Some n
        | Ref_ty (Array_ty _) | Mut_ref_ty (Array_ty _) ->
            err e.espan
              (Printf.sprintf
                 "%s payload mutability does not match the                   expected Option payload in the slabob subset"
                 base)
        | _ -> None
      in
      let n =
        match
          ( chunk_turbofish_n mname,
            Option.bind expected_payload n_of_payload )
        with
        | Some n, Some m when n <> m ->
            err e.espan
              (Printf.sprintf
                 "%s turbofish length %d does not match the                   expected array length %d in the slabob subset"
                 base n m)
        | Some n, _ -> Some n
        | None, (Some _ as m) -> m
        | None, None -> None
      in
      let n =
        match n with
        | Some n -> n
        | None ->
            err e.espan
              (Printf.sprintf
                 "cannot infer the %s length of this %s                   conversion in the slabob subset (bind it                   with an Option<&[%s; N]> annotation, a                   %s::<N>() turbofish, or a use of the Some                   binder that names N)"
                 base base (try_into_ty_name elem) base)
      in
      if chunk_is_mut base then begin
        (match recv_mut with
         | `Read ->
             err e.espan
               (base
                ^ " cannot upgrade a readonly receiver to a                    &mut array borrow in the slabob subset")
         | `View ->
             Sla_error.warn e.espan
               (base
                ^ " over a slice view: view mutability is                    not modelled (downgrade)")
         | `Mut -> ());
        if Sla_error.is_rattle_compat () then
          Sla_error.warn e.espan
            (base
             ^ " &mut payload is downgraded to a borrow word                 in the slabob subset (downgrade:                 exclusivity/lifetime of the &mut is not                 modelled)")
        else
          err e.espan
            ("&mut " ^ base
             ^ " payload is frozen (the unified &mut rule:                 &mut never escapes the call, and an                 Option<&mut _> stores the &mut)")
      end;
      let opt_name =
        register_opt ctx (chunk_payload_ty base elem n)
      in
      let recv' = rewrite_expr ctx subst env ~expected:None recv in
      if ty_mentions_ty_var elem then
        mk (Method_call (recv', mname, []))
      else
        mk
          (Call
             ( (if chunk_is_last base then "__sla_last_chunk_:"
                else "__sla_first_chunk:")
               ^ opt_name,
               [ recv' ] ))
  | None -> (
  (* slabob r8a: checked-index [at_mut]/[far_mut] place
     inline (see [infer_method_ty]): the call becomes
     [&mut recv[i]], a place borrow, never a [&mut] return
     value.  Bounds panic through the ordinary index
     lowering.
     slabob r8c-a: the read form [at]/[far] inlines the
     same way ([&recv[i]]) in rattle-compat programs,
     matching the qualified [At::at(recv, i)] inline
     below and the [infer_method_ty] shortcut.  Routing
     the read form through the generic builtin-target
     template instead bound the trait parameter from the
     receiver through [infer_generic_targs], where a
     receiver whose element type was itself inferred
     through an [Option]-returning surface (bob csg.rt
     [crossings]: [keys: Vec<u64>] beside
     [ord: Vec<usize>] from [sort_order(&keys)], nested
     [keys.at] of deref [ord.at(j)] could bind [T] to the
     [Option] wrapper rather than the element type and
     reject the index argument ([Option<u64>] vs [u64]).
     The place borrow takes the element type from the
     receiver place itself, so no trait-parameter
     binding is involved; bounds still panic through
     the ordinary index lowering, exactly as the
     template body's [get] match did. *)
  let at_mut_inline =
    match (mname, args) with
    | ("at_mut" | "far_mut"), [ idx ] -> (
        match infer_ty ctx subst env recv with
        | Some ty -> (
            let rec is_indexable = function
              | Vec_ty _ | Array_ty _ | Slice_ty _ -> true
              | Prim Sa_types.Ptr -> true
              | Struct_ty n
                when String.starts_with ~prefix:"__SlaArr" n ->
                  true
              | Ref_ty t | Mut_ref_ty t -> is_indexable t
              | _ -> false
            in
            if is_indexable ty then Some (`At (true, idx)) else None)
        | None -> None)
    | "span_mut", [ lo; hi ]
      when span_mut_recv_ok ctx subst env recv ->
        Some (`Span (lo, hi))
    | ("at" | "far"), [ idx ]
      when Sla_error.is_rattle_compat () -> (
        match infer_ty ctx subst env recv with
        | Some ty ->
            let rec is_indexable = function
              | Vec_ty _ | Array_ty _ | Slice_ty _ -> true
              | Prim Sa_types.Ptr -> true
              | Struct_ty n
                when String.starts_with ~prefix:"__SlaArr" n ->
                  true
              | Ref_ty t | Mut_ref_ty t -> is_indexable t
              | _ -> false
            in
            if is_indexable ty then Some (`At (false, idx)) else None
        | None -> None)
    | _ -> None
  in
  (* slabob r8a: Option/Result and/or as a match (the
     argument evaluated only on the matching side). *)
  let and_or =
    match (mname, args) with
    | ("and" | "or"), [ d ] when Sla_error.is_rattle_compat () -> (
        match infer_ty ctx subst env recv with
        | Some ty
          when opt_payload_of ctx ty <> None
               || res_payloads_of ctx ty <> None ->
            Some (ty, d)
        | _ -> None)
    | _ -> None
  in
  match and_or with
  | Some (ty, d) ->
      let ename =
        match ty with Enum_ty n -> n | _ -> assert false
      in
      let (ok_variant, none_variant) =
        if opt_payload_of ctx ty <> None then ("Some", "None")
        else ("Ok", "Err")
      in
      let recv' = rewrite_expr ctx subst env ~expected:None recv in
      let d' = rewrite_expr ctx subst env ~expected:(Some ty) d in
      let pname = "__sla_and_or_p" in
      let payload_ty =
        match opt_payload_of ctx ty with
        | Some p -> p
        | None -> fst (Option.get (res_payloads_of ctx ty))
      in
      let err_ty =
        match res_payloads_of ctx ty with
        | Some (_, e) -> e
        | None -> payload_ty
      in
      let rebuild variant binder_ty =
        ignore binder_ty;
        { edesc =
            Enum_lit
              ( ename, variant,
                if variant = "None" then []
                else
                  [ ( "0",
                      { edesc = Ident pname; espan = e.espan } )
                  ] );
          espan = e.espan }
      in
      let arm variant tail =
        { pat =
            { pdesc =
                PEnum
                  ( ename, variant,
                    if variant = "None" then [] else [ pname ] );
              pspan = e.espan };
          guard = None;
          body = { stmts = []; tail = Some tail } }
      in
      let (ok_tail, none_tail) =
        if mname = "and" then (d', rebuild none_variant err_ty)
        else (rebuild ok_variant payload_ty, d')
      in
      mk
        (Match_expr
           ( recv',
             [ arm ok_variant ok_tail;
               arm none_variant none_tail ] ))
  | None -> (
  (* slabob r8a: Option/Result map_or(default, f) as a
     match (default evaluated only on None/Err). *)
  (* slabob r9r: map_or lowers directly (Option/Result
     method arms) so an aggregate payload binds like
     [map]; the match+Apply desugar lost that binding. *)
  let map_or = None in
  let _map_or_desugar =
    match (mname, args) with
    | "map_or", [ d; c ] when Sla_error.is_rattle_compat () -> (
        match infer_ty ctx subst env recv with
        | Some ty -> (
            match opt_payload_of ctx ty with
            | Some payload -> Some (`Opt (ty, payload, d, c))
            | None -> (
                match res_payloads_of ctx ty with
                | Some (ok_ty, _) -> Some (`Res (ty, ok_ty, d, c))
                | None -> None))
        | None -> None)
    | _ -> None
  in
  match map_or with
  | Some kind ->
      let (ty, payload, d, c, ok_variant, none_variant) =
        match kind with
        | `Opt (ty, payload, d, c) ->
            (ty, payload, d, c, "Some", "None")
        | `Res (ty, payload, d, c) ->
            (ty, payload, d, c, "Ok", "Err")
      in
      let ename =
        match ty with Enum_ty n -> n | _ -> assert false
      in
      let recv' = rewrite_expr ctx subst env ~expected:None recv in
      let c' =
        match kind with
        | `Opt _ ->
            (* map_or's expected is the closure result itself,
               not an [Option] of it: do not propagate. *)
            rewrite_opt_closure ctx subst env e c payload `Map
        | `Res _ -> (
            match res_payloads_of ctx ty with
            | Some (ok_ty, err_ty) ->
                rewrite_res_closure ctx subst env e c ok_ty
                  err_ty `Map
            | None -> c)
      in
      let pname = "__sla_map_or_p" in
      let result_ty =
        match closure_result_with ctx subst env c payload with
        | Some t -> Some t
        | None -> infer_ty ctx subst env d
      in
      let d' =
        rewrite_expr ctx subst env ~expected:result_ty d
      in
      let arm variant bindings tail =
        { pat =
            { pdesc = PEnum (ename, variant, bindings);
              pspan = e.espan };
          guard = None;
          body = { stmts = []; tail = Some tail } }
      in
      mk
        (Match_expr
           ( recv',
             [ arm ok_variant [ pname ]
                 { edesc =
                     Apply
                       ( c',
                         [ { edesc = Ident pname;
                             espan = e.espan } ] );
                   espan = e.espan };
               arm none_variant [ "_" ] d' ] ))
  | None -> (
  (* slabob r8a: String push/push_str append through the
     computed-string concatenation surface (the place is
     reassigned the concatenated value). *)
  let string_push =
    match (mname, args) with
    | ("push_str" | "push"), [ a ] -> (
        match infer_ty ctx subst env recv with
        | Some
            ( Prim Sa_types.Ptr
            | Ref_ty (Prim Sa_types.Ptr)
            | Mut_ref_ty (Prim Sa_types.Ptr) ) ->
            Some a
        | _ -> None)
    | _ -> None
  in
  match string_push with
  | Some a ->
      let place =
        match infer_ty ctx subst env recv with
        | Some (Ref_ty _ | Mut_ref_ty _) ->
            { edesc = Deref recv; espan = e.espan }
        | _ -> recv
      in
      let piece =
        if mname = "push" then
          { edesc = Call ("__sla_char_str", [ a ]);
            espan = e.espan }
        else
          (* shardAD (L6): the appended piece goes through
             mono like any other subexpression, so a piece
             needing a mono desugar ([str::repeat]) is not
             handed to lowering raw. *)
          rewrite_expr ctx subst env ~expected:None a
      in
      let value =
        { edesc = Binary (Add, place, piece); espan = e.espan }
      in
      mk
        (Unsafe_expr
           { stmts =
               [ { sdesc = Place_assign (place, None, value);
                   sspan = e.espan } ];
             tail = None })
  | None -> (
  match at_mut_inline with
  | Some (`Span (lo, hi)) ->
      span_mut_place_expr ctx subst env e recv lo hi
  | Some (`At (is_mut, idx)) ->
      let recv' = rewrite_expr ctx subst env ~expected:None recv in
      let idx' = rewrite_expr ctx subst env ~expected:None idx in
      let place = { edesc = Index (recv', idx'); espan = e.espan } in
      mk (if is_mut then Ref_mut place else Ref place)
  | None -> (
  (* [s.try_into().unwrap()] / [.expect(msg)]: the
     expected payload binds the conversion target. *)
  let try_into_unwrap =
    match (mname, expected) with
    | ("unwrap" | "expect"), Some payload -> (
        match
          try_into_result_expected ctx subst env recv payload
        with
        | Some res_ty ->
            let recv' =
              rewrite_expr ctx subst env ~expected:(Some res_ty)
                recv
            in
            let args' =
              List.map
                (rewrite_expr ctx subst env ~expected:None)
                args
            in
            Some (mk (Method_call (recv', mname, args')))
        | None -> None)
    | _ -> None
  in
  match try_into_unwrap with
  | Some e' -> e'
  | None -> (
  (* try_into desugar (see [try_into_plan_of]): bind the
     target from the turbofish, the expected [Result]
     type, or the source alone; the match/if-let and
     let-bound forms supply the expected type from the
     [Ok] binder's uses.  A user [try_into] method on the
     receiver type wins and falls through. *)
  let try_into_desugar =
    if try_into_is_name mname then
      let rty0 =
        try infer_ty ctx subst env recv with _ -> None
      in
      let user_method =
        match rty0 with
        | Some ty ->
            let rec strip = function
              | Ref_ty t | Mut_ref_ty t | Box_ty t
              | Rc_ty (_, t) ->
                  strip t
              | t -> t
            in
            (match strip ty with
             | Struct_ty tname | Enum_ty tname ->
                 slabob_user_method ctx tname "try_into" <> None
                 || bt_candidate ctx e.espan ty "try_into" None
                    <> None
             | Prim t ->
                 slabob_prim_user_method ctx t "try_into" <> None
             | _ -> false)
        | None -> false
      in
      if user_method then None else Some rty0
    else None
  in
  match try_into_desugar with
  | Some rty0 ->
      let rty0 = try_into_source_ty ctx recv rty0 in
      if args <> [] then
        err e.espan "try_into takes no arguments in the slabob subset";
      let (target, expected_err) =
        match try_into_turbofish_target mname with
        | Some t ->
            let expected_err =
              match expected with
              | Some ty -> (
                  match res_payloads_of ctx ty with
                  | Some (ok, er) ->
                      if ok <> t then
                        err e.espan
                          (Printf.sprintf
                             "try_into turbofish target %s does \
                              not match the expected Result \
                              payload %s in the slabob subset"
                             (try_into_ty_name t)
                             (try_into_ty_name ok));
                      Some er
                  | None -> None)
              | None -> None
            in
            (Some t, expected_err)
        | None -> (
            match expected with
            | Some ty -> (
                match res_payloads_of ctx ty with
                | Some (ok, er) -> (Some ok, Some er)
                | None -> (try_into_source_target rty0, None))
            | None -> (try_into_source_target rty0, None))
      in
      let target =
        match target with
        | Some t -> t
        | None ->
            err e.espan
              (Printf.sprintf
                 "cannot infer the try_into target type of \
                  this conversion%s in the slabob subset \
                  (bind it with a Result<T, E> annotation, \
                  a try_into::<T>() turbofish, or a use of \
                  the Ok binder that names T)"
                 (match rty0 with
                  | Some sty ->
                      " from " ^ try_into_ty_name sty
                  | None -> ""))
      in
      if
        ty_mentions_ty_var target
        || (match rty0 with
            | Some sty -> ty_mentions_ty_var sty
            | None -> false)
      then
        (* generic template validation: the concrete
           instantiation rewrites this call again *)
        mk
          (Method_call
             ( rewrite_expr ctx subst env ~expected:None recv,
               mname, [] ))
      else
        let plan =
          match try_into_plan_of rty0 target with
          | Ok plan -> plan
          | Error msg -> err e.espan msg
        in
        let err_ty = try_into_err_ty plan in
        (match expected_err with
         | Some er when er <> err_ty && er <> Ty_var "_" ->
             err e.espan
               (Printf.sprintf
                  "try_into error type is %s, not the \
                   expected %s, in the slabob subset"
                  (try_into_ty_name err_ty)
                  (try_into_ty_name er))
         | _ -> ());
        let mut_payload =
          match plan with
          | Ti_slice_array (_, _, want_mut) -> want_mut
          | Ti_identity (Mut_ref_ty _) -> true
          | _ -> false
        in
        if mut_payload then
          if Sla_error.is_rattle_compat () then
            Sla_error.warn e.espan
              "try_into &mut payload is downgraded to a \
               borrow word in the slabob subset (downgrade: \
               exclusivity/lifetime of the &mut is not \
               modelled)"
          else
            err e.espan
              "&mut try_into payload is frozen (the unified \
               &mut rule: &mut never escapes the call, and \
               a Result<&mut _, _> stores the &mut)";
        let res_name = register_res ctx target err_ty in
        let recv' =
          rewrite_expr ctx subst env ~expected:None recv
        in
        (match plan with
         | Ti_slice_array _ ->
             mk (Call ("__sla_try_into_slice:" ^ res_name, [ recv' ]))
         | Ti_identity _ ->
             mk (Enum_lit (res_name, "Ok", [ ("0", recv') ]))
         | Ti_int (src, dst) ->
             let bits = function
               | Sa_types.I8 | Sa_types.U8 -> 8
               | Sa_types.I16 | Sa_types.U16 -> 16
               | Sa_types.I32 | Sa_types.U32 -> 32
               | _ -> 64
             in
             let signed = function
               | Sa_types.I8 | Sa_types.I16 | Sa_types.I32
               | Sa_types.I64 ->
                   true
               | _ -> false
             in
             let vname =
               Printf.sprintf "__sla_try_into_v%d"
                 e.espan.Sla_error.start
             in
             let ident =
               { edesc = Ident vname; espan = e.espan }
             in
             let lit lexeme =
               { edesc = Int_lit (lexeme, Some src);
                 espan = e.espan }
             in
             let cmp op lexeme =
               { edesc = Binary (op, ident, lit lexeme);
                 espan = e.espan }
             in
             let conds =
               let lower =
                 if signed src && not (signed dst) then
                   [ cmp Ge "0" ]
                 else []
               in
               (* upper bound when the destination maximum
                  is below the source maximum *)
               let dst_max_bits =
                 if signed dst then bits dst - 1 else bits dst
               in
               let src_max_bits =
                 if signed src then bits src - 1 else bits src
               in
               let upper =
                 if dst_max_bits < src_max_bits then
                   let maxv =
                     Int64.sub
                       (Int64.shift_left 1L dst_max_bits) 1L
                   in
                   [ cmp Le (Int64.to_string maxv) ]
                 else []
               in
               lower @ upper
             in
             let ok_expr =
               { edesc =
                   Enum_lit
                     ( res_name, "Ok",
                       [ ( "0",
                           { edesc = Cast (ident, Prim dst);
                             espan = e.espan } ) ] );
                 espan = e.espan }
             in
             let err_name =
               match err_ty with
               | Struct_ty n -> n
               | _ -> assert false
             in
             let err_expr =
               { edesc =
                   Enum_lit
                     ( res_name, "Err",
                       [ ( "0",
                           { edesc =
                               Struct_lit
                                 ( err_name,
                                   [ ( "code",
                                       { edesc =
                                           Int_lit
                                             ("0", Some Sa_types.U64);
                                         espan = e.espan } ) ],
                                   None );
                             espan = e.espan } ) ] );
                 espan = e.espan }
             in
             let tail =
               match conds with
               | [] -> ok_expr
               | first :: rest ->
                   let cond =
                     List.fold_left
                       (fun acc c ->
                          { edesc = Binary (And, acc, c);
                            espan = e.espan })
                       first rest
                   in
                   { edesc =
                       If_expr
                         ( cond,
                           { stmts = []; tail = Some ok_expr },
                           Some
                             { stmts = []; tail = Some err_expr } );
                     espan = e.espan }
             in
             mk
               (Unsafe_expr
                  { stmts =
                      [ { sdesc =
                            Let (vname, Some (Prim src), recv');
                          sspan = e.espan } ];
                    tail = Some tail }))
  | None -> (
  let gmethod =
    match infer_ty ctx subst env recv with
    | Some ty -> (
        match gmethod_target_of_ty ty with
        | Some target ->
            instantiate_gmethod ?expected ctx subst env e
              target mname args ~soft:false
        | None -> None)
    | None -> None
  in
  match gmethod with
  | Some (mangled, _, params) ->
      let recv' = rewrite_expr ctx subst env ~expected:None recv in
      let args' =
        List.map2
          (fun (pp : param) a ->
             rewrite_expr ctx subst env ~expected:(Some (param_expected_ty pp)) a)
          params args
      in
      mk (Method_call (recv', mangled, args'))
  | None -> (
  let _ = mk in
  (if List.mem mname [ "get"; "get_mut"; "first"; "last"; "front"; "back"; "front_mut"; "back_mut" ] then
     ignore (infer_method_ty ctx subst env e recv mname args));
  match bt_dispatch ctx subst env e recv mname args None with
  | Some e' -> e'
  | None -> (
  (* [using] static extension (BI): rewrite to a plain call
     of the module function with the receiver as first
     argument, auto-borrowing an owned receiver against a
     borrow-typed first parameter.  Inherent/builtin
     methods never reach here (guarded in
     [resolve_using_ext]). *)
  match resolve_using_ext ctx subst env e.espan recv mname args with
  | Some (call_name, f) ->
      let recv_arg =
        match f.params with
        | p :: _ when p.pref ->
            (match recv.edesc with
             | Ref _ -> recv
             | _ ->
                 (match infer_ty ctx subst env recv with
                  | Some (Ref_ty _) -> recv
                  | _ -> { edesc = Ref recv; espan = recv.espan }))
        | _ -> recv
      in
      let all_args = recv_arg :: args in
      let nfixed = List.length f.params in
      let args' =
        List.mapi
          (fun i a ->
             let expected =
               if i < nfixed then Some (param_expected_ty (List.nth f.params i))
               else None
             in
             rewrite_expr ctx subst env ~expected a)
          all_args
      in
      mk (Call (call_name, args'))
  | None ->
  (* shardAP: a bare [str::parse()] receiver takes its
     target type from this combinator's expected type
     ([.ok()] from [Option<T>], [.unwrap()] /
     [.unwrap_or()] / [.unwrap_or_else()] /
     [.unwrap_or_default()] / [.expect()] from [T] or the
     default argument), mirroring Rust inference. *)
  let recv_expected =
    match recv.edesc with
    | Method_call (_, "parse", [])
      when Sla_error.is_rattle_compat () -> (
        let target =
          match (mname, expected, args) with
          | "ok", Some exp, [] -> opt_payload_of ctx exp
          | ( ( "unwrap" | "expect" | "unwrap_or"
              | "unwrap_or_else" | "unwrap_or_default" ),
              Some exp,
              _ ) ->
              Some exp
          | "unwrap_or", None, [ d ] ->
              infer_ty ctx subst env d
          | _ -> None
        in
        match target with
        | Some (Prim _ as t) ->
            Some
              (Enum_ty
                 (register_res ctx t (Prim Sa_types.I64)))
        | Some (Struct_ty "__Rt2saIpAddr" as t) ->
            Some
              (Enum_ty
                 (register_res ctx t (Prim Sa_types.I64)))
        | _ -> None)
    | _ -> None
  in
  let recv' =
    rewrite_expr ctx subst env ~expected:recv_expected recv
  in
  let rty = infer_ty ctx subst env recv' in
  match rty with
  | Some ty ->
      (match res_payloads_of ctx ty with
       | Some (ok_ty, err_ty) ->
           let args' =
             match (mname, args) with
             | "unwrap_or", [ d ] ->
                 [ rewrite_expr ctx subst env ~expected:(Some ok_ty) d ]
             | "map", [ c ] when Sla_error.is_rattle_compat () ->
                 [ rewrite_res_closure ?expected ctx subst env e c ok_ty
                     err_ty `Map ]
             | "map_or", [ d; c ]
               when Sla_error.is_rattle_compat () ->
                 let result_ty =
                   match
                     closure_result_with ctx subst env c ok_ty
                   with
                   | Some _ as t -> t
                   | None -> infer_ty ctx subst env d
                 in
                 [ rewrite_expr ctx subst env ~expected:result_ty d;
                   rewrite_res_closure ctx subst env e c ok_ty
                     err_ty `Map ]
             | "and_then", [ c ]
               when Sla_error.is_rattle_compat () ->
                 [ rewrite_res_closure ?expected ctx subst env e c ok_ty
                     err_ty `And_then ]
             | "map_err", [ c ]
               when Sla_error.is_rattle_compat () ->
                 [ rewrite_res_closure ?expected ctx subst env e c ok_ty
                     err_ty `Map_err ]
             | "unwrap_or_else", [ c ]
               when Sla_error.is_rattle_compat () ->
                 [ rewrite_res_closure ctx subst env e c ok_ty
                     err_ty `Unwrap_or_else ]
             | "as_ref", [] when Sla_error.is_rattle_compat () ->
                 ignore
                   (register_res ctx (Ref_ty ok_ty)
                      (Ref_ty err_ty));
                 []
             | "ok", [] when Sla_error.is_rattle_compat () ->
                 ignore (register_opt ctx ok_ty);
                 []
             | "err", [] when Sla_error.is_rattle_compat () ->
                 ignore (register_opt ctx err_ty);
                 []
             | _ ->
                 List.map
                   (rewrite_expr ctx subst env ~expected:None)
                   args
           in
           mk (Method_call (recv', mname, args'))
       | None ->
      (match opt_payload_of ctx ty with
       | Some payload ->
           let args' =
             match (mname, args) with
             | "unwrap_or", [ d ] ->
                 [ rewrite_expr ctx subst env ~expected:(Some payload) d ]
             (* shardG: the mutating Option family lowers
                directly on the receiver home (guard/field/
                &mut receivers included); mono only rewrites
                the value/closure argument at payload type.
                This replaces the old get_or_insert place
                desugar, which rejected Mutex-guard receivers
                (their async-transformed place contains a
                cast) and evaluated the value lazily. *)
             | ("get_or_insert" | "insert" | "replace"), [ v ]
               when Sla_error.is_rattle_compat () ->
                 [ rewrite_expr ctx subst env
                     ~expected:(Some payload) v ]
             | "get_or_insert_with", [ c ]
               when Sla_error.is_rattle_compat () ->
                 [ rewrite_opt_closure ctx subst env e c payload
                     `Unwrap_or_else ]
             | "map", [ c ] ->
                 [ rewrite_opt_closure ?expected ctx subst env e c payload `Map ]
             | "map_or", [ d; c ]
               when Sla_error.is_rattle_compat () ->
                 let result_ty =
                   match
                     closure_result_with ctx subst env c payload
                   with
                   | Some _ as t -> t
                   | None -> infer_ty ctx subst env d
                 in
                 [ rewrite_expr ctx subst env ~expected:result_ty d;
                   rewrite_opt_closure ctx subst env e c payload
                     `Map ]
             | "and_then", [ c ] ->
                 [ rewrite_opt_closure ?expected ctx subst env e c payload `And_then ]
             | "unwrap_or_else", [ c ] ->
                 [ rewrite_opt_closure ctx subst env e c payload
                     `Unwrap_or_else ]
             | "filter", [ c ]
               when Sla_error.is_rattle_compat () ->
                 [ rewrite_opt_closure ctx subst env e c payload
                     `Filter ]
             | ("is_some_and" | "is_none_or"), [ c ]
               when Sla_error.is_rattle_compat () ->
                 [ rewrite_opt_closure ctx subst env e c payload
                     `Is_some_and ]
             | "ok_or_else", [ c ]
               when Sla_error.is_rattle_compat () ->
                 [ rewrite_opt_closure ctx subst env e c payload
                     `Ok_or_else ]
             | "ok_or", [ d ]
               when Sla_error.is_rattle_compat () -> (
                 match infer_ty ctx subst env d with
                 | Some err_ty ->
                     ignore (register_res ctx payload err_ty);
                     [ rewrite_expr ctx subst env
                         ~expected:(Some err_ty) d ]
                 | None ->
                     err e.espan
                       "cannot infer the Option.ok_or error \
                        type in the slabob subset")
             | "as_ref", [] when Sla_error.is_rattle_compat () ->
                 ignore (register_opt ctx (Ref_ty payload));
                 []
             | "as_mut", [] when Sla_error.is_rattle_compat () ->
                 ignore (register_opt ctx (Mut_ref_ty payload));
                 []
             | "as_deref", [] when Sla_error.is_rattle_compat () ->
                 ignore
                   (register_opt ctx
                      (as_deref_payload_ty payload));
                 []
             | _ ->
                 List.map
                   (rewrite_expr ctx subst env ~expected:None)
                   args
           in
           mk (Method_call (recv', mname, args'))
       | None ->
           let args' =
             match ty with
             | Map_ty (_, key, valty) -> (
                 (* shardBA: [m.insert(k, None)] -- the value
                    argument takes the map value type as
                    expected, like [Vec::push], so a bare
                    [None]/[Some(..)] payload resolves.
                    shardBH: a pair key argument takes the
                    pair struct type as expected, so a tuple
                    literal converts to its struct literal
                    (borrowed key forms take [&pair]). *)
                 let key_expected =
                   match !key with
                   | Some (Pair_key _ as k) ->
                       register_coll_key_struct ctx k;
                       Some (ty_of_coll_key k)
                   | _ -> None
                 in
                 match (mname, args) with
                 | "insert", [ k; v ] ->
                     [ rewrite_expr ctx subst env
                         ~expected:key_expected k;
                       rewrite_expr ctx subst env
                         ~expected:!valty v ]
                 | ( "get" | "get_mut" | "contains_key"
                   | "remove" | "entry" ),
                   [ k ] ->
                     [ rewrite_expr ctx subst env
                         ~expected:
                           (Option.map
                              (fun t -> Ref_ty t)
                              key_expected)
                         k ]
                 | _ ->
                     List.map
                       (rewrite_expr ctx subst env ~expected:None)
                       args)
             | Set_ty (_, key) -> (
                 (* shardBH: pair element expected, as above. *)
                 let key_expected =
                   match !key with
                   | Some (Pair_key _ as k) ->
                       register_coll_key_struct ctx k;
                       Some (ty_of_coll_key k)
                   | _ -> None
                 in
                 match (mname, args) with
                 | "insert", [ k ] ->
                     [ rewrite_expr ctx subst env
                         ~expected:key_expected k ]
                 | ("contains" | "remove"), [ k ] ->
                     [ rewrite_expr ctx subst env
                         ~expected:
                           (Option.map
                              (fun t -> Ref_ty t)
                              key_expected)
                         k ]
                 | _ ->
                     List.map
                       (rewrite_expr ctx subst env ~expected:None)
                       args)
             | Iter_ty elem ->
                 (match (mname, args) with
                  | "find", [ c ] ->
                      (* cluster24: register the [Option<&T>]
                         enum lowering builds (see infer). *)
                      if Sla_error.is_rattle_compat () then
                        ignore
                          (register_opt ctx
                             (match elem with
                              | Ref_ty _ | Mut_ref_ty _ -> elem
                              | _ ->
                                  if
                                    iter_spine_owned
                                      (fun root ->
                                        match root.edesc with
                                        | Ref _ | Ref_mut _ -> true
                                        | _ -> (
                                            match
                                              infer_ty ctx subst
                                                env root
                                            with
                                            | Some
                                                ( Ref_ty _
                                                | Mut_ref_ty _ ) ->
                                                true
                                            | _ -> false))
                                      recv
                                  then elem
                                  else if iter_spine_mut recv then
                                    Mut_ref_ty elem
                                  else Ref_ty elem));
                      [ rewrite_iter_closure ctx subst env e c elem ]
                  | "map", [ c ] ->
                      [ rewrite_iter_map_closure ctx subst env e c elem ]
                  | "fold", [ init; c ] ->
                      (match c.edesc with
                       | Closure (params, _cret, _) when List.length params <> 2 ->
                           err e.espan
                             "iterator fold takes a two-parameter \
                              closure in sla unit 20"
                       | _ -> ());
                      let acc_ty =
                        (* shardAA: the fold result expected
                           type names the accumulator when the
                           init literal's [None] payload would
                           default ([fold(vec![(pos, None)],
                           ..)] against
                           [Vec<(i64, Option<String>)>], ococrt
                           media_limit seq). *)
                        match expected with
                        | Some t
                          when (match init.edesc with
                                | If_expr _ | Array_lit _ -> true
                                | _ -> false) ->
                            t
                        | _ -> (
                            match
                              fold_acc_ty ctx subst env init c
                                elem
                            with
                            | Some t -> t
                            | None ->
                                err e.espan
                                  "cannot infer the iterator \
                                   fold accumulator type in \
                                   sla unit 20")
                      in
                      [ rewrite_expr ctx subst env
                          ~expected:(Some acc_ty) init;
                        rewrite_iter_fold_closure ctx subst env e c
                          elem acc_ty ]
                  | _ ->
                      List.map
                        (rewrite_expr ctx subst env ~expected:None)
                        args)
             | Vec_ty elem -> (
                 (* slabob P0-C: [push]/[insert] arguments take
                    the element type as expected, so a tuple/
                    array literal converts to a numeric-field
                    element struct. *)
                 match (mname, args) with
                 | ( "push" | "push_back" | "push_front" | "put"
                   | "push_within_capacity" ), [ a ] ->
                     if mname = "push_within_capacity" then
                       ignore
                         (register_res ctx (Prim Sa_types.Void)
                            elem);
                     [ rewrite_expr ctx subst env
                         ~expected:(Some elem) a ]
                 | "contains", [ a ] ->
                     [ rewrite_expr ctx subst env
                         ~expected:(Some (Ref_ty elem)) a ]
                 | "append", [ a ]
                   when Sla_error.is_rattle_compat () ->
                     (* shardN: [r.append(&mut VecDeque::from(
                        [9]))] -- the temporary deque takes the
                        receiver element type. *)
                     [ rewrite_expr ctx subst env
                         ~expected:
                           (Some (Mut_ref_ty (Vec_ty elem)))
                         a ]
                 | "resize", [ n; a ] ->
                     [ rewrite_expr ctx subst env ~expected:None n;
                       rewrite_expr ctx subst env
                         ~expected:(Some elem) a ]
                 | "insert", [ i; a ] ->
                     [ rewrite_expr ctx subst env ~expected:None i;
                       rewrite_expr ctx subst env
                         ~expected:(Some elem) a ]
                 | "retain", [ c ]
                   when Sla_error.is_rattle_compat () ->
                     (* [retain(|x| ...)] binds [x: &elem] *)
                     [ rewrite_opt_closure ctx subst env e c
                         (Ref_ty elem) `Retain ]
                 | "partition_point", [ c ]
                   when Sla_error.is_rattle_compat () ->
                     (* [partition_point(|x| *x < t)] binds
                        [x: &elem] (bob ops Real slice) *)
                     [ rewrite_opt_closure ctx subst env e c
                         (Ref_ty elem) `Retain ]
                 | "binary_search", [ a ]
                   when Sla_error.is_rattle_compat () ->
                     ignore
                       (register_res ctx (Prim Sa_types.U64)
                          (Prim Sa_types.U64));
                     (* shardN: the key is [&elem], so a
                        literal key adopts the element width
                        ([q.binary_search(&3)] on VecDeque<i64>
                        was [&i32] against i64). *)
                     [ rewrite_expr ctx subst env
                         ~expected:(Some (Ref_ty elem)) a ]
                 | ("try_reserve" | "try_reserve_exact"), [ a ]
                   when Sla_error.is_rattle_compat () ->
                     (* slabob r9j: register the
                        [Result<(), TryReserveError>] shape
                        (error payload a [u64] word) so
                        lowering can build the [Ok] value. *)
                     ignore
                       (register_res ctx (Prim Sa_types.I64)
                          (Prim Sa_types.U64));
                     [ rewrite_expr ctx subst env
                         ~expected:(Some (Prim Sa_types.U64)) a ]
                 | _ ->
                     List.map
                       (rewrite_expr ctx subst env ~expected:None)
                       args)
             | Slice_ty elem | Array_ty (elem, _)
             | Ref_ty (Vec_ty elem | Slice_ty elem | Array_ty (elem, _))
             | Mut_ref_ty
                 (Vec_ty elem | Slice_ty elem | Array_ty (elem, _)) -> (
                 match (mname, args) with
                 | "partition_point", [ c ]
                   when Sla_error.is_rattle_compat () ->
                     [ rewrite_opt_closure ctx subst env e c
                         (Ref_ty elem) `Retain ]
                 | _ ->
                     List.map
                       (rewrite_expr ctx subst env ~expected:None)
                       args)
             | Struct_ty tname | Enum_ty tname
             | Ref_ty (Struct_ty tname | Enum_ty tname)
             | Mut_ref_ty (Struct_ty tname | Enum_ty tname)
             | Rc_ty (_, (Struct_ty tname | Enum_ty tname))
             | Box_ty (Struct_ty tname | Enum_ty tname) ->
                 (match slabob_user_method ctx tname mname with
                  | Some (f, (Self_copy | Self_ref | Self_mut))
                    when List.length f.params - 1 = List.length args ->
                      List.map2
                        (fun (p : param) a ->
                           rewrite_expr ctx subst env
                             ~expected:(Some (param_expected_ty p))
                             (coerce_deref_param ctx subst env p a))
                        (List.tl f.params) args
                  | _ ->
                      List.map
                        (rewrite_expr ctx subst env ~expected:None)
                        args)
             | Prim t | Ref_ty (Prim t) | Mut_ref_ty (Prim t) ->
                 (* Slabob P0-D: primitive receiver; expected
                    argument types from the user impl method or
                    the builtin inherent surface (this also
                    registers the [Option<T>] enum a checked
                    method returns). *)
                 ignore (slabob_prim_method_ret ctx t mname);
                 (match slabob_prim_user_method ctx t mname with
                  | Some (f, (Self_copy | Self_ref | Self_mut))
                    when List.length f.params - 1
                         = List.length args ->
                      List.map2
                        (fun (p : param) a ->
                           rewrite_expr ctx subst env
                             ~expected:(Some (param_expected_ty p))
                             (coerce_deref_param ctx subst env p a))
                        (List.tl f.params) args
                  | _ -> (
                      match slabob_prim_method_args t mname with
                      | Some tys
                        when List.length tys = List.length args ->
                          List.map2
                            (fun ty a ->
                               rewrite_expr ctx subst env
                                 ~expected:(Some ty) a)
                            tys args
                      | _ ->
                          List.map
                            (rewrite_expr ctx subst env
                               ~expected:None)
                            args))
             | _ ->
                 List.map (rewrite_expr ctx subst env ~expected:None) args
           in
           mk (Method_call (recv', mname, args'))))
  | None ->
      mk
        (Method_call
           ( recv', mname,
             List.map (rewrite_expr ctx subst env ~expected:None) args ))))))))))))))))))))

and eta_fn_item ctx subst env ?arg_ty ?want_arity (c : expr) : expr =
  (* shardAD (L6): a bare fn item as a closure argument
     ([items.map(normalize_js_numbers)],
     [opt.and_then(as_string)]) eta-expands to a closure over
     the declared signature, the same desugar [rewrite_expr]
     already applies to a fn-value [Ident]; the iterator /
     Option / Result closure rewrites below only accepted a
     closure literal or binding.  A local binding of the same
     name wins (it is not a fn item use).

     shardBE: a bare one-payload tuple-variant constructor
     ([opt.map(PrivateKey::RsaKey)], sq.sla:4276) parses to
     [Enum_lit (E, V, [])] -- the same node as a unit-variant
     literal -- and eta-expands to [|x| E::V(x)] here, where
     the declared variant shape is known.  [arg_ty] is the
     type the combinator supplies (Option payload, Result
     ok/err payload, iterator element); a concrete mismatch
     against the variant payload is loud, since the lowering
     would otherwise copy the payload home at the wrong
     layout.  Unit/struct/multi-payload variants and unknown
     variants of a declared enum are loud too; an undeclared
     enum name is left for the caller's rejection. *)
  let eta_ctor ename vname targs_opt =
    match ctor_variant_of ctx ename vname with
    | None ->
        if
          enum_variants_of ctx ename <> None
          || Hashtbl.mem ctx.genums ename
        then
          err c.espan
            (Printf.sprintf
               "enum '%s' has no variant '%s' in sla unit 13"
               ename vname)
        else c
    | Some v ->
        if not v.vtuple then
          err c.espan
            (if v.vfields = [] then
               Printf.sprintf
                 "variant '%s::%s' is a unit variant value, \
                  not a constructor function, in sla unit 13"
                 ename vname
             else
               Printf.sprintf
                 "struct variant '%s::%s' is not a callable \
                  constructor in sla unit 13"
                 ename vname)
        else if List.length v.vfields <> 1 then
          err c.espan
            (Printf.sprintf
               "variant constructor '%s::%s' takes %d \
                argument(s) and cannot be used as a \
                one-argument function value in sla unit 13"
               ename vname (List.length v.vfields))
        else begin
          (match arg_ty with
           | Some supplied ->
               let field_ty = snd (List.hd v.vfields) in
               let subst' =
                 match targs_opt with
                 | Some targs -> (
                     match Hashtbl.find_opt ctx.genums ename with
                     | Some ed
                       when List.length ed.etparams
                            = List.length targs ->
                         List.combine ed.etparams
                           (List.map
                              (resolve_ty ctx subst c.espan)
                              targs)
                         @ subst
                     | _ -> subst)
                 | None -> subst
               in
               let want = resolve_ty ctx subst' c.espan field_ty in
               let same =
                 want = supplied
                 ||
                 match (want, supplied) with
                 | Raw_ptr, Prim Sa_types.Ptr
                 | Prim Sa_types.Ptr, Raw_ptr ->
                     true
                 | _ -> false
               in
               if
                 (not same)
                 && (not (ty_mentions_ty_var want))
                 && not (ty_mentions_ty_var supplied)
               then
                 err c.espan
                   (Printf.sprintf
                      "variant constructor '%s::%s' takes %s, \
                       but the combinator supplies %s in sla \
                       unit 13"
                      ename vname (ty_name_of want)
                      (ty_name_of supplied))
           | None -> ());
          let param =
            Printf.sprintf "__sla_ctor%d" c.espan.start
          in
          let arg = { edesc = Ident param; espan = c.espan } in
          let body =
            match targs_opt with
            | Some targs ->
                { edesc =
                    Generic_enum_lit
                      (ename, targs, vname, [ ("0", arg) ]);
                  espan = c.espan }
            | None ->
                { edesc = Enum_lit (ename, vname, [ ("0", arg) ]);
                  espan = c.espan }
          in
          { c with
            edesc =
              Closure
                ([ { cpname = param; cpty = None } ], None, body) }
        end
  in
  match c.edesc with
  | Enum_lit (ename, vname, []) -> eta_ctor ename vname None
  | Generic_enum_lit (ename, targs, vname, []) ->
      eta_ctor ename vname (Some targs)
  | Assoc_call (qual, member, []) -> (
      match assoc_ctor_of ctx qual member with
      | Some (ename, targs_opt) -> eta_ctor ename member targs_opt
      | None -> c)
  | Closure
      ( [ { cpname = param; _ } ],
        None,
        { edesc = Assoc_call (qual, member, [ { edesc = Ident p; _ } ]);
          _ } )
    when want_arity = Some 0 && p = param
         && String.length param > 13
         && String.sub param 0 13 = "__sla_assocfn" ->
      (* shardBE: an associated fn as a value
         ([.unwrap_or_else(Vec::new)]) is eta-expanded by
         the parser to a one-argument closure because the
         arity is unknown there; a zero-argument combinator
         ([Option.unwrap_or_else]/[ok_or_else]/
         [get_or_insert_with]) rebinds it to the
         zero-argument call.  The synthetic parameter name
         keeps a written [|x| Vec::new(x)] loud. *)
      { c with
        edesc =
          Closure
            ( [],
              None,
              { edesc = Assoc_call (qual, member, []);
                espan = c.espan } ) }
  | Ident name when not (List.mem_assoc name env) -> (
      match Hashtbl.find_opt ctx.fn_sigs name with
      | Some f ->
          let params =
            List.map
              (fun (p : param) ->
                 { cpname = p.pname; cpty = Some p.pty })
              f.params
          in
          let call_args =
            List.map
              (fun (p : param) ->
                 { edesc = Ident p.pname; espan = c.espan })
              f.params
          in
          { c with
            edesc =
              Closure
                ( params, Some f.ret_ty,
                  { edesc = Call (name, call_args);
                    espan = c.espan } ) }
      | None -> c)
  | _ -> c

and rewrite_iter_closure ctx subst env (e : expr) (c : expr) elem =
  let c = eta_fn_item ctx subst env ~arg_ty:elem ~want_arity:1 c in
  match c.edesc with
  | Closure (params, cret, body) ->
      let cret' = closure_ret_ann ctx subst e.espan cret in
      (match cret' with
       | Some t when t <> Prim Sa_types.I1 ->
           err e.espan
             (Printf.sprintf
                "iterator find closure return annotation is \
                 %s, expected bool"
                (ty_name_of t))
       | _ -> ());
      let params' =
        List.map
          (fun (p : closure_param) ->
             { p with
               cpty =
                 Option.map (resolve_ty ctx subst e.espan) p.cpty })
          params
      in
      (match params' with
       | [ p ] ->
           (match p.cpty with
            | Some t when not (ty_equiv t elem) ->
                err e.espan
                  (Printf.sprintf
                     "iterator find closure parameter has type \
                      %s, expected %s"
                     (ty_name_of t) (ty_name_of elem))
            | _ -> ());
           let env' = (p.cpname, elem) :: env in
           { c with
             edesc =
               Closure
                 ( params', cret',
                   with_closure_ret ctx
                     (Some (Prim Sa_types.I1)) (fun () ->
                        rewrite_expr ctx subst env'
                          ~expected:(Some (Prim Sa_types.I1))
                          body) ) }
       | _ ->
           err e.espan
             "iterator find takes a one-parameter closure in \
              sla unit 20")
  | Ident name ->
      check_ident ctx env c name;
      (match List.assoc_opt name env with
       | Some (Closure_ty _) ->
           (* shardAW: eta-expand like the iterator map eta. *)
           rewrite_iter_closure ctx subst env e
             { c with
               edesc =
                 Closure
                   ( [ { cpname = "__sla_find_x";
                         cpty = Some elem } ],
                     Some (Prim Sa_types.I1),
                     { edesc =
                         Call
                           ( name,
                             [ { edesc = Ident "__sla_find_x";
                                 espan = e.espan } ] );
                       espan = e.espan } ) }
             elem
       | _ ->
           err e.espan
             "iterator find argument must be a closure literal \
              or closure binding in sla unit 20")
  | _ ->
      err e.espan
        "iterator find argument must be a closure literal or \
         closure binding in sla unit 20"

and rewrite_iter_map_closure ctx subst env (e : expr) (c : expr) elem =
  let c = eta_fn_item ctx subst env ~arg_ty:elem ~want_arity:1 c in
  match c.edesc with
  | Closure (params, cret, body) ->
      let cret' = closure_ret_ann ctx subst e.espan cret in
      let params' =
        List.map
          (fun (p : closure_param) ->
             { p with
               cpty =
                 Option.map (resolve_ty ctx subst e.espan) p.cpty })
          params
      in
      (match params' with
       | [ p ] ->
           (match p.cpty with
            | Some t when not (ty_equiv t elem) ->
                err e.espan
                  (Printf.sprintf
                     "iterator map closure parameter has type \
                      %s, expected %s"
                     (ty_name_of t) (ty_name_of elem))
            | _ -> ());
           let env' = (p.cpname, elem) :: env in
           (* shardM2: annotation names the map result when
              body inference cannot ([|x| -> Option<i64>]). *)
           let u =
             match cret' with
             | Some u -> container_elem_ty ctx u
             | None -> (
                 match infer_ty ctx subst env' body with
                 | Some u -> container_elem_ty ctx u
                 | None ->
                     err e.espan
                       "cannot infer the iterator map result \
                        type in sla unit 20")
           in
           { c with
             edesc =
               Closure
                 ( params', cret',
                   with_closure_ret ctx (Some u) (fun () ->
                      rewrite_expr ctx subst env'
                        ~expected:(Some u) body) ) }
       | _ ->
           err e.espan
             "iterator map takes a one-parameter closure in \
              sla unit 20")
  | Ident name ->
      check_ident ctx env c name;
      (match List.assoc_opt name env with
       | Some (Closure_ty ([ pt ], ret)) ->
           if not (ty_equiv pt elem) then
             err e.espan
               (Printf.sprintf
                  "iterator map closure parameter has type %s, \
                   expected %s"
                  (ty_name_of pt) (ty_name_of elem));
           (* shardAW: eta-expand a forwarded closure
              parameter ([xs.into_iter().map(f)],
              rt_list_rev_map) with its return type
              annotated; lowering's env does not carry the
              [Closure_ty] for a generic [F] parameter, so
              the bare [Ident] left the map result type
              uninferred there. *)
           rewrite_iter_map_closure ctx subst env e
             { c with
               edesc =
                 Closure
                   ( [ { cpname = "__sla_map_x";
                         cpty = Some elem } ],
                     Some (resolve_ty ctx subst e.espan ret),
                     { edesc =
                         Call
                           ( name,
                             [ { edesc = Ident "__sla_map_x";
                                 espan = e.espan } ] );
                       espan = e.espan } ) }
             elem
       | Some (Closure_ty _) ->
           err e.espan
             "iterator map takes a one-parameter closure in \
              sla unit 20"
       | _ ->
           err e.espan
             "iterator map argument must be a closure literal \
              or closure binding in sla unit 20")
  | _ ->
      err e.espan
        "iterator map argument must be a closure literal or \
         closure binding in sla unit 20"

and rewrite_iter_fold_closure ctx subst env (e : expr) (c : expr) elem
    acc_ty =
  let c = eta_fn_item ctx subst env ~want_arity:2 c in
  match c.edesc with
  | Closure (params, cret, body) ->
      let cret' = closure_ret_ann ctx subst e.espan cret in
      (match cret' with
       | Some t when not (ty_equiv t acc_ty) ->
           err e.espan
             (Printf.sprintf
                "iterator fold closure return annotation is \
                 %s, expected the accumulator type %s"
                (ty_name_of t) (ty_name_of acc_ty))
       | _ -> ());
      let params' =
        List.map
          (fun (p : closure_param) ->
             { p with
               cpty =
                 Option.map (resolve_ty ctx subst e.espan) p.cpty })
          params
      in
      (match params' with
       | [ pa; px ] ->
           (match pa.cpty with
            | Some t when not (ty_equiv t acc_ty) ->
                err e.espan
                  (Printf.sprintf
                     "iterator fold accumulator parameter has \
                      type %s, expected %s"
                     (ty_name_of t) (ty_name_of acc_ty))
            | _ -> ());
           (match px.cpty with
            | Some t when not (ty_equiv t elem) ->
                err e.espan
                  (Printf.sprintf
                     "iterator fold closure parameter has type \
                      %s, expected %s"
                     (ty_name_of t) (ty_name_of elem))
            | _ -> ());
           let env' =
             (pa.cpname, acc_ty) :: (px.cpname, elem) :: env
           in
           (match infer_ty ctx subst env' body with
            | Some t when not (ty_equiv t acc_ty) ->
                err body.espan
                  (Printf.sprintf
                     "iterator fold closure returns %s; it must \
                      return the accumulator type %s in sla \
                      unit 20"
                     (ty_name_of t) (ty_name_of acc_ty))
            | _ -> ());
           { c with
             edesc =
               Closure
                 ( params', cret',
                   with_closure_ret ctx (Some acc_ty) (fun () ->
                      rewrite_expr ctx subst env'
                        ~expected:(Some acc_ty) body) ) }
       | _ ->
           err e.espan
             "iterator fold takes a two-parameter closure in \
              sla unit 20")
  | Ident name ->
      check_ident ctx env c name;
      (match List.assoc_opt name env with
       | Some (Closure_ty ([ at; pt ], _)) ->
           if not (ty_equiv at acc_ty) then
             err e.espan
               (Printf.sprintf
                  "iterator fold accumulator parameter has \
                   type %s, expected %s"
                  (ty_name_of at) (ty_name_of acc_ty));
           if not (ty_equiv pt elem) then
             err e.espan
               (Printf.sprintf
                  "iterator fold closure parameter has type %s, \
                   expected %s"
                  (ty_name_of pt) (ty_name_of elem));
           (* shardAW: eta-expand a forwarded closure
              parameter ([fold(init, f)], rt_list_fold_left)
              like the iterator map eta. *)
           rewrite_iter_fold_closure ctx subst env e
             { c with
               edesc =
                 Closure
                   ( [ { cpname = "__sla_fold_acc";
                         cpty = Some acc_ty };
                       { cpname = "__sla_fold_x";
                         cpty = Some elem } ],
                     Some acc_ty,
                     { edesc =
                         Call
                           ( name,
                             [ { edesc = Ident "__sla_fold_acc";
                                 espan = e.espan };
                               { edesc = Ident "__sla_fold_x";
                                 espan = e.espan } ] );
                       espan = e.espan } ) }
             elem acc_ty
       | Some (Closure_ty _) ->
           err e.espan
             "iterator fold takes a two-parameter closure in \
              sla unit 20"
       | _ ->
           err e.espan
             "iterator fold argument must be a closure literal \
              or closure binding in sla unit 20")
  | _ ->
      err e.espan
        "iterator fold argument must be a closure literal or \
         closure binding in sla unit 20"

and rewrite_opt_closure ?expected ctx subst env (e : expr) (c : expr) payload kind =
  let c =
    match kind with
    | `Unwrap_or_else | `Ok_or_else ->
        eta_fn_item ctx subst env ~want_arity:0 c
    | `Map | `And_then | `Filter | `Is_some_and | `Retain ->
        eta_fn_item ctx subst env ~arg_ty:payload ~want_arity:1 c
  in
  match c.edesc with
  | Closure (params, cret, body) ->
      let cret' = closure_ret_ann ctx subst e.espan cret in
      let params' =
        List.map
          (fun (p : closure_param) ->
             { p with
               cpty = Option.map (resolve_ty ctx subst e.espan) p.cpty })
          params
      in
      let env' =
        match (kind, params') with
        | (`Unwrap_or_else | `Ok_or_else), [] -> env
        | (`Map | `And_then | `Filter | `Is_some_and | `Retain), [ p ] ->
            (p.cpname, payload) :: env
        | (`Unwrap_or_else | `Ok_or_else), _ ->
            err e.espan
              "Option.unwrap_or_else/ok_or_else take a \
               zero-parameter closure in sla unit 13"
        | _ ->
            err e.espan
              "Option.map/and_then/filter take a \
               one-parameter closure in sla unit 13"
      in
      (* shardM2: a written annotation supplies the
         combinator result type directly ([and_then(|x| ->
         Option<i64> { None })]); the kind derivation below
         only runs unannotated. *)
      let expected =
        match (kind, cret') with
        | `Map, Some t ->
            ignore (register_opt ctx t);
            Some t
        | `And_then, Some t -> (
            match opt_payload_of ctx t with
            | Some _ -> Some t
            | None ->
                err e.espan
                  (Printf.sprintf
                     "Option.and_then closure return \
                      annotation is %s; it must be an Option \
                      in sla unit 13"
                     (ty_name_of t)))
        | `Ok_or_else, Some t ->
            ignore (register_res ctx payload t);
            Some t
        | (`Unwrap_or_else | `Filter | `Is_some_and | `Retain), Some t ->
            let want =
              match kind with
              | `Unwrap_or_else -> payload
              | _ -> Prim Sa_types.I1
            in
            if not (ty_equiv t want) then
              err e.espan
                (Printf.sprintf
                   "Option combinator closure return \
                    annotation is %s, expected %s"
                   (ty_name_of t) (ty_name_of want));
            Some t
        | _, None -> (
        match kind with
        | `Unwrap_or_else -> Some payload
        | `Filter | `Is_some_and | `Retain ->
            Some (Prim Sa_types.I1)
        | `Ok_or_else -> (
            match infer_ty ctx subst env' body with
            | Some err_ty ->
                ignore (register_res ctx payload err_ty);
                Some err_ty
            | None ->
                err e.espan
                  "cannot infer the Option.ok_or_else error \
                   type in the slabob subset")
        | `Map ->
            (match infer_ty ctx subst env' body with
             | Some u ->
                 ignore (register_opt ctx u);
                 Some u
             | None -> (
                 (* slabob r9n: the expected [Option<U>]
                    (annotation / return / argument / match
                    binder uses) binds a closure result
                    inference alone cannot name
                    ([first_chunk] length). *)
                 match expected with
                 | Some ty -> (
                     match opt_payload_of ctx ty with
                     | Some u ->
                         ignore (register_opt ctx u);
                         Some u
                     | None ->
                         err e.espan
                           "cannot infer the Option.map result \
                            type in sla unit 13")
                 | None ->
                     err e.espan
                       "cannot infer the Option.map result type \
                        in sla unit 13"))
        | `And_then ->
            (match infer_ty ctx subst env' body with
             | Some t ->
                 (match opt_payload_of ctx t with
                  | Some _ -> Some t
                  | None ->
                      err e.espan
                        (Printf.sprintf
                           "Option.and_then closure returns %s; \
                            it must return an Option in sla unit 13"
                           (ty_name_of t)))
             | None -> (
                 match expected with
                 | Some ty
                   when opt_payload_of ctx ty <> None ->
                     Some ty
                 | _ ->
                     err e.espan
                       "cannot infer the Option.and_then result \
                        type in sla unit 13 (bind it with an \
                        Option<T> annotation or a use of the \
                        Some binder that names T)")))
      in
      { c with
        edesc =
          Closure
            ( params', cret',
              with_closure_ret ctx expected (fun () ->
                 rewrite_expr ctx subst env' ~expected body) ) }
  | Ident name
    when (not (List.mem_assoc name env))
         && Hashtbl.mem ctx.fn_sigs name ->
      (* slabob r8a: fn item as combinator argument
         ([and_then(parse_i64)]) *)
      rewrite_opt_closure ?expected ctx subst env e
        (rewrite_expr ctx subst env ~expected:None c)
        payload kind
  | Ident name ->
      check_ident ctx env c name;
      (match List.assoc_opt name env with
       | Some (Closure_ty (pts, ret)) ->
           (* shardAW: eta-expand a forwarded closure
              parameter ([x.and_then(f)], rt_option_bind)
              with its return type annotated, like the
              iterator map eta above; lowering's env does
              not carry the [Closure_ty] for a generic [F]
              parameter. *)
           let (params, call_args) =
             match kind with
             | `Unwrap_or_else | `Ok_or_else -> ([], [])
             | _ ->
                 ( [ { cpname = "__sla_opt_x";
                       cpty = Some payload } ],
                   [ { edesc = Ident "__sla_opt_x";
                       espan = e.espan } ] )
           in
           if List.length pts <> List.length params then
             err e.espan
               "Option combinator closure arity mismatch in \
                sla unit 13";
           rewrite_opt_closure ?expected ctx subst env e
             { c with
               edesc =
                 Closure
                   ( params,
                     Some (resolve_ty ctx subst e.espan ret),
                     { edesc = Call (name, call_args);
                       espan = e.espan } ) }
             payload kind
       | _ ->
           err e.espan
             "Option.map/and_then/unwrap_or_else argument must \
              be a closure literal or closure binding in sla \
              unit 13")
  | _ ->
      err e.espan
        "Option.map/and_then/unwrap_or_else argument must be a \
         closure literal or closure binding in sla unit 13"

(* slabob r8a: [Result] combinator closure rewriting,
   mirroring [rewrite_opt_closure]: [map]/[and_then] bind
   the ok payload, [map_err]/[unwrap_or_else] the err
   payload; the result enum is registered so the lowering
   finds its layout.  [and_then] must keep the error type
   (Rust's [E] is fixed), checked loudly. *)
and rewrite_res_closure ?expected ctx subst env (e : expr) (c : expr)
    ok_ty err_ty kind =
  let c =
    eta_fn_item ctx subst env
      ~arg_ty:
        (match kind with
         | `Map | `And_then -> ok_ty
         | `Map_err | `Unwrap_or_else -> err_ty)
      ~want_arity:1 c
  in
  match c.edesc with
  | Closure (params, cret, body) ->
      let cret' = closure_ret_ann ctx subst e.espan cret in
      let params' =
        List.map
          (fun (p : closure_param) ->
             { p with
               cpty = Option.map (resolve_ty ctx subst e.espan) p.cpty })
          params
      in
      let payload =
        match kind with
        | `Map | `And_then -> ok_ty
        | `Map_err | `Unwrap_or_else -> err_ty
      in
      let env' =
        match params' with
        | [ p ] -> (p.cpname, payload) :: env
        | _ ->
            err e.espan
              "Result.map/and_then/map_err/unwrap_or_else \
               take a one-parameter closure in the slabob \
               subset"
      in
      (* shardM2: annotation supplies the combinator result
         (see [rewrite_opt_closure]). *)
      let expected =
        match (kind, cret') with
        | `Map, Some t ->
            ignore (register_res ctx t err_ty);
            Some t
        | `Map_err, Some t ->
            ignore (register_res ctx ok_ty t);
            Some t
        | `And_then, Some t -> (
            match res_payloads_of ctx t with
            | Some (_, f) when f = err_ty -> Some t
            | Some (_, f) ->
                err e.espan
                  (Printf.sprintf
                     "Result.and_then closure return \
                      annotation is Result<_, %s>; the error \
                      type must stay %s in the slabob subset"
                     (ty_name_of f) (ty_name_of err_ty))
            | None ->
                err e.espan
                  (Printf.sprintf
                     "Result.and_then closure return \
                      annotation is %s; it must be a Result \
                      in the slabob subset"
                     (ty_name_of t)))
        | `Unwrap_or_else, Some t ->
            if not (ty_equiv t ok_ty) then
              err e.espan
                (Printf.sprintf
                   "Result.unwrap_or_else closure return \
                    annotation is %s, expected %s"
                   (ty_name_of t) (ty_name_of ok_ty));
            Some t
        | _, None -> (
        match kind with
        | `Unwrap_or_else -> Some ok_ty
        | `Map -> (
            match infer_ty ctx subst env' body with
            | Some u ->
                ignore (register_res ctx u err_ty);
                Some u
            | None -> (
                match expected with
                | Some ty -> (
                    match res_payloads_of ctx ty with
                    | Some (u, f) when f = err_ty ->
                        ignore (register_res ctx u err_ty);
                        Some u
                    | _ ->
                        err e.espan
                          "cannot infer the Result.map result \
                           type in the slabob subset")
                | None ->
                    err e.espan
                      "cannot infer the Result.map result type \
                       in the slabob subset"))
        | `Map_err -> (
            match infer_ty ctx subst env' body with
            | Some f ->
                ignore (register_res ctx ok_ty f);
                Some f
            | None -> (
                match expected with
                | Some ty -> (
                    match res_payloads_of ctx ty with
                    | Some (u, f) when u = ok_ty ->
                        ignore (register_res ctx ok_ty f);
                        Some f
                    | _ ->
                        err e.espan
                          "cannot infer the Result.map_err \
                           error type in the slabob subset")
                | None ->
                    err e.espan
                      "cannot infer the Result.map_err error \
                       type in the slabob subset"))
        | `And_then -> (
            match infer_ty ctx subst env' body with
            | Some t -> (
                match res_payloads_of ctx t with
                | Some (_, f) when f = err_ty -> Some t
                | Some (_, f) ->
                    err e.espan
                      (Printf.sprintf
                         "Result.and_then closure returns \
                          Result<_, %s>; the error type must \
                          stay %s in the slabob subset"
                         (ty_name_of f) (ty_name_of err_ty))
                | None ->
                    err e.espan
                      (Printf.sprintf
                         "Result.and_then closure returns %s; \
                          it must return a Result in the \
                          slabob subset"
                         (ty_name_of t)))
            | None -> (
                match expected with
                | Some ty -> (
                    match res_payloads_of ctx ty with
                    | Some (_, f) when f = err_ty -> Some ty
                    | _ ->
                        err e.espan
                          "cannot infer the Result.and_then \
                           result type in the slabob subset")
                | None -> (
                    (* fix7-b (demo 73): [Ok(v)] body -- the
                       error type is already fixed by the
                       receiver ([E] never changes across
                       [and_then]), so the result type is
                       [Result<typeof v, E>] even though
                       [infer_ty] of a bare [Ok(..)] is [None]
                       (it needs an expected type to name [E]).
                       This is the bob cli.rt chain shape
                       [opened().and_then(|f| Ok(..)).map_err(..)]
                       where the outer [map_err] rewrites its
                       receiver with no expected type. *)
                    let rec ok_payload = function
                      | { edesc = Ok_ctor v; _ } -> Some v
                      | { edesc = Unsafe_expr b; _ } -> (
                          match b.tail with
                          | Some tail -> ok_payload tail
                          | None -> None)
                      | _ -> None
                    in
                    match ok_payload body with
                    | Some v -> (
                        match infer_ty ctx subst env' v with
                        | Some u ->
                            Some
                              (Enum_ty
                                 (register_res ctx u err_ty))
                        | None when unanchored_int_expr v ->
                            Some
                              (Enum_ty
                                 (register_res ctx
                                    (Prim Sa_types.I32) err_ty))
                        | None ->
                            err e.espan
                              "cannot infer the Result.and_then \
                               result type in the slabob subset \
                               (bind it with a Result<T, E> \
                               annotation or a use of the Ok \
                               binder that names T)")
                    | None ->
                        err e.espan
                          "cannot infer the Result.and_then \
                           result type in the slabob subset \
                           (bind it with a Result<T, E> \
                           annotation or a use of the Ok binder \
                           that names T)"))))
      in
      { c with
        edesc =
          Closure
            ( params', cret',
              with_closure_ret ctx expected (fun () ->
                 rewrite_expr ctx subst env' ~expected body) ) }
  | Ident name
    when (not (List.mem_assoc name env))
         && Hashtbl.mem ctx.fn_sigs name ->
      rewrite_res_closure ?expected ctx subst env e
        (rewrite_expr ctx subst env ~expected:None c)
        ok_ty err_ty kind
  | Ident name ->
      check_ident ctx env c name;
      (match List.assoc_opt name env with
       | Some (Closure_ty (pts, ret)) ->
           (* shardAW: eta-expand like [rewrite_opt_closure]. *)
           let payload =
             match kind with
             | `Map | `And_then -> ok_ty
             | `Map_err | `Unwrap_or_else -> err_ty
           in
           if List.length pts <> 1 then
             err e.espan
               "Result combinator closure arity mismatch in \
                the slabob subset";
           rewrite_res_closure ?expected ctx subst env e
             { c with
               edesc =
                 Closure
                   ( [ { cpname = "__sla_res_x";
                         cpty = Some payload } ],
                     Some (resolve_ty ctx subst e.espan ret),
                     { edesc =
                         Call
                           ( name,
                             [ { edesc = Ident "__sla_res_x";
                                 espan = e.espan } ] );
                       espan = e.espan } ) }
             ok_ty err_ty kind
       | _ ->
           err e.espan
             "Result combinator argument must be a closure \
              literal or closure binding in the slabob subset")
  | _ ->
      err e.espan
        "Result combinator argument must be a closure \
         literal or closure binding in the slabob subset"

and rewrite_arm ctx subst env sty expected ?(scrut_shape = "...")
    (arm : match_arm) : match_arm =
  (* shardBV: peel every reference layer before naming an
     Option/Result scrutinee, mirroring [arm_env]: a
     [&&Option<T>] / [&&Result<T, E>] scrutinee (a let-bound
     reference taken by reference again) is the same match
     ergonomics shape as [&Option<T>], and peeling one
     layer left the pattern rejecting its own scrutinee
     type.  Non-Option/Result scrutinees keep their type:
     the enum branches below read it through [arm_env]. *)
  let sty =
    let rec peel = function
      | Ref_ty t | Mut_ref_ty t -> peel t
      | t -> t
    in
    match sty with
    | Some t
      when opt_payload_of ctx (peel t) <> None
           || res_payloads_of ctx (peel t) <> None ->
        Some (peel t)
    | other -> other
  in
  let opt_mangled () =
    match sty with
    | Some t ->
        (match opt_payload_of ctx t with
         | Some _ -> (match t with Enum_ty m -> m | _ -> assert false)
         | None ->
             err arm.pat.pspan
               (Printf.sprintf
                  "Option pattern on a scrutinee of type %s in \
                   sla unit 13 (the scrutinee must be an Option \
                   value)"
                  (ty_name_of t)))
    | None when ctx.validate ->
        (* shardAA: template validation under the identity
           substitution cannot name the return type of a
           generic FnMut parameter ([match (replace)(..)] in
           ococrt media_limit replace_media -- the Fn bound
           signature is dropped at parse like every bound).
           The concrete instantiation rewrites the body again
           with the closure's real return type and still
           errors there if it stays uninferable, so validation
           defaults the payload to ptr and moves on. *)
        register_opt ctx (Prim Sa_types.Ptr)
    | None ->
        err arm.pat.pspan
          (Printf.sprintf
             "cannot infer the scrutinee type of this match \
              on %s in sla unit 13 (bind the scrutinee with \
              a type annotation first)"
             scrut_shape)
  in
  let res_mangled () =
    match sty with
    | Some t ->
        (match res_payloads_of ctx t with
         | Some _ -> (match t with Enum_ty m -> m | _ -> assert false)
         | None ->
             err arm.pat.pspan
               (Printf.sprintf
                  "Result pattern on a scrutinee of type %s in \
                   sla unit 14 (the scrutinee must be a Result \
                   value)"
                  (ty_name_of t)))
    | None when ctx.validate ->
        register_res ctx (Prim Sa_types.Ptr) (Prim Sa_types.Ptr)
    | None ->
        err arm.pat.pspan
          (Printf.sprintf
             "cannot infer the scrutinee type of this match \
              on %s in sla unit 14 (bind the scrutinee with \
              a type annotation first)"
             scrut_shape)
  in
  let (pat', env') =
    match arm.pat.pdesc with
    | POk bindings | PEnum ("Result", "Ok", bindings) ->
        let m = res_mangled () in
        let payload =
          match sty with
          | Some t -> fst (Option.get (res_payloads_of ctx t))
          | None -> Prim Sa_types.Ptr (* validate default *)
        in
        (match bindings with
         | [ b ] ->
             ( { arm.pat with pdesc = PEnum (m, "Ok", bindings) },
               if b = "_" then env else (b, payload) :: env )
         | _ ->
             err arm.pat.pspan
               (Printf.sprintf
                  "pattern for variant 'Ok' binds %d payload \
                   value(s) but the variant has 1 (use _ to skip)"
                  (List.length bindings)))
    | PErr bindings | PEnum ("Result", "Err", bindings) ->
        let m = res_mangled () in
        let payload =
          match sty with
          | Some t -> snd (Option.get (res_payloads_of ctx t))
          | None -> Prim Sa_types.Ptr (* validate default *)
        in
        (match bindings with
         | [ b ] ->
             ( { arm.pat with pdesc = PEnum (m, "Err", bindings) },
               if b = "_" then env else (b, payload) :: env )
         | _ ->
             err arm.pat.pspan
               (Printf.sprintf
                  "pattern for variant 'Err' binds %d payload \
                   value(s) but the variant has 1 (use _ to skip)"
                  (List.length bindings)))
    | PEnum ("Result", v, _) ->
        err arm.pat.pspan
          (Printf.sprintf
             "Result has no variant '%s' in sla unit 14 (the \
              variants are Ok and Err)"
             v)
    | PSome bindings | PEnum ("Option", "Some", bindings) ->
        let m = opt_mangled () in
        let payload =
          match sty with
          | Some t -> Option.get (opt_payload_of ctx t)
          | None -> Prim Sa_types.Ptr (* validate default *)
        in
        (match bindings with
         | [ b ] ->
             ( { arm.pat with pdesc = PEnum (m, "Some", bindings) },
               if b = "_" then env else (b, payload) :: env )
         | _ ->
             err arm.pat.pspan
               (Printf.sprintf
                  "pattern for variant 'Some' binds %d payload \
                   value(s) but the variant has 1 (use _ to skip)"
                  (List.length bindings)))
    | PNone | PEnum ("Option", "None", _) ->
        let m = opt_mangled () in
        ({ arm.pat with pdesc = PEnum (m, "None", []) }, env)
    | PEnum ("Option", v, _) ->
        err arm.pat.pspan
          (Printf.sprintf
             "Option has no variant '%s' in sla unit 13 (the \
              variants are Some and None)"
             v)
    | PGenericEnum (name, targs, variant, bindings) ->
        let targs' =
          List.map (resolve_ty ctx subst arm.pat.pspan) targs
        in
        let mangled =
          instantiate_enum ctx arm.pat.pspan name targs'
        in
        (match sty with
         | Some (Enum_ty m) when m <> mangled ->
             err arm.pat.pspan
               (Printf.sprintf
                  "pattern for '%s' instantiation '%s' on a \
                   scrutinee of type %s in sla unit 21 S4d"
                  name mangled (ty_name_of (Enum_ty m)))
         | _ -> ());
        let pat' =
          { arm.pat with pdesc = PEnum (mangled, variant, bindings) }
        in
        (pat', arm_env ctx subst env sty { arm with pat = pat' })
    | PEnum (pe, pv, bindings) ->
        (* A plain [E::A(v)] pattern of a generic enum
           resolves against the scrutinee instantiation. *)
        let pat' =
          match sty with
          | Some (Enum_ty m)
            when Hashtbl.mem ctx.genums pe
                 && (match Hashtbl.find_opt ctx.inst_info m with
                     | Some (tname, _) -> tname = pe
                     | None -> false) ->
              { arm.pat with pdesc = PEnum (m, pv, bindings) }
          | _ -> arm.pat
        in
        (pat', arm_env ctx subst env sty { arm with pat = pat' })
    | PWildcard -> (arm.pat, arm_env ctx subst env sty arm)
  in
  let saved_borrow_params = !(ctx.borrow_params) in
  let rec shadowed = function
    | names when names == env -> []
    | (name, _) :: rest -> name :: shadowed rest
    | [] -> []
  in
  let names = shadowed env' in
  ctx.borrow_params :=
    List.filter (fun (name, _) -> not (List.mem name names))
      saved_borrow_params;
  let guard' =
    Option.map (rewrite_expr ctx subst env' ~expected:None) arm.guard
  in
  let result =
    { pat = pat'; guard = guard';
      body = rewrite_block ctx subst env' ~expected arm.body }
  in
  ctx.borrow_params := saved_borrow_params;
  result

and rewrite_block ctx subst env ~expected (b : block) : block =
  (* Block-scoped [using] (BI): a [Using_stmt] registers
     for the rest of this block (tail included) and is
     restored away at the block boundary, mirroring the
     referee scope chain. *)
  let saved_scopes = !(ctx.using_scopes) in
  let saved_closure_env = !(ctx.closure_env) in
  let saved_dyn_subst = !(ctx.dyn_subst) in
  let saved_borrow_params = !(ctx.borrow_params) in
  (* slabob R5-D: [let mut x = None] payload inference from
     later assignments in this block (nested blocks and
     match/if arms included): [x = Some(v)], [x = <Option
     expr>], and the [renew(&mut x, Some(v))] call shape.
     The inferred annotation is scoped to this block via
     [ctx.none_anns]; an uninferable [None] keeps the loud
     annotate-the-binding error. *)
  let saved_none_anns = !(ctx.none_anns) in
  let has_none_let =
    let rec in_block (blk : block) =
      List.exists in_stmt blk.stmts
      || (match blk.tail with
          | Some e -> in_expr e
          | None -> false)
    and in_stmt (s : stmt) =
      match s.sdesc with
      | Let (_, None, { edesc = None_ctor; _ }) -> true
      | Block_stmt blk | Arena_block blk -> in_block blk
      | While (_, blk) | For (_, _, _, blk)
      | For_keys (_, _, blk) ->
          in_block blk
      | Expr_stmt e -> in_expr e
      | Let (_, _, v) | Let_const (_, _, v) -> in_expr v
      | Place_assign (_, _, v) -> in_expr v
      | Return (Some e) -> in_expr e
      | _ -> false
    and in_expr (e : expr) =
      match e.edesc with
      | If_expr (_, t, el) ->
          in_block t
          || (match el with Some blk -> in_block blk | None -> false)
      | Match_expr (_, arms) ->
          List.exists
            (fun (arm : match_arm) -> in_block arm.body)
            arms
      | Unsafe_expr blk -> in_block blk
      | _ -> false
    in
    in_block b
  in
  if has_none_let then begin
    (* Names actually bound by an unannotated [let x = None]
       in this block: only those may take an inferred
       annotation (a same-named assignment/return of some
       other binding must not type an inner [None]). *)
    let none_names =
      let rec in_block (blk : block) acc =
        let acc = List.fold_left in_stmt acc blk.stmts in
        match blk.tail with
        | Some e -> in_expr e acc
        | None -> acc
      and in_stmt acc (s : stmt) =
        match s.sdesc with
        | Let (name, None, { edesc = None_ctor; _ }) -> name :: acc
        | Block_stmt blk | Arena_block blk -> in_block blk acc
        | While (_, blk) | For (_, _, _, blk)
        | For_keys (_, _, blk) ->
            in_block blk acc
        | Expr_stmt e -> in_expr e acc
        | Let (_, _, v) | Let_const (_, _, v) -> in_expr v acc
        | Place_assign (_, _, v) -> in_expr v acc
        | Return (Some e) -> in_expr e acc
        | _ -> acc
      and in_expr (e : expr) acc =
        match e.edesc with
        | If_expr (_, t, el) ->
            let acc = in_block t acc in
            (match el with
             | Some blk -> in_block blk acc
             | None -> acc)
        | Match_expr (_, arms) ->
            List.fold_left
              (fun acc (arm : match_arm) -> in_block arm.body acc)
              acc arms
        | Unsafe_expr blk -> in_block blk acc
        | _ -> acc
      in
      in_block b []
    in
    let found = ref [] in
    let record name payload =
      if
        List.mem name none_names
        && not (List.mem_assoc name !found)
      then
        found :=
          (name, Enum_ty (register_opt ctx payload)) :: !found
    in
    (* Payload of an [Option<T>] type in either resolved
       ([Enum_ty] opt instantiation) or surface
       ([Generic_ty ("Option", [T])]) form, through a
       [&]/[&mut] borrow. *)
    let option_payload_ty span t =
      let t =
        match t with
        | Ref_ty inner | Mut_ref_ty inner -> inner
        | t -> t
      in
      match opt_payload_of ctx t with
      | Some _ as hit -> hit
      | None -> (
          match t with
          | Generic_ty ("Option", [ p ]) -> (
              try Some (resolve_ty ctx subst span p)
              with _ -> None)
          | _ -> None)
    in
    let scan_env = ref env in
    let payload_of_value (v : expr) =
      match v.edesc with
      | Some_ctor { edesc = Int_lit _; _ } ->
          (* an unsuffixed integer literal payload widens to
             the [i64] the assignment site would infer *)
          Some (Prim Sa_types.I64)
      | Some_ctor inner -> infer_ty ctx subst !scan_env inner
      | _ -> (
          match infer_ty ctx subst !scan_env v with
          | Some t -> opt_payload_of ctx t
          | None -> None)
    in
    let rec scan_block (blk : block) =
      List.iter scan_stmt blk.stmts;
      Option.iter scan_expr blk.tail
    and scan_stmt (s : stmt) =
      match s.sdesc with
      | Place_assign ({ edesc = Ident name; _ }, None, v) -> (
          match payload_of_value v with
          | Some payload -> record name payload
          | None -> scan_expr v)
      | Expr_stmt e -> scan_expr e
      | Block_stmt blk | Arena_block blk -> scan_block blk
      | While (_, blk) | For (_, _, _, blk)
      | For_keys (_, _, blk) ->
          scan_block blk
      | Let (name, ann, v) | Let_const (name, ann, v) ->
          scan_expr v;
          let ty =
            match ann with
            | Some t -> (
                try Some (resolve_ty ctx subst s.sspan t)
                with _ -> None)
            | None -> (
                try infer_ty ctx subst !scan_env v
                with _ -> None)
          in
          (match ty with
           | Some t -> scan_env := (name, t) :: !scan_env
           | None -> ())
      | Return (Some ({ edesc = Ident name; _ } as e)) ->
          (* [return lay] against an [Option<T>] return type
             (bob read material, with the tail form below) *)
          (match option_payload_ty s.sspan ctx.cur_ret with
           | Some payload -> record name payload
           | None -> ());
          scan_expr e
      | Return (Some e) -> scan_expr e
      | Place_assign (_, _, v) -> scan_expr v
      | Nullish_assign (_, v) -> scan_expr v
      | _ -> ()
    and scan_expr (e : expr) =
      match e.edesc with
      | Call (_, args) | Method_call (_, _, args)
      | Assoc_call (_, _, args) ->
          (* [&mut lay] passed where the callee parameter is
             [&mut Option<T>] fixes the payload (bob read
             [self.map(.., &mut lay, got)] with
             [lay: &mut Option<Lay>]).  Params exclude [self];
             an assoc call may carry the receiver as a leading
             argument, so alignment is by arity. *)
          let decl_params =
            let of_decl (f : func_decl) = Some f.params in
            match e.edesc with
            | Call (fname, _) -> (
                match Hashtbl.find_opt ctx.fn_sigs fname with
                | Some f -> of_decl f
                | None -> (
                    match Hashtbl.find_opt ctx.gfns fname with
                    | Some f -> of_decl f
                    | None -> None))
            | Method_call (recv, mname, _) -> (
                let recv_name =
                  match
                    try infer_ty ctx subst !scan_env recv
                    with _ -> None
                  with
                  | Some
                      (Struct_ty n | Enum_ty n
                      | Ref_ty (Struct_ty n | Enum_ty n)
                      | Mut_ref_ty (Struct_ty n | Enum_ty n)
                      | Box_ty (Struct_ty n | Enum_ty n)
                      | Rc_ty (_, (Struct_ty n | Enum_ty n))) ->
                      Some n
                  | _ -> None
                in
                match recv_name with
                | Some n -> (
                    match Hashtbl.find_opt ctx.methods (n, mname) with
                    | Some (f, _) -> of_decl f
                    | None -> (
                        match
                          Hashtbl.find_opt ctx.gmethods (n, mname)
                        with
                        | Some (f, _, _) -> of_decl f
                        | None -> None))
                | None -> None)
            | Assoc_call (tname, mname, _) -> (
                match Hashtbl.find_opt ctx.methods (tname, mname) with
                | Some (f, _) -> of_decl f
                | None -> None)
            | _ -> None
          in
          (match decl_params with
           | Some params ->
               let offset =
                 List.length args - List.length params
               in
               if offset = 0 || offset = 1 then
                 List.iteri
                   (fun i (a : expr) ->
                      match a.edesc with
                      | Ref_mut { edesc = Ident name; _ }
                      | Ref { edesc = Ident name; _ } -> (
                          let pi = i - offset in
                          if pi >= 0 && pi < List.length params then
                            match
                              option_payload_ty e.espan
                                (List.nth params pi).pty
                            with
                            | Some payload -> record name payload
                            | None -> ())
                      | _ -> ())
                   args
           | None -> ());
          List.iter
            (fun (a : expr) ->
               match a.edesc with
               | Ref_mut { edesc = Ident name; _ }
               | Ref { edesc = Ident name; _ } ->
                   List.iter
                     (fun (other : expr) ->
                        if other != a then
                          match payload_of_value other with
                          | Some payload -> record name payload
                          | None -> ())
                     args
               | _ -> ())
            args;
          List.iter scan_expr args
      | If_expr (c, t, el) ->
          scan_expr c;
          scan_block t;
          Option.iter scan_block el
      | Match_expr (scrut, arms) ->
          let sty =
            try infer_ty ctx subst !scan_env scrut
            with _ -> None
          in
          List.iter
            (fun (arm : match_arm) ->
               let saved = !scan_env in
               scan_env := arm_env ctx subst saved sty arm;
               scan_block arm.body;
               scan_env := saved)
            arms
      | Unsafe_expr blk -> scan_block blk
      | _ -> ()
    in
    scan_block b;
    (* Block tail [lay] against an [Option<T>] expected
       type: the fn-body block's expected is the return
       type (bob read material [let mut lay = None; ..
       self.map(.., &mut lay, ..); lay]). *)
    (match (b.tail, expected) with
     | Some ({ edesc = Ident name; _ } as tail), Some t -> (
         match option_payload_ty tail.espan t with
         | Some payload -> record name payload
         | None -> ())
     | _ -> ());
    ctx.none_anns := !found @ saved_none_anns
  end;
  (* slabob r8a: [let mut out = room(n)] -- a generic call
     whose type parameter only appears in the return type
     gets its annotation from later uses in this block:
     [out.push(v)]/[out.put(v)] element type, or the block
     tail / return position expected type. *)
  let saved_gen_anns = !(ctx.gen_anns) in
  let gen_lets =
    let rec collect_block (blk : block) acc =
      (* shardAA: the tail expression counts too -- a [vec!]
         expansion in tail position ([vec![(pos, None)]]
         against [Vec<(i64, Option<String>)>], ococrt
         media_limit boundary) binds [__slabob_v] inside an
         [if true] tail, invisible to a statements-only
         collect. *)
      let acc = List.fold_left collect_stmt acc blk.stmts in
      match blk.tail with
      | Some e -> collect_expr acc e
      | None -> acc
    and collect_stmt acc (s : stmt) =
      match s.sdesc with
      | Let (name, None, { edesc = Call (fname, _); _ })
        when Hashtbl.mem ctx.gfns fname ->
          name :: acc
      | Let (name, None, { edesc = Array_lit _; _ }) ->
          name :: acc
      | Let (name, None, { edesc = Array_repeat _; _ }) ->
          (* [let (mut to, mut n) = ([0; 256], 0)] binds
             [to] directly to the repeat; its element type
             comes from a later [&mut to] parameter
             ([letter(.., &mut [u8; 256], ..)], bob text). *)
          name :: acc
      | Let
          ( name,
            None,
            { edesc = Call ("__sla_uninit", _); _ } ) ->
          name :: acc
      | Let (name, None, { edesc = Ok_ctor _ | Err_ctor _; _ }) ->
          name :: acc
      | Let
          ( name,
            None,
            { edesc =
                Assoc_call (("Vec" | "VecDeque" | "GrowVec"), ("new" | "with_capacity"), _);
              _ } ) ->
          name :: acc
      | Let
          ( name,
            None,
            { edesc =
                Assoc_call
                  ( "Box",
                    "new",
                    [ { edesc =
                          Assoc_call
                            ( ("Vec" | "GrowVec"),
                              ("new" | "with_capacity"), _ );
                        _ } ] );
              _ } ) ->
          (* shardAA: [let mut sizes = Box::new(Vec::new())]
             (ococrt media_limit bound) binds its element
             from later deref assignments. *)
          name :: acc
      | Let
          ( name,
            None,
            { edesc = Method_call (_, mname, []); _ } )
        when try_into_is_name mname
             && try_into_turbofish_target mname = None ->
          (* [let r = s.try_into()] binds its target from
             later uses in this block (a match [Ok] binder
             use, a [Result] parameter, the return type) *)
          name :: acc
      | (Let (name, None, v) | Let_const (name, None, v))
        when expr_has_unbound_chunk v ->
          (* [let r = s.first_chunk()] / [let r =
             s.and_then(|x| x.first_chunk())] binds its
             length from later uses in this block (a match
             [Some] binder use, an [Option] parameter, the
             return type) *)
          name :: acc
      | Block_stmt blk | Arena_block blk -> collect_block blk acc
      | While (_, blk) | For (_, _, _, blk)
      | For_keys (_, _, blk) ->
          collect_block blk acc
      | Expr_stmt e -> collect_expr acc e
      | Let (_, _, v) | Let_const (_, _, v) -> collect_expr acc v
      | Place_assign (_, _, v) -> collect_expr acc v
      | Return (Some e) -> collect_expr acc e
      | _ -> acc
    and collect_expr acc (e : expr) =
      match e.edesc with
      | If_expr (_, t, el) ->
          let acc = collect_block t acc in
          (match el with
           | Some blk -> collect_block blk acc
           | None -> acc)
      | Match_expr (_, arms) ->
          List.fold_left
            (fun acc (arm : match_arm) ->
               collect_block arm.body acc)
            acc arms
      | Unsafe_expr blk -> collect_block blk acc
      | _ -> acc
    in
    collect_block b []
  in
  (* Epoch123: [let mut v = Box::new(Vec::new())] lets
     (shardAA gen-let collect above); a later [v.push(x)]
     records [Box<Vec<elem>>], not [Vec<elem>].  Inference
     of the initializer is [None] ([Vec::new] element
     unknown), so the scan env cannot tell the push arm. *)
  let box_vec_lets =
    let rec go_block (blk : block) acc =
      let acc = List.fold_left go_stmt acc blk.stmts in
      match blk.tail with
      | Some e -> go_expr acc e
      | None -> acc
    and go_stmt acc (s : stmt) =
      match s.sdesc with
      | Let
          ( name,
            None,
            { edesc =
                Assoc_call
                  ( "Box",
                    "new",
                    [ { edesc =
                          Assoc_call
                            ( ("Vec" | "GrowVec"),
                              ("new" | "with_capacity"), _ );
                        _ } ] );
              _ } ) ->
          name :: acc
      | Block_stmt blk | Arena_block blk -> go_block blk acc
      | While (_, blk) | For (_, _, _, blk)
      | For_keys (_, _, blk) ->
          go_block blk acc
      | Expr_stmt e -> go_expr acc e
      | Let (_, _, v) | Let_const (_, _, v) -> go_expr acc v
      | Place_assign (_, _, v) -> go_expr acc v
      | Return (Some e) -> go_expr acc e
      | _ -> acc
    and go_expr acc (e : expr) =
      match e.edesc with
      | If_expr (_, t, el) ->
          let acc = go_block t acc in
          (match el with
           | Some blk -> go_block blk acc
           | None -> acc)
      | Match_expr (_, arms) ->
          List.fold_left
            (fun acc (arm : match_arm) -> go_block arm.body acc)
            acc arms
      | Unsafe_expr blk -> go_block blk acc
      | _ -> acc
    in
    go_block b []
  in
  if gen_lets <> [] then begin
    let found = ref [] in
    let record name ty =
      if
        (* slabob bob-feed: [__slabob_v] is always the
           [vec!] expansion Vec; a bogus expected type
           propagated through [Some(vec![..])] in a closure
           (bob lang.rt inst) must not annotate it [i64]. *)
        not
          (name = "__slabob_v"
           && (match ty with
               | Vec_ty (Prim Sa_types.I32) ->
                   (* shardAA: [vec![msg(..), ..]] -- i32 is
                      the inference default, not an element
                      type (ococrt media_limit driver). *)
                   true
               | Vec_ty _ -> false
               | _ -> true))
        && (List.mem name gen_lets
         || List.exists
              (fun g ->
                 String.length name > String.length g
                 && String.sub name 0 (String.length g) = g)
              gen_lets)
        && not (List.mem_assoc name !found)
      then begin
        found := (name, ty) :: !found
      end
    in
    (* slabob r9h: a slice parameter is a borrow coercion
       site, not the binding's own type: [store(&mut row,
       ..)] against [&mut [f32]] must not annotate the
       [filled(..)] binding [row] as [&[f32]] (bob
       render.rt:5226 [out.put(row)] then rejected the
       slice against [Vec<f64>]).  The element type alone
       cannot choose Vec/array/slice, so record nothing and
       let the initializer / other uses bind it. *)
    let record_param name (pp : param) =
      match pp.pty with
      | Slice_ty _ -> ()
      | _ ->
          (* slabob r9r: a parameter type outranks a
             push-element inference ([l.put((x, y))] then
             [extrude2d(&l)] -- the tuple literal alone
             reads as an array element). *)
          let ty =
            if pp.pref then
              match pp.pty with
              | Vec_ty _ | Struct_ty _ | Enum_ty _ | Array_ty _
              | Map_ty _ | Set_ty _ ->
                  pp.pty
              | t -> t
            else pp.pty
          in
          if
            List.mem name gen_lets
            || List.exists
                 (fun g ->
                    String.length name > String.length g
                    && String.sub name 0 (String.length g) = g)
                 gen_lets
          then
            found := (name, ty) :: List.remove_assoc name !found
    in
    let scan_env = ref env in
    (* slabob r8a: tuple-destructured bindings whose type
       only appears at a later assignment ([let (.., mut r)
       = (.., Ok(())); r = prepare_frame(..);]) connect the
       tuple element to the assigned type. *)
    let links = ref [] in
    let assign_tys = ref [] in
    (* [let r = s.try_into()] bindings awaiting a target
       from a later match's [Ok] binder uses *)
    let try_into_lets = ref [] in
    (* [let r = s.first_chunk()] bindings awaiting a length
       from a later match's [Some] binder uses *)
    let chunk_lets = ref [] in
    let safe_infer e =
      try infer_ty ctx subst !scan_env e with _ -> None
    in
    let rec scan_block (blk : block) =
      List.iter scan_stmt blk.stmts;
      (match blk.tail with
       | Some { edesc = Ident name; _ } -> (
           match expected with
           | Some ty when blk == b || name = "__slabob_v" ->
               (* slabob r9r: the block's expected type
                  outranks a push-element inference for the
                  tail binding ([let v: Vec<(u32,u32)> =
                  vec![(40,2)]] -- the tuple literal alone
                  reads as an array element).  shardAA: the
                  [vec!] expansion block is nested inside an
                  [if true] wrapper, so its tail block is
                  never [b] itself; [__slabob_v] is always
                  that expansion's Vec, and the expected type
                  must outrank the push inference there too
                  ([vec![(pos, None)]] against
                  [Vec<(i64, Option<String>)>], ococrt
                  media_limit boundary).  Epoch123 guard:
                  nested [vec!] expansions reuse the name
                  [__slabob_v] ([vec![vec![false; n]; n]],
                  ococrt qr modules), and [expected] here
                  is the outer block's type for every
                  nested tail; when [ty] is exactly
                  [Vec<recorded>] the recorded type is the
                  inner expansion's Vec and the expected
                  type belongs to the outer one, so the
                  override must not fire (it annotated the
                  inner Vec with the outer type and the
                  resize fill read as [i1]). *)
               let nested_vec_expected =
                 match
                   (List.assoc_opt "__slabob_v" !found, ty)
                 with
                 | Some found_ty, Vec_ty elem ->
                     elem = found_ty
                 | _ -> false
               in
               (* shardAR mirror: when the recorded type is
                  exactly [Vec<ty>] the recorded type is the
                  outer expansion's Vec and this tail is a
                  nested expansion's (its type is [ty], one
                  level shallower); the override must not
                  fire either, or it annotates the outer
                  Vec with the inner type
                  ([vec![vec![..]]].into_iter().flatten()
                  .collect()] against [Vec<String>]). *)
               let nested_vec_recorded =
                 match List.assoc_opt "__slabob_v" !found with
                 | Some (Vec_ty elem) -> elem = ty
                 | _ -> false
               in
               let nested_vec_expected =
                 nested_vec_expected || nested_vec_recorded
               in
               (* shardAU: [expected] is the enclosing
                  block's type, so an unrelated [vec!] let
                  earlier in the same function ([let mut
                  bins = vec![(Bin, usize, Bin); B * 3];]
                  in a function returning [Vec<Node>], bob
                  render split) saw its expansion tail
                  annotated with the return type, overriding
                  the push inference [Vec<(Bin, usize,
                  Bin)>] and rejecting the repeat push
                  against [Node].  The override is a
                  refinement of the push inference, not a
                  replacement: it only fires when the
                  recorded element and the expected element
                  have the same shape (tuple against tuple,
                  prim against prim, Option against Option,
                  nested containers recursively), as in the
                  shardAA [vec![(pos, None)]] case.  With
                  no recorded push type there is nothing to
                  refine, so the enclosing expected type
                  does not annotate the expansion either. *)
               let slabob_expected_ok =
                 if name <> "__slabob_v" || blk == b then true
                 else
                   let rec elem_compat a b =
                     if a = b then true
                     else
                       match (a, b) with
                       | Prim _, Prim _ -> true
                       | Struct_ty x, Struct_ty y ->
                           let tuple_name n =
                             String.starts_with
                               ~prefix:"__SlaTuple" n
                             || String.starts_with
                                  ~prefix:"__SlaPair" n
                           in
                           tuple_name x && tuple_name y
                       | Enum_ty _, Enum_ty _ ->
                           (opt_payload_of ctx a <> None
                            && opt_payload_of ctx b <> None)
                           || (res_payloads_of ctx a <> None
                               && res_payloads_of ctx b <> None)
                       | Vec_ty x, Vec_ty y -> elem_compat x y
                       | Slice_ty x, Slice_ty y ->
                           elem_compat x y
                       | Array_ty (x, _), Array_ty (y, _) ->
                           elem_compat x y
                       | (Ref_ty x | Mut_ref_ty x),
                         (Ref_ty y | Mut_ref_ty y) ->
                           elem_compat x y
                       | Box_ty x, Box_ty y -> elem_compat x y
                       | Rc_ty (_, x), Rc_ty (_, y) ->
                           elem_compat x y
                       | _ -> false
                   in
                   match
                     (List.assoc_opt "__slabob_v" !found, ty)
                   with
                   | Some (Vec_ty found_elem), Vec_ty exp_elem ->
                       elem_compat found_elem exp_elem
                   | _ -> false
               in
               if
                 slabob_expected_ok
                 && not (name = "__slabob_v" && nested_vec_expected)
                 && (List.mem name gen_lets
                  || List.exists
                       (fun g ->
                          String.length name > String.length g
                          && String.sub name 0 (String.length g) = g)
                       gen_lets)
                 && not
                      (name = "__slabob_v"
                       && (match ty with
                           | Vec_ty _ -> false
                           | _ -> true))
               then
                 found :=
                   (name, ty)
                   :: List.remove_assoc name !found;
               (* shardAA: [let mut v = vec![(pos, None)];
                  v.extend(..); v] against
                  [Vec<(i64, Option<String>)>] (ococrt
                  media_limit opt) -- the tail binding's
                  initializer is the [vec!] expansion, so the
                  expected type annotates [__slabob_v] too,
                  outranking its push inference. *)
               (match ty with
                | Vec_ty _
                  when not nested_vec_expected
                       && List.mem "__slabob_v" gen_lets
                       && List.exists
                            (fun (s : stmt) ->
                               match s.sdesc with
                               | Let (n, None, { edesc = If_expr _; _ })
                               | Let_const
                                   (n, None, { edesc = If_expr _; _ }) ->
                                   n = name
                               | _ -> false)
                            blk.stmts ->
                    found :=
                      ("__slabob_v", ty)
                      :: List.remove_assoc "__slabob_v" !found
                | _ -> ())
           | Some ty -> record name ty
           | None -> ())
       | Some e -> scan_expr e
       | None -> ())
    and scan_stmt (s : stmt) =
      match s.sdesc with
      | Let
          ( name,
            None,
            { edesc =
                Index
                  ( { edesc = Ident tmp; _ },
                    { edesc = Int_lit (lex, _); _ } );
              _ } )
        when List.mem tmp gen_lets ->
          links := (name, tmp, lex) :: !links
      | Let (name, ann, v) | Let_const (name, ann, v) ->
          (match v.edesc with
           | Method_call (recv, mname, [])
             when ann = None && try_into_is_name mname
                  && List.mem name gen_lets ->
               if not (List.mem_assoc name !try_into_lets) then
                 try_into_lets := (name, recv) :: !try_into_lets
           | _ when ann = None && expr_has_unbound_chunk v
                    && List.mem name gen_lets ->
               if not (List.mem name !chunk_lets) then
                 chunk_lets := name :: !chunk_lets
           | Ident other when ann <> None ->
               (match ann with
                | Some t -> (
                    match
                      try Some (resolve_ty ctx subst s.sspan t)
                      with _ -> None
                    with
                    | Some ty -> record other ty
                    | None -> ())
                | None -> ())
           | _ -> ());
          scan_expr v;
          let ty =
            match ann with
            | Some t -> (
                try Some (resolve_ty ctx subst s.sspan t)
                with _ -> None)
            | None -> (
                try safe_infer v
                with _ -> None)
          in
          (match ty with
           | Some t -> scan_env := (name, t) :: !scan_env
           | None -> ())
      | Expr_stmt e -> scan_expr e
      | Block_stmt blk | Arena_block blk -> scan_block blk
      | While (c, blk) ->
          scan_expr c;
          scan_block blk
      | For (_, lo, hi, blk) ->
          scan_expr lo;
          scan_expr hi;
          scan_block blk
      | For_keys (name, recv, blk) ->
          scan_expr recv;
          let saved = !scan_env in
          (match safe_infer recv with
           | Some (Iter_ty elem) ->
               scan_env := (name, elem) :: !scan_env
           | Some (Vec_ty elem) ->
               scan_env := (name, Ref_ty elem) :: !scan_env
           | Some (Ref_ty (Vec_ty elem))
           | Some (Mut_ref_ty (Vec_ty elem)) ->
               scan_env := (name, Ref_ty elem) :: !scan_env
           | Some (Slice_ty elem) ->
               scan_env := (name, Ref_ty elem) :: !scan_env
           | _ -> ());
          scan_block blk;
          scan_env := saved
      | Return (Some ({ edesc = Ident name; _ } as e)) ->
          if ctx.cur_ret <> Prim Sa_types.Void then
            record name ctx.cur_ret;
          scan_expr e
      | Return (Some e) -> scan_expr e
      | Place_assign
          ( place,
            _,
            { edesc =
                Index
                  ( { edesc = Ident name; _ },
                    { edesc = Int_lit (lex, _); _ } );
              _ } ) ->
          (match safe_infer place with
           | Some ty -> record (name ^ "\x00" ^ lex) ty
           | None -> ());
          scan_expr place
      | Place_assign ({ edesc = Ident name; _ }, _, v) ->
          (match
             match v.edesc with
             | Err_ctor payload ->
                 Option.map
                   (fun pt ->
                      Generic_ty
                        ("Result", [ Prim Sa_types.Void; pt ]))
                   (safe_infer payload)
             | _ -> safe_infer v
           with
           | Some ty ->
               record name ty;
               if not (List.mem_assoc name !assign_tys) then
                 assign_tys := (name, ty) :: !assign_tys
           | None -> ());
          scan_expr v
      | Place_assign
          ({ edesc = Deref { edesc = Ident name; _ }; _ }, _, v)
        when List.mem name gen_lets ->
          (* shardAA: [let mut sizes = Box::new(Vec::new());
             *sizes = vec![size] ..] (ococrt media_limit
             bound): the deref assignment types the Box. *)
          (match safe_infer v with
           | Some ty -> record name (Box_ty ty)
           | None -> (
               (* [vec![size]] expansion push inside the
                  assigned block names the element. *)
               let rec find_push (e : expr) =
                 match e.edesc with
                 | Method_call (_, "push", [ arg ]) ->
                     safe_infer arg
                 | Unsafe_expr blk -> find_block blk
                 | If_expr (_, then_b, else_b) -> (
                     match find_block then_b with
                     | Some _ as hit -> hit
                     | None -> (
                         match else_b with
                         | Some b -> find_block b
                         | None -> None))
                 | _ -> None
               and find_block blk =
                 match
                   List.find_map
                     (fun (s : stmt) ->
                        match s.sdesc with
                        | Expr_stmt e -> find_push e
                        | Let (_, _, v) | Let_const (_, _, v) ->
                            find_push v
                        | Block_stmt b | Arena_block b ->
                            find_block b
                        | _ -> None)
                     blk.stmts
                 with
                 | Some _ as hit -> hit
                 | None -> (
                     match blk.tail with
                     | Some t -> find_push t
                     | None -> None)
               in
               match find_push v with
               | Some elem ->
                   record name
                     (Box_ty
                        (Vec_ty (container_elem_ty ctx elem)))
               | None ->
                   (* [vec![size]] where [size] is an
                      unannotated closure parameter of a
                      generic FnMut bound ([for_each_media]
                      in bound): the bound signature is not
                      in the scan env, and the translator's
                      Box-capture Vecs hold i64 sizes/counts. *)
                   record name
                     (Box_ty (Vec_ty (Prim Sa_types.I64)))));
          scan_expr v
      | Place_assign (place, _, v) ->
          scan_expr place;
          scan_expr v
      | Nullish_assign (place, v) ->
          scan_expr place;
          scan_expr v
      | _ -> ()
    and scan_expr (e : expr) =
      match e.edesc with
      | Method_call
          ( recv,
            ("push" | "push_back" | "push_front" | "put" | "push_within_capacity"),
            [ v ] ) ->
          let rec recv_names e =
            match e.edesc with
            | Ident name -> [ name ]
            | Ref inner | Ref_mut inner | Borrow inner ->
                recv_names inner
            | If_expr (_, t, Some el) ->
                (match t.tail with
                 | Some tail -> recv_names tail
                 | None -> [])
                @ (match el.tail with
                   | Some tail -> recv_names tail
                   | None -> [])
            | _ -> []
          in
          (match safe_infer v with
           | Some (Prim Sa_types.I32)
             when (match v.edesc with
                   | Call _ | Method_call _ | Assoc_call _
                   | Apply _ ->
                       true
                   | _ -> false) ->
               (* shardAA: [vec![msg(..), ..]] (ococrt
                  media_limit driver): a call push whose
                  return type inference defaulted to i32
                  must not annotate [__slabob_v] Vec<i32>;
                  a later use ([measure_media(msgs)])
                  records the real element type. *)
               ()
           | Some elem ->
               List.iter
                 (fun name ->
                    let ty =
                      (* Epoch123: [let mut v =
                         Box::new(Vec::new()); v.push(20)]
                         (test_sla r8cb) -- shardAA collects
                         such lets as gen lets, so the push
                         record must keep the Box wrapper
                         or the let annotation becomes
                         [Vec<i32>] and [Box::new] is
                         rejected against it. *)
                      if List.mem name box_vec_lets then
                        Box_ty
                          (Vec_ty
                             (container_elem_ty ctx elem))
                      else
                        Vec_ty (container_elem_ty ctx elem)
                    in
                    (* Epoch123: nested [vec!] expansions
                       reuse [__slabob_v]; the inner
                       expansion's push records first
                       ([Vec<bool>]) and [record] is
                       first-wins, so the outer push
                       ([Vec<Vec<bool>>], ococrt qr
                       modules) never annotated the outer
                       let.  When the new type is exactly
                       [Vec<recorded>] this push is the
                       outer expansion's and overrides;
                       the inner let re-derives its own
                       annotation from its block's scan at
                       rewrite time. *)
                    if
                      name = "__slabob_v"
                      && (match
                            List.assoc_opt name !found
                          with
                          | Some found_ty ->
                              ty = Vec_ty found_ty
                          | None -> false)
                    then
                      found :=
                        (name, ty)
                        :: List.remove_assoc name !found
                    else record name ty)
                 (recv_names recv)
           | None -> ());
          scan_expr recv;
          scan_expr v
      | Call (fname, args) ->
          let sig_opt =
            match Hashtbl.find_opt ctx.fn_sigs fname with
            | Some f -> Some f
            | None ->
                if Hashtbl.mem ctx.gfns fname then
                  try
                    let targs =
                      infer_generic_targs ctx subst !scan_env e
                        fname args
                    in
                    let mangled =
                      instantiate_fn ctx e.espan fname targs
                    in
                    Hashtbl.find_opt ctx.fn_sigs mangled
                  with _ -> None
                else None
          in
          (* rt2sa bob-next: a generic callee's instantiated
             parameter type may be inferred from the argument
             itself ([empty(&mut corners)] reads corners'
             initializer type [[f64; 8]; 3]); recording it
             overwrote the concrete [point(&mut corners)]
             annotation ([[f32; 8]; 3]) with the circular
             one.  A generic parameter binds a gen let only
             when its type variables are also bound by a
             sibling parameter ([replace_by(&mut r, eval())]
             binds [r] from the second argument). *)
          (match sig_opt with
           | Some f when List.length f.params = List.length args ->
               let template_params =
                 match Hashtbl.find_opt ctx.gfns fname with
                 | Some t -> Some t.params
                 | None -> None
               in
               List.iteri
                 (fun i (pp : param) ->
                    let a = List.nth args i in
                    let binds =
                      match template_params with
                      | None -> true
                      | Some tps ->
                          if List.length tps <> List.length args
                          then false
                          else
                            let vars =
                              ty_var_names (List.nth tps i).pty
                            in
                            vars = []
                            || List.exists
                                 (fun v ->
                                    List.exists
                                      (fun (j, (tp : param)) ->
                                         j <> i
                                         && List.mem v
                                              (ty_var_names tp.pty))
                                      (List.mapi
                                         (fun j tp -> (j, tp))
                                         tps))
                                 vars
                    in
                    if binds then
                      match a.edesc with
                      | Ident name
                      | Ref { edesc = Ident name; _ }
                      | Ref_mut { edesc = Ident name; _ }
                      | Borrow { edesc = Ident name; _ } ->
                          record_param name pp
                      | _ -> ())
                 f.params
           | _ -> ());
          List.iter scan_expr args
      | Method_call (recv, mname, args) ->
          (match safe_infer recv with
           | Some ty -> (
               let rec strip = function
                 | Ref_ty t | Mut_ref_ty t | Box_ty t
                 | Rc_ty (_, t) ->
                     strip t
                 | t -> t
               in
               match strip ty with
               | Struct_ty tname | Enum_ty tname -> (
                   match slabob_user_method ctx tname mname with
                   | Some (f, _)
                     when List.length f.params
                          = List.length args
                          || List.length f.params
                             = List.length args + 1 ->
                       let params =
                         if
                           List.length f.params
                           = List.length args + 1
                         then List.tl f.params
                         else f.params
                       in
                       List.iter2
                         (fun (pp : param) a ->
                            match a.edesc with
                            | Ident name
                            | Ref { edesc = Ident name; _ }
                            | Ref_mut
                                { edesc = Ident name; _ }
                            | Borrow { edesc = Ident name; _ } ->
                                record_param name pp
                            | _ -> ())
                         params args
                   | _ -> ())
               | _ -> ())
           | None -> ());
          scan_expr recv;
          List.iter scan_expr args
      | Assoc_call (_, _, args) | Generic_call (_, _, args) ->
          List.iter scan_expr args
      | If_expr (c, t, el) ->
          scan_expr c;
          scan_block t;
          Option.iter scan_block el
      | Match_expr (scrut, arms) ->
          (* [let r = s.try_into(); match r { Ok(a) => .. }]:
             the [Ok] binder's uses bind [r]'s [Result] type *)
          (match scrut.edesc with
           | Ident name -> (
               match List.assoc_opt name !try_into_lets with
               | Some recv ->
                   let source =
                     try_into_source_ty ctx recv (safe_infer recv)
                   in
                   let candidates =
                     List.concat_map
                       (fun (arm : match_arm) ->
                          match arm.pat.pdesc with
                          | POk [ b ]
                          | PEnum ("Result", "Ok", [ b ])
                            when b <> "_" ->
                              binder_use_tys ctx subst !scan_env b
                                arm.body
                          | _ -> [])
                       arms
                   in
                   let plausible =
                     List.filter
                       (fun ty ->
                          match try_into_plan_of source ty with
                          | Ok _ -> true
                          | Error _ -> false)
                       candidates
                   in
                   let distinct =
                     List.fold_left
                       (fun acc ty ->
                          if List.mem ty acc then acc
                          else ty :: acc)
                       [] plausible
                   in
                   (match distinct with
                    | [ payload ] -> (
                        match try_into_plan_of source payload with
                        | Ok plan ->
                            record name
                              (Enum_ty
                                 (register_res ctx payload
                                    (try_into_err_ty plan)))
                        | Error _ -> ())
                    | _ -> ())
               | None -> (
                   if List.mem name !chunk_lets then
                     let candidates =
                       List.concat_map
                         (fun (arm : match_arm) ->
                            match arm.pat.pdesc with
                            | PSome [ b ]
                            | PEnum ("Option", "Some", [ b ])
                              when b <> "_" ->
                                binder_use_tys ctx subst
                                  !scan_env b arm.body
                            | _ -> [])
                         arms
                     in
                     let plausible =
                       List.filter
                         (function
                           | Ref_ty (Array_ty _)
                           | Mut_ref_ty (Array_ty _) -> true
                           | _ -> false)
                         candidates
                     in
                     let distinct =
                       List.fold_left
                         (fun acc ty ->
                            if List.mem ty acc then acc
                            else ty :: acc)
                         [] plausible
                     in
                     match distinct with
                     | [ payload ] ->
                         record name
                           (Enum_ty (register_opt ctx payload))
                     | _ -> ()))
           | _ -> ());
          scan_expr scrut;
          let sty = safe_infer scrut in
          List.iter
            (fun (arm : match_arm) ->
               let saved = !scan_env in
               scan_env := arm_env ctx subst saved sty arm;
               scan_block arm.body;
               scan_env := saved)
            arms
      | Unsafe_expr blk -> scan_block blk
      | Closure (params, _, body) ->
          (* shardAA: capture assignments inside a closure
             ([*sizes = vec![size] ..] in bound's
             for_each_media closure) type outer gen lets. *)
          let saved = !scan_env in
          List.iter
            (fun (p : closure_param) ->
               match p.cpty with
               | Some t -> (
                   match
                     try Some (resolve_ty ctx subst e.espan t)
                     with _ -> None
                   with
                   | Some ty -> scan_env := (p.cpname, ty) :: !scan_env
                   | None -> ())
               | None -> ())
            params;
          scan_expr body;
          scan_env := saved
      | Binary (_, a, b) ->
          scan_expr a;
          scan_expr b
      | Unary (_, a) | Deref a | Ref a | Ref_mut a | Borrow a
      | Try a | Cast (a, _) | Field (a, _) ->
          scan_expr a
      | Index (a, b) ->
          scan_expr a;
          scan_expr b
      | Apply (callee, args) ->
          scan_expr callee;
          List.iter scan_expr args
      | _ -> ()
    in
    scan_block b;
    (* second pass: inner room/Vec lets resolved in pass 1
       seed the scan env so outer puts infer *)
    scan_env := !found @ env;
    scan_block b;
    List.iter
      (fun (name, tmp, lex) ->
         match List.assoc_opt name !assign_tys with
         | Some ty -> record (tmp ^ "\x00" ^ lex) ty
         | None -> ())
      !links;
    ctx.gen_anns := !found @ saved_gen_anns
  end;
  let (stmts', env') =
    (* shardAA: with no tail, the last statement carries the
       block value in translator-nested blocks
       ([{ let before = ..; { if .. { vec![(pos, None)] }
       else { Vec::new() } } }] against
       [Vec<(i64, Option<String>)>], ococrt media_limit
       boundary); propagate [expected] into it so the vec!
       element type binds from the return type. *)
    let n = List.length b.stmts in
    let rec process i acc env = function
      | [] -> (acc, env)
      | (s :: rest) as stmts ->
          let stmt_expected =
            if b.tail = None && i = n - 1 then expected
            else None
          in
          (* shardAY: statement-level map repairs (let-else
             [get] and map/set [iter] for-heads; see
             [letelse_map_repair] / [map_iter_repair]).
             The replacement statements rewrite in sequence
             under the current env, so binder types land in
             env exactly as the unrepaired forms would have
             put them there. *)
          let repair =
            if not (Sla_error.is_rattle_compat ()) then None
            else
              match letelse_map_repair ctx subst env stmts with
              | Some _ as hit -> hit
              | None -> (
                  match
                    letbound_itermut_repair ctx subst env stmts
                  with
                  | Some _ as hit -> hit
                  | None -> (
                      match map_iter_repair ctx subst env s with
                      | Some replacement ->
                          Some (replacement, rest, 1)
                      | None -> None))
          in
          (match repair with
           | Some (replacement, rest', consumed) ->
               let last = List.length replacement - 1 in
               let (acc, env) =
                 List.fold_left
                   (fun (j, acc, env) rs ->
                      let rs_expected =
                        if rest' = [] && j = last then
                          stmt_expected
                        else None
                      in
                      let (rs', env') =
                        rewrite_stmt ctx subst env
                          ~expected:rs_expected rs
                      in
                      (j + 1, rs' :: acc, env'))
                   (0, acc, env) replacement
                 |> fun (_, acc, env) -> (acc, env)
               in
               process (i + consumed) acc env rest'
           | None ->
               let (s', env') =
                 rewrite_stmt ctx subst env
                   ~expected:stmt_expected s
               in
               process (i + 1) (s' :: acc) env' rest)
    in
    process 0 [] env b.stmts
  in
  let tail =
    Option.map (rewrite_expr ctx subst env' ~expected) b.tail
  in
  (* shardAA: translator-nested block value in the last
     statement ([{ let before = ..; { if .. { vec![..] }
     else { Vec::new() } } }], ococrt media_limit boundary):
     promote it to the block tail so the function return
     check sees a value.  Only when a non-void value is
     expected; statement-position blocks keep their shape. *)
  let (stmts', tail) =
    match (tail, expected, stmts') with
    | None, Some ty, last :: rest
      when ty <> Prim Sa_types.Void -> (
        match last.sdesc with
        | While _ | For _ | For_keys _ -> (stmts', tail)
        | Expr_stmt { edesc = Unsafe_expr blk; _ }
          when List.exists
                 (fun (s : stmt) ->
                    match s.sdesc with
                    | While _ | For _ | For_keys _ -> true
                    | _ -> false)
                 blk.stmts ->
            (stmts', tail)
        | Expr_stmt
            { edesc =
                If_expr
                  ( { edesc = Bool_lit true; _ }, blk, None );
              _ }
          when List.exists
                 (fun (s : stmt) ->
                    match s.sdesc with
                    | While _ | For _ | For_keys _ -> true
                    | _ -> false)
                 blk.stmts ->
            (* [loop { .. return .. }] value-loop desugar:
               diverging statement, not a block value. *)
            (stmts', tail)
        | Expr_stmt
            { edesc =
                Method_call
                  ( _,
                    ( "insert" | "remove" | "push" | "push_back"
                    | "extend" | "clear" ),
                    _ );
              _ } ->
            (* shardAA: statement-like collection mutation
               as an arm block's last statement
               ([{ service.route_counts.insert(..); }],
               ococrt media_limit record_count_failure) is
               not the block value, whatever the inferred
               expected type says. *)
            (stmts', tail)
        | Expr_stmt e -> (rest, Some e)
        | Block_stmt blk ->
            ( rest,
              Some { edesc = Unsafe_expr blk; espan = last.sspan } )
        | _ -> (stmts', tail))
    | _ -> (stmts', tail)
  in
  ctx.using_scopes := saved_scopes;
  ctx.closure_env := saved_closure_env;
  ctx.dyn_subst := saved_dyn_subst;
  ctx.borrow_params := saved_borrow_params;
  ctx.none_anns := saved_none_anns;
  ctx.gen_anns := saved_gen_anns;
  { stmts = List.rev stmts'; tail }

and rewrite_stmt ctx subst env ?(expected = None) (s : stmt) :
    stmt * env =
  let mk sdesc = { sdesc; sspan = s.sspan } in
  match s.sdesc with
  | (Let (name, ann, value) | Let_const (name, ann, value)) as orig ->
      let ann =
        match (ann, value.edesc) with
        | None, None_ctor -> List.assoc_opt name !(ctx.none_anns)
        | None, (Ok_ctor _ | Err_ctor _) ->
            List.assoc_opt name !(ctx.gen_anns)
        | None, Assoc_call (("Vec" | "VecDeque" | "GrowVec"), ("new" | "with_capacity"), _) ->
            List.assoc_opt name !(ctx.gen_anns)
        | None,
          Assoc_call
            ( "Box",
              "new",
              [ { edesc =
                    Assoc_call
                      ( ("Vec" | "GrowVec"),
                        ("new" | "with_capacity"), _ );
                  _ } ] ) ->
            List.assoc_opt name !(ctx.gen_anns)
        | None, Call ("__sla_uninit", _) ->
            List.assoc_opt name !(ctx.gen_anns)
        | None, Call (fname, _)
          when Hashtbl.mem ctx.gfns fname -> (
            match List.assoc_opt name !(ctx.gen_anns) with
            | Some _ as hit -> hit
            | None -> ann)
        | None, Method_call (_, mname, [])
          when try_into_is_name mname ->
            List.assoc_opt name !(ctx.gen_anns)
        | None, _ when expr_has_unbound_chunk value ->
            List.assoc_opt name !(ctx.gen_anns)
        | None, Array_lit _ -> (
            (* slabob r9r: [let mut best = (0, rl(1e300))]
               later assigned/returned as [(usize, Real)] --
               the whole-tuple gen ann types the literal. *)
            match List.assoc_opt name !(ctx.gen_anns) with
            | Some (Struct_ty _) as hit -> hit
            | _ -> ann)
        | None, Array_repeat _ -> (
            match List.assoc_opt name !(ctx.gen_anns) with
            | Some (Array_ty _) as hit -> hit
            | _ -> ann)
        | _ -> ann
      in
      let ann' = Option.map (resolve_ty ctx subst s.sspan) ann in
      (* Slabob R8-C: [let q: &dyn Fn(..) = &|..| ..] binds
         the (fn, env) pair; a [-> _] return resolves from
         the closure body.  An unannotated binding of a
         [dyn Fn] value ([let c = clock()], aliasing a
         [dyn Fn] parameter, reading a stored field) is
         likewise a pair binding.  A plain closure literal
         without a [dyn Fn] annotation stays the inline
         closure surface and shadows any [dyn Fn] binding
         of the same name. *)
      let closure_lit =
        (* shardY: a block-tail closure literal
           ([let f = { let c = ..; move |..| .. }], the
           sqrequest [send_frame] shape) registers like a
           direct literal, with the block's own let
           bindings in the capture environment/scope, so a
           later [Box::new(f)] / [Mutex::new(f)] coercion
           resolves it instead of rejecting a computed
           function value. *)
        let rec go env scope (a : expr) =
          match a.edesc with
          | Ref inner | Ref_mut inner | Borrow inner ->
              go env scope inner
          | Closure (params, cret, body) ->
              Some (params, cret, body, env, scope)
          | If_expr ({ edesc = Bool_lit true; _ }, b, None)
          | Unsafe_expr b -> (
              match b.tail with
              | None -> None
              | Some tail ->
                  let (env', scope') =
                    List.fold_left
                      (fun (env, scope) (s : stmt) ->
                         match s.sdesc with
                         | Let (n, ann, v)
                         | Let_const (n, ann, v) ->
                             let ty =
                               match ann with
                               | Some t ->
                                   resolve_ty ctx subst s.sspan t
                               | None -> (
                                   match
                                     try
                                       infer_ty ctx subst env v
                                     with _ -> None
                                   with
                                   | Some t -> t
                                   | None -> Prim Sa_types.I32)
                             in
                             let scope' =
                               match go env scope v with
                               | Some
                                   (params, cret, body, cenv,
                                    cscope) ->
                                   ( n,
                                     Some
                                       { cb_params = params;
                                         cb_ret = cret;
                                         cb_body = body;
                                         cb_env = cenv;
                                         cb_scope = cscope } )
                                   :: scope
                               | None -> (n, None) :: scope
                             in
                             ((n, ty) :: env, scope')
                         | _ -> (env, scope))
                      (env, scope) b.stmts
                  in
                  go env' scope' tail)
          | _ -> None
        in
        go env !(ctx.closure_env) value
      in
      let dyn_probe_ty =
        match ann' with
        | Some _ -> None
        | None -> (
            (* shardY: only a direct closure literal stays
               the plain inline surface; a block-tail
               closure that reaches mono unhoisted keeps
               the historic pair-binding probe. *)
            let direct_closure =
              let rec strip (a : expr) =
                match a.edesc with
                | Ref inner | Ref_mut inner | Borrow inner ->
                    strip inner
                | _ -> a
              in
              match (strip value).edesc with
              | Closure _ -> true
              | _ -> false
            in
            match closure_lit with
            | Some _ when direct_closure -> None
            | _ -> (
                (* slabob r8c GHA fix: probe only shapes that
                   can forward a stored pair or produce one
                   (a [dyn Fn] binding/field/element, a
                   producer call).  Probing a generic
                   struct/enum literal instantiates it as a
                   side effect, and swallowing the derive
                   validation error there left the cached
                   instantiation unvalidated (s4d Hash/Copy
                   marker regressions); a bare fn item stays
                   the plain closure binding (overload member
                   symbol), not a pair. *)
                let probe =
                  match value.edesc with
                  | Ident name ->
                      List.mem_assoc name env
                      || List.mem_assoc name !(ctx.dyn_subst)
                  | Field _ | Index _ | Call _ | Method_call _
                  | Assoc_call _ | Cast _ -> true
                  | _ -> false
                in
                if not probe then None
                else
                  try infer_ty ctx subst env value
                  with _ -> None))
      in
      (* cl2-20: a discard binding ([let _ = std::mem::take(x)]
         in generic [empty<T>]) binds nothing, so it never
         coerces the value to a [dyn Fn] pair -- when [T]
         mentions a closure type the probe otherwise
         misclassifies the [take] as a dyn Fn argument. *)
      let dyn_let_sig =
        if name = "_" then None
        else
          match ann' with
          | Some t -> closure_sig_of_ty t
          | None -> (
              match dyn_probe_ty with
              | Some t -> closure_sig_of_ty t
              | None -> None)
      in
      (* gapfix-c: [let f: Box<dyn Fn(..)> = Box::new(|..| ..)]
         (or an unannotated binding of a [Box<dyn Fn>]
         producer value) binds the heap block holding the
         pair; the emitted annotation is the storage type
         [Box<__SlaDynFn>] and the body environment keeps
         [Box<dyn Fn>] so calls dispatch on [*f]. *)
      let dyn_boxed_sig =
        if name = "_" then None
        else
          match ann' with
          | Some t -> boxed_dyn_sig_of_ty t
          | None -> (
              match dyn_probe_ty with
              | Some t -> boxed_dyn_sig_of_ty t
              | None -> None)
      in
      (* shardAE: the holder type itself ([Box<dyn Fn>] /
         [Arc<dyn Fn>] / [Rc<dyn Fn>]) so storage, the
         construction expected type and the body
         environment keep the right wrapper. *)
      let dyn_holder_ty =
        match dyn_boxed_sig with
        | None -> None
        | Some _ -> (
            match ann' with
            | Some t -> Some t
            | None -> dyn_probe_ty)
      in
      (* work-a 63/64: a container of dyn Fn values
         ([Vec<dyn Fn(..)>], [Vec<Box<dyn Fn(..)>>], also
         unannotated from a producer) binds the storage
         container ([Vec<__SlaDynFn>] /
         [Vec<Box<__SlaDynFn>>]); the body environment
         keeps the source type so push/index/iter see the
         dyn element signature. *)
      let dyn_container_ty =
        if name = "_" then None
        else
          match (dyn_let_sig, dyn_boxed_sig) with
          | Some _, _ | _, Some _ -> None
        | None, None -> (
            match ann' with
            | Some t when dyn_ty_mentions_closure t -> Some t
            | Some _ -> None
            | None -> (
                match dyn_probe_ty with
                | Some t when dyn_ty_mentions_closure t -> Some t
                | _ -> None))
      in
      let dyn_resolved = ref None in
      let dyn_boxed : ty option ref = ref None in
      let ann' =
        match (dyn_let_sig, dyn_boxed_sig, ann') with
        | Some _, _, _ ->
            register_dyn_pair ctx s.sspan;
            Some dyn_pair_ty
        | None, Some _, Some t ->
            register_dyn_pair ctx s.sspan;
            Some (dyn_storage_ty t)
        | None, Some sig_, None ->
            register_dyn_pair ctx s.sspan;
            Some
              (match dyn_holder_ty with
               | Some t -> dyn_storage_ty t
               | None ->
                   Box_ty
                     (dyn_storage_ty
                        (Closure_ty (fst sig_, snd sig_))))
        | None, None, _ -> (
            match dyn_container_ty with
            | Some t ->
                register_dyn_pair ctx s.sspan;
                Some (dyn_storage_ty t)
            | None -> ann')
      in
      let value' =
        match (dyn_let_sig, dyn_boxed_sig) with
        | Some sig_, _ ->
            let (v, sig') =
              dyn_coerce ctx subst env value.espan sig_
                ~rewrite:
                  (rewrite_expr ctx subst env ~expected:None)
                value
            in
            dyn_resolved := Some sig';
            v
        | None, Some sig_ ->
            (* Rewrite against the source [Box<dyn Fn>]
               annotation so [Box::new]'s argument coerces
               to the pair; a forwarding/producer value
               rewrites plainly at that type. *)
            dyn_resolved := Some sig_;
            dyn_boxed :=
              (match dyn_holder_ty with
               | Some t -> Some t
               | None ->
                   Some
                     (Box_ty
                        (Closure_ty (fst sig_, snd sig_))));
            rewrite_expr ctx subst env ~expected:!dyn_boxed
              value
        | None, None -> (
        match (ann', value.edesc) with
        | _, Call ("__sla_uninit", _) ->
            (* slabob r9r: deferred [let cut;] assigned a
               [Box<Mesh>] in a branch (bob blend.rt:181) --
               the zero placeholder is built at the
               annotated type, recursively. *)
            let rec zero_of ty =
              let mk edesc = { edesc; espan = value.espan } in
              match ty with
              | Vec_ty _ -> mk (Assoc_call ("Vec", "new", []))
              | Prim Sa_types.Ptr -> mk (String_lit "")
              | Prim Sa_types.I1 -> mk (Bool_lit false)
              | Prim (Sa_types.F32 | Sa_types.F64) ->
                  mk (Float_lit (0.0, None))
              | Box_ty elem ->
                  mk (Assoc_call ("Box", "new", [ zero_of elem ]))
              | Refcell_ty elem ->
                  mk
                    (Assoc_call ("RefCell", "new", [ zero_of elem ]))
              | Rc_ty (kind, elem) ->
                  mk
                    (Assoc_call
                       ( (match kind with
                          | Rc -> "Rc"
                          | Arc -> "Arc"
                          | Weak -> "Weak"),
                         "new", [ zero_of elem ] ))
              | Struct_ty sname -> (
                  match struct_fields_of ctx sname with
                  | Some fields ->
                      mk
                        (Struct_lit
                           ( sname,
                             List.map
                               (fun (fname, fty) ->
                                  (fname, zero_of fty))
                               fields,
                             None ))
                  | None -> mk (Int_lit ("0", None)))
              | Enum_ty ename
                when opt_payload_of ctx (Enum_ty ename) <> None ->
                  mk None_ctor
              | Enum_ty ename -> (
                  let ed =
                    match Hashtbl.find_opt ctx.plain_enums ename with
                    | Some _ as hit -> hit
                    | None -> Hashtbl.find_opt ctx.inst_enums ename
                  in
                  match ed with
                  | Some { evariants = v :: _; _ } ->
                      mk
                        (Enum_lit
                           ( ename, v.vname,
                             List.map
                               (fun (fname, fty) ->
                                  (fname, zero_of fty))
                               v.vfields ))
                  | _ -> mk (Int_lit ("0", None)))
              | Array_ty (elem, n) ->
                  mk (Array_repeat (zero_of elem, n))
              | _ -> mk (Int_lit ("0", None))
            in
            let zero =
              match ann' with
              | Some ty -> zero_of ty
              | None ->
                  { edesc = Int_lit ("0", None);
                    espan = value.espan }
            in
            rewrite_expr ctx subst env ~expected:ann' zero
        | None, Array_lit elems
          when Sla_error.is_rattle_compat ()
               && List.length elems >= 2
               (* shardAA: an array of heterogeneous tuples
                  ([[(10i64, Some(20i64), 5i64), (10, None,
                  8)]], ococrt media_limit driver) is not a
                  tuple literal; the Array_lit rewrite binds
                  later elements against the first tuple. *)
               && not
                    (match elems with
                     | { edesc = Array_lit first_fields; _ } :: _
                       when List.length first_fields >= 2
                            && List.for_all
                                 (fun el ->
                                    match el.edesc with
                                    | Array_lit fs ->
                                        List.length fs
                                        = List.length first_fields
                                    | _ -> false)
                                 elems ->
                         let ftys =
                           List.map
                             (fun el ->
                                try infer_ty ctx subst env el
                                with _ -> None)
                             first_fields
                         in
                         List.for_all Option.is_some ftys
                         && (let ts =
                               List.filter_map Fun.id ftys
                             in
                             List.exists
                               (fun t -> t <> List.hd ts) ts)
                     | _ -> false)
               && (let tys =
                     List.map
                       (fun el ->
                          try infer_ty ctx subst env el
                          with _ -> None)
                       elems
                   in
                   List.for_all Option.is_some tys
                   && (let ts = List.filter_map Fun.id tys in
                       List.exists (fun t -> t <> List.hd ts) ts)
                   && (* slabob r8a GHA fix: tuple and array
                         literals share [Array_lit]; a literal
                         that still reads as an array (some
                         element type [t] fits every element,
                         numeric literals adopting [t] as the
                         array element check allows) stays an
                         array, so [[1i64, 2, 3]] keeps its
                         slice coercion and [[1.5, 2]] keeps
                         its loud integer-literal rejection.
                         Only a literal no single element type
                         fits is the heterogeneous tuple. *)
                      not
                        (List.exists
                           (fun t ->
                              List.for_all2
                                (fun el et ->
                                   et = t
                                   || (match el.edesc with
                                       | Int_lit _ ->
                                           is_integer_class_ty t
                                       | Float_lit _ ->
                                           is_float_class_ty t
                                       | _ -> false))
                                elems
                                (List.filter_map Fun.id tys))
                           (List.filter_map Fun.id tys)))
          ->
            (* slabob r8a: heterogeneous tuple literal let
               ([let m = (rl(..), usize::MAX)]) is the
               generated pair struct, not an array *)
            let tys =
              List.map
                (fun el ->
                   match infer_ty ctx subst env el with
                   | Some t -> t
                   | None -> Prim Sa_types.I32)
                elems
            in
            let sname = register_tuple ctx tys in
            { value with
              edesc =
                Struct_lit
                  ( sname,
                    List.mapi
                      (fun i el ->
                         ( string_of_int i,
                           rewrite_expr ctx subst env
                             ~expected:(Some (List.nth tys i))
                             el ))
                      elems,
                    None ) }
        | None, Array_lit elems
          when List.exists
                 (fun (k, _) ->
                    String.length k > String.length name
                    && String.sub k 0 (String.length name) = name)
                 !(ctx.gen_anns) ->
            { value with
              edesc =
                Array_lit
                  (List.mapi
                     (fun i el ->
                        rewrite_expr ctx subst env
                          ~expected:
                            (List.assoc_opt
                               (name ^ "\x00" ^ string_of_int i)
                               !(ctx.gen_anns))
                          el)
                     elems) }
        | _ ->
            rewrite_expr ctx subst env
              ~expected:
                (match dyn_container_ty with
                 | Some t -> Some t
                 | None -> (
                     match ann' with
                     | Some _ -> ann'
                     | None -> (
                         (* shardAA: [let mut v =
                            vec![(pos, None)]] whose type was
                            bound by the block tail expected
                            type (ococrt media_limit opt):
                            the [vec!] expansion rewrites
                            against the recorded
                            [__slabob_v] annotation, so its
                            inner scan does not re-infer the
                            element from the push. *)
                         match value.edesc with
                         | If_expr (_, then_b, _)
                           when (match then_b.tail with
                                 | Some
                                     { edesc =
                                         Ident "__slabob_v"; _ } ->
                                     true
                                 | _ -> false)
                                && not
                                     (String.length name > 12
                                      && String.sub name 0 12
                                         = "__sla_resize") -> (
                             (* shardAV: only a [vec!] expansion
                                (block tail [__slabob_v]) may
                                inherit the recorded
                                [__slabob_v] type.  The loop
                                desugar ([if true { let
                                __sla_loop_val_N = __sla_uninit();
                                while true { .. break v .. }
                                __sla_loop_val_N }], sqrequest
                                rsa_pkcs1_verify [let one_at =
                                loop { break None / break
                                Some(i) }]) and a plain
                                [let x = if c { Some(..) } else
                                { None }] are also unannotated
                                [let]s of an [If_expr]; with any
                                [vec!] in the enclosing block
                                scan they inherited that Vec
                                type as expected, and the break
                                values rejected against it
                                ([None used where Vec<u8> was
                                expected]).  Their result type
                                comes from the break/branch
                                values, not from [__slabob_v]. *)
                             (* Epoch123: the synthetic resize
                                fill let of a nested [vec!]
                                ([__sla_resize_v = vec![false;
                                n]] inside [vec![vec![false;
                                n]; n]]) must not inherit the
                                outer expansion's recorded
                                [__slabob_v] type as its
                                expected type. *)
                             (* shardAP: sequential [vec!]
                                expansions in one block reuse
                                [__slabob_v] and the outer scan
                                records only the first
                                ([vec![Some(..), None]] then
                                [vec![Bg { .. }]], goal harness
                                bg); inheriting that record
                                typed every later expansion
                                [Vec<Option<String>>].
                                Epoch124 integration fix: AP's
                                own-record equality guard never
                                fires for the shardAA shape
                                ([let v = vec![(pos, None)]] --
                                [v] is not a gen-let, so
                                [gen_anns] holds no [v] record
                                to compare), which broke
                                media_limit.  Inherit when the
                                records agree, or when this
                                expansion's pushes are not
                                concretely of a different kind
                                than the recorded element
                                ([Bg] struct push against a
                                recorded [Option<String>]
                                element rejects; a tuple push
                                against a recorded pair element
                                is the AA shape and inherits). *)
                             let pushes_compatible elem =
                               let kind = function
                                 | Struct_ty _ -> `Struct
                                 | Enum_ty _ -> `Enum
                                 | Vec_ty _ -> `Vec
                                 | Map_ty _ | Set_ty _ -> `Coll
                                 | Box_ty _ | Rc_ty _ -> `Handle
                                 | Prim _ -> `Prim
                                 | Array_ty _ -> `Array
                                 | _ -> `Other
                               in
                               List.for_all
                                 (fun (s : stmt) ->
                                    match s.sdesc with
                                    | Expr_stmt
                                        { edesc =
                                            Method_call
                                              ( { edesc =
                                                    Ident
                                                      "__slabob_v";
                                                  _ },
                                                ("push" | "put"),
                                                [ arg ] );
                                          _ } -> (
                                        match
                                          try
                                            infer_ty ctx subst env
                                              arg
                                          with _ -> None
                                        with
                                        | None -> true
                                        | Some aty ->
                                            aty = elem
                                            || (match
                                                  (kind aty, kind elem)
                                                with
                                                | `Array, `Struct ->
                                                    true
                                                | `Struct, `Struct ->
                                                    true
                                                | `Enum, `Enum -> true
                                                | `Prim, `Prim -> true
                                                | _ -> false))
                                    | _ -> true)
                                 then_b.stmts
                             in
                             match
                               ( List.assoc_opt name
                                   !(ctx.gen_anns),
                                 List.assoc_opt "__slabob_v"
                                   !(ctx.gen_anns) )
                             with
                             | Some t, Some (Vec_ty _ as u)
                               when t = u ->
                                 Some u
                             | _, Some (Vec_ty elem as u)
                               when pushes_compatible elem ->
                                 Some u
                             | _ -> None)
                         | _ -> None)))
              value)
      in
      (match (!dyn_resolved, closure_lit) with
       | Some sig_, _ ->
           ctx.dyn_subst := (name, sig_) :: !(ctx.dyn_subst);
           ctx.closure_env :=
             (name, None) :: !(ctx.closure_env)
       | None, Some (params, cret, body, cenv, cscope) ->
           ctx.closure_env :=
             ( name,
               Some
                 { cb_params = params;
                   cb_ret = cret;
                   cb_body = body;
                   cb_env = cenv;
                   cb_scope = cscope } )
             :: !(ctx.closure_env)
       | None, None ->
           ctx.closure_env :=
             (name, None) :: !(ctx.closure_env));
      let ty =
        match (!dyn_resolved, !dyn_boxed) with
        | Some _, Some holder -> holder
        | Some (ps, r), None -> Closure_ty (ps, r)
        | None, _ -> (
            match dyn_container_ty with
            | Some t -> t
            | None -> (
            match ann' with
            | Some t -> t
            | None ->
                (* slabob r9f: a let-bound [span_mut] range
                   borrow keeps its [&mut [T]] type in [env]
                   (the rewritten value is the plain slice
                   view), so forwarding it to a [&mut [T]]
                   parameter is not a readonly upgrade. *)
                (match
                   (match infer_ty ctx subst env value with
                    | Some (Mut_ref_ty (Slice_ty _)) as t -> t
                    | _ -> infer_ty ctx subst env value')
                 with
                 | Some t -> t
                 | None -> Prim Sa_types.I32)))
      in
      (* The initializer still sees the old parameter; the new
         binding shadows its borrow metadata only afterwards. *)
      ctx.borrow_params := List.remove_assoc name !(ctx.borrow_params);
      (mk
         (match orig with
          | Let_const _ -> Let_const (name, ann', value')
          | _ -> Let (name, ann', value')),
       (name, ty) :: env)
  | Place_assign
      ( { edesc = Array_lit places; _ },
        None,
        { edesc = Array_lit values; _ } )
    when List.length places = List.length values ->
      (* slabob r8a: tuple assignment [(a, b) = (x, room(n))]
         rewrites elementwise so each value sees its place
         type as the expected type *)
      let stmts =
        List.map2
          (fun p v ->
             fst
               (rewrite_stmt ctx subst env
                  { sdesc = Place_assign (p, None, v);
                    sspan = s.sspan }))
          places values
      in
      (mk (Block_stmt { stmts; tail = None }), env)
  | Place_assign (place, compound, value) -> (
      (* slabob P0-E: [a += b] on a struct with an
         [add_assign] (std AddAssign) method dispatches to
         it; with only [op_add] it desugars to [a = a + b] *)
      let assign_name =
        match compound with
        | Some Add -> Some ("add_assign", "op_add")
        | Some Sub -> Some ("sub_assign", "op_sub")
        | Some Mul -> Some ("mul_assign", "op_mul")
        | Some Div -> Some ("div_assign", "op_div")
        | Some Rem -> Some ("rem_assign", "op_rem")
        | _ -> None
      in
      match (assign_name, infer_ty ctx subst env place) with
      | Some (aname0, opname0), Some (Struct_ty tname | Enum_ty tname)
        when Hashtbl.mem ctx.methods (tname, aname0)
             || Hashtbl.mem ctx.methods (tname, opname0)
             || (let rhs_tag =
                   match infer_ty ctx subst env value with
                   | Some (Struct_ty n) when n = tname -> ""
                   | Some (Prim Sa_types.F64) -> "__f64"
                   | Some (Prim Sa_types.F32) -> "__f32"
                   | Some (Prim Sa_types.I64) -> "__i64"
                   | Some (Prim Sa_types.I32) -> "__i32"
                   | Some (Prim Sa_types.U64) -> "__u64"
                   | Some (Prim Sa_types.U32) -> "__u32"
                   | Some (Struct_ty n) -> "__" ^ n
                   | Some (Enum_ty n) -> "__" ^ n
                   | _ -> ""
                 in
                 Hashtbl.mem ctx.methods (tname, aname0 ^ rhs_tag)
                 || Hashtbl.mem ctx.methods (tname, opname0 ^ rhs_tag)) ->
          let rhs_tag =
            match infer_ty ctx subst env value with
            | Some (Struct_ty n) when n = tname -> ""
            | Some (Prim Sa_types.F64) -> "__f64"
            | Some (Prim Sa_types.F32) -> "__f32"
            | Some (Prim Sa_types.I64) -> "__i64"
            | Some (Prim Sa_types.I32) -> "__i32"
            | Some (Prim Sa_types.U64) -> "__u64"
            | Some (Prim Sa_types.U32) -> "__u32"
            | Some (Struct_ty n) -> "__" ^ n
            | Some (Enum_ty n) -> "__" ^ n
            | _ -> ""
          in
          let aname =
            if Hashtbl.mem ctx.methods (tname, aname0 ^ rhs_tag)
            then aname0 ^ rhs_tag else aname0
          in
          let opname =
            if Hashtbl.mem ctx.methods (tname, opname0 ^ rhs_tag)
            then opname0 ^ rhs_tag else opname0
          in
          ignore opname;
          if Hashtbl.mem ctx.methods (tname, aname) then
            ( mk
                (Expr_stmt
                   (rewrite_method_call ctx subst env
                      { edesc = Method_call (place, aname, [ value ]);
                        espan = s.sspan }
                      place aname [ value ])),
              env )
          else
            let binop =
              match compound with Some op -> op | None -> Add
            in
            let value' =
              rewrite_expr ctx subst env ~expected:None
                { edesc = Binary (binop, place, value);
                  espan = s.sspan }
            in
            let place' =
              rewrite_expr ctx subst env ~expected:None place
            in
            (mk (Place_assign (place', None, value')), env)
      | _ ->
          let place' = rewrite_expr ctx subst env ~expected:None place in
          let pty = infer_ty ctx subst env place' in
          let value' = rewrite_expr ctx subst env ~expected:pty value in
          (mk (Place_assign (place', compound, value')), env))
  | Nullish_assign (place, value) ->
      (* [place ??= rhs] (2026-12-24): match the place;
         only the [None] arm evaluates [rhs] and assigns.
         A field/index place is read once as the scrutinee
         and addressed again on the [None] edge. *)
      let place' = rewrite_expr ctx subst env ~expected:None place in
      let deferred =
        ctx.validate
        &&
        match infer_ty ctx subst env place' with
        | Some pty -> (
            match opt_payload_of ctx pty with
            | Some payload -> ty_mentions_ty_var payload
            | None -> true)
        | None -> true
      in
      if deferred then
        ( mk
            (Nullish_assign
               ( place',
                 rewrite_expr ctx subst env ~expected:None value )),
          env )
      else
      let (opt_name, payload) =
        opt_receiver ctx subst env
          { edesc = place'.edesc; espan = s.sspan }
          place' "nullish assignment (??=)"
      in
      let place_ty = Enum_ty opt_name in
      let option_form =
        match value.edesc with
        | None_ctor | Some_ctor _ -> true
        | _ -> (
            match infer_ty ctx subst env value with
            | Some t -> t = place_ty
            | None -> false)
      in
      let value' =
        rewrite_expr ctx subst env
          ~expected:(Some (if option_form then place_ty else payload))
          value
      in
      let assigned =
        if option_form then value'
        else
          { edesc = Enum_lit (opt_name, "Some", [ ("0", value') ]);
            espan = s.sspan }
      in
      let arm vname bindings body =
        { pat =
            { pdesc = PEnum (opt_name, vname, bindings);
              pspan = s.sspan };
          guard = None; body }
      in
      let match_expr =
        { edesc =
            Match_expr
              ( place',
                [ arm "Some" [ "_" ] { stmts = []; tail = None };
                  arm "None" []
                    { stmts =
                        [ { sdesc =
                              Place_assign (place', None, assigned);
                            sspan = s.sspan } ];
                      tail = None } ] );
          espan = s.sspan }
      in
      (mk (Expr_stmt match_expr), env)
  | Return v ->
      ( mk
          (Return
             (Option.map
                (rewrite_expr ctx subst env
                   ~expected:(Some ctx.cur_ret))
                v)),
        env )
  | Expr_stmt e ->
      (mk (Expr_stmt (rewrite_expr ctx subst env ~expected e)), env)
  | Block_stmt b ->
      (mk (Block_stmt (rewrite_block ctx subst env ~expected b)), env)
  | Arena_block b ->
      (mk (Arena_block (rewrite_block ctx subst env ~expected b)), env)
  | While (cond, body) ->
      ( mk
          (While
             ( rewrite_expr ctx subst env ~expected:None cond,
               rewrite_block ctx subst env ~expected:None body )),
        env )
  | For (name, lo, hi, body)
    when Sla_error.is_rattle_compat ()
         && String.length name > 10
         && String.sub name 0 10 = "__for_idx_"
         && (match hi.edesc with
             | Method_call (coll, "len", []) -> (
                 match infer_ty ctx subst env coll with
                 | Some (Map_ty _)
                 | Some (Ref_ty (Map_ty _))
                 | Some (Mut_ref_ty (Map_ty _)) ->
                     true
                 | _ -> false)
             | _ -> false) -> (
      (* shardAW: [for (k, v) in &map] (rt_hashtbl_iter)
         desugars in the parser to an index loop over the
         map, which has no index surface; iterate the
         materialised [iter().collect()] pairs instead. *)
      match hi.edesc with
      | Method_call (coll, "len", []) -> (
          match body.stmts with
          | { sdesc = Let (tmp, None, value); _ } :: rest
            when (match value.edesc with
                  | Index (_, { edesc = Ident i; _ })
                  | Ref { edesc = Index (_, { edesc = Ident i; _ }); _ }
                  | Ref_mut
                      { edesc = Index (_, { edesc = Ident i; _ }); _ } ->
                      i = name
                  | _ -> false) ->
              let pairs = "__sla_map_pairs_" ^ name in
              let ident n = { edesc = Ident n; espan = s.sspan } in
              let stmt sdesc = { sdesc; sspan = s.sspan } in
              let elem =
                { edesc = Index (ident pairs, ident name);
                  espan = s.sspan }
              in
              let value' =
                match value.edesc with
                | Ref _ -> { edesc = Ref elem; espan = s.sspan }
                | Ref_mut _ ->
                    { edesc = Ref_mut elem; espan = s.sspan }
                | _ -> elem
              in
              rewrite_stmt ctx subst env ~expected
                (mk
                   (Block_stmt
                      { stmts =
                          [ stmt
                              (Let
                                 ( pairs, None,
                                   { edesc =
                                       Method_call
                                         ( { edesc =
                                               Method_call
                                                 ( coll, "iter",
                                                   [] );
                                             espan = s.sspan },
                                           "collect", [] );
                                     espan = s.sspan } ));
                            stmt
                              (For
                                 ( name, lo,
                                   { edesc =
                                       Method_call
                                         ( ident pairs, "len",
                                           [] );
                                     espan = s.sspan },
                                   { stmts =
                                       stmt
                                         (Let (tmp, None, value'))
                                       :: rest;
                                     tail = body.tail } )) ];
                        tail = None }))
          | _ ->
              err s.sspan
                "for over a map needs a tuple binder in the \
                 slabob subset")
      | _ -> assert false)
  | For (name, lo, hi, body) ->
      let lo' = rewrite_expr ctx subst env ~expected:None lo in
      let hi' = rewrite_expr ctx subst env ~expected:None hi in
      let varty =
        match (infer_ty ctx subst env lo', infer_ty ctx subst env hi') with
        | Some (Prim t), _ -> Prim t
        | _, Some (Prim t) -> Prim t
        | _ -> Prim Sa_types.I32
      in
      ( mk
          (For
             ( name, lo', hi',
               rewrite_block ctx subst ((name, varty) :: env)
                 ~expected:None body )),
        env )
  | For_keys (name, recv, body) ->
      let recv' = rewrite_expr ctx subst env ~expected:None recv in
      let varty =
        match infer_ty ctx subst env recv' with
        | Some (Map_ty (_, key, _)) | Some (Set_ty (_, key)) -> (
            match !key with
            | Some k -> ty_of_coll_key k
            | None -> Prim Sa_types.Ptr)
        | _ -> Prim Sa_types.Ptr
      in
      ( mk
          (For_keys
             ( name, recv',
               rewrite_block ctx subst ((name, varty) :: env)
                 ~expected:None body )),
        env )
  | Break -> (s, env)
  | Continue -> (s, env)
  | Handle_fails _ -> (s, env)
  | Using_stmt prefix ->
      ctx.using_scopes := prefix :: !(ctx.using_scopes);
      (s, env)
  | Select_stmt _ ->
      Sla_error.error s.sspan
        "select survived the async transform (internal error)"
  | Defer _ ->
      Sla_error.error s.sspan
        "defer survived desugar (internal error)"

(* fn-size outlining: a long if-chain in tail position (the
   extended-match desugar of a big [match k { .. }], bob
   lang__Interp_op: 39 arms, 12185 SA instructions) outlines
   each large arm body into a synthesized helper function.
   The helper takes the arm's free variables as parameters
   (scalars by value, [&]/[&mut] places and [&str] as borrow
   parameters, [self] as an explicit [&mut]/[&] parameter)
   and returns the enclosing function's return type, so
   [return] and [?] inside an arm keep their meaning: the
   caller tail-returns the helper result.  Conservative
   gates: at least 8 chain arms, arm AST at least 60 nodes,
   free variables only scalar/borrow/[&str] typed, no
   assignment to a free variable, no arm-level
   break/continue/defer/select.  Anything else stays
   inline. *)
let outline_chain_arms ctx subst (f : func_decl) resolved_params
    self_ty ret_ty (body : block) : block =
  let binder_names (pat : pattern) =
    match pat.pdesc with
    | PEnum (_, _, bs) | PSome bs | POk bs | PErr bs
    | PGenericEnum (_, _, _, bs) ->
        List.filter (fun b -> b <> "_") bs
    | PWildcard | PNone -> []
  in
  (* Environment types at the tail: params, self, and locals
     bound by preceding statements (annotation or inferred).
     Computed before [analyze_bound] so its walk can tell a
     call of a local closure binding from a call of a global
     function (shardBN). *)
  let env0 =
    List.map (fun (p : param) -> (p.pname, p.pty)) resolved_params
  in
  let env0 =
    match self_ty with
    | Some t -> ("self", t) :: env0
    | None -> env0
  in
  let env =
    List.fold_left
      (fun env (s : stmt) ->
         match s.sdesc with
         | Let (n, ann, v) | Let_const (n, ann, v) -> (
             match ann with
             | Some t -> (n, resolve_ty ctx subst s.sspan t) :: env
             | None -> (
                 match infer_ty ctx subst env v with
                 | Some t -> (n, t) :: env
                 | None -> env))
         | _ -> env)
      env0 body.stmts
  in
  (* (node count, free idents, bad flag) for a block; [bound]
     holds names bound inside the arm. *)
  let analyze_bound bound0 (b : block) =
    let nodes = ref 0 in
    let free = ref [] in
    let bad = ref false in
    let note bound name =
      if not (List.mem name bound) && not (List.mem name !free)
      then free := name :: !free
    in
    let rec walk_block depth bound (b : block) =
      let bound = List.fold_left (walk_stmt depth) bound b.stmts in
      (match b.tail with
       | Some e -> walk_expr depth bound e
       | None -> ())
    and walk_stmt depth bound (s : stmt) =
      incr nodes;
      match s.sdesc with
      | Let (n, _, v) | Let_const (n, _, v) ->
          walk_expr depth bound v;
          n :: bound
      | Place_assign (place, _, v) ->
          (match place.edesc with
           | Ident n when not (List.mem n bound) ->
               bad := true
           | _ -> ());
          walk_expr depth bound place;
          walk_expr depth bound v;
          bound
      | Nullish_assign (place, v) ->
          (match place.edesc with
           | Ident n when not (List.mem n bound) ->
               bad := true
           | _ -> ());
          walk_expr depth bound place;
          walk_expr depth bound v;
          bound
      | Return (Some e) ->
          walk_expr depth bound e;
          bound
      | Return None | Expr_stmt _ -> (
          (match s.sdesc with
           | Expr_stmt e -> walk_expr depth bound e
           | _ -> ());
          bound)
      | Block_stmt blk | Arena_block blk ->
          walk_block depth bound blk;
          bound
      | While (c, blk) ->
          walk_expr depth bound c;
          walk_block (depth + 1) bound blk;
          bound
      | For (n, lo, hi, blk) ->
          walk_expr depth bound lo;
          walk_expr depth bound hi;
          walk_block (depth + 1) (n :: bound) blk;
          bound
      | For_keys (n, recv, blk) ->
          walk_expr depth bound recv;
          walk_block (depth + 1) (n :: bound) blk;
          bound
      | Break | Continue ->
          if depth = 0 then bad := true;
          bound
      | Defer _ | Select_stmt _ | Handle_fails _
      | Using_stmt _ ->
          bad := true;
          bound
    and walk_expr depth bound (e : expr) =
      incr nodes;
      match e.edesc with
      | Ident name -> note bound name
      | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
      | None_ctor -> ()
      | Call (name, args) ->
          (* shardBN: a call whose callee is a local closure
             binding ([let mk = |..| ..; vec![mk(..)]]) reads
             that binding, so it is a free variable of the
             outlined region exactly like an [Ident] use.
             Without this the vec-element / match-arm /
             if-chain outlining below judged [mk(..)] closed
             (its arguments mention no locals) and moved it
             into a synthesized helper with no [mk] in scope,
             where lowering reported an undefined function.
             A global function name is not a capture and
             stays unnoted, so closed elements still outline.
             [note] itself suppresses names bound inside the
             region (a closure let inside the arm travels
             with its calls). *)
          (match List.assoc_opt name env with
           | Some t when dyn_ty_mentions_closure t ->
               note bound name
           | _ -> ());
          List.iter (walk_expr depth bound) args
      | Assoc_call (_, _, args)
      | Array_lit args | Generic_call (_, _, args) ->
          List.iter (walk_expr depth bound) args
      | Binary (_, a, b) ->
          walk_expr depth bound a;
          walk_expr depth bound b
      | Unary (_, a) | Deref a | Ref a | Ref_mut a
      | Borrow a | Cast (a, _) | Try a | Some_ctor a
      | Ok_ctor a | Err_ctor a | Await a
      | Array_repeat (a, _) -> walk_expr depth bound a
      | If_expr (c, t, el) ->
          walk_expr depth bound c;
          walk_block depth bound t;
          (match el with
           | Some blk -> walk_block depth bound blk
           | None -> ())
      | Index (a, b) ->
          walk_expr depth bound a;
          walk_expr depth bound b
      | Struct_lit (_, fields, base) ->
          List.iter (fun (_, v) -> walk_expr depth bound v) fields;
          (match base with
           | Some v -> walk_expr depth bound v
           | None -> ())
      | Enum_lit (_, _, fields) ->
          List.iter (fun (_, v) -> walk_expr depth bound v) fields
      | Field (a, _) -> walk_expr depth bound a
      | Method_call (r, _, args) ->
          walk_expr depth bound r;
          List.iter (walk_expr depth bound) args
      | Match_expr (scrut, arms) ->
          walk_expr depth bound scrut;
          List.iter
            (fun (arm : match_arm) ->
               let bound' = binder_names arm.pat @ bound in
               (match arm.guard with
                | Some g -> walk_expr depth bound' g
                | None -> ());
               walk_block depth bound' arm.body)
            arms
      | Switch_expr (scrut, cases) ->
          walk_expr depth bound scrut;
          List.iter (fun c -> walk_block depth bound c.sbody) cases
      | Closure (ps, _cret, b) ->
          walk_expr depth
            (List.map (fun (p : closure_param) -> p.cpname) ps
             @ bound)
            b
      | Apply (callee, args) ->
          walk_expr depth bound callee;
          List.iter (walk_expr depth bound) args
      | Generic_struct_lit (_, _, fields, _) ->
          List.iter (fun (_, v) -> walk_expr depth bound v) fields
      | Generic_enum_lit (_, _, _, fields) ->
          List.iter (fun (_, v) -> walk_expr depth bound v) fields
      | Opt_chain (a, _, b) ->
          walk_expr depth bound a;
          walk_expr depth bound b
      | Unsafe_expr blk -> walk_block depth bound blk
      | Go_spawn (_, a) -> walk_expr depth bound a
      | Nullish (a, b) ->
          walk_expr depth bound a;
          walk_expr depth bound b
    in
    walk_block 0 bound0 b;
    (!nodes, List.rev !free, !bad)
  in
  let analyze b = analyze_bound [] b in
  let param_of_free name =
    (* (helper param, call argument) or None to stay inline *)
    match List.find_opt (fun (p : param) -> p.pname = name)
            resolved_params with
    | Some p ->
        if p.pborrow then None
        else if p.pref || p.pstr then
          Some (p, { edesc = Ident name; espan = f.fspan })
        else
          (match p.pty with
           | Prim _ | Raw_ptr ->
               Some (p, { edesc = Ident name; espan = f.fspan })
           | _ -> None)
    | None -> (
        if name = "self" then
          match self_ty with
          | Some t ->
              (* Receiver kind is not recorded on the decl
                 here; a [&mut self] receiver is the shape
                 that needs outlining (bob Interp_op), and
                 passing [&mut] where the arm only reads is
                 still sound.  A by-value [self] arm that
                 mutates fields would observe the caller's
                 copy either way through the borrow. *)
              Some
                ( { pname = "self";
                    pty = Mut_ref_ty t;
                    pborrow = false;
                    pref = true;
                    pmut = true;
                    pstr = false },
                  { edesc = Ident "self"; espan = f.fspan } )
          | None -> None
        else
          match List.assoc_opt name env with
          | Some t when dyn_ty_mentions_closure t ->
              (* shardBN: a closure binding (or a borrow/box
                 of one) cannot travel into a helper as a
                 parameter in this subset; stay inline. *)
              None
          | Some (Prim _ as t) ->
              Some
                ( { pname = name;
                    pty = t;
                    pborrow = false;
                    pref = false;
                    pmut = false;
                    pstr = false },
                  { edesc = Ident name; espan = f.fspan } )
          | Some (Ref_ty _ as t) ->
              Some
                ( { pname = name;
                    pty = t;
                    pborrow = false;
                    pref = true;
                    pmut = false;
                    pstr = false },
                  { edesc = Ident name; espan = f.fspan } )
          | Some (Mut_ref_ty _ as t) ->
              Some
                ( { pname = name;
                    pty = t;
                    pborrow = false;
                    pref = true;
                    pmut = true;
                    pstr = false },
                  { edesc = Ident name; espan = f.fspan } )
          | _ -> None)
  in
  let rec collect_chain (e : expr) acc =
    match e.edesc with
    | If_expr (cond, then_b, Some else_b) -> (
        match else_b with
        | { stmts = []; tail = Some ({ edesc = If_expr _; _ } as next) } ->
            collect_chain next ((cond, then_b) :: acc)
        | _ -> (List.rev ((cond, then_b) :: acc), Some else_b))
    | _ -> (List.rev acc, None)
  in
  (* shardAA: outline closed [vec!] element constructions
     ([kind_patterns] returning [Vec<(Kind, Matcher)>] with
     nested alt/seq/lit Arc constructions, ococrt
     media_limit): each large push argument becomes a
     helper returning the element type, so the generated
     function stays under the fn-size guard.  Only closed
     elements (no free idents, no bad shapes) outline. *)
  let body =
    match (body.tail, ret_ty) with
    | Some { edesc = If_expr ({ edesc = Bool_lit true; _ }, blk, None); _ },
      Vec_ty elem
      when f.ftparams = [] && not f.is_proto
           && Sla_error.is_rattle_compat () ->
        let counter = ref 0 in
        let make_helper arg ty =
          incr counter;
          let rec fresh_name n =
            let name =
              Printf.sprintf "%s__elem%d_%d" f.fname !counter n
            in
            if Hashtbl.mem ctx.inst_fns name
               || Hashtbl.mem ctx.fn_sigs name
            then fresh_name (n + 1)
            else name
          in
          let helper_name = fresh_name 0 in
          let helper =
            { f with
              fname = helper_name;
              ftparams = [];
              params = [];
              ret_ty = ty;
              body = { stmts = []; tail = Some arg };
              fpub = false;
              is_extern = false;
              is_proto = false;
              fno_mangle = false;
              is_variadic = false;
              va_name = None;
              fcaps = None;
              ffails = None;
              is_async = false }
          in
          Hashtbl.replace ctx.inst_fns helper_name helper;
          Hashtbl.replace ctx.fn_sigs helper_name helper;
          { edesc = Call (helper_name, []); espan = arg.espan }
        in
        (* Recursively outline nested [vec!] pushes and
           large closed call arguments ([seq(vec![..])] /
           [alt(vec![..])] inside [max_count_patterns]):
           a helper element can itself exceed the guard. *)
        let rec outline_expr (e : expr) : expr =
          let outline_arg arg =
            let arg = outline_expr arg in
            let (nodes, free, bad) =
              analyze { stmts = []; tail = Some arg }
            in
            if bad || free <> [] || nodes < 15 then arg
            else
              match infer_ty ctx subst env arg with
              | Some ty -> make_helper arg (dyn_storage_ty ty)
              | None -> arg
          in
          match e.edesc with
          | If_expr
              ( { edesc = Bool_lit true; _ } as cond,
                blk,
                None ) ->
              let blk' =
                { blk with
                  stmts =
                    List.map
                      (fun (s : stmt) ->
                         match s.sdesc with
                         | Expr_stmt
                             { edesc =
                                 Method_call
                                   ( recv,
                                     "push",
                                     [ arg ] );
                               espan } ->
                             { s with
                               sdesc =
                                 Expr_stmt
                                   { edesc =
                                       Method_call
                                         ( recv,
                                           "push",
                                           [ outline_arg arg ] );
                                     espan } }
                         | _ -> s)
                      blk.stmts }
              in
              { e with edesc = If_expr (cond, blk', None) }
          | Call (name, args) ->
              { e with
                edesc = Call (name, List.map outline_arg args) }
          | Method_call (recv, mname, args) ->
              { e with
                edesc =
                  Method_call
                    ( outline_expr recv,
                      mname,
                      List.map outline_arg args ) }
          | Assoc_call (tname, mname, args) ->
              { e with
                edesc =
                  Assoc_call
                    (tname, mname, List.map outline_arg args) }
          | Array_lit elems ->
              { e with
                edesc = Array_lit (List.map outline_arg elems) }
          | Struct_lit (name, fields, base) ->
              { e with
                edesc =
                  Struct_lit
                    ( name,
                      List.map
                        (fun (n, v) -> (n, outline_arg v))
                        fields,
                      Option.map outline_arg base ) }
          | Enum_lit (name, variant, fields) ->
              { e with
                edesc =
                  Enum_lit
                    ( name,
                      variant,
                      List.map
                        (fun (n, v) -> (n, outline_arg v))
                        fields ) }
          | Cast (inner, ty) ->
              { e with edesc = Cast (outline_expr inner, ty) }
          | _ -> e
        in
        let outline_push (s : stmt) =
          match s.sdesc with
          | Expr_stmt
              { edesc =
                  Method_call
                    ( { edesc = Ident "__slabob_v"; _ } as recv,
                      "push",
                      [ arg ] );
                espan } ->
              let arg = outline_expr arg in
              let (nodes, free, bad) =
                analyze { stmts = []; tail = Some arg }
              in
              if bad || free <> [] || nodes < 15 then
                { s with
                  sdesc =
                    Expr_stmt
                      { edesc =
                          Method_call (recv, "push", [ arg ]);
                        espan } }
              else
                { s with
                  sdesc =
                    Expr_stmt
                      { edesc =
                          Method_call
                            ( recv,
                              "push",
                              [ make_helper arg elem ] );
                        espan } }
          | _ -> s
        in
        let blk' =
          { blk with stmts = List.map outline_push blk.stmts }
        in
        if !counter = 0 then body
        else
          { body with
            tail =
              Some
                { edesc =
                    If_expr
                      ( { edesc = Bool_lit true;
                          espan = f.fspan },
                        blk',
                        None );
                  espan = f.fspan } }
    | _ -> body
  in
  (* shardAM (L7) fn-size outlining: a large plain [match]
     in tail position (ococrt browser_stream_wire
     encode_frame: 9 struct-variant arms, 5252 SA
     instructions) outlines each large arm into a helper
     that re-matches the same scrutinee identifier with
     that single arm (plus a wildcard panic), so binder
     types/borrows are exactly the original ones.  The
     helper takes the scrutinee and the arm's other free
     variables (scalar/borrow locals and parameters, via
     [param_of_free]) and returns the enclosing return
     type, so [return]/[?] in an arm keep their meaning at
     the tail.  Gates: concrete rattle-compat function,
     identifier scrutinee passable as a parameter, at
     least 4 arms and 150 arm AST nodes in total, arm at
     least 20 nodes, no guard, no arm-level
     break/continue/defer (analyze [bad]).  Anything else
     stays inline and loud at the fn-size guard. *)
  let body =
    match body.tail with
    | Some
        { edesc =
            Match_expr
              (({ edesc = Ident scrut_name; _ } as scrut), arms);
          _ }
      when f.ftparams = [] && not f.is_proto
           && Sla_error.is_rattle_compat ()
           && List.length arms >= 4
           && param_of_free scrut_name <> None ->
        let arm_info =
          List.map
            (fun (arm : match_arm) ->
               ( arm,
                 analyze_bound (binder_names arm.pat) arm.body ))
            arms
        in
        let total_nodes =
          List.fold_left
            (fun acc (_, (nodes, _, _)) -> acc + nodes)
            0 arm_info
        in
        if total_nodes < 150 then body
        else begin
          let counter = ref 0 in
          let outline_arm (arm, (nodes, free, bad)) =
            if bad || nodes < 20 || arm.guard <> None then arm
            else
              let free =
                (* Top-level consts and function names are
                   globals the helper references directly, not
                   captures -- unless a local binding shadows
                   the name (shardBN: a closure let named like
                   a global function is still a capture, and
                   [param_of_free] then keeps the arm inline). *)
                List.filter
                  (fun n ->
                     n <> scrut_name
                     && (List.mem_assoc n env
                         || (not (Hashtbl.mem ctx.const_tys n)
                             && not (Hashtbl.mem ctx.fn_sigs n)
                             && not (Hashtbl.mem ctx.inst_fns n))))
                  free
              in
              let params_args =
                List.fold_left
                  (fun acc name ->
                     match (acc, param_of_free name) with
                     | Some l, Some pa -> Some (pa :: l)
                     | _ -> None)
                  (Some []) free
              in
              match
                (params_args, param_of_free scrut_name)
              with
              | Some rev_pa, Some scrut_pa ->
                  let pa = scrut_pa :: List.rev rev_pa in
                  incr counter;
                  let rec fresh_name n =
                    let name =
                      Printf.sprintf "%s__matcharm%d_%d" f.fname
                        !counter n
                    in
                    if Hashtbl.mem ctx.inst_fns name
                       || Hashtbl.mem ctx.fn_sigs name
                    then fresh_name (n + 1)
                    else name
                  in
                  let helper_name = fresh_name 0 in
                  let wildcard_arm =
                    { pat =
                        { pdesc = PWildcard; pspan = f.fspan };
                      guard = None;
                      body =
                        { stmts = [];
                          tail =
                            Some
                              { edesc =
                                  Call
                                    ( "panic",
                                      [ { edesc =
                                            String_lit
                                              "non-exhaustive \
                                               match";
                                          espan = f.fspan } ] );
                                espan = f.fspan } } }
                  in
                  let helper =
                    { f with
                      fname = helper_name;
                      ftparams = [];
                      params = List.map fst pa;
                      ret_ty;
                      body =
                        { stmts = [];
                          tail =
                            Some
                              { edesc =
                                  Match_expr
                                    ( scrut,
                                      [ arm; wildcard_arm ] );
                                espan = f.fspan } };
                      fpub = false;
                      is_extern = false;
                      is_proto = false;
                      fno_mangle = false;
                      is_variadic = false;
                      va_name = None;
                      fcaps = None;
                      ffails = None;
                      is_async = false }
                  in
                  Hashtbl.replace ctx.inst_fns helper_name helper;
                  Hashtbl.replace ctx.fn_sigs helper_name helper;
                  { arm with
                    body =
                      { stmts = [];
                        tail =
                          Some
                            { edesc =
                                Call
                                  ( helper_name,
                                    List.map snd pa );
                              espan = f.fspan } } }
              | _ -> arm
          in
          let arms' = List.map outline_arm arm_info in
          if !counter = 0 then body
          else
            { body with
              tail =
                Some
                  { edesc = Match_expr (scrut, arms');
                    espan = f.fspan } }
        end
    | _ -> body
  in
  match body.tail with
  | Some tail when f.ftparams = [] && not f.is_proto ->
      let (arms, final_else) = collect_chain tail [] in
      if List.length arms < 8 then body
      else begin
        let counter = ref 0 in
        let outline_arm (cond, arm_body) =
          let (nodes, free, bad) = analyze arm_body in
          if bad || nodes < 60 then (cond, arm_body)
          else
            let params_args =
              List.fold_left
                (fun acc name ->
                   match (acc, param_of_free name) with
                   | Some l, Some pa -> Some (pa :: l)
                   | _ -> None)
                (Some []) free
            in
            match params_args with
            | None -> (cond, arm_body)
            | Some rev_pa ->
                let pa = List.rev rev_pa in
                incr counter;
                let rec fresh_name n =
                  let name =
                    Printf.sprintf "%s__arm%d_%d" f.fname
                      !counter n
                  in
                  if Hashtbl.mem ctx.inst_fns name
                     || Hashtbl.mem ctx.fn_sigs name
                  then fresh_name (n + 1)
                  else name
                in
                let helper_name = fresh_name 0 in
                let helper =
                  { f with
                    fname = helper_name;
                    ftparams = [];
                    params = List.map fst pa;
                    ret_ty;
                    body = arm_body;
                    fpub = false;
                    is_extern = false;
                    is_proto = false;
                    fno_mangle = false;
                    is_variadic = false;
                    va_name = None;
                    fcaps = None;
                    ffails = None;
                    is_async = false }
                in
                Hashtbl.replace ctx.inst_fns helper_name helper;
                Hashtbl.replace ctx.fn_sigs helper_name helper;
                ( cond,
                  { stmts = [];
                    tail =
                      Some
                        { edesc =
                            Call
                              ( helper_name,
                                List.map snd pa );
                          espan = f.fspan } } )
        in
        let arms' = List.map outline_arm arms in
        if !counter = 0 then body
        else
          let rec rebuild = function
            | [] -> (
                match final_else with
                | Some b -> { edesc = If_expr (
                      { edesc = Bool_lit true; espan = f.fspan },
                      b, None); espan = f.fspan }
                | None ->
                    { edesc =
                        Call
                          ( "panic",
                            [ { edesc =
                                  String_lit
                                    "non-exhaustive match";
                                espan = f.fspan } ] );
                      espan = f.fspan })
            | [ (cond, arm_body) ] -> (
                match final_else with
                | Some else_b ->
                    { edesc = If_expr (cond, arm_body, Some else_b);
                      espan = f.fspan }
                | None ->
                    { edesc =
                        If_expr
                          ( cond,
                            arm_body,
                            Some
                              { stmts = [];
                                tail =
                                  Some
                                    { edesc =
                                        Call
                                          ( "panic",
                                            [ { edesc =
                                                  String_lit
                                                    "non-exhaustive match";
                                                espan = f.fspan }
                                            ] );
                                      espan = f.fspan } } );
                      espan = f.fspan })
            | (cond, arm_body) :: rest ->
                { edesc =
                    If_expr
                      ( cond,
                        arm_body,
                        Some
                          { stmts = [];
                            tail = Some (rebuild rest) } );
                  espan = f.fspan }
          in
          { body with tail = Some (rebuild arms') }
      end
  | _ -> body

(* shardAB (L3) fn-size outlining: a huge [vec![...]] tail
   (the parser expands it to [let mut __slabob_v = Vec::new();
   __slabob_v.push(e); ...; __slabob_v]) in a function
   returning [Vec<Elem>] -- the ococrt Unicode tables are
   611..2061 pushes and 9k..94k SA instructions in one
   function, past the 5000 fn-size error.  Split the pushes
   into synthesized helper functions of 24 pushes each
   taking [&mut Vec<Elem>]; the caller keeps the [let] and
   calls the helpers in order, so element evaluation order
   and the resulting Vec are unchanged.  Conservative gates:
   concrete function, [Vec] return, the exact vec-expansion
   tail shape, more than 96 pushes, and closed elements
   (the only identifier an element may mention is the
   nested-vec [__slabob_v] its own expansion binds; a free
   variable stays inline and loud at the fn-size guard).
   Helpers go through [rewrite_func] themselves, so nested
   [vec!] / [to_string()] elements rewrite as usual. *)
let rec outline_vec_literal ctx subst (f : func_decl) ret_ty
    (body : block) : block =
  let closed (e : expr) : bool =
    let rec go (e : expr) =
      match e.edesc with
      | Ident n -> n = "__slabob_v"
      | Int_lit _ | Float_lit _ | String_lit _ | Bool_lit _
      | None_ctor -> true
      | Call (name, args) ->
          (* shardBN: the callee name itself can be a local
             (a closure parameter here, since this outline
             only fires on a statement-free body); such an
             element is not closed and stays inline. *)
          not
            (List.exists
               (fun (p : param) -> p.pname = name)
               f.params)
          && List.for_all go args
      | Assoc_call (_, _, args)
      | Array_lit args | Generic_call (_, _, args) ->
          List.for_all go args
      | Binary (_, a, b) -> go a && go b
      | Unary (_, a) | Deref a | Ref a | Ref_mut a | Borrow a
      | Cast (a, _) | Try a | Some_ctor a | Ok_ctor a
      | Err_ctor a | Await a | Array_repeat (a, _) -> go a
      | If_expr (c, t, el) ->
          go c && go_block t
          && (match el with Some b -> go_block b | None -> true)
      | Index (a, b) -> go a && go b
      | Struct_lit (_, fields, base) ->
          List.for_all (fun (_, v) -> go v) fields
          && (match base with Some v -> go v | None -> true)
      | Enum_lit (_, _, fields) ->
          List.for_all (fun (_, v) -> go v) fields
      | Field (a, _) -> go a
      | Method_call (r, _, args) ->
          go r && List.for_all go args
      | Match_expr _ | Switch_expr _ | Closure _ | Apply _
      | Generic_struct_lit _ | Generic_enum_lit _
      | Opt_chain _ | Unsafe_expr _ | Go_spawn _ | Nullish _ ->
          false
    and go_block (b : block) =
      List.for_all go_stmt b.stmts
      && (match b.tail with Some e -> go e | None -> true)
    and go_stmt (s : stmt) =
      match s.sdesc with
      | Let (_, _, v) | Let_const (_, _, v) -> go v
      | Expr_stmt e -> go e
      | _ -> false
    in
    go e
  in
  match (ret_ty, body.tail) with
  | Vec_ty elem, Some tail
    when f.ftparams = [] && not f.is_proto && body.stmts = [] -> (
      match tail.edesc with
      | If_expr
          ( { edesc = Bool_lit true; _ },
            { stmts = let_stmt :: push_stmts;
              tail = Some { edesc = Ident "__slabob_v"; _ } },
            None ) -> (
          let is_push (s : stmt) =
            match s.sdesc with
            | Expr_stmt
                { edesc =
                    Method_call
                      ( { edesc = Ident "__slabob_v"; _ },
                        "push", [ elem_expr ] );
                  _ } ->
                closed elem_expr
            | _ -> false
          in
          match let_stmt.sdesc with
          | Let ("__slabob_v", _, _)
            when List.length push_stmts > 96
                 && List.for_all is_push push_stmts ->
              let chunk_size = 24 in
              let rec chunks acc = function
                | [] -> List.rev acc
                | l ->
                    let rec take n acc = function
                      | [] -> (List.rev acc, [])
                      | x :: xs ->
                          if n = 0 then (List.rev acc, x :: xs)
                          else take (n - 1) (x :: acc) xs
                    in
                    let (c, rest) = take chunk_size [] l in
                    chunks (c :: acc) rest
              in
              let rename_push (s : stmt) : stmt =
                match s.sdesc with
                | Expr_stmt
                    ({ edesc =
                         Method_call (recv, mname, args); _ } as e)
                  ->
                    { s with
                      sdesc =
                        Expr_stmt
                          { e with
                            edesc =
                              Method_call
                                ( { recv with
                                    edesc = Ident "__rt2sa_v" },
                                  mname, args ) } }
                | _ -> s
              in
              let counter = ref 0 in
              let call_stmts =
                List.map
                  (fun chunk ->
                     incr counter;
                     let rec fresh_name n =
                       let name =
                         Printf.sprintf "%s__vec%d_%d" f.fname
                           !counter n
                       in
                       if
                         Hashtbl.mem ctx.inst_fns name
                         || Hashtbl.mem ctx.fn_sigs name
                       then fresh_name (n + 1)
                       else name
                     in
                     let helper_name = fresh_name 0 in
                     let helper =
                       { f with
                         fname = helper_name;
                         ftparams = [];
                         params =
                           [ { pname = "__rt2sa_v";
                               pty = Mut_ref_ty (Vec_ty elem);
                               pborrow = false;
                               pref = true;
                               pmut = true;
                               pstr = false } ];
                         ret_ty = Prim Sa_types.Void;
                         ret_borrow_origin = None;
                         body =
                           { stmts = List.map rename_push chunk;
                             tail = None };
                         fpub = false;
                         is_extern = false;
                         is_proto = false;
                         fno_mangle = false;
                         is_variadic = false;
                         va_name = None;
                         fcaps = None;
                         ffails = None;
                         is_async = false }
                     in
                     let helper = rewrite_func ctx subst helper in
                     Hashtbl.replace ctx.inst_fns helper_name
                       helper;
                     Hashtbl.replace ctx.fn_sigs helper_name
                       helper;
                     { sdesc =
                         Expr_stmt
                           { edesc =
                               Call
                                 ( helper_name,
                                   [ { edesc =
                                         Ident "__slabob_v";
                                       espan = f.fspan } ] );
                             espan = f.fspan };
                       sspan = f.fspan })
                  (chunks [] push_stmts)
              in
              { stmts = [];
                tail =
                  Some
                    { tail with
                      edesc =
                        If_expr
                          ( { edesc = Bool_lit true;
                              espan = f.fspan },
                            { stmts = let_stmt :: call_stmts;
                              tail =
                                Some
                                  { edesc = Ident "__slabob_v";
                                    espan = f.fspan } },
                            None ) } }
          | _ -> body)
      | _ -> body)
  | _ -> body

and rewrite_func ctx subst ?self_ty (f : func_decl) : func_decl =

  let resolved_params =
    List.map
      (fun (p : param) ->
         resolve_param ctx subst f.fspan p)
      f.params
  in
  let resolved_ret = resolve_ty ctx subst f.fspan f.ret_ty in
  (* Slabob R8-C: [dyn Fn] parameters/return become the
     (fn, env) pair struct in the emitted declaration;
     the body environment keeps the closure signature so
     calls dispatch through the invoke wrapper and the
     value forwards as the pair. *)
  let params =
    List.map
      (fun (p : param) ->
         match closure_sig_of_ty p.pty with
         | Some _ ->
             register_dyn_pair ctx f.fspan;
             { p with pty = dyn_pair_ty; pref = false;
                      pborrow = false; pmut = false }
         | None -> (
             match
               if p.pref then None
               else boxed_dyn_sig_of_ty p.pty
             with
             | Some _ ->
                 (* gapfix-c: [Box<dyn Fn>] parameter stores
                    [Box<__SlaDynFn>]; the body environment
                    keeps [Box<dyn Fn>] (resolved_params) so
                    calls dispatch on [*f]. *)
                 register_dyn_pair ctx f.fspan;
                 { p with pty = dyn_storage_ty p.pty;
                          pref = false; pborrow = false;
                          pmut = false }
             | None ->
                 if dyn_ty_mentions_closure p.pty then begin
                   (* work-a 63/64: a container parameter
                      ([Vec<dyn Fn>]/[Vec<Box<dyn Fn>>], by
                      value or borrow) stores the pair
                      container; body env keeps source type. *)
                   register_dyn_pair ctx f.fspan;
                   { p with pty = dyn_storage_ty p.pty }
                 end else p))
      resolved_params
  in
  let ret_ty =
    match closure_sig_of_ty resolved_ret with
    | Some _ ->
        register_dyn_pair ctx f.fspan;
        dyn_pair_ty
    | None -> (
        match boxed_dyn_sig_of_ty resolved_ret with
        | Some _ ->
            register_dyn_pair ctx f.fspan;
            dyn_storage_ty resolved_ret
        | None ->
            if dyn_ty_mentions_closure resolved_ret then begin
              register_dyn_pair ctx f.fspan;
              dyn_storage_ty resolved_ret
            end else resolved_ret)
  in
  let saved_ret = ctx.cur_ret in
  (* shardAC: the body rewrites against the source return
     type, like the body environment keeps source parameter
     types: a [Vec<fn(..)>] return tail ([vec![|x, y| ..]],
     qr masks) must annotate the vec! accumulator
     [Vec<Closure>] so pushes coerce each closure to the
     pair; the storage form [Vec<__SlaDynFn>] has lost the
     signature.  The emitted declaration keeps [ret_ty]. *)
  ctx.cur_ret <- resolved_ret;
  let saved_dyn_ret = ctx.cur_dyn_ret in
  ctx.cur_dyn_ret <-
    (match closure_sig_of_ty resolved_ret with
     | Some _ as sig_ -> sig_
     | None -> boxed_dyn_sig_of_ty resolved_ret);
  let saved_dyn_subst = !(ctx.dyn_subst) in
  ctx.dyn_subst :=
    List.filter_map
      (fun (p : param) ->
         match closure_sig_of_ty p.pty with
         | Some sig_ -> Some (p.pname, sig_)
         | None -> (
             match
               if p.pref then None
               else boxed_dyn_sig_of_ty p.pty
             with
             | Some sig_ -> Some (p.pname, sig_)
             | None -> None))
      resolved_params
    @ saved_dyn_subst;
  let saved_scopes = !(ctx.using_scopes) in
  ctx.using_scopes := [];
  let saved_borrow_params = !(ctx.borrow_params) in
  ctx.borrow_params :=
    List.filter_map
      (fun (p : param) ->
         if p.pref && closure_sig_of_ty p.pty = None then
           Some (p.pname, p.pmut)
         else None)
      resolved_params;
  let saved_closure_env = !(ctx.closure_env) in
  ctx.closure_env := [];
  let env =
    List.map (fun (p : param) -> (p.pname, p.pty)) resolved_params
  in
  let env =
    match self_ty with
    | Some t -> ("self", t) :: env
    | None -> env
  in
  let env =
    match f.va_name with
    | Some v -> (v, Raw_ptr) :: env
    | None -> env
  in
  let body =
    if f.is_proto then f.body
    else
      outline_chain_arms ctx subst f resolved_params self_ty
        ret_ty
        (rewrite_block ctx subst env
           ~expected:(Some resolved_ret)
           (* shardAB (L3): split a huge tail [vec![...]]
              into push helpers before rewriting; the
              source return type ([resolved_ret], per
              shardAC above) is what outline matches on,
              not the storage form [ret_ty]. *)
           (outline_vec_literal ctx subst f resolved_ret
              f.body))
  in
  ctx.cur_ret <- saved_ret;
  ctx.cur_dyn_ret <- saved_dyn_ret;
  ctx.dyn_subst := saved_dyn_subst;
  ctx.using_scopes := saved_scopes;
  ctx.borrow_params := saved_borrow_params;
  ctx.closure_env := saved_closure_env;
  { f with ftparams = []; params; ret_ty; body }

let process_fn_queue ctx =
  while not (Queue.is_empty ctx.fn_queue) do
    let (name, args, span) = Queue.pop ctx.fn_queue in
    let mangled = mangle_args name args in
    let template = Hashtbl.find ctx.gfns name in
    let subst = List.combine template.ftparams args in
    let decl = rewrite_func ctx subst template in
    let decl = { decl with fname = mangled; fno_mangle = false } in
    ignore span;
    Hashtbl.replace ctx.inst_fns mangled decl;
    Hashtbl.replace ctx.fn_sigs mangled decl
  done

(* Impl/@overload target resolution (BI generic @overload
   target): a plain target keys methods by its own name; a
   concrete generic target ([@overload Box2<i32>])
   instantiates and keys by the mangled instantiation name,
   which is also the receiver type operator dispatch sees.
   A generic target with no type arguments stays the loud
   generic-impl reject at the call site. *)
let impl_target ctx (im : impl_decl) : string * ty =
  if Hashtbl.mem ctx.opaque_structs im.itype then
    err im.ispan
      (Printf.sprintf
         "impl for opaque struct '%s' is not in the face8 \
          subset (its layout is external; wrap the *%s / ptr \
          handle in a plain struct to attach methods)"
         im.itype im.itype);
  match im.itype_args with
  | [] ->
      if Hashtbl.mem ctx.plain_structs im.itype then
        (im.itype, Struct_ty im.itype)
      else if Hashtbl.mem ctx.plain_enums im.itype then
        (im.itype, Enum_ty im.itype)
      else if slabob_prim_of_name im.itype <> None then
        (* Slabob P0-D: primitive impl target ([impl ToF64
           for u8]); the spelling is the method-table key so
           [impl ... for usize] and [impl ... for u64]
           coexist, dispatch preferring the canonical name. *)
        let t = Option.get (slabob_prim_of_name im.itype) in
        (im.itype, Prim t)
      else
        err im.ispan
          (Printf.sprintf
             "impl target '%s' is not a struct/enum declared \
              in this program"
             im.itype)
  | args ->
      let args = List.map (resolve_ty ctx [] im.ispan) args in
      if Hashtbl.mem ctx.gstructs im.itype then
        let mangled = instantiate_struct ctx im.ispan im.itype args in
        (mangled, Struct_ty mangled)
      else if Hashtbl.mem ctx.genums im.itype then
        let mangled = instantiate_enum ctx im.ispan im.itype args in
        (mangled, Enum_ty mangled)
      else
        err im.ispan
          (Printf.sprintf
             "@overload target '%s<...>' is not a generic \
              struct/enum declared in this program"
             im.itype)

(* slabob R5-D: a generic impl template ([impl<T> Wrap<T>],
   [impl<T> Trait for Wrap<T>]) over a declared generic
   struct/enum; expanded per instantiation, never resolved
   as a concrete impl. *)
let is_gen_impl_template ctx (im : impl_decl) =
  im.itype_args <> []
  && (Hashtbl.mem ctx.gstructs im.itype
      || Hashtbl.mem ctx.genums im.itype)
  && List.exists ty_mentions_ty_var im.itype_args

let make_ctx (prog : program) ~validate =
  let user_option =
    List.exists
      (fun d ->
         match d with
         | Struct sd -> sd.sname = "Option"
         | Enum ed -> ed.ename = "Option"
         | _ -> false)
      prog.decls
  in
  let user_result =
    List.exists
      (fun d ->
         match d with
         | Struct sd -> sd.sname = "Result"
         | Enum ed -> ed.ename = "Result"
         | _ -> false)
      prog.decls
  in
  (* Presize the lookup-only tables from the declaration
     count: a whole-program unit carries thousands of
     concrete functions/structs, and starting at 8/16 buckets
     rehashes every entry O(log n) times.  Tables
     whose [Hashtbl.fold] order reaches the output
     ([inst_structs]/[inst_enums]/[opt_enums]/[res_enums]/
     [inst_fns], and the template tables iterated by the
     validation pass) keep their historic initial sizes so
     declaration order in the emitted program is unchanged. *)
  let ndecls = List.length prog.decls in
  let fn_cap = max 16 (min 8192 ndecls) in
  let ty_cap = max 16 (min 2048 (ndecls / 4)) in
  let ctx =
    { gstructs = Hashtbl.create 8; genums = Hashtbl.create 8;
      gfns = Hashtbl.create 8;
      plain_structs = Hashtbl.create ty_cap;
      opaque_structs = Hashtbl.create 8;
      plain_enums = Hashtbl.create ty_cap;
      aliases = Hashtbl.create 8;
      alias_warned = Hashtbl.create 8;
      alias_depth = ref 0;
      plain_struct_names = Hashtbl.create ty_cap;
      plain_enum_names = Hashtbl.create ty_cap;
      fn_sigs = Hashtbl.create fn_cap; ov_sets = Hashtbl.create 8;
      fn_out = Hashtbl.create fn_cap;
      methods = Hashtbl.create fn_cap;
      const_tys = Hashtbl.create ty_cap;
      inst_structs = Hashtbl.create 8;
      inst_enums = Hashtbl.create 8;
      derive_templates = Hashtbl.create 4;
      inst_impls = ref [];
      gen_impl_templates = Hashtbl.create 4;
      pending_gen_impls = ref [];
      none_anns = ref [];
      gen_anns = ref [];
      inst_info = Hashtbl.create 8; opt_enums = Hashtbl.create 8;
      res_enums = Hashtbl.create 8;
      inst_fns = Hashtbl.create 8; fn_queue = Queue.create ();
      fn_started = Hashtbl.create 8;
      struct_in_progress = Hashtbl.create 8;
      user_option; user_result; validate;
      cur_ret = Prim Sa_types.Void;
      using_global =
        List.filter_map
          (fun d ->
             match d with Using (prefix, _) -> Some prefix | _ -> None)
          prog.decls;
      using_scopes = ref [];
      gmethods = Hashtbl.create 8;
      gmethod_queue = Queue.create ();
      gmethod_started = Hashtbl.create 8;
      dyn_queue = Queue.create ();
      vec_spec_queue = Queue.create ();
      dyn_counter = ref 0;
      cfs_counter = ref 0;
      dyn_subst = ref [];
      dyn_invoke_cache = Hashtbl.create 8;
      cur_dyn_ret = None;
      borrow_params = ref [];
      closure_env = ref [];
      bt_templates =
        List.filter_map
          (fun d ->
             match d with
             | Func f
               when String.length f.fname > 12
                    && String.sub f.fname 0 12 = "__slabob_bt_" -> (
                 let rest =
                   String.sub f.fname 12
                     (String.length f.fname - 12)
                 in
                 let shape_opt =
                   (* slabob bob-feed: the shape is length-
                      prefixed ([__slabob_bt_<len>_<shape>__...])
                      because a shape like [Ref___SlaIoError]
                      ([impl Piece for &std::io::Error]) makes
                      the first [__] ambiguous.  Unprefixed
                      names keep the historic first-[__] split. *)
                   let digits =
                     let rec go i =
                       if
                         i < String.length rest
                         && rest.[i] >= '0' && rest.[i] <= '9'
                       then go (i + 1)
                       else i
                     in
                     go 0
                   in
                   if
                     digits > 0 && digits < String.length rest
                     && rest.[digits] = '_'
                   then
                     match
                       int_of_string_opt
                         (String.sub rest 0 digits)
                     with
                     | Some len
                       when digits + 1 + len + 2
                            <= String.length rest
                            && String.sub rest (digits + 1 + len) 2
                               = "__" ->
                         Some
                           (String.sub rest (digits + 1) len)
                     | _ -> None
                   else
                      (* A named reference target may itself contain
                         [__] (module mangling or an injected builtin).
                         Recover that shape from the receiver signature,
                         not from the first separator in its name. *)
                      let named_shape =
                        let rec named = function
                          | Ref_ty t | Mut_ref_ty t -> named t
                          | Struct_ty n | Enum_ty n -> Some n
                          | _ -> None
                        in
                        match f.params with
                        | (p : param) :: _ -> (
                            match named p.pty with
                            | Some n ->
                                (* [&self] adds a signature layer, not
                                   a target-shape layer. The generated
                                   prefix identifies the impl target. *)
                                List.find_opt
                                  (fun shape ->
                                     String.length rest > String.length shape + 2
                                     && String.sub rest 0 (String.length shape + 2)
                                        = shape ^ "__")
                                  (List.map (fun pre -> pre ^ "_" ^ n)
                                     [ "Ref"; "RefMut"; "RefRef"; "RefMutRef" ])
                            | None -> None)
                        | [] -> None
                      in
                      let rec find i =
                        if i + 1 >= String.length rest then None
                        else if rest.[i] = '_' && rest.[i + 1] = '_'
                        then Some (String.sub rest 0 i)
                        else find (i + 1)
                      in
                      match named_shape with
                      | Some _ as shape -> shape
                      | None -> find 0
                 in
                 match shape_opt with
                 | Some shape ->
                     let prefix =
                       (* length prefix + '_' when present *)
                       let rec go i =
                         if
                           i < String.length rest
                           && rest.[i] >= '0' && rest.[i] <= '9'
                         then go (i + 1)
                         else i
                       in
                       let d = go 0 in
                       if d > 0 && d < String.length rest
                          && rest.[d] = '_'
                       then d + 1
                       else 0
                     in
                     let tm =
                       String.sub rest
                         (prefix + String.length shape + 2)
                         (String.length rest - prefix
                          - String.length shape - 2)
                     in
                     (* [<Trait>__<method>]: split at the last
                        [__] so method names with [_] and trait
                        names with [__] (module prefix) survive *)
                     let rec last_sep i acc =
                       if i + 1 >= String.length tm then acc
                       else
                         last_sep (i + 1)
                           (if tm.[i] = '_' && tm.[i + 1] = '_'
                            then Some i
                            else acc)
                     in
                     (match last_sep 0 None with
                      | Some i when i > 0 ->
                          Some
                            ( shape,
                              String.sub tm 0 i,
                              String.sub tm (i + 2)
                                (String.length tm - i - 2),
                              f )
                      | _ -> None)
                 | None -> None)
             | _ -> None)
          prog.decls }
  in
  List.iter
    (fun d ->
       match d with
       | Struct sd when sd.sopaque ->
           Hashtbl.replace ctx.opaque_structs sd.sname ()
       | _ -> ())
    prog.decls;
  List.iter
    (fun d ->
       match d with
       | Type_alias ad -> Hashtbl.replace ctx.aliases ad.aname ad
       | _ -> ())
    prog.decls;
  List.iter
    (fun d ->
       match d with
       | Struct sd when sd.stparams = [] && not sd.sopaque ->
           Hashtbl.replace ctx.plain_struct_names sd.sname ()
       | Enum ed when ed.etparams = [] ->
           Hashtbl.replace ctx.plain_enum_names ed.ename ()
       | _ -> ())
    prog.decls;
  (* Collect templates first so plain declarations can
     instantiate them. *)
  List.iter
    (fun d ->
       match d with
       | Struct sd when sd.stparams <> [] ->
           if Hashtbl.mem ctx.gstructs sd.sname then
             err sd.sspan
               (Printf.sprintf "duplicate type declaration '%s'" sd.sname);
           Hashtbl.add ctx.gstructs sd.sname sd
       | Enum ed when ed.etparams <> [] ->
           if
             Hashtbl.mem ctx.genums ed.ename
             || Hashtbl.mem ctx.gstructs ed.ename
           then
             err ed.espan
               (Printf.sprintf "duplicate type declaration '%s'" ed.ename);
           Hashtbl.add ctx.genums ed.ename ed
       | Func f when f.ftparams <> [] ->
           if contains_ov_marker f.fname then
             err f.fspan
               (Printf.sprintf
                  "function name `%s` uses the reserved `__ov_` \
                   marker (reserved for overload member symbols)"
                  f.fname);
           if Hashtbl.mem ctx.gfns f.fname then
             err f.fspan
               (Printf.sprintf "duplicate function '%s'" f.fname);
           Hashtbl.add ctx.gfns f.fname f
       | _ -> ())
    prog.decls;
  (* Register @derive marker impls on generic structs/enums before
     any field/signature resolution can instantiate them
     (unit 21 S4d; see [derive_instantiation]). *)
  List.iter
    (fun d ->
       match d with
       | Impl im
         when Hashtbl.mem ctx.gstructs im.itype
              || Hashtbl.mem ctx.genums im.itype ->
           let derives =
             List.filter_map
               (fun ((m : func_decl), _) ->
                  derive_marker_method m.fname)
               im.imethods
           in
           if derives <> []
              && List.length derives = List.length im.imethods
           then
             Hashtbl.replace ctx.derive_templates im.itype derives;
           if is_gen_impl_template ctx im then
             Hashtbl.replace ctx.gen_impl_templates im.itype
               (im
                :: (match
                      Hashtbl.find_opt ctx.gen_impl_templates
                        im.itype
                    with
                    | Some rest -> rest
                    | None -> []))
       | _ -> ())
    prog.decls;
  (* Resolve plain struct/enum field types. *)
  List.iter
    (fun d ->
       match d with
       | Struct sd when sd.stparams = [] ->
           if
             Hashtbl.mem ctx.gstructs sd.sname
             || Hashtbl.mem ctx.genums sd.sname
           then
             err sd.sspan
               (Printf.sprintf "duplicate type declaration '%s'" sd.sname);
           let fields =
             List.map
               (fun (n, t) -> (n, resolve_ty ctx [] sd.sspan t))
               sd.sfields
           in
           Hashtbl.add ctx.plain_structs sd.sname
             { sd with sfields = fields }
       | Enum ed when ed.etparams = [] ->
           if
             Hashtbl.mem ctx.genums ed.ename
             || Hashtbl.mem ctx.gstructs ed.ename
           then
             err ed.espan
               (Printf.sprintf "duplicate type declaration '%s'" ed.ename);
           let variants =
             List.map
               (fun (v : enum_variant) ->
                  { v with
                    vfields =
                      List.map
                        (fun (n, t) ->
                           (n, resolve_ty ctx [] v.vspan t))
                        v.vfields })
               ed.evariants
           in
           Hashtbl.add ctx.plain_enums ed.ename
             { ed with evariants = variants }
       | _ -> ())
    prog.decls;
  (* Concrete function signatures (resolved), grouped by name
     for overload sets (unit 21 S1c1 plain sets, S1c2 extern
     and variadic members).  Members sharing one signature
     class (member key: fixed parameters plus the variadic
     marker) form one class; the only multi-declaration class
     is an extern prototype paired with its definition, whose
     representative is the definition.  A single class keeps
     the legacy plain-name registration; several classes form
     an overload set whose members register under their
     member keys. *)
  (* Group concrete declarations by name in a hash table,
     remembering first-appearance order separately.  The
     previous association list paid an O(groups) scan plus an
     O(groups) list-append copy for every concrete function
     -- quadratic in program size (a 4k-function unit copied
     ~8M cons cells per [make_ctx], and [make_ctx] runs
     twice per compile) and dominated monomorphization
     allocation.  Member lists accumulate newest-first and
     are reversed back to declaration order at use, so
     grouping, class order and redeclaration diagnostics
     are unchanged. *)
  let concrete_group_tbl :
      (string, func_decl list ref) Hashtbl.t =
    Hashtbl.create (max 16 (min 8192 (List.length prog.decls)))
  in
  let concrete_group_order : string list ref = ref [] in
  List.iter
    (fun d ->
       match d with
       | Func f when f.ftparams = [] ->
           if contains_ov_marker f.fname then
             err f.fspan
               (Printf.sprintf
                  "function name `%s` uses the reserved `__ov_` \
                   marker (reserved for overload member symbols)"
                  f.fname);
           if Hashtbl.mem ctx.gfns f.fname then
             err f.fspan
               (Printf.sprintf
                  "generic overload conflict for '%s' in sla unit 18 \
                   (error.GenericOverloadConflict: a generic template \
                   does not participate in overloading; '%s' may not \
                   name both a generic function and a concrete \
                   function)"
                  f.fname f.fname);
           let params =
             List.map
               (fun (p : param) ->
                  resolve_param ctx [] f.fspan p)
               f.params
           in
           let ret_ty = resolve_ty ctx [] f.fspan f.ret_ty in
           let resolved = { f with params; ret_ty } in
           (match Hashtbl.find_opt concrete_group_tbl f.fname with
            | Some cell -> cell := resolved :: !cell
            | None ->
                Hashtbl.add concrete_group_tbl f.fname
                  (ref [ resolved ]);
                concrete_group_order :=
                  f.fname :: !concrete_group_order)
       | _ -> ())
    prog.decls;
  List.iter
    (fun name ->
       let cell = Hashtbl.find concrete_group_tbl name in
       let members = List.rev !cell in
       (* Group members into signature classes by member key,
          preserving declaration order.  Classes and their
          members accumulate newest-first (cons, not append)
          and are reversed back below. *)
       let classes : (string * func_decl list ref) list ref = ref [] in
       List.iter
         (fun (f : func_decl) ->
            let key = ov_member_key name f.params f.is_variadic in
            match List.assoc_opt key !classes with
            | Some c -> c := f :: !c
            | None -> classes := (key, ref [ f ]) :: !classes)
         members;
       let classes =
         List.rev_map (fun (key, c) -> (key, List.rev !c)) !classes
       in
       let redeclaration (f : func_decl) (prev : func_decl) =
         if prev.ret_ty <> f.ret_ty then
           err f.fspan
             (Printf.sprintf
                "Redeclaration: function `%s` is already \
                 defined (overloads may not differ by \
                 return type only)"
                name)
         else
           err f.fspan
             (Printf.sprintf
                "Redeclaration: duplicate function `%s` \
                 is already defined (identical parameters \
                 and return type)"
                name)
       in
       let reps =
         List.map
           (fun (key, class_members) ->
              let protos =
                List.filter (fun (f : func_decl) -> f.is_proto) class_members
              in
              let defs =
                List.filter
                  (fun (f : func_decl) -> not f.is_proto)
                  class_members
              in
              let rep =
                match (protos, defs) with
                | [], [ d ] -> d
                | [ p ], [] -> p
                | [ p ], [ d ] ->
                    (* face8 cap/extern: the prototype is
                       dropped in favour of the definition, so
                       its contract annotations must agree with
                       the definition's exactly (as sets;
                       [None] legacy vs [Some []] explicit-none
                       differ -- the hidden token parameters
                       differ).  Before this check a
                       [@capability(fs)] prototype paired with
                       a plain definition silently dropped the
                       capability charge (native laundering
                       sample, face8 P0).  Mirrors the referee
                       externPrototypePairsWith consistency
                       rule, extended to the contract surface. *)
                    let same_kinds a b =
                      match (a, b) with
                      | None, None -> true
                      | Some xs, Some ys ->
                          List.sort compare xs
                          = List.sort compare ys
                      | _ -> false
                    in
                    if
                      p.is_extern && d.is_extern
                      && p.ret_ty = d.ret_ty
                      && not (same_kinds p.fcaps d.fcaps)
                    then
                      err d.fspan
                        (Printf.sprintf
                           "Redeclaration: extern prototype of \
                            `%s` and its definition disagree on \
                            @capability (annotate both with the \
                            same capability set; a prototype \
                            annotation is never silently dropped)"
                           name)
                    else if
                      p.is_extern && d.is_extern
                      && p.ret_ty = d.ret_ty
                      && not (same_kinds p.ffails d.ffails)
                    then
                      err d.fspan
                        (Printf.sprintf
                           "Redeclaration: extern prototype of \
                            `%s` and its definition disagree on \
                            @fails (annotate both with the same \
                            failure set; a prototype annotation \
                            is never silently dropped)"
                           name)
                    else if p.is_extern && d.is_extern && p.ret_ty = d.ret_ty
                    then begin
                      Hashtbl.replace ctx.fn_out
                        (fn_out_key p.fname p) None;
                      d
                    end else
                      redeclaration d p
                | _ ->
                    let first = List.hd class_members in
                    let second = List.nth class_members 1 in
                    redeclaration second first
              in
              (key, rep))
           classes
       in
       match reps with
       | [ (_, single) ] ->
           Hashtbl.add ctx.fn_sigs name single;
           Hashtbl.replace ctx.fn_out (fn_out_key name single)
             (Some name)
       | _ ->
           let members' =
             List.map
               (fun (key, (f : func_decl)) -> { f with fname = key })
               reps
           in
           List.iter
             (fun (f : func_decl) ->
                Hashtbl.add ctx.fn_sigs f.fname f;
                Hashtbl.replace ctx.fn_out (fn_out_key name f)
                  (Some f.fname))
             members';
           Hashtbl.add ctx.ov_sets name members')
    (List.rev !concrete_group_order);
  (* Method signatures (resolved). *)
  List.iter
    (fun d ->
       match d with
       | Impl im ->
           if is_gen_impl_template ctx im then
             (* slabob R5-D generic impl template: expanded
                per instantiation by
                [gen_impl_instantiation]. *)
             ()
           else if Hashtbl.mem ctx.derive_templates im.itype then
             (* @derive marker impl: expanded per instantiation
                by [derive_instantiation], no methods here. *)
             ()
           else if
             im.itype_args = [] && Hashtbl.mem ctx.gstructs im.itype
           then
             err im.ispan
               (Printf.sprintf
                  "impl for generic struct '%s' is not in the sla \
                   unit 13 subset (generic impls are a later unit)"
                  im.itype)
           else if
             im.itype_args = [] && Hashtbl.mem ctx.genums im.itype
           then
             err im.ispan
               (Printf.sprintf
                  "impl for generic enum '%s' is not in the sla \
                   unit 21 S4d subset (generic impls are a \
                   later unit; @derive expands per instantiation)"
                  im.itype)
           else begin
           let (target_name, self_ty) = impl_target ctx im in
           List.iter
             (fun ((m : func_decl), has_self) ->
                if gmethod_tparams m <> [] then
                  (* slabob R7-B generic method template;
                     signature types resolve at instantiation
                     once [T] is bound from the arguments. *)
                  Hashtbl.replace ctx.gmethods
                    (target_name, m.fname) (m, has_self, self_ty)
                else begin
                let params =
                  List.map
                    (fun (p : param) ->
                       resolve_param ctx [] m.fspan p)
                    m.params
                in
                let ret_ty = resolve_ty ctx [] m.fspan m.ret_ty in
                let full =
                  { m with
                    ftparams = [];
                    params = with_self_param has_self self_ty params;
                    ret_ty }
                in
                Hashtbl.add ctx.methods (target_name, m.fname)
                  (full, has_self)
                end)
             im.imethods
           end
       | Const c ->
           Hashtbl.add ctx.const_tys c.cname
             (resolve_ty ctx [] c.cspan c.cty)
       | _ -> ())
    prog.decls;
  (* slabob R8-C: [dyn Fn] functions are ordinary
     functions whose closure-typed parameters/return
     rewrite to the (fn, env) pair struct in
     [rewrite_func]; no template diversion. *)
  ctx

let monomorphize (prog : program) : program =
  (* Validation pass over the templates under the identity
     substitution, in a throwaway context.  Skipped when the
     program declares no generic struct/enum/function at
     all (the common whole-program case: frontend-generated
     units are already concrete): the three template tables
     are then empty, the pass below iterates nothing, and
     its [make_ctx] -- resolving every plain field and
     concrete signature a second time, only to discard the
     context -- is pure waste.  Every diagnostic that
     [make_ctx] can raise still fires from the main context
     below in the same order; the one validate-only
     leniency (an unbound [Ty_var] resolving to itself)
     becomes the main context's unbound-variable error, so
     single-error programs report identically.  Programs
     with any generic declaration take the historic path
     unchanged. *)
  let has_generics =
    List.exists
      (fun d ->
         match d with
         | Struct sd -> sd.stparams <> []
         | Enum ed -> ed.etparams <> []
         | Func f -> f.ftparams <> []
         | Impl im ->
             List.exists
               (fun ((m : func_decl), _) ->
                  gmethod_tparams m <> [])
               im.imethods
         | _ -> false)
      prog.decls
  in
  if has_generics then begin
  let vctx = make_ctx prog ~validate:true in
  Hashtbl.iter
    (fun _name (sd : struct_decl) ->
       let subst = List.map (fun tp -> (tp, Ty_var tp)) sd.stparams in
       List.iter
         (fun (_, t) -> ignore (resolve_ty vctx subst sd.sspan t))
         sd.sfields)
    vctx.gstructs;
  Hashtbl.iter
    (fun _name (ed : enum_decl) ->
       let subst = List.map (fun tp -> (tp, Ty_var tp)) ed.etparams in
       List.iter
         (fun (v : enum_variant) ->
            List.iter
              (fun (_, t) -> ignore (resolve_ty vctx subst v.vspan t))
              v.vfields)
         ed.evariants)
    vctx.genums;
  Hashtbl.iter
    (fun _name (f : func_decl) ->
       let subst = List.map (fun tp -> (tp, Ty_var tp)) f.ftparams in
       ignore (rewrite_func vctx subst f))
    vctx.gfns;
  Hashtbl.iter
    (fun _ ((m : func_decl), kind, self_ty) ->
       let subst =
         List.map
           (fun tp -> (tp, Ty_var tp))
           (gmethod_tparams m)
       in
       ignore
         (if kind <> No_self then
            rewrite_func vctx subst ~self_ty m
          else rewrite_func vctx subst m))
    vctx.gmethods;
  process_fn_queue vctx
  end;
  let ctx = make_ctx prog ~validate:false in
  let decls' =
    List.filter_map
      (fun d ->
         match d with
         | Func f when f.ftparams <> [] -> None
         | Func f ->
             (match
                Hashtbl.find_opt ctx.fn_out (fn_out_key f.fname f)
              with
              | Some None ->
                  (* A prototype paired with its definition:
                     the definition carries the class. *)
                  None
              | Some (Some out_name) ->
                  let decl = rewrite_func ctx [] f in
                  Some (Func { decl with fname = out_name })
              | None ->
                  let decl = rewrite_func ctx [] f in
                  Some (Func decl))
         | Struct sd when sd.stparams <> [] -> None
         | Struct sd ->
             Some
               (Struct
                  (dyn_storage_struct ctx
                     (Hashtbl.find ctx.plain_structs sd.sname)))
         | Enum ed when ed.etparams <> [] -> None
         | Enum ed ->
             Some
               (Enum
                  (dyn_storage_enum ctx
                     (Hashtbl.find ctx.plain_enums ed.ename)))
         | Impl im when Hashtbl.mem ctx.derive_templates im.itype ->
             (* @derive marker impl: the per-instantiation
                impls in [ctx.inst_impls] replace it. *)
             None
         | Impl im when is_gen_impl_template ctx im ->
             (* slabob R5-D generic impl template: the
                per-instantiation impls drained below replace
                it. *)
             None
         | Impl im ->
             let (target_name, self_ty) = impl_target ctx im in
             let methods =
               List.filter_map
                 (fun ((m : func_decl), has_self) ->
                    if gmethod_tparams m <> [] then None
                    else
                      Some
                        ( (if has_self <> No_self then
                             rewrite_func ctx [] ~self_ty m
                           else rewrite_func ctx [] m),
                          has_self ))
                 im.imethods
             in
             Some
               (Impl
                  { im with
                    itype = target_name; itype_args = [];
                    imethods = methods })
         | Test t ->
             ctx.cur_ret <- Prim Sa_types.Void;
             Some
               (Test
                  { t with
                    tbody =
                      rewrite_block ctx [] [] ~expected:None t.tbody })
         | Const c ->
             let cty = resolve_ty ctx [] c.cspan c.cty in
             Some
               (Const
                  { c with
                    cty;
                    cvalue =
                      rewrite_expr ctx [] [] ~expected:(Some cty)
                        c.cvalue })
         | Macro m ->
             (* User macros (unit 21 S3a) pass through with
                their declared parameter types resolved; the
                body is deliberately not rewritten here: it is
                expanded at lowering time in the caller's
                environment, and an unreferenced macro body
                must not fail this pass. *)
             Some
               (Macro
                  { m with
                    mparams =
                      List.map
                        (fun p ->
                           { p with
                             mpty =
                               Option.map
                                 (resolve_ty ctx [] p.mpspan)
                                 p.mpty })
                        m.mparams })
         | Import _ | Using _ | Sublanguage_reg _ | Shader _ | Check_hook _ | Type_alias _ -> Some d)
      prog.decls
  in
  (* Drain every instantiation queue to a fixpoint:
     rewriting one body may queue generic functions,
     generic-impl instantiations, generic methods, or
     [dyn Fn] clones/helpers (slabob R5-D/R7-B). *)
  let rec drain_all () =
    process_fn_queue ctx;
    let pending = !(ctx.pending_gen_impls) in
    ctx.pending_gen_impls := [];
    List.iter
      (fun (mangled, self_ty, subst, (im : impl_decl)) ->
         let methods =
           List.filter_map
             (fun ((m : func_decl), has_self) ->
                let leftover =
                  List.filter
                    (fun tp -> not (List.mem_assoc tp subst))
                    (gmethod_tparams m)
                in
                if leftover <> [] then None
                else
                  Some
                    ( (if has_self <> No_self then
                         rewrite_func ctx subst ~self_ty m
                       else rewrite_func ctx subst m),
                      has_self ))
             im.imethods
         in
         if methods <> [] then
           ctx.inst_impls :=
             { itype = mangled; itype_args = [];
               imethods = methods; ispan = im.ispan }
             :: !(ctx.inst_impls))
      (List.rev pending);
    while not (Queue.is_empty ctx.gmethod_queue) do
      let (target, mangled, template, kind, self_ty, subst) =
        Queue.pop ctx.gmethod_queue
      in
      let decl =
        if kind <> No_self then
          rewrite_func ctx subst ~self_ty template
        else rewrite_func ctx subst template
      in
      let decl =
        { decl with fname = mangled; ftparams = [] }
      in
      ctx.inst_impls :=
        { itype = target; itype_args = [];
          imethods = [ (decl, kind) ]; ispan = template.fspan }
        :: !(ctx.inst_impls)
    done;
    while not (Queue.is_empty ctx.vec_spec_queue) do
      let (clone_name, orig, clone) = Queue.pop ctx.vec_spec_queue in
      let decl' =
        try rewrite_func ctx [] clone
        with _ ->
          (* Clone body used a slice-only shape the scan
             missed: fall back to the original declaration
             under the clone name; call sites keep the
             packed-copy coercion, semantics unchanged. *)
          let d = rewrite_func ctx [] orig in
          { d with fname = clone_name }
      in
      Hashtbl.replace ctx.inst_fns decl'.fname decl';
      Hashtbl.replace ctx.fn_sigs decl'.fname decl'
    done;
    while not (Queue.is_empty ctx.dyn_queue) do
      let (decl, subst_map) = Queue.pop ctx.dyn_queue in
      let saved = !(ctx.dyn_subst) in
      ctx.dyn_subst := subst_map;
      let decl' = rewrite_func ctx [] decl in
      ctx.dyn_subst := saved;
      Hashtbl.replace ctx.inst_fns decl'.fname decl';
      Hashtbl.replace ctx.fn_sigs decl'.fname decl'
    done;
    if
      !(ctx.pending_gen_impls) <> []
      || not (Queue.is_empty ctx.fn_queue)
      || not (Queue.is_empty ctx.gmethod_queue)
      || not (Queue.is_empty ctx.dyn_queue)
      || not (Queue.is_empty ctx.vec_spec_queue)
    then drain_all ()
  in
  drain_all ();
  (* Pre-register the pair struct outside the folds below
     so [dyn_storage_struct] never mutates [inst_structs]
     during its own fold. *)
  if
    Hashtbl.fold
      (fun _ (sd : struct_decl) acc ->
         acc
         || List.exists
              (fun (_, t) -> dyn_ty_mentions_closure t)
              sd.sfields)
      ctx.inst_structs false
  then register_dyn_pair ctx Sla_error.dummy_span;
  (* work-a 63: [Option<dyn Fn>] / [Result<Box<dyn Fn>, _>]
     payloads store the pair like a declared enum field. *)
  let opt_decls =
    Hashtbl.fold
      (fun _ ed acc -> Enum (dyn_storage_enum ctx ed) :: acc)
      ctx.opt_enums []
  in
  let res_decls =
    Hashtbl.fold
      (fun _ ed acc -> Enum (dyn_storage_enum ctx ed) :: acc)
      ctx.res_enums []
  in
  let inst_struct_decls =
    Hashtbl.fold
      (fun _ sd acc -> Struct (dyn_storage_struct ctx sd) :: acc)
      ctx.inst_structs []
  in
  let inst_enum_decls =
    Hashtbl.fold
      (fun _ ed acc -> Enum (dyn_storage_enum ctx ed) :: acc)
      ctx.inst_enums []
  in
  let inst_fn_decls =
    Hashtbl.fold (fun _ f acc -> Func f :: acc) ctx.inst_fns []
  in
  let inst_impl_decls =
    List.map (fun im -> Impl im) (List.rev !(ctx.inst_impls))
  in
  { decls =
      opt_decls @ res_decls @ inst_struct_decls @ inst_enum_decls
      @ inst_impl_decls
      @ decls' @ inst_fn_decls }
