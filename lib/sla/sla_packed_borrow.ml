(* Packed argument copies die at caller cleanup. Source owner annotations
   do not extend that lifetime; unproved pointer escapes must stay errors. *)
open Sla_ast

let may_hold_borrow ~struct_fields ~enum_fields ty =
  let rec go seen = function
    | Slice_ty _ | Ref_ty _ | Mut_ref_ty _ | Raw_ptr
    | Prim Sa_types.Ptr | Iter_ty _ | Closure_ty _ -> true
    | Struct_ty "Str" | Struct_ty "__SlaDynFn" -> true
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
      | Some ts -> List.exists (go (key :: seen)) ts
  in
  go [] ty

let check ~may_hold_borrow ~span ~(callee : func_decl) ~params
    ~packed_params =
  if packed_params <> [] then begin
    let borrowed_payload (p : param) =
      match p.pty with Ref_ty t | Mut_ref_ty t -> t | t -> t
    in
    let output_can_escape =
      List.exists
        (fun (p : param) ->
           (p.pref || p.pmut || p.pborrow) && may_hold_borrow (borrowed_payload p))
        params
    in
    if callee.is_proto || may_hold_borrow callee.ret_ty || output_can_escape then
      Sla_error.error span
        (Printf.sprintf
           "packed slice temporary may escape call '%s' through its return or borrow output (error.BorrowEscape: parameters %s use call-scoped packed copies; their lifetime cannot be proved beyond caller cleanup; use a stable packed array/slice or consume/copy the elements inside the callee)"
           callee.fname (String.concat ", " packed_params))
  end
