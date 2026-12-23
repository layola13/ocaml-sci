(* Definition-level cache probe: splitting, closure invalidation,
   section reuse, and store replaceability (duck + file backends
   must agree).  Run: dune exec test/def_cache_test.exe *)

let passed = ref 0
let failed = ref 0

let check name ok =
  if ok then begin incr passed; Printf.printf "ok   %s\n%!" name end
  else begin incr failed; Printf.printf "FAIL %s\n%!" name end

let src_v1 =
  "// preamble comment\n\
   @const K = utf8:\"hello\"\n\
   \n\
   @extern sa_print_bytes(buf: ptr, len: u64) -> void\n\
   \n\
   @leaf(x: u64) -> u64:\n\
   L_ENTRY:\n\
   \    y = add x, 1\n\
   \    return y\n\
   \n\
   @mid(x: u64) -> u64:\n\
   L_ENTRY:\n\
   \    a = call @leaf(x)\n\
   \    b = load &K+0 as u64\n\
   \    c = add a, b\n\
   \    return c\n\
   \n\
   @top(x: u64) -> u64:\n\
   L_ENTRY:\n\
   \    r = call @mid(x)\n\
   \    return r\n\
   \n\
   @alone(x: u64) -> u64:\n\
   L_ENTRY:\n\
   \    return x\n"

(* v2: only @leaf body changes *)
let src_v2 =
  let buf = Buffer.create (String.length src_v1) in
  let pat = "y = add x, 1" in
  let i = ref 0 in
  let n = String.length src_v1 in
  while !i < n do
    if !i + String.length pat <= n
       && String.sub src_v1 !i (String.length pat) = pat then begin
      Buffer.add_string buf "y = add x, 2";
      i := !i + String.length pat
    end else begin
      Buffer.add_char buf src_v1.[!i];
      incr i
    end
  done;
  Buffer.contents buf

(* v3: only @const K changes *)
let src_v3 =
  let pat = "\"hello\"" in
  let i = ref 0 in
  let n = String.length src_v1 in
  let buf = Buffer.create n in
  while !i < n do
    if !i + String.length pat <= n
       && String.sub src_v1 !i (String.length pat) = pat then begin
      Buffer.add_string buf "\"world\"";
      i := !i + String.length pat
    end else begin
      Buffer.add_char buf src_v1.[!i];
      incr i
    end
  done;
  Buffer.contents buf

let tmpdir tag =
  let d =
    Filename.concat (Filename.get_temp_dir_name ())
      (Printf.sprintf "defcache-test-%s-%d" tag (Unix.getpid ()))
  in
  (try Unix.mkdir d 0o755 with Unix.Unix_error (Unix.EEXIST, _, _) -> ());
  d

let run_backend label (module S : Def_cache.STORE) =
  let dir = tmpdir label in
  let (out1, st1) = Def_cache.assemble (module S) ~dir ~source:src_v1 in
  check (label ^ " cold assembled = source") (out1 = src_v1);
  check (label ^ " cold defs=7") (st1.Def_cache.defs = 7);
  check (label ^ " cold changed=all") (st1.Def_cache.changed = 7);
  check (label ^ " cold reused=0") (st1.Def_cache.reused = 0);
  let (out1b, st1b) = Def_cache.assemble (module S) ~dir ~source:src_v1 in
  check (label ^ " hot assembled = source") (out1b = src_v1);
  check (label ^ " hot changed=0") (st1b.Def_cache.changed = 0);
  check (label ^ " hot closure=0") (st1b.Def_cache.closure = 0);
  check (label ^ " hot reused=all") (st1b.Def_cache.reused = 7);
  (* change @leaf: closure = leaf,mid,top (3); K/extern/alone/preamble reused *)
  let (out2, st2) = Def_cache.assemble (module S) ~dir ~source:src_v2 in
  check (label ^ " leaf-change assembled = v2") (out2 = src_v2);
  check (label ^ " leaf-change changed=1") (st2.Def_cache.changed = 1);
  check (label ^ " leaf-change closure=3") (st2.Def_cache.closure = 3);
  check (label ^ " leaf-change reused=4") (st2.Def_cache.reused = 4);
  (* back to v1 then change @const K: closure = K,mid,top (3) *)
  let _ = Def_cache.assemble (module S) ~dir ~source:src_v1 in
  let (out3, st3) = Def_cache.assemble (module S) ~dir ~source:src_v3 in
  check (label ^ " const-change assembled = v3") (out3 = src_v3);
  check (label ^ " const-change changed=1") (st3.Def_cache.changed = 1);
  check (label ^ " const-change closure=3") (st3.Def_cache.closure = 3);
  check (label ^ " const-change reused=4") (st3.Def_cache.reused = 4)

let () =
  (* partition exactness on the synthetic source *)
  let defs = Def_cache.split_definitions src_v1 in
  check "split partition = source"
    (String.concat "" (List.map (fun d -> d.Def_cache.section) defs) = src_v1);
  let names = List.map (fun d -> d.Def_cache.name) defs in
  check "split names"
    (names = [ "__preamble__"; "K"; "sa_print_bytes"; "leaf"; "mid"; "top";
               "alone" ]);
  let edges = Def_cache.extract_edges defs in
  let has src dst k =
    List.exists
      (fun e -> e.Def_cache.src = src && e.Def_cache.dst = dst
                && e.Def_cache.ekind = k)
      edges
  in
  check "edge mid->leaf call" (has "mid" "leaf" Def_cache.Call);
  check "edge top->mid call" (has "top" "mid" Def_cache.Call);
  check "edge mid->K const_ref" (has "mid" "K" Def_cache.Const_ref);
  run_backend "duck" (module Def_cache.Duck_store);
  run_backend "file" (module Def_cache.File_store);
  Printf.printf "def_cache_test: %d passed; %d failed\n%!" !passed !failed;
  exit (if !failed = 0 then 0 else 1)
