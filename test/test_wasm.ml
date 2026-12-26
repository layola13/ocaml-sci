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
    "console.log(e.f().toString())" "8";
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
  check_run "bump pages reading (release debt)"
    (let buf = Buffer.create 4096 in
     Buffer.add_string buf "@f() -> i64:\nL_ENTRY:\n";
     for i = 0 to 49 do
       Buffer.add_string buf
         (Printf.sprintf "    p%d = alloc 4096\n    !p%d\n" i i)
     done;
     Buffer.add_string buf "    return 0\n";
     Buffer.contents buf)
    "e.f();console.log(e.memory.buffer.byteLength)" "262144";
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
     ^ "+view.getBigInt64(1024,true).toString())")
    "65536,262144,77,77";
  check_run "bigint untag large"
    ("@f(a: i64) -> i64:\nL_ENTRY:\n    s = add a, 1\n"
     ^ "    return s\n")
    "console.log(((e.f(9007199254740993n*2n+1n)-1n)/2n).toString())"
    "9007199254740993";
  check_run "float load/store/arith"
    ("@f(a: f64) -> f64:\nL_ENTRY:\n    p = alloc 8\n"
     ^ "    store p+0, a as f64\n    v = load p+0 as f64\n"
     ^ "    w = add v, v\n    return w\n")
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
    "console.log(e.f().toString())" "223";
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
    ("@export a(x: i64) -> i64:\nL_ENTRY:\n    return x\n"
     ^ "@export b(x: f64) -> f64:\nL_ENTRY:\n    return x\n"
     ^ "@main(p: ptr) -> i64:\nL_ENTRY:\n"
     ^ "    v = call_indirect p(&p)\n    return v\n");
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
  Printf.printf "%d passed; %d failed\n" !passed !failed;
  if !failed > 0 then exit 1
