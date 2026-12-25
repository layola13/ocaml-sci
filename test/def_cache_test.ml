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

(* ---- per-definition ASM sections (unit 2) ---- *)

let asm_src_v1 =
  "@const K = utf8:\"hello\"\n\
   @extern sa_print_bytes(buf: ptr, len: u64) -> void\n\
   @leaf(x: u64) -> u64:\n\
   L_ENTRY:\n\
   \    c = eq x, 0\n\
   \    br c -> L_P, L_OK\n\
   L_P:\n\
   \    !c\n\
   \    panic(1701)\n\
   L_OK:\n\
   \    !c\n\
   \    call @sa_print_bytes(\"hi-leaf\", 7)\n\
   \    y = add x, 1\n\
   \    return y\n\
   @mid(x: u64) -> u64:\n\
   L_ENTRY:\n\
   \    a = call @leaf(x)\n\
   \    call @sa_print_bytes(&K, 5)\n\
   \    return a\n\
   @alone(x: u64) -> u64:\n\
   L_ENTRY:\n\
   \    call @sa_print_bytes(\"alone-text\", 10)\n\
   \    return x\n"

let replace_once src pat rep =
  let n = String.length src and m = String.length pat in
  let rec go i =
    if i + m > n then src
    else if String.sub src i m = pat then
      String.sub src 0 i ^ rep ^ String.sub src (i + m) (n - i - m)
    else go (i + 1)
  in
  go 0

(* leaf body + its text literal change; mid is the only caller *)
let asm_src_v2 =
  replace_once
    (replace_once asm_src_v1 "\"hi-leaf\", 7" "\"hi-leaf2\", 8")
    "y = add x, 1" "y = add x, 2"

(* const change: mid (const_ref) + leaf? no: closure K,mid *)
let asm_src_v3 = replace_once asm_src_v1 "\"hello\"" "\"hallo\""

let run_asm_backend label (module S : Def_cache.STORE) =
  Unix.putenv "SA_IMM32_MOV" "1";
  Unix.putenv "SA_PANIC_STUB" "1";
  let dir = tmpdir ("asm-" ^ label) in
  let assemble source =
    Def_cache.assemble_asm (module S) ~dir ~source ~envtag:"probe1"
      ~unit_id:("probe-" ^ label)
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  let full source =
    let m = Compile.load_source source in
    ignore (Compile.verify m);
    Emit_asm.emit_asm ~mode:Emit_asm.Object ~hash_text_labels:true m
  in
  let (cold, st) = assemble asm_src_v1 in
  check (label ^ " asm cold full") st.Def_cache.asm_full;
  check (label ^ " asm cold = full emit") (cold = full asm_src_v1);
  let (hot, st) = assemble asm_src_v1 in
  check (label ^ " asm hot splice") (not st.Def_cache.asm_full);
  check (label ^ " asm hot reason=hot") (st.Def_cache.asm_reason = "hot");
  check (label ^ " asm hot closure=0") (st.Def_cache.asm_closure = 0);
  check (label ^ " asm hot reused=3") (st.Def_cache.asm_reused = 3);
  check (label ^ " asm hot = full emit") (hot = full asm_src_v1);
  let (chg, st) = assemble asm_src_v2 in
  check (label ^ " asm leaf-change splice") (not st.Def_cache.asm_full);
  check (label ^ " asm leaf-change changed=1")
    (st.Def_cache.asm_changed = 1);
  check (label ^ " asm leaf-change closure=2")
    (st.Def_cache.asm_closure = 2);
  check (label ^ " asm leaf-change reused=1")
    (st.Def_cache.asm_reused = 1);
  check (label ^ " asm leaf-change = full emit") (chg = full asm_src_v2);
  check (label ^ " asm leaf-change reason=splice-skeleton")
    (st.Def_cache.asm_reason = "splice-skeleton");
  let (back, st) = assemble asm_src_v1 in
  check (label ^ " asm revert splice") (not st.Def_cache.asm_full);
  check (label ^ " asm revert = full emit") (back = full asm_src_v1);
  let (cst, st) = assemble asm_src_v3 in
  check (label ^ " asm const-change splice") (not st.Def_cache.asm_full);
  check (label ^ " asm const-change = full emit") (cst = full asm_src_v3);
  (* std hot package: seed a shared dir with a std unit holding
     K/extern/leaf/alone, then the app unit (adds mid) reuses
     leaf+alone sections on its first compile in that dir *)
  let pkg_dir = tmpdir ("pkg-" ^ label) in
  let std_src =
    replace_once asm_src_v1
      "@mid(x: u64) -> u64:\nL_ENTRY:\n    a = call @leaf(x)\n    call @sa_print_bytes(&K, 5)\n    return a\n"
      ""
  in
  let assemble_pkg source unit_id =
    Def_cache.assemble_asm (module S) ~dir:pkg_dir ~source
      ~envtag:"probe1" ~unit_id
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  let (_seed, st) = assemble_pkg std_src "std" in
  check (label ^ " pkg seed full") st.Def_cache.asm_full;
  let (app, st) = assemble_pkg asm_src_v1 "app" in
  check (label ^ " pkg app splice") (not st.Def_cache.asm_full);
  check (label ^ " pkg app closure=1 (mid only)")
    (st.Def_cache.asm_closure = 1);
  check (label ^ " pkg app reused=2 (leaf+alone)")
    (st.Def_cache.asm_reused = 2);
  check (label ^ " pkg app = full emit") (app = full asm_src_v1);
  check (label ^ " pkg app reason=splice-skeleton (std parse skipped)")
    (st.Def_cache.asm_reason = "splice-skeleton");
  let (app_hot, st) = assemble_pkg asm_src_v1 "app" in
  check (label ^ " pkg app hot reason=hot")
    (st.Def_cache.asm_reason = "hot");
  check (label ^ " pkg app hot = full emit") (app_hot = full asm_src_v1);
  (* SA version retained in DB: global + per-unit stamp; a
     stamp from another SA version (upgrade/downgrade, or a
     pre-version database) must not hot-hit or trust the
     manifest -- changed=all, output still = full emit, and
     the stamp is rewritten to the current version *)
  let store = S.open_store dir in
  check (label ^ " db retains sa_version")
    (S.get_meta store Def_cache.sa_version_meta_key
     = Some Sa_version.cache_tag);
  S.set_meta store
    [ (Def_cache.sa_version_unit_key ("probe-" ^ label),
       "sa=0.0.0+epoch0") ];
  S.close store;
  let (ver, st) = assemble asm_src_v1 in
  check (label ^ " sa-version mismatch not hot")
    (st.Def_cache.asm_reason <> "hot");
  check (label ^ " sa-version mismatch changed=all")
    (st.Def_cache.asm_changed = st.Def_cache.asm_defs);
  check (label ^ " sa-version mismatch = full emit")
    (ver = full asm_src_v1);
  let store = S.open_store dir in
  check (label ^ " sa-version stamp rewritten")
    (S.get_meta store
       (Def_cache.sa_version_unit_key ("probe-" ^ label))
     = Some Sa_version.cache_tag);
  S.close store;
  Unix.putenv "SA_IMM32_MOV" "0";
  Unix.putenv "SA_PANIC_STUB" "0"


