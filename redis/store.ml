let () = Random.self_init ()
let hashes:(string,(string,string)Hashtbl.t)Hashtbl.t=Hashtbl.create 64
let lists:(string,string list ref)Hashtbl.t=Hashtbl.create 64
let sets:(string,(string,unit)Hashtbl.t)Hashtbl.t=Hashtbl.create 64
let zsets:(string,(string,float)Hashtbl.t)Hashtbl.t=Hashtbl.create 64
(* HyperLogLog: exact member set backing (counts are exact, not estimated);
   kept apart from sets so TYPE reports "string" and PF/SADD cross-use is WRONGTYPE. *)
let hlls:(string,(string,unit)Hashtbl.t)Hashtbl.t=Hashtbl.create 64
(* Streams: entries in insertion order, id=(ms,seq), fields flat f/v list. *)
let streams:(string,((int64*int64)*string list) list ref)Hashtbl.t=Hashtbl.create 64
(* Stream metadata that can diverge from the entry list (XSETID/XDEL/XTRIM):
   (last-generated-id, entries-added, max-deleted-entry-id). *)
let stream_meta:(string,((int64*int64)*int64*(int64*int64)) ref)Hashtbl.t=Hashtbl.create 64
let fmt_stream_id (ms,seq) = Printf.sprintf "%Ld-%Ld" ms seq
let parse_stream_id s = match String.split_on_char '-' s with
  | [ms] -> (match Int64.of_string_opt ms with Some ms when ms>=0L -> Some (ms,0L) | _ -> None)
  | [ms;seq] -> (match Int64.of_string_opt ms, Int64.of_string_opt seq with Some ms,Some seq when ms>=0L && seq>=0L -> Some (ms,seq) | _ -> None)
  | _ -> None
let stream_meta_of k r = match Hashtbl.find_opt stream_meta k with
  | Some m -> m
  | None -> let last = match List.rev !r with (id,_)::_ -> id | [] -> (0L,0L) in
            let m = ref (last, Int64.of_int (List.length !r), (0L,0L)) in
            Hashtbl.replace stream_meta k m; m
let groups:((string*string),string list ref)Hashtbl.t=Hashtbl.create 16
(* PEL metadata per (key,group,id): (consumer, delivery-time-ms, delivery-count).
   [groups] holds the ordered pending-id list; this holds ownership/idle/retry. *)
let pel_meta:((string*string*string),(string*int64*int64))Hashtbl.t=Hashtbl.create 64
(* Consumer-group last-delivered-id (XGROUP CREATE / XREADGROUP / XCLAIM LASTID). *)
let group_last:((string*string),(int64*int64))Hashtbl.t=Hashtbl.create 16
(* Explicitly known consumer-group entries-read counter (XGROUP CREATE/SETID
   ENTRIESREAD); absent means unknown, reported as nil by XINFO GROUPS. *)
let group_entries_read:((string*string),int64)Hashtbl.t=Hashtbl.create 16
(* Registered consumers per (key,group,consumer): (seen-ms, active-ms).
   Consumers exist independently of pending entries (CREATECONSUMER), and
   are also created implicitly by XREADGROUP/XCLAIM/XAUTOCLAIM. *)
let consumers:((string*string*string),(int64*int64))Hashtbl.t=Hashtbl.create 16
let now_ms () = Int64.of_float (Unix.gettimeofday () *. 1000.)
let register_consumer k g c active =
  let now = now_ms () in
  match Hashtbl.find_opt consumers (k,g,c) with
  | Some (_,act) -> Hashtbl.replace consumers (k,g,c) (now, if active then now else act)
  | None -> Hashtbl.replace consumers (k,g,c) (now, now)
let clear_groups k =
  Hashtbl.filter_map_inplace (fun (kk,_) v -> if kk=k then None else Some v) groups;
  Hashtbl.filter_map_inplace (fun (kk,_,_) v -> if kk=k then None else Some v) pel_meta;
  Hashtbl.filter_map_inplace (fun (kk,_) v -> if kk=k then None else Some v) group_last;
  Hashtbl.filter_map_inplace (fun (kk,_) v -> if kk=k then None else Some v) group_entries_read;
  Hashtbl.filter_map_inplace (fun (kk,_,_) v -> if kk=k then None else Some v) consumers
(* CLIENT TRACKING invalidation hook: set once the conn registry exists
   (below).  Defined early so lazy expiry (expired/purge_hexpiry) can
   invalidate too.  Writer id (None = global/expiry) and written keys,
   or None for a flush (invalidate everything). *)
let tracking_notify_hook : (int option -> string list option -> unit) ref =
  ref (fun _ _ -> ())
let expiry:(string,float)Hashtbl.t=Hashtbl.create 64
(* Per-hash-field expiry (HSETEX EX/PX/...): (key,field) -> deadline. *)
let hexpiry:((string*string),float)Hashtbl.t=Hashtbl.create 64
let clear_hexpiry k = Hashtbl.filter_map_inplace (fun (kk,_) t -> if kk=k then None else Some t) hexpiry
let purge_hexpiry k = (match Hashtbl.find_opt hashes k with Some h -> let now=Unix.gettimeofday() and purged=ref false in Hashtbl.filter_map_inplace (fun (kk,f) t -> if kk=k && t<=now then (Hashtbl.remove h f; purged:=true; None) else Some t) hexpiry; if Hashtbl.length h=0 then (Hashtbl.remove hashes k; clear_hexpiry k); if !purged then !tracking_notify_hook None (Some [k]) | None -> ())
let watched:((string*string option) list) ref=ref []
let tbl : (string,string) Hashtbl.t = Hashtbl.create 1024
(* Last access time per key, for OBJECT IDLETIME; CLIENT NO-TOUCH
   suppresses updates from that connection. *)
let key_access:(string,float)Hashtbl.t=Hashtbl.create 64
(* LFU access-frequency tracking for OBJECT FREQ: only tracked while
   maxmemory-policy is an LFU policy (allkeys-lfu / volatile-lfu), as
   in Redis.  Counter is the 8-bit Morris (logarithmic) counter,
   initialised to LFU_INIT_VAL=5 on creation, probabilistically
   incremented on access, decayed by lfu-decay-time. *)
let maxmemory_policy = ref "noeviction"
let lfu_log_factor = ref 10
let lfu_decay_time = ref 1 (* minutes; 0 disables decay *)
(* AOF location for DEBUG LOADAOF, as CONFIG dir/appendfilename;
   appendonly mirrors the Redis flag (LOADAOF replays the file
   regardless, as in Redis). *)
let config_dir = ref "."
let config_appendfilename = ref "appendonly.aof"
let config_appendonly = ref "no"
let config_dbfilename = ref "dump.rdb"
let loadaof_active = ref false
(* DEBUG RESTART [grace <ms>]: the store only records the request
   (grace delay in milliseconds, as in Redis restartServer's delay);
   the server loop performs the actual execve of the current
   executable with the original argv after flushing the OK reply,
   mirroring Redis.  take_restart_request consumes the request. *)
let restart_request : int option ref = ref None
let take_restart_request () =
  let r = !restart_request in restart_request := None; r
(* Replication identity, as in Redis: master_replid is a 40-char hex
   id; changeReplicationId (DEBUG CHANGE-REPL-ID) moves the current
   id to master_replid2, sets second_replid_offset to
   master_repl_offset + 1, and generates a fresh id.  This port has
   no replication stream yet, so the offset stays 0; the identity
   rotation itself is real and observable via INFO replication. *)
let gen_replid () =
  String.init 40 (fun _ -> "0123456789abcdef".[Random.int 16])
let master_replid = ref (gen_replid ())
let master_replid2 = ref (String.make 40 '0')
let master_repl_offset = ref 0L
let second_replid_offset = ref (-1L)
let change_repl_id () =
  master_replid2 := !master_replid;
  second_replid_offset := Int64.succ !master_repl_offset;
  let rec fresh () =
    let id = gen_replid () in
    if id = !master_replid2 then fresh () else id in
  master_replid := fresh ()
let info_replication () =
  Printf.sprintf
    "# Replication\r\nrole:master\r\nconnected_slaves:0\r\nmaster_replid:%s\r\nmaster_replid2:%s\r\nmaster_repl_offset:%Ld\r\nsecond_replid_offset:%Ld\r\n"
    !master_replid !master_replid2 !master_repl_offset
    !second_replid_offset
let lfu_enabled () =
  let pol = !maxmemory_policy in
  String.length pol >= 4 && String.sub pol (String.length pol - 4) 4 = "-lfu"
let key_freq:(string,int*float)Hashtbl.t=Hashtbl.create 64
let lfu_decayed (counter,last) =
  if !lfu_decay_time <= 0 || counter <= 0 then counter
  else
    let periods =
      int_of_float ((Unix.gettimeofday () -. last) /. 60.)
      / !lfu_decay_time in
    max 0 (counter - periods)
let lfu_touch k =
  if lfu_enabled () then
    let now = Unix.gettimeofday () in
    match Hashtbl.find_opt key_freq k with
    | None -> Hashtbl.replace key_freq k (5, now)
    | Some entry ->
      let counter = lfu_decayed entry in
      (* Morris increment: p = 1/((counter-LFU_INIT_VAL)*log_factor+1)
         for counter > LFU_INIT_VAL, else always increment. *)
      let counter =
        if counter >= 255 then 255
        else if counter <= 5 then counter + 1
        else
          let p = 1. /. (float_of_int ((counter - 5) * !lfu_log_factor + 1)) in
          if Random.float 1.0 < p then counter + 1 else counter in
      Hashtbl.replace key_freq k (counter, now)
(* DEBUG SET-ALLOW-ACCESS-EXPIRED 0|1 (Redis
   server.allow_access_expired): when on, expired keys are not
   treated as expired -- lazy expiry on access and the active
   expiry cycle both leave them in place and readable, as in
   Redis keyIsExpired.  Turning it back off restores normal
   expiry (the next access deletes the key). *)
let allow_access_expired = ref false
let expired k = if !allow_access_expired then false else match Hashtbl.find_opt expiry k with Some t when t <= Unix.gettimeofday() -> Hashtbl.remove tbl k; Hashtbl.remove hashes k; Hashtbl.remove lists k; Hashtbl.remove sets k; Hashtbl.remove zsets k; Hashtbl.remove hlls k; Hashtbl.remove streams k; Hashtbl.remove stream_meta k; clear_groups k; Hashtbl.remove expiry k; clear_hexpiry k; Hashtbl.remove key_freq k; Hashtbl.remove key_access k; !tracking_notify_hook None (Some [k]); true | _ -> false
(* DEBUG SET-ACTIVE-EXPIRE 0|1 toggles the periodic active-expiry
   cycle (Redis server.active_expire_enabled); lazy expiry on access
   is unaffected, as in Redis.  The server loop runs
   active_expire_cycle at ~10 Hz; it deletes every key whose deadline
   has passed (and purges expired hash fields) without any client
   touching them, returning how many keys it removed. *)
let active_expire_enabled = ref true
(* DEBUG SET-SKIP-CHECKSUM-VALIDATION 0|1 (Redis
   server.skip_checksum_validation): when on, RESTORE skips the CRC
   check in verify_dump_payload (the version check still runs, as in
   Redis).  DUMP payloads here are the raw string value plus the
   Redis trailer shape -- 2-byte little-endian version, 8-byte
   little-endian CRC64 over value+version -- but the body is not RDB
   serialization and the CRC is CRC-64/XZ, not Redis's Jones CRC64
   (honest partial alignment: trailer layout and validation
   behaviour match, payload bytes do not interoperate). *)
let skip_checksum_validation = ref false
let crc64_table = Array.init 256 (fun i ->
  let crc = ref (Int64.of_int i) in
  for _ = 1 to 8 do
    crc := if Int64.logand !crc 1L <> 0L
           then Int64.logxor (Int64.shift_right_logical !crc 1)
                  0xC96C5795D7870F42L
           else Int64.shift_right_logical !crc 1
  done; !crc)
let crc64_xz s =
  let crc = ref (-1L) in
  String.iter (fun c ->
    let idx = Int64.to_int
        (Int64.logand (Int64.logxor !crc (Int64.of_int (Char.code c)))
           0xffL) in
    crc := Int64.logxor (Int64.shift_right_logical !crc 8)
             crc64_table.(idx)) s;
  Int64.logxor !crc (-1L)
let dump_payload_version = 11
let dump_payload v =
  let body = v
    ^ String.make 1 (Char.chr (dump_payload_version land 0xff))
    ^ String.make 1 (Char.chr (dump_payload_version lsr 8)) in
  let crc = crc64_xz body in
  body ^ String.init 8 (fun i ->
    Char.chr (Int64.to_int
      (Int64.logand (Int64.shift_right_logical crc (8 * i)) 0xffL)))
let verify_dump_payload p =
  let n = String.length p in
  if n < 10 then None
  else
    let ver = Char.code p.[n - 10] lor (Char.code p.[n - 9] lsl 8) in
    if ver < 1 || ver > dump_payload_version then None
    else if !skip_checksum_validation then Some (String.sub p 0 (n - 10))
    else
      let stored = ref 0L in
      for i = 0 to 7 do
        stored := Int64.logor !stored
          (Int64.shift_left (Int64.of_int (Char.code p.[n - 8 + i]))
             (8 * i))
      done;
      if !stored = crc64_xz (String.sub p 0 (n - 8))
      then Some (String.sub p 0 (n - 10)) else None
let active_expire_cycle () =
  if not !active_expire_enabled then 0
  else begin
    let keys = Hashtbl.fold (fun k _ acc -> k :: acc) expiry [] in
    let removed =
      List.fold_left (fun n k -> if expired k then n + 1 else n) 0 keys in
    let hkeys =
      Hashtbl.fold (fun (k, _) _ acc -> k :: acc) hexpiry [] in
    List.iter purge_hexpiry hkeys;
    removed
  end
let wrong="WRONGTYPE Operation against a key holding the wrong kind of value"
let exists k = Hashtbl.mem tbl k || Hashtbl.mem hashes k || Hashtbl.mem lists k || Hashtbl.mem sets k || Hashtbl.mem zsets k || Hashtbl.mem hlls k || Hashtbl.mem streams k
(* Internal encoding / refcount, shared by OBJECT and DEBUG OBJECT.
   Redis rules: canonical int64 strings are int, <=44B embstr, longer
   raw; small hash/zset listpack (<=128 entries, <=64B field/member/
   value) else hashtable/skiplist; all-int small set intset else
   listpack; list quicklist; stream listpacks; HLL raw.  Canonical
   0..9999 strings are shared-pool objects (refcount INT_MAX). *)
let canon_int_str v = match Int64.of_string_opt v with
  | Some n -> Int64.to_string n = v | None -> false
let object_encoding k =
  match Hashtbl.find_opt tbl k with
  | Some v -> if canon_int_str v then "int"
              else if String.length v <= 44 then "embstr" else "raw"
  | None -> (match Hashtbl.find_opt hashes k with
    | Some h -> if Hashtbl.length h <= 128 && Hashtbl.fold (fun f v a -> a && String.length f <= 64 && String.length v <= 64) h true then "listpack" else "hashtable"
    | None -> if Hashtbl.mem lists k then "quicklist"
      else (match Hashtbl.find_opt sets k with
        | Some h -> if Hashtbl.length h <= 512 && Hashtbl.fold (fun v () a -> a && canon_int_str v) h true then "intset" else "listpack"
        | None -> (match Hashtbl.find_opt zsets k with
          | Some h -> if Hashtbl.length h <= 128 && Hashtbl.fold (fun m _ a -> a && String.length m <= 64) h true then "listpack" else "skiplist"
          | None -> if Hashtbl.mem streams k then "listpacks" else "raw")))
let object_refcount k =
  match Hashtbl.find_opt tbl k with
  | Some v -> (match Int64.of_string_opt v with
      | Some n when Int64.to_string n = v && n >= 0L && n <= 9999L -> 2147483647L
      | _ -> 1L)
  | None -> 1L
(* Payload byte estimate for DEBUG OBJECT serializedlength: sum of the
   stored member/field/value bytes (zset scores count 8B each); not a
   byte-exact RDB length. *)
let object_payload_len k =
  match Hashtbl.find_opt tbl k with
  | Some v -> String.length v
  | None -> (match Hashtbl.find_opt hashes k with
    | Some h -> Hashtbl.fold (fun f v a -> a + String.length f + String.length v) h 0
    | None -> (match Hashtbl.find_opt lists k with
      | Some r -> List.fold_left (fun a v -> a + String.length v) 0 !r
      | None -> (match Hashtbl.find_opt sets k with
        | Some h -> Hashtbl.fold (fun v () a -> a + String.length v) h 0
        | None -> (match Hashtbl.find_opt zsets k with
          | Some h -> Hashtbl.fold (fun m _ a -> a + String.length m + 8) h 0
          | None -> (match Hashtbl.find_opt streams k with
            | Some r -> List.fold_left (fun a (_, fields) ->
                List.fold_left (fun a v -> a + String.length v) a fields) 0 !r
            | None -> if Hashtbl.mem hlls k then 12300 else 0)))))
let remove_all k = Hashtbl.remove key_freq k; Hashtbl.remove key_access k; Hashtbl.remove tbl k; Hashtbl.remove hashes k; Hashtbl.remove lists k; Hashtbl.remove sets k; Hashtbl.remove zsets k; Hashtbl.remove hlls k; Hashtbl.remove streams k; Hashtbl.remove stream_meta k; clear_groups k; Hashtbl.remove expiry k; clear_hexpiry k
(* Redis GEO: members live in a zset whose score is the 52-bit geohash
   (26 bits longitude interleaved with 26 bits latitude). *)
let geo_lat_min = -85.05112878
let geo_lat_max = 85.05112878
let geo_encode_range lon lat lat_min lat_max =
  let scale = 67108864. (* 2^26 *) in
  let clamp x = max 0L (min 67108863L x) in
  let lon_off = clamp (Int64.of_float ((lon +. 180.) /. 360. *. scale)) in
  let lat_off = clamp (Int64.of_float ((lat -. lat_min) /. (lat_max -. lat_min) *. scale)) in
  let bits = ref 0L in
  for i = 0 to 25 do
    let lb = Int64.logand (Int64.shift_right_logical lat_off i) 1L in
    let ob = Int64.logand (Int64.shift_right_logical lon_off i) 1L in
    bits := Int64.logor !bits (Int64.shift_left lb (2 * i));
    bits := Int64.logor !bits (Int64.shift_left ob (2 * i + 1))
  done;
  Int64.to_float !bits
let geo_encode lon lat = geo_encode_range lon lat geo_lat_min geo_lat_max
let geo_decode score =
  let bits = Int64.of_float score in
  let lat_off = ref 0L and lon_off = ref 0L in
  for i = 0 to 25 do
    let lb = Int64.logand (Int64.shift_right_logical bits (2 * i)) 1L in
    let ob = Int64.logand (Int64.shift_right_logical bits (2 * i + 1)) 1L in
    lat_off := Int64.logor !lat_off (Int64.shift_left lb i);
    lon_off := Int64.logor !lon_off (Int64.shift_left ob i)
  done;
  let scale = 67108864. in
  let lon = -180. +. (Int64.to_float !lon_off +. 0.5) /. scale *. 360. in
  let lat = geo_lat_min +. (Int64.to_float !lat_off +. 0.5) /. scale *. (geo_lat_max -. geo_lat_min) in
  (lon, lat)
let geo_dist_m (lon1, lat1) (lon2, lat2) =
  let rad d = d *. Float.pi /. 180. in
  let dlat = rad (lat2 -. lat1) and dlon = rad (lon2 -. lon1) in
  let a = sin (dlat /. 2.) ** 2. +. cos (rad lat1) *. cos (rad lat2) *. sin (dlon /. 2.) ** 2. in
  6372797.560856 *. 2. *. asin (sqrt a)
(* Deep-copy the entry at [a] onto [b] (all types + expiry); caller checks
   [a] exists and [a <> b]. Destination's old entry is discarded. *)
let copy_entry a b =
  remove_all b;
  (match Hashtbl.find_opt tbl a with Some v -> Hashtbl.replace tbl b v | None -> ());
  (match Hashtbl.find_opt hashes a with Some h -> Hashtbl.replace hashes b (Hashtbl.copy h) | None -> ());
  (match Hashtbl.find_opt lists a with Some r -> Hashtbl.replace lists b (ref !r) | None -> ());
  (match Hashtbl.find_opt sets a with Some h -> Hashtbl.replace sets b (Hashtbl.copy h) | None -> ());
  (match Hashtbl.find_opt zsets a with Some h -> Hashtbl.replace zsets b (Hashtbl.copy h) | None -> ());
  (match Hashtbl.find_opt hlls a with Some h -> Hashtbl.replace hlls b (Hashtbl.copy h) | None -> ());
  (match Hashtbl.find_opt streams a with Some r -> Hashtbl.replace streams b (ref !r) | None -> ());
  (match Hashtbl.find_opt stream_meta a with Some m -> Hashtbl.replace stream_meta b (ref !m) | None -> ());
  (match Hashtbl.find_opt expiry a with Some t -> Hashtbl.replace expiry b t | None -> ());
  Hashtbl.iter (fun (kk,f) t -> if kk=a then Hashtbl.replace hexpiry (b,f) t) hexpiry
(* MEMORY USAGE accounting model, mirroring Redis objectComputeSize:
   dict entry + key SDS + robj (+ expires dict entry when a TTL is set),
   plus the value object.  Canonical-integer strings store the value in
   the robj pointer (shared pool included), embstr/raw pay for their SDS;
   collections pay a container overhead plus per-entry cost that grows
   when they leave their compact encoding; HLL is the dense 12K register
   array.  SAMPLES n (default 5, 0 = all) estimates a collection from
   the average of the first n entries, as Redis does. *)
let memory_usage k samples =
  let sds_size n = n + (if n < 32 then 2 else if n < 256 then 4 else 6) in
  let canon_int v = match Int64.of_string_opt v with
    | Some n -> Int64.to_string n = v | None -> false in
  let sampled sizes =
    let n = List.length sizes in
    if samples <= 0 || n <= samples then List.fold_left (+) 0 sizes
    else
      let rec take i acc = function
        | [] -> acc | x :: r -> if i <= 0 then acc else take (i-1) (acc+x) r in
      take samples 0 sizes * n / samples in
  let base = 24 + sds_size (String.length k) + 16
             + (ignore (expired k); if Hashtbl.mem expiry k then 24 else 0) in
  let value =
    match Hashtbl.find_opt tbl k with
    | Some v -> if canon_int v then 0 else sds_size (String.length v) + 2
    | None -> (match Hashtbl.find_opt hashes k with
      | Some h ->
        let compact = Hashtbl.length h <= 128 &&
          Hashtbl.fold (fun f v a -> a && String.length f <= 64 && String.length v <= 64) h true in
        (if compact then 32 else 128) +
        sampled (Hashtbl.fold (fun f v a ->
          (String.length f + String.length v + (if compact then 4 else 48)) :: a) h [])
      | None -> (match Hashtbl.find_opt lists k with
        | Some r -> 64 + sampled (List.map (fun e -> String.length e + 4) !r)
        | None -> (match Hashtbl.find_opt sets k with
          | Some h ->
            if Hashtbl.length h <= 512 &&
               Hashtbl.fold (fun v () a -> a && canon_int v) h true
            then 16 + Hashtbl.length h * 8
            else 64 + sampled (Hashtbl.fold (fun v () a -> (String.length v + 16) :: a) h [])
          | None -> (match Hashtbl.find_opt zsets k with
            | Some h ->
              let compact = Hashtbl.length h <= 128 &&
                Hashtbl.fold (fun m _ a -> a && String.length m <= 64) h true in
              (if compact then 32 else 128) +
              sampled (Hashtbl.fold (fun m _ a ->
                (String.length m + 8 + (if compact then 4 else 64)) :: a) h [])
            | None -> (match Hashtbl.find_opt streams k with
              | Some r -> 64 + sampled (List.map (fun (_, fields) ->
                  32 + List.fold_left (fun a f -> a + String.length f + 2) 0 fields) !r)
              | None -> if Hashtbl.mem hlls k then 12320 else 0))))) in
  base + value
(* MEMORY DOCTOR: report derived from the same accounting as MEMORY
   USAGE, summed over every live key.  Peak is the largest total this
   accounting has observed at a DOCTOR call (monotonic, survives
   FLUSHALL, as in Redis).  Sizes use Redis bytesToHuman formatting.
   Warnings: a single key holding at least half of all accounted
   memory (and >= 1MiB), and a peak at least twice the current total.
   There is no Lua engine, so its line is a true 0. *)
let memory_peak = ref 0
let bytes_to_human n =
  if n < 1024 then Printf.sprintf "%dB" n
  else if n < 1024 * 1024 then Printf.sprintf "%.2fK" (float_of_int n /. 1024.)
  else if n < 1024 * 1024 * 1024 then
    Printf.sprintf "%.2fM" (float_of_int n /. 1048576.)
  else Printf.sprintf "%.2fG" (float_of_int n /. 1073741824.)
(* Sum of MEMORY USAGE over every live key (expired keys purged),
   with the live-key count, the count carrying a TTL, and the
   biggest key.  Shared by MEMORY DOCTOR and MEMORY STATS so both
   report the same dataset. *)
let memory_dataset () =
  let seen = Hashtbl.create 64 in
  let collect tbl =
    Hashtbl.iter (fun k _ -> Hashtbl.replace seen k ()) tbl in
  collect tbl; collect hashes; collect lists; collect sets;
  collect zsets; collect hlls; collect streams;
  let total = ref 0 and keys = ref 0 and expires = ref 0 in
  let biggest_key = ref "" and biggest = ref 0 in
  Hashtbl.iter (fun k () ->
    if not (expired k) then begin
      let u = memory_usage k 0 in
      total := !total + u;
      incr keys;
      ignore (expired k); if Hashtbl.mem expiry k then incr expires;
      if u > !biggest then (biggest := u; biggest_key := k)
    end) seen;
  (!total, !keys, !expires, !biggest_key, !biggest)
let memory_doctor () =
  let (total_v, _, _, biggest_key_v, biggest_v) = memory_dataset () in
  let total = ref total_v and biggest_key = ref biggest_key_v in
  let biggest = ref biggest_v in
  if !total > !memory_peak then memory_peak := !total;
  let warnings = ref [] in
  if !biggest >= 1024 * 1024 && !biggest * 2 > !total then
    warnings := Printf.sprintf
      "* Warning: the biggest key '%s' accounts for %s of the %s total \
       memory used. Consider splitting it or using a more compact encoding."
      !biggest_key (bytes_to_human !biggest) (bytes_to_human !total)
      :: !warnings;
  if !memory_peak >= 2 * !total && !memory_peak - !total >= 65536 then
    warnings := Printf.sprintf
      "* Warning: peak memory (%s) is much larger than the memory \
       currently used (%s); the instance once held far more data than \
       it does now."
      (bytes_to_human !memory_peak) (bytes_to_human !total)
      :: !warnings;
  let warnings = List.rev !warnings in
  let head =
    if warnings = [] then
      "Sam, I have no problem to report. I can only account for what \
       happens on this instance."
    else
      "Sam, I have a few problems to report. I can only account for \
       what happens on this instance." in
  Printf.sprintf
    "%s\n\nPeak memory: %s\nPeak memory used: %s\nTotal memory used: %s\n\
     Memory used by lua engine: 0\n%s\nI have few memory hints for you:\n\n\
     * Hashes are encoded as listpacks when they have less than 128 \
     entries, and the biggest entry does not exceed 64 bytes.\n\
     * Sets are encoded as intsets when they have less than 512 entries, \
     and the biggest entry is not greater than 64. Note that 64 is the \
     biggest integer in the set, not the biggest string.\n\
     * Sorted sets are encoded as listpacks when they have less than 128 \
     entries and the biggest entry does not exceed 64 bytes.\n\
     * Lists are encoded as listpacks when the biggest entry does not \
     exceed 64 bytes.\n"
    head (bytes_to_human !memory_peak) (bytes_to_human !memory_peak)
    (bytes_to_human !total)
    (if warnings = [] then ""
     else "\n" ^ String.concat "\n" warnings ^ "\n")
let nogroup k g cmd = Resp.Error (Printf.sprintf "NOGROUP No such key '%s' or consumer group '%s' in %s command" k g cmd)
let pel_entry k g id = Hashtbl.find_opt pel_meta (k,g,id)
let xpending k g rest =
  if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
  else match Hashtbl.find_opt groups (k,g) with
  | None -> nogroup k g "XPENDING"
  | Some pel ->
    let now = now_ms () in
    let meta id = match pel_entry k g id with Some m -> m | None -> ("", now, 1L) in
    (match rest with
     | [] ->
       let counts = Hashtbl.create 8 in
       List.iter (fun id -> let (c,_,_) = meta id in
         Hashtbl.replace counts c (1 + (match Hashtbl.find_opt counts c with Some n -> n | None -> 0))) !pel;
       let consumers = Hashtbl.fold (fun c n acc -> (c,n)::acc) counts [] |> List.sort compare in
       Resp.Array (Some [Resp.Int (Int64.of_int (List.length !pel));
         Resp.Bulk (List.nth_opt !pel 0);
         Resp.Bulk (List.nth_opt (List.rev !pel) 0);
         Resp.Array (Some (List.map (fun (c,n) -> Resp.Array (Some [Resp.Bulk (Some c); Resp.Int (Int64.of_int n)])) consumers))])
     | _ ->
       (* XPENDING key group [IDLE min-idle] start end count [consumer] *)
       let idle_min, rest = match rest with
         | x::v::tl when String.uppercase_ascii x="IDLE" ->
           (match Int64.of_string_opt v with Some n when n>=0L -> (Some n, tl) | _ -> (Some (-1L), tl))
         | _ -> (None, rest) in
       (match idle_min, rest with
        | Some (-1L), _ -> Resp.Error "ERR value is not an integer or out of range"
        | _, start::finish::count::extra ->
          let parse_bound excl s =
            if s="-" then Some ((0L,0L), false)
            else if s="+" then Some ((Int64.max_int,Int64.max_int), false)
            else if String.length s>1 && s.[0]='(' then
              (match parse_stream_id (String.sub s 1 (String.length s-1)) with Some id -> Some (id, true) | None -> None)
            else (match parse_stream_id s with Some id -> Some (id, excl) | None -> None) in
          (match parse_bound false start, parse_bound false finish, Int64.of_string_opt count, extra with
           | Some (lo,lo_ex), Some (hi,hi_ex), Some cnt, ([]|[_]) when cnt>=0L ->
             let consumer = match extra with [c] -> Some c | _ -> None in
             let rows = List.filter_map (fun id ->
               match parse_stream_id id with
               | None -> None
               | Some pid ->
                 if (if lo_ex then pid>lo else pid>=lo) && (if hi_ex then pid<hi else pid<=hi) then
                   let (c,delivered,retry) = meta id in
                   let idle = max 0L (Int64.sub now delivered) in
                   if (match idle_min with Some m -> idle>=m | None -> true)
                      && (match consumer with Some cc -> cc=c | None -> true)
                   then Some (Resp.Array (Some [Resp.Bulk (Some id); Resp.Bulk (Some c); Resp.Int idle; Resp.Int retry]))
                   else None
                 else None) !pel in
             Resp.Array (Some (List.filteri (fun i _ -> Int64.of_int i < cnt) rows))
           | _ -> Resp.Error "ERR syntax error")
        | _ -> Resp.Error "ERR syntax error"))
(* XCLAIM key group consumer min-idle-time id [id ...]
     [IDLE ms] [TIME unix-ms] [RETRYCOUNT count] [FORCE] [JUSTID] [LASTID lastid]
   Transfers PEL ownership only when the entry has been idle at least
   min-idle-time; FORCE creates a PEL entry for an existing stream entry
   that is not pending. JUSTID returns ids only and does not bump the
   delivery count. Entries that vanished from the stream are dropped
   from the PEL and reported as nil (omitted under JUSTID). *)
let xclaim k g consumer min_idle_s rest =
  if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
  else match Hashtbl.find_opt streams k, Hashtbl.find_opt groups (k,g) with
  | _, None -> nogroup k g "XCLAIM"
  | None, Some _ -> nogroup k g "XCLAIM"
  | Some stream, Some pel ->
    (match Int64.of_string_opt min_idle_s with
     | None -> Resp.Error "ERR value is not an integer or out of range"
     | Some min_idle when min_idle < 0L -> Resp.Error "ERR min-idle-time must be non-negative"
     | Some min_idle ->
       let rec parse ids idle time retry force justid lastid = function
         | [] -> Ok (List.rev ids, idle, time, retry, force, justid, lastid)
         | x::v::tl when String.uppercase_ascii x="IDLE" ->
           (match Int64.of_string_opt v with
            | Some n when n>=0L -> parse ids (Some n) None retry force justid lastid tl
            | Some _ -> Error "ERR IDLE time must be non-negative"
            | None -> Error "ERR value is not an integer or out of range")
         | x::v::tl when String.uppercase_ascii x="TIME" ->
           (match Int64.of_string_opt v with
            | Some n when n>=0L -> parse ids None (Some n) retry force justid lastid tl
            | Some _ -> Error "ERR TIME must be non-negative"
            | None -> Error "ERR value is not an integer or out of range")
         | x::v::tl when String.uppercase_ascii x="RETRYCOUNT" ->
           (match Int64.of_string_opt v with
            | Some n when n>=0L -> parse ids idle time (Some n) force justid lastid tl
            | Some _ -> Error "ERR RETRYCOUNT must be non-negative"
            | None -> Error "ERR value is not an integer or out of range")
         | x::v::tl when String.uppercase_ascii x="LASTID" ->
           (match parse_stream_id v with
            | Some id -> parse ids idle time retry force justid (Some id) tl
            | None -> Error "ERR Invalid stream ID specified as stream command argument")
         | x::tl when String.uppercase_ascii x="FORCE" -> parse ids idle time retry true justid lastid tl
         | x::tl when String.uppercase_ascii x="JUSTID" -> parse ids idle time retry force true lastid tl
         | x::_ when List.mem (String.uppercase_ascii x) ["IDLE";"TIME";"RETRYCOUNT";"LASTID"] ->
           Error "ERR syntax error"
         | x::tl ->
           (match parse_stream_id x with
            | Some pid -> parse ((x,pid)::ids) idle time retry force justid lastid tl
            | None -> Error "ERR Invalid stream ID specified as stream command argument") in
       (match parse [] None None None false false None rest with
        | Error e -> Resp.Error e
        | Ok ([], _, _, _, _, _, _) -> Resp.Error "ERR syntax error"
        | Ok (ids, idle_opt, time_opt, retry_opt, force, justid, lastid_opt) ->
          register_consumer k g consumer false;
          (match lastid_opt with
           | Some lid ->
             let cur = match Hashtbl.find_opt group_last (k,g) with Some c -> c | None -> (0L,0L) in
             if lid > cur then Hashtbl.replace group_last (k,g) lid
           | None -> ());
          let now = now_ms () in
          let delivery = match time_opt, idle_opt with
            | Some t, _ -> t
            | None, Some idle -> Int64.sub now idle
            | None, None -> now in
          let results = List.map (fun (_raw,pid) ->
            let id = fmt_stream_id pid in
            let entry = List.find_opt (fun (eid,_) -> eid=pid) !stream in
            match pel_entry k g id with
            | None when not force -> None
            | Some (_,delivered,_) when Int64.sub now delivered < min_idle -> None
            | pel_opt ->
              (match entry with
               | None ->
                 (* Vanished entry: drop from PEL, report nil. *)
                 pel := List.filter (fun x -> x<>id) !pel;
                 Hashtbl.remove pel_meta (k,g,id);
                 None
               | Some (_,fields) ->
                 let retry = match retry_opt, pel_opt with
                   | Some n, _ -> n
                   | None, Some (_,_,old) -> if justid then old else Int64.succ old
                   | None, None -> if justid then 0L else 1L in
                 if not (List.mem id !pel) then
                   pel := List.sort (fun a b ->
                     match parse_stream_id a, parse_stream_id b with
                     | Some x, Some y -> compare x y | _ -> compare a b) (id :: !pel);
                 Hashtbl.replace pel_meta (k,g,id) (consumer, delivery, retry);
                 Some (id, fields))) ids in
          if List.exists (function Some _ -> true | None -> false) results then
            register_consumer k g consumer true;
          if justid then
            Resp.Array (Some (List.filter_map (function Some (id,_) -> Some (Resp.Bulk (Some id)) | None -> None) results))
          else
            Resp.Array (Some (List.map (function
              | Some (id,fields) -> Resp.Array (Some [Resp.Bulk (Some id);
                  Resp.Array (Some (List.map (fun x -> Resp.Bulk (Some x)) fields))])
              | None -> Resp.Array None) results))))
(* XAUTOCLAIM key group consumer min-idle-time start [COUNT count] [JUSTID]
   Scans up to [count] (default 100) PEL entries at/after [start], claiming
   those idle at least min-idle-time: ownership moves to [consumer],
   delivery time resets to now, delivery count bumps unless JUSTID.
   PEL entries whose stream entry vanished are dropped and reported in
   the third array. Reply: [next-cursor; claimed; deleted-ids], where
   next-cursor is the first unscanned PEL id, or 0-0 at end of PEL. *)
let xautoclaim k g consumer min_idle_s start_s rest =
  if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
  else match Hashtbl.find_opt streams k, Hashtbl.find_opt groups (k,g) with
  | _, None -> nogroup k g "XAUTOCLAIM"
  | None, Some _ -> nogroup k g "XAUTOCLAIM"
  | Some stream, Some pel ->
    let rec opts count justid = function
      | [] -> Ok (count, justid)
      | x::v::tl when String.uppercase_ascii x="COUNT" ->
        (match Int64.of_string_opt v with
         | Some n when n>0L -> opts n justid tl
         | _ -> Error "ERR COUNT must be > 0")
      | x::tl when String.uppercase_ascii x="JUSTID" -> opts count true tl
      | _ -> Error "ERR syntax error" in
    (match Int64.of_string_opt min_idle_s, parse_stream_id start_s, opts 100L false rest with
     | None, _, _ -> Resp.Error "ERR value is not an integer or out of range"
     | Some n, _, _ when n<0L -> Resp.Error "ERR min-idle-time must be non-negative"
     | _, None, _ -> Resp.Error "ERR Invalid stream ID specified as stream command argument"
     | _, _, Error e -> Resp.Error e
     | Some min_idle, Some start, Ok (count, justid) ->
       register_consumer k g consumer false;
       let now = now_ms () in
       let ids = List.filter (fun id -> match parse_stream_id id with Some pid -> pid>=start | None -> false) !pel in
       let scanned = List.filteri (fun i _ -> Int64.of_int i < count) ids in
       let cursor = match List.nth_opt ids (Int64.to_int count) with
         | Some id when List.length ids > Int64.to_int count -> id
         | _ -> "0-0" in
       let claimed = ref [] and deleted = ref [] in
       List.iter (fun id ->
         let pid = match parse_stream_id id with Some p -> p | None -> (0L,0L) in
         match List.find_opt (fun (eid,_) -> eid=pid) !stream with
         | None ->
           pel := List.filter (fun x -> x<>id) !pel;
           Hashtbl.remove pel_meta (k,g,id);
           deleted := Resp.Bulk (Some id) :: !deleted
         | Some (_,fields) ->
           let (_,delivered,retry) = match pel_entry k g id with
             | Some m -> m | None -> ("", now, 1L) in
           if Int64.sub now delivered >= min_idle then begin
             Hashtbl.replace pel_meta (k,g,id)
               (consumer, now, if justid then retry else Int64.succ retry);
             claimed := (if justid then Resp.Bulk (Some id)
               else Resp.Array (Some [Resp.Bulk (Some id);
                 Resp.Array (Some (List.map (fun x -> Resp.Bulk (Some x)) fields))])) :: !claimed
           end) scanned;
       if !claimed <> [] then register_consumer k g consumer true;
       Resp.Array (Some [Resp.Bulk (Some cursor);
         Resp.Array (Some (List.rev !claimed));
         Resp.Array (Some (List.rev !deleted))]))
(* Pub/Sub: a real subscription registry. Each connection (and the implicit
   client behind [exec]) owns its channel/pattern subscription sets; the
   global registry is what PUBSUB CHANNELS/NUMSUB/NUMPAT and PUBLISH count.
   Published messages are queued per receiving client; the server drains
   every client's queue after each command and pushes to idle subscribers
   over their sockets (cross-connection push). *)
let glob_match pat s =
  let lp = String.length pat and ls = String.length s in
  let memo = Hashtbl.create 64 in
  let rec go p i =
    match Hashtbl.find_opt memo (p, i) with
    | Some r -> r
    | None ->
      let r =
        if p >= lp then i >= ls
        else match pat.[p] with
          | '*' ->
            let rec skip q = if q < lp && pat.[q] = '*' then skip (q + 1) else q in
            let p' = skip p in
            let rec try_at j = j <= ls && (go p' j || try_at (j + 1)) in
            try_at i
          | '?' -> i < ls && go (p + 1) (i + 1)
          | '[' when p + 1 < lp ->
            let neg, start = if pat.[p + 1] = '^' then (true, p + 2) else (false, p + 1) in
            let rec scan q acc =
              if q >= lp then None
              else if pat.[q] = ']' && q > start then Some (List.rev acc, q + 1)
              else if pat.[q] = '\\' && q + 1 < lp then scan (q + 2) ((pat.[q + 1], pat.[q + 1]) :: acc)
              else if q + 2 < lp && pat.[q + 1] = '-' && pat.[q + 2] <> ']' then scan (q + 3) ((pat.[q], pat.[q + 2]) :: acc)
              else scan (q + 1) ((pat.[q], pat.[q]) :: acc) in
            (match scan start [] with
             | Some (ranges, p') ->
               i < ls && (let c = s.[i] in List.exists (fun (a, b) -> c >= a && c <= b) ranges <> neg)
               && go p' (i + 1)
             | None -> i < ls && s.[i] = '[' && go (p + 1) (i + 1))
          | '\\' when p + 1 < lp -> i < ls && s.[i] = pat.[p + 1] && go (p + 2) (i + 1)
          | c -> i < ls && s.[i] = c && go (p + 1) (i + 1) in
      Hashtbl.replace memo (p, i) r; r in
  go 0 0
type pubsub_client = { pc_id : int; mutable pc_subs : string list;
                       mutable pc_psubs : string list; mutable pc_queue : Resp.value list }
let pubsub_clients : (int, pubsub_client) Hashtbl.t = Hashtbl.create 16
let pubsub_next_id = ref 1
let make_pubsub_client () =
  let c = { pc_id = !pubsub_next_id; pc_subs = []; pc_psubs = []; pc_queue = [] } in
  incr pubsub_next_id; Hashtbl.replace pubsub_clients c.pc_id c; c
let default_pubsub_client =
  let c = { pc_id = 0; pc_subs = []; pc_psubs = []; pc_queue = [] } in
  Hashtbl.replace pubsub_clients 0 c; c
let pubsub_total c = List.length c.pc_subs + List.length c.pc_psubs
let channel_sub_count ch =
  Hashtbl.fold (fun _ c acc -> if List.mem ch c.pc_subs then acc + 1 else acc) pubsub_clients 0
let pubsub_arity cmd = Resp.Error (Printf.sprintf "ERR wrong number of arguments for '%s' command" cmd)
let pubsub_reply kind name c =
  Resp.Array (Some [Resp.Bulk (Some kind);
                    (match name with Some n -> Resp.Bulk (Some n) | None -> Resp.Bulk None);
                    Resp.Int (Int64.of_int (pubsub_total c))])
let pubsub_multi = function [x] -> x | xs -> Resp.Multi xs
let pubsub_exec c args =
  let bulk x = Resp.Bulk (Some x) in
  match args with
  | [] -> None
  | cmd :: rest ->
    (match String.uppercase_ascii cmd, rest with
     | "SUBSCRIBE", [] -> Some (pubsub_arity "subscribe")
     | "SUBSCRIBE", chans ->
       Some (pubsub_multi (List.map (fun ch ->
         if not (List.mem ch c.pc_subs) then c.pc_subs <- c.pc_subs @ [ch];
         pubsub_reply "subscribe" (Some ch) c) chans))
     | "PSUBSCRIBE", [] -> Some (pubsub_arity "psubscribe")
     | "PSUBSCRIBE", pats ->
       Some (pubsub_multi (List.map (fun pat ->
         if not (List.mem pat c.pc_psubs) then c.pc_psubs <- c.pc_psubs @ [pat];
         pubsub_reply "psubscribe" (Some pat) c) pats))
     | "UNSUBSCRIBE", [] ->
       if c.pc_subs = [] then Some (pubsub_reply "unsubscribe" None c)
       else let chans = c.pc_subs in
         Some (pubsub_multi (List.map (fun ch ->
           c.pc_subs <- List.filter (fun x -> x <> ch) c.pc_subs;
           pubsub_reply "unsubscribe" (Some ch) c) chans))
     | "UNSUBSCRIBE", chans ->
       Some (pubsub_multi (List.map (fun ch ->
         c.pc_subs <- List.filter (fun x -> x <> ch) c.pc_subs;
         pubsub_reply "unsubscribe" (Some ch) c) chans))
     | "PUNSUBSCRIBE", [] ->
       if c.pc_psubs = [] then Some (pubsub_reply "punsubscribe" None c)
       else let pats = c.pc_psubs in
         Some (pubsub_multi (List.map (fun pat ->
           c.pc_psubs <- List.filter (fun x -> x <> pat) c.pc_psubs;
           pubsub_reply "punsubscribe" (Some pat) c) pats))
     | "PUNSUBSCRIBE", pats ->
       Some (pubsub_multi (List.map (fun pat ->
         c.pc_psubs <- List.filter (fun x -> x <> pat) c.pc_psubs;
         pubsub_reply "punsubscribe" (Some pat) c) pats))
     | "PUBLISH", [ch; msg] ->
       let receivers = ref 0 in
       Hashtbl.iter (fun _ cl ->
         if List.mem ch cl.pc_subs then begin
           incr receivers;
           cl.pc_queue <- cl.pc_queue @ [Resp.Array (Some [bulk "message"; bulk ch; bulk msg])]
         end;
         List.iter (fun pat ->
           if glob_match pat ch then begin
             incr receivers;
             cl.pc_queue <- cl.pc_queue @ [Resp.Array (Some [bulk "pmessage"; bulk pat; bulk ch; bulk msg])]
           end) cl.pc_psubs) pubsub_clients;
       Some (Resp.Int (Int64.of_int !receivers))
     | "PUBLISH", _ -> Some (pubsub_arity "publish")
     | "PUBSUB", [] -> Some (pubsub_arity "pubsub")
     | "PUBSUB", sub :: srest ->
       (match String.uppercase_ascii sub, srest with
        | "CHANNELS", [] -> Some (Resp.Array (Some (List.map bulk
            (List.sort compare (Hashtbl.fold (fun _ cl acc ->
               List.fold_left (fun a ch -> if List.mem ch a then a else ch :: a) acc cl.pc_subs)
               pubsub_clients [])))))
        | "CHANNELS", [pat] -> Some (Resp.Array (Some (List.map bulk
            (List.sort compare (Hashtbl.fold (fun _ cl acc ->
               List.fold_left (fun a ch -> if glob_match pat ch && not (List.mem ch a) then ch :: a else a)
                 acc cl.pc_subs) pubsub_clients [])))))
        | "CHANNELS", _ -> Some (pubsub_arity "pubsub|channels")
        | "NUMSUB", chans -> Some (Resp.Array (Some (List.concat_map (fun ch ->
            [bulk ch; Resp.Int (Int64.of_int (channel_sub_count ch))]) chans)))
        | "NUMPAT", [] -> Some (Resp.Int (Int64.of_int
            (Hashtbl.fold (fun _ cl acc -> acc + List.length cl.pc_psubs) pubsub_clients 0)))
        | "NUMPAT", _ -> Some (pubsub_arity "pubsub|numpat")
        | "HELP", [] -> Some (Resp.Array (Some (List.map bulk [
            "PUBSUB <subcommand> [<arg> [value] [opt] ...]. Subcommands are:";
            "CHANNELS [<pattern>]";
            "    Return the currently active channels matching a pattern (default: all).";
            "NUMSUB [<channel> ...]";
            "    Return the number of subscribers for the specified channels, excluding pattern subscribers.";
            "NUMPAT";
            "    Return the total number of pattern subscriptions.";
            "HELP"])))
        | _ -> Some (Resp.Error (Printf.sprintf
            "ERR unknown subcommand or wrong number of arguments for '%s'. Try PUBSUB HELP."
            (String.lowercase_ascii sub))))
     | _ -> None)
let xread args = match args with _::"STREAMS"::k::last::_ -> (match Hashtbl.find_opt streams k with Some r -> let entries=List.filter (fun ((ms,seq),_) -> Printf.sprintf "%Ld-%Ld" ms seq > last) !r in if entries=[] then Resp.Array None else Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some k);Resp.Array (Some (List.map (fun ((ms,seq),f)->Resp.Array (Some [Resp.Bulk (Some (Printf.sprintf "%Ld-%Ld" ms seq));Resp.Array (Some (List.map (fun x->Resp.Bulk (Some x)) f))])) entries))])]) | None -> Resp.Array None) | _ -> Resp.Array None
let client_name=ref None
let global_no_evict=ref false
let global_no_touch=ref false
let global_lib_name=ref ""
let global_lib_ver=ref ""
let global_db=ref 0
let global_resp=ref 2
let global_user=ref "default"
let global_last_cmd=ref "client"
let global_argv_mem=ref 0

(* Multi-DB keyspaces: the tables above hold the currently materialised
   DB ([active_db]); the other 15 DBs live as snapshots.  SELECT (global
   pseudo-connection or a real connection) switches materialisation, so
   each DB is an independent keyspace as in Redis.  MOVE deep-copies the
   entry into the destination snapshot and removes it from the source;
   it fails (0) when the destination already holds the key. *)
type db_snapshot = {
  s_tbl : (string, string) Hashtbl.t;
  s_hashes : (string, (string, string) Hashtbl.t) Hashtbl.t;
  s_lists : (string, string list ref) Hashtbl.t;
  s_sets : (string, (string, unit) Hashtbl.t) Hashtbl.t;
  s_zsets : (string, (string, float) Hashtbl.t) Hashtbl.t;
  s_hlls : (string, (string, unit) Hashtbl.t) Hashtbl.t;
  s_streams : (string, ((int64 * int64) * string list) list ref) Hashtbl.t;
  s_stream_meta : (string, ((int64 * int64) * int64 * (int64 * int64)) ref) Hashtbl.t;
  s_expiry : (string, float) Hashtbl.t;
  s_hexpiry : ((string * string), float) Hashtbl.t;
  s_groups : ((string * string), string list ref) Hashtbl.t;
  s_pel_meta : ((string * string * string), (string * int64 * int64)) Hashtbl.t;
  s_group_last : ((string * string), (int64 * int64)) Hashtbl.t;
  s_group_entries_read : ((string * string), int64) Hashtbl.t;
  s_consumers : ((string * string * string), (int64 * int64)) Hashtbl.t;
  s_key_access : (string, float) Hashtbl.t;
  s_key_freq : (string, int * float) Hashtbl.t;
}
let active_db = ref 0
let db_snapshots : db_snapshot option array = Array.make 16 None
let snapshot_current () = {
  s_tbl = Hashtbl.copy tbl; s_hashes = Hashtbl.copy hashes;
  s_lists = Hashtbl.copy lists; s_sets = Hashtbl.copy sets;
  s_zsets = Hashtbl.copy zsets; s_hlls = Hashtbl.copy hlls;
  s_streams = Hashtbl.copy streams;
  s_stream_meta = Hashtbl.copy stream_meta;
  s_expiry = Hashtbl.copy expiry; s_hexpiry = Hashtbl.copy hexpiry;
  s_groups = Hashtbl.copy groups; s_pel_meta = Hashtbl.copy pel_meta;
  s_group_last = Hashtbl.copy group_last;
  s_group_entries_read = Hashtbl.copy group_entries_read;
  s_consumers = Hashtbl.copy consumers;
  s_key_access = Hashtbl.copy key_access;
  s_key_freq = Hashtbl.copy key_freq;
}
let empty_snapshot () = {
  s_tbl = Hashtbl.create 16; s_hashes = Hashtbl.create 16;
  s_lists = Hashtbl.create 16; s_sets = Hashtbl.create 16;
  s_zsets = Hashtbl.create 16; s_hlls = Hashtbl.create 16;
  s_streams = Hashtbl.create 16; s_stream_meta = Hashtbl.create 16;
  s_expiry = Hashtbl.create 16; s_hexpiry = Hashtbl.create 16;
  s_groups = Hashtbl.create 16; s_pel_meta = Hashtbl.create 16;
  s_group_last = Hashtbl.create 16;
  s_group_entries_read = Hashtbl.create 16;
  s_consumers = Hashtbl.create 16; s_key_access = Hashtbl.create 16;
  s_key_freq = Hashtbl.create 16;
}
let clear_current () =
  Hashtbl.clear tbl; Hashtbl.clear hashes; Hashtbl.clear lists;
  Hashtbl.clear sets; Hashtbl.clear zsets; Hashtbl.clear hlls;
  Hashtbl.clear streams; Hashtbl.clear stream_meta;
  Hashtbl.clear expiry; Hashtbl.clear hexpiry; Hashtbl.clear groups;
  Hashtbl.clear pel_meta; Hashtbl.clear group_last;
  Hashtbl.clear group_entries_read; Hashtbl.clear consumers;
  Hashtbl.clear key_access; Hashtbl.clear key_freq
let restore_snapshot s =
  clear_current ();
  Hashtbl.iter (Hashtbl.replace tbl) s.s_tbl;
  Hashtbl.iter (Hashtbl.replace hashes) s.s_hashes;
  Hashtbl.iter (Hashtbl.replace lists) s.s_lists;
  Hashtbl.iter (Hashtbl.replace sets) s.s_sets;
  Hashtbl.iter (Hashtbl.replace zsets) s.s_zsets;
  Hashtbl.iter (Hashtbl.replace hlls) s.s_hlls;
  Hashtbl.iter (Hashtbl.replace streams) s.s_streams;
  Hashtbl.iter (Hashtbl.replace stream_meta) s.s_stream_meta;
  Hashtbl.iter (Hashtbl.replace expiry) s.s_expiry;
  Hashtbl.iter (Hashtbl.replace hexpiry) s.s_hexpiry;
  Hashtbl.iter (Hashtbl.replace groups) s.s_groups;
  Hashtbl.iter (Hashtbl.replace pel_meta) s.s_pel_meta;
  Hashtbl.iter (Hashtbl.replace group_last) s.s_group_last;
  Hashtbl.iter (Hashtbl.replace group_entries_read) s.s_group_entries_read;
  Hashtbl.iter (Hashtbl.replace consumers) s.s_consumers;
  Hashtbl.iter (Hashtbl.replace key_access) s.s_key_access;
  Hashtbl.iter (Hashtbl.replace key_freq) s.s_key_freq
let switch_db n =
  if n <> !active_db then begin
    db_snapshots.(!active_db) <- Some (snapshot_current ());
    active_db := n;
    match db_snapshots.(n) with
    | Some s -> restore_snapshot s
    | None -> clear_current ()
  end
let snapshot_exists s k =
  Hashtbl.mem s.s_tbl k || Hashtbl.mem s.s_hashes k
  || Hashtbl.mem s.s_lists k || Hashtbl.mem s.s_sets k
  || Hashtbl.mem s.s_zsets k || Hashtbl.mem s.s_hlls k
  || Hashtbl.mem s.s_streams k
let snapshot_purge s k =
  Hashtbl.remove s.s_tbl k; Hashtbl.remove s.s_hashes k;
  Hashtbl.remove s.s_lists k; Hashtbl.remove s.s_sets k;
  Hashtbl.remove s.s_zsets k; Hashtbl.remove s.s_hlls k;
  Hashtbl.remove s.s_streams k; Hashtbl.remove s.s_stream_meta k;
  Hashtbl.remove s.s_expiry k;
  Hashtbl.remove s.s_key_access k; Hashtbl.remove s.s_key_freq k;
  Hashtbl.filter_map_inplace
    (fun (kk, _) t -> if kk = k then None else Some t) s.s_hexpiry;
  Hashtbl.filter_map_inplace
    (fun (kk, _) v -> if kk = k then None else Some v) s.s_groups;
  Hashtbl.filter_map_inplace
    (fun (kk, _, _) v -> if kk = k then None else Some v) s.s_pel_meta;
  Hashtbl.filter_map_inplace
    (fun (kk, _) v -> if kk = k then None else Some v) s.s_group_last;
  Hashtbl.filter_map_inplace
    (fun (kk, _) v -> if kk = k then None else Some v)
    s.s_group_entries_read;
  Hashtbl.filter_map_inplace
    (fun (kk, _, _) v -> if kk = k then None else Some v) s.s_consumers
(* MOVE core: caller checked [k] exists in the active DB and
   [dest <> active_db].  Returns false (source untouched) when the
   destination DB already holds [k] (an expired destination entry
   counts as absent and is purged). *)
let move_key_to_db k dest =
  let s = match db_snapshots.(dest) with
    | Some s -> s
    | None -> let s = empty_snapshot () in
              db_snapshots.(dest) <- Some s; s in
  (match Hashtbl.find_opt s.s_expiry k with
   | Some t when t <= Unix.gettimeofday () -> snapshot_purge s k
   | _ -> ());
  if snapshot_exists s k then false
  else begin
    (match Hashtbl.find_opt tbl k with
     | Some v -> Hashtbl.replace s.s_tbl k v | None -> ());
    (match Hashtbl.find_opt hashes k with
     | Some h -> Hashtbl.replace s.s_hashes k (Hashtbl.copy h) | None -> ());
    (match Hashtbl.find_opt lists k with
     | Some r -> Hashtbl.replace s.s_lists k (ref !r) | None -> ());
    (match Hashtbl.find_opt sets k with
     | Some h -> Hashtbl.replace s.s_sets k (Hashtbl.copy h) | None -> ());
    (match Hashtbl.find_opt zsets k with
     | Some h -> Hashtbl.replace s.s_zsets k (Hashtbl.copy h) | None -> ());
    (match Hashtbl.find_opt hlls k with
     | Some h -> Hashtbl.replace s.s_hlls k (Hashtbl.copy h) | None -> ());
    (match Hashtbl.find_opt streams k with
     | Some r -> Hashtbl.replace s.s_streams k (ref !r) | None -> ());
    (match Hashtbl.find_opt stream_meta k with
     | Some m -> Hashtbl.replace s.s_stream_meta k (ref !m) | None -> ());
    (match Hashtbl.find_opt expiry k with
     | Some t -> Hashtbl.replace s.s_expiry k t | None -> ());
    (match Hashtbl.find_opt key_access k with
     | Some t -> Hashtbl.replace s.s_key_access k t | None -> ());
    (match Hashtbl.find_opt key_freq k with
     | Some f -> Hashtbl.replace s.s_key_freq k f | None -> ());
    Hashtbl.iter (fun (kk, f) t ->
      if kk = k then Hashtbl.replace s.s_hexpiry (kk, f) t) hexpiry;
    Hashtbl.iter (fun (kk, g) r ->
      if kk = k then Hashtbl.replace s.s_groups (kk, g) (ref !r)) groups;
    Hashtbl.iter (fun (kk, g, id) v ->
      if kk = k then Hashtbl.replace s.s_pel_meta (kk, g, id) v) pel_meta;
    Hashtbl.iter (fun (kk, g) v ->
      if kk = k then Hashtbl.replace s.s_group_last (kk, g) v) group_last;
    Hashtbl.iter (fun (kk, g) v ->
      if kk = k then Hashtbl.replace s.s_group_entries_read (kk, g) v)
      group_entries_read;
    Hashtbl.iter (fun (kk, g, c) v ->
      if kk = k then Hashtbl.replace s.s_consumers (kk, g, c) v) consumers;
    remove_all k;
    true
  end
(* CLIENT REPLY state for the global (exec) pseudo-connection; real
   connections carry their own flags in the conn record below. *)
let global_reply_off=ref false
let global_reply_skip_next=ref false
(* SCRIPT DEBUG mode for the global (exec) pseudo-connection; real
   connections carry their own in the conn record.  "YES" is Redis's
   asynchronous debugging: the script runs in a forked child, so its
   dataset changes are discarded when it ends.  "SYNC" debugging runs
   in the main process, so changes persist.  "NO" is normal execution. *)
let global_script_debug=ref "NO"
(* Some mode when args is a syntactically valid CLIENT REPLY command. *)
let client_reply_mode args =
  match List.map String.uppercase_ascii args with
  | ["CLIENT"; "REPLY"; ("ON" | "OFF" | "SKIP" as m)] -> Some m
  | _ -> None
let valid_lib_value v = v <> "" && not (String.exists (fun ch -> ch <= ' ' || ch = '\127') v)
let valid_client_name v = not (String.exists (fun ch -> ch <= ' ' || ch = '\127') v)
let server_start=Unix.gettimeofday()
(* Memory accounting for CLIENT INFO/LIST, from live connection state:
   argv-mem = bytes of the current/last command's arguments,
   multi-mem = argument bytes of commands queued in MULTI,
   omem = RESP-encoded bytes waiting in the output (pub/sub) queue,
   oll = number of queued output replies.  There is no static output
   buffer or pending input buffer at this layer, so obl/qbuf stay 0;
   rbs is the server's real 64KiB read buffer. *)
let argv_mem_of args = List.fold_left (fun a x -> a + String.length x) 0 args
let multi_mem_of queue = List.fold_left (fun a cmd -> a + argv_mem_of cmd) 0 queue
let omem_of queue = List.fold_left (fun a v -> a + String.length (Resp.encode v)) 0 queue
(* MEMORY STATS, derived from the same accounting as MEMORY USAGE /
   DOCTOR: dataset.bytes is the summed per-key usage, the hashtable
   overheads are the bucket arrays (smallest power-of-two capacity
   holding the entries, minimum 4, 8 bytes per bucket; the expires
   table only exists while some key carries a TTL, and db.0 is only
   reported for a non-empty db, as in Redis), clients.normal is the
   current command's argv bytes plus RESP bytes queued for clients,
   and overhead.total / total.allocated / keys.bytes-per-key /
   dataset.percentage / peak.percentage follow Redis's definitions.
   There is no replication backlog, replica, AOF buffer or Lua
   engine, so those lines are true 0s; startup.allocated is not
   separately accounted in this model (0).  No separate allocator
   is tracked, so allocator.* mirrors total.allocated and the
   fragmentation / RSS ratios are 1.00 with 0 excess bytes.  Peak
   is the shared monotonic peak (see MEMORY DOCTOR), raised to
   total.allocated when this call observes a new maximum. *)
let memory_stats () =
  let (dataset, keys, expires, _, _) = memory_dataset () in
  let buckets n =
    if n <= 0 then 0
    else
      let rec cap c = if c >= n then c else cap (c * 2) in
      cap 4 * 8 in
  let main_oh = buckets keys and expires_oh = buckets expires in
  let clients_normal =
    !global_argv_mem
    + Hashtbl.fold (fun _ c a -> a + omem_of c.pc_queue) pubsub_clients 0 in
  let overhead = main_oh + expires_oh + clients_normal in
  let total = dataset + overhead in
  if total > !memory_peak then memory_peak := total;
  let peak = !memory_peak in
  let pct num den =
    if den <= 0 then "0.00%"
    else Printf.sprintf "%.2f%%"
           (float_of_int num *. 100. /. float_of_int den) in
  let bulk name = Resp.Bulk (Some name) in
  let int name v = [bulk name; Resp.Int (Int64.of_int v)] in
  let str name v = [bulk name; Resp.Bulk (Some v)] in
  Resp.Array (Some (List.concat [
    int "peak.allocated" peak;
    int "total.allocated" total;
    int "startup.allocated" 0;
    int "replication.backlog" 0;
    int "clients.slaves" 0;
    int "clients.normal" clients_normal;
    int "aof.buffer" 0;
    int "lua.caches" 0;
    (if keys = 0 then []
     else [bulk "db.0";
           Resp.Array (Some (List.concat [
             int "overhead.hashtable.main" main_oh;
             int "overhead.hashtable.expires" expires_oh ]))]);
    int "overhead.total" overhead;
    int "keys.count" keys;
    int "keys.bytes-per-key" (if keys = 0 then 0 else dataset / keys);
    int "dataset.bytes" dataset;
    str "dataset.percentage" (pct dataset total);
    str "peak.percentage" (pct total peak);
    int "allocator.allocated" total;
    int "allocator.active" total;
    int "allocator.resident" total;
    str "allocator-fragmentation.ratio" "1.00";
    int "allocator-fragmentation.bytes" 0;
    str "allocator-rss.ratio" "1.00";
    int "allocator-rss.bytes" 0;
    str "rss-overhead.ratio" "1.00";
    int "rss-overhead.bytes" 0;
    str "fragmentation" "1.00";
    int "fragmentation.bytes" 0 ]))
(* MEMORY MALLOC-STATS: Redis dumps jemalloc's internal report as a
   bulk string.  There is no jemalloc here; the allocator is the
   OCaml GC, so report its real counters (Gc.stat, word counts
   converted to bytes) in the same spirit: heap size/chunks, live
   vs free vs fragmented space, largest free block, collection and
   compaction counts, allocation/promotion totals, stack size, plus
   the accounted dataset bytes shared with DOCTOR/STATS.  No RSS or
   jemalloc arena figures are fabricated. *)
let memory_malloc_stats () =
  let st = Gc.stat () in
  let ws = Sys.word_size / 8 in
  let bytes words = words * ws in
  let (dataset, keys, _, _, _) = memory_dataset () in
  Printf.sprintf
    "___ Begin allocator statistics ___\n\
     Allocator: OCaml GC (no jemalloc)\n\
     Word size: %d\n\
     Heap bytes: %d\n\
     Heap chunks: %d\n\
     Top heap bytes: %d\n\
     Live bytes: %d\n\
     Free bytes: %d\n\
     Free blocks: %d\n\
     Largest free block bytes: %d\n\
     Fragment bytes: %d\n\
     Minor collections: %d\n\
     Major collections: %d\n\
     Compactions: %d\n\
     Minor allocated bytes: %.0f\n\
     Promoted bytes: %.0f\n\
     Major allocated bytes: %.0f\n\
     Stack bytes: %d\n\
     Dataset keys: %d\n\
     Dataset accounted bytes: %d\n\
     ___ End allocator statistics ___\n"
    ws (bytes st.Gc.heap_words) st.Gc.heap_chunks
    (bytes st.Gc.top_heap_words) (bytes st.Gc.live_words)
    (bytes st.Gc.free_words) st.Gc.free_blocks
    (bytes st.Gc.largest_free) (bytes st.Gc.fragments)
    st.Gc.minor_collections st.Gc.major_collections st.Gc.compactions
    (st.Gc.minor_words *. float_of_int ws)
    (st.Gc.promoted_words *. float_of_int ws)
    (st.Gc.major_words *. float_of_int ws)
    (bytes st.Gc.stack_size) keys dataset
let client_info_string ~flags ~id ~addr ~laddr ~fd ~name ~age ~idle ~sub ~psub ~multi ~watch ~lib_name ~lib_ver ~db ~resp ~user ~redir ~cmd ~argv_mem ~multi_mem ~omem ~oll =
  Printf.sprintf
    "id=%d addr=%s laddr=%s fd=%d name=%s age=%d idle=%d flags=%s db=%d sub=%d psub=%d ssub=0 multi=%d qbuf=0 qbuf-free=0 argv-mem=%d multi-mem=%d rbs=65536 rbp=0 obl=0 oll=%d omem=%d tot-mem=%d events=r cmd=%s user=%s redir=%d resp=%d watch=%d client-id=%d lib-name=%s lib-ver=%s"
    id addr laddr fd (match name with Some n -> n | None -> "") age idle flags db sub psub multi argv_mem multi_mem oll omem (argv_mem + multi_mem + omem) cmd user redir resp watch id lib_name lib_ver
(* Set once the conn registry exists (below); CLIENT LIST in exec_main
   delegates here so the global path lists real connections too. *)
let client_list_hook : (string list -> Resp.value) ref =
  ref (fun _ -> Resp.Bulk (Some ""))
let client_kill_hook : (int option -> string list -> Resp.value) ref =
  ref (fun _ _ -> Resp.Error "ERR syntax error")
(* DEBUG CLOSECLIENT [id]: defined with the conn registry below. *)
let debug_closeclient_hook : (int option -> string list -> Resp.value) ref =
  ref (fun _ _ -> Resp.Error "ERR No such client")
(* Writes anywhere (global exec, exec_conn, EXEC) and lazy expiry
   notify through tracking_notify_hook (defined near [expiry] above). *)
(* Keys a command reads/writes, for tracking.  None = all keys (flush).
   Best-effort key extraction following each command's arity shape. *)
let command_keys args =
  let take n xs =
    let rec go n acc = function
      | [] -> List.rev acc
      | x :: r -> if n <= 0 then List.rev acc else go (n - 1) (x :: acc) r in
    go n [] xs in
  match args with
  | [] -> Some []
  | cmd :: rest ->
    (match String.uppercase_ascii cmd, rest with
     | ("FLUSHALL" | "FLUSHDB" | "SWAPDB"), _ -> None
     | ("PING" | "ECHO" | "CLIENT" | "HELLO" | "SELECT" | "AUTH" | "INFO"
       | "COMMAND" | "TIME" | "RANDOMKEY" | "DBSIZE" | "RESET" | "QUIT"
       | "MULTI" | "EXEC" | "DISCARD" | "UNWATCH" | "SUBSCRIBE"
       | "PSUBSCRIBE" | "UNSUBSCRIBE" | "PUNSUBSCRIBE" | "PUBLISH"
       | "PUBSUB" | "SLOWLOG" | "CONFIG" | "KEYS" | "SCAN" | "LASTSAVE"
       | "BGSAVE" | "SAVE" | "FUNCTION" | "SCRIPT" | "ACL"), _ -> Some []
     | ("MGET" | "DEL" | "UNLINK" | "EXISTS" | "TOUCH" | "WATCH"
       | "SINTER" | "SUNION" | "SDIFF" | "PFCOUNT" | "PFMERGE"
       | "SINTERSTORE" | "SUNIONSTORE" | "SDIFFSTORE"), ks -> Some ks
     | ("MSET" | "MSETNX"), ks ->
       let rec pairs acc = function
         | k :: _ :: r -> pairs (k :: acc) r | _ -> List.rev acc in
       Some (pairs [] ks)
     | ("RENAME" | "RENAMENX" | "COPY" | "LMOVE" | "BLMOVE" | "RPOPLPUSH"
       | "BRPOPLPUSH" | "SMOVE" | "GEOSEARCHSTORE"), k1 :: k2 :: _ ->
       Some [k1; k2]
     | ("OBJECT" | "MEMORY" | "XGROUP" | "XINFO"), _ :: k :: _ -> Some [k]
     | "BITOP", _ :: dest :: ks -> Some (dest :: ks)
     | ("ZINTERSTORE" | "ZUNIONSTORE" | "ZDIFFSTORE"), dest :: n :: ks ->
       Some (dest :: (match int_of_string_opt n with
                      | Some cnt -> take cnt ks | None -> []))
     | ("ZINTER" | "ZUNION" | "ZDIFF" | "LMPOP" | "ZMPOP"), n :: ks ->
       Some (match int_of_string_opt n with
             | Some cnt -> take cnt ks | None -> [])
     | ("BLMPOP" | "BZMPOP"), _timeout :: n :: ks ->
       Some (match int_of_string_opt n with
             | Some cnt -> take cnt ks | None -> [])
     | ("EVAL" | "EVALSHA" | "FCALL" | "FCALL_RO"), _ :: n :: ks ->
       Some (match int_of_string_opt n with
             | Some cnt -> take cnt ks | None -> [])
     | "SORT", k :: opts ->
       let rec find_store = function
         | [] -> [k]
         | x :: dest :: _ when String.uppercase_ascii x = "STORE" -> [k; dest]
         | _ :: r -> find_store r in
       Some (find_store opts)
     | _, k :: _ -> Some [k]
     | _, [] -> Some [])
let touch_command_keys args =
  match List.map String.uppercase_ascii args with
  | "OBJECT" :: _ -> () (* IDLETIME/FREQ must not reset what they report *)
  | _ -> (match command_keys args with
          | None -> Hashtbl.clear key_access; Hashtbl.clear key_freq (* flush *)
          | Some ks -> let now = Unix.gettimeofday () in
                       List.iter (fun k ->
                         if exists k then
                           (Hashtbl.replace key_access k now; lfu_touch k)
                         else
                           (Hashtbl.remove key_access k;
                            Hashtbl.remove key_freq k)) ks)
(* CLIENT PAUSE timeout [WRITE|ALL] / CLIENT UNPAUSE.
   Pausing holds other clients' commands until the deadline or an
   UNPAUSE; the issuing client (owner) is exempt so it can UNPAUSE.
   WRITE mode holds only write commands, reads still run.  The global
   exec path issues with owner=None and is exempt for PAUSE/UNPAUSE
   itself (admin path); its other commands wait like any client. *)
type pause_mode = Pause_all | Pause_write
let clients_paused : (float * pause_mode * int option) option ref = ref None
let pause_active () =
  match !clients_paused with
  | Some (until, mode, owner) ->
    if Unix.gettimeofday () < until then Some (until, mode, owner)
    else (clients_paused := None; None)
  | None -> None
let clients_paused_active () = pause_active () <> None
let is_write_command args =
  match List.map String.uppercase_ascii args with
  | [] -> false
  | cmd :: rest ->
    if cmd = "SORT" then List.mem "STORE" rest
    else if cmd = "BITFIELD" then
      List.mem "SET" rest || List.mem "INCRBY" rest
    else List.mem cmd
      [ "SET"; "SETNX"; "SETEX"; "PSETEX"; "MSET"; "MSETNX"; "GETSET";
        "GETDEL"; "GETEX"; "APPEND"; "SETRANGE"; "SETBIT"; "BITOP";
        "INCR"; "INCRBY"; "INCRBYFLOAT"; "DECR"; "DECRBY";
        "DEL"; "UNLINK"; "EXPIRE"; "PEXPIRE"; "EXPIREAT"; "PEXPIREAT";
        "PERSIST"; "RENAME"; "RENAMENX"; "COPY"; "RESTORE"; "MOVE";
        "FLUSHALL"; "FLUSHDB"; "SWAPDB";
        "HSET"; "HSETNX"; "HMSET"; "HDEL"; "HINCRBY"; "HINCRBYFLOAT";
        "HSETEX"; "HGETDEL"; "HGETEX"; "HEXPIRE"; "HPEXPIRE"; "HPERSIST";
        "LPUSH"; "LPUSHX"; "RPUSH"; "RPUSHX"; "LPOP"; "RPOP"; "LMPOP";
        "BLPOP"; "BRPOP"; "BLMPOP"; "LSET"; "LINSERT"; "LREM"; "LTRIM";
        "LMOVE"; "BLMOVE"; "RPOPLPUSH"; "BRPOPLPUSH";
        "SADD"; "SREM"; "SPOP"; "SMOVE"; "SINTERSTORE"; "SUNIONSTORE";
        "SDIFFSTORE";
        "ZADD"; "ZREM"; "ZREMRANGEBYRANK"; "ZREMRANGEBYSCORE"; "ZINCRBY"; "ZPOPMIN"; "ZPOPMAX"; "ZMPOP";
        "BZMPOP"; "ZINTERSTORE"; "ZUNIONSTORE"; "ZDIFFSTORE";
        "ZRANGESTORE";
        "GEOADD"; "PFADD"; "PFMERGE";
        "XADD"; "XDEL"; "XTRIM"; "XSETID"; "XGROUP"; "XREADGROUP";
        "XACK"; "XCLAIM"; "XAUTOCLAIM";
        "EVAL"; "EVALSHA"; "FCALL"; "FUNCTION"; "BGSAVE"; "SAVE" ]
(* CLIENT UNBLOCK <id> [TIMEOUT|ERROR]: releases one client currently
   blocked (held by CLIENT PAUSE, either waiting in exec_conn or with
   its command buffered by the server).  TIMEOUT (default) lets the
   held command run; ERROR discards it with an UNBLOCKED error.
   Returns 1 if a blocked client was released, 0 if the id is not
   blocked (unknown or idle).  The release is one-shot: later commands
   are held again while the pause lasts. *)
let blocked_ids : (int, unit) Hashtbl.t = Hashtbl.create 16
let unblocked_ids : (int, [ `Timeout | `Error ]) Hashtbl.t = Hashtbl.create 16
let command_held ~self_id ~queued args =
  match List.map String.uppercase_ascii args with
  | "CLIENT" :: ("UNBLOCK" | "UNPAUSE") :: _ -> false
  | _ ->
  if (match self_id with
      | Some id -> Hashtbl.mem unblocked_ids id
      | None -> false)
  then false
  else match pause_active () with
  | None -> false
  | Some (_, mode, owner) ->
    if owner = self_id then false
    else (match mode with
      | Pause_all -> true
      | Pause_write ->
        (match List.map String.uppercase_ascii args with
         | "EXEC" :: _ -> List.exists is_write_command queued
         | _ -> is_write_command args))
let wait_if_paused ~self_id ~queued args =
  (match self_id with
   | Some id when command_held ~self_id ~queued args ->
     Hashtbl.replace blocked_ids id ()
   | _ -> ());
  while command_held ~self_id ~queued args do Unix.sleepf 0.002 done;
  match self_id with
  | Some id ->
    Hashtbl.remove blocked_ids id;
    (match Hashtbl.find_opt unblocked_ids id with
     | Some mode -> Hashtbl.remove unblocked_ids id; Some mode
     | None -> None)
  | None -> None
let client_unblock args =
  let release id mode =
    if Hashtbl.mem blocked_ids id then begin
      Hashtbl.remove blocked_ids id;
      Hashtbl.replace unblocked_ids id mode;
      Resp.Int 1L
    end else Resp.Int 0L in
  match args with
  | [ id ] ->
    (match int_of_string_opt id with
     | Some i -> release i `Timeout
     | None -> Resp.Error "ERR value is not an integer or out of range")
  | [ id; mode ] ->
    (match int_of_string_opt id, String.uppercase_ascii mode with
     | Some i, "TIMEOUT" -> release i `Timeout
     | Some i, "ERROR" -> release i `Error
     | None, _ -> Resp.Error "ERR value is not an integer or out of range"
     | Some _, _ -> Resp.Error "ERR syntax error")
  | _ -> Resp.Error "ERR syntax error"
let client_pause owner args =
  let set t mode =
    match int_of_string_opt t with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some n when n < 0 -> Resp.Error "ERR timeout is negative"
    | Some n ->
      clients_paused :=
        Some (Unix.gettimeofday () +. float_of_int n /. 1000., mode, owner);
      Resp.Simple "OK" in
  match args with
  | [ t ] -> set t Pause_all
  | [ t; m ] ->
    (match String.uppercase_ascii m with
     | "ALL" -> set t Pause_all
     | "WRITE" -> set t Pause_write
     | _ -> Resp.Error "ERR syntax error")
  | _ -> Resp.Error "ERR syntax error"
let client_unpause args =
  match args with
  | [] -> clients_paused := None; Resp.Simple "OK"
  | _ -> Resp.Error "ERR syntax error"
(* ACL CAT: Redis ACL categories for the command set this
   implementation actually executes.  Category names and membership
   follow Redis (e.g. GET is @read/@string/@fast, SET is
   @write/@string, FLUSHALL is @keyspace/@write/@slow/@dangerous);
   commands with subcommands are listed as "cmd|sub" as in Redis.
   Commands this server does not implement are not listed; the
   FUNCTION library-registry subcommands and FCALL/FCALL_RO are
   @scripting members; EVAL is not implemented and not listed.
   Member lists are returned sorted. *)
let acl_categories : (string * string list) list =
  let sort = List.sort String.compare in
  List.map (fun (c, ms) -> (c, sort ms))
  [ ("keyspace",
     ["copy"; "del"; "dump"; "exists"; "expire"; "expireat"; "expiretime";
      "flushall"; "flushdb"; "keys"; "memory|usage"; "object|encoding";
      "object|freq"; "object|help"; "object|idletime"; "object|refcount";
      "move"; "persist"; "pexpire"; "pexpireat"; "pexpiretime"; "pttl";
      "randomkey"; "rename"; "renamenx"; "restore"; "scan"; "sort"; "sort_ro";
      "touch"; "ttl"; "type"; "unlink"]);
    ("read",
     ["bitcount"; "bitfield_ro"; "bitpos"; "dbsize"; "dump"; "exists";
      "fcall_ro";
      "geodist"; "geohash"; "geopos"; "geosearch"; "get"; "getbit"; "getrange";
      "hexists"; "hexpiretime"; "hget"; "hgetall"; "hkeys"; "hlen";
      "hmget"; "hpttl"; "hrandfield"; "hscan"; "httl"; "hvals"; "keys";
      "lcs"; "lindex"; "llen"; "lpos"; "lrange"; "memory|usage"; "mget";
      "object|encoding"; "object|freq"; "object|idletime";
      "object|refcount"; "pfcount"; "pttl"; "randomkey"; "scan"; "scard";
      "sdiff"; "sinter"; "sintercard"; "sismember"; "smembers";
      "smismember"; "sort"; "sort_ro"; "srandmember"; "sscan"; "strlen"; "sunion";
      "ttl"; "type"; "xinfo"; "xlen"; "xpending"; "xrange"; "xread";
      "xrevrange"; "zcard"; "zcount"; "zdiff"; "zinter"; "zintercard";
      "zlexcount"; "zmscore"; "zrandmember"; "zrange"; "zscan"; "zscore"]);
    ("write",
     ["append"; "bitfield"; "bitop"; "copy"; "del"; "expire"; "expireat";
      "flushall"; "flushdb"; "geoadd"; "geosearchstore"; "getdel";
      "getex"; "getset"; "hdel"; "hexpire"; "hgetdel"; "hgetex";
      "hincrby"; "hincrbyfloat"; "hpersist"; "hset"; "hsetex"; "hsetnx";
      "incr"; "incrby"; "incrbyfloat"; "decr"; "decrby"; "linsert";
      "lmove"; "lmpop"; "lpop"; "lpush"; "lpushx"; "lrem"; "lset";
      "ltrim"; "move"; "mset"; "msetnx"; "persist"; "pexpire"; "pexpireat";
      "pfadd"; "pfmerge"; "psetex"; "rename"; "renamenx"; "restore";
      "rpop"; "rpoplpush"; "rpush"; "rpushx"; "sadd"; "sdiffstore";
      "set"; "setbit"; "setex"; "setnx"; "setrange"; "sinterstore";
      "smove"; "spop"; "srem"; "sunionstore"; "unlink"; "xack"; "xadd";
      "xautoclaim"; "xclaim"; "xdel"; "xgroup"; "xreadgroup"; "xsetid";
      "xtrim"; "zadd"; "zincrby"; "zinterstore"; "zmpop"; "zpopmax"; "bzmpop";
      "zpopmin"; "zrangestore"; "zrem"; "zunionstore"; "brpoplpush"]);
    ("set",
     ["sadd"; "scard"; "sdiff"; "sdiffstore"; "sinter"; "sintercard";
      "sinterstore"; "sismember"; "smembers"; "smismember"; "smove";
      "spop"; "srandmember"; "srem"; "sscan"; "sunion"; "sunionstore"]);
    ("sortedset",
     ["bzmpop"; "zadd"; "zcard"; "zcount"; "zdiff"; "zdiffstore"; "zincrby";
      "zinter"; "zintercard"; "zinterstore"; "zlexcount"; "zmpop";
      "zmscore"; "zpopmax"; "zpopmin"; "zrandmember"; "zrange";
      "zrangestore"; "zrem"; "zrevrange"; "zscan"; "zscore"; "zunion";
      "zunionstore"]);
    ("list",
     ["brpoplpush"; "lindex"; "linsert"; "llen"; "lmove"; "lmpop";
      "lpop"; "lpos"; "lpush"; "lpushx"; "lrange"; "lrem"; "lset";
      "ltrim"; "rpop"; "rpoplpush"; "rpush"; "rpushx"]);
    ("hash",
     ["hdel"; "hexists"; "hexpire"; "hexpiretime"; "hget"; "hgetall";
      "hgetdel"; "hgetex"; "hincrby"; "hincrbyfloat"; "hkeys"; "hlen";
      "hmget"; "hpersist"; "hpttl"; "hrandfield"; "hscan"; "hset";
      "hsetex"; "hsetnx"; "httl"; "hvals"]);
    ("string",
     ["append"; "decr"; "decrby"; "get"; "getdel"; "getex"; "getrange";
      "getset"; "incr"; "incrby"; "incrbyfloat"; "lcs"; "mget"; "mset";
      "msetnx"; "psetex"; "set"; "setex"; "setnx"; "setrange"; "strlen"]);
    ("bitmap",
     ["bitcount"; "bitfield"; "bitfield_ro"; "bitop"; "bitpos";
      "getbit"; "setbit"]);
    ("hyperloglog", ["pfadd"; "pfcount"; "pfmerge"]);
    ("geo",
     ["geoadd"; "geodist"; "geohash"; "geopos"; "geosearch"; "geosearchstore"]);
    ("stream",
     ["xack"; "xadd"; "xautoclaim"; "xclaim"; "xdel"; "xgroup";
      "xinfo"; "xlen"; "xpending"; "xrange"; "xread"; "xreadgroup";
      "xrevrange"; "xsetid"; "xtrim"]);
    ("pubsub",
     ["psubscribe"; "publish"; "pubsub|channels"; "pubsub|help";
      "pubsub|numpat"; "pubsub|numsub"; "punsubscribe"; "subscribe";
      "unsubscribe"]);
    ("admin",
     ["acl|cat"; "acl|genpass"; "acl|getuser"; "acl|help"; "acl|list"; "acl|log"; "acl|users"; "bgsave"; "client|kill"; "client|list"; "client|pause";
      "client|unblock"; "client|unpause"; "command"; "config|get";
      "config|help"; "config|set"; "dbsize"; "info"; "lastsave";
      "memory|doctor"; "memory|help"; "memory|malloc-stats";
      "memory|purge"; "memory|stats"; "slowlog|get"; "slowlog|help";
      "slowlog|len"; "slowlog|reset"; "time"]);
    ("fast",
     ["acl|whoami"; "auth"; "client|getname"; "client|id"; "client|setname"; "echo";
      "exists"; "get"; "getbit"; "hello"; "hexists"; "hget"; "hlen";
      "incr"; "incrby"; "llen"; "move"; "ping"; "pttl"; "quit"; "reset";
      "scard"; "select"; "setbit"; "sismember"; "strlen"; "ttl";
      "type"; "zcard"; "zscore"]);
    ("slow",
     ["acl|cat"; "acl|genpass"; "acl|getuser"; "acl|help"; "acl|list"; "acl|log"; "acl|users"; "bgsave"; "bitcount"; "bitop"; "client|kill";
      "client|list"; "command"; "config|get"; "config|set"; "flushall";
      "flushdb"; "geohash"; "geosearch"; "hgetall"; "hkeys"; "hscan"; "hvals";
      "function|delete"; "function|dump"; "function|flush"; "function|help";
      "fcall"; "fcall_ro"; "function|kill"; "function|list";
      "function|load"; "function|restore"; "function|stats"; "info"; "keys"; "lrange";
      "memory|doctor"; "memory|malloc-stats";
      "memory|purge"; "memory|stats"; "memory|usage"; "mget"; "mset";
      "pubsub|channels"; "scan"; "script|help"; "script|kill"; "sdiff"; "sinter"; "smembers";
      "sort"; "sort_ro"; "sscan"; "sunion"; "xinfo"; "xrange"; "xread"; "xrevrange";
      "zrange"; "zscan"; "zunion"; "bzmpop"]);
    ("blocking", ["brpoplpush"; "bzmpop"; "xread"; "xreadgroup"]);
    ("dangerous",
     ["acl|cat"; "acl|genpass"; "acl|getuser"; "acl|help"; "acl|list"; "acl|log"; "acl|users"; "bgsave"; "client|kill"; "config|get"; "config|set";
      "flushall"; "flushdb"; "function|delete"; "function|dump";
      "function|flush"; "function|kill"; "function|load";
      "function|restore"; "keys"; "script|kill"; "slowlog|reset"; "sort"]);
    ("connection",
     ["auth"; "client|getname"; "client|help"; "client|id";
      "client|info"; "client|kill"; "client|list"; "client|pause";
      "client|reply"; "client|setinfo"; "client|setname";
      "client|tracking"; "client|unblock"; "client|unpause"; "echo";
      "hello"; "ping"; "quit"; "reset"; "select"]);
    ("transaction", ["discard"; "exec"; "multi"; "unwatch"; "watch"]);
    ("scripting",
     ["fcall"; "fcall_ro"; "function|delete"; "function|dump";
      "function|flush"; "function|help"; "function|kill";
      "function|list"; "function|load"; "function|restore";
      "function|stats"; "script|help"; "script|kill"]) ]
let acl_cat args =
  let bulk_list xs =
    Resp.Array (Some (List.map (fun x -> Resp.Bulk (Some x)) xs)) in
  match args with
  | [] -> bulk_list (List.map fst acl_categories)
  | [cat] ->
    (match List.assoc_opt (String.lowercase_ascii cat) acl_categories with
     | Some members -> bulk_list members
     | None ->
       Resp.Error (Printf.sprintf
         "ERR Unknown category '%s'. Try ACL CAT without arguments to list all the available categories"
         cat))
  | _ -> Resp.Error "ERR syntax error"
(* ACL user registry.  ACL LIST renders each registered user from
   these fields in Redis rule syntax, e.g.
   "user default on nopass ~* &* +@all".  Passwords are stored as
   SHA-256 hex hashes (rendered "#<hash>"); an empty password list
   renders "nopass".  Key patterns render "~<pat>", channel patterns
   "&<pat>", command rules verbatim ("+@all", "-@all", "+get", ...),
   and selectors verbatim after the root rules.  AUTH does not create
   users (as in Redis), so only registered users appear.  The default
   user is the only one until ACL SETUSER lands, which will mutate
   this same registry. *)
type acl_user = {
  au_name : string;
  mutable au_enabled : bool;
  mutable au_password_hashes : string list;
  mutable au_key_patterns : string list;
  mutable au_channel_patterns : string list;
  mutable au_command_rules : string list;
  mutable au_selectors : string list;
}
let acl_users : (string, acl_user) Hashtbl.t = Hashtbl.create 8
let () =
  Hashtbl.replace acl_users "default"
    { au_name = "default"; au_enabled = true; au_password_hashes = [];
      au_key_patterns = ["*"]; au_channel_patterns = ["*"];
      au_command_rules = ["+@all"]; au_selectors = [] }
let acl_user_rule u =
  let parts =
    [ "user"; u.au_name; (if u.au_enabled then "on" else "off") ]
    @ (match u.au_password_hashes with
       | [] -> ["nopass"]
       | hs -> List.map (fun h -> "#" ^ h) hs)
    @ List.map (fun pat -> "~" ^ pat) u.au_key_patterns
    @ List.map (fun pat -> "&" ^ pat) u.au_channel_patterns
    @ u.au_command_rules
    @ u.au_selectors in
  String.concat " " parts
let acl_sorted_users () =
  (* default first (as in Redis), remaining users sorted by name *)
  let users = Hashtbl.fold (fun _ u acc -> u :: acc) acl_users [] in
  List.sort (fun a b ->
    match a.au_name = "default", b.au_name = "default" with
    | true, false -> -1
    | false, true -> 1
    | _ -> String.compare a.au_name b.au_name) users
let acl_list () =
  Resp.Array (Some (List.map (fun u -> Resp.Bulk (Some (acl_user_rule u)))
                      (acl_sorted_users ())))
let acl_describe_user u =
  (* One flat field/value array describing a registered user, every
     field rendered from the registry (flags derived from the actual
     patterns/rules, not hardcoded).  Shared by ACL USERS (all users)
     and ACL GETUSER (one user). *)
  let bulk s = Resp.Bulk (Some s) in
  let flags =
    [ if u.au_enabled then "on" else "off" ]
    @ (if u.au_channel_patterns = ["*"] then ["allchannels"] else [])
    @ (if List.mem "+@all" u.au_command_rules then ["allcommands"] else [])
    @ (if u.au_key_patterns = ["*"] then ["allkeys"] else []) in
  Resp.Array (Some [
    bulk "flags"; Resp.Array (Some (List.map bulk flags));
    bulk "passwords"; Resp.Array (Some (List.map bulk u.au_password_hashes));
    bulk "commands"; bulk (String.concat " " u.au_command_rules);
    bulk "keys";
    bulk (String.concat " " (List.map (fun p -> "~" ^ p) u.au_key_patterns));
    bulk "channels";
    bulk (String.concat " " (List.map (fun p -> "&" ^ p) u.au_channel_patterns));
    bulk "selectors"; Resp.Array (Some (List.map bulk u.au_selectors)) ])
let acl_users_resp () =
  Resp.Array (Some (List.map acl_describe_user (acl_sorted_users ())))
let acl_getuser name =
  (* ACL GETUSER username: the same description ACL USERS gives for
     that user, or a null array when no such user is registered
     (username lookup is case-sensitive, as in Redis). *)
  match Hashtbl.find_opt acl_users name with
  | Some u -> acl_describe_user u
  | None -> Resp.Array None
(* SHA-256 (FIPS 180-4), for ACL password hashes: Redis stores only
   the hex digest of a >password rule, rendered "#<digest>". *)
let sha256_hex s =
  let k = [|
    0x428a2f98l;0x71374491l;0xb5c0fbcfl;0xe9b5dba5l;0x3956c25bl;0x59f111f1l;
    0x923f82a4l;0xab1c5ed5l;0xd807aa98l;0x12835b01l;0x243185bel;0x550c7dc3l;
    0x72be5d74l;0x80deb1fel;0x9bdc06a7l;0xc19bf174l;0xe49b69c1l;0xefbe4786l;
    0x0fc19dc6l;0x240ca1ccl;0x2de92c6fl;0x4a7484aal;0x5cb0a9dcl;0x76f988dal;
    0x983e5152l;0xa831c66dl;0xb00327c8l;0xbf597fc7l;0xc6e00bf3l;0xd5a79147l;
    0x06ca6351l;0x14292967l;0x27b70a85l;0x2e1b2138l;0x4d2c6dfcl;0x53380d13l;
    0x650a7354l;0x766a0abbl;0x81c2c92el;0x92722c85l;0xa2bfe8a1l;0xa81a664bl;
    0xc24b8b70l;0xc76c51a3l;0xd192e819l;0xd6990624l;0xf40e3585l;0x106aa070l;
    0x19a4c116l;0x1e376c08l;0x2748774cl;0x34b0bcb5l;0x391c0cb3l;0x4ed8aa4al;
    0x5b9cca4fl;0x682e6ff3l;0x748f82eel;0x78a5636fl;0x84c87814l;0x8cc70208l;
    0x90befffal;0xa4506cebl;0xbef9a3f7l;0xc67178f2l |] in
  let h = [| 0x6a09e667l;0xbb67ae85l;0x3c6ef372l;0xa54ff53al;
             0x510e527fl;0x9b05688cl;0x1f83d9abl;0x5be0cd19l |] in
  let ( +: ) = Int32.add and ( ^: ) = Int32.logxor
  and ( &: ) = Int32.logand in
  let rotr x n =
    Int32.logor (Int32.shift_right_logical x n) (Int32.shift_left x (32 - n)) in
  let len = String.length s in
  let padded_len = ((len + 9 + 63) / 64) * 64 in
  let msg = Bytes.make padded_len '\x00' in
  Bytes.blit_string s 0 msg 0 len;
  Bytes.set msg len '\x80';
  let bits = Int64.mul (Int64.of_int len) 8L in
  for i = 0 to 7 do
    Bytes.set msg (padded_len - 1 - i)
      (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical bits (8 * i)) 0xffL)))
  done;
  let w = Array.make 64 0l in
  for block = 0 to padded_len / 64 - 1 do
    for i = 0 to 15 do
      let o = block * 64 + i * 4 in
      w.(i) <- Int32.logor
        (Int32.shift_left (Int32.of_int (Char.code (Bytes.get msg o))) 24)
        (Int32.logor
          (Int32.shift_left (Int32.of_int (Char.code (Bytes.get msg (o + 1)))) 16)
          (Int32.logor
            (Int32.shift_left (Int32.of_int (Char.code (Bytes.get msg (o + 2)))) 8)
            (Int32.of_int (Char.code (Bytes.get msg (o + 3))))))
    done;
    for i = 16 to 63 do
      let s0 = rotr w.(i - 15) 7 ^: rotr w.(i - 15) 18
               ^: Int32.shift_right_logical w.(i - 15) 3 in
      let s1 = rotr w.(i - 2) 17 ^: rotr w.(i - 2) 19
               ^: Int32.shift_right_logical w.(i - 2) 10 in
      w.(i) <- w.(i - 16) +: s0 +: w.(i - 7) +: s1
    done;
    let a = ref h.(0) and b = ref h.(1) and c = ref h.(2) and d = ref h.(3)
    and e = ref h.(4) and f = ref h.(5) and g = ref h.(6) and hh = ref h.(7) in
    for i = 0 to 63 do
      let s1 = rotr !e 6 ^: rotr !e 11 ^: rotr !e 25 in
      let ch = (!e &: !f) ^: (Int32.lognot !e &: !g) in
      let t1 = !hh +: s1 +: ch +: k.(i) +: w.(i) in
      let s0 = rotr !a 2 ^: rotr !a 13 ^: rotr !a 22 in
      let maj = (!a &: !b) ^: (!a &: !c) ^: (!b &: !c) in
      let t2 = s0 +: maj in
      hh := !g; g := !f; f := !e; e := !d +: t1;
      d := !c; c := !b; b := !a; a := t1 +: t2
    done;
    h.(0) <- h.(0) +: !a; h.(1) <- h.(1) +: !b;
    h.(2) <- h.(2) +: !c; h.(3) <- h.(3) +: !d;
    h.(4) <- h.(4) +: !e; h.(5) <- h.(5) +: !f;
    h.(6) <- h.(6) +: !g; h.(7) <- h.(7) +: !hh
  done;
  String.concat "" (Array.to_list (Array.map (Printf.sprintf "%08lx") h))
(* ACL SETUSER username [rule ...]: creates the user (off, -@all) if
   absent, then applies rules in order to the registry ACL LIST/USERS
   render.  All rules are validated first, so a bad modifier errors
   without creating or half-mutating the user, as in Redis. *)
let acl_setuser name rules =
  let is_hex64 s =
    String.length s = 64 &&
    String.for_all (fun c -> (c >= '0' && c <= '9')
                             || (c >= 'a' && c <= 'f')
                             || (c >= 'A' && c <= 'F')) s in
  let valid_rule r =
    match String.lowercase_ascii r with
    | "on" | "off" | "reset" | "resetpass" | "nopass" | "allkeys"
    | "resetkeys" | "allchannels" | "resetchannels" | "allcommands"
    | "nocommands" | "clearselectors" -> true
    | _ when String.length r > 1 ->
      (match r.[0] with
       | '~' | '&' | '>' | '<' -> true
       | '#' | '!' -> is_hex64 (String.sub r 1 (String.length r - 1))
       | '+' | '-' ->
         let cmd = String.sub r 1 (String.length r - 1) in
         if String.length cmd > 1 && cmd.[0] = '@' then
           List.mem_assoc (String.lowercase_ascii
                             (String.sub cmd 1 (String.length cmd - 1)))
             acl_categories
         else cmd <> "" && cmd.[0] <> '@'
       | '(' -> r.[String.length r - 1] = ')'
       | _ -> false)
    | _ -> false in
  match List.find_opt (fun r -> not (valid_rule r)) rules with
  | Some r ->
    Resp.Error (Printf.sprintf
      "ERR Error in ACL SETUSER modifier '%s': Syntax error" r)
  | None ->
    let u = match Hashtbl.find_opt acl_users name with
      | Some u -> u
      | None ->
        let u = { au_name = name; au_enabled = false;
                  au_password_hashes = []; au_key_patterns = [];
                  au_channel_patterns = []; au_command_rules = ["-@all"];
                  au_selectors = [] } in
        Hashtbl.replace acl_users name u; u in
    let add_unique xs x = if List.mem x xs then xs else xs @ [x] in
    List.iter (fun r ->
      match String.lowercase_ascii r with
      | "on" -> u.au_enabled <- true
      | "off" -> u.au_enabled <- false
      | "reset" ->
        u.au_enabled <- false; u.au_password_hashes <- [];
        u.au_key_patterns <- []; u.au_channel_patterns <- [];
        u.au_command_rules <- ["-@all"]; u.au_selectors <- []
      | "resetpass" | "nopass" -> u.au_password_hashes <- []
      | "allkeys" -> u.au_key_patterns <- ["*"]
      | "resetkeys" -> u.au_key_patterns <- []
      | "allchannels" -> u.au_channel_patterns <- ["*"]
      | "resetchannels" -> u.au_channel_patterns <- []
      | "allcommands" -> u.au_command_rules <- ["+@all"]
      | "nocommands" -> u.au_command_rules <- ["-@all"]
      | "clearselectors" -> u.au_selectors <- []
      | _ ->
        let rest = String.sub r 1 (String.length r - 1) in
        (match r.[0] with
         | '~' -> u.au_key_patterns <- add_unique u.au_key_patterns rest
         | '&' -> u.au_channel_patterns <- add_unique u.au_channel_patterns rest
         | '>' -> u.au_password_hashes <-
             add_unique u.au_password_hashes (sha256_hex rest)
         | '<' -> u.au_password_hashes <-
             List.filter (fun h -> h <> sha256_hex rest) u.au_password_hashes
         | '#' -> u.au_password_hashes <-
             add_unique u.au_password_hashes (String.lowercase_ascii rest)
         | '!' -> u.au_password_hashes <-
             List.filter (fun h -> h <> String.lowercase_ascii rest)
               u.au_password_hashes
         | '+' | '-' -> u.au_command_rules <-
             add_unique u.au_command_rules
               (String.make 1 r.[0] ^ String.lowercase_ascii rest)
         | '(' -> u.au_selectors <- add_unique u.au_selectors r
         | _ -> ())) rules;
    Resp.Simple "OK"
(* ACL LOG: security-event log, newest first, capped at Redis's
   default acllog-max-len of 128 entries.  Identical events
   (reason/context/object/username) aggregate into one entry whose
   count increments and whose timestamp/client-info refresh, as in
   Redis.  The event source wired up here is a failed AUTH against a
   registered user that has password hashes: that now replies
   WRONGPASS (Redis's exact message) and logs reason=auth,
   object=AUTH.  AUTH for unregistered or nopass users keeps this
   implementation's existing accept behaviour, so no event is
   logged for those. *)
type acl_log_entry = {
  mutable ale_count : int;
  ale_reason : string;
  ale_context : string;
  ale_object : string;
  ale_username : string;
  mutable ale_ts : float;
  mutable ale_client_info : string;
}
let acl_log_entries : acl_log_entry list ref = ref []
let acl_log_record ~reason ~context ~object_ ~username ~client_info =
  let now = Unix.gettimeofday () in
  let same e =
    e.ale_reason = reason && e.ale_context = context
    && e.ale_object = object_ && e.ale_username = username in
  match List.find_opt same !acl_log_entries with
  | Some e ->
    e.ale_count <- e.ale_count + 1;
    e.ale_ts <- now;
    e.ale_client_info <- client_info;
    acl_log_entries := e :: List.filter (fun x -> x != e) !acl_log_entries
  | None ->
    let e = { ale_count = 1; ale_reason = reason; ale_context = context;
              ale_object = object_; ale_username = username;
              ale_ts = now; ale_client_info = client_info } in
    let entries = e :: !acl_log_entries in
    acl_log_entries :=
      (let rec take n = function
         | [] -> [] | x :: r -> if n <= 0 then [] else x :: take (n - 1) r in
       take 128 entries)
let acl_auth_ok ~username ~password ~client_info =
  match Hashtbl.find_opt acl_users username with
  | Some u when u.au_password_hashes <> []
                && not (List.mem (sha256_hex password)
                          u.au_password_hashes) ->
    acl_log_record ~reason:"auth" ~context:"toplevel" ~object_:"AUTH"
      ~username ~client_info;
    false
  | _ -> true
(* ACL GENPASS [bits]: pseudorandom hex password, [bits] default
   256, so the reply is bits/4 lowercase hex chars.  Entropy comes
   from /dev/urandom; Random is only a fallback if that is absent. *)
let acl_genpass args =
  let gen bits =
    let nchars = bits / 4 in
    let nbytes = (nchars + 1) / 2 in
    let buf = Bytes.create nbytes in
    (try
       let ic = open_in_bin "/dev/urandom" in
       (try really_input ic buf 0 nbytes with _ -> ());
       close_in ic
     with _ ->
       for i = 0 to nbytes - 1 do
         Bytes.set buf i (Char.chr (Random.int 256))
       done);
    let hex = "0123456789abcdef" in
    Resp.Bulk (Some (String.init nchars (fun i ->
      let b = Char.code (Bytes.get buf (i / 2)) in
      hex.[if i mod 2 = 0 then b lsr 4 else b land 15]))) in
  match args with
  | [] -> gen 256
  | [b] ->
    (match int_of_string_opt b with
     | None -> Resp.Error "ERR value is not an integer or out of range"
     | Some bits when bits <= 0 || bits > 4096 ->
       Resp.Error "ERR ACL GENPASS argument must be the number of bits for the output password, a positive number up to 4096"
     | Some bits -> gen bits)
  | _ -> Resp.Error "ERR syntax error"
let acl_log args =
  let bulk s = Resp.Bulk (Some s) in
  let render count =
    let now = Unix.gettimeofday () in
    let rec take n = function
      | [] -> [] | x :: r -> if n <= 0 then [] else x :: take (n - 1) r in
    Resp.Array (Some (List.map (fun e ->
      Resp.Array (Some [
        bulk "count"; Resp.Int (Int64.of_int e.ale_count);
        bulk "reason"; bulk e.ale_reason;
        bulk "context"; bulk e.ale_context;
        bulk "object"; bulk e.ale_object;
        bulk "username"; bulk e.ale_username;
        bulk "age-seconds";
        bulk (Printf.sprintf "%.3f" (max 0. (now -. e.ale_ts)));
        bulk "client-info"; bulk e.ale_client_info ]))
      (take count !acl_log_entries))) in
  match args with
  | [] -> render 10
  | [a] when String.lowercase_ascii a = "reset" ->
    acl_log_entries := []; Resp.Simple "OK"
  | [a] ->
    (match int_of_string_opt a with
     | Some n when n >= 0 -> render n
     | _ -> Resp.Error "ERR syntax error")
  | _ -> Resp.Error "ERR syntax error"
(* FUNCTION: real library registry.  FUNCTION LOAD parses the
   "#!lua name=<lib>" metadata line and the redis.register_function
   calls in the payload (both the positional form and the
   {function_name=..., flags={...}} table form), and stores the
   library code verbatim.  LIST/DELETE/FLUSH/STATS render from the
   registry; DUMP serializes every library's code into one payload
   that RESTORE parses back (FLUSH/APPEND/REPLACE modes).  FCALL
   executes the registered callbacks with the Lua interpreter
   below; KILL terminates the running function (NOTBUSY when none
   is running, UNKILLABLE once it has written). *)
type fn_library = {
  fl_name : string;
  fl_engine : string;
  fl_code : string;
  fl_functions : (string * string list * string option) list;
}
let fn_libraries : (string, fn_library) Hashtbl.t = Hashtbl.create 8
(* The function currently executing (FCALL/FCALL_RO), if any.
   FUNCTION KILL and FUNCTION STATS read this; the Lua step tick
   raises Lua_killed once a kill has been requested, so execution
   stops at the next statement/loop iteration even inside pcall
   (which only catches Lua_error).  rs_writes records whether the
   running function has issued a write command: Redis refuses to
   kill such a function (UNKILLABLE).  Nested FCALLs save/restore
   the enclosing record; a kill of the inner function also marks
   the enclosing one, so redis.pcall cannot resurrect execution. *)
type running_function = {
  rf_name : string;
  rf_command : string list;
  rf_started : float;
  (* "function" (FCALL) or "script" (EVAL/EVALSHA): FUNCTION KILL
     and SCRIPT KILL each only kill their own kind, as in Redis. *)
  rf_kind : string;
  mutable rf_writes : bool;
  mutable rf_kill : bool;
  mutable rf_kill_msg : string;
}
let running_function : running_function option ref = ref None
exception Lua_killed
let fn_find_sub s sub from =
  let n = String.length s and m = String.length sub in
  let rec go i =
    if i + m > n then None
    else if String.sub s i m = sub then Some i
    else go (i + 1) in
  go (max 0 from)
let fn_parse_library code =
  let first_line =
    match String.index_opt code '\n' with
    | Some i -> String.trim (String.sub code 0 i)
    | None -> String.trim code in
  let tokens =
    String.split_on_char ' ' first_line
    |> List.map String.trim |> List.filter (fun t -> t <> "") in
  match tokens with
  | shebang :: rest when String.length shebang > 2
                         && String.sub shebang 0 2 = "#!" ->
    let engine = String.sub shebang 2 (String.length shebang - 2) in
    if String.lowercase_ascii engine <> "lua" then
      Error (Printf.sprintf "ERR Engine '%s' not found" engine)
    else
      let name =
        List.find_map (fun t ->
          if String.length t > 5 && String.sub t 0 5 = "name="
          then Some (String.sub t 5 (String.length t - 5)) else None)
          rest in
      (match name with
       | None | Some "" ->
         Error "ERR Library metadata is missing or not in the correct format"
       | Some name ->
         let valid c =
           (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
           || (c >= '0' && c <= '9') || c = '_' in
         if not (String.for_all valid name) then
           Error "ERR Library name can only contain letters, numbers, or underscores"
         else
           (* collect register_function names and flags *)
           let quoted_after pos limit =
             let rec go i =
               if i >= limit || i >= String.length code then None
               else if code.[i] = '\'' || code.[i] = '"' then
                 let q = code.[i] in
                 (match String.index_from_opt code (i + 1) q with
                  | Some j -> Some (String.sub code (i + 1) (j - i - 1), j + 1)
                  | None -> None)
               else go (i + 1) in
             go pos in
           let flags_after pos =
             (* only this registration's flags: stop at the next
                register_function so a later table form cannot leak
                its flags into an earlier positional registration *)
             let limit =
               match fn_find_sub code "register_function" pos with
               | Some nxt -> min (pos + 400) nxt
               | None -> pos + 400 in
             match fn_find_sub code "flags" pos with
             | Some fi when fi < limit ->
               (match String.index_from_opt code fi '{' with
                | Some ob when ob < fi + 20 ->
                  let close =
                    match String.index_from_opt code ob '}' with
                    | Some c -> c | None -> String.length code in
                  let rec collect p acc =
                    match quoted_after p close with
                    | Some (f, next) -> collect next (f :: acc)
                    | None -> List.rev acc in
                  collect (ob + 1) []
                | _ -> [])
             | _ -> [] in
           let description_after pos =
             let limit =
               match fn_find_sub code "register_function" pos with
               | Some nxt -> min (pos + 400) nxt
               | None -> pos + 400 in
             match fn_find_sub code "description" pos with
             | Some di when di < limit ->
               (match String.index_from_opt code di '=' with
                | Some eq when eq < limit ->
                  (match quoted_after (eq + 1) limit with
                   | Some (d, _) -> Some d
                   | None -> None)
                | _ -> None)
             | _ -> None in
           let rec scan pos acc =
             match fn_find_sub code "register_function" pos with
             | None -> List.rev acc
             | Some i ->
               let after = i + String.length "register_function" in
               let name_pos =
                 match fn_find_sub code "function_name" after with
                 | Some fi when fi < after + 60 -> fi + 13
                 | _ -> after in
               (match quoted_after name_pos (after + 200) with
                | Some (fname, next) ->
                  scan next ((fname, flags_after after, description_after after) :: acc)
                | None -> scan after acc) in
           Ok { fl_name = name; fl_engine = "LUA"; fl_code = code;
                fl_functions = scan 0 [] })
  | _ -> Error "ERR Library metadata is missing or not in the correct format"
let fn_load ~replace code =
  match fn_parse_library code with
  | Error e -> Resp.Error e
  | Ok lib ->
    if Hashtbl.mem fn_libraries lib.fl_name && not replace then
      Resp.Error (Printf.sprintf "ERR Library '%s' already exists"
                    lib.fl_name)
    else
      let clash =
        List.find_opt (fun (fname, _, _) ->
          Hashtbl.fold (fun lname other acc ->
            acc || (lname <> lib.fl_name
                    && List.exists (fun (f, _, _) -> f = fname)
                         other.fl_functions))
            fn_libraries false)
          lib.fl_functions in
      (match clash with
       | Some (fname, _, _) ->
         Resp.Error (Printf.sprintf "ERR Function '%s' already exists" fname)
       | None ->
         Hashtbl.replace fn_libraries lib.fl_name lib;
         Resp.Bulk (Some lib.fl_name))
let fn_list args =
  let rec parse name withcode = function
    | [] -> Some (name, withcode)
    | a :: b :: rest when String.uppercase_ascii a = "LIBRARYNAME" ->
      parse (Some b) withcode rest
    | a :: rest when String.uppercase_ascii a = "WITHCODE" ->
      parse name true rest
    | _ -> None in
  match parse None false args with
  | None -> Resp.Error "ERR syntax error"
  | Some (name, withcode) ->
    let libs =
      Hashtbl.fold (fun _ lib acc -> lib :: acc) fn_libraries []
      |> List.filter (fun lib ->
           match name with
           | None -> true
           | Some pat -> glob_match pat lib.fl_name)
      |> List.sort (fun a b -> String.compare a.fl_name b.fl_name) in
    let bulk s = Resp.Bulk (Some s) in
    Resp.Array (Some (List.map (fun lib ->
      Resp.Array (Some ([
        bulk "library_name"; bulk lib.fl_name;
        bulk "engine"; bulk lib.fl_engine;
        bulk "functions";
        Resp.Array (Some (List.map (fun (fname, flags, descr) ->
          Resp.Array (Some [
            bulk "name"; bulk fname;
            bulk "description";
            (match descr with Some d -> bulk d | None -> Resp.Bulk None);
            bulk "flags";
            Resp.Array (Some (List.map bulk flags)) ]))
          lib.fl_functions)) ]
        @ (if withcode then [bulk "library_code"; bulk lib.fl_code]
           else [])))) libs))
let fn_dump () =
  let libs =
    Hashtbl.fold (fun _ lib acc -> lib :: acc) fn_libraries []
    |> List.sort (fun a b -> String.compare a.fl_name b.fl_name) in
  let buf = Buffer.create 256 in
  Buffer.add_string buf "OCAMLFN1\n";
  List.iter (fun lib ->
    Buffer.add_string buf
      (Printf.sprintf "%d\n" (String.length lib.fl_code));
    Buffer.add_string buf lib.fl_code;
    Buffer.add_char buf '\n') libs;
  Resp.Bulk (Some (Buffer.contents buf))
let fn_restore payload mode =
  let prefix = "OCAMLFN1\n" in
  if String.length payload < String.length prefix
     || String.sub payload 0 (String.length prefix) <> prefix then
    Resp.Error "ERR DUMP payload version or checksum are wrong"
  else
    let rec parse pos acc =
      if pos >= String.length payload then Ok (List.rev acc)
      else
        match String.index_from_opt payload pos '\n' with
        | None -> Error ()
        | Some nl ->
          (match int_of_string_opt (String.sub payload pos (nl - pos)) with
           | Some len when len >= 0
                           && nl + 1 + len < String.length payload
                           && payload.[nl + 1 + len] = '\n' ->
             let code = String.sub payload (nl + 1) len in
             (match fn_parse_library code with
              | Ok lib -> parse (nl + 1 + len + 1) (lib :: acc)
              | Error _ -> Error ())
           | _ -> Error ()) in
    match parse (String.length prefix) [] with
    | Error () ->
      Resp.Error "ERR DUMP payload version or checksum are wrong"
    | Ok libs ->
      let dup =
        mode = "APPEND"
        && List.exists (fun lib -> Hashtbl.mem fn_libraries lib.fl_name)
             libs in
      (* duplicate library names inside the payload itself *)
      let intra_dup =
        let seen = Hashtbl.create 8 in
        List.exists (fun lib ->
          if Hashtbl.mem seen lib.fl_name then true
          else (Hashtbl.add seen lib.fl_name (); false)) libs in
      (* function-name clash with a library that survives the restore
         (FLUSH removes all; REPLACE removes same-named ones) or with
         another library inside the payload *)
      let clash =
        List.find_opt (fun lib ->
          List.exists (fun (fname, _, _) ->
            List.exists (fun other ->
              other.fl_name <> lib.fl_name
              && List.exists (fun (f, _, _) -> f = fname)
                   other.fl_functions) libs
            || (mode <> "FLUSH"
                && Hashtbl.fold (fun lname other acc ->
                     acc || (lname <> lib.fl_name
                             && not (mode = "REPLACE"
                                     && List.exists
                                          (fun l -> l.fl_name = lname)
                                          libs)
                             && List.exists (fun (f, _, _) -> f = fname)
                                  other.fl_functions))
                     fn_libraries false))
            lib.fl_functions) libs in
      if dup || intra_dup then
        Resp.Error "ERR Library already exists, please use the REPLACE or FLUSH options"
      else if clash <> None then
        Resp.Error "ERR Function already exists, please use the REPLACE or FLUSH options"
      else begin
        if mode = "FLUSH" then Hashtbl.clear fn_libraries;
        List.iter (fun lib ->
          Hashtbl.replace fn_libraries lib.fl_name lib) libs;
        Resp.Simple "OK"
      end
let function_command args =
  match args with
  | sub :: rest ->
    (match String.uppercase_ascii sub, rest with
     | "LOAD", [code] -> fn_load ~replace:false code
     | "LOAD", [opt; code] when String.uppercase_ascii opt = "REPLACE" ->
       fn_load ~replace:true code
     | "LIST", _ -> fn_list rest
     | "DELETE", [name] ->
       if Hashtbl.mem fn_libraries name then
         (Hashtbl.remove fn_libraries name; Resp.Simple "OK")
       else Resp.Error "ERR Library not found"
     | "FLUSH", [] -> Hashtbl.clear fn_libraries; Resp.Simple "OK"
     | "FLUSH", [opt]
       when List.mem (String.uppercase_ascii opt) ["ASYNC"; "SYNC"] ->
       Hashtbl.clear fn_libraries; Resp.Simple "OK"
     | "DUMP", [] -> fn_dump ()
     | "RESTORE", [payload] -> fn_restore payload "APPEND"
     | "RESTORE", [payload; opt]
       when List.mem (String.uppercase_ascii opt)
              ["FLUSH"; "APPEND"; "REPLACE"] ->
       fn_restore payload (String.uppercase_ascii opt)
     | "STATS", [] ->
       let bulk s = Resp.Bulk (Some s) in
       let nlibs = Hashtbl.length fn_libraries in
       let nfuncs =
         Hashtbl.fold (fun _ lib acc ->
           acc + List.length lib.fl_functions) fn_libraries 0 in
       let running =
         match !running_function with
         | None -> Resp.Bulk None
         | Some rf ->
           Resp.Array (Some [
             bulk "name"; bulk rf.rf_name;
             bulk "command";
             Resp.Array (Some (List.map bulk rf.rf_command));
             bulk "duration_ms";
             Resp.Int (Int64.of_float
                         ((Unix.gettimeofday () -. rf.rf_started)
                          *. 1000.)) ]) in
       Resp.Array (Some [
         bulk "running_script"; running;
         bulk "engines";
         Resp.Array (Some [
           bulk "lua";
           Resp.Array (Some [
             bulk "libraries_count"; Resp.Int (Int64.of_int nlibs);
             bulk "functions_count"; Resp.Int (Int64.of_int nfuncs) ]) ]) ])
     | "KILL", [] ->
       (match !running_function with
        | Some rf when rf.rf_kind = "function" && rf.rf_writes ->
          Resp.Error
            "UNKILLABLE Sorry the script already executed write commands against the dataset. You can either wait the script termination or kill the server in a hard way using the SHUTDOWN NOSAVE command."
        | Some rf when rf.rf_kind = "function" ->
          rf.rf_kill <- true;
          rf.rf_kill_msg <- "ERR Script killed by user with FUNCTION KILL";
          Resp.Simple "OK"
        | _ ->
          Resp.Error "NOTBUSY No scripts in execution right now.")
     | "HELP", [] ->
       Resp.Array (Some (List.map (fun s -> Resp.Bulk (Some s)) [
         "FUNCTION <subcommand> [<arg> ...]. Subcommands are:";
         "DELETE <library-name>\n    Delete the library and all its functions.";
         "DUMP\n    Return a serialized payload representing the loaded libraries. The payload can be used with FUNCTION RESTORE.";
         "FLUSH [ASYNC|SYNC]\n    Delete all libraries.";
         "HELP\n    Print this help.";
         "KILL\n    Kill the currently executing function.";
         "LIST [LIBRARYNAME <library-name-pattern>] [WITHCODE]\n    Return information about all libraries.";
         "LOAD [REPLACE] <function-code>\n    Create a library with the given code. Note that the library name is extracted from the code and not provided as an argument.";
         "RESTORE <payload> [FLUSH|APPEND|REPLACE]\n    Restore libraries from the given payload.";
         "STATS\n    Return information about the currently running function and available engines." ]))
     | _ -> Resp.Error "ERR syntax error")
  | [] -> Resp.Error "ERR syntax error"
(* FCALL / FCALL_RO: execute a registered function.  There is no
   external Lua engine in this tree, so the callback is run by the
   small Lua interpreter below: it lexes/parses/evaluates the library
   code FUNCTION LOAD stored (top-level locals and helper functions
   included, redis.register_function captures the callbacks), with
   KEYS/ARGV-style keys/args tables bound to the callback parameters,
   redis.call/redis.pcall dispatching back into exec_main (via
   script_exec_hook, set below), Lua<->RESP conversion following
   Redis (false<->nil bulk, true->1, number->integer reply,
   {ok=..}->{status}, {err=..}->error, array table->array reply),
   and read-only enforcement: FCALL_RO requires the no-writes flag,
   and a no-writes function (or FCALL_RO) may not issue write
   commands through redis.call.  Supported Lua: locals, assignment,
   if/elseif/else, while, repeat, numeric and generic for, do,
   break, return (multi-value), closures, tables, string/number/
   boolean/nil, arithmetic/concat/comparison/logic operators, and
   the common redis/string/math/table/global library functions.
   A step budget stops runaway scripts instead of hanging. *)
let script_exec_hook : (string list -> Resp.value) ref =
  ref (fun _ -> Resp.Error "ERR scripting not ready")
let lua_readonly = ref false
let lua_steps = ref 0
exception Lua_error of string
type lua_tok =
  | TName of string | TNum of float | TStr of string
  | TSym of string | TEOF
let lua_lex src =
  let src =
    if String.length src >= 2 && String.sub src 0 2 = "#!" then
      (match String.index_opt src '\n' with
       | Some i -> String.sub src (i + 1) (String.length src - i - 1)
       | None -> "")
    else src in
  let n = String.length src in
  let pos = ref 0 in
  let toks = ref [] in
  let push t = toks := t :: !toks in
  let err msg = raise (Lua_error ("ERR " ^ msg)) in
  let is_digit c = c >= '0' && c <= '9' in
  let is_alpha c =
    (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c = '_' in
  let long_bracket_level i =
    (* src.[i] = '['; Some level if a long bracket opens here *)
    let rec count j =
      if j < n && src.[j] = '=' then count (j + 1) else j in
    let j = count (i + 1) in
    if j < n && src.[j] = '[' then Some (j - i - 1, j + 1) else None in
  let read_long i level start =
    let close = "]" ^ String.make level '=' ^ "]" in
    let rec find j =
      if j + String.length close > n then err "unfinished long string"
      else if String.sub src j (String.length close) = close then j
      else find (j + 1) in
    let j = find start in
    let body = String.sub src start (j - start) in
    let body =
      if String.length body > 0 && body.[0] = '\n'
      then String.sub body 1 (String.length body - 1) else body in
    ignore i; (body, j + String.length close) in
  while !pos < n do
    let c = src.[!pos] in
    if c = ' ' || c = '\t' || c = '\n' || c = '\r' || c = '\012' then
      incr pos
    else if c = '-' && !pos + 1 < n && src.[!pos + 1] = '-' then begin
      match (if !pos + 2 < n && src.[!pos + 2] = '['
             then long_bracket_level (!pos + 2) else None) with
      | Some (level, start) ->
        let (_, next) = read_long !pos level start in pos := next
      | None ->
        while !pos < n && src.[!pos] <> '\n' do incr pos done
    end
    else if is_alpha c then begin
      let start = !pos in
      while !pos < n && (is_alpha src.[!pos] || is_digit src.[!pos]) do
        incr pos
      done;
      push (TName (String.sub src start (!pos - start)))
    end
    else if is_digit c
            || (c = '.' && !pos + 1 < n && is_digit src.[!pos + 1]) then begin
      let start = !pos in
      if c = '0' && !pos + 1 < n
         && (src.[!pos + 1] = 'x' || src.[!pos + 1] = 'X') then begin
        pos := !pos + 2;
        while !pos < n && (is_digit src.[!pos]
                           || (src.[!pos] >= 'a' && src.[!pos] <= 'f')
                           || (src.[!pos] >= 'A' && src.[!pos] <= 'F')) do
          incr pos
        done;
        let text = String.sub src start (!pos - start) in
        (match int_of_string_opt text with
         | Some v -> push (TNum (float_of_int v))
         | None -> err ("malformed number near '" ^ text ^ "'"))
      end else begin
        while !pos < n && is_digit src.[!pos] do incr pos done;
        if !pos < n && src.[!pos] = '.'
           && not (!pos + 1 < n && src.[!pos + 1] = '.') then begin
          incr pos;
          while !pos < n && is_digit src.[!pos] do incr pos done
        end;
        if !pos < n && (src.[!pos] = 'e' || src.[!pos] = 'E') then begin
          incr pos;
          if !pos < n && (src.[!pos] = '+' || src.[!pos] = '-') then
            incr pos;
          while !pos < n && is_digit src.[!pos] do incr pos done
        end;
        let text = String.sub src start (!pos - start) in
        (match float_of_string_opt text with
         | Some v -> push (TNum v)
         | None -> err ("malformed number near '" ^ text ^ "'"))
      end
    end
    else if c = '"' || c = '\'' then begin
      let quote = c in
      incr pos;
      let buf = Buffer.create 16 in
      let closed = ref false in
      while not !closed && !pos < n do
        let ch = src.[!pos] in
        if ch = quote then (closed := true; incr pos)
        else if ch = '\n' then err "unfinished string"
        else if ch = '\\' && !pos + 1 < n then begin
          let e = src.[!pos + 1] in
          (match e with
           | 'n' -> Buffer.add_char buf '\n'; pos := !pos + 2
           | 't' -> Buffer.add_char buf '\t'; pos := !pos + 2
           | 'r' -> Buffer.add_char buf '\r'; pos := !pos + 2
           | 'a' -> Buffer.add_char buf '\007'; pos := !pos + 2
           | 'b' -> Buffer.add_char buf '\008'; pos := !pos + 2
           | 'f' -> Buffer.add_char buf '\012'; pos := !pos + 2
           | 'v' -> Buffer.add_char buf '\011'; pos := !pos + 2
           | '\n' -> Buffer.add_char buf '\n'; pos := !pos + 2
           | 'x' when !pos + 3 < n ->
             (match int_of_string_opt
                      ("0x" ^ String.sub src (!pos + 2) 2) with
              | Some v -> Buffer.add_char buf (Char.chr (v land 255));
                pos := !pos + 4
              | None -> err "hexadecimal digit expected")
           | 'z' ->
             pos := !pos + 2;
             while !pos < n && (src.[!pos] = ' ' || src.[!pos] = '\t'
                                || src.[!pos] = '\n'
                                || src.[!pos] = '\r') do incr pos done
           | d when is_digit d ->
             let rec digits j acc cnt =
               if cnt < 3 && j < n && is_digit src.[j]
               then digits (j + 1) (acc * 10 + Char.code src.[j] - 48)
                      (cnt + 1)
               else (acc, j) in
             let (v, j) = digits (!pos + 1) 0 0 in
             Buffer.add_char buf (Char.chr (v land 255)); pos := j
           | other -> Buffer.add_char buf other; pos := !pos + 2)
        end
        else (Buffer.add_char buf ch; incr pos)
      done;
      if not !closed then err "unfinished string";
      push (TStr (Buffer.contents buf))
    end
    else if c = '[' then begin
      match long_bracket_level !pos with
      | Some (level, start) ->
        let (body, next) = read_long !pos level start in
        pos := next; push (TStr body)
      | None -> push (TSym "["); incr pos
    end
    else begin
      let three =
        if !pos + 2 < n then String.sub src !pos 3 else "" in
      let two = if !pos + 1 < n then String.sub src !pos 2 else "" in
      if three = "..." then (push (TSym "..."); pos := !pos + 3)
      else if List.mem two [".."; "=="; "~="; "<="; ">="; "//"; "<<";
                            ">>"; "::"] then
        (push (TSym two); pos := !pos + 2)
      else if String.contains "+-*/%^#<>=(){}];:,." c then
        (push (TSym (String.make 1 c)); incr pos)
      else err (Printf.sprintf "unexpected symbol near '%c'" c)
    end
  done;
  Array.of_list (List.rev (TEOF :: !toks))
type lua_expr =
  | ENil | EBool of bool | ENum of float | EStr of string
  | EVar of string
  | EIndex of lua_expr * lua_expr
  | ETable of (lua_expr option * lua_expr) list
  | ECall of lua_expr * lua_expr list
  | EBin of string * lua_expr * lua_expr
  | EUn of string * lua_expr
  | EFunc of string list * bool * lua_stmt list
and lua_stmt =
  | SLocal of string list * lua_expr list
  | SAssign of lua_expr list * lua_expr list
  | SCall of lua_expr
  | SReturn of lua_expr list
  | SIf of (lua_expr * lua_stmt list) list * lua_stmt list
  | SWhile of lua_expr * lua_stmt list
  | SRepeat of lua_stmt list * lua_expr
  | SForNum of string * lua_expr * lua_expr * lua_expr option
               * lua_stmt list
  | SForGen of string list * lua_expr list * lua_stmt list
  | SDo of lua_stmt list
  | SBreak | SEmpty
let lua_parse toks =
  let pos = ref 0 in
  let peek () = toks.(!pos) in
  let next () = let t = toks.(!pos) in
    if !pos < Array.length toks - 1 then incr pos; t in
  let err msg = raise (Lua_error ("ERR " ^ msg)) in
  let describe = function
    | TName s -> "'" ^ s ^ "'" | TNum f -> string_of_float f
    | TStr s -> "'" ^ s ^ "'" | TSym s -> "'" ^ s ^ "'"
    | TEOF -> "<eof>" in
  let expect_sym s =
    if peek () = TSym s then ignore (next ())
    else err ("expected '" ^ s ^ "' near " ^ describe (peek ())) in
  let expect_name kw =
    if peek () = TName kw then ignore (next ())
    else err ("expected '" ^ kw ^ "' near " ^ describe (peek ())) in
  let accept_sym s =
    if peek () = TSym s then (ignore (next ()); true) else false in
  let accept_name kw =
    if peek () = TName kw then (ignore (next ()); true) else false in
  let any_name () =
    match next () with
    | TName s -> s
    | t -> err ("expected a name near " ^ describe t) in
  let rec parse_block () =
    let rec go acc =
      match peek () with
      | TEOF | TName ("end" | "else" | "elseif" | "until") ->
        List.rev acc
      | TName "return" ->
        ignore (next ());
        let exprs =
          match peek () with
          | TEOF | TName ("end" | "else" | "elseif" | "until")
          | TSym ";" -> []
          | _ -> parse_explist () in
        ignore (accept_sym ";");
        List.rev (SReturn exprs :: acc)
      | _ -> go (parse_stmt () :: acc) in
    go []
  and parse_stmt () =
    match peek () with
    | TSym ";" -> ignore (next ()); SEmpty
    | TName "do" ->
      ignore (next ());
      let body = parse_block () in
      expect_name "end"; SDo body
    | TName "while" ->
      ignore (next ());
      let cond = parse_expr () in
      expect_name "do";
      let body = parse_block () in
      expect_name "end"; SWhile (cond, body)
    | TName "repeat" ->
      ignore (next ());
      let body = parse_block () in
      expect_name "until";
      SRepeat (body, parse_expr ())
    | TName "if" ->
      ignore (next ());
      let rec branches acc =
        let cond = parse_expr () in
        expect_name "then";
        let body = parse_block () in
        let acc = (cond, body) :: acc in
        if accept_name "elseif" then branches acc
        else begin
          let els =
            if accept_name "else" then parse_block () else [] in
          expect_name "end";
          SIf (List.rev acc, els)
        end in
      branches []
    | TName "for" ->
      ignore (next ());
      let first = any_name () in
      if accept_sym "=" then begin
        let lo = parse_expr () in
        expect_sym ",";
        let hi = parse_expr () in
        let step =
          if accept_sym "," then Some (parse_expr ()) else None in
        expect_name "do";
        let body = parse_block () in
        expect_name "end"; SForNum (first, lo, hi, step, body)
      end else begin
        let rec names acc =
          if accept_sym "," then names (any_name () :: acc)
          else List.rev acc in
        let names = names [first] in
        expect_name "in";
        let exprs = parse_explist () in
        expect_name "do";
        let body = parse_block () in
        expect_name "end"; SForGen (names, exprs, body)
      end
    | TName "break" -> ignore (next ()); SBreak
    | TName "local" ->
      ignore (next ());
      if accept_name "function" then begin
        let name = any_name () in
        let (params, vararg, body) = parse_func_body () in
        SLocal ([name], [EFunc (params, vararg, body)])
      end else begin
        let rec names acc =
          let n = any_name () in
          if accept_sym "," then names (n :: acc)
          else List.rev (n :: acc) in
        let names = names [] in
        let exprs =
          if accept_sym "=" then parse_explist () else [] in
        SLocal (names, exprs)
      end
    | TName "function" ->
      ignore (next ());
      let rec target e =
        if accept_sym "." then
          target (EIndex (e, EStr (any_name ())))
        else if accept_sym ":" then
          (* method definition: implicit self parameter *)
          let m = any_name () in
          let (params, vararg, body) = parse_func_body () in
          SAssign ([EIndex (e, EStr m)],
                   [EFunc ("self" :: params, vararg, body)])
        else begin
          let (params, vararg, body) = parse_func_body () in
          SAssign ([e], [EFunc (params, vararg, body)])
        end in
      target (EVar (any_name ()))
    | _ ->
      let first = parse_prefix_expr () in
      if peek () = TSym "," || peek () = TSym "=" then begin
        let rec targets acc =
          if accept_sym "," then targets (parse_prefix_expr () :: acc)
          else List.rev acc in
        let targets = targets [first] in
        expect_sym "=";
        SAssign (targets, parse_explist ())
      end else
        (match first with
         | ECall _ -> SCall first
         | _ -> err ("syntax error near " ^ describe (peek ())))
  and parse_func_body () =
    expect_sym "(";
    let rec params acc vararg =
      match peek () with
      | TSym ")" -> ignore (next ()); (List.rev acc, vararg)
      | TSym "..." ->
        ignore (next ());
        expect_sym ")"; (List.rev acc, true)
      | TName _ ->
        let n = any_name () in
        if accept_sym "," then params (n :: acc) vararg
        else (expect_sym ")"; (List.rev (n :: acc), vararg))
      | t -> err ("expected parameter near " ^ describe t) in
    let (params, vararg) = params [] false in
    let body = parse_block () in
    expect_name "end";
    (params, vararg, body)
  and parse_explist () =
    let rec go acc =
      let e = parse_expr () in
      if accept_sym "," then go (e :: acc)
      else List.rev (e :: acc) in
    go []
  and parse_expr () = parse_bin 0
  and bin_prec = function
    | "or" -> Some (1, false) | "and" -> Some (2, false)
    | "<" | ">" | "<=" | ">=" | "~=" | "==" -> Some (3, false)
    | "|" -> Some (4, false) | "~" -> Some (5, false)
    | "&" -> Some (6, false) | "<<" | ">>" -> Some (7, false)
    | ".." -> Some (8, true)
    | "+" | "-" -> Some (9, false)
    | "*" | "/" | "//" | "%" -> Some (10, false)
    | "^" -> Some (12, true)
    | _ -> None
  and parse_bin min_prec =
    let lhs =
      match peek () with
      | TName "not" -> ignore (next ()); EUn ("not", parse_bin 11)
      | TSym "-" -> ignore (next ()); EUn ("-", parse_bin 11)
      | TSym "#" -> ignore (next ()); EUn ("#", parse_bin 11)
      | TSym "~" -> ignore (next ()); EUn ("~", parse_bin 11)
      | _ -> parse_simple_expr () in
    let rec loop lhs =
      let op =
        match peek () with
        | TName ("and" | "or" as o) -> Some o
        | TSym s -> (match bin_prec s with Some _ -> Some s | None -> None)
        | _ -> None in
      match op with
      | None -> lhs
      | Some op ->
        let (prec, right) =
          match bin_prec op with Some p -> p | None -> (0, false) in
        if prec < min_prec then lhs
        else begin
          ignore (next ());
          let rhs = parse_bin (if right then prec else prec + 1) in
          loop (EBin (op, lhs, rhs))
        end in
    loop lhs
  and parse_simple_expr () =
    match peek () with
    | TName "nil" -> ignore (next ()); ENil
    | TName "true" -> ignore (next ()); EBool true
    | TName "false" -> ignore (next ()); EBool false
    | TNum f -> ignore (next ()); ENum f
    | TStr s -> ignore (next ()); EStr s
    | TSym "..." -> ignore (next ()); EVar "..."
    | TName "function" ->
      ignore (next ());
      let (params, vararg, body) = parse_func_body () in
      EFunc (params, vararg, body)
    | TSym "{" -> parse_table ()
    | _ -> parse_prefix_expr ()
  and parse_table () =
    expect_sym "{";
    let rec fields acc =
      match peek () with
      | TSym "}" -> ignore (next ()); ETable (List.rev acc)
      | _ ->
        let field =
          match peek () with
          | TSym "[" ->
            ignore (next ());
            let k = parse_expr () in
            expect_sym "]";
            expect_sym "=";
            (Some k, parse_expr ())
          | TName name ->
            (* lookahead: name '=' is a keyed field *)
            let save = !pos in
            ignore (next ());
            if accept_sym "=" then (Some (EStr name), parse_expr ())
            else (pos := save; (None, parse_expr ()))
          | _ -> (None, parse_expr ()) in
        let acc = field :: acc in
        if accept_sym "," || accept_sym ";" then fields acc
        else begin
          expect_sym "}";
          ETable (List.rev acc)
        end in
    fields []
  and parse_prefix_expr () =
    let base =
      match peek () with
      | TName name -> ignore (next ()); EVar name
      | TSym "(" ->
        ignore (next ());
        let e = parse_expr () in
        expect_sym ")"; e
      | t -> err ("unexpected symbol near " ^ describe t) in
    let rec suffix e =
      match peek () with
      | TSym "." ->
        ignore (next ());
        suffix (EIndex (e, EStr (any_name ())))
      | TSym "[" ->
        ignore (next ());
        let k = parse_expr () in
        expect_sym "]";
        suffix (EIndex (e, k))
      | TSym ":" ->
        ignore (next ());
        let m = any_name () in
        let args = parse_call_args () in
        suffix (ECall (EIndex (e, EStr m), e :: args))
      | TSym "(" | TStr _ | TSym "{" ->
        suffix (ECall (e, parse_call_args ()))
      | _ -> e in
    suffix base
  and parse_call_args () =
    match peek () with
    | TSym "(" ->
      ignore (next ());
      if accept_sym ")" then []
      else begin
        let args = parse_explist () in
        expect_sym ")"; args
      end
    | TStr s -> ignore (next ()); [EStr s]
    | TSym "{" -> [parse_table ()]
    | t -> err ("expected call arguments near " ^ describe t) in
  let body = parse_block () in
  (match peek () with
   | TEOF -> ()
   | t -> err ("unexpected symbol near " ^ describe t));
  body
type lua_table = { mutable lt_fields : (lua_val * lua_val) list }
and lua_val =
  | VNil | VBool of bool | VNum of float | VStr of string
  | VTable of lua_table
  | VFunc of (lua_val list -> lua_val list)
exception Lua_return of lua_val list
exception Lua_break
let lua_tick () =
  (match !running_function with
   | Some rf when rf.rf_kill -> raise Lua_killed
   | _ -> ());
  incr lua_steps;
  if !lua_steps > 2_000_000 then
    raise (Lua_error
             "ERR script exceeded the instruction budget")
let lua_truthy = function VNil | VBool false -> false | _ -> true
let lua_type_name = function
  | VNil -> "nil" | VBool _ -> "boolean" | VNum _ -> "number"
  | VStr _ -> "string" | VTable _ -> "table" | VFunc _ -> "function"
let lua_num_to_string f =
  if f = floor f && abs_float f < 1e15 then
    Printf.sprintf "%.0f" f
  else Printf.sprintf "%.14g" f
let lua_to_string = function
  | VStr s -> Some s
  | VNum f -> Some (lua_num_to_string f)
  | _ -> None
let lua_to_number = function
  | VNum f -> Some f
  | VStr s -> float_of_string_opt (String.trim s)
  | _ -> None
let lua_value_to_string v =
  match lua_to_string v with
  | Some s -> s
  | None ->
    (match v with
     | VNil -> "nil" | VBool b -> if b then "true" else "false"
     | VTable _ -> "table" | VFunc _ -> "function"
     | VNum _ | VStr _ -> "")
let lua_key_eq a b =
  match a, b with
  | VNum x, VNum y -> x = y
  | VStr x, VStr y -> x = y
  | VBool x, VBool y -> x = y
  | VTable x, VTable y -> x == y
  | VFunc x, VFunc y -> x == y
  | VNil, VNil -> true
  | _ -> false
let lua_table_new () = VTable { lt_fields = [] }
let lua_table_get t k =
  match t with
  | VTable tbl ->
    (match List.find_opt (fun (kk, _) -> lua_key_eq kk k) tbl.lt_fields with
     | Some (_, v) -> v | None -> VNil)
  | _ -> VNil
let lua_table_set t k v =
  match t with
  | VTable tbl ->
    if k = VNil then
      raise (Lua_error "ERR table index is nil");
    tbl.lt_fields <-
      List.filter (fun (kk, _) -> not (lua_key_eq kk k)) tbl.lt_fields;
    if v <> VNil then tbl.lt_fields <- tbl.lt_fields @ [(k, v)]
  | _ -> raise (Lua_error "ERR attempt to index a non-table value")
let lua_array_of_list xs =
  let t = lua_table_new () in
  List.iteri (fun i v -> lua_table_set t (VNum (float_of_int (i + 1))) v) xs;
  t
let lua_table_length t =
  (* Lua's # is a border: with holes any border is valid.  We use
     the largest positive integer key present, which preserves the
     constructor size for tables like {nil, nil, 0, 0}. *)
  match t with
  | VTable tbl ->
    List.fold_left (fun acc (k, _) ->
      match k with
      | VNum f when f >= 1. && f = floor f -> max acc (int_of_float f)
      | _ -> acc) 0 tbl.lt_fields
  | _ -> 0
let lua_arith op a b =
  match lua_to_number a, lua_to_number b with
  | Some x, Some y ->
    VNum (match op with
      | "+" -> x +. y | "-" -> x -. y | "*" -> x *. y
      | "/" -> x /. y
      | "//" -> floor (x /. y)
      | "%" -> x -. floor (x /. y) *. y
      | "^" -> x ** y
      | "&" -> float_of_int (int_of_float x land int_of_float y)
      | "|" -> float_of_int (int_of_float x lor int_of_float y)
      | "~" -> float_of_int (int_of_float x lxor int_of_float y)
      | "<<" -> float_of_int (int_of_float x lsl int_of_float y)
      | ">>" -> float_of_int (int_of_float x lsr int_of_float y)
      | _ -> 0.)
  | _ ->
    raise (Lua_error (Printf.sprintf
      "ERR attempt to perform arithmetic on a %s value"
      (lua_type_name (if lua_to_number a = None then a else b))))
let lua_compare op a b =
  match op with
  | "==" -> lua_key_eq a b
  | "~=" -> not (lua_key_eq a b)
  | _ ->
    (match lua_to_number a, lua_to_number b with
     | Some x, Some y when (match a, b with
                            | VNum _, VNum _ -> true | _ -> false) ->
       (match op with
        | "<" -> x < y | ">" -> x > y
        | "<=" -> x <= y | _ -> x >= y)
     | _ ->
       (match a, b with
        | VStr x, VStr y ->
          (match op with
           | "<" -> x < y | ">" -> x > y
           | "<=" -> x <= y | _ -> x >= y)
        | _ ->
          raise (Lua_error (Printf.sprintf
            "ERR attempt to compare %s with %s"
            (lua_type_name a) (lua_type_name b)))))
type lua_env = (string * lua_val ref) list
let lua_lookup env name =
  match List.assoc_opt name env with
  | Some r -> !r
  | None ->
    (match List.assoc_opt "_G" env with
     | Some g -> lua_table_get !g (VStr name)
     | None -> VNil)
let lua_assign env name v =
  match List.assoc_opt name env with
  | Some r -> r := v
  | None ->
    (match List.assoc_opt "_G" env with
     | Some g -> lua_table_set !g (VStr name) v
     | None -> ())
let rec lua_eval env = function
  | ENil -> VNil
  | EBool b -> VBool b
  | ENum f -> VNum f
  | EStr s -> VStr s
  | EVar name -> lua_lookup env name
  | EIndex (obj, key) ->
    let o = lua_eval env obj in
    let k = lua_eval env key in
    (match o with
     | VTable _ -> lua_table_get o k
     | VStr _ ->
       (match k with
        | VStr field -> lua_table_get (lua_string_lib ()) (VStr field)
        | _ -> VNil)
     | _ ->
       raise (Lua_error (Printf.sprintf
         "ERR attempt to index a %s value" (lua_type_name o))))
  | ETable fields ->
    let t = lua_table_new () in
    let idx = ref 1 in
    let total = List.length fields in
    List.iteri (fun i (key, value) ->
      match key with
      | Some k ->
        lua_table_set t (lua_eval env k) (lua_eval env value)
      | None ->
        (* a trailing call/vararg in a constructor expands *)
        (match value with
         | (ECall _ | EVar "...") when i = total - 1 ->
           List.iter (fun v ->
             lua_table_set t (VNum (float_of_int !idx)) v; incr idx)
             (lua_eval_explist env [value])
         | _ ->
           lua_table_set t (VNum (float_of_int !idx))
             (lua_eval env value);
           incr idx))
      fields;
    t
  | ECall (fn, args) ->
    (match lua_call env fn args with
     | v :: _ -> v | [] -> VNil)
  | EBin ("and", a, b) ->
    let va = lua_eval env a in
    if lua_truthy va then lua_eval env b else va
  | EBin ("or", a, b) ->
    let va = lua_eval env a in
    if lua_truthy va then va else lua_eval env b
  | EBin ("..", a, b) ->
    (match lua_to_string (lua_eval env a),
           lua_to_string (lua_eval env b) with
     | Some x, Some y -> VStr (x ^ y)
     | _ -> raise (Lua_error
                     "ERR attempt to concatenate a non-string value"))
  | EBin (op, a, b)
    when List.mem op ["=="; "~="; "<"; ">"; "<="; ">="] ->
    VBool (lua_compare op (lua_eval env a) (lua_eval env b))
  | EBin (op, a, b) ->
    lua_tick ();
    lua_arith op (lua_eval env a) (lua_eval env b)
  | EUn ("not", e) -> VBool (not (lua_truthy (lua_eval env e)))
  | EUn ("-", e) ->
    (match lua_to_number (lua_eval env e) with
     | Some f -> VNum (-. f)
     | None -> raise (Lua_error
                        "ERR attempt to perform arithmetic on a non-number value"))
  | EUn ("#", e) ->
    (match lua_eval env e with
     | VStr s -> VNum (float_of_int (String.length s))
     | VTable _ as t -> VNum (float_of_int (lua_table_length t))
     | v -> raise (Lua_error (Printf.sprintf
                "ERR attempt to get length of a %s value"
                (lua_type_name v))))
  | EUn ("~", e) ->
    (match lua_to_number (lua_eval env e) with
     | Some f -> VNum (float_of_int (lnot (int_of_float f)))
     | None -> raise (Lua_error
                        "ERR attempt to perform arithmetic on a non-number value"))
  | EUn (_, e) -> lua_eval env e
  | EFunc (params, vararg, body) ->
    VFunc (fun args ->
      let bindings =
        List.mapi (fun i p ->
          (p, ref (match List.nth_opt args i with
                   | Some v -> v | None -> VNil))) params in
      let rest =
        let rec drop n = function
          | [] -> [] | _ :: r as xs -> if n <= 0 then xs else drop (n - 1) r in
        if vararg then drop (List.length params) args else [] in
      let env' =
        bindings
        @ (if vararg then [("...", ref (lua_array_of_list rest))]
           else [])
        @ env in
      try lua_exec_block env' body; []
      with Lua_return vs -> vs)
and lua_eval_explist env = function
  | [] -> []
  | [ECall (fn, args)] -> lua_call env fn args
  | [EVar "..."] ->
    (match lua_lookup env "..." with
     | VTable _ as t ->
       let len = lua_table_length t in
       List.init len (fun i ->
         lua_table_get t (VNum (float_of_int (i + 1))))
     | _ -> [])
  | e :: rest -> lua_eval env e :: lua_eval_explist env rest
and lua_call env fn args =
  lua_tick ();
  let f = lua_eval env fn in
  let argv = lua_eval_explist env args in
  match f with
  | VFunc g -> g argv
  | v -> raise (Lua_error (Printf.sprintf
             "ERR attempt to call a %s value" (lua_type_name v)))
and lua_exec_block env stmts =
  let env = ref env in
  List.iter (fun stmt -> lua_exec_stmt env stmt) stmts
and lua_exec_stmt env stmt =
  lua_tick ();
  match stmt with
  | SEmpty -> ()
  | SBreak -> raise Lua_break
  | SReturn exprs -> raise (Lua_return (lua_eval_explist !env exprs))
  | SCall e -> ignore (lua_eval !env e)
  | SLocal (names, exprs) ->
    let values = lua_eval_explist !env exprs in
    List.iteri (fun i name ->
      let v = match List.nth_opt values i with
        | Some v -> v | None -> VNil in
      env := (name, ref v) :: !env) names
  | SAssign (targets, exprs) ->
    let values = lua_eval_explist !env exprs in
    List.iteri (fun i target ->
      let v = match List.nth_opt values i with
        | Some v -> v | None -> VNil in
      match target with
      | EVar name -> lua_assign !env name v
      | EIndex (obj, key) ->
        let o = lua_eval !env obj in
        let k = lua_eval !env key in
        (match o with
         | VTable _ -> lua_table_set o k v
         | _ -> raise (Lua_error (Printf.sprintf
                    "ERR attempt to index a %s value"
                    (lua_type_name o))))
      | _ -> raise (Lua_error "ERR syntax error in assignment")) targets
  | SIf (branches, els) ->
    let rec go = function
      | [] -> lua_exec_block !env els
      | (cond, body) :: rest ->
        if lua_truthy (lua_eval !env cond)
        then lua_exec_block !env body
        else go rest in
    go branches
  | SWhile (cond, body) ->
    (try
       while lua_truthy (lua_eval !env cond) do
         lua_tick ();
         lua_exec_block !env body
       done
     with Lua_break -> ())
  | SRepeat (body, cond) ->
    (try
       let rec loop () =
         lua_tick ();
         lua_exec_block !env body;
         if not (lua_truthy (lua_eval !env cond)) then loop () in
       loop ()
     with Lua_break -> ())
  | SForNum (name, lo, hi, step, body) ->
    let num e =
      match lua_to_number (lua_eval !env e) with
      | Some f -> f
      | None -> raise (Lua_error
                         "ERR 'for' initial value must be a number") in
    let lo = num lo and hi = num hi in
    let step = match step with Some e -> num e | None -> 1. in
    if step = 0. then
      raise (Lua_error "ERR 'for' step is zero");
    (try
       let i = ref lo in
       while (if step > 0. then !i <= hi else !i >= hi) do
         lua_tick ();
         lua_exec_block ((name, ref (VNum !i)) :: !env) body;
         i := !i +. step
       done
     with Lua_break -> ())
  | SForGen (names, exprs, body) ->
    let values = lua_eval_explist !env exprs in
    let iter = match values with v :: _ -> v | [] -> VNil in
    let state = match values with _ :: v :: _ -> v | _ -> VNil in
    let control = ref (match values with
                       | _ :: _ :: v :: _ -> v | _ -> VNil) in
    (try
       let rec loop () =
         lua_tick ();
         let results =
           match iter with
           | VFunc g -> g [state; !control]
           | _ -> raise (Lua_error
                           "ERR attempt to call a non-function iterator") in
         match results with
         | [] | VNil :: _ -> ()
         | first :: _ ->
           control := first;
           let bindings =
             List.mapi (fun i name ->
               (name, ref (match List.nth_opt results i with
                           | Some v -> v | None -> VNil))) names in
           lua_exec_block (bindings @ !env) body;
           loop () in
       loop ()
     with Lua_break -> ())
  | SDo body -> lua_exec_block !env body
and lua_string_lib () =
  match !lua_string_lib_cache with
  | Some t -> t
  | None ->
    let t = lua_make_string_lib () in
    lua_string_lib_cache := Some t; t
and lua_string_lib_cache : lua_val option ref = ref None
and lua_make_string_lib () =
  let t = lua_table_new () in
  let def name f = lua_table_set t (VStr name) (VFunc f) in
  let arg_str args i =
    match List.nth_opt args i with
    | Some v ->
      (match lua_to_string v with
       | Some s -> s
       | None -> raise (Lua_error
                          "ERR bad argument to string function"))
    | None -> raise (Lua_error "ERR bad argument to string function") in
  let arg_num args i default =
    match List.nth_opt args i with
    | Some v ->
      (match lua_to_number v with Some f -> f | None -> default)
    | None -> default in
  def "len" (fun args -> [VNum (float_of_int (String.length (arg_str args 0)))]);
  def "upper" (fun args -> [VStr (String.uppercase_ascii (arg_str args 0))]);
  def "lower" (fun args -> [VStr (String.lowercase_ascii (arg_str args 0))]);
  def "reverse" (fun args ->
    let s = arg_str args 0 in
    [VStr (String.init (String.length s)
             (fun i -> s.[String.length s - 1 - i]))]);
  def "rep" (fun args ->
    let s = arg_str args 0 in
    let count = int_of_float (arg_num args 1 0.) in
    let sep = match List.nth_opt args 2 with
      | Some v -> (match lua_to_string v with Some s -> s | None -> "")
      | None -> "" in
    if count <= 0 then [VStr ""]
    else [VStr (String.concat sep (List.init count (fun _ -> s)))]);
  def "sub" (fun args ->
    let s = arg_str args 0 in
    let len = String.length s in
    let norm i default =
      let i = int_of_float (arg_num args i default) in
      if i < 0 then max 1 (len + i + 1) else i in
    let i = norm 1 1. in
    let j = min len (norm 2 (-1.)) in
    if i > j || i > len then [VStr ""]
    else [VStr (String.sub s (i - 1) (j - i + 1))]);
  def "byte" (fun args ->
    let s = arg_str args 0 in
    let i = int_of_float (arg_num args 1 1.) in
    let j = int_of_float (arg_num args 2 (float_of_int i)) in
    let rec go k acc =
      if k > j || k > String.length s then List.rev acc
      else go (k + 1) (VNum (float_of_int (Char.code s.[k - 1])) :: acc) in
    if i < 1 then [] else go i []);
  def "char" (fun args ->
    [VStr (String.concat ""
             (List.map (fun v ->
                match lua_to_number v with
                | Some f -> String.make 1 (Char.chr (int_of_float f land 255))
                | None -> "") args))]);
  def "find" (fun args ->
    let s = arg_str args 0 and pat = arg_str args 1 in
    let init = max 1 (int_of_float (arg_num args 2 1.)) in
    let rec go i =
      if i + String.length pat > String.length s then None
      else if String.sub s i (String.length pat) = pat then Some i
      else go (i + 1) in
    (match go (init - 1) with
     | Some i -> [VNum (float_of_int (i + 1));
                  VNum (float_of_int (i + String.length pat))]
     | None -> [VNil]));
  def "format" (fun args ->
    match args with
    | [] -> raise (Lua_error "ERR bad argument to 'format'")
    | fmt :: rest ->
      let fmt = match lua_to_string fmt with
        | Some s -> s
        | None -> raise (Lua_error "ERR bad argument to 'format'") in
      let buf = Buffer.create 64 in
      let argv = ref rest in
      let take () =
        match !argv with
        | v :: r -> argv := r; v
        | [] -> raise (Lua_error "ERR bad argument to 'format'") in
      let i = ref 0 in
      while !i < String.length fmt do
        if fmt.[!i] <> '%' then (Buffer.add_char buf fmt.[!i]; incr i)
        else if !i + 1 < String.length fmt && fmt.[!i + 1] = '%' then
          (Buffer.add_char buf '%'; i := !i + 2)
        else begin
          let j = ref (!i + 1) in
          while !j < String.length fmt
                && String.contains "-+ #0123456789." fmt.[!j] do
            incr j
          done;
          if !j >= String.length fmt then
            raise (Lua_error "ERR invalid option in 'format'");
          let spec = String.sub fmt !i (!j - !i + 1) in
          let conv = fmt.[!j] in
          let v = take () in
          (match conv with
           | 'd' | 'i' | 'u' | 'x' | 'X' | 'o' | 'c' ->
             (match lua_to_number v with
              | Some f ->
                Buffer.add_string buf
                  (Printf.sprintf (Scanf.format_from_string spec "%d")
                     (int_of_float f))
              | None -> raise (Lua_error "ERR bad argument to 'format'"))
           | 'f' | 'e' | 'E' | 'g' | 'G' ->
             (match lua_to_number v with
              | Some f ->
                Buffer.add_string buf
                  (Printf.sprintf (Scanf.format_from_string spec "%f") f)
              | None -> raise (Lua_error "ERR bad argument to 'format'"))
           | 's' ->
             Buffer.add_string buf
               (Printf.sprintf (Scanf.format_from_string spec "%s")
                  (lua_value_to_string v))
           | 'q' ->
             Buffer.add_string buf
               (Printf.sprintf "%S" (lua_value_to_string v))
           | _ -> raise (Lua_error "ERR invalid option in 'format'"));
          i := !j + 1
        end
      done;
      [VStr (Buffer.contents buf)]);
  t
let lua_resp_to_val resp =
  let rec go = function
    | Resp.Simple s ->
      let t = lua_table_new () in
      lua_table_set t (VStr "ok") (VStr s); t
    | Resp.Error e ->
      let t = lua_table_new () in
      lua_table_set t (VStr "err") (VStr e); t
    | Resp.Int n -> VNum (Int64.to_float n)
    | Resp.Bulk (Some s) -> VStr s
    | Resp.Bulk None -> VBool false
    | Resp.Array None -> VBool false
    | Resp.Array (Some xs) -> lua_array_of_list (List.map go xs)
    | Resp.Multi xs -> lua_array_of_list (List.map go xs)
    | Resp.Push xs -> lua_array_of_list (List.map go xs)
    | Resp.NoReply -> VBool false
    | Resp.Double f -> VNum f
    | Resp.Boolean b -> VBool b
    | Resp.BigNumber n -> VStr n
    | Resp.Verbatim s -> VStr s
    | Resp.Map kvs -> lua_array_of_list (List.map (fun (k,v) -> lua_array_of_list [go k; go v]) kvs)
    | Resp.Set xs -> lua_array_of_list (List.map go xs)
    | Resp.Attrib (_, v) -> go v
    | Resp.Null -> VBool false in
  go resp
let lua_val_to_resp v =
  let rec go = function
    | VNil | VBool false -> Resp.Bulk None
    | VBool true -> Resp.Int 1L
    | VNum f -> Resp.Int (Int64.of_float f)
    | VStr s -> Resp.Bulk (Some s)
    | VTable _ as t ->
      (match lua_table_get t (VStr "ok") with
       | VStr s -> Resp.Simple s
       | _ ->
         (match lua_table_get t (VStr "err") with
          | VStr e -> Resp.Error e
          | _ ->
            let len = lua_table_length t in
            Resp.Array (Some (List.init len (fun i ->
              go (lua_table_get t (VNum (float_of_int (i + 1)))))))))
    | VFunc _ -> Resp.Bulk None in
  go v
let lua_redis_call ~pcall args =
  let argv =
    List.map (fun v ->
      match lua_to_string v with
      | Some s -> s
      | None ->
        raise (Lua_error
                 "ERR Lua redis lib command arguments must be strings or integers"))
      args in
  match argv with
  | [] -> raise (Lua_error "ERR Please specify at least one argument for redis.call()")
  | _ ->
    if !lua_readonly && is_write_command argv then
      raise (Lua_error
               "ERR Write commands are not allowed from read-only scripts");
    (* Record writes for FUNCTION KILL's UNKILLABLE rule.  KILL
       itself (and the read-only FUNCTION subcommands) must not
       count, or a function could never be killed. *)
    (match !running_function, List.map String.uppercase_ascii argv with
     | Some rf, ("FUNCTION" :: sub :: _)
       when List.mem sub
              ["KILL"; "LIST"; "STATS"; "DUMP"; "HELP"] -> ignore rf
     | Some rf, ("SCRIPT" :: sub :: _)
       when List.mem sub
              ["KILL"; "HELP"; "EXISTS"; "LOAD"; "FLUSH"] -> ignore rf
     | Some _, (("FCALL" | "FCALL_RO" | "EVAL" | "EVALSHA") :: _) ->
       (* writes inside the nested script mark the record active
          there and propagate back on restore *)
       ()
     | Some rf, _ when is_write_command argv -> rf.rf_writes <- true
     | _ -> ());
    (match !script_exec_hook argv with
     | Resp.Error e ->
       if pcall then [lua_resp_to_val (Resp.Error e)]
       else raise (Lua_error e)
     | resp -> [lua_resp_to_val resp])
let lua_base_env register =
  let globals = lua_table_new () in
  let def name v = lua_table_set globals (VStr name) v in
  let redis = lua_table_new () in
  let rdef name f = lua_table_set redis (VStr name) (VFunc f) in
  rdef "call" (lua_redis_call ~pcall:false);
  rdef "pcall" (lua_redis_call ~pcall:true);
  rdef "error_reply" (fun args ->
    let t = lua_table_new () in
    lua_table_set t (VStr "err")
      (VStr (match args with
             | v :: _ -> lua_value_to_string v | [] -> ""));
    [t]);
  rdef "status_reply" (fun args ->
    let t = lua_table_new () in
    lua_table_set t (VStr "ok")
      (VStr (match args with
             | v :: _ -> lua_value_to_string v | [] -> ""));
    [t]);
  rdef "register_function" (fun args -> register args; []);
  rdef "log" (fun _ -> []);
  rdef "replicate_commands" (fun _ -> [VBool true]);
  rdef "set_repl" (fun _ -> [VBool true]);
  lua_table_set redis (VStr "LOG_DEBUG") (VNum 0.);
  lua_table_set redis (VStr "LOG_VERBOSE") (VNum 1.);
  lua_table_set redis (VStr "LOG_NOTICE") (VNum 2.);
  lua_table_set redis (VStr "LOG_WARNING") (VNum 3.);
  lua_table_set redis (VStr "REPL_ALL") (VNum 3.);
  lua_table_set redis (VStr "REPL_AOF") (VNum 1.);
  lua_table_set redis (VStr "REPL_SLAVE") (VNum 2.);
  lua_table_set redis (VStr "REPL_NONE") (VNum 0.);
  def "redis" redis;
  def "register_function" (VFunc (fun args -> register args; []));
  def "string" (lua_string_lib ());
  let math = lua_table_new () in
  let mdef name f = lua_table_set math (VStr name) (VFunc f) in
  let mnum name f =
    mdef name (fun args ->
      match args with
      | v :: _ ->
        (match lua_to_number v with
         | Some x -> [VNum (f x)]
         | None -> raise (Lua_error "ERR bad argument to math function"))
      | [] -> raise (Lua_error "ERR bad argument to math function")) in
  mnum "floor" floor; mnum "ceil" ceil; mnum "abs" abs_float;
  mnum "sqrt" sqrt; mnum "exp" exp; mnum "log" log;
  mnum "sin" sin; mnum "cos" cos; mnum "tan" tan;
  mnum "asin" asin; mnum "acos" acos; mnum "atan" atan;
  mdef "max" (fun args ->
    [VNum (List.fold_left (fun acc v ->
       match lua_to_number v with
       | Some f -> max acc f | None -> acc) neg_infinity args)]);
  mdef "min" (fun args ->
    [VNum (List.fold_left (fun acc v ->
       match lua_to_number v with
       | Some f -> min acc f | None -> acc) infinity args)]);
  mdef "fmod" (fun args ->
    match args with
    | a :: b :: _ ->
      (match lua_to_number a, lua_to_number b with
       | Some x, Some y -> [VNum (mod_float x y)]
       | _ -> raise (Lua_error "ERR bad argument to 'fmod'"))
    | _ -> raise (Lua_error "ERR bad argument to 'fmod'"));
  mdef "modf" (fun args ->
    match args with
    | v :: _ ->
      (match lua_to_number v with
       | Some f ->
         let i = if f >= 0. then floor f else ceil f in
         [VNum i; VNum (f -. i)]
       | None -> raise (Lua_error "ERR bad argument to 'modf'"))
    | [] -> raise (Lua_error "ERR bad argument to 'modf'"));
  mdef "random" (fun args ->
    match args with
    | [] -> [VNum (Random.float 1.)]
    | [v] ->
      (match lua_to_number v with
       | Some f when f >= 1. ->
         [VNum (float_of_int (1 + Random.int (int_of_float f)))]
       | _ -> raise (Lua_error "ERR bad argument to 'random'"))
    | a :: b :: _ ->
      (match lua_to_number a, lua_to_number b with
       | Some lo, Some hi when hi >= lo ->
         [VNum (float_of_int
                  (int_of_float lo
                   + Random.int (int_of_float hi - int_of_float lo + 1)))]
       | _ -> raise (Lua_error "ERR bad argument to 'random'")));
  lua_table_set math (VStr "pi") (VNum (4. *. atan 1.));
  lua_table_set math (VStr "huge") (VNum infinity);
  def "math" math;
  let table_lib = lua_table_new () in
  let tdef name f = lua_table_set table_lib (VStr name) (VFunc f) in
  tdef "insert" (fun args ->
    match args with
    | (VTable _ as t) :: [v] ->
      lua_table_set t (VNum (float_of_int (lua_table_length t + 1))) v;
      []
    | (VTable _ as t) :: pos :: [v] ->
      let len = lua_table_length t in
      let pos = match lua_to_number pos with
        | Some f -> int_of_float f | None -> len + 1 in
      for i = len downto pos do
        lua_table_set t (VNum (float_of_int (i + 1)))
          (lua_table_get t (VNum (float_of_int i)))
      done;
      lua_table_set t (VNum (float_of_int pos)) v;
      []
    | _ -> raise (Lua_error "ERR bad argument to 'insert'"));
  tdef "remove" (fun args ->
    match args with
    | (VTable _ as t) :: rest ->
      let len = lua_table_length t in
      let pos = match rest with
        | v :: _ -> (match lua_to_number v with
                     | Some f -> int_of_float f | None -> len)
        | [] -> len in
      if pos < 1 || pos > len then [VNil]
      else begin
        let removed = lua_table_get t (VNum (float_of_int pos)) in
        for i = pos to len - 1 do
          lua_table_set t (VNum (float_of_int i))
            (lua_table_get t (VNum (float_of_int (i + 1))))
        done;
        lua_table_set t (VNum (float_of_int len)) VNil;
        [removed]
      end
    | _ -> raise (Lua_error "ERR bad argument to 'remove'"));
  tdef "concat" (fun args ->
    match args with
    | (VTable _ as t) :: rest ->
      let sep = match rest with
        | v :: _ -> (match lua_to_string v with Some s -> s | None -> "")
        | [] -> "" in
      let len = lua_table_length t in
      let parts =
        List.init len (fun i ->
          lua_value_to_string
            (lua_table_get t (VNum (float_of_int (i + 1))))) in
      [VStr (String.concat sep parts)]
    | _ -> raise (Lua_error "ERR bad argument to 'concat'"));
  tdef "sort" (fun args ->
    match args with
    | (VTable _ as t) :: rest ->
      let len = lua_table_length t in
      let items =
        List.init len (fun i ->
          lua_table_get t (VNum (float_of_int (i + 1)))) in
      let cmp =
        match rest with
        | VFunc g :: _ ->
          fun a b -> (match g [a; b] with
                      | v :: _ -> lua_truthy v | [] -> false)
        | _ -> fun a b -> lua_compare "<" a b in
      let sorted = List.sort (fun a b ->
        if cmp a b then -1 else if cmp b a then 1 else 0) items in
      List.iteri (fun i v ->
        lua_table_set t (VNum (float_of_int (i + 1))) v) sorted;
      []
    | _ -> raise (Lua_error "ERR bad argument to 'sort'"));
  tdef "pack" (fun args ->
    let t = lua_array_of_list args in
    lua_table_set t (VStr "n") (VNum (float_of_int (List.length args)));
    [t]);
  let unpack_fn args =
    match args with
    | (VTable _ as t) :: rest ->
      let len = lua_table_length t in
      let i = match rest with
        | v :: _ -> (match lua_to_number v with
                     | Some f -> int_of_float f | None -> 1)
        | [] -> 1 in
      let j = match rest with
        | _ :: v :: _ -> (match lua_to_number v with
                          | Some f -> int_of_float f | None -> len)
        | _ -> len in
      let rec go k acc =
        if k > j then List.rev acc
        else go (k + 1)
               (lua_table_get t (VNum (float_of_int k)) :: acc) in
      go i []
    | _ -> raise (Lua_error "ERR bad argument to 'unpack'") in
  tdef "unpack" unpack_fn;
  def "table" table_lib;
  def "unpack" (VFunc unpack_fn);
  def "tonumber" (VFunc (fun args ->
    match args with
    | v :: rest ->
      (match rest, v with
       | b :: _, VStr s ->
         (match lua_to_number b with
          | Some base ->
            let base = int_of_float base in
            if base < 2 || base > 36 then
              raise (Lua_error "ERR bad argument to 'tonumber'");
            let digit c =
              if c >= '0' && c <= '9' then Char.code c - 48
              else if c >= 'a' && c <= 'z' then Char.code c - 87
              else if c >= 'A' && c <= 'Z' then Char.code c - 55
              else -1 in
            let s = String.trim s in
            let neg = String.length s > 0 && s.[0] = '-' in
            let body =
              if neg || (String.length s > 0 && s.[0] = '+')
              then String.sub s 1 (String.length s - 1) else s in
            let rec go i acc =
              if i >= String.length body then Some acc
              else
                let d = digit body.[i] in
                if d < 0 || d >= base then None
                else go (i + 1) (acc * base + d) in
            (match go 0 0 with
             | Some n when body <> "" ->
               [VNum (float_of_int (if neg then -n else n))]
             | _ -> [VNil])
          | None -> [VNil])
       | _ ->
         (match lua_to_number v with
          | Some f -> [VNum f] | None -> [VNil]))
    | [] -> [VNil]));
  def "tostring" (VFunc (fun args ->
    [VStr (match args with
           | v :: _ -> lua_value_to_string v | [] -> "nil")]));
  def "type" (VFunc (fun args ->
    [VStr (match args with
           | v :: _ -> lua_type_name v | [] -> "nil")]));
  def "print" (VFunc (fun _ -> []));
  def "error" (VFunc (fun args ->
    raise (Lua_error
             (match args with
              | v :: _ ->
                let msg = lua_value_to_string v in
                if String.length msg >= 4
                   && String.sub msg 0 4 = "ERR "
                then msg else "ERR " ^ msg
              | [] -> "ERR error"))));
  def "assert" (VFunc (fun args ->
    match args with
    | v :: _ when lua_truthy v -> args
    | _ :: msg :: _ ->
      raise (Lua_error ("ERR " ^ lua_value_to_string msg))
    | _ -> raise (Lua_error "ERR assertion failed!")));
  def "pcall" (VFunc (fun args ->
    match args with
    | VFunc g :: rest ->
      (try VBool true :: g rest
       with Lua_error e -> [VBool false; VStr e])
    | _ -> [VBool false; VStr "attempt to call a non-function value"]));
  def "select" (VFunc (fun args ->
    match args with
    | VStr "#" :: rest -> [VNum (float_of_int (List.length rest))]
    | v :: rest ->
      (match lua_to_number v with
       | Some f ->
         let idx = int_of_float f in
         let idx =
           if idx < 0 then List.length rest + idx + 1 else idx in
         let rec drop n = function
           | [] -> [] | _ :: r as xs -> if n <= 0 then xs else drop (n - 1) r in
         if idx < 1 then
           raise (Lua_error "ERR bad argument to 'select'")
         else drop (idx - 1) rest
       | None -> raise (Lua_error "ERR bad argument to 'select'"))
    | [] -> []));
  def "pairs" (VFunc (fun args ->
    match args with
    | (VTable tbl) :: _ ->
      let fields = tbl.lt_fields in
      let iter =
        VFunc (fun iargs ->
          let control = match iargs with
            | _ :: c :: _ -> c | _ -> VNil in
          let rec next_from = function
            | [] -> []
            | (k, v) :: _ when control = VNil -> [k; v]
            | (k, _) :: ((k2, v2) :: _ as rest) ->
              if lua_key_eq k control then [k2; v2]
              else next_from rest
            | [_] -> [] in
          next_from fields) in
      [iter; VTable tbl; VNil]
    | _ -> raise (Lua_error "ERR bad argument to 'pairs'")));
  def "ipairs" (VFunc (fun args ->
    match args with
    | (VTable _ as t) :: _ ->
      let iter =
        VFunc (fun iargs ->
          let control = match iargs with
            | _ :: VNum f :: _ -> int_of_float f | _ -> 0 in
          let v = lua_table_get t (VNum (float_of_int (control + 1))) in
          if v = VNil then []
          else [VNum (float_of_int (control + 1)); v]) in
      [iter; t; VNum 0.]
    | _ -> raise (Lua_error "ERR bad argument to 'ipairs'")));
  def "next" (VFunc (fun args ->
    match args with
    | (VTable tbl) :: rest ->
      let control = match rest with v :: _ -> v | [] -> VNil in
      let rec go = function
        | [] -> [VNil]
        | (k, v) :: _ when control = VNil -> [k; v]
        | (k, _) :: ((k2, v2) :: _ as r) ->
          if lua_key_eq k control then [k2; v2] else go r
        | [_] -> [VNil] in
      go tbl.lt_fields
    | _ -> raise (Lua_error "ERR bad argument to 'next'")));
  def "rawget" (VFunc (fun args ->
    match args with
    | (VTable _ as t) :: k :: _ -> [lua_table_get t k]
    | _ -> [VNil]));
  def "rawset" (VFunc (fun args ->
    match args with
    | (VTable _ as t) :: k :: v :: _ -> lua_table_set t k v; [t]
    | _ -> raise (Lua_error "ERR bad argument to 'rawset'")));
  def "rawequal" (VFunc (fun args ->
    match args with
    | a :: b :: _ -> [VBool (lua_key_eq a b)]
    | _ -> [VBool false]));
  def "setmetatable" (VFunc (fun args ->
    match args with t :: _ -> [t] | [] -> [VNil]));
  def "getmetatable" (VFunc (fun _ -> [VNil]));
  def "_VERSION" (VStr "Lua 5.1");
  let os_lib = lua_table_new () in
  lua_table_set os_lib (VStr "time")
    (VFunc (fun _ -> [VNum (floor (Unix.gettimeofday ()))]));
  lua_table_set os_lib (VStr "clock")
    (VFunc (fun _ -> [VNum (Unix.gettimeofday ())]));
  def "os" os_lib;
  lua_table_set globals (VStr "_G") globals;
  [("_G", ref globals)]
(* Captured callbacks per library code, so top-level code runs once
   per distinct library payload (as FUNCTION LOAD would run it). *)
let lua_lib_cache : (string, (string * lua_val) list) Hashtbl.t =
  Hashtbl.create 8
let lua_library_functions lib =
  match Hashtbl.find_opt lua_lib_cache lib.fl_code with
  | Some fns -> fns
  | None ->
    let captured = ref [] in
    let register args =
      match args with
      | [VStr name; (VFunc _ as fn)] ->
        captured := (name, fn) :: !captured
      | [(VTable _ as t)] ->
        (match lua_table_get t (VStr "function_name"),
               lua_table_get t (VStr "callback") with
         | VStr name, (VFunc _ as fn) ->
           captured := (name, fn) :: !captured
         | _ ->
           raise (Lua_error
                    "ERR register_function table form requires function_name and callback"))
      | _ ->
        raise (Lua_error
                 "ERR register_function requires a name and a callback") in
    let env = lua_base_env register in
    let saved_readonly = !lua_readonly in
    lua_readonly := false;
    (try
       let body = lua_parse (lua_lex lib.fl_code) in
       (try lua_exec_block env body
        with Lua_return _ -> ())
     with e -> lua_readonly := saved_readonly; raise e);
    lua_readonly := saved_readonly;
    let fns = List.rev !captured in
    Hashtbl.replace lua_lib_cache lib.fl_code fns;
    fns
let fcall_command ~readonly args =
  let cmd_name = if readonly then "fcall_ro" else "fcall" in
  match args with
  | fname :: numkeys_s :: rest ->
    (match int_of_string_opt numkeys_s with
     | None -> Resp.Error "ERR value is not an integer or out of range"
     | Some numkeys ->
       if numkeys < 0 || numkeys > List.length rest then
         Resp.Error
           "ERR Number of keys can't be greater than number of args"
       else
         let rec split n acc = function
           | xs when n <= 0 -> (List.rev acc, xs)
           | x :: r -> split (n - 1) (x :: acc) r
           | [] -> (List.rev acc, []) in
         let (keys, argv) = split numkeys [] rest in
         let found =
           Hashtbl.fold (fun _ lib acc ->
             match acc with
             | Some _ -> acc
             | None ->
               (match List.find_opt (fun (n, _, _) -> n = fname)
                        lib.fl_functions with
                | Some (_, flags, _) -> Some (lib, flags)
                | None -> None))
             fn_libraries None in
         (match found with
          | None -> Resp.Error "ERR Function not found"
          | Some (lib, flags) ->
            let no_writes = List.mem "no-writes" flags in
            if readonly && not no_writes then
              Resp.Error
                "ERR Can not execute a function with write flag using fcall_ro"
            else
              let saved_readonly = !lua_readonly in
              let saved_steps = !lua_steps in
              if saved_steps = 0 then lua_steps := 0;
              lua_readonly := saved_readonly || readonly || no_writes;
              let saved_running = !running_function in
              let killed = ref false in
              running_function :=
                Some { rf_name = fname;
                       rf_command =
                         (if readonly then "FCALL_RO" else "FCALL")
                         :: args;
                       rf_started = Unix.gettimeofday ();
                       rf_kind = "function";
                       rf_writes = false; rf_kill = false;
                       rf_kill_msg =
                         "ERR Script killed by user with FUNCTION KILL" };
              let result =
                try
                  let fns = lua_library_functions lib in
                  (match List.assoc_opt fname fns with
                   | Some (VFunc fn) ->
                     let keys_t =
                       lua_array_of_list (List.map (fun k -> VStr k) keys) in
                     let args_t =
                       lua_array_of_list (List.map (fun a -> VStr a) argv) in
                     (match fn [keys_t; args_t] with
                      | v :: _ -> lua_val_to_resp v
                      | [] -> Resp.Bulk None)
                   | _ -> Resp.Error "ERR Function not found")
                with
                | Lua_killed ->
                  killed := true;
                  Resp.Error
                    (match !running_function with
                     | Some rf -> rf.rf_kill_msg
                     | None ->
                       "ERR Script killed by user with FUNCTION KILL")
                | Lua_error e -> Resp.Error e
                | Lua_break -> Resp.Error "ERR break outside a loop"
                | Stack_overflow ->
                  Resp.Error "ERR script exceeded the instruction budget" in
              let inner_writes, inner_msg =
                match !running_function with
                | Some rf -> (rf.rf_writes, rf.rf_kill_msg)
                | None ->
                  (false, "ERR Script killed by user with FUNCTION KILL") in
              running_function := saved_running;
              (* A kill aimed at a nested function terminates the
                 enclosing execution too, and writes it performed
                 count against the enclosing function. *)
              (match saved_running with
               | Some rf ->
                 if !killed then begin
                   rf.rf_kill <- true; rf.rf_kill_msg <- inner_msg
                 end;
                 if inner_writes then rf.rf_writes <- true
               | None -> ());
              lua_readonly := saved_readonly;
              if saved_steps = 0 then lua_steps := 0;
              result))
  | _ ->
    Resp.Error (Printf.sprintf
                  "ERR wrong number of arguments for '%s' command"
                  cmd_name)

let script_cache : (string,string) Hashtbl.t = Hashtbl.create 16
let sha1_hex s =
  let ml = String.length s in
  let padded = Bytes.make (((ml + 9 + 63) / 64) * 64) '\x00' in
  Bytes.blit_string s 0 padded 0 ml; Bytes.set padded ml '\x80';
  let bits = Int64.mul (Int64.of_int ml) 8L in
  for i=0 to 7 do Bytes.set padded (Bytes.length padded-1-i) (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical bits (i*8)) 0xffL))) done;
  let h = Array.of_list [0x67452301l;0xEFCDAB89l;0x98BADCFEl;0x10325476l;0xC3D2E1F0l] in
  let rol x n = Int32.logor (Int32.shift_left x n) (Int32.shift_right_logical x (32-n)) in
  for chunk=0 to Bytes.length padded/64-1 do
    let w = Array.make 80 0l in
    for i=0 to 15 do let o=chunk*64+i*4 in w.(i)<-Int32.of_int ((Char.code (Bytes.get padded o) lsl 24) lor (Char.code (Bytes.get padded (o+1)) lsl 16) lor (Char.code (Bytes.get padded (o+2)) lsl 8) lor Char.code (Bytes.get padded (o+3))) done;
    for i=16 to 79 do w.(i)<-rol (Int32.logxor (Int32.logxor w.(i-3) w.(i-8)) (Int32.logxor w.(i-14) w.(i-16))) 1 done;
    let a=ref h.(0) and b=ref h.(1) and c=ref h.(2) and d=ref h.(3) and e=ref h.(4) in
    for i=0 to 79 do
      let (f,k)=if i<20 then (Int32.logor (Int32.logand !b !c) (Int32.logand (Int32.lognot !b) !d),0x5A827999l) else if i<40 then (Int32.logxor (Int32.logxor !b !c) !d,0x6ED9EBA1l) else if i<60 then (Int32.logor (Int32.logor (Int32.logand !b !c) (Int32.logand !b !d)) (Int32.logand !c !d),0x8F1BBCDCl) else (Int32.logxor (Int32.logxor !b !c) !d,0xCA62C1D6l) in
      let tmp=Int32.add (Int32.add (Int32.add (Int32.add (rol !a 5) f) !e) k) w.(i) in
      e:=!d; d:=!c; c:=rol !b 30; b:=!a; a:=tmp
    done;
    h.(0)<-Int32.add h.(0) !a; h.(1)<-Int32.add h.(1) !b; h.(2)<-Int32.add h.(2) !c; h.(3)<-Int32.add h.(3) !d; h.(4)<-Int32.add h.(4) !e
  done;
  String.concat "" (Array.to_list (Array.map (Printf.sprintf "%08lx") h))
(* Dataset snapshot for SCRIPT DEBUG YES (forked-child semantics):
   deep-copy every table a script can mutate, restore afterwards so
   writes made by a debugged script never reach the real dataset.
   The script cache and function registry are included: a LOAD/EVAL
   inside the forked child is invisible to the parent in Redis. *)
let dataset_snapshot () =
  let copy_inner h = Hashtbl.fold (fun k v acc -> Hashtbl.replace acc k (Hashtbl.copy v); acc) h (Hashtbl.create 64) in
  let copy_ref h = Hashtbl.fold (fun k v acc -> Hashtbl.replace acc k (ref !v); acc) h (Hashtbl.create 64) in
  (Hashtbl.copy tbl, copy_inner hashes, copy_ref lists, copy_inner sets,
   copy_inner zsets, copy_inner hlls, copy_ref streams, copy_ref stream_meta,
   copy_ref groups, Hashtbl.copy pel_meta, Hashtbl.copy group_last,
   Hashtbl.copy group_entries_read, Hashtbl.copy consumers,
   Hashtbl.copy expiry, Hashtbl.copy hexpiry, Hashtbl.copy key_access,
   Hashtbl.copy key_freq, Hashtbl.copy script_cache, Hashtbl.copy fn_libraries)
let dataset_restore (tbl', hashes', lists', sets', zsets', hlls', streams',
                     stream_meta', groups', pel_meta', group_last',
                     group_entries_read', consumers', expiry', hexpiry',
                     key_access', key_freq', script_cache', fn_libraries') =
  let refill dst src = Hashtbl.clear dst; Hashtbl.iter (Hashtbl.replace dst) src in
  refill tbl tbl'; refill hashes hashes'; refill lists lists';
  refill sets sets'; refill zsets zsets'; refill hlls hlls';
  refill streams streams'; refill stream_meta stream_meta';
  refill groups groups'; refill pel_meta pel_meta';
  refill group_last group_last'; refill group_entries_read group_entries_read';
  refill consumers consumers'; refill expiry expiry'; refill hexpiry hexpiry';
  refill key_access key_access'; refill key_freq key_freq';
  refill script_cache script_cache'; refill fn_libraries fn_libraries'
let eval_script ?(command = ["EVAL"]) script keys argv =
  (* SCRIPT DEBUG YES: run against a forked copy of the dataset and
     discard it afterwards; SYNC/NO run against the real dataset. *)
  let debug_snapshot =
    if !global_script_debug = "YES" then Some (dataset_snapshot ()) else None in
  Hashtbl.replace script_cache (sha1_hex script) script;
  (* Register as the running script so SCRIPT KILL can terminate it
     (NOTBUSY when idle, UNKILLABLE after a write), mirroring
     FUNCTION KILL for FCALL.  Nested scripts/functions save and
     restore the enclosing record; a kill or write inside
     propagates back out. *)
  let saved_running = !running_function in
  let killed = ref false in
  running_function :=
    Some { rf_name = sha1_hex script;
           rf_command = command;
           rf_started = Unix.gettimeofday ();
           rf_kind = "script";
           rf_writes = false; rf_kill = false;
           rf_kill_msg = "ERR Script killed by user with SCRIPT KILL" };
  let result =
    try
      let env = lua_base_env (fun _ -> ()) in
      (* KEYS/ARGV as globals via env head table *)
      (match env with (_,r)::_ -> (match !r with VTable t -> t.lt_fields <- (VStr "KEYS", lua_array_of_list (List.map (fun k->VStr k) keys)) :: (VStr "ARGV", lua_array_of_list (List.map (fun a->VStr a) argv)) :: t.lt_fields | _ -> ()) | [] -> ());
      let body = lua_parse (lua_lex script) in
      (try lua_exec_block env body; Resp.Bulk None with Lua_return vs -> (match vs with v::_ -> lua_val_to_resp v | [] -> Resp.Bulk None))
    with
    | Lua_killed ->
      killed := true;
      Resp.Error
        (match !running_function with
         | Some rf -> rf.rf_kill_msg
         | None -> "ERR Script killed by user with SCRIPT KILL")
    | Lua_error e -> Resp.Error e
    | Stack_overflow ->
      Resp.Error "ERR script exceeded the instruction budget" in
  let inner_writes, inner_msg =
    match !running_function with
    | Some rf -> (rf.rf_writes, rf.rf_kill_msg)
    | None -> (false, "ERR Script killed by user with SCRIPT KILL") in
  running_function := saved_running;
  (match saved_running with
   | Some rf ->
     if !killed then begin
       rf.rf_kill <- true; rf.rf_kill_msg <- inner_msg
     end;
     if inner_writes then rf.rf_writes <- true
   | None -> ());
  (match debug_snapshot with Some snap -> dataset_restore snap | None -> ());
  result
let eval_command ~sha ?(readonly=false) args =
  match args with
  | script :: numkeys_s :: rest ->
    (match int_of_string_opt numkeys_s with None -> Resp.Error "ERR value is not an integer or out of range" | Some numkeys ->
      if numkeys < 0 || numkeys > List.length rest then Resp.Error "ERR Number of keys can't be greater than number of args"
      else let rec split n acc = function xs when n<=0 -> (List.rev acc, xs) | x::r -> split (n-1) (x::acc) r | [] -> (List.rev acc, []) in
      let (keys, argv) = split numkeys [] rest in
      if sha then (match Hashtbl.find_opt script_cache (String.lowercase_ascii script) with None -> Resp.Error "NOSCRIPT No matching script. Please use EVAL." | Some s -> (let saved = !lua_readonly in lua_readonly := saved || readonly; let r = eval_script ~command:((if readonly then "EVALSHA_RO" else "EVALSHA") :: args) s keys argv in lua_readonly := saved; r))
      else (let saved = !lua_readonly in lua_readonly := saved || readonly; let r = eval_script ~command:((if readonly then "EVAL_RO" else "EVAL") :: args) script keys argv in lua_readonly := saved; r))
  | _ -> Resp.Error "ERR wrong number of arguments for 'eval' command"
(* Real command table: every entry names a command actually dispatched
   by exec_main/pubsub_exec/exec_conn below (extracted from the dispatch
   patterns, not copied from upstream Redis), with its arity, flags,
   key positions, group and summary.  COMMAND/COUNT/LIST/INFO/DOCS all
   read this one table so they cannot disagree with each other. *)
type command_info = { ci_name : string; ci_arity : int;
  ci_flags : string list; ci_first : int; ci_last : int; ci_step : int;
  ci_group : string; ci_summary : string }
let command_table : command_info list = [
  { ci_name = "acl"; ci_arity = -2; ci_flags = ["admin"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "A container for Access Control List commands" };
  { ci_name = "append"; ci_arity = 3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Append a value to the value of a key" };
  { ci_name = "auth"; ci_arity = -2; ci_flags = ["fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "connection"; ci_summary = "Authenticate to the server" };
  { ci_name = "bgsave"; ci_arity = -1; ci_flags = ["admin"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Asynchronously save the dataset to disk" };
  { ci_name = "bitcount"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "bitmap"; ci_summary = "Count set bits in a string" };
  { ci_name = "bitfield"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "bitmap"; ci_summary = "Perform arbitrary bitfield integer operations on strings" };
  { ci_name = "bitfield_ro"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "bitmap"; ci_summary = "Perform arbitrary bitfield integer read operations on strings" };
  { ci_name = "bitop"; ci_arity = -4; ci_flags = ["write"]; ci_first = 2; ci_last = -1; ci_step = 1; ci_group = "bitmap"; ci_summary = "Perform bitwise operations between strings" };
  { ci_name = "bitpos"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "bitmap"; ci_summary = "Find first bit set or clear in a string" };
  { ci_name = "bzmpop"; ci_arity = -5; ci_flags = ["write"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "sorted-set"; ci_summary = "Remove and return members with scores in a sorted set, or block until one is available" };
  { ci_name = "client"; ci_arity = -2; ci_flags = ["admin"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "connection"; ci_summary = "A container for client connection commands" };
  { ci_name = "command"; ci_arity = -1; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "A container for server command details commands" };
  { ci_name = "config"; ci_arity = -2; ci_flags = ["admin"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "A container for server configuration commands" };
  { ci_name = "copy"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 2; ci_step = 1; ci_group = "generic"; ci_summary = "Copy the value of a key to a new key" };
  { ci_name = "dbsize"; ci_arity = 1; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Return the number of keys in the selected database" };
  { ci_name = "decr"; ci_arity = 2; ci_flags = ["write"; "fast"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Decrement the integer value of a key by one" };
  { ci_name = "decrby"; ci_arity = 3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Decrement the integer value of a key by a number" };
  { ci_name = "del"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "generic"; ci_summary = "Delete one or more keys" };
  { ci_name = "discard"; ci_arity = 1; ci_flags = ["transaction"; "fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "transactions"; ci_summary = "Discard all commands issued after MULTI" };
  { ci_name = "dump"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Return a serialized version of the value stored at the specified key" };
  { ci_name = "echo"; ci_arity = 2; ci_flags = ["readonly"; "fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "connection"; ci_summary = "Echo the given string" };
  { ci_name = "eval"; ci_arity = -3; ci_flags = ["scripting"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "scripting"; ci_summary = "Execute a Lua script server side" };
  { ci_name = "evalsha"; ci_arity = -3; ci_flags = ["scripting"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "scripting"; ci_summary = "Execute a Lua script server side by its SHA1 digest" };
  { ci_name = "evalsha_ro"; ci_arity = -3; ci_flags = ["readonly"; "scripting"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "scripting"; ci_summary = "Execute a read-only Lua script server side by its SHA1 digest" };
  { ci_name = "eval_ro"; ci_arity = -3; ci_flags = ["readonly"; "scripting"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "scripting"; ci_summary = "Execute a read-only Lua script server side" };
  { ci_name = "exec"; ci_arity = 1; ci_flags = ["transaction"; "fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "transactions"; ci_summary = "Execute all commands issued after MULTI" };
  { ci_name = "exists"; ci_arity = -2; ci_flags = ["readonly"; "fast"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "generic"; ci_summary = "Determine if one or more keys exist" };
  { ci_name = "expire"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Set a key's time to live in seconds" };
  { ci_name = "expireat"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Set the expiration for a key as a UNIX timestamp" };
  { ci_name = "expiretime"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Get the expiration Unix timestamp for a key" };
  { ci_name = "fcall"; ci_arity = -3; ci_flags = ["scripting"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "scripting"; ci_summary = "Invoke a function" };
  { ci_name = "fcall_ro"; ci_arity = -3; ci_flags = ["readonly"; "scripting"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "scripting"; ci_summary = "Invoke a read-only function" };
  { ci_name = "flushall"; ci_arity = -1; ci_flags = ["admin"; "dangerous"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Remove all keys from all databases" };
  { ci_name = "flushdb"; ci_arity = -1; ci_flags = ["admin"; "dangerous"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Remove all keys from the current database" };
  { ci_name = "function"; ci_arity = -2; ci_flags = ["admin"; "scripting"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "scripting"; ci_summary = "A container for function commands" };
  { ci_name = "geoadd"; ci_arity = -5; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "geo"; ci_summary = "Add one or more geospatial items in the geospatial index represented using a sorted set" };
  { ci_name = "geodist"; ci_arity = -4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "geo"; ci_summary = "Return the distance between two members of a geospatial index" };
  { ci_name = "geohash"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "geo"; ci_summary = "Return members from a geospatial index as geohash strings" };
  { ci_name = "geopos"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "geo"; ci_summary = "Return longitude and latitude of members of a geospatial index" };
  { ci_name = "geosearch"; ci_arity = -6; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "geo"; ci_summary = "Query a sorted set representing a geospatial index to fetch members matching a given shape" };
  { ci_name = "get"; ci_arity = 2; ci_flags = ["readonly"; "fast"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Get the value of a key" };
  { ci_name = "getbit"; ci_arity = 3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "bitmap"; ci_summary = "Returns the bit value at offset in the string value stored at key" };
  { ci_name = "getdel"; ci_arity = 2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Get the value of a key and delete the key" };
  { ci_name = "getex"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Get the value of a key and optionally set its expiration" };
  { ci_name = "getrange"; ci_arity = 4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Get a substring of the string stored at a key" };
  { ci_name = "getset"; ci_arity = 3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Set the string value of a key and return its old value" };
  { ci_name = "hdel"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Delete one or more hash fields" };
  { ci_name = "hello"; ci_arity = -1; ci_flags = ["fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "connection"; ci_summary = "Handshake with Redis" };
  { ci_name = "hexists"; ci_arity = 3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Determine if a hash field exists" };
  { ci_name = "hexpire"; ci_arity = -4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Set expiration time in seconds for hash field(s)" };
  { ci_name = "hexpireat"; ci_arity = -4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Set expiration time as Unix timestamp for hash field(s)" };
  { ci_name = "hexpiretime"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get the expiration Unix timestamp for hash field(s)" };
  { ci_name = "hget"; ci_arity = 3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get the value of a hash field" };
  { ci_name = "hgetall"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get all the fields and values in a hash" };
  { ci_name = "hgetdel"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get and delete the value of one or more hash fields" };
  { ci_name = "hgetex"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get the value of one or more hash fields and optionally set expiration" };
  { ci_name = "hincrby"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Increment the integer value of a hash field by the given number" };
  { ci_name = "hincrbyfloat"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Increment the float value of a hash field by the given amount" };
  { ci_name = "hkeys"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get all the fields in a hash" };
  { ci_name = "hlen"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get the number of fields in a hash" };
  { ci_name = "hmget"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get the values of all the given hash fields" };
  { ci_name = "hpersist"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Remove expiration for hash field(s)" };
  { ci_name = "hpexpire"; ci_arity = -4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Set expiration time in milliseconds for hash field(s)" };
  { ci_name = "hpexpireat"; ci_arity = -4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Set expiration time as Unix timestamp in milliseconds for hash field(s)" };
  { ci_name = "hpexpiretime"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get the expiration Unix timestamp in milliseconds for hash field(s)" };
  { ci_name = "hpttl"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get the time to live in milliseconds for hash field(s)" };
  { ci_name = "hrandfield"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Return one or multiple random fields from a hash" };
  { ci_name = "hscan"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Incrementally iterate hash fields and associated values" };
  { ci_name = "hset"; ci_arity = -4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Set the string value of a hash field" };
  { ci_name = "hsetex"; ci_arity = -4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Set the string value of a hash field and optionally set expiration" };
  { ci_name = "hsetnx"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Set the value of a hash field, only if the field does not exist" };
  { ci_name = "httl"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get the time to live in seconds for hash field(s)" };
  { ci_name = "hvals"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hash"; ci_summary = "Get all the values in a hash" };
  { ci_name = "incr"; ci_arity = 2; ci_flags = ["write"; "fast"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Increment the integer value of a key by one" };
  { ci_name = "incrby"; ci_arity = 3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Increment the integer value of a key by the given amount" };
  { ci_name = "incrbyfloat"; ci_arity = 3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Increment the float value of a key by the given amount" };
  { ci_name = "info"; ci_arity = -1; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Get information and statistics about the server" };
  { ci_name = "keys"; ci_arity = 2; ci_flags = ["readonly"; "dangerous"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Find all keys matching the given pattern" };
  { ci_name = "lastsave"; ci_arity = 1; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Get the UNIX time stamp of the last successful save to disk" };
  { ci_name = "lcs"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 2; ci_step = 1; ci_group = "string"; ci_summary = "Find the longest common subsequence between two strings" };
  { ci_name = "lindex"; ci_arity = 3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Get an element from a list by its index" };
  { ci_name = "linsert"; ci_arity = 5; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Insert an element before or after another element in a list" };
  { ci_name = "llen"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Get the length of a list" };
  { ci_name = "lmove"; ci_arity = 5; ci_flags = ["write"]; ci_first = 1; ci_last = 2; ci_step = 1; ci_group = "list"; ci_summary = "Pop an element from a list, push it to another list and return it" };
  { ci_name = "lmpop"; ci_arity = -4; ci_flags = ["write"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "list"; ci_summary = "Pop multiple elements from a list" };
  { ci_name = "lpop"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Remove and get the first elements in a list" };
  { ci_name = "lpos"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Return the index of matching elements in a list" };
  { ci_name = "lpush"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Prepend one or multiple elements to a list" };
  { ci_name = "lpushx"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Prepend an element to a list, only if the list exists" };
  { ci_name = "lrange"; ci_arity = 4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Get a range of elements from a list" };
  { ci_name = "lrem"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Remove elements from a list" };
  { ci_name = "lset"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Set the value of an element in a list by its index" };
  { ci_name = "ltrim"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Trim a list to the specified range" };
  { ci_name = "memory"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 2; ci_last = 2; ci_step = 1; ci_group = "server"; ci_summary = "A container for memory diagnostics commands" };
  { ci_name = "mget"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "string"; ci_summary = "Get the values of all the given keys" };
  { ci_name = "move"; ci_arity = 3; ci_flags = ["write"; "fast"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Move a key to another database" };
  { ci_name = "mset"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = -1; ci_step = 2; ci_group = "string"; ci_summary = "Set multiple keys to multiple values" };
  { ci_name = "msetnx"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = -1; ci_step = 2; ci_group = "string"; ci_summary = "Set multiple keys to multiple values, only if none of the keys exist" };
  { ci_name = "multi"; ci_arity = 1; ci_flags = ["transaction"; "fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "transactions"; ci_summary = "Mark the start of a transaction block" };
  { ci_name = "object"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 2; ci_last = 2; ci_step = 1; ci_group = "server"; ci_summary = "A container for object introspection commands" };
  { ci_name = "persist"; ci_arity = 2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Remove the expiration from a key" };
  { ci_name = "pexpire"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Set a key's time to live in milliseconds" };
  { ci_name = "pexpireat"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Set the expiration for a key as a UNIX timestamp in milliseconds" };
  { ci_name = "pexpiretime"; ci_arity = 2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Get the expiration Unix timestamp in milliseconds for a key" };
  { ci_name = "pfadd"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "hyperloglog"; ci_summary = "Adds the specified elements to the specified HyperLogLog" };
  { ci_name = "pfcount"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "hyperloglog"; ci_summary = "Return the approximated cardinality of the set(s) observed by the HyperLogLog at key(s)" };
  { ci_name = "pfmerge"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "hyperloglog"; ci_summary = "Merge N different HyperLogLogs into a single one" };
  { ci_name = "ping"; ci_arity = -1; ci_flags = ["readonly"; "fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "connection"; ci_summary = "Ping the server" };
  { ci_name = "psetex"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Set the value and expiration in milliseconds of a key" };
  { ci_name = "psubscribe"; ci_arity = -2; ci_flags = ["pubsub"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "pubsub"; ci_summary = "Listen for messages published to channels matching the given patterns" };
  { ci_name = "pttl"; ci_arity = 2; ci_flags = ["readonly"; "fast"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Get the time to live for a key in milliseconds" };
  { ci_name = "publish"; ci_arity = 3; ci_flags = ["pubsub"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "pubsub"; ci_summary = "Post a message to a channel" };
  { ci_name = "pubsub"; ci_arity = -2; ci_flags = ["pubsub"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "pubsub"; ci_summary = "A container for Pub/Sub commands" };
  { ci_name = "punsubscribe"; ci_arity = -1; ci_flags = ["pubsub"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "pubsub"; ci_summary = "Stop listening for messages posted to channels matching the given patterns" };
  { ci_name = "quit"; ci_arity = 1; ci_flags = ["fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "connection"; ci_summary = "Close the connection" };
  { ci_name = "randomkey"; ci_arity = 1; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Return a random key from the keyspace" };
  { ci_name = "rename"; ci_arity = 3; ci_flags = ["write"]; ci_first = 1; ci_last = 2; ci_step = 1; ci_group = "generic"; ci_summary = "Rename a key" };
  { ci_name = "renamenx"; ci_arity = 3; ci_flags = ["write"]; ci_first = 1; ci_last = 2; ci_step = 1; ci_group = "generic"; ci_summary = "Rename a key, only if the new key does not exist" };
  { ci_name = "reset"; ci_arity = 1; ci_flags = ["fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "connection"; ci_summary = "Reset the connection" };
  { ci_name = "restore"; ci_arity = -4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Create a key using the provided serialized value, previously obtained using DUMP" };
  { ci_name = "rpop"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Remove and get the last elements in a list" };
  { ci_name = "rpoplpush"; ci_arity = 3; ci_flags = ["write"]; ci_first = 1; ci_last = 2; ci_step = 1; ci_group = "list"; ci_summary = "Remove the last element in a list, prepend it to another list and return it" };
  { ci_name = "rpush"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Append one or multiple elements to a list" };
  { ci_name = "rpushx"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "list"; ci_summary = "Append an element to a list, only if the list exists" };
  { ci_name = "sadd"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Add one or more members to a set" };
  { ci_name = "scan"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Incrementally iterate the keys space" };
  { ci_name = "scard"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Get the number of members in a set" };
  { ci_name = "script"; ci_arity = -2; ci_flags = ["admin"; "scripting"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "scripting"; ci_summary = "A container for Lua scripting commands" };
  { ci_name = "sdiff"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "set"; ci_summary = "Subtract multiple sets" };
  { ci_name = "sdiffstore"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "set"; ci_summary = "Subtract multiple sets and store the resulting set in a key" };
  { ci_name = "select"; ci_arity = 2; ci_flags = ["fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "connection"; ci_summary = "Change the selected database for the current connection" };
  { ci_name = "set"; ci_arity = -3; ci_flags = ["write"; "fast"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Set the string value of a key" };
  { ci_name = "setbit"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "bitmap"; ci_summary = "Sets or clears the bit at offset in the string value stored at key" };
  { ci_name = "setex"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Set the value and expiration of a key" };
  { ci_name = "setnx"; ci_arity = 3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Set the value of a key, only if the key does not exist" };
  { ci_name = "setrange"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Overwrite part of a string at key starting at the specified offset" };
  { ci_name = "sinter"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "set"; ci_summary = "Intersect multiple sets" };
  { ci_name = "sintercard"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Return the number of members of the intersect of multiple sets" };
  { ci_name = "sinterstore"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "set"; ci_summary = "Intersect multiple sets and store the resulting set in a key" };
  { ci_name = "sismember"; ci_arity = 3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Determine if a given value is a member of a set" };
  { ci_name = "slowlog"; ci_arity = -2; ci_flags = ["admin"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "A container for slow log commands" };
  { ci_name = "smembers"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Get all the members in a set" };
  { ci_name = "smismember"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Returns the membership associated with the given elements for a set" };
  { ci_name = "smove"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 2; ci_step = 1; ci_group = "set"; ci_summary = "Move a member from one set to another" };
  { ci_name = "sort"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Sort the elements in a list, set or sorted set" };
  { ci_name = "sort_ro"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Sort the elements in a list, set or sorted set. Read-only variant of SORT" };
  { ci_name = "spop"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Remove and return one or multiple random members from a set" };
  { ci_name = "srandmember"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Get one or multiple random members from a set" };
  { ci_name = "srem"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Remove one or more members from a set" };
  { ci_name = "sscan"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "set"; ci_summary = "Incrementally iterate Set elements" };
  { ci_name = "strlen"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "string"; ci_summary = "Get the length of the value stored in a key" };
  { ci_name = "subscribe"; ci_arity = -2; ci_flags = ["pubsub"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "pubsub"; ci_summary = "Listen for messages published to the given channels" };
  { ci_name = "sunion"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "set"; ci_summary = "Add multiple sets" };
  { ci_name = "sunionstore"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "set"; ci_summary = "Add multiple sets and store the resulting set in a key" };
  { ci_name = "time"; ci_arity = 1; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "server"; ci_summary = "Return the current server time" };
  { ci_name = "touch"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "generic"; ci_summary = "Alters the last access time of a key(s)" };
  { ci_name = "ttl"; ci_arity = 2; ci_flags = ["readonly"; "fast"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Get the time to live for a key in seconds" };
  { ci_name = "type"; ci_arity = 2; ci_flags = ["readonly"; "fast"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "generic"; ci_summary = "Determine the type stored at key" };
  { ci_name = "unlink"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "generic"; ci_summary = "Delete a key asynchronously in another thread" };
  { ci_name = "unsubscribe"; ci_arity = -1; ci_flags = ["pubsub"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "pubsub"; ci_summary = "Stop listening for messages posted to the given channels" };
  { ci_name = "unwatch"; ci_arity = 1; ci_flags = ["transaction"; "fast"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "transactions"; ci_summary = "Forget about all watched keys" };
  { ci_name = "watch"; ci_arity = -2; ci_flags = ["transaction"; "fast"]; ci_first = 1; ci_last = -1; ci_step = 1; ci_group = "transactions"; ci_summary = "Watch the given keys to determine execution of the MULTI/EXEC block" };
  { ci_name = "xack"; ci_arity = -4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Marks a pending message as correctly processed" };
  { ci_name = "xadd"; ci_arity = -5; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Appends a new entry to a stream" };
  { ci_name = "xautoclaim"; ci_arity = -6; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Changes ownership of pending stream entries" };
  { ci_name = "xclaim"; ci_arity = -6; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Changes ownership of pending stream entries" };
  { ci_name = "xdel"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Removes the specified entries from a stream" };
  { ci_name = "xgroup"; ci_arity = -3; ci_flags = ["write"]; ci_first = 2; ci_last = 2; ci_step = 1; ci_group = "stream"; ci_summary = "A container for stream consumer group commands" };
  { ci_name = "xinfo"; ci_arity = -3; ci_flags = ["write"]; ci_first = 2; ci_last = 2; ci_step = 1; ci_group = "stream"; ci_summary = "A container for stream introspection commands" };
  { ci_name = "xlen"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Return the number of entries in a stream" };
  { ci_name = "xpending"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Return information and entries from a stream consumer group pending entries list" };
  { ci_name = "xrange"; ci_arity = -4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Return a range of entries in a stream" };
  { ci_name = "xread"; ci_arity = -4; ci_flags = ["write"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "stream"; ci_summary = "Return never seen entries in multiple streams" };
  { ci_name = "xreadgroup"; ci_arity = -6; ci_flags = ["write"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "stream"; ci_summary = "Return new entries in a stream using a consumer group" };
  { ci_name = "xrevrange"; ci_arity = -4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Return a range of entries in a stream in reverse order" };
  { ci_name = "xsetid"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Set a stream to a specific last delivered ID value" };
  { ci_name = "xtrim"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "stream"; ci_summary = "Trims the stream to a specific number of entries" };
  { ci_name = "zadd"; ci_arity = -4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Add one or more members to a sorted set, or update its score if it already exists" };
  { ci_name = "zcard"; ci_arity = 2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Get the number of members in a sorted set" };
  { ci_name = "zcount"; ci_arity = 4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Count the members in a sorted set with scores within the given values" };
  { ci_name = "zdiff"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "sorted-set"; ci_summary = "Subtract multiple sorted sets" };
  { ci_name = "zdiffstore"; ci_arity = -4; ci_flags = ["write"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "sorted-set"; ci_summary = "Subtract multiple sorted sets and store the resulting sorted set in a new key" };
  { ci_name = "zincrby"; ci_arity = 4; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Increment the score of a member in a sorted set" };
  { ci_name = "zinter"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "sorted-set"; ci_summary = "Intersect multiple sorted sets" };
  { ci_name = "zintercard"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "sorted-set"; ci_summary = "Return the number of members of the intersect of multiple sorted sets" };
  { ci_name = "zinterstore"; ci_arity = -4; ci_flags = ["write"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "sorted-set"; ci_summary = "Intersect multiple sorted sets and store the resulting sorted set in a new key" };
  { ci_name = "zlexcount"; ci_arity = 4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Count the number of members in a sorted set between a given lexicographical range" };
  { ci_name = "zmpop"; ci_arity = -4; ci_flags = ["write"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "sorted-set"; ci_summary = "Remove and return members with scores in a sorted set" };
  { ci_name = "zmscore"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Get the score associated with the given members in a sorted set" };
  { ci_name = "zpopmax"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Remove and return members with the highest scores in a sorted set" };
  { ci_name = "zpopmin"; ci_arity = -2; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Remove and return members with the lowest scores in a sorted set" };
  { ci_name = "zrandmember"; ci_arity = -2; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Get one or multiple random members from a sorted set" };
  { ci_name = "zrange"; ci_arity = -4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Return a range of members in a sorted set" };
  { ci_name = "zrangebylex"; ci_arity = -4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Return a range of members in a sorted set, by lexicographical range" };
  { ci_name = "zrangebyscore"; ci_arity = -4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Return a range of members in a sorted set, by score" };
  { ci_name = "zrangestore"; ci_arity = -5; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Store a range of members from sorted set into another key" };
  { ci_name = "zrank"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Determine the index of a member in a sorted set" };
  { ci_name = "zrem"; ci_arity = -3; ci_flags = ["write"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Remove one or more members from a sorted set" };
  { ci_name = "zrevrange"; ci_arity = -4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Return a range of members in a sorted set, by index, with scores ordered from high to low" };
  { ci_name = "zrevrangebylex"; ci_arity = -4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Return a range of members in a sorted set, by lexicographical range ordered from higher to lower strings" };
  { ci_name = "zrevrangebyscore"; ci_arity = -4; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Return a range of members in a sorted set, by score, with scores ordered from high to low" };
  { ci_name = "zrevrank"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Determine the index of a member in a sorted set, with scores ordered from high to low" };
  { ci_name = "zscan"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Incrementally iterate sorted sets elements and associated scores" };
  { ci_name = "zscore"; ci_arity = 3; ci_flags = ["readonly"]; ci_first = 1; ci_last = 1; ci_step = 1; ci_group = "sorted-set"; ci_summary = "Get the score associated with the given member in a sorted set" };
  { ci_name = "zunion"; ci_arity = -3; ci_flags = ["readonly"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "sorted-set"; ci_summary = "Add multiple sorted sets" };
  { ci_name = "zunionstore"; ci_arity = -4; ci_flags = ["write"]; ci_first = 0; ci_last = 0; ci_step = 0; ci_group = "sorted-set"; ci_summary = "Add multiple sorted sets and store the resulting sorted set in a new key" };
]
let command_find name =
  List.find_opt (fun ci -> ci.ci_name = String.lowercase_ascii name)
    command_table
let command_acl_cats ci =
  let base =
    if List.mem "readonly" ci.ci_flags then [ "@read" ]
    else if List.mem "write" ci.ci_flags then [ "@write" ] else [] in
  let extra =
    (if List.mem "admin" ci.ci_flags then [ "@admin" ] else [])
    @ (if List.mem "dangerous" ci.ci_flags then [ "@dangerous" ] else [])
    @ (if List.mem "fast" ci.ci_flags then [ "@fast" ] else [ "@slow" ])
    @ (if List.mem "pubsub" ci.ci_flags then [ "@pubsub" ] else [])
    @ (if List.mem "scripting" ci.ci_flags then [ "@scripting" ] else [])
    @ (if List.mem "transaction" ci.ci_flags then [ "@transaction" ] else [])
    @ [ "@" ^ ci.ci_group ] in
  base @ extra
(* Subcommand names for container commands, as dispatched below. *)
let command_subcommands = function
  | "acl" -> [ "cat"; "deluser"; "dryrun"; "genpass"; "getuser"; "help";
               "list"; "load"; "log"; "save"; "setuser"; "users"; "whoami" ]
  | "client" -> [ "caching"; "getname"; "getredir"; "help"; "id"; "info";
                  "kill"; "list"; "no-evict"; "no-touch"; "pause"; "reply";
                  "setinfo"; "setname"; "tracking"; "unblock"; "unpause" ]
  | "command" -> [ "count"; "docs"; "getkeys"; "getkeysandflags"; "help";
                   "info"; "list" ]
  | "config" -> [ "get"; "help"; "resetstat"; "rewrite"; "set" ]
  | "function" -> [ "delete"; "dump"; "flush"; "help"; "kill"; "list";
                    "load"; "restore"; "stats" ]
  | "memory" -> [ "doctor"; "help"; "malloc-stats"; "purge"; "stats";
                  "usage" ]
  | "object" -> [ "encoding"; "freq"; "help"; "idletime"; "refcount" ]
  | "pubsub" -> [ "channels"; "help"; "numpat"; "numsub" ]
  | "script" -> [ "debug"; "exists"; "flush"; "help"; "kill"; "load" ]
  | "slowlog" -> [ "get"; "help"; "len"; "reset" ]
  | "xgroup" -> [ "create"; "createconsumer"; "delconsumer"; "destroy";
                  "help"; "setid" ]
  | "xinfo" -> [ "consumers"; "groups"; "help"; "stream" ]
  | _ -> []
let command_info_resp ci =
  let bulk s = Resp.Bulk (Some s) in
  let int i = Resp.Int (Int64.of_int i) in
  let subs =
    List.map (fun sub ->
      Resp.Array (Some [ bulk (ci.ci_name ^ "|" ^ sub); int (-2);
        Resp.Array (Some []); int 0; int 0; int 0;
        Resp.Array (Some []); Resp.Array (Some []);
        Resp.Array (Some []); Resp.Array (Some []) ]))
      (command_subcommands ci.ci_name) in
  Resp.Array (Some [
    bulk ci.ci_name; int ci.ci_arity;
    Resp.Array (Some (List.map bulk ci.ci_flags));
    int ci.ci_first; int ci.ci_last; int ci.ci_step;
    Resp.Array (Some (List.map bulk (command_acl_cats ci)));
    Resp.Array (Some []);
    Resp.Array (Some (if ci.ci_first = 0 then []
      else [ Resp.Array (Some [
        bulk "flags";
        Resp.Array (Some [ bulk (if List.mem "readonly" ci.ci_flags
                                 then "RO" else "RW") ]);
        bulk "begin_search";
        Resp.Array (Some [ bulk "index";
          Resp.Array (Some [ bulk "pos"; int ci.ci_first ]) ]);
        bulk "find_keys";
        Resp.Array (Some [ bulk "range";
          Resp.Array (Some [ bulk "lastkey"; int ci.ci_last;
                             bulk "keystep"; int ci.ci_step;
                             bulk "limit"; int 0 ]) ]) ]) ]));
    Resp.Array (Some subs) ])
let command_docs_resp ci =
  let bulk s = Resp.Bulk (Some s) in
  [ bulk ci.ci_name;
    Resp.Array (Some [
      bulk "summary"; bulk ci.ci_summary;
      bulk "since"; bulk "1.0.0";
      bulk "group"; bulk ci.ci_group;
      bulk "complexity"; bulk "O(1)";
      bulk "arguments"; Resp.Array (Some []) ]) ]
let command_exec args =
  let bulk s = Resp.Bulk (Some s) in
  let syntax = Resp.Error "ERR syntax error" in
  match List.map String.uppercase_ascii args, args with
  | [ "COMMAND" ], _ ->
    Resp.Array (Some (List.map command_info_resp command_table))
  | [ "COMMAND"; "COUNT" ], _ ->
    Resp.Int (Int64.of_int (List.length command_table))
  | [ "COMMAND"; "HELP" ], _ ->
    Resp.Array (Some (List.map bulk [
      "COMMAND <subcommand> [<arg> ...]. Subcommands are:";
      "(no subcommand)"; "    Return details about all Redis commands.";
      "COUNT"; "    Return the total number of commands in this Redis server.";
      "LIST [FILTERBY <filter>]";
      "    Return a list of all commands in this Redis server.";
      "INFO [<command-name> ...]";
      "    Return details about multiple Redis commands.";
      "DOCS [<command-name> ...]";
      "    Return documentary information about multiple Redis commands.";
      "GETKEYS <full-command>"; "    Extract the keys from a full Redis command.";
      "GETKEYSANDFLAGS <full-command>";
      "    Extract the keys and access flags from a full Redis command.";
      "HELP"; "    Print this help." ]))
  | "COMMAND" :: "LIST" :: _, _ :: _ :: rest ->
    let names = List.map (fun ci -> ci.ci_name) command_table in
    (match List.map String.uppercase_ascii rest, rest with
     | [], _ -> Resp.Array (Some (List.map bulk names))
     | [ "FILTERBY"; "MODULE"; _ ], [ _; _; _ ] ->
       Resp.Array (Some [])
     | [ "FILTERBY"; "ACLCAT"; _ ], [ _; _; cat ] ->
       let cat = String.lowercase_ascii cat in
       let cat = if String.length cat > 0 && cat.[0] = '@' then cat
                 else "@" ^ cat in
       Resp.Array (Some (List.map bulk
         (List.filter_map (fun ci ->
            if List.mem cat (command_acl_cats ci) then Some ci.ci_name
            else None) command_table)))
     | [ "FILTERBY"; "PATTERN"; _ ], [ _; _; pat ] ->
       Resp.Array (Some (List.map bulk
         (List.filter (glob_match (String.lowercase_ascii pat)) names)))
     | _ -> syntax)
  | "COMMAND" :: "INFO" :: _, _ :: _ :: rest ->
    (match rest with
     | [] -> Resp.Array (Some (List.map command_info_resp command_table))
     | _ -> Resp.Array (Some (List.map (fun name ->
              match command_find name with
              | Some ci -> command_info_resp ci
              | None -> Resp.Array None) rest)))
  | "COMMAND" :: "DOCS" :: _, _ :: _ :: rest ->
    let cis = match rest with
      | [] -> command_table
      | _ -> List.filter_map command_find rest in
    Resp.Array (Some (List.concat_map command_docs_resp cis))
  | "COMMAND" :: "GETKEYS" :: _, _ :: _ :: rest ->
    (match rest with
     | [] -> Resp.Error
         "ERR wrong number of arguments for 'command|getkeys' command"
     | _ -> (match command_keys rest with
             | Some ks -> Resp.Array (Some (List.map bulk ks))
             | None -> Resp.Array (Some [])))
  | "COMMAND" :: "GETKEYSANDFLAGS" :: _, _ :: _ :: rest ->
    (match rest with
     | [] -> Resp.Error
         "ERR wrong number of arguments for 'command|getkeysandflags' command"
     | _ ->
       let flag = match command_find (List.hd rest) with
         | Some ci when List.mem "readonly" ci.ci_flags -> "RO"
         | _ -> "RW" in
       (match command_keys rest with
        | Some ks -> Resp.Array (Some (List.map (fun k ->
            Resp.Array (Some [ bulk k;
              Resp.Array (Some [ bulk flag ]) ])) ks))
        | None -> Resp.Array (Some [])))
  | "COMMAND" :: sub :: _, _ ->
    Resp.Error (Printf.sprintf
      "ERR unknown subcommand '%s'. Try COMMAND HELP."
      (String.lowercase_ascii sub))
  | _ -> syntax
(* DEBUG DIGEST / DIGEST-VALUE, following Redis objectComputeDigest:
   mixDigest(d, data) = SHA1(d || data) over the 20-byte digest;
   strings and lists mix sequentially (order matters), while set,
   hash and zset elements each get a fresh zero digest that is XORed
   into the result (order does not matter).  Zset scores mix as the
   raw little-endian IEEE754 double, as in Redis.  Streams and HLLs
   have no Redis digest counterpart here (HLL is a raw string there,
   stream digest is not exposed), so they mix our own representation
   deterministically: stream entries in order, HLL members XORed. *)
let digest_zero = String.make 20 '\x00'
let hex_to_bytes h =
  String.init (String.length h / 2) (fun i ->
    Char.chr (int_of_string ("0x" ^ String.sub h (2*i) 2)))
let mix_digest d data = hex_to_bytes (sha1_hex (d ^ data))
let xor_digest a b =
  String.init 20 (fun i ->
    Char.chr (Char.code a.[i] lxor Char.code b.[i]))
let bytes_to_hex s =
  String.concat "" (List.init (String.length s)
    (fun i -> Printf.sprintf "%02x" (Char.code s.[i])))
let value_digest k =
  match Hashtbl.find_opt tbl k with
  | Some v -> mix_digest digest_zero v
  | None -> (match Hashtbl.find_opt lists k with
    | Some r -> List.fold_left mix_digest digest_zero !r
    | None -> (match Hashtbl.find_opt sets k with
      | Some h -> Hashtbl.fold (fun m () acc ->
          xor_digest acc (mix_digest digest_zero m)) h digest_zero
      | None -> (match Hashtbl.find_opt hashes k with
        | Some h -> Hashtbl.fold (fun f v acc ->
            xor_digest acc (mix_digest (mix_digest digest_zero f) v))
            h digest_zero
        | None -> (match Hashtbl.find_opt zsets k with
          | Some h -> Hashtbl.fold (fun m score acc ->
              let bits = Int64.bits_of_float score in
              let raw = String.init 8 (fun i ->
                Char.chr (Int64.to_int
                  (Int64.logand (Int64.shift_right_logical bits (i*8))
                     0xffL))) in
              xor_digest acc (mix_digest (mix_digest digest_zero m) raw))
              h digest_zero
          | None -> (match Hashtbl.find_opt hlls k with
            | Some h -> Hashtbl.fold (fun m () acc ->
                xor_digest acc (mix_digest digest_zero m)) h digest_zero
            | None -> (match Hashtbl.find_opt streams k with
              | Some r -> List.fold_left (fun acc (id, fields) ->
                  List.fold_left mix_digest
                    (mix_digest acc (fmt_stream_id id)) fields)
                  digest_zero !r
              | None -> digest_zero))))))
let db_digest () =
  let keys = Hashtbl.fold (fun k _ a -> k::a) tbl [] in
  let add tbl' ks = Hashtbl.fold (fun k _ a -> k::a) tbl' ks in
  let keys = add hashes (add lists (add sets (add zsets
               (add hlls (add streams keys))))) in
  List.fold_left (fun acc k ->
    if expired k then acc
    else
      let kd = mix_digest digest_zero k in
      (* objectComputeDigest continues from the key digest for
         sequential types; for XOR types Redis XORs element digests
         into the key digest, which value_digest-from-zero XORed
         with kd reproduces only for XOR types.  Recompute properly:
         sequential types must mix value data after the key. *)
      let vd = match Hashtbl.find_opt tbl k with
        | Some v -> mix_digest kd v
        | None -> (match Hashtbl.find_opt lists k with
          | Some r -> List.fold_left mix_digest kd !r
          | None -> (match Hashtbl.find_opt streams k with
            | Some r -> List.fold_left (fun a (id, fields) ->
                List.fold_left mix_digest
                  (mix_digest a (fmt_stream_id id)) fields) kd !r
            | None -> xor_digest kd (value_digest k))) in
      xor_digest acc vd) digest_zero keys
let exec_main args = global_argv_mem := argv_mem_of args; (match args with _::k::_ -> ignore (expired k); purge_hexpiry k | _ -> ()); match List.map String.uppercase_ascii args, args with
 | "PING"::_, [_] -> Resp.Simple "PONG"
 | "PING"::_, [_; v] -> Resp.Bulk (Some v)
 | "PING"::_, _ -> Resp.Error "ERR wrong number of arguments for 'ping' command"
 | "ECHO"::_, _::v::[] -> Resp.Bulk (Some v)
 | "ECHO"::_, _ -> Resp.Error "ERR wrong number of arguments for 'echo' command"
 | "SET"::_, _::k::v::rest ->
   (* SET key value [NX|XX] [GET] [EX s|PX ms|EXAT ts|PXAT ts|KEEPTTL] *)
   let rec parse cond get expire = function
     | [] -> Ok (cond, get, expire)
     | x::r when String.uppercase_ascii x = "NX" ->
       if cond <> None then Error "ERR syntax error" else parse (Some `Nx) get expire r
     | x::r when String.uppercase_ascii x = "XX" ->
       if cond <> None then Error "ERR syntax error" else parse (Some `Xx) get expire r
     | x::r when String.uppercase_ascii x = "GET" ->
       if get then Error "ERR syntax error" else parse cond true expire r
     | x::r when String.uppercase_ascii x = "KEEPTTL" ->
       if expire <> None then Error "ERR syntax error" else parse cond get (Some `Keep) r
     | x::y::r when List.mem (String.uppercase_ascii x) ["EX";"PX";"EXAT";"PXAT"] ->
       if expire <> None then Error "ERR syntax error"
       else (match (try Some (Int64.of_string y) with _ -> None) with
         | None -> Error "ERR value is not an integer or out of range"
         | Some n when (String.uppercase_ascii x = "EX" || String.uppercase_ascii x = "PX") && n <= 0L ->
           Error "ERR invalid expire time in 'set' command"
         | Some n -> parse cond get (Some (`Expire (String.uppercase_ascii x, n))) r)
     | _ -> Error "ERR syntax error" in
   (match parse None false None rest with
    | Error e -> Resp.Error e
    | Ok (cond, get, expire) ->
      let old = Hashtbl.find_opt tbl k in
      if get && exists k && old = None then Resp.Error wrong
      else if (cond = Some `Nx && exists k) || (cond = Some `Xx && not (exists k)) then
        (* Condition not met: GET still replies the old value, else nil. *)
        Resp.Bulk (if get then old else None)
      else
        let old_expiry = Hashtbl.find_opt expiry k in
        remove_all k;
        Hashtbl.replace tbl k v;
        (match expire with
         | None -> ()
         | Some `Keep ->
           (match old_expiry with Some t -> Hashtbl.replace expiry k t | None -> ())
         | Some (`Expire (kind, n)) ->
           let now = Unix.gettimeofday () in
           let deadline = match kind with
             | "EX" -> now +. Int64.to_float n
             | "PX" -> now +. Int64.to_float n /. 1000.
             | "EXAT" -> Int64.to_float n
             | _ -> Int64.to_float n /. 1000. in
           if deadline <= now then remove_all k
           else Hashtbl.replace expiry k deadline);
        if get then Resp.Bulk old else Resp.Simple "OK")
 | "SET"::_, _ -> Resp.Error "ERR wrong number of arguments for 'set' command"
 | "GETEX"::_, _::k::rest ->
   (* GETEX key [EX s|PX ms|EXAT ts|PXAT ts|PERSIST] *)
   let parsed = match rest with
     | [] -> Ok None
     | [x] when String.uppercase_ascii x = "PERSIST" -> Ok (Some `Persist)
     | [x; y] when List.mem (String.uppercase_ascii x) ["EX";"PX";"EXAT";"PXAT"] ->
       (match (try Some (Int64.of_string y) with _ -> None) with
        | None -> Error "ERR value is not an integer or out of range"
        | Some n when (String.uppercase_ascii x = "EX" || String.uppercase_ascii x = "PX") && n <= 0L ->
          Error "ERR invalid expire time in 'getex' command"
        | Some n -> Ok (Some (`Expire (String.uppercase_ascii x, n))))
     | _ -> Error "ERR syntax error" in
   (match parsed with
    | Error e -> Resp.Error e
    | Ok opt ->
      if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong
      else (match Hashtbl.find_opt tbl k with
        | None -> Resp.Bulk None
        | Some v ->
          (match opt with
           | None -> ()
           | Some `Persist -> Hashtbl.remove expiry k
           | Some (`Expire (kind, n)) ->
             let now = Unix.gettimeofday () in
             let deadline = match kind with
               | "EX" -> now +. Int64.to_float n
               | "PX" -> now +. Int64.to_float n /. 1000.
               | "EXAT" -> Int64.to_float n
               | _ -> Int64.to_float n /. 1000. in
             if deadline <= now then remove_all k
             else Hashtbl.replace expiry k deadline);
          Resp.Bulk (Some v)))
 | "GETEX"::_, _ -> Resp.Error "ERR wrong number of arguments for 'getex' command"
 | "GET"::_, _::k::[] -> if Hashtbl.mem hashes k||Hashtbl.mem lists k||Hashtbl.mem sets k||Hashtbl.mem zsets k||Hashtbl.mem hlls k||Hashtbl.mem streams k then Resp.Error wrong else Resp.Bulk (Hashtbl.find_opt tbl k)
 | "GET"::_, _ -> Resp.Error "ERR wrong number of arguments for 'get' command"
 | "DEL"::_, _::(_::_ as ks) -> Resp.Int (Int64.of_int (List.fold_left (fun a k -> ignore (expired k); if exists k then (remove_all k; a+1) else a) 0 ks))
 | "DEL"::_, _ -> Resp.Error "ERR wrong number of arguments for 'del' command"
 | "EXISTS"::_, _::(_::_ as ks) -> Resp.Int (Int64.of_int (List.fold_left (fun a k -> ignore (expired k); if exists k then a+1 else a) 0 ks))
 | "EXISTS"::_, _ -> Resp.Error "ERR wrong number of arguments for 'exists' command"
 | "INCR"::_, _::k::[] ->
   if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else (match (match Hashtbl.find_opt tbl k with None->Some 0L|Some v->Int64.of_string_opt v) with None->Resp.Error "ERR value is not an integer or out of range"|Some cur->if cur=Int64.max_int then Resp.Error "ERR increment or decrement would overflow" else let nv=Int64.add cur 1L in Hashtbl.replace tbl k (Int64.to_string nv); Resp.Int nv)
 | "INCR"::_, _ -> Resp.Error "ERR wrong number of arguments for 'incr' command"
 | "TYPE"::_, _::k::[] -> Resp.Simple (if Hashtbl.mem tbl k || Hashtbl.mem hlls k then "string" else if Hashtbl.mem hashes k then "hash" else if Hashtbl.mem lists k then "list" else if Hashtbl.mem sets k then "set" else if Hashtbl.mem zsets k then "zset" else if Hashtbl.mem streams k then "stream" else "none")
 | "TYPE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'type' command"
 | "HSET"::_, _::k::rest ->
   if rest = [] || List.length rest mod 2 = 1 then
     Resp.Error "ERR wrong number of arguments for 'hset' command"
   else if exists k && not (Hashtbl.mem hashes k) then Resp.Error wrong
   else
     let h = match Hashtbl.find_opt hashes k with
       | Some h -> h
       | None -> let h = Hashtbl.create 16 in Hashtbl.replace hashes k h; h in
     let rec go n = function
       | f::v::t ->
         let isnew = not (Hashtbl.mem h f) in
         Hashtbl.replace h f v; Hashtbl.remove hexpiry (k,f);
         go (n + if isnew then 1 else 0) t
       | _ -> n in
     Resp.Int (Int64.of_int (go 0 rest))
 | "HSET"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hset' command"
 | "HGET"::_, [_;k;f] ->
   (match Hashtbl.find_opt hashes k with
    | Some h -> Resp.Bulk (Hashtbl.find_opt h f)
    | None -> if exists k then Resp.Error wrong else Resp.Bulk None)
 | "HGET"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hget' command"
 | "LPUSH"::_, _::k::vs ->
   if vs=[] then Resp.Error "ERR wrong number of arguments for 'lpush' command"
   else if exists k && not (Hashtbl.mem lists k) then Resp.Error wrong
   else let r=match Hashtbl.find_opt lists k with Some r->r|None->let r=ref[] in Hashtbl.replace lists k r;r in r:=List.rev vs @ !r; Resp.Int (Int64.of_int (List.length !r))
 | "RPUSH"::_, _::k::vs ->
   if vs=[] then Resp.Error "ERR wrong number of arguments for 'rpush' command"
   else if exists k && not (Hashtbl.mem lists k) then Resp.Error wrong
   else let r=match Hashtbl.find_opt lists k with Some r->r|None->let r=ref[] in Hashtbl.replace lists k r;r in r:=!r@vs; Resp.Int (Int64.of_int (List.length !r))
 | "LLEN"::_, [_;k] ->
   if exists k && not (Hashtbl.mem lists k) then Resp.Error wrong
   else Resp.Int (Int64.of_int (match Hashtbl.find_opt lists k with Some r->List.length !r|None->0))
 | "LPUSH"::_, _ -> Resp.Error "ERR wrong number of arguments for 'lpush' command"
 | "RPUSH"::_, _ -> Resp.Error "ERR wrong number of arguments for 'rpush' command"
 | "LLEN"::_, _ -> Resp.Error "ERR wrong number of arguments for 'llen' command"
 | "SADD"::_, _::k::vs -> if vs=[] then Resp.Error "ERR wrong number of arguments for 'sadd' command" else if exists k && not (Hashtbl.mem sets k) then Resp.Error wrong else let h=match Hashtbl.find_opt sets k with Some h->h|None->let h=Hashtbl.create 16 in Hashtbl.replace sets k h;h in Resp.Int (Int64.of_int (List.fold_left (fun a v->if Hashtbl.mem h v then a else (Hashtbl.replace h v ();a+1)) 0 vs))
 | "SISMEMBER"::_, [_;k;v] -> if exists k && not (Hashtbl.mem sets k) then Resp.Error wrong else Resp.Int (match Hashtbl.find_opt sets k with Some h->if Hashtbl.mem h v then 1L else 0L|None->0L)
 | "SADD"::_, _ -> Resp.Error "ERR wrong number of arguments for 'sadd' command"
 | "SISMEMBER"::_, _ -> Resp.Error "ERR wrong number of arguments for 'sismember' command"
 | "SMISMEMBER"::_, _::k::vs ->
   if vs=[] then Resp.Error "ERR wrong number of arguments for 'smismember' command"
   else (match Hashtbl.find_opt sets k with
     | Some h -> Resp.Array (Some (List.map (fun v -> Resp.Int (if Hashtbl.mem h v then 1L else 0L)) vs))
     | None -> if exists k then Resp.Error wrong else Resp.Array (Some (List.map (fun _ -> Resp.Int 0L) vs)))
 | "SINTERCARD"::_, _::n::rest ->
   (match (try Some (int_of_string n) with _ -> None) with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some numkeys when numkeys <= 0 -> Resp.Error "ERR numkeys should be greater than 0"
    | Some numkeys ->
      let rec take i xs = if i=0 then ([], xs) else match xs with [] -> ([], []) | x::r -> let (a,b)=take (i-1) r in (x::a, b) in
      let (ks, opts) = take numkeys rest in
      if List.length ks < numkeys then Resp.Error "ERR syntax error"
      else
        let limit = match List.map String.uppercase_ascii opts, opts with
          | [], _ -> Some 0
          | ["LIMIT"; _], [_; v] -> (try Some (int_of_string v) with _ -> None)
          | _ -> None in
        (match limit with
         | None -> Resp.Error "ERR syntax error"
         | Some lim when lim < 0 -> Resp.Error "ERR LIMIT can't be negative"
         | Some lim ->
           List.iter (fun k -> ignore (expired k)) ks;
           if List.exists (fun k -> exists k && not (Hashtbl.mem sets k)) ks then Resp.Error wrong
           else
             let members k = match Hashtbl.find_opt sets k with Some h -> Hashtbl.fold (fun v () a -> v::a) h [] | None -> [] in
             let card = match ks with
               | [] -> 0
               | k::restks -> List.length (List.filter (fun v -> List.for_all (fun k2 -> List.mem v (members k2)) restks) (members k)) in
             Resp.Int (Int64.of_int (if lim>0 && card>lim then lim else card))))
 | "SRANDMEMBER"::_, _::k::rest ->
   (match rest with
    | [] ->
      (match Hashtbl.find_opt sets k with
       | Some h -> let ms=Hashtbl.fold (fun v () a->v::a) h [] in (match ms with []->Resp.Bulk None|_->Resp.Bulk (Some (List.nth ms (Random.int (List.length ms)))))
       | None -> if exists k then Resp.Error wrong else Resp.Bulk None)
    | [cs] ->
      (match (try Some (int_of_string cs) with _->None) with
       | None -> Resp.Error "ERR value is not an integer or out of range"
       | Some cnt ->
         (match Hashtbl.find_opt sets k with
          | None -> if exists k then Resp.Error wrong else Resp.Array (Some [])
          | Some h ->
            let ms=Hashtbl.fold (fun v () a->v::a) h [] in
            let n=List.length ms in
            if cnt>=0 then
              let shuffled=List.map (fun v->(Random.bits (),v)) ms |> List.sort compare |> List.map snd in
              let rec take i=function []->[]|x::r->if i<=0 then [] else x::take (i-1) r in
              Resp.Array (Some (List.map (fun v->Resp.Bulk (Some v)) (take (min cnt n) shuffled)))
            else if n=0 then Resp.Array (Some [])
            else Resp.Array (Some (List.init (-cnt) (fun _->Resp.Bulk (Some (List.nth ms (Random.int n))))))))
    | _ -> Resp.Error "ERR syntax error")
 | "SPOP"::_, _::k::rest ->
   (match rest with
    | [] ->
      (match Hashtbl.find_opt sets k with
       | Some h -> let ms=Hashtbl.fold (fun v () a->v::a) h [] in (match ms with []->remove_all k; Resp.Bulk None|_->let v=List.nth ms (Random.int (List.length ms)) in Hashtbl.remove h v; if Hashtbl.length h=0 then remove_all k; Resp.Bulk (Some v))
       | None -> if exists k then Resp.Error wrong else Resp.Bulk None)
    | [cs] ->
      (match (try Some (int_of_string cs) with _->None) with
       | None -> Resp.Error "ERR value is not an integer or out of range"
       | Some cnt when cnt<0 -> Resp.Error "ERR value is out of range, must be positive"
       | Some cnt ->
         (match Hashtbl.find_opt sets k with
          | None -> if exists k then Resp.Error wrong else Resp.Array (Some [])
          | Some h ->
            let ms=Hashtbl.fold (fun v () a->v::a) h [] in
            let shuffled=List.map (fun v->(Random.bits (),v)) ms |> List.sort compare |> List.map snd in
            let rec take i=function []->[]|x::r->if i<=0 then [] else x::take (i-1) r in
            let popped=take (min cnt (List.length ms)) shuffled in
            List.iter (fun v->Hashtbl.remove h v) popped;
            if Hashtbl.length h=0 then remove_all k;
            Resp.Array (Some (List.map (fun v->Resp.Bulk (Some v)) popped))))
    | _ -> Resp.Error "ERR syntax error")
 | "ZADD"::_, _::k::rest ->
   let rec opts nx xx ch incr gt lt = function []->(nx,xx,ch,incr,gt,lt,[])|x::r->(match String.uppercase_ascii x with "NX"->opts true xx ch incr gt lt r|"XX"->opts nx true ch incr gt lt r|"CH"->opts nx xx true incr gt lt r|"INCR"->opts nx xx ch true gt lt r|"GT"->opts nx xx ch incr true lt r|"LT"->opts nx xx ch incr gt true r|_->(nx,xx,ch,incr,gt,lt,x::r)) in
   let nx,xx,ch,incr,gt,lt,pairs=opts false false false false false false rest in
   if pairs=[]||List.length pairs mod 2=1||(incr&&List.length pairs<>2)||(nx&&xx)||(gt&&lt)||(nx&&gt)||(nx&&lt) then Resp.Error "ERR syntax error" else
   let parsed=let rec p=function []->Some []|sc::m::r->(match float_of_string_opt sc,p r with Some f,Some t when f=f->Some ((f,m)::t)|_->None)|_->None in p pairs in
   (match parsed with None->Resp.Error "ERR value is not a valid float"|Some items->
   if exists k&&not (Hashtbl.mem zsets k) then Resp.Error wrong else
   let h=match Hashtbl.find_opt zsets k with Some h->h|None->let h=Hashtbl.create 16 in Hashtbl.replace zsets k h;h in
   let added=ref 0 and changed=ref 0 and incr_res=ref None in
   List.iter (fun (sc,m)->let old=Hashtbl.find_opt h m in let nv=if incr then (match old with Some o->o+.sc|None->sc) else sc in let ok=match old with None->not xx|Some o->not nx&& (not gt||nv>o)&&(not lt||nv<o) in if ok then (Hashtbl.replace h m nv; incr_res:=Some nv; if old=None then (added:=!added+1;changed:=!changed+1) else if old<>Some nv then changed:=!changed+1)) items;
   if Hashtbl.length h=0 then remove_all k;
   if incr then (match !incr_res with Some v->Resp.Bulk (Some (Printf.sprintf "%.17g" v))|None->Resp.Bulk None) else Resp.Int (Int64.of_int (if ch then !changed else !added)))
 | "ZSCORE"::_, _::k::m::[] -> if exists k && not (Hashtbl.mem zsets k) then Resp.Error wrong else Resp.Bulk (match Hashtbl.find_opt zsets k with Some h->(match Hashtbl.find_opt h m with Some f->Some (Printf.sprintf "%g" f)|None->None)|None->None)
 | "ZSCORE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'zscore' command"
 | "ZREM"::_, _::k::ms -> if ms=[] then Resp.Error "ERR wrong number of arguments for 'zrem' command" else if exists k && not (Hashtbl.mem zsets k) then Resp.Error wrong else Resp.Int (Int64.of_int (match Hashtbl.find_opt zsets k with Some h->let n=List.fold_left (fun a m->if Hashtbl.mem h m then (Hashtbl.remove h m;a+1) else a) 0 ms in if Hashtbl.length h=0 then remove_all k; n|None->0))
 | "ZREM"::_, _ -> Resp.Error "ERR wrong number of arguments for 'zrem' command"
 | "DECR"::_, _::k::[] -> if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else (match (match Hashtbl.find_opt tbl k with None->Some 0L|Some v->Int64.of_string_opt v) with None->Resp.Error "ERR value is not an integer or out of range"|Some cur->if cur=Int64.min_int then Resp.Error "ERR increment or decrement would overflow" else let nv=Int64.sub cur 1L in Hashtbl.replace tbl k (Int64.to_string nv); Resp.Int nv)
 | "DECR"::_, _ -> Resp.Error "ERR wrong number of arguments for 'decr' command"
 | "EXPIRE"::_, _::k::sec::rest -> (match Int64.of_string_opt sec with None->Resp.Error "ERR value is not an integer or out of range"|Some sec64->let sec=Int64.to_float sec64 in let deadline=Unix.gettimeofday()+.sec in let cond=match List.map String.uppercase_ascii rest with []->Some (fun _->true)|["NX"]->Some (fun cur->cur=None)|["XX"]->Some (fun cur->cur<>None)|["GT"]->Some (fun cur->match cur with Some t->deadline>t|None->false)|["LT"]->Some (fun cur->match cur with Some t->deadline<t|None->true)|_->None in (match cond with None->Resp.Error "ERR syntax error"|Some f->if exists k && f (Hashtbl.find_opt expiry k) then (if sec<=0. then remove_all k else Hashtbl.replace expiry k deadline; Resp.Int 1L) else Resp.Int 0L))
 | "TTL"::_, [_;k] -> ignore (expired k); (match Hashtbl.find_opt expiry k with Some t when exists k->Resp.Int (Int64.of_float (max 0. (t -. Unix.gettimeofday())))|_->Resp.Int (if exists k then -1L else -2L))
 | "PERSIST"::_, [_;k] -> ignore (expired k); if Hashtbl.mem expiry k then (Hashtbl.remove expiry k; Resp.Int 1L) else Resp.Int 0L
 | (("PEXPIRE"|"EXPIREAT"|"PEXPIREAT") as cmd)::_, _::k::v::rest ->
   (match Int64.of_string_opt v with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some v ->
      let now = Unix.gettimeofday() in
      let fv = Int64.to_float v in
      let deadline = match cmd with
        | "PEXPIRE" -> now +. fv /. 1000.
        | "EXPIREAT" -> fv
        | _ -> fv /. 1000. in
      let cond = match List.map String.uppercase_ascii rest with
        | [] -> Some (fun _ -> true)
        | ["NX"] -> Some (fun cur -> cur = None)
        | ["XX"] -> Some (fun cur -> cur <> None)
        | ["GT"] -> Some (fun cur -> match cur with Some t -> deadline > t | None -> false)
        | ["LT"] -> Some (fun cur -> match cur with Some t -> deadline < t | None -> true)
        | _ -> None in
      (match cond with
       | None -> Resp.Error "ERR syntax error"
       | Some f ->
         if exists k && f (Hashtbl.find_opt expiry k) then
           (if deadline <= now then remove_all k else Hashtbl.replace expiry k deadline; Resp.Int 1L)
         else Resp.Int 0L))
 | "PTTL"::_, [_;k] -> ignore (expired k); (match Hashtbl.find_opt expiry k with Some t when exists k -> Resp.Int (Int64.of_float (max 0. ((t -. Unix.gettimeofday()) *. 1000.))) | _ -> Resp.Int (if exists k then -1L else -2L))
 | "EXPIRETIME"::_, [_;k] -> ignore (expired k); (match Hashtbl.find_opt expiry k with Some t when exists k -> Resp.Int (Int64.of_float t) | _ -> Resp.Int (if exists k then -1L else -2L))
 | "PEXPIRETIME"::_, [_;k] -> (match Hashtbl.find_opt expiry k with Some t when exists k -> Resp.Int (Int64.of_float (t *. 1000.)) | _ -> Resp.Int (if exists k then -1L else -2L))
 | "TTL"::_, _ -> Resp.Error "ERR wrong number of arguments for 'ttl' command"
 | "PERSIST"::_, _ -> Resp.Error "ERR wrong number of arguments for 'persist' command"
 | "PTTL"::_, _ -> Resp.Error "ERR wrong number of arguments for 'pttl' command"
 | "EXPIRETIME"::_, _ -> Resp.Error "ERR wrong number of arguments for 'expiretime' command"
 | "PEXPIRETIME"::_, _ -> Resp.Error "ERR wrong number of arguments for 'pexpiretime' command"
 | "HDEL"::_, _::k::(_::_ as fs) -> if exists k && not (Hashtbl.mem hashes k) then Resp.Error wrong else Resp.Int (Int64.of_int (match Hashtbl.find_opt hashes k with Some h->let n=List.fold_left (fun a f->if Hashtbl.mem h f then (Hashtbl.remove h f;Hashtbl.remove hexpiry (k,f);a+1) else a) 0 fs in if Hashtbl.length h=0 then remove_all k; n|None->0))
 | "HDEL"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hdel' command"
 | (("BLPOP"|"BRPOP") as cmd)::_, _::ks ->
   let ks,timeout_s=match List.rev ks with t::r->List.rev r,t|[]->[],"0" in
   if ks=[] then Resp.Error ("ERR wrong number of arguments for '"^String.lowercase_ascii cmd^"' command") else
   (match float_of_string_opt timeout_s with None->Resp.Error "ERR timeout is not a float or out of range"|Some t when t<0.->Resp.Error "ERR timeout is negative"|Some t->
   let deadline=if t=0. then infinity else Unix.gettimeofday()+.t in
   let rec go () = let rec scan=function []->None|k::rest->(ignore (expired k); match Hashtbl.find_opt lists k with Some r when !r<>[]->let v=if cmd="BLPOP" then List.hd !r else List.hd (List.rev !r) in r:=(if cmd="BLPOP" then List.tl !r else List.rev (List.tl (List.rev !r))); if !r=[] then remove_all k; Some (Resp.Array (Some [Resp.Bulk (Some k);Resp.Bulk (Some v)]))|Some _->scan rest|None->if exists k then Some (Resp.Error wrong) else scan rest) in match scan ks with Some x->x|None->if Unix.gettimeofday()>=deadline then Resp.Array None else (Unix.sleepf 0.01; go ()) in go ())
 | (("LPOP"|"RPOP") as cmd)::_, _::k::rest ->
   (* LPOP/RPOP key [count]: no count -> bulk/nil; count -> array in pop
      order (nil array for a missing key), count 0 -> empty array. *)
   let count = match rest with
     | [] -> Some None
     | [c] -> (match (try Some (int_of_string c) with _ -> None) with
         | Some n when n >= 0 -> Some (Some n) | _ -> None)
     | _ -> None in
   (match count with
    | None when List.length rest > 1 ->
      Resp.Error ("ERR wrong number of arguments for '" ^ String.lowercase_ascii cmd ^ "' command")
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some count ->
      if exists k && not (Hashtbl.mem lists k) then Resp.Error wrong
      else (match Hashtbl.find_opt lists k with
        | None -> (match count with None -> Resp.Bulk None | Some _ -> Resp.Array None)
        | Some r ->
          let xs = if cmd = "LPOP" then !r else List.rev !r in
          let n = match count with None -> 1 | Some n -> min n (List.length xs) in
          let popped = List.filteri (fun i _ -> i < n) xs in
          let remaining = List.filteri (fun i _ -> i >= n) xs in
          if remaining = [] && n > 0 then remove_all k
          else r := (if cmd = "LPOP" then remaining else List.rev remaining);
          (match count with
           | None -> Resp.Bulk (match popped with x::_ -> Some x | [] -> None)
           | Some _ -> Resp.Array (Some (List.map (fun x -> Resp.Bulk (Some x)) popped)))))
 | (("LPOP"|"RPOP") as cmd)::_, _ ->
   Resp.Error ("ERR wrong number of arguments for '" ^ String.lowercase_ascii cmd ^ "' command")
 | "BRPOPLPUSH"::_, _::src::dst::[timeout_s] ->
   (match float_of_string_opt timeout_s with None->Resp.Error "ERR timeout is not a float or out of range"|Some t when t<0.->Resp.Error "ERR timeout is negative"|Some t->
   let deadline=if t=0. then infinity else Unix.gettimeofday()+.t in
   let rec go () = match Hashtbl.find_opt lists src with Some r when !r<>[]->let v=List.hd (List.rev !r) in r:=List.rev (List.tl (List.rev !r)); if !r=[] then Hashtbl.remove lists src; let d=match Hashtbl.find_opt lists dst with Some x->x|None->let x=ref [] in Hashtbl.replace lists dst x;x in d:=v::!d; Resp.Bulk (Some v)|_->if exists src then Resp.Error wrong else if Unix.gettimeofday()>=deadline then Resp.Bulk None else (Unix.sleepf 0.01; go ()) in go ())
 | "BLMOVE"::_, _::src::dst::a::b::[timeout_s] ->
   let a=String.uppercase_ascii a and b=String.uppercase_ascii b in
   if not (List.mem a ["LEFT";"RIGHT"] && List.mem b ["LEFT";"RIGHT"]) then Resp.Error "ERR syntax error" else
   (match float_of_string_opt timeout_s with None->Resp.Error "ERR timeout is not a float or out of range"|Some t when t<0.->Resp.Error "ERR timeout is negative"|Some t->
   let deadline=if t=0. then infinity else Unix.gettimeofday()+.t in
   let rec go () = match Hashtbl.find_opt lists src with Some r when !r<>[]->let v=if a="LEFT" then List.hd !r else List.hd (List.rev !r) in r:=(if a="LEFT" then List.tl !r else List.rev (List.tl (List.rev !r))); if !r=[] then Hashtbl.remove lists src; let d=match Hashtbl.find_opt lists dst with Some x->x|None->let x=ref [] in Hashtbl.replace lists dst x;x in d:=(if b="LEFT" then v::!d else !d@[v]); Resp.Bulk (Some v)|_->if exists src then Resp.Error wrong else if Unix.gettimeofday()>=deadline then Resp.Bulk None else (Unix.sleepf 0.01; go ()) in go ())
 | (("LMOVE"|"RPOPLPUSH") as cmd)::_, _::src::dst::rest ->
   (* LMOVE source destination LEFT|RIGHT LEFT|RIGHT; RPOPLPUSH is the
      legacy RIGHT->LEFT form. Atomically pop one end, push the other. *)
   ignore (expired dst);
   let sides = match cmd, List.map String.uppercase_ascii rest with
     | "RPOPLPUSH", [] -> Some ("RIGHT", "LEFT")
     | "LMOVE", [a; b] when List.mem a ["LEFT";"RIGHT"] && List.mem b ["LEFT";"RIGHT"] -> Some (a, b)
     | _ -> None in
   (match sides with
    | None -> Resp.Error "ERR syntax error"
    | Some (from_side, to_side) ->
      if (exists src && not (Hashtbl.mem lists src)) || (exists dst && not (Hashtbl.mem lists dst))
      then Resp.Error wrong
      else (match Hashtbl.find_opt lists src with
        | None -> Resp.Bulk None
        | Some r ->
          (match !r with
           | [] -> remove_all src; Resp.Bulk None
           | xs ->
             let elem, remaining =
               if from_side = "LEFT" then (List.hd xs, List.tl xs)
               else (match List.rev xs with x::tl -> (x, List.rev tl) | [] -> assert false) in
             if src = dst then
               r := (if to_side = "LEFT" then elem :: remaining else remaining @ [elem])
             else begin
               if remaining = [] then remove_all src else r := remaining;
               let d = match Hashtbl.find_opt lists dst with
                 | Some d -> d
                 | None -> let d = ref [] in Hashtbl.replace lists dst d; d in
               d := (if to_side = "LEFT" then elem :: !d else !d @ [elem])
             end;
             Resp.Bulk (Some elem))))
 | (("LMOVE"|"RPOPLPUSH") as cmd)::_, _ ->
   Resp.Error (Printf.sprintf "ERR wrong number of arguments for '%s' command" (String.lowercase_ascii cmd))
 | "LREM"::_, [_; k; count_s; value] ->
   (* LREM key count value: count>0 removes first count matches from the
      head, count<0 removes |count| matches from the tail, count=0 all. *)
   (match (try Some (int_of_string count_s) with _ -> None) with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some count ->
      if exists k && not (Hashtbl.mem lists k) then Resp.Error wrong
      else (match Hashtbl.find_opt lists k with
        | None -> Resp.Int 0L
        | Some r ->
          let limit = if count = 0 || count = min_int then max_int else abs count in
          let scan xs =
            let rec go n acc = function
              | [] -> (List.rev acc, n)
              | x :: tl when x = value && n < limit -> go (n + 1) acc tl
              | x :: tl -> go n (x :: acc) tl in
            go 0 [] xs in
          let kept, removed =
            if count >= 0 then scan !r
            else let kept_rev, n = scan (List.rev !r) in (List.rev kept_rev, n) in
          if kept = [] then remove_all k else r := kept;
          Resp.Int (Int64.of_int removed)))
 | "LREM"::_, _ -> Resp.Error "ERR wrong number of arguments for 'lrem' command"
 | "BLMPOP"::_, _::timeout_s::numkeys_s::rest ->
   (match float_of_string_opt timeout_s, int_of_string_opt numkeys_s with Some t,Some nk when t>=0.&&nk>0&&List.length rest>=nk+1->
     let keys=List.filteri (fun i _->i<nk) rest and tail=List.filteri (fun i _->i>=nk) rest in
     let side,count=match tail with [sd]->String.uppercase_ascii sd,1|[sd;c;n] when String.uppercase_ascii c="COUNT"->String.uppercase_ascii sd,(match int_of_string_opt n with Some x->x|None->0)|_->"",0 in
     if not (List.mem side ["LEFT";"RIGHT"])||count<=0 then Resp.Error "ERR syntax error" else
     let deadline=if t=0. then infinity else Unix.gettimeofday()+.t in
     let rec go () = let rec scan=function []->None|k::ks->(ignore (expired k); if exists k && not (Hashtbl.mem lists k) then Some (Resp.Error wrong) else match Hashtbl.find_opt lists k with Some r when !r<>[]->let n=min count (List.length !r) in let xs=if side="LEFT" then !r else List.rev !r in let popped=List.filteri (fun i _->i<n) xs and rem=List.filteri (fun i _->i>=n) xs in r:=(if side="LEFT" then rem else List.rev rem); if !r=[] then remove_all k; Some (Resp.Array (Some [Resp.Bulk (Some k);Resp.Array (Some (List.map (fun v->Resp.Bulk (Some v)) popped))]))|_->scan ks) in match scan keys with Some x->x|None->if Unix.gettimeofday()>=deadline then Resp.Array None else (Unix.sleepf 0.01;go ()) in go ()
   |_->Resp.Error "ERR syntax error")
 | "LMPOP"::_, _::numkeys_s::rest ->
   (* LMPOP numkeys key [key ...] LEFT|RIGHT [COUNT count]: pop up to
      count (default 1) from the first non-empty list; nil if all empty. *)
   (match (try Some (int_of_string numkeys_s) with _ -> None) with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some numkeys when numkeys <= 0 ->
      Resp.Error "ERR numkeys should be greater than 0"
    | Some numkeys ->
      if List.length rest < numkeys + 1 then
        Resp.Error "ERR wrong number of arguments for 'lmpop' command"
      else
        let keys = List.mapi (fun i k -> (i, k)) rest
                   |> List.filter (fun (i, _) -> i < numkeys)
                   |> List.map snd in
        let tail = List.mapi (fun i k -> (i, k)) rest
                   |> List.filter (fun (i, _) -> i >= numkeys)
                   |> List.map snd in
        let parsed = match tail with
          | [side] -> Some (String.uppercase_ascii side, 1)
          | [side; c; n] when String.uppercase_ascii c = "COUNT" ->
            (match (try Some (int_of_string n) with _ -> None) with
             | Some cnt -> Some (String.uppercase_ascii side, cnt)
             | None -> None)
          | _ -> None in
        (match parsed with
         | None -> Resp.Error "ERR syntax error"
         | Some (side, _) when side <> "LEFT" && side <> "RIGHT" ->
           Resp.Error "ERR syntax error"
         | Some (_, count) when count <= 0 ->
           Resp.Error "ERR count should be greater than 0"
         | Some (side, count) ->
           let rec go = function
             | [] -> Resp.Array None
             | k :: ks ->
               ignore (expired k);
               if exists k && not (Hashtbl.mem lists k) then Resp.Error wrong
               else (match Hashtbl.find_opt lists k with
                 | None -> go ks
                 | Some r ->
                   (match !r with
                    | [] -> remove_all k; go ks
                    | xs ->
                      let n = min count (List.length xs) in
                      let popped, remaining =
                        if side = "LEFT" then
                          (List.mapi (fun i x -> (i, x)) xs
                           |> List.filter (fun (i, _) -> i < n) |> List.map snd,
                           List.mapi (fun i x -> (i, x)) xs
                           |> List.filter (fun (i, _) -> i >= n) |> List.map snd)
                        else
                          let rev = List.rev xs in
                          (List.mapi (fun i x -> (i, x)) rev
                           |> List.filter (fun (i, _) -> i < n) |> List.map snd,
                           List.rev (List.mapi (fun i x -> (i, x)) rev
                                     |> List.filter (fun (i, _) -> i >= n)
                                     |> List.map snd)) in
                      if remaining = [] then remove_all k else r := remaining;
                      Resp.Array (Some [Resp.Bulk (Some k);
                        Resp.Array (Some (List.map (fun v -> Resp.Bulk (Some v)) popped))])))
           in go keys))
 | "LMPOP"::_, _ -> Resp.Error "ERR wrong number of arguments for 'lmpop' command"
 | "SREM"::_, _::k::vs -> if vs=[] then Resp.Error "ERR wrong number of arguments for 'srem' command" else if exists k && not (Hashtbl.mem sets k) then Resp.Error wrong else Resp.Int (Int64.of_int (match Hashtbl.find_opt sets k with Some h->let n=List.fold_left (fun a v->if Hashtbl.mem h v then (Hashtbl.remove h v;a+1) else a) 0 vs in if Hashtbl.length h=0 then remove_all k; n|None->0))
 | "SREM"::_, _ -> Resp.Error "ERR wrong number of arguments for 'srem' command"
 | "SMOVE"::_, [_; src; dst; member] ->
     ignore (expired dst);
     (match Hashtbl.find_opt sets src with
      | None -> if exists src then Resp.Error wrong else Resp.Int 0L
      | Some s ->
          if not (Hashtbl.mem s member) then Resp.Int 0L
          else if src = dst then Resp.Int 1L
          else
            (match Hashtbl.find_opt sets dst with
             | None when exists dst -> Resp.Error wrong
             | dst_opt ->
                 let d =
                   match dst_opt with
                   | Some d -> d
                   | None ->
                       let d = Hashtbl.create 16 in
                       Hashtbl.replace sets dst d;
                       d
                 in
                 Hashtbl.remove s member;
                 if Hashtbl.length s = 0 then remove_all src;
                 Hashtbl.replace d member ();
                 Resp.Int 1L))
 | "SMOVE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'smove' command"
 | "KEYS"::_, [_;pat] ->
   let collect h a = Hashtbl.fold (fun k _ a -> if List.mem k a then a else k::a) h a in
   let all = collect tbl [] |> collect hashes |> collect lists |> collect sets
             |> collect zsets |> collect hlls |> collect streams in
   Resp.Array (Some (List.filter_map (fun k ->
     if expired k || not (exists k) || not (glob_match pat k) then None
     else Some (Resp.Bulk (Some k))) all))
 | "KEYS"::_, _ -> Resp.Error "ERR wrong number of arguments for 'keys' command"
 | "DBSIZE"::_, [_] -> Resp.Int (Int64.of_int (Hashtbl.length tbl+Hashtbl.length hashes+Hashtbl.length lists+Hashtbl.length sets+Hashtbl.length zsets+Hashtbl.length hlls+Hashtbl.length streams))
 | "DBSIZE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'dbsize' command"
 | "MSET"::_, _::kvs -> if kvs=[] || List.length kvs mod 2=1 then Resp.Error "ERR wrong number of arguments for 'mset' command" else (let rec go=function k::v::r->ignore (expired k); remove_all k; Hashtbl.replace tbl k v; go r|_->() in go kvs; Resp.Simple "OK")
 | "MGET"::_, _::(_::_ as ks) -> Resp.Array (Some (List.map (fun k->ignore (expired k); Resp.Bulk (Hashtbl.find_opt tbl k)) ks))
 | "MGET"::_, _ -> Resp.Error "ERR wrong number of arguments for 'mget' command"
 | "APPEND"::_, _::k::v::[] -> if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else let nv=(match Hashtbl.find_opt tbl k with Some o->o|None->"")^v in Hashtbl.replace tbl k nv; Resp.Int (Int64.of_int (String.length nv))
 | "APPEND"::_, _ -> Resp.Error "ERR wrong number of arguments for 'append' command"
 | "STRLEN"::_, _::k::[] -> if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else Resp.Int (Int64.of_int (match Hashtbl.find_opt tbl k with Some v->String.length v|None->0))
 | "STRLEN"::_, _ -> Resp.Error "ERR wrong number of arguments for 'strlen' command"
 | "LRANGE"::_, _::k::s::e::[] -> (match int_of_string_opt s,int_of_string_opt e with Some si,Some ei->(match Hashtbl.find_opt lists k with None->if exists k then Resp.Error wrong else Resp.Array (Some []) | Some r->let n=List.length !r in let norm i=if i<0 then n+i else i in let s=max 0 (norm si) and e=min (n-1) (norm ei) in Resp.Array (Some (List.mapi (fun i v->(i,v)) !r |> List.filter (fun (i,_)->i>=s&&i<=e) |> List.map (fun (_,v)->Resp.Bulk (Some v)))))|_->Resp.Error "ERR value is not an integer or out of range")
 | "LRANGE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'lrange' command"
 | "HGETALL"::_, _::k::[] -> (match Hashtbl.find_opt hashes k with None->if exists k then Resp.Error wrong else Resp.Array (Some []) | Some h->Resp.Array (Some (Hashtbl.fold (fun f v a->Resp.Bulk (Some f)::Resp.Bulk (Some v)::a) h [])))
 | "HGETALL"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hgetall' command"
 | "SMEMBERS"::_, _::k::[] -> (match Hashtbl.find_opt sets k with None->if exists k then Resp.Error wrong else Resp.Array (Some []) | Some h->Resp.Array (Some (Hashtbl.fold (fun v () a->Resp.Bulk (Some v)::a) h [])))
 | "SMEMBERS"::_, _ -> Resp.Error "ERR wrong number of arguments for 'smembers' command"
 | "ZRANGE"::_, _::k::s::e::rest -> (match int_of_string_opt s,int_of_string_opt e with Some si,Some ei->(match Hashtbl.find_opt zsets k with None->if exists k then Resp.Error wrong else Resp.Array (Some []) | Some h->let sorted=Hashtbl.fold (fun m sc a->(sc,m)::a) h [] |> List.sort (fun (a,x) (b,y)->if a<>b then compare a b else compare x y) in let n=List.length sorted in let norm i=if i<0 then n+i else i in let s=max 0 (norm si) and e=min (n-1) (norm ei) in let withscores=List.exists (fun x->String.uppercase_ascii x="WITHSCORES") rest in Resp.Array (Some (List.mapi (fun i v->(i,v)) sorted |> List.filter (fun (i,_)->i>=s&&i<=e) |> List.concat_map (fun (_,(sc,m))->if withscores then [Resp.Bulk (Some m);Resp.Bulk (Some (Printf.sprintf "%g" sc))] else [Resp.Bulk (Some m)]))))|_->Resp.Error "ERR value is not an integer or out of range")
 | "ZREVRANGE"::_, _::k::s::e::rest -> (match int_of_string_opt s,int_of_string_opt e with Some si,Some ei->(match Hashtbl.find_opt zsets k with None->if exists k then Resp.Error wrong else Resp.Array (Some []) | Some h->let sorted=Hashtbl.fold (fun m sc a->(sc,m)::a) h [] |> List.sort (fun (a,x) (b,y)->if a<>b then compare b a else compare y x) in let n=List.length sorted in let norm i=if i<0 then n+i else i in let s=max 0 (norm si) and e=min (n-1) (norm ei) in let withscores=List.exists (fun x->String.uppercase_ascii x="WITHSCORES") rest in Resp.Array (Some (List.mapi (fun i v->(i,v)) sorted |> List.filter (fun (i,_)->i>=s&&i<=e) |> List.concat_map (fun (_,(sc,m))->if withscores then [Resp.Bulk (Some m);Resp.Bulk (Some (Printf.sprintf "%g" sc))] else [Resp.Bulk (Some m)]))))|_->Resp.Error "ERR value is not an integer or out of range")
 | "ZREMRANGEBYRANK"::_, _::k::s::e::[] -> (match int_of_string_opt s,int_of_string_opt e with Some si,Some ei->(match Hashtbl.find_opt zsets k with None->if exists k then Resp.Error wrong else Resp.Int 0L | Some h->let sorted=Hashtbl.fold (fun m sc a->(sc,m)::a) h [] |> List.sort (fun (a,x) (b,y)->if a<>b then compare a b else compare x y) in let n=List.length sorted in let norm i=if i<0 then n+i else i in let s=max 0 (norm si) and e=min (n-1) (norm ei) in if s>e then Resp.Int 0L else let victims=List.mapi (fun i v->(i,v)) sorted |> List.filter (fun (i,_)->i>=s&&i<=e) in List.iter (fun (_,(_,m))->Hashtbl.remove h m) victims; if Hashtbl.length h=0 then remove_all k; Resp.Int (Int64.of_int (List.length victims)))|_->Resp.Error "ERR value is not an integer or out of range")
 | "ZREMRANGEBYRANK"::_, _ -> Resp.Error "ERR wrong number of arguments for 'zremrangebyrank' command"
 | "ZREMRANGEBYSCORE"::_, _::k::lo_s::hi_s::[] ->
   let bound s=let excl=String.length s>0&&s.[0]='(' in let s=if excl then String.sub s 1 (String.length s-1) else s in let v=match String.lowercase_ascii s with "-inf"->neg_infinity|"+inf"|"inf"->infinity|_->(try float_of_string s with _->nan) in (v,excl) in
   let (lo,lo_excl)=bound lo_s and (hi,hi_excl)=bound hi_s in
   if classify_float lo=FP_nan||classify_float hi=FP_nan then Resp.Error "ERR min or max is not a float"
   else (match Hashtbl.find_opt zsets k with None->if exists k then Resp.Error wrong else Resp.Int 0L | Some h->let victims=Hashtbl.fold (fun m sc a->if (if lo_excl then sc>lo else sc>=lo)&&(if hi_excl then sc<hi else sc<=hi) then m::a else a) h [] in List.iter (Hashtbl.remove h) victims; if Hashtbl.length h=0 then remove_all k; Resp.Int (Int64.of_int (List.length victims)))
 | "ZREMRANGEBYSCORE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'zremrangebyscore' command"
 | (("ZRANGEBYSCORE"|"ZREVRANGEBYSCORE") as cmd)::_, _::k::b1::b2::rest ->
   (match Hashtbl.find_opt zsets k with
    | None -> if exists k then Resp.Error wrong else Resp.Array (Some [])
    | Some h ->
      let bound s = let excl=String.length s>0&&s.[0]='(' in let s=if excl then String.sub s 1 (String.length s-1) else s in let v=match String.lowercase_ascii s with "-inf"->neg_infinity|"+inf"|"inf"->infinity|_->(try float_of_string s with _->nan) in (v,excl) in
      let (lo,lo_excl),(hi,hi_excl) = if cmd="ZRANGEBYSCORE" then (bound b1,bound b2) else (bound b2,bound b1) in
      if classify_float lo=FP_nan||classify_float hi=FP_nan then Resp.Error "ERR min or max is not a float"
      else
        let rec opts withscores limit = function
          | [] -> Some (withscores,limit)
          | x::r when String.uppercase_ascii x="WITHSCORES" -> opts true limit r
          | x::off::cnt::r when String.uppercase_ascii x="LIMIT" ->
            (match (try Some (int_of_string off,int_of_string cnt) with _->None) with Some (o,c)->opts withscores (Some (o,c)) r|None->None)
          | _ -> None in
        (match opts false None rest with
         | None -> Resp.Error "ERR syntax error"
         | Some (withscores,limit) ->
           let sorted=Hashtbl.fold (fun m sc a->(sc,m)::a) h []
             |> List.filter (fun (sc,_)->(if lo_excl then sc>lo else sc>=lo)&&(if hi_excl then sc<hi else sc<=hi))
             |> List.sort (fun (a,x) (b,y)->if a<>b then (if cmd="ZRANGEBYSCORE" then compare a b else compare b a) else (if cmd="ZRANGEBYSCORE" then compare x y else compare y x)) in
           let sorted=match limit with None->sorted|Some (off,cnt)->List.mapi (fun i v->(i,v)) sorted |> List.filter (fun (i,_)->i>=off&&(cnt<0||i<off+cnt)) |> List.map snd in
           Resp.Array (Some (List.concat_map (fun (sc,m)->if withscores then [Resp.Bulk (Some m);Resp.Bulk (Some (Printf.sprintf "%g" sc))] else [Resp.Bulk (Some m)]) sorted))))
 | "HLEN"::_, _::k::[] -> (match Hashtbl.find_opt hashes k with Some h->Resp.Int (Int64.of_int (Hashtbl.length h))|None->if exists k then Resp.Error wrong else Resp.Int 0L)
 | "HLEN"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hlen' command"
 | "SCARD"::_, _::k::[] -> (match Hashtbl.find_opt sets k with Some h->Resp.Int (Int64.of_int (Hashtbl.length h))|None->if exists k then Resp.Error wrong else Resp.Int 0L)
 | "SCARD"::_, _ -> Resp.Error "ERR wrong number of arguments for 'scard' command"
 | "ZCARD"::_, _::k::[] -> (match Hashtbl.find_opt zsets k with Some h->Resp.Int (Int64.of_int (Hashtbl.length h))|None->if exists k then Resp.Error wrong else Resp.Int 0L)
 | "ZCARD"::_, _ -> Resp.Error "ERR wrong number of arguments for 'zcard' command"
 | "HEXISTS"::_, _::k::f::[] -> (match Hashtbl.find_opt hashes k with Some h->Resp.Int (if Hashtbl.mem h f then 1L else 0L)|None->if exists k then Resp.Error wrong else Resp.Int 0L)
 | "HEXISTS"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hexists' command"
 | (("INCRBY"|"DECRBY") as cmd)::_, _::k::d::[] -> if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else (match (try Some (Int64.of_string d) with _->None), (match Hashtbl.find_opt tbl k with None->Some 0L|Some v->try Some (Int64.of_string v) with _->None) with Some delta, Some cur->if cmd="DECRBY"&&delta=Int64.min_int then Resp.Error "ERR increment or decrement would overflow" else let delta=if cmd="DECRBY" then Int64.neg delta else delta in if (delta>0L&&cur>Int64.sub Int64.max_int delta)||(delta<0L&&cur<Int64.sub Int64.min_int delta) then Resp.Error "ERR increment or decrement would overflow" else let nv=Int64.add cur delta in Hashtbl.replace tbl k (Int64.to_string nv); Resp.Int nv | _->Resp.Error "ERR value is not an integer or out of range")
 | (("INCRBY"|"DECRBY") as cmd)::_, _ -> Resp.Error ("ERR wrong number of arguments for '" ^ String.lowercase_ascii cmd ^ "' command")
 | "LINDEX"::_, _::k::i::[] -> (match int_of_string_opt i with None->Resp.Error "ERR value is not an integer or out of range"|Some iv->(match Hashtbl.find_opt lists k with None->if exists k then Resp.Error wrong else Resp.Bulk None|Some r->let n=List.length !r in let i=if iv<0 then n+iv else iv in Resp.Bulk (if i<0||i>=n then None else Some (List.nth !r i))))
 | "LINDEX"::_, _ -> Resp.Error "ERR wrong number of arguments for 'lindex' command"
 | "HKEYS"::_, _::k::[] -> (match Hashtbl.find_opt hashes k with None->if exists k then Resp.Error wrong else Resp.Array (Some []) | Some h->Resp.Array (Some (Hashtbl.fold (fun f _ a->Resp.Bulk (Some f)::a) h [])))
 | "HKEYS"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hkeys' command"
 | "HVALS"::_, _::k::[] -> (match Hashtbl.find_opt hashes k with None->if exists k then Resp.Error wrong else Resp.Array (Some []) | Some h->Resp.Array (Some (Hashtbl.fold (fun _ v a->Resp.Bulk (Some v)::a) h [])))
 | "HVALS"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hvals' command"
 | "HMGET"::_, _::k::(_::_ as fs) -> (match Hashtbl.find_opt hashes k with None->if exists k then Resp.Error wrong else Resp.Array (Some (List.map (fun _->Resp.Bulk None) fs)) | Some h->Resp.Array (Some (List.map (fun f->Resp.Bulk (Hashtbl.find_opt h f)) fs)))
 | "HMGET"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hmget' command"
 | "LPUSHX"::_, _::k::(_::_ as vs) -> (match Hashtbl.find_opt lists k with None->if exists k then Resp.Error wrong else Resp.Int 0L | Some r->r:=List.rev vs @ !r; Resp.Int (Int64.of_int (List.length !r)))
 | "RPUSHX"::_, _::k::(_::_ as vs) -> (match Hashtbl.find_opt lists k with None->if exists k then Resp.Error wrong else Resp.Int 0L | Some r->r:=!r@vs; Resp.Int (Int64.of_int (List.length !r)))
 | "LPUSHX"::_, _ -> Resp.Error "ERR wrong number of arguments for 'lpushx' command"
 | "RPUSHX"::_, _ -> Resp.Error "ERR wrong number of arguments for 'rpushx' command"
 | "LSET"::_, _::k::i::v::[] -> (match int_of_string_opt i with None->Resp.Error "ERR value is not an integer or out of range"|Some iv->(match Hashtbl.find_opt lists k with None->if exists k then Resp.Error wrong else Resp.Error "ERR no such key" | Some r->let n=List.length !r in let i=if iv<0 then n+iv else iv in if i<0||i>=n then Resp.Error "ERR index out of range" else (r:=List.mapi (fun j x->if j=i then v else x) !r; Resp.Simple "OK")))
 | "LSET"::_, _ -> Resp.Error "ERR wrong number of arguments for 'lset' command"
 | "LTRIM"::_, _::k::s::e::[] -> (match int_of_string_opt s,int_of_string_opt e with Some si,Some ei->(match Hashtbl.find_opt lists k with None->if exists k then Resp.Error wrong else Resp.Simple "OK" | Some r->let n=List.length !r in let norm i=if i<0 then n+i else i in let s=max 0 (norm si) and e=min (n-1) (norm ei) in let kept=List.mapi (fun i v->(i,v)) !r |> List.filter (fun (i,_)->i>=s&&i<=e) |> List.map snd in if kept=[] then remove_all k else r:=kept; Resp.Simple "OK")|_->Resp.Error "ERR value is not an integer or out of range")
 | "LTRIM"::_, _ -> Resp.Error "ERR wrong number of arguments for 'ltrim' command"
 | "LINSERT"::_, _::k::pos::pivot::v::[] ->
   (match Hashtbl.find_opt lists k with
    | None -> if exists k then Resp.Error wrong else Resp.Int 0L
    | Some r ->
      let pos=String.uppercase_ascii pos in
      if pos<>"BEFORE" && pos<>"AFTER" then Resp.Error "ERR syntax error"
      else if not (List.mem pivot !r) then Resp.Int (-1L)
      else
        let rec go=function
          | [] -> []
          | x::xs when x=pivot -> if pos="BEFORE" then v::x::xs else x::v::xs
          | x::xs -> x::go xs in
        r:=go !r; Resp.Int (Int64.of_int (List.length !r)))
 | "LINSERT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'linsert' command"
 | "LPOS"::_, _::k::v::rest ->
   (match Hashtbl.find_opt lists k with
    | None -> if exists k then Resp.Error wrong else if List.exists (fun x->String.uppercase_ascii x="COUNT") rest then Resp.Array (Some []) else Resp.Bulk None
    | Some r ->
      let rec opts rank count maxlen = function
        | [] -> Some (rank,count,maxlen)
        | x::y::tl when String.uppercase_ascii x="RANK" -> (match (try Some (int_of_string y) with _->None) with Some n when n<>0->opts n count maxlen tl|_->None)
        | x::y::tl when String.uppercase_ascii x="COUNT" -> (match (try Some (int_of_string y) with _->None) with Some n when n>=0->opts rank (Some n) maxlen tl|_->None)
        | x::y::tl when String.uppercase_ascii x="MAXLEN" -> (match (try Some (int_of_string y) with _->None) with Some n when n>=0->opts rank count n tl|_->None)
        | _ -> None in
      (match opts 1 None 0 rest with
       | None -> Resp.Error "ERR syntax error"
       | Some (rank,count,maxlen) ->
         let xs=if maxlen>0 then List.mapi (fun i x->(i,x)) !r |> List.filter (fun (i,_)->i<maxlen) else List.mapi (fun i x->(i,x)) !r in
         let hits=List.filter_map (fun (i,x)->if x=v then Some i else None) xs in
         let hits=if rank<0 then List.rev hits else hits in
         let start=abs rank-1 in
         let hits=List.mapi (fun i x->(i,x)) hits |> List.filter (fun (i,_)->i>=start) |> List.map snd in
         (match count with
          | None -> (match hits with i::_ -> Resp.Int (Int64.of_int i) | [] -> Resp.Bulk None)
          | Some 0 -> Resp.Array (Some (List.map (fun i->Resp.Int (Int64.of_int i)) hits))
          | Some c -> let rec take i=function []->[]|x::tl->if i<=0 then [] else x::take (i-1) tl in Resp.Array (Some (List.map (fun i->Resp.Int (Int64.of_int i)) (take c hits))))))
 | "HINCRBYFLOAT"::_, _::k::f::d::_ ->
   (match (try Some (float_of_string d) with _->None) with
    | None -> Resp.Error "ERR value is not a valid float"
    | Some delta ->
      (match Hashtbl.find_opt hashes k with
       | None -> if exists k then Resp.Error wrong else if classify_float delta=FP_infinite||classify_float delta=FP_nan then Resp.Error "ERR increment would produce NaN or Infinity" else let h=Hashtbl.create 16 in let s=Printf.sprintf "%g" delta in Hashtbl.replace h f s; Hashtbl.replace hashes k h; Resp.Bulk (Some s)
       | Some h ->
         (match (match Hashtbl.find_opt h f with None->Some 0.|Some v->try Some (float_of_string v) with _->None) with
          | None -> Resp.Error "ERR hash value is not a float"
          | Some cur -> let nv=cur+.delta in if classify_float nv=FP_infinite||classify_float nv=FP_nan then Resp.Error "ERR increment would produce NaN or Infinity" else let s=Printf.sprintf "%g" nv in Hashtbl.replace h f s; Resp.Bulk (Some s))))
 | "ZMSCORE"::_, _::k::ms ->
   if ms=[] then Resp.Error "ERR wrong number of arguments for 'zmscore' command"
   else (match Hashtbl.find_opt zsets k with
     | Some h -> Resp.Array (Some (List.map (fun m->Resp.Bulk (match Hashtbl.find_opt h m with Some f->Some (Printf.sprintf "%g" f)|None->None)) ms))
     | None -> if exists k then Resp.Error wrong else Resp.Array (Some (List.map (fun _->Resp.Bulk None) ms)))
 | "SETNX"::_, _::k::v::[] -> if exists k then Resp.Int 0L else (Hashtbl.replace tbl k v; Resp.Int 1L)
 | "SETNX"::_, _ -> Resp.Error "ERR wrong number of arguments for 'setnx' command"
 | "GETDEL"::_, _::k::[] -> if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else (match Hashtbl.find_opt tbl k with Some v->remove_all k; Resp.Bulk (Some v)|None->Resp.Bulk None)
 | "GETDEL"::_, _ -> Resp.Error "ERR wrong number of arguments for 'getdel' command"
 | "HSETNX"::_, _::k::f::v::[] -> (match Hashtbl.find_opt hashes k with Some h->if Hashtbl.mem h f then Resp.Int 0L else (Hashtbl.replace h f v; Resp.Int 1L) | None->if exists k then Resp.Error wrong else let h=Hashtbl.create 16 in Hashtbl.replace h f v; Hashtbl.replace hashes k h; Resp.Int 1L)
 | "HSETNX"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hsetnx' command"
 | "HINCRBY"::_, _::k::f::d::_ -> (match Hashtbl.find_opt hashes k with None->if exists k then Resp.Error wrong else (match (try Some (Int64.of_string d) with _->None) with None->Resp.Error "ERR value is not an integer or out of range"|Some delta->let h=Hashtbl.create 16 in Hashtbl.replace h f (Int64.to_string delta); Hashtbl.replace hashes k h; Resp.Int delta) | Some h->(match (try Some (Int64.of_string d) with _->None), (match Hashtbl.find_opt h f with None->Some 0L|Some v->try Some (Int64.of_string v) with _->None) with Some delta, Some cur->if (delta>0L&&cur>Int64.sub Int64.max_int delta)||(delta<0L&&cur<Int64.sub Int64.min_int delta) then Resp.Error "ERR increment or decrement would overflow" else let nv=Int64.add cur delta in Hashtbl.replace h f (Int64.to_string nv); Resp.Int nv | _->Resp.Error "ERR hash value is not an integer"))
 | "ZINCRBY"::_, _::k::d::m::[] -> (match (try Some (float_of_string d) with _->None) with None->Resp.Error "ERR value is not a valid float"|Some delta->match Hashtbl.find_opt zsets k with None->if exists k then Resp.Error wrong else if classify_float delta=FP_infinite||classify_float delta=FP_nan then Resp.Error "ERR increment would produce NaN or Infinity" else let h=Hashtbl.create 16 in Hashtbl.replace h m delta; Hashtbl.replace zsets k h; Resp.Bulk (Some (Printf.sprintf "%g" delta)) | Some h->let nv=(match Hashtbl.find_opt h m with Some f->f|None->0.)+.delta in if classify_float nv=FP_infinite||classify_float nv=FP_nan then Resp.Error "ERR increment would produce NaN or Infinity" else (Hashtbl.replace h m nv; Resp.Bulk (Some (Printf.sprintf "%g" nv))))
 | "ZINCRBY"::_, _ -> Resp.Error "ERR wrong number of arguments for 'zincrby' command"
 | "INCRBYFLOAT"::_, _::k::d::[] -> if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else (match (try Some (float_of_string d) with _->None), (match Hashtbl.find_opt tbl k with None->Some 0.|Some v->try Some (float_of_string v) with _->None) with Some delta, Some cur->let nv=cur+.delta in if classify_float nv=FP_infinite||classify_float nv=FP_nan then Resp.Error "ERR increment would produce NaN or Infinity" else let s=Printf.sprintf "%g" nv in Hashtbl.replace tbl k s; Resp.Bulk (Some s) | _->Resp.Error "ERR value is not a valid float")
 | "INCRBYFLOAT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'incrbyfloat' command"
 | (("SUNION"|"SINTER"|"SDIFF") as cmd)::_, _::(_::_ as ks) ->
   List.iter (fun k -> ignore (expired k)) ks;
   if List.exists (fun k -> exists k && not (Hashtbl.mem sets k)) ks then Resp.Error wrong
   else
     let members k = match Hashtbl.find_opt sets k with Some h -> Hashtbl.fold (fun v () a -> v::a) h [] | None -> [] in
     let result = match cmd, ks with
       | "SUNION", _ -> List.fold_left (fun a k -> List.fold_left (fun a v -> if List.mem v a then a else v::a) a (members k)) [] ks
       | "SINTER", k::rest -> List.filter (fun v -> List.for_all (fun k2 -> List.mem v (members k2)) rest) (members k)
       | "SDIFF", k::rest -> List.filter (fun v -> not (List.exists (fun k2 -> List.mem v (members k2)) rest)) (members k)
       | _ -> [] in
     Resp.Array (Some (List.map (fun v -> Resp.Bulk (Some v)) result))
 | ((("SUNION"|"SINTER"|"SDIFF") as cmd))::_, _ -> Resp.Error ("ERR wrong number of arguments for '" ^ String.lowercase_ascii cmd ^ "' command")
 | (("SUNIONSTORE"|"SINTERSTORE"|"SDIFFSTORE") as cmd)::_, _::dest::ks ->
   List.iter (fun k -> ignore (expired k)) ks;
   if ks=[] then Resp.Error ("ERR wrong number of arguments for '" ^ String.lowercase_ascii cmd ^ "' command")
   else if List.exists (fun k -> exists k && not (Hashtbl.mem sets k)) ks then Resp.Error wrong
   else
     let members k = match Hashtbl.find_opt sets k with Some h -> Hashtbl.fold (fun v () a -> v::a) h [] | None -> [] in
     let result = match cmd, ks with
       | "SUNIONSTORE", _ -> List.fold_left (fun a k -> List.fold_left (fun a v -> if List.mem v a then a else v::a) a (members k)) [] ks
       | "SINTERSTORE", k::rest -> List.filter (fun v -> List.for_all (fun k2 -> List.mem v (members k2)) rest) (members k)
       | "SDIFFSTORE", k::rest -> List.filter (fun v -> not (List.exists (fun k2 -> List.mem v (members k2)) rest)) (members k)
       | _ -> [] in
     remove_all dest;
     (match result with
      | [] -> ()
      | _ -> let h=Hashtbl.create 16 in List.iter (fun v -> Hashtbl.replace h v ()) result; Hashtbl.replace sets dest h);
     Resp.Int (Int64.of_int (List.length result))
 | ((("SUNIONSTORE"|"SINTERSTORE"|"SDIFFSTORE") as cmd))::_, _ -> Resp.Error ("ERR wrong number of arguments for '" ^ String.lowercase_ascii cmd ^ "' command")
 | "GETSET"::_, _::k::v::[] -> if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else (let old=Hashtbl.find_opt tbl k in remove_all k; Hashtbl.replace tbl k v; Resp.Bulk old)
 | "GETSET"::_, _ -> Resp.Error "ERR wrong number of arguments for 'getset' command"
 | "GETRANGE"::_, _::k::s::e::[] -> (match int_of_string_opt s,int_of_string_opt e with Some si,Some ei->(match Hashtbl.find_opt tbl k with None->if exists k then Resp.Error wrong else Resp.Bulk (Some "")|Some v->let n=String.length v in let norm i=if i<0 then n+i else i in let s=max 0 (norm si) and e=min (n-1) (norm ei) in Resp.Bulk (Some (if s>e||s>=n then "" else String.sub v s (e-s+1))))|_->Resp.Error "ERR value is not an integer or out of range")
 | "GETRANGE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'getrange' command"
 | "SETRANGE"::_, _::k::off::v::[] -> if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else (match (try Some (int_of_string off) with _->None) with Some off when off>=0&&off<=536870911->let old=match Hashtbl.find_opt tbl k with Some o->o|None->"" in let need=off+String.length v in let buf=Bytes.make (max (String.length old) need) '\000' in Bytes.blit_string old 0 buf 0 (String.length old); Bytes.blit_string v 0 buf off (String.length v); let nv=Bytes.to_string buf in Hashtbl.replace tbl k nv; Resp.Int (Int64.of_int (String.length nv)) | _->Resp.Error "ERR offset is out of range")
 | "SETRANGE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'setrange' command"
 | "RENAME"::_, _::a::b::rest ->
   if rest<>[] then Resp.Error "ERR wrong number of arguments for 'rename' command"
   else if a=b then Resp.Error "ERR source and destination objects are the same"
   else if not (exists a) then Resp.Error "ERR no such key"
   else (ignore (expired b); copy_entry a b; remove_all a; Resp.Simple "OK")
 | "RENAMENX"::_, _::a::b::rest ->
   if rest<>[] then Resp.Error "ERR wrong number of arguments for 'renamenx' command"
   else if a=b then Resp.Error "ERR source and destination objects are the same"
   else if not (exists a) then Resp.Error "ERR no such key"
   else (ignore (expired b); if exists b then Resp.Int 0L else (copy_entry a b; remove_all a; Resp.Int 1L))
 | "COPY"::_, _::a::b::rest ->
   let replace = match List.map String.uppercase_ascii rest with [] -> Some false | ["REPLACE"] -> Some true | _ -> None in
   (match replace with
    | None -> Resp.Error "ERR syntax error"
    | Some _ when a=b -> Resp.Error "ERR source and destination objects are the same"
    | Some repl ->
      ignore (expired b);
      if not (exists a) then Resp.Int 0L
      else if exists b && not repl then Resp.Int 0L
      else (copy_entry a b; Resp.Int 1L))
 | "RENAME"::_, _ -> Resp.Error "ERR wrong number of arguments for 'rename' command"
 | "RENAMENX"::_, _ -> Resp.Error "ERR wrong number of arguments for 'renamenx' command"
 | "COPY"::_, _ -> Resp.Error "ERR wrong number of arguments for 'copy' command"
 | (("ZRANK"|"ZREVRANK") as cmd)::_, _::k::m::[] -> (match Hashtbl.find_opt zsets k with None->if exists k then Resp.Error wrong else Resp.Bulk None | Some h->if not (Hashtbl.mem h m) then Resp.Bulk None else let sorted=Hashtbl.fold (fun mm sc a->(sc,mm)::a) h [] |> List.sort (fun (a,x) (b,y)->if a<>b then compare a b else compare x y) in let rec find i=function []->None|(_,mm)::r->if mm=m then Some i else find (i+1) r in (match find 0 sorted with Some i->Resp.Int (Int64.of_int (if cmd="ZREVRANK" then List.length sorted-1-i else i))|None->Resp.Bulk None))
 | (("ZRANK"|"ZREVRANK") as cmd)::_, _ -> Resp.Error ("ERR wrong number of arguments for '"^String.lowercase_ascii cmd^"' command")
 | "ZCOUNT"::_, _::k::lo::hi::[] -> (match Hashtbl.find_opt zsets k with None->if exists k then Resp.Error wrong else Resp.Int 0L | Some h->let bound s=let excl=String.length s>0&&s.[0]='(' in let s=if excl then String.sub s 1 (String.length s-1) else s in let v=match String.lowercase_ascii s with "-inf"->neg_infinity|"+inf"|"inf"->infinity|_->(try float_of_string s with _->nan) in (v,excl) in let (lo,lo_excl)=bound lo and (hi,hi_excl)=bound hi in if classify_float lo=FP_nan||classify_float hi=FP_nan then Resp.Error "ERR min or max is not a float" else Resp.Int (Int64.of_int (Hashtbl.fold (fun _ sc a->if (if lo_excl then sc>lo else sc>=lo)&&(if hi_excl then sc<hi else sc<=hi) then a+1 else a) h 0)))
 | "ZCOUNT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'zcount' command"
 | "INFO"::_, [_] ->
    Resp.Bulk (Some ("# Server\r\nredis_version:7.0.0-ocaml\r\n\r\n"
                     ^ info_replication ()))
 | "INFO"::_, [_;section] ->
    (match String.lowercase_ascii section with
     | "server" ->
       Resp.Bulk (Some "# Server\r\nredis_version:7.0.0-ocaml\r\n")
     | "replication" -> Resp.Bulk (Some (info_replication ()))
     | "default" | "all" | "everything" ->
       Resp.Bulk (Some ("# Server\r\nredis_version:7.0.0-ocaml\r\n\r\n"
                        ^ info_replication ()))
     | _ -> Resp.Bulk (Some ""))
 | "INFO"::_, _ -> Resp.Error "ERR wrong number of arguments for 'info' command"
 | "COMMAND"::_, _ -> command_exec args
 | "MOVE"::_, [_;k;n] -> (match int_of_string_opt n with None->Resp.Error "ERR value is not an integer or out of range"|Some i when i<0||i>=16->Resp.Error "ERR DB index is out of range"|Some i when i = !active_db->Resp.Error "ERR source and destination objects are the same"|Some i->if not (exists k) then Resp.Int 0L else if move_key_to_db k i then Resp.Int 1L else Resp.Int 0L)
 | "MOVE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'move' command"
 | "SELECT"::_, [_;n] -> (match int_of_string_opt n with Some i when i>=0 && i<16 -> switch_db i; global_db:=i; Resp.Simple "OK" | Some _ -> Resp.Error "ERR DB index is out of range" | None -> Resp.Error "ERR value is not an integer or out of range")
 | "SELECT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'select' command"
 | "AUTH"::_, [_;pw] ->
   if acl_auth_ok ~username:"default" ~password:pw
        ~client_info:(Printf.sprintf "id=1 addr=127.0.0.1:0 laddr=127.0.0.1:6379 fd=0 name= age=0 idle=0 flags=N db=%d sub=0 psub=0 multi=-1 qbuf=0 qbuf-free=0 argv-mem=0 multi-mem=0 rbs=65536 rbp=0 obl=0 oll=0 omem=0 tot-mem=0 events=r cmd=auth user=%s redir=-1 resp=%d" !global_db !global_user !global_resp)
   then (global_user:="default"; Resp.Simple "OK")
   else Resp.Error "WRONGPASS invalid username-password pair or user is disabled."
 | "AUTH"::_, [_;u;pw] ->
   if acl_auth_ok ~username:u ~password:pw
        ~client_info:(Printf.sprintf "id=1 addr=127.0.0.1:0 laddr=127.0.0.1:6379 fd=0 name= age=0 idle=0 flags=N db=%d sub=0 psub=0 multi=-1 qbuf=0 qbuf-free=0 argv-mem=0 multi-mem=0 rbs=65536 rbp=0 obl=0 oll=0 omem=0 tot-mem=0 events=r cmd=auth user=%s redir=-1 resp=%d" !global_db !global_user !global_resp)
   then (global_user:=u; Resp.Simple "OK")
   else Resp.Error "WRONGPASS invalid username-password pair or user is disabled."
 | "AUTH"::_, _ -> Resp.Error "ERR wrong number of arguments for 'auth' command"
 | "QUIT"::_, [_] -> Resp.Simple "OK"
 | "QUIT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'quit' command"
 | "RESET"::_, [_] -> switch_db 0; global_db:=0; global_reply_off:=false; global_reply_skip_next:=false; global_script_debug:="NO"; Resp.Simple "RESET"
 | "RESET"::_, _ -> Resp.Error "ERR wrong number of arguments for 'reset' command"
 | "HELLO"::_, _::v::[] -> if v="2"||v="3" then (global_resp:=int_of_string v; Resp.Array (Some [Resp.Bulk (Some "server");Resp.Bulk (Some "redis");Resp.Bulk (Some "version");Resp.Bulk (Some "7.0.0");Resp.Bulk (Some "proto");Resp.Int (Int64.of_string v);Resp.Bulk (Some "id");Resp.Int 1L;Resp.Bulk (Some "mode");Resp.Bulk (Some "standalone");Resp.Bulk (Some "role");Resp.Bulk (Some "master");Resp.Bulk (Some "modules");Resp.Array (Some [])])) else Resp.Error "ERR unsupported protocol version"
 | "HELLO"::_, _ -> Resp.Error "ERR wrong number of arguments for 'hello' command"
 | "CLIENT"::"SETNAME"::_, [_;_;n] when valid_client_name n -> client_name:=Some n;Resp.Simple "OK"
 | "CLIENT"::"SETNAME"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["CLIENT <subcommand> [<arg> ...]. Subcommands are:";"ID\n    Return the connection ID.";"INFO\n    Return information about the current connection.";"LIST [TYPE <type>|ID <id> ...]\n    Return information about client connections.";"KILL <ip:port>|ID <id> [TYPE <type>] [USER <user>] [ADDR <ip:port>] [LADDR <ip:port>] [SKIPME yes|no] [MAXAGE <age>]\n    Kill client connections.";"SETNAME <name>\n    Set the current connection name.";"GETNAME\n    Return the current connection name.";"GETREDIR\n    Return the tracking redirection client ID.";"SETINFO <option> <value>\n    Set client information.";"NO-EVICT ON|OFF\n    Set client eviction protection.";"NO-TOUCH ON|OFF\n    Set client touch protection.";"PAUSE <timeout> [WRITE|ALL]\n    Pause client commands.";"UNPAUSE\n    Resume client commands.";"TRACKING ON|OFF [REDIRECT <id>] [PREFIX <prefix> ...] [BCAST] [OPTIN] [OPTOUT] [NOLOOP]\n    Enable or disable client tracking.";"CACHING YES|NO\n    Enable or disable tracking for the next command.";"REPLY ON|OFF|SKIP\n    Set reply mode for the connection.";"UNBLOCK <id> [TIMEOUT|ERROR]\n    Unblock a client blocked in a blocking command.";"HELP\n    Show this help."]))
 | "CLIENT"::"HELP"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"GETREDIR"::_, [_;_] -> Resp.Int (-1L)
 | "CLIENT"::"GETREDIR"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"GETNAME"::_, [_;_] -> Resp.Bulk !client_name
 | "CLIENT"::"GETNAME"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"ID"::_, [_;_] -> Resp.Int 1L
 | "CLIENT"::"ID"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"INFO"::_, [_;_] -> Resp.Bulk (Some (client_info_string ~flags:("N" ^ (if !global_no_evict then "e" else "") ^ (if !global_no_touch then "T" else "")) ~id:1
      ~addr:"127.0.0.1:0" ~laddr:"127.0.0.1:0" ~fd:(-1) ~name:!client_name
      ~age:(int_of_float (Unix.gettimeofday () -. server_start)) ~idle:0
      ~sub:(List.length default_pubsub_client.pc_subs)
      ~psub:(List.length default_pubsub_client.pc_psubs) ~multi:(-1) ~watch:(List.length !watched) ~lib_name:!global_lib_name ~lib_ver:!global_lib_ver
      ~db:!global_db ~resp:!global_resp ~user:!global_user ~redir:(-1) ~cmd:"client" ~argv_mem:!global_argv_mem ~multi_mem:0 ~omem:(omem_of default_pubsub_client.pc_queue) ~oll:(List.length default_pubsub_client.pc_queue)))
 | "CLIENT"::"INFO"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"LIST"::_, _:: _::rest -> !client_list_hook rest
 | "CLIENT"::"KILL"::_, _:: _::rest -> !client_kill_hook None rest
 | "CLIENT"::"PAUSE"::_, _:: _::rest -> client_pause None rest
 | "CLIENT"::"UNPAUSE"::_, _:: _::rest -> client_unpause rest
 | "CLIENT"::"TRACKING"::_, _::_::mode::_ -> if List.mem (String.uppercase_ascii mode) ["ON";"OFF"] then Resp.Simple "OK" else Resp.Error "ERR syntax error"
 | "CLIENT"::"NO-EVICT"::_, _::_::mode::[] -> (match String.uppercase_ascii mode with "ON" -> global_no_evict:=true; Resp.Simple "OK" | "OFF" -> global_no_evict:=false; Resp.Simple "OK" | _ -> Resp.Error "ERR syntax error")
 | "CLIENT"::"NO-EVICT"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"NO-TOUCH"::_, _::_::mode::[] -> (match String.uppercase_ascii mode with "ON" -> global_no_touch:=true; Resp.Simple "OK" | "OFF" -> global_no_touch:=false; Resp.Simple "OK" | _ -> Resp.Error "ERR syntax error")
 | "CLIENT"::"NO-TOUCH"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"SETINFO"::_, _::_::attr::v::[] -> (match String.uppercase_ascii attr with "LIB-NAME" when valid_lib_value v -> global_lib_name:=v; Resp.Simple "OK" | "LIB-VER" when valid_lib_value v -> global_lib_ver:=v; Resp.Simple "OK" | _ -> Resp.Error "ERR syntax error")
 | "CLIENT"::"SETINFO"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"UNBLOCK"::_, _::_::rest -> client_unblock rest
 | "CLIENT"::"UNBLOCK"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::"REPLY"::_, _::_::mode::[] -> (match String.uppercase_ascii mode with "ON" -> global_reply_off:=false; global_reply_skip_next:=false; Resp.Simple "OK" | "OFF" -> global_reply_off:=true; Resp.Simple "OK" | "SKIP" -> global_reply_skip_next:=true; Resp.Simple "OK" | _ -> Resp.Error "ERR syntax error")
 | "CLIENT"::"REPLY"::_, _ -> Resp.Error "ERR syntax error"
 | "CLIENT"::_, _ -> Resp.Simple "OK"
 | (("SCAN"|"HSCAN"|"SSCAN"|"ZSCAN") as cmd)::_, _::rest ->
   (* Single-shot scan: validate cursor/options, honour MATCH (and TYPE
      for SCAN), return cursor 0 with every match.  COUNT is validated
      but, as in Redis, is only a hint, so it does not truncate. *)
   let arity_err = Resp.Error ("ERR wrong number of arguments for '" ^ String.lowercase_ascii cmd ^ "' command") in
   let valid_cursor s =
     s <> "" && (let rec digits i = i = String.length s || (s.[i] >= '0' && s.[i] <= '9' && digits (i+1)) in digits 0)
     && Int64.of_string_opt s <> None in
   let parse_opts allow_type opts =
     let rec go pat typ = function
       | [] -> Ok (pat, typ)
       | o :: v :: r ->
         (match String.uppercase_ascii o with
          | "MATCH" -> go (Some v) typ r
          | "COUNT" ->
            (match int_of_string_opt v with
             | None -> Error "ERR value is not an integer or out of range"
             | Some n when n < 1 -> Error "ERR syntax error"
             | Some _ -> go pat typ r)
          | "TYPE" when allow_type -> go pat (Some (String.lowercase_ascii v)) r
          | _ -> Error "ERR syntax error")
       | [_] -> Error "ERR syntax error" in
     go None None opts in
   let type_of k =
     if Hashtbl.mem tbl k || Hashtbl.mem hlls k then "string"
     else if Hashtbl.mem hashes k then "hash"
     else if Hashtbl.mem lists k then "list"
     else if Hashtbl.mem sets k then "set"
     else if Hashtbl.mem zsets k then "zset"
     else if Hashtbl.mem streams k then "stream" else "none" in
   let matches pat s = match pat with None -> true | Some p -> glob_match p s in
   let scan_reply items =
     Resp.Array (Some [Resp.Bulk (Some "0"); Resp.Array (Some items)]) in
   (match cmd, rest with
    | "SCAN", cursor :: opts ->
      if not (valid_cursor cursor) then Resp.Error "ERR invalid cursor"
      else (match parse_opts true opts with
        | Error e -> Resp.Error e
        | Ok (pat, typ) ->
          let collect h a = Hashtbl.fold (fun k _ a -> if List.mem k a then a else k :: a) h a in
          let all = collect tbl [] |> collect hashes |> collect lists |> collect sets
                    |> collect zsets |> collect hlls |> collect streams in
          scan_reply (List.sort compare all |> List.filter_map (fun k ->
            if expired k || not (exists k) || not (matches pat k)
               || (match typ with None -> false | Some t -> type_of k <> t)
            then None else Some (Resp.Bulk (Some k)))))
    | "SCAN", [] -> arity_err
    | _, k :: cursor :: opts ->
      if not (valid_cursor cursor) then Resp.Error "ERR invalid cursor"
      else (match parse_opts false opts with
        | Error e -> Resp.Error e
        | Ok (pat, _) ->
          ignore (expired k);
          (match cmd with
           | "HSCAN" ->
             (match Hashtbl.find_opt hashes k with
              | Some h -> scan_reply (Hashtbl.fold (fun f v a -> if matches pat f then (f, v) :: a else a) h []
                  |> List.sort compare
                  |> List.concat_map (fun (f, v) -> [Resp.Bulk (Some f); Resp.Bulk (Some v)]))
              | None -> if exists k then Resp.Error wrong else scan_reply [])
           | "SSCAN" ->
             (match Hashtbl.find_opt sets k with
              | Some h -> scan_reply (Hashtbl.fold (fun v _ a -> if matches pat v then v :: a else a) h []
                  |> List.sort compare |> List.map (fun v -> Resp.Bulk (Some v)))
              | None -> if exists k then Resp.Error wrong else scan_reply [])
           | _ (* ZSCAN *) ->
             (match Hashtbl.find_opt zsets k with
              | Some h -> scan_reply (Hashtbl.fold (fun m sc a -> if matches pat m then (m, sc) :: a else a) h []
                  |> List.sort compare
                  |> List.concat_map (fun (m, sc) -> [Resp.Bulk (Some m); Resp.Bulk (Some (Printf.sprintf "%g" sc))]))
              | None -> if exists k then Resp.Error wrong else scan_reply [])))
    | _ -> arity_err)
 | "OBJECT"::"IDLETIME"::_, _::_::k::[] -> if expired k || not (exists k) then Resp.Bulk None else Resp.Int (Int64.of_int (max 0 (int_of_float (Unix.gettimeofday () -. (match Hashtbl.find_opt key_access k with Some t -> t | None -> Unix.gettimeofday ())))))
 | "OBJECT"::"REFCOUNT"::_, _::_::k::[] ->
   if expired k || not (exists k) then Resp.Bulk None
   else Resp.Int (object_refcount k)
 | "OBJECT"::"ENCODING"::_, _::_::k::[] ->
   if expired k || not (exists k) then Resp.Bulk None
   else Resp.Bulk (Some (object_encoding k))
 | "OBJECT"::"FREQ"::_, _::_::k::[] ->
   if not (lfu_enabled ()) then
     Resp.Error "ERR An LFU maxmemory policy not selected, access frequency not tracked. Please note that when switching between policies at runtime LRU and LFU data will take some time to adjust."
   else if expired k || not (exists k) then Resp.Bulk None
   else Resp.Int (Int64.of_int (match Hashtbl.find_opt key_freq k with
     | Some entry -> lfu_decayed entry
     | None -> 5 (* created before LFU was selected: LFU_INIT_VAL *)))
 | "OBJECT"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["OBJECT <subcommand> [<arg> ...]. Subcommands are:";"ENCODING <key>\n    Return the kind of internal representation used to store the value associated with a key.";"FREQ <key>\n    Return the access frequency counter of a key.";"HELP\n    Return this help.";"IDLETIME <key>\n    Return the idle time of a key.";"REFCOUNT <key>\n    Return the number of references of the value associated with the specified key."]))
 | "OBJECT"::_, _ -> Resp.Error "ERR syntax error"
 | "MEMORY"::"USAGE"::_, _::_::k::rest ->
   let samples = match rest with
     | [] -> Some 5
     | [opt; n] when String.uppercase_ascii opt = "SAMPLES" ->
       (match int_of_string_opt n with Some n when n >= 0 -> Some n | _ -> None)
     | _ -> None in
   (match samples with
    | None -> (match rest with
        | [opt; _] when String.uppercase_ascii opt = "SAMPLES" ->
          Resp.Error "ERR value is not an integer or out of range"
        | _ -> Resp.Error "ERR syntax error")
    | Some samples ->
      if expired k || not (exists k) then Resp.Bulk None
      else Resp.Int (Int64.of_int (memory_usage k samples)))
 | "MEMORY"::"DOCTOR"::_, [_;_] -> Resp.Simple (memory_doctor ())
 | "MEMORY"::"STATS"::_, [_;_] -> memory_stats ()
 | "MEMORY"::"MALLOC-STATS"::_, [_;_] -> Resp.Bulk (Some (memory_malloc_stats ()))
 | "MEMORY"::"PURGE"::_, [_;_] ->
   (* Redis asks jemalloc to purge dirty pages back to the OS; the
      OCaml analogue is a full major collection plus heap compaction,
      which releases free heap chunks.  Live data is untouched. *)
   Gc.compact (); Resp.Simple "OK"
 | "MEMORY"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["MEMORY <subcommand> [<arg> ...]. Subcommands are:";"DOCTOR\n    Return a memory problems report.";"HELP\n    Return this help.";"MALLOC-STATS\n    Return allocator internal stats.";"PURGE\n    Ask the allocator to release free memory.";"STATS\n    Return memory usage details.";"USAGE <key> [SAMPLES <count>]\n    Return the memory usage in bytes of a key."]))
 | "MEMORY"::_, _ -> Resp.Error "ERR syntax error"
 | "ACL"::"CAT"::_, _::_::rest -> acl_cat rest
 | "ACL"::"WHOAMI"::_, [_;_] -> Resp.Bulk (Some !global_user)
 | "ACL"::"LIST"::_, [_;_] -> acl_list ()
 | "ACL"::"USERS"::_, [_;_] -> acl_users_resp ()
 | "ACL"::"SETUSER"::_, _::_::name::rules -> acl_setuser name rules
 | "ACL"::"DELUSER"::_, _::_::names -> if List.mem "default" names then Resp.Error "ERR The 'default' user cannot be removed" else Resp.Int (Int64.of_int (List.fold_left (fun a n->if Hashtbl.mem acl_users n then (Hashtbl.remove acl_users n;a+1) else a) 0 names))
 | "ACL"::"LOAD"::_, [_;_] -> Resp.Error "ERR This Redis instance is not configured to use an ACL file. You may want to specify users via the ACL SETUSER command and then issue a CONFIG REWRITE (if you have a Redis configuration file) in order to store users in the Redis configuration."
 | "ACL"::"LOG"::_, _::_::rest -> acl_log rest
 | "ACL"::"GENPASS"::_, _::_::rest -> acl_genpass rest
 | "ACL"::"GETUSER"::_, [_;_;name] -> acl_getuser name
 | "ACL"::"SAVE"::_, [_;_] -> Resp.Error "ERR This Redis instance is not configured to use an ACL file. You may want to specify users via the ACL SETUSER command and then issue a CONFIG REWRITE (if you have a Redis configuration file) in order to store users in the Redis configuration."
 | "ACL"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["ACL <subcommand> [<arg> ...]. Subcommands are:";"CAT [<category>]\n    Return a list of categories, or commands in a category.";"DRYRUN <username> <command> [<arg> ...]\n    Simulate command execution for a user.";"DELUSER <username> [<username> ...]\n    Delete a list of users.";"GENPASS [<bits>]\n    Generate a pseudorandom secure password to use for ACL users.";"GETUSER <username>\n    Return the rules for a specific user.";"HELP\n    Return this help.";"LIST\n    Return a list of all users and their rules.";"LOAD\n    Reload users from the configured ACL file.";"LOG [<count>|RESET]\n    Return a log of ACL security events.";"SAVE\n    Save users to the configured ACL file.";"SETUSER <username> [<rule> ...]\n    Create or modify a user.";"USERS\n    Return a list of all users.";"WHOAMI\n    Return the current user."]))
 | "ACL"::"DRYRUN"::_, _::_::user::cmd::_ -> (match Hashtbl.find_opt acl_users user with None->Resp.Error (Printf.sprintf "ERR User '%s' not found" user)|Some u->if not u.au_enabled then Resp.Bulk (Some "This user is disabled") else if List.mem "+@all" u.au_command_rules || List.mem ("+"^String.lowercase_ascii cmd) u.au_command_rules then Resp.Bulk (Some "OK") else Resp.Bulk (Some (Printf.sprintf "This user has no permissions to run the '%s' command" (String.lowercase_ascii cmd))))
 | "ACL"::_, _ -> Resp.Error "ERR syntax error"
 | "FUNCTION"::_, _::rest -> function_command rest
 | "EVAL"::_, _::rest -> eval_command ~sha:false rest
 | "EVALSHA"::_, _::rest -> eval_command ~sha:true rest
 | "EVAL_RO"::_, _::rest -> eval_command ~sha:false ~readonly:true rest
 | "EVALSHA_RO"::_, _::rest -> eval_command ~sha:true ~readonly:true rest
 | "SCRIPT"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s -> Resp.Bulk (Some s)) ["SCRIPT <subcommand> [<arg> ...]. Subcommands are:";"DEBUG <YES|SYNC|NO>\n    Set the debug mode for executed scripts.";"EXISTS <sha1> [<sha1> ...]\n    Check existence of scripts in the script cache.";"FLUSH [ASYNC|SYNC]\n    Flush the Lua scripts cache.";"HELP\n    Print this help.";"KILL\n    Kill the currently executing script.";"LOAD <script>\n    Load a script into the scripts cache without executing it."]))
 | "SCRIPT"::"HELP"::_, _ -> Resp.Error "ERR syntax error"
 | "SCRIPT"::"LOAD"::_, [_;_;script] -> Hashtbl.replace script_cache (sha1_hex script) script; Resp.Bulk (Some (sha1_hex script))
 | "SCRIPT"::"EXISTS"::_, _::_::shas -> Resp.Array (Some (List.map (fun h -> Resp.Int (if Hashtbl.mem script_cache (String.lowercase_ascii h) then 1L else 0L)) shas))
 | "SCRIPT"::"FLUSH"::_, [_;_] -> Hashtbl.clear script_cache; Resp.Simple "OK"
 | "SCRIPT"::"KILL"::_, [_;_] ->
   (match !running_function with
    | Some rf when rf.rf_kind = "script" && rf.rf_writes ->
      Resp.Error "UNKILLABLE Sorry the script already executed write commands against the dataset. You can either wait the script termination or kill the server in a hard way using the SHUTDOWN NOSAVE command."
    | Some rf when rf.rf_kind = "script" ->
      rf.rf_kill <- true;
      rf.rf_kill_msg <- "ERR Script killed by user with SCRIPT KILL";
      Resp.Simple "OK"
    | _ -> Resp.Error "NOTBUSY No scripts in execution right now.")
 | "SCRIPT"::"DEBUG"::_, [_;_;mode] -> (match String.uppercase_ascii mode with ("YES"|"SYNC"|"NO") as m -> global_script_debug := m; Resp.Simple "OK" | _ -> Resp.Error "ERR Use SCRIPT DEBUG YES/SYNC/NO")
 | "SCRIPT"::_, _ -> Resp.Error "ERR syntax error"
 | "FCALL"::_, _::rest -> fcall_command ~readonly:false rest
 | "FCALL_RO"::_, _::rest -> fcall_command ~readonly:true rest
 | "SLOWLOG"::"GET"::_, [_;_;] -> Resp.Array (Some [])
 | "SLOWLOG"::"GET"::_, [_;_;n] ->
   (match int_of_string_opt n with
    | Some _ -> Resp.Array (Some [])
    | None -> Resp.Error "ERR value is not an integer or out of range")
 | "SLOWLOG"::"LEN"::_, [_;_] -> Resp.Int 0L
 | "SLOWLOG"::"RESET"::_, [_;_] -> Resp.Simple "OK"
 | "SLOWLOG"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["SLOWLOG <subcommand> [<arg> ...]. Subcommands are:";"GET [<count>]\n    Return top <count> entries from the slowlog (default: 10, -1 means all).";"HELP\n    Return this help.";"LEN\n    Return the length of the slowlog.";"RESET\n    Reset the slowlog."]))
 | "SLOWLOG"::_, _ -> Resp.Error "ERR unknown subcommand or wrong number of arguments"
 | "LATENCY"::"LATEST"::_, [_;_] -> Resp.Array (Some [])
 | "LATENCY"::"HISTOGRAM"::_, _::_::_ -> Resp.Array (Some [])
 | "LATENCY"::"HISTORY"::_, [_;_;_] -> Resp.Array (Some [])
 | "LATENCY"::"RESET"::_, _::_::_ -> Resp.Int 0L
 | "LATENCY"::"DOCTOR"::_, [_;_] -> Resp.Bulk (Some "No latency events.")
 | "LATENCY"::"GRAPH"::_, [_;_;_] -> Resp.Error "ERR No latency samples available for this event."
 | "LATENCY"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["LATENCY <subcommand> [<arg> ...]. Subcommands are:";"DOCTOR\n    Return a latency problems report.";"HELP\n    Return this help.";"GRAPH <event>\n    Return a latency graph for the event.";"HISTOGRAM [<event> ...]\n    Return a histogram of latencies for the specified events.";"HISTORY <event>\n    Return timestamp-latency samples for the event.";"LATEST\n    Return the latest latency samples for all events.";"RESET [<event> ...]\n    Reset latency data of one or more events."]))
 | "LATENCY"::_, _ -> Resp.Error "ERR unknown subcommand or wrong number of arguments"
 | "CONFIG"::"GET"::_, _::_::pat::[] ->
   let params = [ ("dir", !config_dir);
                  ("appendfilename", !config_appendfilename);
                  ("appendonly", !config_appendonly);
                  ("dbfilename", !config_dbfilename);
                  ("maxmemory-policy", !maxmemory_policy);
                  ("lfu-log-factor", string_of_int !lfu_log_factor);
                  ("lfu-decay-time", string_of_int !lfu_decay_time) ] in
   let glob pat s =
     (* only '*' wildcard, as used by CONFIG GET patterns here *)
     let rec go pi si =
       if pi = String.length pat then si = String.length s
       else if pat.[pi] = '*' then
         go (pi + 1) si || (si < String.length s && go pi (si + 1))
       else si < String.length s && pat.[pi] = s.[si] && go (pi + 1) (si + 1) in
     go 0 0 in
   Resp.Array (Some (List.concat_map (fun (n, v) ->
     if glob (String.lowercase_ascii pat) n
     then [Resp.Bulk (Some n); Resp.Bulk (Some v)] else []) params))
 | "CONFIG"::"SET"::_, _::_::rest ->
   let rec pairs = function
     | [] -> Resp.Simple "OK"
     | name :: value :: r ->
       (match String.lowercase_ascii name with
        | "dir" -> config_dir := value; pairs r
        | "appendfilename" -> config_appendfilename := value; pairs r
        | "dbfilename" -> config_dbfilename := value; pairs r
        | "appendonly" ->
          let v = String.lowercase_ascii value in
          if v = "yes" || v = "no"
          then (config_appendonly := v; pairs r)
          else Resp.Error "ERR Invalid argument 'appendonly' for CONFIG SET"
        | "maxmemory-policy" ->
          let v = String.lowercase_ascii value in
          if List.mem v [ "noeviction"; "allkeys-lru"; "volatile-lru";
                          "allkeys-random"; "volatile-random";
                          "volatile-ttl"; "allkeys-lfu"; "volatile-lfu" ]
          then (maxmemory_policy := v; pairs r)
          else Resp.Error "ERR Invalid argument 'maxmemory-policy' for CONFIG SET"
        | "lfu-log-factor" ->
          (match int_of_string_opt value with
           | Some n when n >= 0 -> lfu_log_factor := n; pairs r
           | _ -> Resp.Error "ERR Invalid argument 'lfu-log-factor' for CONFIG SET")
        | "lfu-decay-time" ->
          (match int_of_string_opt value with
           | Some n when n >= 0 -> lfu_decay_time := n; pairs r
           | _ -> Resp.Error "ERR Invalid argument 'lfu-decay-time' for CONFIG SET")
        | _ -> Resp.Error ("ERR Unsupported CONFIG parameter: " ^ name))
     | [ _ ] -> Resp.Error "ERR syntax error" in
   pairs rest
 | "CONFIG"::"RESETSTAT"::_, [_;_] -> Resp.Simple "OK"
 | "CONFIG"::"REWRITE"::_, [_;_] -> Resp.Simple "OK"
 | "CONFIG"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["CONFIG <subcommand> [<arg> ...]. Subcommands are:";"GET <pattern>\n    Return the value of configuration parameters matching the pattern.";"HELP\n    Return this help.";"RESETSTAT\n    Reset the statistics reported by the INFO command.";"REWRITE\n    Rewrite the configuration file with the current configuration.";"SET <parameter> <value> [<parameter> <value> ...]\n    Set configuration parameters to the given values."]))
 | "CONFIG"::_, _ -> Resp.Error "ERR unknown subcommand or wrong number of arguments"
 | "LASTSAVE"::_, [_] -> Resp.Int (Int64.of_float (Unix.gettimeofday()))
 | "LASTSAVE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'lastsave' command"
 | "ROLE"::_, [_] -> Resp.Array (Some [Resp.Bulk (Some "master"); Resp.Int 0L; Resp.Array (Some [])])
 | "ROLE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'role' command"
 | "CLUSTER"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["CLUSTER <subcommand> [<arg> ...]. Subcommands are:";"ADDSLOTS <slot> [<slot> ...]\n    Assign hash slots to the receiving node.";"ADDSLOTSRANGE <start-slot> <end-slot> [<start-slot> <end-slot> ...]\n    Assign hash slot ranges to the receiving node.";"BUMPEPOCH\n    Advance the cluster config epoch.";"COUNT-FAILURE-REPORTS <node-id>\n    Return the number of failure reports for a node.";"COUNTKEYSINSLOT <slot>\n    Return the number of keys in a hash slot.";"DELSLOTS <slot> [<slot> ...]\n    Remove hash slots from the receiving node.";"DELSLOTSRANGE <start-slot> <end-slot> [<start-slot> <end-slot> ...]\n    Remove hash slot ranges from the receiving node.";"FAILOVER [FORCE|TAKEOVER]\n    Manually fail over the cluster master.";"FLUSHSLOTS\n    Remove all hash slots from the receiving node.";"FORGET <node-id>\n    Remove a node from the cluster nodes table.";"GETKEYSINSLOT <slot> <count>\n    Return key names in a hash slot.";"HELP\n    Print this help.";"INFO\n    Return info about the cluster.";"KEYSLOT <key>\n    Return the hash slot of a key.";"LINKS\n    Return cluster link information.";"MEET <ip> <port> [<bus-port>]\n    Connect to another cluster node.";"MYID\n    Return the node id.";"MYSHARDID\n    Return the shard id of the node.";"NODES\n    Return cluster configuration.";"REPLICAS <node-id>\n    List replica nodes of a master.";"REPLICATE <node-id>\n    Reconfigure a node as a replica of a master.";"RESET [HARD|SOFT]\n    Reset the cluster state of a node.";"SAVECONFIG\n    Save the cluster configuration to disk.";"SET-CONFIG-EPOCH <config-epoch>\n    Set the cluster config epoch.";"SETSLOT <slot> IMPORTING|MIGRATING|STABLE|NODE [<node-id>]\n    Bind a hash slot to a node.";"SHARDS\n    Return cluster shard information.";"SLAVES <node-id>\n    List replica nodes of a master.";"SLOTS\n    Return cluster slot information."]))
 | "CLUSTER"::_, _::_::_ -> Resp.Error "ERR This instance has cluster support disabled"
 | "CLUSTER"::_, _ -> Resp.Error "ERR wrong number of arguments for 'cluster' command"
 | ("READONLY"|"READWRITE")::_, [_] -> Resp.Error "ERR This instance has cluster support disabled"
 | (("READONLY"|"READWRITE") as cmd)::_, _ -> Resp.Error ("ERR wrong number of arguments for '" ^ String.lowercase_ascii cmd ^ "' command")
 | "ASKING"::_, [_] -> Resp.Simple "OK"
 | "ASKING"::_, _ -> Resp.Error "ERR wrong number of arguments for 'asking' command"
 | ("REPLICAOF"|"SLAVEOF")::_, [_; host; port_s] ->
   if String.uppercase_ascii host = "NO"
      && String.uppercase_ascii port_s = "ONE" then Resp.Simple "OK"
   else (match int_of_string_opt port_s with
     | Some port when port >= 1 && port <= 65535 -> Resp.Simple "OK"
     | _ -> Resp.Error "ERR Invalid master port")
 | (("REPLICAOF"|"SLAVEOF") as cmd)::_, _ ->
   Resp.Error ("ERR wrong number of arguments for '"
               ^ String.lowercase_ascii cmd ^ "' command")
 | "FAILOVER"::_, [_] -> Resp.Error "ERR FAILOVER is not supported in standalone mode"
 | "FAILOVER"::_, _ -> Resp.Error "ERR wrong number of arguments for 'failover' command"
 | "BGREWRITEAOF"::_, [_] -> Resp.Simple "Background append only file rewriting started"
 | "BGREWRITEAOF"::_, _ -> Resp.Error "ERR wrong number of arguments for 'bgrewriteaof' command"
 | "WAIT"::_, [_; num_s; timeout_s] ->
   (match Int64.of_string_opt num_s, Int64.of_string_opt timeout_s with
    | None, _ | _, None ->
      Resp.Error "ERR value is not an integer or out of range"
    | Some num, Some timeout ->
      (* Standalone: no replicas ever acknowledge.  With a positive
         timeout and num > 0, wait it out (capped at 60s) then report 0;
         timeout 0 would block forever in Redis, so report 0 at once
         instead of hanging the single-threaded server. *)
      if num > 0L && timeout > 0L then
        Unix.sleepf (min 60. (Int64.to_float timeout /. 1000.));
      Resp.Int 0L)
 | "WAIT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'wait' command"
 | "WAITAOF"::_, [_; numlocal_s; numreplicas_s; timeout_s] ->
   (match Int64.of_string_opt numlocal_s, Int64.of_string_opt numreplicas_s,
          Int64.of_string_opt timeout_s with
    | Some _, Some _, Some _ -> Resp.Array (Some [Resp.Int 0L; Resp.Int 0L])
    | _ -> Resp.Error "ERR value is not an integer or out of range")
 | "WAITAOF"::_, _ -> Resp.Error "ERR wrong number of arguments for 'waitaof' command"
 | "SYNC"::_, [_] -> Resp.Error "ERR SYNC is not supported in standalone mode"
 | "SYNC"::_, _ -> Resp.Error "ERR wrong number of arguments for 'sync' command"
 | "PSYNC"::_, [_;_;_] -> Resp.Error "ERR PSYNC is not supported in standalone mode"
 | "PSYNC"::_, _ -> Resp.Error "ERR wrong number of arguments for 'psync' command"
 | "MIGRATE"::_, _::_::_::_::_::_::_ -> Resp.Error "ERR MIGRATE is not supported in standalone mode"
 | "MIGRATE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'migrate' command"
 | "REPLCONF"::_, _::_::_::rest when List.length rest mod 2 = 0 -> Resp.Simple "OK"
 | "REPLCONF"::_, _ -> Resp.Error "ERR wrong number of arguments for 'replconf' command"
 | "DEBUG"::"OBJECT"::_, [_;_;k] ->
   if expired k || not (exists k) then Resp.Error "ERR no such key"
   else
     let idle = max 0 (int_of_float (Unix.gettimeofday () -.
       (match Hashtbl.find_opt key_access k with
        | Some t -> t | None -> Unix.gettimeofday ()))) in
     Resp.Simple (Printf.sprintf
       "Value at:0x0 refcount:%Ld encoding:%s serializedlength:%d lru:0 lru_seconds_idle:%d"
       (object_refcount k) (object_encoding k) (object_payload_len k) idle)
 | "DEBUG"::"SLEEP"::_, [_;_;secs] ->
   (match float_of_string_opt secs with
    | Some d when d >= 0. && d = d && d <> infinity ->
      Unix.sleepf d; Resp.Simple "OK"
    | _ -> Resp.Error "ERR value is not a valid float")
 | "DEBUG"::"DIGEST"::_, [_;_] -> Resp.Bulk (Some (bytes_to_hex (db_digest ())))
 | "DEBUG"::"DIGEST-VALUE"::_, [_;_;k] ->
   if expired k || not (exists k) then Resp.Error "ERR no such key"
   else Resp.Bulk (Some (bytes_to_hex (value_digest k)))
 | "DEBUG"::"SDSLEN"::_, [_;_;k] -> if exists k then Resp.Array (Some [Resp.Bulk (Some "key");Resp.Bulk (Some k);Resp.Bulk (Some "key_sds_len");Resp.Int (Int64.of_int (String.length k));Resp.Bulk (Some "key_sds_avail");Resp.Int 0L;Resp.Bulk (Some "val_sds_len");Resp.Int (Int64.of_int (match Hashtbl.find_opt tbl k with Some x->String.length x|None->0));Resp.Bulk (Some "val_sds_avail");Resp.Int 0L]) else Resp.Error "ERR no such key"
 | "DEBUG"::"POPULATE"::_, _::_::count_s::rest ->
   (* DEBUG POPULATE <count> [<prefix>] [<size>]: create count string
      keys "<prefix>:<i>" (i from 0) holding a random value of <size>
      bytes; defaults prefix "key", size 10.  Existing keys of any
      type are overwritten, as in Redis. *)
   let prefix, size_s = match rest with
     | [] -> ("key", None)
     | [pfx] -> (pfx, None)
     | [pfx; sz] -> (pfx, Some sz)
     | _ -> ("", Some "") in
   (match Int64.of_string_opt count_s,
          (match size_s with None -> Some 10L | Some sz -> Int64.of_string_opt sz) with
    | Some count, Some size when count >= 0L && count <= 10000000L && size >= 0L && size <= 10000000L
        && List.length rest <= 2 ->
      let alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789" in
      for i = 0 to Int64.to_int count - 1 do
        let k = Printf.sprintf "%s:%d" prefix i in
        let v = String.init (Int64.to_int size)
            (fun _ -> alphabet.[Random.int (String.length alphabet)]) in
        remove_all k; Hashtbl.replace tbl k v
      done;
      Resp.Simple "OK"
    | _ -> Resp.Error "ERR value is not an integer or out of range")
 | "DEBUG"::"RELOAD"::opts, _::_::_ ->
   (* DEBUG RELOAD [MERGE|NOFLUSH|NOSAVE ...]: as in Redis, save the
      dataset to dir/dbfilename (unless NOSAVE), empty it (unless
      NOFLUSH) and load the file back; NOFLUSH without MERGE fails on
      a duplicate key, MERGE lets file keys overwrite current ones.
      The on-disk form here is OCaml Marshal of the DB snapshots, not
      RDB (honest partial alignment: save/empty/load/merge and its
      observable result match, the file format does not).  Unlike
      Redis, which flushes before loading and dies on a bad file or
      duplicate, a failure here leaves the dataset untouched. *)
   if List.exists (fun o -> not (List.mem o ["MERGE"; "NOFLUSH"; "NOSAVE"])) opts
   then Resp.Error "ERR DEBUG RELOAD only supports the MERGE, NOFLUSH and NOSAVE options."
   else
   let flush = not (List.mem "NOFLUSH" opts) in
   let save = not (List.mem "NOSAVE" opts) in
   let merge = List.mem "MERGE" opts in
   let backup_db = !active_db in
   db_snapshots.(backup_db) <- Some (snapshot_current ());
   let path =
     if Filename.is_relative !config_dbfilename
     then Filename.concat !config_dir !config_dbfilename
     else !config_dbfilename in
   let copy_snapshot s = {
     s_tbl = Hashtbl.copy s.s_tbl; s_hashes = Hashtbl.copy s.s_hashes;
     s_lists = Hashtbl.copy s.s_lists; s_sets = Hashtbl.copy s.s_sets;
     s_zsets = Hashtbl.copy s.s_zsets; s_hlls = Hashtbl.copy s.s_hlls;
     s_streams = Hashtbl.copy s.s_streams;
     s_stream_meta = Hashtbl.copy s.s_stream_meta;
     s_expiry = Hashtbl.copy s.s_expiry; s_hexpiry = Hashtbl.copy s.s_hexpiry;
     s_groups = Hashtbl.copy s.s_groups; s_pel_meta = Hashtbl.copy s.s_pel_meta;
     s_group_last = Hashtbl.copy s.s_group_last;
     s_group_entries_read = Hashtbl.copy s.s_group_entries_read;
     s_consumers = Hashtbl.copy s.s_consumers;
     s_key_access = Hashtbl.copy s.s_key_access;
     s_key_freq = Hashtbl.copy s.s_key_freq } in
   let snapshot_keys s =
     let acc = Hashtbl.create 64 in
     let add k _ = Hashtbl.replace acc k () in
     Hashtbl.iter add s.s_tbl; Hashtbl.iter add s.s_hashes;
     Hashtbl.iter add s.s_lists; Hashtbl.iter add s.s_sets;
     Hashtbl.iter add s.s_zsets; Hashtbl.iter add s.s_hlls;
     Hashtbl.iter add s.s_streams;
     Hashtbl.fold (fun k () a -> k :: a) acc [] in
   let merge_into dst src =
     List.iter (fun k ->
       snapshot_purge dst k;
       (match Hashtbl.find_opt src.s_tbl k with
        | Some v -> Hashtbl.replace dst.s_tbl k v | None -> ());
       (match Hashtbl.find_opt src.s_hashes k with
        | Some v -> Hashtbl.replace dst.s_hashes k v | None -> ());
       (match Hashtbl.find_opt src.s_lists k with
        | Some v -> Hashtbl.replace dst.s_lists k v | None -> ());
       (match Hashtbl.find_opt src.s_sets k with
        | Some v -> Hashtbl.replace dst.s_sets k v | None -> ());
       (match Hashtbl.find_opt src.s_zsets k with
        | Some v -> Hashtbl.replace dst.s_zsets k v | None -> ());
       (match Hashtbl.find_opt src.s_hlls k with
        | Some v -> Hashtbl.replace dst.s_hlls k v | None -> ());
       (match Hashtbl.find_opt src.s_streams k with
        | Some v -> Hashtbl.replace dst.s_streams k v | None -> ());
       (match Hashtbl.find_opt src.s_stream_meta k with
        | Some v -> Hashtbl.replace dst.s_stream_meta k v | None -> ());
       (match Hashtbl.find_opt src.s_expiry k with
        | Some v -> Hashtbl.replace dst.s_expiry k v | None -> ());
       Hashtbl.iter (fun (kk, f) v ->
         if kk = k then Hashtbl.replace dst.s_hexpiry (kk, f) v) src.s_hexpiry;
       Hashtbl.iter (fun (kk, g) v ->
         if kk = k then Hashtbl.replace dst.s_groups (kk, g) v) src.s_groups;
       Hashtbl.iter (fun (kk, g, id) v ->
         if kk = k then Hashtbl.replace dst.s_pel_meta (kk, g, id) v)
         src.s_pel_meta;
       Hashtbl.iter (fun (kk, g) v ->
         if kk = k then Hashtbl.replace dst.s_group_last (kk, g) v)
         src.s_group_last;
       Hashtbl.iter (fun (kk, g) v ->
         if kk = k then Hashtbl.replace dst.s_group_entries_read (kk, g) v)
         src.s_group_entries_read;
       Hashtbl.iter (fun (kk, g, cn) v ->
         if kk = k then Hashtbl.replace dst.s_consumers (kk, g, cn) v)
         src.s_consumers;
       (match Hashtbl.find_opt src.s_key_access k with
        | Some v -> Hashtbl.replace dst.s_key_access k v | None -> ());
       (match Hashtbl.find_opt src.s_key_freq k with
        | Some v -> Hashtbl.replace dst.s_key_freq k v | None -> ()))
       (snapshot_keys src) in
   (try
      if save then begin
        let oc = open_out_bin path in
        Fun.protect ~finally:(fun () -> close_out oc)
          (fun () -> Marshal.to_channel oc db_snapshots [])
      end;
      let ic = open_in_bin path in
      let loaded : db_snapshot option array =
        Fun.protect ~finally:(fun () -> close_in ic)
          (fun () -> Marshal.from_channel ic) in
      if Array.length loaded <> 16 then failwith "bad snapshot file";
      let result =
        if flush then loaded
        else Array.init 16 (fun i ->
          let dst = match db_snapshots.(i) with
            | Some s -> copy_snapshot s | None -> empty_snapshot () in
          (match loaded.(i) with
           | None -> ()
           | Some src ->
             if not merge
                && List.exists (snapshot_exists dst) (snapshot_keys src)
             then failwith "duplicate key (use MERGE to allow overwriting)";
             merge_into dst src);
          Some dst) in
      Array.blit result 0 db_snapshots 0 16;
      active_db := backup_db;
      (match db_snapshots.(backup_db) with
       | Some snap -> restore_snapshot snap
       | None -> clear_current ());
      Resp.Simple "OK"
    with e ->
      Resp.Error ("ERR DEBUG RELOAD failed: " ^ Printexc.to_string e))
 | "DEBUG"::"HTSTATS"::_, [_;_;dbid_s] | "DEBUG"::"HTSTATS"::_, [_;_;dbid_s;("FULL"|"full")] ->
     (* DEBUG HTSTATS <dbid> [full]: stats for a database's main hash
        table, as in Redis (the key form is HTSTATS-KEY). Counts are
        the real distinct-key totals per type; bucket distribution is
        not exposed by OCaml Hashtbl, so it is not faked. *)
     (match int_of_string_opt dbid_s with
      | Some dbid when dbid >= 0 && dbid < 16 ->
        let (n_str, n_hash, n_list, n_set, n_zset, n_stream) =
          if dbid = !active_db then
            (Hashtbl.length tbl, Hashtbl.length hashes, Hashtbl.length lists,
             Hashtbl.length sets, Hashtbl.length zsets, Hashtbl.length streams)
          else (match db_snapshots.(dbid) with
            | Some snap ->
              (Hashtbl.length snap.s_tbl, Hashtbl.length snap.s_hashes,
               Hashtbl.length snap.s_lists, Hashtbl.length snap.s_sets,
               Hashtbl.length snap.s_zsets, Hashtbl.length snap.s_streams)
            | None -> (0, 0, 0, 0, 0, 0)) in
        let total = n_str + n_hash + n_list + n_set + n_zset + n_stream in
        Resp.Bulk (Some (Printf.sprintf
          "Hash table stats for DB %d:\n number of elements: %d\n string: %d\n hash: %d\n list: %d\n set: %d\n zset: %d\n stream: %d\n"
          dbid total n_str n_hash n_list n_set n_zset n_stream))
      | _ -> Resp.Error "ERR invalid DB index")
 | "DEBUG"::"HTSTATS-KEY"::_, [_;_;k] | "DEBUG"::"HTSTATS-KEY"::_, [_;_;k;("FULL"|"full")] ->
     let found = match Hashtbl.find_opt hashes k with Some h -> Some ("hash", Hashtbl.length h)
       | None -> (match Hashtbl.find_opt sets k with Some h -> Some ("set", Hashtbl.length h)
       | None -> (match Hashtbl.find_opt zsets k with Some h -> Some ("zset", Hashtbl.length h) | None -> None)) in
     (match found with
      | Some (ty, n) -> Resp.Bulk (Some (Printf.sprintf "Hash table stats for key %s:\n type: %s\n number of elements: %d\n" k ty n))
      | None -> if exists k then Resp.Error "ERR The specified key is not a hash, set or zset" else Resp.Error "ERR no such key")
 | "DEBUG"::"ZIPMAP"::_, [_;_;k] ->
     (* Real zipmap encoding of the hash (Redis zipmap format): zmlen byte
        (254 when >=254 entries), then per entry klen/key/vlen/free=0/value
        with lengths <254 in one byte else 254 + 4-byte little-endian, and a
        terminating 255 byte. Entries are sorted by field for determinism
        (Redis preserves insertion order; noted as partial alignment). *)
     (match Hashtbl.find_opt hashes k with
      | Some h ->
        let enc_len b n =
          if n < 254 then Buffer.add_char b (Char.chr n)
          else (Buffer.add_char b (Char.chr 254);
                for i = 0 to 3 do Buffer.add_char b (Char.chr ((n lsr (8*i)) land 0xff)) done) in
        let entries = Hashtbl.fold (fun f v a -> (f, v) :: a) h []
                      |> List.sort (fun (a,_) (b,_) -> String.compare a b) in
        let b = Buffer.create 64 in
        Buffer.add_char b (Char.chr (if List.length entries < 254 then List.length entries else 254));
        List.iter (fun (f, v) ->
          enc_len b (String.length f); Buffer.add_string b f;
          enc_len b (String.length v); Buffer.add_char b '\000';
          Buffer.add_string b v) entries;
        Buffer.add_char b (Char.chr 255);
        Resp.Bulk (Some (Buffer.contents b))
      | None -> if exists k then Resp.Error "ERR The specified key is not a hash" else Resp.Error "ERR no such key")
 | "DEBUG"::"QUICKLIST"::_, [_;_;k] ->
     (* DEBUG QUICKLIST <key>: dump the list elements in order.
        Partial: no quicklist node/packing metadata (this store keeps
        lists as plain OCaml lists), so only the element sequence is
        returned, not Redis's node statistics. *)
     if expired k then Resp.Error "ERR no such key"
     else (match Hashtbl.find_opt lists k with
       | Some l -> Resp.Array (Some (List.map (fun x->Resp.Bulk (Some x)) !l))
       | None -> if exists k then Resp.Error "ERR The specified key is not a list" else Resp.Error "ERR no such key")
 | "DEBUG"::"PROTOCOL"::_, [_;_;ty] ->
     (* DEBUG PROTOCOL <type>: sample reply of each RESP type, as in
        Redis (used by client-library protocol tests). *)
     (match String.lowercase_ascii ty with
      | "string" -> Resp.Bulk (Some "Hello World")
      | "int" -> Resp.Int 12345L
      | "double" -> Resp.Double 3.141
      | "bignum" -> Resp.BigNumber "1234567999999999999999999999999999999"
      | "null" -> Resp.Null
      | "array" -> Resp.Array (Some [Resp.Int 0L; Resp.Int 1L; Resp.Int 2L])
      | "set" -> Resp.Set [Resp.Bulk (Some "orange"); Resp.Bulk (Some "apple"); Resp.Boolean true; Resp.Int 100L; Resp.Int 999L]
      | "map" -> Resp.Map [(Resp.Int 1L, Resp.Bulk (Some "first")); (Resp.Int 2L, Resp.Bulk (Some "second")); (Resp.Int 3L, Resp.Bulk (Some "third"))]
      | "attrib" -> Resp.Attrib ([(Resp.Bulk (Some "key"), Resp.Bulk (Some "value"))], Resp.Bulk (Some "Hello World"))
      | "push" -> Resp.Push [Resp.Bulk (Some "pubsub"); Resp.Bulk (Some "message"); Resp.Bulk (Some "somechannel"); Resp.Bulk (Some "this is the message")]
      | "verbatim" -> Resp.Verbatim "This is a verbatim string"
      | "true" -> Resp.Boolean true
      | "false" -> Resp.Boolean false
      | _ -> Resp.Error "ERR Unknown type. Please use one of the following: string, int, double, bignum, null, array, set, map, attrib, push, verbatim, true, false")
 | "DEBUG"::"ERROR"::_, [_;_;msg] ->
     (* DEBUG ERROR <message>: reply with an error carrying the given
        message (Redis prepends ERR and strips CR/LF so the message
        cannot break the protocol framing). *)
     Resp.Error ("ERR " ^ String.map (fun c -> if c='\r' || c='\n' then ' ' else c) msg)
 | "DEBUG"::"MALLOC"::_, [_;_] ->
     (* Redis returns a jemalloc statistics dump here. This port runs on
        the OCaml runtime, so report the real GC/heap counters instead of
        a placeholder: heap size, live/free words and collection counts,
        all read live from Gc.stat. *)
     let st = Gc.stat () in
     let word = Sys.word_size / 8 in
     Resp.Bulk (Some (Printf.sprintf
       "malloc_stats:\n heap_words: %d\n heap_bytes: %d\n heap_chunks: %d\n top_heap_words: %d\n live_words: %d\n live_blocks: %d\n free_words: %d\n free_blocks: %d\n largest_free: %d\n fragments: %d\n minor_words: %.0f\n promoted_words: %.0f\n major_words: %.0f\n minor_collections: %d\n major_collections: %d\n compactions: %d\n stack_size: %d\n"
       st.Gc.heap_words (st.Gc.heap_words * word) st.Gc.heap_chunks
       st.Gc.top_heap_words st.Gc.live_words st.Gc.live_blocks
       st.Gc.free_words st.Gc.free_blocks st.Gc.largest_free
       st.Gc.fragments st.Gc.minor_words st.Gc.promoted_words
       st.Gc.major_words st.Gc.minor_collections st.Gc.major_collections
       st.Gc.compactions st.Gc.stack_size))
 | "DEBUG"::"LOADAOF"::_, [_;_] ->
   (* DEBUG LOADAOF: replay the AOF (dir/appendfilename) into the
      dataset, executing each RESP command in order.  A missing
      file, a malformed/truncated tail, or a nested LOADAOF is an
      error; commands before the bad tail have already applied,
      as in Redis's load. *)
   if !loadaof_active then Resp.Error "ERR DEBUG LOADAOF is already in progress"
   else
     let path =
       if Filename.is_relative !config_appendfilename
       then Filename.concat !config_dir !config_appendfilename
       else !config_appendfilename in
     if not (Sys.file_exists path)
     then Resp.Error ("ERR AOF file not found: " ^ path)
     else
       (try
          let ic = open_in_bin path in
          let data =
            Fun.protect ~finally:(fun () -> close_in ic)
              (fun () -> really_input_string ic (in_channel_length ic)) in
          loadaof_active := true;
          let rec go pos =
            if pos >= String.length data then Resp.Simple "OK"
            else match Resp.parse (String.sub data pos (String.length data - pos)) with
              | Some (Resp.Array (Some xs), consumed) when consumed > 0 ->
                let args = List.filter_map
                    (function Resp.Bulk (Some a) -> Some a | _ -> None) xs in
                if List.length args <> List.length xs || args = []
                then Resp.Error "ERR Bad AOF format"
                else (ignore (!script_exec_hook args); go (pos + consumed))
              | _ -> Resp.Error "ERR Bad AOF format" in
          let r = go 0 in
          loadaof_active := false; r
        with e ->
          loadaof_active := false;
          Resp.Error ("ERR Failed to load AOF: " ^ Printexc.to_string e))
 | "DEBUG"::"SEGFAULT"::_, [_;_] -> (flush stdout; flush stderr; Sys.set_signal Sys.sigsegv Sys.Signal_default; Unix.kill (Unix.getpid ()) Sys.sigsegv; Unix.sleep 5; exit 139)
 | "DEBUG"::"PANIC"::_, [_;_] -> (prerr_endline "DEBUG PANIC: simulating a server panic"; flush stdout; flush stderr; Sys.set_signal Sys.sigabrt Sys.Signal_default; Unix.kill (Unix.getpid ()) Sys.sigabrt; Unix.sleep 5; exit 134)
 | "DEBUG"::"OOM"::_, [_;_] -> (prerr_endline "DEBUG OOM: simulating an out of memory error"; flush stdout; flush stderr; Sys.set_signal Sys.sigabrt Sys.Signal_default; Unix.kill (Unix.getpid ()) Sys.sigabrt; Unix.sleep 5; exit 134)
 | "DEBUG"::"ASSERT"::_, [_;_] -> (prerr_endline "DEBUG ASSERT: assertion failed"; flush stdout; flush stderr; Sys.set_signal Sys.sigabrt Sys.Signal_default; Unix.kill (Unix.getpid ()) Sys.sigabrt; Unix.sleep 5; exit 134)
 | "DEBUG"::"LISTPACK"::_, [_;_;k] ->
     (* DEBUG LISTPACK <key>: real listpack binary encoding (Redis listpack
        format) of the collection: 6-byte header (LE32 total bytes, LE16
        element count, 65535 when >= 65535), then per element an encoding
        (7/13/16/24/32/64-bit int for canonical integers, else 6/12/32-bit
        string) plus its backlen, terminated by 0xFF. Hash fields and set
        members are sorted for determinism (Redis keeps insertion order;
        partial alignment), zset pairs are in score order, list elements in
        list order. No listpack-size threshold conversion is modelled. *)
     if expired k then Resp.Error "ERR no such key"
     else
       let elems = match Hashtbl.find_opt hashes k with
         | Some h -> Some (Hashtbl.fold (fun f v a -> (f, v) :: a) h []
                           |> List.sort (fun (a, _) (b, _) -> String.compare a b)
                           |> List.concat_map (fun (f, v) -> [f; v]))
         | None -> (match Hashtbl.find_opt lists k with
           | Some l -> Some !l
           | None -> (match Hashtbl.find_opt sets k with
             | Some h -> Some (Hashtbl.fold (fun m () a -> m :: a) h [] |> List.sort String.compare)
             | None -> (match Hashtbl.find_opt zsets k with
               | Some h -> Some (Hashtbl.fold (fun m sc a -> (sc, m) :: a) h []
                                 |> List.sort (fun (a, x) (b, y) -> if a <> b then compare a b else compare x y)
                                 |> List.concat_map (fun (sc, m) -> [m; Printf.sprintf "%g" sc]))
               | None -> None))) in
       (match elems with
        | None -> if exists k then Resp.Error "ERR The specified key is not a hash, list, set or zset" else Resp.Error "ERR no such key"
        | Some elems ->
          let le b v n = for i = 0 to n - 1 do Buffer.add_char b (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * i)) 0xffL))) done in
          let enc_entry s =
            let b = Buffer.create (String.length s + 6) in
            (match Int64.of_string_opt s with
             | Some v when Int64.to_string v = s ->
               if v >= 0L && v <= 127L then Buffer.add_char b (Char.chr (Int64.to_int v))
               else if v >= -4096L && v <= 4095L then (Buffer.add_char b (Char.chr (0xc0 lor ((Int64.to_int v lsr 8) land 0x1f))); Buffer.add_char b (Char.chr (Int64.to_int v land 0xff)))
               else if v >= -32768L && v <= 32767L then (Buffer.add_char b (Char.chr 0xf1); le b v 2)
               else if v >= -8388608L && v <= 8388607L then (Buffer.add_char b (Char.chr 0xf2); le b v 3)
               else if v >= -2147483648L && v <= 2147483647L then (Buffer.add_char b (Char.chr 0xf3); le b v 4)
               else (Buffer.add_char b (Char.chr 0xf4); le b v 8)
             | _ ->
               let n = String.length s in
               if n < 64 then (Buffer.add_char b (Char.chr (0x80 lor n)); Buffer.add_string b s)
               else if n < 4096 then (Buffer.add_char b (Char.chr (0xe0 lor (n lsr 8))); Buffer.add_char b (Char.chr (n land 0xff)); Buffer.add_string b s)
               else (Buffer.add_char b (Char.chr 0xf0); le b (Int64.of_int n) 4; Buffer.add_string b s));
            let e = Buffer.contents b in
            let l = String.length e in
            let backlen =
              if l <= 127 then String.make 1 (Char.chr l)
              else if l < 16384 then String.init 2 (function 0 -> Char.chr (l lsr 7) | _ -> Char.chr ((l land 127) lor 128))
              else if l < 2097152 then String.init 3 (function 0 -> Char.chr (l lsr 14) | 1 -> Char.chr (((l lsr 7) land 127) lor 128) | _ -> Char.chr ((l land 127) lor 128))
              else if l < 268435456 then String.init 4 (function 0 -> Char.chr (l lsr 21) | 1 -> Char.chr (((l lsr 14) land 127) lor 128) | 2 -> Char.chr (((l lsr 7) land 127) lor 128) | _ -> Char.chr ((l land 127) lor 128))
              else String.init 5 (function 0 -> Char.chr (l lsr 28) | 1 -> Char.chr (((l lsr 21) land 127) lor 128) | 2 -> Char.chr (((l lsr 14) land 127) lor 128) | 3 -> Char.chr (((l lsr 7) land 127) lor 128) | _ -> Char.chr ((l land 127) lor 128)) in
            e ^ backlen in
          let body = String.concat "" (List.map enc_entry elems) in
          let total = 6 + String.length body + 1 in
          let out = Buffer.create total in
          le out (Int64.of_int total) 4;
          le out (Int64.of_int (if List.length elems < 65535 then List.length elems else 65535)) 2;
          Buffer.add_string out body;
          Buffer.add_char out (Char.chr 0xff);
          Resp.Bulk (Some (Buffer.contents out)))
 | "DEBUG"::"LOG"::_, [_;_;msg] ->
    (* DEBUG LOG <message>: write the message to the server log
       (stderr here) and reply OK, as in Redis. *)
    prerr_endline ("DEBUG LOG: " ^ msg); flush stderr; Resp.Simple "OK"
 | "DEBUG"::"RESTART"::_, args ->
    (* DEBUG RESTART [grace <ms>]: record a restart request for the
       server loop, which execve()s this executable with the original
       argv after flushing this reply (Redis restartServer semantics;
       the new image reloads whatever persistence it is configured
       with).  Embedded callers that never run the server loop can
       poll take_restart_request. *)
    (match args with
     | [_; _] -> restart_request := Some 0; Resp.Simple "OK"
     | [_; _; opt; ms] when String.uppercase_ascii opt = "GRACE" ->
       (match int_of_string_opt ms with
        | Some n when n >= 0 -> restart_request := Some n; Resp.Simple "OK"
        | _ -> Resp.Error "ERR value is not an integer or out of range")
     | _ -> Resp.Error "ERR syntax error")
 | "DEBUG"::"CHANGE-REPL-ID"::_, [_;_] ->
    change_repl_id (); Resp.Simple "OK"
 | "DEBUG"::"CLOSECLIENT"::_, _::_::rest ->
    !debug_closeclient_hook None rest
 | "DEBUG"::"SET-ACTIVE-EXPIRE"::_, [_;_;x] -> (match x with "0" -> active_expire_enabled := false; Resp.Simple "OK" | "1" -> active_expire_enabled := true; Resp.Simple "OK" | _ -> Resp.Error "ERR value is not an integer or out of range")
 | "DEBUG"::"SET-SKIP-CHECKSUM-VALIDATION"::_, [_;_;x] -> (match x with "0" -> skip_checksum_validation := false; Resp.Simple "OK" | "1" -> skip_checksum_validation := true; Resp.Simple "OK" | _ -> Resp.Error "ERR value is not an integer or out of range")
 | "DEBUG"::"SET-ALLOW-ACCESS-EXPIRED"::_, [_;_;x] -> (match x with "0" -> allow_access_expired := false; Resp.Simple "OK" | "1" -> allow_access_expired := true; Resp.Simple "OK" | _ -> Resp.Error "ERR value is not an integer or out of range")
 | "DEBUG"::"JMAP"::_, ([_;_] | [_;_;_]) as argv ->
    (* Redis DEBUG JMAP [filename] dumps the jemalloc memory map / heap
       profile.  This port has no jemalloc: dump the process memory map
       (/proc/self/maps when readable) plus OCaml GC heap counters to
       the given file, or <dir>/jmap.txt when no filename is given. *)
    let path = match argv with
      | (_, [_;_;f]) -> f
      | _ -> Filename.concat !config_dir "jmap.txt" in
    (try
       let oc = open_out_bin path in
       (try
          let st = Gc.stat () in
          Printf.fprintf oc "jmap pid:%d\n" (Unix.getpid ());
          Printf.fprintf oc "heap_words:%d\nlive_words:%d\nfree_words:%d\n"
            st.Gc.heap_words st.Gc.live_words st.Gc.free_words;
          (try
             let ic = open_in_bin "/proc/self/maps" in
             (try
                let buf = Bytes.create 8192 in
                let rec copy () =
                  let n = input ic buf 0 (Bytes.length buf) in
                  if n > 0 then (output oc buf 0 n; copy ()) in
                copy ()
              with e -> close_in_noerr ic; raise e);
             close_in ic
           with Sys_error _ -> ());
          close_out oc; Resp.Simple "OK"
        with e -> close_out_noerr oc; raise e)
     with Sys_error msg -> Resp.Error ("ERR " ^ msg))
 | "DEBUG"::"STRINGMATCH-TEST"::_, [_;_] ->
     (* DEBUG STRINGMATCH-TEST: run a self-test against the glob
        matcher (Redis runs stringmatchlen_fuzz_test and replies the
        same status).  A fixed corpus pins the semantics of *, ?,
        character classes, negation, ranges and backslash escapes;
        a deterministic LCG fuzz then throws 20000 random
        pattern/string pairs (including class and escape bytes) at
        glob_match to prove it terminates without crashing, and an
        adversarial many-star pattern checks the memoised matcher
        does not blow up.  Any corpus mismatch is an error reply,
        not a pass. *)
     let corpus = [
       ("hello", "hello", true); ("h*", "hello", true);
       ("h*o", "hello", true); ("h*z", "hello", false);
       ("h?llo", "hello", true); ("h?lo", "hello", false);
       ("[h]ello", "hello", true); ("[^h]ello", "hello", false);
       ("[a-z]ello", "hello", true); ("[0-9]ello", "hello", false);
       ("h[ae]llo", "hello", true); ("h[ae]llo", "hillo", false);
       ("\\*", "*", true); ("\\?", "?", true); ("\\[", "[", true);
       ("*", "", true); ("?", "", false); ("", "", true);
       ("", "a", false); ("a**b", "axxb", true);
       ("[a-]", "-", true); ("[]a]", "]", true);
       ("*a*a*a*a*a*a*a*a*b", String.make 64 'a', false);
       ("*a*a*a*a*a*a*a*a*b", String.make 64 'a' ^ "b", true) ] in
     let corpus_ok =
       List.for_all (fun (pat, s, want) -> glob_match pat s = want) corpus in
     let seed = ref 0x2545F491 in
     let next () =
       seed := (!seed * 1103515245 + 12345) land 0x7fffffff; !seed in
     let alphabet = "ab*?[]^-\\" in
     let rand_str () =
       String.init (next () mod 13)
         (fun _ -> alphabet.[next () mod String.length alphabet]) in
     let fuzz_ok = ref true in
     (try
        for _ = 1 to 20000 do
          ignore (glob_match (rand_str ()) (rand_str ()))
        done
      with _ -> fuzz_ok := false);
     if corpus_ok && !fuzz_ok
     then Resp.Simple "Apparently Redis did not crash: test passed"
     else Resp.Error "ERR STRINGMATCH-TEST failed"
 | "DEBUG"::"STRUCTSIZE"::_, [_;_] ->
     let word = Sys.word_size / 8 in
     let block x = (Obj.size (Obj.repr x) + 1) * word in
     Resp.Bulk (Some (Printf.sprintf
       "sizeof(word) = %d\nsizeof(Resp.value) = %d\nsizeof(string header) = %d\nsizeof(list cell) = %d\nsizeof(key-value pair) = %d\nsizeof(pubsub_client) = %d\nsizeof(command_info) = %d\nsizeof(hashtable) = %d\n"
       word (block (Resp.Bulk (Some ""))) (block "") (block [1])
       (block ("k","v")) (block default_pubsub_client)
       (block (List.hd command_table)) (block (Hashtbl.create 16))))
 | "DEBUG"::"KEY"::_, [_;_;k] -> (match Hashtbl.find_opt tbl k with Some x -> Resp.Bulk (Some x) | None -> Resp.Error "ERR no such key")
 | "DEBUG"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["DEBUG <subcommand> [<arg> ...]. Subcommands are:";"ASSERT\n    Crash the server with an assertion failure.";"CHANGE-REPL-ID\n    Change the replication ID (the old ID becomes master_replid2).";"CLOSECLIENT [id]\n    Close the client connection; with no id, close the current client.";"DIGEST\n    Return the SHA1 digest of the whole dataset.";"DIGEST-VALUE <key>\n    Return the SHA1 digest of the value of a key.";"ERROR <message>\n    Return an error reply with the given message.";"HELP\n    Return this help.";"HTSTATS <dbid> [full]\n    Return hash table statistics for a database.";"HTSTATS-KEY <key> [full]\n    Return hash table statistics for a hash, set or zset key.";"JMAP [filename]\n    Dump the process memory map to a file (default <dir>/jmap.txt).";"LISTPACK <key>\n    Return the listpack encoding of a hash, list, set or zset key.";"LOADAOF\n    Load the append only file into the dataset.";"LOG <message>\n    Write a message to the server log.";"MALLOC\n    Return memory allocator statistics.";"OBJECT <key>\n    Return object information.";"OOM\n    Crash the server simulating an out of memory error.";"PANIC\n    Crash the server simulating a panic.";"POPULATE <count> [<prefix>] [<size>]\n    Create <count> string keys named <prefix>:<i> with random values.";"PROTOCOL <type>\n    Return a sample reply of the given RESP type.";"QUICKLIST <key>\n    Return the elements of a list key.";"RELOAD [MERGE|NOFLUSH|NOSAVE ...]\n    Save the dataset to disk and reload it (NOSAVE loads the existing file, NOFLUSH keeps current keys, MERGE lets file keys overwrite).";"RESTART [grace <ms>]\n    Restart the server by re-executing it with the same arguments, after an optional grace delay in milliseconds.";"SDSLEN <key>\n    Return SDS length information.";"SEGFAULT\n    Crash the server with a segmentation fault.";"SET-ACTIVE-EXPIRE <0|1>\n    Enable or disable the periodic active expiry cycle.";"SET-ALLOW-ACCESS-EXPIRED <0|1>\n    Allow access to expired keys (1) or restore normal expiry (0).";"SET-SKIP-CHECKSUM-VALIDATION <0|1>\n    Skip checksum validation of DUMP payloads on RESTORE (1) or re-enable it (0).";"SLEEP <seconds>\n    Sleep for the given number of seconds.";"STRINGMATCH-TEST\n    Run a fuzz tester against the glob pattern matcher.";"STRUCTSIZE\n    Return the size of different core structures.";"ZIPMAP <key>\n    Return the zipmap encoding of a hash key."]))
 | "DEBUG"::_, _ -> Resp.Error "ERR unknown subcommand or wrong number of arguments"
 | "MONITOR"::_, [_] -> Resp.Simple "OK"
 | "MONITOR"::_, _ -> Resp.Error "ERR wrong number of arguments for 'monitor' command"
 | "MODULE"::"LIST"::_, [_;_] -> Resp.Array (Some [])
 | "MODULE"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["MODULE <subcommand> [<arg> ...]. Subcommands are:";"LIST\n    Return a list of loaded modules.";"LOAD <path> [<arg> ...]\n    Load a module.";"LOADEX <path> [CONFIG <name> <value> ...] [ARGS <arg> ...]\n    Load a module with configuration and arguments.";"UNLOAD <name>\n    Unload a module.";"HELP\n    Print this help."]))
 | "MODULE"::"LOADEX"::_, _::_::_path::rest ->
   let load_err = Resp.Error "ERR Error loading the extension. Please check the server logs." in
   let rec parse_config pairs = function
     | [] -> if pairs > 0 then load_err else Resp.Error "ERR syntax error"
     | opt :: args when String.uppercase_ascii opt = "ARGS" ->
       if pairs > 0 && args <> [] then load_err else Resp.Error "ERR syntax error"
     | _name :: _value :: tl -> parse_config (pairs + 1) tl
     | _ -> Resp.Error "ERR syntax error" in
   (match rest with
    | [] -> load_err
    | opt :: args when String.uppercase_ascii opt = "CONFIG" -> parse_config 0 args
    | opt :: args when String.uppercase_ascii opt = "ARGS" ->
      if args <> [] then load_err else Resp.Error "ERR syntax error"
    | _ -> Resp.Error "ERR syntax error")
 | "MODULE"::"LOAD"::_, _::_::_::_ -> Resp.Error "ERR Error loading the extension. Please check the server logs."
 | "MODULE"::"UNLOAD"::_, [_;_;_] -> Resp.Error "ERR no such module with that name"
 | "MODULE"::_, [_] -> Resp.Error "ERR wrong number of arguments for 'module' command"
 | "MODULE"::_, _ -> Resp.Error "ERR unknown subcommand or wrong number of arguments"
 | "SHUTDOWN"::_, [_] -> Resp.Error "ERR SHUTDOWN is not supported in standalone mode"
 | "SHUTDOWN"::_, _::rest when List.for_all (fun o->List.mem (String.uppercase_ascii o) ["NOSAVE";"SAVE";"NOW";"FORCE";"ABORT"]) rest -> Resp.Error "ERR SHUTDOWN is not supported in standalone mode"
 | "SHUTDOWN"::_, _::_::_ -> Resp.Error "ERR syntax error"
 | "HOTKEYS"::"GET"::_, [_;_] -> Resp.Array (Some [])
 | "HOTKEYS"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["HOTKEYS <subcommand> [<arg> ...]. Subcommands are:";"GET\n    Return hot keys.";"HELP\n    Return this help.";"RESET\n    Reset hot keys."]))
 | "HOTKEYS"::"RESET"::_, [_;_] -> Resp.Simple "OK"
 | "HOTKEYS"::_, _ -> Resp.Error "ERR unknown subcommand or wrong number of arguments"
 | "BGSAVE"::_, [_] -> Resp.Simple "Background saving started"
 | "BGSAVE"::_, [_; opt] when String.uppercase_ascii opt = "SCHEDULE" -> Resp.Simple "Background saving scheduled"
 | "BGSAVE"::_, _ -> Resp.Error "ERR syntax error"
 | "SAVE"::_, [_] -> Resp.Simple "OK"
 | "SAVE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'save' command"
 | "TIME"::_, [_] -> let t=Unix.gettimeofday() in let sec=Int64.of_float t in let usec=Int64.of_float ((t -. Int64.to_float sec) *. 1_000_000.) in Resp.Array (Some [Resp.Bulk (Some (Int64.to_string sec)); Resp.Bulk (Some (Int64.to_string usec))])
 | "TIME"::_, _ -> Resp.Error "ERR wrong number of arguments for 'time' command"
 | "RANDOMKEY"::_, [_] ->
   let collect tbl a = Hashtbl.fold (fun k _ a -> k::a) tbl a in
   let all = collect tbl (collect hashes (collect lists (collect sets (collect zsets (collect hlls (collect streams [])))))) in
   (match all with [] -> Resp.Bulk None | _ -> Resp.Bulk (Some (List.nth all (Random.int (List.length all)))))
 | "RANDOMKEY"::_, _ -> Resp.Error "ERR wrong number of arguments for 'randomkey' command"
 | (("FLUSHDB"|"FLUSHALL") as cmd)::_, _::rest -> (match List.map String.uppercase_ascii rest with []|["ASYNC"]|["SYNC"]->clear_current (); if cmd="FLUSHALL" then Array.fill db_snapshots 0 16 None; Resp.Simple "OK" | _->Resp.Error ("ERR syntax error"))
 | "UNLINK"::_, _::(_::_ as ks) -> Resp.Int (Int64.of_int (List.fold_left (fun a k -> ignore (expired k); if exists k then (remove_all k; a+1) else a) 0 ks))
 | "UNLINK"::_, _ -> Resp.Error "ERR wrong number of arguments for 'unlink' command"
 | "TOUCH"::_, _::(_::_ as ks) -> Resp.Int (Int64.of_int (List.fold_left (fun a k -> ignore (expired k); if exists k then a+1 else a) 0 ks))
 | "TOUCH"::_, _ -> Resp.Error "ERR wrong number of arguments for 'touch' command"
 | "DUMP"::_, _::k::[] -> ignore (expired k); Resp.Bulk (match Hashtbl.find_opt tbl k with Some v -> Some (dump_payload v) | None -> None)
 | "DUMP"::_, _ -> Resp.Error "ERR wrong number of arguments for 'dump' command"
 | "RESTORE"::_, _::k::ttl_s::payload::opts ->
   (match Int64.of_string_opt ttl_s with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some ttl when ttl < 0L -> Resp.Error "ERR Invalid TTL value, must be >= 0"
    | Some ttl ->
      let rec parse replace absttl = function
        | [] -> Some (replace, absttl)
        | o::rest ->
          (match String.uppercase_ascii o with
           | "REPLACE" -> parse true absttl rest
           | "ABSTTL" -> parse replace true rest
           | "IDLETIME" | "FREQ" ->
             (match rest with
              | n::rest' -> (match Int64.of_string_opt n with Some x when x >= 0L -> parse replace absttl rest' | _ -> None)
              | [] -> None)
           | _ -> None) in
      (match parse false false opts with
       | None -> Resp.Error "ERR syntax error"
       | Some (replace, absttl) ->
         ignore (expired k);
         if exists k && not replace then Resp.Error "BUSYKEY Target key name already exists."
         else (match verify_dump_payload payload with
          | None -> Resp.Error "ERR DUMP payload version or checksum are wrong"
          | Some v -> (remove_all k; Hashtbl.replace tbl k v;
               if ttl > 0L then Hashtbl.replace expiry k
                 (if absttl then Int64.to_float ttl /. 1000.
                  else Unix.gettimeofday () +. Int64.to_float ttl /. 1000.);
               Resp.Simple "OK"))))
 | "RESTORE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'restore' command"
 | (("BZPOPMIN"|"BZPOPMAX") as cmd)::_, _::ks ->
   let ks,timeout_s = match List.rev ks with t::r->List.rev r,t|[]->[],"0" in
   if ks=[] then Resp.Error "ERR wrong number of arguments for 'bzpopmin' command" else
   let rec go=function []->Resp.Array None|k::rest->(match Hashtbl.find_opt zsets k with Some h when Hashtbl.length h>0->let best=Hashtbl.fold (fun m sc acc->match acc with None->Some(m,sc)|Some(_,bs)->if (cmd="BZPOPMIN"&&sc<bs)||(cmd="BZPOPMAX"&&sc>bs) then Some(m,sc) else acc) h None in (match best with Some(m,sc)->Hashtbl.remove h m; if Hashtbl.length h=0 then remove_all k; Resp.Array (Some [Resp.Bulk (Some k);Resp.Bulk (Some m);Resp.Bulk (Some (Printf.sprintf "%.17g" sc))])|None->go rest)|_->if exists k then Resp.Error wrong else go rest) in (match float_of_string_opt timeout_s with Some t when t>=0. && t<infinity -> let deadline=if t=0. then infinity else Unix.gettimeofday()+.t in let rec wait () = match go ks with Resp.Array None when Unix.gettimeofday()<deadline -> Unix.sleepf 0.01; wait () | r->r in wait () | _ -> Resp.Error "ERR timeout is not a float or out of range")
 | (("ZPOPMIN"|"ZPOPMAX") as cmd)::_, _::k::rest ->
   (match rest with
    | [] | [_] ->
      let count = match rest with
        | [] -> Some 1
        | [cs] -> (try Some (int_of_string cs) with _ -> None)
        | _ -> None in
      (match count with
       | None -> Resp.Error "ERR value is not an integer or out of range"
       | Some cnt when cnt < 0 -> Resp.Error "ERR value is out of range, must be positive"
       | Some cnt ->
         (match Hashtbl.find_opt zsets k with
          | None -> if exists k then Resp.Error wrong else Resp.Array (Some [])
          | Some h ->
            let sorted = Hashtbl.fold (fun m sc a -> (sc,m)::a) h []
              |> List.sort (fun (a,x) (b,y) ->
                   if a <> b then (if cmd="ZPOPMIN" then compare a b else compare b a)
                   else (if cmd="ZPOPMIN" then compare x y else compare y x)) in
            let rec take i = function [] -> [] | x::r -> if i<=0 then [] else x::take (i-1) r in
            let popped = take cnt sorted in
            List.iter (fun (_,m) -> Hashtbl.remove h m) popped;
            if Hashtbl.length h = 0 then remove_all k;
            Resp.Array (Some (List.concat_map (fun (sc,m) -> [Resp.Bulk (Some m); Resp.Bulk (Some (Printf.sprintf "%g" sc))]) popped))))
    | _ -> Resp.Error "ERR syntax error")
 | "ZRANDMEMBER"::_, _::k::rest ->
   (match Hashtbl.find_opt zsets k with
    | None -> if exists k then Resp.Error wrong else (match rest with [] -> Resp.Bulk None | [cs]|[cs;_] -> (match (try Some (int_of_string cs) with _->None) with None->Resp.Error "ERR value is not an integer or out of range"|Some _->if List.length rest=2 && String.uppercase_ascii (List.nth rest 1)<>"WITHSCORES" then Resp.Error "ERR syntax error" else Resp.Array (Some [])) | _ -> Resp.Error "ERR syntax error")
    | Some h ->
      let ms = Hashtbl.fold (fun m sc a -> (m,sc)::a) h [] in
      let n = List.length ms in
      (match rest with
       | [] -> (match ms with [] -> Resp.Bulk None | _ -> Resp.Bulk (Some (fst (List.nth ms (Random.int n)))))
       | [cs] | [cs; _] ->
         let withscores = match rest with [_; w] -> String.uppercase_ascii w = "WITHSCORES" | _ -> false in
         if List.length rest = 2 && not withscores then Resp.Error "ERR syntax error"
         else (match (try Some (int_of_string cs) with _ -> None) with
          | None -> Resp.Error "ERR value is not an integer or out of range"
          | Some cnt ->
            let picked =
              if cnt >= 0 then
                let shuffled = List.map (fun v -> (Random.bits (), v)) ms |> List.sort compare |> List.map snd in
                let rec take i = function [] -> [] | x::r -> if i<=0 then [] else x::take (i-1) r in
                take (min cnt n) shuffled
              else if n = 0 then []
              else List.init (-cnt) (fun _ -> List.nth ms (Random.int n)) in
            Resp.Array (Some (List.concat_map (fun (m,sc) -> if withscores then [Resp.Bulk (Some m); Resp.Bulk (Some (Printf.sprintf "%g" sc))] else [Resp.Bulk (Some m)]) picked)))
       | _ -> Resp.Error "ERR syntax error"))
 | (("ZLEXCOUNT"|"ZRANGEBYLEX"|"ZREVRANGEBYLEX"|"ZREMRANGEBYLEX") as cmd)::_, _::k::b1::b2::rest ->
   let bound s = match s with
     | "-" -> Some `NegInf | "+" -> Some `PosInf
     | _ when String.length s > 0 && s.[0] = '[' -> Some (`Incl (String.sub s 1 (String.length s - 1)))
     | _ when String.length s > 0 && s.[0] = '(' -> Some (`Excl (String.sub s 1 (String.length s - 1)))
     | _ -> None in
   let lo, hi = if cmd = "ZREVRANGEBYLEX" then (bound b2, bound b1) else (bound b1, bound b2) in
   (match lo, hi with
    | None, _ | _, None -> Resp.Error "ERR min or max not valid string range item"
    | Some lo, Some hi ->
      let limit = match cmd, List.map String.uppercase_ascii rest, rest with
        | "ZLEXCOUNT", [], _ -> Some None
        | _, [], _ -> Some None
        | _, ["LIMIT"; _; _], [_; o; c] -> (match (try Some (int_of_string o, int_of_string c) with _ -> None) with Some p -> Some (Some p) | None -> None)
        | _ -> None in
      (match limit with
       | None -> Resp.Error "ERR syntax error"
       | Some limit ->
         (match Hashtbl.find_opt zsets k with
          | None -> if exists k then Resp.Error wrong else if cmd = "ZLEXCOUNT" || cmd = "ZREMRANGEBYLEX" then Resp.Int 0L else Resp.Array (Some [])
          | Some h ->
            let ge m = match lo with `NegInf -> true | `PosInf -> false | `Incl v -> m >= v | `Excl v -> m > v in
            let le m = match hi with `PosInf -> true | `NegInf -> false | `Incl v -> m <= v | `Excl v -> m < v in
            let ms = Hashtbl.fold (fun m _ a -> if ge m && le m then m::a else a) h []
              |> List.sort (if cmd = "ZREVRANGEBYLEX" then (fun a b -> compare b a) else compare) in
            if cmd = "ZLEXCOUNT" then Resp.Int (Int64.of_int (List.length ms)) else if cmd = "ZREMRANGEBYLEX" then (List.iter (Hashtbl.remove h) ms; if Hashtbl.length h=0 then remove_all k; Resp.Int (Int64.of_int (List.length ms)))
            else
              let ms = match limit with None -> ms
                | Some (off, cnt) -> List.mapi (fun i v -> (i, v)) ms
                    |> List.filter (fun (i, _) -> i >= off && (cnt < 0 || i < off + cnt)) |> List.map snd in
              Resp.Array (Some (List.map (fun m -> Resp.Bulk (Some m)) ms)))))
 | "GEOADD"::_, _::k::rest ->
   let rec opts nx xx ch = function
     | x::r when String.uppercase_ascii x = "NX" -> if xx then None else opts true xx ch r
     | x::r when String.uppercase_ascii x = "XX" -> if nx then None else opts nx true ch r
     | x::r when String.uppercase_ascii x = "CH" -> opts nx xx true r
     | xs -> Some (nx, xx, ch, xs) in
   (match opts false false false rest with
    | None -> Resp.Error "ERR syntax error"
    | Some (_, _, _, []) -> Resp.Error "ERR wrong number of arguments for 'geoadd' command"
    | Some (nx, xx, ch, triples) ->
      let rec parse acc = function
        | [] -> Some (List.rev acc)
        | lon::lat::m::r ->
          (match (try Some (float_of_string lon, float_of_string lat) with _ -> None) with
           | Some (lon, lat) when lon >= -180. && lon <= 180. && lat >= geo_lat_min && lat <= geo_lat_max
               && classify_float lon <> FP_nan && classify_float lat <> FP_nan ->
             parse ((lon, lat, m)::acc) r
           | Some (lon, lat) -> ignore (lon, lat); None
           | None -> None)
        | _ -> None in
      (match parse [] triples with
       | None -> Resp.Error "ERR invalid longitude,latitude pair"
       | Some items ->
         if exists k && not (Hashtbl.mem zsets k) then Resp.Error wrong
         else
           let h = match Hashtbl.find_opt zsets k with Some h -> h
             | None -> let h = Hashtbl.create 16 in Hashtbl.replace zsets k h; h in
           let added = ref 0 and changed = ref 0 in
           List.iter (fun (lon, lat, m) ->
             let score = geo_encode lon lat in
             match Hashtbl.find_opt h m with
             | None -> if not xx then (Hashtbl.replace h m score; incr added; incr changed)
             | Some old -> if not nx && old <> score then (Hashtbl.replace h m score; incr changed)) items;
           if Hashtbl.length h = 0 then remove_all k;
           Resp.Int (Int64.of_int (if ch then !changed else !added))))
 | "GEOPOS"::_, _::k::ms ->
   if ms = [] then Resp.Error "ERR wrong number of arguments for 'geopos' command"
   else (match Hashtbl.find_opt zsets k with
     | None -> if exists k then Resp.Error wrong
       else Resp.Array (Some (List.map (fun _ -> Resp.Array None) ms))
     | Some h -> Resp.Array (Some (List.map (fun m ->
         match Hashtbl.find_opt h m with
         | None -> Resp.Array None
         | Some score -> let (lon, lat) = geo_decode score in
           Resp.Array (Some [Resp.Bulk (Some (Printf.sprintf "%.17g" lon));
                             Resp.Bulk (Some (Printf.sprintf "%.17g" lat))])) ms)))
 | "GEOHASH"::_, _::k::ms ->
   if ms = [] then Resp.Error "ERR wrong number of arguments for 'geohash' command"
   else (match Hashtbl.find_opt zsets k with None -> if exists k then Resp.Error wrong else Resp.Array (Some (List.map (fun _->Resp.Bulk None) ms)) | Some h -> Resp.Array (Some (List.map (fun m -> match Hashtbl.find_opt h m with None -> Resp.Bulk None | Some score -> (* Redis: internal lat range is +-85.05112878, standard geohash uses +-90: decode then re-encode; 11th char is '0' (only 52 bits) *) let (lon, lat) = geo_decode score in let bits = Int64.of_float (geo_encode_range lon lat (-90.) 90.) in let chars="0123456789bcdefghjkmnpqrstuvwxyz" in let buf=Bytes.make 11 '0' in for i=0 to 9 do let idx=Int64.to_int (Int64.logand (Int64.shift_right_logical bits (52-(i+1)*5)) 31L) in Bytes.set buf i chars.[idx] done; Resp.Bulk (Some (Bytes.to_string buf))) ms)))
 | "GEODIST"::_, _::k::m1::m2::rest ->
   let unit = match List.map String.uppercase_ascii rest with
     | [] | ["M"] -> Some 1.
     | ["KM"] -> Some 0.001
     | ["MI"] -> Some (1. /. 1609.34)
     | ["FT"] -> Some (1. /. 0.3048)
     | _ -> None in
   (match unit with
    | None -> Resp.Error "ERR unsupported unit provided. please use M, KM, FT, MI"
    | Some factor ->
      (match Hashtbl.find_opt zsets k with
       | None -> if exists k then Resp.Error wrong else Resp.Bulk None
       | Some h ->
         (match Hashtbl.find_opt h m1, Hashtbl.find_opt h m2 with
          | Some s1, Some s2 ->
            Resp.Bulk (Some (Printf.sprintf "%.4f" (geo_dist_m (geo_decode s1) (geo_decode s2) *. factor)))
          | _ -> Resp.Bulk None)))
 | "GEODIST"::_, _ -> Resp.Error "ERR wrong number of arguments for 'geodist' command"
 | "GEOSEARCH"::_, _::k::rest ->
   (* GEOSEARCH key <FROMMEMBER m|FROMLONLAT lon lat>
        <BYRADIUS r unit|BYBOX w h unit>
        [ASC|DESC] [COUNT n [ANY]] [WITHCOORD] [WITHDIST] [WITHHASH] *)
   let unit_m = function "M" -> Some 1. | "KM" -> Some 1000.
     | "MI" -> Some 1609.34 | "FT" -> Some 0.3048 | _ -> None in
   let fnum x = match (try Some (float_of_string x) with _ -> None) with
     | Some v when classify_float v <> FP_nan && classify_float v <> FP_infinite -> Some v
     | _ -> None in
   let rec parse center shape sort count wc wd wh = function
     | [] -> (match center, shape with Some c, Some sh -> Some (c, sh, sort, count, wc, wd, wh) | _ -> None)
     | x::m::r when String.uppercase_ascii x = "FROMMEMBER" ->
       if center <> None then None else parse (Some (`Member m)) shape sort count wc wd wh r
     | x::lon::lat::r when String.uppercase_ascii x = "FROMLONLAT" ->
       if center <> None then None
       else (match fnum lon, fnum lat with
         | Some lon, Some lat when lon >= -180. && lon <= 180. && lat >= geo_lat_min && lat <= geo_lat_max ->
           parse (Some (`LonLat (lon, lat))) shape sort count wc wd wh r
         | _ -> None)
     | x::rad::u::r when String.uppercase_ascii x = "BYRADIUS" ->
       if shape <> None then None
       else (match fnum rad, unit_m (String.uppercase_ascii u) with
         | Some rad, Some f when rad >= 0. -> parse center (Some (`Radius (rad *. f, f))) sort count wc wd wh r
         | _ -> None)
     | x::w::h::u::r when String.uppercase_ascii x = "BYBOX" ->
       if shape <> None then None
       else (match fnum w, fnum h, unit_m (String.uppercase_ascii u) with
         | Some w, Some h, Some f when w >= 0. && h >= 0. ->
           parse center (Some (`Box (w *. f, h *. f, f))) sort count wc wd wh r
         | _ -> None)
     | x::r when String.uppercase_ascii x = "ASC" -> parse center shape `Asc count wc wd wh r
     | x::r when String.uppercase_ascii x = "DESC" -> parse center shape `Desc count wc wd wh r
     | x::n::r when String.uppercase_ascii x = "COUNT" ->
       (match (try Some (int_of_string n) with _ -> None), r with
        | Some n, a::r' when n > 0 && String.uppercase_ascii a = "ANY" -> parse center shape sort (Some n) wc wd wh r'
        | Some n, _ when n > 0 -> parse center shape sort (Some n) wc wd wh r
        | _ -> None)
     | x::r when String.uppercase_ascii x = "WITHCOORD" -> parse center shape sort count true wd wh r
     | x::r when String.uppercase_ascii x = "WITHDIST" -> parse center shape sort count wc true wh r
     | x::r when String.uppercase_ascii x = "WITHHASH" -> parse center shape sort count wc wd true r
     | _ -> None in
   (match parse None None `None None false false false rest with
    | None -> Resp.Error "ERR syntax error"
    | Some (center, shape, sort, count, wc, wd, wh) ->
      (match Hashtbl.find_opt zsets k with
       | None -> if exists k then Resp.Error wrong
         else (match center with `Member _ -> Resp.Error "ERR could not decode requested zset member"
               | `LonLat _ -> Resp.Array (Some []))
       | Some h ->
         let center = match center with
           | `LonLat p -> Some p
           | `Member m -> (match Hashtbl.find_opt h m with
               | Some sc -> Some (geo_decode sc) | None -> None) in
         (match center with
          | None -> Resp.Error "ERR could not decode requested zset member"
          | Some (clon, clat) ->
            let unit_factor = match shape with `Radius (_, f) -> f | `Box (_, _, f) -> f in
            let hits = Hashtbl.fold (fun m sc a ->
              let (lon, lat) = geo_decode sc in
              let dist = geo_dist_m (clon, clat) (lon, lat) in
              let inside = match shape with
                | `Radius (rad, _) -> dist <= rad
                | `Box (w, ht, _) ->
                  geo_dist_m (clon, clat) (lon, clat) <= w /. 2.
                  && geo_dist_m (clon, clat) (clon, lat) <= ht /. 2. in
              if inside then (dist, m, sc, lon, lat)::a else a) h [] in
            let hits = match sort with
              | `Asc -> List.sort (fun (d1,m1,_,_,_) (d2,m2,_,_,_) -> if d1<>d2 then compare d1 d2 else compare m1 m2) hits
              | `Desc -> List.sort (fun (d1,m1,_,_,_) (d2,m2,_,_,_) -> if d1<>d2 then compare d2 d1 else compare m2 m1) hits
              | `None -> hits in
            let hits = match count with
              | None -> hits
              | Some n -> let rec take i = function [] -> [] | x::r -> if i<=0 then [] else x::take (i-1) r in take n hits in
            if not (wc || wd || wh) then
              Resp.Array (Some (List.map (fun (_, m, _, _, _) -> Resp.Bulk (Some m)) hits))
            else
              Resp.Array (Some (List.map (fun (dist, m, sc, lon, lat) ->
                Resp.Array (Some (Resp.Bulk (Some m)
                  :: (if wd then [Resp.Bulk (Some (Printf.sprintf "%.4f" (dist /. unit_factor)))] else [])
                  @ (if wh then [Resp.Int (Int64.of_float sc)] else [])
                  @ (if wc then [Resp.Array (Some [Resp.Bulk (Some (Printf.sprintf "%.17g" lon));
                                                    Resp.Bulk (Some (Printf.sprintf "%.17g" lat))])] else [])))) hits)))))
 | "GEOSEARCH"::_, _ -> Resp.Error "ERR wrong number of arguments for 'geosearch' command"
 | "BITCOUNT"::_, _::k::rest ->
   let bitcount v = String.fold_left (fun a c->let n=Char.code c in a+(n land 1)+((n lsr 1) land 1)+((n lsr 2) land 1)+((n lsr 3) land 1)+((n lsr 4) land 1)+((n lsr 5) land 1)+((n lsr 6) land 1)+((n lsr 7) land 1)) 0 v in
   (match rest with [] -> if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else Resp.Int (Int64.of_int (match Hashtbl.find_opt tbl k with Some v->bitcount v|None->0))
    | [s;e] | [s;e;"BYTE"] ->
      (match int_of_string_opt s, int_of_string_opt e with Some s, Some e ->
        if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else
        let v = match Hashtbl.find_opt tbl k with Some v->v|None->"" in
        let len=String.length v in
        let norm x = if x<0 then len+x else x in
        let s=norm s and e=norm e in
        let s=max 0 s and e=min (len-1) e in
        if len=0||s>e then Resp.Int 0L else Resp.Int (Int64.of_int (bitcount (String.sub v s (e-s+1))))
       | _ -> Resp.Error "ERR value is not an integer or out of range")
    | [s;e;"BIT"] ->
      (match int_of_string_opt s, int_of_string_opt e with Some s, Some e ->
        if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong else
        let v = match Hashtbl.find_opt tbl k with Some v->v|None->"" in
        let len=String.length v*8 in
        let norm x = if x<0 then len+x else x in
        let s=norm s and e=norm e in
        let s=max 0 s and e=min (len-1) e in
        if len=0||s>e then Resp.Int 0L else
        let c=ref 0 in for i=s to e do let byte=i/8 and bit=7-(i mod 8) in c:=!c+((Char.code v.[byte] lsr bit) land 1) done; Resp.Int (Int64.of_int !c)
       | _ -> Resp.Error "ERR value is not an integer or out of range")
    | _ -> Resp.Error "ERR syntax error")
 | "BITCOUNT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'bitcount' command"
 | "GETBIT"::_, _::k::off::rest ->
   if rest <> [] then Resp.Error "ERR wrong number of arguments for 'getbit' command"
   else if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong
   else (match (try Some (int_of_string off) with _ -> None) with
     | Some off when off >= 0 ->
       let byte = off / 8 and bit = 7 - (off mod 8) in
       (match Hashtbl.find_opt tbl k with
        | Some v when byte < String.length v ->
          Resp.Int (Int64.of_int ((Char.code v.[byte] lsr bit) land 1))
        | _ -> Resp.Int 0L)
     | _ -> Resp.Error "ERR bit offset is not an integer or out of range")
 | "GETBIT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'getbit' command"
 | "SETBIT"::_, _::k::off::value::rest ->
   if rest <> [] then Resp.Error "ERR wrong number of arguments for 'setbit' command"
   else if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong
   else (match (try Some (int_of_string off) with _ -> None),
               (try Some (int_of_string value) with _ -> None) with
     | Some off, Some bitval when off >= 0 && off <= 4294967295 && (bitval = 0 || bitval = 1) ->
       let byte = off / 8 and bit = 7 - (off mod 8) in
       let old = match Hashtbl.find_opt tbl k with Some v -> v | None -> "" in
       let buf = Bytes.make (max (String.length old) (byte + 1)) '\000' in
       Bytes.blit_string old 0 buf 0 (String.length old);
       let prev = (Char.code (Bytes.get buf byte) lsr bit) land 1 in
       let cur = Char.code (Bytes.get buf byte) in
       Bytes.set buf byte
         (Char.chr (if bitval = 1 then cur lor (1 lsl bit)
                    else cur land lnot (1 lsl bit)));
       Hashtbl.replace tbl k (Bytes.to_string buf);
       Resp.Int (Int64.of_int prev)
     | Some off, _ when off < 0 -> Resp.Error "ERR bit offset is not an integer or out of range"
     | _, Some bitval when bitval <> 0 && bitval <> 1 ->
       Resp.Error "ERR bit is not an integer or out of range"
     | _ -> Resp.Error "ERR bit offset is not an integer or out of range")
 | "SETBIT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'setbit' command"
 | "BITOP"::op::_, _::_::dest::keys when keys <> [] ->
   let op = String.uppercase_ascii op in
   if not (List.mem op ["AND";"OR";"XOR";"NOT"]) then Resp.Error "ERR syntax error"
   else if op = "NOT" && List.length keys <> 1 then
     Resp.Error "ERR BITOP NOT must be called with a single source key."
   else begin
     List.iter (fun k -> ignore (expired k)) keys;
     if List.exists (fun k -> exists k && not (Hashtbl.mem tbl k)) keys then Resp.Error wrong
     else
       let vals = List.map (fun k -> match Hashtbl.find_opt tbl k with Some v -> v | None -> "") keys in
       let maxlen = List.fold_left (fun a v -> max a (String.length v)) 0 vals in
       if maxlen = 0 then (remove_all dest; Resp.Int 0L)
       else
         let byte_at v i = if i < String.length v then Char.code v.[i] else 0 in
         let buf = Bytes.make maxlen '\000' in
         for i = 0 to maxlen - 1 do
           let bs = List.map (fun v -> byte_at v i) vals in
           let r = match op, bs with
             | "AND", _ -> List.fold_left (land) 0xff bs
             | "OR", _ -> List.fold_left (lor) 0 bs
             | "XOR", _ -> List.fold_left (lxor) 0 bs
             | "NOT", [b] -> lnot b land 0xff
             | _ -> 0 in
           Bytes.set buf i (Char.chr r)
         done;
         remove_all dest;
         Hashtbl.replace tbl dest (Bytes.to_string buf);
         Resp.Int (Int64.of_int maxlen)
   end
 | "BITOP"::_, _ -> Resp.Error "ERR wrong number of arguments for 'bitop' command"
 | "BITPOS"::_, _::k::bits::rest ->
   if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong
   else (match (try Some (int_of_string bits) with _ -> None) with
     | Some bit when bit = 0 || bit = 1 ->
       let parse_int x = try Some (int_of_string x) with _ -> None in
       let spec = match rest with
         | [] -> Some (0, None, `Byte)
         | [st] -> (match parse_int st with Some st -> Some (st, None, `Byte) | None -> None)
         | [st; en] -> (match parse_int st, parse_int en with
             | Some st, Some en -> Some (st, Some en, `Byte) | _ -> None)
         | [st; en; unit] -> (match parse_int st, parse_int en,
                                    String.uppercase_ascii unit with
             | Some st, Some en, "BYTE" -> Some (st, Some en, `Byte)
             | Some st, Some en, "BIT" -> Some (st, Some en, `Bit)
             | _ -> None)
         | _ -> None in
       (match spec with
        | None -> Resp.Error "ERR syntax error"
        | Some (st, en_opt, unit) ->
          let v = match Hashtbl.find_opt tbl k with Some v -> v | None -> "" in
          let len = String.length v in
          let total = len * 8 in
          let to_bit_start x = match unit with
            | `Byte -> (if x < 0 then len + x else x) * 8
            | `Bit -> if x < 0 then total + x else x in
          let to_bit_end x = match unit with
            | `Byte -> (if x < 0 then len + x else x) * 8 + 7
            | `Bit -> if x < 0 then total + x else x in
          let start_bit = max 0 (to_bit_start st) in
          let end_bit = match en_opt with
            | None -> total - 1
            | Some en -> min (total - 1) (to_bit_end en) in
          let rec search i =
            if i > end_bit then None
            else
              let b = (Char.code v.[i / 8] lsr (7 - (i mod 8))) land 1 in
              if b = bit then Some i else search (i + 1) in
          (match (if start_bit <= end_bit then search start_bit else None) with
           | Some i -> Resp.Int (Int64.of_int i)
           | None ->
             if bit = 0 && en_opt = None then
               Resp.Int (Int64.of_int (max start_bit total))
             else Resp.Int (-1L)))
     | _ -> Resp.Error "ERR The bit argument must be 1 or 0.")
 | "BITPOS"::_, _ -> Resp.Error "ERR wrong number of arguments for 'bitpos' command"
 | (("BITFIELD"|"BITFIELD_RO") as cmd)::_, _::k::rest ->
   if exists k && not (Hashtbl.mem tbl k) then Resp.Error wrong
   else
     let parse_type t =
       if String.length t < 2 then None
       else
         let signed = match t.[0] with 'i'|'I' -> Some true | 'u'|'U' -> Some false | _ -> None in
         match signed, (try Some (int_of_string (String.sub t 1 (String.length t - 1))) with _ -> None) with
         | Some signed, Some w when w >= 1 && (if signed then w <= 64 else w <= 63) -> Some (signed, w)
         | _ -> None in
     let parse_offset w o =
       if String.length o > 0 && o.[0] = '#' then
         (match (try Some (int_of_string (String.sub o 1 (String.length o - 1))) with _ -> None) with
          | Some n when n >= 0 && n <= 536870912 / w -> Some (n * w)
          | _ -> None)
       else (match (try Some (int_of_string o) with _ -> None) with
             | Some n when n >= 0 && n <= 536870912 -> Some n
             | _ -> None) in
     (* Parse and validate every subcommand before mutating anything. *)
     let rec parse ops overflow = function
       | [] -> Some (List.rev ops)
       | x::t::o::r when String.uppercase_ascii x = "GET" ->
         (match parse_type t with
          | Some (signed, w) -> (match parse_offset w o with
              | Some off -> parse ((`Get (signed, w, off))::ops) overflow r
              | None -> None)
          | None -> None)
       | x::t::o::v::r when String.uppercase_ascii x = "SET" && cmd = "BITFIELD" ->
         (match parse_type t, (try Some (Int64.of_string v) with _ -> None) with
          | Some (signed, w), Some v -> (match parse_offset w o with
              | Some off -> parse ((`Set (signed, w, off, v))::ops) overflow r
              | None -> None)
          | _ -> None)
       | x::t::o::v::r when String.uppercase_ascii x = "INCRBY" && cmd = "BITFIELD" ->
         (match parse_type t, (try Some (Int64.of_string v) with _ -> None) with
          | Some (signed, w), Some v -> (match parse_offset w o with
              | Some off -> parse ((`Incr (signed, w, off, v, overflow))::ops) overflow r
              | None -> None)
          | _ -> None)
       | x::m::r when String.uppercase_ascii x = "OVERFLOW" && cmd = "BITFIELD" ->
         (match String.uppercase_ascii m with
          | "WRAP" -> parse ops `Wrap r
          | "SAT" -> parse ops `Sat r
          | "FAIL" -> parse ops `Fail r
          | _ -> None)
       | _ -> None in
     (match parse [] `Wrap rest with
      | None -> Resp.Error "ERR syntax error"
      | Some ops ->
        let old = match Hashtbl.find_opt tbl k with Some v -> v | None -> "" in
        let buf = ref (Bytes.of_string old) in
        let get_bit i =
          let byte = i / 8 in
          if byte >= Bytes.length !buf then 0
          else (Char.code (Bytes.get !buf byte) lsr (7 - (i mod 8))) land 1 in
        let read signed w off =
          let acc = ref 0L in
          for i = 0 to w - 1 do
            acc := Int64.logor (Int64.shift_left !acc 1) (Int64.of_int (get_bit (off + i)))
          done;
          if signed && w < 64 && Int64.logand !acc (Int64.shift_left 1L (w - 1)) <> 0L
          then Int64.sub !acc (Int64.shift_left 1L w)
          else !acc in
        let write w off v =
          let need = (off + w + 7) / 8 in
          if need > Bytes.length !buf then begin
            let nb = Bytes.make need '\000' in
            Bytes.blit !buf 0 nb 0 (Bytes.length !buf);
            buf := nb
          end;
          for i = 0 to w - 1 do
            let pos = off + i in
            let byte = pos / 8 and bit = 7 - (pos mod 8) in
            let b = Int64.to_int (Int64.logand (Int64.shift_right_logical v (w - 1 - i)) 1L) in
            let cur = Char.code (Bytes.get !buf byte) in
            Bytes.set !buf byte (Char.chr (if b = 1 then cur lor (1 lsl bit)
                                           else cur land lnot (1 lsl bit)))
          done in
        let range signed w =
          if signed then
            if w = 64 then (Int64.min_int, Int64.max_int)
            else (Int64.neg (Int64.shift_left 1L (w - 1)),
                  Int64.sub (Int64.shift_left 1L (w - 1)) 1L)
          else (0L, if w = 64 then Int64.max_int else Int64.sub (Int64.shift_left 1L w) 1L) in
        let results = List.map (function
          | `Get (signed, w, off) -> Resp.Int (read signed w off)
          | `Set (signed, w, off, v) ->
            let prev = read signed w off in write w off v; Resp.Int prev
          | `Incr (signed, w, off, delta, overflow) ->
            let cur = read signed w off in
            let (lo, hi) = range signed w in
            (* Overflow of the mathematical sum, checked without wrapping. *)
            let over = (delta > 0L && cur > Int64.sub hi delta)
                       || (delta < 0L && ((lo = 0L && delta = Int64.min_int)
                                          || cur < Int64.sub lo delta)) in
            (match overflow, over with
             | `Fail, true -> Resp.Bulk None
             | `Sat, true ->
               let nv = if delta > 0L then hi else lo in
               write w off nv; Resp.Int nv
             | _ ->
               (* WRAP (and in-range): Int64 addition then truncate to w
                  bits on write; read back for the signed interpretation. *)
               write w off (Int64.add cur delta);
               Resp.Int (read signed w off))) ops in
        if cmd = "BITFIELD" && Bytes.length !buf > 0 then
          Hashtbl.replace tbl k (Bytes.to_string !buf);
        Resp.Array (Some results))
 | (("BITFIELD"|"BITFIELD_RO") as cmd)::_, _ ->
   Resp.Error ("ERR wrong number of arguments for '" ^ String.lowercase_ascii cmd ^ "' command")
 | "PFADD"::_, _::k::ms ->
   if exists k && not (Hashtbl.mem hlls k) then Resp.Error wrong
   else (let (h, created) = match Hashtbl.find_opt hlls k with Some h -> (h, false) | None -> let h = Hashtbl.create 16 in Hashtbl.add hlls k h; (h, true) in
     let before = Hashtbl.length h in
     List.iter (fun m -> Hashtbl.replace h m ()) ms;
     Resp.Int (if created || Hashtbl.length h > before then 1L else 0L))
 | "PFADD"::_, _ -> Resp.Error "ERR wrong number of arguments for 'pfadd' command"
 | "PFCOUNT"::_, _::ks when ks <> [] ->
   List.iter (fun k -> ignore (expired k)) ks;
   if List.exists (fun k -> exists k && not (Hashtbl.mem hlls k)) ks then Resp.Error wrong
   else (let u = Hashtbl.create 64 in
     List.iter (fun k -> match Hashtbl.find_opt hlls k with Some h -> Hashtbl.iter (fun m () -> Hashtbl.replace u m ()) h | None -> ()) ks;
     Resp.Int (Int64.of_int (Hashtbl.length u)))
 | "PFCOUNT"::_, _ -> Resp.Error "ERR wrong number of arguments for 'pfcount' command"
 | "PFMERGE"::_, _::dest::srcs ->
   List.iter (fun k -> ignore (expired k)) srcs;
   if List.exists (fun k -> exists k && not (Hashtbl.mem hlls k)) (dest::srcs) then Resp.Error wrong
   else (let u = Hashtbl.create 64 in
     List.iter (fun k -> match Hashtbl.find_opt hlls k with Some h -> Hashtbl.iter (fun m () -> Hashtbl.replace u m ()) h | None -> ()) (dest::srcs);
     Hashtbl.replace hlls dest u;
     Resp.Simple "OK")
 | "PFMERGE"::_, _ -> Resp.Error "ERR wrong number of arguments for 'pfmerge' command"
 | "XADD"::_, _::k::rest ->
   if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
   else
     let rec opts nomk maxlen minid = function
       | x::r when String.uppercase_ascii x="NOMKSTREAM" -> opts true maxlen minid r
       | x::r when String.uppercase_ascii x="MAXLEN" ->
         let r = match r with ("="|"~")::rr -> rr | _ -> r in
         (match r with
          | y::rr -> (match (try Some (int_of_string y) with _->None) with
              | Some n when n>=0 -> opts nomk (Some n) minid rr
              | _ -> None)
          | [] -> None)
       | x::r when String.uppercase_ascii x="MINID" -> let r=match r with ("="|"~")::rr->rr|_->r in (match r with y::rr->(match String.split_on_char '-' y with [a;b]->(match (try Some (Int64.of_string a,Int64.of_string b) with _->None) with Some id->opts nomk maxlen (Some id) rr|None->None)|[a]->(match (try Some (Int64.of_string a) with _->None) with Some a->opts nomk maxlen (Some (a,0L)) rr|None->None)|_->None)|[]->None)
       | x::r -> Some (nomk, maxlen, minid, x, r)
       | [] -> None in
     (match opts false None None rest with
      | None -> Resp.Error "ERR syntax error"
      | Some (nomk, maxlen, minid, ids, fields) ->
        if fields=[] || List.length fields mod 2=1 then Resp.Error "ERR wrong number of arguments for 'xadd' command"
        else if nomk && not (Hashtbl.mem streams k) then Resp.Bulk None
        else
          let existed = Hashtbl.mem streams k in
          let r = match Hashtbl.find_opt streams k with Some r->r | None->let r=ref [] in Hashtbl.replace streams k r; r in
          let meta = stream_meta_of k r in
          let (meta_last, entries_added, max_deleted) = !meta in
          let top = match List.rev !r with (id,_)::_ -> Some id | [] -> None in
          let last = match top with Some t when t>meta_last -> Some t | _ -> if meta_last=(0L,0L) then top else Some meta_last in
          let now_ms = Int64.of_float (Unix.gettimeofday() *. 1000.) in
          let parsed =
            if ids="*" then
              (match last with
               | Some (ms,seq) when ms>=now_ms -> Some (ms, Int64.add seq 1L)
               | _ -> Some (now_ms, 0L))
            else match String.split_on_char '-' ids with
              | [ms] -> (match (try Some (Int64.of_string ms) with _->None) with Some ms when ms>=0L -> Some (ms, if ms=0L then 1L else 0L) | _ -> None)
              | [ms;"*"] -> (match (try Some (Int64.of_string ms) with _->None) with
                  | Some ms when ms>=0L ->
                    Some (ms, (match last with Some (lms,seq) when lms=ms -> Int64.add seq 1L | _ -> if ms=0L then 1L else 0L))
                  | _ -> None)
              | [ms;seq] -> (match (try Some (Int64.of_string ms, Int64.of_string seq) with _->None) with Some (ms,seq) when ms>=0L && seq>=0L -> Some (ms,seq) | _ -> None)
              | _ -> None in
          (match parsed with
           | None -> if not existed && !r=[] then (Hashtbl.remove streams k; Hashtbl.remove stream_meta k); Resp.Error "ERR Invalid stream ID specified as stream command argument"
           | Some (0L,0L) -> if not existed && !r=[] then (Hashtbl.remove streams k; Hashtbl.remove stream_meta k); Resp.Error "ERR The ID specified in XADD must be greater than 0-0"
           | Some id when (match last with Some l -> id<=l | None -> false) ->
             Resp.Error "ERR The ID specified in XADD is equal or smaller than the target stream top item"
           | Some (ms,seq) ->
             r := !r @ [((ms,seq), fields)];
             let max_deleted = ref max_deleted in
             (match maxlen with
              | Some n -> while List.length !r > n do (match !r with (id,_)::_ -> if id> !max_deleted then max_deleted:=id | [] -> ()); r := List.tl !r done
              | None -> ());
             (match minid with Some mid->while (match !r with (id,_)::_ -> id<mid|[]->false) do (match !r with (id,_)::_ -> if id> !max_deleted then max_deleted:=id|[]->()); r:=List.tl !r done|None->());
             meta := ((ms,seq), Int64.succ entries_added, !max_deleted);
             Resp.Bulk (Some (Int64.to_string ms ^ "-" ^ Int64.to_string seq))))
 | "XADD"::_, _ -> Resp.Error "ERR wrong number of arguments for 'xadd' command"
 | "XLEN"::_, _::k::[] ->
   if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
   else Resp.Int (Int64.of_int (match Hashtbl.find_opt streams k with Some r->List.length !r | None->0))
 | "XLEN"::_, _ -> Resp.Error "ERR wrong number of arguments for 'xlen' command"
 | ("XRANGE"|"XREVRANGE") as cmd::_, _::k::a::b::rest ->
   if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong else
   let parse_id s = if s="-" then (Int64.min_int,Int64.min_int) else if s="+" then (Int64.max_int,Int64.max_int) else match String.split_on_char '-' s with [m]->(Int64.of_string m,0L)|[m;q]->(Int64.of_string m,Int64.of_string q)|_->(0L,0L) in
   let lo,hi=if cmd="XRANGE" then (parse_id a,parse_id b) else (parse_id b,parse_id a) in
   let cnt=match rest with ["COUNT";n]->int_of_string n|_->max_int in
   let entries=match Hashtbl.find_opt streams k with Some r->List.filter (fun (id,_)->id>=lo&&id<=hi) !r|None->[] in
   let entries=if cmd="XREVRANGE" then List.rev entries else entries in
   let entries=List.filteri (fun i _->i<cnt) entries in
   Resp.Array (Some (List.map (fun ((ms,seq),f)->Resp.Array (Some [Resp.Bulk (Some (Printf.sprintf "%Ld-%Ld" ms seq));Resp.Array (Some (List.map (fun x->Resp.Bulk (Some x)) f))])) entries))
 | "XREAD"::_, args -> xread args
 | "XTRIM"::_, _::k::rest ->
   let up = List.map String.uppercase_ascii rest in
   let parse_minid v = match String.split_on_char '-' v with
     | [ms] -> (match Int64.of_string_opt ms with Some ms when ms>=0L -> Some (ms,0L) | _ -> None)
     | [ms;seq] -> (match Int64.of_string_opt ms, Int64.of_string_opt seq with Some ms,Some seq when ms>=0L && seq>=0L -> Some (ms,seq) | _ -> None)
     | _ -> None in
   let parsed = match up, rest with
     | ("MAXLEN"::tl), (_::rtl) | ("MINID"::tl), (_::rtl) ->
       let strategy = List.hd up in
       let approx, tl, rtl = match tl, rtl with
         | ("="::t), (_::r) -> (false,t,r) | ("~"::t), (_::r) -> (true,t,r) | _ -> (false,tl,rtl) in
       (match tl, rtl with
        | [_], [v] -> Some (strategy, approx, v, None)
        | [_;"LIMIT";_], [v;_;n] when approx ->
          (match int_of_string_opt n with Some lim when lim>=0 -> Some (strategy, approx, v, Some lim) | _ -> None)
        | _ -> None)
     | _ -> None in
   (match parsed with
    | None -> Resp.Error "ERR syntax error"
    | Some (strategy, _approx, v, limit) ->
      let threshold = if strategy="MAXLEN"
        then (match int_of_string_opt v with Some n when n>=0 -> Some (`Len n) | _ -> None)
        else (match parse_minid v with Some id -> Some (`Id id) | None -> None) in
      (match threshold with
       | None -> Resp.Error (if strategy="MAXLEN" then "ERR value is not an integer or out of range"
                             else "ERR Invalid stream ID specified as stream command argument")
       | Some thr ->
         if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
         else (match Hashtbl.find_opt streams k with
          | None -> Resp.Int 0L
          | Some r ->
            let cap = match limit with Some lim -> lim | None -> max_int in
            let deletable = match thr with
              | `Len keep -> max 0 (List.length !r - keep)
              | `Id minid -> List.length (List.filter (fun (id,_) -> id < minid) !r) in
            let ndel = min cap deletable in
            let dropped = List.filteri (fun i _ -> i < ndel) !r in
            r := List.filteri (fun i _ -> i >= ndel) !r;
            let meta = stream_meta_of k r in
            let (l,ea,md) = !meta in
            let md = List.fold_left (fun acc (id,_) -> max acc id) md dropped in
            meta := (l,ea,md);
            Resp.Int (Int64.of_int ndel))))
 | "XTRIM"::_, _ -> Resp.Error "ERR wrong number of arguments for 'xtrim' command"
 | "XDEL"::_, _::k::ids -> (match Hashtbl.find_opt streams k with None->Resp.Int 0L|Some r->let before=List.length !r in let dropped=List.filter (fun (id,_)->List.mem (fmt_stream_id id) ids) !r in r:=List.filter (fun (id,_)->not (List.mem (fmt_stream_id id) ids)) !r; let meta=stream_meta_of k r in let (l,ea,md)= !meta in let md=List.fold_left (fun acc (id,_)->max acc id) md dropped in meta:=(l,ea,md);Resp.Int (Int64.of_int (before-List.length !r)))
 | "XINFO"::"STREAM"::_, _::_::k::_ -> (match Hashtbl.find_opt streams k with Some r -> let (last_id,entries_added,max_deleted)= !(stream_meta_of k r) in let entry_resp = function (id,f) -> Resp.Array (Some [Resp.Bulk (Some (fmt_stream_id id));Resp.Array (Some (List.map (fun x->Resp.Bulk (Some x)) f))]) in Resp.Array (Some [Resp.Bulk (Some "length");Resp.Int (Int64.of_int (List.length !r));Resp.Bulk (Some "last-generated-id");Resp.Bulk (Some (fmt_stream_id last_id));Resp.Bulk (Some "max-deleted-entry-id");Resp.Bulk (Some (fmt_stream_id max_deleted));Resp.Bulk (Some "entries-added");Resp.Int entries_added;Resp.Bulk (Some "first-entry");(match !r with e::_ -> entry_resp e | [] -> Resp.Bulk None);Resp.Bulk (Some "last-entry");(match List.rev !r with e::_ -> entry_resp e | [] -> Resp.Bulk None)]) | None -> Resp.Error "ERR no such key")
 | "XINFO"::"GROUPS"::_, _::_::k::_ ->
   if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
   else if not (Hashtbl.mem streams k) then Resp.Error "ERR no such key"
   else let gs = Hashtbl.fold (fun (kk,g) pel acc -> if kk=k then (g,pel)::acc else acc) groups [] |> List.sort compare in
     Resp.Array (Some (List.map (fun (g,pel) ->
       let cs = Hashtbl.create 4 in
       Hashtbl.iter (fun (kk,gg,c) _ -> if kk=k && gg=g then Hashtbl.replace cs c ()) consumers;
       List.iter (fun id -> match pel_entry k g id with Some (c,_,_) -> Hashtbl.replace cs c () | None -> ()) !pel;
       let entries_read = Hashtbl.find_opt group_entries_read (k,g) in
       let lag = match entries_read, Hashtbl.find_opt streams k with
         | Some er, Some r ->
           let (_,entries_added,_) = !(stream_meta_of k r) in
           if er <= entries_added then Resp.Int (Int64.sub entries_added er) else Resp.Bulk None
         | _ -> Resp.Bulk None in
       Resp.Array (Some [Resp.Bulk (Some "name"); Resp.Bulk (Some g);
         Resp.Bulk (Some "consumers"); Resp.Int (Int64.of_int (Hashtbl.length cs));
         Resp.Bulk (Some "pending"); Resp.Int (Int64.of_int (List.length !pel));
         Resp.Bulk (Some "last-delivered-id");
         Resp.Bulk (Some (fmt_stream_id (match Hashtbl.find_opt group_last (k,g) with Some id -> id | None -> (0L,0L))));
         Resp.Bulk (Some "entries-read");
         (match entries_read with Some er -> Resp.Int er | None -> Resp.Bulk None);
         Resp.Bulk (Some "lag"); lag])) gs))
 | "XINFO"::"HELP"::_, [_;_] -> Resp.Array (Some (List.map (fun s->Resp.Bulk (Some s)) ["XINFO <subcommand> [<arg> ...]. Subcommands are:";"CONSUMERS <key> <groupname>\n    Return the list of consumers for a consumer group.";"GROUPS <key>\n    Return the list of consumer groups for a stream.";"HELP\n    Return this help.";"STREAM <key> [FULL [COUNT <count>]]\n    Return information about a stream."]))
 | "XINFO"::"HELP"::_, _ -> Resp.Error "ERR unknown subcommand or wrong number of arguments for 'help'. Try XINFO HELP."
 | "XINFO"::"CONSUMERS"::_, [_;_;k;g] ->
   if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
   else if not (Hashtbl.mem streams k) then Resp.Error "ERR no such key"
   else if not (Hashtbl.mem groups (k,g)) then Resp.Error "NOGROUP No such consumer group"
   else let cs = Hashtbl.create 4 in
     Hashtbl.iter (fun (kk,gg,c) _ -> if kk=k && gg=g then Hashtbl.replace cs c ()) consumers;
     (match Hashtbl.find_opt groups (k,g) with Some pel -> List.iter (fun id -> match pel_entry k g id with Some (c,_,_) -> Hashtbl.replace cs c () | None -> ()) !pel | None -> ());
     Resp.Array (Some (List.map (fun c ->
       let pending = match Hashtbl.find_opt groups (k,g) with Some pel -> List.length (List.filter (fun id -> match pel_entry k g id with Some (cc,_,_) -> cc=c | None -> false) !pel) | None -> 0 in
       Resp.Array (Some [Resp.Bulk (Some "name"); Resp.Bulk (Some c);
         Resp.Bulk (Some "pending"); Resp.Int (Int64.of_int pending);
         Resp.Bulk (Some "idle"); Resp.Int 0L;
         Resp.Bulk (Some "inactive"); Resp.Int 0L]))
       (Hashtbl.fold (fun c () acc -> c::acc) cs [] |> List.sort compare)))
 | "XINFO"::_, _ -> Resp.Array (Some [])
 | "XGROUP"::"CREATE"::_, _::_::k::g::id::rest ->
   (* XGROUP CREATE key group id|$ [MKSTREAM] [ENTRIESREAD entries_read] *)
   let rec opts mkstream entries_read = function
     | [] -> Ok (mkstream, entries_read)
     | x::tl when String.uppercase_ascii x="MKSTREAM" -> opts true entries_read tl
     | x::v::tl when String.uppercase_ascii x="ENTRIESREAD" ->
       if entries_read<>None then Error "ERR syntax error"
       else (match Int64.of_string_opt v with Some n when n>=0L -> opts mkstream (Some n) tl
             | _ -> Error "ERR value is not an integer or out of range")
     | _ -> Error "ERR syntax error" in
   if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
   else (match opts false None rest with
     | Error e -> Resp.Error e
     | Ok (mkstream, entries_read) ->
       if Hashtbl.mem groups (k,g) then Resp.Error "BUSYGROUP Consumer Group name already exists"
       else if not (Hashtbl.mem streams k) && not mkstream
         then Resp.Error "ERR The XGROUP subcommand requires the key to exist. Note that for CREATE you may want to use the MKSTREAM option to create an empty stream automatically."
       else
         let top = match Hashtbl.find_opt streams k with
           | Some r -> (match List.rev !r with (eid,_)::_ -> eid | [] -> (0L,0L)) | None -> (0L,0L) in
         (match if id="$" then Some top else parse_stream_id id with
          | None -> Resp.Error "ERR Invalid stream ID specified as stream command argument"
          | Some last ->
            if not (Hashtbl.mem streams k) then
              (Hashtbl.replace streams k (ref []);
               ignore (stream_meta_of k (Hashtbl.find streams k)));
            Hashtbl.replace groups (k,g) (ref []);
            Hashtbl.replace group_last (k,g) last;
            (match entries_read with
             | Some er -> Hashtbl.replace group_entries_read (k,g) er
             | None -> Hashtbl.remove group_entries_read (k,g));
            Resp.Simple "OK"))
 | "XGROUP"::"SETID"::_, _::_::k::g::id::rest ->
   (* XGROUP SETID key group id|$ [ENTRIESREAD entries_read]:
      rewinds/advances last-delivered-id; PEL is untouched. *)
   let rec opts entries_read = function
     | [] -> Ok entries_read
     | x::v::tl when String.uppercase_ascii x="ENTRIESREAD" ->
       if entries_read<>None then Error "ERR syntax error"
       else (match Int64.of_string_opt v with Some n when n>=0L -> opts (Some n) tl
             | _ -> Error "ERR value is not an integer or out of range")
     | _ -> Error "ERR syntax error" in
   if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
   else if not (Hashtbl.mem groups (k,g)) then nogroup k g "XGROUP"
   else (match opts None rest with
     | Error e -> Resp.Error e
     | Ok entries_read ->
       let top = match Hashtbl.find_opt streams k with
         | Some r -> (match List.rev !r with (eid,_)::_ -> eid | [] -> (0L,0L)) | None -> (0L,0L) in
       (match if id="$" then Some top else parse_stream_id id with
        | None -> Resp.Error "ERR Invalid stream ID specified as stream command argument"
        | Some last ->
          Hashtbl.replace group_last (k,g) last;
          (match entries_read with
           | Some er -> Hashtbl.replace group_entries_read (k,g) er | None -> ());
          Resp.Simple "OK"))
 | "XGROUP"::"CREATECONSUMER"::_, _::_::k::g::c::rest ->
   if rest<>[] then Resp.Error "ERR syntax error"
   else if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
   else if not (Hashtbl.mem groups (k,g)) then nogroup k g "XGROUP"
   else if Hashtbl.mem consumers (k,g,c) then Resp.Int 0L
   else (register_consumer k g c false; Resp.Int 1L)
 | "XGROUP"::"DELCONSUMER"::_, _::_::k::g::c::rest ->
   (* Returns the number of pending entries the consumer had; those
      entries leave the PEL along with the consumer. *)
   if rest<>[] then Resp.Error "ERR syntax error"
   else if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
   else (match Hashtbl.find_opt groups (k,g) with
     | None -> nogroup k g "XGROUP"
     | Some pel ->
       let mine = List.filter (fun id -> match pel_entry k g id with
         | Some (owner,_,_) -> owner=c | None -> false) !pel in
       pel := List.filter (fun id -> not (List.mem id mine)) !pel;
       List.iter (fun id -> Hashtbl.remove pel_meta (k,g,id)) mine;
       Hashtbl.remove consumers (k,g,c);
       Resp.Int (Int64.of_int (List.length mine)))
 | "XGROUP"::"DESTROY"::_, _::_::k::g::rest ->
   if rest<>[] then Resp.Error "ERR syntax error"
   else Resp.Int (if Hashtbl.mem groups (k,g) then
     (Hashtbl.remove groups (k,g); Hashtbl.remove group_last (k,g);
      Hashtbl.remove group_entries_read (k,g);
      Hashtbl.filter_map_inplace (fun (kk,gg,_) v -> if kk=k && gg=g then None else Some v) pel_meta;
      Hashtbl.filter_map_inplace (fun (kk,gg,_) v -> if kk=k && gg=g then None else Some v) consumers;
      1L) else 0L)
 | "XGROUP"::"HELP"::_, [_;_] ->
   Resp.Array (Some (List.map (fun x -> Resp.Bulk (Some x)) [
     "XGROUP <subcommand> [<arg> [value] [opt] ...]. Subcommands are:";
     "CREATE <key> <groupname> <id or $> [MKSTREAM] [ENTRIESREAD <entries_read>]\n    Create a new consumer group uniquely identified by <groupname> for the stream stored at <key>.";
     "SETID <key> <groupname> <id or $> [ENTRIESREAD <entries_read>]\n    Set the last delivered ID for a consumer group.";
     "CREATECONSUMER <key> <groupname> <consumername>\n    Create a new consumer named <consumername> in the consumer group <groupname> of the stream stored at <key>.";
     "DELCONSUMER <key> <groupname> <consumername>\n    Delete a specific consumer from the consumer group.";
     "DESTROY <key> <groupname>\n    Destroy a consumer group.";
     "HELP\n    Print this help."]))
 | "XGROUP"::sub::_, _ ->
   Resp.Error (Printf.sprintf "ERR unknown subcommand or wrong number of arguments for '%s'. Try XGROUP HELP."
     (String.lowercase_ascii sub))
 | "XGROUP"::_, _ -> Resp.Error "ERR wrong number of arguments for 'xgroup' command"
 | "XPENDING"::_, _::k::g::rest -> xpending k g rest
 | "XPENDING"::_, _ -> Resp.Error "ERR wrong number of arguments for 'xpending' command"
 | "XACK"::_, _::k::g::ids -> (match Hashtbl.find_opt groups (k,g) with None->Resp.Int 0L|Some r->let acked=List.filter (fun id->List.mem id ids) !r in r:=List.filter (fun id->not (List.mem id ids)) !r; List.iter (fun id->Hashtbl.remove pel_meta (k,g,id)) acked; Resp.Int (Int64.of_int (List.length acked)))
 | "XAUTOCLAIM"::_, _::k::g::consumer::min_idle::start::rest -> xautoclaim k g consumer min_idle start rest
 | "XAUTOCLAIM"::_, _ -> Resp.Error "ERR wrong number of arguments for 'xautoclaim' command"
 | "XCLAIM"::_, _::k::g::consumer::min_idle::rest -> xclaim k g consumer min_idle rest
 | "XCLAIM"::_, _ -> Resp.Error "ERR wrong number of arguments for 'xclaim' command"
 | "XSETID"::_, _::k::ids::rest ->
   if exists k && not (Hashtbl.mem streams k) then Resp.Error wrong
   else (match Hashtbl.find_opt streams k with
     | None -> Resp.Error "ERR The XSETID command requires the key to exist"
     | Some r ->
       let rec opts entries_added max_deleted = function
         | [] -> Ok (entries_added, max_deleted)
         | x::v::tl when String.uppercase_ascii x="ENTRIESADDED" ->
           if entries_added<>None then Error "ERR syntax error"
           else (match Int64.of_string_opt v with Some n when n>=0L -> opts (Some n) max_deleted tl | _ -> Error "ERR value is not an integer or out of range")
         | x::v::tl when String.uppercase_ascii x="MAXDELETEDID" ->
           if max_deleted<>None then Error "ERR syntax error"
           else (match parse_stream_id v with Some id -> opts entries_added (Some id) tl | None -> Error "ERR Invalid stream ID specified as stream command argument")
         | _ -> Error "ERR syntax error" in
       (match parse_stream_id ids, opts None None rest with
        | None, _ -> Resp.Error "ERR Invalid stream ID specified as stream command argument"
        | _, Error e -> Resp.Error e
        | Some last_id, Ok (entries_added_opt, max_deleted_opt) ->
          let meta = stream_meta_of k r in
          let (_, entries_added, max_deleted) = !meta in
          let top = match List.rev !r with (id,_)::_ -> Some id | [] -> None in
          if (match top with Some t -> last_id < t | None -> false) then
            Resp.Error "ERR The ID specified in XSETID is smaller than the target stream top item"
          else if (match entries_added_opt with Some n -> n < Int64.of_int (List.length !r) | None -> false) then
            Resp.Error "ERR The ENTRIESADDED specified in XSETID is smaller than the target stream length"
          else if (match max_deleted_opt with Some md -> md > last_id | None -> false) then
            Resp.Error "ERR The MAXDELETEDID specified in XSETID is greater than the target stream last generated ID"
          else
            (* Omitted ENTRIESADDED leaves the counter unchanged; omitted
               MAXDELETEDID leaves it unchanged but clamped to last_id so
               XSETID 0-0 can reset an emptied stream. *)
            let entries_added = match entries_added_opt with Some n -> n | None -> entries_added in
            let max_deleted = match max_deleted_opt with Some md -> md | None -> min max_deleted last_id in
            meta := (last_id, entries_added, max_deleted);
            Resp.Simple "OK"))
 | "XSETID"::_, _ -> Resp.Error "ERR wrong number of arguments for 'xsetid' command"
 | "MULTI"::_, [_] -> Resp.Simple "OK"
 | "MULTI"::_, _ -> Resp.Error "ERR wrong number of arguments for 'multi' command"
 | "EXEC"::_, [_] -> if List.exists (fun (k,v)->Hashtbl.find_opt tbl k<>v) !watched then (watched:=[];Resp.Array None) else (watched:=[];Resp.Array (Some []))
 | "EXEC"::_, _ -> Resp.Error "ERR wrong number of arguments for 'exec' command"
 | "DISCARD"::_, [_] -> Resp.Simple "OK"
 | "DISCARD"::_, _ -> Resp.Error "ERR wrong number of arguments for 'discard' command"
 | "WATCH"::_, _::(_::_ as ks) -> watched:=List.map (fun k->(k,Hashtbl.find_opt tbl k)) ks;Resp.Simple "OK"
 | "WATCH"::_, _ -> Resp.Error "ERR wrong number of arguments for 'watch' command"
 | "UNWATCH"::_, [_] -> watched:=[];Resp.Simple "OK"
 | "UNWATCH"::_, _ -> Resp.Error "ERR wrong number of arguments for 'unwatch' command"
 | "XREADGROUP"::_, args -> (match args with _::"GROUP"::g::consumer::"STREAMS"::k::">"::_ -> (match Hashtbl.find_opt streams k,Hashtbl.find_opt groups (k,g) with Some r,Some pel->register_consumer k g consumer true;let last=match Hashtbl.find_opt group_last (k,g) with Some id->id|None->(0L,0L) in let fresh=List.filter (fun (eid,_)->eid>last) !r in let now=now_ms () in List.iter (fun (eid,_)->let id=fmt_stream_id eid in if not (List.mem id !pel) then pel:=!pel@[id]; Hashtbl.replace pel_meta (k,g,id) (consumer,now,1L)) fresh; (match List.rev fresh with (eid,_)::_ -> Hashtbl.replace group_last (k,g) eid | [] -> ());(match Hashtbl.find_opt group_entries_read (k,g) with Some er -> Hashtbl.replace group_entries_read (k,g) (Int64.add er (Int64.of_int (List.length fresh))) | None -> ()); let r=ref fresh in Resp.Array (Some [Resp.Array (Some [Resp.Bulk (Some k);Resp.Array (Some (List.map (fun ((ms,seq),f)->Resp.Array (Some [Resp.Bulk (Some (Printf.sprintf "%Ld-%Ld" ms seq));Resp.Array (Some (List.map (fun x->Resp.Bulk (Some x)) f))])) !r))])])|_->Resp.Array None)|_->Resp.Array None)
 | "SETEX"::_, _::k::sec::v::[] ->
   (match Int64.of_string_opt sec with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some n when n <= 0L -> Resp.Error "ERR invalid expire time in 'setex' command"
    | Some n -> remove_all k; Hashtbl.replace tbl k v;
      Hashtbl.replace expiry k (Unix.gettimeofday() +. Int64.to_float n);
      Resp.Simple "OK")
 | "SETEX"::_, _ -> Resp.Error "ERR wrong number of arguments for 'setex' command"
 | "PSETEX"::_, _::k::ms::v::[] ->
   (match Int64.of_string_opt ms with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some n when n <= 0L -> Resp.Error "ERR invalid expire time in 'psetex' command"
    | Some n -> remove_all k; Hashtbl.replace tbl k v;
      Hashtbl.replace expiry k (Unix.gettimeofday() +. Int64.to_float n /. 1000.);
      Resp.Simple "OK")
 | "PSETEX"::_, _ -> Resp.Error "ERR wrong number of arguments for 'psetex' command"
 | "MSETNX"::_, _::rest -> if rest=[] || List.length rest mod 2=1 then Resp.Error "ERR wrong number of arguments for 'msetnx' command" else (let rec pairs=function k::v::t->(k,v)::pairs t|_->[] in let ps=pairs rest in List.iter (fun (k,_)->ignore (expired k)) ps; if List.exists (fun (k,_)->exists k) ps then Resp.Int 0L else (List.iter (fun (k,v)->Hashtbl.replace tbl k v) ps;Resp.Int 1L))
 | "BZMPOP"::_, _::timeout_s::nk::rest -> (match float_of_string_opt timeout_s,int_of_string_opt nk with Some t,Some n when t>=0.&&n>0&&List.length rest>=n+1->let keys=List.filteri (fun i _->i<n) rest in let dir=String.uppercase_ascii (List.nth rest n) in let cnt=match List.filteri (fun i _->i>n) rest with [c;x] when String.uppercase_ascii c="COUNT"->(match int_of_string_opt x with Some v->v|None->0)|[]->1|_->0 in if not (List.mem dir ["MIN";"MAX"])||cnt<=0 then Resp.Error "ERR syntax error" else let deadline=if t=0. then infinity else Unix.gettimeofday()+.t in let rec go () = let rec scan=function []->None|k::ks->(ignore (expired k); if exists k && not (Hashtbl.mem zsets k) then Some (Resp.Error wrong) else match Hashtbl.find_opt zsets k with Some h when Hashtbl.length h>0->let sorted=List.sort (fun (x,a)(y,b)->if a<>b then (if dir="MIN" then compare a b else compare b a) else compare x y) (Hashtbl.fold (fun m sc acc->(m,sc)::acc) h []) in let take=List.filteri (fun i _->i<cnt) sorted in List.iter (fun (m,_)->Hashtbl.remove h m) take; if Hashtbl.length h=0 then remove_all k; Some (Resp.Array (Some [Resp.Bulk (Some k);Resp.Array (Some (List.map (fun (m,sc)->Resp.Array (Some [Resp.Bulk (Some m);Resp.Bulk (Some (Printf.sprintf "%.17g" sc))])) take))]))|_->scan ks) in match scan keys with Some x->x|None->if Unix.gettimeofday()>=deadline then Resp.Array None else (Unix.sleepf 0.01;go ()) in go ()|_->Resp.Error "ERR syntax error")
 | "ZMPOP"::_, _::nk::rest -> (match int_of_string_opt nk with Some n when n>0 && List.length rest>=n+1 -> let keys=List.filteri (fun i _->i<n) rest in let dir=List.nth rest n in let cnt=match List.filteri (fun i _->i>n) rest with ["COUNT";c]->int_of_string c|_->1 in let rec go=function []->Resp.Array None|k::t->(match Hashtbl.find_opt zsets k with Some h when Hashtbl.length h>0 -> let sorted=List.sort (fun (x,a)(y,b)->if a<>b then (if dir="MIN" then compare a b else compare b a) else compare x y) (Hashtbl.fold (fun m sc acc->(m,sc)::acc) h []) in let take=List.filteri (fun i _->i<cnt) sorted in List.iter (fun (m,_)->Hashtbl.remove h m) take;Resp.Array (Some [Resp.Bulk (Some k);Resp.Array (Some (List.map (fun (m,sc)->Resp.Array (Some [Resp.Bulk (Some m);Resp.Bulk (Some (Printf.sprintf "%g" sc))])) take))])|_->go t) in go keys|_->Resp.Error "ERR syntax error")
 | "ZRANGESTORE"::_, _::dst::src::a::b::_ -> (match int_of_string_opt a,int_of_string_opt b with Some ai,Some bi->(match Hashtbl.find_opt zsets src with None->Hashtbl.remove zsets dst;Resp.Int 0L|Some h->let sorted=List.sort (fun (x,s1)(y,s2)->if s1<>s2 then compare s1 s2 else compare x y) (Hashtbl.fold (fun m sc acc->(m,sc)::acc) h []) in let n=List.length sorted in let lo=max 0 (if ai<0 then n+ai else ai) in let hi=min (n-1) (if bi<0 then n+bi else bi) in let take=List.filteri (fun i _->i>=lo&&i<=hi) sorted in let nh=Hashtbl.create 16 in List.iter (fun (m,sc)->Hashtbl.replace nh m sc) take;Hashtbl.replace zsets dst nh;Resp.Int (Int64.of_int (List.length take)))|_->Resp.Error "ERR value is not an integer or out of range")
 | "ZDIFF"::_, _::nk::rest ->
   (match int_of_string_opt nk with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some n when n <= 0 -> Resp.Error "ERR at least 1 input key is needed for 'zdiff' command"
    | Some n ->
      let keys = List.filteri (fun i _ -> i < n) rest in
      let opts = List.filteri (fun i _ -> i >= n) rest in
      let withscores = match opts with [] -> Some false | [o] when String.uppercase_ascii o = "WITHSCORES" -> Some true | _ -> None in
      (match withscores with
       | None -> Resp.Error "ERR syntax error"
       | Some _ when List.length keys < n -> Resp.Error "ERR syntax error"
       | Some ws ->
         List.iter (fun k -> ignore (expired k)) keys;
         if List.exists (fun k -> exists k && not (Hashtbl.mem zsets k)) keys then Resp.Error wrong
         else
           let first = match keys with k::_ -> (match Hashtbl.find_opt zsets k with Some h -> Hashtbl.fold (fun m sc acc -> (m,sc)::acc) h [] | None -> []) | [] -> [] in
           let others = match keys with _::t -> t | [] -> [] in
           let excluded m = List.exists (fun k -> match Hashtbl.find_opt zsets k with Some h -> Hashtbl.mem h m | None -> false) others in
           let diff = List.sort (fun (x,a) (y,b) -> if a <> b then compare a b else compare x y) (List.filter (fun (m,_) -> not (excluded m)) first) in
           Resp.Array (Some (List.concat_map (fun (m,sc) -> if ws then [Resp.Bulk (Some m); Resp.Bulk (Some (Printf.sprintf "%g" sc))] else [Resp.Bulk (Some m)]) diff))))
 | "ZINTER"::_, _::nk::rest ->
   (match int_of_string_opt nk with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some n when n <= 0 -> Resp.Error "ERR at least 1 input key is needed for 'zinter' command"
    | Some n ->
      let keys = List.filteri (fun i _ -> i < n) rest in
      let opts = List.filteri (fun i _ -> i >= n) rest in
      let rec parse_opts ws agg withscores = function
        | [] -> Some (ws, agg, withscores)
        | o::t when String.uppercase_ascii o = "WITHSCORES" -> parse_opts ws agg true t
        | o::t when String.uppercase_ascii o = "WEIGHTS" ->
          let wargs = List.filteri (fun i _ -> i < n) t in
          let rest' = List.filteri (fun i _ -> i >= n) t in
          if List.length wargs < n then None
          else (match List.fold_right (fun w acc -> match acc, float_of_string_opt w with Some l, Some f -> Some (f::l) | _ -> None) wargs (Some []) with
                | Some wf -> parse_opts (Some wf) agg withscores rest'
                | None -> None)
        | o::a::t when String.uppercase_ascii o = "AGGREGATE" ->
          (match String.uppercase_ascii a with
           | ("SUM"|"MIN"|"MAX") as m -> parse_opts ws m withscores t
           | _ -> None)
        | _ -> None in
      (match parse_opts None "SUM" false opts with
       | None -> Resp.Error "ERR syntax error"
       | Some _ when List.length keys < n -> Resp.Error "ERR syntax error"
       | Some (weights, agg, ws) ->
         List.iter (fun k -> ignore (expired k)) keys;
         if List.exists (fun k -> exists k && not (Hashtbl.mem zsets k)) keys then Resp.Error wrong
         else
           let weights = match weights with Some w -> w | None -> List.init n (fun _ -> 1.) in
           let tables = List.map (fun k -> Hashtbl.find_opt zsets k) keys in
           if List.exists (fun t -> t = None) tables then Resp.Array (Some [])
           else
             let combine cur sc = match agg with "MIN" -> min cur sc | "MAX" -> max cur sc | _ -> cur +. sc in
             let first_h = match tables with Some h::_ -> h | _ -> Hashtbl.create 1 in
             let first_w = match weights with w::_ -> w | [] -> 1. in
             let rest_pairs = match tables, weights with _::tt, _::tw -> List.combine tt tw | _ -> [] in
             let inter = Hashtbl.fold (fun m sc acc ->
               let rec go cur = function
                 | [] -> Some cur
                 | (Some h, w)::t -> (match Hashtbl.find_opt h m with Some s -> go (combine cur (s *. w)) t | None -> None)
                 | (None, _)::_ -> None in
               match go (sc *. first_w) rest_pairs with Some total -> (m, total)::acc | None -> acc) first_h [] in
             let sorted = List.sort (fun (x,a) (y,b) -> if a <> b then compare a b else compare x y) inter in
             Resp.Array (Some (List.concat_map (fun (m,sc) -> if ws then [Resp.Bulk (Some m); Resp.Bulk (Some (Printf.sprintf "%g" sc))] else [Resp.Bulk (Some m)]) sorted))))
 | "ZINTERCARD"::_, _::nk::rest -> (match int_of_string_opt nk with Some n when n>0 -> let keys=List.filteri (fun i _->i<n) rest in let limit=match List.filteri (fun i _->i>=n) rest with ["LIMIT";l]->int_of_string l|_->max_int in let sets=List.map (fun k->match Hashtbl.find_opt zsets k with Some h->Hashtbl.fold (fun m _ acc->m::acc) h []|None->[]) keys in let inter=match sets with []->[]|first::others->List.filter (fun m->List.for_all (List.mem m) others) first in Resp.Int (Int64.of_int (min limit (List.length inter)))|_->Resp.Error "ERR syntax error")
 | "ZUNION"::_, _::nk::rest -> (match int_of_string_opt nk with Some n when n>0 -> let keys=List.filteri (fun i _->i<n) rest in let withscores=List.mem "WITHSCORES" rest in let acc=Hashtbl.create 16 in List.iter (fun k->match Hashtbl.find_opt zsets k with Some h->Hashtbl.iter (fun m sc->Hashtbl.replace acc m (sc+.(match Hashtbl.find_opt acc m with Some x->x|None->0.))) h|None->()) keys; let sorted=List.sort (fun (x,a)(y,b)->if a<>b then compare a b else compare x y) (Hashtbl.fold (fun m sc a->(m,sc)::a) acc []) in Resp.Array (Some (List.concat_map (fun (m,sc)->if withscores then [Resp.Bulk (Some m);Resp.Bulk (Some (Printf.sprintf "%g" sc))] else [Resp.Bulk (Some m)]) sorted))|_->Resp.Error "ERR syntax error")
 | "ZUNIONSTORE"::_, _::dst::nk::rest ->
   (match int_of_string_opt nk with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some n when n <= 0 -> Resp.Error "ERR at least 1 input key is needed for 'zunionstore' command"
    | Some n ->
      let keys = List.filteri (fun i _ -> i < n) rest in
      let opts = List.filteri (fun i _ -> i >= n) rest in
      let rec parse_opts ws agg = function
        | [] -> Some (ws, agg)
        | o::t when String.uppercase_ascii o = "WEIGHTS" ->
          let wargs = List.filteri (fun i _ -> i < n) t in
          let rest' = List.filteri (fun i _ -> i >= n) t in
          if List.length wargs < n then None
          else (match List.fold_right (fun w acc -> match acc, float_of_string_opt w with Some l, Some f -> Some (f::l) | _ -> None) wargs (Some []) with
                | Some wf -> parse_opts (Some wf) agg rest'
                | None -> None)
        | o::a::t when String.uppercase_ascii o = "AGGREGATE" ->
          (match String.uppercase_ascii a with
           | ("SUM"|"MIN"|"MAX") as m -> parse_opts ws m t
           | _ -> None)
        | _ -> None in
      (match parse_opts None "SUM" opts with
       | None -> Resp.Error "ERR syntax error"
       | Some _ when List.length keys < n -> Resp.Error "ERR syntax error"
       | Some (weights, agg) ->
         List.iter (fun k -> ignore (expired k)) keys;
         if List.exists (fun k -> exists k && not (Hashtbl.mem zsets k)) keys then Resp.Error wrong
         else
           let weights = match weights with Some w -> w | None -> List.init n (fun _ -> 1.) in
           let combine cur sc = match agg with "MIN" -> min cur sc | "MAX" -> max cur sc | _ -> cur +. sc in
           let acc = Hashtbl.create 16 in
           List.iter2 (fun k w ->
             match Hashtbl.find_opt zsets k with
             | None -> ()
             | Some h -> Hashtbl.iter (fun m sc ->
                 let v = sc *. w in
                 match Hashtbl.find_opt acc m with
                 | Some cur -> Hashtbl.replace acc m (combine cur v)
                 | None -> Hashtbl.replace acc m v) h) keys weights;
           remove_all dst;
           if Hashtbl.length acc = 0 then Resp.Int 0L
           else (Hashtbl.replace zsets dst acc; Resp.Int (Int64.of_int (Hashtbl.length acc)))))
 | "ZINTERSTORE"::_, _::dst::nk::rest -> (match int_of_string_opt nk with Some n when n>0 -> let keys=List.filteri (fun i _->i<n) rest in let acc=Hashtbl.create 16 in (match keys with []->()|first::others->(match Hashtbl.find_opt zsets first with Some h->Hashtbl.iter (fun m sc->if List.for_all (fun k->match Hashtbl.find_opt zsets k with Some hh->Hashtbl.mem hh m|None->false) others then Hashtbl.replace acc m (List.fold_left (fun a k->a+.(match Hashtbl.find_opt zsets k with Some hh->(match Hashtbl.find_opt hh m with Some x->x|None->0.)|None->0.)) sc others)) h|None->())); if Hashtbl.length acc=0 then (Hashtbl.remove zsets dst;Resp.Int 0L) else (Hashtbl.replace zsets dst acc;Resp.Int (Int64.of_int (Hashtbl.length acc)))|_->Resp.Error "ERR syntax error")
 | "ZDIFFSTORE"::_, _::dst::nk::rest ->
   (match int_of_string_opt nk with
    | None -> Resp.Error "ERR value is not an integer or out of range"
    | Some n when n <= 0 -> Resp.Error "ERR at least 1 input key is needed for 'zdiffstore' command"
    | Some n ->
      let keys = List.filteri (fun i _ -> i < n) rest in
      let opts = List.filteri (fun i _ -> i >= n) rest in
      if List.length keys < n || opts <> [] then Resp.Error "ERR syntax error"
      else begin
        List.iter (fun k -> ignore (expired k)) keys;
        if List.exists (fun k -> exists k && not (Hashtbl.mem zsets k)) keys then Resp.Error wrong
        else
          let acc = Hashtbl.create 16 in
          (match keys with
           | [] -> ()
           | first::others ->
             (match Hashtbl.find_opt zsets first with
              | None -> ()
              | Some h ->
                Hashtbl.iter (fun m sc ->
                  if not (List.exists (fun k -> match Hashtbl.find_opt zsets k with Some hh -> Hashtbl.mem hh m | None -> false) others)
                  then Hashtbl.replace acc m sc) h));
          remove_all dst;
          if Hashtbl.length acc = 0 then Resp.Int 0L
          else (Hashtbl.replace zsets dst acc; Resp.Int (Int64.of_int (Hashtbl.length acc)))
      end)
 | "LCS"::_, _::k1::k2::rest ->
   ignore (expired k2);
   let nonstring k = Hashtbl.mem hashes k || Hashtbl.mem lists k || Hashtbl.mem sets k || Hashtbl.mem zsets k || Hashtbl.mem streams k in
   if nonstring k1 || nonstring k2 then Resp.Error wrong
   else
   let a = Option.value (Hashtbl.find_opt tbl k1) ~default:"" in
   let b = Option.value (Hashtbl.find_opt tbl k2) ~default:"" in
   (* options: [LEN] | [IDX [WITHMATCHLEN] [MINMATCHLEN n]] *)
   let rec parse len idx withlen minlen = function
     | [] -> Ok (len, idx, withlen, minlen)
     | o::r ->
       (match String.uppercase_ascii o with
        | "LEN" -> if len then Error "ERR syntax error" else parse true idx withlen minlen r
        | "IDX" -> if idx then Error "ERR syntax error" else parse len true withlen minlen r
        | "WITHMATCHLEN" -> if withlen then Error "ERR syntax error" else parse len idx true minlen r
        | "MINMATCHLEN" ->
          (match r with
           | v::r' -> (match int_of_string_opt v with
               | Some n when n >= 0 && minlen = None -> parse len idx withlen (Some n) r'
               | Some _ -> Error "ERR syntax error"
               | None -> Error "ERR value is not an integer or out of range")
           | [] -> Error "ERR syntax error")
        | _ -> Error "ERR syntax error") in
   (match parse false false false None rest with
    | Error e -> Resp.Error e
    | Ok (len, idx, withlen, minlen) ->
      if len && idx then Resp.Error "ERR syntax error"
      else if (withlen || minlen <> None) && not idx then Resp.Error "ERR syntax error"
      else
      let n = String.length a and m = String.length b in
      let dp = Array.make_matrix (n+1) (m+1) 0 in
      for i = 1 to n do for j = 1 to m do
        dp.(i).(j) <- if a.[i-1] = b.[j-1] then dp.(i-1).(j-1)+1 else max dp.(i-1).(j) dp.(i).(j-1)
      done done;
      if len then Resp.Int (Int64.of_int dp.(n).(m))
      else if idx then begin
        let pos = ref [] in
        let rec bt i j =
          if i > 0 && j > 0 then
            if a.[i-1] = b.[j-1] then (pos := (i-1, j-1) :: !pos; bt (i-1) (j-1))
            else if dp.(i-1).(j) >= dp.(i).(j-1) then bt (i-1) j
            else bt i (j-1) in
        bt n m;
        (* coalesce consecutive positions into ranges *)
        let ranges = List.fold_left (fun acc (x, y) ->
          match acc with
          | (x1, x2, y1, y2)::tl when x = x2+1 && y = y2+1 -> (x1, x, y1, y)::tl
          | _ -> (x, x, y, y)::acc) [] !pos |> List.rev in
        let minlen = Option.value minlen ~default:0 in
        let matches = ranges
          |> List.filter (fun (x1, x2, _, _) -> x2 - x1 + 1 >= minlen)
          |> List.map (fun (x1, x2, y1, y2) ->
               let range = [Resp.Array (Some [Resp.Int (Int64.of_int x1); Resp.Int (Int64.of_int x2)]);
                            Resp.Array (Some [Resp.Int (Int64.of_int y1); Resp.Int (Int64.of_int y2)])] in
               Resp.Array (Some (if withlen then range @ [Resp.Int (Int64.of_int (x2 - x1 + 1))] else range))) in
        Resp.Array (Some [Resp.Bulk (Some "matches"); Resp.Array (Some matches);
                          Resp.Bulk (Some "len"); Resp.Int (Int64.of_int dp.(n).(m))])
      end else begin
        let buf = Buffer.create 16 in
        let rec bt i j =
          if i > 0 && j > 0 then
            if a.[i-1] = b.[j-1] then (bt (i-1) (j-1); Buffer.add_char buf a.[i-1])
            else if dp.(i-1).(j) >= dp.(i).(j-1) then bt (i-1) j
            else bt i (j-1) in
        bt n m; Resp.Bulk (Some (Buffer.contents buf))
      end)
 | "LCS"::_, _ -> Resp.Error "ERR wrong number of arguments for 'lcs' command"
 | (("SORT"|"SORT_RO") as cmd)::_, _::k::rest ->
   (* SORT key [BY pattern] [LIMIT offset count] [GET pattern ...]
             [ASC|DESC] [ALPHA] [STORE destination]
      SORT_RO is the read-only variant: same options minus STORE,
      which it rejects with Redis's exact error.
      Source: list/set/zset; missing key -> empty; other type -> WRONGTYPE.
      BY nosort keeps source order; BY pattern looks up pattern with '*'
      replaced by the element (string key, or hash field via "key->field").
      Default numeric sort on element (or BY value; missing BY value = 0,
      non-numeric -> error); ALPHA sorts lexically (missing = "").
      GET # is the element itself; other GET patterns look up like BY and
      yield nil when missing. LIMIT applies after sorting, before GET.
      STORE writes the (GET-expanded) result as a list, nil -> "",
      deleting the destination when the result is empty. *)
   let subst pat elem = String.concat elem (String.split_on_char '*' pat) in
   let find_arrow s =
     let n = String.length s in
     let rec go i = if i + 2 > n then None
       else if s.[i] = '-' && s.[i+1] = '>' then Some i else go (i+1) in
     go 0 in
   let lookup pat elem =
     match find_arrow pat with
     | Some i ->
       let key = subst (String.sub pat 0 i) elem in
       let field = subst (String.sub pat (i+2) (String.length pat - i - 2)) elem in
       (match Hashtbl.find_opt hashes key with
        | Some h -> Hashtbl.find_opt h field | None -> None)
     | None -> Hashtbl.find_opt tbl (subst pat elem) in
   let rec parse by limit gets desc alpha store = function
     | [] -> Ok (by, limit, List.rev gets, desc, alpha, store)
     | x::pat::r when String.uppercase_ascii x = "BY" ->
       if by <> None then Error "ERR syntax error"
       else parse (Some pat) limit gets desc alpha store r
     | x::off::cnt::r when String.uppercase_ascii x = "LIMIT" ->
       if limit <> None then Error "ERR syntax error"
       else (match int_of_string_opt off, int_of_string_opt cnt with
         | Some o, Some c -> parse by (Some (o, c)) gets desc alpha store r
         | _ -> Error "ERR value is not an integer or out of range")
     | x::pat::r when String.uppercase_ascii x = "GET" ->
       parse by limit (pat::gets) desc alpha store r
     | x::r when String.uppercase_ascii x = "ASC" ->
       parse by limit gets false alpha store r
     | x::r when String.uppercase_ascii x = "DESC" ->
       parse by limit gets true alpha store r
     | x::r when String.uppercase_ascii x = "ALPHA" ->
       parse by limit gets desc true store r
     | x::dst::r when String.uppercase_ascii x = "STORE" ->
       if cmd = "SORT_RO" then
         Error "ERR SORT_RO does not support the STORE option"
       else if store <> None then Error "ERR syntax error"
       else parse by limit gets desc alpha (Some dst) r
     | _ -> Error "ERR syntax error" in
   (match parse None None [] false false None rest with
    | Error e -> Resp.Error e
    | Ok (by, limit, gets, desc, alpha, store) ->
      let source =
        match Hashtbl.find_opt lists k with
        | Some l -> Some !l
        | None -> (match Hashtbl.find_opt sets k with
          | Some h -> Some (Hashtbl.fold (fun x _ a -> x::a) h [])
          | None -> (match Hashtbl.find_opt zsets k with
            | Some h -> Some (Hashtbl.fold (fun x _ a -> x::a) h [])
            | None -> if exists k then None else Some [])) in
      (match source with
       | None -> Resp.Error wrong
       | Some items ->
         let nosort = match by with
           | Some pat -> String.lowercase_ascii pat = "nosort" | None -> false in
         let keyval elem = match by with
           | None -> Some elem | Some pat -> lookup pat elem in
         let sorted =
           if nosort then Ok items
           else if alpha then
             Ok (List.stable_sort
                   (fun a b -> compare (Option.value (keyval a) ~default:"")
                                       (Option.value (keyval b) ~default:"")) items)
           else
             let num elem = match keyval elem with
               | None -> Some 0. | Some s -> float_of_string_opt s in
             if List.exists (fun e -> num e = None) items then
               Error "ERR One or more scores can't be converted into double"
             else
               Ok (List.stable_sort
                     (fun a b -> compare (Option.get (num a)) (Option.get (num b))) items) in
         (match sorted with
          | Error e -> Resp.Error e
          | Ok sorted ->
            let sorted = if desc then List.rev sorted else sorted in
            let sorted = match limit with
              | None -> sorted
              | Some (off, cnt) ->
                let off = max 0 off in
                List.filteri (fun i _ -> i >= off && (cnt < 0 || i < off + cnt)) sorted in
            let values = List.concat_map (fun elem ->
              if gets = [] then [Some elem]
              else List.map (fun pat -> if pat = "#" then Some elem else lookup pat elem) gets)
              sorted in
            (match store with
             | Some dst ->
               remove_all dst;
               if values <> [] then
                 Hashtbl.replace lists dst
                   (ref (List.map (Option.value ~default:"") values));
               Resp.Int (Int64.of_int (List.length values))
             | None -> Resp.Array (Some (List.map (fun v -> Resp.Bulk v) values))))))
 | (("SORT"|"SORT_RO") as cmd)::_, _ ->
   Resp.Error (Printf.sprintf
     "ERR wrong number of arguments for '%s' command"
     (String.lowercase_ascii cmd))
 | "HRANDFIELD"::_, _::k::rest ->
   (* HRANDFIELD key [count [WITHVALUES]]: no count -> one random field
      (nil if missing); count>=0 -> up to count distinct fields;
      count<0 -> |count| fields with duplicates allowed. *)
   (match rest with
    | [] ->
      (match Hashtbl.find_opt hashes k with
       | Some h -> let fs=Hashtbl.fold (fun f _ a->f::a) h [] in
         (match fs with []->Resp.Bulk None
          |_->Resp.Bulk (Some (List.nth fs (Random.int (List.length fs)))))
       | None -> if exists k then Resp.Error wrong else Resp.Bulk None)
    | [cs] | [cs; _] ->
      let withvalues = match rest with
        | [_; w] -> String.uppercase_ascii w = "WITHVALUES" | _ -> false in
      if List.length rest = 2 && not withvalues then Resp.Error "ERR syntax error"
      else (match int_of_string_opt cs with
       | None -> Resp.Error "ERR value is not an integer or out of range"
       | Some cnt ->
         (match Hashtbl.find_opt hashes k with
          | None -> if exists k then Resp.Error wrong else Resp.Array (Some [])
          | Some h ->
            let fs=Hashtbl.fold (fun f v a->(f,v)::a) h [] in
            let n=List.length fs in
            let picked =
              if cnt>=0 then
                let shuffled=List.map (fun v->(Random.bits (),v)) fs
                  |> List.sort compare |> List.map snd in
                let rec take i=function []->[]|x::r->if i<=0 then [] else x::take (i-1) r in
                take (min cnt n) shuffled
              else if n=0 then []
              else List.init (-cnt) (fun _->List.nth fs (Random.int n)) in
            Resp.Array (Some (List.concat_map (fun (f,v)->
              if withvalues then [Resp.Bulk (Some f); Resp.Bulk (Some v)]
              else [Resp.Bulk (Some f)]) picked))))
    | _ -> Resp.Error "ERR syntax error")
 | "HGETDEL"::_, _::k::"FIELDS"::_::rest -> (match Hashtbl.find_opt hashes k with Some h -> Resp.Array (Some (List.map (fun f -> let v=Hashtbl.find_opt h f in Hashtbl.remove h f; match v with Some x->Resp.Bulk (Some x)|None->Resp.Bulk None) rest)) | None -> Resp.Array (Some (List.map (fun _->Resp.Bulk None) rest)))
 | "HGETEX"::_, _::k::rest -> let fields=(let rec go=function "FIELDS"::_::fs->fs|_::tl->go tl|[]->[] in go rest) in (match Hashtbl.find_opt hashes k with Some h -> Resp.Array (Some (List.map (fun f -> match Hashtbl.find_opt h f with Some x->Resp.Bulk (Some x)|None->Resp.Bulk None) fields)) | None -> if Hashtbl.mem tbl k || Hashtbl.mem lists k || Hashtbl.mem sets k || Hashtbl.mem zsets k then Resp.Error "WRONGTYPE Operation against a key holding the wrong kind of value" else Resp.Array (Some (List.map (fun _->Resp.Bulk None) fields)))
 | "HSETEX"::_, _::k::rest ->
   if Hashtbl.mem tbl k || Hashtbl.mem lists k || Hashtbl.mem sets k || Hashtbl.mem zsets k || Hashtbl.mem hlls k || Hashtbl.mem streams k then Resp.Error wrong
   else
     let rec parse cond expire = function
       | x::r when String.uppercase_ascii x = "FNX" -> if cond <> None then `Syntax else parse (Some `Fnx) expire r
       | x::r when String.uppercase_ascii x = "FXX" -> if cond <> None then `Syntax else parse (Some `Fxx) expire r
       | x::r when String.uppercase_ascii x = "KEEPTTL" -> if expire <> None then `Syntax else parse cond (Some `Keep) r
       | x::v::r when String.uppercase_ascii x = "EX" -> if expire <> None then `Syntax else (match float_of_string_opt v with Some sec when sec > 0. -> parse cond (Some (`At (Unix.gettimeofday() +. sec))) r | _ -> `BadExpire)
       | x::v::r when String.uppercase_ascii x = "PX" -> if expire <> None then `Syntax else (match float_of_string_opt v with Some ms when ms > 0. -> parse cond (Some (`At (Unix.gettimeofday() +. ms /. 1000.))) r | _ -> `BadExpire)
       | x::v::r when String.uppercase_ascii x = "EXAT" -> if expire <> None then `Syntax else (match float_of_string_opt v with Some ts -> parse cond (Some (`At ts)) r | None -> `BadExpire)
       | x::v::r when String.uppercase_ascii x = "PXAT" -> if expire <> None then `Syntax else (match float_of_string_opt v with Some ts -> parse cond (Some (`At (ts /. 1000.))) r | None -> `BadExpire)
       | x::n::r when String.uppercase_ascii x = "FIELDS" ->
         (match int_of_string_opt n with
          | Some cnt when cnt > 0 ->
            let rec pairs acc = function f::v::t -> pairs ((f,v)::acc) t | [] -> Some (List.rev acc) | [_] -> None in
            (match pairs [] r with Some ps when List.length ps = cnt -> `Ok (cond, expire, ps) | _ -> `Syntax)
          | _ -> `Syntax)
       | _ -> `Syntax
     in (match parse None None rest with
         | `Syntax -> Resp.Error "ERR syntax error"
         | `BadExpire -> Resp.Error "ERR invalid expire time in 'hsetex' command"
         | `Ok (cond, expire, pairs) ->
           let existing = Hashtbl.find_opt hashes k in
           let mem f = match existing with Some h -> Hashtbl.mem h f | None -> false in
           if (cond = Some `Fnx && List.exists (fun (f,_) -> mem f) pairs)
              || (cond = Some `Fxx && List.exists (fun (f,_) -> not (mem f)) pairs)
           then Resp.Int 0L
           else
             let h = match existing with Some h -> h | None -> let h = Hashtbl.create 16 in Hashtbl.replace hashes k h; h in
             List.iter (fun (f,v) -> Hashtbl.replace h f v;
               match expire with
               | Some (`At t) -> Hashtbl.replace hexpiry (k,f) t
               | Some `Keep -> ()
               | None -> Hashtbl.remove hexpiry (k,f)) pairs;
             purge_hexpiry k;
             Resp.Int 1L)
 | (("HEXPIRE"|"HPEXPIRE"|"HEXPIREAT"|"HPEXPIREAT") as cmd)::_, _::k::tstr::rest ->
   (* HEXPIRE/HPEXPIRE/HEXPIREAT/HPEXPIREAT key time [NX|XX|GT|LT] FIELDS n f...
      Per field: 1 expiry set, 2 field deleted (deadline in past),
      0 condition not met, -2 field/key missing. No-expiry counts as
      infinite for GT (fails) / LT (passes). *)
   if Hashtbl.mem tbl k || Hashtbl.mem lists k || Hashtbl.mem sets k || Hashtbl.mem zsets k || Hashtbl.mem hlls k || Hashtbl.mem streams k then Resp.Error wrong
   else (match float_of_string_opt tstr with
     | None -> Resp.Error "ERR value is not an integer or out of range"
     | Some t ->
       let now = Unix.gettimeofday () in
       let deadline = match cmd with "HEXPIRE" -> now +. t | "HPEXPIRE" -> now +. t /. 1000. | "HEXPIREAT" -> t | _ -> t /. 1000. in
       let cond, rest = match rest with x::r when List.mem (String.uppercase_ascii x) ["NX";"XX";"GT";"LT"] -> (Some (String.uppercase_ascii x), r) | _ -> (None, rest) in
       (match rest with
        | x::n::fields when String.uppercase_ascii x = "FIELDS" ->
          (match int_of_string_opt n with
           | Some cnt when cnt > 0 && List.length fields = cnt ->
             let h = Hashtbl.find_opt hashes k in
             let res = List.map (fun f ->
               match h with
               | Some h when Hashtbl.mem h f ->
                 let cur = Hashtbl.find_opt hexpiry (k,f) in
                 let ok = match cond with
                   | None -> true
                   | Some "NX" -> cur = None
                   | Some "XX" -> cur <> None
                   | Some "GT" -> (match cur with Some c -> deadline > c | None -> false)
                   | _ -> (match cur with Some c -> deadline < c | None -> true) in
                 if not ok then Resp.Int 0L
                 else if deadline <= now then (Hashtbl.remove h f; Hashtbl.remove hexpiry (k,f); Resp.Int 2L)
                 else (Hashtbl.replace hexpiry (k,f) deadline; Resp.Int 1L)
               | _ -> Resp.Int (-2L)) fields in
             (match h with Some h when Hashtbl.length h = 0 -> Hashtbl.remove hashes k; clear_hexpiry k | _ -> ());
             Resp.Array (Some res)
           | _ -> Resp.Error "ERR syntax error")
        | _ -> Resp.Error "ERR syntax error"))
 | (("HTTL"|"HPTTL"|"HEXPIRETIME"|"HPEXPIRETIME") as cmd)::_, _::k::rest ->
   (* HTTL/HPTTL/HEXPIRETIME/HPEXPIRETIME key FIELDS n f...
      Per field: -2 field/key missing, -1 no expiry, else remaining
      seconds/ms (HTTL/HPTTL) or absolute epoch seconds/ms. *)
   if Hashtbl.mem tbl k || Hashtbl.mem lists k || Hashtbl.mem sets k || Hashtbl.mem zsets k || Hashtbl.mem hlls k || Hashtbl.mem streams k then Resp.Error wrong
   else (match rest with
     | x::n::fields when String.uppercase_ascii x = "FIELDS" ->
       (match int_of_string_opt n with
        | Some cnt when cnt > 0 && List.length fields = cnt ->
          let now = Unix.gettimeofday () in
          let h = Hashtbl.find_opt hashes k in
          Resp.Array (Some (List.map (fun f ->
            match h with
            | Some h when Hashtbl.mem h f ->
              (match Hashtbl.find_opt hexpiry (k,f) with
               | None -> Resp.Int (-1L)
               | Some t -> Resp.Int (Int64.of_float (match cmd with
                   | "HTTL" -> floor (t -. now)
                   | "HPTTL" -> floor ((t -. now) *. 1000.)
                   | "HEXPIRETIME" -> floor t
                   | _ -> floor (t *. 1000.))))
            | _ -> Resp.Int (-2L)) fields))
        | _ -> Resp.Error "ERR syntax error")
     | _ -> Resp.Error "ERR syntax error")
 | "HPERSIST"::_, _::k::rest ->
   (* HPERSIST key FIELDS n f...
      Per field: 1 expiry removed, -1 field exists without expiry,
      -2 field/key missing. *)
   if Hashtbl.mem tbl k || Hashtbl.mem lists k || Hashtbl.mem sets k || Hashtbl.mem zsets k || Hashtbl.mem hlls k || Hashtbl.mem streams k then Resp.Error wrong
   else (match rest with
     | x::n::fields when String.uppercase_ascii x = "FIELDS" ->
       (match int_of_string_opt n with
        | Some cnt when cnt > 0 && List.length fields = cnt ->
          let h = Hashtbl.find_opt hashes k in
          Resp.Array (Some (List.map (fun f ->
            match h with
            | Some h when Hashtbl.mem h f ->
              if Hashtbl.mem hexpiry (k,f)
              then (Hashtbl.remove hexpiry (k,f); Resp.Int 1L)
              else Resp.Int (-1L)
            | _ -> Resp.Int (-2L)) fields))
        | _ -> Resp.Error "ERR syntax error")
     | _ -> Resp.Error "ERR syntax error")
 | cmd::_, _ -> Resp.Error ("ERR unknown command '"^String.lowercase_ascii cmd^"'")
 | [], _ -> Resp.Error "ERR empty command"
let () = script_exec_hook := exec_main
let exec args =
  let skip_at_start = !global_reply_skip_next in
  if skip_at_start then global_reply_skip_next := false;
  let suppress_at_start = !global_reply_off || skip_at_start in
  (match List.map String.uppercase_ascii args with
   | "CLIENT" :: ("PAUSE" | "UNPAUSE" | "UNBLOCK") :: _ -> ()
   | _ -> ignore (wait_if_paused ~self_id:None ~queued:[] args));
  switch_db !global_db;
  let r = match pubsub_exec default_pubsub_client args with
    | Some r -> r | None -> exec_main args in
  (match r with
   | Resp.Error _ -> ()
   | _ -> if not !global_no_touch
             || (match List.map String.uppercase_ascii args with "TOUCH"::_ -> true | _ -> false)
          then touch_command_keys args;
          if is_write_command args
          then !tracking_notify_hook None (command_keys args));
  (* CLIENT REPLY: the command still executed above; only its reply
     may be suppressed.  REPLY ON itself answers OK unless a SKIP was
     pending for it; REPLY OFF never answers. *)
  match client_reply_mode args with
  | Some "ON" when not skip_at_start -> r
  | Some "OFF" -> Resp.NoReply
  | _ when suppress_at_start -> Resp.NoReply
  | _ -> r
type conn={mutable in_multi:bool;mutable queue:string list list;mutable watched:((string*string option) list);pc:pubsub_client;mutable cname:string option;created:float;mutable last:float;mutable addr:string;mutable killed:bool;
  mutable tracking:bool;mutable track_redirect:int option;
  mutable track_prefixes:string list;mutable track_bcast:bool;
  mutable track_optin:bool;mutable track_optout:bool;
  mutable track_noloop:bool;mutable track_keys:string list;
  mutable caching_next:bool option;mutable in_exec:bool;
  mutable no_evict:bool;mutable no_touch:bool;mutable lib_name:string;mutable lib_ver:string;mutable reply_off:bool;mutable reply_skip_next:bool;mutable script_debug:string;mutable db:int;mutable resp:int;mutable user:string;mutable last_cmd:string;mutable last_argv_mem:int;mutable laddr:string;mutable fd:int}
let conns : (int, conn) Hashtbl.t = Hashtbl.create 16
let make_conn ()=let now=Unix.gettimeofday () in let c={in_multi=false;queue=[];watched=[];pc=make_pubsub_client ();cname=None;created=now;last=now;addr="127.0.0.1:0";killed=false;tracking=false;track_redirect=None;track_prefixes=[];track_bcast=false;track_optin=false;track_optout=false;track_noloop=false;track_keys=[];caching_next=None;in_exec=false;no_evict=false;no_touch=false;lib_name="";lib_ver="";reply_off=false;reply_skip_next=false;script_debug="NO";db=0;resp=2;user="default";last_cmd="";last_argv_mem=0;laddr="127.0.0.1:0";fd=(-1)} in Hashtbl.replace conns c.pc.pc_id c; c
let set_conn_addr c addr = c.addr <- addr
let set_conn_local c laddr fd = c.laddr <- laddr; c.fd <- fd
(* Attach a real socket: addr from getpeername, laddr from getsockname,
   fd the OS descriptor number (on Unix, file_descr is an int).
   In-process connections never attached keep laddr=127.0.0.1:0 fd=-1,
   like the global pseudo-connection: no socket, no fake numbers. *)
let sockaddr_string = function
  | Unix.ADDR_INET (ip, port) ->
      Unix.string_of_inet_addr ip ^ ":" ^ string_of_int port
  | Unix.ADDR_UNIX path -> path
let set_conn_socket c fd =
  (try c.addr <- sockaddr_string (Unix.getpeername fd) with _ -> ());
  (try c.laddr <- sockaddr_string (Unix.getsockname fd) with _ -> ());
  c.fd <- (Obj.magic fd : int)
let conn_flags c = "N" ^ (if Hashtbl.mem blocked_ids c.pc.pc_id then "b" else "")
                   ^ (if c.tracking then "t" else "")
                   ^ (if c.no_evict then "e" else "")
                   ^ (if c.no_touch then "T" else "")
let conn_killed c = c.killed
let client_list args =
  (* CLIENT LIST [TYPE normal|master|replica|pubsub] [ID id [id ...]] *)
  let rec parse ty ids = function
    | [] -> Ok (ty, ids)
    | x :: v :: rest when String.uppercase_ascii x = "TYPE" ->
      (match String.lowercase_ascii v with
       | ("normal" | "master" | "replica" | "pubsub") as t -> parse (Some t) ids rest
       | _ -> Error "ERR syntax error")
    | x :: rest when String.uppercase_ascii x = "ID" ->
      let rec take_ids acc = function
        | [] -> Ok (List.rev acc, [])
        | (y :: _) as l when String.uppercase_ascii y = "TYPE" -> Ok (List.rev acc, l)
        | y :: r -> (match int_of_string_opt y with
                     | Some i -> take_ids (i :: acc) r
                     | None -> Error "ERR syntax error") in
      (match take_ids [] rest with
       | Ok (new_ids, rest') -> parse ty (ids @ new_ids) rest'
       | Error e -> Error e)
    | _ -> Error "ERR syntax error" in
  match parse None [] args with
  | Error e -> Resp.Error e
  | Ok (ty, ids) ->
    let now = Unix.gettimeofday () in
    let cs = Hashtbl.fold (fun _ c acc -> c :: acc) conns []
             |> List.sort (fun a b -> compare a.pc.pc_id b.pc.pc_id)
             |> List.filter (fun c ->
                  (ids = [] || List.mem c.pc.pc_id ids)
                  && (match ty with
                      | None -> true
                      | Some "normal" -> c.pc.pc_subs = [] && c.pc.pc_psubs = []
                      | Some "pubsub" -> c.pc.pc_subs <> [] || c.pc.pc_psubs <> []
                      | Some _ -> false)) in
    Resp.Bulk (Some (String.concat "" (List.map (fun c ->
      client_info_string ~flags:(conn_flags c)
        ~id:c.pc.pc_id ~addr:c.addr ~laddr:c.laddr ~fd:c.fd ~name:c.cname
        ~age:(int_of_float (now -. c.created))
        ~idle:(int_of_float (now -. c.last))
        ~sub:(List.length c.pc.pc_subs) ~psub:(List.length c.pc.pc_psubs)
        ~multi:(if c.in_multi then List.length c.queue else -1) ~watch:(List.length c.watched) ~lib_name:c.lib_name ~lib_ver:c.lib_ver
        ~db:c.db ~resp:c.resp ~user:c.user ~redir:(match c.track_redirect with Some i -> i | None -> -1) ~cmd:c.last_cmd
        ~argv_mem:c.last_argv_mem ~multi_mem:(multi_mem_of c.queue) ~omem:(omem_of c.pc.pc_queue) ~oll:(List.length c.pc.pc_queue) ^ "\n") cs)))
let () = client_list_hook := client_list
let drain_conn c = let q=c.pc.pc_queue in c.pc.pc_queue<-[]; if c.reply_off then [] else q
let close_conn c =
  Hashtbl.remove blocked_ids c.pc.pc_id;
  Hashtbl.remove unblocked_ids c.pc.pc_id;
  c.killed<-true;
  c.pc.pc_subs<-[]; c.pc.pc_psubs<-[]; c.pc.pc_queue<-[];
  Hashtbl.remove pubsub_clients c.pc.pc_id;
  Hashtbl.remove conns c.pc.pc_id
let client_kill self_id args =
  (* CLIENT KILL <addr:port>  (old form: OK / ERR No such client)
     CLIENT KILL [ID id] [TYPE type] [USER user] [ADDR addr] [LADDR addr]
                 [SKIPME yes|no] [MAXAGE seconds]  (new form: count) *)
  let sorted_conns () =
    Hashtbl.fold (fun _ c acc -> c :: acc) conns []
    |> List.sort (fun a b -> compare a.pc.pc_id b.pc.pc_id) in
  match args with
  | [addr] when String.contains addr ':' ->
    (match List.find_opt (fun c -> c.addr = addr) (sorted_conns ()) with
     | Some c -> close_conn c; Resp.Simple "OK"
     | None -> Resp.Error "ERR No such client")
  | _ ->
    let ids = ref [] and ty = ref None and user = ref None in
    let addr = ref None and laddr = ref None in
    let skipme = ref true and maxage = ref None and filters = ref 0 in
    let rec parse = function
      | [] -> Ok ()
      | x :: v :: rest ->
        (match String.uppercase_ascii x with
         | "ID" -> (match int_of_string_opt v with
                    | Some i -> ids := i :: !ids; incr filters; parse rest
                    | None -> Error "ERR syntax error")
         | "TYPE" -> (match String.lowercase_ascii v with
                      | ("normal" | "master" | "replica" | "pubsub") as t ->
                        ty := Some t; incr filters; parse rest
                      | _ -> Error "ERR syntax error")
         | "USER" -> user := Some v; incr filters; parse rest
         | "ADDR" -> addr := Some v; incr filters; parse rest
         | "LADDR" -> laddr := Some v; incr filters; parse rest
         | "SKIPME" -> (match String.lowercase_ascii v with
                        | "yes" -> skipme := true; parse rest
                        | "no" -> skipme := false; parse rest
                        | _ -> Error "ERR syntax error")
         | "MAXAGE" -> (match int_of_string_opt v with
                        | Some i when i >= 0 ->
                          maxage := Some i; incr filters; parse rest
                        | _ -> Error "ERR syntax error")
         | _ -> Error "ERR syntax error")
      | _ -> Error "ERR syntax error" in
    (match parse args with
     | Error e -> Resp.Error e
     | Ok () when !filters = 0 -> Resp.Error "ERR syntax error"
     | Ok () ->
       let now = Unix.gettimeofday () in
       let is_pubsub c = c.pc.pc_subs <> [] || c.pc.pc_psubs <> [] in
       let victims = List.filter (fun c ->
         (!ids = [] || List.mem c.pc.pc_id !ids)
         && (match !ty with
             | None -> true
             | Some "normal" -> not (is_pubsub c)
             | Some "pubsub" -> is_pubsub c
             | Some _ -> false)
         && (match !user with None -> true | Some u -> c.user = u)
         && (match !addr with None -> true | Some a -> c.addr = a)
         && (match !laddr with None -> true | Some a -> a = c.laddr)
         && (match !maxage with
             | None -> true
             | Some m -> now -. c.created > float_of_int m)
         && not (!skipme && self_id = Some c.pc.pc_id))
         (sorted_conns ()) in
       List.iter close_conn victims;
       Resp.Int (Int64.of_int (List.length victims)))
let () = client_kill_hook := client_kill
let debug_closeclient self_id args =
  (* DEBUG CLOSECLIENT [id]: close the named client connection, or
     the current one when no id is given (Redis freeClientAsync: the
     OK reply is flushed first, then the server loop closes the
     socket because the conn is marked killed).  Unknown id is
     "ERR No such client"; a non-integer id is the usual integer
     error.  The embedded global path has no current client, so a
     bare CLOSECLIENT there has nothing to close. *)
  let close_by_id id =
    match Hashtbl.find_opt conns id with
    | Some c -> close_conn c; Resp.Simple "OK"
    | None -> Resp.Error "ERR No such client" in
  match args with
  | [] ->
    (match self_id with
     | Some id -> close_by_id id
     | None -> Resp.Error "ERR No such client")
  | [id_s] ->
    (match int_of_string_opt id_s with
     | Some id -> close_by_id id
     | None -> Resp.Error "ERR value is not an integer or out of range")
  | _ -> Resp.Error "ERR unknown subcommand or wrong number of arguments"
let () = debug_closeclient_hook := debug_closeclient


(* CLIENT TRACKING ON|OFF [REDIRECT id] [PREFIX prefix ...] [BCAST]
   [OPTIN|OPTOUT] [NOLOOP], plus CLIENT CACHING YES|NO.
   Default mode tracks keys this connection reads; a later write to a
   tracked key queues one invalidation (one-shot: the key leaves the
   tracked set) and the client must re-read to track it again.  BCAST
   invalidates on every write matching a PREFIX (no prefixes = all).
   OPTIN tracks only reads right after CLIENT CACHING YES, OPTOUT
   tracks reads except right after CLIENT CACHING NO.  NOLOOP
   suppresses invalidations for this connection's own writes.
   Delivery: with REDIRECT, a RESP2 pub/sub message on
   __redis__:invalidate queued to the target connection; otherwise a
   RESP3 push frame queued to this connection (server drains queues).
   A flush invalidates with a null key.  Lazy key expiry and hash-field
   expiry invalidate through the same hook.  Known limit: a write
   command that turns out to modify nothing (e.g. DEL of a missing
   key) still invalidates. *)
let tracking_notify writer keys =
  let has_prefix p k =
    String.length k >= String.length p
    && String.sub k 0 (String.length p) = p in
  Hashtbl.iter (fun _ c ->
    if c.tracking then begin
      let matched : Resp.value list =
        match keys with
        | None ->
          if c.track_bcast || c.track_keys <> [] then [Resp.Bulk None] else []
        | Some ks ->
          let ks = List.fold_right
              (fun k acc -> if List.mem k acc then acc else k :: acc) ks [] in
          List.filter_map (fun k ->
            let hit =
              if c.track_bcast then
                c.track_prefixes = []
                || List.exists (fun p -> has_prefix p k) c.track_prefixes
              else List.mem k c.track_keys in
            if hit then Some (Resp.Bulk (Some k)) else None) ks in
      if matched <> [] then begin
        (match keys with
         | Some ks when not c.track_bcast ->
           c.track_keys <- List.filter (fun k -> not (List.mem k ks)) c.track_keys
         | _ -> ());
        if not (c.track_noloop && writer = Some c.pc.pc_id) then begin
          let bulk x = Resp.Bulk (Some x) in
          match c.track_redirect with
          | Some rid ->
            (match Hashtbl.find_opt conns rid with
             | Some target ->
               target.pc.pc_queue <- target.pc.pc_queue @
                 [Resp.Array (Some [bulk "message";
                                     bulk "__redis__:invalidate";
                                     Resp.Array (Some matched)])]
             | None -> ())
          | None ->
            c.pc.pc_queue <- c.pc.pc_queue @
              [Resp.Push [bulk "invalidate"; Resp.Array (Some matched)]]
        end
      end
    end) conns
let () = tracking_notify_hook := tracking_notify
let client_tracking c args =
  match args with
  | [] -> Resp.Error "ERR syntax error"
  | mode :: opts ->
    (match String.uppercase_ascii mode, opts with
     | "OFF", [] ->
       c.tracking <- false; c.track_redirect <- None;
       c.track_prefixes <- []; c.track_bcast <- false;
       c.track_optin <- false; c.track_optout <- false;
       c.track_noloop <- false; c.track_keys <- [];
       c.caching_next <- None;
       Resp.Simple "OK"
     | "OFF", _ -> Resp.Error "ERR syntax error"
     | "ON", _ ->
       let redirect = ref None and prefixes = ref [] in
       let bcast = ref false and optin = ref false in
       let optout = ref false and noloop = ref false in
       let rec parse = function
         | [] -> Ok ()
         | x :: rest ->
           (match String.uppercase_ascii x, rest with
            | "REDIRECT", id :: r ->
              (match int_of_string_opt id with
               | Some i when i > 0 && Hashtbl.mem conns i ->
                 redirect := Some i; parse r
               | Some _ ->
                 Error "ERR The client ID you want to redirect to does not exist"
               | None -> Error "ERR value is not an integer or out of range")
            | "PREFIX", p :: r -> prefixes := p :: !prefixes; parse r
            | "BCAST", _ -> bcast := true; parse rest
            | "OPTIN", _ -> optin := true; parse rest
            | "OPTOUT", _ -> optout := true; parse rest
            | "NOLOOP", _ -> noloop := true; parse rest
            | _ -> Error "ERR syntax error") in
       (match parse opts with
        | Error e -> Resp.Error e
        | Ok () ->
          if !prefixes <> [] && not !bcast then
            Resp.Error "ERR PREFIX option requires BCAST mode to be enabled"
          else if !optin && !optout then
            Resp.Error "ERR OPTIN and OPTOUT options are mutually exclusive"
          else if (!optin || !optout) && !bcast then
            Resp.Error "ERR OPTIN/OPTOUT options are not compatible with BCAST"
          else begin
            c.tracking <- true; c.track_redirect <- !redirect;
            c.track_prefixes <- List.rev !prefixes;
            c.track_bcast <- !bcast; c.track_optin <- !optin;
            c.track_optout <- !optout; c.track_noloop <- !noloop;
            c.caching_next <- None;
            Resp.Simple "OK"
          end)
     | _ -> Resp.Error "ERR syntax error")
let client_caching c args =
  match args with
  | [v] ->
    if not c.tracking then
      Resp.Error
        "ERR CLIENT CACHING can be called only when the client is in \
         tracking mode with OPTIN or OPTOUT mode enabled"
    else (match String.uppercase_ascii v with
          | "YES" ->
            if c.track_optin then
              (c.caching_next <- Some true; Resp.Simple "OK")
            else Resp.Error
              "ERR CLIENT CACHING YES is only valid when tracking is \
               enabled in OPTIN mode."
          | "NO" ->
            if c.track_optout then
              (c.caching_next <- Some false; Resp.Simple "OK")
            else Resp.Error
              "ERR CLIENT CACHING NO is only valid when tracking is \
               enabled in OPTOUT mode."
          | _ -> Resp.Error "ERR syntax error")
  | _ -> Resp.Error
      "ERR wrong number of arguments for 'client|caching' command"
(* Record read keys for tracking before a non-write command runs;
   consumes a pending CLIENT CACHING decision. *)
let tracking_record_read c args =
  if c.tracking && not c.track_bcast && not (is_write_command args) then begin
    let should =
      if c.track_optin then c.caching_next = Some true
      else if c.track_optout then c.caching_next <> Some false
      else true in
    if should then
      (match command_keys args with
       | Some ks ->
         List.iter (fun k ->
           if not (List.mem k c.track_keys)
           then c.track_keys <- k :: c.track_keys) ks
       | None -> ())
  end;
  (match List.map String.uppercase_ascii args with
   | "CLIENT" :: _ -> ()
   | _ -> if not c.in_exec then c.caching_next <- None)

let command_held_conn c args =
  let held = command_held ~self_id:(Some c.pc.pc_id) ~queued:c.queue args in
  if held then Hashtbl.replace blocked_ids c.pc.pc_id ()
  else if not (Hashtbl.mem unblocked_ids c.pc.pc_id)
  then Hashtbl.remove blocked_ids c.pc.pc_id;
  held
let rec exec_conn_inner c args=
 if c.killed then Resp.Error "ERR client killed" else
 let unblocked = wait_if_paused ~self_id:(Some c.pc.pc_id) ~queued:c.queue args in
 if unblocked = Some `Error
 then Resp.Error "UNBLOCKED client unblocked via CLIENT UNBLOCK"
 else
 let now=Unix.gettimeofday () in
 let idle=int_of_float (now -. c.last) in
 c.last<-now;
 (match args with cmd::_ -> c.last_cmd <- String.lowercase_ascii cmd | [] -> ()); c.last_argv_mem <- argv_mem_of args;
 switch_db c.db;
 match List.map String.uppercase_ascii args with
 |"MULTI"::[] -> c.in_multi<-true;c.queue<-[];Resp.Simple "OK"
 |"MULTI"::_ -> Resp.Error "ERR wrong number of arguments for 'multi' command"
 |"DISCARD"::[] -> c.in_multi<-false;c.queue<-[];(if not c.in_exec then c.caching_next<-None);Resp.Simple "OK"
 |"DISCARD"::_ -> Resp.Error "ERR wrong number of arguments for 'discard' command"
 |"WATCH"::_::_ -> (if not c.in_exec then c.caching_next<-None);(match args with _::ks->c.watched<-List.map (fun k->(k,Hashtbl.find_opt tbl k)) ks|_->());Resp.Simple "OK"
 |"WATCH"::_ -> Resp.Error "ERR wrong number of arguments for 'watch' command"
 |"UNWATCH"::[] -> c.watched<-[];(if not c.in_exec then c.caching_next<-None);Resp.Simple "OK"
 |"UNWATCH"::_ -> Resp.Error "ERR wrong number of arguments for 'unwatch' command"
 |"EXEC"::[] -> let q=List.rev c.queue in c.in_multi<-false;c.queue<-[];let outer=not c.in_exec in if outer then c.in_exec<-true;let r=if List.exists (fun (k,v)->Hashtbl.find_opt tbl k<>v) c.watched then (c.watched<-[];Resp.Array None) else (c.watched<-[];Resp.Array (Some (List.map (exec_conn_inner c) q))) in if outer then (c.in_exec<-false;c.caching_next<-None);r
 |"EXEC"::_ -> Resp.Error "ERR wrong number of arguments for 'exec' command"
 |_ when c.in_multi -> c.queue<-args::c.queue;Resp.Simple "QUEUED"
 |cmd::_ when (c.pc.pc_subs<>[]||c.pc.pc_psubs<>[]) && not (List.mem cmd ["SUBSCRIBE";"PSUBSCRIBE";"UNSUBSCRIBE";"PUNSUBSCRIBE";"PING";"QUIT";"RESET";"CLIENT"]) -> Resp.Error "ERR subscribed mode: command not allowed"
 |"SELECT"::_ -> (if not c.in_exec then c.caching_next<-None);(match args with [_;n] -> (match int_of_string_opt n with Some i when i>=0 && i<16 -> c.db<-i; Resp.Simple "OK" | Some _ -> Resp.Error "ERR DB index is out of range" | None -> Resp.Error "ERR value is not an integer or out of range") | _ -> Resp.Error "ERR wrong number of arguments for 'select' command")
 |"AUTH"::_ -> (if not c.in_exec then c.caching_next<-None);(match args with [_;pw] -> if acl_auth_ok ~username:"default" ~password:pw ~client_info:(Printf.sprintf "id=%d addr=%s laddr=%s fd=%d name= age=%d idle=%d flags=N db=%d sub=0 psub=0 multi=-1 qbuf=0 qbuf-free=0 argv-mem=0 multi-mem=0 rbs=65536 rbp=0 obl=0 oll=0 omem=0 tot-mem=0 events=r cmd=auth user=%s redir=-1 resp=%d" c.pc.pc_id c.addr c.laddr c.fd (int_of_float (now -. c.created)) idle c.db c.user c.resp) then (c.user<-"default"; Resp.Simple "OK") else Resp.Error "WRONGPASS invalid username-password pair or user is disabled." | [_;u;pw] -> if acl_auth_ok ~username:u ~password:pw ~client_info:(Printf.sprintf "id=%d addr=%s laddr=%s fd=%d name= age=%d idle=%d flags=N db=%d sub=0 psub=0 multi=-1 qbuf=0 qbuf-free=0 argv-mem=0 multi-mem=0 rbs=65536 rbp=0 obl=0 oll=0 omem=0 tot-mem=0 events=r cmd=auth user=%s redir=-1 resp=%d" c.pc.pc_id c.addr c.laddr c.fd (int_of_float (now -. c.created)) idle c.db c.user c.resp) then (c.user<-u; Resp.Simple "OK") else Resp.Error "WRONGPASS invalid username-password pair or user is disabled." | _ -> Resp.Error "ERR wrong number of arguments for 'auth' command")
 |"HELLO"::_ -> (if not c.in_exec then c.caching_next<-None);(match args with _::v::_ when v="2"||v="3" -> c.resp<-int_of_string v; Resp.Array (Some [Resp.Bulk (Some "server");Resp.Bulk (Some "redis");Resp.Bulk (Some "version");Resp.Bulk (Some "7.0.0");Resp.Bulk (Some "proto");Resp.Int (Int64.of_string v);Resp.Bulk (Some "id");Resp.Int (Int64.of_int c.pc.pc_id);Resp.Bulk (Some "mode");Resp.Bulk (Some "standalone");Resp.Bulk (Some "role");Resp.Bulk (Some "master");Resp.Bulk (Some "modules");Resp.Array (Some [])]) | _ -> Resp.Error "ERR unsupported protocol version")
 |"CLIENT"::"SETNAME"::_ -> (match args with [_;_;n] when valid_client_name n -> c.cname<-Some n;Resp.Simple "OK" | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"HELP"::_ -> (match args with [_;_] -> (match exec ["CLIENT";"HELP"] with r->r) | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"GETREDIR"::_ -> (match args with [_;_] -> Resp.Int (Int64.of_int (match c.track_redirect with Some i->i|None-> -1)) | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"GETNAME"::_ -> (match args with [_;_] -> Resp.Bulk c.cname | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"ID"::_ -> (match args with [_;_] -> Resp.Int (Int64.of_int c.pc.pc_id) | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"INFO"::_ -> (match args with [_;_] -> Resp.Bulk (Some (client_info_string
      ~flags:(conn_flags c) ~id:c.pc.pc_id
      ~addr:c.addr ~laddr:c.laddr ~fd:c.fd ~name:c.cname ~age:(int_of_float (now -. c.created)) ~idle
      ~sub:(List.length c.pc.pc_subs) ~psub:(List.length c.pc.pc_psubs)
      ~multi:(if c.in_multi then List.length c.queue else -1) ~watch:(List.length c.watched)
      ~lib_name:c.lib_name ~lib_ver:c.lib_ver
      ~db:c.db ~resp:c.resp ~user:c.user
      ~redir:(match c.track_redirect with Some i -> i | None -> -1) ~cmd:c.last_cmd
      ~argv_mem:c.last_argv_mem ~multi_mem:(multi_mem_of c.queue) ~omem:(omem_of c.pc.pc_queue) ~oll:(List.length c.pc.pc_queue)))
      | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"LIST"::_ -> (match args with _::_::rest -> client_list rest | _ -> client_list [])
 |"CLIENT"::"KILL"::_ -> (match args with _::_::rest -> client_kill (Some c.pc.pc_id) rest | _ -> Resp.Error "ERR syntax error")
 |"DEBUG"::"CLOSECLIENT"::_ -> (match args with _::_::rest -> debug_closeclient (Some c.pc.pc_id) rest | _ -> Resp.Error "ERR unknown subcommand or wrong number of arguments")
 |"CLIENT"::"PAUSE"::_ -> (match args with _::_::rest -> client_pause (Some c.pc.pc_id) rest | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"UNPAUSE"::_ -> (match args with _::_::rest -> client_unpause rest | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"TRACKING"::_ -> (match args with _::_::rest -> client_tracking c rest | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"CACHING"::_ -> (match args with _::_::rest -> client_caching c rest | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"NO-EVICT"::_ -> (match args with [_;_;mode] -> (match String.uppercase_ascii mode with "ON" -> c.no_evict<-true; Resp.Simple "OK" | "OFF" -> c.no_evict<-false; Resp.Simple "OK" | _ -> Resp.Error "ERR syntax error") | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"NO-TOUCH"::_ -> (match args with [_;_;mode] -> (match String.uppercase_ascii mode with "ON" -> c.no_touch<-true; Resp.Simple "OK" | "OFF" -> c.no_touch<-false; Resp.Simple "OK" | _ -> Resp.Error "ERR syntax error") | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"SETINFO"::_ -> (match args with [_;_;attr;v] -> (match String.uppercase_ascii attr with "LIB-NAME" when valid_lib_value v -> c.lib_name<-v; Resp.Simple "OK" | "LIB-VER" when valid_lib_value v -> c.lib_ver<-v; Resp.Simple "OK" | _ -> Resp.Error "ERR syntax error") | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"UNBLOCK"::_ -> (match args with _::_::rest -> client_unblock rest | _ -> Resp.Error "ERR syntax error")
 |"CLIENT"::"REPLY"::_ -> (match args with [_;_;mode] -> (match String.uppercase_ascii mode with "ON" -> c.reply_off<-false;c.reply_skip_next<-false;Resp.Simple "OK" | "OFF" -> c.reply_off<-true;Resp.Simple "OK" | "SKIP" -> c.reply_skip_next<-true;Resp.Simple "OK" | _ -> Resp.Error "ERR syntax error") | _ -> Resp.Error "ERR syntax error")
 |"RESET"::[] -> c.db<-0;c.resp<-2;c.user<-"default";c.reply_off<-false;c.reply_skip_next<-false;c.script_debug<-"NO";c.lib_name<-"";c.lib_ver<-"";c.no_evict<-false;c.no_touch<-false;c.tracking<-false;c.track_redirect<-None;c.track_prefixes<-[];c.track_bcast<-false;c.track_optin<-false;c.track_optout<-false;c.track_noloop<-false;c.track_keys<-[];c.caching_next<-None;c.cname<-None;c.in_multi<-false;c.queue<-[];c.watched<-[];Resp.Simple "RESET"
 |"RESET"::_ -> Resp.Error "ERR wrong number of arguments for 'reset' command"
 |_ ->
   tracking_record_read c args;
   let r = match pubsub_exec c.pc args with
     | Some r -> r
     | None ->
       let saved_debug = !global_script_debug in
       global_script_debug := c.script_debug;
       let r = exec_main args in
       c.script_debug <- !global_script_debug;
       global_script_debug := saved_debug;
       r in
   (match r with
    | Resp.Error _ -> ()
    | _ -> if not c.no_touch
              || (match List.map String.uppercase_ascii args with "TOUCH"::_ -> true | _ -> false)
           then touch_command_keys args;
           if is_write_command args
           then tracking_notify (Some c.pc.pc_id) (command_keys args));
   r

(* CLIENT REPLY wrapper: commands always execute (side effects happen
   even with replies off); only the reply value is suppressed.
   - OFF: no replies at all, including the REPLY OFF command itself,
     until REPLY ON, which itself answers OK.
   - SKIP: the REPLY SKIP command answers OK; the next command's
     reply (even an error, even REPLY ON) is suppressed once.
   - A pending SKIP is consumed by whatever command comes next. *)
let exec_conn c args =
  let skip_at_start = c.reply_skip_next in
  if skip_at_start then c.reply_skip_next <- false;
  let suppress_at_start = c.reply_off || skip_at_start in
  let r = exec_conn_inner c args in
  match client_reply_mode args with
  | Some "ON" when not skip_at_start -> r
  | Some "OFF" -> Resp.NoReply
  | _ when suppress_at_start -> Resp.NoReply
  | _ -> r
