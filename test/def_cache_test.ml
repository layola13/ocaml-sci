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
  let cold = batch "probe1" in
  check (label ^ " batch cold processed both")
    (List.for_all
       (fun r -> r.Def_cache.br_stats <> None
                 && r.Def_cache.br_code = 0)
       cold);
  check (label ^ " batch cold .o written")
    (Sys.file_exists out_a && Sys.file_exists out_b);
  let out_a_mtime = (Unix.stat out_a).Unix.st_mtime in
  let hot = batch "probe1" in
  check (label ^ " batch hot stat-skip both")
    (reasons hot = [ "stat-skip"; "stat-skip" ]);
  check (label ^ " batch stat-skip leaves .o untouched")
    ((Unix.stat out_a).Unix.st_mtime = out_a_mtime);
  (* touch: stat moves, content does not *)
  let st = Unix.stat src_b in
  Unix.utimes src_b (st.Unix.st_atime +. 10.0)
    (st.Unix.st_mtime +. 10.0);
  let touched = batch "probe1" in
  check (label ^ " batch touch digest-skip")
    (reasons touched = [ "stat-skip"; "digest-skip" ]);
  let hot2 = batch "probe1" in
  check (label ^ " batch after touch stat-skip both")
    (reasons hot2 = [ "stat-skip"; "stat-skip" ]);
  (* one definition changes in a; b still skips *)
  write src_a asm_src_v2;
  let chg = batch "probe1" in
  check (label ^ " batch one-change processed+skip")
    (match chg with
     | [ ra; rb ] ->
         ra.Def_cache.br_stats <> None
         && rb.Def_cache.br_reason = "stat-skip"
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
         ra.Def_cache.br_reason = "stat-skip"
         && rb.Def_cache.br_stats <> None
         && Sys.file_exists out_b
     | _ -> false);
  (* envtag change rekeys: no skip *)
  let rekeyed = batch "probe2" in
  check (label ^ " batch envtag change no skip")
    (List.for_all
       (fun r -> r.Def_cache.br_stats <> None) rekeyed);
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


(* Batch lock + corruption degrade (xiaomao layer2b-68
   alignment): .defcache.lock flock exclusive over the whole
   batch transaction, 5s default timeout / invalid value ->
   whole compile with no cache/state read or write; duck /
   file store corruption -> whole, quarantine, re-seed;
   meta corruption -> recompute with +meta-corrupt reason;
   batch_state corruption -> records ignored, reprocess. *)
external flock_try_probe : Unix.file_descr -> int
  = "sa_defcache_flock_try"

