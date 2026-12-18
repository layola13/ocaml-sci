let append path args =
 let oc=open_out_gen [Open_append;Open_creat] 0o644 path in
 output_string oc (Resp.encode (Resp.Array (Some (List.map (fun a->Resp.Bulk (Some a)) args))));
 close_out oc
let replay path =
 if not (Sys.file_exists path) then 0 else
 let ic=open_in_bin path in let s=really_input_string ic (in_channel_length ic) in close_in ic;
 let rec go pos cnt = match Resp.parse (String.sub s pos (String.length s-pos)) with
  | Some (Resp.Array (Some xs), consumed) ->
    let args=List.filter_map (function Resp.Bulk (Some a)->Some a|_->None) xs in
    ignore (Store.exec args); go (pos+consumed) (cnt+1)
  | _ -> cnt in go 0 0
