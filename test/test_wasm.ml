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

let count_occurrences s sub =
  let n = String.length s and k = String.length sub in
  let rec go i acc =
    if i + k > n then acc
    else go (i + 1) (if String.sub s i k = sub then acc + 1 else acc)
  in
  go 0 0

(* i64.const heap_magic: two per alloc site (free-list fit and bump
   header stores) and one per emitted owning release (header
   compare); a non-owning release emits nothing, so the count pins
   the provenance analysis *)
let magic_const = "\x42\x81\x40" (* unit 34: i64.const -8191 *)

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

let native_empty =
  {|
@main() -> i32:
L_ENTRY:
    value = alloc 4
    store value+0, 7 as i32
    $call void asm sideeffect "", ""()$
    result = load value+0 as i32
    !result
    !value
    return 0
|}

(* unit 16 DCE: @dead is unreachable from main and from any vtable,
   so its alloc body must not be emitted (no heap-magic const);
   @live is called, so its alloc body stays *)
let dce_dead =
  {|
@dead() -> i64:
L_ENTRY:
    buf = alloc 64
    !buf
    return 7
@live() -> i64:
L_ENTRY:
    buf = alloc 64
    !buf
    return 9
@main() -> i32:
L_ENTRY:
    r = call @live()
    !r
    return 0
|}

(* unit 17 import trim: @sa_used_extern is called from main and
   stays imported; @sa_unused_extern is never called and
   @sa_dead_extern is called only from dead @dead2, so both import
   entries must be trimmed (names absent from the module bytes) *)
let import_trim =
  {|
@extern sa_used_extern(x: i64) -> i64
@extern sa_unused_extern(x: i64) -> i64
@extern sa_dead_extern(x: i64) -> i64
@dead2() -> i64:
L_ENTRY:
    r = call @sa_dead_extern(1)
    return r
@main() -> i32:
L_ENTRY:
    r = call @sa_used_extern(2)
    !r
    return 0
|}

(* unit 20 helper extraction: 4 alloc + 4 owning-release sites in
   main share one $alloc (2 magic consts) and one $release
   (1 magic const) instead of inlining both bodies per site *)
let helper_extract =
  {|
@main() -> i32:
L_ENTRY:
    a = alloc 64
    b = alloc 64
    c = alloc 64
    d = alloc 64
    !a
    !b
    !c
    !d
    return 0
|}

(* unit 20 trunc short forms: i8/i16/i32 -> i64.extend*_s,
   u32 -> wrap+extend_i32_u *)
let trunc_short =
  {|
@main() -> i32:
L_ENTRY:
    big = 4294967301 as i64
    a = trunc big as i8
    b = trunc big as i16
    c = trunc big as i32
    d = trunc big as u32
    s = add a, b
    s = add s, c
    s = add s, d
    !s
    !a
    !b
    !c
    !d
    !big
    return 0
|}

(* unit 21 fallthrough dispatch: tail jmp/br to the next segment
   emits no dispatch; single-segment branch-free functions emit no
   br_table at all *)
let fallthrough =
  {|
@main() -> i32:
L_ENTRY:
    i = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, 10
    br done -> L_DONE, L_BODY
L_BODY:
    !done
    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_DONE:
    !done
    !i
    return 0
|}

let straight_line =
  {|
@main() -> i32:
L_ENTRY:
    a = add 40, 2
    !a
    return 0
|}

(* unit 21 peephole: cmp+br and ptr_add+load fusion *)
let peephole =
  {|
@main() -> i32:
L_ENTRY:
    buf = alloc 64
    i = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, 8
    br done -> L_DONE, L_BODY
L_BODY:
    !done
    cell = ptr_add buf, i
    v = load cell+0 as u8
    !cell
    !v
    i2 = add i, 1
    !i
    i = i2
    jmp L_LOOP
L_DONE:
    !done
    !i
    !buf
    return 0
|}

