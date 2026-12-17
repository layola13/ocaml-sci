(* WASM backend unit-1 tests: structural checks on emitted modules.
   Execution checks (Node) live in tools/wasm_run.mjs + docs/WASM.md;
   this suite stays pure-OCaml so it runs anywhere dune does. *)

let passed = ref 0
let failed = ref 0

let check name cond =
  if cond then begin
    incr passed;
    Printf.printf "ok   %s\n%!" name
  end
  else begin
    incr failed;
    Printf.printf "FAIL %s\n%!" name
  end

let emit src =
  let m = Compile.load_source ~filename:"<wasm-test>" src in
  ignore (Compile.verify m);
  Emit_wasm.emit_wasm m

let has_magic s =
  String.length s > 8 && String.sub s 0 8 = "\x00asm\x01\x00\x00\x00"

let contains s sub =
  let n = String.length s and k = String.length sub in
  let rec go i = i + k <= n && (String.sub s i k = sub || go (i + 1)) in
  k = 0 || go 0

let hello =
  {|
@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const HELLO_MSG = utf8:"hello, saasm\n"
@main() -> i32:
L_ENTRY:
    call @sa_print_bytes(&HELLO_MSG, 13)
    return 0
|}

let fib =
  {|
@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@const OK_MSG = utf8:"ok\n"
@const ERR_MSG = utf8:"err\n"
@fib(n: i64) -> i64:
L_ENTRY:
    small = slt n, 2
    br small -> L_BASE, L_REC
L_BASE:
    !small
    return n
L_REC:
    !small
    n1 = sub n, 1
    a = call @fib(n1)
    !n1
    n2 = sub n, 2
    b = call @fib(n2)
    !n2
    !n
    s = add a, b
    !a
    !b
    return s
@main() -> i32:
L_ENTRY:
    r = call @fib(10)
    ok = eq r, 55
    !r
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    call @sa_print_bytes(&OK_MSG, 3)
    return 0
L_ERR:
    !ok
    call @sa_print_bytes(&ERR_MSG, 4)
    return 1
|}

let mem_ops =
  {|
@main() -> i32:
L_ENTRY:
    buf = alloc 64
    store buf+0, 40 as i64
    v = load buf+0 as i64
    w = add v, 2
    !v
    ok = eq w, 42
    !w
    !buf
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}

let sys_exit_src =
  {|
@extern sys_exit(code: i32) -> void
@main() -> i32:
L_ENTRY:
    call @sys_exit(42)
    return 0
|}

let text_host =
  {|
@extern sa_std_println(&msg: ptr, len: u64) -> i64
@extern sa_time_unix_ms() -> i64
@main() -> i32:
L_ENTRY:
    msg = "text-lit"
    r = call @sa_std_println(&msg, 8)
    !msg
    !r
    now = call @sa_time_unix_ms()
    ok = sgt now, 0
    !now
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}

let try_release =
  {|
@h() -> i64!:
L_E:
    return 9
@main() -> i32:
L_E:
    r = call @h()
    v = ? r
    ok = eq v, 9
    !r
    !v
    buf = alloc 64
    store buf+0, 1 as i64
    !buf
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}

let () =
  let h = emit hello in
  check "wasm hello magic" (has_magic h);
  check "wasm hello imports env.sa_print_bytes"
    (contains h "env" && contains h "sa_print_bytes");
  check "wasm hello exports main+memory"
    (contains h "main" && contains h "memory");
  check "wasm hello carries const bytes" (contains h "hello, saasm\n");
  check "wasm emit deterministic" (emit hello = h);
  let f = emit fib in
  check "wasm fib magic" (has_magic f);
  check "wasm fib larger than hello" (String.length f > String.length h);
  let mm = emit mem_ops in
  check "wasm alloc/load/store magic" (has_magic mm);
  (try
     ignore (emit sys_exit_src);
     check "wasm sys_exit rejected loudly" false
   with Emit_wasm.Emit_error msg ->
     check "wasm sys_exit rejected loudly" (contains msg "UnsupportedSysExit"));
  let th = emit text_host in
  check "wasm text literal interned" (contains th "text-lit");
  check "wasm host externs imported"
    (contains th "sa_std_println" && contains th "sa_time_unix_ms");
  check "wasm text emit deterministic" (emit text_host = th);
  let tr = emit try_release in
  check "wasm try/release magic" (has_magic tr);
  check "wasm try emit deterministic" (emit try_release = tr);
  Printf.printf "wasm tests: %d passed, %d failed\n%!" !passed !failed;
  if !failed > 0 then exit 1
