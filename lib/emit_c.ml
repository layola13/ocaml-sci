(* SA -> C backend (ruili-c, 2026-12-17).

   Minimal scalar/ptr subset, differential against the interpreter
   and the ASM backend on the examples + probe cases in
   test/test_sci.ml (test_emit_c):

   - every SA register is a [uint64_t] slot; pointers ride in slots
     via [uintptr_t] casts, floats as f64 bit patterns (the ASM
     backend's internal convention);
   - fallible functions return [struct sa_fallible { status; value }]
     mirroring the ASM rax=status / rdx=payload convention; a call
     result register [r] also gets a shadow status slot [r__status]
     consumed by [?] (Try_op/Try_bare);
   - [@const] globals become static byte arrays (vtable consts become
     arrays of function pointers); [&NAME] is the array address;
   - defined functions are [sa_<name>]; externs keep their C name.
     The builtin externs sa_print_bytes/sys_print, sys_exit/sa_sys_exit,
     sys_argc and sys_argv are implemented inline when declared but
     not defined, as is the core surface with interpreter semantics
     (sa_std_println, sa_modstate_*, sa_fmt_* buffer family).
     Builtin definitions are static; core definitions are weak on
     GNU/Clang (SA_CORE_LINK, static elsewhere) so a linked sa_std
     runtime strong symbol overrides them while the standalone
     link keeps the inline semantics.  Libc
     externs (malloc/free/strlen/printf/...) resolve against libc.
     Every other extern gets a weak stub definition returning an
     error sentinel with a stderr diagnostic, so generated C links
     standalone and a real sa_std runtime strong symbol overrides
     the stub at link time.  That covers 1271 extern names the
     interpreter implements (of 1300 in its dispatch) plus any
     unknown name, where the interpreter traps (exit 1) and
     emit_asm stubs exit 99: a program ignoring the sentinel
     computes on wrongly after the diagnostic.  Abort-vs-sentinel
     is a registered semantic ruling, not decided here.  Libc
     names the generated C itself calls resolve against libc,
     never stub (a stub exit/calloc/fprintf would hijack the
     whole program), and extern/defined/const names colliding
     with emitted C symbols fail loudly with Emit_error;
   - [@main] gets an [int main] wrapper (fallible main returns its
     payload on success, status otherwise, matching the interpreter);
   - panic exits 128 + (code & 127), division by zero panics 100,
     matching the ASM backend;
   - atomic ordering words map to the matching __ATOMIC_* memory
     order (load/store via __atomic_load_n/__atomic_store_n, RMW via
     fetch builtins, cmpxchg success/failure as written with the
     flattener defaults, fence via __atomic_thread_fence); the
     C-invalid release/acq_rel load and acquire/acq_rel store
     strengthen to seq_cst. min/max/umin/umax RMW is a CAS loop with
     interpreter semantics (full-64-bit operand compare against the
     ty-extended current value);
   - release/move/transfer are no-ops except that releasing a heap
     alloc root frees it when the root provably cannot be reached
     after the release (single definition in the function, never
     stored to memory, never a call argument, never returned or
     transferred, and no interior/borrow alias dereferenced at or
     after the release; the referee traps use-after-release and
     double release but allows interior-alias and loaded-back
     dereference after the root release, hence the extra checks).
     Param, call-result, assign-move, stack and escaped roots leak
     rather than guess at their origin.  Labels no jump targets
     (entry labels) are omitted, keeping the output clean under
     -Wunused-label;
   - tracked types (zext source width, printf variadic conversion)
     are a flow-sensitive may-analysis over the CFG mirroring the
     interpreter's frame_ty rules; at a branch merge where the
     possible types disagree on mask width or float-vs-integer
     argument form, emission fails loudly with [Emit_error]
     instead of silently computing wrong on one path;
   - anything outside the subset (native asm, va_*, v128 ops)
     fails loudly with [Emit_error], never silently;
   - portability: generated C is ISO C99/C11 (clean under
     -pedantic-errors) apart from a guarded GNU/Clang surface --
     SA_UNUSED/SA_WEAK attributes (empty elsewhere, weak-stub
     override then fails loudly at link time), SA_ALLOCA (POSIX
     alloca / MSVC _alloca / __builtin_alloca), the __atomic
     builtins for atomic ops on plain memory (no
     semantics-identical C11 <stdatomic.h> spelling, guarded with
     #error off GNU/Clang) and __builtin_ia32_rdtsc (x86 only,
     guarded). *)

open Sa_types
open Syntax

exception Emit_error of string

let emit_error msg = raise (Emit_error msg)

let dedup_types tys =
  List.fold_left
    (fun acc t -> if List.mem t acc then acc else t :: acc)
    [] tys

let sanitize s =
  let b = Buffer.create (String.length s + 4) in
  String.iter
    (fun c ->
       if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
          || (c >= '0' && c <= '9') || c = '_'
       then Buffer.add_char b c
       else Buffer.add_char b '_')
    s;
  let r = Buffer.contents b in
  if r = "" then "anon"
  else if r.[0] >= '0' && r.[0] <= '9' then "r_" ^ r
  else r

let c_keywords =
  [ "auto"; "break"; "case"; "char"; "const"; "continue"; "default";
    "do"; "double"; "else"; "enum"; "extern"; "float"; "for"; "goto";
    "if"; "inline"; "int"; "long"; "register"; "restrict"; "return";
    "short"; "signed"; "sizeof"; "static"; "struct"; "switch";
    "typedef"; "union"; "unsigned"; "void"; "volatile"; "while";
    "main" ]

let reg_name r =
  let s = sanitize r in
  if List.mem s c_keywords then "r_" ^ s else s

let status_name r = reg_name r ^ "__status"
let fn_name (s : func_sig) = "sa_" ^ sanitize s.fname
let const_name (c : const_decl) = "sa_const_" ^ sanitize c.cname

let c_type = function
  | Void -> "void"
  | I1 | I8 -> "int8_t"
  | I16 -> "int16_t"
  | I32 -> "int32_t"
  | I64 -> "int64_t"
  | U8 -> "uint8_t"
  | U16 -> "uint16_t"
  | U32 -> "uint32_t"
  | U64 -> "uint64_t"
  | F32 -> "float"
  | F64 -> "double"
  | Ptr | Blob_handle -> "void *"
  | V128 -> "uint64_t"

let is_signed = function
  | I1 | I8 | I16 | I32 | I64 -> true
  | _ -> false

(* SA atomic ordering words map to the matching C11 __atomic memory
   order. C has no release/acq_rel load and no acquire/acq_rel store,
   but the SA surface allows them (flattener/referee do not reject);
   strengthen those to seq_cst rather than emit an invalid memory
   model. RMW and fence accept every ordering as written. *)
let atomic_order (o : atomic_ordering) =
  match o with
  | Relaxed -> "__ATOMIC_RELAXED"
  | Acquire -> "__ATOMIC_ACQUIRE"
  | Release -> "__ATOMIC_RELEASE"
  | Acq_rel -> "__ATOMIC_ACQ_REL"
  | Seq_cst -> "__ATOMIC_SEQ_CST"

let load_order (o : atomic_ordering) : atomic_ordering =
  match o with Release | Acq_rel -> Seq_cst | o -> o

let store_order (o : atomic_ordering) : atomic_ordering =
  match o with Acquire | Acq_rel -> Seq_cst | o -> o

(* failure ordering for the min/max CAS loop: never release/acq_rel,
   never stronger than the success ordering *)
let cas_fail_order (o : atomic_ordering) : atomic_ordering =
  match o with
  | Relaxed | Release -> Relaxed
  | Acquire | Acq_rel -> Acquire
  | Seq_cst -> Seq_cst

let escape_c_string s =
  let b = Buffer.create (String.length s * 2) in
  String.iter
    (fun c ->
       let n = Char.code c in
       if c = '"' then Buffer.add_string b "\\\""
       else if c = '\\' then Buffer.add_string b "\\\\"
       else if n >= 32 && n < 127 then Buffer.add_char b c
       else Buffer.add_string b (Printf.sprintf "\\%03o" n))
    s;
  Buffer.contents b

let builtin_externs =
  [ "sa_print_bytes"; "sys_print"; "sys_exit"; "sa_sys_exit";
    "sys_argc"; "sys_argv"; "sys_write_file"; "sys_read_file" ]

(* Sys intrinsics the interpreter and emit_asm accept without an
   @extern declaration (called-or-declared).  emit_c synthesizes the
   declaration so the builtin definition below links; signatures
   match lib/interp.ml native_sys semantics. *)
let intrinsic_sigs =
  let param pname pty = { pname; pty; pcap = Borrow; pnominal = None } in
  let sig_ fname params return_ty =
    { fid = -1; fname; params; fkind = External; return_cap = None;
      return_ty; return_nominal = None; return_fallible = false;
      entry = -1; is_variadic = false; ignored = false;
      should_panic = false }
  in
  [ sig_ "sa_print_bytes" [ param "msg" Ptr; param "len" U64 ] Void;
    sig_ "sys_print" [ param "msg" Ptr; param "len" U64 ] Void;
    sig_ "sys_exit" [ param "code" I64 ] Void;
    sig_ "sa_sys_exit" [ param "code" I64 ] Void;
    sig_ "sys_argc" [] I64;
    sig_ "sys_argv" [ param "i" I64 ] Ptr;
    sig_ "sys_write_file"
      [ param "path" Ptr; param "path_len" U64; param "data" Ptr;
        param "data_len" U64 ]
      I64;
    sig_ "sys_read_file"
      [ param "path" Ptr; param "path_len" U64; param "out_len" Ptr ]
      Ptr ]

(* Core extern surface implemented inline with interpreter semantics
   (lib/interp.ml): println, module state, and the sa_fmt_* buffer
   family.  Definitions carry SA_CORE_LINK (weak on GNU/Clang,
   static elsewhere), generated from the declared
   signature; an unexpected arity falls back to a weak stub. *)
let core_externs =
  [ "sa_std_println"; "sa_modstate_get_u64"; "sa_modstate_set_u64";
    "sa_fmt_i64"; "sa_fmt_u64"; "sa_fmt_f64"; "sa_fmt_f64_shortest";
    "sa_fmt_bool"; "sa_fmt_bytes"; "sa_fmt_buffer_data";
    "sa_fmt_buffer_len"; "sa_fmt_buffer_free"; "sa_fmt_i64_into";
    "sa_fmt_u64_into"; "sa_fmt_f64_into"; "sa_fmt_f64_shortest_into";
    "sa_fmt_bool_into"; "sa_fmt_bytes_into" ]

(* Externs provided by libc itself: no declaration or stub is emitted
   (a typed redeclaration would conflict with the libc prototype, and
   the link step resolves them against libc).  This must include
   every libc name the generated C itself calls (exit, calloc,
   fprintf, fwrite, fflush, putchar, snprintf, atoi, strtod):
   a weak stub for one of those would override libc for the whole
   program, hijacking sa_panic's exit, SA alloc's calloc and the
   stub diagnostic's own fprintf.  The noreturn terminators
   abort/_exit/_Exit are the same hijack class. *)
let libc_externs =
  [ "malloc"; "realloc"; "free"; "memcpy"; "memmove"; "memset";
    "memcmp"; "strlen"; "printf"; "exit"; "_exit"; "_Exit"; "abort";
    "calloc"; "putchar"; "fprintf"; "fwrite"; "fflush"; "snprintf";
    "atoi"; "strtod" ]

let emit_c (m : module_) : string =
  (* synthesize declarations for called-but-undeclared sys intrinsics *)
  let m =
    let called = ref [] in
    Array.iter
      (fun inst ->
         match inst.body with
         | Call { func; _ } ->
             if not (List.mem func !called) then called := func :: !called
         | _ -> ())
      m.insts;
    let synth =
      List.filter
        (fun s ->
           List.mem s.fname !called
           && not (List.exists (fun d -> d.fname = s.fname) m.sigs))
        intrinsic_sigs
    in
    if synth = [] then m else { m with sigs = m.sigs @ synth }
  in
  let buf = Buffer.create 8192 in
  let emit s =
    Buffer.add_string buf s;
    Buffer.add_char buf '\n'
  in
  let defined =
    List.filter (fun s -> has_body s && s.fkind <> Test_func) m.sigs
  in
  let externs =
    let seen = ref [] in
    List.filter
      (fun s ->
         s.fkind = External
         && not (List.exists (fun d -> d.fname = s.fname) defined)
         && not (List.mem s.fname !seen)
         && (seen := s.fname :: !seen; true))
      m.sigs
  in
  let value_expr = function
    | Reg r -> reg_name r
    | Const_ref name ->
        (match find_const m name with
         | Some c ->
             Printf.sprintf "((uint64_t)(uintptr_t)%s)" (const_name c)
         | None ->
             (match find_sig m name with
              | Some s when has_body s ->
                  Printf.sprintf "((uint64_t)(uintptr_t)%s)" (fn_name s)
              | Some s ->
                  Printf.sprintf "((uint64_t)(uintptr_t)%s)"
                    (sanitize s.fname)
              | None ->
                  emit_error
                    (Printf.sprintf
                       "emit_c: unknown const/function reference &%s" name)))
    | Imm n -> Printf.sprintf "((uint64_t)(%LdLL))" n
    | Imm_u n -> Printf.sprintf "((uint64_t)(%LdLL))" n
    | Float_lit f ->
        (* %.17g spells non-finite values inf/-inf/nan, which C99
           does not declare; emit the exact bit pattern instead *)
        (match classify_float f with
         | FP_infinite | FP_nan ->
             Printf.sprintf "((uint64_t)0x%LxULL)" (Int64.bits_of_float f)
         | FP_normal | FP_subnormal | FP_zero ->
             Printf.sprintf "sa_bits(%.17g)" f)
    | Text_lit t ->
        Printf.sprintf "((uint64_t)(uintptr_t)\"%s\")" (escape_c_string t)
  in
  let arg_expr (a : call_arg) = value_expr a.aval in
  let ret_c_type (s : func_sig) =
    if s.return_fallible then "struct sa_fallible" else "uint64_t"
  in
  let params_decl (s : func_sig) =
    match s.params with
    | [] -> "void"
    | ps ->
        String.concat ", "
          (List.map (fun p -> "uint64_t " ^ reg_name p.pname) ps)
  in
  emit "/* generated by ocaml-sci emit_c (ruili-c) */";
  emit "#include <stdint.h>";
  emit "#include <stddef.h>";
  emit "#include <stdlib.h>";
  emit "#include <string.h>";
  emit "#include <stdio.h>";
  (* Portability surface (GNU flavour inventory): the generated C is
     ISO C99/C11 apart from the guarded items below.
     - SA_UNUSED / SA_WEAK: __attribute__ on GNU/Clang, empty
       elsewhere.  Without weak symbols the extern stubs become
       strong definitions, so linking the sa_std runtime then fails
       loudly with duplicate symbols instead of overriding.
     - SA_CORE_LINK: weak on GNU/Clang, so a linked sa_std runtime
       strong symbol overrides the inline core definition (the
       standalone link keeps the interpreter semantics); static
       elsewhere, exactly the pre-weak behaviour, since a strong
       core definition would duplicate-symbol against both the
       runtime and a second generated TU.  Builtin externs stay
       static on every flavour: their semantics are definitional
       (print/exit/argc/argv wired to main's globals), not runtime
       policy.  A runtime overriding part of the core family must
       provide the whole family: fmt handles and modstate are
       interpreted by whichever side defines the buffer/state
       trio, so a partial override splits handle semantics.
       Archive note: a weak core definition satisfies the
       reference, so an archive runtime member is only pulled by
       some other undefined symbol (same as the weak stubs).
     - SA_ALLOCA: POSIX alloca (<alloca.h>) where present, MSVC
       _alloca, else __builtin_alloca; same stack semantics.
     - Atomic ops use the GNU/Clang __atomic builtins on plain
       memory; there is no semantics-identical C11 <stdatomic.h>
       spelling for atomic access through unqualified pointers, so
       that surface is guarded, not translated.
     - rdtsc uses __builtin_ia32_rdtsc (x86 GNU/Clang only). *)
  emit "#if defined(__GNUC__) || defined(__clang__)";
  emit "#define SA_UNUSED __attribute__((unused))";
  emit "#define SA_WEAK __attribute__((weak))";
  emit "#define SA_CORE_LINK __attribute__((weak))";
  emit "#else";
  emit "#define SA_UNUSED";
  emit "#define SA_WEAK";
  emit "#define SA_CORE_LINK static";
  emit "#endif";
  emit "#if defined(__has_include)";
  emit "# if __has_include(<alloca.h>)";
  emit "#  include <alloca.h>";
  emit "#  define SA_ALLOCA alloca";
  emit "# endif";
  emit "#endif";
  emit "#ifndef SA_ALLOCA";
  emit "# if defined(_MSC_VER)";
  emit "#  include <malloc.h>";
  emit "#  define SA_ALLOCA _alloca";
  emit "# else";
  emit "#  define SA_ALLOCA __builtin_alloca";
  emit "# endif";
  emit "#endif";
  let uses_atomic =
    Array.exists
      (fun inst ->
         match inst.body with
         | Atomic_load _ | Atomic_store _ | Atomic_rmw _ | Cmpxchg _
         | Fence _ -> true
         | _ -> false)
      m.insts
  in
  let uses_rdtsc =
    Array.exists
      (fun inst -> match inst.body with Rdtsc _ -> true | _ -> false)
      m.insts
  in
  if uses_atomic then begin
    emit "#if !defined(__GNUC__) && !defined(__clang__)";
    emit
      "#error \"emit_c: atomic ops use GNU/Clang __atomic builtins\"";
    emit "#endif"
  end;
  if uses_rdtsc then begin
    emit
      "#if !(defined(__GNUC__) || defined(__clang__)) || !(defined(__x86_64__) || defined(__i386__))";
    emit
      "#error \"emit_c: rdtsc uses __builtin_ia32_rdtsc (x86 GNU/Clang only)\"";
    emit "#endif"
  end;
  emit "struct sa_fallible { uint64_t status; uint64_t value; };";
  emit "static SA_UNUSED double sa_f64(uint64_t x) { double d; memcpy(&d, &x, 8); return d; }";
  emit "static SA_UNUSED uint64_t sa_bits(double d) { uint64_t x; memcpy(&x, &d, 8); return x; }";
  emit "static SA_UNUSED uint64_t sa_sext(uint64_t x, int bits) {";
  emit "  if (bits >= 64) return x;";
  emit "  uint64_t m = 1ULL << (bits - 1);";
  emit "  x &= ((1ULL << bits) - 1ULL);";
  emit "  return (x ^ m) - m;";
  emit "}";
  emit "static SA_UNUSED void sa_panic(uint64_t code) {";
  emit "  fprintf(stderr, \"panic %llu\\n\", (unsigned long long)code);";
  emit "  exit((int)(128 + (code & 127)));";
  emit "}";
  emit "static SA_UNUSED int sa_argc_g; static SA_UNUSED char **sa_argv_g;";
  List.iter
    (fun (s : func_sig) ->
       if List.mem s.fname builtin_externs then
         match s.fname with
         | "sa_print_bytes" | "sys_print" ->
             emit
               (Printf.sprintf
                  "static void %s(void *msg, uint64_t len) { fwrite(msg, 1, (int64_t)len > 0 ? (size_t)len : 0, stdout); fflush(stdout); }"
                  (sanitize s.fname))
         | "sys_exit" | "sa_sys_exit" ->
             emit
               (Printf.sprintf
                  "static void %s(int64_t code) { exit((int)code); }"
                  (sanitize s.fname))
         | "sys_argc" ->
             emit "static int64_t sys_argc(void) { return sa_argc_g; }"
         | "sys_argv" ->
             emit
               "static void *sys_argv(int64_t i) { return (i >= 0 && i < sa_argc_g) ? (void *)sa_argv_g[i] : (void *)0; }"
         | "sys_write_file" ->
             (* interp native_sys: create/truncate, bytes written
                or -1 on any failure; path is length-delimited *)
             emit "static int64_t sys_write_file(void *path, uint64_t plen, void *data, uint64_t dlen) {";
             emit "  char *p = (char *)malloc((size_t)plen + 1);";
             emit "  if (!p) return -1;";
             emit "  memcpy(p, path, (size_t)plen); p[plen] = 0;";
             emit "  FILE *f = fopen(p, \"wb\"); free(p);";
             emit "  if (!f) return -1;";
             emit "  size_t w = dlen ? fwrite(data, 1, (size_t)dlen, f) : 0;";
             emit "  int bad = (w != (size_t)dlen) || fclose(f) != 0;";
             emit "  return bad ? -1 : (int64_t)dlen;";
             emit "}"
         | "sys_read_file" ->
             (* interp native_sys: whole file into a fresh buffer,
                length via out slot (zeroed first), null on failure *)
             emit "static void *sys_read_file(void *path, uint64_t plen, void *out_len) {";
             emit "  *(uint64_t *)out_len = 0;";
             emit "  char *p = (char *)malloc((size_t)plen + 1);";
             emit "  if (!p) return (void *)0;";
             emit "  memcpy(p, path, (size_t)plen); p[plen] = 0;";
             emit "  FILE *f = fopen(p, \"rb\"); free(p);";
             emit "  if (!f) return (void *)0;";
             emit "  size_t cap = 8192, len = 0;";
             emit "  char *buf = (char *)malloc(cap);";
             emit "  if (!buf) { fclose(f); return (void *)0; }";
             emit "  for (;;) {";
             emit "    if (len == cap) { char *nb = (char *)realloc(buf, cap * 2); if (!nb) { free(buf); fclose(f); return (void *)0; } buf = nb; cap *= 2; }";
             emit "    size_t n = fread(buf + len, 1, cap - len, f);";
             emit "    len += n;";
             emit "    if (n == 0) break;";
             emit "  }";
             emit "  int bad = ferror(f); fclose(f);";
             emit "  if (bad) { free(buf); return (void *)0; }";
             emit "  *(uint64_t *)out_len = (uint64_t)len;";
             emit "  return buf;";
             emit "}"
         | _ -> ())
    externs;
  (* Extern runtime linking: core externs get SA_CORE_LINK
     definitions with
     interpreter semantics, libc externs resolve against libc, and
     every other extern gets a weak stub definition.  Generated C
     therefore links standalone; linking the real sa_std runtime
     overrides each weak stub with its strong symbol.  A stub call
     prints the extern name to stderr and returns an error sentinel
     (-1 signed, 0 unsigned/ptr/float, fallible status 1), never a
     silent success. *)
  let extern_ret_type (s : func_sig) =
    if s.return_fallible then "struct sa_fallible" else c_type s.return_ty
  in
  let extern_params (s : func_sig) named =
    match s.params with
    | [] -> if s.is_variadic then "" else "void"
    | ps ->
        String.concat ", "
          (List.mapi
             (fun i p ->
                c_type p.pty
                ^ (if named then Printf.sprintf " sa_p%d" i else ""))
             ps)
        ^ (if s.is_variadic then ", ..." else "")
  in
  let emit_weak_stub (s : func_sig) =
    (* parameters are named (and voided) because omitting parameter
       names in a definition is a pre-C23 extension that
       -pedantic-errors rejects *)
    emit
      (Printf.sprintf "SA_WEAK %s %s(%s) {"
         (extern_ret_type s) (sanitize s.fname) (extern_params s true));
    List.iteri
      (fun i _ -> emit (Printf.sprintf "  (void)sa_p%d;" i))
      s.params;
    emit
      (Printf.sprintf
         "  fprintf(stderr, \"sa: unimplemented extern %s (weak stub; link the sa_std runtime to override)\\n\");"
         s.fname);
    if s.return_fallible then
      emit "  return (struct sa_fallible){ 1, 0 };"
    else
      (match s.return_ty with
       | Void -> ()
       | Ptr | Blob_handle -> emit "  return (void *)0;"
       | F32 -> emit "  return 0.0f;"
       | F64 -> emit "  return 0.0;"
       | t when is_signed t ->
           emit (Printf.sprintf "  return (%s)-1;" (c_type t))
       | t -> emit (Printf.sprintf "  return (%s)0;" (c_type t)));
    emit "}"
  in
  let core_present =
    List.exists (fun s -> List.mem s.fname core_externs) externs
  in
  if core_present then begin
    emit
      {|static char **sa_fmt_bufs SA_UNUSED;
static uint64_t *sa_fmt_lens SA_UNUSED;
static uint64_t sa_fmt_n SA_UNUSED;
static SA_UNUSED uint64_t sa_fmt_new(const char *data, uint64_t len) {
  sa_fmt_bufs = realloc(sa_fmt_bufs, (sa_fmt_n + 1) * sizeof(char *));
  sa_fmt_lens = realloc(sa_fmt_lens, (sa_fmt_n + 1) * sizeof(uint64_t));
  char *copy = malloc(len ? (size_t)len : 1);
  if (len) memcpy(copy, data, (size_t)len);
  sa_fmt_bufs[sa_fmt_n] = copy;
  sa_fmt_lens[sa_fmt_n] = len;
  return ++sa_fmt_n;
}
static SA_UNUSED int sa_fmt_valid(uint64_t h) {
  return h >= 1 && h <= sa_fmt_n && sa_fmt_bufs[h - 1] != 0;
}
static SA_UNUSED void *sa_fmt_data(uint64_t h) {
  return sa_fmt_valid(h) ? (void *)sa_fmt_bufs[h - 1] : (void *)0;
}
static SA_UNUSED uint64_t sa_fmt_len(uint64_t h) {
  return sa_fmt_valid(h) ? sa_fmt_lens[h - 1] : 0;
}
static SA_UNUSED int32_t sa_fmt_free(uint64_t h) {
  if (sa_fmt_valid(h)) { free(sa_fmt_bufs[h - 1]); sa_fmt_bufs[h - 1] = 0; sa_fmt_lens[h - 1] = 0; }
  return 0;
}
static SA_UNUSED int32_t sa_fmt_into(const char *data, uint64_t len, void *out, int64_t cap, void *out_len) {
  if (out_len) *(uint64_t *)out_len = len;
  uint64_t n = cap <= 0 ? 0 : ((uint64_t)cap < len ? (uint64_t)cap : len);
  if (out && n) memcpy(out, data, (size_t)n);
  return 0;
}
static SA_UNUSED char *sa_fmt_f64_text(double v, int64_t prec, uint64_t *out_len) {
  /* Mirror interpreter Printf "%.*f" prec v: OCaml takes abs of a
     negative precision (C would treat it as omitted, i.e. 6), and
     the buffer is sized from snprintf so large precision or large
     magnitude never truncates.  Precision magnitude above INT_MAX
     saturates; the interpreter would attempt a multi-GB string. */
  uint64_t aprec = prec < 0 ? (uint64_t)(-(prec + 1)) + 1 : (uint64_t)prec;
  int p = aprec > 2147483647ULL ? 2147483647 : (int)aprec;
  int need = snprintf(0, 0, "%.*f", p, v);
  char *buf = malloc((size_t)need + 1);
  snprintf(buf, (size_t)need + 1, "%.*f", p, v);
  *out_len = (uint64_t)need;
  return buf;
}
static SA_UNUSED uint64_t sa_fmt_f64_handle(double v, int64_t prec) {
  uint64_t len; char *text = sa_fmt_f64_text(v, prec, &len);
  uint64_t h = sa_fmt_new(text, len);
  free(text);
  return h;
}
static SA_UNUSED int32_t sa_fmt_f64_into_cap(double v, int64_t prec, void *out, int64_t cap, void *out_len) {
  uint64_t len; char *text = sa_fmt_f64_text(v, prec, &len);
  int32_t rc = sa_fmt_into(text, len, out, cap, out_len);
  free(text);
  return rc;
}
static SA_UNUSED int sa_fmt_shortest(char *buf, size_t cap, double v) {
  /* Mirror the interpreter f64_shortest_text byte for byte: shortest
     round-trip digits via %.*e, fixed for -4 <= exp10 < 16 else
     scientific, ".0" on bare integers, nan sign dropped. */
  uint64_t bits; memcpy(&bits, &v, sizeof bits);
  uint64_t mag = bits & 0x7fffffffffffffffULL;
  if (mag > 0x7ff0000000000000ULL) return snprintf(buf, cap, "nan");
  if (mag == 0x7ff0000000000000ULL)
    return snprintf(buf, cap, "%sinf", (bits >> 63) ? "-" : "");
  double av; memcpy(&av, &mag, sizeof av);
  char etxt[64]; int ndig = 17;
  for (int d = 1; d <= 17; d++) {
    snprintf(etxt, sizeof etxt, "%.*e", d - 1, av);
    double back = strtod(etxt, 0);
    uint64_t bb; memcpy(&bb, &back, sizeof bb);
    if (bb == mag) { ndig = d; break; }
  }
  if (ndig == 17) snprintf(etxt, sizeof etxt, "%.16e", av);
  char digits[24]; int n = 0; const char *p = etxt;
  while (*p && *p != 'e') { if (*p != '.') digits[n++] = *p; p++; }
  int exp10 = atoi(p + 1);
  while (n > 1 && digits[n - 1] == '0') n--;
  digits[n] = 0;
  char body[64]; int m = 0;
  if (exp10 < -4 || exp10 >= 16) {
    body[m++] = digits[0];
    if (n > 1) { body[m++] = '.'; for (int i = 1; i < n; i++) body[m++] = digits[i]; }
    m += snprintf(body + m, sizeof body - (size_t)m, "e%+03d", exp10);
  } else if (exp10 >= n - 1) {
    for (int i = 0; i < n; i++) body[m++] = digits[i];
    for (int i = 0; i < exp10 - (n - 1); i++) body[m++] = '0';
    body[m] = 0;
  } else if (exp10 >= 0) {
    for (int i = 0; i <= exp10; i++) body[m++] = digits[i];
    body[m++] = '.';
    for (int i = exp10 + 1; i < n; i++) body[m++] = digits[i];
    body[m] = 0;
  } else {
    body[m++] = '0'; body[m++] = '.';
    for (int i = 0; i < -exp10 - 1; i++) body[m++] = '0';
    for (int i = 0; i < n; i++) body[m++] = digits[i];
    body[m] = 0;
  }
  int has_dot = 0;
  for (int i = 0; i < m; i++) if (body[i] == '.' || body[i] == 'e') has_dot = 1;
  return snprintf(buf, cap, "%s%s%s", (bits >> 63) ? "-" : "", body,
                  has_dot ? "" : ".0");
}
static uint64_t *sa_mod_keys SA_UNUSED;
static uint64_t *sa_mod_vals SA_UNUSED;
static uint64_t sa_mod_n SA_UNUSED;
static SA_UNUSED uint64_t sa_modstate_get(uint64_t key) {
  for (uint64_t i = 0; i < sa_mod_n; i++)
    if (sa_mod_keys[i] == key) return sa_mod_vals[i];
  return 0;
}
static SA_UNUSED int32_t sa_modstate_set(uint64_t key, uint64_t val) {
  for (uint64_t i = 0; i < sa_mod_n; i++)
    if (sa_mod_keys[i] == key) { sa_mod_vals[i] = val; return 0; }
  sa_mod_keys = realloc(sa_mod_keys, (sa_mod_n + 1) * sizeof(uint64_t));
  sa_mod_vals = realloc(sa_mod_vals, (sa_mod_n + 1) * sizeof(uint64_t));
  sa_mod_keys[sa_mod_n] = key;
  sa_mod_vals[sa_mod_n] = val;
  sa_mod_n++;
  return 0;
}|}
  end;
  let emit_core (s : func_sig) =
    let n = List.length s.params in
    let p i = Printf.sprintf "sa_p%d" i in
    let float_p i =
      match (List.nth s.params i).pty with
      | F64 | F32 -> Printf.sprintf "(double)%s" (p i)
      | _ -> Printf.sprintf "sa_f64((uint64_t)%s)" (p i)
    in
    let base = if n >= 2 then p 1 else "10" in
    let fmt_text =
      (* (prelude lines, text expr, length expr) for fmt producers *)
      match s.fname with
      | "sa_fmt_i64" | "sa_fmt_i64_into" ->
          (* Interpreter producer: base 16 hex, base 8 octal, else
             decimal.  The _into variant has no octal branch. *)
          if s.fname = "sa_fmt_i64_into" then
            ( [ "char sa_tmp[128]; int sa_tl;";
                Printf.sprintf
                  "if ((int64_t)%s == 16) sa_tl = snprintf(sa_tmp, sizeof sa_tmp, \"%%llx\", (unsigned long long)%s); else sa_tl = snprintf(sa_tmp, sizeof sa_tmp, \"%%lld\", (long long)%s);"
                  base (p 0) (p 0) ],
              "sa_tmp", "(uint64_t)sa_tl" )
          else
            ( [ "char sa_tmp[128]; int sa_tl;";
                Printf.sprintf
                  "if ((int64_t)%s == 16) sa_tl = snprintf(sa_tmp, sizeof sa_tmp, \"%%llx\", (unsigned long long)%s); else if ((int64_t)%s == 8) sa_tl = snprintf(sa_tmp, sizeof sa_tmp, \"%%llo\", (unsigned long long)%s); else sa_tl = snprintf(sa_tmp, sizeof sa_tmp, \"%%lld\", (long long)%s);"
                  base (p 0) base (p 0) (p 0) ],
              "sa_tmp", "(uint64_t)sa_tl" )
      | "sa_fmt_u64" | "sa_fmt_u64_into" ->
          ( [ "char sa_tmp[128]; int sa_tl;";
              Printf.sprintf
                "if ((int64_t)%s == 16) sa_tl = snprintf(sa_tmp, sizeof sa_tmp, \"%%llx\", (unsigned long long)%s); else sa_tl = snprintf(sa_tmp, sizeof sa_tmp, \"%%llu\", (unsigned long long)%s);"
                base (p 0) (p 0) ],
            "sa_tmp", "(uint64_t)sa_tl" )
      | "sa_fmt_f64" | "sa_fmt_f64_into" ->
          (* Handled in body via sa_fmt_f64_handle / _into_cap: the
             text length is unbounded (precision), so no fixed
             stack buffer. *)
          ([], "0", "0")
      | "sa_fmt_f64_shortest" | "sa_fmt_f64_shortest_into" ->
          ( [ "char sa_tmp[128]; int sa_tl;";
              Printf.sprintf "sa_tl = sa_fmt_shortest(sa_tmp, sizeof sa_tmp, %s);"
                (float_p 0) ],
            "sa_tmp", "(uint64_t)sa_tl" )
      | "sa_fmt_bool" | "sa_fmt_bool_into" ->
          ( [], Printf.sprintf "(%s ? \"true\" : \"false\")" (p 0),
            Printf.sprintf "(uint64_t)(%s ? 4 : 5)" (p 0) )
      | "sa_fmt_bytes" | "sa_fmt_bytes_into" ->
          (* Interpreter bytes_of_ptr: len <= 0 (as int64) is empty *)
          ([], Printf.sprintf "(const char *)%s" (p 0),
           Printf.sprintf "((int64_t)%s > 0 ? (uint64_t)%s : 0)"
             (p 1) (p 1))
      | _ -> ([], "0", "0")
    in
    let body =
      match s.fname with
      | "sa_std_println" when n >= 2 ->
          Some
            ( [ Printf.sprintf
                  "fwrite(%s, 1, (int64_t)%s > 0 ? (size_t)%s : 0, stdout); putchar('\\n'); fflush(stdout);"
                  (p 0) (p 1) (p 1) ],
              "0" )
      | "sa_modstate_get_u64" when n >= 1 ->
          Some ([], Printf.sprintf "sa_modstate_get((uint64_t)%s)" (p 0))
      | "sa_modstate_set_u64" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_modstate_set((uint64_t)%s, (uint64_t)%s)"
                (p 0) (p 1) )
      | "sa_fmt_f64" when n >= 1 ->
          let prec = if n >= 2 then p 1 else "6" in
          Some
            ( [],
              Printf.sprintf "sa_fmt_f64_handle(%s, (int64_t)%s)"
                (float_p 0) prec )
      | "sa_fmt_i64" | "sa_fmt_u64" | "sa_fmt_f64_shortest"
      | "sa_fmt_bool" when n >= 1 ->
          let (pre, text, len) = fmt_text in
          Some (pre, Printf.sprintf "sa_fmt_new(%s, %s)" text len)
      | "sa_fmt_bytes" when n >= 2 ->
          let (pre, text, len) = fmt_text in
          Some (pre, Printf.sprintf "sa_fmt_new(%s, %s)" text len)
      | "sa_fmt_buffer_data" when n >= 1 ->
          Some ([], Printf.sprintf "sa_fmt_data((uint64_t)%s)" (p 0))
      | "sa_fmt_buffer_len" when n >= 1 ->
          Some ([], Printf.sprintf "sa_fmt_len((uint64_t)%s)" (p 0))
      | "sa_fmt_buffer_free" when n >= 1 ->
          Some ([], Printf.sprintf "sa_fmt_free((uint64_t)%s)" (p 0))
      | "sa_fmt_f64_into" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf
                "sa_fmt_f64_into_cap(%s, (int64_t)%s, %s, (int64_t)%s, %s)"
                (float_p 0) (p 1) (p 2) (p 3) (p 4) )
      | "sa_fmt_i64_into" | "sa_fmt_u64_into"
        when n >= 5 ->
          let (pre, text, len) = fmt_text in
          Some
            ( pre,
              Printf.sprintf "sa_fmt_into(%s, %s, %s, (int64_t)%s, %s)"
                text len (p 2) (p 3) (p 4) )
      | "sa_fmt_bool_into" | "sa_fmt_f64_shortest_into" when n >= 4 ->
          let (pre, text, len) = fmt_text in
          Some
            ( pre,
              Printf.sprintf "sa_fmt_into(%s, %s, %s, (int64_t)%s, %s)"
                text len (p 1) (p 2) (p 3) )
      | "sa_fmt_bytes_into" when n >= 5 ->
          let (pre, text, len) = fmt_text in
          Some
            ( pre,
              Printf.sprintf "sa_fmt_into(%s, %s, %s, (int64_t)%s, %s)"
                text len (p 2) (p 3) (p 4) )
      | _ -> None
    in
    match body with
    | None -> false
    | Some (prelude, value) ->
        emit
          (Printf.sprintf "SA_CORE_LINK %s %s(%s) {" (extern_ret_type s)
             (sanitize s.fname) (extern_params s true));
        List.iter (fun line -> emit ("  " ^ line)) prelude;
        if s.return_fallible then
          emit
            (Printf.sprintf
               "  return (struct sa_fallible){ 0, (uint64_t)(uintptr_t)(%s) };"
               value)
        else
          (match s.return_ty with
           | Void -> emit (Printf.sprintf "  (void)(%s);" value)
           | F32 -> emit (Printf.sprintf "  return (float)(%s);" value)
           | F64 -> emit (Printf.sprintf "  return (double)(%s);" value)
           | Ptr | Blob_handle ->
               emit (Printf.sprintf "  return (void *)(uintptr_t)(%s);" value)
           | t ->
               emit (Printf.sprintf "  return (%s)(%s);" (c_type t) value));
        emit "}";
        true
  in
  (* Every top-level C symbol about to be emitted must be unique:
     an extern named like a static helper (sa_panic), a defined
     function (sa_<name>) or a const (sa_const_<name>), or two
     names that sanitize to the same symbol, would otherwise
     produce C that cc rejects with a redefinition error.  Fail
     loudly here instead.  Libc externs emit no symbol. *)
  let emitted_symbols =
    [ "main"; "sa_f64"; "sa_bits"; "sa_sext"; "sa_panic";
      "sa_argc_g"; "sa_argv_g" ]
    @ (if core_present then
         [ "sa_fmt_bufs"; "sa_fmt_lens"; "sa_fmt_n"; "sa_fmt_new";
           "sa_fmt_valid"; "sa_fmt_data"; "sa_fmt_len"; "sa_fmt_free";
           "sa_fmt_into"; "sa_fmt_f64_text"; "sa_fmt_f64_handle";
           "sa_fmt_f64_into_cap"; "sa_fmt_shortest"; "sa_mod_keys";
           "sa_mod_vals"; "sa_mod_n"; "sa_modstate_get";
           "sa_modstate_set" ]
       else [])
    @ List.filter_map
        (fun (s : func_sig) ->
           if List.mem s.fname libc_externs then None
           else Some (sanitize s.fname))
        externs
    @ List.map fn_name defined
    @ List.map const_name m.consts
  in
  let rec check_symbols seen = function
    | [] -> ()
    | sym :: rest ->
        if List.mem sym seen then
          emit_error
            (Printf.sprintf
               "emit_c: C symbol %s would be emitted more than once \
                (extern/defined/const/helper name collision)"
               sym)
        else check_symbols (sym :: seen) rest
  in
  check_symbols [] emitted_symbols;
  List.iter
    (fun (s : func_sig) ->
       if List.mem s.fname builtin_externs
          || List.mem s.fname libc_externs
       then ()
       else if List.mem s.fname core_externs && emit_core s then ()
       else emit_weak_stub s)
    externs;
  List.iter
    (fun s ->
       emit
         (Printf.sprintf "static %s %s(%s);" (ret_c_type s) (fn_name s)
            (params_decl s)))
    defined;
  List.iter
    (fun (c : const_decl) ->
       match c.ckind with
       | VTable ->
           let slots =
             List.map
               (fun (_slot, fname) ->
                  match find_sig m fname with
                  | Some s when has_body s ->
                      Printf.sprintf "(uint64_t)(uintptr_t)%s" (fn_name s)
                  | Some s ->
                      Printf.sprintf "(uint64_t)(uintptr_t)%s"
                        (sanitize s.fname)
                  | None ->
                      emit_error
                        (Printf.sprintf
                           "emit_c: vtable %s slot target @%s not found"
                           c.cname fname))
               c.vtable_slots
           in
           emit
             (Printf.sprintf "static uint64_t %s[] = { %s };"
                (const_name c)
                (if slots = [] then "0" else String.concat ", " slots))
       | Utf8 | Hex | Repeat | Struct_ ->
           let bytes = c.cbytes in
           if String.length bytes = 0 then
             emit
               (Printf.sprintf "static const unsigned char %s[1] = { 0 };"
                  (const_name c))
           else begin
             let parts = ref [] in
             String.iter
               (fun ch ->
                  parts := Printf.sprintf "%d" (Char.code ch) :: !parts)
               bytes;
             emit
               (Printf.sprintf "static const unsigned char %s[] = { %s };"
                  (const_name c)
                  (String.concat ", " (List.rev !parts)))
           end)
    m.consts;
  let collect_regs (s : func_sig) =
    let regs = ref [] in
    let add r = if not (List.mem r !regs) then regs := r :: !regs in
    let addv = function Reg r -> add r | _ -> () in
    List.iter (fun p -> add p.pname) s.params;
    let (lo, hi) = func_range m s in
    for i = lo to hi - 1 do
      match m.insts.(i).body with
      | Alloc { dst; size; _ } -> add dst; addv size
      | Load { dst; base; _ } -> add dst; add base
      | Store { base; value; _ } -> add base; addv value
      | Atomic_load { dst; base; _ } -> add dst; add base
      | Atomic_store { base; value; _ } -> add base; addv value
      | Cmpxchg { dst; ok; base; expected; new_value; _ } ->
          add dst; Option.iter add ok; add base; addv expected;
          addv new_value
      | Atomic_rmw { dst; base; value; _ } -> add dst; add base; addv value
      | Borrow { dst; src; _ } -> add dst; add src
      | Move_inst r | Release r | Try_bare r -> add r
      | Assign { dst; src } -> add dst; addv src
      | Op { dst; a; b; c; _ } ->
          add dst; addv a; Option.iter addv b; Option.iter addv c
      | Ptr_add { dst; base; off } -> add dst; add base; addv off
      | Br { cond; _ } -> add cond
      | Br_null { reg; _ } -> add reg
      | Call { dst; args; _ } ->
          Option.iter add dst;
          List.iter (fun a -> addv a.aval) args
      | Call_indirect { dst; fn; args; _ } ->
          Option.iter add dst; addv fn;
          List.iter (fun a -> addv a.aval) args
      | Try_op { dst; src } -> add dst; add src
      | Return (Some v) -> addv v
      | Panic v -> addv v
      | Panic_msg { code; msg; len } ->
          addv code; Option.iter addv msg; Option.iter addv len
      | Raw_cast { dst; src } | Assume_safe { dst; src }
      | Assume_borrow { dst; src; _ } -> add dst; add src
      | Transfer { container; value_reg } -> add container; add value_reg
      | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
          addv dst; addv src; addv n
      | Memset { dst; val_byte; n } -> addv dst; addv val_byte; addv n
      | Rdtsc dst -> add dst
      | Va_op { operands; _ } -> List.iter add operands
      | Fence _ | Jmp _ | Early_return | Label _ | Native _
      | Return None -> ()
    done;
    List.rev !regs
  in
  let load_expr base offset ty =
    let addr =
      Printf.sprintf "((char *)(uintptr_t)%s + (%Ld))" (reg_name base) offset
    in
    match ty with
    | Void -> emit_error "emit_c: load of void"
    | V128 -> emit_error "emit_c: v128 load not in C subset"
    | F32 -> Printf.sprintf "sa_bits((double)(*(float *)%s))" addr
    | F64 -> Printf.sprintf "sa_bits(*(double *)%s)" addr
    | Ptr | Blob_handle ->
        Printf.sprintf "((uint64_t)(uintptr_t)(*(void **)%s))" addr
    | I1 | I8 | I16 | I32 | I64 | U8 | U16 | U32 | U64 ->
        if is_signed ty then
          Printf.sprintf "((uint64_t)(int64_t)(*(%s *)%s))" (c_type ty) addr
        else Printf.sprintf "((uint64_t)(*(%s *)%s))" (c_type ty) addr
  in
  let store_stmt base offset value ty_opt =
    let ty = match ty_opt with Some t -> t | None -> I64 in
    let addr =
      Printf.sprintf "((char *)(uintptr_t)%s + (%Ld))" (reg_name base) offset
    in
    let v = value_expr value in
    match ty with
    | Void -> emit_error "emit_c: store of void"
    | V128 -> emit_error "emit_c: v128 store not in C subset"
    | F32 -> Printf.sprintf "*(float *)%s = (float)sa_f64(%s);" addr v
    | F64 -> Printf.sprintf "*(double *)%s = sa_f64(%s);" addr v
    | Ptr | Blob_handle ->
        Printf.sprintf "*(void **)%s = (void *)(uintptr_t)(%s);" addr v
    | I1 | I8 | I16 | I32 | I64 | U8 | U16 | U32 | U64 ->
        Printf.sprintf "*(%s *)%s = (%s)(%s);" (c_type ty) addr (c_type ty) v
  in
  let atomic_load_expr base offset ty ordering =
    let addr =
      Printf.sprintf "((char *)(uintptr_t)%s + (%Ld))" (reg_name base) offset
    in
    let ord = atomic_order (load_order ordering) in
    match ty with
    | Void -> emit_error "emit_c: atomic_load of void"
    | V128 -> emit_error "emit_c: v128 atomic_load not in C subset"
    | F32 ->
        Printf.sprintf "sa_bits((double)__atomic_load_n((float *)%s, %s))"
          addr ord
    | F64 ->
        Printf.sprintf "sa_bits(__atomic_load_n((double *)%s, %s))" addr ord
    | Ptr | Blob_handle ->
        Printf.sprintf
          "((uint64_t)(uintptr_t)__atomic_load_n((void **)%s, %s))" addr ord
    | I1 | I8 | I16 | I32 | I64 | U8 | U16 | U32 | U64 ->
        if is_signed ty then
          Printf.sprintf
            "((uint64_t)(int64_t)__atomic_load_n((%s *)%s, %s))"
            (c_type ty) addr ord
        else
          Printf.sprintf "((uint64_t)__atomic_load_n((%s *)%s, %s))"
            (c_type ty) addr ord
  in
  let atomic_store_stmt base offset value ty_opt ordering =
    let ty = match ty_opt with Some t -> t | None -> I64 in
    let addr =
      Printf.sprintf "((char *)(uintptr_t)%s + (%Ld))" (reg_name base) offset
    in
    let v = value_expr value in
    let ord = atomic_order (store_order ordering) in
    match ty with
    | Void -> emit_error "emit_c: atomic_store of void"
    | V128 -> emit_error "emit_c: v128 atomic_store not in C subset"
    | F32 ->
        Printf.sprintf "__atomic_store_n((float *)%s, (float)sa_f64(%s), %s);"
          addr v ord
    | F64 ->
        Printf.sprintf "__atomic_store_n((double *)%s, sa_f64(%s), %s);"
          addr v ord
    | Ptr | Blob_handle ->
        Printf.sprintf
          "__atomic_store_n((void **)%s, (void *)(uintptr_t)(%s), %s);"
          addr v ord
    | I1 | I8 | I16 | I32 | I64 | U8 | U16 | U32 | U64 ->
        Printf.sprintf "__atomic_store_n((%s *)%s, (%s)(%s), %s);"
          (c_type ty) addr (c_type ty) v ord
  in
  let op_expr dst op a b c target_ty ~lhs_tys =
    let ea = value_expr a in
    let eb = match b with Some v -> value_expr v | None -> "0" in
    let ec = match c with Some v -> value_expr v | None -> "0" in
    let sa = Printf.sprintf "((int64_t)%s)" ea in
    let sb = Printf.sprintf "((int64_t)%s)" eb in
    let fa = Printf.sprintf "sa_f64(%s)" ea in
    let fb = Printf.sprintf "sa_f64(%s)" eb in
    let bits = match target_ty with Some t -> prim_type_bits t | None -> 64 in
    let e =
      match op with
      | Op_add -> Printf.sprintf "(%s + %s)" ea eb
      | Op_sub -> Printf.sprintf "(%s - %s)" ea eb
      | Op_mul -> Printf.sprintf "(%s * %s)" ea eb
      | Op_sdiv | Op_div ->
          Printf.sprintf
            "(%s == 0 ? (sa_panic(100), 0ULL) : (uint64_t)(%s / %s))"
            sb sa sb
      | Op_udiv ->
          Printf.sprintf "(%s == 0 ? (sa_panic(100), 0ULL) : (%s / %s))"
            eb ea eb
      | Op_srem | Op_rem ->
          Printf.sprintf
            "(%s == 0 ? (sa_panic(100), 0ULL) : (uint64_t)(%s %% %s))"
            sb sa sb
      | Op_urem ->
          Printf.sprintf "(%s == 0 ? (sa_panic(100), 0ULL) : (%s %% %s))"
            eb ea eb
      | Op_neg -> Printf.sprintf "(0ULL - %s)" ea
      | Op_and -> Printf.sprintf "(%s & %s)" ea eb
      | Op_or -> Printf.sprintf "(%s | %s)" ea eb
      | Op_xor -> Printf.sprintf "(%s ^ %s)" ea eb
      | Op_shl -> Printf.sprintf "(%s << (%s & 63))" ea eb
      | Op_lshr | Op_shr -> Printf.sprintf "(%s >> (%s & 63))" ea eb
      | Op_ashr -> Printf.sprintf "((uint64_t)(%s >> (%s & 63)))" sa eb
      | Op_not -> Printf.sprintf "(~%s)" ea
      | Op_eq -> Printf.sprintf "(%s == %s ? 1ULL : 0ULL)" ea eb
      | Op_ne -> Printf.sprintf "(%s != %s ? 1ULL : 0ULL)" ea eb
      | Op_slt | Op_lt -> Printf.sprintf "(%s < %s ? 1ULL : 0ULL)" sa sb
      | Op_sle -> Printf.sprintf "(%s <= %s ? 1ULL : 0ULL)" sa sb
      | Op_sgt | Op_gt -> Printf.sprintf "(%s > %s ? 1ULL : 0ULL)" sa sb
      | Op_sge -> Printf.sprintf "(%s >= %s ? 1ULL : 0ULL)" sa sb
      | Op_ult -> Printf.sprintf "(%s < %s ? 1ULL : 0ULL)" ea eb
      | Op_ule -> Printf.sprintf "(%s <= %s ? 1ULL : 0ULL)" ea eb
      | Op_ugt -> Printf.sprintf "(%s > %s ? 1ULL : 0ULL)" ea eb
      | Op_uge -> Printf.sprintf "(%s >= %s ? 1ULL : 0ULL)" ea eb
      | Op_fadd -> Printf.sprintf "sa_bits(%s + %s)" fa fb
      | Op_fsub -> Printf.sprintf "sa_bits(%s - %s)" fa fb
      | Op_fmul -> Printf.sprintf "sa_bits(%s * %s)" fa fb
      | Op_fdiv -> Printf.sprintf "sa_bits(%s / %s)" fa fb
      | Op_fneg -> Printf.sprintf "sa_bits(-%s)" fa
      | Op_fcmp_eq -> Printf.sprintf "(%s == %s ? 1ULL : 0ULL)" fa fb
      | Op_fcmp_ne -> Printf.sprintf "(%s != %s ? 1ULL : 0ULL)" fa fb
      | Op_fcmp_lt -> Printf.sprintf "(%s < %s ? 1ULL : 0ULL)" fa fb
      | Op_fcmp_le -> Printf.sprintf "(%s <= %s ? 1ULL : 0ULL)" fa fb
      | Op_fcmp_gt -> Printf.sprintf "(%s > %s ? 1ULL : 0ULL)" fa fb
      | Op_fcmp_ge -> Printf.sprintf "(%s >= %s ? 1ULL : 0ULL)" fa fb
      | Op_trunc ->
          let signed =
            match target_ty with Some t -> is_signed t | None -> false
          in
          if signed then Printf.sprintf "sa_sext(%s, %d)" ea bits
          else if bits >= 64 then ea
          else Printf.sprintf "(%s & ((1ULL << %d) - 1ULL))" ea bits
      | Op_zext ->
          (* interpreter masks to the lhs tracked source width, not
             the target width (zext_i8/zext_param_u8/zext_track).
             At a branch merge the lhs may carry several tracked
             types; one mask is correct on every path only when
             they agree on width, otherwise fail loudly. *)
          (match dedup_types (List.map prim_type_bits lhs_tys) with
           | [ src_bits ] ->
               if src_bits >= 64 then ea
               else if src_bits <= 0 then "0ULL"
               else
                 Printf.sprintf "(%s & ((1ULL << %d) - 1ULL))" ea src_bits
           | _ ->
               emit_error
                 (Printf.sprintf
                    "emit_c: zext lhs tracked types conflict at branch merge (%s); no single mask width is correct on every path"
                    (String.concat "/"
                       (List.map prim_type_name lhs_tys))))
      | Op_sext -> Printf.sprintf "sa_sext(%s, %d)" ea bits
      | Op_fptosi -> Printf.sprintf "((uint64_t)(int64_t)%s)" fa
      | Op_sitofp -> Printf.sprintf "sa_bits((double)%s)" sa
      | Op_uitofp -> Printf.sprintf "sa_bits((double)%s)" ea
      | Op_fptrunc ->
          if target_ty = Some F32 then
            Printf.sprintf "sa_bits((double)(float)%s)" fa
          else ea
      | Op_fpext -> ea
      | Op_bitcast ->
          (match target_ty with
           | Some F32 ->
               Printf.sprintf
                 "sa_bits((double)(*(float *)&(uint32_t){(uint32_t)%s}))" ea
           | Some t when is_signed t ->
               Printf.sprintf "sa_sext(%s, %d)" ea (prim_type_bits t)
           | Some t when prim_type_bits t < 64 ->
               Printf.sprintf "(%s & ((1ULL << %d) - 1ULL))" ea
                 (prim_type_bits t)
           | _ -> ea)
      | Op_ctsel -> Printf.sprintf "(%s != 0 ? %s : %s)" ea ec eb
      | Op_ctsel_mask ->
          Printf.sprintf
            "((%s & (%s != 0 ? ~0ULL : 0ULL)) | (%s & ~(%s != 0 ? ~0ULL : 0ULL)))"
            ec ea eb ea
      | Op_add_v128 | Op_sub_v128 | Op_mul_v128 | Op_shuffle_v128
      | Op_extract_lane | Op_insert_lane ->
          emit_error
            (Printf.sprintf "emit_c: v128 op '%s' not in C subset"
               (op_kind_name op))
    in
    Printf.sprintf "%s = %s;" (reg_name dst) e
  in
  let emit_function (s : func_sig) =
    let (lo, hi) = func_range m s in
    (* per-register tracked types, mirroring the interpreter's
       frame_ty rules (zext source width and printf variadic
       conversion depend on it).  Flow-sensitive may-analysis over
       the CFG: env_in.(i - lo) maps a register to the set of
       types it may carry on some path reaching i (join = union,
       definition = strong update).  The interpreter follows the
       executed path, so a consumer whose set disagrees on the
       relevant projection (zext mask bits, printf conversion
       class) has no single correct emission and fails loudly
       instead of picking the textually last definition. *)
    let n_inst = hi - lo in
    let env_in : (string, prim_type list) Hashtbl.t array =
      Array.init n_inst (fun _ -> Hashtbl.create 16)
    in
    let payload_in : (string, prim_type list) Hashtbl.t array =
      Array.init n_inst (fun _ -> Hashtbl.create 4)
    in
    let label_idx : (string, int) Hashtbl.t = Hashtbl.create 16 in
    for i = lo to hi - 1 do
      match m.insts.(i).body with
      | Label l -> Hashtbl.replace label_idx l i
      | _ -> ()
    done;
    let successors i =
      let fall = if i + 1 < hi then [ i + 1 ] else [] in
      let at l =
        match Hashtbl.find_opt label_idx l with
        | Some j -> [ j ]
        | None -> []
      in
      match m.insts.(i).body with
      | Jmp l -> at l
      | Br { then_label; else_label; _ } -> at then_label @ at else_label
      | Br_null { null_label; notnull_label; _ } ->
          at null_label @ at notnull_label
      | Return _ | Early_return | Panic _ | Panic_msg _ -> []
      | _ -> fall
    in
    let value_tys env = function
      | Reg r ->
          (match Hashtbl.find_opt env r with
           | Some tys -> tys
           | None -> [ I64 ])
      | Const_ref _ | Text_lit _ -> [ Ptr ]
      | Float_lit _ -> [ F64 ]
      | Imm _ | Imm_u _ -> [ I64 ]
    in
    (* strong updates one instruction makes to (tracked types,
       fallible payloads), set-wise over the input environment *)
    let updates_of i =
      let env = env_in.(i - lo) in
      let payload = payload_in.(i - lo) in
      match m.insts.(i).body with
      | Alloc { dst; _ } -> ([ (dst, [ Ptr ]) ], [])
      | Load { dst; ty; _ } -> ([ (dst, [ ty ]) ], [])
      | Atomic_load { dst; ty; _ } -> ([ (dst, [ ty ]) ], [])
      | Cmpxchg { dst; ok; ty; _ } ->
          ( (dst, [ (match ty with Some t -> t | None -> U64) ])
            :: (match ok with Some o -> [ (o, [ I1 ]) ] | None -> []),
            [] )
      | Atomic_rmw { dst; ty; _ } ->
          ([ (dst, [ (match ty with Some t -> t | None -> U64) ]) ], [])
      | Borrow { dst; src; _ } ->
          ( [ ( dst,
                if find_const m src <> None then [ Ptr ]
                else value_tys env (Reg src) ) ],
            [] )
      | Assign { dst; src } -> ([ (dst, value_tys env src) ], [])
      | Op { dst; op; a; target_ty; _ } ->
          let dst_ty_of lhs_ty =
            if op_is_float op && not (op_is_compare op) then
              (match op with
               | Op_fptrunc -> F32
               | Op_fpext -> F64
               | Op_sitofp | Op_uitofp ->
                   (match target_ty with Some t -> t | None -> F64)
               | Op_fptosi -> I64
               | Op_bitcast ->
                   (match target_ty with Some t -> t | None -> lhs_ty)
               | _ -> F64)
            else if op_is_compare op then I1
            else if op_is_conversion op then
              (match target_ty with Some t -> t | None -> lhs_ty)
            else
              (match lhs_ty with
               | U8 | U16 | U32 | U64 -> U64
               | _ -> I64)
          in
          ([ (dst, dedup_types (List.map dst_ty_of (value_tys env a))) ], [])
      | Ptr_add { dst; _ } -> ([ (dst, [ Ptr ]) ], [])
      | Call { dst = Some d; func; _ } ->
          (match find_sig m func with
           | Some cs ->
               ( [ (d, [ cs.return_ty ]) ],
                 if cs.return_fallible then [ (d, [ cs.return_ty ]) ]
                 else [] )
           | None -> ([ (d, [ I64 ]) ], []))
      | Call_indirect { dst = Some d; _ } -> ([ (d, [ I64 ]) ], [])
      | Try_op { dst; src } ->
          ( [ ( dst,
                match Hashtbl.find_opt payload src with
                | Some tys -> tys
                | None -> [ I64 ] ) ],
            [] )
      | Raw_cast { dst; _ } | Assume_safe { dst; _ }
      | Assume_borrow { dst; _ } -> ([ (dst, [ Ptr ]) ], [])
      | Rdtsc dst -> ([ (dst, [ U64 ]) ], [])
      | _ -> ([], [])
    in
    if n_inst > 0 then begin
      List.iter
        (fun p -> Hashtbl.replace env_in.(0) p.pname [ p.pty ])
        s.params;
      let work = Queue.create () in
      let in_work = Array.make n_inst false in
      let push i =
        if not in_work.(i - lo) then begin
          in_work.(i - lo) <- true;
          Queue.add i work
        end
      in
      (* join (env_in.(i) with strong updates) into env_in.(j);
         returns true when j grew *)
      let join_into i j =
        let (ty_upd, pay_upd) = updates_of i in
        let grew = ref false in
        let join_table src upd dst =
          let merge reg tys =
            match Hashtbl.find_opt dst reg with
            | None ->
                Hashtbl.replace dst reg tys;
                grew := true
            | Some old ->
                let merged =
                  List.fold_left
                    (fun acc t -> if List.mem t acc then acc else t :: acc)
                    old tys
                in
                if List.length merged <> List.length old then begin
                  Hashtbl.replace dst reg merged;
                  grew := true
                end
          in
          Hashtbl.iter
            (fun reg tys ->
               if not (List.mem_assoc reg upd) then merge reg tys)
            src;
          List.iter (fun (reg, tys) -> merge reg tys) upd
        in
        join_table env_in.(i - lo) ty_upd env_in.(j - lo);
        join_table payload_in.(i - lo) pay_upd payload_in.(j - lo);
        !grew
      in
      let visited = Array.make n_inst false in
      push lo;
      while not (Queue.is_empty work) do
        let i = Queue.take work in
        in_work.(i - lo) <- false;
        visited.(i - lo) <- true;
        List.iter
          (fun j ->
             let grew = join_into i j in
             if grew || not visited.(j - lo) then push j)
          (successors i)
      done
    end;
    let value_tys_at i v = value_tys env_in.(i - lo) v in

    emit
      (Printf.sprintf "static %s %s(%s) {" (ret_c_type s) (fn_name s)
         (params_decl s));
    let params = List.map (fun p -> p.pname) s.params in
    List.iter
      (fun r ->
         if not (List.mem r params) then
           emit
             (Printf.sprintf
                "  uint64_t SA_UNUSED %s = 0; uint64_t SA_UNUSED %s = 0;"
                (reg_name r) (status_name r))
         else
           emit (Printf.sprintf "  uint64_t SA_UNUSED %s = 0;" (status_name r)))
      (collect_regs s);
    (* Labels no jump targets (entry labels) are omitted so the
       generated C is clean under -Wunused-label. *)
    let targeted_labels : (string, unit) Hashtbl.t = Hashtbl.create 16 in
    for i = lo to hi - 1 do
      match m.insts.(i).body with
      | Jmp l -> Hashtbl.replace targeted_labels l ()
      | Br { then_label; else_label; _ } ->
          Hashtbl.replace targeted_labels then_label ();
          Hashtbl.replace targeted_labels else_label ()
      | Br_null { null_label; notnull_label; _ } ->
          Hashtbl.replace targeted_labels null_label ();
          Hashtbl.replace targeted_labels notnull_label ()
      | _ -> ()
    done;
    (* Release sites that may free: the released register is defined
       exactly once in the function, by a heap [alloc], and neither
       it nor any interior/borrow/assign alias of it escapes (stored
       to memory, call argument, return, transfer, non-compare op
       operand) or is dereferenced at or after the first release.
       The input is referee-verified, which already traps
       use-after-release, double release and release-while-borrowed;
       the checks here cover what the referee does not model:
       interior-alias dereference after the root release and
       pointers loaded back from memory or stashed by a callee.
       Anything else (param, call result, assign-move, stack alloc,
       multi-definition root) keeps leaking, never guessed. *)
    let free_sites : (int, unit) Hashtbl.t = Hashtbl.create 16 in
    begin
      let def_count : (string, int) Hashtbl.t = Hashtbl.create 32 in
      let heap_root : (string, unit) Hashtbl.t = Hashtbl.create 16 in
      let incr_def r =
        Hashtbl.replace def_count r
          ((match Hashtbl.find_opt def_count r with
            | Some n -> n
            | None -> 0)
           + 1)
      in
      List.iter (fun p -> incr_def p.pname) s.params;
      for i = lo to hi - 1 do
        match m.insts.(i).body with
        | Alloc { dst; stack; _ } ->
            incr_def dst;
            if not stack then Hashtbl.replace heap_root dst ()
        | Load { dst; _ } | Atomic_load { dst; _ }
        | Atomic_rmw { dst; _ } | Borrow { dst; _ }
        | Assign { dst; _ } | Op { dst; _ } | Ptr_add { dst; _ }
        | Try_op { dst; _ } | Raw_cast { dst; _ }
        | Assume_safe { dst; _ } | Assume_borrow { dst; _ }
        | Rdtsc dst -> incr_def dst
        | Cmpxchg { dst; ok; _ } ->
            incr_def dst;
            Option.iter incr_def ok
        | Call { dst; _ } | Call_indirect { dst; _ } ->
            Option.iter incr_def dst
        | _ -> ()
      done;
      Hashtbl.iter
        (fun r () ->
           if Hashtbl.find_opt def_count r = Some 1 then begin
             let release_sites = ref [] in
             for i = lo to hi - 1 do
               match m.insts.(i).body with
               | Release r' when r' = r ->
                   release_sites := i :: !release_sites
               | _ -> ()
             done;
             match !release_sites with
             | [] -> ()
             | sites ->
                 let first_release = List.fold_left min max_int sites in
                 let alias : (string, unit) Hashtbl.t =
                   Hashtbl.create 16
                 in
                 Hashtbl.replace alias r ();
                 let changed = ref true in
                 while !changed do
                   changed := false;
                   for i = lo to hi - 1 do
                     let add_alias dst src =
                       if Hashtbl.mem alias src
                          && not (Hashtbl.mem alias dst)
                       then begin
                         Hashtbl.replace alias dst ();
                         changed := true
                       end
                     in
                     match m.insts.(i).body with
                     | Ptr_add { dst; base; _ } -> add_alias dst base
                     | Borrow { dst; src; _ } -> add_alias dst src
                     | Assign { dst; src = Reg src } -> add_alias dst src
                     | Raw_cast { dst; src } | Assume_safe { dst; src }
                     | Assume_borrow { dst; src; _ }
                     | Try_op { dst; src } -> add_alias dst src
                     | _ -> ()
                   done
                 done;
                 let blocked = ref false in
                 let is_alias_reg = function
                   | Reg m -> Hashtbl.mem alias m
                   | _ -> false
                 in
                 let opt_alias_reg = function
                   | Some v -> is_alias_reg v
                   | None -> false
                 in
                 for i = lo to hi - 1 do
                   let late = i >= first_release in
                   match m.insts.(i).body with
                   | Load { base; _ } | Atomic_load { base; _ } ->
                       if late && Hashtbl.mem alias base then
                         blocked := true
                   | Store { base; value; _ } ->
                       if is_alias_reg value then blocked := true;
                       if late && Hashtbl.mem alias base then
                         blocked := true
                   | Atomic_store { base; value; _ } ->
                       if is_alias_reg value then blocked := true;
                       if late && Hashtbl.mem alias base then
                         blocked := true
                   | Cmpxchg { base; expected; new_value; _ } ->
                       if is_alias_reg expected || is_alias_reg new_value
                       then blocked := true;
                       if late && Hashtbl.mem alias base then
                         blocked := true
                   | Atomic_rmw { base; value; _ } ->
                       if is_alias_reg value then blocked := true;
                       if late && Hashtbl.mem alias base then
                         blocked := true
                   | Call { args; _ } ->
                       if List.exists (fun a -> is_alias_reg a.aval) args
                       then blocked := true
                   | Call_indirect { fn; args; _ } ->
                       if is_alias_reg fn
                          || List.exists (fun a -> is_alias_reg a.aval) args
                       then blocked := true
                   | Return (Some v) ->
                       if is_alias_reg v then blocked := true
                   | Transfer { container; value_reg } ->
                       if Hashtbl.mem alias container
                          || Hashtbl.mem alias value_reg
                       then blocked := true
                   | Op { op; a; b; c; _ } ->
                       if (not (op_is_compare op))
                          && (is_alias_reg a || opt_alias_reg b
                              || opt_alias_reg c)
                       then blocked := true
                   | Ptr_add { base; off; _ } ->
                       if is_alias_reg off
                          && not (Hashtbl.mem alias base)
                       then blocked := true
                   | Memcpy { dst; src; _ } | Memmove { dst; src; _ } ->
                       if late && (is_alias_reg dst || is_alias_reg src)
                       then blocked := true
                   | Memset { dst; _ } ->
                       if late && is_alias_reg dst then blocked := true
                   | Panic_msg { msg; _ } ->
                       if late && opt_alias_reg msg then blocked := true
                   | Va_op { operands; _ } ->
                       if List.exists (Hashtbl.mem alias) operands then
                         blocked := true
                   | _ -> ()
                 done;
                 if not !blocked then
                   List.iter
                     (fun i -> Hashtbl.replace free_sites i ())
                     sites
           end)
        heap_root
    end;
    let ret_stmt v_opt =
      if s.return_fallible then
        match v_opt with
        | None -> "return (struct sa_fallible){ 0, 0 };"
        | Some (Reg r) ->
            Printf.sprintf "return (struct sa_fallible){ %s, %s };"
              (status_name r) (reg_name r)
        | Some v ->
            Printf.sprintf "return (struct sa_fallible){ 0, %s };"
              (value_expr v)
      else
        match v_opt with
        | None -> "return 0;"
        | Some v -> Printf.sprintf "return %s;" (value_expr v)
    in
    for i = lo to hi - 1 do
      let inst = m.insts.(i) in
      let line =
        match inst.body with
        | Alloc { dst; size; stack } ->
            if stack then
              Printf.sprintf
                "%s = (uint64_t)(uintptr_t)SA_ALLOCA((size_t)(%s ? %s : 1));"
                (reg_name dst) (value_expr size) (value_expr size)
            else
              Printf.sprintf
                "%s = (uint64_t)(uintptr_t)calloc(1, (size_t)(%s ? %s : 1));"
                (reg_name dst) (value_expr size) (value_expr size)
        | Load { dst; base; offset; ty; _ } ->
            Printf.sprintf "%s = %s;" (reg_name dst)
              (load_expr base offset ty)
        | Store { base; offset; value; ty } ->
            store_stmt base offset value ty
        | Atomic_load { dst; base; offset; ty; ordering } ->
            Printf.sprintf "%s = %s;" (reg_name dst)
              (atomic_load_expr base offset ty ordering)
        | Atomic_store { base; offset; value; ty; ordering } ->
            atomic_store_stmt base offset value ty ordering
        | Cmpxchg { dst; ok; base; offset; expected; new_value; ty;
                    succ_ordering; fail_ordering } ->
            let t = match ty with Some t -> t | None -> I64 in
            let addr =
              Printf.sprintf "((char *)(uintptr_t)%s + (%Ld))"
                (reg_name base) offset
            in
            (* flattener defaults: none -> (seq_cst, acquire), one
               ordering X -> (X, acquire), two as written *)
            let (succ, fail) : atomic_ordering * atomic_ordering =
              match (succ_ordering, fail_ordering) with
              | Some so, Some fo -> (so, fo)
              | Some so, None -> (so, Acquire)
              | None, Some fo -> (Seq_cst, fo)
              | None, None -> (Seq_cst, Acquire)
            in
            Printf.sprintf
              "{ %s sa_exp = (%s)(%s); int sa_ok = __atomic_compare_exchange_n((%s *)%s, &sa_exp, (%s)(%s), 0, %s, %s); %s = (uint64_t)sa_exp; %s }"
              (c_type t) (c_type t) (value_expr expected) (c_type t) addr
              (c_type t) (value_expr new_value) (atomic_order succ)
              (atomic_order fail) (reg_name dst)
              (match ok with
               | Some o ->
                   Printf.sprintf "%s = sa_ok ? 1ULL : 0ULL;" (reg_name o)
               | None -> "")
        | Atomic_rmw { dst; base; offset; value; rmw_op; ty; ordering } ->
            let t = match ty with Some t -> t | None -> I64 in
            let addr =
              Printf.sprintf "((char *)(uintptr_t)%s + (%Ld))"
                (reg_name base) offset
            in
            (match rmw_op with
             | Rmw_add | Rmw_sub | Rmw_and | Rmw_or | Rmw_xor | Rmw_xchg ->
                 let builtin =
                   match rmw_op with
                   | Rmw_add -> "__atomic_fetch_add"
                   | Rmw_sub -> "__atomic_fetch_sub"
                   | Rmw_and -> "__atomic_fetch_and"
                   | Rmw_or -> "__atomic_fetch_or"
                   | Rmw_xor -> "__atomic_fetch_xor"
                   | Rmw_xchg -> "__atomic_exchange_n"
                   | Rmw_min | Rmw_max | Rmw_umin | Rmw_umax -> assert false
                 in
                 Printf.sprintf
                   "%s = (uint64_t)%s((%s *)%s, (%s)(%s), %s);"
                   (reg_name dst) builtin (c_type t) addr (c_type t)
                   (value_expr value) (atomic_order ordering)
             | Rmw_min | Rmw_max | Rmw_umin | Rmw_umax ->
                 (* interpreter semantics: the current value is loaded
                    at [ty] and extended (sign for signed ty, zero for
                    unsigned), the operand compares at full 64 bits
                    (not truncated to ty first), the winner stores
                    truncated to ty, dst is the old extended value.
                    CAS loop; the compare is signed for min/max,
                    unsigned for umin/umax. *)
                 let cmp =
                   match rmw_op with
                   | Rmw_min -> "(int64_t)sa_ext < (int64_t)sa_op"
                   | Rmw_max -> "(int64_t)sa_ext > (int64_t)sa_op"
                   | Rmw_umin -> "sa_ext < sa_op"
                   | Rmw_umax -> "sa_ext > sa_op"
                   | _ -> assert false
                 in
                 Printf.sprintf
                   "{ %s sa_cur = __atomic_load_n((%s *)%s, __ATOMIC_RELAXED); uint64_t sa_op = (uint64_t)(%s); uint64_t sa_old = (uint64_t)(int64_t)sa_cur; for (;;) { uint64_t sa_ext = (uint64_t)(int64_t)sa_cur; uint64_t sa_win = (%s) ? sa_ext : sa_op; %s sa_des = (%s)sa_win; if (__atomic_compare_exchange_n((%s *)%s, &sa_cur, sa_des, 0, %s, %s)) break; } %s = sa_old; }"
                   (c_type t) (c_type t) addr (value_expr value) cmp
                   (c_type t) (c_type t) (c_type t) addr
                   (atomic_order ordering)
                   (atomic_order (cas_fail_order ordering))
                   (reg_name dst))
        | Fence ordering ->
            Printf.sprintf "__atomic_thread_fence(%s);"
              (atomic_order
                 (match ordering with Some o -> o | None -> (Seq_cst : atomic_ordering)))
        | Borrow { dst; src; _ } ->
            (* &CONST borrows the const array itself; src names a
               @const, not a local register slot *)
            (match find_const m src with
             | Some c ->
                 Printf.sprintf "%s = ((uint64_t)(uintptr_t)%s);"
                   (reg_name dst) (const_name c)
             | None ->
                 Printf.sprintf "%s = %s;" (reg_name dst) (reg_name src))
        | Release r ->
            if Hashtbl.mem free_sites i then
              Printf.sprintf "free((void *)(uintptr_t)%s);" (reg_name r)
            else ";"
        | Move_inst _ | Transfer _ -> ";"
        | Assign { dst; src } ->
            Printf.sprintf "%s = %s;" (reg_name dst) (value_expr src)
        | Op { dst; op; a; b; c; target_ty } ->
            op_expr dst op a b c target_ty ~lhs_tys:(value_tys_at i a)
        | Ptr_add { dst; base; off } ->
            Printf.sprintf "%s = %s + %s;" (reg_name dst) (reg_name base)
              (value_expr off)
        | Jmp label -> Printf.sprintf "goto %s;" (sanitize label)
        | Br { cond; then_label; else_label } ->
            Printf.sprintf "if (%s) goto %s; else goto %s;" (reg_name cond)
              (sanitize then_label) (sanitize else_label)
        | Br_null { reg; null_label; notnull_label } ->
            Printf.sprintf "if (%s == 0) goto %s; else goto %s;"
              (reg_name reg) (sanitize null_label) (sanitize notnull_label)
        | Call { dst; func; args } ->
            let callee = find_sig m func in
            let arg_strs = List.map arg_expr args in
            (match callee with
             | Some cs when has_body cs ->
                 let call =
                   Printf.sprintf "%s(%s)" (fn_name cs)
                     (String.concat ", " arg_strs)
                 in
                 (match dst with
                  | None -> Printf.sprintf "(void)%s;" call
                  | Some d ->
                      if cs.return_fallible then
                        Printf.sprintf
                          "{ struct sa_fallible sa_r = %s; %s = sa_r.status; %s = sa_r.value; }"
                          call (status_name d) (reg_name d)
                      else Printf.sprintf "%s = %s;" (reg_name d) call)
             | Some cs ->
                 let cast_args =
                   List.map2
                     (fun (p : param) e ->
                        match p.pty with
                        | Ptr | Blob_handle ->
                            Printf.sprintf "(void *)(uintptr_t)(%s)" e
                        | F32 -> Printf.sprintf "(float)sa_f64(%s)" e
                        | F64 -> Printf.sprintf "sa_f64(%s)" e
                        | t -> Printf.sprintf "(%s)(%s)" (c_type t) e)
                     cs.params
                     (List.init (List.length cs.params) (fun i ->
                          match List.nth_opt arg_strs i with
                          | Some e -> e
                          | None -> "0"))
                 in
                 (* variadic extras in C variadic form: a float slot
                    passed as uint64 lands in a GP register while %f
                    reads XMM (prints 0, shifts later GP args), so
                    tracked F32/F64 convert via sa_f64 (f32 slots
                    hold f64 bits) and ptrs cast to void*; integers
                    keep the uint64 slot (%d reads low 32 bits, %ld
                    the full slot, narrow slots are already
                    sign/zero extended).  Tracked types are the
                    flow-sensitive may-sets shared with zext; a
                    float/integer merge conflict fails loudly, an
                    integer/ptr mix keeps the slot (identical GP
                    register bits). *)
                 let extra =
                   if List.length arg_strs > List.length cs.params then
                     List.filteri
                       (fun i _ -> i >= List.length cs.params)
                       (List.map2
                          (fun (a : call_arg) e ->
                             let tys = value_tys_at i a.aval in
                             let is_float t = t = F32 || t = F64 in
                             if List.for_all is_float tys then
                               Printf.sprintf "sa_f64(%s)" e
                             else if List.exists is_float tys then
                               (* float on one path, integer/ptr on
                                  another: no single variadic form
                                  is correct on every path *)
                               emit_error
                                 (Printf.sprintf
                                    "emit_c: variadic extra tracked types conflict at branch merge (%s); no single argument form is correct on every path"
                                    (String.concat "/"
                                       (List.map prim_type_name tys)))
                             else if
                               List.for_all
                                 (fun t -> t = Ptr || t = Blob_handle)
                                 tys
                             then
                               Printf.sprintf "(void *)(uintptr_t)(%s)" e
                             else e)
                          args arg_strs)
                   else []
                 in
                 let call =
                   Printf.sprintf "%s(%s)" (sanitize cs.fname)
                     (String.concat ", " (cast_args @ extra))
                 in
                 (match dst with
                  | None -> Printf.sprintf "(void)%s;" call
                  | Some d ->
                      if cs.return_fallible then
                        Printf.sprintf
                          "{ struct sa_fallible sa_r = %s; %s = sa_r.status; %s = sa_r.value; }"
                          call (status_name d) (reg_name d)
                      else
                        (match cs.return_ty with
                         | Void -> Printf.sprintf "(void)%s;" call
                         | F32 ->
                             Printf.sprintf "%s = sa_bits((double)%s);"
                               (reg_name d) call
                         | F64 ->
                             Printf.sprintf "%s = sa_bits(%s);" (reg_name d)
                               call
                         | Ptr | Blob_handle ->
                             Printf.sprintf "%s = (uint64_t)(uintptr_t)%s;"
                               (reg_name d) call
                         | t when is_signed t ->
                             Printf.sprintf "%s = (uint64_t)(int64_t)%s;"
                               (reg_name d) call
                         | _ ->
                             Printf.sprintf "%s = (uint64_t)%s;" (reg_name d)
                               call))
             | None ->
                 emit_error
                   (Printf.sprintf "emit_c: call to unknown @%s" func))
        | Call_indirect { dst; fn; args; _ } ->
            let n = List.length args in
            let sig_str =
              if n = 0 then "void"
              else String.concat ", " (List.init n (fun _ -> "uint64_t"))
            in
            let call =
              Printf.sprintf "((uint64_t (*)(%s))(uintptr_t)%s)(%s)" sig_str
                (value_expr fn)
                (String.concat ", " (List.map arg_expr args))
            in
            (match dst with
             | None -> Printf.sprintf "(void)%s;" call
             | Some d -> Printf.sprintf "%s = %s;" (reg_name d) call)
        | Try_op { dst; src } ->
            if s.return_fallible then
              Printf.sprintf
                "if (%s != 0) return (struct sa_fallible){ %s, %s }; %s = %s;"
                (status_name src) (status_name src) (reg_name src)
                (reg_name dst) (reg_name src)
            else
              Printf.sprintf "if (%s != 0) sa_panic(%s); %s = %s;"
                (status_name src) (status_name src) (reg_name dst)
                (reg_name src)
        | Try_bare src ->
            if s.return_fallible then
              Printf.sprintf
                "if (%s != 0) return (struct sa_fallible){ %s, %s };"
                (status_name src) (status_name src) (reg_name src)
            else
              Printf.sprintf "if (%s != 0) sa_panic(%s);"
                (status_name src) (status_name src)
        | Early_return ->
            if s.return_fallible then
              "return (struct sa_fallible){ 1, 0 };"
            else "return 0;"
        | Panic code -> Printf.sprintf "sa_panic(%s);" (value_expr code)
        | Panic_msg { code; msg; len } ->
            (match (msg, len) with
             | Some mv, Some lv ->
                 Printf.sprintf
                   "fwrite((void *)(uintptr_t)%s, 1, (size_t)%s, stderr); sa_panic(%s);"
                   (value_expr mv) (value_expr lv) (value_expr code)
             | _ -> Printf.sprintf "sa_panic(%s);" (value_expr code))
        | Return v -> ret_stmt v
        | Raw_cast { dst; src } | Assume_safe { dst; src }
        | Assume_borrow { dst; src; _ } ->
            Printf.sprintf "%s = %s;" (reg_name dst) (reg_name src)
        | Memcpy { dst; src; n } ->
            Printf.sprintf
              "memcpy((void *)(uintptr_t)%s, (void *)(uintptr_t)%s, (size_t)%s);"
              (value_expr dst) (value_expr src) (value_expr n)
        | Memmove { dst; src; n } ->
            Printf.sprintf
              "memmove((void *)(uintptr_t)%s, (void *)(uintptr_t)%s, (size_t)%s);"
              (value_expr dst) (value_expr src) (value_expr n)
        | Memset { dst; val_byte; n } ->
            Printf.sprintf
              "memset((void *)(uintptr_t)%s, (int)%s, (size_t)%s);"
              (value_expr dst) (value_expr val_byte) (value_expr n)
        | Rdtsc dst ->
            Printf.sprintf "%s = (uint64_t)__builtin_ia32_rdtsc();"
              (reg_name dst)
        | Va_op { what; _ } ->
            emit_error
              (Printf.sprintf "emit_c: va op '%s' not in C subset" what)
        | Label label ->
            if Hashtbl.mem targeted_labels label then
              Printf.sprintf "%s: ;" (sanitize label)
            else ";"
        | Native text ->
            if String.trim text = "" then ";"
            else
              emit_error "emit_c: native asm not in C subset (fails loudly)"
      in
      emit ("  " ^ line)
    done;
    emit ("  " ^ ret_stmt None);
    emit "}"
  in
  List.iter emit_function defined;
  (match List.find_opt (fun s -> s.fname = "main") defined with
   | Some s ->
       emit "int main(int argc, char **argv) {";
       emit "  sa_argc_g = argc; sa_argv_g = argv;";
       if s.return_fallible then begin
         emit
           (Printf.sprintf "  struct sa_fallible sa_r = %s();" (fn_name s));
         emit "  return (int)(sa_r.status != 0 ? sa_r.status : sa_r.value);"
       end
       else emit (Printf.sprintf "  return (int)%s();" (fn_name s));
       emit "}"
   | None -> ());
  Buffer.contents buf
