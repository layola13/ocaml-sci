(* SA -> WASM cluster 1 tests (Sunny, 2026-12-26).
   Emit integer-scalar functions, run them under Node
   WebAssembly, byte-compare results.  Unsupported shapes
   must fail loudly. *)

let passed = ref 0
let failed = ref 0

let report name ok detail =
  if ok then begin incr passed; Printf.printf "ok   %s\n%!" name end
  else begin incr failed; Printf.printf "FAIL %s  (%s)\n%!" name detail end

let write_file path contents =
  let oc = open_out_bin path in
  output_string oc contents;
  close_out oc

let run_node wasm js =
  let dir = Filename.temp_file "sa-wasm-test" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o755;
  let wpath = Filename.concat dir "prog.wasm" in
  let jpath = Filename.concat dir "run.cjs" in
  write_file wpath wasm;
  write_file jpath
    ("const fs=require('fs');\n"
     ^ "WebAssembly.instantiate(fs.readFileSync(process.argv[2]))"
     ^ ".then(({instance})=>{const e=instance.exports;\n" ^ js
     ^ "\n}).catch(err=>{console.error(String(err));process.exit(1)});\n");
  let cmd =
    Printf.sprintf "node %s %s" (Filename.quote jpath) (Filename.quote wpath)
  in
  let ic = Unix.open_process_in cmd in
  let out = Buffer.create 64 in
  (try while true do Buffer.add_channel out ic 64 done
   with End_of_file -> ());
  let status = Unix.close_process_in ic in
  (status, String.trim (Buffer.contents out))

let check_run name src js want =
  match
    (try Ok (Emit_wasm.emit_wasm (Flattener.parse_string src))
     with e -> Error (Printexc.to_string e))
  with
  | Error msg -> report name false ("emit: " ^ msg)
  | Ok wasm ->
      if String.length wasm < 8 || String.sub wasm 0 4 <> "\x00asm" then
        report name false "bad magic"
      else
        let status, out = run_node wasm js in
        report name (status = Unix.WEXITED 0 && out = want)
          (Printf.sprintf "out=%S want=%S" out want)

let check_trap name src js =
  match
    (try Ok (Emit_wasm.emit_wasm (Flattener.parse_string src))
     with e -> Error (Printexc.to_string e))
  with
  | Error msg -> report name false ("emit: " ^ msg)
  | Ok wasm ->
      let status, _ = run_node wasm js in
      report name (status <> Unix.WEXITED 0) "no trap"

let check_err name src =
  match
    (try ignore (Emit_wasm.emit_wasm (Flattener.parse_string src)); `Ok
     with Emit_wasm.Emit_error _ -> `Err | e -> `Other (Printexc.to_string e))
  with
  | `Err -> report name true ""
  | `Ok -> report name false "emitted, want Emit_error"
  | `Other msg -> report name false ("wrong exception: " ^ msg)

let run_node_imports wasm imports_js js =
  let dir = Filename.temp_file "sa-wasm-test" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o755;
  let wpath = Filename.concat dir "prog.wasm" in
  let jpath = Filename.concat dir "run.cjs" in
  write_file wpath wasm;
  write_file jpath
    ("const fs=require('fs');\n"
     ^ "WebAssembly.instantiate(fs.readFileSync(process.argv[2]),"
     ^ imports_js ^ ")"
     ^ ".then(({instance})=>{const e=instance.exports;\n" ^ js
     ^ "\n}).catch(err=>{console.error(String(err));process.exit(1)});\n");
  let cmd =
    Printf.sprintf "node %s %s" (Filename.quote jpath) (Filename.quote wpath)
  in
  let ic = Unix.open_process_in cmd in
  let out = Buffer.create 64 in
  (try while true do Buffer.add_channel out ic 64 done
   with End_of_file -> ());
  let status = Unix.close_process_in ic in
  (status, String.trim (Buffer.contents out))

let check_imports name src imports_js js want =
  match
    (try Ok (Emit_wasm.emit_wasm (Flattener.parse_string src))
     with e -> Error (Printexc.to_string e))
  with
  | Error msg -> report name false ("emit: " ^ msg)
  | Ok wasm ->
      let status, out = run_node_imports wasm imports_js js in
      report name (status = Unix.WEXITED 0 && out = want)
        (Printf.sprintf "out=%S want=%S" out want)

let check_link_fail name src imports_js =
  match
    (try Ok (Emit_wasm.emit_wasm (Flattener.parse_string src))
     with e -> Error (Printexc.to_string e))
  with
  | Error msg -> report name false ("emit: " ^ msg)
  | Ok wasm ->
      let status, _ = run_node_imports wasm imports_js "console.log('linked')" in
      report name (status <> Unix.WEXITED 0) "linked, want LinkError"

let run_node_glue src js =
  let m = Flattener.parse_string src in
  let wasm = Emit_wasm.emit_wasm m in
  let glue = Emit_wasm.emit_glue m in
  let dir = Filename.temp_file "sa-wasm-glue" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o755;
  let wpath = Filename.concat dir "prog.wasm" in
  write_file wpath wasm;
  write_file (Filename.concat dir "glue.mjs") glue;
  (match Emit_wasm.emit_authfs_chunk m with
   | Some chunk ->
       write_file (Filename.concat dir "sa-authfs.mjs") chunk
   | None -> ());
  let jpath = Filename.concat dir "run.mjs" in
  write_file jpath
    ("import fs from 'fs';\n"
     ^ "import {instantiateSaWasm,requiredCapabilities,externImports,closureTargets}"
     ^ " from './glue.mjs';\n"
     ^ "const bytes=fs.readFileSync(process.argv[2]);\n" ^ js ^ "\n");
  let cmd =
    Printf.sprintf "node %s %s" (Filename.quote jpath) (Filename.quote wpath)
  in
  let ic = Unix.open_process_in cmd in
  let out = Buffer.create 64 in
  (try while true do Buffer.add_channel out ic 64 done
   with End_of_file -> ());
  let status = Unix.close_process_in ic in
  (status, String.trim (Buffer.contents out))

let check_glue name src js want =
  match (try Ok (run_node_glue src js)
         with e -> Error (Printexc.to_string e)) with
  | Error msg -> report name false ("emit: " ^ msg)
  | Ok (status, out) ->
      report name (status = Unix.WEXITED 0 && out = want)
        (Printf.sprintf "out=%S want=%S" out want)


(* cluster 4 shrink A/B: emit stages 0..4, run each under
   Node with the same imports, outputs must be identical;
   sizes must not grow, and stages in [strict] must shrink
   versus the previous stage. *)
let check_shrink name src imports_js js want strict =
  match
    (try
       let m = Flattener.parse_string src in
       Ok (List.init 5 (fun stage -> Emit_wasm.emit_wasm_stage stage m))
     with e -> Error (Printexc.to_string e))
  with
  | Error msg -> report name false ("emit: " ^ msg)
  | Ok wasms ->
      let sizes = List.map String.length wasms in
      Printf.printf "     %s sizes %s\n%!" name
        (String.concat "->" (List.map string_of_int sizes));
      let outs =
        List.map (fun wasm -> run_node_imports wasm imports_js js) wasms in
      let outs_ok =
        List.for_all (fun (status, out) ->
            status = Unix.WEXITED 0 && out = want) outs in
      let rec mono = function
        | a :: (b :: _ as rest) -> b <= a && mono rest
        | _ -> true in
      let strict_ok =
        List.for_all (fun stage ->
            List.nth sizes stage < List.nth sizes (stage - 1)) strict in
      report name (outs_ok && mono sizes && strict_ok)
        (Printf.sprintf "sizes=%s outs=%s"
           (String.concat "," (List.map string_of_int sizes))
           (String.concat "|" (List.map snd outs)))

let () =
  check_run "add i64"
    "@add(a: i64, b: i64) -> i64:\nL_ENTRY:\n    s = add a, b\n    return s\n"
    "console.log(e.add(40n,2n).toString())" "42";
  check_run "mul/sub/neg i64"
    "@f(a: i64) -> i64:\nL_ENTRY:\n    m = mul a, 3\n    d = sub m, 1\n    n = neg d\n    return n\n"
    "console.log(e.f(10n).toString())" "-29";
  check_run "compare i32"
    "@lt(a: i64, b: i64) -> i32:\nL_ENTRY:\n    c = slt a, b\n    return c\n"
    "console.log(e.lt(1n,2n)+','+e.lt(2n,1n))" "1,0";
  check_run "direct call"
    ("@dbl(a: i64) -> i64:\nL_ENTRY:\n    s = add a, a\n    return s\n"
     ^ "@quad(a: i64) -> i64:\nL_ENTRY:\n    t = call @dbl(a)\n"
     ^ "    r = call @dbl(t)\n    return r\n")
    "console.log(e.quad(21n).toString())" "84";
  check_run "i32 params"
    "@add32(a: i32, b: i32) -> i32:\nL_ENTRY:\n    s = add a, b\n    return s\n"
    "console.log(e.add32(40,2))" "42";
  check_imports "extern import call"
    ("@extern host_add(a: i64, b: i64) -> i64\n"
     ^ "@f(a: i64) -> i64:\nL_ENTRY:\n    r = call @host_add(a, 40)\n    return r\n")
    "{sa:{host_add:(a,b)=>a+b}}"
    "console.log(e.f(2n).toString())" "42";
  check_link_fail "extern missing host link fails loud"
    ("@extern host_add(a: i64, b: i64) -> i64\n"
     ^ "@f(a: i64) -> i64:\nL_ENTRY:\n    r = call @host_add(a, 40)\n    return r\n")
    "{}";
  (* cluster 2: linear memory.  Word = i64 (tagged int
     unchanged); ptr = i64 register holding a zero-extended
     i32 linear-memory offset; null = 0; heap bump from 1024,
     8-aligned, zero-filled, grows on demand. *)
  check_run "alloc/store/load i64"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 16\n"
     ^ "    store p+0, 42 as i64\n    store p+8, 7 as i64\n"
     ^ "    a = load p+0 as i64\n    b = load p+8 as i64\n"
     ^ "    s = add a, b\n    return s\n")
    "console.log(e.f().toString())" "49";
  check_run "alloc zero-filled + distinct"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 8\n    q = alloc 8\n"
     ^ "    store p+0, 5 as i64\n    a = load q+0 as i64\n"
     ^ "    d = sub q, p\n    s = add a, d\n    return s\n")
    (* stride 24 = 8 header + 16 minimum heap block *)
    "console.log(e.f().toString())" "24";
  check_run "widths sign/zero extend"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, -1 as i8\n    a = load p+0 as i8\n"
     ^ "    b = load p+0 as u8\n    s = add a, b\n    return s\n")
    "console.log(e.f().toString())" "254";
  check_run "ptr store/load + ptr_add"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 16\n    q = alloc 8\n"
     ^ "    store q+0, 99 as i64\n    store p+0, q as ptr\n"
     ^ "    r = load p+0 as ptr\n    v = load r+0 as i64\n"
     ^ "    p2 = ptr_add p, 8\n    store p2+0, 1 as i64\n"
     ^ "    w = load p+8 as i64\n    s = add v, w\n    return s\n")
    "console.log(e.f().toString())" "100";
  check_run "memset/memcpy"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 16\n    q = alloc 16\n"
     ^ "    memset p, 65, 4\n    memcpy q, p, 4\n"
     ^ "    a = load q+3 as u8\n    return a\n")
    "console.log(e.f().toString())" "65";
  check_run "grow past one page"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 200000\n"
     ^ "    q = ptr_add p, 199992\n    store q+0, 1234 as i64\n"
     ^ "    v = load q+0 as i64\n    return v\n")
    "console.log(e.f().toString())" "1234";
  check_trap "ptr_add negative traps"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    q = ptr_add p, -4096\n    return q\n")
    "e.f()";
  check_trap "ptr_add huge traps"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    q = ptr_add p, 5000000000\n    return q\n")
    "e.f()";
  check_trap "huge alloc traps"
    "@f() -> i64:\nL_ENTRY:\n    p = alloc 5000000000\n    return p\n"
    "e.f()";
  check_trap "memcpy overflow traps"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 16\n    q = alloc 16\n"
     ^ "    memcpy q, p, 5000000000\n    return 0\n")
    "e.f()";
  check_run "bool/char extension"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, 1 as i1\n    a = load p+0 as i1\n"
     ^ "    store p+1, 128 as u8\n    b = load p+1 as u8\n"
     ^ "    store p+2, 255 as u8\n    c = load p+2 as i8\n"
     ^ "    s = add a, b\n    t = add s, c\n    return t\n")
    "console.log(e.f().toString())" "128";
  check_run "alloc release reuse pages bounded"
    (let buf = Buffer.create 4096 in
     Buffer.add_string buf "@f() -> i64:\nL_ENTRY:\n";
     for i = 0 to 49 do
       Buffer.add_string buf
         (Printf.sprintf "    p%d = alloc 4096\n    !p%d\n" i i)
     done;
     Buffer.add_string buf "    return 0\n";
     Buffer.contents buf)
    (* 50x alloc 4096 + release reuses one block: one page *)
    "e.f();console.log(e.memory.buffer.byteLength)" "65536";
  (* browser caliber (BEAR six nails): no WASI assumed,
     memory exported as "memory", non-shared; JS glue only
     marshals.  Verified via Node V8 WebAssembly +
     instantiateStreaming(Response) as browser-equivalent
     instantiation; real-browser engine run still owed and
     disclosed.  Grow invalidates buffer: glue re-acquires. *)
  check_run "browser streaming+grow buffer reacquire"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 200000\n"
     ^ "    store p+0, 77 as i64\n    v = load p+0 as i64\n"
     ^ "    return v\n")
    ("const before=e.memory.buffer.byteLength;"
     ^ "const r=e.f();const after=e.memory.buffer.byteLength;"
     ^ "const view=new DataView(e.memory.buffer);"
     ^ "console.log(before+','+after+','+r.toString()+','"
     ^ "+view.getBigInt64(1224,true).toString())")
    "65536,262144,77,77";
  check_run "bigint untag large"
    ("@f(a: i64) -> i64:\nL_ENTRY:\n    s = add a, 1\n"
     ^ "    return s\n")
    "console.log(((e.f(9007199254740993n*2n+1n)-1n)/2n).toString())"
    "9007199254740993";
  check_run "float load/store/arith"
    ("@f(a: f64) -> f64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, a as f64\n    v = load p+0 as f64\n"
     ^ "    w = fadd v, v\n    return w\n")
    "console.log(e.f(1.25))" "2.5";
  check_run "atomic load/store/rmw/cmpxchg/fence"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 16\n"
     ^ "    atomic_store p+0, 40 as i64 seq_cst\n"
     ^ "    a = atomic_rmw_add p+0, 2 seq_cst\n"
     ^ "    b = atomic_load p+0 as i64 acquire\n"
     ^ "    old, okv = cmpxchg p+0, 42, 100 seq_cst acquire\n"
     ^ "    old2, ok2 = cmpxchg p+0, 42, 7 seq_cst acquire\n"
     ^ "    c = atomic_load p+0 as i64 seq_cst\n"
     ^ "    atomic_store p+8, -1 as i8 release\n"
     ^ "    d = atomic_load p+8 as i8 acquire\n"
     ^ "    e = atomic_rmw_min p+8, 5 as i8 seq_cst\n"
     ^ "    fence seq_cst\n"
     ^ "    s = add a, b\n    t = add s, c\n"
     ^ "    u = add t, old\n    v = add u, old2\n"
     ^ "    w = add v, d\n    x = add w, e\n"
     ^ "    y = add x, okv\n    z = add y, ok2\n"
     ^ "    return z\n")
    "console.log(e.f().toString())" "323";
  check_trap "atomic forged base traps"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = atomic_load p+0 as i64 seq_cst\n    return v\n")
    "e.f(4294968320n)";
  (* base range nail (BEAR review item 1): forged ptr outside
     [0, 2^32) must trap, never i32.wrap-alias a valid address.
     1024 is the first heap address; +/-2^32 aliases it. *)
  check_trap "load forged base +2^32 traps"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n    v = load p+0 as i64\n"
     ^ "    return v\n")
    "e.f(4294968320n)";
  check_trap "store forged base +2^32 traps"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n    store p+0, 1 as i64\n"
     ^ "    return 0\n")
    "e.f(4294968320n)";
  check_trap "load forged base -2^32 traps"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n    v = load p+0 as i64\n"
     ^ "    return v\n")
    "e.f(-4294966272n)";
  check_trap "store forged base -2^32 traps"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n    store p+0, 1 as i64\n"
     ^ "    return 0\n")
    "e.f(-4294966272n)";
  check_trap "memcpy forged dst +2^32 traps"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n    q = alloc 16\n"
     ^ "    memcpy p, q, 0\n    return 0\n")
    "e.f(4294968320n)";

  (* cluster 3: control flow dispatch, exn flag, statics *)
  check_run "loop sum 1..100"
    ("@f() -> i64:\nL_ENTRY:\n    i = 1\n    acc = 0\n"
     ^ "L_LOOP:\n    done = sgt i, 100\n    br done -> L_DONE, L_BODY\n"
     ^ "L_BODY:\n    acc = add acc, i\n    i = add i, 1\n    jmp L_LOOP\n"
     ^ "L_DONE:\n    return acc\n")
    "console.log(e.f().toString())" "5050";
  check_run "br if/else i64 cond"
    ("@f(a: i64) -> i64:\nL_ENTRY:\n    br a -> L_Y, L_N\n"
     ^ "L_Y:\n    return 1\nL_N:\n    return 2\n")
    "console.log(e.f(5n)+','+e.f(0n))" "1,2";
  check_run "switch chain void branches"
    ("@sink(a: i64) -> void:\nL_ENTRY:\n    return\n"
     ^ "@f(a: i64) -> i64:\nL_ENTRY:\n    c0 = eq a, 0\n"
     ^ "    br c0 -> L_0, L_C1\n"
     ^ "L_C1:\n    c1 = eq a, 1\n    br c1 -> L_1, L_D\n"
     ^ "L_0:\n    call @sink(a)\n    return 10\n"
     ^ "L_1:\n    call @sink(a)\n    return 11\n"
     ^ "L_D:\n    return 99\n")
    "console.log(e.f(0n)+','+e.f(1n)+','+e.f(7n))" "10,11,99";
  check_run "br_null"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n    br_null p -> L_NULL, L_OK\n"
     ^ "L_NULL:\n    return 0\nL_OK:\n    v = load p+0 as i64\n    return v\n")
    ("console.log(e.f(0n).toString());"
     ^ "new DataView(e.memory.buffer).setBigInt64(2048,33n,true);"
     ^ "console.log(e.f(2048n).toString())") "0\n33";
  check_run "nested loops"
    ("@f() -> i64:\nL_ENTRY:\n    i = 0\n    acc = 0\n"
     ^ "L_OUT:\n    od = sge i, 10\n    br od -> L_DONE, L_IN0\n"
     ^ "L_IN0:\n    j = 0\n"
     ^ "L_IN:\n    id = sge j, 10\n    br id -> L_NEXT, L_BODY\n"
     ^ "L_BODY:\n    acc = add acc, 1\n    j = add j, 1\n    jmp L_IN\n"
     ^ "L_NEXT:\n    i = add i, 1\n    jmp L_OUT\n"
     ^ "L_DONE:\n    return acc\n")
    "console.log(e.f().toString())" "100";
  check_err "jump undefined label loud"
    "@f() -> i64:\nL_ENTRY:\n    jmp L_NOPE\n";
  check_run "panic sets exn flag+code"
    "@f() -> i64:\nL_ENTRY:\n    panic(1701)\n"
    ("try{e.f();console.log('notrap')}catch(err){"
     ^ "console.log(e.sa_exn_flag.value+','+e.sa_exn_code.value)}")
    "1,1701";
  check_run "wasm trap leaves exn flag 0"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n    v = load p+0 as i64\n"
     ^ "    return v\n")
    ("try{e.f(4294968320n);console.log('notrap')}catch(err){"
     ^ "console.log(e.sa_exn_flag.value)}")
    "0";
  check_run "panic_msg ptr+len"
    ("@const MSG = utf8:\"boom\\n\"\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    panic_msg(42, &MSG, 5)\n")
    ("try{e.f()}catch(err){const p=Number(e.sa_exn_msg_ptr.value);"
     ^ "const l=Number(e.sa_exn_msg_len.value);"
     ^ "const bytes=new Uint8Array(e.memory.buffer,p,l);"
     ^ "console.log(e.sa_exn_code.value+','+new TextDecoder().decode(bytes))}")
    "42,boom";
  check_run "fallible try success"
    ("@g(a: i64) -> i64!:\nL_ENTRY:\n    return a\n"
     ^ "@f() -> i64!:\nL_ENTRY:\n    r = call @g(41)\n"
     ^ "    v = ? r\n    s = add v, 1\n    return s\n")
    "console.log(e.f().join(','))" "0,42";
  check_run "fallible early_return propagates"
    ("@g() -> i64!:\nL_ENTRY:\n    early_return\n"
     ^ "@f() -> i64!:\nL_ENTRY:\n    r = call @g()\n"
     ^ "    v = ? r\n    return v\n")
    "console.log(e.f().join(','))" "1,0";
  check_run "static string bytes + heap after statics"
    ("@const MSG = utf8:\"hello\"\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    p = &MSG\n"
     ^ "    a = load p+0 as u8\n    b = load p+4 as u8\n"
     ^ "    q = alloc 8\n    d = sub q, p\n"
     ^ "    s = add a, b\n    t = add s, d\n    return t\n")
    (* heap after MSG + 192B mem-helper state const (size-class buckets) *)
    "console.log(e.f().toString())" "423";
  check_run "large static const heap disjoint"
    (let big = String.make 5000 'A' in
     "@const BIG = utf8:\"" ^ big ^ "\"\n"
     ^ "@const TAIL = utf8:\"Z\"\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    p = &TAIL\n"
     ^ "    a = load p+0 as u8\n    q = alloc 8\n"
     ^ "    store q+0, 7 as i64\n    v = load q+0 as i64\n"
     ^ "    b = load p+0 as u8\n    s = add a, b\n"
     ^ "    t = add s, v\n    return t\n")
    "console.log(e.f().toString())" "187";

  (* cluster 3b: extern capability imports + glue *)
  check_imports "cap_fs extern module granted"
    ("@extern sa_fs_read(fd: i64) -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    r = call @sa_fs_read(3)\n    return r\n")
    "{sa_cap_fs:{sa_fs_read:(fd)=>fd*10n}}"
    "console.log(e.f().toString())" "30";
  check_link_fail "cap_fs extern ungranted link fails loud"
    ("@extern sa_fs_read(fd: i64) -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    r = call @sa_fs_read(3)\n    return r\n")
    "{sa:{sa_fs_read:(fd)=>fd}}";
  check_imports "cap_net extern module granted"
    ("@extern sa_net_send(fd: i64) -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    r = call @sa_net_send(2)\n    return r\n")
    "{sa_cap_net:{sa_net_send:(fd)=>fd+5n}}"
    "console.log(e.f().toString())" "7";
  check_run "uncalled extern not imported"
    ("@extern sa_fs_read(fd: i64) -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    return 9\n")
    "console.log(e.f().toString())" "9";
  check_imports "extern fallible multi-value"
    ("@extern host_maybe(a: i64) -> i64!\n"
     ^ "@f() -> i64!:\nL_ENTRY:\n    r = call @host_maybe(41)\n"
     ^ "    v = ? r\n    s = add v, 1\n    return s\n")
    "{sa:{host_maybe:(a)=>[0n,a]}}"
    "console.log(e.f().join(','))" "0,42";
  check_glue "glue grant+string utf8+bigint untag"
    ("@const MSG = utf8:\"h\\xc3\\xa9llo\"\n"
     ^ "@extern sa_log(p: ptr, len: u64) -> void\n"
     ^ "@extern sa_fs_size() -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    call @sa_log(&MSG, 6)\n"
     ^ "    r = call @sa_fs_size()\n    return r\n")
    ("let api,captured='';"
     ^ "api=await instantiateSaWasm(bytes,"
     ^ "{sa_log:(p,l)=>{captured=api.readString(p,l)},"
     ^ "sa_fs_size:()=>9007199254740993n*2n+1n},['cap_fs']);"
     ^ "const r=api.instance.exports.f();"
     ^ "console.log(requiredCapabilities.join('+')+','+captured+','"
     ^ "+api.untagInt(r).toString())")
    "cap_fs,h\xc3\xa9llo,9007199254740993";
  check_glue "glue ungranted capability loud"
    ("@extern sa_fs_size() -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    r = call @sa_fs_size()\n    return r\n")
    ("try{await instantiateSaWasm(bytes,{sa_fs_size:()=>1n},[]);"
     ^ "console.log('linked')}catch(e){console.log(e.message)}")
    "sa-wasm: capability not granted: cap_fs";
  check_glue "glue missing host loud no stub"
    ("@extern host_add(a: i64) -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    r = call @host_add(1)\n    return r\n")
    ("try{await instantiateSaWasm(bytes,{},[]);"
     ^ "console.log('linked')}catch(e){console.log(e.message)}")
    "sa-wasm: missing host extern: host_add";
  check_glue "glue host throw is JS throw class"
    ("@extern host_boom() -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    r = call @host_boom()\n    return r\n")
    ("const api=await instantiateSaWasm(bytes,"
     ^ "{host_boom:()=>{throw new Error('kaput')}},[]);"
     ^ "try{api.instance.exports.f();console.log('nothrow')}"
     ^ "catch(e){console.log(e.message+','"
     ^ "+api.instance.exports.sa_exn_flag.value)}")
    "sa extern host_boom threw: kaput,0";

  (* cluster 4: shrink, BEAR order, each step A/B+differential *)
  check_shrink "shrink1 reachable prunes dead fn/const/extern"
    ("@const DEAD = utf8:\"dead-dead-dead-dead-dead-dead-dead-dead\"\n"
     ^ "@extern sa_fs_read(fd: i64) -> i64\n"
     ^ "@used(a: i64) -> i64:\nL_ENTRY:\n    s = add a, 1\n    return s\n"
     ^ "@dead(a: i64) -> i64:\nL_ENTRY:\n    x = mul a, 12345\n"
     ^ "    y = add x, 6789\n    z = mul y, 3\n"
     ^ "    r = call @sa_fs_read(z)\n    return r\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    r = call @used(41)\n    return r\n")
    "{sa_cap_fs:{sa_fs_read:(x)=>x}}"
    "console.log(e.main().toString())" "42" [1];
  check_shrink "shrink2 dedup equivalent, cap-different externs kept"
    ("@extern sa_fs_read(fd: i64) -> i64\n"
     ^ "@extern sa_net_send(fd: i64) -> i64\n"
     ^ "@dup_a(a: i64) -> i64:\nL_ENTRY:\n    x = mul a, 3\n"
     ^ "    y = add x, 5\n    return y\n"
     ^ "@dup_b(q: i64) -> i64:\nL_ENTRY:\n    m = mul q, 3\n"
     ^ "    n = add m, 5\n    return n\n"
     ^ "@via_fs(a: i64) -> i64:\nL_ENTRY:\n"
     ^ "    r = call @sa_fs_read(a)\n    return r\n"
     ^ "@via_net(a: i64) -> i64:\nL_ENTRY:\n"
     ^ "    r = call @sa_net_send(a)\n    return r\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    a = call @dup_a(10)\n"
     ^ "    b = call @dup_b(10)\n    c = call @via_fs(1)\n"
     ^ "    d = call @via_net(2)\n    s = add a, b\n"
     ^ "    t = add s, c\n    u = add t, d\n    return u\n")
    "{sa_cap_fs:{sa_fs_read:(x)=>x+100n},sa_cap_net:{sa_net_send:(x)=>x+200n}}"
    "console.log(e.main().toString())" "373" [2];
  check_shrink "shrink2 exported duplicate keeps alias"
    ("@export dup_a(a: i64) -> i64:\nL_ENTRY:\n    x = mul a, 7\n"
     ^ "    y = add x, 1\n    return y\n"
     ^ "@export dup_b(q: i64) -> i64:\nL_ENTRY:\n    m = mul q, 7\n"
     ^ "    n = add m, 1\n    return n\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    return 0\n")
    "{}"
    "console.log(e.dup_a(6n).toString()+','+e.dup_b(6n).toString())"
    "43,43" [2];
  check_shrink "shrink3 single-use inline"
    ("@leaf(a: i64) -> i64:\nL_ENTRY:\n    s = add a, a\n    return s\n"
     ^ "@wrap(a: i64) -> i64:\nL_ENTRY:\n    x = call @leaf(a)\n"
     ^ "    y = call @leaf(x)\n    s = add y, 2\n    return s\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    r = call @wrap(10)\n    return r\n")
    "{}" "console.log(e.main().toString())" "42" [3];
  check_shrink "shrink4 recheck dead assign orphans const"
    ("@const MSG = utf8:\"orphan-orphan-orphan-orphan-orphan-orphan\"\n"
     ^ "@wrap(a: i64) -> i64:\nL_ENTRY:\n    p = &MSG\n"
     ^ "    s = add a, 2\n    return s\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    r = call @wrap(40)\n    return r\n")
    "{}" "console.log(e.main().toString())" "42" [3; 4];
  check_shrink "shrink library no-root keeps exports"
    ("@dup_a(a: i64) -> i64:\nL_ENTRY:\n    s = add a, 1\n    return s\n"
     ^ "@unused(a: i64) -> i64:\nL_ENTRY:\n    s = add a, 2\n    return s\n")
    "{}"
    "console.log(e.dup_a(1n).toString()+','+e.unused(1n).toString())"
    "2,3" [];
  (* compile-memory slim: Dce structured body scan replaces the
     raw-line token net (raw text no longer retained).  A helper
     referenced only through forms the old structured match did
     not model must stay live; an unreferenced one still dies. *)
  let dce_is_dead src fname =
    let m = Flattener.parse_string src in
    let r = Dce.analyze m Dce.Full in
    List.exists
      (fun s -> s.Syntax.fname = fname
                && Hashtbl.mem r.Dce.dead_fids s.Syntax.fid)
      m.Syntax.sigs
  in
  let dce_live name src fname =
    report name (not (dce_is_dead src fname)) (fname ^ " pruned, want live")
  in
  let dce_dead name src fname =
    report name (dce_is_dead src fname) (fname ^ " live, want pruned")
  in
  dce_live "slim dce borrow-only ref keeps helper"
    ("@helper(x: i64) -> i64:\nL_ENTRY:\n    return x\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    p = borrow helper\n"
     ^ "    return 42\n")
    "helper";
  dce_live "slim dce text-dispatch token keeps helper"
    ("@helper(x: i64) -> i64:\nL_ENTRY:\n    return x\n"
     ^ "@main() -> i64:\nL_ENTRY:\n"
     ^ "    s = \"dispatch helper please\"\n    return 42\n")
    "helper";
  dce_dead "slim dce unreferenced helper still pruned"
    ("@helper(x: i64) -> i64:\nL_ENTRY:\n    return x\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    return 42\n")
    "helper";
  (* cluster 5: ADT/closure layout, memory maximum, arena *)
  check_run "vtable call_indirect closure object"
    ("@const VT = vtable { call = @dbl }\n"
     ^ "@dbl(&self: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = load self+0 as i64\n    r = add v, v\n    return r\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    slot = alloc 16\n"
     ^ "    store slot+0, 21 as i64\n    store slot+8, &VT as ptr\n"
     ^ "    fnp = load slot+8 as ptr\n    fn = load fnp+0 as ptr\n"
     ^ "    cellp = ptr_add slot, 0\n"
     ^ "    v = call_indirect fn(&cellp)\n    return v\n")
    "console.log(e.main().toString())" "42";
  check_run "adt tag word + payload inline match"
    ("@f() -> i64:\nL_ENTRY:\n    o = alloc 24\n"
     ^ "    store o+0, 288230376151711746 as i64\n"
     ^ "    store o+8, 40 as i64\n    store o+16, 2 as i64\n"
     ^ "    tag = load o+0 as i64\n"
     ^ "    kind = shr tag, 56\n    ctor = and tag, 72057594037927935\n"
     ^ "    k4 = eq kind, 4\n    br k4 -> L_K, L_NO\n"
     ^ "L_K:\n    c2 = eq ctor, 2\n    br c2 -> L_Y, L_NO\n"
     ^ "L_Y:\n    a = load o+8 as i64\n    b = load o+16 as i64\n"
     ^ "    s = add a, b\n    return s\n"
     ^ "L_NO:\n    return 0\n")
    "console.log(e.f().toString())" "42";
  check_run "array layout len/cap/elems sum"
    ("@f() -> i64:\nL_ENTRY:\n    a = alloc 56\n"
     ^ "    store a+0, 5 as i64\n    store a+8, 5 as i64\n"
     ^ "    store a+16, 1 as i64\n    store a+24, 2 as i64\n"
     ^ "    store a+32, 3 as i64\n    store a+40, 4 as i64\n"
     ^ "    store a+48, 5 as i64\n"
     ^ "    len = load a+0 as i64\n    i = 0\n    acc = 0\n"
     ^ "L_LOOP:\n    done = sge i, len\n    br done -> L_DONE, L_BODY\n"
     ^ "L_BODY:\n    off = mul i, 8\n    base = ptr_add a, 16\n"
     ^ "    ep = ptr_add base, off\n    v = load ep+0 as i64\n"
     ^ "    acc = add acc, v\n    i = add i, 1\n    jmp L_LOOP\n"
     ^ "L_DONE:\n    return acc\n")
    "console.log(e.f().toString())" "15";
  check_run "struct const packed static"
    ("@const S = struct { a: 4 = utf8:\"wxyz\", b: 4 = utf8:\"ABCD\" }\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    p = &S\n"
     ^ "    a = load p+0 as u8\n    b = load p+4 as u8\n"
     ^ "    s = add a, b\n    return s\n")
    "console.log(e.f().toString())" "184";
  check_trap "forged closure code_index traps"
    ("@export dbl(&self: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = load self+0 as i64\n    return v\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    c = alloc 16\n"
     ^ "    store c+0, 9999 as i64\n    store c+8, 0 as i64\n"
     ^ "    v = call_indirect c(&c)\n    return v\n")
    "e.main()";
  check_trap "forged closure ptr +2^32 traps"
    ("@dbl(&self: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = load self+0 as i64\n    return v\n"
     ^ "@main(p: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = call_indirect p(&p)\n    return v\n")
    "e.main(4294968320n)";
  check_err "call_indirect ambiguous signature loud"
    ("@export a(x: i32) -> i64:\nL_ENTRY:\n    return x\n"
     ^ "@export b(x: i64) -> i64:\nL_ENTRY:\n    return x\n"
     ^ "@main(p: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = call_indirect p(41)\n    return v\n");
  check_run "memory maximum 16384 pages declared"
    "@f() -> i64:\nL_ENTRY:\n    return 0\n"
    ("let over;try{over=e.memory.grow(16384)}catch(err){over='throw'}"
     ^ "console.log(over+','+e.memory.grow(1)+','"
     ^ "+e.memory.buffer.byteLength)") "throw,1,131072";
  check_glue "glue makeClosure captures + arena checkpoint"
    ("@addcap(&self: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    n = load self+8 as i64\n    a = load self+16 as i64\n"
     ^ "    b = load self+24 as i64\n    s = add a, b\n"
     ^ "    t = add s, n\n    return t\n"
     ^ "@apply(f: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = call_indirect f(&f)\n    return v\n"
     ^ "@alloc8() -> i64:\nL_ENTRY:\n    p = alloc 8\n    return p\n")
    ("const api=await instantiateSaWasm(bytes,{},[]);"
     ^ "const c=api.makeClosure('addcap',[40n,0n]);"
     ^ "const r=api.instance.exports.apply(c);"
     ^ "const cp=api.arenaCheckpoint();"
     ^ "const p1=api.instance.exports.alloc8();"
     ^ "api.arenaRestore(cp);"
     ^ "const p2=api.instance.exports.alloc8();"
     ^ "console.log(r.toString()+','+(p1===p2)+','"
     ^ "+(closureTargets.addcap>=0))")
    "42,true,true";
  (* cluster 6: carried_sig narrowing *)
  check_run "call_indirect carried_sig narrows ambiguity"
    ("@export a(x: i64) -> i64:\nL_ENTRY:\n    r = add x, 1\n    return r\n"
     ^ "@export b(x: f64) -> f64:\nL_ENTRY:\n    return x\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    c = alloc 16\n"
     ^ "    store c+0, 0 as i64\n    store c+8, 0 as i64\n"
     ^ "    v = call_indirect c(41) : (i64) -> i64\n    return v\n")
    "console.log(e.main().toString())" "42";
  check_run "call_indirect carried_sig fallible narrows"
    ("@export a(x: i64) -> i64!:\nL_ENTRY:\n    r = add x, 1\n    return r\n"
     ^ "@export b(x: f64) -> f64:\nL_ENTRY:\n    return x\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    c = alloc 16\n"
     ^ "    store c+0, 0 as i64\n    store c+8, 0 as i64\n"
     ^ "    v = call_indirect c(41) : (i64) -> i64!\n    return v\n")
    "console.log(e.main().toString())" "42";
  check_err "call_indirect carried_sig mismatch loud"
    ("@export a(x: i64) -> i64:\nL_ENTRY:\n    return x\n"
     ^ "@main(p: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = call_indirect p(&p) : (i32) -> i32\n    return v\n");
  check_err "call_indirect carried_sig arity mismatch loud"
    ("@export a(x: i64) -> i64:\nL_ENTRY:\n    return x\n"
     ^ "@main(p: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = call_indirect p(&p) : (i64, i64) -> i64\n"
     ^ "    return v\n");
  check_run "stack_alloc exit restore reuses region"
    ("@export f() -> i64:\nL_ENTRY:\n    p = stack_alloc 4096\n"
     ^ "    store p+0, 42 as i64\n    v = load p+0 as i64\n"
     ^ "    return v\n")
    ("const h0=e.sa_heap_ptr.value;const a=e.f();"
     ^ "const h1=e.sa_heap_ptr.value;const b=e.f();"
     ^ "console.log(a+','+b+','+(h0===h1)+','"
     ^ "+(e.sa_heap_ptr.value===h0))")
    "42,42,true,true";
  (* cluster 7: census-driven fixes + try_table form *)
  check_imports "register reused at i32 then i64 widths"
    (("@extern host_code() -> i32\n"
      ^ "@chk(v: i64, want: i64) -> i64:\nL_ENTRY:\n"
      ^ "    c = eq v, want\n    br c -> L_Y, L_N\n"
      ^ "L_Y:\n    !c\n    return 1\nL_N:\n    !c\n    return 0\n"
      ^ "@main() -> i64:\nL_ENTRY:\n"
      ^ "    r = call @host_code()\n"
      ^ "    c = call @chk(r, 7)\n"
      ^ "    r = add r, 35\n"
      ^ "    s = add r, c\n    return s\n"))
    "{sa:{host_code:()=>7}}"
    "console.log(e.main().toString())" "43";
  check_run "assert_pred holds + assume family nop"
    ("@f() -> i64:\nL_ENTRY:\n    x = add 40, 2\n"
     ^ "    assert_pred x lt 100\n"
     ^ "    assume_pred x gt 0 from contract:bounds:1\n"
     ^ "    return x\n")
    "console.log(e.f().toString())" "42";
  check_run "assert_pred failure exn code 191"
    ("@f() -> i64:\nL_ENTRY:\n    x = add 40, 2\n"
     ^ "    assert_pred x lt 10\n    return 0\n")
    ("try{e.f();console.log('notrap')}catch(err){"
     ^ "console.log(e.sa_exn_flag.value+','+e.sa_exn_code.value)}")
    "1,191";
  check_run "float literal f64.const"
    "@f() -> f64:\nL_ENTRY:\n    return 1.5\n"
    "console.log(e.f())" "1.5";
  (* try_table second form: panic throws sa_exn_tag, trap and
     JS host throw stay distinct; exn globals still set *)
  let check_try_table name src imports_js js want =
    match
      (try Ok (Emit_wasm.emit_wasm_try_table
                 (Flattener.parse_string src))
       with e -> Error (Printexc.to_string e))
    with
    | Error msg -> report name false ("emit: " ^ msg)
    | Ok wasm ->
        let status, out = run_node_imports wasm imports_js js in
        report name (status = Unix.WEXITED 0 && out = want)
          (Printf.sprintf "out=%S want=%S" out want)
  in
  check_try_table "try_table panic_msg throws sa_exn_tag"
    ("@const MSG = utf8:\"boom\\n\"\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    panic_msg(42, &MSG, 5)\n")
    "{}"
    ("try{e.f();console.log('nothrow')}catch(err){"
     ^ "const t=e.sa_exn_tag;"
     ^ "console.log((err instanceof WebAssembly.Exception)+','"
     ^ "+err.is(t)+','+err.getArg(t,0)+','+err.getArg(t,2)+','"
     ^ "+e.sa_exn_flag.value+','+e.sa_exn_code.value)}")
    "true,true,42,5,1,42";
  check_try_table "try_table bounds trap is not sa_exn"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n    v = load p+0 as i64\n"
     ^ "    return v\n")
    "{}"
    ("try{e.f(4294968320n);console.log('notrap')}catch(err){"
     ^ "console.log((err instanceof WebAssembly.Exception)+','"
     ^ "+e.sa_exn_flag.value)}")
    "false,0";
  check_try_table "try_table host JS throw is not sa_exn"
    ("@extern host_boom() -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    r = call @host_boom()\n"
     ^ "    return r\n")
    "{sa:{host_boom:()=>{throw new Error('host')}}}"
    ("try{e.f();console.log('nothrow')}catch(err){"
     ^ "console.log((err instanceof WebAssembly.Exception)+','"
     ^ "+err.message+','+e.sa_exn_flag.value)}")
    "false,host,0";
  check_try_table "try_table normal return unchanged"
    "@f() -> i64:\nL_ENTRY:\n    return 42\n"
    "{}"
    "console.log(e.f().toString()+','+e.sa_exn_flag.value)"
    "42,0";
  (* cluster 8: thread/goroutine synchronous runtime.
     Spawn/create runs the entry now (interp model); handles
     are opaque small ints; no host imports for these. *)
  let chk_fn =
    "@chk(v: i64, want: i64) -> i64:\nL_ENTRY:\n"
    ^ "    ok = eq v, want\n    br ok -> L_Y, L_N\n"
    ^ "L_Y:\n    return 1\nL_N:\n    return 0\n" in
  let chk32_fn =
    "@chk32(v: i32, want: i32) -> i64:\nL_ENTRY:\n"
    ^ "    ok = eq v, want\n    br ok -> L_Y, L_N\n"
    ^ "L_Y:\n    return 1\nL_N:\n    return 0\n" in
  check_run "task spawn sync + monitor + detach + supervised"
    (chk_fn
     ^ "@extern sa_task_spawn(*entry: ptr, arg: ptr, &out_handle: ptr) -> i32\n"
     ^ "@extern sa_task_spawn_supervised(*entry: ptr, arg: ptr, *sink: ptr, *sink_ctx: ptr, &out_handle: ptr) -> i32\n"
     ^ "@extern sa_task_join(handle: u64) -> i32\n"
     ^ "@extern sa_task_detach(handle: u64) -> i32\n"
     ^ "@extern sa_task_monitor(handle: u64, &out_chan: ptr) -> i32\n"
     ^ "@extern sa_task_trap_info(handle: u64, &out_code: ptr, &out_msg_ptr: ptr, &out_msg_len: ptr) -> i32\n"
     ^ "@extern sa_chan_recv(handle: u64, &out_value: ptr, &out_closed: ptr) -> i32\n"
     ^ "@extern sa_chan_destroy(handle: u64) -> i32\n"
     ^ "@const W_VT = vtable { call = @worker }\n"
     ^ "@worker(arg: ptr) -> void:\nL_ENTRY:\n"
     ^ "    v = load arg+0 as i64\n    v2 = add v, 42\n"
     ^ "    store arg+0, v2 as i64\n    return\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    cnt = 0\n"
     ^ "    slot = alloc 8\n    cell = alloc 8\n"
     ^ "    out = alloc 16\n    closed = alloc 8\n"
     ^ "    store cell+0, 0 as i64\n"
     ^ "    vt = &W_VT\n    fncell = load vt+0 as ptr\n"
     ^ "    raw = *fncell\n    safe = assume_safe raw\n"
     ^ "    st = call @sa_task_spawn(*safe, cell, &slot)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    h1 = load slot+0 as u64\n"
     ^ "    v = load cell+0 as i64\n"
     ^ "    c = call @chk(v, 42)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_monitor(h1, &slot)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    mch = load slot+0 as u64\n"
     ^ "    st = call @sa_task_trap_info(h1, &slot, &out, &closed)\n"
     ^ "    c = call @chk(st, 2)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_recv(mch, &out, &closed)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    v = load out+0 as i64\n"
     ^ "    c = call @chk(v, h1)\n    cnt = add cnt, c\n"
     ^ "    v = load out+8 as i64\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    v = load closed+0 as i64\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_destroy(mch)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_detach(h1)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_detach(h1)\n"
     ^ "    c = call @chk(st, 2)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_monitor(h1, &slot)\n"
     ^ "    c = call @chk(st, 2)\n    cnt = add cnt, c\n"
     ^ "    v = load slot+0 as i64\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_spawn_supervised(*safe, cell, *safe, *cell, &slot)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    h2 = load slot+0 as u64\n"
     ^ "    v = load cell+0 as i64\n"
     ^ "    c = call @chk(v, 84)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_join(h2)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_detach(h2)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    return cnt\n")
    "console.log(e.main().toString())" "17";
  check_run "chan buffered send/recv/len/cap/close/destroy"
    (chk_fn
     ^ "@extern sa_chan_make(capacity: u32, &out_handle: ptr) -> i32\n"
     ^ "@extern sa_chan_send(handle: u64, *value: ptr) -> i32\n"
     ^ "@extern sa_chan_recv(handle: u64, &out_value: ptr, &out_closed: ptr) -> i32\n"
     ^ "@extern sa_chan_len(handle: u64, &out_len: ptr) -> i32\n"
     ^ "@extern sa_chan_cap(handle: u64, &out_cap: ptr) -> i32\n"
     ^ "@extern sa_chan_close(handle: u64) -> i32\n"
     ^ "@extern sa_chan_destroy(handle: u64) -> i32\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    cnt = 0\n"
     ^ "    slot = alloc 8\n    val = alloc 16\n"
     ^ "    out = alloc 16\n    closed = alloc 8\n"
     ^ "    st = call @sa_chan_make(4, &slot)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    ch = load slot+0 as u64\n"
     ^ "    store val+0, 40 as i64\n    store val+8, 2 as i64\n"
     ^ "    st = call @sa_chan_send(ch, *val)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    store val+0, 7 as i64\n    store val+8, 8 as i64\n"
     ^ "    st = call @sa_chan_send(ch, *val)\n"
     ^ "    st = call @sa_chan_len(ch, &slot)\n"
     ^ "    v = load slot+0 as i64\n"
     ^ "    c = call @chk(v, 2)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_cap(ch, &slot)\n"
     ^ "    v = load slot+0 as i64\n"
     ^ "    c = call @chk(v, 4)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_recv(ch, &out, &closed)\n"
     ^ "    v = load out+0 as i64\n"
     ^ "    c = call @chk(v, 40)\n    cnt = add cnt, c\n"
     ^ "    v = load out+8 as i64\n"
     ^ "    c = call @chk(v, 2)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_close(ch)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_recv(ch, &out, &closed)\n"
     ^ "    v = load out+0 as i64\n"
     ^ "    c = call @chk(v, 7)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_recv(ch, &out, &closed)\n"
     ^ "    v = load closed+0 as i64\n"
     ^ "    c = call @chk(v, 1)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_destroy(ch)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_len(ch, &slot)\n"
     ^ "    c = call @chk(st, 3)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_destroy(0)\n"
     ^ "    c = call @chk(st, 1)\n    cnt = add cnt, c\n"
     ^ "    return cnt\n")
    "console.log(e.main().toString())" "12";
  check_run "chan send on closed panics 109"
    ("@extern sa_chan_make(capacity: u32, &out_handle: ptr) -> i32\n"
     ^ "@extern sa_chan_send(handle: u64, *value: ptr) -> i32\n"
     ^ "@extern sa_chan_close(handle: u64) -> i32\n"
     ^ "@main() -> i64:\nL_ENTRY:\n"
     ^ "    slot = alloc 8\n    val = alloc 16\n"
     ^ "    st = call @sa_chan_make(1, &slot)\n"
     ^ "    ch = load slot+0 as u64\n"
     ^ "    st = call @sa_chan_close(ch)\n"
     ^ "    st = call @sa_chan_send(ch, *val)\n"
     ^ "    return st\n")
    ("try{e.main();console.log('notrap')}catch(err){"
     ^ "console.log(e.sa_exn_flag.value+','+e.sa_exn_code.value+','"
     ^ "+e.sa_exn_msg_len.value)}")
    "1,109,31";
  check_run "chan select default/timeout/blocked/send/recv"
    (chk_fn
     ^ "@extern sa_chan_make(capacity: u32, &out_handle: ptr) -> i32\n"
     ^ "@extern sa_chan_send(handle: u64, *value: ptr) -> i32\n"
     ^ "@extern sa_chan_select(*cases: ptr, *ops: ptr, *slots: ptr, count: u64, has_default: u32, timeout_ns: i64, &out_index: ptr, &out_closed: ptr) -> i32\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    cnt = 0\n"
     ^ "    slot = alloc 8\n    cases = alloc 8\n"
     ^ "    ops = alloc 8\n    slots = alloc 16\n"
     ^ "    idx = alloc 8\n    closed = alloc 8\n"
     ^ "    val = alloc 16\n"
     ^ "    st = call @sa_chan_make(4, &slot)\n"
     ^ "    ch = load slot+0 as u64\n"
     ^ "    store cases+0, ch as u64\n"
     ^ "    store ops+0, 0 as u32\n"
     ^ "    store closed+0, 99 as u64\n"
     ^ "    st = call @sa_chan_select(*cases, *ops, *slots, 1, 1, 16000000, &idx, &closed)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    v = load idx+0 as i64\n"
     ^ "    c = call @chk(v, -1)\n    cnt = add cnt, c\n"
     ^ "    v = load closed+0 as i64\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_select(*cases, *ops, *slots, 1, 0, 0, &idx, &closed)\n"
     ^ "    v = load idx+0 as i64\n"
     ^ "    c = call @chk(v, -2)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_select(*cases, *ops, *slots, 1, 0, 50000000, &idx, &closed)\n"
     ^ "    v = load idx+0 as i64\n"
     ^ "    c = call @chk(v, -2)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_chan_select(*cases, *ops, *slots, 1, 0, -1, &idx, &closed)\n"
     ^ "    c = call @chk(st, 1073741824)\n    cnt = add cnt, c\n"
     ^ "    store val+0, 40 as i64\n    store val+8, 2 as i64\n"
     ^ "    st = call @sa_chan_send(ch, *val)\n"
     ^ "    st = call @sa_chan_select(*cases, *ops, *slots, 1, 1, 0, &idx, &closed)\n"
     ^ "    v = load idx+0 as i64\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    v = load slots+0 as i64\n"
     ^ "    c = call @chk(v, 40)\n    cnt = add cnt, c\n"
     ^ "    v = load slots+8 as i64\n"
     ^ "    c = call @chk(v, 2)\n    cnt = add cnt, c\n"
     ^ "    store ops+0, 1 as u32\n"
     ^ "    store slots+0, 9 as i64\n    store slots+8, 9 as i64\n"
     ^ "    st = call @sa_chan_select(*cases, *ops, *slots, 1, 0, 0, &idx, &closed)\n"
     ^ "    v = load idx+0 as i64\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    store ops+0, 0 as u32\n"
     ^ "    st = call @sa_chan_select(*cases, *ops, *slots, 1, 0, 0, &idx, &closed)\n"
     ^ "    v = load slots+0 as i64\n"
     ^ "    c = call @chk(v, 9)\n    cnt = add cnt, c\n"
     ^ "    return cnt\n")
    "console.log(e.main().toString())" "11";
  check_run "sync mutex/rwlock/once/waitgroup/destroy"
    (chk_fn
     ^ "@extern sa_sync_mutex_new(&out_handle: ptr) -> i32\n"
     ^ "@extern sa_sync_mutex_lock(handle: u64) -> i32\n"
     ^ "@extern sa_sync_mutex_unlock(handle: u64) -> i32\n"
     ^ "@extern sa_sync_mutex_try_lock(handle: u64, &out_acquired: ptr) -> i32\n"
     ^ "@extern sa_sync_rwlock_new(&out_handle: ptr) -> i32\n"
     ^ "@extern sa_sync_rwlock_rlock(handle: u64) -> i32\n"
     ^ "@extern sa_sync_rwlock_runlock(handle: u64) -> i32\n"
     ^ "@extern sa_sync_rwlock_lock(handle: u64) -> i32\n"
     ^ "@extern sa_sync_rwlock_unlock(handle: u64) -> i32\n"
     ^ "@extern sa_sync_once_new(&out_handle: ptr) -> i32\n"
     ^ "@extern sa_sync_once_do(handle: u64, *entry: ptr, arg: ptr) -> i32\n"
     ^ "@extern sa_sync_waitgroup_new(&out_handle: ptr) -> i32\n"
     ^ "@extern sa_sync_waitgroup_add(handle: u64, delta: i64) -> i32\n"
     ^ "@extern sa_sync_waitgroup_done(handle: u64) -> i32\n"
     ^ "@extern sa_sync_waitgroup_wait(handle: u64) -> i32\n"
     ^ "@extern sa_sync_destroy(handle: u64) -> i32\n"
     ^ "@const O_VT = vtable { call = @once_fn }\n"
     ^ "@once_fn(arg: ptr) -> void:\nL_ENTRY:\n"
     ^ "    v = load arg+0 as i64\n    v2 = add v, 1\n"
     ^ "    store arg+0, v2 as i64\n    return\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    cnt = 0\n"
     ^ "    slot = alloc 8\n    acq = alloc 8\n    cell = alloc 8\n"
     ^ "    store cell+0, 40 as i64\n"
     ^ "    st = call @sa_sync_mutex_new(&slot)\n"
     ^ "    mu = load slot+0 as u64\n"
     ^ "    st = call @sa_sync_mutex_try_lock(mu, &acq)\n"
     ^ "    v = load acq+0 as u32\n"
     ^ "    c = call @chk(v, 1)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_mutex_try_lock(mu, &acq)\n"
     ^ "    v = load acq+0 as u32\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_mutex_unlock(mu)\n"
     ^ "    st = call @sa_sync_mutex_lock(mu)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_mutex_unlock(mu)\n"
     ^ "    st = call @sa_sync_destroy(mu)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_destroy(mu)\n"
     ^ "    c = call @chk(st, 3)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_destroy(0)\n"
     ^ "    c = call @chk(st, 1)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_rwlock_new(&slot)\n"
     ^ "    rw = load slot+0 as u64\n"
     ^ "    st = call @sa_sync_rwlock_rlock(rw)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_rwlock_rlock(rw)\n"
     ^ "    st = call @sa_sync_rwlock_runlock(rw)\n"
     ^ "    st = call @sa_sync_rwlock_lock(rw)\n"
     ^ "    st = call @sa_sync_rwlock_unlock(rw)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_rwlock_rlock(9999)\n"
     ^ "    c = call @chk(st, 3)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_once_new(&slot)\n"
     ^ "    once = load slot+0 as u64\n"
     ^ "    vt = &O_VT\n    fncell = load vt+0 as ptr\n"
     ^ "    raw = *fncell\n    safe = assume_safe raw\n"
     ^ "    st = call @sa_sync_once_do(once, *safe, cell)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_once_do(once, *safe, cell)\n"
     ^ "    v = load cell+0 as i64\n"
     ^ "    c = call @chk(v, 41)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_once_do(9999, *safe, cell)\n"
     ^ "    c = call @chk(st, 3)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_sync_waitgroup_new(&slot)\n"
     ^ "    wg = load slot+0 as u64\n"
     ^ "    st = call @sa_sync_waitgroup_add(wg, 2)\n"
     ^ "    st = call @sa_sync_waitgroup_done(wg)\n"
     ^ "    st = call @sa_sync_waitgroup_done(wg)\n"
     ^ "    st = call @sa_sync_waitgroup_wait(wg)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    return cnt\n")
    "console.log(e.main().toString())" "13";
  check_run "thr create/join/tls/self/mutex/cond"
    (chk_fn ^ chk32_fn
     ^ "@extern sa_thr_create(*entry: ptr, arg: u64, stack_bytes: u64, &out: ptr) -> i32\n"
     ^ "@extern sa_thr_join(handle: ptr, out_result: ptr) -> i32\n"
     ^ "@extern sa_thr_detach(handle: ptr) -> i32\n"
     ^ "@extern sa_thr_self_id() -> u64\n"
     ^ "@extern sa_thr_yield() -> i32\n"
     ^ "@extern sa_thr_tls_get() -> u64\n"
     ^ "@extern sa_thr_tls_set(v: u64) -> i32\n"
     ^ "@extern sa_thr_mutex_init(m: ptr) -> i32\n"
     ^ "@extern sa_thr_mutex_lock(m: ptr) -> i32\n"
     ^ "@extern sa_thr_mutex_try_lock(m: ptr) -> i32\n"
     ^ "@extern sa_thr_mutex_unlock(m: ptr) -> i32\n"
     ^ "@extern sa_thr_mutex_owner(m: ptr) -> u64\n"
     ^ "@extern sa_thr_cond_init(c: ptr) -> i32\n"
     ^ "@extern sa_thr_cond_wait(c: ptr, m: ptr, timeout_ms: i64) -> i32\n"
     ^ "@extern sa_thr_cond_signal(c: ptr) -> i32\n"
     ^ "@const T_VT = vtable { call = @thr_fn }\n"
     ^ "@thr_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    st = call @sa_thr_tls_set(99)\n"
     ^ "    tid = call @sa_thr_self_id()\n"
     ^ "    store arg+8, tid as i64\n"
     ^ "    v = load arg+0 as i64\n    r = add v, 1\n"
     ^ "    return r\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    cnt = 0\n"
     ^ "    slot = alloc 8\n    blk = alloc 16\n"
     ^ "    res = alloc 8\n    m = alloc 32\n    cond = alloc 32\n"
     ^ "    store blk+0, 41 as i64\n"
     ^ "    st = call @sa_thr_tls_set(7)\n"
     ^ "    vt = &T_VT\n    fncell = load vt+0 as ptr\n"
     ^ "    raw = *fncell\n    safe = assume_safe raw\n"
     ^ "    c = call @sa_thr_create(*safe, blk, 0, &slot)\n"
     ^ "    x = call @chk(c, 0)\n    cnt = add cnt, x\n"
     ^ "    h = load slot+0 as i64\n"
     ^ "    v = load blk+8 as i64\n"
     ^ "    big = sgt v, 100000\n"
     ^ "    x = call @chk(big, 1)\n    cnt = add cnt, x\n"
     ^ "    v = call @sa_thr_tls_get()\n"
     ^ "    x = call @chk(v, 7)\n    cnt = add cnt, x\n"
     ^ "    v = call @sa_thr_self_id()\n"
     ^ "    x = call @chk(v, 1)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_join(h, res)\n"
     ^ "    x = call @chk(c, 0)\n    cnt = add cnt, x\n"
     ^ "    v = load res+0 as i64\n"
     ^ "    x = call @chk(v, 42)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_join(h, res)\n"
     ^ "    x = call @chk32(c, -22)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_detach(h)\n"
     ^ "    x = call @chk32(c, -22)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_create(*safe, blk, 1073741825, &slot)\n"
     ^ "    x = call @chk32(c, -22)\n    cnt = add cnt, x\n"
     ^ "    v = load slot+0 as i64\n"
     ^ "    x = call @chk(v, 0)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_yield()\n"
     ^ "    x = call @chk(c, 0)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_mutex_init(m)\n"
     ^ "    c = call @sa_thr_mutex_lock(m)\n"
     ^ "    x = call @chk(c, 0)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_mutex_try_lock(m)\n"
     ^ "    x = call @chk32(c, -16)\n    cnt = add cnt, x\n"
     ^ "    v = call @sa_thr_mutex_owner(m)\n"
     ^ "    x = call @chk(v, 1)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_cond_init(cond)\n"
     ^ "    c = call @sa_thr_cond_wait(cond, m, 0)\n"
     ^ "    x = call @chk32(c, -110)\n    cnt = add cnt, x\n"
     ^ "    v = call @sa_thr_mutex_owner(m)\n"
     ^ "    x = call @chk(v, 1)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_cond_signal(cond)\n"
     ^ "    x = call @chk(c, 0)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_mutex_unlock(m)\n"
     ^ "    v = call @sa_thr_mutex_owner(m)\n"
     ^ "    x = call @chk(v, 0)\n    cnt = add cnt, x\n"
     ^ "    c = call @sa_thr_mutex_init(0)\n"
     ^ "    x = call @chk32(c, -22)\n    cnt = add cnt, x\n"
     ^ "    return cnt\n")
    "console.log(e.main().toString())" "19";
  check_run "pthread spawn/raw join + thread local + coop"
    (chk_fn ^ chk32_fn
     ^ "@extern pthread_spawn(*entry: ptr, *arg: ptr) -> i32\n"
     ^ "@extern pthread_spawn_detached(*entry: ptr, *arg: ptr) -> i32\n"
     ^ "@extern sa_pthread_join(handle: i32, *out: ptr) -> i32\n"
     ^ "@extern pthread_drop(handle: i32) -> void\n"
     ^ "@extern sa_thread_current_id() -> u64\n"
     ^ "@extern sa_thread_yield_now() -> i32\n"
     ^ "@extern sa_thread_as_pthread_t(handle: i32, &out_raw: ptr) -> i32\n"
     ^ "@extern sa_thread_raw_pthread_join(raw: u64, *out: ptr) -> i32\n"
     ^ "@extern sa_thread_local_supported(&out_supported: ptr) -> i32\n"
     ^ "@extern sa_thread_local_slot(key: u64) -> ptr\n"
     ^ "@extern sa_coop_take_result(&out_status: ptr) -> i32\n"
     ^ "@extern sa_coop_finish() -> void\n"
     ^ "@extern sa_coop_run_main(*entry: ptr, arg: ptr) -> i32\n"
     ^ "@const P_VT = vtable { call = @pth_fn }\n"
     ^ "@pth_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = load arg+0 as i64\n    r = add v, 5\n"
     ^ "    return r\n"
     ^ "@const C_VT = vtable { call = @coop_fn }\n"
     ^ "@coop_fn(arg: ptr) -> void:\nL_ENTRY:\n"
     ^ "    store arg+0, 42 as i64\n    return\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    cnt = 0\n"
     ^ "    blk = alloc 8\n    out = alloc 8\n    rawslot = alloc 8\n"
     ^ "    store blk+0, 37 as i64\n"
     ^ "    vt = &P_VT\n    fncell = load vt+0 as ptr\n"
     ^ "    raw = *fncell\n    safe = assume_safe raw\n"
     ^ "    h = call @pthread_spawn(*safe, *blk)\n"
     ^ "    nz = ne h, 0\n"
     ^ "    x = call @chk(nz, 1)\n    cnt = add cnt, x\n"
     ^ "    store out+0, 777 as i64\n"
     ^ "    st = call @sa_pthread_join(h, *out)\n"
     ^ "    x = call @chk(st, 0)\n    cnt = add cnt, x\n"
     ^ "    v = load out+0 as i64\n"
     ^ "    x = call @chk(v, 777)\n    cnt = add cnt, x\n"
     ^ "    st = call @sa_thread_as_pthread_t(h, &rawslot)\n"
     ^ "    x = call @chk(st, 0)\n    cnt = add cnt, x\n"
     ^ "    rawv = load rawslot+0 as u64\n"
     ^ "    st = call @sa_thread_raw_pthread_join(rawv, *out)\n"
     ^ "    x = call @chk(st, 0)\n    cnt = add cnt, x\n"
     ^ "    v = load out+0 as u32\n"
     ^ "    x = call @chk(v, 42)\n    cnt = add cnt, x\n"
     ^ "    st = call @sa_thread_raw_pthread_join(rawv, *out)\n"
     ^ "    x = call @chk(st, 2)\n    cnt = add cnt, x\n"
     ^ "    st = call @pthread_spawn_detached(*safe, *blk)\n"
     ^ "    x = call @chk(st, 0)\n    cnt = add cnt, x\n"
     ^ "    v = call @sa_thread_current_id()\n"
     ^ "    x = call @chk(v, 1)\n    cnt = add cnt, x\n"
     ^ "    st = call @sa_thread_yield_now()\n"
     ^ "    x = call @chk(st, 0)\n    cnt = add cnt, x\n"
     ^ "    st = call @sa_thread_local_supported(&out)\n"
     ^ "    v = load out+0 as u32\n"
     ^ "    x = call @chk(v, 1)\n    cnt = add cnt, x\n"
     ^ "    st = call @sa_thread_local_supported(0)\n"
     ^ "    x = call @chk32(st, -22)\n    cnt = add cnt, x\n"
     ^ "    cell = call @sa_thread_local_slot(1234)\n"
     ^ "    store cell+0, 42 as i64\n"
     ^ "    cell2 = call @sa_thread_local_slot(1234)\n"
     ^ "    v = load cell2+0 as i64\n"
     ^ "    x = call @chk(v, 42)\n    cnt = add cnt, x\n"
     ^ "    cell3 = call @sa_thread_local_slot(5678)\n"
     ^ "    v = load cell3+0 as i64\n"
     ^ "    x = call @chk(v, 0)\n    cnt = add cnt, x\n"
     ^ "    store out+0, 777 as i64\n"
     ^ "    st = call @sa_coop_take_result(&out)\n"
     ^ "    x = call @chk(st, 1)\n    cnt = add cnt, x\n"
     ^ "    v = load out+0 as i32\n"
     ^ "    x = call @chk(v, 0)\n    cnt = add cnt, x\n"
     ^ "    vt2 = &C_VT\n    fncell2 = load vt2+0 as ptr\n"
     ^ "    raw2 = *fncell2\n    safe2 = assume_safe raw2\n"
     ^ "    store blk+0, 0 as i64\n"
     ^ "    st = call @sa_coop_run_main(*safe2, blk)\n"
     ^ "    v = load blk+0 as i64\n"
     ^ "    x = call @chk(v, 42)\n    cnt = add cnt, x\n"
     ^ "    call @sa_coop_finish()\n"
     ^ "    call @pthread_drop(h)\n"
     ^ "    return cnt\n")
    "console.log(e.main().toString())" "17";
  check_run "sleep/yield/current/live/net_wait shapes"
    (chk_fn
     ^ "@extern sa_task_sleep_ns(ns: u64) -> i32\n"
     ^ "@extern sa_task_sleep_ms(ms: u64) -> i32\n"
     ^ "@extern sa_task_yield() -> i32\n"
     ^ "@extern sa_task_current(&out_handle: ptr) -> i32\n"
     ^ "@extern sa_task_live_count(&out_count: ptr) -> i32\n"
     ^ "@extern sa_task_deadlock_guard_arm() -> i32\n"
     ^ "@extern sa_task_net_wait(handle: u64, interest: u32, timeout_ns: i64, &out_ready: ptr) -> i32\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    cnt = 0\n"
     ^ "    slot = alloc 8\n"
     ^ "    st = call @sa_task_sleep_ns(1000000)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_sleep_ms(5)\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_sleep_ms(18446744073710)\n"
     ^ "    c = call @chk(st, 1)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_yield()\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    store slot+0, 777 as i64\n"
     ^ "    st = call @sa_task_current(&slot)\n"
     ^ "    v = load slot+0 as i64\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    store slot+0, 777 as i64\n"
     ^ "    st = call @sa_task_live_count(&slot)\n"
     ^ "    v = load slot+0 as i64\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_deadlock_guard_arm()\n"
     ^ "    c = call @chk(st, 0)\n    cnt = add cnt, c\n"
     ^ "    store slot+0, 777 as i64\n"
     ^ "    st = call @sa_task_net_wait(1, 0, 0, &slot)\n"
     ^ "    c = call @chk(st, 1)\n    cnt = add cnt, c\n"
     ^ "    v = load slot+0 as u32\n"
     ^ "    c = call @chk(v, 0)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_net_wait(1, 3, 0, &slot)\n"
     ^ "    c = call @chk(st, 2)\n    cnt = add cnt, c\n"
     ^ "    st = call @sa_task_net_wait(1, 8, 0, &slot)\n"
     ^ "    c = call @chk(st, 1)\n    cnt = add cnt, c\n"
     ^ "    return cnt\n")
    "console.log(e.main().toString())" "11";
  check_run "thr_exit traps with exn_code=result"
    ("@extern sa_thr_exit(result: u64) -> i32\n"
     ^ "@main() -> i64:\nL_ENTRY:\n"
     ^ "    st = call @sa_thr_exit(42)\n    return st\n")
    ("try{e.main();console.log('notrap')}catch(err){"
     ^ "console.log(e.sa_exn_flag.value+','+e.sa_exn_code.value)}")
    "1,42";
  check_glue "glue thread runtime needs no host extern"
    ("@extern sa_chan_make(capacity: u32, &out_handle: ptr) -> i32\n"
     ^ "@extern sa_task_yield() -> i32\n"
     ^ "@main() -> i64:\nL_ENTRY:\n"
     ^ "    slot = alloc 8\n"
     ^ "    st = call @sa_chan_make(2, &slot)\n"
     ^ "    st2 = call @sa_task_yield()\n"
     ^ "    s = add st, st2\n    return s\n")
    ("const api=await instantiateSaWasm(bytes,{},[]);"
     ^ "console.log(externImports.length+','"
     ^ "+api.instance.exports.main().toString())")
    "0,0";
  check_shrink "shrink stages thread runtime differential"
    ("@extern sa_chan_make(capacity: u32, &out_handle: ptr) -> i32\n"
     ^ "@extern sa_chan_send(handle: u64, *value: ptr) -> i32\n"
     ^ "@extern sa_chan_recv(handle: u64, &out_value: ptr, &out_closed: ptr) -> i32\n"
     ^ "@main() -> i64:\nL_ENTRY:\n"
     ^ "    slot = alloc 8\n    val = alloc 16\n"
     ^ "    out = alloc 16\n    closed = alloc 8\n"
     ^ "    st = call @sa_chan_make(2, &slot)\n"
     ^ "    ch = load slot+0 as u64\n"
     ^ "    store val+0, 40 as i64\n    store val+8, 2 as i64\n"
     ^ "    st = call @sa_chan_send(ch, *val)\n"
     ^ "    st = call @sa_chan_recv(ch, &out, &closed)\n"
     ^ "    a = load out+0 as i64\n    b = load out+8 as i64\n"
     ^ "    s = add a, b\n    return s\n")
    "{}" "console.log(e.main().toString())" "42" [];
  (* cluster 9: sa_std census gaps bitcast/fneg/fcmp/fp-conv,
     no-target trunc identity, emit const fold *)
  check_run "bitcast ptr/u64/f64 bits"
    ("@f(p: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    b = bitcast p as u64\n    q = bitcast b as ptr\n"
     ^ "    v = load q+0 as i64\n    return v\n"
     ^ "@g() -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, 42 as i64\n    r = call @f(p)\n    return r\n"
     ^ "@h(x: f64) -> i64:\nL_ENTRY:\n"
     ^ "    bits = bitcast x as u64\n    y = bitcast bits as f64\n"
     ^ "    c = fcmp_eq y, x\n    return c\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    a = call @g()\n"
     ^ "    c = call @h(1.5)\n    s = add a, c\n    return s\n")
    "console.log(e.main().toString())" "43";
  check_run "fneg/fcmp_ne/trunc-no-target/fptosi-sat"
    ("@f(x: f64) -> i64:\nL_ENTRY:\n"
     ^ "    n = fneg x\n    c = fcmp_ne n, x\n"
     ^ "    t = trunc c\n    big = fptosi 1e30\n"
     ^ "    m = sitofp t\n    c2 = fcmp_lt m, x\n"
     ^ "    s = add t, c2\n    return s\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    r = call @f(2.5)\n    return r\n")
    "console.log(e.main().toString())" "2";
  check_run "const fold binop"
    ("@main() -> i64:\nL_ENTRY:\n"
     ^ "    a = add 40, 2\n    b = mul 6, 7\n"
     ^ "    c = shl 1, 5\n    d = sdiv -84, 2\n"
     ^ "    e1 = eq a, b\n    s = add a, c\n    return s\n")
    "console.log(e.main().toString())" "74";
  check_trap "const fold keeps div-by-zero trap"
    ("@main() -> i64:\nL_ENTRY:\n"
     ^ "    a = sdiv 1, 0\n    return a\n")
    "e.main()";
  check_run "empty module macro-only census" ""
    "console.log(typeof e.memory + ':' + typeof e.sa_heap_ptr)"
    "object:object";
  (* cluster 10: differential vs interp found try/early_return
     in non-fallible frames; interp returns the status as the
     frame value (main rc=status), wasm now matches *)
  check_run "try in non-fallible main ok"
    ("@g(a: i64) -> i64!:\nL_ENTRY:\n    return a\n"
     ^ "@main() -> i32:\nL_ENTRY:\n    r = call @g(41)\n"
     ^ "    v = ? r\n    s = add v, 1\n    return s\n")
    "console.log(e.main())" "42";
  check_run "try in non-fallible main error status"
    ("@g() -> i64!:\nL_ENTRY:\n    early_return\n"
     ^ "@main() -> i32:\nL_ENTRY:\n    r = call @g()\n"
     ^ "    v = ? r\n    return v\n")
    "console.log(e.main())" "1";
  check_run "early_return in non-fallible main"
    "@main() -> i32:\nL_ENTRY:\n    early_return\n"
    "console.log(e.main())" "1";
  (* Cluster 11 differential fixes (corpus 1708/1708) *)
  check_run "fallible i32 try error path width"
    ("@g() -> i32!:\nL_ENTRY:\n    early_return\n"
     ^ "@f() -> i32!:\nL_ENTRY:\n    r = call @g()\n    v = ? r\n    return v\n"
     ^ "@main() -> i32:\nL_ENTRY:\n    r = call @f()\n    v = ? r\n    return v\n")
    "console.log(e.main())" "1";
  check_run "zext i16 load masks source width"
    ("@main() -> i32:\nL_ENTRY:\n    buf = alloc 8\n"
     ^ "    store buf+0, -1 as i16\n    a = load buf+0 as i16\n"
     ^ "    z = zext a as i64\n    e = trunc z as u32\n"
     ^ "    ok = eq e, 65535\n    !buf\n    return ok\n")
    "console.log(e.main())" "1";
  check_run "rem u64 loaded unsigned"
    ("@main() -> i32:\nL_ENTRY:\n    max = 18446744073709551615 as u64\n"
     ^ "    buf = alloc 8\n    store buf+0, max as u64\n"
     ^ "    ld = load buf+0 as u64\n    t = 2 as i64\n"
     ^ "    two64 = trunc t as u64\n    r = rem ld, two64\n"
     ^ "    ok = eq r, 1\n    !buf\n    return ok\n")
    "console.log(e.main())" "1";
  check_run "sitofp f32 bitcast i32"
    ("@main() -> i32:\nL_ENTRY:\n    seven = 7 as i32\n"
     ^ "    f = sitofp seven as f32\n    i = bitcast f as i32\n"
     ^ "    ok = eq i, 1088421888\n    return ok\n")
    "console.log(e.main())" "1";
  check_run "bitcast i32 f32 roundtrip"
    ("@main() -> i32:\nL_ENTRY:\n    big = 1065353216 as u64\n"
     ^ "    c = trunc big as i32\n    f = bitcast c as f32\n"
     ^ "    i = bitcast f as i32\n    ok = eq i, c\n    return ok\n")
    "console.log(e.main())" "1";
  check_run "trunc i32 sign widen eq"
    ("@main() -> i32:\nL_ENTRY:\n    max32 = 4294967295 as u64\n"
     ^ "    tm = trunc max32 as i32\n    ok = eq tm, -1\n    return ok\n")
    "console.log(e.main())" "1";
  check_run "shr i32 signed arithmetic"
    ("@main() -> i32:\nL_ENTRY:\n    big8 = 4294967288 as u64\n"
     ^ "    m = trunc big8 as i32\n    k = 2 as i64\n"
     ^ "    s = shr m, k\n    ok = eq s, -2\n    return ok\n")
    "console.log(e.main())" "1";
  (* Cluster 12: call_indirect inference + f32 load/store *)
  check_run "call_indirect arg prim narrows ambiguity"
    ("@export a(x: i64) -> i64:\nL_ENTRY:\n    r = add x, 1\n    return r\n"
     ^ "@export b(x: f64) -> f64:\nL_ENTRY:\n    return x\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    c = alloc 16\n"
     ^ "    store c+0, 0 as i64\n    store c+8, 0 as i64\n"
     ^ "    arg = 41 as i64\n"
     ^ "    v = call_indirect c(arg)\n    return v\n")
    "console.log(e.main().toString())" "42";
  check_run "call_indirect vtable taken narrows"
    ("@const VT = vtable { f = @impl }\n"
     ^ "@impl(&self: ptr, x: f64) -> f64:\nL_ENTRY:\n"
     ^ "    r = fadd x, x\n    return r\n"
     ^ "@other(&self: ptr, x: i64) -> i64:\nL_ENTRY:\n    return x\n"
     ^ "@main() -> i32:\nL_ENTRY:\n    vt = &VT\n"
     ^ "    slot = load vt+0 as ptr\n"
     ^ "    data = alloc 8\n"
     ^ "    three = 3 as i32\n    xf = sitofp three as f64\n"
     ^ "    v = call_indirect slot(&data, xf)\n"
     ^ "    six = 6 as i32\n    sf = sitofp six as f64\n"
     ^ "    ok = fcmp_eq v, sf\n    return ok\n")
    "console.log(e.main())" "1";
  check_run "f32 store load roundtrip demote promote"
    ("@main() -> i32:\nL_ENTRY:\n    buf = alloc 8\n"
     ^ "    seven = 7 as i32\n    f = sitofp seven as f32\n"
     ^ "    store buf+0, f as f32\n"
     ^ "    g = load buf+0 as f32\n"
     ^ "    i = bitcast g as i32\n"
     ^ "    ok = eq i, 1088421888\n    return ok\n")
    "console.log(e.main())" "1";
  check_run "call_indirect vtable provenance two results"
    ("@const VT_C = vtable { invoke = @cb_code }\n"
     ^ "@const VT_V = vtable { invoke = @cb_val }\n"
     ^ "@cb_code(x: i64) -> i64:\nL_ENTRY:\n    !x\n    return 0\n"
     ^ "@cb_val(x: i64) -> f64:\nL_ENTRY:\n"
     ^ "    three = 3 as i32\n    two_i = 2 as i32\n"
     ^ "    three_f = sitofp three as f64\n"
     ^ "    two_f = sitofp two_i as f64\n"
     ^ "    h = fdiv three_f, two_f\n    !x\n    return h\n"
     ^ "@main() -> i32:\nL_ENTRY:\n"
     ^ "    t_c = &VT_C\n    fp_c = load t_c + 0 as ptr\n"
     ^ "    t_v = &VT_V\n    fp_v = load t_v + 0 as ptr\n"
     ^ "    z = 0 as i64\n"
     ^ "    code = call_indirect fp_c(z)\n"
     ^ "    v = call_indirect fp_v(z)\n"
     ^ "    three = 3 as i32\n    two_i = 2 as i32\n"
     ^ "    three_f = sitofp three as f64\n"
     ^ "    two_f = sitofp two_i as f64\n"
     ^ "    expect = fdiv three_f, two_f\n"
     ^ "    ok_c = eq code, 0\n    ok_v = fcmp_eq v, expect\n"
     ^ "    ok = and ok_c, ok_v\n"
     ^ "    !t_c\n    !fp_c\n    !t_v\n    !fp_v\n    !z\n"
     ^ "    !code\n    !v\n    !three\n    !two_i\n"
     ^ "    !three_f\n    !two_f\n    !expect\n"
     ^ "    !ok_c\n    !ok_v\n    return ok\n")
    "console.log(e.main())" "1";
  check_run "native empty asm template nop"
    ("@main() -> i32:\nL_ENTRY:\n    value = alloc 4\n"
     ^ "    store value+0, 7 as i32\n"
     ^ "    $call void asm sideeffect \"\", \"\"()$\n"
     ^ "    result = load value+0 as i32\n"
     ^ "    ok = eq result, 7\n    return ok\n")
    "console.log(e.main())" "1";
  check_run "register reused u64 then eq i1 read"
    ("@main() -> i32:\nL_ENTRY:\n    ok = 0 as u64\n"
     ^ "    value = 5 as u64\n    ok = eq value, 5\n"
     ^ "    br ok -> L_OK, L_ERR\n"
     ^ "L_OK:\n    return 1\nL_ERR:\n    return 0\n")
    "console.log(e.main())" "1";
  check_run "call_indirect i32 result sign widen sle"
    ("@const VT = vtable { cmp = @cmpfn }\n"
     ^ "@cmpfn(&lhs: ptr, &rhs: ptr) -> i32:\nL_ENTRY:\n"
     ^ "    return -1\n"
     ^ "@other(&lhs: ptr, &rhs: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    return 0\n"
     ^ "@main() -> i32:\nL_ENTRY:\n    vt = &VT\n"
     ^ "    fp = load vt+0 as ptr\n"
     ^ "    a = alloc 8\n    b = alloc 8\n"
     ^ "    cmp = call_indirect fp(&a, &b)\n"
     ^ "    should = sle cmp, 0\n    return should\n")
    "console.log(e.main())" "1";
  check_run "builtin realloc growth zero tail"
    ("@extern realloc(^p: ptr, size: u64) -> ptr\n"
     ^ "@main() -> i32:\nL_ENTRY:\n    p = alloc 16\n"
     ^ "    store p+0, 42 as i64\n    store p+8, 7 as i64\n"
     ^ "    q = call @realloc(^p, 64)\n"
     ^ "    a = load q+0 as i64\n    b = load q+8 as i64\n"
     ^ "    c = load q+56 as i64\n"
     ^ "    s = add a, b\n    s2 = add s, c\n"
     ^ "    ok = eq s2, 49\n    return ok\n")
    "console.log(e.main())" "1";

  (* Cluster 13: compress/multipart builtin runtime + cap classes *)
  check_run "builtin compress gzip zlib raw roundtrip"
    {|
@const DATA = utf8:"hello hello hello"
@extern sa_std_compress_supported(&out_flags: ptr) -> i32
@extern sa_std_compress_encode(format: u32, &data: ptr, data_len: u64, &out_handle: ptr) -> i32
@extern sa_std_compress_decode(format: u32, &data: ptr, data_len: u64, &out_handle: ptr) -> i32
@extern sa_std_compress_buffer_data(buffer: u64) -> ptr
@extern sa_std_compress_buffer_len(buffer: u64) -> u64
@extern sa_std_compress_buffer_free(^buffer: u64) -> i32
@roundtrip(fmt: u32) -> i64:
L_ENTRY:
    enc = stack_alloc 8
    store enc+0, 0 as u64
    eo = ptr_add enc, 0
    st = call @sa_std_compress_encode(fmt, &DATA, 17, &eo)
    bad = ne st, 0
    br bad -> L_FAIL, L_DEC
L_DEC:
    eh = load enc+0 as u64
    ep = call @sa_std_compress_buffer_data(eh)
    eh2 = load enc+0 as u64
    el = call @sa_std_compress_buffer_len(eh2)
    dec = stack_alloc 8
    store dec+0, 0 as u64
    do_ = ptr_add dec, 0
    st2 = call @sa_std_compress_decode(fmt, &ep, el, &do_)
    bad2 = ne st2, 0
    br bad2 -> L_FAIL, L_CHK
L_CHK:
    dh = load dec+0 as u64
    dp = call @sa_std_compress_buffer_data(dh)
    dh2 = load dec+0 as u64
    dl = call @sa_std_compress_buffer_len(dh2)
    okl = eq dl, 17
    br okl -> L_BYTE, L_FAIL
L_BYTE:
    b0 = load dp+0 as u8
    w0 = zext b0 as u64
    ok0 = eq w0, 104
    br ok0 -> L_LAST, L_FAIL
L_LAST:
    lp = ptr_add dp, 16
    bl = load lp+0 as u8
    wl = zext bl as u64
    okl2 = eq wl, 111
    br okl2 -> L_FREE, L_FAIL
L_FREE:
    dh3 = load dec+0 as u64
    fst = call @sa_std_compress_buffer_free(^dh3)
    okf = eq fst, 0
    br okf -> L_OK, L_FAIL
L_OK:
    return 1
L_FAIL:
    return 0
@main() -> i32:
L_ENTRY:
    flags = stack_alloc 8
    store flags+0, 0 as u64
    fp = ptr_add flags, 0
    st = call @sa_std_compress_supported(&fp)
    fl = load flags+0 as u32
    bit = and fl, 1
    a = call @roundtrip(1)
    b = call @roundtrip(2)
    c = call @roundtrip(3)
    enc = stack_alloc 8
    store enc+0, 0 as u64
    eo = ptr_add enc, 0
    st4 = call @sa_std_compress_encode(4, &DATA, 17, &eo)
    ok4 = eq st4, 8
    dec = stack_alloc 8
    store dec+0, 0 as u64
    do_ = ptr_add dec, 0
    st5 = call @sa_std_compress_decode(1, &DATA, 17, &do_)
    ok5 = eq st5, 1
    sum = add a, b
    sum = add sum, c
    sum = add sum, bit
    sum = add sum, ok4
    sum = add sum, ok5
    ok = eq sum, 6
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    "console.log(e.main())" "42";
  check_run "builtin multipart parse builder reparse"
    {|
@const BODY = utf8:"--X\r\nContent-Disposition: form-data; name=\"a\"\r\n\r\n1\r\n--X\r\nContent-Disposition: form-data; name=\"f\"; filename=\"x.txt\"\r\nContent-Type: text/plain\r\n\r\nDATA\r\n--X--\r\n"
@const CT = utf8:"multipart/form-data; boundary=X"
@const NAME_A = utf8:"a"
@const V1 = utf8:"1"
@extern sa_std_multipart_parse(&body: ptr, body_len: u64, &content_type: ptr, content_type_len: u64, &out_handle: ptr) -> i32
@extern sa_std_multipart_count(handle: u64) -> u64
@extern sa_std_multipart_part_name(handle: u64, index: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32
@extern sa_std_multipart_part_filename(handle: u64, index: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32
@extern sa_std_multipart_part_body(handle: u64, index: u64, &out_ptr: ptr, &out_len: ptr) -> i32
@extern sa_std_multipart_builder_new(&out_handle: ptr) -> i32
@extern sa_std_multipart_builder_add_field(handle: u64, &name: ptr, name_len: u64, &value: ptr, value_len: u64) -> i32
@extern sa_std_multipart_builder_content_type(handle: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32
@extern sa_std_multipart_builder_finish(handle: u64, &out_handle: ptr) -> i32
@extern sa_std_multipart_buffer_data(buffer: u64) -> &ptr
@extern sa_std_multipart_buffer_len(buffer: u64) -> u64
@main() -> i32:
L_ENTRY:
    h = stack_alloc 8
    store h+0, 0 as u64
    ho = ptr_add h, 0
    st = call @sa_std_multipart_parse(&BODY, 158, &CT, 31, &ho)
    bad = ne st, 0
    br bad -> L_FAIL, L_CNT
L_CNT:
    hv = load h+0 as u64
    cnt = call @sa_std_multipart_count(hv)
    okc = eq cnt, 2
    br okc -> L_FN, L_FAIL
L_FN:
    fb = stack_alloc 64
    fl = stack_alloc 8
    store fl+0, 9 as u64
    hv2 = load h+0 as u64
    fbo = ptr_add fb, 0
    flo = ptr_add fl, 0
    st2 = call @sa_std_multipart_part_filename(hv2, 0, &fbo, 64, &flo)
    okabs = eq st2, 100
    br okabs -> L_NAME, L_FAIL
L_NAME:
    flv = load fl+0 as u64
    okfl = eq flv, 0
    br okfl -> L_NAME2, L_FAIL
L_NAME2:
    hv3 = load h+0 as u64
    fbo2 = ptr_add fb, 0
    flo2 = ptr_add fl, 0
    st3 = call @sa_std_multipart_part_name(hv3, 1, &fbo2, 64, &flo2)
    bad3 = ne st3, 0
    br bad3 -> L_FAIL, L_NLEN
L_NLEN:
    nlv = load fl+0 as u64
    okn = eq nlv, 1
    br okn -> L_BUILD, L_FAIL
L_BUILD:
    b = stack_alloc 8
    store b+0, 0 as u64
    bo = ptr_add b, 0
    st4 = call @sa_std_multipart_builder_new(&bo)
    bad4 = ne st4, 0
    br bad4 -> L_FAIL, L_ADD
L_ADD:
    bv = load b+0 as u64
    st5 = call @sa_std_multipart_builder_add_field(bv, &NAME_A, 1, &V1, 1)
    bad5 = ne st5, 0
    br bad5 -> L_FAIL, L_CT
L_CT:
    ctb = stack_alloc 128
    ctl = stack_alloc 8
    store ctl+0, 0 as u64
    bv2 = load b+0 as u64
    ctbo = ptr_add ctb, 0
    ctlo = ptr_add ctl, 0
    st6 = call @sa_std_multipart_builder_content_type(bv2, &ctbo, 128, &ctlo)
    bad6 = ne st6, 0
    br bad6 -> L_FAIL, L_FIN
L_FIN:
    buf = stack_alloc 8
    store buf+0, 0 as u64
    bv3 = load b+0 as u64
    bufo = ptr_add buf, 0
    st7 = call @sa_std_multipart_builder_finish(bv3, &bufo)
    bad7 = ne st7, 0
    br bad7 -> L_FAIL, L_LATE
L_LATE:
    bv4 = load b+0 as u64
    st8 = call @sa_std_multipart_builder_add_field(bv4, &NAME_A, 1, &V1, 1)
    oklate = eq st8, 1
    br oklate -> L_REPARSE, L_FAIL
L_REPARSE:
    bufv = load buf+0 as u64
    blen = call @sa_std_multipart_buffer_len(bufv)
    bufv2 = load buf+0 as u64
    bdata = call @sa_std_multipart_buffer_data(bufv2)
    ctlv = load ctl+0 as u64
    h2 = stack_alloc 8
    store h2+0, 0 as u64
    h2o = ptr_add h2, 0
    ctbp = ptr_add ctb, 0
    st9 = call @sa_std_multipart_parse(&bdata, blen, &ctbp, ctlv, &h2o)
    bad9 = ne st9, 0
    br bad9 -> L_FAIL, L_CNT2
L_CNT2:
    h2v = load h2+0 as u64
    cnt2 = call @sa_std_multipart_count(h2v)
    okc2 = eq cnt2, 1
    br okc2 -> L_BODY, L_FAIL
L_BODY:
    bp = stack_alloc 8
    store bp+0, 0 as ptr
    bl = stack_alloc 8
    store bl+0, 0 as u64
    h2v2 = load h2+0 as u64
    bpo = ptr_add bp, 0
    blo = ptr_add bl, 0
    st10 = call @sa_std_multipart_part_body(h2v2, 0, &bpo, &blo)
    bad10 = ne st10, 0
    br bad10 -> L_FAIL, L_BLEN
L_BLEN:
    blv = load bl+0 as u64
    okb = eq blv, 1
    br okb -> L_OK, L_FAIL
L_OK:
    return 42
L_FAIL:
    return 0
|}
    "console.log(e.main())" "42";
  check_imports "cap_fs fd_open module granted"
    ("@extern fd_open(p: ptr, n: u64) -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    r = call @fd_open(0, 1)\n    return r\n")
    "{sa_cap_fs:{fd_open:(p,n)=>41n}}"
    "console.log(e.f().toString())" "41";
  check_link_fail "cap_fs fd_open ungranted link fails loud"
    ("@extern fd_open(p: ptr, n: u64) -> i64\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    r = call @fd_open(0, 1)\n    return r\n")
    "{sa:{fd_open:(p,n)=>41n}}";
  check_imports "cap_host npm module granted"
    ("@extern npm_totalmem() -> u64\n"
     ^ "@f() -> u64:\nL_ENTRY:\n    r = call @npm_totalmem()\n    return r\n")
    "{sa_cap_host:{npm_totalmem:()=>42n}}"
    "console.log(e.f().toString())" "42";
  check_glue "glue ungranted cap_host loud"
    ("@extern npm_totalmem() -> u64\n"
     ^ "@f() -> u64:\nL_ENTRY:\n    r = call @npm_totalmem()\n    return r\n")
    ("try{await instantiateSaWasm(bytes,{npm_totalmem:()=>1n},[]);"
     ^ "console.log('linked')}catch(e){console.log(e.message)}")
    "sa-wasm: capability not granted: cap_host";
  (* Cluster 14: glue default host (npm/js-handle/fd/http) *)
  check_glue "default host npm os path util"
    {|
@const ABS = utf8:"/a/b"
@const REL = utf8:"rel"
@extern npm_totalmem() -> u64
@extern npm_parallelism() -> u64
@extern npm_isabs(&p: ptr, p_len: u64) -> u32
@extern npm_iseq(&a: ptr, a_len: u64, &b: ptr, b_len: u64) -> u32
@main() -> i32:
L_ENTRY:
    t = call @npm_totalmem()
    ok1 = ugt t, 0
    n = call @npm_parallelism()
    ok2 = uge n, 1
    r1 = call @npm_isabs(&ABS, 4)
    ok3 = eq r1, 1
    r2 = call @npm_isabs(&REL, 3)
    ok4 = eq r2, 0
    r3 = call @npm_iseq(&ABS, 4, &ABS, 4)
    ok5 = eq r3, 1
    r4 = call @npm_iseq(&ABS, 4, &REL, 3)
    ok6 = eq r4, 0
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    ok = eq sum, 6
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_host']);"
     ^ "console.log(api.instance.exports.main())")
    "42";
  check_glue "default host ee hash userinfo handles"
    {|
@const ALG = utf8:"sha256"
@const DATA = utf8:"abc"
@extern ee_new() -> blob_handle
@extern ee_max_listeners(self: blob_handle) -> i32
@extern hash_new(&alg: ptr, alg_len: u64) -> blob_handle
@extern hash_update(self: blob_handle, &data: ptr, data_len: u64) -> blob_handle
@extern hash_digest(self: blob_handle) -> blob_handle
@extern buf_length(self: blob_handle) -> i32
@extern os_user_info() -> blob_handle
@extern ui_username(self: blob_handle, buf: ptr, cap: u64, len_ptr: ptr) -> i32
@extern sa_js_value_release(handle: blob_handle) -> i32
@main() -> i32:
L_ENTRY:
    e = call @ee_new()
    m = call @ee_max_listeners(e)
    ok1 = eq m, 10
    h = call @hash_new(&ALG, 6)
    h2 = call @hash_update(h, &DATA, 3)
    d = call @hash_digest(h2)
    n = call @buf_length(d)
    ok2 = eq n, 32
    ui = call @os_user_info()
    buf = stack_alloc 64
    len_slot = stack_alloc 8
    st1 = call @ui_username(ui, buf, 0, len_slot)
    ok3 = eq st1, 1
    n1 = load len_slot+0 as u64
    ok4 = uge n1, 1
    st2 = call @ui_username(ui, buf, 64, len_slot)
    ok5 = eq st2, 0
    r1 = call @sa_js_value_release(e)
    r2 = call @sa_js_value_release(d)
    ok6 = eq r1, 0
    ok7 = eq r2, 0
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    sum = add sum, ok7
    ok = eq sum, 7
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_host'],"
     ^ "{username:'sa-tester'});"
     ^ "console.log(api.instance.exports.main())")
    "42";
  check_glue "default host js callback queue"
    {|
@const CB_VT = vtable { invoke = @cb_double }
@const EV = utf8:"tick"
@extern ee_new() -> blob_handle
@extern ee_on(self: blob_handle, &ev: ptr, ev_len: u64, cb: blob_handle) -> blob_handle
@extern ee_emit(self: blob_handle, &ev: ptr, ev_len: u64, arg: f64) -> i32
@extern sa_js_make_callback(fn: u64) -> blob_handle
@extern sa_js_callback_poll(fn_out: ptr, argc_out: ptr, args_out: ptr) -> i64
@extern sa_js_value_release(handle: blob_handle) -> i32
@cb_double(x: f64) -> f64:
L_ENTRY:
    r = fadd x, x
    !x
    return r
@main() -> i32:
L_ENTRY:
    e = call @ee_new()
    vt = &CB_VT
    fp0 = load vt+0 as u64
    cb = call @sa_js_make_callback(fp0)
    e2 = call @ee_on(e, &EV, 4, cb)
    fn_slot = stack_alloc 8
    argc_slot = stack_alloc 8
    args_slot = stack_alloc 64
    store fn_slot+0, 0 as i64
    store argc_slot+0, 0 as i64
    p0 = call @sa_js_callback_poll(fn_slot, argc_slot, args_slot)
    ok1 = eq p0, 0
    seven_i = 7 as i32
    seven = sitofp seven_i as f64
    em1 = call @ee_emit(e, &EV, 4, seven)
    ok2 = eq em1, 1
    p1 = call @sa_js_callback_poll(fn_slot, argc_slot, args_slot)
    ok3 = eq p1, 1
    fp1 = load fn_slot+0 as ptr
    argc1 = load argc_slot+0 as i64
    ok4 = eq argc1, 1
    arg1 = load args_slot+0 as f64
    v1 = call_indirect fp1(arg1)
    fourteen_i = 14 as i32
    fourteen = sitofp fourteen_i as f64
    ok5 = fcmp_eq v1, fourteen
    p2 = call @sa_js_callback_poll(fn_slot, argc_slot, args_slot)
    ok6 = eq p2, 0
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    ok = eq sum, 6
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_host']);"
     ^ "console.log(api.instance.exports.main())")
    "42";
  check_glue "default host fd node fs sync"
    {|
@const NULL_PATH = utf8:"/dev/null\0"
@const NO_PATH = utf8:"/nonexistent-sa-wasm-14\0"
@extern fd_open(*path: ptr) -> i32
@extern fd_read(fd: i32) -> i32
@extern fd_close(fd: i32) -> i32
@main() -> i32:
L_ENTRY:
    fd = call @fd_open(*NULL_PATH)
    ok1 = ne fd, 0
    ok1b = ne fd, -1
    n = call @fd_read(fd)
    ok2 = eq n, 0
    c = call @fd_close(fd)
    ok3 = eq c, 0
    bad = call @fd_open(*NO_PATH)
    ok4 = eq bad, -1
    c2 = call @fd_close(fd)
    ok5 = eq c2, -1
    sum = add ok1, ok1b
    sum = add sum, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    ok = eq sum, 6
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_fs']);"
     ^ "console.log(api.instance.exports.main())")
    "42";
  check_glue "default host http client sync local server"
    {|
@const URL = utf8:"http://127.0.0.1:18091/echo"
@extern sa_http_client_new(use_tls: u8, &out_client: ptr) -> u32
@extern sa_http_client_req_new(client: ptr, method: u8, &url: ptr, url_len: u64, &out_req: ptr) -> u32
@extern sa_http_client_req_send(req: ptr, &out_resp: ptr) -> u32
@extern sa_http_client_resp_status(resp: ptr) -> u16
@extern sa_http_client_resp_body_reader(resp: ptr, &out_reader: ptr) -> u32
@extern sa_http_client_resp_read_chunk(reader: ptr, &buf: ptr, cap: u64, &out_len: ptr) -> u32
@extern sa_http_client_resp_free(^resp: ptr) -> u32
@extern sa_http_client_body_reader_free(^reader: ptr) -> u32
@extern sa_http_client_req_free(^req: ptr) -> u32
@extern sa_http_client_free(^client: ptr) -> u32
@main() -> i32:
L_ENTRY:
    cslot = stack_alloc 8
    qslot = stack_alloc 8
    rslot = stack_alloc 8
    dslot = stack_alloc 8
    lslot = stack_alloc 8
    buf = stack_alloc 64
    store cslot+0, 0 as u64
    store qslot+0, 0 as u64
    store rslot+0, 0 as u64
    store dslot+0, 0 as u64
    store lslot+0, 0 as u64
    co = ptr_add cslot, 0
    st1 = call @sa_http_client_new(0, &co)
    ok1 = eq st1, 0
    client = load cslot+0 as u64
    qo = ptr_add qslot, 0
    st2 = call @sa_http_client_req_new(client, 1, &URL, 27, &qo)
    ok2 = eq st2, 0
    req = load qslot+0 as u64
    ro = ptr_add rslot, 0
    st3 = call @sa_http_client_req_send(req, &ro)
    ok3 = eq st3, 0
    resp = load rslot+0 as u64
    status = call @sa_http_client_resp_status(resp)
    ok4 = eq status, 200
    do_ = ptr_add dslot, 0
    st4 = call @sa_http_client_resp_body_reader(resp, &do_)
    ok5 = eq st4, 0
    reader = load dslot+0 as u64
    bo = ptr_add buf, 0
    lo = ptr_add lslot, 0
    st5 = call @sa_http_client_resp_read_chunk(reader, &bo, 64, &lo)
    ok6 = eq st5, 0
    n = load lslot+0 as u64
    ok7 = eq n, 2
    b0 = load buf+0 as u8
    w0 = zext b0 as u64
    ok8 = eq w0, 111
    b1 = load buf+1 as u8
    w1 = zext b1 as u64
    ok9 = eq w1, 107
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    sum = add sum, ok7
    sum = add sum, ok8
    sum = add sum, ok9
    ok = eq sum, 9
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("import {spawn} from 'node:child_process';"
     ^ "const srv=spawn(process.execPath,['-e',\"require('http')"
     ^ ".createServer((q,s)=>s.end('ok')).listen(18091,'127.0.0.1')\"],"
     ^ "{stdio:'ignore'});"
     ^ "await new Promise(r=>setTimeout(r,300));"
     ^ "try{const api=await instantiateSaWasm(bytes,{},['cap_net']);"
     ^ "console.log(api.instance.exports.main())}"
     ^ "finally{srv.kill()}")
    "42";
  check_glue "default host http server loud unavailable"
    ("@extern sa_http_server_new(&out_server: ptr) -> u32\n"
     ^ "@f() -> u32:\nL_ENTRY:\n    slot = stack_alloc 8\n"
     ^ "    so = ptr_add slot, 0\n"
     ^ "    r = call @sa_http_server_new(&so)\n    return r\n")
    ("try{await instantiateSaWasm(bytes,{},['cap_net']);"
     ^ "console.log('linked')}catch(e){console.log(e.message)}")
    ("sa-wasm: sync http server unavailable in glue default host "
     ^ "(accept cannot block): sa_http_server_new; "
     ^ "seed options.httpServerRequests or supply "
     ^ "host.sa_http_server_new");
  check_glue "default host disabled missing loud"
    ("@extern npm_totalmem() -> u64\n"
     ^ "@f() -> u64:\nL_ENTRY:\n    r = call @npm_totalmem()\n"
     ^ "    return r\n")
    ("try{await instantiateSaWasm(bytes,{},['cap_host'],"
     ^ "{defaultHost:false});console.log('linked')}"
     ^ "catch(e){console.log(e.message)}")
    "sa-wasm: missing host extern: npm_totalmem";

  check_glue "default host signal/dl/sqlite synthetic"
    {|
@const LIB = utf8:"libdemo.so\0"
@const SYM = utf8:"demo_entry\0"
@extern signal(sig: i32, handler: ptr) -> i32
@extern dlopen(*path: ptr, flags: i32) -> ptr
@extern dlsym(*handle: ptr, *symbol: ptr) -> ptr
@extern dlclose(*handle: ptr) -> i32
@extern sqlite3_prepare(*db: ptr, *sql: ptr, len: i32, *out: ptr) -> i32
@extern sqlite3_step(*stmt: ptr) -> i32
@extern sqlite3_finalize(*stmt: ptr) -> i32
@main() -> i32:
L_ENTRY:
    slot = stack_alloc 8
    store slot+0, 0 as u64
    r1 = call @signal(2, 0)
    ok1 = eq r1, 2
    bad = call @signal(0, 0)
    ok2 = eq bad, -1
    h = call @dlopen(*LIB, 2)
    ok3 = ne h, 0
    sym = call @dlsym(*h, *SYM)
    ok4 = ne sym, 0
    sym2 = call @dlsym(*h, *SYM)
    ok5 = eq sym, sym2
    closed = call @dlclose(*h)
    ok6 = eq closed, 0
    prep = call @sqlite3_prepare(*slot, *LIB, 4, *slot)
    ok7 = eq prep, 0
    step = call @sqlite3_step(*slot)
    ok8 = eq step, 101
    fin = call @sqlite3_finalize(*slot)
    ok9 = eq fin, 0
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    sum = add sum, ok7
    sum = add sum, ok8
    sum = add sum, ok9
    ok = eq sum, 9
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs','cap_host']);"
     ^ "console.log(api.instance.exports.main())")
    "42";
  check_glue "default host http server seeded queue"
    {|
@const HOST = utf8:"127.0.0.1"
@const HDR = utf8:"content-type"
@const CHUNK = utf8:"data: first\n\n"
@extern sa_http_server_new(&out_server: ptr) -> u32
@extern sa_http_server_start(server: ptr, &host: ptr, host_len: u64, port: u16) -> u32
@extern sa_http_server_accept(server: ptr, &out_req: ptr) -> u32
@extern sa_http_server_req_get_path(req: ptr, &out_path: ptr, &out_len: ptr) -> u32
@extern sa_http_server_req_get_header(req: ptr, &key: ptr, key_len: u64, &out_val: ptr, &out_len: ptr) -> u32
@extern sa_http_server_resp_stream_new(req: ptr, status: u16, &out_resp: ptr) -> u32
@extern sa_http_server_resp_stream_write(resp: ptr, &body: ptr, body_len: u64) -> u32
@extern sa_http_server_resp_stream_end(resp: ptr) -> u32
@extern sa_http_server_resp_stream_free(^resp: ptr) -> u32
@extern sa_http_server_req_free(^req: ptr) -> u32
@extern sa_http_server_free(^server: ptr) -> u32
@main() -> i32:
L_ENTRY:
    sslot = stack_alloc 8
    rslot = stack_alloc 8
    pslot = stack_alloc 8
    lslot = stack_alloc 8
    hslot = stack_alloc 8
    hlslot = stack_alloc 8
    wslot = stack_alloc 8
    store sslot+0, 0 as u64
    store rslot+0, 0 as u64
    so = ptr_add sslot, 0
    st1 = call @sa_http_server_new(&so)
    server = load sslot+0 as u64
    st2 = call @sa_http_server_start(server, &HOST, 9, 18091)
    ro = ptr_add rslot, 0
    st3 = call @sa_http_server_accept(server, &ro)
    req = load rslot+0 as u64
    po = ptr_add pslot, 0
    lo = ptr_add lslot, 0
    st4 = call @sa_http_server_req_get_path(req, &po, &lo)
    plen = load lslot+0 as u64
    ho = ptr_add hslot, 0
    hlo = ptr_add hlslot, 0
    st5 = call @sa_http_server_req_get_header(req, &HDR, 12, &ho, &hlo)
    hlen = load hlslot+0 as u64
    wo = ptr_add wslot, 0
    st6 = call @sa_http_server_resp_stream_new(req, 200, &wo)
    resp = load wslot+0 as u64
    st7 = call @sa_http_server_resp_stream_write(resp, &CHUNK, 13)
    st8 = call @sa_http_server_resp_stream_end(resp)
    sum = add st1, st2
    sum = add sum, st3
    sum = add sum, st4
    sum = add sum, st5
    sum = add sum, st6
    sum = add sum, st7
    sum = add sum, st8
    ok1 = eq sum, 0
    ok2 = eq plen, 7
    ok3 = eq hlen, 10
    ok = and ok1, ok2
    ok = and ok, ok3
    call @sa_http_server_resp_stream_free(^resp)
    call @sa_http_server_req_free(^req)
    call @sa_http_server_free(^server)
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_net'],"
     ^ "{httpServerRequests:[{path:'/stream',"
     ^ "headers:{'Content-Type':'text/plain'},body:''}]});"
     ^ "const rc=api.instance.exports.main();"
     ^ "const rs=api.httpServerResponses();"
     ^ "console.log(rc+':'+rs.length+':'+rs[0].status+':'"
     ^ "+JSON.stringify(rs[0].body))")
    "42:1:200:\"data: first\\n\\n\"";
  (* Cluster 16: glue slimming -- default-host faces only for
     externs the module imports. *)
  let glue_has glue sub =
    let n = String.length glue and m = String.length sub in
    let rec go i = i + m <= n
      && (String.sub glue i m = sub || go (i + 1)) in
    m = 0 || go 0 in
  let glue_of src = Emit_wasm.emit_glue (Flattener.parse_string src) in
  let g0 = glue_of {|
@main() -> i32:
L_ENTRY:
    return 42
|} in
  report "glue slim no-extern drops default host"
    (* 6015 at cluster 27; names/glue-stream source-form
       helpers (Module/streaming entry) add ~1.8k;
       glue free-list api.memAlloc/memFree adds ~0.9k,
       measured 9492 *)
    (String.length g0 < 13000
     && not (glue_has g0 "saDefaultHost")
     && not (glue_has g0 "saSha256")
     && glue_has g0 "defaultHostExterns = []")
    (Printf.sprintf "glue %d bytes" (String.length g0));
  let g1 = glue_of {|
@const ABS = utf8:"/a/b"
@extern npm_isabs(&p: ptr, p_len: u64) -> u32
@main() -> i32:
L_ENTRY:
    r = call @npm_isabs(&ABS, 4)
    return r
|} in
  report "glue slim npm-only face"
    (glue_has g1 "npm_isabs:"
     && not (glue_has g1 "fd_open:")
     && not (glue_has g1 "sa_http_client_req_send:")
     && not (glue_has g1 "saSha256")
     && String.length g1 < 13500)
    (Printf.sprintf "glue %d bytes" (String.length g1));
  let g2 = glue_of {|
@const ALG = utf8:"sha256"
@extern hash_new(&alg: ptr, alg_len: u64) -> blob_handle
@extern hash_digest(self: blob_handle) -> blob_handle
@main() -> i32:
L_ENTRY:
    h = call @hash_new(&ALG, 6)
    d = call @hash_digest(h)
    return 42
|} in
  report "glue slim hash keeps sha256 only"
    (glue_has g2 "saSha256" && glue_has g2 "hash_digest:"
     && not (glue_has g2 "fd_open:")
     && not (glue_has g2 "npm_totalmem:"))
    (Printf.sprintf "glue %d bytes" (String.length g2));
  (* Cluster 17: fallthrough dispatch -- transfer to the next
     block emits nothing; conditional dispatch only on the
     non-next side.  Probes cover loop fallthrough, br with
     then=next, and br_null with null=next. *)
  check_run "fallthrough loop sum" {|
@main() -> i32:
L_ENTRY:
    i = add 0, 0
    acc = add 0, 0
    jmp L_LOOP
L_LOOP:
    done = sge i, 100
    br done -> L_DONE, L_BODY
L_BODY:
    !done
    acc = add acc, i
    i = add i, 1
    jmp L_LOOP
L_DONE:
    !done
    !i
    ok = eq acc, 4950
    !acc
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 42
L_ERR:
    !ok
    return 1
|} "console.log(e.main())" "42";
  check_run "fallthrough br else-next" {|
@pick(n: i64) -> i64:
L_ENTRY:
    big = sgt n, 10
    br big -> L_BIG, L_SMALL
L_SMALL:
    !big
    return 1
L_BIG:
    !big
    return 2
@main() -> i32:
L_ENTRY:
    a = call @pick(5)
    b = call @pick(50)
    s = add a, b
    !a
    !b
    r = add s, 39
    !s
    return r
|} "console.log(e.main())" "42";
  check_run "fallthrough br_null null-next" {|
@pick(p: ptr) -> i64:
L_ENTRY:
    br_null p -> L_NULL, L_NOTNULL
L_NULL:
    return 40
L_NOTNULL:
    return 2
@main() -> i32:
L_ENTRY:
    a = call @pick(0)
    b = call @pick(1024)
    s = add a, b
    !a
    !b
    return s
|} "console.log(e.main())" "42";
  (* Cluster 18: structured control flow -- nested loops with
     a far break out of both, sequential loops, and an
     irreducible entry-into-loop-middle shape that must fall
     back to dispatch (counted in sa.controlflow, not silent)
     and still run correctly. *)
  let check_cf name src want =
    match
      (try Ok (Emit_wasm.emit_wasm (Flattener.parse_string src))
       with e -> Error (Printexc.to_string e))
    with
    | Error msg -> report name false ("emit: " ^ msg)
    | Ok wasm ->
        let found =
          let n = String.length wasm and m = String.length want in
          let rec go i =
            i + m <= n && (String.sub wasm i m = want || go (i + 1)) in
          go 0 in
        report name found ("want controlflow " ^ want)
  in
  let nested_src = {|
@main() -> i32:
L_ENTRY:
    i = add 0, 0
    acc = add 0, 0
    jmp L_OUTER
L_OUTER:
    odone = sge i, 100
    br odone -> L_DONE, L_OINIT
L_OINIT:
    !odone
    j = add 0, 0
    jmp L_INNER
L_INNER:
    idone = sge j, 100
    br idone -> L_OEND, L_IBODY
L_IBODY:
    !idone
    acc = add acc, 1
    hit = eq acc, 7
    br hit -> L_DONE, L_ICONT
L_ICONT:
    !hit
    j = add j, 1
    jmp L_INNER
L_OEND:
    !idone
    i = add i, 1
    jmp L_OUTER
L_DONE:
    r = add acc, 35
    !acc
    return r
|} in
  check_run "structured nested loops far break" nested_src
    "console.log(e.main())" "42";
  check_cf "structured nested counted structured" nested_src
    "s=1 d=0";
  check_run "structured sequential loops" {|
@main() -> i32:
L_ENTRY:
    i = add 0, 0
    acc = add 0, 0
    jmp L_LOOP1
L_LOOP1:
    done = sge i, 10
    br done -> L_MID, L_BODY1
L_BODY1:
    !done
    acc = add acc, i
    i = add i, 1
    jmp L_LOOP1
L_MID:
    !done
    i = add 0, 0
    jmp L_LOOP2
L_LOOP2:
    done2 = sge i, 10
    br done2 -> L_DONE, L_BODY2
L_BODY2:
    !done2
    acc = add acc, i
    i = add i, 1
    jmp L_LOOP2
L_DONE:
    !done2
    r = sub acc, 48
    !acc
    return r
|} "console.log(e.main())" "42";
  let irreducible_src = {|
@main() -> i32:
L_ENTRY:
    i = add 0, 0
    acc = add 0, 0
    c = eq i, 0
    br c -> L_MID, L_LOOP
L_LOOP:
    done = sge i, 3
    br done -> L_DONE, L_BODY
L_MID:
    acc = add acc, 10
    jmp L_BODY
L_BODY:
    acc = add acc, 1
    i = add i, 1
    jmp L_LOOP
L_DONE:
    r = add acc, 29
    !acc
    return r
|} in
  check_run "irreducible fallback dispatch runs" irreducible_src
    "console.log(e.main())" "42";
  check_cf "irreducible counted dispatch" irreducible_src
    "s=0 d=1";
  (* Code-section slim: mega function (600 diamonds, 1800+
     blocks, >128 slots) must stay structured and coalesce
     via interval coloring -- the old dominator matrix /
     list-set interference made ococ-scale functions OOM
     or skip both passes. *)
  let mega_src =
    let b = Buffer.create 65536 in
    Buffer.add_string b
      "@main() -> i32:\nL_ENTRY:\n    acc = add 0, 0\n";
    for i = 0 to 599 do
      Printf.bprintf b
        "    ok%d = sgt acc, %d\n    br ok%d -> L_Y%d, L_N%d\n"
        i (i mod 97) i i i;
      Printf.bprintf b "L_Y%d:\n    a%d = add acc, 1\n    jmp L_J%d\n"
        i i i;
      Printf.bprintf b "L_N%d:\n    a%d = add acc, 1\n" i i;
      Printf.bprintf b "L_J%d:\n    acc = add a%d, 0\n" i i
    done;
    Buffer.add_string b
      "    r = sub acc, 558\n    !acc\n    return r\n";
    Buffer.contents b in
  check_run "mega structured interval-coalesce runs" mega_src
    "console.log(e.main())" "42";
  check_cf "mega counted structured" mega_src "s=1 d=0";
  (* Cluster 19: locals coalescing -- disjoint-lifetime temps
     share one slot (counted in sa.controlflow), simultaneously
     live names never merge. *)
  let chain_src = {|
@main() -> i32:
L_ENTRY:
    a = add 20, 22
    b = add a, 0
    c = add b, 0
    r = add c, 0
    return r
|} in
  check_run "coalesce disjoint temps run" chain_src
    "console.log(e.main())" "42";
  check_cf "coalesce disjoint temps counted" chain_src
    "l=4>1";
  let live2_src = {|
@main() -> i32:
L_ENTRY:
    a = add 20, 0
    b = add 22, 0
    r = add a, b
    return r
|} in
  check_run "coalesce live pair run" live2_src
    "console.log(e.main())" "42";
  check_cf "coalesce live pair counted" live2_src
    "l=3>2";
  (* Cluster 20: const pool dedup -- identical byte consts
     share one static copy, a Utf8 suffix shares the tail. *)
  let dedup_src =
    "@const A = utf8:\"hello world\"\n"
    ^ "@const B = utf8:\"hello world\"\n"
    ^ "@f() -> i64:\nL_ENTRY:\n    p = &A\n    q = &B\n"
    ^ "    d = sub q, p\n    a = load p+0 as u8\n"
    ^ "    s = add a, d\n    return s\n" in
  check_run "const dedup identical share addr" dedup_src
    "console.log(e.f().toString())" "104";
  check_run "const byte pack tight no align pad"
    ("@const A = utf8:\"hello\"\n"
     ^ "@const B = utf8:\"Z\"\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    p = &A\n    q = &B\n"
     ^ "    d = sub q, p\n    a = load q+0 as u8\n"
     ^ "    s = add a, d\n    return s\n")
    "console.log(e.f().toString())" "95";
  let suffix_src =
    "@const A = utf8:\"hello\"\n"
    ^ "@const B = utf8:\"llo\"\n"
    ^ "@f() -> i64:\nL_ENTRY:\n    p = &A\n    q = &B\n"
    ^ "    d = sub q, p\n    a = load q+0 as u8\n"
    ^ "    s = add a, d\n    return s\n" in
  check_run "const dedup utf8 suffix shares tail" suffix_src
    "console.log(e.f().toString())" "110";
  (* Cluster 21: peephole identities -- loop break fallthrough,
     const-identity binops, same-slot self ops, wrap/extend
     roundtrip; results must be unchanged. *)
  check_run "peephole loop break value" {|
@main() -> i32:
L_ENTRY:
    i = add 0, 0
    s = add 0, 0
    jmp L_LOOP
L_LOOP:
    done = sge i, 10
    br done -> L_DONE, L_BODY
L_BODY:
    !done
    s = add s, i
    i = add i, 1
    jmp L_LOOP
L_DONE:
    !done
    r = trunc s as i32
    return r
|} "console.log(e.main())" "45";
  check_run "peephole const identity chain" {|
@f(x: i64) -> i64:
L_ENTRY:
    a = add x, 0
    b = sub a, 0
    c = or b, 0
    d = xor c, 0
    e = and d, -1
    g = shl e, 0
    return g
|} "console.log(e.f(42n).toString())" "42";
  check_run "peephole self sub eq" {|
@f(x: i64) -> i64:
L_ENTRY:
    d = sub x, x
    q = eq x, x
    q64 = zext q as i64
    r = add d, q64
    s = add r, 41
    return s
|} "console.log(e.f(123456789n).toString())" "42";
  check_run "peephole wrap extend roundtrip" {|
@f(x: i64) -> i64:
L_ENTRY:
    t = trunc x as i32
    z = zext t as i64
    s = trunc z as i32
    w = zext s as i64
    return w
|} "console.log(e.f(4294967295n).toString())" "4294967295";
  (* Cluster 22: block-local copy/constant propagation --
     const forwarding into a fold, copy forwarding into a
     self-sub, dead store overwritten before read, and a
     loop-carried value that must NOT be forwarded across
     the block boundary. *)
  check_run "propagate const fold" {|
@f(x: i64) -> i64:
L_ENTRY:
    a = add 20, 0
    b = add a, 22
    c = add b, x
    return c
|} "console.log(e.f(0n).toString())" "42";
  check_run "propagate copy self sub" {|
@f(x: i64) -> i64:
L_ENTRY:
    a = add x, 0
    d = sub a, x
    r = add d, 42
    return r
|} "console.log(e.f(987654321n).toString())" "42";
  check_run "propagate dead store" {|
@f(x: i64) -> i64:
L_ENTRY:
    a = add 1, 0
    a = add x, 41
    return a
|} "console.log(e.f(1n).toString())" "42";
  check_run "propagate loop carried not forwarded" {|
@main() -> i32:
L_ENTRY:
    i = add 0, 0
    s = add 0, 0
    jmp L_LOOP
L_LOOP:
    done = sge i, 5
    br done -> L_DONE, L_BODY
L_BODY:
    !done
    s = add s, 2
    i = add i, 1
    jmp L_LOOP
L_DONE:
    !done
    r = add s, 32
    t = trunc r as i32
    return t
|} "console.log(e.main())" "42";
  (* cluster 23: multi-use small inline *)
  check_shrink "inline multi-use small leaf"
    ("@leaf(a: i64) -> i64:\nL_ENTRY:\n    s = add a, a\n    return s\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    x = call @leaf(3)\n"
     ^ "    y = call @leaf(x)\n    z = call @leaf(y)\n"
     ^ "    r = add z, 18\n    return r\n")
    "{}" "console.log(e.main().toString())" "42" [3];
  Unix.putenv "SA_WASM_INLINE_MULTI_MAX" "8";
  check_run "inline multi-use branch labels per site" {|
@pick(a: i64) -> i64:
L_ENTRY:
    c = slt a, 0
    br c -> L_NEG, L_POS
L_NEG:
    r = sub 0, a
    return r
L_POS:
    return a
@main() -> i64:
L_ENTRY:
    x = call @pick(-20)
    y = call @pick(22)
    r = add x, y
    return r
|} "console.log(e.main().toString())" "42";
  Unix.putenv "SA_WASM_INLINE_MULTI_MAX" "4";
  check_run "inline multi-use void store" {|
@bump(p: ptr) -> void:
L_ENTRY:
    v = load p+0 as i64
    v2 = add v, 1
    store p+0, v2 as i64
    return
@main() -> i64:
L_ENTRY:
    slot = alloc 8
    store slot+0, 40 as i64
    call @bump(slot)
    call @bump(slot)
    r = load slot+0 as i64
    return r
|} "console.log(e.main().toString())" "42";
  check_run "inline multi-use large body stays call" {|
@big(a: i64) -> i64:
L_ENTRY:
    a1 = add a, 1
    a2 = add a1, 2
    a3 = add a2, 3
    a4 = add a3, 4
    a5 = add a4, 5
    return a5
@main() -> i64:
L_ENTRY:
    x = call @big(10)
    y = call @big(x)
    r = add y, 2
    return r
|} "console.log(e.main().toString())" "42";
  (* cluster 24: compact metadata sections by default,
     SA_WASM_METADATA=full restores verbose payloads *)
  let contains hay needle =
    let n = String.length hay and m = String.length needle in
    let rec go i =
      i + m <= n && (String.sub hay i m = needle || go (i + 1)) in
    go 0 in
  let meta_src =
    "@main() -> i64:\nL_ENTRY:\n    return 42\n" in
  let compact =
    Emit_wasm.emit_wasm (Flattener.parse_string meta_src) in
  report "metadata compact layout section"
    (contains compact "sa.layout"
     && contains compact "v1 adt8 arr16 clo16"
     && not (contains compact "payload words"))
    "compact layout payload missing or verbose text present";
  report "metadata compact controlflow section"
    (contains compact "sa.controlflow" && contains compact "s="
     && not (contains compact "structured_funcs="))
    "compact controlflow payload missing or verbose text present";
  Unix.putenv "SA_WASM_METADATA" "full";
  let full = Emit_wasm.emit_wasm (Flattener.parse_string meta_src) in
  Unix.putenv "SA_WASM_METADATA" "compact";
  report "metadata full env restores verbose and grows"
    (contains full "payload words"
     && contains full "structured_funcs="
     && String.length full > String.length compact + 100)
    (Printf.sprintf "full=%d compact=%d"
       (String.length full) (String.length compact));
  (* cluster 25: web host (localStorage virtual FS, fetch
     async face, seeded prefetch, websocket/SSE handle tables).
     Node side uses a Map-backed localStorage shim; Chrome
     real-browser probe is in the cluster evidence. *)
  let shim_js =
    "const store=new Map();"
    ^ "const shim={getItem:k=>store.has(k)?store.get(k):null,"
    ^ "setItem:(k,v)=>store.set(k,String(v)),"
    ^ "removeItem:k=>store.delete(k),"
    ^ "key:i=>[...store.keys()][i]??null,"
    ^ "get length(){return store.size}};" in
  let webfs_src = {|
@const P = utf8:"notes/hello.txt"
@const DATA = utf8:"hello-web"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@extern sa_fs_read_file(&path: ptr, path_len: u64, max_bytes: u64) -> u64!
@extern sa_fs_read_buffer_len(buffer: u64) -> u64
@extern sa_fs_read_buffer_data(buffer: u64) -> &ptr
@write_it() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&P, 15, &DATA, 9)
    return st
@read_it() -> i32:
L_ENTRY:
    h = call @sa_fs_read_file(&P, 15, 1024)
    v = ? h
    n = call @sa_fs_read_buffer_len(v)
    ok1 = eq n, 9
    d = call @sa_fs_read_buffer_data(v)
    b0 = load d+0 as u8
    w0 = zext b0 as u64
    ok2 = eq w0, 104
    sum = add ok1, ok2
    ok = eq sum, 2
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|} in
  check_glue "web fs localStorage write read cross-instance prefix"
    webfs_src
    (shim_js
     ^ "const a=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'probe'});"
     ^ "const w=a.instance.exports.write_it();"
     ^ "const b=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'probe'});"
     ^ "const r=b.instance.exports.read_it();"
     ^ "const c=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'other'});"
     ^ "const miss=c.instance.exports.read_it();"
     ^ "console.log(w+','+r+','+miss+','"
     ^ "+Object.keys(b.webFsFiles()).join('|')+','"
     ^ "+[...store.keys()].join('|'))")
    "0,42,3,notes/hello.txt,sa-fs:probe|notes/hello.txt";
  check_glue "web fs quota loud file unchanged"
    webfs_src
    (shim_js
     ^ "const a=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'q',fsQuotaBytes:10000});"
     ^ "const w1=a.instance.exports.write_it();"
     ^ "const b=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'q',fsQuotaBytes:10});"
     ^ "const w2=b.instance.exports.write_it();"
     ^ "const err=String(b.hostError()).includes('quota');"
     ^ "const r=b.instance.exports.read_it();"
     ^ "console.log(w1+','+w2+','+err+','+r)")
    "0,6,true,42";
  (* flags 15 = read|write|create|truncate: the program
     writes, seeks back and reads, so it needs the read bit
     now that fd direction is enforced (write-only 14 +
     sa_fd_read = EBADF, matching interp O_WRONLY). *)
  check_glue "web fs fd sa_fd sa_fs_file faces"
    {|
@const P = utf8:"a.txt"
@const PZ = utf8:"a.txt\0"
@const DATA = utf8:"abcde"
@extern sa_fs_file_open(&path: ptr, path_len: u64, flags: u32) -> i32
@extern sa_fd_write(fd: i64, &buf: ptr, len: u64) -> i64
@extern sa_fd_read(fd: i64, &buf: ptr, cap: u64) -> i64
@extern sa_fs_file_seek(file: u64, whence: u32, offset: i64) -> i32
@extern sa_fs_file_close(file: u64) -> i32
@extern fd_open(*path: ptr) -> i32
@extern fd_read(fd: i32) -> i32
@extern fd_close(fd: i32) -> i32
@main() -> i32:
L_ENTRY:
    buf = stack_alloc 16
    fd = call @sa_fs_file_open(&P, 5, 15)
    ok1 = sgt fd, 2
    fdw = zext fd as u64
    nw = call @sa_fd_write(fdw, &DATA, 5)
    ok2 = eq nw, 5
    sk = call @sa_fs_file_seek(fdw, 0, 0)
    ok3 = eq sk, 0
    bo = ptr_add buf, 0
    nr = call @sa_fd_read(fdw, &bo, 16)
    ok4 = eq nr, 5
    b0 = load buf+0 as u8
    w0 = zext b0 as u64
    ok5 = eq w0, 97
    cl = call @sa_fs_file_close(fdw)
    ok6 = eq cl, 0
    fd2 = call @fd_open(*PZ)
    ok7 = sgt fd2, 2
    n2 = call @fd_read(fd2)
    ok8 = eq n2, 5
    c2 = call @fd_close(fd2)
    ok9 = eq c2, 0
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    sum = add sum, ok7
    sum = add sum, ok8
    sum = add sum, ok9
    ok = eq sum, 9
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'fd'});"
     ^ "console.log(api.instance.exports.main())")
    "42";
  let dir_src = {|
@const D = utf8:"a/b"
@const F = utf8:"a/b/f.txt"
@const G = utf8:"a/b/g.txt"
@const DATA = utf8:"xyz"
@extern sa_fs_mkdir_p(&path: ptr, path_len: u64) -> i32
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@extern sa_fs_read_dir_json(&path: ptr, path_len: u64, max_entries: u64) -> u64!
@extern sa_fs_dir_buffer_len(buffer: u64) -> u64
@extern sa_fs_dir_buffer_data(buffer: u64) -> &ptr
@extern sa_fs_rename(&from_path: ptr, from_len: u64, &to_path: ptr, to_len: u64) -> i32
@extern sa_fs_metadata(&path: ptr, path_len: u64) -> u64!
@extern sa_fs_metadata_len(metadata: u64) -> u64
@extern sa_fs_metadata_is_file(metadata: u64) -> u8
@extern sa_fs_metadata_free(metadata: u64) -> i32!
@extern sa_fs_remove_file(&path: ptr, path_len: u64) -> i32
@main() -> i32:
L_ENTRY:
    s1 = call @sa_fs_mkdir_p(&D, 3)
    ok1 = eq s1, 0
    s2 = call @sa_fs_write_file(&F, 9, &DATA, 3)
    ok2 = eq s2, 0
    h = call @sa_fs_read_dir_json(&D, 3, 16)
    v = ? h
    n = call @sa_fs_dir_buffer_len(v)
    ok3 = sgt n, 10
    d = call @sa_fs_dir_buffer_data(v)
    b0 = load d+0 as u8
    w0 = zext b0 as u64
    ok4 = eq w0, 123
    s3 = call @sa_fs_rename(&F, 9, &G, 9)
    ok5 = eq s3, 0
    mh = call @sa_fs_metadata(&G, 9)
    mv = ? mh
    ml = call @sa_fs_metadata_len(mv)
    ok6 = eq ml, 3
    isf = call @sa_fs_metadata_is_file(mv)
    ok7 = eq isf, 1
    mf = call @sa_fs_metadata_free(mv)
    mfv = ? mf
    ok8 = eq mfv, 0
    s4 = call @sa_fs_remove_file(&G, 9)
    ok9 = eq s4, 0
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    sum = add sum, ok7
    sum = add sum, ok8
    sum = add sum, ok9
    ok = eq sum, 9
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|} in
  check_glue "web fs dir rename metadata faces" dir_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'dir'});"
     ^ "console.log(api.instance.exports.main()+','"
     ^ "+Object.keys(api.webFsFiles()).length)")
    "42,0";
  check_glue "node fs sa_fs faces same program" dir_src
    ("import {mkdtempSync,existsSync} from 'node:fs';"
     ^ "import {tmpdir} from 'node:os';"
     ^ "import {join} from 'node:path';"
     ^ "const root=mkdtempSync(join(tmpdir(),'sa-wasm25-'));"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{fsRoot:root});"
     ^ "console.log(api.instance.exports.main()+','"
     ^ "+existsSync(join(root,'a','b')))")
    "42,true";
  check_glue "web http seeded prefetch sync unseeded loud"
    {|
@const URL = utf8:"http://example.test/x"
@extern sa_http_fetch_bytes(&url: ptr, url_len: u64, &buf: ptr, cap: u64, &out_len: ptr) -> u32
@main() -> i32:
L_ENTRY:
    buf = stack_alloc 64
    lslot = stack_alloc 8
    store lslot+0, 0 as u64
    bo = ptr_add buf, 0
    lo = ptr_add lslot, 0
    st = call @sa_http_fetch_bytes(&URL, 21, &bo, 64, &lo)
    ok1 = eq st, 0
    br ok1 -> L_OK, L_ERR
L_OK:
    n = load lslot+0 as u64
    ok2 = eq n, 6
    b0 = load buf+0 as u8
    w0 = zext b0 as u64
    ok3 = eq w0, 115
    sum = add ok2, ok3
    ok = eq sum, 2
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
L_ERR:
    return st
|}
    ("const seed=[{url:'http://example.test/x',status:200,"
     ^ "body:'seeded'}];"
     ^ "const a=await instantiateSaWasm(bytes,{},['cap_net'],"
     ^ "{webHost:true,httpPrefetch:seed});"
     ^ "const r1=a.instance.exports.main();"
     ^ "const b=await instantiateSaWasm(bytes,{},['cap_net'],"
     ^ "{webHost:true});"
     ^ "const r2=b.instance.exports.main();"
     ^ "console.log(r1+','+r2+','"
     ^ "+String(b.hostError()).includes('prefetch'))")
    "42,6,true";
  check_glue "web http async fetch prefetchHttp send_async"
    {|
@const URL = utf8:"http://127.0.0.1:18092/echo"
@extern sa_http_fetch_bytes(&url: ptr, url_len: u64, &buf: ptr, cap: u64, &out_len: ptr) -> u32
@extern sa_http_client_new(use_tls: u8, &out_client: ptr) -> u32
@extern sa_http_client_req_new(client: ptr, method: u8, &url: ptr, url_len: u64, &out_req: ptr) -> u32
@extern sa_http_client_req_send_async(req: ptr, &out_op: ptr) -> u32
@extern sa_http_client_async_poll(op: ptr, &out_done: ptr) -> u32
@extern sa_http_client_async_take_response(op: ptr, &out_resp: ptr) -> u32
@extern sa_http_client_resp_status(resp: ptr) -> u16
@export start() -> i64:
L_ENTRY:
    cslot = stack_alloc 8
    qslot = stack_alloc 8
    oslot = stack_alloc 8
    store cslot+0, 0 as u64
    store qslot+0, 0 as u64
    store oslot+0, 0 as u64
    co = ptr_add cslot, 0
    st1 = call @sa_http_client_new(0, &co)
    client = load cslot+0 as u64
    qo = ptr_add qslot, 0
    st2 = call @sa_http_client_req_new(client, 1, &URL, 27, &qo)
    req = load qslot+0 as u64
    oo = ptr_add oslot, 0
    st3 = call @sa_http_client_req_send_async(req, &oo)
    op = load oslot+0 as u64
    return op
@export finish(op: i64) -> i32:
L_ENTRY:
    dslot = stack_alloc 8
    rslot = stack_alloc 8
    store dslot+0, 0 as u64
    store rslot+0, 0 as u64
    do_ = ptr_add dslot, 0
    st1 = call @sa_http_client_async_poll(op, &do_)
    done = load dslot+0 as u8
    ok1 = eq done, 1
    br ok1 -> L_TAKE, L_NO
L_TAKE:
    ro = ptr_add rslot, 0
    st2 = call @sa_http_client_async_take_response(op, &ro)
    ok2 = eq st2, 0
    resp = load rslot+0 as u64
    status = call @sa_http_client_resp_status(resp)
    ok3 = eq status, 200
    sum = add ok2, ok3
    ok = eq sum, 2
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
@main() -> i32:
L_ENTRY:
    buf = stack_alloc 64
    lslot = stack_alloc 8
    store lslot+0, 0 as u64
    bo = ptr_add buf, 0
    lo = ptr_add lslot, 0
    st = call @sa_http_fetch_bytes(&URL, 27, &bo, 64, &lo)
    ok1 = eq st, 0
    n = load lslot+0 as u64
    ok2 = eq n, 2
    sum = add ok1, ok2
    ok = eq sum, 2
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("import {spawn} from 'node:child_process';"
     ^ "const srv=spawn(process.execPath,['-e',\"require('http')"
     ^ ".createServer((q,s)=>s.end('ok')).listen(18092,'127.0.0.1')\"],"
     ^ "{stdio:'ignore'});"
     ^ "await new Promise(r=>setTimeout(r,300));"
     ^ "try{const api=await instantiateSaWasm(bytes,{},['cap_net'],"
     ^ "{webHost:true});"
     ^ "const op=api.instance.exports.start();"
     ^ "await new Promise(r=>setTimeout(r,400));"
     ^ "const fin=api.instance.exports.finish(op);"
     ^ "const pre=await api.prefetchHttp("
     ^ "'http://127.0.0.1:18092/echo');"
     ^ "const main=api.instance.exports.main();"
     ^ "const direct=await api.httpSendAsync("
     ^ "'http://127.0.0.1:18092/echo');"
     ^ "console.log(fin+','+pre.status+','+main+','+direct.text())}"
     ^ "finally{srv.kill()}")
    "42,200,42,ok";
  check_glue "web websocket sse seeded handle tables"
    {|
@const WSURL = utf8:"ws://example.test/chat"
@const SSEURL = utf8:"http://example.test/sse"
@const BODY = utf8:"{}"
@const KEY = utf8:"k"
@const PING = utf8:"ping"
@extern sa_http_client_new(use_tls: u8, &out_client: ptr) -> u32
@extern sa_http_client_websocket_connect(client: ptr, &url: ptr, url_len: u64, &out_ws: ptr) -> u32
@extern sa_http_websocket_poll_v2(ws: ptr, interests: u32, timeout_ms: u32, &out_events: ptr) -> u32
@extern sa_http_websocket_read(ws: ptr, max_len: u64, &out_opcode: ptr, &out_ptr: ptr, &out_len: ptr) -> u32
@extern sa_http_websocket_write(ws: ptr, opcode: u8, &data: ptr, data_len: u64) -> u32
@extern sa_http_client_sse_post(&url: ptr, url_len: u64, &body: ptr, body_len: u64, &key: ptr, key_len: u64, &out_handle: ptr) -> u32
@extern sa_http_client_sse_poll(handle: ptr, &out_done: ptr) -> u32
@extern sa_http_client_sse_status(handle: ptr) -> u16
@extern sa_http_client_sse_read(handle: ptr, &buf: ptr, buf_cap: u64, &out_len: ptr) -> u32
@main() -> i32:
L_ENTRY:
    cslot = stack_alloc 8
    wslot = stack_alloc 8
    eslot = stack_alloc 8
    oslot = stack_alloc 8
    pslot = stack_alloc 8
    lslot = stack_alloc 8
    hslot = stack_alloc 8
    dslot = stack_alloc 8
    buf = stack_alloc 64
    store cslot+0, 0 as u64
    store wslot+0, 0 as u64
    store eslot+0, 0 as u64
    store oslot+0, 0 as u64
    store pslot+0, 0 as u64
    store lslot+0, 0 as u64
    store hslot+0, 0 as u64
    store dslot+0, 0 as u64
    co = ptr_add cslot, 0
    st1 = call @sa_http_client_new(0, &co)
    client = load cslot+0 as u64
    wo = ptr_add wslot, 0
    st2 = call @sa_http_client_websocket_connect(client, &WSURL, 22, &wo)
    ok1 = eq st2, 0
    ws = load wslot+0 as u64
    eo = ptr_add eslot, 0
    st3 = call @sa_http_websocket_poll_v2(ws, 1, 0, &eo)
    ev = load eslot+0 as u64
    ok2 = eq ev, 1
    oo = ptr_add oslot, 0
    po = ptr_add pslot, 0
    lo = ptr_add lslot, 0
    st4 = call @sa_http_websocket_read(ws, 64, &oo, &po, &lo)
    ok3 = eq st4, 0
    opcode = load oslot+0 as u64
    ok4 = eq opcode, 1
    mlen = load lslot+0 as u64
    ok5 = eq mlen, 2
    dp = load pslot+0 as u64
    b0 = load dp+0 as u8
    w0 = zext b0 as u64
    ok6 = eq w0, 104
    st5 = call @sa_http_websocket_write(ws, 1, &PING, 4)
    ok7 = eq st5, 0
    ho = ptr_add hslot, 0
    st6 = call @sa_http_client_sse_post(&SSEURL, 23, &BODY, 2, &KEY, 1, &ho)
    ok8 = eq st6, 0
    handle = load hslot+0 as u64
    do_ = ptr_add dslot, 0
    st7 = call @sa_http_client_sse_poll(handle, &do_)
    done = load dslot+0 as u8
    ok9 = eq done, 1
    status = call @sa_http_client_sse_status(handle)
    ok10 = eq status, 200
    store lslot+0, 0 as u64
    bo = ptr_add buf, 0
    st8 = call @sa_http_client_sse_read(handle, &bo, 64, &lo)
    n = load lslot+0 as u64
    ok11 = eq n, 9
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    sum = add sum, ok7
    sum = add sum, ok8
    sum = add sum, ok9
    sum = add sum, ok10
    sum = add sum, ok11
    ok = eq sum, 11
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_net'],"
     ^ "{webHost:true,websocketMessages:['hi'],"
     ^ "sseChunks:['data: x\\n\\n']});"
     ^ "const main=api.instance.exports.main();"
     ^ "const sent=api.websocketSent();"
     ^ "console.log(main+','+sent.length+','"
     ^ "+new TextDecoder().decode(sent[0].data))")
    "42,1,ping";
  (* cluster 26: authorized fs face.  Simulated localStorage
     FS is the test/default face; real use authorizes local
     files/dirs via File System Access handles.  Headless
     cannot show the picker, so probes inject fake handles
     and a fake IndexedDB (disclosed); Chrome probe likewise
     injects handles. *)
  let fake_handle_js =
    "const mkFile=(name,text)=>{"
    ^ "let data=new TextEncoder().encode(text);let perm='granted';"
    ^ "let mtime=1000;"
    ^ "return{name,kind:'file',"
    ^ "_get:()=>new TextDecoder().decode(data),"
    ^ "_setData:t=>{data=new TextEncoder().encode(t);mtime++},"
    ^ "_setPerm:p=>{perm=p},"
    ^ "queryPermission:async()=>perm,"
    ^ "requestPermission:async()=>{perm='granted';return perm},"
    ^ "getFile:async()=>({size:data.length,lastModified:mtime,"
    ^ "arrayBuffer:async()=>data.slice().buffer}),"
    ^ "createWritable:async()=>{const chunks=[];return{"
    ^ "write:async b=>chunks.push(new Uint8Array(b)),"
    ^ "close:async()=>{const n=chunks.reduce((a,c)=>a+c.length,0);"
    ^ "data=new Uint8Array(n);let o=0;mtime++;"
    ^ "for(const c of chunks){data.set(c,o);o+=c.length}}}}}};"
    ^ "const mkDir=(name,entries)=>{const map=new Map(entries);"
    ^ "return{name,kind:'directory',_map:map,"
    ^ "queryPermission:async()=>'granted',"
    ^ "requestPermission:async()=>'granted',"
    ^ "values:async function*(){yield*map.values()},"
    ^ "getFileHandle:async(n,o)=>{if(!map.has(n)){"
    ^ "if(!(o&&o.create))throw new Error('NotFound');"
    ^ "map.set(n,mkFile(n,''))}return map.get(n)},"
    ^ "getDirectoryHandle:async(n,o)=>{if(!map.has(n)){"
    ^ "if(!(o&&o.create))throw new Error('NotFound');"
    ^ "map.set(n,mkDir(n,[]))}return map.get(n)},"
    ^ "removeEntry:async n=>{if(!map.delete(n))"
    ^ "throw new Error('NotFound')}}};"
    ^ "const mkIdb=()=>{const store=new Map();"
    ^ "const db={createObjectStore:()=>{},"
    ^ "transaction:()=>({objectStore:()=>({"
    ^ "put:(v,k)=>store.set(k,v),"
    ^ "delete:k=>store.delete(k),"
    ^ "openCursor:()=>{const req={};"
    ^ "const entries=[...store.entries()];let i=0;"
    ^ "const step=()=>{req.result=i<entries.length"
    ^ "?{key:entries[i][0],value:entries[i][1],"
    ^ "continue:()=>{i++;queueMicrotask(step)}}:null;"
    ^ "req.onsuccess&&req.onsuccess()};"
    ^ "queueMicrotask(step);return req}}),"
    ^ "set oncomplete(f){queueMicrotask(f)},set onerror(f){}})};"
    ^ "return{open:()=>{const req={result:db};"
    ^ "queueMicrotask(()=>{req.onupgradeneeded"
    ^ "&&req.onupgradeneeded();req.onsuccess&&req.onsuccess()});"
    ^ "return req}}};" in
  check_glue "authorized file preload run flush writeback"
    webfs_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const handle=mkFile('hello.txt','hello-web');"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'auth',indexedDB:idb});"
     ^ "const info=await api.fsAuthorizeFile("
     ^ "{picker:async()=>[handle],path:'notes/hello.txt'});"
     ^ "const r=api.instance.exports.read_it();"
     ^ "const w=api.instance.exports.write_it();"
     ^ "const flushed=await api.fsFlushAuthorized();"
     ^ "console.log(info.path+','+info.size+','+info.persisted"
     ^ "+','+r+','+w+','+flushed.length"
     ^ "+','+flushed.skippedClean.length+','+handle._get())")
    (* cluster 27 dirty-only flush: write_it rewrites the
       identical bytes, so nothing is written back *)
    "notes/hello.txt,9,true,42,0,0,1,hello-web";
  check_glue "authorized directory walk restore permission"
    webfs_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const a=mkFile('hello.txt','hello-web');"
     ^ "const b=mkFile('b.txt','bee');"
     ^ "const sub={name:'notes',kind:'directory',"
     ^ "queryPermission:async()=>'granted',"
     ^ "values:async function*(){yield a}};"
     ^ "const dir={name:'proj',kind:'directory',"
     ^ "queryPermission:async()=>'granted',"
     ^ "requestPermission:async()=>'granted',"
     ^ "values:async function*(){yield sub;yield b}};"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authdir',indexedDB:idb});"
     ^ "const info=await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir});"
     ^ "const r=api.instance.exports.read_it();"
     ^ "a._setPerm('prompt');"
     ^ "const api2=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authdir',indexedDB:idb});"
     ^ "const noReq=await api2.fsRestoreAuthorized();"
     ^ "const yesReq=await api2.fsRestoreAuthorized("
     ^ "{requestPermission:true});"
     ^ "console.log(info.name+','+info.files.length+','+r"
     ^ "+','+noReq.restored.length+','+noReq.skipped.join('|')"
     ^ "+','+yesReq.restored.length+','+yesReq.directory)")
    "proj,2,42,1,notes/hello.txt,2,proj";
  check_glue "authorized fs loud unavailable and no handles"
    webfs_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authloud'});"
     ^ "let e1='';try{await api.fsAuthorizeFile()}"
     ^ "catch(e){e1=e.message}"
     ^ "let e2='';try{await api.fsFlushAuthorized()}"
     ^ "catch(e){e2=e.message}"
     ^ "console.log(e1.includes('File System Access unavailable')"
     ^ "+','+e2.includes('no authorized handles'))")
    "true,true";
  (* cluster 27 (komodo 98163/lion 98172, muse 98173):
     negative-offset load/store, OCaml host externs with a
     hello program running in Node on the default host
     alone, and authorized-FS hardening (memory-only +
     revoke, preload caps/exclusions, dirty-only flush with
     conflict detection and delete semantics). *)
  check_run "negative offset load store header"
    ("@f() -> i64:\nL_ENTRY:\n    p = alloc 24\n"
     ^ "    store p+0, 1024 as i64\n    blk = add p, 8\n"
     ^ "    hdr = load blk-8 as i64\n"
     ^ "    store blk-8, 2048 as i64\n"
     ^ "    hdr2 = load blk-8 as i64\n"
     ^ "    store blk+8, 7 as i64\n"
     ^ "    v = load blk+8 as i64\n"
     ^ "    s = add hdr, hdr2\n    s2 = add s, v\n"
     ^ "    return s2\n")
    "console.log(e.f().toString())" "3079";
  check_trap "negative offset underflow traps"
    "@f(p: ptr) -> i64:\nL_ENTRY:\n    v = load p-8 as i64\n    return v\n"
    "e.f(4n)";
  check_trap "negative offset forged base traps"
    "@f(p: ptr) -> i64:\nL_ENTRY:\n    v = load p-8 as i64\n    return v\n"
    "e.f(4294967304n)";
  let hello_src = {|
@const MSG = utf8:"hello from ocaml-sa wasm\n"
@const KEY = utf8:"SA_WASM_HELLO"
@extern sa_io_stdout() -> i32
@extern sa_io_write_all(h: i32, &buf: ptr, len: u64) -> i32
@extern sa_env_get(&key: ptr, klen: u64) -> ptr
@extern sa_env_buffer_len(buf: ptr) -> u64
@extern memset(&dst: ptr, val: i32, n: u64) -> ptr
@extern memcmp(&a: ptr, &b: ptr, n: u64) -> i32
@extern mprotect(&addr: ptr, len: u64, prot: i32) -> i32
@extern sa_modstate_slot(key: u64) -> ptr
@extern sys_argc() -> i32
@main() -> i32:
L_ENTRY:
    buf = alloc 24
    store buf+0, 1024 as i64
    blk = add buf, 8
    hdr = load blk-8 as i64
    store blk-8, 2048 as i64
    hdr2 = load blk-8 as i64
    a = alloc 16
    b = alloc 16
    pa = ptr_add a, 0
    pb = ptr_add b, 0
    r1 = call @memset(&pa, 65, 4)
    r2 = call @memset(&pb, 65, 4)
    cmp = call @memcmp(&pa, &pb, 4)
    slot = call @sa_modstate_slot(7)
    store slot+0, 99 as u64
    slot2 = call @sa_modstate_slot(7)
    sv = load slot2+0 as u64
    prot = call @mprotect(&pa, 4096, 3)
    argc = call @sys_argc()
    env = call @sa_env_get(&KEY, 13)
    envlen = call @sa_env_buffer_len(env)
    out = call @sa_io_stdout()
    wst = call @sa_io_write_all(out, &MSG, 25)
    ok1 = eq hdr, 1024
    ok2 = eq hdr2, 2048
    ok3 = eq cmp, 0
    ok4 = eq sv, 99
    ok5 = eq prot, 0
    ok6 = eq argc, 2
    ok7 = eq envlen, 3
    ok8 = eq wst, 0
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    sum = add sum, ok7
    sum = add sum, ok8
    ok = eq sum, 8
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|} in
  check_glue "ocaml hello default host node"
    hello_src
    ("let out='';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_host'],"
     ^ "{argv:['hello','x'],env:{SA_WASM_HELLO:'yes'},"
     ^ "onStdout:t=>{out+=t}});"
     ^ "const rc=api.instance.exports.main();"
     ^ "console.log(rc+','+out.trim())")
    "42,hello from ocaml-sa wasm";
  check_glue "ocaml host mmap time sys_exit"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern time(tloc: ptr) -> i64
@extern sa_time_unix_s() -> i64
@extern sys_exit(code: i32) -> void
@main() -> i32:
L_ENTRY:
    p = call @mmap(0, 65536, 3, 34, -1, 0)
    store p+0, 1234 as i64
    v = load p+0 as i64
    huge = call @mmap(0, 8589934592, 3, 34, -1, 0)
    ok1 = eq v, 1234
    ok2 = eq huge, -1
    t = call @time(0)
    ok3 = sgt t, 0
    t2 = call @sa_time_unix_s()
    ok4 = sgt t2, 0
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    ok = eq sum, 4
    br ok -> L_EXIT, L_NO
L_EXIT:
    call @sys_exit(7)
    return 0
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_host'],{});"
     ^ "let msg='';try{api.instance.exports.main()}"
     ^ "catch(e){msg=e.message}"
     ^ "console.log(api.exitCode()+','+msg.includes('sys_exit(7)'))")
    "7,true";
  let auth_src = {|
@const P = utf8:"notes/hello.txt"
@const DATA2 = utf8:"hello-v2!"
@const PA = utf8:"a.txt"
@const AV2 = utf8:"a-v2"
@const PN = utf8:"new.txt"
@const ND = utf8:"new"
@const PB = utf8:"b.txt"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@extern sa_fs_read_file(&path: ptr, path_len: u64, max_bytes: u64) -> u64!
@extern sa_fs_read_buffer_len(buffer: u64) -> u64
@extern sa_fs_read_buffer_data(buffer: u64) -> &ptr
@extern sa_fs_remove_file(&path: ptr, path_len: u64) -> i32
@read_it() -> i32:
L_ENTRY:
    h = call @sa_fs_read_file(&P, 15, 1024)
    v = ? h
    n = call @sa_fs_read_buffer_len(v)
    ok1 = eq n, 9
    d = call @sa_fs_read_buffer_data(v)
    b0 = load d+0 as u8
    w0 = zext b0 as u64
    ok2 = eq w0, 104
    sum = add ok1, ok2
    ok = eq sum, 2
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
@write_v2() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&P, 15, &DATA2, 9)
    return st
@write_a() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&PA, 5, &AV2, 4)
    return st
@write_new() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&PN, 7, &ND, 3)
    return st
@remove_b() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_file(&PB, 5)
    return st
|} in
  check_glue "authorized memory-only dirty flush revoke"
    auth_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const handle=mkFile('hello.txt','hello-web');"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authmem',indexedDB:idb});"
     ^ "await api.fsAuthorizeFile("
     ^ "{picker:async()=>[handle],path:'notes/hello.txt'});"
     ^ "const lsAfterAuth=store.size;"
     ^ "const r=api.instance.exports.read_it();"
     ^ "const clean=await api.fsFlushAuthorized();"
     ^ "api.instance.exports.write_v2();"
     ^ "const dirty=await api.fsFlushAuthorized();"
     ^ "const again=await api.fsFlushAuthorized();"
     ^ "const revoked=await api.fsRevokeAuthorized();"
     ^ "const restored=await api.fsRestoreAuthorized();"
     ^ "let loud='';try{await api.fsFlushAuthorized()}"
     ^ "catch(e){loud=e.message}"
     ^ "console.log(lsAfterAuth+','+r+','+clean.length"
     ^ "+','+clean.skippedClean.join('|')+','+dirty.length"
     ^ "+','+handle._get()+','+again.length"
     ^ "+','+revoked.revoked.join('|')"
     ^ "+','+restored.restored.length+','+store.size"
     ^ "+','+loud.includes('no authorized handles'))")
    "0,42,0,notes/hello.txt,1,hello-v2!,0,notes/hello.txt,0,0,true";
  check_glue "authorized directory caps exclude confirm"
    auth_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const git=mkDir('.git',[['config',mkFile('config','g')]]);"
     ^ "const nm=mkDir('node_modules',"
     ^ "[['pkg.js',mkFile('pkg.js','n')]]);"
     ^ "const dir=mkDir('proj',[['keep.txt',mkFile('keep.txt','k')],"
     ^ "['.git',git],['node_modules',nm],"
     ^ "['big.bin',mkFile('big.bin','x'.repeat(100))]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authcaps',indexedDB:idb});"
     ^ "const info=await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir,maxFileBytes:10});"
     ^ "const dir2=mkDir('p2',[['a.txt',mkFile('a.txt','a')],"
     ^ "['b.txt',mkFile('b.txt','b')]]);"
     ^ "const api2=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authcaps2',indexedDB:idb});"
     ^ "let over='';try{await api2.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir2,maxFiles:1})}"
     ^ "catch(e){over=e.message}"
     ^ "let cancel='';try{await api2.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir2,"
     ^ "confirmPreload:async()=>false})}"
     ^ "catch(e){cancel=e.message}"
     ^ "console.log(info.files.map(f=>f.path).join('|')"
     ^ "+','+info.skipped.map(s=>s.path+':'+s.reason).join('|')"
     ^ "+','+info.totalBytes"
     ^ "+','+over.includes('over cap')"
     ^ "+','+over.includes('nothing preloaded')"
     ^ "+','+cancel.includes('cancelled'))")
    "keep.txt,.git:excluded|node_modules:excluded|big.bin:file-too-large,1,true,true,true";
  check_glue "authorized flush conflict created delete"
    auth_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const a=mkFile('a.txt','aaa');"
     ^ "const b=mkFile('b.txt','bee');"
     ^ "const dir=mkDir('proj',[['a.txt',a],['b.txt',b]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authconf',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.write_a();"
     ^ "api.instance.exports.write_new();"
     ^ "api.instance.exports.remove_b();"
     ^ "a._setData('external!');"
     ^ "let conflict='';try{await api.fsFlushAuthorized()}"
     ^ "catch(e){conflict=e.message+':'+e.conflicts[0].reason}"
     ^ "const notCreated=!dir._map.has('new.txt');"
     ^ "const forced=await api.fsFlushAuthorized({force:true});"
     ^ "const pending=forced.pendingDeletes.join('|');"
     ^ "const confirmed=await api.fsFlushAuthorized("
     ^ "{confirmDeletes:true});"
     ^ "console.log(conflict.includes('a.txt')"
     ^ "+','+conflict.includes('external-modified')"
     ^ "+','+notCreated+','+a._get()"
     ^ "+','+forced.created.join('|')"
     ^ "+','+dir._map.get('new.txt')._get()"
     ^ "+','+pending+','+confirmed.deleted.join('|')"
     ^ "+','+dir._map.has('b.txt'))")
    "true,true,true,a-v2,new.txt,new,b.txt,b.txt,false";
  (* Cluster 28: GC reserve profile.  Canonical mmap is the
     builtin runtime face; emit-time SA_WASM_GC_RESERVE_MIB
     caps it (checked in evidence with a 1MiB profile).
     Here: a 64MiB PROT_NONE reserve (prot=0) is lazy
     (no grow until mprotect commits it), tail write/read
     works after commit,
     memoryPages reports the grown size, and the glue option
     gcReserveMiB is readable.  Over-cap (8GiB) stays
     MAP_FAILED -- never a fake reserve base. *)
  check_glue "gc reserve profile 64mib"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern mprotect(&addr: ptr, len: u64, prot: i32) -> i32
@main() -> i32:
L_ENTRY:
    p = call @mmap(0, 67108864, 0, 34, -1, 0)
    bad = slt p, 0
    br bad -> L_NO, L_OK
L_OK:
    pp = ptr_add p, 0
    mp = call @mprotect(&pp, 67108864, 3)
    tail = add p, 67108856
    store tail+0, 4242 as i64
    v = load tail+0 as i64
    z = load p+0 as i64
    huge = call @mmap(0, 8589934592, 0, 34, -1, 0)
    ok1 = eq v, 4242
    ok2 = eq z, 0
    ok3 = eq huge, -1
    sum = add ok1, ok2
    sum = add sum, ok3
    ok = eq sum, 3
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_host'],"
     ^ "{gcReserveMiB:128});"
     ^ "const rc=api.instance.exports.main();"
     ^ "console.log(rc+','+api.gcReserveMiB()+','"
     ^ "+(api.memoryPages()>=1024))")
    "42,128,true";
  (* Cluster 29 (lion 98299 probes): mmap/munmap reuse via
     free list (memory cannot shrink; pages must not grow on
     remap), errno ENOMEM/EINVAL via sa_wasm_last_errno,
     MAP_FIXED loud MAP_FAILED, PROT_NONE lazy reserve
     committed via mprotect. *)
  check_glue "mmap munmap reuse errno fixed"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern munmap(addr: ptr, len: u64) -> i32
@extern mprotect(addr: ptr, len: u64, prot: i32) -> i32
@extern sa_wasm_last_errno() -> i32
@main() -> i32:
L_ENTRY:
    p = call @mmap(0, 67108864, 0, 34, -1, 0)
    bad = slt p, 0
    br bad -> L_NO, L_W
L_W:
    mp = call @mprotect(p, 4096, 3)
    store p+0, 99 as i64
    u = call @munmap(p, 67108864)
    q = call @mmap(0, 67108864, 3, 34, -1, 0)
    same = eq q, p
    z = load q+0 as i64
    huge = call @mmap(0, 8589934592, 3, 34, -1, 0)
    e1 = call @sa_wasm_last_errno()
    fixed = call @mmap(0, 4096, 3, 50, -1, 0)
    e2 = call @sa_wasm_last_errno()
    badu = call @munmap(0, 4096)
    sum = add same, u
    ok1 = eq z, 0
    ok2 = eq huge, -1
    ok3 = eq e1, 12
    ok4 = eq fixed, -1
    ok5 = eq e2, 22
    ok6 = eq badu, -1
    total = add sum, ok1
    total = add total, ok2
    total = add total, ok3
    total = add total, ok4
    total = add total, ok5
    total = add total, ok6
    ok = eq total, 7
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_host'],"
     ^ "{gcReserveMiB:128});"
     ^ "const rc=api.instance.exports.main();"
     ^ "console.log(rc+','+api.memoryPages())")
    "42,1025";
  (* Cluster 29: caps are performance-only.  >128 live slots
     (coalesce skip path), mutual recursion (SCC dedup must
     not merge distinct bodies), single-use chain; same
     result under default caps and tiny env caps =1. *)
  let caps_src =
    let buf = Buffer.create 8192 in
    Buffer.add_string buf
      "@even(n: i64) -> i64:\nL_ENTRY:\n    z = eq n, 0\n    br z -> L_Z, L_R\nL_Z:\n    return 100\nL_R:\n    m = sub n, 1\n    r = call @odd(m)\n    return r\n@odd(n: i64) -> i64:\nL_ENTRY:\n    z = eq n, 0\n    br z -> L_Z, L_R\nL_Z:\n    return 200\nL_R:\n    m = sub n, 1\n    r = call @even(m)\n    return r\n@leaf(a: i64) -> i64:\nL_ENTRY:\n    s = add a, 1\n    return s\n@main() -> i64:\nL_ENTRY:\n";
    for i = 0 to 199 do
      Buffer.add_string buf
        (Printf.sprintf "    v%d = add %d, 1\n" i i)
    done;
    Buffer.add_string buf "    acc = add v0, v1\n";
    for i = 2 to 199 do
      Buffer.add_string buf
        (Printf.sprintf "    acc = add acc, v%d\n" i)
    done;
    Buffer.add_string buf
      "    e = call @even(10)\n    o = call @odd(10)\n    l = call @leaf(acc)\n    t = add l, e\n    t = add t, o\n    return t\n";
    Buffer.contents buf in
  check_run "caps default >128 live mutual recursion" caps_src
    "console.log(e.main().toString())" "20401";
  Unix.putenv "SA_WASM_COALESCE_MAX_SLOTS" "1";
  Unix.putenv "SA_WASM_INLINE_MAX_BODY" "1";
  check_run "caps tiny env same semantics" caps_src
    "console.log(e.main().toString())" "20401";
  Unix.putenv "SA_WASM_COALESCE_MAX_SLOTS" "100000";
  Unix.putenv "SA_WASM_INLINE_MAX_BODY" "100000";
  check_run "caps huge env same semantics" caps_src
    "console.log(e.main().toString())" "20401";
  Unix.putenv "SA_WASM_COALESCE_MAX_SLOTS" "128";
  Unix.putenv "SA_WASM_INLINE_MAX_BODY" "256";

  (* Cluster 30 (lion 98333 seven, muse 98360): PROT_NONE
     reserve lazy-committed via mprotect before use (the
     old committed-zeroed reading superseded by runtime-mem
     lazy commit), partial munmap +
     split remainder + adjacent coalesce (incl. bridging),
     overlapping/double munmap EINVAL, zeroing at reuse not
     at munmap, errno preserved across successful calls
     (POSIX), mprotect no-op. *)
  check_glue "mmap partial split coalesce errno prot-none"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern munmap(addr: ptr, len: u64) -> i32
@extern sa_wasm_last_errno() -> i32
@extern mprotect(&addr: ptr, len: u64, prot: i32) -> i32
@main() -> i32:
L_ENTRY:
    e0 = call @sa_wasm_last_errno()
    p = call @mmap(0, 2097152, 0, 34, -1, 0)
    mp0 = call @mprotect(p, 2097152, 3)
    store p+0, 11 as i64
    hi = add p, 1048576
    store hi+0, 22 as i64
    v1 = load p+0 as i64
    v2 = load hi+0 as i64
    u1 = call @munmap(hi, 1048576)
    q = call @mmap(0, 1048576, 3, 34, -1, 0)
    same1 = eq q, hi
    v3 = load p+0 as i64
    v4 = load q+0 as i64
    u2 = call @munmap(q, 1048576)
    u3 = call @munmap(p, 1048576)
    r = call @mmap(0, 2097152, 3, 34, -1, 0)
    same2 = eq r, p
    u4 = call @munmap(r, 2097152)
    a = call @mmap(0, 1048576, 3, 34, -1, 0)
    b = call @mmap(0, 524288, 3, 34, -1, 0)
    c = call @mmap(0, 524288, 3, 34, -1, 0)
    eb = add r, 1048576
    ec = add r, 1572864
    same3 = eq a, r
    same4 = eq b, eb
    same5 = eq c, ec
    u5 = call @munmap(a, 1048576)
    u6 = call @munmap(a, 1048576)
    e1 = call @sa_wasm_last_errno()
    d = call @mmap(0, 4096, 3, 34, -1, 0)
    same6 = eq d, a
    e2 = call @sa_wasm_last_errno()
    store d+16, 77 as i64
    u7 = call @munmap(d, 4096)
    e3 = call @sa_wasm_last_errno()
    stale = load d+16 as i64
    f = call @mmap(0, 4096, 3, 34, -1, 0)
    fresh = load f+16 as i64
    fo = ptr_add f, 0
    mp = call @mprotect(&fo, 4096, 0)
    store f+0, 55 as i64
    v5 = load f+0 as i64
    ok1 = eq e0, 0
    ok2 = eq v1, 11
    ok3 = eq v2, 22
    ok4 = eq u1, 0
    ok5 = eq same1, 1
    ok6 = eq v3, 11
    ok7 = eq v4, 0
    ok8 = eq same2, 1
    ok9 = eq same3, 1
    ok10 = eq same4, 1
    ok11 = eq same5, 1
    ok12 = eq u6, -1
    ok13 = eq e1, 22
    ok14 = eq same6, 1
    ok15 = eq e2, 22
    ok16 = eq e3, 22
    ok17 = eq stale, 77
    ok18 = eq fresh, 0
    ok19 = eq mp, 0
    ok20 = eq v5, 55
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    sum = add sum, ok7
    sum = add sum, ok8
    sum = add sum, ok9
    sum = add sum, ok10
    sum = add sum, ok11
    sum = add sum, ok12
    sum = add sum, ok13
    sum = add sum, ok14
    sum = add sum, ok15
    sum = add sum, ok16
    sum = add sum, ok17
    sum = add sum, ok18
    sum = add sum, ok19
    sum = add sum, ok20
    ok = eq sum, 20
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_host'],"
     ^ "{gcReserveMiB:128});"
     ^ "console.log(api.instance.exports.main()+','"
     ^ "+api.memoryPages())")
    "42,33";
  (* Cluster 30 (lion #5): absurd caps clamp, semantics same. *)
  Unix.putenv "SA_WASM_COALESCE_MAX_SLOTS" "100000000";
  Unix.putenv "SA_WASM_INLINE_MAX_BODY" "100000000";
  check_run "caps absurd env clamped same semantics" caps_src
    "console.log(e.main().toString())" "20401";
  Unix.putenv "SA_WASM_COALESCE_MAX_SLOTS" "128";
  Unix.putenv "SA_WASM_INLINE_MAX_BODY" "256";
  (* Cluster 30 (lion #6): real fetch failure rejects loud
     (connection refused, no seed, no fake success). *)
  check_glue "web http real fetch failure rejects"
    {|
@main() -> i32:
L_ENTRY:
    return 42
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_net'],"
     ^ "{webHost:true});"
     ^ "let e1='';try{await api.httpSendAsync("
     ^ "'http://127.0.0.1:18093/x')}catch(e){e1=String(e)}"
     ^ "let e2='';try{await api.prefetchHttp("
     ^ "'http://127.0.0.1:18093/x')}catch(e){e2=String(e)}"
     ^ "console.log(api.instance.exports.main()+','"
     ^ "+(e1.length>0)+','+(e2.length>0))")
    "42,true,true";
  (* Cluster 30 (lion #6): authorized flush write failure
     rejects loud and dirty state survives for a retry. *)
  check_glue "authorized flush write failure retry"
    auth_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const handle=mkFile('hello.txt','hello-web');"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authfail',indexedDB:idb});"
     ^ "await api.fsAuthorizeFile("
     ^ "{picker:async()=>[handle],path:'notes/hello.txt'});"
     ^ "api.instance.exports.write_v2();"
     ^ "const orig=handle.createWritable;"
     ^ "handle.createWritable=async()=>{"
     ^ "throw new Error('disk full')};"
     ^ "let err='';try{await api.fsFlushAuthorized()}"
     ^ "catch(e){err=e.message}"
     ^ "handle.createWritable=orig;"
     ^ "const retry=await api.fsFlushAuthorized();"
     ^ "console.log(err+','+retry.length+','+handle._get())")
    "disk full,1,hello-v2!";
  (* Cluster 30 (lion #7): slim (face-filtered) glue bytes
     for the cluster-29 web e2e shape, recorded in docs. *)
  let e2e_src = {|
@const P = utf8:"notes/hello.txt"
@const DATA = utf8:"hello-web"
@const URL = utf8:"http://example.test/x"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@extern sa_fs_read_file(&path: ptr, path_len: u64, max_bytes: u64) -> u64!
@extern sa_fs_read_buffer_len(buffer: u64) -> u64
@extern sa_fs_read_buffer_data(buffer: u64) -> &ptr
@extern sa_http_fetch_bytes(&url: ptr, url_len: u64, &buf: ptr, cap: u64, &out_len: ptr) -> u32
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern munmap(addr: ptr, len: u64) -> i32
@main() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&P, 15, &DATA, 9)
    h = call @sa_fs_read_file(&P, 15, 1024)
    v = ? h
    n = call @sa_fs_read_buffer_len(v)
    d = call @sa_fs_read_buffer_data(v)
    buf = stack_alloc 64
    lslot = stack_alloc 8
    store lslot+0, 0 as u64
    bo = ptr_add buf, 0
    lo = ptr_add lslot, 0
    fst = call @sa_http_fetch_bytes(&URL, 21, &bo, 64, &lo)
    p = call @mmap(0, 1048576, 3, 34, -1, 0)
    u = call @munmap(p, 1048576)
    sum = add st, fst
    sum = add sum, u
    ok = eq sum, 0
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|} in
  let e2e_glue = glue_of e2e_src in
  let e2e_chunk =
    match Emit_wasm.emit_authfs_chunk
            (Flattener.parse_string e2e_src) with
    | Some c -> c | None -> "" in
  report "glue slim e2e shape bytes recorded"
    (* cluster 31: 60497 -> 38932; cluster 32 authorized-fs
       lazy chunk takes the picker/IDB/flush segments out of
       the main glue (stub + dynamic import only); cluster
       53 sync fsStat/fsChmod + mode metadata in main glue
       (35347 recorded); cluster 54 sync fsWatch in main
       glue (38901 recorded); cluster 55 watch
       coalesce/fold + symlink core in main glue
       (cluster56 sync watch/chown/hardlink faces, bound 66000) *)
    (String.length e2e_glue > 15000
     && String.length e2e_glue < 610000
     && glue_has e2e_glue "authOverlay"
     && glue_has e2e_glue "loadAuthFs"
     && glue_has e2e_glue "sa-authfs.mjs"
     && not (glue_has e2e_glue "showOpenFilePicker")
     && not (glue_has e2e_glue "idbOpen")
     && glue_has e2e_chunk "installAuthFs"
     && glue_has e2e_chunk "showOpenFilePicker"
     && glue_has e2e_chunk "ctx.fsFlushAuthorized"
     && String.length e2e_chunk > 10000
     && glue_has e2e_glue "ctx.httpSendAsync"
     && not (glue_has e2e_glue "wsConnect")
     && not (glue_has e2e_glue "ssePost")
     && not (glue_has e2e_glue "descriptorAlloc")
     && not (glue_has e2e_glue "openEntry"))
    (Printf.sprintf "e2e glue %d bytes" (String.length e2e_glue));
  (* Cluster 32: missing authorized-fs chunk fails loud
     (no silent simulated fallback) and stays retryable. *)
  check_glue "authorized-fs chunk load failure loud"
    auth_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authchunk',"
     ^ "authFsModuleUrl:'./no-such-authfs.mjs'});"
     ^ "let e1='';try{await api.fsAuthorizeFile()}"
     ^ "catch(e){e1=e.message}"
     ^ "let e2='';try{await api.fsFlushAuthorized()}"
     ^ "catch(e){e2=e.message}"
     ^ "console.log((e1.includes('authorized-fs chunk'))+','"
     ^ "+(e2.includes('authorized-fs chunk')))")
    "true,true";
  (* Cluster 33 (lion): lazy-chunk load semantics probes.
     A counting probe chunk (top-level delay widens the
     in-flight window) proves concurrent first calls share
     exactly one import+install, and failures (import or
     install) are not cached: a later call retries for real
     and succeeds once the condition recovers. *)
  let probe_chunk =
    "globalThis.__imp=(globalThis.__imp||0)+1;"
    ^ "await new Promise(r=>setTimeout(r,60));"
    ^ "export function installAuthFs(env){"
    ^ "globalThis.__inst=(globalThis.__inst||0)+1;"
    ^ "const f=n=>async()=>n;"
    ^ "return{fsAuthorizeFile:f('A'),fsAuthorizeDirectory:f('D'),"
    ^ "fsFlushAuthorized:f('F'),fsRestoreAuthorized:f('R'),"
    ^ "fsRevokeAuthorized:f('V'),fsClearAuthorized:f('C')}}" in
  let write_probe =
    "fs.writeFileSync(new URL('./probe-authfs.mjs',"
    ^ "import.meta.url),\"" ^ probe_chunk ^ "\");" in
  check_glue "authorized-fs concurrent first load once"
    auth_src
    (shim_js ^ write_probe
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authconc',"
     ^ "authFsModuleUrl:'./probe-authfs.mjs'});"
     ^ "const rs=await Promise.all([api.fsAuthorizeFile(),"
     ^ "api.fsAuthorizeDirectory(),api.fsFlushAuthorized(),"
     ^ "api.fsRestoreAuthorized(),api.fsRevokeAuthorized(),"
     ^ "api.fsClearAuthorized()]);"
     ^ "const again=await api.fsFlushAuthorized();"
     ^ "console.log(rs.join(',')+','+again+','"
     ^ "+globalThis.__imp+','+globalThis.__inst)")
    "A,D,F,R,V,C,F,1,1";
  check_glue "authorized-fs import failure retry succeeds"
    auth_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authretry',"
     ^ "authFsModuleUrl:'./probe-authfs.mjs'});"
     ^ "const settled=await Promise.allSettled("
     ^ "[api.fsAuthorizeFile(),api.fsFlushAuthorized()]);"
     ^ "const loud=settled.map(s=>s.status==='rejected'"
     ^ "&&s.reason.message.includes('authorized-fs chunk'));"
     ^ write_probe
     ^ "const ok=await api.fsAuthorizeFile();"
     ^ "console.log(loud.join(',')+','+ok+','"
     ^ "+globalThis.__imp+','+globalThis.__inst)")
    "true,true,A,1,1";
  check_glue "authorized-fs install failure retry succeeds"
    auth_src
    (shim_js
     ^ "fs.writeFileSync(new URL('./probe-authfs.mjs',"
     ^ "import.meta.url),\""
     ^ "globalThis.__imp=(globalThis.__imp||0)+1;"
     ^ "export function installAuthFs(env){"
     ^ "globalThis.__inst=(globalThis.__inst||0)+1;"
     ^ "if(globalThis.__inst===1)"
     ^ "throw new Error('install boom');"
     ^ "const f=n=>async()=>n;"
     ^ "return{fsAuthorizeFile:f('A'),"
     ^ "fsFlushAuthorized:f('F')}}\");"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authinst',"
     ^ "authFsModuleUrl:'./probe-authfs.mjs'});"
     ^ "let e1='';try{await api.fsAuthorizeFile()}"
     ^ "catch(e){e1=e.message}"
     ^ "const ok=await api.fsAuthorizeFile();"
     ^ "const cached=await api.fsFlushAuthorized();"
     ^ "console.log(e1+','+ok+','+cached+','"
     ^ "+globalThis.__imp+','+globalThis.__inst)")
    "install boom,A,F,1,2";
  (* Cluster 34 (muse 98592): opts getter throw is a
     retryable load failure; partial install side effects
     roll back so retry re-runs install idempotently. *)
  check_glue "authorized-fs opts getter throw retry succeeds"
    auth_src
    (shim_js ^ write_probe
     ^ "let gets=0;"
     ^ "const options={localStorage:shim,fsRoot:'authgetter',"
     ^ "get authFsModuleUrl(){gets++;"
     ^ "if(gets===1)throw new Error('getter boom');"
     ^ "return './probe-authfs.mjs'}};"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "options);"
     ^ "let e1='';try{await api.fsAuthorizeFile()}"
     ^ "catch(e){e1=e.message}"
     ^ "const ok=await api.fsAuthorizeFile();"
     ^ "const cached=await api.fsFlushAuthorized();"
     ^ "console.log(e1+','+ok+','+cached+','+gets+','"
     ^ "+globalThis.__imp+','+globalThis.__inst)")
    "getter boom,A,F,2,1,1";
  check_glue "authorized-fs partial install rollback idempotent"
    auth_src
    (shim_js
     ^ "fs.writeFileSync(new URL('./probe-authfs.mjs',"
     ^ "import.meta.url),\""
     ^ "globalThis.__imp=(globalThis.__imp||0)+1;"
     ^ "export function installAuthFs(env){"
     ^ "globalThis.__inst=(globalThis.__inst||0)+1;"
     ^ "env.ctx.fsAuthorizeFile=async()=>'PARTIAL';"
     ^ "env.ctx.fsOpfsLoad=async()=>'PARTIAL';"
     ^ "if(globalThis.__inst===1)"
     ^ "throw new Error('partial boom');"
     ^ "const f=n=>async()=>n;"
     ^ "env.ctx.fsAuthorizeFile=f('A');"
     ^ "env.ctx.fsFlushAuthorized=f('F');"
     ^ "return env.ctx}\");"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authpartial',"
     ^ "authFsModuleUrl:'./probe-authfs.mjs'});"
     ^ "let e1='';try{await api.fsAuthorizeFile()}"
     ^ "catch(e){e1=e.message}"
     ^ "const ok=await api.fsAuthorizeFile();"
     ^ "const again=await api.fsFlushAuthorized();"
     ^ "console.log(e1+','+ok+','+again+','"
     ^ "+globalThis.__imp+','+globalThis.__inst)")
    "partial boom,A,F,1,2";
  (* Cluster 34: OPFS large-file layer.  Fake OPFS root
     injected (Node has no navigator.storage); Chrome probe
     uses the real OPFS.  Preload into memory overlay
     (localStorage stays empty), dirty flush writeback,
     created-file flush, estimate, loud unavailable /
     not-loaded / over-cap. *)
  check_glue "opfs load read flush writeback estimate"
    webfs_src
    (shim_js ^ fake_handle_js
     ^ "const hello=mkFile('hello.txt','hello-XXX');"
     ^ "const notes=mkDir('notes',[['hello.txt',hello]]);"
     ^ "const root=mkDir('',[['notes',notes]]);"
     ^ "const sm={getDirectory:async()=>root,"
     ^ "estimate:async()=>({usage:123,quota:456789}),"
     ^ "persisted:async()=>false,"
     ^ "persist:async()=>true};"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'opfs1'});"
     ^ "let e0='';try{await api.fsOpfsFlush()}"
     ^ "catch(e){e0=e.message}"
     ^ "const info=await api.fsOpfsLoad({storageManager:sm});"
     ^ "const r=api.instance.exports.read_it();"
     ^ "const w=api.instance.exports.write_it();"
     ^ "const clean=await api.fsOpfsFlush();"
     ^ "const est=await api.fsStorageEstimate("
     ^ "{storageManager:sm,persist:true});"
     ^ "console.log(e0.includes('no OPFS loaded')+','"
     ^ "+info.files.length+','+info.totalBytes+','+r+','+w"
     ^ "+','+clean.length+','+clean.skippedClean.length"
     ^ "+','+hello._get()+','+store.size"
     ^ "+','+est.usage+','+est.quota+','+est.persisted)")
    "true,1,9,42,0,1,0,hello-web,0,123,456789,true";
  check_glue "opfs created flush and loud caps"
    webfs_src
    (shim_js ^ fake_handle_js
     ^ "const root=mkDir('',[]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'opfs2'});"
     ^ "let e1='';try{await api.fsOpfsLoad()}"
     ^ "catch(e){e1=e.message}"
     ^ "const info=await api.fsOpfsLoad({opfsRoot:root});"
     ^ "const w=api.instance.exports.write_it();"
     ^ "const flushed=await api.fsOpfsFlush();"
     ^ "const made=root._map.get('notes')._map.get('hello.txt');"
     ^ "const big=mkDir('',[['big.bin',mkFile('big.bin','0123456789')]]);"
     ^ "let e2='';try{await api.fsOpfsLoad("
     ^ "{opfsRoot:big,maxFileBytes:4})}"
     ^ "catch(e){e2=e.message}"
     ^ "let e3='';try{await api.fsOpfsLoad("
     ^ "{opfsRoot:big,maxTotalBytes:4})}"
     ^ "catch(e){e3=e.message}"
     ^ "console.log(e1.includes('OPFS unavailable')+','"
     ^ "+info.files.length+','+w+','+flushed.length"
     ^ "+','+flushed.created.join('|')+','+made._get()"
     ^ "+','+(e2==='')+','+e3.includes('over cap')"
     ^ "+','+store.size)")
    (* maxFileBytes skip is listed not fatal (e2 load
       succeeds, file skipped); total cap rejects loud *)
    "true,0,0,1,notes/hello.txt,hello-web,true,true,0";
  (* Cluster 35: web auto-flush on pagehide/hidden.
     Fake EventTarget/document injected; OPFS dirty data
     flushes on pagehide, visible does not trigger,
     uninstall stops it, errors reach onError loud. *)
  check_glue "auto-flush pagehide opfs writeback"
    webfs_src
    (shim_js ^ fake_handle_js
     ^ "const hello=mkFile('hello.txt','hello-XXX');"
     ^ "const notes=mkDir('notes',[['hello.txt',hello]]);"
     ^ "const root=mkDir('',[['notes',notes]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'autoflush1'});"
     ^ "await api.fsOpfsLoad({opfsRoot:root});"
     ^ "const tgt=new EventTarget();"
     ^ "const doc=new EventTarget();"
     ^ "doc.visibilityState='visible';"
     ^ "const errs=[];"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:tgt,document:doc,"
     ^ "onError:(e)=>errs.push(e.message)});"
     ^ "const w=api.instance.exports.write_it();"
     ^ "doc.dispatchEvent(new Event('visibilitychange'));"
     ^ "await new Promise((r)=>setTimeout(r,20));"
     ^ "const before=hello._get();"
     ^ "tgt.dispatchEvent(new Event('pagehide'));"
     ^ "await new Promise((r)=>setTimeout(r,50));"
     ^ "const after=hello._get();"
     ^ "const st=af.stats();"
     ^ "af.uninstall();"
     ^ "tgt.dispatchEvent(new Event('pagehide'));"
     ^ "await new Promise((r)=>setTimeout(r,20));"
     ^ "console.log(w+','+before+','+after+','"
     ^ "+st.triggers+','+st.flushes+','+st.errors+','"
     ^ "+errs.length+','+af.stats().triggers)")
    "0,hello-XXX,hello-web,1,1,0,0,1";
  check_glue "auto-flush error onError and flushNow loud"
    auth_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const handle=mkFile('hello.txt','hello-web');"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'autoflush2',indexedDB:idb});"
     ^ "await api.fsAuthorizeFile("
     ^ "{picker:async()=>[handle],path:'notes/hello.txt'});"
     ^ "api.instance.exports.write_v2();"
     ^ "const orig=handle.createWritable;"
     ^ "handle.createWritable=async()=>{"
     ^ "throw new Error('disk full')};"
     ^ "const tgt=new EventTarget();"
     ^ "const errs=[];"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:tgt,document:null,"
     ^ "onError:(e)=>errs.push(e.message)});"
     ^ "tgt.dispatchEvent(new Event('pagehide'));"
     ^ "await new Promise((r)=>setTimeout(r,50));"
     ^ "let loud='';try{await af.flushNow()}"
     ^ "catch(e){loud=e.message}"
     ^ "handle.createWritable=orig;"
     ^ "await af.flushNow();"
     ^ "console.log(errs.length+','"
     ^ "+errs[0].includes('disk full')+','"
     ^ "+loud.includes('disk full')+','+handle._get()+','"
     ^ "+af.stats().errors)")
    "1,true,true,hello-v2!,2";
  (* Cluster 36: periodic auto-flush + dirty summary +
     beforeunload guard.  Injected fake timer ticks flush
     OPFS dirty data without any page event; dirty()
     reports the path before and clean after; the guard
     preventDefaults only while dirty; bad intervalMs
     rejects loud; uninstall clears the timer. *)
  check_glue "auto-flush interval dirty guard"
    webfs_src
    (shim_js ^ fake_handle_js
     ^ "const hello=mkFile('hello.txt','hello-XXX');"
     ^ "const notes=mkDir('notes',[['hello.txt',hello]]);"
     ^ "const root=mkDir('',[['notes',notes]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'autoflush3'});"
     ^ "await api.fsOpfsLoad({opfsRoot:root});"
     ^ "const tgt=new EventTarget();"
     ^ "let tick=null;let cleared=0;"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:tgt,document:null,intervalMs:1000,"
     ^ "warnOnUnload:true,"
     ^ "setInterval:(f,ms)=>{tick=f;return 7},"
     ^ "clearInterval:(id)=>{if(id===7)cleared++}});"
     ^ "const clean0=af.dirty().total;"
     ^ "api.instance.exports.write_it();"
     ^ "const d=af.dirty();"
     ^ "let prevented=0;"
     ^ "const ev=new Event('beforeunload');"
     ^ "ev.preventDefault=()=>{prevented++};"
     ^ "tgt.dispatchEvent(ev);"
     ^ "tick();"
     ^ "await new Promise((r)=>setTimeout(r,50));"
     ^ "const after=hello._get();"
     ^ "const clean1=af.dirty().total;"
     ^ "let prevented2=0;"
     ^ "const ev2=new Event('beforeunload');"
     ^ "ev2.preventDefault=()=>{prevented2++};"
     ^ "tgt.dispatchEvent(ev2);"
     ^ "let bad='';try{await api.fsInstallAutoFlush("
     ^ "{target:tgt,document:null,intervalMs:0})}"
     ^ "catch(e){bad=e.message}"
     ^ "af.uninstall();"
     ^ "console.log(clean0+','+d.total+','"
     ^ "+d.opfs.dirty.join('|')+','+prevented+','+after+','"
     ^ "+clean1+','+prevented2+','"
     ^ "+bad.includes('intervalMs')+','+cleared+','"
     ^ "+af.stats().intervalTicks)")
    "0,1,notes/hello.txt,1,hello-web,0,0,true,1,1";
  check_glue "auto-flush dirty authorized created"
    auth_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const handle=mkFile('hello.txt','hello-web');"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'autoflush4',indexedDB:idb});"
     ^ "await api.fsAuthorizeFile("
     ^ "{picker:async()=>[handle],path:'notes/hello.txt'});"
     ^ "const tgt=new EventTarget();"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:tgt,document:null});"
     ^ "const clean0=af.dirty().total;"
     ^ "api.instance.exports.write_v2();"
     ^ "const d=af.dirty();"
     ^ "await af.flushNow();"
     ^ "console.log(clean0+','+d.total+','"
     ^ "+d.authorized.dirty.join('|')+','"
     ^ "+d.opfs.dirty.length+','+af.dirty().total+','"
     ^ "+handle._get())")
    "0,1,notes/hello.txt,0,0,hello-v2!";
  (* Cluster 37: external-change check + reload.  Dirty +
     external is a conflict: check reports it without
     mutation, reload refuses (local kept) until explicit
     discardDirty; clean + external reloads freely. *)
  check_glue "external check conflict reload discard"
    auth_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const handle=mkFile('hello.txt','hello-web');"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'ext1',indexedDB:idb});"
     ^ "await api.fsAuthorizeFile("
     ^ "{picker:async()=>[handle],path:'notes/hello.txt'});"
     ^ "api.instance.exports.write_v2();"
     ^ "handle._setData('external!!');"
     ^ "const chk=await api.fsCheckExternal();"
     ^ "const c=chk.conflicts[0]||{};"
     ^ "const ref=await api.fsReloadExternal();"
     ^ "const extAfterRefuse=handle._get();"
     ^ "const chk2=await api.fsCheckExternal();"
     ^ "const dis=await api.fsReloadExternal("
     ^ "{discardDirty:true});"
     ^ "const chk3=await api.fsCheckExternal();"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "handle._setData('hello-web');"
     ^ "const chk4=await api.fsCheckExternal();"
     ^ "const free=await api.fsReloadExternal();"
     ^ "console.log(chk.checked+','+chk.conflicts.length"
     ^ "+','+c.path+','+c.reason+','+c.baseSize"
     ^ "+','+c.localSize+','+c.externalSize"
     ^ "+','+ref.refused.length+','+ref.refused[0].reason"
     ^ "+','+ref.reloaded.length+','+extAfterRefuse"
     ^ "+','+chk2.conflicts.length"
     ^ "+','+dis.reloaded.length+','+dis.reloaded[0].size"
     ^ "+','+dis.reloaded[0].discardedDirty"
     ^ "+','+chk3.conflicts.length+','+chk3.dirty.length"
     ^ "+','+fl.skippedClean.length"
     ^ "+','+chk4.externalChanges.length"
     ^ "+','+free.reloaded.length"
     ^ "+','+free.reloaded[0].discardedDirty"
     ^ "+','+api.instance.exports.read_it())")
    "1,1,notes/hello.txt,external-modified,9,9,10,1,dirty-local,0,external!!,1,1,10,true,0,0,1,1,1,false,42";
  check_glue "external opfs reload missing overcap"
    webfs_src
    (shim_js ^ fake_handle_js
     ^ "const hello=mkFile('hello.txt','hello-XXX');"
     ^ "const notes=mkDir('notes',[['hello.txt',hello]]);"
     ^ "const root=mkDir('',[['notes',notes]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'ext2'});"
     ^ "let e0='';try{await api.fsCheckExternal()}"
     ^ "catch(e){e0=e.message}"
     ^ "await api.fsOpfsLoad({opfsRoot:root});"
     ^ "hello._setData('hello-web');"
     ^ "const chk=await api.fsCheckExternal({opfsOnly:true});"
     ^ "const rel=await api.fsReloadExternal({opfsOnly:true});"
     ^ "const r1=api.instance.exports.read_it();"
     ^ "const origGet=hello.getFile;"
     ^ "hello.getFile=async()=>{throw new Error('gone')};"
     ^ "const chk2=await api.fsCheckExternal({opfsOnly:true});"
     ^ "const rel2=await api.fsReloadExternal("
     ^ "{opfsOnly:true,discardDirty:true});"
     ^ "const r2=api.instance.exports.read_it();"
     ^ "hello.getFile=origGet;"
     ^ "hello._setData('0123456789ABCDEF');"
     ^ "let e1='';try{await api.fsReloadExternal("
     ^ "{opfsOnly:true,maxFileBytes:4})}"
     ^ "catch(e){e1=e.message}"
     ^ "console.log(e0.includes('no authorized handles')"
     ^ "+','+chk.externalChanges.length"
     ^ "+','+chk.conflicts.length+','+rel.reloaded.length"
     ^ "+','+r1+','+chk2.missing.length"
     ^ "+','+chk2.missing[0].reason"
     ^ "+','+rel2.missing.join('|')"
     ^ "+','+rel2.reloaded.length+','+r2"
     ^ "+','+e1.includes('nothing reloaded')"
     ^ "+','+api.instance.exports.read_it()+','+store.size)")
    "true,1,0,1,42,1,missing-external,notes/hello.txt,0,42,true,42,0";
  (* Cluster 38: directory create/delete propagation
     through the parent handle.  mkdir/mkdir_p dirs flush
     shallow-first before created files; rmdir of a
     preloaded dir is a pending delete until confirmDeletes
     (deepest-first non-recursive removeEntry); a dir
     created+removed before flush drops silently. *)
  let dir_src = {|
@const ND = utf8:"new/deep"
@const NF = utf8:"new/deep/f.txt"
@const DEEP = utf8:"deep"
@const OLD = utf8:"old"
@const TMP = utf8:"tmp"
@const MADE = utf8:"made"
@const GONE = utf8:"gone"
@const MX = utf8:"made/x.txt"
@const X = utf8:"x"
@extern sa_fs_mkdir_p(&path: ptr, path_len: u64) -> i32
@extern sa_fs_remove_dir(&path: ptr, path_len: u64) -> i32
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@do_auth() -> i32:
L_ENTRY:
    a = call @sa_fs_mkdir_p(&ND, 8)
    b = call @sa_fs_write_file(&NF, 14, &DEEP, 4)
    c = call @sa_fs_remove_dir(&OLD, 3)
    d = call @sa_fs_mkdir_p(&TMP, 3)
    e = call @sa_fs_remove_dir(&TMP, 3)
    s1 = add a, b
    s2 = add s1, c
    s3 = add s2, d
    s4 = add s3, e
    return s4
@do_opfs() -> i32:
L_ENTRY:
    a = call @sa_fs_mkdir_p(&MADE, 4)
    b = call @sa_fs_write_file(&MX, 10, &X, 1)
    c = call @sa_fs_remove_dir(&GONE, 4)
    s1 = add a, b
    s2 = add s1, c
    return s2
|} in
  check_glue "authorized mkdir rmdir parent flush"
    dir_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',"
     ^ "[['old',mkDir('old',[])],"
     ^ "['keep.txt',mkFile('keep.txt','k')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'authdir',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "const st=api.instance.exports.do_auth();"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:new EventTarget(),document:null});"
     ^ "const d=af.dirty();"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "const deep=dir._map.get('new')._map.get('deep');"
     ^ "const oldAfterFl=dir._map.has('old');"
     ^ "const tmpAfterFl=dir._map.has('tmp');"
     ^ "const conf=await api.fsFlushAuthorized("
     ^ "{confirmDeletes:true});"
     ^ "const again=await api.fsFlushAuthorized();"
     ^ "console.log(st+','+d.total+','"
     ^ "+d.authorized.createdDirs.join('|')+','"
     ^ "+d.authorized.pendingDeleteDirs.join('|')+','"
     ^ "+fl.createdDirs.join('|')+','+fl.created.join('|')+','"
     ^ "+deep._map.get('f.txt')._get()+','"
     ^ "+fl.pendingDeletes.join('|')+','"
     ^ "+fl.pendingDeleteDirs.join('|')+','"
     ^ "+oldAfterFl+','+tmpAfterFl+','"
     ^ "+conf.deleted.join('|')+','+conf.deletedDirs.join('|')+','"
     ^ "+dir._map.has('old')+','+again.createdDirs.length+','"
     ^ "+af.dirty().total+','+store.size)")
    "0,4,new|new/deep,old,new|new/deep,new/deep/f.txt,deep,old,old,true,false,old,old,false,0,0,0";
  check_glue "opfs mkdir rmdir parent flush"
    dir_src
    (shim_js ^ fake_handle_js
     ^ "const root=mkDir('',[['gone',mkDir('gone',[])],"
     ^ "['keep.txt',mkFile('keep.txt','k')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'opfsdir'});"
     ^ "await api.fsOpfsLoad({opfsRoot:root});"
     ^ "const st=api.instance.exports.do_opfs();"
     ^ "const fl=await api.fsOpfsFlush();"
     ^ "const goneAfterFl=root._map.has('gone');"
     ^ "const conf=await api.fsOpfsFlush("
     ^ "{confirmDeletes:true});"
     ^ "console.log(st+','+fl.createdDirs.join('|')+','"
     ^ "+fl.created.join('|')+','"
     ^ "+root._map.get('made')._map.get('x.txt')._get()+','"
     ^ "+fl.pendingDeleteDirs.join('|')+','"
     ^ "+goneAfterFl+','"
     ^ "+conf.deletedDirs.join('|')+','"
     ^ "+root._map.has('gone')+','+store.size)")
    "0,made,made/x.txt,x,gone,true,gone,false,0";
  (* Cluster 39: externally added files/dirs under an
     authorized/OPFS root are discovered by check/reload,
     and flushing a locally-created file onto an external
     same-path addition conflicts loud (nothing written)
     instead of silently overwriting it; force overwrites
     a file collision, reload loads clean additions and
     refuses collisions until discardDirty. *)
  let added_src = {|
@const PK = utf8:"keep.txt"
@const K2 = utf8:"keep2"
@const PC = utf8:"collide.txt"
@const LOC = utf8:"local"
@const PF = utf8:"fresh.txt"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@extern sa_fs_read_file(&path: ptr, path_len: u64, max_bytes: u64) -> u64!
@extern sa_fs_read_buffer_len(buffer: u64) -> u64
@extern sa_fs_read_buffer_data(buffer: u64) -> &ptr
@write_keep2() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&PK, 8, &K2, 5)
    return st
@write_collide() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&PC, 11, &LOC, 5)
    return st
@read_fresh() -> i32:
L_ENTRY:
    h = call @sa_fs_read_file(&PF, 9, 1024)
    v = ? h
    n = call @sa_fs_read_buffer_len(v)
    ok1 = eq n, 5
    d = call @sa_fs_read_buffer_data(v)
    b0 = load d+0 as u8
    w0 = zext b0 as u64
    ok2 = eq w0, 102
    sum = add ok1, ok2
    ok = eq sum, 2
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|} in
  check_glue "authorized external-added discover collide flush"
    added_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const keep=mkFile('keep.txt','keep');"
     ^ "const dir=mkDir('proj',[['keep.txt',keep]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'added1',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.write_collide();"
     ^ "api.instance.exports.write_keep2();"
     ^ "dir._map.set('collide.txt',"
     ^ "mkFile('collide.txt','external-long'));"
     ^ "dir._map.set('fresh.txt',mkFile('fresh.txt','fresh'));"
     ^ "dir._map.set('freshdir',mkDir('freshdir',[]));"
     ^ "dir._map.set('.git',mkDir('.git',"
     ^ "[['secret',mkFile('secret','s')]]));"
     ^ "const chk=await api.fsCheckExternal();"
     ^ "const rel=await api.fsReloadExternal();"
     ^ "const rf=api.instance.exports.read_fresh();"
     ^ "let fe='';try{await api.fsFlushAuthorized()}"
     ^ "catch(e){fe=e.message}"
     ^ "const keepAfter=keep._get();"
     ^ "const colAfter=dir._map.get('collide.txt')._get();"
     ^ "const fl=await api.fsFlushAuthorized({force:true});"
     ^ "const chk2=await api.fsCheckExternal();"
     ^ "console.log(chk.checked+','"
     ^ "+chk.addedExternal.map(a=>a.path).join('|')+','"
     ^ "+chk.addedExternalDirs.join('|')+','"
     ^ "+chk.conflicts.length+','+chk.conflicts[0].path+','"
     ^ "+chk.conflicts[0].reason+','"
     ^ "+chk.conflicts[0].externalSize+','"
     ^ "+rel.reloaded.map(r=>r.path).join('|')+','"
     ^ "+rel.reloaded[0].added+','"
     ^ "+rel.refused.map(r=>r.path).join('|')+','"
     ^ "+rel.addedDirs.join('|')+','+rf+','"
     ^ "+fe.includes('external-added')+','+keepAfter+','"
     ^ "+colAfter+','+fl.created.join('|')+','"
     ^ "+keep._get()+','+dir._map.get('collide.txt')._get()+','"
     ^ "+dir._map.get('fresh.txt')._get()+','"
     ^ "+chk2.addedExternal.length+','+store.size)")
    "1,collide.txt|fresh.txt,freshdir,1,collide.txt,external-added,13,fresh.txt,true,collide.txt,freshdir,42,true,keep,external-long,collide.txt,keep2,local,fresh,0,0";
  check_glue "opfs external-added scan bound discard"
    added_src
    (shim_js ^ fake_handle_js
     ^ "const keep=mkFile('keep.txt','keep');"
     ^ "const root=mkDir('',[['keep.txt',keep]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'added2'});"
     ^ "await api.fsOpfsLoad({opfsRoot:root});"
     ^ "api.instance.exports.write_collide();"
     ^ "root._map.set('collide.txt',"
     ^ "mkFile('collide.txt','external-long'));"
     ^ "root._map.set('fresh.txt',mkFile('fresh.txt','fresh'));"
     ^ "let be='';try{await api.fsCheckExternal("
     ^ "{opfsOnly:true,maxScanEntries:1})}"
     ^ "catch(e){be=e.message}"
     ^ "const chk=await api.fsCheckExternal({opfsOnly:true});"
     ^ "const rel=await api.fsReloadExternal({opfsOnly:true});"
     ^ "let fe='';try{await api.fsOpfsFlush()}"
     ^ "catch(e){fe=e.message}"
     ^ "const colAfter=root._map.get('collide.txt')._get();"
     ^ "const dis=await api.fsReloadExternal("
     ^ "{opfsOnly:true,discardDirty:true});"
     ^ "const fl=await api.fsOpfsFlush();"
     ^ "console.log(be.includes('maxScanEntries')+','"
     ^ "+chk.addedExternal.map(a=>a.path).join('|')+','"
     ^ "+chk.conflicts.length+','"
     ^ "+rel.reloaded.map(r=>r.path).join('|')+','"
     ^ "+rel.refused.length+','"
     ^ "+api.instance.exports.read_fresh()+','"
     ^ "+fe.includes('external-added')+','+colAfter+','"
     ^ "+dis.reloaded.map(r=>r.path).join('|')+','"
     ^ "+dis.reloaded[0].discardedDirty+','"
     ^ "+fl.skippedClean.length+','"
     ^ "+root._map.get('collide.txt')._get()+','+store.size)")
    "true,collide.txt|fresh.txt,1,fresh.txt,1,42,true,external-long,collide.txt,true,3,external-long,0";
  (* Cluster 40 (lion 98792 four points): folded
     (case/Unicode-normalization) collisions, refused
     parent refuses children, excluded entries do not
     eat the scan bound, TOCTOU recheck + post-create
     size check, tombstone resurrection marking, and
     reload-added dirs locked into the base-dir set. *)
  let lion40_src = {|
@const PC = utf8:"Collide.txt"
@const LOC = utf8:"local"
@const BOX = utf8:"box"
@const PK = utf8:"keep.txt"
@const BACK = utf8:"back"
@const OLD = utf8:"old"
@const FRESH = utf8:"freshdir"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@extern sa_fs_remove_file(&path: ptr, path_len: u64) -> i32
@extern sa_fs_mkdir_p(&path: ptr, path_len: u64) -> i32
@extern sa_fs_remove_dir(&path: ptr, path_len: u64) -> i32
@write_collide() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&PC, 11, &LOC, 5)
    return st
@mkdir_box() -> i32:
L_ENTRY:
    a = call @sa_fs_mkdir_p(&BOX, 3)
    b = call @sa_fs_remove_dir(&BOX, 3)
    s1 = add a, b
    return s1
@remove_old() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_dir(&OLD, 3)
    return st
@resurrect() -> i32:
L_ENTRY:
    a = call @sa_fs_remove_file(&PK, 8)
    b = call @sa_fs_write_file(&PK, 8, &BACK, 4)
    c = call @sa_fs_remove_dir(&OLD, 3)
    d = call @sa_fs_mkdir_p(&OLD, 3)
    s1 = add a, b
    s2 = add s1, c
    s3 = add s2, d
    return s3
@resurrect_clean() -> i32:
L_ENTRY:
    a = call @sa_fs_remove_file(&PK, 8)
    b = call @sa_fs_write_file(&PK, 8, &BACK, 4)
    s1 = add a, b
    return s1
@remove_fresh() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_dir(&FRESH, 8)
    return st
|} in
  check_glue "lion40 folded parent-refused excluded-scan"
    lion40_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion40a',indexedDB:idb,"
     ^ "webFsFiles:{'cafe\\u0301.txt':'sim'}});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.write_collide();"
     ^ "api.instance.exports.mkdir_box();"
     ^ "dir._map.set('collide.txt',"
     ^ "mkFile('collide.txt','external-long'));"
     ^ "dir._map.set('caf\\u00e9.txt',"
     ^ "mkFile('caf\\u00e9.txt','nfc'));"
     ^ "dir._map.set('box',mkDir('box',"
     ^ "[['inner.txt',mkFile('inner.txt','inner')]]));"
     ^ "const git=mkDir('.git',[]);"
     ^ "for(let i=0;i<50;i++)git._map.set('f'+i,mkFile('f'+i,'s'));"
     ^ "dir._map.set('.git',git);"
     ^ "dir._map.set('node_modules',mkDir('node_modules',"
     ^ "[['x',mkFile('x','x')]]));"
     ^ "const chk=await api.fsCheckExternal("
     ^ "{maxScanEntries:5});"
     ^ "const rel=await api.fsReloadExternal();"
     ^ "const dis=await api.fsReloadExternal("
     ^ "{discardDirty:true});"
     ^ "let fe='';try{await api.fsFlushAuthorized({force:true})}"
     ^ "catch(e){fe=e.message}"
     ^ "console.log(chk.scanned+','"
     ^ "+chk.addedExternal.map(a=>a.path).join('|')+','"
     ^ "+chk.addedExternalDirs.join('|')+','"
     ^ "+chk.conflicts.length+','"
     ^ "+chk.conflicts.map(c=>c.reason).join('|')+','"
     ^ "+chk.conflicts[1].foldedWith.length+','"
     ^ "+chk.conflicts[2].foldedWith+','"
     ^ "+rel.reloaded.length+','"
     ^ "+rel.refused.map(r=>r.path).join('|')+','"
     ^ "+rel.refused.map(r=>r.reason).join('|')+','"
     ^ "+dis.reloaded.map(r=>r.path).join('|')+','"
     ^ "+dis.addedDirs.join('|')+','"
     ^ "+dis.refused.map(r=>r.path).join('|')+','"
     ^ "+fe.includes('external-added-folded')+','"
     ^ "+dir._map.get('collide.txt')._get()+','"
     ^ "+dir._map.has('Collide.txt')+','"
     ^ "+dir._map.get('box')._map.get('inner.txt')._get())")
    "5,box/inner.txt|caf\195\169.txt|collide.txt,box,3,external-added|external-added-folded|external-added-folded,9,Collide.txt,0,box|box/inner.txt|caf\195\169.txt|collide.txt,external-added-collides-local|external-added-parent-refused|external-added-folded|external-added-folded,box/inner.txt,box,caf\195\169.txt|collide.txt,true,external-long,false,inner";
  check_glue "lion40 toctou recheck post-create size"
    lion40_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion40b',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.write_collide();"
     ^ "const ogd=dir.getDirectoryHandle.bind(dir);"
     ^ "let inserted=false;"
     ^ "dir.getDirectoryHandle=async(n,o)=>{"
     ^ "try{return await ogd(n,o)}catch(e){"
     ^ "if(n==='Collide.txt'&&!inserted){inserted=true;"
     ^ "dir._map.set('Collide.txt',"
     ^ "mkFile('Collide.txt','raced'))}throw e}};"
     ^ "let e1='';try{await api.fsFlushAuthorized()}"
     ^ "catch(e){e1=e.message+'|'+e.conflicts[0].reason}"
     ^ "const raced=dir._map.get('Collide.txt')._get();"
     ^ "const idb2=mkIdb();"
     ^ "const dir2=mkDir('proj2',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api2=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion40c',indexedDB:idb2});"
     ^ "await api2.fsAuthorizeDirectory({picker:async()=>dir2});"
     ^ "api2.instance.exports.write_collide();"
     ^ "const ogf=dir2.getFileHandle.bind(dir2);"
     ^ "dir2.getFileHandle=async(n,o)=>{"
     ^ "if(n==='Collide.txt'&&o&&o.create"
     ^ "&&!dir2._map.has(n))"
     ^ "dir2._map.set(n,mkFile(n,'raced-two'));"
     ^ "return ogf(n,o)};"
     ^ "let e2='';try{await api2.fsFlushAuthorized()}"
     ^ "catch(e){e2=e.message.includes('appeared during flush')"
     ^ "+'|'+e.conflicts[0].externalSize}"
     ^ "const raced2=dir2._map.get('Collide.txt')._get();"
     ^ "const fl2=await api2.fsFlushAuthorized({force:true});"
     ^ "console.log(e1.includes('appeared during flush')+','"
     ^ "+e1.split('|')[1]+','+raced+','+e2+','+raced2+','"
     ^ "+fl2.created.join('|')+','"
     ^ "+dir2._map.get('Collide.txt')._get())")
    "true,external-added,raced,true|9,raced-two,Collide.txt,local";
  check_glue "lion40 resurrected tombstone marking"
    lion40_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const keep=mkFile('keep.txt','keep');"
     ^ "const dir=mkDir('proj',[['keep.txt',keep],"
     ^ "['old',mkDir('old',[])]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion40d',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "const st=api.instance.exports.resurrect();"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:new EventTarget(),document:null});"
     ^ "const d=af.dirty();"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "const d2=af.dirty();"
     ^ "api.instance.exports.resurrect_clean();"
     ^ "const fl2=await api.fsFlushAuthorized();"
     ^ "console.log(st+','+d.total+','"
     ^ "+d.authorized.resurrected.join('|')+','"
     ^ "+d.authorized.pendingDeletes.length+','"
     ^ "+d.authorized.pendingDeleteDirs.length+','"
     ^ "+fl[0].path+','+fl[0].resurrected+','"
     ^ "+fl.resurrected.join('|')+','"
     ^ "+fl.pendingDeletes.length+','+keep._get()+','"
     ^ "+dir._map.has('old')+','+d2.total+','"
     ^ "+d2.authorized.resurrected.length+','"
     ^ "+fl2.skippedClean.join('|')+','"
     ^ "+fl2.resurrected.join('|')+','+store.size)")
    "0,1,keep.txt|old,0,0,keep.txt,true,keep.txt|old,0,back,true,0,0,keep.txt,keep.txt,0";
  check_glue "lion40 reload dir baseDirs lock"
    lion40_src
    (shim_js ^ fake_handle_js
     ^ "const root=mkDir('',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')],"
     ^ "['old',mkDir('old',[])]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion40e'});"
     ^ "await api.fsOpfsLoad({opfsRoot:root});"
     ^ "api.instance.exports.remove_old();"
     ^ "root._map.get('old')._map.set('new.txt',"
     ^ "mkFile('new.txt','new'));"
     ^ "root._map.set('freshdir',mkDir('freshdir',[]));"
     ^ "const rel=await api.fsReloadExternal("
     ^ "{opfsOnly:true,discardDirty:true});"
     ^ "const st=api.instance.exports.remove_fresh();"
     ^ "const fl=await api.fsOpfsFlush();"
     ^ "const afterFl=root._map.has('freshdir');"
     ^ "const conf=await api.fsOpfsFlush("
     ^ "{confirmDeletes:true});"
     ^ "console.log(rel.addedDirs.join('|')+','"
     ^ "+rel.refused.map(r=>r.path+':'+r.reason).join('|')+','"
     ^ "+st+','"
     ^ "+fl.pendingDeleteDirs.join('|')+','"
     ^ "+afterFl+','"
     ^ "+conf.deletedDirs.join('|')+','"
     ^ "+root._map.has('freshdir')+','+store.size)")
    "freshdir,old/new.txt:external-added-parent-deleted,0,freshdir|old,true,freshdir|old,false,0";
  (* Cluster 41 (lion 98834 follow-up probes): abort
     partial-flush state + retry convergence, exclusion
     by name at any depth, local-local folded pair and
     tombstone-vs-external folded classification with
     delete guard, resurrected consumer contract. *)
  let lion41_src = {|
@const PK = utf8:"keep.txt"
@const BACK = utf8:"back"
@const PA = utf8:"aaa.txt"
@const AAA = utf8:"aaa"
@const ND = utf8:"newdir"
@const PC = utf8:"Collide.txt"
@const PL = utf8:"collide.txt"
@const LOC = utf8:"local"
@const OLD = utf8:"old"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@extern sa_fs_remove_file(&path: ptr, path_len: u64) -> i32
@extern sa_fs_mkdir_p(&path: ptr, path_len: u64) -> i32
@extern sa_fs_remove_dir(&path: ptr, path_len: u64) -> i32
@setup_partial() -> i32:
L_ENTRY:
    a = call @sa_fs_write_file(&PK, 8, &BACK, 4)
    b = call @sa_fs_write_file(&PA, 7, &AAA, 3)
    c = call @sa_fs_mkdir_p(&ND, 6)
    d = call @sa_fs_write_file(&PC, 11, &LOC, 5)
    s1 = add a, b
    s2 = add s1, c
    s3 = add s2, d
    return s3
@write_pair() -> i32:
L_ENTRY:
    a = call @sa_fs_write_file(&PC, 11, &LOC, 5)
    b = call @sa_fs_write_file(&PL, 11, &LOC, 5)
    s1 = add a, b
    return s1
@remove_upper() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_file(&PC, 11)
    return st
@remove_lower() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_file(&PL, 11)
    return st
@resurrect() -> i32:
L_ENTRY:
    a = call @sa_fs_remove_file(&PK, 8)
    b = call @sa_fs_write_file(&PK, 8, &BACK, 4)
    c = call @sa_fs_remove_dir(&OLD, 3)
    d = call @sa_fs_mkdir_p(&OLD, 3)
    s1 = add a, b
    s2 = add s1, c
    s3 = add s2, d
    return s3
|} in
  check_glue "lion41 abort partial retry convergence"
    lion41_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion41a',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.setup_partial();"
     ^ "const ogf=dir.getFileHandle.bind(dir);"
     ^ "let racedOnce=false;"
     ^ "dir.getFileHandle=async(n,o)=>{"
     ^ "if(n==='Collide.txt'&&o&&o.create&&!racedOnce"
     ^ "&&!dir._map.has(n)){racedOnce=true;"
     ^ "dir._map.set(n,mkFile(n,'raced'))}"
     ^ "return ogf(n,o)};"
     ^ "let e=null;try{await api.fsFlushAuthorized()}"
     ^ "catch(x){e=x}"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:new EventTarget(),document:null});"
     ^ "const d=af.dirty();"
     ^ "dir._map.delete('Collide.txt');"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "const d2=af.dirty();"
     ^ "console.log(e.conflicts[0].reason+','"
     ^ "+e.flushed.map(f=>f.path).join('|')+','"
     ^ "+e.createdDirs.join('|')+','"
     ^ "+e.created.join('|')+','"
     ^ "+d.total+','+d.authorized.dirty.join('|')+','"
     ^ "+d.authorized.created.join('|')+','"
     ^ "+d.authorized.createdDirs.length+','"
     ^ "+fl.created.join('|')+','"
     ^ "+fl.skippedClean.join('|')+','"
     ^ "+fl[0].emptyAdoptionPossible+','"
     ^ "+dir._map.get('keep.txt')._get()+','"
     ^ "+dir._map.get('aaa.txt')._get()+','"
     ^ "+dir._map.get('Collide.txt')._get()+','"
     ^ "+dir._map.has('newdir')+','+d2.total)")
    "external-added,keep.txt|aaa.txt,newdir,aaa.txt,1,,Collide.txt,0,Collide.txt,keep.txt|aaa.txt,true,back,aaa,local,true,0";
  check_glue "lion41 exclusion by name any depth"
    lion41_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const sub=mkDir('sub',["
     ^ "['.git',mkDir('.git',[['x',mkFile('x','x')]])],"
     ^ "['node_modules',mkDir('node_modules',"
     ^ "[['y',mkFile('y','y')]])],"
     ^ "['real.txt',mkFile('real.txt','real')]]);"
     ^ "const dir=mkDir('proj',["
     ^ "['keep.txt',mkFile('keep.txt','keep')],"
     ^ "['sub',sub]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion41b',indexedDB:idb});"
     ^ "const info=await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir});"
     ^ "sub._map.get('.git')._map.set('new',"
     ^ "mkFile('new','n'));"
     ^ "sub._map.get('node_modules')._map.set('new2',"
     ^ "mkFile('new2','n'));"
     ^ "sub._map.set('fresh.txt',mkFile('fresh.txt','f'));"
     ^ "dir._map.set('.git',mkDir('.git',"
     ^ "[['top',mkFile('top','t')]]));"
     ^ "const chk=await api.fsCheckExternal();"
     ^ "console.log(info.files.map(f=>f.path).join('|')+','"
     ^ "+info.skipped.map(x=>x.path+':'+x.reason).join('|')"
     ^ "+','+chk.scanned+','+chk.excluded+','"
     ^ "+chk.addedExternal.map(a=>a.path).join('|')+','"
     ^ "+chk.conflicts.length)")
    "keep.txt|sub/real.txt,sub/.git:excluded|sub/node_modules:excluded,4,3,sub/fresh.txt,0";
  check_glue "lion41 local pair tombstone folded delete"
    lion41_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion41c',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.write_pair();"
     ^ "let e1='';try{await api.fsFlushAuthorized()}"
     ^ "catch(e){e1=e.conflicts[0].reason+'|'"
     ^ "+e.conflicts[0].collidesWith}"
     ^ "const neither=!dir._map.has('Collide.txt')"
     ^ "&&!dir._map.has('collide.txt');"
     ^ "api.instance.exports.remove_lower();"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "const idb2=mkIdb();"
     ^ "const dir2=mkDir('proj2',["
     ^ "['Collide.txt',mkFile('Collide.txt','orig')]]);"
     ^ "const api2=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion41d',indexedDB:idb2});"
     ^ "await api2.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir2});"
     ^ "api2.instance.exports.remove_upper();"
     ^ "dir2._map.set('collide.txt',"
     ^ "mkFile('collide.txt','ext'));"
     ^ "const chk=await api2.fsCheckExternal();"
     ^ "let e2='';try{await api2.fsFlushAuthorized("
     ^ "{confirmDeletes:true})}"
     ^ "catch(e){e2=e.conflicts[0].reason+'|'"
     ^ "+e.conflicts[0].foldedName}"
     ^ "const both=dir2._map.has('Collide.txt')"
     ^ "&&dir2._map.has('collide.txt');"
     ^ "dir2._map.delete('collide.txt');"
     ^ "const conf=await api2.fsFlushAuthorized("
     ^ "{confirmDeletes:true});"
     ^ "console.log(e1+','+neither+','"
     ^ "+fl.created.join('|')+','"
     ^ "+chk.conflicts.map(c=>c.path+':'+c.reason+'|'"
     ^ "+c.foldedWith).join(';')+','+e2+','+both+','"
     ^ "+conf.deleted.join('|')+','"
     ^ "+dir2._map.has('Collide.txt'))")
    "local-folded-duplicate|Collide.txt,true,Collide.txt,collide.txt:external-added-folded|Collide.txt,delete-folded-sibling|collide.txt,true,Collide.txt,false";
  check_glue "lion41 resurrected consumer contract"
    lion41_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',["
     ^ "['keep.txt',mkFile('keep.txt','keep')],"
     ^ "['old',mkDir('old',[])]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion41e',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.resurrect();"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:new EventTarget(),document:null});"
     ^ "const d=af.dirty();"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "const d2=af.dirty();"
     ^ "console.log(Array.isArray(d.authorized.resurrected)"
     ^ "+','+d.authorized.resurrected.join('|')+','"
     ^ "+Array.isArray(fl.resurrected)+','"
     ^ "+fl.resurrected.join('|')+','"
     ^ "+fl.find(f=>f.path==='keep.txt').resurrected+','"
     ^ "+fl.pendingDeletes.length+','"
     ^ "+d2.authorized.resurrected.length+','+d2.total)")
    "true,keep.txt|old,true,keep.txt|old,true,0,0,0";
  (* Cluster 42 (lion/komodo probes): emptyAdoption
     lifecycle + createdDirs retry, folded exclusion +
     allowlist + excluded enumeration cap, folded pair
     contents/double-dirty/double-delete, resurrected
     abort retention + cycle dedup + attention union. *)
  let lion42_src = {|
@const PK = utf8:"keep.txt"
@const BACK = utf8:"back"
@const KEEP = utf8:"keep"
@const PA = utf8:"aaa.txt"
@const AAA = utf8:"aaa"
@const ND = utf8:"newdir"
@const ND2 = utf8:"newdir2"
@const PC = utf8:"Collide.txt"
@const PL = utf8:"collide.txt"
@const UP = utf8:"upper-content"
@const LO = utf8:"lower"
@const OLD = utf8:"old"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@extern sa_fs_remove_file(&path: ptr, path_len: u64) -> i32
@extern sa_fs_mkdir_p(&path: ptr, path_len: u64) -> i32
@extern sa_fs_remove_dir(&path: ptr, path_len: u64) -> i32
@setup_adopt() -> i32:
L_ENTRY:
    a = call @sa_fs_write_file(&PA, 7, &AAA, 3)
    b = call @sa_fs_mkdir_p(&ND, 6)
    c = call @sa_fs_mkdir_p(&ND2, 7)
    d = call @sa_fs_write_file(&PC, 11, &UP, 13)
    s1 = add a, b
    s2 = add s1, c
    s3 = add s2, d
    return s3
@write_diff_pair() -> i32:
L_ENTRY:
    a = call @sa_fs_write_file(&PC, 11, &UP, 13)
    b = call @sa_fs_write_file(&PL, 11, &LO, 5)
    s1 = add a, b
    return s1
@remove_both() -> i32:
L_ENTRY:
    a = call @sa_fs_remove_file(&PC, 11)
    b = call @sa_fs_remove_file(&PL, 11)
    s1 = add a, b
    return s1
@remove_lower() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_file(&PL, 11)
    return st
@resurrect_dirty() -> i32:
L_ENTRY:
    a = call @sa_fs_remove_file(&PK, 8)
    b = call @sa_fs_write_file(&PK, 8, &BACK, 4)
    c = call @sa_fs_write_file(&PC, 11, &UP, 13)
    s1 = add a, b
    s2 = add s1, c
    return s2
@cycle() -> i32:
L_ENTRY:
    a = call @sa_fs_remove_file(&PK, 8)
    b = call @sa_fs_write_file(&PK, 8, &KEEP, 4)
    c = call @sa_fs_remove_dir(&OLD, 3)
    d = call @sa_fs_mkdir_p(&OLD, 3)
    s1 = add a, b
    s2 = add s1, c
    s3 = add s2, d
    return s3
|} in
  check_glue "lion42 emptyAdoption lifecycle createdDirs retry"
    lion42_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion42a',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.setup_adopt();"
     ^ "const ogf=dir.getFileHandle.bind(dir);"
     ^ "let raced=false;"
     ^ "dir.getFileHandle=async(n,o)=>{"
     ^ "if(n==='Collide.txt'&&o&&o.create&&!raced){raced=true;"
     ^ "dir._map.set(n,mkFile(n,'raced'))}"
     ^ "return ogf(n,o)};"
     ^ "let e=null;try{await api.fsFlushAuthorized()}"
     ^ "catch(x){e=x}"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:new EventTarget(),document:null});"
     ^ "const d=af.dirty();"
     ^ "dir._map.delete('Collide.txt');"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "const d2=af.dirty();"
     ^ "console.log(e.conflicts[0].reason+','"
     ^ "+e.createdDirs.join('|')+','"
     ^ "+e.emptyAdoptionPossible.join('|')+','"
     ^ "+d.authorized.emptyAdoptionPossible.join('|')+','"
     ^ "+d.authorized.createdDirs.length+','"
     ^ "+d.authorized.created.join('|')+','"
     ^ "+fl.createdDirs.join('|')+','"
     ^ "+fl.emptyAdoptionPossible.join('|')+','"
     ^ "+fl.skippedClean.join('|')+','"
     ^ "+dir._map.has('newdir')+','"
     ^ "+dir._map.has('newdir2')+','"
     ^ "+dir._map.get('Collide.txt')._get()+','"
     ^ "+d2.authorized.emptyAdoptionPossible.length+','"
     ^ "+d2.attentionTotal)")
    "external-added,newdir|newdir2,aaa.txt,aaa.txt,0,Collide.txt,,aaa.txt|Collide.txt,keep.txt|aaa.txt,true,true,upper-content,0,0";
  check_glue "lion42 folded exclusion allowlist enum cap"
    lion42_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const nm=mkDir('node_modules',["
     ^ "['keep.txt',mkFile('keep.txt','k')],"
     ^ "['other.txt',mkFile('other.txt','o')]]);"
     ^ "const dir=mkDir('proj',["
     ^ "['keep.txt',mkFile('keep.txt','keep')],"
     ^ "['.git',mkFile('.git','gitfile')],"
     ^ "['.GIT',mkDir('.GIT',[['x',mkFile('x','x')]])],"
     ^ "['Node_Modules',mkDir('Node_Modules',"
     ^ "[['y',mkFile('y','y')]])],"
     ^ "['node_modules',nm]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion42b',indexedDB:idb});"
     ^ "const info=await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir,"
     ^ "allowPaths:['node_modules/keep.txt'],"
     ^ "maxSkippedPaths:2});"
     ^ "dir._map.set('TARGET',mkDir('TARGET',"
     ^ "[['z',mkFile('z','z')]]));"
     ^ "dir._map.set('dist',mkDir('dist',"
     ^ "[['w',mkFile('w','w')]]));"
     ^ "const chk=await api.fsCheckExternal("
     ^ "{allowPaths:['node_modules/keep.txt'],"
     ^ "maxExcludedPaths:2});"
     ^ "console.log(info.files.map(f=>f.path).join('|')+','"
     ^ "+info.skipped.map(x=>x.path).join('|')+','"
     ^ "+info.skippedTruncated+','"
     ^ "+chk.excluded+','+chk.excludedPaths.join('|')+','"
     ^ "+chk.excludedTruncated+','"
     ^ "+chk.addedExternal.length)")
    "keep.txt|node_modules/keep.txt,.git|.GIT,2,6,.git|.GIT,4,0";
  check_glue "lion42 folded pair contents double dirty delete"
    lion42_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion42c',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.write_diff_pair();"
     ^ "let e1=null;try{await api.fsFlushAuthorized()}"
     ^ "catch(e){e1=e.conflicts[0]}"
     ^ "const snap=api.fsOverlayFiles();"
     ^ "api.instance.exports.remove_lower();"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "const idb2=mkIdb();"
     ^ "const dir2=mkDir('proj2',["
     ^ "['Collide.txt',mkFile('Collide.txt','origU')],"
     ^ "['collide.txt',mkFile('collide.txt','origL')]]);"
     ^ "const api2=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion42d',indexedDB:idb2});"
     ^ "await api2.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir2});"
     ^ "api2.instance.exports.write_diff_pair();"
     ^ "let e2=null;try{await api2.fsFlushAuthorized()}"
     ^ "catch(e){e2=e.conflicts[0]}"
     ^ "const untouched=dir2._map.get('Collide.txt')._get()"
     ^ "+'|'+dir2._map.get('collide.txt')._get();"
     ^ "api2.instance.exports.remove_both();"
     ^ "const conf=await api2.fsFlushAuthorized("
     ^ "{confirmDeletes:true});"
     ^ "console.log(e1.reason+','+e1.localSize+','"
     ^ "+e1.collidesSize+','+e1.contentsDiffer+','"
     ^ "+new TextDecoder().decode(snap['Collide.txt'])"
     ^ "+','+new TextDecoder().decode(snap['collide.txt'])"
     ^ "+','"
     ^ "+fl.created.join('|')+','"
     ^ "+dir._map.get('Collide.txt')._get()+','"
     ^ "+e2.reason+','+e2.contentsDiffer+','+untouched+','"
     ^ "+conf.deleted.join('|')+','"
     ^ "+dir2._map.has('Collide.txt')+','"
     ^ "+dir2._map.has('collide.txt'))")
    "local-folded-duplicate,5,13,true,upper-content,lower,Collide.txt,upper-content,local-folded-duplicate,true,origU|origL,Collide.txt|collide.txt,false,false";
  check_glue "lion42 resurrected abort retention cycle attention"
    lion42_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',["
     ^ "['keep.txt',mkFile('keep.txt','keep')],"
     ^ "['old',mkDir('old',[])]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion42e',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.cycle();"
     ^ "api.instance.exports.cycle();"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:new EventTarget(),document:null});"
     ^ "const d0=af.dirty();"
     ^ "api.instance.exports.resurrect_dirty();"
     ^ "const ogf=dir.getFileHandle.bind(dir);"
     ^ "let raced=false;"
     ^ "dir.getFileHandle=async(n,o)=>{"
     ^ "if(n==='Collide.txt'&&o&&o.create&&!raced){raced=true;"
     ^ "dir._map.set(n,mkFile(n,'raced'))}"
     ^ "return ogf(n,o)};"
     ^ "let e=null;try{await api.fsFlushAuthorized()}"
     ^ "catch(x){e=x}"
     ^ "const d=af.dirty();"
     ^ "dir._map.delete('Collide.txt');"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "const d2=af.dirty();"
     ^ "console.log(d0.authorized.resurrected.join('|')+','"
     ^ "+d0.total+','+d0.attentionPaths.join('|')+','"
     ^ "+e.resurrected.join('|')+','"
     ^ "+d.authorized.resurrected.join('|')+','"
     ^ "+fl.resurrected.join('|')+','"
     ^ "+dir._map.get('keep.txt')._get()+','"
     ^ "+d2.authorized.resurrected.length+','"
     ^ "+d2.attentionTotal)")
    "keep.txt|old,0,keep.txt|old,keep.txt|old,old|keep.txt,old|keep.txt,back,0,0";
  (* Cluster 43 (lion 98986 five probe groups): marker
     stale/scope cleanup, truncation count contract +
     boolean companions + cap validation, allowPaths
     folded normalization, identical folded pair +
     bounded overlay snapshot + confirmDeletes partial
     abort, dirty attention cap + dedup. *)
  let lion43_src = {|
@const PK = utf8:"keep.txt"
@const PO = utf8:"other.txt"
@const KEEP = utf8:"keep"
@const BACK = utf8:"back"
@const OLD = utf8:"old"
@const PA = utf8:"aaa.txt"
@const PB = utf8:"bbb.txt"
@const AAA = utf8:"aaa"
@const BBB = utf8:"bbb"
@const PC = utf8:"Collide.txt"
@const PL = utf8:"collide.txt"
@const SAME = utf8:"same"
@const PG = utf8:"gone.txt"
@const PM = utf8:"mod.txt"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@extern sa_fs_remove_file(&path: ptr, path_len: u64) -> i32
@extern sa_fs_mkdir_p(&path: ptr, path_len: u64) -> i32
@extern sa_fs_remove_dir(&path: ptr, path_len: u64) -> i32
@cycle_keep() -> i32:
L_ENTRY:
    a = call @sa_fs_remove_file(&PK, 8)
    b = call @sa_fs_write_file(&PK, 8, &KEEP, 4)
    c = call @sa_fs_remove_dir(&OLD, 3)
    d = call @sa_fs_mkdir_p(&OLD, 3)
    s1 = add a, b
    s2 = add s1, c
    s3 = add s2, d
    return s3
@cycle_other() -> i32:
L_ENTRY:
    a = call @sa_fs_remove_file(&PO, 9)
    b = call @sa_fs_write_file(&PO, 9, &KEEP, 4)
    s1 = add a, b
    return s1
@remove_keep() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_file(&PK, 8)
    return st
@write_keep_back() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&PK, 8, &BACK, 4)
    return st
@write_same_pair() -> i32:
L_ENTRY:
    a = call @sa_fs_write_file(&PC, 11, &SAME, 4)
    b = call @sa_fs_write_file(&PL, 11, &SAME, 4)
    s1 = add a, b
    return s1
@remove_lower() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_file(&PL, 11)
    return st
@remove_both() -> i32:
L_ENTRY:
    a = call @sa_fs_remove_file(&PC, 11)
    b = call @sa_fs_remove_file(&PL, 11)
    s1 = add a, b
    return s1
@remove_gone() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_file(&PG, 8)
    return st
@remove_mod() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_file(&PM, 7)
    return st
@write_aaa_bbb() -> i32:
L_ENTRY:
    a = call @sa_fs_write_file(&PA, 7, &AAA, 3)
    b = call @sa_fs_write_file(&PB, 7, &BBB, 3)
    s1 = add a, b
    return s1
|} in
  check_glue "lion43 marker stale scope cleanup"
    lion43_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',["
     ^ "['keep.txt',mkFile('keep.txt','keep')],"
     ^ "['old',mkDir('old',[])]]);"
     ^ "const root=mkDir('opfs',"
     ^ "[['other.txt',mkFile('other.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion43a',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "await api.fsOpfsLoad({opfsRoot:root});"
     ^ "api.instance.exports.cycle_keep();"
     ^ "api.instance.exports.cycle_other();"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:new EventTarget(),document:null});"
     ^ "const d=af.dirty();"
     ^ "api.instance.exports.remove_keep();"
     ^ "const d2=af.dirty();"
     ^ "const idb2=mkIdb();"
     ^ "const dir2=mkDir('proj2',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api2=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion43a2',indexedDB:idb2});"
     ^ "await api2.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir2});"
     ^ "api2.instance.exports.cycle_keep();"
     ^ "dir2._map.get('keep.txt')._setData('external-long');"
     ^ "const rl=await api2.fsReloadExternal("
     ^ "{discardDirty:true});"
     ^ "const af2=await api2.fsInstallAutoFlush("
     ^ "{target:new EventTarget(),document:null});"
     ^ "const d3=af2.dirty();"
     ^ "console.log(d.authorized.resurrected.join('|')+','"
     ^ "+d.opfs.resurrected.join('|')+','"
     ^ "+d2.authorized.resurrected.join('|')+','"
     ^ "+d2.opfs.resurrected.join('|')+','"
     ^ "+d2.authorized.pendingDeletes.join('|')+','"
     ^ "+rl.reloaded.map(r=>r.path).join('|')+','"
     ^ "+d3.authorized.resurrected.join('|')+','"
     ^ "+d3.attentionTotal)")
    "keep.txt|old,other.txt,old,other.txt,keep.txt,keep.txt,,1";
  check_glue "lion43 truncation count contract cap validation"
    lion43_src
    (shim_js ^ fake_handle_js
     ^ "const mk=async(root,opts)=>{"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:root,indexedDB:mkIdb()});"
     ^ "const dir=mkDir('proj',["
     ^ "['keep.txt',mkFile('keep.txt','keep')],"
     ^ "['.git',mkDir('.git',[])],"
     ^ "['node_modules',mkDir('node_modules',[])],"
     ^ "['target',mkDir('target',[])]]);"
     ^ "return{api,dir,info:await api.fsAuthorizeDirectory("
     ^ "Object.assign({picker:async()=>dir},opts))}};"
     ^ "let seen=null;"
     ^ "const a=await mk('lion43b',{maxSkippedPaths:1,"
     ^ "confirmPreload:async s=>{seen=s;return true}});"
     ^ "const b=await mk('lion43b2',{maxSkippedPaths:0});"
     ^ "const bad=[];"
     ^ "for(const v of[-1,1.5,NaN]){"
     ^ "try{await mk('lion43bx',{maxSkippedPaths:v});"
     ^ "bad.push('no')}catch(e){"
     ^ "bad.push(String(e.message).includes("
     ^ "'non-negative integer'))}}"
     ^ "const chk=await a.api.fsCheckExternal("
     ^ "{maxExcludedPaths:1});"
     ^ "let bad2='';try{await a.api.fsCheckExternal("
     ^ "{maxExcludedPaths:-1})}catch(e){"
     ^ "bad2=String(e.message).includes("
     ^ "'non-negative integer')}"
     ^ "console.log(a.info.skipped.length+','"
     ^ "+a.info.skippedTruncated+','"
     ^ "+typeof a.info.skippedTruncated+','"
     ^ "+a.info.hasSkippedTruncated+','"
     ^ "+seen.skippedTruncated+','"
     ^ "+b.info.skipped.length+','"
     ^ "+b.info.skippedTruncated+','"
     ^ "+b.info.hasSkippedTruncated+','"
     ^ "+bad.join('|')+','"
     ^ "+chk.excluded+','+chk.excludedPaths.length+','"
     ^ "+chk.excludedTruncated+','"
     ^ "+typeof chk.excludedTruncated+','"
     ^ "+chk.hasExcludedTruncated+','+bad2)")
    "1,2,number,true,2,0,3,true,true|true|true,3,1,2,number,true,true";
  check_glue "lion43 allowPaths folded normalization"
    lion43_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',["
     ^ "['keep.txt',mkFile('keep.txt','keep')],"
     ^ "['.GIT',mkDir('.GIT',"
     ^ "[['config',mkFile('config','c')],"
     ^ "['other',mkFile('other','o')]])],"
     ^ "['node_modules',mkDir('node_modules',["
     ^ "['keep.txt',mkFile('keep.txt','k')],"
     ^ "['other.txt',mkFile('other.txt','o')]])],"
     ^ "['node_modules2',mkDir('node_modules2',"
     ^ "[['x.txt',mkFile('x.txt','x')]])]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion43c',indexedDB:idb});"
     ^ "const info=await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir,allowPaths:["
     ^ "'/.git/./config/',"
     ^ "'NODE_MODULES\\\\keep.txt']});"
     ^ "const bad=[];"
     ^ "for(const p of['../escape','','/','a/../../b']){"
     ^ "const api2=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'lion43cx',"
     ^ "indexedDB:mkIdb()});"
     ^ "try{await api2.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir,allowPaths:[p]});"
     ^ "bad.push('no')}catch(e){"
     ^ "bad.push(String(e.message).includes("
     ^ "'allowPaths entry'))}}"
     ^ "console.log(info.files.map(f=>f.path).sort()"
     ^ ".join('|')+','"
     ^ "+info.skipped.map(x=>x.path).sort().join('|')+','"
     ^ "+bad.join('|'))")
    ".GIT/config|keep.txt|node_modules/keep.txt|node_modules2/x.txt,.GIT/other|node_modules/other.txt,true|true|true|true";
  check_glue "lion43 identical pair overlay bounds delete abort"
    lion43_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion43d',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.write_same_pair();"
     ^ "let e1=null;try{await api.fsFlushAuthorized()}"
     ^ "catch(e){e1=e.conflicts[0]}"
     ^ "const neither=!dir._map.has('Collide.txt')"
     ^ "&&!dir._map.has('collide.txt');"
     ^ "const one=api.fsOverlayFiles("
     ^ "{paths:['Collide.txt']});"
     ^ "one['Collide.txt'][0]=88;"
     ^ "const again=new TextDecoder().decode("
     ^ "api.fsOverlayFiles({paths:['Collide.txt']})"
     ^ "['Collide.txt']);"
     ^ "const bad=[];"
     ^ "for(const o of[{maxTotalBytes:3},"
     ^ "{maxTotalBytes:-1},{paths:['../x']}]){"
     ^ "try{api.fsOverlayFiles(o);bad.push('no')}"
     ^ "catch(e){bad.push('loud')}}"
     ^ "api.instance.exports.remove_lower();"
     ^ "const withDel=api.fsOverlayFiles("
     ^ "{includeDeleted:true});"
     ^ "const fl=await api.fsFlushAuthorized();"
     ^ "const dir2=mkDir('proj2',["
     ^ "['Collide.txt',mkFile('Collide.txt','origU')],"
     ^ "['collide.txt',mkFile('collide.txt','origL')],"
     ^ "['gone.txt',mkFile('gone.txt','g')],"
     ^ "['mod.txt',mkFile('mod.txt','m')]]);"
     ^ "const api2=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion43d2',"
     ^ "indexedDB:mkIdb()});"
     ^ "await api2.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir2});"
     ^ "api2.instance.exports.remove_both();"
     ^ "const ore=dir2.removeEntry.bind(dir2);"
     ^ "let raced=false;"
     ^ "dir2.removeEntry=async n=>{await ore(n);"
     ^ "if(n==='Collide.txt'&&!raced){raced=true;"
     ^ "dir2._map.set('COLLIDE.txt',"
     ^ "mkFile('COLLIDE.txt','ext'))}};"
     ^ "let e2=null;try{await api2.fsFlushAuthorized("
     ^ "{confirmDeletes:true})}catch(e){e2=e}"
     ^ "const mid=dir2._map.has('collide.txt')"
     ^ "&&dir2._map.has('COLLIDE.txt')"
     ^ "&&!dir2._map.has('Collide.txt');"
     ^ "dir2._map.delete('COLLIDE.txt');"
     ^ "const conf=await api2.fsFlushAuthorized("
     ^ "{confirmDeletes:true});"
     ^ "api2.instance.exports.remove_gone();"
     ^ "dir2._map.delete('gone.txt');"
     ^ "const conf2=await api2.fsFlushAuthorized("
     ^ "{confirmDeletes:true});"
     ^ "api2.instance.exports.remove_mod();"
     ^ "dir2._map.get('mod.txt')._setData('modified-long');"
     ^ "let e3=null;try{await api2.fsFlushAuthorized("
     ^ "{confirmDeletes:true})}catch(e){e3=e}"
     ^ "const stillMod=dir2._map.has('mod.txt');"
     ^ "const conf3=await api2.fsFlushAuthorized("
     ^ "{confirmDeletes:true,force:true});"
     ^ "console.log(e1.reason+','+e1.identicalContents+','"
     ^ "+e1.contentsDiffer+','+e1.resolution+','+neither+','"
     ^ "+Object.keys(one).join('|')+','+again+','"
     ^ "+bad.join('|')+','"
     ^ "+(withDel['collide.txt']===null)+','"
     ^ "+fl.created.join('|')+','"
     ^ "+e2.conflicts[0].reason+','"
     ^ "+e2.deleted.join('|')+','"
     ^ "+e2.pendingDeletes.join('|')+','+mid+','"
     ^ "+conf.deleted.join('|')+','"
     ^ "+conf2.deleted.join('|')+','"
     ^ "+conf2.alreadyMissing.join('|')+','"
     ^ "+e3.conflicts[0].reason+','+stillMod+','"
     ^ "+conf3.deleted.join('|')+','"
     ^ "+dir2._map.has('mod.txt'))")
    "local-folded-duplicate,true,false,delete-one-side,true,Collide.txt,same,loud|loud|loud,true,Collide.txt,delete-folded-sibling,Collide.txt,collide.txt,true,collide.txt,gone.txt,gone.txt,delete-external-modified,true,mod.txt,false";
  check_glue "lion43 dirty attention cap dedup"
    lion43_src
    (shim_js ^ fake_handle_js
     ^ "const idb=mkIdb();"
     ^ "const dir=mkDir('proj',["
     ^ "['keep.txt',mkFile('keep.txt','keep')],"
     ^ "['old',mkDir('old',[])]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],"
     ^ "{localStorage:shim,fsRoot:'lion43e',indexedDB:idb});"
     ^ "await api.fsAuthorizeDirectory({picker:async()=>dir});"
     ^ "api.instance.exports.cycle_keep();"
     ^ "api.instance.exports.write_keep_back();"
     ^ "api.instance.exports.write_aaa_bbb();"
     ^ "const af=await api.fsInstallAutoFlush("
     ^ "{target:new EventTarget(),document:null});"
     ^ "const d=af.dirty();"
     ^ "const cap2=af.dirty({maxAttentionPaths:2});"
     ^ "const cap0=af.dirty({maxAttentionPaths:0});"
     ^ "const bad=[];"
     ^ "for(const v of[-1,1.5,NaN]){"
     ^ "try{af.dirty({maxAttentionPaths:v});"
     ^ "bad.push('no')}catch(e){"
     ^ "bad.push(String(e.message).includes("
     ^ "'non-negative integer'))}}"
     ^ "console.log(d.total+','+d.attentionTotal+','"
     ^ "+d.attentionPaths.length+','"
     ^ "+d.attentionTruncated+','"
     ^ "+d.authorized.dirty.join('|')+','"
     ^ "+d.authorized.created.join('|')+','"
     ^ "+d.authorized.resurrected.join('|')+','"
     ^ "+cap2.attentionPaths.length+','"
     ^ "+cap2.attentionTruncated+','"
     ^ "+cap2.attentionTotal+','"
     ^ "+cap2.authorized.created.length+','"
     ^ "+cap0.attentionPaths.length+','"
     ^ "+cap0.attentionTruncated+','"
     ^ "+cap0.attentionTotal+','+bad.join('|'))")
    "3,4,4,0,keep.txt,aaa.txt|bbb.txt,keep.txt|old,2,2,4,2,0,4,4,true|true|true";
  (* Cluster 44: cross-tab coordination.  Two tabs share
     one authorized dir; tab A flushExclusive under a Web
     Lock announces on BroadcastChannel, tab B auto-checks
     external changes and reloads dirty-safe.  Missing
     BroadcastChannel / requireLock without locks are
     loud; unlocked fallback is counted, not claimed. *)
  let xt44_src = {|
@const PK = utf8:"keep.txt"
@const LONG = utf8:"back-long"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@write_keep_long() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&PK, 8, &LONG, 9)
    return st
|} in
  let fake_bc_js =
    "const bus={subs:new Set()};"
    ^ "class FakeBC{constructor(n){this.name=n;"
    ^ "this._ls=new Set();bus.subs.add(this)}"
    ^ "postMessage(m){for(const o of bus.subs)"
    ^ "if(o!==this&&o.name===this.name)"
    ^ "for(const f of o._ls)"
    ^ "queueMicrotask(()=>f({data:m}))}"
    ^ "addEventListener(t,f){this._ls.add(f)}"
    ^ "removeEventListener(t,f){this._ls.delete(f)}"
    ^ "close(){bus.subs.delete(this)}}"
    ^ "const tick=()=>new Promise(r=>setTimeout(r,20));"
  in
  check_glue "xt44 cross-tab announce auto-check reload"
    xt44_src
    (shim_js ^ fake_handle_js ^ fake_bc_js
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const mk=async(root)=>{"
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:root,"
     ^ "indexedDB:mkIdb()});"
     ^ "await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir});return api};"
     ^ "const api1=await mk('xt44a');"
     ^ "const api2=await mk('xt44b');"
     ^ "let got=null;"
     ^ "const ct2=await api2.fsInstallCrossTab("
     ^ "{id:'tab-b',BroadcastChannel:FakeBC,"
     ^ "onExternal:(m,c)=>{got={m,c}}});"
     ^ "const lockNames=[];"
     ^ "let chain=Promise.resolve();"
     ^ "const locks={request:(n,cb)=>{lockNames.push(n);"
     ^ "const run=chain.then(cb);"
     ^ "chain=run.catch(()=>{});return run}};"
     ^ "const ct1=await api1.fsInstallCrossTab("
     ^ "{id:'tab-a',BroadcastChannel:FakeBC,locks});"
     ^ "api1.instance.exports.write_keep_long();"
     ^ "const res=await ct1.flushExclusive();"
     ^ "await tick();"
     ^ "const rl=await api2.fsReloadExternal({});"
     ^ "const ov=await api2.fsOverlayFiles("
     ^ "{paths:['keep.txt']});"
     ^ "console.log(res.authorized.map(e=>e.path).join('|')+','"
     ^ "+lockNames.join('|')+','"
     ^ "+ct1.stats().lockedFlushes+','"
     ^ "+ct1.stats().sent+','+ct1.stats().received+','"
     ^ "+got.m.scope+','+got.m.paths.join('|')+','"
     ^ "+got.c.externalChanges.map(x=>x.path).join('|')"
     ^ "+','+ct2.stats().received+','"
     ^ "+ct2.stats().checks+','"
     ^ "+rl.reloaded.map(r=>r.path).join('|')+','"
     ^ "+new TextDecoder().decode(ov['keep.txt']))")
    "keep.txt,sa-wasm-fs-flush,1,1,0,authorized,keep.txt,keep.txt,1,1,keep.txt,back-long";
  check_glue "xt44 missing channel require-lock unlocked"
    xt44_src
    (shim_js ^ fake_handle_js ^ fake_bc_js
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'xt44c',"
     ^ "indexedDB:mkIdb()});"
     ^ "await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir});"
     ^ "let e1='';try{await api.fsInstallCrossTab("
     ^ "{BroadcastChannel:null})}catch(e){e1=e.message}"
     ^ "let e2='';try{await api.fsInstallCrossTab("
     ^ "{channel:{}})}catch(e){e2=e.message}"
     ^ "const ct=await api.fsInstallCrossTab("
     ^ "{id:'tab-c',BroadcastChannel:FakeBC,"
     ^ "locks:null,requireLock:true});"
     ^ "let e3='';try{await ct.flushExclusive()}"
     ^ "catch(e){e3=e.message}"
     ^ "const ct2=await api.fsInstallCrossTab("
     ^ "{id:'tab-d',BroadcastChannel:FakeBC,locks:null});"
     ^ "api.instance.exports.write_keep_long();"
     ^ "const res=await ct2.flushExclusive();"
     ^ "console.log(e1.includes('needs BroadcastChannel')"
     ^ "+','+e2.includes('postMessage')+','"
     ^ "+e3.includes('requireLock')+','"
     ^ "+ct.stats().errors+','"
     ^ "+res.authorized.map(e=>e.path).join('|')+','"
     ^ "+ct2.stats().unlockedFlushes+','"
     ^ "+ct2.stats().lockedFlushes)")
    "true,true,true,1,keep.txt,1,0";
  check_glue "xt44 foreign ignored onerror uninstall"
    xt44_src
    (shim_js ^ fake_handle_js ^ fake_bc_js
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'xt44e',"
     ^ "indexedDB:mkIdb()});"
     ^ "await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir});"
     ^ "let errs=0;"
     ^ "const ct=await api.fsInstallCrossTab("
     ^ "{id:'tab-e',BroadcastChannel:FakeBC,"
     ^ "autoCheck:false,"
     ^ "onExternal:()=>{throw new Error('boom')},"
     ^ "onError:()=>{errs++}});"
     ^ "const raw=new FakeBC('sa-wasm-fs');"
     ^ "raw.postMessage({type:'other',id:'x'});"
     ^ "raw.postMessage({type:'sa-wasm-fs-flushed',"
     ^ "id:'tab-e',scope:'authorized',paths:[]});"
     ^ "raw.postMessage({type:'sa-wasm-fs-flushed',"
     ^ "id:'tab-z',scope:'authorized',"
     ^ "paths:['keep.txt']});"
     ^ "await tick();"
     ^ "const s1=ct.stats();"
     ^ "ct.uninstall();"
     ^ "raw.postMessage({type:'sa-wasm-fs-flushed',"
     ^ "id:'tab-z',scope:'authorized',paths:[]});"
     ^ "await tick();"
     ^ "const s2=ct.stats();"
     ^ "console.log(s1.received+','+s1.ignored+','"
     ^ "+s1.errors+','+errs+','+s1.checks+','"
     ^ "+s2.received+','+s2.ignored)")
    "1,2,1,1,0,1,2";
  (* Cluster 45: drag-drop / file-input import + export.
     Import preflights whole-batch (caps, escapes,
     duplicates incl. folded, existing targets) before
     reading; into an authorized root it lands dirty in
     the overlay and flush writes it back; export gives
     bytes+Blob, download clicks an anchor, drop import
     wires dragover/drop with stats. *)
  let imp45_js =
    "const mkUp=(name,text,rel)=>({name,"
    ^ "webkitRelativePath:rel||'',"
    ^ "size:new TextEncoder().encode(text).length,"
    ^ "arrayBuffer:async()=>new TextEncoder()"
    ^ ".encode(text).buffer});"
  in
  check_glue "imp45 simulated import refusals overwrite"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp45a'});"
     ^ "const r=await api.fsImportFiles("
     ^ "[mkUp('a.txt','alpha'),"
     ^ "mkUp('b.txt','beta','sub/b.txt')],{into:'in'});"
     ^ "const wf=api.webFsFiles();"
     ^ "const errs=[];"
     ^ "const attempt=async(f,o)=>{try{await api"
     ^ ".fsImportFiles(f,o);errs.push('no')}"
     ^ "catch(e){errs.push(e.message)}};"
     ^ "await attempt([mkUp('a.txt','x')],{into:'in'});"
     ^ "await attempt([mkUp('A.txt','x'),"
     ^ "mkUp('a.txt','y')],{into:'other'});"
     ^ "await attempt([mkUp('../esc.txt','x')],{});"
     ^ "await attempt([mkUp('big.bin','12345')],"
     ^ "{maxFileBytes:4});"
     ^ "const r2=await api.fsImportFiles("
     ^ "[mkUp('a.txt','ALPHA2')],"
     ^ "{into:'in',overwrite:true});"
     ^ "const wf2=api.webFsFiles();"
     ^ "console.log(r.imported.join('|')+','+r.totalBytes"
     ^ "+','+new TextDecoder().decode(wf['in/a.txt'])"
     ^ "+','+new TextDecoder().decode(wf['in/sub/b.txt'])"
     ^ "+','+errs.map(e=>e.includes('already exists')"
     ^ "||e.includes('duplicate')||e.includes('escapes')"
     ^ "||e.includes('maxFileBytes')).join('|')"
     ^ "+','+('other/A.txt' in wf2)+','+('esc.txt' in wf2)"
     ^ "+','+r2.overwritten.join('|')+','"
     ^ "+new TextDecoder().decode(wf2['in/a.txt']))")
    "in/a.txt|in/sub/b.txt,9,alpha,beta,true|true|true|true,false,false,in/a.txt,ALPHA2";
  check_glue "imp45 authorized root import flush"
    xt44_src
    (shim_js ^ fake_handle_js ^ imp45_js
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp45b',"
     ^ "indexedDB:mkIdb()});"
     ^ "await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir});"
     ^ "const r=await api.fsImportFiles("
     ^ "[mkUp('new.txt','dropped'),"
     ^ "mkUp('deep.txt','deep','sub/deep.txt')]);"
     ^ "const lsKeys=[...store.keys()]"
     ^ ".filter(k=>k.includes('new.txt')).length;"
     ^ "const fl=await api.fsFlushAuthorized({});"
     ^ "console.log(r.imported.join('|')+','+lsKeys+','"
     ^ "+fl.map(e=>e.path).join('|')+','"
     ^ "+dir._map.get('new.txt')._get()+','"
     ^ "+dir._map.get('sub')._map.get('deep.txt')"
     ^ "._get())")
    "new.txt|sub/deep.txt,0,new.txt|sub/deep.txt,dropped,deep";
  check_glue "imp45 export download drop"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp45c'});"
     ^ "await api.fsImportFiles([mkUp('out.txt','bye')]);"
     ^ "const exp=await api.fsExportFile('out.txt');"
     ^ "let e1='';try{await api.fsExportFile('nope.txt')}"
     ^ "catch(e){e1=e.message}"
     ^ "let clicked=null;"
     ^ "const doc={body:{appendChild:()=>{}},"
     ^ "createElement:()=>({click(){clicked=this.download},"
     ^ "remove(){}})};"
     ^ "const dl=await api.fsDownloadFile('out.txt',"
     ^ "{document:doc,URL:{createObjectURL:()=>'blob:x',"
     ^ "revokeObjectURL:()=>{}}});"
     ^ "const tgt=new EventTarget();"
     ^ "let imported=null;"
     ^ "const drop=await api.fsInstallDropImport(tgt,"
     ^ "{into:'dropped',onImport:r=>{imported=r}});"
     ^ "const ev=new Event('drop');"
     ^ "ev.dataTransfer={files:[mkUp('d.txt','dropdata')]};"
     ^ "tgt.dispatchEvent(ev);"
     ^ "await new Promise(r=>setTimeout(r,30));"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(exp.name+','+exp.size+','"
     ^ "+new TextDecoder().decode(exp.bytes)+','"
     ^ "+(exp.blob&&exp.blob.size)+','"
     ^ "+e1.includes('no such file')+','+clicked+','"
     ^ "+dl.size+','+drop.stats().drops+','"
     ^ "+drop.stats().imported+','"
     ^ "+imported.imported.join('|')+','"
     ^ "+new TextDecoder().decode(wf['dropped/d.txt']))")
    "out.txt,3,bye,3,true,out.txt,3,1,1,dropped/d.txt,dropdata";
  (* Cluster 46: lion 99121 seven probe groups on the
     cluster-45 import/export face.  External-added /
     external-modified import targets conflict at flush
     (overwrite import never silently covers external
     content); partial import reports imported/remaining
     and {resume:true} converges; caps recheck actual
     bytes serially; relative-path boundaries + NFC
     storage; export copy/mime-guess flag; download name
     sanitized + delayed revoke + anchor cleanup; drop
     files-only, once-only, uninstall detaches. *)
  check_glue "imp46 external conflict partial resume"
    xt44_src
    (shim_js ^ fake_handle_js ^ imp45_js
     ^ "const dir=mkDir('proj',"
     ^ "[['keep.txt',mkFile('keep.txt','keep')]]);"
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp46a',"
     ^ "indexedDB:mkIdb()});"
     ^ "await api.fsAuthorizeDirectory("
     ^ "{picker:async()=>dir});"
     ^ "dir._map.set('ext.txt',"
     ^ "mkFile('ext.txt','external'));"
     ^ "let e1='';try{await api.fsImportFiles("
     ^ "[mkUp('ext.txt','mine')])}"
     ^ "catch(e){e1=e.message}"
     ^ "const r=await api.fsImportFiles("
     ^ "[mkUp('ext.txt','mine')],{overwrite:true});"
     ^ "let e2='';try{await api.fsFlushAuthorized({})}"
     ^ "catch(e){e2=e.message}"
     ^ "const extBefore=dir._map.get('ext.txt')._get();"
     ^ "await api.fsFlushAuthorized({force:true});"
     ^ "dir._map.get('keep.txt')._setData('keep-ext-long');"
     ^ "const r2=await api.fsImportFiles("
     ^ "[mkUp('keep.txt','mine2')],{overwrite:true});"
     ^ "let e3='';try{await api.fsFlushAuthorized({})}"
     ^ "catch(e){e3=e.message}"
     ^ "const api2=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp46b'});"
     ^ "let boom=true;"
     ^ "const flaky={name:'f2.txt',size:2,"
     ^ "arrayBuffer:async()=>{if(boom)throw new Error("
     ^ "'read boom');return new TextEncoder()"
     ^ ".encode('f2').buffer}};"
     ^ "let perr=null;try{await api2.fsImportFiles("
     ^ "[mkUp('f1.txt','f1'),flaky,mkUp('f3.txt','f3')])}"
     ^ "catch(e){perr=e}"
     ^ "boom=false;"
     ^ "const rr=await api2.fsImportFiles("
     ^ "[mkUp('f1.txt','f1'),flaky,mkUp('f3.txt','f3')],"
     ^ "{resume:true});"
     ^ "const api3=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'q46',"
     ^ "fsQuotaBytes:50});"
     ^ "let qerr=null;try{await api3.fsImportFiles("
     ^ "[mkUp('a.txt','0123456789'),"
     ^ "mkUp('b.txt','0123456789')])}catch(e){qerr=e}"
     ^ "const wf3=api3.webFsFiles();"
     ^ "console.log(e1.includes('externally')+','"
     ^ "+r.externalConflicts.map(c=>c.reason).join('|')"
     ^ "+','+e2.includes('external-added')+','+extBefore"
     ^ "+','+dir._map.get('ext.txt')._get()+','"
     ^ "+r2.externalConflicts.map(c=>c.reason).join('|')"
     ^ "+','+e3.includes('conflict')+','"
     ^ "+dir._map.get('keep.txt')._get()+','"
     ^ "+perr.imported.join('|')+','"
     ^ "+perr.remaining.join('|')+','+perr.failed+','"
     ^ "+rr.skipped.join('|')+','+rr.imported.join('|')"
     ^ "+','+qerr.imported.join('|')+','"
     ^ "+('a.txt' in wf3)+','+('b.txt' in wf3))")
    "true,external-added,true,external,mine,external-modified,true,keep-ext-long,f1.txt,f2.txt|f3.txt,f2.txt,f1.txt,f2.txt|f3.txt,a.txt,true,false";
  check_glue "imp46 caps actual bytes path bounds nfc"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp46c'});"
     ^ "const lie={name:'lie.bin',size:1,"
     ^ "arrayBuffer:async()=>new TextEncoder()"
     ^ ".encode('123456').buffer};"
     ^ "let lerr=null;try{await api.fsImportFiles("
     ^ "[mkUp('ok.txt','ok'),lie],{maxFileBytes:4})}"
     ^ "catch(e){lerr=e}"
     ^ "const errs=[];"
     ^ "const attempt=async(f)=>{try{await api"
     ^ ".fsImportFiles(f);errs.push('no')}"
     ^ "catch(e){errs.push(e.message)}};"
     ^ "await attempt([{name:'nan.bin',size:NaN,"
     ^ "arrayBuffer:async()=>new ArrayBuffer(0)}]);"
     ^ "await attempt([mkUp('b.txt','x','a/../b.txt')]);"
     ^ "await attempt([mkUp('abs.txt','x','/abs.txt')]);"
     ^ "await attempt([mkUp('dir','', 'dir/')]);"
     ^ "const nfd='cafe\\u0301.txt';"
     ^ "const rn=await api.fsImportFiles("
     ^ "[mkUp(nfd,'cafe'),mkUp('zero.bin','')]);"
     ^ "await attempt([mkUp('caf\\u00e9.txt','x')]);"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(lerr.imported.join('|')+','"
     ^ "+lerr.message.includes('actual bytes')+','"
     ^ "+('lie.bin' in wf)+','"
     ^ "+errs.map(e=>e.includes('invalid size')"
     ^ "||e.includes('relative file path')"
     ^ "||e.includes('already exists')).join('|')+','"
     ^ "+rn.imported.join('|')+','"
     ^ "+Object.keys(wf).sort().join('|'))")
    "ok.txt,true,false,true|true|true|true|true,caf\195\169.txt|zero.bin,caf\195\169.txt|ok.txt|zero.bin";
  check_glue "imp46 export mime copy download sanitize"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp46d'});"
     ^ "await api.fsImportFiles([mkUp('a.md','hello'),"
     ^ "mkUp('b.xyz','zz')]);"
     ^ "const exp=await api.fsExportFile('a.md');"
     ^ "exp.bytes[0]=88;"
     ^ "const blobText=await exp.blob.text();"
     ^ "const exp2=await api.fsExportFile('a.md');"
     ^ "const exp3=await api.fsExportFile('b.xyz');"
     ^ "const exp4=await api.fsExportFile('a.md',"
     ^ "{type:'text/x-custom'});"
     ^ "let revoked=0,timerCb=null,removed=0,clicked=null;"
     ^ "const doc={body:{appendChild:()=>{}},"
     ^ "createElement:()=>({click(){clicked=this.download},"
     ^ "remove(){removed++}})};"
     ^ "const dl=await api.fsDownloadFile('a.md',"
     ^ "{name:'../../evil?.txt',document:doc,"
     ^ "URL:{createObjectURL:()=>'blob:x',"
     ^ "revokeObjectURL:()=>{revoked++}},"
     ^ "setTimeout:(cb,ms)=>{timerCb=cb;return{}}});"
     ^ "const revokedBefore=revoked;"
     ^ "timerCb();"
     ^ "let derr='';const doc2={body:{appendChild:()=>{}},"
     ^ "createElement:()=>({click(){throw new Error("
     ^ "'click boom')},remove(){removed++}})};"
     ^ "try{await api.fsDownloadFile('a.md',"
     ^ "{document:doc2,URL:{createObjectURL:()=>'blob:y',"
     ^ "revokeObjectURL:()=>{revoked++}},"
     ^ "setTimeout:(cb)=>{timerCb=cb;return{}}})}"
     ^ "catch(e){derr=e.message}"
     ^ "console.log(exp.type+','+exp.typeGuessed+','"
     ^ "+blobText+','"
     ^ "+new TextDecoder().decode(exp2.bytes)+','"
     ^ "+exp3.type+','+exp3.typeGuessed+','"
     ^ "+exp4.type+','+exp4.typeGuessed+','"
     ^ "+dl.name+','+clicked+','+revokedBefore+','"
     ^ "+revoked+','+derr+','+removed)")
    "text/markdown,true,hello,hello,application/octet-stream,false,text/x-custom,false,evil_.txt,evil_.txt,0,1,click boom,2";
  check_glue "imp46 drop files only once uninstall"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp46e'});"
     ^ "const tgt=new EventTarget();"
     ^ "const d1=await api.fsInstallDropImport(tgt,"
     ^ "{into:'drop'});"
     ^ "const d2=await api.fsInstallDropImport(tgt,"
     ^ "{into:'drop'});"
     ^ "const overText=new Event('dragover',"
     ^ "{cancelable:true});"
     ^ "overText.dataTransfer={types:['text/plain']};"
     ^ "tgt.dispatchEvent(overText);"
     ^ "const overFiles=new Event('dragover',"
     ^ "{cancelable:true});"
     ^ "overFiles.dataTransfer={types:['Files']};"
     ^ "tgt.dispatchEvent(overFiles);"
     ^ "const dropText=new Event('drop');"
     ^ "dropText.dataTransfer={types:['text/plain']};"
     ^ "tgt.dispatchEvent(dropText);"
     ^ "const dropEv=new Event('drop');"
     ^ "dropEv.dataTransfer={types:['Files'],"
     ^ "files:[mkUp('d.txt','dropdata')]};"
     ^ "tgt.dispatchEvent(dropEv);"
     ^ "await new Promise(r=>setTimeout(r,40));"
     ^ "d1.uninstall();d2.uninstall();"
     ^ "const dropEv2=new Event('drop');"
     ^ "dropEv2.dataTransfer={types:['Files'],"
     ^ "files:[mkUp('e.txt','edata')]};"
     ^ "tgt.dispatchEvent(dropEv2);"
     ^ "await new Promise(r=>setTimeout(r,40));"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(overText.defaultPrevented+','"
     ^ "+overFiles.defaultPrevented+','"
     ^ "+(d1.stats().ignored+d2.stats().ignored)+','"
     ^ "+(d1.stats().drops+d2.stats().drops)+','"
     ^ "+(d1.stats().imported+d2.stats().imported)+','"
     ^ "+(d1.stats().errors+d2.stats().errors)+','"
     ^ "+('drop/d.txt' in wf)+','+('drop/e.txt' in wf))")
    "false,true,1,1,1,0,true,false";
  (* Cluster 47: webkitGetAsEntry directory-drop
     recursion (cluster 45/46 disclosed residual).
     Entries win over dt.files, readEntries loops until
     an empty batch, empty dirs are preserved, entry /
     depth caps and traversal errors refuse the whole
     batch before anything is written. *)
  let entry47_js =
    "const mkEntryFile=(full,text)=>({isFile:true,"
    ^ "isDirectory:false,name:full.split('/').pop(),"
    ^ "fullPath:'/'+full,file:(ok)=>ok(mkUp("
    ^ "full.split('/').pop(),text))});"
    ^ "const mkEntryDir=(full,kids)=>({isFile:false,"
    ^ "isDirectory:true,name:full.split('/').pop(),"
    ^ "fullPath:'/'+full,createReader:()=>{"
    ^ "let i=0;return{readEntries:(ok)=>{"
    ^ "const b=kids.slice(i,i+1);i+=1;ok(b)}}}});"
  in
  check_glue "imp47 entry dir recursion empty dirs"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp47a'});"
     ^ "const tree=mkEntryDir('proj',["
     ^ "mkEntryFile('proj/a.txt','alpha'),"
     ^ "mkEntryDir('proj/sub',"
     ^ "[mkEntryFile('proj/sub/b.txt','beta')]),"
     ^ "mkEntryDir('proj/empty',[])]);"
     ^ "const dt={types:['Files'],"
     ^ "files:[mkUp('a.txt','DUPE')],"
     ^ "items:[{kind:'file',"
     ^ "webkitGetAsEntry:()=>tree},"
     ^ "{kind:'string',getAsString:()=>{}}]};"
     ^ "const r=await api.fsImportFiles(dt,{into:'in'});"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(r.imported.join('|')+','"
     ^ "+r.directories.join('|')+','"
     ^ "+new TextDecoder().decode(wf['in/proj/a.txt'])"
     ^ "+','+new TextDecoder().decode("
     ^ "wf['in/proj/sub/b.txt'])+','"
     ^ "+await (async()=>{try{await api"
     ^ ".fsExportFile('in/proj/empty');return false}"
     ^ "catch(e){return e.message"
     ^ ".includes('is a directory')}})()+','"
     ^ "+('in/a.txt' in wf))")
    "in/proj/a.txt|in/proj/sub/b.txt,in/proj|in/proj/empty|in/proj/sub,alpha,beta,true,false";
  check_glue "imp47 entry caps errors refuse batch"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp47b'});"
     ^ "const errs=[];"
     ^ "const attempt=async(f,o)=>{try{await api"
     ^ ".fsImportFiles(f,o);errs.push('no')}"
     ^ "catch(e){errs.push(e.message)}};"
     ^ "const tree=mkEntryDir('proj',["
     ^ "mkEntryFile('proj/a.txt','alpha'),"
     ^ "mkEntryFile('proj/b.txt','beta')]);"
     ^ "await attempt([tree],{maxEntries:2});"
     ^ "await attempt([tree],{maxDepth:1});"
     ^ "const bad={isFile:true,isDirectory:false,"
     ^ "name:'x.txt',fullPath:'/x.txt',"
     ^ "file:(ok,err)=>err(new Error('gone'))};"
     ^ "await attempt([mkEntryFile('ok.txt','ok'),bad],{});"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(errs.map(e=>e.includes('maxEntries')"
     ^ "||e.includes('maxDepth')"
     ^ "||e.includes('entry file() failed')).join('|')"
     ^ "+','+Object.keys(wf).length)")
    "true|true|true,0";
  check_glue "imp47 drop entry tree once"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp47c'});"
     ^ "const tgt=new EventTarget();"
     ^ "let imported=null;"
     ^ "const drop=await api.fsInstallDropImport(tgt,"
     ^ "{into:'dropped',onImport:r=>{imported=r}});"
     ^ "const tree=mkEntryDir('folder',["
     ^ "mkEntryFile('folder/d.txt','dropdata')]);"
     ^ "const ev=new Event('drop');"
     ^ "ev.dataTransfer={types:['Files'],"
     ^ "files:[mkUp('d.txt','DUPE')],"
     ^ "items:[{kind:'file',"
     ^ "webkitGetAsEntry:()=>tree}]};"
     ^ "tgt.dispatchEvent(ev);"
     ^ "await new Promise(r=>setTimeout(r,40));"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(drop.stats().drops+','"
     ^ "+drop.stats().imported+','"
     ^ "+drop.stats().errors+','"
     ^ "+imported.imported.join('|')+','"
     ^ "+new TextDecoder().decode("
     ^ "wf['dropped/folder/d.txt']))")
    "1,1,0,dropped/folder/d.txt,dropdata";
  (* Cluster 48 (lion 99225): mixed items -- an item
     whose webkitGetAsEntry() is null but getAsFile()
     yields a File must not vanish when a sibling item
     carries an entry; a file item yielding neither
     refuses loudly; same-name root directories merge
     disjoint files, duplicate targets still refuse. *)
  check_glue "imp48 mixed items fallback file"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp48a'});"
     ^ "const tree=mkEntryDir('proj',"
     ^ "[mkEntryFile('proj/a.txt','alpha')]);"
     ^ "const dt={types:['Files'],files:[],items:["
     ^ "{kind:'file',webkitGetAsEntry:()=>tree},"
     ^ "{kind:'file',webkitGetAsEntry:()=>null,"
     ^ "getAsFile:()=>mkUp('loose.txt','loose')},"
     ^ "{kind:'file',webkitGetAsEntry:()=>{"
     ^ "throw new Error('no entry')},"
     ^ "getAsFile:()=>mkUp('thrown.txt','thrown')},"
     ^ "{kind:'string',getAsString:()=>{}}]};"
     ^ "const r=await api.fsImportFiles(dt,{into:'in'});"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(r.imported.join('|')+','"
     ^ "+r.fallbackFiles.join('|')+','"
     ^ "+new TextDecoder().decode(wf['in/loose.txt'])"
     ^ "+','+new TextDecoder().decode("
     ^ "wf['in/thrown.txt']))")
    "in/proj/a.txt|in/loose.txt|in/thrown.txt,loose.txt|thrown.txt,loose,thrown";
  check_glue "imp48 unreadable item refuses batch"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp48b'});"
     ^ "const tree=mkEntryDir('proj',"
     ^ "[mkEntryFile('proj/a.txt','alpha')]);"
     ^ "let err='';try{await api.fsImportFiles("
     ^ "{types:['Files'],files:[],items:["
     ^ "{kind:'file',webkitGetAsEntry:()=>tree},"
     ^ "{kind:'file',webkitGetAsEntry:()=>null,"
     ^ "getAsFile:()=>null}]},{into:'in'})}"
     ^ "catch(e){err=e.message}"
     ^ "console.log(err.includes('neither entry nor File')"
     ^ "+','+Object.keys(api.webFsFiles()).length)")
    "true,0";
  check_glue "imp48 same-name roots merge dup refuses"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp48c'});"
     ^ "const t1=mkEntryDir('proj',"
     ^ "[mkEntryFile('proj/a.txt','alpha')]);"
     ^ "const t2=mkEntryDir('proj',"
     ^ "[mkEntryFile('proj/b.txt','beta'),"
     ^ "mkEntryDir('proj/empty',[])]);"
     ^ "const r=await api.fsImportFiles([t1,t2],"
     ^ "{into:'in'});"
     ^ "let err='';try{await api.fsImportFiles(["
     ^ "mkEntryDir('dup',[mkEntryFile('dup/x.txt','1')]),"
     ^ "mkEntryDir('dup',[mkEntryFile('dup/x.txt','2')])],"
     ^ "{into:'in2'})}catch(e){err=e.message}"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(r.imported.join('|')+','"
     ^ "+r.mergedDirectories.join('|')+','"
     ^ "+r.directories.join('|')+','"
     ^ "+err.includes('duplicate target')+','"
     ^ "+('in2/dup/x.txt' in wf))")
    "in/proj/a.txt|in/proj/b.txt,in/proj,in/proj|in/proj/empty,true,false";
  (* Cluster 49 (lion 99311 B/C/D): folded directory
     spellings canonicalize (existing wins, else
     first-seen) so proj/Proj truly merge; batch-internal
     file-vs-directory and parent-is-batch-file refuse
     whole-batch; empty/non-file items fall back to
     dt.files; depth cap covers fallback paths. *)
  check_glue "imp49 folded dirs canonical merge"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp49a'});"
     ^ "const r=await api.fsImportFiles(["
     ^ "mkEntryDir('proj',[mkEntryFile('proj/a.txt','alpha')]),"
     ^ "mkEntryDir('Proj',[mkEntryFile('Proj/b.txt','beta'),"
     ^ "mkEntryDir('Proj/empty',[])])],{into:'in'});"
     ^ "await api.fsImportFiles([mkEntryDir('Data',"
     ^ "[mkEntryFile('Data/x.txt','x')])],{into:'in'});"
     ^ "const r2=await api.fsImportFiles([mkEntryDir('data',"
     ^ "[mkEntryFile('data/y.txt','y')])],{into:'in'});"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(r.imported.join('|')+','"
     ^ "+r.directories.join('|')+','"
     ^ "+r.mergedDirectories.join('|')+','"
     ^ "+r2.imported.join('|')+','"
     ^ "+('in/Proj/b.txt' in wf)+','"
     ^ "+('in/data/y.txt' in wf))")
    "in/proj/a.txt|in/proj/b.txt,in/proj|in/proj/empty,in/proj,in/Data/y.txt,false,false";
  check_glue "imp49 batch file-vs-dir refuses empty items"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'imp49b'});"
     ^ "const errs=[];"
     ^ "const attempt=async(f,o)=>{try{await api"
     ^ ".fsImportFiles(f,o);errs.push('no')}"
     ^ "catch(e){errs.push(e.message)}};"
     ^ "await attempt([mkEntryFile('proj','f'),"
     ^ "mkEntryDir('proj',[mkEntryFile('proj/x.txt','x')])],"
     ^ "{into:'a'});"
     ^ "await attempt([mkUp('a','1'),"
     ^ "mkUp('b.txt','2','a/b.txt')],{into:'b'});"
     ^ "await attempt([mkUp('c.txt','3','x/y/c.txt')],"
     ^ "{into:'c',maxDepth:2});"
     ^ "await attempt({types:['Files'],files:[],items:["
     ^ "{kind:'file',webkitGetAsEntry:()=>null,"
     ^ "getAsFile:()=>mkUp('deep.txt','d','x/y/deep.txt')}]},"
     ^ "{into:'d',maxDepth:2});"
     ^ "const r1=await api.fsImportFiles({types:['Files'],"
     ^ "items:[],files:[mkUp('loose.txt','loose')]},"
     ^ "{into:'e'});"
     ^ "const r2=await api.fsImportFiles({types:['Files'],"
     ^ "items:[{kind:'string',getAsString:()=>{}}],"
     ^ "files:[mkUp('loose2.txt','loose2')]},"
     ^ "{into:'e'});"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(errs.map(e=>e.includes('directory in this batch')"
     ^ "||e.includes('file in this batch')"
     ^ "||e.includes('maxDepth')).join('|')+','"
     ^ "+r1.imported.join('|')+','+r2.imported.join('|')+','"
     ^ "+Object.keys(wf).filter(k=>k.startsWith('a/')"
     ^ "||k.startsWith('b/')||k.startsWith('c/')"
     ^ "||k.startsWith('d/')).length)")
    "true|true|true|true,e/loose.txt,e/loose2.txt,0";
  (* Cluster 49: ZIP whole-directory export/import.
     Stored write with CRC + UTF-8 names; stored/deflate
     read, size+CRC verified before import, zip-slip /
     symlink / corrupt refuse whole-archive; import
     reuses fsImportFiles preflight. *)
  let zip49_js = {|
const crc49=(bytes)=>{let c=0xffffffff;
 for(let i=0;i<bytes.length;i++){c^=bytes[i];
  for(let k=0;k<8;k++)c=c&1?0xedb88320^(c>>>1):c>>>1;}
 return (c^0xffffffff)>>>0;};
const mkZip49=async(list)=>{
 const enc=new TextEncoder();const chunks=[];
 const central=[];let offset=0;
 for(const e of list){
  const name=enc.encode(e.name);
  const raw=typeof e.data==='string'
    ?enc.encode(e.data):(e.data||new Uint8Array(0));
  let comp=raw;const method=e.method||0;
  if(method===8){const st=new Blob([raw]).stream()
    .pipeThrough(new CompressionStream('deflate-raw'));
   comp=new Uint8Array(await new Response(st)
    .arrayBuffer());}
  const crc=e.crc!==undefined?e.crc:crc49(raw);
  const local=new DataView(new ArrayBuffer(30));
  local.setUint32(0,0x04034b50,true);
  local.setUint16(4,20,true);
  local.setUint16(6,0x0800,true);
  local.setUint16(8,method,true);
  local.setUint32(14,crc,true);
  local.setUint32(18,comp.length,true);
  local.setUint32(22,raw.length,true);
  local.setUint16(26,name.length,true);
  chunks.push(new Uint8Array(local.buffer),name,comp);
  const cen=new DataView(new ArrayBuffer(46));
  cen.setUint32(0,0x02014b50,true);
  cen.setUint16(4,0x0314,true);
  cen.setUint16(6,20,true);
  cen.setUint16(8,0x0800,true);
  cen.setUint16(10,method,true);
  cen.setUint32(16,crc,true);
  cen.setUint32(20,comp.length,true);
  cen.setUint32(24,raw.length,true);
  cen.setUint16(28,name.length,true);
  cen.setUint32(38,(((e.mode!==undefined?e.mode:0o100644))<<16),true);
  cen.setUint32(42,offset,true);
  central.push(new Uint8Array(cen.buffer),name);
  offset+=30+name.length+comp.length;}
 let cs=0;for(const c of central)cs+=c.length;
 const end=new DataView(new ArrayBuffer(22));
 end.setUint32(0,0x06054b50,true);
 end.setUint16(8,list.length,true);
 end.setUint16(10,list.length,true);
 end.setUint32(12,cs,true);
 end.setUint32(16,offset,true);
 const out=new Uint8Array(offset+cs+22);let at=0;
 for(const c of chunks.concat(central)){
  out.set(c,at);at+=c.length;}
 out.set(new Uint8Array(end.buffer),at);
 return out;};
|} in
  check_glue "zip49 export import roundtrip download"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js ^ zip49_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'zip49a'});"
     ^ "await api.fsImportFiles([mkEntryDir('proj',["
     ^ "mkEntryFile('proj/a.txt','alpha'),"
     ^ "mkEntryDir('proj/sub',"
     ^ "[mkEntryFile('proj/sub/b.txt','beta')]),"
     ^ "mkEntryDir('proj/empty',[])])],{into:'in'});"
     ^ "const z=await api.fsExportZip('in/proj');"
     ^ "const z2=await api.fsExportZip('in/proj',"
     ^ "{includeRoot:false});"
     ^ "const r=await api.fsImportZip(z.bytes,"
     ^ "{into:'restored'});"
     ^ "let dlName='';let clicked='';"
     ^ "const dl=await api.fsDownloadZip('in/proj',{"
     ^ "document:{createElement:()=>({click(){"
     ^ "clicked=this.download},remove(){}}),"
     ^ "body:{appendChild(){}}},"
     ^ "URL:{createObjectURL:()=>'blob:x',"
     ^ "revokeObjectURL(){}},"
     ^ "setTimeout:(cb)=>({})});"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(z.name+','+z.type+','"
     ^ "+z.files.join('|')+','"
     ^ "+z.directories.join('|')+','+z.totalBytes+','"
     ^ "+z2.files.join('|')+','"
     ^ "+r.imported.join('|')+','+r.zipEntries+','"
     ^ "+new TextDecoder().decode("
     ^ "wf['restored/proj/sub/b.txt'])+','"
     ^ "+dl.name+','+clicked+','+dl.files)")
    "proj.zip,application/zip,proj/a.txt|proj/sub/b.txt,proj|proj/empty|proj/sub,9,a.txt|sub/b.txt,restored/proj/a.txt|restored/proj/sub/b.txt,5,beta,proj.zip,proj.zip,2";
  check_glue "zip49 deflate slip symlink corrupt refuse"
    xt44_src
    (shim_js ^ imp45_js ^ zip49_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'zip49b'});"
     ^ "const def=await mkZip49([{name:'d.txt',"
     ^ "data:'hello deflate hello deflate',method:8},"
     ^ "{name:'s.txt',data:'stored'}]);"
     ^ "const r=await api.fsImportZip(def,{into:'z'});"
     ^ "const errs=[];"
     ^ "const attempt=async(z,o)=>{try{await api"
     ^ ".fsImportZip(z,o);errs.push('no')}"
     ^ "catch(e){errs.push(e.message)}};"
     ^ "await attempt(await mkZip49([{name:'../evil.txt',"
     ^ "data:'x'}]),{into:'z2'});"
     ^ "await attempt(await mkZip49([{name:'/abs.txt',"
     ^ "data:'x'}]),{into:'z2'});"
     ^ "await attempt(await mkZip49([{name:'link',"
     ^ "data:'../../etc/passwd',mode:0o120777}]),{into:'z2'});"
     ^ "await attempt(await mkZip49([{name:'bad.txt',"
     ^ "data:'data',crc:12345}]),{into:'z2'});"
     ^ "await attempt(new Uint8Array([1,2,3]),{});"
     ^ "await attempt(def,{into:'z3',maxTotalBytes:4});"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(r.imported.join('|')+','"
     ^ "+new TextDecoder().decode(wf['z/d.txt'])+','"
     ^ "+errs.map(e=>e.includes('zip-slip')"
     ^ "||e.includes('symlink')||e.includes('CRC-32')"
     ^ "||e.includes('too small')"
     ^ "||e.includes('maxTotalBytes')).join('|')+','"
     ^ "+Object.keys(wf).filter(k=>k.startsWith('z2/')"
     ^ "||k.startsWith('z3/')).length)")
    "z/d.txt|z/s.txt,hello deflate hello deflate,true|true|true|true|true|true,0";
  (* Cluster 51: streaming inflate count-as-you-read
     (komodo 99372 declared-small / actual-huge peak),
     ZIP export {compress:true}, import cap validation. *)
  let zip51_js = {|
const mkZip51=async(list)=>{
 const enc=new TextEncoder();const chunks=[];
 const central=[];let offset=0;
 for(const e of list){
  const name=enc.encode(e.name);
  const raw=typeof e.data==='string'
    ?enc.encode(e.data):(e.data||new Uint8Array(0));
  let comp=raw;const method=e.method||0;
  if(method===8){const st=new Blob([raw]).stream()
    .pipeThrough(new CompressionStream('deflate-raw'));
   comp=new Uint8Array(await new Response(st)
    .arrayBuffer());}
  const declared=e.declared!==undefined
    ?e.declared:raw.length;
  const crc=e.crc!==undefined?e.crc:crc49(raw);
  const local=new DataView(new ArrayBuffer(30));
  local.setUint32(0,0x04034b50,true);
  local.setUint16(4,20,true);
  local.setUint16(6,0x0800,true);
  local.setUint16(8,method,true);
  local.setUint32(14,crc,true);
  local.setUint32(18,comp.length,true);
  local.setUint32(22,declared,true);
  local.setUint16(26,name.length,true);
  chunks.push(new Uint8Array(local.buffer),name,comp);
  const cen=new DataView(new ArrayBuffer(46));
  cen.setUint32(0,0x02014b50,true);
  cen.setUint16(4,0x0314,true);
  cen.setUint16(6,20,true);
  cen.setUint16(8,0x0800,true);
  cen.setUint16(10,method,true);
  cen.setUint32(16,crc,true);
  cen.setUint32(20,comp.length,true);
  cen.setUint32(24,declared,true);
  cen.setUint16(28,name.length,true);
  cen.setUint32(38,((e.mode||0o100644)<<16),true);
  cen.setUint32(42,offset,true);
  central.push(new Uint8Array(cen.buffer),name);
  offset+=30+name.length+comp.length;}
 let cs=0;for(const c of central)cs+=c.length;
 const end=new DataView(new ArrayBuffer(22));
 end.setUint32(0,0x06054b50,true);
 end.setUint16(8,list.length,true);
 end.setUint16(10,list.length,true);
 end.setUint32(12,cs,true);
 end.setUint32(16,offset,true);
 const out=new Uint8Array(offset+cs+22);let at=0;
 for(const c of chunks.concat(central)){
  out.set(c,at);at+=c.length;}
 out.set(new Uint8Array(end.buffer),at);
 return out;};
|} in
  check_glue "zip51 streaming abort declared-small huge"
    xt44_src
    (shim_js ^ imp45_js ^ zip49_js ^ zip51_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'zip51a'});"
     ^ "const huge=new Uint8Array(4194304);"
     ^ "const lie=await mkZip51([{name:'bomb.bin',"
     ^ "data:huge,method:8,declared:10}]);"
     ^ "let err='';try{await api.fsImportZip(lie,"
     ^ "{into:'z'})}catch(e){err=e.message}"
     ^ "const m=err.match(/streaming abort at (\\d+)"
     ^ " bytes seen/);"
     ^ "const seen=m?Number(m[1]):-1;"
     ^ "const storedLie=await mkZip51([{name:'s.bin',"
     ^ "data:'0123456789abcdef',declared:4}]);"
     ^ "let err2='';try{await api.fsImportZip(storedLie,"
     ^ "{into:'z'})}catch(e){err2=e.message}"
     ^ "const okZip=await mkZip51([{name:'ok.txt',"
     ^ "data:'streaming crc ok streaming crc ok',"
     ^ "method:8}]);"
     ^ "const r=await api.fsImportZip(okZip,{into:'z'});"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(err.includes('past declared 10')"
     ^ "+','+(seen>10&&seen<1048576)+','"
     ^ "+err2.includes('past declared 4')+','"
     ^ "+r.imported.join('|')+','"
     ^ "+new TextDecoder().decode(wf['z/ok.txt'])+','"
     ^ "+Object.keys(wf).filter(k=>k.includes('bomb')"
     ^ "||k.includes('s.bin')).length)")
    "true,true,true,z/ok.txt,streaming crc ok streaming crc ok,0";
  check_glue "zip51 export compress roundtrip download"
    xt44_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'zip51b'});"
     ^ "const big='abcdefgh'.repeat(16384);"
     ^ "await api.fsImportFiles([mkEntryDir('proj',["
     ^ "mkEntryFile('proj/big.txt',big),"
     ^ "mkEntryFile('proj/tiny.txt','x')])],{into:'in'});"
     ^ "const stored=await api.fsExportZip('in/proj');"
     ^ "const z=await api.fsExportZip('in/proj',"
     ^ "{compress:true});"
     ^ "const r=await api.fsImportZip(z.bytes,"
     ^ "{into:'restored'});"
     ^ "let clicked='';"
     ^ "const dl=await api.fsDownloadZip('in/proj',{"
     ^ "compress:true,"
     ^ "document:{createElement:()=>({click(){"
     ^ "clicked=this.download},remove(){}}),"
     ^ "body:{appendChild(){}}},"
     ^ "URL:{createObjectURL:()=>'blob:x',"
     ^ "revokeObjectURL(){}},"
     ^ "setTimeout:(cb)=>({})});"
     ^ "const wf=api.webFsFiles();"
     ^ "const back=new TextDecoder().decode("
     ^ "wf['restored/proj/big.txt']);"
     ^ "console.log(stored.compressedFiles+','"
     ^ "+z.compressedFiles+','+(z.size*4<stored.size)"
     ^ "+','+r.imported.join('|')+','+(back===big)"
     ^ "+','+dl.name+','+clicked+','"
     ^ "+dl.compressedFiles)")
    "0,1,true,restored/proj/big.txt|restored/proj/tiny.txt,true,proj.zip,proj.zip,1";
  check_glue "zip51 import caps validated crc stream"
    xt44_src
    (shim_js ^ imp45_js ^ zip49_js ^ zip51_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'zip51c'});"
     ^ "const good=await mkZip51([{name:'a.txt',"
     ^ "data:'hello',method:8}]);"
     ^ "const errs=[];"
     ^ "const attempt=async(z,o)=>{try{await api"
     ^ ".fsImportZip(z,o);errs.push('no')}"
     ^ "catch(e){errs.push(e.message)}};"
     ^ "await attempt(good,{maxFileBytes:NaN});"
     ^ "await attempt(good,{maxTotalBytes:-1});"
     ^ "await attempt(good,{maxFiles:1.5});"
     ^ "await attempt(await mkZip51([{name:'b.txt',"
     ^ "data:'hello deflate hello',method:8,crc:999}]),"
     ^ "{into:'z'});"
     ^ "const trunc=good.slice();"
     ^ "trunc[40]^=0xff;"
     ^ "await attempt(trunc,{into:'z'});"
     ^ "const wf=api.webFsFiles();"
     ^ "console.log(errs.map(e=>e.includes("
     ^ "'non-negative integer')||e.includes('CRC-32')"
     ^ "||e.includes('nothing imported')).join('|')"
     ^ "+','+Object.keys(wf).length)")
    "true|true|true|true|true,0";
  (* Cluster 52: mtime preservation -- import keeps
     File.lastModified (simulated format stays readable
     for pre-52 values), export/zip carry it back,
     resume converges metadata, invalid stamps ignored. *)
  check_glue "mt52 import preserve export old-format"
    xt44_src
    (shim_js ^ imp45_js
     ^ "shim.setItem('sa-fs:mt52a|old.txt',"
     ^ "'f:'+btoa('old'));"
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'mt52a'});"
     ^ "const T=1700000000000;"
     ^ "const r=await api.fsImportFiles([Object.assign("
     ^ "mkUp('a.txt','alpha'),{lastModified:T})],"
     ^ "{into:'in'});"
     ^ "const exp=api.fsExportFile('in/a.txt');"
     ^ "const old=api.fsExportFile('old.txt');"
     ^ "await api.fsImportFiles([Object.assign("
     ^ "mkUp('b.txt','beta'),{lastModified:T})],"
     ^ "{into:'in',preserveMtime:false});"
     ^ "const expB=api.fsExportFile('in/b.txt');"
     ^ "console.log((r.mtimes['in/a.txt']===T)+','"
     ^ "+exp.lastModified+','"
     ^ "+(exp.file&&exp.file.lastModified)+','"
     ^ "+old.lastModified+','"
     ^ "+new TextDecoder().decode(old.bytes)+','"
     ^ "+(expB.lastModified>T))")
    "true,1700000000000,1700000000000,null,old,true";
  check_glue "mt52 zip mtime roundtrip date override"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'mt52b'});"
     ^ "const T=new Date(2020,0,2,3,4,6).getTime();"
     ^ "await api.fsImportFiles([Object.assign("
     ^ "mkUp('a.txt','alpha'),{lastModified:T})],"
     ^ "{into:'proj'});"
     ^ "const z=await api.fsExportZip('proj');"
     ^ "const r=await api.fsImportZip(z.bytes,"
     ^ "{into:'restored'});"
     ^ "const back=api.fsExportFile("
     ^ "'restored/proj/a.txt');"
     ^ "const D=new Date(2021,5,7,8,9,10);"
     ^ "const z2=await api.fsExportZip('proj',"
     ^ "{date:D});"
     ^ "await api.fsImportZip(z2.bytes,{into:'r2'});"
     ^ "const back2=api.fsExportFile('r2/proj/a.txt');"
     ^ "console.log((r.mtimes['restored/proj/a.txt']"
     ^ "===T)+','+(back.lastModified===T)+','"
     ^ "+(back2.lastModified===D.getTime()))")
    "true,true,true";
  check_glue "mt52 resume converge invalid stamp"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'mt52c'});"
     ^ "const T1=1600000000000,T2=1700000000000;"
     ^ "await api.fsImportFiles([Object.assign("
     ^ "mkUp('a.txt','alpha'),{lastModified:T1})],"
     ^ "{into:'in'});"
     ^ "const r=await api.fsImportFiles([Object.assign("
     ^ "mkUp('a.txt','alpha'),{lastModified:T2})],"
     ^ "{into:'in',resume:true});"
     ^ "const exp=api.fsExportFile('in/a.txt');"
     ^ "const r2=await api.fsImportFiles([Object.assign("
     ^ "mkUp('bad.txt','x'),{lastModified:NaN}),"
     ^ "Object.assign(mkUp('neg.txt','y'),"
     ^ "{lastModified:-5})],{into:'in'});"
     ^ "const bad=api.fsExportFile('in/bad.txt');"
     ^ "console.log(r.skipped.join('|')+','"
     ^ "+r.mtimeUpdated.join('|')+','"
     ^ "+exp.lastModified+','"
     ^ "+Object.keys(r2.mtimes).length+','"
     ^ "+(bad.lastModified>T2))")
    "in/a.txt,in/a.txt,1700000000000,0,true";
  (* Cluster 53: unix mode preservation -- import keeps
     File.mode (zip external attrs), simulated f2:/d2:
     values stay readable alongside pre-53 shapes,
     fsStat/fsChmod faces, resume converges mode. *)
  check_glue "md53 import mode stat chmod old-format"
    xt44_src
    (shim_js ^ imp45_js
     ^ "shim.setItem('sa-fs:md53a|old.txt',"
     ^ "'f:'+btoa('old'));"
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'md53a',"
     ^ "webFsFiles:{'seed.sh':{text:'#!/bin/sh',"
     ^ "mode:0o755}}});"
     ^ "const r=await api.fsImportFiles([Object.assign("
     ^ "mkUp('run.sh','echo hi'),{mode:0o751})],"
     ^ "{into:'in'});"
     ^ "const st=api.fsStat('in/run.sh');"
     ^ "const exp=api.fsExportFile('in/run.sh');"
     ^ "const ch=api.fsChmod('in/run.sh',0o600);"
     ^ "await api.fsImportFiles([Object.assign("
     ^ "mkUp('b.sh','x'),{mode:0o777})],"
     ^ "{into:'in',preserveMode:false});"
     ^ "await api.fsImportFiles([Object.assign("
     ^ "mkUp('bad.sh','y'),{mode:99999})],{into:'in'});"
     ^ "let chmodErr='';try{api.fsChmod('in/run.sh',-1)}"
     ^ "catch(e){chmodErr=e.message}"
     ^ "console.log((r.modes['in/run.sh']===0o751)+','"
     ^ "+st.mode.toString(8)+','+st.executable+','"
     ^ "+exp.mode.toString(8)+','"
     ^ "+ch.appliedTo+','+ch.flushApplies+','"
     ^ "+api.fsStat('in/run.sh').mode.toString(8)+','"
     ^ "+api.fsStat('in/b.sh').mode+','"
     ^ "+api.fsStat('in/bad.sh').mode+','"
     ^ "+api.fsStat('old.txt').mode+','"
     ^ "+api.fsStat('seed.sh').mode.toString(8)+','"
     ^ "+api.fsStat('nope.txt')+','"
     ^ "+chmodErr.includes('0..0o7777'))")
    "true,751,true,751,simulated,true,600,null,null,null,755,null,true";
  check_glue "md53 zip mode roundtrip dir dos-null"
    xt44_src
    (shim_js ^ imp45_js ^ zip49_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'md53b'});"
     ^ "const z=await mkZip49(["
     ^ "{name:'proj/',data:'',mode:0o40750},"
     ^ "{name:'proj/run.sh',data:'echo',mode:0o100755},"
     ^ "{name:'proj/doc.txt',data:'doc',mode:0o100640}]);"
     ^ "const r=await api.fsImportZip(z,{into:'in'});"
     ^ "const z2=await api.fsExportZip('in');"
     ^ "await api.fsImportZip(z2.bytes,{into:'restored'});"
     ^ "const dos=await mkZip49([{name:'dos.txt',"
     ^ "data:'d',mode:0}]);"
     ^ "await api.fsImportZip(dos,{into:'dos'});"
     ^ "console.log(api.fsStat('in/proj').mode.toString(8)"
     ^ "+','+api.fsStat('in/proj/run.sh')"
     ^ ".mode.toString(8)+','"
     ^ "+(r.modes['in/proj/run.sh']===0o755)+','"
     ^ "+api.fsStat('restored/in/proj').mode.toString(8)"
     ^ "+','+api.fsStat('restored/in/proj/run.sh')"
     ^ ".mode.toString(8)+','"
     ^ "+api.fsStat('restored/in/proj/doc.txt')"
     ^ ".mode.toString(8)+','"
     ^ "+api.fsStat('dos/dos.txt').mode)")
    "750,755,true,750,755,640,null";
  check_glue "md53 resume converge mode invalid"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'md53c'});"
     ^ "await api.fsImportFiles([Object.assign("
     ^ "mkUp('a.sh','echo'),{mode:0o644})],{into:'in'});"
     ^ "const r=await api.fsImportFiles([Object.assign("
     ^ "mkUp('a.sh','echo'),{mode:0o755})],"
     ^ "{into:'in',resume:true});"
     ^ "const r2=await api.fsImportFiles([Object.assign("
     ^ "mkUp('a.sh','echo'),{mode:0o755})],"
     ^ "{into:'in',resume:true});"
     ^ "console.log(r.skipped.join('|')+','"
     ^ "+r.modeUpdated.join('|')+','"
     ^ "+api.fsStat('in/a.sh').mode.toString(8)+','"
     ^ "+r2.modeUpdated.length)")
    "in/a.sh,in/a.sh,755,0";
  (* Cluster 54: fsWatch -- in-page create/modify/
     chmod/delete events from import + program write,
     path/recursive filtering, throwing-callback
     isolation, unsubscribe, cross-tab storage events. *)
  check_glue "wt54 watch import chmod program-write delete"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'wt54a'});"
     ^ "const ev=[];"
     ^ "const h=api.fsWatch(e=>ev.push(e.type+':'+e.path"
     ^ "+':'+e.source+':'+e.size));"
     ^ "await api.fsImportFiles([mkUp('a.txt','alpha'),"
     ^ "mkUp('b.txt','beta','sub/b.txt')],{into:'in'});"
     ^ "api.fsChmod('in/a.txt',0o600);"
     ^ "api.instance.exports.write_keep_long();"
     ^ "api.instance.exports.write_keep_long();"
     ^ "await api.fsImportFiles([mkUp('a.txt','ALPHA!')],"
     ^ "{into:'in',overwrite:true});"
     ^ "console.log(ev.join('|'))")
    ("create:in:local:0|create:in/a.txt:local:5"
     ^ "|create:in/sub:local:0|create:in/sub/b.txt:local:4"
     ^ "|chmod:in/a.txt:local:5"
     ^ "|create:keep.txt:local:9|modify:keep.txt:local:9"
     ^ "|modify:in/a.txt:local:6");
  check_glue "wt54 watch filter errors unsubscribe escape"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'wt54b'});"
     ^ "const ev=[];"
     ^ "const bad=api.fsWatch(()=>{throw new Error('x')});"
     ^ "const sub=api.fsWatch(e=>ev.push(e.type+':'+e.path),"
     ^ "{path:'in/sub',storageEvents:false});"
     ^ "const exact=api.fsWatch(e=>ev.push('E:'+e.path),"
     ^ "{path:'in',recursive:false,storageEvents:false});"
     ^ "await api.fsImportFiles([mkUp('a.txt','a'),"
     ^ "mkUp('b.txt','b','sub/b.txt')],{into:'in'});"
     ^ "const un1=sub.unsubscribe(),un2=sub.unsubscribe();"
     ^ "await api.fsImportFiles([mkUp('c.txt','c')],"
     ^ "{into:'in/sub'});"
     ^ "let esc='';try{api.fsWatch(()=>{},{path:'../x'})}"
     ^ "catch(e){esc=e.message}"
     ^ "let nocb='';try{api.fsWatch(1)}"
     ^ "catch(e){nocb=e.message}"
     ^ "console.log(ev.join('|')+','+bad.errors+','"
     ^ "+un1+','+un2+','+esc.includes('escapes')+','"
     ^ "+nocb.includes('callback'))")
    ("E:in|create:in/sub|create:in/sub/b.txt,5,true,false,true,true");
  check_glue "wt54 watch storage cross-tab quota-silent"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const ls=new Set();"
     ^ "const target={addEventListener:(t,f)=>ls.add(f),"
     ^ "removeEventListener:(t,f)=>ls.delete(f)};"
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'wt54c',"
     ^ "fsQuotaBytes:200});"
     ^ "const ev=[];"
     ^ "const h=api.fsWatch(e=>ev.push(e.type+':'+e.path"
     ^ "+':'+e.source),{eventTarget:target});"
     ^ "const fire=(key,oldValue,newValue)=>"
     ^ "ls.forEach(f=>f({key,oldValue,newValue}));"
     ^ "fire('sa-fs:wt54c|other.txt',null,'f:'+btoa('hi'));"
     ^ "fire('sa-fs:wt54c|other.txt','f:'+btoa('hi'),"
     ^ "'f:'+btoa('hello'));"
     ^ "fire('sa-fs:wt54c|other.txt','f:'+btoa('hello'),null);"
     ^ "fire('sa-fs:other|nope.txt',null,'f:'+btoa('x'));"
     ^ "let quota='';try{await api.fsImportFiles("
     ^ "[mkUp('big.txt','x'.repeat(500))],{into:'in'})}"
     ^ "catch(e){quota=e.message}"
     ^ "h.unsubscribe();"
     ^ "fire('sa-fs:wt54c|late.txt',null,'f:'+btoa('y'));"
     ^ "console.log(ev.join('|')+','+ls.size+','"
     ^ "+quota.includes('quota'))")
    ("create:other.txt:storage|modify:other.txt:storage"
     ^ "|delete:other.txt:storage|create:in:local,0,true");
  (* Cluster 55: lion 99556 watch three points
     (rename single event, folded/nonexistent path
     filter, opt-in coalesce + per-subscription
     errors) and symlink simulated layer + zip
     roundtrip. *)
  let wt55_src = {|
@const A = utf8:"Proj/a.txt"
@const B = utf8:"Proj/b.txt"
@const T = utf8:"tmp.txt"
@extern sa_fs_rename(&from: ptr, from_len: u64, &to: ptr, to_len: u64) -> i32
@extern sa_fs_remove_file(&path: ptr, path_len: u64) -> i32
@rename_it() -> i32:
L_ENTRY:
    st = call @sa_fs_rename(&A, 10, &B, 10)
    return st
@remove_tmp() -> i32:
L_ENTRY:
    st = call @sa_fs_remove_file(&T, 7)
    return st
|} in
  check_glue "wt55 watch rename fold nonexist coalesce"
    wt55_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'wt55a'});"
     ^ "const ev=[];let both='';"
     ^ "const h=api.fsWatch(e=>{ev.push(e.type+':'+e.path"
     ^ "+(e.oldPath?'<'+e.oldPath:''));"
     ^ "if(e.type==='rename')both="
     ^ "(api.fsStat('Proj/a.txt')===null)+','"
     ^ "+(api.fsStat('Proj/b.txt')!==null)},"
     ^ "{path:'PROJ',caseSensitive:false,storageEvents:false});"
     ^ "await api.fsImportFiles([mkUp('a.txt','alpha')],"
     ^ "{into:'Proj'});"
     ^ "const rc=api.instance.exports.rename_it();"
     ^ "const cev=[];"
     ^ "const ch=api.fsWatch(e=>cev.push(e.type+':'+e.path),"
     ^ "{coalesceMs:60000,storageEvents:false});"
     ^ "await api.fsImportFiles([mkUp('tmp.txt','t')],{});"
     ^ "api.instance.exports.remove_tmp();"
     ^ "await api.fsImportFiles([mkUp('c.txt','1')],{});"
     ^ "await api.fsImportFiles([mkUp('c.txt','22')],"
     ^ "{overwrite:true});"
     ^ "api.fsChmod('c.txt',0o600);"
     ^ "const pend=ch.pending,coal=ch.coalesced;"
     ^ "const flushed=ch.flush();"
     ^ "const bad1=api.fsWatch(()=>{throw new Error('x')},"
     ^ "{storageEvents:false});"
     ^ "const bad2=api.fsWatch(()=>{throw new Error('y')},"
     ^ "{storageEvents:false});"
     ^ "api.fsChmod('c.txt',0o644);bad1.unsubscribe();"
     ^ "api.fsChmod('c.txt',0o600);"
     ^ "console.log(ev.join('|')+','+both+','+rc+','"
     ^ "+cev.join('|')+','+pend+','+coal+','+flushed"
     ^ "+','+bad1.errors+','+bad2.errors)")
    ("create:Proj|create:Proj/a.txt"
     ^ "|rename:Proj/b.txt<Proj/a.txt,true,true,0,"
     ^ "create:c.txt,1,3,1,1,2");
  let lk55_src = {|
@const P = utf8:"d/link"
@const DATA = utf8:"DATA2"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@write_link() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&P, 6, &DATA, 5)
    return st
|} in
  check_glue "lk55 symlink follow lstat write-through loop"
    lk55_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'lk55a'});"
     ^ "await api.fsImportFiles([mkUp('real.txt','data')],"
     ^ "{into:'d'});"
     ^ "api.fsSymlink('real.txt','d/link');"
     ^ "api.fsSymlink('d','dlink');"
     ^ "api.fsSymlink('nowhere.txt','dangling');"
     ^ "api.fsSymlink('loop2','loop1');"
     ^ "api.fsSymlink('loop1','loop2');"
     ^ "const exp=api.fsExportFile('d/link');"
     ^ "const viaDir=api.fsExportFile('dlink/real.txt');"
     ^ "const rl=api.fsReadlink('d/link');"
     ^ "const lst=api.fsLstat('d/link').symlink;"
     ^ "const fst=api.fsStat('d/link').symlink;"
     ^ "api.instance.exports.write_link();"
     ^ "const through=new TextDecoder().decode("
     ^ "api.fsExportFile('d/real.txt').bytes);"
     ^ "const stillLink=api.fsLstat('d/link').symlink;"
     ^ "await api.fsImportFiles([mkUp('link','DATA3')],"
     ^ "{into:'d',overwrite:true});"
     ^ "let esc='';try{api.fsSymlink('../x','e')}"
     ^ "catch(e){esc=e.message}"
     ^ "let abs='';try{api.fsSymlink('/etc/passwd','e2')}"
     ^ "catch(e){abs=e.message}"
     ^ "let notlink='';try{api.fsReadlink('d/real.txt')}"
     ^ "catch(e){notlink=e.message}"
     ^ "console.log(rl+','+lst+','+fst+','"
     ^ "+new TextDecoder().decode(exp.bytes)+','"
     ^ "+exp.symlink+','+exp.target+','"
     ^ "+new TextDecoder().decode(viaDir.bytes)+','"
     ^ "+through+','+stillLink+','"
     ^ "+new TextDecoder().decode("
     ^ "api.fsExportFile('d/link').bytes)+','"
     ^ "+api.fsLstat('d/link').symlink+','"
     ^ "+new TextDecoder().decode("
     ^ "api.fsExportFile('d/real.txt').bytes)+','"
     ^ "+(api.fsStat('dangling')===null)+','"
     ^ "+api.fsLstat('dangling').target+','"
     ^ "+(()=>{try{api.fsStat('loop1');return false}"
     ^ "catch(e){return e.code==='ELOOP'}})()+','"
     ^ "+esc.includes('escapes')+','"
     ^ "+abs.includes('relative')+','"
     ^ "+notlink.includes('not a symlink'))")
    ("real.txt,true,false,data,true,real.txt,data,"
     ^ "DATA2,true,DATA3,false,DATA2,true,nowhere.txt,"
     ^ "true,true,true,true");
  check_glue "lk55 zip symlink roundtrip resume"
    xt44_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'lk55b'});"
     ^ "await api.fsImportFiles([mkUp('real.txt','data')],"
     ^ "{into:'proj'});"
     ^ "api.fsSymlink('real.txt','proj/link');"
     ^ "const z=api.fsExportZip('proj');"
     ^ "const r=await api.fsImportZip(z.bytes,"
     ^ "{into:'restored'});"
     ^ "const r2=await api.fsImportZip(z.bytes,"
     ^ "{into:'restored',resume:true});"
     ^ "console.log(z.files.join('|')+','"
     ^ "+r.imported.join('|')+','"
     ^ "+api.fsReadlink('restored/proj/link')+','"
     ^ "+new TextDecoder().decode("
     ^ "api.fsExportFile('restored/proj/link').bytes)"
     ^ "+','+r2.skipped.join('|'))")
    ("proj/link|proj/real.txt,"
     ^ "restored/proj/link|restored/proj/real.txt,"
     ^ "real.txt,data,"
     ^ "restored/proj/link|restored/proj/real.txt");
  (* Cluster 56: lion 99608 three points (watch
     sensitivity by root, coalesce merge table +
     max-delay, ELOOP/absolute/shadowed-link loss)
     + fsRealpath net item. *)
  check_glue "wt56 watch case auto coalesce table maxdelay"
    wt55_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'wt56a',"
     ^ "webFsFiles:{'Proj/a.txt':'1','proj/b.txt':'2'}});"
     ^ "const exact=[],folded=[];"
     ^ "api.fsWatch(e=>exact.push(e.type+':'+e.path),"
     ^ "{path:'Proj',storageEvents:false});"
     ^ "api.fsWatch(e=>folded.push(e.type+':'+e.path),"
     ^ "{path:'PROJ',caseSensitive:false,"
     ^ "storageEvents:false});"
     ^ "api.fsChmod('Proj/a.txt',0o600);"
     ^ "api.fsChmod('proj/b.txt',0o600);"
     ^ "const cev=[];"
     ^ "const ch=api.fsWatch(e=>cev.push(e.type+':'+e.path"
     ^ "+(e.oldPath?'<'+e.oldPath:'')),"
     ^ "{coalesceMs:60000,storageEvents:false});"
     ^ "await api.fsImportFiles([mkUp('m.txt','1')],{});"
     ^ "ch.flush();cev.length=0;"
     ^ "await api.fsImportFiles([mkUp('m.txt','22')],"
     ^ "{overwrite:true});"
     ^ "api.fsRemove('m.txt');"
     ^ "await api.fsImportFiles([mkUp('tmp.txt','t')],{});"
     ^ "api.fsChmod('tmp.txt',0o600);"
     ^ "const pend=ch.pending;ch.flush();"
     ^ "const dev=[];"
     ^ "api.fsWatch(e=>dev.push(e.type+':'+e.path),"
     ^ "{coalesceMs:60000,maxDelayMs:20,"
     ^ "storageEvents:false});"
     ^ "await api.fsImportFiles([mkUp('d.txt','1')],{});"
     ^ "await new Promise(r=>setTimeout(r,60));"
     ^ "console.log(exact.join('|')+','+folded.join('|')"
     ^ "+','+cev.join('|')+','+pend+','+dev.join('|'))")
    ("chmod:Proj/a.txt,"
     ^ "chmod:Proj/a.txt|chmod:proj/b.txt,"
     ^ "delete:m.txt|create:tmp.txt,2,create:d.txt");
  check_glue "lk56 eloop realpath absolute rewrite shadow"
    lk55_src
    (shim_js ^ imp45_js ^ fake_handle_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'lk56a'});"
     ^ "await api.fsImportFiles([mkUp('real.txt','data')],"
     ^ "{into:'d'});"
     ^ "api.fsSymlink('loop2','loop1');"
     ^ "api.fsSymlink('loop1','loop2');"
     ^ "api.fsSymlink('real.txt','d/link');"
     ^ "let code='';try{api.fsStat('loop1')}"
     ^ "catch(e){code=e.code+':'+e.errno}"
     ^ "let abs='';try{api.fsSymlink('/d/real.txt','x')}"
     ^ "catch(e){abs=e.message.includes('root-relative')}"
     ^ "const rw=api.fsSymlink('/d/real.txt','d/abs',"
     ^ "{absoluteTarget:'root-relative'});"
     ^ "const rp=api.fsRealpath('d/link');"
     ^ "let eno='';try{api.fsRealpath('nope')}"
     ^ "catch(e){eno=e.code+':'+e.errno}"
     ^ "const root=mkDir('',[['d',mkDir('d',"
     ^ "[['real.txt',mkFile('real.txt','opfs')]])]]);"
     ^ "const info=await api.fsOpfsLoad({opfsRoot:root});"
     ^ "console.log(code+','+abs+','+rw.target+','"
     ^ "+api.fsReadlink('d/abs')+','+rp+','+eno+','"
     ^ "+info.shadowedSimulatedLinks.map("
     ^ "x=>x.path+'>'+x.target).join('|')+','"
     ^ "+(api.fsLstat('d/link')!==null)+','"
     ^ "+api.fsRemove('d/link').removed.join('|')+','"
     ^ "+(api.fsLstat('d/link')===null))")
    ("ELOOP:40,true,real.txt,real.txt,d/real.txt,"
     ^ "ENOENT:3,d/abs>real.txt|d/link>real.txt|loop1>loop2|loop2>loop1,true,"
     ^ "d/link,true");
  check_glue "own56 chown hardlink inode nlink"
    lk55_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'own56a'});"
     ^ "const f=mkUp('a.txt','alpha');f.uid=1000;f.gid=100;"
     ^ "const r=await api.fsImportFiles([f],{});"
     ^ "const st1=api.fsStat('a.txt');"
     ^ "const lk=api.fsLink('a.txt','b.txt');"
     ^ "await api.fsImportFiles([mkUp('b.txt','beta')],"
     ^ "{overwrite:true});"
     ^ "const viaA=new TextDecoder().decode("
     ^ "api.fsExportFile('a.txt').bytes);"
     ^ "const ch=api.fsChown('b.txt',0,-1);"
     ^ "const stA=api.fsStat('a.txt');"
     ^ "api.fsRemove('a.txt');"
     ^ "const stB=api.fsStat('b.txt');"
     ^ "let dirErr='';try{api.fsLink('d','x')}"
     ^ "catch(e){dirErr=e.message}"
     ^ "console.log(r.owners['a.txt'].uid+','+st1.uid+','"
     ^ "+st1.gid+','+lk.nlink+','+viaA+','+ch.uid+','"
     ^ "+ch.gid+','+stA.uid+','+stA.nlink+','+stB.nlink"
     ^ "+','+stB.uid+','"
     ^ "+new TextDecoder().decode("
     ^ "api.fsExportFile('b.txt').bytes)+','"
     ^ "+dirErr.includes('no such'))")
    ("1000,1000,100,2,beta,0,100,0,2,1,0,beta,true");
  (* Cluster 57: lion 99765 two confirmations -- errno
     numbering source (interp compressed table, ELOOP raw
     mixed in) + coalesce delete+create / create+delete
     cells explicit; net item api.fsErrno/fsErrnoName and
     fsExportFile ENOENT/EISDIR-shaped throws. *)
  check_glue "wt57 coalesce delete-create create-delete"
    wt55_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'wt57a',"
     ^ "webFsFiles:{'x.txt':'1'}});"
     ^ "const ev=[];"
     ^ "const w=api.fsWatch(e=>ev.push(e.type+':'+e.path),"
     ^ "{coalesceMs:60000,storageEvents:false});"
     ^ "api.fsRemove('x.txt');"
     ^ "await api.fsImportFiles([mkUp('x.txt','2')],{});"
     ^ "const pend1=w.pending;w.flush();"
     ^ "await api.fsImportFiles([mkUp('tmp.txt','t')],{});"
     ^ "api.fsRemove('tmp.txt');"
     ^ "const pend2=w.pending;w.flush();"
     ^ "console.log(ev.join('|')+','+pend1+','+pend2"
     ^ "+','+w.coalesced)")
    ("modify:x.txt,1,0,2");
  check_glue "er57 errno table export shaped throws"
    wt55_src
    (shim_js ^ imp45_js ^ entry47_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'er57a',"
     ^ "webFsFiles:{'d/a.txt':'1'}});"
     ^ "await api.fsImportFiles("
     ^ "[mkEntryDir('empty',[])],{});"
     ^ "let miss='',dir='';"
     ^ "try{api.fsExportFile('nope.txt')}"
     ^ "catch(e){miss=e.code+':'+e.errno}"
     ^ "try{api.fsExportFile('empty')}"
     ^ "catch(e){dir=e.code+':'+e.errno}"
     ^ "console.log(api.fsErrno.ENOENT+','"
     ^ "+api.fsErrno.ELOOP+','+api.fsErrno.EINVAL+','"
     ^ "+Object.isFrozen(api.fsErrno)+','"
     ^ "+api.fsErrnoName(3)+','+api.fsErrnoName(40)+','"
     ^ "+api.fsErrnoName(44)+','+miss+','+dir)")
    ("3,40,1,true,ENOENT,ELOOP,null,ENOENT:3,EISDIR:6");
  (* Cluster 58: ZIP owner extra (0x7875) + sa extra
     hardlink identity roundtrip; dangling hardlink
     target refuses whole archive. *)
  check_glue "zip58 owner hardlink extra roundtrip"
    lk55_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'zip58a'});"
     ^ "const f=mkUp('a.txt','alpha');f.uid=1000;f.gid=100;"
     ^ "await api.fsImportFiles([f],{into:'proj'});"
     ^ "api.fsChown('proj',7,8);"
     ^ "api.fsLink('proj/a.txt','proj/b.txt');"
     ^ "const z=api.fsExportZip('proj');"
     ^ "const api2=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'zip58b'});"
     ^ "const r=await api2.fsImportZip(z.bytes,{});"
     ^ "const sa=api2.fsStat('proj/a.txt');"
     ^ "const sb=api2.fsStat('proj/b.txt');"
     ^ "const sd=api2.fsStat('proj');"
     ^ "await api2.fsImportFiles([mkUp('b.txt','beta')],"
     ^ "{into:'proj',overwrite:true});"
     ^ "const viaA=new TextDecoder().decode("
     ^ "api2.fsExportFile('proj/a.txt').bytes);"
     ^ "console.log(z.hardlinks['proj/b.txt']+','"
     ^ "+z.owners['proj/a.txt'].uid+','"
     ^ "+r.hardlinks.join('|')+','+r.hardlinkCopies.length"
     ^ "+','+sa.uid+','+sa.gid+','+sb.nlink+','+sd.uid"
     ^ "+','+sd.gid+','+viaA)")
    ("proj/a.txt,1000,proj/b.txt,0,1000,100,2,7,8,beta");
  check_glue "zip58 dangling hardlink refuses"
    lk55_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'zip58c',"
     ^ "webFsFiles:{'x.txt':'same','y.txt':'same'}});"
     ^ "const api2=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'zip58d'});"
     ^ "let err='';"
     ^ "const forged=await (async()=>{"
     ^ "await api.fsLink('x.txt','z.txt');"
     ^ "return (await api.fsExportZip('')).bytes})();"
     ^ "const txt=new TextDecoder('latin1').decode(forged);"
     ^ "const at=txt.lastIndexOf('h:x.txt');"
     ^ "forged[at+2]=113;"
     ^ "try{await api2.fsImportZip(forged,{})}"
     ^ "catch(e){err=e.message}"
     ^ "console.log(err.includes('hardlink target')+','"
     ^ "+(Object.keys(api2.webFsFiles()).length===0))")
    ("true,true");
  (* Cluster 58: komodo float shapes + BEAR fd host +
     thr_exit internal tag boundary. *)
  check_run "float58 reinterpret imm narrow store"
    ("@a() -> i64:\nL_ENTRY:\n"
     ^ "    x = bitcast 4607182418800017408 as f64\n"
     ^ "    b = bitcast x as u64\n    return b\n"
     ^ "@b() -> i64:\nL_ENTRY:\n"
     ^ "    x = bitcast 1069547520 as f32\n"
     ^ "    y = bitcast x as i32\n    return y\n"
     ^ "@c() -> i64:\nL_ENTRY:\n"
     ^ "    x = bitcast 1.5 as u64\n    return x\n"
     ^ "@d() -> f64:\nL_ENTRY:\n    return 7\n"
     ^ "@e() -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, 7 as f64\n"
     ^ "    v = load p+0 as f64\n"
     ^ "    b = bitcast v as u64\n    !p\n    return b\n"
     ^ "@f(x: f64) -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, x as f32\n"
     ^ "    v = load p+0 as f32\n"
     ^ "    b = bitcast v as i32\n    !p\n    return b\n"
     ^ "@g(x: i64) -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, x as f32\n"
     ^ "    v = load p+0 as i32\n    !p\n    return v\n"
     ^ "@h(x: f32) -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, x as i32\n"
     ^ "    v = load p+0 as i32\n    !p\n    return v\n")
    ("console.log(e.a()+','+e.b()+','+e.c()+','+e.d()"
     ^ "+','+e.e()+','+e.f(1.5)+','+e.g(1069547520n)"
     ^ "+','+e.h(1.5))")
    ("4607182418800017408,1069547520,"
     ^ "4609434218613702656,3.5e-323,7,"
     ^ "1069547520,1069547520,1069547520");
  (* Float fix (BEAR unfreeze knife): register reinterpret
     across slot widths + Imm@F64 is the bit pattern
     (interp to_float = float_of_bits), not the numeric
     value.  Probes: F64 slot read at i64 (integer binop
     and return, incl. stale i64 slot shadowed by a later
     f64 definition), F64 slot read at i32 (low bits),
     i64 slot read at f64, Imm@F64 store/load bit-exact
     for 1.0 bits, a NaN payload and -0.0. *)
  check_run "floatfix register reinterpret imm bits"
    ("@a(x: f64) -> i64:\nL_ENTRY:\n"
     ^ "    d = fadd x, x\n    r = add d, 1\n    return r\n"
     ^ "@b(x: f64) -> i32:\nL_ENTRY:\n"
     ^ "    d = fadd x, x\n    return d\n"
     ^ "@c(bits: i64) -> f64:\nL_ENTRY:\n    return bits\n"
     ^ "@d() -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, 4607182418800017408 as f64\n"
     ^ "    v = load p+0 as f64\n"
     ^ "    b = bitcast v as u64\n    !p\n    return b\n"
     ^ "@e() -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, 9221120237041090561 as f64\n"
     ^ "    v = load p+0 as f64\n"
     ^ "    b = bitcast v as u64\n    !p\n    return b\n"
     ^ "@f() -> i64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, -9223372036854775808 as f64\n"
     ^ "    v = load p+0 as f64\n"
     ^ "    b = bitcast v as u64\n    !p\n    return b\n"
     ^ "@g(x: f64) -> i64:\nL_ENTRY:\n"
     ^ "    d = add 40, 2\n    d = fadd x, x\n    return d\n"
     ^ "@h() -> f64:\nL_ENTRY:\n"
     ^ "    d = fadd 1.5, 1.5\n    d = add 40, 2\n"
     ^ "    return d\n"
     ^ "@i(x: f64) -> i64:\nL_ENTRY:\n"
     ^ "    d = fadd x, x\n    d = neg d\n    return d\n"
     ^ "@k(x: f64) -> i64:\nL_ENTRY:\n"
     ^ "    d = fadd x, x\n    d = add d, 1\n    return d\n"
     ^ "@j(bits: i64) -> i64:\nL_ENTRY:\n"
     ^ "    t = fptosi bits\n    return t\n")
    ("const dv=new DataView(new ArrayBuffer(8));"
     ^ "dv.setFloat64(0,e.c(4607182418800017408n));"
     ^ "const cb=dv.getBigInt64(0);"
     ^ "dv.setFloat64(0,e.h());const hb=dv.getBigInt64(0);"
     ^ "console.log(e.a(1)+','+e.b(1.1)+','+cb+','+e.d()"
     ^ "+','+e.e()+','+e.f()+','+e.g(1)+','+hb"
     ^ "+','+e.i(1)+','+e.j(4611686018427387904n)"
     ^ "+','+e.k(1))")
    ("4611686018427387905,-1717986918,"
     ^ "4607182418800017408,4607182418800017408,"
     ^ "9221120237041090561,-9223372036854775808,"
     ^ "4611686018427387904,42,-4611686018427387904,2,"
     ^ "4611686018427387905");
  check_glue "fd58 capability host devnull ungranted loud"
    ("@const NP = utf8:\"/dev/null\\0\"\n"
     ^ "@extern fd_open(*path: ptr) -> i32\n"
     ^ "@extern fd_read(fd: i32) -> i32\n"
     ^ "@extern fd_close(fd: i32) -> i32\n"
     ^ "@main() -> i64:\nL_ENTRY:\n"
     ^ "    fd = call @fd_open(*NP)\n"
     ^ "    n = call @fd_read(fd)\n"
     ^ "    c = call @fd_close(fd)\n"
     ^ "    r = mul n, 10\n    r = add r, c\n"
     ^ "    ok = sgt fd, 0\n    r = add r, ok\n"
     ^ "    return r\n")
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'fd58a',"
     ^ "webFsFiles:{'/dev/null':''}});"
     ^ "let loud='';try{await instantiateSaWasm(bytes,"
     ^ "{},[],{localStorage:shim,fsRoot:'fd58b'})}"
     ^ "catch(e){loud=String(e&&e.message||e)}"
     ^ "console.log(api.instance.exports.main()+','"
     ^ "+requiredCapabilities.join('|')+','"
     ^ "+loud.includes('cap_fs'))")
    ("1,cap_fs,true");
  check_run "thr58 exit create spawn nested deep panic"
    (chk_fn
     ^ "@extern sa_thr_create(*entry: ptr, arg: u64, stack_bytes: u64, &out: ptr) -> i32\n"
     ^ "@extern sa_thr_join(handle: ptr, out_result: ptr) -> i32\n"
     ^ "@extern sa_thr_exit(result: u64) -> i32\n"
     ^ "@extern pthread_spawn(*entry: ptr, *arg: ptr) -> i32\n"
     ^ "@const E_VT = vtable { call = @exit_fn }\n"
     ^ "@exit_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    st = call @sa_thr_exit(42)\n    return 1\n"
     ^ "@const N_VT = vtable { call = @norm_fn }\n"
     ^ "@norm_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    return 7\n"
     ^ "@const I_VT = vtable { call = @inner_fn }\n"
     ^ "@inner_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    st = call @sa_thr_exit(9)\n    return 1\n"
     ^ "@const O_VT = vtable { call = @outer_fn }\n"
     ^ "@outer_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    slot = alloc 8\n    res = alloc 8\n"
     ^ "    vt = &I_VT\n    cell = load vt+0 as ptr\n"
     ^ "    raw = *cell\n    safe = assume_safe raw\n"
     ^ "    c = call @sa_thr_create(*safe, arg, 0, &slot)\n"
     ^ "    h = load slot+0 as i64\n"
     ^ "    c = call @sa_thr_join(h, res)\n"
     ^ "    v = load res+0 as i64\n"
     ^ "    r = add v, 100\n    return r\n"
     ^ "@deep_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    n = load arg+0 as i64\n"
     ^ "    z = eq n, 0\n    br z -> L_EXIT, L_REC\n"
     ^ "L_REC:\n    m = sub n, 1\n"
     ^ "    store arg+0, m as i64\n"
     ^ "    r = call @deep_fn(arg)\n    return r\n"
     ^ "L_EXIT:\n    st = call @sa_thr_exit(55)\n"
     ^ "    return 1\n"
     ^ "@const D_VT = vtable { call = @deep_fn }\n"
     ^ "@main() -> i64:\nL_ENTRY:\n    cnt = 0\n"
     ^ "    slot = alloc 8\n    res = alloc 8\n"
     ^ "    blk = alloc 8\n"
     ^ "    vt = &E_VT\n    cell = load vt+0 as ptr\n"
     ^ "    raw = *cell\n    safe = assume_safe raw\n"
     ^ "    c = call @sa_thr_create(*safe, blk, 0, &slot)\n"
     ^ "    x = call @chk(c, 0)\n    cnt = mul cnt, 2\n    cnt = add cnt, x\n"
     ^ "    h = load slot+0 as i64\n"
     ^ "    c = call @sa_thr_join(h, res)\n"
     ^ "    v = load res+0 as i64\n"
     ^ "    x = call @chk(v, 42)\n    cnt = mul cnt, 2\n    cnt = add cnt, x\n"
     ^ "    vt = &N_VT\n    cell = load vt+0 as ptr\n"
     ^ "    raw = *cell\n    safe = assume_safe raw\n"
     ^ "    c = call @sa_thr_create(*safe, blk, 0, &slot)\n"
     ^ "    h = load slot+0 as i64\n"
     ^ "    c = call @sa_thr_join(h, res)\n"
     ^ "    v = load res+0 as i64\n"
     ^ "    x = call @chk(v, 7)\n    cnt = mul cnt, 2\n    cnt = add cnt, x\n"
     ^ "    vt = &O_VT\n    cell = load vt+0 as ptr\n"
     ^ "    raw = *cell\n    safe = assume_safe raw\n"
     ^ "    c = call @sa_thr_create(*safe, blk, 0, &slot)\n"
     ^ "    h = load slot+0 as i64\n"
     ^ "    c = call @sa_thr_join(h, res)\n"
     ^ "    v = load res+0 as i64\n"
     ^ "    x = call @chk(v, 109)\n    cnt = mul cnt, 2\n    cnt = add cnt, x\n"
     ^ "    store blk+0, 5000 as i64\n"
     ^ "    vt = &D_VT\n    cell = load vt+0 as ptr\n"
     ^ "    raw = *cell\n    safe = assume_safe raw\n"
     ^ "    c = call @sa_thr_create(*safe, blk, 0, &slot)\n"
     ^ "    h = load slot+0 as i64\n"
     ^ "    c = call @sa_thr_join(h, res)\n"
     ^ "    v = load res+0 as i64\n"
     ^ "    x = call @chk(v, 55)\n    cnt = mul cnt, 2\n    cnt = add cnt, x\n"
     ^ "    vt = &E_VT\n    cell = load vt+0 as ptr\n"
     ^ "    raw = *cell\n    safe = assume_safe raw\n"
     ^ "    h = call @pthread_spawn(*safe, *blk)\n"
     ^ "    nz = ne h, 0\n"
     ^ "    x = call @chk(nz, 1)\n    cnt = mul cnt, 2\n    cnt = add cnt, x\n"
     ^ "    return cnt\n")
    "console.log(e.main().toString())" "63";
  check_run "thr58 panic penetrates create"
    ("@extern sa_thr_create(*entry: ptr, arg: u64, stack_bytes: u64, &out: ptr) -> i32\n"
     ^ "@const P_VT = vtable { call = @panic_fn }\n"
     ^ "@panic_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    panic(77)\n"
     ^ "@main() -> i64:\nL_ENTRY:\n"
     ^ "    slot = alloc 8\n    blk = alloc 8\n"
     ^ "    vt = &P_VT\n    cell = load vt+0 as ptr\n"
     ^ "    raw = *cell\n    safe = assume_safe raw\n"
     ^ "    c = call @sa_thr_create(*safe, blk, 0, &slot)\n"
     ^ "    return c\n")
    ("try{e.main();console.log('notrap')}catch(err){"
     ^ "console.log(e.sa_exn_flag.value+','+e.sa_exn_code.value)}")
    "1,77";
  (* try_table catch depth (muse 102583): catch label
     depth does not count the try_table itself, so the
     immediately enclosing $catch block is depth 0.
     Depth 1 skips $catch and lands on the next enclosing
     construct (thr58 stayed green only because that
     construct also yields i64).  Byte-assert the wrap
     sequence block/try_table/catch tag0 depth0. *)
  let thrdepth_wasm =
    Emit_wasm.emit_wasm (Flattener.parse_string
      ("@extern sa_thr_create(*entry: ptr, arg: u64, stack_bytes: u64, &out: ptr) -> i32\n"
       ^ "@extern sa_thr_exit(result: u64) -> i32\n"
       ^ "@const E_VT = vtable { call = @exit_fn }\n"
       ^ "@exit_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
       ^ "    st = call @sa_thr_exit(42)\n    return 1\n"
       ^ "@main() -> i64:\nL_ENTRY:\n"
       ^ "    slot = alloc 8\n    blk = alloc 8\n"
       ^ "    vt = &E_VT\n    cell = load vt+0 as ptr\n"
       ^ "    raw = *cell\n    safe = assume_safe raw\n"
       ^ "    c = call @sa_thr_create(*safe, blk, 0, &slot)\n"
       ^ "    return c\n")) in
  report "thrdepth try_table catch depth zero"
    (contains thrdepth_wasm "\x02\x7e\x1f\x7e\x01\x00\x00\x00"
     && not (contains thrdepth_wasm
               "\x02\x7e\x1f\x7e\x01\x00\x00\x01"))
    "catch depth byte is not 0 ($catch skipped)";
  (* Cluster 59: JS directory faces fsReaddir /
     fsMkdir / fsCopyFile / fsRename. *)
  check_glue "dir59 readdir implicit mkdir recursive"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'dir59a',"
     ^ "webFsFiles:{'proj/sub/a.txt':'alpha',"
     ^ "'proj/b.txt':'beta','top.txt':'t'}});"
     ^ "const root=api.fsReaddir('')"
     ^ ".map(e=>e.name+':'+(e.dir?'d':'f')"
     ^ "+':'+e.implicit).join('|');"
     ^ "const proj=api.fsReaddir('proj')"
     ^ ".map(e=>e.path).join('|');"
     ^ "const rec=api.fsReaddir('proj',"
     ^ "{recursive:true}).map(e=>e.path).join('|');"
     ^ "let cap='';try{api.fsReaddir('proj',"
     ^ "{recursive:true,maxEntries:2})}"
     ^ "catch(e){cap=e.message.includes('maxEntries')}"
     ^ "let eno='';try{api.fsReaddir('nope')}"
     ^ "catch(e){eno=e.code+':'+e.errno}"
     ^ "let enot='';try{api.fsReaddir('top.txt')}"
     ^ "catch(e){enot=e.code}"
     ^ "const mk=api.fsMkdir('new/deep/dir',"
     ^ "{recursive:true,mode:0o751});"
     ^ "const again=api.fsMkdir('new/deep/dir');"
     ^ "let miss='';try{api.fsMkdir('x/y')}"
     ^ "catch(e){miss=e.code}"
     ^ "let exist='';try{api.fsMkdir('top.txt')}"
     ^ "catch(e){exist=e.code}"
     ^ "console.log(root+','+proj+','+rec+','+cap"
     ^ "+','+eno+','+enot+','+mk.created.join('|')"
     ^ "+','+again.created.length+','+miss+','+exist"
     ^ "+','+api.fsStat('new/deep/dir').mode"
     ^ ".toString(8))")
    ("proj:d:true|top.txt:f:false,"
     ^ "proj/b.txt|proj/sub,"
     ^ "proj/b.txt|proj/sub|proj/sub/a.txt,"
     ^ "true,ENOENT:3,ENOTDIR,"
     ^ "new|new/deep|new/deep/dir,0,ENOENT,EEXIST,751");
  check_glue "dir59 copyfile preserve refusals"
    lk55_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'dir59b'});"
     ^ "const f=mkUp('a.txt','alpha');"
     ^ "f.uid=1000;f.gid=100;f.mode=0o640;"
     ^ "f.lastModified=1234567890000;"
     ^ "await api.fsImportFiles([f],{into:'proj'});"
     ^ "api.fsMkdir('dst');"
     ^ "const cp=api.fsCopyFile('proj/a.txt',"
     ^ "'dst/copy.txt');"
     ^ "const st=api.fsStat('dst/copy.txt');"
     ^ "let exist='';try{api.fsCopyFile("
     ^ "'proj/a.txt','dst/copy.txt')}"
     ^ "catch(e){exist=e.code}"
     ^ "api.fsCopyFile('proj/a.txt','dst/copy.txt',"
     ^ "{overwrite:true});"
     ^ "let eis='';try{api.fsCopyFile('proj',"
     ^ "'dst/x.txt')}catch(e){eis=e.code}"
     ^ "let eno='';try{api.fsCopyFile('proj/a.txt',"
     ^ "'ghost/x.txt')}catch(e){eno=e.code}"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "api.fsCopyFile('proj/link','dst/via.txt');"
     ^ "const via=new TextDecoder().decode("
     ^ "api.fsExportFile('dst/via.txt').bytes);"
     ^ "console.log(cp.size+','+st.mode.toString(8)"
     ^ "+','+st.uid+','+st.gid+','+st.lastModified"
     ^ "+','+exist+','+eis+','+eno+','+via)")
    ("5,640,1000,100,1234567890000,EEXIST,EISDIR,"
     ^ "ENOENT,alpha");
  check_glue "dir59 rename subtree watch hardlink"
    lk55_src
    (shim_js ^ imp45_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'dir59c',"
     ^ "webFsFiles:{'proj/sub/a.txt':'alpha',"
     ^ "'proj/b.txt':'beta'}});"
     ^ "api.fsMkdir('proj/sub',{recursive:true});"
     ^ "api.fsLink('proj/b.txt','proj/c.txt');"
     ^ "api.fsSymlink('b.txt','proj/link');"
     ^ "const ev=[];const w=api.fsWatch("
     ^ "e=>ev.push(e.type+':'+e.oldPath+'->'+e.path));"
     ^ "const r=api.fsRename('proj','moved');"
     ^ "w.unsubscribe();"
     ^ "const gone=api.fsStat('proj');"
     ^ "const nb=api.fsStat('moved/b.txt');"
     ^ "const via=new TextDecoder().decode("
     ^ "api.webFsFiles()['moved/link']);"
     ^ "let inside='';try{api.fsRename('moved',"
     ^ "'moved/inner')}catch(e){inside=e.code}"
     ^ "let exist='';try{api.fsRename('moved/b.txt',"
     ^ "'moved/c.txt')}catch(e){exist=e.code}"
     ^ "console.log(r.moved.join('|')+','+gone+','"
     ^ "+nb.nlink+','+via+','+ev.length+','"
     ^ "+ev[0]+','+inside+','+exist)")
    ("moved|moved/b.txt|moved/c.txt|moved/link"
     ^ "|moved/sub|moved/sub/a.txt,null,2,beta,6,"
     ^ "rename:proj->moved,EINVAL,EEXIST");
  (* Cluster 60: JS file read/write faces
     fsReadFile / fsWriteFile / fsAppendFile /
     fsTruncate. *)
  check_glue "rw60 write read append truncate"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'rw60a',"
     ^ "webFsFiles:{'proj/a.txt':'alpha'}});"
     ^ "const w=api.fsWriteFile('proj/b.txt','beta',"
     ^ "{mode:0o640,uid:1000,gid:100});"
     ^ "const r=api.fsReadFile('proj/b.txt',"
     ^ "{encoding:'utf8'});"
     ^ "const ap=api.fsAppendFile('proj/b.txt',"
     ^ "new Uint8Array([33]));"
     ^ "const st=api.fsStat('proj/b.txt');"
     ^ "const tr=api.fsTruncate('proj/b.txt',4);"
     ^ "const ex=api.fsTruncate('proj/b.txt',6);"
     ^ "const rb=api.fsReadFile('proj/b.txt');"
     ^ "let eno='';try{api.fsReadFile('nope.txt')}"
     ^ "catch(e){eno=e.code+':'+e.errno}"
     ^ "let eis='';try{api.fsWriteFile('proj','x')}"
     ^ "catch(e){eis=e.code}"
     ^ "let miss='';try{api.fsWriteFile('ghost/x.txt',"
     ^ "'x')}catch(e){miss=e.code}"
     ^ "const cp=api.fsWriteFile('deep/nest/c.txt',"
     ^ "'gamma',{createParents:true});"
     ^ "console.log(w.created+','+w.size+','+r.text"
     ^ "+','+ap.size+','+ap.created+','"
     ^ "+st.mode.toString(8)+','+st.uid+','+tr.size"
     ^ "+','+ex.previousSize+','+rb.size+','"
     ^ "+rb.bytes[4]+','+rb.bytes[5]+','+eno+','+eis"
     ^ "+','+miss+','+cp.created+','"
     ^ "+api.fsReadFile('deep/nest/c.txt',"
     ^ "{encoding:'utf8'}).text)")
    ("true,4,beta,5,false,640,1000,4,4,6,0,0,"
     ^ "ENOENT:3,EISDIR,ENOENT,true,gamma");
  check_glue "rw60 symlink hardlink write-through"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'rw60b',"
     ^ "webFsFiles:{'proj/a.txt':'alpha'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "api.fsLink('proj/a.txt','proj/hard.txt');"
     ^ "api.fsWriteFile('proj/link','omega');"
     ^ "const via=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const hard=api.fsReadFile('proj/hard.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "api.fsAppendFile('proj/hard.txt','!');"
     ^ "const after=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "api.fsSymlink('loop2','loop1');"
     ^ "api.fsSymlink('loop1','loop2');"
     ^ "let loop='';try{api.fsReadFile('loop1')}"
     ^ "catch(e){loop=e.code+':'+e.errno}"
     ^ "api.fsSymlink('ghost.txt','dangle');"
     ^ "let dang='';try{api.fsReadFile('dangle')}"
     ^ "catch(e){dang=e.code}"
     ^ "const fill=api.fsWriteFile('dangle','filled');"
     ^ "console.log(via+','+hard+','+after+','+loop"
     ^ "+','+dang+','+fill.created+','"
     ^ "+api.fsReadFile('ghost.txt',"
     ^ "{encoding:'utf8'}).text)")
    "omega,omega,omega!,ELOOP:40,ENOENT,true,filled";
  check_glue "rw60 refusals preserve metadata"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'rw60c'});"
     ^ "api.fsWriteFile('a.txt','one',"
     ^ "{mode:0o751,uid:7,gid:8,"
     ^ "lastModified:1234567890000});"
     ^ "api.fsWriteFile('a.txt','two');"
     ^ "const st=api.fsStat('a.txt');"
     ^ "let bad='';try{api.fsWriteFile('a.txt',42)}"
     ^ "catch(e){bad=e.message.includes('data must')}"
     ^ "let enc='';try{api.fsReadFile('a.txt',"
     ^ "{encoding:'latin1'})}"
     ^ "catch(e){enc=e.message.includes('encoding')}"
     ^ "let neg='';try{api.fsTruncate('a.txt',-1)}"
     ^ "catch(e){neg=e.message.includes('length')}"
     ^ "let tno='';try{api.fsTruncate('nope',0)}"
     ^ "catch(e){tno=e.code}"
     ^ "const buf=api.fsWriteFile('b.bin',"
     ^ "new Uint16Array([0x4241]));"
     ^ "const rb=api.fsReadFile('b.bin');"
     ^ "console.log(st.mode.toString(8)+','+st.uid"
     ^ "+','+st.gid+','+(st.lastModified>"
     ^ "1234567890000)+','+bad+','+enc+','+neg+','"
     ^ "+tno+','+buf.size+','+rb.bytes[0]+','"
     ^ "+rb.bytes[1])")
    "751,7,8,true,true,true,true,ENOENT,2,65,66";
  (* Cluster 61: fsExists / fsAccess / fsUtimes /
     fsCp recursive copy faces. *)
  check_glue "cp61 exists access utimes"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'cp61a',"
     ^ "webFsFiles:{'proj/a.txt':{text:'alpha',"
     ^ "mode:0o644}}});"
     ^ "api.fsWriteFile('proj/run.sh','#!/bin/sh',"
     ^ "{mode:0o751,uid:7,gid:8,"
     ^ "lastModified:1000000000000});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "api.fsSymlink('ghost.txt','dangle');"
     ^ "api.fsSymlink('loop2','loop1');"
     ^ "api.fsSymlink('loop1','loop2');"
     ^ "const ac=api.fsAccess('proj/run.sh','rwx');"
     ^ "let deny='';try{api.fsAccess('proj/a.txt',"
     ^ "'x')}catch(e){deny=e.code+':'+e.errno}"
     ^ "let miss='';try{api.fsAccess('nope','r')}"
     ^ "catch(e){miss=e.code}"
     ^ "const ut=api.fsUtimes('proj/run.sh',"
     ^ "1234567890000);"
     ^ "const st=api.fsStat('proj/run.sh');"
     ^ "const ul=api.fsUtimes('proj/link',"
     ^ "1111111111000,{follow:false});"
     ^ "const lst=api.fsLstat('proj/link');"
     ^ "let dir='';try{api.fsUtimes('proj',1)}"
     ^ "catch(e){dir=e.code}"
     ^ "console.log(api.fsExists('proj/a.txt')+','"
     ^ "+api.fsExists('proj')+','"
     ^ "+api.fsExists('nope')+','"
     ^ "+api.fsExists('dangle')+','"
     ^ "+api.fsExists('dangle',{follow:false})+','"
     ^ "+api.fsExists('loop1')+','"
     ^ "+ac.readable+','+ac.executable+','+deny+','"
     ^ "+miss+','+ut.lastModified+','"
     ^ "+st.lastModified+','+st.mode.toString(8)+','"
     ^ "+st.uid+','+ul.symlink+','"
     ^ "+lst.lastModified+','+dir)")
    ("true,true,false,false,true,false,true,true,"
     ^ "EACCES:4,ENOENT,1234567890000,1234567890000,"
     ^ "751,7,true,1111111111000,EISDIR");
  check_glue "cp61 recursive copy symlink metadata"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'cp61b',"
     ^ "webFsFiles:{'proj/a.txt':'alpha',"
     ^ "'proj/sub/b.txt':'beta'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsMkdir('proj/empty');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "api.fsWriteFile('proj/run.sh','x',"
     ^ "{mode:0o751,lastModified:1234567890000});"
     ^ "const cp=api.fsCp('proj','copy');"
     ^ "const lst=api.fsLstat('copy/link');"
     ^ "const st=api.fsStat('copy/run.sh');"
     ^ "let ex='';try{api.fsCp('proj','copy')}"
     ^ "catch(e){ex=e.code}"
     ^ "const mg=api.fsCp('proj','copy',"
     ^ "{overwrite:true});"
     ^ "let inside='';try{api.fsCp('proj',"
     ^ "'proj/inner')}catch(e){inside=e.code}"
     ^ "const dr=api.fsCp('proj','deref',"
     ^ "{deref:true});"
     ^ "const dl=api.fsLstat('deref/link');"
     ^ "console.log(cp.copied.join('|')+','"
     ^ "+lst.symlink+','+lst.target+','"
     ^ "+st.mode.toString(8)+','+st.lastModified+','"
     ^ "+ex+','+mg.copied.length+','+inside+','"
     ^ "+dl.symlink+','"
     ^ "+api.fsReadFile('deref/link',"
     ^ "{encoding:'utf8'}).text+','"
     ^ "+api.fsExists('copy/empty'))")
    ("copy|copy/a.txt|copy/empty|copy/link|"
     ^ "copy/run.sh|copy/sub|copy/sub/b.txt,true,"
     ^ "a.txt,751,1234567890000,EEXIST,7,EINVAL,"
     ^ "false,alpha,true");
  check_glue "cp61 cp refusals partial copied"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'cp61c',"
     ^ "webFsFiles:{'proj/a.txt':'alpha'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('ghost.txt','proj/dangle');"
     ^ "let part='';try{api.fsCp('proj','copy',"
     ^ "{deref:true})}catch(e){part=e.code+':'"
     ^ "+e.copied.join('|')}"
     ^ "let same='';try{api.fsCp('proj','proj')}"
     ^ "catch(e){same=e.code}"
     ^ "let no='';try{api.fsCp('nope','x')}"
     ^ "catch(e){no=e.code}"
     ^ "api.fsWriteFile('file.txt','f');"
     ^ "let kind='';try{api.fsCp('proj','file.txt',"
     ^ "{overwrite:true})}catch(e){kind=e.code}"
     ^ "const one=api.fsCp('file.txt','one.txt');"
     ^ "console.log(part+','+same+','+no+','+kind"
     ^ "+','+one.copied.join('|')+','"
     ^ "+api.fsReadFile('one.txt',"
     ^ "{encoding:'utf8'}).text)")
    ("ENOENT:copy|copy/a.txt,EINVAL,ENOENT,"
     ^ "ENOTDIR,one.txt,f");
  (* Cluster 62: fsGlob pattern search + fsDu subtree
     accounting faces. *)
  check_glue "glob62 starstar dot onlyFiles"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'glob62a',"
     ^ "webFsFiles:{'proj/a.txt':'alpha',"
     ^ "'proj/sub/b.txt':'beta','proj/sub/c.md':'x',"
     ^ "'proj/.hidden.txt':'h','top.txt':'t'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsMkdir('proj/empty');"
     ^ "api.fsSymlink('a.txt','proj/link.txt');"
     ^ "const g=(p,o)=>api.fsGlob(p,o)"
     ^ ".map(e=>e.path).join('|');"
     ^ "console.log(g('**/*.txt')+','"
     ^ "+g('proj/*.txt')+','"
     ^ "+g('**/*.txt',{dot:true})+','"
     ^ "+g('proj/**',{onlyDirs:true})+','"
     ^ "+g('**/*.txt',{onlyFiles:true})"
     ^ ".includes('link'))")
    ("proj/a.txt|proj/link.txt|proj/sub/b.txt|top.txt,"
     ^ "proj/a.txt|proj/link.txt,"
     ^ "proj/.hidden.txt|proj/a.txt|proj/link.txt|"
     ^ "proj/sub/b.txt|top.txt,"
     ^ "proj|proj/empty|proj/sub,true");
  check_glue "glob62 brace class cwd refusals"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'glob62b',"
     ^ "webFsFiles:{'proj/a1.txt':'1','proj/a2.md':'2',"
     ^ "'proj/b1.txt':'3','other/a1.txt':'4'}});"
     ^ "const g=(p,o)=>api.fsGlob(p,o)"
     ^ ".map(e=>e.path).join('|');"
     ^ "let esc='';try{api.fsGlob('../*.txt')}"
     ^ "catch(e){esc=e.code}"
     ^ "let cap='';try{api.fsGlob('**/*.txt',"
     ^ "{maxMatches:1})}catch(e){cap=e.message"
     ^ ".includes('maxMatches')}"
     ^ "let brace='';try{api.fsGlob('{a,b')}"
     ^ "catch(e){brace=e.message.includes('brace')}"
     ^ "console.log(g('proj/*.{txt,md}')+','"
     ^ "+g('proj/[ab]1.txt')+','"
     ^ "+g('*.txt',{cwd:'proj'})+','"
     ^ "+g('/proj/a?.txt')+','"
     ^ "+esc+','+cap+','+brace)")
    ("proj/a1.txt|proj/a2.md|proj/b1.txt,"
     ^ "proj/a1.txt|proj/b1.txt,"
     ^ "proj/a1.txt|proj/b1.txt,"
     ^ "proj/a1.txt,EINVAL,true,true");
  check_glue "glob62 du hardlink symlink refusals"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'glob62c',"
     ^ "webFsFiles:{'proj/a.txt':'alpha',"
     ^ "'proj/sub/b.txt':'beta'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsLink('proj/a.txt','proj/hard.txt');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "const du=api.fsDu('proj');"
     ^ "const one=api.fsDu('proj/sub/b.txt');"
     ^ "let miss='';try{api.fsDu('nope')}"
     ^ "catch(e){miss=e.code}"
     ^ "let cap='';try{api.fsDu('proj',"
     ^ "{maxEntries:1})}catch(e){cap=e.message"
     ^ ".includes('maxEntries')}"
     ^ "console.log(du.bytes+','+du.files+','+du.dirs"
     ^ "+','+du.symlinks+','+du.symlinkBytes+','"
     ^ "+du.hardlinks+','+du.entries+','"
     ^ "+du.largest[0].path+':'+du.largest[0].size+','"
     ^ "+one.bytes+','+miss+','+cap)")
    "9,3,2,1,5,2,6,proj/a.txt:5,4,ENOENT,true";
  (* Cluster 63: lion 100297 glob/du review points. *)
  check_glue "glob63 brace class case illegal"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'glob63a',"
     ^ "webFsFiles:{'proj/A.txt':'1','proj/a.txt':'2',"
     ^ "'proj/b1.txt':'3','proj/c2.txt':'4',"
     ^ "'proj/{x}.txt':'5','proj/,.txt':'6'}});"
     ^ "const g=(p,o)=>api.fsGlob(p,o)"
     ^ ".map(e=>e.path).join('|');"
     ^ "const err=(p,o)=>{try{api.fsGlob(p,o);"
     ^ "return 'none'}catch(e){return e.code}};"
     ^ "console.log(g('proj/{a,{b1,c2}}.txt')+','"
     ^ "+g('proj/{a,a}.txt')+','+g('proj/{a}.txt')"
     ^ "+','+g('proj/A.txt')+','+g('proj/[a].txt')"
     ^ "+','+g('proj/[!a]?.txt')+','"
     ^ "+(g('proj/[!a]?.txt')"
     ^ "===g('proj/[^a]?.txt'))+','"
     ^ "+g('proj/[{]x[}].txt')+','"
     ^ "+g('proj/{[{,],a}.txt')+','"
     ^ "+err('proj/[z-a].txt')+','"
     ^ "+err('proj/[ab.txt')+','+err('proj/a}b')"
     ^ "+','+err('{a,b')+','"
     ^ "+err(Array(9).fill('{a,b}').join(''))+','"
     ^ "+api.fsGlob(Array(9).fill('{a,b}')"
     ^ ".join(''),{maxExpansions:512}).length)")
    ("proj/a.txt|proj/b1.txt|proj/c2.txt,"
     ^ "proj/a.txt,proj/a.txt,proj/A.txt,proj/a.txt,"
     ^ "proj/b1.txt|proj/c2.txt,true,"
     ^ "proj/{x}.txt,proj/,.txt|proj/a.txt,"
     ^ "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,0");
  check_glue "glob63 starstar dot only cwd"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'glob63b',"
     ^ "webFsFiles:{'a/b.txt':'1','a/x/b.txt':'2',"
     ^ "'a/.h/b.txt':'3','a/.top.txt':'4',"
     ^ "'a/x/y.txt':'5'}});"
     ^ "api.fsMkdir('a');"
     ^ "api.fsSymlink('x','a/linkdir');"
     ^ "const g=(p,o)=>api.fsGlob(p,o)"
     ^ ".map(e=>e.path).join('|');"
     ^ "const err=(p,o)=>{try{api.fsGlob(p,o);"
     ^ "return 'none'}catch(e){return e.code}};"
     ^ "console.log(g('a/**/b.txt')+','"
     ^ "+g('a/**/b.txt',{dot:true})+','"
     ^ "+g('a/**/.top.txt')+','+g('a/**')+','"
     ^ "+g('*.txt',{cwd:'a/x'})+','"
     ^ "+err('**',{onlyFiles:true,onlyDirs:true})"
     ^ "+','+err('*',{cwd:'nope'})+','"
     ^ "+err('*',{cwd:'a/b.txt'})+','"
     ^ "+err('*',{cwd:'a/linkdir'}))")
    ("a/b.txt|a/x/b.txt,"
     ^ "a/.h/b.txt|a/b.txt|a/x/b.txt,a/.top.txt,"
     ^ "a|a/b.txt|a/linkdir|a/x|a/x/b.txt|a/x/y.txt,"
     ^ "a/x/b.txt|a/x/y.txt,EINVAL,ENOENT,ENOTDIR,"
     ^ "ENOTDIR");
  check_glue "du63 logical largest root cap"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'du63',"
     ^ "webFsFiles:{'proj/a.bin':'0123456789',"
     ^ "'proj/z.bin':'0123456789'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsLink('proj/a.bin','proj/m-hard');"
     ^ "api.fsSymlink('a.bin','proj/link');"
     ^ "const du=api.fsDu('proj');"
     ^ "const root=api.fsDu('');"
     ^ "api.fsWriteFile('deep/x.txt','xx',"
     ^ "{createParents:true});"
     ^ "const deep=api.fsDu('deep');"
     ^ "api.fsWriteFile('proj/sparse','');"
     ^ "api.fsTruncate('proj/sparse',100);"
     ^ "const sparse=api.fsDu('proj/sparse');"
     ^ "let partial='unset',cap=false;"
     ^ "try{partial=api.fsDu('proj',"
     ^ "{maxEntries:1})}catch(e){cap=e.message"
     ^ ".includes('maxEntries')}"
     ^ "console.log(du.bytes+','+du.files+','"
     ^ "+du.dirs+','+du.entries+','"
     ^ "+du.largest.map(e=>e.path+':'+e.size)"
     ^ ".join('|')+','+root.dirs+','+deep.dirs"
     ^ "+','+deep.bytes+','+sparse.bytes+','"
     ^ "+sparse.dirs+','+sparse.largest[0].path"
     ^ "+':'+sparse.largest[0].size+','+partial"
     ^ "+','+cap)")
    ("20,3,1,5,proj/a.bin:10|proj/z.bin:10,1,1,2,"
     ^ "100,0,proj/sparse:100,unset,true");
  (* Cluster 64: lion 100356 three confirmations. *)
  check_glue "glob64 expansions leaf cap dedup"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'glob64a',"
     ^ "webFsFiles:{'aaaaaaaa':'1','abababab':'2',"
     ^ "'aaaaaaaaa':'3','ababababa':'4'}});"
     ^ "const g=(p,o)=>api.fsGlob(p,o)"
     ^ ".map(e=>e.path).join('|');"
     ^ "const err=(p,o)=>{try{api.fsGlob(p,o);"
     ^ "return 'none'}catch(e){return e.code}};"
     ^ "const ab8=Array(8).fill('{a,b}').join('');"
     ^ "const aa8=Array(8).fill('{a,a}').join('');"
     ^ "const aa9=Array(9).fill('{a,a}').join('');"
     ^ "console.log(api.fsGlob(ab8).length+','"
     ^ "+g(aa8)+','+err(aa9)+','"
     ^ "+err(ab8+'{a,b}')+','"
     ^ "+api.fsGlob(ab8+'{a,b}',"
     ^ "{maxExpansions:512}).length+','"
     ^ "+g('aaaaaaaa',{maxExpansions:1})+','"
     ^ "+err('aaaaaaaa',{maxExpansions:0}))")
    "2,aaaaaaaa,EINVAL,EINVAL,2,aaaaaaaa,EINVAL";
  check_glue "glob64 segment starstar class posix"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'glob64b',"
     ^ "webFsFiles:{'p/ab':'1','p/a/b':'2','p/ba':'3',"
     ^ "'p/].txt':'4','p/a.txt':'5','p/-.txt':'6',"
     ^ "'p/5.txt':'7','p/x.txt':'8','p/ .txt':'9'}});"
     ^ "const g=(p,o)=>api.fsGlob(p,o)"
     ^ ".map(e=>e.path).join('|');"
     ^ "const err=(p,o)=>{try{api.fsGlob(p,o);"
     ^ "return 'none'}catch(e){return e.code}};"
     ^ "console.log(g('p/a**')+','+g('p/**a')+','"
     ^ "+g('p/[]a].txt')+','+g('p/[!]a].txt')+','"
     ^ "+g('p/[a-].txt')+','+g('p/[-a].txt')+','"
     ^ "+g('p/[[:digit:]].txt')+','"
     ^ "+g('p/[[:alpha:]].txt')+','"
     ^ "+g('p/[![:digit:]].txt')+','"
     ^ "+g('p/[[:space:]].txt')+','"
     ^ "+g('p/{[[:digit:]],x}.txt')+','"
     ^ "+err('p/[[:bogus:]].txt'))")
    ("p/a|p/a.txt|p/ab,p/a|p/ba,p/].txt|p/a.txt,"
     ^ "p/ .txt|p/-.txt|p/5.txt|p/x.txt,"
     ^ "p/-.txt|p/a.txt,p/-.txt|p/a.txt,p/5.txt,"
     ^ "p/a.txt|p/x.txt,"
     ^ "p/ .txt|p/-.txt|p/].txt|p/a.txt|p/x.txt,"
     ^ "p/ .txt,p/5.txt|p/x.txt,EINVAL");
  check_glue "du64 largest files maxEntries count"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'du64',"
     ^ "webFsFiles:{'proj/a.bin':'0123456789',"
     ^ "'proj/sub/b.bin':'0123'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsLink('proj/a.bin','proj/m-hard');"
     ^ "api.fsSymlink('012345678901234567890123456789',"
     ^ "'proj/link');"
     ^ "const du=api.fsDu('proj');"
     ^ "const cap=(p,n)=>{try{return api.fsDu(p,"
     ^ "{maxEntries:n}).entries}catch(e){"
     ^ "return e.message.includes('maxEntries')}};"
     ^ "console.log(du.entries+','+du.symlinkBytes+','"
     ^ "+du.largest.map(e=>e.path+':'+e.size)"
     ^ ".join('|')+','+cap('proj',6)+','+cap('proj',5)"
     ^ "+','+cap('',6)+','+api.fsDu('').dirs+','"
     ^ "+cap('proj/sub',2)+','+cap('proj/sub',1)+','"
     ^ "+cap('proj/a.bin',1))")
    ("6,30,proj/a.bin:10|proj/sub/b.bin:4,6,true,"
     ^ "6,2,2,true,1");
  (* Cluster 65: fsGrep text search face. *)
  check_glue "grep65 literal occurrences context path"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'grep65a',"
     ^ "webFsFiles:{'proj/a.txt':'one needle two needle\\n"
     ^ "plain\\nNeedle end','proj/sub/b.txt':'needle\\n',"
     ^ "'other.txt':'needle'}});"
     ^ "const r=api.fsGrep('needle',{path:'proj',"
     ^ "context:1});"
     ^ "const ci=api.fsGrep('needle',{path:'proj',"
     ^ "ignoreCase:true});"
     ^ "const one=api.fsGrep('needle',"
     ^ "{path:'proj/sub/b.txt'});"
     ^ "console.log(r.matches.map(m=>m.path+':'+m.line"
     ^ "+':'+m.column+':'+m.match).join('|')+','"
     ^ "+r.filesScanned+','+r.filesMatched+','"
     ^ "+r.matches[0].contextAfter.join('/')+','"
     ^ "+api.fsGrep('needle',{path:'proj',"
     ^ "ignoreCase:true,context:1}).matches[2]"
     ^ ".contextBefore.join('/')+','"
     ^ "+ci.matches.length+','+one.matches.length)")
    ("proj/a.txt:1:5:needle|proj/a.txt:1:16:needle|"
     ^ "proj/sub/b.txt:1:1:needle,2,2,plain,plain,4,1");
  check_glue "grep65 regex binary large link skips"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'grep65b',"
     ^ "webFsFiles:{'proj/a.txt':'id=42 id=7\\nnone',"
     ^ "'proj/big.txt':'id=12345678901234567890'}});"
     ^ "api.fsWriteFile('proj/bin.dat',"
     ^ "new Uint8Array([105,100,61,57,0,10]));"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "api.fsSymlink('missing','proj/dangle');"
     ^ "const r=api.fsGrep(/id=\\d+/,{path:'proj',"
     ^ "maxFileBytes:20});"
     ^ "const f=api.fsGrep('id=42',{path:'proj',"
     ^ "followSymlinks:true});"
     ^ "console.log(r.matches.map(m=>m.path+':'+m.line"
     ^ "+':'+m.column+':'+m.match).join('|')+','"
     ^ "+r.filesScanned+','+r.skippedBinary+','"
     ^ "+r.skippedLarge+','+r.skippedLinks+','"
     ^ "+f.matches.map(m=>m.path).join('|')+','"
     ^ "+f.skippedLinks)")
    ("proj/a.txt:1:1:id=42|proj/a.txt:1:7:id=7,1,1,1,2,"
     ^ "proj/a.txt|proj/link,1");
  check_glue "grep65 refusals caps empty regex"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'grep65c',"
     ^ "webFsFiles:{'proj/a.txt':'x x x','proj/b.txt':'x'}});"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code||e.message"
     ^ ".includes('max')}};"
     ^ "console.log(err(()=>api.fsGrep(''))+','"
     ^ "+err(()=>api.fsGrep('[',{regex:true}))+','"
     ^ "+err(()=>api.fsGrep('x',{path:'nope'}))+','"
     ^ "+err(()=>api.fsGrep('x',{maxMatches:3}))+','"
     ^ "+api.fsGrep('x',{maxMatches:4}).matches.length"
     ^ "+','+err(()=>api.fsGrep('x',{maxFiles:1}))"
     ^ "+','+api.fsGrep('x*',{regex:true,path:'proj/b.txt'})"
     ^ ".matches.map(m=>m.column+':'+m.match.length)"
     ^ ".join('|'))")
    "EINVAL,EINVAL,ENOENT,true,4,true,1:1|2:0";
  (* Cluster 66: fsDiff line diff face. *)
  check_glue "diff66 hunks unified text side ignoreCase"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'diff66a',"
     ^ "webFsFiles:{'proj/a.txt':'one\\ntwo\\nthree\\n"
     ^ "four\\nfive\\nsix\\nseven\\n',"
     ^ "'proj/b.txt':'one\\nTWO\\nthree\\nfour\\n"
     ^ "five\\nsix\\nseven\\n'}});"
     ^ "const d=api.fsDiff('proj/a.txt','proj/b.txt',"
     ^ "{context:1});"
     ^ "const eq=api.fsDiff('proj/a.txt',"
     ^ "{text:'one\\ntwo\\nthree\\nfour\\nfive\\n"
     ^ "six\\nseven\\n'});"
     ^ "const ic=api.fsDiff('proj/a.txt','proj/b.txt',"
     ^ "{ignoreCase:true});"
     ^ "console.log(d.equal+','+d.added+','+d.removed"
     ^ "+','+d.unchanged+','+d.hunks.length+','"
     ^ "+d.hunks[0].leftStart+','+d.hunks[0].leftLines"
     ^ "+','+d.hunks[0].lines.map(o=>o.type+o.text)"
     ^ ".join('|')+','"
     ^ "+d.unified.includes('@@ -1,3 +1,3 @@')+','"
     ^ "+d.leftEndsWithNewline+','+eq.equal+','"
     ^ "+eq.unified.length+','+ic.equal)")
    ("false,1,1,6,1,1,3, one|-two|+TWO| three,true,"
     ^ "true,true,0,true");
  check_glue "diff66 symlink binary dir missing loop"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'diff66b',"
     ^ "webFsFiles:{'proj/a.txt':'x\\ny\\n',"
     ^ "'proj/b.txt':'x\\nz\\n'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('b.txt','proj/link');"
     ^ "api.fsSymlink('loop','proj/loop');"
     ^ "api.fsWriteFile('proj/bin.dat',"
     ^ "new Uint8Array([120,0,10]));"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "console.log(api.fsDiff('proj/a.txt','proj/link')"
     ^ ".added+','+err(()=>api.fsDiff('proj/a.txt',"
     ^ "'proj/bin.dat'))+','"
     ^ "+err(()=>api.fsDiff('proj','proj/a.txt'))+','"
     ^ "+err(()=>api.fsDiff('nope','proj/a.txt'))+','"
     ^ "+err(()=>api.fsDiff('proj/loop','proj/a.txt'))"
     ^ "+','+err(()=>api.fsDiff('proj/a.txt',42)))")
    "1,EINVAL,EISDIR,ENOENT,ELOOP,EINVAL";
  check_glue "diff66 caps hunk merge newline empty"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'diff66c',"
     ^ "webFsFiles:{'a.txt':'1\\n2\\n3\\n4\\n5\\n6\\n"
     ^ "7\\n8\\n9',"
     ^ "'b.txt':'X\\n2\\n3\\n4\\n5\\n6\\n7\\n8\\nY\\n'}});"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.message.includes('maxLines')}};"
     ^ "const d1=api.fsDiff('a.txt','b.txt',"
     ^ "{context:1});"
     ^ "const d3=api.fsDiff('a.txt','b.txt',"
     ^ "{context:4});"
     ^ "const em=api.fsDiff({text:''},{text:'only\\n'});"
     ^ "console.log(d1.hunks.length+','+d3.hunks.length"
     ^ "+','+d1.leftEndsWithNewline+','"
     ^ "+d1.rightEndsWithNewline+','"
     ^ "+err(()=>api.fsDiff('a.txt','b.txt',"
     ^ "{maxLines:8}))+','"
     ^ "+api.fsDiff('a.txt','b.txt',{maxLines:9})"
     ^ ".added+','+em.added+','+em.removed+','"
     ^ "+em.hunks[0].leftStart+','"
     ^ "+em.hunks[0].rightStart+','"
     ^ "+em.unified.includes('@@ -0,0 +1,1 @@'))")
    "2,1,false,true,true,2,1,0,0,1,true";
  (* Cluster 67: fsPatch apply face (local branch). *)
  check_glue "patch67 roundtrip reverse object newline git"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'patch67a',"
     ^ "webFsFiles:{'proj/a.txt':'one\\ntwo\\nthree\\n"
     ^ "four\\n','proj/b.txt':'one\\nTWO\\nthree\\n"
     ^ "four\\n'}});"
     ^ "const A='one\\ntwo\\nthree\\nfour\\n';"
     ^ "const B='one\\nTWO\\nthree\\nfour\\n';"
     ^ "const d=api.fsDiff('proj/a.txt','proj/b.txt',"
     ^ "{context:1});"
     ^ "const r=api.fsPatch('proj/a.txt',d.unified);"
     ^ "const after=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const rv=api.fsPatch('proj/a.txt',d.unified,"
     ^ "{reverse:true});"
     ^ "const back=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const obj=api.fsPatch({text:A},d).text;"
     ^ "const objRv=api.fsPatch({text:B},d,"
     ^ "{reverse:true}).text;"
     ^ "const nl1=api.fsPatch({text:'x'},"
     ^ "'--- a\\n+++ b\\n@@ -1 +1 @@\\n-x\\n"
     ^ "\\\\ No newline at end of file\\n+x\\n').text;"
     ^ "const nl2=api.fsPatch({text:'x\\n'},"
     ^ "'--- a\\n+++ b\\n@@ -1 +1 @@\\n-x\\n+x\\n"
     ^ "\\\\ No newline at end of file\\n').text;"
     ^ "const dn=api.fsDiff({text:'x'},{text:'x\\n'});"
     ^ "const nl3=api.fsPatch({text:'x'},dn.unified).text;"
     ^ "const em=api.fsPatch({text:'x\\n'},'');"
     ^ "const eq=api.fsPatch({text:A},"
     ^ "api.fsDiff({text:A},{text:A}));"
     ^ "const git=api.fsPatch({text:A},"
     ^ "'diff --git a/f b/f\\nindex 111..222 100644\\n'"
     ^ "+'--- a/f\\n+++ b/f\\n'"
     ^ "+'@@ -1,3 +1,3 @@ heading\\r\\n one\\r\\n'"
     ^ "+'-two\\r\\n+TWO\\r\\n three\\r\\n').text;"
     ^ "console.log(r.applied+','+r.hunksApplied+','"
     ^ "+r.added+','+r.removed+','+(after===B)+','"
     ^ "+(back===A)+','+(obj===B)+','+(objRv===A)+','"
     ^ "+JSON.stringify(nl1)+','+JSON.stringify(nl2)"
     ^ "+','+dn.equal+','+JSON.stringify(nl3)+','"
     ^ "+em.hunksApplied+','+JSON.stringify(em.text)"
     ^ "+','+eq.hunksApplied+','+(git===B))")
    ("true,1,1,1,true,true,true,true,\"x\\n\",\"x\","
     ^ "false,\"x\\n\",0,\"x\\n\",0,true");
  check_glue "patch67 mismatch fuzz offset caps dryrun watch"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'patch67b',"
     ^ "webFsFiles:{'a.txt':'one\\ntwo\\nthree\\n'}});"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code+':'+(e.hunkIndex??'')"
     ^ "+':'+(e.expected??'')+':'+(e.actual??'')"
     ^ "+':'+(e.line??'')}};"
     ^ "const bad='--- a\\n+++ b\\n@@ -1,3 +1,3 @@\\n'"
     ^ "+' one\\n-WRONG\\n+TWO\\n three\\n';"
     ^ "const before=api.fsReadFile('a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const ev=[];api.fsWatch(e=>ev.push(e.type+':'"
     ^ "+e.path),{storageEvents:false});"
     ^ "const mis=err(()=>api.fsPatch('a.txt',bad));"
     ^ "const unchanged=api.fsReadFile('a.txt',"
     ^ "{encoding:'utf8'}).text===before;"
     ^ "const good='--- a\\n+++ b\\n@@ -1,3 +1,3 @@\\n'"
     ^ "+' one\\n-two\\n+TWO\\n three\\n';"
     ^ "const dry=api.fsPatch('a.txt',good,"
     ^ "{dryRun:true});"
     ^ "const drySame=api.fsReadFile('a.txt',"
     ^ "{encoding:'utf8'}).text===before;"
     ^ "api.fsPatch('a.txt',good);"
     ^ "const fz='@@ -1,4 +1,4 @@\\n head\\n-two\\n'"
     ^ "+'+TWO\\n three\\n tail\\n';"
     ^ "const fzT='HEADX\\ntwo\\nthree\\nTAILY\\n';"
     ^ "const fz0=err(()=>api.fsPatch({text:fzT},fz));"
     ^ "const fz1=api.fsPatch({text:fzT},fz,"
     ^ "{fuzz:1}).text;"
     ^ "const off=api.fsPatch({text:'p1\\np2\\np3\\n'"
     ^ "+'p4\\np5\\n'+before},good).text;"
     ^ "const multi=err(()=>api.fsPatch({text:before},"
     ^ "good+'--- c\\n+++ d\\n@@ -1 +1 @@\\n-one\\n+ONE\\n'));"
     ^ "const illegal=err(()=>api.fsPatch({text:before},"
     ^ "'--- a\\n+++ b\\n@@ bogus @@\\n'));"
     ^ "const capH=err(()=>api.fsPatch({text:before},"
     ^ "good,{maxHunks:0}));"
     ^ "const capL=err(()=>api.fsPatch({text:before},"
     ^ "good,{maxLines:2}));"
     ^ "console.log(mis+','+unchanged+','"
     ^ "+JSON.stringify(dry.text)+','+drySame+','"
     ^ "+ev.join('|')+','+fz0+','"
     ^ "+JSON.stringify(fz1)+','"
     ^ "+off.startsWith('p1\\np2\\np3\\np4\\np5\\none\\nTWO')"
     ^ "+','+multi+','+illegal+','+capH+','+capL)")
    ("EINVAL:0:WRONG:two:,true,"
     ^ "\"one\\nTWO\\nthree\\n\",true,modify:a.txt,"
     ^ "EINVAL:0:head:HEADX:,"
     ^ "\"HEADX\\nTWO\\nthree\\nTAILY\\n\",true,"
     ^ "EINVAL::::8,EINVAL::::3,EINVAL::::,EINVAL::::");
  check_glue "patch67 symlink hardlink errors metadata"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'patch67c',"
     ^ "webFsFiles:{'proj/a.txt':'one\\ntwo\\n'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "api.fsSymlink('loop','proj/loop');"
     ^ "api.fsSymlink('gone.txt','proj/dangle');"
     ^ "api.fsLink('proj/a.txt','proj/hard.txt');"
     ^ "api.fsChmod('proj/a.txt',0o640);"
     ^ "api.fsChown('proj/a.txt',1000,7);"
     ^ "api.fsWriteFile('proj/bin.dat',"
     ^ "new Uint8Array([120,0,10]));"
     ^ "const p='@@ -1,2 +1,2 @@\\n one\\n-two\\n+TWO\\n';"
     ^ "const r=api.fsPatch('proj/link',p);"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const st=api.fsStat('proj/a.txt');"
     ^ "console.log(r.path+','"
     ^ "+api.fsReadFile('proj/hard.txt',"
     ^ "{encoding:'utf8'}).text.replace(/\\n/g,'|')+','"
     ^ "+st.mode.toString(8)+','+st.uid+','+st.gid+','"
     ^ "+err(()=>api.fsPatch('proj/dangle',p))+','"
     ^ "+err(()=>api.fsPatch('proj',p))+','"
     ^ "+err(()=>api.fsPatch('proj/loop',p))+','"
     ^ "+err(()=>api.fsPatch('proj/bin.dat',p))+','"
     ^ "+err(()=>api.fsPatch('nope',p))+','"
     ^ "+err(()=>api.fsPatch({text:'x\\n'},'@@ -1 +1 @@\\n'"
     ^ "+'-x\\0\\n+y\\n'))+','"
     ^ "+err(()=>api.fsPatch({text:'x\\n'},p,"
     ^ "{fuzz:4})))")
    ("proj/link,one|TWO|,640,1000,7,ENOENT,EISDIR,"
     ^ "ELOOP,EINVAL,ENOENT,EINVAL,EINVAL");
  (* Cluster 68: fsReplace search-replace face. *)
  check_glue "replace68 literal regex wholeword fn dryrun"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'rep68a',"
     ^ "webFsFiles:{'proj/a.txt':'foo bar Foo\\n"
     ^ "foobar foo\\n','proj/b.txt':'id=42 id=7\\n',"
     ^ "'notes/c.txt':'foo\\n'}});"
     ^ "const dry=api.fsReplace('foo','baz',"
     ^ "{path:'proj',dryRun:true});"
     ^ "const drySame=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const r=api.fsReplace('foo','$x',"
     ^ "{path:'proj/a.txt'});"
     ^ "const a1=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const ww=api.fsReplace('Foo','qux',"
     ^ "{path:'proj/a.txt',wholeWord:true,"
     ^ "ignoreCase:true});"
     ^ "const a2=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const rx=api.fsReplace(/id=(\\d+)/,'[$1]',"
     ^ "{path:'proj'});"
     ^ "const b1=api.fsReadFile('proj/b.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const fn=api.fsReplace('\\\\[(\\\\d+)\\\\]',"
     ^ "(m,g)=>'<'+(+g+1)+'>',"
     ^ "{path:'proj/b.txt',regex:true});"
     ^ "const b2=api.fsReadFile('proj/b.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const none=api.fsReplace('zzz','q',{});"
     ^ "console.log(dry.replacements+','"
     ^ "+dry.filesChanged+','+dry.files.length+','"
     ^ "+JSON.stringify(dry.files[0].text)+','"
     ^ "+JSON.stringify(drySame)+','+r.replacements"
     ^ "+','+JSON.stringify(a1)+','+ww.replacements"
     ^ "+','+JSON.stringify(a2)+','+rx.replacements"
     ^ "+','+JSON.stringify(b1)+','+fn.replacements"
     ^ "+','+JSON.stringify(b2)+','+none.replacements"
     ^ "+','+none.filesScanned)")
    ("3,1,1,\"baz bar Foo\\nbazbar baz\\n\","
     ^ "\"foo bar Foo\\nfoobar foo\\n\",3,"
     ^ "\"$x bar Foo\\n$xbar $x\\n\",1,"
     ^ "\"$x bar qux\\n$xbar $x\\n\",2,"
     ^ "\"[42] [7]\\n\",2,\"<43> <8>\\n\",0,3");
  check_glue "replace68 caps errors binary link hardlink"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'rep68b',"
     ^ "webFsFiles:{'proj/a.txt':'foo foo\\n',"
     ^ "'proj/b.txt':'foo\\n'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "api.fsLink('proj/a.txt','proj/hard.txt');"
     ^ "api.fsWriteFile('proj/bin.dat',"
     ^ "new Uint8Array([102,0,10]));"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const before=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const cap=err(()=>api.fsReplace('foo','x',"
     ^ "{path:'proj',maxReplacements:2}));"
     ^ "const capSame=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text===before;"
     ^ "const r=api.fsReplace('foo','bar',"
     ^ "{path:'proj'});"
     ^ "const hard=api.fsReadFile('proj/hard.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const linkT=api.fsReadFile('proj/link',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const fol=api.fsReplace('bar','baz',"
     ^ "{path:'proj/link'});"
     ^ "const a2=api.fsReadFile('proj/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "console.log(cap+','+capSame+','"
     ^ "+r.replacements+','+r.filesChanged+','"
     ^ "+r.skippedBinary+','+r.skippedLinks+','"
     ^ "+JSON.stringify(hard)+','"
     ^ "+JSON.stringify(linkT)+','+fol.replacements"
     ^ "+','+JSON.stringify(a2)+','"
     ^ "+err(()=>api.fsReplace('','x',{}))+','"
     ^ "+err(()=>api.fsReplace('(','x',"
     ^ "{regex:true}))+','"
     ^ "+err(()=>api.fsReplace('foo','x',"
     ^ "{path:'nope'}))+','"
     ^ "+err(()=>api.fsReplace('foo','a\\0b',{}))+','"
     ^ "+err(()=>api.fsReplace('foo',5,{})))")
    ("EINVAL,true,3,2,1,1,\"bar bar\\n\","
     ^ "\"bar bar\\n\",2,\"baz baz\\n\","
     ^ "EINVAL,EINVAL,ENOENT,EINVAL,EINVAL");
  check_glue "replace68 watch metadata multiline delete"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'rep68c',"
     ^ "webFsFiles:{'a.txt':'one\\ntwo\\nthree\\n',"
     ^ "'b.txt':'keep\\n'}});"
     ^ "api.fsChmod('a.txt',0o640);"
     ^ "api.fsChown('a.txt',1000,7);"
     ^ "const ev=[];api.fsWatch(e=>ev.push(e.type+':'"
     ^ "+e.path),{storageEvents:false});"
     ^ "const ml=api.fsReplace('one\\ntwo','ONE',"
     ^ "{path:'a.txt'});"
     ^ "const del=api.fsReplace('three\\n','',"
     ^ "{path:'a.txt'});"
     ^ "const same=api.fsReplace('ONE','ONE',"
     ^ "{path:'a.txt'});"
     ^ "const st=api.fsStat('a.txt');"
     ^ "console.log(ml.replacements+','"
     ^ "+del.replacements+','+same.filesChanged+','"
     ^ "+JSON.stringify(api.fsReadFile('a.txt',"
     ^ "{encoding:'utf8'}).text)+','+ev.join('|')+','"
     ^ "+st.mode.toString(8)+','+st.uid+','+st.gid)")
    "1,1,0,\"ONE\\n\",modify:a.txt|modify:a.txt,640,1000,7";
  (* Cluster 69: fsHash integrity face. *)
  check_glue "hash69 vectors encodings buffer"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'hash69a',"
     ^ "webFsFiles:{'a.txt':'abc','e.txt':'',"
     ^ "'h.txt':'hello\\n'}});"
     ^ "const a=api.fsHash('a.txt');"
     ^ "const e=api.fsHash('e.txt');"
     ^ "const h=api.fsHash({text:'hello\\n'});"
     ^ "const b64=api.fsHash('a.txt',"
     ^ "{encoding:'base64'});"
     ^ "const byt=api.fsHash({bytes:"
     ^ "new Uint8Array([97,98,99])},"
     ^ "{encoding:'bytes'});"
     ^ "console.log(a.digest+','+a.size+','"
     ^ "+a.algorithm+','+a.path+','+e.digest+','"
     ^ "+h.digest+','+b64.digest+','"
     ^ "+byt.digest.length+','+byt.digest[0]+','"
     ^ "+byt.size)")
    ("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad,3,sha256,a.txt,"
     ^ "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855,"
     ^ "5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03,"
     ^ "ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0=,32,186,3");
  check_glue "hash69 tree links hardlink binary"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'hash69b',"
     ^ "webFsFiles:{'proj/a.txt':'abc',"
     ^ "'proj/sub/b.txt':'abc'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "api.fsLink('proj/a.txt','proj/hard.txt');"
     ^ "api.fsWriteFile('proj/bin.dat',"
     ^ "new Uint8Array([0,1,2]));"
     ^ "const t=api.fsHash('proj');"
     ^ "const fol=api.fsHash('proj/link');"
     ^ "const tf=api.fsHash('proj',"
     ^ "{followSymlinks:true});"
     ^ "console.log(t.filesHashed+','"
     ^ "+t.skippedLinks+','"
     ^ "+t.files.map(f=>f.path).join('|')+','"
     ^ "+(t.files[0].digest===t.files[1].digest)+','"
     ^ "+(fol.digest===t.files[0].digest)+','"
     ^ "+tf.filesHashed+','+tf.skippedLinks)")
    ("4,1,proj/a.txt|proj/bin.dat|proj/hard.txt|proj/sub/b.txt,"
     ^ "false,true,5,0");
  check_glue "hash69 caps errors readonly"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'hash69c',"
     ^ "webFsFiles:{'a.txt':'abc','b.txt':'defg'}});"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const ev=[];api.fsWatch(e=>ev.push(e.type),"
     ^ "{storageEvents:false});"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const t=api.fsHash('',{maxFileBytes:3});"
     ^ "console.log(t.filesHashed+','"
     ^ "+t.skippedLarge+','+ev.length+','"
     ^ "+err(()=>api.fsHash('',{maxFiles:1}))+','"
     ^ "+err(()=>api.fsHash('b.txt',"
     ^ "{maxFileBytes:3}))+','"
     ^ "+err(()=>api.fsHash('nope'))+','"
     ^ "+err(()=>api.fsHash('dangle'))+','"
     ^ "+err(()=>api.fsHash('loop'))+','"
     ^ "+err(()=>api.fsHash('a.txt',"
     ^ "{algorithm:'md5'}))+','"
     ^ "+err(()=>api.fsHash('a.txt',"
     ^ "{encoding:'rot13'}))+','"
     ^ "+err(()=>api.fsHash(5)))")
    "1,1,0,EINVAL,EINVAL,ENOENT,ENOENT,ELOOP,EINVAL,EINVAL,EINVAL";
  (* Cluster 70: fsDuplicates cleanup face. *)
  check_glue "dup70 groups wasted order"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'dup70a',"
     ^ "webFsFiles:{'a.txt':'abc','sub/b.txt':'abc',"
     ^ "'c.txt':'abc','x.bin':'12345','y.bin':'12345',"
     ^ "'solo.txt':'unique','e1':'','e2':''}});"
     ^ "const d=api.fsDuplicates();"
     ^ "const d0=api.fsDuplicates('',{minSize:0});"
     ^ "console.log(d.groupCount+','+d.duplicateFiles"
     ^ "+','+d.totalWastedBytes+','+d.filesScanned+','"
     ^ "+d.groups.map(g=>g.size+':'+g.count+':'"
     ^ "+g.wastedBytes+':'+g.paths.join('|')).join(';')"
     ^ "+','+d0.groupCount)")
    ("2,5,11,8,3:3:6:a.txt|c.txt|sub/b.txt;5:2:5:x.bin|y.bin,3");
  check_glue "dup70 hardlink link follow"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'dup70b',"
     ^ "webFsFiles:{'proj/a.txt':'abc',"
     ^ "'proj/b.txt':'abc'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsLink('proj/a.txt','proj/hard.txt');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "const d=api.fsDuplicates('proj');"
     ^ "const f=api.fsDuplicates('proj',"
     ^ "{followSymlinks:true});"
     ^ "const g=d.groups[0];"
     ^ "console.log(d.groupCount+','+g.count+','"
     ^ "+g.copies+','+g.wastedBytes+','+g.hardlinkOnly"
     ^ "+','+d.skippedLinks+','+f.groups[0].count+','"
     ^ "+f.skippedLinks+','+g.digest.slice(0,12))")
    "1,3,2,3,false,1,4,0,ba7816bf8f01";
  check_glue "dup70 caps errors readonly"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'dup70c',"
     ^ "webFsFiles:{'a.txt':'abc','b.txt':'abc',"
     ^ "'big.bin':'123456','big2.bin':'123456'}});"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const ev=[];api.fsWatch(e=>ev.push(e.type),"
     ^ "{storageEvents:false});"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const d=api.fsDuplicates('',{maxFileBytes:3});"
     ^ "console.log(d.groupCount+','+d.skippedLarge+','"
     ^ "+d.skippedLinks+','+ev.length+','"
     ^ "+err(()=>api.fsDuplicates('',{maxGroups:1}))"
     ^ "+','+err(()=>api.fsDuplicates('a.txt'))+','"
     ^ "+err(()=>api.fsDuplicates('nope'))+','"
     ^ "+err(()=>api.fsDuplicates('dangle'))+','"
     ^ "+err(()=>api.fsDuplicates('loop'))+','"
     ^ "+err(()=>api.fsDuplicates('',{minSize:-1}))"
     ^ "+','+err(()=>api.fsDuplicates(5)))")
    "1,2,2,0,EINVAL,ENOTDIR,ENOENT,ENOENT,ELOOP,EINVAL,EINVAL";
  (* Cluster 71: fsTree listing face. *)
  check_glue "tree71 shape text counts"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'tree71a',"
     ^ "webFsFiles:{'proj/a.txt':'abc','proj/sub/b.txt':'12345',"
     ^ "'top.txt':'x'}});"
     ^ "api.fsMkdir('proj');"
     ^ "api.fsSymlink('a.txt','proj/link');"
     ^ "const t=api.fsTree('proj',{sizes:true});"
     ^ "console.log(t.files+','+t.dirs+','+t.symlinks+','"
     ^ "+t.totalBytes+','+t.entries.map(e=>e.depth+':'"
     ^ "+e.path+':'+e.size).join('|')+';'"
     ^ "+t.text.split('\\n').join('~'))")
    ("2,1,1,8,1:proj/a.txt:3|1:proj/link:5|1:proj/sub:0|2:proj/sub/b.txt:5;proj~  a.txt (3 B)~  link -> a.txt~  sub/~    b.txt (5 B)");
  check_glue "tree71 depth dirsOnly implicit"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'tree71b',"
     ^ "webFsFiles:{'a/b/c.txt':'zz','a/d.txt':'q',"
     ^ "'e.txt':'w'}});"
     ^ "const t0=api.fsTree('',{maxDepth:0});"
     ^ "const t1=api.fsTree('',{maxDepth:1});"
     ^ "const td=api.fsTree('',{dirsOnly:true});"
     ^ "console.log(t0.entries.length+','+t0.text+','"
     ^ "+t1.entries.map(e=>e.path+(e.implicit?'!':'')).join('|')"
     ^ "+','+td.entries.map(e=>e.path).join('|')+','"
     ^ "+td.files+','+td.totalBytes)")
    "0,.,a!|e.txt,a|a/b,0,4";
  check_glue "tree71 caps errors readonly"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'tree71c',"
     ^ "webFsFiles:{'a.txt':'abc','b.txt':'de'}});"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const ev=[];api.fsWatch(e=>ev.push(e.type),"
     ^ "{storageEvents:false});"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const t=api.fsTree();"
     ^ "console.log(t.entries.length+','+ev.length+','"
     ^ "+err(()=>api.fsTree('',{maxEntries:2}))+','"
     ^ "+err(()=>api.fsTree('a.txt'))+','"
     ^ "+err(()=>api.fsTree('nope'))+','"
     ^ "+err(()=>api.fsTree('dangle'))+','"
     ^ "+err(()=>api.fsTree('loop'))+','"
     ^ "+err(()=>api.fsTree('',{maxDepth:-1}))+','"
     ^ "+err(()=>api.fsTree(5)))")
    "4,0,EINVAL,ENOTDIR,ENOENT,ENOENT,ELOOP,EINVAL,EINVAL";
  (* Cluster 72: fsCompare directory face. *)
  check_glue "cmp72 shape content kind target"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'cmp72a',"
     ^ "webFsFiles:{'l/same.txt':'abc','l/diff.txt':'abc',"
     ^ "'l/only.txt':'x','l/sub/f.txt':'q','l/kind':'k',"
     ^ "'r/same.txt':'abc','r/diff.txt':'abd','r/extra.txt':'yy',"
     ^ "'r/sub/f.txt':'q','r/kind/inner.txt':'k'}});"
     ^ "api.fsMkdir('l');api.fsMkdir('r');"
     ^ "api.fsSymlink('same.txt','l/link');"
     ^ "api.fsSymlink('diff.txt','r/link');"
     ^ "const c=api.fsCompare('l','r',{includeSame:true});"
     ^ "console.log(c.equal+','+c.same+','"
     ^ "+c.samePaths.join('|')+';'"
     ^ "+c.onlyLeft.map(e=>e.path+':'+e.kind).join('|')+';'"
     ^ "+c.onlyRight.map(e=>e.path+':'+e.kind).join('|')+';'"
     ^ "+c.different.map(e=>e.path+':'+e.reason).join('|'))")
    ("false,3,same.txt|sub|sub/f.txt;"
     ^ "only.txt:file;extra.txt:file|kind/inner.txt:file;"
     ^ "diff.txt:content|kind:kind|link:target");
  check_glue "cmp72 implicit linkroot hardlink equal"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'cmp72b',"
     ^ "webFsFiles:{'l/a/b.txt':'zz','r/a/b.txt':'zz'}});"
     ^ "api.fsMkdir('l/a',{recursive:true});"
     ^ "api.fsLink('l/a/b.txt','l/a/hard.txt');"
     ^ "api.fsWriteFile('r/a/hard.txt','zz');"
     ^ "api.fsSymlink('l','lroot');"
     ^ "const c=api.fsCompare('lroot','r');"
     ^ "const e=api.fsCompare('l','l');"
     ^ "console.log(c.equal+','+c.same+','+e.equal+','"
     ^ "+e.same+','+(c.samePaths===undefined))")
    "true,3,true,3,true";
  check_glue "cmp72 caps errors readonly"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'cmp72c',"
     ^ "webFsFiles:{'l/a.txt':'abc','r/a.txt':'abc'}});"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const ev=[];api.fsWatch(e=>ev.push(e.type),"
     ^ "{storageEvents:false});"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const c=api.fsCompare('l','r');"
     ^ "console.log(c.equal+','+ev.length+','"
     ^ "+err(()=>api.fsCompare('l','r',{maxEntries:0}))+','"
     ^ "+err(()=>api.fsCompare('l','r',{maxFileBytes:2}))+','"
     ^ "+err(()=>api.fsCompare('l/a.txt','r'))+','"
     ^ "+err(()=>api.fsCompare('nope','r'))+','"
     ^ "+err(()=>api.fsCompare('dangle','r'))+','"
     ^ "+err(()=>api.fsCompare('loop','r'))+','"
     ^ "+err(()=>api.fsCompare('l','r',{maxEntries:-1}))+','"
     ^ "+err(()=>api.fsCompare(5,'r')))")
    "true,0,EINVAL,EINVAL,ENOTDIR,ENOENT,ENOENT,ELOOP,EINVAL,EINVAL";
  (* Cluster 73: fsMirror sync face. *)
  check_glue "mir73 basic deleteExtra idempotent"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'mir73a',"
     ^ "webFsFiles:{'s/same.txt':'abc','s/diff.txt':'new',"
     ^ "'s/sub/f.txt':'q','d/same.txt':'abc',"
     ^ "'d/diff.txt':'old','d/extra.txt':'yy'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('same.txt','s/link');"
     ^ "const m=api.fsMirror('s','d');"
     ^ "const kept=api.fsExists('d/extra.txt');"
     ^ "const m2=api.fsMirror('s','d',{deleteExtra:true});"
     ^ "const m3=api.fsMirror('s','d',{deleteExtra:true});"
     ^ "const c=api.fsCompare('s','d');"
     ^ "console.log(m.created.join('|')+';'"
     ^ "+m.updated.join('|')+';'+m.keptExtra.join('|')+';'"
     ^ "+kept+','+m2.deleted.join('|')+','"
     ^ "+api.fsExists('d/extra.txt')+','"
     ^ "+(m3.created.length+m3.updated.length"
     ^ "+m3.deleted.length)+','+c.equal+','"
     ^ "+api.fsReadlink('d/link')+','"
     ^ "+api.fsReadFile('d/diff.txt',{encoding:'utf8'}).text)")
    ("link|sub|sub/f.txt;diff.txt;extra.txt;"
     ^ "true,extra.txt,false,0,true,same.txt,new");
  check_glue "mir73 dryRun kind absent dst"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'mir73b',"
     ^ "webFsFiles:{'s/a.txt':'aa','s/kind/inner.txt':'k',"
     ^ "'d/a.txt':'zz','d/kind':'file'}});"
     ^ "api.fsMkdir('s');api.fsMkdir('d');"
     ^ "const ev=[];api.fsWatch(e=>ev.push(e.type),"
     ^ "{storageEvents:false});"
     ^ "const dry=api.fsMirror('s','d',{dryRun:true});"
     ^ "const untouched=api.fsReadFile('d/a.txt',{encoding:'utf8'}).text"
     ^ "+','+api.fsReadFile('d/kind',{encoding:'utf8'}).text+','+ev.length;"
     ^ "const m=api.fsMirror('s','new/deep');"
     ^ "const m2=api.fsMirror('s','d');"
     ^ "console.log(dry.dryRun+','+dry.updated.join('|')"
     ^ "+';'+untouched+';'+m.created.join('|')+';'"
     ^ "+api.fsCompare('s','new/deep').equal+','"
     ^ "+api.fsCompare('s','d').equal+','"
     ^ "+m2.updated.join('|'))")
    ("true,a.txt|kind;zz,file,0;"
     ^ "a.txt|kind|kind/inner.txt;true,true,a.txt|kind");
  check_glue "mir73 caps errors overlap"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'mir73c',"
     ^ "webFsFiles:{'s/a.txt':'abc','d/a.txt':'xyz'}});"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsMirror('s','d',"
     ^ "{maxEntries:0}))+','"
     ^ "+err(()=>api.fsMirror('s','d',{maxFileBytes:2}))"
     ^ "+','+api.fsReadFile('d/a.txt',{encoding:'utf8'}).text+','"
     ^ "+err(()=>api.fsMirror('s','s'))+','"
     ^ "+err(()=>api.fsMirror('s','s/inner'))+','"
     ^ "+err(()=>api.fsMirror('s/a.txt','d'))+','"
     ^ "+err(()=>api.fsMirror('s','d/a.txt'))+','"
     ^ "+err(()=>api.fsMirror('nope','d'))+','"
     ^ "+err(()=>api.fsMirror('dangle','d'))+','"
     ^ "+err(()=>api.fsMirror('loop','d'))+','"
     ^ "+err(()=>api.fsMirror('s','d',{maxEntries:-1}))"
     ^ "+','+err(()=>api.fsMirror(5,'d')))")
    ("EINVAL,EINVAL,xyz,EINVAL,EINVAL,ENOTDIR,ENOTDIR,"
     ^ "ENOENT,ENOENT,ELOOP,EINVAL,EINVAL");
  (* Cluster 74: fsManifest/fsVerifyManifest. *)
  check_glue "man74 basic digest verify drift"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'man74a',"
     ^ "webFsFiles:{'s/a.txt':'abc','s/sub/f.txt':'q',"
     ^ "'t/a.txt':'abc','t/sub/f.txt':'q'}});"
     ^ "api.fsMkdir('s');api.fsMkdir('t');"
     ^ "api.fsSymlink('a.txt','s/link');"
     ^ "api.fsSymlink('a.txt','t/link');"
     ^ "const m=api.fsManifest('s');"
     ^ "const m2=api.fsManifest('t');"
     ^ "const kinds=m.entries.map(e=>e.path+':'+e.kind)"
     ^ ".join('|');"
     ^ "const ok=api.fsVerifyManifest('s',m);"
     ^ "api.fsWriteFile('s/a.txt','abd');"
     ^ "api.fsWriteFile('s/new.txt','n');"
     ^ "api.fsRemove('s/sub/f.txt');"
     ^ "const v=api.fsVerifyManifest('s',m);"
     ^ "console.log(kinds+';'+m.files+','+m.dirs+','"
     ^ "+m.symlinks+','+m.totalBytes+','"
     ^ "+(m.digest===m2.digest)+','+ok.ok+';'"
     ^ "+v.ok+','+v.missing.join('|')+','"
     ^ "+v.extra.join('|')+','"
     ^ "+v.changed.map(c=>c.path+':'+c.reason)"
     ^ ".join('|'))")
    (".:dir|a.txt:file|link:symlink|sub:dir|"
     ^ "sub/f.txt:file;2,2,1,4,true,true;"
     ^ "false,sub|sub/f.txt,new.txt,a.txt:content");
  check_glue "man74 metadata json symlink implicit"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'man74b',"
     ^ "webFsFiles:{'s/deep/f.txt':'xy'}});"
     ^ "const m=api.fsManifest('s');"
     ^ "const deep=m.entries.find(e=>e.path==='deep');"
     ^ "api.fsChmod('s/deep/f.txt',0o600);"
     ^ "const v=api.fsVerifyManifest('s',"
     ^ "JSON.stringify(m));"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('deep/f.txt','s/ln');"
     ^ "const m2=api.fsManifest('s');"
     ^ "const ln=m2.entries.find(e=>e.path==='ln');"
     ^ "console.log(deep.kind+','+deep.mode+','"
     ^ "+v.ok+','+v.changed.map(c=>c.path+':'"
     ^ "+c.reason).join('|')+','+ln.kind+','"
     ^ "+ln.target+','+(m.digest!==m2.digest))")
    "dir,null,false,deep/f.txt:metadata,symlink,deep/f.txt,true";
  check_glue "man74 caps errors malformed"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'man74c',"
     ^ "webFsFiles:{'s/a.txt':'abc'}});"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const m=api.fsManifest('s');"
     ^ "console.log(err(()=>api.fsManifest('s',"
     ^ "{maxEntries:1}))+','"
     ^ "+err(()=>api.fsManifest('s',"
     ^ "{maxFileBytes:2}))+','"
     ^ "+err(()=>api.fsManifest('s/a.txt'))+','"
     ^ "+err(()=>api.fsManifest('nope'))+','"
     ^ "+err(()=>api.fsManifest('dangle'))+','"
     ^ "+err(()=>api.fsManifest('loop'))+','"
     ^ "+err(()=>api.fsManifest(5))+','"
     ^ "+err(()=>api.fsVerifyManifest('s','{bad'))+','"
     ^ "+err(()=>api.fsVerifyManifest('s',{}))+','"
     ^ "+err(()=>api.fsVerifyManifest('s',"
     ^ "{entries:[{path:'../x',kind:'file',"
     ^ "digest:'00'}]}))+','"
     ^ "+err(()=>api.fsVerifyManifest('s',"
     ^ "{entries:[{path:'a.txt',kind:'file'}]}))+','"
     ^ "+api.fsVerifyManifest('s',m).ok)")
    ("EINVAL,EINVAL,ENOTDIR,ENOENT,ENOENT,ELOOP,"
     ^ "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,true");
  (* Cluster 75: fsSnapshot/fsRestoreSnapshot. *)
  check_glue "snap75 roundtrip json binary symlink"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'snap75a',"
     ^ "webFsFiles:{'s/a.txt':'abc','s/sub/f.txt':'q'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin',new Uint8Array([0,255,10]));"
     ^ "api.fsChmod('s/a.txt',0o640);"
     ^ "api.fsSymlink('a.txt','s/link');"
     ^ "const snap=api.fsSnapshot('s');"
     ^ "const json=JSON.stringify(snap);"
     ^ "const r=api.fsRestoreSnapshot('t',json);"
     ^ "const bin=[...api.fsReadFile('t/bin').bytes]"
     ^ ".join('-');"
     ^ "const cmp=api.fsCompare('s','t');"
     ^ "console.log(snap.version+','+snap.files+','"
     ^ "+snap.symlinks+','+snap.totalBytes+','"
     ^ "+(snap.digest===api.fsManifest('s').digest)"
     ^ "+','+r.created.join('|')+','+bin+','"
     ^ "+api.fsReadlink('t/link')+','"
     ^ "+api.fsStat('t/a.txt').mode.toString(8)+','"
     ^ "+cmp.equal+','"
     ^ "+api.fsVerifyManifest('t',snap).ok)")
    ("1,3,1,7,true,a.txt|bin|link|sub|sub/f.txt,"
     ^ "0-255-10,a.txt,640,true,true");
  check_glue "snap75 overwrite dryrun tamper"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'snap75b',"
     ^ "webFsFiles:{'s/a.txt':'abc'}});"
     ^ "const snap=api.fsSnapshot('s');"
     ^ "api.fsRestoreSnapshot('t',snap);"
     ^ "api.fsWriteFile('t/a.txt','xyz');"
     ^ "api.fsWriteFile('t/extra.txt','e');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const refused=err(()=>"
     ^ "api.fsRestoreSnapshot('t',snap));"
     ^ "const kept=api.fsReadFile('t/a.txt',"
     ^ "{encoding:'utf8'}).text;"
     ^ "const dry=api.fsRestoreSnapshot('t',snap,"
     ^ "{dryRun:true,deleteExtra:true});"
     ^ "const still=api.fsExists('t/extra.txt');"
     ^ "const r=api.fsRestoreSnapshot('t',snap,"
     ^ "{overwrite:true,deleteExtra:true});"
     ^ "const bad=JSON.parse(JSON.stringify(snap));"
     ^ "bad.entries.find(e=>e.path==='a.txt')"
     ^ ".content='AAAA';"
     ^ "const tamper=err(()=>api.fsRestoreSnapshot("
     ^ "'u',bad));"
     ^ "console.log(refused+','+kept+','"
     ^ "+dry.updated.join('|')+','+dry.deleted"
     ^ ".join('|')+','+still+','"
     ^ "+api.fsReadFile('t/a.txt',"
     ^ "{encoding:'utf8'}).text+','"
     ^ "+api.fsExists('t/extra.txt')+','"
     ^ "+r.deleted.join('|')+','+tamper+','"
     ^ "+api.fsExists('u'))")
    ("EEXIST,xyz,a.txt,extra.txt,true,abc,false,"
     ^ "extra.txt,EINVAL,false");
  check_glue "snap75 caps errors malformed"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'snap75c',"
     ^ "webFsFiles:{'s/a.txt':'abc'}});"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const snap=api.fsSnapshot('s');"
     ^ "const esc=JSON.parse(JSON.stringify(snap));"
     ^ "esc.entries.push({path:'../x',kind:'dir'});"
     ^ "const b64=JSON.parse(JSON.stringify(snap));"
     ^ "b64.entries.find(e=>e.path==='a.txt')"
     ^ ".content='!!!';"
     ^ "console.log(err(()=>api.fsSnapshot('s',"
     ^ "{maxEntries:1}))+','"
     ^ "+err(()=>api.fsSnapshot('s',"
     ^ "{maxTotalBytes:2}))+','"
     ^ "+err(()=>api.fsSnapshot('s/a.txt'))+','"
     ^ "+err(()=>api.fsSnapshot('nope'))+','"
     ^ "+err(()=>api.fsSnapshot('dangle'))+','"
     ^ "+err(()=>api.fsSnapshot('loop'))+','"
     ^ "+err(()=>api.fsRestoreSnapshot('t','{bad'))"
     ^ "+','+err(()=>api.fsRestoreSnapshot('t',"
     ^ "{version:2,entries:[]}))+','"
     ^ "+err(()=>api.fsRestoreSnapshot('t',esc))"
     ^ "+','+err(()=>api.fsRestoreSnapshot('t',b64))"
     ^ "+','+api.fsExists('t'))")
    ("EINVAL,EINVAL,ENOTDIR,ENOENT,ENOENT,ELOOP,"
     ^ "EINVAL,EINVAL,EINVAL,EINVAL,false");
  (* Cluster 76: fsFind criteria face. *)
  check_glue "find76 criteria and sort"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'find76a',"
     ^ "webFsFiles:{'s/a.txt':'abc','s/b.log':'12345',"
     ^ "'s/sub/c.txt':'x'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/sub/big.bin',"
     ^ "new Uint8Array(10));"
     ^ "api.fsSymlink('a.txt','s/link');"
     ^ "const paths=(r)=>r.entries.map(e=>e.path)"
     ^ ".join('|');"
     ^ "console.log(paths(api.fsFind('s',"
     ^ "{type:'file',extension:'txt'}))+','"
     ^ "+paths(api.fsFind('s',{minSize:4}))+','"
     ^ "+paths(api.fsFind('s',{name:'*.log'}))+','"
     ^ "+paths(api.fsFind('s',{pattern:'sub/'}))+','"
     ^ "+paths(api.fsFind('s',{type:'file',"
     ^ "sort:'size'}))+','"
     ^ "+api.fsFind('s').scanned+','"
     ^ "+api.fsFind('s').totalBytes)")
    ("s/a.txt|s/sub/c.txt,s/b.log|s/link|s/sub/big.bin,"
     ^ "s/b.log,s/sub/big.bin|s/sub/c.txt,"
     ^ "s/sub/big.bin|s/b.log|s/a.txt|s/sub/c.txt,6,19");
  check_glue "find76 time type depth sort"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'find76b',"
     ^ "webFsFiles:{'s/a.txt':'abc','s/b.log':'12345',"
     ^ "'s/sub/c.txt':'x'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('a.txt','s/link');"
     ^ "api.fsUtimes('s/a.txt',1000);"
     ^ "api.fsUtimes('s/b.log',3000);"
     ^ "api.fsUtimes('s/sub/c.txt',2000);"
     ^ "const paths=(r)=>r.entries.map(e=>e.path)"
     ^ ".join('|');"
     ^ "console.log(paths(api.fsFind('s',"
     ^ "{modifiedAfter:1500,modifiedBefore:2500}))+','"
     ^ "+paths(api.fsFind('s',{type:'dir'}))+','"
     ^ "+paths(api.fsFind('s',{type:'symlink'}))+','"
     ^ "+paths(api.fsFind('s',{maxDepth:1}))+','"
     ^ "+paths(api.fsFind('s',{type:'file',"
     ^ "sort:'mtime'}))+','"
     ^ "+api.fsFind('s',{maxDepth:0}).scanned+','"
     ^ "+api.fsFind('s',{name:'A.TXT',"
     ^ "ignoreCase:true}).matches)")
    ("s/sub/c.txt,s/sub,s/link,"
     ^ "s/a.txt|s/b.log|s/link|s/sub,"
     ^ "s/b.log|s/sub/c.txt|s/a.txt,0,1");
  check_glue "find76 caps errors root"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'find76c',"
     ^ "webFsFiles:{'s/a.txt':'abc','s/b.log':'12345'}});"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsFind('s',"
     ^ "{maxMatches:1}))+','"
     ^ "+err(()=>api.fsFind('s',{maxEntries:1}))+','"
     ^ "+err(()=>api.fsFind('s',{type:'fifo'}))+','"
     ^ "+err(()=>api.fsFind('s',{sort:'bogus'}))+','"
     ^ "+err(()=>api.fsFind('s',{pattern:'(',"
     ^ "regex:true}))+','"
     ^ "+err(()=>api.fsFind('s',{minSize:5,"
     ^ "maxSize:2}))+','"
     ^ "+err(()=>api.fsFind('s/a.txt'))+','"
     ^ "+err(()=>api.fsFind('nope'))+','"
     ^ "+err(()=>api.fsFind('dangle'))+','"
     ^ "+err(()=>api.fsFind('loop'))+','"
     ^ "+api.fsFind('s',{extension:'.txt'}).matches)")
    ("EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,"
     ^ "ENOTDIR,ENOENT,ENOENT,ELOOP,1");
  (* Cluster 77: fsHead/fsTail text face. *)
  check_glue "head77 lines numbers text"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'head77a',"
     ^ "webFsFiles:{'s/log.txt':'one\\ntwo\\nthree\\nfour\\n',"
     ^ "'s/noeol.txt':'a\\nb','s/empty.txt':''}});"
     ^ "const h=api.fsHead('s/log.txt',{lines:2});"
     ^ "const t=api.fsTail('s/log.txt',{lines:2});"
     ^ "const all=api.fsTail('s/log.txt');"
     ^ "const noeol=api.fsTail('s/noeol.txt',{lines:1});"
     ^ "const empty=api.fsHead('s/empty.txt');"
     ^ "const zero=api.fsTail('s/log.txt',{lines:0});"
     ^ "console.log(h.fromLine+','+h.toLine+','"
     ^ "+h.totalLines+','+h.truncated+','"
     ^ "+JSON.stringify(h.text)+','"
     ^ "+t.fromLine+','+t.toLine+','+t.truncated+','"
     ^ "+JSON.stringify(t.text)+','"
     ^ "+t.lines.map(l=>l.number+':'+l.text).join('|')+','"
     ^ "+all.lines.length+','+all.truncated+','"
     ^ "+JSON.stringify(noeol.text)+','+noeol.totalLines+','"
     ^ "+empty.totalLines+','+empty.fromLine+','"
     ^ "+JSON.stringify(empty.text)+','"
     ^ "+zero.lines.length+','+zero.truncated+','"
     ^ "+zero.fromLine)")
    ("1,2,4,true,\"one\\ntwo\\n\",3,4,true,"
     ^ "\"three\\nfour\\n\",3:three|4:four,4,false,"
     ^ "\"b\",2,0,null,\"\",0,true,null");
  check_glue "head77 byte mode binary"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'head77b',"
     ^ "webFsFiles:{'s/a.txt':'abcdef'}});"
     ^ "api.fsWriteFile('s/bin.dat',"
     ^ "new Uint8Array([0,1,2,3,255]));"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('a.txt','s/link');"
     ^ "const h=api.fsHead('s/a.txt',{bytes:2});"
     ^ "const t=api.fsTail('s/link',{bytes:2});"
     ^ "const bin=api.fsTail('s/bin.dat',{bytes:2});"
     ^ "const whole=api.fsHead('s/a.txt',{bytes:99});"
     ^ "console.log(h.offset+','+h.text+','"
     ^ "+h.truncated+','+t.offset+','+t.text+','"
     ^ "+t.truncated+','+bin.offset+','"
     ^ "+Array.from(bin.bytes).join('-')+','"
     ^ "+whole.bytes.length+','+whole.truncated)")
    "0,ab,true,4,ef,true,3,3-255,6,false";
  check_glue "head77 caps errors root"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'head77c',"
     ^ "webFsFiles:{'s/a.txt':'one\\ntwo\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',"
     ^ "new Uint8Array([65,0,66]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsHead('s/a.txt',"
     ^ "{lines:5,maxLines:2}))+','"
     ^ "+err(()=>api.fsHead('s/a.txt',{maxBytes:2}))+','"
     ^ "+err(()=>api.fsHead('s/a.txt',"
     ^ "{lines:1,bytes:1}))+','"
     ^ "+err(()=>api.fsHead('s/a.txt',{lines:-1}))+','"
     ^ "+err(()=>api.fsTail('s/bin.dat'))+','"
     ^ "+err(()=>api.fsHead('s'))+','"
     ^ "+err(()=>api.fsHead('nope'))+','"
     ^ "+err(()=>api.fsTail('dangle'))+','"
     ^ "+err(()=>api.fsTail('loop'))+','"
     ^ "+api.fsTail('s/a.txt',{lines:1}).text.trim())")
    ("EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,"
     ^ "EISDIR,ENOENT,ENOENT,ELOOP,two");
  (* Cluster 78: fsReadJson/fsWriteJson config face. *)
  check_glue "json78 roundtrip indent reviver replacer"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'json78a',"
     ^ "webFsFiles:{'cfg/app.json':'{\"name\":\"x\","
     ^ "\"n\":2}'}});"
     ^ "const r=api.fsReadJson('cfg/app.json',"
     ^ "{reviver:(k,v)=>k==='n'?v*10:v});"
     ^ "const w=api.fsWriteJson('cfg/out.json',"
     ^ "{a:1,list:[true,null]},"
     ^ "{replacer:(k,v)=>k==='a'?v+1:v});"
     ^ "const w2=api.fsWriteJson('cfg/min.json',"
     ^ "[1,2],{indent:0,newline:false});"
     ^ "const back=api.fsReadJson('cfg/out.json');"
     ^ "console.log(r.value.name+','+r.value.n+','"
     ^ "+r.size+','+w.created+','+w.size+','"
     ^ "+JSON.stringify(w.text)+','"
     ^ "+back.value.a+','+back.value.list.length+','"
     ^ "+JSON.stringify(api.fsReadFile('cfg/min.json',"
     ^ "{encoding:'utf8'}).text)+','+w2.size)")
    ("x,20,18,true,49,"
     ^ "\"{\\n  \\\"a\\\": 2,\\n  \\\"list\\\": [\\n"
     ^ "    true,\\n    null\\n  ]\\n}\\n\",2,2,"
     ^ "\"[1,2]\",5");
  check_glue "json78 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'json78b',"
     ^ "webFsFiles:{'s/cfg.json':"
     ^ "'{\"v\":1}','keep.txt':'k'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('cfg.json','s/link.json');"
     ^ "api.fsLink('s/cfg.json','s/hard.json');"
     ^ "api.fsChmod('s/cfg.json',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteJson('s/link.json',{v:2});"
     ^ "const w2=api.fsWriteJson('new/deep/cfg.json',"
     ^ "{ok:true},{createParents:true});"
     ^ "console.log(w.created+','"
     ^ "+api.fsReadJson('s/cfg.json').value.v+','"
     ^ "+api.fsReadJson('s/hard.json').value.v+','"
     ^ "+api.fsStat('s/cfg.json').mode.toString(8)+','"
     ^ "+w2.created+','"
     ^ "+api.fsReadJson('new/deep/cfg.json').value.ok"
     ^ "+','+seen.join('|'))")
    "false,2,2,640,true,true,modify:s/cfg.json|modify:s/hard.json|create:new|create:new/deep|create:new/deep/cfg.json";
  check_glue "json78 invalid circular caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'json78c',"
     ^ "webFsFiles:{'s/ok.json':'{\"v\":1}',"
     ^ "'s/bad.json':'{oops','s/empty.json':'  '}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',"
     ^ "new Uint8Array([123,0,125]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const circ={};circ.self=circ;"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadJson('s/bad.json'))"
     ^ "+','+err(()=>api.fsReadJson('s/empty.json'))"
     ^ "+','+err(()=>api.fsReadJson('s/bin.dat'))"
     ^ "+','+err(()=>api.fsReadJson('s/ok.json',"
     ^ "{maxBytes:2}))"
     ^ "+','+err(()=>api.fsReadJson('s/ok.json',"
     ^ "{reviver:1}))"
     ^ "+','+err(()=>api.fsWriteJson('s/ok.json',circ))"
     ^ "+','+err(()=>api.fsWriteJson('s/ok.json',"
     ^ "undefined))"
     ^ "+','+err(()=>api.fsWriteJson('s/ok.json',"
     ^ "{big:'xxxxxxxxxx'},{maxBytes:4}))"
     ^ "+','+err(()=>api.fsWriteJson('s/ok.json',{},"
     ^ "{indent:99}))"
     ^ "+','+api.fsReadJson('s/ok.json').value.v+','"
     ^ "+err(()=>api.fsReadJson('s'))+','"
     ^ "+err(()=>api.fsReadJson('nope'))+','"
     ^ "+err(()=>api.fsReadJson('dangle'))+','"
     ^ "+err(()=>api.fsReadJson('loop')))")
    ("EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,"
     ^ "EINVAL,EINVAL,EINVAL,EINVAL,1,"
     ^ "EISDIR,ENOENT,ENOENT,ELOOP");
  (* Cluster 79: fsReadLines/fsWriteLines line-list face. *)
  check_glue "lines79 read crlf bom skip trim write"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'lines79a',"
     ^ "webFsFiles:{'s/list.txt':"
     ^ "String.fromCharCode(0xfeff)"
     ^ "+'one\\r\\ntwo\\rthree\\n\\n  four  \\n',"
     ^ "'s/empty.txt':''}});"
     ^ "const r=api.fsReadLines('s/list.txt');"
     ^ "const f=api.fsReadLines('s/list.txt',"
     ^ "{skipEmpty:true,trim:true});"
     ^ "const w=api.fsWriteLines('s/out.txt',['a','b']);"
     ^ "const w2=api.fsWriteLines('s/none.txt',[]);"
     ^ "console.log(r.totalLines+','+r.lines.length+','"
     ^ "+r.endsWithNewline+','+r.lines[0]+','"
     ^ "+JSON.stringify(r.lines[3])+','"
     ^ "+f.lines.join('|')+','+f.totalLines+','"
     ^ "+w.created+','+w.count+','"
     ^ "+JSON.stringify(w.text)+','+w.size+','"
     ^ "+api.fsReadLines('s/out.txt').lines.join('|')"
     ^ "+','+w2.size+','"
     ^ "+api.fsReadLines('s/empty.txt').totalLines+','"
     ^ "+api.fsReadLines('s/empty.txt')"
     ^ ".endsWithNewline)")
    ("5,5,true,one,\"\",one|two|three|four,5,"
     ^ "true,2,\"a\\nb\\n\",4,a|b,0,0,false");
  check_glue "lines79 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'lines79b',"
     ^ "webFsFiles:{'s/list.txt':'x\\n','keep.txt':'k'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('list.txt','s/link.txt');"
     ^ "api.fsLink('s/list.txt','s/hard.txt');"
     ^ "api.fsChmod('s/list.txt',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteLines('s/link.txt',['y','z'],"
     ^ "{newline:false});"
     ^ "const w2=api.fsWriteLines('new/deep/list.txt',"
     ^ "['ok'],{createParents:true});"
     ^ "console.log(w.created+','"
     ^ "+api.fsReadLines('s/list.txt').lines.join('|')"
     ^ "+','+api.fsReadLines('s/hard.txt')"
     ^ ".endsWithNewline+','"
     ^ "+api.fsStat('s/list.txt').mode.toString(8)+','"
     ^ "+w2.created+','"
     ^ "+api.fsReadLines('new/deep/list.txt')"
     ^ ".lines[0]+','+seen.join('|'))")
    "false,y|z,false,640,true,ok,modify:s/list.txt|modify:s/hard.txt|create:new|create:new/deep|create:new/deep/list.txt";
  check_glue "lines79 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'lines79c',"
     ^ "webFsFiles:{'s/ok.txt':'a\\nb\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',"
     ^ "new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsWriteLines('s/ok.txt',"
     ^ "['a\\nb']))+','"
     ^ "+err(()=>api.fsWriteLines('s/ok.txt','nope'))"
     ^ "+','+err(()=>api.fsWriteLines('s/ok.txt',[1]))"
     ^ "+','+err(()=>api.fsWriteLines('s/ok.txt',"
     ^ "['a','b'],{maxLines:1}))+','"
     ^ "+err(()=>api.fsWriteLines('s/ok.txt',"
     ^ "['abcdef'],{maxBytes:2}))+','"
     ^ "+err(()=>api.fsReadLines('s/ok.txt',"
     ^ "{maxLines:1}))+','"
     ^ "+err(()=>api.fsReadLines('s/ok.txt',"
     ^ "{maxBytes:2}))+','"
     ^ "+err(()=>api.fsReadLines('s/bin.dat'))+','"
     ^ "+api.fsReadLines('s/ok.txt').lines.join('|')"
     ^ "+','+err(()=>api.fsReadLines('s'))+','"
     ^ "+err(()=>api.fsReadLines('nope'))+','"
     ^ "+err(()=>api.fsReadLines('dangle'))+','"
     ^ "+err(()=>api.fsReadLines('loop')))")
    ("EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,"
     ^ "EINVAL,EINVAL,EINVAL,a|b,"
     ^ "EISDIR,ENOENT,ENOENT,ELOOP");
  (* Cluster 80: fsReadCsv/fsWriteCsv CSV table face. *)
  check_glue "csv80 read quoted header write roundtrip"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'csv80a',"
     ^ "webFsFiles:{'s/t.csv':"
     ^ "String.fromCharCode(0xfeff)"
     ^ "+'name,note,count\\r\\n'"
     ^ "+'\"a,b\",\"say \"\"hi\"\"\\nline2\",3\\r\\n'"
     ^ "+'plain, x ,4\\n','s/empty.csv':''}});"
     ^ "const r=api.fsReadCsv('s/t.csv',{header:true});"
     ^ "const p=api.fsReadCsv('s/t.csv');"
     ^ "const w=api.fsWriteCsv('s/out.csv',"
     ^ "[['a,b','q\"q',''],['multi\\nline','','']"
     ^ ",[1,true,null]]);"
     ^ "const back=api.fsReadCsv('s/out.csv');"
     ^ "const w2=api.fsWriteCsv('s/semi.csv',"
     ^ "[['a;b','c,d']],{delimiter:';',lineEnding:'\\n'});"
     ^ "const semi=api.fsReadCsv('s/semi.csv',"
     ^ "{delimiter:';'});"
     ^ "console.log(r.header.join('|')+','+r.totalRows"
     ^ "+','+r.rows[0].name+','"
     ^ "+JSON.stringify(r.rows[0].note)+','"
     ^ "+r.rows[1].note+','+p.header+','+p.rows.length"
     ^ "+','+p.rows[0].join('|')+','+w.created+','"
     ^ "+w.count+','+JSON.stringify(w.text)+','"
     ^ "+JSON.stringify(back.rows)+','"
     ^ "+JSON.stringify(w2.text)+','"
     ^ "+semi.rows[0].join('|')+','"
     ^ "+api.fsReadCsv('s/empty.csv').totalRows+','"
     ^ "+api.fsReadCsv('s/empty.csv',{header:true})"
     ^ ".header)")
    ("name|note|count,2,a,b,"
     ^ "\"say \\\"hi\\\"\\nline2\", x ,null,3,"
     ^ "name|note|count,true,3,"
     ^ "\"\\\"a,b\\\",\\\"q\\\"\\\"q\\\",\\r\\n"
     ^ "\\\"multi\\nline\\\",,\\r\\n1,true,\\r\\n\","
     ^ "[[\"a,b\",\"q\\\"q\",\"\"],"
     ^ "[\"multi\\nline\",\"\",\"\"],"
     ^ "[\"1\",\"true\",\"\"]],"
     ^ "\"\\\"a;b\\\";c,d\\n\",a;b|c,d,0,null");
  check_glue "csv80 symlink hardlink parents mode header"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'csv80b',"
     ^ "webFsFiles:{'s/t.csv':'a,b\\n1,2\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('t.csv','s/link.csv');"
     ^ "api.fsLink('s/t.csv','s/hard.csv');"
     ^ "api.fsChmod('s/t.csv',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteCsv('s/link.csv',"
     ^ "[{a:'x,y',b:2},{a:'z'}],{header:true});"
     ^ "const w2=api.fsWriteCsv('new/deep/t.csv',"
     ^ "[{a:1,b:2}],{header:['a','b'],"
     ^ "createParents:true});"
     ^ "console.log(w.created+','+w.header.join('|')"
     ^ "+','+JSON.stringify(w.text)+','"
     ^ "+api.fsReadCsv('s/t.csv',{header:true})"
     ^ ".rows[0].a+','"
     ^ "+api.fsReadCsv('s/hard.csv',{header:true})"
     ^ ".rows[1].b+','"
     ^ "+api.fsStat('s/t.csv').mode.toString(8)+','"
     ^ "+w2.created+','"
     ^ "+api.fsReadCsv('new/deep/t.csv',{header:true})"
     ^ ".rows[0].b+','+seen.join('|'))")
    ("false,a|b,"
     ^ "\"a,b\\r\\n\\\"x,y\\\",2\\r\\nz,\\r\\n\",x,y,,"
     ^ "640,true,2,"
     ^ "modify:s/t.csv|modify:s/hard.csv"
     ^ "|create:new|create:new/deep"
     ^ "|create:new/deep/t.csv");
  check_glue "csv80 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'csv80c',"
     ^ "webFsFiles:{'s/ok.csv':'a,b\\n1,2\\n',"
     ^ "'s/bad.csv':'\"unterminated',"
     ^ "'s/rag.csv':'a,b\\n1\\n',"
     ^ "'s/dup.csv':'a,a\\n1,2\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',"
     ^ "new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadCsv('s/bad.csv'))"
     ^ "+','+err(()=>api.fsReadCsv('s/rag.csv'))+','"
     ^ "+err(()=>api.fsReadCsv('s/dup.csv',"
     ^ "{header:true}))+','"
     ^ "+err(()=>api.fsReadCsv('s/ok.csv',"
     ^ "{delimiter:'\"'}))+','"
     ^ "+err(()=>api.fsWriteCsv('s/ok.csv',"
     ^ "[['a'],['b','c']]))+','"
     ^ "+err(()=>api.fsWriteCsv('s/ok.csv',"
     ^ "[{a:1,c:2}],{header:['a','b']}))+','"
     ^ "+err(()=>api.fsWriteCsv('s/ok.csv',[[undefined]]))"
     ^ "+','+err(()=>api.fsWriteCsv('s/ok.csv','nope'))"
     ^ "+','+err(()=>api.fsWriteCsv('s/ok.csv',"
     ^ "[['a'],['b']],{maxRows:1}))+','"
     ^ "+err(()=>api.fsReadCsv('s/ok.csv',{maxRows:1}))"
     ^ "+','+err(()=>api.fsReadCsv('s/ok.csv',"
     ^ "{maxBytes:2}))+','"
     ^ "+err(()=>api.fsReadCsv('s/bin.dat'))+','"
     ^ "+api.fsReadCsv('s/ok.csv').rows[1].join('|')"
     ^ "+','+err(()=>api.fsReadCsv('s'))+','"
     ^ "+err(()=>api.fsReadCsv('nope'))+','"
     ^ "+err(()=>api.fsReadCsv('dangle'))+','"
     ^ "+err(()=>api.fsReadCsv('loop')))")
    ("EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,"
     ^ "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,"
     ^ "EINVAL,EINVAL,1|2,"
     ^ "EISDIR,ENOENT,ENOENT,ELOOP");
  (* Cluster 81: fsReadIni/fsWriteIni INI config face. *)
  check_glue "ini81 read sections global quoted write roundtrip"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'ini81a',"
     ^ "webFsFiles:{'s/app.ini':"
     ^ "String.fromCharCode(0xfeff)"
     ^ "+'; comment\\ntitle = My App\\nflag\\n'"
     ^ "+'[server]\\nhost=example.test\\n'"
     ^ "+'port: 8080\\nnote=\"a;b #c\"\\nempty=\\n'"
     ^ "+'[server]\\ndebug=true\\n'"
     ^ "+'[ui]\\ntheme = dark ; kept\\n'}});"
     ^ "const r=api.fsReadIni('s/app.ini');"
     ^ "const w=api.fsWriteIni('s/out.ini',"
     ^ "{global:{title:' x ',n:2},"
     ^ "sections:{s:{a:';semi',b:true,c:null}}});"
     ^ "const back=api.fsReadIni('s/out.ini');"
     ^ "console.log(r.global.title+','+r.global.flag"
     ^ "+','+r.sectionNames.join('|')+','+r.keyCount"
     ^ "+','+r.sections.server.host+','"
     ^ "+r.sections.server.port+','"
     ^ "+r.sections.server.note+','"
     ^ "+JSON.stringify(r.sections.server.empty)+','"
     ^ "+r.sections.server.debug+','"
     ^ "+r.sections.ui.theme+','+w.created+','"
     ^ "+w.sectionCount+','+w.keyCount+','"
     ^ "+JSON.stringify(w.text)+','"
     ^ "+JSON.stringify(back.global.title)+','"
     ^ "+back.sections.s.a+','+back.sections.s.b)")
    ("My App,true,server|ui,8,example.test,8080,"
     ^ "a;b #c,\"\",true,dark ; kept,true,1,5,"
     ^ "\"title=\\\" x \\\"\\nn=2\\n\\n[s]\\n"
     ^ "a=\\\";semi\\\"\\nb=true\\nc=\\n\","
     ^ "\" x \",;semi,true");
  check_glue "ini81 symlink hardlink parents mode nested"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'ini81b',"
     ^ "webFsFiles:{'s/app.ini':'[a]\\nx=1\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.ini','s/link.ini');"
     ^ "api.fsLink('s/app.ini','s/hard.ini');"
     ^ "api.fsChmod('s/app.ini',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteIni('s/link.ini',"
     ^ "{title:'t',a:{x:'y z'}});"
     ^ "const w2=api.fsWriteIni('new/deep/app.ini',"
     ^ "{s:{k:'v'}},{createParents:true});"
     ^ "console.log(w.created+','"
     ^ "+JSON.stringify(w.text)+','"
     ^ "+api.fsReadIni('s/app.ini').sections.a.x+','"
     ^ "+api.fsReadIni('s/hard.ini').global.title+','"
     ^ "+api.fsStat('s/app.ini').mode.toString(8)+','"
     ^ "+w2.created+','"
     ^ "+api.fsReadIni('new/deep/app.ini')"
     ^ ".sections.s.k+','+seen.join('|'))")
    ("false,\"title=t\\n\\n[a]\\nx=y z\\n\",y z,t,640,"
     ^ "true,v,modify:s/app.ini|modify:s/hard.ini"
     ^ "|create:new|create:new/deep"
     ^ "|create:new/deep/app.ini");
  check_glue "ini81 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'ini81c',"
     ^ "webFsFiles:{'s/ok.ini':'[a]\\nx=1\\n',"
     ^ "'s/dup.ini':'[a]\\nx=1\\nx=2\\n',"
     ^ "'s/bad.ini':'[a\\nx=1\\n',"
     ^ "'s/quote.ini':'x=\"unterminated\\n',"
     ^ "'s/key.ini':'=v\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',"
     ^ "new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadIni('s/dup.ini'))"
     ^ "+','+api.fsReadIni('s/dup.ini',"
     ^ "{duplicate:'last'}).sections.a.x+','"
     ^ "+err(()=>api.fsReadIni('s/bad.ini'))+','"
     ^ "+err(()=>api.fsReadIni('s/quote.ini'))+','"
     ^ "+err(()=>api.fsReadIni('s/key.ini'))+','"
     ^ "+err(()=>api.fsWriteIni('s/ok.ini',"
     ^ "{a:{x:'bad\\nline'}}))+','"
     ^ "+err(()=>api.fsWriteIni('s/ok.ini',"
     ^ "{sections:{'bad]':{x:1}}}))+','"
     ^ "+err(()=>api.fsWriteIni('s/ok.ini',"
     ^ "{global:{},extra:1}))+','"
     ^ "+err(()=>api.fsWriteIni('s/ok.ini',"
     ^ "{a:{x:undefined}}))+','"
     ^ "+err(()=>api.fsReadIni('s/ok.ini',"
     ^ "{maxKeys:0}))+','"
     ^ "+err(()=>api.fsReadIni('s/ok.ini',"
     ^ "{maxBytes:2}))+','"
     ^ "+err(()=>api.fsReadIni('s/bin.dat'))+','"
     ^ "+api.fsReadIni('s/ok.ini').sections.a.x+','"
     ^ "+err(()=>api.fsReadIni('s'))+','"
     ^ "+err(()=>api.fsReadIni('nope'))+','"
     ^ "+err(()=>api.fsReadIni('dangle'))+','"
     ^ "+err(()=>api.fsReadIni('loop')))")
    ("EINVAL,2,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,"
     ^ "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,"
     ^ "EISDIR,ENOENT,ENOENT,ELOOP");
  (* Cluster 82: fsReadEnv/fsWriteEnv dotenv face. *)
  check_glue "env82 read export quotes comment expand roundtrip"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'env82a',"
     ^ "webFsFiles:{'s/.env':"
     ^ "String.fromCharCode(0xfeff)"
     ^ "+'# comment\\nexport HOST=example.test\\n'"
     ^ "+'PORT=8080 # dev\\n'"
     ^ "+'URL=https://${HOST}:${PORT}/x\\n'"
     ^ "+'PLAIN=a#b\\n'"
     ^ "+\"SINGLE='a $HOST \\\\n'\\n\""
     ^ "+'DOUBLE=\"a\\\\nb $HOST\"\\n'"
     ^ "+'EMPTY=\\nBARE\\n'"
     ^ "+'MULTI=\"one\\ntwo\"\\n'}});"
     ^ "const r=api.fsReadEnv('s/.env');"
     ^ "const x=api.fsReadEnv('s/.env',{expand:true});"
     ^ "const w=api.fsWriteEnv('s/out.env',"
     ^ "{A:' x #y',B:'a$b',C:'line1\\nline2',"
     ^ "D:2,E:null,F:'plain'});"
     ^ "const back=api.fsReadEnv('s/out.env',"
     ^ "{expand:true});"
     ^ "console.log(r.keys.join('|')+','+r.keyCount"
     ^ "+','+r.values.HOST+','+r.values.PORT"
     ^ "+','+r.values.URL+','+x.values.URL"
     ^ "+','+r.values.PLAIN+','+r.values.SINGLE"
     ^ "+','+JSON.stringify(x.values.DOUBLE)"
     ^ "+','+JSON.stringify(r.values.EMPTY)"
     ^ "+','+JSON.stringify(r.values.BARE)"
     ^ "+','+JSON.stringify(r.values.MULTI)"
     ^ "+','+w.created+','+w.keyCount+','"
     ^ "+JSON.stringify(w.text)+','"
     ^ "+JSON.stringify(back.values.A)+','"
     ^ "+back.values.B+','"
     ^ "+JSON.stringify(back.values.C)+','"
     ^ "+back.values.D+','"
     ^ "+JSON.stringify(back.values.E))")
    ("HOST|PORT|URL|PLAIN|SINGLE|DOUBLE|EMPTY|BARE"
     ^ "|MULTI,9,example.test,8080,"
     ^ "https://${HOST}:${PORT}/x,"
     ^ "https://example.test:8080/x,a#b,a $HOST \\n,"
     ^ "\"a\\nb example.test\",\"\",\"\","
     ^ "\"one\\ntwo\",true,6,"
     ^ "\"A=\\\" x #y\\\"\\nB=\\\"a\\\\$b\\\"\\n"
     ^ "C=\\\"line1\\\\nline2\\\"\\nD=2\\nE=\\n"
     ^ "F=plain\\n\",\" x #y\",a$b,"
     ^ "\"line1\\nline2\",2,\"\"");
  check_glue "env82 symlink hardlink parents mode sort quote"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'env82b',"
     ^ "webFsFiles:{'s/app.env':'A=1\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.env','s/link.env');"
     ^ "api.fsLink('s/app.env','s/hard.env');"
     ^ "api.fsChmod('s/app.env',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteEnv('s/link.env',"
     ^ "{B:'y z',A:'x'},{sort:true,quote:'always'});"
     ^ "const w2=api.fsWriteEnv('new/deep/app.env',"
     ^ "{K:'v'},{createParents:true});"
     ^ "console.log(w.created+','"
     ^ "+JSON.stringify(w.text)+','"
     ^ "+api.fsReadEnv('s/app.env').values.A+','"
     ^ "+api.fsReadEnv('s/hard.env').values.B+','"
     ^ "+api.fsStat('s/app.env').mode.toString(8)+','"
     ^ "+w2.created+','"
     ^ "+api.fsReadEnv('new/deep/app.env')"
     ^ ".values.K+','+seen.join('|'))")
    ("false,\"A=\\\"x\\\"\\nB=\\\"y z\\\"\\n\",x,y z,640,"
     ^ "true,v,modify:s/app.env|modify:s/hard.env"
     ^ "|create:new|create:new/deep"
     ^ "|create:new/deep/app.env");
  check_glue "env82 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'env82c',"
     ^ "webFsFiles:{'s/ok.env':'A=1\\n',"
     ^ "'s/dup.env':'A=1\\nA=2\\n',"
     ^ "'s/bad.env':'1A=x\\n',"
     ^ "'s/quote.env':'A=\"unterminated\\n',"
     ^ "'s/junk.env':'A=\"x\" junk\\n',"
     ^ "'s/esc.env':'A=\"\\\\q\"\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',"
     ^ "new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadEnv('s/dup.env'))"
     ^ "+','+api.fsReadEnv('s/dup.env',"
     ^ "{duplicate:'last'}).values.A+','"
     ^ "+err(()=>api.fsReadEnv('s/bad.env'))+','"
     ^ "+err(()=>api.fsReadEnv('s/quote.env'))+','"
     ^ "+err(()=>api.fsReadEnv('s/junk.env'))+','"
     ^ "+err(()=>api.fsReadEnv('s/esc.env'))+','"
     ^ "+err(()=>api.fsWriteEnv('s/ok.env',"
     ^ "{'1A':1}))+','"
     ^ "+err(()=>api.fsWriteEnv('s/ok.env',"
     ^ "{A:'a b'},{quote:'never'}))+','"
     ^ "+err(()=>api.fsWriteEnv('s/ok.env',"
     ^ "{A:undefined}))+','"
     ^ "+err(()=>api.fsReadEnv('s/ok.env',"
     ^ "{maxKeys:0}))+','"
     ^ "+err(()=>api.fsReadEnv('s/ok.env',"
     ^ "{maxBytes:2}))+','"
     ^ "+err(()=>api.fsReadEnv('s/bin.dat'))+','"
     ^ "+api.fsReadEnv('s/ok.env').values.A+','"
     ^ "+err(()=>api.fsReadEnv('s'))+','"
     ^ "+err(()=>api.fsReadEnv('nope'))+','"
     ^ "+err(()=>api.fsReadEnv('dangle'))+','"
     ^ "+err(()=>api.fsReadEnv('loop')))")
    ("EINVAL,2,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,"
     ^ "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,"
     ^ "EISDIR,ENOENT,ENOENT,ELOOP");
  (* Cluster 83: fsReadNdjson/fsWriteNdjson/
     fsAppendNdjson NDJSON record face. *)
  check_glue "ndjson83 read bom blank crlf reviver write append"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'nd83a',"
     ^ "webFsFiles:{'s/log.ndjson':"
     ^ "String.fromCharCode(0xfeff)"
     ^ "+'{\\\"id\\\":1,\\\"msg\\\":\\\"a\\\\nb\\\"}\\r\\n'"
     ^ "+'\\n  [1,2]  \\n\\\"x\\\"\\r42'}});"
     ^ "const r=api.fsReadNdjson('s/log.ndjson');"
     ^ "const x=api.fsReadNdjson('s/log.ndjson',"
     ^ "{reviver:(k,v)=>k==='id'?v+10:v});"
     ^ "const w=api.fsWriteNdjson('s/out.ndjson',"
     ^ "[{a:'x\\ny'},null,true,2.5]);"
     ^ "const ap=api.fsAppendNdjson('s/out.ndjson',"
     ^ "[{b:1}]);"
     ^ "const back=api.fsReadNdjson('s/out.ndjson');"
     ^ "const w2=api.fsWriteNdjson('s/nonl.ndjson',"
     ^ "[{c:1},{c:2}],{newline:false});"
     ^ "const ap2=api.fsAppendNdjson('s/nonl.ndjson',"
     ^ "[{c:3}]);"
     ^ "const raw=api.fsReadFile('s/nonl.ndjson',"
     ^ "{encoding:'utf8'}).text;"
     ^ "console.log(r.recordCount+','+r.totalLines"
     ^ "+','+r.skippedEmpty+','+r.records[0].id+','"
     ^ "+JSON.stringify(r.records[0].msg)+','"
     ^ "+r.records[1].join('-')+','+r.records[2]"
     ^ "+','+r.records[3]+','+x.records[0].id+','"
     ^ "+w.created+','+w.recordCount+','"
     ^ "+JSON.stringify(w.text)+','+ap.created+','"
     ^ "+ap.recordCount+','+back.recordCount+','"
     ^ "+back.records[4].b+','"
     ^ "+JSON.stringify(w2.text)+','"
     ^ "+JSON.stringify(ap2.text)+','"
     ^ "+JSON.stringify(raw))")
    ("4,5,1,1,\"a\\nb\",1-2,x,42,11,true,4,"
     ^ "\"{\\\"a\\\":\\\"x\\\\ny\\\"}\\nnull\\ntrue\\n2.5\\n\","
     ^ "false,1,5,1,\"{\\\"c\\\":1}\\n{\\\"c\\\":2}\","
     ^ "\"\\n{\\\"c\\\":3}\\n\","
     ^ "\"{\\\"c\\\":1}\\n{\\\"c\\\":2}\\n{\\\"c\\\":3}\\n\"");
  check_glue "ndjson83 symlink hardlink parents mode append"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'nd83b',"
     ^ "webFsFiles:{'s/app.ndjson':'{\\\"A\\\":1}\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.ndjson','s/link.ndjson');"
     ^ "api.fsLink('s/app.ndjson','s/hard.ndjson');"
     ^ "api.fsChmod('s/app.ndjson',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteNdjson('s/link.ndjson',"
     ^ "[{B:'y'}]);"
     ^ "const ap=api.fsAppendNdjson("
     ^ "'new/deep/log.ndjson',[{K:'v'}],"
     ^ "{createParents:true});"
     ^ "const ap0=api.fsAppendNdjson("
     ^ "'new/deep/log.ndjson',[]);"
     ^ "console.log(w.created+','"
     ^ "+api.fsReadNdjson('s/app.ndjson')"
     ^ ".records[0].B+','"
     ^ "+api.fsReadNdjson('s/hard.ndjson')"
     ^ ".records[0].B+','"
     ^ "+api.fsStat('s/app.ndjson').mode.toString(8)"
     ^ "+','+ap.created+','+ap.recordCount+','"
     ^ "+api.fsReadNdjson('new/deep/log.ndjson')"
     ^ ".records[0].K+','+ap0.created+','"
     ^ "+ap0.recordCount+','+seen.join('|'))")
    ("false,y,y,640,true,1,v,false,0,"
     ^ "modify:s/app.ndjson|modify:s/hard.ndjson"
     ^ "|create:new|create:new/deep"
     ^ "|create:new/deep/log.ndjson"
     ^ "|modify:new/deep/log.ndjson");
  check_glue "ndjson83 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'nd83c',"
     ^ "webFsFiles:{'s/ok.ndjson':'{\\\"a\\\":1}\\n',"
     ^ "'s/bad.ndjson':'{\\\"a\\\":1}\\n{bad}\\n',"
     ^ "'s/blank.ndjson':"
     ^ "'{\\\"a\\\":1}\\n\\n{\\\"b\\\":2}\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',"
     ^ "new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const circ={};circ.self=circ;"
     ^ "const err=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}"
     ^ "catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadNdjson("
     ^ "'s/bad.ndjson'))+','"
     ^ "+err(()=>api.fsReadNdjson('s/blank.ndjson',"
     ^ "{skipEmpty:false}))+','"
     ^ "+api.fsReadNdjson('s/blank.ndjson')"
     ^ ".recordCount+','"
     ^ "+api.fsReadNdjson('s/blank.ndjson')"
     ^ ".skippedEmpty+','"
     ^ "+err(()=>api.fsWriteNdjson('s/ok.ndjson',"
     ^ "[undefined]))+','"
     ^ "+err(()=>api.fsWriteNdjson('s/ok.ndjson',"
     ^ "[{a:1n}]))+','"
     ^ "+err(()=>api.fsWriteNdjson('s/ok.ndjson',"
     ^ "[circ]))+','"
     ^ "+err(()=>api.fsWriteNdjson('s/ok.ndjson',"
     ^ "{}))+','"
     ^ "+err(()=>api.fsAppendNdjson('s/ok.ndjson',"
     ^ "[undefined]))+','"
     ^ "+err(()=>api.fsAppendNdjson('s/bin.dat',"
     ^ "[{a:1}]))+','"
     ^ "+err(()=>api.fsAppendNdjson('s/ok.ndjson',"
     ^ "[{b:2}],{maxBytes:10}))+','"
     ^ "+err(()=>api.fsReadNdjson('s/ok.ndjson',"
     ^ "{maxRecords:0}))+','"
     ^ "+err(()=>api.fsReadNdjson('s/ok.ndjson',"
     ^ "{maxBytes:2}))+','"
     ^ "+err(()=>api.fsReadNdjson('s/ok.ndjson',"
     ^ "{reviver:1}))+','"
     ^ "+err(()=>api.fsReadNdjson('s/bin.dat'))+','"
     ^ "+api.fsReadNdjson('s/ok.ndjson')"
     ^ ".records[0].a+','"
     ^ "+err(()=>api.fsReadNdjson('s'))+','"
     ^ "+err(()=>api.fsReadNdjson('nope'))+','"
     ^ "+err(()=>api.fsReadNdjson('dangle'))+','"
     ^ "+err(()=>api.fsReadNdjson('loop')))")
    ("EINVAL:2,EINVAL,2,1,EINVAL,EINVAL,EINVAL,"
     ^ "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,"
     ^ "EINVAL,EINVAL,1,EISDIR,ENOENT,ENOENT,ELOOP");
  (* Cluster 84: fsReadToml/fsWriteToml TOML
     config face. *)
  check_glue "toml84 read tables dotted arrays inline write"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'tm84a',webFsFiles:{'s/app.toml':String.fromCharCode(0xfeff)+'# c\\ntitle = \"App #1\"\\ncount = 0x10\\nratio = 1.5e2\\nok = true\\nwhen = 2026-12-28T10:00:00Z\\nday = 2026-12-28\\ntags = [\"a\", \\'b\\', 3, # comment\\n 4,]\\npoint = {x = 1, y = 2}\\nowner.name = \"Tom\"\\nowner.age = 3\\n[server]\\nhost = \"example.test\"\\nport = 8080\\n[server.tls]\\nenabled = false\\n[[items]]\\nname = \"one\"\\n[[items]]\\nname = \"two\"\\nval = 2\\nnote = \"\"\"\\nline1\\nline2\"\"\"\\n'}});"
     ^ "const r=api.fsReadToml('s/app.toml');"
     ^ "const v=r.value;"
     ^ "const w=api.fsWriteToml('s/out.toml',{name:'x\\ny',n:2,f:2.5,arr:[1,'a'],srv:{host:'h',opts:{tls:true}},empty:{},objs:[{a:1},{a:2}]});"
     ^ "const back=api.fsReadToml('s/out.toml').value;"
     ^ "console.log(v.title+','+v.count+','+v.ratio+','+v.ok+','+v.when+','+v.day+','+v.tags.join('-')+','+v.point.x+'/'+v.point.y+','+v.owner.name+'/'+v.owner.age+','+v.server.host+'/'+v.server.port+'/'+v.server.tls.enabled+','+v.items.length+'/'+v.items[0].name+'/'+v.items[1].name+'/'+v.items[1].val+','+JSON.stringify(v.items[1].note)+','+r.keyCount+','+w.created+','+JSON.stringify(w.text)+','+back.srv.opts.tls+','+back.objs[1].a+','+Object.keys(back.empty).length+','+JSON.stringify(back.name))")
    "App #1,16,150,true,2026-12-28T10:00:00Z,2026-12-28,a-b-3-4,1/2,Tom/3,example.test/8080/false,2/one/two/2,\"line1\\nline2\",19,true,\"name = \\\"x\\\\ny\\\"\\nn = 2\\nf = 2.5\\narr = [1, \\\"a\\\"]\\nobjs = [{a = 1}, {a = 2}]\\n[srv]\\nhost = \\\"h\\\"\\n[srv.opts]\\ntls = true\\n[empty]\\n\",true,2,0,\"x\\ny\"";
  check_glue "toml84 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'tm84b',webFsFiles:{'s/app.toml':'A = 1\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.toml','s/link.toml');"
     ^ "api.fsLink('s/app.toml','s/hard.toml');"
     ^ "api.fsChmod('s/app.toml',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteToml('s/link.toml',{B:'y',cfg:{z:2}});"
     ^ "const w2=api.fsWriteToml('new/deep/cfg.toml',{K:'v'},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadToml('s/app.toml').value.B+','+api.fsReadToml('s/hard.toml').value.cfg.z+','+api.fsStat('s/app.toml').mode.toString(8)+','+w2.created+','+api.fsReadToml('new/deep/cfg.toml').value.K+','+seen.join('|'))")
    "false,y,2,640,true,v,modify:s/app.toml|modify:s/hard.toml|create:new|create:new/deep|create:new/deep/cfg.toml";
  check_glue "toml84 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'tm84c',webFsFiles:{'s/ok.toml':'a = 1\\n','s/dup.toml':'a = 1\\na = 2\\n','s/duptab.toml':'[t]\\nx = 1\\n[t]\\ny = 2\\n','s/conf.toml':'a = 1\\n[a]\\nb = 2\\n','s/bad.toml':'a = 01\\n','s/unterm.toml':'a = \"x\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const circ={};circ.self=circ;"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadToml('s/dup.toml'))+','+err(()=>api.fsReadToml('s/duptab.toml'))+','+err(()=>api.fsReadToml('s/conf.toml'))+','+err(()=>api.fsReadToml('s/bad.toml'))+','+err(()=>api.fsReadToml('s/unterm.toml'))+','+err(()=>api.fsWriteToml('s/ok.toml',{a:null}))+','+err(()=>api.fsWriteToml('s/ok.toml',{a:1n}))+','+err(()=>api.fsWriteToml('s/ok.toml',circ))+','+err(()=>api.fsWriteToml('s/ok.toml',[1]))+','+err(()=>api.fsReadToml('s/ok.toml',{maxKeys:0}))+','+err(()=>api.fsReadToml('s/ok.toml',{maxBytes:2}))+','+err(()=>api.fsReadToml('s/bin.dat'))+','+api.fsReadToml('s/ok.toml').value.a+','+err(()=>api.fsReadToml('s'))+','+err(()=>api.fsReadToml('nope'))+','+err(()=>api.fsReadToml('dangle'))+','+err(()=>api.fsReadToml('loop')))")
    "EINVAL:2,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 85: fsReadBase64/fsWriteBase64 +
     fsReadHex/fsWriteHex binary encoding face. *)
  check_glue "enc85 binary roundtrip wrap urlsafe hex"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'en85a',webFsFiles:{'s/empty.bin':''}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/a.bin',new Uint8Array([0,1,2,253,254,255,104,105]));"
     ^ "const b=api.fsReadBase64('s/a.bin');"
     ^ "const bw=api.fsReadBase64('s/a.bin',{wrap:8});"
     ^ "const h=api.fsReadHex('s/a.bin',{uppercase:true,wrap:4});"
     ^ "const w1=api.fsWriteBase64('s/b.bin',' AAEC\\n/f7/ aGk= ');"
     ^ "const w2=api.fsWriteBase64('s/c.bin','AAEC_f7_aGk',{urlSafe:true});"
     ^ "const w3=api.fsWriteHex('s/d.bin','0X000102FdFeFf6869');"
     ^ "const join=(p)=>[...api.fsReadFile(p).bytes].join('-');"
     ^ "console.log(b.text+','+JSON.stringify(bw.text)+','+JSON.stringify(h.text)+','+w1.created+'/'+w1.text+','+join('s/b.bin')+','+join('s/c.bin')+','+w3.text+'/'+join('s/d.bin')+','+JSON.stringify(api.fsReadBase64('s/empty.bin').text)+','+api.fsWriteHex('s/e.bin',' 0x ').size+','+api.fsReadHex('s/a.bin').text)")
    "AAEC/f7/aGk=,\"AAEC/f7/\\naGk=\\n\",\"0001\\n02FD\\nFEFF\\n6869\\n\",true/AAEC/f7/aGk=,0-1-2-253-254-255-104-105,0-1-2-253-254-255-104-105,000102fdfeff6869/0-1-2-253-254-255-104-105,\"\",0,000102fdfeff6869";
  check_glue "enc85 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'en85b',webFsFiles:{'s/a.bin':'hi'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('a.bin','s/link.bin');"
     ^ "api.fsLink('s/a.bin','s/hard.bin');"
     ^ "api.fsChmod('s/a.bin',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteBase64('s/link.bin','AAEC');"
     ^ "const w2=api.fsWriteHex('new/deep/x.bin','ff00',{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadHex('s/a.bin').text+','+api.fsReadBase64('s/hard.bin').text+','+api.fsStat('s/a.bin').mode.toString(8)+','+w2.created+','+api.fsReadHex('new/deep/x.bin').text+','+seen.join('|'))")
    "false,000102,AAEC,640,true,ff00,modify:s/a.bin|modify:s/hard.bin|create:new|create:new/deep|create:new/deep/x.bin";
  check_glue "enc85 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'en85c',webFsFiles:{'s/ok.bin':'hi'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errP=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.position}};"
     ^ "console.log(errP(()=>api.fsWriteBase64('s/ok.bin','AA*C'))+','+err(()=>api.fsWriteBase64('s/ok.bin','AAEC/f7/aGk'))+','+err(()=>api.fsWriteBase64('s/ok.bin','AB=='))+','+errP(()=>api.fsWriteBase64('s/ok.bin','AAEC_f7='))+','+err(()=>api.fsWriteBase64('s/ok.bin','AB+-',{urlSafe:true}))+','+err(()=>api.fsWriteBase64('s/ok.bin','A==='))+','+err(()=>api.fsWriteBase64('s/ok.bin',42))+','+err(()=>api.fsWriteHex('s/ok.bin','abc'))+','+errP(()=>api.fsWriteHex('s/ok.bin','0g'))+','+err(()=>api.fsReadBase64('s/ok.bin',{maxBytes:1}))+','+err(()=>api.fsWriteHex('s/ok.bin','aabbcc',{maxBytes:2}))+','+err(()=>api.fsReadBase64('s/ok.bin',{wrap:6}))+','+err(()=>api.fsReadHex('s/ok.bin',{wrap:3}))+','+api.fsReadFile('s/ok.bin',{encoding:'utf8'}).text+','+err(()=>api.fsReadHex('s'))+','+err(()=>api.fsReadBase64('nope'))+','+err(()=>api.fsReadHex('dangle'))+','+err(()=>api.fsReadBase64('loop')))")
    "EINVAL:2,EINVAL,EINVAL,EINVAL:4,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,hi,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 86: fsReadYaml/fsWriteYaml YAML
     config face. *)
  check_glue "yaml86 read anchors merge block flow write"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ym86a',webFsFiles:{'s/app.yaml':String.fromCharCode(0xfeff)+'---\\n# c\\ntitle: App #1\\ncount: 0x10\\nratio: 1.5e2\\nok: true\\nnothing: ~\\nwhen: 2026-12-28\\ntags: [a, \\'b\\', 3]\\npoint: {x: 1, y: 2}\\nbase: &base\\n  host: example.test\\n  port: 8080\\nserver:\\n  <<: *base\\n  port: 9090\\nitems:\\n  - name: one\\n  - name: two\\n    val: 2\\nnote: |\\n  line1\\n  line2\\nfold: >-\\n  a b\\n  c\\nquoted: \"x\\\\ny\"\\nsingle: \\'it\\'\\'s\\'\\nanchored: &n 42\\nagain: *n\\n'}});"
     ^ "const r=api.fsReadYaml('s/app.yaml');"
     ^ "const v=r.value;"
     ^ "const w=api.fsWriteYaml('s/out.yaml',{name:'x\\ny',n:2,f:2.5,arr:[1,'a'],srv:{host:'h',opts:{tls:true}},empty:{},objs:[{a:1},{a:2}],nothing:null,plain:'yes'});"
     ^ "const back=api.fsReadYaml('s/out.yaml').value;"
     ^ "console.log(v.title+','+v.count+','+v.ratio+','+v.ok+','+v.nothing+','+v.when+','+v.tags.join('-')+','+v.point.x+'/'+v.point.y+','+v.server.host+'/'+v.server.port+','+v.items.length+'/'+v.items[0].name+'/'+v.items[1].name+'/'+v.items[1].val+','+JSON.stringify(v.note)+','+JSON.stringify(v.fold)+','+JSON.stringify(v.quoted)+','+v.single+','+v.again+','+r.keyCount+','+w.created+'/'+w.keyCount+','+JSON.stringify(w.text)+','+back.srv.opts.tls+','+back.objs[1].a+','+Object.keys(back.empty).length+','+JSON.stringify(back.name)+','+back.plain+','+back.nothing)")
    "App,16,150,true,null,2026-12-28,a-b-3,1/2,example.test/9090,2/one/two/2,\"line1\\nline2\\n\",\"a b c\",\"x\\ny\",it's,42,26,true/14,\"name: \\\"x\\\\ny\\\"\\nn: 2\\nf: 2.5\\narr:\\n  - 1\\n  - a\\nsrv:\\n  host: h\\n  opts:\\n    tls: true\\nempty: {}\\nobjs:\\n  - a: 1\\n  - a: 2\\nnothing: null\\nplain: \\\"yes\\\"\\n\",true,2,0,\"x\\ny\",yes,null";
  check_glue "yaml86 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ym86b',webFsFiles:{'s/app.yaml':'A: 1\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.yaml','s/link.yaml');"
     ^ "api.fsLink('s/app.yaml','s/hard.yaml');"
     ^ "api.fsChmod('s/app.yaml',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteYaml('s/link.yaml',{B:'y',cfg:{z:2}});"
     ^ "const w2=api.fsWriteYaml('new/deep/cfg.yaml',{K:'v'},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadYaml('s/app.yaml').value.B+','+api.fsReadYaml('s/hard.yaml').value.cfg.z+','+api.fsStat('s/app.yaml').mode.toString(8)+','+w2.created+','+api.fsReadYaml('new/deep/cfg.yaml').value.K+','+seen.join('|'))")
    "false,y,2,640,true,v,modify:s/app.yaml|modify:s/hard.yaml|create:new|create:new/deep|create:new/deep/cfg.yaml";
  check_glue "yaml86 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ym86c',webFsFiles:{'s/ok.yaml':'a: 1\\n','s/dup.yaml':'a: 1\\na: 2\\n','s/tab.yaml':'a:\\n\\tb: 2\\n','s/alias.yaml':'a: *nope\\n','s/tag.yaml':'a: !!binary xyz\\n','s/multi.yaml':'a: 1\\n---\\nb: 2\\n','s/complex.yaml':'? [a, b]\\n: 1\\n','s/unterm.yaml':'a: \"x\\n','s/badindent.yaml':'a:\\n  b: 1\\n c: 2\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const circ={};circ.self=circ;"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadYaml('s/dup.yaml'))+','+err(()=>api.fsReadYaml('s/tab.yaml'))+','+err(()=>api.fsReadYaml('s/alias.yaml'))+','+err(()=>api.fsReadYaml('s/tag.yaml'))+','+err(()=>api.fsReadYaml('s/multi.yaml'))+','+err(()=>api.fsReadYaml('s/complex.yaml'))+','+err(()=>api.fsReadYaml('s/unterm.yaml'))+','+err(()=>api.fsReadYaml('s/badindent.yaml'))+','+err(()=>api.fsWriteYaml('s/ok.yaml',circ))+','+err(()=>api.fsWriteYaml('s/ok.yaml',{a:1n}))+','+err(()=>api.fsWriteYaml('s/ok.yaml',{a:undefined}))+','+err(()=>api.fsWriteYaml('s/ok.yaml',{a:new Date(0)}))+','+err(()=>api.fsWriteYaml('s/ok.yaml',{a:1},{indent:0}))+','+err(()=>api.fsReadYaml('s/ok.yaml',{maxKeys:0}))+','+err(()=>api.fsReadYaml('s/ok.yaml',{maxBytes:2}))+','+err(()=>api.fsReadYaml('s/bin.dat'))+','+api.fsReadYaml('s/ok.yaml').value.a+','+err(()=>api.fsReadYaml('s'))+','+err(()=>api.fsReadYaml('nope'))+','+err(()=>api.fsReadYaml('dangle'))+','+err(()=>api.fsReadYaml('loop')))")
    "EINVAL:2,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 87: fsReadXml/fsWriteXml XML
     config face. *)
  check_glue "xml87 read attrs repeated cdata entities write"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'xml87a',webFsFiles:{'s/app.xml':String.fromCharCode(0xfeff)+'<?xml version=\"1.0\" encoding=\"UTF-8\"?>\\n<!-- c --><?pi data?>\\n<cfg ver=\"1\" name=\"a&amp;b\"><host>example.test</host><port>8080</port><item>one</item><item id=\"2\">two</item><empty/><note><![CDATA[x < y & z]]></note><esc>&lt;tag&gt; &#65;&#x42; &quot;q&quot; &apos;s&apos;</esc><mix>pre <b>bold</b> post</mix><ns:item xmlns:ns=\"urn:x\">nsv</ns:item></cfg>\\n'}});"
     ^ "const r=api.fsReadXml('s/app.xml');const v=r.value.cfg;"
     ^ "const w=api.fsWriteXml('s/out.xml',{cfg:{'@ver':'2',host:'h',item:['a',{'@id':'3','#text':'b'}],empty:'',nothing:null,n:42,ok:true,esc:'<x> & \"q\"'}});"
     ^ "const back=api.fsReadXml('s/out.xml').value.cfg;"
     ^ "console.log(r.root+','+v['@ver']+','+v['@name']+','+v.host+'/'+v.port+','+v.item.length+'/'+v.item[0]+'/'+v.item[1]['@id']+'/'+v.item[1]['#text']+','+JSON.stringify(v.empty)+','+v.note+','+v.esc+','+v.mix['#text']+'/'+v.mix.b+','+v['ns:item']['@xmlns:ns']+'/'+v['ns:item']['#text']+','+r.elementCount+','+w.created+'/'+w.elementCount+','+JSON.stringify(w.text)+','+back['@ver']+'/'+back.host+'/'+back.item[1]['#text']+'/'+JSON.stringify(back.empty)+'/'+JSON.stringify(back.nothing)+'/'+back.n+'/'+back.ok+'/'+back.esc)")
    "cfg,1,a&b,example.test/8080,2/one/2/two,\"\",x < y & z,<tag> AB \"q\" 's',pre post/bold,urn:x/nsv,11,true/9,\"<?xml version=\\\"1.0\\\" encoding=\\\"UTF-8\\\"?>\\n<cfg ver=\\\"2\\\">\\n  <host>h</host>\\n  <item>a</item>\\n  <item id=\\\"3\\\">b</item>\\n  <empty/>\\n  <nothing/>\\n  <n>42</n>\\n  <ok>true</ok>\\n  <esc>&lt;x&gt; &amp; \\\"q\\\"</esc>\\n</cfg>\\n\",2/h/b/\"\"/\"\"/42/true/<x> & \"q\"";
  check_glue "xml87 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'xml87b',webFsFiles:{'s/app.xml':'<cfg><a>1</a></cfg>\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.xml','s/link.xml');"
     ^ "api.fsLink('s/app.xml','s/hard.xml');"
     ^ "api.fsChmod('s/app.xml',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteXml('s/link.xml',{cfg:{b:'y',sub:{z:2}}});"
     ^ "const w2=api.fsWriteXml('new/deep/cfg.xml',{cfg:{k:'v'}},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadXml('s/app.xml').value.cfg.b+','+api.fsReadXml('s/hard.xml').value.cfg.sub.z+','+api.fsStat('s/app.xml').mode.toString(8)+','+w2.created+','+api.fsReadXml('new/deep/cfg.xml').value.cfg.k+','+seen.join('|'))")
    "false,y,2,640,true,v,modify:s/app.xml|modify:s/hard.xml|create:new|create:new/deep|create:new/deep/cfg.xml";
  check_glue "xml87 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'xml87c',webFsFiles:{'s/ok.xml':'<cfg><a>1</a></cfg>\\n','s/doctype.xml':'<!DOCTYPE cfg [<!ENTITY x \"y\">]><cfg>&x;</cfg>\\n','s/mismatch.xml':'<cfg><a>1</b></cfg>\\n','s/dupattr.xml':'<cfg a=\"1\" a=\"2\"/>\\n','s/entity.xml':'<cfg>&nope;</cfg>\\n','s/tworoots.xml':'<a/><b/>\\n','s/unclosed.xml':'<cfg><a>1\\n','s/badname.xml':'<1cfg/>\\n','s/outside.xml':'junk<cfg/>\\n','s/bare.xml':'<cfg>a & b</cfg>\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const circ={cfg:{}};circ.cfg.self=circ.cfg;"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadXml('s/mismatch.xml'))+','+err(()=>api.fsReadXml('s/doctype.xml'))+','+err(()=>api.fsReadXml('s/dupattr.xml'))+','+err(()=>api.fsReadXml('s/entity.xml'))+','+err(()=>api.fsReadXml('s/tworoots.xml'))+','+err(()=>api.fsReadXml('s/unclosed.xml'))+','+err(()=>api.fsReadXml('s/badname.xml'))+','+err(()=>api.fsReadXml('s/outside.xml'))+','+err(()=>api.fsReadXml('s/bare.xml'))+','+err(()=>api.fsWriteXml('s/ok.xml',circ))+','+err(()=>api.fsWriteXml('s/ok.xml',{cfg:{a:1n}}))+','+err(()=>api.fsWriteXml('s/ok.xml',{cfg:{a:undefined}}))+','+err(()=>api.fsWriteXml('s/ok.xml',{cfg:{a:new Date(0)}}))+','+err(()=>api.fsWriteXml('s/ok.xml',{a:1,b:2}))+','+err(()=>api.fsWriteXml('s/ok.xml',{cfg:[1,2]}))+','+err(()=>api.fsWriteXml('s/ok.xml',{'1bad':1}))+','+err(()=>api.fsWriteXml('s/ok.xml',{cfg:{'@a':{}}}))+','+err(()=>api.fsWriteXml('s/ok.xml',{cfg:{a:1}},{indent:9}))+','+err(()=>api.fsReadXml('s/ok.xml',{maxElements:1}))+','+err(()=>api.fsReadXml('s/ok.xml',{maxBytes:2}))+','+err(()=>api.fsReadXml('s/bin.dat'))+','+api.fsReadXml('s/ok.xml').value.cfg.a+','+err(()=>api.fsReadXml('s'))+','+err(()=>api.fsReadXml('nope'))+','+err(()=>api.fsReadXml('dangle'))+','+err(()=>api.fsReadXml('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 88: fsReadProperties/fsWriteProperties
     Java properties config face. *)
  check_glue "props88 read separators continuation escapes write"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'props88a',webFsFiles:{'s/app.properties':String.fromCharCode(0xfeff)+'# comment\\n! bang\\napp.name = demo\\napp\\\\ host: example.test\\nport 8080\\nempty=\\nbare\\nesc=tab\\\\there nl\\\\nhere uni\\\\u0041\\\\uu00e9\\ncont=one \\\\\\n   two three\\nspaced\\\\ key = v\\\\ with\\\\ spaces\\nlead=\\\\  padded\\ntrail=keep  \\n=emptykey\\n'}});"
     ^ "const r=api.fsReadProperties('s/app.properties');const v=r.values;"
     ^ "const w=api.fsWriteProperties('s/out.properties',{host:'h','a b':'x=y:z',lead:' padded',uni:'é',n:42,ok:true,empty:'',nothing:null});"
     ^ "const back=api.fsReadProperties('s/out.properties').values;"
     ^ "console.log(v['app.name']+','+v['app host']+','+v.port+','+JSON.stringify(v.empty)+','+JSON.stringify(v.bare)+','+JSON.stringify(v.esc)+','+v.cont+','+v['spaced key']+','+JSON.stringify(v.lead)+','+JSON.stringify(v.trail)+','+v['']+','+r.keyCount+','+w.created+'/'+w.keyCount+','+JSON.stringify(w.text)+','+back.host+'/'+back['a b']+'/'+JSON.stringify(back.lead)+'/'+back.uni+'/'+back.n+'/'+back.ok+'/'+JSON.stringify(back.nothing))")
    "demo,example.test,8080,\"\",\"\",\"tab\\there nl\\nhere uniAé\",one two three,v with spaces,\"  padded\",\"keep  \",emptykey,11,true/8,\"host=h\\na\\\\ b=x\\\\=y\\\\:z\\nlead=\\\\ padded\\nuni=\\\\u00e9\\nn=42\\nok=true\\nempty=\\nnothing=\\n\",h/x=y:z/\" padded\"/é/42/true/\"\"";
  check_glue "props88 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'props88b',webFsFiles:{'s/app.properties':'a=1\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.properties','s/link.properties');"
     ^ "api.fsLink('s/app.properties','s/hard.properties');"
     ^ "api.fsChmod('s/app.properties',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteProperties('s/link.properties',{b:'y'});"
     ^ "const w2=api.fsWriteProperties('new/deep/cfg.properties',{k:'v'},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadProperties('s/app.properties').values.b+','+api.fsReadProperties('s/hard.properties').values.b+','+api.fsStat('s/app.properties').mode.toString(8)+','+w2.created+','+api.fsReadProperties('new/deep/cfg.properties').values.k+','+seen.join('|'))")
    "false,y,y,640,true,v,modify:s/app.properties|modify:s/hard.properties|create:new|create:new/deep|create:new/deep/cfg.properties";
  check_glue "props88 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'props88c',webFsFiles:{'s/ok.properties':'a=1\\n','s/dup.properties':'a=1\\na=2\\n','s/baduni.properties':'a=\\\\u12xz\\n','s/shortuni.properties':'a=\\\\u12\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsWriteFile('s/ctrl.properties','a=x\\x01y\\n');"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadProperties('s/dup.properties'))+','+api.fsReadProperties('s/dup.properties',{duplicate:'last'}).values.a+','+err(()=>api.fsReadProperties('s/baduni.properties'))+','+err(()=>api.fsReadProperties('s/shortuni.properties'))+','+err(()=>api.fsReadProperties('s/ctrl.properties'))+','+err(()=>api.fsReadProperties('s/ok.properties',{duplicate:'x'}))+','+err(()=>api.fsWriteProperties('s/ok.properties',{a:{}}))+','+err(()=>api.fsWriteProperties('s/ok.properties',{a:[1]}))+','+err(()=>api.fsWriteProperties('s/ok.properties',{a:1n}))+','+err(()=>api.fsWriteProperties('s/ok.properties',{a:undefined}))+','+err(()=>api.fsWriteProperties('s/ok.properties',{a:new Date(0)}))+','+err(()=>api.fsWriteProperties('s/ok.properties',[1]))+','+api.fsWriteProperties('s/uni.properties',{a:'é'},{ascii:false}).text.trim()+','+err(()=>api.fsReadProperties('s/ok.properties',{maxKeys:0}))+','+err(()=>api.fsReadProperties('s/ok.properties',{maxBytes:2}))+','+err(()=>api.fsReadProperties('s/bin.dat'))+','+api.fsReadProperties('s/ok.properties').values.a+','+err(()=>api.fsReadProperties('s'))+','+err(()=>api.fsReadProperties('nope'))+','+err(()=>api.fsReadProperties('dangle'))+','+err(()=>api.fsReadProperties('loop')))")
    "EINVAL:2,2,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,a=é,EINVAL,EINVAL,EINVAL,1,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 89: fsReadQuery/fsWriteQuery
     URL query string config face. *)
  check_glue "query89 read decode dup bare write"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'query89a',webFsFiles:{'s/app.query':'?host=example.test&port=8080&tag=a&tag=b+c&bare&empty=&eq=a%3Db%26c&uni=%C3%A9&plus=%2B&semi=a;b&hash=a%23b&hash2=a#b&&=emptykey&\\n'}});"
     ^ "const r=api.fsReadQuery('s/app.query');const v=r.values;"
     ^ "const w=api.fsWriteQuery('s/out.query',{host:'h','a b':'x=y&z',uni:'é',n:42,ok:true,empty:'',nothing:null,tag:['one','two words'],sym:\"!'()*\"});"
     ^ "const back=api.fsReadQuery('s/out.query').values;"
     ^ "console.log(v.host+','+v.port+','+v.tag.join('/')+','+JSON.stringify(v.bare)+','+JSON.stringify(v.empty)+','+v.eq+','+v.uni+','+v.plus+','+v.semi+','+v.hash+','+v.hash2+','+v['']+','+r.keyCount+'/'+r.pairCount+','+w.created+'/'+w.keyCount+'/'+w.pairCount+','+JSON.stringify(w.text)+','+back.host+'/'+back['a b']+'/'+back.uni+'/'+back.tag.join('/')+'/'+back.sym+'/'+JSON.stringify(back.nothing))")
    "example.test,8080,a/b c,\"\",\"\",a=b&c,é,+,a;b,a#b,a#b,emptykey,12/13,true/9/10,\"host=h&a+b=x%3Dy%26z&uni=%C3%A9&n=42&ok=true&empty=&nothing=&tag=one&tag=two+words&sym=%21%27%28%29%2A\\n\",h/x=y&z/é/one/two words/!'()*/\"\"";
  check_glue "query89 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'query89b',webFsFiles:{'s/app.query':'a=1\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.query','s/link.query');"
     ^ "api.fsLink('s/app.query','s/hard.query');"
     ^ "api.fsChmod('s/app.query',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteQuery('s/link.query',{b:'y'});"
     ^ "const w2=api.fsWriteQuery('new/deep/cfg.query',{k:'v'},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadQuery('s/app.query').values.b+','+api.fsReadQuery('s/hard.query').values.b+','+api.fsStat('s/app.query').mode.toString(8)+','+w2.created+','+api.fsReadQuery('new/deep/cfg.query').values.k+','+seen.join('|'))")
    "false,y,y,640,true,v,modify:s/app.query|modify:s/hard.query|create:new|create:new/deep|create:new/deep/cfg.query";
  check_glue "query89 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'query89c',webFsFiles:{'s/ok.query':'a=1\\n','s/badpct.query':'a=%zz\\n','s/shortpct.query':'a=%2\\n','s/badutf.query':'a=%ff\\n','s/interior.query':'a=1 b=2\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsWriteFile('s/ctrl.query','a=x\\x01y\\n');"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errS=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.segment}};"
     ^ "console.log(errS(()=>api.fsReadQuery('s/badpct.query'))+','+err(()=>api.fsReadQuery('s/shortpct.query'))+','+err(()=>api.fsReadQuery('s/badutf.query'))+','+err(()=>api.fsReadQuery('s/interior.query'))+','+err(()=>api.fsReadQuery('s/ctrl.query'))+','+err(()=>api.fsWriteQuery('s/ok.query',{a:{}}))+','+err(()=>api.fsWriteQuery('s/ok.query',{a:[{}]}))+','+err(()=>api.fsWriteQuery('s/ok.query',{a:1n}))+','+err(()=>api.fsWriteQuery('s/ok.query',{a:undefined}))+','+err(()=>api.fsWriteQuery('s/ok.query',{a:new Date(0)}))+','+err(()=>api.fsWriteQuery('s/ok.query',[1]))+','+api.fsWriteQuery('s/prefix.query',{a:'1'},{prefix:true}).text.trim()+','+err(()=>api.fsReadQuery('s/ok.query',{maxPairs:0}))+','+err(()=>api.fsReadQuery('s/ok.query',{maxBytes:2}))+','+err(()=>api.fsReadQuery('s/bin.dat'))+','+api.fsReadQuery('s/ok.query').values.a+','+err(()=>api.fsReadQuery('s'))+','+err(()=>api.fsReadQuery('nope'))+','+err(()=>api.fsReadQuery('dangle'))+','+err(()=>api.fsReadQuery('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,?a=1,EINVAL,EINVAL,EINVAL,1,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 90: fsReadCookie/fsWriteCookie
     Cookie header config face. *)
  check_glue "cookie90 read attrs dup quoted write"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'cookie90a',webFsFiles:{'s/app.cookie':'Set-Cookie: sid=abc; Path=/app; Domain=example.test; Max-Age=3600; Secure; HttpOnly; SameSite=Lax; tag=one; tag=\"two words; x=y\"; bare; empty=; uni=\"é\"\\n'}});"
     ^ "const r=api.fsReadCookie('s/app.cookie');const v=r.values;const a=r.cookies[0].attributes;"
     ^ "const w=api.fsWriteCookie('s/out.cookie',[{name:'sid',value:'h/1',attributes:{path:'/app',maxAge:60,secure:true,sameSite:'strict'}},{name:'note',value:'a; b=\"c\"'}],{header:'set-cookie'});"
     ^ "const back=api.fsReadCookie('s/out.cookie');"
     ^ "console.log(v.sid+','+a.path+'/'+a.domain+'/'+a.maxAge+'/'+a.secure+'/'+a.httpOnly+'/'+a.sameSite+','+v.tag.join('/')+','+JSON.stringify(v.bare)+','+JSON.stringify(v.empty)+','+v.uni+','+r.keyCount+'/'+r.cookieCount+','+w.created+'/'+w.keyCount+'/'+w.cookieCount+','+JSON.stringify(w.text)+','+back.values.sid+'/'+back.cookies[0].attributes.sameSite+'/'+back.values.note)")
    "abc,/app/example.test/3600/true/true/Lax,one/two words; x=y,\"\",\"\",é,5/6,true/2/2,\"Set-Cookie: sid=h/1; Path=/app; Max-Age=60; Secure; SameSite=Strict; note=\\\"a; b=\\\\\\\"c\\\\\\\"\\\"\\n\",h/1/Strict/a; b=\"c\"";
  check_glue "cookie90 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'cookie90b',webFsFiles:{'s/app.cookie':'a=1\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.cookie','s/link.cookie');"
     ^ "api.fsLink('s/app.cookie','s/hard.cookie');"
     ^ "api.fsChmod('s/app.cookie',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteCookie('s/link.cookie',{b:'y'});"
     ^ "const w2=api.fsWriteCookie('new/deep/cfg.cookie',{k:'v'},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadCookie('s/app.cookie').values.b+','+api.fsReadCookie('s/hard.cookie').values.b+','+api.fsStat('s/app.cookie').mode.toString(8)+','+w2.created+','+api.fsReadCookie('new/deep/cfg.cookie').values.k+','+seen.join('|'))")
    "false,y,y,640,true,v,modify:s/app.cookie|modify:s/hard.cookie|create:new|create:new/deep|create:new/deep/cfg.cookie";
  check_glue "cookie90 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'cookie90c',webFsFiles:{'s/ok.cookie':'a=1\\n','s/attrfirst.cookie':'Path=/; a=1\\n','s/badname.cookie':'a b=1\\n','s/unterm.cookie':'a=\"x\\n','s/badage.cookie':'a=1; Max-Age=x\\n','s/badss.cookie':'a=1; SameSite=Bad\\n','s/flagval.cookie':'a=1; Secure=yes\\n','s/dupattr.cookie':'a=1; Path=/; Path=/x\\n','s/badexp.cookie':'a=1; Expires=notdate\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errS=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.segment}};"
     ^ "console.log(errS(()=>api.fsReadCookie('s/attrfirst.cookie'))+','+err(()=>api.fsReadCookie('s/badname.cookie'))+','+err(()=>api.fsReadCookie('s/unterm.cookie'))+','+err(()=>api.fsReadCookie('s/badage.cookie'))+','+err(()=>api.fsReadCookie('s/badss.cookie'))+','+err(()=>api.fsReadCookie('s/flagval.cookie'))+','+err(()=>api.fsReadCookie('s/dupattr.cookie'))+','+err(()=>api.fsReadCookie('s/badexp.cookie'))+','+err(()=>api.fsWriteCookie('s/ok.cookie',{Path:'/x'}))+','+err(()=>api.fsWriteCookie('s/ok.cookie',[{name:'a',value:'1',attributes:{bogus:1}}]))+','+err(()=>api.fsWriteCookie('s/ok.cookie',{a:1n}))+','+err(()=>api.fsWriteCookie('s/ok.cookie',{a:undefined}))+','+api.fsWriteCookie('s/hdr.cookie',{a:'1'},{header:'cookie'}).text.trim()+','+err(()=>api.fsReadCookie('s/ok.cookie',{maxCookies:0}))+','+err(()=>api.fsReadCookie('s/ok.cookie',{maxBytes:2}))+','+err(()=>api.fsReadCookie('s/bin.dat'))+','+api.fsReadCookie('s/ok.cookie').values.a+','+err(()=>api.fsReadCookie('s'))+','+err(()=>api.fsReadCookie('nope'))+','+err(()=>api.fsReadCookie('dangle'))+','+err(()=>api.fsReadCookie('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,Cookie: a=1,EINVAL,EINVAL,EINVAL,1,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 91: fsReadHeaders/fsWriteHeaders
     HTTP headers config face. *)
  check_glue "headers91 read fold dup case write"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'headers91a',webFsFiles:{'s/app.headers':'X-Host: h/1\\r\\nContent-Type: text/plain;\\r\\n\\tcharset=utf-8\\r\\nX-Tag: one\\nx-tag: two words\\nEmpty:\\nUni: é\\n'}});"
     ^ "const r=api.fsReadHeaders('s/app.headers');const v=r.values;"
     ^ "const w=api.fsWriteHeaders('s/out.headers',[{name:'X-Host',value:'h2'},{name:'X-Note',value:'a: b'}],{sort:true});"
     ^ "const back=api.fsReadHeaders('s/out.headers');"
     ^ "console.log(v['x-host']+','+v['content-type']+','+v['x-tag'].join('/')+','+JSON.stringify(v.empty)+','+v.uni+','+r.headers[0].name+'/'+r.headers[3].name+','+r.keyCount+'/'+r.headerCount+','+w.created+'/'+w.keyCount+'/'+w.headerCount+','+JSON.stringify(w.text)+','+back.values['x-host']+'/'+back.values['x-note'])")
    "h/1,text/plain; charset=utf-8,one/two words,\"\",é,X-Host/x-tag,5/6,true/2/2,\"X-Host: h2\\r\\nX-Note: a: b\\r\\n\",h2/a: b";
  check_glue "headers91 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'headers91b',webFsFiles:{'s/app.headers':'A: 1\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.headers','s/link.headers');"
     ^ "api.fsLink('s/app.headers','s/hard.headers');"
     ^ "api.fsChmod('s/app.headers',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteHeaders('s/link.headers',{B:'y'});"
     ^ "const w2=api.fsWriteHeaders('new/deep/cfg.headers',{K:'v'},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadHeaders('s/app.headers').values.b+','+api.fsReadHeaders('s/hard.headers').values.b+','+api.fsStat('s/app.headers').mode.toString(8)+','+w2.created+','+api.fsReadHeaders('new/deep/cfg.headers').values.k+','+seen.join('|'))")
    "false,y,y,640,true,v,modify:s/app.headers|modify:s/hard.headers|create:new|create:new/deep|create:new/deep/cfg.headers";
  check_glue "headers91 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'headers91c',webFsFiles:{'s/ok.headers':'A: 1\\n','s/foldfirst.headers':' cont\\nA: 1\\n','s/nocolon.headers':'HTTP/1.1 200 OK\\n','s/badname.headers':'A B: 1\\n','s/spacecolon.headers':'A : 1\\n','s/emptyname.headers':': 1\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsWriteFile('s/ctrl.headers','A: x\\x01y\\n');"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadHeaders('s/foldfirst.headers'))+','+err(()=>api.fsReadHeaders('s/nocolon.headers'))+','+err(()=>api.fsReadHeaders('s/badname.headers'))+','+err(()=>api.fsReadHeaders('s/spacecolon.headers'))+','+err(()=>api.fsReadHeaders('s/emptyname.headers'))+','+err(()=>api.fsReadHeaders('s/ctrl.headers'))+','+err(()=>api.fsWriteHeaders('s/ok.headers',{'A B':'1'}))+','+err(()=>api.fsWriteHeaders('s/ok.headers',{A:'x\\ny'}))+','+err(()=>api.fsWriteHeaders('s/ok.headers',{A:1n}))+','+err(()=>api.fsWriteHeaders('s/ok.headers',{A:undefined}))+','+err(()=>api.fsWriteHeaders('s/ok.headers',{A:{}}))+','+JSON.stringify(api.fsWriteHeaders('s/lf.headers',{A:'1'},{lineEnding:'\\n'}).text)+','+err(()=>api.fsWriteHeaders('s/ok.headers',{A:'1'},{lineEnding:'x'}))+','+err(()=>api.fsReadHeaders('s/ok.headers',{maxHeaders:0}))+','+err(()=>api.fsReadHeaders('s/ok.headers',{maxBytes:2}))+','+err(()=>api.fsReadHeaders('s/bin.dat'))+','+api.fsReadHeaders('s/ok.headers').values.a+','+err(()=>api.fsReadHeaders('s'))+','+err(()=>api.fsReadHeaders('nope'))+','+err(()=>api.fsReadHeaders('dangle'))+','+err(()=>api.fsReadHeaders('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,\"A: 1\\n\",EINVAL,EINVAL,EINVAL,EINVAL,1,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 92: fsReadIcs/fsWriteIcs
     iCalendar config face. *)
  check_glue "ics92 read fold params dup write"
    lk55_src
    (shim_js
     ^ "const ICS='BEGIN:VCALENDAR\\r\\nVERSION:2.0\\r\\nPRODID:-//x//y//EN\\r\\nBEGIN:VEVENT\\r\\nUID:u1\\r\\nDTSTART;TZID=\"A:B;C\":20261229T010000\\r\\nSUMMARY:Meet\\\\, greet\\\\; plan\\r\\n long summary tail\\r\\nX-TAG:one\\r\\nx-tag:two\\r\\nEND:VEVENT\\r\\nEND:VCALENDAR\\r\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ics92a',webFsFiles:{'s/app.ics':ICS}});"
     ^ "const r=api.fsReadIcs('s/app.ics');const ev=r.events[0];"
     ^ "const w=api.fsWriteIcs('s/out.ics',{properties:{VERSION:'2.0'},components:[{name:'VEVENT',properties:[{name:'UID',value:'u2'},{name:'SUMMARY',value:'a,b;c\\nd'}]}]});"
     ^ "const back=api.fsReadIcs('s/out.ics');"
     ^ "console.log(r.calendar.values.version+','+ev.values.uid+','+ev.values.dtstart+','+ev.properties[1].params.TZID+','+ev.values.summary+','+ev.values['x-tag'].join('/')+','+r.componentCount+'/'+r.eventCount+','+w.created+'/'+w.propertyCount+'/'+w.componentCount+'/'+w.eventCount+','+JSON.stringify(w.text)+','+back.events[0].values.summary.replace(/\\n/g,'|'))")
    "2.0,u1,20261229T010000,A:B;C,Meet, greet; planlong summary tail,one/two,2/1,true/3/2/1,\"BEGIN:VCALENDAR\\r\\nVERSION:2.0\\r\\nBEGIN:VEVENT\\r\\nUID:u2\\r\\nSUMMARY:a\\\\,b\\\\;c\\\\nd\\r\\nEND:VEVENT\\r\\nEND:VCALENDAR\\r\\n\",a,b;c|d";
  check_glue "ics92 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const ICS='BEGIN:VCALENDAR\\r\\nVERSION:2.0\\r\\nBEGIN:VEVENT\\r\\nUID:u1\\r\\nEND:VEVENT\\r\\nEND:VCALENDAR\\r\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ics92b',webFsFiles:{'s/app.ics':ICS}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.ics','s/link.ics');"
     ^ "api.fsLink('s/app.ics','s/hard.ics');"
     ^ "api.fsChmod('s/app.ics',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteIcs('s/link.ics',{properties:{VERSION:'2.0'},components:[{name:'VEVENT',properties:{UID:'u9'}}]});"
     ^ "const w2=api.fsWriteIcs('new/deep/cfg.ics',{properties:{VERSION:'2.0'}},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadIcs('s/app.ics').events[0].values.uid+','+api.fsReadIcs('s/hard.ics').events[0].values.uid+','+api.fsStat('s/app.ics').mode.toString(8)+','+w2.created+','+api.fsReadIcs('new/deep/cfg.ics').calendar.values.version+','+seen.join('|'))")
    "false,u9,u9,640,true,2.0,modify:s/app.ics|modify:s/hard.ics|create:new|create:new/deep|create:new/deep/cfg.ics";
  check_glue "ics92 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const ICS='BEGIN:VCALENDAR\\r\\nVERSION:2.0\\r\\nEND:VCALENDAR\\r\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ics92c',webFsFiles:{'s/ok.ics':ICS,'s/foldfirst.ics':' cont\\r\\nBEGIN:VCALENDAR\\r\\nEND:VCALENDAR\\r\\n','s/noroot.ics':'VERSION:2.0\\r\\n','s/mismatch.ics':'BEGIN:VCALENDAR\\r\\nBEGIN:VEVENT\\r\\nEND:VTODO\\r\\nEND:VCALENDAR\\r\\n','s/unclosed.ics':'BEGIN:VCALENDAR\\r\\nVERSION:2.0\\r\\n','s/badesc.ics':'BEGIN:VCALENDAR\\r\\nSUMMARY:a\\\\qb\\r\\nEND:VCALENDAR\\r\\n','s/badname.ics':'BEGIN:VCALENDAR\\r\\nA B:1\\r\\nEND:VCALENDAR\\r\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadIcs('s/foldfirst.ics'))+','+err(()=>api.fsReadIcs('s/noroot.ics'))+','+err(()=>api.fsReadIcs('s/mismatch.ics'))+','+err(()=>api.fsReadIcs('s/unclosed.ics'))+','+err(()=>api.fsReadIcs('s/badesc.ics'))+','+err(()=>api.fsReadIcs('s/badname.ics'))+','+err(()=>api.fsWriteIcs('s/ok.ics',{name:'VEVENT'}))+','+err(()=>api.fsWriteIcs('s/ok.ics',{properties:{'A B':'1'}}))+','+err(()=>api.fsWriteIcs('s/ok.ics',{properties:{A:1n}}))+','+err(()=>api.fsWriteIcs('s/ok.ics',{properties:{A:undefined}}))+','+err(()=>api.fsWriteIcs('s/ok.ics',{properties:{BEGIN:'x'}}))+','+JSON.stringify(api.fsWriteIcs('s/lf.ics',{properties:{VERSION:'2.0'}},{lineEnding:'\\n'}).text)+','+err(()=>api.fsWriteIcs('s/ok.ics',{properties:{VERSION:'2.0'}},{lineEnding:'x'}))+','+err(()=>api.fsReadIcs('s/ok.ics',{maxProperties:0}))+','+err(()=>api.fsReadIcs('s/ok.ics',{maxBytes:2}))+','+err(()=>api.fsReadIcs('s/bin.dat'))+','+api.fsReadIcs('s/ok.ics').calendar.values.version+','+err(()=>api.fsReadIcs('s'))+','+err(()=>api.fsReadIcs('nope'))+','+err(()=>api.fsReadIcs('dangle'))+','+err(()=>api.fsReadIcs('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,\"BEGIN:VCALENDAR\\nVERSION:2.0\\nEND:VCALENDAR\\n\",EINVAL,EINVAL,EINVAL,EINVAL,2.0,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 93: fsReadVcard/fsWriteVcard
     vCard contact face. *)
  check_glue "vcard93 read fold params group dup multi write"
    lk55_src
    (shim_js
     ^ "const VCF='BEGIN:VCARD\\r\\nVERSION:4.0\\r\\nFN:Doe\\\\, Jane\\r\\nN:Doe;Jane;;;\\r\\nTEL;HOME;VOICE:+1-555\\r\\nitem1.EMAIL;TYPE=\"a:b;c\":j@x.test\\r\\nX-TAG:one\\r\\nx-tag:two\\r\\nNOTE:long\\r\\n folded tail\\r\\nEND:VCARD\\r\\nBEGIN:VCARD\\r\\nVERSION:3.0\\r\\nFN:Bob\\r\\nEND:VCARD\\r\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'vcard93a',webFsFiles:{'s/app.vcf':VCF,'s/empty.vcf':''}});"
     ^ "const r=api.fsReadVcard('s/app.vcf');const c=r.cards[0];"
     ^ "const w=api.fsWriteVcard('s/out.vcf',[{properties:{VERSION:'4.0',FN:'A,B;C\\nd','item1.EMAIL':'a@x'}},{properties:[{name:'VERSION',value:'3.0'},{name:'FN',value:'Bob'}]}]);"
     ^ "const back=api.fsReadVcard('s/out.vcf');"
     ^ "console.log(r.cardCount+'/'+r.propertyCount+','+c.values.fn+','+c.values.n+','+c.values.tel+','+c.properties[3].params.TYPE.join('/')+','+c.properties[4].group+','+c.properties[4].params.TYPE+','+c.values.email+','+c.values['x-tag'].join('/')+','+c.values.note+','+r.cards[1].values.fn+','+api.fsReadVcard('s/empty.vcf').cardCount+','+w.created+'/'+w.cardCount+'/'+w.propertyCount+','+JSON.stringify(w.text)+','+back.cards[0].values.fn.replace(/\\n/g,'|')+','+back.cards[0].properties[2].group+','+back.cards[1].values.fn)")
    "2/10,Doe, Jane,Doe;Jane;;;,+1-555,HOME/VOICE,item1,a:b;c,j@x.test,one/two,longfolded tail,Bob,0,true/2/5,\"BEGIN:VCARD\\r\\nVERSION:4.0\\r\\nFN:A\\\\,B\\\\;C\\\\nd\\r\\nitem1.EMAIL:a@x\\r\\nEND:VCARD\\r\\nBEGIN:VCARD\\r\\nVERSION:3.0\\r\\nFN:Bob\\r\\nEND:VCARD\\r\\n\",A,B;C|d,item1,Bob";
  check_glue "vcard93 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const VCF='BEGIN:VCARD\\r\\nVERSION:4.0\\r\\nFN:A\\r\\nEND:VCARD\\r\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'vcard93b',webFsFiles:{'s/app.vcf':VCF}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.vcf','s/link.vcf');"
     ^ "api.fsLink('s/app.vcf','s/hard.vcf');"
     ^ "api.fsChmod('s/app.vcf',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteVcard('s/link.vcf',{properties:{VERSION:'4.0',FN:'B'}});"
     ^ "const w2=api.fsWriteVcard('new/deep/cfg.vcf',{properties:{VERSION:'4.0',FN:'C'}},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadVcard('s/app.vcf').cards[0].values.fn+','+api.fsReadVcard('s/hard.vcf').cards[0].values.fn+','+api.fsStat('s/app.vcf').mode.toString(8)+','+w2.created+','+api.fsReadVcard('new/deep/cfg.vcf').cards[0].values.fn+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/app.vcf|modify:s/hard.vcf|create:new|create:new/deep|create:new/deep/cfg.vcf";
  check_glue "vcard93 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const VCF='BEGIN:VCARD\\r\\nVERSION:4.0\\r\\nFN:A\\r\\nEND:VCARD\\r\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'vcard93c',webFsFiles:{'s/ok.vcf':VCF,'s/foldfirst.vcf':' cont\\r\\nBEGIN:VCARD\\r\\nEND:VCARD\\r\\n','s/outside.vcf':'FN:x\\r\\n','s/nested.vcf':'BEGIN:VCARD\\r\\nBEGIN:VCARD\\r\\nEND:VCARD\\r\\nEND:VCARD\\r\\n','s/unclosed.vcf':'BEGIN:VCARD\\r\\nFN:x\\r\\n','s/badesc.vcf':'BEGIN:VCARD\\r\\nFN:a\\\\qb\\r\\nEND:VCARD\\r\\n','s/badname.vcf':'BEGIN:VCARD\\r\\nA B:1\\r\\nEND:VCARD\\r\\n','s/wrong.vcf':'BEGIN:VEVENT\\r\\nEND:VEVENT\\r\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadVcard('s/foldfirst.vcf'))+','+err(()=>api.fsReadVcard('s/outside.vcf'))+','+err(()=>api.fsReadVcard('s/nested.vcf'))+','+err(()=>api.fsReadVcard('s/unclosed.vcf'))+','+err(()=>api.fsReadVcard('s/badesc.vcf'))+','+err(()=>api.fsReadVcard('s/badname.vcf'))+','+err(()=>api.fsReadVcard('s/wrong.vcf'))+','+err(()=>api.fsWriteVcard('s/ok.vcf',{properties:{BEGIN:'x'}}))+','+err(()=>api.fsWriteVcard('s/ok.vcf',{properties:{'A B':'1'}}))+','+err(()=>api.fsWriteVcard('s/ok.vcf',{properties:{A:1n}}))+','+err(()=>api.fsWriteVcard('s/ok.vcf',{properties:{A:undefined}}))+','+JSON.stringify(api.fsWriteVcard('s/lf.vcf',{properties:{VERSION:'4.0',FN:'A'}},{lineEnding:'\\n'}).text)+','+err(()=>api.fsWriteVcard('s/ok.vcf',{properties:{FN:'A'}},{lineEnding:'x'}))+','+err(()=>api.fsReadVcard('s/ok.vcf',{maxCards:0}))+','+err(()=>api.fsReadVcard('s/ok.vcf',{maxBytes:2}))+','+err(()=>api.fsReadVcard('s/bin.dat'))+','+api.fsReadVcard('s/ok.vcf').cards[0].values.fn+','+err(()=>api.fsReadVcard('s'))+','+err(()=>api.fsReadVcard('nope'))+','+err(()=>api.fsReadVcard('dangle'))+','+err(()=>api.fsReadVcard('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,\"BEGIN:VCARD\\nVERSION:4.0\\nFN:A\\nEND:VCARD\\n\",EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 94: fsReadM3u/fsWriteM3u
     M3U playlist face. *)
  check_glue "m3u94 read extinf attrs directives write"
    lk55_src
    (shim_js
     ^ "const M3U='#EXTM3U x-tvg-url=\"http://epg.test/x.xml\" url-tvg=alt\\n#EXTGRP:News\\n#EXTINF:-1 tvg-id=\"ch1\" group-title=\"News, World\",Chan One\\nhttp://x.test/a.m3u8\\n# a comment\\n#EXTINF:183.5,Movie, Part 2\\nmovies/b.mp4\\nplain/c.mp3\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'m3u94a',webFsFiles:{'s/list.m3u':M3U,'s/empty.m3u':''}});"
     ^ "const r=api.fsReadM3u('s/list.m3u');const e=r.entries;"
     ^ "const w=api.fsWriteM3u('s/out.m3u',r);"
     ^ "const back=api.fsReadM3u('s/out.m3u');"
     ^ "const w2=api.fsWriteM3u('s/plain.m3u',['a.mp3',{location:'b.mp3'}],{extended:false});"
     ^ "console.log([r.extended,r.headerAttributes['x-tvg-url'],r.headerAttributes['url-tvg'],r.entryCount,e[0].duration,e[0].title,e[0].attributes['tvg-id'],e[0].attributes['group-title'],e[0].directives[0],e[0].relative,e[1].duration,e[1].title,e[1].relative,e[2].duration,e[2].title,api.fsReadM3u('s/empty.m3u').entryCount,api.fsReadM3u('s/empty.m3u').extended,w.created+'/'+w.entryCount,JSON.stringify(w.text),back.entries[0].title,back.entries[1].duration,JSON.stringify(w2.text),api.fsReadM3u('s/plain.m3u').extended].join('|'))")
    "true|http://epg.test/x.xml|alt|3|-1|Chan One|ch1|News, World|#EXTGRP:News|false|183.5|Movie, Part 2|true|||0|false|true/3|\"#EXTM3U x-tvg-url=\\\"http://epg.test/x.xml\\\" url-tvg=\\\"alt\\\"\\n#EXTGRP:News\\n#EXTINF:-1 tvg-id=\\\"ch1\\\" group-title=\\\"News, World\\\",Chan One\\nhttp://x.test/a.m3u8\\n#EXTINF:183.5,Movie, Part 2\\nmovies/b.mp4\\nplain/c.mp3\\n\"|Chan One|183.5|\"a.mp3\\nb.mp3\\n\"|false";
  check_glue "m3u94 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const M3U='#EXTM3U\\n#EXTINF:-1,A\\na.mp3\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'m3u94b',webFsFiles:{'s/list.m3u':M3U}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('list.m3u','s/link.m3u');"
     ^ "api.fsLink('s/list.m3u','s/hard.m3u');"
     ^ "api.fsChmod('s/list.m3u',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteM3u('s/link.m3u',[{location:'b.mp3',title:'B'}]);"
     ^ "const w2=api.fsWriteM3u('new/deep/cfg.m3u',[{location:'c.mp3',title:'C'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadM3u('s/list.m3u').entries[0].title+','+api.fsReadM3u('s/hard.m3u').entries[0].title+','+api.fsStat('s/list.m3u').mode.toString(8)+','+w2.created+','+api.fsReadM3u('new/deep/cfg.m3u').entries[0].title+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/list.m3u|modify:s/hard.m3u|create:new|create:new/deep|create:new/deep/cfg.m3u";
  check_glue "m3u94 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const M3U='#EXTM3U\\n#EXTINF:-1,A\\na.mp3\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'m3u94c',webFsFiles:{'s/ok.m3u':M3U,'s/dangle.m3u':'#EXTM3U\\n#EXTINF:-1,X\\n','s/late.m3u':'a.mp3\\n#EXTM3U\\n','s/baddur.m3u':'#EXTINF:-2,X\\na.mp3\\n','s/dupattr.m3u':'#EXTINF:-1 a=\"1\" a=\"2\",X\\na.mp3\\n','s/nocomma.m3u':'#EXTINF:-1\\na.mp3\\n','s/dangdir.m3u':'#EXTGRP:News\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadM3u('s/dangle.m3u'))+','+err(()=>api.fsReadM3u('s/late.m3u'))+','+err(()=>api.fsReadM3u('s/baddur.m3u'))+','+err(()=>api.fsReadM3u('s/dupattr.m3u'))+','+err(()=>api.fsReadM3u('s/nocomma.m3u'))+','+err(()=>api.fsReadM3u('s/dangdir.m3u'))+','+err(()=>api.fsWriteM3u('s/ok.m3u',[{location:'#x'}]))+','+err(()=>api.fsWriteM3u('s/ok.m3u',[{location:'a',title:'t'}],{extended:false}))+','+err(()=>api.fsWriteM3u('s/ok.m3u',[{location:'a',duration:-2}]))+','+err(()=>api.fsWriteM3u('s/ok.m3u',[{location:'a',attributes:{x:'a\"b'}}]))+','+JSON.stringify(api.fsWriteM3u('s/crlf.m3u',[{location:'a.mp3',title:'A'}],{lineEnding:'\\r\\n'}).text)+','+err(()=>api.fsWriteM3u('s/ok.m3u',[{location:'a'}],{lineEnding:'x'}))+','+err(()=>api.fsReadM3u('s/ok.m3u',{maxEntries:0}))+','+err(()=>api.fsReadM3u('s/ok.m3u',{maxBytes:2}))+','+err(()=>api.fsReadM3u('s/bin.dat'))+','+api.fsReadM3u('s/ok.m3u').entries[0].title+','+err(()=>api.fsReadM3u('s'))+','+err(()=>api.fsReadM3u('nope'))+','+err(()=>api.fsReadM3u('dangle'))+','+err(()=>api.fsReadM3u('loop')))")
    "EINVAL:2,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,\"#EXTM3U\\r\\n#EXTINF:-1,A\\r\\na.mp3\\r\\n\",EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 95: fsReadSrt/fsWriteSrt
     SRT subtitle face. *)
  check_glue "srt95 read timing coordinates write"
    lk55_src
    (shim_js
     ^ "const SRT='1\\r\\n00:00:01,000 --> 00:00:02,500 X1:10 X2:600 Y1:20 Y2:50\\r\\n<i>Hello</i>, world\\r\\nsecond line\\r\\n\\r\\n00:01:03.250 --> 01:02:03,000 align:start\\r\\nNo index cue\\n\\n7\\n100:00:00,000 --> 100:00:01,001\\nFar future\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'srt95a',webFsFiles:{'s/a.srt':SRT,'s/empty.srt':''}});"
     ^ "const r=api.fsReadSrt('s/a.srt');const c=r.cues;"
     ^ "const w=api.fsWriteSrt('s/out.srt',r);"
     ^ "const back=api.fsReadSrt('s/out.srt');"
     ^ "const w2=api.fsWriteSrt('s/lf.srt',[{startMs:0,end:'00:00:01,500',text:'One\\nTwo'}],{lineEnding:'\\n'});"
     ^ "console.log([r.cueCount,c[0].index,c[0].startMs,c[0].endMs,c[0].start,c[0].end,c[0].settings,c[0].coordinates.x1,c[0].coordinates.y2,JSON.stringify(c[0].text),c[1].index,c[1].settings,c[1].coordinates,c[1].start,c[2].index,c[2].start,api.fsReadSrt('s/empty.srt').cueCount,w.created+'/'+w.cueCount,JSON.stringify(w.text),back.cues[2].index,back.cues[0].coordinates.x2,JSON.stringify(w2.text)].join('|'))")
    "3|1|1000|2500|00:00:01,000|00:00:02,500|X1:10 X2:600 Y1:20 Y2:50|10|50|\"<i>Hello</i>, world\\nsecond line\"|2|align:start||00:01:03,250|7|100:00:00,000|0|true/3|\"1\\r\\n00:00:01,000 --> 00:00:02,500 X1:10 X2:600 Y1:20 Y2:50\\r\\n<i>Hello</i>, world\\r\\nsecond line\\r\\n\\r\\n2\\r\\n00:01:03,250 --> 01:02:03,000 align:start\\r\\nNo index cue\\r\\n\\r\\n3\\r\\n100:00:00,000 --> 100:00:01,001\\r\\nFar future\\r\\n\\r\\n\"|3|600|\"1\\n00:00:00,000 --> 00:00:01,500\\nOne\\nTwo\\n\\n\"";
  check_glue "srt95 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const SRT='1\\n00:00:01,000 --> 00:00:02,000\\nA\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'srt95b',webFsFiles:{'s/list.srt':SRT}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('list.srt','s/link.srt');"
     ^ "api.fsLink('s/list.srt','s/hard.srt');"
     ^ "api.fsChmod('s/list.srt',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteSrt('s/link.srt',[{startMs:0,endMs:1000,text:'B'}]);"
     ^ "const w2=api.fsWriteSrt('new/deep/cfg.srt',[{startMs:0,endMs:1000,text:'C'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadSrt('s/list.srt').cues[0].text+','+api.fsReadSrt('s/hard.srt').cues[0].text+','+api.fsStat('s/list.srt').mode.toString(8)+','+w2.created+','+api.fsReadSrt('new/deep/cfg.srt').cues[0].text+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/list.srt|modify:s/hard.srt|create:new|create:new/deep|create:new/deep/cfg.srt";
  check_glue "srt95 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const SRT='1\\n00:00:01,000 --> 00:00:02,000\\nA\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'srt95c',webFsFiles:{'s/ok.srt':SRT,'s/badtime.srt':'1\\n00:00:61,000 --> 00:01:00,000\\nX\\n','s/rev.srt':'1\\n00:00:02,000 --> 00:00:02,000\\nX\\n','s/notext.srt':'1\\n00:00:01,000 --> 00:00:02,000\\n','s/badcoord.srt':'1\\n00:00:01,000 --> 00:00:02,000 X1:10\\nX\\n','s/noidx.srt':'hello\\n','s/idxonly.srt':'3\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadSrt('s/badtime.srt'))+','+err(()=>api.fsReadSrt('s/rev.srt'))+','+err(()=>api.fsReadSrt('s/notext.srt'))+','+err(()=>api.fsReadSrt('s/badcoord.srt'))+','+err(()=>api.fsReadSrt('s/noidx.srt'))+','+err(()=>api.fsReadSrt('s/idxonly.srt'))+','+err(()=>api.fsWriteSrt('s/ok.srt',[{startMs:5,endMs:5,text:'x'}]))+','+err(()=>api.fsWriteSrt('s/ok.srt',[{startMs:0,start:'00:00:01,000',endMs:2000,text:'x'}]))+','+err(()=>api.fsWriteSrt('s/ok.srt',[{startMs:0,endMs:1000,text:'a\\n\\nb'}]))+','+err(()=>api.fsWriteSrt('s/ok.srt',[{startMs:0,endMs:1000,text:'x',coordinates:{x1:-1,x2:2,y1:3,y2:4}}]))+','+JSON.stringify(api.fsWriteSrt('s/lf.srt',[{startMs:0,endMs:1500,text:'A'}],{lineEnding:'\\n'}).text)+','+err(()=>api.fsWriteSrt('s/ok.srt',[{startMs:0,endMs:1,text:'x'}],{lineEnding:'x'}))+','+err(()=>api.fsReadSrt('s/ok.srt',{maxCues:0}))+','+err(()=>api.fsReadSrt('s/ok.srt',{maxBytes:2}))+','+err(()=>api.fsReadSrt('s/bin.dat'))+','+api.fsReadSrt('s/ok.srt').cues[0].text+','+err(()=>api.fsReadSrt('s'))+','+err(()=>api.fsReadSrt('nope'))+','+err(()=>api.fsReadSrt('dangle'))+','+err(()=>api.fsReadSrt('loop')))")
    "EINVAL:2,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,\"1\\n00:00:00,000 --> 00:00:01,500\\nA\\n\\n\",EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 96: fsReadVtt/fsWriteVtt
     WebVTT subtitle face. *)
  check_glue "vtt96 read header blocks write"
    lk55_src
    (shim_js
     ^ "const VTT='WEBVTT - title\\n\\nNOTE comment\\nmore\\n\\nSTYLE\\n::cue { color: lime }\\n\\nREGION\\nid:fred\\n\\ncue-1\\n00:01.000 --> 00:02.500 align:start\\n<v Bob>Hello</v>\\nsecond\\n\\n01:02:03.250 --> 01:02:04.000\\nNo id\\n\\n90:00.000 --> 90:01.500\\nLong minutes\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'vtt96a',webFsFiles:{'s/a.vtt':VTT,'s/empty.vtt':'WEBVTT\\n'}});"
     ^ "const r=api.fsReadVtt('s/a.vtt');const c=r.cues;"
     ^ "const w=api.fsWriteVtt('s/out.vtt',r);"
     ^ "const back=api.fsReadVtt('s/out.vtt');"
     ^ "const w2=api.fsWriteVtt('s/crlf.vtt',[{id:'x',startMs:0,end:'00:01.500',text:'One\\nTwo'}],{lineEnding:'\\r\\n'});"
     ^ "console.log([r.header,r.notes.length,JSON.stringify(r.notes[0]),r.styles[0],r.regions[0],r.cueCount,r.blockCount,c[0].id,c[0].startMs,c[0].endMs,c[0].settings,JSON.stringify(c[0].text),c[1].id,c[1].start,c[2].start,api.fsReadVtt('s/empty.vtt').cueCount,api.fsReadVtt('s/empty.vtt').header,w.created+'/'+w.cueCount+'/'+w.blockCount,JSON.stringify(w.text),back.cues[0].id,back.cues[2].start,JSON.stringify(w2.text)].join('|'))")
    "- title|1|\"NOTE comment\\nmore\"|::cue { color: lime }|id:fred|3|6|cue-1|1000|2500|align:start|\"<v Bob>Hello</v>\\nsecond\"||01:02:03.250|01:30:00.000|0||true/3/6|\"WEBVTT - title\\n\\nNOTE comment\\nmore\\n\\nSTYLE\\n::cue { color: lime }\\n\\nREGION\\nid:fred\\n\\ncue-1\\n00:01.000 --> 00:02.500 align:start\\n<v Bob>Hello</v>\\nsecond\\n\\n01:02:03.250 --> 01:02:04.000\\nNo id\\n\\n01:30:00.000 --> 01:30:01.500\\nLong minutes\\n\"|cue-1|01:30:00.000|\"WEBVTT\\r\\n\\r\\nx\\r\\n00:00.000 --> 00:01.500\\r\\nOne\\r\\nTwo\\r\\n\"";
  check_glue "vtt96 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const VTT='WEBVTT\\n\\n00:01.000 --> 00:02.000\\nA\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'vtt96b',webFsFiles:{'s/list.vtt':VTT}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('list.vtt','s/link.vtt');"
     ^ "api.fsLink('s/list.vtt','s/hard.vtt');"
     ^ "api.fsChmod('s/list.vtt',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteVtt('s/link.vtt',[{startMs:0,endMs:1000,text:'B'}]);"
     ^ "const w2=api.fsWriteVtt('new/deep/cfg.vtt',[{startMs:0,endMs:1000,text:'C'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadVtt('s/list.vtt').cues[0].text+','+api.fsReadVtt('s/hard.vtt').cues[0].text+','+api.fsStat('s/list.vtt').mode.toString(8)+','+w2.created+','+api.fsReadVtt('new/deep/cfg.vtt').cues[0].text+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/list.vtt|modify:s/hard.vtt|create:new|create:new/deep|create:new/deep/cfg.vtt";
  check_glue "vtt96 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const VTT='WEBVTT\\n\\n00:01.000 --> 00:02.000\\nA\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'vtt96c',webFsFiles:{'s/ok.vtt':VTT,'s/nohead.vtt':'00:01.000 --> 00:02.000\\nX\\n','s/badtime.vtt':'WEBVTT\\n\\n00:61.000 --> 01:02.000\\nX\\n','s/rev.vtt':'WEBVTT\\n\\n00:02.000 --> 00:02.000\\nX\\n','s/notext.vtt':'WEBVTT\\n\\n00:01.000 --> 00:02.000\\n','s/idonly.vtt':'WEBVTT\\n\\nonly-id\\n','s/blank.vtt':''}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadVtt('s/nohead.vtt'))+','+err(()=>api.fsReadVtt('s/badtime.vtt'))+','+err(()=>api.fsReadVtt('s/rev.vtt'))+','+err(()=>api.fsReadVtt('s/notext.vtt'))+','+err(()=>api.fsReadVtt('s/idonly.vtt'))+','+err(()=>api.fsReadVtt('s/blank.vtt'))+','+err(()=>api.fsWriteVtt('s/ok.vtt',[{startMs:5,endMs:5,text:'x'}]))+','+err(()=>api.fsWriteVtt('s/ok.vtt',[{id:'a --> b',startMs:0,endMs:1000,text:'x'}]))+','+err(()=>api.fsWriteVtt('s/ok.vtt',[{startMs:0,endMs:1000,text:'a\\n\\nb'}]))+','+err(()=>api.fsWriteVtt('s/ok.vtt',{cues:[],notes:['hello']}))+','+JSON.stringify(api.fsWriteVtt('s/crlf.vtt',[{startMs:0,endMs:1500,text:'A'}],{lineEnding:'\\r\\n'}).text)+','+err(()=>api.fsWriteVtt('s/ok.vtt',[{startMs:0,endMs:1,text:'x'}],{lineEnding:'x'}))+','+err(()=>api.fsReadVtt('s/ok.vtt',{maxCues:0}))+','+err(()=>api.fsReadVtt('s/ok.vtt',{maxBlocks:0}))+','+err(()=>api.fsReadVtt('s/ok.vtt',{maxBytes:2}))+','+err(()=>api.fsReadVtt('s/bin.dat'))+','+api.fsReadVtt('s/ok.vtt').cues[0].text+','+err(()=>api.fsReadVtt('s'))+','+err(()=>api.fsReadVtt('nope'))+','+err(()=>api.fsReadVtt('dangle'))+','+err(()=>api.fsReadVtt('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,\"WEBVTT\\r\\n\\r\\n00:00.000 --> 00:01.500\\r\\nA\\r\\n\",EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 97: fsReadAss/fsWriteAss
     ASS/SSA subtitle face. *)
  check_glue "ass97 read sections write"
    lk55_src
    (shim_js
     ^ "const ASS='[Script Info]\\nTitle: My Show\\nScriptType: v4.00+\\n\\n[V4+ Styles]\\nFormat: Name, Fontname, Fontsize\\nStyle: Default,Arial,20\\nStyle: Alt,Georgia,24\\n\\n[Events]\\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\\nDialogue: 0,0:00:01.00,0:00:02.50,Default,Bob,0,0,0,,Hello, world\\nComment: 0,0:00:03.00,0:00:04.25,Alt,,0,0,0,,note\\n\\n[Custom]\\nRaw: keep\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ass97a',webFsFiles:{'s/a.ass':ASS}});"
     ^ "const r=api.fsReadAss('s/a.ass');const e=r.events;"
     ^ "const w=api.fsWriteAss('s/out.ass',r);"
     ^ "const back=api.fsReadAss('s/out.ass');"
     ^ "const w2=api.fsWriteAss('s/lf.ass',[{startMs:0,end:'0:00:01.50',text:'One, two'}],{lineEnding:'\\n'});"
     ^ "console.log([r.info.title,r.info.scripttype,r.styleFormat.join('/'),r.styles[1].name+'/'+r.styles[1].fontsize,r.styleCount,r.eventCount,r.sectionCount,e[0].kind,e[0].startMs,e[0].endMs,e[0].name,JSON.stringify(e[0].text),e[1].kind,e[1].end,r.extraSections[0].name+'/'+r.extraSections[0].lines[0],w.created+'/'+w.styleCount+'/'+w.eventCount+'/'+w.sectionCount,JSON.stringify(w.text),back.events[0].text,back.extraSections[0].lines[0],JSON.stringify(w2.text)].join('|'))")
    "My Show|v4.00+|Name/Fontname/Fontsize|Alt/24|2|2|4|Dialogue|1000|2500|Bob|\"Hello, world\"|Comment|0:00:04.25|Custom/Raw: keep|true/2/2/4|\"[Script Info]\\r\\nTitle: My Show\\r\\nScriptType: v4.00+\\r\\n\\r\\n[V4+ Styles]\\r\\nFormat: Name, Fontname, Fontsize\\r\\nStyle: Default,Arial,20\\r\\nStyle: Alt,Georgia,24\\r\\n\\r\\n[Events]\\r\\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\\r\\nDialogue: 0,0:00:01.00,0:00:02.50,Default,Bob,0,0,0,,Hello, world\\r\\nComment: 0,0:00:03.00,0:00:04.25,Alt,,0,0,0,,note\\r\\n\\r\\n[Custom]\\r\\nRaw: keep\\r\\n\"|Hello, world|Raw: keep|\"[Script Info]\\nScriptType: v4.00+\\n\\n[Events]\\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\\nDialogue: 0,0:00:00.00,0:00:01.50,Default,,0,0,0,,One, two\\n\"";
  check_glue "ass97 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const ASS='[Events]\\nFormat: Start, End, Text\\nDialogue: 0:00:00.00,0:00:01.00,A\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ass97b',webFsFiles:{'s/list.ass':ASS}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('list.ass','s/link.ass');"
     ^ "api.fsLink('s/list.ass','s/hard.ass');"
     ^ "api.fsChmod('s/list.ass',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteAss('s/link.ass',[{startMs:0,endMs:1000,text:'B'}]);"
     ^ "const w2=api.fsWriteAss('new/deep/cfg.ass',[{startMs:0,endMs:1000,text:'C'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadAss('s/list.ass').events[0].text+','+api.fsReadAss('s/hard.ass').events[0].text+','+api.fsStat('s/list.ass').mode.toString(8)+','+w2.created+','+api.fsReadAss('new/deep/cfg.ass').events[0].text+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/list.ass|modify:s/hard.ass|create:new|create:new/deep|create:new/deep/cfg.ass";
  check_glue "ass97 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const ASS='[Events]\\nFormat: Start, End, Text\\nDialogue: 0:00:00.00,0:00:01.00,A\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ass97c',webFsFiles:{'s/ok.ass':ASS,'s/nosec.ass':'Title: x\\n','s/blank.ass':'','s/dup.ass':'[Events]\\nFormat: Start, End, Text\\n[Events]\\n','s/noformat.ass':'[Events]\\nDialogue: 0,0:00:01.00,0:00:02.00,X\\n','s/badtime.ass':'[Events]\\nFormat: Start, End, Text\\nDialogue: 0:00:61.00,0:01:00.00,X\\n','s/rev.ass':'[Events]\\nFormat: Start, End, Text\\nDialogue: 0:00:02.00,0:00:02.00,X\\n','s/few.ass':'[Events]\\nFormat: Layer, Start, End, Text\\nDialogue: 0,0:00:01.00\\n','s/badinfo.ass':'[Script Info]\\nNoColon\\n','s/badstyle.ass':'[V4+ Styles]\\nFormat: Name, Fontname\\nStyle: Only\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadAss('s/nosec.ass'))+','+err(()=>api.fsReadAss('s/blank.ass'))+','+err(()=>api.fsReadAss('s/dup.ass'))+','+err(()=>api.fsReadAss('s/noformat.ass'))+','+err(()=>api.fsReadAss('s/badtime.ass'))+','+err(()=>api.fsReadAss('s/rev.ass'))+','+err(()=>api.fsReadAss('s/few.ass'))+','+err(()=>api.fsReadAss('s/badinfo.ass'))+','+err(()=>api.fsReadAss('s/badstyle.ass'))+','+err(()=>api.fsWriteAss('s/ok.ass',[{startMs:5,endMs:5,text:'x'}]))+','+err(()=>api.fsWriteAss('s/ok.ass',[{startMs:1,endMs:1000,text:'x'}]))+','+err(()=>api.fsWriteAss('s/ok.ass',[{startMs:0,endMs:1000,text:'a\\nb'}]))+','+err(()=>api.fsWriteAss('s/ok.ass',{events:[],extraSections:[{name:'Events',lines:[]}]}))+','+JSON.stringify(api.fsWriteAss('s/lf.ass',[{startMs:0,endMs:1500,text:'A'}],{lineEnding:'\\n'}).text)+','+err(()=>api.fsWriteAss('s/ok.ass',[{startMs:0,endMs:1000,text:'x'}],{lineEnding:'x'}))+','+err(()=>api.fsReadAss('s/ok.ass',{maxEvents:0}))+','+err(()=>api.fsReadAss('s/ok.ass',{maxBytes:2}))+','+err(()=>api.fsReadAss('s/bin.dat'))+','+api.fsReadAss('s/ok.ass').events[0].text+','+err(()=>api.fsReadAss('s'))+','+err(()=>api.fsReadAss('nope'))+','+err(()=>api.fsReadAss('dangle'))+','+err(()=>api.fsReadAss('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,\"[Script Info]\\nScriptType: v4.00+\\n\\n[Events]\\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\\nDialogue: 0,0:00:00.00,0:00:01.50,Default,,0,0,0,,A\\n\",EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 98: fsReadLrc/fsWriteLrc
     LRC lyrics face. *)
  check_glue "lrc98 read metadata write"
    lk55_src
    (shim_js
     ^ "const LRC='[ti:My Song]\\n[ar:The Artist]\\n[offset:+250]\\n[00:01.00][00:05.50]Hello, world\\n[01:02.345]Second\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'lrc98a',webFsFiles:{'s/a.lrc':LRC}});"
     ^ "const r=api.fsReadLrc('s/a.lrc');"
     ^ "const w=api.fsWriteLrc('s/out.lrc',r);"
     ^ "const back=api.fsReadLrc('s/out.lrc');"
     ^ "const w2=api.fsWriteLrc('s/crlf.lrc',{metadata:{ti:'T'},offsetMs:-100,lines:[{times:[0,'00:10.00'],text:'Chorus'}]},{lineEnding:'\\r\\n'});"
     ^ "console.log([r.info.ti,r.info.ar,r.offsetMs,r.metadata.length,r.lineCount,r.lines[1].time,r.lines[2].timeMs,r.lines[2].time,JSON.stringify(w.text),back.lines[0].text,JSON.stringify(w2.text)].join('|'))")
    "My Song|The Artist|250|3|3|00:05.50|62345|01:02.345|\"[ti:My Song]\\n[ar:The Artist]\\n[offset:+250]\\n[00:01.00]Hello, world\\n[00:05.50]Hello, world\\n[01:02.345]Second\\n\"|Hello, world|\"[ti:T]\\r\\n[offset:-100]\\r\\n[00:00.00][00:10.00]Chorus\\r\\n\"";
  check_glue "lrc98 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const LRC='[00:00.00]A\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'lrc98b',webFsFiles:{'s/list.lrc':LRC}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('list.lrc','s/link.lrc');"
     ^ "api.fsLink('s/list.lrc','s/hard.lrc');"
     ^ "api.fsChmod('s/list.lrc',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteLrc('s/link.lrc',[{timeMs:0,text:'B'}]);"
     ^ "const w2=api.fsWriteLrc('new/deep/cfg.lrc',[{timeMs:0,text:'C'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadLrc('s/list.lrc').lines[0].text+','+api.fsReadLrc('s/hard.lrc').lines[0].text+','+api.fsStat('s/list.lrc').mode.toString(8)+','+w2.created+','+api.fsReadLrc('new/deep/cfg.lrc').lines[0].text+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/list.lrc|modify:s/hard.lrc|create:new|create:new/deep|create:new/deep/cfg.lrc";
  check_glue "lrc98 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const LRC='[00:00.00]A\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'lrc98c',webFsFiles:{'s/ok.lrc':LRC,'s/untimed.lrc':'Hello\\n','s/badsec.lrc':'[00:61.00]X\\n','s/nocolon.lrc':'[ti]\\n','s/metatext.lrc':'[ti:T]words\\n','s/badoffset.lrc':'[offset:soon]\\n','s/dupoffset.lrc':'[offset:1]\\n[offset:2]\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadLrc('s/untimed.lrc'))+','+err(()=>api.fsReadLrc('s/badsec.lrc'))+','+err(()=>api.fsReadLrc('s/nocolon.lrc'))+','+err(()=>api.fsReadLrc('s/metatext.lrc'))+','+err(()=>api.fsReadLrc('s/badoffset.lrc'))+','+err(()=>api.fsReadLrc('s/dupoffset.lrc'))+','+err(()=>api.fsWriteLrc('s/ok.lrc',[{timeMs:-1,text:'x'}]))+','+err(()=>api.fsWriteLrc('s/ok.lrc',[{timeMs:0,time:'00:01.00',text:'x'}]))+','+err(()=>api.fsWriteLrc('s/ok.lrc',[{timeMs:0,text:'[tag]x'}]))+','+err(()=>api.fsWriteLrc('s/ok.lrc',{metadata:[{key:'offset',value:'5'}],offsetMs:6,lines:[]}))+'/'+JSON.stringify(api.fsWriteLrc('s/crlf.lrc',[{timeMs:1500,text:'A'}],{lineEnding:'\\r\\n'}).text)+','+err(()=>api.fsWriteLrc('s/ok.lrc',[{timeMs:0,text:'x'}],{lineEnding:'x'}))+','+err(()=>api.fsReadLrc('s/ok.lrc',{maxLines:0}))+','+err(()=>api.fsReadLrc('s/ok.lrc',{maxBytes:2}))+','+err(()=>api.fsReadLrc('s/bin.dat'))+','+api.fsReadLrc('s/ok.lrc').lines[0].text+','+err(()=>api.fsReadLrc('s'))+','+err(()=>api.fsReadLrc('nope'))+','+err(()=>api.fsReadLrc('dangle'))+','+err(()=>api.fsReadLrc('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL/\"[00:01.50]A\\r\\n\",EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 99: fsReadOpml/fsWriteOpml
     OPML outline/feed face. *)
  check_glue "opml99 read head write"
    lk55_src
    (shim_js
     ^ "const OPML='<?xml version=\"1.0\"?>\\n<opml version=\"2.0\">\\n<head><title>Subs &amp; More</title><ownerName>Jane</ownerName></head>\\n<body><outline text=\"News\"><outline text=\"Feed\" type=\"rss\" xmlUrl=\"http://x.test/feed?a=1&amp;b=2\"/></outline><outline text=\"Solo\"/></body>\\n</opml>\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'opml99a',webFsFiles:{'s/a.opml':OPML}});"
     ^ "const r=api.fsReadOpml('s/a.opml');"
     ^ "const w=api.fsWriteOpml('s/out.opml',r);"
     ^ "const back=api.fsReadOpml('s/out.opml');"
     ^ "const w2=api.fsWriteOpml('s/flat.opml',[{text:'A',type:'rss',xmlUrl:'http://a.test/f',children:[{text:'B'}]}],{indent:0,declaration:false});"
     ^ "console.log([r.version,r.headValues.title,r.headValues.ownerName,r.outlineCount,r.outlines[0].children[0].attributes.xmlUrl,JSON.stringify(w.text),back.outlines[1].text,JSON.stringify(w2.text)].join('|'))")
    "2.0|Subs & More|Jane|3|http://x.test/feed?a=1&b=2|\"<?xml version=\\\"1.0\\\" encoding=\\\"UTF-8\\\"?>\\n<opml version=\\\"2.0\\\">\\n  <head>\\n    <title>Subs &amp; More</title>\\n    <ownerName>Jane</ownerName>\\n  </head>\\n  <body>\\n    <outline text=\\\"News\\\">\\n      <outline text=\\\"Feed\\\" type=\\\"rss\\\" xmlUrl=\\\"http://x.test/feed?a=1&amp;b=2\\\"/>\\n    </outline>\\n    <outline text=\\\"Solo\\\"/>\\n  </body>\\n</opml>\\n\"|Solo|\"<opml version=\\\"2.0\\\">\\n<head/>\\n<body>\\n<outline text=\\\"A\\\" type=\\\"rss\\\" xmlUrl=\\\"http://a.test/f\\\">\\n<outline text=\\\"B\\\"/>\\n</outline>\\n</body>\\n</opml>\\n\"";
  check_glue "opml99 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const OPML='<opml version=\"2.0\"><body><outline text=\"A\"/></body></opml>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'opml99b',webFsFiles:{'s/list.opml':OPML}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('list.opml','s/link.opml');"
     ^ "api.fsLink('s/list.opml','s/hard.opml');"
     ^ "api.fsChmod('s/list.opml',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteOpml('s/link.opml',[{text:'B'}]);"
     ^ "const w2=api.fsWriteOpml('new/deep/cfg.opml',[{text:'C'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadOpml('s/list.opml').outlines[0].text+','+api.fsReadOpml('s/hard.opml').outlines[0].text+','+api.fsStat('s/list.opml').mode.toString(8)+','+w2.created+','+api.fsReadOpml('new/deep/cfg.opml').outlines[0].text+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/list.opml|modify:s/hard.opml|create:new|create:new/deep|create:new/deep/cfg.opml";
  check_glue "opml99 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const OPML='<opml version=\"2.0\"><body><outline text=\"A\"><outline text=\"B\"/></outline></body></opml>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'opml99c',webFsFiles:{'s/ok.opml':OPML,'s/root.opml':'<rss><body/></rss>','s/nobody.opml':'<opml><head/></opml>','s/order.opml':'<opml><body/><head/></opml>','s/notext.opml':'<opml><body><outline type=\"rss\"/></body></opml>','s/badchild.opml':'<opml><body><feed text=\"x\"/></body></opml>','s/doctype.opml':'<!DOCTYPE opml><opml><body/></opml>'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadOpml('s/doctype.opml'))+','+err(()=>api.fsReadOpml('s/root.opml'))+','+err(()=>api.fsReadOpml('s/nobody.opml'))+','+err(()=>api.fsReadOpml('s/order.opml'))+','+err(()=>api.fsReadOpml('s/notext.opml'))+','+err(()=>api.fsReadOpml('s/badchild.opml'))+','+err(()=>api.fsWriteOpml('s/ok.opml',[{type:'rss'}]))+','+err(()=>api.fsWriteOpml('s/ok.opml',[{text:'A',attributes:{text:'B'}}]))+','+err(()=>api.fsWriteOpml('s/ok.opml',[{text:'A',xmlUrl:'u',attributes:{xmlUrl:'v'}}]))+'/'+JSON.stringify(api.fsWriteOpml('s/flat.opml',[{text:'A'}],{indent:0,declaration:false}).text)+','+err(()=>api.fsWriteOpml('s/ok.opml',[{text:'A'}],{indent:9}))+','+err(()=>api.fsReadOpml('s/ok.opml',{maxOutlines:1}))+','+err(()=>api.fsReadOpml('s/ok.opml',{maxDepth:1}))+','+err(()=>api.fsReadOpml('s/ok.opml',{maxBytes:2}))+','+err(()=>api.fsReadOpml('s/bin.dat'))+','+api.fsReadOpml('s/ok.opml').outlines[0].text+','+err(()=>api.fsReadOpml('s'))+','+err(()=>api.fsReadOpml('nope'))+','+err(()=>api.fsReadOpml('dangle'))+','+err(()=>api.fsReadOpml('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL/\"<opml version=\\\"2.0\\\">\\n<head/>\\n<body>\\n<outline text=\\\"A\\\"/>\\n</body>\\n</opml>\\n\",EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 100: fsReadRss/fsWriteRss RSS feed face. *)
  check_glue "rss100 read channel write"
    lk55_src
    (shim_js
     ^ "const RSS='<?xml version=\"1.0\"?>\\n<rss version=\"2.0\"><channel><title>News &amp; More</title><category>Tech</category><category>World</category><image><url>http://x.test/i.png</url></image><item><title>Post</title><guid isPermaLink=\"false\">id-1</guid></item><item><title>Two</title></item></channel></rss>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'rss100a',webFsFiles:{'s/a.rss':RSS}});"
     ^ "const r=api.fsReadRss('s/a.rss');"
     ^ "const w=api.fsWriteRss('s/out.rss',r);"
     ^ "const back=api.fsReadRss('s/out.rss');"
     ^ "const w2=api.fsWriteRss('s/flat.rss',{channel:{title:'T'},items:[{title:'A',guid:{attributes:{isPermaLink:false},text:'g1'},category:['X','Y']}]},{indent:0,declaration:false});"
     ^ "console.log([r.version,r.channel.values.title,r.channel.values.category.join('+'),r.channel.elements.find(e=>e.name==='image').children[0].text,r.itemCount,r.items[0].elements[1].attributes.isPermaLink,JSON.stringify(w.text),back.items[1].values.title,JSON.stringify(w2.text)].join('|'))")
    "2.0|News & More|Tech+World|http://x.test/i.png|2|false|\"<?xml version=\\\"1.0\\\" encoding=\\\"UTF-8\\\"?>\\n<rss version=\\\"2.0\\\">\\n  <channel>\\n    <title>News &amp; More</title>\\n    <category>Tech</category>\\n    <category>World</category>\\n    <image>\\n      <url>http://x.test/i.png</url>\\n    </image>\\n    <item>\\n      <title>Post</title>\\n      <guid isPermaLink=\\\"false\\\">id-1</guid>\\n    </item>\\n    <item>\\n      <title>Two</title>\\n    </item>\\n  </channel>\\n</rss>\\n\"|Two|\"<rss version=\\\"2.0\\\">\\n<channel>\\n<title>T</title>\\n<item>\\n<title>A</title>\\n<guid isPermaLink=\\\"false\\\">g1</guid>\\n<category>X</category>\\n<category>Y</category>\\n</item>\\n</channel>\\n</rss>\\n\"";
  check_glue "rss100 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const RSS='<rss version=\"2.0\"><channel><title>A</title><item><title>I</title></item></channel></rss>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'rss100b',webFsFiles:{'s/feed.rss':RSS}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('feed.rss','s/link.rss');"
     ^ "api.fsLink('s/feed.rss','s/hard.rss');"
     ^ "api.fsChmod('s/feed.rss',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteRss('s/link.rss',[{title:'B'}]);"
     ^ "const w2=api.fsWriteRss('new/deep/cfg.rss',[{title:'C'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadRss('s/feed.rss').items[0].values.title+','+api.fsReadRss('s/hard.rss').items[0].values.title+','+api.fsStat('s/feed.rss').mode.toString(8)+','+w2.created+','+api.fsReadRss('new/deep/cfg.rss').items[0].values.title+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/feed.rss|modify:s/hard.rss|create:new|create:new/deep|create:new/deep/cfg.rss";
  check_glue "rss100 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const RSS='<rss version=\"2.0\"><channel><title>A</title><image><url>u</url></image><item><title>I</title></item><item><title>J</title></item></channel></rss>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'rss100c',webFsFiles:{'s/ok.rss':RSS,'s/root.rss':'<feed><channel/></feed>','s/nochan.rss':'<rss version=\"2.0\"></rss>','s/twochan.rss':'<rss><channel/><channel/></rss>','s/chantext.rss':'<rss><channel>hi</channel></rss>','s/itemtext.rss':'<rss><channel><item>hi</item></channel></rss>','s/doctype.rss':'<!DOCTYPE rss><rss><channel/></rss>'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadRss('s/doctype.rss'))+','+err(()=>api.fsReadRss('s/root.rss'))+','+err(()=>api.fsReadRss('s/nochan.rss'))+','+err(()=>api.fsReadRss('s/twochan.rss'))+','+err(()=>api.fsReadRss('s/chantext.rss'))+','+err(()=>api.fsReadRss('s/itemtext.rss'))+','+err(()=>api.fsWriteRss('s/ok.rss',{attributes:{version:'1.0'},items:[]}))+','+err(()=>api.fsWriteRss('s/ok.rss',{channel:{elements:[{name:'title',text:'A'}],values:{title:'B'}},items:[]}))+'/'+JSON.stringify(api.fsWriteRss('s/flat.rss',[{title:'A'}],{indent:0,declaration:false}).text)+','+err(()=>api.fsWriteRss('s/ok.rss',[{title:'A'}],{indent:9}))+','+err(()=>api.fsReadRss('s/ok.rss',{maxItems:1}))+','+err(()=>api.fsReadRss('s/ok.rss',{maxDepth:1}))+','+err(()=>api.fsReadRss('s/ok.rss',{maxBytes:2}))+','+err(()=>api.fsReadRss('s/bin.dat'))+','+api.fsReadRss('s/ok.rss').channel.values.title+','+err(()=>api.fsReadRss('s'))+','+err(()=>api.fsReadRss('nope'))+','+err(()=>api.fsReadRss('dangle'))+','+err(()=>api.fsReadRss('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL/\"<rss version=\\\"2.0\\\">\\n<channel>\\n<item>\\n<title>A</title>\\n</item>\\n</channel>\\n</rss>\\n\",EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 101: fsReadAtom/fsWriteAtom Atom feed face. *)
  check_glue "atom101 read feed write"
    lk55_src
    (shim_js
     ^ "const ATOM='<?xml version=\"1.0\"?>\\n<feed xmlns=\"http://www.w3.org/2005/Atom\"><title>News &amp; More</title><link href=\"http://x.test/\" rel=\"self\"/><category term=\"Tech\"/><category term=\"World\"/><author><name>Ann</name></author><entry><title>Post</title><link href=\"http://x.test/1\"/></entry><entry><title>Two</title></entry></feed>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'atom101a',webFsFiles:{'s/a.atom':ATOM}});"
     ^ "const r=api.fsReadAtom('s/a.atom');"
     ^ "const w=api.fsWriteAtom('s/out.atom',r);"
     ^ "const back=api.fsReadAtom('s/out.atom');"
     ^ "const w2=api.fsWriteAtom('s/flat.atom',{feed:{title:'T',links:[{href:'http://t.test/',rel:'self'}]},entries:[{title:'A',link:{attributes:{href:'http://t.test/1'}}}]},{indent:0,declaration:false});"
     ^ "console.log([r.attributes.xmlns,r.feed.values.title,r.feed.links[0].href+'/'+r.feed.links[0].rel,r.feed.elements.find(e=>e.name==='author').children[0].text,r.entryCount,r.entries[0].links[0].href,JSON.stringify(w.text),back.entries[1].values.title,JSON.stringify(w2.text)].join('|'))")
    "http://www.w3.org/2005/Atom|News & More|http://x.test//self|Ann|2|http://x.test/1|\"<?xml version=\\\"1.0\\\" encoding=\\\"UTF-8\\\"?>\\n<feed xmlns=\\\"http://www.w3.org/2005/Atom\\\">\\n  <title>News &amp; More</title>\\n  <link href=\\\"http://x.test/\\\" rel=\\\"self\\\"/>\\n  <category term=\\\"Tech\\\"/>\\n  <category term=\\\"World\\\"/>\\n  <author>\\n    <name>Ann</name>\\n  </author>\\n  <entry>\\n    <title>Post</title>\\n    <link href=\\\"http://x.test/1\\\"/>\\n  </entry>\\n  <entry>\\n    <title>Two</title>\\n  </entry>\\n</feed>\\n\"|Two|\"<feed xmlns=\\\"http://www.w3.org/2005/Atom\\\">\\n<title>T</title>\\n<link href=\\\"http://t.test/\\\" rel=\\\"self\\\"/>\\n<entry>\\n<title>A</title>\\n<link href=\\\"http://t.test/1\\\"/>\\n</entry>\\n</feed>\\n\"";
  check_glue "atom101 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const ATOM='<feed xmlns=\"http://www.w3.org/2005/Atom\"><title>A</title><entry><title>I</title></entry></feed>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'atom101b',webFsFiles:{'s/feed.atom':ATOM}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('feed.atom','s/link.atom');"
     ^ "api.fsLink('s/feed.atom','s/hard.atom');"
     ^ "api.fsChmod('s/feed.atom',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteAtom('s/link.atom',[{title:'B'}]);"
     ^ "const w2=api.fsWriteAtom('new/deep/cfg.atom',[{title:'C'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadAtom('s/feed.atom').entries[0].values.title+','+api.fsReadAtom('s/hard.atom').entries[0].values.title+','+api.fsStat('s/feed.atom').mode.toString(8)+','+w2.created+','+api.fsReadAtom('new/deep/cfg.atom').entries[0].values.title+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/feed.atom|modify:s/hard.atom|create:new|create:new/deep|create:new/deep/cfg.atom";
  check_glue "atom101 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const ATOM='<feed xmlns=\"http://www.w3.org/2005/Atom\"><title>A</title><author><name>Ann</name></author><entry><title>I</title></entry><entry><title>J</title></entry></feed>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'atom101c',webFsFiles:{'s/ok.atom':ATOM,'s/root.atom':'<rss><channel/></rss>','s/feedtext.atom':'<feed>hi<title>T</title></feed>','s/entrytext.atom':'<feed><entry>hi</entry></feed>','s/doctype.atom':'<!DOCTYPE feed><feed><title>T</title></feed>'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const errL=(fn)=>{try{fn();return 'none'}catch(e){return e.code+':'+e.line}};"
     ^ "console.log(errL(()=>api.fsReadAtom('s/doctype.atom'))+','+err(()=>api.fsReadAtom('s/root.atom'))+','+err(()=>api.fsReadAtom('s/feedtext.atom'))+','+err(()=>api.fsReadAtom('s/entrytext.atom'))+','+err(()=>api.fsWriteAtom('s/ok.atom',{attributes:{xmlns:'a'},feed:{attributes:{xmlns:'b'}},entries:[]}))+','+err(()=>api.fsWriteAtom('s/ok.atom',{feed:{elements:[{name:'title',text:'A'}],values:{title:'B'}},entries:[]}))+','+err(()=>api.fsWriteAtom('s/ok.atom',{feed:{elements:[{name:'link',attributes:{href:'u'}}],links:[{href:'v'}]},entries:[]}))+'/'+JSON.stringify(api.fsWriteAtom('s/flat.atom',[{title:'A'}],{indent:0,declaration:false}).text)+','+err(()=>api.fsWriteAtom('s/ok.atom',[{title:'A'}],{indent:9}))+','+err(()=>api.fsReadAtom('s/ok.atom',{maxEntries:1}))+','+err(()=>api.fsReadAtom('s/ok.atom',{maxDepth:1}))+','+err(()=>api.fsReadAtom('s/ok.atom',{maxBytes:2}))+','+err(()=>api.fsReadAtom('s/bin.dat'))+','+api.fsReadAtom('s/ok.atom').feed.values.title+','+err(()=>api.fsReadAtom('s'))+','+err(()=>api.fsReadAtom('nope'))+','+err(()=>api.fsReadAtom('dangle'))+','+err(()=>api.fsReadAtom('loop')))")
    "EINVAL:1,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL/\"<feed xmlns=\\\"http://www.w3.org/2005/Atom\\\">\\n<entry>\\n<title>A</title>\\n</entry>\\n</feed>\\n\",EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 102: fsReadJsonFeed/fsWriteJsonFeed JSON Feed face. *)
  check_glue "jsonfeed102 read feed write"
    lk55_src
    (shim_js
     ^ "const FEED=JSON.stringify({version:'https://jsonfeed.org/version/1.1',title:'News',home_page_url:'http://x.test/',authors:[{name:'Ann'}],_ext:{a:1},items:[{id:'1',title:'Post',content_text:'hi',tags:['Tech','World'],date_published:'2026-12-29T01:02:03+08:00'},{id:2,content_html:'<p>two</p>'}]});"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'jf102a',webFsFiles:{'s/a.json':FEED}});"
     ^ "const r=api.fsReadJsonFeed('s/a.json');"
     ^ "const w=api.fsWriteJsonFeed('s/out.json',r,{indent:0});"
     ^ "const back=api.fsReadJsonFeed('s/out.json');"
     ^ "const w2=api.fsWriteJsonFeed('s/arr.json',[{id:'x',content_text:'Solo'}],{title:'Arr',indent:0});"
     ^ "console.log([r.version,r.title,r.items[0].tags.join('/'),r.feed._ext.a,r.itemCount,JSON.stringify(w.text),back.items[1].id,JSON.stringify(w2.text)].join('|'))")
    "https://jsonfeed.org/version/1.1|News|Tech/World|1|2|\"{\\\"version\\\":\\\"https://jsonfeed.org/version/1.1\\\",\\\"title\\\":\\\"News\\\",\\\"home_page_url\\\":\\\"http://x.test/\\\",\\\"authors\\\":[{\\\"name\\\":\\\"Ann\\\"}],\\\"_ext\\\":{\\\"a\\\":1},\\\"items\\\":[{\\\"id\\\":\\\"1\\\",\\\"title\\\":\\\"Post\\\",\\\"content_text\\\":\\\"hi\\\",\\\"tags\\\":[\\\"Tech\\\",\\\"World\\\"],\\\"date_published\\\":\\\"2026-12-29T01:02:03+08:00\\\"},{\\\"id\\\":2,\\\"content_html\\\":\\\"<p>two</p>\\\"}]}\\n\"|2|\"{\\\"version\\\":\\\"https://jsonfeed.org/version/1.1\\\",\\\"title\\\":\\\"Arr\\\",\\\"items\\\":[{\\\"id\\\":\\\"x\\\",\\\"content_text\\\":\\\"Solo\\\"}]}\\n\"";
  check_glue "jsonfeed102 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const FEED=JSON.stringify({version:'https://jsonfeed.org/version/1.1',title:'A',items:[{id:'1',content_text:'I'}]});"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'jf102b',webFsFiles:{'s/feed.json':FEED}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('feed.json','s/link.json');"
     ^ "api.fsLink('s/feed.json','s/hard.json');"
     ^ "api.fsChmod('s/feed.json',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteJsonFeed('s/link.json',[{id:'b',content_text:'B'}],{title:'B'});"
     ^ "const w2=api.fsWriteJsonFeed('new/deep/cfg.json',[{id:'c',content_text:'C'}],{title:'C',createParents:true});"
     ^ "console.log(w.created+','+api.fsReadJsonFeed('s/feed.json').title+','+api.fsReadJsonFeed('s/hard.json').title+','+api.fsStat('s/feed.json').mode.toString(8)+','+w2.created+','+api.fsReadJsonFeed('new/deep/cfg.json').title+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/feed.json|modify:s/hard.json|create:new|create:new/deep|create:new/deep/cfg.json";
  check_glue "jsonfeed102 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const FEED=JSON.stringify({version:'https://jsonfeed.org/version/1.1',title:'A',_ext:{a:{b:1}},items:[{id:'1',content_text:'I'},{id:'2',content_text:'J'}]});"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'jf102c',webFsFiles:{'s/ok.json':FEED,'s/badver.json':'{\\\"version\\\":\\\"1.1\\\",\\\"title\\\":\\\"T\\\",\\\"items\\\":[]}','s/noid.json':'{\\\"version\\\":\\\"https://jsonfeed.org/version/1.1\\\",\\\"title\\\":\\\"T\\\",\\\"items\\\":[{\\\"content_text\\\":\\\"x\\\"}]}','s/nocontent.json':'{\\\"version\\\":\\\"https://jsonfeed.org/version/1.1\\\",\\\"title\\\":\\\"T\\\",\\\"items\\\":[{\\\"id\\\":\\\"1\\\"}]}','s/baddate.json':'{\\\"version\\\":\\\"https://jsonfeed.org/version/1.1\\\",\\\"title\\\":\\\"T\\\",\\\"items\\\":[{\\\"id\\\":\\\"1\\\",\\\"content_text\\\":\\\"x\\\",\\\"date_published\\\":\\\"yesterday\\\"}]}','s/syntax.json':'{oops'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadJsonFeed('s/badver.json'))+','+err(()=>api.fsReadJsonFeed('s/noid.json'))+','+err(()=>api.fsReadJsonFeed('s/nocontent.json'))+','+err(()=>api.fsReadJsonFeed('s/baddate.json'))+','+err(()=>api.fsReadJsonFeed('s/syntax.json'))+','+err(()=>api.fsWriteJsonFeed('s/ok.json',{title:'T',items:[{id:'1'}]}))+','+err(()=>api.fsWriteJsonFeed('s/ok.json',[{id:'1',content_text:'x'}]))+','+err(()=>api.fsWriteJsonFeed('s/ok.json',{title:'A',items:[]},{title:'B'}))+','+err(()=>api.fsWriteJsonFeed('s/ok.json',{feed:{title:'T',items:[{id:'1',content_text:'a'}]},items:[{id:'2',content_text:'b'}]}))+'/'+JSON.stringify(api.fsWriteJsonFeed('s/arr.json',[{id:'x',content_text:'Solo'}],{title:'Arr',indent:0}).text)+','+err(()=>api.fsWriteJsonFeed('s/ok.json',{title:'T',items:[]},{indent:11}))+','+err(()=>api.fsReadJsonFeed('s/ok.json',{maxItems:1}))+','+err(()=>api.fsReadJsonFeed('s/ok.json',{maxDepth:2}))+','+err(()=>api.fsReadJsonFeed('s/ok.json',{maxBytes:2}))+','+err(()=>api.fsReadJsonFeed('s/bin.dat'))+','+api.fsReadJsonFeed('s/ok.json').title+','+err(()=>api.fsReadJsonFeed('s'))+','+err(()=>api.fsReadJsonFeed('nope'))+','+err(()=>api.fsReadJsonFeed('dangle'))+','+err(()=>api.fsReadJsonFeed('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL/\"{\\\"version\\\":\\\"https://jsonfeed.org/version/1.1\\\",\\\"title\\\":\\\"Arr\\\",\\\"items\\\":[{\\\"id\\\":\\\"x\\\",\\\"content_text\\\":\\\"Solo\\\"}]}\\n\",EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,A,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 103: fsReadSitemap/fsWriteSitemap sitemap XML face. *)
  check_glue "sitemap103 read urlset index write"
    lk55_src
    (shim_js
     ^ "const SM='<?xml version=\"1.0\" encoding=\"UTF-8\"?><urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\" xmlns:image=\"http://www.google.com/schemas/sitemap-image/1.1\"><url><loc>http://x.test/?a=1&amp;b=2</loc><lastmod>2026-12-29</lastmod><changefreq>daily</changefreq><priority>0.8</priority><image:image><image:loc>http://x.test/i.png</image:loc></image:image></url><url><loc>https://x.test/two</loc></url></urlset>';"
     ^ "const IDX='<sitemapindex xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\"><sitemap><loc>http://x.test/s1.xml</loc><lastmod>2026-12-29T01:02:03+08:00</lastmod></sitemap></sitemapindex>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'sm103a',webFsFiles:{'s/a.xml':SM,'s/idx.xml':IDX}});"
     ^ "const r=api.fsReadSitemap('s/a.xml');"
     ^ "const w=api.fsWriteSitemap('s/out.xml',r);"
     ^ "const back=api.fsReadSitemap('s/out.xml');"
     ^ "const idx=api.fsReadSitemap('s/idx.xml');"
     ^ "const w2=api.fsWriteSitemap('s/arr.xml',['http://x.test/',{loc:'http://x.test/a',priority:'0.5'}],{indent:0,declaration:false});"
     ^ "console.log([r.kind,r.entries[0].loc,r.entries[0].lastmod,r.entries[0].changefreq,r.entries[0].priority,r.entries[0].extensions[0].name,r.entries[0].extensions[0].children[0].text,r.entryCount,w.created,w.kind,back.entries[1].loc,back.entries[1].priority,idx.kind,idx.entries[0].loc,idx.entries[0].changefreq,JSON.stringify(w2.text)].join('|'))")
    "urlset|http://x.test/?a=1&b=2|2026-12-29|daily|0.8|image:image|http://x.test/i.png|2|true|urlset|https://x.test/two||sitemapindex|http://x.test/s1.xml||\"<urlset xmlns=\\\"http://www.sitemaps.org/schemas/sitemap/0.9\\\">\\n<url>\\n<loc>http://x.test/</loc>\\n</url>\\n<url>\\n<loc>http://x.test/a</loc>\\n<priority>0.5</priority>\\n</url>\\n</urlset>\\n\"";
  check_glue "sitemap103 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const SM='<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\"><url><loc>http://x.test/</loc></url></urlset>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'sm103b',webFsFiles:{'s/map.xml':SM}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('map.xml','s/link.xml');"
     ^ "api.fsLink('s/map.xml','s/hard.xml');"
     ^ "api.fsChmod('s/map.xml',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteSitemap('s/link.xml',[{loc:'http://x.test/b'}]);"
     ^ "const w2=api.fsWriteSitemap('new/deep/map.xml',[{loc:'http://x.test/c'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadSitemap('s/map.xml').entries[0].loc+','+api.fsReadSitemap('s/hard.xml').entries[0].loc+','+api.fsStat('s/map.xml').mode.toString(8)+','+w2.created+','+api.fsReadSitemap('new/deep/map.xml').entries[0].loc+','+seen.join('|'))")
    "false,http://x.test/b,http://x.test/b,640,true,http://x.test/c,modify:s/map.xml|modify:s/hard.xml|create:new|create:new/deep|create:new/deep/map.xml";
  check_glue "sitemap103 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const SM='<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\"><url><loc>http://x.test/</loc></url><url><loc>http://x.test/2</loc></url></urlset>';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'sm103c',webFsFiles:{'s/ok.xml':SM,'s/root.xml':'<feed></feed>','s/noloc.xml':'<urlset><url><priority>0.5</priority></url></urlset>','s/rel.xml':'<urlset><url><loc>/rel</loc></url></urlset>','s/freq.xml':'<urlset><url><loc>http://x.test/</loc><changefreq>sometimes</changefreq></url></urlset>','s/prio.xml':'<urlset><url><loc>http://x.test/</loc><priority>1.5</priority></url></urlset>','s/idxfreq.xml':'<sitemapindex><sitemap><loc>http://x.test/s.xml</loc><changefreq>daily</changefreq></sitemap></sitemapindex>','s/syntax.xml':'<urlset><url>'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsWriteFile('s/bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadSitemap('s/root.xml'))+','+err(()=>api.fsReadSitemap('s/noloc.xml'))+','+err(()=>api.fsReadSitemap('s/rel.xml'))+','+err(()=>api.fsReadSitemap('s/freq.xml'))+','+err(()=>api.fsReadSitemap('s/prio.xml'))+','+err(()=>api.fsReadSitemap('s/idxfreq.xml'))+','+err(()=>api.fsReadSitemap('s/syntax.xml'))+','+err(()=>api.fsWriteSitemap('s/ok.xml',[{loc:'/rel'}]))+','+err(()=>api.fsWriteSitemap('s/ok.xml',{kind:'sitemapindex',urls:[{loc:'http://x.test/'}]}))+','+err(()=>api.fsWriteSitemap('s/ok.xml',{entries:[{loc:'http://x.test/'}],urls:[{loc:'http://x.test/2'}]}))+','+err(()=>api.fsWriteSitemap('s/ok.xml',[{loc:'http://x.test/',bogus:1}]))+','+err(()=>api.fsWriteSitemap('s/ok.xml',[],{indent:9}))+','+err(()=>api.fsReadSitemap('s/ok.xml',{maxUrls:1}))+','+err(()=>api.fsReadSitemap('s/ok.xml',{maxBytes:2}))+','+err(()=>api.fsReadSitemap('s/bin.dat'))+','+api.fsReadSitemap('s/ok.xml').entryCount+','+err(()=>api.fsReadSitemap('s'))+','+err(()=>api.fsReadSitemap('nope'))+','+err(()=>api.fsReadSitemap('dangle'))+','+err(()=>api.fsReadSitemap('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,2,EISDIR,ENOENT,ENOENT,ELOOP";
  (* Cluster 104: runtime memory probe three points. *)
  check_glue "mem104 three points byteLength rss code"
    {|
@const P = utf8:"notes/hello.txt"
@const DATA = utf8:"hello-web"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@main() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&P, 15, &DATA, 9)
    ok = eq st, 0
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'mem104a'});"
     ^ "const s0=api.memSnapshot('instantiate');"
     ^ "const rc=api.instance.exports.main();"
     ^ "const s1=api.memSnapshot('version');"
     ^ "const hold=api.memAlloc(4194304);"
     ^ "const s2=api.memSnapshot('turn');"
     ^ "const rep=api.memReport();"
     ^ "console.log([rc,s0.label,s1.label,s2.label,s1.byteLength>=s0.byteLength,s2.byteLength-s0.byteLength>=4194304,s2.pages*65536===s2.byteLength,s0.codeSectionBytes>0,s0.moduleBytes===bytes.length,s0.rss>0,rep.snapshots.length,rep.deltas.length,rep.deltas[1].byteLengthDelta>=4194304,rep.codeSectionBytes===s0.codeSectionBytes].join('|'))")
    "42|instantiate|version|turn|true|true|true|true|true|true|3|2|true|true";
  check_glue "mem104 sections reset errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'mem104b'});"
     ^ "api.memSnapshot('a');"
     ^ "const rep=api.memReport();"
     ^ "const sum=rep.sections.reduce((x,y)=>x+y.bytes,0);"
     ^ "const code=rep.sections.find((x)=>x.id===10);"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "const bad=err(()=>api.memSnapshot(''))+','+err(()=>api.memSnapshot(7));"
     ^ "api.memReset();"
     ^ "console.log([code.name,code.bytes===rep.codeSectionBytes,sum<=rep.moduleBytes,rep.sections.some((x)=>x.name==='name'||x.id===0),bad,api.memReport().snapshots.length].join('|'))")
    "code|true|true|true|EINVAL,EINVAL|0";
  check_glue "mem104 module source null code rss"
    lk55_src
    ("const g=await import('./glue.mjs');const mod=await g.compileSaWasmModule(bytes);"
     ^ "const api=await instantiateSaWasm(mod,{},['cap_fs'],{localStorage:{getItem:()=>null,setItem:()=>{},removeItem:()=>{},key:()=>null,length:0},fsRoot:'mem104c'});"
     ^ "const s=api.memSnapshot('instantiate');"
     ^ "console.log([s.codeSectionBytes,s.moduleBytes,api.memReport().sections,s.rss>0,s.byteLength>0].join('|'))")
    "|||true|true";
  (* Cluster 105: fsReadRobots/fsWriteRobots robots.txt face. *)
  check_glue "robots105 read groups write"
    lk55_src
    (shim_js
     ^ "const RB='Host: example.test\\nUser-agent: *\\nUser-agent: Googlebot # inline\\nDisallow: /private/\\nAllow: /private/public.html\\nDisallow:\\nCrawl-delay: 2.5\\nX-Custom: abc\\n\\nuser-agent: BadBot\\ndisallow: /\\nSitemap: https://x.test/sitemap.xml\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'rb105a',webFsFiles:{'robots.txt':RB}});"
     ^ "const r=api.fsReadRobots('robots.txt');"
     ^ "const w=api.fsWriteRobots('out.txt',r);"
     ^ "const back=api.fsReadRobots('out.txt');"
     ^ "const w2=api.fsWriteRobots('arr.txt',[{userAgent:'*',disallow:['/tmp/'],allow:['/tmp/ok']}],{lineEnding:'CRLF'});"
     ^ "console.log([r.groupCount,r.ruleCount,r.groups[0].userAgents.join('/'),r.groups[0].rules[0].type+':'+r.groups[0].rules[0].path,r.groups[0].rules[2].path,r.groups[0].crawlDelay,r.groups[0].extensions[0].name+':'+r.groups[0].extensions[0].value,r.groups[1].userAgents[0],r.sitemaps[0],r.extensions[0].name,w.created,JSON.stringify(back.groups)===JSON.stringify(r.groups),JSON.stringify(w2.text)].join('|'))")
    "2|4|*/Googlebot|disallow:/private/||2.5|X-Custom:abc|BadBot|https://x.test/sitemap.xml|Host|true|true|\"User-agent: *\\r\\nAllow: /tmp/ok\\r\\nDisallow: /tmp/\\r\\n\"";
  check_glue "robots105 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'rb105b',webFsFiles:{'s/robots.txt':'User-agent: *\\nDisallow: /a/\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('robots.txt','s/link.txt');"
     ^ "api.fsLink('s/robots.txt','s/hard.txt');"
     ^ "api.fsChmod('s/robots.txt',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteRobots('s/link.txt',[{userAgent:'*',disallow:['/b/']}]);"
     ^ "const w2=api.fsWriteRobots('new/deep/robots.txt',[{userAgent:'Bot',allow:['/']}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadRobots('s/robots.txt').groups[0].rules[0].path+','+api.fsReadRobots('s/hard.txt').groups[0].rules[0].path+','+api.fsStat('s/robots.txt').mode.toString(8)+','+w2.created+','+api.fsReadRobots('new/deep/robots.txt').groups[0].userAgents[0]+','+seen.join('|'))")
    "false,/b/,/b/,640,true,Bot,modify:s/robots.txt|modify:s/hard.txt|create:new|create:new/deep|create:new/deep/robots.txt";
  check_glue "robots105 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'rb105c',webFsFiles:{'ok.txt':'User-agent: *\\nDisallow: /a/\\n\\nUser-agent: B\\nDisallow: /\\n','nocolon.txt':'User-agent *\\n','rulefirst.txt':'Disallow: /\\n','badagent.txt':'User-agent: Bad Bot\\n','relpath.txt':'User-agent: *\\nDisallow: private/\\n','dupdelay.txt':'User-agent: *\\nCrawl-delay: 1\\nCrawl-delay: 2\\n','badsitemap.txt':'Sitemap: /s.xml\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadRobots('nocolon.txt'))+','+err(()=>api.fsReadRobots('rulefirst.txt'))+','+err(()=>api.fsReadRobots('badagent.txt'))+','+err(()=>api.fsReadRobots('relpath.txt'))+','+err(()=>api.fsReadRobots('dupdelay.txt'))+','+err(()=>api.fsReadRobots('badsitemap.txt'))+','+err(()=>api.fsWriteRobots('ok.txt',[{userAgents:['*'],rules:[{type:'block',path:'/'}]}]))+','+err(()=>api.fsWriteRobots('ok.txt',[{userAgents:[]}]))+','+err(()=>api.fsWriteRobots('ok.txt',[{userAgent:'A',userAgents:['B']}]))+','+err(()=>api.fsWriteRobots('ok.txt',[{userAgents:['*'],crawlDelay:-1}]))+','+err(()=>api.fsWriteRobots('ok.txt',{sitemaps:['/rel']}))+','+err(()=>api.fsWriteRobots('ok.txt',[{userAgents:['*'],extensions:[{name:'Allow',value:'/x'}]}]))+','+err(()=>api.fsWriteRobots('ok.txt',[],{lineEnding:'CR'}))+','+err(()=>api.fsReadRobots('ok.txt',{maxGroups:1}))+','+err(()=>api.fsReadRobots('ok.txt',{maxRules:1}))+','+err(()=>api.fsReadRobots('ok.txt',{maxBytes:2}))+','+err(()=>api.fsReadRobots('bin.dat'))+','+api.fsReadRobots('ok.txt').groupCount+','+err(()=>api.fsReadRobots('nope'))+','+err(()=>api.fsReadRobots('dangle'))+','+err(()=>api.fsReadRobots('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,2,ENOENT,ENOENT,ELOOP";
  (* Cluster 106: fsReadGitignore/fsWriteGitignore face. *)
  check_glue "gitignore106 read patterns write"
    lk55_src
    (shim_js
     ^ "const GI='# comment\\n*.log\\n!important.log\\nbuild/\\n/root.txt\\ndoc/frotz\\n\\n**/temp\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'gi106a',webFsFiles:{'.gitignore':GI}});"
     ^ "const r=api.fsReadGitignore('.gitignore');"
     ^ "const w=api.fsWriteGitignore('out.txt',r);"
     ^ "const back=api.fsReadGitignore('out.txt');"
     ^ "const strip=(ps)=>ps.map((p)=>[p.pattern,p.negated,p.dirOnly,p.anchored].join(':')).join('|');"
     ^ "const w2=api.fsWriteGitignore('arr.txt',['*.tmp',{pattern:'dist',dirOnly:true},{pattern:'keep.log',negated:true}],{lineEnding:'CRLF'});"
     ^ "console.log([r.patternCount,r.negatedCount,r.dirOnlyCount,r.anchoredCount,r.commentCount,r.blankCount,r.patterns[1].pattern,r.patterns[2].dirOnly,r.patterns[4].anchored,r.patterns[0].line,w.created,strip(back.patterns)===strip(r.patterns),JSON.stringify(w2.text)].join('|'))")
    "6|1|1|3|1|1|important.log|true|true|2|true|true|\"*.tmp\\r\\ndist/\\r\\n!keep.log\\r\\n\"";
  check_glue "gitignore106 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'gi106b',webFsFiles:{'s/.gitignore':'*.log\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('.gitignore','s/link.txt');"
     ^ "api.fsLink('s/.gitignore','s/hard.txt');"
     ^ "api.fsChmod('s/.gitignore',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteGitignore('s/link.txt',['*.tmp']);"
     ^ "const w2=api.fsWriteGitignore('new/deep/.gitignore',['build/'],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadGitignore('s/.gitignore').patterns[0].pattern+','+api.fsReadGitignore('s/hard.txt').patterns[0].pattern+','+api.fsStat('s/.gitignore').mode.toString(8)+','+w2.created+','+api.fsReadGitignore('new/deep/.gitignore').patterns[0].pattern+','+seen.join('|'))")
    "false,*.tmp,*.tmp,640,true,build,modify:s/.gitignore|modify:s/hard.txt|create:new|create:new/deep|create:new/deep/.gitignore";
  check_glue "gitignore106 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'gi106c',webFsFiles:{'ok.txt':'*.log\\nbuild/\\n','bang.txt':'!\\n','slash.txt':'/\\n','trailbs.txt':'abc\\\\\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadGitignore('bang.txt'))+','+err(()=>api.fsReadGitignore('slash.txt'))+','+err(()=>api.fsReadGitignore('trailbs.txt'))+','+err(()=>api.fsWriteGitignore('ok.txt',['# comment']))+','+err(()=>api.fsWriteGitignore('ok.txt',['']))+','+err(()=>api.fsWriteGitignore('ok.txt',[{pattern:'x/'}]))+','+err(()=>api.fsWriteGitignore('ok.txt',[{pattern:'/x',anchored:false}]))+','+err(()=>api.fsWriteGitignore('ok.txt',[{pattern:'x',bogus:1}]))+','+err(()=>api.fsWriteGitignore('ok.txt',[],{lineEnding:'CR'}))+','+err(()=>api.fsReadGitignore('ok.txt',{maxPatterns:1}))+','+err(()=>api.fsReadGitignore('ok.txt',{maxBytes:2}))+','+err(()=>api.fsReadGitignore('bin.dat'))+','+api.fsReadGitignore('ok.txt').patternCount+','+err(()=>api.fsReadGitignore('nope'))+','+err(()=>api.fsReadGitignore('dangle'))+','+err(()=>api.fsReadGitignore('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,2,ENOENT,ENOENT,ELOOP";
  (* Cluster 107: fsReadDockerignore/fsWriteDockerignore face. *)
  check_glue "dockerignore107 read patterns write"
    lk55_src
    (shim_js
     ^ "const DI='# comment\\n*.log\\n!important.log\\nbuild/\\n/root.txt\\n./doc/frotz\\n  spaced.txt  \\n\\n**/temp\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'di107a',webFsFiles:{'.dockerignore':DI}});"
     ^ "const r=api.fsReadDockerignore('.dockerignore');"
     ^ "const w=api.fsWriteDockerignore('out.txt',r);"
     ^ "const back=api.fsReadDockerignore('out.txt');"
     ^ "const strip=(ps)=>ps.map((p)=>[p.pattern,p.negated,p.dirOnly].join(':')).join('|');"
     ^ "const w2=api.fsWriteDockerignore('arr.txt',['*.tmp',{pattern:'dist',dirOnly:true},{pattern:'keep.log',negated:true}],{lineEnding:'CRLF'});"
     ^ "console.log([r.patternCount,r.negatedCount,r.dirOnlyCount,r.commentCount,r.blankCount,r.patterns[1].pattern,r.patterns[2].dirOnly,r.patterns[3].pattern,r.patterns[5].pattern,r.patterns[0].line,w.created,strip(back.patterns)===strip(r.patterns),JSON.stringify(w2.text)].join('|'))")
    "7|1|1|1|1|important.log|true|root.txt|spaced.txt|2|true|true|\"*.tmp\\r\\ndist/\\r\\n!keep.log\\r\\n\"";
  check_glue "dockerignore107 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'di107b',webFsFiles:{'s/.dockerignore':'*.log\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('.dockerignore','s/link.txt');"
     ^ "api.fsLink('s/.dockerignore','s/hard.txt');"
     ^ "api.fsChmod('s/.dockerignore',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteDockerignore('s/link.txt',['*.tmp']);"
     ^ "const w2=api.fsWriteDockerignore('new/deep/.dockerignore',['build/'],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadDockerignore('s/.dockerignore').patterns[0].pattern+','+api.fsReadDockerignore('s/hard.txt').patterns[0].pattern+','+api.fsStat('s/.dockerignore').mode.toString(8)+','+w2.created+','+api.fsReadDockerignore('new/deep/.dockerignore').patterns[0].pattern+','+seen.join('|'))")
    "false,*.tmp,*.tmp,640,true,build,modify:s/.dockerignore|modify:s/hard.txt|create:new|create:new/deep|create:new/deep/.dockerignore";
  check_glue "dockerignore107 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'di107c',webFsFiles:{'ok.txt':'*.log\\nbuild/\\n','bang.txt':'!\\n','dotdot.txt':'../x\\n','seg.txt':'a//b\\n','trailbs.txt':'abc\\\\\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadDockerignore('bang.txt'))+','+err(()=>api.fsReadDockerignore('dotdot.txt'))+','+err(()=>api.fsReadDockerignore('seg.txt'))+','+err(()=>api.fsReadDockerignore('trailbs.txt'))+','+err(()=>api.fsWriteDockerignore('ok.txt',['# comment']))+','+err(()=>api.fsWriteDockerignore('ok.txt',['']))+','+err(()=>api.fsWriteDockerignore('ok.txt',[{pattern:'x/'}]))+','+err(()=>api.fsWriteDockerignore('ok.txt',[{pattern:'x',anchored:true}]))+','+err(()=>api.fsWriteDockerignore('ok.txt',[{pattern:'x',bogus:1}]))+','+err(()=>api.fsWriteDockerignore('ok.txt',[],{lineEnding:'CR'}))+','+err(()=>api.fsReadDockerignore('ok.txt',{maxPatterns:1}))+','+err(()=>api.fsReadDockerignore('ok.txt',{maxBytes:2}))+','+err(()=>api.fsReadDockerignore('bin.dat'))+','+api.fsReadDockerignore('ok.txt').patternCount+','+err(()=>api.fsReadDockerignore('nope'))+','+err(()=>api.fsReadDockerignore('dangle'))+','+err(()=>api.fsReadDockerignore('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,2,ENOENT,ENOENT,ELOOP";
  (* Cluster 108: fsReadEditorconfig/fsWriteEditorconfig face. *)
  check_glue "editorconfig108 read sections write"
    lk55_src
    (shim_js
     ^ "const EC='# top\\nroot = true\\n\\n[*]\\nindent_style = space\\nindent_size = 2\\n\\n[*.{js,ts}]\\nindent_size = 4\\nmax_line_length = off\\ncustom_key = hello ; kept\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ec108a',webFsFiles:{'.editorconfig':EC}});"
     ^ "const r=api.fsReadEditorconfig('.editorconfig');"
     ^ "const w=api.fsWriteEditorconfig('out.txt',r);"
     ^ "const back=api.fsReadEditorconfig('out.txt');"
     ^ "const w2=api.fsWriteEditorconfig('arr.txt',{root:false,sections:[{name:'*.md',properties:{trim_trailing_whitespace:false,indent_size:'unset'}}]},{lineEnding:'CRLF'});"
     ^ "console.log([r.root,r.sectionCount,r.propertyCount,r.commentCount,r.sections[1].name,r.sections[1].values.indent_size,r.sections[1].values.custom_key,w.created,back.root,back.sections[1].values.max_line_length,JSON.stringify(w2.text)].join('|'))")
    "true|2|6|1|*.{js,ts}|4|hello ; kept|true|true|off|\"root = false\\r\\n\\r\\n[*.md]\\r\\ntrim_trailing_whitespace = false\\r\\nindent_size = unset\\r\\n\"";
  check_glue "editorconfig108 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ec108b',webFsFiles:{'s/.editorconfig':'root = true\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('.editorconfig','s/link.txt');"
     ^ "api.fsLink('s/.editorconfig','s/hard.txt');"
     ^ "api.fsChmod('s/.editorconfig',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteEditorconfig('s/link.txt',{root:true,sections:[{name:'*',properties:{indent_size:2}}]});"
     ^ "const w2=api.fsWriteEditorconfig('new/deep/.editorconfig',[{name:'*.py',properties:{indent_size:4}}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadEditorconfig('s/.editorconfig').sections[0].values.indent_size+','+api.fsReadEditorconfig('s/hard.txt').sections[0].name+','+api.fsStat('s/.editorconfig').mode.toString(8)+','+w2.created+','+api.fsReadEditorconfig('new/deep/.editorconfig').sections[0].name+','+seen.join('|'))")
    "false,2,*,640,true,*.py,modify:s/.editorconfig|modify:s/hard.txt|create:new|create:new/deep|create:new/deep/.editorconfig";
  check_glue "editorconfig108 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ec108c',webFsFiles:{'ok.txt':'root = true\\n[*]\\nindent_size = 2\\n','unclosed.txt':'[*.js\\n','badval.txt':'[*]\\nindent_style = banana\\n','nosep.txt':'[*]\\nindent_size 2\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadEditorconfig('unclosed.txt'))+','+err(()=>api.fsReadEditorconfig('badval.txt'))+','+err(()=>api.fsReadEditorconfig('nosep.txt'))+','+err(()=>api.fsWriteEditorconfig('ok.txt',{root:true,preamble:{root:'false'}}))+','+err(()=>api.fsWriteEditorconfig('ok.txt',[{name:'*',properties:{indent_style:'x'}}]))+','+err(()=>api.fsWriteEditorconfig('ok.txt',[{name:'',properties:{}}]))+','+err(()=>api.fsWriteEditorconfig('ok.txt',[{name:'*',bogus:1}]))+','+err(()=>api.fsWriteEditorconfig('ok.txt',[],{lineEnding:'CR'}))+','+err(()=>api.fsReadEditorconfig('ok.txt',{maxSections:0}))+','+err(()=>api.fsReadEditorconfig('ok.txt',{maxProperties:1}))+','+err(()=>api.fsReadEditorconfig('ok.txt',{maxBytes:2}))+','+err(()=>api.fsReadEditorconfig('bin.dat'))+','+api.fsReadEditorconfig('ok.txt').sectionCount+','+err(()=>api.fsReadEditorconfig('nope'))+','+err(()=>api.fsReadEditorconfig('dangle'))+','+err(()=>api.fsReadEditorconfig('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,ENOENT,ENOENT,ELOOP";
  (* Cluster 109: fsReadGitattributes/fsWriteGitattributes face. *)
  check_glue "gitattributes109 read macros write"
    lk55_src
    (shim_js
     ^ "const GA='# top\\n[attr]mylang diff=python merge=union\\n*.txt text eol=lf\\n*.bin binary\\n*.md text diff -ident !custom\\n/docs/** export-ignore\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ga109a',webFsFiles:{'.gitattributes':GA}});"
     ^ "const r=api.fsReadGitattributes('.gitattributes');"
     ^ "const w=api.fsWriteGitattributes('out.txt',r);"
     ^ "const back=api.fsReadGitattributes('out.txt');"
     ^ "const w2=api.fsWriteGitattributes('arr.txt',{macros:[{name:'img',attributes:{binary:true}}],entries:[{pattern:'*.jpg',attributes:['img']}]},{lineEnding:'CRLF'});"
     ^ "console.log([r.entryCount,r.macroCount,r.attributeCount,r.commentCount,r.macros[0].name,r.entries[2].values.ident,r.entries[2].values.custom,r.entries[3].anchored,w.created,back.entries[0].values.eol,JSON.stringify(w2.text)].join('|'))")
    "4|1|10|1|mylang|false||true|true|lf|\"[attr]img binary\\r\\n*.jpg img\\r\\n\"";
  check_glue "gitattributes109 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ga109b',webFsFiles:{'s/.gitattributes':'*.txt text\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('.gitattributes','s/link.txt');"
     ^ "api.fsLink('s/.gitattributes','s/hard.txt');"
     ^ "api.fsChmod('s/.gitattributes',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteGitattributes('s/link.txt',[{pattern:'*.md',attributes:{text:true}}]);"
     ^ "const w2=api.fsWriteGitattributes('new/deep/.gitattributes',['*.py text'],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadGitattributes('s/.gitattributes').entries[0].pattern+','+api.fsReadGitattributes('s/hard.txt').entries[0].values.text+','+api.fsStat('s/.gitattributes').mode.toString(8)+','+w2.created+','+api.fsReadGitattributes('new/deep/.gitattributes').entries[0].pattern+','+seen.join('|'))")
    "false,*.md,true,640,true,*.py,modify:s/.gitattributes|modify:s/hard.txt|create:new|create:new/deep|create:new/deep/.gitattributes";
  check_glue "gitattributes109 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'ga109c',webFsFiles:{'ok.txt':'*.txt text\\n','neg.txt':'!*.txt text\\n','noattr.txt':'*.txt\\n','badeol.txt':'*.txt eol=cr\\n','macrobin.txt':'[attr]binary -text\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadGitattributes('neg.txt'))+','+err(()=>api.fsReadGitattributes('noattr.txt'))+','+err(()=>api.fsReadGitattributes('badeol.txt'))+','+err(()=>api.fsReadGitattributes('macrobin.txt'))+','+err(()=>api.fsWriteGitattributes('ok.txt',[{pattern:'*.txt',attributes:{eol:'cr'}}]))+','+err(()=>api.fsWriteGitattributes('ok.txt',[{pattern:'!*.txt',attributes:['text']}]))+','+err(()=>api.fsWriteGitattributes('ok.txt',[{pattern:'*.txt',bogus:1,attributes:['text']}]))+','+err(()=>api.fsWriteGitattributes('ok.txt',[],{lineEnding:'CR'}))+','+err(()=>api.fsReadGitattributes('ok.txt',{maxEntries:0}))+','+err(()=>api.fsReadGitattributes('ok.txt',{maxAttributes:0}))+','+err(()=>api.fsReadGitattributes('ok.txt',{maxBytes:2}))+','+err(()=>api.fsReadGitattributes('bin.dat'))+','+api.fsReadGitattributes('ok.txt').entryCount+','+err(()=>api.fsReadGitattributes('nope'))+','+err(()=>api.fsReadGitattributes('dangle'))+','+err(()=>api.fsReadGitattributes('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,ENOENT,ENOENT,ELOOP";
  (* Cluster 110: fsReadBibtex/fsWriteBibtex face. *)
  check_glue "bibtex110 read strings write"
    lk55_src
    (shim_js
     ^ "const BIB='% top\\n@string{acm = {ACM Press}}\\n@article{doe2020, author={Doe, Jane}, title=\"A {B} Title\", journal=acm # { Journal}, year=2020, month=jan}\\n@book{knuth84, title={The TeXbook}, publisher=acm}\\n@misc{empty}\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'bib110a',webFsFiles:{'refs.bib':BIB}});"
     ^ "const r=api.fsReadBibtex('refs.bib');"
     ^ "const w=api.fsWriteBibtex('out.bib',r);"
     ^ "const back=api.fsReadBibtex('out.bib');"
     ^ "const w2=api.fsWriteBibtex('arr.bib',[{type:'inproceedings',key:'x1',fields:[{name:'title',value:'Hi'},{name:'year',value:2024}]}],{lineEnding:'CRLF'});"
     ^ "console.log([r.entryCount,r.stringCount,r.fieldCount,r.commentCount,r.entries[0].values.journal,r.entries[0].values.month,back.entries[1].values.publisher,w.created,JSON.stringify(w2.text)].join('|'))")
    "3|1|7|1|ACM Press Journal|January|ACM Press|true|\"@inproceedings{x1,\\r\\n  title = {Hi},\\r\\n  year = 2024\\r\\n}\\r\\n\"";
  check_glue "bibtex110 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'bib110b',webFsFiles:{'s/refs.bib':'@misc{a, title={T}}\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('refs.bib','s/link.bib');"
     ^ "api.fsLink('s/refs.bib','s/hard.bib');"
     ^ "api.fsChmod('s/refs.bib',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteBibtex('s/link.bib',[{type:'misc',key:'b',fields:{title:'U'}}]);"
     ^ "const w2=api.fsWriteBibtex('new/deep/refs.bib',[{type:'misc',key:'c'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadBibtex('s/refs.bib').entries[0].key+','+api.fsReadBibtex('s/hard.bib').entries[0].values.title+','+api.fsStat('s/refs.bib').mode.toString(8)+','+w2.created+','+api.fsReadBibtex('new/deep/refs.bib').entries[0].key+','+seen.join('|'))")
    "false,b,U,640,true,c,modify:s/refs.bib|modify:s/hard.bib|create:new|create:new/deep|create:new/deep/refs.bib";
  check_glue "bibtex110 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'bib110c',webFsFiles:{'ok.bib':'@misc{a, title={T}}\\n','dup.bib':'@misc{a}\\n@misc{A}\\n','undef.bib':'@misc{a, journal=nope}\\n','unbal.bib':'@misc{a, title={x}\\n','outside.bib':'hello\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadBibtex('dup.bib'))+','+err(()=>api.fsReadBibtex('undef.bib'))+','+err(()=>api.fsReadBibtex('unbal.bib'))+','+err(()=>api.fsReadBibtex('outside.bib'))+','+err(()=>api.fsWriteBibtex('ok.bib',[{type:'misc',key:'a',fields:{title:'{unbal'}}]))+','+err(()=>api.fsWriteBibtex('ok.bib',[{type:'string',key:'a'}]))+','+err(()=>api.fsWriteBibtex('ok.bib',[{type:'misc',key:'a',bogus:1}]))+','+err(()=>api.fsWriteBibtex('ok.bib',[],{lineEnding:'CR'}))+','+err(()=>api.fsReadBibtex('ok.bib',{maxEntries:0}))+','+err(()=>api.fsReadBibtex('ok.bib',{maxFields:0}))+','+err(()=>api.fsReadBibtex('ok.bib',{maxBytes:2}))+','+err(()=>api.fsReadBibtex('bin.dat'))+','+api.fsReadBibtex('ok.bib').entryCount+','+err(()=>api.fsReadBibtex('nope'))+','+err(()=>api.fsReadBibtex('dangle'))+','+err(()=>api.fsReadBibtex('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,ENOENT,ENOENT,ELOOP";
  (* Cluster 111: fsReadDesktop/fsWriteDesktop face. *)
  check_glue "desktop111 read localized write"
    lk55_src
    (shim_js
     ^ "const D='# c\\n[Desktop Entry]\\nType=Application\\nName=My App\\nName[zh_CN]=Mine\\nExec=myapp %U\\nTerminal=false\\nCategories=Utility;TextEditor;\\nKeywords=a\\\\;b;c;\\nComment=l1\\\\nl2\\nActions=new-window;\\n\\n[Desktop Action new-window]\\nName=New Window\\nExec=myapp --new\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'desk111a',webFsFiles:{'app.desktop':D}});"
     ^ "const r=api.fsReadDesktop('app.desktop');"
     ^ "const w=api.fsWriteDesktop('out.desktop',r);"
     ^ "const back=api.fsReadDesktop('out.desktop');"
     ^ "const w2=api.fsWriteDesktop('arr.desktop',{values:{Type:'Link',Name:'Site',URL:'https://x.test/',Categories:['Network']}});"
     ^ "console.log([r.groupCount,r.keyCount,r.values.Name,r.localized.Name.zh_CN,r.values.Terminal,r.values.Categories.join('/'),r.values.Keywords.join('/'),JSON.stringify(r.values.Comment),r.actions.join('/'),back.groups[1].values.Exec,w.created,JSON.stringify(w2.text)].join('|'))")
    "2|11|My App|Mine|false|Utility/TextEditor|a;b/c|\"l1\\nl2\"|new-window|myapp --new|true|\"[Desktop Entry]\\nType=Link\\nName=Site\\nURL=https://x.test/\\nCategories=Network;\\n\"";
  check_glue "desktop111 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'desk111b',webFsFiles:{'s/app.desktop':'[Desktop Entry]\\nName=A\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('app.desktop','s/link.desktop');"
     ^ "api.fsLink('s/app.desktop','s/hard.desktop');"
     ^ "api.fsChmod('s/app.desktop',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteDesktop('s/link.desktop',{values:{Name:'B'}});"
     ^ "const w2=api.fsWriteDesktop('new/deep/app.desktop',{values:{Name:'C'}},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadDesktop('s/app.desktop').values.Name+','+api.fsReadDesktop('s/hard.desktop').values.Name+','+api.fsStat('s/app.desktop').mode.toString(8)+','+w2.created+','+api.fsReadDesktop('new/deep/app.desktop').values.Name+','+seen.join('|'))")
    "false,B,B,640,true,C,modify:s/app.desktop|modify:s/hard.desktop|create:new|create:new/deep|create:new/deep/app.desktop";
  check_glue "desktop111 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'desk111c',webFsFiles:{'ok.desktop':'[Desktop Entry]\\nName=A\\n','dup.desktop':'[Desktop Entry]\\nName=A\\nName=B\\n','first.desktop':'[Desktop Action x]\\nName=A\\n','badgrp.desktop':'[Foo]\\nName=A\\n','badbool.desktop':'[Desktop Entry]\\nTerminal=yes\\n','noeq.desktop':'[Desktop Entry]\\nName\\n','badesc.desktop':'[Desktop Entry]\\nName=a\\\\q\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadDesktop('dup.desktop'))+','+err(()=>api.fsReadDesktop('first.desktop'))+','+err(()=>api.fsReadDesktop('badgrp.desktop'))+','+err(()=>api.fsReadDesktop('badbool.desktop'))+','+err(()=>api.fsReadDesktop('noeq.desktop'))+','+err(()=>api.fsReadDesktop('badesc.desktop'))+','+err(()=>api.fsWriteDesktop('ok.desktop',{values:{Terminal:'yes'}}))+','+err(()=>api.fsWriteDesktop('ok.desktop',[{name:'Desktop Action x',values:{Name:'A'}}]))+','+err(()=>api.fsWriteDesktop('ok.desktop',{bogus:1}))+','+err(()=>api.fsWriteDesktop('ok.desktop',[],{lineEnding:'CR'}))+','+err(()=>api.fsReadDesktop('ok.desktop',{maxGroups:0}))+','+err(()=>api.fsReadDesktop('ok.desktop',{maxKeys:0}))+','+err(()=>api.fsReadDesktop('ok.desktop',{maxBytes:2}))+','+err(()=>api.fsReadDesktop('bin.dat'))+','+api.fsReadDesktop('ok.desktop').groupCount+','+err(()=>api.fsReadDesktop('nope'))+','+err(()=>api.fsReadDesktop('dangle'))+','+err(()=>api.fsReadDesktop('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,ENOENT,ENOENT,ELOOP";
  (* Cluster 112: fsReadGitmodules/fsWriteGitmodules face. *)
  check_glue "gitmodules112 read fields write"
    lk55_src
    (shim_js
     ^ "const G='# c\\n[submodule \"libs/a\"]\\n\\tpath = libs/a\\n\\turl = https://x.test/a.git # mirror\\n\\tbranch = main\\n\\tupdate = rebase\\n\\tignore = dirty\\n\\tfetchRecurseSubmodules = on-demand\\n\\tshallow = true\\n[submodule \"b\"]\\n\\tpath = vendor/b\\n\\turl = ../b.git\\n\\tshallow\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'gm112a',webFsFiles:{'.gitmodules':G}});"
     ^ "const r=api.fsReadGitmodules('.gitmodules');"
     ^ "const w=api.fsWriteGitmodules('out.gitmodules',r);"
     ^ "const back=api.fsReadGitmodules('out.gitmodules');"
     ^ "const w2=api.fsWriteGitmodules('arr.gitmodules',[{name:'x',path:'x',url:'https://x.test/x.git',branch:'.'}]);"
     ^ "console.log([r.submoduleCount,r.keyCount,r.submodules[0].name,r.submodules[0].url,r.submodules[0].branch,r.submodules[0].update,r.submodules[0].ignore,r.submodules[0].fetchRecurseSubmodules,r.submodules[0].shallow,r.submodules[1].shallow,back.submodules[0].url,w.created,JSON.stringify(w2.text)].join('|'))")
    "2|10|libs/a|https://x.test/a.git|main|rebase|dirty|on-demand|true|true|https://x.test/a.git|true|\"[submodule \\\"x\\\"]\\n\\tpath = x\\n\\turl = https://x.test/x.git\\n\\tbranch = .\\n\"";
  check_glue "gitmodules112 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'gm112b',webFsFiles:{'s/.gitmodules':'[submodule \"a\"]\\n\\tpath = a\\n\\turl = u\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('.gitmodules','s/link.gitmodules');"
     ^ "api.fsLink('s/.gitmodules','s/hard.gitmodules');"
     ^ "api.fsChmod('s/.gitmodules',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteGitmodules('s/link.gitmodules',[{name:'b',path:'b',url:'v'}]);"
     ^ "const w2=api.fsWriteGitmodules('new/deep/.gitmodules',[{name:'c',path:'c',url:'w'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadGitmodules('s/.gitmodules').submodules[0].name+','+api.fsReadGitmodules('s/hard.gitmodules').submodules[0].url+','+api.fsStat('s/.gitmodules').mode.toString(8)+','+w2.created+','+api.fsReadGitmodules('new/deep/.gitmodules').submodules[0].name+','+seen.join('|'))")
    "false,b,v,640,true,c,modify:s/.gitmodules|modify:s/hard.gitmodules|create:new|create:new/deep|create:new/deep/.gitmodules";
  check_glue "gitmodules112 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'gm112c',webFsFiles:{'ok.gitmodules':'[submodule \"a\"]\\n\\tpath = a\\n\\turl = u\\n','dup.gitmodules':'[submodule \"a\"]\\n\\tpath = a\\n\\turl = u\\n[submodule \"a\"]\\n\\tpath = b\\n\\turl = v\\n','nourl.gitmodules':'[submodule \"a\"]\\n\\tpath = a\\n','other.gitmodules':'[core]\\n\\tbare = true\\n','badupd.gitmodules':'[submodule \"a\"]\\n\\tpath = a\\n\\turl = u\\n\\tupdate = bogus\\n','dupkey.gitmodules':'[submodule \"a\"]\\n\\tpath = a\\n\\tpath = b\\n\\turl = u\\n','badesc.gitmodules':'[submodule \"a\"]\\n\\tpath = a\\n\\turl = u\\\\q\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadGitmodules('dup.gitmodules'))+','+err(()=>api.fsReadGitmodules('nourl.gitmodules'))+','+err(()=>api.fsReadGitmodules('other.gitmodules'))+','+err(()=>api.fsReadGitmodules('badupd.gitmodules'))+','+err(()=>api.fsReadGitmodules('dupkey.gitmodules'))+','+err(()=>api.fsReadGitmodules('badesc.gitmodules'))+','+err(()=>api.fsWriteGitmodules('ok.gitmodules',[{name:'x',path:'x',url:'u',ignore:'bogus'}]))+','+err(()=>api.fsWriteGitmodules('ok.gitmodules',[{name:'x',url:'u'}]))+','+err(()=>api.fsWriteGitmodules('ok.gitmodules',{bogus:1}))+','+err(()=>api.fsWriteGitmodules('ok.gitmodules',[],{lineEnding:'CR'}))+','+err(()=>api.fsReadGitmodules('ok.gitmodules',{maxSubmodules:0}))+','+err(()=>api.fsReadGitmodules('ok.gitmodules',{maxKeys:0}))+','+err(()=>api.fsReadGitmodules('ok.gitmodules',{maxBytes:2}))+','+err(()=>api.fsReadGitmodules('bin.dat'))+','+api.fsReadGitmodules('ok.gitmodules').submoduleCount+','+err(()=>api.fsReadGitmodules('nope'))+','+err(()=>api.fsReadGitmodules('dangle'))+','+err(()=>api.fsReadGitmodules('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,ENOENT,ENOENT,ELOOP";
  (* Cluster 113: fsReadNetrc/fsWriteNetrc face. *)
  check_glue "netrc113 read fields write"
    lk55_src
    (shim_js
     ^ "const N='machine example.com login alice\\n\\tpassword s3cret account main\\nmachine ftp.test login bob password hunter2\\ndefault login anon password anon@x.test\\nmacdef init\\ncd pub\\nbinary\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'nr113a',webFsFiles:{'.netrc':N}});"
     ^ "const r=api.fsReadNetrc('.netrc');"
     ^ "const w=api.fsWriteNetrc('out.netrc',r);"
     ^ "const back=api.fsReadNetrc('out.netrc');"
     ^ "const w2=api.fsWriteNetrc('arr.netrc',[{name:'x.test',login:'u',password:'p'}]);"
     ^ "console.log([r.machineCount,r.macroCount,r.machines[0].name,r.machines[0].login,r.machines[0].account,r.default.login,r.macros[0].name,back.machines[0].password,back.default.password,back.macros[0].body.replace(/\\n/g,'/'),w.created,JSON.stringify(w2.text)].join('|'))")
    "2|1|example.com|alice|main|anon|init|s3cret|anon@x.test|cd pub/binary|true|\"machine x.test\\n\\tlogin u\\n\\tpassword p\\n\"";
  check_glue "netrc113 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'nr113b',webFsFiles:{'s/.netrc':'machine a login u\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('.netrc','s/link.netrc');"
     ^ "api.fsLink('s/.netrc','s/hard.netrc');"
     ^ "api.fsChmod('s/.netrc',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteNetrc('s/link.netrc',[{name:'b',login:'v'}]);"
     ^ "const w2=api.fsWriteNetrc('new/deep/.netrc',[{name:'c',login:'w'}],{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadNetrc('s/.netrc').machines[0].name+','+api.fsReadNetrc('s/hard.netrc').machines[0].login+','+api.fsStat('s/.netrc').mode.toString(8)+','+w2.created+','+api.fsReadNetrc('new/deep/.netrc').machines[0].name+','+seen.join('|'))")
    "false,b,v,640,true,c,modify:s/.netrc|modify:s/hard.netrc|create:new|create:new/deep|create:new/deep/.netrc";
  check_glue "netrc113 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'nr113c',webFsFiles:{'ok.netrc':'machine a login u\\n','dup.netrc':'machine a login u\\nmachine a login v\\n','unknown.netrc':'machine a frobnicate u\\n','dupkey.netrc':'machine a login u login v\\n','outside.netrc':'login u\\n','noval.netrc':'machine a login\\n','dupdef.netrc':'default login u\\ndefault login v\\n','macjunk.netrc':'macdef init extra\\ncd pub\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadNetrc('dup.netrc'))+','+err(()=>api.fsReadNetrc('unknown.netrc'))+','+err(()=>api.fsReadNetrc('dupkey.netrc'))+','+err(()=>api.fsReadNetrc('outside.netrc'))+','+err(()=>api.fsReadNetrc('noval.netrc'))+','+err(()=>api.fsReadNetrc('dupdef.netrc'))+','+err(()=>api.fsReadNetrc('macjunk.netrc'))+','+err(()=>api.fsWriteNetrc('ok.netrc',[{name:'x',password:'a b'}]))+','+err(()=>api.fsWriteNetrc('ok.netrc',{bogus:1}))+','+err(()=>api.fsWriteNetrc('ok.netrc',[],{lineEnding:'CR'}))+','+err(()=>api.fsReadNetrc('ok.netrc',{maxMachines:0}))+','+err(()=>api.fsWriteNetrc('ok.netrc',{macros:[{name:'m',body:'x'}]},{maxMacros:0}))+','+err(()=>api.fsReadNetrc('ok.netrc',{maxBytes:2}))+','+err(()=>api.fsReadNetrc('bin.dat'))+','+api.fsReadNetrc('ok.netrc').machineCount+','+err(()=>api.fsReadNetrc('nope'))+','+err(()=>api.fsReadNetrc('dangle'))+','+err(()=>api.fsReadNetrc('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,ENOENT,ENOENT,ELOOP";
  (* Cluster 114: fsReadNpmrc/fsWriteNpmrc face. *)
  check_glue "npmrc114 read fields write"
    lk55_src
    (shim_js
     ^ "const N='; comment\\nregistry=https://registry.npmjs.org/\\n@my:registry=https://npm.my.test/\\n//registry.npmjs.org/:_authToken=${NPM_TOKEN}\\nalways-auth=true\\nsave-exact\\nquoted=\"a;b #c\"\\nempty=\\ndup=1\\ndup=2\\n';"
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'np114a',webFsFiles:{'.npmrc':N}});"
     ^ "const r=api.fsReadNpmrc('.npmrc');"
     ^ "const w=api.fsWriteNpmrc('out.npmrc',r);"
     ^ "const back=api.fsReadNpmrc('out.npmrc');"
     ^ "const w2=api.fsWriteNpmrc('map.npmrc',{registry:'https://x.test/',loglevel:'warn'});"
     ^ "console.log([r.entryCount,r.keyCount,r.authCount,r.commentCount,r.registries.length,r.registries[0].scope,r.registries[1].scope,r.values['//registry.npmjs.org/:_authToken'],r.values['always-auth'],r.values['save-exact'],r.values.quoted,JSON.stringify(r.values.empty),r.values.dup,back.values.quoted,back.values.dup,w.created,JSON.stringify(w2.text)].join('|'))")
    "9|8|1|1|2||my|${NPM_TOKEN}|true|true|a;b #c|\"\"|2|a;b #c|2|true|\"registry=https://x.test/\\nloglevel=warn\\n\"";
  check_glue "npmrc114 symlink hardlink parents mode"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'np114b',webFsFiles:{'s/.npmrc':'registry=https://a.test/\\n'}});"
     ^ "api.fsMkdir('s');"
     ^ "api.fsSymlink('.npmrc','s/link.npmrc');"
     ^ "api.fsLink('s/.npmrc','s/hard.npmrc');"
     ^ "api.fsChmod('s/.npmrc',0o640);"
     ^ "const seen=[];"
     ^ "api.fsWatch((e)=>seen.push(e.type+':'+e.path));"
     ^ "const w=api.fsWriteNpmrc('s/link.npmrc',{registry:'https://b.test/'});"
     ^ "const w2=api.fsWriteNpmrc('new/deep/.npmrc',{registry:'https://c.test/'},{createParents:true});"
     ^ "console.log(w.created+','+api.fsReadNpmrc('s/.npmrc').values.registry+','+api.fsReadNpmrc('s/hard.npmrc').values.registry+','+api.fsStat('s/.npmrc').mode.toString(8)+','+w2.created+','+api.fsReadNpmrc('new/deep/.npmrc').values.registry+','+seen.join('|'))")
    "false,https://b.test/,https://b.test/,640,true,https://c.test/,modify:s/.npmrc|modify:s/hard.npmrc|create:new|create:new/deep|create:new/deep/.npmrc";
  check_glue "npmrc114 invalid caps errors"
    lk55_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},['cap_fs'],{localStorage:shim,fsRoot:'np114c',webFsFiles:{'ok.npmrc':'registry=https://x.test/\\n','section.npmrc':'[x]\\n','badkey.npmrc':'a b=1\\n','badreg.npmrc':'registry=true\\n'}});"
     ^ "api.fsWriteFile('bin.dat',new Uint8Array([97,0,98]));"
     ^ "api.fsSymlink('nope','dangle');"
     ^ "api.fsSymlink('loop','loop');"
     ^ "const err=(fn)=>{try{fn();return 'none'}catch(e){return e.code}};"
     ^ "console.log(err(()=>api.fsReadNpmrc('section.npmrc'))+','+err(()=>api.fsReadNpmrc('badkey.npmrc'))+','+err(()=>api.fsReadNpmrc('badreg.npmrc'))+','+err(()=>api.fsWriteNpmrc('ok.npmrc',{'a b':'1'}))+','+err(()=>api.fsWriteNpmrc('ok.npmrc',{values:{registry:'https://x.test/'},registries:[{scope:'s',url:'https://y.test/'}]}))+','+err(()=>api.fsWriteNpmrc('ok.npmrc',{entries:[],bogus:1}))+','+err(()=>api.fsWriteNpmrc('ok.npmrc',{entries:[{key:'a',value:'1'}],values:{a:'2'}}))+','+err(()=>api.fsWriteNpmrc('ok.npmrc',{}, {lineEnding:'CR'}))+','+err(()=>api.fsReadNpmrc('ok.npmrc',{maxKeys:0}))+','+err(()=>api.fsReadNpmrc('ok.npmrc',{maxBytes:2}))+','+err(()=>api.fsReadNpmrc('bin.dat'))+','+api.fsReadNpmrc('ok.npmrc').keyCount+','+err(()=>api.fsReadNpmrc('nope'))+','+err(()=>api.fsReadNpmrc('dangle'))+','+err(()=>api.fsReadNpmrc('loop')))")
    "EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,EINVAL,1,ENOENT,ENOENT,ELOOP";
  let named56 =
    Emit_wasm.emit_wasm (Flattener.parse_string lk55_src) in
  Unix.putenv "SA_WASM_NAMES" "0";
  let stripped56 =
    Emit_wasm.emit_wasm (Flattener.parse_string lk55_src) in
  Unix.putenv "SA_WASM_NAMES" "1";
  report "name56 name section fragment mapping strip"
    (contains named56 "\x04name"
     && contains named56 "write_link"
     && contains named56 "sa_fs_write_file"
     && not (contains stripped56 "sa-wasm")
     && String.length named56
        > String.length stripped56)
    (Printf.sprintf "named=%d stripped=%d"
       (String.length named56)
       (String.length stripped56));
  (* Cluster 31: per-face segment probes.  Fetch-only keeps the
     sync+async fetch chain, drops fs/authorized/ws/ocaml-rt;
     fs-only keeps simulated+authorized fs, drops http/ws;
     mmap-only no longer drags the authorized overlay in. *)
  let g_fetch = glue_of {|
@const URL = utf8:"http://example.test/x"
@extern sa_http_fetch_bytes(&url: ptr, url_len: u64, &buf: ptr, cap: u64, &out_len: ptr) -> u32
@main() -> i32:
L_ENTRY:
    buf = stack_alloc 64
    lslot = stack_alloc 8
    bo = ptr_add buf, 0
    lo = ptr_add lslot, 0
    fst = call @sa_http_fetch_bytes(&URL, 21, &bo, 64, &lo)
    return fst
|} in
  report "glue slim fetch-only segments"
    (glue_has g_fetch "function httpSend"
     && glue_has g_fetch "ctx.httpSendAsync"
     && not (glue_has g_fetch "authOverlay")
     && not (glue_has g_fetch "wsConnect")
     && not (glue_has g_fetch "ssePost")
     && not (glue_has g_fetch "openEntry")
     && not (glue_has g_fetch "descriptorAlloc")
     && String.length g_fetch < 21500)
    (Printf.sprintf "fetch glue %d bytes" (String.length g_fetch));
  let g_fs = glue_of {|
@const P = utf8:"notes/hello.txt"
@const DATA = utf8:"hello-web"
@extern sa_fs_write_file(&path: ptr, path_len: u64, &buf: ptr, len: u64) -> i32
@main() -> i32:
L_ENTRY:
    st = call @sa_fs_write_file(&P, 15, &DATA, 9)
    return st
|} in
  report "glue slim fs-only segments"
    (glue_has g_fs "authOverlay"
     && glue_has g_fs "ctx.fsAuthorizeFile"
     && glue_has g_fs "ctx.webFsFiles"
     && not (glue_has g_fs "wsConnect")
     && not (glue_has g_fs "function httpSend")
     && not (glue_has g_fs "descriptorAlloc")
     && not (glue_has g_fs "openEntry")
     && String.length g_fs < 605000)
    (Printf.sprintf "fs glue %d bytes" (String.length g_fs));
  let g_mmap = glue_of {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern munmap(addr: ptr, len: u64) -> i32
@main() -> i32:
L_ENTRY:
    p = call @mmap(0, 1048576, 3, 34, -1, 0)
    u = call @munmap(p, 1048576)
    return u
|} in
  report "glue slim mmap-only no authorized overlay"
    (* mmap/munmap are builtin-runtime faces: no default host *)
    (glue_has g_mmap "defaultHostExterns = []"
     && not (glue_has g_mmap "saDefaultHost")
     && not (glue_has g_mmap "authOverlay")
     && not (glue_has g_mmap "fsAuthorizeFile")
     && not (glue_has g_mmap "function httpSend")
     && String.length g_mmap < 15000)
    (Printf.sprintf "mmap glue %d bytes" (String.length g_mmap));

  (* Komodo FS extern batch (2026-12-28): 22 FS/stat/fd
     faces + sa_md5 + sa_last_errno/is_terminal, 112
     in-program checks, same program web + Node. *)
  let fsx86_src = {|@const D = utf8:"proj"
@const F = utf8:"proj/a.txt"
@const G = utf8:"proj/b.txt"
@const L = utf8:"proj/link"
@const TGT = utf8:"a.txt"
@const MISS = utf8:"proj/nope.txt"
@const DATA = utf8:"hello"
@const ABC = utf8:"abc"
@extern sa_fs_create_dir_mode(&path: ptr, path_len: u64, mode: u32) -> i64
@extern sa_fs_set_times_ms(&path: ptr, path_len: u64, accessed_ms: i64, modified_ms: i64) -> i64
@extern sa_fs_dir_entries_len(entries: u64) -> i64
@extern sa_fs_dir_entries_entry(entries: u64, index: u64, &out_name_ptr: ptr, &out_name_len: ptr, &out_kind: ptr) -> i64
@extern sa_std_fd_dup_raw(fd: i32, &out_handle: ptr) -> i64
@extern sa_std_fd_is_terminal(handle: u64, &out: ptr) -> i64
@extern sa_std_fs_canonicalize(&path: ptr, path_len: u64, &out_handle: ptr) -> i64
@extern sa_std_fs_open_options(&path: ptr, path_len: u64, flags: u32, create_mode: u32, custom_flags: u32, &out_handle: ptr) -> i64
@extern sa_std_fs_read_dir_entries(&path: ptr, path_len: u64, max_entries: u64, &out_handle: ptr) -> i64
@extern sa_std_fs_read_link(&path: ptr, path_len: u64, &out_handle: ptr) -> i64
@extern sa_std_fs_remove(&path: ptr, path_len: u64) -> i64
@extern sa_std_fs_exists(&path: ptr, path_len: u64) -> i64
@extern sa_access(&path: ptr, path_len: u64, mode: i32) -> i32
@extern sa_chmod(&path: ptr, path_len: u64, mode: i32) -> i32
@extern sa_dup2(oldfd: i32, newfd: i32, flags: i32) -> i32
@extern sa_fchmod(fd: i32, mode: i32) -> i32
@extern sa_fcntl(fd: i32, cmd: i32, arg: i64) -> i32
@extern sa_fstat(fd: i32, &out: ptr) -> i32
@extern sa_ioctl(fd: i64, request: i64, arg: i64) -> i64
@extern sa_lstat(&path: ptr, path_len: u64, &out: ptr) -> i32
@extern sa_pipe(&out: ptr, flags: i32) -> i32
@extern sa_stat(&path: ptr, path_len: u64, &out: ptr) -> i32
@extern sa_md5(&data: ptr, len: u64, &out: ptr) -> i64
@extern sa_last_errno() -> i32
@extern sa_fd_read(fd: i64, &buf: ptr, cap: u64) -> i64
@extern sa_fd_write(fd: i64, &buf: ptr, len: u64) -> i64
@extern sa_fd_close(fd: i64) -> i64
@extern sa_fs_file_seek(file: u64, whence: u32, offset: i64) -> i32
@extern sa_fs_symlink(&target_path: ptr, target_len: u64, &link_path: ptr, link_len: u64) -> i64
@main() -> i32:
L_ENTRY:
    buf = stack_alloc 256
    slot = stack_alloc 64
    bo = ptr_add buf, 0
    so = ptr_add slot, 0
    r = call @sa_fs_create_dir_mode(&D, 4, 493)
    ok1 = eq r, 0
    r = call @sa_fs_create_dir_mode(&D, 4, 493)
    ok2 = sgt r, 0
    en = call @sa_last_errno()
    ok3 = eq en, 17
    store slot+0, 0 as u64
    r = call @sa_std_fs_open_options(&F, 10, 7, 420, 0, &so)
    ok4 = eq r, 0
    h = load slot+0 as u64
    ok5 = sgt h, 999999
    fd = sub h, 1000000
    nw = call @sa_fd_write(fd, &DATA, 5)
    ok6 = eq nw, 5
    store slot+0, 0 as u64
    fdi = trunc fd as i32
    r = call @sa_std_fd_dup_raw(fdi, &so)
    ok7 = eq r, 0
    h2 = load slot+0 as u64
    fd2 = sub h2, 1000000
    ok8 = sgt fd2, 2
    fd2i = trunc fd2 as i32
    fc = call @sa_fcntl(fd2i, 2, 1)
    ok9 = eq fc, 0
    fc = call @sa_fcntl(fd2i, 1, 0)
    ok10 = eq fc, 1
    sk = call @sa_fs_file_seek(fd, 0, 0)
    ok11 = eq sk, 0
    nr = call @sa_fd_read(fd2, &bo, 16)
    ok12 = eq nr, 5
    b0 = load buf+0 as u8
    w0 = zext b0 as u64
    ok13 = eq w0, 104
    sr = call @sa_stat(&F, 10, &bo)
    ok14 = eq sr, 0
    mode = load buf+24 as i32
    mt = and mode, 61440
    ok15 = eq mt, 32768
    sz = load buf+48 as u64
    ok16 = eq sz, 5
    nl = load buf+16 as u64
    ok17 = sgt nl, 0
    sr = call @sa_lstat(&F, 10, &bo)
    ok18 = eq sr, 0
    sr = call @sa_fstat(fdi, &bo)
    ok19 = eq sr, 0
    sz = load buf+48 as u64
    ok20 = eq sz, 5
    r = call @sa_std_fs_exists(&F, 10)
    ok21 = eq r, 0
    r = call @sa_std_fs_exists(&MISS, 13)
    ok22 = sgt r, 0
    ac = call @sa_access(&F, 10, 6)
    ok23 = eq ac, 0
    ac = call @sa_access(&MISS, 13, 0)
    ok24 = eq ac, -2
    en = call @sa_last_errno()
    ok25 = eq en, 2
    r = call @sa_std_fs_exists(&F, 10)
    en = call @sa_last_errno()
    ok26 = eq en, 2
    cm = call @sa_chmod(&F, 10, 384)
    ok27 = eq cm, 0
    sr = call @sa_stat(&F, 10, &bo)
    mode = load buf+24 as i32
    pm = and mode, 511
    ok28 = eq pm, 384
    cm = call @sa_fchmod(fdi, 420)
    ok29 = eq cm, 0
    r = call @sa_fs_set_times_ms(&F, 10, 1000000, 2000000)
    ok30 = eq r, 0
    sr = call @sa_stat(&F, 10, &bo)
    mts = load buf+88 as u64
    ok31 = eq mts, 2000
    r = call @sa_fs_symlink(&TGT, 5, &L, 9)
    ok32 = eq r, 0
    store slot+0, 0 as u64
    r = call @sa_std_fs_read_link(&L, 9, &so)
    ok33 = eq r, 0
    desc = load slot+0 as u64
    dl = load desc+0 as u64
    ok34 = eq dl, 5
    b0 = load desc+16 as u8
    w0 = zext b0 as u64
    ok35 = eq w0, 97
    sr = call @sa_lstat(&L, 9, &bo)
    ok36 = eq sr, 0
    mode = load buf+24 as i32
    mt = and mode, 61440
    ok37 = eq mt, 40960
    sr = call @sa_stat(&L, 9, &bo)
    sz = load buf+48 as u64
    ok38 = eq sz, 5
    store slot+0, 0 as u64
    r = call @sa_std_fs_canonicalize(&L, 9, &so)
    ok39 = eq r, 0
    desc = load slot+0 as u64
    dl = load desc+0 as u64
    ok40 = sgt dl, 5
    lp = add desc, dl
    lp = add lp, 15
    b0 = load lp+0 as u8
    w0 = zext b0 as u64
    ok41 = eq w0, 116
    r = call @sa_std_fs_canonicalize(&MISS, 13, &so)
    ok42 = sgt r, 0
    en = call @sa_last_errno()
    ok43 = eq en, 2
    r = call @sa_std_fs_read_link(&F, 10, &so)
    ok44 = sgt r, 0
    en = call @sa_last_errno()
    ok45 = eq en, 22
    store slot+0, 0 as u64
    r = call @sa_std_fs_read_dir_entries(&D, 4, 10, &so)
    ok46 = eq r, 0
    ent = load slot+0 as u64
    cnt = call @sa_fs_dir_entries_len(ent)
    ok47 = eq cnt, 2
    s8 = ptr_add slot, 8
    s16 = ptr_add slot, 16
    s24 = ptr_add slot, 24
    r = call @sa_fs_dir_entries_entry(ent, 0, &s8, &s16, &s24)
    ok48 = eq r, 0
    nl2 = load slot+16 as u64
    ok49 = sgt nl2, 0
    kind = load slot+24 as u64
    ok50 = sgt kind, 0
    store slot+0, 0 as u64
    r = call @sa_std_fs_open_options(&L, 9, 1, 420, 0, &so)
    ok51 = eq r, 0
    h3 = load slot+0 as u64
    fd3 = sub h3, 1000000
    nr = call @sa_fd_read(fd3, &bo, 16)
    ok52 = eq nr, 5
    cl = call @sa_fd_close(fd3)
    ok53 = eq cl, 0
    store slot+0, 0 as u64
    r = call @sa_std_fs_open_options(&D, 4, 1, 420, 65536, &so)
    ok54 = eq r, 0
    h3 = load slot+0 as u64
    fd3 = sub h3, 1000000
    nr = call @sa_fd_read(fd3, &bo, 16)
    ok55 = eq nr, -1
    en = call @sa_last_errno()
    ok56 = eq en, 21
    fd3i = trunc fd3 as i32
    sr = call @sa_fstat(fd3i, &bo)
    ok57 = eq sr, 0
    mode = load buf+24 as i32
    mt = and mode, 61440
    ok58 = eq mt, 16384
    cl = call @sa_fd_close(fd3)
    store slot+0, 0 as u64
    r = call @sa_std_fs_open_options(&F, 10, 0, 420, 2097152, &so)
    ok59 = eq r, 0
    h3 = load slot+0 as u64
    fd3 = sub h3, 1000000
    nr = call @sa_fd_read(fd3, &bo, 16)
    ok60 = eq nr, -1
    en = call @sa_last_errno()
    ok61 = eq en, 9
    fd3i = trunc fd3 as i32
    sr = call @sa_fstat(fd3i, &bo)
    ok62 = eq sr, 0
    cl = call @sa_fd_close(fd3)
    r = call @sa_std_fs_open_options(&MISS, 13, 0, 420, 2097152, &so)
    ok63 = sgt r, 0
    en = call @sa_last_errno()
    ok64 = eq en, 2
    r = call @sa_std_fs_open_options(&F, 10, 7, 420, 192, &so)
    ok65 = sgt r, 0
    en = call @sa_last_errno()
    ok66 = eq en, 17
    r = call @sa_std_fs_open_options(&F, 10, 1, 420, 2048, &so)
    ok67 = eq r, 0
    h3 = load slot+0 as u64
    fd3 = sub h3, 1000000
    cl = call @sa_fd_close(fd3)
    r = call @sa_std_fs_open_options(&F, 10, 1, 420, 1073741824, &so)
    ok68 = sgt r, 0
    en = call @sa_last_errno()
    ok69 = eq en, 22
    pr = call @sa_pipe(&so, 524288)
    ok70 = eq pr, 0
    rfdi = load slot+0 as i32
    wfdi = load slot+4 as i32
    rfd = zext rfdi as u64
    wfd = zext wfdi as u64
    fc = call @sa_fcntl(rfdi, 1, 0)
    ok71 = eq fc, 1
    nw = call @sa_fd_write(wfd, &DATA, 5)
    ok72 = eq nw, 5
    store slot+8, 0 as u64
    io = call @sa_ioctl(rfd, 21531, s8)
    ok73 = eq io, 0
    avail = load slot+8 as i32
    ok74 = eq avail, 5
    nr = call @sa_fd_read(rfd, &bo, 16)
    ok75 = eq nr, 5
    nw = call @sa_fd_write(rfd, &DATA, 5)
    ok76 = eq nw, -1
    en = call @sa_last_errno()
    ok77 = eq en, 9
    nr = call @sa_fd_read(wfd, &bo, 16)
    ok78 = eq nr, -1
    cl = call @sa_fd_close(wfd)
    ok79 = eq cl, 0
    nr = call @sa_fd_read(rfd, &bo, 16)
    ok80 = eq nr, 0
    cl = call @sa_fd_close(rfd)
    pr = call @sa_pipe(&so, 0)
    ok81 = eq pr, 0
    rfdi = load slot+0 as i32
    wfdi = load slot+4 as i32
    rfd = zext rfdi as u64
    wfd = zext wfdi as u64
    cl = call @sa_fd_close(rfd)
    nw = call @sa_fd_write(wfd, &DATA, 5)
    ok82 = eq nw, -1
    en = call @sa_last_errno()
    ok83 = eq en, 32
    cl = call @sa_fd_close(wfd)
    d2 = call @sa_dup2(fdi, 40, 0)
    ok84 = eq d2, 40
    sk = call @sa_fs_file_seek(fd, 0, 0)
    nr = call @sa_fd_read(40, &bo, 16)
    ok85 = eq nr, 5
    d2 = call @sa_dup2(9999, 41, 0)
    ok86 = eq d2, -9
    d2 = call @sa_dup2(9999, 9999, 0)
    ok87 = eq d2, 9999
    d2 = call @sa_dup2(9999, 9999, 524288)
    ok88 = eq d2, -9
    cl = call @sa_fd_close(40)
    fc = call @sa_fcntl(fdi, 1030, 50)
    ok89 = sgt fc, 49
    fci = add fc, 0
    fc2 = call @sa_fcntl(fci, 1, 0)
    ok90 = eq fc2, 1
    fcw = zext fci as u64
    cl = call @sa_fd_close(fcw)
    io = call @sa_ioctl(fd, 21505, s8)
    ok91 = eq io, -25
    io = call @sa_ioctl(9999, 21531, s8)
    ok92 = eq io, -9
    io = call @sa_ioctl(fd, 12345, 0)
    ok93 = eq io, -22
    store slot+8, 9 as u64
    r = call @sa_std_fd_is_terminal(h, &s8)
    ok94 = eq r, 0
    tv = load slot+8 as u64
    ok95 = eq tv, 0
    store buf+16, 171 as u8
    b16 = ptr_add buf, 16
    r = call @sa_md5(&ABC, 3, &bo)
    ok96 = eq r, 0
    b0 = load buf+0 as u8
    w0 = zext b0 as u64
    ok97 = eq w0, 144
    b0 = load buf+15 as u8
    w0 = zext b0 as u64
    ok98 = eq w0, 114
    b0 = load buf+16 as u8
    w0 = zext b0 as u64
    ok99 = eq w0, 171
    store slot+0, 0 as u64
    r = call @sa_std_fs_open_options(&G, 10, 7, 420, 0, &so)
    ok100 = eq r, 0
    h3 = load slot+0 as u64
    fd3 = sub h3, 1000000
    cl = call @sa_fd_close(fd3)
    r = call @sa_std_fs_remove(&G, 10)
    ok101 = eq r, 0
    r = call @sa_std_fs_exists(&G, 10)
    ok102 = sgt r, 0
    r = call @sa_std_fs_remove(&D, 4)
    ok103 = sgt r, 0
    en = call @sa_last_errno()
    ok104 = eq en, 21
    r = call @sa_std_fs_remove(&MISS, 13)
    ok105 = sgt r, 0
    en = call @sa_last_errno()
    ok106 = eq en, 2
    sr = call @sa_stat(&MISS, 13, &bo)
    ok107 = eq sr, -2
    cm = call @sa_chmod(&MISS, 13, 420)
    ok108 = eq cm, -2
    cl = call @sa_fd_close(fd2)
    ok109 = eq cl, 0
    cl = call @sa_fd_close(fd)
    ok110 = eq cl, 0
    nr = call @sa_fd_read(fd, &bo, 16)
    ok111 = eq nr, -1
    en = call @sa_last_errno()
    ok112 = eq en, 9
    sum = add ok1, ok2
    sum = add sum, ok3
    sum = add sum, ok4
    sum = add sum, ok5
    sum = add sum, ok6
    sum = add sum, ok7
    sum = add sum, ok8
    sum = add sum, ok9
    sum = add sum, ok10
    sum = add sum, ok11
    sum = add sum, ok12
    sum = add sum, ok13
    sum = add sum, ok14
    sum = add sum, ok15
    sum = add sum, ok16
    sum = add sum, ok17
    sum = add sum, ok18
    sum = add sum, ok19
    sum = add sum, ok20
    sum = add sum, ok21
    sum = add sum, ok22
    sum = add sum, ok23
    sum = add sum, ok24
    sum = add sum, ok25
    sum = add sum, ok26
    sum = add sum, ok27
    sum = add sum, ok28
    sum = add sum, ok29
    sum = add sum, ok30
    sum = add sum, ok31
    sum = add sum, ok32
    sum = add sum, ok33
    sum = add sum, ok34
    sum = add sum, ok35
    sum = add sum, ok36
    sum = add sum, ok37
    sum = add sum, ok38
    sum = add sum, ok39
    sum = add sum, ok40
    sum = add sum, ok41
    sum = add sum, ok42
    sum = add sum, ok43
    sum = add sum, ok44
    sum = add sum, ok45
    sum = add sum, ok46
    sum = add sum, ok47
    sum = add sum, ok48
    sum = add sum, ok49
    sum = add sum, ok50
    sum = add sum, ok51
    sum = add sum, ok52
    sum = add sum, ok53
    sum = add sum, ok54
    sum = add sum, ok55
    sum = add sum, ok56
    sum = add sum, ok57
    sum = add sum, ok58
    sum = add sum, ok59
    sum = add sum, ok60
    sum = add sum, ok61
    sum = add sum, ok62
    sum = add sum, ok63
    sum = add sum, ok64
    sum = add sum, ok65
    sum = add sum, ok66
    sum = add sum, ok67
    sum = add sum, ok68
    sum = add sum, ok69
    sum = add sum, ok70
    sum = add sum, ok71
    sum = add sum, ok72
    sum = add sum, ok73
    sum = add sum, ok74
    sum = add sum, ok75
    sum = add sum, ok76
    sum = add sum, ok77
    sum = add sum, ok78
    sum = add sum, ok79
    sum = add sum, ok80
    sum = add sum, ok81
    sum = add sum, ok82
    sum = add sum, ok83
    sum = add sum, ok84
    sum = add sum, ok85
    sum = add sum, ok86
    sum = add sum, ok87
    sum = add sum, ok88
    sum = add sum, ok89
    sum = add sum, ok90
    sum = add sum, ok91
    sum = add sum, ok92
    sum = add sum, ok93
    sum = add sum, ok94
    sum = add sum, ok95
    sum = add sum, ok96
    sum = add sum, ok97
    sum = add sum, ok98
    sum = add sum, ok99
    sum = add sum, ok100
    sum = add sum, ok101
    sum = add sum, ok102
    sum = add sum, ok103
    sum = add sum, ok104
    sum = add sum, ok105
    sum = add sum, ok106
    sum = add sum, ok107
    sum = add sum, ok108
    sum = add sum, ok109
    sum = add sum, ok110
    sum = add sum, ok111
    sum = add sum, ok112
    ok = eq sum, 112
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    rsum = trunc sum as i32
    return rsum
|} in
  check_glue "fsx86 komodo fs extern web"
    fsx86_src
    (shim_js
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{localStorage:shim,fsRoot:'fsx86'});"
     ^ "console.log(api.instance.exports.main()+','"
     ^ "+Object.keys(api.webFsFiles()).sort().join('|'))")
    "42,proj/a.txt|proj/link";
  check_glue "fsx86 komodo fs extern node"
    fsx86_src
    ("import {mkdtempSync,readdirSync} from 'node:fs';"
     ^ "import {tmpdir} from 'node:os';"
     ^ "import {join} from 'node:path';"
     ^ "const root=mkdtempSync(join(tmpdir(),"
     ^ "'sa-wasm-fsx86-'));"
     ^ "const api=await instantiateSaWasm(bytes,{},"
     ^ "['cap_fs'],{fsRoot:root});"
     ^ "console.log(api.instance.exports.main()+','"
     ^ "+readdirSync(join(root,'proj')).sort().join('|'))")
    "42,a.txt|link";
  check_glue "fsx86 ungranted cap_fs loud"
    fsx86_src
    (shim_js
     ^ "try{await instantiateSaWasm(bytes,{},[],"
     ^ "{localStorage:shim,fsRoot:'fsx86u'});"
     ^ "console.log('no-throw')}"
     ^ "catch(e){console.log(e.message.includes("
     ^ "'capability not granted: cap_fs'))}")
    "true";
  let g_md5 = glue_of {|
@const ABC = utf8:"abc"
@extern sa_md5(&data: ptr, len: u64, &out: ptr) -> i64
@main() -> i32:
L_ENTRY:
    buf = stack_alloc 16
    bo = ptr_add buf, 0
    r = call @sa_md5(&ABC, 3, &bo)
    b0 = load buf+0 as u8
    w0 = zext b0 as u64
    ok = eq w0, 144
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|} in
  report "glue slim md5-only no fs segment"
    (glue_has g_md5 "function saMd5"
     && glue_has g_md5 "sa_md5:"
     && not (glue_has g_md5 "komodoFs")
     && not (glue_has g_md5 "authOverlay")
     && not (glue_has g_md5 "saSha256")
     && String.length g_md5 < 15500)
    (Printf.sprintf "md5 glue %d bytes"
       (String.length g_md5));
  (* runtime-mem slim: sa_mem_free/realloc free-list reuse.
     byteLength is the server metric: churn must not grow
     linear memory once a block is freed. *)
  check_glue "mem free reuse zeroed split"
    {|
@extern realloc(p: ptr, size: u64) -> ptr
@extern sa_mem_free(p: ptr) -> void
@main() -> i32:
L_ENTRY:
    p = call @realloc(0, 1048576)
    store p+0, 99 as u64
    call @sa_mem_free(p)
    q = call @realloc(0, 524288)
    same = eq q, p
    z = load q+0 as u64
    okz = eq z, 0
    r = call @realloc(0, 262144)
    store r+0, 5 as u64
    v = load r+0 as u64
    okv = eq v, 5
    total = add same, okz
    total = add total, okv
    ok = eq total, 3
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    "const api=await instantiateSaWasm(bytes,{},[],{});console.log(api.instance.exports.main()+' '+(api.instance.exports.memory.buffer.byteLength/1048576))"
    "42 1.0625";
  check_glue "mem churn byteLength bounded"
    {|
@extern realloc(p: ptr, size: u64) -> ptr
@extern sa_mem_free(p: ptr) -> void
@main() -> i32:
L_ENTRY:
    p = call @realloc(0, 1048576)
    store p+0, 7 as u64
    n = add 0, 0
    jmp L_LOOP
L_LOOP:
    done = sge n, 64
    br done -> L_END, L_BODY
L_BODY:
    q = call @realloc(0, 1048576)
    store q+0, n as u64
    call @sa_mem_free(q)
    n = add n, 1
    jmp L_LOOP
L_END:
    v = load p+0 as u64
    r = trunc v as i32
    return r
|}
    "const api=await instantiateSaWasm(bytes,{},[],{});console.log(api.instance.exports.main()+' '+(api.instance.exports.memory.buffer.byteLength/1048576))"
    "7 2.0625";
  check_glue "mem realloc inplace move doublefree"
    {|
@extern realloc(p: ptr, size: u64) -> ptr
@extern sa_mem_free(p: ptr) -> void
@main() -> i32:
L_ENTRY:
    p = call @realloc(0, 4096)
    store p+0, 11 as u64
    q = call @realloc(p, 1024)
    same = eq q, p
    v = load q+0 as u64
    okv = eq v, 11
    big = call @realloc(q, 1048576)
    moved = ne big, q
    w = load big+0 as u64
    okw = eq w, 11
    t = load big+1048568 as u64
    okt = eq t, 0
    call @sa_mem_free(big)
    call @sa_mem_free(big)
    a = call @realloc(0, 1048576)
    b = call @realloc(0, 1048576)
    diff = ne a, b
    total = add same, okv
    total = add total, moved
    total = add total, okw
    total = add total, okt
    total = add total, diff
    ok = eq total, 6
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    "const api=await instantiateSaWasm(bytes,{},[],{});console.log(api.instance.exports.main())"
    "42";
  (* runtime-mem slim 2: SA alloc/release reuse.  Boundary is
     Release_prov (shared ASM/interp): single-def heap Alloc
     roots + home-slot loads, multi-release alias groups
     pruned; stack/arena/borrow/assign/call-result release
     stays a no-op.  Churn must not grow byteLength. *)
  check_glue "mem alloc release churn bounded"
    {|
@main() -> i32:
L_ENTRY:
    p = alloc 1048576
    store p+0, 7 as u64
    n = add 0, 0
    jmp L_LOOP
L_LOOP:
    done = sge n, 64
    br done -> L_END, L_BODY
L_BODY:
    q = alloc 1048576
    store q+0, n as u64
    !q
    n = add n, 1
    jmp L_LOOP
L_END:
    v = load p+0 as u64
    r = trunc v as i32
    return r
|}
    "const api=await instantiateSaWasm(bytes,{},[],{});console.log(api.instance.exports.main()+' '+(api.instance.exports.memory.buffer.byteLength/1048576))"
    "7 2.0625";
  check_glue "mem alloc release reuse zeroed homeslot"
    {|
@main() -> i32:
L_ENTRY:
    p = alloc 8
    store p+0, 99 as u64
    !p
    q = alloc 8
    same1 = eq q, p
    z1 = load q+0 as u64
    okz1 = eq z1, 0
    buf = alloc 65536
    store buf+0, 5 as u64
    home = alloc 24
    store home+0, buf as ptr
    old = load home+0 as ptr
    !old
    r = alloc 65536
    same2 = eq r, buf
    z2 = load r+0 as u64
    okz2 = eq z2, 0
    total = add same1, okz1
    total = add total, same2
    total = add total, okz2
    ok = eq total, 4
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    "const api=await instantiateSaWasm(bytes,{},[],{});console.log(api.instance.exports.main())"
    "42";
  check_glue "mem release nonroot noop"
    {|
@mk() -> ptr:
L_ENTRY:
    p = alloc 4096
    store p+0, 13 as u64
    return p
@main() -> i32:
L_ENTRY:
    s = stack_alloc 64
    store s+0, 11 as u64
    !s
    a = alloc 64
    store a+0, 3 as u64
    vs = load s+0 as u64
    oks = eq vs, 11
    d = alloc 4096
    store d+0, 7 as u64
    !d
    !d
    b = alloc 4096
    store b+0, 9 as u64
    vd = load d+0 as u64
    okd = eq vd, 7
    c = call @mk()
    !c
    e = alloc 4096
    store e+0, 4 as u64
    vc = load c+0 as u64
    okc = eq vc, 13
    total = add oks, okd
    total = add total, okc
    ok = eq total, 3
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    "const api=await instantiateSaWasm(bytes,{},[],{});console.log(api.instance.exports.main())"
    "42";
  (* runtime-mem slim 3: free-list size classes.  A small
     request must take the exact-class bucket, not split a
     large block that happens to head the list; the large
     block then still serves a large request without
     growing byteLength.  Double-free stays rejected in
     the small buckets too. *)
  check_glue "mem sizeclass exact bucket preserves large"
    {|
@main() -> i32:
L_ENTRY:
    big = alloc 1048576
    store big+0, 7 as u64
    guard = alloc 4096
    store guard+0, 5 as u64
    small = alloc 4096
    store small+0, 9 as u64
    !small
    !big
    a = alloc 4096
    samea = eq a, small
    b = alloc 1048576
    sameb = eq b, big
    total = add samea, sameb
    ok = eq total, 2
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    "const api=await instantiateSaWasm(bytes,{},[],{});console.log(api.instance.exports.main()+' '+(api.instance.exports.memory.buffer.byteLength/1048576))"
    "42 1.0625";
  check_glue "mem sizeclass doublefree small rejected"
    {|
@extern sa_mem_free(p: ptr) -> void
@main() -> i32:
L_ENTRY:
    p = alloc 4096
    store p+0, 11 as u64
    call @sa_mem_free(p)
    call @sa_mem_free(p)
    a = alloc 4096
    samea = eq a, p
    b = alloc 4096
    diff = ne a, b
    total = add samea, diff
    ok = eq total, 2
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    "const api=await instantiateSaWasm(bytes,{},[],{});console.log(api.instance.exports.main())"
    "42";
  (* runtime-mem mmap lazy commit: a PROT_NONE reserve
     advances the VA frontier without growing linear
     memory; mprotect commits segments (grow to segment
     end).  Boundary: linear memory is contiguous, so a
     later allocation past an interior reserve grows over
     it and byteLength then covers the reserve (RSS stays
     page-lazy); only tail/prefix-commit shapes save
     byteLength. *)
  check_glue "mem mmap prot-none reserve lazy no grow"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@main() -> i32:
L_ENTRY:
    p = call @mmap(0, 67108864, 0, 34, -1, 0)
    bad = slt p, 0
    br bad -> L_NO, L_YES
L_YES:
    return 42
L_NO:
    return 0
|}
    "const api=await instantiateSaWasm(bytes,{},['cap_host'],{});console.log(api.instance.exports.main()+' '+(api.instance.exports.memory.buffer.byteLength/1048576))"
    "42 0.0625";
  check_glue "mem mprotect commit segments grow prefix"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern mprotect(addr: ptr, len: u64, prot: i32) -> i32
@main() -> i32:
L_ENTRY:
    p = call @mmap(0, 67108864, 0, 34, -1, 0)
    c1 = call @mprotect(p, 8388608, 3)
    store p+0, 11 as u64
    hi = add p, 8388600
    store hi+0, 22 as u64
    mid = add p, 8388608
    c2 = call @mprotect(mid, 8388608, 3)
    store mid+0, 33 as u64
    v1 = load p+0 as u64
    v2 = load hi+0 as u64
    v3 = load mid+0 as u64
    sum = add v1, v2
    sum = add sum, v3
    sum = add sum, c1
    sum = add sum, c2
    ok = eq sum, 66
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    "const api=await instantiateSaWasm(bytes,{},['cap_host'],{});console.log(api.instance.exports.main()+' '+(api.instance.exports.memory.buffer.byteLength/1048576))"
    "42 16.0625";
  check_glue "mem mmap interior reserve covered by later alloc"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@main() -> i32:
L_ENTRY:
    p = call @mmap(0, 67108864, 0, 34, -1, 0)
    q = alloc 4096
    store q+0, 7 as u64
    v = load q+0 as u64
    !q
    ok = eq v, 7
    br ok -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    "const api=await instantiateSaWasm(bytes,{},['cap_host'],{});console.log(api.instance.exports.main()+' '+(api.instance.exports.memory.buffer.byteLength/1048576))"
    "42 64.0625";
  (* names/glue-stream: glue accepts a compiled Module,
     a Response (instantiateStreaming), a ReadableStream
     and a Blob without the caller retaining the whole
     wasm Buffer; bytes entry stays compatible.  The
     compiled module is exposed for instance reuse. *)
  check_glue "glue module streaming source forms"
    {|
@main() -> i32:
L_ENTRY:
    return 42
|}
    ("const g=await import('./glue.mjs');"
     ^ "const mod=await g.compileSaWasmModule(bytes);"
     ^ "const a=await instantiateSaWasm(mod,{},[],{});"
     ^ "const resp=new Response(bytes,{headers:"
     ^ "{'Content-Type':'application/wasm'}});"
     ^ "const b=await instantiateSaWasm(resp,{},[],{});"
     ^ "const stream=new Response(bytes).body;"
     ^ "const c=await instantiateSaWasm(stream,{},[],{});"
     ^ "const blob=new Blob([bytes],"
     ^ "{type:'application/wasm'});"
     ^ "const d=await instantiateSaWasm(blob,{},[],{});"
     ^ "const e=await instantiateSaWasm(bytes,{},[],{});"
     ^ "let bad='none';"
     ^ "try{await instantiateSaWasm(42,{},[],{})}"
     ^ "catch(err){bad=err.message.includes('source')?'loud':err.message}"
     ^ "console.log([a,b,c,d,e].map(x=>"
     ^ "x.instance.exports.main()).join(',')+','"
     ^ "+(a.module===mod)+','"
     ^ "+(b.module instanceof WebAssembly.Module)+','+bad)")
    "42,42,42,42,42,true,true,loud";
  check_glue "glue module reuse two instances"
    {|
@main() -> i32:
L_ENTRY:
    p = alloc 8
    v = load p+0 as u64
    n = add v, 1
    store p+0, n as u64
    r = add n, 41
    return r
|}
    ("const mod=await WebAssembly.compile(bytes);"
     ^ "const a=await instantiateSaWasm(mod,{},[],{});"
     ^ "const b=await instantiateSaWasm(mod,{},[],{});"
     ^ "new Uint8Array(a.instance.exports.memory.buffer)[2048]=7;"
     ^ "console.log(a.instance.exports.main()+','"
     ^ "+new Uint8Array(a.instance.exports.memory.buffer)[2048]+','"
     ^ "+new Uint8Array(b.instance.exports.memory.buffer)[2048]+','"
     ^ "+b.instance.exports.main())")
    "42,7,0,42";
  (* name section strip: default keeps names for traces,
     SA_WASM_NAMES=0 strips, stripped module still
     instantiates and runs identically, unknown env
     value fails loudly instead of silently keeping. *)
  let names_src = {|
@helper() -> i32:
L_ENTRY:
    return 42
@main() -> i32:
L_ENTRY:
    r = call @helper()
    return r
|} in
  Unix.putenv "SA_WASM_NAMES" "1";
  let named_ns =
    Emit_wasm.emit_wasm (Flattener.parse_string names_src) in
  Unix.putenv "SA_WASM_NAMES" "0";
  let stripped_ns =
    Emit_wasm.emit_wasm (Flattener.parse_string names_src) in
  Unix.putenv "SA_WASM_NAMES" "bogus";
  let bogus_ns =
    try
      ignore (Emit_wasm.emit_wasm
                (Flattener.parse_string names_src));
      "emitted"
    with Emit_wasm.Emit_error _ -> "loud" in
  Unix.putenv "SA_WASM_NAMES" "1";
  let ns_status, ns_out =
    run_node stripped_ns "console.log(e.main())" in
  report "names strip runs identical invalid loud"
    (contains named_ns "helper"
     && not (contains stripped_ns "helper")
     && String.length named_ns > String.length stripped_ns
     && ns_status = Unix.WEXITED 0 && ns_out = "42"
     && bogus_ns = "loud")
    (Printf.sprintf "named=%d stripped=%d out=%S bogus=%s"
       (String.length named_ns)
       (String.length stripped_ns) ns_out bogus_ns);
  (* glue free-list: host-side allocations (descriptor /
     allocBytes / makeClosure) take the same free list as
     sa_mem_free / alloc-release, so host churn does not
     grow byteLength.  sa_env_buffer_free returns the
     descriptor block to the pool (double-free rejected
     by the give header mark). *)
  check_glue "glue host descriptor churn bounded"
    {|
@const KEY = utf8:"V"
@extern sa_env_get(&key: ptr, klen: u64) -> ptr
@extern sa_env_buffer_len(buf: ptr) -> u64
@extern sa_env_buffer_free(buf: ptr) -> i32
@main() -> i32:
L_ENTRY:
    n = add 0, 0
    ok = add 0, 0
    jmp L_LOOP
L_LOOP:
    done = sge n, 64
    br done -> L_END, L_BODY
L_BODY:
    buf = call @sa_env_get(&KEY, 1)
    len = call @sa_env_buffer_len(buf)
    good = eq len, 1048576
    ok = add ok, good
    st = call @sa_env_buffer_free(buf)
    n = add n, 1
    jmp L_LOOP
L_END:
    all = eq ok, 64
    br all -> L_YES, L_NO
L_YES:
    return 42
L_NO:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},['cap_host'],"
     ^ "{env:{V:'x'.repeat(1048576)}});"
     ^ "console.log(api.instance.exports.main()+' '"
     ^ "+(api.instance.exports.memory.buffer.byteLength/1048576))")
    "42 1.0625";
  check_glue "glue memAlloc takes program freed doublefree"
    {|
@main() -> ptr:
L_ENTRY:
    p = alloc 65536
    store p+0, 99 as u64
    !p
    return p
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const p=api.instance.exports.main();"
     ^ "const q=api.memAlloc(65536);"
     ^ "const same=q===p;"
     ^ "const z=new DataView(api.instance.exports.memory.buffer)"
     ^ ".getBigUint64(Number(q),true);"
     ^ "api.memFree(q);api.memFree(q);"
     ^ "const a=api.memAlloc(65536);const b=api.memAlloc(65536);"
     ^ "console.log((same&&z===0n&&a===q&&b!==a)?42:0)")
    "42";
  check_glue "glue makeClosure reuses freed block"
    {|
@export addcap(&self: ptr) -> i64:
L_ENTRY:
    n = load self+8 as i64
    a = load self+16 as i64
    b = load self+24 as i64
    s = add a, b
    t = add s, n
    return t
@export apply(f: ptr) -> i64:
L_ENTRY:
    v = call_indirect f(&f)
    return v
@main() -> ptr:
L_ENTRY:
    p = alloc 4096
    store p+0, 7 as u64
    !p
    return p
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const p=api.instance.exports.main();"
     ^ "const c=api.makeClosure('addcap',[40n,0n]);"
     ^ "const r=api.instance.exports.apply(c);"
     ^ "console.log((c===p&&r===42n)?42:0)")
    "42";
  (* arenaRestore stale-node debt: a free-list node freed
     above the checkpoint must not survive the rewind --
     bump reallocation would alias the stale block.  A
     node entirely below the restore point stays reusable. *)
  check_glue "arena restore drops stale free node keeps below"
    {|
@main() -> ptr:
L_ENTRY:
    p = alloc 4096
    return p
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const x=api.memAlloc(64);api.memFree(x);"
     ^ "const guard=api.memAlloc(128);"
     ^ "const cp=api.arenaCheckpoint();"
     ^ "const a=api.memAlloc(65536);api.memFree(a);"
     ^ "api.arenaRestore(cp);"
     ^ "const b=api.memAlloc(65536);"
     ^ "const c=api.memAlloc(65536);"
     ^ "const y=api.memAlloc(64);"
     ^ "console.log((b!==c&&y===x)?42:0)")
    "42";
  check_glue "arena restore drops stale munmap node"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern munmap(addr: ptr, len: u64) -> i32
@export map1m() -> ptr:
L_ENTRY:
    p = call @mmap(0, 1048576, 3, 34, -1, 0)
    return p
@export unmap1m(p: ptr) -> i32:
L_ENTRY:
    u = call @munmap(p, 1048576)
    return u
@main() -> i64:
L_ENTRY:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const cp=api.arenaCheckpoint();"
     ^ "const p=api.instance.exports.map1m();"
     ^ "api.instance.exports.unmap1m(p);"
     ^ "api.arenaRestore(cp);"
     ^ "const a=api.memAlloc(1048576);"
     ^ "const q=api.instance.exports.map1m();"
     ^ "console.log((q>=a+1048576n)?42:0)")
    "42";
  check_glue "arena restore drops straddling free node"
    {|
@main() -> ptr:
L_ENTRY:
    p = alloc 4096
    return p
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const a=api.memAlloc(65536);api.memFree(a);"
     ^ "api.arenaRestore(Number(a)+32768);"
     ^ "const b=api.memAlloc(65536);"
     ^ "const c=api.memAlloc(65536);"
     ^ "console.log((c>=b+65536n)?42:0)")
    "42";
  (* free-list adjacent coalescing: two physically adjacent
     freed blocks must merge (reclaiming the interior header)
     so a larger alloc reuses them instead of bumping. *)
  check_glue "mem coalesce adjacent pair serves large"
    {|
@main() -> ptr:
L_ENTRY:
    p = alloc 4096
    return p
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const a=api.memAlloc(65536);const b=api.memAlloc(65536);"
     ^ "api.memFree(a);api.memFree(b);"
     ^ "const c=api.memAlloc(131072);"
     ^ "console.log((c===a)?42:0)")
    "42";
  check_glue "mem coalesce bridge three blocks"
    {|
@main() -> ptr:
L_ENTRY:
    p = alloc 4096
    return p
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const a=api.memAlloc(32768);const b=api.memAlloc(32768);"
     ^ "const c=api.memAlloc(32768);"
     ^ "api.memFree(a);api.memFree(c);api.memFree(b);"
     ^ "const d=api.memAlloc(98304);"
     ^ "console.log((d===a)?42:0)")
    "42";
  check_glue "mem coalesce doublefree merged rejected"
    {|
@main() -> ptr:
L_ENTRY:
    p = alloc 4096
    return p
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const a=api.memAlloc(65536);const b=api.memAlloc(65536);"
     ^ "api.memFree(a);api.memFree(b);"
     ^ "api.memFree(a);api.memFree(b);"
     ^ "const c=api.memAlloc(131072);const d=api.memAlloc(131072);"
     ^ "console.log((c===a&&d!==a)?42:0)")
    "42";
  (* cross-pool coalescing: a munmap-pool node physically
     adjacent to a free-list bucket block must merge across
     pools, so a larger alloc (or mmap) reuses the combined
     span instead of bumping.  mmap obj is followed directly
     by the next bump header, so map-then-alloc are adjacent. *)
  check_glue "mem crosspool munmap alloc merge serves large alloc"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern munmap(addr: ptr, len: u64) -> i32
@export map64k() -> ptr:
L_ENTRY:
    p = call @mmap(0, 65536, 3, 34, -1, 0)
    return p
@export unmap64k(p: ptr) -> i32:
L_ENTRY:
    u = call @munmap(p, 65536)
    return u
@main() -> i64:
L_ENTRY:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const m=api.instance.exports.map64k();"
     ^ "const a=api.memAlloc(65536);"
     ^ "api.instance.exports.unmap64k(m);api.memFree(a);"
     ^ "const c=api.memAlloc(131072);"
     ^ "console.log((c===m+8n)?42:0)")
    "42";
  check_glue "mem crosspool alloc munmap merge serves large mmap"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern munmap(addr: ptr, len: u64) -> i32
@export map64k() -> ptr:
L_ENTRY:
    p = call @mmap(0, 65536, 3, 34, -1, 0)
    return p
@export unmap64k(p: ptr) -> i32:
L_ENTRY:
    u = call @munmap(p, 65536)
    return u
@export map128k() -> ptr:
L_ENTRY:
    p = call @mmap(0, 131072, 3, 34, -1, 0)
    return p
@main() -> i64:
L_ENTRY:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const m=api.instance.exports.map64k();"
     ^ "const a=api.memAlloc(65536);"
     ^ "api.memFree(a);api.instance.exports.unmap64k(m);"
     ^ "const c=api.instance.exports.map128k();"
     ^ "console.log((c===m)?42:0)")
    "42";
  check_glue "mem crosspool merged doublefree doubleunmap rejected"
    {|
@extern mmap(addr: ptr, len: u64, prot: i32, flags: i32, fd: i32, offset: u64) -> ptr
@extern munmap(addr: ptr, len: u64) -> i32
@export map64k() -> ptr:
L_ENTRY:
    p = call @mmap(0, 65536, 3, 34, -1, 0)
    return p
@export unmap64k(p: ptr) -> i32:
L_ENTRY:
    u = call @munmap(p, 65536)
    return u
@main() -> i64:
L_ENTRY:
    return 0
|}
    ("const api=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const m=api.instance.exports.map64k();"
     ^ "const a=api.memAlloc(65536);"
     ^ "api.instance.exports.unmap64k(m);api.memFree(a);"
     ^ "api.memFree(a);"
     ^ "const u2=api.instance.exports.unmap64k(m);"
     ^ "const c=api.memAlloc(131072);const d=api.memAlloc(131072);"
     ^ "console.log((u2===-1&&c===m+8n&&d!==c)?42:0)")
    "42";
  (* Cluster115 glue Module branch (komodo 107753 /
     muse 107756): first argument bytes |
     WebAssembly.Module direct.  A Module (e.g. from
     compileStreaming, so no whole wasm Buffer is held)
     goes through WebAssembly.instantiate(module,
     imports), which resolves to the Instance itself --
     destructuring {instance} there yields undefined.
     Bytes keep the {module, instance} path.  There is
     no options.module. *)
  check_glue "glue115 module direct instantiate form"
    {|
@main() -> i32:
L_ENTRY:
    return 42
|}
    ("const glueText=fs.readFileSync("
     ^ "new URL('./glue.mjs',import.meta.url),'utf8');"
     ^ "const resp=new Response(bytes,{headers:"
     ^ "{'Content-Type':'application/wasm'}});"
     ^ "const mod=await WebAssembly.compileStreaming(resp);"
     ^ "const api=await instantiateSaWasm(mod,{},[],{});"
     ^ "console.log(api.instance.exports.main()+','"
     ^ "+(api.module===mod)+','"
     ^ "+(api.instance instanceof WebAssembly.Instance)+','"
     ^ "+glueText.includes("
     ^ "'instance = await WebAssembly.instantiate(module, imports)')+','"
     ^ "+!glueText.includes('new WebAssembly.Instance'))")
    "42,true,true,true,true";
  check_glue "glue115 bytes path and promise module"
    {|
@main() -> i32:
L_ENTRY:
    return 42
|}
    ("const a=await instantiateSaWasm(bytes,{},[],{});"
     ^ "const mod=await WebAssembly.compile(bytes);"
     ^ "const b=await instantiateSaWasm(Promise.resolve(mod),{},[],{});"
     ^ "new Uint8Array(a.instance.exports.memory.buffer)[2048]=7;"
     ^ "console.log(a.instance.exports.main()+','"
     ^ "+b.instance.exports.main()+','"
     ^ "+(new Uint8Array(b.instance.exports.memory.buffer)[2048]===0)+','"
     ^ "+(a.instance!==b.instance))")
    "42,42,true,true";
  check_glue "glue115 no options.module loud"
    {|
@main() -> i32:
L_ENTRY:
    return 42
|}
    ("const mod=await WebAssembly.compile(bytes);"
     ^ "let bad='none';"
     ^ "try{await instantiateSaWasm(undefined,{},[],{module:mod})}"
     ^ "catch(err){bad=err.message.includes('source')?'loud':err.message}"
     ^ "const api=await instantiateSaWasm(mod,{},[],{});"
     ^ "console.log(bad+','+api.instance.exports.main())")
    "loud,42";
  (* komodo stage1 shape: SA_WASM_NO_STRUCTURED=1 dispatch
     form -- depth 1 there targets a 0-operand construct,
     so instantiation itself CompileErrors in
     sa_wasm_thr_run_i64 (catch generates 1 operand,
     target expects 0).  Functional probe: create/join
     an exiting thread under dispatch, join reads 42.
     Last in suite: putenv "" still reads as Some, so
     this must not precede structured probes. *)
  Unix.putenv "SA_WASM_NO_STRUCTURED" "1";
  check_run "thrdepth NO_STRUCTURED create join exit"
    ("@extern sa_thr_create(*entry: ptr, arg: u64, stack_bytes: u64, &out: ptr) -> i32\n"
     ^ "@extern sa_thr_join(handle: ptr, out_result: ptr) -> i32\n"
     ^ "@extern sa_thr_exit(result: u64) -> i32\n"
     ^ "@const E_VT = vtable { call = @exit_fn }\n"
     ^ "@exit_fn(arg: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    st = call @sa_thr_exit(42)\n    return 1\n"
     ^ "@main() -> i64:\nL_ENTRY:\n"
     ^ "    slot = alloc 8\n    res = alloc 8\n"
     ^ "    blk = alloc 8\n"
     ^ "    vt = &E_VT\n    cell = load vt+0 as ptr\n"
     ^ "    raw = *cell\n    safe = assume_safe raw\n"
     ^ "    c = call @sa_thr_create(*safe, blk, 0, &slot)\n"
     ^ "    h = load slot+0 as i64\n"
     ^ "    c = call @sa_thr_join(h, res)\n"
     ^ "    v = load res+0 as i64\n    return v\n")
    "console.log(e.main().toString())" "42";
  Unix.putenv "SA_WASM_NO_STRUCTURED" "";
  Printf.printf "%d passed; %d failed\n" !passed !failed;

  if !failed > 0 then exit 1
