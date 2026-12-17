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
     (sa_std_println, sa_modstate_*, sa_fmt_* buffer family, the
     A-class pure-small surface: net addr parse/format, base64url,
     b64/hex decode, mfind, ws frame parse/unmask, url parse, time
     getters/set_field/iso/format_utc; the B-class DER family:
     ecdsa/ed25519 spki, ed25519 pkcs8 seed, rsa jwk<->spki,
     x509 spki/subject/cn/public_key; sa_math_* forward to libm
     except hypot/log2, which mirror the interpreter algorithm --
     link generated C using sa_math_* with -lm).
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
    "sa_fmt_bool_into"; "sa_fmt_bytes_into";
    (* A-class pure-small expansion (muse 60270): the stub-inventory
       candidates plus same-family neighbours, mirrored from
       lib/interp.ml; sa_math_hypot/log2 mirror the interpreter
       algorithm (sqrt(x*x+y*y), log(x)/log(2)), not libm hypot/log2 *)
    "sa_net_ipv4_parse_ascii"; "sa_net_ipv6_parse_ascii";
    "sa_net_socket_addr_v4_parse_ascii";
    "sa_net_socket_addr_v6_parse_ascii"; "sa_net_ipv4_format_ascii";
    "sa_net_ipv6_format_ascii"; "sa_net_socket_addr_v4_format_ascii";
    "sa_net_socket_addr_v6_format_ascii"; "sa_base64url_encode";
    "sa_base64url_decode"; "sa_b64dec"; "sa_b64dec_simd"; "sa_hexdec";
    "sa_hexdec_simd"; "sa_mfind_u8"; "sa_mfind_u32";
    "sa_std_ws_frame_parse"; "sa_std_ws_unmask"; "sa_std_url_parse";
    "sa_time_get_full_year"; "sa_time_get_month"; "sa_time_get_date";
    "sa_time_get_hours"; "sa_time_get_minutes"; "sa_time_get_seconds";
    "sa_time_get_milliseconds"; "sa_time_get_day"; "sa_time_set_field";
    "sa_time_iso_from_unix_ms"; "sa_time_parse_iso";
    "sa_time_format_utc"; "sa_math_hypot"; "sa_math_log2";
    (* B-class DER family expansion (muse 60335, order 1):
       pure DER parse/convert mirrored from lib/interp.ml *)
    "sa_ecdsa_p256_public_key_from_spki";
    "sa_ed25519_public_key_from_spki"; "sa_ed25519_seed_from_pkcs8";
    "sa_rsa_jwk_to_spki"; "sa_rsa_spki_to_jwk"; "sa_x509_spki";
    "sa_x509_subject"; "sa_x509_subject_cn"; "sa_x509_public_key";
    (* B-class AES-GCM expansion (muse 60335, order 2):
       AES-128/256-GCM mirrored from lib/interp.ml *)
    "sa_aes_gcm_encrypt"; "sa_aes_gcm_decrypt";
    (* B-class Ed25519 expansion (muse 60335, order 3):
       public_key/sign/verify mirrored from lib/interp.ml over
       a generic-modulus field core plus SHA-512 *)
    "sa_ed25519_public_key"; "sa_ed25519_sign";
    "sa_ed25519_verify";
    (* B-class ECDSA P-256 expansion (muse 60335, order 4):
       sign/verify/verify_prehashed mirrored from lib/interp.ml
       over the generic-modulus field core plus SHA-256/HMAC
       for the RFC 6979 deterministic nonce *)
    "sa_ecdsa_p256_sign"; "sa_ecdsa_p256_verify";
    "sa_ecdsa_p256_verify_prehashed";
    (* B-class RSA PKCS1 expansion (muse 60335, order 5):
       verify/sign mirrored from lib/interp.ml over the DER
       helper block plus a schoolbook bignum modexp (raw, no
       CRT, no blinding) *)
    "sa_rsa_pkcs1_verify"; "sa_rsa_pkcs1_sign";
    (* B-class bcrypt expansion (muse 60335, order 6):
       hash/verify mirrored from lib/bcrypt.ml via
       lib/interp.ml (EksBlowfish, $2x$ sign-extension
       emulation, urandom salt) *)
    "sa_bcrypt_hash"; "sa_bcrypt_verify" ]

(* B-class DER names whose core definition needs the sa_cx_der_*
   helper block *)
let der_externs =
  [ "sa_ecdsa_p256_public_key_from_spki";
    "sa_ed25519_public_key_from_spki"; "sa_ed25519_seed_from_pkcs8";
    "sa_rsa_jwk_to_spki"; "sa_rsa_spki_to_jwk"; "sa_x509_spki";
    "sa_x509_subject"; "sa_x509_subject_cn"; "sa_x509_public_key" ]

(* B-class AES-GCM names whose core definition needs the
   sa_cx_aes_*/sa_cx_ghash* helper block *)
let aes_externs = [ "sa_aes_gcm_encrypt"; "sa_aes_gcm_decrypt" ]

(* B-class Ed25519 names whose core definition needs the
   sa_cx_fe_*/sa_cx_sha512*/sa_cx_ed_* helper block *)
let ed_externs =
  [ "sa_ed25519_public_key"; "sa_ed25519_sign"; "sa_ed25519_verify" ]

(* B-class ECDSA P-256 names whose core definition needs the
   sa_cx_fe_* field core (shared with Ed25519) plus the
   sa_cx_ec_*/sa_cx_sha256*/sa_cx_ecdsa_* helper block *)
let ecdsa_externs =
  [ "sa_ecdsa_p256_sign"; "sa_ecdsa_p256_verify";
    "sa_ecdsa_p256_verify_prehashed" ]

(* B-class RSA PKCS1 names whose core definition needs the
   sa_cx_der_* helper block (key parsing) plus the
   sa_cx_bn_*/sa_cx_rsa_* helper block *)
let rsa_externs = [ "sa_rsa_pkcs1_verify"; "sa_rsa_pkcs1_sign" ]

(* B-class bcrypt names whose core definition needs the
   sa_cx_bcrypt_* helper block *)
let bcrypt_externs = [ "sa_bcrypt_hash"; "sa_bcrypt_verify" ]

(* sa_math_* names that resolve straight against libm (same name
   minus the prefix, same semantics as the interpreter's OCaml
   libm calls).  The generated C carries a link-with--lm comment;
   sa_math_random stays a weak stub (stateful). *)
let math_direct_externs =
  [ ("sa_math_floor", "floor"); ("sa_math_ceil", "ceil");
    ("sa_math_sqrt", "sqrt"); ("sa_math_sin", "sin");
    ("sa_math_cos", "cos"); ("sa_math_tan", "tan");
    ("sa_math_asin", "asin"); ("sa_math_acos", "acos");
    ("sa_math_atan", "atan"); ("sa_math_atan2", "atan2");
    ("sa_math_sinh", "sinh"); ("sa_math_cosh", "cosh");
    ("sa_math_tanh", "tanh"); ("sa_math_exp", "exp");
    ("sa_math_log", "log"); ("sa_math_log10", "log10");
    ("sa_math_expm1", "expm1"); ("sa_math_log1p", "log1p");
    ("sa_math_frexp", "frexp"); ("sa_math_pow", "pow") ]

(* A-class names whose core definition needs the sa_cx_* helper
   block (the time iso/format handles also need the sa_fmt block,
   which core_present already emits since these are core names) *)