(* ---- splice direct .o (fragment merge) ---- *)

let run_obj_backend label (module S : Def_cache.STORE) =
  Unix.putenv "SA_IMM32_MOV" "1";
  Unix.putenv "SA_PANIC_STUB" "1";
  let dir = tmpdir ("obj-" ^ label) in
  let assemble_obj source =
    Def_cache.assemble_obj (module S) ~dir ~source ~envtag:"probe1"
      ~unit_id:("probe-obj-" ^ label)
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  let full_obj source =
    let m = Compile.load_source source in
    ignore (Compile.verify m);
    let asm =
      Emit_asm.emit_asm ~mode:Emit_asm.Object
        ~hash_text_labels:true m
    in
    match Obj_encode.encode_string asm with
    | Ok b -> Ok b
    | Error why -> Error (why, asm)
  in
  let (cold, st) = assemble_obj asm_src_v1 in
  check (label ^ " obj cold full") st.Def_cache.asm_full;
  check (label ^ " obj cold = whole encode")
    (cold = full_obj asm_src_v1);
  let (hot, st) = assemble_obj asm_src_v1 in
  check (label ^ " obj hot reason=hot")
    (st.Def_cache.asm_reason = "hot");
  check (label ^ " obj hot closure=0") (st.Def_cache.asm_closure = 0);
  check (label ^ " obj hot = whole encode")
    (hot = full_obj asm_src_v1);
  let (chg, st) = assemble_obj asm_src_v2 in
  check (label ^ " obj leaf-change splice")
    (not st.Def_cache.asm_full);
  check (label ^ " obj leaf-change closure=2")
    (st.Def_cache.asm_closure = 2);
  check (label ^ " obj leaf-change reused=1")
    (st.Def_cache.asm_reused = 1);
  check (label ^ " obj leaf-change = whole encode")
    (chg = full_obj asm_src_v2);
  let (cst, st) = assemble_obj asm_src_v3 in
  check (label ^ " obj const-change splice")
    (not st.Def_cache.asm_full);
  check (label ^ " obj const-change = whole encode")
    (cst = full_obj asm_src_v3);
  (* @import units depend on files outside the cache key:
     bypass entirely, never a hot hit on the root text *)
  let import_src = "@import \"other.sa\"\n" ^ asm_src_v1 in
  let assemble_import () =
    Def_cache.assemble_obj (module S) ~dir ~source:import_src
      ~envtag:"probe1" ~unit_id:("probe-obj-" ^ label)
      ~load_source:(fun _ -> Compile.load_source asm_src_v1)
      ~verify:Compile.verify
  in
  let (imp, st) = assemble_import () in
  check (label ^ " obj import-bypass reason")
    (st.Def_cache.asm_reason = "import-bypass");
  check (label ^ " obj import-bypass = whole encode")
    (imp = full_obj asm_src_v1);
  let (_imp2, st) = assemble_import () in
  check (label ^ " obj import-bypass not hot")
    (st.Def_cache.asm_reason = "import-bypass");
  Unix.putenv "SA_IMM32_MOV" "0";
  Unix.putenv "SA_PANIC_STUB" "0"

