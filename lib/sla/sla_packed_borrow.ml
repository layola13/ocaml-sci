(* Packed argument copies die at caller cleanup. Source owner annotations
   do not extend that lifetime; unproved pointer escapes must stay errors. *)
open Sla_ast

let may_hold_borrow ~struct_fields ~enum_fields ty =
  let rec go seen = function
    | Slice_ty _ | Ref_ty _ | Mut_ref_ty _ | Raw_ptr
    | Prim Sa_types.Ptr | Iter_ty _ | Closure_ty _ -> true
    | Struct_ty "Str" | Struct_ty "__SlaDynFn" -> true
    (* Owned String copies its bytes; an aggregate holding one (bob Img)
       does not retain a packed temporary merely by containing it. *)
    | Struct_ty "String" -> false
    | Struct_ty name -> named seen ("struct:" ^ name) (struct_fields name)
    | Enum_ty name -> named seen ("enum:" ^ name) (enum_fields name)
    | Vec_ty t | Array_ty (t, _) | Box_ty t | Refcell_ty t
    | Rc_ty (_, t) | Future_ty t | Task_ty t -> go seen t
    | Generic_ty _ | Ty_var _ -> true
    | Prim _ | Map_ty _ | Set_ty _ -> false
  and named seen key fields =
    if List.mem key seen then false
    else match fields with
      | None -> true
      (* Layout field types erase owned aggregates to ptr slots (String,
         Vec homes); a ptr slot alone does not prove the aggregate can
         retain a borrow. Borrow-shaped fields (Str, slices, refs,
         containers of them) still count. *)
      | Some ts ->
          List.exists
            (function Prim Sa_types.Ptr -> false | t -> go (key :: seen) t)
            ts
  in
  go [] ty

(* Restricted constructive proof: String results built from literals,
   concatenation and the numeric-to-string intrinsic own independent bytes.
   Never treat a general call, view, dereference or pointer cast as a copy.
   Mutations join monotonically across branches/loops; unknown syntax fails. *)
let copies_string_return (callee : func_decl) =
  let origins = Hashtbl.create 16 in
  List.iter (fun (p : param) -> Hashtbl.replace origins p.pname true) callee.params;
  let returns = ref [] in
  let unsupported = ref false in
  let rec depends (e : expr) = match e.edesc with
    | String_lit _ | Int_lit _ | Bool_lit _ | Float_lit _ -> false
    | Ident n -> Option.value (Hashtbl.find_opt origins n) ~default:true
    | Binary (Add, a, b) -> depends a || depends b
    | Call ("__sla_char_str", [_]) -> false
    | Method_call (_, "len", []) -> false
    | Some_ctor v | Ok_ctor v | Err_ctor v -> depends v
    | Struct_lit (_, fields, None) | Enum_lit (_, _, fields) ->
        List.exists (fun (_, v) -> depends v) fields
    | _ -> true
  and expr (e : expr) = match e.edesc with
    | If_expr (cond, yes, no) -> expr cond; block yes; Option.iter block no
    | Match_expr (scrut, arms) -> expr scrut; List.iter (fun (a : match_arm) -> Option.iter expr a.guard; block a.body) arms
    | Binary (_, a, b) | Index (a, b) -> expr a; expr b
    | Cast (v, _) | Unary (_, v) | Some_ctor v | Ok_ctor v | Err_ctor v
    | Ref v | Ref_mut v | Deref v | Field (v, _) -> expr v
    | Call ("__sla_char_str", args) -> List.iter expr args
    | Method_call (r, "len", []) -> expr r
    | Call _ | Assoc_call _ | Method_call _ -> unsupported := true
    | Struct_lit (_, fields, None) | Enum_lit (_, _, fields) -> List.iter (fun (_, v) -> expr v) fields
    | String_lit _ | Int_lit _ | Bool_lit _ | Float_lit _ | Ident _ -> ()
    | _ -> unsupported := true
  and block (b : block) =
    List.iter (fun (s : stmt) -> match s.sdesc with
      | Let (n, _, v) | Let_const (n, _, v) ->
          expr v;
          Hashtbl.replace origins n (depends v || Option.value (Hashtbl.find_opt origins n) ~default:false)
      | Place_assign ({ edesc = Ident n; _ }, None, v) ->
          expr v;
          Hashtbl.replace origins n (depends v || Option.value (Hashtbl.find_opt origins n) ~default:true)
      | Return (Some v) -> returns := v :: !returns; expr v
      | Expr_stmt v -> expr v
      | While (_, body) | For (_, _, _, body) | Block_stmt body -> block body
      | Break | Continue | Return None -> ()
      | _ -> unsupported := true) b.stmts;
    Option.iter (fun v -> expr v) b.tail
  in
  block callee.body;
  Option.iter (fun v -> returns := v :: !returns) callee.body.tail;
  not !unsupported && !returns <> [] && not (List.exists depends !returns)

(* A borrowed aggregate output is safe if all uses are confined to fields
   that cannot carry addresses, or delegated to a similarly checked callee.
   Aliases/unknown syntax reject; no name-based builtin exemptions. *)
