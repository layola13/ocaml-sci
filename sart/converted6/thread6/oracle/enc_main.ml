let () =
  let ic = open_in_bin Sys.argv.(1) in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  match Obj_encode.encode_string s with
  | Ok bytes -> output_string stdout bytes
  | Error e -> prerr_endline e; exit 1