let run_lock_corrupt_probe () =
  Unix.putenv "SA_IMM32_MOV" "1";
  Unix.putenv "SA_PANIC_STUB" "1";
  Unix.putenv "SA_DEFCACHE_LOCK_TIMEOUT_MS" "5000";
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
  let full_obj source =
    let m = Compile.load_source source in
    ignore (Compile.verify m);
    let asm =
      Emit_asm.emit_asm ~mode:Emit_asm.Object
        ~hash_text_labels:true m
    in
    match Obj_encode.encode_string asm with
    | Ok b -> b
    | Error _ -> ""
  in
  let contains hay needle =
    let n = String.length hay and m = String.length needle in
    let rec go i =
      i + m <= n && (String.sub hay i m = needle || go (i + 1))
    in
    go 0
  in
  let setup label (module S : Def_cache.STORE) =
    let dir = tmpdir ("lock-" ^ label) in
    let src = Filename.concat dir "a.sa" in
    let out = Filename.concat dir "a.o" in
    write src asm_src_v1;
    let jobs =
      [ { Def_cache.bj_unit_id = "ba"; bj_src = src; bj_out = out } ]
    in
    let batch () =
      Def_cache.assemble_obj_batch (module S) ~dir
        ~envtag:"probe1" ~jobs ~parallel:1 ~read_source:read
        ~load_source:(fun _path s -> Compile.load_source s)
        ~verify:Compile.verify ~write_out:write
        ~fallback:(fun _asm _out _why -> 1)
    in
    (dir, src, out, batch)
  in
  let reason1 rs =
    match rs with
    | [ r ] -> r.Def_cache.br_reason
    | _ -> "<n>"
  in
  (* ---- lock: timeout / invalid / zero / release ---- *)
  let (dir, _src, out, batch) =
    setup "duck" (module Def_cache.Duck_store)
  in
  let _seed = batch () in
  check "lock seed = whole" (read out = full_obj asm_src_v1);
  check "lock hot stat-skip" (reason1 (batch ()) = "stat-skip");
  let state_path = Filename.concat dir "batch_state.tsv" in
  let state_before = read state_path in
  let duck_path = Filename.concat dir "defcache.duck" in
  let duck_before = read duck_path in
  let lock_fd =
    Unix.openfile (Filename.concat dir ".defcache.lock")
      [ Unix.O_CREAT; Unix.O_RDWR ] 0o644
  in
  check "lock probe holds flock" (flock_try_probe lock_fd = 0);
  Unix.putenv "SA_DEFCACHE_LOCK_TIMEOUT_MS" "0";
  let r0 = batch () in
  check "lock timeout=0 immediate whole"
    (reason1 r0 = "lock-timeout-whole");
  check "lock timeout whole = cache-off bytes"
    (read out = full_obj asm_src_v1);
  check "lock timeout state untouched"
    (read state_path = state_before);
  check "lock timeout store untouched"
    (read duck_path = duck_before);
  Unix.putenv "SA_DEFCACHE_LOCK_TIMEOUT_MS" "200";
  let t0 = Unix.gettimeofday () in
  let r200 = batch () in
  let waited = Unix.gettimeofday () -. t0 in
  check "lock timeout=200 whole after poll"
    (reason1 r200 = "lock-timeout-whole"
     && waited >= 0.15 && waited < 2.0);
  Unix.putenv "SA_DEFCACHE_LOCK_TIMEOUT_MS" "abc";
  check "lock invalid timeout whole"
    (reason1 (batch ()) = "lock-timeout-invalid-whole");
  Unix.putenv "SA_DEFCACHE_LOCK_TIMEOUT_MS" "-5";
  check "lock negative timeout whole"
    (reason1 (batch ()) = "lock-timeout-invalid-whole");
  check "lock invalid state untouched"
    (read state_path = state_before);
  Unix.close lock_fd;
  Unix.putenv "SA_DEFCACHE_LOCK_TIMEOUT_MS" "5000";
  (* whole rewrote the .o, so its stat no longer matches the
     record: first released batch reprocesses (digest-skip),
     the next stat-skips *)
  let _released = batch () in
  check "lock released stat-skip again"
    (reason1 (batch ()) = "stat-skip");
  (* ---- batch_state corruption: records ignored ---- *)
  write state_path "garbage\tline\n\x00\x01 not a record\n";
  let r_state = batch () in
  check "state corrupt reprocesses"
    (match r_state with
     | [ r ] -> r.Def_cache.br_stats <> None
     | _ -> false);
  check "state corrupt = whole bytes"
    (read out = full_obj asm_src_v1);
  check "state corrupt recovers stat-skip"
    (reason1 (batch ()) = "stat-skip");
  (* ---- meta corruption: recompute, reason marked ---- *)
  let store = Def_cache.Duck_store.open_store dir in
  Def_cache.Duck_store.set_meta store
    [ ("asm_manifest5:ba", "garbage!!");
      ("asm_layout:ba", "garbage!!") ];
  Def_cache.Duck_store.close store;
  write (Filename.concat dir "a.sa") asm_src_v2;
  let r_meta = batch () in
  check "meta corrupt reason marked"
    (contains (reason1 r_meta) "meta-corrupt");
  check "meta corrupt = whole bytes"
    (read out = full_obj asm_src_v2);
  check "meta corrupt recovers stat-skip"
    (reason1 (batch ()) = "stat-skip");
  (* ---- duck store corruption: whole + quarantine + reseed ---- *)
  write duck_path "not a duck database at all, truncated";
  write (Filename.concat dir "a.sa") asm_src_v1;
  let r_duck = batch () in
  check "duck corrupt whole reason"
    (reason1 r_duck = "store-corrupt-whole");
  check "duck corrupt = whole bytes"
    (read out = full_obj asm_src_v1);
  check "duck corrupt quarantined"
    (Array.exists
       (fun n -> contains n "defcache.duck.corrupt-")
       (Sys.readdir dir));
  let r_reseed = batch () in
  check "duck corrupt next batch re-seeds"
    (match r_reseed with
     | [ r ] ->
         r.Def_cache.br_stats <> None
         && r.Def_cache.br_reason <> "store-corrupt-whole"
     | _ -> false);
  check "duck corrupt then stat-skip"
    (reason1 (batch ()) = "stat-skip");
  (* ---- file store corruption: same degrade ---- *)
  let (fdir, fsrc, fout, fbatch) =
    setup "file" (module Def_cache.File_store)
  in
  let _seed = fbatch () in
  check "file seed stat-skip" (reason1 (fbatch ()) = "stat-skip");
  write (Filename.concat fdir "defcache.marshal") "garbage marshal";
  write fsrc asm_src_v2;
  let r_file = fbatch () in
  check "file corrupt whole reason"
    (reason1 r_file = "store-corrupt-whole");
  check "file corrupt = whole bytes"
    (read fout = full_obj asm_src_v2);
  let _reseed = fbatch () in
  check "file corrupt then stat-skip"
    (reason1 (fbatch ()) = "stat-skip");
  Unix.putenv "SA_IMM32_MOV" "0";
  Unix.putenv "SA_PANIC_STUB" "0"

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
  run_lock_corrupt_probe ();
  Printf.printf "def_cache_test: %d passed; %d failed\n%!" !passed !failed;
  exit (if !failed = 0 then 0 else 1)