let native_nonempty =
  {|
@main() -> i32:
L_ENTRY:
    $call void asm sideeffect "nop", ""()$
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

let narrow_stores =
  {|
@main() -> i32:
L_ENTRY:
    buf = alloc 64
    store buf+0, 1 as i8
    store buf+2, 2 as i16
    store buf+4, 3 as i32
    a = load buf+0 as i8
    b = load buf+2 as i16
    c = load buf+4 as i32
    s = add a, b
    t = add s, c
    ok = eq t, 6
    !a
    !b
    !c
    !s
    !t
    !buf
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}

let fcmp_borrow_indirect =
  {|
@const VT = vtable { mul = @mul_int }
@mul_int(&self: ptr, n: i64) -> f64:
L_ENTRY:
    fac = load self+0 as f64
    nf = sitofp n as f64
    p = fmul nf, fac
    !self
    !n
    !fac
    !nf
    return p
@render(&item: ptr, n: i64) -> f64:
L_ENTRY:
    vt = &VT
    fn = load vt+0 as ptr
    result = call_indirect fn(&item, n)
    !fn
    !vt
    !item
    !n
    return result
@main() -> i32:
L_ENTRY:
    cell = alloc 8
    two_i = 2 as i32
    two_f = sitofp two_i as f64
    store cell+0, two_f as f64
    four = 4 as i64
    result = call @render(&cell, four)
    eight_i = 8 as i32
    eight_f = sitofp eight_i as f64
    le = fcmp_le result, eight_f
    gt = fcmp_gt result, eight_f
    ok = and le, gt
    !cell
    !two_i
    !two_f
    !four
    !result
    !eight_i
    !eight_f
    !le
    !gt
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 1
L_ERR:
    !ok
    return 0
|}

let http_host =
  {|
@extern sa_http_client_new(use_tls: u8, &out_client: ptr) -> u32
@extern sa_http_server_new(&out_server: ptr) -> u32
@extern sa_net_tcp_connect(&host: ptr, host_len: u64, port: u32) -> u64!
@const HOST = utf8:"127.0.0.1"
@main() -> i32:
L_ENTRY:
    slot = stack_alloc 8
    st = call @sa_http_client_new(0, &slot)
    ok = eq st, 0
    !st
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}


let owning_call =
  {|
@make_buf() -> ^ptr:
L_E:
    p = alloc 64
    store p+0, 77 as i64
    return p
@main() -> i32:
L_E:
    p = call @make_buf()
    !p
    q = alloc 64
    !q
    return 0
|}

let borrowed_call =
  {|
@choose_left(&left: ptr, &right: ptr) -> &ptr:
L_E:
    !right
    return left
@main() -> i32:
L_E:
    left = alloc 64
    right = alloc 64
    chosen = call @choose_left(&left, &right)
    !chosen
    !left
    !right
    return 0
|}

let indirect_call =
  {|
@const VT = vtable { make = @make_buf }
@make_buf() -> ^ptr:
L_E:
    p = alloc 64
    store p+0, 77 as i64
    return p
@main() -> i32:
L_E:
    vt = &VT
    fn = load vt+0 as ptr
    p = call_indirect fn()
    !fn
    !vt
    !p
    return 0
|}

let try_call =
  {|
@maybe_buf(which: i64) -> ptr!:
L_E:
    c = eq which, 0
    br c -> L_NULL, L_ALLOC
L_NULL:
    !which
    !c
    null = 0 as ptr
    return null
L_ALLOC:
    !which
    !c
    p = alloc 64
    store p+0, 88 as i64
    return p
@main() -> i32:
L_E:
    one = 1 as i64
    r = call @maybe_buf(one)
    !one
    v = ? r
    !v
    !r
    q = alloc 64
    !q
    return 0
|}

let stack_arena =
  {|
@main() -> i32:
L_E:
    s = stack_alloc 64
    !s
    a = arena_alloc 64
    !a
    b = alloc 64
    !b
    return 0
|}

let split_pressure =
  {|
@main() -> i32:
L_E:
    big = alloc 256
    !big
    s1 = alloc 32
    s2 = alloc 32
    store s1+0, 11 as i64
    store s2+0, 22 as i64
    !s2
    !s1
    big2 = alloc 256
    !big2
    return 0
|}


let escaped_call =
  {|
@make_buf() -> ^ptr:
L_E:
    p = alloc 64
    store p+0, 77 as i64
    return p
@main() -> i32:
L_E:
    p = call @make_buf()
    slot = stack_alloc 8
    store slot+0, p as ptr
    !p
    q = alloc 64
    !q
    h = load slot+0 as ptr
    !h
    !slot
    return 0
|}

let std_net_host =
  {|
@extern sa_std_net_tcp_connect(&host: ptr, len: u64, port: u32, &out: ptr) -> i32
@extern sa_std_net_udp_bind(&host: ptr, len: u64, port: u32, &out: ptr) -> i32
@extern sa_std_net_unix_pair(&left: ptr, &right: ptr) -> i32
@extern sa_std_net_error_code_name(code: i32, &out: ptr, cap: u64, &out_len: ptr) -> i32
@extern sa_std_net_poll_wait(&handles: ptr, &interests: ptr, count: u64, timeout_ms: i32, &ready: ptr, &out_count: ptr) -> i32
@const HOST = utf8:"127.0.0.1"
@main() -> i32:
L_ENTRY:
    slot = stack_alloc 8
    st = call @sa_std_net_error_code_name(3, &slot, 8, &slot)
    ok = eq st, 9
    !st
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}

let http2_host =
  {|
@extern sa_std_http2_supported(&out: ptr) -> i32
@extern sa_std_http2_client_request(&url: ptr, ulen: u64, &method: ptr, mlen: u64, &body: ptr, blen: u64, &out: ptr) -> i32
@extern sa_std_http2_get_packed_settings(&json: ptr, len: u64, &out: ptr) -> i32
@extern sa_std_http2_perform_server_handshake(&inp: ptr, ilen: u64, &set: ptr, slen: u64, &out_bytes: ptr, &out_json: ptr) -> i32
@const URL = utf8:"http://127.0.0.1/"
@main() -> i32:
L_ENTRY:
    slot = stack_alloc 8
    st = call @sa_std_http2_supported(&slot)
    ok = eq st, 0
    !st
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
  check "wasm sys_exit imports host exit"
    (contains (emit sys_exit_src) "sys_exit");
  let th = emit text_host in
  check "wasm text literal interned" (contains th "text-lit");
  check "wasm host externs imported"
    (contains th "sa_std_println" && contains th "sa_time_unix_ms");
  check "wasm text emit deterministic" (emit text_host = th);
  let tr = emit try_release in
  check "wasm try/release magic" (has_magic tr);
  check "wasm try emit deterministic" (emit try_release = tr);
  let ns = emit narrow_stores in
  check "wasm i64.store8/16/32 opcodes"
    (contains ns "\x3c\x00\x00" && contains ns "\x3d\x01\x02"
     && contains ns "\x3e\x02\x04");
  let fb = emit fcmp_borrow_indirect in
  check "wasm borrow const emits const addr" (contains fb "\x42\x80\x08");
  check "wasm indirect f64 result type"
    (contains fb "\x60\x02\x7e\x7e\x01\x7c");
  let hh = emit http_host in
  check "wasm http host externs imported"
    (contains hh "sa_http_client_new"
     && not (contains hh "sa_http_server_new")
     && not (contains hh "sa_net_tcp_connect"));
  check "wasm http emit deterministic" (emit http_host = hh);
  (* unit 20: shared helpers collapse magic consts to 3
     (alloc x2 + release x1); exact lengths pin call-site counts,
     a wrongly-emitted release call would add 4B. unit 21
     straight-line/fallthrough shrank each by 12-25B; unit 26
     table/element omission shrank each by a further 23-24B;
     unit 26 offset folding + tee/eqz peephole by 55-67B;
     unit 27 alloc exact-fit fast path adds one magic store
     (4 total) and +82B of fast-path bodies; unit 28 local
     compaction shrank each by a further 2-5B; unit 28
     32-bit heap magic shrank each by 20B (4 sites x 5B);
     unit 31 dead-code elimination shrank each by a further
     2-6B (default return-value tails); unit 33 release trim
     shrank each by a further 13B; unit 34 return/br-0 tail
     deletion shrank each by a further 1-2B and the sleb-2B
     heap magic by 12B (4 sites x 3B); unit 36 fresh-release
     inline fast path adds ~26B per fresh site (owning/try q,
     stack s+b, split big/s1/s2/big2, escaped q+slot) and the
     alloc br_if fast path +1B inline; unit 37 const-0 set
     deletion shrank each by a further 8B (helper dst/prev
     zero-init initializers); unit 37 alloc dst=0 removal
     (bump tests cur) shrank each by a further 4B; unit 38
     inline depth-2 exact pop at $alloc call sites (+2 magic
     stores per site), $alloc helper exact-scan, fresh
     releases head-link via $release_fresh (no coalescing),
     validated release whole-list scan: magic/lengths grew *)
  let oc = emit owning_call in
  check "wasm ^ptr call return release recycles"
    (count_occurrences oc magic_const = 8 && String.length oc = 1098);
  let bc = emit borrowed_call in
  check "wasm &ptr borrowed return release is no-op"
    (count_occurrences bc magic_const = 8 && String.length bc = 1059);
  let ic = emit indirect_call in
  check "wasm call_indirect return release recycles"
    (count_occurrences ic magic_const = 4);
  (* unit 26: no call_indirect / callback import / vtable -> no
     table section, element section or "table" export *)
  check "wasm table omitted without indirect/callback"
    (not (contains oc "table"));
  check "wasm table kept for call_indirect" (contains ic "table");
  let tc = emit try_call in
  check "wasm ptr! try result release recycles"
    (count_occurrences tc magic_const = 8 && String.length tc = 1149);
  let sa = emit stack_arena in
  check "wasm stack release recycles, arena release is no-op"
    (count_occurrences sa magic_const = 9 && String.length sa = 928);
  let sp = emit split_pressure in
  check "wasm split/coalesce emit deterministic" (emit split_pressure = sp);
  check "wasm split/coalesce magic sites"
    (count_occurrences sp magic_const = 11 && String.length sp = 1113);
  let ec = emit escaped_call in
  check "wasm escaped call return release is no-op"
    (count_occurrences ec magic_const = 9 && String.length ec = 965);
  (* unit 36 fresh release, unit 38: same-segment alloc + single
     release, no alias/escape -- inline empty-list link plus
     $release_fresh head-link helper, no validated fallback
     body (magic = alloc x3), exact length pins the body *)
  let fresh_release =
    {|
@main() -> i32:
L_E:
    buf = alloc 64
    store buf+0, 7 as i64
    !buf
    return 0
|}
  in
  check "wasm fresh release fast path"
    (count_occurrences (emit fresh_release) magic_const = 3
     && String.length (emit fresh_release) = 471);
  let sn = emit std_net_host in
  check "wasm std net host externs imported"
    (contains sn "sa_std_net_error_code_name"
     && not (contains sn "sa_std_net_tcp_connect")
     && not (contains sn "sa_std_net_udp_bind")
     && not (contains sn "sa_std_net_unix_pair")
     && not (contains sn "sa_std_net_poll_wait"));
  check "wasm std net emit deterministic" (emit std_net_host = sn);
  let h2 = emit http2_host in
  check "wasm http2 host externs imported"
    (contains h2 "sa_std_http2_supported"
     && not (contains h2 "sa_std_http2_client_request")
     && not (contains h2 "sa_std_http2_get_packed_settings")
     && not (contains h2 "sa_std_http2_perform_server_handshake"));
  check "wasm http2 emit deterministic" (emit http2_host = h2);
  let ne = emit native_empty in
  check "wasm empty-template native escape is no-op" (has_magic ne);
  check "wasm native empty emit deterministic" (emit native_empty = ne);
  (try
     ignore (emit native_nonempty);
     check "wasm non-empty native asm rejected loudly" false
   with Emit_wasm.Emit_error msg ->
     check "wasm non-empty native asm rejected loudly"
       (contains msg "non-empty inline asm"));
  let dd = emit dce_dead in
  check "wasm DCE dead function body stubbed"
    (has_magic dd && count_occurrences dd magic_const = 3 (* live alloc x3, fresh release head-link; dead alloc would add more *));
  check "wasm DCE emit deterministic" (emit dce_dead = dd);
  (* unit 28: dead defined functions are dropped outright, so the
     module is byte-equal to the same source without @dead *)
  check "wasm DCE dead function eliminated byte-equal"
    (dd = emit {|
@live() -> i64:
L_ENTRY:
    buf = alloc 64
    !buf
    return 9
@main() -> i32:
L_ENTRY:
    r = call @live()
    !r
    return 0
|});
  let it = emit import_trim in
  check "wasm import trim keeps used extern" (contains it "sa_used_extern");
  check "wasm import trim drops unused extern"
    (not (contains it "sa_unused_extern"));
  check "wasm import trim drops dead-only extern"
    (not (contains it "sa_dead_extern"));
  check "wasm import trim emit deterministic" (emit import_trim = it);
  let he = emit helper_extract in
  check "wasm alloc/release helpers shared"
    (has_magic he && count_occurrences he magic_const = 11
     && String.length he < 1200);
  check "wasm helper emit deterministic" (emit helper_extract = he);
  let ts = emit trunc_short in
  check "wasm trunc extend short forms"
    (contains ts "\xc2" && contains ts "\xc3" && contains ts "\xc4");
  check "wasm trunc emit deterministic" (emit trunc_short = ts);
  let ft = emit fallthrough in
  check "wasm fallthrough br has no select dispatch"
    (has_magic ft && not (contains ft "\x1b"));
  check "wasm fallthrough emit deterministic" (emit fallthrough = ft);
  let sl = emit straight_line in
  check "wasm straight-line fn has no br_table"
    (has_magic sl && not (contains sl "\x0e"));
  check "wasm straight-line emit deterministic" (emit straight_line = sl);
  let ph = emit peephole in
  check "wasm peephole cmp+br/ptr_add+load fused"
    (has_magic ph && not (contains ph "\x1b"));
  check "wasm peephole emit deterministic" (emit peephole = ph);
  (* unit 22 structured loop: while loop emits block+loop,
     whole function structures so no br_table dispatch remains *)
  check "wasm structured loop block+loop, no br_table"
    (contains ft "\x02\x40\x03\x40" && not (contains ft "\x0e"));
  check "wasm structured loop emit deterministic" (emit fallthrough = ft);
  (* unit 23 assign-copy elimination: producer-adjacent copy, dead
     copy and self copy all vanish, byte-equal to the direct form *)
  let copy_form =
    {|
@main() -> i32:
L_ENTRY:
    a = add 40, 2
    b = a
    dead = 7
    dead2 = dead
    b = b
    ok = eq b, 42
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}
  in
  let direct_form =
    {|
@main() -> i32:
L_ENTRY:
    b = add 40, 2
    ok = eq b, 42
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}
  in
  check "wasm assign copy eliminated byte-equal direct"
    (emit copy_form = emit direct_form);
  (* release of an unrelated register between producer and copy
     does not block the rename (acc2 / !acc / acc = acc2) *)
  let copy_release_between =
    {|
@main() -> i32:
L_ENTRY:
    acc = 40
    acc2 = add acc, 2
    !acc
    acc = acc2
    ok = eq acc, 42
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}
  in
  let direct_release_between =
    {|
@main() -> i32:
L_ENTRY:
    acc = 40
    acc = add acc, 2
    ok = eq acc, 42
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}
  in
  check "wasm assign copy behind release eliminated"
    (emit copy_release_between = emit direct_release_between);
  (* borrow copy is not renamed (dst must stay non-owning):
     release of the borrow stays a no-op, magic count pins it;
     unit 27 forwards the borrow into the store base slot *)
  let borrow_copy =
    {|
@main() -> i32:
L_ENTRY:
    buf = alloc 64
    p = &buf
    store p+0, 1 as i64
    !p
    !buf
    return 0
|}
  in
  check "wasm borrow copy kept, release no-op"
    (count_occurrences (emit borrow_copy) magic_const = 4
     && String.length (emit borrow_copy) = 713);
  (* unit 27 stack forwarding: single-use producer emits into
     the consumer slot; byte-equal to the nested form is not
     expressible, so pin that the forwarded module is smaller
     than the same computation with a second use (which keeps
     the local) and deterministic *)
  let fwd_form =
    {|
@main() -> i32:
L_ENTRY:
    a = add 40, 2
    ok = eq a, 42
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}
  in
  let two_use_form =
    {|
@main() -> i32:
L_ENTRY:
    a = add 40, 2
    b = add a, a
    ok = eq b, 84
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}
  in
  check "wasm stack forwarding deterministic"
    (emit fwd_form = emit fwd_form);
  check "wasm stack forwarding shrinks vs two-use"
    (String.length (emit fwd_form) < String.length (emit two_use_form));
  (* unit 30 chain forwarding: a -> b -> eq/br, each single-use,
     emits without set/get through locals; two-use b breaks it *)
  let chain_form =
    {|
@main() -> i32:
L_ENTRY:
    a = add 40, 2
    b = add a, 1
    ok = eq b, 43
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}
  in
  let chain_two_use =
    {|
@main() -> i32:
L_ENTRY:
    a = add 40, 2
    b = add a, 1
    c = add b, b
    ok = eq c, 86
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}
  in
  check "wasm chain forwarding shrinks vs two-use"
    (String.length (emit chain_form)
     < String.length (emit chain_two_use));
  (* bitcast operand must come from the forwarded slot, not a
     get of the never-written producer local (census 344) *)
  let bitcast_fwd =
    {|
@main() -> i32:
L_ENTRY:
    max = 18446744073709551615 as u64
    s = bitcast max as i64
    ok = eq s, -1
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return 0
L_ERR:
    !ok
    return 1
|}
  in
  (* unit 28 local compaction: a set-only register (call result
     never read) drops its local, the set rewrites to drop, so
     the module matches the same source discarding via !r *)
  check "wasm local compaction set-only byte-equal"
    (emit {|
@live() -> i64:
L_ENTRY:
    return 9
@main() -> i32:
L_ENTRY:
    r = call @live()
    return 0
|} = emit {|
@live() -> i64:
L_ENTRY:
    return 9
@main() -> i32:
L_ENTRY:
    r = call @live()
    !r
    return 0
|});
  (* unit 34: const -1; const -1; i64.eq folds to i32.const 1 --
     the folded const still proves the forwarded operand was the
     const, not a get of the never-written producer local *)
  check "wasm bitcast forwarding emits operand const"
    (contains (emit bitcast_fwd) "\x41\x01\x45\x0d\x00");
  (* unit 31 dead-code elimination: the default return-value
     tail after an explicit return drops out, so an f64 getter
     carries no dead f64.const 0 *)
  check "wasm dead return tail eliminated"
    (count_occurrences
       (emit {|
@get(p: ptr) -> f64:
L_ENTRY:
    v = load p+0 as f64
    return v
@main() -> i32:
L_ENTRY:
    buf = alloc 8
    x = call @get(buf)
    !buf
    return 0
|})
       "\x44\x00\x00\x00\x00\x00\x00\x00\x00" = 0);
  (* unit 31 identity const-op: x+0 emits byte-equal to x *)
  check "wasm identity add-zero byte-equal"
    (emit {|
@f(x: i64) -> i64:
L_ENTRY:
    y = add x, 0
    return y
@main() -> i32:
L_ENTRY:
    r = call @f(7)
    return 0
|} = emit {|
@f(x: i64) -> i64:
L_ENTRY:
    return x
@main() -> i32:
L_ENTRY:
    r = call @f(7)
    return 0
|});
  (* unit 34: return before the function end and br 0 to the
     immediately following end delete; const;const;binop folds.
     A loop back-edge br 0 before end must stay (infinite loop
     shape differs from fallthrough) *)
  check "wasm const fold byte-equal"
    (emit {|
@f() -> i64:
L_ENTRY:
    y = add 40, 2
    return y
@main() -> i32:
L_ENTRY:
    r = call @f()
    return 0
|} = emit {|
@f() -> i64:
L_ENTRY:
    return 42
@main() -> i32:
L_ENTRY:
    r = call @f()
    return 0
|});
  (* unit 33 regression: peephole decoder read two operands for
     memory.fill (fc 11, one memidx), desyncing and letting the
     dead-code filter delete the rest of the body -- memset
     followed by more code must keep that code, and a forwarded
     memmove must emit memory.copy (fc 10), not table.init *)
  let memset_tail ret =
    Printf.sprintf
      {|
@main() -> i32:
L_ENTRY:
    buf = alloc 64
    memset buf, 7, 64
    v = load buf+0 as u8
    !buf
    ok = eq v, 7
    !v
    br ok -> L_OK, L_ERR
L_OK:
    !ok
    return %d
L_ERR:
    !ok
    return 1
|}
      ret
  in
  check "wasm memset keeps following code"
    (contains (emit (memset_tail 0)) "\xfc\x0b\x00"
     && emit (memset_tail 0) <> emit (memset_tail 2));
  check "wasm forwarded memmove emits memory.copy"
    (let m =
       emit
         {|
@main() -> i32:
L_ENTRY:
    src = alloc 64
    dst = alloc 64
    memmove dst, src, 64
    !src
    !dst
    return 0
|}
     in
     contains m "\xfc\x0a\x00\x00" && not (contains m "\xfc\x0c"));
  (* unit 33 negated branch condition: an slt guard whose
     fallthrough is the then side emits sge; br_if, no eqz *)
  check "wasm negated cmp branch inverts opcode"
    (let m =
       emit
         {|
@f(x: i64) -> i64:
L_ENTRY:
    small = slt x, 2
    br small -> L_BASE, L_REC
L_BASE:
    !small
    return x
L_REC:
    !small
    y = sub x, 1
    r = call @f(y)
    !y
    return r
@main() -> i32:
L_ENTRY:
    r = call @f(10)
    return 0
|}
     in
     contains m "\x59\x0d" && not (contains m "\x53\x45\x0d"));
  (* unit 37: const 0; local.set of a non-param local with no
     prior reference outside a loop deletes (zero-init) -- the
     zeroed register reads as the constant, byte-equal to the
     literal form *)
  check "wasm const0 set deleted byte-equal"
    (emit {|
@f() -> i64:
L_ENTRY:
    x = 0
    y = add x, 1
    return y
@main() -> i32:
L_ENTRY:
    r = call @f()
    return 0
|} = emit {|
@f() -> i64:
L_ENTRY:
    y = add 0, 1
    return y
@main() -> i32:
L_ENTRY:
    r = call @f()
    return 0
|});
  (* unit 38: 64-bit store then load of the same (base, offset)
     in one segment forwards the stored value -- byte-equal to
     the assign form; a narrow store must not forward (the load
     sign-extends the truncated byte) *)
  check "wasm store-load forwarded byte-equal"
    (emit {|
@f() -> i64:
L_ENTRY:
    buf = alloc 64
    store buf+0, 41 as i64
    v = load buf+0 as i64
    !buf
    return v
@main() -> i32:
L_ENTRY:
    r = call @f()
    return 0
|} = emit {|
@f() -> i64:
L_ENTRY:
    buf = alloc 64
    store buf+0, 41 as i64
    v = 41
    !buf
    return v
@main() -> i32:
L_ENTRY:
    r = call @f()
    return 0
|});
  check "wasm narrow store-load not forwarded"
    (contains
       (emit {|
@f() -> i64:
L_ENTRY:
    buf = alloc 64
    store buf+0, 511 as i8
    v = load buf+0 as i8
    !buf
    return v
@main() -> i32:
L_ENTRY:
    r = call @f()
    return 0
|})
       "\x30");
  (* unit 38 census 388: U64 load must not forward (assign would
     lose the unsigned prim, rem would lower signed) *)
  check "wasm u64 store-load not forwarded"
    (contains
       (emit {|
@main() -> i32:
L_ENTRY:
    max = 18446744073709551615 as u64
    buf = alloc 8
    store buf+0, max as u64
    ld = load buf+0 as u64
    !buf
    r = rem ld, 2
    ok = eq r, 1
    br ok -> L_OK, L_ERR
L_OK:
    return 0
L_ERR:
    return 1
|})
       "\x82");
  check "wasm ctsel emits select"
    (contains
       (emit {|
@main() -> i32:
L_ENTRY:
    x = ctsel 1, 10, 20
    y = ctsel_mask 0, 10, 20
    s = add x, y
    ok = eq s, 30
    br ok -> L_OK, L_ERR
L_OK:
    return 0
L_ERR:
    return 1
|})
       "\x50\x1b");
  check "wasm rdtsc imports clock"
    (contains
       (emit {|
@main() -> i32:
L_ENTRY:
    t = rdtsc
    ok = ugt t, 0
    br ok -> L_OK, L_ERR
L_OK:
    return 0
L_ERR:
    return 1
|})
       "sa_time_unix_ns");
  Printf.printf "wasm tests: %d passed, %d failed\n%!" !passed !failed;
  if !failed > 0 then exit 1
