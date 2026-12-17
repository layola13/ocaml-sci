let check name cond = if not cond then (Printf.printf "FAIL %s\n" name; exit 1)
let () =
 check "ping" (Store.exec ["PING"] = Resp.Simple "PONG");
 check "set" (Store.exec ["SET";"k";"v"] = Resp.Simple "OK");
 check "get" (Store.exec ["GET";"k"] = Resp.Bulk (Some "v"));
 check "incr" (Store.exec ["INCR";"n"] = Resp.Int 1L);
 check "incr2" (Store.exec ["INCR";"n"] = Resp.Int 2L);
 check "del" (Store.exec ["DEL";"k"] = Resp.Int 1L);
 check "parse" (Resp.parse "*2\r\n$4\r\nPING\r\n$1\r\nx\r\n" = Some (Resp.Array (Some [Resp.Bulk (Some "PING"); Resp.Bulk (Some "x")]), 21));
 check "encode" (Resp.encode (Resp.Bulk None) = "$-1\r\n");
 print_endline "redis tests OK"
