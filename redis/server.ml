let handle_client fd =
 let conn=Store.make_conn () in
 let buf=Bytes.create 65536 in
 let pending=ref "" in
 let rec loop () =
  let n=Unix.read fd buf 0 (Bytes.length buf) in
  if n>0 then begin
   pending:=!pending ^ Bytes.sub_string buf 0 n;
   let rec drain () =
    match Resp.parse !pending with
    | Some (Resp.Array (Some xs), used) ->
      pending:=String.sub !pending used (String.length !pending-used);
      let args=List.filter_map (function Resp.Bulk (Some a)->Some a|_->None) xs in
      let out=Resp.encode (Store.exec_conn conn args) ^ String.concat "" (List.map Resp.encode (Store.drain_conn conn)) in
      ignore (Unix.write fd (Bytes.of_string out) 0 (String.length out));
      drain ()
    | _ -> () in
   drain (); loop ()
  end in loop ()
let serve port =
 let sock=Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
 Unix.setsockopt sock Unix.SO_REUSEADDR true;
 Unix.bind sock (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
 Unix.listen sock 128;
 while true do let fd,_=Unix.accept sock in (match Unix.fork () with 0 -> Unix.close sock; (try handle_client fd with _ -> ()); Unix.close fd; exit 0 | _ -> Unix.close fd) done