let core2_externs =
  [ "sa_net_ipv4_parse_ascii"; "sa_net_ipv6_parse_ascii";
    "sa_net_socket_addr_v4_parse_ascii";
    "sa_net_socket_addr_v6_parse_ascii"; "sa_net_ipv4_format_ascii";
    "sa_net_ipv6_format_ascii"; "sa_net_socket_addr_v4_format_ascii";
    "sa_net_socket_addr_v6_format_ascii"; "sa_base64url_encode";
    "sa_base64url_decode"; "sa_b64dec"; "sa_b64dec_simd"; "sa_hexdec";
    "sa_hexdec_simd"; "sa_mfind_u8"; "sa_mfind_u32";
    "sa_std_ws_frame_parse"; "sa_std_ws_unmask"; "sa_std_url_parse";
    "sa_time_get_full_year"; "sa_time_get_month"; "sa_time_get_date";
    "sa_time_get_hours"; "sa_time_get_minutes"; "sa_time_get_seconds";
    "sa_time_get_milliseconds"; "sa_time_get_day"; "sa_time_set_field";
    "sa_time_iso_from_unix_ms"; "sa_time_parse_iso";
    "sa_time_format_utc" ]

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
    "atoi"; "strtod";
    (* libm names: the generated C calls sqrt/log for the
       sa_math_hypot/log2 core mirrors and forwards sa_math_* to
       the rest, so a declared extern of the same name must resolve
       against libm, never weak-stub over it *)
    "floor"; "ceil"; "sqrt"; "sin"; "cos"; "tan"; "asin"; "acos";
    "atan"; "atan2"; "hypot"; "sinh"; "cosh"; "tanh"; "exp"; "log";
    "log10"; "log2"; "expm1"; "log1p"; "frexp"; "pow" ]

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
  let math_present =
    List.exists
      (fun s ->
         List.mem_assoc s.fname math_direct_externs
         || s.fname = "sa_math_hypot" || s.fname = "sa_math_log2")
      externs
  in
  if math_present then begin
    emit "#include <math.h>";
    emit
      "/* sa_math_* resolve against libm (hypot/log2 mirror the \
       interpreter algorithm in core): link this file with -lm */"
  end;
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
  let core2_present =
    List.exists (fun s -> List.mem s.fname core2_externs) externs
  in
  if core2_present then emit {|/* A-class core helpers (muse 60270): pure-small externs mirrored
   from lib/interp.ml semantics byte for byte (out clearing,
   failure codes, cap and argument order). */
#if defined(__has_include)
# if __has_include(<net/if.h>)
#  include <net/if.h>
#  define SA_CX_HAVE_IF_NAMETOINDEX 1
# endif
#endif
static SA_UNUSED int sa_cx_parse_ipv4(const unsigned char *s, int64_t n,
                                      unsigned char out[4]) {
  int part = 0, digits = 0, v = 0;
  for (int64_t i = 0; i <= n; i++) {
    unsigned char ch = i < n ? s[i] : (unsigned char)'.';
    if (ch == '.') {
      if (digits == 0 || part > 3 || v > 255) return 0;
      out[part++] = (unsigned char)v; v = 0; digits = 0;
    } else if (ch >= '0' && ch <= '9') {
      digits++;
      v = v * 10 + (ch - '0');
      if (v > 256) v = 256;
    } else return 0;
  }
  return part == 4;
}
static SA_UNUSED int sa_cx_parse_port(const unsigned char *s, int64_t n,
                                      int *out) {
  if (n == 0) return 0;
  int v = 0;
  for (int64_t i = 0; i < n; i++) {
    if (s[i] < '0' || s[i] > '9') return 0;
    v = v * 10 + (s[i] - '0');
    if (v > 65536) v = 65536;
  }
  if (v > 65535) return 0;
  *out = v;
  return 1;
}
static SA_UNUSED int sa_cx_hex_group(const unsigned char *s, int64_t n,
                                     int *out) {
  if (n == 0 || n > 4) return 0;
  int v = 0;
  for (int64_t i = 0; i < n; i++) {
    unsigned char ch = s[i];
    int d;
    if (ch >= '0' && ch <= '9') d = ch - '0';
    else if (ch >= 'a' && ch <= 'f') d = ch - 'a' + 10;
    else if (ch >= 'A' && ch <= 'F') d = ch - 'A' + 10;
    else return 0;
    v = v * 16 + d;
  }
  *out = v;
  return 1;
}
typedef struct { const unsigned char *p; int64_t n; } sa_cx_slice;
static SA_UNUSED int sa_cx_split(const unsigned char *s, int64_t lo,
                                 int64_t hi, sa_cx_slice *parts, int max) {
  int cnt = 0;
  int64_t start = lo;
  for (int64_t i = lo; i <= hi; i++) {
    if (i == hi || s[i] == ':') {
      if (cnt >= max) return -1;
      parts[cnt].p = s + start;
      parts[cnt].n = i - start;
      cnt++;
      start = i + 1;
    }
  }
  return cnt;
}
static SA_UNUSED int sa_cx_expand_side(const sa_cx_slice *parts, int cnt,
                                       int allow_v4, int *groups) {
  int g = 0, hex_cnt = cnt, tail[2], tail_cnt = 0;
  if (cnt == 0) return 0;
  const sa_cx_slice *last = &parts[cnt - 1];
  int has_dot = 0;
  for (int64_t i = 0; i < last->n; i++)
    if (last->p[i] == '.') has_dot = 1;
  if (allow_v4 && has_dot) {
    unsigned char ip4[4];
    if (!sa_cx_parse_ipv4(last->p, last->n, ip4)) return -1;
    tail[0] = (ip4[0] << 8) | ip4[1];
    tail[1] = (ip4[2] << 8) | ip4[3];
    tail_cnt = 2;
    hex_cnt = cnt - 1;
  }
  for (int i = 0; i < hex_cnt; i++) {
    if (!sa_cx_hex_group(parts[i].p, parts[i].n, &groups[g])) return -1;
    g++;
  }
  for (int i = 0; i < tail_cnt; i++) groups[g++] = tail[i];
  return g;
}
static SA_UNUSED int sa_cx_parse_ipv6(const unsigned char *s, int64_t n,
                                      unsigned char out[16]) {
  int64_t dbl = -1;
  for (int64_t i = 0; i + 1 < n; i++)
    if (s[i] == ':' && s[i + 1] == ':') { dbl = i; break; }
  int groups[16], total;
  if (dbl >= 0) {
    for (int64_t i = dbl + 2; i + 1 < n; i++)
      if (s[i] == ':' && s[i + 1] == ':') return 0;
    sa_cx_slice parts[16];
    int lg[16], rg[16], ln = 0, rn = 0;
    if (dbl > 0) {
      int cnt = sa_cx_split(s, 0, dbl, parts, 16);
      if (cnt < 0) return 0;
      ln = sa_cx_expand_side(parts, cnt, 0, lg);
      if (ln < 0) return 0;
    }
    if (dbl + 2 < n) {
      int cnt = sa_cx_split(s, dbl + 2, n, parts, 16);
      if (cnt < 0) return 0;
      rn = sa_cx_expand_side(parts, cnt, 1, rg);
      if (rn < 0) return 0;
    }
    total = ln + rn;
    if (total > 7) return 0;
    int g = 0;
    for (int i = 0; i < ln; i++) groups[g++] = lg[i];
    for (int i = 0; i < 8 - total; i++) groups[g++] = 0;
    for (int i = 0; i < rn; i++) groups[g++] = rg[i];
  } else {
    sa_cx_slice parts[16];
    int cnt = sa_cx_split(s, 0, n, parts, 16);
    if (cnt < 0) return 0;
    total = sa_cx_expand_side(parts, cnt, 1, groups);
    if (total != 8) return 0;
  }
  for (int i = 0; i < 8; i++) {
    out[2 * i] = (unsigned char)(groups[i] & 0xff);
    out[2 * i + 1] = (unsigned char)(groups[i] >> 8);
  }
  return 1;
}
static SA_UNUSED int sa_cx_parse_scope(const unsigned char *s, int64_t n,
                                       uint32_t *out) {
  if (n == 0) return 0;
  int all_digits = 1;
  for (int64_t i = 0; i < n; i++)
    if (s[i] < '0' || s[i] > '9') all_digits = 0;
  if (all_digits) {
    uint64_t v = 0;
    int ok = 1;
    for (int64_t i = 0; i < n; i++) {
      v = v * 10 + (uint64_t)(s[i] - '0');
      if (v > 4294967295ULL) { ok = 0; v = 4294967296ULL; }
    }
    if (!ok) return 0;
    *out = (uint32_t)v;
    return 1;
  }
  if (n >= 16) return 0;
  char name[16];
  for (int64_t i = 0; i < n; i++) {
    if (s[i] == 0) return 0;
    name[i] = (char)s[i];
  }
  name[n] = 0;
#ifdef SA_CX_HAVE_IF_NAMETOINDEX
  unsigned idx = if_nametoindex(name);
  if (idx > 0) { *out = (uint32_t)idx; return 1; }
#endif
  return 0;
}
static SA_UNUSED int sa_cx_parse_ipv6_scoped(const unsigned char *s,
                                             int64_t n,
                                             unsigned char out[16],
                                             uint32_t *scope) {
  int64_t pct = -1;
  for (int64_t i = 0; i < n; i++)
    if (s[i] == '%') { pct = i; break; }
  if (pct < 0) {
    *scope = 0;
    return sa_cx_parse_ipv6(s, n, out);
  }
  int ok_ip = sa_cx_parse_ipv6(s, pct, out);
  int ok_scope = sa_cx_parse_scope(s + pct + 1, n - pct - 1, scope);
  return ok_ip && ok_scope;
}
static SA_UNUSED int sa_cx_format_ipv6(const unsigned char *b, char *out) {
  int segs[8];
  for (int i = 0; i < 8; i++) segs[i] = b[2 * i] | (b[2 * i + 1] << 8);
  int best_start = -1, best_len = 0, cur_start = -1, cur_len = 0;
  for (int i = 0; i < 8; i++) {
    if (segs[i] == 0) {
      if (cur_start < 0) { cur_start = i; cur_len = 1; }
      else cur_len++;
      if (cur_len > best_len) { best_len = cur_len; best_start = cur_start; }
    } else {
      cur_start = -1;
      cur_len = 0;
    }
  }
  int m = 0;
  if (best_len < 2) {
    for (int i = 0; i < 8; i++) {
      if (i) out[m++] = ':';
      m += snprintf(out + m, 8, "%x", segs[i]);
    }
  } else {
    for (int i = 0; i < best_start; i++) {
      if (i) out[m++] = ':';
      m += snprintf(out + m, 8, "%x", segs[i]);
    }
    out[m++] = ':';
    out[m++] = ':';
    for (int i = best_start + best_len; i < 8; i++) {
      if (i > best_start + best_len) out[m++] = ':';
      m += snprintf(out + m, 8, "%x", segs[i]);
    }
  }
  out[m] = 0;
  return m;
}
static SA_UNUSED int32_t sa_cx_format_out(const char *text, int len,
                                          void *out, int64_t cap64,
                                          void *out_len) {
  uint64_t cap = cap64 < 0 ? ~(uint64_t)0 : (uint64_t)cap64;
  if ((uint64_t)len > cap) {
    if (cap) memcpy(out, text, (size_t)cap);
    return 0;
  }
  memcpy(out, text, (size_t)len);
  *(uint64_t *)out_len = (uint64_t)len;
  return 1;
}
static SA_UNUSED int32_t sa_cx_net_ipv4_parse(void *text, int64_t tlen,
                                              void *out) {
  if (!out) return 0;
  memset(out, 0, 4);
  if (tlen > 0 && !text) return 0;
  unsigned char b[4];
  if (!sa_cx_parse_ipv4((const unsigned char *)text,
                        tlen < 0 ? 0 : tlen, b)) return 0;
  memcpy(out, b, 4);
  return 1;
}
static SA_UNUSED int32_t sa_cx_net_ipv6_parse(void *text, int64_t tlen,
                                              void *out) {
  if (!out) return 0;
  memset(out, 0, 16);
  if (tlen > 0 && !text) return 0;
  unsigned char b[16];
  uint32_t scope;
  if (!sa_cx_parse_ipv6_scoped((const unsigned char *)text,
                               tlen < 0 ? 0 : tlen, b, &scope)) return 0;
  memcpy(out, b, 16);
  return 1;
}
static SA_UNUSED int32_t sa_cx_net_sock_v4_parse(void *text, int64_t tlen,
                                                 void *out) {
  if (!out) return 0;
  memset(out, 0, 8);
  if (tlen > 0 && !text) return 0;
  const unsigned char *s = (const unsigned char *)text;
  int64_t n = tlen < 0 ? 0 : tlen, ci = -1;
  for (int64_t i = 0; i < n; i++)
    if (s[i] == ':') ci = i;
  if (ci < 0) return 0;
  unsigned char b4[4];
  int port;
  if (!sa_cx_parse_ipv4(s, ci, b4)) return 0;
  if (!sa_cx_parse_port(s + ci + 1, n - ci - 1, &port)) return 0;
  unsigned char *o = (unsigned char *)out;
  memcpy(o, b4, 4);
  o[4] = (unsigned char)(port & 0xff);
  o[5] = (unsigned char)(port >> 8);
  o[6] = 0;
  o[7] = 0;
  return 1;
}
static SA_UNUSED int32_t sa_cx_net_sock_v6_parse(void *text, int64_t tlen,
                                                 void *out) {
  if (!out) return 0;
  memset(out, 0, 32);
  if (tlen > 0 && !text) return 0;
  const unsigned char *s = (const unsigned char *)text;
  int64_t n = tlen < 0 ? 0 : tlen;
  if (n < 4 || s[0] != '[') return 0;
  int64_t close = -1;
  for (int64_t i = 0; i < n; i++)
    if (s[i] == ']') close = i;
  if (close <= 0 || close + 1 >= n || s[close + 1] != ':') return 0;
  if (close == 1) return 0;
  unsigned char b16[16];
  uint32_t scope;
  int port;
  if (!sa_cx_parse_ipv6_scoped(s + 1, close - 1, b16, &scope)) return 0;
  if (!sa_cx_parse_port(s + close + 2, n - close - 2, &port)) return 0;
  unsigned char *o = (unsigned char *)out;
  memcpy(o, b16, 16);
  o[16] = (unsigned char)(port & 0xff);
  o[17] = (unsigned char)(port >> 8);
  for (int i = 18; i < 24; i++) o[i] = 0;
  for (int i = 0; i < 4; i++)
    o[24 + i] = (unsigned char)((scope >> (8 * i)) & 0xff);
  for (int i = 28; i < 32; i++) o[i] = 0;
  return 1;
}
static SA_UNUSED int32_t sa_cx_net_ipv4_format(void *addr, void *out,
                                               int64_t cap, void *out_len) {
  if (!out_len) return 0;
  *(uint64_t *)out_len = 0;
  if (!addr || !out) return 0;
  const unsigned char *a = (const unsigned char *)addr;
  char text[64];
  int len = snprintf(text, sizeof text, "%u.%u.%u.%u",
                     a[0], a[1], a[2], a[3]);
  return sa_cx_format_out(text, len, out, cap, out_len);
}
static SA_UNUSED int32_t sa_cx_net_ipv6_format(void *addr, void *out,
                                               int64_t cap, void *out_len) {
  if (!out_len) return 0;
  *(uint64_t *)out_len = 0;
  if (!addr || !out) return 0;
  char text[64];
  int len = sa_cx_format_ipv6((const unsigned char *)addr, text);
  return sa_cx_format_out(text, len, out, cap, out_len);
}
static SA_UNUSED int32_t sa_cx_net_sock_v4_format(void *addr, void *out,
                                                  int64_t cap,
                                                  void *out_len) {
  if (!out_len) return 0;
  *(uint64_t *)out_len = 0;
  if (!addr || !out) return 0;
  const unsigned char *a = (const unsigned char *)addr;
  int port = a[4] | (a[5] << 8);
  char text[64];
  int len = snprintf(text, sizeof text, "%u.%u.%u.%u:%d",
                     a[0], a[1], a[2], a[3], port);
  return sa_cx_format_out(text, len, out, cap, out_len);
}
static SA_UNUSED int32_t sa_cx_net_sock_v6_format(void *addr, void *out,
                                                  int64_t cap,
                                                  void *out_len) {
  if (!out_len) return 0;
  *(uint64_t *)out_len = 0;
  if (!addr || !out) return 0;
  const unsigned char *a = (const unsigned char *)addr;
  int port = a[16] | (a[17] << 8);
  uint32_t scope = (uint32_t)a[24] | ((uint32_t)a[25] << 8)
                 | ((uint32_t)a[26] << 16) | ((uint32_t)a[27] << 24);
  char ip[64], text[96];
  sa_cx_format_ipv6(a, ip);
  int len;
  if (scope != 0)
    len = snprintf(text, sizeof text, "[%s%%%u]:%d", ip, scope, port);
  else
    len = snprintf(text, sizeof text, "[%s]:%d", ip, port);
  return sa_cx_format_out(text, len, out, cap, out_len);
}
static SA_UNUSED int32_t sa_cx_base64url_encode(void *data, int64_t dlen,
                                                void *out, uint64_t cap,
                                                void *out_len) {
  static const char tbl[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
  if (dlen < 0 || (dlen > 0 && !data)) return 1;
  if (!out_len) return 1;
  int64_t rem = dlen % 3;
  uint64_t need = (uint64_t)(dlen / 3) * 4 + (rem ? (uint64_t)rem + 1 : 0);
  *(uint64_t *)out_len = need;
  if (need > cap) return 9;
  if (!out) return 1;
  const unsigned char *s = (const unsigned char *)data;
  char *o = (char *)out;
  int64_t i = 0;
  uint64_t m = 0;
  while (i + 3 <= dlen) {
    unsigned b0 = s[i], b1 = s[i + 1], b2 = s[i + 2];
    o[m++] = tbl[b0 >> 2];
    o[m++] = tbl[((b0 & 3) << 4) | (b1 >> 4)];
    o[m++] = tbl[((b1 & 15) << 2) | (b2 >> 6)];
    o[m++] = tbl[b2 & 63];
    i += 3;
  }
  if (rem == 1) {
    unsigned b0 = s[i];
    o[m++] = tbl[b0 >> 2];
    o[m++] = tbl[(b0 & 3) << 4];
  } else if (rem == 2) {
    unsigned b0 = s[i], b1 = s[i + 1];
    o[m++] = tbl[b0 >> 2];
    o[m++] = tbl[((b0 & 3) << 4) | (b1 >> 4)];
    o[m++] = tbl[(b1 & 15) << 2];
  }
  return 0;
}
static SA_UNUSED int sa_cx_b64url_val(unsigned char ch) {
  if (ch >= 'A' && ch <= 'Z') return ch - 'A';
  if (ch >= 'a' && ch <= 'z') return ch - 'a' + 26;
  if (ch >= '0' && ch <= '9') return ch - '0' + 52;
  if (ch == '-') return 62;
  if (ch == '_') return 63;
  return -1;
}
static SA_UNUSED int32_t sa_cx_base64url_decode(void *data, int64_t dlen0,
                                                void *out, uint64_t cap,
                                                void *out_len) {
  if (dlen0 < 0 || (dlen0 > 0 && !data)) return 1;
  const unsigned char *s = (const unsigned char *)data;
  int64_t n = dlen0;
  while (n > 0 && s[n - 1] == '=') n--;
  if (!out_len) return 1;
  if (n % 4 == 1) return 1;
  uint64_t need = (uint64_t)(n / 4) * 3
                + (n % 4 == 2 ? 1 : n % 4 == 3 ? 2 : 0);
  *(uint64_t *)out_len = need;
  if (need > cap) return 9;
  if (!out) return 1;
  unsigned char *o = (unsigned char *)out;
  uint64_t m = 0;
  int64_t i = 0;
  while (i < n) {
    int64_t take = n - i < 4 ? n - i : 4;
    int v[4];
    for (int k = 0; k < take; k++) {
      v[k] = sa_cx_b64url_val(s[i + k]);
      if (v[k] < 0) return 1;
    }
    if (take >= 2) o[m++] = (unsigned char)((v[0] << 2) | (v[1] >> 4));
    if (take >= 3) o[m++] = (unsigned char)(((v[1] & 15) << 4) | (v[2] >> 2));
    if (take >= 4) o[m++] = (unsigned char)(((v[2] & 3) << 6) | v[3]);
    i += take;
  }
  return 0;
}
static SA_UNUSED uint64_t sa_cx_b64dec(void *in, int64_t len, void *out) {
  if (len <= 0 || !in) return 0;
  const unsigned char *s = (const unsigned char *)in;
  unsigned char *o = (unsigned char *)out;
  uint64_t m = 0;
  int acc = 0, nch = 0;
  for (int64_t i = 0; i < len; i++) {
    unsigned char ch = s[i];
    int v;
    if (ch >= 'A' && ch <= 'Z') v = ch - 'A';
    else if (ch >= 'a' && ch <= 'z') v = ch - 'a' + 26;
    else if (ch >= '0' && ch <= '9') v = ch - '0' + 52;
    else if (ch == '+') v = 62;
    else if (ch == '/') v = 63;
    else break;
    acc = (acc << 6) | v;
    nch++;
    if (nch == 4) {
      if (o) {
        o[m] = (unsigned char)((acc >> 16) & 255);
        o[m + 1] = (unsigned char)((acc >> 8) & 255);
        o[m + 2] = (unsigned char)(acc & 255);
      }
      m += 3;
      acc = 0;
      nch = 0;
    }
  }
  if (nch == 2) {
    if (o) o[m] = (unsigned char)((acc >> 4) & 255);
    m += 1;
  } else if (nch == 3) {
    if (o) {
      o[m] = (unsigned char)((acc >> 10) & 255);
      o[m + 1] = (unsigned char)((acc >> 2) & 255);
    }
    m += 2;
  }
  return m;
}
static SA_UNUSED uint64_t sa_cx_hexdec(void *in, int64_t len, void *out) {
  if (len > 0 && (!in || !out)) return 0;
  if (len <= 0) return 0;
  const unsigned char *s = (const unsigned char *)in;
  unsigned char *o = (unsigned char *)out;
  uint64_t m = 0;
  for (int64_t i = 0; i + 2 <= len; i += 2) {
    int hi, lo;
    unsigned char a = s[i], b = s[i + 1];
    hi = a >= '0' && a <= '9' ? a - '0'
       : a >= 'a' && a <= 'f' ? a - 'a' + 10
       : a >= 'A' && a <= 'F' ? a - 'A' + 10 : -1;
    lo = b >= '0' && b <= '9' ? b - '0'
       : b >= 'a' && b <= 'f' ? b - 'a' + 10
       : b >= 'A' && b <= 'F' ? b - 'A' + 10 : -1;
    if (hi < 0 || lo < 0) break;
    o[m++] = (unsigned char)((hi << 4) | lo);
  }
  return m;
}
static SA_UNUSED uint64_t sa_cx_mfind_u8(void *hay, int64_t hlen,
                                         void *ndl, int64_t nlen) {
  if (hlen > 0 && !hay) return (uint64_t)hlen;
  int64_t hay_len = hlen <= 0 ? 0 : hlen;
  if (nlen == 0) return 0;
  if (nlen > hay_len) return (uint64_t)hay_len;
  if (nlen > 0 && !ndl) return (uint64_t)hay_len;
  if (nlen < 0) return 0;
  const unsigned char *h = (const unsigned char *)hay;
  const unsigned char *nd = (const unsigned char *)ndl;
  for (int64_t i = 0; i + nlen <= hay_len; i++)
    if (memcmp(h + i, nd, (size_t)nlen) == 0) return (uint64_t)i;
  return (uint64_t)hay_len;
}
static SA_UNUSED uint64_t sa_cx_mfind_u32(void *hay, int64_t cnt,
                                          uint32_t needle) {
  if (cnt <= 0) return (uint64_t)cnt;
  if (!hay) return (uint64_t)cnt;
  const unsigned char *h = (const unsigned char *)hay;
  for (int64_t i = 0; i < cnt; i++) {
    uint32_t w = (uint32_t)h[i * 4] | ((uint32_t)h[i * 4 + 1] << 8)
               | ((uint32_t)h[i * 4 + 2] << 16)
               | ((uint32_t)h[i * 4 + 3] << 24);
    if (w == needle) return (uint64_t)i;
  }
  return (uint64_t)cnt;
}
static SA_UNUSED int32_t sa_cx_ws_frame_parse(void *data, int64_t dlen,
                                              void *fin, void *opcode,
                                              void *masked, void *pstart,
                                              void *plen, void *consumed,
                                              void *mask) {
  if (dlen > 0 && !data) return 9;
  const unsigned char *s = (const unsigned char *)data;
  int64_t n = dlen <= 0 ? 0 : dlen;
  if (n < 2) return 9;
  int b0 = s[0], b1 = s[1];
  int is_fin = (b0 & 0x80) != 0;
  int op = b0 & 0x0f;
  int is_masked = (b1 & 0x80) != 0;
  int plen0 = b1 & 0x7f;
  int64_t payload_len, idx;
  if (plen0 < 126) {
    payload_len = plen0;
    idx = 2;
  } else if (plen0 == 126) {
    if (n < 4) return 9;
    payload_len = (s[2] << 8) | s[3];
    idx = 4;
  } else {
    if (n < 10) return 9;
    uint64_t raw = 0;
    for (int i = 0; i < 8; i++) raw = (raw << 8) | s[2 + i];
    if (raw > 100000000ULL) return 9;
    payload_len = (int64_t)raw;
    idx = 10;
  }
  unsigned char mask_bytes[4] = { 0, 0, 0, 0 };
  if (is_masked) {
    if (n < idx + 4) return 9;
    memcpy(mask_bytes, s + idx, 4);
  }
  int64_t start = is_masked ? idx + 4 : idx;
  if (n < start + payload_len) return 9;
  if (!fin) return 9;
  *(unsigned char *)fin = (unsigned char)(is_fin ? 1 : 0);
  if (!opcode) return 9;
  *(unsigned char *)opcode = (unsigned char)op;
  if (!masked) return 9;
  *(unsigned char *)masked = (unsigned char)(is_masked ? 1 : 0);
  if (!pstart) return 9;
  *(uint64_t *)pstart = (uint64_t)start;
  if (!plen) return 9;
  *(uint64_t *)plen = (uint64_t)payload_len;
  if (!consumed) return 9;
  *(uint64_t *)consumed = (uint64_t)(start + payload_len);
  if (!mask) return 9;
  memcpy(mask, mask_bytes, 4);
  return 0;
}
static SA_UNUSED int32_t sa_cx_ws_unmask(void *payload, int64_t plen,
                                         void *mask) {
  if (!mask) return 1;
  if (plen < 0) return 1;
  if (plen > 0 && !payload) return 1;
  unsigned char *p = (unsigned char *)payload;
  const unsigned char *mk = (const unsigned char *)mask;
  for (int64_t i = 0; i < plen; i++) p[i] ^= mk[i % 4];
  return 0;
}
static SA_UNUSED int sa_cx_url_copy_out(const unsigned char *src,
                                        int64_t len, void *out,
                                        uint64_t cap_bits, void *out_len) {
  if (out_len) *(uint64_t *)out_len = 0;
  if (out) {
    int64_t cap = (int64_t)cap_bits;
    if (cap >= 0 && len > cap) return 0;
    memcpy(out, src, (size_t)len);
  }
  if (out_len) *(uint64_t *)out_len = (uint64_t)len;
  return 1;
}
static SA_UNUSED int sa_cx_url_parse_port(const unsigned char *s, int64_t n,
                                          int *out) {
  int64_t i = n > 0 && s[0] == '+' ? 1 : 0;
  int v = 0, digits = 0;
  for (; i < n; i++) {
    unsigned char ch = s[i];
    if (ch == '_') continue;
    if (ch < '0' || ch > '9') return 0;
    digits++;
    v = v * 10 + (ch - '0');
    if (v > 65535) return 0;
  }
  if (digits == 0) return 0;
  *out = v;
  return 1;
}
static SA_UNUSED int32_t sa_cx_url_parse(void *url, int64_t ulen,
                                         void *scheme_out,
                                         uint64_t scheme_cap,
                                         void *scheme_len,
                                         void *host_out, uint64_t host_cap,
                                         void *host_len,
                                         void *path_out, uint64_t path_cap,
                                         void *path_len, void *port_out) {
  if (ulen > 0 && !url) return 1;
  const unsigned char *s = (const unsigned char *)url;
  int64_t n = ulen <= 0 ? 0 : ulen;
  int64_t i = 0;
  while (i + 2 < n && !(s[i] == ':' && s[i + 1] == '/' && s[i + 2] == '/'))
    i++;
  int64_t spi = i < n && s[i] == ':' && i + 2 < n ? i : -1;
  if (spi <= 0 || spi + 3 > n) return 1;
  const unsigned char *scheme = s;
  int64_t scheme_n = spi;
  const unsigned char *rest0 = s + spi + 3;
  int64_t rest0_n = n - spi - 3;
  const unsigned char *path = (const unsigned char *)"/";
  int64_t path_n = 1, rest1_n = rest0_n;
  for (int64_t k = 0; k < rest0_n; k++) {
    if (rest0[k] == '/') {
      path = rest0 + k;
      path_n = rest0_n - k;
      rest1_n = k;
      break;
    }
  }
  const unsigned char *rest2 = rest0;
  int64_t rest2_n = rest1_n;
  for (int64_t k = 0; k < rest1_n; k++) {
    if (rest0[k] == '@') {
      rest2 = rest0 + k + 1;
      rest2_n = rest1_n - k - 1;
      break;
    }
  }
  int is_https = scheme_n == 5 && memcmp(scheme, "https", 5) == 0;
  int is_wss = scheme_n == 3 && memcmp(scheme, "wss", 3) == 0;
  int default_port = is_https || is_wss ? 443 : 80;
  const unsigned char *host;
  int64_t host_n;
  int port = default_port, valid = 1;
  if (rest2_n > 0 && rest2[0] == '[') {
    int64_t ci = -1;
    for (int64_t k = 0; k < rest2_n; k++)
      if (rest2[k] == ']') { ci = k; break; }
    if (ci < 0) {
      host = rest2;
      host_n = 0;
      valid = 0;
    } else {
      host = rest2 + 1;
      host_n = ci - 1;
      const unsigned char *after = rest2 + ci + 1;
      int64_t after_n = rest2_n - ci - 1;
      if (after_n > 0 && after[0] == ':') {
        if (!sa_cx_url_parse_port(after + 1, after_n - 1, &port))
          valid = 0;
      }
    }
  } else {
    int64_t ci = -1;
    for (int64_t k = 0; k < rest2_n; k++)
      if (rest2[k] == ':') ci = k;
    if (ci >= 0) {
      host = rest2;
      host_n = ci;
      if (!sa_cx_url_parse_port(rest2 + ci + 1, rest2_n - ci - 1, &port))
        valid = 0;
    } else {
      host = rest2;
      host_n = rest2_n;
    }
  }
  if (!valid || host_n == 0) return 1;
  if (!sa_cx_url_copy_out(scheme, scheme_n, scheme_out, scheme_cap,
                          scheme_len)) return 9;
  if (!sa_cx_url_copy_out(host, host_n, host_out, host_cap, host_len))
    return 9;
  if (!sa_cx_url_copy_out(path, path_n, path_out, path_cap, path_len))
    return 9;
  if (port_out) *(uint32_t *)port_out = (uint32_t)port;
  return 0;
}
static SA_UNUSED int64_t sa_cx_div_floor(int64_t a, int64_t b) {
  int64_t q = a / b, r = a % b;
  if (r != 0 && ((r < 0) != (b < 0))) q--;
  return q;
}
static SA_UNUSED int64_t sa_cx_mod_floor(int64_t a, int64_t b) {
  int64_t r = a % b;
  if (r != 0 && ((r < 0) != (b < 0))) r += b;
  return r;
}
typedef struct {
  int64_t y, mo, d, h, mi, s, ms, days;
} sa_cx_civil;
static SA_UNUSED sa_cx_civil sa_cx_civil_parts(int64_t ms) {
  int64_t days = sa_cx_div_floor(ms, 86400000);
  int64_t day_ms = sa_cx_mod_floor(ms, 86400000);
  if (day_ms < 0) {
    day_ms += 86400000;
    days--;
  }
  int64_t z = days + 719468;
  int64_t era = sa_cx_div_floor(z, 146097);
  int64_t doe = z - era * 146097;
  int64_t yoe = sa_cx_div_floor(
    doe - sa_cx_div_floor(doe, 1460) + sa_cx_div_floor(doe, 36524)
      - sa_cx_div_floor(doe, 146096), 365);
  int64_t y = yoe + era * 400;
  int64_t doy = doe - (365 * yoe + sa_cx_div_floor(yoe, 4)
                       - sa_cx_div_floor(yoe, 100));
  int64_t mp = sa_cx_div_floor(5 * doy + 2, 153);
  int64_t day = doy - sa_cx_div_floor(153 * mp + 2, 5) + 1;
  int64_t month = mp < 10 ? mp + 3 : mp - 9;
  int64_t year = month <= 2 ? y + 1 : y;
  sa_cx_civil c;
  c.y = year;
  c.mo = month;
  c.d = day;
  c.h = sa_cx_div_floor(day_ms, 3600000);
  c.mi = sa_cx_div_floor(sa_cx_mod_floor(day_ms, 3600000), 60000);
  c.s = sa_cx_div_floor(sa_cx_mod_floor(day_ms, 60000), 1000);
  c.ms = sa_cx_mod_floor(day_ms, 1000);
  c.days = days;
  return c;
}
static SA_UNUSED int64_t sa_cx_days_from_civil(int64_t y_in, int64_t m_in,
                                               int64_t d) {
  int64_t y = m_in <= 2 ? y_in - 1 : y_in;
  int64_t era = sa_cx_div_floor(y, 400);
  int64_t yoe = y - era * 400;
  int64_t mp = sa_cx_mod_floor(m_in - 3, 12);
  int64_t doy = sa_cx_div_floor(153 * mp + 2, 5) + d - 1;
  int64_t doe = yoe * 365 + sa_cx_div_floor(yoe, 4)
              - sa_cx_div_floor(yoe, 100) + doy;
  return era * 146097 + doe - 719468;
}
static SA_UNUSED int64_t sa_cx_time_get(int64_t ms, int field) {
  sa_cx_civil c = sa_cx_civil_parts(ms);
  switch (field) {
    case 0: return c.y;
    case 1: return c.mo - 1;
    case 2: return c.d;
    case 3: return c.h;
    case 4: return c.mi;
    case 5: return c.s;
    case 6: return c.ms;
    default: return sa_cx_mod_floor(c.days + 4, 7);
  }
}
static SA_UNUSED int64_t sa_cx_time_set_field(int64_t ms, int64_t field,
                                              int64_t value) {
  sa_cx_civil c = sa_cx_civil_parts(ms);
  int64_t y = c.y, mo = c.mo, d = c.d;
  int64_t tod = c.h * 3600000 + c.mi * 60000 + c.s * 1000 + c.ms;
  switch (field) {
    case 0: y = value; break;
    case 1: {
      int64_t tm = c.y * 12 + value;
      y = sa_cx_div_floor(tm, 12);
      mo = sa_cx_mod_floor(tm, 12) + 1;
      break;
    }
    case 2: d = value; break;
    case 3: tod = value * 3600000 + sa_cx_mod_floor(tod, 3600000); break;
    case 4:
      tod = tod - sa_cx_mod_floor(tod, 3600000)
          + value * 60000 + sa_cx_mod_floor(tod, 60000);
      break;
    case 5:
      tod = tod - sa_cx_mod_floor(tod, 60000)
          + value * 1000 + sa_cx_mod_floor(tod, 1000);
      break;
    case 6: tod = tod - sa_cx_mod_floor(tod, 1000) + value; break;
    default: return ms;
  }
  int64_t tm = y * 12 + (mo - 1);
  int64_t y2 = sa_cx_div_floor(tm, 12);
  int64_t m2 = sa_cx_mod_floor(tm, 12) + 1;
  int64_t days = sa_cx_days_from_civil(y2, m2, 1) + (d - 1);
  int64_t total_days = days + sa_cx_div_floor(tod, 86400000);
  int64_t tod_norm = tod - sa_cx_div_floor(tod, 86400000) * 86400000;
  return total_days * 86400 * 1000 + tod_norm;
}
static SA_UNUSED int sa_cx_pad_num(char *out, int64_t v, int width) {
  char tmp[32];
  int n = snprintf(tmp, sizeof tmp, "%lld", (long long)v);
  int neg = v < 0;
  int digits = n - (neg ? 1 : 0);
  int cur_len = digits + (neg ? 1 : 0);
  int zeros = cur_len < width ? width - cur_len : 0;
  int m = 0;
  if (neg) out[m++] = '-';
  for (int i = 0; i < zeros; i++) out[m++] = '0';
  memcpy(out + m, tmp + (neg ? 1 : 0), (size_t)digits);
  m += digits;
  out[m] = 0;
  return m;
}
static SA_UNUSED uint64_t sa_cx_time_iso_handle(int64_t ms) {
  sa_cx_civil c = sa_cx_civil_parts(ms);
  char text[128];
  int m = 0;
  m += sa_cx_pad_num(text + m, c.y, 4);
  text[m++] = '-';
  m += sa_cx_pad_num(text + m, c.mo, 2);
  text[m++] = '-';
  m += sa_cx_pad_num(text + m, c.d, 2);
  text[m++] = 'T';
  m += sa_cx_pad_num(text + m, c.h, 2);
  text[m++] = ':';
  m += sa_cx_pad_num(text + m, c.mi, 2);
  text[m++] = ':';
  m += sa_cx_pad_num(text + m, c.s, 2);
  text[m++] = '.';
  m += sa_cx_pad_num(text + m, c.ms, 3);
  text[m++] = 'Z';
  text[m] = 0;
  return sa_fmt_new(text, (uint64_t)m);
}
static SA_UNUSED int sa_cx_iso_take(const unsigned char *s, int64_t n,
                                    int64_t *pos, int k, int64_t *out) {
  if (*pos + k > n) return 0;
  int64_t v = 0;
  for (int i = 0; i < k; i++) {
    unsigned char ch = s[*pos + i];
    if (ch < '0' || ch > '9') return 0;
    v = v * 10 + (ch - '0');
  }
  *pos += k;
  *out = v;
  return 1;
}
static SA_UNUSED int sa_cx_parse_iso_ms(const unsigned char *s, int64_t n,
                                        int64_t *out) {
  int64_t pos = 0, year, month, day;
  if (!sa_cx_iso_take(s, n, &pos, 4, &year)) return 0;
  if (!(pos < n && s[pos] == '-')) return 0;
  pos++;
  if (!sa_cx_iso_take(s, n, &pos, 2, &month)) return 0;
  if (!(pos < n && s[pos] == '-')) return 0;
  pos++;
  if (!sa_cx_iso_take(s, n, &pos, 2, &day)) return 0;
  int64_t hour = 0, minute = 0, second = 0, milli = 0, offset_min = 0;
  int bad = 0;
  if (pos < n) {
    if (s[pos] == 'Z' || s[pos] == 'z' || s[pos] == '+' || s[pos] == '-')
      ;
    else if (s[pos] != 'T' && s[pos] != 't' && s[pos] != ' ')
      bad = 1;
    else {
      pos++;
      if (sa_cx_iso_take(s, n, &pos, 2, &hour)
          && pos < n && s[pos] == ':') {
        pos++;
        if (sa_cx_iso_take(s, n, &pos, 2, &minute)
            && pos < n && s[pos] == ':') {
          pos++;
          if (sa_cx_iso_take(s, n, &pos, 2, &second)) {
            if (pos < n && s[pos] == '.') {
              pos++;
              int64_t fstart = pos;
              while (pos < n && s[pos] >= '0' && s[pos] <= '9') pos++;
              int64_t flen = pos - fstart;
              if (flen == 0 || flen > 3) bad = 1;
              else {
                int64_t f = 0;
                for (int64_t i = fstart; i < pos; i++)
                  f = f * 10 + (s[i] - '0');
                milli = flen == 1 ? f * 100 : flen == 2 ? f * 10 : f;
              }
            }
          } else bad = 1;
        } else bad = 1;
      } else bad = 1;
    }
  }
  if (bad) return 0;
  if (pos < n) {
    if (s[pos] == 'Z' || s[pos] == 'z') pos++;
    else if (s[pos] == '+' || s[pos] == '-') {
      int neg = s[pos] == '-';
      pos++;
      int64_t oh, om;
      if (sa_cx_iso_take(s, n, &pos, 2, &oh)
          && pos < n && s[pos] == ':') {
        pos++;
        if (sa_cx_iso_take(s, n, &pos, 2, &om) && oh <= 23 && om <= 59) {
          int64_t v = oh * 60 + om;
          offset_min = neg ? -v : v;
        } else bad = 1;
      } else bad = 1;
    } else bad = 1;
    if (bad || pos != n) return 0;
  }
  if (month < 1 || month > 12) return 0;
  int leap = sa_cx_mod_floor(year, 4) == 0
          && (sa_cx_mod_floor(year, 100) != 0
              || sa_cx_mod_floor(year, 400) == 0);
  int64_t dim;
  switch (month) {
    case 1: case 3: case 5: case 7: case 8: case 10: case 12:
      dim = 31; break;
    case 4: case 6: case 9: case 11:
      dim = 30; break;
    default:
      dim = leap ? 29 : 28; break;
  }
  if (day < 1 || day > dim || hour > 23 || minute > 59 || second > 59)
    return 0;
  int64_t days = sa_cx_days_from_civil(year, month, day);
  int64_t total = ((days * 86400 + hour * 3600 + minute * 60 + second)
                   * 1000) + milli;
  *out = total - offset_min * 60000;
  return 1;
}
static SA_UNUSED int32_t sa_cx_time_parse_iso(void *text, int64_t tlen,
                                              void *out) {
  if (!out) return 1;
  *(int64_t *)out = 0;
  if (!text && tlen != 0) return 1;
  int64_t ms;
  if (sa_cx_parse_iso_ms((const unsigned char *)text,
                         tlen <= 0 ? 0 : tlen, &ms)) {
    *(int64_t *)out = ms;
    return 0;
  }
  *(int64_t *)out = 0;
  return 1;
}
static SA_UNUSED uint64_t sa_cx_time_format_utc_handle(int64_t ms,
                                                       int64_t fmt_id) {
  static const char *weekdays[7] =
    { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" };
  static const char *months[12] =
    { "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
  sa_cx_civil c = sa_cx_civil_parts(ms);
  const char *wd = weekdays[sa_cx_mod_floor(c.days + 4, 7)];
  const char *mon = months[c.mo - 1];
  char day[32], hour[32], minute[32], second[32], year[32];
  sa_cx_pad_num(day, c.d, 2);
  sa_cx_pad_num(hour, c.h, 2);
  sa_cx_pad_num(minute, c.mi, 2);
  sa_cx_pad_num(second, c.s, 2);
  {
    char tmp[32];
    int n = snprintf(tmp, sizeof tmp, "%lld", (long long)c.y);
    if (n >= 4) memcpy(year, tmp, (size_t)n + 1);
    else {
      memset(year, '0', (size_t)(4 - n));
      memcpy(year + (4 - n), tmp, (size_t)n + 1);
    }
  }
  char text[160];
  int m;
  switch (fmt_id) {
    case 0:
      m = snprintf(text, sizeof text,
                   "%s %s %s %s %s:%s:%s GMT+0000 "
                   "(Coordinated Universal Time)",
                   wd, mon, day, year, hour, minute, second);
      break;
    case 1:
      m = snprintf(text, sizeof text, "%s %s %s %s", wd, mon, day, year);
      break;
    case 2:
      m = snprintf(text, sizeof text,
                   "%s:%s:%s GMT+0000 (Coordinated Universal Time)",
                   hour, minute, second);
      break;
    case 3:
      m = snprintf(text, sizeof text, "%s, %s %s %s %s:%s:%s GMT",
                   wd, day, mon, year, hour, minute, second);
      break;
    default:
      text[0] = 0;
      m = 0;
      break;
  }
  return sa_fmt_new(text, (uint64_t)m);
}
|};
  let rsa_present =
    List.exists (fun s -> List.mem s.fname rsa_externs) externs
  in
  let der_present =
    rsa_present
    || List.exists (fun s -> List.mem s.fname der_externs) externs
  in
  if der_present then emit {|/* B-class DER family core helpers (muse 60335, order 1): the nine
   DER parse/convert externs mirrored from lib/interp.ml byte for
   byte (single-byte tags, definite lengths up to two long-form
   bytes, out/out_len/algo write order, failure codes 0/1/3/9).
   No table, no dependency beyond libc malloc/free. */
typedef struct {
  int tag;
  const unsigned char *content;
  int64_t clen;
  const unsigned char *full;
  int64_t flen;
} sa_cx_der_elem;
static SA_UNUSED int sa_cx_der_read(const unsigned char *buf, int64_t n,
                                    int64_t *pos, sa_cx_der_elem *e) {
  if (*pos + 2 > n) return 0;
  int64_t start = *pos;
  int tag = buf[start];
  int lb = buf[start + 1];
  int64_t hdr = start + 2;
  int64_t len = -1;
  if ((lb & 0x80) == 0) len = lb;
  else {
    int cnt = lb & 0x7f;
    if (cnt == 0 || cnt > 2 || hdr + cnt > n) len = -1;
    else {
      int64_t v = 0;
      for (int i = 0; i < cnt; i++) v = (v << 8) | buf[hdr + i];
      hdr += cnt;
      len = v;
    }
  }
  if (len < 0 || hdr + len > n) return 0;
  *pos = hdr + len;
  e->tag = tag;
  e->content = buf + hdr;
  e->clen = len;
  e->full = buf + start;
  e->flen = hdr + len - start;
  return 1;
}
static SA_UNUSED int sa_cx_der_top(const unsigned char *buf, int64_t n,
                                   int tag, sa_cx_der_elem *e) {
  int64_t pos = 0;
  return sa_cx_der_read(buf, n, &pos, e) && e->tag == tag && pos == n;
}
/* der_children: SEQ only, every child must parse; stores the first
   max children and counts the rest (callers pattern-match a prefix
   and ignore extra children, as the interpreter does). */
static SA_UNUSED int sa_cx_der_children(const sa_cx_der_elem *e,
                                        sa_cx_der_elem *kids, int max,
                                        int *count) {
  if (e->tag != 0x30) return 0;
  int64_t pos = 0;
  int cnt = 0;
  while (pos < e->clen) {
    sa_cx_der_elem c;
    if (!sa_cx_der_read(e->content, e->clen, &pos, &c)) return 0;
    if (cnt < max) kids[cnt] = c;
    cnt++;
  }
  *count = cnt;
  return 1;
}
static SA_UNUSED int sa_cx_der_oid_is(const sa_cx_der_elem *e,
                                      const unsigned char *oid, int64_t n) {
  return e->tag == 0x06 && e->clen == n && memcmp(e->content, oid, (size_t)n) == 0;
}
static SA_UNUSED int sa_cx_der_int_mag(const sa_cx_der_elem *e,
                                       const unsigned char **mag,
                                       int64_t *mlen) {
  if (e->tag != 0x02 || e->clen == 0) return 0;
  if (e->content[0] & 0x80) return 0;
  int64_t i = 0;
  while (i + 1 < e->clen && e->content[i] == 0) i++;
  *mag = e->content + i;
  *mlen = e->clen - i;
  return 1;
}
static SA_UNUSED int sa_cx_der_rsa_public(const unsigned char *der,
                                          int64_t n,
                                          const unsigned char **out_n,
                                          int64_t *out_nlen,
                                          const unsigned char **out_e,
                                          int64_t *out_elen) {
  static const unsigned char oid_rsa[] =
    { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01 };
  sa_cx_der_elem outer, kids[2];
  int cnt;
  if (!sa_cx_der_top(der, n, 0x30, &outer)) return 0;
  if (!sa_cx_der_children(&outer, kids, 2, &cnt) || cnt < 1) return 0;
  if (kids[0].tag == 0x30) {
    sa_cx_der_elem alg_kids[1];
    int acnt;
    if (cnt < 2) return 0;
    if (!sa_cx_der_children(&kids[0], alg_kids, 1, &acnt) || acnt < 1)
      return 0;
    if (!sa_cx_der_oid_is(&alg_kids[0], oid_rsa, 9)) return 0;
    if (kids[1].tag != 0x03 || kids[1].clen == 0 || kids[1].content[0] != 0)
      return 0;
    return sa_cx_der_rsa_public(kids[1].content + 1, kids[1].clen - 1,
                                out_n, out_nlen, out_e, out_elen);
  }
  if (cnt < 2) return 0;
  return sa_cx_der_int_mag(&kids[0], out_n, out_nlen)
         && sa_cx_der_int_mag(&kids[1], out_e, out_elen);
}
static SA_UNUSED int sa_cx_der_b64url_val(unsigned char ch) {
  if (ch >= 'A' && ch <= 'Z') return ch - 'A';
  if (ch >= 'a' && ch <= 'z') return ch - 'a' + 26;
  if (ch >= '0' && ch <= '9') return ch - '0' + 52;
  if (ch == '-') return 62;
  if (ch == '_') return 63;
  return -1;
}
/* base64url_decode mirror: no pad ('=' rejected by caller for JWK,
   and valof rejects it here too), length mod 4 == 1 invalid.
   Returns malloc'd buffer (caller frees) or NULL. */
static SA_UNUSED unsigned char *sa_cx_der_b64url_decode(
    const unsigned char *s, int64_t n, int64_t *out_len) {
  if (n % 4 == 1) return (unsigned char *)0;
  unsigned char *o = (unsigned char *)malloc((size_t)(n * 3 / 4 + 3));
  if (!o) return (unsigned char *)0;
  int64_t m = 0, i = 0;
  while (i < n) {
    int64_t rem = n - i;
    int take = rem >= 4 ? 4 : (int)rem;
    int v[4];
    for (int k = 0; k < take; k++) {
      v[k] = sa_cx_der_b64url_val(s[i + k]);
      if (v[k] < 0) { free(o); return (unsigned char *)0; }
    }
    if (take >= 2) o[m++] = (unsigned char)((v[0] << 2) | (v[1] >> 4));
    if (take >= 3) o[m++] = (unsigned char)(((v[1] & 15) << 4) | (v[2] >> 2));
    if (take >= 4) o[m++] = (unsigned char)(((v[2] & 3) << 6) | v[3]);
    i += take;
  }
  *out_len = m;
  return o;
}
static SA_UNUSED int64_t sa_cx_der_b64url_enc_len(int64_t n) {
  int64_t rem = n % 3;
  return (n / 3) * 4 + (rem ? rem + 1 : 0);
}
static SA_UNUSED void sa_cx_der_b64url_encode(const unsigned char *s,
                                              int64_t n, char *o) {
  static const char tbl[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
  int64_t i = 0, m = 0;
  while (i + 3 <= n) {
    unsigned b0 = s[i], b1 = s[i + 1], b2 = s[i + 2];
    o[m++] = tbl[b0 >> 2];
    o[m++] = tbl[((b0 & 3) << 4) | (b1 >> 4)];
    o[m++] = tbl[((b1 & 15) << 2) | (b2 >> 6)];
    o[m++] = tbl[b2 & 63];
    i += 3;
  }
  if (n - i == 1) {
    unsigned b0 = s[i];
    o[m++] = tbl[b0 >> 2];
    o[m++] = tbl[(b0 & 3) << 4];
  } else if (n - i == 2) {
    unsigned b0 = s[i], b1 = s[i + 1];
    o[m++] = tbl[b0 >> 2];
    o[m++] = tbl[((b0 & 3) << 4) | (b1 >> 4)];
    o[m++] = tbl[(b1 & 15) << 2];
  }
}
/* x509_write_out mirror: out_len null -> 1 before any store; store
   length, cap insufficient -> 9, out null -> 1. */
static SA_UNUSED int32_t sa_cx_der_write_out(void *out, int64_t cap,
                                             void *out_len,
                                             const unsigned char *data,
                                             int64_t len) {
  if (!out_len) return 1;
  *(uint64_t *)out_len = (uint64_t)len;
  if (len > cap) return 9;
  if (!out) return 1;
  if (len > 0) memcpy(out, data, (size_t)len);
  return 0;
}
static SA_UNUSED int sa_cx_der_cert_parts(const unsigned char *cert,
                                          int64_t n,
                                          sa_cx_der_elem *subject,
                                          sa_cx_der_elem *spki) {
  sa_cx_der_elem outer, okids[1], kids[8];
  int cnt, kcnt, base;
  if (!sa_cx_der_top(cert, n, 0x30, &outer)) return 0;
  if (!sa_cx_der_children(&outer, okids, 1, &cnt) || cnt < 1) return 0;
  if (!sa_cx_der_children(&okids[0], kids, 8, &kcnt)) return 0;
  base = (kcnt >= 1 && kids[0].tag == 0xa0) ? 1 : 0;
  if (kcnt - base < 6) return 0;
  *subject = kids[base + 4];
  *spki = kids[base + 5];
  return 1;
}
/* P-256 field arithmetic on 8x32-bit limbs (little endian) for
   SPKI point validation / decompression, mirroring interp.ml. */
typedef uint32_t sa_cx_p256[8];
static SA_UNUSED void sa_cx_p256_const(sa_cx_p256 a, const char *hex) {
  for (int i = 0; i < 8; i++) {
    uint32_t v = 0;
    const char *chunk = hex + 64 - 8 * (i + 1);
    for (int j = 0; j < 8; j++) {
      char c = chunk[j];
      int d = c >= '0' && c <= '9' ? c - '0' : c - 'a' + 10;
      v = (v << 4) | (uint32_t)d;
    }
    a[i] = v;
  }
}
static SA_UNUSED int sa_cx_p256_cmp(const sa_cx_p256 a, const sa_cx_p256 b) {
  for (int i = 7; i >= 0; i--)
    if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
  return 0;
}
static SA_UNUSED uint32_t sa_cx_p256_add_raw(sa_cx_p256 r,
                                             const sa_cx_p256 a,
                                             const sa_cx_p256 b) {
  uint64_t carry = 0;
  for (int i = 0; i < 8; i++) {
    uint64_t v = (uint64_t)a[i] + b[i] + carry;
    r[i] = (uint32_t)v;
    carry = v >> 32;
  }
  return (uint32_t)carry;
}
static SA_UNUSED uint32_t sa_cx_p256_sub_raw(sa_cx_p256 r,
                                             const sa_cx_p256 a,
                                             const sa_cx_p256 b) {
  uint64_t borrow = 0;
  for (int i = 0; i < 8; i++) {
    uint64_t v = (uint64_t)a[i] - b[i] - borrow;
    r[i] = (uint32_t)v;
    borrow = (v >> 63) & 1;
  }
  return (uint32_t)borrow;
}
static SA_UNUSED void sa_cx_p256_p(sa_cx_p256 p) {
  sa_cx_p256_const(p,
    "ffffffff00000001000000000000000000000000ffffffffffffffffffffffff");
}
static SA_UNUSED void sa_cx_p256_addmod(sa_cx_p256 r, const sa_cx_p256 a,
                                        const sa_cx_p256 b) {
  sa_cx_p256 p, t;
  sa_cx_p256_p(p);
  uint32_t carry = sa_cx_p256_add_raw(t, a, b);
  if (carry || sa_cx_p256_cmp(t, p) >= 0) sa_cx_p256_sub_raw(r, t, p);
  else memcpy(r, t, sizeof t);
}
static SA_UNUSED void sa_cx_p256_submod(sa_cx_p256 r, const sa_cx_p256 a,
                                        const sa_cx_p256 b) {
  sa_cx_p256 p, t;
  sa_cx_p256_p(p);
  uint32_t borrow = sa_cx_p256_sub_raw(t, a, b);
  if (borrow) sa_cx_p256_add_raw(r, t, p);
  else memcpy(r, t, sizeof t);
}
static SA_UNUSED void sa_cx_p256_mulmod(sa_cx_p256 r, const sa_cx_p256 a,
                                        const sa_cx_p256 b) {
  sa_cx_p256 result = { 0, 0, 0, 0, 0, 0, 0, 0 };
  for (int i = 255; i >= 0; i--) {
    sa_cx_p256_addmod(result, result, result);
    if ((b[i / 32] >> (i % 32)) & 1)
      sa_cx_p256_addmod(result, result, a);
  }
  memcpy(r, result, sizeof result);
}
static SA_UNUSED void sa_cx_p256_powmod(sa_cx_p256 r, const sa_cx_p256 base,
                                        const char *exp_hex) {
  sa_cx_p256 result = { 1, 0, 0, 0, 0, 0, 0, 0 };
  for (int i = 0; i < 256; i++) {
    sa_cx_p256_mulmod(result, result, result);
    char c = exp_hex[i / 4];
    int nibble = c >= '0' && c <= '9' ? c - '0' : c - 'a' + 10;
    if (nibble & (1 << (3 - (i % 4))))
      sa_cx_p256_mulmod(result, result, base);
  }
  memcpy(r, result, sizeof result);
}
static SA_UNUSED void sa_cx_p256_of_be(sa_cx_p256 a,
                                       const unsigned char *bytes,
                                       int64_t off) {
  for (int i = 0; i < 8; i++) {
    int64_t o = off + 28 - 4 * i;
    a[i] = ((uint32_t)bytes[o] << 24) | ((uint32_t)bytes[o + 1] << 16)
         | ((uint32_t)bytes[o + 2] << 8) | (uint32_t)bytes[o + 3];
  }
}
static SA_UNUSED void sa_cx_p256_to_be(const sa_cx_p256 a,
                                       unsigned char *buf) {
  for (int i = 0; i < 8; i++) {
    int o = 28 - 4 * i;
    for (int j = 0; j < 4; j++)
      buf[o + j] = (unsigned char)(a[i] >> (8 * (3 - j)));
  }
}
static SA_UNUSED void sa_cx_p256_rhs(sa_cx_p256 r, const sa_cx_p256 x) {
  sa_cx_p256 b, t, u;
  sa_cx_p256_const(b,
    "5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b");
  sa_cx_p256_mulmod(t, x, x);
  sa_cx_p256_mulmod(t, t, x);
  sa_cx_p256_addmod(u, x, x);
  sa_cx_p256_addmod(u, u, x);
  sa_cx_p256_submod(t, t, u);
  sa_cx_p256_addmod(r, t, b);
}
/* Validate a SEC1 point; write raw x||y, return 1, or 0. */
static SA_UNUSED int sa_cx_p256_point_xy(const unsigned char *point,
                                         int64_t n, unsigned char *out) {
  sa_cx_p256 p, x, y, t, u;
  sa_cx_p256_p(p);
  if (n == 65 && point[0] == 4) {
    sa_cx_p256_of_be(x, point, 1);
    sa_cx_p256_of_be(y, point, 33);
    if (sa_cx_p256_cmp(x, p) >= 0 || sa_cx_p256_cmp(y, p) >= 0) return 0;
    sa_cx_p256_mulmod(t, y, y);
    sa_cx_p256_rhs(u, x);
    if (sa_cx_p256_cmp(t, u) != 0) return 0;
    memcpy(out, point + 1, 64);
    return 1;
  }
  if (n == 33 && (point[0] == 2 || point[0] == 3)) {
    sa_cx_p256_of_be(x, point, 1);
    if (sa_cx_p256_cmp(x, p) >= 0) return 0;
    sa_cx_p256_rhs(u, x);
    sa_cx_p256_powmod(y, u,
      "3fffffffc0000000400000000000000000000000400000000000000000000000");
    sa_cx_p256_mulmod(t, y, y);
    if (sa_cx_p256_cmp(t, u) != 0) return 0;
    memcpy(out, point + 1, 32);
    if ((int)(y[0] & 1) == (point[0] & 1)) {
      sa_cx_p256_to_be(y, out + 32);
      return 1;
    }
    int zero = 1;
    for (int i = 0; i < 8; i++) if (y[i]) zero = 0;
    if (zero) return 0;
    sa_cx_p256 zero_a = { 0, 0, 0, 0, 0, 0, 0, 0 };
    sa_cx_p256_submod(t, zero_a, y);
    sa_cx_p256_to_be(t, out + 32);
    return 1;
  }
  return 0;
}
static SA_UNUSED int32_t sa_cx_der_ecdsa_from_spki(void *der, int64_t dlen,
                                                   void *out) {
  static const unsigned char oid_ec[] =
    { 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01 };
  static const unsigned char oid_p256[] =
    { 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07 };
  if (!out) return 1;
  if (dlen < 0 || (dlen > 0 && !der)) return 1;
  sa_cx_der_elem outer, kids[2], alg_kids[2];
  int cnt, acnt;
  if (!sa_cx_der_top((const unsigned char *)der, dlen, 0x30, &outer))
    return 1;
  if (!sa_cx_der_children(&outer, kids, 2, &cnt) || cnt < 2) return 1;
  if (!sa_cx_der_children(&kids[0], alg_kids, 2, &acnt) || acnt < 2)
    return 1;
  if (!sa_cx_der_oid_is(&alg_kids[0], oid_ec, 7)
      || !sa_cx_der_oid_is(&alg_kids[1], oid_p256, 8)) return 1;
  if (kids[1].tag != 0x03 || kids[1].clen == 0 || kids[1].content[0] != 0)
    return 1;
  return sa_cx_p256_point_xy(kids[1].content + 1, kids[1].clen - 1,
                             (unsigned char *)out) ? 0 : 1;
}
static SA_UNUSED int32_t sa_cx_der_ed_from_spki(void *der, int64_t dlen,
                                                void *out) {
  static const unsigned char oid_ed[] = { 0x2b, 0x65, 0x70 };
  if (!out) return 1;
  if (dlen < 0 || (dlen > 0 && !der)) return 1;
  sa_cx_der_elem outer, kids[2], alg_kids[1];
  int cnt, acnt;
  if (!sa_cx_der_top((const unsigned char *)der, dlen, 0x30, &outer))
    return 1;
  if (!sa_cx_der_children(&outer, kids, 2, &cnt) || cnt < 2) return 1;
  if (!sa_cx_der_children(&kids[0], alg_kids, 1, &acnt) || acnt < 1)
    return 1;
  if (!sa_cx_der_oid_is(&alg_kids[0], oid_ed, 3)) return 1;
  if (kids[1].tag != 0x03 || kids[1].clen != 33 || kids[1].content[0] != 0)
    return 1;
  memcpy(out, kids[1].content + 1, 32);
  return 0;
}
static SA_UNUSED int32_t sa_cx_der_ed_seed_pkcs8(void *der, int64_t dlen,
                                                 void *out) {
  static const unsigned char oid_ed[] = { 0x2b, 0x65, 0x70 };
  if (!out) return 1;
  if (dlen < 0 || (dlen > 0 && !der)) return 1;
  sa_cx_der_elem outer, kids[3], alg_kids[1], inner;
  int cnt, acnt;
  if (!sa_cx_der_top((const unsigned char *)der, dlen, 0x30, &outer))
    return 1;
  if (!sa_cx_der_children(&outer, kids, 3, &cnt) || cnt < 3) return 1;
  if (!sa_cx_der_children(&kids[1], alg_kids, 1, &acnt) || acnt < 1)
    return 1;
  if (!sa_cx_der_oid_is(&alg_kids[0], oid_ed, 3)) return 1;
  if (kids[2].tag != 0x04) return 1;
  if (!sa_cx_der_top(kids[2].content, kids[2].clen, 0x04, &inner))
    return 1;
  if (inner.clen != 32) return 1;
  memcpy(out, inner.content, 32);
  return 0;
}
static SA_UNUSED int64_t sa_cx_der_len_size(int64_t len) {
  return len < 128 ? 1 : len < 256 ? 2 : 3;
}
static SA_UNUSED unsigned char *sa_cx_der_put_len(unsigned char *o,
                                                  int64_t len) {
  if (len < 128) *o++ = (unsigned char)len;
  else if (len < 256) { *o++ = 0x81; *o++ = (unsigned char)len; }
  else {
    *o++ = 0x82;
    *o++ = (unsigned char)(len >> 8);
    *o++ = (unsigned char)(len & 0xff);
  }
  return o;
}
static SA_UNUSED int64_t sa_cx_der_int_content_len(const unsigned char *mag,
                                                   int64_t n, int64_t *skip) {
  int64_t i = 0;
  while (i + 1 < n && mag[i] == 0) i++;
  *skip = i;
  return (n - i) + ((n - i > 0 && (mag[i] & 0x80)) ? 1 : 0);
}
static SA_UNUSED int32_t sa_cx_der_rsa_jwk_to_spki(
    void *n_b64, int64_t nlen, void *e_b64, int64_t elen, void *out,
    int64_t cap, void *out_len) {
  static const unsigned char alg[] =
    { 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01,
      0x01, 0x01, 0x05, 0x00 };
  if (nlen < 0 || elen < 0 || (nlen > 0 && !n_b64)
      || (elen > 0 && !e_b64) || !out_len) return 1;
  const unsigned char *ns = (const unsigned char *)n_b64;
  const unsigned char *es = (const unsigned char *)e_b64;
  for (int64_t i = 0; i < nlen; i++) if (ns[i] == '=') return 1;
  for (int64_t i = 0; i < elen; i++) if (es[i] == '=') return 1;
  int64_t n_raw_len, e_raw_len;
  unsigned char *n_raw = sa_cx_der_b64url_decode(ns, nlen, &n_raw_len);
  unsigned char *e_raw = sa_cx_der_b64url_decode(es, elen, &e_raw_len);
  if (!n_raw || !e_raw || n_raw_len == 0 || e_raw_len == 0) {
    free(n_raw); free(e_raw);
    return 1;
  }
  int64_t n_skip, e_skip;
  int64_t n_ic = sa_cx_der_int_content_len(n_raw, n_raw_len, &n_skip);
  int64_t e_ic = sa_cx_der_int_content_len(e_raw, e_raw_len, &e_skip);
  int64_t pkcs1_content =
    (1 + sa_cx_der_len_size(n_ic) + n_ic)
    + (1 + sa_cx_der_len_size(e_ic) + e_ic);
  int64_t pkcs1_len = 1 + sa_cx_der_len_size(pkcs1_content) + pkcs1_content;
  int64_t bits_content = 1 + pkcs1_len;
  int64_t bits_len = 1 + sa_cx_der_len_size(bits_content) + bits_content;
  int64_t spki_content = 15 + bits_len;
  /* der_len_bytes raises past the 0x82 form (content >= 65536);
     the interpreter catches it as 1 before writing out_len */
  if (spki_content >= 65536) { free(n_raw); free(e_raw); return 1; }
  int64_t spki_len = 1 + sa_cx_der_len_size(spki_content) + spki_content;
  unsigned char *spki = (unsigned char *)malloc((size_t)spki_len);
  if (!spki) { free(n_raw); free(e_raw); return 1; }
  unsigned char *o = spki;
  *o++ = 0x30;
  o = sa_cx_der_put_len(o, spki_content);
  memcpy(o, alg, 15);
  o += 15;
  *o++ = 0x03;
  o = sa_cx_der_put_len(o, bits_content);
  *o++ = 0;
  *o++ = 0x30;
  o = sa_cx_der_put_len(o, pkcs1_content);
  *o++ = 0x02;
  o = sa_cx_der_put_len(o, n_ic);
  if (n_ic > n_raw_len - n_skip) *o++ = 0;
  memcpy(o, n_raw + n_skip, (size_t)(n_raw_len - n_skip));
  o += n_raw_len - n_skip;
  *o++ = 0x02;
  o = sa_cx_der_put_len(o, e_ic);
  if (e_ic > e_raw_len - e_skip) *o++ = 0;
  memcpy(o, e_raw + e_skip, (size_t)(e_raw_len - e_skip));
  free(n_raw);
  free(e_raw);
  int32_t rc = sa_cx_der_write_out(out, cap, out_len, spki, spki_len);
  free(spki);
  return rc;
}
static SA_UNUSED int32_t sa_cx_der_rsa_spki_to_jwk(
    void *der, int64_t dlen, void *out, int64_t cap, void *out_len) {
  if (dlen < 0 || (dlen > 0 && !der) || !out_len) return 1;
  const unsigned char *n_mag, *e_mag;
  int64_t n_len, e_len;
  if (!sa_cx_der_rsa_public((const unsigned char *)der, dlen,
                            &n_mag, &n_len, &e_mag, &e_len)) return 1;
  int64_t json_len = 18 + sa_cx_der_b64url_enc_len(n_len) + 7
                   + sa_cx_der_b64url_enc_len(e_len) + 2;
  char *json = (char *)malloc((size_t)json_len);
  if (!json) return 1;
  char *o = json;
  memcpy(o, "{\"kty\":\"RSA\",\"n\":\"", 18);
  o += 18;
  sa_cx_der_b64url_encode(n_mag, n_len, o);
  o += sa_cx_der_b64url_enc_len(n_len);
  memcpy(o, "\",\"e\":\"", 7);
  o += 7;
  sa_cx_der_b64url_encode(e_mag, e_len, o);
  o += sa_cx_der_b64url_enc_len(e_len);
  memcpy(o, "\"}", 2);
  int32_t rc = sa_cx_der_write_out(out, cap, out_len,
                                   (const unsigned char *)json, json_len);
  free(json);
  return rc;
}
static SA_UNUSED int32_t sa_cx_der_x509_field(void *cert, int64_t clen,
                                              void *out, int64_t cap,
                                              void *out_len, int which) {
  if (clen < 0 || (clen > 0 && !cert)) return 1;
  sa_cx_der_elem subject, spki;
  if (!sa_cx_der_cert_parts((const unsigned char *)cert, clen,
                            &subject, &spki)) return 1;
  const sa_cx_der_elem *e = which == 0 ? &spki : &subject;
  return sa_cx_der_write_out(out, cap, out_len, e->full, e->flen);
}
static SA_UNUSED int32_t sa_cx_der_x509_subject_cn(void *cert, int64_t clen,
                                                   void *out, int64_t cap,
                                                   void *out_len) {
  static const unsigned char oid_cn[] = { 0x55, 0x04, 0x03 };
  if (clen < 0 || (clen > 0 && !cert)) return 1;
  sa_cx_der_elem subject, spki;
  if (!sa_cx_der_cert_parts((const unsigned char *)cert, clen,
                            &subject, &spki)) return 1;
  int64_t pos = 0;
  while (pos < subject.clen) {
    sa_cx_der_elem rdn;
    if (!sa_cx_der_read(subject.content, subject.clen, &pos, &rdn))
      return 1;
    if (rdn.tag != 0x31) return 1;
    int64_t p2 = 0;
    while (p2 < rdn.clen) {
      sa_cx_der_elem atv, kids[2];
      int cnt;
      if (!sa_cx_der_read(rdn.content, rdn.clen, &p2, &atv)) return 1;
      if (!sa_cx_der_children(&atv, kids, 2, &cnt) || cnt < 2) return 1;
      if (sa_cx_der_oid_is(&kids[0], oid_cn, 3)) {
        int t = kids[1].tag;
        if (t == 0x0c || t == 0x13 || t == 0x16 || t == 0x14)
          return sa_cx_der_write_out(out, cap, out_len,
                                     kids[1].content, kids[1].clen);
        return 1;
      }
    }
  }
  if (!out_len) return 1;
  *(uint64_t *)out_len = 0;
  return 3;
}
static SA_UNUSED int32_t sa_cx_der_x509_public_key(
    void *cert, int64_t clen, void *out, int64_t cap, void *out_len,
    void *out_algo) {
  static const unsigned char oid_rsa[] =
    { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01 };
  static const unsigned char oid_ec[] =
    { 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01 };
  static const unsigned char oid_ed[] = { 0x2b, 0x65, 0x70 };
  static const unsigned char oid_pss[] =
    { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x0a };
  if (!out_algo) return 1;
  if (clen < 0 || (clen > 0 && !cert)) return 1;
  sa_cx_der_elem subject, spki, kids[2], alg_kids[1];
  int cnt, acnt;
  if (!sa_cx_der_cert_parts((const unsigned char *)cert, clen,
                            &subject, &spki)) return 1;
  if (!sa_cx_der_children(&spki, kids, 2, &cnt) || cnt < 2) return 1;
  if (!sa_cx_der_children(&kids[0], alg_kids, 1, &acnt) || acnt < 1)
    return 1;
  int algo = sa_cx_der_oid_is(&alg_kids[0], oid_rsa, 9) ? 1
           : sa_cx_der_oid_is(&alg_kids[0], oid_ec, 7) ? 2
           : sa_cx_der_oid_is(&alg_kids[0], oid_ed, 3) ? 3
           : sa_cx_der_oid_is(&alg_kids[0], oid_pss, 9) ? 4 : 0;
  if (algo == 0) return 1;
  if (kids[1].tag != 0x03 || kids[1].clen == 0 || kids[1].content[0] != 0)
    return 1;
  *(uint32_t *)out_algo = (uint32_t)algo;
  return sa_cx_der_write_out(out, cap, out_len,
                             kids[1].content + 1, kids[1].clen - 1);
}
|};
  if rsa_present then emit {|/* B-class RSA PKCS1 core helpers (muse 60335, order 5):
   sa_rsa_pkcs1_verify/sign mirrored from lib/interp.ml byte for
   byte (SPKI/PKCS#1 public and PKCS#8/PKCS#1 private DER via the
   sa_cx_der_* block, EMSA-PKCS1-v1_5 with SHA-256/384/512
   prefixes, schoolbook 30-bit-limb bignum modexp -- sign is raw
   modexp with no CRT and no blinding, exactly as the
   interpreter; modulus byte length k must satisfy
   prefix+digest+11 <= k <= 512).  No table, no dependency
   beyond libc. */
static SA_UNUSED int sa_cx_der_rsa_private(const unsigned char *der,
                                           int64_t n,
                                           const unsigned char **out_n,
                                           int64_t *out_nlen,
                                           const unsigned char **out_d,
                                           int64_t *out_dlen) {
  static const unsigned char oid_rsa[] =
    { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01 };
  sa_cx_der_elem outer, kids[4];
  int cnt;
  if (!sa_cx_der_top(der, n, 0x30, &outer)) return 0;
  if (!sa_cx_der_children(&outer, kids, 4, &cnt) || cnt < 2) return 0;
  if (kids[1].tag == 0x30) {
    sa_cx_der_elem alg_kids[1];
    int acnt;
    if (cnt < 3) return 0;
    if (!sa_cx_der_children(&kids[1], alg_kids, 1, &acnt) || acnt < 1)
      return 0;
    if (!sa_cx_der_oid_is(&alg_kids[0], oid_rsa, 9)) return 0;
    if (kids[2].tag != 0x04) return 0;
    return sa_cx_der_rsa_private(kids[2].content, kids[2].clen,
                                  out_n, out_nlen, out_d, out_dlen);
  }
  if (cnt < 4) return 0;
  return sa_cx_der_int_mag(&kids[1], out_n, out_nlen)
         && sa_cx_der_int_mag(&kids[3], out_d, out_dlen);
}
/* bn_* mirror: 30-bit limbs, little endian; k <= 512 gives at
   most ((512*8+29)/30+1) = 138 limbs. */
#define SA_CX_BN_LIMBS 138
static SA_UNUSED int sa_cx_bn_limbs(int64_t nbytes) {
  return (int)((nbytes * 8 + 29) / 30 + 1);
}
static SA_UNUSED void sa_cx_bn_of_bytes(const unsigned char *bytes,
                                        int64_t n, uint32_t *limbs,
                                        int l) {
  int64_t i;
  int j;
  for (j = 0; j < l; j++) limbs[j] = 0;
  for (i = 0; i < n; i++) {
    uint32_t byte = bytes[n - 1 - i];
    int64_t bit = i * 8;
    int limb = (int)(bit / 30);
    int off = (int)(bit % 30);
    limbs[limb] |= (byte << off) & 0x3fffffffU;
    if (off > 22) limbs[limb + 1] |= byte >> (30 - off);
  }
}
static SA_UNUSED void sa_cx_bn_to_bytes(const uint32_t *limbs, int l,
                                        unsigned char *out, int64_t k) {
  int64_t i;
  for (i = 0; i < k; i++) {
    int64_t bit = i * 8;
    int limb = (int)(bit / 30);
    int off = (int)(bit % 30);
    uint32_t lo = limb < l ? limbs[limb] >> off : 0;
    uint32_t hi = (off > 0 && limb + 1 < l)
                    ? limbs[limb + 1] << (30 - off) : 0;
    out[k - 1 - i] = (unsigned char)((lo | hi) & 0xffU);
  }
}
static SA_UNUSED int sa_cx_bn_cmp(const uint32_t *a, int la,
                                  const uint32_t *b, int lb) {
  int i = (la > lb ? la : lb) - 1;
  for (; i >= 0; i--) {
    uint32_t av = i < la ? a[i] : 0;
    uint32_t bv = i < lb ? b[i] : 0;
    if (av != bv) return av < bv ? -1 : 1;
  }
  return 0;
}
static SA_UNUSED void sa_cx_bn_sub_inplace(uint32_t *a, int la,
                                           const uint32_t *b, int lb) {
  int64_t borrow = 0;
  int i;
  for (i = 0; i < la; i++) {
    int64_t bv = i < lb ? (int64_t)b[i] : 0;
    int64_t v = (int64_t)a[i] - bv - borrow;
    if (v < 0) { a[i] = (uint32_t)(v + 0x40000000LL); borrow = 1; }
    else { a[i] = (uint32_t)v; borrow = 0; }
  }
}
/* (a * b) mod n, all same limb length l as n (a, b < n):
   schoolbook product then bitwise long division, as interp. */
static SA_UNUSED void sa_cx_bn_mulmod(const uint32_t *a,
                                      const uint32_t *b,
                                      const uint32_t *n, int l,
                                      uint32_t *out) {
  uint32_t prod[2 * SA_CX_BN_LIMBS];
  uint32_t rem[SA_CX_BN_LIMBS + 1];
  int i, j, bit;
  for (i = 0; i < 2 * l; i++) prod[i] = 0;
  for (i = 0; i < l; i++) {
    if (a[i] != 0) {
      uint64_t carry = 0;
      for (j = 0; j < l; j++) {
        int idx = i + j;
        uint64_t cur = (uint64_t)a[i] * (uint64_t)b[j]
                       + (uint64_t)prod[idx] + carry;
        prod[idx] = (uint32_t)(cur & 0x3fffffffULL);
        carry = cur >> 30;
      }
      {
        int idx = i + l;
        uint64_t cur = (uint64_t)prod[idx] + carry;
        prod[idx] = (uint32_t)(cur & 0x3fffffffULL);
        if (idx + 1 < 2 * l)
          prod[idx + 1] += (uint32_t)(cur >> 30);
      }
    }
  }
  for (i = 0; i <= l; i++) rem[i] = 0;
  for (bit = 2 * l * 30 - 1; bit >= 0; bit--) {
    uint32_t carry = 0;
    int limb, off;
    for (i = 0; i <= l; i++) {
      uint32_t v = (rem[i] << 1) | carry;
      rem[i] = v & 0x3fffffffU;
      carry = v >> 30;
    }
    limb = bit / 30;
    off = bit % 30;
    if ((prod[limb] >> off) & 1U) rem[0] |= 1U;
    if (sa_cx_bn_cmp(rem, l + 1, n, l) >= 0)
      sa_cx_bn_sub_inplace(rem, l + 1, n, l);
  }
  for (i = 0; i < l; i++) out[i] = rem[i];
}
/* base^exp mod n; exp big-endian bytes, base < n.  The result
   starts at 1 and squaring only starts after the first set
   exponent bit, so exp 0 (or empty) yields 1, as interp. */
static SA_UNUSED void sa_cx_bn_modexp(const uint32_t *base,
                                      const unsigned char *exp,
                                      int64_t exp_len,
                                      const uint32_t *n, int l,
                                      uint32_t *out) {
  uint32_t result[SA_CX_BN_LIMBS];
  uint32_t tmp[SA_CX_BN_LIMBS];
  int started = 0;
  int64_t i;
  int bit, j;
  for (j = 0; j < l; j++) result[j] = 0;
  result[0] = 1;
  for (i = 0; i < exp_len; i++) {
    unsigned char byte = exp[i];
    for (bit = 7; bit >= 0; bit--) {
      if (started) {
        sa_cx_bn_mulmod(result, result, n, l, tmp);
        for (j = 0; j < l; j++) result[j] = tmp[j];
      }
      if ((byte >> bit) & 1) {
        started = 1;
        sa_cx_bn_mulmod(result, base, n, l, tmp);
        for (j = 0; j < l; j++) result[j] = tmp[j];
      }
    }
  }
  for (j = 0; j < l; j++) out[j] = result[j];
}
static SA_UNUSED const unsigned char *sa_cx_rsa_prefix(int64_t hash_alg,
                                                       int64_t *want_dlen) {
  static const unsigned char p256[] = {
    0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01,
    0x65, 0x03, 0x04, 0x02, 0x01, 0x05, 0x00, 0x04, 0x20 };
  static const unsigned char p384[] = {
    0x30, 0x41, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01,
    0x65, 0x03, 0x04, 0x02, 0x02, 0x05, 0x00, 0x04, 0x30 };
  static const unsigned char p512[] = {
    0x30, 0x51, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01,
    0x65, 0x03, 0x04, 0x02, 0x03, 0x05, 0x00, 0x04, 0x40 };
  if (hash_alg == 0) { *want_dlen = 32; return p256; }
  if (hash_alg == 1) { *want_dlen = 48; return p384; }
  if (hash_alg == 2) { *want_dlen = 64; return p512; }
  return (const unsigned char *)0;
}
static SA_UNUSED void sa_cx_rsa_emsa(unsigned char *em, int64_t k,
                                     const unsigned char *prefix,
                                     const unsigned char *digest,
                                     int64_t dlen) {
  int64_t t_len = 19 + dlen;
  int64_t i;
  for (i = 0; i < k; i++) em[i] = 0xff;
  em[0] = 0;
  em[1] = 1;
  em[k - t_len - 1] = 0;
  memcpy(em + (k - t_len), prefix, 19);
  memcpy(em + (k - dlen), digest, (size_t)dlen);
}
static SA_UNUSED int32_t sa_cx_rsa_pkcs1_verify(
    void *key, int64_t klen, int64_t hash_alg, void *digest,
    int64_t dlen, void *sig, int64_t slen, void *out_valid) {
  const unsigned char *prefix;
  const unsigned char *n_bytes, *e_bytes;
  int64_t want_dlen, nlen, elen, k;
  uint32_t n[SA_CX_BN_LIMBS], s[SA_CX_BN_LIMBS], m[SA_CX_BN_LIMBS];
  unsigned char em[512], expect[512];
  int l;
  if (!out_valid) return 1;
  *(uint32_t *)out_valid = 0;
  if (klen < 0 || dlen < 0 || slen < 0
      || (klen > 0 && !key) || (dlen > 0 && !digest)
      || (slen > 0 && !sig))
    return 1;
  prefix = sa_cx_rsa_prefix(hash_alg, &want_dlen);
  if (!prefix) return 1;
  if (dlen != want_dlen) return 1;
  if (!sa_cx_der_rsa_public((const unsigned char *)key, klen,
                            &n_bytes, &nlen, &e_bytes, &elen))
    return 1;
  k = nlen;
  if (k < 19 + want_dlen + 11 || k > 512) return 1;
  if (slen != k) return 0;
  l = sa_cx_bn_limbs(k);
  sa_cx_bn_of_bytes(n_bytes, k, n, l);
  sa_cx_bn_of_bytes((const unsigned char *)sig, k, s, l);
  if (sa_cx_bn_cmp(s, l, n, l) >= 0) return 0;
  sa_cx_bn_modexp(s, e_bytes, elen, n, l, m);
  sa_cx_bn_to_bytes(m, l, em, k);
  sa_cx_rsa_emsa(expect, k, prefix, (const unsigned char *)digest,
                 dlen);
  if (memcmp(em, expect, (size_t)k) == 0)
    *(uint32_t *)out_valid = 1;
  return 0;
}
static SA_UNUSED int32_t sa_cx_rsa_pkcs1_sign(
    void *key, int64_t klen, int64_t hash_alg, void *digest,
    int64_t dlen, void *out, int64_t cap, void *out_len) {
  const unsigned char *prefix;
  const unsigned char *n_bytes, *d_bytes;
  int64_t want_dlen, nlen, d_exp_len, k;
  uint32_t n[SA_CX_BN_LIMBS], m[SA_CX_BN_LIMBS], s[SA_CX_BN_LIMBS];
  unsigned char em[512], sig_bytes[512];
  int l;
  if (klen < 0 || dlen < 0 || (klen > 0 && !key)
      || (dlen > 0 && !digest) || !out_len)
    return 1;
  prefix = sa_cx_rsa_prefix(hash_alg, &want_dlen);
  if (!prefix) return 1;
  if (dlen != want_dlen) return 1;
  if (!sa_cx_der_rsa_private((const unsigned char *)key, klen,
                             &n_bytes, &nlen, &d_bytes, &d_exp_len))
    return 1;
  k = nlen;
  if (k < 19 + want_dlen + 11 || k > 512) return 1;
  sa_cx_rsa_emsa(em, k, prefix, (const unsigned char *)digest, dlen);
  l = sa_cx_bn_limbs(k);
  sa_cx_bn_of_bytes(n_bytes, k, n, l);
  sa_cx_bn_of_bytes(em, k, m, l);
  sa_cx_bn_modexp(m, d_bytes, d_exp_len, n, l, s);
  sa_cx_bn_to_bytes(s, l, sig_bytes, k);
  *(uint64_t *)out_len = (uint64_t)k;
  if (k > cap) return 9;
  if (!out) return 1;
  memcpy(out, sig_bytes, (size_t)k);
  return 0;
}
|};
  let bcrypt_present =
    List.exists (fun s -> List.mem s.fname bcrypt_externs) externs
  in
  if bcrypt_present then emit {|/* B-class bcrypt core helpers (muse 60335, order 6): the two
   sa_bcrypt_* names mirrored from lib/bcrypt.ml via
   lib/interp.ml byte for byte (EksBlowfish over the pi-digit
   P-array/S-boxes, bcrypt base64, $2a$/$2b$/$2y$ identical,
   $2x$ sign-extension emulation for key bytes >= 0x80,
   password key material stops at the first NUL and includes
   the terminator, cost 4..31 masked to u32, hash salt read
   from /dev/urandom with status 6 when unavailable, stored
   hash length/prefix invalid returns 1 while a 60-char
   "$2..." hash libcrypt cannot process matches nothing).
   No dependency beyond libc stdio/stdlib/string. */
static SA_UNUSED const uint32_t sa_cx_bcrypt_pi[1042] = {
  0x243f6a88u, 0x85a308d3u, 0x13198a2eu, 0x03707344u, 0xa4093822u, 0x299f31d0u,
  0x082efa98u, 0xec4e6c89u, 0x452821e6u, 0x38d01377u, 0xbe5466cfu, 0x34e90c6cu,
  0xc0ac29b7u, 0xc97c50ddu, 0x3f84d5b5u, 0xb5470917u, 0x9216d5d9u, 0x8979fb1bu,
  0xd1310ba6u, 0x98dfb5acu, 0x2ffd72dbu, 0xd01adfb7u, 0xb8e1afedu, 0x6a267e96u,
  0xba7c9045u, 0xf12c7f99u, 0x24a19947u, 0xb3916cf7u, 0x0801f2e2u, 0x858efc16u,
  0x636920d8u, 0x71574e69u, 0xa458fea3u, 0xf4933d7eu, 0x0d95748fu, 0x728eb658u,
  0x718bcd58u, 0x82154aeeu, 0x7b54a41du, 0xc25a59b5u, 0x9c30d539u, 0x2af26013u,
  0xc5d1b023u, 0x286085f0u, 0xca417918u, 0xb8db38efu, 0x8e79dcb0u, 0x603a180eu,
  0x6c9e0e8bu, 0xb01e8a3eu, 0xd71577c1u, 0xbd314b27u, 0x78af2fdau, 0x55605c60u,
  0xe65525f3u, 0xaa55ab94u, 0x57489862u, 0x63e81440u, 0x55ca396au, 0x2aab10b6u,
  0xb4cc5c34u, 0x1141e8ceu, 0xa15486afu, 0x7c72e993u, 0xb3ee1411u, 0x636fbc2au,
  0x2ba9c55du, 0x741831f6u, 0xce5c3e16u, 0x9b87931eu, 0xafd6ba33u, 0x6c24cf5cu,
  0x7a325381u, 0x28958677u, 0x3b8f4898u, 0x6b4bb9afu, 0xc4bfe81bu, 0x66282193u,
  0x61d809ccu, 0xfb21a991u, 0x487cac60u, 0x5dec8032u, 0xef845d5du, 0xe98575b1u,
  0xdc262302u, 0xeb651b88u, 0x23893e81u, 0xd396acc5u, 0x0f6d6ff3u, 0x83f44239u,
  0x2e0b4482u, 0xa4842004u, 0x69c8f04au, 0x9e1f9b5eu, 0x21c66842u, 0xf6e96c9au,
  0x670c9c61u, 0xabd388f0u, 0x6a51a0d2u, 0xd8542f68u, 0x960fa728u, 0xab5133a3u,
  0x6eef0b6cu, 0x137a3be4u, 0xba3bf050u, 0x7efb2a98u, 0xa1f1651du, 0x39af0176u,
  0x66ca593eu, 0x82430e88u, 0x8cee8619u, 0x456f9fb4u, 0x7d84a5c3u, 0x3b8b5ebeu,
  0xe06f75d8u, 0x85c12073u, 0x401a449fu, 0x56c16aa6u, 0x4ed3aa62u, 0x363f7706u,
  0x1bfedf72u, 0x429b023du, 0x37d0d724u, 0xd00a1248u, 0xdb0fead3u, 0x49f1c09bu,
  0x075372c9u, 0x80991b7bu, 0x25d479d8u, 0xf6e8def7u, 0xe3fe501au, 0xb6794c3bu,
  0x976ce0bdu, 0x04c006bau, 0xc1a94fb6u, 0x409f60c4u, 0x5e5c9ec2u, 0x196a2463u,
  0x68fb6fafu, 0x3e6c53b5u, 0x1339b2ebu, 0x3b52ec6fu, 0x6dfc511fu, 0x9b30952cu,
  0xcc814544u, 0xaf5ebd09u, 0xbee3d004u, 0xde334afdu, 0x660f2807u, 0x192e4bb3u,
  0xc0cba857u, 0x45c8740fu, 0xd20b5f39u, 0xb9d3fbdbu, 0x5579c0bdu, 0x1a60320au,
  0xd6a100c6u, 0x402c7279u, 0x679f25feu, 0xfb1fa3ccu, 0x8ea5e9f8u, 0xdb3222f8u,
  0x3c7516dfu, 0xfd616b15u, 0x2f501ec8u, 0xad0552abu, 0x323db5fau, 0xfd238760u,
  0x53317b48u, 0x3e00df82u, 0x9e5c57bbu, 0xca6f8ca0u, 0x1a87562eu, 0xdf1769dbu,
  0xd542a8f6u, 0x287effc3u, 0xac6732c6u, 0x8c4f5573u, 0x695b27b0u, 0xbbca58c8u,
  0xe1ffa35du, 0xb8f011a0u, 0x10fa3d98u, 0xfd2183b8u, 0x4afcb56cu, 0x2dd1d35bu,
  0x9a53e479u, 0xb6f84565u, 0xd28e49bcu, 0x4bfb9790u, 0xe1ddf2dau, 0xa4cb7e33u,
  0x62fb1341u, 0xcee4c6e8u, 0xef20cadau, 0x36774c01u, 0xd07e9efeu, 0x2bf11fb4u,
  0x95dbda4du, 0xae909198u, 0xeaad8e71u, 0x6b93d5a0u, 0xd08ed1d0u, 0xafc725e0u,
  0x8e3c5b2fu, 0x8e7594b7u, 0x8ff6e2fbu, 0xf2122b64u, 0x8888b812u, 0x900df01cu,
  0x4fad5ea0u, 0x688fc31cu, 0xd1cff191u, 0xb3a8c1adu, 0x2f2f2218u, 0xbe0e1777u,
  0xea752dfeu, 0x8b021fa1u, 0xe5a0cc0fu, 0xb56f74e8u, 0x18acf3d6u, 0xce89e299u,
  0xb4a84fe0u, 0xfd13e0b7u, 0x7cc43b81u, 0xd2ada8d9u, 0x165fa266u, 0x80957705u,
  0x93cc7314u, 0x211a1477u, 0xe6ad2065u, 0x77b5fa86u, 0xc75442f5u, 0xfb9d35cfu,
  0xebcdaf0cu, 0x7b3e89a0u, 0xd6411bd3u, 0xae1e7e49u, 0x00250e2du, 0x2071b35eu,
  0x226800bbu, 0x57b8e0afu, 0x2464369bu, 0xf009b91eu, 0x5563911du, 0x59dfa6aau,
  0x78c14389u, 0xd95a537fu, 0x207d5ba2u, 0x02e5b9c5u, 0x83260376u, 0x6295cfa9u,
  0x11c81968u, 0x4e734a41u, 0xb3472dcau, 0x7b14a94au, 0x1b510052u, 0x9a532915u,
  0xd60f573fu, 0xbc9bc6e4u, 0x2b60a476u, 0x81e67400u, 0x08ba6fb5u, 0x571be91fu,
  0xf296ec6bu, 0x2a0dd915u, 0xb6636521u, 0xe7b9f9b6u, 0xff34052eu, 0xc5855664u,
  0x53b02d5du, 0xa99f8fa1u, 0x08ba4799u, 0x6e85076au, 0x4b7a70e9u, 0xb5b32944u,
  0xdb75092eu, 0xc4192623u, 0xad6ea6b0u, 0x49a7df7du, 0x9cee60b8u, 0x8fedb266u,
  0xecaa8c71u, 0x699a17ffu, 0x5664526cu, 0xc2b19ee1u, 0x193602a5u, 0x75094c29u,
  0xa0591340u, 0xe4183a3eu, 0x3f54989au, 0x5b429d65u, 0x6b8fe4d6u, 0x99f73fd6u,
  0xa1d29c07u, 0xefe830f5u, 0x4d2d38e6u, 0xf0255dc1u, 0x4cdd2086u, 0x8470eb26u,
  0x6382e9c6u, 0x021ecc5eu, 0x09686b3fu, 0x3ebaefc9u, 0x3c971814u, 0x6b6a70a1u,
  0x687f3584u, 0x52a0e286u, 0xb79c5305u, 0xaa500737u, 0x3e07841cu, 0x7fdeae5cu,
  0x8e7d44ecu, 0x5716f2b8u, 0xb03ada37u, 0xf0500c0du, 0xf01c1f04u, 0x0200b3ffu,
  0xae0cf51au, 0x3cb574b2u, 0x25837a58u, 0xdc0921bdu, 0xd19113f9u, 0x7ca92ff6u,
  0x94324773u, 0x22f54701u, 0x3ae5e581u, 0x37c2dadcu, 0xc8b57634u, 0x9af3dda7u,
  0xa9446146u, 0x0fd0030eu, 0xecc8c73eu, 0xa4751e41u, 0xe238cd99u, 0x3bea0e2fu,
  0x3280bba1u, 0x183eb331u, 0x4e548b38u, 0x4f6db908u, 0x6f420d03u, 0xf60a04bfu,
  0x2cb81290u, 0x24977c79u, 0x5679b072u, 0xbcaf89afu, 0xde9a771fu, 0xd9930810u,
  0xb38bae12u, 0xdccf3f2eu, 0x5512721fu, 0x2e6b7124u, 0x501adde6u, 0x9f84cd87u,
  0x7a584718u, 0x7408da17u, 0xbc9f9abcu, 0xe94b7d8cu, 0xec7aec3au, 0xdb851dfau,
  0x63094366u, 0xc464c3d2u, 0xef1c1847u, 0x3215d908u, 0xdd433b37u, 0x24c2ba16u,
  0x12a14d43u, 0x2a65c451u, 0x50940002u, 0x133ae4ddu, 0x71dff89eu, 0x10314e55u,
  0x81ac77d6u, 0x5f11199bu, 0x043556f1u, 0xd7a3c76bu, 0x3c11183bu, 0x5924a509u,
  0xf28fe6edu, 0x97f1fbfau, 0x9ebabf2cu, 0x1e153c6eu, 0x86e34570u, 0xeae96fb1u,
  0x860e5e0au, 0x5a3e2ab3u, 0x771fe71cu, 0x4e3d06fau, 0x2965dcb9u, 0x99e71d0fu,
  0x803e89d6u, 0x5266c825u, 0x2e4cc978u, 0x9c10b36au, 0xc6150ebau, 0x94e2ea78u,
  0xa5fc3c53u, 0x1e0a2df4u, 0xf2f74ea7u, 0x361d2b3du, 0x1939260fu, 0x19c27960u,
  0x5223a708u, 0xf71312b6u, 0xebadfe6eu, 0xeac31f66u, 0xe3bc4595u, 0xa67bc883u,
  0xb17f37d1u, 0x018cff28u, 0xc332ddefu, 0xbe6c5aa5u, 0x65582185u, 0x68ab9802u,
  0xeecea50fu, 0xdb2f953bu, 0x2aef7dadu, 0x5b6e2f84u, 0x1521b628u, 0x29076170u,
  0xecdd4775u, 0x619f1510u, 0x13cca830u, 0xeb61bd96u, 0x0334fe1eu, 0xaa0363cfu,
  0xb5735c90u, 0x4c70a239u, 0xd59e9e0bu, 0xcbaade14u, 0xeecc86bcu, 0x60622ca7u,
  0x9cab5cabu, 0xb2f3846eu, 0x648b1eafu, 0x19bdf0cau, 0xa02369b9u, 0x655abb50u,
  0x40685a32u, 0x3c2ab4b3u, 0x319ee9d5u, 0xc021b8f7u, 0x9b540b19u, 0x875fa099u,
  0x95f7997eu, 0x623d7da8u, 0xf837889au, 0x97e32d77u, 0x11ed935fu, 0x16681281u,
  0x0e358829u, 0xc7e61fd6u, 0x96dedfa1u, 0x7858ba99u, 0x57f584a5u, 0x1b227263u,
  0x9b83c3ffu, 0x1ac24696u, 0xcdb30aebu, 0x532e3054u, 0x8fd948e4u, 0x6dbc3128u,
  0x58ebf2efu, 0x34c6ffeau, 0xfe28ed61u, 0xee7c3c73u, 0x5d4a14d9u, 0xe864b7e3u,
  0x42105d14u, 0x203e13e0u, 0x45eee2b6u, 0xa3aaabeau, 0xdb6c4f15u, 0xfacb4fd0u,
  0xc742f442u, 0xef6abbb5u, 0x654f3b1du, 0x41cd2105u, 0xd81e799eu, 0x86854dc7u,
  0xe44b476au, 0x3d816250u, 0xcf62a1f2u, 0x5b8d2646u, 0xfc8883a0u, 0xc1c7b6a3u,
  0x7f1524c3u, 0x69cb7492u, 0x47848a0bu, 0x5692b285u, 0x095bbf00u, 0xad19489du,
  0x1462b174u, 0x23820e00u, 0x58428d2au, 0x0c55f5eau, 0x1dadf43eu, 0x233f7061u,
  0x3372f092u, 0x8d937e41u, 0xd65fecf1u, 0x6c223bdbu, 0x7cde3759u, 0xcbee7460u,
  0x4085f2a7u, 0xce77326eu, 0xa6078084u, 0x19f8509eu, 0xe8efd855u, 0x61d99735u,
  0xa969a7aau, 0xc50c06c2u, 0x5a04abfcu, 0x800bcadcu, 0x9e447a2eu, 0xc3453484u,
  0xfdd56705u, 0x0e1e9ec9u, 0xdb73dbd3u, 0x105588cdu, 0x675fda79u, 0xe3674340u,
  0xc5c43465u, 0x713e38d8u, 0x3d28f89eu, 0xf16dff20u, 0x153e21e7u, 0x8fb03d4au,
  0xe6e39f2bu, 0xdb83adf7u, 0xe93d5a68u, 0x948140f7u, 0xf64c261cu, 0x94692934u,
  0x411520f7u, 0x7602d4f7u, 0xbcf46b2eu, 0xd4a20068u, 0xd4082471u, 0x3320f46au,
  0x43b7d4b7u, 0x500061afu, 0x1e39f62eu, 0x97244546u, 0x14214f74u, 0xbf8b8840u,
  0x4d95fc1du, 0x96b591afu, 0x70f4ddd3u, 0x66a02f45u, 0xbfbc09ecu, 0x03bd9785u,
  0x7fac6dd0u, 0x31cb8504u, 0x96eb27b3u, 0x55fd3941u, 0xda2547e6u, 0xabca0a9au,
  0x28507825u, 0x530429f4u, 0x0a2c86dau, 0xe9b66dfbu, 0x68dc1462u, 0xd7486900u,
  0x680ec0a4u, 0x27a18deeu, 0x4f3ffea2u, 0xe887ad8cu, 0xb58ce006u, 0x7af4d6b6u,
  0xaace1e7cu, 0xd3375fecu, 0xce78a399u, 0x406b2a42u, 0x20fe9e35u, 0xd9f385b9u,
  0xee39d7abu, 0x3b124e8bu, 0x1dc9faf7u, 0x4b6d1856u, 0x26a36631u, 0xeae397b2u,
  0x3a6efa74u, 0xdd5b4332u, 0x6841e7f7u, 0xca7820fbu, 0xfb0af54eu, 0xd8feb397u,
  0x454056acu, 0xba489527u, 0x55533a3au, 0x20838d87u, 0xfe6ba9b7u, 0xd096954bu,
  0x55a867bcu, 0xa1159a58u, 0xcca92963u, 0x99e1db33u, 0xa62a4a56u, 0x3f3125f9u,
  0x5ef47e1cu, 0x9029317cu, 0xfdf8e802u, 0x04272f70u, 0x80bb155cu, 0x05282ce3u,
  0x95c11548u, 0xe4c66d22u, 0x48c1133fu, 0xc70f86dcu, 0x07f9c9eeu, 0x41041f0fu,
  0x404779a4u, 0x5d886e17u, 0x325f51ebu, 0xd59bc0d1u, 0xf2bcc18fu, 0x41113564u,
  0x257b7834u, 0x602a9c60u, 0xdff8e8a3u, 0x1f636c1bu, 0x0e12b4c2u, 0x02e1329eu,
  0xaf664fd1u, 0xcad18115u, 0x6b2395e0u, 0x333e92e1u, 0x3b240b62u, 0xeebeb922u,
  0x85b2a20eu, 0xe6ba0d99u, 0xde720c8cu, 0x2da2f728u, 0xd0127845u, 0x95b794fdu,
  0x647d0862u, 0xe7ccf5f0u, 0x5449a36fu, 0x877d48fau, 0xc39dfd27u, 0xf33e8d1eu,
  0x0a476341u, 0x992eff74u, 0x3a6f6eabu, 0xf4f8fd37u, 0xa812dc60u, 0xa1ebddf8u,
  0x991be14cu, 0xdb6e6b0du, 0xc67b5510u, 0x6d672c37u, 0x2765d43bu, 0xdcd0e804u,
  0xf1290dc7u, 0xcc00ffa3u, 0xb5390f92u, 0x690fed0bu, 0x667b9ffbu, 0xcedb7d9cu,
  0xa091cf0bu, 0xd9155ea3u, 0xbb132f88u, 0x515bad24u, 0x7b9479bfu, 0x763bd6ebu,
  0x37392eb3u, 0xcc115979u, 0x8026e297u, 0xf42e312du, 0x6842ada7u, 0xc66a2b3bu,
  0x12754cccu, 0x782ef11cu, 0x6a124237u, 0xb79251e7u, 0x06a1bbe6u, 0x4bfb6350u,
  0x1a6b1018u, 0x11caedfau, 0x3d25bdd8u, 0xe2e1c3c9u, 0x44421659u, 0x0a121386u,
  0xd90cec6eu, 0xd5abea2au, 0x64af674eu, 0xda86a85fu, 0xbebfe988u, 0x64e4c3feu,
  0x9dbc8057u, 0xf0f7c086u, 0x60787bf8u, 0x6003604du, 0xd1fd8346u, 0xf6381fb0u,
  0x7745ae04u, 0xd736fcccu, 0x83426b33u, 0xf01eab71u, 0xb0804187u, 0x3c005e5fu,
  0x77a057beu, 0xbde8ae24u, 0x55464299u, 0xbf582e61u, 0x4e58f48fu, 0xf2ddfda2u,
  0xf474ef38u, 0x8789bdc2u, 0x5366f9c3u, 0xc8b38e74u, 0xb475f255u, 0x46fcd9b9u,
  0x7aeb2661u, 0x8b1ddf84u, 0x846a0e79u, 0x915f95e2u, 0x466e598eu, 0x20b45770u,
  0x8cd55591u, 0xc902de4cu, 0xb90bace1u, 0xbb8205d0u, 0x11a86248u, 0x7574a99eu,
  0xb77f19b6u, 0xe0a9dc09u, 0x662d09a1u, 0xc4324633u, 0xe85a1f02u, 0x09f0be8cu,
  0x4a99a025u, 0x1d6efe10u, 0x1ab93d1du, 0x0ba5a4dfu, 0xa186f20fu, 0x2868f169u,
  0xdcb7da83u, 0x573906feu, 0xa1e2ce9bu, 0x4fcd7f52u, 0x50115e01u, 0xa70683fau,
  0xa002b5c4u, 0x0de6d027u, 0x9af88c27u, 0x773f8641u, 0xc3604c06u, 0x61a806b5u,
  0xf0177a28u, 0xc0f586e0u, 0x006058aau, 0x30dc7d62u, 0x11e69ed7u, 0x2338ea63u,
  0x53c2dd94u, 0xc2c21634u, 0xbbcbee56u, 0x90bcb6deu, 0xebfc7da1u, 0xce591d76u,
  0x6f05e409u, 0x4b7c0188u, 0x39720a3du, 0x7c927c24u, 0x86e3725fu, 0x724d9db9u,
  0x1ac15bb4u, 0xd39eb8fcu, 0xed545578u, 0x08fca5b5u, 0xd83d7cd3u, 0x4dad0fc4u,
  0x1e50ef5eu, 0xb161e6f8u, 0xa28514d9u, 0x6c51133cu, 0x6fd5c7e7u, 0x56e14ec4u,
  0x362abfceu, 0xddc6c837u, 0xd79a3234u, 0x92638212u, 0x670efa8eu, 0x406000e0u,
  0x3a39ce37u, 0xd3faf5cfu, 0xabc27737u, 0x5ac52d1bu, 0x5cb0679eu, 0x4fa33742u,
  0xd3822740u, 0x99bc9bbeu, 0xd5118e9du, 0xbf0f7315u, 0xd62d1c7eu, 0xc700c47bu,
  0xb78c1b6bu, 0x21a19045u, 0xb26eb1beu, 0x6a366eb4u, 0x5748ab2fu, 0xbc946e79u,
  0xc6a376d2u, 0x6549c2c8u, 0x530ff8eeu, 0x468dde7du, 0xd5730a1du, 0x4cd04dc6u,
  0x2939bbdbu, 0xa9ba4650u, 0xac9526e8u, 0xbe5ee304u, 0xa1fad5f0u, 0x6a2d519au,
  0x63ef8ce2u, 0x9a86ee22u, 0xc089c2b8u, 0x43242ef6u, 0xa51e03aau, 0x9cf2d0a4u,
  0x83c061bau, 0x9be96a4du, 0x8fe51550u, 0xba645bd6u, 0x2826a2f9u, 0xa73a3ae1u,
  0x4ba99586u, 0xef5562e9u, 0xc72fefd3u, 0xf752f7dau, 0x3f046f69u, 0x77fa0a59u,
  0x80e4a915u, 0x87b08601u, 0x9b09e6adu, 0x3b3ee593u, 0xe990fd5au, 0x9e34d797u,
  0x2cf0b7d9u, 0x022b8b51u, 0x96d5ac3au, 0x017da67du, 0xd1cf3ed6u, 0x7c7d2d28u,
  0x1f9f25cfu, 0xadf2b89bu, 0x5ad6b472u, 0x5a88f54cu, 0xe029ac71u, 0xe019a5e6u,
  0x47b0acfdu, 0xed93fa9bu, 0xe8d3c48du, 0x283b57ccu, 0xf8d56629u, 0x79132e28u,
  0x785f0191u, 0xed756055u, 0xf7960e44u, 0xe3d35e8cu, 0x15056dd4u, 0x88f46dbau,
  0x03a16125u, 0x0564f0bdu, 0xc3eb9e15u, 0x3c9057a2u, 0x97271aecu, 0xa93a072au,
  0x1b3f6d9bu, 0x1e6321f5u, 0xf59c66fbu, 0x26dcf319u, 0x7533d928u, 0xb155fdf5u,
  0x03563482u, 0x8aba3cbbu, 0x28517711u, 0xc20ad9f8u, 0xabcc5167u, 0xccad925fu,
  0x4de81751u, 0x3830dc8eu, 0x379d5862u, 0x9320f991u, 0xea7a90c2u, 0xfb3e7bceu,
  0x5121ce64u, 0x774fbe32u, 0xa8b6e37eu, 0xc3293d46u, 0x48de5369u, 0x6413e680u,
  0xa2ae0810u, 0xdd6db224u, 0x69852dfdu, 0x09072166u, 0xb39a460au, 0x6445c0ddu,
  0x586cdecfu, 0x1c20c8aeu, 0x5bbef7ddu, 0x1b588d40u, 0xccd2017fu, 0x6bb4e3bbu,
  0xdda26a7eu, 0x3a59ff45u, 0x3e350a44u, 0xbcb4cdd5u, 0x72eacea8u, 0xfa6484bbu,
  0x8d6612aeu, 0xbf3c6f47u, 0xd29be463u, 0x542f5d9eu, 0xaec2771bu, 0xf64e6370u,
  0x740e0d8du, 0xe75b1357u, 0xf8721671u, 0xaf537d5du, 0x4040cb08u, 0x4eb4e2ccu,
  0x34d2466au, 0x0115af84u, 0xe1b00428u, 0x95983a1du, 0x06b89fb4u, 0xce6ea048u,
  0x6f3f3b82u, 0x3520ab82u, 0x011a1d4bu, 0x277227f8u, 0x611560b1u, 0xe7933fdcu,
  0xbb3a792bu, 0x344525bdu, 0xa08839e1u, 0x51ce794bu, 0x2f32c9b7u, 0xa01fbac9u,
  0xe01cc87eu, 0xbcc7d1f6u, 0xcf0111c3u, 0xa1e8aac7u, 0x1a908749u, 0xd44fbd9au,
  0xd0dadecbu, 0xd50ada38u, 0x0339c32au, 0xc6913667u, 0x8df9317cu, 0xe0b12b4fu,
  0xf79e59b7u, 0x43f5bb3au, 0xf2d519ffu, 0x27d9459cu, 0xbf97222cu, 0x15e6fc2au,
  0x0f91fc71u, 0x9b941525u, 0xfae59361u, 0xceb69cebu, 0xc2a86459u, 0x12baa8d1u,
  0xb6c1075eu, 0xe3056a0cu, 0x10d25065u, 0xcb03a442u, 0xe0ec6e0eu, 0x1698db3bu,
  0x4c98a0beu, 0x3278e964u, 0x9f1f9532u, 0xe0d392dfu, 0xd3a0342bu, 0x8971f21eu,
  0x1b0a7441u, 0x4ba3348cu, 0xc5be7120u, 0xc37632d8u, 0xdf359f8du, 0x9b992f2eu,
  0xe60b6f47u, 0x0fe3f11du, 0xe54cda54u, 0x1edad891u, 0xce6279cfu, 0xcd3e7e6fu,
  0x1618b166u, 0xfd2c1d05u, 0x848fd2c5u, 0xf6fb2299u, 0xf523f357u, 0xa6327623u,
  0x93a83531u, 0x56cccd02u, 0xacf08162u, 0x5a75ebb5u, 0x6e163697u, 0x88d273ccu,
  0xde966292u, 0x81b949d0u, 0x4c50901bu, 0x71c65614u, 0xe6c6c7bdu, 0x327a140au,
  0x45e1d006u, 0xc3f27b9au, 0xc9aa53fdu, 0x62a80f00u, 0xbb25bfe2u, 0x35bdd2f6u,
  0x71126905u, 0xb2040222u, 0xb6cbcf7cu, 0xcd769c2bu, 0x53113ec0u, 0x1640e3d3u,
  0x38abbd60u, 0x2547adf0u, 0xba38209cu, 0xf746ce76u, 0x77afa1c5u, 0x20756060u,
  0x85cbfe4eu, 0x8ae88dd8u, 0x7aaaf9b0u, 0x4cf9aa7eu, 0x1948c25cu, 0x02fb8a8cu,
  0x01c36ae4u, 0xd6ebe1f9u, 0x90d4f869u, 0xa65cdea0u, 0x3f09252du, 0xc208e69fu,
  0xb74e6132u, 0xce77e25bu, 0x578fdfe3u, 0x3ac372e6u,
};
typedef struct {
  uint32_t p[18];
  uint32_t s[1024];
} sa_cx_bcrypt_state;
static SA_UNUSED uint32_t sa_cx_bcrypt_f(const sa_cx_bcrypt_state *st,
                                         uint32_t x) {
  return ((st->s[(x >> 24) & 0xFF] + st->s[256 + ((x >> 16) & 0xFF)]) ^
          st->s[512 + ((x >> 8) & 0xFF)]) +
         st->s[768 + (x & 0xFF)];
}
static SA_UNUSED void sa_cx_bcrypt_encrypt(sa_cx_bcrypt_state *st,
                                           uint32_t blk[2]) {
  uint32_t l = blk[0], r = blk[1];
  int i;
  for (i = 0; i < 16; i++) {
    uint32_t t;
    l ^= st->p[i];
    r ^= sa_cx_bcrypt_f(st, l);
    t = l;
    l = r;
    r = t;
  }
  {
    uint32_t t = l;
    l = r;
    r = t;
  }
  r ^= st->p[16];
  l ^= st->p[17];
  blk[0] = l;
  blk[1] = r;
}
/* Cyclic big-endian word stream over data[0..len); with
   sign_extend, bytes >= 0x80 sign-extend into the word (the
   $2x$ bug).  len is never 0 here (key carries its NUL
   terminator, salt is 16 bytes). */
static SA_UNUSED uint32_t sa_cx_bcrypt_stream_word(
    const unsigned char *data, int64_t len, int64_t *pos,
    int sign_extend) {
  uint32_t w = 0;
  int i;
  for (i = 0; i < 4; i++) {
    uint32_t b = data[*pos];
    *pos = (*pos + 1) % len;
    if (sign_extend && b >= 0x80) b = 0xFFFFFF00u | b;
    w = (w << 8) | b;
  }
  return w;
}
static SA_UNUSED void sa_cx_bcrypt_expand_salt(
    sa_cx_bcrypt_state *st, const unsigned char *key, int64_t klen,
    const unsigned char *salt, int sign_extend) {
  int64_t kpos = 0, spos = 0;
  uint32_t blk[2] = {0, 0};
  int i;
  for (i = 0; i < 18; i++)
    st->p[i] ^=
        sa_cx_bcrypt_stream_word(key, klen, &kpos, sign_extend);
  for (i = 0; i < 9; i++) {
    blk[0] ^= sa_cx_bcrypt_stream_word(salt, 16, &spos, 0);
    blk[1] ^= sa_cx_bcrypt_stream_word(salt, 16, &spos, 0);
    sa_cx_bcrypt_encrypt(st, blk);
    st->p[2 * i] = blk[0];
    st->p[2 * i + 1] = blk[1];
  }
  for (i = 0; i < 512; i++) {
    blk[0] ^= sa_cx_bcrypt_stream_word(salt, 16, &spos, 0);
    blk[1] ^= sa_cx_bcrypt_stream_word(salt, 16, &spos, 0);
    sa_cx_bcrypt_encrypt(st, blk);
    st->s[2 * i] = blk[0];
    st->s[2 * i + 1] = blk[1];
  }
}
static SA_UNUSED void sa_cx_bcrypt_expand_zero(
    sa_cx_bcrypt_state *st, const unsigned char *key, int64_t klen,
    int sign_extend) {
  int64_t kpos = 0;
  uint32_t blk[2] = {0, 0};
  int i;
  for (i = 0; i < 18; i++)
    st->p[i] ^=
        sa_cx_bcrypt_stream_word(key, klen, &kpos, sign_extend);
  for (i = 0; i < 9; i++) {
    sa_cx_bcrypt_encrypt(st, blk);
    st->p[2 * i] = blk[0];
    st->p[2 * i + 1] = blk[1];
  }
  for (i = 0; i < 512; i++) {
    sa_cx_bcrypt_encrypt(st, blk);
    st->s[2 * i] = blk[0];
    st->s[2 * i + 1] = blk[1];
  }
}
static SA_UNUSED const char sa_cx_bcrypt_alpha[] =
    "./ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
/* bcrypt's non-standard base64: LSB-first packing.  Writes
   exactly the encoded length (22 for 16 bytes, 31 for 23). */
static SA_UNUSED void sa_cx_bcrypt_encode(const unsigned char *data,
                                          int len, char *out) {
  int i = 0, o = 0;
  while (i < len) {
    uint32_t c1 = data[i++];
    out[o++] = sa_cx_bcrypt_alpha[c1 >> 2];
    c1 = (c1 & 0x03) << 4;
    if (i >= len) {
      out[o++] = sa_cx_bcrypt_alpha[c1];
    } else {
      uint32_t c2 = data[i++];
      out[o++] = sa_cx_bcrypt_alpha[c1 | (c2 >> 4)];
      c1 = (c2 & 0x0F) << 2;
      if (i >= len) {
        out[o++] = sa_cx_bcrypt_alpha[c1];
      } else {
        c2 = data[i++];
        out[o++] = sa_cx_bcrypt_alpha[c1 | (c2 >> 6)];
        out[o++] = sa_cx_bcrypt_alpha[c2 & 0x3F];
      }
    }
  }
}
static SA_UNUSED int sa_cx_bcrypt_b64val(char c) {
  const char *p = strchr(sa_cx_bcrypt_alpha, c);
  return p ? (int)(p - sa_cx_bcrypt_alpha) : -1;
}
/* Decode exactly len bytes; 0 when a character is outside the
   alphabet (the interpreter's decode_base64 raises Not_found
   the same way, reading only the characters it needs). */
static SA_UNUSED int sa_cx_bcrypt_decode(const char *text, int len,
                                         unsigned char *out) {
  int i = 0, o = 0;
  while (o < len) {
    int c1 = sa_cx_bcrypt_b64val(text[i]);
    int c2 = sa_cx_bcrypt_b64val(text[i + 1]);
    if (c1 < 0 || c2 < 0) return 0;
    i += 2;
    out[o++] = (unsigned char)((c1 << 2) | (c2 >> 4));
    if (o < len) {
      int c3 = sa_cx_bcrypt_b64val(text[i]);
      if (c3 < 0) return 0;
      i++;
      out[o++] = (unsigned char)(((c2 & 0x0F) << 4) | (c3 >> 2));
      if (o < len) {
        int c4 = sa_cx_bcrypt_b64val(text[i]);
        if (c4 < 0) return 0;
        i++;
        out[o++] = (unsigned char)(((c3 & 0x03) << 6) | c4);
      }
    }
  }
  return 1;
}
/* 23-byte ciphertext for pw[0..pw_len) under 16-byte salt.
   Key material is the password up to its first NUL plus the
   terminator, built in a scratch copy so out may alias pw. */
static SA_UNUSED void sa_cx_bcrypt_ciphertext(
    const unsigned char *pw, int64_t pw_len,
    const unsigned char *salt, int cost, int sign_extend,
    unsigned char out23[23]) {
  static const char magic[] = "OrpheanBeholderScryDoubt";
  sa_cx_bcrypt_state *st =
      (sa_cx_bcrypt_state *)malloc(sizeof(sa_cx_bcrypt_state));
  unsigned char *key;
  int64_t klen = 0;
  uint32_t cdata[6];
  int i, j;
  while (klen < pw_len && pw[klen] != 0) klen++;
  klen++;
  key = (unsigned char *)malloc((size_t)klen);
  memcpy(key, pw, (size_t)(klen - 1));
  key[klen - 1] = 0;
  memcpy(st->p, sa_cx_bcrypt_pi, sizeof st->p);
  memcpy(st->s, sa_cx_bcrypt_pi + 18, sizeof st->s);
  sa_cx_bcrypt_expand_salt(st, key, klen, salt, sign_extend);
  for (i = 0; i < (1 << cost); i++) {
    sa_cx_bcrypt_expand_zero(st, key, klen, sign_extend);
    sa_cx_bcrypt_expand_zero(st, salt, 16, 0);
  }
  for (i = 0; i < 6; i++) {
    uint32_t w = 0;
    for (j = 0; j < 4; j++)
      w = (w << 8) | (unsigned char)magic[4 * i + j];
    cdata[i] = w;
  }
  for (i = 0; i < 64; i++)
    for (j = 0; j < 3; j++)
      sa_cx_bcrypt_encrypt(st, cdata + 2 * j);
  for (i = 0; i < 6; i++)
    for (j = 0; j < 4; j++)
      if (4 * i + j < 23)
        out23[4 * i + j] =
            (unsigned char)(cdata[i] >> (24 - 8 * j));
  free(key);
  free(st);
}
static SA_UNUSED void sa_cx_bcrypt_format(char minor, int cost,
                                          const unsigned char *salt,
                                          const unsigned char *ct,
                                          char out[60]) {
  out[0] = '$';
  out[1] = '2';
  out[2] = minor;
  out[3] = '$';
  out[4] = (char)('0' + cost / 10);
  out[5] = (char)('0' + cost % 10);
  out[6] = '$';
  sa_cx_bcrypt_encode(salt, 16, out + 7);
  sa_cx_bcrypt_encode(ct, 23, out + 29);
}
static SA_UNUSED int32_t sa_cx_bcrypt_hash(void *pw, int64_t pw_len,
                                           int64_t cost, void *out,
                                           int64_t cap,
                                           void *out_len) {
  unsigned char salt[16], ct[23];
  char text[60];
  FILE *f;
  if (!out_len) return 1;
  *(uint64_t *)out_len = 0;
  cost &= 0xFFFFFFFFLL;
  if (!pw || pw_len <= 0) return 1;
  if (cost < 4 || cost > 31) return 1;
  f = fopen("/dev/urandom", "rb");
  if (!f) return 6;
  if (fread(salt, 1, 16, f) != 16) {
    fclose(f);
    return 6;
  }
  fclose(f);
  sa_cx_bcrypt_ciphertext((const unsigned char *)pw, pw_len, salt,
                          (int)cost, 0, ct);
  sa_cx_bcrypt_format('b', (int)cost, salt, ct, text);
  *(uint64_t *)out_len = 60;
  if (cap < 60) return 9;
  if (!out) return 1;
  memcpy(out, text, 60);
  return 0;
}
static SA_UNUSED int32_t sa_cx_bcrypt_verify(void *pw, int64_t pw_len,
                                             void *hash,
                                             int64_t hash_len,
                                             void *out_match) {
  const char *h;
  unsigned char salt[16], ct[23];
  char candidate[60];
  int minor, cost, diff, i;
  if (!out_match) return 1;
  *(uint32_t *)out_match = 0;
  if (!pw || !hash) return 1;
  if (hash_len != 60) return 1;
  h = (const char *)hash;
  if (h[0] != '$' || h[1] != '2') return 1;
  if (h[3] != '$' || h[6] != '$') return 0;
  minor = h[2];
  if (minor != 'a' && minor != 'b' && minor != 'x' && minor != 'y')
    return 0;
  if (h[4] < '0' || h[4] > '9' || h[5] < '0' || h[5] > '9')
    return 0;
  cost = 10 * (h[4] - '0') + (h[5] - '0');
  if (cost < 4 || cost > 31) return 0;
  if (!sa_cx_bcrypt_decode(h + 7, 16, salt)) return 0;
  sa_cx_bcrypt_ciphertext((const unsigned char *)pw,
                          pw_len > 0 ? pw_len : 0, salt, cost,
                          minor == 'x', ct);
  sa_cx_bcrypt_format((char)minor, cost, salt, ct, candidate);
  diff = 0;
  for (i = 0; i < 60; i++) diff |= candidate[i] ^ h[i];
  *(uint32_t *)out_match = diff == 0 ? 1 : 0;
  return 0;
}
|};
  let aes_present =
    List.exists (fun s -> List.mem s.fname aes_externs) externs
  in
  if aes_present then emit {|/* B-class AES-GCM core helpers (muse 60335, order 2):
   sa_aes_gcm_encrypt/decrypt mirrored from lib/interp.ml
   (AES-128/256, 12-byte nonce, out = ct||tag16, out_len written
   before the cap/out/key-length checks, cap short returns 9,
   bad params 1, tag mismatch 4 with out untouched).  Inputs are
   snapshotted through a scratch buffer like the interpreter's
   string reads, so out may alias key/nonce/aad/data.  No
   dependency beyond libc malloc/free/memcpy/memcmp. */
static SA_UNUSED const unsigned char sa_cx_aes_sbox[256] = {
  0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
  0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
  0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
  0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
  0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
  0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
  0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
  0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
  0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
  0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
  0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
  0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
  0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
  0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
  0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
  0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16
};
static SA_UNUSED unsigned char sa_cx_aes_xtime(unsigned char x) {
  unsigned int v = (unsigned int)x << 1;
  if (v & 0x100) v ^= 0x11b;
  return (unsigned char)(v & 0xff);
}
static SA_UNUSED int sa_cx_aes_expand(const unsigned char *key,
                                      int64_t klen, unsigned char *w) {
  int nk = (int)(klen / 4);
  int nr = nk + 6;
  unsigned char rcon = 1;
  memcpy(w, key, (size_t)klen);
  for (int i = nk; i < 4 * (nr + 1); i++) {
    unsigned char t[4];
    for (int j = 0; j < 4; j++) t[j] = w[4 * (i - 1) + j];
    if (i % nk == 0) {
      unsigned char t0 = t[0];
      t[0] = (unsigned char)(sa_cx_aes_sbox[t[1]] ^ rcon);
      t[1] = sa_cx_aes_sbox[t[2]];
      t[2] = sa_cx_aes_sbox[t[3]];
      t[3] = sa_cx_aes_sbox[t0];
      rcon = sa_cx_aes_xtime(rcon);
    } else if (nk > 6 && i % nk == 4) {
      for (int j = 0; j < 4; j++) t[j] = sa_cx_aes_sbox[t[j]];
    }
    for (int j = 0; j < 4; j++)
      w[4 * i + j] = (unsigned char)(w[4 * (i - nk) + j] ^ t[j]);
  }
  return nr;
}
static SA_UNUSED void sa_cx_aes_block(const unsigned char *w, int nr,
                                      const unsigned char *in,
                                      unsigned char *out) {
  unsigned char s[16];
  for (int i = 0; i < 16; i++) s[i] = (unsigned char)(in[i] ^ w[i]);
  for (int round = 1; round <= nr; round++) {
    unsigned char t[16];
    for (int i = 0; i < 16; i++) t[i] = sa_cx_aes_sbox[s[i]];
    for (int r = 0; r < 4; r++)
      for (int c = 0; c < 4; c++)
        s[4 * c + r] = t[4 * ((c + r) % 4) + r];
    if (round < nr) {
      for (int c = 0; c < 4; c++) {
        unsigned char a0 = s[4 * c], a1 = s[4 * c + 1];
        unsigned char a2 = s[4 * c + 2], a3 = s[4 * c + 3];
        s[4 * c] = (unsigned char)(sa_cx_aes_xtime(a0)
                     ^ (sa_cx_aes_xtime(a1) ^ a1) ^ a2 ^ a3);
        s[4 * c + 1] = (unsigned char)(a0 ^ sa_cx_aes_xtime(a1)
                     ^ (sa_cx_aes_xtime(a2) ^ a2) ^ a3);
        s[4 * c + 2] = (unsigned char)(a0 ^ a1 ^ sa_cx_aes_xtime(a2)
                     ^ (sa_cx_aes_xtime(a3) ^ a3));
        s[4 * c + 3] = (unsigned char)((sa_cx_aes_xtime(a0) ^ a0)
                     ^ a1 ^ a2 ^ sa_cx_aes_xtime(a3));
      }
    }
    for (int i = 0; i < 16; i++)
      s[i] = (unsigned char)(s[i] ^ w[16 * round + i]);
  }
  memcpy(out, s, 16);
}
static SA_UNUSED void sa_cx_ghash_mul(const unsigned char *x,
                                      const unsigned char *h,
                                      unsigned char *z) {
  unsigned char v[16];
  memset(z, 0, 16);
  memcpy(v, h, 16);
  for (int i = 0; i < 128; i++) {
    if ((x[i / 8] >> (7 - (i % 8))) & 1)
      for (int j = 0; j < 16; j++) z[j] = (unsigned char)(z[j] ^ v[j]);
    int lsb = v[15] & 1;
    for (int j = 15; j >= 1; j--)
      v[j] = (unsigned char)((v[j] >> 1) | ((v[j - 1] & 1) << 7));
    v[0] = (unsigned char)(v[0] >> 1);
    if (lsb) v[0] = (unsigned char)(v[0] ^ 0xe1);
  }
}
static SA_UNUSED void sa_cx_ghash(const unsigned char *h,
                                  const unsigned char *aad, int64_t alen,
                                  const unsigned char *ct, int64_t clen,
                                  unsigned char *out) {
  unsigned char y[16];
  memset(y, 0, 16);
  for (int pass = 0; pass < 2; pass++) {
    const unsigned char *data = pass == 0 ? aad : ct;
    int64_t len = pass == 0 ? alen : clen;
    int64_t blocks = (len + 15) / 16;
    for (int64_t b = 0; b < blocks; b++) {
      unsigned char x[16];
      int64_t n = len - 16 * b;
      if (n > 16) n = 16;
      for (int i = 0; i < 16; i++)
        x[i] = (unsigned char)(y[i] ^ (i < n ? data[16 * b + i] : 0));
      sa_cx_ghash_mul(x, h, y);
    }
  }
  unsigned char x[16];
  uint64_t abits = (uint64_t)alen * 8;
  uint64_t cbits = (uint64_t)clen * 8;
  for (int i = 0; i < 8; i++) {
    x[i] = (unsigned char)(y[i] ^ (unsigned char)(abits >> (8 * (7 - i))));
    x[8 + i] = (unsigned char)(y[8 + i]
                 ^ (unsigned char)(cbits >> (8 * (7 - i))));
  }
  sa_cx_ghash_mul(x, h, out);
}
/* body is the plaintext (encrypt) or ciphertext without tag
   (decrypt); writes the transformed body to out and the tag to
   tag, mirroring aes_gcm_crypt in lib/interp.ml */
static SA_UNUSED void sa_cx_aes_gcm_crypt(const unsigned char *key,
                                          int64_t klen,
                                          const unsigned char *nonce,
                                          const unsigned char *aad,
                                          int64_t alen,
                                          const unsigned char *data,
                                          int64_t dlen, int encrypt,
                                          unsigned char *out,
                                          unsigned char *tag) {
  unsigned char w[16 * 15];
  unsigned char h[16], j0[16], ctr[16], s[16], ej0[16];
  int nr = sa_cx_aes_expand(key, klen, w);
  static const unsigned char zero16[16] = { 0 };
  sa_cx_aes_block(w, nr, zero16, h);
  memcpy(j0, nonce, 12);
  j0[12] = 0; j0[13] = 0; j0[14] = 0; j0[15] = 1;
  memcpy(ctr, j0, 16);
  int64_t blocks = (dlen + 15) / 16;
  for (int64_t b = 0; b < blocks; b++) {
    unsigned char ks[16];
    uint32_t counter = ((uint32_t)ctr[12] << 24)
                     | ((uint32_t)ctr[13] << 16)
                     | ((uint32_t)ctr[14] << 8) | (uint32_t)ctr[15];
    counter += 1;
    ctr[12] = (unsigned char)(counter >> 24);
    ctr[13] = (unsigned char)(counter >> 16);
    ctr[14] = (unsigned char)(counter >> 8);
    ctr[15] = (unsigned char)counter;
    sa_cx_aes_block(w, nr, ctr, ks);
    int64_t n = dlen - 16 * b;
    if (n > 16) n = 16;
    for (int64_t i = 0; i < n; i++)
      out[16 * b + i] = (unsigned char)(data[16 * b + i] ^ ks[i]);
  }
  sa_cx_ghash(h, aad, alen, encrypt ? out : data, dlen, s);
  sa_cx_aes_block(w, nr, j0, ej0);
  for (int i = 0; i < 16; i++) tag[i] = (unsigned char)(s[i] ^ ej0[i]);
}
static SA_UNUSED int32_t sa_cx_aes_gcm(void *key, int64_t klen,
                                       void *nonce, void *aad,
                                       int64_t alen, void *data,
                                       int64_t dlen, void *out,
                                       int64_t cap, void *out_len,
                                       int encrypt) {
  if ((klen > 0 && !key) || !nonce || alen < 0 || (alen > 0 && !aad)
      || dlen < 0 || (dlen > 0 && !data) || !out_len)
    return 1;
  if (!encrypt && dlen < 16) return 1;
  uint64_t olen = encrypt ? (uint64_t)dlen + 16 : (uint64_t)(dlen - 16);
  *(uint64_t *)out_len = olen;
  if ((int64_t)olen > cap) return 9;
  if (!out) return 1;
  if (klen != 16 && klen != 32) return 1;
  /* the interpreter reads inputs into strings first and raises
     (caught as 1) on out-of-bounds lengths; lengths that cannot
     be materialised take the same exit here */
  if (dlen > (int64_t)1 << 62 || alen > (int64_t)1 << 62) return 1;
  int64_t body = encrypt ? dlen : dlen - 16;
  unsigned char *tmp = malloc(body > 0 ? (size_t)(body + 16) : 16);
  if (!tmp) return 1;
  unsigned char tag[16];
  sa_cx_aes_gcm_crypt((const unsigned char *)key, klen,
                      (const unsigned char *)nonce,
                      (const unsigned char *)aad, alen,
                      (const unsigned char *)data, body, encrypt,
                      tmp, tag);
  if (encrypt) {
    memcpy(tmp + body, tag, 16);
    memcpy(out, tmp, (size_t)(body + 16));
    free(tmp);
    return 0;
  }
  if (memcmp(tag, (const unsigned char *)data + body, 16) != 0) {
    free(tmp);
    return 4;
  }
  if (body > 0) memcpy(out, tmp, (size_t)body);
  free(tmp);
  return 0;
}
|};
  let ed_present =
    List.exists (fun s -> List.mem s.fname ed_externs) externs
  in
  let ecdsa_present =
    List.exists (fun s -> List.mem s.fname ecdsa_externs) externs
  in
  if ed_present || ecdsa_present then emit {|/* Generic-modulus 8x32-limb field core (sa_cx_fe_*, the
   interpreter's p256_*_m double-and-add shape), shared by the
   Ed25519 and ECDSA P-256 core helpers. */
typedef uint32_t sa_cx_fe[8];
static SA_UNUSED int sa_cx_fe_cmp(const sa_cx_fe a, const sa_cx_fe b) {
  for (int i = 7; i >= 0; i--) {
    if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
  }
  return 0;
}
static SA_UNUSED int sa_cx_fe_is_zero(const sa_cx_fe a) {
  uint32_t v = 0;
  for (int i = 0; i < 8; i++) v |= a[i];
  return v == 0;
}
static SA_UNUSED void sa_cx_fe_copy(sa_cx_fe r, const sa_cx_fe a) {
  for (int i = 0; i < 8; i++) r[i] = a[i];
}
static SA_UNUSED uint32_t sa_cx_fe_add_raw(sa_cx_fe r, const sa_cx_fe a,
                                           const sa_cx_fe b) {
  uint64_t carry = 0;
  for (int i = 0; i < 8; i++) {
    uint64_t v = (uint64_t)a[i] + (uint64_t)b[i] + carry;
    r[i] = (uint32_t)v;
    carry = v >> 32;
  }
  return (uint32_t)carry;
}
static SA_UNUSED uint32_t sa_cx_fe_sub_raw(sa_cx_fe r, const sa_cx_fe a,
                                           const sa_cx_fe b) {
  uint64_t borrow = 0;
  for (int i = 0; i < 8; i++) {
    uint64_t v = (uint64_t)a[i] - (uint64_t)b[i] - borrow;
    r[i] = (uint32_t)v;
    borrow = (v >> 63) & 1u;
  }
  return (uint32_t)borrow;
}
static SA_UNUSED void sa_cx_fe_addmod(sa_cx_fe r, const sa_cx_fe m,
                                      const sa_cx_fe a, const sa_cx_fe b) {
  sa_cx_fe t;
  uint32_t carry = sa_cx_fe_add_raw(t, a, b);
  if (carry || sa_cx_fe_cmp(t, m) >= 0) sa_cx_fe_sub_raw(r, t, m);
  else sa_cx_fe_copy(r, t);
}
static SA_UNUSED void sa_cx_fe_submod(sa_cx_fe r, const sa_cx_fe m,
                                      const sa_cx_fe a, const sa_cx_fe b) {
  sa_cx_fe t;
  uint32_t borrow = sa_cx_fe_sub_raw(t, a, b);
  if (borrow) sa_cx_fe_add_raw(r, t, m);
  else sa_cx_fe_copy(r, t);
}
static SA_UNUSED void sa_cx_fe_mulmod(sa_cx_fe r, const sa_cx_fe m,
                                      const sa_cx_fe a, const sa_cx_fe b) {
  sa_cx_fe aa, bb, result = { 0, 0, 0, 0, 0, 0, 0, 0 };
  sa_cx_fe_copy(aa, a);
  sa_cx_fe_copy(bb, b);
  for (int i = 255; i >= 0; i--) {
    sa_cx_fe_addmod(result, m, result, result);
    if ((bb[i / 32] >> (i % 32)) & 1u)
      sa_cx_fe_addmod(result, m, result, aa);
  }
  sa_cx_fe_copy(r, result);
}
static SA_UNUSED void sa_cx_fe_powmod(sa_cx_fe r, const sa_cx_fe m,
                                      const sa_cx_fe base,
                                      const sa_cx_fe exp) {
  sa_cx_fe bb, ee, result = { 1, 0, 0, 0, 0, 0, 0, 0 };
  sa_cx_fe_copy(bb, base);
  sa_cx_fe_copy(ee, exp);
  for (int i = 255; i >= 0; i--) {
    sa_cx_fe_mulmod(result, m, result, result);
    if ((ee[i / 32] >> (i % 32)) & 1u)
      sa_cx_fe_mulmod(result, m, result, bb);
  }
  sa_cx_fe_copy(r, result);
}
|};
  if ed_present then emit {|/* B-class Ed25519 core helpers (muse 60335, order 3):
   sa_ed25519_public_key/sign/verify mirrored from lib/interp.ml
   over a generic-modulus 8x32-limb field core (sa_cx_fe_*,
   the interpreter's p256_*_m double-and-add shape, shared with
   the ECDSA order) plus SHA-512.  Guard order mirrors the
   interpreter: public_key/sign null seed/out (and negative or
   null msg) return 1 with out untouched; verify clears
   out_valid (u32) before its guards, decode failure returns 1,
   s >= L or a failed equation returns 0 with valid=0, success
   returns 0 with valid=1.  Inputs are snapshotted before any
   out write, so out may alias seed/msg.  No dependency beyond
   libc malloc/free/memcpy/memcmp/memset. */
static SA_UNUSED const sa_cx_fe sa_cx_ed_p = {
  0xffffffedu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
  0xffffffffu, 0xffffffffu, 0xffffffffu, 0x7fffffffu };
static SA_UNUSED const sa_cx_fe sa_cx_ed_d = {
  0x135978a3u, 0x75eb4dcau, 0x4141d8abu, 0x00700a4du,
  0x7779e898u, 0x8cc74079u, 0x2b6ffe73u, 0x52036ceeu };
static SA_UNUSED const sa_cx_fe sa_cx_ed_i = {
  0x4a0ea0b0u, 0xc4ee1b27u, 0xad2fe478u, 0x2f431806u,
  0x3dfbd7a7u, 0x2b4d0099u, 0x4fc1df0bu, 0x2b832480u };
static SA_UNUSED const sa_cx_fe sa_cx_ed_l = {
  0x5cf5d3edu, 0x5812631au, 0xa2f79cd6u, 0x14def9deu,
  0x00000000u, 0x00000000u, 0x00000000u, 0x10000000u };
static SA_UNUSED const sa_cx_fe sa_cx_ed_bx = {
  0x8f25d51au, 0xc9562d60u, 0x9525a7b2u, 0x692cc760u,
  0xfdd6dc5cu, 0xc0a4e231u, 0xcd6e53feu, 0x216936d3u };
static SA_UNUSED const sa_cx_fe sa_cx_ed_by = {
  0x66666658u, 0x66666666u, 0x66666666u, 0x66666666u,
  0x66666666u, 0x66666666u, 0x66666666u, 0x66666666u };
static SA_UNUSED const sa_cx_fe sa_cx_ed_p_minus_2 = {
  0xffffffebu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
  0xffffffffu, 0xffffffffu, 0xffffffffu, 0x7fffffffu };
static SA_UNUSED const sa_cx_fe sa_cx_ed_sqrt_exp = {
  0xfffffffeu, 0xffffffffu, 0xffffffffu, 0xffffffffu,
  0xffffffffu, 0xffffffffu, 0xffffffffu, 0x0fffffffu };
static SA_UNUSED const uint64_t sa_cx_sha512_k[80] = {
  0x428a2f98d728ae22ULL, 0x7137449123ef65cdULL, 0xb5c0fbcfec4d3b2fULL,
  0xe9b5dba58189dbbcULL, 0x3956c25bf348b538ULL, 0x59f111f1b605d019ULL,
  0x923f82a4af194f9bULL, 0xab1c5ed5da6d8118ULL, 0xd807aa98a3030242ULL,
  0x12835b0145706fbeULL, 0x243185be4ee4b28cULL, 0x550c7dc3d5ffb4e2ULL,
  0x72be5d74f27b896fULL, 0x80deb1fe3b1696b1ULL, 0x9bdc06a725c71235ULL,
  0xc19bf174cf692694ULL, 0xe49b69c19ef14ad2ULL, 0xefbe4786384f25e3ULL,
  0x0fc19dc68b8cd5b5ULL, 0x240ca1cc77ac9c65ULL, 0x2de92c6f592b0275ULL,
  0x4a7484aa6ea6e483ULL, 0x5cb0a9dcbd41fbd4ULL, 0x76f988da831153b5ULL,
  0x983e5152ee66dfabULL, 0xa831c66d2db43210ULL, 0xb00327c898fb213fULL,
  0xbf597fc7beef0ee4ULL, 0xc6e00bf33da88fc2ULL, 0xd5a79147930aa725ULL,
  0x06ca6351e003826fULL, 0x142929670a0e6e70ULL, 0x27b70a8546d22ffcULL,
  0x2e1b21385c26c926ULL, 0x4d2c6dfc5ac42aedULL, 0x53380d139d95b3dfULL,
  0x650a73548baf63deULL, 0x766a0abb3c77b2a8ULL, 0x81c2c92e47edaee6ULL,
  0x92722c851482353bULL, 0xa2bfe8a14cf10364ULL, 0xa81a664bbc423001ULL,
  0xc24b8b70d0f89791ULL, 0xc76c51a30654be30ULL, 0xd192e819d6ef5218ULL,
  0xd69906245565a910ULL, 0xf40e35855771202aULL, 0x106aa07032bbd1b8ULL,
  0x19a4c116b8d2d0c8ULL, 0x1e376c085141ab53ULL, 0x2748774cdf8eeb99ULL,
  0x34b0bcb5e19b48a8ULL, 0x391c0cb3c5c95a63ULL, 0x4ed8aa4ae3418acbULL,
  0x5b9cca4f7763e373ULL, 0x682e6ff3d6b2b8a3ULL, 0x748f82ee5defb2fcULL,
  0x78a5636f43172f60ULL, 0x84c87814a1f0ab72ULL, 0x8cc702081a6439ecULL,
  0x90befffa23631e28ULL, 0xa4506cebde82bde9ULL, 0xbef9a3f7b2c67915ULL,
  0xc67178f2e372532bULL, 0xca273eceea26619cULL, 0xd186b8c721c0c207ULL,
  0xeada7dd6cde0eb1eULL, 0xf57d4f7fee6ed178ULL, 0x06f067aa72176fbaULL,
  0x0a637dc5a2c898a6ULL, 0x113f9804bef90daeULL, 0x1b710b35131c471bULL,
  0x28db77f523047d84ULL, 0x32caab7b40c72493ULL, 0x3c9ebe0a15c9bebcULL,
  0x431d67c49c100d4cULL, 0x4cc5d4becb3e42b6ULL, 0x597f299cfc657e2aULL,
  0x5fcb6fab3ad6faecULL, 0x6c44198c4a475817ULL
};
typedef struct {
  uint64_t h[8];
  unsigned char buf[128];
  size_t buflen;
  uint64_t total;
} sa_cx_sha512_ctx;
static SA_UNUSED uint64_t sa_cx_rotr64(uint64_t x, int n) {
  return (x >> n) | (x << (64 - n));
}
static SA_UNUSED void sa_cx_sha512_block(sa_cx_sha512_ctx *c,
                                         const unsigned char *p) {
  uint64_t w[80];
  for (int t = 0; t < 16; t++) {
    uint64_t v = 0;
    for (int j = 0; j < 8; j++) v = (v << 8) | (uint64_t)p[t * 8 + j];
    w[t] = v;
  }
  for (int t = 16; t < 80; t++) {
    uint64_t x = w[t - 15], y = w[t - 2];
    uint64_t s0 = sa_cx_rotr64(x, 1) ^ sa_cx_rotr64(x, 8) ^ (x >> 7);
    uint64_t s1 = sa_cx_rotr64(y, 19) ^ sa_cx_rotr64(y, 61) ^ (y >> 6);
    w[t] = w[t - 16] + s0 + w[t - 7] + s1;
  }
  uint64_t a = c->h[0], b = c->h[1], cc = c->h[2], d = c->h[3];
  uint64_t e = c->h[4], f = c->h[5], g = c->h[6], hh = c->h[7];
  for (int t = 0; t < 80; t++) {
    uint64_t s1 = sa_cx_rotr64(e, 14) ^ sa_cx_rotr64(e, 18)
                ^ sa_cx_rotr64(e, 41);
    uint64_t ch = (e & f) ^ (~e & g);
    uint64_t t1 = hh + s1 + ch + sa_cx_sha512_k[t] + w[t];
    uint64_t s0 = sa_cx_rotr64(a, 28) ^ sa_cx_rotr64(a, 34)
                ^ sa_cx_rotr64(a, 39);
    uint64_t maj = (a & b) ^ (a & cc) ^ (b & cc);
    uint64_t t2 = s0 + maj;
    hh = g; g = f; f = e; e = d + t1;
    d = cc; cc = b; b = a; a = t1 + t2;
  }
  c->h[0] += a; c->h[1] += b; c->h[2] += cc; c->h[3] += d;
  c->h[4] += e; c->h[5] += f; c->h[6] += g; c->h[7] += hh;
}
static SA_UNUSED void sa_cx_sha512_init(sa_cx_sha512_ctx *c) {
  c->h[0] = 0x6a09e667f3bcc908ULL; c->h[1] = 0xbb67ae8584caa73bULL;
  c->h[2] = 0x3c6ef372fe94f82bULL; c->h[3] = 0xa54ff53a5f1d36f1ULL;
  c->h[4] = 0x510e527fade682d1ULL; c->h[5] = 0x9b05688c2b3e6c1fULL;
  c->h[6] = 0x1f83d9abfb41bd6bULL; c->h[7] = 0x5be0cd19137e2179ULL;
  c->buflen = 0;
  c->total = 0;
}
static SA_UNUSED void sa_cx_sha512_update(sa_cx_sha512_ctx *c,
                                          const unsigned char *data,
                                          size_t len) {
  c->total += (uint64_t)len;
  while (len > 0) {
    size_t take = 128 - c->buflen;
    if (take > len) take = len;
    memcpy(c->buf + c->buflen, data, take);
    c->buflen += take;
    data += take;
    len -= take;
    if (c->buflen == 128) {
      sa_cx_sha512_block(c, c->buf);
      c->buflen = 0;
    }
  }
}
static SA_UNUSED void sa_cx_sha512_final(sa_cx_sha512_ctx *c,
                                         unsigned char *out) {
  uint64_t bitlen = c->total * 8;
  unsigned char pad = 0x80;
  size_t saved = c->buflen;
  (void)saved;
  c->buf[c->buflen++] = pad;
  if (c->buflen > 112) {
    while (c->buflen < 128) c->buf[c->buflen++] = 0;
    sa_cx_sha512_block(c, c->buf);
    c->buflen = 0;
  }
  while (c->buflen < 112) c->buf[c->buflen++] = 0;
  for (int i = 0; i < 8; i++) c->buf[112 + i] = 0;
  for (int i = 0; i < 8; i++)
    c->buf[120 + i] = (unsigned char)(bitlen >> (8 * (7 - i)));
  sa_cx_sha512_block(c, c->buf);
  for (int i = 0; i < 8; i++)
    for (int j = 0; j < 8; j++)
      out[i * 8 + j] = (unsigned char)(c->h[i] >> (8 * (7 - j)));
}
static SA_UNUSED void sa_cx_ed_of_le(sa_cx_fe a, const unsigned char *bytes) {
  for (int i = 0; i < 8; i++) {
    uint32_t v = 0;
    for (int j = 3; j >= 0; j--)
      v = (v << 8) | (uint32_t)bytes[4 * i + j];
    a[i] = v;
  }
}
static SA_UNUSED void sa_cx_ed_to_le(unsigned char *bytes, const sa_cx_fe a) {
  for (int i = 0; i < 8; i++)
    for (int j = 0; j < 4; j++)
      bytes[4 * i + j] = (unsigned char)(a[i] >> (8 * j));
}
typedef struct { sa_cx_fe x, y, z, t; } sa_cx_ed_pt;
static SA_UNUSED void sa_cx_ed_pt_add(sa_cx_ed_pt *r, const sa_cx_ed_pt *a,
                                      const sa_cx_ed_pt *b) {
  sa_cx_fe a_, b_, c_, d_, e_, f_, g_, h_, t1, t2;
  sa_cx_fe_submod(t1, sa_cx_ed_p, a->y, a->x);
  sa_cx_fe_submod(t2, sa_cx_ed_p, b->y, b->x);
  sa_cx_fe_mulmod(a_, sa_cx_ed_p, t1, t2);
  sa_cx_fe_addmod(t1, sa_cx_ed_p, a->y, a->x);
  sa_cx_fe_addmod(t2, sa_cx_ed_p, b->y, b->x);
  sa_cx_fe_mulmod(b_, sa_cx_ed_p, t1, t2);
  sa_cx_fe_addmod(t1, sa_cx_ed_p, sa_cx_ed_d, sa_cx_ed_d);
  sa_cx_fe_mulmod(t2, sa_cx_ed_p, a->t, b->t);
  sa_cx_fe_mulmod(c_, sa_cx_ed_p, t1, t2);
  sa_cx_fe_addmod(t1, sa_cx_ed_p, a->z, a->z);
  sa_cx_fe_mulmod(d_, sa_cx_ed_p, t1, b->z);
  sa_cx_fe_submod(e_, sa_cx_ed_p, b_, a_);
  sa_cx_fe_submod(f_, sa_cx_ed_p, d_, c_);
  sa_cx_fe_addmod(g_, sa_cx_ed_p, d_, c_);
  sa_cx_fe_addmod(h_, sa_cx_ed_p, b_, a_);
  sa_cx_ed_pt out;
  sa_cx_fe_mulmod(out.x, sa_cx_ed_p, e_, f_);
  sa_cx_fe_mulmod(out.y, sa_cx_ed_p, g_, h_);
  sa_cx_fe_mulmod(out.z, sa_cx_ed_p, f_, g_);
  sa_cx_fe_mulmod(out.t, sa_cx_ed_p, e_, h_);
  *r = out;
}
static SA_UNUSED void sa_cx_ed_base(sa_cx_ed_pt *pt) {
  sa_cx_fe_copy(pt->x, sa_cx_ed_bx);
  sa_cx_fe_copy(pt->y, sa_cx_ed_by);
  memset(pt->z, 0, sizeof(pt->z));
  pt->z[0] = 1;
  sa_cx_fe_mulmod(pt->t, sa_cx_ed_p, sa_cx_ed_bx, sa_cx_ed_by);
}
static SA_UNUSED void sa_cx_ed_pt_mul(sa_cx_ed_pt *r, const sa_cx_fe scalar,
                                      const sa_cx_ed_pt *pt) {
  sa_cx_ed_pt result, base = *pt;
  memset(result.x, 0, sizeof(result.x));
  memset(result.y, 0, sizeof(result.y));
  result.y[0] = 1;
  memset(result.z, 0, sizeof(result.z));
  result.z[0] = 1;
  memset(result.t, 0, sizeof(result.t));
  for (int i = 255; i >= 0; i--) {
    sa_cx_ed_pt_add(&result, &result, &result);
    if ((scalar[i / 32] >> (i % 32)) & 1u)
      sa_cx_ed_pt_add(&result, &result, &base);
  }
  *r = result;
}
static SA_UNUSED void sa_cx_ed_encode(unsigned char *out,
                                      const sa_cx_ed_pt *pt) {
  sa_cx_fe zinv, xa, ya;
  sa_cx_fe_powmod(zinv, sa_cx_ed_p, pt->z, sa_cx_ed_p_minus_2);
  sa_cx_fe_mulmod(xa, sa_cx_ed_p, pt->x, zinv);
  sa_cx_fe_mulmod(ya, sa_cx_ed_p, pt->y, zinv);
  sa_cx_ed_to_le(out, ya);
  if (xa[0] & 1u) out[31] = (unsigned char)(out[31] | 0x80);
}
static SA_UNUSED int sa_cx_ed_decode(sa_cx_ed_pt *pt,
                                     const unsigned char *bytes) {
  int sign = bytes[31] >> 7;
  unsigned char yb[32];
  memcpy(yb, bytes, 32);
  yb[31] = (unsigned char)(yb[31] & 0x7f);
  sa_cx_fe y;
  sa_cx_ed_of_le(y, yb);
  if (sa_cx_fe_cmp(y, sa_cx_ed_p) >= 0) return 0;
  sa_cx_fe y2, u, v, xx, x0, x, t1, one = { 1, 0, 0, 0, 0, 0, 0, 0 };
  sa_cx_fe zero = { 0, 0, 0, 0, 0, 0, 0, 0 };
  sa_cx_fe_mulmod(y2, sa_cx_ed_p, y, y);
  sa_cx_fe_submod(u, sa_cx_ed_p, y2, one);
  sa_cx_fe_mulmod(t1, sa_cx_ed_p, sa_cx_ed_d, y2);
  sa_cx_fe_addmod(v, sa_cx_ed_p, t1, one);
  sa_cx_fe_powmod(t1, sa_cx_ed_p, v, sa_cx_ed_p_minus_2);
  sa_cx_fe_mulmod(xx, sa_cx_ed_p, u, t1);
  sa_cx_fe_powmod(x0, sa_cx_ed_p, xx, sa_cx_ed_sqrt_exp);
  sa_cx_fe_mulmod(t1, sa_cx_ed_p, x0, x0);
  if (sa_cx_fe_cmp(t1, xx) == 0) {
    sa_cx_fe_copy(x, x0);
  } else {
    sa_cx_fe_mulmod(x, sa_cx_ed_p, x0, sa_cx_ed_i);
    sa_cx_fe_mulmod(t1, sa_cx_ed_p, x, x);
    if (sa_cx_fe_cmp(t1, xx) != 0) return 0;
  }
  if (sa_cx_fe_is_zero(x) && sign == 1) return 0;
  if ((int)(x[0] & 1u) != sign) sa_cx_fe_submod(x, sa_cx_ed_p, zero, x);
  sa_cx_fe_copy(pt->x, x);
  sa_cx_fe_copy(pt->y, y);
  memset(pt->z, 0, sizeof(pt->z));
  pt->z[0] = 1;
  sa_cx_fe_mulmod(pt->t, sa_cx_ed_p, x, y);
  return 1;
}
static SA_UNUSED void sa_cx_ed_scalar_reduce512(sa_cx_fe r,
                                                const unsigned char *hash) {
  sa_cx_fe result = { 0, 0, 0, 0, 0, 0, 0, 0 };
  sa_cx_fe one = { 1, 0, 0, 0, 0, 0, 0, 0 };
  for (int i = 511; i >= 0; i--) {
    sa_cx_fe_addmod(result, sa_cx_ed_l, result, result);
    if ((hash[i / 8] >> (i % 8)) & 1) 
      sa_cx_fe_addmod(result, sa_cx_ed_l, result, one);
  }
  sa_cx_fe_copy(r, result);
}
static SA_UNUSED void sa_cx_ed_clamp(sa_cx_fe a, const unsigned char *hash) {
  unsigned char b[32];
  memcpy(b, hash, 32);
  b[0] = (unsigned char)(b[0] & 248);
  b[31] = (unsigned char)((b[31] & 127) | 64);
  sa_cx_ed_of_le(a, b);
}
static SA_UNUSED void sa_cx_ed_public_key_bytes(const unsigned char *seed,
                                                unsigned char *out) {
  sa_cx_sha512_ctx c;
  unsigned char h[64];
  sa_cx_sha512_init(&c);
  sa_cx_sha512_update(&c, seed, 32);
  sa_cx_sha512_final(&c, h);
  sa_cx_fe a;
  sa_cx_ed_clamp(a, h);
  sa_cx_ed_pt base, pt;
  sa_cx_ed_base(&base);
  sa_cx_ed_pt_mul(&pt, a, &base);
  sa_cx_ed_encode(out, &pt);
}
static SA_UNUSED int32_t sa_cx_ed_public_key(void *seed, void *out) {
  if (seed == NULL || out == NULL) return 1;
  unsigned char seedb[32], pkb[32];
  memcpy(seedb, seed, 32);
  sa_cx_ed_public_key_bytes(seedb, pkb);
  memcpy(out, pkb, 32);
  return 0;
}
static SA_UNUSED int32_t sa_cx_ed_sign(void *seed, void *msg, int64_t mlen,
                                       void *out) {
  if (seed == NULL || out == NULL || mlen < 0
      || (mlen > 0 && msg == NULL))
    return 1;
  unsigned char seedb[32];
  memcpy(seedb, seed, 32);
  unsigned char *msgb = NULL;
  if (mlen > 0) {
    msgb = (unsigned char *)malloc((size_t)mlen);
    if (msgb == NULL) return 1;
    memcpy(msgb, msg, (size_t)mlen);
  }
  sa_cx_sha512_ctx c;
  unsigned char h[64], hash[64], pk[32], r_enc[32];
  sa_cx_sha512_init(&c);
  sa_cx_sha512_update(&c, seedb, 32);
  sa_cx_sha512_final(&c, h);
  sa_cx_fe a, r, k, s, t;
  sa_cx_ed_clamp(a, h);
  sa_cx_ed_pt base, pt;
  sa_cx_ed_base(&base);
  sa_cx_ed_pt_mul(&pt, a, &base);
  sa_cx_ed_encode(pk, &pt);
  sa_cx_sha512_init(&c);
  sa_cx_sha512_update(&c, h + 32, 32);
  if (mlen > 0) sa_cx_sha512_update(&c, msgb, (size_t)mlen);
  sa_cx_sha512_final(&c, hash);
  sa_cx_ed_scalar_reduce512(r, hash);
  sa_cx_ed_pt_mul(&pt, r, &base);
  sa_cx_ed_encode(r_enc, &pt);
  sa_cx_sha512_init(&c);
  sa_cx_sha512_update(&c, r_enc, 32);
  sa_cx_sha512_update(&c, pk, 32);
  if (mlen > 0) sa_cx_sha512_update(&c, msgb, (size_t)mlen);
  sa_cx_sha512_final(&c, hash);
  sa_cx_ed_scalar_reduce512(k, hash);
  sa_cx_fe_mulmod(t, sa_cx_ed_l, k, a);
  sa_cx_fe_addmod(s, sa_cx_ed_l, r, t);
  unsigned char sig[64];
  memcpy(sig, r_enc, 32);
  sa_cx_ed_to_le(sig + 32, s);
  memcpy(out, sig, 64);
  free(msgb);
  return 0;
}
static SA_UNUSED int32_t sa_cx_ed_verify(void *pk, void *msg, int64_t mlen,
                                         void *sig, void *out_valid) {
  if (out_valid == NULL) return 1;
  *(uint32_t *)out_valid = 0;
  if (pk == NULL || sig == NULL || mlen < 0
      || (mlen > 0 && msg == NULL))
    return 1;
  unsigned char pkb[32], sigb[64];
  memcpy(pkb, pk, 32);
  memcpy(sigb, sig, 64);
  unsigned char *msgb = NULL;
  if (mlen > 0) {
    msgb = (unsigned char *)malloc((size_t)mlen);
    if (msgb == NULL) return 1;
    memcpy(msgb, msg, (size_t)mlen);
  }
  sa_cx_ed_pt a_pt, r_pt;
  int32_t rc;
  if (!sa_cx_ed_decode(&a_pt, pkb) || !sa_cx_ed_decode(&r_pt, sigb)) {
    rc = 1;
  } else {
    sa_cx_fe s;
    sa_cx_ed_of_le(s, sigb + 32);
    if (sa_cx_fe_cmp(s, sa_cx_ed_l) >= 0) {
      rc = 0;
    } else {
      sa_cx_sha512_ctx c;
      unsigned char hash[64];
      sa_cx_sha512_init(&c);
      sa_cx_sha512_update(&c, sigb, 32);
      sa_cx_sha512_update(&c, pkb, 32);
      if (mlen > 0) sa_cx_sha512_update(&c, msgb, (size_t)mlen);
      sa_cx_sha512_final(&c, hash);
      sa_cx_fe k;
      sa_cx_ed_scalar_reduce512(k, hash);
      sa_cx_ed_pt base, lhs, ka, rhs;
      sa_cx_ed_base(&base);
      sa_cx_ed_pt_mul(&lhs, s, &base);
      sa_cx_ed_pt_mul(&ka, k, &a_pt);
      sa_cx_ed_pt_add(&rhs, &r_pt, &ka);
      unsigned char lhs_enc[32], rhs_enc[32];
      sa_cx_ed_encode(lhs_enc, &lhs);
      sa_cx_ed_encode(rhs_enc, &rhs);
      if (memcmp(lhs_enc, rhs_enc, 32) == 0)
        *(uint32_t *)out_valid = 1;
      rc = 0;
    }
  }
  free(msgb);
  return rc;
}
|};
  if ecdsa_present then emit {|/* B-class ECDSA P-256 core helpers (muse 60335, order 4):
   sa_ecdsa_p256_sign/verify/verify_prehashed mirrored from
   lib/interp.ml over the generic-modulus 8x32-limb field core
   (sa_cx_fe_*, shared with the Ed25519 order) plus SHA-256 and
   HMAC-SHA256 for the RFC 6979 deterministic nonce.  Guard order
   mirrors the interpreter: sign null priv/out, negative mlen or
   null msg with mlen > 0 return 1 with out untouched, priv 0 or
   >= n returns 1; verify clears out_valid (u32) before its
   guards, an off-curve or out-of-field public key returns 1,
   r/s outside [1, n) or a failed equation returns 0 with
   valid=0, success returns 0 with valid=1.  Inputs are
   snapshotted before any out write, so out may alias priv/msg.
   No dependency beyond libc malloc/free/memcpy/memcmp/memset. */
static SA_UNUSED const sa_cx_fe sa_cx_ec_p = {
  0xffffffffu, 0xffffffffu, 0xffffffffu, 0x00000000u,
  0x00000000u, 0x00000000u, 0x00000001u, 0xffffffffu };
static SA_UNUSED const sa_cx_fe sa_cx_ec_b = {
  0x27d2604bu, 0x3bce3c3eu, 0xcc53b0f6u, 0x651d06b0u,
  0x769886bcu, 0xb3ebbd55u, 0xaa3a93e7u, 0x5ac635d8u };
static SA_UNUSED const sa_cx_fe sa_cx_ec_n = {
  0xfc632551u, 0xf3b9cac2u, 0xa7179e84u, 0xbce6faadu,
  0xffffffffu, 0xffffffffu, 0x00000000u, 0xffffffffu };
static SA_UNUSED const sa_cx_fe sa_cx_ec_gx = {
  0xd898c296u, 0xf4a13945u, 0x2deb33a0u, 0x77037d81u,
  0x63a440f2u, 0xf8bce6e5u, 0xe12c4247u, 0x6b17d1f2u };
static SA_UNUSED const sa_cx_fe sa_cx_ec_gy = {
  0x37bf51f5u, 0xcbb64068u, 0x6b315eceu, 0x2bce3357u,
  0x7c0f9e16u, 0x8ee7eb4au, 0xfe1a7f9bu, 0x4fe342e2u };
static SA_UNUSED const sa_cx_fe sa_cx_ec_p_minus_2 = {
  0xfffffffdu, 0xffffffffu, 0xffffffffu, 0x00000000u,
  0x00000000u, 0x00000000u, 0x00000001u, 0xffffffffu };
static SA_UNUSED const sa_cx_fe sa_cx_ec_n_minus_2 = {
  0xfc63254fu, 0xf3b9cac2u, 0xa7179e84u, 0xbce6faadu,
  0xffffffffu, 0xffffffffu, 0x00000000u, 0xffffffffu };
static SA_UNUSED void sa_cx_ec_of_be(sa_cx_fe a,
                                        const unsigned char *bytes) {
  for (int i = 0; i < 8; i++) {
    const unsigned char *o = bytes + (28 - 4 * i);
    a[i] = ((uint32_t)o[0] << 24) | ((uint32_t)o[1] << 16)
         | ((uint32_t)o[2] << 8) | (uint32_t)o[3];
  }
}
static SA_UNUSED void sa_cx_ec_to_be(unsigned char *bytes,
                                        const sa_cx_fe a) {
  for (int i = 0; i < 8; i++) {
    unsigned char *o = bytes + (28 - 4 * i);
    o[0] = (unsigned char)(a[i] >> 24);
    o[1] = (unsigned char)(a[i] >> 16);
    o[2] = (unsigned char)(a[i] >> 8);
    o[3] = (unsigned char)a[i];
  }
}
typedef struct { sa_cx_fe x, y, z; } sa_cx_ec_pt;
static SA_UNUSED void sa_cx_ec_pt_inf(sa_cx_ec_pt *r) {
  memset(r->x, 0, sizeof(r->x));
  memset(r->y, 0, sizeof(r->y));
  memset(r->z, 0, sizeof(r->z));
  r->x[0] = 1;
  r->y[0] = 1;
}
static SA_UNUSED void sa_cx_ec_double(sa_cx_ec_pt *r,
                                         const sa_cx_ec_pt *a) {
  if (sa_cx_fe_is_zero(a->z) || sa_cx_fe_is_zero(a->y)) {
    sa_cx_ec_pt_inf(r);
    return;
  }
  sa_cx_fe delta, gamma, beta, alpha, t, beta4, beta8, x3, z3;
  sa_cx_fe gamma2, gamma8, y3;
  sa_cx_fe_mulmod(delta, sa_cx_ec_p, a->z, a->z);
  sa_cx_fe_mulmod(gamma, sa_cx_ec_p, a->y, a->y);
  sa_cx_fe_mulmod(beta, sa_cx_ec_p, a->x, gamma);
  sa_cx_fe_submod(t, sa_cx_ec_p, a->x, delta);
  sa_cx_fe_addmod(alpha, sa_cx_ec_p, a->x, delta);
  sa_cx_fe_mulmod(t, sa_cx_ec_p, t, alpha);
  sa_cx_fe_addmod(alpha, sa_cx_ec_p, t, t);
  sa_cx_fe_addmod(alpha, sa_cx_ec_p, alpha, t);
  sa_cx_fe_addmod(beta4, sa_cx_ec_p, beta, beta);
  sa_cx_fe_addmod(beta4, sa_cx_ec_p, beta4, beta4);
  sa_cx_fe_addmod(beta8, sa_cx_ec_p, beta4, beta4);
  sa_cx_fe_mulmod(x3, sa_cx_ec_p, alpha, alpha);
  sa_cx_fe_submod(x3, sa_cx_ec_p, x3, beta8);
  sa_cx_fe_addmod(t, sa_cx_ec_p, a->y, a->z);
  sa_cx_fe_mulmod(z3, sa_cx_ec_p, t, t);
  sa_cx_fe_submod(z3, sa_cx_ec_p, z3, gamma);
  sa_cx_fe_submod(z3, sa_cx_ec_p, z3, delta);
  sa_cx_fe_mulmod(gamma2, sa_cx_ec_p, gamma, gamma);
  sa_cx_fe_addmod(gamma8, sa_cx_ec_p, gamma2, gamma2);
  sa_cx_fe_addmod(gamma8, sa_cx_ec_p, gamma8, gamma8);
  sa_cx_fe_addmod(gamma8, sa_cx_ec_p, gamma8, gamma8);
  sa_cx_fe_submod(y3, sa_cx_ec_p, beta4, x3);
  sa_cx_fe_mulmod(y3, sa_cx_ec_p, alpha, y3);
  sa_cx_fe_submod(y3, sa_cx_ec_p, y3, gamma8);
  sa_cx_fe_copy(r->x, x3);
  sa_cx_fe_copy(r->y, y3);
  sa_cx_fe_copy(r->z, z3);
}
static SA_UNUSED void sa_cx_ec_add_pt(sa_cx_ec_pt *r,
                                         const sa_cx_ec_pt *a,
                                         const sa_cx_ec_pt *b) {
  if (sa_cx_fe_is_zero(a->z)) { *r = *b; return; }
  if (sa_cx_fe_is_zero(b->z)) { *r = *a; return; }
  sa_cx_fe z1z1, z2z2, u1, u2, s1, s2, h;
  sa_cx_fe_mulmod(z1z1, sa_cx_ec_p, a->z, a->z);
  sa_cx_fe_mulmod(z2z2, sa_cx_ec_p, b->z, b->z);
  sa_cx_fe_mulmod(u1, sa_cx_ec_p, a->x, z2z2);
  sa_cx_fe_mulmod(u2, sa_cx_ec_p, b->x, z1z1);
  sa_cx_fe_mulmod(s1, sa_cx_ec_p, a->y, b->z);
  sa_cx_fe_mulmod(s1, sa_cx_ec_p, s1, z2z2);
  sa_cx_fe_mulmod(s2, sa_cx_ec_p, b->y, a->z);
  sa_cx_fe_mulmod(s2, sa_cx_ec_p, s2, z1z1);
  sa_cx_fe_submod(h, sa_cx_ec_p, u2, u1);
  if (sa_cx_fe_is_zero(h)) {
    if (sa_cx_fe_cmp(s1, s2) == 0) sa_cx_ec_double(r, a);
    else sa_cx_ec_pt_inf(r);
    return;
  }
  sa_cx_fe rr, h2, i_, j, v, x3, s1j, y3, zsum, z3, t;
  sa_cx_fe_submod(rr, sa_cx_ec_p, s2, s1);
  sa_cx_fe_addmod(rr, sa_cx_ec_p, rr, rr);
  sa_cx_fe_addmod(h2, sa_cx_ec_p, h, h);
  sa_cx_fe_mulmod(i_, sa_cx_ec_p, h2, h2);
  sa_cx_fe_mulmod(j, sa_cx_ec_p, h, i_);
  sa_cx_fe_mulmod(v, sa_cx_ec_p, u1, i_);
  sa_cx_fe_mulmod(x3, sa_cx_ec_p, rr, rr);
  sa_cx_fe_submod(x3, sa_cx_ec_p, x3, j);
  sa_cx_fe_addmod(t, sa_cx_ec_p, v, v);
  sa_cx_fe_submod(x3, sa_cx_ec_p, x3, t);
  sa_cx_fe_mulmod(s1j, sa_cx_ec_p, s1, j);
  sa_cx_fe_submod(y3, sa_cx_ec_p, v, x3);
  sa_cx_fe_mulmod(y3, sa_cx_ec_p, rr, y3);
  sa_cx_fe_addmod(t, sa_cx_ec_p, s1j, s1j);
  sa_cx_fe_submod(y3, sa_cx_ec_p, y3, t);
  sa_cx_fe_addmod(zsum, sa_cx_ec_p, a->z, b->z);
  sa_cx_fe_mulmod(z3, sa_cx_ec_p, zsum, zsum);
  sa_cx_fe_submod(z3, sa_cx_ec_p, z3, z1z1);
  sa_cx_fe_submod(z3, sa_cx_ec_p, z3, z2z2);
  sa_cx_fe_mulmod(z3, sa_cx_ec_p, z3, h);
  sa_cx_fe_copy(r->x, x3);
  sa_cx_fe_copy(r->y, y3);
  sa_cx_fe_copy(r->z, z3);
}
static SA_UNUSED void sa_cx_ec_mul_pt(sa_cx_ec_pt *r,
                                         const sa_cx_fe scalar,
                                         const sa_cx_ec_pt *pt) {
  sa_cx_ec_pt result, base = *pt;
  sa_cx_ec_pt_inf(&result);
  for (int i = 255; i >= 0; i--) {
    sa_cx_ec_double(&result, &result);
    if ((scalar[i / 32] >> (i % 32)) & 1u)
      sa_cx_ec_add_pt(&result, &result, &base);
  }
  *r = result;
}
static SA_UNUSED void sa_cx_ec_base(sa_cx_ec_pt *r) {
  sa_cx_fe_copy(r->x, sa_cx_ec_gx);
  sa_cx_fe_copy(r->y, sa_cx_ec_gy);
  memset(r->z, 0, sizeof(r->z));
  r->z[0] = 1;
}
/* x_aff mod n of a non-infinity point, interpreter shape:
   subtract n once when x_aff >= n */
static SA_UNUSED void sa_cx_ec_x_mod_n(sa_cx_fe r,
                                          const sa_cx_ec_pt *pt) {
  sa_cx_fe zinv, x_aff;
  sa_cx_fe_powmod(zinv, sa_cx_ec_p, pt->z, sa_cx_ec_p_minus_2);
  sa_cx_fe_mulmod(x_aff, sa_cx_ec_p, pt->x, zinv);
  sa_cx_fe_mulmod(x_aff, sa_cx_ec_p, x_aff, zinv);
  if (sa_cx_fe_cmp(x_aff, sa_cx_ec_n) >= 0)
    sa_cx_fe_sub_raw(r, x_aff, sa_cx_ec_n);
  else
    sa_cx_fe_copy(r, x_aff);
}
static SA_UNUSED const uint32_t sa_cx_sha256_k[64] = {
  0x428a2f98u, 0x71374491u, 0xb5c0fbcfu, 0xe9b5dba5u,
  0x3956c25bu, 0x59f111f1u, 0x923f82a4u, 0xab1c5ed5u,
  0xd807aa98u, 0x12835b01u, 0x243185beu, 0x550c7dc3u,
  0x72be5d74u, 0x80deb1feu, 0x9bdc06a7u, 0xc19bf174u,
  0xe49b69c1u, 0xefbe4786u, 0x0fc19dc6u, 0x240ca1ccu,
  0x2de92c6fu, 0x4a7484aau, 0x5cb0a9dcu, 0x76f988dau,
  0x983e5152u, 0xa831c66du, 0xb00327c8u, 0xbf597fc7u,
  0xc6e00bf3u, 0xd5a79147u, 0x06ca6351u, 0x14292967u,
  0x27b70a85u, 0x2e1b2138u, 0x4d2c6dfcu, 0x53380d13u,
  0x650a7354u, 0x766a0abbu, 0x81c2c92eu, 0x92722c85u,
  0xa2bfe8a1u, 0xa81a664bu, 0xc24b8b70u, 0xc76c51a3u,
  0xd192e819u, 0xd6990624u, 0xf40e3585u, 0x106aa070u,
  0x19a4c116u, 0x1e376c08u, 0x2748774cu, 0x34b0bcb5u,
  0x391c0cb3u, 0x4ed8aa4au, 0x5b9cca4fu, 0x682e6ff3u,
  0x748f82eeu, 0x78a5636fu, 0x84c87814u, 0x8cc70208u,
  0x90befffau, 0xa4506cebu, 0xbef9a3f7u, 0xc67178f2u };
typedef struct {
  uint32_t h[8];
  uint64_t len;
  unsigned char buf[64];
  size_t buflen;
} sa_cx_sha256_ctx;
static SA_UNUSED uint32_t sa_cx_rotr32(uint32_t x, int n) {
  return (x >> n) | (x << (32 - n));
}
static SA_UNUSED void sa_cx_sha256_block(sa_cx_sha256_ctx *c,
                                          const unsigned char *block) {
  uint32_t w[64];
  for (int t = 0; t < 16; t++)
    w[t] = ((uint32_t)block[4 * t] << 24)
         | ((uint32_t)block[4 * t + 1] << 16)
         | ((uint32_t)block[4 * t + 2] << 8)
         | (uint32_t)block[4 * t + 3];
  for (int t = 16; t < 64; t++) {
    uint32_t s0 = sa_cx_rotr32(w[t - 15], 7) ^ sa_cx_rotr32(w[t - 15], 18)
                ^ (w[t - 15] >> 3);
    uint32_t s1 = sa_cx_rotr32(w[t - 2], 17) ^ sa_cx_rotr32(w[t - 2], 19)
                ^ (w[t - 2] >> 10);
    w[t] = w[t - 16] + s0 + w[t - 7] + s1;
  }
  uint32_t a = c->h[0], b = c->h[1], cc = c->h[2], d = c->h[3];
  uint32_t e = c->h[4], f = c->h[5], g = c->h[6], hh = c->h[7];
  for (int t = 0; t < 64; t++) {
    uint32_t s1 = sa_cx_rotr32(e, 6) ^ sa_cx_rotr32(e, 11)
                ^ sa_cx_rotr32(e, 25);
    uint32_t ch = (e & f) ^ (~e & g);
    uint32_t t1 = hh + s1 + ch + sa_cx_sha256_k[t] + w[t];
    uint32_t s0 = sa_cx_rotr32(a, 2) ^ sa_cx_rotr32(a, 13)
                ^ sa_cx_rotr32(a, 22);
    uint32_t maj = (a & b) ^ (a & cc) ^ (b & cc);
    uint32_t t2 = s0 + maj;
    hh = g; g = f; f = e; e = d + t1;
    d = cc; cc = b; b = a; a = t1 + t2;
  }
  c->h[0] += a; c->h[1] += b; c->h[2] += cc; c->h[3] += d;
  c->h[4] += e; c->h[5] += f; c->h[6] += g; c->h[7] += hh;
}
static SA_UNUSED void sa_cx_sha256_init(sa_cx_sha256_ctx *c) {
  c->h[0] = 0x6a09e667u; c->h[1] = 0xbb67ae85u;
  c->h[2] = 0x3c6ef372u; c->h[3] = 0xa54ff53au;
  c->h[4] = 0x510e527fu; c->h[5] = 0x9b05688cu;
  c->h[6] = 0x1f83d9abu; c->h[7] = 0x5be0cd19u;
  c->len = 0;
  c->buflen = 0;
}
static SA_UNUSED void sa_cx_sha256_update(sa_cx_sha256_ctx *c,
                                           const unsigned char *data,
                                           size_t len) {
  c->len += len;
  while (len > 0) {
    size_t take = 64 - c->buflen;
    if (take > len) take = len;
    memcpy(c->buf + c->buflen, data, take);
    c->buflen += take;
    data += take;
    len -= take;
    if (c->buflen == 64) {
      sa_cx_sha256_block(c, c->buf);
      c->buflen = 0;
    }
  }
}
static SA_UNUSED void sa_cx_sha256_final(sa_cx_sha256_ctx *c,
                                          unsigned char *out) {
  uint64_t bitlen = c->len * 8;
  unsigned char pad = 0x80;
  sa_cx_sha256_update(c, &pad, 1);
  pad = 0;
  while (c->buflen != 56) sa_cx_sha256_update(c, &pad, 1);
  unsigned char lenb[8];
  for (int i = 0; i < 8; i++)
    lenb[i] = (unsigned char)(bitlen >> (8 * (7 - i)));
  /* feed length without counting it: buflen is 56, one block */
  memcpy(c->buf + 56, lenb, 8);
  sa_cx_sha256_block(c, c->buf);
  for (int i = 0; i < 8; i++) {
    out[4 * i] = (unsigned char)(c->h[i] >> 24);
    out[4 * i + 1] = (unsigned char)(c->h[i] >> 16);
    out[4 * i + 2] = (unsigned char)(c->h[i] >> 8);
    out[4 * i + 3] = (unsigned char)c->h[i];
  }
}
static SA_UNUSED void sa_cx_hmac_sha256(const unsigned char *key,
                                         size_t klen,
                                         const unsigned char *data,
                                         size_t dlen,
                                         unsigned char *out) {
  unsigned char kpad[64], digest[32];
  memset(kpad, 0, sizeof(kpad));
  if (klen > 64) {
    sa_cx_sha256_ctx c;
    sa_cx_sha256_init(&c);
    sa_cx_sha256_update(&c, key, klen);
    sa_cx_sha256_final(&c, digest);
    memcpy(kpad, digest, 32);
  } else if (klen > 0) {
    memcpy(kpad, key, klen);
  }
  sa_cx_sha256_ctx c;
  unsigned char pad[64];
  for (int i = 0; i < 64; i++) pad[i] = (unsigned char)(kpad[i] ^ 0x36);
  sa_cx_sha256_init(&c);
  sa_cx_sha256_update(&c, pad, 64);
  if (dlen > 0) sa_cx_sha256_update(&c, data, dlen);
  sa_cx_sha256_final(&c, digest);
  for (int i = 0; i < 64; i++) pad[i] = (unsigned char)(kpad[i] ^ 0x5c);
  sa_cx_sha256_init(&c);
  sa_cx_sha256_update(&c, pad, 64);
  sa_cx_sha256_update(&c, digest, 32);
  sa_cx_sha256_final(&c, out);
}
static SA_UNUSED int32_t sa_cx_ecdsa_sign(void *priv, void *msg,
                                           int64_t mlen, void *out) {
  if (priv == NULL || out == NULL || mlen < 0
      || (mlen > 0 && msg == NULL))
    return 1;
  unsigned char privb[32];
  memcpy(privb, priv, 32);
  sa_cx_fe privv;
  sa_cx_ec_of_be(privv, privb);
  if (sa_cx_fe_is_zero(privv)
      || sa_cx_fe_cmp(privv, sa_cx_ec_n) >= 0)
    return 1;
  unsigned char *msgb = NULL;
  if (mlen > 0) {
    msgb = (unsigned char *)malloc((size_t)mlen);
    if (msgb == NULL) return 1;
    memcpy(msgb, msg, (size_t)mlen);
  }
  sa_cx_sha256_ctx c;
  unsigned char digest[32];
  sa_cx_sha256_init(&c);
  if (mlen > 0) sa_cx_sha256_update(&c, msgb, (size_t)mlen);
  sa_cx_sha256_final(&c, digest);
  free(msgb);
  sa_cx_fe e;
  sa_cx_ec_of_be(e, digest);
  if (sa_cx_fe_cmp(e, sa_cx_ec_n) >= 0)
    sa_cx_fe_sub_raw(e, e, sa_cx_ec_n);
  unsigned char h1[32];
  sa_cx_ec_to_be(h1, e);
  unsigned char v[32], k[32], data[97];
  memset(v, 1, sizeof(v));
  memset(k, 0, sizeof(k));
  memcpy(data, v, 32);
  data[32] = 0;
  memcpy(data + 33, privb, 32);
  memcpy(data + 65, h1, 32);
  sa_cx_hmac_sha256(k, 32, data, 97, k);
  sa_cx_hmac_sha256(k, 32, v, 32, v);
  memcpy(data, v, 32);
  data[32] = 1;
  sa_cx_hmac_sha256(k, 32, data, 97, k);
  sa_cx_hmac_sha256(k, 32, v, 32, v);
  for (;;) {
    sa_cx_hmac_sha256(k, 32, v, 32, v);
    sa_cx_fe nonce;
    sa_cx_ec_of_be(nonce, v);
    int retry = 0;
    sa_cx_fe r, s;
    if (sa_cx_fe_is_zero(nonce)
        || sa_cx_fe_cmp(nonce, sa_cx_ec_n) >= 0) {
      retry = 1;
    } else {
      sa_cx_ec_pt base, pt;
      sa_cx_ec_base(&base);
      sa_cx_ec_mul_pt(&pt, nonce, &base);
      if (sa_cx_fe_is_zero(pt.z)) {
        retry = 1;
      } else {
        sa_cx_ec_x_mod_n(r, &pt);
        if (sa_cx_fe_is_zero(r)) {
          retry = 1;
        } else {
          sa_cx_fe kinv, t;
          sa_cx_fe_powmod(kinv, sa_cx_ec_n, nonce,
                          sa_cx_ec_n_minus_2);
          sa_cx_fe_mulmod(t, sa_cx_ec_n, r, privv);
          sa_cx_fe_addmod(t, sa_cx_ec_n, e, t);
          sa_cx_fe_mulmod(s, sa_cx_ec_n, kinv, t);
          if (sa_cx_fe_is_zero(s)) retry = 1;
        }
      }
    }
    if (!retry) {
      unsigned char sig[64];
      sa_cx_ec_to_be(sig, r);
      sa_cx_ec_to_be(sig + 32, s);
      memcpy(out, sig, 64);
      return 0;
    }
    memcpy(data, v, 32);
    data[32] = 0;
    sa_cx_hmac_sha256(k, 32, data, 33, k);
    sa_cx_hmac_sha256(k, 32, v, 32, v);
  }
}
/* -1 = invalid public key, else 0/1 verification outcome */
static SA_UNUSED int sa_cx_ecdsa_verify_digest(const unsigned char *pk,
                                                const unsigned char *digest,
                                                const unsigned char *sig) {
  sa_cx_fe qx, qy;
  sa_cx_ec_of_be(qx, pk);
  sa_cx_ec_of_be(qy, pk + 32);
  if (sa_cx_fe_cmp(qx, sa_cx_ec_p) >= 0
      || sa_cx_fe_cmp(qy, sa_cx_ec_p) >= 0)
    return -1;
  sa_cx_fe lhs, rhs, t;
  sa_cx_fe_mulmod(lhs, sa_cx_ec_p, qy, qy);
  sa_cx_fe_mulmod(rhs, sa_cx_ec_p, qx, qx);
  sa_cx_fe_mulmod(rhs, sa_cx_ec_p, rhs, qx);
  sa_cx_fe_addmod(t, sa_cx_ec_p, qx, qx);
  sa_cx_fe_addmod(t, sa_cx_ec_p, t, qx);
  sa_cx_fe_submod(rhs, sa_cx_ec_p, rhs, t);
  sa_cx_fe_addmod(rhs, sa_cx_ec_p, rhs, sa_cx_ec_b);
  if (sa_cx_fe_cmp(lhs, rhs) != 0) return -1;
  sa_cx_fe r, s;
  sa_cx_ec_of_be(r, sig);
  sa_cx_ec_of_be(s, sig + 32);
  if (sa_cx_fe_is_zero(r) || sa_cx_fe_cmp(r, sa_cx_ec_n) >= 0
      || sa_cx_fe_is_zero(s) || sa_cx_fe_cmp(s, sa_cx_ec_n) >= 0)
    return 0;
  sa_cx_fe e;
  sa_cx_ec_of_be(e, digest);
  if (sa_cx_fe_cmp(e, sa_cx_ec_n) >= 0)
    sa_cx_fe_sub_raw(e, e, sa_cx_ec_n);
  sa_cx_fe w, u1, u2;
  sa_cx_fe_powmod(w, sa_cx_ec_n, s, sa_cx_ec_n_minus_2);
  sa_cx_fe_mulmod(u1, sa_cx_ec_n, e, w);
  sa_cx_fe_mulmod(u2, sa_cx_ec_n, r, w);
  sa_cx_ec_pt base, qpt, p1, p2, pt;
  sa_cx_ec_base(&base);
  sa_cx_fe_copy(qpt.x, qx);
  sa_cx_fe_copy(qpt.y, qy);
  memset(qpt.z, 0, sizeof(qpt.z));
  qpt.z[0] = 1;
  sa_cx_ec_mul_pt(&p1, u1, &base);
  sa_cx_ec_mul_pt(&p2, u2, &qpt);
  sa_cx_ec_add_pt(&pt, &p1, &p2);
  if (sa_cx_fe_is_zero(pt.z)) return 0;
  sa_cx_fe vv;
  sa_cx_ec_x_mod_n(vv, &pt);
  return sa_cx_fe_cmp(vv, r) == 0 ? 1 : 0;
}
static SA_UNUSED int32_t sa_cx_ecdsa_verify(void *pk, void *msg,
                                             int64_t mlen, void *sig,
                                             void *out_valid) {
  if (out_valid == NULL) return 1;
  *(uint32_t *)out_valid = 0;
  if (pk == NULL || sig == NULL || mlen < 0
      || (mlen > 0 && msg == NULL))
    return 1;
  unsigned char pkb[64], sigb[64];
  memcpy(pkb, pk, 64);
  memcpy(sigb, sig, 64);
  unsigned char *msgb = NULL;
  if (mlen > 0) {
    msgb = (unsigned char *)malloc((size_t)mlen);
    if (msgb == NULL) return 1;
    memcpy(msgb, msg, (size_t)mlen);
  }
  sa_cx_sha256_ctx c;
  unsigned char digest[32];
  sa_cx_sha256_init(&c);
  if (mlen > 0) sa_cx_sha256_update(&c, msgb, (size_t)mlen);
  sa_cx_sha256_final(&c, digest);
  free(msgb);
  int valid = sa_cx_ecdsa_verify_digest(pkb, digest, sigb);
  if (valid < 0) return 1;
  if (valid) *(uint32_t *)out_valid = 1;
  return 0;
}
static SA_UNUSED int32_t sa_cx_ecdsa_verify_prehashed(void *pk,
                                                       void *digest,
                                                       void *sig,
                                                       void *out_valid) {
  if (out_valid == NULL) return 1;
  *(uint32_t *)out_valid = 0;
  if (pk == NULL || digest == NULL || sig == NULL) return 1;
  unsigned char pkb[64], digestb[32], sigb[64];
  memcpy(pkb, pk, 64);
  memcpy(digestb, digest, 32);
  memcpy(sigb, sig, 64);
  int valid = sa_cx_ecdsa_verify_digest(pkb, digestb, sigb);
  if (valid < 0) return 1;
  if (valid) *(uint32_t *)out_valid = 1;
  return 0;
}
|};
  let emit_core (s : func_sig) =
    let n = List.length s.params in
    let p i = Printf.sprintf "sa_p%d" i in
    let float_p i =
      match (List.nth s.params i).pty with
      | F64 | F32 -> Printf.sprintf "(double)%s" (p i)
      | _ -> Printf.sprintf "sa_f64((uint64_t)%s)" (p i)
    in
    let ptr_p i = Printf.sprintf "(void *)(uintptr_t)%s" (p i) in
    let int_p i = Printf.sprintf "(int64_t)(uintptr_t)%s" (p i) in
    let u64_p i = Printf.sprintf "(uint64_t)(uintptr_t)%s" (p i) in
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
      (* A-class expansion (muse 60270): helper calls mirror
         lib/interp.ml argument order and failure codes *)
      | "sa_net_ipv4_parse_ascii" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_net_ipv4_parse(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_net_ipv6_parse_ascii" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_net_ipv6_parse(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_net_socket_addr_v4_parse_ascii" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_net_sock_v4_parse(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_net_socket_addr_v6_parse_ascii" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_net_sock_v6_parse(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_net_ipv4_format_ascii" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_net_ipv4_format(%s, %s, %s, %s)"
                (ptr_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_net_ipv6_format_ascii" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_net_ipv6_format(%s, %s, %s, %s)"
                (ptr_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_net_socket_addr_v4_format_ascii" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_net_sock_v4_format(%s, %s, %s, %s)"
                (ptr_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_net_socket_addr_v6_format_ascii" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_net_sock_v6_format(%s, %s, %s, %s)"
                (ptr_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_base64url_encode" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_base64url_encode(%s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (u64_p 3) (ptr_p 4) )
      | "sa_base64url_decode" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_base64url_decode(%s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (u64_p 3) (ptr_p 4) )
      | "sa_b64dec" | "sa_b64dec_simd" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_b64dec(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_hexdec" | "sa_hexdec_simd" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_hexdec(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_mfind_u8" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mfind_u8(%s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) )
      | "sa_mfind_u32" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mfind_u32(%s, %s, (uint32_t)%s)"
                (ptr_p 0) (int_p 1) (u64_p 2) )
      | "sa_std_ws_frame_parse" when n >= 9 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_ws_frame_parse(%s, %s, %s, %s, %s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (ptr_p 3) (ptr_p 4)
                (ptr_p 5) (ptr_p 6) (ptr_p 7) (ptr_p 8) )
      | "sa_std_ws_unmask" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_ws_unmask(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_std_url_parse" when n >= 12 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_url_parse(%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (u64_p 3) (ptr_p 4)
                (ptr_p 5) (u64_p 6) (ptr_p 7) (ptr_p 8) (u64_p 9)
                (ptr_p 10) (ptr_p 11) )
      | "sa_time_get_full_year" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_time_get(%s, 0)" (int_p 0))
      | "sa_time_get_month" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_time_get(%s, 1)" (int_p 0))
      | "sa_time_get_date" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_time_get(%s, 2)" (int_p 0))
      | "sa_time_get_hours" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_time_get(%s, 3)" (int_p 0))
      | "sa_time_get_minutes" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_time_get(%s, 4)" (int_p 0))
      | "sa_time_get_seconds" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_time_get(%s, 5)" (int_p 0))
      | "sa_time_get_milliseconds" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_time_get(%s, 6)" (int_p 0))
      | "sa_time_get_day" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_time_get(%s, 7)" (int_p 0))
      | "sa_time_set_field" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_time_set_field(%s, %s, %s)"
                (int_p 0) (int_p 1) (int_p 2) )
      | "sa_time_iso_from_unix_ms" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_time_iso_handle(%s)" (int_p 0))
      | "sa_time_parse_iso" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_time_parse_iso(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_time_format_utc" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_time_format_utc_handle(%s, %s)"
                (int_p 0) (int_p 1) )
      | "sa_math_hypot" when n >= 2 ->
          (* interpreter algorithm, not libm hypot: overflow to inf *)
          Some
            ( [ Printf.sprintf "double sa_x = %s;" (float_p 0);
                Printf.sprintf "double sa_y = %s;" (float_p 1) ],
              "sqrt(sa_x * sa_x + sa_y * sa_y)" )
      | "sa_math_log2" when n >= 1 ->
          Some ([], Printf.sprintf "log(%s) / log(2.0)" (float_p 0))
      (* B-class DER family (muse 60335): helper calls mirror
         lib/interp.ml argument order and failure codes *)
      | "sa_ecdsa_p256_public_key_from_spki" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_der_ecdsa_from_spki(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_ed25519_public_key_from_spki" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_der_ed_from_spki(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_ed25519_seed_from_pkcs8" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_der_ed_seed_pkcs8(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) )
      | "sa_rsa_jwk_to_spki" when n >= 7 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_der_rsa_jwk_to_spki(%s, %s, %s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4)
                (int_p 5) (ptr_p 6) )
      | "sa_rsa_spki_to_jwk" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_der_rsa_spki_to_jwk(%s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4) )
      | "sa_x509_spki" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_der_x509_field(%s, %s, %s, %s, %s, 0)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4) )
      | "sa_x509_subject" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_der_x509_field(%s, %s, %s, %s, %s, 1)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4) )
      | "sa_x509_subject_cn" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_der_x509_subject_cn(%s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4) )
      | "sa_x509_public_key" when n >= 6 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_der_x509_public_key(%s, %s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4)
                (ptr_p 5) )
      (* B-class AES-GCM (muse 60335): helper call mirrors
         lib/interp.ml argument order and failure codes *)
      | "sa_aes_gcm_encrypt" when n >= 10 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_aes_gcm(%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, 1)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (ptr_p 3) (int_p 4)
                (ptr_p 5) (int_p 6) (ptr_p 7) (int_p 8) (ptr_p 9) )
      | "sa_aes_gcm_decrypt" when n >= 10 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_aes_gcm(%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, 0)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (ptr_p 3) (int_p 4)
                (ptr_p 5) (int_p 6) (ptr_p 7) (int_p 8) (ptr_p 9) )
      (* B-class Ed25519 (muse 60335): helper calls mirror
         lib/interp.ml argument order and failure codes *)
      | "sa_ed25519_public_key" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_ed_public_key(%s, %s)"
                (ptr_p 0) (ptr_p 1) )
      | "sa_ed25519_sign" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_ed_sign(%s, %s, %s, %s)"
                (ptr_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_ed25519_verify" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_ed_verify(%s, %s, %s, %s, %s)"
                (ptr_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) (ptr_p 4) )
      (* B-class ECDSA P-256 (muse 60335): helper calls mirror
         lib/interp.ml argument order and failure codes *)
      | "sa_ecdsa_p256_sign" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_ecdsa_sign(%s, %s, %s, %s)"
                (ptr_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_ecdsa_p256_verify" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_ecdsa_verify(%s, %s, %s, %s, %s)"
                (ptr_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) (ptr_p 4) )
      | "sa_ecdsa_p256_verify_prehashed" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_ecdsa_verify_prehashed(%s, %s, %s, %s)"
                (ptr_p 0) (ptr_p 1) (ptr_p 2) (ptr_p 3) )
      (* B-class RSA PKCS1 (muse 60335): helper calls mirror
         lib/interp.ml argument order and failure codes *)
      | "sa_rsa_pkcs1_verify" when n >= 8 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_rsa_pkcs1_verify(%s, %s, %s, %s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (int_p 2) (ptr_p 3) (int_p 4)
                (ptr_p 5) (int_p 6) (ptr_p 7) )
      | "sa_rsa_pkcs1_sign" when n >= 8 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_rsa_pkcs1_sign(%s, %s, %s, %s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (int_p 2) (ptr_p 3) (int_p 4)
                (ptr_p 5) (int_p 6) (ptr_p 7) )
      (* B-class bcrypt (muse 60335): helper calls mirror
         lib/interp.ml argument order and failure codes *)
      | "sa_bcrypt_hash" when n >= 6 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_bcrypt_hash(%s, %s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (int_p 2) (ptr_p 3) (int_p 4)
                (ptr_p 5) )
      | "sa_bcrypt_verify" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_bcrypt_verify(%s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4) )
      | name when List.mem_assoc name math_direct_externs ->
          let libm = List.assoc name math_direct_externs in
          (match name with
           | "sa_math_atan2" | "sa_math_pow" when n >= 2 ->
               Some
                 ( [],
                   Printf.sprintf "%s(%s, %s)" libm (float_p 0)
                     (float_p 1) )
           | "sa_math_frexp" when n >= 2 ->
               Some
                 ( [],
                   Printf.sprintf "frexp(%s, (int *)%s)" (float_p 0)
                     (ptr_p 1) )
           | _ when n >= 1 ->
               Some ([], Printf.sprintf "%s(%s)" libm (float_p 0))
           | _ -> None)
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
    @ (if core2_present then
         [ "sa_cx_slice"; "sa_cx_parse_ipv4"; "sa_cx_parse_port";
           "sa_cx_hex_group"; "sa_cx_split"; "sa_cx_expand_side";
           "sa_cx_parse_ipv6"; "sa_cx_parse_scope";
           "sa_cx_parse_ipv6_scoped"; "sa_cx_format_ipv6";
           "sa_cx_format_out"; "sa_cx_net_ipv4_parse";
           "sa_cx_net_ipv6_parse"; "sa_cx_net_sock_v4_parse";
           "sa_cx_net_sock_v6_parse"; "sa_cx_net_ipv4_format";
           "sa_cx_net_ipv6_format"; "sa_cx_net_sock_v4_format";
           "sa_cx_net_sock_v6_format"; "sa_cx_base64url_encode";
           "sa_cx_b64url_val"; "sa_cx_base64url_decode"; "sa_cx_b64dec";
           "sa_cx_hexdec"; "sa_cx_mfind_u8"; "sa_cx_mfind_u32";
           "sa_cx_ws_frame_parse"; "sa_cx_ws_unmask";
           "sa_cx_url_copy_out"; "sa_cx_url_parse_port";
           "sa_cx_url_parse"; "sa_cx_div_floor"; "sa_cx_mod_floor";
           "sa_cx_civil"; "sa_cx_civil_parts";
           "sa_cx_days_from_civil"; "sa_cx_time_get";
           "sa_cx_time_set_field"; "sa_cx_pad_num";
           "sa_cx_time_iso_handle"; "sa_cx_iso_take";
           "sa_cx_parse_iso_ms"; "sa_cx_time_parse_iso";
           "sa_cx_time_format_utc_handle" ]
       else [])
    @ (if der_present then
         [ "sa_cx_der_elem"; "sa_cx_der_read"; "sa_cx_der_top";
           "sa_cx_der_children"; "sa_cx_der_oid_is";
           "sa_cx_der_int_mag"; "sa_cx_der_rsa_public";
           "sa_cx_der_b64url_val"; "sa_cx_der_b64url_decode";
           "sa_cx_der_b64url_enc_len"; "sa_cx_der_b64url_encode";
           "sa_cx_der_write_out"; "sa_cx_der_cert_parts";
           "sa_cx_p256"; "sa_cx_p256_const"; "sa_cx_p256_cmp";
           "sa_cx_p256_add_raw"; "sa_cx_p256_sub_raw"; "sa_cx_p256_p";
           "sa_cx_p256_addmod"; "sa_cx_p256_submod";
           "sa_cx_p256_mulmod"; "sa_cx_p256_powmod";
           "sa_cx_p256_of_be"; "sa_cx_p256_to_be"; "sa_cx_p256_rhs";
           "sa_cx_p256_point_xy"; "sa_cx_der_ecdsa_from_spki";
           "sa_cx_der_ed_from_spki"; "sa_cx_der_ed_seed_pkcs8";
           "sa_cx_der_len_size"; "sa_cx_der_put_len";
           "sa_cx_der_int_content_len"; "sa_cx_der_rsa_jwk_to_spki";
           "sa_cx_der_rsa_spki_to_jwk"; "sa_cx_der_x509_field";
           "sa_cx_der_x509_subject_cn"; "sa_cx_der_x509_public_key" ]
       else [])
    @ (if rsa_present then
         [ "sa_cx_der_rsa_private"; "SA_CX_BN_LIMBS";
           "sa_cx_bn_limbs"; "sa_cx_bn_of_bytes";
           "sa_cx_bn_to_bytes"; "sa_cx_bn_cmp";
           "sa_cx_bn_sub_inplace"; "sa_cx_bn_mulmod";
           "sa_cx_bn_modexp"; "sa_cx_rsa_prefix";
           "sa_cx_rsa_emsa"; "sa_cx_rsa_pkcs1_verify";
           "sa_cx_rsa_pkcs1_sign" ]
       else [])
    @ (if bcrypt_present then
         [ "sa_cx_bcrypt_pi"; "sa_cx_bcrypt_state";
           "sa_cx_bcrypt_f"; "sa_cx_bcrypt_encrypt";
           "sa_cx_bcrypt_stream_word";
           "sa_cx_bcrypt_expand_salt";
           "sa_cx_bcrypt_expand_zero"; "sa_cx_bcrypt_alpha";
           "sa_cx_bcrypt_encode"; "sa_cx_bcrypt_b64val";
           "sa_cx_bcrypt_decode"; "sa_cx_bcrypt_ciphertext";
           "sa_cx_bcrypt_format"; "sa_cx_bcrypt_hash";
           "sa_cx_bcrypt_verify" ]
       else [])
    @ (if aes_present then
         [ "sa_cx_aes_sbox"; "sa_cx_aes_xtime"; "sa_cx_aes_expand";
           "sa_cx_aes_block"; "sa_cx_ghash_mul"; "sa_cx_ghash";
           "sa_cx_aes_gcm_crypt"; "sa_cx_aes_gcm" ]
       else [])
    @ (if ed_present || ecdsa_present then
         [ "sa_cx_fe"; "sa_cx_fe_cmp"; "sa_cx_fe_is_zero";
           "sa_cx_fe_copy"; "sa_cx_fe_add_raw"; "sa_cx_fe_sub_raw";
           "sa_cx_fe_addmod"; "sa_cx_fe_submod"; "sa_cx_fe_mulmod";
           "sa_cx_fe_powmod" ]
       else [])
    @ (if ed_present then
         [ "sa_cx_ed_p"; "sa_cx_ed_d"; "sa_cx_ed_i";
           "sa_cx_ed_l"; "sa_cx_ed_bx"; "sa_cx_ed_by";
           "sa_cx_ed_p_minus_2"; "sa_cx_ed_sqrt_exp"; "sa_cx_sha512_k";
           "sa_cx_sha512_ctx"; "sa_cx_rotr64"; "sa_cx_sha512_block";
           "sa_cx_sha512_init"; "sa_cx_sha512_update";
           "sa_cx_sha512_final"; "sa_cx_ed_of_le"; "sa_cx_ed_to_le";
           "sa_cx_ed_pt"; "sa_cx_ed_pt_add"; "sa_cx_ed_base";
           "sa_cx_ed_pt_mul"; "sa_cx_ed_encode"; "sa_cx_ed_decode";
           "sa_cx_ed_scalar_reduce512"; "sa_cx_ed_clamp";
           "sa_cx_ed_public_key_bytes"; "sa_cx_ed_public_key";
           "sa_cx_ed_sign"; "sa_cx_ed_verify" ]
       else [])
    @ (if ecdsa_present then
         [ "sa_cx_ec_p"; "sa_cx_ec_b"; "sa_cx_ec_n"; "sa_cx_ec_gx";
           "sa_cx_ec_gy"; "sa_cx_ec_p_minus_2"; "sa_cx_ec_n_minus_2";
           "sa_cx_ec_of_be"; "sa_cx_ec_to_be"; "sa_cx_ec_pt";
           "sa_cx_ec_pt_inf"; "sa_cx_ec_double"; "sa_cx_ec_add_pt";
           "sa_cx_ec_mul_pt"; "sa_cx_ec_base"; "sa_cx_ec_x_mod_n";
           "sa_cx_sha256_k"; "sa_cx_sha256_ctx"; "sa_cx_rotr32";
           "sa_cx_sha256_block"; "sa_cx_sha256_init";
           "sa_cx_sha256_update"; "sa_cx_sha256_final";
           "sa_cx_hmac_sha256"; "sa_cx_ecdsa_sign";
           "sa_cx_ecdsa_verify_digest"; "sa_cx_ecdsa_verify";
           "sa_cx_ecdsa_verify_prehashed" ]
       else [])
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
       else if
         (List.mem s.fname core_externs
          || List.mem_assoc s.fname math_direct_externs)
         && emit_core s
       then ()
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
