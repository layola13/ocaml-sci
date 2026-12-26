(** [decl_target] selects the target-conditional declaration
    variant materialized before parsing: [Native] everywhere
    except build-wasm's [Wasm32]. *)
val compile_to_sa :
  ?filename:string ->
  ?decl_target:Sla_decl_target.target ->
  string ->
  string

val compile_and_verify :
  ?filename:string -> string -> Syntax.module_

val run_main : ?filename:string -> string -> int * string