(* ---- batch: one process, stat/manifest hot skip ---- *)

let run_batch_backend label (module S : Def_cache.STORE) =
  Unix.putenv "SA_IMM32_MOV" "1";
  Unix.putenv "SA_PANIC_STUB" "1";
  let dir = tmpdir ("batch-" ^ label) in
  let write path content =
    let oc = open_out_bin path in
    output_string oc content;
    close_out oc
  in
  let read path =
    let ic = open_in_bin path in
    let s = really_input_string ic (in_channel_length ic) in
    close_in ic;
    s
  in
  let src_a = Filename.concat dir "a.sa" in
  let src_b = Filename.concat dir "b.sa" in
  let out_a = Filename.concat dir "a.o" in
  let out_b = Filename.concat dir "b.o" in
  write src_a asm_src_v1;
  write src_b asm_src_v1;
  let jobs =
    [ { Def_cache.bj_unit_id = "ba"; bj_src = src_a; bj_out = out_a };
      { Def_cache.bj_unit_id = "bb"; bj_src = src_b; bj_out = out_b } ]
  in
  let batch envtag =
    Def_cache.assemble_obj_batch (module S) ~dir ~envtag ~jobs
      ~parallel:2
      ~read_source:read
      ~load_source:(fun _path src -> Compile.load_source src)
      ~verify:Compile.verify ~write_out:write
      ~fallback:(fun _asm _out _why -> 1)
  in
  let reasons rs =
    List.map (fun r -> r.Def_cache.br_reason) rs
  in
  (* a skip is stat-skip (aged record) or digest-skip
     (racy/young record proven by content digest) *)
  let is_skip r =
    r.Def_cache.br_stats = None
    && (r.Def_cache.br_reason = "stat-skip"
        || r.Def_cache.br_reason = "digest-skip")
  in
  let cold = batch "probe1" in
  check (label ^ " batch cold processed both")
    (List.for_all
       (fun r -> r.Def_cache.br_stats <> None
                 && r.Def_cache.br_code = 0)
       cold);
  check (label ^ " batch cold .o written")
    (Sys.file_exists out_a && Sys.file_exists out_b);
  let out_a_mtime = (Unix.stat out_a).Unix.st_mtime in
  (* sources were just written: records are racy (young), so
     the hot round digest-proves instead of stat-trusting *)
  let hot = batch "probe1" in
  check (label ^ " batch hot racy digest-skip both")
    (reasons hot = [ "digest-skip"; "digest-skip" ]);
  check (label ^ " batch skip leaves .o untouched")
    ((Unix.stat out_a).Unix.st_mtime = out_a_mtime);
  (* touch: stat moves, content does not *)
  let st = Unix.stat src_b in
  Unix.utimes src_b (st.Unix.st_atime +. 10.0)
    (st.Unix.st_mtime +. 10.0);
  let touched = batch "probe1" in
  check (label ^ " batch touch digest-skip")
    (reasons touched = [ "digest-skip"; "digest-skip" ]);
  (* future-dated b stays racy (git semantics): digest-skip,
     not stat-skip, until wall time passes its mtime *)
  let hot2 = batch "probe1" in
  check (label ^ " batch after touch skip both")
    (List.for_all is_skip hot2);
  (* one definition changes in a; b still skips *)
  write src_a asm_src_v2;
  let chg = batch "probe1" in
  check (label ^ " batch one-change processed+skip")
    (match chg with
     | [ ra; rb ] ->
         ra.Def_cache.br_stats <> None && is_skip rb
     | _ -> false);
  check (label ^ " batch one-change closure=2")
    (match chg with
     | ra :: _ ->
         (match ra.Def_cache.br_stats with
          | Some st -> st.Def_cache.asm_closure = 2
          | None -> false)
     | [] -> false);
  (* imm-only change patches the previous .o in place and
     lands byte-identical to a fresh full encode *)
  let asm_src_v4 = replace_once asm_src_v2 "y = add x, 2" "y = add x, 3" in
  write src_a asm_src_v4;
  let patched = batch "probe1" in
  check (label ^ " batch imm-only obj-patch")
    (match patched with
     | ra :: _ ->
         let r = ra.Def_cache.br_reason in
         let rec has i =
           i + 9 <= String.length r
           && (String.sub r i 9 = "obj-patch" || has (i + 1))
         in
         has 0 && ra.Def_cache.br_code = 0
     | [] -> false);
  let fresh_dir = tmpdir ("batch-fresh-" ^ label) in
  let (fresh, _st) =
    Def_cache.assemble_obj (module S) ~dir:fresh_dir
      ~source:asm_src_v4 ~envtag:"probe1" ~unit_id:"ba"
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  check (label ^ " batch obj-patch = fresh full encode")
    (match fresh with Ok bytes -> read out_a = bytes | Error _ -> false);
  (* deleted .o is rebuilt, not skipped *)
  Sys.remove out_b;
  let rebuilt = batch "probe1" in
  check (label ^ " batch deleted .o rebuilt")
    (match rebuilt with
     | [ ra; rb ] ->
         is_skip ra
         && rb.Def_cache.br_stats <> None
         && Sys.file_exists out_b
     | _ -> false);
  (* envtag change rekeys: no skip *)
  let rekeyed = batch "probe2" in
  check (label ^ " batch envtag change no skip")
    (List.for_all
       (fun r -> r.Def_cache.br_stats <> None) rekeyed);
  (* batch_state retains SA version in its header; a header
     from another version ignores every record: no stat-skip
     even under the matching envtag *)
  let state_path = Filename.concat dir "batch_state.tsv" in
  let state = read state_path in
  check (label ^ " batch_state header retains sa_version")
    (String.length state > 20
     && String.sub state 0 13 = "# sa_version\t");
  write state_path
    ("# sa_version\tsa=0.0.0+epoch0\n"
     ^ (match String.index_opt state '\n' with
        | Some i -> String.sub state (i + 1)
                      (String.length state - i - 1)
        | None -> ""));
  let ver = batch "probe2" in
  check (label ^ " batch sa-version mismatch no skip")
    (List.for_all
       (fun r -> r.Def_cache.br_stats <> None) ver);
  (* ---- racy stat (git model): young records digest-prove,
     aged records pure stat-skip, same-tick same-size rewrite
     never keeps a stale .o ---- *)
  let patch_state f =
    let lines =
      String.split_on_char '\n' (read state_path)
      |> List.map (fun line ->
             if line = "" || line.[0] = '#' then line
             else
               String.concat "\t"
                 (f (String.split_on_char '\t' line)))
    in
    write state_path (String.concat "\n" lines)
  in
  let set_field fields i v =
    List.mapi (fun k x -> if k = i then v else x) fields
  in
  (* aged: recorded_at (field 14) well past src mtime/ctime
     (fields 6/7) -> pure stat-skip, source not read *)
  patch_state (fun fields ->
      let aged =
        max (float_of_string (List.nth fields 6))
          (float_of_string (List.nth fields 7))
        +. 10.0
      in
      set_field fields 14 (Printf.sprintf "%.17g" aged));
  let aged = batch "probe2" in
  check (label ^ " batch aged record pure stat-skip both")
    (reasons aged = [ "stat-skip"; "stat-skip" ]);
  (* coarse-tick same-size rewrite of a (unit "ba" = hex
     6261): imm 3 -> 4, mtime restored to the recorded
     value, record ctime set to the live ctime and
     recorded_at to the recorded mtime -- exactly the stat
     tuple a 1s/2s-granularity fs would report for an edit
     inside the recorded tick.  Must reprocess, not skip. *)
  let asm_src_v5 =
    replace_once asm_src_v4 "y = add x, 3" "y = add x, 4"
  in
  let rec_mtime_a = ref 0.0 in
  patch_state (fun fields ->
      if List.hd fields = "6261" then begin
        rec_mtime_a := float_of_string (List.nth fields 6);
        fields
      end else fields);
  let out_a_before = read out_a in
  write src_a asm_src_v5;
  Unix.utimes src_a !rec_mtime_a !rec_mtime_a;
  let live_ctime_a = (Unix.stat src_a).Unix.st_ctime in
  patch_state (fun fields ->
      if List.hd fields = "6261" then
        set_field
          (set_field fields 7
             (Printf.sprintf "%.17g" live_ctime_a))
          14
          (Printf.sprintf "%.17g" !rec_mtime_a)
      else fields);
  let racy = batch "probe2" in
  check (label ^ " batch racy same-size rewrite reprocessed")
    (match racy with
     | [ ra; rb ] ->
         ra.Def_cache.br_stats <> None
         && ra.Def_cache.br_code = 0
         && rb.Def_cache.br_reason = "stat-skip"
         && read out_a <> out_a_before
     | _ -> false);
  let (fresh5, _st) =
    Def_cache.assemble_obj (module S)
      ~dir:(tmpdir ("batch-racy-fresh-" ^ label))
      ~source:asm_src_v5 ~envtag:"probe2" ~unit_id:"ba"
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  check (label ^ " batch racy rewrite .o = fresh encode")
    (match fresh5 with
     | Ok bytes -> read out_a = bytes
     | Error _ -> false);
  (* immediate rerun: a is young again -> digest-skip;
     b stayed aged -> stat-skip *)
  let racy_hot = batch "probe2" in
  check (label ^ " batch racy hot digest-skip + aged stat-skip")
    (reasons racy_hot = [ "digest-skip"; "stat-skip" ]);
  (* pre-racy 14-field records: recorded_at unknown, so
     never stat-trusted; digest proof skips once and the
     state is rewritten with 15 fields *)
  patch_state (fun fields ->
      List.filteri (fun k _ -> k < 14) fields);
  let migrated = batch "probe2" in
  check (label ^ " batch pre-racy record digest-proves")
    (List.for_all is_skip migrated
     && List.for_all
          (fun r -> r.Def_cache.br_reason = "digest-skip")
          migrated);
  check (label ^ " batch state rewritten 15 fields")
    (String.split_on_char '\n' (read state_path)
     |> List.exists (fun line ->
            String.length line > 5
            && String.sub line 0 5 = "6261\t"
            && List.length (String.split_on_char '\t' line)
               = 15));
  Unix.putenv "SA_IMM32_MOV" "0";
  Unix.putenv "SA_PANIC_STUB" "0"


