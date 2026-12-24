(* SLA frontend entry points: source -> SA text, and source ->
   verified SA module through the existing ocaml-sci pipeline. *)

let compile_to_sa ?filename src =
  let whole () =
    let prog =
      match filename with
      | Some f when f <> "<sla>" && f <> "<test>" ->
          Sla_import.expand_source ~dir:(Filename.dirname f) src
      | _ -> Sla_parser.parse_source src
    in
    Sla_lower.lower_program prog
  in
  (* Layer 2b step 16 wiring, behind SLA_DEFCACHE (default
     off: the path above is byte-for-byte the old one and no
     cache is read or written).  Enabled, only a real file
     without [@import] goes through the persisted prev pair:
     its raw source is the expanded text a splice needs, and
     the filename is the cache key.  Imports, anonymous and
     test sources keep the whole path; any cache doubt falls
     back to [whole] inside compile_cached_or_whole. *)
  match filename with
  | Some f
    when f <> "<sla>" && f <> "<test>"
         && Sla_def_cache.enabled_of_env ()
         && not (Sla_def_cache.has_import src) ->
      fst
        (Sla_def_cache.compile_cached_or_whole ~enabled:true
           ~dir:(Sla_def_cache.cache_dir_of_env ()) ~key:f
           ~source:src ~whole)
  | _ -> whole ()

let compile_and_verify ?(filename = "<sla>") src =
  let sa = compile_to_sa ~filename src in
  let m = Compile.load_source ~filename sa in
  ignore (Compile.verify m);
  m

let run_main ?(filename = "<sla>") src =
  let m = compile_and_verify ~filename src in
  let out = Buffer.create 256 in
  let code =
    Interp.run_module m ~argv:[ filename ] ~gas_limit:None
      ~stdout:(Buffer.add_string out) ~stderr:(fun _ -> ())
  in
  (code, Buffer.contents out)