let output_untouched ~alias_safe ~container_projection ~string_projection ~projection_safe ~call_safe name (body : block) =
  let rec mentions (e : expr) = match e.edesc with
    | Ident n -> n = name
    | Field (b, _) | Index (b, _) | Deref b | Ref b | Ref_mut b | Borrow b -> mentions b
    | _ -> false
  in
  let rec expr (e : expr) =
    if mentions e && projection_safe e then true
    else match e.edesc with
    | Ident n -> n <> name
    | Call (n, args) | Assoc_call (n, _, args) ->
        List.mapi (fun i a -> if mentions a then
          projection_safe a || call_safe None n i a
          else expr a) args |> List.for_all Fun.id
    | Method_call (recv, ("len" | "is_empty" | "clear"), [])
        when mentions recv && string_projection recv -> true
    | Method_call (recv, ("len" | "is_empty"), [])
        when mentions recv && container_projection recv -> true
    | Method_call (recv, n, args) ->
        (if mentions recv then projection_safe recv || call_safe (Some recv) n (-1) recv
         else expr recv)
        && (List.mapi (fun i a -> if mentions a then
              projection_safe a || call_safe (Some recv) n i a
              else expr a) args |> List.for_all Fun.id)
    | Field (b, _) | Deref b | Ref b | Ref_mut b | Borrow b | Cast (b, _)
    | Unary (_, b) | Some_ctor b | Ok_ctor b | Err_ctor b | Try b -> expr b
    | Binary (_, a, b) | Index (a, b) -> expr a && expr b
    | If_expr (c, yes, no) -> expr c && block yes && Option.fold ~none:true ~some:block no
    | Match_expr (scrut, arms) -> expr scrut && List.for_all (fun (a : match_arm) ->
        Option.fold ~none:true ~some:expr a.guard && block a.body) arms
    | Struct_lit (_, fields, update) -> List.for_all (fun (_, v) -> expr v) fields
        && Option.fold ~none:true ~some:expr update
    | Enum_lit (_, _, fields) -> List.for_all (fun (_, v) -> expr v) fields
    | Array_lit vs -> List.for_all expr vs
    | Array_repeat (v, _) -> expr v
    | Closure (_, _cret, b) -> expr b
    | Unsafe_expr b -> block b
    | Int_lit _ | Float_lit _ | Bool_lit _ | String_lit _ | None_ctor -> true
    | _ -> false
  and block (b : block) =
    let rec statements = function
      | ({ sdesc = (Let (n, _, v) | Let_const (n, _, v)); _ } :: rest)
          when mentions v && string_projection v ->
          n <> name && alias_safe n { b with stmts = rest } && statements rest
      | [] -> true
      | s :: rest -> statement s && statements rest
    and statement (s : stmt) = match s.sdesc with
      | Let (n, _, v) | Let_const (n, _, v) -> n <> name && expr v
      | Place_assign (a, None, ({ edesc = Binary (Add, _, _); _ } as b))
          when string_projection a ->
          let rec copied e = match e.edesc with
            | Binary (Add, a, b) -> copied a && copied b
            | _ -> (mentions e && string_projection e) || expr e
          in copied b
      | Place_assign (a, _, b) -> expr a && expr b
      | Return v -> Option.fold ~none:true ~some:expr v
      | Expr_stmt e -> expr e
      | Block_stmt b -> block b
      | While (c, b) -> expr c && block b
      | For (n, lo, hi, b) -> n <> name && expr lo && expr hi && block b
      | For_keys (n, recv, b) -> n <> name && expr recv && block b
      | Break | Continue -> true
      | _ -> false
    in statements b.stmts && Option.fold ~none:true ~some:expr b.tail
  in
  block body

let check ~output_safe ~independent_string ~may_hold_borrow ~span ~(callee : func_decl) ~params
    ~packed_params =
  (* Synthesized stdlib helpers (prefix __sla_) are audited copy-in/copy-out
     implementations (e.g. __sla_from_utf8 copies into an owned String);
     gating them breaks every stdlib call site that repacks. User and
     unknown-prototype callees stay gated. *)
  if packed_params <> []
     && not (String.starts_with ~prefix:"__sla_" callee.fname) then begin
    let borrowed_payload (p : param) =
      match p.pty with Ref_ty t | Mut_ref_ty t -> t | t -> t
    in
    let output_can_escape =
      List.exists
        (fun (p : param) ->
           (p.pref || p.pmut || p.pborrow) && may_hold_borrow (borrowed_payload p)
            && not (output_safe p))
        params
    in
    (* Expert c532a61 proof, adapted to the mainline retain route: a
       return proved to own independent bytes needs neither rejection
       nor the retain-and-leak downgrade below. *)
    let copied_return = independent_string callee.ret_ty && copies_string_return callee in
    if callee.is_proto then begin
      Sla_error.error span
        (Printf.sprintf
           "packed slice temporary may escape call '%s' through its return or borrow output (error.BorrowEscape: parameters %s use call-scoped packed copies; their lifetime cannot be proved beyond caller cleanup; use a stable packed array/slice or consume/copy the elements inside the callee)"
           callee.fname (String.concat ", " packed_params))
    end else if (may_hold_borrow callee.ret_ty && not copied_return) || output_can_escape then begin
      (* The return/borrow output may retain views into the packed copy
         (bob gltf_text returns (&str, &[u8]) into its input). Rejecting
         breaks such programs; freeing dangles. Retain the copy instead:
         caller cleanup skips it, trading a bounded leak for soundness,
         with an explicit downgrade warning. *)
      Sla_error.warn span
        (Printf.sprintf
           "packed slice copy retained past call '%s': return or borrow output may hold views into parameters %s, so the call-scoped packed copy is leaked instead of freed (downgrade)"
           callee.fname (String.concat ", " packed_params));
      true
    end else false
  end else false
