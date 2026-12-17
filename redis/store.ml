let tbl : (string,string) Hashtbl.t = Hashtbl.create 1024
let exec args = match List.map String.uppercase_ascii args, args with
 | "PING"::_, _ -> Resp.Simple "PONG"
 | "ECHO"::_, _::v::_ -> Resp.Bulk (Some v)
 | "SET"::_, _::k::v::_ -> Hashtbl.replace tbl k v; Resp.Simple "OK"
 | "GET"::_, _::k::_ -> Resp.Bulk (Hashtbl.find_opt tbl k)
 | "DEL"::_, _::ks -> Resp.Int (Int64.of_int (List.fold_left (fun a k -> if Hashtbl.mem tbl k then (Hashtbl.remove tbl k; a+1) else a) 0 ks))
 | "EXISTS"::_, _::ks -> Resp.Int (Int64.of_int (List.fold_left (fun a k -> if Hashtbl.mem tbl k then a+1 else a) 0 ks))
 | "INCR"::_, _::k::_ ->
   let cur = match Hashtbl.find_opt tbl k with None->0L | Some v->(try Int64.of_string v with _->0L) in
   let nv = Int64.add cur 1L in Hashtbl.replace tbl k (Int64.to_string nv); Resp.Int nv
 | cmd::_, _ -> Resp.Error ("ERR unknown command '"^String.lowercase_ascii cmd^"'")
 | [], _ -> Resp.Error "ERR empty command"
