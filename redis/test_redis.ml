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
 check "hset" (Store.exec ["HSET";"h";"f";"v"] = Resp.Int 1L);
 check "hget" (Store.exec ["HGET";"h";"f"] = Resp.Bulk (Some "v"));
 check "lpush" (Store.exec ["LPUSH";"l";"a";"b"] = Resp.Int 2L);
 check "llen" (Store.exec ["LLEN";"l"] = Resp.Int 2L);
 check "sadd" (Store.exec ["SADD";"s";"x";"x"] = Resp.Int 1L);
 check "type" (Store.exec ["TYPE";"h"] = Resp.Simple "hash");
 check "zadd" (Store.exec ["ZADD";"z";"1.5";"m"] = Resp.Int 1L);
 check "zscore" (Store.exec ["ZSCORE";"z";"m"] = Resp.Bulk (Some "1.5"));
 check "decr" (Store.exec ["DECR";"n"] = Resp.Int 1L);
 check "expire" (Store.exec ["EXPIRE";"n";"100"] = Resp.Int 1L);
 check "ttl" (match Store.exec ["TTL";"n"] with Resp.Int n->n>0L&&n<=100L|_->false);
 check "persist" (Store.exec ["PERSIST";"n"] = Resp.Int 1L);
 Aof.append "/tmp/kit-redis.aof" ["SET";"ak";"av"];
 check "aof" (Aof.replay "/tmp/kit-redis.aof" >= 1);
 check "aofget" (Store.exec ["GET";"ak"] = Resp.Bulk (Some "av"));
 check "lpop" (Store.exec ["LPOP";"l"] = Resp.Bulk (Some "b"));
 check "hdel" (Store.exec ["HDEL";"h";"f"] = Resp.Int 1L);
 check "set-overwrites-hash" (Store.exec ["HSET";"hk";"f";"v"] = Resp.Int 1L && Store.exec ["SET";"hk";"sv"] = Resp.Simple "OK" && Store.exec ["TYPE";"hk"] = Resp.Simple "string" && Store.exec ["GET";"hk"] = Resp.Bulk (Some "sv"));
 check "expire-hash" (Store.exec ["HSET";"eh";"f";"v"] = Resp.Int 1L && Store.exec ["EXPIRE";"eh";"100"] = Resp.Int 1L && (match Store.exec ["TTL";"eh"] with Resp.Int n->n>0L&&n<=100L|_->false) && Store.exec ["PERSIST";"eh"] = Resp.Int 1L && Store.exec ["TTL";"eh"] = Resp.Int (-1L));
 check "ttl-missing" (Store.exec ["TTL";"no-such-key"] = Resp.Int (-2L));
 check "expire-missing" (Store.exec ["EXPIRE";"no-such-key";"100"] = Resp.Int 0L);
 check "expire-negative-deletes" (Store.exec ["SET";"nk";"v"] = Resp.Simple "OK" && Store.exec ["EXPIRE";"nk";"-1"] = Resp.Int 1L && Store.exec ["EXISTS";"nk"] = Resp.Int 0L);
 check "set-clears-ttl" (Store.exec ["SET";"tk";"v"] = Resp.Simple "OK" && Store.exec ["EXPIRE";"tk";"100"] = Resp.Int 1L && Store.exec ["SET";"tk";"v2"] = Resp.Simple "OK" && Store.exec ["TTL";"tk"] = Resp.Int (-1L));
 check "del-clears-ttl" (Store.exec ["SET";"dk";"v"] = Resp.Simple "OK" && Store.exec ["EXPIRE";"dk";"100"] = Resp.Int 1L && Store.exec ["DEL";"dk"] = Resp.Int 1L && Store.exec ["SET";"dk";"v2"] = Resp.Simple "OK" && Store.exec ["TTL";"dk"] = Resp.Int (-1L));
 check "empty-set-clears-key" (Store.exec ["SADD";"es";"x"] = Resp.Int 1L && Store.exec ["SREM";"es";"x"] = Resp.Int 1L && Store.exec ["TYPE";"es"] = Resp.Simple "none" && Store.exec ["EXISTS";"es"] = Resp.Int 0L);
 check "empty-hash-clears-key" (Store.exec ["HSET";"eha";"f";"v"] = Resp.Int 1L && Store.exec ["HDEL";"eha";"f"] = Resp.Int 1L && Store.exec ["TYPE";"eha"] = Resp.Simple "none");
 check "empty-zset-clears-key" (Store.exec ["ZADD";"ez";"1";"m"] = Resp.Int 1L && Store.exec ["ZREM";"ez";"m"] = Resp.Int 1L && Store.exec ["TYPE";"ez"] = Resp.Simple "none");
 check "empty-list-clears-key" (Store.exec ["RPUSH";"el";"x"] = Resp.Int 1L && Store.exec ["LPOP";"el"] = Resp.Bulk (Some "x") && Store.exec ["TYPE";"el"] = Resp.Simple "none" && Store.exec ["EXISTS";"el"] = Resp.Int 0L);
 print_endline "redis tests OK"
