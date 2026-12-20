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
 check "lrange" (ignore (Store.exec ["RPUSH";"lr";"a";"b";"c";"d"]); Store.exec ["LRANGE";"lr";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c");Resp.Bulk (Some "d")]) && Store.exec ["LRANGE";"lr";"-2";"-1"] = Resp.Array (Some [Resp.Bulk (Some "c");Resp.Bulk (Some "d")]) && Store.exec ["LRANGE";"lr";"5";"9"] = Resp.Array (Some []) && Store.exec ["LRANGE";"lr";"2";"1"] = Resp.Array (Some []));
 check "lrange-wrongtype" (ignore (Store.exec ["SET";"lrs";"v"]); match Store.exec ["LRANGE";"lrs";"0";"-1"] with Resp.Error _->true|_->false);
 check "hgetall" (ignore (Store.exec ["HSET";"ha";"f1";"v1"]); ignore (Store.exec ["HSET";"ha";"f2";"v2"]); match Store.exec ["HGETALL";"ha"] with Resp.Array (Some xs)->List.length xs=4 && List.mem (Resp.Bulk (Some "f1")) xs && List.mem (Resp.Bulk (Some "v2")) xs|_->false);
 check "smembers" (ignore (Store.exec ["SADD";"sm";"x";"y"]); match Store.exec ["SMEMBERS";"sm"] with Resp.Array (Some xs)->List.length xs=2 && List.mem (Resp.Bulk (Some "x")) xs && List.mem (Resp.Bulk (Some "y")) xs|_->false);
 check "zrange" (ignore (Store.exec ["ZADD";"zr";"2";"b"]); ignore (Store.exec ["ZADD";"zr";"1";"a"]); ignore (Store.exec ["ZADD";"zr";"1";"aa"]); Store.exec ["ZRANGE";"zr";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "aa");Resp.Bulk (Some "b")]) && Store.exec ["ZRANGE";"zr";"0";"0";"WITHSCORES"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "1")]));
 check "range-missing" (Store.exec ["LRANGE";"nope";"0";"-1"] = Resp.Array (Some []) && Store.exec ["HGETALL";"nope"] = Resp.Array (Some []) && Store.exec ["SMEMBERS";"nope"] = Resp.Array (Some []) && Store.exec ["ZRANGE";"nope";"0";"-1"] = Resp.Array (Some []));
 check "cardinality" (ignore (Store.exec ["HSET";"ch";"f1";"v1"]); ignore (Store.exec ["HSET";"ch";"f2";"v2"]); ignore (Store.exec ["SADD";"cs";"x";"y";"x"]); ignore (Store.exec ["ZADD";"cz";"1";"a"]); ignore (Store.exec ["ZADD";"cz";"2";"b"]); Store.exec ["HLEN";"ch"] = Resp.Int 2L && Store.exec ["SCARD";"cs"] = Resp.Int 2L && Store.exec ["ZCARD";"cz"] = Resp.Int 2L && Store.exec ["HEXISTS";"ch";"f1"] = Resp.Int 1L && Store.exec ["HEXISTS";"ch";"nope"] = Resp.Int 0L);
 check "cardinality-missing" (Store.exec ["HLEN";"nope"] = Resp.Int 0L && Store.exec ["SCARD";"nope"] = Resp.Int 0L && Store.exec ["ZCARD";"nope"] = Resp.Int 0L && Store.exec ["HEXISTS";"nope";"f"] = Resp.Int 0L);
 check "cardinality-wrongtype" (ignore (Store.exec ["SET";"cstr";"v"]); (match Store.exec ["HLEN";"cstr"] with Resp.Error _->true|_->false) && (match Store.exec ["SCARD";"cstr"] with Resp.Error _->true|_->false) && (match Store.exec ["ZCARD";"cstr"] with Resp.Error _->true|_->false) && (match Store.exec ["HEXISTS";"cstr";"f"] with Resp.Error _->true|_->false));
 check "incrby" (Store.exec ["INCRBY";"ib";"10"] = Resp.Int 10L && Store.exec ["INCRBY";"ib";"-3"] = Resp.Int 7L && Store.exec ["DECRBY";"ib";"2"] = Resp.Int 5L && Store.exec ["DECRBY";"ib";"-5"] = Resp.Int 10L && Store.exec ["GET";"ib"] = Resp.Bulk (Some "10"));
 check "incrby-errors" (ignore (Store.exec ["SET";"ibs";"abc"]); ignore (Store.exec ["HSET";"ibh";"f";"v"]); (match Store.exec ["INCRBY";"ibs";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["INCRBY";"ib";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["DECRBY";"ibh";"1"] with Resp.Error _->true|_->false));
 check "incrby-overflow" (ignore (Store.exec ["SET";"ibo";"9223372036854775807"]); (match Store.exec ["INCRBY";"ibo";"1"] with Resp.Error _->true|_->false) && Store.exec ["GET";"ibo"] = Resp.Bulk (Some "9223372036854775807"));
 check "lindex" (ignore (Store.exec ["RPUSH";"li";"a";"b";"c"]); Store.exec ["LINDEX";"li";"0"] = Resp.Bulk (Some "a") && Store.exec ["LINDEX";"li";"-1"] = Resp.Bulk (Some "c") && Store.exec ["LINDEX";"li";"9"] = Resp.Bulk None && Store.exec ["LINDEX";"nope";"0"] = Resp.Bulk None);
 check "hkeys-hvals" (ignore (Store.exec ["HSET";"hkv";"f1";"v1"]); ignore (Store.exec ["HSET";"hkv";"f2";"v2"]); (match Store.exec ["HKEYS";"hkv"] with Resp.Array (Some xs)->List.length xs=2 && List.mem (Resp.Bulk (Some "f1")) xs|_->false) && (match Store.exec ["HVALS";"hkv"] with Resp.Array (Some xs)->List.length xs=2 && List.mem (Resp.Bulk (Some "v2")) xs|_->false) && Store.exec ["HKEYS";"nope"] = Resp.Array (Some []));
 check "hmget" (Store.exec ["HMGET";"hkv";"f1";"nope";"f2"] = Resp.Array (Some [Resp.Bulk (Some "v1");Resp.Bulk None;Resp.Bulk (Some "v2")]) && Store.exec ["HMGET";"nope";"f"] = Resp.Array (Some [Resp.Bulk None]));
 check "index-wrongtype" (ignore (Store.exec ["SET";"iwstr";"v"]); (match Store.exec ["LINDEX";"iwstr";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["HKEYS";"iwstr"] with Resp.Error _->true|_->false) && (match Store.exec ["HMGET";"iwstr";"f"] with Resp.Error _->true|_->false));
 check "pushx" (Store.exec ["LPUSHX";"nope";"a"] = Resp.Int 0L && Store.exec ["RPUSHX";"nope";"a"] = Resp.Int 0L && Store.exec ["TYPE";"nope"] = Resp.Simple "none" && ignore (Store.exec ["RPUSH";"px";"b"]) = () && Store.exec ["LPUSHX";"px";"a"] = Resp.Int 2L && Store.exec ["RPUSHX";"px";"c";"d"] = Resp.Int 4L && Store.exec ["LRANGE";"px";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c");Resp.Bulk (Some "d")]));
 check "lset" (Store.exec ["LSET";"px";"1";"B"] = Resp.Simple "OK" && Store.exec ["LSET";"px";"-1";"D"] = Resp.Simple "OK" && Store.exec ["LINDEX";"px";"1"] = Resp.Bulk (Some "B") && Store.exec ["LINDEX";"px";"-1"] = Resp.Bulk (Some "D") && (match Store.exec ["LSET";"px";"9";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["LSET";"nope";"0";"x"] with Resp.Error _->true|_->false));
 check "ltrim" (Store.exec ["LTRIM";"px";"1";"-2"] = Resp.Simple "OK" && Store.exec ["LRANGE";"px";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "B");Resp.Bulk (Some "c")]) && Store.exec ["LTRIM";"px";"5";"9"] = Resp.Simple "OK" && Store.exec ["TYPE";"px"] = Resp.Simple "none" && Store.exec ["LTRIM";"nope";"0";"-1"] = Resp.Simple "OK");
 check "list-mutate-wrongtype" (ignore (Store.exec ["SET";"lmstr";"v"]); (match Store.exec ["LPUSHX";"lmstr";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["RPUSHX";"lmstr";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["LSET";"lmstr";"0";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["LTRIM";"lmstr";"0";"-1"] with Resp.Error _->true|_->false));
 check "setnx" (Store.exec ["SETNX";"nxk";"v1"] = Resp.Int 1L && Store.exec ["SETNX";"nxk";"v2"] = Resp.Int 0L && Store.exec ["GET";"nxk"] = Resp.Bulk (Some "v1") && ignore (Store.exec ["HSET";"nxh";"f";"v"]) = () && Store.exec ["SETNX";"nxh";"v"] = Resp.Int 0L);
 check "getdel" (Store.exec ["GETDEL";"nxk"] = Resp.Bulk (Some "v1") && Store.exec ["TYPE";"nxk"] = Resp.Simple "none" && Store.exec ["GETDEL";"nxk"] = Resp.Bulk None);
 check "hsetnx" (Store.exec ["HSETNX";"hnx";"f";"v1"] = Resp.Int 1L && Store.exec ["HSETNX";"hnx";"f";"v2"] = Resp.Int 0L && Store.exec ["HGET";"hnx";"f"] = Resp.Bulk (Some "v1") && Store.exec ["HSETNX";"hnx";"g";"v"] = Resp.Int 1L);
 check "nx-wrongtype" (ignore (Store.exec ["SET";"nxstr";"v"]); (match Store.exec ["GETDEL";"nxh"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"nxh"] = Resp.Simple "hash" && (match Store.exec ["HSETNX";"nxstr";"f";"v"] with Resp.Error _->true|_->false));
 check "hincrby" (Store.exec ["HINCRBY";"hib";"f";"10"] = Resp.Int 10L && Store.exec ["HINCRBY";"hib";"f";"-3"] = Resp.Int 7L && Store.exec ["HGET";"hib";"f"] = Resp.Bulk (Some "7"));
 check "zincrby" (Store.exec ["ZINCRBY";"zib";"1.5";"m"] = Resp.Bulk (Some "1.5") && Store.exec ["ZINCRBY";"zib";"2";"m"] = Resp.Bulk (Some "3.5") && Store.exec ["ZSCORE";"zib";"m"] = Resp.Bulk (Some "3.5"));
 check "incrbyfloat" (Store.exec ["INCRBYFLOAT";"ibf";"1.5"] = Resp.Bulk (Some "1.5") && Store.exec ["INCRBYFLOAT";"ibf";"-0.5"] = Resp.Bulk (Some "1") && Store.exec ["GET";"ibf"] = Resp.Bulk (Some "1"));
 check "incr-float-wrongtype" (ignore (Store.exec ["SET";"ifstr";"abc"]); ignore (Store.exec ["HSET";"ifh";"f";"abc"]); (match Store.exec ["HINCRBY";"ifstr";"f";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["HINCRBY";"ifh";"f";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["ZINCRBY";"ifstr";"1";"m"] with Resp.Error _->true|_->false) && (match Store.exec ["INCRBYFLOAT";"ifh";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["INCRBYFLOAT";"ifstr";"1"] with Resp.Error _->true|_->false));
 check "sunion" (ignore (Store.exec ["SADD";"su1";"a";"b"]); ignore (Store.exec ["SADD";"su2";"b";"c"]); (match Store.exec ["SUNION";"su1";"su2";"nope"] with Resp.Array (Some xs)->List.length xs=3 && List.mem (Resp.Bulk (Some "a")) xs && List.mem (Resp.Bulk (Some "c")) xs|_->false) && Store.exec ["SUNION";"nope"] = Resp.Array (Some []));
 check "sinter" ((match Store.exec ["SINTER";"su1";"su2"] with Resp.Array (Some xs)->xs=[Resp.Bulk (Some "b")]|_->false) && Store.exec ["SINTER";"su1";"nope"] = Resp.Array (Some []) && Store.exec ["SINTER";"nope";"su1"] = Resp.Array (Some []));
 check "sdiff" ((match Store.exec ["SDIFF";"su1";"su2"] with Resp.Array (Some xs)->xs=[Resp.Bulk (Some "a")]|_->false) && (match Store.exec ["SDIFF";"su2";"su1"] with Resp.Array (Some xs)->xs=[Resp.Bulk (Some "c")]|_->false) && Store.exec ["SDIFF";"nope";"su1"] = Resp.Array (Some []));
 check "set-algebra-wrongtype" (ignore (Store.exec ["SET";"sastr";"v"]); (match Store.exec ["SUNION";"su1";"sastr"] with Resp.Error _->true|_->false) && (match Store.exec ["SINTER";"sastr";"su1"] with Resp.Error _->true|_->false) && (match Store.exec ["SDIFF";"su1";"sastr"] with Resp.Error _->true|_->false));
 check "getset" (Store.exec ["GETSET";"gsk";"v1"] = Resp.Bulk None && Store.exec ["GETSET";"gsk";"v2"] = Resp.Bulk (Some "v1") && Store.exec ["GET";"gsk"] = Resp.Bulk (Some "v2"));
 check "getrange" (ignore (Store.exec ["SET";"grk";"Hello World"]); Store.exec ["GETRANGE";"grk";"0";"4"] = Resp.Bulk (Some "Hello") && Store.exec ["GETRANGE";"grk";"-5";"-1"] = Resp.Bulk (Some "World") && Store.exec ["GETRANGE";"grk";"5";"3"] = Resp.Bulk (Some "") && Store.exec ["GETRANGE";"nope";"0";"-1"] = Resp.Bulk (Some ""));
 check "setrange" (Store.exec ["SETRANGE";"grk";"6";"Redis"] = Resp.Int 11L && Store.exec ["GET";"grk"] = Resp.Bulk (Some "Hello Redis") && Store.exec ["SETRANGE";"srk";"3";"x"] = Resp.Int 4L && Store.exec ["GET";"srk"] = Resp.Bulk (Some "\000\000\000x"));
 check "range-wrongtype" (ignore (Store.exec ["HSET";"srh";"f";"v"]); (match Store.exec ["GETSET";"srh";"v"] with Resp.Error _->true|_->false) && (match Store.exec ["GETRANGE";"srh";"0";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["SETRANGE";"srh";"0";"v"] with Resp.Error _->true|_->false) && (match Store.exec ["SETRANGE";"grk";"-1";"v"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"srh"] = Resp.Simple "hash");
 check "zrank" (ignore (Store.exec ["ZADD";"zrk";"2";"b"]); ignore (Store.exec ["ZADD";"zrk";"1";"a"]); ignore (Store.exec ["ZADD";"zrk";"1";"aa"]); Store.exec ["ZRANK";"zrk";"a"] = Resp.Int 0L && Store.exec ["ZRANK";"zrk";"aa"] = Resp.Int 1L && Store.exec ["ZRANK";"zrk";"b"] = Resp.Int 2L && Store.exec ["ZREVRANK";"zrk";"a"] = Resp.Int 2L && Store.exec ["ZREVRANK";"zrk";"b"] = Resp.Int 0L && Store.exec ["ZRANK";"zrk";"nope"] = Resp.Bulk None && Store.exec ["ZRANK";"nope";"a"] = Resp.Bulk None);
 check "zcount" (Store.exec ["ZCOUNT";"zrk";"-inf";"+inf"] = Resp.Int 3L && Store.exec ["ZCOUNT";"zrk";"1";"1"] = Resp.Int 2L && Store.exec ["ZCOUNT";"zrk";"(1";"2"] = Resp.Int 1L && Store.exec ["ZCOUNT";"zrk";"1";"(2"] = Resp.Int 2L && Store.exec ["ZCOUNT";"zrk";"5";"9"] = Resp.Int 0L && Store.exec ["ZCOUNT";"nope";"-inf";"+inf"] = Resp.Int 0L);
 check "zrank-wrongtype" (ignore (Store.exec ["SET";"zrstr";"v"]); (match Store.exec ["ZRANK";"zrstr";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["ZREVRANK";"zrstr";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["ZCOUNT";"zrstr";"-inf";"+inf"] with Resp.Error _->true|_->false) && (match Store.exec ["ZCOUNT";"zrk";"x";"2"] with Resp.Error _->true|_->false));
 check "pexpire-pttl" (ignore (Store.exec ["SET";"pk";"v"]); Store.exec ["PEXPIRE";"pk";"100000"] = Resp.Int 1L && (match Store.exec ["PTTL";"pk"] with Resp.Int n->n>0L&&n<=100000L|_->false) && Store.exec ["PEXPIRE";"nope";"1000"] = Resp.Int 0L && Store.exec ["PTTL";"nope"] = Resp.Int (-2L));
 check "expireat-past-deletes" (ignore (Store.exec ["SET";"eak";"v"]); Store.exec ["EXPIREAT";"eak";"1"] = Resp.Int 1L && Store.exec ["EXISTS";"eak"] = Resp.Int 0L && Store.exec ["EXPIREAT";"nope";"9999999999"] = Resp.Int 0L);
 check "pexpireat-expiretime" (ignore (Store.exec ["SET";"pak";"v"]); let future_ms = Int64.to_string (Int64.add (Int64.of_float (Unix.gettimeofday() *. 1000.)) 100000L) in Store.exec ["PEXPIREAT";"pak";future_ms] = Resp.Int 1L && (match Store.exec ["PEXPIRETIME";"pak"] with Resp.Int n->Int64.to_string n = future_ms || Int64.abs (Int64.sub n (Int64.of_string future_ms)) < 2L|_->false) && (match Store.exec ["EXPIRETIME";"pak"] with Resp.Int n->n>0L|_->false) && Store.exec ["PERSIST";"pak"] = Resp.Int 1L && Store.exec ["PTTL";"pak"] = Resp.Int (-1L) && Store.exec ["EXPIRETIME";"pak"] = Resp.Int (-1L) && Store.exec ["PEXPIRETIME";"nope"] = Resp.Int (-2L));
 check "pexpire-errors" ((match Store.exec ["PEXPIRE";"pk";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["EXPIREAT";"pk";"x"] with Resp.Error _->true|_->false) && ignore (Store.exec ["SET";"pnk";"v"]) = () && Store.exec ["PEXPIRE";"pnk";"-1"] = Resp.Int 1L && Store.exec ["EXISTS";"pnk"] = Resp.Int 0L);
 check "zrevrange" (ignore (Store.exec ["ZADD";"zrr";"2";"b"]); ignore (Store.exec ["ZADD";"zrr";"1";"a"]); ignore (Store.exec ["ZADD";"zrr";"1";"aa"]); Store.exec ["ZREVRANGE";"zrr";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "aa");Resp.Bulk (Some "a")]) && Store.exec ["ZREVRANGE";"zrr";"0";"0";"WITHSCORES"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "2")]) && Store.exec ["ZREVRANGE";"zrr";"-2";"-1"] = Resp.Array (Some [Resp.Bulk (Some "aa");Resp.Bulk (Some "a")]) && Store.exec ["ZREVRANGE";"nope";"0";"-1"] = Resp.Array (Some []));
 check "zrangebyscore" (Store.exec ["ZRANGEBYSCORE";"zrr";"-inf";"+inf"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "aa");Resp.Bulk (Some "b")]) && Store.exec ["ZRANGEBYSCORE";"zrr";"(1";"2"] = Resp.Array (Some [Resp.Bulk (Some "b")]) && Store.exec ["ZRANGEBYSCORE";"zrr";"1";"(2";"WITHSCORES"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "1");Resp.Bulk (Some "aa");Resp.Bulk (Some "1")]) && Store.exec ["ZRANGEBYSCORE";"zrr";"-inf";"+inf";"LIMIT";"1";"1"] = Resp.Array (Some [Resp.Bulk (Some "aa")]) && Store.exec ["ZRANGEBYSCORE";"zrr";"5";"9"] = Resp.Array (Some []) && Store.exec ["ZRANGEBYSCORE";"nope";"-inf";"+inf"] = Resp.Array (Some []));
 check "zrevrangebyscore" (Store.exec ["ZREVRANGEBYSCORE";"zrr";"+inf";"-inf"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "aa");Resp.Bulk (Some "a")]) && Store.exec ["ZREVRANGEBYSCORE";"zrr";"(2";"1"] = Resp.Array (Some [Resp.Bulk (Some "aa");Resp.Bulk (Some "a")]) && Store.exec ["ZREVRANGEBYSCORE";"zrr";"+inf";"-inf";"LIMIT";"0";"2"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "aa")]));
 check "zrangebyscore-errors" (ignore (Store.exec ["SET";"zrbsstr";"v"]); (match Store.exec ["ZREVRANGE";"zrbsstr";"0";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANGEBYSCORE";"zrbsstr";"-inf";"+inf"] with Resp.Error _->true|_->false) && (match Store.exec ["ZREVRANGEBYSCORE";"zrbsstr";"+inf";"-inf"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANGEBYSCORE";"zrr";"x";"2"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANGEBYSCORE";"zrr";"-inf";"+inf";"BOGUS"] with Resp.Error _->true|_->false));
 check "time" (match Store.exec ["TIME"] with Resp.Array (Some [Resp.Bulk (Some s); Resp.Bulk (Some u)]) -> (try let s=Int64.of_string s and u=Int64.of_string u in Int64.abs (Int64.sub s (Int64.of_float (Unix.gettimeofday()))) <= 2L && u>=0L && u<1000000L with _->false) | _->false);
 check "flushdb-randomkey" (Store.exec ["FLUSHDB"] = Resp.Simple "OK" && Store.exec ["DBSIZE"] = Resp.Int 0L && Store.exec ["RANDOMKEY"] = Resp.Bulk None && Store.exec ["SET";"only";"v"] = Resp.Simple "OK" && Store.exec ["RANDOMKEY"] = Resp.Bulk (Some "only") && Store.exec ["EXPIRE";"only";"100"] = Resp.Int 1L && Store.exec ["FLUSHALL";"ASYNC"] = Resp.Simple "OK" && Store.exec ["DBSIZE"] = Resp.Int 0L && Store.exec ["SET";"only";"v2"] = Resp.Simple "OK" && Store.exec ["TTL";"only"] = Resp.Int (-1L) && (match Store.exec ["FLUSHDB";"BOGUS"] with Resp.Error _->true|_->false) && Store.exec ["GET";"only"] = Resp.Bulk (Some "v2"));
 check "sunionstore" (ignore (Store.exec ["SADD";"us1";"a";"b"]); ignore (Store.exec ["SADD";"us2";"b";"c"]); ignore (Store.exec ["SET";"usd";"old"]); Store.exec ["EXPIRE";"usd";"100"] = Resp.Int 1L && Store.exec ["SUNIONSTORE";"usd";"us1";"us2";"nope"] = Resp.Int 3L && Store.exec ["TYPE";"usd"] = Resp.Simple "set" && Store.exec ["TTL";"usd"] = Resp.Int (-1L) && (match Store.exec ["SMEMBERS";"usd"] with Resp.Array (Some xs)->List.length xs=3 && List.mem (Resp.Bulk (Some "a")) xs && List.mem (Resp.Bulk (Some "c")) xs|_->false));
 check "sinterstore-sdiffstore" (Store.exec ["SINTERSTORE";"isd";"us1";"us2"] = Resp.Int 1L && Store.exec ["SMEMBERS";"isd"] = Resp.Array (Some [Resp.Bulk (Some "b")]) && Store.exec ["SDIFFSTORE";"dsd";"us1";"us2"] = Resp.Int 1L && Store.exec ["SMEMBERS";"dsd"] = Resp.Array (Some [Resp.Bulk (Some "a")]) && Store.exec ["SDIFFSTORE";"dsd";"us2";"us1"] = Resp.Int 1L && Store.exec ["SMEMBERS";"dsd"] = Resp.Array (Some [Resp.Bulk (Some "c")]));
 check "setstore-empty-deletes-dest" (Store.exec ["SINTERSTORE";"isd";"us1";"nope"] = Resp.Int 0L && Store.exec ["TYPE";"isd"] = Resp.Simple "none" && Store.exec ["SUNIONSTORE";"usd";"nope"] = Resp.Int 0L && Store.exec ["TYPE";"usd"] = Resp.Simple "none");
 check "setstore-dest-is-source" (Store.exec ["SUNIONSTORE";"us1";"us1";"us2"] = Resp.Int 3L && Store.exec ["SCARD";"us1"] = Resp.Int 3L && Store.exec ["SDIFFSTORE";"us1";"us1";"us2"] = Resp.Int 1L && Store.exec ["SMEMBERS";"us1"] = Resp.Array (Some [Resp.Bulk (Some "a")]));
 check "setstore-wrongtype" (ignore (Store.exec ["SET";"ssstr";"v"]); ignore (Store.exec ["SADD";"ssd";"x"]); (match Store.exec ["SUNIONSTORE";"ssd";"us2";"ssstr"] with Resp.Error _->true|_->false) && Store.exec ["SMEMBERS";"ssd"] = Resp.Array (Some [Resp.Bulk (Some "x")]) && (match Store.exec ["SINTERSTORE";"ssd";"ssstr"] with Resp.Error _->true|_->false) && (match Store.exec ["SDIFFSTORE";"ssd"] with Resp.Error _->true|_->false));
 check "smismember" (ignore (Store.exec ["SADD";"mms";"a";"b"]); Store.exec ["SMISMEMBER";"mms";"a";"x";"b";"a"] = Resp.Array (Some [Resp.Int 1L; Resp.Int 0L; Resp.Int 1L; Resp.Int 1L]) && Store.exec ["SMISMEMBER";"mmnope";"a";"b"] = Resp.Array (Some [Resp.Int 0L; Resp.Int 0L]) && (match Store.exec ["SMISMEMBER";"mms"] with Resp.Error _->true|_->false));
 check "smismember-wrongtype" (ignore (Store.exec ["SET";"mmstr";"v"]); (match Store.exec ["SMISMEMBER";"mmstr";"a"] with Resp.Error _->true|_->false));
 check "sintercard" (ignore (Store.exec ["SADD";"ic1";"a";"b";"c"]); ignore (Store.exec ["SADD";"ic2";"b";"c";"d"]); Store.exec ["SINTERCARD";"2";"ic1";"ic2"] = Resp.Int 2L && Store.exec ["SINTERCARD";"1";"ic1"] = Resp.Int 3L && Store.exec ["SINTERCARD";"2";"ic1";"icnope"] = Resp.Int 0L);
 check "sintercard-limit" (Store.exec ["SINTERCARD";"2";"ic1";"ic2";"LIMIT";"1"] = Resp.Int 1L && Store.exec ["SINTERCARD";"2";"ic1";"ic2";"limit";"0"] = Resp.Int 2L && Store.exec ["SINTERCARD";"2";"ic1";"ic2";"LIMIT";"99"] = Resp.Int 2L && (match Store.exec ["SINTERCARD";"2";"ic1";"ic2";"LIMIT";"-1"] with Resp.Error _->true|_->false));
 check "sintercard-errors" ((match Store.exec ["SINTERCARD";"0";"ic1"] with Resp.Error _->true|_->false) && (match Store.exec ["SINTERCARD";"x";"ic1"] with Resp.Error _->true|_->false) && (match Store.exec ["SINTERCARD";"3";"ic1";"ic2"] with Resp.Error _->true|_->false) && (match Store.exec ["SINTERCARD";"2";"ic1";"mmstr"] with Resp.Error _->true|_->false) && (match Store.exec ["SINTERCARD";"2";"ic1";"ic2";"BOGUS";"1"] with Resp.Error _->true|_->false));
 check "srandmember" (ignore (Store.exec ["SADD";"rms";"only"]); Store.exec ["SRANDMEMBER";"rms"] = Resp.Bulk (Some "only") && Store.exec ["SRANDMEMBER";"rms";"5"] = Resp.Array (Some [Resp.Bulk (Some "only")]) && Store.exec ["SRANDMEMBER";"rms";"-3"] = Resp.Array (Some [Resp.Bulk (Some "only");Resp.Bulk (Some "only");Resp.Bulk (Some "only")]) && Store.exec ["SRANDMEMBER";"rms";"0"] = Resp.Array (Some []) && Store.exec ["SCARD";"rms"] = Resp.Int 1L && Store.exec ["SRANDMEMBER";"rmnope"] = Resp.Bulk None && Store.exec ["SRANDMEMBER";"rmnope";"2"] = Resp.Array (Some []) && Store.exec ["SRANDMEMBER";"rmnope";"-2"] = Resp.Array (Some []));
 check "srandmember-distinct" (ignore (Store.exec ["SADD";"rmd";"a";"b";"c"]); (match Store.exec ["SRANDMEMBER";"rmd";"2"] with Resp.Array (Some xs)->List.length xs=2 && (match xs with [x;y]->x<>y|_->false)|_->false) && (match Store.exec ["SRANDMEMBER";"rmd";"99"] with Resp.Array (Some xs)->List.length xs=3|_->false));
 check "spop" (ignore (Store.exec ["SADD";"pps";"only"]); Store.exec ["SPOP";"pps"] = Resp.Bulk (Some "only") && Store.exec ["TYPE";"pps"] = Resp.Simple "none" && Store.exec ["SPOP";"pps"] = Resp.Bulk None && Store.exec ["SPOP";"pps";"2"] = Resp.Array (Some []));
 check "spop-count" (ignore (Store.exec ["SADD";"ppc";"a";"b";"c"]); (match Store.exec ["SPOP";"ppc";"2"] with Resp.Array (Some xs)->List.length xs=2|_->false) && Store.exec ["SCARD";"ppc"] = Resp.Int 1L && (match Store.exec ["SPOP";"ppc";"99"] with Resp.Array (Some xs)->List.length xs=1|_->false) && Store.exec ["TYPE";"ppc"] = Resp.Simple "none" && ignore (Store.exec ["SADD";"ppz";"x"]) = () && Store.exec ["SPOP";"ppz";"0"] = Resp.Array (Some []) && Store.exec ["SCARD";"ppz"] = Resp.Int 1L);
 check "spop-srandmember-errors" (ignore (Store.exec ["SET";"rmstr";"v"]); (match Store.exec ["SRANDMEMBER";"rmstr"] with Resp.Error _->true|_->false) && (match Store.exec ["SRANDMEMBER";"rmstr";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["SPOP";"rmstr"] with Resp.Error _->true|_->false) && (match Store.exec ["SPOP";"rmstr";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["SPOP";"ppz";"-1"] with Resp.Error _->true|_->false) && Store.exec ["SCARD";"ppz"] = Resp.Int 1L && (match Store.exec ["SRANDMEMBER";"ppz";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["SPOP";"ppz";"x"] with Resp.Error _->true|_->false));
 check "linsert" (ignore (Store.exec ["RPUSH";"lis";"a";"c"]); Store.exec ["LINSERT";"lis";"BEFORE";"c";"b"] = Resp.Int 3L && Store.exec ["LINSERT";"lis";"after";"c";"d"] = Resp.Int 4L && Store.exec ["LINSERT";"lis";"BEFORE";"a";"z"] = Resp.Int 5L && Store.exec ["LRANGE";"lis";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "z");Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c");Resp.Bulk (Some "d")]) && Store.exec ["LINSERT";"lis";"BEFORE";"nope";"x"] = Resp.Int (-1L) && Store.exec ["LINSERT";"lisnope";"BEFORE";"a";"x"] = Resp.Int 0L && Store.exec ["TYPE";"lisnope"] = Resp.Simple "none");
 check "linsert-errors" (ignore (Store.exec ["SET";"listr";"v"]); (match Store.exec ["LINSERT";"listr";"BEFORE";"a";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["LINSERT";"lis";"MIDDLE";"a";"x"] with Resp.Error _->true|_->false) && Store.exec ["LLEN";"lis"] = Resp.Int 5L);
 check "lpos" (ignore (Store.exec ["RPUSH";"lps";"a";"b";"a";"c";"a"]); Store.exec ["LPOS";"lps";"a"] = Resp.Int 0L && Store.exec ["LPOS";"lps";"b"] = Resp.Int 1L && Store.exec ["LPOS";"lps";"nope"] = Resp.Bulk None && Store.exec ["LPOS";"lpsnope";"a"] = Resp.Bulk None && Store.exec ["LPOS";"lpsnope";"a";"COUNT";"0"] = Resp.Array (Some []));
 check "lpos-opts" (Store.exec ["LPOS";"lps";"a";"RANK";"2"] = Resp.Int 2L && Store.exec ["LPOS";"lps";"a";"RANK";"-1"] = Resp.Int 4L && Store.exec ["LPOS";"lps";"a";"RANK";"-2"] = Resp.Int 2L && Store.exec ["LPOS";"lps";"a";"RANK";"9"] = Resp.Bulk None && Store.exec ["LPOS";"lps";"a";"COUNT";"0"] = Resp.Array (Some [Resp.Int 0L;Resp.Int 2L;Resp.Int 4L]) && Store.exec ["LPOS";"lps";"a";"COUNT";"2"] = Resp.Array (Some [Resp.Int 0L;Resp.Int 2L]) && Store.exec ["LPOS";"lps";"a";"RANK";"-1";"COUNT";"2"] = Resp.Array (Some [Resp.Int 4L;Resp.Int 2L]) && Store.exec ["LPOS";"lps";"a";"MAXLEN";"2"] = Resp.Int 0L && Store.exec ["LPOS";"lps";"a";"RANK";"2";"MAXLEN";"2"] = Resp.Bulk None && Store.exec ["LPOS";"lps";"a";"COUNT";"0";"MAXLEN";"3"] = Resp.Array (Some [Resp.Int 0L;Resp.Int 2L]));
 check "lpos-errors" ((match Store.exec ["LPOS";"listr";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["LPOS";"lps";"a";"RANK";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["LPOS";"lps";"a";"COUNT";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["LPOS";"lps";"a";"MAXLEN";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["LPOS";"lps";"a";"BOGUS";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["LPOS";"lps";"a";"RANK";"x"] with Resp.Error _->true|_->false));
 check "hincrbyfloat" (Store.exec ["HINCRBYFLOAT";"hibf";"f";"1.5"] = Resp.Bulk (Some "1.5") && Store.exec ["HINCRBYFLOAT";"hibf";"f";"-0.5"] = Resp.Bulk (Some "1") && Store.exec ["HGET";"hibf";"f"] = Resp.Bulk (Some "1") && Store.exec ["HINCRBYFLOAT";"hibf";"g";"2"] = Resp.Bulk (Some "2"));
 check "hincrbyfloat-errors" (ignore (Store.exec ["SET";"hibfstr";"v"]); ignore (Store.exec ["HSET";"hibfh";"f";"abc"]); (match Store.exec ["HINCRBYFLOAT";"hibfstr";"f";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["HINCRBYFLOAT";"hibfh";"f";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["HINCRBYFLOAT";"hibf";"f";"x"] with Resp.Error _->true|_->false) && Store.exec ["HGET";"hibf";"f"] = Resp.Bulk (Some "1"));
 check "zmscore" (ignore (Store.exec ["ZADD";"zms";"1.5";"a"]); ignore (Store.exec ["ZADD";"zms";"2";"b"]); Store.exec ["ZMSCORE";"zms";"a";"nope";"b"] = Resp.Array (Some [Resp.Bulk (Some "1.5");Resp.Bulk None;Resp.Bulk (Some "2")]) && Store.exec ["ZMSCORE";"zmsnope";"a";"b"] = Resp.Array (Some [Resp.Bulk None;Resp.Bulk None]) && (match Store.exec ["ZMSCORE";"zms"] with Resp.Error _->true|_->false));
 check "zmscore-wrongtype" ((match Store.exec ["ZMSCORE";"hibfstr";"a"] with Resp.Error _->true|_->false));
 check "zpopmin" (ignore (Store.exec ["ZADD";"zpm";"2";"b"]); ignore (Store.exec ["ZADD";"zpm";"1";"a"]); ignore (Store.exec ["ZADD";"zpm";"1";"aa"]); ignore (Store.exec ["ZADD";"zpm";"3";"c"]); Store.exec ["ZPOPMIN";"zpm"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "1")]) && Store.exec ["ZPOPMIN";"zpm";"2"] = Resp.Array (Some [Resp.Bulk (Some "aa");Resp.Bulk (Some "1");Resp.Bulk (Some "b");Resp.Bulk (Some "2")]) && Store.exec ["ZCARD";"zpm"] = Resp.Int 1L && Store.exec ["ZPOPMIN";"zpm";"0"] = Resp.Array (Some []) && Store.exec ["ZCARD";"zpm"] = Resp.Int 1L);
 check "zpopmax" (Store.exec ["ZPOPMAX";"zpm"] = Resp.Array (Some [Resp.Bulk (Some "c");Resp.Bulk (Some "3")]) && Store.exec ["TYPE";"zpm"] = Resp.Simple "none" && Store.exec ["ZPOPMAX";"zpm"] = Resp.Array (Some []) && Store.exec ["ZPOPMIN";"zpmnope";"2"] = Resp.Array (Some []));
 check "zpopmax-count-ties" (ignore (Store.exec ["ZADD";"zpx";"2";"b"]); ignore (Store.exec ["ZADD";"zpx";"2";"bb"]); ignore (Store.exec ["ZADD";"zpx";"1";"a"]); Store.exec ["ZPOPMAX";"zpx";"99"] = Resp.Array (Some [Resp.Bulk (Some "bb");Resp.Bulk (Some "2");Resp.Bulk (Some "b");Resp.Bulk (Some "2");Resp.Bulk (Some "a");Resp.Bulk (Some "1")]) && Store.exec ["TYPE";"zpx"] = Resp.Simple "none");
 check "zpop-errors" (ignore (Store.exec ["SET";"zpstr";"v"]); ignore (Store.exec ["ZADD";"zpe";"1";"a"]); (match Store.exec ["ZPOPMIN";"zpstr"] with Resp.Error _->true|_->false) && (match Store.exec ["ZPOPMAX";"zpstr";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["ZPOPMIN";"zpe";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["ZPOPMAX";"zpe";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["ZPOPMIN";"zpe";"1";"extra"] with Resp.Error _->true|_->false) && Store.exec ["ZCARD";"zpe"] = Resp.Int 1L);
 check "zrandmember" (ignore (Store.exec ["ZADD";"zrm";"1.5";"only"]); Store.exec ["ZRANDMEMBER";"zrm"] = Resp.Bulk (Some "only") && Store.exec ["ZRANDMEMBER";"zrm";"5"] = Resp.Array (Some [Resp.Bulk (Some "only")]) && Store.exec ["ZRANDMEMBER";"zrm";"-3"] = Resp.Array (Some [Resp.Bulk (Some "only");Resp.Bulk (Some "only");Resp.Bulk (Some "only")]) && Store.exec ["ZRANDMEMBER";"zrm";"0"] = Resp.Array (Some []) && Store.exec ["ZRANDMEMBER";"zrm";"1";"WITHSCORES"] = Resp.Array (Some [Resp.Bulk (Some "only");Resp.Bulk (Some "1.5")]) && Store.exec ["ZRANDMEMBER";"zrm";"-2";"withscores"] = Resp.Array (Some [Resp.Bulk (Some "only");Resp.Bulk (Some "1.5");Resp.Bulk (Some "only");Resp.Bulk (Some "1.5")]) && Store.exec ["ZCARD";"zrm"] = Resp.Int 1L && Store.exec ["ZRANDMEMBER";"zrmnope"] = Resp.Bulk None && Store.exec ["ZRANDMEMBER";"zrmnope";"2"] = Resp.Array (Some []));
 check "zrandmember-distinct" (ignore (Store.exec ["ZADD";"zrmd";"1";"a"]); ignore (Store.exec ["ZADD";"zrmd";"2";"b"]); ignore (Store.exec ["ZADD";"zrmd";"3";"c"]); (match Store.exec ["ZRANDMEMBER";"zrmd";"2"] with Resp.Array (Some xs)->List.length xs=2 && (match xs with [x;y]->x<>y|_->false)|_->false) && (match Store.exec ["ZRANDMEMBER";"zrmd";"99";"WITHSCORES"] with Resp.Array (Some xs)->List.length xs=6|_->false));
 check "zrandmember-errors" (ignore (Store.exec ["SET";"zrmstr";"v"]); (match Store.exec ["ZRANDMEMBER";"zrmstr"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANDMEMBER";"zrmstr";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANDMEMBER";"zrm";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANDMEMBER";"zrm";"1";"BOGUS"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANDMEMBER";"zrm";"1";"WITHSCORES";"extra"] with Resp.Error _->true|_->false));
 check "zlexcount" (ignore (Store.exec ["ZADD";"zlx";"0";"a"]); ignore (Store.exec ["ZADD";"zlx";"0";"b"]); ignore (Store.exec ["ZADD";"zlx";"0";"c"]); ignore (Store.exec ["ZADD";"zlx";"0";"d"]); Store.exec ["ZLEXCOUNT";"zlx";"-";"+"] = Resp.Int 4L && Store.exec ["ZLEXCOUNT";"zlx";"[b";"[c"] = Resp.Int 2L && Store.exec ["ZLEXCOUNT";"zlx";"(b";"[d"] = Resp.Int 2L && Store.exec ["ZLEXCOUNT";"zlx";"[b";"(b"] = Resp.Int 0L && Store.exec ["ZLEXCOUNT";"zlxnope";"-";"+"] = Resp.Int 0L);
 check "zrangebylex" (Store.exec ["ZRANGEBYLEX";"zlx";"-";"+"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c");Resp.Bulk (Some "d")]) && Store.exec ["ZRANGEBYLEX";"zlx";"[b";"(d"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["ZRANGEBYLEX";"zlx";"-";"+";"LIMIT";"1";"2"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["ZRANGEBYLEX";"zlx";"-";"+";"LIMIT";"2";"-1"] = Resp.Array (Some [Resp.Bulk (Some "c");Resp.Bulk (Some "d")]) && Store.exec ["ZRANGEBYLEX";"zlxnope";"-";"+"] = Resp.Array (Some []));
 check "zrevrangebylex" (Store.exec ["ZREVRANGEBYLEX";"zlx";"+";"-"] = Resp.Array (Some [Resp.Bulk (Some "d");Resp.Bulk (Some "c");Resp.Bulk (Some "b");Resp.Bulk (Some "a")]) && Store.exec ["ZREVRANGEBYLEX";"zlx";"(d";"[b"] = Resp.Array (Some [Resp.Bulk (Some "c");Resp.Bulk (Some "b")]) && Store.exec ["ZREVRANGEBYLEX";"zlx";"+";"-";"LIMIT";"0";"2"] = Resp.Array (Some [Resp.Bulk (Some "d");Resp.Bulk (Some "c")]));
 check "zlex-errors" (ignore (Store.exec ["SET";"zlxstr";"v"]); (match Store.exec ["ZLEXCOUNT";"zlxstr";"-";"+"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANGEBYLEX";"zlxstr";"-";"+"] with Resp.Error _->true|_->false) && (match Store.exec ["ZREVRANGEBYLEX";"zlxstr";"+";"-"] with Resp.Error _->true|_->false) && (match Store.exec ["ZLEXCOUNT";"zlx";"b";"c"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANGEBYLEX";"zlx";"-";"+";"BOGUS"] with Resp.Error _->true|_->false) && (match Store.exec ["ZRANGEBYLEX";"zlx";"-";"+";"LIMIT";"x";"1"] with Resp.Error _->true|_->false) && Store.exec ["ZCARD";"zlx"] = Resp.Int 4L);
 check "geoadd-geopos" (Store.exec ["GEOADD";"Sicily";"13.361389";"38.115556";"Palermo";"15.087269";"37.502669";"Catania"] = Resp.Int 2L && Store.exec ["TYPE";"Sicily"] = Resp.Simple "zset" && Store.exec ["ZCARD";"Sicily"] = Resp.Int 2L && Store.exec ["GEOADD";"Sicily";"13.361389";"38.115556";"Palermo"] = Resp.Int 0L && (match Store.exec ["GEOPOS";"Sicily";"Palermo";"Catania";"nope"] with Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some lon);Resp.Bulk (Some lat)]);Resp.Array (Some [_;_]);Resp.Array None]) -> abs_float (float_of_string lon -. 13.361389) < 0.001 && abs_float (float_of_string lat -. 38.115556) < 0.001 | _ -> false) && Store.exec ["GEOPOS";"geonope";"x"] = Resp.Array (Some [Resp.Array None]));
 check "geoadd-opts" (Store.exec ["GEOADD";"geoopt";"NX";"0";"0";"a"] = Resp.Int 1L && Store.exec ["GEOADD";"geoopt";"NX";"1";"1";"a"] = Resp.Int 0L && (match Store.exec ["GEOPOS";"geoopt";"a"] with Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some lon);_])]) -> abs_float (float_of_string lon) < 0.001 | _ -> false) && Store.exec ["GEOADD";"geoopt";"XX";"2";"2";"b"] = Resp.Int 0L && Store.exec ["ZCARD";"geoopt"] = Resp.Int 1L && Store.exec ["GEOADD";"geoopt";"XX";"CH";"1";"1";"a"] = Resp.Int 1L && Store.exec ["GEOADD";"geoopt";"CH";"1";"1";"a"] = Resp.Int 0L && Store.exec ["GEOADD";"geoopt";"CH";"3";"3";"c"] = Resp.Int 1L);
 check "geodist" ((match Store.exec ["GEODIST";"Sicily";"Palermo";"Catania"] with Resp.Bulk (Some s) -> abs_float (float_of_string s -. 166274.1516) < 100. | _ -> false) && (match Store.exec ["GEODIST";"Sicily";"Palermo";"Catania";"km"] with Resp.Bulk (Some s) -> abs_float (float_of_string s -. 166.2742) < 0.1 | _ -> false) && Store.exec ["GEODIST";"Sicily";"Palermo";"nope"] = Resp.Bulk None && Store.exec ["GEODIST";"geonope";"a";"b"] = Resp.Bulk None);
 check "geo-errors" (ignore (Store.exec ["SET";"geostr";"v"]); (match Store.exec ["GEOADD";"geostr";"0";"0";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOPOS";"geostr";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["GEODIST";"geostr";"a";"b"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOADD";"geoerr";"181";"0";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOADD";"geoerr";"0";"86";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOADD";"geoerr";"x";"0";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOADD";"geoerr";"0";"0"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"geoerr"] = Resp.Simple "none" && (match Store.exec ["GEOADD";"Sicily";"NX";"XX";"0";"0";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["GEODIST";"Sicily";"Palermo";"Catania";"yd"] with Resp.Error _->true|_->false) && Store.exec ["ZCARD";"Sicily"] = Resp.Int 2L);
 check "geosearch-radius" (Store.exec ["GEOSEARCH";"Sicily";"FROMMEMBER";"Palermo";"BYRADIUS";"200";"km";"ASC"] = Resp.Array (Some [Resp.Bulk (Some "Palermo");Resp.Bulk (Some "Catania")]) && Store.exec ["GEOSEARCH";"Sicily";"FROMMEMBER";"Palermo";"BYRADIUS";"100";"km"] = Resp.Array (Some [Resp.Bulk (Some "Palermo")]) && Store.exec ["GEOSEARCH";"Sicily";"FROMLONLAT";"15";"37";"BYRADIUS";"200";"km";"ASC"] = Resp.Array (Some [Resp.Bulk (Some "Catania");Resp.Bulk (Some "Palermo")]) && Store.exec ["GEOSEARCH";"Sicily";"FROMLONLAT";"15";"37";"BYRADIUS";"200";"km";"DESC";"COUNT";"1"] = Resp.Array (Some [Resp.Bulk (Some "Palermo")]) && Store.exec ["GEOSEARCH";"geonope";"FROMLONLAT";"15";"37";"BYRADIUS";"200";"km"] = Resp.Array (Some []));
 check "geosearch-box-with" ((match Store.exec ["GEOSEARCH";"Sicily";"FROMLONLAT";"15";"37";"BYBOX";"400";"400";"km";"ASC";"WITHDIST";"WITHCOORD"] with Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "Catania");Resp.Bulk (Some d);Resp.Array (Some [_;_])]);Resp.Array (Some [Resp.Bulk (Some "Palermo");_;_])]) -> float_of_string d > 50. && float_of_string d < 65. | _ -> false) && Store.exec ["GEOSEARCH";"Sicily";"FROMMEMBER";"Palermo";"BYBOX";"10";"10";"km"] = Resp.Array (Some [Resp.Bulk (Some "Palermo")]) && (match Store.exec ["GEOSEARCH";"Sicily";"FROMMEMBER";"Palermo";"BYRADIUS";"1";"km";"WITHHASH"] with Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "Palermo");Resp.Int h])]) -> h > 0L | _ -> false));
 check "geosearch-errors" ((match Store.exec ["GEOSEARCH";"geostr";"FROMLONLAT";"15";"37";"BYRADIUS";"200";"km"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOSEARCH";"Sicily";"FROMMEMBER";"nope";"BYRADIUS";"200";"km"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOSEARCH";"Sicily";"BYRADIUS";"200";"km"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOSEARCH";"Sicily";"FROMMEMBER";"Palermo"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOSEARCH";"Sicily";"FROMMEMBER";"Palermo";"BYRADIUS";"200";"yd"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOSEARCH";"Sicily";"FROMMEMBER";"Palermo";"BYRADIUS";"-1";"km"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOSEARCH";"Sicily";"FROMLONLAT";"181";"37";"BYRADIUS";"200";"km"] with Resp.Error _->true|_->false) && (match Store.exec ["GEOSEARCH";"Sicily";"FROMMEMBER";"Palermo";"BYRADIUS";"200";"km";"BOGUS"] with Resp.Error _->true|_->false) && (match Store.exec ["GEODIST";"Sicily";"Palermo"] with Resp.Error _->true|_->false));
 check "bitop" (ignore (Store.exec ["SET";"bo1";"\255\015"]); ignore (Store.exec ["SET";"bo2";"\015\255"]); Store.exec ["BITOP";"AND";"bod";"bo1";"bo2"] = Resp.Int 2L && Store.exec ["GET";"bod"] = Resp.Bulk (Some "\015\015") && Store.exec ["bitop";"or";"bod";"bo1";"bo2"] = Resp.Int 2L && Store.exec ["GET";"bod"] = Resp.Bulk (Some "\255\255") && Store.exec ["BITOP";"XOR";"bod";"bo1";"bo2"] = Resp.Int 2L && Store.exec ["GET";"bod"] = Resp.Bulk (Some "\240\240") && Store.exec ["BITOP";"NOT";"bod";"bo1"] = Resp.Int 2L && Store.exec ["GET";"bod"] = Resp.Bulk (Some "\000\240"));
 check "bitop-missing-lengths" (ignore (Store.exec ["SET";"bo3";"abc"]); Store.exec ["BITOP";"AND";"bod";"bo3";"bonope"] = Resp.Int 3L && Store.exec ["GET";"bod"] = Resp.Bulk (Some "\000\000\000") && Store.exec ["BITOP";"OR";"bod";"bo1";"bo3"] = Resp.Int 3L && Store.exec ["STRLEN";"bod"] = Resp.Int 3L && ignore (Store.exec ["SET";"bod";"x"]) = () && Store.exec ["BITOP";"OR";"bod";"bonope1";"bonope2"] = Resp.Int 0L && Store.exec ["TYPE";"bod"] = Resp.Simple "none" && Store.exec ["BITOP";"NOT";"bod";"bonope"] = Resp.Int 0L && Store.exec ["TYPE";"bod"] = Resp.Simple "none");
 check "bitop-dest-is-source-and-errors" (Store.exec ["BITOP";"AND";"bo1";"bo1";"bo2"] = Resp.Int 2L && Store.exec ["GET";"bo1"] = Resp.Bulk (Some "\015\015") && ignore (Store.exec ["SADD";"boset";"x"]) = () && ignore (Store.exec ["SET";"bod";"keep"]) = () && (match Store.exec ["BITOP";"OR";"bod";"bo2";"boset"] with Resp.Error _->true|_->false) && Store.exec ["GET";"bod"] = Resp.Bulk (Some "keep") && (match Store.exec ["BITOP";"NOT";"bod";"bo1";"bo2"] with Resp.Error _->true|_->false) && (match Store.exec ["BITOP";"NAND";"bod";"bo1"] with Resp.Error _->true|_->false) && (match Store.exec ["BITOP";"AND";"bod"] with Resp.Error _->true|_->false) && Store.exec ["GET";"bod"] = Resp.Bulk (Some "keep"));
 check "bitpos" (ignore (Store.exec ["SET";"bp";"\255\015"]); Store.exec ["BITPOS";"bp";"0"] = Resp.Int 8L && Store.exec ["BITPOS";"bp";"1"] = Resp.Int 0L && Store.exec ["BITPOS";"bp";"0";"1"] = Resp.Int 8L && Store.exec ["BITPOS";"bp";"1";"1"] = Resp.Int 12L && Store.exec ["BITPOS";"bp";"0";"0";"0"] = Resp.Int (-1L) && Store.exec ["BITPOS";"bp";"1";"-1"] = Resp.Int 12L && Store.exec ["BITPOS";"bp";"0";"-1";"-1"] = Resp.Int 8L && Store.exec ["BITPOS";"bp";"0";"0";"-1"] = Resp.Int 8L);
 check "bitpos-padding-missing" (ignore (Store.exec ["SET";"bpall";"\255\255"]); Store.exec ["BITPOS";"bpall";"0"] = Resp.Int 16L && Store.exec ["BITPOS";"bpall";"0";"0";"1"] = Resp.Int (-1L) && Store.exec ["BITPOS";"bpall";"0";"5"] = Resp.Int 40L && Store.exec ["BITPOS";"bpnope";"0"] = Resp.Int 0L && Store.exec ["BITPOS";"bpnope";"1"] = Resp.Int (-1L) && ignore (Store.exec ["SET";"bpzero";"\000"]) = () && Store.exec ["BITPOS";"bpzero";"1"] = Resp.Int (-1L) && Store.exec ["BITPOS";"bpzero";"0"] = Resp.Int 0L);
 check "bitpos-bit-unit" (Store.exec ["BITPOS";"bp";"0";"0";"7";"BIT"] = Resp.Int (-1L) && Store.exec ["BITPOS";"bp";"0";"8";"15";"bit"] = Resp.Int 8L && Store.exec ["BITPOS";"bp";"1";"8";"15";"BIT"] = Resp.Int 12L && Store.exec ["BITPOS";"bp";"1";"-4";"-1";"BIT"] = Resp.Int 12L && Store.exec ["BITPOS";"bp";"0";"-4";"-1";"BIT"] = Resp.Int (-1L) && Store.exec ["BITPOS";"bp";"0";"0";"1";"BYTE"] = Resp.Int 8L);
 check "bitpos-errors" ((match Store.exec ["BITPOS";"boset";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["BITPOS";"bp";"2"] with Resp.Error _->true|_->false) && (match Store.exec ["BITPOS";"bp";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["BITPOS";"bp";"1";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["BITPOS";"bp";"1";"0";"1";"WORD"] with Resp.Error _->true|_->false) && (match Store.exec ["BITPOS";"bp";"1";"0";"1";"BIT";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["BITPOS";"bp"] with Resp.Error _->true|_->false));
 check "bitfield-set-get" (Store.exec ["BITFIELD";"bf";"SET";"i8";"#0";"100";"SET";"i8";"#1";"-100"] = Resp.Array (Some [Resp.Int 0L;Resp.Int 0L]) && Store.exec ["BITFIELD";"bf";"GET";"i8";"0";"GET";"i8";"8"] = Resp.Array (Some [Resp.Int 100L;Resp.Int (-100L)]) && Store.exec ["BITFIELD";"bf";"SET";"i8";"0";"7"] = Resp.Array (Some [Resp.Int 100L]) && Store.exec ["BITFIELD_RO";"bf";"GET";"u8";"0"] = Resp.Array (Some [Resp.Int 7L]) && Store.exec ["STRLEN";"bf"] = Resp.Int 2L);
 check "bitfield-incrby-overflow" (Store.exec ["BITFIELD";"bf2";"SET";"u4";"0";"15"] = Resp.Array (Some [Resp.Int 0L]) && Store.exec ["BITFIELD";"bf2";"INCRBY";"u4";"0";"1"] = Resp.Array (Some [Resp.Int 0L]) && Store.exec ["BITFIELD";"bf2";"SET";"u4";"0";"15"] = Resp.Array (Some [Resp.Int 0L]) && Store.exec ["BITFIELD";"bf2";"OVERFLOW";"SAT";"INCRBY";"u4";"0";"1"] = Resp.Array (Some [Resp.Int 15L]) && Store.exec ["BITFIELD";"bf2";"OVERFLOW";"FAIL";"INCRBY";"u4";"0";"1"] = Resp.Array (Some [Resp.Bulk None]) && Store.exec ["BITFIELD";"bf2";"GET";"u4";"0"] = Resp.Array (Some [Resp.Int 15L]) && Store.exec ["BITFIELD";"bf2";"OVERFLOW";"SAT";"INCRBY";"i8";"8";"-1000"] = Resp.Array (Some [Resp.Int (-128L)]));
 check "bitfield-signed-wide" (Store.exec ["BITFIELD";"bf3";"SET";"i64";"0";"-1";"GET";"i64";"0";"GET";"u63";"1"] = Resp.Array (Some [Resp.Int 0L;Resp.Int (-1L);Resp.Int 9223372036854775807L]) && Store.exec ["BITFIELD";"bfnope";"GET";"i8";"100"] = Resp.Array (Some [Resp.Int 0L]) && Store.exec ["TYPE";"bfnope"] = Resp.Simple "none" && Store.exec ["BITFIELD";"bf3"] = Resp.Array (Some []));
 check "bitfield-errors" (ignore (Store.exec ["SADD";"bfset";"x"]); (match Store.exec ["BITFIELD";"bfset";"GET";"i8";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["BITFIELD_RO";"bf";"SET";"i8";"0";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["BITFIELD";"bf";"GET";"u64";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["BITFIELD";"bf";"GET";"i8";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["BITFIELD";"bf";"SET";"i8";"0";"99";"BOGUS"] with Resp.Error _->true|_->false) && Store.exec ["BITFIELD";"bf";"GET";"i8";"0"] = Resp.Array (Some [Resp.Int 7L]) && (match Store.exec ["BITFIELD"] with Resp.Error _->true|_->false));
 check "pfadd-pfcount" (Store.exec ["PFADD";"pf1";"a";"b";"c"] = Resp.Int 1L && Store.exec ["PFADD";"pf1";"a";"b"] = Resp.Int 0L && Store.exec ["PFADD";"pf1";"d"] = Resp.Int 1L && Store.exec ["PFCOUNT";"pf1"] = Resp.Int 4L && Store.exec ["PFCOUNT";"pfnope"] = Resp.Int 0L && Store.exec ["PFADD";"pfempty"] = Resp.Int 1L && Store.exec ["PFADD";"pfempty"] = Resp.Int 0L && Store.exec ["PFCOUNT";"pfempty"] = Resp.Int 0L);
 check "pfcount-multi-pfmerge" (ignore (Store.exec ["PFADD";"pf2";"c";"d";"e"]); Store.exec ["PFCOUNT";"pf1";"pf2"] = Resp.Int 5L && Store.exec ["PFCOUNT";"pf1";"pfnope";"pf2"] = Resp.Int 5L && Store.exec ["PFMERGE";"pfdest";"pf1";"pf2"] = Resp.Simple "OK" && Store.exec ["PFCOUNT";"pfdest"] = Resp.Int 5L && Store.exec ["PFMERGE";"pfdest";"pfnope"] = Resp.Simple "OK" && Store.exec ["PFCOUNT";"pfdest"] = Resp.Int 5L && Store.exec ["PFMERGE";"pfdest2"] = Resp.Simple "OK" && Store.exec ["PFCOUNT";"pfdest2"] = Resp.Int 0L && Store.exec ["PFMERGE";"pf1";"pf2"] = Resp.Simple "OK" && Store.exec ["PFCOUNT";"pf1"] = Resp.Int 5L);
 check "pf-errors" (ignore (Store.exec ["SET";"pfstr";"v"]); (match Store.exec ["PFADD";"pfstr";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["PFCOUNT";"pfstr"] with Resp.Error _->true|_->false) && (match Store.exec ["PFCOUNT";"pf1";"pfstr"] with Resp.Error _->true|_->false) && (match Store.exec ["PFMERGE";"pfstr";"pf1"] with Resp.Error _->true|_->false) && (match Store.exec ["PFMERGE";"pfdest";"pfstr"] with Resp.Error _->true|_->false) && Store.exec ["PFCOUNT";"pfdest"] = Resp.Int 5L && (match Store.exec ["PFADD"] with Resp.Error _->true|_->false) && (match Store.exec ["PFCOUNT"] with Resp.Error _->true|_->false) && (match Store.exec ["PFMERGE"] with Resp.Error _->true|_->false));
 check "pf-type-cross" (Store.exec ["TYPE";"pf1"] = Resp.Simple "string" && (match Store.exec ["SADD";"pf1";"x"] with Resp.Error _->true|_->false) && ignore (Store.exec ["SADD";"pfset";"x"]) = () && (match Store.exec ["PFADD";"pfset";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["PFCOUNT";"pfset"] with Resp.Error _->true|_->false) && Store.exec ["DEL";"pfempty"] = Resp.Int 1L && Store.exec ["TYPE";"pfempty"] = Resp.Simple "none");
 check "xadd-xlen" (Store.exec ["XADD";"st1";"0-1";"f";"v"] = Resp.Bulk (Some "0-1") && Store.exec ["XADD";"st1";"0-2";"f";"w";"g";"x"] = Resp.Bulk (Some "0-2") && Store.exec ["XLEN";"st1"] = Resp.Int 2L && Store.exec ["TYPE";"st1"] = Resp.Simple "stream" && Store.exec ["XLEN";"stnope"] = Resp.Int 0L && Store.exec ["XADD";"st1";"0-*";"f";"z"] = Resp.Bulk (Some "0-3") && Store.exec ["XADD";"st2";"5";"f";"v"] = Resp.Bulk (Some "5-0") && (match Store.exec ["XADD";"st2";"*";"f";"v"] with Resp.Bulk (Some id) -> String.length id > 4 | _ -> false) && Store.exec ["XLEN";"st2"] = Resp.Int 2L);
 check "xadd-nomkstream-maxlen" (Store.exec ["XADD";"stnope2";"NOMKSTREAM";"*";"f";"v"] = Resp.Bulk None && Store.exec ["TYPE";"stnope2"] = Resp.Simple "none" && ignore (Store.exec ["XADD";"st3";"1-0";"f";"a"]) = () && ignore (Store.exec ["XADD";"st3";"2-0";"f";"b"]) = () && Store.exec ["XADD";"st3";"MAXLEN";"=";"2";"3-0";"f";"c"] = Resp.Bulk (Some "3-0") && Store.exec ["XLEN";"st3"] = Resp.Int 2L && Store.exec ["XADD";"st3";"MAXLEN";"~";"1";"4-0";"f";"d"] = Resp.Bulk (Some "4-0") && Store.exec ["XLEN";"st3"] = Resp.Int 1L);
 check "xadd-errors" ((match Store.exec ["XADD";"st1";"0-3";"f";"v"] with Resp.Error _->true|_->false) && (match Store.exec ["XADD";"st1";"0-1";"f";"v"] with Resp.Error _->true|_->false) && (match Store.exec ["XADD";"stnew";"0-0";"f";"v"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"stnew"] = Resp.Simple "none" && (match Store.exec ["XADD";"st1";"bogus";"f";"v"] with Resp.Error _->true|_->false) && (match Store.exec ["XADD";"st1";"9-0";"f"] with Resp.Error _->true|_->false) && Store.exec ["XLEN";"st1"] = Resp.Int 3L && ignore (Store.exec ["SET";"ststr";"v"]) = () && (match Store.exec ["XADD";"ststr";"*";"f";"v"] with Resp.Error _->true|_->false) && (match Store.exec ["XLEN";"ststr"] with Resp.Error _->true|_->false) && (match Store.exec ["GET";"st1"] with Resp.Error _->true|_->false) && Store.exec ["DEL";"st1"] = Resp.Int 1L && Store.exec ["XLEN";"st1"] = Resp.Int 0L);
 check "rename-types" (ignore (Store.exec ["HSET";"rn1";"f";"v"]); Store.exec ["RENAME";"rn1";"rn2"] = Resp.Simple "OK" && Store.exec ["TYPE";"rn1"] = Resp.Simple "none" && Store.exec ["HGET";"rn2";"f"] = Resp.Bulk (Some "v") && ignore (Store.exec ["RPUSH";"rn3";"a";"b"]) = () && Store.exec ["RENAME";"rn3";"rn2"] = Resp.Simple "OK" && Store.exec ["TYPE";"rn2"] = Resp.Simple "list" && Store.exec ["LLEN";"rn2"] = Resp.Int 2L);
 check "renamenx" (ignore (Store.exec ["SET";"rnx1";"v1"]); ignore (Store.exec ["SET";"rnx2";"v2"]); Store.exec ["RENAMENX";"rnx1";"rnx2"] = Resp.Int 0L && Store.exec ["GET";"rnx1"] = Resp.Bulk (Some "v1") && Store.exec ["GET";"rnx2"] = Resp.Bulk (Some "v2") && Store.exec ["RENAMENX";"rnx1";"rnx3"] = Resp.Int 1L && Store.exec ["TYPE";"rnx1"] = Resp.Simple "none" && Store.exec ["GET";"rnx3"] = Resp.Bulk (Some "v1"));
 check "copy-deep" (ignore (Store.exec ["ZADD";"cp1";"1";"a"]); Store.exec ["COPY";"cp1";"cp2"] = Resp.Int 1L && ignore (Store.exec ["ZADD";"cp2";"2";"b"]) = () && Store.exec ["ZCARD";"cp1"] = Resp.Int 1L && Store.exec ["ZCARD";"cp2"] = Resp.Int 2L && Store.exec ["COPY";"cp1";"cp2"] = Resp.Int 0L && Store.exec ["ZCARD";"cp2"] = Resp.Int 2L && Store.exec ["COPY";"cp1";"cp2";"REPLACE"] = Resp.Int 1L && Store.exec ["ZCARD";"cp2"] = Resp.Int 1L && Store.exec ["COPY";"cpnope";"cp3"] = Resp.Int 0L && Store.exec ["TYPE";"cp3"] = Resp.Simple "none");
 check "rename-copy-expiry-stream" (ignore (Store.exec ["SET";"rne1";"v"]); ignore (Store.exec ["PEXPIRE";"rne1";"100000"]); Store.exec ["RENAME";"rne1";"rne2"] = Resp.Simple "OK" && (match Store.exec ["PTTL";"rne2"] with Resp.Int t -> t > 0L && t <= 100000L | _ -> false) && ignore (Store.exec ["XADD";"rns1";"1-0";"f";"v"]) = () && Store.exec ["COPY";"rns1";"rns2"] = Resp.Int 1L && Store.exec ["XLEN";"rns2"] = Resp.Int 1L && ignore (Store.exec ["XADD";"rns2";"2-0";"f";"w"]) = () && Store.exec ["XLEN";"rns1"] = Resp.Int 1L);
 check "rename-copy-errors" ((match Store.exec ["RENAME";"rnnope";"rnx"] with Resp.Error _->true|_->false) && (match Store.exec ["RENAMENX";"rnnope";"rnx"] with Resp.Error _->true|_->false) && (match Store.exec ["RENAME";"rnx3";"rnx3"] with Resp.Error _->true|_->false) && (match Store.exec ["COPY";"rnx3";"rnx3"] with Resp.Error _->true|_->false) && (match Store.exec ["COPY";"rnx3";"rnx4";"BOGUS"] with Resp.Error _->true|_->false) && (match Store.exec ["RENAME";"rnx3"] with Resp.Error _->true|_->false) && (match Store.exec ["RENAMENX"] with Resp.Error _->true|_->false) && (match Store.exec ["COPY";"rnx3"] with Resp.Error _->true|_->false) && Store.exec ["GET";"rnx3"] = Resp.Bulk (Some "v1"));
 ignore (Store.exec ["SET";"wk";"1"]);ignore (Store.exec ["WATCH";"wk"]);ignore (Store.exec ["SET";"wk";"2"]);check "watch-exec-abort" (Store.exec ["EXEC"]=Resp.Array None);let c=Store.make_conn () in ignore(Store.exec_conn c ["MULTI"]);ignore(Store.exec_conn c ["SET";"mq";"7"]);check "multi-exec-queue" (Store.exec_conn c ["EXEC"]=Resp.Array (Some [Resp.Simple "OK"]));check "multi-exec-applied" (Store.exec ["GET";"mq"]=Resp.Bulk (Some "7"));ignore(Store.exec ["XADD";"xs";"1-0";"f";"v"]);check "xdel-real" (Store.exec ["XDEL";"xs";"1-0"]=Resp.Int 1L);check "xlen-after-xdel" (Store.exec ["XLEN";"xs"]=Resp.Int 0L);ignore(Store.exec ["XADD";"xt";"1-0";"f";"a"]);ignore(Store.exec ["XADD";"xt";"2-0";"f";"b"]);check "xtrim-real" (Store.exec ["XTRIM";"xt";"MAXLEN";"1"]=Resp.Int 1L);check "xlen-after-xtrim" (Store.exec ["XLEN";"xt"]=Resp.Int 1L);ignore(Store.exec ["XADD";"xr";"1-0";"f";"a"]);ignore(Store.exec ["XADD";"xr";"2-0";"f";"b"]);check "xrange-range" (match Store.exec ["XRANGE";"xr";"2-0";"+"] with Resp.Array (Some [_])->true|_->false);check "xrevrange-order" (match Store.exec ["XREVRANGE";"xr";"+";"-"] with Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "2-0");_]);_])->true|_->false);check "xrange-count" (match Store.exec ["XRANGE";"xr";"-";"+";"COUNT";"1"] with Resp.Array (Some [_])->true|_->false);ignore(Store.exec ["XADD";"xg";"1-0";"f";"v"]);ignore(Store.exec ["XGROUP";"CREATE";"xg";"g1";"0"]);ignore(Store.exec ["XREADGROUP";"GROUP";"g1";"c1";"STREAMS";"xg";">"]);check "xpending-1" (match Store.exec ["XPENDING";"xg";"g1"] with Resp.Array (Some (Resp.Int 1L::_))->true|_->false);check "xgroup-ack" (Store.exec ["XACK";"xg";"g1";"1-0"]=Resp.Int 1L);ignore(Store.exec ["XADD";"xrd";"1-0";"f";"v"]);check "xread-real" (match Store.exec ["XREAD";"STREAMS";"xrd";"0"] with Resp.Array (Some [_])->true|_->false);check "xread-empty" (Store.exec ["XREAD";"STREAMS";"xrd";"9-9"]=Resp.Array None);check "set-nx-xx" (Store.exec ["SET";"so1";"v1";"NX"] = Resp.Simple "OK" && Store.exec ["SET";"so1";"v2";"NX"] = Resp.Bulk None && Store.exec ["GET";"so1"] = Resp.Bulk (Some "v1") && Store.exec ["SET";"so1";"v2";"XX"] = Resp.Simple "OK" && Store.exec ["GET";"so1"] = Resp.Bulk (Some "v2") && Store.exec ["SET";"sono";"v";"XX"] = Resp.Bulk None && Store.exec ["TYPE";"sono"] = Resp.Simple "none" && ignore (Store.exec ["HSET";"soh";"f";"v"]) = () && Store.exec ["SET";"soh";"v";"NX"] = Resp.Bulk None && Store.exec ["TYPE";"soh"] = Resp.Simple "hash" && Store.exec ["SET";"soh";"v";"XX"] = Resp.Simple "OK" && Store.exec ["TYPE";"soh"] = Resp.Simple "string");
check "set-get" (Store.exec ["SET";"sog";"v1";"GET"] = Resp.Bulk None && Store.exec ["SET";"sog";"v2";"GET"] = Resp.Bulk (Some "v1") && Store.exec ["GET";"sog"] = Resp.Bulk (Some "v2") && Store.exec ["SET";"sog";"v3";"NX";"GET"] = Resp.Bulk (Some "v2") && Store.exec ["GET";"sog"] = Resp.Bulk (Some "v2") && Store.exec ["SET";"sogno";"v";"XX";"GET"] = Resp.Bulk None && Store.exec ["TYPE";"sogno"] = Resp.Simple "none" && ignore (Store.exec ["HSET";"sogh";"f";"v"]) = () && (match Store.exec ["SET";"sogh";"v";"GET"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"sogh"] = Resp.Simple "hash");
check "set-expire-opts" (Store.exec ["SET";"soe";"v";"EX";"100"] = Resp.Simple "OK" && (match Store.exec ["TTL";"soe"] with Resp.Int t->t>0L&&t<=100L|_->false) && Store.exec ["SET";"soe";"v2";"PX";"100000"] = Resp.Simple "OK" && (match Store.exec ["PTTL";"soe"] with Resp.Int t->t>0L&&t<=100000L|_->false) && Store.exec ["SET";"soe";"v3"] = Resp.Simple "OK" && Store.exec ["TTL";"soe"] = Resp.Int (-1L) && Store.exec ["SET";"soe";"v4";"EX";"100";"NX"] = Resp.Bulk None && Store.exec ["TTL";"soe"] = Resp.Int (-1L) && Store.exec ["GET";"soe"] = Resp.Bulk (Some "v3"));
check "set-keepttl-exat" (ignore (Store.exec ["SET";"sok";"v1";"EX";"100"]); Store.exec ["SET";"sok";"v2";"KEEPTTL"] = Resp.Simple "OK" && (match Store.exec ["TTL";"sok"] with Resp.Int t->t>0L&&t<=100L|_->false) && Store.exec ["GET";"sok"] = Resp.Bulk (Some "v2") && Store.exec ["SET";"sok2";"v";"KEEPTTL"] = Resp.Simple "OK" && Store.exec ["TTL";"sok2"] = Resp.Int (-1L) && Store.exec ["SET";"sok";"v3";"EXAT";"1"] = Resp.Simple "OK" && Store.exec ["TYPE";"sok"] = Resp.Simple "none" && Store.exec ["SET";"sok";"v4";"PXAT";"1000";"GET"] = Resp.Bulk None && Store.exec ["TYPE";"sok"] = Resp.Simple "none");
check "set-opt-errors" (ignore (Store.exec ["SET";"soerr";"keep"]); (match Store.exec ["SET";"soerr";"v";"NX";"XX"] with Resp.Error _->true|_->false) && (match Store.exec ["SET";"soerr";"v";"EX";"10";"PX";"10"] with Resp.Error _->true|_->false) && (match Store.exec ["SET";"soerr";"v";"EX";"10";"KEEPTTL"] with Resp.Error _->true|_->false) && (match Store.exec ["SET";"soerr";"v";"EX";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["SET";"soerr";"v";"PX";"-5"] with Resp.Error _->true|_->false) && (match Store.exec ["SET";"soerr";"v";"EX";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["SET";"soerr";"v";"BOGUS"] with Resp.Error _->true|_->false) && (match Store.exec ["SET";"soerr"] with Resp.Error _->true|_->false) && Store.exec ["GET";"soerr"] = Resp.Bulk (Some "keep"));
check "getex" (ignore (Store.exec ["SET";"gx1";"v"]); Store.exec ["GETEX";"gx1"] = Resp.Bulk (Some "v") && Store.exec ["GETEX";"gx1";"EX";"100"] = Resp.Bulk (Some "v") && (match Store.exec ["TTL";"gx1"] with Resp.Int t->t>0L&&t<=100L|_->false) && Store.exec ["GETEX";"gx1";"PERSIST"] = Resp.Bulk (Some "v") && Store.exec ["TTL";"gx1"] = Resp.Int (-1L) && Store.exec ["GETEX";"gx1";"PX";"100000"] = Resp.Bulk (Some "v") && (match Store.exec ["PTTL";"gx1"] with Resp.Int t->t>0L&&t<=100000L|_->false) && Store.exec ["GETEX";"gxno";"EX";"100"] = Resp.Bulk None && Store.exec ["TYPE";"gxno"] = Resp.Simple "none" && Store.exec ["GETEX";"gx1";"EXAT";"1"] = Resp.Bulk (Some "v") && Store.exec ["TYPE";"gx1"] = Resp.Simple "none");
check "getex-errors" (ignore (Store.exec ["SET";"gxerr";"keep"]); ignore (Store.exec ["HSET";"gxh";"f";"v"]); (match Store.exec ["GETEX";"gxh"] with Resp.Error _->true|_->false) && (match Store.exec ["GETEX";"gxerr";"EX";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["GETEX";"gxerr";"PX";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["GETEX";"gxerr";"EX";"10";"PERSIST"] with Resp.Error _->true|_->false) && (match Store.exec ["GETEX";"gxerr";"BOGUS"] with Resp.Error _->true|_->false) && (match Store.exec ["GETEX"] with Resp.Error _->true|_->false) && Store.exec ["GET";"gxerr"] = Resp.Bulk (Some "keep") && Store.exec ["TTL";"gxerr"] = Resp.Int (-1L));
check "setex" (Store.exec ["SETEX";"sx";"100";"v"]=Resp.Simple "OK");check "psetex" (Store.exec ["PSETEX";"px";"100000";"v"]=Resp.Simple "OK");check "msetnx" (Store.exec ["MSETNX";"mn1";"a";"mn2";"b"]=Resp.Int 1L);check "msetnx-exists" (Store.exec ["MSETNX";"mn1";"x";"mn3";"c"]=Resp.Int 0L);check "lmove" (ignore (Store.exec ["RPUSH";"lm-src";"a";"b";"c"]); ignore (Store.exec ["RPUSH";"lm-dst";"x"]); Store.exec ["LMOVE";"lm-src";"lm-dst";"LEFT";"RIGHT"] = Resp.Bulk (Some "a") && Store.exec ["LRANGE";"lm-src";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["LRANGE";"lm-dst";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "x");Resp.Bulk (Some "a")]) && Store.exec ["LMOVE";"lm-src";"lm-dst";"right";"left"] = Resp.Bulk (Some "c") && Store.exec ["LRANGE";"lm-dst";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "c");Resp.Bulk (Some "x");Resp.Bulk (Some "a")]) && Store.exec ["LMOVE";"lm-src";"lm-new";"LEFT";"LEFT"] = Resp.Bulk (Some "b") && Store.exec ["TYPE";"lm-src"] = Resp.Simple "none" && Store.exec ["LRANGE";"lm-new";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b")]) && Store.exec ["LMOVE";"lm-missing";"lm-dst";"LEFT";"LEFT"] = Resp.Bulk None && Store.exec ["LLEN";"lm-dst"] = Resp.Int 3L);
check "lmove-same-key-rpoplpush" (ignore (Store.exec ["RPUSH";"lm-rot";"a";"b";"c"]); Store.exec ["LMOVE";"lm-rot";"lm-rot";"LEFT";"RIGHT"] = Resp.Bulk (Some "a") && Store.exec ["LRANGE";"lm-rot";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "c");Resp.Bulk (Some "a")]) && Store.exec ["RPOPLPUSH";"lm-rot";"lm-rot"] = Resp.Bulk (Some "a") && Store.exec ["LRANGE";"lm-rot";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && ignore (Store.exec ["RPUSH";"lm-one";"only"]) = () && Store.exec ["EXPIRE";"lm-one";"100"] = Resp.Int 1L && Store.exec ["LMOVE";"lm-one";"lm-one";"RIGHT";"LEFT"] = Resp.Bulk (Some "only") && Store.exec ["TYPE";"lm-one"] = Resp.Simple "list" && (match Store.exec ["TTL";"lm-one"] with Resp.Int t->t>0L&&t<=100L|_->false) && Store.exec ["RPOPLPUSH";"lm-missing";"lm-rot"] = Resp.Bulk None);
check "lmove-errors" (ignore (Store.exec ["SET";"lm-str";"v"]); ignore (Store.exec ["RPUSH";"lm-err";"a";"b"]); (match Store.exec ["LMOVE";"lm-str";"lm-err";"LEFT";"LEFT"] with Resp.Error _->true|_->false) && (match Store.exec ["LMOVE";"lm-err";"lm-str";"LEFT";"LEFT"] with Resp.Error _->true|_->false) && (match Store.exec ["RPOPLPUSH";"lm-err";"lm-str"] with Resp.Error _->true|_->false) && (match Store.exec ["LMOVE";"lm-err";"lm-dst";"MIDDLE";"LEFT"] with Resp.Error _->true|_->false) && (match Store.exec ["LMOVE";"lm-err";"lm-dst";"LEFT"] with Resp.Error _->true|_->false) && (match Store.exec ["LMOVE";"lm-err";"lm-dst";"LEFT";"LEFT";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["LMOVE";"lm-err"] with Resp.Error _->true|_->false) && (match Store.exec ["RPOPLPUSH";"lm-err"] with Resp.Error _->true|_->false) && Store.exec ["LRANGE";"lm-err";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b")]));
check "lrem" (ignore (Store.exec ["RPUSH";"lrem-k";"a";"b";"a";"c";"a";"b"]); Store.exec ["LREM";"lrem-k";"1";"a"] = Resp.Int 1L && Store.exec ["LRANGE";"lrem-k";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "a");Resp.Bulk (Some "c");Resp.Bulk (Some "a");Resp.Bulk (Some "b")]) && Store.exec ["LREM";"lrem-k";"-1";"b"] = Resp.Int 1L && Store.exec ["LRANGE";"lrem-k";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "a");Resp.Bulk (Some "c");Resp.Bulk (Some "a")]) && Store.exec ["LREM";"lrem-k";"0";"a"] = Resp.Int 2L && Store.exec ["LRANGE";"lrem-k";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["LREM";"lrem-k";"5";"zzz"] = Resp.Int 0L && Store.exec ["LREM";"lrem-missing";"0";"a"] = Resp.Int 0L);
check "lrem-empties-and-errors" (ignore (Store.exec ["RPUSH";"lrem-one";"x";"x"]); ignore (Store.exec ["EXPIRE";"lrem-one";"100"]); Store.exec ["LREM";"lrem-one";"-5";"x"] = Resp.Int 2L && Store.exec ["TYPE";"lrem-one"] = Resp.Simple "none" && ignore (Store.exec ["SET";"lrem-str";"v"]) = () && (match Store.exec ["LREM";"lrem-str";"0";"v"] with Resp.Error _->true|_->false) && (match Store.exec ["LREM";"lrem-k";"notint";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["LREM";"lrem-k";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["LREM";"lrem-k";"1";"a";"extra"] with Resp.Error _->true|_->false) && Store.exec ["LRANGE";"lrem-k";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "c")]));
check "lmpop" (ignore (Store.exec ["RPUSH";"lmp-a";"a1";"a2";"a3"]); ignore (Store.exec ["RPUSH";"lmp-b";"b1";"b2"]); Store.exec ["LMPOP";"2";"lmp-missing";"lmp-a";"LEFT"] = Resp.Array (Some [Resp.Bulk (Some "lmp-a");Resp.Array (Some [Resp.Bulk (Some "a1")])]) && Store.exec ["LMPOP";"2";"lmp-a";"lmp-b";"RIGHT";"COUNT";"5"] = Resp.Array (Some [Resp.Bulk (Some "lmp-a");Resp.Array (Some [Resp.Bulk (Some "a3");Resp.Bulk (Some "a2")])]) && Store.exec ["TYPE";"lmp-a"] = Resp.Simple "none" && Store.exec ["lmpop";"1";"lmp-b";"left";"count";"1"] = Resp.Array (Some [Resp.Bulk (Some "lmp-b");Resp.Array (Some [Resp.Bulk (Some "b1")])]) && Store.exec ["LRANGE";"lmp-b";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b2")]) && Store.exec ["LMPOP";"2";"lmp-missing";"lmp-nope";"LEFT"] = Resp.Array None);
check "lmpop-empties-and-errors" (ignore (Store.exec ["RPUSH";"lmp-one";"x"]); ignore (Store.exec ["EXPIRE";"lmp-one";"100"]); Store.exec ["LMPOP";"1";"lmp-one";"RIGHT";"COUNT";"2"] = Resp.Array (Some [Resp.Bulk (Some "lmp-one");Resp.Array (Some [Resp.Bulk (Some "x")])]) && Store.exec ["TYPE";"lmp-one"] = Resp.Simple "none" && ignore (Store.exec ["SET";"lmp-str";"v"]) = () && (match Store.exec ["LMPOP";"1";"lmp-str";"LEFT"] with Resp.Error _->true|_->false) && (match Store.exec ["LMPOP";"0";"lmp-b";"LEFT"] with Resp.Error _->true|_->false) && (match Store.exec ["LMPOP";"x";"lmp-b";"LEFT"] with Resp.Error _->true|_->false) && (match Store.exec ["LMPOP";"2";"lmp-b";"LEFT"] with Resp.Error _->true|_->false) && (match Store.exec ["LMPOP";"1";"lmp-b";"MIDDLE"] with Resp.Error _->true|_->false) && (match Store.exec ["LMPOP";"1";"lmp-b";"LEFT";"COUNT";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["LMPOP";"1";"lmp-b";"LEFT";"COUNT";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["LMPOP";"1";"lmp-b";"LEFT";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["LMPOP"] with Resp.Error _->true|_->false) && Store.exec ["LRANGE";"lmp-b";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b2")]));
check "lpop-rpop-count" (ignore (Store.exec ["RPUSH";"lpc";"a";"b";"c";"d";"e"]); Store.exec ["LPOP";"lpc";"2"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b")]) && Store.exec ["RPOP";"lpc";"2"] = Resp.Array (Some [Resp.Bulk (Some "e");Resp.Bulk (Some "d")]) && Store.exec ["LRANGE";"lpc";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "c")]) && Store.exec ["LPOP";"lpc";"0"] = Resp.Array (Some []) && Store.exec ["LLEN";"lpc"] = Resp.Int 1L && Store.exec ["rpop";"lpc";"5"] = Resp.Array (Some [Resp.Bulk (Some "c")]) && Store.exec ["TYPE";"lpc"] = Resp.Simple "none");
check "lpop-rpop-count-missing-and-single" (Store.exec ["LPOP";"lpc-nope";"3"] = Resp.Array None && Store.exec ["RPOP";"lpc-nope"] = Resp.Bulk None && ignore (Store.exec ["RPUSH";"lpc1";"x";"y"]) = () && Store.exec ["LPOP";"lpc1"] = Resp.Bulk (Some "x") && Store.exec ["RPOP";"lpc1"] = Resp.Bulk (Some "y") && Store.exec ["TYPE";"lpc1"] = Resp.Simple "none");
check "lpop-rpop-count-errors" (ignore (Store.exec ["RPUSH";"lpce";"a";"b"]); ignore (Store.exec ["EXPIRE";"lpce";"100"]); ignore (Store.exec ["SET";"lpc-str";"v"]); (match Store.exec ["LPOP";"lpc-str";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["RPOP";"lpc-str"] with Resp.Error _->true|_->false) && (match Store.exec ["LPOP";"lpce";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["RPOP";"lpce";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["LPOP";"lpce";"1";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["LPOP"] with Resp.Error _->true|_->false) && Store.exec ["LRANGE";"lpce";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b")]) && Store.exec ["LPOP";"lpce";"9"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b")]) && Store.exec ["TYPE";"lpce"] = Resp.Simple "none");
ignore(Store.exec ["ZADD";"zm";"1";"a";"2";"b"]);check "zmpop" (match Store.exec ["ZMPOP";"1";"zm";"MIN"] with Resp.Array (Some [_;_])->true|_->false);
 check "smove" (ignore (Store.exec ["SADD";"sm-src";"a";"b";"c"]); ignore (Store.exec ["SADD";"sm-dst";"c";"d"]); Store.exec ["SMOVE";"sm-src";"sm-dst";"b"] = Resp.Int 1L && Store.exec ["SISMEMBER";"sm-src";"b"] = Resp.Int 0L && Store.exec ["SISMEMBER";"sm-dst";"b"] = Resp.Int 1L && Store.exec ["SCARD";"sm-src"] = Resp.Int 2L && Store.exec ["SCARD";"sm-dst"] = Resp.Int 3L && Store.exec ["SMOVE";"sm-src";"sm-dst";"c"] = Resp.Int 1L && Store.exec ["SCARD";"sm-src"] = Resp.Int 1L && Store.exec ["SCARD";"sm-dst"] = Resp.Int 3L && Store.exec ["SMOVE";"sm-src";"sm-dst";"missing"] = Resp.Int 0L && Store.exec ["SMOVE";"sm-nope";"sm-dst";"a"] = Resp.Int 0L && Store.exec ["TYPE";"sm-nope"] = Resp.Simple "none");
 check "smove-empties-and-same-key" (ignore (Store.exec ["SADD";"sm-one";"only"]); ignore (Store.exec ["EXPIRE";"sm-one";"100"]); Store.exec ["SMOVE";"sm-one";"sm-one";"only"] = Resp.Int 1L && Store.exec ["SISMEMBER";"sm-one";"only"] = Resp.Int 1L && (match Store.exec ["TTL";"sm-one"] with Resp.Int t -> t > 0L | _ -> false) && Store.exec ["smove";"sm-one";"sm-new";"only"] = Resp.Int 1L && Store.exec ["TYPE";"sm-one"] = Resp.Simple "none" && Store.exec ["SISMEMBER";"sm-new";"only"] = Resp.Int 1L && Store.exec ["SMOVE";"sm-new";"sm-new";"nope"] = Resp.Int 0L);
 check "smove-errors" (ignore (Store.exec ["SET";"sm-str";"v"]); ignore (Store.exec ["SADD";"sm-s2";"a"]); (match Store.exec ["SMOVE";"sm-str";"sm-d2";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["SMOVE";"sm-s2";"sm-str";"a"] with Resp.Error _->true|_->false) && Store.exec ["SISMEMBER";"sm-s2";"a"] = Resp.Int 1L && Store.exec ["SMOVE";"sm-missing";"sm-str";"a"] = Resp.Int 0L && (match Store.exec ["SMOVE"] with Resp.Error _->true|_->false) && (match Store.exec ["SMOVE";"a";"b"] with Resp.Error _->true|_->false) && (match Store.exec ["SMOVE";"a";"b";"c";"d"] with Resp.Error _->true|_->false));
 ignore(Store.exec ["ZADD";"zrs";"1";"a"]);ignore(Store.exec ["ZADD";"zrs";"2";"b"]);ignore(Store.exec ["ZADD";"zrs";"3";"c"]);check "zrangestore" (Store.exec ["ZRANGESTORE";"zrd";"zrs";"0";"1"]=Resp.Int 2L);ignore(Store.exec ["ZADD";"zi1";"1";"a"]);ignore(Store.exec ["ZADD";"zi1";"2";"b"]);ignore(Store.exec ["ZADD";"zi2";"1";"b"]);ignore(Store.exec ["ZADD";"zi2";"2";"c"]);check "zintercard" (Store.exec ["ZINTERCARD";"2";"zi1";"zi2"]=Resp.Int 1L); check "zdiff" (ignore (Store.exec ["ZADD";"zd1";"1";"a"]); ignore (Store.exec ["ZADD";"zd1";"2";"b"]); ignore (Store.exec ["ZADD";"zd1";"3";"c"]); ignore (Store.exec ["ZADD";"zd2";"1";"b"]); ignore (Store.exec ["ZADD";"zd3";"1";"c"]); ignore (Store.exec ["ZADD";"zd3";"2";"d"]); Store.exec ["ZDIFF";"3";"zd1";"zd2";"zd3"] = Resp.Array (Some [Resp.Bulk (Some "a")]) && Store.exec ["zdiff";"2";"zd1";"zd2";"withscores"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "1");Resp.Bulk (Some "c");Resp.Bulk (Some "3")]) && Store.exec ["ZDIFF";"1";"zd1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["ZDIFF";"2";"zd-missing";"zd1"] = Resp.Array (Some []) && Store.exec ["ZDIFF";"2";"zd1";"zd-missing";"WITHSCORES"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "1");Resp.Bulk (Some "b");Resp.Bulk (Some "2");Resp.Bulk (Some "c");Resp.Bulk (Some "3")]));
 check "zdiff-errors" (ignore (Store.exec ["SET";"zd-str";"v"]); (match Store.exec ["ZDIFF";"2";"zd1";"zd-str"] with Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false) && (match Store.exec ["ZDIFF";"0"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZDIFF";"x";"zd1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZDIFF";"2";"zd1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZDIFF";"1";"zd1";"BOGUS"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZDIFF";"1";"zd1";"WITHSCORES";"extra"] with Resp.Error _ -> true | _ -> false));
check "zunion" (match Store.exec ["ZUNION";"2";"zi1";"zi2"] with Resp.Array (Some xs)->List.length xs=3|_->false);
check "zinter" (ignore (Store.exec ["ZADD";"zn1";"1";"a"]); ignore (Store.exec ["ZADD";"zn1";"2";"b"]); ignore (Store.exec ["ZADD";"zn1";"3";"c"]); ignore (Store.exec ["ZADD";"zn2";"10";"b"]); ignore (Store.exec ["ZADD";"zn2";"20";"c"]); ignore (Store.exec ["ZADD";"zn2";"30";"d"]); Store.exec ["ZINTER";"2";"zn1";"zn2"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["zinter";"2";"zn1";"zn2";"withscores"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "12");Resp.Bulk (Some "c");Resp.Bulk (Some "23")]) && Store.exec ["ZINTER";"2";"zn1";"zn2";"WEIGHTS";"2";"0.5";"WITHSCORES"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "9");Resp.Bulk (Some "c");Resp.Bulk (Some "16")]) && Store.exec ["ZINTER";"2";"zn1";"zn2";"AGGREGATE";"MIN";"WITHSCORES"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "2");Resp.Bulk (Some "c");Resp.Bulk (Some "3")]) && Store.exec ["ZINTER";"2";"zn1";"zn2";"AGGREGATE";"MAX";"WITHSCORES"] = Resp.Array (Some [Resp.Bulk (Some "b");Resp.Bulk (Some "10");Resp.Bulk (Some "c");Resp.Bulk (Some "20")]) && Store.exec ["ZINTER";"1";"zn1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["ZINTER";"2";"zn1";"zn-missing"] = Resp.Array (Some []));
check "zinter-errors" (ignore (Store.exec ["SET";"zn-str";"v"]); (match Store.exec ["ZINTER";"2";"zn1";"zn-str"] with Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false) && (match Store.exec ["ZINTER";"0"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZINTER";"x";"zn1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZINTER";"2";"zn1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZINTER";"1";"zn1";"BOGUS"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZINTER";"2";"zn1";"zn2";"WEIGHTS";"1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZINTER";"2";"zn1";"zn2";"WEIGHTS";"1";"x"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZINTER";"2";"zn1";"zn2";"AGGREGATE";"MEDIAN"] with Resp.Error _ -> true | _ -> false));check "zunionstore" (Store.exec ["ZUNIONSTORE";"zud";"2";"zi1";"zi2"]=Resp.Int 3L);check "zinterstore" (Store.exec ["ZINTERSTORE";"zid";"2";"zi1";"zi2"]=Resp.Int 1L);check "zdiffstore" (Store.exec ["ZDIFFSTORE";"zdd";"3";"zd1";"zd2";"zd3"]=Resp.Int 1L && Store.exec ["ZCARD";"zdd"]=Resp.Int 1L && Store.exec ["ZSCORE";"zdd";"a"]=Resp.Bulk (Some "1") && Store.exec ["ZDIFFSTORE";"zdd";"1";"zd1"]=Resp.Int 3L && Store.exec ["ZDIFFSTORE";"zdd";"2";"zd-missing";"zd1"]=Resp.Int 0L && Store.exec ["EXISTS";"zdd"]=Resp.Int 0L && ignore (Store.exec ["SET";"zdd";"v"]) = () && Store.exec ["ZDIFFSTORE";"zdd";"2";"zd1";"zd2"]=Resp.Int 2L && Store.exec ["TYPE";"zdd"]=Resp.Simple "zset");
check "zdiffstore-errors" ((match Store.exec ["ZDIFFSTORE";"zde";"2";"zd1";"zd-str"] with Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false) && (match Store.exec ["ZDIFFSTORE";"zde";"0"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZDIFFSTORE";"zde";"x";"zd1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZDIFFSTORE";"zde";"2";"zd1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZDIFFSTORE";"zde";"1";"zd1";"extra"] with Resp.Error _ -> true | _ -> false));
check "zunionstore-full" (ignore (Store.exec ["ZADD";"zus1";"1";"a"]); ignore (Store.exec ["ZADD";"zus1";"2";"b"]); ignore (Store.exec ["ZADD";"zus1";"3";"c"]); ignore (Store.exec ["ZADD";"zus2";"10";"b"]); ignore (Store.exec ["ZADD";"zus2";"20";"c"]); ignore (Store.exec ["ZADD";"zus2";"30";"d"]); Store.exec ["ZUNIONSTORE";"zusd";"2";"zus1";"zus2"] = Resp.Int 4L && Store.exec ["ZSCORE";"zusd";"b"] = Resp.Bulk (Some "12") && Store.exec ["ZUNIONSTORE";"zusd";"2";"zus1";"zus2";"WEIGHTS";"2";"0.5"] = Resp.Int 4L && Store.exec ["ZSCORE";"zusd";"a"] = Resp.Bulk (Some "2") && Store.exec ["ZSCORE";"zusd";"b"] = Resp.Bulk (Some "9") && Store.exec ["ZSCORE";"zusd";"d"] = Resp.Bulk (Some "15") && Store.exec ["zunionstore";"zusd";"2";"zus1";"zus2";"aggregate";"min"] = Resp.Int 4L && Store.exec ["ZSCORE";"zusd";"b"] = Resp.Bulk (Some "2") && Store.exec ["ZSCORE";"zusd";"d"] = Resp.Bulk (Some "30") && Store.exec ["ZUNIONSTORE";"zusd";"2";"zus1";"zus2";"AGGREGATE";"MAX"] = Resp.Int 4L && Store.exec ["ZSCORE";"zusd";"b"] = Resp.Bulk (Some "10") && Store.exec ["ZUNIONSTORE";"zus1";"1";"zus1"] = Resp.Int 3L && Store.exec ["ZSCORE";"zus1";"b"] = Resp.Bulk (Some "2") && ignore (Store.exec ["SET";"zusd";"v"]) = () && Store.exec ["ZUNIONSTORE";"zusd";"2";"zus-missing1";"zus-missing2"] = Resp.Int 0L && Store.exec ["EXISTS";"zusd"] = Resp.Int 0L);
check "zunionstore-errors" (ignore (Store.exec ["SET";"zus-str";"v"]); (match Store.exec ["ZUNIONSTORE";"zuse";"2";"zus1";"zus-str"] with Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false) && (match Store.exec ["ZUNIONSTORE";"zuse";"0"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZUNIONSTORE";"zuse";"x";"zus1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZUNIONSTORE";"zuse";"2";"zus1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZUNIONSTORE";"zuse";"1";"zus1";"BOGUS"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZUNIONSTORE";"zuse";"2";"zus1";"zus2";"WEIGHTS";"1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZUNIONSTORE";"zuse";"2";"zus1";"zus2";"WEIGHTS";"1";"x"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["ZUNIONSTORE";"zuse";"2";"zus1";"zus2";"AGGREGATE";"MEDIAN"] with Resp.Error _ -> true | _ -> false));
check "xinfo-stream" (match Store.exec ["XINFO";"STREAM";"xr"] with Resp.Array (Some (_::Resp.Int _::_))->true|_->false);ignore(Store.exec ["SET";"lcs1";"abcde"]);ignore(Store.exec ["SET";"lcs2";"ace"]);check "lcs" (Store.exec ["LCS";"lcs1";"lcs2"]=Resp.Bulk (Some "ace"));check "lcs-len" (Store.exec ["LCS";"lcs1";"lcs2";"LEN"]=Resp.Int 3L);check "lcs-idx" (let r x1 x2 y1 y2 = Resp.Array (Some [Resp.Array (Some [Resp.Int x1;Resp.Int x2]);Resp.Array (Some [Resp.Int y1;Resp.Int y2])]) in Store.exec ["LCS";"lcs1";"lcs2";"IDX"] = Resp.Array (Some [Resp.Bulk (Some "matches");Resp.Array (Some [r 0L 0L 0L 0L;r 2L 2L 1L 1L;r 4L 4L 2L 2L]);Resp.Bulk (Some "len");Resp.Int 3L]));
check "lcs-idx-ranges" (ignore (Store.exec ["SET";"lcs3";"ohmytext"]); ignore (Store.exec ["SET";"lcs4";"mynewtext"]); let r x1 x2 y1 y2 = Resp.Array (Some [Resp.Array (Some [Resp.Int x1;Resp.Int x2]);Resp.Array (Some [Resp.Int y1;Resp.Int y2])]) in Store.exec ["LCS";"lcs3";"lcs4";"IDX"] = Resp.Array (Some [Resp.Bulk (Some "matches");Resp.Array (Some [r 2L 3L 0L 1L;r 4L 7L 5L 8L]);Resp.Bulk (Some "len");Resp.Int 6L]));
check "lcs-idx-withmatchlen" (let r x1 x2 y1 y2 l = Resp.Array (Some [Resp.Array (Some [Resp.Int x1;Resp.Int x2]);Resp.Array (Some [Resp.Int y1;Resp.Int y2]);Resp.Int l]) in Store.exec ["lcs";"lcs3";"lcs4";"idx";"withmatchlen"] = Resp.Array (Some [Resp.Bulk (Some "matches");Resp.Array (Some [r 2L 3L 0L 1L 2L;r 4L 7L 5L 8L 4L]);Resp.Bulk (Some "len");Resp.Int 6L]));
check "lcs-idx-minmatchlen" (let r x1 x2 y1 y2 = Resp.Array (Some [Resp.Array (Some [Resp.Int x1;Resp.Int x2]);Resp.Array (Some [Resp.Int y1;Resp.Int y2])]) in Store.exec ["LCS";"lcs3";"lcs4";"IDX";"MINMATCHLEN";"3"] = Resp.Array (Some [Resp.Bulk (Some "matches");Resp.Array (Some [r 4L 7L 5L 8L]);Resp.Bulk (Some "len");Resp.Int 6L]) && Store.exec ["LCS";"lcs1";"lcs2";"IDX";"MINMATCHLEN";"2";"WITHMATCHLEN"] = Resp.Array (Some [Resp.Bulk (Some "matches");Resp.Array (Some []);Resp.Bulk (Some "len");Resp.Int 3L]));
check "lcs-missing" (Store.exec ["LCS";"lcs-missing1";"lcs-missing2"] = Resp.Bulk (Some "") && Store.exec ["LCS";"lcs-missing1";"lcs2";"LEN"] = Resp.Int 0L && Store.exec ["LCS";"lcs-missing1";"lcs2";"IDX"] = Resp.Array (Some [Resp.Bulk (Some "matches");Resp.Array (Some []);Resp.Bulk (Some "len");Resp.Int 0L]));
check "lcs-errors" (ignore (Store.exec ["LPUSH";"lcs-list";"v"]); (match Store.exec ["LCS";"lcs-list";"lcs2"] with Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false) && (match Store.exec ["LCS";"lcs1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["LCS";"lcs1";"lcs2";"BOGUS"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["LCS";"lcs1";"lcs2";"LEN";"IDX"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["LCS";"lcs1";"lcs2";"WITHMATCHLEN"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["LCS";"lcs1";"lcs2";"MINMATCHLEN";"2"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["LCS";"lcs1";"lcs2";"IDX";"MINMATCHLEN"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["LCS";"lcs1";"lcs2";"IDX";"MINMATCHLEN";"x"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["LCS";"lcs1";"lcs2";"IDX";"MINMATCHLEN";"-1"] with Resp.Error _ -> true | _ -> false));
ignore(Store.exec ["RPUSH";"sortl";"b";"a";"c"]);check "sort" (Store.exec ["SORT";"sortl";"ALPHA"]=Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c")]));ignore(Store.exec ["RPUSH";"sortn";"10";"2";"1"]);check "sort-numeric" (Store.exec ["SORT";"sortn"]=Resp.Array (Some [Resp.Bulk (Some "1");Resp.Bulk (Some "2");Resp.Bulk (Some "10")]));check "sort-zset" (match Store.exec ["SORT";"zud";"ALPHA"] with Resp.Array (Some xs)->List.length xs=3|_->false);check "sort-limit" (Store.exec ["SORT";"sortn";"LIMIT";"1";"1"]=Resp.Array (Some [Resp.Bulk (Some "2")]));check "sort-store" (Store.exec ["SORT";"sortn";"STORE";"sortdst"]=Resp.Int 3L);check "sort-by" (match Store.exec ["SORT";"sortn";"BY";"nosort"] with Resp.Array (Some xs)->List.length xs=3|_->false);check "sort-by-pattern" (ignore (Store.exec ["RPUSH";"sortids";"1";"2";"3"]); ignore (Store.exec ["SET";"weight_1";"30"]); ignore (Store.exec ["SET";"weight_2";"10"]); ignore (Store.exec ["SET";"weight_3";"20"]); Store.exec ["SORT";"sortids";"BY";"weight_*"] = Resp.Array (Some [Resp.Bulk (Some "2");Resp.Bulk (Some "3");Resp.Bulk (Some "1")]) && Store.exec ["SORT";"sortids";"BY";"weight_*";"DESC"] = Resp.Array (Some [Resp.Bulk (Some "1");Resp.Bulk (Some "3");Resp.Bulk (Some "2")]));
check "sort-by-hash-field" (ignore (Store.exec ["HSET";"obj_1";"w";"3"]); ignore (Store.exec ["HSET";"obj_1";"name";"c"]); ignore (Store.exec ["HSET";"obj_2";"w";"1"]); ignore (Store.exec ["HSET";"obj_2";"name";"a"]); ignore (Store.exec ["HSET";"obj_3";"w";"2"]); ignore (Store.exec ["HSET";"obj_3";"name";"b"]); Store.exec ["SORT";"sortids";"BY";"obj_*->w"] = Resp.Array (Some [Resp.Bulk (Some "2");Resp.Bulk (Some "3");Resp.Bulk (Some "1")]));
check "sort-get" (ignore (Store.exec ["SET";"name_2";"two"]); Store.exec ["SORT";"sortids";"BY";"weight_*";"GET";"#";"GET";"obj_*->name";"GET";"name_*"] = Resp.Array (Some [Resp.Bulk (Some "2");Resp.Bulk (Some "a");Resp.Bulk (Some "two");Resp.Bulk (Some "3");Resp.Bulk (Some "b");Resp.Bulk None;Resp.Bulk (Some "1");Resp.Bulk (Some "c");Resp.Bulk None]));
check "sort-by-alpha-missing" (ignore (Store.exec ["RPUSH";"sortwords";"x";"y"]); ignore (Store.exec ["SET";"tag_y";"apple"]); Store.exec ["SORT";"sortwords";"BY";"tag_*";"ALPHA"] = Resp.Array (Some [Resp.Bulk (Some "x");Resp.Bulk (Some "y")]));
check "sort-store-get" (Store.exec ["SORT";"sortids";"BY";"weight_*";"GET";"obj_*->name";"STORE";"sortnames"] = Resp.Int 3L && Store.exec ["LRANGE";"sortnames";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["SORT";"sort-missing";"STORE";"sortnames"] = Resp.Int 0L && Store.exec ["EXISTS";"sortnames"] = Resp.Int 0L);
check "sort-errors" (ignore (Store.exec ["SET";"sortstr";"v"]); (match Store.exec ["SORT";"sortstr"] with Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false) && (match Store.exec ["SORT";"sortl"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["SORT";"sortids";"BY";"obj_*->name"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["SORT";"sortn";"BOGUS"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["SORT";"sortn";"LIMIT";"x";"1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["SORT"] with Resp.Error _ -> true | _ -> false) && Store.exec ["SORT";"sort-missing"] = Resp.Array (Some []));
check "hset-multi" (Store.exec ["HSET";"hm";"a";"1";"b";"2"]=Resp.Int 2L);check "hrandfield" (match Store.exec ["HRANDFIELD";"hm"] with Resp.Bulk (Some _)->true|_->false);check "hrandfield-count" (match Store.exec ["HRANDFIELD";"hm";"2";"WITHVALUES"] with Resp.Array (Some xs)->List.length xs=4|_->false);ignore(Store.exec ["HSET";"hgd";"a";"1"]);check "hgetdel" (Store.exec ["HGETDEL";"hgd";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Bulk (Some "1")]));ignore(Store.exec ["HSET";"hge";"a";"1"]);check "hgetex" (Store.exec ["HGETEX";"hge";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Bulk (Some "1")]));ignore(Store.exec ["HSET";"hge";"b";"2"]);check "hgetex-multi" (Store.exec ["HGETEX";"hge";"FIELDS";"3";"a";"zz";"b"]=Resp.Array (Some [Resp.Bulk (Some "1");Resp.Bulk None;Resp.Bulk (Some "2")]));check "hgetex-missing" (Store.exec ["HGETEX";"hge-nope";"FIELDS";"2";"a";"b"]=Resp.Array (Some [Resp.Bulk None;Resp.Bulk None]));ignore(Store.exec ["SET";"hge-str";"v"]);check "hgetex-wrongtype" (match Store.exec ["HGETEX";"hge-str";"FIELDS";"1";"a"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);check "hsetex" (Store.exec ["HSETEX";"hse";"FIELDS";"1";"a";"1"]=Resp.Int 1L);check "hsetex-multi" (Store.exec ["HSETEX";"hse2";"FIELDS";"2";"a";"1";"b";"2"]=Resp.Int 1L);check "hsetex-fnx" (Store.exec ["HSETEX";"hse2";"FNX";"FIELDS";"1";"a";"9"]=Resp.Int 0L);check "hsetex-fxx" (Store.exec ["HSETEX";"hse2";"FXX";"FIELDS";"1";"zz";"9"]=Resp.Int 0L);check "hsetex-ex" (Store.exec ["HSETEX";"hse-ex";"EX";"100";"FIELDS";"1";"a";"1"]=Resp.Int 1L);check "hsetex-ex-get" (Store.exec ["HGET";"hse-ex";"a"]=Resp.Bulk (Some "1"));check "hsetex-lower" (Store.exec ["HSETEX";"hse-low";"ex";"100";"fields";"1";"a";"1"]=Resp.Int 1L);check "hsetex-badexpire" (match Store.exec ["HSETEX";"hse-ex";"EX";"0";"FIELDS";"1";"a";"1"] with Resp.Error _->true|_->false);ignore(Store.exec ["SET";"hse-str";"v"]);check "hsetex-wt-string" (match Store.exec ["HSETEX";"hse-str";"FIELDS";"1";"a";"1"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);ignore(Store.exec ["LPUSH";"hse-list";"x"]);check "hsetex-wt-list" (match Store.exec ["HSETEX";"hse-list";"FIELDS";"1";"a";"1"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);ignore(Store.exec ["SADD";"hse-set";"x"]);check "hsetex-wt-set" (match Store.exec ["HSETEX";"hse-set";"FIELDS";"1";"a";"1"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);ignore(Store.exec ["ZADD";"hse-zset";"1";"x"]);check "hsetex-wt-zset" (match Store.exec ["HSETEX";"hse-zset";"FIELDS";"1";"a";"1"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);check "hsetex-px" (Store.exec ["HSETEX";"hse-px";"PX";"30";"FIELDS";"1";"a";"1"]=Resp.Int 1L);check "hsetex-px-live" (Store.exec ["HGET";"hse-px";"a"]=Resp.Bulk (Some "1"));Unix.sleepf 0.08;check "hsetex-px-expired" (Store.exec ["HGET";"hse-px";"a"]=Resp.Bulk None);check "hsetex-px-key-gone" (Store.exec ["EXISTS";"hse-px"]=Resp.Int 0L);ignore(Store.exec ["HSETEX";"hse-keep";"PX";"30";"FIELDS";"1";"a";"1"]);ignore(Store.exec ["HSETEX";"hse-keep";"KEEPTTL";"FIELDS";"1";"a";"2"]);Unix.sleepf 0.08;check "hsetex-keepttl-expired" (Store.exec ["HGET";"hse-keep";"a"]=Resp.Bulk None);ignore(Store.exec ["HSETEX";"hse-clear";"PX";"30";"FIELDS";"1";"a";"1"]);ignore(Store.exec ["HSETEX";"hse-clear";"FIELDS";"1";"a";"2"]);Unix.sleepf 0.08;check "hsetex-noopt-clears-ttl" (Store.exec ["HGET";"hse-clear";"a"]=Resp.Bulk (Some "2"));ignore(Store.exec ["HSET";"hex";"a";"1"]);check "hexpire" (Store.exec ["HEXPIRE";"hex";"60";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int 1L]));ignore(Store.exec ["HSET";"hex2";"a";"1";"b";"2"]);check "hexpire-real" (Store.exec ["HEXPIRE";"hex2";"60";"FIELDS";"2";"a";"zz"]=Resp.Array (Some [Resp.Int 1L;Resp.Int (-2L)]));check "hexpire-nx-blocked" (Store.exec ["HEXPIRE";"hex2";"60";"NX";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int 0L]));check "hexpire-xx-ok" (Store.exec ["HEXPIRE";"hex2";"60";"XX";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int 1L]));check "hexpire-xx-none" (Store.exec ["HEXPIRE";"hex2";"60";"XX";"FIELDS";"1";"b"]=Resp.Array (Some [Resp.Int 0L]));check "hexpire-gt-none-fails" (Store.exec ["HEXPIRE";"hex2";"60";"GT";"FIELDS";"1";"b"]=Resp.Array (Some [Resp.Int 0L]));check "hexpire-lt-none-ok" (Store.exec ["HPEXPIRE";"hex2";"60000";"LT";"FIELDS";"1";"b"]=Resp.Array (Some [Resp.Int 1L]));check "hexpire-lt-blocked" (Store.exec ["HEXPIRE";"hex2";"3600";"LT";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int 0L]));check "hexpire-past-deletes" (Store.exec ["HEXPIREAT";"hex2";"1";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int 2L]) && Store.exec ["HGET";"hex2";"a"]=Resp.Bulk None);ignore(Store.exec ["HSET";"hex3";"a";"1"]);check "hpexpireat-past" (Store.exec ["HPEXPIREAT";"hex3";"1000";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int 2L]) && Store.exec ["EXISTS";"hex3"]=Resp.Int 0L);ignore(Store.exec ["HSET";"hex4";"a";"1"]);check "hpexpire-short" (Store.exec ["HPEXPIRE";"hex4";"30";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int 1L]));Unix.sleepf 0.08;check "hpexpire-expired" (Store.exec ["HGET";"hex4";"a"]=Resp.Bulk None && Store.exec ["EXISTS";"hex4"]=Resp.Int 0L);ignore(Store.exec ["SET";"hex-str";"v"]);check "hexpire-wrongtype" (match Store.exec ["HEXPIRE";"hex-str";"60";"FIELDS";"1";"a"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);check "hexpire-missing-key" (Store.exec ["HEXPIRE";"hex-nope";"60";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int (-2L)]));check "hexpire-badtime" (match Store.exec ["HEXPIRE";"hex2";"x";"FIELDS";"1";"b"] with Resp.Error _->true|_->false);check "hexpire-syntax" (match Store.exec ["HEXPIRE";"hex2";"60";"FIELDS";"2";"b"] with Resp.Error _->true|_->false);check "httl" (match Store.exec ["HTTL";"hex";"FIELDS";"1";"a"] with Resp.Array (Some [Resp.Int t])->t>0L&&t<=60L|_->false);check "hpttl" (match Store.exec ["HPTTL";"hex";"FIELDS";"1";"a"] with Resp.Array (Some [Resp.Int t])->t>0L&&t<=60000L|_->false);check "hexpiretime" (match Store.exec ["HEXPIRETIME";"hex";"FIELDS";"1";"a"] with Resp.Array (Some [Resp.Int t])->t>Int64.of_float (Unix.gettimeofday ())|_->false);check "hpexpiretime" (match Store.exec ["HPEXPIRETIME";"hex";"FIELDS";"1";"a"] with Resp.Array (Some [Resp.Int t])->t>Int64.of_float (Unix.gettimeofday ()*.1000.)|_->false);ignore(Store.exec ["HSET";"httl2";"a";"1"]);check "httl-noexpiry" (Store.exec ["HTTL";"httl2";"FIELDS";"2";"a";"zz"]=Resp.Array (Some [Resp.Int (-1L);Resp.Int (-2L)]));check "httl-missing-key" (Store.exec ["HTTL";"httl-nope";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int (-2L)]));check "httl-wrongtype" (match Store.exec ["HTTL";"hex-str";"FIELDS";"1";"a"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);check "httl-syntax" (match Store.exec ["HTTL";"hex";"FIELDS";"2";"a"] with Resp.Error _->true|_->false);check "hpersist" (Store.exec ["HPERSIST";"hex";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int 1L]));check "hpersist-cleared" (Store.exec ["HTTL";"hex";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int (-1L)]));check "hpersist-again" (Store.exec ["HPERSIST";"hex";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int (-1L)]));check "hpersist-missing-field" (Store.exec ["HPERSIST";"hex";"FIELDS";"2";"a";"zz"]=Resp.Array (Some [Resp.Int (-1L);Resp.Int (-2L)]));check "hpersist-missing-key" (Store.exec ["HPERSIST";"hp-nope";"FIELDS";"1";"a"]=Resp.Array (Some [Resp.Int (-2L)]));check "hpersist-wrongtype" (match Store.exec ["HPERSIST";"hex-str";"FIELDS";"1";"a"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);check "hpersist-syntax" (match Store.exec ["HPERSIST";"hex";"FIELDS";"2";"a"] with Resp.Error _->true|_->false);ignore(Store.exec ["HSET";"hp2";"a";"1"]);ignore(Store.exec ["HPEXPIRE";"hp2";"30";"FIELDS";"1";"a"]);check "hpersist-short" (Store.exec ["hpersist";"hp2";"fields";"1";"a"]=Resp.Array (Some [Resp.Int 1L]));Unix.sleepf 0.08;check "hpersist-survives" (Store.exec ["HGET";"hp2";"a"]=Resp.Bulk (Some "1"));check "xsetid" (Store.exec ["XSETID";"xr";"9999999999999-0"]=Resp.Simple "OK");
(* XSETID true setting: last-id/ENTRIESADDED/MAXDELETEDID stored in stream
   metadata, drive XADD and XINFO, with validation. *)
ignore(Store.exec ["XADD";"xs1";"1000-0";"f";"a"]);ignore(Store.exec ["XADD";"xs1";"1001-0";"f";"b"]);
check "xsetid-full" (Store.exec ["XSETID";"xs1";"9999999999999-0";"ENTRIESADDED";"100";"MAXDELETEDID";"500-0"]=Resp.Simple "OK");
check "xsetid-xinfo" (match Store.exec ["XINFO";"STREAM";"xs1"] with Resp.Array (Some [_;Resp.Int 2L;_;Resp.Bulk (Some "9999999999999-0");_;Resp.Bulk (Some "500-0");_;Resp.Int 100L;_;_;_;_])->true|_->false);
check "xsetid-xadd-star" (Store.exec ["XADD";"xs1";"*";"f";"c"]=Resp.Bulk (Some "9999999999999-1"));
check "xsetid-entries-increment" (match Store.exec ["XINFO";"STREAM";"xs1"] with Resp.Array (Some [_;Resp.Int 3L;_;Resp.Bulk (Some "9999999999999-1");_;_;_;Resp.Int 101L;_;_;_;_])->true|_->false);
check "xsetid-xadd-equal-rejected" (match Store.exec ["XADD";"xs1";"9999999999999-1";"f";"d"] with Resp.Error _->true|_->false);
check "xsetid-xadd-smaller-rejected" (match Store.exec ["XADD";"xs1";"2000-0";"f";"d"] with Resp.Error _->true|_->false);
check "xsetid-missing-key" (Store.exec ["XSETID";"xs-nope";"1-0"]=Resp.Error "ERR The XSETID command requires the key to exist");
ignore(Store.exec ["SET";"xs-str";"v"]);
check "xsetid-wrongtype" (match Store.exec ["XSETID";"xs-str";"1-0"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);
check "xsetid-invalid-id" (match Store.exec ["XSETID";"xs1";"abc"] with Resp.Error _->true|_->false);
check "xsetid-syntax" (match Store.exec ["XSETID";"xs1";"9999999999999-9";"BOGUS";"1"] with Resp.Error _->true|_->false);
check "xsetid-duplicate-opt" (match Store.exec ["XSETID";"xs1";"9999999999999-9";"ENTRIESADDED";"200";"entriesadded";"201"] with Resp.Error _->true|_->false);
check "xsetid-entries-too-small" (match Store.exec ["XSETID";"xs1";"9999999999999-9";"ENTRIESADDED";"2"] with Resp.Error _->true|_->false);
check "xsetid-maxdeleted-too-big" (match Store.exec ["XSETID";"xs1";"9999999999999-9";"MAXDELETEDID";"9999999999999-10"] with Resp.Error _->true|_->false);
check "xsetid-below-top" (match Store.exec ["XSETID";"xs1";"1000-0"] with Resp.Error _->true|_->false);
check "xsetid-failed-unchanged" (match Store.exec ["XINFO";"STREAM";"xs1"] with Resp.Array (Some [_;_;_;Resp.Bulk (Some "9999999999999-1");_;Resp.Bulk (Some "500-0");_;Resp.Int 101L;_;_;_;_])->true|_->false);
ignore(Store.exec ["XADD";"xs2";"1000-0";"f";"a"]);ignore(Store.exec ["XDEL";"xs2";"1000-0"]);
check "xdel-maxdeleted" (match Store.exec ["XINFO";"STREAM";"xs2"] with Resp.Array (Some [_;Resp.Int 0L;_;Resp.Bulk (Some "1000-0");_;Resp.Bulk (Some "1000-0");_;Resp.Int 1L;_;Resp.Bulk None;_;Resp.Bulk None])->true|_->false);
check "xsetid-reset" (Store.exec ["XSETID";"xs2";"0-0";"ENTRIESADDED";"0";"MAXDELETEDID";"0-0"]=Resp.Simple "OK");
check "xsetid-reset-xadd" (Store.exec ["XADD";"xs2";"1-0";"f";"b"]=Resp.Bulk (Some "1-0"));
check "xsetid-reset-xinfo" (match Store.exec ["XINFO";"STREAM";"xs2"] with Resp.Array (Some [_;Resp.Int 1L;_;Resp.Bulk (Some "1-0");_;Resp.Bulk (Some "0-0");_;Resp.Int 1L;_;_;_;_])->true|_->false);
ignore(Store.exec ["XADD";"xs3";"1000-0";"f";"a"]);ignore(Store.exec ["XADD";"xs3";"1001-0";"f";"b"]);
check "xsetid-omit-opts" (Store.exec ["xsetid";"xs3";"2000-0"]=Resp.Simple "OK");
check "xsetid-omit-entries-kept" (match Store.exec ["XINFO";"STREAM";"xs3"] with Resp.Array (Some [_;_;_;Resp.Bulk (Some "2000-0");_;_;_;Resp.Int 2L;_;_;_;_])->true|_->false);
check "xsetid-omit-xadd-equal" (match Store.exec ["XADD";"xs3";"2000-0";"f";"c"] with Resp.Error _->true|_->false);
check "xsetid-omit-xadd-next" (Store.exec ["XADD";"xs3";"2000-1";"f";"c"]=Resp.Bulk (Some "2000-1"));
ignore(Store.exec ["XADD";"xs4";"1000-0";"f";"a"]);ignore(Store.exec ["XADD";"xs4";"1001-0";"f";"b"]);ignore(Store.exec ["XADD";"xs4";"1002-0";"f";"c"]);
ignore(Store.exec ["XTRIM";"xs4";"MAXLEN";"1"]);
check "xtrim-maxdeleted" (match Store.exec ["XINFO";"STREAM";"xs4"] with Resp.Array (Some [_;Resp.Int 1L;_;Resp.Bulk (Some "1002-0");_;Resp.Bulk (Some "1001-0");_;Resp.Int 3L;_;_;_;_])->true|_->false);

(* XCLAIM true semantics: PEL ownership, min-idle, FORCE/JUSTID/IDLE/TIME/
   RETRYCOUNT/LASTID, vanished entries, NOGROUP/WRONGTYPE/syntax. *)
ignore (Store.exec ["XADD";"xc";"1000-0";"f";"a"]);
ignore (Store.exec ["XADD";"xc";"1001-0";"f";"b"]);
ignore (Store.exec ["XADD";"xc";"1002-0";"f";"c"]);
check "xgroup-create" (Store.exec ["XGROUP";"CREATE";"xc";"g1";"0"]=Resp.Simple "OK");
check "xgroup-busygroup" (match Store.exec ["XGROUP";"CREATE";"xc";"g1";"0"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="BUSYGROUP"|_->false);
ignore (Store.exec ["XREADGROUP";"GROUP";"g1";"alice";"STREAMS";"xc";">"]);
check "xpending-summary-consumers" (Store.exec ["XPENDING";"xc";"g1"]=
  Resp.Array (Some [Resp.Int 3L;Resp.Bulk (Some "1000-0");Resp.Bulk (Some "1002-0");
    Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "alice");Resp.Int 3L])])]));
check "xpending-extended" (match Store.exec ["XPENDING";"xc";"g1";"-";"+";"10"] with
  Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "1000-0");Resp.Bulk (Some "alice");Resp.Int idle;Resp.Int 1L]);_;_])->idle>=0L&&idle<60000L|_->false);
check "xpending-extended-consumer-filter" (Store.exec ["XPENDING";"xc";"g1";"-";"+";"10";"bob"]=Resp.Array (Some []));
check "xpending-range-count" (match Store.exec ["XPENDING";"xc";"g1";"1001-0";"+";"1"] with
  Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "1001-0");_;_;_])])->true|_->false);
(* min-idle not met: nil element, ownership unchanged *)
check "xclaim-minidle-blocks" (Store.exec ["XCLAIM";"xc";"g1";"bob";"3600000";"1000-0"]=Resp.Array (Some [Resp.Array None]));
check "xclaim-minidle-owner-kept" (match Store.exec ["XPENDING";"xc";"g1";"-";"+";"1"] with
  Resp.Array (Some [Resp.Array (Some [_;Resp.Bulk (Some "alice");_;Resp.Int 1L])])->true|_->false);
(* successful claim transfers ownership, returns entry, bumps delivery count *)
check "xclaim-transfer" (Store.exec ["XCLAIM";"xc";"g1";"bob";"0";"1000-0"]=
  Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "1000-0");Resp.Array (Some [Resp.Bulk (Some "f");Resp.Bulk (Some "a")])])]));
check "xclaim-transfer-pending" (match Store.exec ["XPENDING";"xc";"g1";"-";"+";"10";"bob"] with
  Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "1000-0");Resp.Bulk (Some "bob");_;Resp.Int 2L])])->true|_->false);
(* JUSTID: ids only, delivery count NOT bumped *)
check "xclaim-justid" (Store.exec ["XCLAIM";"xc";"g1";"carol";"0";"1000-0";"JUSTID"]=
  Resp.Array (Some [Resp.Bulk (Some "1000-0")]));
check "xclaim-justid-retry-kept" (match Store.exec ["XPENDING";"xc";"g1";"-";"+";"10";"carol"] with
  Resp.Array (Some [Resp.Array (Some [_;_;_;Resp.Int 2L])])->true|_->false);
check "xclaim-justid-minidle-omits" (Store.exec ["XCLAIM";"xc";"g1";"dave";"3600000";"1000-0";"JUSTID"]=Resp.Array (Some []));
(* IDLE backdates delivery so a later min-idle claim succeeds; idle is visible *)
ignore (Store.exec ["XCLAIM";"xc";"g1";"carol";"0";"1000-0";"IDLE";"5000";"JUSTID"]);
check "xclaim-idle-visible" (match Store.exec ["XPENDING";"xc";"g1";"IDLE";"4000";"-";"+";"10"] with
  Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "1000-0");_;Resp.Int idle;_])])->idle>=5000L|_->false);
check "xclaim-after-idle" (Store.exec ["XCLAIM";"xc";"g1";"dave";"4000";"1000-0";"JUSTID"]=
  Resp.Array (Some [Resp.Bulk (Some "1000-0")]));
(* TIME sets absolute delivery time; RETRYCOUNT sets delivery count *)
ignore (Store.exec ["XCLAIM";"xc";"g1";"dave";"0";"1000-0";"TIME";"1000";"RETRYCOUNT";"7";"JUSTID"]);
check "xclaim-time-retrycount" (match Store.exec ["XPENDING";"xc";"g1";"-";"+";"1"] with
  Resp.Array (Some [Resp.Array (Some [_;Resp.Bulk (Some "dave");Resp.Int idle;Resp.Int 7L])])->idle>1000000000L|_->false);
(* non-pending entry: no claim without FORCE, claim with FORCE creates PEL *)
check "xack-before-force" (Store.exec ["XACK";"xc";"g1";"1001-0"]=Resp.Int 1L);
check "xclaim-nonpending-nil" (Store.exec ["XCLAIM";"xc";"g1";"erin";"0";"1001-0"]=Resp.Array (Some [Resp.Array None]));
check "xclaim-force" (Store.exec ["XCLAIM";"xc";"g1";"erin";"0";"1001-0";"FORCE";"JUSTID"]=
  Resp.Array (Some [Resp.Bulk (Some "1001-0")]));
check "xclaim-force-pending" (match Store.exec ["XPENDING";"xc";"g1";"-";"+";"10";"erin"] with
  Resp.Array (Some [Resp.Array (Some [_;_;_;Resp.Int 0L])])->true|_->false);
(* FORCE on a non-existent entry creates nothing *)
check "xclaim-force-missing" (Store.exec ["XCLAIM";"xc";"g1";"erin";"0";"9999-0";"FORCE";"JUSTID"]=Resp.Array (Some []));
(* vanished (deleted) pending entry: nil + dropped from PEL *)
ignore (Store.exec ["XDEL";"xc";"1002-0"]);
check "xclaim-vanished-nil" (Store.exec ["XCLAIM";"xc";"g1";"erin";"0";"1002-0"]=Resp.Array (Some [Resp.Array None]));
check "xclaim-vanished-dropped" (match Store.exec ["XPENDING";"xc";"g1"] with
  Resp.Array (Some (Resp.Int 2L::_))->true|_->false);
(* LASTID advances group last-delivered-id (visible via XINFO GROUPS), never rewinds *)
ignore (Store.exec ["XCLAIM";"xc";"g1";"erin";"0";"1001-0";"JUSTID";"LASTID";"5000-0"]);
check "xclaim-lastid" (match Store.exec ["XINFO";"GROUPS";"xc"] with
  Resp.Array (Some [Resp.Array (Some [_;_;_;_;_;_;_;Resp.Bulk (Some "5000-0");_;_;_;_])])->true|_->false);
ignore (Store.exec ["XCLAIM";"xc";"g1";"erin";"0";"1001-0";"JUSTID";"LASTID";"4000-0"]);
check "xclaim-lastid-no-rewind" (match Store.exec ["XINFO";"GROUPS";"xc"] with
  Resp.Array (Some [Resp.Array (Some [_;_;_;_;_;_;_;Resp.Bulk (Some "5000-0");_;_;_;_])])->true|_->false);
(* multi-id claim preserves order with nil holes *)
check "xclaim-multi" (Store.exec ["xclaim";"xc";"g1";"frank";"0";"1001-0";"9999-0";"1000-0";"justid"]=
  Resp.Array (Some [Resp.Bulk (Some "1001-0");Resp.Bulk (Some "1000-0")]));
(* errors *)
check "xclaim-nogroup" (match Store.exec ["XCLAIM";"xc";"nope";"c";"0";"1000-0"] with Resp.Error e->String.length e>=7&&String.sub e 0 7="NOGROUP"|_->false);
check "xclaim-nokey" (match Store.exec ["XCLAIM";"xc-nope";"g1";"c";"0";"1000-0"] with Resp.Error e->String.length e>=7&&String.sub e 0 7="NOGROUP"|_->false);
ignore (Store.exec ["SET";"xc-str";"v"]);
check "xclaim-wrongtype" (match Store.exec ["XCLAIM";"xc-str";"g1";"c";"0";"1000-0"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);
check "xclaim-no-ids-syntax" (match Store.exec ["XCLAIM";"xc";"g1";"c";"0";"JUSTID"] with Resp.Error _->true|_->false);
check "xclaim-bad-id" (match Store.exec ["XCLAIM";"xc";"g1";"c";"0";"abc"] with Resp.Error _->true|_->false);
check "xclaim-bad-minidle" (match Store.exec ["XCLAIM";"xc";"g1";"c";"x";"1000-0"] with Resp.Error _->true|_->false);
check "xclaim-negative-minidle" (match Store.exec ["XCLAIM";"xc";"g1";"c";"-1";"1000-0"] with Resp.Error _->true|_->false);
check "xclaim-bad-opt-value" (match Store.exec ["XCLAIM";"xc";"g1";"c";"0";"1000-0";"IDLE"] with Resp.Error _->true|_->false);
check "xclaim-bad-retrycount" (match Store.exec ["XCLAIM";"xc";"g1";"c";"0";"1000-0";"RETRYCOUNT";"-2"] with Resp.Error _->true|_->false);
check "xpending-nogroup" (match Store.exec ["XPENDING";"xc";"nope"] with Resp.Error e->String.length e>=7&&String.sub e 0 7="NOGROUP"|_->false);
(* XAUTOCLAIM true semantics: min-idle gate, COUNT cursor scan, JUSTID
   (no retry bump), ownership transfer, deleted-entry reporting, errors. *)
ignore (Store.exec ["XADD";"xa";"2000-0";"f";"a"]);
ignore (Store.exec ["XADD";"xa";"2001-0";"f";"b"]);
ignore (Store.exec ["XADD";"xa";"2002-0";"f";"c"]);
ignore (Store.exec ["XGROUP";"CREATE";"xa";"g1";"0"]);
ignore (Store.exec ["XREADGROUP";"GROUP";"g1";"alice";"STREAMS";"xa";">"]);
check "xautoclaim-minidle-blocks" (Store.exec ["XAUTOCLAIM";"xa";"g1";"bob";"3600000";"0-0"]=
  Resp.Array (Some [Resp.Bulk (Some "0-0");Resp.Array (Some []);Resp.Array (Some [])]));
check "xautoclaim-minidle-owner-kept" (match Store.exec ["XPENDING";"xa";"g1";"-";"+";"1"] with
  Resp.Array (Some [Resp.Array (Some [_;Resp.Bulk (Some "alice");_;Resp.Int 1L])])->true|_->false);
check "xautoclaim-count-cursor" (Store.exec ["XAUTOCLAIM";"xa";"g1";"bob";"0";"0-0";"COUNT";"1"]=
  Resp.Array (Some [Resp.Bulk (Some "2001-0");
    Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "2000-0");Resp.Array (Some [Resp.Bulk (Some "f");Resp.Bulk (Some "a")])])]);
    Resp.Array (Some [])]));
check "xautoclaim-transfer-retry" (match Store.exec ["XPENDING";"xa";"g1";"-";"+";"10";"bob"] with
  Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "2000-0");Resp.Bulk (Some "bob");_;Resp.Int 2L])])->true|_->false);
check "xautoclaim-justid-from-cursor" (Store.exec ["XAUTOCLAIM";"xa";"g1";"carol";"0";"2001-0";"JUSTID"]=
  Resp.Array (Some [Resp.Bulk (Some "0-0");
    Resp.Array (Some [Resp.Bulk (Some "2001-0");Resp.Bulk (Some "2002-0")]);
    Resp.Array (Some [])]));
check "xautoclaim-justid-retry-kept" (match Store.exec ["XPENDING";"xa";"g1";"-";"+";"10";"carol"] with
  Resp.Array (Some [Resp.Array (Some [_;_;_;Resp.Int 1L]);Resp.Array (Some [_;_;_;Resp.Int 1L])])->true|_->false);
ignore (Store.exec ["XDEL";"xa";"2002-0"]);
check "xautoclaim-deleted-reported" (match Store.exec ["XAUTOCLAIM";"xa";"g1";"dave";"0";"0"] with
  Resp.Array (Some [Resp.Bulk (Some "0-0");Resp.Array (Some [_;_]);
    Resp.Array (Some [Resp.Bulk (Some "2002-0")])])->true|_->false);
check "xautoclaim-deleted-dropped" (match Store.exec ["XPENDING";"xa";"g1"] with
  Resp.Array (Some (Resp.Int 2L::_))->true|_->false);
check "xautoclaim-nogroup" (match Store.exec ["XAUTOCLAIM";"xa";"nope";"c";"0";"0-0"] with Resp.Error e->String.length e>=7&&String.sub e 0 7="NOGROUP"|_->false);
check "xautoclaim-wrongtype" (match Store.exec ["XAUTOCLAIM";"xc-str";"g1";"c";"0";"0-0"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);
check "xautoclaim-bad-count" (match Store.exec ["XAUTOCLAIM";"xa";"g1";"c";"0";"0-0";"COUNT";"0"] with Resp.Error _->true|_->false);
check "xautoclaim-bad-start" (match Store.exec ["XAUTOCLAIM";"xa";"g1";"c";"0";"abc"] with Resp.Error _->true|_->false);
check "xautoclaim-negative-minidle" (match Store.exec ["XAUTOCLAIM";"xa";"g1";"c";"-1";"0-0"] with Resp.Error _->true|_->false);
check "xautoclaim-syntax" (match Store.exec ["XAUTOCLAIM";"xa";"g1";"c";"0";"0-0";"BOGUS"] with Resp.Error _->true|_->false);
(* XGROUP SETID/CREATECONSUMER/DELCONSUMER true semantics (was: OK stub):
   consumer registry independent of PEL, SETID rewind + ENTRIESREAD/lag,
   DELCONSUMER drops that consumer's pending, error paths. *)
ignore (Store.exec ["XADD";"xg2";"3000-0";"f";"a"]);
ignore (Store.exec ["XADD";"xg2";"3001-0";"f";"b"]);
ignore (Store.exec ["XADD";"xg2";"3002-0";"f";"c"]);
check "xgroup-create-entriesread" (Store.exec ["XGROUP";"CREATE";"xg2";"g1";"0";"ENTRIESREAD";"0"]=Resp.Simple "OK");
check "xgroup-create-bad-id" (match Store.exec ["XGROUP";"CREATE";"xg2";"g2";"abc"] with Resp.Error _->true|_->false);
check "xgroup-create-bad-opt" (match Store.exec ["XGROUP";"CREATE";"xg2";"g2";"0";"BOGUS"] with Resp.Error _->true|_->false);
(* CREATECONSUMER: 1 first time, 0 if exists; visible in XINFO GROUPS
   consumers count even with no pending entries *)
check "xgroup-createconsumer" (Store.exec ["XGROUP";"CREATECONSUMER";"xg2";"g1";"alice"]=Resp.Int 1L);
check "xgroup-createconsumer-again" (Store.exec ["XGROUP";"CREATECONSUMER";"xg2";"g1";"alice"]=Resp.Int 0L);
check "xgroup-createconsumer-nogroup" (match Store.exec ["XGROUP";"CREATECONSUMER";"xg2";"nope";"x"] with Resp.Error e->String.length e>=7&&String.sub e 0 7="NOGROUP"|_->false);
check "xinfo-groups-consumers-registry" (match Store.exec ["XINFO";"GROUPS";"xg2"] with
  Resp.Array (Some [Resp.Array (Some [_;_;_;Resp.Int 1L;_;Resp.Int 0L;_;Resp.Bulk (Some "0-0");_;Resp.Int 0L;_;Resp.Int 3L])])->true|_->false);
ignore (Store.exec ["XREADGROUP";"GROUP";"g1";"alice";"STREAMS";"xg2";">"]);
ignore (Store.exec ["XADD";"xg2";"3003-0";"f";"d"]);
(* entries-read advanced by delivery (3), lag = entries-added(4) - 3 *)
check "xinfo-groups-lag-after-read" (match Store.exec ["XINFO";"GROUPS";"xg2"] with
  Resp.Array (Some [Resp.Array (Some [_;_;_;_;_;Resp.Int 3L;_;Resp.Bulk (Some "3002-0");_;Resp.Int 3L;_;Resp.Int 1L])])->true|_->false);
(* SETID $ jumps to top: next XREADGROUP delivers nothing new *)
check "xgroup-setid-dollar" (Store.exec ["XGROUP";"SETID";"xg2";"g1";"$"]=Resp.Simple "OK");
check "xgroup-setid-dollar-nothing-new" (match Store.exec ["XREADGROUP";"GROUP";"g1";"alice";"STREAMS";"xg2";">"] with
  Resp.Array (Some [Resp.Array (Some [_;Resp.Array (Some [])])])->true|_->false);
(* SETID rewind redelivers; ENTRIESREAD sets counter + lag *)
check "xgroup-setid-rewind" (Store.exec ["XGROUP";"SETID";"xg2";"g1";"3000-0";"ENTRIESREAD";"1"]=Resp.Simple "OK");
check "xinfo-groups-setid-entriesread" (match Store.exec ["XINFO";"GROUPS";"xg2"] with
  Resp.Array (Some [Resp.Array (Some [_;_;_;_;_;_;_;Resp.Bulk (Some "3000-0");_;Resp.Int 1L;_;Resp.Int 3L])])->true|_->false);
ignore (Store.exec ["XREADGROUP";"GROUP";"g1";"bob";"STREAMS";"xg2";">"]);
(* redelivery moves 3001/3002 ownership to bob and adds 3003: total 4 *)
check "xpending-after-rewind" (match Store.exec ["XPENDING";"xg2";"g1"] with
  Resp.Array (Some (Resp.Int 4L::_))->true|_->false);
check "xgroup-setid-nogroup" (match Store.exec ["XGROUP";"SETID";"xg2";"nope";"0"] with Resp.Error e->String.length e>=7&&String.sub e 0 7="NOGROUP"|_->false);
check "xgroup-setid-bad-id" (match Store.exec ["XGROUP";"SETID";"xg2";"g1";"abc"] with Resp.Error _->true|_->false);
check "xgroup-setid-bad-entriesread" (match Store.exec ["XGROUP";"SETID";"xg2";"g1";"0";"ENTRIESREAD";"-1"] with Resp.Error _->true|_->false);
check "xgroup-setid-wrongtype" (match Store.exec ["XGROUP";"SETID";"xc-str";"g1";"0"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false);
(* DELCONSUMER returns pending count and drops only that consumer's PEL *)
check "xgroup-delconsumer-count" (Store.exec ["XGROUP";"DELCONSUMER";"xg2";"g1";"bob"]=Resp.Int 3L);
check "xpending-after-delconsumer" (match Store.exec ["XPENDING";"xg2";"g1"] with
  Resp.Array (Some [Resp.Int 1L;_;_;Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "alice");Resp.Int 1L])])])->true|_->false);
check "xgroup-delconsumer-again-zero" (Store.exec ["XGROUP";"DELCONSUMER";"xg2";"g1";"bob"]=Resp.Int 0L);
check "xgroup-createconsumer-after-del" (Store.exec ["XGROUP";"CREATECONSUMER";"xg2";"g1";"bob"]=Resp.Int 1L);
check "xgroup-delconsumer-nogroup" (match Store.exec ["XGROUP";"DELCONSUMER";"xg2";"nope";"bob"] with Resp.Error e->String.length e>=7&&String.sub e 0 7="NOGROUP"|_->false);
check "xgroup-unknown-subcommand" (match Store.exec ["XGROUP";"BOGUS";"xg2";"g1"] with Resp.Error _->true|_->false);
check "xgroup-help" (match Store.exec ["XGROUP";"HELP"] with Resp.Array (Some (_::_))->true|_->false);
check "xgroup-destroy" (Store.exec ["XGROUP";"DESTROY";"xg2";"g1"]=Resp.Int 1L);
check "xgroup-destroy-again" (Store.exec ["XGROUP";"DESTROY";"xg2";"g1"]=Resp.Int 0L);
(* Pub/Sub true registry: per-connection subscription sets, global counts *)
let ps1 = Store.make_conn () and ps2 = Store.make_conn () in
let sub_reply kind name n = Resp.Array (Some [Resp.Bulk (Some kind); Resp.Bulk (Some name); Resp.Int n]) in
check "pubsub-subscribe-multi" (Store.exec_conn ps1 ["SUBSCRIBE";"news";"sports"]
  = Resp.Multi [sub_reply "subscribe" "news" 1L; sub_reply "subscribe" "sports" 2L]);
check "pubsub-subscribe-dup-no-double" (Store.exec_conn ps1 ["SUBSCRIBE";"news"] = sub_reply "subscribe" "news" 2L);
ignore (Store.exec_conn ps2 ["SUBSCRIBE";"news"]);
check "pubsub-psubscribe" (Store.exec_conn ps2 ["PSUBSCRIBE";"n*"] = sub_reply "psubscribe" "n*" 2L);
check "pubsub-numsub" (Store.exec ["PUBSUB";"NUMSUB";"news";"sports";"none"]
  = Resp.Array (Some [Resp.Bulk (Some "news"); Resp.Int 2L; Resp.Bulk (Some "sports"); Resp.Int 1L;
                      Resp.Bulk (Some "none"); Resp.Int 0L]));
check "pubsub-numsub-empty" (Store.exec ["PUBSUB";"NUMSUB"] = Resp.Array (Some []));
check "pubsub-numpat" (Store.exec ["PUBSUB";"NUMPAT"] = Resp.Int 1L);
check "pubsub-channels" (Store.exec ["PUBSUB";"CHANNELS"]
  = Resp.Array (Some [Resp.Bulk (Some "news"); Resp.Bulk (Some "sports")]));
check "pubsub-channels-glob" (Store.exec ["PUBSUB";"CHANNELS";"sp*"]
  = Resp.Array (Some [Resp.Bulk (Some "sports")]));
check "pubsub-channels-glob-q" (Store.exec ["PUBSUB";"CHANNELS";"n?ws"]
  = Resp.Array (Some [Resp.Bulk (Some "news")]));
check "pubsub-publish-receivers" (Store.exec ["PUBLISH";"news";"hello"] = Resp.Int 3L);
check "pubsub-delivery-channel" (Store.drain_conn ps1
  = [Resp.Array (Some [Resp.Bulk (Some "message"); Resp.Bulk (Some "news"); Resp.Bulk (Some "hello")])]);
check "pubsub-delivery-pattern" (Store.drain_conn ps2
  = [Resp.Array (Some [Resp.Bulk (Some "message"); Resp.Bulk (Some "news"); Resp.Bulk (Some "hello")]);
     Resp.Array (Some [Resp.Bulk (Some "pmessage"); Resp.Bulk (Some "n*"); Resp.Bulk (Some "news"); Resp.Bulk (Some "hello")])]);
check "pubsub-publish-one" (Store.exec ["PUBLISH";"sports";"goal"] = Resp.Int 1L);
ignore (Store.drain_conn ps1);
check "pubsub-publish-none" (Store.exec ["PUBLISH";"zzz";"x"] = Resp.Int 0L);
check "pubsub-unsubscribe-one" (Store.exec_conn ps1 ["UNSUBSCRIBE";"sports"] = sub_reply "unsubscribe" "sports" 1L);
check "pubsub-numsub-after-unsub" (Store.exec ["PUBSUB";"NUMSUB";"sports"]
  = Resp.Array (Some [Resp.Bulk (Some "sports"); Resp.Int 0L]));
check "pubsub-channels-after-unsub" (Store.exec ["PUBSUB";"CHANNELS"]
  = Resp.Array (Some [Resp.Bulk (Some "news")]));
check "pubsub-punsubscribe" (Store.exec_conn ps2 ["PUNSUBSCRIBE";"n*"] = sub_reply "punsubscribe" "n*" 1L);
check "pubsub-numpat-after" (Store.exec ["PUBSUB";"NUMPAT"] = Resp.Int 0L);
check "pubsub-unsubscribe-all" (Store.exec_conn ps1 ["UNSUBSCRIBE"] = sub_reply "unsubscribe" "news" 0L);
check "pubsub-unsubscribe-none" (Store.exec_conn ps1 ["UNSUBSCRIBE"]
  = Resp.Array (Some [Resp.Bulk (Some "unsubscribe"); Resp.Bulk None; Resp.Int 0L]));
ignore (Store.exec_conn ps1 ["SUBSCRIBE";"chan1"]);
check "pubsub-channels-class" (Store.exec ["PUBSUB";"CHANNELS";"chan[0-9]"]
  = Resp.Array (Some [Resp.Bulk (Some "chan1")]));
check "pubsub-channels-neg-class" (Store.exec ["PUBSUB";"CHANNELS";"chan[^0-9]"] = Resp.Array (Some []));
ignore (Store.exec_conn ps1 ["UNSUBSCRIBE"]);
ignore (Store.exec_conn ps2 ["UNSUBSCRIBE"]);
check "pubsub-subscribe-arity" (match Store.exec ["SUBSCRIBE"] with Resp.Error _ -> true | _ -> false);
check "pubsub-publish-arity" (match Store.exec ["PUBLISH";"only"] with Resp.Error _ -> true | _ -> false);
check "pubsub-unknown-sub" (match Store.exec ["PUBSUB";"BOGUS"] with Resp.Error _ -> true | _ -> false);
check "pubsub-help" (match Store.exec ["PUBSUB";"HELP"] with Resp.Array (Some (_::_)) -> true | _ -> false);
(* Cross-connection push over real sockets: subscriber stays idle while a
   second connection publishes; the message must arrive unsolicited.  Also
   plain writes are shared across connections, and a disconnected
   subscriber stops counting as a receiver. *)
let xport = 16000 + (Unix.getpid () mod 2000) in
(match Unix.fork () with
 | 0 -> (try Server.serve xport with _ -> ()); exit 0
 | xpid ->
   let connect () =
     let rec try_connect n =
       let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
       try
         Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, xport));
         fd
       with Unix.Unix_error _ ->
         Unix.close fd;
         if n <= 0 then raise (Failure "server did not start");
         Unix.sleepf 0.05; try_connect (n - 1) in
     try_connect 40 in
   let send_cmd fd args =
     let payload =
       Resp.encode (Resp.Array (Some (List.map (fun a -> Resp.Bulk (Some a)) args))) in
     ignore (Unix.write fd (Bytes.of_string payload) 0 (String.length payload)) in
   let recv_until fd needle =
     let buf = Bytes.create 4096 and acc = ref "" in
     let rec loop tries =
       if String.length !acc >= String.length needle
          && (let rec find i =
                i + String.length needle <= String.length !acc
                && (String.sub !acc i (String.length needle) = needle || find (i + 1)) in
              find 0)
       then !acc
       else if tries <= 0 then !acc
       else
         let r, _, _ = Unix.select [fd] [] [] 0.5 in
         if r = [] then loop (tries - 1)
         else begin
           let n = Unix.read fd buf 0 (Bytes.length buf) in
           if n > 0 then acc := !acc ^ Bytes.sub_string buf 0 n;
           loop (tries - 1)
         end in
     loop 10 in
   let contains hay needle =
     let rec find i =
       i + String.length needle <= String.length hay
       && (String.sub hay i (String.length needle) = needle || find (i + 1)) in
     find 0 in
   let sub = connect () and pub = connect () in
   send_cmd sub ["SUBSCRIBE"; "xchan"];
   check "xconn-subscribe-ack"
     (contains (recv_until sub "subscribe") "subscribe");
   send_cmd pub ["PUBLISH"; "xchan"; "hello-x"];
   check "xconn-publish-receivers"
     (contains (recv_until pub ":1\r\n") ":1\r\n");
   (* sub sent nothing since subscribing: this read only succeeds on push *)
   let pushed = recv_until sub "hello-x" in
   check "xconn-push-message" (contains pushed "hello-x");
   check "xconn-push-shape"
     (let needle = "$7\r\nmessage\r\n$5\r\nxchan\r\n$7\r\nhello-x\r\n" in
      String.length pushed >= String.length needle
      && (let rec find i =
            i + String.length needle <= String.length pushed
            && (String.sub pushed i (String.length needle) = needle || find (i + 1)) in
          find 0));
   send_cmd sub ["PSUBSCRIBE"; "x*"];
   ignore (recv_until sub "psubscribe");
   send_cmd pub ["PUBLISH"; "xchan"; "second"];
   ignore (recv_until pub ":2\r\n");
   check "xconn-push-pmessage"
     (contains (recv_until sub "pmessage") "pmessage");
   send_cmd pub ["SET"; "xkey"; "xval"];
   ignore (recv_until pub "+OK\r\n");
   send_cmd sub ["UNSUBSCRIBE"];
   ignore (recv_until sub "unsubscribe");
   send_cmd sub ["PUNSUBSCRIBE"];
   ignore (recv_until sub "punsubscribe");
   send_cmd sub ["GET"; "xkey"];
   check "xconn-shared-store"
     (contains (recv_until sub "xval") "xval");
   (* pipelined commands in one write both get replies *)
   let pipe =
     Resp.encode (Resp.Array (Some [Resp.Bulk (Some "PING")]))
     ^ Resp.encode (Resp.Array (Some [Resp.Bulk (Some "PING")])) in
   ignore (Unix.write pub (Bytes.of_string pipe) 0 (String.length pipe));
   check "xconn-pipelined"
     (contains (recv_until pub "+PONG\r\n+PONG\r\n") "+PONG\r\n+PONG\r\n");
   (* disconnect cleanup: resubscribe, close, publish counts nobody *)
   send_cmd sub ["SUBSCRIBE"; "gone"];
   ignore (recv_until sub "subscribe");
   Unix.close sub;
   Unix.sleepf 0.2;
   send_cmd pub ["PUBLISH"; "gone"; "anyone"];
   check "xconn-disconnect-cleanup"
     (contains (recv_until pub ":0\r\n") ":0\r\n");
   (* inline commands over the socket: plain-text lines, quoted args,
      empty line ignored, unbalanced quotes error, mixed with RESP *)
   let send_raw fd raw =
     ignore (Unix.write fd (Bytes.of_string raw) 0 (String.length raw)) in
   send_raw pub "PING\r\n";
   check "inline-ping" (contains (recv_until pub "+PONG\r\n") "+PONG\r\n");
   send_raw pub "SET ikey \"hello world\"\r\n";
   check "inline-set-dquoted" (contains (recv_until pub "+OK\r\n") "+OK\r\n");
   send_raw pub "GET ikey\n";
   check "inline-get-lf"
     (contains (recv_until pub "$11\r\nhello world\r\n") "$11\r\nhello world\r\n");
   send_raw pub "SET ikey 'it\\'s ok'\r\nGET ikey\r\n";
   check "inline-squoted-escape"
     (contains (recv_until pub "$7\r\nit's ok\r\n") "$7\r\nit's ok\r\n");
   send_raw pub "SET ikey \"a\\x41\\tb\"\r\nGET ikey\r\n";
   check "inline-hex-tab-escape"
     (contains (recv_until pub "$4\r\naA\tb\r\n") "$4\r\naA\tb\r\n");
   send_raw pub "\r\nPING inline-arg\r\n";
   check "inline-empty-line-ignored"
     (contains (recv_until pub "$10\r\ninline-arg\r\n") "$10\r\ninline-arg\r\n");
   send_raw pub "SET ikey \"unterminated\r\n";
   check "inline-unbalanced-quotes"
     (contains (recv_until pub "unbalanced quotes") "unbalanced quotes");
   send_raw pub "PING\r\n";
   ignore (recv_until pub "+PONG\r\n");
   check "inline-after-error-alive" true;
   Unix.close pub;
   Unix.kill xpid Sys.sigkill;
   ignore (Unix.waitpid [] xpid));
check "ping-arg" (Store.exec ["PING";"hi"] = Resp.Bulk (Some "hi"));
check "ping-arity" (match Store.exec ["PING";"a";"b"] with Resp.Error _ -> true | _ -> false);
check "inline-split-basic" (Resp.split_inline "  SET  k   v " = Ok ["SET";"k";"v"]);
check "inline-split-empty" (Resp.split_inline "   " = Ok []);
check "inline-split-dquote" (Resp.split_inline "SET k \"a b\"" = Ok ["SET";"k";"a b"]);
check "inline-split-escapes" (Resp.split_inline "SET k \"a\\nb\\x43\"" = Ok ["SET";"k";"a\nbC"]);
check "inline-split-squote" (Resp.split_inline "SET k 'a\\'b'" = Ok ["SET";"k";"a'b"]);
check "inline-split-squote-backslash" (Resp.split_inline "SET k 'a\\nb'" = Ok ["SET";"k";"a\\nb"]);
check "inline-split-unterminated" (match Resp.split_inline "SET k \"abc" with Result.Error _ -> true | Ok _ -> false);
check "inline-split-junk-after-quote" (match Resp.split_inline "SET k \"a\"b" with Result.Error _ -> true | Ok _ -> false);
check "inline-split-quote-in-token" (match Resp.split_inline "SET k a\"b" with Result.Error _ -> true | Ok _ -> false);
check "subscribed-limit" (let c=Store.make_conn () in ignore (Store.exec_conn c ["SUBSCRIBE";"ch"]); match Store.exec_conn c ["GET";"k"] with Resp.Error _->true|_->false);check "resp3-push" (Resp.encode (Resp.Push [Resp.Bulk (Some "message")])=">1\r\n$7\r\nmessage\r\n");check "hello3" (match Store.exec ["HELLO";"3"] with Resp.Array (Some _)->true|_->false);check "client-id" (Store.exec ["CLIENT";"ID"]=Resp.Int 1L);check "client-name" (ignore (Store.exec ["CLIENT";"SETNAME";"kit"]); Store.exec ["CLIENT";"GETNAME"]=Resp.Bulk (Some "kit"));check "client-name-isolation" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn a ["CLIENT";"SETNAME";"a"]); Store.exec_conn b ["CLIENT";"GETNAME"]=Resp.Bulk None && Store.exec_conn a ["CLIENT";"GETNAME"]=Resp.Bulk (Some "a"));check "client-info" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn a ["CLIENT";"SETNAME";"alice"]); match Store.exec_conn a ["CLIENT";"INFO"], Store.exec_conn a ["CLIENT";"ID"], Store.exec_conn b ["CLIENT";"INFO"], Store.exec_conn b ["CLIENT";"ID"] with Resp.Bulk (Some ia), Resp.Int ida, Resp.Bulk (Some ib), Resp.Int idb -> ida<>idb && has ia (Printf.sprintf "id=%Ld " ida) && has ia "name=alice " && has ia "age=" && has ia "idle=" && has ia "flags=N db=0 sub=0 psub=0 ssub=0 multi=-1" && has ia "user=default" && has ia "resp=2" && has ib (Printf.sprintf "id=%Ld " idb) && has ib "name= age=" | _ -> false);check "client-info-global" (match Store.exec ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> String.length s>20 | _ -> false);check "client-list" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let lines s = List.filter (fun l -> l<>"") (String.split_on_char '\n' s) in let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn a ["CLIENT";"SETNAME";"alice"]); ignore (Store.exec_conn b ["CLIENT";"SETNAME";"bob"]); match Store.exec_conn a ["CLIENT";"ID"], Store.exec_conn b ["CLIENT";"ID"], Store.exec_conn a ["CLIENT";"LIST"] with Resp.Int ida, Resp.Int idb, Resp.Bulk (Some s) -> has s (Printf.sprintf "id=%Ld " ida) && has s "name=alice " && has s (Printf.sprintf "id=%Ld " idb) && has s "name=bob " && List.length (lines s)>=2 && (match Store.exec_conn a ["CLIENT";"LIST";"ID";Int64.to_string ida] with Resp.Bulk (Some one) -> List.length (lines one)=1 && has one "name=alice " | _ -> false) && (match Store.exec ["CLIENT";"LIST"] with Resp.Bulk (Some g) -> has g "name=alice " | _ -> false) && (Store.close_conn b; match Store.exec_conn a ["CLIENT";"LIST"] with Resp.Bulk (Some s2) -> not (has s2 "name=bob ") && has s2 "name=alice " | _ -> false) | _ -> false);check "client-list-type" (let a=Store.make_conn () in ignore (Store.exec_conn a ["SUBSCRIBE";"ch1"]); (match Store.exec ["CLIENT";"LIST";"TYPE";"pubsub"] with Resp.Bulk (Some s) -> String.length s>0 | _ -> false) && (match Store.exec ["CLIENT";"LIST";"TYPE";"bogus"] with Resp.Error _ -> true | _ -> false));check "client-kill-id" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["CLIENT";"SETNAME";"victim"]); match Store.exec_conn b ["CLIENT";"ID"] with Resp.Int idb -> Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string idb]=Resp.Int 1L && (match Store.exec_conn a ["CLIENT";"LIST"] with Resp.Bulk (Some s) -> not (has s "name=victim ") | _ -> false) && (match Store.exec_conn b ["PING"] with Resp.Error _ -> true | _ -> false) && Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string idb]=Resp.Int 0L | _ -> false);check "client-kill-skipme" (let a=Store.make_conn () in match Store.exec_conn a ["CLIENT";"ID"] with Resp.Int ida -> Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string ida]=Resp.Int 0L && Store.exec_conn a ["PING"]=Resp.Simple "PONG" && Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string ida;"SKIPME";"no"]=Resp.Int 1L && (match Store.exec_conn a ["PING"] with Resp.Error _ -> true | _ -> false) | _ -> false);check "client-kill-filters" (let a=Store.make_conn () and b=Store.make_conn () and c=Store.make_conn () in let idb0=Store.exec_conn b ["CLIENT";"ID"] in ignore (Store.exec_conn b ["SUBSCRIBE";"killch"]); match idb0, Store.exec_conn c ["CLIENT";"ID"] with Resp.Int idb, Resp.Int idc -> Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string idc;"TYPE";"pubsub"]=Resp.Int 0L && Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string idc;"USER";"nosuch"]=Resp.Int 0L && Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string idc;"MAXAGE";"100000"]=Resp.Int 0L && Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string idb;"TYPE";"pubsub"]=Resp.Int 1L && Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string idc;"USER";"default"]=Resp.Int 1L | _ -> false);check "client-kill-addr-old-form" (let a=Store.make_conn () and b=Store.make_conn () in Store.set_conn_addr b "127.0.0.1:12345"; (match Store.exec_conn b ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> String.length s>0 | _ -> false) && Store.exec_conn a ["CLIENT";"KILL";"127.0.0.1:12345"]=Resp.Simple "OK" && (match Store.exec_conn a ["CLIENT";"KILL";"127.0.0.1:12345"] with Resp.Error _ -> true | _ -> false) && Store.exec_conn a ["CLIENT";"KILL";"ADDR";"127.0.0.1:12345"]=Resp.Int 0L);check "client-kill-syntax" (let a=Store.make_conn () in (match Store.exec_conn a ["CLIENT";"KILL"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"KILL";"SKIPME";"yes"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"KILL";"TYPE";"bogus"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"KILL";"ID";"notanint"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["CLIENT";"KILL";"ID";"999999"] with Resp.Int 0L -> true | _ -> false));check "client-pause-all-blocks" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn a ["SET";"pk";"pv"]); Store.exec_conn a ["CLIENT";"PAUSE";"300"]=Resp.Simple "OK" && (let t0=Unix.gettimeofday () in Store.exec_conn a ["PING"]=Resp.Simple "PONG" && Unix.gettimeofday ()-.t0<0.15) && (let t0=Unix.gettimeofday () in Store.exec_conn b ["GET";"pk"]=Resp.Bulk (Some "pv") && Unix.gettimeofday ()-.t0>=0.15));
check "client-pause-unpause" (let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["CLIENT";"PAUSE";"5000"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"UNPAUSE"]=Resp.Simple "OK" && (let t0=Unix.gettimeofday () in Store.exec_conn b ["PING"]=Resp.Simple "PONG" && Unix.gettimeofday ()-.t0<0.5) && Store.exec_conn a ["CLIENT";"UNPAUSE"]=Resp.Simple "OK");
check "client-pause-write" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn a ["SET";"wk";"wv"]); Store.exec_conn a ["CLIENT";"PAUSE";"300";"WRITE"]=Resp.Simple "OK" && (let t0=Unix.gettimeofday () in Store.exec_conn b ["GET";"wk"]=Resp.Bulk (Some "wv") && Unix.gettimeofday ()-.t0<0.15) && (let t0=Unix.gettimeofday () in Store.exec_conn b ["SET";"wk";"w2"]=Resp.Simple "OK" && Unix.gettimeofday ()-.t0>=0.1) && Store.exec_conn b ["GET";"wk"]=Resp.Bulk (Some "w2"));
check "client-pause-syntax" (let a=Store.make_conn () and b=Store.make_conn () in (match Store.exec_conn a ["CLIENT";"PAUSE"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"PAUSE";"-1"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"PAUSE";"abc"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"PAUSE";"100";"BOGUS"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"PAUSE";"100";"ALL";"extra"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"UNPAUSE";"extra"] with Resp.Error _ -> true | _ -> false) && (let t0=Unix.gettimeofday () in Store.exec_conn b ["PING"]=Resp.Simple "PONG" && Unix.gettimeofday ()-.t0<0.15));
check "client-pause-global" (let b=Store.make_conn () in Store.exec ["CLIENT";"PAUSE";"5000"]=Resp.Simple "OK" && Store.exec ["CLIENT";"UNPAUSE"]=Resp.Simple "OK" && Store.exec ["CLIENT";"PAUSE";"200"]=Resp.Simple "OK" && (let t0=Unix.gettimeofday () in Store.exec_conn b ["PING"]=Resp.Simple "PONG" && Unix.gettimeofday ()-.t0>=0.08));
check "client-tracking-syntax" (Store.exec ["CLIENT";"TRACKING";"ON"]=Resp.Simple "OK" && (match Store.exec ["CLIENT";"TRACKING";"BAD"] with Resp.Error _->true|_->false) && (let a=Store.make_conn () in (match Store.exec_conn a ["CLIENT";"TRACKING"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"TRACKING";"OFF";"BCAST"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"TRACKING";"ON";"PREFIX";"x:"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"TRACKING";"ON";"OPTIN";"OPTOUT"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"TRACKING";"ON";"BCAST";"OPTIN"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"TRACKING";"ON";"REDIRECT";"999999"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"TRACKING";"ON";"BOGUS"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"CACHING";"YES"] with Resp.Error _->true|_->false)));
check "client-tracking-invalidate" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["SET";"tk1";"v1"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"tk1"]=Resp.Bulk (Some "v1") && ignore (Store.exec_conn b ["SET";"tk1";"v2"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "tk1")])]] && ignore (Store.exec_conn b ["SET";"tk1";"v3"]) = () && Store.drain_conn a=[] && Store.exec_conn a ["GET";"tk1"]=Resp.Bulk (Some "v3") && ignore (Store.exec_conn b ["DEL";"tk1"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "tk1")])]] && Store.exec_conn a ["CLIENT";"TRACKING";"OFF"]=Resp.Simple "OK" && ignore (Store.exec_conn b ["SET";"tk1";"v4"]) = () && Store.drain_conn a=[]);
check "client-tracking-bcast-prefix" (let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["CLIENT";"TRACKING";"ON";"BCAST";"PREFIX";"user:"]=Resp.Simple "OK" && ignore (Store.exec_conn b ["SET";"order:1";"x"]) = () && Store.drain_conn a=[] && ignore (Store.exec_conn b ["SET";"user:1";"x"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "user:1")])]] && ignore (Store.exec_conn b ["SET";"user:1";"y"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "user:1")])]] && Store.exec_conn a ["CLIENT";"TRACKING";"OFF"]=Resp.Simple "OK");
check "client-tracking-redirect" (let a=Store.make_conn () and b=Store.make_conn () and r=Store.make_conn () in match Store.exec_conn r ["CLIENT";"ID"] with Resp.Int rid -> ignore (Store.exec_conn r ["SUBSCRIBE";"__redis__:invalidate"]); ignore (Store.drain_conn r); ignore (Store.exec_conn b ["SET";"rk1";"v1"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON";"REDIRECT";Int64.to_string rid]=Resp.Simple "OK" && Store.exec_conn a ["GET";"rk1"]=Resp.Bulk (Some "v1") && ignore (Store.exec_conn b ["SET";"rk1";"v2"]) = () && Store.drain_conn a=[] && Store.drain_conn r=[Resp.Array (Some [Resp.Bulk (Some "message");Resp.Bulk (Some "__redis__:invalidate");Resp.Array (Some [Resp.Bulk (Some "rk1")])])] | _ -> false);
check "client-tracking-optin" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["SET";"ok1";"v1"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON";"OPTIN"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"ok1"]=Resp.Bulk (Some "v1") && ignore (Store.exec_conn b ["SET";"ok1";"v2"]) = () && Store.drain_conn a=[] && Store.exec_conn a ["CLIENT";"CACHING";"YES"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"ok1"]=Resp.Bulk (Some "v2") && ignore (Store.exec_conn b ["SET";"ok1";"v3"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "ok1")])]]);
check "client-tracking-optout" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["SET";"oo1";"v1"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON";"OPTOUT"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"CACHING";"NO"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"oo1"]=Resp.Bulk (Some "v1") && ignore (Store.exec_conn b ["SET";"oo1";"v2"]) = () && Store.drain_conn a=[] && Store.exec_conn a ["GET";"oo1"]=Resp.Bulk (Some "v2") && ignore (Store.exec_conn b ["SET";"oo1";"v3"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "oo1")])]]);
check "client-tracking-noloop" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["SET";"nk1";"v1"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON";"NOLOOP"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"nk1"]=Resp.Bulk (Some "v1") && Store.exec_conn a ["SET";"nk1";"v2"]=Resp.Simple "OK" && Store.drain_conn a=[] && Store.exec_conn a ["GET";"nk1"]=Resp.Bulk (Some "v2") && ignore (Store.exec_conn b ["SET";"nk1";"v3"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "nk1")])]]);
check "client-tracking-info-flags" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let a=Store.make_conn () in ignore (Store.exec_conn a ["CLIENT";"TRACKING";"ON"]); match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "flags=Nt " | _ -> false);
check "client-tracking-flush" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["SET";"fk1";"v1"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"fk1"]=Resp.Bulk (Some "v1") && Store.exec_conn b ["FLUSHALL"]=Resp.Simple "OK" && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk None])]]);
check "client-tracking-expiry" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["SET";"tek";"v";"PX";"40"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"tek"]=Resp.Bulk (Some "v") && (Unix.sleepf 0.09; Store.exec_conn b ["EXISTS";"tek"]=Resp.Int 0L) && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "tek")])]] && ignore (Store.exec_conn b ["SET";"tek";"v2"]) = () && Store.drain_conn a=[]);
check "client-tracking-bcast-expiry" (let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["CLIENT";"TRACKING";"ON";"BCAST";"PREFIX";"tex:"]=Resp.Simple "OK" && ignore (Store.exec_conn b ["SET";"tex:1";"v";"PX";"40"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "tex:1")])]] && (Unix.sleepf 0.09; Store.exec_conn b ["EXISTS";"tex:1"]=Resp.Int 0L) && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "tex:1")])]] && Store.exec_conn a ["CLIENT";"TRACKING";"OFF"]=Resp.Simple "OK");
check "client-tracking-hexpiry" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["HSETEX";"thk";"PX";"40";"FIELDS";"1";"f";"v"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON"]=Resp.Simple "OK" && Store.exec_conn a ["HGET";"thk";"f"]=Resp.Bulk (Some "v") && (Unix.sleepf 0.09; Store.exec_conn b ["HGET";"thk";"f"]=Resp.Bulk None) && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "thk")])]]);
check "client-tracking-dedupe" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["SET";"tdk";"v1"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"tdk"]=Resp.Bulk (Some "v1") && ignore (Store.exec_conn b ["MSET";"tdk";"v2";"tdk";"v3"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "tdk")])]]);
check "client-tracking-bitfield-write" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["SET";"tbk";"\x00"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"tbk"]=Resp.Bulk (Some "\x00") && ignore (Store.exec_conn b ["BITFIELD";"tbk";"GET";"u8";"0"]) = () && Store.drain_conn a=[] && ignore (Store.exec_conn b ["BITFIELD";"tbk";"SET";"u8";"0";"65"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "tbk")])]]);
check "client-tracking-reset" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let a=Store.make_conn () and b=Store.make_conn () in match Store.exec_conn b ["CLIENT";"ID"] with Resp.Int idb -> ignore (Store.exec_conn b ["SET";"trk";"v1"]); Store.exec_conn a ["CLIENT";"TRACKING";"ON";"REDIRECT";Int64.to_string idb]=Resp.Simple "OK" && Store.exec_conn a ["GET";"trk"]=Resp.Bulk (Some "v1") && Store.exec_conn a ["RESET"]=Resp.Simple "RESET" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "flags=N " && has s "redir=-1 " | _ -> false) && ignore (Store.exec_conn b ["SET";"trk";"v2"]) = () && Store.drain_conn a=[] && Store.drain_conn b=[] | _ -> false);
check "client-no-evict-touch-flags" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["CLIENT";"NO-EVICT";"ON"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"NO-TOUCH";"on"]=Resp.Simple "OK" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "flags=NeT " | _ -> false) && (match Store.exec_conn b ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "flags=N " | _ -> false) && (match Store.exec_conn a ["CLIENT";"LIST"] with Resp.Bulk (Some s) -> has s "flags=NeT " | _ -> false) && Store.exec_conn a ["CLIENT";"NO-EVICT";"OFF"]=Resp.Simple "OK" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "flags=NT " | _ -> false) && Store.exec_conn a ["RESET"]=Resp.Simple "RESET" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "flags=N " | _ -> false));
check "client-no-evict-touch-syntax" (let a=Store.make_conn () in (match Store.exec_conn a ["CLIENT";"NO-EVICT"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"NO-TOUCH";"BAD"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"NO-EVICT";"ON";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["CLIENT";"NO-TOUCH"] with Resp.Error _->true|_->false) && (match Store.exec ["CLIENT";"NO-EVICT";"ON";"extra"] with Resp.Error _->true|_->false) && Store.exec ["CLIENT";"NO-EVICT";"ON"]=Resp.Simple "OK" && Store.exec ["CLIENT";"NO-EVICT";"OFF"]=Resp.Simple "OK");
check "client-no-touch-idletime" (let a=Store.make_conn () in ignore (Store.exec_conn a ["SET";"ntk";"v"]); ignore (Store.exec_conn a ["CLIENT";"NO-TOUCH";"ON"]); Unix.sleepf 1.1; Store.exec_conn a ["GET";"ntk"]=Resp.Bulk (Some "v") && (match Store.exec_conn a ["OBJECT";"IDLETIME";"ntk"] with Resp.Int n -> n>=1L | _ -> false) && Store.exec_conn a ["CLIENT";"NO-TOUCH";"OFF"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"ntk"]=Resp.Bulk (Some "v") && Store.exec_conn a ["OBJECT";"IDLETIME";"ntk"]=Resp.Int 0L && Store.exec_conn a ["OBJECT";"IDLETIME";"ntk-missing"]=Resp.Bulk None);
check "client-setinfo-info" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["CLIENT";"SETINFO";"LIB-NAME";"kitlib"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"SETINFO";"lib-ver";"1.2.3"]=Resp.Simple "OK" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "lib-name=kitlib lib-ver=1.2.3" | _ -> false) && (match Store.exec_conn b ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "lib-name= lib-ver=" && not (has s "kitlib") | _ -> false) && (match Store.exec_conn a ["CLIENT";"LIST"] with Resp.Bulk (Some s) -> has s "lib-name=kitlib lib-ver=1.2.3" | _ -> false) && Store.exec_conn a ["CLIENT";"SETINFO";"LIB-NAME";"other"]=Resp.Simple "OK" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "lib-name=other lib-ver=1.2.3" | _ -> false) && Store.exec_conn a ["RESET"]=Resp.Simple "RESET" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "lib-name= lib-ver=" | _ -> false));
check "client-setinfo-syntax" (let a=Store.make_conn () in (match Store.exec_conn a ["CLIENT";"SETINFO"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"SETINFO";"LIB-NAME"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"SETINFO";"LIB-NAME";"x";"extra"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"SETINFO";"FOO";"x"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"SETINFO";"LIB-NAME";""] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"SETINFO";"LIB-NAME";"a b"] with Resp.Error _->true|_->false) && (match Store.exec ["CLIENT";"SETINFO";"FOO";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["CLIENT";"SETINFO";"LIB-VER";"9";"extra"] with Resp.Error _->true|_->false));
check "client-setinfo-global" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in Store.exec ["CLIENT";"SETINFO";"LIB-NAME";"globallib"]=Resp.Simple "OK" && Store.exec ["CLIENT";"SETINFO";"LIB-VER";"4.5"]=Resp.Simple "OK" && (match Store.exec ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "lib-name=globallib lib-ver=4.5" | _ -> false));check "client-unblock-missing" (Store.exec ["CLIENT";"UNBLOCK";"999999"]=Resp.Int 0L);
check "client-unblock-idle" (let a=Store.make_conn () and b=Store.make_conn () in match Store.exec_conn b ["CLIENT";"ID"] with Resp.Int idb -> Store.exec_conn a ["CLIENT";"UNBLOCK";Int64.to_string idb]=Resp.Int 0L | _ -> false);
check "client-unblock-syntax" (let a=Store.make_conn () in (match Store.exec_conn a ["CLIENT";"UNBLOCK"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"UNBLOCK";"notanint"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"UNBLOCK";"1";"BOGUS"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"UNBLOCK";"1";"TIMEOUT";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["CLIENT";"UNBLOCK"] with Resp.Error _->true|_->false) && (match Store.exec ["CLIENT";"UNBLOCK";"x";"ERROR"] with Resp.Error _->true|_->false));
check "client-unblock-timeout-held" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn a ["SET";"ubk";"ubv"]); match Store.exec_conn b ["CLIENT";"ID"] with Resp.Int idb -> Store.exec_conn a ["CLIENT";"PAUSE";"5000"]=Resp.Simple "OK" && Store.command_held_conn b ["GET";"ubk"] && (match Store.exec_conn a ["CLIENT";"LIST";"ID";Int64.to_string idb] with Resp.Bulk (Some s) -> let rec has i = i+8<=String.length s && (String.sub s i 8="flags=Nb" || has (i+1)) in has 0 | _ -> false) && Store.exec_conn a ["CLIENT";"UNBLOCK";Int64.to_string idb]=Resp.Int 1L && Store.exec_conn a ["CLIENT";"UNBLOCK";Int64.to_string idb]=Resp.Int 0L && not (Store.command_held_conn b ["GET";"ubk"]) && Store.exec_conn b ["GET";"ubk"]=Resp.Bulk (Some "ubv") && Store.command_held_conn b ["GET";"ubk"] && Store.exec_conn a ["CLIENT";"UNPAUSE"]=Resp.Simple "OK" | _ -> false);
check "client-unblock-error-held" (let a=Store.make_conn () and b=Store.make_conn () in match Store.exec_conn b ["CLIENT";"ID"] with Resp.Int idb -> Store.exec_conn a ["CLIENT";"PAUSE";"5000"]=Resp.Simple "OK" && Store.command_held_conn b ["SET";"uberr";"x"] && Store.exec_conn a ["CLIENT";"UNBLOCK";Int64.to_string idb;"error"]=Resp.Int 1L && (match Store.exec_conn b ["SET";"uberr";"x"] with Resp.Error e -> String.length e>=9 && String.sub e 0 9="UNBLOCKED" | _ -> false) && Store.exec_conn a ["CLIENT";"UNPAUSE"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"uberr"]=Resp.Bulk None | _ -> false);
check "client-unblock-wakes-waiter" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn a ["SET";"ubw";"wv"]); match Store.exec_conn b ["CLIENT";"ID"] with Resp.Int idb -> Store.exec_conn a ["CLIENT";"PAUSE";"8000"]=Resp.Simple "OK" && (let result=ref (Resp.Error "pending") in let t0=Unix.gettimeofday () in let th=Thread.create (fun () -> result:=Store.exec_conn b ["GET";"ubw"]) () in Unix.sleepf 0.15; let released=Store.exec_conn a ["CLIENT";"UNBLOCK";Int64.to_string idb;"TIMEOUT"] in Thread.join th; let elapsed=Unix.gettimeofday ()-.t0 in ignore (Store.exec_conn a ["CLIENT";"UNPAUSE"]); released=Resp.Int 1L && !result=Resp.Bulk (Some "wv") && elapsed<3.0) | _ -> false);
check "client-reply-off" (let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["CLIENT";"REPLY";"OFF"]=Resp.NoReply && Resp.encode Resp.NoReply="" && Store.exec_conn a ["SET";"crk";"crv"]=Resp.NoReply && Store.exec_conn b ["GET";"crk"]=Resp.Bulk (Some "crv") && Store.exec_conn a ["PING"]=Resp.NoReply && Store.exec_conn a ["NOSUCHCMD"]=Resp.NoReply && Store.exec_conn a ["CLIENT";"REPLY";"ON"]=Resp.Simple "OK" && Store.exec_conn a ["PING"]=Resp.Simple "PONG");
check "client-reply-skip" (let a=Store.make_conn () in Store.exec_conn a ["CLIENT";"REPLY";"SKIP"]=Resp.Simple "OK" && Store.exec_conn a ["SET";"csk";"csv"]=Resp.NoReply && Store.exec_conn a ["GET";"csk"]=Resp.Bulk (Some "csv") && Store.exec_conn a ["CLIENT";"REPLY";"skip"]=Resp.Simple "OK" && Store.exec_conn a ["NOSUCHCMD"]=Resp.NoReply && Store.exec_conn a ["PING"]=Resp.Simple "PONG" && Store.exec_conn a ["CLIENT";"REPLY";"SKIP"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"REPLY";"ON"]=Resp.NoReply && Store.exec_conn a ["PING"]=Resp.Simple "PONG");
check "client-reply-syntax" (let a=Store.make_conn () in (match Store.exec_conn a ["CLIENT";"REPLY"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"REPLY";"BOGUS"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"REPLY";"ON";"extra"] with Resp.Error _->true|_->false) && Store.exec_conn a ["PING"]=Resp.Simple "PONG" && (match Store.exec ["CLIENT";"REPLY";"BOGUS"] with Resp.Error _->true|_->false));
check "client-reply-isolation-reset" (let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["CLIENT";"REPLY";"OFF"]=Resp.NoReply && Store.exec_conn b ["PING"]=Resp.Simple "PONG" && Store.exec_conn a ["RESET"]=Resp.NoReply && Store.exec_conn a ["PING"]=Resp.Simple "PONG" && Store.exec_conn a ["CLIENT";"REPLY";"SKIP"]=Resp.Simple "OK" && Store.exec_conn a ["RESET"]=Resp.NoReply && Store.exec_conn a ["PING"]=Resp.Simple "PONG");
check "client-reply-global" (Store.exec ["CLIENT";"REPLY";"OFF"]=Resp.NoReply && Store.exec ["SET";"cgk";"cgv"]=Resp.NoReply && Store.exec ["CLIENT";"REPLY";"ON"]=Resp.Simple "OK" && Store.exec ["GET";"cgk"]=Resp.Bulk (Some "cgv") && Store.exec ["CLIENT";"REPLY";"SKIP"]=Resp.Simple "OK" && Store.exec ["PING"]=Resp.NoReply && Store.exec ["PING"]=Resp.Simple "PONG");
check "reply-off-push" (let c=Store.make_conn () in ignore (Store.exec_conn c ["SUBSCRIBE";"ch"]); ignore (Store.drain_conn c); ignore (Store.exec_conn c ["CLIENT";"REPLY";"OFF"]); ignore (Store.exec ["PUBLISH";"ch";"hi"]); Store.drain_conn c=[]);check "client-info-fields" (match Store.exec ["CLIENT";"INFO"] with Resp.Bulk (Some s)->String.length s>50|_->false);check "client-info-watch" (let c=Store.make_conn () in ignore (Store.exec_conn c ["WATCH";"k1";"k2"]); match Store.exec_conn c ["CLIENT";"INFO"] with Resp.Bulk (Some s)->(let rec f i= i+7<=String.length s && (String.sub s i 7="watch=2" || f (i+1)) in f 0)|_->false);check "client-list-fields" (match Store.exec ["CLIENT";"LIST"] with Resp.Bulk (Some s)->String.length s>50|_->false);check "client-list-watch" (let c=Store.make_conn () in ignore (Store.exec_conn c ["WATCH";"k"]); match Store.exec_conn c ["CLIENT";"LIST"] with Resp.Bulk (Some s)->(let rec f i= i+7<=String.length s && (String.sub s i 7="watch=1" || f (i+1)) in f 0)|_->false);check "client-setname-validation" (let a=Store.make_conn () in Store.exec_conn a ["CLIENT";"SETNAME";"alice"]=Resp.Simple "OK" && (match Store.exec_conn a ["CLIENT";"SETNAME"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"SETNAME";"bob";"extra"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"SETNAME";"bad name"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["CLIENT";"SETNAME";"bad\nname"] with Resp.Error _->true|_->false) && Store.exec_conn a ["CLIENT";"GETNAME"]=Resp.Bulk (Some "alice") && Store.exec_conn a ["CLIENT";"SETNAME";""]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"GETNAME"]=Resp.Bulk (Some "") && (match Store.exec ["CLIENT";"SETNAME";"bad name"] with Resp.Error _->true|_->false) && (match Store.exec ["CLIENT";"SETNAME";"x";"extra"] with Resp.Error _->true|_->false) && Store.exec ["CLIENT";"SETNAME";"kit"]=Resp.Simple "OK" && Store.exec ["CLIENT";"GETNAME"]=Resp.Bulk (Some "kit"));check "client-getname-real" (let c=Store.make_conn () and d=Store.make_conn () in Store.exec_conn c ["CLIENT";"GETNAME"]=Resp.Bulk None && Store.exec_conn c ["CLIENT";"SETNAME";"kit"]=Resp.Simple "OK" && Store.exec_conn c ["CLIENT";"GETNAME"]=Resp.Bulk (Some "kit") && Store.exec_conn d ["CLIENT";"GETNAME"]=Resp.Bulk None && (match Store.exec_conn c ["CLIENT";"GETNAME";"extra"] with Resp.Error _->true|_->false) && Store.exec_conn c ["CLIENT";"GETNAME"]=Resp.Bulk (Some "kit") && (match Store.exec ["CLIENT";"GETNAME";"extra"] with Resp.Error _->true|_->false) && Store.exec ["CLIENT";"SETNAME";"kit"]=Resp.Simple "OK" && Store.exec ["CLIENT";"GETNAME"]=Resp.Bulk (Some "kit"));check "client-id-real" (let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["CLIENT";"ID"]=Store.exec_conn a ["CLIENT";"ID"] && Store.exec_conn a ["CLIENT";"ID"]<>Store.exec_conn b ["CLIENT";"ID"] && (match Store.exec_conn a ["CLIENT";"ID";"extra"] with Resp.Error _->true|_->false) && Store.exec ["CLIENT";"ID"]=Resp.Int 1L && (match Store.exec ["CLIENT";"ID";"extra"] with Resp.Error _->true|_->false));check "client-info-real-fields" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["SELECT";"3"]=Resp.Simple "OK" && Store.exec_conn a ["AUTH";"alice";"pw"]=Resp.Simple "OK" && (match Store.exec_conn a ["HELLO";"3"] with Resp.Array (Some _) -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "db=3 " && has s "user=alice " && has s "resp=3 " && has s "redir=-1 " && has s "cmd=client " | _ -> false) && (match Store.exec_conn b ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "db=0 " && has s "user=default " && has s "resp=2 " | _ -> false) && (match Store.exec_conn a ["SELECT";"99"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "db=3 " | _ -> false) && (match Store.exec_conn a ["CLIENT";"INFO";"extra"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["CLIENT";"INFO";"extra"] with Resp.Error _ -> true | _ -> false) && (match Store.exec_conn b ["CLIENT";"ID"] with Resp.Int idb -> Store.exec_conn a ["CLIENT";"TRACKING";"ON";"REDIRECT";Int64.to_string idb]=Resp.Simple "OK" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s (Printf.sprintf "redir=%Ld " idb) | _ -> false) | _ -> false) && Store.exec_conn a ["RESET"]=Resp.Simple "RESET" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "db=0 " && has s "user=default " && has s "resp=2 " | _ -> false));check "client-info-mem" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in (match Store.exec ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "argv-mem=10 " && has s "rbs=65536 " | _ -> false) && (let a=Store.make_conn () and b=Store.make_conn () in Store.exec_conn a ["MULTI"]=Resp.Simple "OK" && Store.exec_conn a ["SET";"mk";String.make 100 'x']=Resp.Simple "QUEUED" && (match Store.exec_conn b ["CLIENT";"LIST"] with Resp.Bulk (Some s) -> has s "multi=1 " && has s "multi-mem=105 " && has s "argv-mem=105 " | _ -> false) && Store.exec_conn a ["DISCARD"]=Resp.Simple "OK") && (let c=Store.make_conn () in ignore (Store.exec_conn c ["SUBSCRIBE";"memch"]); ignore (Store.drain_conn c); ignore (Store.exec ["PUBLISH";"memch";"hello"]); (match Store.exec_conn c ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "argv-mem=10 " && has s "oll=1 " && has s "omem=39 " && has s "tot-mem=49 " | _ -> false) && (ignore (Store.drain_conn c); match Store.exec_conn c ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "oll=0 " && has s "omem=0 " && has s "tot-mem=10 " | _ -> false)));check "client-info-laddr-fd" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in
  (* global pseudo-connection and unattached in-process conn: no socket *)
  (match Store.exec ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "laddr=127.0.0.1:0 fd=-1 " | _ -> false)
  && (let a=Store.make_conn () in match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) -> has s "addr=127.0.0.1:0 laddr=127.0.0.1:0 fd=-1 " | _ -> false)
  (* real TCP socket: laddr is the bound listen address, addr the peer,
     fd the accepted descriptor number *)
  && (let srv=Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
      Unix.setsockopt srv Unix.SO_REUSEADDR true;
      Unix.bind srv (Unix.ADDR_INET (Unix.inet_addr_loopback, 0));
      Unix.listen srv 1;
      let lport=(match Unix.getsockname srv with Unix.ADDR_INET (_,p) -> p | _ -> -1) in
      let cli=Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
      Unix.connect cli (Unix.ADDR_INET (Unix.inet_addr_loopback, lport));
      let cport=(match Unix.getsockname cli with Unix.ADDR_INET (_,p) -> p | _ -> -1) in
      let acc,_=Unix.accept srv in
      let a=Store.make_conn () and b=Store.make_conn () in
      Store.set_conn_socket a acc;
      let ok=(match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some s) ->
                has s (Printf.sprintf "addr=127.0.0.1:%d laddr=127.0.0.1:%d fd=%d " cport lport (Obj.magic acc : int)) | _ -> false)
             && (match Store.exec_conn b ["CLIENT";"LIST"] with Resp.Bulk (Some s) ->
                has s (Printf.sprintf "laddr=127.0.0.1:%d fd=%d " lport (Obj.magic acc : int)) | _ -> false)
             (* KILL LADDR filters on the real laddr *)
             && Store.exec_conn b ["CLIENT";"KILL";"LADDR";"127.0.0.1:1"]=Resp.Int 0L
             && Store.exec_conn b ["CLIENT";"KILL";"LADDR";Printf.sprintf "127.0.0.1:%d" lport]=Resp.Int 1L in
      Unix.close acc; Unix.close cli; Unix.close srv; ok));check "client-kill-real2" (match Store.exec ["CLIENT";"KILL";"ID";"999999"] with Resp.Int 0L->true|_->false);check "client-kill-user-real" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn b ["AUTH";"killuser67967";"pw"]); match Store.exec_conn b ["CLIENT";"ID"] with Resp.Int idb -> Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string idb;"USER";"default"]=Resp.Int 0L && Store.exec_conn b ["PING"]=Resp.Simple "PONG" && Store.exec_conn a ["CLIENT";"KILL";"ID";Int64.to_string idb;"USER";"killuser67967"]=Resp.Int 1L && (match Store.exec_conn b ["PING"] with Resp.Error _ -> true | _ -> false) | _ -> false);check "client-setinfo-real2" (let c=Store.make_conn () in ignore (Store.exec_conn c ["CLIENT";"SETINFO";"LIB-NAME";"kitlib"]); match Store.exec_conn c ["CLIENT";"INFO"] with Resp.Bulk (Some s)->(let rec f i= i+16<=String.length s && (String.sub s i 16="lib-name=kitlib " || f (i+1)) in f 0)|_->false);check "client-no-evict-real" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let c=Store.make_conn () and d=Store.make_conn () in Store.exec_conn c ["CLIENT";"NO-EVICT";"ON"]=Resp.Simple "OK" && (match Store.exec_conn c ["CLIENT";"INFO"] with Resp.Bulk (Some s)->has s "flags=Ne " |_->false) && (match Store.exec_conn d ["CLIENT";"INFO"] with Resp.Bulk (Some s)->has s "flags=N " |_->false) && Store.exec_conn c ["CLIENT";"NO-EVICT";"off"]=Resp.Simple "OK" && (match Store.exec_conn c ["CLIENT";"INFO"] with Resp.Bulk (Some s)->has s "flags=N " && not (has s "flags=Ne") |_->false));check "client-no-touch-real2" (let c=Store.make_conn () in ignore (Store.exec_conn c ["CLIENT";"NO-TOUCH";"ON"]); match Store.exec_conn c ["CLIENT";"INFO"] with Resp.Bulk (Some s)->(let rec f i= i+8<=String.length s && (String.sub s i 8="flags=NT" || f (i+1)) in f 0)|_->false);check "client-pause-tcp-real" (
  (* Server-level CLIENT PAUSE over real TCP: a held client's command is
     buffered (no reply, not executed) until UNPAUSE/expiry, the pausing
     client stays exempt, WRITE mode lets reads through but holds writes.
     Store-level pause semantics are covered by client-pause-* above; this
     covers server.ml's buffering path, previously untested. *)
  let port = 19000 + (Unix.getpid () mod 2000) in
  match Unix.fork () with
  | 0 -> (try Server.serve port with _ -> ()); exit 0
  | pid ->
    let fds = ref [] in
    let cleanup () =
      List.iter (fun fd -> try Unix.close fd with _ -> ()) !fds;
      (try Unix.kill pid Sys.sigkill with _ -> ());
      ignore (Unix.waitpid [] pid) in
    let contains hay needle =
      let rec find i =
        i + String.length needle <= String.length hay
        && (String.sub hay i (String.length needle) = needle || find (i + 1)) in
      find 0 in
    (try
       let connect () =
         let rec try_connect n =
           let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
           try
             Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
             fds := fd :: !fds; fd
           with Unix.Unix_error _ ->
             Unix.close fd;
             if n <= 0 then raise (Failure "pause server did not start");
             Unix.sleepf 0.05; try_connect (n - 1) in
         try_connect 40 in
       let send_cmd fd args =
         let payload =
           Resp.encode (Resp.Array (Some (List.map (fun a -> Resp.Bulk (Some a)) args))) in
         ignore (Unix.write fd (Bytes.of_string payload) 0 (String.length payload)) in
       let recv_until fd needle =
         let buf = Bytes.create 4096 and acc = ref "" in
         let rec loop tries =
           if contains !acc needle then !acc
           else if tries <= 0 then !acc
           else
             let r, _, _ = Unix.select [fd] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else begin
               let n = Unix.read fd buf 0 (Bytes.length buf) in
               if n > 0 then acc := !acc ^ Bytes.sub_string buf 0 n;
               loop (tries - 1)
             end in
         loop 50 in
       let no_reply fd secs =
         let r, _, _ = Unix.select [fd] [] [] secs in r = [] in
       let a = connect () and b = connect () in
       send_cmd a ["SET"; "pausepk"; "pausev"];
       let ok = contains (recv_until a "+OK\r\n") "+OK\r\n" in
       (* ALL: b's PING is held with no reply; owner a still runs *)
       send_cmd a ["CLIENT"; "PAUSE"; "5000"];
       let ok = ok && contains (recv_until a "+OK\r\n") "+OK\r\n" in
       send_cmd b ["PING"];
       let ok = ok && no_reply b 0.3 in
       send_cmd a ["PING"];
       let ok = ok && contains (recv_until a "+PONG\r\n") "+PONG\r\n" in
       (* UNPAUSE releases the buffered command, it is not dropped *)
       send_cmd a ["CLIENT"; "UNPAUSE"];
       let ok = ok && contains (recv_until a "+OK\r\n") "+OK\r\n" in
       let ok = ok && contains (recv_until b "+PONG\r\n") "+PONG\r\n" in
       (* WRITE: b's GET passes, b's SET is held and not yet applied *)
       send_cmd a ["CLIENT"; "PAUSE"; "5000"; "WRITE"];
       let ok = ok && contains (recv_until a "+OK\r\n") "+OK\r\n" in
       send_cmd b ["GET"; "pausepk"];
       let ok = ok && contains (recv_until b "pausev") "pausev" in
       send_cmd b ["SET"; "pausepk"; "v2"];
       let ok = ok && no_reply b 0.3 in
       send_cmd a ["GET"; "pausepk"];
       let ok = ok && contains (recv_until a "pausev") "pausev" in
       send_cmd a ["CLIENT"; "UNPAUSE"];
       let ok = ok && contains (recv_until a "+OK\r\n") "+OK\r\n" in
       let ok = ok && contains (recv_until b "+OK\r\n") "+OK\r\n" in
       send_cmd b ["GET"; "pausepk"];
       let ok = ok && contains (recv_until b "v2") "v2" in
       (* expiry: short pause releases b's PING on its own, after a delay *)
       send_cmd a ["CLIENT"; "PAUSE"; "300"];
       let ok = ok && contains (recv_until a "+OK\r\n") "+OK\r\n" in
       let t0 = Unix.gettimeofday () in
       send_cmd b ["PING"];
       let ok = ok && contains (recv_until b "+PONG\r\n") "+PONG\r\n"
                && Unix.gettimeofday () -. t0 >= 0.15 in
       cleanup (); ok
     with _ -> cleanup (); false));check "client-unpause-real" (let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn a ["SET";"upk";"upv"]); Store.exec_conn a ["CLIENT";"UNPAUSE"]=Resp.Simple "OK" && Store.exec ["client";"unpause"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"PAUSE";"5000"]=Resp.Simple "OK" && Store.command_held_conn b ["GET";"upk"] && (match Store.exec_conn a ["CLIENT";"UNPAUSE";"extra"] with Resp.Error _ -> true | _ -> false) && Store.command_held_conn b ["GET";"upk"] && (let result=ref (Resp.Error "pending") in let t0=Unix.gettimeofday () in let th=Thread.create (fun () -> result:=Store.exec_conn b ["GET";"upk"]) () in Unix.sleepf 0.15; let released=Store.exec_conn a ["client";"unpause"] in Thread.join th; released=Resp.Simple "OK" && !result=Resp.Bulk (Some "upv") && Unix.gettimeofday ()-.t0<3.0) && not (Store.command_held_conn b ["GET";"upk"]) && Store.exec_conn a ["CLIENT";"UNPAUSE"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"PAUSE";"5000";"WRITE"]=Resp.Simple "OK" && Store.command_held_conn b ["SET";"upk";"x"] && not (Store.command_held_conn b ["GET";"upk"]) && Store.exec_conn a ["CLIENT";"UNPAUSE"]=Resp.Simple "OK" && (let t0=Unix.gettimeofday () in Store.exec_conn b ["SET";"upk";"upv2"]=Resp.Simple "OK" && Unix.gettimeofday ()-.t0<0.5) && Store.exec_conn b ["GET";"upk"]=Resp.Bulk (Some "upv2") && Store.exec_conn a ["CLIENT";"PAUSE";"300"]=Resp.Simple "OK" && (let t0=Unix.gettimeofday () in Store.exec_conn b ["PING"]=Resp.Simple "PONG" && Unix.gettimeofday ()-.t0>=0.1) && Store.exec_conn a ["CLIENT";"UNPAUSE"]=Resp.Simple "OK");check "client-caching-mode-errors" (let err r=match r with Resp.Error _->true|_->false in let a=Store.make_conn () and b=Store.make_conn () and c=Store.make_conn () and d=Store.make_conn () in err (Store.exec_conn a ["CLIENT";"CACHING";"YES"]) && Store.exec_conn a ["CLIENT";"TRACKING";"ON"]=Resp.Simple "OK" && err (Store.exec_conn a ["CLIENT";"CACHING";"YES"]) && err (Store.exec_conn a ["CLIENT";"CACHING";"NO"]) && Store.exec_conn b ["CLIENT";"TRACKING";"ON";"OPTIN"]=Resp.Simple "OK" && err (Store.exec_conn b ["CLIENT";"CACHING";"NO"]) && err (Store.exec_conn b ["CLIENT";"CACHING";"MAYBE"]) && err (Store.exec_conn b ["CLIENT";"CACHING";"YES";"extra"]) && err (Store.exec_conn b ["CLIENT";"CACHING"]) && Store.exec_conn b ["client";"caching";"yes"]=Resp.Simple "OK" && Store.exec_conn c ["CLIENT";"TRACKING";"ON";"OPTOUT"]=Resp.Simple "OK" && err (Store.exec_conn c ["CLIENT";"CACHING";"YES"]) && Store.exec_conn c ["client";"caching";"no"]=Resp.Simple "OK" && ignore (Store.exec ["SET";"ckf1";"1"]) = () && Store.exec_conn d ["CLIENT";"TRACKING";"ON";"OPTIN"]=Resp.Simple "OK" && Store.exec_conn d ["CLIENT";"CACHING";"YES"]=Resp.Simple "OK" && err (Store.exec_conn d ["CLIENT";"CACHING";"NO"]) && Store.exec_conn d ["GET";"ckf1"]=Resp.Bulk (Some "1") && ignore (Store.exec ["SET";"ckf1";"2"]) = () && Store.drain_conn d=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "ckf1")])]] && ignore (Store.exec ["SET";"ckf2";"1"]) = () && Store.exec_conn c ["PING"]=Resp.Simple "PONG" && Store.exec_conn c ["GET";"ckf2"]=Resp.Bulk (Some "1") && ignore (Store.exec ["SET";"ckf2";"2"]) = () && Store.drain_conn c=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "ckf2")])]]);
check "client-caching-consume" (let a=Store.make_conn () and c=Store.make_conn () in ignore (Store.exec ["MSET";"cks1";"1";"cks2";"1"]) = () && Store.exec_conn a ["CLIENT";"TRACKING";"ON";"OPTIN"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"CACHING";"YES"]=Resp.Simple "OK" && Store.exec_conn a ["SELECT";"0"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"cks1"]=Resp.Bulk (Some "1") && ignore (Store.exec ["SET";"cks1";"2"]) = () && Store.drain_conn a=[] && Store.exec_conn a ["CLIENT";"CACHING";"YES"]=Resp.Simple "OK" && Store.exec_conn a ["PING"]=Resp.Simple "PONG" && Store.exec_conn a ["GET";"cks1"]=Resp.Bulk (Some "2") && ignore (Store.exec ["SET";"cks1";"3"]) = () && Store.drain_conn a=[] && Store.exec_conn a ["CLIENT";"CACHING";"YES"]=Resp.Simple "OK" && (match Store.exec_conn a ["CLIENT";"INFO"] with Resp.Bulk (Some _)->true|_->false) && Store.exec_conn a ["GET";"cks1"]=Resp.Bulk (Some "3") && ignore (Store.exec ["SET";"cks1";"4"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "cks1")])]] && Store.exec_conn c ["CLIENT";"TRACKING";"ON";"OPTOUT"]=Resp.Simple "OK" && Store.exec_conn c ["CLIENT";"CACHING";"NO"]=Resp.Simple "OK" && Store.exec_conn c ["SELECT";"0"]=Resp.Simple "OK" && Store.exec_conn c ["GET";"cks2"]=Resp.Bulk (Some "1") && ignore (Store.exec ["SET";"cks2";"2"]) = () && Store.drain_conn c=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "cks2")])]]);
check "client-caching-multi" (let a=Store.make_conn () and c=Store.make_conn () in ignore (Store.exec ["MSET";"ckm1";"1";"ckm2";"1";"ckm3";"1";"ckm4";"1";"ckm5";"1";"ckm6";"1"]) = () && Store.exec_conn a ["CLIENT";"TRACKING";"ON";"OPTIN"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"CACHING";"YES"]=Resp.Simple "OK" && Store.exec_conn a ["MULTI"]=Resp.Simple "OK" && Store.exec_conn a ["GET";"ckm1"]=Resp.Simple "QUEUED" && Store.exec_conn a ["GET";"ckm2"]=Resp.Simple "QUEUED" && Store.exec_conn a ["EXEC"]=Resp.Array (Some [Resp.Bulk (Some "1");Resp.Bulk (Some "1")]) && ignore (Store.exec ["SET";"ckm1";"2"]) = () && ignore (Store.exec ["SET";"ckm2";"2"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "ckm1")])];Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "ckm2")])]] && Store.exec_conn a ["GET";"ckm1"]=Resp.Bulk (Some "2") && ignore (Store.exec ["SET";"ckm1";"3"]) = () && Store.drain_conn a=[] && Store.exec_conn a ["MULTI"]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"CACHING";"YES"]=Resp.Simple "QUEUED" && Store.exec_conn a ["GET";"ckm3"]=Resp.Simple "QUEUED" && Store.exec_conn a ["GET";"ckm4"]=Resp.Simple "QUEUED" && Store.exec_conn a ["EXEC"]=Resp.Array (Some [Resp.Simple "OK";Resp.Bulk (Some "1");Resp.Bulk (Some "1")]) && ignore (Store.exec ["SET";"ckm3";"2"]) = () && ignore (Store.exec ["SET";"ckm4";"2"]) = () && Store.drain_conn a=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "ckm3")])];Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "ckm4")])]] && Store.exec_conn c ["CLIENT";"TRACKING";"ON";"OPTOUT"]=Resp.Simple "OK" && Store.exec_conn c ["CLIENT";"CACHING";"NO"]=Resp.Simple "OK" && Store.exec_conn c ["MULTI"]=Resp.Simple "OK" && Store.exec_conn c ["GET";"ckm5"]=Resp.Simple "QUEUED" && Store.exec_conn c ["GET";"ckm6"]=Resp.Simple "QUEUED" && Store.exec_conn c ["EXEC"]=Resp.Array (Some [Resp.Bulk (Some "1");Resp.Bulk (Some "1")]) && ignore (Store.exec ["SET";"ckm5";"2"]) = () && ignore (Store.exec ["SET";"ckm6";"2"]) = () && Store.drain_conn c=[] && Store.exec_conn c ["GET";"ckm5"]=Resp.Bulk (Some "2") && ignore (Store.exec ["SET";"ckm5";"3"]) = () && Store.drain_conn c=[Resp.Push [Resp.Bulk (Some "invalidate");Resp.Array (Some [Resp.Bulk (Some "ckm5")])]]);check "client-getredir-real" (let c=Store.make_conn () in Store.exec_conn c ["CLIENT";"GETREDIR"]=Resp.Int (-1L));check "client-getredir-strong" (let a=Store.make_conn () and b=Store.make_conn () and d=Store.make_conn () in let bid=match Store.exec_conn b ["CLIENT";"ID"] with Resp.Int n->Int64.to_string n|_->"" in Store.exec_conn a ["client";"getredir"]=Resp.Int (-1L) && Store.exec_conn a ["CLIENT";"TRACKING";"ON";"REDIRECT";bid]=Resp.Simple "OK" && Store.exec_conn a ["CLIENT";"GETREDIR"]=Resp.Int (Int64.of_string bid) && Store.exec_conn d ["CLIENT";"GETREDIR"]=Resp.Int (-1L) && (match Store.exec_conn a ["CLIENT";"GETREDIR";"extra"] with Resp.Error _->true|_->false) && Store.exec_conn a ["CLIENT";"GETREDIR"]=Resp.Int (Int64.of_string bid) && Store.exec ["CLIENT";"GETREDIR"]=Resp.Int (-1L) && (match Store.exec ["CLIENT";"GETREDIR";"extra"] with Resp.Error _->true|_->false) && Store.exec_conn a ["RESET"]=Resp.Simple "RESET" && Store.exec_conn a ["CLIENT";"GETREDIR"]=Resp.Int (-1L) && ignore (Store.exec_conn a ["CLIENT";"TRACKING";"ON";"REDIRECT";bid]) = () && Store.exec_conn a ["CLIENT";"GETREDIR"]=Resp.Int (Int64.of_string bid) && (ignore (Store.exec_conn a ["CLIENT";"TRACKING";"OFF"]); Store.exec_conn a ["CLIENT";"GETREDIR"]=Resp.Int (-1L)));check "client-help-real" (match Store.exec ["CLIENT";"HELP"] with Resp.Array (Some l)->List.length l>10|_->false);check "client-help-strong" (let strs r=match r with Resp.Array (Some l)->List.filter_map (function Resp.Bulk (Some s)->Some s|_->None) l|_->[] in let has sub l=List.exists (fun s->let n=String.length s and m=String.length sub in let rec go i=i+m<=n&&(String.sub s i m=sub||go (i+1)) in go 0) l in let g=strs (Store.exec ["CLIENT";"HELP"]) in let c=Store.make_conn () in let pc=strs (Store.exec_conn c ["client";"help"]) in List.length g=18 && g=pc && List.hd g="CLIENT <subcommand> [<arg> ...]. Subcommands are:" && List.for_all (fun k->has k g) ["ID";"INFO";"LIST";"KILL";"SETNAME";"GETNAME";"GETREDIR";"SETINFO";"NO-EVICT";"NO-TOUCH";"PAUSE";"UNPAUSE";"TRACKING";"CACHING";"REPLY";"UNBLOCK";"HELP"] && (match Store.exec ["CLIENT";"HELP";"extra"] with Resp.Error _->true|_->false) && (match Store.exec_conn c ["CLIENT";"HELP";"extra"] with Resp.Error _->true|_->false) && strs (Store.exec_conn c ["CLIENT";"HELP"])=g);check "client-list-type-strong" (let has hay needle = let lh=String.length hay and ln=String.length needle in let rec go i = i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let bulk = function Resp.Bulk (Some s)->s|_->"" in let err = function Resp.Error _->true|_->false in let a=Store.make_conn () and b=Store.make_conn () in ignore (Store.exec_conn a ["CLIENT";"SETNAME";"cltnorm1"]); ignore (Store.exec_conn b ["CLIENT";"SETNAME";"cltpub1"]); ignore (Store.exec_conn b ["SUBSCRIBE";"cltchan"]); let normal=bulk (Store.exec ["CLIENT";"LIST";"TYPE";"normal"]) in let pubsub=bulk (Store.exec ["CLIENT";"LIST";"TYPE";"pubsub"]) in has normal "name=cltnorm1" && not (has normal "name=cltpub1") && has pubsub "name=cltpub1" && not (has pubsub "name=cltnorm1") && Store.exec ["CLIENT";"LIST";"TYPE";"master"]=Resp.Bulk (Some "") && Store.exec ["CLIENT";"LIST";"TYPE";"replica"]=Resp.Bulk (Some "") && has (bulk (Store.exec ["client";"list";"type";"NORMAL"])) "name=cltnorm1" && has (bulk (Store.exec_conn a ["CLIENT";"LIST";"TYPE";"pubsub"])) "name=cltpub1" && err (Store.exec ["CLIENT";"LIST";"TYPE";"bogus"]) && err (Store.exec ["CLIENT";"LIST";"TYPE"]) && err (Store.exec ["CLIENT";"LIST";"junk"]) && (ignore (Store.exec_conn b ["UNSUBSCRIBE";"cltchan"]); let normal2=bulk (Store.exec ["CLIENT";"LIST";"TYPE";"normal"]) in let pubsub2=bulk (Store.exec ["CLIENT";"LIST";"TYPE";"pubsub"]) in has normal2 "name=cltpub1" && not (has pubsub2 "name=cltpub1")));check "client-kill-id-strong" (
  (* CLIENT KILL ID: exact-id kill only. Case-insensitive command/filter,
     subscribed victim's subscriptions are cleaned up (PUBLISH then has no
     receivers on its channel), repeat/nonexistent/zero/negative ids kill
     nobody, malformed forms are syntax errors that kill nobody, and an
     unrelated connection keeps working throughout. *)
  let has hay needle =
    let lh = String.length hay and ln = String.length needle in
    let rec go i = i + ln <= lh && (String.sub hay i ln = needle || go (i + 1)) in
    go 0 in
  let err = function Resp.Error _ -> true | _ -> false in
  let a = Store.make_conn () and b = Store.make_conn () and c = Store.make_conn () in
  ignore (Store.exec_conn b ["CLIENT"; "SETNAME"; "killidvictim"]);
  ignore (Store.exec_conn b ["SUBSCRIBE"; "killidchan"]);
  ignore (Store.exec_conn c ["CLIENT"; "SETNAME"; "killidsurvivor"]);
  match Store.exec_conn b ["CLIENT"; "ID"] with
  | Resp.Int idb ->
    let idbs = Int64.to_string idb in
    (* malformed / no-match forms first: nobody dies *)
    err (Store.exec_conn a ["CLIENT"; "KILL"; "ID"])
    && err (Store.exec_conn a ["CLIENT"; "KILL"; "ID"; "1.5"])
    && err (Store.exec_conn a ["CLIENT"; "KILL"; "ID"; idbs; "junk"])
    && err (Store.exec_conn a ["CLIENT"; "KILL"; "ID"; idbs; "SKIPME"; "maybe"])
    && Store.exec_conn a ["CLIENT"; "KILL"; "ID"; "0"] = Resp.Int 0L
    && Store.exec_conn a ["CLIENT"; "KILL"; "ID"; "-5"] = Resp.Int 0L
    && Store.exec_conn a ["CLIENT"; "KILL"; "ID"; "999999"] = Resp.Int 0L
    && Store.exec_conn b ["PING"] = Resp.Simple "PONG"
    (* the real kill, all-lowercase *)
    && Store.exec_conn a ["client"; "kill"; "id"; idbs] = Resp.Int 1L
    && err (Store.exec_conn b ["PING"])
    && Store.exec_conn a ["PUBLISH"; "killidchan"; "hello"] = Resp.Int 0L
    && (match Store.exec_conn a ["CLIENT"; "LIST"] with
        | Resp.Bulk (Some s) ->
          not (has s "name=killidvictim ") && has s "name=killidsurvivor "
        | _ -> false)
    (* repeat kill of the same id, and survivor unaffected *)
    && Store.exec_conn a ["CLIENT"; "KILL"; "ID"; idbs] = Resp.Int 0L
    && Store.exec_conn c ["PING"] = Resp.Simple "PONG"
    && Store.exec_conn a ["PING"] = Resp.Simple "PONG"
  | _ -> false);
check "client-kill-id-tcp-real" (
  (* Server-level CLIENT KILL ID over real TCP: the victim's socket is
     actually closed by the server (EOF on read), the killer gets :1,
     a repeat kill gets :0, self-kill is skipped by default (SKIPME yes),
     and a third connection is unaffected. Store-level semantics are
     covered by client-kill-* above; this covers server.ml's
     close-killed-connections path for the ID form. *)
  let port = 21000 + (Unix.getpid () mod 2000) in
  match Unix.fork () with
  | 0 -> (try Server.serve port with _ -> ()); exit 0
  | pid ->
    let fds = ref [] in
    let cleanup () =
      List.iter (fun fd -> try Unix.close fd with _ -> ()) !fds;
      (try Unix.kill pid Sys.sigkill with _ -> ());
      ignore (Unix.waitpid [] pid) in
    let contains hay needle =
      let rec find i =
        i + String.length needle <= String.length hay
        && (String.sub hay i (String.length needle) = needle || find (i + 1)) in
      find 0 in
    (try
       let connect () =
         let rec try_connect n =
           let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
           try
             Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
             fds := fd :: !fds; fd
           with Unix.Unix_error _ ->
             Unix.close fd;
             if n <= 0 then raise (Failure "kill server did not start");
             Unix.sleepf 0.05; try_connect (n - 1) in
         try_connect 40 in
       let send_cmd fd args =
         let payload =
           Resp.encode (Resp.Array (Some (List.map (fun a -> Resp.Bulk (Some a)) args))) in
         ignore (Unix.write fd (Bytes.of_string payload) 0 (String.length payload)) in
       let recv_until fd needle =
         let buf = Bytes.create 4096 and acc = ref "" in
         let rec loop tries =
           if contains !acc needle then !acc
           else if tries <= 0 then !acc
           else
             let r, _, _ = Unix.select [fd] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else begin
               let n = Unix.read fd buf 0 (Bytes.length buf) in
               if n > 0 then acc := !acc ^ Bytes.sub_string buf 0 n;
               loop (tries - 1)
             end in
         loop 50 in
       let eof fd =
         let buf = Bytes.create 4096 in
         let rec loop tries =
           if tries <= 0 then false
           else
             let r, _, _ = Unix.select [fd] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else Unix.read fd buf 0 (Bytes.length buf) = 0 in
         loop 50 in
       let a = connect () and b = connect () and c = connect () in
       send_cmd b ["CLIENT"; "ID"];
       let id_reply = recv_until b "\r\n" in
       let idb =
         let digits = String.sub id_reply 1 (String.length id_reply - 3) in
         int_of_string_opt digits in
       (match idb with
        | None -> cleanup (); false
        | Some idb ->
          send_cmd a ["CLIENT"; "KILL"; "ID"; string_of_int idb];
          let ok = contains (recv_until a ":1\r\n") ":1\r\n" in
          let ok = ok && eof b in
          send_cmd a ["CLIENT"; "KILL"; "ID"; string_of_int idb];
          let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
          send_cmd a ["CLIENT"; "ID"];
          let ida_reply = recv_until a "\r\n" in
          let ida = String.sub ida_reply 1 (String.length ida_reply - 3) in
          send_cmd a ["CLIENT"; "KILL"; "ID"; ida];
          let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
          send_cmd a ["PING"];
          let ok = ok && contains (recv_until a "+PONG\r\n") "+PONG\r\n" in
          send_cmd c ["PING"];
          let ok = ok && contains (recv_until c "+PONG\r\n") "+PONG\r\n" in
          cleanup (); ok)
     with _ -> cleanup (); false));
check "client-kill-addr-strong" (
  (* CLIENT KILL ADDR: exact ip:port match only. Malformed forms and
     combined-filter mismatches kill nobody, a subscribed victim's
     subscriptions are cleaned up, two connections sharing one addr are
     both counted, self is skipped by default but not with SKIPME no,
     and an unrelated connection keeps working throughout. *)
  let has hay needle =
    let lh = String.length hay and ln = String.length needle in
    let rec go i = i + ln <= lh && (String.sub hay i ln = needle || go (i + 1)) in
    go 0 in
  let err = function Resp.Error _ -> true | _ -> false in
  let a = Store.make_conn () and b = Store.make_conn ()
  and c = Store.make_conn () and d = Store.make_conn ()
  and e = Store.make_conn () in
  Store.set_conn_addr a "127.0.0.1:48230";
  Store.set_conn_addr b "127.0.0.1:48231";
  Store.set_conn_addr c "127.0.0.1:48232";
  Store.set_conn_addr d "127.0.0.1:48233";
  Store.set_conn_addr e "127.0.0.1:48233";
  ignore (Store.exec_conn b ["CLIENT"; "SETNAME"; "killaddrvictim"]);
  ignore (Store.exec_conn b ["SUBSCRIBE"; "killaddrchan"]);
  ignore (Store.exec_conn c ["CLIENT"; "SETNAME"; "killaddrsurvivor"]);
  match Store.exec_conn c ["CLIENT"; "ID"] with
  | Resp.Int idc ->
    let idcs = Int64.to_string idc in
    err (Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"])
    && err (Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48231"; "junk"])
    && err (Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48231"; "SKIPME"; "maybe"])
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:99999"] = Resp.Int 0L
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48239"] = Resp.Int 0L
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48231"; "TYPE"; "normal"] = Resp.Int 0L
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48231"; "USER"; "nosuch"] = Resp.Int 0L
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48231"; "ID"; idcs] = Resp.Int 0L
    && Store.exec_conn b ["PING"] = Resp.Simple "PONG"
    && Store.exec_conn a ["client"; "kill"; "addr"; "127.0.0.1:48231"] = Resp.Int 1L
    && err (Store.exec_conn b ["PING"])
    && Store.exec_conn a ["PUBLISH"; "killaddrchan"; "hello"] = Resp.Int 0L
    && (match Store.exec_conn a ["CLIENT"; "LIST"] with
        | Resp.Bulk (Some s) ->
          not (has s "name=killaddrvictim ") && has s "name=killaddrsurvivor "
          && has s "addr=127.0.0.1:48232 "
        | _ -> false)
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48231"] = Resp.Int 0L
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48233"] = Resp.Int 2L
    && err (Store.exec_conn d ["PING"]) && err (Store.exec_conn e ["PING"])
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48233"] = Resp.Int 0L
    && Store.exec_conn c ["PING"] = Resp.Simple "PONG"
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48230"] = Resp.Int 0L
    && Store.exec_conn a ["PING"] = Resp.Simple "PONG"
    && Store.exec_conn a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:48230"; "SKIPME"; "no"] = Resp.Int 1L
    && err (Store.exec_conn a ["PING"])
    && Store.exec_conn c ["PING"] = Resp.Simple "PONG"
  | _ -> false);
check "client-kill-addr-tcp-real" (
  (* Server-level CLIENT KILL ADDR over real TCP: the victim's real
     peer addr is read from its CLIENT INFO, a wrong addr kills nobody,
     the exact addr closes the victim's socket (EOF), a repeat gets :0,
     self-kill by own addr is skipped by default, third conn unaffected. *)
  let port = 23500 + (Unix.getpid () mod 1500) in
  match Unix.fork () with
  | 0 -> (try Server.serve port with _ -> ()); exit 0
  | pid ->
    let fds = ref [] in
    let cleanup () =
      List.iter (fun fd -> try Unix.close fd with _ -> ()) !fds;
      (try Unix.kill pid Sys.sigkill with _ -> ());
      ignore (Unix.waitpid [] pid) in
    let contains hay needle =
      let rec find i =
        i + String.length needle <= String.length hay
        && (String.sub hay i (String.length needle) = needle || find (i + 1)) in
      find 0 in
    let index_of hay needle =
      let rec find i =
        if i + String.length needle > String.length hay then -1
        else if String.sub hay i (String.length needle) = needle then i
        else find (i + 1) in
      find 0 in
    (try
       let connect () =
         let rec try_connect n =
           let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
           try
             Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
             fds := fd :: !fds; fd
           with Unix.Unix_error _ ->
             Unix.close fd;
             if n <= 0 then raise (Failure "kill addr server did not start");
             Unix.sleepf 0.05; try_connect (n - 1) in
         try_connect 40 in
       let send_cmd fd args =
         let payload =
           Resp.encode (Resp.Array (Some (List.map (fun a -> Resp.Bulk (Some a)) args))) in
         ignore (Unix.write fd (Bytes.of_string payload) 0 (String.length payload)) in
       let recv_until fd needle =
         let buf = Bytes.create 4096 and acc = ref "" in
         let rec loop tries =
           if contains !acc needle then !acc
           else if tries <= 0 then !acc
           else
             let r, _, _ = Unix.select [fd] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else begin
               let n = Unix.read fd buf 0 (Bytes.length buf) in
               if n > 0 then acc := !acc ^ Bytes.sub_string buf 0 n;
               loop (tries - 1)
             end in
         loop 50 in
       let eof fd =
         let buf = Bytes.create 4096 in
         let rec loop tries =
           if tries <= 0 then false
           else
             let r, _, _ = Unix.select [fd] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else Unix.read fd buf 0 (Bytes.length buf) = 0 in
         loop 50 in
       let peer_addr fd =
         send_cmd fd ["CLIENT"; "INFO"];
         let info = recv_until fd " laddr=" in
         let i = index_of info " addr=" and j = index_of info " laddr=" in
         if i < 0 || j <= i + 6 then None
         else Some (String.sub info (i + 6) (j - i - 6)) in
       let a = connect () and b = connect () and c = connect () in
       (match peer_addr b with
        | None -> cleanup (); false
        | Some baddr ->
          send_cmd a ["CLIENT"; "KILL"; "ADDR"; "127.0.0.1:1"];
          let ok = contains (recv_until a ":0\r\n") ":0\r\n" in
          send_cmd b ["PING"];
          let ok = ok && contains (recv_until b "+PONG\r\n") "+PONG\r\n" in
          send_cmd a ["CLIENT"; "KILL"; "ADDR"; baddr];
          let ok = ok && contains (recv_until a ":1\r\n") ":1\r\n" in
          let ok = ok && eof b in
          send_cmd a ["CLIENT"; "KILL"; "ADDR"; baddr];
          let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
          (match peer_addr a with
           | None -> cleanup (); false
           | Some aaddr ->
             send_cmd a ["CLIENT"; "KILL"; "ADDR"; aaddr];
             let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
             send_cmd a ["PING"];
             let ok = ok && contains (recv_until a "+PONG\r\n") "+PONG\r\n" in
             send_cmd c ["PING"];
             let ok = ok && contains (recv_until c "+PONG\r\n") "+PONG\r\n" in
             cleanup (); ok))
     with _ -> cleanup (); false));

check "client-kill-type-strong" (
  (* CLIENT KILL TYPE: pubsub = subscribed or psubscribed, normal =
     neither (unsubscribe moves a conn back), master/replica match
     nobody. Bare TYPE counts must equal the CLIENT LIST TYPE line
     count (minus self for normal, SKIPME default), combined-filter
     mismatches and syntax errors kill nobody, subscriptions of killed
     pubsub conns are cleaned up, normal survivors keep working. *)
  let has hay needle =
    let lh = String.length hay and ln = String.length needle in
    let rec go i = i + ln <= lh && (String.sub hay i ln = needle || go (i + 1)) in
    go 0 in
  let err = function Resp.Error _ -> true | _ -> false in
  let bulk = function Resp.Bulk (Some s) -> s | _ -> "" in
  let lines s = List.filter (fun l -> l <> "") (String.split_on_char '\n' s) in
  let a = Store.make_conn () and b = Store.make_conn ()
  and c = Store.make_conn () and d = Store.make_conn ()
  and e = Store.make_conn () in
  ignore (Store.exec_conn a [ "CLIENT"; "SETNAME"; "killtypekiller" ]);
  ignore (Store.exec_conn b [ "CLIENT"; "SETNAME"; "killtypepub" ]);
  ignore (Store.exec_conn c [ "CLIENT"; "SETNAME"; "killtypepsub" ]);
  ignore (Store.exec_conn d [ "CLIENT"; "SETNAME"; "killtypenorm" ]);
  ignore (Store.exec_conn e [ "CLIENT"; "SETNAME"; "killtypeback" ]);
  ignore (Store.exec_conn b [ "SUBSCRIBE"; "killtypechan" ]);
  ignore (Store.exec_conn c [ "PSUBSCRIBE"; "killtype*" ]);
  ignore (Store.exec_conn e [ "SUBSCRIBE"; "killtypebackchan" ]);
  ignore (Store.exec_conn e [ "UNSUBSCRIBE"; "killtypebackchan" ]);
  match Store.exec_conn a [ "CLIENT"; "ID" ], Store.exec_conn b [ "CLIENT"; "ID" ],
        Store.exec_conn d [ "CLIENT"; "ID" ], Store.exec_conn e [ "CLIENT"; "ID" ] with
  | Resp.Int ida, Resp.Int idb, Resp.Int idd, Resp.Int ide ->
    let idas = Int64.to_string ida and idbs = Int64.to_string idb
    and idds = Int64.to_string idd and ides = Int64.to_string ide in
    err (Store.exec_conn a [ "CLIENT"; "KILL"; "TYPE"; "bogus" ])
    && err (Store.exec_conn a [ "CLIENT"; "KILL"; "TYPE" ])
    && err (Store.exec_conn a [ "CLIENT"; "KILL"; "TYPE"; "pubsub"; "junk" ])
    && err (Store.exec_conn a [ "CLIENT"; "KILL"; "TYPE"; "pubsub"; "SKIPME"; "maybe" ])
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; idbs; "TYPE"; "normal" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; idds; "TYPE"; "pubsub" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; ides; "TYPE"; "pubsub" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; idbs; "TYPE"; "master" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "TYPE"; "master" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "TYPE"; "replica" ] = Resp.Int 0L
    && has (bulk (Store.exec_conn a [ "CLIENT"; "LIST"; "TYPE"; "pubsub" ])) "name=killtypepub "
    && has (bulk (Store.exec_conn a [ "CLIENT"; "LIST"; "TYPE"; "pubsub" ])) "name=killtypepsub "
    && has (bulk (Store.exec_conn a [ "CLIENT"; "LIST"; "TYPE"; "normal" ])) "name=killtypeback "
    && (let before = List.length (lines (bulk (Store.exec_conn a [ "CLIENT"; "LIST"; "TYPE"; "pubsub" ]))) in
        before >= 2
        && Store.exec_conn a [ "client"; "kill"; "type"; "PUBSUB" ]
           = Resp.Int (Int64.of_int before))
    && err (Store.exec_conn b [ "PING" ]) && err (Store.exec_conn c [ "PING" ])
    && Store.exec_conn a [ "PUBLISH"; "killtypechan"; "hello" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "TYPE"; "pubsub" ] = Resp.Int 0L
    && Store.exec_conn d [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn e [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; idas; "TYPE"; "normal" ] = Resp.Int 0L
    && Store.exec_conn a [ "PING" ] = Resp.Simple "PONG"
    && (let before = List.length (lines (bulk (Store.exec_conn a [ "CLIENT"; "LIST"; "TYPE"; "normal" ]))) in
        before >= 3
        && Store.exec_conn a [ "CLIENT"; "KILL"; "TYPE"; "normal" ]
           = Resp.Int (Int64.of_int (before - 1)))
    && err (Store.exec_conn d [ "PING" ]) && err (Store.exec_conn e [ "PING" ])
    && Store.exec_conn a [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn a [ "CLIENT"; "KILL"; "TYPE"; "normal" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; idas; "TYPE"; "normal"; "SKIPME"; "no" ]
       = Resp.Int 1L
    && err (Store.exec_conn a [ "PING" ])
  | _ -> false);
check "client-kill-type-tcp-real" (
  (* Server-level CLIENT KILL TYPE over real TCP: bogus/master kill
     nobody, TYPE pubsub closes the subscribed victim's socket (EOF)
     and only it, repeat gets :0, TYPE normal then kills the other
     normal conn while the killer is skipped by default. *)
  let port = 25000 + (Unix.getpid () mod 1500) in
  match Unix.fork () with
  | 0 -> (try Server.serve port with _ -> ()); exit 0
  | pid ->
    let fds = ref [] in
    let cleanup () =
      List.iter (fun fd -> try Unix.close fd with _ -> ()) !fds;
      (try Unix.kill pid Sys.sigkill with _ -> ());
      ignore (Unix.waitpid [] pid) in
    let contains hay needle =
      let rec find i =
        i + String.length needle <= String.length hay
        && (String.sub hay i (String.length needle) = needle || find (i + 1)) in
      find 0 in
    (try
       let connect () =
         let rec try_connect n =
           let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
           try
             Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
             fds := fd :: !fds; fd
           with Unix.Unix_error _ ->
             Unix.close fd;
             if n <= 0 then raise (Failure "kill type server did not start");
             Unix.sleepf 0.05; try_connect (n - 1) in
         try_connect 40 in
       let send_cmd fd args =
         let payload =
           Resp.encode (Resp.Array (Some (List.map (fun a -> Resp.Bulk (Some a)) args))) in
         ignore (Unix.write fd (Bytes.of_string payload) 0 (String.length payload)) in
       let recv_until fd needle =
         let buf = Bytes.create 4096 and acc = ref "" in
         let rec loop tries =
           if contains !acc needle then !acc
           else if tries <= 0 then !acc
           else
             let r, _, _ = Unix.select [ fd ] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else begin
               let n = Unix.read fd buf 0 (Bytes.length buf) in
               if n > 0 then acc := !acc ^ Bytes.sub_string buf 0 n;
               loop (tries - 1)
             end in
         loop 50 in
       let eof fd =
         let buf = Bytes.create 4096 in
         let rec loop tries =
           if tries <= 0 then false
           else
             let r, _, _ = Unix.select [ fd ] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else Unix.read fd buf 0 (Bytes.length buf) = 0 in
         loop 50 in
       let a = connect () and b = connect () and c = connect () in
       send_cmd b [ "SUBSCRIBE"; "killtypetcpchan" ];
       let ok = contains (recv_until b "killtypetcpchan") "killtypetcpchan" in
       send_cmd a [ "CLIENT"; "KILL"; "TYPE"; "bogus" ];
       let ok = ok && contains (recv_until a "-ERR") "-ERR" in
       send_cmd a [ "CLIENT"; "KILL"; "TYPE"; "master" ];
       let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
       send_cmd a [ "CLIENT"; "KILL"; "TYPE"; "pubsub" ];
       let ok = ok && contains (recv_until a ":1\r\n") ":1\r\n" in
       let ok = ok && eof b in
       send_cmd a [ "CLIENT"; "KILL"; "TYPE"; "pubsub" ];
       let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
       send_cmd c [ "PING" ];
       let ok = ok && contains (recv_until c "+PONG\r\n") "+PONG\r\n" in
       send_cmd a [ "CLIENT"; "KILL"; "TYPE"; "normal" ];
       let ok = ok && contains (recv_until a ":1\r\n") ":1\r\n" in
       let ok = ok && eof c in
       send_cmd a [ "PING" ];
       let ok = ok && contains (recv_until a "+PONG\r\n") "+PONG\r\n" in
       cleanup (); ok
     with _ -> cleanup (); false));

check "client-kill-user-strong" (
  (* CLIENT KILL USER: exact username match (value case-sensitive,
     keyword case-insensitive), bare USER kills every conn of that
     user incl. a subscribed one (subscription cleaned), syntax
     errors and ID+USER mismatch kill nobody, other users and the
     killer (default SKIPME) survive, SKIPME no self-kill works. *)
  let has hay needle =
    let lh = String.length hay and ln = String.length needle in
    let rec go i = i + ln <= lh && (String.sub hay i ln = needle || go (i + 1)) in
    go 0 in
  let err = function Resp.Error _ -> true | _ -> false in
  let bulk = function Resp.Bulk (Some s) -> s | _ -> "" in
  let a = Store.make_conn () and b = Store.make_conn ()
  and c = Store.make_conn () and d = Store.make_conn ()
  and e = Store.make_conn () and f = Store.make_conn () in
  ignore (Store.exec_conn a [ "CLIENT"; "SETNAME"; "killuserkiller" ]);
  ignore (Store.exec_conn b [ "CLIENT"; "SETNAME"; "killuserb" ]);
  ignore (Store.exec_conn c [ "CLIENT"; "SETNAME"; "killuserc" ]);
  ignore (Store.exec_conn d [ "CLIENT"; "SETNAME"; "killuserd" ]);
  ignore (Store.exec_conn e [ "CLIENT"; "SETNAME"; "killusere" ]);
  ignore (Store.exec_conn f [ "CLIENT"; "SETNAME"; "killuserf" ]);
  ignore (Store.exec_conn b [ "AUTH"; "killuser68282"; "pw" ]);
  ignore (Store.exec_conn c [ "AUTH"; "killuser68282"; "pw" ]);
  ignore (Store.exec_conn d [ "AUTH"; "otheruser68282"; "pw" ]);
  ignore (Store.exec_conn f [ "AUTH"; "killuser68282"; "pw" ]);
  ignore (Store.exec_conn f [ "SUBSCRIBE"; "killuserchan" ]);
  match Store.exec_conn a [ "CLIENT"; "ID" ], Store.exec_conn b [ "CLIENT"; "ID" ],
        Store.exec_conn d [ "CLIENT"; "ID" ] with
  | Resp.Int ida, Resp.Int idb, Resp.Int idd ->
    let idas = Int64.to_string ida and idbs = Int64.to_string idb
    and idds = Int64.to_string idd in
    has (bulk (Store.exec_conn b [ "CLIENT"; "INFO" ])) "user=killuser68282"
    && err (Store.exec_conn a [ "CLIENT"; "KILL"; "USER" ])
    && err (Store.exec_conn a [ "CLIENT"; "KILL"; "USER"; "killuser68282"; "junk" ])
    && err (Store.exec_conn a [ "CLIENT"; "KILL"; "USER"; "killuser68282"; "SKIPME"; "maybe" ])
    && Store.exec_conn a [ "CLIENT"; "KILL"; "USER"; "nosuchuser68282" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "USER"; "KILLUSER68282" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; idbs; "USER"; "default" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; idds; "USER"; "killuser68282" ]
       = Resp.Int 0L
    && Store.exec_conn b [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn d [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn a [ "client"; "kill"; "user"; "killuser68282" ] = Resp.Int 3L
    && err (Store.exec_conn b [ "PING" ]) && err (Store.exec_conn c [ "PING" ])
    && err (Store.exec_conn f [ "PING" ])
    && Store.exec_conn a [ "PUBLISH"; "killuserchan"; "hello" ] = Resp.Int 0L
    && not (has (bulk (Store.exec_conn a [ "CLIENT"; "LIST" ])) "name=killuserb ")
    && Store.exec_conn a [ "CLIENT"; "KILL"; "USER"; "killuser68282" ] = Resp.Int 0L
    && Store.exec_conn d [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn e [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn a [ "CLIENT"; "KILL"; "USER"; "otheruser68282" ] = Resp.Int 1L
    && err (Store.exec_conn d [ "PING" ])
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; idas; "USER"; "default" ]
       = Resp.Int 0L
    && Store.exec_conn a [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn a [ "CLIENT"; "KILL"; "ID"; idas; "USER"; "default";
                           "SKIPME"; "no" ] = Resp.Int 1L
    && err (Store.exec_conn a [ "PING" ])
    && Store.exec_conn e [ "PING" ] = Resp.Simple "PONG"
  | _ -> false);
check "client-kill-user-tcp-real" (
  (* Server-level CLIENT KILL USER over real TCP: nosuch kills
     nobody, USER <authed> closes only that victim's socket (EOF),
     repeat gets :0, syntax error is -ERR, bystander and killer
     stay alive. *)
  let port = 25000 + (Unix.getpid () mod 1500) in
  match Unix.fork () with
  | 0 -> (try Server.serve port with _ -> ()); exit 0
  | pid ->
    let fds = ref [] in
    let cleanup () =
      List.iter (fun fd -> try Unix.close fd with _ -> ()) !fds;
      (try Unix.kill pid Sys.sigkill with _ -> ());
      ignore (Unix.waitpid [] pid) in
    let contains hay needle =
      let rec find i =
        i + String.length needle <= String.length hay
        && (String.sub hay i (String.length needle) = needle || find (i + 1)) in
      find 0 in
    (try
       let connect () =
         let rec try_connect n =
           let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
           try
             Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
             fds := fd :: !fds; fd
           with Unix.Unix_error _ ->
             Unix.close fd;
             if n <= 0 then raise (Failure "kill user server did not start");
             Unix.sleepf 0.05; try_connect (n - 1) in
         try_connect 40 in
       let send_cmd fd args =
         let payload =
           Resp.encode (Resp.Array (Some (List.map (fun a -> Resp.Bulk (Some a)) args))) in
         ignore (Unix.write fd (Bytes.of_string payload) 0 (String.length payload)) in
       let recv_until fd needle =
         let buf = Bytes.create 4096 and acc = ref "" in
         let rec loop tries =
           if contains !acc needle then !acc
           else if tries <= 0 then !acc
           else
             let r, _, _ = Unix.select [ fd ] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else begin
               let n = Unix.read fd buf 0 (Bytes.length buf) in
               if n > 0 then acc := !acc ^ Bytes.sub_string buf 0 n;
               loop (tries - 1)
             end in
         loop 50 in
       let eof fd =
         let buf = Bytes.create 4096 in
         let rec loop tries =
           if tries <= 0 then false
           else
             let r, _, _ = Unix.select [ fd ] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else Unix.read fd buf 0 (Bytes.length buf) = 0 in
         loop 50 in
       let a = connect () and b = connect () and c = connect () in
       send_cmd b [ "AUTH"; "tcpkilluser68282"; "pw" ];
       let ok = contains (recv_until b "+OK\r\n") "+OK\r\n" in
       send_cmd a [ "CLIENT"; "KILL"; "USER"; "nosuchuser68282" ];
       let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
       send_cmd a [ "CLIENT"; "KILL"; "USER" ];
       let ok = ok && contains (recv_until a "-ERR") "-ERR" in
       send_cmd b [ "PING" ];
       let ok = ok && contains (recv_until b "+PONG\r\n") "+PONG\r\n" in
       send_cmd a [ "CLIENT"; "KILL"; "USER"; "tcpkilluser68282" ];
       let ok = ok && contains (recv_until a ":1\r\n") ":1\r\n" in
       let ok = ok && eof b in
       send_cmd a [ "CLIENT"; "KILL"; "USER"; "tcpkilluser68282" ];
       let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
       send_cmd c [ "PING" ];
       let ok = ok && contains (recv_until c "+PONG\r\n") "+PONG\r\n" in
       send_cmd a [ "PING" ];
       let ok = ok && contains (recv_until a "+PONG\r\n") "+PONG\r\n" in
       cleanup (); ok
     with _ -> cleanup (); false));

check "client-kill-laddr-strong" (
  (* CLIENT KILL LADDR: exact local ip:port match only (the listen
     address, not the peer addr). Malformed forms and combined-filter
     mismatches kill nobody, a subscribed victim's subscriptions are
     cleaned up, two connections sharing one laddr are both counted,
     self is skipped by default but not with SKIPME no, and an
     unrelated connection keeps working throughout. *)
  let has hay needle =
    let lh = String.length hay and ln = String.length needle in
    let rec go i = i + ln <= lh && (String.sub hay i ln = needle || go (i + 1)) in
    go 0 in
  let err = function Resp.Error _ -> true | _ -> false in
  let a = Store.make_conn () and b = Store.make_conn ()
  and c = Store.make_conn () and d = Store.make_conn ()
  and e = Store.make_conn () in
  Store.set_conn_local a "127.0.0.1:48240" 40;
  Store.set_conn_local b "127.0.0.1:48241" 41;
  Store.set_conn_local c "127.0.0.1:48242" 42;
  Store.set_conn_local d "127.0.0.1:48243" 43;
  Store.set_conn_local e "127.0.0.1:48243" 44;
  Store.set_conn_addr b "127.0.0.1:58241";
  ignore (Store.exec_conn b [ "CLIENT"; "SETNAME"; "killladdrvictim" ]);
  ignore (Store.exec_conn b [ "SUBSCRIBE"; "killladdrchan" ]);
  ignore (Store.exec_conn c [ "CLIENT"; "SETNAME"; "killladdrsurvivor" ]);
  match Store.exec_conn c [ "CLIENT"; "ID" ] with
  | Resp.Int idc ->
    let idcs = Int64.to_string idc in
    err (Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR" ])
    && err (Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48241"; "junk" ])
    && err (Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48241"; "SKIPME"; "maybe" ])
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:99999" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48249" ] = Resp.Int 0L
    (* peer addr is not the local addr: must not match *)
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:58241" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48241"; "TYPE"; "normal" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48241"; "USER"; "nosuch" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48241"; "ADDR"; "127.0.0.1:1" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48241"; "ID"; idcs ] = Resp.Int 0L
    && Store.exec_conn b [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn a [ "client"; "kill"; "laddr"; "127.0.0.1:48241" ] = Resp.Int 1L
    && err (Store.exec_conn b [ "PING" ])
    && Store.exec_conn a [ "PUBLISH"; "killladdrchan"; "hello" ] = Resp.Int 0L
    && (match Store.exec_conn a [ "CLIENT"; "LIST" ] with
        | Resp.Bulk (Some s) ->
          not (has s "name=killladdrvictim ") && has s "name=killladdrsurvivor "
          && has s "laddr=127.0.0.1:48242 "
        | _ -> false)
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48241" ] = Resp.Int 0L
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48243" ] = Resp.Int 2L
    && err (Store.exec_conn d [ "PING" ]) && err (Store.exec_conn e [ "PING" ])
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48243" ] = Resp.Int 0L
    && Store.exec_conn c [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48240" ] = Resp.Int 0L
    && Store.exec_conn a [ "PING" ] = Resp.Simple "PONG"
    && Store.exec_conn a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:48240"; "SKIPME"; "no" ] = Resp.Int 1L
    && err (Store.exec_conn a [ "PING" ])
    && Store.exec_conn c [ "PING" ] = Resp.Simple "PONG"
  | _ -> false);
check "client-kill-laddr-tcp-real" (
  (* Server-level CLIENT KILL LADDR over real TCP: every connection to
     one listener shares its laddr, so killing the listen addr from
     one conn closes the other two sockets (EOF) but skips self by
     default; a wrong laddr kills nobody and a repeat gets :0. *)
  let port = 26800 + (Unix.getpid () mod 1200) in
  match Unix.fork () with
  | 0 -> (try Server.serve port with _ -> ()); exit 0
  | pid ->
    let fds = ref [] in
    let cleanup () =
      List.iter (fun fd -> try Unix.close fd with _ -> ()) !fds;
      (try Unix.kill pid Sys.sigkill with _ -> ());
      ignore (Unix.waitpid [] pid) in
    let contains hay needle =
      let rec find i =
        i + String.length needle <= String.length hay
        && (String.sub hay i (String.length needle) = needle || find (i + 1)) in
      find 0 in
    let index_of hay needle =
      let rec find i =
        if i + String.length needle > String.length hay then -1
        else if String.sub hay i (String.length needle) = needle then i
        else find (i + 1) in
      find 0 in
    (try
       let connect () =
         let rec try_connect n =
           let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
           try
             Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
             fds := fd :: !fds; fd
           with Unix.Unix_error _ ->
             Unix.close fd;
             if n <= 0 then raise (Failure "kill laddr server did not start");
             Unix.sleepf 0.05; try_connect (n - 1) in
         try_connect 40 in
       let send_cmd fd args =
         let payload =
           Resp.encode (Resp.Array (Some (List.map (fun a -> Resp.Bulk (Some a)) args))) in
         ignore (Unix.write fd (Bytes.of_string payload) 0 (String.length payload)) in
       let recv_until fd needle =
         let buf = Bytes.create 4096 and acc = ref "" in
         let rec loop tries =
           if contains !acc needle then !acc
           else if tries <= 0 then !acc
           else
             let r, _, _ = Unix.select [ fd ] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else begin
               let n = Unix.read fd buf 0 (Bytes.length buf) in
               if n > 0 then acc := !acc ^ Bytes.sub_string buf 0 n;
               loop (tries - 1)
             end in
         loop 50 in
       let eof fd =
         let buf = Bytes.create 4096 in
         let rec loop tries =
           if tries <= 0 then false
           else
             let r, _, _ = Unix.select [ fd ] [] [] 0.1 in
             if r = [] then loop (tries - 1)
             else Unix.read fd buf 0 (Bytes.length buf) = 0 in
         loop 50 in
       let local_addr fd =
         send_cmd fd [ "CLIENT"; "INFO" ];
         let info = recv_until fd " fd=" in
         let i = index_of info " laddr=" and j = index_of info " fd=" in
         if i < 0 || j <= i + 7 then None
         else Some (String.sub info (i + 7) (j - i - 7)) in
       let a = connect () and b = connect () and c = connect () in
       (match local_addr b with
        | None -> cleanup (); false
        | Some bladdr ->
          (* laddr is the listen address all three share *)
          let ok = bladdr = Printf.sprintf "127.0.0.1:%d" port in
          send_cmd a [ "CLIENT"; "KILL"; "LADDR"; "127.0.0.1:1" ];
          let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
          send_cmd b [ "PING" ];
          let ok = ok && contains (recv_until b "+PONG\r\n") "+PONG\r\n" in
          send_cmd c [ "PING" ];
          let ok = ok && contains (recv_until c "+PONG\r\n") "+PONG\r\n" in
          send_cmd a [ "CLIENT"; "KILL"; "LADDR"; bladdr ];
          let ok = ok && contains (recv_until a ":2\r\n") ":2\r\n" in
          let ok = ok && eof b && eof c in
          send_cmd a [ "CLIENT"; "KILL"; "LADDR"; bladdr ];
          let ok = ok && contains (recv_until a ":0\r\n") ":0\r\n" in
          send_cmd a [ "PING" ];
          let ok = ok && contains (recv_until a "+PONG\r\n") "+PONG\r\n" in
          cleanup (); ok)
     with _ -> cleanup (); false));

check "object-encoding-strong" (
  let enc k = Store.exec ["OBJECT";"ENCODING";k] in
  let set k v = ignore (Store.exec ["SET";k;v]) in
  set "oe-int" "12345"; set "oe-neg" "-9223372036854775808";
  set "oe-plus" "+1"; set "oe-zero" "001"; set "oe-negzero" "-0";
  set "oe-hex" "0x10"; set "oe-big" "9223372036854775808";
  set "oe-empty" ""; set "oe-44" (String.make 44 'a');
  set "oe-45" (String.make 45 'a');
  ignore (Store.exec ["HSET";"oe-hash";"f";"v"]);
  ignore (Store.exec ["HSET";"oe-hash-big";"f";String.make 65 'x']);
  ignore (Store.exec ["RPUSH";"oe-list";"a";"b"]);
  ignore (Store.exec ["SADD";"oe-intset";"1";"2";"-3"]);
  ignore (Store.exec ["SADD";"oe-set";"1";"a"]);
  ignore (Store.exec ["ZADD";"oe-zset";"1";"m"]);
  ignore (Store.exec ["ZADD";"oe-zset-big";"1";String.make 65 'm']);
  ignore (Store.exec ["XADD";"oe-stream";"*";"f";"v"]);
  ignore (Store.exec ["PFADD";"oe-hll";"a"]);
  set "oe-exp" "v"; ignore (Store.exec ["PEXPIRE";"oe-exp";"1"]); Unix.sleepf 0.01;
  enc "oe-int"=Resp.Bulk (Some "int") && enc "oe-neg"=Resp.Bulk (Some "int")
  && enc "oe-plus"=Resp.Bulk (Some "embstr") && enc "oe-zero"=Resp.Bulk (Some "embstr")
  && enc "oe-negzero"=Resp.Bulk (Some "embstr") && enc "oe-hex"=Resp.Bulk (Some "embstr")
  && enc "oe-big"=Resp.Bulk (Some "embstr") && enc "oe-empty"=Resp.Bulk (Some "embstr")
  && enc "oe-44"=Resp.Bulk (Some "embstr") && enc "oe-45"=Resp.Bulk (Some "raw")
  && enc "oe-hash"=Resp.Bulk (Some "listpack") && enc "oe-hash-big"=Resp.Bulk (Some "hashtable")
  && enc "oe-list"=Resp.Bulk (Some "quicklist")
  && enc "oe-intset"=Resp.Bulk (Some "intset") && enc "oe-set"=Resp.Bulk (Some "listpack")
  && enc "oe-zset"=Resp.Bulk (Some "listpack") && enc "oe-zset-big"=Resp.Bulk (Some "skiplist")
  && enc "oe-stream"=Resp.Bulk (Some "listpacks") && enc "oe-hll"=Resp.Bulk (Some "raw")
  && enc "oe-missing-xyz"=Resp.Bulk None && enc "oe-exp"=Resp.Bulk None
  && Store.exec ["object";"encoding";"oe-int"]=Resp.Bulk (Some "int")
  && (match Store.exec ["OBJECT";"ENCODING"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["OBJECT";"ENCODING";"oe-int";"extra"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["OBJECT";"BOGUS";"oe-int"] with Resp.Error _ -> true | _ -> false));
check "object-refcount-strong" (
  let rc k = Store.exec ["OBJECT";"REFCOUNT";k] in
  let set k v = ignore (Store.exec ["SET";k;v]) in
  set "or-shared0" "0"; set "or-shared100" "100"; set "or-shared100b" "100";
  set "or-shared9999" "9999"; set "or-10000" "10000"; set "or-neg" "-1";
  set "or-leading" "001"; set "or-plus" "+1"; set "or-empty" "";
  set "or-str" "v"; set "or-raw" (String.make 45 'a');
  ignore (Store.exec ["HSET";"or-hash";"f";"v"]);
  ignore (Store.exec ["RPUSH";"or-list";"a"]);
  ignore (Store.exec ["SADD";"or-set";"1"]);
  ignore (Store.exec ["ZADD";"or-zset";"1";"m"]);
  ignore (Store.exec ["XADD";"or-stream";"*";"f";"v"]);
  ignore (Store.exec ["PFADD";"or-hll";"a"]);
  set "or-incr" "41"; ignore (Store.exec ["INCR";"or-incr"]);
  set "or-exp" "100"; ignore (Store.exec ["PEXPIRE";"or-exp";"1"]); Unix.sleepf 0.01;
  set "or-over" "100";
  let over_shared = rc "or-over" in set "or-over" "hello";
  let over_str = rc "or-over" in set "or-over" "7";
  rc "or-shared0"=Resp.Int 2147483647L && rc "or-shared100"=Resp.Int 2147483647L
  && rc "or-shared100b"=Resp.Int 2147483647L && rc "or-shared9999"=Resp.Int 2147483647L
  && rc "or-incr"=Resp.Int 2147483647L
  && rc "or-10000"=Resp.Int 1L && rc "or-neg"=Resp.Int 1L
  && rc "or-leading"=Resp.Int 1L && rc "or-plus"=Resp.Int 1L
  && rc "or-empty"=Resp.Int 1L && rc "or-str"=Resp.Int 1L && rc "or-raw"=Resp.Int 1L
  && rc "or-hash"=Resp.Int 1L && rc "or-list"=Resp.Int 1L && rc "or-set"=Resp.Int 1L
  && rc "or-zset"=Resp.Int 1L && rc "or-stream"=Resp.Int 1L && rc "or-hll"=Resp.Int 1L
  && over_shared=Resp.Int 2147483647L && over_str=Resp.Int 1L
  && rc "or-over"=Resp.Int 2147483647L
  && rc "or-missing-xyz"=Resp.Bulk None && rc "or-exp"=Resp.Bulk None
  && Store.exec ["object";"refcount";"or-shared100"]=Resp.Int 2147483647L
  && (match Store.exec ["OBJECT";"REFCOUNT"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["OBJECT";"REFCOUNT";"or-str";"extra"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["OBJECT";"BOGUS";"or-str"] with Resp.Error _ -> true | _ -> false)
  && ignore (Store.exec ["DEL";"or-str"]) = () && rc "or-str"=Resp.Bulk None);
check "object-idletime-strong" (let idle k=Store.exec ["OBJECT";"IDLETIME";k] in ignore (Store.exec ["SET";"oik";"v"]); Unix.sleepf 1.1; (match idle "oik" with Resp.Int n->n>=1L|_->false) && (match idle "oik" with Resp.Int n->n>=1L|_->false) && Store.exec ["GET";"oik"]=Resp.Bulk (Some "v") && idle "oik"=Resp.Int 0L && ignore (Store.exec ["HSET";"oih";"f";"v"]) = () && idle "oih"=Resp.Int 0L && ignore (Store.exec ["LPUSH";"oil";"x"]) = () && idle "oil"=Resp.Int 0L && ignore (Store.exec ["SADD";"ois";"x"]) = () && idle "ois"=Resp.Int 0L && ignore (Store.exec ["ZADD";"oiz";"1";"x"]) = () && idle "oiz"=Resp.Int 0L && ignore (Store.exec ["XADD";"oix";"*";"f";"v"]) = () && idle "oix"=Resp.Int 0L && ignore (Store.exec ["PFADD";"oip";"x"]) = () && idle "oip"=Resp.Int 0L && idle "oik-missing"=Resp.Bulk None && Store.exec ["object";"idletime";"oik"]=Resp.Int 0L && (match Store.exec ["OBJECT";"IDLETIME"] with Resp.Error _->true|_->false) && (match Store.exec ["OBJECT";"IDLETIME";"oik";"extra"] with Resp.Error _->true|_->false) && ignore (Store.exec ["SET";"oik-exp";"v";"PX";"30"]) = () && (Unix.sleepf 0.08; idle "oik-exp"=Resp.Bulk None) && ignore (Store.exec ["DEL";"oik"]) = () && idle "oik"=Resp.Bulk None);check "object-freq-strong" (
  let freq k = Store.exec ["OBJECT";"FREQ";k] in
  let is_err = function Resp.Error _ -> true | _ -> false in
  (* default noeviction: FREQ is an error, even for a missing key *)
  ignore (Store.exec ["CONFIG";"SET";"maxmemory-policy";"noeviction"]);
  ignore (Store.exec ["SET";"ofk";"v"]);
  is_err (freq "ofk") && is_err (freq "ofk-missing")
  (* invalid policy rejected; LFU policy enables tracking *)
  && is_err (Store.exec ["CONFIG";"SET";"maxmemory-policy";"bogus"])
  && Store.exec ["CONFIG";"SET";"maxmemory-policy";"allkeys-lfu"] = Resp.Simple "OK"
  && Store.exec ["CONFIG";"GET";"maxmemory-policy"]
     = Resp.Array (Some [Resp.Bulk (Some "maxmemory-policy");
                         Resp.Bulk (Some "allkeys-lfu")])
  (* key created before LFU: LFU_INIT_VAL; new key starts at 5, OBJECT
     itself does not bump it *)
  && freq "ofk" = Resp.Int 5L
  && ignore (Store.exec ["SET";"ofk2";"v"]) = ()
  && freq "ofk2" = Resp.Int 5L && freq "ofk2" = Resp.Int 5L
  && freq "ofk-missing" = Resp.Bulk None
  (* repeated access raises the Morris counter well past init, capped
     at 255; collections are tracked too *)
  && (for _ = 1 to 2000 do ignore (Store.exec ["GET";"ofk2"]) done;
      match freq "ofk2" with Resp.Int n -> n > 10L && n <= 255L | _ -> false)
  && ignore (Store.exec ["HSET";"ofh";"f";"v"]) = ()
  && freq "ofh" = Resp.Int 5L
  && ignore (Store.exec ["LPUSH";"ofl";"x"]) = ()
  && freq "ofl" = Resp.Int 5L
  (* lowercase, arity errors *)
  && freq "ofk2" = Store.exec ["object";"freq";"ofk2"]
  && is_err (Store.exec ["OBJECT";"FREQ"])
  && is_err (Store.exec ["OBJECT";"FREQ";"ofk2";"extra"])
  (* DEL / expiry drop the counter; recreation restarts at init *)
  && ignore (Store.exec ["DEL";"ofk2"]) = ()
  && freq "ofk2" = Resp.Bulk None
  && ignore (Store.exec ["SET";"ofk2";"v2"]) = ()
  && freq "ofk2" = Resp.Int 5L
  && ignore (Store.exec ["SET";"ofk-exp";"v";"PX";"30"]) = ()
  && (Unix.sleepf 0.08; freq "ofk-exp" = Resp.Bulk None)
  (* volatile-lfu also tracks; switching back to LRU errors again *)
  && Store.exec ["CONFIG";"SET";"maxmemory-policy";"volatile-lfu"] = Resp.Simple "OK"
  && (match freq "ofk2" with Resp.Int _ -> true | _ -> false)
  && Store.exec ["CONFIG";"SET";"maxmemory-policy";"allkeys-lru"] = Resp.Simple "OK"
  && is_err (freq "ofk2")
  && Store.exec ["CONFIG";"SET";"maxmemory-policy";"noeviction"] = Resp.Simple "OK");
check "memory-usage-strong" (
  let usage k = Store.exec ["MEMORY";"USAGE";k] in
  let bytes = function Resp.Int n -> Int64.to_int n | _ -> -1 in
  let is_err = function Resp.Error _ -> true | _ -> false in
  ignore (Store.exec ["SET";"mu-small";"v"]);
  ignore (Store.exec ["SET";"mu-big";String.make 1000 'a']);
  ignore (Store.exec ["SET";"mu-int";"10000"]);
  ignore (Store.exec ["SET";"mu-emb";"hello"]);
  ignore (Store.exec ["SET";"mu-shared";"100"]);
  ignore (Store.exec ["SET";"mu-k";"v"]);
  ignore (Store.exec ["SET";"mu-longer-key-name";"v"]);
  ignore (Store.exec ["SET";"mu-ttl";"v";"PX";"100000"]);
  ignore (Store.exec ["HSET";"mu-hash";"f";"v"]);
  ignore (Store.exec ["RPUSH";"mu-list";"a"]);
  ignore (Store.exec ["SADD";"mu-set";"a"]);
  ignore (Store.exec ["ZADD";"mu-zset";"1";"a"]);
  ignore (Store.exec ["XADD";"mu-stream";"*";"f";"v"]);
  ignore (Store.exec ["PFADD";"mu-hll";"a"]);
  (* uniform hash: sampled estimate must match the full count *)
  for i = 0 to 99 do
    ignore (Store.exec ["HSET";"mu-uniform";Printf.sprintf "f%03d" i;"vvvv"])
  done;
  let small = bytes (usage "mu-small") in
  let hash_before = bytes (usage "mu-hash") in
  for i = 0 to 49 do
    ignore (Store.exec ["HSET";"mu-hash";Printf.sprintf "field%d" i;String.make 20 'x'])
  done;
  let hash_after = bytes (usage "mu-hash") in
  ignore (Store.exec ["HDEL";"mu-hash";"field0";"field1";"field2";"field3";"field4"]);
  let hash_shrunk = bytes (usage "mu-hash") in
  ignore (Store.exec ["SET";"mu-over";String.make 500 'b']);
  let over_big = bytes (usage "mu-over") in
  ignore (Store.exec ["SET";"mu-over";"v"]);
  small > 0 && bytes (usage "mu-big") > small + 900
  && bytes (usage "mu-int") < bytes (usage "mu-emb")
  && bytes (usage "mu-shared") <= bytes (usage "mu-emb")
  && bytes (usage "mu-longer-key-name") > bytes (usage "mu-k")
  && bytes (usage "mu-ttl") > bytes (usage "mu-k")
  && hash_before > small && hash_after > hash_before + 500
  && hash_shrunk < hash_after
  && bytes (usage "mu-list") > small && bytes (usage "mu-set") > small
  && bytes (usage "mu-zset") > small && bytes (usage "mu-stream") > small
  && bytes (usage "mu-hll") > 10000
  && over_big > bytes (usage "mu-over") + 400
  (* SAMPLES: 0 = all, default and SAMPLES 1 agree on uniform entries,
     SAMPLES is a no-op for plain strings *)
  && usage "mu-uniform" = Store.exec ["MEMORY";"USAGE";"mu-uniform";"SAMPLES";"0"]
  && usage "mu-uniform" = Store.exec ["memory";"usage";"mu-uniform";"samples";"1"]
  && usage "mu-big" = Store.exec ["MEMORY";"USAGE";"mu-big";"SAMPLES";"0"]
  && usage "mu-small" = Store.exec ["memory";"usage";"mu-small"]
  (* missing / expired / deleted keys are nil *)
  && usage "mu-missing-xyz" = Resp.Bulk None
  && ignore (Store.exec ["SET";"mu-exp";"v";"PX";"30"]) = ()
  && (Unix.sleepf 0.08; usage "mu-exp" = Resp.Bulk None)
  && ignore (Store.exec ["DEL";"mu-small"]) = ()
  && usage "mu-small" = Resp.Bulk None
  (* arity / option errors *)
  && is_err (Store.exec ["MEMORY";"USAGE"])
  && is_err (Store.exec ["MEMORY";"USAGE";"mu-big";"extra"])
  && is_err (Store.exec ["MEMORY";"USAGE";"mu-big";"BOGUS";"1"])
  && is_err (Store.exec ["MEMORY";"USAGE";"mu-big";"SAMPLES";"x"])
  && is_err (Store.exec ["MEMORY";"USAGE";"mu-big";"SAMPLES";"-1"])
  && is_err (Store.exec ["MEMORY";"USAGE";"mu-big";"SAMPLES"])
  && is_err (Store.exec ["MEMORY";"BOGUS";"mu-big"])
  && is_err (Store.exec ["MEMORY"]));
check "memory-doctor-strong" (
  let contains hay needle =
    let n = String.length needle and h = String.length hay in
    let rec go i = i + n <= h && (String.sub hay i n = needle || go (i + 1)) in
    n = 0 || go 0 in
  let doctor () = match Store.exec ["MEMORY"; "DOCTOR"] with
    | Resp.Simple s -> s | _ -> "" in
  (* parse a "Label: 1.23M" line back to approximate bytes *)
  let field s label =
    let lines = String.split_on_char '\n' s in
    match List.find_opt (fun l ->
      String.length l > String.length label
      && String.sub l 0 (String.length label) = label) lines with
    | None -> -1.
    | Some l ->
      let v = String.sub l (String.length label)
                (String.length l - String.length label) in
      let mult = match v.[String.length v - 1] with
        | 'B' -> 1. | 'K' -> 1024. | 'M' -> 1048576. | 'G' -> 1073741824.
        | _ -> 0. in
      float_of_string (String.sub v 0 (String.length v - 1)) *. mult in
  ignore (Store.exec ["FLUSHALL"]);
  let empty = doctor () in
  ignore (Store.exec ["SET"; "md-big"; String.make 200000 'x']);
  let with_big = doctor () in
  ignore (Store.exec ["SET"; "md-huge"; String.make 5000000 'y']);
  let with_huge = doctor () in
  ignore (Store.exec ["DEL"; "md-huge"]);
  let after_del = doctor () in
  let total = field with_big "Total memory used: " in
  (* empty instance: no problem, zero total, all four encoding hints *)
  contains empty "Sam, I have no problem to report."
  && field empty "Total memory used: " = 0.
  && contains empty "Memory used by lua engine: 0"
  && contains empty "Hashes are encoded as listpacks when they have less than 128 entries"
  && contains empty "Sets are encoded as intsets when they have less than 512 entries"
  && contains empty "Sorted sets are encoded as listpacks when they have less than 128 entries"
  && contains empty "Lists are encoded as listpacks when the biggest entry does not exceed 64 bytes."
  (* total tracks real accounting: 200000-byte value dominates *)
  && total > 190000. && total < 210000.
  && field with_big "Peak memory: " >= total
  && field with_big "Peak memory used: " = field with_big "Peak memory: "
  (* a >=1MiB key holding over half the total is called out by name *)
  && contains with_huge "Sam, I have a few problems to report."
  && contains with_huge "the biggest key 'md-huge'"
  && field with_huge "Total memory used: " > 5000000.
  (* after deleting it, total falls back but peak is monotonic and
     the peak-vs-current warning fires *)
  && field after_del "Total memory used: " < 210000.
  && field after_del "Peak memory: " > 5000000.
  && contains after_del "peak memory"
  && contains after_del "much larger than the memory currently used"
  (* lowercase form and arity errors *)
  && (match Store.exec ["memory"; "doctor"] with Resp.Simple _ -> true | _ -> false)
  && (match Store.exec ["MEMORY"; "DOCTOR"; "extra"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["MEMORY"; "DOCTOR"; "x"; "y"] with Resp.Error _ -> true | _ -> false));
check "memory-stats-strong" (
  let stats () =
    match Store.exec ["MEMORY"; "STATS"] with
    | Resp.Array (Some xs) ->
      let rec pairs acc = function
        | Resp.Bulk (Some k) :: v :: rest -> pairs ((k, v) :: acc) rest
        | [] -> acc
        | _ -> acc in
      pairs [] xs
    | _ -> [] in
  let get_int st k = match List.assoc_opt k st with
    | Some (Resp.Int n) -> Int64.to_int n | _ -> -1 in
  let get_str st k = match List.assoc_opt k st with
    | Some (Resp.Bulk (Some v)) -> v | _ -> "" in
  let usage k = match Store.exec ["MEMORY"; "USAGE"; k; "SAMPLES"; "0"] with
    | Resp.Int n -> Int64.to_int n | _ -> -1 in
  let pct st k =
    let v = get_str st k in
    if v = "" || v.[String.length v - 1] <> '%' then -1.
    else float_of_string (String.sub v 0 (String.length v - 1)) in
  ignore (Store.exec ["FLUSHALL"]);
  let empty = stats () in
  ignore (Store.exec ["SET"; "ms-big"; String.make 200000 'x']);
  ignore (Store.exec ["SET"; "ms-small"; "v"]);
  ignore (Store.exec ["PEXPIRE"; "ms-small"; "100000"]);
  let full = stats () in
  let dataset = get_int full "dataset.bytes" in
  let db0 = match List.assoc_opt "db.0" full with
    | Some (Resp.Array (Some [Resp.Bulk (Some "overhead.hashtable.main");
                                Resp.Int main_oh;
                                Resp.Bulk (Some "overhead.hashtable.expires");
                                Resp.Int expires_oh])) ->
      (Int64.to_int main_oh, Int64.to_int expires_oh)
    | _ -> (-1, -1) in
  let usage_big = usage "ms-big" and usage_small = usage "ms-small" in
  ignore (Store.exec ["DEL"; "ms-big"]);
  let after = stats () in
  (* empty db: no db.0, zero dataset/keys, total is pure overhead *)
  get_int empty "keys.count" = 0
  && get_int empty "dataset.bytes" = 0
  && get_int empty "keys.bytes-per-key" = 0
  && List.assoc_opt "db.0" empty = None
  && get_int empty "total.allocated" = get_int empty "overhead.total"
  && get_int empty "clients.normal" >= String.length "MEMORYSTATS"
  && get_int empty "peak.allocated" >= get_int empty "total.allocated"
  (* dataset is exactly the summed MEMORY USAGE of the live keys *)
  && get_int full "keys.count" = 2
  && dataset = usage_big + usage_small
  && dataset > 200000 && dataset < 201000
  && get_int full "keys.bytes-per-key" = dataset / 2
  (* hashtable overheads: bucket arrays for 2 keys / 1 expiry *)
  && db0 = (32, 32)
  && get_int full "overhead.total"
     = 32 + 32 + get_int full "clients.normal"
  && get_int full "total.allocated"
     = dataset + get_int full "overhead.total"
  && pct full "dataset.percentage" > 90.
  && pct full "dataset.percentage" <= 100.
  && get_int full "peak.allocated" >= get_int full "total.allocated"
  && pct full "peak.percentage" > 0.
  && pct full "peak.percentage" <= 100.
  (* subsystems this instance does not have report true 0s *)
  && get_int full "startup.allocated" = 0
  && get_int full "replication.backlog" = 0
  && get_int full "clients.slaves" = 0
  && get_int full "aof.buffer" = 0
  && get_int full "lua.caches" = 0
  (* no separate allocator tracked: allocator mirrors total *)
  && get_int full "allocator.allocated" = get_int full "total.allocated"
  && get_int full "allocator.active" = get_int full "total.allocated"
  && get_int full "allocator.resident" = get_int full "total.allocated"
  && get_str full "allocator-fragmentation.ratio" = "1.00"
  && get_int full "allocator-fragmentation.bytes" = 0
  && get_str full "fragmentation" = "1.00"
  && get_int full "fragmentation.bytes" = 0
  (* deleting the big key drops total/dataset; peak is monotonic *)
  && get_int after "keys.count" = 1
  && get_int after "dataset.bytes" < 1000
  && get_int after "total.allocated" < get_int full "total.allocated"
  && get_int after "peak.allocated" >= get_int full "peak.allocated"
  && pct after "peak.percentage" < 100.
  (* lowercase form and arity errors *)
  && (match Store.exec ["memory"; "stats"] with Resp.Array (Some _) -> true | _ -> false)
  && (match Store.exec ["MEMORY"; "STATS"; "extra"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["MEMORY"; "STATS"; "x"; "y"] with Resp.Error _ -> true | _ -> false));
check "memory-purge-strong" (
  ignore (Store.exec ["FLUSHALL"]);
  let big = String.make 100000 'p' in
  ignore (Store.exec ["SET"; "mp-str"; big]);
  ignore (Store.exec ["HSET"; "mp-hash"; "f"; "v"]);
  ignore (Store.exec ["RPUSH"; "mp-list"; "a"; "b"]);
  let usage_before = Store.exec ["MEMORY"; "USAGE"; "mp-str"; "SAMPLES"; "0"] in
  (* purge is a heap compaction, not a data operation: OK, idempotent,
     case-insensitive, and every live key survives byte-for-byte *)
  Store.exec ["MEMORY"; "PURGE"] = Resp.Simple "OK"
  && Store.exec ["memory"; "purge"] = Resp.Simple "OK"
  && Store.exec ["GET"; "mp-str"] = Resp.Bulk (Some big)
  && Store.exec ["HGET"; "mp-hash"; "f"] = Resp.Bulk (Some "v")
  && Store.exec ["LRANGE"; "mp-list"; "0"; "-1"]
     = Resp.Array (Some [Resp.Bulk (Some "a"); Resp.Bulk (Some "b")])
  && Store.exec ["MEMORY"; "USAGE"; "mp-str"; "SAMPLES"; "0"] = usage_before
  (* arity errors, and the failed calls do not purge or drop data *)
  && (match Store.exec ["MEMORY"; "PURGE"; "extra"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["MEMORY"; "PURGE"; "x"; "y"] with Resp.Error _ -> true | _ -> false)
  && Store.exec ["GET"; "mp-str"] = Resp.Bulk (Some big)
  (* after freeing a large value, purge still succeeds and the key
     stays gone while the survivors remain readable *)
  && Store.exec ["DEL"; "mp-str"] = Resp.Int 1L
  && Store.exec ["MEMORY"; "PURGE"] = Resp.Simple "OK"
  && Store.exec ["EXISTS"; "mp-str"] = Resp.Int 0L
  && Store.exec ["HGET"; "mp-hash"; "f"] = Resp.Bulk (Some "v")
  (* purge on an empty db is also OK *)
  && Store.exec ["FLUSHALL"] = Resp.Simple "OK"
  && Store.exec ["MEMORY"; "PURGE"] = Resp.Simple "OK");
check "memory-malloc-stats-strong" (
  ignore (Store.exec ["FLUSHALL"]);
  let stats () = match Store.exec ["MEMORY"; "MALLOC-STATS"] with
    | Resp.Bulk (Some t) -> t | _ -> "" in
  let field t name =
    let prefix = name ^ ": " in
    let lp = String.length prefix in
    List.fold_left (fun acc line ->
      if String.length line > lp && String.sub line 0 lp = prefix
      then (match int_of_string_opt (String.sub line lp (String.length line - lp)) with
            | Some n -> n | None -> acc)
      else acc) (-1) (String.split_on_char '\n' t) in
  let has t sub =
    let lt = String.length t and ls = String.length sub in
    let rec go i = i + ls <= lt && (String.sub t i ls = sub || go (i + 1)) in
    ls = 0 || go 0 in
  let empty = stats () in
  (* real GC allocator report: labelled honestly, internally ordered *)
  has empty "Allocator: OCaml GC"
  && field empty "Heap bytes" > 0
  && field empty "Live bytes" > 0
  && field empty "Heap bytes" > 0
  && field empty "Free bytes" >= 0
  && field empty "Heap chunks" >= 0
  && field empty "Dataset keys" >= 0
  && field empty "Dataset accounted bytes" >= 0
  && (let big = String.make 200000 'm' in
      ignore (Store.exec ["SET"; "mm-big"; big]);
      ignore (Store.exec ["HSET"; "mm-hash"; "f"; "v"]);
      let t = stats () in
      let t2 = match Store.exec ["memory"; "malloc-stats"] with
        | Resp.Bulk (Some t) -> t | _ -> "" in
      (* dataset lines track the live keys and agree with MEMORY USAGE *)
      field t "Dataset keys" >= 2
      && field t "Dataset accounted bytes"
         >= (match Store.exec ["MEMORY"; "USAGE"; "mm-big"; "SAMPLES"; "0"],
                  Store.exec ["MEMORY"; "USAGE"; "mm-hash"; "SAMPLES"; "0"] with
            | Resp.Int a, Resp.Int b -> Int64.to_int a + Int64.to_int b
            | _ -> -1)
      && field t "Live bytes" > 0
      && field t "Heap bytes" > 0
      (* collection counters never go backwards between calls *)
      && field t2 "Major collections" >= field t "Major collections"
      && field t2 "Minor collections" >= field t "Minor collections"
      && field t2 "Compactions" >= field t "Compactions"
      (* arity errors, and data survives the report *)
      && (match Store.exec ["MEMORY"; "MALLOC-STATS"; "extra"] with
          | Resp.Error _ -> true | _ -> false)
      && Store.exec ["GET"; "mm-big"] = Resp.Bulk (Some big)
      && Store.exec ["FLUSHALL"] = Resp.Simple "OK"
      && field (stats ()) "Dataset keys" >= 0));

check "memory-help-strong" (
  let expected =
    Resp.Array (Some (List.map (fun s -> Resp.Bulk (Some s))
      ["MEMORY <subcommand> [<arg> ...]. Subcommands are:";
       "DOCTOR\n    Return a memory problems report.";
       "HELP\n    Return this help.";
       "MALLOC-STATS\n    Return allocator internal stats.";
       "PURGE\n    Ask the allocator to release free memory.";
       "STATS\n    Return memory usage details.";
       "USAGE <key> [SAMPLES <count>]\n    Return the memory usage in bytes of a key."])) in
  Store.exec ["MEMORY"; "HELP"] = expected
  && Store.exec ["memory"; "help"] = expected
  && Store.exec ["MeMoRy"; "HeLp"] = expected
  && (match Store.exec ["MEMORY"; "HELP"; "extra"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["MEMORY"; "HELP"; "x"; "y"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["MEMORY"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["MEMORY"; "BOGUS"] with Resp.Error _ -> true | _ -> false));
check "acl-cat-strong" (
  let cats = match Store.exec ["ACL"; "CAT"] with
    | Resp.Array (Some xs) ->
      List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
    | _ -> [] in
  let members cat = match Store.exec ["ACL"; "CAT"; cat] with
    | Resp.Array (Some xs) ->
      List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
    | _ -> ["<error>"] in
  let has cat cmd = List.mem cmd (members cat) in
  let sorted xs = xs = List.sort String.compare xs in
  let no_dups xs =
    List.length xs = List.length (List.sort_uniq String.compare xs) in
  (* the 21 Redis categories, in Redis order, case-insensitive *)
  cats = ["keyspace"; "read"; "write"; "set"; "sortedset"; "list";
          "hash"; "string"; "bitmap"; "hyperloglog"; "geo"; "stream";
          "pubsub"; "admin"; "fast"; "slow"; "blocking"; "dangerous";
          "connection"; "transaction"; "scripting"]
  && Store.exec ["acl"; "cat"] = Store.exec ["ACL"; "CAT"]
  && members "STRING" = members "string"
  && members "String" = members "string"
  (* every listed category resolves; members sorted, unique, lowercase *)
  && List.for_all (fun c ->
       let ms = members c in
       ms <> ["<error>"] && sorted ms && no_dups ms
       && List.for_all (fun m -> m = String.lowercase_ascii m) ms) cats
  (* known Redis memberships, and read/write are disjoint on samples *)
  && has "string" "get" && has "string" "set" && has "read" "get"
  && not (has "read" "set") && has "write" "set" && not (has "write" "get")
  && has "fast" "ping" && has "connection" "ping"
  && has "dangerous" "flushall" && has "dangerous" "keys"
  && has "keyspace" "flushall" && has "slow" "flushall"
  && has "hash" "hset" && has "list" "lpush" && has "set" "sadd"
  && has "sortedset" "zadd" && has "bitmap" "bitcount"
  && has "hyperloglog" "pfadd" && has "geo" "geoadd"
  && has "stream" "xadd" && has "pubsub" "publish"
  && has "blocking" "xread" && has "transaction" "multi"
  && has "admin" "acl|cat" && has "slow" "acl|cat"
  (* FUNCTION registry subcommands and FCALL/FCALL_RO are the
     @scripting members; EVAL is not implemented *)
  && members "scripting"
       = ["fcall"; "fcall_ro"; "function|delete"; "function|dump";
          "function|flush"; "function|help"; "function|kill";
          "function|list"; "function|load"; "function|restore";
          "function|stats"; "script|help"; "script|kill"]
  (* unknown category: Redis-style error naming the category *)
  && (match Store.exec ["ACL"; "CAT"; "boguscat"] with
      | Resp.Error e ->
        let sub = "Unknown category 'boguscat'" in
        let rec go i =
          i + String.length sub <= String.length e
          && (String.sub e i (String.length sub) = sub || go (i + 1)) in
        go 0
      | _ -> false)
  (* arity / unknown subcommand errors *)
  && (match Store.exec ["ACL"; "CAT"; "string"; "extra"] with
      | Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["ACL"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["ACL"; "BOGUS"] with Resp.Error _ -> true | _ -> false));
check "acl-whoami-real" (Store.exec ["ACL";"WHOAMI"]=Resp.Bulk (Some "default"));check "acl-list-real" (
  (* exact Redis rule syntax for the registered default user *)
  Store.exec ["ACL"; "LIST"]
    = Resp.Array (Some [Resp.Bulk (Some "user default on nopass ~* &* +@all")])
  && Store.exec ["acl"; "list"] = Store.exec ["ACL"; "LIST"]
  && Store.exec ["Acl"; "List"] = Store.exec ["ACL"; "LIST"]
  (* extra argument / unknown subcommand are syntax errors *)
  && (match Store.exec ["ACL"; "LIST"; "extra"] with Resp.Error _ -> true | _ -> false)
  (* AUTH does not create a user: LIST still shows only default *)
  && Store.exec ["AUTH"; "alice"; "secret"] = Resp.Simple "OK"
  && Store.exec ["ACL"; "WHOAMI"] = Resp.Bulk (Some "alice")
  && Store.exec ["ACL"; "LIST"]
       = Resp.Array (Some [Resp.Bulk (Some "user default on nopass ~* &* +@all")])
  && Store.exec ["AUTH"; "secret"] = Resp.Simple "OK"
  && Store.exec ["ACL"; "WHOAMI"] = Resp.Bulk (Some "default")
  (* acl|list is in @admin/@slow/@dangerous, acl|whoami in @fast *)
  && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
        | Resp.Array (Some xs) ->
          List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
        | _ -> [] in
      List.mem "acl|list" (members "admin")
      && List.mem "acl|list" (members "slow")
      && List.mem "acl|list" (members "dangerous")
      && List.mem "acl|whoami" (members "fast")));
check "acl-users-real"
  (let bulk s = Resp.Bulk (Some s) in
   let expected =
     Resp.Array (Some [Resp.Array (Some [
       bulk "flags";
       Resp.Array (Some [bulk "on"; bulk "allchannels"; bulk "allcommands";
                         bulk "allkeys"]);
       bulk "passwords"; Resp.Array (Some []);
       bulk "commands"; bulk "+@all";
       bulk "keys"; bulk "~*";
       bulk "channels"; bulk "&*";
       bulk "selectors"; Resp.Array (Some []) ])]) in
   Store.exec ["ACL"; "USERS"] = expected
   && Store.exec ["acl"; "users"] = expected
   && Store.exec ["ACL"; "USERS"; "extra"] = Resp.Error "ERR syntax error"
   (* AUTH does not register a user: still only default described *)
   && Store.exec ["AUTH"; "alice"; "secret"] = Resp.Simple "OK"
   && Store.exec ["ACL"; "USERS"] = expected
   && Store.exec ["AUTH"; "secret"] = Resp.Simple "OK"
   (* acl|users is in @admin/@slow/@dangerous, like acl|list *)
   && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
         | Resp.Array (Some xs) ->
           List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
         | _ -> [] in
       List.mem "acl|users" (members "admin")
       && List.mem "acl|users" (members "slow")
       && List.mem "acl|users" (members "dangerous")));
check "acl-setuser-real"
  (let alice_line () =
     match Store.exec ["ACL"; "LIST"] with
     | Resp.Array (Some xs) ->
       let lines = List.map (function Resp.Bulk (Some x) -> x | _ -> "") xs in
       (match List.find_opt (fun l ->
          String.length l > 11 && String.sub l 0 11 = "user alice ") lines with
        | Some l -> l | None -> "")
     | _ -> "" in
   let secret_hash =
     "2bb80d537b1da3e38bd30361aa855686bde0eacd7162fef6a25fe97bf527a25b" in
   (* create + rules land in the registry ACL LIST renders, new user
      starts from -@all as in Redis *)
   Store.exec ["ACL"; "SETUSER"; "alice"; "on"; "nopass"; "~cache:*";
               "&news:*"; "+get"; "+@read"; "-set"] = Resp.Simple "OK"
   && alice_line ()
      = "user alice on nopass ~cache:* &news:* -@all +get +@read -set"
   (* >password stores only the SHA-256 digest, rendered #<digest> *)
   && Store.exec ["ACL"; "SETUSER"; "alice"; ">secret"] = Resp.Simple "OK"
   && alice_line ()
      = "user alice on #" ^ secret_hash
        ^ " ~cache:* &news:* -@all +get +@read -set"
   (* <password removes it again; off disables *)
   && Store.exec ["ACL"; "SETUSER"; "alice"; "<secret"; "off"]
      = Resp.Simple "OK"
   && alice_line ()
      = "user alice off nopass ~cache:* &news:* -@all +get +@read -set"
   (* a bad modifier errors and neither creates nor mutates a user *)
   && Store.exec ["ACL"; "SETUSER"; "bob"; "on"; "bogusrule"]
      = Resp.Error "ERR Error in ACL SETUSER modifier 'bogusrule': Syntax error"
   && (match Store.exec ["ACL"; "LIST"] with
       | Resp.Array (Some xs) ->
         not (List.exists (function
           | Resp.Bulk (Some l) ->
             String.length l > 9 && String.sub l 0 9 = "user bob "
           | _ -> false) xs)
       | _ -> false)
   && Store.exec ["ACL"; "SETUSER"; "alice"; "+@nosuchcat"]
      = Resp.Error
          "ERR Error in ACL SETUSER modifier '+@nosuchcat': Syntax error"
   && alice_line ()
      = "user alice off nopass ~cache:* &news:* -@all +get +@read -set"
   (* allkeys/allchannels/allcommands, then reset back to bare -@all *)
   && Store.exec ["ACL"; "SETUSER"; "alice"; "allkeys"; "allchannels";
                  "allcommands"] = Resp.Simple "OK"
   && alice_line () = "user alice off nopass ~* &* +@all"
   && Store.exec ["ACL"; "SETUSER"; "alice"; "reset"] = Resp.Simple "OK"
   && alice_line () = "user alice off nopass -@all");
check "acl-deluser-real" (ignore (Store.exec ["ACL";"SETUSER";"bob";"on"]); Store.exec ["ACL";"DELUSER";"bob"]=Resp.Int 1L && Store.exec ["ACL";"DELUSER";"bob"]=Resp.Int 0L);check "acl-load-real"
  (let before = Store.exec ["ACL"; "LIST"] in
   Store.exec ["ACL"; "LOAD"]
   = Resp.Error
       "ERR This Redis instance is not configured to use an ACL file. You may want to specify users via the ACL SETUSER command and then issue a CONFIG REWRITE (if you have a Redis configuration file) in order to store users in the Redis configuration."
   && Store.exec ["acl"; "load"] = Store.exec ["ACL"; "LOAD"]
   && Store.exec ["ACL"; "LOAD"; "extra"] = Resp.Error "ERR syntax error"
   && Store.exec ["ACL"; "LIST"] = before);
check "acl-save-real"
  (let before = Store.exec ["ACL"; "LIST"] in
   Store.exec ["ACL"; "SAVE"]
   = Resp.Error
       "ERR This Redis instance is not configured to use an ACL file. You may want to specify users via the ACL SETUSER command and then issue a CONFIG REWRITE (if you have a Redis configuration file) in order to store users in the Redis configuration."
   && Store.exec ["acl"; "save"] = Store.exec ["ACL"; "SAVE"]
   && Store.exec ["ACL"; "SAVE"; "extra"] = Resp.Error "ERR syntax error"
   && Store.exec ["ACL"; "LIST"] = before);
check "acl-log-real"
  (let field e k =
     match e with
     | Resp.Array (Some xs) ->
       let rec go = function
         | Resp.Bulk (Some a) :: v :: _ when a = k -> Some v
         | _ :: _ :: r -> go r
         | _ -> None in
       go xs
     | _ -> None in
   let entries = function
     | Resp.Array (Some xs) -> xs | _ -> [] in
   (* RESET clears, empty log renders as empty array *)
   Store.exec ["ACL"; "LOG"; "RESET"] = Resp.Simple "OK"
   && Store.exec ["ACL"; "LOG"] = Resp.Array (Some [])
   (* a registered user with a password: wrong AUTH is WRONGPASS and
      logs one aggregated auth event; right AUTH still works *)
   && Store.exec ["ACL"; "SETUSER"; "loguser"; "on"; ">hunter2";
                  "allkeys"; "allcommands"] = Resp.Simple "OK"
   && Store.exec ["AUTH"; "loguser"; "wrong"]
      = Resp.Error
          "WRONGPASS invalid username-password pair or user is disabled."
   && Store.exec ["AUTH"; "loguser"; "alsowrong"]
      = Resp.Error
          "WRONGPASS invalid username-password pair or user is disabled."
   && (match entries (Store.exec ["ACL"; "LOG"]) with
       | [e] ->
         field e "count" = Some (Resp.Int 2L)
         && field e "reason" = Some (Resp.Bulk (Some "auth"))
         && field e "context" = Some (Resp.Bulk (Some "toplevel"))
         && field e "object" = Some (Resp.Bulk (Some "AUTH"))
         && field e "username" = Some (Resp.Bulk (Some "loguser"))
         && (match field e "age-seconds" with
             | Some (Resp.Bulk (Some a)) ->
               (match float_of_string_opt a with
                | Some f -> f >= 0. && f < 60. | None -> false)
             | _ -> false)
         && (match field e "client-info" with
             | Some (Resp.Bulk (Some ci)) ->
               String.length ci > 10
               && (let rec has i =
                     i + 8 <= String.length ci
                     && (String.sub ci i 8 = "cmd=auth" || has (i + 1)) in
                   has 0)
             | _ -> false)
       | _ -> false)
   (* count argument limits entries; 0 yields empty; bad args syntax *)
   && Store.exec ["ACL"; "LOG"; "0"] = Resp.Array (Some [])
   && List.length (entries (Store.exec ["ACL"; "LOG"; "1"])) = 1
   && List.length (entries (Store.exec ["acl"; "log"; "5"])) = 1
   && Store.exec ["ACL"; "LOG"; "bogus"] = Resp.Error "ERR syntax error"
   && Store.exec ["ACL"; "LOG"; "-1"] = Resp.Error "ERR syntax error"
   && Store.exec ["ACL"; "LOG"; "1"; "extra"]
      = Resp.Error "ERR syntax error"
   (* correct password authenticates and adds no log entry *)
   && Store.exec ["AUTH"; "loguser"; "hunter2"] = Resp.Simple "OK"
   && Store.exec ["ACL"; "WHOAMI"] = Resp.Bulk (Some "loguser")
   && List.length (entries (Store.exec ["ACL"; "LOG"])) = 1
   && Store.exec ["AUTH"; "secret"] = Resp.Simple "OK"
   (* conn path: failed AUTH on a connection logs too, aggregating
      into the same entry *)
   && (let c = Store.make_conn () in
       Store.exec_conn c ["AUTH"; "loguser"; "nope"]
       = Resp.Error
           "WRONGPASS invalid username-password pair or user is disabled."
       && Store.exec_conn c ["AUTH"; "loguser"; "hunter2"]
          = Resp.Simple "OK")
   && (match entries (Store.exec ["ACL"; "LOG"]) with
       | [e] -> field e "count" = Some (Resp.Int 3L)
       | _ -> false)
   (* acl|log category membership: @admin/@slow/@dangerous *)
   && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
         | Resp.Array (Some xs) ->
           List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
         | _ -> [] in
       List.mem "acl|log" (members "admin")
       && List.mem "acl|log" (members "slow")
       && List.mem "acl|log" (members "dangerous"))
   (* RESET (case-insensitive) clears; clean up the test user *)
   && Store.exec ["acl"; "log"; "reset"] = Resp.Simple "OK"
   && Store.exec ["ACL"; "LOG"] = Resp.Array (Some [])
   && Store.exec ["ACL"; "DELUSER"; "loguser"] = Resp.Int 1L);
check "acl-help-real"
  (let lines = match Store.exec ["ACL"; "HELP"] with
     | Resp.Array (Some xs) ->
       List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
     | _ -> [] in
   let has_prefix pre =
     List.exists (fun l ->
       String.length l >= String.length pre
       && String.sub l 0 (String.length pre) = pre) lines in
   (* header plus one entry per implemented ACL subcommand, in
      Redis's alphabetical order, each with a description line *)
   List.length lines = 14
   && List.hd lines = "ACL <subcommand> [<arg> ...]. Subcommands are:"
   && List.for_all has_prefix
        ["CAT [<category>]"; "DELUSER <username>"; "DRYRUN <username>"; "GENPASS [<bits>]";
         "GETUSER <username>"; "HELP"; "LIST";
         "LOAD"; "LOG [<count>|RESET]"; "SAVE";
         "SETUSER <username>"; "USERS"; "WHOAMI"]
   && List.for_all (fun l ->
        l = List.hd lines
        || (let rec has_nl i =
              i + 5 < String.length l
              && (String.sub l i 5 = "\n    " || has_nl (i + 1)) in
            has_nl 0))
        lines
   (* case-insensitive, extra args are a syntax error, help does
      not mutate the user registry *)
   && Store.exec ["acl"; "help"] = Store.exec ["ACL"; "HELP"]
   && Store.exec ["Acl"; "Help"] = Store.exec ["ACL"; "HELP"]
   && Store.exec ["ACL"; "HELP"; "extra"]
      = Resp.Error "ERR syntax error"
   && (let before = Store.exec ["ACL"; "LIST"] in
       ignore (Store.exec ["ACL"; "HELP"]);
       Store.exec ["ACL"; "LIST"] = before)
   (* acl|help category membership: @admin/@slow/@dangerous *)
   && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
         | Resp.Array (Some xs) ->
           List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
         | _ -> [] in
       List.mem "acl|help" (members "admin")
       && List.mem "acl|help" (members "slow")
       && List.mem "acl|help" (members "dangerous")));
check "acl-genpass-real"
  (let is_hex s =
     String.length s > 0
     && String.for_all (fun c ->
          (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) s in
   let gen args = match Store.exec args with
     | Resp.Bulk (Some s) -> s | _ -> "" in
   (* default 256 bits = 64 hex chars; explicit bits -> bits/4 *)
   String.length (gen ["ACL"; "GENPASS"]) = 64
   && is_hex (gen ["ACL"; "GENPASS"])
   && String.length (gen ["ACL"; "GENPASS"; "128"]) = 32
   && is_hex (gen ["acl"; "genpass"; "128"])
   && String.length (gen ["ACL"; "GENPASS"; "4"]) = 1
   && String.length (gen ["ACL"; "GENPASS"; "4096"]) = 1024
   (* successive passwords differ (256-bit space) *)
   && gen ["ACL"; "GENPASS"] <> gen ["ACL"; "GENPASS"]
   (* bad bits: non-integer, zero/negative, over the 4096 cap *)
   && Store.exec ["ACL"; "GENPASS"; "bogus"]
      = Resp.Error "ERR value is not an integer or out of range"
   && (match Store.exec ["ACL"; "GENPASS"; "0"] with
       | Resp.Error e -> String.length e > 20 | _ -> false)
   && (match Store.exec ["ACL"; "GENPASS"; "-8"] with
       | Resp.Error _ -> true | _ -> false)
   && (match Store.exec ["ACL"; "GENPASS"; "4097"] with
       | Resp.Error _ -> true | _ -> false)
   && Store.exec ["ACL"; "GENPASS"; "128"; "extra"]
      = Resp.Error "ERR syntax error"
   (* generation does not mutate the user registry *)
   && (let before = Store.exec ["ACL"; "LIST"] in
       ignore (Store.exec ["ACL"; "GENPASS"]);
       Store.exec ["ACL"; "LIST"] = before)
   (* acl|genpass category membership: @admin/@slow/@dangerous *)
   && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
         | Resp.Array (Some xs) ->
           List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
         | _ -> [] in
       List.mem "acl|genpass" (members "admin")
       && List.mem "acl|genpass" (members "slow")
       && List.mem "acl|genpass" (members "dangerous")));
check "acl-getuser-real"
  (let bulk s = Resp.Bulk (Some s) in
   let secret_hash =
     "2bb80d537b1da3e38bd30361aa855686bde0eacd7162fef6a25fe97bf527a25b" in
   (* default user: same description ACL USERS gives it *)
   Store.exec ["ACL"; "GETUSER"; "default"]
     = Resp.Array (Some [
         bulk "flags";
         Resp.Array (Some [bulk "on"; bulk "allchannels";
                           bulk "allcommands"; bulk "allkeys"]);
         bulk "passwords"; Resp.Array (Some []);
         bulk "commands"; bulk "+@all";
         bulk "keys"; bulk "~*";
         bulk "channels"; bulk "&*";
         bulk "selectors"; Resp.Array (Some []) ])
   (* unregistered user is a null array, not an error *)
   && Store.exec ["ACL"; "GETUSER"; "nosuchuser"] = Resp.Array None
   (* a registered user renders its actual rules: password hash only,
      no all* flags for scoped patterns, -@all base kept *)
   && Store.exec ["ACL"; "SETUSER"; "getuser1"; "on"; ">secret";
                  "~cache:*"; "&news:*"; "+get"] = Resp.Simple "OK"
   && Store.exec ["acl"; "getuser"; "getuser1"]
        = Resp.Array (Some [
            bulk "flags"; Resp.Array (Some [bulk "on"]);
            bulk "passwords"; Resp.Array (Some [bulk secret_hash]);
            bulk "commands"; bulk "-@all +get";
            bulk "keys"; bulk "~cache:*";
            bulk "channels"; bulk "&news:*";
            bulk "selectors"; Resp.Array (Some []) ])
   (* username lookup is case-sensitive *)
   && Store.exec ["ACL"; "GETUSER"; "Getuser1"] = Resp.Array None
   (* missing / extra argument is a syntax error *)
   && Store.exec ["ACL"; "GETUSER"] = Resp.Error "ERR syntax error"
   && Store.exec ["ACL"; "GETUSER"; "default"; "extra"]
        = Resp.Error "ERR syntax error"
   (* lookup does not mutate the registry *)
   && (let before = Store.exec ["ACL"; "LIST"] in
       ignore (Store.exec ["ACL"; "GETUSER"; "getuser1"]);
       Store.exec ["ACL"; "LIST"] = before)
   (* acl|getuser category membership: @admin/@slow/@dangerous *)
   && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
         | Resp.Array (Some xs) ->
           List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
         | _ -> [] in
       List.mem "acl|getuser" (members "admin")
       && List.mem "acl|getuser" (members "slow")
       && List.mem "acl|getuser" (members "dangerous"))
   (* clean up the test user; afterwards it is gone again *)
   && Store.exec ["ACL"; "DELUSER"; "getuser1"] = Resp.Int 1L
   && Store.exec ["ACL"; "GETUSER"; "getuser1"] = Resp.Array None);
check "acl-dryrun-real" (Store.exec ["ACL";"DRYRUN";"default";"GET";"k"]=Resp.Bulk (Some "OK"));
check "function-real"
  (let bulk s = Resp.Bulk (Some s) in
   let is_err = function Resp.Error _ -> true | _ -> false in
   let code1 = "#!lua name=mylib1\nredis.register_function('myfunc1', function(keys, args) return 1 end)\nredis.register_function{function_name='myfunc2', callback=function(keys, args) return 2 end, flags={'no-writes'}}\n" in
   let code2 = "#!lua name=mylib2\nredis.register_function(\"otherfunc\", function(keys, args) return 3 end)\n" in
   Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK"
   && Store.exec ["FUNCTION"; "LIST"] = Resp.Array (Some [])
   (* LOAD parses metadata + both register_function forms *)
   && Store.exec ["FUNCTION"; "LOAD"; code1] = bulk "mylib1"
   && Store.exec ["function"; "load"; code2] = bulk "mylib2"
   (* duplicate library / duplicate function / bad metadata rejected *)
   && is_err (Store.exec ["FUNCTION"; "LOAD"; code1])
   && is_err (Store.exec ["FUNCTION"; "LOAD";
                "#!lua name=mylib3\nredis.register_function('myfunc1', function() end)\n"])
   && is_err (Store.exec ["FUNCTION"; "LOAD"; "redis.register_function('x', function() end)"])
   && is_err (Store.exec ["FUNCTION"; "LOAD"; "#!lua\nredis.register_function('x', function() end)"])
   && is_err (Store.exec ["FUNCTION"; "LOAD"; "#!python name=pylib\npass"])
   && is_err (Store.exec ["FUNCTION"; "LOAD"; "#!lua name=bad-name\nredis.register_function('x', function() end)"])
   (* LIST renders registry; LIBRARYNAME filter; WITHCODE adds code *)
   && Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"; "mylib1"]
        = Resp.Array (Some [Resp.Array (Some [
            bulk "library_name"; bulk "mylib1";
            bulk "engine"; bulk "LUA";
            bulk "functions";
            Resp.Array (Some [
              Resp.Array (Some [bulk "name"; bulk "myfunc1";
                                bulk "description"; Resp.Bulk None;
                                bulk "flags"; Resp.Array (Some [])]);
              Resp.Array (Some [bulk "name"; bulk "myfunc2";
                                bulk "description"; Resp.Bulk None;
                                bulk "flags";
                                Resp.Array (Some [bulk "no-writes"])]) ]) ])])
   && (match Store.exec ["FUNCTION"; "LIST"] with
       | Resp.Array (Some libs) -> List.length libs = 2 | _ -> false)
   && (match Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"; "nosuch"] with
       | Resp.Array (Some []) -> true | _ -> false)
   && (match Store.exec ["FUNCTION"; "LIST"; "WITHCODE";
                          "LIBRARYNAME"; "mylib2"] with
       | Resp.Array (Some [Resp.Array (Some fields)]) ->
         List.mem (bulk "library_code") fields
         && List.mem (bulk code2) fields
       | _ -> false)
   && is_err (Store.exec ["FUNCTION"; "LIST"; "BOGUS"])
   (* STATS counts libraries and functions *)
   && Store.exec ["FUNCTION"; "STATS"]
        = Resp.Array (Some [
            bulk "running_script"; Resp.Bulk None;
            bulk "engines";
            Resp.Array (Some [bulk "lua";
              Resp.Array (Some [bulk "libraries_count"; Resp.Int 2L;
                                bulk "functions_count"; Resp.Int 3L])]) ])
   (* DUMP/RESTORE round-trip: APPEND dup errors, REPLACE overwrites,
      FLUSH clears first, garbage payload rejected *)
   && (let payload = match Store.exec ["FUNCTION"; "DUMP"] with
         | Resp.Bulk (Some p) -> p | _ -> "" in
       payload <> ""
       && is_err (Store.exec ["FUNCTION"; "RESTORE"; payload])
       && Store.exec ["FUNCTION"; "RESTORE"; payload; "REPLACE"]
            = Resp.Simple "OK"
       && Store.exec ["FUNCTION"; "DELETE"; "mylib1"] = Resp.Simple "OK"
       && Store.exec ["FUNCTION"; "DELETE"; "mylib2"] = Resp.Simple "OK"
       && Store.exec ["FUNCTION"; "RESTORE"; payload; "APPEND"]
            = Resp.Simple "OK"
       && (match Store.exec ["FUNCTION"; "LIST"] with
           | Resp.Array (Some libs) -> List.length libs = 2 | _ -> false)
       && Store.exec ["FUNCTION"; "RESTORE"; payload; "FLUSH"]
            = Resp.Simple "OK"
       && is_err (Store.exec ["FUNCTION"; "RESTORE"; "garbage"])
       && is_err (Store.exec ["FUNCTION"; "RESTORE"; payload; "BOGUS"]))
   (* REPLACE swaps code under the same library name *)
   && Store.exec ["FUNCTION"; "LOAD"; "REPLACE";
                  "#!lua name=mylib1\nredis.register_function('newfunc', function() end)\n"]
        = bulk "mylib1"
   && (match Store.exec ["FUNCTION"; "STATS"] with
       | Resp.Array (Some [_; _; _;
           Resp.Array (Some [_; Resp.Array (Some
             [_; Resp.Int 2L; _; Resp.Int 2L])])]) -> true
       | _ -> false)
   (* DELETE missing errors; KILL is NOTBUSY; HELP lists subcommands *)
   && is_err (Store.exec ["FUNCTION"; "DELETE"; "nosuchlib"])
   && Store.exec ["FUNCTION"; "KILL"]
        = Resp.Error "NOTBUSY No scripts in execution right now."
   && (match Store.exec ["FUNCTION"; "HELP"] with
       | Resp.Array (Some lines) -> List.length lines = 10 | _ -> false)
   && is_err (Store.exec ["FUNCTION"])
   && is_err (Store.exec ["FUNCTION"; "BOGUS"])
   && is_err (Store.exec ["FUNCTION"; "FLUSH"; "BOGUS"])
   (* FLUSH [ASYNC] empties the registry *)
   && Store.exec ["FUNCTION"; "FLUSH"; "ASYNC"] = Resp.Simple "OK"
   && Store.exec ["FUNCTION"; "LIST"] = Resp.Array (Some [])
   (* category membership: scripting + slow, load also dangerous *)
   && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
         | Resp.Array (Some xs) ->
           List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
         | _ -> [] in
       List.mem "function|load" (members "scripting")
       && List.mem "function|list" (members "slow")
       && List.mem "function|load" (members "dangerous")
       && not (List.mem "function|list" (members "dangerous"))));

check "fcall-real"
  (let bulk s = Resp.Bulk (Some s) in
   let is_err = function Resp.Error _ -> true | _ -> false in
   let code =
     "#!lua name=fcalllib\n"
     ^ "local function shout(s) return string.upper(s) .. '!' end\n"
     ^ "redis.register_function('fc_echo', function(keys, args) return {keys[1], args[1], #keys, #args} end)\n"
     ^ "redis.register_function('fc_setget', function(keys, args) redis.call('SET', keys[1], args[1]) return redis.call('GET', keys[1]) end)\n"
     ^ "redis.register_function('fc_incrby', function(keys, args) local v = redis.call('INCRBY', keys[1], tonumber(args[1])) if v > 10 then return 'big:' .. v else return v end end)\n"
     ^ "redis.register_function{function_name='fc_ro', callback=function(keys, args) return redis.call('GET', keys[1]) end, flags={'no-writes'}}\n"
     ^ "redis.register_function{function_name='fc_ro_write', callback=function(keys, args) return redis.call('SET', keys[1], 'x') end, flags={'no-writes'}}\n"
     ^ "redis.register_function('fc_types', function(keys, args) return {true, false, 3.9, 's', redis.status_reply('FINE'), {1, 2}} end)\n"
     ^ "redis.register_function('fc_loop', function(keys, args) local sum = 0 for i = 1, tonumber(args[1]) do sum = sum + i end local t = {} for i, v in ipairs({'a','b'}) do t[i] = shout(v) end return {sum, t[1], t[2]} end)\n"
     ^ "redis.register_function('fc_pcall', function(keys, args) local r = redis.pcall('INCR', keys[1]) if type(r) == 'table' and r['err'] then return 'caught' end return r end)\n"
     ^ "redis.register_function('fc_missing', function(keys, args) local v = redis.call('GET', keys[1]) if v == false then return 'absent' end return v end)\n"
     ^ "redis.register_function('fc_err', function(keys, args) return redis.error_reply('ERR custom boom') end)\n"
     ^ "redis.register_function('fc_spin', function(keys, args) while true do end end)\n" in
   Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK"
   && Store.exec ["FLUSHALL"] = Resp.Simple "OK"
   && Store.exec ["FUNCTION"; "LOAD"; code] = bulk "fcalllib"
   (* keys/args split by numkeys; array reply; lengths *)
   && Store.exec ["FCALL"; "fc_echo"; "1"; "k1"; "a1"]
        = Resp.Array (Some [bulk "k1"; bulk "a1"; Resp.Int 1L; Resp.Int 1L])
   && Store.exec ["fcall"; "fc_echo"; "0"] 
        = Resp.Array (Some [Resp.Bulk None; Resp.Bulk None;
                            Resp.Int 0L; Resp.Int 0L])
   (* redis.call writes and reads back through the store *)
   && Store.exec ["FCALL"; "fc_setget"; "1"; "fk"; "fv"] = bulk "fv"
   && Store.exec ["GET"; "fk"] = bulk "fv"
   && Store.exec ["FCALL"; "fc_incrby"; "1"; "counter"; "7"] = Resp.Int 7L
   && Store.exec ["FCALL"; "fc_incrby"; "1"; "counter"; "7"] = bulk "big:14"
   (* no-writes function via FCALL and FCALL_RO; write attempt blocked
      in both, and the blocked write does not land *)
   && Store.exec ["FCALL"; "fc_ro"; "1"; "fk"] = bulk "fv"
   && Store.exec ["FCALL_RO"; "fc_ro"; "1"; "fk"] = bulk "fv"
   && is_err (Store.exec ["FCALL"; "fc_ro_write"; "1"; "fk"])
   && is_err (Store.exec ["FCALL_RO"; "fc_ro_write"; "1"; "fk"])
   && Store.exec ["GET"; "fk"] = bulk "fv"
   (* FCALL_RO refuses a function without the no-writes flag *)
   && is_err (Store.exec ["FCALL_RO"; "fc_echo"; "0"])
   (* Lua->RESP conversion: true->1, false->nil, float truncates,
      status_reply, nested array *)
   && Store.exec ["FCALL"; "fc_types"; "0"]
        = Resp.Array (Some [Resp.Int 1L; Resp.Bulk None; Resp.Int 3L;
                            bulk "s"; Resp.Simple "FINE";
                            Resp.Array (Some [Resp.Int 1L; Resp.Int 2L])])
   (* numeric + generic for, top-level local helper, string lib *)
   && Store.exec ["FCALL"; "fc_loop"; "0"; "5"]
        = Resp.Array (Some [Resp.Int 15L; bulk "A!"; bulk "B!"])
   (* redis.pcall catches a command error as an err table *)
   && Store.exec ["SET"; "notnum"; "abc"] = Resp.Simple "OK"
   && Store.exec ["FCALL"; "fc_pcall"; "1"; "notnum"] = bulk "caught"
   && Store.exec ["FCALL"; "fc_pcall"; "1"; "pcounter"] = Resp.Int 1L
   (* nil bulk arrives as Lua false; error_reply becomes an error *)
   && Store.exec ["FCALL"; "fc_missing"; "1"; "nosuchkey"] = bulk "absent"
   && Store.exec ["FCALL"; "fc_err"; "0"] = Resp.Error "ERR custom boom"
   (* unknown function / bad numkeys / arity *)
   && Store.exec ["FCALL"; "nosuchfn"; "0"]
        = Resp.Error "ERR Function not found"
   && is_err (Store.exec ["FCALL"; "fc_echo"; "x"])
   && is_err (Store.exec ["FCALL"; "fc_echo"; "2"; "onlyone"])
   && is_err (Store.exec ["FCALL"; "fc_echo"; "-1"])
   && is_err (Store.exec ["FCALL"])
   && is_err (Store.exec ["FCALL"; "fc_echo"])
   && is_err (Store.exec ["FCALL_RO"])
   (* runaway script hits the instruction budget, does not hang *)
   && is_err (Store.exec ["FCALL"; "fc_spin"; "0"])
   (* after FLUSH the function is gone again *)
   && Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK"
   && Store.exec ["FCALL"; "fc_echo"; "0"]
        = Resp.Error "ERR Function not found"
   (* category membership: scripting + slow *)
   && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
         | Resp.Array (Some xs) ->
           List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
         | _ -> [] in
       List.mem "fcall" (members "scripting")
       && List.mem "fcall_ro" (members "scripting")
       && List.mem "fcall" (members "slow")
       && List.mem "fcall_ro" (members "slow")
       && List.mem "fcall_ro" (members "read")
       && not (List.mem "fcall" (members "read"))));
check "eval-real" (Store.exec ["EVAL";"return ARGV[1]";"0";"hi"]=Resp.Bulk (Some "hi"));check "script-real" (match Store.exec ["SCRIPT";"LOAD";"return 1"] with Resp.Bulk (Some h)->String.length h=40 && Store.exec ["SCRIPT";"EXISTS";h]=Resp.Array (Some [Resp.Int 1L]) && Store.exec ["EVALSHA";h;"0"]=Resp.Int 1L && Store.exec ["SCRIPT";"FLUSH"]=Resp.Simple "OK" && Store.exec ["SCRIPT";"EXISTS";h]=Resp.Array (Some [Resp.Int 0L])|_->false);check "function-flush-delete-list-strong"
  (let bulk s = Resp.Bulk (Some s) in
   let is_err = function Resp.Error _ -> true | _ -> false in
   let lib_names = function
     | Resp.Array (Some libs) ->
       List.map (function
         | Resp.Array (Some (_ :: Resp.Bulk (Some n) :: _)) -> n
         | _ -> "?") libs
     | _ -> ["<not-array>"] in
   let code_alpha =
     "#!lua name=alpha\n"
     ^ "redis.register_function{function_name='a1', callback=function(keys, args) return 'A1' end, description='alpha one'}\n"
     ^ "redis.register_function{function_name='a2', callback=function(keys, args) return 'A2' end, flags={'no-writes'}}\n" in
   let code_alpine =
     "#!lua name=alpine\nredis.register_function('alp1', function(keys, args) return 'ALP' end)\n" in
   let code_beta =
     "#!lua name=beta\nredis.register_function('b1', function(keys, args) return 'B1' end)\n" in
   (* FLUSH on empty registry; LIST empty *)
   Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK"
   && Store.exec ["FUNCTION"; "LIST"] = Resp.Array (Some [])
   && Store.exec ["FUNCTION"; "LOAD"; code_alpha] = bulk "alpha"
   && Store.exec ["FUNCTION"; "LOAD"; code_alpine] = bulk "alpine"
   && Store.exec ["FUNCTION"; "LOAD"; code_beta] = bulk "beta"
   (* LIST all, sorted; LIBRARYNAME is a glob pattern, case-sensitive *)
   && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["alpha"; "alpine"; "beta"]
   && lib_names (Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"; "alp*"])
        = ["alpha"; "alpine"]
   && lib_names (Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"; "alpha"])
        = ["alpha"]
   && lib_names (Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"; "ALPHA"]) = []
   && lib_names (Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"; "a?pha"])
        = ["alpha"]
   && lib_names (Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"; "[ab]*"])
        = ["alpha"; "alpine"; "beta"]
   && lib_names (Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"; "*"])
        = ["alpha"; "alpine"; "beta"]
   && lib_names (Store.exec ["function"; "list"; "libraryname"; "b*"])
        = ["beta"]
   (* description/flags rendered; no library_code without WITHCODE *)
   && (let rec contains v = function
         | Resp.Array (Some xs) -> List.exists (contains v) xs
         | x -> x = v in
       match Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"; "alpha"] with
       | (Resp.Array (Some [Resp.Array (Some fields)]) as whole) ->
         not (List.mem (bulk "library_code") fields)
         && contains (bulk "alpha one") whole
         && contains (bulk "no-writes") whole
       | _ -> false)
   (* WITHCODE (either order, lowercase) adds the verbatim code *)
   && (match Store.exec ["FUNCTION"; "LIST"; "withcode";
                          "libraryname"; "beta"] with
       | Resp.Array (Some [Resp.Array (Some fields)]) ->
         List.mem (bulk "library_code") fields
         && List.mem (bulk code_beta) fields
       | _ -> false)
   (* LIST syntax errors *)
   && is_err (Store.exec ["FUNCTION"; "LIST"; "LIBRARYNAME"])
   && is_err (Store.exec ["FUNCTION"; "LIST"; "BOGUS"])
   && is_err (Store.exec ["FUNCTION"; "LIST"; "WITHCODE"; "extra"])
   (* DELETE removes exactly that library: LIST/FCALL/STATS follow *)
   && Store.exec ["FCALL"; "b1"; "0"] = bulk "B1"
   && Store.exec ["FUNCTION"; "DELETE"; "beta"] = Resp.Simple "OK"
   && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["alpha"; "alpine"]
   && Store.exec ["FCALL"; "b1"; "0"] = Resp.Error "ERR Function not found"
   && Store.exec ["FUNCTION"; "DELETE"; "beta"]
        = Resp.Error "ERR Library not found"
   && is_err (Store.exec ["FUNCTION"; "DELETE"])
   && is_err (Store.exec ["FUNCTION"; "DELETE"; "alpha"; "extra"])
   && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["alpha"; "alpine"]
   (* deleted function names are freed for re-registration elsewhere *)
   && Store.exec ["function"; "delete"; "alpine"] = Resp.Simple "OK"
   && Store.exec ["FUNCTION"; "LOAD";
                  "#!lua name=gamma\nredis.register_function('alp1', function(keys, args) return 'G1' end)\n"]
        = bulk "gamma"
   && Store.exec ["FCALL"; "alp1"; "0"] = bulk "G1"
   && (match Store.exec ["FUNCTION"; "STATS"] with
       | Resp.Array (Some [_; _; _;
           Resp.Array (Some [_; Resp.Array (Some
             [_; Resp.Int 2L; _; Resp.Int 3L])])]) -> true
       | _ -> false)
   (* bad FLUSH option errors and does not clear the registry *)
   && is_err (Store.exec ["FUNCTION"; "FLUSH"; "BOGUS"])
   && is_err (Store.exec ["FUNCTION"; "FLUSH"; "ASYNC"; "extra"])
   && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["alpha"; "gamma"]
   (* FLUSH SYNC/ASYNC (lowercase too) empties everything *)
   && Store.exec ["function"; "flush"; "sync"] = Resp.Simple "OK"
   && Store.exec ["FUNCTION"; "LIST"] = Resp.Array (Some [])
   && Store.exec ["FCALL"; "a1"; "0"] = Resp.Error "ERR Function not found"
   && (match Store.exec ["FUNCTION"; "STATS"] with
       | Resp.Array (Some [_; _; _;
           Resp.Array (Some [_; Resp.Array (Some
             [_; Resp.Int 0L; _; Resp.Int 0L])])]) -> true
       | _ -> false)
   && Store.exec ["FUNCTION"; "FLUSH"; "ASYNC"] = Resp.Simple "OK"
   (* same library/function names load again after FLUSH *)
   && Store.exec ["FUNCTION"; "LOAD"; code_alpha] = bulk "alpha"
   && Store.exec ["FCALL"; "a1"; "0"] = bulk "A1"
   && Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK");
check "function-dump-restore-strong"
  (let bulk s = Resp.Bulk (Some s) in
   let is_err = function Resp.Error _ -> true | _ -> false in
   let lib_names = function
     | Resp.Array (Some libs) ->
       List.map (function
         | Resp.Array (Some (_ :: Resp.Bulk (Some n) :: _)) -> n
         | _ -> "?") libs
     | _ -> ["<not-array>"] in
   let code_dr =
     "#!lua name=dr\nredis.register_function('drf', function(keys, args) return args[1] end)\n" in
   let code_dr2 =
     "#!lua name=dr2\nredis.register_function('drg', function(keys, args) return 'G' end)\n" in
   ignore (Store.exec ["FUNCTION"; "FLUSH"]);
   Store.exec ["FUNCTION"; "LOAD"; code_dr] = bulk "dr"
   && Store.exec ["FUNCTION"; "LOAD"; code_dr2] = bulk "dr2"
   && (match Store.exec ["FUNCTION"; "DUMP"] with
       | Resp.Bulk (Some p) ->
         (* default APPEND onto existing libraries errors, registry intact *)
         is_err (Store.exec ["FUNCTION"; "RESTORE"; p])
         && is_err (Store.exec ["function"; "restore"; p; "append"])
         && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["dr"; "dr2"]
         && Store.exec ["FCALL"; "drf"; "0"; "x"] = bulk "x"
         (* bad payload / bad mode / arity errors, registry intact *)
         && is_err (Store.exec ["FUNCTION"; "RESTORE"; "garbage"])
         && is_err (Store.exec ["FUNCTION"; "RESTORE"; p ^ "junk"])
         && is_err (Store.exec ["FUNCTION"; "RESTORE"; p; "BOGUS"])
         && is_err (Store.exec ["FUNCTION"; "RESTORE"; p; "APPEND"; "extra"])
         && is_err (Store.exec ["FUNCTION"; "RESTORE"])
         && is_err (Store.exec ["FUNCTION"; "DUMP"; "extra"])
         && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["dr"; "dr2"]
         (* APPEND is atomic: dr deleted but dr2 remains -> error, dr not back *)
         && Store.exec ["FUNCTION"; "DELETE"; "dr"] = Resp.Simple "OK"
         && is_err (Store.exec ["FUNCTION"; "RESTORE"; p; "APPEND"])
         && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["dr2"]
         (* REPLACE restores both libraries *)
         && Store.exec ["FUNCTION"; "RESTORE"; p; "replace"] = Resp.Simple "OK"
         && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["dr"; "dr2"]
         && Store.exec ["FCALL"; "drf"; "0"; "y"] = bulk "y"
         && Store.exec ["FCALL"; "drg"; "0"] = bulk "G"
         (* function-name clash with a surviving library: APPEND/REPLACE
            both error atomically, FLUSH clears the holder and succeeds *)
         && Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK"
         && Store.exec ["FUNCTION"; "LOAD";
              "#!lua name=holder\nredis.register_function('drf', function(keys, args) return 'H' end)\n"]
              = bulk "holder"
         && is_err (Store.exec ["FUNCTION"; "RESTORE"; p; "APPEND"])
         && is_err (Store.exec ["FUNCTION"; "RESTORE"; p; "REPLACE"])
         && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["holder"]
         && Store.exec ["FCALL"; "drf"; "0"] = bulk "H"
         && Store.exec ["function"; "restore"; p; "flush"] = Resp.Simple "OK"
         && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["dr"; "dr2"]
         && Store.exec ["FCALL"; "drf"; "0"; "z"] = bulk "z"
       | _ -> false)
   (* empty-registry dump: APPEND is a no-op, FLUSH empties *)
   && Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK"
   && (match Store.exec ["FUNCTION"; "DUMP"] with
       | Resp.Bulk (Some p0) ->
         Store.exec ["FUNCTION"; "LOAD"; code_dr] = bulk "dr"
         && Store.exec ["FUNCTION"; "RESTORE"; p0; "APPEND"] = Resp.Simple "OK"
         && lib_names (Store.exec ["FUNCTION"; "LIST"]) = ["dr"]
         && Store.exec ["FUNCTION"; "RESTORE"; p0; "FLUSH"] = Resp.Simple "OK"
         && Store.exec ["FUNCTION"; "LIST"] = Resp.Array (Some [])
         && is_err (Store.exec ["FCALL"; "drf"; "0"; "x"])
       | _ -> false));
check "function-kill-real"
  (let bulk s = Resp.Bulk (Some s) in
   let is_err = function Resp.Error _ -> true | _ -> false in
   let notbusy =
     Resp.Error "NOTBUSY No scripts in execution right now." in
   let killed =
     Resp.Error "ERR Script killed by user with FUNCTION KILL" in
   let unkillable = bulk
     "UNKILLABLE Sorry the script already executed write commands against the dataset. You can either wait the script termination or kill the server in a hard way using the SHUTDOWN NOSAVE command." in
   let code =
     "#!lua name=killlib\n"
     ^ "redis.register_function('kill_self', function(keys, args) local r = redis.call('FUNCTION', 'KILL') redis.call('SET', 'killkey', 'x') return 'alive' end)\n"
     ^ "redis.register_function('kill_pcall', function(keys, args) local ok, e = pcall(function() redis.call('FUNCTION', 'KILL') while true do end end) return 'alive' end)\n"
     ^ "redis.register_function('kill_after_write', function(keys, args) redis.call('SET', 'killw', '1') local r = redis.pcall('FUNCTION', 'KILL') return r['err'] end)\n"
     ^ "redis.register_function('kill_stats', function(keys, args) local s = redis.call('FUNCTION', 'STATS') return s[2][2] .. '|' .. s[2][4][1] .. '|' .. s[2][4][2] .. '|' .. type(s[2][6]) end)\n"
     ^ "redis.register_function('kill_inner', function(keys, args) redis.call('FUNCTION', 'KILL') return 'inner-alive' end)\n"
     ^ "redis.register_function('kill_outer', function(keys, args) local r = redis.pcall('FCALL', 'kill_inner', '0') redis.call('SET', 'killouter', 'x') return 'outer-alive' end)\n"
     ^ "redis.register_function('kill_writer', function(keys, args) redis.call('SET', 'killnw', '1') return 'wrote' end)\n"
     ^ "redis.register_function('kill_after_nested_read', function(keys, args) local v = redis.call('FCALL', 'kill_stats', '0') redis.call('FUNCTION', 'KILL') return 'alive' end)\n"
     ^ "redis.register_function('kill_after_nested_write', function(keys, args) redis.call('FCALL', 'kill_writer', '0') local r = redis.pcall('FUNCTION', 'KILL') return r['err'] end)\n" in
   ignore (Store.exec ["FUNCTION"; "FLUSH"]);
   ignore (Store.exec ["DEL"; "killkey"; "killw"; "killouter"; "killnw"]);
   (* idle: NOTBUSY (either case), arity error *)
   Store.exec ["FUNCTION"; "KILL"] = notbusy
   && Store.exec ["function"; "kill"] = notbusy
   && is_err (Store.exec ["FUNCTION"; "KILL"; "extra"])
   && Store.exec ["FUNCTION"; "LOAD"; code] = bulk "killlib"
   && Store.exec ["FUNCTION"; "KILL"] = notbusy
   (* STATS sees the running function: name, command, duration *)
   && Store.exec ["FCALL"; "kill_stats"; "0"]
        = bulk "kill_stats|FCALL|kill_stats|number"
   (* kill before any write: execution stops, later SET never runs *)
   && Store.exec ["FCALL"; "kill_self"; "0"] = killed
   && Store.exec ["GET"; "killkey"] = Resp.Bulk None
   (* Lua pcall cannot swallow a kill *)
   && Store.exec ["FCALL"; "kill_pcall"; "0"] = killed
   (* kill after a write: UNKILLABLE, function runs to completion *)
   && Store.exec ["FCALL"; "kill_after_write"; "0"] = unkillable
   && Store.exec ["GET"; "killw"] = bulk "1"
   (* killing a nested function terminates the enclosing one too,
      even through redis.pcall *)
   && Store.exec ["FCALL"; "kill_outer"; "0"] = killed
   && Store.exec ["GET"; "killouter"] = Resp.Bulk None
   (* a nested read-only FCALL does not make the caller unkillable *)
   && Store.exec ["FCALL"; "kill_after_nested_read"; "0"] = killed
   (* writes by a nested function count against the caller *)
   && Store.exec ["FCALL"; "kill_after_nested_write"; "0"] = unkillable
   && Store.exec ["GET"; "killnw"] = bulk "1"
   (* state cleared afterwards: idle again, registry intact *)
   && Store.exec ["FUNCTION"; "KILL"] = notbusy
   && (match Store.exec ["FUNCTION"; "STATS"] with
       | Resp.Array (Some [_; Resp.Bulk None; _; _]) -> true
       | _ -> false)
   && Store.exec ["FCALL"; "kill_stats"; "0"]
        = bulk "kill_stats|FCALL|kill_stats|number"
   && Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK");
check "function-stats-real" (match Store.exec ["FUNCTION";"STATS"] with Resp.Array (Some l)->List.length l>=2|_->false);
check "function-help-real"
  (let bulk s = Resp.Bulk (Some s) in
   let expected =
     Resp.Array (Some (List.map bulk
       ["FUNCTION <subcommand> [<arg> ...]. Subcommands are:";
        "DELETE <library-name>\n    Delete the library and all its functions.";
        "DUMP\n    Return a serialized payload representing the loaded libraries. The payload can be used with FUNCTION RESTORE.";
        "FLUSH [ASYNC|SYNC]\n    Delete all libraries.";
        "HELP\n    Print this help.";
        "KILL\n    Kill the currently executing function.";
        "LIST [LIBRARYNAME <library-name-pattern>] [WITHCODE]\n    Return information about all libraries.";
        "LOAD [REPLACE] <function-code>\n    Create a library with the given code. Note that the library name is extracted from the code and not provided as an argument.";
        "RESTORE <payload> [FLUSH|APPEND|REPLACE]\n    Restore libraries from the given payload.";
        "STATS\n    Return information about the currently running function and available engines."])) in
   Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK"
   && Store.exec ["FUNCTION"; "HELP"] = expected
   && Store.exec ["function"; "help"] = expected
   && Store.exec ["FuNcTiOn"; "HeLp"] = expected
   && Store.exec ["FUNCTION"; "HELP"; "extra"]
        = Resp.Error "ERR syntax error"
   && Store.exec ["FUNCTION"; "HELP"; "x"; "y"]
        = Resp.Error "ERR syntax error"
   (* help does not mutate the library registry *)
   && Store.exec ["FUNCTION"; "LOAD";
                  "#!lua name=helplib\nredis.register_function('help_fn', function() return 'alive' end)\n"]
        = bulk "helplib"
   && (let before = Store.exec ["FUNCTION"; "LIST"] in
       Store.exec ["FUNCTION"; "HELP"] = expected
       && Store.exec ["FUNCTION"; "LIST"] = before)
   && Store.exec ["FCALL"; "help_fn"; "0"] = bulk "alive"
   (* same reply on a connection *)
   && (let c = Store.make_conn () in
       Store.exec_conn c ["function"; "help"] = expected
       && Store.exec_conn c ["FUNCTION"; "HELP"; "extra"]
            = Resp.Error "ERR syntax error")
   (* function|help ACL categories: @slow/@scripting, not @dangerous *)
   && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
         | Resp.Array (Some xs) ->
           List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
         | _ -> [] in
       List.mem "function|help" (members "slow")
       && List.mem "function|help" (members "scripting")
       && not (List.mem "function|help" (members "dangerous")))
   && Store.exec ["FUNCTION"; "FLUSH"] = Resp.Simple "OK");
check "script-help-real"
  (let bulk s = Resp.Bulk (Some s) in
   let expected =
     Resp.Array (Some (List.map bulk
       ["SCRIPT <subcommand> [<arg> ...]. Subcommands are:";
        "DEBUG <YES|SYNC|NO>\n    Set the debug mode for executed scripts.";
        "EXISTS <sha1> [<sha1> ...]\n    Check existence of scripts in the script cache.";
        "FLUSH [ASYNC|SYNC]\n    Flush the Lua scripts cache.";
        "HELP\n    Print this help.";
        "KILL\n    Kill the currently executing script.";
        "LOAD <script>\n    Load a script into the scripts cache without executing it."])) in
   Store.exec ["SCRIPT"; "HELP"] = expected
   && Store.exec ["script"; "help"] = expected
   && Store.exec ["ScRiPt"; "HeLp"] = expected
   && Store.exec ["SCRIPT"; "HELP"; "extra"]
        = Resp.Error "ERR syntax error"
   && Store.exec ["SCRIPT"; "HELP"; "x"; "y"]
        = Resp.Error "ERR syntax error"
   (* help does not mutate the script cache *)
   && (match Store.exec ["SCRIPT"; "LOAD"; "return 7"] with
       | Resp.Bulk (Some h) ->
         Store.exec ["SCRIPT"; "HELP"] = expected
         && Store.exec ["SCRIPT"; "EXISTS"; h]
              = Resp.Array (Some [Resp.Int 1L])
         && Store.exec ["EVALSHA"; h; "0"] = Resp.Int 7L
       | _ -> false)
   (* same reply on a connection *)
   && (let c = Store.make_conn () in
       Store.exec_conn c ["script"; "help"] = expected
       && Store.exec_conn c ["SCRIPT"; "HELP"; "extra"]
            = Resp.Error "ERR syntax error")
   (* script|help ACL categories: @slow/@scripting, not @dangerous *)
   && (let members cat = match Store.exec ["ACL"; "CAT"; cat] with
         | Resp.Array (Some xs) ->
           List.map (function Resp.Bulk (Some x) -> x | _ -> "?") xs
         | _ -> [] in
       List.mem "script|help" (members "slow")
       && List.mem "script|help" (members "scripting")
       && not (List.mem "script|help" (members "dangerous")))
   && Store.exec ["SCRIPT"; "FLUSH"] = Resp.Simple "OK");
check "script-kill-real"
  (let bulk s = Resp.Bulk (Some s) in
   let is_err = function Resp.Error _ -> true | _ -> false in
   let notbusy =
     Resp.Error "NOTBUSY No scripts in execution right now." in
   let killed =
     Resp.Error "ERR Script killed by user with SCRIPT KILL" in
   let unkillable = bulk
     "UNKILLABLE Sorry the script already executed write commands against the dataset. You can either wait the script termination or kill the server in a hard way using the SHUTDOWN NOSAVE command." in
   ignore (Store.exec ["DEL"; "skillkey"; "skillw"; "skillouter"]);
   (* idle: NOTBUSY either case, arity error *)
   Store.exec ["SCRIPT"; "KILL"] = notbusy
   && Store.exec ["script"; "kill"] = notbusy
   && is_err (Store.exec ["SCRIPT"; "KILL"; "extra"])
   (* kill before any write: stops, later SET never runs *)
   && Store.exec ["EVAL";
        "local r = redis.call('SCRIPT', 'KILL') redis.call('SET', 'skillkey', 'x') return 'alive'";
        "0"] = killed
   && Store.exec ["GET"; "skillkey"] = Resp.Bulk None
   (* Lua pcall cannot swallow a kill *)
   && Store.exec ["EVAL";
        "local ok, e = pcall(function() redis.call('SCRIPT', 'KILL') while true do end end) return 'alive'";
        "0"] = killed
   (* kill after a write: UNKILLABLE, script runs to completion *)
   && Store.exec ["EVAL";
        "redis.call('SET', 'skillw', '1') local r = redis.pcall('SCRIPT', 'KILL') return r['err']";
        "0"] = unkillable
   && Store.exec ["GET"; "skillw"] = bulk "1"
   (* SCRIPT KILL does not kill a running function, and vice versa *)
   && Store.exec ["EVAL";
        "local r = redis.pcall('FUNCTION', 'KILL') return r['err']";
        "0"] = bulk "NOTBUSY No scripts in execution right now."
   (* killing a nested script terminates the enclosing script too *)
   && Store.exec ["EVAL";
        "local r = redis.pcall('EVAL', \"redis.call('SCRIPT', 'KILL') return 'inner'\", '0') redis.call('SET', 'skillouter', 'x') return 'outer-alive'";
        "0"] = killed
   && Store.exec ["GET"; "skillouter"] = Resp.Bulk None
   (* EVALSHA path kills the same way *)
   && (match Store.exec ["SCRIPT"; "LOAD";
          "redis.call('SCRIPT', 'KILL') return 'alive'"] with
       | Resp.Bulk (Some sha) ->
         Store.exec ["EVALSHA"; sha; "0"] = killed
       | _ -> false)
   (* state cleared afterwards: idle again, normal EVAL still works *)
   && Store.exec ["SCRIPT"; "KILL"] = notbusy
   && Store.exec ["EVAL"; "return 'ok'"; "0"] = bulk "ok"
   (* ACL: script|kill in slow/scripting/dangerous like function|kill *)
   && (match Store.exec ["ACL"; "CAT"; "scripting"] with
       | Resp.Array (Some ms) ->
         List.mem (bulk "script|kill") ms
       | _ -> false));
check "script-debug-real"
  (let bulk x = Resp.Bulk (Some x) in
   let ok = Resp.Simple "OK" in
   let syntax = Resp.Error "ERR syntax error" in
   let badmode = Resp.Error "ERR Use SCRIPT DEBUG YES/SYNC/NO" in
   ignore (Store.exec ["SET"; "sdbg"; "orig"]);
   ignore (Store.exec ["HSET"; "sdbgh"; "f"; "orig"]);
   (* arity / mode validation, exact Redis errors *)
   Store.exec ["SCRIPT"; "DEBUG"] = syntax
   && Store.exec ["SCRIPT"; "DEBUG"; "YES"; "extra"] = syntax
   && Store.exec ["SCRIPT"; "DEBUG"; "MAYBE"] = badmode
   (* YES: forked-child semantics -- script sees its own writes and
      returns normally, but nothing reaches the real dataset *)
   && Store.exec ["SCRIPT"; "DEBUG"; "yes"] = ok
   && Store.exec ["SCRIPT"; "DEBUG"; "MAYBE"] = badmode
   (* invalid mode above must not clear YES *)
   && Store.exec ["EVAL";
        "redis.call('SET', 'sdbg', 'changed') redis.call('SET', 'sdbgnew', 'x') redis.call('HSET', 'sdbgh', 'f', 'changed') redis.call('LPUSH', 'sdbgl', 'x') return redis.call('GET', 'sdbgnew')";
        "0"] = bulk "x"
   && Store.exec ["GET"; "sdbg"] = bulk "orig"
   && Store.exec ["GET"; "sdbgnew"] = Resp.Bulk None
   && Store.exec ["HGET"; "sdbgh"; "f"] = bulk "orig"
   && Store.exec ["TYPE"; "sdbgl"] = Resp.Simple "none"
   (* a script LOADed inside the forked child is invisible afterwards *)
   && (match Store.exec ["EVAL";
           "return redis.call('SCRIPT', 'LOAD', 'return 4242')"; "0"] with
       | Resp.Bulk (Some sha) ->
         Store.exec ["SCRIPT"; "EXISTS"; sha] = Resp.Array (Some [Resp.Int 0L])
       | _ -> false)
   (* writes before a script error are discarded too *)
   && (match Store.exec ["EVAL";
           "redis.call('SET', 'sdbg', 'changed') error('boom')"; "0"] with
       | Resp.Error _ -> Store.exec ["GET"; "sdbg"] = bulk "orig"
       | _ -> false)
   (* SYNC: synchronous debugging, writes persist *)
   && Store.exec ["SCRIPT"; "DEBUG"; "SYNC"] = ok
   && Store.exec ["EVAL"; "redis.call('SET', 'sdbg', 'sync') return 'done'"; "0"]
      = bulk "done"
   && Store.exec ["GET"; "sdbg"] = bulk "sync"
   (* NO: normal execution, writes persist *)
   && Store.exec ["SCRIPT"; "DEBUG"; "NO"] = ok
   && Store.exec ["EVAL"; "redis.call('SET', 'sdbg', 'plain') return 'done'"; "0"]
      = bulk "done"
   && Store.exec ["GET"; "sdbg"] = bulk "plain"
   (* per-connection: YES on one conn does not affect another, and
      RESET clears it *)
   && (let ca = Store.make_conn () and cb = Store.make_conn () in
       Store.exec_conn ca ["SCRIPT"; "DEBUG"; "YES"] = ok
       && Store.exec_conn cb ["EVAL";
            "redis.call('SET', 'sdbg', 'from-b') return 'done'"; "0"] = bulk "done"
       && Store.exec ["GET"; "sdbg"] = bulk "from-b"
       && Store.exec_conn ca ["EVAL";
            "redis.call('SET', 'sdbg', 'from-a') return 'done'"; "0"] = bulk "done"
       && Store.exec ["GET"; "sdbg"] = bulk "from-b"
       && Store.exec_conn ca ["RESET"] = Resp.Simple "RESET"
       && Store.exec_conn ca ["EVAL";
            "redis.call('SET', 'sdbg', 'after-reset') return 'done'"; "0"]
          = bulk "done"
       && Store.exec ["GET"; "sdbg"] = bulk "after-reset"));
(* COMMAND: real table, COUNT/LIST/INFO/DOCS mutually consistent *)
 (let arr = function Resp.Array (Some l) -> l | _ -> [] in
  let bulks l = List.filter_map (function Resp.Bulk (Some s) -> Some s | _ -> None) l in
  let all = arr (Store.exec ["COMMAND"]) in
  let count = match Store.exec ["COMMAND"; "COUNT"] with Resp.Int n -> Int64.to_int n | _ -> -1 in
  let names = bulks (arr (Store.exec ["COMMAND"; "LIST"])) in
  check "command-count-eq" (count = List.length all && count = List.length names && count >= 200);
  check "command-names-unique"
    (List.length (List.sort_uniq compare names) = List.length names);
  check "command-names-cover"
    (List.for_all (fun n -> List.mem n names)
       ["get"; "set"; "del"; "ping"; "eval"; "fcall"; "function"; "script";
        "acl"; "client"; "memory"; "object"; "xadd"; "zadd"; "hset";
        "subscribe"; "command"; "config"; "slowlog"; "geoadd"; "geohash"; "pfadd"]);
  check "command-no-phantom"
    (List.for_all (fun n -> not (List.mem n names))
       ["cluster"; "migrate"; "shutdown"; "bzpopmax"]);
  check "command-entries-wellformed"
    (List.for_all (function
       | Resp.Array (Some [Resp.Bulk (Some _); Resp.Int arity;
           Resp.Array (Some flags); Resp.Int _; Resp.Int _; Resp.Int _;
           Resp.Array (Some cats); Resp.Array (Some _);
           Resp.Array (Some _); Resp.Array (Some _)]) ->
         arity <> 0L && flags <> [] && cats <> []
       | _ -> false) all);
  let info1 n = match arr (Store.exec ["COMMAND"; "INFO"; n]) with [x] -> x | _ -> Resp.Array None in
  check "command-info-get"
    (match info1 "get" with
     | Resp.Array (Some [Resp.Bulk (Some "get"); Resp.Int 2L;
         Resp.Array (Some flags); Resp.Int 1L; Resp.Int 1L; Resp.Int 1L;
         _; _; _; _]) -> List.mem (Resp.Bulk (Some "readonly")) flags
     | _ -> false);
  check "command-info-set-write"
    (match info1 "SET" with
     | Resp.Array (Some [Resp.Bulk (Some "set"); Resp.Int (-3L);
         Resp.Array (Some flags); _; _; _; _; _; _; _]) ->
       List.mem (Resp.Bulk (Some "write")) flags
     | _ -> false);
  check "command-info-unknown" (info1 "nosuchcmd" = Resp.Array None);
  check "command-info-all"
    (List.length (arr (Store.exec ["COMMAND"; "INFO"])) = count);
  let docs = arr (Store.exec ["COMMAND"; "DOCS"; "get"; "set"]) in
  check "command-docs"
    (match docs with
     | [Resp.Bulk (Some "get"); Resp.Array (Some fields); Resp.Bulk (Some "set"); _] ->
       (match fields with
        | Resp.Bulk (Some "summary") :: Resp.Bulk (Some s) :: _ ->
          String.length s > 10
        | _ -> false)
       && List.mem (Resp.Bulk (Some "string")) fields
     | _ -> false);
  check "command-docs-all"
    (List.length (arr (Store.exec ["COMMAND"; "DOCS"])) = 2 * count);
  let read_names = bulks (arr (Store.exec
    ["COMMAND"; "LIST"; "FILTERBY"; "ACLCAT"; "read"])) in
  check "command-list-aclcat"
    (List.mem "get" read_names && not (List.mem "set" read_names));
  let g_names = bulks (arr (Store.exec
    ["COMMAND"; "LIST"; "FILTERBY"; "PATTERN"; "g*"])) in
  check "command-list-pattern"
    (List.mem "get" g_names && List.mem "geoadd" g_names
     && not (List.mem "set" g_names));
  check "command-list-module-empty"
    (Store.exec ["COMMAND"; "LIST"; "FILTERBY"; "MODULE"; "x"]
     = Resp.Array (Some []));
  check "command-getkeys"
    (Store.exec ["COMMAND"; "GETKEYS"; "SET"; "k1"; "v"]
     = Resp.Array (Some [Resp.Bulk (Some "k1")])
     && Store.exec ["COMMAND"; "GETKEYS"; "DEL"; "a"; "b"]
        = Resp.Array (Some [Resp.Bulk (Some "a"); Resp.Bulk (Some "b")]));
  check "command-getkeysandflags"
    (Store.exec ["COMMAND"; "GETKEYSANDFLAGS"; "GET"; "k1"]
     = Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "k1");
         Resp.Array (Some [Resp.Bulk (Some "RO")])])]));
  check "command-help"
    (List.length (arr (Store.exec ["COMMAND"; "HELP"])) >= 10);
  check "command-unknown-sub"
    (match Store.exec ["COMMAND"; "NOSUCH"] with Resp.Error _ -> true | _ -> false));
check "geohash-exact-redis"
  (ignore (Store.exec ["GEOADD";"Sicily";"13.361389";"38.115556";"Palermo";
                        "15.087269";"37.502669";"Catania"]);
   Store.exec ["GEOHASH";"Sicily";"Palermo";"Catania";"nope"]
   = Resp.Array (Some [Resp.Bulk (Some "sqc8b49rny0");
                       Resp.Bulk (Some "sqdtr74hyu0"); Resp.Bulk None])
   && (match Store.exec ["GEOHASH";"Sicily"] with Resp.Error _ -> true | _ -> false)
   && (ignore (Store.exec ["SET";"ghstr";"v"]);
       match Store.exec ["GEOHASH";"ghstr";"m"] with
       | Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE"
       | _ -> false)
   && Store.exec ["GEOHASH";"nosuchkey";"m"]
      = Resp.Array (Some [Resp.Bulk None]));
check "geohash-command-table"
  (match Store.exec ["COMMAND";"INFO";"geohash"] with
   | Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "geohash");
       Resp.Int (-3L); Resp.Array (Some flags); Resp.Int 1L; Resp.Int 1L;
       Resp.Int 1L; Resp.Array (Some cats); _; _; _])]) ->
     List.mem (Resp.Bulk (Some "readonly")) flags
     && List.mem (Resp.Bulk (Some "@geo")) cats
     && List.mem (Resp.Bulk (Some "@read")) cats
     && List.mem (Resp.Bulk (Some "@slow")) cats
   | _ -> false);
check "sort-ro-real"
  (ignore (Store.exec ["DEL";"srol"]);
   ignore (Store.exec ["RPUSH";"srol";"10";"2";"1"]);
   Store.exec ["SORT_RO";"srol"]
     = Resp.Array (Some [Resp.Bulk (Some "1"); Resp.Bulk (Some "2");
                         Resp.Bulk (Some "10")])
   && Store.exec ["SORT_RO";"srol";"DESC";"LIMIT";"0";"2"]
      = Resp.Array (Some [Resp.Bulk (Some "10"); Resp.Bulk (Some "2")])
   && Store.exec ["SORT_RO";"sro-missing"] = Resp.Array (Some [])
   && (ignore (Store.exec ["SADD";"sros";"b";"a"]);
       Store.exec ["SORT_RO";"sros";"ALPHA"]
       = Resp.Array (Some [Resp.Bulk (Some "a"); Resp.Bulk (Some "b")]))
   && (ignore (Store.exec ["SET";"srostr";"v"]);
       match Store.exec ["SORT_RO";"srostr"] with
       | Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE"
       | _ -> false)
   && (match Store.exec ["SORT_RO"] with Resp.Error _ -> true | _ -> false));
check "sort-ro-store-rejected"
  (ignore (Store.exec ["DEL";"srodst"]);
   Store.exec ["SORT_RO";"srol";"STORE";"srodst"]
     = Resp.Error "ERR SORT_RO does not support the STORE option"
   && Store.exec ["EXISTS";"srodst"] = Resp.Int 0L
   && Store.exec ["LRANGE";"srol";"0";"-1"]
      = Resp.Array (Some [Resp.Bulk (Some "10"); Resp.Bulk (Some "2");
                          Resp.Bulk (Some "1")]));
check "sort-ro-command-table"
  (match Store.exec ["COMMAND";"INFO";"sort_ro"] with
   | Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "sort_ro");
       Resp.Int (-2L); Resp.Array (Some flags); Resp.Int 1L; Resp.Int 1L;
       Resp.Int 1L; Resp.Array (Some cats); _; _; _])]) ->
     List.mem (Resp.Bulk (Some "readonly")) flags
     && List.mem (Resp.Bulk (Some "@read")) cats
     && List.mem (Resp.Bulk (Some "@slow")) cats
     && List.mem (Resp.Bulk (Some "@generic")) cats
     && not (List.mem (Resp.Bulk (Some "@write")) cats)
   | _ -> false);
check "sort-ro-acl-cat"
  (let mem cat = match Store.exec ["ACL";"CAT";cat] with
     | Resp.Array (Some xs) -> List.mem (Resp.Bulk (Some "sort_ro")) xs
     | _ -> false in
   mem "read" && mem "keyspace" && mem "slow" && not (mem "dangerous")
   && not (mem "write"));
check "move-real"
  (ignore (Store.exec ["SELECT"; "0"]);
   ignore (Store.exec ["SET"; "mvk"; "v"]);
   Store.exec ["EXPIRE"; "mvk"; "100"] = Resp.Int 1L
   && Store.exec ["MOVE"; "mvk"; "1"] = Resp.Int 1L
   && Store.exec ["EXISTS"; "mvk"] = Resp.Int 0L
   && Store.exec ["GET"; "mvk"] = Resp.Bulk None
   && Store.exec ["SELECT"; "1"] = Resp.Simple "OK"
   && Store.exec ["GET"; "mvk"] = Resp.Bulk (Some "v")
   && (match Store.exec ["TTL"; "mvk"] with
       | Resp.Int t -> t > 0L && t <= 100L | _ -> false)
   && Store.exec ["DEL"; "mvk"] = Resp.Int 1L
   && Store.exec ["SELECT"; "0"] = Resp.Simple "OK");
check "move-dest-exists"
  (ignore (Store.exec ["SET"; "mvk2"; "src"]);
   ignore (Store.exec ["SELECT"; "1"]);
   ignore (Store.exec ["SET"; "mvk2"; "dst"]);
   ignore (Store.exec ["SELECT"; "0"]);
   Store.exec ["MOVE"; "mvk2"; "1"] = Resp.Int 0L
   && Store.exec ["GET"; "mvk2"] = Resp.Bulk (Some "src")
   && Store.exec ["SELECT"; "1"] = Resp.Simple "OK"
   && Store.exec ["GET"; "mvk2"] = Resp.Bulk (Some "dst")
   && Store.exec ["DEL"; "mvk2"] = Resp.Int 1L
   && Store.exec ["SELECT"; "0"] = Resp.Simple "OK"
   && Store.exec ["DEL"; "mvk2"] = Resp.Int 1L);
check "move-hash-and-errors"
  (ignore (Store.exec ["HSET"; "mvh"; "f"; "v"]);
   Store.exec ["MOVE"; "mvh"; "2"] = Resp.Int 1L
   && Store.exec ["TYPE"; "mvh"] = Resp.Simple "none"
   && Store.exec ["SELECT"; "2"] = Resp.Simple "OK"
   && Store.exec ["HGET"; "mvh"; "f"] = Resp.Bulk (Some "v")
   && Store.exec ["DEL"; "mvh"] = Resp.Int 1L
   && Store.exec ["SELECT"; "0"] = Resp.Simple "OK"
   && Store.exec ["MOVE"; "mv-missing"; "1"] = Resp.Int 0L
   && (match Store.exec ["MOVE"; "mv-missing"; "0"] with
       | Resp.Error _ -> true | _ -> false)
   && (match Store.exec ["MOVE"; "mv-missing"; "16"] with
       | Resp.Error _ -> true | _ -> false)
   && (match Store.exec ["MOVE"; "mv-missing"; "-1"] with
       | Resp.Error _ -> true | _ -> false)
   && (match Store.exec ["MOVE"; "mv-missing"; "x"] with
       | Resp.Error _ -> true | _ -> false)
   && (match Store.exec ["MOVE"; "onlykey"] with
       | Resp.Error _ -> true | _ -> false)
   && (match Store.exec ["MOVE"; "k"; "1"; "extra"] with
       | Resp.Error _ -> true | _ -> false));
check "move-conn-db-isolation"
  (let c = Store.make_conn () in
   Store.exec_conn c ["SELECT"; "5"] = Resp.Simple "OK"
   && Store.exec_conn c ["SET"; "mvc"; "cv"] = Resp.Simple "OK"
   && Store.exec ["GET"; "mvc"] = Resp.Bulk None
   && Store.exec_conn c ["GET"; "mvc"] = Resp.Bulk (Some "cv")
   && Store.exec_conn c ["MOVE"; "mvc"; "6"] = Resp.Int 1L
   && Store.exec_conn c ["GET"; "mvc"] = Resp.Bulk None
   && Store.exec_conn c ["SELECT"; "6"] = Resp.Simple "OK"
   && Store.exec_conn c ["GET"; "mvc"] = Resp.Bulk (Some "cv")
   && Store.exec_conn c ["DEL"; "mvc"] = Resp.Int 1L
   && Store.exec_conn c ["SELECT"; "0"] = Resp.Simple "OK");
check "move-flush-isolation"
  (ignore (Store.exec ["SELECT"; "0"]);
   ignore (Store.exec ["SET"; "mvkeep"; "keep"]);
   ignore (Store.exec ["SET"; "mvfa"; "x"]);
   Store.exec ["MOVE"; "mvfa"; "4"] = Resp.Int 1L
   && Store.exec ["SELECT"; "3"] = Resp.Simple "OK"
   && Store.exec ["FLUSHDB"] = Resp.Simple "OK"
   && Store.exec ["SELECT"; "0"] = Resp.Simple "OK"
   && Store.exec ["GET"; "mvkeep"] = Resp.Bulk (Some "keep")
   && Store.exec ["FLUSHALL"] = Resp.Simple "OK"
   && Store.exec ["SELECT"; "4"] = Resp.Simple "OK"
   && Store.exec ["EXISTS"; "mvfa"] = Resp.Int 0L
   && Store.exec ["SELECT"; "0"] = Resp.Simple "OK"
   && Store.exec ["EXISTS"; "mvkeep"] = Resp.Int 0L);
check "move-command-table"
  (match Store.exec ["COMMAND"; "INFO"; "move"] with
   | Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "move");
       Resp.Int 3L; Resp.Array (Some flags); Resp.Int 1L; Resp.Int 1L;
       Resp.Int 1L; Resp.Array (Some cats); _; _; _])]) ->
     List.mem (Resp.Bulk (Some "write")) flags
     && List.mem (Resp.Bulk (Some "fast")) flags
     && List.mem (Resp.Bulk (Some "@write")) cats
     && List.mem (Resp.Bulk (Some "@fast")) cats
   | _ -> false);
check "move-acl-cat"
  (let mem cat = match Store.exec ["ACL"; "CAT"; cat] with
     | Resp.Array (Some xs) -> List.mem (Resp.Bulk (Some "move")) xs
     | _ -> false in
   mem "keyspace" && mem "write" && mem "fast" && not (mem "read"));
check "bzpopmin-real" (ignore (Store.exec ["ZADD";"bzk";"1";"a";"2";"b"]); match Store.exec ["BZPOPMIN";"bzk";"0"] with Resp.Array (Some [Resp.Bulk (Some "bzk");Resp.Bulk (Some "a");_])->true|_->false);check "bzpopmin-timeout0-blocks-until-data"
  (ignore (Store.exec ["DEL"; "bz0min"]);
   let result = ref (Resp.Error "pending") in
   let t0 = Unix.gettimeofday () in
   let th = Thread.create (fun () -> result := Store.exec ["BZPOPMIN"; "bz0min"; "0"]) () in
   Unix.sleepf 0.25;
   let still_blocked = !result = Resp.Error "pending" in
   ignore (Store.exec ["ZADD"; "bz0min"; "3"; "m3"]);
   Thread.join th;
   still_blocked && Unix.gettimeofday () -. t0 >= 0.2
   && (match !result with
       | Resp.Array (Some [Resp.Bulk (Some "bz0min"); Resp.Bulk (Some "m3"); _]) -> true
       | _ -> false));
check "bzpopmax-timeout0-blocks-until-data"
  (ignore (Store.exec ["DEL"; "bz0max"]);
   let result = ref (Resp.Error "pending") in
   let th = Thread.create (fun () -> result := Store.exec ["BZPOPMAX"; "bz0max"; "0"]) () in
   Unix.sleepf 0.25;
   let still_blocked = !result = Resp.Error "pending" in
   ignore (Store.exec ["ZADD"; "bz0max"; "9"; "m9"]);
   Thread.join th;
   still_blocked
   && (match !result with
       | Resp.Array (Some [Resp.Bulk (Some "bz0max"); Resp.Bulk (Some "m9"); _]) -> true
       | _ -> false));
check "bzpopmin-timeout-positive-expires"
  (ignore (Store.exec ["DEL"; "bzexp"]);
   let t0 = Unix.gettimeofday () in
   let r = Store.exec ["BZPOPMIN"; "bzexp"; "0.2"] in
   let elapsed = Unix.gettimeofday () -. t0 in
   r = Resp.Array None && elapsed >= 0.15 && elapsed < 2.0);
check "bzpopmin-timeout-invalid"
  (match Store.exec ["BZPOPMIN"; "bzexp"; "abc"] with Resp.Error _ -> true | _ -> false);
check "bzpopmax-timeout-negative"
  (match Store.exec ["BZPOPMAX"; "bzexp"; "-1"] with Resp.Error _ -> true | _ -> false);
check "blpop-real" (ignore (Store.exec ["RPUSH";"blk";"a";"b"]); Store.exec ["BLPOP";"blk";"0"]=Resp.Array (Some [Resp.Bulk (Some "blk");Resp.Bulk (Some "a")]) && Store.exec ["BRPOP";"blk";"0"]=Resp.Array (Some [Resp.Bulk (Some "blk");Resp.Bulk (Some "b")]) && Store.exec ["EXISTS";"blk"]=Resp.Int 0L);
check "blpop-multikey-order" (ignore (Store.exec ["DEL";"blk1";"blk2"]); ignore (Store.exec ["RPUSH";"blk2";"x"]); ignore (Store.exec ["RPUSH";"blk1";"y"]); Store.exec ["BLPOP";"blk1";"blk2";"0"]=Resp.Array (Some [Resp.Bulk (Some "blk1");Resp.Bulk (Some "y")]) && Store.exec ["BRPOP";"blk-missing";"blk2";"0"]=Resp.Array (Some [Resp.Bulk (Some "blk2");Resp.Bulk (Some "x")]));
check "blpop-timeout0-blocks-until-data"
  (ignore (Store.exec ["DEL"; "blk0"]);
   let result = ref (Resp.Error "pending") in
   let th = Thread.create (fun () -> result := Store.exec ["BLPOP"; "blk0"; "0"]) () in
   Unix.sleepf 0.25;
   let still_blocked = !result = Resp.Error "pending" in
   ignore (Store.exec ["RPUSH"; "blk0"; "v0"]);
   Thread.join th;
   still_blocked && !result = Resp.Array (Some [Resp.Bulk (Some "blk0"); Resp.Bulk (Some "v0")]));
check "brpop-timeout-positive-expires"
  (ignore (Store.exec ["DEL"; "blkexp"]);
   let t0 = Unix.gettimeofday () in
   let r = Store.exec ["BRPOP"; "blkexp"; "0.2"] in
   let elapsed = Unix.gettimeofday () -. t0 in
   r = Resp.Array None && elapsed >= 0.15 && elapsed < 2.0);
check "blpop-wrongtype" (ignore (Store.exec ["SET";"blkstr";"v"]); (match Store.exec ["BLPOP";"blkstr";"0"] with Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false) && (match Store.exec ["BRPOP";"blk-missing2";"blkstr";"0"] with Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false));
check "blpop-timeout-invalid" (match Store.exec ["BLPOP";"blkexp";"abc"] with Resp.Error _ -> true | _ -> false);
check "brpop-timeout-negative" (match Store.exec ["BRPOP";"blkexp";"-1"] with Resp.Error _ -> true | _ -> false);
check "blpop-arity" (match Store.exec ["BLPOP";"0"] with Resp.Error _ -> true | _ -> false);
check "blmove-real" (ignore (Store.exec ["RPUSH";"blms";"a";"b"]); Store.exec ["BLMOVE";"blms";"blmd";"LEFT";"RIGHT";"0"]=Resp.Bulk (Some "a") && Store.exec ["LRANGE";"blmd";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "a")]));check "brpoplpush-real" (ignore (Store.exec ["RPUSH";"brs";"a";"b"]); Store.exec ["BRPOPLPUSH";"brs";"brd";"0"]=Resp.Bulk (Some "b"));check "blmpop-real" (ignore (Store.exec ["RPUSH";"blmk";"a";"b";"c"]); match Store.exec ["BLMPOP";"0";"1";"blmk";"LEFT";"COUNT";"2"] with Resp.Array (Some [Resp.Bulk (Some "blmk");Resp.Array (Some [_;_])])->true|_->false);check "blmpop-values" (Store.exec ["LRANGE";"blmk";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "c")]) && ignore (Store.exec ["RPUSH";"blmk2";"x";"y";"z"]) = () && Store.exec ["BLMPOP";"0";"2";"blm-missing";"blmk2";"RIGHT";"COUNT";"2"]=Resp.Array (Some [Resp.Bulk (Some "blmk2");Resp.Array (Some [Resp.Bulk (Some "z");Resp.Bulk (Some "y")])]) && Store.exec ["LRANGE";"blmk2";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "x")]));
check "blmpop-timeout-nil" (Store.exec ["BLMPOP";"0.05";"1";"blm-empty";"LEFT"]=Resp.Array None);
check "blmpop-wrongtype" (ignore (Store.exec ["SET";"blm-str";"v"]); (match Store.exec ["BLMPOP";"0";"1";"blm-str";"LEFT"] with Resp.Error e->String.length e>=9 && String.sub e 0 9="WRONGTYPE"|_->false));
check "blmpop-errors" ((match Store.exec ["BLMPOP";"0";"1";"blmk";"MIDDLE"] with Resp.Error _->true|_->false) && (match Store.exec ["BLMPOP";"0";"1";"blmk";"LEFT";"COUNT";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["BLMPOP";"-1";"1";"blmk";"LEFT"] with Resp.Error _->true|_->false) && Store.exec ["LRANGE";"blmk";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "c")]));
check "bzmpop-real" (ignore (Store.exec ["ZADD";"bzmk";"1";"a";"2";"b"]); match Store.exec ["BZMPOP";"0";"1";"bzmk";"MIN";"COUNT";"1"] with Resp.Array (Some [Resp.Bulk (Some "bzmk");Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "a");_])])])->true|_->false);
check "bzmpop-values-max" (ignore (Store.exec ["ZADD";"bzmk";"2";"b"]) = ()
  && Store.exec ["ZRANGE";"bzmk";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b")])
  && ignore (Store.exec ["ZADD";"bzmk2";"3";"x"]) = ()
  && ignore (Store.exec ["ZADD";"bzmk2";"1";"y"]) = ()
  && ignore (Store.exec ["ZADD";"bzmk2";"2";"z"]) = ()
  && Store.exec ["BZMPOP";"0";"2";"bzm-missing";"bzmk2";"MAX";"COUNT";"2"]
     = Resp.Array (Some [Resp.Bulk (Some "bzmk2");
         Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "x"); Resp.Bulk (Some "3")]);
                           Resp.Array (Some [Resp.Bulk (Some "z"); Resp.Bulk (Some "2")])])]));
check "bzmpop-values-drain" (Store.exec ["ZRANGE";"bzmk2";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "y")])
  && Store.exec ["BZMPOP";"0";"1";"bzmk2";"MIN"]
     = Resp.Array (Some [Resp.Bulk (Some "bzmk2");
         Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "y"); Resp.Bulk (Some "1")])])])
  && Store.exec ["EXISTS";"bzmk2"] = Resp.Int 0L);
check "bzmpop-timeout-nil" (Store.exec ["BZMPOP";"0.05";"1";"bzm-empty";"MIN"] = Resp.Array None);
check "bzmpop-wrongtype" (ignore (Store.exec ["SET";"bzm-str";"v"]);
  (match Store.exec ["BZMPOP";"0";"1";"bzm-str";"MIN"] with
   | Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false)
  && (match Store.exec ["BZMPOP";"0";"2";"bzm-missing";"bzm-str";"MAX"] with
      | Resp.Error e -> String.length e >= 9 && String.sub e 0 9 = "WRONGTYPE" | _ -> false)
  && Store.exec ["GET";"bzm-str"] = Resp.Bulk (Some "v"));
check "bzmpop-errors" ((match Store.exec ["BZMPOP";"0";"1";"bzmk";"MIDDLE"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["BZMPOP";"0";"1";"bzmk";"MIN";"COUNT";"0"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["BZMPOP";"-1";"1";"bzmk";"MIN"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["BZMPOP";"0";"0";"MIN"] with Resp.Error _ -> true | _ -> false)
  && Store.exec ["ZRANGE";"bzmk";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "b")]));
check "bzmpop-command-table"
  ((match Store.exec ["COMMAND";"INFO";"bzmpop"] with
    | Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "bzmpop");
        Resp.Int (-5L); Resp.Array (Some flags); Resp.Int 0L; Resp.Int 0L;
        Resp.Int 0L; Resp.Array (Some cats); _; _; _])]) ->
      List.mem (Resp.Bulk (Some "write")) flags
      && List.mem (Resp.Bulk (Some "@write")) cats
      && List.mem (Resp.Bulk (Some "@slow")) cats
      && List.mem (Resp.Bulk (Some "@sorted-set")) cats
    | _ -> false)
   && Store.exec ["COMMAND";"GETKEYS";"BZMPOP";"0";"2";"k1";"k2";"MIN"]
      = Resp.Array (Some [Resp.Bulk (Some "k1"); Resp.Bulk (Some "k2")])
   && (let members cat = match Store.exec ["ACL";"CAT";cat] with
         | Resp.Array (Some l) ->
           List.filter_map (function Resp.Bulk (Some x) -> Some x | _ -> None) l
         | _ -> [] in
       List.for_all (fun cat -> List.mem "bzmpop" (members cat))
         ["write"; "sortedset"; "blocking"; "slow"]
       && not (List.mem "bzmpop" (members "read"))));
check "zadd-multi" (Store.exec ["ZADD";"zam";"1";"a";"2";"b";"3";"c"]=Resp.Int 3L && Store.exec ["ZCARD";"zam"]=Resp.Int 3L && Store.exec ["ZADD";"zam";"NX";"9";"a";"4";"d"]=Resp.Int 1L && Store.exec ["ZSCORE";"zam";"a"]=Resp.Bulk (Some "1"));check "zadd-opts-cover" (ignore (Store.exec ["ZADD";"zao";"5";"a"]); Store.exec ["ZADD";"zao";"GT";"3";"a"]=Resp.Int 0L && Store.exec ["ZADD";"zao";"GT";"7";"a"]=Resp.Int 0L && Store.exec ["ZADD";"zao";"LT";"9";"a"]=Resp.Int 0L && Store.exec ["ZADD";"zao";"CH";"1";"a"]=Resp.Int 1L && Store.exec ["ZADD";"zao";"XX";"2";"nope"]=Resp.Int 0L && Store.exec ["ZADD";"zao";"INCR";"0.5";"a"]=Resp.Bulk (Some "1.5"));check "zadd-nan-combo" ((match Store.exec ["ZADD";"zan";"nan";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["ZADD";"zan";"GT";"LT";"1";"a"] with Resp.Error _->true|_->false) && (match Store.exec ["ZADD";"zan";"NX";"GT";"1";"a"] with Resp.Error _->true|_->false));check "incr-nan-inf" ((match Store.exec ["ZINCRBY";"zinf";"nan";"a"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"zinf"]=Resp.Simple "none" && (match Store.exec ["ZINCRBY";"zinf";"inf";"a"] with Resp.Error _->true|_->false) && (ignore (Store.exec ["ZADD";"zinf";"inf";"a"]); true) && (match Store.exec ["ZINCRBY";"zinf";"-inf";"a"] with Resp.Error _->true|_->false) && Store.exec ["ZSCORE";"zinf";"a"]=Resp.Bulk (Some "inf") && (match Store.exec ["HINCRBYFLOAT";"hinf";"f";"nan"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"hinf"]=Resp.Simple "none" && (match Store.exec ["HINCRBYFLOAT";"hinf";"f";"inf"] with Resp.Error _->true|_->false) && Store.exec ["HINCRBYFLOAT";"hinf";"f";"1.5"]=Resp.Bulk (Some "1.5"));check "setex-expire-validation"
  (ignore (Store.exec ["SET";"sxv";"old"]);
   (match Store.exec ["SETEX";"sxv";"0";"new"] with
    | Resp.Error "ERR invalid expire time in 'setex' command" -> true | _ -> false)
   && (match Store.exec ["SETEX";"sxv";"-5";"new"] with Resp.Error _ -> true | _ -> false)
   && (match Store.exec ["SETEX";"sxv";"abc";"new"] with
       | Resp.Error "ERR value is not an integer or out of range" -> true | _ -> false)
   && (match Store.exec ["SETEX";"sxv";"1.5";"new"] with Resp.Error _ -> true | _ -> false)
   && Store.exec ["GET";"sxv"] = Resp.Bulk (Some "old")
   && (match Store.exec ["PSETEX";"sxv";"0";"new"] with
       | Resp.Error "ERR invalid expire time in 'psetex' command" -> true | _ -> false)
   && (match Store.exec ["PSETEX";"sxv";"xyz";"new"] with Resp.Error _ -> true | _ -> false)
   && Store.exec ["GET";"sxv"] = Resp.Bulk (Some "old")
   && Store.exec ["SETEX";"sxv";"100";"new"] = Resp.Simple "OK"
   && Store.exec ["GET";"sxv"] = Resp.Bulk (Some "new")
   && (match Store.exec ["TTL";"sxv"] with Resp.Int t -> t > 0L && t <= 100L | _ -> false)
   && Store.exec ["PSETEX";"sxv";"100000";"newer"] = Resp.Simple "OK"
   && Store.exec ["GET";"sxv"] = Resp.Bulk (Some "newer"));
check "setrange-cap" ((match Store.exec ["SETRANGE";"srcap";"536870912";"x"] with Resp.Error _->true|_->false) && Store.exec ["EXISTS";"srcap"]=Resp.Int 0L);check "append-strlen-wrongtype" (ignore (Store.exec ["HSET";"aswh";"f";"v"]); ignore (Store.exec ["LPUSH";"aswl";"x"]); (match Store.exec ["APPEND";"aswh";"x"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false) && (match Store.exec ["STRLEN";"aswh"] with Resp.Error _->true|_->false) && (match Store.exec ["APPEND";"aswl";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["STRLEN";"aswl"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"aswh"]=Resp.Simple "hash" && Store.exec ["HGET";"aswh";"f"]=Resp.Bulk (Some "v") && Store.exec ["TYPE";"aswl"]=Resp.Simple "list" && Store.exec ["APPEND";"asws";"ab"]=Resp.Int 2L && Store.exec ["APPEND";"asws";"c"]=Resp.Int 3L && Store.exec ["STRLEN";"asws"]=Resp.Int 3L && Store.exec ["STRLEN";"asw-none"]=Resp.Int 0L);check "setbit-cap" ((match Store.exec ["SETBIT";"sbcap";"4294967296";"1"] with Resp.Error _->true|_->false) && Store.exec ["EXISTS";"sbcap"]=Resp.Int 0L);check "mset-overwrite-type" (ignore (Store.exec ["HSET";"msowh";"f";"v"]); ignore (Store.exec ["LPUSH";"msowl";"x"]); ignore (Store.exec ["SETEX";"msowt";"100";"old"]); Store.exec ["MSET";"msowh";"s1";"msowl";"s2";"msowt";"s3"]=Resp.Simple "OK" && Store.exec ["TYPE";"msowh"]=Resp.Simple "string" && Store.exec ["GET";"msowh"]=Resp.Bulk (Some "s1") && (match Store.exec ["HGETALL";"msowh"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"msowl"]=Resp.Simple "string" && Store.exec ["GET";"msowl"]=Resp.Bulk (Some "s2") && Store.exec ["TTL";"msowt"]=Resp.Int (-1L) && (match Store.exec ["MSET";"msow-odd"] with Resp.Error _->true|_->false) && Store.exec ["EXISTS";"msow-odd"]=Resp.Int 0L && (match Store.exec ["MSET"] with Resp.Error _->true|_->false));check "msetnx-arity-expired" ((match Store.exec ["MSETNX";"mnx-odd"] with Resp.Error _->true|_->false) && Store.exec ["EXISTS";"mnx-odd"]=Resp.Int 0L && (match Store.exec ["MSETNX"] with Resp.Error _->true|_->false) && (match Store.exec ["MSETNX";"mnx-a";"1";"mnx-b"] with Resp.Error _->true|_->false) && Store.exec ["EXISTS";"mnx-a"]=Resp.Int 0L && ignore (Store.exec ["SET";"mnx-live";"old"]) = () && Store.exec ["MSETNX";"mnx-new";"1";"mnx-live";"2"]=Resp.Int 0L && Store.exec ["EXISTS";"mnx-new"]=Resp.Int 0L && Store.exec ["GET";"mnx-live"]=Resp.Bulk (Some "old") && ignore (Store.exec ["PSETEX";"mnx-exp";"30";"old"]) = () && (Unix.sleepf 0.08; Store.exec ["MSETNX";"mnx-first";"1";"mnx-exp";"2"]=Resp.Int 1L) && Store.exec ["GET";"mnx-first"]=Resp.Bulk (Some "1") && Store.exec ["GET";"mnx-exp"]=Resp.Bulk (Some "2") && Store.exec ["TTL";"mnx-exp"]=Resp.Int (-1L));check "mget-expired" (ignore (Store.exec ["SET";"mge";"v";"PX";"1"]); Unix.sleepf 0.02; Store.exec ["MGET";"mge"]=Resp.Array (Some [Resp.Bulk None]));check "getrange-int" (ignore (Store.exec ["SET";"gri";"hello"]); (match Store.exec ["GETRANGE";"gri";"x";"2"] with Resp.Error _->true|_->false) && Store.exec ["GETRANGE";"gri";"1";"3"]=Resp.Bulk (Some "ell"));check "lindex-int" (ignore (Store.exec ["RPUSH";"lix";"a"]); (match Store.exec ["LINDEX";"lix";"x"] with Resp.Error _->true|_->false));check "list-index-int" (ignore (Store.exec ["RPUSH";"liix";"a";"b";"c"]); (match Store.exec ["LRANGE";"liix";"x";"-1"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["LSET";"liix";"x";"z"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["LTRIM";"liix";"0";"x"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && Store.exec ["LRANGE";"liix";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["LSET";"liix";"1";"B"]=Resp.Simple "OK" && Store.exec ["LTRIM";"liix";"0";"1"]=Resp.Simple "OK" && Store.exec ["LRANGE";"liix";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "B")]));check "zrange-index-int" (ignore (Store.exec ["ZADD";"zrix";"1";"a";"2";"b";"3";"c"]); (match Store.exec ["ZRANGE";"zrix";"x";"-1"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["ZREVRANGE";"zrix";"0";"x"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["ZRANGE";"zrix-none";"x";"-1"] with Resp.Error _->true|_->false) && Store.exec ["ZRANGE";"zrix";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b");Resp.Bulk (Some "c")]) && Store.exec ["ZREVRANGE";"zrix";"0";"1"]=Resp.Array (Some [Resp.Bulk (Some "c");Resp.Bulk (Some "b")]));check "zrangestore-index-int" (ignore (Store.exec ["ZADD";"zrsix";"1";"a";"2";"b";"3";"c"]); ignore (Store.exec ["ZADD";"zrsid";"9";"keep"]); (match Store.exec ["ZRANGESTORE";"zrsid";"zrsix";"x";"-1"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["ZRANGESTORE";"zrsid";"zrsix";"0";"x"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["ZRANGESTORE";"zrsid";"zrsix-none";"x";"-1"] with Resp.Error _->true|_->false) && Store.exec ["ZRANGE";"zrsid";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "keep")]) && Store.exec ["ZRANGESTORE";"zrsid";"zrsix";"0";"1"]=Resp.Int 2L && Store.exec ["ZRANGE";"zrsid";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b")]));check "expire-int" (ignore (Store.exec ["SET";"exi";"v"]); (match Store.exec ["EXPIRE";"exi";"x"] with Resp.Error _->true|_->false) && Store.exec ["EXPIRE";"exi";"100";"NX"]=Resp.Int 1L && Store.exec ["EXPIRE";"exi";"100";"NX"]=Resp.Int 0L);check "expire-gt-lt" (ignore (Store.exec ["SET";"exg";"v"]); Store.exec ["EXPIRE";"exg";"100";"GT"]=Resp.Int 0L && Store.exec ["TTL";"exg"]=Resp.Int (-1L) && Store.exec ["EXPIRE";"exg";"100";"LT"]=Resp.Int 1L && Store.exec ["EXPIRE";"exg";"50";"GT"]=Resp.Int 0L && Store.exec ["EXPIRE";"exg";"200";"GT"]=Resp.Int 1L && Store.exec ["EXPIRE";"exg";"300";"LT"]=Resp.Int 0L && Store.exec ["EXPIRE";"exg";"10";"LT"]=Resp.Int 1L && Store.exec ["EXPIRE";"exg";"20";"gt"]=Resp.Int 1L && Store.exec ["EXPIRE";"exg-none";"100";"LT"]=Resp.Int 0L && Store.exec ["EXPIRE";"exg-none";"100";"GT"]=Resp.Int 0L);check "pexpire-expireat-gt-lt" (ignore (Store.exec ["SET";"pxg";"v"]); Store.exec ["PEXPIRE";"pxg";"100000";"GT"]=Resp.Int 0L && Store.exec ["TTL";"pxg"]=Resp.Int (-1L) && Store.exec ["PEXPIRE";"pxg";"100000";"LT"]=Resp.Int 1L && Store.exec ["PEXPIRE";"pxg";"50000";"GT"]=Resp.Int 0L && Store.exec ["PEXPIRE";"pxg";"200000";"gt"]=Resp.Int 1L && Store.exec ["PEXPIRE";"pxg";"300000";"LT"]=Resp.Int 0L && (match Store.exec ["PEXPIRE";"pxg";"1.5"] with Resp.Error _->true|_->false) && (match Store.exec ["PEXPIRE";"pxg";"1000";"BOGUS"] with Resp.Error _->true|_->false) && ignore (Store.exec ["SET";"pxa";"v"]) = () && Store.exec ["EXPIREAT";"pxa";"9999999999";"GT"]=Resp.Int 0L && Store.exec ["EXPIREAT";"pxa";"9999999999";"NX"]=Resp.Int 1L && Store.exec ["EXPIREAT";"pxa";"9999999999";"NX"]=Resp.Int 0L && Store.exec ["PEXPIREAT";"pxa";"9999999999000";"XX"]=Resp.Int 1L && Store.exec ["PEXPIREAT";"pxa-none";"9999999999000";"LT"]=Resp.Int 0L);check "expire-float" (ignore (Store.exec ["SET";"exf";"v"]); (match Store.exec ["EXPIRE";"exf";"1.5"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["EXPIRE";"exf";"1e3"] with Resp.Error _->true|_->false) && Store.exec ["TTL";"exf"]=Resp.Int (-1L) && Store.exec ["EXPIRE";"exf";"100"]=Resp.Int 1L && (match Store.exec ["TTL";"exf"] with Resp.Int t->t>0L&&t<=100L|_->false));check "persist-expired" (ignore (Store.exec ["SET";"pse";"v";"PX";"1"]); Unix.sleepf 0.02; Store.exec ["PERSIST";"pse"]=Resp.Int 0L);check "ttl-family-expired" (List.iter (fun k->ignore (Store.exec ["SET";k;"v";"PX";"1"])) ["tte1";"tte2";"tte3";"tte4"]; Unix.sleepf 0.02; Store.exec ["TTL";"tte1"]=Resp.Int (-2L) && Store.exec ["PTTL";"tte2"]=Resp.Int (-2L) && Store.exec ["EXPIRETIME";"tte3"]=Resp.Int (-2L) && Store.exec ["PEXPIRETIME";"tte4"]=Resp.Int (-2L) && Store.exec ["EXISTS";"tte4"]=Resp.Int 0L);check "incr-decr-validation" (ignore (Store.exec ["SET";"idv";"abc"]); (match Store.exec ["INCR";"idv"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["DECR";"idv"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && Store.exec ["GET";"idv"]=Resp.Bulk (Some "abc") && ignore (Store.exec ["HSET";"idv-hash";"f";"v"]) = () && (match Store.exec ["INCR";"idv-hash"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false) && (match Store.exec ["DECR";"idv-hash"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false) && Store.exec ["TYPE";"idv-hash"]=Resp.Simple "hash" && ignore (Store.exec ["SET";"idv-max";"9223372036854775807"]) = () && (match Store.exec ["INCR";"idv-max"] with Resp.Error e->e="ERR increment or decrement would overflow"|_->false) && Store.exec ["GET";"idv-max"]=Resp.Bulk (Some "9223372036854775807") && ignore (Store.exec ["SET";"idv-min";"-9223372036854775808"]) = () && (match Store.exec ["DECR";"idv-min"] with Resp.Error e->e="ERR increment or decrement would overflow"|_->false) && Store.exec ["GET";"idv-min"]=Resp.Bulk (Some "-9223372036854775808") && Store.exec ["DECR";"idv-new"]=Resp.Int (-1L) && Store.exec ["INCR";"idv-new"]=Resp.Int 0L);check "decrby-min" (ignore (Store.exec ["SET";"dbm";"0"]); (match Store.exec ["DECRBY";"dbm";"-9223372036854775808"] with Resp.Error _->true|_->false) && Store.exec ["GET";"dbm"]=Resp.Bulk (Some "0"));check "hincrby-overflow" (ignore (Store.exec ["HSET";"hio";"f";"9223372036854775807"]); (match Store.exec ["HINCRBY";"hio";"f";"1"] with Resp.Error _->true|_->false) && Store.exec ["HGET";"hio";"f"]=Resp.Bulk (Some "9223372036854775807"));check "lpushx" (Store.exec ["LPUSHX";"lpx";"a"]=Resp.Int 0L && ignore (Store.exec ["RPUSH";"lpx";"b"])=() && Store.exec ["LPUSHX";"lpx";"a"]=Resp.Int 2L);check "rpushx" (Store.exec ["RPUSHX";"rpx";"a"]=Resp.Int 0L && ignore (Store.exec ["LPUSH";"rpx";"b"])=() && Store.exec ["RPUSHX";"rpx";"a"]=Resp.Int 2L);check "xtrim-minid-limit" (ignore (Store.exec ["XADD";"xtm";"1-0";"f";"a"]);ignore (Store.exec ["XADD";"xtm";"2-0";"f";"b"]);ignore (Store.exec ["XADD";"xtm";"3-0";"f";"c"]);ignore (Store.exec ["XADD";"xtm";"4-0";"f";"d"]);Store.exec ["XTRIM";"xtm";"MINID";"3-0"]=Resp.Int 2L && Store.exec ["XLEN";"xtm"]=Resp.Int 2L && Store.exec ["XTRIM";"xtm";"minid";"~";"9-0";"LIMIT";"1"]=Resp.Int 1L && Store.exec ["XLEN";"xtm"]=Resp.Int 1L && (match Store.exec ["XRANGE";"xtm";"-";"+"] with Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some "4-0");_])])->true|_->false) && Store.exec ["XTRIM";"xtm-none";"MINID";"5-0"]=Resp.Int 0L && Store.exec ["XTRIM";"xtm";"MAXLEN";"~";"0";"LIMIT";"0"]=Resp.Int 0L && Store.exec ["XLEN";"xtm"]=Resp.Int 1L);check "xtrim-validation" (ignore (Store.exec ["SET";"xtv-str";"v"]);(match Store.exec ["XTRIM";"xtv-str";"MAXLEN";"1"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false) && (match Store.exec ["XTRIM";"xtm";"MAXLEN";"x"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["XTRIM";"xtm";"MAXLEN";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["XTRIM";"xtm";"MINID";"bogus"] with Resp.Error _->true|_->false) && (match Store.exec ["XTRIM";"xtm";"BOGUS";"1"] with Resp.Error _->true|_->false) && (match Store.exec ["XTRIM";"xtm";"MAXLEN";"=";"1";"LIMIT";"1"] with Resp.Error _->true|_->false) && Store.exec ["XLEN";"xtm"]=Resp.Int 1L && Store.exec ["GET";"xtv-str"]=Resp.Bulk (Some "v"));check "xadd-minid" (ignore (Store.exec ["XADD";"xami";"1-0";"f";"v"]); ignore (Store.exec ["XADD";"xami";"MINID";"~";"2-0";"2-0";"f";"v"])=() && Store.exec ["XLEN";"xami"]=Resp.Int 1L);check "hrandfield-semantics" (ignore (Store.exec ["HSET";"hrf";"a";"1";"b";"2"]); (match Store.exec ["HRANDFIELD";"hrf";"-5"] with Resp.Array (Some xs)->List.length xs=5 && List.for_all (fun x->x=Resp.Bulk (Some "a")||x=Resp.Bulk (Some "b")) xs|_->false) && (match Store.exec ["HRANDFIELD";"hrf";"5"] with Resp.Array (Some xs)->List.length xs=2|_->false) && (match Store.exec ["HRANDFIELD";"hrf";"-2";"withvalues"] with Resp.Array (Some xs)->List.length xs=4|_->false) && Store.exec ["HRANDFIELD";"hrf";"0"]=Resp.Array (Some []) && (match Store.exec ["HRANDFIELD";"hrf";"x"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["HRANDFIELD";"hrf";"WITHVALUES"] with Resp.Error _->true|_->false) && (match Store.exec ["HRANDFIELD";"hrf";"1";"BOGUS"] with Resp.Error _->true|_->false) && Store.exec ["HRANDFIELD";"hrf-none"]=Resp.Bulk None && Store.exec ["HRANDFIELD";"hrf-none";"-3"]=Resp.Array (Some []) && ignore (Store.exec ["LPUSH";"hrf-list";"x"])=() && (match Store.exec ["HRANDFIELD";"hrf-list"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false) && (match Store.exec ["HRANDFIELD";"hrf-list";"1"] with Resp.Error _->true|_->false));check "list-push-llen-validation" (ignore (Store.exec ["SET";"lpv-str";"v"]); ignore (Store.exec ["HSET";"lpv-hash";"f";"v"]); (match Store.exec ["LPUSH";"lpv-str";"a"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false) && (match Store.exec ["RPUSH";"lpv-hash";"a"] with Resp.Error _->true|_->false) && Store.exec ["GET";"lpv-str"]=Resp.Bulk (Some "v") && Store.exec ["TYPE";"lpv-hash"]=Resp.Simple "hash" && (match Store.exec ["LPUSH";"lpv-new"] with Resp.Error _->true|_->false) && (match Store.exec ["RPUSH";"lpv-new"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"lpv-new"]=Resp.Simple "none" && (match Store.exec ["LPUSH"] with Resp.Error _->true|_->false) && (match Store.exec ["RPUSH"] with Resp.Error _->true|_->false) && (match Store.exec ["LLEN";"lpv-str"] with Resp.Error _->true|_->false) && Store.exec ["LLEN";"lpv-missing"]=Resp.Int 0L && (match Store.exec ["LLEN";"lpv-missing";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["LLEN"] with Resp.Error _->true|_->false) && Store.exec ["LPUSH";"lpv-list";"a";"b"]=Resp.Int 2L && Store.exec ["RPUSH";"lpv-list";"c"]=Resp.Int 3L && Store.exec ["LLEN";"lpv-list"]=Resp.Int 3L);check "zrandmember-missing" ((match Store.exec ["ZRANDMEMBER";"zrm-none";"x"] with Resp.Error _->true|_->false) && Store.exec ["ZRANDMEMBER";"zrm-none";"2"]=Resp.Array (Some []));check "zpop-validation" ((match Store.exec ["ZPOPMIN";"zpv";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["ZPOPMAX";"zpv";"x"] with Resp.Error _->true|_->false));check "set-add-rem-validation" ((match Store.exec ["SADD";"sarv-new"] with Resp.Error _->true|_->false) && Store.exec ["TYPE";"sarv-new"]=Resp.Simple "none" && (match Store.exec ["SADD"] with Resp.Error _->true|_->false) && ignore (Store.exec ["SET";"sarv-str";"v"])=() && (match Store.exec ["SREM";"sarv-str";"a"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false) && (match Store.exec ["SISMEMBER";"sarv-str";"a"] with Resp.Error _->true|_->false) && Store.exec ["GET";"sarv-str"]=Resp.Bulk (Some "v") && Store.exec ["SADD";"sarv";"a";"b"]=Resp.Int 2L && (match Store.exec ["SREM";"sarv"] with Resp.Error _->true|_->false) && Store.exec ["SCARD";"sarv"]=Resp.Int 2L && (match Store.exec ["SISMEMBER";"sarv";"a";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["SISMEMBER";"sarv"] with Resp.Error _->true|_->false) && Store.exec ["SISMEMBER";"sarv";"a"]=Resp.Int 1L && Store.exec ["SISMEMBER";"sarv-none";"a"]=Resp.Int 0L && Store.exec ["SREM";"sarv-none";"a"]=Resp.Int 0L && Store.exec ["SREM";"sarv";"a";"zz"]=Resp.Int 1L && Store.exec ["SCARD";"sarv"]=Resp.Int 1L);check "hsetnx-arity" ((match Store.exec ["HSETNX";"hsna";"f";"v";"extra"] with Resp.Error _->true|_->false) && Store.exec ["EXISTS";"hsna"]=Resp.Int 0L);check "hset-hget-validation" ((match Store.exec ["HSET";"hshv"] with Resp.Error _->true|_->false) && Store.exec ["EXISTS";"hshv"]=Resp.Int 0L && (match Store.exec ["HSET";"hshv";"f"] with Resp.Error _->true|_->false) && Store.exec ["EXISTS";"hshv"]=Resp.Int 0L && (match Store.exec ["HSET"] with Resp.Error _->true|_->false) && ignore (Store.exec ["SET";"hshv-str";"v"])=() && (match Store.exec ["HSET";"hshv-str";"f";"v"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false) && Store.exec ["GET";"hshv-str"]=Resp.Bulk (Some "v") && Store.exec ["TYPE";"hshv-str"]=Resp.Simple "string" && Store.exec ["HSET";"hshv";"f1";"v1";"f2";"v2"]=Resp.Int 2L && (match Store.exec ["HSET";"hshv";"f1";"vx";"f3"] with Resp.Error _->true|_->false) && Store.exec ["HGET";"hshv";"f1"]=Resp.Bulk (Some "v1") && (match Store.exec ["HGET";"hshv";"f1";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["HGET";"hshv"] with Resp.Error _->true|_->false) && (match Store.exec ["HGET";"hshv-str";"f"] with Resp.Error e->String.length e>=9&&String.sub e 0 9="WRONGTYPE"|_->false) && Store.exec ["HGET";"hshv-none";"f"]=Resp.Bulk None);check "hmget-arity" ((match Store.exec ["HMGET";"hmga"] with Resp.Error _->true|_->false));check "hexists-arity" ((match Store.exec ["HEXISTS";"hea";"f";"x"] with Resp.Error _->true|_->false));check "hdel-validation" ((match Store.exec ["HDEL";"hdv"] with Resp.Error _->true|_->false) && ignore (Store.exec ["SET";"hdv";"v"])=() && (match Store.exec ["HDEL";"hdv";"f"] with Resp.Error _->true|_->false));check "hlen-arity" ((match Store.exec ["HLEN";"hla";"x"] with Resp.Error _->true|_->false));check "hkeys-arity" ((match Store.exec ["HKEYS";"hka";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["HKEYS"] with Resp.Error _->true|_->false) && Store.exec ["HKEYS";"hka-none"]=Resp.Array (Some []));check "hvals-arity" ((match Store.exec ["HVALS";"hva";"x"] with Resp.Error _->true|_->false));check "hgetall-arity" ((match Store.exec ["HGETALL";"hga";"x"] with Resp.Error _->true|_->false));check "scard-arity" ((match Store.exec ["SCARD";"sca";"x"] with Resp.Error _->true|_->false));check "smembers-arity" ((match Store.exec ["SMEMBERS";"sma";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["SMEMBERS"] with Resp.Error _->true|_->false) && Store.exec ["SMEMBERS";"sma-none"]=Resp.Array (Some []));check "zcard-arity" ((match Store.exec ["ZCARD";"zca";"x"] with Resp.Error _->true|_->false));check "strlen-arity" (ignore (Store.exec ["SET";"sla";"abcd"]) = () && (match Store.exec ["STRLEN";"sla";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'strlen' command"|_->false) && (match Store.exec ["STRLEN"] with Resp.Error _->true|_->false) && Store.exec ["STRLEN";"sla"]=Resp.Int 4L && Store.exec ["STRLEN";"sla-none"]=Resp.Int 0L);check "get-arity" (ignore (Store.exec ["SET";"ga";"v"]) = () && (match Store.exec ["GET";"ga";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'get' command"|_->false) && (match Store.exec ["GET"] with Resp.Error _->true|_->false) && Store.exec ["GET";"ga"]=Resp.Bulk (Some "v") && Store.exec ["GET";"ga-none"]=Resp.Bulk None);check "type-arity" ((match Store.exec ["TYPE";"tya";"x"] with Resp.Error _->true|_->false));check "xlen-arity" ((match Store.exec ["XLEN";"xla";"x"] with Resp.Error _->true|_->false));check "dbsize-arity" ((match Store.exec ["DBSIZE";"x"] with Resp.Error _->true|_->false));check "lastsave-arity" ((match Store.exec ["LASTSAVE";"x"] with Resp.Error _->true|_->false));check "time-arity" ((match Store.exec ["TIME";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["TIME"] with Resp.Array (Some [_;_])->true|_->false));
check "keys-glob-all-types" (
  ignore (Store.exec ["DEL";"keys-test:str";"keys-test:hash";"keys-test:list";"keys-test:set";"keys-test:zset";"keys-test:hll";"keys-test:stream";"keys-test:other"]);
  ignore (Store.exec ["SET";"keys-test:str";"v"]);
  ignore (Store.exec ["HSET";"keys-test:hash";"f";"v"]);
  ignore (Store.exec ["LPUSH";"keys-test:list";"v"]);
  ignore (Store.exec ["SADD";"keys-test:set";"v"]);
  ignore (Store.exec ["ZADD";"keys-test:zset";"1";"m"]);
  ignore (Store.exec ["PFADD";"keys-test:hll";"v"]);
  ignore (Store.exec ["XADD";"keys-test:stream";"*";"f";"v"]);
  ignore (Store.exec ["SET";"keys-test:other";"v"]);
  let keys_of pat = match Store.exec ["KEYS";pat] with
    | Resp.Array (Some xs) -> List.sort compare (List.filter_map (function Resp.Bulk (Some k) -> Some k | _ -> None) xs)
    | _ -> ["<error>"] in
  keys_of "keys-test:*" = ["keys-test:hash";"keys-test:hll";"keys-test:list";"keys-test:other";"keys-test:set";"keys-test:str";"keys-test:stream";"keys-test:zset"]
  && keys_of "keys-test:st?" = ["keys-test:str"]
  && keys_of "keys-test:[hl]*" = ["keys-test:hash";"keys-test:hll";"keys-test:list"]
  && keys_of "keys-test:nomatch*" = []
  && (match Store.exec ["KEYS"] with Resp.Error e -> e="ERR wrong number of arguments for 'keys' command" | _ -> false)
  && (match Store.exec ["KEYS";"*";"x"] with Resp.Error _ -> true | _ -> false));
check "randomkey-arity" ((match Store.exec ["RANDOMKEY";"x"] with Resp.Error _->true|_->false));check "quit-reset-arity" ((match Store.exec ["QUIT";"x"] with Resp.Error e -> e="ERR wrong number of arguments for 'quit' command" | _ -> false) && Store.exec ["QUIT"]=Resp.Simple "OK" && (match Store.exec ["RESET";"x"] with Resp.Error e -> e="ERR wrong number of arguments for 'reset' command" | _ -> false) && (let c=Store.make_conn () in ignore (Store.exec_conn c ["SELECT";"3"]); (match Store.exec_conn c ["RESET";"x"] with Resp.Error _ -> true | _ -> false) && Store.exec_conn c ["RESET"]=Resp.Simple "RESET" && (match Store.exec_conn c ["QUIT";"x"] with Resp.Error _ -> true | _ -> false) && Store.exec_conn c ["QUIT"]=Resp.Simple "OK"));check "echo-arity" ((match Store.exec ["ECHO";"a";"b"] with Resp.Error _->true|_->false));check "bgsave-save-arity" (Store.exec ["BGSAVE"]=Resp.Simple "Background saving started" && Store.exec ["BGSAVE";"SCHEDULE"]=Resp.Simple "Background saving scheduled" && Store.exec ["bgsave";"schedule"]=Resp.Simple "Background saving scheduled" && (match Store.exec ["BGSAVE";"bogus"] with Resp.Error e->e="ERR syntax error"|_->false) && (match Store.exec ["BGSAVE";"SCHEDULE";"x"] with Resp.Error _->true|_->false) && Store.exec ["SAVE"]=Resp.Simple "OK" && (match Store.exec ["SAVE";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'save' command"|_->false));check "del-exists-unlink-touch-all-types" (ignore (Store.exec ["DEL";"dut:str";"dut:hash";"dut:list";"dut:set";"dut:zset";"dut:hll";"dut:stream"]); ignore (Store.exec ["SET";"dut:str";"v"]); ignore (Store.exec ["HSET";"dut:hash";"f";"v"]); ignore (Store.exec ["LPUSH";"dut:list";"v"]); ignore (Store.exec ["SADD";"dut:set";"v"]); ignore (Store.exec ["ZADD";"dut:zset";"1";"m"]); ignore (Store.exec ["PFADD";"dut:hll";"v"]); ignore (Store.exec ["XADD";"dut:stream";"*";"f";"v"]); Store.exec ["TOUCH";"dut:str";"dut:hash";"dut:list";"dut:set";"dut:zset";"dut:hll";"dut:stream";"dut:none"]=Resp.Int 7L && Store.exec ["EXISTS";"dut:hash";"dut:stream";"dut:none"]=Resp.Int 2L && Store.exec ["UNLINK";"dut:hash";"dut:list";"dut:none"]=Resp.Int 2L && Store.exec ["TYPE";"dut:hash"]=Resp.Simple "none" && Store.exec ["TYPE";"dut:list"]=Resp.Simple "none" && Store.exec ["DEL";"dut:set";"dut:zset";"dut:stream"]=Resp.Int 3L && Store.exec ["EXISTS";"dut:set";"dut:zset";"dut:stream"]=Resp.Int 0L && (match Store.exec ["DEL"] with Resp.Error e->e="ERR wrong number of arguments for 'del' command"|_->false) && (match Store.exec ["EXISTS"] with Resp.Error e->e="ERR wrong number of arguments for 'exists' command"|_->false) && (match Store.exec ["UNLINK"] with Resp.Error e->e="ERR wrong number of arguments for 'unlink' command"|_->false) && (match Store.exec ["TOUCH"] with Resp.Error e->e="ERR wrong number of arguments for 'touch' command"|_->false) && Store.exec ["UNLINK";"dut:str";"dut:hll"]=Resp.Int 2L);check "incr-arity" ((match Store.exec ["INCR";"ia";"x"] with Resp.Error _->true|_->false));check "decr-arity" ((match Store.exec ["DECR";"da";"x"] with Resp.Error _->true|_->false));check "incrby-decrby-arity" (ignore (Store.exec ["SET";"iba";"10"]) = () && (match Store.exec ["INCRBY";"iba";"5";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'incrby' command"|_->false) && Store.exec ["GET";"iba"]=Resp.Bulk (Some "10") && (match Store.exec ["DECRBY";"iba";"3";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'decrby' command"|_->false) && Store.exec ["GET";"iba"]=Resp.Bulk (Some "10") && (match Store.exec ["INCRBY";"iba"] with Resp.Error _->true|_->false) && (match Store.exec ["DECRBY"] with Resp.Error _->true|_->false) && Store.exec ["INCRBY";"iba";"5"]=Resp.Int 15L && Store.exec ["DECRBY";"iba";"3"]=Resp.Int 12L);check "getdel-arity" ((match Store.exec ["GETDEL";"gda";"x"] with Resp.Error _->true|_->false));check "getset-arity" (ignore (Store.exec ["SET";"gsa";"old"]) = () && (match Store.exec ["GETSET";"gsa";"new";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'getset' command"|_->false) && Store.exec ["GET";"gsa"]=Resp.Bulk (Some "old") && (match Store.exec ["GETSET";"gsa"] with Resp.Error _->true|_->false) && Store.exec ["GET";"gsa"]=Resp.Bulk (Some "old") && Store.exec ["GETSET";"gsa";"new"]=Resp.Bulk (Some "old") && Store.exec ["GET";"gsa"]=Resp.Bulk (Some "new"));check "setnx-arity" ((match Store.exec ["SETNX";"snxa";"v";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'setnx' command"|_->false) && Store.exec ["EXISTS";"snxa"]=Resp.Int 0L && (match Store.exec ["SETNX";"snxa"] with Resp.Error _->true|_->false) && Store.exec ["EXISTS";"snxa"]=Resp.Int 0L && Store.exec ["SETNX";"snxa";"v1"]=Resp.Int 1L && Store.exec ["SETNX";"snxa";"v2"]=Resp.Int 0L && Store.exec ["GET";"snxa"]=Resp.Bulk (Some "v1"));check "append-arity" (ignore (Store.exec ["SET";"apa";"hi"]) = () && (match Store.exec ["APPEND";"apa";"!";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'append' command"|_->false) && Store.exec ["GET";"apa"]=Resp.Bulk (Some "hi") && (match Store.exec ["APPEND";"apa"] with Resp.Error _->true|_->false) && Store.exec ["GET";"apa"]=Resp.Bulk (Some "hi") && Store.exec ["APPEND";"apa";"!"]=Resp.Int 3L && Store.exec ["GET";"apa"]=Resp.Bulk (Some "hi!"));check "incrbyfloat-arity" ((match Store.exec ["INCRBYFLOAT";"ia";"1";"x"] with Resp.Error _->true|_->false));check "getrange-arity" (ignore (Store.exec ["SET";"gra";"hello"]) = () && (match Store.exec ["GETRANGE";"gra";"0";"4";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'getrange' command"|_->false) && (match Store.exec ["GETRANGE";"gra";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["GETRANGE"] with Resp.Error _->true|_->false) && Store.exec ["GETRANGE";"gra";"1";"3"]=Resp.Bulk (Some "ell") && Store.exec ["GET";"gra"]=Resp.Bulk (Some "hello"));check "setrange-arity" (ignore (Store.exec ["SET";"sra";"hello"]) = () && (match Store.exec ["SETRANGE";"sra";"0";"H";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'setrange' command"|_->false) && Store.exec ["GET";"sra"]=Resp.Bulk (Some "hello") && (match Store.exec ["SETRANGE";"sra";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["SETRANGE"] with Resp.Error _->true|_->false) && Store.exec ["GET";"sra"]=Resp.Bulk (Some "hello") && Store.exec ["SETRANGE";"sra";"0";"H"]=Resp.Int 5L && Store.exec ["GET";"sra"]=Resp.Bulk (Some "Hello"));ignore(Store.exec ["SET";"bcr";"\xff\x00\xff"]);check "bitcount-range" (Store.exec ["BITCOUNT";"bcr";"0";"0"]=Resp.Int 8L&&Store.exec ["BITCOUNT";"bcr";"-1";"-1"]=Resp.Int 8L&&Store.exec ["BITCOUNT";"bcr";"0";"7";"BIT"]=Resp.Int 8L&&Store.exec ["BITCOUNT";"bcr";"8";"15";"BIT"]=Resp.Int 0L);ignore(Store.exec ["SET";"zrv";"x"]);check "zrem-validation" ((match Store.exec ["ZREM";"zrv"] with Resp.Error _->true|_->false)&&(match Store.exec ["ZREM";"zrv";"m"] with Resp.Error _->true|_->false));ignore(Store.exec ["ZADD";"zsv";"1.5";"m"]);check "zscore-validation" (Store.exec ["ZSCORE";"zsv";"m"]=Resp.Bulk (Some "1.5") && Store.exec ["ZSCORE";"zsv";"none"]=Resp.Bulk None && (match Store.exec ["ZSCORE";"zsv";"m";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'zscore' command"|_->false) && (match Store.exec ["ZSCORE";"zsv"] with Resp.Error _->true|_->false) && (match Store.exec ["ZSCORE"] with Resp.Error _->true|_->false) && (match Store.exec ["ZSCORE";"zrv";"m"] with Resp.Error _->true|_->false));check "zrank-arity" ((match Store.exec ["ZRANK";"zra";"m";"x"] with Resp.Error _->true|_->false));check "zcount-arity" ((match Store.exec ["ZCOUNT";"zca";"0";"1";"x"] with Resp.Error _->true|_->false));check "zincrby-arity" ((match Store.exec ["ZINCRBY";"zia";"1";"m";"x"] with Resp.Error _->true|_->false));ignore(Store.exec ["ZADD";"zrr";"1";"a";"2";"b";"3";"c"]);check "zremrangebyrank" (Store.exec ["ZREMRANGEBYRANK";"zrr";"0";"1"]=Resp.Int 2L&&Store.exec ["ZCARD";"zrr"]=Resp.Int 1L);ignore(Store.exec ["ZADD";"zrs";"1";"a";"2";"b";"3";"c";"4";"d"]);check "zremrangebyscore" (Store.exec ["ZREMRANGEBYSCORE";"zrs";"(1";"3"]=Resp.Int 2L&&Store.exec ["ZCARD";"zrs"]=Resp.Int 2L&&Store.exec ["ZSCORE";"zrs";"a"]=Resp.Bulk (Some "1")&&Store.exec ["ZREMRANGEBYSCORE";"zrs";"foo";"9"]=Resp.Error "ERR min or max is not a float"&&Store.exec ["ZCARD";"zrs"]=Resp.Int 2L&&(match Store.exec ["ZREMRANGEBYSCORE";"zrs";"0"] with Resp.Error e->e="ERR wrong number of arguments for 'zremrangebyscore' command"|_->false)&&(match Store.exec ["ZREMRANGEBYSCORE";"zrv";"0";"9"] with Resp.Error _->true|_->false)&&Store.exec ["ZREMRANGEBYSCORE";"zrs:none";"0";"9"]=Resp.Int 0L&&Store.exec ["ZREMRANGEBYSCORE";"zrs";"-inf";"+inf"]=Resp.Int 2L&&Store.exec ["TYPE";"zrs"]=Resp.Simple "none");ignore(Store.exec ["ZADD";"zrl";"0";"a";"0";"b";"0";"c"]);check "zremrangebylex" (Store.exec ["ZREMRANGEBYLEX";"zrl";"[a";"(c"]=Resp.Int 2L&&Store.exec ["ZCARD";"zrl"]=Resp.Int 1L);check "ltrim-arity" ((match Store.exec ["LTRIM";"lta";"0";"1";"x"] with Resp.Error _->true|_->false));check "linsert-arity" ((match Store.exec ["LINSERT";"lia";"BEFORE";"p";"v";"x"] with Resp.Error _->true|_->false));check "lset-arity" ((match Store.exec ["LSET";"lsa";"0";"v";"x"] with Resp.Error _->true|_->false));check "lindex-arity" ((match Store.exec ["LINDEX";"lia2";"0";"x"] with Resp.Error _->true|_->false));check "lrange-arity" ((match Store.exec ["LRANGE";"lra";"0";"1";"x"] with Resp.Error _->true|_->false));check "lpushx-rpushx-arity" ((match Store.exec ["LPUSHX";"lpxa"] with Resp.Error e->e="ERR wrong number of arguments for 'lpushx' command"|_->false) && (match Store.exec ["RPUSHX";"rpxa"] with Resp.Error e->e="ERR wrong number of arguments for 'rpushx' command"|_->false) && (match Store.exec ["LPUSHX"] with Resp.Error _->true|_->false) && (match Store.exec ["RPUSHX"] with Resp.Error _->true|_->false));check "ttl-family-arity" (ignore (Store.exec ["SETEX";"ttla";"100";"v"]) = () && (match Store.exec ["TTL";"ttla";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'ttl' command"|_->false) && (match Store.exec ["PTTL";"ttla";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'pttl' command"|_->false) && (match Store.exec ["EXPIRETIME";"ttla";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'expiretime' command"|_->false) && (match Store.exec ["PEXPIRETIME";"ttla";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'pexpiretime' command"|_->false) && (match Store.exec ["PERSIST";"ttla";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'persist' command"|_->false) && (match Store.exec ["TTL"] with Resp.Error _->true|_->false) && (match Store.exec ["PERSIST"] with Resp.Error _->true|_->false) && (match Store.exec ["TTL";"ttla"] with Resp.Int n->n>0L|_->false) && Store.exec ["PERSIST";"ttla"]=Resp.Int 1L && Store.exec ["TTL";"ttla"]=Resp.Int (-1L));check "setex-psetex-arity" (ignore (Store.exec ["DEL";"sxka";"psxka"]) = () && (match Store.exec ["SETEX";"sxka";"100";"v";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'setex' command"|_->false) && Store.exec ["GET";"sxka"]=Resp.Bulk None && (match Store.exec ["PSETEX";"psxka";"100000";"v";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'psetex' command"|_->false) && Store.exec ["GET";"psxka"]=Resp.Bulk None && (match Store.exec ["SETEX";"sxka";"100"] with Resp.Error _->true|_->false) && (match Store.exec ["PSETEX";"psxka"] with Resp.Error _->true|_->false) && Store.exec ["SETEX";"sxka";"100";"v"]=Resp.Simple "OK" && Store.exec ["GET";"sxka"]=Resp.Bulk (Some "v") && Store.exec ["PSETEX";"psxka";"100000";"w"]=Resp.Simple "OK" && Store.exec ["GET";"psxka"]=Resp.Bulk (Some "w"));check "dump-arity" ((match Store.exec ["DUMP";"da";"x"] with Resp.Error _->true|_->false));check "restore-validation" (
  ignore (Store.exec ["DEL";"rsa";"rsb";"rsc";"rsrc"]);
  ignore (Store.exec ["SET";"rsrc";"v1"]);
  let p1 = match Store.exec ["DUMP";"rsrc"] with Resp.Bulk (Some p) -> p | _ -> "" in
  ignore (Store.exec ["SET";"rsrc";"v2"]);
  let p2 = match Store.exec ["DUMP";"rsrc"] with Resp.Bulk (Some p) -> p | _ -> "" in
  String.length p1 = 12 (* "v1" + 2-byte version + 8-byte CRC64 trailer *)
  && Store.exec ["RESTORE";"rsa";"0";p1] = Resp.Simple "OK"
  && Store.exec ["GET";"rsa"] = Resp.Bulk (Some "v1")
  && (match Store.exec ["RESTORE";"rsa";"0";p2] with Resp.Error e -> e="BUSYKEY Target key name already exists." | _ -> false)
  && Store.exec ["GET";"rsa"] = Resp.Bulk (Some "v1")
  && Store.exec ["RESTORE";"rsa";"0";p2;"REPLACE"] = Resp.Simple "OK"
  && Store.exec ["GET";"rsa"] = Resp.Bulk (Some "v2")
  && (match Store.exec ["RESTORE";"rsb";"0";p1;"BOGUS"] with Resp.Error e -> e="ERR syntax error" | _ -> false)
  && Store.exec ["EXISTS";"rsb"] = Resp.Int 0L
  && (match Store.exec ["RESTORE";"rsb";"-1";p1] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["RESTORE";"rsb";"x";p1] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["RESTORE";"rsb";"0"] with Resp.Error e -> e="ERR wrong number of arguments for 'restore' command" | _ -> false)
  && (match Store.exec ["RESTORE";"rsb";"0";p1;"IDLETIME"] with Resp.Error e -> e="ERR syntax error" | _ -> false)
  && Store.exec ["EXISTS";"rsb"] = Resp.Int 0L
  && Store.exec ["RESTORE";"rsb";"100000";p1;"IDLETIME";"5"] = Resp.Simple "OK"
  && (match Store.exec ["TTL";"rsb"] with Resp.Int n -> n>0L | _ -> false)
  (* a raw value is not a payload: the version/checksum trailer is required *)
  && (match Store.exec ["RESTORE";"rsc";"0";"v1"] with Resp.Error e -> e="ERR DUMP payload version or checksum are wrong" | _ -> false)
  && Store.exec ["EXISTS";"rsc"] = Resp.Int 0L);
check "mget-arity" (ignore (Store.exec ["SET";"mga";"v"]) = () && (match Store.exec ["MGET"] with Resp.Error e->e="ERR wrong number of arguments for 'mget' command"|_->false) && Store.exec ["MGET";"mga";"mga-none"]=Resp.Array (Some [Resp.Bulk (Some "v");Resp.Bulk None]));check "sunion-arity" ((match Store.exec ["SUNION"] with Resp.Error _->true|_->false));check "setstore-arity" (ignore (Store.exec ["SADD";"ssad";"keep"]) = () && (match Store.exec ["SUNIONSTORE"] with Resp.Error e->e="ERR wrong number of arguments for 'sunionstore' command"|_->false) && (match Store.exec ["SUNIONSTORE";"ssad"] with Resp.Error e->e="ERR wrong number of arguments for 'sunionstore' command"|_->false) && (match Store.exec ["SINTERSTORE";"ssad"] with Resp.Error e->e="ERR wrong number of arguments for 'sinterstore' command"|_->false) && (match Store.exec ["SDIFFSTORE"] with Resp.Error e->e="ERR wrong number of arguments for 'sdiffstore' command"|_->false) && Store.exec ["SMEMBERS";"ssad"]=Resp.Array (Some [Resp.Bulk (Some "keep")]));check "multi-family-arity" ((match Store.exec ["MULTI";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'multi' command"|_->false) && (match Store.exec ["EXEC";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'exec' command"|_->false) && (match Store.exec ["DISCARD";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'discard' command"|_->false) && (match Store.exec ["WATCH"] with Resp.Error e->e="ERR wrong number of arguments for 'watch' command"|_->false) && (match Store.exec ["UNWATCH";"x"] with Resp.Error e->e="ERR wrong number of arguments for 'unwatch' command"|_->false) && (let c=Store.make_conn () in (match Store.exec_conn c ["MULTI";"x"] with Resp.Error _->true|_->false) && Store.exec_conn c ["SET";"mfa";"v"]=Resp.Simple "OK" && (match Store.exec_conn c ["WATCH"] with Resp.Error _->true|_->false) && Store.exec_conn c ["WATCH";"mfa"]=Resp.Simple "OK" && (match Store.exec_conn c ["UNWATCH";"x"] with Resp.Error _->true|_->false) && Store.exec_conn c ["MULTI"]=Resp.Simple "OK" && Store.exec_conn c ["SET";"mfa";"v2"]=Resp.Simple "QUEUED" && (match Store.exec_conn c ["EXEC";"x"] with Resp.Error _->true|_->false) && (match Store.exec_conn c ["DISCARD";"x"] with Resp.Error _->true|_->false) && Store.exec_conn c ["EXEC"]=Resp.Array (Some [Resp.Simple "OK"]) && Store.exec ["GET";"mfa"]=Resp.Bulk (Some "v2") && Store.exec_conn c ["UNWATCH"]=Resp.Simple "OK"));check "info-arity" ((match Store.exec ["INFO";"a";"b"] with Resp.Error _->true|_->false));check "hello-arity" ((match Store.exec ["HELLO";"3";"x"] with Resp.Error _->true|_->false));check "scan-family" (ignore (Store.exec ["DEL";"scanz9:str";"scanz9:hash";"scanz9:set";"scanz9:zset"]) = () && Store.exec ["SET";"scanz9:str";"v"]=Resp.Simple "OK" && ignore (Store.exec ["HSET";"scanz9:hash";"fa";"1";"fb";"2";"ga";"3"]) = () && ignore (Store.exec ["SADD";"scanz9:set";"ma";"mb";"na"]) = () && ignore (Store.exec ["ZADD";"scanz9:zset";"1";"za";"2";"zb";"3";"ya"]) = () && Store.exec ["SCAN";"0";"MATCH";"scanz9:*";"TYPE";"hash"]=Resp.Array (Some [Resp.Bulk (Some "0");Resp.Array (Some [Resp.Bulk (Some "scanz9:hash")])]) && Store.exec ["SCAN";"0";"MATCH";"scanz9:*"]=Resp.Array (Some [Resp.Bulk (Some "0");Resp.Array (Some [Resp.Bulk (Some "scanz9:hash");Resp.Bulk (Some "scanz9:set");Resp.Bulk (Some "scanz9:str");Resp.Bulk (Some "scanz9:zset")])]) && (match Store.exec ["SCAN"] with Resp.Error e->e="ERR wrong number of arguments for 'scan' command"|_->false) && (match Store.exec ["SCAN";"x"] with Resp.Error e->e="ERR invalid cursor"|_->false) && (match Store.exec ["SCAN";"0";"COUNT";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["SCAN";"0";"COUNT";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["SCAN";"0";"BOGUS";"1"] with Resp.Error _->true|_->false) && Store.exec ["HSCAN";"scanz9:hash";"0";"MATCH";"f*"]=Resp.Array (Some [Resp.Bulk (Some "0");Resp.Array (Some [Resp.Bulk (Some "fa");Resp.Bulk (Some "1");Resp.Bulk (Some "fb");Resp.Bulk (Some "2")])]) && Store.exec ["SSCAN";"scanz9:set";"0";"MATCH";"m*"]=Resp.Array (Some [Resp.Bulk (Some "0");Resp.Array (Some [Resp.Bulk (Some "ma");Resp.Bulk (Some "mb")])]) && Store.exec ["ZSCAN";"scanz9:zset";"0";"MATCH";"z*"]=Resp.Array (Some [Resp.Bulk (Some "0");Resp.Array (Some [Resp.Bulk (Some "za");Resp.Bulk (Some "1");Resp.Bulk (Some "zb");Resp.Bulk (Some "2")])]) && (match Store.exec ["HSCAN";"scanz9:str";"0"] with Resp.Error e->String.length e>9 && String.sub e 0 9="WRONGTYPE"|_->false) && (match Store.exec ["SSCAN";"scanz9:hash";"0"] with Resp.Error _->true|_->false) && Store.exec ["HSCAN";"scanz9:none";"0"]=Resp.Array (Some [Resp.Bulk (Some "0");Resp.Array (Some [])]) && (match Store.exec ["HSCAN";"scanz9:hash"] with Resp.Error e->e="ERR wrong number of arguments for 'hscan' command"|_->false) && (match Store.exec ["ZSCAN";"scanz9:zset";"x"] with Resp.Error e->e="ERR invalid cursor"|_->false));check "config-unknown" ((match Store.exec ["CONFIG";"BOGUS"] with Resp.Error _->true|_->false));check "slowlog-unknown" ((match Store.exec ["SLOWLOG";"BOGUS"] with Resp.Error _->true|_->false));check "latency-latest" (Store.exec ["LATENCY";"LATEST"]=Resp.Array (Some []));check "slowlog-latency-help" ((match Store.exec ["SLOWLOG";"HELP"] with Resp.Array (Some (_::_)) -> true | _ -> false) && (match Store.exec ["LATENCY";"HELP"] with Resp.Array (Some (_::_)) -> true | _ -> false) && (match Store.exec ["SLOWLOG";"GET";"x"] with Resp.Error e -> e="ERR value is not an integer or out of range" | _ -> false) && Store.exec ["SLOWLOG";"GET";"-1"]=Resp.Array (Some []) && Store.exec ["LATENCY";"RESET";"command"]=Resp.Int 0L && Store.exec ["LATENCY";"HISTOGRAM";"command"]=Resp.Array (Some []));check "role-master" (Store.exec ["ROLE"]=Resp.Array (Some [Resp.Bulk (Some "master"); Resp.Int 0L; Resp.Array (Some [])]) && (match Store.exec ["ROLE";"x"] with Resp.Error e -> e="ERR wrong number of arguments for 'role' command" | _ -> false));check "cluster-disabled" ((match Store.exec ["CLUSTER";"INFO"] with Resp.Error e -> e="ERR This instance has cluster support disabled" | _ -> false) && (match Store.exec ["CLUSTER";"NODES"] with Resp.Error e -> e="ERR This instance has cluster support disabled" | _ -> false) && (match Store.exec ["CLUSTER";"HELP"] with Resp.Array (Some (_::_)) -> true | _ -> false) && (match Store.exec ["CLUSTER"] with Resp.Error e -> e="ERR wrong number of arguments for 'cluster' command" | _ -> false));check "readonly-readwrite-disabled" ((match Store.exec ["READONLY"] with Resp.Error e -> e="ERR This instance has cluster support disabled" | _ -> false) && (match Store.exec ["readwrite"] with Resp.Error e -> e="ERR This instance has cluster support disabled" | _ -> false) && (match Store.exec ["READONLY";"x"] with Resp.Error e -> e="ERR wrong number of arguments for 'readonly' command" | _ -> false) && (match Store.exec ["READWRITE";"x"] with Resp.Error e -> e="ERR wrong number of arguments for 'readwrite' command" | _ -> false));check "asking-ok" (Store.exec ["ASKING"]=Resp.Simple "OK" && Store.exec ["asking"]=Resp.Simple "OK" && (match Store.exec ["ASKING";"x"] with Resp.Error e -> e="ERR wrong number of arguments for 'asking' command" | _ -> false));check "replicaof-ok" (Store.exec ["REPLICAOF";"NO";"ONE"]=Resp.Simple "OK");check "failover-standalone" ((match Store.exec ["FAILOVER"] with Resp.Error _->true|_->false));check "bgrewriteaof" (Store.exec ["BGREWRITEAOF"]=Resp.Simple "Background append only file rewriting started" && Store.exec ["bgrewriteaof"]=Resp.Simple "Background append only file rewriting started" && (match Store.exec ["BGREWRITEAOF";"x"] with Resp.Error e -> e="ERR wrong number of arguments for 'bgrewriteaof' command" | _ -> false));
check "wait-standalone" (Store.exec ["WAIT";"0";"0"]=Resp.Int 0L && Store.exec ["wait";"1";"0"]=Resp.Int 0L && Store.exec ["WAIT";"2";"10"]=Resp.Int 0L && (match Store.exec ["WAIT";"x";"0"] with Resp.Error e -> e="ERR value is not an integer or out of range" | _ -> false) && (match Store.exec ["WAIT";"1";"x"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["WAIT";"1"] with Resp.Error e -> e="ERR wrong number of arguments for 'wait' command" | _ -> false) && (match Store.exec ["WAIT";"1";"0";"x"] with Resp.Error _ -> true | _ -> false));
check "waitaof-standalone" (Store.exec ["WAITAOF";"1";"0";"0"]=Resp.Array (Some [Resp.Int 0L;Resp.Int 0L]));check "waitaof-int-validation" (Store.exec ["WAITAOF";"x";"0";"0"]=Resp.Error "ERR value is not an integer or out of range" && Store.exec ["WAITAOF";"1";"x";"0"]=Resp.Error "ERR value is not an integer or out of range" && Store.exec ["WAITAOF";"1";"0";"x"]=Resp.Error "ERR value is not an integer or out of range" && Store.exec ["WAITAOF";"1";"0";"0"]=Resp.Array (Some [Resp.Int 0L;Resp.Int 0L]));check "sync-standalone" ((match Store.exec ["SYNC"] with Resp.Error _->true|_->false));check "migrate-standalone" (Store.exec ["MIGRATE";"h";"6379";"k";"0";"100"]=Resp.Error "ERR MIGRATE is not supported in standalone mode" && Store.exec ["migrate";"h";"6379";"";"0";"100";"COPY"]=Resp.Error "ERR MIGRATE is not supported in standalone mode" && Store.exec ["MIGRATE";"h";"6379";"k";"0"]=Resp.Error "ERR wrong number of arguments for 'migrate' command");check "replconf-pairs" (Store.exec ["REPLCONF";"listening-port";"6379"]=Resp.Simple "OK" && Store.exec ["replconf";"ack";"0";"capa";"psync2"]=Resp.Simple "OK" && Store.exec ["REPLCONF"]=Resp.Error "ERR wrong number of arguments for 'replconf' command" && Store.exec ["REPLCONF";"ack"]=Resp.Error "ERR wrong number of arguments for 'replconf' command" && Store.exec ["REPLCONF";"ack";"0";"capa"]=Resp.Error "ERR wrong number of arguments for 'replconf' command");check "debug-help" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array _->true|_->false));check "monitor-ok" (Store.exec ["MONITOR"]=Resp.Simple "OK");check "module-list" (Store.exec ["MODULE";"LIST"]=Resp.Array (Some []) && Store.exec ["module";"list"]=Resp.Array (Some []) && (match Store.exec ["MODULE";"HELP"] with Resp.Array (Some (_::_::_)) -> true | _ -> false) && Store.exec ["MODULE";"LOAD";"/nonexistent.so"]=Resp.Error "ERR Error loading the extension. Please check the server logs." && Store.exec ["MODULE";"UNLOAD";"nosuch"]=Resp.Error "ERR no such module with that name" && Store.exec ["MODULE"]=Resp.Error "ERR wrong number of arguments for 'module' command" && (match Store.exec ["MODULE";"LIST";"extra"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["MODULE";"BOGUS"] with Resp.Error _ -> true | _ -> false));check "replicaof-port-validation" (Store.exec ["REPLICAOF";"127.0.0.1";"6379"]=Resp.Simple "OK" && Store.exec ["replicaof";"NO";"ONE"]=Resp.Simple "OK" && Store.exec ["SLAVEOF";"127.0.0.1";"notaport"]=Resp.Error "ERR Invalid master port" && Store.exec ["REPLICAOF";"127.0.0.1";"0"]=Resp.Error "ERR Invalid master port" && Store.exec ["REPLICAOF";"127.0.0.1";"65536"]=Resp.Error "ERR Invalid master port" && Store.exec ["REPLICAOF";"127.0.0.1"]=Resp.Error "ERR wrong number of arguments for 'replicaof' command");check "shutdown-standalone" ((match Store.exec ["SHUTDOWN"] with Resp.Error _->true|_->false));check "shutdown-nosave" ((match Store.exec ["SHUTDOWN";"NOSAVE"] with Resp.Error _->true|_->false));check "hotkeys-get" (Store.exec ["HOTKEYS";"GET"]=Resp.Array (Some []));check "latency-graph" (Store.exec ["LATENCY";"GRAPH";"command"]=Resp.Error "ERR No latency samples available for this event." && Store.exec ["latency";"graph";"fork"]=Resp.Error "ERR No latency samples available for this event." && (match Store.exec ["LATENCY";"GRAPH"] with Resp.Error _->true|_->false) && (match Store.exec ["LATENCY";"GRAPH";"a";"b"] with Resp.Error _->true|_->false));check "hotkeys-help" ((match Store.exec ["HOTKEYS";"HELP"] with Resp.Array _->true|_->false));check "config-help" ((match Store.exec ["CONFIG";"HELP"] with Resp.Array _->true|_->false));check "config-resetstat" (Store.exec ["CONFIG";"RESETSTAT"]=Resp.Simple "OK");check "object-help" ((match Store.exec ["OBJECT";"HELP"] with Resp.Array (Some (Resp.Bulk (Some h)::_)) -> String.length h>=6 && String.sub h 0 6="OBJECT" | _ -> false) && (match Store.exec ["object";"help"] with Resp.Array (Some (_::_::_::_::_::_)) -> true | _ -> false) && (match Store.exec ["OBJECT";"HELP";"x"] with Resp.Error e -> e="ERR syntax error" | _ -> false) && (match Store.exec ["OBJECT";"BOGUS";"k"] with Resp.Error e -> e="ERR syntax error" | _ -> false));check "config-help-full" ((match Store.exec ["CONFIG";"HELP"] with Resp.Array (Some (Resp.Bulk (Some h)::_::_::_::_::_::[])) -> String.length h>=6 && String.sub h 0 6="CONFIG" | _ -> false) && (match Store.exec ["config";"help"] with Resp.Array (Some (_::_::_::_::_::_::[])) -> true | _ -> false) && (match Store.exec ["CONFIG";"HELP";"x"] with Resp.Error _ -> true | _ -> false));check "hotkeys-help-full" ((match Store.exec ["HOTKEYS";"HELP"] with Resp.Array (Some l)->List.length l=4|_->false));check "xinfo-help" ((match Store.exec ["XINFO";"HELP"] with Resp.Array (Some (Resp.Bulk (Some h)::_::_::_::_::[])) -> String.length h>=5 && String.sub h 0 5="XINFO" | _ -> false) && (match Store.exec ["xinfo";"help"] with Resp.Array (Some l) -> List.length l=5 | _ -> false) && (match Store.exec ["XINFO";"HELP";"x"] with Resp.Error _ -> true | _ -> false));check "debug-help-full" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32|_->false));check "cluster-help-full" ((match Store.exec ["CLUSTER";"HELP"] with Resp.Array (Some (Resp.Bulk (Some h)::l)) -> String.length h>=7 && String.sub h 0 7="CLUSTER" && List.length l=28 | _ -> false) && (match Store.exec ["cluster";"help"] with Resp.Array (Some l) -> List.length l=29 | _ -> false) && (match Store.exec ["CLUSTER";"HELP";"x"] with Resp.Error _ -> true | _ -> false));check "acl-help-dryrun" ((match Store.exec ["ACL";"HELP"] with Resp.Array (Some l)->List.length l=14|_->false));check "module-loadex" (Store.exec ["MODULE";"LOADEX";"/nonexistent.so"]=Resp.Error "ERR Error loading the extension. Please check the server logs." && Store.exec ["module";"loadex";"/x.so";"CONFIG";"k";"v";"ARGS";"a"]=Resp.Error "ERR Error loading the extension. Please check the server logs." && Store.exec ["MODULE";"LOADEX";"/x.so";"ARGS";"a";"b"]=Resp.Error "ERR Error loading the extension. Please check the server logs." && (match Store.exec ["MODULE";"LOADEX";"/x.so";"CONFIG";"k"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["MODULE";"LOADEX";"/x.so";"BOGUS"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["MODULE";"LOADEX"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["MODULE";"HELP"] with Resp.Array (Some l)->List.length l=6|_->false));check "pubsub-help-arity" ((match Store.exec ["PUBSUB";"HELP";"x"] with Resp.Error _->true|_->false));check "xgroup-help-arity" ((match Store.exec ["XGROUP";"HELP";"x"] with Resp.Error _->true|_->false));check "xgroup-help-full" ((match Store.exec ["XGROUP";"HELP"] with Resp.Array (Some l) -> List.length l=7 && List.for_all (function Resp.Bulk (Some h) -> String.contains h '\n' || String.length h>=6 && String.sub h 0 6="XGROUP" | _ -> false) l | _ -> false) && (match Store.exec ["xgroup";"help"] with Resp.Array (Some l) -> List.length l=7 | _ -> false));check "client-help-desc" ((match Store.exec ["CLIENT";"HELP"] with Resp.Array (Some l)->List.length l>=3|_->false));check "client-help-desc2" ((match Store.exec ["CLIENT";"HELP"] with Resp.Array (Some l)->List.length l>=3|_->false));check "client-help-desc3" ((match Store.exec ["CLIENT";"HELP"] with Resp.Array (Some l)->List.length l>=3|_->false));check "client-help-desc4" ((match Store.exec ["CLIENT";"HELP"] with Resp.Array (Some l)->List.length l>=3|_->false));check "client-help-desc5" ((match Store.exec ["CLIENT";"HELP"] with Resp.Array (Some (_::rest))->List.length rest=17 && List.for_all (function Resp.Bulk (Some h)->String.contains h '\n'|_->false) rest|_->false));check "xinfo-consumers" ((ignore(Store.exec ["XADD";"xc1";"*";"f";"v"]);ignore(Store.exec ["XGROUP";"CREATE";"xc1";"g1";"0"]);ignore(Store.exec ["XREADGROUP";"GROUP";"g1";"c1";"STREAMS";"xc1";">"]);match Store.exec ["XINFO";"CONSUMERS";"xc1";"g1"] with Resp.Array (Some [_])->true|_->false));check "debug-object" ((ignore(Store.exec ["SET";"dob1";"v"]);match Store.exec ["DEBUG";"OBJECT";"dob1"] with Resp.Simple s->String.length s>10|_->false));check "debug-object-encoding" (
  let has sub str =
    let n=String.length sub and m=String.length str in
    let rec go i = i+n<=m && (String.sub str i n=sub || go (i+1)) in go 0 in
  let dbg k = match Store.exec ["DEBUG";"OBJECT";k] with Resp.Simple s->s|_->"" in
  ignore(Store.exec ["SET";"dob-int";"42"]);
  ignore(Store.exec ["SET";"dob-emb";"hello"]);
  ignore(Store.exec ["SET";"dob-raw";String.make 50 'x']);
  ignore(Store.exec ["HSET";"dob-hash";"f";"v"]);
  has "encoding:int" (dbg "dob-int")
  && has "refcount:2147483647" (dbg "dob-int")
  && has "encoding:embstr" (dbg "dob-emb")
  && has "serializedlength:5" (dbg "dob-emb")
  && has "encoding:raw" (dbg "dob-raw")
  && has "serializedlength:50" (dbg "dob-raw")
  && has "encoding:listpack" (dbg "dob-hash")
  && Store.exec ["DEBUG";"OBJECT";"dob-missing"]=Resp.Error "ERR no such key"
  && Store.exec ["OBJECT";"ENCODING";"dob-int"]=Resp.Bulk (Some "int")
  && Store.exec ["OBJECT";"REFCOUNT";"dob-int"]=Resp.Int 2147483647L);
check "debug-sleep" (
  let t0 = Unix.gettimeofday () in
  let r = Store.exec ["DEBUG";"SLEEP";"0.05"] in
  let elapsed = Unix.gettimeofday () -. t0 in
  r = Resp.Simple "OK" && elapsed >= 0.04
  && Store.exec ["debug";"sleep";"0"] = Resp.Simple "OK"
  && Store.exec ["DEBUG";"SLEEP";"x"] = Resp.Error "ERR value is not a valid float"
  && (match Store.exec ["DEBUG";"SLEEP";"-1"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"SLEEP"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"SLEEP";"0";"x"] with Resp.Error _ -> true | _ -> false));
check "debug-digest-value" (
  ignore(Store.exec ["DEL";"ddv:str";"ddv:list";"ddv:set";"ddv:hash";"ddv:zset"]);
  ignore(Store.exec ["SET";"ddv:str";"hello"]);
  ignore(Store.exec ["RPUSH";"ddv:list";"a";"b"]);
  ignore(Store.exec ["SADD";"ddv:set";"b";"a"]);
  ignore(Store.exec ["HSET";"ddv:hash";"f";"v"]);
  ignore(Store.exec ["ZADD";"ddv:zset";"1.5";"m"]);
  (* Expected values computed independently (Python hashlib) from the
     Redis mixDigest/XOR construction. *)
  Store.exec ["DEBUG";"DIGEST-VALUE";"ddv:str"]
    = Resp.Bulk (Some "2942632a0231d481bf40564515998dd72c01c118")
  && Store.exec ["DEBUG";"DIGEST-VALUE";"ddv:list"]
    = Resp.Bulk (Some "478b7b825bc94d810c090cd2d17f657b2494eaaa")
  && Store.exec ["debug";"digest-value";"ddv:set"]
    = Resp.Bulk (Some "5a7311787995a402836a1bb2dca83af741d800b8")
  && Store.exec ["DEBUG";"DIGEST-VALUE";"ddv:hash"]
    = Resp.Bulk (Some "9bff1043aaf38560470c2131d1d3b810414c44a1")
  && Store.exec ["DEBUG";"DIGEST-VALUE";"ddv:zset"]
    = Resp.Bulk (Some "b7b1b91ee3003b92ed6c7aa3dbacf89c46339a29")
  && Store.exec ["DEBUG";"DIGEST-VALUE";"ddv:none"]
    = Resp.Error "ERR no such key"
  && (match Store.exec ["DEBUG";"DIGEST-VALUE"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"DIGEST-VALUE";"ddv:str";"x"] with Resp.Error _ -> true | _ -> false));
check "debug-digest" (
  let before = Store.exec ["DEBUG";"DIGEST"] in
  ignore(Store.exec ["SET";"ddg:probe";"v1"]);
  let after1 = Store.exec ["DEBUG";"DIGEST"] in
  ignore(Store.exec ["SET";"ddg:probe";"v2"]);
  let after2 = Store.exec ["DEBUG";"DIGEST"] in
  ignore(Store.exec ["DEL";"ddg:probe"]);
  let restored = Store.exec ["DEBUG";"DIGEST"] in
  (match before with Resp.Bulk (Some h) -> String.length h = 40 | _ -> false)
  && before <> after1 && after1 <> after2 && restored = before
  && (match Store.exec ["DEBUG";"DIGEST";"x"] with Resp.Error _ -> true | _ -> false));
check "debug-sdslen" ((ignore(Store.exec ["SET";"sds1";"hello"]);match Store.exec ["DEBUG";"SDSLEN";"sds1"] with Resp.Array (Some l)->List.length l=10|_->false));check "debug-help-sdslen" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32|_->false));check "debug-reload" (ignore(Store.exec ["SELECT";"0"]);List.iter (fun k->ignore(Store.exec ["DEL";k])) ["reload1";"reloadh";"reloadl";"reloads";"reloadz";"reloadx"];ignore(Store.exec ["SET";"reload1";"v1"]);ignore(Store.exec ["HSET";"reloadh";"f";"hv"]);ignore(Store.exec ["RPUSH";"reloadl";"a";"b"]);ignore(Store.exec ["SADD";"reloads";"m1";"m2"]);ignore(Store.exec ["ZADD";"reloadz";"1.5";"zm"]);ignore(Store.exec ["XADD";"reloadx";"1000-0";"xf";"xv"]);ignore(Store.exec ["PEXPIRE";"reload1";"600000"]);ignore(Store.exec ["SELECT";"3"]);ignore(Store.exec ["SET";"reload-db3";"v3"]);ignore(Store.exec ["SELECT";"0"]);let digest_before=Store.exec ["DEBUG";"DIGEST"] in Store.exec ["DEBUG";"RELOAD"]=Resp.Simple "OK" && Store.exec ["GET";"reload1"]=Resp.Bulk (Some "v1") && Store.exec ["HGET";"reloadh";"f"]=Resp.Bulk (Some "hv") && Store.exec ["LRANGE";"reloadl";"0";"-1"]=Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b")]) && Store.exec ["SISMEMBER";"reloads";"m2"]=Resp.Int 1L && Store.exec ["ZSCORE";"reloadz";"zm"]=Resp.Bulk (Some "1.5") && (match Store.exec ["XLEN";"reloadx"] with Resp.Int 1L->true|_->false) && (match Store.exec ["PTTL";"reload1"] with Resp.Int t->t>0L && t<=600000L|_->false) && Store.exec ["DEBUG";"DIGEST"]=digest_before && ignore(Store.exec ["SELECT";"3"]) = () && Store.exec ["GET";"reload-db3"]=Resp.Bulk (Some "v3") && ignore(Store.exec ["SELECT";"0"]) = () && (match Store.exec ["debug";"reload"] with Resp.Simple "OK"->true|_->false) && (match Store.exec ["DEBUG";"RELOAD";"x"] with Resp.Error _->true|_->false));check "debug-help-reload" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.exists (function Resp.Bulk (Some t)->String.length t>=6 && String.sub t 0 6="RELOAD"|_->false) l|_->false));check "debug-populate" (Store.exec ["DEBUG";"POPULATE";"3";"popx";"5"]=Resp.Simple "OK" && (match Store.exec ["GET";"popx:0"] with Resp.Bulk (Some v)->String.length v=5|_->false) && Store.exec ["EXISTS";"popx:2"]=Resp.Int 1L && Store.exec ["EXISTS";"popx:3"]=Resp.Int 0L && ignore(Store.exec ["HSET";"popy:0";"f";"v"]) = () && Store.exec ["DEBUG";"POPULATE";"1";"popy";"4"]=Resp.Simple "OK" && Store.exec ["TYPE";"popy:0"]=Resp.Simple "string" && (match Store.exec ["DEBUG";"POPULATE";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"POPULATE";"-1"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"POPULATE";"1";"p";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"POPULATE"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"POPULATE";"1";"p";"4";"extra"] with Resp.Error _->true|_->false));check "debug-help-populate" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.exists (function Resp.Bulk (Some t)->String.length t>=8 && String.sub t 0 8="POPULATE"|_->false) l|_->false));check "debug-htstats" ((ignore(Store.exec ["SELECT";"0"]);ignore(Store.exec ["HSET";"ht1";"f";"v";"g";"w"]);ignore(Store.exec ["SET";"htstr";"v"]);(match Store.exec ["DEBUG";"HTSTATS";"0"] with Resp.Bulk (Some t)->let has sub = let rec go i = i+String.length sub<=String.length t && (String.sub t i (String.length sub)=sub || go (i+1)) in go 0 in has "Hash table stats for DB 0:" && has "number of elements:"|_->false) && (match Store.exec ["DEBUG";"HTSTATS";"15"] with Resp.Bulk (Some _)->true|_->false) && (match Store.exec ["DEBUG";"HTSTATS";"16"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HTSTATS";"ht1"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HTSTATS";"0";"full"] with Resp.Bulk (Some _)->true|_->false) && (match Store.exec ["DEBUG";"HTSTATS"] with Resp.Error _->true|_->false)));check "debug-htstats-key" (Store.exec ["DEBUG";"HTSTATS-KEY";"ht1"]=Resp.Bulk (Some "Hash table stats for key ht1:\n type: hash\n number of elements: 2\n") && (match Store.exec ["debug";"htstats-key";"ht1";"full"] with Resp.Bulk (Some _)->true|_->false) && (match Store.exec ["DEBUG";"HTSTATS-KEY";"htmissing"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HTSTATS-KEY";"htstr"] with Resp.Error _->true|_->false));check "debug-zipmap" ((ignore(Store.exec ["DEL";"zm1"]);ignore(Store.exec ["HSET";"zm1";"f";"v";"a";"1"]);Store.exec ["DEBUG";"ZIPMAP";"zm1"]=Resp.Bulk (Some "\002\001a\001\0001\001f\001\000v\255") && (match Store.exec ["DEBUG";"ZIPMAP";"zmmissing"] with Resp.Error _->true|_->false) && ignore(Store.exec ["SET";"zmstr";"v"]) = () && (match Store.exec ["DEBUG";"ZIPMAP";"zmstr"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"ZIPMAP"] with Resp.Error _->true|_->false)));check "debug-help-zipmap" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=6 && String.sub t 0 6="ZIPMAP"|_->false) l|_->false));check "debug-quicklist" ((ignore(Store.exec ["DEL";"ql1"]);ignore(Store.exec ["RPUSH";"ql1";"a";"b"]);Store.exec ["DEBUG";"QUICKLIST";"ql1"]=Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b")]) && (match Store.exec ["DEBUG";"QUICKLIST";"qlmissing"] with Resp.Error _->true|_->false) && ignore(Store.exec ["SET";"qlstr";"v"]) = () && (match Store.exec ["DEBUG";"QUICKLIST";"qlstr"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"QUICKLIST"] with Resp.Error _->true|_->false)));check "debug-help-quicklist" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=9 && String.sub t 0 9="QUICKLIST"|_->false) l|_->false));check "debug-protocol" (Store.exec ["DEBUG";"PROTOCOL";"string"]=Resp.Bulk (Some "Hello World") && Store.exec ["DEBUG";"PROTOCOL";"int"]=Resp.Int 12345L && Store.exec ["DEBUG";"PROTOCOL";"double"]=Resp.Double 3.141 && Store.exec ["DEBUG";"PROTOCOL";"null"]=Resp.Null && Store.exec ["DEBUG";"PROTOCOL";"array"]=Resp.Array (Some [Resp.Int 0L;Resp.Int 1L;Resp.Int 2L]) && Store.exec ["debug";"protocol";"true"]=Resp.Boolean true && Store.exec ["DEBUG";"PROTOCOL";"false"]=Resp.Boolean false && (match Store.exec ["DEBUG";"PROTOCOL";"map"] with Resp.Map [(_,Resp.Bulk (Some "first"));_;_] -> true | _ -> false) && (match Store.exec ["DEBUG";"PROTOCOL";"bogus"] with Resp.Error _ -> true | _ -> false) && (match Store.exec ["DEBUG";"PROTOCOL"] with Resp.Error _ -> true | _ -> false));check "resp3-encode" (Resp.encode (Resp.Double 3.141)=",3.141\r\n" && Resp.encode (Resp.Boolean true)="#t\r\n" && Resp.encode Resp.Null="_\r\n" && Resp.encode (Resp.Map [(Resp.Int 1L,Resp.Bulk (Some "first"))])="%1\r\n:1\r\n$5\r\nfirst\r\n" && Resp.encode (Resp.Verbatim "hi")="=6\r\ntxt:hi\r\n");check "debug-help-protocol" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=8 && String.sub t 0 8="PROTOCOL"|_->false) l|_->false));check "debug-error" (Store.exec ["DEBUG";"ERROR";"Hello World"]=Resp.Error "ERR Hello World" && Store.exec ["debug";"error";"boom"]=Resp.Error "ERR boom" && Store.exec ["DEBUG";"ERROR";"a\r\nb"]=Resp.Error "ERR a  b" && (match Store.exec ["DEBUG";"ERROR"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"ERROR";"a";"b"] with Resp.Error _->true|_->false));check "debug-help-error" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=5 && String.sub t 0 5="ERROR"|_->false) l|_->false));check "debug-malloc-unknown" ((match Store.exec ["DEBUG";"MALLOC"] with Resp.Error e -> e="ERR unknown subcommand or wrong number of arguments" | _ -> false)
  && (match Store.exec ["debug";"malloc";"x"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["MEMORY";"MALLOC-STATS"] with Resp.Bulk (Some t) -> String.length t>100 | _ -> false)
  && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l) -> List.length l=32 && not (List.exists (function Resp.Bulk (Some t) -> String.length t>=6 && String.sub t 0 6="MALLOC" | _ -> false) l) | _ -> false));check "debug-object-count-unknown" (match Store.exec ["DEBUG";"OBJECT-COUNT"] with Resp.Error _->true|_->false);check "debug-help-restart" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=7 && String.sub t 0 7="RESTART"|_->false) l && not (List.exists (function Resp.Bulk (Some t)->String.length t>=12 && String.sub t 0 12="OBJECT-COUNT"|_->false) l)|_->false));check "debug-loadaof" (
  let dir = Filename.temp_file "kit-loadaof" "" in
  Sys.remove dir; Unix.mkdir dir 0o755;
  let oc = open_out_bin (Filename.concat dir "test.aof") in
  output_string oc "*3\r\n$3\r\nSET\r\n$8\r\nloadaof1\r\n$2\r\nv1\r\n*4\r\n$4\r\nHSET\r\n$8\r\nloadaofh\r\n$1\r\nf\r\n$2\r\nhv\r\n*2\r\n$4\r\nINCR\r\n$8\r\nloadaofn\r\n";
  close_out oc;
  ignore (Store.exec ["DEL";"loadaof1";"loadaofh";"loadaofn"]);
  ignore (Store.exec ["CONFIG";"SET";"dir";dir;"appendfilename";"test.aof";"appendonly";"yes"]);
  let r = Store.exec ["DEBUG";"LOADAOF"] in
  let ok1 = r = Resp.Simple "OK"
    && Store.exec ["GET";"loadaof1"] = Resp.Bulk (Some "v1")
    && Store.exec ["HGET";"loadaofh";"f"] = Resp.Bulk (Some "hv")
    && Store.exec ["GET";"loadaofn"] = Resp.Bulk (Some "1")
    && Store.exec ["CONFIG";"GET";"appendfilename"]
       = Resp.Array (Some [Resp.Bulk (Some "appendfilename"); Resp.Bulk (Some "test.aof")])
    && (match Store.exec ["debug";"loadaof";"x"] with Resp.Error _ -> true | _ -> false) in
  ignore (Store.exec ["CONFIG";"SET";"appendfilename";"missing.aof"]);
  let ok2 = (match Store.exec ["DEBUG";"LOADAOF"] with Resp.Error _ -> true | _ -> false)
    && (match Store.exec ["CONFIG";"SET";"appendonly";"maybe"] with Resp.Error _ -> true | _ -> false) in
  ignore (Store.exec ["CONFIG";"SET";"dir";".";"appendfilename";"appendonly.aof";"appendonly";"no"]);
  Sys.remove (Filename.concat dir "test.aof"); Unix.rmdir dir;
  ok1 && ok2);
check "debug-help-loadaof" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=7 && String.sub t 0 7="LOADAOF"|_->false) l|_->false));
check "debug-segfault" ((match Unix.fork () with 0 -> (ignore (Store.exec ["DEBUG";"SEGFAULT"]); exit 42) | pid -> (match snd (Unix.waitpid [] pid) with Unix.WSIGNALED s -> s = Sys.sigsegv | _ -> false)) && (match Store.exec ["DEBUG";"SEGFAULT";"x"] with Resp.Error _->true|_->false));
check "debug-help-segfault" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=8 && String.sub t 0 8="SEGFAULT"|_->false) l|_->false));
check "debug-panic" ((match Unix.fork () with 0 -> (ignore (Store.exec ["DEBUG";"PANIC"]); exit 42) | pid -> (match snd (Unix.waitpid [] pid) with Unix.WSIGNALED s -> s = Sys.sigabrt | _ -> false)) && (match Store.exec ["DEBUG";"PANIC";"x"] with Resp.Error _->true|_->false));
check "debug-help-panic" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=5 && String.sub t 0 5="PANIC"|_->false) l|_->false));
check "debug-oom" ((match Unix.fork () with 0 -> (ignore (Store.exec ["DEBUG";"OOM"]); exit 42) | pid -> (match snd (Unix.waitpid [] pid) with Unix.WSIGNALED s -> s = Sys.sigabrt | _ -> false)) && (match Store.exec ["DEBUG";"OOM";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["debug";"oom";"x"] with Resp.Error _->true|_->false));
check "debug-help-oom" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=3 && String.sub t 0 3="OOM"|_->false) l|_->false));
check "debug-string-unknown" ((ignore(Store.exec ["SET";"ds1";"hello"]);match Store.exec ["DEBUG";"STRING";"ds1"] with Resp.Error _->true|_->false));
check "debug-assert" ((match Unix.fork () with 0 -> (ignore (Store.exec ["DEBUG";"ASSERT"]); exit 42) | pid -> (match snd (Unix.waitpid [] pid) with Unix.WSIGNALED s -> s = Sys.sigabrt | _ -> false)) && (match Store.exec ["DEBUG";"ASSERT";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["debug";"assert";"x"] with Resp.Error _->true|_->false));
check "debug-help-assert" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=6 && String.sub t 0 6="ASSERT"|_->false) l|_->false));check "debug-listpack" ((ignore(Store.exec ["DEL";"lp1"]);ignore(Store.exec ["HSET";"lp1";"f";"v"]);match Store.exec ["DEBUG";"LISTPACK";"lp1"] with Resp.Bulk (Some s)->s="\013\000\000\000\002\000\129f\002\129v\002\255"|_->false));
check "debug-listpack-int" ((ignore(Store.exec ["DEL";"lp2"]);ignore(Store.exec ["RPUSH";"lp2";"42";"-1";"100000"]);match Store.exec ["debug";"listpack";"lp2"] with Resp.Bulk (Some s)->String.length s=17 && Char.code s.[0]=17 && Char.code s.[4]=3 && Char.code s.[6]=42 && Char.code s.[7]=1 && Char.code s.[8]=0xdf && Char.code s.[9]=0xff && Char.code s.[10]=2 && Char.code s.[11]=0xf2 && Char.code s.[15]=4 && Char.code s.[16]=0xff|_->false));
check "debug-listpack-types" ((ignore(Store.exec ["DEL";"lp3"]);ignore(Store.exec ["SADD";"lp3";"b";"a"]);ignore(Store.exec ["DEL";"lp4"]);ignore(Store.exec ["ZADD";"lp4";"2";"m2";"1";"m1"]);(match Store.exec ["DEBUG";"LISTPACK";"lp3"] with Resp.Bulk (Some s)->Char.code s.[4]=2 && s.[7]='a' && s.[10]='b'|_->false) && (match Store.exec ["DEBUG";"LISTPACK";"lp4"] with Resp.Bulk (Some s)->Char.code s.[4]=4 && String.sub s 7 2="m1"|_->false)));
check "debug-listpack-errors" ((ignore(Store.exec ["SET";"lp5";"x"]);(match Store.exec ["DEBUG";"LISTPACK";"lp5"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"LISTPACK";"lp-no-such"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"LISTPACK"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"LISTPACK";"lp5";"extra"] with Resp.Error _->true|_->false)));
check "debug-help-listpack" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=8 && String.sub t 0 8="LISTPACK"|_->false) l|_->false));check "debug-log" (Store.exec ["DEBUG";"LOG";"hello-log"]=Resp.Simple "OK" && Store.exec ["debug";"log";"second"]=Resp.Simple "OK" && (match Store.exec ["DEBUG";"LOG"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"LOG";"a";"b"] with Resp.Error _->true|_->false));
check "debug-sds-unknown" ((ignore(Store.exec ["SET";"sdsx";"v"]);match Store.exec ["DEBUG";"SDS";"sdsx"] with Resp.Error _->true|_->false));
check "debug-help-log" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=3 && String.sub t 0 3="LOG"|_->false) l|_->false));
check "debug-client-unknown" (match Store.exec ["DEBUG";"CLIENT"] with Resp.Error _->true|_->false);check "debug-help-htstats-key" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=11 && String.sub t 0 11="HTSTATS-KEY"|_->false) l|_->false));check "debug-reload-aof-unknown" (match Store.exec ["DEBUG";"RELOAD-AOF"] with Resp.Error _->true|_->false);
check "debug-reload-options" (
  let dir = Filename.temp_file "kit-reload" "" in
  Sys.remove dir; Unix.mkdir dir 0o755;
  ignore (Store.exec ["SELECT";"0"]);
  ignore (Store.exec ["CONFIG";"SET";"dir";dir;"dbfilename";"test.rdb"]);
  List.iter (fun k -> ignore (Store.exec ["DEL";k])) ["rlo:a";"rlo:h";"rlo:extra"];
  ignore (Store.exec ["SET";"rlo:a";"fileval"]);
  ignore (Store.exec ["HSET";"rlo:h";"f";"hv"]);
  let ok_save = Store.exec ["DEBUG";"RELOAD"] = Resp.Simple "OK"
    && Sys.file_exists (Filename.concat dir "test.rdb") in
  ignore (Store.exec ["SET";"rlo:a";"changed"]);
  ignore (Store.exec ["SET";"rlo:extra";"x"]);
  let ok_nosave = Store.exec ["DEBUG";"RELOAD";"NOSAVE"] = Resp.Simple "OK"
    && Store.exec ["GET";"rlo:a"] = Resp.Bulk (Some "fileval")
    && Store.exec ["GET";"rlo:extra"] = Resp.Bulk None
    && Store.exec ["HGET";"rlo:h";"f"] = Resp.Bulk (Some "hv") in
  ignore (Store.exec ["SET";"rlo:a";"changed2"]);
  ignore (Store.exec ["SET";"rlo:extra";"keep"]);
  let ok_dup = (match Store.exec ["DEBUG";"RELOAD";"NOSAVE";"NOFLUSH"] with Resp.Error _->true|_->false)
    && Store.exec ["GET";"rlo:a"] = Resp.Bulk (Some "changed2")
    && Store.exec ["GET";"rlo:extra"] = Resp.Bulk (Some "keep") in
  let ok_merge = Store.exec ["debug";"reload";"nosave";"noflush";"merge"] = Resp.Simple "OK"
    && Store.exec ["GET";"rlo:a"] = Resp.Bulk (Some "fileval")
    && Store.exec ["GET";"rlo:extra"] = Resp.Bulk (Some "keep") in
  let ok_badopt = Store.exec ["DEBUG";"RELOAD";"BOGUS"]
    = Resp.Error "ERR DEBUG RELOAD only supports the MERGE, NOFLUSH and NOSAVE options." in
  ignore (Store.exec ["CONFIG";"SET";"dbfilename";"missing.rdb"]);
  let ok_missing = (match Store.exec ["DEBUG";"RELOAD";"NOSAVE"] with Resp.Error _->true|_->false)
    && Store.exec ["GET";"rlo:a"] = Resp.Bulk (Some "fileval") in
  let ok_cfg = Store.exec ["CONFIG";"GET";"dbfilename"]
    = Resp.Array (Some [Resp.Bulk (Some "dbfilename"); Resp.Bulk (Some "missing.rdb")]) in
  ignore (Store.exec ["CONFIG";"SET";"dir";".";"dbfilename";"dump.rdb"]);
  List.iter (fun k -> ignore (Store.exec ["DEL";k])) ["rlo:a";"rlo:h";"rlo:extra"];
  Sys.remove (Filename.concat dir "test.rdb"); Unix.rmdir dir;
  ok_save && ok_nosave && ok_dup && ok_merge && ok_badopt && ok_missing && ok_cfg);
check "debug-restart" (
  (* Unit: request recorded with grace, consumed by take; bad forms
     error and record nothing.  Clear any pending request before
     forking the integration server so the child does not inherit it. *)
  ignore (Store.take_restart_request ());
  let ok_plain = Store.exec ["DEBUG";"RESTART"] = Resp.Simple "OK"
    && Store.take_restart_request () = Some 0 in
  let ok_grace = Store.exec ["debug";"restart";"grace";"250"] = Resp.Simple "OK"
    && Store.take_restart_request () = Some 250 in
  let ok_bad = (match Store.exec ["DEBUG";"RESTART";"grace";"x"] with Resp.Error _->true|_->false)
    && (match Store.exec ["DEBUG";"RESTART";"grace";"-1"] with Resp.Error _->true|_->false)
    && (match Store.exec ["DEBUG";"RESTART";"bogus"] with Resp.Error _->true|_->false)
    && (match Store.exec ["DEBUG";"RESTART";"grace"] with Resp.Error _->true|_->false)
    && Store.take_restart_request () = None in
  (* Integration: a forked server answering PING, sent DEBUG RESTART,
     replies OK then drops the connection while the process stays
     alive -- i.e. it execve()d a fresh image (the re-run test
     binary) instead of exiting or merely replying OK.  Kill the
     restarted child before its re-run of this suite proceeds. *)
  let rport = 19000 + (Unix.getpid () mod 1000) in
  let ok_live =
    match Unix.fork () with
    | 0 -> (try Server.serve rport with _ -> ()); exit 0
    | rpid ->
      let connect () =
        let rec go n =
          let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
          try Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, rport)); fd
          with Unix.Unix_error _ ->
            Unix.close fd;
            if n <= 0 then raise (Failure "restart server did not start");
            Unix.sleepf 0.05; go (n - 1) in
        go 40 in
      let send_cmd fd args =
        let payload = Resp.encode (Resp.Array (Some (List.map (fun a -> Resp.Bulk (Some a)) args))) in
        ignore (Unix.write fd (Bytes.of_string payload) 0 (String.length payload)) in
      let read_until fd needle =
        let buf = Bytes.create 4096 and acc = ref "" in
        let rec loop tries =
          if String.length !acc >= String.length needle
             && (let rec find i = i + String.length needle <= String.length !acc
                   && (String.sub !acc i (String.length needle) = needle || find (i + 1)) in find 0)
          then true
          else if tries <= 0 then false
          else
            let r, _, _ = Unix.select [fd] [] [] 0.5 in
            if r = [] then loop (tries - 1)
            else begin
              let n = Unix.read fd buf 0 (Bytes.length buf) in
              if n > 0 then acc := !acc ^ Bytes.sub_string buf 0 n;
              loop (tries - 1)
            end in
        loop 10 in
      let fd = connect () in
      send_cmd fd ["PING"];
      let ok_ping = read_until fd "+PONG" in
      send_cmd fd ["DEBUG";"RESTART";"grace";"50"];
      let ok_reply = read_until fd "+OK" in
      (* After the grace delay the exec drops this connection: read
         returns 0 (EOF) while the child process is still alive. *)
      let buf = Bytes.create 4096 in
      let rec wait_eof tries =
        if tries <= 0 then false
        else
          let r, _, _ = Unix.select [fd] [] [] 0.5 in
          if r = [] then wait_eof (tries - 1)
          else
            let n = try Unix.read fd buf 0 (Bytes.length buf) with Unix.Unix_error _ -> 0 in
            if n = 0 then true else wait_eof (tries - 1) in
      let ok_eof = wait_eof 10 in
      let ok_alive = (match Unix.waitpid [Unix.WNOHANG] rpid with (0, _) -> true | _ -> false) in
      (try Unix.close fd with _ -> ());
      (try Unix.kill rpid Sys.sigkill with _ -> ());
      (try ignore (Unix.waitpid [] rpid) with _ -> ());
      ok_ping && ok_reply && ok_eof && ok_alive in
  ok_plain && ok_grace && ok_bad && ok_live);
check "debug-change-repl-id-real" (let field s name = let lines=String.split_on_char '\n' s in let rec go=function []->None|line::rest->let line=String.trim line in let ln=String.length name in if String.length line>ln && String.sub line 0 ln=name && line.[ln]=':' then Some (String.sub line (ln+1) (String.length line-ln-1)) else go rest in go lines in let info () = match Store.exec ["INFO";"replication"] with Resp.Bulk (Some s)->s|_->"" in let is_hex40 v = String.length v=40 && (let ok=ref true in String.iter (fun c->if not ((c>='0'&&c<='9')||(c>='a'&&c<='f')) then ok:=false) v; !ok) in match field (info ()) "master_replid", field (info ()) "master_replid2" with Some id1, Some id2_0 -> is_hex40 id1 && is_hex40 id2_0 && Store.exec ["DEBUG";"CHANGE-REPL-ID"]=Resp.Simple "OK" && (match field (info ()) "master_replid", field (info ()) "master_replid2", field (info ()) "second_replid_offset", field (info ()) "master_repl_offset" with Some id2, Some prev, Some second, Some offset -> is_hex40 id2 && id2<>id1 && prev=id1 && second="1" && offset="0" && (match Store.exec ["DEBUG";"CHANGE-REPL-ID";"extra"] with Resp.Error _->true|_->false) && field (info ()) "master_replid"=Some id2 && Store.exec ["debug";"change-repl-id"]=Resp.Simple "OK" && field (info ()) "master_replid2"=Some id2 | _->false) | _->false);
check "info-sections" (match Store.exec ["INFO";"server"], Store.exec ["INFO"], Store.exec ["INFO";"nosuchsection"] with Resp.Bulk (Some srv), Resp.Bulk (Some all), Resp.Bulk (Some "") -> String.length srv>0 && String.length all>String.length srv | _->false);
check "debug-help-change-repl-id" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=14 && String.sub t 0 14="CHANGE-REPL-ID"|_->false) l|_->false));check "debug-closeclient-real" (let id_of c = match Store.exec_conn c ["CLIENT";"ID"] with Resp.Int i->Int64.to_int i|_-> -1 in let a=Store.make_conn () and b=Store.make_conn () and d=Store.make_conn () in let idb=id_of b in Store.exec_conn a ["DEBUG";"CLOSECLIENT";string_of_int idb]=Resp.Simple "OK" && Store.conn_killed b && not (Store.conn_killed a) && (match Store.exec_conn a ["DEBUG";"CLOSECLIENT";string_of_int idb] with Resp.Error e->e="ERR No such client"|_->false) && (match Store.exec_conn a ["DEBUG";"CLOSECLIENT";"notanint"] with Resp.Error _->true|_->false) && (match Store.exec_conn a ["DEBUG";"CLOSECLIENT";"1";"2"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"CLOSECLIENT"] with Resp.Error e->e="ERR No such client"|_->false) && Store.exec_conn d ["debug";"closeclient"]=Resp.Simple "OK" && Store.conn_killed d && not (Store.conn_killed a));
check "debug-help-closeclient" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=11 && String.sub t 0 11="CLOSECLIENT"|_->false) l|_->false));check "debug-config-unknown" ((match Store.exec ["DEBUG";"CONFIG"] with Resp.Error e->e="ERR unknown subcommand or wrong number of arguments"|_->false) && (match Store.exec ["debug";"config";"set-maxmemory";"0"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && not (List.exists (function Resp.Bulk (Some t)->String.length t>=6 && String.sub t 0 6="CONFIG"|_->false) l)|_->false));check "debug-stats-unknown" ((match Store.exec ["DEBUG";"STATS"] with Resp.Error e->e="ERR unknown subcommand or wrong number of arguments"|_->false) && (match Store.exec ["debug";"stats";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && not (List.exists (function Resp.Bulk (Some t)->String.length t>=5 && String.sub t 0 5="STATS"|_->false) l)|_->false));check "debug-memory-unknown" ((match Store.exec ["DEBUG";"MEMORY"] with Resp.Error e->e="ERR unknown subcommand or wrong number of arguments"|_->false) && (match Store.exec ["debug";"memory";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && not (List.exists (function Resp.Bulk (Some t)->String.length t>=6 && String.sub t 0 6="MEMORY"|_->false) l)|_->false));check "debug-set-active-expire-real" (Store.exec ["DEBUG";"SET-ACTIVE-EXPIRE";"0"]=Resp.Simple "OK" && ignore (Store.exec ["SET";"sae-k";"v";"PX";"30"]) = () && (Unix.sleepf 0.08; Store.active_expire_cycle ()=0) && Store.exec ["DEBUG";"SET-ACTIVE-EXPIRE";"1"]=Resp.Simple "OK" && Store.active_expire_cycle ()>=1 && Store.exec ["EXISTS";"sae-k"]=Resp.Int 0L && (match Store.exec ["DEBUG";"SET-ACTIVE-EXPIRE";"2"] with Resp.Error e->e="ERR value is not an integer or out of range"|_->false) && (match Store.exec ["DEBUG";"SET-ACTIVE-EXPIRE";"x"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"SET-ACTIVE-EXPIRE"] with Resp.Error _->true|_->false) && (match Store.exec ["debug";"set-active-expire";"1";"extra"] with Resp.Error _->true|_->false) && ignore (Store.exec ["HSETEX";"sae-h";"PX";"30";"FIELDS";"1";"f";"v"]) = () && (Unix.sleepf 0.08; ignore (Store.active_expire_cycle ()); Store.exec ["EXISTS";"sae-h"]=Resp.Int 0L));check "debug-jmap-real" (let path=Filename.temp_file "jmap" ".txt" in Sys.remove path; let read_all f=let ic=open_in_bin f in let n=in_channel_length ic in let b=Bytes.create n in really_input ic b 0 n; close_in ic; Bytes.to_string b in let contains hay needle=let lh=String.length hay and ln=String.length needle in let rec go i=i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in let ok=Store.exec ["DEBUG";"JMAP";path]=Resp.Simple "OK" && Sys.file_exists path in let body=if ok then read_all path else "" in let dir=Filename.dirname path in let default_ok=Store.exec ["CONFIG";"SET";"dir";dir]=Resp.Simple "OK" && Store.exec ["debug";"jmap"]=Resp.Simple "OK" && Sys.file_exists (Filename.concat dir "jmap.txt") && Store.exec ["CONFIG";"SET";"dir";"."]=Resp.Simple "OK" in (try Sys.remove path with _->()); (try Sys.remove (Filename.concat dir "jmap.txt") with _->()); ok && contains body "jmap pid:" && contains body "heap_words:" && String.length body>100 && default_ok && (match Store.exec ["DEBUG";"JMAP";"a";"b"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"JMAP";"/nonexistent-dir-xyz/jmap.txt"] with Resp.Error _->true|_->false));
check "debug-help-jmap" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=4 && String.sub t 0 4="JMAP"|_->false) l|_->false));check "debug-help-set-active-expire" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=17 && String.sub t 0 17="SET-ACTIVE-EXPIRE"|_->false) l|_->false));check "debug-structsize-real" (let contains hay needle=let lh=String.length hay and ln=String.length needle in let rec go i=i+ln<=lh && (String.sub hay i ln=needle || go (i+1)) in go 0 in (match Store.exec ["DEBUG";"STRUCTSIZE"], Store.exec ["debug";"structsize"] with Resp.Bulk (Some a), Resp.Bulk (Some b) -> a=b && contains a "sizeof(word) = " && contains a "sizeof(Resp.value) = " && contains a "sizeof(pubsub_client) = " && contains a "sizeof(command_info) = " && String.length a>100 | _->false) && (match Store.exec ["DEBUG";"STRUCTSIZE";"extra"] with Resp.Error _->true|_->false));check "debug-help-structsize" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=10 && String.sub t 0 10="STRUCTSIZE"|_->false) l|_->false));check "debug-stringmatch-test-real" (Store.exec ["DEBUG";"STRINGMATCH-TEST"]=Resp.Simple "Apparently Redis did not crash: test passed" && Store.exec ["debug";"stringmatch-test"]=Resp.Simple "Apparently Redis did not crash: test passed" && (match Store.exec ["DEBUG";"STRINGMATCH-TEST";"extra"] with Resp.Error _->true|_->false));check "debug-help-stringmatch-test" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && List.exists (function Resp.Bulk (Some t)->String.length t>=16 && String.sub t 0 16="STRINGMATCH-TEST"|_->false) l|_->false));check "debug-bitmap-unknown" (ignore(Store.exec ["SET";"bm1";"hello"]) = () && (match Store.exec ["DEBUG";"BITMAP";"bm1"] with Resp.Error e->e="ERR unknown subcommand or wrong number of arguments"|_->false) && (match Store.exec ["debug";"bitmap"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && not (List.exists (function Resp.Bulk (Some t)->String.length t>=6 && String.sub t 0 6="BITMAP"|_->false) l)|_->false));check "debug-repl-unknown" ((match Store.exec ["DEBUG";"REPL"] with Resp.Error e->e="ERR unknown subcommand or wrong number of arguments"|_->false) && (match Store.exec ["debug";"repl";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && not (List.exists (function Resp.Bulk (Some t)->String.length t>=4 && String.sub t 0 4="REPL"|_->false) l)|_->false));check "debug-dict-unknown" ((match Store.exec ["DEBUG";"DICT"] with Resp.Error e->e="ERR unknown subcommand or wrong number of arguments"|_->false) && (match Store.exec ["debug";"dict";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && not (List.exists (function Resp.Bulk (Some t)->String.length t>=4 && String.sub t 0 4="DICT"|_->false) l)|_->false));check "debug-set-skip-checksum-validation-real" (
  Store.crc64_xz "123456789" = 0x995DC9BBDF1939FAL
  && (ignore (Store.exec ["DEL";"sscv:src";"sscv:dst";"sscv:dst2"]);
      ignore (Store.exec ["SET";"sscv:src";"hello"]);
      let p = match Store.exec ["DUMP";"sscv:src"] with Resp.Bulk (Some p) -> p | _ -> "" in
      let bad = Bytes.of_string p in
      Bytes.set bad (Bytes.length bad - 1)
        (Char.chr (Char.code (Bytes.get bad (Bytes.length bad - 1)) lxor 0xff));
      let bad = Bytes.to_string bad in
      Store.exec ["DEBUG";"SET-SKIP-CHECKSUM-VALIDATION";"0"] = Resp.Simple "OK"
      && (match Store.exec ["RESTORE";"sscv:dst";"0";bad] with Resp.Error e -> e="ERR DUMP payload version or checksum are wrong" | _ -> false)
      && Store.exec ["EXISTS";"sscv:dst"] = Resp.Int 0L
      && Store.exec ["debug";"set-skip-checksum-validation";"1"] = Resp.Simple "OK"
      && Store.exec ["RESTORE";"sscv:dst";"0";bad] = Resp.Simple "OK"
      && Store.exec ["GET";"sscv:dst"] = Resp.Bulk (Some "hello")
      (* version is still checked while checksum validation is skipped *)
      && (let badver = Bytes.of_string p in
          Bytes.set badver (Bytes.length badver - 10) (Char.chr 99);
          match Store.exec ["RESTORE";"sscv:dst2";"0";Bytes.to_string badver] with Resp.Error e -> e="ERR DUMP payload version or checksum are wrong" | _ -> false)
      && Store.exec ["DEBUG";"SET-SKIP-CHECKSUM-VALIDATION";"0"] = Resp.Simple "OK"
      && (match Store.exec ["RESTORE";"sscv:dst2";"0";bad] with Resp.Error _ -> true | _ -> false)
      && Store.exec ["RESTORE";"sscv:dst2";"0";p] = Resp.Simple "OK"
      && Store.exec ["GET";"sscv:dst2"] = Resp.Bulk (Some "hello")
      && (match Store.exec ["DEBUG";"SET-SKIP-CHECKSUM-VALIDATION";"2"] with Resp.Error e -> e="ERR value is not an integer or out of range" | _ -> false)
      && (match Store.exec ["DEBUG";"SET-SKIP-CHECKSUM-VALIDATION";"yes"] with Resp.Error _ -> true | _ -> false)
      && (match Store.exec ["DEBUG";"SET-SKIP-CHECKSUM-VALIDATION"] with Resp.Error _ -> true | _ -> false)
      && (match Store.exec ["DEBUG";"SET-SKIP-CHECKSUM-VALIDATION";"1";"extra"] with Resp.Error _ -> true | _ -> false)
      (* the failed toggles above must not have enabled skipping *)
      && (match Store.exec ["RESTORE";"sscv:dst2";"0";bad;"REPLACE"] with Resp.Error _ -> true | _ -> false)));
check "debug-help-set-skip-checksum-validation" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l) -> List.length l=32 && List.exists (function Resp.Bulk (Some t) -> String.length t>=28 && String.sub t 0 28="SET-SKIP-CHECKSUM-VALIDATION" | _ -> false) l | _ -> false));
check "debug-aof-unknown" ((match Store.exec ["DEBUG";"AOF"] with Resp.Error e->e="ERR unknown subcommand or wrong number of arguments"|_->false) && (match Store.exec ["debug";"aof";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && not (List.exists (function Resp.Bulk (Some t)->String.length t>=3 && String.sub t 0 3="AOF"|_->false) l)|_->false));check "debug-cluster-unknown" ((match Store.exec ["DEBUG";"CLUSTER"] with Resp.Error e->e="ERR unknown subcommand or wrong number of arguments"|_->false) && (match Store.exec ["debug";"cluster";"extra"] with Resp.Error _->true|_->false) && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l)->List.length l=32 && not (List.exists (function Resp.Bulk (Some t)->String.length t>=7 && String.sub t 0 7="CLUSTER"|_->false) l)|_->false));check "debug-set-allow-access-expired-real" (
  Store.exec ["SET";"saae-k";"v";"PX";"30"] = Resp.Simple "OK"
  && Store.exec ["DEBUG";"SET-ALLOW-ACCESS-EXPIRED";"1"] = Resp.Simple "OK"
  && (Unix.sleepf 0.08; Store.exec ["GET";"saae-k"] = Resp.Bulk (Some "v"))
  && Store.exec ["EXISTS";"saae-k"] = Resp.Int 1L
  && Store.active_expire_cycle () = 0
  && Store.exec ["EXISTS";"saae-k"] = Resp.Int 1L
  && ignore (Store.exec ["HSET";"saae-h";"f";"hv"]) = ()
  && Store.exec ["PEXPIRE";"saae-h";"30"] = Resp.Int 1L
  && (Unix.sleepf 0.08; Store.exec ["HGET";"saae-h";"f"] = Resp.Bulk (Some "hv"))
  && Store.exec ["debug";"set-allow-access-expired";"0"] = Resp.Simple "OK"
  && Store.exec ["GET";"saae-k"] = Resp.Bulk None
  && Store.exec ["EXISTS";"saae-k"] = Resp.Int 0L
  && Store.exec ["HGET";"saae-h";"f"] = Resp.Bulk None
  && (match Store.exec ["DEBUG";"SET-ALLOW-ACCESS-EXPIRED";"2"] with Resp.Error e -> e="ERR value is not an integer or out of range" | _ -> false)
  && (match Store.exec ["DEBUG";"SET-ALLOW-ACCESS-EXPIRED";"yes"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"SET-ALLOW-ACCESS-EXPIRED"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"SET-ALLOW-ACCESS-EXPIRED";"1";"extra"] with Resp.Error _ -> true | _ -> false)
  && Store.exec ["SET";"saae-k2";"v2";"PX";"30"] = Resp.Simple "OK"
  && (Unix.sleepf 0.08; Store.exec ["GET";"saae-k2"] = Resp.Bulk None));
check "debug-help-set-allow-access-expired" ((match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some l) -> List.length l=32 && List.exists (function Resp.Bulk (Some t) -> String.length t>=24 && String.sub t 0 24="SET-ALLOW-ACCESS-EXPIRED" | _ -> false) l | _ -> false));
check "debug-key-unknown" ((ignore(Store.exec ["SET";"dk1";"hello"]);
  (match Store.exec ["DEBUG";"KEY";"dk1"] with Resp.Error e -> String.length e>=7 && String.sub e 0 7="ERR unk" | _ -> false)
  && (match Store.exec ["DEBUG";"key";"dk1"] with Resp.Error _ -> true | _ -> false)
  && Store.exec ["GET";"dk1"] = Resp.Bulk (Some "hello")));
check "debug-info-unknown" ((match Store.exec ["DEBUG";"INFO"] with Resp.Error e -> e="ERR unknown subcommand or wrong number of arguments" | _ -> false)
  && (match Store.exec ["DEBUG";"info";"x"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some xs) -> List.length xs=32 && not (List.exists (function Resp.Bulk (Some t) -> String.length t>=4 && String.sub t 0 4="INFO" | _ -> false) xs) | _ -> false));
check "debug-set-unknown" ((match Store.exec ["DEBUG";"SET";"1"] with Resp.Error e -> e="ERR unknown subcommand or wrong number of arguments" | _ -> false)
  && (match Store.exec ["DEBUG";"set"] with Resp.Error _ -> true | _ -> false)
  && Store.exec ["DEBUG";"SET-ACTIVE-EXPIRE";"1"] = Resp.Simple "OK"
  && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some xs) -> List.length xs=32 && not (List.exists (function Resp.Bulk (Some t) -> String.length t>=4 && String.sub t 0 4="SET\n" | _ -> false) xs) | _ -> false));
check "debug-get-unknown" ((ignore(Store.exec ["SET";"dg1";"hello"]);
  (match Store.exec ["DEBUG";"GET";"dg1"] with Resp.Error e -> e="ERR unknown subcommand or wrong number of arguments" | _ -> false)
  && (match Store.exec ["DEBUG";"get"] with Resp.Error _ -> true | _ -> false)
  && Store.exec ["GET";"dg1"] = Resp.Bulk (Some "hello")
  && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some xs) -> List.length xs=32 && not (List.exists (function Resp.Bulk (Some t) -> String.length t>=4 && String.sub t 0 4="GET\n" | _ -> false) xs) | _ -> false)));
check "debug-list-unknown" ((ignore(Store.exec ["DEL";"dl1"]);ignore(Store.exec ["RPUSH";"dl1";"a";"b"]);
  (match Store.exec ["DEBUG";"LIST";"dl1"] with Resp.Error e -> e="ERR unknown subcommand or wrong number of arguments" | _ -> false)
  && (match Store.exec ["DEBUG";"list"] with Resp.Error _ -> true | _ -> false)
  && Store.exec ["LRANGE";"dl1";"0";"-1"] = Resp.Array (Some [Resp.Bulk (Some "a");Resp.Bulk (Some "b")])
  && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some xs) -> List.length xs=32 && not (List.exists (function Resp.Bulk (Some t) -> String.length t>=5 && String.sub t 0 5="LIST\n" | _ -> false) xs) | _ -> false)));
check "debug-pause-cron-real" (Store.exec ["DEBUG";"SET-ACTIVE-EXPIRE";"1"] = Resp.Simple "OK"
  && Store.exec ["DEBUG";"PAUSE-CRON";"1"] = Resp.Simple "OK"
  && ignore (Store.exec ["SET";"pc-k";"v";"PX";"30"]) = ()
  && (Unix.sleepf 0.08; Store.active_expire_cycle () = 0)
  && Store.exec ["debug";"pause-cron";"0"] = Resp.Simple "OK"
  && Store.active_expire_cycle () >= 1
  && Store.exec ["EXISTS";"pc-k"] = Resp.Int 0L
  && (match Store.exec ["DEBUG";"PAUSE-CRON";"2"] with Resp.Error e -> e="ERR value is not an integer or out of range" | _ -> false)
  && (match Store.exec ["DEBUG";"PAUSE-CRON";"x"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"PAUSE-CRON"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"PAUSE-CRON";"1";"extra"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some xs) -> List.length xs=32 && List.exists (function Resp.Bulk (Some t) -> String.length t>=10 && String.sub t 0 10="PAUSE-CRON" | _ -> false) xs | _ -> false));
check "debug-test-unknown" ((match Store.exec ["DEBUG";"TEST"] with Resp.Error e -> e="ERR unknown subcommand or wrong number of arguments" | _ -> false)
  && (match Store.exec ["DEBUG";"TEST";"x"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["debug";"test"] with Resp.Error _ -> true | _ -> false)
  && (match Store.exec ["DEBUG";"HELP"] with Resp.Array (Some xs) -> List.length xs=32 && not (List.exists (function Resp.Bulk (Some t) -> String.length t>=5 && String.sub t 0 5="TEST\n" | _ -> false) xs) | _ -> false));
print_endline "redis tests OK"
