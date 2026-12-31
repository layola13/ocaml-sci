let () =
  let ic = open_in_bin Sys.argv.(1) in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  (match Sys.getenv_opt "RA_AREAS" with
   | Some v when v <> "" ->
       Sa_regalloc.areas :=
         List.map (fun p ->
           match String.split_on_char ':' p with
           | [o; z] -> (int_of_string o, int_of_string z)
           | _ -> (0, 0)) (String.split_on_char ',' v)
   | _ -> ());
  Sa_regalloc.ret_void := Sys.getenv_opt "RA_RET_VOID" = Some "1";
  print_string (Sa_regalloc.optimize s);
  flush stdout;
  let dump tag t =
    let ks = List.sort compare (Hashtbl.fold (fun k _ acc -> k :: acc) t []) in
    List.iter (fun k ->
      Printf.eprintf "%s %s=[%s]\n%!" tag k
        (String.concat "; " (List.map (Printf.sprintf "%S") (Hashtbl.find t k)))) ks
  in
  dump "PRO" Sa_regalloc.pro_stubs;
  dump "EPI" Sa_regalloc.epi_stubs
