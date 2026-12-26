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

let check_err name src =
  match
    (try ignore (Emit_wasm.emit_wasm (Flattener.parse_string src)); `Ok
     with Emit_wasm.Emit_error _ -> `Err | e -> `Other (Printexc.to_string e))
  with
  | `Err -> report name true ""
  | `Ok -> report name false "emitted, want Emit_error"
  | `Other msg -> report name false ("wrong exception: " ^ msg)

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
  check_err "extern call loud"
    ("@extern sa_print_bytes(&msg: ptr, len: u64) -> void\n"
     ^ "@main() -> i32:\nL_ENTRY:\n    call @sa_print_bytes(0, 0)\n    return 0\n");
  check_err "alloc loud (cluster 2)"
    "@f() -> i64:\nL_ENTRY:\n    p = alloc 8\n    return 0\n";
  Printf.printf "%d passed; %d failed\n" !passed !failed;
  if !failed > 0 then exit 1
