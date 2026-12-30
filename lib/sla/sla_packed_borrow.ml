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

let check ~may_hold_borrow ~span ~(callee : func_decl) ~params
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
           (p.pref || p.pmut || p.pborrow) && may_hold_borrow (borrowed_payload p))
        params
    in
    if callee.is_proto then begin
      Sla_error.error span
        (Printf.sprintf
           "packed slice temporary may escape call '%s' through its return or borrow output (error.BorrowEscape: parameters %s use call-scoped packed copies; their lifetime cannot be proved beyond caller cleanup; use a stable packed array/slice or consume/copy the elements inside the callee)"
           callee.fname (String.concat ", " packed_params))
    end else if may_hold_borrow callee.ret_ty || output_can_escape then begin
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