(* allocation-context key: changing a large (non-inlineable)
   callee body must not re-emit its caller, and a
   self-recursive caller must not depth-2 inline in the
   skeleton where the full module does not *)
let run_ctx_probe () =
  let dir = tmpdir "ctx" in
  let assemble_obj source =
    Def_cache.assemble_obj (module Def_cache.Duck_store) ~dir
      ~source ~envtag:"ctxprobe" ~unit_id:"ctx"
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  let full_obj source =
    let m = Compile.load_source source in
    ignore (Compile.verify m);
    let asm =
      Emit_asm.emit_asm ~mode:Emit_asm.Object
        ~hash_text_labels:true m
    in
    match Obj_encode.encode_string asm with
    | Ok b -> Ok b
    | Error why -> Error (why, asm)
  in
  let big imm =
    let buf = Buffer.create 8192 in
    Buffer.add_string buf "@big(x: u64) -> u64:\nL_ENTRY:\n";
    Buffer.add_string buf "    a0 = add x, 1\n";
    for i = 1 to 200 do
      Printf.bprintf buf "    a%d = add a%d, %d\n" i (i - 1)
        (if i = 100 then imm else 1)
    done;
    Buffer.add_string buf "    return a200\n";
    Buffer.add_string buf
      "@caller(x: u64) -> u64:\nL_ENTRY:\n\
       \    r = call @big(x)\n\
       \    return r\n";
    Buffer.contents buf
  in
  let (_cold, _) = assemble_obj (big 1) in
  let (chg, st) = assemble_obj (big 7) in
  check "ctx large-callee change closure=1"
    (st.Def_cache.asm_closure = 1);
  check "ctx large-callee change = whole encode"
    (chg = full_obj (big 7));
  let rec_src imm =
    Printf.sprintf
      "@leaf(x: u64) -> u64:\nL_ENTRY:\n\
       \    y = add x, %d\n\
       \    return y\n\
       @small2(x: u64) -> u64:\nL_ENTRY:\n\
       \    a = call @leaf(x)\n\
       \    b = call @leaf(a)\n\
       \    return b\n\
       @recf(x: u64) -> u64:\nL_ENTRY:\n\
       \    c = eq x, 0\n\
       \    br c -> L_Z, L_N\n\
       L_Z:\n\
       \    return 0\n\
       L_N:\n\
       \    d = sub x, 1\n\
       \    e = call @small2(d)\n\
       \    f = call @recf(d)\n\
       \    g = add e, f\n\
       \    return g\n"
      imm
  in
  let dir2 = tmpdir "ctxrec" in
  let assemble_rec source =
    Def_cache.assemble_obj (module Def_cache.Duck_store)
      ~dir:dir2 ~source ~envtag:"ctxprobe" ~unit_id:"ctxrec"
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  let (_cold, _) = assemble_rec (rec_src 1) in
  let (chg, _st) = assemble_rec (rec_src 3) in
  check "ctx self-recursive splice = whole encode"
    (chg = full_obj (rec_src 3))



