(* GENERATED stub: only the Sa_regalloc member emit_builtins
   references. Env logic verbatim sa_regalloc.ml:61-64. *)
let xmm15_zero =
  match Sys.getenv_opt "SA_XMM15_ZERO" with
  | Some "1" -> true
  | _ -> false