(* B0 conflict detector + E5 verify-transitivity (expert review
   2026-12-24).  B0: same key, different payload must hard-error
   in strict mode and count in log mode, on both stores.  E5:
   callee signature (capability prefix) changes, caller text
   unchanged: incremental path must report the same verify
   error as full compile, not reuse the caller's stale verdict. *)
let run_expert_probe () =
  let entry payload =
    { Def_cache.a_key = "b0-probe-key"; a_name = "probe";
      a_hash = "h"; a_section = payload; a_texts = [];
      a_panics = []; a_impure = false; a_fragment = "" }
  in
  List.iter
    (fun (label, (module S : Def_cache.STORE)) ->
       let dir = tmpdir ("b0-" ^ label) in
       let store = S.open_store dir in
       Unix.putenv "SA_DEFCACHE_CONFLICT" "strict";
       S.store_asm store [ entry "section-A" ] ~deleted:[];
       let raised =
         try
           S.store_asm store [ entry "section-B" ] ~deleted:[];
           false
         with Failure _ -> true
       in
       check (label ^ " B0 strict same-key diff payload raises")
         raised;
       let same_ok =
         try
           S.store_asm store [ entry "section-A" ] ~deleted:[];
           true
         with Failure _ -> false
       in
       check (label ^ " B0 strict same payload ok") same_ok;
       Unix.putenv "SA_DEFCACHE_CONFLICT" "log";
       let before = !Def_cache.conflict_count in
       S.store_asm store [ entry "section-C" ] ~deleted:[];
       check (label ^ " B0 log mode counts conflict")
         (!Def_cache.conflict_count = before + 1);
       S.close store)
    [ ("duck", (module Def_cache.Duck_store : Def_cache.STORE));
      ("file", (module Def_cache.File_store : Def_cache.STORE)) ];
  Unix.putenv "SA_DEFCACHE_CONFLICT" "strict";
  (* E5: @leaf param gains a borrow prefix; @mid call site
     unchanged, so full verify traps capability mismatch *)
  let dir = tmpdir "e5" in
  let assemble source =
    Def_cache.assemble_obj (module Def_cache.Duck_store) ~dir
      ~source ~envtag:"e5probe" ~unit_id:"e5"
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  let v1 =
    "@leaf(p: ptr) -> u64:\nL_ENTRY:\n    y = load p+0 as u64\n    return y\n     @mid(p: ptr) -> u64:\nL_ENTRY:\n    a = call @leaf(p)\n    return a\n"
  in
  let v2 =
    "@leaf(&p: ptr) -> u64:\nL_ENTRY:\n    y = load p+0 as u64\n    return y\n     @mid(p: ptr) -> u64:\nL_ENTRY:\n    a = call @leaf(p)\n    return a\n"
  in
  let full_raises src =
    try
      let m = Compile.load_source src in
      ignore (Compile.verify m);
      false
    with _ -> true
  in
  check "E5 full verify v1 ok" (not (full_raises v1));
  check "E5 full verify v2 traps" (full_raises v2);
  let (_cold, _) = assemble v1 in
  let incr_raises =
    try ignore (assemble v2); false with _ -> true
  in
  check "E5 incremental callee-cap change traps like full"
    incr_raises;
  Unix.putenv "SA_DEFCACHE_CONFLICT" "log"

(* Expert P1: corruption quarantine + no-cache degrade,
   atomic publish, project single-writer lock. *)
let run_p1_probe () =
  let write path content =
    let oc = open_out_bin path in
    output_string oc content; close_out oc
  in
  List.iter
    (fun (label, (module S : Def_cache.STORE), cache_file) ->
       let dir = tmpdir ("p1-corrupt-" ^ label) in
       let assemble () =
         Def_cache.assemble_obj (module S) ~dir ~source:asm_src_v1
           ~envtag:"p1probe" ~unit_id:"p1"
           ~load_source:(fun src -> Compile.load_source src)
           ~verify:Compile.verify
       in
       let (cold, _) = assemble () in
       check (label ^ " P1 cold ok") (match cold with Ok _ -> true | _ -> false);
       write (Filename.concat dir cache_file)
         "GARBAGE-NOT-A-CACHE\x00\x01\x02";
       let (after, st) = assemble () in
       check (label ^ " P1 corrupt cache degrades to full rebuild")
         (match (cold, after) with
          | (Ok a, Ok b) -> a = b && st.Def_cache.asm_full
          | _ -> false);
       let quarantined =
         Array.exists
           (fun f ->
              let n = String.length f in
              n > 9 && String.sub f (n - 9) 9 <> ""
              && (let rec has i =
                    i + 9 <= n
                    && (String.sub f i 9 = ".corrupt-" || has (i + 1))
                  in
                  has 0))
           (Sys.readdir dir)
       in
       check (label ^ " P1 corrupt cache quarantined") quarantined;
       let (again, _) = assemble () in
       check (label ^ " P1 rebuilt cache reusable")
         (match (cold, again) with Ok a, Ok b -> a = b | _ -> false))
    [ ("duck", (module Def_cache.Duck_store : Def_cache.STORE),
       "defcache.duck");
      ("file", (module Def_cache.File_store : Def_cache.STORE),
       "defcache.marshal") ];
  (* atomic publish: content lands, no temp left behind *)
  let dir = tmpdir "p1-atomic" in
  let out = Filename.concat dir "x.o" in
  Def_cache.atomic_write_file out "one";
  Def_cache.atomic_write_file out "two-two";
  let ic = open_in_bin out in
  let content = really_input_string ic (in_channel_length ic) in
  close_in ic;
  check "P1 atomic write content" (content = "two-two");
  check "P1 atomic write leaves no temp"
    (Array.for_all
       (fun f -> f = "x.o" || f = ".defcache.lock")
       (Sys.readdir dir));
  (* atomic patch: clone + ranges/deltas, empty patch no-op,
     out-of-bounds rejected with the old file intact *)
  let pout = Filename.concat dir "p.o" in
  let base = Bytes.make 64 '\x00' in
  Bytes.set_int64_le base 16 100L;
  Def_cache.atomic_write_file pout (Bytes.unsafe_to_string base);
  Def_cache.atomic_patch_file pout [ (4, "ABCD") ] [ (16, 23L) ];
  let ic = open_in_bin pout in
  let patched = really_input_string ic (in_channel_length ic) in
  close_in ic;
  check "slope4 atomic patch ranges+deltas"
    (String.length patched = 64
     && String.sub patched 4 4 = "ABCD"
     && Bytes.get_int64_le (Bytes.of_string patched) 16 = 123L);
  let ino_before = (Unix.stat pout).Unix.st_ino in
  Def_cache.atomic_patch_file pout [] [];
  check "slope4 empty patch leaves .o untouched"
    ((Unix.stat pout).Unix.st_ino = ino_before);
  check "slope4 patch out of bounds rejected, old intact"
    (try
       Def_cache.atomic_patch_file pout [ (60, "0123456789") ] [];
       false
     with _ ->
       let ic = open_in_bin pout in
       let s = really_input_string ic (in_channel_length ic) in
       close_in ic;
       s = patched);
  check "slope4 atomic patch leaves no temp"
    (Array.for_all
       (fun f ->
          f = "x.o" || f = "p.o" || f = ".defcache.lock")
       (Sys.readdir dir));
  (* single-writer lock: child holds it, parent must wait *)
  let dir = tmpdir "p1-lock" in
  let (rd, wr) = Unix.pipe () in
  (match Unix.fork () with
   | 0 ->
       Unix.close rd;
       Def_cache.with_project_lock dir (fun () ->
           ignore (Unix.write wr (Bytes.of_string "L") 0 1);
           Unix.sleepf 0.4);
       Unix._exit 0
   | pid ->
       Unix.close wr;
       let buf = Bytes.create 1 in
       ignore (Unix.read rd buf 0 1);
       Unix.close rd;
       let t0 = Unix.gettimeofday () in
       Def_cache.with_project_lock dir (fun () -> ());
       let waited = Unix.gettimeofday () -. t0 in
       ignore (Unix.waitpid [] pid);
       check "P1 project lock blocks second writer" (waited >= 0.25))


(* Expert review v2 (2026-12-24): @export body edit, ENV bypass,
   duplicate const COMDAT, bare call edge, tampered .o. *)
let run_expert2_probe () =
  let dir = tmpdir "expert2" in
  let assemble source =
    Def_cache.assemble_obj (module Def_cache.Duck_store) ~dir
      ~source ~envtag:"expert2" ~unit_id:"x2"
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  let v1 =
    "@export helper(x: u64) -> u64:\nL_ENTRY:\n    y = add x, 41\n    return y\n@top(x: u64) -> u64:\nL_ENTRY:\n    r = call @helper(x)\n    return r\n"
  in
  let v2 = replace_once v1 "add x, 41" "add x, 42" in
  let (cold, _) = assemble v1 in
  let (incr_out, st) = assemble v2 in
  let fresh_dir = tmpdir "expert2-fresh" in
  let (fresh, _) =
    Def_cache.assemble_obj (module Def_cache.Duck_store)
      ~dir:fresh_dir ~source:v2 ~envtag:"expert2" ~unit_id:"x2"
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  check "expert2 @export body edit re-emitted = fresh"
    (match (cold, incr_out, fresh) with
     | (Ok a, Ok b, Ok c) -> a <> b && b = c
     | _ -> false);
  check "expert2 @export closure nonzero"
    (st.Def_cache.asm_closure >= 1);
  let defs =
    Def_cache.split_definitions
      "@g(x: u64) -> u64:\nL_ENTRY:\n    return x\n@top(x: u64) -> u64:\nL_ENTRY:\n    r = call g(x)\n    return r\n"
  in
  let edges = Def_cache.extract_edges defs in
  check "expert2 bare call g(x) edge"
    (List.exists
       (fun e -> e.Def_cache.src = "top" && e.Def_cache.dst = "g"
                 && e.Def_cache.ekind = Def_cache.Call)
       edges);
  (* duplicate identical consts: one sa_k_ definition *)
  let dup_src =
    "@const A = utf8:\"same\"\n@const B = utf8:\"same\"\n@extern sa_print_bytes(buf: ptr, len: u64) -> void\n@top(x: u64) -> u64:\nL_ENTRY:\n    call @sa_print_bytes(&A, 4)\n    call @sa_print_bytes(&B, 4)\n    return x\n"
  in
  let (dup, _) =
    Def_cache.assemble_asm (module Def_cache.Duck_store)
      ~dir:(tmpdir "expert2-dup") ~source:dup_src
      ~envtag:"expert2" ~unit_id:"dup"
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  let count_label =
    let n = ref 0 in
    String.split_on_char '\n' dup
    |> List.iter (fun l ->
           let l = String.trim l in
           if String.length l > 5 && String.sub l 0 5 = "sa_k_"
              && l.[String.length l - 1] = ':'
           then incr n);
    !n
  in
  check "expert2 duplicate const one sa_k_ def" (count_label = 1);
  (* tampered .o: stat moved -> no patch, full merge restores *)
  let dir = tmpdir "expert2-tamper" in
  let write path content =
    let oc = open_out_bin path in
    output_string oc content; close_out oc
  in
  let read path =
    let ic = open_in_bin path in
    let s = really_input_string ic (in_channel_length ic) in
    close_in ic; s
  in
  let src = Filename.concat dir "a.sa" in
  let out = Filename.concat dir "a.o" in
  write src asm_src_v1;
  let jobs =
    [ { Def_cache.bj_unit_id = "ta"; bj_src = src; bj_out = out } ]
  in
  let batch () =
    Def_cache.assemble_obj_batch (module Def_cache.Duck_store)
      ~dir ~envtag:"expert2" ~jobs ~parallel:1
      ~read_source:read
      ~load_source:(fun _path src -> Compile.load_source src)
      ~verify:Compile.verify ~write_out:write
      ~fallback:(fun _asm _out _why -> 1)
  in
  ignore (batch ());
  let good = read out in
  let bad = Bytes.of_string good in
  Bytes.set bad 100
    (Char.chr (Char.code (Bytes.get bad 100) lxor 0xff));
  write out (Bytes.unsafe_to_string bad);
  write src asm_src_v2;
  let rs = batch () in
  check "expert2 tampered .o rebuilt = fresh, no patch"
    (List.for_all
       (fun r -> r.Def_cache.br_code = 0) rs
     && read out <> Bytes.unsafe_to_string bad);
  let (fresh, _) =
    Def_cache.assemble_obj (module Def_cache.Duck_store)
      ~dir:(tmpdir "expert2-tamper-fresh") ~source:asm_src_v2
      ~envtag:"expert2" ~unit_id:"ta"
      ~load_source:(fun src -> Compile.load_source src)
      ~verify:Compile.verify
  in
  check "expert2 tamper rebuild byte-identical fresh"
    (match fresh with Ok b -> read out = b | Error _ -> false);
  (* next round skips safe (young source: digest-proven) *)
  let rs2 = batch () in
  check "expert2 after tamper rebuild digest-skip"
    (List.for_all
       (fun r -> r.Def_cache.br_reason = "digest-skip"
                 && r.Def_cache.br_stats = None) rs2)

(* Storage bounds: with the eviction cap at 1 byte every close
   prunes unreachable section/fragment rows; output must stay
   byte-identical to fresh (pruned key = miss + re-emit), the
   manifest v2 downgrade row must not be written, and a stale
   v2 row planted by an older binary must be pruned. *)
let run_storage_probe () =
  Unix.putenv "SA_DEFCACHE_MAX_BYTES" "1";
  let run label (module S : Def_cache.STORE) =
    let dir = tmpdir ("storage-" ^ label) in
    let assemble source =
      Def_cache.assemble_obj (module S) ~dir ~source
        ~envtag:"storage" ~unit_id:("storage-" ^ label)
        ~load_source:(fun src -> Compile.load_source src)
        ~verify:Compile.verify
    in
    let fresh source =
      Def_cache.assemble_obj (module S)
        ~dir:(tmpdir ("storage-fresh-" ^ label)) ~source
        ~envtag:"storage" ~unit_id:("storage-" ^ label)
        ~load_source:(fun src -> Compile.load_source src)
        ~verify:Compile.verify
    in
    let (o1, _) = assemble asm_src_v1 in
    let (o2, _) = assemble asm_src_v2 in
    let (back, _) = assemble asm_src_v1 in
    let (f1, _) = fresh asm_src_v1 in
    let (f2, _) = fresh asm_src_v2 in
    check (label ^ " storage evict revert = fresh")
      (match (o1, back, f1) with
       | Ok a, Ok b, Ok c -> a = b && b = c
       | _ -> false);
    check (label ^ " storage evict changed = fresh")
      (match (o2, f2) with
       | Ok a, Ok b -> a = b
       | _ -> false);
    let store = S.open_store dir in
    check (label ^ " storage manifest2 not written")
      (S.get_meta store ("asm_manifest2:storage-" ^ label) = None);
    check (label ^ " storage manifest5 written")
      (S.get_meta store ("asm_manifest5:storage-" ^ label) <> None);
    S.set_meta store
      [ ("asm_manifest2:storage-" ^ label, "stale") ];
    S.close store;
    let store = S.open_store dir in
    check (label ^ " storage stale manifest2 pruned")
      (S.get_meta store ("asm_manifest2:storage-" ^ label) = None);
    S.close store
  in
  run "duck" (module Def_cache.Duck_store);
  run "file" (module Def_cache.File_store);
  Unix.putenv "SA_DEFCACHE_MAX_BYTES" "0"

let () =
  (* partition exactness on the synthetic source *)
  let defs = Def_cache.split_definitions src_v1 in
  check "split partition = source"
    (String.concat "" (List.map (fun d -> Def_cache.section_of d) defs) = src_v1);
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
  run_asm_backend "duck" (module Def_cache.Duck_store);
  run_asm_backend "file" (module Def_cache.File_store);
  run_obj_backend "duck" (module Def_cache.Duck_store);
  run_obj_backend "file" (module Def_cache.File_store);
  run_batch_backend "duck" (module Def_cache.Duck_store);
  run_batch_backend "file" (module Def_cache.File_store);
  run_ctx_probe ();
  run_expert_probe ();
  run_p1_probe ();
  run_expert2_probe ();
  run_storage_probe ();
  Printf.printf "def_cache_test: %d passed; %d failed\n%!" !passed !failed;
  exit (if !failed = 0 then 0 else 1)
