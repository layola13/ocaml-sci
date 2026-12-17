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
     x509 spki/subject/cn/public_key; the E-class multipart
     whole family (18 names, next_handle base 100000) and
     regex whole family (22 names, fs_next base 1000000,
     self-written BRE/ERE VM) and json whole family (64 names,
     fs_next base 1000000, node/buffer/writer/stream/scanner
     tables over the shared sa_cx_jparse_document parser);
     sa_math_* forward to libm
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
    "sa_bcrypt_hash"; "sa_bcrypt_verify";
    (* B-class unicode_normalize expansion (muse 60335, order 7):
       NFC/NFD/NFKC/NFKD mirrored from lib/interp.ml over the
       Unicode 15.0 tables in lib/unicode_data.ml, panic 1402
       on invalid form/UTF-8, no ICU link *)
    "sa_unicode_normalize";
    (* D-class whole-family expansion (muse 60582, no
       split): constant producers + nghttp2_version +
       packed/unpacked settings + buffer data/len/free
       8 families x 3 over a new sa_probe table beside
       sa_fmt, handles from the shared fs_next counter
       (base 1000000); claim texts verbatim *)
    "sa_std_quic_capabilities_json"; "sa_std_quic_constants_json";
    "sa_std_http3_constants_json"; "sa_std_dtls_status_json";
    "sa_std_tls_server_status_json"; "sa_std_http2_status_json";
    "sa_std_tls_client_status_json"; "sa_std_http2_constants_json";
    "sa_std_http2_get_default_settings_json";
    "sa_std_http2_sensitive_headers"; "sa_std_ws_client_status_json";
    "sa_std_http2_nghttp2_version_json";
    "sa_std_http2_get_packed_settings";
    "sa_std_http2_get_unpacked_settings_json"; "sa_std_quic_buffer_data";
    "sa_std_dtls_buffer_data"; "sa_std_tls_server_buffer_data";
    "sa_std_http2_buffer_data"; "sa_std_ws_client_buffer_data";
    "sa_std_tls_client_buffer_data"; "sa_std_tls_shaped_buffer_data";
    "sa_std_ssh_buffer_data"; "sa_std_quic_buffer_len";
    "sa_std_dtls_buffer_len"; "sa_std_tls_server_buffer_len";
    "sa_std_http2_buffer_len"; "sa_std_ws_client_buffer_len";
    "sa_std_tls_client_buffer_len"; "sa_std_tls_shaped_buffer_len";
    "sa_std_ssh_buffer_len"; "sa_std_quic_buffer_free";
    "sa_std_dtls_buffer_free"; "sa_std_tls_server_buffer_free";
    "sa_std_http2_buffer_free"; "sa_std_ws_client_buffer_free";
    "sa_std_tls_client_buffer_free"; "sa_std_tls_shaped_buffer_free";
    "sa_std_ssh_buffer_free";
    (* E-class multipart whole-family expansion (muse 60634,
       first of multipart/regex/json/toml/yaml, ts not
       mirrored): 18 names over the shared next_handle counter
       (base 100000, toml/yaml reuse), distinct from fs_next *)
    "sa_std_multipart_parse";
    "sa_std_multipart_free";
    "sa_std_multipart_count";
    "sa_std_multipart_part_name";
    "sa_std_multipart_part_filename";
    "sa_std_multipart_part_content_type";
    "sa_std_multipart_part_header";
    "sa_std_multipart_part_body";
    "sa_std_multipart_builder_new";
    "sa_std_multipart_builder_free";
    "sa_std_multipart_builder_add_field";
    "sa_std_multipart_builder_add_file";
    "sa_std_multipart_builder_boundary";
    "sa_std_multipart_builder_content_type";
    "sa_std_multipart_builder_finish";
    "sa_std_multipart_buffer_data";
    "sa_std_multipart_buffer_len";
    "sa_std_multipart_buffer_free";
    (* E-class regex whole-family expansion (muse 60634,
       second of multipart/regex/json/toml/yaml, ts not
       mirrored): 22 names over the shared fs_next counter
       (base 1000000, shared with the D-class probe family),
       self-written BRE/ERE instruction VM *)
    "sa_regex_compile";
    "sa_regex_match";
    "sa_regex_group_ptr";
    "sa_regex_group_len";
    "sa_regex_group_start";
    "sa_regex_group_count";
    "sa_regex_free";
    "sa_regex_match_free";
    "sa_regex_match_all";
    "sa_regex_match_list_count";
    "sa_regex_match_list_at";
    "sa_regex_match_list_free";
    "sa_regex_replace";
    "sa_regex_replace_all";
    "sa_regex_buffer_data";
    "sa_regex_buffer_len";
    "sa_regex_buffer_free";
    "sa_regex_split";
    "sa_regex_split_count";
    "sa_regex_split_ptr";
    "sa_regex_split_len";
    "sa_regex_split_free";
    (* E-class json whole-family expansion (muse 60634,
       third of multipart/regex/json/toml/yaml, ts not
       mirrored): 64 names over the shared fs_next counter
       (base 1000000, shared with the D-class probe and regex
       families), node/buffer/writer/stream/scanner tables *)
    "sa_json_array_get"; "sa_json_array_push_bool";
    "sa_json_array_push_f64"; "sa_json_array_push_i64";
    "sa_json_array_push_node"; "sa_json_array_push_null";
    "sa_json_array_push_string"; "sa_json_as_bool"; "sa_json_as_f64";
    "sa_json_as_i64"; "sa_json_buffer_data"; "sa_json_buffer_free";
    "sa_json_buffer_len"; "sa_json_free"; "sa_json_kind";
    "sa_json_object_get"; "sa_json_object_get_bool";
    "sa_json_object_get_f64"; "sa_json_object_get_i64";
    "sa_json_object_get_string"; "sa_json_object_key_at";
    "sa_json_object_remove"; "sa_json_object_set_bool";
    "sa_json_object_set_f64"; "sa_json_object_set_i64";
    "sa_json_object_set_node"; "sa_json_object_set_null";
    "sa_json_object_set_string"; "sa_json_parse";
    "sa_json_scanner_end_input"; "sa_json_scanner_feed";
    "sa_json_scanner_free"; "sa_json_scanner_new"; "sa_json_scanner_next";
    "sa_json_stream_free"; "sa_json_stream_get_slice_len";
    "sa_json_stream_get_slice_ptr"; "sa_json_stream_new";
    "sa_json_stream_next"; "sa_json_string_len"; "sa_json_string_ptr";
    "sa_json_stringify"; "sa_json_value_count";
    "sa_json_writer_begin_array"; "sa_json_writer_begin_object";
    "sa_json_writer_end_array"; "sa_json_writer_end_object";
    "sa_json_writer_field_bool"; "sa_json_writer_field_f64";
    "sa_json_writer_field_i64"; "sa_json_writer_field_node";
    "sa_json_writer_field_null"; "sa_json_writer_field_string";
    "sa_json_writer_finish"; "sa_json_writer_finish_buffer";
    "sa_json_writer_free"; "sa_json_writer_new";
    "sa_json_writer_object_field"; "sa_json_writer_write_bool";
    "sa_json_writer_write_f64"; "sa_json_writer_write_i64";
    "sa_json_writer_write_node"; "sa_json_writer_write_null";
    "sa_json_writer_write_string";
    (* E-class toml whole-family expansion (muse 60634,
       fourth of multipart/regex/json/toml/yaml, ts not
       mirrored): 29 names over the shared next_handle counter
       (base 100000, shared with multipart), TOML v1.0
       document model with strict scalar validation *)
    "sa_toml_parse";
    "sa_toml_new";
    "sa_toml_free";
    "sa_toml_last_error";
    "sa_toml_kind";
    "sa_toml_get_string";
    "sa_toml_get_datetime";
    "sa_toml_get_i64";
    "sa_toml_get_f64";
    "sa_toml_get_bool";
    "sa_toml_array_len";
    "sa_toml_table_len";
    "sa_toml_array_get_string";
    "sa_toml_array_get_i64";
    "sa_toml_table_key_at";
    "sa_toml_set_string";
    "sa_toml_set_datetime";
    "sa_toml_set_i64";
    "sa_toml_set_f64";
    "sa_toml_set_bool";
    "sa_toml_set_table";
    "sa_toml_array_push_string";
    "sa_toml_array_push_datetime";
    "sa_toml_array_push_i64";
    "sa_toml_array_push_f64";
    "sa_toml_array_push_bool";
    "sa_toml_array_push_table";
    "sa_toml_remove";
    "sa_toml_stringify";
    (* E-class yaml whole-family expansion (muse 60634,
       fifth and last of multipart/regex/json/toml/yaml, ts
       not mirrored): 31 names over the shared next_handle
       counter (base 100000, shared with multipart/toml),
       YAML 1.2 config subset with anchors/merge keys and
       multi-document streams *)
    "sa_yaml_parse";
    "sa_yaml_parse_at";
    "sa_yaml_count_documents";
    "sa_yaml_free";
    "sa_yaml_last_error";
    "sa_yaml_kind";
    "sa_yaml_get_string";
    "sa_yaml_get_i64";
    "sa_yaml_get_f64";
    "sa_yaml_get_bool";
    "sa_yaml_array_len";
    "sa_yaml_table_len";
    "sa_yaml_array_get_string";
    "sa_yaml_array_get_i64";
    "sa_yaml_table_key_at";
    "sa_yaml_new";
    "sa_yaml_set_string";
    "sa_yaml_set_i64";
    "sa_yaml_set_f64";
    "sa_yaml_set_bool";
    "sa_yaml_set_null";
    "sa_yaml_set_table";
    "sa_yaml_remove";
    "sa_yaml_array_push_string";
    "sa_yaml_array_push_i64";
    "sa_yaml_array_push_f64";
    "sa_yaml_array_push_bool";
    "sa_yaml_array_push_null";
    "sa_yaml_array_push_table";
    "sa_yaml_stringify";
    "sa_yaml_to_json";
    (* F-class compress whole-family expansion (inventory
       order 1): 6 names over the shared next_handle counter
       (base 100000, shared with multipart/toml/yaml),
       stored-block gzip/zlib/deflate mirrored from
       lib/interp.ml, no -lz *)
    "sa_std_compress_supported";
    "sa_std_compress_encode";
    "sa_std_compress_decode";
    "sa_std_compress_buffer_data";
    "sa_std_compress_buffer_len";
    "sa_std_compress_buffer_free";
    (* F-class cookie whole-family expansion (muse 61117 order 2):
       43 names over the shared next_handle counter (base 100000),
       RFC 6265 value + jar layers mirrored from lib/interp.ml,
       jar_save/jar_load real Netscape file IO *)
    "sa_cookie_last_error";
    "sa_cookie_parse_set_cookie";
    "sa_cookie_new";
    "sa_cookie_free";
    "sa_cookie_name";
    "sa_cookie_value";
    "sa_cookie_domain";
    "sa_cookie_path";
    "sa_cookie_serialize";
    "sa_cookie_serialize_pair";
    "sa_cookie_expires";
    "sa_cookie_max_age";
    "sa_cookie_flags";
    "sa_cookie_same_site";
    "sa_cookie_is_host_only";
    "sa_cookie_set_domain";
    "sa_cookie_set_path";
    "sa_cookie_set_expires";
    "sa_cookie_set_max_age";
    "sa_cookie_clear_expiry";
    "sa_cookie_set_secure";
    "sa_cookie_set_http_only";
    "sa_cookie_set_partitioned";
    "sa_cookie_set_same_site";
    "sa_cookie_is_expired";
    "sa_cookie_domain_match";
    "sa_cookie_path_match";
    "sa_cookie_header_pair_count";
    "sa_cookie_header_pair_at";
    "sa_cookie_jar_new";
    "sa_cookie_jar_free";
    "sa_cookie_jar_set_policy";
    "sa_cookie_jar_policy";
    "sa_cookie_jar_store";
    "sa_cookie_jar_header";
    "sa_cookie_jar_count";
    "sa_cookie_jar_at";
    "sa_cookie_jar_clear";
    "sa_cookie_jar_evict_expired";
    "sa_cookie_jar_save";
    "sa_cookie_jar_load";
    "sa_cookie_jar_request_header";
    "sa_cookie_jar_store_response";
    (* F-class crypto_rest whole-family expansion (muse 61117
       order 3): the inventory 23 names plus buf_length
       (string-group read arm of the hash handle trio)
       mirrored from lib/interp.ml -- digests/hmac/pbkdf2/
       hkdf/random/timing-equal/pem/x509_validity/ecdsa-sig-
       convert/rsa-oaep-decrypt/rsa-keygen plus hash_new/
       hash_update/hash_digest/buf_length over the shared
       next_handle counter (base 100000) *)
    "sa_md5";
    "sa_sha1";
    "sa_sha256";
    "sa_sha384";
    "sa_sha512";
    "sa_hmac_sha1";
    "sa_hmac_sha256";
    "sa_hmac_sha512";
    "sa_hmac_sha1_hex";
    "sa_hmac_sha256_hex";
    "sa_pbkdf2_hmac_sha256";
    "sa_hkdf_sha256";
    "sa_crypto_random_bytes";
    "sa_crypto_timing_safe_equal";
    "sa_pem_decode";
    "sa_x509_validity";
    "sa_ecdsa_signature_der_to_raw";
    "sa_ecdsa_signature_raw_to_der";
    "sa_rsa_oaep_sha256_decrypt";
    "sa_rsa_generate_keypair";
    "hash_new";
    "hash_update";
    "hash_digest";
    "buf_length" ]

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

(* B-class unicode_normalize name whose core definition needs the
   sa_cx_uni_* helper block (tables + logic) *)
let unicode_externs = [ "sa_unicode_normalize" ]

(* D-class names whose core definition needs the
   sa_cx_probe_*/sa_fs_* helper block *)
let probe_externs =
  [ "sa_std_quic_capabilities_json";
    "sa_std_quic_constants_json";
    "sa_std_http3_constants_json";
    "sa_std_dtls_status_json";
    "sa_std_tls_server_status_json";
    "sa_std_http2_status_json";
    "sa_std_tls_client_status_json";
    "sa_std_http2_constants_json";
    "sa_std_http2_get_default_settings_json";
    "sa_std_http2_sensitive_headers";
    "sa_std_ws_client_status_json";
    "sa_std_http2_nghttp2_version_json";
    "sa_std_http2_get_packed_settings";
    "sa_std_http2_get_unpacked_settings_json";
    "sa_std_quic_buffer_data";
    "sa_std_dtls_buffer_data";
    "sa_std_tls_server_buffer_data";
    "sa_std_http2_buffer_data";
    "sa_std_ws_client_buffer_data";
    "sa_std_tls_client_buffer_data";
    "sa_std_tls_shaped_buffer_data";
    "sa_std_ssh_buffer_data";
    "sa_std_quic_buffer_len";
    "sa_std_dtls_buffer_len";
    "sa_std_tls_server_buffer_len";
    "sa_std_http2_buffer_len";
    "sa_std_ws_client_buffer_len";
    "sa_std_tls_client_buffer_len";
    "sa_std_tls_shaped_buffer_len";
    "sa_std_ssh_buffer_len";
    "sa_std_quic_buffer_free";
    "sa_std_dtls_buffer_free";
    "sa_std_tls_server_buffer_free";
    "sa_std_http2_buffer_free";
    "sa_std_ws_client_buffer_free";
    "sa_std_tls_client_buffer_free";
    "sa_std_tls_shaped_buffer_free";
    "sa_std_ssh_buffer_free" ]

(* E-class multipart names whose core definition needs the
   sa_cx_mp_*/sa_nh_* helper block *)
let multipart_externs =
  [ "sa_std_multipart_parse";
    "sa_std_multipart_free";
    "sa_std_multipart_count";
    "sa_std_multipart_part_name";
    "sa_std_multipart_part_filename";
    "sa_std_multipart_part_content_type";
    "sa_std_multipart_part_header";
    "sa_std_multipart_part_body";
    "sa_std_multipart_builder_new";
    "sa_std_multipart_builder_free";
    "sa_std_multipart_builder_add_field";
    "sa_std_multipart_builder_add_file";
    "sa_std_multipart_builder_boundary";
    "sa_std_multipart_builder_content_type";
    "sa_std_multipart_builder_finish";
    "sa_std_multipart_buffer_data";
    "sa_std_multipart_buffer_len";
    "sa_std_multipart_buffer_free" ]

(* E-class regex names whose core definition needs the
   sa_cx_rx_*/sa_fs_* helper block *)
let regex_externs =
  [ "sa_regex_compile";
    "sa_regex_match";
    "sa_regex_group_ptr";
    "sa_regex_group_len";
    "sa_regex_group_start";
    "sa_regex_group_count";
    "sa_regex_free";
    "sa_regex_match_free";
    "sa_regex_match_all";
    "sa_regex_match_list_count";
    "sa_regex_match_list_at";
    "sa_regex_match_list_free";
    "sa_regex_replace";
    "sa_regex_replace_all";
    "sa_regex_buffer_data";
    "sa_regex_buffer_len";
    "sa_regex_buffer_free";
    "sa_regex_split";
    "sa_regex_split_count";
    "sa_regex_split_ptr";
    "sa_regex_split_len";
    "sa_regex_split_free" ]

(* E-class json names whose core definition needs the
   sa_cx_json_*/sa_fs_* helper block *)
let json_externs =
  [
    "sa_json_array_get"; "sa_json_array_push_bool";
    "sa_json_array_push_f64"; "sa_json_array_push_i64";
    "sa_json_array_push_node"; "sa_json_array_push_null";
    "sa_json_array_push_string"; "sa_json_as_bool"; "sa_json_as_f64";
    "sa_json_as_i64"; "sa_json_buffer_data"; "sa_json_buffer_free";
    "sa_json_buffer_len"; "sa_json_free"; "sa_json_kind";
    "sa_json_object_get"; "sa_json_object_get_bool";
    "sa_json_object_get_f64"; "sa_json_object_get_i64";
    "sa_json_object_get_string"; "sa_json_object_key_at";
    "sa_json_object_remove"; "sa_json_object_set_bool";
    "sa_json_object_set_f64"; "sa_json_object_set_i64";
    "sa_json_object_set_node"; "sa_json_object_set_null";
    "sa_json_object_set_string"; "sa_json_parse";
    "sa_json_scanner_end_input"; "sa_json_scanner_feed";
    "sa_json_scanner_free"; "sa_json_scanner_new"; "sa_json_scanner_next";
    "sa_json_stream_free"; "sa_json_stream_get_slice_len";
    "sa_json_stream_get_slice_ptr"; "sa_json_stream_new";
    "sa_json_stream_next"; "sa_json_string_len"; "sa_json_string_ptr";
    "sa_json_stringify"; "sa_json_value_count";
    "sa_json_writer_begin_array"; "sa_json_writer_begin_object";
    "sa_json_writer_end_array"; "sa_json_writer_end_object";
    "sa_json_writer_field_bool"; "sa_json_writer_field_f64";
    "sa_json_writer_field_i64"; "sa_json_writer_field_node";
    "sa_json_writer_field_null"; "sa_json_writer_field_string";
    "sa_json_writer_finish"; "sa_json_writer_finish_buffer";
    "sa_json_writer_free"; "sa_json_writer_new";
    "sa_json_writer_object_field"; "sa_json_writer_write_bool";
    "sa_json_writer_write_f64"; "sa_json_writer_write_i64";
    "sa_json_writer_write_node"; "sa_json_writer_write_null";
    "sa_json_writer_write_string" ]

(* E-class toml names whose core definition needs the
   sa_cx_toml_*/sa_cx_t*/sa_nh_* helper block *)
let toml_externs =
  [ "sa_toml_parse";
    "sa_toml_new";
    "sa_toml_free";
    "sa_toml_last_error";
    "sa_toml_kind";
    "sa_toml_get_string";
    "sa_toml_get_datetime";
    "sa_toml_get_i64";
    "sa_toml_get_f64";
    "sa_toml_get_bool";
    "sa_toml_array_len";
    "sa_toml_table_len";
    "sa_toml_array_get_string";
    "sa_toml_array_get_i64";
    "sa_toml_table_key_at";
    "sa_toml_set_string";
    "sa_toml_set_datetime";
    "sa_toml_set_i64";
    "sa_toml_set_f64";
    "sa_toml_set_bool";
    "sa_toml_set_table";
    "sa_toml_array_push_string";
    "sa_toml_array_push_datetime";
    "sa_toml_array_push_i64";
    "sa_toml_array_push_f64";
    "sa_toml_array_push_bool";
    "sa_toml_array_push_table";
    "sa_toml_remove";
    "sa_toml_stringify" ]

(* E-class yaml names whose core definition needs the
   sa_cx_y*/sa_cx_yaml_*/sa_nh_* helper block *)
let yaml_externs =
  [ "sa_yaml_parse";
    "sa_yaml_parse_at";
    "sa_yaml_count_documents";
    "sa_yaml_free";
    "sa_yaml_last_error";
    "sa_yaml_kind";
    "sa_yaml_get_string";
    "sa_yaml_get_i64";
    "sa_yaml_get_f64";
    "sa_yaml_get_bool";
    "sa_yaml_array_len";
    "sa_yaml_table_len";
    "sa_yaml_array_get_string";
    "sa_yaml_array_get_i64";
    "sa_yaml_table_key_at";
    "sa_yaml_new";
    "sa_yaml_set_string";
    "sa_yaml_set_i64";
    "sa_yaml_set_f64";
    "sa_yaml_set_bool";
    "sa_yaml_set_null";
    "sa_yaml_set_table";
    "sa_yaml_remove";
    "sa_yaml_array_push_string";
    "sa_yaml_array_push_i64";
    "sa_yaml_array_push_f64";
    "sa_yaml_array_push_bool";
    "sa_yaml_array_push_null";
    "sa_yaml_array_push_table";
    "sa_yaml_stringify";
    "sa_yaml_to_json" ]

(* F-class compress names whose core definition needs the
   sa_cx_comp_*/sa_nh_* helper block *)
let compress_externs =
  [ "sa_std_compress_supported";
    "sa_std_compress_encode";
    "sa_std_compress_decode";
    "sa_std_compress_buffer_data";
    "sa_std_compress_buffer_len";
    "sa_std_compress_buffer_free" ]

(* F-class cookie names whose core definition needs the
   sa_cx_ck_*/sa_cx_cookie_*/sa_cx_jar_* helper block *)
let cookie_externs =
  [ "sa_cookie_last_error";
    "sa_cookie_parse_set_cookie";
    "sa_cookie_new";
    "sa_cookie_free";
    "sa_cookie_name";
    "sa_cookie_value";
    "sa_cookie_domain";
    "sa_cookie_path";
    "sa_cookie_serialize";
    "sa_cookie_serialize_pair";
    "sa_cookie_expires";
    "sa_cookie_max_age";
    "sa_cookie_flags";
    "sa_cookie_same_site";
    "sa_cookie_is_host_only";
    "sa_cookie_set_domain";
    "sa_cookie_set_path";
    "sa_cookie_set_expires";
    "sa_cookie_set_max_age";
    "sa_cookie_clear_expiry";
    "sa_cookie_set_secure";
    "sa_cookie_set_http_only";
    "sa_cookie_set_partitioned";
    "sa_cookie_set_same_site";
    "sa_cookie_is_expired";
    "sa_cookie_domain_match";
    "sa_cookie_path_match";
    "sa_cookie_header_pair_count";
    "sa_cookie_header_pair_at";
    "sa_cookie_jar_new";
    "sa_cookie_jar_free";
    "sa_cookie_jar_set_policy";
    "sa_cookie_jar_policy";
    "sa_cookie_jar_store";
    "sa_cookie_jar_header";
    "sa_cookie_jar_count";
    "sa_cookie_jar_at";
    "sa_cookie_jar_clear";
    "sa_cookie_jar_evict_expired";
    "sa_cookie_jar_save";
    "sa_cookie_jar_load";
    "sa_cookie_jar_request_header";
    "sa_cookie_jar_store_response" ]

(* F-class crypto_rest names whose core definition needs the
   sa_cx_cr_* helper block (plus sa_cx_der_* for pem/x509/sig
   and sa_cx_bn_* for the rsa names) *)
let crypto_externs =
  [ "sa_md5";
    "sa_sha1";
    "sa_sha256";
    "sa_sha384";
    "sa_sha512";
    "sa_hmac_sha1";
    "sa_hmac_sha256";
    "sa_hmac_sha512";
    "sa_hmac_sha1_hex";
    "sa_hmac_sha256_hex";
    "sa_pbkdf2_hmac_sha256";
    "sa_hkdf_sha256";
    "sa_crypto_random_bytes";
    "sa_crypto_timing_safe_equal";
    "sa_pem_decode";
    "sa_x509_validity";
    "sa_ecdsa_signature_der_to_raw";
    "sa_ecdsa_signature_raw_to_der";
    "sa_rsa_oaep_sha256_decrypt";
    "sa_rsa_generate_keypair";
    "hash_new";
    "hash_update";
    "hash_digest";
    "buf_length" ]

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
    "atoi"; "strtod"; "fopen"; "fclose"; "fread"; "time";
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
           does not declare, and zero as the integer literal 0/-0,
           whose sign C drops on conversion to double; emit the
           exact bit pattern for both instead *)
        (match classify_float f with
         | FP_infinite | FP_nan | FP_zero ->
             Printf.sprintf "((uint64_t)0x%LxULL)" (Int64.bits_of_float f)
         | FP_normal | FP_subnormal ->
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
    || List.exists (fun s -> List.mem s.fname crypto_externs) externs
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
  let unicode_present =
    List.exists (fun s -> List.mem s.fname unicode_externs) externs
  in
  if unicode_present then emit {|/* B-class unicode_normalize core helpers (muse 60335, order 7):
   sa_unicode_normalize mirrored from lib/interp.ml over the
   Unicode 15.0 tables in lib/unicode_data.ml (decomposition
   fully expanded, Hangul algorithmic, canonical ordering,
   primary composition with the interpreter's blocking rule).
   len <= 0 returns 0 before form validation; invalid form or
   invalid UTF-8 panics 1402 (exit 128 + (1402 & 127) = 250,
   same as the interpreter); two-pass: cap < needed or null out
   writes nothing and returns needed.  Null text with len > 0
   panics 1402 where the interpreter raises a runtime error
   (both loud exits, no silent wrong answer).  No dependency
   beyond libc stdlib/string; ICU is not linked. */
static SA_UNUSED const uint32_t sa_cx_uni_canon_entries[6183] = {
  192, 0, 2, 193, 2, 2, 194, 4, 2, 195, 6, 2, 196, 8, 2, 197, 10, 2, 199,
  12, 2, 200, 14, 2, 201, 16, 2, 202, 18, 2, 203, 20, 2, 204, 22, 2, 205,
  24, 2, 206, 26, 2, 207, 28, 2, 209, 30, 2, 210, 32, 2, 211, 34, 2, 212,
  36, 2, 213, 38, 2, 214, 40, 2, 217, 42, 2, 218, 44, 2, 219, 46, 2, 220,
  48, 2, 221, 50, 2, 224, 52, 2, 225, 54, 2, 226, 56, 2, 227, 58, 2, 228,
  60, 2, 229, 62, 2, 231, 64, 2, 232, 66, 2, 233, 68, 2, 234, 70, 2, 235,
  72, 2, 236, 74, 2, 237, 76, 2, 238, 78, 2, 239, 80, 2, 241, 82, 2, 242,
  84, 2, 243, 86, 2, 244, 88, 2, 245, 90, 2, 246, 92, 2, 249, 94, 2, 250,
  96, 2, 251, 98, 2, 252, 100, 2, 253, 102, 2, 255, 104, 2, 256, 106, 2,
  257, 108, 2, 258, 110, 2, 259, 112, 2, 260, 114, 2, 261, 116, 2, 262, 118,
  2, 263, 120, 2, 264, 122, 2, 265, 124, 2, 266, 126, 2, 267, 128, 2, 268,
  130, 2, 269, 132, 2, 270, 134, 2, 271, 136, 2, 274, 138, 2, 275, 140, 2,
  276, 142, 2, 277, 144, 2, 278, 146, 2, 279, 148, 2, 280, 150, 2, 281, 152,
  2, 282, 154, 2, 283, 156, 2, 284, 158, 2, 285, 160, 2, 286, 162, 2, 287,
  164, 2, 288, 166, 2, 289, 168, 2, 290, 170, 2, 291, 172, 2, 292, 174, 2,
  293, 176, 2, 296, 178, 2, 297, 180, 2, 298, 182, 2, 299, 184, 2, 300, 186,
  2, 301, 188, 2, 302, 190, 2, 303, 192, 2, 304, 194, 2, 308, 196, 2, 309,
  198, 2, 310, 200, 2, 311, 202, 2, 313, 204, 2, 314, 206, 2, 315, 208, 2,
  316, 210, 2, 317, 212, 2, 318, 214, 2, 323, 216, 2, 324, 218, 2, 325, 220,
  2, 326, 222, 2, 327, 224, 2, 328, 226, 2, 332, 228, 2, 333, 230, 2, 334,
  232, 2, 335, 234, 2, 336, 236, 2, 337, 238, 2, 340, 240, 2, 341, 242, 2,
  342, 244, 2, 343, 246, 2, 344, 248, 2, 345, 250, 2, 346, 252, 2, 347, 254,
  2, 348, 256, 2, 349, 258, 2, 350, 260, 2, 351, 262, 2, 352, 264, 2, 353,
  266, 2, 354, 268, 2, 355, 270, 2, 356, 272, 2, 357, 274, 2, 360, 276, 2,
  361, 278, 2, 362, 280, 2, 363, 282, 2, 364, 284, 2, 365, 286, 2, 366, 288,
  2, 367, 290, 2, 368, 292, 2, 369, 294, 2, 370, 296, 2, 371, 298, 2, 372,
  300, 2, 373, 302, 2, 374, 304, 2, 375, 306, 2, 376, 308, 2, 377, 310, 2,
  378, 312, 2, 379, 314, 2, 380, 316, 2, 381, 318, 2, 382, 320, 2, 416, 322,
  2, 417, 324, 2, 431, 326, 2, 432, 328, 2, 461, 330, 2, 462, 332, 2, 463,
  334, 2, 464, 336, 2, 465, 338, 2, 466, 340, 2, 467, 342, 2, 468, 344, 2,
  469, 346, 3, 470, 349, 3, 471, 352, 3, 472, 355, 3, 473, 358, 3, 474, 361,
  3, 475, 364, 3, 476, 367, 3, 478, 370, 3, 479, 373, 3, 480, 376, 3, 481,
  379, 3, 482, 382, 2, 483, 384, 2, 486, 386, 2, 487, 388, 2, 488, 390, 2,
  489, 392, 2, 490, 394, 2, 491, 396, 2, 492, 398, 3, 493, 401, 3, 494, 404,
  2, 495, 406, 2, 496, 408, 2, 500, 410, 2, 501, 412, 2, 504, 414, 2, 505,
  416, 2, 506, 418, 3, 507, 421, 3, 508, 424, 2, 509, 426, 2, 510, 428, 2,
  511, 430, 2, 512, 432, 2, 513, 434, 2, 514, 436, 2, 515, 438, 2, 516, 440,
  2, 517, 442, 2, 518, 444, 2, 519, 446, 2, 520, 448, 2, 521, 450, 2, 522,
  452, 2, 523, 454, 2, 524, 456, 2, 525, 458, 2, 526, 460, 2, 527, 462, 2,
  528, 464, 2, 529, 466, 2, 530, 468, 2, 531, 470, 2, 532, 472, 2, 533, 474,
  2, 534, 476, 2, 535, 478, 2, 536, 480, 2, 537, 482, 2, 538, 484, 2, 539,
  486, 2, 542, 488, 2, 543, 490, 2, 550, 492, 2, 551, 494, 2, 552, 496, 2,
  553, 498, 2, 554, 500, 3, 555, 503, 3, 556, 506, 3, 557, 509, 3, 558, 512,
  2, 559, 514, 2, 560, 516, 3, 561, 519, 3, 562, 522, 2, 563, 524, 2, 832,
  526, 1, 833, 527, 1, 835, 528, 1, 836, 529, 2, 884, 531, 1, 894, 532, 1,
  901, 533, 2, 902, 535, 2, 903, 537, 1, 904, 538, 2, 905, 540, 2, 906, 542,
  2, 908, 544, 2, 910, 546, 2, 911, 548, 2, 912, 550, 3, 938, 553, 2, 939,
  555, 2, 940, 557, 2, 941, 559, 2, 942, 561, 2, 943, 563, 2, 944, 565, 3,
  970, 568, 2, 971, 570, 2, 972, 572, 2, 973, 574, 2, 974, 576, 2, 979, 578,
  2, 980, 580, 2, 1024, 582, 2, 1025, 584, 2, 1027, 586, 2, 1031, 588, 2,
  1036, 590, 2, 1037, 592, 2, 1038, 594, 2, 1049, 596, 2, 1081, 598, 2,
  1104, 600, 2, 1105, 602, 2, 1107, 604, 2, 1111, 606, 2, 1116, 608, 2,
  1117, 610, 2, 1118, 612, 2, 1142, 614, 2, 1143, 616, 2, 1217, 618, 2,
  1218, 620, 2, 1232, 622, 2, 1233, 624, 2, 1234, 626, 2, 1235, 628, 2,
  1238, 630, 2, 1239, 632, 2, 1242, 634, 2, 1243, 636, 2, 1244, 638, 2,
  1245, 640, 2, 1246, 642, 2, 1247, 644, 2, 1250, 646, 2, 1251, 648, 2,
  1252, 650, 2, 1253, 652, 2, 1254, 654, 2, 1255, 656, 2, 1258, 658, 2,
  1259, 660, 2, 1260, 662, 2, 1261, 664, 2, 1262, 666, 2, 1263, 668, 2,
  1264, 670, 2, 1265, 672, 2, 1266, 674, 2, 1267, 676, 2, 1268, 678, 2,
  1269, 680, 2, 1272, 682, 2, 1273, 684, 2, 1570, 686, 2, 1571, 688, 2,
  1572, 690, 2, 1573, 692, 2, 1574, 694, 2, 1728, 696, 2, 1730, 698, 2,
  1747, 700, 2, 2345, 702, 2, 2353, 704, 2, 2356, 706, 2, 2392, 708, 2,
  2393, 710, 2, 2394, 712, 2, 2395, 714, 2, 2396, 716, 2, 2397, 718, 2,
  2398, 720, 2, 2399, 722, 2, 2507, 724, 2, 2508, 726, 2, 2524, 728, 2,
  2525, 730, 2, 2527, 732, 2, 2611, 734, 2, 2614, 736, 2, 2649, 738, 2,
  2650, 740, 2, 2651, 742, 2, 2654, 744, 2, 2888, 746, 2, 2891, 748, 2,
  2892, 750, 2, 2908, 752, 2, 2909, 754, 2, 2964, 756, 2, 3018, 758, 2,
  3019, 760, 2, 3020, 762, 2, 3144, 764, 2, 3264, 766, 2, 3271, 768, 2,
  3272, 770, 2, 3274, 772, 2, 3275, 774, 3, 3402, 777, 2, 3403, 779, 2,
  3404, 781, 2, 3546, 783, 2, 3548, 785, 2, 3549, 787, 3, 3550, 790, 2,
  3907, 792, 2, 3917, 794, 2, 3922, 796, 2, 3927, 798, 2, 3932, 800, 2,
  3945, 802, 2, 3955, 804, 2, 3957, 806, 2, 3958, 808, 2, 3960, 810, 2,
  3969, 812, 2, 3987, 814, 2, 3997, 816, 2, 4002, 818, 2, 4007, 820, 2,
  4012, 822, 2, 4025, 824, 2, 4134, 826, 2, 6918, 828, 2, 6920, 830, 2,
  6922, 832, 2, 6924, 834, 2, 6926, 836, 2, 6930, 838, 2, 6971, 840, 2,
  6973, 842, 2, 6976, 844, 2, 6977, 846, 2, 6979, 848, 2, 7680, 850, 2,
  7681, 852, 2, 7682, 854, 2, 7683, 856, 2, 7684, 858, 2, 7685, 860, 2,
  7686, 862, 2, 7687, 864, 2, 7688, 866, 3, 7689, 869, 3, 7690, 872, 2,
  7691, 874, 2, 7692, 876, 2, 7693, 878, 2, 7694, 880, 2, 7695, 882, 2,
  7696, 884, 2, 7697, 886, 2, 7698, 888, 2, 7699, 890, 2, 7700, 892, 3,
  7701, 895, 3, 7702, 898, 3, 7703, 901, 3, 7704, 904, 2, 7705, 906, 2,
  7706, 908, 2, 7707, 910, 2, 7708, 912, 3, 7709, 915, 3, 7710, 918, 2,
  7711, 920, 2, 7712, 922, 2, 7713, 924, 2, 7714, 926, 2, 7715, 928, 2,
  7716, 930, 2, 7717, 932, 2, 7718, 934, 2, 7719, 936, 2, 7720, 938, 2,
  7721, 940, 2, 7722, 942, 2, 7723, 944, 2, 7724, 946, 2, 7725, 948, 2,
  7726, 950, 3, 7727, 953, 3, 7728, 956, 2, 7729, 958, 2, 7730, 960, 2,
  7731, 962, 2, 7732, 964, 2, 7733, 966, 2, 7734, 968, 2, 7735, 970, 2,
  7736, 972, 3, 7737, 975, 3, 7738, 978, 2, 7739, 980, 2, 7740, 982, 2,
  7741, 984, 2, 7742, 986, 2, 7743, 988, 2, 7744, 990, 2, 7745, 992, 2,
  7746, 994, 2, 7747, 996, 2, 7748, 998, 2, 7749, 1000, 2, 7750, 1002, 2,
  7751, 1004, 2, 7752, 1006, 2, 7753, 1008, 2, 7754, 1010, 2, 7755, 1012, 2,
  7756, 1014, 3, 7757, 1017, 3, 7758, 1020, 3, 7759, 1023, 3, 7760, 1026, 3,
  7761, 1029, 3, 7762, 1032, 3, 7763, 1035, 3, 7764, 1038, 2, 7765, 1040, 2,
  7766, 1042, 2, 7767, 1044, 2, 7768, 1046, 2, 7769, 1048, 2, 7770, 1050, 2,
  7771, 1052, 2, 7772, 1054, 3, 7773, 1057, 3, 7774, 1060, 2, 7775, 1062, 2,
  7776, 1064, 2, 7777, 1066, 2, 7778, 1068, 2, 7779, 1070, 2, 7780, 1072, 3,
  7781, 1075, 3, 7782, 1078, 3, 7783, 1081, 3, 7784, 1084, 3, 7785, 1087, 3,
  7786, 1090, 2, 7787, 1092, 2, 7788, 1094, 2, 7789, 1096, 2, 7790, 1098, 2,
  7791, 1100, 2, 7792, 1102, 2, 7793, 1104, 2, 7794, 1106, 2, 7795, 1108, 2,
  7796, 1110, 2, 7797, 1112, 2, 7798, 1114, 2, 7799, 1116, 2, 7800, 1118, 3,
  7801, 1121, 3, 7802, 1124, 3, 7803, 1127, 3, 7804, 1130, 2, 7805, 1132, 2,
  7806, 1134, 2, 7807, 1136, 2, 7808, 1138, 2, 7809, 1140, 2, 7810, 1142, 2,
  7811, 1144, 2, 7812, 1146, 2, 7813, 1148, 2, 7814, 1150, 2, 7815, 1152, 2,
  7816, 1154, 2, 7817, 1156, 2, 7818, 1158, 2, 7819, 1160, 2, 7820, 1162, 2,
  7821, 1164, 2, 7822, 1166, 2, 7823, 1168, 2, 7824, 1170, 2, 7825, 1172, 2,
  7826, 1174, 2, 7827, 1176, 2, 7828, 1178, 2, 7829, 1180, 2, 7830, 1182, 2,
  7831, 1184, 2, 7832, 1186, 2, 7833, 1188, 2, 7835, 1190, 2, 7840, 1192, 2,
  7841, 1194, 2, 7842, 1196, 2, 7843, 1198, 2, 7844, 1200, 3, 7845, 1203, 3,
  7846, 1206, 3, 7847, 1209, 3, 7848, 1212, 3, 7849, 1215, 3, 7850, 1218, 3,
  7851, 1221, 3, 7852, 1224, 3, 7853, 1227, 3, 7854, 1230, 3, 7855, 1233, 3,
  7856, 1236, 3, 7857, 1239, 3, 7858, 1242, 3, 7859, 1245, 3, 7860, 1248, 3,
  7861, 1251, 3, 7862, 1254, 3, 7863, 1257, 3, 7864, 1260, 2, 7865, 1262, 2,
  7866, 1264, 2, 7867, 1266, 2, 7868, 1268, 2, 7869, 1270, 2, 7870, 1272, 3,
  7871, 1275, 3, 7872, 1278, 3, 7873, 1281, 3, 7874, 1284, 3, 7875, 1287, 3,
  7876, 1290, 3, 7877, 1293, 3, 7878, 1296, 3, 7879, 1299, 3, 7880, 1302, 2,
  7881, 1304, 2, 7882, 1306, 2, 7883, 1308, 2, 7884, 1310, 2, 7885, 1312, 2,
  7886, 1314, 2, 7887, 1316, 2, 7888, 1318, 3, 7889, 1321, 3, 7890, 1324, 3,
  7891, 1327, 3, 7892, 1330, 3, 7893, 1333, 3, 7894, 1336, 3, 7895, 1339, 3,
  7896, 1342, 3, 7897, 1345, 3, 7898, 1348, 3, 7899, 1351, 3, 7900, 1354, 3,
  7901, 1357, 3, 7902, 1360, 3, 7903, 1363, 3, 7904, 1366, 3, 7905, 1369, 3,
  7906, 1372, 3, 7907, 1375, 3, 7908, 1378, 2, 7909, 1380, 2, 7910, 1382, 2,
  7911, 1384, 2, 7912, 1386, 3, 7913, 1389, 3, 7914, 1392, 3, 7915, 1395, 3,
  7916, 1398, 3, 7917, 1401, 3, 7918, 1404, 3, 7919, 1407, 3, 7920, 1410, 3,
  7921, 1413, 3, 7922, 1416, 2, 7923, 1418, 2, 7924, 1420, 2, 7925, 1422, 2,
  7926, 1424, 2, 7927, 1426, 2, 7928, 1428, 2, 7929, 1430, 2, 7936, 1432, 2,
  7937, 1434, 2, 7938, 1436, 3, 7939, 1439, 3, 7940, 1442, 3, 7941, 1445, 3,
  7942, 1448, 3, 7943, 1451, 3, 7944, 1454, 2, 7945, 1456, 2, 7946, 1458, 3,
  7947, 1461, 3, 7948, 1464, 3, 7949, 1467, 3, 7950, 1470, 3, 7951, 1473, 3,
  7952, 1476, 2, 7953, 1478, 2, 7954, 1480, 3, 7955, 1483, 3, 7956, 1486, 3,
  7957, 1489, 3, 7960, 1492, 2, 7961, 1494, 2, 7962, 1496, 3, 7963, 1499, 3,
  7964, 1502, 3, 7965, 1505, 3, 7968, 1508, 2, 7969, 1510, 2, 7970, 1512, 3,
  7971, 1515, 3, 7972, 1518, 3, 7973, 1521, 3, 7974, 1524, 3, 7975, 1527, 3,
  7976, 1530, 2, 7977, 1532, 2, 7978, 1534, 3, 7979, 1537, 3, 7980, 1540, 3,
  7981, 1543, 3, 7982, 1546, 3, 7983, 1549, 3, 7984, 1552, 2, 7985, 1554, 2,
  7986, 1556, 3, 7987, 1559, 3, 7988, 1562, 3, 7989, 1565, 3, 7990, 1568, 3,
  7991, 1571, 3, 7992, 1574, 2, 7993, 1576, 2, 7994, 1578, 3, 7995, 1581, 3,
  7996, 1584, 3, 7997, 1587, 3, 7998, 1590, 3, 7999, 1593, 3, 8000, 1596, 2,
  8001, 1598, 2, 8002, 1600, 3, 8003, 1603, 3, 8004, 1606, 3, 8005, 1609, 3,
  8008, 1612, 2, 8009, 1614, 2, 8010, 1616, 3, 8011, 1619, 3, 8012, 1622, 3,
  8013, 1625, 3, 8016, 1628, 2, 8017, 1630, 2, 8018, 1632, 3, 8019, 1635, 3,
  8020, 1638, 3, 8021, 1641, 3, 8022, 1644, 3, 8023, 1647, 3, 8025, 1650, 2,
  8027, 1652, 3, 8029, 1655, 3, 8031, 1658, 3, 8032, 1661, 2, 8033, 1663, 2,
  8034, 1665, 3, 8035, 1668, 3, 8036, 1671, 3, 8037, 1674, 3, 8038, 1677, 3,
  8039, 1680, 3, 8040, 1683, 2, 8041, 1685, 2, 8042, 1687, 3, 8043, 1690, 3,
  8044, 1693, 3, 8045, 1696, 3, 8046, 1699, 3, 8047, 1702, 3, 8048, 1705, 2,
  8049, 1707, 2, 8050, 1709, 2, 8051, 1711, 2, 8052, 1713, 2, 8053, 1715, 2,
  8054, 1717, 2, 8055, 1719, 2, 8056, 1721, 2, 8057, 1723, 2, 8058, 1725, 2,
  8059, 1727, 2, 8060, 1729, 2, 8061, 1731, 2, 8064, 1733, 3, 8065, 1736, 3,
  8066, 1739, 4, 8067, 1743, 4, 8068, 1747, 4, 8069, 1751, 4, 8070, 1755, 4,
  8071, 1759, 4, 8072, 1763, 3, 8073, 1766, 3, 8074, 1769, 4, 8075, 1773, 4,
  8076, 1777, 4, 8077, 1781, 4, 8078, 1785, 4, 8079, 1789, 4, 8080, 1793, 3,
  8081, 1796, 3, 8082, 1799, 4, 8083, 1803, 4, 8084, 1807, 4, 8085, 1811, 4,
  8086, 1815, 4, 8087, 1819, 4, 8088, 1823, 3, 8089, 1826, 3, 8090, 1829, 4,
  8091, 1833, 4, 8092, 1837, 4, 8093, 1841, 4, 8094, 1845, 4, 8095, 1849, 4,
  8096, 1853, 3, 8097, 1856, 3, 8098, 1859, 4, 8099, 1863, 4, 8100, 1867, 4,
  8101, 1871, 4, 8102, 1875, 4, 8103, 1879, 4, 8104, 1883, 3, 8105, 1886, 3,
  8106, 1889, 4, 8107, 1893, 4, 8108, 1897, 4, 8109, 1901, 4, 8110, 1905, 4,
  8111, 1909, 4, 8112, 1913, 2, 8113, 1915, 2, 8114, 1917, 3, 8115, 1920, 2,
  8116, 1922, 3, 8118, 1925, 2, 8119, 1927, 3, 8120, 1930, 2, 8121, 1932, 2,
  8122, 1934, 2, 8123, 1936, 2, 8124, 1938, 2, 8126, 1940, 1, 8129, 1941, 2,
  8130, 1943, 3, 8131, 1946, 2, 8132, 1948, 3, 8134, 1951, 2, 8135, 1953, 3,
  8136, 1956, 2, 8137, 1958, 2, 8138, 1960, 2, 8139, 1962, 2, 8140, 1964, 2,
  8141, 1966, 2, 8142, 1968, 2, 8143, 1970, 2, 8144, 1972, 2, 8145, 1974, 2,
  8146, 1976, 3, 8147, 1979, 3, 8150, 1982, 2, 8151, 1984, 3, 8152, 1987, 2,
  8153, 1989, 2, 8154, 1991, 2, 8155, 1993, 2, 8157, 1995, 2, 8158, 1997, 2,
  8159, 1999, 2, 8160, 2001, 2, 8161, 2003, 2, 8162, 2005, 3, 8163, 2008, 3,
  8164, 2011, 2, 8165, 2013, 2, 8166, 2015, 2, 8167, 2017, 3, 8168, 2020, 2,
  8169, 2022, 2, 8170, 2024, 2, 8171, 2026, 2, 8172, 2028, 2, 8173, 2030, 2,
  8174, 2032, 2, 8175, 2034, 1, 8178, 2035, 3, 8179, 2038, 2, 8180, 2040, 3,
  8182, 2043, 2, 8183, 2045, 3, 8184, 2048, 2, 8185, 2050, 2, 8186, 2052, 2,
  8187, 2054, 2, 8188, 2056, 2, 8189, 2058, 1, 8192, 2059, 1, 8193, 2060, 1,
  8486, 2061, 1, 8490, 2062, 1, 8491, 2063, 2, 8602, 2065, 2, 8603, 2067, 2,
  8622, 2069, 2, 8653, 2071, 2, 8654, 2073, 2, 8655, 2075, 2, 8708, 2077, 2,
  8713, 2079, 2, 8716, 2081, 2, 8740, 2083, 2, 8742, 2085, 2, 8769, 2087, 2,
  8772, 2089, 2, 8775, 2091, 2, 8777, 2093, 2, 8800, 2095, 2, 8802, 2097, 2,
  8813, 2099, 2, 8814, 2101, 2, 8815, 2103, 2, 8816, 2105, 2, 8817, 2107, 2,
  8820, 2109, 2, 8821, 2111, 2, 8824, 2113, 2, 8825, 2115, 2, 8832, 2117, 2,
  8833, 2119, 2, 8836, 2121, 2, 8837, 2123, 2, 8840, 2125, 2, 8841, 2127, 2,
  8876, 2129, 2, 8877, 2131, 2, 8878, 2133, 2, 8879, 2135, 2, 8928, 2137, 2,
  8929, 2139, 2, 8930, 2141, 2, 8931, 2143, 2, 8938, 2145, 2, 8939, 2147, 2,
  8940, 2149, 2, 8941, 2151, 2, 9001, 2153, 1, 9002, 2154, 1, 10972, 2155,
  2, 12364, 2157, 2, 12366, 2159, 2, 12368, 2161, 2, 12370, 2163, 2, 12372,
  2165, 2, 12374, 2167, 2, 12376, 2169, 2, 12378, 2171, 2, 12380, 2173, 2,
  12382, 2175, 2, 12384, 2177, 2, 12386, 2179, 2, 12389, 2181, 2, 12391,
  2183, 2, 12393, 2185, 2, 12400, 2187, 2, 12401, 2189, 2, 12403, 2191, 2,
  12404, 2193, 2, 12406, 2195, 2, 12407, 2197, 2, 12409, 2199, 2, 12410,
  2201, 2, 12412, 2203, 2, 12413, 2205, 2, 12436, 2207, 2, 12446, 2209, 2,
  12460, 2211, 2, 12462, 2213, 2, 12464, 2215, 2, 12466, 2217, 2, 12468,
  2219, 2, 12470, 2221, 2, 12472, 2223, 2, 12474, 2225, 2, 12476, 2227, 2,
  12478, 2229, 2, 12480, 2231, 2, 12482, 2233, 2, 12485, 2235, 2, 12487,
  2237, 2, 12489, 2239, 2, 12496, 2241, 2, 12497, 2243, 2, 12499, 2245, 2,
  12500, 2247, 2, 12502, 2249, 2, 12503, 2251, 2, 12505, 2253, 2, 12506,
  2255, 2, 12508, 2257, 2, 12509, 2259, 2, 12532, 2261, 2, 12535, 2263, 2,
  12536, 2265, 2, 12537, 2267, 2, 12538, 2269, 2, 12542, 2271, 2, 63744,
  2273, 1, 63745, 2274, 1, 63746, 2275, 1, 63747, 2276, 1, 63748, 2277, 1,
  63749, 2278, 1, 63750, 2279, 1, 63751, 2280, 1, 63752, 2281, 1, 63753,
  2282, 1, 63754, 2283, 1, 63755, 2284, 1, 63756, 2285, 1, 63757, 2286, 1,
  63758, 2287, 1, 63759, 2288, 1, 63760, 2289, 1, 63761, 2290, 1, 63762,
  2291, 1, 63763, 2292, 1, 63764, 2293, 1, 63765, 2294, 1, 63766, 2295, 1,
  63767, 2296, 1, 63768, 2297, 1, 63769, 2298, 1, 63770, 2299, 1, 63771,
  2300, 1, 63772, 2301, 1, 63773, 2302, 1, 63774, 2303, 1, 63775, 2304, 1,
  63776, 2305, 1, 63777, 2306, 1, 63778, 2307, 1, 63779, 2308, 1, 63780,
  2309, 1, 63781, 2310, 1, 63782, 2311, 1, 63783, 2312, 1, 63784, 2313, 1,
  63785, 2314, 1, 63786, 2315, 1, 63787, 2316, 1, 63788, 2317, 1, 63789,
  2318, 1, 63790, 2319, 1, 63791, 2320, 1, 63792, 2321, 1, 63793, 2322, 1,
  63794, 2323, 1, 63795, 2324, 1, 63796, 2325, 1, 63797, 2326, 1, 63798,
  2327, 1, 63799, 2328, 1, 63800, 2329, 1, 63801, 2330, 1, 63802, 2331, 1,
  63803, 2332, 1, 63804, 2333, 1, 63805, 2334, 1, 63806, 2335, 1, 63807,
  2336, 1, 63808, 2337, 1, 63809, 2338, 1, 63810, 2339, 1, 63811, 2340, 1,
  63812, 2341, 1, 63813, 2342, 1, 63814, 2343, 1, 63815, 2344, 1, 63816,
  2345, 1, 63817, 2346, 1, 63818, 2347, 1, 63819, 2348, 1, 63820, 2349, 1,
  63821, 2350, 1, 63822, 2351, 1, 63823, 2352, 1, 63824, 2353, 1, 63825,
  2354, 1, 63826, 2355, 1, 63827, 2356, 1, 63828, 2357, 1, 63829, 2358, 1,
  63830, 2359, 1, 63831, 2360, 1, 63832, 2361, 1, 63833, 2362, 1, 63834,
  2363, 1, 63835, 2364, 1, 63836, 2365, 1, 63837, 2366, 1, 63838, 2367, 1,
  63839, 2368, 1, 63840, 2369, 1, 63841, 2370, 1, 63842, 2371, 1, 63843,
  2372, 1, 63844, 2373, 1, 63845, 2374, 1, 63846, 2375, 1, 63847, 2376, 1,
  63848, 2377, 1, 63849, 2378, 1, 63850, 2379, 1, 63851, 2380, 1, 63852,
  2381, 1, 63853, 2382, 1, 63854, 2383, 1, 63855, 2384, 1, 63856, 2385, 1,
  63857, 2386, 1, 63858, 2387, 1, 63859, 2388, 1, 63860, 2389, 1, 63861,
  2390, 1, 63862, 2391, 1, 63863, 2392, 1, 63864, 2393, 1, 63865, 2394, 1,
  63866, 2395, 1, 63867, 2396, 1, 63868, 2397, 1, 63869, 2398, 1, 63870,
  2399, 1, 63871, 2400, 1, 63872, 2401, 1, 63873, 2402, 1, 63874, 2403, 1,
  63875, 2404, 1, 63876, 2405, 1, 63877, 2406, 1, 63878, 2407, 1, 63879,
  2408, 1, 63880, 2409, 1, 63881, 2410, 1, 63882, 2411, 1, 63883, 2412, 1,
  63884, 2413, 1, 63885, 2414, 1, 63886, 2415, 1, 63887, 2416, 1, 63888,
  2417, 1, 63889, 2418, 1, 63890, 2419, 1, 63891, 2420, 1, 63892, 2421, 1,
  63893, 2422, 1, 63894, 2423, 1, 63895, 2424, 1, 63896, 2425, 1, 63897,
  2426, 1, 63898, 2427, 1, 63899, 2428, 1, 63900, 2429, 1, 63901, 2430, 1,
  63902, 2431, 1, 63903, 2432, 1, 63904, 2433, 1, 63905, 2434, 1, 63906,
  2435, 1, 63907, 2436, 1, 63908, 2437, 1, 63909, 2438, 1, 63910, 2439, 1,
  63911, 2440, 1, 63912, 2441, 1, 63913, 2442, 1, 63914, 2443, 1, 63915,
  2444, 1, 63916, 2445, 1, 63917, 2446, 1, 63918, 2447, 1, 63919, 2448, 1,
  63920, 2449, 1, 63921, 2450, 1, 63922, 2451, 1, 63923, 2452, 1, 63924,
  2453, 1, 63925, 2454, 1, 63926, 2455, 1, 63927, 2456, 1, 63928, 2457, 1,
  63929, 2458, 1, 63930, 2459, 1, 63931, 2460, 1, 63932, 2461, 1, 63933,
  2462, 1, 63934, 2463, 1, 63935, 2464, 1, 63936, 2465, 1, 63937, 2466, 1,
  63938, 2467, 1, 63939, 2468, 1, 63940, 2469, 1, 63941, 2470, 1, 63942,
  2471, 1, 63943, 2472, 1, 63944, 2473, 1, 63945, 2474, 1, 63946, 2475, 1,
  63947, 2476, 1, 63948, 2477, 1, 63949, 2478, 1, 63950, 2479, 1, 63951,
  2480, 1, 63952, 2481, 1, 63953, 2482, 1, 63954, 2483, 1, 63955, 2484, 1,
  63956, 2485, 1, 63957, 2486, 1, 63958, 2487, 1, 63959, 2488, 1, 63960,
  2489, 1, 63961, 2490, 1, 63962, 2491, 1, 63963, 2492, 1, 63964, 2493, 1,
  63965, 2494, 1, 63966, 2495, 1, 63967, 2496, 1, 63968, 2497, 1, 63969,
  2498, 1, 63970, 2499, 1, 63971, 2500, 1, 63972, 2501, 1, 63973, 2502, 1,
  63974, 2503, 1, 63975, 2504, 1, 63976, 2505, 1, 63977, 2506, 1, 63978,
  2507, 1, 63979, 2508, 1, 63980, 2509, 1, 63981, 2510, 1, 63982, 2511, 1,
  63983, 2512, 1, 63984, 2513, 1, 63985, 2514, 1, 63986, 2515, 1, 63987,
  2516, 1, 63988, 2517, 1, 63989, 2518, 1, 63990, 2519, 1, 63991, 2520, 1,
  63992, 2521, 1, 63993, 2522, 1, 63994, 2523, 1, 63995, 2524, 1, 63996,
  2525, 1, 63997, 2526, 1, 63998, 2527, 1, 63999, 2528, 1, 64000, 2529, 1,
  64001, 2530, 1, 64002, 2531, 1, 64003, 2532, 1, 64004, 2533, 1, 64005,
  2534, 1, 64006, 2535, 1, 64007, 2536, 1, 64008, 2537, 1, 64009, 2538, 1,
  64010, 2539, 1, 64011, 2540, 1, 64012, 2541, 1, 64013, 2542, 1, 64016,
  2543, 1, 64018, 2544, 1, 64021, 2545, 1, 64022, 2546, 1, 64023, 2547, 1,
  64024, 2548, 1, 64025, 2549, 1, 64026, 2550, 1, 64027, 2551, 1, 64028,
  2552, 1, 64029, 2553, 1, 64030, 2554, 1, 64032, 2555, 1, 64034, 2556, 1,
  64037, 2557, 1, 64038, 2558, 1, 64042, 2559, 1, 64043, 2560, 1, 64044,
  2561, 1, 64045, 2562, 1, 64046, 2563, 1, 64047, 2564, 1, 64048, 2565, 1,
  64049, 2566, 1, 64050, 2567, 1, 64051, 2568, 1, 64052, 2569, 1, 64053,
  2570, 1, 64054, 2571, 1, 64055, 2572, 1, 64056, 2573, 1, 64057, 2574, 1,
  64058, 2575, 1, 64059, 2576, 1, 64060, 2577, 1, 64061, 2578, 1, 64062,
  2579, 1, 64063, 2580, 1, 64064, 2581, 1, 64065, 2582, 1, 64066, 2583, 1,
  64067, 2584, 1, 64068, 2585, 1, 64069, 2586, 1, 64070, 2587, 1, 64071,
  2588, 1, 64072, 2589, 1, 64073, 2590, 1, 64074, 2591, 1, 64075, 2592, 1,
  64076, 2593, 1, 64077, 2594, 1, 64078, 2595, 1, 64079, 2596, 1, 64080,
  2597, 1, 64081, 2598, 1, 64082, 2599, 1, 64083, 2600, 1, 64084, 2601, 1,
  64085, 2602, 1, 64086, 2603, 1, 64087, 2604, 1, 64088, 2605, 1, 64089,
  2606, 1, 64090, 2607, 1, 64091, 2608, 1, 64092, 2609, 1, 64093, 2610, 1,
  64094, 2611, 1, 64095, 2612, 1, 64096, 2613, 1, 64097, 2614, 1, 64098,
  2615, 1, 64099, 2616, 1, 64100, 2617, 1, 64101, 2618, 1, 64102, 2619, 1,
  64103, 2620, 1, 64104, 2621, 1, 64105, 2622, 1, 64106, 2623, 1, 64107,
  2624, 1, 64108, 2625, 1, 64109, 2626, 1, 64112, 2627, 1, 64113, 2628, 1,
  64114, 2629, 1, 64115, 2630, 1, 64116, 2631, 1, 64117, 2632, 1, 64118,
  2633, 1, 64119, 2634, 1, 64120, 2635, 1, 64121, 2636, 1, 64122, 2637, 1,
  64123, 2638, 1, 64124, 2639, 1, 64125, 2640, 1, 64126, 2641, 1, 64127,
  2642, 1, 64128, 2643, 1, 64129, 2644, 1, 64130, 2645, 1, 64131, 2646, 1,
  64132, 2647, 1, 64133, 2648, 1, 64134, 2649, 1, 64135, 2650, 1, 64136,
  2651, 1, 64137, 2652, 1, 64138, 2653, 1, 64139, 2654, 1, 64140, 2655, 1,
  64141, 2656, 1, 64142, 2657, 1, 64143, 2658, 1, 64144, 2659, 1, 64145,
  2660, 1, 64146, 2661, 1, 64147, 2662, 1, 64148, 2663, 1, 64149, 2664, 1,
  64150, 2665, 1, 64151, 2666, 1, 64152, 2667, 1, 64153, 2668, 1, 64154,
  2669, 1, 64155, 2670, 1, 64156, 2671, 1, 64157, 2672, 1, 64158, 2673, 1,
  64159, 2674, 1, 64160, 2675, 1, 64161, 2676, 1, 64162, 2677, 1, 64163,
  2678, 1, 64164, 2679, 1, 64165, 2680, 1, 64166, 2681, 1, 64167, 2682, 1,
  64168, 2683, 1, 64169, 2684, 1, 64170, 2685, 1, 64171, 2686, 1, 64172,
  2687, 1, 64173, 2688, 1, 64174, 2689, 1, 64175, 2690, 1, 64176, 2691, 1,
  64177, 2692, 1, 64178, 2693, 1, 64179, 2694, 1, 64180, 2695, 1, 64181,
  2696, 1, 64182, 2697, 1, 64183, 2698, 1, 64184, 2699, 1, 64185, 2700, 1,
  64186, 2701, 1, 64187, 2702, 1, 64188, 2703, 1, 64189, 2704, 1, 64190,
  2705, 1, 64191, 2706, 1, 64192, 2707, 1, 64193, 2708, 1, 64194, 2709, 1,
  64195, 2710, 1, 64196, 2711, 1, 64197, 2712, 1, 64198, 2713, 1, 64199,
  2714, 1, 64200, 2715, 1, 64201, 2716, 1, 64202, 2717, 1, 64203, 2718, 1,
  64204, 2719, 1, 64205, 2720, 1, 64206, 2721, 1, 64207, 2722, 1, 64208,
  2723, 1, 64209, 2724, 1, 64210, 2725, 1, 64211, 2726, 1, 64212, 2727, 1,
  64213, 2728, 1, 64214, 2729, 1, 64215, 2730, 1, 64216, 2731, 1, 64217,
  2732, 1, 64285, 2733, 2, 64287, 2735, 2, 64298, 2737, 2, 64299, 2739, 2,
  64300, 2741, 3, 64301, 2744, 3, 64302, 2747, 2, 64303, 2749, 2, 64304,
  2751, 2, 64305, 2753, 2, 64306, 2755, 2, 64307, 2757, 2, 64308, 2759, 2,
  64309, 2761, 2, 64310, 2763, 2, 64312, 2765, 2, 64313, 2767, 2, 64314,
  2769, 2, 64315, 2771, 2, 64316, 2773, 2, 64318, 2775, 2, 64320, 2777, 2,
  64321, 2779, 2, 64323, 2781, 2, 64324, 2783, 2, 64326, 2785, 2, 64327,
  2787, 2, 64328, 2789, 2, 64329, 2791, 2, 64330, 2793, 2, 64331, 2795, 2,
  64332, 2797, 2, 64333, 2799, 2, 64334, 2801, 2, 69786, 2803, 2, 69788,
  2805, 2, 69803, 2807, 2, 69934, 2809, 2, 69935, 2811, 2, 70475, 2813, 2,
  70476, 2815, 2, 70843, 2817, 2, 70844, 2819, 2, 70846, 2821, 2, 71098,
  2823, 2, 71099, 2825, 2, 71992, 2827, 2, 119134, 2829, 2, 119135, 2831, 2,
  119136, 2833, 3, 119137, 2836, 3, 119138, 2839, 3, 119139, 2842, 3,
  119140, 2845, 3, 119227, 2848, 2, 119228, 2850, 2, 119229, 2852, 3,
  119230, 2855, 3, 119231, 2858, 3, 119232, 2861, 3, 194560, 2864, 1,
  194561, 2865, 1, 194562, 2866, 1, 194563, 2867, 1, 194564, 2868, 1,
  194565, 2869, 1, 194566, 2870, 1, 194567, 2871, 1, 194568, 2872, 1,
  194569, 2873, 1, 194570, 2874, 1, 194571, 2875, 1, 194572, 2876, 1,
  194573, 2877, 1, 194574, 2878, 1, 194575, 2879, 1, 194576, 2880, 1,
  194577, 2881, 1, 194578, 2882, 1, 194579, 2883, 1, 194580, 2884, 1,
  194581, 2885, 1, 194582, 2886, 1, 194583, 2887, 1, 194584, 2888, 1,
  194585, 2889, 1, 194586, 2890, 1, 194587, 2891, 1, 194588, 2892, 1,
  194589, 2893, 1, 194590, 2894, 1, 194591, 2895, 1, 194592, 2896, 1,
  194593, 2897, 1, 194594, 2898, 1, 194595, 2899, 1, 194596, 2900, 1,
  194597, 2901, 1, 194598, 2902, 1, 194599, 2903, 1, 194600, 2904, 1,
  194601, 2905, 1, 194602, 2906, 1, 194603, 2907, 1, 194604, 2908, 1,
  194605, 2909, 1, 194606, 2910, 1, 194607, 2911, 1, 194608, 2912, 1,
  194609, 2913, 1, 194610, 2914, 1, 194611, 2915, 1, 194612, 2916, 1,
  194613, 2917, 1, 194614, 2918, 1, 194615, 2919, 1, 194616, 2920, 1,
  194617, 2921, 1, 194618, 2922, 1, 194619, 2923, 1, 194620, 2924, 1,
  194621, 2925, 1, 194622, 2926, 1, 194623, 2927, 1, 194624, 2928, 1,
  194625, 2929, 1, 194626, 2930, 1, 194627, 2931, 1, 194628, 2932, 1,
  194629, 2933, 1, 194630, 2934, 1, 194631, 2935, 1, 194632, 2936, 1,
  194633, 2937, 1, 194634, 2938, 1, 194635, 2939, 1, 194636, 2940, 1,
  194637, 2941, 1, 194638, 2942, 1, 194639, 2943, 1, 194640, 2944, 1,
  194641, 2945, 1, 194642, 2946, 1, 194643, 2947, 1, 194644, 2948, 1,
  194645, 2949, 1, 194646, 2950, 1, 194647, 2951, 1, 194648, 2952, 1,
  194649, 2953, 1, 194650, 2954, 1, 194651, 2955, 1, 194652, 2956, 1,
  194653, 2957, 1, 194654, 2958, 1, 194655, 2959, 1, 194656, 2960, 1,
  194657, 2961, 1, 194658, 2962, 1, 194659, 2963, 1, 194660, 2964, 1,
  194661, 2965, 1, 194662, 2966, 1, 194663, 2967, 1, 194664, 2968, 1,
  194665, 2969, 1, 194666, 2970, 1, 194667, 2971, 1, 194668, 2972, 1,
  194669, 2973, 1, 194670, 2974, 1, 194671, 2975, 1, 194672, 2976, 1,
  194673, 2977, 1, 194674, 2978, 1, 194675, 2979, 1, 194676, 2980, 1,
  194677, 2981, 1, 194678, 2982, 1, 194679, 2983, 1, 194680, 2984, 1,
  194681, 2985, 1, 194682, 2986, 1, 194683, 2987, 1, 194684, 2988, 1,
  194685, 2989, 1, 194686, 2990, 1, 194687, 2991, 1, 194688, 2992, 1,
  194689, 2993, 1, 194690, 2994, 1, 194691, 2995, 1, 194692, 2996, 1,
  194693, 2997, 1, 194694, 2998, 1, 194695, 2999, 1, 194696, 3000, 1,
  194697, 3001, 1, 194698, 3002, 1, 194699, 3003, 1, 194700, 3004, 1,
  194701, 3005, 1, 194702, 3006, 1, 194703, 3007, 1, 194704, 3008, 1,
  194705, 3009, 1, 194706, 3010, 1, 194707, 3011, 1, 194708, 3012, 1,
  194709, 3013, 1, 194710, 3014, 1, 194711, 3015, 1, 194712, 3016, 1,
  194713, 3017, 1, 194714, 3018, 1, 194715, 3019, 1, 194716, 3020, 1,
  194717, 3021, 1, 194718, 3022, 1, 194719, 3023, 1, 194720, 3024, 1,
  194721, 3025, 1, 194722, 3026, 1, 194723, 3027, 1, 194724, 3028, 1,
  194725, 3029, 1, 194726, 3030, 1, 194727, 3031, 1, 194728, 3032, 1,
  194729, 3033, 1, 194730, 3034, 1, 194731, 3035, 1, 194732, 3036, 1,
  194733, 3037, 1, 194734, 3038, 1, 194735, 3039, 1, 194736, 3040, 1,
  194737, 3041, 1, 194738, 3042, 1, 194739, 3043, 1, 194740, 3044, 1,
  194741, 3045, 1, 194742, 3046, 1, 194743, 3047, 1, 194744, 3048, 1,
  194745, 3049, 1, 194746, 3050, 1, 194747, 3051, 1, 194748, 3052, 1,
  194749, 3053, 1, 194750, 3054, 1, 194751, 3055, 1, 194752, 3056, 1,
  194753, 3057, 1, 194754, 3058, 1, 194755, 3059, 1, 194756, 3060, 1,
  194757, 3061, 1, 194758, 3062, 1, 194759, 3063, 1, 194760, 3064, 1,
  194761, 3065, 1, 194762, 3066, 1, 194763, 3067, 1, 194764, 3068, 1,
  194765, 3069, 1, 194766, 3070, 1, 194767, 3071, 1, 194768, 3072, 1,
  194769, 3073, 1, 194770, 3074, 1, 194771, 3075, 1, 194772, 3076, 1,
  194773, 3077, 1, 194774, 3078, 1, 194775, 3079, 1, 194776, 3080, 1,
  194777, 3081, 1, 194778, 3082, 1, 194779, 3083, 1, 194780, 3084, 1,
  194781, 3085, 1, 194782, 3086, 1, 194783, 3087, 1, 194784, 3088, 1,
  194785, 3089, 1, 194786, 3090, 1, 194787, 3091, 1, 194788, 3092, 1,
  194789, 3093, 1, 194790, 3094, 1, 194791, 3095, 1, 194792, 3096, 1,
  194793, 3097, 1, 194794, 3098, 1, 194795, 3099, 1, 194796, 3100, 1,
  194797, 3101, 1, 194798, 3102, 1, 194799, 3103, 1, 194800, 3104, 1,
  194801, 3105, 1, 194802, 3106, 1, 194803, 3107, 1, 194804, 3108, 1,
  194805, 3109, 1, 194806, 3110, 1, 194807, 3111, 1, 194808, 3112, 1,
  194809, 3113, 1, 194810, 3114, 1, 194811, 3115, 1, 194812, 3116, 1,
  194813, 3117, 1, 194814, 3118, 1, 194815, 3119, 1, 194816, 3120, 1,
  194817, 3121, 1, 194818, 3122, 1, 194819, 3123, 1, 194820, 3124, 1,
  194821, 3125, 1, 194822, 3126, 1, 194823, 3127, 1, 194824, 3128, 1,
  194825, 3129, 1, 194826, 3130, 1, 194827, 3131, 1, 194828, 3132, 1,
  194829, 3133, 1, 194830, 3134, 1, 194831, 3135, 1, 194832, 3136, 1,
  194833, 3137, 1, 194834, 3138, 1, 194835, 3139, 1, 194836, 3140, 1,
  194837, 3141, 1, 194838, 3142, 1, 194839, 3143, 1, 194840, 3144, 1,
  194841, 3145, 1, 194842, 3146, 1, 194843, 3147, 1, 194844, 3148, 1,
  194845, 3149, 1, 194846, 3150, 1, 194847, 3151, 1, 194848, 3152, 1,
  194849, 3153, 1, 194850, 3154, 1, 194851, 3155, 1, 194852, 3156, 1,
  194853, 3157, 1, 194854, 3158, 1, 194855, 3159, 1, 194856, 3160, 1,
  194857, 3161, 1, 194858, 3162, 1, 194859, 3163, 1, 194860, 3164, 1,
  194861, 3165, 1, 194862, 3166, 1, 194863, 3167, 1, 194864, 3168, 1,
  194865, 3169, 1, 194866, 3170, 1, 194867, 3171, 1, 194868, 3172, 1,
  194869, 3173, 1, 194870, 3174, 1, 194871, 3175, 1, 194872, 3176, 1,
  194873, 3177, 1, 194874, 3178, 1, 194875, 3179, 1, 194876, 3180, 1,
  194877, 3181, 1, 194878, 3182, 1, 194879, 3183, 1, 194880, 3184, 1,
  194881, 3185, 1, 194882, 3186, 1, 194883, 3187, 1, 194884, 3188, 1,
  194885, 3189, 1, 194886, 3190, 1, 194887, 3191, 1, 194888, 3192, 1,
  194889, 3193, 1, 194890, 3194, 1, 194891, 3195, 1, 194892, 3196, 1,
  194893, 3197, 1, 194894, 3198, 1, 194895, 3199, 1, 194896, 3200, 1,
  194897, 3201, 1, 194898, 3202, 1, 194899, 3203, 1, 194900, 3204, 1,
  194901, 3205, 1, 194902, 3206, 1, 194903, 3207, 1, 194904, 3208, 1,
  194905, 3209, 1, 194906, 3210, 1, 194907, 3211, 1, 194908, 3212, 1,
  194909, 3213, 1, 194910, 3214, 1, 194911, 3215, 1, 194912, 3216, 1,
  194913, 3217, 1, 194914, 3218, 1, 194915, 3219, 1, 194916, 3220, 1,
  194917, 3221, 1, 194918, 3222, 1, 194919, 3223, 1, 194920, 3224, 1,
  194921, 3225, 1, 194922, 3226, 1, 194923, 3227, 1, 194924, 3228, 1,
  194925, 3229, 1, 194926, 3230, 1, 194927, 3231, 1, 194928, 3232, 1,
  194929, 3233, 1, 194930, 3234, 1, 194931, 3235, 1, 194932, 3236, 1,
  194933, 3237, 1, 194934, 3238, 1, 194935, 3239, 1, 194936, 3240, 1,
  194937, 3241, 1, 194938, 3242, 1, 194939, 3243, 1, 194940, 3244, 1,
  194941, 3245, 1, 194942, 3246, 1, 194943, 3247, 1, 194944, 3248, 1,
  194945, 3249, 1, 194946, 3250, 1, 194947, 3251, 1, 194948, 3252, 1,
  194949, 3253, 1, 194950, 3254, 1, 194951, 3255, 1, 194952, 3256, 1,
  194953, 3257, 1, 194954, 3258, 1, 194955, 3259, 1, 194956, 3260, 1,
  194957, 3261, 1, 194958, 3262, 1, 194959, 3263, 1, 194960, 3264, 1,
  194961, 3265, 1, 194962, 3266, 1, 194963, 3267, 1, 194964, 3268, 1,
  194965, 3269, 1, 194966, 3270, 1, 194967, 3271, 1, 194968, 3272, 1,
  194969, 3273, 1, 194970, 3274, 1, 194971, 3275, 1, 194972, 3276, 1,
  194973, 3277, 1, 194974, 3278, 1, 194975, 3279, 1, 194976, 3280, 1,
  194977, 3281, 1, 194978, 3282, 1, 194979, 3283, 1, 194980, 3284, 1,
  194981, 3285, 1, 194982, 3286, 1, 194983, 3287, 1, 194984, 3288, 1,
  194985, 3289, 1, 194986, 3290, 1, 194987, 3291, 1, 194988, 3292, 1,
  194989, 3293, 1, 194990, 3294, 1, 194991, 3295, 1, 194992, 3296, 1,
  194993, 3297, 1, 194994, 3298, 1, 194995, 3299, 1, 194996, 3300, 1,
  194997, 3301, 1, 194998, 3302, 1, 194999, 3303, 1, 195000, 3304, 1,
  195001, 3305, 1, 195002, 3306, 1, 195003, 3307, 1, 195004, 3308, 1,
  195005, 3309, 1, 195006, 3310, 1, 195007, 3311, 1, 195008, 3312, 1,
  195009, 3313, 1, 195010, 3314, 1, 195011, 3315, 1, 195012, 3316, 1,
  195013, 3317, 1, 195014, 3318, 1, 195015, 3319, 1, 195016, 3320, 1,
  195017, 3321, 1, 195018, 3322, 1, 195019, 3323, 1, 195020, 3324, 1,
  195021, 3325, 1, 195022, 3326, 1, 195023, 3327, 1, 195024, 3328, 1,
  195025, 3329, 1, 195026, 3330, 1, 195027, 3331, 1, 195028, 3332, 1,
  195029, 3333, 1, 195030, 3334, 1, 195031, 3335, 1, 195032, 3336, 1,
  195033, 3337, 1, 195034, 3338, 1, 195035, 3339, 1, 195036, 3340, 1,
  195037, 3341, 1, 195038, 3342, 1, 195039, 3343, 1, 195040, 3344, 1,
  195041, 3345, 1, 195042, 3346, 1, 195043, 3347, 1, 195044, 3348, 1,
  195045, 3349, 1, 195046, 3350, 1, 195047, 3351, 1, 195048, 3352, 1,
  195049, 3353, 1, 195050, 3354, 1, 195051, 3355, 1, 195052, 3356, 1,
  195053, 3357, 1, 195054, 3358, 1, 195055, 3359, 1, 195056, 3360, 1,
  195057, 3361, 1, 195058, 3362, 1, 195059, 3363, 1, 195060, 3364, 1,
  195061, 3365, 1, 195062, 3366, 1, 195063, 3367, 1, 195064, 3368, 1,
  195065, 3369, 1, 195066, 3370, 1, 195067, 3371, 1, 195068, 3372, 1,
  195069, 3373, 1, 195070, 3374, 1, 195071, 3375, 1, 195072, 3376, 1,
  195073, 3377, 1, 195074, 3378, 1, 195075, 3379, 1, 195076, 3380, 1,
  195077, 3381, 1, 195078, 3382, 1, 195079, 3383, 1, 195080, 3384, 1,
  195081, 3385, 1, 195082, 3386, 1, 195083, 3387, 1, 195084, 3388, 1,
  195085, 3389, 1, 195086, 3390, 1, 195087, 3391, 1, 195088, 3392, 1,
  195089, 3393, 1, 195090, 3394, 1, 195091, 3395, 1, 195092, 3396, 1,
  195093, 3397, 1, 195094, 3398, 1, 195095, 3399, 1, 195096, 3400, 1,
  195097, 3401, 1, 195098, 3402, 1, 195099, 3403, 1, 195100, 3404, 1,
  195101, 3405, 1,
};
static SA_UNUSED const uint32_t sa_cx_uni_canon_pool[3406] = {
  65, 768, 65, 769, 65, 770, 65, 771, 65, 776, 65, 778, 67, 807, 69, 768,
  69, 769, 69, 770, 69, 776, 73, 768, 73, 769, 73, 770, 73, 776, 78, 771,
  79, 768, 79, 769, 79, 770, 79, 771, 79, 776, 85, 768, 85, 769, 85, 770,
  85, 776, 89, 769, 97, 768, 97, 769, 97, 770, 97, 771, 97, 776, 97, 778,
  99, 807, 101, 768, 101, 769, 101, 770, 101, 776, 105, 768, 105, 769, 105,
  770, 105, 776, 110, 771, 111, 768, 111, 769, 111, 770, 111, 771, 111, 776,
  117, 768, 117, 769, 117, 770, 117, 776, 121, 769, 121, 776, 65, 772, 97,
  772, 65, 774, 97, 774, 65, 808, 97, 808, 67, 769, 99, 769, 67, 770, 99,
  770, 67, 775, 99, 775, 67, 780, 99, 780, 68, 780, 100, 780, 69, 772, 101,
  772, 69, 774, 101, 774, 69, 775, 101, 775, 69, 808, 101, 808, 69, 780,
  101, 780, 71, 770, 103, 770, 71, 774, 103, 774, 71, 775, 103, 775, 71,
  807, 103, 807, 72, 770, 104, 770, 73, 771, 105, 771, 73, 772, 105, 772,
  73, 774, 105, 774, 73, 808, 105, 808, 73, 775, 74, 770, 106, 770, 75, 807,
  107, 807, 76, 769, 108, 769, 76, 807, 108, 807, 76, 780, 108, 780, 78,
  769, 110, 769, 78, 807, 110, 807, 78, 780, 110, 780, 79, 772, 111, 772,
  79, 774, 111, 774, 79, 779, 111, 779, 82, 769, 114, 769, 82, 807, 114,
  807, 82, 780, 114, 780, 83, 769, 115, 769, 83, 770, 115, 770, 83, 807,
  115, 807, 83, 780, 115, 780, 84, 807, 116, 807, 84, 780, 116, 780, 85,
  771, 117, 771, 85, 772, 117, 772, 85, 774, 117, 774, 85, 778, 117, 778,
  85, 779, 117, 779, 85, 808, 117, 808, 87, 770, 119, 770, 89, 770, 121,
  770, 89, 776, 90, 769, 122, 769, 90, 775, 122, 775, 90, 780, 122, 780, 79,
  795, 111, 795, 85, 795, 117, 795, 65, 780, 97, 780, 73, 780, 105, 780, 79,
  780, 111, 780, 85, 780, 117, 780, 85, 776, 772, 117, 776, 772, 85, 776,
  769, 117, 776, 769, 85, 776, 780, 117, 776, 780, 85, 776, 768, 117, 776,
  768, 65, 776, 772, 97, 776, 772, 65, 775, 772, 97, 775, 772, 198, 772,
  230, 772, 71, 780, 103, 780, 75, 780, 107, 780, 79, 808, 111, 808, 79,
  808, 772, 111, 808, 772, 439, 780, 658, 780, 106, 780, 71, 769, 103, 769,
  78, 768, 110, 768, 65, 778, 769, 97, 778, 769, 198, 769, 230, 769, 216,
  769, 248, 769, 65, 783, 97, 783, 65, 785, 97, 785, 69, 783, 101, 783, 69,
  785, 101, 785, 73, 783, 105, 783, 73, 785, 105, 785, 79, 783, 111, 783,
  79, 785, 111, 785, 82, 783, 114, 783, 82, 785, 114, 785, 85, 783, 117,
  783, 85, 785, 117, 785, 83, 806, 115, 806, 84, 806, 116, 806, 72, 780,
  104, 780, 65, 775, 97, 775, 69, 807, 101, 807, 79, 776, 772, 111, 776,
  772, 79, 771, 772, 111, 771, 772, 79, 775, 111, 775, 79, 775, 772, 111,
  775, 772, 89, 772, 121, 772, 768, 769, 787, 776, 769, 697, 59, 168, 769,
  913, 769, 183, 917, 769, 919, 769, 921, 769, 927, 769, 933, 769, 937, 769,
  953, 776, 769, 921, 776, 933, 776, 945, 769, 949, 769, 951, 769, 953, 769,
  965, 776, 769, 953, 776, 965, 776, 959, 769, 965, 769, 969, 769, 978, 769,
  978, 776, 1045, 768, 1045, 776, 1043, 769, 1030, 776, 1050, 769, 1048,
  768, 1059, 774, 1048, 774, 1080, 774, 1077, 768, 1077, 776, 1075, 769,
  1110, 776, 1082, 769, 1080, 768, 1091, 774, 1140, 783, 1141, 783, 1046,
  774, 1078, 774, 1040, 774, 1072, 774, 1040, 776, 1072, 776, 1045, 774,
  1077, 774, 1240, 776, 1241, 776, 1046, 776, 1078, 776, 1047, 776, 1079,
  776, 1048, 772, 1080, 772, 1048, 776, 1080, 776, 1054, 776, 1086, 776,
  1256, 776, 1257, 776, 1069, 776, 1101, 776, 1059, 772, 1091, 772, 1059,
  776, 1091, 776, 1059, 779, 1091, 779, 1063, 776, 1095, 776, 1067, 776,
  1099, 776, 1575, 1619, 1575, 1620, 1608, 1620, 1575, 1621, 1610, 1620,
  1749, 1620, 1729, 1620, 1746, 1620, 2344, 2364, 2352, 2364, 2355, 2364,
  2325, 2364, 2326, 2364, 2327, 2364, 2332, 2364, 2337, 2364, 2338, 2364,
  2347, 2364, 2351, 2364, 2503, 2494, 2503, 2519, 2465, 2492, 2466, 2492,
  2479, 2492, 2610, 2620, 2616, 2620, 2582, 2620, 2583, 2620, 2588, 2620,
  2603, 2620, 2887, 2902, 2887, 2878, 2887, 2903, 2849, 2876, 2850, 2876,
  2962, 3031, 3014, 3006, 3015, 3006, 3014, 3031, 3142, 3158, 3263, 3285,
  3270, 3285, 3270, 3286, 3270, 3266, 3270, 3266, 3285, 3398, 3390, 3399,
  3390, 3398, 3415, 3545, 3530, 3545, 3535, 3545, 3535, 3530, 3545, 3551,
  3906, 4023, 3916, 4023, 3921, 4023, 3926, 4023, 3931, 4023, 3904, 4021,
  3953, 3954, 3953, 3956, 4018, 3968, 4019, 3968, 3953, 3968, 3986, 4023,
  3996, 4023, 4001, 4023, 4006, 4023, 4011, 4023, 3984, 4021, 4133, 4142,
  6917, 6965, 6919, 6965, 6921, 6965, 6923, 6965, 6925, 6965, 6929, 6965,
  6970, 6965, 6972, 6965, 6974, 6965, 6975, 6965, 6978, 6965, 65, 805, 97,
  805, 66, 775, 98, 775, 66, 803, 98, 803, 66, 817, 98, 817, 67, 807, 769,
  99, 807, 769, 68, 775, 100, 775, 68, 803, 100, 803, 68, 817, 100, 817, 68,
  807, 100, 807, 68, 813, 100, 813, 69, 772, 768, 101, 772, 768, 69, 772,
  769, 101, 772, 769, 69, 813, 101, 813, 69, 816, 101, 816, 69, 807, 774,
  101, 807, 774, 70, 775, 102, 775, 71, 772, 103, 772, 72, 775, 104, 775,
  72, 803, 104, 803, 72, 776, 104, 776, 72, 807, 104, 807, 72, 814, 104,
  814, 73, 816, 105, 816, 73, 776, 769, 105, 776, 769, 75, 769, 107, 769,
  75, 803, 107, 803, 75, 817, 107, 817, 76, 803, 108, 803, 76, 803, 772,
  108, 803, 772, 76, 817, 108, 817, 76, 813, 108, 813, 77, 769, 109, 769,
  77, 775, 109, 775, 77, 803, 109, 803, 78, 775, 110, 775, 78, 803, 110,
  803, 78, 817, 110, 817, 78, 813, 110, 813, 79, 771, 769, 111, 771, 769,
  79, 771, 776, 111, 771, 776, 79, 772, 768, 111, 772, 768, 79, 772, 769,
  111, 772, 769, 80, 769, 112, 769, 80, 775, 112, 775, 82, 775, 114, 775,
  82, 803, 114, 803, 82, 803, 772, 114, 803, 772, 82, 817, 114, 817, 83,
  775, 115, 775, 83, 803, 115, 803, 83, 769, 775, 115, 769, 775, 83, 780,
  775, 115, 780, 775, 83, 803, 775, 115, 803, 775, 84, 775, 116, 775, 84,
  803, 116, 803, 84, 817, 116, 817, 84, 813, 116, 813, 85, 804, 117, 804,
  85, 816, 117, 816, 85, 813, 117, 813, 85, 771, 769, 117, 771, 769, 85,
  772, 776, 117, 772, 776, 86, 771, 118, 771, 86, 803, 118, 803, 87, 768,
  119, 768, 87, 769, 119, 769, 87, 776, 119, 776, 87, 775, 119, 775, 87,
  803, 119, 803, 88, 775, 120, 775, 88, 776, 120, 776, 89, 775, 121, 775,
  90, 770, 122, 770, 90, 803, 122, 803, 90, 817, 122, 817, 104, 817, 116,
  776, 119, 778, 121, 778, 383, 775, 65, 803, 97, 803, 65, 777, 97, 777, 65,
  770, 769, 97, 770, 769, 65, 770, 768, 97, 770, 768, 65, 770, 777, 97, 770,
  777, 65, 770, 771, 97, 770, 771, 65, 803, 770, 97, 803, 770, 65, 774, 769,
  97, 774, 769, 65, 774, 768, 97, 774, 768, 65, 774, 777, 97, 774, 777, 65,
  774, 771, 97, 774, 771, 65, 803, 774, 97, 803, 774, 69, 803, 101, 803, 69,
  777, 101, 777, 69, 771, 101, 771, 69, 770, 769, 101, 770, 769, 69, 770,
  768, 101, 770, 768, 69, 770, 777, 101, 770, 777, 69, 770, 771, 101, 770,
  771, 69, 803, 770, 101, 803, 770, 73, 777, 105, 777, 73, 803, 105, 803,
  79, 803, 111, 803, 79, 777, 111, 777, 79, 770, 769, 111, 770, 769, 79,
  770, 768, 111, 770, 768, 79, 770, 777, 111, 770, 777, 79, 770, 771, 111,
  770, 771, 79, 803, 770, 111, 803, 770, 79, 795, 769, 111, 795, 769, 79,
  795, 768, 111, 795, 768, 79, 795, 777, 111, 795, 777, 79, 795, 771, 111,
  795, 771, 79, 795, 803, 111, 795, 803, 85, 803, 117, 803, 85, 777, 117,
  777, 85, 795, 769, 117, 795, 769, 85, 795, 768, 117, 795, 768, 85, 795,
  777, 117, 795, 777, 85, 795, 771, 117, 795, 771, 85, 795, 803, 117, 795,
  803, 89, 768, 121, 768, 89, 803, 121, 803, 89, 777, 121, 777, 89, 771,
  121, 771, 945, 787, 945, 788, 945, 787, 768, 945, 788, 768, 945, 787, 769,
  945, 788, 769, 945, 787, 834, 945, 788, 834, 913, 787, 913, 788, 913, 787,
  768, 913, 788, 768, 913, 787, 769, 913, 788, 769, 913, 787, 834, 913, 788,
  834, 949, 787, 949, 788, 949, 787, 768, 949, 788, 768, 949, 787, 769, 949,
  788, 769, 917, 787, 917, 788, 917, 787, 768, 917, 788, 768, 917, 787, 769,
  917, 788, 769, 951, 787, 951, 788, 951, 787, 768, 951, 788, 768, 951, 787,
  769, 951, 788, 769, 951, 787, 834, 951, 788, 834, 919, 787, 919, 788, 919,
  787, 768, 919, 788, 768, 919, 787, 769, 919, 788, 769, 919, 787, 834, 919,
  788, 834, 953, 787, 953, 788, 953, 787, 768, 953, 788, 768, 953, 787, 769,
  953, 788, 769, 953, 787, 834, 953, 788, 834, 921, 787, 921, 788, 921, 787,
  768, 921, 788, 768, 921, 787, 769, 921, 788, 769, 921, 787, 834, 921, 788,
  834, 959, 787, 959, 788, 959, 787, 768, 959, 788, 768, 959, 787, 769, 959,
  788, 769, 927, 787, 927, 788, 927, 787, 768, 927, 788, 768, 927, 787, 769,
  927, 788, 769, 965, 787, 965, 788, 965, 787, 768, 965, 788, 768, 965, 787,
  769, 965, 788, 769, 965, 787, 834, 965, 788, 834, 933, 788, 933, 788, 768,
  933, 788, 769, 933, 788, 834, 969, 787, 969, 788, 969, 787, 768, 969, 788,
  768, 969, 787, 769, 969, 788, 769, 969, 787, 834, 969, 788, 834, 937, 787,
  937, 788, 937, 787, 768, 937, 788, 768, 937, 787, 769, 937, 788, 769, 937,
  787, 834, 937, 788, 834, 945, 768, 945, 769, 949, 768, 949, 769, 951, 768,
  951, 769, 953, 768, 953, 769, 959, 768, 959, 769, 965, 768, 965, 769, 969,
  768, 969, 769, 945, 787, 837, 945, 788, 837, 945, 787, 768, 837, 945, 788,
  768, 837, 945, 787, 769, 837, 945, 788, 769, 837, 945, 787, 834, 837, 945,
  788, 834, 837, 913, 787, 837, 913, 788, 837, 913, 787, 768, 837, 913, 788,
  768, 837, 913, 787, 769, 837, 913, 788, 769, 837, 913, 787, 834, 837, 913,
  788, 834, 837, 951, 787, 837, 951, 788, 837, 951, 787, 768, 837, 951, 788,
  768, 837, 951, 787, 769, 837, 951, 788, 769, 837, 951, 787, 834, 837, 951,
  788, 834, 837, 919, 787, 837, 919, 788, 837, 919, 787, 768, 837, 919, 788,
  768, 837, 919, 787, 769, 837, 919, 788, 769, 837, 919, 787, 834, 837, 919,
  788, 834, 837, 969, 787, 837, 969, 788, 837, 969, 787, 768, 837, 969, 788,
  768, 837, 969, 787, 769, 837, 969, 788, 769, 837, 969, 787, 834, 837, 969,
  788, 834, 837, 937, 787, 837, 937, 788, 837, 937, 787, 768, 837, 937, 788,
  768, 837, 937, 787, 769, 837, 937, 788, 769, 837, 937, 787, 834, 837, 937,
  788, 834, 837, 945, 774, 945, 772, 945, 768, 837, 945, 837, 945, 769, 837,
  945, 834, 945, 834, 837, 913, 774, 913, 772, 913, 768, 913, 769, 913, 837,
  953, 168, 834, 951, 768, 837, 951, 837, 951, 769, 837, 951, 834, 951, 834,
  837, 917, 768, 917, 769, 919, 768, 919, 769, 919, 837, 8127, 768, 8127,
  769, 8127, 834, 953, 774, 953, 772, 953, 776, 768, 953, 776, 769, 953,
  834, 953, 776, 834, 921, 774, 921, 772, 921, 768, 921, 769, 8190, 768,
  8190, 769, 8190, 834, 965, 774, 965, 772, 965, 776, 768, 965, 776, 769,
  961, 787, 961, 788, 965, 834, 965, 776, 834, 933, 774, 933, 772, 933, 768,
  933, 769, 929, 788, 168, 768, 168, 769, 96, 969, 768, 837, 969, 837, 969,
  769, 837, 969, 834, 969, 834, 837, 927, 768, 927, 769, 937, 768, 937, 769,
  937, 837, 180, 8194, 8195, 937, 75, 65, 778, 8592, 824, 8594, 824, 8596,
  824, 8656, 824, 8660, 824, 8658, 824, 8707, 824, 8712, 824, 8715, 824,
  8739, 824, 8741, 824, 8764, 824, 8771, 824, 8773, 824, 8776, 824, 61, 824,
  8801, 824, 8781, 824, 60, 824, 62, 824, 8804, 824, 8805, 824, 8818, 824,
  8819, 824, 8822, 824, 8823, 824, 8826, 824, 8827, 824, 8834, 824, 8835,
  824, 8838, 824, 8839, 824, 8866, 824, 8872, 824, 8873, 824, 8875, 824,
  8828, 824, 8829, 824, 8849, 824, 8850, 824, 8882, 824, 8883, 824, 8884,
  824, 8885, 824, 12296, 12297, 10973, 824, 12363, 12441, 12365, 12441,
  12367, 12441, 12369, 12441, 12371, 12441, 12373, 12441, 12375, 12441,
  12377, 12441, 12379, 12441, 12381, 12441, 12383, 12441, 12385, 12441,
  12388, 12441, 12390, 12441, 12392, 12441, 12399, 12441, 12399, 12442,
  12402, 12441, 12402, 12442, 12405, 12441, 12405, 12442, 12408, 12441,
  12408, 12442, 12411, 12441, 12411, 12442, 12358, 12441, 12445, 12441,
  12459, 12441, 12461, 12441, 12463, 12441, 12465, 12441, 12467, 12441,
  12469, 12441, 12471, 12441, 12473, 12441, 12475, 12441, 12477, 12441,
  12479, 12441, 12481, 12441, 12484, 12441, 12486, 12441, 12488, 12441,
  12495, 12441, 12495, 12442, 12498, 12441, 12498, 12442, 12501, 12441,
  12501, 12442, 12504, 12441, 12504, 12442, 12507, 12441, 12507, 12442,
  12454, 12441, 12527, 12441, 12528, 12441, 12529, 12441, 12530, 12441,
  12541, 12441, 35912, 26356, 36554, 36040, 28369, 20018, 21477, 40860,
  40860, 22865, 37329, 21895, 22856, 25078, 30313, 32645, 34367, 34746,
  35064, 37007, 27138, 27931, 28889, 29662, 33853, 37226, 39409, 20098,
  21365, 27396, 29211, 34349, 40478, 23888, 28651, 34253, 35172, 25289,
  33240, 34847, 24266, 26391, 28010, 29436, 37070, 20358, 20919, 21214,
  25796, 27347, 29200, 30439, 32769, 34310, 34396, 36335, 38706, 39791,
  40442, 30860, 31103, 32160, 33737, 37636, 40575, 35542, 22751, 24324,
  31840, 32894, 29282, 30922, 36034, 38647, 22744, 23650, 27155, 28122,
  28431, 32047, 32311, 38475, 21202, 32907, 20956, 20940, 31260, 32190,
  33777, 38517, 35712, 25295, 27138, 35582, 20025, 23527, 24594, 29575,
  30064, 21271, 30971, 20415, 24489, 19981, 27852, 25976, 32034, 21443,
  22622, 30465, 33865, 35498, 27578, 36784, 27784, 25342, 33509, 25504,
  30053, 20142, 20841, 20937, 26753, 31975, 33391, 35538, 37327, 21237,
  21570, 22899, 24300, 26053, 28670, 31018, 38317, 39530, 40599, 40654,
  21147, 26310, 27511, 36706, 24180, 24976, 25088, 25754, 28451, 29001,
  29833, 31178, 32244, 32879, 36646, 34030, 36899, 37706, 21015, 21155,
  21693, 28872, 35010, 35498, 24265, 24565, 25467, 27566, 31806, 29557,
  20196, 22265, 23527, 23994, 24604, 29618, 29801, 32666, 32838, 37428,
  38646, 38728, 38936, 20363, 31150, 37300, 38584, 24801, 20102, 20698,
  23534, 23615, 26009, 27138, 29134, 30274, 34044, 36988, 40845, 26248,
  38446, 21129, 26491, 26611, 27969, 28316, 29705, 30041, 30827, 32016,
  39006, 20845, 25134, 38520, 20523, 23833, 28138, 36650, 24459, 24900,
  26647, 29575, 38534, 21033, 21519, 23653, 26131, 26446, 26792, 27877,
  29702, 30178, 32633, 35023, 35041, 37324, 38626, 21311, 28346, 21533,
  29136, 29848, 34298, 38563, 40023, 40607, 26519, 28107, 33256, 31435,
  31520, 31890, 29376, 28825, 35672, 20160, 33590, 21050, 20999, 24230,
  25299, 31958, 23429, 27934, 26292, 36667, 34892, 38477, 35211, 24275,
  20800, 21952, 22618, 26228, 20958, 29482, 30410, 31036, 31070, 31077,
  31119, 38742, 31934, 32701, 34322, 35576, 36920, 37117, 39151, 39164,
  39208, 40372, 37086, 38583, 20398, 20711, 20813, 21193, 21220, 21329,
  21917, 22022, 22120, 22592, 22696, 23652, 23662, 24724, 24936, 24974,
  25074, 25935, 26082, 26257, 26757, 28023, 28186, 28450, 29038, 29227,
  29730, 30865, 31038, 31049, 31048, 31056, 31062, 31069, 31117, 31118,
  31296, 31361, 31680, 32244, 32265, 32321, 32626, 32773, 33261, 33401,
  33401, 33879, 35088, 35222, 35585, 35641, 36051, 36104, 36790, 36920,
  38627, 38911, 38971, 24693, 148206, 33304, 20006, 20917, 20840, 20352,
  20805, 20864, 21191, 21242, 21917, 21845, 21913, 21986, 22618, 22707,
  22852, 22868, 23138, 23336, 24274, 24281, 24425, 24493, 24792, 24910,
  24840, 24974, 24928, 25074, 25140, 25540, 25628, 25682, 25942, 26228,
  26391, 26395, 26454, 27513, 27578, 27969, 28379, 28363, 28450, 28702,
  29038, 30631, 29237, 29359, 29482, 29809, 29958, 30011, 30237, 30239,
  30410, 30427, 30452, 30538, 30528, 30924, 31409, 31680, 31867, 32091,
  32244, 32574, 32773, 33618, 33775, 34681, 35137, 35206, 35222, 35519,
  35576, 35531, 35585, 35582, 35565, 35641, 35722, 36104, 36664, 36978,
  37273, 37494, 38524, 38627, 38742, 38875, 38911, 38923, 38971, 39698,
  40860, 141386, 141380, 144341, 15261, 16408, 16441, 152137, 154832,
  163539, 40771, 40846, 1497, 1460, 1522, 1463, 1513, 1473, 1513, 1474,
  1513, 1468, 1473, 1513, 1468, 1474, 1488, 1463, 1488, 1464, 1488, 1468,
  1489, 1468, 1490, 1468, 1491, 1468, 1492, 1468, 1493, 1468, 1494, 1468,
  1496, 1468, 1497, 1468, 1498, 1468, 1499, 1468, 1500, 1468, 1502, 1468,
  1504, 1468, 1505, 1468, 1507, 1468, 1508, 1468, 1510, 1468, 1511, 1468,
  1512, 1468, 1513, 1468, 1514, 1468, 1493, 1465, 1489, 1471, 1499, 1471,
  1508, 1471, 69785, 69818, 69787, 69818, 69797, 69818, 69937, 69927, 69938,
  69927, 70471, 70462, 70471, 70487, 70841, 70842, 70841, 70832, 70841,
  70845, 71096, 71087, 71097, 71087, 71989, 71984, 119127, 119141, 119128,
  119141, 119128, 119141, 119150, 119128, 119141, 119151, 119128, 119141,
  119152, 119128, 119141, 119153, 119128, 119141, 119154, 119225, 119141,
  119226, 119141, 119225, 119141, 119150, 119226, 119141, 119150, 119225,
  119141, 119151, 119226, 119141, 119151, 20029, 20024, 20033, 131362,
  20320, 20398, 20411, 20482, 20602, 20633, 20711, 20687, 13470, 132666,
  20813, 20820, 20836, 20855, 132380, 13497, 20839, 20877, 132427, 20887,
  20900, 20172, 20908, 20917, 168415, 20981, 20995, 13535, 21051, 21062,
  21106, 21111, 13589, 21191, 21193, 21220, 21242, 21253, 21254, 21271,
  21321, 21329, 21338, 21363, 21373, 21375, 21375, 21375, 133676, 28784,
  21450, 21471, 133987, 21483, 21489, 21510, 21662, 21560, 21576, 21608,
  21666, 21750, 21776, 21843, 21859, 21892, 21892, 21913, 21931, 21939,
  21954, 22294, 22022, 22295, 22097, 22132, 20999, 22766, 22478, 22516,
  22541, 22411, 22578, 22577, 22700, 136420, 22770, 22775, 22790, 22810,
  22818, 22882, 136872, 136938, 23020, 23067, 23079, 23000, 23142, 14062,
  14076, 23304, 23358, 23358, 137672, 23491, 23512, 23527, 23539, 138008,
  23551, 23558, 24403, 23586, 14209, 23648, 23662, 23744, 23693, 138724,
  23875, 138726, 23918, 23915, 23932, 24033, 24034, 14383, 24061, 24104,
  24125, 24169, 14434, 139651, 14460, 24240, 24243, 24246, 24266, 172946,
  24318, 140081, 140081, 33281, 24354, 24354, 14535, 144056, 156122, 24418,
  24427, 14563, 24474, 24525, 24535, 24569, 24705, 14650, 14620, 24724,
  141012, 24775, 24904, 24908, 24910, 24908, 24954, 24974, 25010, 24996,
  25007, 25054, 25074, 25078, 25104, 25115, 25181, 25265, 25300, 25424,
  142092, 25405, 25340, 25448, 25475, 25572, 142321, 25634, 25541, 25513,
  14894, 25705, 25726, 25757, 25719, 14956, 25935, 25964, 143370, 26083,
  26360, 26185, 15129, 26257, 15112, 15076, 20882, 20885, 26368, 26268,
  32941, 17369, 26391, 26395, 26401, 26462, 26451, 144323, 15177, 26618,
  26501, 26706, 26757, 144493, 26766, 26655, 26900, 15261, 26946, 27043,
  27114, 27304, 145059, 27355, 15384, 27425, 145575, 27476, 15438, 27506,
  27551, 27578, 27579, 146061, 138507, 146170, 27726, 146620, 27839, 27853,
  27751, 27926, 27966, 28023, 27969, 28009, 28024, 28037, 146718, 27956,
  28207, 28270, 15667, 28363, 28359, 147153, 28153, 28526, 147294, 147342,
  28614, 28729, 28702, 28699, 15766, 28746, 28797, 28791, 28845, 132389,
  28997, 148067, 29084, 148395, 29224, 29237, 29264, 149000, 29312, 29333,
  149301, 149524, 29562, 29579, 16044, 29605, 16056, 16056, 29767, 29788,
  29809, 29829, 29898, 16155, 29988, 150582, 30014, 150674, 30064, 139679,
  30224, 151457, 151480, 151620, 16380, 16392, 30452, 151795, 151794,
  151833, 151859, 30494, 30495, 30495, 30538, 16441, 30603, 16454, 16534,
  152605, 30798, 30860, 30924, 16611, 153126, 31062, 153242, 153285, 31119,
  31211, 16687, 31296, 31306, 31311, 153980, 154279, 154279, 31470, 16898,
  154539, 31686, 31689, 16935, 154752, 31954, 17056, 31976, 31971, 32000,
  155526, 32099, 17153, 32199, 32258, 32325, 17204, 156200, 156231, 17241,
  156377, 32634, 156478, 32661, 32762, 32773, 156890, 156963, 32864, 157096,
  32880, 144223, 17365, 32946, 33027, 17419, 33086, 23221, 157607, 157621,
  144275, 144284, 33281, 33284, 36766, 17515, 33425, 33419, 33437, 21171,
  33457, 33459, 33469, 33510, 158524, 33509, 33565, 33635, 33709, 33571,
  33725, 33767, 33879, 33619, 33738, 33740, 33756, 158774, 159083, 158933,
  17707, 34033, 34035, 34070, 160714, 34148, 159532, 17757, 17761, 159665,
  159954, 17771, 34384, 34396, 34407, 34409, 34473, 34440, 34574, 34530,
  34681, 34600, 34667, 34694, 17879, 34785, 34817, 17913, 34912, 34915,
  161383, 35031, 35038, 17973, 35066, 13499, 161966, 162150, 18110, 18119,
  35488, 35565, 35722, 35925, 162984, 36011, 36033, 36123, 36215, 163631,
  133124, 36299, 36284, 36336, 133342, 36564, 36664, 165330, 165357, 37012,
  37105, 37137, 165678, 37147, 37432, 37591, 37592, 37500, 37881, 37909,
  166906, 38283, 18837, 38327, 167287, 18918, 38595, 23986, 38691, 168261,
  168474, 19054, 19062, 38880, 168970, 19122, 169110, 38923, 38923, 38953,
  169398, 39138, 19251, 39209, 39335, 39362, 39422, 19406, 170800, 39698,
  40000, 40189, 19662, 19693, 40295, 172238, 19704, 172293, 172558, 172689,
  40635, 19798, 40697, 40702, 40709, 40719, 40726, 40763, 173568,
};
static SA_UNUSED const uint32_t sa_cx_uni_compat_entries[17571] = {
  160, 0, 1, 168, 1, 2, 170, 3, 1, 175, 4, 2, 178, 6, 1, 179, 7, 1, 180, 8,
  2, 181, 10, 1, 184, 11, 2, 185, 13, 1, 186, 14, 1, 188, 15, 3, 189, 18, 3,
  190, 21, 3, 192, 24, 2, 193, 26, 2, 194, 28, 2, 195, 30, 2, 196, 32, 2,
  197, 34, 2, 199, 36, 2, 200, 38, 2, 201, 40, 2, 202, 42, 2, 203, 44, 2,
  204, 46, 2, 205, 48, 2, 206, 50, 2, 207, 52, 2, 209, 54, 2, 210, 56, 2,
  211, 58, 2, 212, 60, 2, 213, 62, 2, 214, 64, 2, 217, 66, 2, 218, 68, 2,
  219, 70, 2, 220, 72, 2, 221, 74, 2, 224, 76, 2, 225, 78, 2, 226, 80, 2,
  227, 82, 2, 228, 84, 2, 229, 86, 2, 231, 88, 2, 232, 90, 2, 233, 92, 2,
  234, 94, 2, 235, 96, 2, 236, 98, 2, 237, 100, 2, 238, 102, 2, 239, 104, 2,
  241, 106, 2, 242, 108, 2, 243, 110, 2, 244, 112, 2, 245, 114, 2, 246, 116,
  2, 249, 118, 2, 250, 120, 2, 251, 122, 2, 252, 124, 2, 253, 126, 2, 255,
  128, 2, 256, 130, 2, 257, 132, 2, 258, 134, 2, 259, 136, 2, 260, 138, 2,
  261, 140, 2, 262, 142, 2, 263, 144, 2, 264, 146, 2, 265, 148, 2, 266, 150,
  2, 267, 152, 2, 268, 154, 2, 269, 156, 2, 270, 158, 2, 271, 160, 2, 274,
  162, 2, 275, 164, 2, 276, 166, 2, 277, 168, 2, 278, 170, 2, 279, 172, 2,
  280, 174, 2, 281, 176, 2, 282, 178, 2, 283, 180, 2, 284, 182, 2, 285, 184,
  2, 286, 186, 2, 287, 188, 2, 288, 190, 2, 289, 192, 2, 290, 194, 2, 291,
  196, 2, 292, 198, 2, 293, 200, 2, 296, 202, 2, 297, 204, 2, 298, 206, 2,
  299, 208, 2, 300, 210, 2, 301, 212, 2, 302, 214, 2, 303, 216, 2, 304, 218,
  2, 306, 220, 2, 307, 222, 2, 308, 224, 2, 309, 226, 2, 310, 228, 2, 311,
  230, 2, 313, 232, 2, 314, 234, 2, 315, 236, 2, 316, 238, 2, 317, 240, 2,
  318, 242, 2, 319, 244, 2, 320, 246, 2, 323, 248, 2, 324, 250, 2, 325, 252,
  2, 326, 254, 2, 327, 256, 2, 328, 258, 2, 329, 260, 2, 332, 262, 2, 333,
  264, 2, 334, 266, 2, 335, 268, 2, 336, 270, 2, 337, 272, 2, 340, 274, 2,
  341, 276, 2, 342, 278, 2, 343, 280, 2, 344, 282, 2, 345, 284, 2, 346, 286,
  2, 347, 288, 2, 348, 290, 2, 349, 292, 2, 350, 294, 2, 351, 296, 2, 352,
  298, 2, 353, 300, 2, 354, 302, 2, 355, 304, 2, 356, 306, 2, 357, 308, 2,
  360, 310, 2, 361, 312, 2, 362, 314, 2, 363, 316, 2, 364, 318, 2, 365, 320,
  2, 366, 322, 2, 367, 324, 2, 368, 326, 2, 369, 328, 2, 370, 330, 2, 371,
  332, 2, 372, 334, 2, 373, 336, 2, 374, 338, 2, 375, 340, 2, 376, 342, 2,
  377, 344, 2, 378, 346, 2, 379, 348, 2, 380, 350, 2, 381, 352, 2, 382, 354,
  2, 383, 356, 1, 416, 357, 2, 417, 359, 2, 431, 361, 2, 432, 363, 2, 452,
  365, 3, 453, 368, 3, 454, 371, 3, 455, 374, 2, 456, 376, 2, 457, 378, 2,
  458, 380, 2, 459, 382, 2, 460, 384, 2, 461, 386, 2, 462, 388, 2, 463, 390,
  2, 464, 392, 2, 465, 394, 2, 466, 396, 2, 467, 398, 2, 468, 400, 2, 469,
  402, 3, 470, 405, 3, 471, 408, 3, 472, 411, 3, 473, 414, 3, 474, 417, 3,
  475, 420, 3, 476, 423, 3, 478, 426, 3, 479, 429, 3, 480, 432, 3, 481, 435,
  3, 482, 438, 2, 483, 440, 2, 486, 442, 2, 487, 444, 2, 488, 446, 2, 489,
  448, 2, 490, 450, 2, 491, 452, 2, 492, 454, 3, 493, 457, 3, 494, 460, 2,
  495, 462, 2, 496, 464, 2, 497, 466, 2, 498, 468, 2, 499, 470, 2, 500, 472,
  2, 501, 474, 2, 504, 476, 2, 505, 478, 2, 506, 480, 3, 507, 483, 3, 508,
  486, 2, 509, 488, 2, 510, 490, 2, 511, 492, 2, 512, 494, 2, 513, 496, 2,
  514, 498, 2, 515, 500, 2, 516, 502, 2, 517, 504, 2, 518, 506, 2, 519, 508,
  2, 520, 510, 2, 521, 512, 2, 522, 514, 2, 523, 516, 2, 524, 518, 2, 525,
  520, 2, 526, 522, 2, 527, 524, 2, 528, 526, 2, 529, 528, 2, 530, 530, 2,
  531, 532, 2, 532, 534, 2, 533, 536, 2, 534, 538, 2, 535, 540, 2, 536, 542,
  2, 537, 544, 2, 538, 546, 2, 539, 548, 2, 542, 550, 2, 543, 552, 2, 550,
  554, 2, 551, 556, 2, 552, 558, 2, 553, 560, 2, 554, 562, 3, 555, 565, 3,
  556, 568, 3, 557, 571, 3, 558, 574, 2, 559, 576, 2, 560, 578, 3, 561, 581,
  3, 562, 584, 2, 563, 586, 2, 688, 588, 1, 689, 589, 1, 690, 590, 1, 691,
  591, 1, 692, 592, 1, 693, 593, 1, 694, 594, 1, 695, 595, 1, 696, 596, 1,
  728, 597, 2, 729, 599, 2, 730, 601, 2, 731, 603, 2, 732, 605, 2, 733, 607,
  2, 736, 609, 1, 737, 610, 1, 738, 611, 1, 739, 612, 1, 740, 613, 1, 832,
  614, 1, 833, 615, 1, 835, 616, 1, 836, 617, 2, 884, 619, 1, 890, 620, 2,
  894, 622, 1, 900, 623, 2, 901, 625, 3, 902, 628, 2, 903, 630, 1, 904, 631,
  2, 905, 633, 2, 906, 635, 2, 908, 637, 2, 910, 639, 2, 911, 641, 2, 912,
  643, 3, 938, 646, 2, 939, 648, 2, 940, 650, 2, 941, 652, 2, 942, 654, 2,
  943, 656, 2, 944, 658, 3, 970, 661, 2, 971, 663, 2, 972, 665, 2, 973, 667,
  2, 974, 669, 2, 976, 671, 1, 977, 672, 1, 978, 673, 1, 979, 674, 2, 980,
  676, 2, 981, 678, 1, 982, 679, 1, 1008, 680, 1, 1009, 681, 1, 1010, 682,
  1, 1012, 683, 1, 1013, 684, 1, 1017, 685, 1, 1024, 686, 2, 1025, 688, 2,
  1027, 690, 2, 1031, 692, 2, 1036, 694, 2, 1037, 696, 2, 1038, 698, 2,
  1049, 700, 2, 1081, 702, 2, 1104, 704, 2, 1105, 706, 2, 1107, 708, 2,
  1111, 710, 2, 1116, 712, 2, 1117, 714, 2, 1118, 716, 2, 1142, 718, 2,
  1143, 720, 2, 1217, 722, 2, 1218, 724, 2, 1232, 726, 2, 1233, 728, 2,
  1234, 730, 2, 1235, 732, 2, 1238, 734, 2, 1239, 736, 2, 1242, 738, 2,
  1243, 740, 2, 1244, 742, 2, 1245, 744, 2, 1246, 746, 2, 1247, 748, 2,
  1250, 750, 2, 1251, 752, 2, 1252, 754, 2, 1253, 756, 2, 1254, 758, 2,
  1255, 760, 2, 1258, 762, 2, 1259, 764, 2, 1260, 766, 2, 1261, 768, 2,
  1262, 770, 2, 1263, 772, 2, 1264, 774, 2, 1265, 776, 2, 1266, 778, 2,
  1267, 780, 2, 1268, 782, 2, 1269, 784, 2, 1272, 786, 2, 1273, 788, 2,
  1415, 790, 2, 1570, 792, 2, 1571, 794, 2, 1572, 796, 2, 1573, 798, 2,
  1574, 800, 2, 1653, 802, 2, 1654, 804, 2, 1655, 806, 2, 1656, 808, 2,
  1728, 810, 2, 1730, 812, 2, 1747, 814, 2, 2345, 816, 2, 2353, 818, 2,
  2356, 820, 2, 2392, 822, 2, 2393, 824, 2, 2394, 826, 2, 2395, 828, 2,
  2396, 830, 2, 2397, 832, 2, 2398, 834, 2, 2399, 836, 2, 2507, 838, 2,
  2508, 840, 2, 2524, 842, 2, 2525, 844, 2, 2527, 846, 2, 2611, 848, 2,
  2614, 850, 2, 2649, 852, 2, 2650, 854, 2, 2651, 856, 2, 2654, 858, 2,
  2888, 860, 2, 2891, 862, 2, 2892, 864, 2, 2908, 866, 2, 2909, 868, 2,
  2964, 870, 2, 3018, 872, 2, 3019, 874, 2, 3020, 876, 2, 3144, 878, 2,
  3264, 880, 2, 3271, 882, 2, 3272, 884, 2, 3274, 886, 2, 3275, 888, 3,
  3402, 891, 2, 3403, 893, 2, 3404, 895, 2, 3546, 897, 2, 3548, 899, 2,
  3549, 901, 3, 3550, 904, 2, 3635, 906, 2, 3763, 908, 2, 3804, 910, 2,
  3805, 912, 2, 3852, 914, 1, 3907, 915, 2, 3917, 917, 2, 3922, 919, 2,
  3927, 921, 2, 3932, 923, 2, 3945, 925, 2, 3955, 927, 2, 3957, 929, 2,
  3958, 931, 2, 3959, 933, 3, 3960, 936, 2, 3961, 938, 3, 3969, 941, 2,
  3987, 943, 2, 3997, 945, 2, 4002, 947, 2, 4007, 949, 2, 4012, 951, 2,
  4025, 953, 2, 4134, 955, 2, 4348, 957, 1, 6918, 958, 2, 6920, 960, 2,
  6922, 962, 2, 6924, 964, 2, 6926, 966, 2, 6930, 968, 2, 6971, 970, 2,
  6973, 972, 2, 6976, 974, 2, 6977, 976, 2, 6979, 978, 2, 7468, 980, 1,
  7469, 981, 1, 7470, 982, 1, 7472, 983, 1, 7473, 984, 1, 7474, 985, 1,
  7475, 986, 1, 7476, 987, 1, 7477, 988, 1, 7478, 989, 1, 7479, 990, 1,
  7480, 991, 1, 7481, 992, 1, 7482, 993, 1, 7484, 994, 1, 7485, 995, 1,
  7486, 996, 1, 7487, 997, 1, 7488, 998, 1, 7489, 999, 1, 7490, 1000, 1,
  7491, 1001, 1, 7492, 1002, 1, 7493, 1003, 1, 7494, 1004, 1, 7495, 1005, 1,
  7496, 1006, 1, 7497, 1007, 1, 7498, 1008, 1, 7499, 1009, 1, 7500, 1010, 1,
  7501, 1011, 1, 7503, 1012, 1, 7504, 1013, 1, 7505, 1014, 1, 7506, 1015, 1,
  7507, 1016, 1, 7508, 1017, 1, 7509, 1018, 1, 7510, 1019, 1, 7511, 1020, 1,
  7512, 1021, 1, 7513, 1022, 1, 7514, 1023, 1, 7515, 1024, 1, 7516, 1025, 1,
  7517, 1026, 1, 7518, 1027, 1, 7519, 1028, 1, 7520, 1029, 1, 7521, 1030, 1,
  7522, 1031, 1, 7523, 1032, 1, 7524, 1033, 1, 7525, 1034, 1, 7526, 1035, 1,
  7527, 1036, 1, 7528, 1037, 1, 7529, 1038, 1, 7530, 1039, 1, 7544, 1040, 1,
  7579, 1041, 1, 7580, 1042, 1, 7581, 1043, 1, 7582, 1044, 1, 7583, 1045, 1,
  7584, 1046, 1, 7585, 1047, 1, 7586, 1048, 1, 7587, 1049, 1, 7588, 1050, 1,
  7589, 1051, 1, 7590, 1052, 1, 7591, 1053, 1, 7592, 1054, 1, 7593, 1055, 1,
  7594, 1056, 1, 7595, 1057, 1, 7596, 1058, 1, 7597, 1059, 1, 7598, 1060, 1,
  7599, 1061, 1, 7600, 1062, 1, 7601, 1063, 1, 7602, 1064, 1, 7603, 1065, 1,
  7604, 1066, 1, 7605, 1067, 1, 7606, 1068, 1, 7607, 1069, 1, 7608, 1070, 1,
  7609, 1071, 1, 7610, 1072, 1, 7611, 1073, 1, 7612, 1074, 1, 7613, 1075, 1,
  7614, 1076, 1, 7615, 1077, 1, 7680, 1078, 2, 7681, 1080, 2, 7682, 1082, 2,
  7683, 1084, 2, 7684, 1086, 2, 7685, 1088, 2, 7686, 1090, 2, 7687, 1092, 2,
  7688, 1094, 3, 7689, 1097, 3, 7690, 1100, 2, 7691, 1102, 2, 7692, 1104, 2,
  7693, 1106, 2, 7694, 1108, 2, 7695, 1110, 2, 7696, 1112, 2, 7697, 1114, 2,
  7698, 1116, 2, 7699, 1118, 2, 7700, 1120, 3, 7701, 1123, 3, 7702, 1126, 3,
  7703, 1129, 3, 7704, 1132, 2, 7705, 1134, 2, 7706, 1136, 2, 7707, 1138, 2,
  7708, 1140, 3, 7709, 1143, 3, 7710, 1146, 2, 7711, 1148, 2, 7712, 1150, 2,
  7713, 1152, 2, 7714, 1154, 2, 7715, 1156, 2, 7716, 1158, 2, 7717, 1160, 2,
  7718, 1162, 2, 7719, 1164, 2, 7720, 1166, 2, 7721, 1168, 2, 7722, 1170, 2,
  7723, 1172, 2, 7724, 1174, 2, 7725, 1176, 2, 7726, 1178, 3, 7727, 1181, 3,
  7728, 1184, 2, 7729, 1186, 2, 7730, 1188, 2, 7731, 1190, 2, 7732, 1192, 2,
  7733, 1194, 2, 7734, 1196, 2, 7735, 1198, 2, 7736, 1200, 3, 7737, 1203, 3,
  7738, 1206, 2, 7739, 1208, 2, 7740, 1210, 2, 7741, 1212, 2, 7742, 1214, 2,
  7743, 1216, 2, 7744, 1218, 2, 7745, 1220, 2, 7746, 1222, 2, 7747, 1224, 2,
  7748, 1226, 2, 7749, 1228, 2, 7750, 1230, 2, 7751, 1232, 2, 7752, 1234, 2,
  7753, 1236, 2, 7754, 1238, 2, 7755, 1240, 2, 7756, 1242, 3, 7757, 1245, 3,
  7758, 1248, 3, 7759, 1251, 3, 7760, 1254, 3, 7761, 1257, 3, 7762, 1260, 3,
  7763, 1263, 3, 7764, 1266, 2, 7765, 1268, 2, 7766, 1270, 2, 7767, 1272, 2,
  7768, 1274, 2, 7769, 1276, 2, 7770, 1278, 2, 7771, 1280, 2, 7772, 1282, 3,
  7773, 1285, 3, 7774, 1288, 2, 7775, 1290, 2, 7776, 1292, 2, 7777, 1294, 2,
  7778, 1296, 2, 7779, 1298, 2, 7780, 1300, 3, 7781, 1303, 3, 7782, 1306, 3,
  7783, 1309, 3, 7784, 1312, 3, 7785, 1315, 3, 7786, 1318, 2, 7787, 1320, 2,
  7788, 1322, 2, 7789, 1324, 2, 7790, 1326, 2, 7791, 1328, 2, 7792, 1330, 2,
  7793, 1332, 2, 7794, 1334, 2, 7795, 1336, 2, 7796, 1338, 2, 7797, 1340, 2,
  7798, 1342, 2, 7799, 1344, 2, 7800, 1346, 3, 7801, 1349, 3, 7802, 1352, 3,
  7803, 1355, 3, 7804, 1358, 2, 7805, 1360, 2, 7806, 1362, 2, 7807, 1364, 2,
  7808, 1366, 2, 7809, 1368, 2, 7810, 1370, 2, 7811, 1372, 2, 7812, 1374, 2,
  7813, 1376, 2, 7814, 1378, 2, 7815, 1380, 2, 7816, 1382, 2, 7817, 1384, 2,
  7818, 1386, 2, 7819, 1388, 2, 7820, 1390, 2, 7821, 1392, 2, 7822, 1394, 2,
  7823, 1396, 2, 7824, 1398, 2, 7825, 1400, 2, 7826, 1402, 2, 7827, 1404, 2,
  7828, 1406, 2, 7829, 1408, 2, 7830, 1410, 2, 7831, 1412, 2, 7832, 1414, 2,
  7833, 1416, 2, 7834, 1418, 2, 7835, 1420, 2, 7840, 1422, 2, 7841, 1424, 2,
  7842, 1426, 2, 7843, 1428, 2, 7844, 1430, 3, 7845, 1433, 3, 7846, 1436, 3,
  7847, 1439, 3, 7848, 1442, 3, 7849, 1445, 3, 7850, 1448, 3, 7851, 1451, 3,
  7852, 1454, 3, 7853, 1457, 3, 7854, 1460, 3, 7855, 1463, 3, 7856, 1466, 3,
  7857, 1469, 3, 7858, 1472, 3, 7859, 1475, 3, 7860, 1478, 3, 7861, 1481, 3,
  7862, 1484, 3, 7863, 1487, 3, 7864, 1490, 2, 7865, 1492, 2, 7866, 1494, 2,
  7867, 1496, 2, 7868, 1498, 2, 7869, 1500, 2, 7870, 1502, 3, 7871, 1505, 3,
  7872, 1508, 3, 7873, 1511, 3, 7874, 1514, 3, 7875, 1517, 3, 7876, 1520, 3,
  7877, 1523, 3, 7878, 1526, 3, 7879, 1529, 3, 7880, 1532, 2, 7881, 1534, 2,
  7882, 1536, 2, 7883, 1538, 2, 7884, 1540, 2, 7885, 1542, 2, 7886, 1544, 2,
  7887, 1546, 2, 7888, 1548, 3, 7889, 1551, 3, 7890, 1554, 3, 7891, 1557, 3,
  7892, 1560, 3, 7893, 1563, 3, 7894, 1566, 3, 7895, 1569, 3, 7896, 1572, 3,
  7897, 1575, 3, 7898, 1578, 3, 7899, 1581, 3, 7900, 1584, 3, 7901, 1587, 3,
  7902, 1590, 3, 7903, 1593, 3, 7904, 1596, 3, 7905, 1599, 3, 7906, 1602, 3,
  7907, 1605, 3, 7908, 1608, 2, 7909, 1610, 2, 7910, 1612, 2, 7911, 1614, 2,
  7912, 1616, 3, 7913, 1619, 3, 7914, 1622, 3, 7915, 1625, 3, 7916, 1628, 3,
  7917, 1631, 3, 7918, 1634, 3, 7919, 1637, 3, 7920, 1640, 3, 7921, 1643, 3,
  7922, 1646, 2, 7923, 1648, 2, 7924, 1650, 2, 7925, 1652, 2, 7926, 1654, 2,
  7927, 1656, 2, 7928, 1658, 2, 7929, 1660, 2, 7936, 1662, 2, 7937, 1664, 2,
  7938, 1666, 3, 7939, 1669, 3, 7940, 1672, 3, 7941, 1675, 3, 7942, 1678, 3,
  7943, 1681, 3, 7944, 1684, 2, 7945, 1686, 2, 7946, 1688, 3, 7947, 1691, 3,
  7948, 1694, 3, 7949, 1697, 3, 7950, 1700, 3, 7951, 1703, 3, 7952, 1706, 2,
  7953, 1708, 2, 7954, 1710, 3, 7955, 1713, 3, 7956, 1716, 3, 7957, 1719, 3,
  7960, 1722, 2, 7961, 1724, 2, 7962, 1726, 3, 7963, 1729, 3, 7964, 1732, 3,
  7965, 1735, 3, 7968, 1738, 2, 7969, 1740, 2, 7970, 1742, 3, 7971, 1745, 3,
  7972, 1748, 3, 7973, 1751, 3, 7974, 1754, 3, 7975, 1757, 3, 7976, 1760, 2,
  7977, 1762, 2, 7978, 1764, 3, 7979, 1767, 3, 7980, 1770, 3, 7981, 1773, 3,
  7982, 1776, 3, 7983, 1779, 3, 7984, 1782, 2, 7985, 1784, 2, 7986, 1786, 3,
  7987, 1789, 3, 7988, 1792, 3, 7989, 1795, 3, 7990, 1798, 3, 7991, 1801, 3,
  7992, 1804, 2, 7993, 1806, 2, 7994, 1808, 3, 7995, 1811, 3, 7996, 1814, 3,
  7997, 1817, 3, 7998, 1820, 3, 7999, 1823, 3, 8000, 1826, 2, 8001, 1828, 2,
  8002, 1830, 3, 8003, 1833, 3, 8004, 1836, 3, 8005, 1839, 3, 8008, 1842, 2,
  8009, 1844, 2, 8010, 1846, 3, 8011, 1849, 3, 8012, 1852, 3, 8013, 1855, 3,
  8016, 1858, 2, 8017, 1860, 2, 8018, 1862, 3, 8019, 1865, 3, 8020, 1868, 3,
  8021, 1871, 3, 8022, 1874, 3, 8023, 1877, 3, 8025, 1880, 2, 8027, 1882, 3,
  8029, 1885, 3, 8031, 1888, 3, 8032, 1891, 2, 8033, 1893, 2, 8034, 1895, 3,
  8035, 1898, 3, 8036, 1901, 3, 8037, 1904, 3, 8038, 1907, 3, 8039, 1910, 3,
  8040, 1913, 2, 8041, 1915, 2, 8042, 1917, 3, 8043, 1920, 3, 8044, 1923, 3,
  8045, 1926, 3, 8046, 1929, 3, 8047, 1932, 3, 8048, 1935, 2, 8049, 1937, 2,
  8050, 1939, 2, 8051, 1941, 2, 8052, 1943, 2, 8053, 1945, 2, 8054, 1947, 2,
  8055, 1949, 2, 8056, 1951, 2, 8057, 1953, 2, 8058, 1955, 2, 8059, 1957, 2,
  8060, 1959, 2, 8061, 1961, 2, 8064, 1963, 3, 8065, 1966, 3, 8066, 1969, 4,
  8067, 1973, 4, 8068, 1977, 4, 8069, 1981, 4, 8070, 1985, 4, 8071, 1989, 4,
  8072, 1993, 3, 8073, 1996, 3, 8074, 1999, 4, 8075, 2003, 4, 8076, 2007, 4,
  8077, 2011, 4, 8078, 2015, 4, 8079, 2019, 4, 8080, 2023, 3, 8081, 2026, 3,
  8082, 2029, 4, 8083, 2033, 4, 8084, 2037, 4, 8085, 2041, 4, 8086, 2045, 4,
  8087, 2049, 4, 8088, 2053, 3, 8089, 2056, 3, 8090, 2059, 4, 8091, 2063, 4,
  8092, 2067, 4, 8093, 2071, 4, 8094, 2075, 4, 8095, 2079, 4, 8096, 2083, 3,
  8097, 2086, 3, 8098, 2089, 4, 8099, 2093, 4, 8100, 2097, 4, 8101, 2101, 4,
  8102, 2105, 4, 8103, 2109, 4, 8104, 2113, 3, 8105, 2116, 3, 8106, 2119, 4,
  8107, 2123, 4, 8108, 2127, 4, 8109, 2131, 4, 8110, 2135, 4, 8111, 2139, 4,
  8112, 2143, 2, 8113, 2145, 2, 8114, 2147, 3, 8115, 2150, 2, 8116, 2152, 3,
  8118, 2155, 2, 8119, 2157, 3, 8120, 2160, 2, 8121, 2162, 2, 8122, 2164, 2,
  8123, 2166, 2, 8124, 2168, 2, 8125, 2170, 2, 8126, 2172, 1, 8127, 2173, 2,
  8128, 2175, 2, 8129, 2177, 3, 8130, 2180, 3, 8131, 2183, 2, 8132, 2185, 3,
  8134, 2188, 2, 8135, 2190, 3, 8136, 2193, 2, 8137, 2195, 2, 8138, 2197, 2,
  8139, 2199, 2, 8140, 2201, 2, 8141, 2203, 3, 8142, 2206, 3, 8143, 2209, 3,
  8144, 2212, 2, 8145, 2214, 2, 8146, 2216, 3, 8147, 2219, 3, 8150, 2222, 2,
  8151, 2224, 3, 8152, 2227, 2, 8153, 2229, 2, 8154, 2231, 2, 8155, 2233, 2,
  8157, 2235, 3, 8158, 2238, 3, 8159, 2241, 3, 8160, 2244, 2, 8161, 2246, 2,
  8162, 2248, 3, 8163, 2251, 3, 8164, 2254, 2, 8165, 2256, 2, 8166, 2258, 2,
  8167, 2260, 3, 8168, 2263, 2, 8169, 2265, 2, 8170, 2267, 2, 8171, 2269, 2,
  8172, 2271, 2, 8173, 2273, 3, 8174, 2276, 3, 8175, 2279, 1, 8178, 2280, 3,
  8179, 2283, 2, 8180, 2285, 3, 8182, 2288, 2, 8183, 2290, 3, 8184, 2293, 2,
  8185, 2295, 2, 8186, 2297, 2, 8187, 2299, 2, 8188, 2301, 2, 8189, 2303, 2,
  8190, 2305, 2, 8192, 2307, 1, 8193, 2308, 1, 8194, 2309, 1, 8195, 2310, 1,
  8196, 2311, 1, 8197, 2312, 1, 8198, 2313, 1, 8199, 2314, 1, 8200, 2315, 1,
  8201, 2316, 1, 8202, 2317, 1, 8209, 2318, 1, 8215, 2319, 2, 8228, 2321, 1,
  8229, 2322, 2, 8230, 2324, 3, 8239, 2327, 1, 8243, 2328, 2, 8244, 2330, 3,
  8246, 2333, 2, 8247, 2335, 3, 8252, 2338, 2, 8254, 2340, 2, 8263, 2342, 2,
  8264, 2344, 2, 8265, 2346, 2, 8279, 2348, 4, 8287, 2352, 1, 8304, 2353, 1,
  8305, 2354, 1, 8308, 2355, 1, 8309, 2356, 1, 8310, 2357, 1, 8311, 2358, 1,
  8312, 2359, 1, 8313, 2360, 1, 8314, 2361, 1, 8315, 2362, 1, 8316, 2363, 1,
  8317, 2364, 1, 8318, 2365, 1, 8319, 2366, 1, 8320, 2367, 1, 8321, 2368, 1,
  8322, 2369, 1, 8323, 2370, 1, 8324, 2371, 1, 8325, 2372, 1, 8326, 2373, 1,
  8327, 2374, 1, 8328, 2375, 1, 8329, 2376, 1, 8330, 2377, 1, 8331, 2378, 1,
  8332, 2379, 1, 8333, 2380, 1, 8334, 2381, 1, 8336, 2382, 1, 8337, 2383, 1,
  8338, 2384, 1, 8339, 2385, 1, 8340, 2386, 1, 8341, 2387, 1, 8342, 2388, 1,
  8343, 2389, 1, 8344, 2390, 1, 8345, 2391, 1, 8346, 2392, 1, 8347, 2393, 1,
  8348, 2394, 1, 8360, 2395, 2, 8448, 2397, 3, 8449, 2400, 3, 8450, 2403, 1,
  8451, 2404, 2, 8453, 2406, 3, 8454, 2409, 3, 8455, 2412, 1, 8457, 2413, 2,
  8458, 2415, 1, 8459, 2416, 1, 8460, 2417, 1, 8461, 2418, 1, 8462, 2419, 1,
  8463, 2420, 1, 8464, 2421, 1, 8465, 2422, 1, 8466, 2423, 1, 8467, 2424, 1,
  8469, 2425, 1, 8470, 2426, 2, 8473, 2428, 1, 8474, 2429, 1, 8475, 2430, 1,
  8476, 2431, 1, 8477, 2432, 1, 8480, 2433, 2, 8481, 2435, 3, 8482, 2438, 2,
  8484, 2440, 1, 8486, 2441, 1, 8488, 2442, 1, 8490, 2443, 1, 8491, 2444, 2,
  8492, 2446, 1, 8493, 2447, 1, 8495, 2448, 1, 8496, 2449, 1, 8497, 2450, 1,
  8499, 2451, 1, 8500, 2452, 1, 8501, 2453, 1, 8502, 2454, 1, 8503, 2455, 1,
  8504, 2456, 1, 8505, 2457, 1, 8507, 2458, 3, 8508, 2461, 1, 8509, 2462, 1,
  8510, 2463, 1, 8511, 2464, 1, 8512, 2465, 1, 8517, 2466, 1, 8518, 2467, 1,
  8519, 2468, 1, 8520, 2469, 1, 8521, 2470, 1, 8528, 2471, 3, 8529, 2474, 3,
  8530, 2477, 4, 8531, 2481, 3, 8532, 2484, 3, 8533, 2487, 3, 8534, 2490, 3,
  8535, 2493, 3, 8536, 2496, 3, 8537, 2499, 3, 8538, 2502, 3, 8539, 2505, 3,
  8540, 2508, 3, 8541, 2511, 3, 8542, 2514, 3, 8543, 2517, 2, 8544, 2519, 1,
  8545, 2520, 2, 8546, 2522, 3, 8547, 2525, 2, 8548, 2527, 1, 8549, 2528, 2,
  8550, 2530, 3, 8551, 2533, 4, 8552, 2537, 2, 8553, 2539, 1, 8554, 2540, 2,
  8555, 2542, 3, 8556, 2545, 1, 8557, 2546, 1, 8558, 2547, 1, 8559, 2548, 1,
  8560, 2549, 1, 8561, 2550, 2, 8562, 2552, 3, 8563, 2555, 2, 8564, 2557, 1,
  8565, 2558, 2, 8566, 2560, 3, 8567, 2563, 4, 8568, 2567, 2, 8569, 2569, 1,
  8570, 2570, 2, 8571, 2572, 3, 8572, 2575, 1, 8573, 2576, 1, 8574, 2577, 1,
  8575, 2578, 1, 8585, 2579, 3, 8602, 2582, 2, 8603, 2584, 2, 8622, 2586, 2,
  8653, 2588, 2, 8654, 2590, 2, 8655, 2592, 2, 8708, 2594, 2, 8713, 2596, 2,
  8716, 2598, 2, 8740, 2600, 2, 8742, 2602, 2, 8748, 2604, 2, 8749, 2606, 3,
  8751, 2609, 2, 8752, 2611, 3, 8769, 2614, 2, 8772, 2616, 2, 8775, 2618, 2,
  8777, 2620, 2, 8800, 2622, 2, 8802, 2624, 2, 8813, 2626, 2, 8814, 2628, 2,
  8815, 2630, 2, 8816, 2632, 2, 8817, 2634, 2, 8820, 2636, 2, 8821, 2638, 2,
  8824, 2640, 2, 8825, 2642, 2, 8832, 2644, 2, 8833, 2646, 2, 8836, 2648, 2,
  8837, 2650, 2, 8840, 2652, 2, 8841, 2654, 2, 8876, 2656, 2, 8877, 2658, 2,
  8878, 2660, 2, 8879, 2662, 2, 8928, 2664, 2, 8929, 2666, 2, 8930, 2668, 2,
  8931, 2670, 2, 8938, 2672, 2, 8939, 2674, 2, 8940, 2676, 2, 8941, 2678, 2,
  9001, 2680, 1, 9002, 2681, 1, 9312, 2682, 1, 9313, 2683, 1, 9314, 2684, 1,
  9315, 2685, 1, 9316, 2686, 1, 9317, 2687, 1, 9318, 2688, 1, 9319, 2689, 1,
  9320, 2690, 1, 9321, 2691, 2, 9322, 2693, 2, 9323, 2695, 2, 9324, 2697, 2,
  9325, 2699, 2, 9326, 2701, 2, 9327, 2703, 2, 9328, 2705, 2, 9329, 2707, 2,
  9330, 2709, 2, 9331, 2711, 2, 9332, 2713, 3, 9333, 2716, 3, 9334, 2719, 3,
  9335, 2722, 3, 9336, 2725, 3, 9337, 2728, 3, 9338, 2731, 3, 9339, 2734, 3,
  9340, 2737, 3, 9341, 2740, 4, 9342, 2744, 4, 9343, 2748, 4, 9344, 2752, 4,
  9345, 2756, 4, 9346, 2760, 4, 9347, 2764, 4, 9348, 2768, 4, 9349, 2772, 4,
  9350, 2776, 4, 9351, 2780, 4, 9352, 2784, 2, 9353, 2786, 2, 9354, 2788, 2,
  9355, 2790, 2, 9356, 2792, 2, 9357, 2794, 2, 9358, 2796, 2, 9359, 2798, 2,
  9360, 2800, 2, 9361, 2802, 3, 9362, 2805, 3, 9363, 2808, 3, 9364, 2811, 3,
  9365, 2814, 3, 9366, 2817, 3, 9367, 2820, 3, 9368, 2823, 3, 9369, 2826, 3,
  9370, 2829, 3, 9371, 2832, 3, 9372, 2835, 3, 9373, 2838, 3, 9374, 2841, 3,
  9375, 2844, 3, 9376, 2847, 3, 9377, 2850, 3, 9378, 2853, 3, 9379, 2856, 3,
  9380, 2859, 3, 9381, 2862, 3, 9382, 2865, 3, 9383, 2868, 3, 9384, 2871, 3,
  9385, 2874, 3, 9386, 2877, 3, 9387, 2880, 3, 9388, 2883, 3, 9389, 2886, 3,
  9390, 2889, 3, 9391, 2892, 3, 9392, 2895, 3, 9393, 2898, 3, 9394, 2901, 3,
  9395, 2904, 3, 9396, 2907, 3, 9397, 2910, 3, 9398, 2913, 1, 9399, 2914, 1,
  9400, 2915, 1, 9401, 2916, 1, 9402, 2917, 1, 9403, 2918, 1, 9404, 2919, 1,
  9405, 2920, 1, 9406, 2921, 1, 9407, 2922, 1, 9408, 2923, 1, 9409, 2924, 1,
  9410, 2925, 1, 9411, 2926, 1, 9412, 2927, 1, 9413, 2928, 1, 9414, 2929, 1,
  9415, 2930, 1, 9416, 2931, 1, 9417, 2932, 1, 9418, 2933, 1, 9419, 2934, 1,
  9420, 2935, 1, 9421, 2936, 1, 9422, 2937, 1, 9423, 2938, 1, 9424, 2939, 1,
  9425, 2940, 1, 9426, 2941, 1, 9427, 2942, 1, 9428, 2943, 1, 9429, 2944, 1,
  9430, 2945, 1, 9431, 2946, 1, 9432, 2947, 1, 9433, 2948, 1, 9434, 2949, 1,
  9435, 2950, 1, 9436, 2951, 1, 9437, 2952, 1, 9438, 2953, 1, 9439, 2954, 1,
  9440, 2955, 1, 9441, 2956, 1, 9442, 2957, 1, 9443, 2958, 1, 9444, 2959, 1,
  9445, 2960, 1, 9446, 2961, 1, 9447, 2962, 1, 9448, 2963, 1, 9449, 2964, 1,
  9450, 2965, 1, 10764, 2966, 4, 10868, 2970, 3, 10869, 2973, 2, 10870,
  2975, 3, 10972, 2978, 2, 11388, 2980, 1, 11389, 2981, 1, 11631, 2982, 1,
  11935, 2983, 1, 12019, 2984, 1, 12032, 2985, 1, 12033, 2986, 1, 12034,
  2987, 1, 12035, 2988, 1, 12036, 2989, 1, 12037, 2990, 1, 12038, 2991, 1,
  12039, 2992, 1, 12040, 2993, 1, 12041, 2994, 1, 12042, 2995, 1, 12043,
  2996, 1, 12044, 2997, 1, 12045, 2998, 1, 12046, 2999, 1, 12047, 3000, 1,
  12048, 3001, 1, 12049, 3002, 1, 12050, 3003, 1, 12051, 3004, 1, 12052,
  3005, 1, 12053, 3006, 1, 12054, 3007, 1, 12055, 3008, 1, 12056, 3009, 1,
  12057, 3010, 1, 12058, 3011, 1, 12059, 3012, 1, 12060, 3013, 1, 12061,
  3014, 1, 12062, 3015, 1, 12063, 3016, 1, 12064, 3017, 1, 12065, 3018, 1,
  12066, 3019, 1, 12067, 3020, 1, 12068, 3021, 1, 12069, 3022, 1, 12070,
  3023, 1, 12071, 3024, 1, 12072, 3025, 1, 12073, 3026, 1, 12074, 3027, 1,
  12075, 3028, 1, 12076, 3029, 1, 12077, 3030, 1, 12078, 3031, 1, 12079,
  3032, 1, 12080, 3033, 1, 12081, 3034, 1, 12082, 3035, 1, 12083, 3036, 1,
  12084, 3037, 1, 12085, 3038, 1, 12086, 3039, 1, 12087, 3040, 1, 12088,
  3041, 1, 12089, 3042, 1, 12090, 3043, 1, 12091, 3044, 1, 12092, 3045, 1,
  12093, 3046, 1, 12094, 3047, 1, 12095, 3048, 1, 12096, 3049, 1, 12097,
  3050, 1, 12098, 3051, 1, 12099, 3052, 1, 12100, 3053, 1, 12101, 3054, 1,
  12102, 3055, 1, 12103, 3056, 1, 12104, 3057, 1, 12105, 3058, 1, 12106,
  3059, 1, 12107, 3060, 1, 12108, 3061, 1, 12109, 3062, 1, 12110, 3063, 1,
  12111, 3064, 1, 12112, 3065, 1, 12113, 3066, 1, 12114, 3067, 1, 12115,
  3068, 1, 12116, 3069, 1, 12117, 3070, 1, 12118, 3071, 1, 12119, 3072, 1,
  12120, 3073, 1, 12121, 3074, 1, 12122, 3075, 1, 12123, 3076, 1, 12124,
  3077, 1, 12125, 3078, 1, 12126, 3079, 1, 12127, 3080, 1, 12128, 3081, 1,
  12129, 3082, 1, 12130, 3083, 1, 12131, 3084, 1, 12132, 3085, 1, 12133,
  3086, 1, 12134, 3087, 1, 12135, 3088, 1, 12136, 3089, 1, 12137, 3090, 1,
  12138, 3091, 1, 12139, 3092, 1, 12140, 3093, 1, 12141, 3094, 1, 12142,
  3095, 1, 12143, 3096, 1, 12144, 3097, 1, 12145, 3098, 1, 12146, 3099, 1,
  12147, 3100, 1, 12148, 3101, 1, 12149, 3102, 1, 12150, 3103, 1, 12151,
  3104, 1, 12152, 3105, 1, 12153, 3106, 1, 12154, 3107, 1, 12155, 3108, 1,
  12156, 3109, 1, 12157, 3110, 1, 12158, 3111, 1, 12159, 3112, 1, 12160,
  3113, 1, 12161, 3114, 1, 12162, 3115, 1, 12163, 3116, 1, 12164, 3117, 1,
  12165, 3118, 1, 12166, 3119, 1, 12167, 3120, 1, 12168, 3121, 1, 12169,
  3122, 1, 12170, 3123, 1, 12171, 3124, 1, 12172, 3125, 1, 12173, 3126, 1,
  12174, 3127, 1, 12175, 3128, 1, 12176, 3129, 1, 12177, 3130, 1, 12178,
  3131, 1, 12179, 3132, 1, 12180, 3133, 1, 12181, 3134, 1, 12182, 3135, 1,
  12183, 3136, 1, 12184, 3137, 1, 12185, 3138, 1, 12186, 3139, 1, 12187,
  3140, 1, 12188, 3141, 1, 12189, 3142, 1, 12190, 3143, 1, 12191, 3144, 1,
  12192, 3145, 1, 12193, 3146, 1, 12194, 3147, 1, 12195, 3148, 1, 12196,
  3149, 1, 12197, 3150, 1, 12198, 3151, 1, 12199, 3152, 1, 12200, 3153, 1,
  12201, 3154, 1, 12202, 3155, 1, 12203, 3156, 1, 12204, 3157, 1, 12205,
  3158, 1, 12206, 3159, 1, 12207, 3160, 1, 12208, 3161, 1, 12209, 3162, 1,
  12210, 3163, 1, 12211, 3164, 1, 12212, 3165, 1, 12213, 3166, 1, 12214,
  3167, 1, 12215, 3168, 1, 12216, 3169, 1, 12217, 3170, 1, 12218, 3171, 1,
  12219, 3172, 1, 12220, 3173, 1, 12221, 3174, 1, 12222, 3175, 1, 12223,
  3176, 1, 12224, 3177, 1, 12225, 3178, 1, 12226, 3179, 1, 12227, 3180, 1,
  12228, 3181, 1, 12229, 3182, 1, 12230, 3183, 1, 12231, 3184, 1, 12232,
  3185, 1, 12233, 3186, 1, 12234, 3187, 1, 12235, 3188, 1, 12236, 3189, 1,
  12237, 3190, 1, 12238, 3191, 1, 12239, 3192, 1, 12240, 3193, 1, 12241,
  3194, 1, 12242, 3195, 1, 12243, 3196, 1, 12244, 3197, 1, 12245, 3198, 1,
  12288, 3199, 1, 12342, 3200, 1, 12344, 3201, 1, 12345, 3202, 1, 12346,
  3203, 1, 12364, 3204, 2, 12366, 3206, 2, 12368, 3208, 2, 12370, 3210, 2,
  12372, 3212, 2, 12374, 3214, 2, 12376, 3216, 2, 12378, 3218, 2, 12380,
  3220, 2, 12382, 3222, 2, 12384, 3224, 2, 12386, 3226, 2, 12389, 3228, 2,
  12391, 3230, 2, 12393, 3232, 2, 12400, 3234, 2, 12401, 3236, 2, 12403,
  3238, 2, 12404, 3240, 2, 12406, 3242, 2, 12407, 3244, 2, 12409, 3246, 2,
  12410, 3248, 2, 12412, 3250, 2, 12413, 3252, 2, 12436, 3254, 2, 12443,
  3256, 2, 12444, 3258, 2, 12446, 3260, 2, 12447, 3262, 2, 12460, 3264, 2,
  12462, 3266, 2, 12464, 3268, 2, 12466, 3270, 2, 12468, 3272, 2, 12470,
  3274, 2, 12472, 3276, 2, 12474, 3278, 2, 12476, 3280, 2, 12478, 3282, 2,
  12480, 3284, 2, 12482, 3286, 2, 12485, 3288, 2, 12487, 3290, 2, 12489,
  3292, 2, 12496, 3294, 2, 12497, 3296, 2, 12499, 3298, 2, 12500, 3300, 2,
  12502, 3302, 2, 12503, 3304, 2, 12505, 3306, 2, 12506, 3308, 2, 12508,
  3310, 2, 12509, 3312, 2, 12532, 3314, 2, 12535, 3316, 2, 12536, 3318, 2,
  12537, 3320, 2, 12538, 3322, 2, 12542, 3324, 2, 12543, 3326, 2, 12593,
  3328, 1, 12594, 3329, 1, 12595, 3330, 1, 12596, 3331, 1, 12597, 3332, 1,
  12598, 3333, 1, 12599, 3334, 1, 12600, 3335, 1, 12601, 3336, 1, 12602,
  3337, 1, 12603, 3338, 1, 12604, 3339, 1, 12605, 3340, 1, 12606, 3341, 1,
  12607, 3342, 1, 12608, 3343, 1, 12609, 3344, 1, 12610, 3345, 1, 12611,
  3346, 1, 12612, 3347, 1, 12613, 3348, 1, 12614, 3349, 1, 12615, 3350, 1,
  12616, 3351, 1, 12617, 3352, 1, 12618, 3353, 1, 12619, 3354, 1, 12620,
  3355, 1, 12621, 3356, 1, 12622, 3357, 1, 12623, 3358, 1, 12624, 3359, 1,
  12625, 3360, 1, 12626, 3361, 1, 12627, 3362, 1, 12628, 3363, 1, 12629,
  3364, 1, 12630, 3365, 1, 12631, 3366, 1, 12632, 3367, 1, 12633, 3368, 1,
  12634, 3369, 1, 12635, 3370, 1, 12636, 3371, 1, 12637, 3372, 1, 12638,
  3373, 1, 12639, 3374, 1, 12640, 3375, 1, 12641, 3376, 1, 12642, 3377, 1,
  12643, 3378, 1, 12644, 3379, 1, 12645, 3380, 1, 12646, 3381, 1, 12647,
  3382, 1, 12648, 3383, 1, 12649, 3384, 1, 12650, 3385, 1, 12651, 3386, 1,
  12652, 3387, 1, 12653, 3388, 1, 12654, 3389, 1, 12655, 3390, 1, 12656,
  3391, 1, 12657, 3392, 1, 12658, 3393, 1, 12659, 3394, 1, 12660, 3395, 1,
  12661, 3396, 1, 12662, 3397, 1, 12663, 3398, 1, 12664, 3399, 1, 12665,
  3400, 1, 12666, 3401, 1, 12667, 3402, 1, 12668, 3403, 1, 12669, 3404, 1,
  12670, 3405, 1, 12671, 3406, 1, 12672, 3407, 1, 12673, 3408, 1, 12674,
  3409, 1, 12675, 3410, 1, 12676, 3411, 1, 12677, 3412, 1, 12678, 3413, 1,
  12679, 3414, 1, 12680, 3415, 1, 12681, 3416, 1, 12682, 3417, 1, 12683,
  3418, 1, 12684, 3419, 1, 12685, 3420, 1, 12686, 3421, 1, 12690, 3422, 1,
  12691, 3423, 1, 12692, 3424, 1, 12693, 3425, 1, 12694, 3426, 1, 12695,
  3427, 1, 12696, 3428, 1, 12697, 3429, 1, 12698, 3430, 1, 12699, 3431, 1,
  12700, 3432, 1, 12701, 3433, 1, 12702, 3434, 1, 12703, 3435, 1, 12800,
  3436, 3, 12801, 3439, 3, 12802, 3442, 3, 12803, 3445, 3, 12804, 3448, 3,
  12805, 3451, 3, 12806, 3454, 3, 12807, 3457, 3, 12808, 3460, 3, 12809,
  3463, 3, 12810, 3466, 3, 12811, 3469, 3, 12812, 3472, 3, 12813, 3475, 3,
  12814, 3478, 4, 12815, 3482, 4, 12816, 3486, 4, 12817, 3490, 4, 12818,
  3494, 4, 12819, 3498, 4, 12820, 3502, 4, 12821, 3506, 4, 12822, 3510, 4,
  12823, 3514, 4, 12824, 3518, 4, 12825, 3522, 4, 12826, 3526, 4, 12827,
  3530, 4, 12828, 3534, 4, 12829, 3538, 7, 12830, 3545, 6, 12832, 3551, 3,
  12833, 3554, 3, 12834, 3557, 3, 12835, 3560, 3, 12836, 3563, 3, 12837,
  3566, 3, 12838, 3569, 3, 12839, 3572, 3, 12840, 3575, 3, 12841, 3578, 3,
  12842, 3581, 3, 12843, 3584, 3, 12844, 3587, 3, 12845, 3590, 3, 12846,
  3593, 3, 12847, 3596, 3, 12848, 3599, 3, 12849, 3602, 3, 12850, 3605, 3,
  12851, 3608, 3, 12852, 3611, 3, 12853, 3614, 3, 12854, 3617, 3, 12855,
  3620, 3, 12856, 3623, 3, 12857, 3626, 3, 12858, 3629, 3, 12859, 3632, 3,
  12860, 3635, 3, 12861, 3638, 3, 12862, 3641, 3, 12863, 3644, 3, 12864,
  3647, 3, 12865, 3650, 3, 12866, 3653, 3, 12867, 3656, 3, 12868, 3659, 1,
  12869, 3660, 1, 12870, 3661, 1, 12871, 3662, 1, 12880, 3663, 3, 12881,
  3666, 2, 12882, 3668, 2, 12883, 3670, 2, 12884, 3672, 2, 12885, 3674, 2,
  12886, 3676, 2, 12887, 3678, 2, 12888, 3680, 2, 12889, 3682, 2, 12890,
  3684, 2, 12891, 3686, 2, 12892, 3688, 2, 12893, 3690, 2, 12894, 3692, 2,
  12895, 3694, 2, 12896, 3696, 1, 12897, 3697, 1, 12898, 3698, 1, 12899,
  3699, 1, 12900, 3700, 1, 12901, 3701, 1, 12902, 3702, 1, 12903, 3703, 1,
  12904, 3704, 1, 12905, 3705, 1, 12906, 3706, 1, 12907, 3707, 1, 12908,
  3708, 1, 12909, 3709, 1, 12910, 3710, 2, 12911, 3712, 2, 12912, 3714, 2,
  12913, 3716, 2, 12914, 3718, 2, 12915, 3720, 2, 12916, 3722, 2, 12917,
  3724, 2, 12918, 3726, 2, 12919, 3728, 2, 12920, 3730, 2, 12921, 3732, 2,
  12922, 3734, 2, 12923, 3736, 2, 12924, 3738, 5, 12925, 3743, 4, 12926,
  3747, 2, 12928, 3749, 1, 12929, 3750, 1, 12930, 3751, 1, 12931, 3752, 1,
  12932, 3753, 1, 12933, 3754, 1, 12934, 3755, 1, 12935, 3756, 1, 12936,
  3757, 1, 12937, 3758, 1, 12938, 3759, 1, 12939, 3760, 1, 12940, 3761, 1,
  12941, 3762, 1, 12942, 3763, 1, 12943, 3764, 1, 12944, 3765, 1, 12945,
  3766, 1, 12946, 3767, 1, 12947, 3768, 1, 12948, 3769, 1, 12949, 3770, 1,
  12950, 3771, 1, 12951, 3772, 1, 12952, 3773, 1, 12953, 3774, 1, 12954,
  3775, 1, 12955, 3776, 1, 12956, 3777, 1, 12957, 3778, 1, 12958, 3779, 1,
  12959, 3780, 1, 12960, 3781, 1, 12961, 3782, 1, 12962, 3783, 1, 12963,
  3784, 1, 12964, 3785, 1, 12965, 3786, 1, 12966, 3787, 1, 12967, 3788, 1,
  12968, 3789, 1, 12969, 3790, 1, 12970, 3791, 1, 12971, 3792, 1, 12972,
  3793, 1, 12973, 3794, 1, 12974, 3795, 1, 12975, 3796, 1, 12976, 3797, 1,
  12977, 3798, 2, 12978, 3800, 2, 12979, 3802, 2, 12980, 3804, 2, 12981,
  3806, 2, 12982, 3808, 2, 12983, 3810, 2, 12984, 3812, 2, 12985, 3814, 2,
  12986, 3816, 2, 12987, 3818, 2, 12988, 3820, 2, 12989, 3822, 2, 12990,
  3824, 2, 12991, 3826, 2, 12992, 3828, 2, 12993, 3830, 2, 12994, 3832, 2,
  12995, 3834, 2, 12996, 3836, 2, 12997, 3838, 2, 12998, 3840, 2, 12999,
  3842, 2, 13000, 3844, 2, 13001, 3846, 3, 13002, 3849, 3, 13003, 3852, 3,
  13004, 3855, 2, 13005, 3857, 3, 13006, 3860, 2, 13007, 3862, 3, 13008,
  3865, 1, 13009, 3866, 1, 13010, 3867, 1, 13011, 3868, 1, 13012, 3869, 1,
  13013, 3870, 1, 13014, 3871, 1, 13015, 3872, 1, 13016, 3873, 1, 13017,
  3874, 1, 13018, 3875, 1, 13019, 3876, 1, 13020, 3877, 1, 13021, 3878, 1,
  13022, 3879, 1, 13023, 3880, 1, 13024, 3881, 1, 13025, 3882, 1, 13026,
  3883, 1, 13027, 3884, 1, 13028, 3885, 1, 13029, 3886, 1, 13030, 3887, 1,
  13031, 3888, 1, 13032, 3889, 1, 13033, 3890, 1, 13034, 3891, 1, 13035,
  3892, 1, 13036, 3893, 1, 13037, 3894, 1, 13038, 3895, 1, 13039, 3896, 1,
  13040, 3897, 1, 13041, 3898, 1, 13042, 3899, 1, 13043, 3900, 1, 13044,
  3901, 1, 13045, 3902, 1, 13046, 3903, 1, 13047, 3904, 1, 13048, 3905, 1,
  13049, 3906, 1, 13050, 3907, 1, 13051, 3908, 1, 13052, 3909, 1, 13053,
  3910, 1, 13054, 3911, 1, 13055, 3912, 2, 13056, 3914, 5, 13057, 3919, 4,
  13058, 3923, 5, 13059, 3928, 3, 13060, 3931, 5, 13061, 3936, 3, 13062,
  3939, 3, 13063, 3942, 6, 13064, 3948, 4, 13065, 3952, 3, 13066, 3955, 3,
  13067, 3958, 3, 13068, 3961, 4, 13069, 3965, 4, 13070, 3969, 4, 13071,
  3973, 4, 13072, 3977, 4, 13073, 3981, 4, 13074, 3985, 4, 13075, 3989, 6,
  13076, 3995, 2, 13077, 3997, 6, 13078, 4003, 6, 13079, 4009, 5, 13080,
  4014, 4, 13081, 4018, 6, 13082, 4024, 6, 13083, 4030, 4, 13084, 4034, 3,
  13085, 4037, 3, 13086, 4040, 4, 13087, 4044, 4, 13088, 4048, 5, 13089,
  4053, 5, 13090, 4058, 3, 13091, 4061, 3, 13092, 4064, 4, 13093, 4068, 3,
  13094, 4071, 3, 13095, 4074, 2, 13096, 4076, 2, 13097, 4078, 3, 13098,
  4081, 3, 13099, 4084, 6, 13100, 4090, 4, 13101, 4094, 5, 13102, 4099, 6,
  13103, 4105, 4, 13104, 4109, 3, 13105, 4112, 3, 13106, 4115, 6, 13107,
  4121, 4, 13108, 4125, 6, 13109, 4131, 3, 13110, 4134, 5, 13111, 4139, 3,
  13112, 4142, 4, 13113, 4146, 3, 13114, 4149, 4, 13115, 4153, 5, 13116,
  4158, 4, 13117, 4162, 5, 13118, 4167, 4, 13119, 4171, 2, 13120, 4173, 5,
  13121, 4178, 3, 13122, 4181, 3, 13123, 4184, 4, 13124, 4188, 3, 13125,
  4191, 3, 13126, 4194, 3, 13127, 4197, 5, 13128, 4202, 4, 13129, 4206, 2,
  13130, 4208, 6, 13131, 4214, 3, 13132, 4217, 5, 13133, 4222, 4, 13134,
  4226, 4, 13135, 4230, 3, 13136, 4233, 3, 13137, 4236, 4, 13138, 4240, 2,
  13139, 4242, 4, 13140, 4246, 5, 13141, 4251, 2, 13142, 4253, 6, 13143,
  4259, 3, 13144, 4262, 2, 13145, 4264, 2, 13146, 4266, 2, 13147, 4268, 2,
  13148, 4270, 2, 13149, 4272, 2, 13150, 4274, 2, 13151, 4276, 2, 13152,
  4278, 2, 13153, 4280, 2, 13154, 4282, 3, 13155, 4285, 3, 13156, 4288, 3,
  13157, 4291, 3, 13158, 4294, 3, 13159, 4297, 3, 13160, 4300, 3, 13161,
  4303, 3, 13162, 4306, 3, 13163, 4309, 3, 13164, 4312, 3, 13165, 4315, 3,
  13166, 4318, 3, 13167, 4321, 3, 13168, 4324, 3, 13169, 4327, 3, 13170,
  4330, 2, 13171, 4332, 2, 13172, 4334, 3, 13173, 4337, 2, 13174, 4339, 2,
  13175, 4341, 2, 13176, 4343, 3, 13177, 4346, 3, 13178, 4349, 2, 13179,
  4351, 2, 13180, 4353, 2, 13181, 4355, 2, 13182, 4357, 2, 13183, 4359, 4,
  13184, 4363, 2, 13185, 4365, 2, 13186, 4367, 2, 13187, 4369, 2, 13188,
  4371, 2, 13189, 4373, 2, 13190, 4375, 2, 13191, 4377, 2, 13192, 4379, 3,
  13193, 4382, 4, 13194, 4386, 2, 13195, 4388, 2, 13196, 4390, 2, 13197,
  4392, 2, 13198, 4394, 2, 13199, 4396, 2, 13200, 4398, 2, 13201, 4400, 3,
  13202, 4403, 3, 13203, 4406, 3, 13204, 4409, 3, 13205, 4412, 2, 13206,
  4414, 2, 13207, 4416, 2, 13208, 4418, 2, 13209, 4420, 2, 13210, 4422, 2,
  13211, 4424, 2, 13212, 4426, 2, 13213, 4428, 2, 13214, 4430, 2, 13215,
  4432, 3, 13216, 4435, 3, 13217, 4438, 2, 13218, 4440, 3, 13219, 4443, 3,
  13220, 4446, 3, 13221, 4449, 2, 13222, 4451, 3, 13223, 4454, 3, 13224,
  4457, 4, 13225, 4461, 2, 13226, 4463, 3, 13227, 4466, 3, 13228, 4469, 3,
  13229, 4472, 3, 13230, 4475, 5, 13231, 4480, 6, 13232, 4486, 2, 13233,
  4488, 2, 13234, 4490, 2, 13235, 4492, 2, 13236, 4494, 2, 13237, 4496, 2,
  13238, 4498, 2, 13239, 4500, 2, 13240, 4502, 2, 13241, 4504, 2, 13242,
  4506, 2, 13243, 4508, 2, 13244, 4510, 2, 13245, 4512, 2, 13246, 4514, 2,
  13247, 4516, 2, 13248, 4518, 2, 13249, 4520, 2, 13250, 4522, 4, 13251,
  4526, 2, 13252, 4528, 2, 13253, 4530, 2, 13254, 4532, 4, 13255, 4536, 3,
  13256, 4539, 2, 13257, 4541, 2, 13258, 4543, 2, 13259, 4545, 2, 13260,
  4547, 2, 13261, 4549, 2, 13262, 4551, 2, 13263, 4553, 2, 13264, 4555, 2,
  13265, 4557, 2, 13266, 4559, 3, 13267, 4562, 2, 13268, 4564, 2, 13269,
  4566, 3, 13270, 4569, 3, 13271, 4572, 2, 13272, 4574, 4, 13273, 4578, 3,
  13274, 4581, 2, 13275, 4583, 2, 13276, 4585, 2, 13277, 4587, 2, 13278,
  4589, 3, 13279, 4592, 3, 13280, 4595, 2, 13281, 4597, 2, 13282, 4599, 2,
  13283, 4601, 2, 13284, 4603, 2, 13285, 4605, 2, 13286, 4607, 2, 13287,
  4609, 2, 13288, 4611, 2, 13289, 4613, 3, 13290, 4616, 3, 13291, 4619, 3,
  13292, 4622, 3, 13293, 4625, 3, 13294, 4628, 3, 13295, 4631, 3, 13296,
  4634, 3, 13297, 4637, 3, 13298, 4640, 3, 13299, 4643, 3, 13300, 4646, 3,
  13301, 4649, 3, 13302, 4652, 3, 13303, 4655, 3, 13304, 4658, 3, 13305,
  4661, 3, 13306, 4664, 3, 13307, 4667, 3, 13308, 4670, 3, 13309, 4673, 3,
  13310, 4676, 3, 13311, 4679, 3, 42652, 4682, 1, 42653, 4683, 1, 42864,
  4684, 1, 42994, 4685, 1, 42995, 4686, 1, 42996, 4687, 1, 43000, 4688, 1,
  43001, 4689, 1, 43868, 4690, 1, 43869, 4691, 1, 43870, 4692, 1, 43871,
  4693, 1, 43881, 4694, 1, 63744, 4695, 1, 63745, 4696, 1, 63746, 4697, 1,
  63747, 4698, 1, 63748, 4699, 1, 63749, 4700, 1, 63750, 4701, 1, 63751,
  4702, 1, 63752, 4703, 1, 63753, 4704, 1, 63754, 4705, 1, 63755, 4706, 1,
  63756, 4707, 1, 63757, 4708, 1, 63758, 4709, 1, 63759, 4710, 1, 63760,
  4711, 1, 63761, 4712, 1, 63762, 4713, 1, 63763, 4714, 1, 63764, 4715, 1,
  63765, 4716, 1, 63766, 4717, 1, 63767, 4718, 1, 63768, 4719, 1, 63769,
  4720, 1, 63770, 4721, 1, 63771, 4722, 1, 63772, 4723, 1, 63773, 4724, 1,
  63774, 4725, 1, 63775, 4726, 1, 63776, 4727, 1, 63777, 4728, 1, 63778,
  4729, 1, 63779, 4730, 1, 63780, 4731, 1, 63781, 4732, 1, 63782, 4733, 1,
  63783, 4734, 1, 63784, 4735, 1, 63785, 4736, 1, 63786, 4737, 1, 63787,
  4738, 1, 63788, 4739, 1, 63789, 4740, 1, 63790, 4741, 1, 63791, 4742, 1,
  63792, 4743, 1, 63793, 4744, 1, 63794, 4745, 1, 63795, 4746, 1, 63796,
  4747, 1, 63797, 4748, 1, 63798, 4749, 1, 63799, 4750, 1, 63800, 4751, 1,
  63801, 4752, 1, 63802, 4753, 1, 63803, 4754, 1, 63804, 4755, 1, 63805,
  4756, 1, 63806, 4757, 1, 63807, 4758, 1, 63808, 4759, 1, 63809, 4760, 1,
  63810, 4761, 1, 63811, 4762, 1, 63812, 4763, 1, 63813, 4764, 1, 63814,
  4765, 1, 63815, 4766, 1, 63816, 4767, 1, 63817, 4768, 1, 63818, 4769, 1,
  63819, 4770, 1, 63820, 4771, 1, 63821, 4772, 1, 63822, 4773, 1, 63823,
  4774, 1, 63824, 4775, 1, 63825, 4776, 1, 63826, 4777, 1, 63827, 4778, 1,
  63828, 4779, 1, 63829, 4780, 1, 63830, 4781, 1, 63831, 4782, 1, 63832,
  4783, 1, 63833, 4784, 1, 63834, 4785, 1, 63835, 4786, 1, 63836, 4787, 1,
  63837, 4788, 1, 63838, 4789, 1, 63839, 4790, 1, 63840, 4791, 1, 63841,
  4792, 1, 63842, 4793, 1, 63843, 4794, 1, 63844, 4795, 1, 63845, 4796, 1,
  63846, 4797, 1, 63847, 4798, 1, 63848, 4799, 1, 63849, 4800, 1, 63850,
  4801, 1, 63851, 4802, 1, 63852, 4803, 1, 63853, 4804, 1, 63854, 4805, 1,
  63855, 4806, 1, 63856, 4807, 1, 63857, 4808, 1, 63858, 4809, 1, 63859,
  4810, 1, 63860, 4811, 1, 63861, 4812, 1, 63862, 4813, 1, 63863, 4814, 1,
  63864, 4815, 1, 63865, 4816, 1, 63866, 4817, 1, 63867, 4818, 1, 63868,
  4819, 1, 63869, 4820, 1, 63870, 4821, 1, 63871, 4822, 1, 63872, 4823, 1,
  63873, 4824, 1, 63874, 4825, 1, 63875, 4826, 1, 63876, 4827, 1, 63877,
  4828, 1, 63878, 4829, 1, 63879, 4830, 1, 63880, 4831, 1, 63881, 4832, 1,
  63882, 4833, 1, 63883, 4834, 1, 63884, 4835, 1, 63885, 4836, 1, 63886,
  4837, 1, 63887, 4838, 1, 63888, 4839, 1, 63889, 4840, 1, 63890, 4841, 1,
  63891, 4842, 1, 63892, 4843, 1, 63893, 4844, 1, 63894, 4845, 1, 63895,
  4846, 1, 63896, 4847, 1, 63897, 4848, 1, 63898, 4849, 1, 63899, 4850, 1,
  63900, 4851, 1, 63901, 4852, 1, 63902, 4853, 1, 63903, 4854, 1, 63904,
  4855, 1, 63905, 4856, 1, 63906, 4857, 1, 63907, 4858, 1, 63908, 4859, 1,
  63909, 4860, 1, 63910, 4861, 1, 63911, 4862, 1, 63912, 4863, 1, 63913,
  4864, 1, 63914, 4865, 1, 63915, 4866, 1, 63916, 4867, 1, 63917, 4868, 1,
  63918, 4869, 1, 63919, 4870, 1, 63920, 4871, 1, 63921, 4872, 1, 63922,
  4873, 1, 63923, 4874, 1, 63924, 4875, 1, 63925, 4876, 1, 63926, 4877, 1,
  63927, 4878, 1, 63928, 4879, 1, 63929, 4880, 1, 63930, 4881, 1, 63931,
  4882, 1, 63932, 4883, 1, 63933, 4884, 1, 63934, 4885, 1, 63935, 4886, 1,
  63936, 4887, 1, 63937, 4888, 1, 63938, 4889, 1, 63939, 4890, 1, 63940,
  4891, 1, 63941, 4892, 1, 63942, 4893, 1, 63943, 4894, 1, 63944, 4895, 1,
  63945, 4896, 1, 63946, 4897, 1, 63947, 4898, 1, 63948, 4899, 1, 63949,
  4900, 1, 63950, 4901, 1, 63951, 4902, 1, 63952, 4903, 1, 63953, 4904, 1,
  63954, 4905, 1, 63955, 4906, 1, 63956, 4907, 1, 63957, 4908, 1, 63958,
  4909, 1, 63959, 4910, 1, 63960, 4911, 1, 63961, 4912, 1, 63962, 4913, 1,
  63963, 4914, 1, 63964, 4915, 1, 63965, 4916, 1, 63966, 4917, 1, 63967,
  4918, 1, 63968, 4919, 1, 63969, 4920, 1, 63970, 4921, 1, 63971, 4922, 1,
  63972, 4923, 1, 63973, 4924, 1, 63974, 4925, 1, 63975, 4926, 1, 63976,
  4927, 1, 63977, 4928, 1, 63978, 4929, 1, 63979, 4930, 1, 63980, 4931, 1,
  63981, 4932, 1, 63982, 4933, 1, 63983, 4934, 1, 63984, 4935, 1, 63985,
  4936, 1, 63986, 4937, 1, 63987, 4938, 1, 63988, 4939, 1, 63989, 4940, 1,
  63990, 4941, 1, 63991, 4942, 1, 63992, 4943, 1, 63993, 4944, 1, 63994,
  4945, 1, 63995, 4946, 1, 63996, 4947, 1, 63997, 4948, 1, 63998, 4949, 1,
  63999, 4950, 1, 64000, 4951, 1, 64001, 4952, 1, 64002, 4953, 1, 64003,
  4954, 1, 64004, 4955, 1, 64005, 4956, 1, 64006, 4957, 1, 64007, 4958, 1,
  64008, 4959, 1, 64009, 4960, 1, 64010, 4961, 1, 64011, 4962, 1, 64012,
  4963, 1, 64013, 4964, 1, 64016, 4965, 1, 64018, 4966, 1, 64021, 4967, 1,
  64022, 4968, 1, 64023, 4969, 1, 64024, 4970, 1, 64025, 4971, 1, 64026,
  4972, 1, 64027, 4973, 1, 64028, 4974, 1, 64029, 4975, 1, 64030, 4976, 1,
  64032, 4977, 1, 64034, 4978, 1, 64037, 4979, 1, 64038, 4980, 1, 64042,
  4981, 1, 64043, 4982, 1, 64044, 4983, 1, 64045, 4984, 1, 64046, 4985, 1,
  64047, 4986, 1, 64048, 4987, 1, 64049, 4988, 1, 64050, 4989, 1, 64051,
  4990, 1, 64052, 4991, 1, 64053, 4992, 1, 64054, 4993, 1, 64055, 4994, 1,
  64056, 4995, 1, 64057, 4996, 1, 64058, 4997, 1, 64059, 4998, 1, 64060,
  4999, 1, 64061, 5000, 1, 64062, 5001, 1, 64063, 5002, 1, 64064, 5003, 1,
  64065, 5004, 1, 64066, 5005, 1, 64067, 5006, 1, 64068, 5007, 1, 64069,
  5008, 1, 64070, 5009, 1, 64071, 5010, 1, 64072, 5011, 1, 64073, 5012, 1,
  64074, 5013, 1, 64075, 5014, 1, 64076, 5015, 1, 64077, 5016, 1, 64078,
  5017, 1, 64079, 5018, 1, 64080, 5019, 1, 64081, 5020, 1, 64082, 5021, 1,
  64083, 5022, 1, 64084, 5023, 1, 64085, 5024, 1, 64086, 5025, 1, 64087,
  5026, 1, 64088, 5027, 1, 64089, 5028, 1, 64090, 5029, 1, 64091, 5030, 1,
  64092, 5031, 1, 64093, 5032, 1, 64094, 5033, 1, 64095, 5034, 1, 64096,
  5035, 1, 64097, 5036, 1, 64098, 5037, 1, 64099, 5038, 1, 64100, 5039, 1,
  64101, 5040, 1, 64102, 5041, 1, 64103, 5042, 1, 64104, 5043, 1, 64105,
  5044, 1, 64106, 5045, 1, 64107, 5046, 1, 64108, 5047, 1, 64109, 5048, 1,
  64112, 5049, 1, 64113, 5050, 1, 64114, 5051, 1, 64115, 5052, 1, 64116,
  5053, 1, 64117, 5054, 1, 64118, 5055, 1, 64119, 5056, 1, 64120, 5057, 1,
  64121, 5058, 1, 64122, 5059, 1, 64123, 5060, 1, 64124, 5061, 1, 64125,
  5062, 1, 64126, 5063, 1, 64127, 5064, 1, 64128, 5065, 1, 64129, 5066, 1,
  64130, 5067, 1, 64131, 5068, 1, 64132, 5069, 1, 64133, 5070, 1, 64134,
  5071, 1, 64135, 5072, 1, 64136, 5073, 1, 64137, 5074, 1, 64138, 5075, 1,
  64139, 5076, 1, 64140, 5077, 1, 64141, 5078, 1, 64142, 5079, 1, 64143,
  5080, 1, 64144, 5081, 1, 64145, 5082, 1, 64146, 5083, 1, 64147, 5084, 1,
  64148, 5085, 1, 64149, 5086, 1, 64150, 5087, 1, 64151, 5088, 1, 64152,
  5089, 1, 64153, 5090, 1, 64154, 5091, 1, 64155, 5092, 1, 64156, 5093, 1,
  64157, 5094, 1, 64158, 5095, 1, 64159, 5096, 1, 64160, 5097, 1, 64161,
  5098, 1, 64162, 5099, 1, 64163, 5100, 1, 64164, 5101, 1, 64165, 5102, 1,
  64166, 5103, 1, 64167, 5104, 1, 64168, 5105, 1, 64169, 5106, 1, 64170,
  5107, 1, 64171, 5108, 1, 64172, 5109, 1, 64173, 5110, 1, 64174, 5111, 1,
  64175, 5112, 1, 64176, 5113, 1, 64177, 5114, 1, 64178, 5115, 1, 64179,
  5116, 1, 64180, 5117, 1, 64181, 5118, 1, 64182, 5119, 1, 64183, 5120, 1,
  64184, 5121, 1, 64185, 5122, 1, 64186, 5123, 1, 64187, 5124, 1, 64188,
  5125, 1, 64189, 5126, 1, 64190, 5127, 1, 64191, 5128, 1, 64192, 5129, 1,
  64193, 5130, 1, 64194, 5131, 1, 64195, 5132, 1, 64196, 5133, 1, 64197,
  5134, 1, 64198, 5135, 1, 64199, 5136, 1, 64200, 5137, 1, 64201, 5138, 1,
  64202, 5139, 1, 64203, 5140, 1, 64204, 5141, 1, 64205, 5142, 1, 64206,
  5143, 1, 64207, 5144, 1, 64208, 5145, 1, 64209, 5146, 1, 64210, 5147, 1,
  64211, 5148, 1, 64212, 5149, 1, 64213, 5150, 1, 64214, 5151, 1, 64215,
  5152, 1, 64216, 5153, 1, 64217, 5154, 1, 64256, 5155, 2, 64257, 5157, 2,
  64258, 5159, 2, 64259, 5161, 3, 64260, 5164, 3, 64261, 5167, 2, 64262,
  5169, 2, 64275, 5171, 2, 64276, 5173, 2, 64277, 5175, 2, 64278, 5177, 2,
  64279, 5179, 2, 64285, 5181, 2, 64287, 5183, 2, 64288, 5185, 1, 64289,
  5186, 1, 64290, 5187, 1, 64291, 5188, 1, 64292, 5189, 1, 64293, 5190, 1,
  64294, 5191, 1, 64295, 5192, 1, 64296, 5193, 1, 64297, 5194, 1, 64298,
  5195, 2, 64299, 5197, 2, 64300, 5199, 3, 64301, 5202, 3, 64302, 5205, 2,
  64303, 5207, 2, 64304, 5209, 2, 64305, 5211, 2, 64306, 5213, 2, 64307,
  5215, 2, 64308, 5217, 2, 64309, 5219, 2, 64310, 5221, 2, 64312, 5223, 2,
  64313, 5225, 2, 64314, 5227, 2, 64315, 5229, 2, 64316, 5231, 2, 64318,
  5233, 2, 64320, 5235, 2, 64321, 5237, 2, 64323, 5239, 2, 64324, 5241, 2,
  64326, 5243, 2, 64327, 5245, 2, 64328, 5247, 2, 64329, 5249, 2, 64330,
  5251, 2, 64331, 5253, 2, 64332, 5255, 2, 64333, 5257, 2, 64334, 5259, 2,
  64335, 5261, 2, 64336, 5263, 1, 64337, 5264, 1, 64338, 5265, 1, 64339,
  5266, 1, 64340, 5267, 1, 64341, 5268, 1, 64342, 5269, 1, 64343, 5270, 1,
  64344, 5271, 1, 64345, 5272, 1, 64346, 5273, 1, 64347, 5274, 1, 64348,
  5275, 1, 64349, 5276, 1, 64350, 5277, 1, 64351, 5278, 1, 64352, 5279, 1,
  64353, 5280, 1, 64354, 5281, 1, 64355, 5282, 1, 64356, 5283, 1, 64357,
  5284, 1, 64358, 5285, 1, 64359, 5286, 1, 64360, 5287, 1, 64361, 5288, 1,
  64362, 5289, 1, 64363, 5290, 1, 64364, 5291, 1, 64365, 5292, 1, 64366,
  5293, 1, 64367, 5294, 1, 64368, 5295, 1, 64369, 5296, 1, 64370, 5297, 1,
  64371, 5298, 1, 64372, 5299, 1, 64373, 5300, 1, 64374, 5301, 1, 64375,
  5302, 1, 64376, 5303, 1, 64377, 5304, 1, 64378, 5305, 1, 64379, 5306, 1,
  64380, 5307, 1, 64381, 5308, 1, 64382, 5309, 1, 64383, 5310, 1, 64384,
  5311, 1, 64385, 5312, 1, 64386, 5313, 1, 64387, 5314, 1, 64388, 5315, 1,
  64389, 5316, 1, 64390, 5317, 1, 64391, 5318, 1, 64392, 5319, 1, 64393,
  5320, 1, 64394, 5321, 1, 64395, 5322, 1, 64396, 5323, 1, 64397, 5324, 1,
  64398, 5325, 1, 64399, 5326, 1, 64400, 5327, 1, 64401, 5328, 1, 64402,
  5329, 1, 64403, 5330, 1, 64404, 5331, 1, 64405, 5332, 1, 64406, 5333, 1,
  64407, 5334, 1, 64408, 5335, 1, 64409, 5336, 1, 64410, 5337, 1, 64411,
  5338, 1, 64412, 5339, 1, 64413, 5340, 1, 64414, 5341, 1, 64415, 5342, 1,
  64416, 5343, 1, 64417, 5344, 1, 64418, 5345, 1, 64419, 5346, 1, 64420,
  5347, 2, 64421, 5349, 2, 64422, 5351, 1, 64423, 5352, 1, 64424, 5353, 1,
  64425, 5354, 1, 64426, 5355, 1, 64427, 5356, 1, 64428, 5357, 1, 64429,
  5358, 1, 64430, 5359, 1, 64431, 5360, 1, 64432, 5361, 2, 64433, 5363, 2,
  64467, 5365, 1, 64468, 5366, 1, 64469, 5367, 1, 64470, 5368, 1, 64471,
  5369, 1, 64472, 5370, 1, 64473, 5371, 1, 64474, 5372, 1, 64475, 5373, 1,
  64476, 5374, 1, 64477, 5375, 2, 64478, 5377, 1, 64479, 5378, 1, 64480,
  5379, 1, 64481, 5380, 1, 64482, 5381, 1, 64483, 5382, 1, 64484, 5383, 1,
  64485, 5384, 1, 64486, 5385, 1, 64487, 5386, 1, 64488, 5387, 1, 64489,
  5388, 1, 64490, 5389, 3, 64491, 5392, 3, 64492, 5395, 3, 64493, 5398, 3,
  64494, 5401, 3, 64495, 5404, 3, 64496, 5407, 3, 64497, 5410, 3, 64498,
  5413, 3, 64499, 5416, 3, 64500, 5419, 3, 64501, 5422, 3, 64502, 5425, 3,
  64503, 5428, 3, 64504, 5431, 3, 64505, 5434, 3, 64506, 5437, 3, 64507,
  5440, 3, 64508, 5443, 1, 64509, 5444, 1, 64510, 5445, 1, 64511, 5446, 1,
  64512, 5447, 3, 64513, 5450, 3, 64514, 5453, 3, 64515, 5456, 3, 64516,
  5459, 3, 64517, 5462, 2, 64518, 5464, 2, 64519, 5466, 2, 64520, 5468, 2,
  64521, 5470, 2, 64522, 5472, 2, 64523, 5474, 2, 64524, 5476, 2, 64525,
  5478, 2, 64526, 5480, 2, 64527, 5482, 2, 64528, 5484, 2, 64529, 5486, 2,
  64530, 5488, 2, 64531, 5490, 2, 64532, 5492, 2, 64533, 5494, 2, 64534,
  5496, 2, 64535, 5498, 2, 64536, 5500, 2, 64537, 5502, 2, 64538, 5504, 2,
  64539, 5506, 2, 64540, 5508, 2, 64541, 5510, 2, 64542, 5512, 2, 64543,
  5514, 2, 64544, 5516, 2, 64545, 5518, 2, 64546, 5520, 2, 64547, 5522, 2,
  64548, 5524, 2, 64549, 5526, 2, 64550, 5528, 2, 64551, 5530, 2, 64552,
  5532, 2, 64553, 5534, 2, 64554, 5536, 2, 64555, 5538, 2, 64556, 5540, 2,
  64557, 5542, 2, 64558, 5544, 2, 64559, 5546, 2, 64560, 5548, 2, 64561,
  5550, 2, 64562, 5552, 2, 64563, 5554, 2, 64564, 5556, 2, 64565, 5558, 2,
  64566, 5560, 2, 64567, 5562, 2, 64568, 5564, 2, 64569, 5566, 2, 64570,
  5568, 2, 64571, 5570, 2, 64572, 5572, 2, 64573, 5574, 2, 64574, 5576, 2,
  64575, 5578, 2, 64576, 5580, 2, 64577, 5582, 2, 64578, 5584, 2, 64579,
  5586, 2, 64580, 5588, 2, 64581, 5590, 2, 64582, 5592, 2, 64583, 5594, 2,
  64584, 5596, 2, 64585, 5598, 2, 64586, 5600, 2, 64587, 5602, 2, 64588,
  5604, 2, 64589, 5606, 2, 64590, 5608, 2, 64591, 5610, 2, 64592, 5612, 2,
  64593, 5614, 2, 64594, 5616, 2, 64595, 5618, 2, 64596, 5620, 2, 64597,
  5622, 2, 64598, 5624, 2, 64599, 5626, 2, 64600, 5628, 2, 64601, 5630, 2,
  64602, 5632, 2, 64603, 5634, 2, 64604, 5636, 2, 64605, 5638, 2, 64606,
  5640, 3, 64607, 5643, 3, 64608, 5646, 3, 64609, 5649, 3, 64610, 5652, 3,
  64611, 5655, 3, 64612, 5658, 3, 64613, 5661, 3, 64614, 5664, 3, 64615,
  5667, 3, 64616, 5670, 3, 64617, 5673, 3, 64618, 5676, 2, 64619, 5678, 2,
  64620, 5680, 2, 64621, 5682, 2, 64622, 5684, 2, 64623, 5686, 2, 64624,
  5688, 2, 64625, 5690, 2, 64626, 5692, 2, 64627, 5694, 2, 64628, 5696, 2,
  64629, 5698, 2, 64630, 5700, 2, 64631, 5702, 2, 64632, 5704, 2, 64633,
  5706, 2, 64634, 5708, 2, 64635, 5710, 2, 64636, 5712, 2, 64637, 5714, 2,
  64638, 5716, 2, 64639, 5718, 2, 64640, 5720, 2, 64641, 5722, 2, 64642,
  5724, 2, 64643, 5726, 2, 64644, 5728, 2, 64645, 5730, 2, 64646, 5732, 2,
  64647, 5734, 2, 64648, 5736, 2, 64649, 5738, 2, 64650, 5740, 2, 64651,
  5742, 2, 64652, 5744, 2, 64653, 5746, 2, 64654, 5748, 2, 64655, 5750, 2,
  64656, 5752, 2, 64657, 5754, 2, 64658, 5756, 2, 64659, 5758, 2, 64660,
  5760, 2, 64661, 5762, 2, 64662, 5764, 2, 64663, 5766, 3, 64664, 5769, 3,
  64665, 5772, 3, 64666, 5775, 3, 64667, 5778, 3, 64668, 5781, 2, 64669,
  5783, 2, 64670, 5785, 2, 64671, 5787, 2, 64672, 5789, 2, 64673, 5791, 2,
  64674, 5793, 2, 64675, 5795, 2, 64676, 5797, 2, 64677, 5799, 2, 64678,
  5801, 2, 64679, 5803, 2, 64680, 5805, 2, 64681, 5807, 2, 64682, 5809, 2,
  64683, 5811, 2, 64684, 5813, 2, 64685, 5815, 2, 64686, 5817, 2, 64687,
  5819, 2, 64688, 5821, 2, 64689, 5823, 2, 64690, 5825, 2, 64691, 5827, 2,
  64692, 5829, 2, 64693, 5831, 2, 64694, 5833, 2, 64695, 5835, 2, 64696,
  5837, 2, 64697, 5839, 2, 64698, 5841, 2, 64699, 5843, 2, 64700, 5845, 2,
  64701, 5847, 2, 64702, 5849, 2, 64703, 5851, 2, 64704, 5853, 2, 64705,
  5855, 2, 64706, 5857, 2, 64707, 5859, 2, 64708, 5861, 2, 64709, 5863, 2,
  64710, 5865, 2, 64711, 5867, 2, 64712, 5869, 2, 64713, 5871, 2, 64714,
  5873, 2, 64715, 5875, 2, 64716, 5877, 2, 64717, 5879, 2, 64718, 5881, 2,
  64719, 5883, 2, 64720, 5885, 2, 64721, 5887, 2, 64722, 5889, 2, 64723,
  5891, 2, 64724, 5893, 2, 64725, 5895, 2, 64726, 5897, 2, 64727, 5899, 2,
  64728, 5901, 2, 64729, 5903, 2, 64730, 5905, 2, 64731, 5907, 2, 64732,
  5909, 2, 64733, 5911, 2, 64734, 5913, 2, 64735, 5915, 3, 64736, 5918, 3,
  64737, 5921, 2, 64738, 5923, 2, 64739, 5925, 2, 64740, 5927, 2, 64741,
  5929, 2, 64742, 5931, 2, 64743, 5933, 2, 64744, 5935, 2, 64745, 5937, 2,
  64746, 5939, 2, 64747, 5941, 2, 64748, 5943, 2, 64749, 5945, 2, 64750,
  5947, 2, 64751, 5949, 2, 64752, 5951, 2, 64753, 5953, 2, 64754, 5955, 3,
  64755, 5958, 3, 64756, 5961, 3, 64757, 5964, 2, 64758, 5966, 2, 64759,
  5968, 2, 64760, 5970, 2, 64761, 5972, 2, 64762, 5974, 2, 64763, 5976, 2,
  64764, 5978, 2, 64765, 5980, 2, 64766, 5982, 2, 64767, 5984, 2, 64768,
  5986, 2, 64769, 5988, 2, 64770, 5990, 2, 64771, 5992, 2, 64772, 5994, 2,
  64773, 5996, 2, 64774, 5998, 2, 64775, 6000, 2, 64776, 6002, 2, 64777,
  6004, 2, 64778, 6006, 2, 64779, 6008, 2, 64780, 6010, 2, 64781, 6012, 2,
  64782, 6014, 2, 64783, 6016, 2, 64784, 6018, 2, 64785, 6020, 2, 64786,
  6022, 2, 64787, 6024, 2, 64788, 6026, 2, 64789, 6028, 2, 64790, 6030, 2,
  64791, 6032, 2, 64792, 6034, 2, 64793, 6036, 2, 64794, 6038, 2, 64795,
  6040, 2, 64796, 6042, 2, 64797, 6044, 2, 64798, 6046, 2, 64799, 6048, 2,
  64800, 6050, 2, 64801, 6052, 2, 64802, 6054, 2, 64803, 6056, 2, 64804,
  6058, 2, 64805, 6060, 2, 64806, 6062, 2, 64807, 6064, 2, 64808, 6066, 2,
  64809, 6068, 2, 64810, 6070, 2, 64811, 6072, 2, 64812, 6074, 2, 64813,
  6076, 2, 64814, 6078, 2, 64815, 6080, 2, 64816, 6082, 2, 64817, 6084, 2,
  64818, 6086, 2, 64819, 6088, 2, 64820, 6090, 2, 64821, 6092, 2, 64822,
  6094, 2, 64823, 6096, 2, 64824, 6098, 2, 64825, 6100, 2, 64826, 6102, 2,
  64827, 6104, 2, 64828, 6106, 2, 64829, 6108, 2, 64848, 6110, 3, 64849,
  6113, 3, 64850, 6116, 3, 64851, 6119, 3, 64852, 6122, 3, 64853, 6125, 3,
  64854, 6128, 3, 64855, 6131, 3, 64856, 6134, 3, 64857, 6137, 3, 64858,
  6140, 3, 64859, 6143, 3, 64860, 6146, 3, 64861, 6149, 3, 64862, 6152, 3,
  64863, 6155, 3, 64864, 6158, 3, 64865, 6161, 3, 64866, 6164, 3, 64867,
  6167, 3, 64868, 6170, 3, 64869, 6173, 3, 64870, 6176, 3, 64871, 6179, 3,
  64872, 6182, 3, 64873, 6185, 3, 64874, 6188, 3, 64875, 6191, 3, 64876,
  6194, 3, 64877, 6197, 3, 64878, 6200, 3, 64879, 6203, 3, 64880, 6206, 3,
  64881, 6209, 3, 64882, 6212, 3, 64883, 6215, 3, 64884, 6218, 3, 64885,
  6221, 3, 64886, 6224, 3, 64887, 6227, 3, 64888, 6230, 3, 64889, 6233, 3,
  64890, 6236, 3, 64891, 6239, 3, 64892, 6242, 3, 64893, 6245, 3, 64894,
  6248, 3, 64895, 6251, 3, 64896, 6254, 3, 64897, 6257, 3, 64898, 6260, 3,
  64899, 6263, 3, 64900, 6266, 3, 64901, 6269, 3, 64902, 6272, 3, 64903,
  6275, 3, 64904, 6278, 3, 64905, 6281, 3, 64906, 6284, 3, 64907, 6287, 3,
  64908, 6290, 3, 64909, 6293, 3, 64910, 6296, 3, 64911, 6299, 3, 64914,
  6302, 3, 64915, 6305, 3, 64916, 6308, 3, 64917, 6311, 3, 64918, 6314, 3,
  64919, 6317, 3, 64920, 6320, 3, 64921, 6323, 3, 64922, 6326, 3, 64923,
  6329, 3, 64924, 6332, 3, 64925, 6335, 3, 64926, 6338, 3, 64927, 6341, 3,
  64928, 6344, 3, 64929, 6347, 3, 64930, 6350, 3, 64931, 6353, 3, 64932,
  6356, 3, 64933, 6359, 3, 64934, 6362, 3, 64935, 6365, 3, 64936, 6368, 3,
  64937, 6371, 3, 64938, 6374, 3, 64939, 6377, 3, 64940, 6380, 3, 64941,
  6383, 3, 64942, 6386, 3, 64943, 6389, 3, 64944, 6392, 3, 64945, 6395, 3,
  64946, 6398, 3, 64947, 6401, 3, 64948, 6404, 3, 64949, 6407, 3, 64950,
  6410, 3, 64951, 6413, 3, 64952, 6416, 3, 64953, 6419, 3, 64954, 6422, 3,
  64955, 6425, 3, 64956, 6428, 3, 64957, 6431, 3, 64958, 6434, 3, 64959,
  6437, 3, 64960, 6440, 3, 64961, 6443, 3, 64962, 6446, 3, 64963, 6449, 3,
  64964, 6452, 3, 64965, 6455, 3, 64966, 6458, 3, 64967, 6461, 3, 65008,
  6464, 3, 65009, 6467, 3, 65010, 6470, 4, 65011, 6474, 4, 65012, 6478, 4,
  65013, 6482, 4, 65014, 6486, 4, 65015, 6490, 4, 65016, 6494, 4, 65017,
  6498, 3, 65018, 6501, 18, 65019, 6519, 8, 65020, 6527, 4, 65040, 6531, 1,
  65041, 6532, 1, 65042, 6533, 1, 65043, 6534, 1, 65044, 6535, 1, 65045,
  6536, 1, 65046, 6537, 1, 65047, 6538, 1, 65048, 6539, 1, 65049, 6540, 3,
  65072, 6543, 2, 65073, 6545, 1, 65074, 6546, 1, 65075, 6547, 1, 65076,
  6548, 1, 65077, 6549, 1, 65078, 6550, 1, 65079, 6551, 1, 65080, 6552, 1,
  65081, 6553, 1, 65082, 6554, 1, 65083, 6555, 1, 65084, 6556, 1, 65085,
  6557, 1, 65086, 6558, 1, 65087, 6559, 1, 65088, 6560, 1, 65089, 6561, 1,
  65090, 6562, 1, 65091, 6563, 1, 65092, 6564, 1, 65095, 6565, 1, 65096,
  6566, 1, 65097, 6567, 2, 65098, 6569, 2, 65099, 6571, 2, 65100, 6573, 2,
  65101, 6575, 1, 65102, 6576, 1, 65103, 6577, 1, 65104, 6578, 1, 65105,
  6579, 1, 65106, 6580, 1, 65108, 6581, 1, 65109, 6582, 1, 65110, 6583, 1,
  65111, 6584, 1, 65112, 6585, 1, 65113, 6586, 1, 65114, 6587, 1, 65115,
  6588, 1, 65116, 6589, 1, 65117, 6590, 1, 65118, 6591, 1, 65119, 6592, 1,
  65120, 6593, 1, 65121, 6594, 1, 65122, 6595, 1, 65123, 6596, 1, 65124,
  6597, 1, 65125, 6598, 1, 65126, 6599, 1, 65128, 6600, 1, 65129, 6601, 1,
  65130, 6602, 1, 65131, 6603, 1, 65136, 6604, 2, 65137, 6606, 2, 65138,
  6608, 2, 65140, 6610, 2, 65142, 6612, 2, 65143, 6614, 2, 65144, 6616, 2,
  65145, 6618, 2, 65146, 6620, 2, 65147, 6622, 2, 65148, 6624, 2, 65149,
  6626, 2, 65150, 6628, 2, 65151, 6630, 2, 65152, 6632, 1, 65153, 6633, 2,
  65154, 6635, 2, 65155, 6637, 2, 65156, 6639, 2, 65157, 6641, 2, 65158,
  6643, 2, 65159, 6645, 2, 65160, 6647, 2, 65161, 6649, 2, 65162, 6651, 2,
  65163, 6653, 2, 65164, 6655, 2, 65165, 6657, 1, 65166, 6658, 1, 65167,
  6659, 1, 65168, 6660, 1, 65169, 6661, 1, 65170, 6662, 1, 65171, 6663, 1,
  65172, 6664, 1, 65173, 6665, 1, 65174, 6666, 1, 65175, 6667, 1, 65176,
  6668, 1, 65177, 6669, 1, 65178, 6670, 1, 65179, 6671, 1, 65180, 6672, 1,
  65181, 6673, 1, 65182, 6674, 1, 65183, 6675, 1, 65184, 6676, 1, 65185,
  6677, 1, 65186, 6678, 1, 65187, 6679, 1, 65188, 6680, 1, 65189, 6681, 1,
  65190, 6682, 1, 65191, 6683, 1, 65192, 6684, 1, 65193, 6685, 1, 65194,
  6686, 1, 65195, 6687, 1, 65196, 6688, 1, 65197, 6689, 1, 65198, 6690, 1,
  65199, 6691, 1, 65200, 6692, 1, 65201, 6693, 1, 65202, 6694, 1, 65203,
  6695, 1, 65204, 6696, 1, 65205, 6697, 1, 65206, 6698, 1, 65207, 6699, 1,
  65208, 6700, 1, 65209, 6701, 1, 65210, 6702, 1, 65211, 6703, 1, 65212,
  6704, 1, 65213, 6705, 1, 65214, 6706, 1, 65215, 6707, 1, 65216, 6708, 1,
  65217, 6709, 1, 65218, 6710, 1, 65219, 6711, 1, 65220, 6712, 1, 65221,
  6713, 1, 65222, 6714, 1, 65223, 6715, 1, 65224, 6716, 1, 65225, 6717, 1,
  65226, 6718, 1, 65227, 6719, 1, 65228, 6720, 1, 65229, 6721, 1, 65230,
  6722, 1, 65231, 6723, 1, 65232, 6724, 1, 65233, 6725, 1, 65234, 6726, 1,
  65235, 6727, 1, 65236, 6728, 1, 65237, 6729, 1, 65238, 6730, 1, 65239,
  6731, 1, 65240, 6732, 1, 65241, 6733, 1, 65242, 6734, 1, 65243, 6735, 1,
  65244, 6736, 1, 65245, 6737, 1, 65246, 6738, 1, 65247, 6739, 1, 65248,
  6740, 1, 65249, 6741, 1, 65250, 6742, 1, 65251, 6743, 1, 65252, 6744, 1,
  65253, 6745, 1, 65254, 6746, 1, 65255, 6747, 1, 65256, 6748, 1, 65257,
  6749, 1, 65258, 6750, 1, 65259, 6751, 1, 65260, 6752, 1, 65261, 6753, 1,
  65262, 6754, 1, 65263, 6755, 1, 65264, 6756, 1, 65265, 6757, 1, 65266,
  6758, 1, 65267, 6759, 1, 65268, 6760, 1, 65269, 6761, 3, 65270, 6764, 3,
  65271, 6767, 3, 65272, 6770, 3, 65273, 6773, 3, 65274, 6776, 3, 65275,
  6779, 2, 65276, 6781, 2, 65281, 6783, 1, 65282, 6784, 1, 65283, 6785, 1,
  65284, 6786, 1, 65285, 6787, 1, 65286, 6788, 1, 65287, 6789, 1, 65288,
  6790, 1, 65289, 6791, 1, 65290, 6792, 1, 65291, 6793, 1, 65292, 6794, 1,
  65293, 6795, 1, 65294, 6796, 1, 65295, 6797, 1, 65296, 6798, 1, 65297,
  6799, 1, 65298, 6800, 1, 65299, 6801, 1, 65300, 6802, 1, 65301, 6803, 1,
  65302, 6804, 1, 65303, 6805, 1, 65304, 6806, 1, 65305, 6807, 1, 65306,
  6808, 1, 65307, 6809, 1, 65308, 6810, 1, 65309, 6811, 1, 65310, 6812, 1,
  65311, 6813, 1, 65312, 6814, 1, 65313, 6815, 1, 65314, 6816, 1, 65315,
  6817, 1, 65316, 6818, 1, 65317, 6819, 1, 65318, 6820, 1, 65319, 6821, 1,
  65320, 6822, 1, 65321, 6823, 1, 65322, 6824, 1, 65323, 6825, 1, 65324,
  6826, 1, 65325, 6827, 1, 65326, 6828, 1, 65327, 6829, 1, 65328, 6830, 1,
  65329, 6831, 1, 65330, 6832, 1, 65331, 6833, 1, 65332, 6834, 1, 65333,
  6835, 1, 65334, 6836, 1, 65335, 6837, 1, 65336, 6838, 1, 65337, 6839, 1,
  65338, 6840, 1, 65339, 6841, 1, 65340, 6842, 1, 65341, 6843, 1, 65342,
  6844, 1, 65343, 6845, 1, 65344, 6846, 1, 65345, 6847, 1, 65346, 6848, 1,
  65347, 6849, 1, 65348, 6850, 1, 65349, 6851, 1, 65350, 6852, 1, 65351,
  6853, 1, 65352, 6854, 1, 65353, 6855, 1, 65354, 6856, 1, 65355, 6857, 1,
  65356, 6858, 1, 65357, 6859, 1, 65358, 6860, 1, 65359, 6861, 1, 65360,
  6862, 1, 65361, 6863, 1, 65362, 6864, 1, 65363, 6865, 1, 65364, 6866, 1,
  65365, 6867, 1, 65366, 6868, 1, 65367, 6869, 1, 65368, 6870, 1, 65369,
  6871, 1, 65370, 6872, 1, 65371, 6873, 1, 65372, 6874, 1, 65373, 6875, 1,
  65374, 6876, 1, 65375, 6877, 1, 65376, 6878, 1, 65377, 6879, 1, 65378,
  6880, 1, 65379, 6881, 1, 65380, 6882, 1, 65381, 6883, 1, 65382, 6884, 1,
  65383, 6885, 1, 65384, 6886, 1, 65385, 6887, 1, 65386, 6888, 1, 65387,
  6889, 1, 65388, 6890, 1, 65389, 6891, 1, 65390, 6892, 1, 65391, 6893, 1,
  65392, 6894, 1, 65393, 6895, 1, 65394, 6896, 1, 65395, 6897, 1, 65396,
  6898, 1, 65397, 6899, 1, 65398, 6900, 1, 65399, 6901, 1, 65400, 6902, 1,
  65401, 6903, 1, 65402, 6904, 1, 65403, 6905, 1, 65404, 6906, 1, 65405,
  6907, 1, 65406, 6908, 1, 65407, 6909, 1, 65408, 6910, 1, 65409, 6911, 1,
  65410, 6912, 1, 65411, 6913, 1, 65412, 6914, 1, 65413, 6915, 1, 65414,
  6916, 1, 65415, 6917, 1, 65416, 6918, 1, 65417, 6919, 1, 65418, 6920, 1,
  65419, 6921, 1, 65420, 6922, 1, 65421, 6923, 1, 65422, 6924, 1, 65423,
  6925, 1, 65424, 6926, 1, 65425, 6927, 1, 65426, 6928, 1, 65427, 6929, 1,
  65428, 6930, 1, 65429, 6931, 1, 65430, 6932, 1, 65431, 6933, 1, 65432,
  6934, 1, 65433, 6935, 1, 65434, 6936, 1, 65435, 6937, 1, 65436, 6938, 1,
  65437, 6939, 1, 65438, 6940, 1, 65439, 6941, 1, 65440, 6942, 1, 65441,
  6943, 1, 65442, 6944, 1, 65443, 6945, 1, 65444, 6946, 1, 65445, 6947, 1,
  65446, 6948, 1, 65447, 6949, 1, 65448, 6950, 1, 65449, 6951, 1, 65450,
  6952, 1, 65451, 6953, 1, 65452, 6954, 1, 65453, 6955, 1, 65454, 6956, 1,
  65455, 6957, 1, 65456, 6958, 1, 65457, 6959, 1, 65458, 6960, 1, 65459,
  6961, 1, 65460, 6962, 1, 65461, 6963, 1, 65462, 6964, 1, 65463, 6965, 1,
  65464, 6966, 1, 65465, 6967, 1, 65466, 6968, 1, 65467, 6969, 1, 65468,
  6970, 1, 65469, 6971, 1, 65470, 6972, 1, 65474, 6973, 1, 65475, 6974, 1,
  65476, 6975, 1, 65477, 6976, 1, 65478, 6977, 1, 65479, 6978, 1, 65482,
  6979, 1, 65483, 6980, 1, 65484, 6981, 1, 65485, 6982, 1, 65486, 6983, 1,
  65487, 6984, 1, 65490, 6985, 1, 65491, 6986, 1, 65492, 6987, 1, 65493,
  6988, 1, 65494, 6989, 1, 65495, 6990, 1, 65498, 6991, 1, 65499, 6992, 1,
  65500, 6993, 1, 65504, 6994, 1, 65505, 6995, 1, 65506, 6996, 1, 65507,
  6997, 2, 65508, 6999, 1, 65509, 7000, 1, 65510, 7001, 1, 65512, 7002, 1,
  65513, 7003, 1, 65514, 7004, 1, 65515, 7005, 1, 65516, 7006, 1, 65517,
  7007, 1, 65518, 7008, 1, 67457, 7009, 1, 67458, 7010, 1, 67459, 7011, 1,
  67460, 7012, 1, 67461, 7013, 1, 67463, 7014, 1, 67464, 7015, 1, 67465,
  7016, 1, 67466, 7017, 1, 67467, 7018, 1, 67468, 7019, 1, 67469, 7020, 1,
  67470, 7021, 1, 67471, 7022, 1, 67472, 7023, 1, 67473, 7024, 1, 67474,
  7025, 1, 67475, 7026, 1, 67476, 7027, 1, 67477, 7028, 1, 67478, 7029, 1,
  67479, 7030, 1, 67480, 7031, 1, 67481, 7032, 1, 67482, 7033, 1, 67483,
  7034, 1, 67484, 7035, 1, 67485, 7036, 1, 67486, 7037, 1, 67487, 7038, 1,
  67488, 7039, 1, 67489, 7040, 1, 67490, 7041, 1, 67491, 7042, 1, 67492,
  7043, 1, 67493, 7044, 1, 67494, 7045, 1, 67495, 7046, 1, 67496, 7047, 1,
  67497, 7048, 1, 67498, 7049, 1, 67499, 7050, 1, 67500, 7051, 1, 67501,
  7052, 1, 67502, 7053, 1, 67503, 7054, 1, 67504, 7055, 1, 67506, 7056, 1,
  67507, 7057, 1, 67508, 7058, 1, 67509, 7059, 1, 67510, 7060, 1, 67511,
  7061, 1, 67512, 7062, 1, 67513, 7063, 1, 67514, 7064, 1, 69786, 7065, 2,
  69788, 7067, 2, 69803, 7069, 2, 69934, 7071, 2, 69935, 7073, 2, 70475,
  7075, 2, 70476, 7077, 2, 70843, 7079, 2, 70844, 7081, 2, 70846, 7083, 2,
  71098, 7085, 2, 71099, 7087, 2, 71992, 7089, 2, 119134, 7091, 2, 119135,
  7093, 2, 119136, 7095, 3, 119137, 7098, 3, 119138, 7101, 3, 119139, 7104,
  3, 119140, 7107, 3, 119227, 7110, 2, 119228, 7112, 2, 119229, 7114, 3,
  119230, 7117, 3, 119231, 7120, 3, 119232, 7123, 3, 119808, 7126, 1,
  119809, 7127, 1, 119810, 7128, 1, 119811, 7129, 1, 119812, 7130, 1,
  119813, 7131, 1, 119814, 7132, 1, 119815, 7133, 1, 119816, 7134, 1,
  119817, 7135, 1, 119818, 7136, 1, 119819, 7137, 1, 119820, 7138, 1,
  119821, 7139, 1, 119822, 7140, 1, 119823, 7141, 1, 119824, 7142, 1,
  119825, 7143, 1, 119826, 7144, 1, 119827, 7145, 1, 119828, 7146, 1,
  119829, 7147, 1, 119830, 7148, 1, 119831, 7149, 1, 119832, 7150, 1,
  119833, 7151, 1, 119834, 7152, 1, 119835, 7153, 1, 119836, 7154, 1,
  119837, 7155, 1, 119838, 7156, 1, 119839, 7157, 1, 119840, 7158, 1,
  119841, 7159, 1, 119842, 7160, 1, 119843, 7161, 1, 119844, 7162, 1,
  119845, 7163, 1, 119846, 7164, 1, 119847, 7165, 1, 119848, 7166, 1,
  119849, 7167, 1, 119850, 7168, 1, 119851, 7169, 1, 119852, 7170, 1,
  119853, 7171, 1, 119854, 7172, 1, 119855, 7173, 1, 119856, 7174, 1,
  119857, 7175, 1, 119858, 7176, 1, 119859, 7177, 1, 119860, 7178, 1,
  119861, 7179, 1, 119862, 7180, 1, 119863, 7181, 1, 119864, 7182, 1,
  119865, 7183, 1, 119866, 7184, 1, 119867, 7185, 1, 119868, 7186, 1,
  119869, 7187, 1, 119870, 7188, 1, 119871, 7189, 1, 119872, 7190, 1,
  119873, 7191, 1, 119874, 7192, 1, 119875, 7193, 1, 119876, 7194, 1,
  119877, 7195, 1, 119878, 7196, 1, 119879, 7197, 1, 119880, 7198, 1,
  119881, 7199, 1, 119882, 7200, 1, 119883, 7201, 1, 119884, 7202, 1,
  119885, 7203, 1, 119886, 7204, 1, 119887, 7205, 1, 119888, 7206, 1,
  119889, 7207, 1, 119890, 7208, 1, 119891, 7209, 1, 119892, 7210, 1,
  119894, 7211, 1, 119895, 7212, 1, 119896, 7213, 1, 119897, 7214, 1,
  119898, 7215, 1, 119899, 7216, 1, 119900, 7217, 1, 119901, 7218, 1,
  119902, 7219, 1, 119903, 7220, 1, 119904, 7221, 1, 119905, 7222, 1,
  119906, 7223, 1, 119907, 7224, 1, 119908, 7225, 1, 119909, 7226, 1,
  119910, 7227, 1, 119911, 7228, 1, 119912, 7229, 1, 119913, 7230, 1,
  119914, 7231, 1, 119915, 7232, 1, 119916, 7233, 1, 119917, 7234, 1,
  119918, 7235, 1, 119919, 7236, 1, 119920, 7237, 1, 119921, 7238, 1,
  119922, 7239, 1, 119923, 7240, 1, 119924, 7241, 1, 119925, 7242, 1,
  119926, 7243, 1, 119927, 7244, 1, 119928, 7245, 1, 119929, 7246, 1,
  119930, 7247, 1, 119931, 7248, 1, 119932, 7249, 1, 119933, 7250, 1,
  119934, 7251, 1, 119935, 7252, 1, 119936, 7253, 1, 119937, 7254, 1,
  119938, 7255, 1, 119939, 7256, 1, 119940, 7257, 1, 119941, 7258, 1,
  119942, 7259, 1, 119943, 7260, 1, 119944, 7261, 1, 119945, 7262, 1,
  119946, 7263, 1, 119947, 7264, 1, 119948, 7265, 1, 119949, 7266, 1,
  119950, 7267, 1, 119951, 7268, 1, 119952, 7269, 1, 119953, 7270, 1,
  119954, 7271, 1, 119955, 7272, 1, 119956, 7273, 1, 119957, 7274, 1,
  119958, 7275, 1, 119959, 7276, 1, 119960, 7277, 1, 119961, 7278, 1,
  119962, 7279, 1, 119963, 7280, 1, 119964, 7281, 1, 119966, 7282, 1,
  119967, 7283, 1, 119970, 7284, 1, 119973, 7285, 1, 119974, 7286, 1,
  119977, 7287, 1, 119978, 7288, 1, 119979, 7289, 1, 119980, 7290, 1,
  119982, 7291, 1, 119983, 7292, 1, 119984, 7293, 1, 119985, 7294, 1,
  119986, 7295, 1, 119987, 7296, 1, 119988, 7297, 1, 119989, 7298, 1,
  119990, 7299, 1, 119991, 7300, 1, 119992, 7301, 1, 119993, 7302, 1,
  119995, 7303, 1, 119997, 7304, 1, 119998, 7305, 1, 119999, 7306, 1,
  120000, 7307, 1, 120001, 7308, 1, 120002, 7309, 1, 120003, 7310, 1,
  120005, 7311, 1, 120006, 7312, 1, 120007, 7313, 1, 120008, 7314, 1,
  120009, 7315, 1, 120010, 7316, 1, 120011, 7317, 1, 120012, 7318, 1,
  120013, 7319, 1, 120014, 7320, 1, 120015, 7321, 1, 120016, 7322, 1,
  120017, 7323, 1, 120018, 7324, 1, 120019, 7325, 1, 120020, 7326, 1,
  120021, 7327, 1, 120022, 7328, 1, 120023, 7329, 1, 120024, 7330, 1,
  120025, 7331, 1, 120026, 7332, 1, 120027, 7333, 1, 120028, 7334, 1,
  120029, 7335, 1, 120030, 7336, 1, 120031, 7337, 1, 120032, 7338, 1,
  120033, 7339, 1, 120034, 7340, 1, 120035, 7341, 1, 120036, 7342, 1,
  120037, 7343, 1, 120038, 7344, 1, 120039, 7345, 1, 120040, 7346, 1,
  120041, 7347, 1, 120042, 7348, 1, 120043, 7349, 1, 120044, 7350, 1,
  120045, 7351, 1, 120046, 7352, 1, 120047, 7353, 1, 120048, 7354, 1,
  120049, 7355, 1, 120050, 7356, 1, 120051, 7357, 1, 120052, 7358, 1,
  120053, 7359, 1, 120054, 7360, 1, 120055, 7361, 1, 120056, 7362, 1,
  120057, 7363, 1, 120058, 7364, 1, 120059, 7365, 1, 120060, 7366, 1,
  120061, 7367, 1, 120062, 7368, 1, 120063, 7369, 1, 120064, 7370, 1,
  120065, 7371, 1, 120066, 7372, 1, 120067, 7373, 1, 120068, 7374, 1,
  120069, 7375, 1, 120071, 7376, 1, 120072, 7377, 1, 120073, 7378, 1,
  120074, 7379, 1, 120077, 7380, 1, 120078, 7381, 1, 120079, 7382, 1,
  120080, 7383, 1, 120081, 7384, 1, 120082, 7385, 1, 120083, 7386, 1,
  120084, 7387, 1, 120086, 7388, 1, 120087, 7389, 1, 120088, 7390, 1,
  120089, 7391, 1, 120090, 7392, 1, 120091, 7393, 1, 120092, 7394, 1,
  120094, 7395, 1, 120095, 7396, 1, 120096, 7397, 1, 120097, 7398, 1,
  120098, 7399, 1, 120099, 7400, 1, 120100, 7401, 1, 120101, 7402, 1,
  120102, 7403, 1, 120103, 7404, 1, 120104, 7405, 1, 120105, 7406, 1,
  120106, 7407, 1, 120107, 7408, 1, 120108, 7409, 1, 120109, 7410, 1,
  120110, 7411, 1, 120111, 7412, 1, 120112, 7413, 1, 120113, 7414, 1,
  120114, 7415, 1, 120115, 7416, 1, 120116, 7417, 1, 120117, 7418, 1,
  120118, 7419, 1, 120119, 7420, 1, 120120, 7421, 1, 120121, 7422, 1,
  120123, 7423, 1, 120124, 7424, 1, 120125, 7425, 1, 120126, 7426, 1,
  120128, 7427, 1, 120129, 7428, 1, 120130, 7429, 1, 120131, 7430, 1,
  120132, 7431, 1, 120134, 7432, 1, 120138, 7433, 1, 120139, 7434, 1,
  120140, 7435, 1, 120141, 7436, 1, 120142, 7437, 1, 120143, 7438, 1,
  120144, 7439, 1, 120146, 7440, 1, 120147, 7441, 1, 120148, 7442, 1,
  120149, 7443, 1, 120150, 7444, 1, 120151, 7445, 1, 120152, 7446, 1,
  120153, 7447, 1, 120154, 7448, 1, 120155, 7449, 1, 120156, 7450, 1,
  120157, 7451, 1, 120158, 7452, 1, 120159, 7453, 1, 120160, 7454, 1,
  120161, 7455, 1, 120162, 7456, 1, 120163, 7457, 1, 120164, 7458, 1,
  120165, 7459, 1, 120166, 7460, 1, 120167, 7461, 1, 120168, 7462, 1,
  120169, 7463, 1, 120170, 7464, 1, 120171, 7465, 1, 120172, 7466, 1,
  120173, 7467, 1, 120174, 7468, 1, 120175, 7469, 1, 120176, 7470, 1,
  120177, 7471, 1, 120178, 7472, 1, 120179, 7473, 1, 120180, 7474, 1,
  120181, 7475, 1, 120182, 7476, 1, 120183, 7477, 1, 120184, 7478, 1,
  120185, 7479, 1, 120186, 7480, 1, 120187, 7481, 1, 120188, 7482, 1,
  120189, 7483, 1, 120190, 7484, 1, 120191, 7485, 1, 120192, 7486, 1,
  120193, 7487, 1, 120194, 7488, 1, 120195, 7489, 1, 120196, 7490, 1,
  120197, 7491, 1, 120198, 7492, 1, 120199, 7493, 1, 120200, 7494, 1,
  120201, 7495, 1, 120202, 7496, 1, 120203, 7497, 1, 120204, 7498, 1,
  120205, 7499, 1, 120206, 7500, 1, 120207, 7501, 1, 120208, 7502, 1,
  120209, 7503, 1, 120210, 7504, 1, 120211, 7505, 1, 120212, 7506, 1,
  120213, 7507, 1, 120214, 7508, 1, 120215, 7509, 1, 120216, 7510, 1,
  120217, 7511, 1, 120218, 7512, 1, 120219, 7513, 1, 120220, 7514, 1,
  120221, 7515, 1, 120222, 7516, 1, 120223, 7517, 1, 120224, 7518, 1,
  120225, 7519, 1, 120226, 7520, 1, 120227, 7521, 1, 120228, 7522, 1,
  120229, 7523, 1, 120230, 7524, 1, 120231, 7525, 1, 120232, 7526, 1,
  120233, 7527, 1, 120234, 7528, 1, 120235, 7529, 1, 120236, 7530, 1,
  120237, 7531, 1, 120238, 7532, 1, 120239, 7533, 1, 120240, 7534, 1,
  120241, 7535, 1, 120242, 7536, 1, 120243, 7537, 1, 120244, 7538, 1,
  120245, 7539, 1, 120246, 7540, 1, 120247, 7541, 1, 120248, 7542, 1,
  120249, 7543, 1, 120250, 7544, 1, 120251, 7545, 1, 120252, 7546, 1,
  120253, 7547, 1, 120254, 7548, 1, 120255, 7549, 1, 120256, 7550, 1,
  120257, 7551, 1, 120258, 7552, 1, 120259, 7553, 1, 120260, 7554, 1,
  120261, 7555, 1, 120262, 7556, 1, 120263, 7557, 1, 120264, 7558, 1,
  120265, 7559, 1, 120266, 7560, 1, 120267, 7561, 1, 120268, 7562, 1,
  120269, 7563, 1, 120270, 7564, 1, 120271, 7565, 1, 120272, 7566, 1,
  120273, 7567, 1, 120274, 7568, 1, 120275, 7569, 1, 120276, 7570, 1,
  120277, 7571, 1, 120278, 7572, 1, 120279, 7573, 1, 120280, 7574, 1,
  120281, 7575, 1, 120282, 7576, 1, 120283, 7577, 1, 120284, 7578, 1,
  120285, 7579, 1, 120286, 7580, 1, 120287, 7581, 1, 120288, 7582, 1,
  120289, 7583, 1, 120290, 7584, 1, 120291, 7585, 1, 120292, 7586, 1,
  120293, 7587, 1, 120294, 7588, 1, 120295, 7589, 1, 120296, 7590, 1,
  120297, 7591, 1, 120298, 7592, 1, 120299, 7593, 1, 120300, 7594, 1,
  120301, 7595, 1, 120302, 7596, 1, 120303, 7597, 1, 120304, 7598, 1,
  120305, 7599, 1, 120306, 7600, 1, 120307, 7601, 1, 120308, 7602, 1,
  120309, 7603, 1, 120310, 7604, 1, 120311, 7605, 1, 120312, 7606, 1,
  120313, 7607, 1, 120314, 7608, 1, 120315, 7609, 1, 120316, 7610, 1,
  120317, 7611, 1, 120318, 7612, 1, 120319, 7613, 1, 120320, 7614, 1,
  120321, 7615, 1, 120322, 7616, 1, 120323, 7617, 1, 120324, 7618, 1,
  120325, 7619, 1, 120326, 7620, 1, 120327, 7621, 1, 120328, 7622, 1,
  120329, 7623, 1, 120330, 7624, 1, 120331, 7625, 1, 120332, 7626, 1,
  120333, 7627, 1, 120334, 7628, 1, 120335, 7629, 1, 120336, 7630, 1,
  120337, 7631, 1, 120338, 7632, 1, 120339, 7633, 1, 120340, 7634, 1,
  120341, 7635, 1, 120342, 7636, 1, 120343, 7637, 1, 120344, 7638, 1,
  120345, 7639, 1, 120346, 7640, 1, 120347, 7641, 1, 120348, 7642, 1,
  120349, 7643, 1, 120350, 7644, 1, 120351, 7645, 1, 120352, 7646, 1,
  120353, 7647, 1, 120354, 7648, 1, 120355, 7649, 1, 120356, 7650, 1,
  120357, 7651, 1, 120358, 7652, 1, 120359, 7653, 1, 120360, 7654, 1,
  120361, 7655, 1, 120362, 7656, 1, 120363, 7657, 1, 120364, 7658, 1,
  120365, 7659, 1, 120366, 7660, 1, 120367, 7661, 1, 120368, 7662, 1,
  120369, 7663, 1, 120370, 7664, 1, 120371, 7665, 1, 120372, 7666, 1,
  120373, 7667, 1, 120374, 7668, 1, 120375, 7669, 1, 120376, 7670, 1,
  120377, 7671, 1, 120378, 7672, 1, 120379, 7673, 1, 120380, 7674, 1,
  120381, 7675, 1, 120382, 7676, 1, 120383, 7677, 1, 120384, 7678, 1,
  120385, 7679, 1, 120386, 7680, 1, 120387, 7681, 1, 120388, 7682, 1,
  120389, 7683, 1, 120390, 7684, 1, 120391, 7685, 1, 120392, 7686, 1,
  120393, 7687, 1, 120394, 7688, 1, 120395, 7689, 1, 120396, 7690, 1,
  120397, 7691, 1, 120398, 7692, 1, 120399, 7693, 1, 120400, 7694, 1,
  120401, 7695, 1, 120402, 7696, 1, 120403, 7697, 1, 120404, 7698, 1,
  120405, 7699, 1, 120406, 7700, 1, 120407, 7701, 1, 120408, 7702, 1,
  120409, 7703, 1, 120410, 7704, 1, 120411, 7705, 1, 120412, 7706, 1,
  120413, 7707, 1, 120414, 7708, 1, 120415, 7709, 1, 120416, 7710, 1,
  120417, 7711, 1, 120418, 7712, 1, 120419, 7713, 1, 120420, 7714, 1,
  120421, 7715, 1, 120422, 7716, 1, 120423, 7717, 1, 120424, 7718, 1,
  120425, 7719, 1, 120426, 7720, 1, 120427, 7721, 1, 120428, 7722, 1,
  120429, 7723, 1, 120430, 7724, 1, 120431, 7725, 1, 120432, 7726, 1,
  120433, 7727, 1, 120434, 7728, 1, 120435, 7729, 1, 120436, 7730, 1,
  120437, 7731, 1, 120438, 7732, 1, 120439, 7733, 1, 120440, 7734, 1,
  120441, 7735, 1, 120442, 7736, 1, 120443, 7737, 1, 120444, 7738, 1,
  120445, 7739, 1, 120446, 7740, 1, 120447, 7741, 1, 120448, 7742, 1,
  120449, 7743, 1, 120450, 7744, 1, 120451, 7745, 1, 120452, 7746, 1,
  120453, 7747, 1, 120454, 7748, 1, 120455, 7749, 1, 120456, 7750, 1,
  120457, 7751, 1, 120458, 7752, 1, 120459, 7753, 1, 120460, 7754, 1,
  120461, 7755, 1, 120462, 7756, 1, 120463, 7757, 1, 120464, 7758, 1,
  120465, 7759, 1, 120466, 7760, 1, 120467, 7761, 1, 120468, 7762, 1,
  120469, 7763, 1, 120470, 7764, 1, 120471, 7765, 1, 120472, 7766, 1,
  120473, 7767, 1, 120474, 7768, 1, 120475, 7769, 1, 120476, 7770, 1,
  120477, 7771, 1, 120478, 7772, 1, 120479, 7773, 1, 120480, 7774, 1,
  120481, 7775, 1, 120482, 7776, 1, 120483, 7777, 1, 120484, 7778, 1,
  120485, 7779, 1, 120488, 7780, 1, 120489, 7781, 1, 120490, 7782, 1,
  120491, 7783, 1, 120492, 7784, 1, 120493, 7785, 1, 120494, 7786, 1,
  120495, 7787, 1, 120496, 7788, 1, 120497, 7789, 1, 120498, 7790, 1,
  120499, 7791, 1, 120500, 7792, 1, 120501, 7793, 1, 120502, 7794, 1,
  120503, 7795, 1, 120504, 7796, 1, 120505, 7797, 1, 120506, 7798, 1,
  120507, 7799, 1, 120508, 7800, 1, 120509, 7801, 1, 120510, 7802, 1,
  120511, 7803, 1, 120512, 7804, 1, 120513, 7805, 1, 120514, 7806, 1,
  120515, 7807, 1, 120516, 7808, 1, 120517, 7809, 1, 120518, 7810, 1,
  120519, 7811, 1, 120520, 7812, 1, 120521, 7813, 1, 120522, 7814, 1,
  120523, 7815, 1, 120524, 7816, 1, 120525, 7817, 1, 120526, 7818, 1,
  120527, 7819, 1, 120528, 7820, 1, 120529, 7821, 1, 120530, 7822, 1,
  120531, 7823, 1, 120532, 7824, 1, 120533, 7825, 1, 120534, 7826, 1,
  120535, 7827, 1, 120536, 7828, 1, 120537, 7829, 1, 120538, 7830, 1,
  120539, 7831, 1, 120540, 7832, 1, 120541, 7833, 1, 120542, 7834, 1,
  120543, 7835, 1, 120544, 7836, 1, 120545, 7837, 1, 120546, 7838, 1,
  120547, 7839, 1, 120548, 7840, 1, 120549, 7841, 1, 120550, 7842, 1,
  120551, 7843, 1, 120552, 7844, 1, 120553, 7845, 1, 120554, 7846, 1,
  120555, 7847, 1, 120556, 7848, 1, 120557, 7849, 1, 120558, 7850, 1,
  120559, 7851, 1, 120560, 7852, 1, 120561, 7853, 1, 120562, 7854, 1,
  120563, 7855, 1, 120564, 7856, 1, 120565, 7857, 1, 120566, 7858, 1,
  120567, 7859, 1, 120568, 7860, 1, 120569, 7861, 1, 120570, 7862, 1,
  120571, 7863, 1, 120572, 7864, 1, 120573, 7865, 1, 120574, 7866, 1,
  120575, 7867, 1, 120576, 7868, 1, 120577, 7869, 1, 120578, 7870, 1,
  120579, 7871, 1, 120580, 7872, 1, 120581, 7873, 1, 120582, 7874, 1,
  120583, 7875, 1, 120584, 7876, 1, 120585, 7877, 1, 120586, 7878, 1,
  120587, 7879, 1, 120588, 7880, 1, 120589, 7881, 1, 120590, 7882, 1,
  120591, 7883, 1, 120592, 7884, 1, 120593, 7885, 1, 120594, 7886, 1,
  120595, 7887, 1, 120596, 7888, 1, 120597, 7889, 1, 120598, 7890, 1,
  120599, 7891, 1, 120600, 7892, 1, 120601, 7893, 1, 120602, 7894, 1,
  120603, 7895, 1, 120604, 7896, 1, 120605, 7897, 1, 120606, 7898, 1,
  120607, 7899, 1, 120608, 7900, 1, 120609, 7901, 1, 120610, 7902, 1,
  120611, 7903, 1, 120612, 7904, 1, 120613, 7905, 1, 120614, 7906, 1,
  120615, 7907, 1, 120616, 7908, 1, 120617, 7909, 1, 120618, 7910, 1,
  120619, 7911, 1, 120620, 7912, 1, 120621, 7913, 1, 120622, 7914, 1,
  120623, 7915, 1, 120624, 7916, 1, 120625, 7917, 1, 120626, 7918, 1,
  120627, 7919, 1, 120628, 7920, 1, 120629, 7921, 1, 120630, 7922, 1,
  120631, 7923, 1, 120632, 7924, 1, 120633, 7925, 1, 120634, 7926, 1,
  120635, 7927, 1, 120636, 7928, 1, 120637, 7929, 1, 120638, 7930, 1,
  120639, 7931, 1, 120640, 7932, 1, 120641, 7933, 1, 120642, 7934, 1,
  120643, 7935, 1, 120644, 7936, 1, 120645, 7937, 1, 120646, 7938, 1,
  120647, 7939, 1, 120648, 7940, 1, 120649, 7941, 1, 120650, 7942, 1,
  120651, 7943, 1, 120652, 7944, 1, 120653, 7945, 1, 120654, 7946, 1,
  120655, 7947, 1, 120656, 7948, 1, 120657, 7949, 1, 120658, 7950, 1,
  120659, 7951, 1, 120660, 7952, 1, 120661, 7953, 1, 120662, 7954, 1,
  120663, 7955, 1, 120664, 7956, 1, 120665, 7957, 1, 120666, 7958, 1,
  120667, 7959, 1, 120668, 7960, 1, 120669, 7961, 1, 120670, 7962, 1,
  120671, 7963, 1, 120672, 7964, 1, 120673, 7965, 1, 120674, 7966, 1,
  120675, 7967, 1, 120676, 7968, 1, 120677, 7969, 1, 120678, 7970, 1,
  120679, 7971, 1, 120680, 7972, 1, 120681, 7973, 1, 120682, 7974, 1,
  120683, 7975, 1, 120684, 7976, 1, 120685, 7977, 1, 120686, 7978, 1,
  120687, 7979, 1, 120688, 7980, 1, 120689, 7981, 1, 120690, 7982, 1,
  120691, 7983, 1, 120692, 7984, 1, 120693, 7985, 1, 120694, 7986, 1,
  120695, 7987, 1, 120696, 7988, 1, 120697, 7989, 1, 120698, 7990, 1,
  120699, 7991, 1, 120700, 7992, 1, 120701, 7993, 1, 120702, 7994, 1,
  120703, 7995, 1, 120704, 7996, 1, 120705, 7997, 1, 120706, 7998, 1,
  120707, 7999, 1, 120708, 8000, 1, 120709, 8001, 1, 120710, 8002, 1,
  120711, 8003, 1, 120712, 8004, 1, 120713, 8005, 1, 120714, 8006, 1,
  120715, 8007, 1, 120716, 8008, 1, 120717, 8009, 1, 120718, 8010, 1,
  120719, 8011, 1, 120720, 8012, 1, 120721, 8013, 1, 120722, 8014, 1,
  120723, 8015, 1, 120724, 8016, 1, 120725, 8017, 1, 120726, 8018, 1,
  120727, 8019, 1, 120728, 8020, 1, 120729, 8021, 1, 120730, 8022, 1,
  120731, 8023, 1, 120732, 8024, 1, 120733, 8025, 1, 120734, 8026, 1,
  120735, 8027, 1, 120736, 8028, 1, 120737, 8029, 1, 120738, 8030, 1,
  120739, 8031, 1, 120740, 8032, 1, 120741, 8033, 1, 120742, 8034, 1,
  120743, 8035, 1, 120744, 8036, 1, 120745, 8037, 1, 120746, 8038, 1,
  120747, 8039, 1, 120748, 8040, 1, 120749, 8041, 1, 120750, 8042, 1,
  120751, 8043, 1, 120752, 8044, 1, 120753, 8045, 1, 120754, 8046, 1,
  120755, 8047, 1, 120756, 8048, 1, 120757, 8049, 1, 120758, 8050, 1,
  120759, 8051, 1, 120760, 8052, 1, 120761, 8053, 1, 120762, 8054, 1,
  120763, 8055, 1, 120764, 8056, 1, 120765, 8057, 1, 120766, 8058, 1,
  120767, 8059, 1, 120768, 8060, 1, 120769, 8061, 1, 120770, 8062, 1,
  120771, 8063, 1, 120772, 8064, 1, 120773, 8065, 1, 120774, 8066, 1,
  120775, 8067, 1, 120776, 8068, 1, 120777, 8069, 1, 120778, 8070, 1,
  120779, 8071, 1, 120782, 8072, 1, 120783, 8073, 1, 120784, 8074, 1,
  120785, 8075, 1, 120786, 8076, 1, 120787, 8077, 1, 120788, 8078, 1,
  120789, 8079, 1, 120790, 8080, 1, 120791, 8081, 1, 120792, 8082, 1,
  120793, 8083, 1, 120794, 8084, 1, 120795, 8085, 1, 120796, 8086, 1,
  120797, 8087, 1, 120798, 8088, 1, 120799, 8089, 1, 120800, 8090, 1,
  120801, 8091, 1, 120802, 8092, 1, 120803, 8093, 1, 120804, 8094, 1,
  120805, 8095, 1, 120806, 8096, 1, 120807, 8097, 1, 120808, 8098, 1,
  120809, 8099, 1, 120810, 8100, 1, 120811, 8101, 1, 120812, 8102, 1,
  120813, 8103, 1, 120814, 8104, 1, 120815, 8105, 1, 120816, 8106, 1,
  120817, 8107, 1, 120818, 8108, 1, 120819, 8109, 1, 120820, 8110, 1,
  120821, 8111, 1, 120822, 8112, 1, 120823, 8113, 1, 120824, 8114, 1,
  120825, 8115, 1, 120826, 8116, 1, 120827, 8117, 1, 120828, 8118, 1,
  120829, 8119, 1, 120830, 8120, 1, 120831, 8121, 1, 122928, 8122, 1,
  122929, 8123, 1, 122930, 8124, 1, 122931, 8125, 1, 122932, 8126, 1,
  122933, 8127, 1, 122934, 8128, 1, 122935, 8129, 1, 122936, 8130, 1,
  122937, 8131, 1, 122938, 8132, 1, 122939, 8133, 1, 122940, 8134, 1,
  122941, 8135, 1, 122942, 8136, 1, 122943, 8137, 1, 122944, 8138, 1,
  122945, 8139, 1, 122946, 8140, 1, 122947, 8141, 1, 122948, 8142, 1,
  122949, 8143, 1, 122950, 8144, 1, 122951, 8145, 1, 122952, 8146, 1,
  122953, 8147, 1, 122954, 8148, 1, 122955, 8149, 1, 122956, 8150, 1,
  122957, 8151, 1, 122958, 8152, 1, 122959, 8153, 1, 122960, 8154, 1,
  122961, 8155, 1, 122962, 8156, 1, 122963, 8157, 1, 122964, 8158, 1,
  122965, 8159, 1, 122966, 8160, 1, 122967, 8161, 1, 122968, 8162, 1,
  122969, 8163, 1, 122970, 8164, 1, 122971, 8165, 1, 122972, 8166, 1,
  122973, 8167, 1, 122974, 8168, 1, 122975, 8169, 1, 122976, 8170, 1,
  122977, 8171, 1, 122978, 8172, 1, 122979, 8173, 1, 122980, 8174, 1,
  122981, 8175, 1, 122982, 8176, 1, 122983, 8177, 1, 122984, 8178, 1,
  122985, 8179, 1, 122986, 8180, 1, 122987, 8181, 1, 122988, 8182, 1,
  122989, 8183, 1, 126464, 8184, 1, 126465, 8185, 1, 126466, 8186, 1,
  126467, 8187, 1, 126469, 8188, 1, 126470, 8189, 1, 126471, 8190, 1,
  126472, 8191, 1, 126473, 8192, 1, 126474, 8193, 1, 126475, 8194, 1,
  126476, 8195, 1, 126477, 8196, 1, 126478, 8197, 1, 126479, 8198, 1,
  126480, 8199, 1, 126481, 8200, 1, 126482, 8201, 1, 126483, 8202, 1,
  126484, 8203, 1, 126485, 8204, 1, 126486, 8205, 1, 126487, 8206, 1,
  126488, 8207, 1, 126489, 8208, 1, 126490, 8209, 1, 126491, 8210, 1,
  126492, 8211, 1, 126493, 8212, 1, 126494, 8213, 1, 126495, 8214, 1,
  126497, 8215, 1, 126498, 8216, 1, 126500, 8217, 1, 126503, 8218, 1,
  126505, 8219, 1, 126506, 8220, 1, 126507, 8221, 1, 126508, 8222, 1,
  126509, 8223, 1, 126510, 8224, 1, 126511, 8225, 1, 126512, 8226, 1,
  126513, 8227, 1, 126514, 8228, 1, 126516, 8229, 1, 126517, 8230, 1,
  126518, 8231, 1, 126519, 8232, 1, 126521, 8233, 1, 126523, 8234, 1,
  126530, 8235, 1, 126535, 8236, 1, 126537, 8237, 1, 126539, 8238, 1,
  126541, 8239, 1, 126542, 8240, 1, 126543, 8241, 1, 126545, 8242, 1,
  126546, 8243, 1, 126548, 8244, 1, 126551, 8245, 1, 126553, 8246, 1,
  126555, 8247, 1, 126557, 8248, 1, 126559, 8249, 1, 126561, 8250, 1,
  126562, 8251, 1, 126564, 8252, 1, 126567, 8253, 1, 126568, 8254, 1,
  126569, 8255, 1, 126570, 8256, 1, 126572, 8257, 1, 126573, 8258, 1,
  126574, 8259, 1, 126575, 8260, 1, 126576, 8261, 1, 126577, 8262, 1,
  126578, 8263, 1, 126580, 8264, 1, 126581, 8265, 1, 126582, 8266, 1,
  126583, 8267, 1, 126585, 8268, 1, 126586, 8269, 1, 126587, 8270, 1,
  126588, 8271, 1, 126590, 8272, 1, 126592, 8273, 1, 126593, 8274, 1,
  126594, 8275, 1, 126595, 8276, 1, 126596, 8277, 1, 126597, 8278, 1,
  126598, 8279, 1, 126599, 8280, 1, 126600, 8281, 1, 126601, 8282, 1,
  126603, 8283, 1, 126604, 8284, 1, 126605, 8285, 1, 126606, 8286, 1,
  126607, 8287, 1, 126608, 8288, 1, 126609, 8289, 1, 126610, 8290, 1,
  126611, 8291, 1, 126612, 8292, 1, 126613, 8293, 1, 126614, 8294, 1,
  126615, 8295, 1, 126616, 8296, 1, 126617, 8297, 1, 126618, 8298, 1,
  126619, 8299, 1, 126625, 8300, 1, 126626, 8301, 1, 126627, 8302, 1,
  126629, 8303, 1, 126630, 8304, 1, 126631, 8305, 1, 126632, 8306, 1,
  126633, 8307, 1, 126635, 8308, 1, 126636, 8309, 1, 126637, 8310, 1,
  126638, 8311, 1, 126639, 8312, 1, 126640, 8313, 1, 126641, 8314, 1,
  126642, 8315, 1, 126643, 8316, 1, 126644, 8317, 1, 126645, 8318, 1,
  126646, 8319, 1, 126647, 8320, 1, 126648, 8321, 1, 126649, 8322, 1,
  126650, 8323, 1, 126651, 8324, 1, 127232, 8325, 2, 127233, 8327, 2,
  127234, 8329, 2, 127235, 8331, 2, 127236, 8333, 2, 127237, 8335, 2,
  127238, 8337, 2, 127239, 8339, 2, 127240, 8341, 2, 127241, 8343, 2,
  127242, 8345, 2, 127248, 8347, 3, 127249, 8350, 3, 127250, 8353, 3,
  127251, 8356, 3, 127252, 8359, 3, 127253, 8362, 3, 127254, 8365, 3,
  127255, 8368, 3, 127256, 8371, 3, 127257, 8374, 3, 127258, 8377, 3,
  127259, 8380, 3, 127260, 8383, 3, 127261, 8386, 3, 127262, 8389, 3,
  127263, 8392, 3, 127264, 8395, 3, 127265, 8398, 3, 127266, 8401, 3,
  127267, 8404, 3, 127268, 8407, 3, 127269, 8410, 3, 127270, 8413, 3,
  127271, 8416, 3, 127272, 8419, 3, 127273, 8422, 3, 127274, 8425, 3,
  127275, 8428, 1, 127276, 8429, 1, 127277, 8430, 2, 127278, 8432, 2,
  127280, 8434, 1, 127281, 8435, 1, 127282, 8436, 1, 127283, 8437, 1,
  127284, 8438, 1, 127285, 8439, 1, 127286, 8440, 1, 127287, 8441, 1,
  127288, 8442, 1, 127289, 8443, 1, 127290, 8444, 1, 127291, 8445, 1,
  127292, 8446, 1, 127293, 8447, 1, 127294, 8448, 1, 127295, 8449, 1,
  127296, 8450, 1, 127297, 8451, 1, 127298, 8452, 1, 127299, 8453, 1,
  127300, 8454, 1, 127301, 8455, 1, 127302, 8456, 1, 127303, 8457, 1,
  127304, 8458, 1, 127305, 8459, 1, 127306, 8460, 2, 127307, 8462, 2,
  127308, 8464, 2, 127309, 8466, 2, 127310, 8468, 3, 127311, 8471, 2,
  127338, 8473, 2, 127339, 8475, 2, 127340, 8477, 2, 127376, 8479, 2,
  127488, 8481, 2, 127489, 8483, 2, 127490, 8485, 1, 127504, 8486, 1,
  127505, 8487, 1, 127506, 8488, 1, 127507, 8489, 2, 127508, 8491, 1,
  127509, 8492, 1, 127510, 8493, 1, 127511, 8494, 1, 127512, 8495, 1,
  127513, 8496, 1, 127514, 8497, 1, 127515, 8498, 1, 127516, 8499, 1,
  127517, 8500, 1, 127518, 8501, 1, 127519, 8502, 1, 127520, 8503, 1,
  127521, 8504, 1, 127522, 8505, 1, 127523, 8506, 1, 127524, 8507, 1,
  127525, 8508, 1, 127526, 8509, 1, 127527, 8510, 1, 127528, 8511, 1,
  127529, 8512, 1, 127530, 8513, 1, 127531, 8514, 1, 127532, 8515, 1,
  127533, 8516, 1, 127534, 8517, 1, 127535, 8518, 1, 127536, 8519, 1,
  127537, 8520, 1, 127538, 8521, 1, 127539, 8522, 1, 127540, 8523, 1,
  127541, 8524, 1, 127542, 8525, 1, 127543, 8526, 1, 127544, 8527, 1,
  127545, 8528, 1, 127546, 8529, 1, 127547, 8530, 1, 127552, 8531, 3,
  127553, 8534, 3, 127554, 8537, 3, 127555, 8540, 3, 127556, 8543, 3,
  127557, 8546, 3, 127558, 8549, 3, 127559, 8552, 3, 127560, 8555, 3,
  127568, 8558, 1, 127569, 8559, 1, 130032, 8560, 1, 130033, 8561, 1,
  130034, 8562, 1, 130035, 8563, 1, 130036, 8564, 1, 130037, 8565, 1,
  130038, 8566, 1, 130039, 8567, 1, 130040, 8568, 1, 130041, 8569, 1,
  194560, 8570, 1, 194561, 8571, 1, 194562, 8572, 1, 194563, 8573, 1,
  194564, 8574, 1, 194565, 8575, 1, 194566, 8576, 1, 194567, 8577, 1,
  194568, 8578, 1, 194569, 8579, 1, 194570, 8580, 1, 194571, 8581, 1,
  194572, 8582, 1, 194573, 8583, 1, 194574, 8584, 1, 194575, 8585, 1,
  194576, 8586, 1, 194577, 8587, 1, 194578, 8588, 1, 194579, 8589, 1,
  194580, 8590, 1, 194581, 8591, 1, 194582, 8592, 1, 194583, 8593, 1,
  194584, 8594, 1, 194585, 8595, 1, 194586, 8596, 1, 194587, 8597, 1,
  194588, 8598, 1, 194589, 8599, 1, 194590, 8600, 1, 194591, 8601, 1,
  194592, 8602, 1, 194593, 8603, 1, 194594, 8604, 1, 194595, 8605, 1,
  194596, 8606, 1, 194597, 8607, 1, 194598, 8608, 1, 194599, 8609, 1,
  194600, 8610, 1, 194601, 8611, 1, 194602, 8612, 1, 194603, 8613, 1,
  194604, 8614, 1, 194605, 8615, 1, 194606, 8616, 1, 194607, 8617, 1,
  194608, 8618, 1, 194609, 8619, 1, 194610, 8620, 1, 194611, 8621, 1,
  194612, 8622, 1, 194613, 8623, 1, 194614, 8624, 1, 194615, 8625, 1,
  194616, 8626, 1, 194617, 8627, 1, 194618, 8628, 1, 194619, 8629, 1,
  194620, 8630, 1, 194621, 8631, 1, 194622, 8632, 1, 194623, 8633, 1,
  194624, 8634, 1, 194625, 8635, 1, 194626, 8636, 1, 194627, 8637, 1,
  194628, 8638, 1, 194629, 8639, 1, 194630, 8640, 1, 194631, 8641, 1,
  194632, 8642, 1, 194633, 8643, 1, 194634, 8644, 1, 194635, 8645, 1,
  194636, 8646, 1, 194637, 8647, 1, 194638, 8648, 1, 194639, 8649, 1,
  194640, 8650, 1, 194641, 8651, 1, 194642, 8652, 1, 194643, 8653, 1,
  194644, 8654, 1, 194645, 8655, 1, 194646, 8656, 1, 194647, 8657, 1,
  194648, 8658, 1, 194649, 8659, 1, 194650, 8660, 1, 194651, 8661, 1,
  194652, 8662, 1, 194653, 8663, 1, 194654, 8664, 1, 194655, 8665, 1,
  194656, 8666, 1, 194657, 8667, 1, 194658, 8668, 1, 194659, 8669, 1,
  194660, 8670, 1, 194661, 8671, 1, 194662, 8672, 1, 194663, 8673, 1,
  194664, 8674, 1, 194665, 8675, 1, 194666, 8676, 1, 194667, 8677, 1,
  194668, 8678, 1, 194669, 8679, 1, 194670, 8680, 1, 194671, 8681, 1,
  194672, 8682, 1, 194673, 8683, 1, 194674, 8684, 1, 194675, 8685, 1,
  194676, 8686, 1, 194677, 8687, 1, 194678, 8688, 1, 194679, 8689, 1,
  194680, 8690, 1, 194681, 8691, 1, 194682, 8692, 1, 194683, 8693, 1,
  194684, 8694, 1, 194685, 8695, 1, 194686, 8696, 1, 194687, 8697, 1,
  194688, 8698, 1, 194689, 8699, 1, 194690, 8700, 1, 194691, 8701, 1,
  194692, 8702, 1, 194693, 8703, 1, 194694, 8704, 1, 194695, 8705, 1,
  194696, 8706, 1, 194697, 8707, 1, 194698, 8708, 1, 194699, 8709, 1,
  194700, 8710, 1, 194701, 8711, 1, 194702, 8712, 1, 194703, 8713, 1,
  194704, 8714, 1, 194705, 8715, 1, 194706, 8716, 1, 194707, 8717, 1,
  194708, 8718, 1, 194709, 8719, 1, 194710, 8720, 1, 194711, 8721, 1,
  194712, 8722, 1, 194713, 8723, 1, 194714, 8724, 1, 194715, 8725, 1,
  194716, 8726, 1, 194717, 8727, 1, 194718, 8728, 1, 194719, 8729, 1,
  194720, 8730, 1, 194721, 8731, 1, 194722, 8732, 1, 194723, 8733, 1,
  194724, 8734, 1, 194725, 8735, 1, 194726, 8736, 1, 194727, 8737, 1,
  194728, 8738, 1, 194729, 8739, 1, 194730, 8740, 1, 194731, 8741, 1,
  194732, 8742, 1, 194733, 8743, 1, 194734, 8744, 1, 194735, 8745, 1,
  194736, 8746, 1, 194737, 8747, 1, 194738, 8748, 1, 194739, 8749, 1,
  194740, 8750, 1, 194741, 8751, 1, 194742, 8752, 1, 194743, 8753, 1,
  194744, 8754, 1, 194745, 8755, 1, 194746, 8756, 1, 194747, 8757, 1,
  194748, 8758, 1, 194749, 8759, 1, 194750, 8760, 1, 194751, 8761, 1,
  194752, 8762, 1, 194753, 8763, 1, 194754, 8764, 1, 194755, 8765, 1,
  194756, 8766, 1, 194757, 8767, 1, 194758, 8768, 1, 194759, 8769, 1,
  194760, 8770, 1, 194761, 8771, 1, 194762, 8772, 1, 194763, 8773, 1,
  194764, 8774, 1, 194765, 8775, 1, 194766, 8776, 1, 194767, 8777, 1,
  194768, 8778, 1, 194769, 8779, 1, 194770, 8780, 1, 194771, 8781, 1,
  194772, 8782, 1, 194773, 8783, 1, 194774, 8784, 1, 194775, 8785, 1,
  194776, 8786, 1, 194777, 8787, 1, 194778, 8788, 1, 194779, 8789, 1,
  194780, 8790, 1, 194781, 8791, 1, 194782, 8792, 1, 194783, 8793, 1,
  194784, 8794, 1, 194785, 8795, 1, 194786, 8796, 1, 194787, 8797, 1,
  194788, 8798, 1, 194789, 8799, 1, 194790, 8800, 1, 194791, 8801, 1,
  194792, 8802, 1, 194793, 8803, 1, 194794, 8804, 1, 194795, 8805, 1,
  194796, 8806, 1, 194797, 8807, 1, 194798, 8808, 1, 194799, 8809, 1,
  194800, 8810, 1, 194801, 8811, 1, 194802, 8812, 1, 194803, 8813, 1,
  194804, 8814, 1, 194805, 8815, 1, 194806, 8816, 1, 194807, 8817, 1,
  194808, 8818, 1, 194809, 8819, 1, 194810, 8820, 1, 194811, 8821, 1,
  194812, 8822, 1, 194813, 8823, 1, 194814, 8824, 1, 194815, 8825, 1,
  194816, 8826, 1, 194817, 8827, 1, 194818, 8828, 1, 194819, 8829, 1,
  194820, 8830, 1, 194821, 8831, 1, 194822, 8832, 1, 194823, 8833, 1,
  194824, 8834, 1, 194825, 8835, 1, 194826, 8836, 1, 194827, 8837, 1,
  194828, 8838, 1, 194829, 8839, 1, 194830, 8840, 1, 194831, 8841, 1,
  194832, 8842, 1, 194833, 8843, 1, 194834, 8844, 1, 194835, 8845, 1,
  194836, 8846, 1, 194837, 8847, 1, 194838, 8848, 1, 194839, 8849, 1,
  194840, 8850, 1, 194841, 8851, 1, 194842, 8852, 1, 194843, 8853, 1,
  194844, 8854, 1, 194845, 8855, 1, 194846, 8856, 1, 194847, 8857, 1,
  194848, 8858, 1, 194849, 8859, 1, 194850, 8860, 1, 194851, 8861, 1,
  194852, 8862, 1, 194853, 8863, 1, 194854, 8864, 1, 194855, 8865, 1,
  194856, 8866, 1, 194857, 8867, 1, 194858, 8868, 1, 194859, 8869, 1,
  194860, 8870, 1, 194861, 8871, 1, 194862, 8872, 1, 194863, 8873, 1,
  194864, 8874, 1, 194865, 8875, 1, 194866, 8876, 1, 194867, 8877, 1,
  194868, 8878, 1, 194869, 8879, 1, 194870, 8880, 1, 194871, 8881, 1,
  194872, 8882, 1, 194873, 8883, 1, 194874, 8884, 1, 194875, 8885, 1,
  194876, 8886, 1, 194877, 8887, 1, 194878, 8888, 1, 194879, 8889, 1,
  194880, 8890, 1, 194881, 8891, 1, 194882, 8892, 1, 194883, 8893, 1,
  194884, 8894, 1, 194885, 8895, 1, 194886, 8896, 1, 194887, 8897, 1,
  194888, 8898, 1, 194889, 8899, 1, 194890, 8900, 1, 194891, 8901, 1,
  194892, 8902, 1, 194893, 8903, 1, 194894, 8904, 1, 194895, 8905, 1,
  194896, 8906, 1, 194897, 8907, 1, 194898, 8908, 1, 194899, 8909, 1,
  194900, 8910, 1, 194901, 8911, 1, 194902, 8912, 1, 194903, 8913, 1,
  194904, 8914, 1, 194905, 8915, 1, 194906, 8916, 1, 194907, 8917, 1,
  194908, 8918, 1, 194909, 8919, 1, 194910, 8920, 1, 194911, 8921, 1,
  194912, 8922, 1, 194913, 8923, 1, 194914, 8924, 1, 194915, 8925, 1,
  194916, 8926, 1, 194917, 8927, 1, 194918, 8928, 1, 194919, 8929, 1,
  194920, 8930, 1, 194921, 8931, 1, 194922, 8932, 1, 194923, 8933, 1,
  194924, 8934, 1, 194925, 8935, 1, 194926, 8936, 1, 194927, 8937, 1,
  194928, 8938, 1, 194929, 8939, 1, 194930, 8940, 1, 194931, 8941, 1,
  194932, 8942, 1, 194933, 8943, 1, 194934, 8944, 1, 194935, 8945, 1,
  194936, 8946, 1, 194937, 8947, 1, 194938, 8948, 1, 194939, 8949, 1,
  194940, 8950, 1, 194941, 8951, 1, 194942, 8952, 1, 194943, 8953, 1,
  194944, 8954, 1, 194945, 8955, 1, 194946, 8956, 1, 194947, 8957, 1,
  194948, 8958, 1, 194949, 8959, 1, 194950, 8960, 1, 194951, 8961, 1,
  194952, 8962, 1, 194953, 8963, 1, 194954, 8964, 1, 194955, 8965, 1,
  194956, 8966, 1, 194957, 8967, 1, 194958, 8968, 1, 194959, 8969, 1,
  194960, 8970, 1, 194961, 8971, 1, 194962, 8972, 1, 194963, 8973, 1,
  194964, 8974, 1, 194965, 8975, 1, 194966, 8976, 1, 194967, 8977, 1,
  194968, 8978, 1, 194969, 8979, 1, 194970, 8980, 1, 194971, 8981, 1,
  194972, 8982, 1, 194973, 8983, 1, 194974, 8984, 1, 194975, 8985, 1,
  194976, 8986, 1, 194977, 8987, 1, 194978, 8988, 1, 194979, 8989, 1,
  194980, 8990, 1, 194981, 8991, 1, 194982, 8992, 1, 194983, 8993, 1,
  194984, 8994, 1, 194985, 8995, 1, 194986, 8996, 1, 194987, 8997, 1,
  194988, 8998, 1, 194989, 8999, 1, 194990, 9000, 1, 194991, 9001, 1,
  194992, 9002, 1, 194993, 9003, 1, 194994, 9004, 1, 194995, 9005, 1,
  194996, 9006, 1, 194997, 9007, 1, 194998, 9008, 1, 194999, 9009, 1,
  195000, 9010, 1, 195001, 9011, 1, 195002, 9012, 1, 195003, 9013, 1,
  195004, 9014, 1, 195005, 9015, 1, 195006, 9016, 1, 195007, 9017, 1,
  195008, 9018, 1, 195009, 9019, 1, 195010, 9020, 1, 195011, 9021, 1,
  195012, 9022, 1, 195013, 9023, 1, 195014, 9024, 1, 195015, 9025, 1,
  195016, 9026, 1, 195017, 9027, 1, 195018, 9028, 1, 195019, 9029, 1,
  195020, 9030, 1, 195021, 9031, 1, 195022, 9032, 1, 195023, 9033, 1,
  195024, 9034, 1, 195025, 9035, 1, 195026, 9036, 1, 195027, 9037, 1,
  195028, 9038, 1, 195029, 9039, 1, 195030, 9040, 1, 195031, 9041, 1,
  195032, 9042, 1, 195033, 9043, 1, 195034, 9044, 1, 195035, 9045, 1,
  195036, 9046, 1, 195037, 9047, 1, 195038, 9048, 1, 195039, 9049, 1,
  195040, 9050, 1, 195041, 9051, 1, 195042, 9052, 1, 195043, 9053, 1,
  195044, 9054, 1, 195045, 9055, 1, 195046, 9056, 1, 195047, 9057, 1,
  195048, 9058, 1, 195049, 9059, 1, 195050, 9060, 1, 195051, 9061, 1,
  195052, 9062, 1, 195053, 9063, 1, 195054, 9064, 1, 195055, 9065, 1,
  195056, 9066, 1, 195057, 9067, 1, 195058, 9068, 1, 195059, 9069, 1,
  195060, 9070, 1, 195061, 9071, 1, 195062, 9072, 1, 195063, 9073, 1,
  195064, 9074, 1, 195065, 9075, 1, 195066, 9076, 1, 195067, 9077, 1,
  195068, 9078, 1, 195069, 9079, 1, 195070, 9080, 1, 195071, 9081, 1,
  195072, 9082, 1, 195073, 9083, 1, 195074, 9084, 1, 195075, 9085, 1,
  195076, 9086, 1, 195077, 9087, 1, 195078, 9088, 1, 195079, 9089, 1,
  195080, 9090, 1, 195081, 9091, 1, 195082, 9092, 1, 195083, 9093, 1,
  195084, 9094, 1, 195085, 9095, 1, 195086, 9096, 1, 195087, 9097, 1,
  195088, 9098, 1, 195089, 9099, 1, 195090, 9100, 1, 195091, 9101, 1,
  195092, 9102, 1, 195093, 9103, 1, 195094, 9104, 1, 195095, 9105, 1,
  195096, 9106, 1, 195097, 9107, 1, 195098, 9108, 1, 195099, 9109, 1,
  195100, 9110, 1, 195101, 9111, 1,
};
static SA_UNUSED const uint32_t sa_cx_uni_compat_pool[9112] = {
  32, 32, 776, 97, 32, 772, 50, 51, 32, 769, 956, 32, 807, 49, 111, 49,
  8260, 52, 49, 8260, 50, 51, 8260, 52, 65, 768, 65, 769, 65, 770, 65, 771,
  65, 776, 65, 778, 67, 807, 69, 768, 69, 769, 69, 770, 69, 776, 73, 768,
  73, 769, 73, 770, 73, 776, 78, 771, 79, 768, 79, 769, 79, 770, 79, 771,
  79, 776, 85, 768, 85, 769, 85, 770, 85, 776, 89, 769, 97, 768, 97, 769,
  97, 770, 97, 771, 97, 776, 97, 778, 99, 807, 101, 768, 101, 769, 101, 770,
  101, 776, 105, 768, 105, 769, 105, 770, 105, 776, 110, 771, 111, 768, 111,
  769, 111, 770, 111, 771, 111, 776, 117, 768, 117, 769, 117, 770, 117, 776,
  121, 769, 121, 776, 65, 772, 97, 772, 65, 774, 97, 774, 65, 808, 97, 808,
  67, 769, 99, 769, 67, 770, 99, 770, 67, 775, 99, 775, 67, 780, 99, 780,
  68, 780, 100, 780, 69, 772, 101, 772, 69, 774, 101, 774, 69, 775, 101,
  775, 69, 808, 101, 808, 69, 780, 101, 780, 71, 770, 103, 770, 71, 774,
  103, 774, 71, 775, 103, 775, 71, 807, 103, 807, 72, 770, 104, 770, 73,
  771, 105, 771, 73, 772, 105, 772, 73, 774, 105, 774, 73, 808, 105, 808,
  73, 775, 73, 74, 105, 106, 74, 770, 106, 770, 75, 807, 107, 807, 76, 769,
  108, 769, 76, 807, 108, 807, 76, 780, 108, 780, 76, 183, 108, 183, 78,
  769, 110, 769, 78, 807, 110, 807, 78, 780, 110, 780, 700, 110, 79, 772,
  111, 772, 79, 774, 111, 774, 79, 779, 111, 779, 82, 769, 114, 769, 82,
  807, 114, 807, 82, 780, 114, 780, 83, 769, 115, 769, 83, 770, 115, 770,
  83, 807, 115, 807, 83, 780, 115, 780, 84, 807, 116, 807, 84, 780, 116,
  780, 85, 771, 117, 771, 85, 772, 117, 772, 85, 774, 117, 774, 85, 778,
  117, 778, 85, 779, 117, 779, 85, 808, 117, 808, 87, 770, 119, 770, 89,
  770, 121, 770, 89, 776, 90, 769, 122, 769, 90, 775, 122, 775, 90, 780,
  122, 780, 115, 79, 795, 111, 795, 85, 795, 117, 795, 68, 90, 780, 68, 122,
  780, 100, 122, 780, 76, 74, 76, 106, 108, 106, 78, 74, 78, 106, 110, 106,
  65, 780, 97, 780, 73, 780, 105, 780, 79, 780, 111, 780, 85, 780, 117, 780,
  85, 776, 772, 117, 776, 772, 85, 776, 769, 117, 776, 769, 85, 776, 780,
  117, 776, 780, 85, 776, 768, 117, 776, 768, 65, 776, 772, 97, 776, 772,
  65, 775, 772, 97, 775, 772, 198, 772, 230, 772, 71, 780, 103, 780, 75,
  780, 107, 780, 79, 808, 111, 808, 79, 808, 772, 111, 808, 772, 439, 780,
  658, 780, 106, 780, 68, 90, 68, 122, 100, 122, 71, 769, 103, 769, 78, 768,
  110, 768, 65, 778, 769, 97, 778, 769, 198, 769, 230, 769, 216, 769, 248,
  769, 65, 783, 97, 783, 65, 785, 97, 785, 69, 783, 101, 783, 69, 785, 101,
  785, 73, 783, 105, 783, 73, 785, 105, 785, 79, 783, 111, 783, 79, 785,
  111, 785, 82, 783, 114, 783, 82, 785, 114, 785, 85, 783, 117, 783, 85,
  785, 117, 785, 83, 806, 115, 806, 84, 806, 116, 806, 72, 780, 104, 780,
  65, 775, 97, 775, 69, 807, 101, 807, 79, 776, 772, 111, 776, 772, 79, 771,
  772, 111, 771, 772, 79, 775, 111, 775, 79, 775, 772, 111, 775, 772, 89,
  772, 121, 772, 104, 614, 106, 114, 633, 635, 641, 119, 121, 32, 774, 32,
  775, 32, 778, 32, 808, 32, 771, 32, 779, 611, 108, 115, 120, 661, 768,
  769, 787, 776, 769, 697, 32, 837, 59, 32, 769, 32, 776, 769, 913, 769,
  183, 917, 769, 919, 769, 921, 769, 927, 769, 933, 769, 937, 769, 953, 776,
  769, 921, 776, 933, 776, 945, 769, 949, 769, 951, 769, 953, 769, 965, 776,
  769, 953, 776, 965, 776, 959, 769, 965, 769, 969, 769, 946, 952, 933, 933,
  769, 933, 776, 966, 960, 954, 961, 962, 920, 949, 931, 1045, 768, 1045,
  776, 1043, 769, 1030, 776, 1050, 769, 1048, 768, 1059, 774, 1048, 774,
  1080, 774, 1077, 768, 1077, 776, 1075, 769, 1110, 776, 1082, 769, 1080,
  768, 1091, 774, 1140, 783, 1141, 783, 1046, 774, 1078, 774, 1040, 774,
  1072, 774, 1040, 776, 1072, 776, 1045, 774, 1077, 774, 1240, 776, 1241,
  776, 1046, 776, 1078, 776, 1047, 776, 1079, 776, 1048, 772, 1080, 772,
  1048, 776, 1080, 776, 1054, 776, 1086, 776, 1256, 776, 1257, 776, 1069,
  776, 1101, 776, 1059, 772, 1091, 772, 1059, 776, 1091, 776, 1059, 779,
  1091, 779, 1063, 776, 1095, 776, 1067, 776, 1099, 776, 1381, 1410, 1575,
  1619, 1575, 1620, 1608, 1620, 1575, 1621, 1610, 1620, 1575, 1652, 1608,
  1652, 1735, 1652, 1610, 1652, 1749, 1620, 1729, 1620, 1746, 1620, 2344,
  2364, 2352, 2364, 2355, 2364, 2325, 2364, 2326, 2364, 2327, 2364, 2332,
  2364, 2337, 2364, 2338, 2364, 2347, 2364, 2351, 2364, 2503, 2494, 2503,
  2519, 2465, 2492, 2466, 2492, 2479, 2492, 2610, 2620, 2616, 2620, 2582,
  2620, 2583, 2620, 2588, 2620, 2603, 2620, 2887, 2902, 2887, 2878, 2887,
  2903, 2849, 2876, 2850, 2876, 2962, 3031, 3014, 3006, 3015, 3006, 3014,
  3031, 3142, 3158, 3263, 3285, 3270, 3285, 3270, 3286, 3270, 3266, 3270,
  3266, 3285, 3398, 3390, 3399, 3390, 3398, 3415, 3545, 3530, 3545, 3535,
  3545, 3535, 3530, 3545, 3551, 3661, 3634, 3789, 3762, 3755, 3737, 3755,
  3745, 3851, 3906, 4023, 3916, 4023, 3921, 4023, 3926, 4023, 3931, 4023,
  3904, 4021, 3953, 3954, 3953, 3956, 4018, 3968, 4018, 3953, 3968, 4019,
  3968, 4019, 3953, 3968, 3953, 3968, 3986, 4023, 3996, 4023, 4001, 4023,
  4006, 4023, 4011, 4023, 3984, 4021, 4133, 4142, 4316, 6917, 6965, 6919,
  6965, 6921, 6965, 6923, 6965, 6925, 6965, 6929, 6965, 6970, 6965, 6972,
  6965, 6974, 6965, 6975, 6965, 6978, 6965, 65, 198, 66, 68, 69, 398, 71,
  72, 73, 74, 75, 76, 77, 78, 79, 546, 80, 82, 84, 85, 87, 97, 592, 593,
  7426, 98, 100, 101, 601, 603, 604, 103, 107, 109, 331, 111, 596, 7446,
  7447, 112, 116, 117, 7453, 623, 118, 7461, 946, 947, 948, 966, 967, 105,
  114, 117, 118, 946, 947, 961, 966, 967, 1085, 594, 99, 597, 240, 604, 102,
  607, 609, 613, 616, 617, 618, 7547, 669, 621, 7557, 671, 625, 624, 626,
  627, 628, 629, 632, 642, 643, 427, 649, 650, 7452, 651, 652, 122, 656,
  657, 658, 952, 65, 805, 97, 805, 66, 775, 98, 775, 66, 803, 98, 803, 66,
  817, 98, 817, 67, 807, 769, 99, 807, 769, 68, 775, 100, 775, 68, 803, 100,
  803, 68, 817, 100, 817, 68, 807, 100, 807, 68, 813, 100, 813, 69, 772,
  768, 101, 772, 768, 69, 772, 769, 101, 772, 769, 69, 813, 101, 813, 69,
  816, 101, 816, 69, 807, 774, 101, 807, 774, 70, 775, 102, 775, 71, 772,
  103, 772, 72, 775, 104, 775, 72, 803, 104, 803, 72, 776, 104, 776, 72,
  807, 104, 807, 72, 814, 104, 814, 73, 816, 105, 816, 73, 776, 769, 105,
  776, 769, 75, 769, 107, 769, 75, 803, 107, 803, 75, 817, 107, 817, 76,
  803, 108, 803, 76, 803, 772, 108, 803, 772, 76, 817, 108, 817, 76, 813,
  108, 813, 77, 769, 109, 769, 77, 775, 109, 775, 77, 803, 109, 803, 78,
  775, 110, 775, 78, 803, 110, 803, 78, 817, 110, 817, 78, 813, 110, 813,
  79, 771, 769, 111, 771, 769, 79, 771, 776, 111, 771, 776, 79, 772, 768,
  111, 772, 768, 79, 772, 769, 111, 772, 769, 80, 769, 112, 769, 80, 775,
  112, 775, 82, 775, 114, 775, 82, 803, 114, 803, 82, 803, 772, 114, 803,
  772, 82, 817, 114, 817, 83, 775, 115, 775, 83, 803, 115, 803, 83, 769,
  775, 115, 769, 775, 83, 780, 775, 115, 780, 775, 83, 803, 775, 115, 803,
  775, 84, 775, 116, 775, 84, 803, 116, 803, 84, 817, 116, 817, 84, 813,
  116, 813, 85, 804, 117, 804, 85, 816, 117, 816, 85, 813, 117, 813, 85,
  771, 769, 117, 771, 769, 85, 772, 776, 117, 772, 776, 86, 771, 118, 771,
  86, 803, 118, 803, 87, 768, 119, 768, 87, 769, 119, 769, 87, 776, 119,
  776, 87, 775, 119, 775, 87, 803, 119, 803, 88, 775, 120, 775, 88, 776,
  120, 776, 89, 775, 121, 775, 90, 770, 122, 770, 90, 803, 122, 803, 90,
  817, 122, 817, 104, 817, 116, 776, 119, 778, 121, 778, 97, 702, 115, 775,
  65, 803, 97, 803, 65, 777, 97, 777, 65, 770, 769, 97, 770, 769, 65, 770,
  768, 97, 770, 768, 65, 770, 777, 97, 770, 777, 65, 770, 771, 97, 770, 771,
  65, 803, 770, 97, 803, 770, 65, 774, 769, 97, 774, 769, 65, 774, 768, 97,
  774, 768, 65, 774, 777, 97, 774, 777, 65, 774, 771, 97, 774, 771, 65, 803,
  774, 97, 803, 774, 69, 803, 101, 803, 69, 777, 101, 777, 69, 771, 101,
  771, 69, 770, 769, 101, 770, 769, 69, 770, 768, 101, 770, 768, 69, 770,
  777, 101, 770, 777, 69, 770, 771, 101, 770, 771, 69, 803, 770, 101, 803,
  770, 73, 777, 105, 777, 73, 803, 105, 803, 79, 803, 111, 803, 79, 777,
  111, 777, 79, 770, 769, 111, 770, 769, 79, 770, 768, 111, 770, 768, 79,
  770, 777, 111, 770, 777, 79, 770, 771, 111, 770, 771, 79, 803, 770, 111,
  803, 770, 79, 795, 769, 111, 795, 769, 79, 795, 768, 111, 795, 768, 79,
  795, 777, 111, 795, 777, 79, 795, 771, 111, 795, 771, 79, 795, 803, 111,
  795, 803, 85, 803, 117, 803, 85, 777, 117, 777, 85, 795, 769, 117, 795,
  769, 85, 795, 768, 117, 795, 768, 85, 795, 777, 117, 795, 777, 85, 795,
  771, 117, 795, 771, 85, 795, 803, 117, 795, 803, 89, 768, 121, 768, 89,
  803, 121, 803, 89, 777, 121, 777, 89, 771, 121, 771, 945, 787, 945, 788,
  945, 787, 768, 945, 788, 768, 945, 787, 769, 945, 788, 769, 945, 787, 834,
  945, 788, 834, 913, 787, 913, 788, 913, 787, 768, 913, 788, 768, 913, 787,
  769, 913, 788, 769, 913, 787, 834, 913, 788, 834, 949, 787, 949, 788, 949,
  787, 768, 949, 788, 768, 949, 787, 769, 949, 788, 769, 917, 787, 917, 788,
  917, 787, 768, 917, 788, 768, 917, 787, 769, 917, 788, 769, 951, 787, 951,
  788, 951, 787, 768, 951, 788, 768, 951, 787, 769, 951, 788, 769, 951, 787,
  834, 951, 788, 834, 919, 787, 919, 788, 919, 787, 768, 919, 788, 768, 919,
  787, 769, 919, 788, 769, 919, 787, 834, 919, 788, 834, 953, 787, 953, 788,
  953, 787, 768, 953, 788, 768, 953, 787, 769, 953, 788, 769, 953, 787, 834,
  953, 788, 834, 921, 787, 921, 788, 921, 787, 768, 921, 788, 768, 921, 787,
  769, 921, 788, 769, 921, 787, 834, 921, 788, 834, 959, 787, 959, 788, 959,
  787, 768, 959, 788, 768, 959, 787, 769, 959, 788, 769, 927, 787, 927, 788,
  927, 787, 768, 927, 788, 768, 927, 787, 769, 927, 788, 769, 965, 787, 965,
  788, 965, 787, 768, 965, 788, 768, 965, 787, 769, 965, 788, 769, 965, 787,
  834, 965, 788, 834, 933, 788, 933, 788, 768, 933, 788, 769, 933, 788, 834,
  969, 787, 969, 788, 969, 787, 768, 969, 788, 768, 969, 787, 769, 969, 788,
  769, 969, 787, 834, 969, 788, 834, 937, 787, 937, 788, 937, 787, 768, 937,
  788, 768, 937, 787, 769, 937, 788, 769, 937, 787, 834, 937, 788, 834, 945,
  768, 945, 769, 949, 768, 949, 769, 951, 768, 951, 769, 953, 768, 953, 769,
  959, 768, 959, 769, 965, 768, 965, 769, 969, 768, 969, 769, 945, 787, 837,
  945, 788, 837, 945, 787, 768, 837, 945, 788, 768, 837, 945, 787, 769, 837,
  945, 788, 769, 837, 945, 787, 834, 837, 945, 788, 834, 837, 913, 787, 837,
  913, 788, 837, 913, 787, 768, 837, 913, 788, 768, 837, 913, 787, 769, 837,
  913, 788, 769, 837, 913, 787, 834, 837, 913, 788, 834, 837, 951, 787, 837,
  951, 788, 837, 951, 787, 768, 837, 951, 788, 768, 837, 951, 787, 769, 837,
  951, 788, 769, 837, 951, 787, 834, 837, 951, 788, 834, 837, 919, 787, 837,
  919, 788, 837, 919, 787, 768, 837, 919, 788, 768, 837, 919, 787, 769, 837,
  919, 788, 769, 837, 919, 787, 834, 837, 919, 788, 834, 837, 969, 787, 837,
  969, 788, 837, 969, 787, 768, 837, 969, 788, 768, 837, 969, 787, 769, 837,
  969, 788, 769, 837, 969, 787, 834, 837, 969, 788, 834, 837, 937, 787, 837,
  937, 788, 837, 937, 787, 768, 837, 937, 788, 768, 837, 937, 787, 769, 837,
  937, 788, 769, 837, 937, 787, 834, 837, 937, 788, 834, 837, 945, 774, 945,
  772, 945, 768, 837, 945, 837, 945, 769, 837, 945, 834, 945, 834, 837, 913,
  774, 913, 772, 913, 768, 913, 769, 913, 837, 32, 787, 953, 32, 787, 32,
  834, 32, 776, 834, 951, 768, 837, 951, 837, 951, 769, 837, 951, 834, 951,
  834, 837, 917, 768, 917, 769, 919, 768, 919, 769, 919, 837, 32, 787, 768,
  32, 787, 769, 32, 787, 834, 953, 774, 953, 772, 953, 776, 768, 953, 776,
  769, 953, 834, 953, 776, 834, 921, 774, 921, 772, 921, 768, 921, 769, 32,
  788, 768, 32, 788, 769, 32, 788, 834, 965, 774, 965, 772, 965, 776, 768,
  965, 776, 769, 961, 787, 961, 788, 965, 834, 965, 776, 834, 933, 774, 933,
  772, 933, 768, 933, 769, 929, 788, 32, 776, 768, 32, 776, 769, 96, 969,
  768, 837, 969, 837, 969, 769, 837, 969, 834, 969, 834, 837, 927, 768, 927,
  769, 937, 768, 937, 769, 937, 837, 32, 769, 32, 788, 32, 32, 32, 32, 32,
  32, 32, 32, 32, 32, 32, 8208, 32, 819, 46, 46, 46, 46, 46, 46, 32, 8242,
  8242, 8242, 8242, 8242, 8245, 8245, 8245, 8245, 8245, 33, 33, 32, 773, 63,
  63, 63, 33, 33, 63, 8242, 8242, 8242, 8242, 32, 48, 105, 52, 53, 54, 55,
  56, 57, 43, 8722, 61, 40, 41, 110, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57,
  43, 8722, 61, 40, 41, 97, 101, 111, 120, 601, 104, 107, 108, 109, 110,
  112, 115, 116, 82, 115, 97, 47, 99, 97, 47, 115, 67, 176, 67, 99, 47, 111,
  99, 47, 117, 400, 176, 70, 103, 72, 72, 72, 104, 295, 73, 73, 76, 108, 78,
  78, 111, 80, 81, 82, 82, 82, 83, 77, 84, 69, 76, 84, 77, 90, 937, 90, 75,
  65, 778, 66, 67, 101, 69, 70, 77, 111, 1488, 1489, 1490, 1491, 105, 70,
  65, 88, 960, 947, 915, 928, 8721, 68, 100, 101, 105, 106, 49, 8260, 55,
  49, 8260, 57, 49, 8260, 49, 48, 49, 8260, 51, 50, 8260, 51, 49, 8260, 53,
  50, 8260, 53, 51, 8260, 53, 52, 8260, 53, 49, 8260, 54, 53, 8260, 54, 49,
  8260, 56, 51, 8260, 56, 53, 8260, 56, 55, 8260, 56, 49, 8260, 73, 73, 73,
  73, 73, 73, 73, 86, 86, 86, 73, 86, 73, 73, 86, 73, 73, 73, 73, 88, 88,
  88, 73, 88, 73, 73, 76, 67, 68, 77, 105, 105, 105, 105, 105, 105, 105,
  118, 118, 118, 105, 118, 105, 105, 118, 105, 105, 105, 105, 120, 120, 120,
  105, 120, 105, 105, 108, 99, 100, 109, 48, 8260, 51, 8592, 824, 8594, 824,
  8596, 824, 8656, 824, 8660, 824, 8658, 824, 8707, 824, 8712, 824, 8715,
  824, 8739, 824, 8741, 824, 8747, 8747, 8747, 8747, 8747, 8750, 8750, 8750,
  8750, 8750, 8764, 824, 8771, 824, 8773, 824, 8776, 824, 61, 824, 8801,
  824, 8781, 824, 60, 824, 62, 824, 8804, 824, 8805, 824, 8818, 824, 8819,
  824, 8822, 824, 8823, 824, 8826, 824, 8827, 824, 8834, 824, 8835, 824,
  8838, 824, 8839, 824, 8866, 824, 8872, 824, 8873, 824, 8875, 824, 8828,
  824, 8829, 824, 8849, 824, 8850, 824, 8882, 824, 8883, 824, 8884, 824,
  8885, 824, 12296, 12297, 49, 50, 51, 52, 53, 54, 55, 56, 57, 49, 48, 49,
  49, 49, 50, 49, 51, 49, 52, 49, 53, 49, 54, 49, 55, 49, 56, 49, 57, 50,
  48, 40, 49, 41, 40, 50, 41, 40, 51, 41, 40, 52, 41, 40, 53, 41, 40, 54,
  41, 40, 55, 41, 40, 56, 41, 40, 57, 41, 40, 49, 48, 41, 40, 49, 49, 41,
  40, 49, 50, 41, 40, 49, 51, 41, 40, 49, 52, 41, 40, 49, 53, 41, 40, 49,
  54, 41, 40, 49, 55, 41, 40, 49, 56, 41, 40, 49, 57, 41, 40, 50, 48, 41,
  49, 46, 50, 46, 51, 46, 52, 46, 53, 46, 54, 46, 55, 46, 56, 46, 57, 46,
  49, 48, 46, 49, 49, 46, 49, 50, 46, 49, 51, 46, 49, 52, 46, 49, 53, 46,
  49, 54, 46, 49, 55, 46, 49, 56, 46, 49, 57, 46, 50, 48, 46, 40, 97, 41,
  40, 98, 41, 40, 99, 41, 40, 100, 41, 40, 101, 41, 40, 102, 41, 40, 103,
  41, 40, 104, 41, 40, 105, 41, 40, 106, 41, 40, 107, 41, 40, 108, 41, 40,
  109, 41, 40, 110, 41, 40, 111, 41, 40, 112, 41, 40, 113, 41, 40, 114, 41,
  40, 115, 41, 40, 116, 41, 40, 117, 41, 40, 118, 41, 40, 119, 41, 40, 120,
  41, 40, 121, 41, 40, 122, 41, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75,
  76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 97, 98, 99,
  100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114,
  115, 116, 117, 118, 119, 120, 121, 122, 48, 8747, 8747, 8747, 8747, 58,
  58, 61, 61, 61, 61, 61, 61, 10973, 824, 106, 86, 11617, 27597, 40863,
  19968, 20008, 20022, 20031, 20057, 20101, 20108, 20128, 20154, 20799,
  20837, 20843, 20866, 20886, 20907, 20960, 20981, 20992, 21147, 21241,
  21269, 21274, 21304, 21313, 21340, 21353, 21378, 21430, 21448, 21475,
  22231, 22303, 22763, 22786, 22794, 22805, 22823, 22899, 23376, 23424,
  23544, 23567, 23586, 23608, 23662, 23665, 24027, 24037, 24049, 24062,
  24178, 24186, 24191, 24308, 24318, 24331, 24339, 24400, 24417, 24435,
  24515, 25096, 25142, 25163, 25903, 25908, 25991, 26007, 26020, 26041,
  26080, 26085, 26352, 26376, 26408, 27424, 27490, 27513, 27571, 27595,
  27604, 27611, 27663, 27668, 27700, 28779, 29226, 29238, 29243, 29247,
  29255, 29273, 29275, 29356, 29572, 29577, 29916, 29926, 29976, 29983,
  29992, 30000, 30091, 30098, 30326, 30333, 30382, 30399, 30446, 30683,
  30690, 30707, 31034, 31160, 31166, 31348, 31435, 31481, 31859, 31992,
  32566, 32593, 32650, 32701, 32769, 32780, 32786, 32819, 32895, 32905,
  33251, 33258, 33267, 33276, 33292, 33307, 33311, 33390, 33394, 33400,
  34381, 34411, 34880, 34892, 34915, 35198, 35211, 35282, 35328, 35895,
  35910, 35925, 35960, 35997, 36196, 36208, 36275, 36523, 36554, 36763,
  36784, 36789, 37009, 37193, 37318, 37324, 37329, 38263, 38272, 38428,
  38582, 38585, 38632, 38737, 38750, 38754, 38761, 38859, 38893, 38899,
  38913, 39080, 39131, 39135, 39318, 39321, 39340, 39592, 39640, 39647,
  39717, 39727, 39730, 39740, 39770, 40165, 40565, 40575, 40613, 40635,
  40643, 40653, 40657, 40697, 40701, 40718, 40723, 40736, 40763, 40778,
  40786, 40845, 40860, 40864, 32, 12306, 21313, 21316, 21317, 12363, 12441,
  12365, 12441, 12367, 12441, 12369, 12441, 12371, 12441, 12373, 12441,
  12375, 12441, 12377, 12441, 12379, 12441, 12381, 12441, 12383, 12441,
  12385, 12441, 12388, 12441, 12390, 12441, 12392, 12441, 12399, 12441,
  12399, 12442, 12402, 12441, 12402, 12442, 12405, 12441, 12405, 12442,
  12408, 12441, 12408, 12442, 12411, 12441, 12411, 12442, 12358, 12441, 32,
  12441, 32, 12442, 12445, 12441, 12424, 12426, 12459, 12441, 12461, 12441,
  12463, 12441, 12465, 12441, 12467, 12441, 12469, 12441, 12471, 12441,
  12473, 12441, 12475, 12441, 12477, 12441, 12479, 12441, 12481, 12441,
  12484, 12441, 12486, 12441, 12488, 12441, 12495, 12441, 12495, 12442,
  12498, 12441, 12498, 12442, 12501, 12441, 12501, 12442, 12504, 12441,
  12504, 12442, 12507, 12441, 12507, 12442, 12454, 12441, 12527, 12441,
  12528, 12441, 12529, 12441, 12530, 12441, 12541, 12441, 12467, 12488,
  4352, 4353, 4522, 4354, 4524, 4525, 4355, 4356, 4357, 4528, 4529, 4530,
  4531, 4532, 4533, 4378, 4358, 4359, 4360, 4385, 4361, 4362, 4363, 4364,
  4365, 4366, 4367, 4368, 4369, 4370, 4449, 4450, 4451, 4452, 4453, 4454,
  4455, 4456, 4457, 4458, 4459, 4460, 4461, 4462, 4463, 4464, 4465, 4466,
  4467, 4468, 4469, 4448, 4372, 4373, 4551, 4552, 4556, 4558, 4563, 4567,
  4569, 4380, 4573, 4575, 4381, 4382, 4384, 4386, 4387, 4391, 4393, 4395,
  4396, 4397, 4398, 4399, 4402, 4406, 4416, 4423, 4428, 4593, 4594, 4439,
  4440, 4441, 4484, 4485, 4488, 4497, 4498, 4500, 4510, 4513, 19968, 20108,
  19977, 22235, 19978, 20013, 19979, 30002, 20057, 19993, 19969, 22825,
  22320, 20154, 40, 4352, 41, 40, 4354, 41, 40, 4355, 41, 40, 4357, 41, 40,
  4358, 41, 40, 4359, 41, 40, 4361, 41, 40, 4363, 41, 40, 4364, 41, 40,
  4366, 41, 40, 4367, 41, 40, 4368, 41, 40, 4369, 41, 40, 4370, 41, 40,
  4352, 4449, 41, 40, 4354, 4449, 41, 40, 4355, 4449, 41, 40, 4357, 4449,
  41, 40, 4358, 4449, 41, 40, 4359, 4449, 41, 40, 4361, 4449, 41, 40, 4363,
  4449, 41, 40, 4364, 4449, 41, 40, 4366, 4449, 41, 40, 4367, 4449, 41, 40,
  4368, 4449, 41, 40, 4369, 4449, 41, 40, 4370, 4449, 41, 40, 4364, 4462,
  41, 40, 4363, 4457, 4364, 4453, 4523, 41, 40, 4363, 4457, 4370, 4462, 41,
  40, 19968, 41, 40, 20108, 41, 40, 19977, 41, 40, 22235, 41, 40, 20116, 41,
  40, 20845, 41, 40, 19971, 41, 40, 20843, 41, 40, 20061, 41, 40, 21313, 41,
  40, 26376, 41, 40, 28779, 41, 40, 27700, 41, 40, 26408, 41, 40, 37329, 41,
  40, 22303, 41, 40, 26085, 41, 40, 26666, 41, 40, 26377, 41, 40, 31038, 41,
  40, 21517, 41, 40, 29305, 41, 40, 36001, 41, 40, 31069, 41, 40, 21172, 41,
  40, 20195, 41, 40, 21628, 41, 40, 23398, 41, 40, 30435, 41, 40, 20225, 41,
  40, 36039, 41, 40, 21332, 41, 40, 31085, 41, 40, 20241, 41, 40, 33258, 41,
  40, 33267, 41, 21839, 24188, 25991, 31631, 80, 84, 69, 50, 49, 50, 50, 50,
  51, 50, 52, 50, 53, 50, 54, 50, 55, 50, 56, 50, 57, 51, 48, 51, 49, 51,
  50, 51, 51, 51, 52, 51, 53, 4352, 4354, 4355, 4357, 4358, 4359, 4361,
  4363, 4364, 4366, 4367, 4368, 4369, 4370, 4352, 4449, 4354, 4449, 4355,
  4449, 4357, 4449, 4358, 4449, 4359, 4449, 4361, 4449, 4363, 4449, 4364,
  4449, 4366, 4449, 4367, 4449, 4368, 4449, 4369, 4449, 4370, 4449, 4366,
  4449, 4535, 4352, 4457, 4364, 4462, 4363, 4468, 4363, 4462, 19968, 20108,
  19977, 22235, 20116, 20845, 19971, 20843, 20061, 21313, 26376, 28779,
  27700, 26408, 37329, 22303, 26085, 26666, 26377, 31038, 21517, 29305,
  36001, 31069, 21172, 31192, 30007, 22899, 36969, 20778, 21360, 27880,
  38917, 20241, 20889, 27491, 19978, 20013, 19979, 24038, 21491, 21307,
  23447, 23398, 30435, 20225, 36039, 21332, 22812, 51, 54, 51, 55, 51, 56,
  51, 57, 52, 48, 52, 49, 52, 50, 52, 51, 52, 52, 52, 53, 52, 54, 52, 55,
  52, 56, 52, 57, 53, 48, 49, 26376, 50, 26376, 51, 26376, 52, 26376, 53,
  26376, 54, 26376, 55, 26376, 56, 26376, 57, 26376, 49, 48, 26376, 49, 49,
  26376, 49, 50, 26376, 72, 103, 101, 114, 103, 101, 86, 76, 84, 68, 12450,
  12452, 12454, 12456, 12458, 12459, 12461, 12463, 12465, 12467, 12469,
  12471, 12473, 12475, 12477, 12479, 12481, 12484, 12486, 12488, 12490,
  12491, 12492, 12493, 12494, 12495, 12498, 12501, 12504, 12507, 12510,
  12511, 12512, 12513, 12514, 12516, 12518, 12520, 12521, 12522, 12523,
  12524, 12525, 12527, 12528, 12529, 12530, 20196, 21644, 12450, 12495,
  12442, 12540, 12488, 12450, 12523, 12501, 12449, 12450, 12531, 12504,
  12442, 12450, 12450, 12540, 12523, 12452, 12491, 12531, 12463, 12441,
  12452, 12531, 12481, 12454, 12457, 12531, 12456, 12473, 12463, 12540,
  12488, 12441, 12456, 12540, 12459, 12540, 12458, 12531, 12473, 12458,
  12540, 12512, 12459, 12452, 12522, 12459, 12521, 12483, 12488, 12459,
  12525, 12522, 12540, 12459, 12441, 12525, 12531, 12459, 12441, 12531,
  12510, 12461, 12441, 12459, 12441, 12461, 12441, 12491, 12540, 12461,
  12517, 12522, 12540, 12461, 12441, 12523, 12479, 12441, 12540, 12461,
  12525, 12461, 12525, 12463, 12441, 12521, 12512, 12461, 12525, 12513,
  12540, 12488, 12523, 12461, 12525, 12527, 12483, 12488, 12463, 12441,
  12521, 12512, 12463, 12441, 12521, 12512, 12488, 12531, 12463, 12523,
  12475, 12441, 12452, 12525, 12463, 12525, 12540, 12493, 12465, 12540,
  12473, 12467, 12523, 12490, 12467, 12540, 12507, 12442, 12469, 12452,
  12463, 12523, 12469, 12531, 12481, 12540, 12512, 12471, 12522, 12531,
  12463, 12441, 12475, 12531, 12481, 12475, 12531, 12488, 12479, 12441,
  12540, 12473, 12486, 12441, 12471, 12488, 12441, 12523, 12488, 12531,
  12490, 12494, 12494, 12483, 12488, 12495, 12452, 12484, 12495, 12442,
  12540, 12475, 12531, 12488, 12495, 12442, 12540, 12484, 12495, 12441,
  12540, 12524, 12523, 12498, 12442, 12450, 12473, 12488, 12523, 12498,
  12442, 12463, 12523, 12498, 12442, 12467, 12498, 12441, 12523, 12501,
  12449, 12521, 12483, 12488, 12441, 12501, 12451, 12540, 12488, 12501,
  12441, 12483, 12471, 12455, 12523, 12501, 12521, 12531, 12504, 12463,
  12479, 12540, 12523, 12504, 12442, 12477, 12504, 12442, 12491, 12498,
  12504, 12523, 12484, 12504, 12442, 12531, 12473, 12504, 12442, 12540,
  12471, 12441, 12504, 12441, 12540, 12479, 12507, 12442, 12452, 12531,
  12488, 12507, 12441, 12523, 12488, 12507, 12531, 12507, 12442, 12531,
  12488, 12441, 12507, 12540, 12523, 12507, 12540, 12531, 12510, 12452,
  12463, 12525, 12510, 12452, 12523, 12510, 12483, 12495, 12510, 12523,
  12463, 12510, 12531, 12471, 12519, 12531, 12511, 12463, 12525, 12531,
  12511, 12522, 12511, 12522, 12495, 12441, 12540, 12523, 12513, 12459,
  12441, 12513, 12459, 12441, 12488, 12531, 12513, 12540, 12488, 12523,
  12516, 12540, 12488, 12441, 12516, 12540, 12523, 12518, 12450, 12531,
  12522, 12483, 12488, 12523, 12522, 12521, 12523, 12498, 12442, 12540,
  12523, 12540, 12501, 12441, 12523, 12524, 12512, 12524, 12531, 12488,
  12465, 12441, 12531, 12527, 12483, 12488, 48, 28857, 49, 28857, 50, 28857,
  51, 28857, 52, 28857, 53, 28857, 54, 28857, 55, 28857, 56, 28857, 57,
  28857, 49, 48, 28857, 49, 49, 28857, 49, 50, 28857, 49, 51, 28857, 49, 52,
  28857, 49, 53, 28857, 49, 54, 28857, 49, 55, 28857, 49, 56, 28857, 49, 57,
  28857, 50, 48, 28857, 50, 49, 28857, 50, 50, 28857, 50, 51, 28857, 50, 52,
  28857, 104, 80, 97, 100, 97, 65, 85, 98, 97, 114, 111, 86, 112, 99, 100,
  109, 100, 109, 50, 100, 109, 51, 73, 85, 24179, 25104, 26157, 21644,
  22823, 27491, 26126, 27835, 26666, 24335, 20250, 31038, 112, 65, 110, 65,
  956, 65, 109, 65, 107, 65, 75, 66, 77, 66, 71, 66, 99, 97, 108, 107, 99,
  97, 108, 112, 70, 110, 70, 956, 70, 956, 103, 109, 103, 107, 103, 72, 122,
  107, 72, 122, 77, 72, 122, 71, 72, 122, 84, 72, 122, 956, 108, 109, 108,
  100, 108, 107, 108, 102, 109, 110, 109, 956, 109, 109, 109, 99, 109, 107,
  109, 109, 109, 50, 99, 109, 50, 109, 50, 107, 109, 50, 109, 109, 51, 99,
  109, 51, 109, 51, 107, 109, 51, 109, 8725, 115, 109, 8725, 115, 50, 80,
  97, 107, 80, 97, 77, 80, 97, 71, 80, 97, 114, 97, 100, 114, 97, 100, 8725,
  115, 114, 97, 100, 8725, 115, 50, 112, 115, 110, 115, 956, 115, 109, 115,
  112, 86, 110, 86, 956, 86, 109, 86, 107, 86, 77, 86, 112, 87, 110, 87,
  956, 87, 109, 87, 107, 87, 77, 87, 107, 937, 77, 937, 97, 46, 109, 46, 66,
  113, 99, 99, 99, 100, 67, 8725, 107, 103, 67, 111, 46, 100, 66, 71, 121,
  104, 97, 72, 80, 105, 110, 75, 75, 75, 77, 107, 116, 108, 109, 108, 110,
  108, 111, 103, 108, 120, 109, 98, 109, 105, 108, 109, 111, 108, 80, 72,
  112, 46, 109, 46, 80, 80, 77, 80, 82, 115, 114, 83, 118, 87, 98, 86, 8725,
  109, 65, 8725, 109, 49, 26085, 50, 26085, 51, 26085, 52, 26085, 53, 26085,
  54, 26085, 55, 26085, 56, 26085, 57, 26085, 49, 48, 26085, 49, 49, 26085,
  49, 50, 26085, 49, 51, 26085, 49, 52, 26085, 49, 53, 26085, 49, 54, 26085,
  49, 55, 26085, 49, 56, 26085, 49, 57, 26085, 50, 48, 26085, 50, 49, 26085,
  50, 50, 26085, 50, 51, 26085, 50, 52, 26085, 50, 53, 26085, 50, 54, 26085,
  50, 55, 26085, 50, 56, 26085, 50, 57, 26085, 51, 48, 26085, 51, 49, 26085,
  103, 97, 108, 1098, 1100, 42863, 67, 70, 81, 294, 339, 42791, 43831, 619,
  43858, 653, 35912, 26356, 36554, 36040, 28369, 20018, 21477, 40860, 40860,
  22865, 37329, 21895, 22856, 25078, 30313, 32645, 34367, 34746, 35064,
  37007, 27138, 27931, 28889, 29662, 33853, 37226, 39409, 20098, 21365,
  27396, 29211, 34349, 40478, 23888, 28651, 34253, 35172, 25289, 33240,
  34847, 24266, 26391, 28010, 29436, 37070, 20358, 20919, 21214, 25796,
  27347, 29200, 30439, 32769, 34310, 34396, 36335, 38706, 39791, 40442,
  30860, 31103, 32160, 33737, 37636, 40575, 35542, 22751, 24324, 31840,
  32894, 29282, 30922, 36034, 38647, 22744, 23650, 27155, 28122, 28431,
  32047, 32311, 38475, 21202, 32907, 20956, 20940, 31260, 32190, 33777,
  38517, 35712, 25295, 27138, 35582, 20025, 23527, 24594, 29575, 30064,
  21271, 30971, 20415, 24489, 19981, 27852, 25976, 32034, 21443, 22622,
  30465, 33865, 35498, 27578, 36784, 27784, 25342, 33509, 25504, 30053,
  20142, 20841, 20937, 26753, 31975, 33391, 35538, 37327, 21237, 21570,
  22899, 24300, 26053, 28670, 31018, 38317, 39530, 40599, 40654, 21147,
  26310, 27511, 36706, 24180, 24976, 25088, 25754, 28451, 29001, 29833,
  31178, 32244, 32879, 36646, 34030, 36899, 37706, 21015, 21155, 21693,
  28872, 35010, 35498, 24265, 24565, 25467, 27566, 31806, 29557, 20196,
  22265, 23527, 23994, 24604, 29618, 29801, 32666, 32838, 37428, 38646,
  38728, 38936, 20363, 31150, 37300, 38584, 24801, 20102, 20698, 23534,
  23615, 26009, 27138, 29134, 30274, 34044, 36988, 40845, 26248, 38446,
  21129, 26491, 26611, 27969, 28316, 29705, 30041, 30827, 32016, 39006,
  20845, 25134, 38520, 20523, 23833, 28138, 36650, 24459, 24900, 26647,
  29575, 38534, 21033, 21519, 23653, 26131, 26446, 26792, 27877, 29702,
  30178, 32633, 35023, 35041, 37324, 38626, 21311, 28346, 21533, 29136,
  29848, 34298, 38563, 40023, 40607, 26519, 28107, 33256, 31435, 31520,
  31890, 29376, 28825, 35672, 20160, 33590, 21050, 20999, 24230, 25299,
  31958, 23429, 27934, 26292, 36667, 34892, 38477, 35211, 24275, 20800,
  21952, 22618, 26228, 20958, 29482, 30410, 31036, 31070, 31077, 31119,
  38742, 31934, 32701, 34322, 35576, 36920, 37117, 39151, 39164, 39208,
  40372, 37086, 38583, 20398, 20711, 20813, 21193, 21220, 21329, 21917,
  22022, 22120, 22592, 22696, 23652, 23662, 24724, 24936, 24974, 25074,
  25935, 26082, 26257, 26757, 28023, 28186, 28450, 29038, 29227, 29730,
  30865, 31038, 31049, 31048, 31056, 31062, 31069, 31117, 31118, 31296,
  31361, 31680, 32244, 32265, 32321, 32626, 32773, 33261, 33401, 33401,
  33879, 35088, 35222, 35585, 35641, 36051, 36104, 36790, 36920, 38627,
  38911, 38971, 24693, 148206, 33304, 20006, 20917, 20840, 20352, 20805,
  20864, 21191, 21242, 21917, 21845, 21913, 21986, 22618, 22707, 22852,
  22868, 23138, 23336, 24274, 24281, 24425, 24493, 24792, 24910, 24840,
  24974, 24928, 25074, 25140, 25540, 25628, 25682, 25942, 26228, 26391,
  26395, 26454, 27513, 27578, 27969, 28379, 28363, 28450, 28702, 29038,
  30631, 29237, 29359, 29482, 29809, 29958, 30011, 30237, 30239, 30410,
  30427, 30452, 30538, 30528, 30924, 31409, 31680, 31867, 32091, 32244,
  32574, 32773, 33618, 33775, 34681, 35137, 35206, 35222, 35519, 35576,
  35531, 35585, 35582, 35565, 35641, 35722, 36104, 36664, 36978, 37273,
  37494, 38524, 38627, 38742, 38875, 38911, 38923, 38971, 39698, 40860,
  141386, 141380, 144341, 15261, 16408, 16441, 152137, 154832, 163539,
  40771, 40846, 102, 102, 102, 105, 102, 108, 102, 102, 105, 102, 102, 108,
  115, 116, 115, 116, 1396, 1398, 1396, 1381, 1396, 1387, 1406, 1398, 1396,
  1389, 1497, 1460, 1522, 1463, 1506, 1488, 1491, 1492, 1499, 1500, 1501,
  1512, 1514, 43, 1513, 1473, 1513, 1474, 1513, 1468, 1473, 1513, 1468,
  1474, 1488, 1463, 1488, 1464, 1488, 1468, 1489, 1468, 1490, 1468, 1491,
  1468, 1492, 1468, 1493, 1468, 1494, 1468, 1496, 1468, 1497, 1468, 1498,
  1468, 1499, 1468, 1500, 1468, 1502, 1468, 1504, 1468, 1505, 1468, 1507,
  1468, 1508, 1468, 1510, 1468, 1511, 1468, 1512, 1468, 1513, 1468, 1514,
  1468, 1493, 1465, 1489, 1471, 1499, 1471, 1508, 1471, 1488, 1500, 1649,
  1649, 1659, 1659, 1659, 1659, 1662, 1662, 1662, 1662, 1664, 1664, 1664,
  1664, 1658, 1658, 1658, 1658, 1663, 1663, 1663, 1663, 1657, 1657, 1657,
  1657, 1700, 1700, 1700, 1700, 1702, 1702, 1702, 1702, 1668, 1668, 1668,
  1668, 1667, 1667, 1667, 1667, 1670, 1670, 1670, 1670, 1671, 1671, 1671,
  1671, 1677, 1677, 1676, 1676, 1678, 1678, 1672, 1672, 1688, 1688, 1681,
  1681, 1705, 1705, 1705, 1705, 1711, 1711, 1711, 1711, 1715, 1715, 1715,
  1715, 1713, 1713, 1713, 1713, 1722, 1722, 1723, 1723, 1723, 1723, 1749,
  1620, 1749, 1620, 1729, 1729, 1729, 1729, 1726, 1726, 1726, 1726, 1746,
  1746, 1746, 1620, 1746, 1620, 1709, 1709, 1709, 1709, 1735, 1735, 1734,
  1734, 1736, 1736, 1735, 1652, 1739, 1739, 1733, 1733, 1737, 1737, 1744,
  1744, 1744, 1744, 1609, 1609, 1610, 1620, 1575, 1610, 1620, 1575, 1610,
  1620, 1749, 1610, 1620, 1749, 1610, 1620, 1608, 1610, 1620, 1608, 1610,
  1620, 1735, 1610, 1620, 1735, 1610, 1620, 1734, 1610, 1620, 1734, 1610,
  1620, 1736, 1610, 1620, 1736, 1610, 1620, 1744, 1610, 1620, 1744, 1610,
  1620, 1744, 1610, 1620, 1609, 1610, 1620, 1609, 1610, 1620, 1609, 1740,
  1740, 1740, 1740, 1610, 1620, 1580, 1610, 1620, 1581, 1610, 1620, 1605,
  1610, 1620, 1609, 1610, 1620, 1610, 1576, 1580, 1576, 1581, 1576, 1582,
  1576, 1605, 1576, 1609, 1576, 1610, 1578, 1580, 1578, 1581, 1578, 1582,
  1578, 1605, 1578, 1609, 1578, 1610, 1579, 1580, 1579, 1605, 1579, 1609,
  1579, 1610, 1580, 1581, 1580, 1605, 1581, 1580, 1581, 1605, 1582, 1580,
  1582, 1581, 1582, 1605, 1587, 1580, 1587, 1581, 1587, 1582, 1587, 1605,
  1589, 1581, 1589, 1605, 1590, 1580, 1590, 1581, 1590, 1582, 1590, 1605,
  1591, 1581, 1591, 1605, 1592, 1605, 1593, 1580, 1593, 1605, 1594, 1580,
  1594, 1605, 1601, 1580, 1601, 1581, 1601, 1582, 1601, 1605, 1601, 1609,
  1601, 1610, 1602, 1581, 1602, 1605, 1602, 1609, 1602, 1610, 1603, 1575,
  1603, 1580, 1603, 1581, 1603, 1582, 1603, 1604, 1603, 1605, 1603, 1609,
  1603, 1610, 1604, 1580, 1604, 1581, 1604, 1582, 1604, 1605, 1604, 1609,
  1604, 1610, 1605, 1580, 1605, 1581, 1605, 1582, 1605, 1605, 1605, 1609,
  1605, 1610, 1606, 1580, 1606, 1581, 1606, 1582, 1606, 1605, 1606, 1609,
  1606, 1610, 1607, 1580, 1607, 1605, 1607, 1609, 1607, 1610, 1610, 1580,
  1610, 1581, 1610, 1582, 1610, 1605, 1610, 1609, 1610, 1610, 1584, 1648,
  1585, 1648, 1609, 1648, 32, 1612, 1617, 32, 1613, 1617, 32, 1614, 1617,
  32, 1615, 1617, 32, 1616, 1617, 32, 1617, 1648, 1610, 1620, 1585, 1610,
  1620, 1586, 1610, 1620, 1605, 1610, 1620, 1606, 1610, 1620, 1609, 1610,
  1620, 1610, 1576, 1585, 1576, 1586, 1576, 1605, 1576, 1606, 1576, 1609,
  1576, 1610, 1578, 1585, 1578, 1586, 1578, 1605, 1578, 1606, 1578, 1609,
  1578, 1610, 1579, 1585, 1579, 1586, 1579, 1605, 1579, 1606, 1579, 1609,
  1579, 1610, 1601, 1609, 1601, 1610, 1602, 1609, 1602, 1610, 1603, 1575,
  1603, 1604, 1603, 1605, 1603, 1609, 1603, 1610, 1604, 1605, 1604, 1609,
  1604, 1610, 1605, 1575, 1605, 1605, 1606, 1585, 1606, 1586, 1606, 1605,
  1606, 1606, 1606, 1609, 1606, 1610, 1609, 1648, 1610, 1585, 1610, 1586,
  1610, 1605, 1610, 1606, 1610, 1609, 1610, 1610, 1610, 1620, 1580, 1610,
  1620, 1581, 1610, 1620, 1582, 1610, 1620, 1605, 1610, 1620, 1607, 1576,
  1580, 1576, 1581, 1576, 1582, 1576, 1605, 1576, 1607, 1578, 1580, 1578,
  1581, 1578, 1582, 1578, 1605, 1578, 1607, 1579, 1605, 1580, 1581, 1580,
  1605, 1581, 1580, 1581, 1605, 1582, 1580, 1582, 1605, 1587, 1580, 1587,
  1581, 1587, 1582, 1587, 1605, 1589, 1581, 1589, 1582, 1589, 1605, 1590,
  1580, 1590, 1581, 1590, 1582, 1590, 1605, 1591, 1581, 1592, 1605, 1593,
  1580, 1593, 1605, 1594, 1580, 1594, 1605, 1601, 1580, 1601, 1581, 1601,
  1582, 1601, 1605, 1602, 1581, 1602, 1605, 1603, 1580, 1603, 1581, 1603,
  1582, 1603, 1604, 1603, 1605, 1604, 1580, 1604, 1581, 1604, 1582, 1604,
  1605, 1604, 1607, 1605, 1580, 1605, 1581, 1605, 1582, 1605, 1605, 1606,
  1580, 1606, 1581, 1606, 1582, 1606, 1605, 1606, 1607, 1607, 1580, 1607,
  1605, 1607, 1648, 1610, 1580, 1610, 1581, 1610, 1582, 1610, 1605, 1610,
  1607, 1610, 1620, 1605, 1610, 1620, 1607, 1576, 1605, 1576, 1607, 1578,
  1605, 1578, 1607, 1579, 1605, 1579, 1607, 1587, 1605, 1587, 1607, 1588,
  1605, 1588, 1607, 1603, 1604, 1603, 1605, 1604, 1605, 1606, 1605, 1606,
  1607, 1610, 1605, 1610, 1607, 1600, 1614, 1617, 1600, 1615, 1617, 1600,
  1616, 1617, 1591, 1609, 1591, 1610, 1593, 1609, 1593, 1610, 1594, 1609,
  1594, 1610, 1587, 1609, 1587, 1610, 1588, 1609, 1588, 1610, 1581, 1609,
  1581, 1610, 1580, 1609, 1580, 1610, 1582, 1609, 1582, 1610, 1589, 1609,
  1589, 1610, 1590, 1609, 1590, 1610, 1588, 1580, 1588, 1581, 1588, 1582,
  1588, 1605, 1588, 1585, 1587, 1585, 1589, 1585, 1590, 1585, 1591, 1609,
  1591, 1610, 1593, 1609, 1593, 1610, 1594, 1609, 1594, 1610, 1587, 1609,
  1587, 1610, 1588, 1609, 1588, 1610, 1581, 1609, 1581, 1610, 1580, 1609,
  1580, 1610, 1582, 1609, 1582, 1610, 1589, 1609, 1589, 1610, 1590, 1609,
  1590, 1610, 1588, 1580, 1588, 1581, 1588, 1582, 1588, 1605, 1588, 1585,
  1587, 1585, 1589, 1585, 1590, 1585, 1588, 1580, 1588, 1581, 1588, 1582,
  1588, 1605, 1587, 1607, 1588, 1607, 1591, 1605, 1587, 1580, 1587, 1581,
  1587, 1582, 1588, 1580, 1588, 1581, 1588, 1582, 1591, 1605, 1592, 1605,
  1575, 1611, 1575, 1611, 1578, 1580, 1605, 1578, 1581, 1580, 1578, 1581,
  1580, 1578, 1581, 1605, 1578, 1582, 1605, 1578, 1605, 1580, 1578, 1605,
  1581, 1578, 1605, 1582, 1580, 1605, 1581, 1580, 1605, 1581, 1581, 1605,
  1610, 1581, 1605, 1609, 1587, 1581, 1580, 1587, 1580, 1581, 1587, 1580,
  1609, 1587, 1605, 1581, 1587, 1605, 1581, 1587, 1605, 1580, 1587, 1605,
  1605, 1587, 1605, 1605, 1589, 1581, 1581, 1589, 1581, 1581, 1589, 1605,
  1605, 1588, 1581, 1605, 1588, 1581, 1605, 1588, 1580, 1610, 1588, 1605,
  1582, 1588, 1605, 1582, 1588, 1605, 1605, 1588, 1605, 1605, 1590, 1581,
  1609, 1590, 1582, 1605, 1590, 1582, 1605, 1591, 1605, 1581, 1591, 1605,
  1581, 1591, 1605, 1605, 1591, 1605, 1610, 1593, 1580, 1605, 1593, 1605,
  1605, 1593, 1605, 1605, 1593, 1605, 1609, 1594, 1605, 1605, 1594, 1605,
  1610, 1594, 1605, 1609, 1601, 1582, 1605, 1601, 1582, 1605, 1602, 1605,
  1581, 1602, 1605, 1605, 1604, 1581, 1605, 1604, 1581, 1610, 1604, 1581,
  1609, 1604, 1580, 1580, 1604, 1580, 1580, 1604, 1582, 1605, 1604, 1582,
  1605, 1604, 1605, 1581, 1604, 1605, 1581, 1605, 1581, 1580, 1605, 1581,
  1605, 1605, 1581, 1610, 1605, 1580, 1581, 1605, 1580, 1605, 1605, 1582,
  1580, 1605, 1582, 1605, 1605, 1580, 1582, 1607, 1605, 1580, 1607, 1605,
  1605, 1606, 1581, 1605, 1606, 1581, 1609, 1606, 1580, 1605, 1606, 1580,
  1605, 1606, 1580, 1609, 1606, 1605, 1610, 1606, 1605, 1609, 1610, 1605,
  1605, 1610, 1605, 1605, 1576, 1582, 1610, 1578, 1580, 1610, 1578, 1580,
  1609, 1578, 1582, 1610, 1578, 1582, 1609, 1578, 1605, 1610, 1578, 1605,
  1609, 1580, 1605, 1610, 1580, 1581, 1609, 1580, 1605, 1609, 1587, 1582,
  1609, 1589, 1581, 1610, 1588, 1581, 1610, 1590, 1581, 1610, 1604, 1580,
  1610, 1604, 1605, 1610, 1610, 1581, 1610, 1610, 1580, 1610, 1610, 1605,
  1610, 1605, 1605, 1610, 1602, 1605, 1610, 1606, 1581, 1610, 1602, 1605,
  1581, 1604, 1581, 1605, 1593, 1605, 1610, 1603, 1605, 1610, 1606, 1580,
  1581, 1605, 1582, 1610, 1604, 1580, 1605, 1603, 1605, 1605, 1604, 1580,
  1605, 1606, 1580, 1581, 1580, 1581, 1610, 1581, 1580, 1610, 1605, 1580,
  1610, 1601, 1605, 1610, 1576, 1581, 1610, 1603, 1605, 1605, 1593, 1580,
  1605, 1589, 1605, 1605, 1587, 1582, 1610, 1606, 1580, 1610, 1589, 1604,
  1746, 1602, 1604, 1746, 1575, 1604, 1604, 1607, 1575, 1603, 1576, 1585,
  1605, 1581, 1605, 1583, 1589, 1604, 1593, 1605, 1585, 1587, 1608, 1604,
  1593, 1604, 1610, 1607, 1608, 1587, 1604, 1605, 1589, 1604, 1609, 1589,
  1604, 1609, 32, 1575, 1604, 1604, 1607, 32, 1593, 1604, 1610, 1607, 32,
  1608, 1587, 1604, 1605, 1580, 1604, 32, 1580, 1604, 1575, 1604, 1607,
  1585, 1740, 1575, 1604, 44, 12289, 12290, 58, 59, 33, 63, 12310, 12311,
  46, 46, 46, 46, 46, 8212, 8211, 95, 95, 40, 41, 123, 125, 12308, 12309,
  12304, 12305, 12298, 12299, 12296, 12297, 12300, 12301, 12302, 12303, 91,
  93, 32, 773, 32, 773, 32, 773, 32, 773, 95, 95, 95, 44, 12289, 46, 59, 58,
  63, 33, 8212, 40, 41, 123, 125, 12308, 12309, 35, 38, 42, 43, 45, 60, 62,
  61, 92, 36, 37, 64, 32, 1611, 1600, 1611, 32, 1612, 32, 1613, 32, 1614,
  1600, 1614, 32, 1615, 1600, 1615, 32, 1616, 1600, 1616, 32, 1617, 1600,
  1617, 32, 1618, 1600, 1618, 1569, 1575, 1619, 1575, 1619, 1575, 1620,
  1575, 1620, 1608, 1620, 1608, 1620, 1575, 1621, 1575, 1621, 1610, 1620,
  1610, 1620, 1610, 1620, 1610, 1620, 1575, 1575, 1576, 1576, 1576, 1576,
  1577, 1577, 1578, 1578, 1578, 1578, 1579, 1579, 1579, 1579, 1580, 1580,
  1580, 1580, 1581, 1581, 1581, 1581, 1582, 1582, 1582, 1582, 1583, 1583,
  1584, 1584, 1585, 1585, 1586, 1586, 1587, 1587, 1587, 1587, 1588, 1588,
  1588, 1588, 1589, 1589, 1589, 1589, 1590, 1590, 1590, 1590, 1591, 1591,
  1591, 1591, 1592, 1592, 1592, 1592, 1593, 1593, 1593, 1593, 1594, 1594,
  1594, 1594, 1601, 1601, 1601, 1601, 1602, 1602, 1602, 1602, 1603, 1603,
  1603, 1603, 1604, 1604, 1604, 1604, 1605, 1605, 1605, 1605, 1606, 1606,
  1606, 1606, 1607, 1607, 1607, 1607, 1608, 1608, 1609, 1609, 1610, 1610,
  1610, 1610, 1604, 1575, 1619, 1604, 1575, 1619, 1604, 1575, 1620, 1604,
  1575, 1620, 1604, 1575, 1621, 1604, 1575, 1621, 1604, 1575, 1604, 1575,
  33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50,
  51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68,
  69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86,
  87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 103,
  104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118,
  119, 120, 121, 122, 123, 124, 125, 126, 10629, 10630, 12290, 12300, 12301,
  12289, 12539, 12530, 12449, 12451, 12453, 12455, 12457, 12515, 12517,
  12519, 12483, 12540, 12450, 12452, 12454, 12456, 12458, 12459, 12461,
  12463, 12465, 12467, 12469, 12471, 12473, 12475, 12477, 12479, 12481,
  12484, 12486, 12488, 12490, 12491, 12492, 12493, 12494, 12495, 12498,
  12501, 12504, 12507, 12510, 12511, 12512, 12513, 12514, 12516, 12518,
  12520, 12521, 12522, 12523, 12524, 12525, 12527, 12531, 12441, 12442,
  4448, 4352, 4353, 4522, 4354, 4524, 4525, 4355, 4356, 4357, 4528, 4529,
  4530, 4531, 4532, 4533, 4378, 4358, 4359, 4360, 4385, 4361, 4362, 4363,
  4364, 4365, 4366, 4367, 4368, 4369, 4370, 4449, 4450, 4451, 4452, 4453,
  4454, 4455, 4456, 4457, 4458, 4459, 4460, 4461, 4462, 4463, 4464, 4465,
  4466, 4467, 4468, 4469, 162, 163, 172, 32, 772, 166, 165, 8361, 9474,
  8592, 8593, 8594, 8595, 9632, 9675, 720, 721, 230, 665, 595, 675, 43878,
  677, 676, 598, 599, 7569, 600, 606, 681, 612, 610, 608, 667, 295, 668,
  615, 644, 682, 683, 620, 122628, 42894, 622, 122629, 654, 122630, 248,
  630, 631, 113, 634, 122632, 637, 638, 640, 680, 678, 43879, 679, 648,
  11377, 655, 673, 674, 664, 448, 449, 450, 122634, 122654, 69785, 69818,
  69787, 69818, 69797, 69818, 69937, 69927, 69938, 69927, 70471, 70462,
  70471, 70487, 70841, 70842, 70841, 70832, 70841, 70845, 71096, 71087,
  71097, 71087, 71989, 71984, 119127, 119141, 119128, 119141, 119128,
  119141, 119150, 119128, 119141, 119151, 119128, 119141, 119152, 119128,
  119141, 119153, 119128, 119141, 119154, 119225, 119141, 119226, 119141,
  119225, 119141, 119150, 119226, 119141, 119150, 119225, 119141, 119151,
  119226, 119141, 119151, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76,
  77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 97, 98, 99, 100,
  101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115,
  116, 117, 118, 119, 120, 121, 122, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74,
  75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 97, 98,
  99, 100, 101, 102, 103, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114,
  115, 116, 117, 118, 119, 120, 121, 122, 65, 66, 67, 68, 69, 70, 71, 72,
  73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90,
  97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111,
  112, 113, 114, 115, 116, 117, 118, 119, 120, 121, 122, 65, 67, 68, 71, 74,
  75, 78, 79, 80, 81, 83, 84, 85, 86, 87, 88, 89, 90, 97, 98, 99, 100, 102,
  104, 105, 106, 107, 108, 109, 110, 112, 113, 114, 115, 116, 117, 118, 119,
  120, 121, 122, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79,
  80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 97, 98, 99, 100, 101, 102,
  103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117,
  118, 119, 120, 121, 122, 65, 66, 68, 69, 70, 71, 74, 75, 76, 77, 78, 79,
  80, 81, 83, 84, 85, 86, 87, 88, 89, 97, 98, 99, 100, 101, 102, 103, 104,
  105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119,
  120, 121, 122, 65, 66, 68, 69, 70, 71, 73, 74, 75, 76, 77, 79, 83, 84, 85,
  86, 87, 88, 89, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108,
  109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120, 121, 122, 65,
  66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83,
  84, 85, 86, 87, 88, 89, 90, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106,
  107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120, 121,
  122, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81,
  82, 83, 84, 85, 86, 87, 88, 89, 90, 97, 98, 99, 100, 101, 102, 103, 104,
  105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119,
  120, 121, 122, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79,
  80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 97, 98, 99, 100, 101, 102,
  103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117,
  118, 119, 120, 121, 122, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76,
  77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 97, 98, 99, 100,
  101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115,
  116, 117, 118, 119, 120, 121, 122, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74,
  75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 97, 98,
  99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113,
  114, 115, 116, 117, 118, 119, 120, 121, 122, 65, 66, 67, 68, 69, 70, 71,
  72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89,
  90, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110,
  111, 112, 113, 114, 115, 116, 117, 118, 119, 120, 121, 122, 305, 567, 913,
  914, 915, 916, 917, 918, 919, 920, 921, 922, 923, 924, 925, 926, 927, 928,
  929, 920, 931, 932, 933, 934, 935, 936, 937, 8711, 945, 946, 947, 948,
  949, 950, 951, 952, 953, 954, 955, 956, 957, 958, 959, 960, 961, 962, 963,
  964, 965, 966, 967, 968, 969, 8706, 949, 952, 954, 966, 961, 960, 913,
  914, 915, 916, 917, 918, 919, 920, 921, 922, 923, 924, 925, 926, 927, 928,
  929, 920, 931, 932, 933, 934, 935, 936, 937, 8711, 945, 946, 947, 948,
  949, 950, 951, 952, 953, 954, 955, 956, 957, 958, 959, 960, 961, 962, 963,
  964, 965, 966, 967, 968, 969, 8706, 949, 952, 954, 966, 961, 960, 913,
  914, 915, 916, 917, 918, 919, 920, 921, 922, 923, 924, 925, 926, 927, 928,
  929, 920, 931, 932, 933, 934, 935, 936, 937, 8711, 945, 946, 947, 948,
  949, 950, 951, 952, 953, 954, 955, 956, 957, 958, 959, 960, 961, 962, 963,
  964, 965, 966, 967, 968, 969, 8706, 949, 952, 954, 966, 961, 960, 913,
  914, 915, 916, 917, 918, 919, 920, 921, 922, 923, 924, 925, 926, 927, 928,
  929, 920, 931, 932, 933, 934, 935, 936, 937, 8711, 945, 946, 947, 948,
  949, 950, 951, 952, 953, 954, 955, 956, 957, 958, 959, 960, 961, 962, 963,
  964, 965, 966, 967, 968, 969, 8706, 949, 952, 954, 966, 961, 960, 913,
  914, 915, 916, 917, 918, 919, 920, 921, 922, 923, 924, 925, 926, 927, 928,
  929, 920, 931, 932, 933, 934, 935, 936, 937, 8711, 945, 946, 947, 948,
  949, 950, 951, 952, 953, 954, 955, 956, 957, 958, 959, 960, 961, 962, 963,
  964, 965, 966, 967, 968, 969, 8706, 949, 952, 954, 966, 961, 960, 988,
  989, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 48, 49, 50, 51, 52, 53, 54,
  55, 56, 57, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 48, 49, 50, 51, 52,
  53, 54, 55, 56, 57, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 1072, 1073,
  1074, 1075, 1076, 1077, 1078, 1079, 1080, 1082, 1083, 1084, 1086, 1087,
  1088, 1089, 1090, 1091, 1092, 1093, 1094, 1095, 1096, 1099, 1101, 1102,
  42633, 1241, 1110, 1112, 1257, 1199, 1231, 1072, 1073, 1074, 1075, 1076,
  1077, 1078, 1079, 1080, 1082, 1083, 1086, 1087, 1089, 1091, 1092, 1093,
  1094, 1095, 1096, 1098, 1099, 1169, 1110, 1109, 1119, 1195, 42577, 1201,
  1575, 1576, 1580, 1583, 1608, 1586, 1581, 1591, 1610, 1603, 1604, 1605,
  1606, 1587, 1593, 1601, 1589, 1602, 1585, 1588, 1578, 1579, 1582, 1584,
  1590, 1592, 1594, 1646, 1722, 1697, 1647, 1576, 1580, 1607, 1581, 1610,
  1603, 1604, 1605, 1606, 1587, 1593, 1601, 1589, 1602, 1588, 1578, 1579,
  1582, 1590, 1594, 1580, 1581, 1610, 1604, 1606, 1587, 1593, 1589, 1602,
  1588, 1582, 1590, 1594, 1722, 1647, 1576, 1580, 1607, 1581, 1591, 1610,
  1603, 1605, 1606, 1587, 1593, 1601, 1589, 1602, 1588, 1578, 1579, 1582,
  1590, 1592, 1594, 1646, 1697, 1575, 1576, 1580, 1583, 1607, 1608, 1586,
  1581, 1591, 1610, 1604, 1605, 1606, 1587, 1593, 1601, 1589, 1602, 1585,
  1588, 1578, 1579, 1582, 1584, 1590, 1592, 1594, 1576, 1580, 1583, 1608,
  1586, 1581, 1591, 1610, 1604, 1605, 1606, 1587, 1593, 1601, 1589, 1602,
  1585, 1588, 1578, 1579, 1582, 1584, 1590, 1592, 1594, 48, 46, 48, 44, 49,
  44, 50, 44, 51, 44, 52, 44, 53, 44, 54, 44, 55, 44, 56, 44, 57, 44, 40,
  65, 41, 40, 66, 41, 40, 67, 41, 40, 68, 41, 40, 69, 41, 40, 70, 41, 40,
  71, 41, 40, 72, 41, 40, 73, 41, 40, 74, 41, 40, 75, 41, 40, 76, 41, 40,
  77, 41, 40, 78, 41, 40, 79, 41, 40, 80, 41, 40, 81, 41, 40, 82, 41, 40,
  83, 41, 40, 84, 41, 40, 85, 41, 40, 86, 41, 40, 87, 41, 40, 88, 41, 40,
  89, 41, 40, 90, 41, 12308, 83, 12309, 67, 82, 67, 68, 87, 90, 65, 66, 67,
  68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85,
  86, 87, 88, 89, 90, 72, 86, 77, 86, 83, 68, 83, 83, 80, 80, 86, 87, 67,
  77, 67, 77, 68, 77, 82, 68, 74, 12411, 12363, 12467, 12467, 12469, 25163,
  23383, 21452, 12486, 12441, 20108, 22810, 35299, 22825, 20132, 26144,
  28961, 26009, 21069, 24460, 20877, 26032, 21021, 32066, 29983, 36009,
  22768, 21561, 28436, 25237, 25429, 19968, 19977, 36938, 24038, 20013,
  21491, 25351, 36208, 25171, 31105, 31354, 21512, 28288, 26377, 26376,
  30003, 21106, 21942, 37197, 12308, 26412, 12309, 12308, 19977, 12309,
  12308, 20108, 12309, 12308, 23433, 12309, 12308, 28857, 12309, 12308,
  25171, 12309, 12308, 30423, 12309, 12308, 21213, 12309, 12308, 25943,
  12309, 24471, 21487, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 20029, 20024,
  20033, 131362, 20320, 20398, 20411, 20482, 20602, 20633, 20711, 20687,
  13470, 132666, 20813, 20820, 20836, 20855, 132380, 13497, 20839, 20877,
  132427, 20887, 20900, 20172, 20908, 20917, 168415, 20981, 20995, 13535,
  21051, 21062, 21106, 21111, 13589, 21191, 21193, 21220, 21242, 21253,
  21254, 21271, 21321, 21329, 21338, 21363, 21373, 21375, 21375, 21375,
  133676, 28784, 21450, 21471, 133987, 21483, 21489, 21510, 21662, 21560,
  21576, 21608, 21666, 21750, 21776, 21843, 21859, 21892, 21892, 21913,
  21931, 21939, 21954, 22294, 22022, 22295, 22097, 22132, 20999, 22766,
  22478, 22516, 22541, 22411, 22578, 22577, 22700, 136420, 22770, 22775,
  22790, 22810, 22818, 22882, 136872, 136938, 23020, 23067, 23079, 23000,
  23142, 14062, 14076, 23304, 23358, 23358, 137672, 23491, 23512, 23527,
  23539, 138008, 23551, 23558, 24403, 23586, 14209, 23648, 23662, 23744,
  23693, 138724, 23875, 138726, 23918, 23915, 23932, 24033, 24034, 14383,
  24061, 24104, 24125, 24169, 14434, 139651, 14460, 24240, 24243, 24246,
  24266, 172946, 24318, 140081, 140081, 33281, 24354, 24354, 14535, 144056,
  156122, 24418, 24427, 14563, 24474, 24525, 24535, 24569, 24705, 14650,
  14620, 24724, 141012, 24775, 24904, 24908, 24910, 24908, 24954, 24974,
  25010, 24996, 25007, 25054, 25074, 25078, 25104, 25115, 25181, 25265,
  25300, 25424, 142092, 25405, 25340, 25448, 25475, 25572, 142321, 25634,
  25541, 25513, 14894, 25705, 25726, 25757, 25719, 14956, 25935, 25964,
  143370, 26083, 26360, 26185, 15129, 26257, 15112, 15076, 20882, 20885,
  26368, 26268, 32941, 17369, 26391, 26395, 26401, 26462, 26451, 144323,
  15177, 26618, 26501, 26706, 26757, 144493, 26766, 26655, 26900, 15261,
  26946, 27043, 27114, 27304, 145059, 27355, 15384, 27425, 145575, 27476,
  15438, 27506, 27551, 27578, 27579, 146061, 138507, 146170, 27726, 146620,
  27839, 27853, 27751, 27926, 27966, 28023, 27969, 28009, 28024, 28037,
  146718, 27956, 28207, 28270, 15667, 28363, 28359, 147153, 28153, 28526,
  147294, 147342, 28614, 28729, 28702, 28699, 15766, 28746, 28797, 28791,
  28845, 132389, 28997, 148067, 29084, 148395, 29224, 29237, 29264, 149000,
  29312, 29333, 149301, 149524, 29562, 29579, 16044, 29605, 16056, 16056,
  29767, 29788, 29809, 29829, 29898, 16155, 29988, 150582, 30014, 150674,
  30064, 139679, 30224, 151457, 151480, 151620, 16380, 16392, 30452, 151795,
  151794, 151833, 151859, 30494, 30495, 30495, 30538, 16441, 30603, 16454,
  16534, 152605, 30798, 30860, 30924, 16611, 153126, 31062, 153242, 153285,
  31119, 31211, 16687, 31296, 31306, 31311, 153980, 154279, 154279, 31470,
  16898, 154539, 31686, 31689, 16935, 154752, 31954, 17056, 31976, 31971,
  32000, 155526, 32099, 17153, 32199, 32258, 32325, 17204, 156200, 156231,
  17241, 156377, 32634, 156478, 32661, 32762, 32773, 156890, 156963, 32864,
  157096, 32880, 144223, 17365, 32946, 33027, 17419, 33086, 23221, 157607,
  157621, 144275, 144284, 33281, 33284, 36766, 17515, 33425, 33419, 33437,
  21171, 33457, 33459, 33469, 33510, 158524, 33509, 33565, 33635, 33709,
  33571, 33725, 33767, 33879, 33619, 33738, 33740, 33756, 158774, 159083,
  158933, 17707, 34033, 34035, 34070, 160714, 34148, 159532, 17757, 17761,
  159665, 159954, 17771, 34384, 34396, 34407, 34409, 34473, 34440, 34574,
  34530, 34681, 34600, 34667, 34694, 17879, 34785, 34817, 17913, 34912,
  34915, 161383, 35031, 35038, 17973, 35066, 13499, 161966, 162150, 18110,
  18119, 35488, 35565, 35722, 35925, 162984, 36011, 36033, 36123, 36215,
  163631, 133124, 36299, 36284, 36336, 133342, 36564, 36664, 165330, 165357,
  37012, 37105, 37137, 165678, 37147, 37432, 37591, 37592, 37500, 37881,
  37909, 166906, 38283, 18837, 38327, 167287, 18918, 38595, 23986, 38691,
  168261, 168474, 19054, 19062, 38880, 168970, 19122, 169110, 38923, 38923,
  38953, 169398, 39138, 19251, 39209, 39335, 39362, 39422, 19406, 170800,
  39698, 40000, 40189, 19662, 19693, 40295, 172238, 19704, 172293, 172558,
  172689, 40635, 19798, 40697, 40702, 40709, 40719, 40726, 40763, 173568,
};
static SA_UNUSED const uint32_t sa_cx_uni_ccc_entries[1844] = {
  768, 230, 769, 230, 770, 230, 771, 230, 772, 230, 773, 230, 774, 230, 775,
  230, 776, 230, 777, 230, 778, 230, 779, 230, 780, 230, 781, 230, 782, 230,
  783, 230, 784, 230, 785, 230, 786, 230, 787, 230, 788, 230, 789, 232, 790,
  220, 791, 220, 792, 220, 793, 220, 794, 232, 795, 216, 796, 220, 797, 220,
  798, 220, 799, 220, 800, 220, 801, 202, 802, 202, 803, 220, 804, 220, 805,
  220, 806, 220, 807, 202, 808, 202, 809, 220, 810, 220, 811, 220, 812, 220,
  813, 220, 814, 220, 815, 220, 816, 220, 817, 220, 818, 220, 819, 220, 820,
  1, 821, 1, 822, 1, 823, 1, 824, 1, 825, 220, 826, 220, 827, 220, 828, 220,
  829, 230, 830, 230, 831, 230, 832, 230, 833, 230, 834, 230, 835, 230, 836,
  230, 837, 240, 838, 230, 839, 220, 840, 220, 841, 220, 842, 230, 843, 230,
  844, 230, 845, 220, 846, 220, 848, 230, 849, 230, 850, 230, 851, 220, 852,
  220, 853, 220, 854, 220, 855, 230, 856, 232, 857, 220, 858, 220, 859, 230,
  860, 233, 861, 234, 862, 234, 863, 233, 864, 234, 865, 234, 866, 233, 867,
  230, 868, 230, 869, 230, 870, 230, 871, 230, 872, 230, 873, 230, 874, 230,
  875, 230, 876, 230, 877, 230, 878, 230, 879, 230, 1155, 230, 1156, 230,
  1157, 230, 1158, 230, 1159, 230, 1425, 220, 1426, 230, 1427, 230, 1428,
  230, 1429, 230, 1430, 220, 1431, 230, 1432, 230, 1433, 230, 1434, 222,
  1435, 220, 1436, 230, 1437, 230, 1438, 230, 1439, 230, 1440, 230, 1441,
  230, 1442, 220, 1443, 220, 1444, 220, 1445, 220, 1446, 220, 1447, 220,
  1448, 230, 1449, 230, 1450, 220, 1451, 230, 1452, 230, 1453, 222, 1454,
  228, 1455, 230, 1456, 10, 1457, 11, 1458, 12, 1459, 13, 1460, 14, 1461,
  15, 1462, 16, 1463, 17, 1464, 18, 1465, 19, 1466, 19, 1467, 20, 1468, 21,
  1469, 22, 1471, 23, 1473, 24, 1474, 25, 1476, 230, 1477, 220, 1479, 18,
  1552, 230, 1553, 230, 1554, 230, 1555, 230, 1556, 230, 1557, 230, 1558,
  230, 1559, 230, 1560, 30, 1561, 31, 1562, 32, 1611, 27, 1612, 28, 1613,
  29, 1614, 30, 1615, 31, 1616, 32, 1617, 33, 1618, 34, 1619, 230, 1620,
  230, 1621, 220, 1622, 220, 1623, 230, 1624, 230, 1625, 230, 1626, 230,
  1627, 230, 1628, 220, 1629, 230, 1630, 230, 1631, 220, 1648, 35, 1750,
  230, 1751, 230, 1752, 230, 1753, 230, 1754, 230, 1755, 230, 1756, 230,
  1759, 230, 1760, 230, 1761, 230, 1762, 230, 1763, 220, 1764, 230, 1767,
  230, 1768, 230, 1770, 220, 1771, 230, 1772, 230, 1773, 220, 1809, 36,
  1840, 230, 1841, 220, 1842, 230, 1843, 230, 1844, 220, 1845, 230, 1846,
  230, 1847, 220, 1848, 220, 1849, 220, 1850, 230, 1851, 220, 1852, 220,
  1853, 230, 1854, 220, 1855, 230, 1856, 230, 1857, 230, 1858, 220, 1859,
  230, 1860, 220, 1861, 230, 1862, 220, 1863, 230, 1864, 220, 1865, 230,
  1866, 230, 2027, 230, 2028, 230, 2029, 230, 2030, 230, 2031, 230, 2032,
  230, 2033, 230, 2034, 220, 2035, 230, 2045, 220, 2070, 230, 2071, 230,
  2072, 230, 2073, 230, 2075, 230, 2076, 230, 2077, 230, 2078, 230, 2079,
  230, 2080, 230, 2081, 230, 2082, 230, 2083, 230, 2085, 230, 2086, 230,
  2087, 230, 2089, 230, 2090, 230, 2091, 230, 2092, 230, 2093, 230, 2137,
  220, 2138, 220, 2139, 220, 2200, 230, 2201, 220, 2202, 220, 2203, 220,
  2204, 230, 2205, 230, 2206, 230, 2207, 230, 2250, 230, 2251, 230, 2252,
  230, 2253, 230, 2254, 230, 2255, 220, 2256, 220, 2257, 220, 2258, 220,
  2259, 220, 2260, 230, 2261, 230, 2262, 230, 2263, 230, 2264, 230, 2265,
  230, 2266, 230, 2267, 230, 2268, 230, 2269, 230, 2270, 230, 2271, 230,
  2272, 230, 2273, 230, 2275, 220, 2276, 230, 2277, 230, 2278, 220, 2279,
  230, 2280, 230, 2281, 220, 2282, 230, 2283, 230, 2284, 230, 2285, 220,
  2286, 220, 2287, 220, 2288, 27, 2289, 28, 2290, 29, 2291, 230, 2292, 230,
  2293, 230, 2294, 220, 2295, 230, 2296, 230, 2297, 220, 2298, 220, 2299,
  230, 2300, 230, 2301, 230, 2302, 230, 2303, 230, 2364, 7, 2381, 9, 2385,
  230, 2386, 220, 2387, 230, 2388, 230, 2492, 7, 2509, 9, 2558, 230, 2620,
  7, 2637, 9, 2748, 7, 2765, 9, 2876, 7, 2893, 9, 3021, 9, 3132, 7, 3149, 9,
  3157, 84, 3158, 91, 3260, 7, 3277, 9, 3387, 9, 3388, 9, 3405, 9, 3530, 9,
  3640, 103, 3641, 103, 3642, 9, 3656, 107, 3657, 107, 3658, 107, 3659, 107,
  3768, 118, 3769, 118, 3770, 9, 3784, 122, 3785, 122, 3786, 122, 3787, 122,
  3864, 220, 3865, 220, 3893, 220, 3895, 220, 3897, 216, 3953, 129, 3954,
  130, 3956, 132, 3962, 130, 3963, 130, 3964, 130, 3965, 130, 3968, 130,
  3970, 230, 3971, 230, 3972, 9, 3974, 230, 3975, 230, 4038, 220, 4151, 7,
  4153, 9, 4154, 9, 4237, 220, 4957, 230, 4958, 230, 4959, 230, 5908, 9,
  5909, 9, 5940, 9, 6098, 9, 6109, 230, 6313, 228, 6457, 222, 6458, 230,
  6459, 220, 6679, 230, 6680, 220, 6752, 9, 6773, 230, 6774, 230, 6775, 230,
  6776, 230, 6777, 230, 6778, 230, 6779, 230, 6780, 230, 6783, 220, 6832,
  230, 6833, 230, 6834, 230, 6835, 230, 6836, 230, 6837, 220, 6838, 220,
  6839, 220, 6840, 220, 6841, 220, 6842, 220, 6843, 230, 6844, 230, 6845,
  220, 6847, 220, 6848, 220, 6849, 230, 6850, 230, 6851, 220, 6852, 220,
  6853, 230, 6854, 230, 6855, 230, 6856, 230, 6857, 230, 6858, 220, 6859,
  230, 6860, 230, 6861, 230, 6862, 230, 6964, 7, 6980, 9, 7019, 230, 7020,
  220, 7021, 230, 7022, 230, 7023, 230, 7024, 230, 7025, 230, 7026, 230,
  7027, 230, 7082, 9, 7083, 9, 7142, 7, 7154, 9, 7155, 9, 7223, 7, 7376,
  230, 7377, 230, 7378, 230, 7380, 1, 7381, 220, 7382, 220, 7383, 220, 7384,
  220, 7385, 220, 7386, 230, 7387, 230, 7388, 220, 7389, 220, 7390, 220,
  7391, 220, 7392, 230, 7394, 1, 7395, 1, 7396, 1, 7397, 1, 7398, 1, 7399,
  1, 7400, 1, 7405, 220, 7412, 230, 7416, 230, 7417, 230, 7616, 230, 7617,
  230, 7618, 220, 7619, 230, 7620, 230, 7621, 230, 7622, 230, 7623, 230,
  7624, 230, 7625, 230, 7626, 220, 7627, 230, 7628, 230, 7629, 234, 7630,
  214, 7631, 220, 7632, 202, 7633, 230, 7634, 230, 7635, 230, 7636, 230,
  7637, 230, 7638, 230, 7639, 230, 7640, 230, 7641, 230, 7642, 230, 7643,
  230, 7644, 230, 7645, 230, 7646, 230, 7647, 230, 7648, 230, 7649, 230,
  7650, 230, 7651, 230, 7652, 230, 7653, 230, 7654, 230, 7655, 230, 7656,
  230, 7657, 230, 7658, 230, 7659, 230, 7660, 230, 7661, 230, 7662, 230,
  7663, 230, 7664, 230, 7665, 230, 7666, 230, 7667, 230, 7668, 230, 7669,
  230, 7670, 232, 7671, 228, 7672, 228, 7673, 220, 7674, 218, 7675, 230,
  7676, 233, 7677, 220, 7678, 230, 7679, 220, 8400, 230, 8401, 230, 8402, 1,
  8403, 1, 8404, 230, 8405, 230, 8406, 230, 8407, 230, 8408, 1, 8409, 1,
  8410, 1, 8411, 230, 8412, 230, 8417, 230, 8421, 1, 8422, 1, 8423, 230,
  8424, 220, 8425, 230, 8426, 1, 8427, 1, 8428, 220, 8429, 220, 8430, 220,
  8431, 220, 8432, 230, 11503, 230, 11504, 230, 11505, 230, 11647, 9, 11744,
  230, 11745, 230, 11746, 230, 11747, 230, 11748, 230, 11749, 230, 11750,
  230, 11751, 230, 11752, 230, 11753, 230, 11754, 230, 11755, 230, 11756,
  230, 11757, 230, 11758, 230, 11759, 230, 11760, 230, 11761, 230, 11762,
  230, 11763, 230, 11764, 230, 11765, 230, 11766, 230, 11767, 230, 11768,
  230, 11769, 230, 11770, 230, 11771, 230, 11772, 230, 11773, 230, 11774,
  230, 11775, 230, 12330, 218, 12331, 228, 12332, 232, 12333, 222, 12334,
  224, 12335, 224, 12441, 8, 12442, 8, 42607, 230, 42612, 230, 42613, 230,
  42614, 230, 42615, 230, 42616, 230, 42617, 230, 42618, 230, 42619, 230,
  42620, 230, 42621, 230, 42654, 230, 42655, 230, 42736, 230, 42737, 230,
  43014, 9, 43052, 9, 43204, 9, 43232, 230, 43233, 230, 43234, 230, 43235,
  230, 43236, 230, 43237, 230, 43238, 230, 43239, 230, 43240, 230, 43241,
  230, 43242, 230, 43243, 230, 43244, 230, 43245, 230, 43246, 230, 43247,
  230, 43248, 230, 43249, 230, 43307, 220, 43308, 220, 43309, 220, 43347, 9,
  43443, 7, 43456, 9, 43696, 230, 43698, 230, 43699, 230, 43700, 220, 43703,
  230, 43704, 230, 43710, 230, 43711, 230, 43713, 230, 43766, 9, 44013, 9,
  64286, 26, 65056, 230, 65057, 230, 65058, 230, 65059, 230, 65060, 230,
  65061, 230, 65062, 230, 65063, 220, 65064, 220, 65065, 220, 65066, 220,
  65067, 220, 65068, 220, 65069, 220, 65070, 230, 65071, 230, 66045, 220,
  66272, 220, 66422, 230, 66423, 230, 66424, 230, 66425, 230, 66426, 230,
  68109, 220, 68111, 230, 68152, 230, 68153, 1, 68154, 220, 68159, 9, 68325,
  230, 68326, 220, 68900, 230, 68901, 230, 68902, 230, 68903, 230, 69291,
  230, 69292, 230, 69373, 220, 69374, 220, 69375, 220, 69446, 220, 69447,
  220, 69448, 230, 69449, 230, 69450, 230, 69451, 220, 69452, 230, 69453,
  220, 69454, 220, 69455, 220, 69456, 220, 69506, 230, 69507, 220, 69508,
  230, 69509, 220, 69702, 9, 69744, 9, 69759, 9, 69817, 9, 69818, 7, 69888,
  230, 69889, 230, 69890, 230, 69939, 9, 69940, 9, 70003, 7, 70080, 9,
  70090, 7, 70197, 9, 70198, 7, 70377, 7, 70378, 9, 70459, 7, 70460, 7,
  70477, 9, 70502, 230, 70503, 230, 70504, 230, 70505, 230, 70506, 230,
  70507, 230, 70508, 230, 70512, 230, 70513, 230, 70514, 230, 70515, 230,
  70516, 230, 70722, 9, 70726, 7, 70750, 230, 70850, 9, 70851, 7, 71103, 9,
  71104, 7, 71231, 9, 71350, 9, 71351, 7, 71467, 9, 71737, 9, 71738, 7,
  71997, 9, 71998, 9, 72003, 7, 72160, 9, 72244, 9, 72263, 9, 72345, 9,
  72767, 9, 73026, 7, 73028, 9, 73029, 9, 73111, 9, 73537, 9, 73538, 9,
  92912, 1, 92913, 1, 92914, 1, 92915, 1, 92916, 1, 92976, 230, 92977, 230,
  92978, 230, 92979, 230, 92980, 230, 92981, 230, 92982, 230, 94192, 6,
  94193, 6, 113822, 1, 119141, 216, 119142, 216, 119143, 1, 119144, 1,
  119145, 1, 119149, 226, 119150, 216, 119151, 216, 119152, 216, 119153,
  216, 119154, 216, 119163, 220, 119164, 220, 119165, 220, 119166, 220,
  119167, 220, 119168, 220, 119169, 220, 119170, 220, 119173, 230, 119174,
  230, 119175, 230, 119176, 230, 119177, 230, 119178, 220, 119179, 220,
  119210, 230, 119211, 230, 119212, 230, 119213, 230, 119362, 230, 119363,
  230, 119364, 230, 122880, 230, 122881, 230, 122882, 230, 122883, 230,
  122884, 230, 122885, 230, 122886, 230, 122888, 230, 122889, 230, 122890,
  230, 122891, 230, 122892, 230, 122893, 230, 122894, 230, 122895, 230,
  122896, 230, 122897, 230, 122898, 230, 122899, 230, 122900, 230, 122901,
  230, 122902, 230, 122903, 230, 122904, 230, 122907, 230, 122908, 230,
  122909, 230, 122910, 230, 122911, 230, 122912, 230, 122913, 230, 122915,
  230, 122916, 230, 122918, 230, 122919, 230, 122920, 230, 122921, 230,
  122922, 230, 123023, 230, 123184, 230, 123185, 230, 123186, 230, 123187,
  230, 123188, 230, 123189, 230, 123190, 230, 123566, 230, 123628, 230,
  123629, 230, 123630, 230, 123631, 230, 124140, 232, 124141, 232, 124142,
  220, 124143, 230, 125136, 220, 125137, 220, 125138, 220, 125139, 220,
  125140, 220, 125141, 220, 125142, 220, 125252, 230, 125253, 230, 125254,
  230, 125255, 230, 125256, 230, 125257, 230, 125258, 7,
};
static SA_UNUSED const uint32_t sa_cx_uni_compose_entries[2823] = {
  60, 824, 8814, 61, 824, 8800, 62, 824, 8815, 65, 768, 192, 65, 769, 193,
  65, 770, 194, 65, 771, 195, 65, 772, 256, 65, 774, 258, 65, 775, 550, 65,
  776, 196, 65, 777, 7842, 65, 778, 197, 65, 780, 461, 65, 783, 512, 65,
  785, 514, 65, 803, 7840, 65, 805, 7680, 65, 808, 260, 66, 775, 7682, 66,
  803, 7684, 66, 817, 7686, 67, 769, 262, 67, 770, 264, 67, 775, 266, 67,
  780, 268, 67, 807, 199, 68, 775, 7690, 68, 780, 270, 68, 803, 7692, 68,
  807, 7696, 68, 813, 7698, 68, 817, 7694, 69, 768, 200, 69, 769, 201, 69,
  770, 202, 69, 771, 7868, 69, 772, 274, 69, 774, 276, 69, 775, 278, 69,
  776, 203, 69, 777, 7866, 69, 780, 282, 69, 783, 516, 69, 785, 518, 69,
  803, 7864, 69, 807, 552, 69, 808, 280, 69, 813, 7704, 69, 816, 7706, 70,
  775, 7710, 71, 769, 500, 71, 770, 284, 71, 772, 7712, 71, 774, 286, 71,
  775, 288, 71, 780, 486, 71, 807, 290, 72, 770, 292, 72, 775, 7714, 72,
  776, 7718, 72, 780, 542, 72, 803, 7716, 72, 807, 7720, 72, 814, 7722, 73,
  768, 204, 73, 769, 205, 73, 770, 206, 73, 771, 296, 73, 772, 298, 73, 774,
  300, 73, 775, 304, 73, 776, 207, 73, 777, 7880, 73, 780, 463, 73, 783,
  520, 73, 785, 522, 73, 803, 7882, 73, 808, 302, 73, 816, 7724, 74, 770,
  308, 75, 769, 7728, 75, 780, 488, 75, 803, 7730, 75, 807, 310, 75, 817,
  7732, 76, 769, 313, 76, 780, 317, 76, 803, 7734, 76, 807, 315, 76, 813,
  7740, 76, 817, 7738, 77, 769, 7742, 77, 775, 7744, 77, 803, 7746, 78, 768,
  504, 78, 769, 323, 78, 771, 209, 78, 775, 7748, 78, 780, 327, 78, 803,
  7750, 78, 807, 325, 78, 813, 7754, 78, 817, 7752, 79, 768, 210, 79, 769,
  211, 79, 770, 212, 79, 771, 213, 79, 772, 332, 79, 774, 334, 79, 775, 558,
  79, 776, 214, 79, 777, 7886, 79, 779, 336, 79, 780, 465, 79, 783, 524, 79,
  785, 526, 79, 795, 416, 79, 803, 7884, 79, 808, 490, 80, 769, 7764, 80,
  775, 7766, 82, 769, 340, 82, 775, 7768, 82, 780, 344, 82, 783, 528, 82,
  785, 530, 82, 803, 7770, 82, 807, 342, 82, 817, 7774, 83, 769, 346, 83,
  770, 348, 83, 775, 7776, 83, 780, 352, 83, 803, 7778, 83, 806, 536, 83,
  807, 350, 84, 775, 7786, 84, 780, 356, 84, 803, 7788, 84, 806, 538, 84,
  807, 354, 84, 813, 7792, 84, 817, 7790, 85, 768, 217, 85, 769, 218, 85,
  770, 219, 85, 771, 360, 85, 772, 362, 85, 774, 364, 85, 776, 220, 85, 777,
  7910, 85, 778, 366, 85, 779, 368, 85, 780, 467, 85, 783, 532, 85, 785,
  534, 85, 795, 431, 85, 803, 7908, 85, 804, 7794, 85, 808, 370, 85, 813,
  7798, 85, 816, 7796, 86, 771, 7804, 86, 803, 7806, 87, 768, 7808, 87, 769,
  7810, 87, 770, 372, 87, 775, 7814, 87, 776, 7812, 87, 803, 7816, 88, 775,
  7818, 88, 776, 7820, 89, 768, 7922, 89, 769, 221, 89, 770, 374, 89, 771,
  7928, 89, 772, 562, 89, 775, 7822, 89, 776, 376, 89, 777, 7926, 89, 803,
  7924, 90, 769, 377, 90, 770, 7824, 90, 775, 379, 90, 780, 381, 90, 803,
  7826, 90, 817, 7828, 97, 768, 224, 97, 769, 225, 97, 770, 226, 97, 771,
  227, 97, 772, 257, 97, 774, 259, 97, 775, 551, 97, 776, 228, 97, 777,
  7843, 97, 778, 229, 97, 780, 462, 97, 783, 513, 97, 785, 515, 97, 803,
  7841, 97, 805, 7681, 97, 808, 261, 98, 775, 7683, 98, 803, 7685, 98, 817,
  7687, 99, 769, 263, 99, 770, 265, 99, 775, 267, 99, 780, 269, 99, 807,
  231, 100, 775, 7691, 100, 780, 271, 100, 803, 7693, 100, 807, 7697, 100,
  813, 7699, 100, 817, 7695, 101, 768, 232, 101, 769, 233, 101, 770, 234,
  101, 771, 7869, 101, 772, 275, 101, 774, 277, 101, 775, 279, 101, 776,
  235, 101, 777, 7867, 101, 780, 283, 101, 783, 517, 101, 785, 519, 101,
  803, 7865, 101, 807, 553, 101, 808, 281, 101, 813, 7705, 101, 816, 7707,
  102, 775, 7711, 103, 769, 501, 103, 770, 285, 103, 772, 7713, 103, 774,
  287, 103, 775, 289, 103, 780, 487, 103, 807, 291, 104, 770, 293, 104, 775,
  7715, 104, 776, 7719, 104, 780, 543, 104, 803, 7717, 104, 807, 7721, 104,
  814, 7723, 104, 817, 7830, 105, 768, 236, 105, 769, 237, 105, 770, 238,
  105, 771, 297, 105, 772, 299, 105, 774, 301, 105, 776, 239, 105, 777,
  7881, 105, 780, 464, 105, 783, 521, 105, 785, 523, 105, 803, 7883, 105,
  808, 303, 105, 816, 7725, 106, 770, 309, 106, 780, 496, 107, 769, 7729,
  107, 780, 489, 107, 803, 7731, 107, 807, 311, 107, 817, 7733, 108, 769,
  314, 108, 780, 318, 108, 803, 7735, 108, 807, 316, 108, 813, 7741, 108,
  817, 7739, 109, 769, 7743, 109, 775, 7745, 109, 803, 7747, 110, 768, 505,
  110, 769, 324, 110, 771, 241, 110, 775, 7749, 110, 780, 328, 110, 803,
  7751, 110, 807, 326, 110, 813, 7755, 110, 817, 7753, 111, 768, 242, 111,
  769, 243, 111, 770, 244, 111, 771, 245, 111, 772, 333, 111, 774, 335, 111,
  775, 559, 111, 776, 246, 111, 777, 7887, 111, 779, 337, 111, 780, 466,
  111, 783, 525, 111, 785, 527, 111, 795, 417, 111, 803, 7885, 111, 808,
  491, 112, 769, 7765, 112, 775, 7767, 114, 769, 341, 114, 775, 7769, 114,
  780, 345, 114, 783, 529, 114, 785, 531, 114, 803, 7771, 114, 807, 343,
  114, 817, 7775, 115, 769, 347, 115, 770, 349, 115, 775, 7777, 115, 780,
  353, 115, 803, 7779, 115, 806, 537, 115, 807, 351, 116, 775, 7787, 116,
  776, 7831, 116, 780, 357, 116, 803, 7789, 116, 806, 539, 116, 807, 355,
  116, 813, 7793, 116, 817, 7791, 117, 768, 249, 117, 769, 250, 117, 770,
  251, 117, 771, 361, 117, 772, 363, 117, 774, 365, 117, 776, 252, 117, 777,
  7911, 117, 778, 367, 117, 779, 369, 117, 780, 468, 117, 783, 533, 117,
  785, 535, 117, 795, 432, 117, 803, 7909, 117, 804, 7795, 117, 808, 371,
  117, 813, 7799, 117, 816, 7797, 118, 771, 7805, 118, 803, 7807, 119, 768,
  7809, 119, 769, 7811, 119, 770, 373, 119, 775, 7815, 119, 776, 7813, 119,
  778, 7832, 119, 803, 7817, 120, 775, 7819, 120, 776, 7821, 121, 768, 7923,
  121, 769, 253, 121, 770, 375, 121, 771, 7929, 121, 772, 563, 121, 775,
  7823, 121, 776, 255, 121, 777, 7927, 121, 778, 7833, 121, 803, 7925, 122,
  769, 378, 122, 770, 7825, 122, 775, 380, 122, 780, 382, 122, 803, 7827,
  122, 817, 7829, 168, 768, 8173, 168, 769, 901, 168, 834, 8129, 194, 768,
  7846, 194, 769, 7844, 194, 771, 7850, 194, 777, 7848, 196, 772, 478, 197,
  769, 506, 198, 769, 508, 198, 772, 482, 199, 769, 7688, 202, 768, 7872,
  202, 769, 7870, 202, 771, 7876, 202, 777, 7874, 207, 769, 7726, 212, 768,
  7890, 212, 769, 7888, 212, 771, 7894, 212, 777, 7892, 213, 769, 7756, 213,
  772, 556, 213, 776, 7758, 214, 772, 554, 216, 769, 510, 220, 768, 475,
  220, 769, 471, 220, 772, 469, 220, 780, 473, 226, 768, 7847, 226, 769,
  7845, 226, 771, 7851, 226, 777, 7849, 228, 772, 479, 229, 769, 507, 230,
  769, 509, 230, 772, 483, 231, 769, 7689, 234, 768, 7873, 234, 769, 7871,
  234, 771, 7877, 234, 777, 7875, 239, 769, 7727, 244, 768, 7891, 244, 769,
  7889, 244, 771, 7895, 244, 777, 7893, 245, 769, 7757, 245, 772, 557, 245,
  776, 7759, 246, 772, 555, 248, 769, 511, 252, 768, 476, 252, 769, 472,
  252, 772, 470, 252, 780, 474, 258, 768, 7856, 258, 769, 7854, 258, 771,
  7860, 258, 777, 7858, 259, 768, 7857, 259, 769, 7855, 259, 771, 7861, 259,
  777, 7859, 274, 768, 7700, 274, 769, 7702, 275, 768, 7701, 275, 769, 7703,
  332, 768, 7760, 332, 769, 7762, 333, 768, 7761, 333, 769, 7763, 346, 775,
  7780, 347, 775, 7781, 352, 775, 7782, 353, 775, 7783, 360, 769, 7800, 361,
  769, 7801, 362, 776, 7802, 363, 776, 7803, 383, 775, 7835, 416, 768, 7900,
  416, 769, 7898, 416, 771, 7904, 416, 777, 7902, 416, 803, 7906, 417, 768,
  7901, 417, 769, 7899, 417, 771, 7905, 417, 777, 7903, 417, 803, 7907, 431,
  768, 7914, 431, 769, 7912, 431, 771, 7918, 431, 777, 7916, 431, 803, 7920,
  432, 768, 7915, 432, 769, 7913, 432, 771, 7919, 432, 777, 7917, 432, 803,
  7921, 439, 780, 494, 490, 772, 492, 491, 772, 493, 550, 772, 480, 551,
  772, 481, 552, 774, 7708, 553, 774, 7709, 558, 772, 560, 559, 772, 561,
  658, 780, 495, 913, 768, 8122, 913, 769, 902, 913, 772, 8121, 913, 774,
  8120, 913, 787, 7944, 913, 788, 7945, 913, 837, 8124, 917, 768, 8136, 917,
  769, 904, 917, 787, 7960, 917, 788, 7961, 919, 768, 8138, 919, 769, 905,
  919, 787, 7976, 919, 788, 7977, 919, 837, 8140, 921, 768, 8154, 921, 769,
  906, 921, 772, 8153, 921, 774, 8152, 921, 776, 938, 921, 787, 7992, 921,
  788, 7993, 927, 768, 8184, 927, 769, 908, 927, 787, 8008, 927, 788, 8009,
  929, 788, 8172, 933, 768, 8170, 933, 769, 910, 933, 772, 8169, 933, 774,
  8168, 933, 776, 939, 933, 788, 8025, 937, 768, 8186, 937, 769, 911, 937,
  787, 8040, 937, 788, 8041, 937, 837, 8188, 940, 837, 8116, 942, 837, 8132,
  945, 768, 8048, 945, 769, 940, 945, 772, 8113, 945, 774, 8112, 945, 787,
  7936, 945, 788, 7937, 945, 834, 8118, 945, 837, 8115, 949, 768, 8050, 949,
  769, 941, 949, 787, 7952, 949, 788, 7953, 951, 768, 8052, 951, 769, 942,
  951, 787, 7968, 951, 788, 7969, 951, 834, 8134, 951, 837, 8131, 953, 768,
  8054, 953, 769, 943, 953, 772, 8145, 953, 774, 8144, 953, 776, 970, 953,
  787, 7984, 953, 788, 7985, 953, 834, 8150, 959, 768, 8056, 959, 769, 972,
  959, 787, 8000, 959, 788, 8001, 961, 787, 8164, 961, 788, 8165, 965, 768,
  8058, 965, 769, 973, 965, 772, 8161, 965, 774, 8160, 965, 776, 971, 965,
  787, 8016, 965, 788, 8017, 965, 834, 8166, 969, 768, 8060, 969, 769, 974,
  969, 787, 8032, 969, 788, 8033, 969, 834, 8182, 969, 837, 8179, 970, 768,
  8146, 970, 769, 912, 970, 834, 8151, 971, 768, 8162, 971, 769, 944, 971,
  834, 8167, 974, 837, 8180, 978, 769, 979, 978, 776, 980, 1030, 776, 1031,
  1040, 774, 1232, 1040, 776, 1234, 1043, 769, 1027, 1045, 768, 1024, 1045,
  774, 1238, 1045, 776, 1025, 1046, 774, 1217, 1046, 776, 1244, 1047, 776,
  1246, 1048, 768, 1037, 1048, 772, 1250, 1048, 774, 1049, 1048, 776, 1252,
  1050, 769, 1036, 1054, 776, 1254, 1059, 772, 1262, 1059, 774, 1038, 1059,
  776, 1264, 1059, 779, 1266, 1063, 776, 1268, 1067, 776, 1272, 1069, 776,
  1260, 1072, 774, 1233, 1072, 776, 1235, 1075, 769, 1107, 1077, 768, 1104,
  1077, 774, 1239, 1077, 776, 1105, 1078, 774, 1218, 1078, 776, 1245, 1079,
  776, 1247, 1080, 768, 1117, 1080, 772, 1251, 1080, 774, 1081, 1080, 776,
  1253, 1082, 769, 1116, 1086, 776, 1255, 1091, 772, 1263, 1091, 774, 1118,
  1091, 776, 1265, 1091, 779, 1267, 1095, 776, 1269, 1099, 776, 1273, 1101,
  776, 1261, 1110, 776, 1111, 1140, 783, 1142, 1141, 783, 1143, 1240, 776,
  1242, 1241, 776, 1243, 1256, 776, 1258, 1257, 776, 1259, 1575, 1619, 1570,
  1575, 1620, 1571, 1575, 1621, 1573, 1608, 1620, 1572, 1610, 1620, 1574,
  1729, 1620, 1730, 1746, 1620, 1747, 1749, 1620, 1728, 2344, 2364, 2345,
  2352, 2364, 2353, 2355, 2364, 2356, 2503, 2494, 2507, 2503, 2519, 2508,
  2887, 2878, 2891, 2887, 2902, 2888, 2887, 2903, 2892, 2962, 3031, 2964,
  3014, 3006, 3018, 3014, 3031, 3020, 3015, 3006, 3019, 3142, 3158, 3144,
  3263, 3285, 3264, 3270, 3266, 3274, 3270, 3285, 3271, 3270, 3286, 3272,
  3274, 3285, 3275, 3398, 3390, 3402, 3398, 3415, 3404, 3399, 3390, 3403,
  3545, 3530, 3546, 3545, 3535, 3548, 3545, 3551, 3550, 3548, 3530, 3549,
  4133, 4142, 4134, 6917, 6965, 6918, 6919, 6965, 6920, 6921, 6965, 6922,
  6923, 6965, 6924, 6925, 6965, 6926, 6929, 6965, 6930, 6970, 6965, 6971,
  6972, 6965, 6973, 6974, 6965, 6976, 6975, 6965, 6977, 6978, 6965, 6979,
  7734, 772, 7736, 7735, 772, 7737, 7770, 772, 7772, 7771, 772, 7773, 7778,
  775, 7784, 7779, 775, 7785, 7840, 770, 7852, 7840, 774, 7862, 7841, 770,
  7853, 7841, 774, 7863, 7864, 770, 7878, 7865, 770, 7879, 7884, 770, 7896,
  7885, 770, 7897, 7936, 768, 7938, 7936, 769, 7940, 7936, 834, 7942, 7936,
  837, 8064, 7937, 768, 7939, 7937, 769, 7941, 7937, 834, 7943, 7937, 837,
  8065, 7938, 837, 8066, 7939, 837, 8067, 7940, 837, 8068, 7941, 837, 8069,
  7942, 837, 8070, 7943, 837, 8071, 7944, 768, 7946, 7944, 769, 7948, 7944,
  834, 7950, 7944, 837, 8072, 7945, 768, 7947, 7945, 769, 7949, 7945, 834,
  7951, 7945, 837, 8073, 7946, 837, 8074, 7947, 837, 8075, 7948, 837, 8076,
  7949, 837, 8077, 7950, 837, 8078, 7951, 837, 8079, 7952, 768, 7954, 7952,
  769, 7956, 7953, 768, 7955, 7953, 769, 7957, 7960, 768, 7962, 7960, 769,
  7964, 7961, 768, 7963, 7961, 769, 7965, 7968, 768, 7970, 7968, 769, 7972,
  7968, 834, 7974, 7968, 837, 8080, 7969, 768, 7971, 7969, 769, 7973, 7969,
  834, 7975, 7969, 837, 8081, 7970, 837, 8082, 7971, 837, 8083, 7972, 837,
  8084, 7973, 837, 8085, 7974, 837, 8086, 7975, 837, 8087, 7976, 768, 7978,
  7976, 769, 7980, 7976, 834, 7982, 7976, 837, 8088, 7977, 768, 7979, 7977,
  769, 7981, 7977, 834, 7983, 7977, 837, 8089, 7978, 837, 8090, 7979, 837,
  8091, 7980, 837, 8092, 7981, 837, 8093, 7982, 837, 8094, 7983, 837, 8095,
  7984, 768, 7986, 7984, 769, 7988, 7984, 834, 7990, 7985, 768, 7987, 7985,
  769, 7989, 7985, 834, 7991, 7992, 768, 7994, 7992, 769, 7996, 7992, 834,
  7998, 7993, 768, 7995, 7993, 769, 7997, 7993, 834, 7999, 8000, 768, 8002,
  8000, 769, 8004, 8001, 768, 8003, 8001, 769, 8005, 8008, 768, 8010, 8008,
  769, 8012, 8009, 768, 8011, 8009, 769, 8013, 8016, 768, 8018, 8016, 769,
  8020, 8016, 834, 8022, 8017, 768, 8019, 8017, 769, 8021, 8017, 834, 8023,
  8025, 768, 8027, 8025, 769, 8029, 8025, 834, 8031, 8032, 768, 8034, 8032,
  769, 8036, 8032, 834, 8038, 8032, 837, 8096, 8033, 768, 8035, 8033, 769,
  8037, 8033, 834, 8039, 8033, 837, 8097, 8034, 837, 8098, 8035, 837, 8099,
  8036, 837, 8100, 8037, 837, 8101, 8038, 837, 8102, 8039, 837, 8103, 8040,
  768, 8042, 8040, 769, 8044, 8040, 834, 8046, 8040, 837, 8104, 8041, 768,
  8043, 8041, 769, 8045, 8041, 834, 8047, 8041, 837, 8105, 8042, 837, 8106,
  8043, 837, 8107, 8044, 837, 8108, 8045, 837, 8109, 8046, 837, 8110, 8047,
  837, 8111, 8048, 837, 8114, 8052, 837, 8130, 8060, 837, 8178, 8118, 837,
  8119, 8127, 768, 8141, 8127, 769, 8142, 8127, 834, 8143, 8134, 837, 8135,
  8182, 837, 8183, 8190, 768, 8157, 8190, 769, 8158, 8190, 834, 8159, 8592,
  824, 8602, 8594, 824, 8603, 8596, 824, 8622, 8656, 824, 8653, 8658, 824,
  8655, 8660, 824, 8654, 8707, 824, 8708, 8712, 824, 8713, 8715, 824, 8716,
  8739, 824, 8740, 8741, 824, 8742, 8764, 824, 8769, 8771, 824, 8772, 8773,
  824, 8775, 8776, 824, 8777, 8781, 824, 8813, 8801, 824, 8802, 8804, 824,
  8816, 8805, 824, 8817, 8818, 824, 8820, 8819, 824, 8821, 8822, 824, 8824,
  8823, 824, 8825, 8826, 824, 8832, 8827, 824, 8833, 8828, 824, 8928, 8829,
  824, 8929, 8834, 824, 8836, 8835, 824, 8837, 8838, 824, 8840, 8839, 824,
  8841, 8849, 824, 8930, 8850, 824, 8931, 8866, 824, 8876, 8872, 824, 8877,
  8873, 824, 8878, 8875, 824, 8879, 8882, 824, 8938, 8883, 824, 8939, 8884,
  824, 8940, 8885, 824, 8941, 12358, 12441, 12436, 12363, 12441, 12364,
  12365, 12441, 12366, 12367, 12441, 12368, 12369, 12441, 12370, 12371,
  12441, 12372, 12373, 12441, 12374, 12375, 12441, 12376, 12377, 12441,
  12378, 12379, 12441, 12380, 12381, 12441, 12382, 12383, 12441, 12384,
  12385, 12441, 12386, 12388, 12441, 12389, 12390, 12441, 12391, 12392,
  12441, 12393, 12399, 12441, 12400, 12399, 12442, 12401, 12402, 12441,
  12403, 12402, 12442, 12404, 12405, 12441, 12406, 12405, 12442, 12407,
  12408, 12441, 12409, 12408, 12442, 12410, 12411, 12441, 12412, 12411,
  12442, 12413, 12445, 12441, 12446, 12454, 12441, 12532, 12459, 12441,
  12460, 12461, 12441, 12462, 12463, 12441, 12464, 12465, 12441, 12466,
  12467, 12441, 12468, 12469, 12441, 12470, 12471, 12441, 12472, 12473,
  12441, 12474, 12475, 12441, 12476, 12477, 12441, 12478, 12479, 12441,
  12480, 12481, 12441, 12482, 12484, 12441, 12485, 12486, 12441, 12487,
  12488, 12441, 12489, 12495, 12441, 12496, 12495, 12442, 12497, 12498,
  12441, 12499, 12498, 12442, 12500, 12501, 12441, 12502, 12501, 12442,
  12503, 12504, 12441, 12505, 12504, 12442, 12506, 12507, 12441, 12508,
  12507, 12442, 12509, 12527, 12441, 12535, 12528, 12441, 12536, 12529,
  12441, 12537, 12530, 12441, 12538, 12541, 12441, 12542, 69785, 69818,
  69786, 69787, 69818, 69788, 69797, 69818, 69803, 69937, 69927, 69934,
  69938, 69927, 69935, 70471, 70462, 70475, 70471, 70487, 70476, 70841,
  70832, 70844, 70841, 70842, 70843, 70841, 70845, 70846, 71096, 71087,
  71098, 71097, 71087, 71099, 71989, 71984, 71992,
};

static SA_UNUSED int64_t sa_cx_uni_bsearch(const uint32_t *entries,
    int64_t stride, uint32_t key0, int64_t key1, int64_t count) {
  int64_t lo = 0, hi = count / stride - 1;
  while (lo <= hi) {
    int64_t mid = (lo + hi) / 2;
    uint32_t a = entries[mid * stride];
    int cmp;
    if (a != key0) cmp = a < key0 ? -1 : 1;
    else if (stride >= 3 && key1 >= 0) {
      uint32_t b = entries[mid * stride + 1];
      cmp = b < (uint32_t)key1 ? -1 : (b > (uint32_t)key1 ? 1 : 0);
    } else cmp = 0;
    if (cmp == 0) return mid;
    if (cmp < 0) lo = mid + 1; else hi = mid - 1;
  }
  return -1;
}
static SA_UNUSED int64_t sa_cx_uni_ccc(uint32_t cp) {
  int64_t i = sa_cx_uni_bsearch(sa_cx_uni_ccc_entries, 2, cp, -1,
      (int64_t)(sizeof sa_cx_uni_ccc_entries / sizeof(uint32_t)));
  return i < 0 ? 0 : (int64_t)sa_cx_uni_ccc_entries[i * 2 + 1];
}
typedef struct { uint32_t *v; int64_t n; int64_t cap; } sa_cx_uni_vec;
static SA_UNUSED void sa_cx_uni_push(sa_cx_uni_vec *vec, uint32_t cp) {
  if (vec->n >= vec->cap) {
    int64_t ncap = vec->cap > 0 ? vec->cap * 2 : 64;
    uint32_t *nv = (uint32_t *)realloc(vec->v, (size_t)ncap * sizeof(uint32_t));
    if (!nv) sa_panic(1402);
    vec->v = nv; vec->cap = ncap;
  }
  vec->v[vec->n++] = cp;
}
static SA_UNUSED void sa_cx_uni_decompose(int64_t form, uint32_t cp,
    sa_cx_uni_vec *acc) {
  if (cp >= 0xAC00 && cp <= 0xD7A3) {
    uint32_t s = cp - 0xAC00;
    sa_cx_uni_push(acc, 0x1100 + s / 588);
    sa_cx_uni_push(acc, 0x1161 + (s % 588) / 28);
    if (s % 28 != 0) sa_cx_uni_push(acc, 0x11A7 + s % 28);
  } else {
    const uint32_t *entries, *pool;
    int64_t count, i;
    if (form == 0 || form == 1) {
      entries = sa_cx_uni_canon_entries; pool = sa_cx_uni_canon_pool;
      count = (int64_t)(sizeof sa_cx_uni_canon_entries / sizeof(uint32_t));
    } else {
      entries = sa_cx_uni_compat_entries; pool = sa_cx_uni_compat_pool;
      count = (int64_t)(sizeof sa_cx_uni_compat_entries / sizeof(uint32_t));
    }
    i = sa_cx_uni_bsearch(entries, 3, cp, -1, count);
    if (i < 0) sa_cx_uni_push(acc, cp);
    else {
      uint32_t off = entries[i * 3 + 1], len = entries[i * 3 + 2], k;
      for (k = 0; k < len; k++) sa_cx_uni_push(acc, pool[off + k]);
    }
  }
}
static SA_UNUSED int64_t sa_cx_uni_compose_pair(uint32_t a, uint32_t b) {
  int64_t i;
  if (a >= 0x1100 && a <= 0x1112 && b >= 0x1161 && b <= 0x1175)
    return (int64_t)(0xAC00 + ((a - 0x1100) * 21 + (b - 0x1161)) * 28);
  if (a >= 0xAC00 && a <= 0xD7A3 && (a - 0xAC00) % 28 == 0
      && b >= 0x11A8 && b <= 0x11C2)
    return (int64_t)(a + (b - 0x11A7));
  i = sa_cx_uni_bsearch(sa_cx_uni_compose_entries, 3, a, (int64_t)b,
      (int64_t)(sizeof sa_cx_uni_compose_entries / sizeof(uint32_t)));
  return i < 0 ? -1 : (int64_t)sa_cx_uni_compose_entries[i * 3 + 2];
}
static SA_UNUSED int64_t sa_cx_uni_encode_len(uint32_t cp) {
  return cp < 0x80 ? 1 : cp < 0x800 ? 2 : cp < 0x10000 ? 3 : 4;
}
static SA_UNUSED void sa_cx_uni_encode(unsigned char *dst, uint32_t cp) {
  if (cp < 0x80) dst[0] = (unsigned char)cp;
  else if (cp < 0x800) {
    dst[0] = (unsigned char)(0xC0 | (cp >> 6));
    dst[1] = (unsigned char)(0x80 | (cp & 0x3F));
  } else if (cp < 0x10000) {
    dst[0] = (unsigned char)(0xE0 | (cp >> 12));
    dst[1] = (unsigned char)(0x80 | ((cp >> 6) & 0x3F));
    dst[2] = (unsigned char)(0x80 | (cp & 0x3F));
  } else {
    dst[0] = (unsigned char)(0xF0 | (cp >> 18));
    dst[1] = (unsigned char)(0x80 | ((cp >> 12) & 0x3F));
    dst[2] = (unsigned char)(0x80 | ((cp >> 6) & 0x3F));
    dst[3] = (unsigned char)(0x80 | (cp & 0x3F));
  }
}
static SA_UNUSED int64_t sa_cx_unicode_normalize(const void *text,
    int64_t len, int64_t form, void *out, int64_t cap) {
  const unsigned char *s = (const unsigned char *)text;
  sa_cx_uni_vec acc;
  int64_t i, k, needed;
  unsigned char *result;
  if (len <= 0) return 0;
  if (!s) sa_panic(1402);
  if (form < 0 || form > 3) sa_panic(1402);
  acc.v = 0; acc.n = 0; acc.cap = 0;
  i = 0;
  while (i < len) {
    uint32_t b0 = s[i], cp;
    int64_t clen;
    if (b0 < 0x80) { cp = b0; clen = 1; }
    else if (b0 >= 0xC2 && b0 <= 0xDF) {
      uint32_t b1;
      if (i + 1 >= len) sa_panic(1402);
      b1 = s[i + 1];
      if ((b1 & 0xC0) != 0x80) sa_panic(1402);
      cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F); clen = 2;
    } else if (b0 >= 0xE0 && b0 <= 0xEF) {
      uint32_t b1, b2;
      if (i + 2 >= len) sa_panic(1402);
      b1 = s[i + 1]; b2 = s[i + 2];
      if ((b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80) sa_panic(1402);
      if (b0 == 0xE0 && b1 < 0xA0) sa_panic(1402);
      if (b0 == 0xED && b1 > 0x9F) sa_panic(1402);
      cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F);
      clen = 3;
    } else if (b0 >= 0xF0 && b0 <= 0xF4) {
      uint32_t b1, b2, b3;
      if (i + 3 >= len) sa_panic(1402);
      b1 = s[i + 1]; b2 = s[i + 2]; b3 = s[i + 3];
      if ((b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80
          || (b3 & 0xC0) != 0x80) sa_panic(1402);
      if (b0 == 0xF0 && b1 < 0x90) sa_panic(1402);
      if (b0 == 0xF4 && b1 > 0x8F) sa_panic(1402);
      cp = ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12)
         | ((b2 & 0x3F) << 6) | (b3 & 0x3F);
      clen = 4;
    } else sa_panic(1402);
    sa_cx_uni_decompose(form, cp, &acc);
    i += clen;
  }
  for (k = 1; k < acc.n; k++) {
    int64_t c = sa_cx_uni_ccc(acc.v[k]);
    if (c != 0) {
      int64_t j = k;
      while (j > 0) {
        int64_t pc = sa_cx_uni_ccc(acc.v[j - 1]);
        uint32_t tmp;
        if (pc == 0 || pc <= c) break;
        tmp = acc.v[j - 1]; acc.v[j - 1] = acc.v[j]; acc.v[j] = tmp;
        j--;
      }
    }
  }
  if (form == 0 || form == 2) {
    int64_t rlen = 0, starter = -1, last_ccc = 0;
    for (k = 0; k < acc.n; k++) {
      uint32_t cp = acc.v[k];
      int64_t c = sa_cx_uni_ccc(cp);
      int64_t composed = -1;
      if (starter >= 0 && (last_ccc < c || last_ccc == 0))
        composed = sa_cx_uni_compose_pair(acc.v[starter], cp);
      if (composed >= 0) acc.v[starter] = (uint32_t)composed;
      else {
        if (c == 0) starter = rlen;
        last_ccc = c;
        acc.v[rlen++] = cp;
      }
    }
    acc.n = rlen;
  }
  needed = 0;
  for (k = 0; k < acc.n; k++) needed += sa_cx_uni_encode_len(acc.v[k]);
  result = (unsigned char *)malloc((size_t)(needed > 0 ? needed : 1));
  if (!result) sa_panic(1402);
  i = 0;
  for (k = 0; k < acc.n; k++) {
    sa_cx_uni_encode(result + i, acc.v[k]);
    i += sa_cx_uni_encode_len(acc.v[k]);
  }
  free(acc.v);
  if (cap >= needed && out) memcpy(out, result, (size_t)needed);
  free(result);
  return needed;
}
|};
  let probe_present =
    List.exists (fun s -> List.mem s.fname probe_externs) externs
  in
  let regex_present =
    List.exists (fun s -> List.mem s.fname regex_externs) externs
  in
  let json_present =
    List.exists (fun s -> List.mem s.fname json_externs) externs
  in
  if probe_present || regex_present || json_present then
    emit {|/* Shared fs_next handle counter (base 1000000, append-only,
   never reused): the D-class probe family and the E-class
   regex/json families allocate from the same sequence as the
   interpreter fs_next, so interleaved handles keep the
   interpreter numbering. */
static uint64_t sa_fs_next SA_UNUSED = 1000000;
static SA_UNUSED uint64_t sa_fs_alloc(void) { return sa_fs_next++; }
|};
  if probe_present || json_present then emit {|/* Shared JSON document parser: a faithful mirror of the
   interpreter json_parse_document (kind tags 0 null/1 bool/2 i64/
   3 f64/5 string/6 array/7 object, duplicate keys replace in
   place keeping first position, depth > 128 rejects, i64
   overflow falls back to f64, non-finite f64 rejects, string
   escapes incl. surrogate pairs).  The D-class packed settings
   arm and the E-class json whole family share this one parser
   core; packed adds its settings layer on top, json adds the
   node/buffer/writer/stream/scanner tables below. */
typedef struct sa_cx_jval {
  int jk;
  int jb;
  int64_t ji;
  double jf;
  char *js;
  uint64_t js_len;
  struct sa_cx_jval **ja;
  uint64_t ja_n;
  char **jo_keys;
  uint64_t *jo_key_lens;
  struct sa_cx_jval **jo_vals;
  uint64_t jo_n;
} sa_cx_jval;
typedef struct {
  const unsigned char *s;
  uint64_t n;
  uint64_t i;
  int failed;
} sa_cx_jparse;
static SA_UNUSED sa_cx_jval *sa_cx_jnew(int jk) {
  sa_cx_jval *v = calloc(1, sizeof(sa_cx_jval));
  v->jk = jk;
  return v;
}
static SA_UNUSED void sa_cx_jfree(sa_cx_jval *v) {
  if (!v) return;
  free(v->js);
  for (uint64_t i = 0; i < v->ja_n; i++) sa_cx_jfree(v->ja[i]);
  free(v->ja);
  for (uint64_t i = 0; i < v->jo_n; i++) {
    free(v->jo_keys[i]);
    sa_cx_jfree(v->jo_vals[i]);
  }
  free(v->jo_keys);
  free(v->jo_key_lens);
  free(v->jo_vals);
  free(v);
}
static SA_UNUSED int sa_cx_jpeek(sa_cx_jparse *p) {
  return p->i < p->n ? p->s[p->i] : -1;
}
static SA_UNUSED void sa_cx_jskip_ws(sa_cx_jparse *p) {
  while (p->i < p->n &&
         (p->s[p->i] == ' ' || p->s[p->i] == '\t' ||
          p->s[p->i] == '\n' || p->s[p->i] == '\r'))
    p->i++;
}
static SA_UNUSED int sa_cx_jhexval(int ch) {
  if (ch >= 48 && ch <= 57) return ch - 48;
  if (ch >= 97 && ch <= 102) return ch - 87;
  if (ch >= 65 && ch <= 70) return ch - 55;
  return -1;
}
static SA_UNUSED int sa_cx_jread_hex4(sa_cx_jparse *p) {
  if (p->i + 4 > p->n) return -1;
  int v = 0;
  for (int k = 0; k < 4; k++) {
    int h = sa_cx_jhexval(p->s[p->i + k]);
    if (h < 0) return -1;
    v = v * 16 + h;
  }
  p->i += 4;
  return v;
}
/* growable byte buffer for decoded strings */
typedef struct {
  char *buf;
  uint64_t len;
  uint64_t cap;
} sa_cx_jbuf;
static SA_UNUSED void sa_cx_jbuf_put(sa_cx_jbuf *b, int ch) {
  if (b->len == b->cap) {
    b->cap = b->cap ? b->cap * 2 : 32;
    b->buf = realloc(b->buf, (size_t)b->cap);
  }
  b->buf[b->len++] = (char)ch;
}
static SA_UNUSED void sa_cx_jbuf_utf8(sa_cx_jbuf *b, int cp) {
  if (cp < 128) {
    sa_cx_jbuf_put(b, cp);
  } else if (cp < 2048) {
    sa_cx_jbuf_put(b, 192 | (cp >> 6));
    sa_cx_jbuf_put(b, 128 | (cp & 63));
  } else if (cp < 65536) {
    sa_cx_jbuf_put(b, 224 | (cp >> 12));
    sa_cx_jbuf_put(b, 128 | ((cp >> 6) & 63));
    sa_cx_jbuf_put(b, 128 | (cp & 63));
  } else {
    sa_cx_jbuf_put(b, 240 | (cp >> 18));
    sa_cx_jbuf_put(b, 128 | ((cp >> 12) & 63));
    sa_cx_jbuf_put(b, 128 | ((cp >> 6) & 63));
    sa_cx_jbuf_put(b, 128 | (cp & 63));
  }
}
/* returns malloc'd decoded string (len via out_len) or 0 on failure;
   mirrors parse_string incl. the shared failed flag: once failed,
   later strings fail too (the document parse aborts anyway) */
static SA_UNUSED char *sa_cx_jparse_string(sa_cx_jparse *p,
                                           uint64_t *out_len) {
  if (sa_cx_jpeek(p) != 34) return 0;
  p->i++;
  sa_cx_jbuf b;
  b.buf = 0; b.len = 0; b.cap = 0;
  for (;;) {
    if (p->failed) break;
    if (p->i >= p->n) { p->failed = 1; break; }
    int c = p->s[p->i];
    if (c == 34) { p->i++; break; }
    if (c == 92) {
      p->i++;
      if (p->i >= p->n) { p->failed = 1; break; }
      int e = p->s[p->i];
      p->i++;
      if (e == '"') sa_cx_jbuf_put(&b, '"');
      else if (e == '\\') sa_cx_jbuf_put(&b, '\\');
      else if (e == '/') sa_cx_jbuf_put(&b, '/');
      else if (e == 'b') sa_cx_jbuf_put(&b, '\b');
      else if (e == 'f') sa_cx_jbuf_put(&b, '\f');
      else if (e == 'n') sa_cx_jbuf_put(&b, '\n');
      else if (e == 'r') sa_cx_jbuf_put(&b, '\r');
      else if (e == 't') sa_cx_jbuf_put(&b, '\t');
      else if (e == 'u') {
        int cp = sa_cx_jread_hex4(p);
        if (cp < 0) { p->failed = 1; break; }
        if (cp >= 55296 && cp <= 56319) {
          if (p->i + 1 < p->n && p->s[p->i] == '\\' &&
              p->s[p->i + 1] == 'u') {
            p->i += 2;
            int lo = sa_cx_jread_hex4(p);
            if (lo >= 56320 && lo <= 57343) {
              sa_cx_jbuf_utf8(&b,
                              65536 + ((cp - 55296) << 10) + (lo - 56320));
            } else { p->failed = 1; break; }
          } else { p->failed = 1; break; }
        } else if (cp >= 56320 && cp <= 57343) {
          p->failed = 1; break;
        } else {
          sa_cx_jbuf_utf8(&b, cp);
        }
      } else { p->failed = 1; break; }
    } else if (c < 32) {
      p->failed = 1; break;
    } else {
      sa_cx_jbuf_put(&b, c);
      p->i++;
    }
  }
  if (p->failed) { free(b.buf); return 0; }
  if (!b.buf) b.buf = malloc(1);
  *out_len = b.len;
  return b.buf;
}
static SA_UNUSED sa_cx_jval *sa_cx_jparse_value(sa_cx_jparse *p,
                                                int depth);
static SA_UNUSED sa_cx_jval *sa_cx_jfinish_number(sa_cx_jparse *p,
                                                  uint64_t start,
                                                  int is_float) {
  uint64_t len = p->i - start;
  char *txt = malloc((size_t)len + 1);
  memcpy(txt, p->s + start, (size_t)len);
  txt[len] = 0;
  sa_cx_jval *v = 0;
  if (is_float) {
    double f = strtod(txt, 0);
    uint64_t bits;
    memcpy(&bits, &f, sizeof bits);
    if ((bits & 0x7fffffffffffffffULL) != 0x7ff0000000000000ULL) {
      v = sa_cx_jnew(3);
      v->jf = f;
    }
  } else {
    /* Int64.of_string: optional sign then digits (the scanner has
       already restricted the shape); overflow falls back to f64 */
    const char *q = txt;
    int neg = 0;
    if (*q == '-') { neg = 1; q++; }
    uint64_t acc = 0;
    int overflow = 0;
    for (; *q; q++) {
      int d = *q - '0';
      if (acc > (0xFFFFFFFFFFFFFFFFULL - (uint64_t)d) / 10ULL)
        overflow = 1;
      else
        acc = acc * 10ULL + (uint64_t)d;
    }
    uint64_t limit = neg ? 0x8000000000000000ULL
                         : 0x7fffffffffffffffULL;
    if (!overflow && acc <= limit) {
      v = sa_cx_jnew(2);
      v->ji = neg ? (int64_t)(0ULL - acc) : (int64_t)acc;
    } else {
      double f = strtod(txt, 0);
      uint64_t bits;
      memcpy(&bits, &f, sizeof bits);
      if ((bits & 0x7fffffffffffffffULL) != 0x7ff0000000000000ULL) {
        v = sa_cx_jnew(3);
        v->jf = f;
      }
    }
  }
  free(txt);
  return v;
}
static SA_UNUSED sa_cx_jval *sa_cx_jparse_number(sa_cx_jparse *p) {
  uint64_t start = p->i;
  if (sa_cx_jpeek(p) == 45) p->i++;
  if (p->i >= p->n || p->s[p->i] < '0' || p->s[p->i] > '9') return 0;
  if (p->s[p->i] == '0') {
    p->i++;
  } else {
    while (p->i < p->n && p->s[p->i] >= '0' && p->s[p->i] <= '9')
      p->i++;
  }
  int is_float = 0;
  if (p->i < p->n && p->s[p->i] == '.') {
    is_float = 1;
    p->i++;
    if (p->i >= p->n || p->s[p->i] < '0' || p->s[p->i] > '9')
      return 0;
    while (p->i < p->n && p->s[p->i] >= '0' && p->s[p->i] <= '9')
      p->i++;
  }
  if (p->i < p->n && (p->s[p->i] == 'e' || p->s[p->i] == 'E')) {
    is_float = 1;
    p->i++;
    if (p->i < p->n && (p->s[p->i] == '+' || p->s[p->i] == '-'))
      p->i++;
    if (p->i >= p->n || p->s[p->i] < '0' || p->s[p->i] > '9')
      return 0;
    while (p->i < p->n && p->s[p->i] >= '0' && p->s[p->i] <= '9')
      p->i++;
  }
  return sa_cx_jfinish_number(p, start, is_float);
}
static SA_UNUSED sa_cx_jval *sa_cx_jparse_value(sa_cx_jparse *p,
                                                int depth) {
  if (depth > 128) return 0;
  sa_cx_jskip_ws(p);
  if (p->i >= p->n) return 0;
  int c = p->s[p->i];
  if (c == '{') {
    p->i++;
    sa_cx_jval *v = sa_cx_jnew(7);
    sa_cx_jskip_ws(p);
    if (p->i < p->n && p->s[p->i] == '}') { p->i++; return v; }
    for (;;) {
      sa_cx_jskip_ws(p);
      uint64_t klen = 0;
      char *key = sa_cx_jparse_string(p, &klen);
      if (!key) { sa_cx_jfree(v); return 0; }
      sa_cx_jskip_ws(p);
      if (p->i >= p->n || p->s[p->i] != ':') {
        free(key); sa_cx_jfree(v); return 0;
      }
      p->i++;
      sa_cx_jval *el = sa_cx_jparse_value(p, depth + 1);
      if (!el) { free(key); sa_cx_jfree(v); return 0; }
      uint64_t at = v->jo_n;
      for (uint64_t k = 0; k < v->jo_n; k++) {
        if (v->jo_key_lens[k] == klen &&
            memcmp(v->jo_keys[k], key, (size_t)klen) == 0) {
          at = k;
          break;
        }
      }
      if (at < v->jo_n) {
        /* duplicate key: replace value, keep first position */
        free(key);
        sa_cx_jfree(v->jo_vals[at]);
        v->jo_vals[at] = el;
      } else {
        v->jo_keys = realloc(v->jo_keys,
                             (v->jo_n + 1) * sizeof(char *));
        v->jo_key_lens = realloc(v->jo_key_lens,
                                 (v->jo_n + 1) * sizeof(uint64_t));
        v->jo_vals = realloc(v->jo_vals,
                             (v->jo_n + 1) * sizeof(sa_cx_jval *));
        v->jo_keys[v->jo_n] = key;
        v->jo_key_lens[v->jo_n] = klen;
        v->jo_vals[v->jo_n] = el;
        v->jo_n++;
      }
      sa_cx_jskip_ws(p);
      if (p->i < p->n && p->s[p->i] == ',') { p->i++; continue; }
      if (p->i < p->n && p->s[p->i] == '}') { p->i++; return v; }
      sa_cx_jfree(v);
      return 0;
    }
  }
  if (c == '[') {
    p->i++;
    sa_cx_jval *v = sa_cx_jnew(6);
    sa_cx_jskip_ws(p);
    if (p->i < p->n && p->s[p->i] == ']') { p->i++; return v; }
    for (;;) {
      sa_cx_jval *el = sa_cx_jparse_value(p, depth + 1);
      if (!el) { sa_cx_jfree(v); return 0; }
      v->ja = realloc(v->ja, (v->ja_n + 1) * sizeof(sa_cx_jval *));
      v->ja[v->ja_n++] = el;
      sa_cx_jskip_ws(p);
      if (p->i < p->n && p->s[p->i] == ',') { p->i++; continue; }
      if (p->i < p->n && p->s[p->i] == ']') { p->i++; return v; }
      sa_cx_jfree(v);
      return 0;
    }
  }
  if (c == '"') {
    uint64_t len = 0;
    char *txt = sa_cx_jparse_string(p, &len);
    if (!txt) return 0;
    sa_cx_jval *v = sa_cx_jnew(5);
    v->js = txt;
    v->js_len = len;
    return v;
  }
  if (c == 't') {
    if (p->i + 4 <= p->n && memcmp(p->s + p->i, "true", 4) == 0) {
      p->i += 4;
      sa_cx_jval *v = sa_cx_jnew(1);
      v->jb = 1;
      return v;
    }
    return 0;
  }
  if (c == 'f') {
    if (p->i + 5 <= p->n && memcmp(p->s + p->i, "false", 5) == 0) {
      p->i += 5;
      return sa_cx_jnew(1);
    }
    return 0;
  }
  if (c == 'n') {
    if (p->i + 4 <= p->n && memcmp(p->s + p->i, "null", 4) == 0) {
      p->i += 4;
      return sa_cx_jnew(0);
    }
    return 0;
  }
  if (c == '-' || (c >= '0' && c <= '9'))
    return sa_cx_jparse_number(p);
  return 0;
}
static SA_UNUSED sa_cx_jval *sa_cx_jparse_document(const unsigned char *s,
                                                   uint64_t n) {
  sa_cx_jparse p;
  p.s = s; p.n = n; p.i = 0; p.failed = 0;
  sa_cx_jval *v = sa_cx_jparse_value(&p, 0);
  if (!v) return 0;
  sa_cx_jskip_ws(&p);
  if (p.i != n) { sa_cx_jfree(v); return 0; }
  return v;
}
static SA_UNUSED sa_cx_jval *sa_cx_jassoc(sa_cx_jval *obj,
                                          const char *key) {
  uint64_t klen = 0;
  while (key[klen]) klen++;
  for (uint64_t i = 0; i < obj->jo_n; i++)
    if (obj->jo_key_lens[i] == klen &&
        memcmp(obj->jo_keys[i], key, (size_t)klen) == 0)
      return obj->jo_vals[i];
  return 0;
}
|};
  if probe_present then emit {|/* D-class whole-family core helpers (muse 60582, no split): constant
   producers, packed/unpacked settings and the buffer data/len/free
   arms of all eight probe families, mirrored from lib/interp.ml.
   Handles come from the shared fs_next counter (base 1000000,
   append-only, never reused) so the E/F handle families can share
   the same allocation sequence; the sa_probe table is separate from
   sa_fmt (different base, family tags, free codes).  Capability
   claim texts are mirrored verbatim per the no-split ruling. */
typedef struct {
  uint64_t h;
  int fam;
  char *data;
  uint64_t len;
} sa_probe_ent;
static sa_probe_ent *sa_probe_ents SA_UNUSED;
static uint64_t sa_probe_n SA_UNUSED;
static SA_UNUSED sa_probe_ent *sa_cx_probe_find(int fam, uint64_t h) {
  for (uint64_t i = 0; i < sa_probe_n; i++)
    if (sa_probe_ents[i].h == h && sa_probe_ents[i].fam == fam &&
        sa_probe_ents[i].data)
      return &sa_probe_ents[i];
  return 0;
}
static SA_UNUSED uint64_t sa_cx_probe_new(int fam, const char *data,
                                          uint64_t len) {
  sa_probe_ents = realloc(sa_probe_ents,
                          (sa_probe_n + 1) * sizeof(sa_probe_ent));
  char *copy = malloc(len ? (size_t)len : 1);
  if (len) memcpy(copy, data, (size_t)len);
  uint64_t h = sa_fs_alloc();
  sa_probe_ents[sa_probe_n].h = h;
  sa_probe_ents[sa_probe_n].fam = fam;
  sa_probe_ents[sa_probe_n].data = copy;
  sa_probe_ents[sa_probe_n].len = len;
  sa_probe_n++;
  return h;
}
static SA_UNUSED int32_t sa_cx_probe_const(int fam, const char *text,
                                           void *out) {
  if (!out) return -22;
  *(uint64_t *)out = 0;
  uint64_t len = 0;
  while (text[len]) len++;
  *(uint64_t *)out = sa_cx_probe_new(fam, text, len);
  return 0;
}
static SA_UNUSED int32_t sa_cx_probe_version(void *out) {
  if (!out) return -22;
  *(uint64_t *)out = 0;
  return -22;
}
static SA_UNUSED void *sa_cx_probe_data(int fam, uint64_t h) {
  if ((int64_t)h < 0) return (void *)0;
  sa_probe_ent *e = sa_cx_probe_find(fam, h);
  return e ? (void *)e->data : (void *)0;
}
static SA_UNUSED uint64_t sa_cx_probe_len(int fam, uint64_t h) {
  if ((int64_t)h < 0) return 0;
  sa_probe_ent *e = sa_cx_probe_find(fam, h);
  return e ? e->len : 0;
}
static SA_UNUSED int32_t sa_cx_probe_free(int fam, uint64_t h) {
  /* fam 7 is ssh: its free arm returns 2 on any miss (h=0 too);
     the other seven return 0 for h=0 and -22 on miss */
  if (h == 0) return fam == 7 ? 2 : 0;
  if ((int64_t)h < 0) return fam == 7 ? 2 : -22;
  sa_probe_ent *e = sa_cx_probe_find(fam, h);
  if (!e) return fam == 7 ? 2 : -22;
  free(e->data);
  e->data = 0;
  e->len = 0;
  return 0;
}
/* OCaml int_of_string_opt on a 63-bit int: optional sign, 0x/0o/0b
   prefixes, underscores after the first digit (repeating/trailing ok),
   no surrounding whitespace; overflow rejects */
static SA_UNUSED int sa_cx_ocaml_int(const char *s, uint64_t n,
                                     int64_t *out) {
  uint64_t i = 0;
  int neg = 0;
  if (i < n && (s[i] == '+' || s[i] == '-')) {
    neg = s[i] == '-';
    i++;
  }
  int base = 10;
  if (i + 1 < n && s[i] == '0' &&
      (s[i + 1] == 'x' || s[i + 1] == 'X')) {
    base = 16; i += 2;
  } else if (i + 1 < n && s[i] == '0' &&
             (s[i + 1] == 'o' || s[i + 1] == 'O')) {
    base = 8; i += 2;
  } else if (i + 1 < n && s[i] == '0' &&
             (s[i + 1] == 'b' || s[i + 1] == 'B')) {
    base = 2; i += 2;
  }
  if (i >= n) return 0;
  uint64_t acc = 0;
  int digits = 0;
  for (; i < n; i++) {
    char ch = s[i];
    if (ch == '_') {
      /* underscores may repeat and trail, but not lead */
      if (!digits) return 0;
      continue;
    }
    int d;
    if (ch >= '0' && ch <= '9') d = ch - '0';
    else if (ch >= 'a' && ch <= 'f') d = ch - 'a' + 10;
    else if (ch >= 'A' && ch <= 'F') d = ch - 'A' + 10;
    else return 0;
    if (d >= base) return 0;
    if (acc > (0xFFFFFFFFFFFFFFFFULL - (uint64_t)d) / (uint64_t)base)
      return 0;
    acc = acc * (uint64_t)base + (uint64_t)d;
    digits++;
  }
  if (!digits) return 0;
  uint64_t limit = neg ? 0x4000000000000000ULL
                       : 0x3fffffffffffffffULL;
  if (acc > limit) return 0;
  *out = neg ? -(int64_t)acc : (int64_t)acc;
  return 1;
}
static SA_UNUSED int sa_cx_jnumber(sa_cx_jval *v, uint32_t *out) {
  if (v->jk == 2) {
    if (v->ji >= 0 && v->ji <= 4294967295LL) {
      *out = (uint32_t)v->ji;
      return 1;
    }
    return 0;
  }
  if (v->jk == 3) {
    double f = v->jf;
    if (f >= 0.0 && f <= 4294967295.0) {
      /* Float.floor f = f, spelled without libm: f is in
         [0, 2^32) here so the int64 cast is exact */
      int64_t iv = (int64_t)f;
      if ((double)iv == f) {
        *out = (uint32_t)iv;
        return 1;
      }
    }
    return 0;
  }
  return 0;
}
static SA_UNUSED int32_t sa_cx_probe_packed(void *json, uint64_t jlen,
                                            void *out) {
  if (!out) return -22;
  *(uint64_t *)out = 0;
  const unsigned char *js;
  uint64_t jn;
  static const unsigned char nul_byte = 0;
  if ((int64_t)jlen < 0) {
    js = &nul_byte; jn = 1;
  } else if (!json || jlen == 0) {
    js = (const unsigned char *)""; jn = 0;
  } else {
    js = (const unsigned char *)json; jn = jlen;
  }
  sa_cx_jval *doc = sa_cx_jparse_document(js, jn);
  if (!doc || doc->jk != 7) {
    sa_cx_jfree(doc);
    return -22;
  }
  /* at most 10 custom + 7 standard settings, 6 bytes each */
  unsigned char packed[17 * 6];
  uint64_t plen = 0;
  int bad = 0;
  sa_cx_jval *cv = sa_cx_jassoc(doc, "customSettings");
  if (cv) {
    if (cv->jk != 7) {
      bad = 1;
    } else {
      if (cv->jo_n > 10) bad = 1;
      for (uint64_t i = 0; i < cv->jo_n; i++) {
        int64_t id;
        uint32_t num;
        if (sa_cx_ocaml_int(cv->jo_keys[i], cv->jo_key_lens[i], &id) &&
            sa_cx_jnumber(cv->jo_vals[i], &num) &&
            id > 0 && id <= 65535) {
          if (id != 1 && id != 2 && id != 3 && id != 4 && id != 5 &&
              id != 6 && id != 8) {
            packed[plen++] = (unsigned char)((id >> 8) & 0xFF);
            packed[plen++] = (unsigned char)(id & 0xFF);
            packed[plen++] = (unsigned char)((num >> 24) & 0xFF);
            packed[plen++] = (unsigned char)((num >> 16) & 0xFF);
            packed[plen++] = (unsigned char)((num >> 8) & 0xFF);
            packed[plen++] = (unsigned char)(num & 0xFF);
          }
        } else {
          bad = 1;
        }
      }
    }
  }
  {
    static const struct {
      const char *key;
      int id;
      uint32_t lo;
      uint32_t hi;
    } numeric_keys[4] = {
      { "headerTableSize", 1, 0, 4294967295U },
      { "maxConcurrentStreams", 3, 0, 4294967295U },
      { "initialWindowSize", 4, 0, 2147483647U },
      { "maxFrameSize", 5, 16384, 16777215U }
    };
    for (int k = 0; k < 4; k++) {
      sa_cx_jval *value = sa_cx_jassoc(doc, numeric_keys[k].key);
      if (!value) continue;
      uint32_t num;
      if (sa_cx_jnumber(value, &num) && num >= numeric_keys[k].lo &&
          num <= numeric_keys[k].hi) {
        int id = numeric_keys[k].id;
        packed[plen++] = (unsigned char)((id >> 8) & 0xFF);
        packed[plen++] = (unsigned char)(id & 0xFF);
        packed[plen++] = (unsigned char)((num >> 24) & 0xFF);
        packed[plen++] = (unsigned char)((num >> 16) & 0xFF);
        packed[plen++] = (unsigned char)((num >> 8) & 0xFF);
        packed[plen++] = (unsigned char)(num & 0xFF);
      } else {
        bad = 1;
      }
    }
  }
  {
    sa_cx_jval *value = sa_cx_jassoc(doc, "maxHeaderSize");
    if (!value) value = sa_cx_jassoc(doc, "maxHeaderListSize");
    if (value) {
      uint32_t num;
      if (sa_cx_jnumber(value, &num)) {
        packed[plen++] = 0;
        packed[plen++] = 6;
        packed[plen++] = (unsigned char)((num >> 24) & 0xFF);
        packed[plen++] = (unsigned char)((num >> 16) & 0xFF);
        packed[plen++] = (unsigned char)((num >> 8) & 0xFF);
        packed[plen++] = (unsigned char)(num & 0xFF);
      } else {
        bad = 1;
      }
    }
  }
  {
    static const struct {
      const char *key;
      int id;
    } boolean_keys[2] = {
      { "enablePush", 2 },
      { "enableConnectProtocol", 8 }
    };
    for (int k = 0; k < 2; k++) {
      sa_cx_jval *value = sa_cx_jassoc(doc, boolean_keys[k].key);
      if (!value) continue;
      if (value->jk == 1) {
        int id = boolean_keys[k].id;
        uint32_t num = value->jb ? 1 : 0;
        packed[plen++] = (unsigned char)((id >> 8) & 0xFF);
        packed[plen++] = (unsigned char)(id & 0xFF);
        packed[plen++] = (unsigned char)((num >> 24) & 0xFF);
        packed[plen++] = (unsigned char)((num >> 16) & 0xFF);
        packed[plen++] = (unsigned char)((num >> 8) & 0xFF);
        packed[plen++] = (unsigned char)(num & 0xFF);
      } else {
        bad = 1;
      }
    }
  }
  sa_cx_jfree(doc);
  if (bad) return -22;
  *(uint64_t *)out = sa_cx_probe_new(3, (const char *)packed, plen);
  return 0;
}
static SA_UNUSED int32_t sa_cx_probe_unpacked(void *buf, uint64_t blen,
                                              void *out) {
  if (!out) return -22;
  *(uint64_t *)out = 0;
  if (!buf || (int64_t)blen < 0 || blen % 6 != 0) return -22;
  const unsigned char *b = (const unsigned char *)buf;
  uint64_t count = blen / 6;
  /* each entry expands to at most ~48 chars of JSON */
  uint64_t cap = count * 64 + 32;
  char *fields = malloc((size_t)cap);
  char *custom = malloc((size_t)cap);
  fields[0] = 0;
  custom[0] = 0;
  uint64_t flen = 0, clen = 0;
  int nfields = 0, ncustom = 0;
  for (uint64_t i = 0; i < blen; i += 6) {
    int id = (b[i] << 8) | b[i + 1];
    uint32_t value = ((uint32_t)b[i + 2] << 24) |
                     ((uint32_t)b[i + 3] << 16) |
                     ((uint32_t)b[i + 4] << 8) | (uint32_t)b[i + 5];
    const char *name = 0;
    int is_bool = 0;
    switch (id) {
      case 1: name = "headerTableSize"; break;
      case 2: name = "enablePush"; is_bool = 1; break;
      case 3: name = "maxConcurrentStreams"; break;
      case 4: name = "initialWindowSize"; break;
      case 5: name = "maxFrameSize"; break;
      case 8: name = "enableConnectProtocol"; is_bool = 1; break;
      default: break;
    }
    if (id == 6) {
      flen += (uint64_t)snprintf(
          fields + flen, (size_t)(cap - flen),
          "%s\"maxHeaderSize\":%u,\"maxHeaderListSize\":%u",
          nfields ? "," : "", value, value);
      nfields++;
    } else if (name && is_bool) {
      flen += (uint64_t)snprintf(fields + flen, (size_t)(cap - flen),
                                 "%s\"%s\":%s", nfields ? "," : "",
                                 name, value ? "true" : "false");
      nfields++;
    } else if (name) {
      flen += (uint64_t)snprintf(fields + flen, (size_t)(cap - flen),
                                 "%s\"%s\":%u", nfields ? "," : "",
                                 name, value);
      nfields++;
    } else {
      clen += (uint64_t)snprintf(custom + clen, (size_t)(cap - clen),
                                 "%s\"%d\":%u", ncustom ? "," : "",
                                 id, value);
      ncustom++;
    }
  }
  uint64_t tcap = flen + clen + 32;
  char *text = malloc((size_t)tcap);
  uint64_t tlen;
  if (ncustom == 0) {
    tlen = (uint64_t)snprintf(text, (size_t)tcap, "{%s}", fields);
  } else if (nfields == 0) {
    tlen = (uint64_t)snprintf(text, (size_t)tcap,
                              "{\"customSettings\":{%s}}", custom);
  } else {
    tlen = (uint64_t)snprintf(text, (size_t)tcap,
                              "{%s,\"customSettings\":{%s}}",
                              fields, custom);
  }
  free(fields);
  free(custom);
  *(uint64_t *)out = sa_cx_probe_new(3, text, tlen);
  free(text);
  return 0;
}
|};
  let multipart_present =
    List.exists (fun s -> List.mem s.fname multipart_externs) externs
  in
  let toml_present =
    List.exists (fun s -> List.mem s.fname toml_externs) externs
  in
  let yaml_present =
    List.exists (fun s -> List.mem s.fname yaml_externs) externs
  in
  let compress_present =
    List.exists (fun s -> List.mem s.fname compress_externs) externs
  in
  let cookie_present =
    List.exists (fun s -> List.mem s.fname cookie_externs) externs
  in
  let crypto_present =
    List.exists (fun s -> List.mem s.fname crypto_externs) externs
  in
  if multipart_present || toml_present || yaml_present
     || compress_present || cookie_present || crypto_present then
    emit {|/* Shared next_handle counter (base 100000, append-only,
   never reused): the E-class multipart, toml and yaml families
   and the F-class compress, cookie and crypto_rest families
   allocate from the same sequence as the interpreter
   next_handle, so interleaved handles keep the interpreter
   numbering; distinct from the fs_next counter (base
   1000000). */
static uint64_t sa_nh_next SA_UNUSED = 100000;
static SA_UNUSED uint64_t sa_nh_alloc(void) { return sa_nh_next++; }
|};
  if multipart_present then emit {|/* E-class multipart whole-family core helpers (muse 60634, first
   of multipart/regex/json/toml/yaml; ts not mirrored): all 18
   sa_std_multipart_* names mirrored from lib/interp.ml (boundary
   extraction 1-200, CRLF part grammar, disposition params,
   absent filename/content-type 100 with out_len cleared,
   cap write-out 9, builder escape/finish, buffer trio).
   Handles come from the shared next_handle counter (base
   100000, append-only, never reused) that toml/yaml will reuse;
   it is distinct from the D-class fs_next counter (base
   1000000).  Parsed/builder/buffer are separate tables, so a
   handle from one table misses in the others.  Free marks the
   entry dead and retains its bytes: the interpreter intern_text
   pointers from part_body/buffer_data survive free, and the
   retained copy keeps that observable behaviour (same-text
   pointer identity across handles still differs, as with
   sa_fmt/D-class).  Builder boundary carries pid+counter like
   the interpreter, so only its format/roundtrip is pinned.
   No dependency beyond libc. */
#if defined(_WIN32)
#include <process.h>
#define SA_CX_MP_PID() ((long)_getpid())
#elif defined(__has_include)
# if __has_include(<unistd.h>)
#  include <unistd.h>
#  define SA_CX_MP_PID() ((long)getpid())
# endif
#endif
#ifndef SA_CX_MP_PID
#define SA_CX_MP_PID() (0L)
#endif
typedef struct {
  char *name;
  uint64_t name_len;
  char *filename;
  uint64_t filename_len;
  int has_filename;
  char *ct;
  uint64_t ct_len;
  int has_ct;
  char *headers;
  uint64_t headers_len;
  char *body;
  uint64_t body_len;
} sa_cx_mp_part;
typedef struct {
  uint64_t h;
  int alive;
  sa_cx_mp_part *parts;
  uint64_t n;
} sa_cx_mp_doc;
static sa_cx_mp_doc *sa_cx_mp_docs SA_UNUSED;
static uint64_t sa_cx_mp_docs_n SA_UNUSED;
typedef struct {
  uint64_t h;
  int alive;
  int finished;
  char *boundary;
  uint64_t boundary_len;
  char *body;
  uint64_t body_len;
  uint64_t body_cap;
} sa_cx_mp_builder;
static sa_cx_mp_builder *sa_cx_mp_builders SA_UNUSED;
static uint64_t sa_cx_mp_builders_n SA_UNUSED;
typedef struct {
  uint64_t h;
  int alive;
  char *data;
  uint64_t len;
} sa_cx_mp_buf;
static sa_cx_mp_buf *sa_cx_mp_bufs SA_UNUSED;
static uint64_t sa_cx_mp_bufs_n SA_UNUSED;
static uint64_t sa_cx_mp_bnd_counter SA_UNUSED;
static SA_UNUSED uint64_t sa_cx_mp_input_len(uint64_t len) {
  /* interpreter bytes_of_ptr: len <= 0 (as int64) is empty */
  return (int64_t)len > 0 ? len : 0;
}
static SA_UNUSED char *sa_cx_mp_dup(const char *p, uint64_t len) {
  char *copy = malloc(len ? (size_t)len : 1);
  if (len) memcpy(copy, p, (size_t)len);
  return copy;
}
static SA_UNUSED int64_t sa_cx_mp_find(const char *hay, uint64_t hlen,
                                       const char *needle, uint64_t nlen,
                                       uint64_t start) {
  if (nlen == 0) return (int64_t)start;
  for (uint64_t i = start; i + nlen <= hlen; i++)
    if (memcmp(hay + i, needle, (size_t)nlen) == 0) return (int64_t)i;
  return -1;
}
static SA_UNUSED char sa_cx_mp_lower(char c) {
  return (c >= 'A' && c <= 'Z') ? (char)(c - 'A' + 'a') : c;
}
/* mp_header_value: first line whose trimmed name matches
   case-insensitively; value trimmed of space/tab.  Returns 1 and
   the value range within headers, or 0. */
static SA_UNUSED int sa_cx_mp_header_value(const char *headers,
                                           uint64_t hlen,
                                           const char *name,
                                           uint64_t nlen,
                                           uint64_t *voff,
                                           uint64_t *vlen) {
  uint64_t start = 0;
  while (start <= hlen) {
    uint64_t end = start;
    while (end < hlen && headers[end] != '\n') end++;
    uint64_t lend = end;
    if (lend > start && headers[lend - 1] == '\r') lend--;
    uint64_t ci = start;
    while (ci < lend && headers[ci] != ':') ci++;
    if (ci < lend) {
      uint64_t lo = start, hi = ci;
      while (lo < hi && (headers[lo] == ' ' || headers[lo] == '\t')) lo++;
      while (hi > lo && (headers[hi - 1] == ' ' || headers[hi - 1] == '\t'))
        hi--;
      if (hi - lo == nlen) {
        uint64_t k = 0;
        while (k < nlen &&
               sa_cx_mp_lower(headers[lo + k]) == sa_cx_mp_lower(name[k]))
          k++;
        if (k == nlen) {
          uint64_t vlo = ci + 1, vhi = lend;
          while (vlo < vhi && (headers[vlo] == ' ' || headers[vlo] == '\t'))
            vlo++;
          while (vhi > vlo &&
                 (headers[vhi - 1] == ' ' || headers[vhi - 1] == '\t'))
            vhi--;
          *voff = vlo;
          *vlen = vhi - vlo;
          return 1;
        }
      }
    }
    if (end >= hlen) break;
    start = end + 1;
  }
  return 0;
}
/* mp_disposition_param: substring search with the interpreter's
   preceding-char and '=' rules; quoted values end at the next
   quote (no escape processing), bare values at ;/space/tab. */
static SA_UNUSED int sa_cx_mp_disp_param(const char *disp, uint64_t dlen,
                                         const char *param, uint64_t plen,
                                         uint64_t *voff, uint64_t *vlen) {
  uint64_t start = 0;
  for (;;) {
    if (start + plen > dlen) return 0;
    int64_t found = sa_cx_mp_find(disp, dlen, param, plen, start);
    if (found < 0) return 0;
    uint64_t i = (uint64_t)found;
    if (i > 0 && disp[i - 1] != ';' && disp[i - 1] != ' ' &&
        disp[i - 1] != '\t') {
      start = i + plen;
      continue;
    }
    uint64_t j = i + plen;
    while (j < dlen && (disp[j] == ' ' || disp[j] == '\t')) j++;
    if (j >= dlen || disp[j] != '=') {
      start = i + plen;
      continue;
    }
    j++;
    while (j < dlen && (disp[j] == ' ' || disp[j] == '\t')) j++;
    if (j < dlen && disp[j] == '"') {
      uint64_t k = j + 1;
      while (k < dlen && disp[k] != '"') k++;
      if (k >= dlen) return 0;
      *voff = j + 1;
      *vlen = k - j - 1;
      return 1;
    }
    uint64_t k = j;
    while (k < dlen && disp[k] != ';' && disp[k] != ' ' && disp[k] != '\t')
      k++;
    *voff = j;
    *vlen = k - j;
    return 1;
  }
}
/* mp_extract_boundary: first "boundary=" wins (quoted or bare
   token), else a bare boundary text with no '/' or ';'. */
static SA_UNUSED int sa_cx_mp_extract_boundary(const char *ct, uint64_t clen,
                                               uint64_t *boff,
                                               uint64_t *blen) {
  int64_t found = sa_cx_mp_find(ct, clen, "boundary=", 9, 0);
  if (found < 0) {
    for (uint64_t i = 0; i < clen; i++)
      if (ct[i] == '/' || ct[i] == ';') return 0;
    uint64_t lo = 0, hi = clen;
    while (lo < hi && (ct[lo] == ' ' || ct[lo] == '\t' || ct[lo] == '\r' ||
                       ct[lo] == '\n'))
      lo++;
    while (hi > lo && (ct[hi - 1] == ' ' || ct[hi - 1] == '\t' ||
                       ct[hi - 1] == '\r' || ct[hi - 1] == '\n'))
      hi--;
    if (hi == lo) return 0;
    *boff = lo;
    *blen = hi - lo;
    return 1;
  }
  uint64_t lo = (uint64_t)found + 9, hi = clen;
  while (lo < hi && (ct[lo] == ' ' || ct[lo] == '\t')) lo++;
  while (hi > lo && (ct[hi - 1] == ' ' || ct[hi - 1] == '\t')) hi--;
  if (lo < hi && ct[lo] == '"') {
    uint64_t j = lo + 1;
    while (j < hi && ct[j] != '"') j++;
    if (j >= hi) return 0;
    *boff = lo + 1;
    *blen = j - lo - 1;
    return 1;
  }
  uint64_t k = lo;
  while (k < hi && ct[k] != ';' && ct[k] != ' ' && ct[k] != '\t' &&
         ct[k] != '\r' && ct[k] != '\n')
    k++;
  *boff = lo;
  *blen = k - lo;
  return 1;
}
/* mp_write_out: out_len written first, cap short returns 9 with
   out untouched, null out with cap enough returns 0. */
static SA_UNUSED int32_t sa_cx_mp_write_out(const char *data, uint64_t len,
                                            void *out, uint64_t cap,
                                            void *out_len) {
  *(uint64_t *)out_len = len;
  if ((int64_t)cap < (int64_t)len) return 9;
  if (out && len) memcpy(out, data, (size_t)len);
  return 0;
}
static SA_UNUSED sa_cx_mp_doc *sa_cx_mp_find_doc(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_mp_docs_n; i++)
    if (sa_cx_mp_docs[i].alive && sa_cx_mp_docs[i].h == h)
      return &sa_cx_mp_docs[i];
  return 0;
}
static SA_UNUSED sa_cx_mp_builder *sa_cx_mp_find_builder(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_mp_builders_n; i++)
    if (sa_cx_mp_builders[i].alive && sa_cx_mp_builders[i].h == h)
      return &sa_cx_mp_builders[i];
  return 0;
}
static SA_UNUSED sa_cx_mp_buf *sa_cx_mp_find_buf(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_mp_bufs_n; i++)
    if (sa_cx_mp_bufs[i].alive && sa_cx_mp_bufs[i].h == h)
      return &sa_cx_mp_bufs[i];
  return 0;
}
static SA_UNUSED sa_cx_mp_part *sa_cx_mp_part_at(uint64_t h, uint64_t idx) {
  sa_cx_mp_doc *d = sa_cx_mp_find_doc(h);
  if (!d || (int64_t)idx < 0 || idx >= d->n) return 0;
  return &d->parts[idx];
}
static SA_UNUSED int32_t sa_cx_mp_parse(void *body, uint64_t body_len,
                                        void *ct, uint64_t ct_len,
                                        void *out) {
  uint64_t blen = sa_cx_mp_input_len(body_len);
  uint64_t clen = sa_cx_mp_input_len(ct_len);
  /* snapshot inputs before clearing out, like the interpreter's
     string reads (out may alias body/ct) */
  char *bcopy = sa_cx_mp_dup((const char *)body, blen);
  char *ccopy = sa_cx_mp_dup((const char *)ct, clen);
  *(uint64_t *)out = 0;
  uint64_t boff, bound_len;
  if (!sa_cx_mp_extract_boundary(ccopy, clen, &boff, &bound_len) ||
      bound_len == 0 || bound_len > 200) {
    free(bcopy);
    free(ccopy);
    return 1;
  }
  uint64_t delim_len = bound_len + 2;
  char *delim = malloc((size_t)delim_len);
  delim[0] = '-';
  delim[1] = '-';
  memcpy(delim + 2, ccopy + boff, (size_t)bound_len);
  sa_cx_mp_part *parts = 0;
  uint64_t nparts = 0;
  int bad = 0;
  int64_t first = sa_cx_mp_find(bcopy, blen, delim, delim_len, 0);
  if (first < 0) bad = 1;
  uint64_t cursor = bad ? 0 : (uint64_t)first + delim_len;
  while (!bad) {
    if (cursor + 2 <= blen && bcopy[cursor] == '-' &&
        bcopy[cursor + 1] == '-')
      break;
    if (cursor + 2 > blen || bcopy[cursor] != '\r' ||
        bcopy[cursor + 1] != '\n') {
      bad = 1;
      break;
    }
    cursor += 2;
    int64_t hend = sa_cx_mp_find(bcopy, blen, "\r\n\r\n", 4, cursor);
    if (hend < 0) {
      bad = 1;
      break;
    }
    uint64_t hoff = cursor, hlen = (uint64_t)hend - cursor;
    uint64_t cstart = (uint64_t)hend + 4;
    int64_t ndelim = sa_cx_mp_find(bcopy, blen, delim, delim_len, cstart);
    if (ndelim < 0) {
      bad = 1;
      break;
    }
    uint64_t cend = (uint64_t)ndelim;
    if (cend >= cstart + 2 && bcopy[cend - 2] == '\r' &&
        bcopy[cend - 1] == '\n')
      cend -= 2;
    uint64_t doff, dlen, noff, nlen;
    if (!sa_cx_mp_header_value(bcopy + hoff, hlen, "content-disposition",
                               19, &doff, &dlen) ||
        !sa_cx_mp_disp_param(bcopy + hoff + doff, dlen, "name", 4, &noff,
                             &nlen)) {
      bad = 1;
      break;
    }
    uint64_t foff, flen, coff, ctlen2;
    int has_filename = sa_cx_mp_disp_param(bcopy + hoff + doff, dlen,
                                           "filename", 8, &foff, &flen);
    int has_ct = sa_cx_mp_header_value(bcopy + hoff, hlen, "content-type",
                                       12, &coff, &ctlen2);
    parts = realloc(parts, (nparts + 1) * sizeof(sa_cx_mp_part));
    sa_cx_mp_part *p = &parts[nparts];
    p->name = sa_cx_mp_dup(bcopy + hoff + doff + noff, nlen);
    p->name_len = nlen;
    p->has_filename = has_filename;
    p->filename =
        has_filename ? sa_cx_mp_dup(bcopy + hoff + doff + foff, flen) : 0;
    p->filename_len = has_filename ? flen : 0;
    p->has_ct = has_ct;
    p->ct = has_ct ? sa_cx_mp_dup(bcopy + hoff + coff, ctlen2) : 0;
    p->ct_len = has_ct ? ctlen2 : 0;
    p->headers = sa_cx_mp_dup(bcopy + hoff, hlen);
    p->headers_len = hlen;
    p->body = sa_cx_mp_dup(bcopy + cstart, cend - cstart);
    p->body_len = cend - cstart;
    nparts++;
    cursor = (uint64_t)ndelim + delim_len;
  }
  free(delim);
  free(bcopy);
  free(ccopy);
  if (bad) {
    for (uint64_t i = 0; i < nparts; i++) {
      free(parts[i].name);
      free(parts[i].filename);
      free(parts[i].ct);
      free(parts[i].headers);
      free(parts[i].body);
    }
    free(parts);
    return 1;
  }
  sa_cx_mp_docs =
      realloc(sa_cx_mp_docs, (sa_cx_mp_docs_n + 1) * sizeof(sa_cx_mp_doc));
  uint64_t h = sa_nh_alloc();
  sa_cx_mp_docs[sa_cx_mp_docs_n].h = h;
  sa_cx_mp_docs[sa_cx_mp_docs_n].alive = 1;
  sa_cx_mp_docs[sa_cx_mp_docs_n].parts = parts;
  sa_cx_mp_docs[sa_cx_mp_docs_n].n = nparts;
  sa_cx_mp_docs_n++;
  *(uint64_t *)out = h;
  return 0;
}
static SA_UNUSED int32_t sa_cx_mp_free_doc(uint64_t h) {
  sa_cx_mp_doc *d = sa_cx_mp_find_doc(h);
  if (!d) return 2;
  d->alive = 0;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_mp_count(uint64_t h) {
  sa_cx_mp_doc *d = sa_cx_mp_find_doc(h);
  return d ? d->n : 0;
}
static SA_UNUSED int32_t sa_cx_mp_part_field(int which, uint64_t h,
                                             uint64_t idx, void *out,
                                             uint64_t cap, void *out_len) {
  sa_cx_mp_part *p = sa_cx_mp_part_at(h, idx);
  if (!p) return 3;
  if (which == 0)
    return sa_cx_mp_write_out(p->name, p->name_len, out, cap, out_len);
  if (which == 1) {
    if (!p->has_filename) {
      *(uint64_t *)out_len = 0;
      return 100;
    }
    return sa_cx_mp_write_out(p->filename, p->filename_len, out, cap,
                              out_len);
  }
  if (!p->has_ct) {
    *(uint64_t *)out_len = 0;
    return 100;
  }
  return sa_cx_mp_write_out(p->ct, p->ct_len, out, cap, out_len);
}
static SA_UNUSED int32_t sa_cx_mp_part_header(uint64_t h, uint64_t idx,
                                              void *name, uint64_t name_len,
                                              void *out, uint64_t cap,
                                              void *out_len) {
  /* interpreter reads the header name before the part lookup */
  uint64_t nlen = sa_cx_mp_input_len(name_len);
  char *ncopy = sa_cx_mp_dup((const char *)name, nlen);
  sa_cx_mp_part *p = sa_cx_mp_part_at(h, idx);
  if (!p) {
    free(ncopy);
    return 3;
  }
  uint64_t voff, vlen;
  if (!sa_cx_mp_header_value(p->headers, p->headers_len, ncopy, nlen,
                             &voff, &vlen)) {
    free(ncopy);
    return 3;
  }
  int32_t r = sa_cx_mp_write_out(p->headers + voff, vlen, out, cap, out_len);
  free(ncopy);
  return r;
}
static SA_UNUSED int32_t sa_cx_mp_part_body(uint64_t h, uint64_t idx,
                                            void *out_ptr, void *out_len) {
  sa_cx_mp_part *p = sa_cx_mp_part_at(h, idx);
  if (!p) return 3;
  *(void **)out_ptr = (void *)p->body;
  *(uint64_t *)out_len = p->body_len;
  return 0;
}
static SA_UNUSED int32_t sa_cx_mp_builder_new(void *out) {
  uint64_t n = sa_cx_mp_bnd_counter++;
  char *boundary = malloc(64);
  int bl = snprintf(boundary, 64, "----sa-std-multipart-%ld-%llu",
                    SA_CX_MP_PID(), (unsigned long long)n);
  sa_cx_mp_builders = realloc(sa_cx_mp_builders,
                              (sa_cx_mp_builders_n + 1) *
                                  sizeof(sa_cx_mp_builder));
  uint64_t h = sa_nh_alloc();
  sa_cx_mp_builder *b = &sa_cx_mp_builders[sa_cx_mp_builders_n];
  b->h = h;
  b->alive = 1;
  b->finished = 0;
  b->boundary = boundary;
  b->boundary_len = bl > 0 ? (uint64_t)bl : 0;
  b->body = malloc(1);
  b->body_len = 0;
  b->body_cap = 1;
  sa_cx_mp_builders_n++;
  *(uint64_t *)out = h;
  return 0;
}
static SA_UNUSED int32_t sa_cx_mp_builder_free(uint64_t h) {
  sa_cx_mp_builder *b = sa_cx_mp_find_builder(h);
  if (!b) return 2;
  b->alive = 0;
  return 0;
}
static SA_UNUSED void sa_cx_mp_append(sa_cx_mp_builder *b, const char *data,
                                      uint64_t len) {
  if (b->body_len + len > b->body_cap) {
    uint64_t cap = b->body_cap ? b->body_cap : 1;
    while (cap < b->body_len + len) cap *= 2;
    b->body = realloc(b->body, (size_t)cap);
    b->body_cap = cap;
  }
  if (len) memcpy(b->body + b->body_len, data, (size_t)len);
  b->body_len += len;
}
static SA_UNUSED void sa_cx_mp_append_escaped(sa_cx_mp_builder *b,
                                              const char *data,
                                              uint64_t len) {
  /* mp_escape_quoted: quote/backslash get a backslash prefix,
     CR/LF are dropped */
  for (uint64_t i = 0; i < len; i++) {
    char c = data[i];
    if (c == '"' || c == '\\') sa_cx_mp_append(b, "\\", 1);
    if (c != '\r' && c != '\n') sa_cx_mp_append(b, &c, 1);
  }
}
static SA_UNUSED int32_t sa_cx_mp_add_field(uint64_t h, void *name,
                                            uint64_t name_len, void *val,
                                            uint64_t val_len) {
  sa_cx_mp_builder *b = sa_cx_mp_find_builder(h);
  if (!b) return 2;
  if (b->finished) return 1;
  uint64_t nlen = sa_cx_mp_input_len(name_len);
  uint64_t vlen = sa_cx_mp_input_len(val_len);
  char *ncopy = sa_cx_mp_dup((const char *)name, nlen);
  char *vcopy = sa_cx_mp_dup((const char *)val, vlen);
  sa_cx_mp_append(b, "--", 2);
  sa_cx_mp_append(b, b->boundary, b->boundary_len);
  sa_cx_mp_append(b, "\r\nContent-Disposition: form-data; name=\"", 40);
  sa_cx_mp_append_escaped(b, ncopy, nlen);
  sa_cx_mp_append(b, "\"\r\n\r\n", 5);
  sa_cx_mp_append(b, vcopy, vlen);
  sa_cx_mp_append(b, "\r\n", 2);
  free(ncopy);
  free(vcopy);
  return 0;
}
static SA_UNUSED int32_t sa_cx_mp_add_file(uint64_t h, void *name,
                                           uint64_t name_len, void *file,
                                           uint64_t file_len, void *ct,
                                           uint64_t ct_len, void *data,
                                           uint64_t data_len) {
  sa_cx_mp_builder *b = sa_cx_mp_find_builder(h);
  if (!b) return 2;
  if (b->finished) return 1;
  uint64_t nlen = sa_cx_mp_input_len(name_len);
  uint64_t flen = sa_cx_mp_input_len(file_len);
  uint64_t clen = sa_cx_mp_input_len(ct_len);
  uint64_t dlen = sa_cx_mp_input_len(data_len);
  char *ncopy = sa_cx_mp_dup((const char *)name, nlen);
  char *fcopy = sa_cx_mp_dup((const char *)file, flen);
  char *ccopy = sa_cx_mp_dup((const char *)ct, clen);
  char *dcopy = sa_cx_mp_dup((const char *)data, dlen);
  sa_cx_mp_append(b, "--", 2);
  sa_cx_mp_append(b, b->boundary, b->boundary_len);
  sa_cx_mp_append(b, "\r\nContent-Disposition: form-data; name=\"", 40);
  sa_cx_mp_append_escaped(b, ncopy, nlen);
  sa_cx_mp_append(b, "\"; filename=\"", 13);
  sa_cx_mp_append_escaped(b, fcopy, flen);
  sa_cx_mp_append(b, "\"\r\nContent-Type: ", 17);
  sa_cx_mp_append(b, ccopy, clen);
  sa_cx_mp_append(b, "\r\n\r\n", 4);
  sa_cx_mp_append(b, dcopy, dlen);
  sa_cx_mp_append(b, "\r\n", 2);
  free(ncopy);
  free(fcopy);
  free(ccopy);
  free(dcopy);
  return 0;
}
static SA_UNUSED int32_t sa_cx_mp_builder_boundary(uint64_t h, void *out,
                                                   uint64_t cap,
                                                   void *out_len) {
  sa_cx_mp_builder *b = sa_cx_mp_find_builder(h);
  if (!b) return 2;
  return sa_cx_mp_write_out(b->boundary, b->boundary_len, out, cap, out_len);
}
static SA_UNUSED int32_t sa_cx_mp_builder_content_type(uint64_t h, void *out,
                                                       uint64_t cap,
                                                       void *out_len) {
  sa_cx_mp_builder *b = sa_cx_mp_find_builder(h);
  if (!b) return 2;
  uint64_t len = 30 + b->boundary_len;
  char *text = malloc((size_t)len);
  memcpy(text, "multipart/form-data; boundary=", 30);
  memcpy(text + 30, b->boundary, (size_t)b->boundary_len);
  int32_t r = sa_cx_mp_write_out(text, len, out, cap, out_len);
  free(text);
  return r;
}
static SA_UNUSED int32_t sa_cx_mp_builder_finish(uint64_t h, void *out) {
  *(uint64_t *)out = 0;
  sa_cx_mp_builder *b = sa_cx_mp_find_builder(h);
  if (!b) return 2;
  if (b->finished) return 1;
  b->finished = 1;
  uint64_t len = b->body_len + 2 + b->boundary_len + 4;
  char *bytes = malloc((size_t)len);
  memcpy(bytes, b->body, (size_t)b->body_len);
  memcpy(bytes + b->body_len, "--", 2);
  memcpy(bytes + b->body_len + 2, b->boundary, (size_t)b->boundary_len);
  memcpy(bytes + b->body_len + 2 + b->boundary_len, "--\r\n", 4);
  sa_cx_mp_bufs =
      realloc(sa_cx_mp_bufs, (sa_cx_mp_bufs_n + 1) * sizeof(sa_cx_mp_buf));
  uint64_t bh = sa_nh_alloc();
  sa_cx_mp_bufs[sa_cx_mp_bufs_n].h = bh;
  sa_cx_mp_bufs[sa_cx_mp_bufs_n].alive = 1;
  sa_cx_mp_bufs[sa_cx_mp_bufs_n].data = bytes;
  sa_cx_mp_bufs[sa_cx_mp_bufs_n].len = len;
  sa_cx_mp_bufs_n++;
  *(uint64_t *)out = bh;
  return 0;
}
static SA_UNUSED void *sa_cx_mp_buffer_data(uint64_t h) {
  sa_cx_mp_buf *b = sa_cx_mp_find_buf(h);
  return b ? (void *)b->data : (void *)0;
}
static SA_UNUSED uint64_t sa_cx_mp_buffer_len(uint64_t h) {
  sa_cx_mp_buf *b = sa_cx_mp_find_buf(h);
  return b ? b->len : 0;
}
static SA_UNUSED int32_t sa_cx_mp_buffer_free(uint64_t h) {
  sa_cx_mp_buf *b = sa_cx_mp_find_buf(h);
  if (!b) return 2;
  b->alive = 0;
  return 0;
}
|};
  if regex_present then emit {|/* E-class regex whole-family core helpers (muse 60634, second
   of multipart/regex/json/toml/yaml; ts not mirrored): all 22
   sa_regex_* names mirrored from lib/interp.ml.  The engine is
   the interpreter's own BRE/ERE parser (flags bit0=ERE,
   bit1=icase, bit2=newline; backref, word boundaries, POSIX
   classes incl. the first-name-char-eaten quirk, interval
   bounds 255) compiled to the same instruction VM (greedy
   split preference, caps save/restore, 2000000 step cap per
   start position); no POSIX regcomp.  Handles come from the
   shared fs_next counter (base 1000000, shared with the
   D-class probe family, append-only, never reused).
   Regex/match/list/split/buffer are separate tables, so a
   handle from one table misses in the others.  Free marks the
   entry dead and retains its bytes: the interpreter intern_text
   pointers from group_ptr/split_ptr/buffer_data survive free,
   and the retained copy keeps that observable behaviour
   (same-text pointer identity across handles still differs, as
   with sa_fmt/D-class).  Pattern is truncated at the first
   NUL; text containing NUL is rejected with the no-match
   code 0.  The executor is the iterative form of the
   interpreter recursive run (explicit backtrack stack), so
   empty-loop patterns terminate at the step cap with
   no-match instead of overflowing either stack; parser and
   compiler recursion carry depth guards returning compile
   failure where the interpreter catches Stack_overflow.
   No dependency beyond libc. */
enum {
  SA_CX_RX_CHAR, SA_CX_RX_ANY, SA_CX_RX_CLASS, SA_CX_RX_BOL,
  SA_CX_RX_EOL, SA_CX_RX_SAVE, SA_CX_RX_SPLIT, SA_CX_RX_JMP,
  SA_CX_RX_MATCH, SA_CX_RX_BACKREF, SA_CX_RX_WB
};
typedef struct {
  int op;
  int a;
  int b;
  unsigned char ch;
  unsigned char bm[32];
} sa_cx_rx_inst;
typedef struct {
  uint64_t h;
  int alive;
  sa_cx_rx_inst *insts;
  uint64_t n;
  int ngroups;
  int icase;
  int newline;
} sa_cx_rx_prog;
static sa_cx_rx_prog *sa_cx_rx_progs SA_UNUSED;
static uint64_t sa_cx_rx_progs_n SA_UNUSED;
typedef struct {
  uint64_t h;
  int alive;
  char *text;
  uint64_t tlen;
  int ngroups;
  int64_t *gs;
  int64_t *ge;
  char **gptr;
} sa_cx_rx_match;
static sa_cx_rx_match *sa_cx_rx_matches SA_UNUSED;
static uint64_t sa_cx_rx_matches_n SA_UNUSED;
typedef struct {
  uint64_t h;
  int alive;
  char *text;
  uint64_t tlen;
  int ngroups;
  uint64_t n;
  int64_t *gs;
  int64_t *ge;
} sa_cx_rx_list;
static sa_cx_rx_list *sa_cx_rx_lists SA_UNUSED;
static uint64_t sa_cx_rx_lists_n SA_UNUSED;
typedef struct {
  uint64_t h;
  int alive;
  char *text;
  uint64_t tlen;
  uint64_t n;
  int64_t *ps;
  int64_t *pe;
  char **pptr;
} sa_cx_rx_split;
static sa_cx_rx_split *sa_cx_rx_splits SA_UNUSED;
static uint64_t sa_cx_rx_splits_n SA_UNUSED;
typedef struct {
  uint64_t h;
  int alive;
  char *data;
  uint64_t len;
} sa_cx_rx_buf;
static sa_cx_rx_buf *sa_cx_rx_bufs SA_UNUSED;
static uint64_t sa_cx_rx_bufs_n SA_UNUSED;
static SA_UNUSED sa_cx_rx_prog *sa_cx_rx_find_prog(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_rx_progs_n; i++)
    if (sa_cx_rx_progs[i].alive && sa_cx_rx_progs[i].h == h)
      return &sa_cx_rx_progs[i];
  return 0;
}
static SA_UNUSED sa_cx_rx_match *sa_cx_rx_find_match(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_rx_matches_n; i++)
    if (sa_cx_rx_matches[i].alive && sa_cx_rx_matches[i].h == h)
      return &sa_cx_rx_matches[i];
  return 0;
}
static SA_UNUSED sa_cx_rx_list *sa_cx_rx_find_list(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_rx_lists_n; i++)
    if (sa_cx_rx_lists[i].alive && sa_cx_rx_lists[i].h == h)
      return &sa_cx_rx_lists[i];
  return 0;
}
static SA_UNUSED sa_cx_rx_split *sa_cx_rx_find_split(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_rx_splits_n; i++)
    if (sa_cx_rx_splits[i].alive && sa_cx_rx_splits[i].h == h)
      return &sa_cx_rx_splits[i];
  return 0;
}
static SA_UNUSED sa_cx_rx_buf *sa_cx_rx_find_buf(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_rx_bufs_n; i++)
    if (sa_cx_rx_bufs[i].alive && sa_cx_rx_bufs[i].h == h)
      return &sa_cx_rx_bufs[i];
  return 0;
}
/* Snapshot an input byte string like the interpreter
   bytes_of_ptr: len <= 0 is empty (null pointer legal), len > 0
   with a null pointer fails.  truncate_nul stops the pattern at
   its first NUL; reject_nul fails text containing NUL. */
static SA_UNUSED int sa_cx_rx_input(void *ptr, int64_t len,
                                    int truncate_nul, int reject_nul,
                                    char **out, uint64_t *out_len) {
  *out = 0;
  *out_len = 0;
  if (len <= 0) {
    *out = malloc(1);
    if (!*out) return 0;
    (*out)[0] = 0;
    return 1;
  }
  if (!ptr || len > (int64_t)1 << 62) return 0;
  const unsigned char *p = (const unsigned char *)ptr;
  uint64_t n = (uint64_t)len;
  if (truncate_nul || reject_nul) {
    uint64_t i = 0;
    while (i < n && p[i] != 0) i++;
    if (i < n) {
      if (reject_nul) return 0;
      n = i;
    }
  }
  char *copy = malloc((size_t)n + 1);
  if (!copy) return 0;
  if (n) memcpy(copy, p, (size_t)n);
  copy[n] = 0;
  *out = copy;
  *out_len = n;
  return 1;
}
/* --- parser: AST pool mirroring rx_parse_pattern --- */
enum {
  SA_CX_RA_EMPTY, SA_CX_RA_CHAR, SA_CX_RA_ANY, SA_CX_RA_CLASS,
  SA_CX_RA_BOL, SA_CX_RA_EOL, SA_CX_RA_GROUP, SA_CX_RA_CONCAT,
  SA_CX_RA_ALT, SA_CX_RA_REPEAT, SA_CX_RA_BACKREF, SA_CX_RA_WB
};
typedef struct {
  int kind;
  int a;
  int b;
  int64_t lo;
  int64_t hi;
  unsigned char ch;
  unsigned char bm[32];
} sa_cx_rx_ast;
typedef struct {
  const unsigned char *s;
  uint64_t n;
  uint64_t pos;
  int ngroups;
  int extended;
  int newline;
  int err;
  int depth;
  sa_cx_rx_ast *pool;
  uint64_t pn;
  uint64_t pcap;
} sa_cx_rx_parser;
static SA_UNUSED int sa_cx_rx_node(sa_cx_rx_parser *p, int kind) {
  if (p->pn == p->pcap) {
    p->pcap = p->pcap ? p->pcap * 2 : 64;
    p->pool = realloc(p->pool, (size_t)p->pcap * sizeof(sa_cx_rx_ast));
    if (!p->pool) { p->err = 1; return 0; }
  }
  int idx = (int)p->pn++;
  memset(&p->pool[idx], 0, sizeof(sa_cx_rx_ast));
  p->pool[idx].kind = kind;
  return idx;
}
static SA_UNUSED int sa_cx_rx_peek(sa_cx_rx_parser *p) {
  return p->pos < p->n ? p->s[p->pos] : -1;
}
static SA_UNUSED int sa_cx_rx_peek2(sa_cx_rx_parser *p) {
  return p->pos + 1 < p->n ? p->s[p->pos + 1] : -1;
}
static SA_UNUSED int sa_cx_rx_bump(sa_cx_rx_parser *p) {
  return p->pos < p->n ? p->s[p->pos++] : -1;
}
static SA_UNUSED int sa_cx_rx_is_alt_sep(sa_cx_rx_parser *p) {
  int c = sa_cx_rx_peek(p);
  if (p->extended) return c == '|';
  return c == '\\' && sa_cx_rx_peek2(p) == '|';
}
static SA_UNUSED int sa_cx_rx_is_group_close(sa_cx_rx_parser *p) {
  int c = sa_cx_rx_peek(p);
  if (p->extended) return c == ')';
  return c == '\\' && sa_cx_rx_peek2(p) == ')';
}
static SA_UNUSED int sa_cx_rx_class_pred(const unsigned char *name,
                                         uint64_t nlen, int c) {
  /* returns -1 for an unknown class name (compile error) */
  struct { const char *name; int id; } tab[] = {
    { "alpha", 0 }, { "digit", 1 }, { "alnum", 2 }, { "upper", 3 },
    { "lower", 4 }, { "space", 5 }, { "blank", 6 }, { "punct", 7 },
    { "cntrl", 8 }, { "xdigit", 9 }, { "graph", 10 }, { "print", 11 }
  };
  int id = -1;
  for (uint64_t i = 0; i < sizeof(tab) / sizeof(tab[0]); i++) {
    uint64_t j = 0;
    while (tab[i].name[j] && j < nlen && tab[i].name[j] == name[j]) j++;
    if (j == nlen && tab[i].name[j] == 0) { id = tab[i].id; break; }
  }
  if (id < 0) return -1;
  switch (id) {
  case 0: return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
  case 1: return c >= '0' && c <= '9';
  case 2: return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                 (c >= '0' && c <= '9');
  case 3: return c >= 'A' && c <= 'Z';
  case 4: return c >= 'a' && c <= 'z';
  case 5: return c == ' ' || c == '\t' || c == '\n' || c == 12 || c == 13;
  case 6: return c == ' ' || c == '\t';
  case 7: return (c >= 33 && c <= 47) || (c >= 58 && c <= 64) ||
                 (c >= 91 && c <= 96) || (c >= 123 && c <= 126);
  case 8: return c < 32 || c == 127;
  case 9: return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') ||
                 (c >= 'A' && c <= 'F');
  case 10: return c >= 33 && c <= 126;
  default: return c >= 32 && c <= 126;
  }
}
static SA_UNUSED void sa_cx_rx_bm_set(unsigned char *bm, int code) {
  bm[code / 8] |= (unsigned char)(1 << (code & 7));
}
static SA_UNUSED void sa_cx_rx_word_bm(unsigned char *bm, int neg) {
  memset(bm, 0, 32);
  for (int code = 0; code < 256; code++) {
    int is = (code >= 'a' && code <= 'z') ||
             (code >= 'A' && code <= 'Z') ||
             (code >= '0' && code <= '9') || code == '_';
    if (is != neg) sa_cx_rx_bm_set(bm, code);
  }
}
static SA_UNUSED void sa_cx_rx_space_bm(unsigned char *bm, int neg) {
  memset(bm, 0, 32);
  for (int code = 0; code < 256; code++) {
    int is = code == ' ' || code == '\t' || code == '\n' ||
             code == 11 || code == 12 || code == 13;
    if (is != neg) sa_cx_rx_bm_set(bm, code);
  }
}
static SA_UNUSED int sa_cx_rx_parse_alt(sa_cx_rx_parser *p);
static SA_UNUSED void sa_cx_rx_parse_class_item(sa_cx_rx_parser *p,
                                                unsigned char *bm) {
  int c1 = sa_cx_rx_bump(p);
  if (c1 < 0) { p->err = 1; return; }
  if (c1 == '[' && sa_cx_rx_peek(p) == ':') {
    /* POSIX class [:name:]; the interpreter advances two past
       the ':' position, eating the first name character, so
       [[:digit:]] is an unknown class and [[:ddigit:]] is
       digit.  Mirrored verbatim. */
    p->pos += 2;
    uint64_t start = p->pos;
    uint64_t i = start;
    for (;;) {
      if (i + 1 >= p->n) { p->err = 1; return; }
      if (p->s[i] == ':' && p->s[i + 1] == ']') break;
      i++;
    }
    for (int code = 0; code < 256; code++) {
      int r = sa_cx_rx_class_pred(p->s + start, i - start, code);
      if (r < 0) { p->err = 1; return; }
      if (r) sa_cx_rx_bm_set(bm, code);
    }
    p->pos = i + 2;
  } else if (c1 == '[' &&
             (sa_cx_rx_peek(p) == '.' || sa_cx_rx_peek(p) == '=')) {
    p->pos++;
    int x = sa_cx_rx_bump(p);
    if (x < 0) { p->err = 1; return; }
    sa_cx_rx_bm_set(bm, x);
    if (sa_cx_rx_bump(p) < 0 || sa_cx_rx_bump(p) < 0) p->err = 1;
  } else if (sa_cx_rx_peek(p) == '-') {
    p->pos++;
    int c2 = sa_cx_rx_peek(p);
    if (c2 == ']') {
      sa_cx_rx_bm_set(bm, c1);
      sa_cx_rx_bm_set(bm, '-');
    } else if (c2 >= 0) {
      p->pos++;
      if (c2 < c1) { p->err = 1; return; }
      for (int code = c1; code <= c2; code++) sa_cx_rx_bm_set(bm, code);
    } else p->err = 1;
  } else sa_cx_rx_bm_set(bm, c1);
}
static SA_UNUSED int sa_cx_rx_parse_class(sa_cx_rx_parser *p) {
  unsigned char bm[32];
  memset(bm, 0, 32);
  int negate = 0;
  if (sa_cx_rx_peek(p) == '^') { negate = 1; p->pos++; }
  int first = 1;
  for (;;) {
    int c = sa_cx_rx_peek(p);
    if (c < 0) { p->err = 1; return 0; }
    if (c == ']' && !first) { p->pos++; break; }
    first = 0;
    sa_cx_rx_parse_class_item(p, bm);
    if (p->err) return 0;
  }
  if (negate) {
    for (int i = 0; i < 32; i++) bm[i] = (unsigned char)(255 - bm[i]);
    if (p->newline) bm[10 / 8] &= (unsigned char)(255 - (1 << (10 & 7)));
  }
  int node = sa_cx_rx_node(p, SA_CX_RA_CLASS);
  memcpy(p->pool[node].bm, bm, 32);
  return node;
}
static SA_UNUSED int sa_cx_rx_escape_node(sa_cx_rx_parser *p, int c2) {
  int node;
  if (c2 >= '1' && c2 <= '9') {
    int g = c2 - '0';
    if (g > p->ngroups) { p->err = 1; return 0; }
    node = sa_cx_rx_node(p, SA_CX_RA_BACKREF);
    p->pool[node].a = g;
    return node;
  }
  switch (c2) {
  case 'b': case 'B': case '<': case '>': {
    node = sa_cx_rx_node(p, SA_CX_RA_WB);
    p->pool[node].a = c2 == 'b' ? 0 : c2 == 'B' ? 1 : c2 == '<' ? 2 : 3;
    return node;
  }
  case 'w': case 'W':
    node = sa_cx_rx_node(p, SA_CX_RA_CLASS);
    sa_cx_rx_word_bm(p->pool[node].bm, c2 == 'W');
    return node;
  case 's': case 'S':
    node = sa_cx_rx_node(p, SA_CX_RA_CLASS);
    sa_cx_rx_space_bm(p->pool[node].bm, c2 == 'S');
    return node;
  default:
    node = sa_cx_rx_node(p, SA_CX_RA_CHAR);
    p->pool[node].ch = (unsigned char)c2;
    return node;
  }
}
static SA_UNUSED int sa_cx_rx_parse_atom(sa_cx_rx_parser *p, int first) {
  int c = sa_cx_rx_bump(p);
  if (c < 0) return sa_cx_rx_node(p, SA_CX_RA_EMPTY);
  if (c == '(' && p->extended) {
    p->ngroups++;
    int slot = p->ngroups;
    int body = sa_cx_rx_parse_alt(p);
    if (p->err) return 0;
    if (!sa_cx_rx_is_group_close(p)) { p->err = 1; return 0; }
    p->pos++;
    int node = sa_cx_rx_node(p, SA_CX_RA_GROUP);
    p->pool[node].a = slot;
    p->pool[node].b = body;
    return node;
  }
  if (c == '\\' && !p->extended) {
    int c2 = sa_cx_rx_bump(p);
    if (c2 < 0) { p->err = 1; return 0; }
    if (c2 == '(') {
      p->ngroups++;
      int slot = p->ngroups;
      int body = sa_cx_rx_parse_alt(p);
      if (p->err) return 0;
      if (!sa_cx_rx_is_group_close(p)) { p->err = 1; return 0; }
      p->pos += 2;
      int node = sa_cx_rx_node(p, SA_CX_RA_GROUP);
      p->pool[node].a = slot;
      p->pool[node].b = body;
      return node;
    }
    return sa_cx_rx_escape_node(p, c2);
  }
  if (c == '\\') {
    int c2 = sa_cx_rx_bump(p);
    if (c2 < 0) { p->err = 1; return 0; }
    return sa_cx_rx_escape_node(p, c2);
  }
  if (c == '.') {
    int node = sa_cx_rx_node(p, SA_CX_RA_ANY);
    p->pool[node].a = !p->newline;
    return node;
  }
  if (c == '[') return sa_cx_rx_parse_class(p);
  if (c == '^') {
    if (p->extended || first) return sa_cx_rx_node(p, SA_CX_RA_BOL);
    int node = sa_cx_rx_node(p, SA_CX_RA_CHAR);
    p->pool[node].ch = '^';
    return node;
  }
  if (c == '$') {
    int at_end = p->pos >= p->n || sa_cx_rx_is_alt_sep(p) ||
                 sa_cx_rx_is_group_close(p);
    if (p->extended || at_end) return sa_cx_rx_node(p, SA_CX_RA_EOL);
    int node = sa_cx_rx_node(p, SA_CX_RA_CHAR);
    p->pool[node].ch = '$';
    return node;
  }
  if ((c == '*' || c == '+' || c == '?') && p->extended) {
    p->err = 1;
    return 0;
  }
  int node = sa_cx_rx_node(p, SA_CX_RA_CHAR);
  p->pool[node].ch = (unsigned char)c;
  return node;
}
static SA_UNUSED int sa_cx_rx_read_uint(sa_cx_rx_parser *p,
                                        int64_t *out) {
  /* OCaml int arithmetic wraps at 63 bits */
  uint64_t acc = 0;
  int any = 0;
  while (p->pos < p->n && p->s[p->pos] >= '0' && p->s[p->pos] <= '9') {
    acc = (acc * 10 + (uint64_t)(p->s[p->pos] - '0')) &
          (((uint64_t)1 << 63) - 1);
    any = 1;
    p->pos++;
  }
  if (!any) return 0;
  *out = acc >= ((uint64_t)1 << 62)
             ? (int64_t)(acc - ((uint64_t)1 << 63))
             : (int64_t)acc;
  return 1;
}
static SA_UNUSED int sa_cx_rx_parse_interval(sa_cx_rx_parser *p,
                                             int node) {
  int64_t lo, hi;
  if (!sa_cx_rx_read_uint(p, &lo)) { p->err = 1; return 0; }
  if (sa_cx_rx_peek(p) == ',') {
    p->pos++;
    if (!sa_cx_rx_read_uint(p, &hi)) hi = -1;
  } else hi = lo;
  int close_ok = p->extended
                     ? sa_cx_rx_peek(p) == '}'
                     : sa_cx_rx_peek(p) == '\\' &&
                           sa_cx_rx_peek2(p) == '}';
  if (!close_ok) { p->err = 1; return 0; }
  p->pos += p->extended ? 1 : 2;
  if (lo > 255 || hi > 255 || (hi >= 0 && hi < lo)) {
    p->err = 1;
    return 0;
  }
  int rep = sa_cx_rx_node(p, SA_CX_RA_REPEAT);
  p->pool[rep].a = node;
  p->pool[rep].lo = lo;
  p->pool[rep].hi = hi;
  return rep;
}
static SA_UNUSED int sa_cx_rx_quantifier_ahead(sa_cx_rx_parser *p) {
  int c = sa_cx_rx_peek(p);
  if (c == '*') return 1;
  if (p->extended) return c == '+' || c == '?' || c == '{';
  if (c == '\\') {
    int c2 = sa_cx_rx_peek2(p);
    return c2 == '+' || c2 == '?' || c2 == '{';
  }
  return 0;
}
static SA_UNUSED int sa_cx_rx_parse_repeat(sa_cx_rx_parser *p,
                                           int first) {
  int node = sa_cx_rx_parse_atom(p, first);
  while (!p->err && sa_cx_rx_quantifier_ahead(p)) {
    int c = sa_cx_rx_peek(p);
    if (c == '*') {
      p->pos++;
      int rep = sa_cx_rx_node(p, SA_CX_RA_REPEAT);
      p->pool[rep].a = node; p->pool[rep].lo = 0; p->pool[rep].hi = -1;
      node = rep;
    } else if (c == '+') {
      p->pos++;
      int rep = sa_cx_rx_node(p, SA_CX_RA_REPEAT);
      p->pool[rep].a = node; p->pool[rep].lo = 1; p->pool[rep].hi = -1;
      node = rep;
    } else if (c == '?') {
      p->pos++;
      int rep = sa_cx_rx_node(p, SA_CX_RA_REPEAT);
      p->pool[rep].a = node; p->pool[rep].lo = 0; p->pool[rep].hi = 1;
      node = rep;
    } else if (c == '{') {
      p->pos++;
      node = sa_cx_rx_parse_interval(p, node);
    } else { /* '\\' BRE quantifier */
      p->pos++;
      int c2 = sa_cx_rx_bump(p);
      if (c2 == '+') {
        int rep = sa_cx_rx_node(p, SA_CX_RA_REPEAT);
        p->pool[rep].a = node; p->pool[rep].lo = 1; p->pool[rep].hi = -1;
        node = rep;
      } else if (c2 == '?') {
        int rep = sa_cx_rx_node(p, SA_CX_RA_REPEAT);
        p->pool[rep].a = node; p->pool[rep].lo = 0; p->pool[rep].hi = 1;
        node = rep;
      } else if (c2 == '{') {
        node = sa_cx_rx_parse_interval(p, node);
      } else p->err = 1;
    }
  }
  return node;
}
static SA_UNUSED int sa_cx_rx_parse_concat(sa_cx_rx_parser *p) {
  int last = -1;
  int any = 0;
  while (!p->err && p->pos < p->n && !sa_cx_rx_is_alt_sep(p) &&
         !sa_cx_rx_is_group_close(p)) {
    int item = sa_cx_rx_parse_repeat(p, !any);
    if (p->err) return 0;
    any = 1;
    if (last < 0) last = item;
    else {
      int node = sa_cx_rx_node(p, SA_CX_RA_CONCAT);
      p->pool[node].a = last;
      p->pool[node].b = item;
      last = node;
    }
  }
  if (last < 0) last = sa_cx_rx_node(p, SA_CX_RA_EMPTY);
  return last;
}
static SA_UNUSED int sa_cx_rx_parse_alt_impl(sa_cx_rx_parser *p) {
  int first = sa_cx_rx_parse_concat(p);
  if (p->err) return 0;
  if (sa_cx_rx_is_alt_sep(p)) {
    p->pos += p->extended ? 1 : 2;
    int rest = sa_cx_rx_parse_alt(p);
    if (p->err) return 0;
    int node = sa_cx_rx_node(p, SA_CX_RA_ALT);
    p->pool[node].a = first;
    p->pool[node].b = rest;
    return node;
  }
  return first;
}
static SA_UNUSED int sa_cx_rx_parse_alt(sa_cx_rx_parser *p) {
  /* depth guard: the interpreter catches Stack_overflow at the
     dispatch and returns compile failure 0 */
  if (++p->depth > 4000) { p->err = 1; p->depth--; return 0; }
  int r = sa_cx_rx_parse_alt_impl(p);
  p->depth--;
  return r;
}
/* --- compiler: AST -> instruction VM, mirroring rx_compile_ast --- */
typedef struct {
  sa_cx_rx_parser *p;
  sa_cx_rx_inst *insts;
  uint64_t n;
  uint64_t cap;
  int err;
  int depth;
} sa_cx_rx_gen;
static SA_UNUSED uint64_t sa_cx_rx_emit(sa_cx_rx_gen *g, int op,
                                        int a, int b) {
  if (g->n == g->cap) {
    g->cap = g->cap ? g->cap * 2 : 64;
    g->insts = realloc(g->insts, (size_t)g->cap * sizeof(sa_cx_rx_inst));
    if (!g->insts) { g->err = 1; return 0; }
  }
  uint64_t idx = g->n++;
  memset(&g->insts[idx], 0, sizeof(sa_cx_rx_inst));
  g->insts[idx].op = op;
  g->insts[idx].a = a;
  g->insts[idx].b = b;
  return idx;
}
static SA_UNUSED void sa_cx_rx_gen_node(sa_cx_rx_gen *g, int node);
static SA_UNUSED void sa_cx_rx_gen_node_impl(sa_cx_rx_gen *g,
                                             int node) {
  if (g->err) return;
  sa_cx_rx_ast nd = g->p->pool[node];
  switch (nd.kind) {
  case SA_CX_RA_EMPTY: break;
  case SA_CX_RA_CHAR: {
    uint64_t i = sa_cx_rx_emit(g, SA_CX_RX_CHAR, 0, 0);
    g->insts[i].ch = nd.ch;
    break;
  }
  case SA_CX_RA_ANY: sa_cx_rx_emit(g, SA_CX_RX_ANY, nd.a, 0); break;
  case SA_CX_RA_CLASS: {
    uint64_t i = sa_cx_rx_emit(g, SA_CX_RX_CLASS, 0, 0);
    memcpy(g->insts[i].bm, nd.bm, 32);
    break;
  }
  case SA_CX_RA_BOL: sa_cx_rx_emit(g, SA_CX_RX_BOL, 0, 0); break;
  case SA_CX_RA_EOL: sa_cx_rx_emit(g, SA_CX_RX_EOL, 0, 0); break;
  case SA_CX_RA_GROUP:
    sa_cx_rx_emit(g, SA_CX_RX_SAVE, nd.a * 2, 0);
    sa_cx_rx_gen_node(g, nd.b);
    sa_cx_rx_emit(g, SA_CX_RX_SAVE, nd.a * 2 + 1, 0);
    break;
  case SA_CX_RA_CONCAT:
    sa_cx_rx_gen_node(g, nd.a);
    sa_cx_rx_gen_node(g, nd.b);
    break;
  case SA_CX_RA_ALT: {
    uint64_t split_at = sa_cx_rx_emit(g, SA_CX_RX_SPLIT, 0, 0);
    uint64_t branch_a = g->n;
    sa_cx_rx_gen_node(g, nd.a);
    uint64_t jmp_at = sa_cx_rx_emit(g, SA_CX_RX_JMP, 0, 0);
    uint64_t branch_b = g->n;
    g->insts[split_at].a = (int)branch_a;
    g->insts[split_at].b = (int)branch_b;
    sa_cx_rx_gen_node(g, nd.b);
    g->insts[jmp_at].a = (int)g->n;
    break;
  }
  case SA_CX_RA_REPEAT:
    if (nd.hi < 0) {
      if (nd.lo == 0) {
        uint64_t split_at = sa_cx_rx_emit(g, SA_CX_RX_SPLIT, 0, 0);
        uint64_t body_pc = g->n;
        sa_cx_rx_gen_node(g, nd.a);
        sa_cx_rx_emit(g, SA_CX_RX_JMP, (int)split_at, 0);
        g->insts[split_at].a = (int)body_pc;
        g->insts[split_at].b = (int)g->n;
      } else {
        for (int64_t i = 2; i <= nd.lo; i++) sa_cx_rx_gen_node(g, nd.a);
        uint64_t body_pc = g->n;
        sa_cx_rx_gen_node(g, nd.a);
        uint64_t split_at =
            sa_cx_rx_emit(g, SA_CX_RX_SPLIT, (int)body_pc, 0);
        g->insts[split_at].b = (int)g->n;
      }
    } else {
      for (int64_t i = 1; i <= nd.lo; i++) sa_cx_rx_gen_node(g, nd.a);
      int64_t remaining = nd.hi - nd.lo;
      uint64_t *patches = 0;
      uint64_t np = 0;
      for (int64_t i = 0; i < remaining; i++) {
        uint64_t split_at = sa_cx_rx_emit(g, SA_CX_RX_SPLIT, 0, 0);
        patches = realloc(patches, (size_t)(np + 1) * sizeof(uint64_t));
        if (!patches) { g->err = 1; return; }
        patches[np++] = split_at;
        g->insts[split_at].a = (int)g->n;
        sa_cx_rx_gen_node(g, nd.a);
      }
      for (uint64_t i = 0; i < np; i++)
        g->insts[patches[i]].b = (int)g->n;
      free(patches);
    }
    break;
  case SA_CX_RA_BACKREF:
    sa_cx_rx_emit(g, SA_CX_RX_BACKREF, nd.a, 0);
    break;
  case SA_CX_RA_WB: sa_cx_rx_emit(g, SA_CX_RX_WB, nd.a, 0); break;
  }
}
static SA_UNUSED void sa_cx_rx_gen_node(sa_cx_rx_gen *g, int node) {
  if (++g->depth > 20000) { g->err = 1; g->depth--; return; }
  sa_cx_rx_gen_node_impl(g, node);
  g->depth--;
}
/* --- executor: backtracking VM mirroring rx_exec --- */
typedef struct {
  int64_t pc;
  int64_t sp;
  int cap;
  int64_t old;
} sa_cx_rx_alt;
typedef struct {
  sa_cx_rx_prog *prog;
  const unsigned char *text;
  int64_t ntext;
  int64_t rs;
  int64_t re;
  int64_t *caps;
  uint64_t steps;
  sa_cx_rx_alt *stack;
  uint64_t sn;
  uint64_t scap;
} sa_cx_rx_ctx;
static SA_UNUSED int sa_cx_rx_lower(int c) {
  return c >= 'A' && c <= 'Z' ? c + 32 : c;
}
static SA_UNUSED int sa_cx_rx_upper(int c) {
  return c >= 'a' && c <= 'z' ? c - 32 : c;
}
static SA_UNUSED int sa_cx_rx_char_eq(int icase, int a, int b) {
  return icase ? sa_cx_rx_lower(a) == sa_cx_rx_lower(b) : a == b;
}
static SA_UNUSED int sa_cx_rx_class_match(const unsigned char *bm,
                                          int icase, int c) {
  int hit = (bm[c / 8] >> (c & 7)) & 1;
  if (hit || !icase) return hit;
  int u = sa_cx_rx_upper(c), l = sa_cx_rx_lower(c);
  return ((bm[u / 8] >> (u & 7)) & 1) || ((bm[l / 8] >> (l & 7)) & 1);
}
static SA_UNUSED int sa_cx_rx_is_word(int c) {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
         (c >= '0' && c <= '9') || c == '_';
}
static SA_UNUSED void sa_cx_rx_push(sa_cx_rx_ctx *x, int64_t pc,
                                    int64_t sp, int cap, int64_t old) {
  if (x->sn == x->scap) {
    x->scap = x->scap ? x->scap * 2 : 256;
    x->stack = realloc(x->stack, (size_t)x->scap * sizeof(sa_cx_rx_alt));
  }
  x->stack[x->sn].pc = pc;
  x->stack[x->sn].sp = sp;
  x->stack[x->sn].cap = cap;
  x->stack[x->sn].old = old;
  x->sn++;
}
/* Iterative form of the interpreter recursive run: split pushes
   its second branch, save pushes a caps-restore marker; on
   failure markers restore caps while popping to the next
   alternative, exactly the recursive save/restore order.  The
   explicit heap stack removes the C recursion-depth limit the
   interpreter bounds by Stack_overflow (caught as no-match);
   empty-loop patterns still terminate at the step cap. */
static SA_UNUSED int sa_cx_rx_run(sa_cx_rx_ctx *x, int64_t pc,
                                  int64_t sp) {
  for (;;) {
    x->steps++;
    if (x->steps > 2000000) return 0;
    sa_cx_rx_inst *in = &x->prog->insts[pc];
    int ok = 0;
    switch (in->op) {
    case SA_CX_RX_CHAR:
      if (sp < x->re &&
          sa_cx_rx_char_eq(x->prog->icase, x->text[sp], in->ch)) {
        pc++;
        sp++;
        ok = 1;
      }
      break;
    case SA_CX_RX_ANY:
      if (sp < x->re && (in->a || x->text[sp] != '\n')) {
        pc++;
        sp++;
        ok = 1;
      }
      break;
    case SA_CX_RX_CLASS:
      if (sp < x->re &&
          sa_cx_rx_class_match(in->bm, x->prog->icase, x->text[sp])) {
        pc++;
        sp++;
        ok = 1;
      }
      break;
    case SA_CX_RX_BOL:
      if (sp == x->rs ||
          (x->prog->newline && sp > 0 && sp <= x->ntext &&
           x->text[sp - 1] == '\n')) {
        pc++;
        ok = 1;
      }
      break;
    case SA_CX_RX_EOL:
      if (sp == x->re ||
          (x->prog->newline && sp < x->re && x->text[sp] == '\n')) {
        pc++;
        ok = 1;
      }
      break;
    case SA_CX_RX_SAVE:
      sa_cx_rx_push(x, 0, 0, in->a, x->caps[in->a]);
      x->caps[in->a] = sp;
      pc++;
      ok = 1;
      break;
    case SA_CX_RX_SPLIT:
      sa_cx_rx_push(x, in->b, sp, -1, 0);
      pc = in->a;
      ok = 1;
      break;
    case SA_CX_RX_JMP:
      pc = in->a;
      ok = 1;
      break;
    case SA_CX_RX_MATCH:
      return 1;
    case SA_CX_RX_BACKREF: {
      int64_t gs = x->caps[in->a * 2], ge = x->caps[in->a * 2 + 1];
      if (gs >= 0 && ge >= 0) {
        int64_t len = ge - gs;
        if (sp + len <= x->re) {
          int eq = 1;
          for (int64_t i = 0; i < len; i++)
            if (!sa_cx_rx_char_eq(x->prog->icase, x->text[sp + i],
                                  x->text[gs + i]))
              eq = 0;
          if (eq) {
            pc++;
            sp += len;
            ok = 1;
          }
        }
      }
      break;
    }
    case SA_CX_RX_WB: {
      int before = sp - 1 >= 0 && sp - 1 < x->ntext &&
                   sa_cx_rx_is_word(x->text[sp - 1]);
      int after = sp >= 0 && sp < x->ntext &&
                  sa_cx_rx_is_word(x->text[sp]);
      int wb_ok = in->a == 0 ? before != after
                  : in->a == 1 ? before == after
                  : in->a == 2 ? !before && after
                               : before && !after;
      if (wb_ok) {
        pc++;
        ok = 1;
      }
      break;
    }
    }
    if (ok) continue;
    for (;;) {
      if (x->sn == 0) return 0;
      sa_cx_rx_alt e = x->stack[--x->sn];
      if (e.cap >= 0) {
        x->caps[e.cap] = e.old;
        continue;
      }
      pc = e.pc;
      sp = e.sp;
      break;
    }
  }
}
/* caps_out has 2*(ngroups+1) slots; returns 1 on match */
static SA_UNUSED int sa_cx_rx_exec(sa_cx_rx_prog *prog,
                                   const unsigned char *text,
                                   int64_t ntext, int64_t rs, int64_t re,
                                   int64_t *caps_out) {
  int nslots = 2 * (prog->ngroups + 1);
  sa_cx_rx_ctx x;
  memset(&x, 0, sizeof(x));
  x.prog = prog;
  x.text = text;
  x.ntext = ntext;
  x.rs = rs;
  x.re = re;
  x.caps = caps_out;
  int found = 0;
  for (int64_t start = rs; start <= re && !found; start++) {
    for (int i = 0; i < nslots; i++) caps_out[i] = -1;
    x.steps = 0;
    x.sn = 0;
    found = sa_cx_rx_run(&x, 0, start);
  }
  free(x.stack);
  return found;
}
static SA_UNUSED void sa_cx_rx_caps_groups(const int64_t *caps,
                                           int ngroups, int64_t *gs,
                                           int64_t *ge) {
  for (int i = 0; i <= ngroups; i++) {
    int64_t so = caps[i * 2], eo = caps[i * 2 + 1];
    if (so < 0 || eo < 0) { gs[i] = -1; ge[i] = -1; }
    else { gs[i] = so; ge[i] = eo; }
  }
}
/* collect all matches: gs/ge grown to n*(ngroups+1) entries */
static SA_UNUSED uint64_t sa_cx_rx_collect(sa_cx_rx_prog *prog,
                                           const unsigned char *text,
                                           int64_t n, int64_t **gs_out,
                                           int64_t **ge_out) {
  int ng = prog->ngroups;
  int64_t *caps = malloc((size_t)(2 * (ng + 1)) * sizeof(int64_t));
  int64_t *gs = 0, *ge = 0;
  uint64_t count = 0, cap = 0;
  int64_t pos = 0;
  while (pos <= n) {
    if (!sa_cx_rx_exec(prog, text, n, pos, n, caps)) break;
    if (count == cap) {
      cap = cap ? cap * 2 : 8;
      gs = realloc(gs, (size_t)cap * (ng + 1) * sizeof(int64_t));
      ge = realloc(ge, (size_t)cap * (ng + 1) * sizeof(int64_t));
    }
    sa_cx_rx_caps_groups(caps, ng, gs + count * (ng + 1),
                         ge + count * (ng + 1));
    int64_t ms = gs[count * (ng + 1)], me = ge[count * (ng + 1)];
    if (ms < 0) { ms = pos; me = pos; }
    count++;
    pos = me == ms ? me + 1 : me;
  }
  free(caps);
  *gs_out = gs;
  *ge_out = ge;
  return count;
}
typedef struct {
  char *data;
  uint64_t len;
  uint64_t cap;
} sa_cx_rx_bufw;
static SA_UNUSED void sa_cx_rx_bufw_put(sa_cx_rx_bufw *b,
                                        const char *data, uint64_t len) {
  if (b->len + len + 1 > b->cap) {
    b->cap = (b->len + len + 1) * 2;
    b->data = realloc(b->data, (size_t)b->cap);
  }
  if (len) memcpy(b->data + b->len, data, (size_t)len);
  b->len += len;
  b->data[b->len] = 0;
}
static SA_UNUSED void sa_cx_rx_expand(sa_cx_rx_bufw *buf,
                                      const unsigned char *text,
                                      int64_t n, const int64_t *gs,
                                      const int64_t *ge, int ngroups,
                                      const unsigned char *repl,
                                      uint64_t rlen) {
  int total = ngroups;
  uint64_t i = 0;
  while (i < rlen) {
    unsigned char c = repl[i];
    if (c != '$' || i + 1 >= rlen) {
      sa_cx_rx_bufw_put(buf, (const char *)&c, 1);
      i++;
      continue;
    }
    unsigned char next = repl[i + 1];
    if (next == '$') {
      sa_cx_rx_bufw_put(buf, "$", 1);
      i += 2;
    } else if (next == '&') {
      if (gs[0] >= 0)
        sa_cx_rx_bufw_put(buf, (const char *)text + gs[0],
                          (uint64_t)(ge[0] - gs[0]));
      i += 2;
    } else if (next == '`') {
      if (gs[0] >= 0)
        sa_cx_rx_bufw_put(buf, (const char *)text, (uint64_t)gs[0]);
      i += 2;
    } else if (next == '\'') {
      if (ge[0] >= 0)
        sa_cx_rx_bufw_put(buf, (const char *)text + ge[0],
                          (uint64_t)(n - ge[0]));
      i += 2;
    } else if (next >= '1' && next <= '9') {
      int d1 = next - '0';
      uint64_t consumed = 0;
      if (i + 2 < rlen && repl[i + 2] >= '0' && repl[i + 2] <= '9') {
        int nn = d1 * 10 + (repl[i + 2] - '0');
        if (nn >= 1 && nn <= total) {
          if (gs[nn] >= 0)
            sa_cx_rx_bufw_put(buf, (const char *)text + gs[nn],
                              (uint64_t)(ge[nn] - gs[nn]));
          consumed = 3;
        }
      }
      if (!consumed && d1 <= total) {
        if (gs[d1] >= 0)
          sa_cx_rx_bufw_put(buf, (const char *)text + gs[d1],
                            (uint64_t)(ge[d1] - gs[d1]));
        consumed = 2;
      }
      if (!consumed) {
        sa_cx_rx_bufw_put(buf, "$", 1);
        i++;
      } else i += consumed;
    } else {
      sa_cx_rx_bufw_put(buf, "$", 1);
      i++;
    }
  }
}
/* --- dispatch arms --- */
static SA_UNUSED uint64_t sa_cx_rx_compile(void *pat, int64_t plen,
                                           int64_t cflags) {
  char *raw;
  uint64_t raw_len;
  if (!sa_cx_rx_input(pat, plen, 1, 0, &raw, &raw_len)) return 0;
  sa_cx_rx_parser p;
  memset(&p, 0, sizeof(p));
  p.s = (const unsigned char *)raw;
  p.n = raw_len;
  p.extended = (cflags & 1) != 0;
  p.newline = (cflags & 4) != 0;
  int ast = sa_cx_rx_parse_alt(&p);
  if (!p.err && p.pos < p.n) p.err = 1;
  if (p.err) {
    free(p.pool);
    free(raw);
    return 0;
  }
  sa_cx_rx_gen g;
  memset(&g, 0, sizeof(g));
  g.p = &p;
  sa_cx_rx_emit(&g, SA_CX_RX_SAVE, 0, 0);
  sa_cx_rx_gen_node(&g, ast);
  sa_cx_rx_emit(&g, SA_CX_RX_SAVE, 1, 0);
  sa_cx_rx_emit(&g, SA_CX_RX_MATCH, 0, 0);
  free(p.pool);
  free(raw);
  if (g.err) {
    free(g.insts);
    return 0;
  }
  sa_cx_rx_progs = realloc(sa_cx_rx_progs,
                           (size_t)(sa_cx_rx_progs_n + 1) *
                               sizeof(sa_cx_rx_prog));
  sa_cx_rx_prog *e = &sa_cx_rx_progs[sa_cx_rx_progs_n++];
  e->h = sa_fs_alloc();
  e->alive = 1;
  e->insts = g.insts;
  e->n = g.n;
  e->ngroups = p.ngroups;
  e->icase = (cflags & 2) != 0;
  e->newline = p.newline;
  return e->h;
}
static SA_UNUSED uint64_t sa_cx_rx_new_match(char *text, uint64_t tlen,
                                             int ngroups,
                                             const int64_t *gs,
                                             const int64_t *ge) {
  sa_cx_rx_matches = realloc(sa_cx_rx_matches,
                             (size_t)(sa_cx_rx_matches_n + 1) *
                                 sizeof(sa_cx_rx_match));
  sa_cx_rx_match *e = &sa_cx_rx_matches[sa_cx_rx_matches_n++];
  e->h = sa_fs_alloc();
  e->alive = 1;
  e->text = text;
  e->tlen = tlen;
  e->ngroups = ngroups;
  e->gs = malloc((size_t)(ngroups + 1) * sizeof(int64_t));
  e->ge = malloc((size_t)(ngroups + 1) * sizeof(int64_t));
  e->gptr = calloc((size_t)(ngroups + 1), sizeof(char *));
  memcpy(e->gs, gs, (size_t)(ngroups + 1) * sizeof(int64_t));
  memcpy(e->ge, ge, (size_t)(ngroups + 1) * sizeof(int64_t));
  return e->h;
}
static SA_UNUSED uint64_t sa_cx_rx_do_match(uint64_t re, void *text,
                                         int64_t tlen) {
  sa_cx_rx_prog *prog = sa_cx_rx_find_prog(re);
  if (!prog) return 0;
  char *copy;
  uint64_t n;
  if (!sa_cx_rx_input(text, tlen, 0, 1, &copy, &n)) return 0;
  int ng = prog->ngroups;
  int64_t *caps = malloc((size_t)(2 * (ng + 1)) * sizeof(int64_t));
  int ok = sa_cx_rx_exec(prog, (const unsigned char *)copy, (int64_t)n,
                         0, (int64_t)n, caps);
  if (!ok) {
    free(caps);
    free(copy);
    return 0;
  }
  int64_t *gs = malloc((size_t)(ng + 1) * sizeof(int64_t));
  int64_t *ge = malloc((size_t)(ng + 1) * sizeof(int64_t));
  sa_cx_rx_caps_groups(caps, ng, gs, ge);
  free(caps);
  uint64_t h = sa_cx_rx_new_match(copy, n, ng, gs, ge);
  free(gs);
  free(ge);
  return h;
}
static SA_UNUSED void *sa_cx_rx_group_ptr(uint64_t m, int64_t idx) {
  sa_cx_rx_match *e = sa_cx_rx_find_match(m);
  if (!e || idx < 0 || idx > e->ngroups || e->gs[idx] < 0) return 0;
  if (!e->gptr[idx]) {
    uint64_t len = (uint64_t)(e->ge[idx] - e->gs[idx]);
    e->gptr[idx] = malloc((size_t)len + 1);
    if (len) memcpy(e->gptr[idx], e->text + e->gs[idx], (size_t)len);
    e->gptr[idx][len] = 0;
  }
  return e->gptr[idx];
}
static SA_UNUSED uint64_t sa_cx_rx_group_len(uint64_t m, int64_t idx) {
  sa_cx_rx_match *e = sa_cx_rx_find_match(m);
  if (!e || idx < 0 || idx > e->ngroups || e->gs[idx] < 0) return 0;
  return (uint64_t)(e->ge[idx] - e->gs[idx]);
}
static SA_UNUSED uint64_t sa_cx_rx_group_start(uint64_t m, int64_t idx) {
  sa_cx_rx_match *e = sa_cx_rx_find_match(m);
  if (!e || idx < 0 || idx > e->ngroups || e->gs[idx] < 0) return 0;
  return (uint64_t)e->gs[idx];
}
static SA_UNUSED uint64_t sa_cx_rx_group_count(uint64_t re) {
  sa_cx_rx_prog *prog = sa_cx_rx_find_prog(re);
  return prog ? (uint64_t)(prog->ngroups + 1) : 0;
}
static SA_UNUSED int32_t sa_cx_rx_free_prog(uint64_t h) {
  sa_cx_rx_prog *e = sa_cx_rx_find_prog(h);
  if (!e) return 2;
  e->alive = 0;
  return 0;
}
static SA_UNUSED int32_t sa_cx_rx_free_match(uint64_t h) {
  sa_cx_rx_match *e = sa_cx_rx_find_match(h);
  if (!e) return 2;
  e->alive = 0;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_rx_match_all(uint64_t re, void *text,
                                             int64_t tlen) {
  sa_cx_rx_prog *prog = sa_cx_rx_find_prog(re);
  if (!prog) return 0;
  char *copy;
  uint64_t n;
  if (!sa_cx_rx_input(text, tlen, 0, 1, &copy, &n)) return 0;
  int64_t *gs, *ge;
  uint64_t count = sa_cx_rx_collect(prog, (const unsigned char *)copy,
                                    (int64_t)n, &gs, &ge);
  sa_cx_rx_lists = realloc(sa_cx_rx_lists,
                           (size_t)(sa_cx_rx_lists_n + 1) *
                               sizeof(sa_cx_rx_list));
  sa_cx_rx_list *e = &sa_cx_rx_lists[sa_cx_rx_lists_n++];
  e->h = sa_fs_alloc();
  e->alive = 1;
  e->text = copy;
  e->tlen = n;
  e->ngroups = prog->ngroups;
  e->n = count;
  e->gs = gs;
  e->ge = ge;
  return e->h;
}
static SA_UNUSED uint64_t sa_cx_rx_list_count(uint64_t l) {
  sa_cx_rx_list *e = sa_cx_rx_find_list(l);
  return e ? e->n : 0;
}
static SA_UNUSED uint64_t sa_cx_rx_list_at(uint64_t l, int64_t idx) {
  sa_cx_rx_list *e = sa_cx_rx_find_list(l);
  if (!e || idx < 0 || (uint64_t)idx >= e->n) return 0;
  char *copy = malloc((size_t)e->tlen + 1);
  if (e->tlen) memcpy(copy, e->text, (size_t)e->tlen);
  copy[e->tlen] = 0;
  int ng = e->ngroups;
  return sa_cx_rx_new_match(copy, e->tlen, ng,
                            e->gs + (uint64_t)idx * (ng + 1),
                            e->ge + (uint64_t)idx * (ng + 1));
}
static SA_UNUSED int32_t sa_cx_rx_free_list(uint64_t h) {
  sa_cx_rx_list *e = sa_cx_rx_find_list(h);
  if (!e) return 2;
  e->alive = 0;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_rx_replace(uint64_t re, void *text,
                                           int64_t tlen, void *repl,
                                           int64_t rlen, int global) {
  sa_cx_rx_prog *prog = sa_cx_rx_find_prog(re);
  if (!prog) return 0;
  if ((tlen > 0 && !text) || (rlen > 0 && !repl)) return 0;
  char *tcopy, *rcopy;
  uint64_t n, rn;
  if (!sa_cx_rx_input(text, tlen, 0, 1, &tcopy, &n)) return 0;
  if (!sa_cx_rx_input(repl, rlen, 0, 0, &rcopy, &rn)) {
    free(tcopy);
    return 0;
  }
  int ng = prog->ngroups;
  sa_cx_rx_bufw buf;
  memset(&buf, 0, sizeof(buf));
  if (!global) {
    int64_t *caps = malloc((size_t)(2 * (ng + 1)) * sizeof(int64_t));
    if (!sa_cx_rx_exec(prog, (const unsigned char *)tcopy, (int64_t)n,
                       0, (int64_t)n, caps)) {
      sa_cx_rx_bufw_put(&buf, tcopy, n);
    } else {
      int64_t *gs = malloc((size_t)(ng + 1) * sizeof(int64_t));
      int64_t *ge = malloc((size_t)(ng + 1) * sizeof(int64_t));
      sa_cx_rx_caps_groups(caps, ng, gs, ge);
      int64_t ms = gs[0] >= 0 ? gs[0] : 0;
      int64_t me = ge[0] >= 0 ? ge[0] : 0;
      sa_cx_rx_bufw_put(&buf, tcopy, (uint64_t)ms);
      sa_cx_rx_expand(&buf, (const unsigned char *)tcopy, (int64_t)n,
                      gs, ge, ng, (const unsigned char *)rcopy, rn);
      sa_cx_rx_bufw_put(&buf, tcopy + me, n - (uint64_t)me);
      free(gs);
      free(ge);
    }
    free(caps);
  } else {
    int64_t *gs, *ge;
    uint64_t count = sa_cx_rx_collect(prog,
                                      (const unsigned char *)tcopy,
                                      (int64_t)n, &gs, &ge);
    int64_t last = 0;
    for (uint64_t i = 0; i < count; i++) {
      int64_t *mgs = gs + i * (ng + 1), *mge = ge + i * (ng + 1);
      int64_t ms = mgs[0] >= 0 ? mgs[0] : last;
      int64_t me = mge[0] >= 0 ? mge[0] : last;
      sa_cx_rx_bufw_put(&buf, tcopy + last, (uint64_t)(ms - last));
      sa_cx_rx_expand(&buf, (const unsigned char *)tcopy, (int64_t)n,
                      mgs, mge, ng, (const unsigned char *)rcopy, rn);
      last = me;
    }
    sa_cx_rx_bufw_put(&buf, tcopy + last, n - (uint64_t)last);
    free(gs);
    free(ge);
  }
  free(tcopy);
  free(rcopy);
  if (!buf.data) {
    buf.data = malloc(1);
    buf.data[0] = 0;
    buf.len = 0;
  }
  sa_cx_rx_bufs = realloc(sa_cx_rx_bufs,
                          (size_t)(sa_cx_rx_bufs_n + 1) *
                              sizeof(sa_cx_rx_buf));
  sa_cx_rx_buf *e = &sa_cx_rx_bufs[sa_cx_rx_bufs_n++];
  e->h = sa_fs_alloc();
  e->alive = 1;
  e->data = buf.data;
  e->len = buf.len;
  return e->h;
}
static SA_UNUSED void *sa_cx_rx_buffer_data(uint64_t b) {
  sa_cx_rx_buf *e = sa_cx_rx_find_buf(b);
  return e ? (void *)e->data : (void *)0;
}
static SA_UNUSED uint64_t sa_cx_rx_buffer_len(uint64_t b) {
  sa_cx_rx_buf *e = sa_cx_rx_find_buf(b);
  return e ? e->len : 0;
}
static SA_UNUSED int32_t sa_cx_rx_free_buffer(uint64_t h) {
  sa_cx_rx_buf *e = sa_cx_rx_find_buf(h);
  if (!e) return 2;
  e->alive = 0;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_rx_do_split(uint64_t re, void *text,
                                         int64_t tlen, int64_t limit) {
  sa_cx_rx_prog *prog = sa_cx_rx_find_prog(re);
  if (!prog) return 0;
  char *copy;
  uint64_t n64;
  if (!sa_cx_rx_input(text, tlen, 0, 1, &copy, &n64)) return 0;
  int64_t n = (int64_t)n64;
  int ng = prog->ngroups;
  int64_t limit_n = limit == 0 ? ((int64_t)0x7fffffffffffffffLL) : limit;
  int64_t *ps = 0, *pe = 0;
  uint64_t count = 0, cap = 0;
  int64_t pushed = 0;
  int done = 0;
  int64_t *caps = malloc((size_t)(2 * (ng + 1)) * sizeof(int64_t));
  int64_t *gs = malloc((size_t)(ng + 1) * sizeof(int64_t));
  int64_t *ge = malloc((size_t)(ng + 1) * sizeof(int64_t));
#define SA_CX_RX_PUSH(a, b)                                              \
  do {                                                                   \
    if (count == cap) {                                                  \
      cap = cap ? cap * 2 : 8;                                           \
      ps = realloc(ps, (size_t)cap * sizeof(int64_t));                   \
      pe = realloc(pe, (size_t)cap * sizeof(int64_t));                   \
    }                                                                    \
    ps[count] = (a);                                                     \
    pe[count] = (b);                                                     \
    count++;                                                             \
    pushed++;                                                            \
  } while (0)
  if (n == 0) {
    if (!sa_cx_rx_exec(prog, (const unsigned char *)copy, 0, 0, 0, caps))
      SA_CX_RX_PUSH(0, 0);
  } else {
    int64_t p = 0, q = 0;
    while (!done && q <= n) {
      if (!sa_cx_rx_exec(prog, (const unsigned char *)copy, n, q, n,
                         caps)) {
        q = n + 1;
      } else {
        sa_cx_rx_caps_groups(caps, ng, gs, ge);
        int64_t ms = gs[0] >= 0 ? gs[0] : q;
        int64_t me = ge[0] >= 0 ? ge[0] : q;
        if (me == p) {
          q = me + 1;
        } else {
          SA_CX_RX_PUSH(p, ms);
          if (pushed >= limit_n) done = 1;
          else {
            for (int gi = 1; gi <= ng && !done; gi++) {
              SA_CX_RX_PUSH(gs[gi], ge[gi]);
              if (pushed >= limit_n) done = 1;
            }
            if (!done) {
              p = me;
              q = me;
            }
          }
        }
      }
    }
    if (!done) SA_CX_RX_PUSH(p, n);
  }
#undef SA_CX_RX_PUSH
  free(caps);
  free(gs);
  free(ge);
  sa_cx_rx_splits = realloc(sa_cx_rx_splits,
                            (size_t)(sa_cx_rx_splits_n + 1) *
                                sizeof(sa_cx_rx_split));
  sa_cx_rx_split *e = &sa_cx_rx_splits[sa_cx_rx_splits_n++];
  e->h = sa_fs_alloc();
  e->alive = 1;
  e->text = copy;
  e->tlen = n64;
  e->n = count;
  e->ps = ps;
  e->pe = pe;
  e->pptr = calloc(count ? (size_t)count : 1, sizeof(char *));
  return e->h;
}
static SA_UNUSED uint64_t sa_cx_rx_split_count(uint64_t s) {
  sa_cx_rx_split *e = sa_cx_rx_find_split(s);
  return e ? e->n : 0;
}
static SA_UNUSED void *sa_cx_rx_split_ptr(uint64_t s, int64_t idx) {
  sa_cx_rx_split *e = sa_cx_rx_find_split(s);
  if (!e || idx < 0 || (uint64_t)idx >= e->n || e->ps[idx] < 0)
    return 0;
  if (!e->pptr[idx]) {
    uint64_t len = (uint64_t)(e->pe[idx] - e->ps[idx]);
    e->pptr[idx] = malloc((size_t)len + 1);
    if (len) memcpy(e->pptr[idx], e->text + e->ps[idx], (size_t)len);
    e->pptr[idx][len] = 0;
  }
  return e->pptr[idx];
}
static SA_UNUSED uint64_t sa_cx_rx_split_len(uint64_t s, int64_t idx) {
  sa_cx_rx_split *e = sa_cx_rx_find_split(s);
  if (!e || idx < 0 || (uint64_t)idx >= e->n || e->ps[idx] < 0)
    return 0;
  return (uint64_t)(e->pe[idx] - e->ps[idx]);
}
static SA_UNUSED int32_t sa_cx_rx_free_split(uint64_t h) {
  sa_cx_rx_split *e = sa_cx_rx_find_split(h);
  if (!e) return 2;
  e->alive = 0;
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
  if json_present then emit {|/* E-class json whole-family core helpers (muse 60634, third of
   multipart/regex/json/toml/yaml; ts not mirrored): all 64
   sa_json_* names mirrored from lib/interp.ml over the shared
   fs_next counter (base 1000000).  Five tables (nodes, buffers,
   writers, streams, scanners); a handle miss in one table never
   hits another, and cross-family handles (probe/regex) miss
   here.  Node handles alias the same jval (object/array get
   registers the child pointer under a fresh handle), so free
   only retires the handle and never releases the tree, matching
   the interpreter where the parent keeps the child alive;
   set_node/push_node clone.  Buffer data likewise stays alive
   after buffer_free (interpreter intern_text survival), only
   the handle retires.  The document parser is the shared
   sa_cx_jparse_document core also used by packed settings. */
typedef struct {
  uint64_t h;
  sa_cx_jval *v;
  int alive;
} sa_cx_json_node_ent;
static sa_cx_json_node_ent *sa_cx_json_nodes SA_UNUSED;
static uint64_t sa_cx_json_nodes_n SA_UNUSED;
typedef struct {
  uint64_t h;
  char *data;
  uint64_t len;
  int alive;
} sa_cx_json_buf_ent;
static sa_cx_json_buf_ent *sa_cx_json_bufs SA_UNUSED;
static uint64_t sa_cx_json_bufs_n SA_UNUSED;
typedef struct {
  sa_cx_jbuf buf;
  int ws;
  int esc_unicode;
  int nonportable;
  int str_arr;
  int *stack;
  uint64_t stack_n;
  uint64_t *counts;
  int started;
  int complete;
  int pending;
  uint64_t result;
} sa_cx_jwriter;
typedef struct {
  uint64_t h;
  sa_cx_jwriter *w;
  int alive;
} sa_cx_json_writer_ent;
static sa_cx_json_writer_ent *sa_cx_json_writers SA_UNUSED;
static uint64_t sa_cx_json_writers_n SA_UNUSED;
typedef struct {
  uint64_t h;
  char *text;
  uint64_t len;
  uint64_t cap;
  uint64_t pos;
  char *slice;
  uint64_t slice_len;
  int has_slice;
  int ended;
  int alive;
} sa_cx_json_stream_ent;
static sa_cx_json_stream_ent *sa_cx_json_streams SA_UNUSED;
static uint64_t sa_cx_json_streams_n SA_UNUSED;
static sa_cx_json_stream_ent *sa_cx_json_scanners SA_UNUSED;
static uint64_t sa_cx_json_scanners_n SA_UNUSED;
static SA_UNUSED char *sa_cx_json_dup(const void *p, uint64_t n) {
  char *copy = malloc(n ? (size_t)n + 1 : 1);
  if (n) memcpy(copy, p, (size_t)n);
  copy[n] = 0;
  return copy;
}
static SA_UNUSED sa_cx_jval *sa_cx_json_find_node(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_json_nodes_n; i++)
    if (sa_cx_json_nodes[i].h == h && sa_cx_json_nodes[i].alive)
      return sa_cx_json_nodes[i].v;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_json_new_node(sa_cx_jval *v) {
  sa_cx_json_nodes = realloc(sa_cx_json_nodes,
      (sa_cx_json_nodes_n + 1) * sizeof(sa_cx_json_node_ent));
  uint64_t h = sa_fs_alloc();
  sa_cx_json_nodes[sa_cx_json_nodes_n].h = h;
  sa_cx_json_nodes[sa_cx_json_nodes_n].v = v;
  sa_cx_json_nodes[sa_cx_json_nodes_n].alive = 1;
  sa_cx_json_nodes_n++;
  return h;
}
static SA_UNUSED sa_cx_json_buf_ent *sa_cx_json_find_buf(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_json_bufs_n; i++)
    if (sa_cx_json_bufs[i].h == h && sa_cx_json_bufs[i].alive)
      return &sa_cx_json_bufs[i];
  return 0;
}
static SA_UNUSED uint64_t sa_cx_json_new_buf(const char *data,
                                             uint64_t len) {
  sa_cx_json_bufs = realloc(sa_cx_json_bufs,
      (sa_cx_json_bufs_n + 1) * sizeof(sa_cx_json_buf_ent));
  uint64_t h = sa_fs_alloc();
  sa_cx_json_bufs[sa_cx_json_bufs_n].h = h;
  sa_cx_json_bufs[sa_cx_json_bufs_n].data = sa_cx_json_dup(data, len);
  sa_cx_json_bufs[sa_cx_json_bufs_n].len = len;
  sa_cx_json_bufs[sa_cx_json_bufs_n].alive = 1;
  sa_cx_json_bufs_n++;
  return h;
}
static SA_UNUSED sa_cx_jwriter *sa_cx_json_find_writer(uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < sa_cx_json_writers_n; i++)
    if (sa_cx_json_writers[i].h == h && sa_cx_json_writers[i].alive)
      return sa_cx_json_writers[i].w;
  return 0;
}
static SA_UNUSED sa_cx_json_stream_ent *sa_cx_json_find_stream_in(
    sa_cx_json_stream_ent *ents, uint64_t n, uint64_t h) {
  if ((int64_t)h < 0) return 0;
  for (uint64_t i = 0; i < n; i++)
    if (ents[i].h == h && ents[i].alive) return &ents[i];
  return 0;
}
/* bytes_of_ptr mirror: len <= 0 is the empty string with no
   dereference; a null pointer with len > 0 fails.  Returns 0 on
   failure, else a malloc'd copy (len_out set). */
static SA_UNUSED char *sa_cx_json_bytes(void *p, int64_t len,
                                        uint64_t *len_out) {
  if (len <= 0) {
    *len_out = 0;
    return sa_cx_json_dup("", 0);
  }
  if (!p) return 0;
  *len_out = (uint64_t)len;
  return sa_cx_json_dup(p, (uint64_t)len);
}
static SA_UNUSED sa_cx_jval *sa_cx_json_clone(sa_cx_jval *v) {
  sa_cx_jval *c = sa_cx_jnew(v->jk);
  c->jb = v->jb;
  c->ji = v->ji;
  c->jf = v->jf;
  c->js = sa_cx_json_dup(v->js ? v->js : "", v->js_len);
  c->js_len = v->js_len;
  if (v->ja_n) {
    c->ja = malloc(v->ja_n * sizeof(sa_cx_jval *));
    for (uint64_t i = 0; i < v->ja_n; i++)
      c->ja[i] = sa_cx_json_clone(v->ja[i]);
    c->ja_n = v->ja_n;
  }
  if (v->jo_n) {
    c->jo_keys = malloc(v->jo_n * sizeof(char *));
    c->jo_key_lens = malloc(v->jo_n * sizeof(uint64_t));
    c->jo_vals = malloc(v->jo_n * sizeof(sa_cx_jval *));
    for (uint64_t i = 0; i < v->jo_n; i++) {
      c->jo_keys[i] = sa_cx_json_dup(v->jo_keys[i], v->jo_key_lens[i]);
      c->jo_key_lens[i] = v->jo_key_lens[i];
      c->jo_vals[i] = sa_cx_json_clone(v->jo_vals[i]);
    }
    c->jo_n = v->jo_n;
  }
  return c;
}
static SA_UNUSED int64_t sa_cx_json_assoc_at(sa_cx_jval *obj,
                                             const char *key,
                                             uint64_t klen) {
  for (uint64_t i = 0; i < obj->jo_n; i++)
    if (obj->jo_key_lens[i] == klen &&
        memcmp(obj->jo_keys[i], key, (size_t)klen) == 0)
      return (int64_t)i;
  return -1;
}
/* json_f64_text mirror: shortest round-trip digits via %.*e,
   always fixed notation (no exponent, no trailing .0), sign from
   the bit pattern; non-finite fails. */
static SA_UNUSED int sa_cx_json_f64_text(sa_cx_jbuf *b, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof bits);
  uint64_t mag = bits & 0x7fffffffffffffffULL;
  if (mag >= 0x7ff0000000000000ULL) return 0;
  double av;
  memcpy(&av, &mag, sizeof av);
  char etxt[64];
  int ndig = 17;
  for (int d = 1; d <= 17; d++) {
    snprintf(etxt, sizeof etxt, "%.*e", d - 1, av);
    double back = strtod(etxt, 0);
    uint64_t bb;
    memcpy(&bb, &back, sizeof bb);
    if (bb == mag) { ndig = d; break; }
  }
  if (ndig == 17) snprintf(etxt, sizeof etxt, "%.16e", av);
  char digits[24];
  int n = 0;
  const char *p = etxt;
  while (*p && *p != 'e') {
    if (*p != '.') digits[n++] = *p;
    p++;
  }
  int exp10 = atoi(p + 1);
  while (n > 1 && digits[n - 1] == '0') n--;
  if (bits >> 63) sa_cx_jbuf_put(b, '-');
  if (exp10 >= n - 1) {
    for (int i = 0; i < n; i++) sa_cx_jbuf_put(b, digits[i]);
    for (int i = 0; i < exp10 - (n - 1); i++) sa_cx_jbuf_put(b, '0');
  } else if (exp10 >= 0) {
    for (int i = 0; i <= exp10; i++) sa_cx_jbuf_put(b, digits[i]);
    sa_cx_jbuf_put(b, '.');
    for (int i = exp10 + 1; i < n; i++) sa_cx_jbuf_put(b, digits[i]);
  } else {
    sa_cx_jbuf_put(b, '0');
    sa_cx_jbuf_put(b, '.');
    for (int i = 0; i < -exp10 - 1; i++) sa_cx_jbuf_put(b, '0');
    for (int i = 0; i < n; i++) sa_cx_jbuf_put(b, digits[i]);
  }
  return 1;
}
static SA_UNUSED void sa_cx_jbuf_puts(sa_cx_jbuf *b, const char *s) {
  while (*s) sa_cx_jbuf_put(b, (unsigned char)*s++);
}
static SA_UNUSED void sa_cx_jbuf_putn(sa_cx_jbuf *b, const char *s,
                                      uint64_t n) {
  for (uint64_t i = 0; i < n; i++) sa_cx_jbuf_put(b, (unsigned char)s[i]);
}
/* json_escape_append mirror, including the escape_unicode UTF-8
   validation quirks (lead byte ranges without overlong checks,
   continuation shape only). */
static SA_UNUSED int sa_cx_json_escape(sa_cx_jbuf *b, const char *s,
                                       uint64_t n, int escape_unicode) {
  static const char hexd[] = "0123456789abcdef";
  sa_cx_jbuf_put(b, '"');
  uint64_t i = 0;
  while (i < n) {
    unsigned char c = (unsigned char)s[i];
    if (c == 34) { sa_cx_jbuf_puts(b, "\\\""); i++; }
    else if (c == 92) { sa_cx_jbuf_puts(b, "\\\\"); i++; }
    else if (c == 10) { sa_cx_jbuf_puts(b, "\\n"); i++; }
    else if (c == 13) { sa_cx_jbuf_puts(b, "\\r"); i++; }
    else if (c == 9) { sa_cx_jbuf_puts(b, "\\t"); i++; }
    else if (c == 8) { sa_cx_jbuf_puts(b, "\\b"); i++; }
    else if (c == 12) { sa_cx_jbuf_puts(b, "\\f"); i++; }
    else if (c < 32) {
      sa_cx_jbuf_puts(b, "\\u00");
      sa_cx_jbuf_put(b, hexd[(c >> 4) & 15]);
      sa_cx_jbuf_put(b, hexd[c & 15]);
      i++;
    } else if (escape_unicode && c >= 128) {
      int cp;
      uint64_t adv;
      if (c >= 240 && i + 3 < n) {
        unsigned char c1 = (unsigned char)s[i + 1];
        unsigned char c2 = (unsigned char)s[i + 2];
        unsigned char c3 = (unsigned char)s[i + 3];
        if ((c1 & 192) != 128 || (c2 & 192) != 128 ||
            (c3 & 192) != 128)
          return 0;
        cp = ((c & 7) << 18) | ((c1 & 63) << 12) | ((c2 & 63) << 6) |
             (c3 & 63);
        adv = 4;
      } else if (c >= 224 && i + 2 < n) {
        unsigned char c1 = (unsigned char)s[i + 1];
        unsigned char c2 = (unsigned char)s[i + 2];
        if ((c1 & 192) != 128 || (c2 & 192) != 128) return 0;
        cp = ((c & 15) << 12) | ((c1 & 63) << 6) | (c2 & 63);
        adv = 3;
      } else if (c >= 192 && i + 1 < n) {
        unsigned char c1 = (unsigned char)s[i + 1];
        if ((c1 & 192) != 128) return 0;
        cp = ((c & 31) << 6) | (c1 & 63);
        adv = 2;
      } else return 0;
      if (cp > 65535) {
        int v = cp - 65536;
        int hi = 55296 | (v >> 10);
        int lo = 56320 | (v & 1023);
        sa_cx_jbuf_puts(b, "\\u");
        sa_cx_jbuf_put(b, hexd[(hi >> 12) & 15]);
        sa_cx_jbuf_put(b, hexd[(hi >> 8) & 15]);
        sa_cx_jbuf_put(b, hexd[(hi >> 4) & 15]);
        sa_cx_jbuf_put(b, hexd[hi & 15]);
        sa_cx_jbuf_puts(b, "\\u");
        sa_cx_jbuf_put(b, hexd[(lo >> 12) & 15]);
        sa_cx_jbuf_put(b, hexd[(lo >> 8) & 15]);
        sa_cx_jbuf_put(b, hexd[(lo >> 4) & 15]);
        sa_cx_jbuf_put(b, hexd[lo & 15]);
      } else {
        sa_cx_jbuf_puts(b, "\\u");
        sa_cx_jbuf_put(b, hexd[(cp >> 12) & 15]);
        sa_cx_jbuf_put(b, hexd[(cp >> 8) & 15]);
        sa_cx_jbuf_put(b, hexd[(cp >> 4) & 15]);
        sa_cx_jbuf_put(b, hexd[cp & 15]);
      }
      i += adv;
    } else {
      sa_cx_jbuf_put(b, c);
      i++;
    }
  }
  sa_cx_jbuf_put(b, '"');
  return 1;
}
static SA_UNUSED int sa_cx_json_stringify(sa_cx_jbuf *b, int esc,
                                          sa_cx_jval *v) {
  char tmp[32];
  switch (v->jk) {
    case 0: sa_cx_jbuf_puts(b, "null"); return 1;
    case 1: sa_cx_jbuf_puts(b, v->jb ? "true" : "false"); return 1;
    case 2:
      snprintf(tmp, sizeof tmp, "%lld", (long long)v->ji);
      sa_cx_jbuf_puts(b, tmp);
      return 1;
    case 3: return sa_cx_json_f64_text(b, v->jf);
    case 4: sa_cx_jbuf_putn(b, v->js, v->js_len); return 1;
    case 5: return sa_cx_json_escape(b, v->js, v->js_len, esc);
    case 6: {
      sa_cx_jbuf_put(b, '[');
      for (uint64_t i = 0; i < v->ja_n; i++) {
        if (i) sa_cx_jbuf_put(b, ',');
        if (!sa_cx_json_stringify(b, esc, v->ja[i])) return 0;
      }
      sa_cx_jbuf_put(b, ']');
      return 1;
    }
    case 7: {
      sa_cx_jbuf_put(b, '{');
      for (uint64_t i = 0; i < v->jo_n; i++) {
        if (i) sa_cx_jbuf_put(b, ',');
        if (!sa_cx_json_escape(b, v->jo_keys[i], v->jo_key_lens[i],
                               esc))
          return 0;
        sa_cx_jbuf_put(b, ':');
        if (!sa_cx_json_stringify(b, esc, v->jo_vals[i])) return 0;
      }
      sa_cx_jbuf_put(b, '}');
      return 1;
    }
    default: return 0;
  }
}
/* ---- node family ---- */
static SA_UNUSED uint64_t sa_cx_json_parse(void *p, int64_t len) {
  uint64_t n;
  char *data = sa_cx_json_bytes(p, len, &n);
  if (!data) return 0;
  sa_cx_jval *v = sa_cx_jparse_document((const unsigned char *)data, n);
  free(data);
  if (!v) return 0;
  return sa_cx_json_new_node(v);
}
static SA_UNUSED uint32_t sa_cx_json_kind(uint64_t h) {
  sa_cx_jval *v = sa_cx_json_find_node(h);
  return v ? (uint32_t)v->jk : 4294967295U;
}
static SA_UNUSED int32_t sa_cx_json_object_get(uint64_t h, void *key,
                                               int64_t klen,
                                               void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_jval *v = sa_cx_json_find_node(h);
  if (!v || v->jk != 7) return 2;
  uint64_t kn;
  char *k = sa_cx_json_bytes(key, klen, &kn);
  if (!k) return 1;
  if (klen == 0) { free(k); return 1; }
  int64_t at = sa_cx_json_assoc_at(v, k, kn);
  free(k);
  if (at < 0) return 3;
  *(uint64_t *)out = sa_cx_json_new_node(v->jo_vals[at]);
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_array_get(uint64_t h, int64_t idx,
                                              void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_jval *v = sa_cx_json_find_node(h);
  if (!v || v->jk != 6) return 2;
  if (idx < 0 || (uint64_t)idx >= v->ja_n) return 3;
  *(uint64_t *)out = sa_cx_json_new_node(v->ja[idx]);
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_object_key_at(uint64_t h,
                                                  int64_t idx,
                                                  void *out_ptr,
                                                  void *out_len) {
  if (!out_ptr || !out_len) return 1;
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  sa_cx_jval *v = sa_cx_json_find_node(h);
  if (!v || v->jk != 7) return 2;
  if (idx < 0 || (uint64_t)idx >= v->jo_n) return 3;
  *(void **)out_ptr = v->jo_keys[idx];
  *(uint64_t *)out_len = v->jo_key_lens[idx];
  return 0;
}
/* shared object-child lookup for get_string/get_bool/get_i64/
   get_f64: returns child or 0 with *code set.  The interpreter
   get_bool/i64/f64 arms crash (uncaught Not_found) on an empty
   key or unreadable key bytes; C returns 3 (missing) instead,
   registered divergence.  get_string returns 1 there. */
static SA_UNUSED sa_cx_jval *sa_cx_json_obj_child(uint64_t h, void *key,
                                                  int64_t klen,
                                                  int empty_code,
                                                  int32_t *code) {
  uint64_t kn;
  char *k = sa_cx_json_bytes(key, klen, &kn);
  if (!k || klen == 0) {
    free(k);
    *code = empty_code;
    return 0;
  }
  sa_cx_jval *v = sa_cx_json_find_node(h);
  if (!v || v->jk != 7) {
    free(k);
    *code = 2;
    return 0;
  }
  int64_t at = sa_cx_json_assoc_at(v, k, kn);
  free(k);
  if (at < 0) {
    *code = 3;
    return 0;
  }
  return v->jo_vals[at];
}
static SA_UNUSED int32_t sa_cx_json_object_get_string(
    uint64_t h, void *key, int64_t klen, void *out_ptr,
    void *out_len) {
  if (!out_ptr || !out_len) return 1;
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  int32_t code;
  sa_cx_jval *child = sa_cx_json_obj_child(h, key, klen, 1, &code);
  if (!child) return code;
  if (child->jk != 5 && child->jk != 4) return 1;
  *(void **)out_ptr = child->js;
  *(uint64_t *)out_len = child->js_len;
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_get_bool(int is_obj, uint64_t h,
                                             void *key, int64_t klen,
                                             void *out) {
  if (!out) return 1;
  *(uint8_t *)out = 0;
  sa_cx_jval *child;
  if (is_obj) {
    int32_t code;
    child = sa_cx_json_obj_child(h, key, klen, 3, &code);
    if (!child) return code;
  } else {
    child = sa_cx_json_find_node(h);
    if (!child) return 2;
  }
  if (child->jk != 1) return 1;
  *(uint8_t *)out = child->jb ? 1 : 0;
  return 0;
}
static SA_UNUSED int sa_cx_json_conv_i64(sa_cx_jval *c, int64_t *out) {
  if (c->jk == 2) { *out = c->ji; return 1; }
  if (c->jk == 3) {
    double f = c->jf;
    uint64_t bits;
    memcpy(&bits, &f, sizeof bits);
    if ((bits & 0x7fffffffffffffffULL) >= 0x7ff0000000000000ULL)
      return 0;
    /* Float.round f = f, spelled without libm for |f| < 2^63;
       at exactly 2^63 the interpreter check passes (the literal
       9223372036854775807.0 rounds to 2^63) and Int64.of_float
       wraps to INT64_MIN, mirrored explicitly */
    if (f == 9223372036854775808.0) {
      *out = (int64_t)0x8000000000000000ULL;
      return 1;
    }
    if (f > 9223372036854775808.0 || f < -9223372036854775808.0)
      return 0;
    int64_t iv = (int64_t)f;
    if ((double)iv != f) return 0;
    *out = iv;
    return 1;
  }
  if (c->jk == 4) {
    /* OCaml Int64.of_string: optional sign, 0x/0o/0b, underscores */
    char *tmp = sa_cx_json_dup(c->js, c->js_len);
    int64_t v;
    int ok = 0;
    /* reuse the 63-bit ocaml_int shape but at 64-bit range */
    {
      const char *s = tmp;
      uint64_t n = c->js_len, i = 0;
      int neg = 0;
      if (i < n && (s[i] == '+' || s[i] == '-')) {
        neg = s[i] == '-';
        i++;
      }
      int base = 10;
      if (i + 1 < n && s[i] == '0' && (s[i + 1] == 'x' || s[i + 1] == 'X')) {
        base = 16; i += 2;
      } else if (i + 1 < n && s[i] == '0' && (s[i + 1] == 'o' || s[i + 1] == 'O')) {
        base = 8; i += 2;
      } else if (i + 1 < n && s[i] == '0' && (s[i + 1] == 'b' || s[i + 1] == 'B')) {
        base = 2; i += 2;
      }
      uint64_t acc = 0;
      int digits = 0;
      ok = 1;
      for (; i < n; i++) {
        char ch = s[i];
        if (ch == '_') {
          if (!digits) { ok = 0; break; }
          continue;
        }
        int d;
        if (ch >= '0' && ch <= '9') d = ch - '0';
        else if (ch >= 'a' && ch <= 'f') d = ch - 'a' + 10;
        else if (ch >= 'A' && ch <= 'F') d = ch - 'A' + 10;
        else { ok = 0; break; }
        if (d >= base) { ok = 0; break; }
        if (acc > (0xFFFFFFFFFFFFFFFFULL - (uint64_t)d) / (uint64_t)base) {
          ok = 0; break;
        }
        acc = acc * (uint64_t)base + (uint64_t)d;
        digits++;
      }
      if (!digits) ok = 0;
      uint64_t limit = neg ? 0x8000000000000000ULL
                           : 0x7fffffffffffffffULL;
      if (acc > limit) ok = 0;
      v = neg ? (int64_t)(0 - acc) : (int64_t)acc;
    }
    free(tmp);
    if (!ok) return 0;
    *out = v;
    return 1;
  }
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_get_i64(int is_obj, uint64_t h,
                                            void *key, int64_t klen,
                                            void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_jval *child;
  if (is_obj) {
    int32_t code;
    child = sa_cx_json_obj_child(h, key, klen, 3, &code);
    if (!child) return code;
  } else {
    child = sa_cx_json_find_node(h);
    if (!child) return 2;
  }
  int64_t iv;
  if (!sa_cx_json_conv_i64(child, &iv)) return 1;
  *(int64_t *)out = iv;
  return 0;
}
static SA_UNUSED int sa_cx_json_conv_f64(sa_cx_jval *c, double *out) {
  if (c->jk == 2) { *out = (double)c->ji; return 1; }
  if (c->jk == 3) {
    uint64_t bits;
    memcpy(&bits, &c->jf, sizeof bits);
    if ((bits & 0x7fffffffffffffffULL) >= 0x7ff0000000000000ULL)
      return 0;
    *out = c->jf;
    return 1;
  }
  if (c->jk == 4) {
    char *tmp = sa_cx_json_dup(c->js, c->js_len);
    char *end = 0;
    double f = strtod(tmp, &end);
    int ok = end && *end == 0 && end != tmp;
    free(tmp);
    if (!ok) return 0;
    uint64_t bits;
    memcpy(&bits, &f, sizeof bits);
    if ((bits & 0x7fffffffffffffffULL) >= 0x7ff0000000000000ULL)
      return 0;
    *out = f;
    return 1;
  }
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_get_f64(int is_obj, uint64_t h,
                                            void *key, int64_t klen,
                                            void *out) {
  if (!out) return 1;
  *(double *)out = 0.0;
  sa_cx_jval *child;
  if (is_obj) {
    int32_t code;
    child = sa_cx_json_obj_child(h, key, klen, 3, &code);
    if (!child) return code;
  } else {
    child = sa_cx_json_find_node(h);
    if (!child) return 2;
  }
  double f;
  if (!sa_cx_json_conv_f64(child, &f)) return 1;
  *(double *)out = f;
  return 0;
}
/* set/push child builders: kind selects the value form; returns
   0 with *code set on failure (1 bad bytes, 2 bad child node) */
static SA_UNUSED sa_cx_jval *sa_cx_json_make_child(int kind, void *data,
                                                   int64_t dlen,
                                                   int64_t iv, double fv,
                                                   uint64_t child_h,
                                                   int32_t *code) {
  sa_cx_jval *v;
  switch (kind) {
    case 5: {
      uint64_t n;
      char *s = sa_cx_json_bytes(data, dlen, &n);
      if (!s) { *code = 1; return 0; }
      v = sa_cx_jnew(5);
      v->js = s;
      v->js_len = n;
      return v;
    }
    case 2: v = sa_cx_jnew(2); v->ji = iv; return v;
    case 3: v = sa_cx_jnew(3); v->jf = fv; return v;
    case 1: v = sa_cx_jnew(1); v->jb = iv != 0; return v;
    case 0: return sa_cx_jnew(0);
    default: {
      sa_cx_jval *cv = sa_cx_json_find_node(child_h);
      if (!cv) { *code = 2; return 0; }
      return sa_cx_json_clone(cv);
    }
  }
}
static SA_UNUSED int32_t sa_cx_json_object_set(int kind, uint64_t h,
                                               void *key, int64_t klen,
                                               void *data, int64_t dlen,
                                               int64_t iv, double fv,
                                               uint64_t child_h) {
  uint64_t kn;
  char *k = sa_cx_json_bytes(key, klen, &kn);
  if (!k || klen == 0) { free(k); return 1; }
  sa_cx_jval *root = sa_cx_json_find_node(h);
  if (!root || root->jk != 7) { free(k); return 2; }
  int32_t code;
  sa_cx_jval *child =
      sa_cx_json_make_child(kind, data, dlen, iv, fv, child_h, &code);
  if (!child) { free(k); return code; }
  int64_t at = sa_cx_json_assoc_at(root, k, kn);
  if (at >= 0) {
    root->jo_vals[at] = child;
    free(k);
  } else {
    root->jo_keys = realloc(root->jo_keys,
        (root->jo_n + 1) * sizeof(char *));
    root->jo_key_lens = realloc(root->jo_key_lens,
        (root->jo_n + 1) * sizeof(uint64_t));
    root->jo_vals = realloc(root->jo_vals,
        (root->jo_n + 1) * sizeof(sa_cx_jval *));
    root->jo_keys[root->jo_n] = k;
    root->jo_key_lens[root->jo_n] = kn;
    root->jo_vals[root->jo_n] = child;
    root->jo_n++;
  }
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_object_remove(uint64_t h, void *key,
                                                  int64_t klen) {
  uint64_t kn;
  char *k = sa_cx_json_bytes(key, klen, &kn);
  if (!k || klen == 0) { free(k); return 1; }
  sa_cx_jval *root = sa_cx_json_find_node(h);
  if (!root || root->jk != 7) { free(k); return 2; }
  int64_t at = sa_cx_json_assoc_at(root, k, kn);
  free(k);
  if (at < 0) return 3;
  for (uint64_t i = (uint64_t)at + 1; i < root->jo_n; i++) {
    root->jo_keys[i - 1] = root->jo_keys[i];
    root->jo_key_lens[i - 1] = root->jo_key_lens[i];
    root->jo_vals[i - 1] = root->jo_vals[i];
  }
  root->jo_n--;
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_array_push(int kind, uint64_t h,
                                               void *data, int64_t dlen,
                                               int64_t iv, double fv,
                                               uint64_t child_h) {
  sa_cx_jval *root = sa_cx_json_find_node(h);
  if (!root || root->jk != 6) return 2;
  int32_t code;
  sa_cx_jval *child =
      sa_cx_json_make_child(kind, data, dlen, iv, fv, child_h, &code);
  if (!child) return code;
  root->ja = realloc(root->ja, (root->ja_n + 1) * sizeof(sa_cx_jval *));
  root->ja[root->ja_n++] = child;
  return 0;
}
static SA_UNUSED void *sa_cx_json_string_ptr(uint64_t h) {
  sa_cx_jval *v = sa_cx_json_find_node(h);
  if (!v || (v->jk != 5 && v->jk != 4)) return 0;
  return v->js;
}
static SA_UNUSED uint64_t sa_cx_json_string_len(uint64_t h) {
  sa_cx_jval *v = sa_cx_json_find_node(h);
  if (!v || (v->jk != 5 && v->jk != 4)) return 0;
  return v->js_len;
}
static SA_UNUSED int32_t sa_cx_json_value_count(uint64_t h, void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_jval *v = sa_cx_json_find_node(h);
  if (!v) return 2;
  if (v->jk == 6) { *(uint64_t *)out = v->ja_n; return 0; }
  if (v->jk == 7) { *(uint64_t *)out = v->jo_n; return 0; }
  return 1;
}
static SA_UNUSED int32_t sa_cx_json_free_node(uint64_t h) {
  if ((int64_t)h < 0) return 2;
  for (uint64_t i = 0; i < sa_cx_json_nodes_n; i++)
    if (sa_cx_json_nodes[i].h == h && sa_cx_json_nodes[i].alive) {
      sa_cx_json_nodes[i].alive = 0;
      return 0;
    }
  return 2;
}
static SA_UNUSED int32_t sa_cx_json_stringify_node(uint64_t h,
                                                   void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_jval *v = sa_cx_json_find_node(h);
  if (!v) return 2;
  sa_cx_jbuf b;
  b.buf = 0; b.len = 0; b.cap = 0;
  if (!sa_cx_json_stringify(&b, 0, v)) {
    free(b.buf);
    return 1;
  }
  *(uint64_t *)out = sa_cx_json_new_buf(b.buf ? b.buf : "", b.len);
  free(b.buf);
  return 0;
}
static SA_UNUSED void *sa_cx_json_buffer_data(uint64_t h) {
  sa_cx_json_buf_ent *e = sa_cx_json_find_buf(h);
  return e ? (void *)e->data : (void *)0;
}
static SA_UNUSED uint64_t sa_cx_json_buffer_len(uint64_t h) {
  sa_cx_json_buf_ent *e = sa_cx_json_find_buf(h);
  return e ? e->len : 0;
}
static SA_UNUSED int32_t sa_cx_json_buffer_free(uint64_t h) {
  sa_cx_json_buf_ent *e = sa_cx_json_find_buf(h);
  if (!e) return 2;
  e->alive = 0;
  return 0;
}
/* ---- writer family ---- */
static SA_UNUSED const char *sa_cx_json_indent_unit(int ws) {
  switch (ws) {
    case 1: return " ";
    case 2: return "  ";
    case 3: return "   ";
    case 4: return "    ";
    case 5: return "        ";
    case 6: return "\t";
    default: return "";
  }
}
static SA_UNUSED void sa_cx_jw_indent(sa_cx_jwriter *w, uint64_t depth) {
  const char *unit = sa_cx_json_indent_unit(w->ws);
  for (uint64_t i = 0; i < depth; i++) sa_cx_jbuf_puts(&w->buf, unit);
}
static SA_UNUSED int sa_cx_jw_sep(sa_cx_jwriter *w) {
  if (w->stack_n == 0) return 1;
  if (w->stack[w->stack_n - 1] == 7 && w->pending) {
    w->pending = 0;
    return 0;
  }
  uint64_t count = w->counts[w->stack_n - 1];
  if (count > 0) sa_cx_jbuf_put(&w->buf, ',');
  if (w->ws != 0) {
    sa_cx_jbuf_put(&w->buf, '\n');
    sa_cx_jw_indent(w, w->stack_n);
  }
  return 1;
}
static SA_UNUSED void sa_cx_jw_after_value(sa_cx_jwriter *w,
                                           int consumed) {
  w->started = 1;
  if (w->stack_n == 0) w->complete = 1;
  else if (consumed) w->counts[w->stack_n - 1]++;
}
static SA_UNUSED int sa_cx_jw_string_text(sa_cx_jwriter *w,
                                          const char *data, uint64_t n,
                                          sa_cx_jbuf *out) {
  if (w->str_arr) {
    char tmp[16];
    sa_cx_jbuf_put(out, '[');
    for (uint64_t i = 0; i < n; i++) {
      if (i) sa_cx_jbuf_put(out, ',');
      snprintf(tmp, sizeof tmp, "%d", (unsigned char)data[i]);
      sa_cx_jbuf_puts(out, tmp);
    }
    sa_cx_jbuf_put(out, ']');
    return 1;
  }
  return sa_cx_json_escape(out, data, n, w->esc_unicode);
}
static SA_UNUSED int sa_cx_jw_f64_text(sa_cx_jwriter *w, double v,
                                       sa_cx_jbuf *out) {
  if (sa_cx_json_f64_text(out, v)) return 1;
  if (!w->nonportable) return 0;
  uint64_t bits;
  memcpy(&bits, &v, sizeof bits);
  const char *word =
      (bits & 0x7fffffffffffffffULL) > 0x7ff0000000000000ULL ? "nan"
      : (bits >> 63) ? "-inf" : "inf";
  return sa_cx_json_escape(out, word, strlen(word), 0);
}
static SA_UNUSED int sa_cx_json_stringify_pretty(sa_cx_jwriter *w,
                                                  sa_cx_jbuf *b,
                                                  sa_cx_jval *v,
                                                  uint64_t depth) {
  char tmp[32];
  switch (v->jk) {
    case 0: sa_cx_jbuf_puts(b, "null"); return 1;
    case 1: sa_cx_jbuf_puts(b, v->jb ? "true" : "false"); return 1;
    case 2:
      snprintf(tmp, sizeof tmp, "%lld", (long long)v->ji);
      sa_cx_jbuf_puts(b, tmp);
      return 1;
    case 3: return sa_cx_jw_f64_text(w, v->jf, b);
    case 4: sa_cx_jbuf_putn(b, v->js, v->js_len); return 1;
    case 5: return sa_cx_json_escape(b, v->js, v->js_len,
                                     w->esc_unicode);
    case 6: {
      sa_cx_jbuf_put(b, '[');
      for (uint64_t i = 0; i < v->ja_n; i++) {
        if (w->ws != 0) {
          if (i) sa_cx_jbuf_put(b, ',');
          sa_cx_jbuf_put(b, '\n');
          const char *unit = sa_cx_json_indent_unit(w->ws);
          for (uint64_t d = 0; d < depth + 1; d++)
            sa_cx_jbuf_puts(b, unit);
        } else if (i) sa_cx_jbuf_put(b, ',');
        if (!sa_cx_json_stringify_pretty(w, b, v->ja[i], depth + 1))
          return 0;
      }
      if (w->ws != 0 && v->ja_n) {
        sa_cx_jbuf_put(b, '\n');
        const char *unit = sa_cx_json_indent_unit(w->ws);
        for (uint64_t d = 0; d < depth; d++) sa_cx_jbuf_puts(b, unit);
      }
      sa_cx_jbuf_put(b, ']');
      return 1;
    }
    case 7: {
      sa_cx_jbuf_put(b, '{');
      for (uint64_t i = 0; i < v->jo_n; i++) {
        if (w->ws != 0) {
          if (i) sa_cx_jbuf_put(b, ',');
          sa_cx_jbuf_put(b, '\n');
          const char *unit = sa_cx_json_indent_unit(w->ws);
          for (uint64_t d = 0; d < depth + 1; d++)
            sa_cx_jbuf_puts(b, unit);
        } else if (i) sa_cx_jbuf_put(b, ',');
        if (!sa_cx_json_escape(b, v->jo_keys[i], v->jo_key_lens[i],
                               w->esc_unicode))
          return 0;
        sa_cx_jbuf_puts(b, w->ws != 0 ? ": " : ":");
        if (!sa_cx_json_stringify_pretty(w, b, v->jo_vals[i],
                                         depth + 1))
          return 0;
      }
      if (w->ws != 0 && v->jo_n) {
        sa_cx_jbuf_put(b, '\n');
        const char *unit = sa_cx_json_indent_unit(w->ws);
        for (uint64_t d = 0; d < depth; d++) sa_cx_jbuf_puts(b, unit);
      }
      sa_cx_jbuf_put(b, '}');
      return 1;
    }
    default: return 0;
  }
}
static SA_UNUSED int sa_cx_jw_object_field(sa_cx_jwriter *w,
                                           const char *key,
                                           uint64_t klen) {
  if (w->stack_n == 0 || w->stack[w->stack_n - 1] != 7) return 0;
  /* the interpreter appends separator/indent before validating
     the key text, so a bad key leaves partial output */
  if (w->counts[w->stack_n - 1] > 0) sa_cx_jbuf_put(&w->buf, ',');
  if (w->ws != 0) {
    sa_cx_jbuf_put(&w->buf, '\n');
    sa_cx_jw_indent(w, w->stack_n);
  }
  sa_cx_jbuf qt;
  qt.buf = 0; qt.len = 0; qt.cap = 0;
  if (!sa_cx_jw_string_text(w, key, klen, &qt)) {
    free(qt.buf);
    return 0;
  }
  sa_cx_jbuf_putn(&w->buf, qt.buf ? qt.buf : "", qt.len);
  free(qt.buf);
  sa_cx_jbuf_puts(&w->buf, w->ws != 0 ? ": " : ":");
  w->pending = 1;
  w->counts[w->stack_n - 1]++;
  return 1;
}
static SA_UNUSED uint64_t sa_cx_jw_finish_internal(sa_cx_jwriter *w,
                                                   int *ok) {
  if (w->result != 0) {
    *ok = 1;
    return w->result;
  }
  if (!w->started || !w->complete || w->stack_n != 0) {
    *ok = 0;
    return 0;
  }
  uint64_t h = sa_cx_json_new_buf(w->buf.buf ? w->buf.buf : "",
                                  w->buf.len);
  w->result = h;
  *ok = 1;
  return h;
}
static SA_UNUSED sa_cx_jwriter *sa_cx_json_writer_of(uint64_t h) {
  sa_cx_jwriter *w = sa_cx_json_find_writer(h);
  if (!w || w->result != 0) return 0;
  return w;
}
static SA_UNUSED int32_t sa_cx_json_writer_new(int64_t ws, int64_t str_arr,
                                               int64_t esc,
                                               int64_t nonport,
                                               void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  if (ws < 0 || ws > 6) return 1;
  sa_cx_jwriter *w = calloc(1, sizeof(sa_cx_jwriter));
  w->ws = (int)ws;
  w->str_arr = str_arr != 0;
  w->esc_unicode = esc != 0;
  w->nonportable = nonport != 0;
  sa_cx_json_writers = realloc(sa_cx_json_writers,
      (sa_cx_json_writers_n + 1) * sizeof(sa_cx_json_writer_ent));
  uint64_t h = sa_fs_alloc();
  sa_cx_json_writers[sa_cx_json_writers_n].h = h;
  sa_cx_json_writers[sa_cx_json_writers_n].w = w;
  sa_cx_json_writers[sa_cx_json_writers_n].alive = 1;
  sa_cx_json_writers_n++;
  *(uint64_t *)out = h;
  return 0;
}
/* write-kind: 0 begin_object, 1 begin_array, 2 bool, 3 i64,
   4 f64, 5 string, 6 null, 7 node */
static SA_UNUSED int32_t sa_cx_json_writer_write(int kind, uint64_t h,
                                                 int64_t iv, double fv,
                                                 void *data, int64_t dlen,
                                                 uint64_t node_h) {
  sa_cx_jwriter *w = sa_cx_json_writer_of(h);
  if (!w) return 2;
  if (w->complete && w->stack_n == 0) return 1;
  if (kind == 0 || kind == 1) {
    int has_parent = w->stack_n != 0;
    int consumed = sa_cx_jw_sep(w);
    sa_cx_jbuf_put(&w->buf, kind == 0 ? '{' : '[');
    w->stack = realloc(w->stack, (w->stack_n + 1) * sizeof(int));
    w->counts = realloc(w->counts, (w->stack_n + 1) * sizeof(uint64_t));
    w->stack[w->stack_n] = kind == 0 ? 7 : 6;
    w->counts[w->stack_n] = 0;
    w->stack_n++;
    w->started = 1;
    w->complete = 0;
    if (has_parent && consumed && w->stack_n >= 2)
      w->counts[w->stack_n - 2]++;
    return 0;
  }
  sa_cx_jbuf text;
  text.buf = 0; text.len = 0; text.cap = 0;
  int ok = 1;
  char tmp[32];
  switch (kind) {
    case 2: sa_cx_jbuf_puts(&text, iv != 0 ? "true" : "false"); break;
    case 3:
      snprintf(tmp, sizeof tmp, "%lld", (long long)iv);
      sa_cx_jbuf_puts(&text, tmp);
      break;
    case 4: ok = sa_cx_jw_f64_text(w, fv, &text); break;
    case 6: sa_cx_jbuf_puts(&text, "null"); break;
    case 5: {
      uint64_t n;
      char *s = sa_cx_json_bytes(data, dlen, &n);
      if (!s) ok = 0;
      else {
        ok = sa_cx_jw_string_text(w, s, n, &text);
        free(s);
      }
      break;
    }
    default: {
      sa_cx_jval *v = sa_cx_json_find_node(node_h);
      if (!v) ok = 0;
      else ok = sa_cx_json_stringify_pretty(w, &text, v, w->stack_n);
      break;
    }
  }
  if (!ok) {
    free(text.buf);
    return 1;
  }
  int consumed = sa_cx_jw_sep(w);
  sa_cx_jbuf_putn(&w->buf, text.buf ? text.buf : "", text.len);
  free(text.buf);
  sa_cx_jw_after_value(w, consumed);
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_writer_end(int want, uint64_t h) {
  sa_cx_jwriter *w = sa_cx_json_writer_of(h);
  if (!w) return 2;
  if (w->stack_n == 0) return 1;
  if (w->stack[w->stack_n - 1] != want) return 1;
  uint64_t count = w->counts[w->stack_n - 1];
  w->stack_n--;
  if (w->ws != 0 && count > 0) {
    sa_cx_jbuf_put(&w->buf, '\n');
    sa_cx_jw_indent(w, w->stack_n);
  }
  sa_cx_jbuf_put(&w->buf, want == 7 ? '}' : ']');
  if (w->stack_n == 0) w->complete = 1;
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_writer_object_field(
    uint64_t h, void *key, int64_t klen) {
  sa_cx_jwriter *w = sa_cx_json_writer_of(h);
  if (!w) return 2;
  if (w->complete && w->stack_n == 0) return 1;
  uint64_t kn;
  char *k = sa_cx_json_bytes(key, klen, &kn);
  if (!k) return 1;
  int ok = sa_cx_jw_object_field(w, k, kn);
  free(k);
  return ok ? 0 : 1;
}
/* field-kind: 5 string, 1 bool, 2 i64, 3 f64, 0 null, 7 node */
static SA_UNUSED int32_t sa_cx_json_writer_field(int kind, uint64_t h,
                                                 void *key, int64_t klen,
                                                 void *data, int64_t dlen,
                                                 int64_t iv, double fv,
                                                 uint64_t node_h) {
  sa_cx_jwriter *w = sa_cx_json_writer_of(h);
  if (!w) return 2;
  if (w->complete && w->stack_n == 0) return 1;
  uint64_t kn;
  char *k = sa_cx_json_bytes(key, klen, &kn);
  if (!k) return 1;
  sa_cx_jbuf text;
  text.buf = 0; text.len = 0; text.cap = 0;
  int ok = 1;
  char tmp[32];
  switch (kind) {
    case 5: {
      uint64_t n;
      char *s = sa_cx_json_bytes(data, dlen, &n);
      if (!s) ok = 0;
      else {
        ok = sa_cx_jw_string_text(w, s, n, &text);
        free(s);
      }
      break;
    }
    case 1: sa_cx_jbuf_puts(&text, iv != 0 ? "true" : "false"); break;
    case 2:
      snprintf(tmp, sizeof tmp, "%lld", (long long)iv);
      sa_cx_jbuf_puts(&text, tmp);
      break;
    case 3: ok = sa_cx_jw_f64_text(w, fv, &text); break;
    case 0: sa_cx_jbuf_puts(&text, "null"); break;
    default: {
      sa_cx_jval *v = sa_cx_json_find_node(node_h);
      if (!v) ok = 0;
      else ok = sa_cx_json_stringify_pretty(w, &text, v, w->stack_n);
      break;
    }
  }
  if (!ok) {
    free(text.buf);
    free(k);
    return 1;
  }
  if (!sa_cx_jw_object_field(w, k, kn)) {
    free(text.buf);
    free(k);
    return 1;
  }
  free(k);
  sa_cx_jbuf_putn(&w->buf, text.buf ? text.buf : "", text.len);
  free(text.buf);
  w->pending = 0;
  w->started = 1;
  if (w->stack_n == 0) w->complete = 1;
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_writer_finish(uint64_t h, void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_jwriter *w = sa_cx_json_find_writer(h);
  if (!w) return 2;
  int ok;
  uint64_t bh = sa_cx_jw_finish_internal(w, &ok);
  if (!ok) return 1;
  *(uint64_t *)out = bh;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_json_writer_finish_buffer(uint64_t h) {
  sa_cx_jwriter *w = sa_cx_json_find_writer(h);
  if (!w) return 0;
  int ok;
  uint64_t bh = sa_cx_jw_finish_internal(w, &ok);
  return ok ? bh : 0;
}
static SA_UNUSED int32_t sa_cx_json_writer_free(uint64_t h) {
  if ((int64_t)h < 0) return 2;
  for (uint64_t i = 0; i < sa_cx_json_writers_n; i++)
    if (sa_cx_json_writers[i].h == h && sa_cx_json_writers[i].alive) {
      sa_cx_json_writers[i].alive = 0;
      return 0;
    }
  return 2;
}
/* ---- stream/scanner family ---- */
/* scan token: status 0 ok, 1 partial, 2 invalid; slice malloc'd
   when has_slice.  Kinds: 0 {, 1 }, 2 [, 3 ], 4 true, 5 false,
   6 null, 7 number, 9 string, 15 EOF. */
static SA_UNUSED int sa_cx_json_scan_string(const char *text, uint64_t n,
                                            uint64_t start,
                                            char **out, uint64_t *out_len,
                                            uint64_t *endpos) {
  /* returns 0 ok, 1 partial (End_of_file), 2 invalid */
  uint64_t i = start + 1;
  sa_cx_jbuf b;
  b.buf = 0; b.len = 0; b.cap = 0;
  for (;;) {
    if (i >= n) { free(b.buf); return 1; }
    unsigned char c = (unsigned char)text[i];
    if (c == '"') {
      i++;
      *out = b.buf ? b.buf : sa_cx_json_dup("", 0);
      *out_len = b.len;
      *endpos = i;
      return 0;
    }
    if (c == '\\') {
      i++;
      if (i >= n) { free(b.buf); return 1; }
      char e = text[i];
      i++;
      switch (e) {
        case '"': sa_cx_jbuf_put(&b, '"'); break;
        case '\\': sa_cx_jbuf_put(&b, '\\'); break;
        case '/': sa_cx_jbuf_put(&b, '/'); break;
        case 'b': sa_cx_jbuf_put(&b, '\b'); break;
        case 'f': sa_cx_jbuf_put(&b, '\f'); break;
        case 'n': sa_cx_jbuf_put(&b, '\n'); break;
        case 'r': sa_cx_jbuf_put(&b, '\r'); break;
        case 't': sa_cx_jbuf_put(&b, '\t'); break;
        case 'u': {
          if (i + 4 > n) { free(b.buf); return 1; }
          int cp = 0;
          for (int k = 0; k < 4; k++) {
            int hv = sa_cx_jhexval((unsigned char)text[i]);
            if (hv < 0) { free(b.buf); return 2; }
            cp = cp * 16 + hv;
            i++;
          }
          if (cp >= 55296 && cp <= 56319) {
            if (i + 1 < n && text[i] == '\\' && text[i + 1] == 'u') {
              i += 2;
              if (i + 4 > n) { free(b.buf); return 1; }
              int lo = 0;
              for (int k = 0; k < 4; k++) {
                int hv = sa_cx_jhexval((unsigned char)text[i]);
                if (hv < 0) { free(b.buf); return 2; }
                lo = lo * 16 + hv;
                i++;
              }
              if (lo < 56320 || lo > 57343) {
                free(b.buf);
                return 2;
              }
              sa_cx_jbuf_utf8(&b, 65536 + ((cp - 55296) << 10) +
                                      (lo - 56320));
            } else {
              free(b.buf);
              return 2;
            }
          } else if (cp >= 56320 && cp <= 57343) {
            free(b.buf);
            return 2;
          } else sa_cx_jbuf_utf8(&b, cp);
          break;
        }
        default: free(b.buf); return 2;
      }
    } else if (c < 32) {
      free(b.buf);
      return 2;
    } else {
      sa_cx_jbuf_put(&b, c);
      i++;
    }
  }
}
static SA_UNUSED int sa_cx_json_scan_number(const char *text, uint64_t n,
                                            uint64_t start,
                                            uint64_t *endpos) {
  uint64_t i = start;
  if (i < n && text[i] == '-') i++;
  if (i >= n) return 1;
  if (text[i] < '0' || text[i] > '9') return 2;
  if (text[i] == '0') i++;
  else while (i < n && text[i] >= '0' && text[i] <= '9') i++;
  if (i < n && text[i] == '.') {
    i++;
    if (i >= n) return 1;
    if (text[i] < '0' || text[i] > '9') return 2;
    while (i < n && text[i] >= '0' && text[i] <= '9') i++;
  }
  if (i < n && (text[i] == 'e' || text[i] == 'E')) {
    i++;
    if (i < n && (text[i] == '+' || text[i] == '-')) i++;
    if (i >= n) return 1;
    if (text[i] < '0' || text[i] > '9') return 2;
    while (i < n && text[i] >= '0' && text[i] <= '9') i++;
  }
  *endpos = i;
  return 0;
}
static SA_UNUSED int sa_cx_json_scan_token(const char *text, uint64_t n,
                                           uint64_t start, int ended,
                                           int64_t *kind, char **slice,
                                           uint64_t *slice_len,
                                           int *has_slice,
                                           uint64_t *newpos) {
  uint64_t i = start;
  *slice = 0;
  *slice_len = 0;
  *has_slice = 0;
  while (i < n && (text[i] == ' ' || text[i] == '\t' ||
                   text[i] == '\n' || text[i] == '\r' ||
                   text[i] == ',' || text[i] == ':'))
    i++;
  if (i >= n) {
    if (ended) {
      *kind = 15;
      *newpos = n;
      return 0;
    }
    *kind = 100;
    *newpos = n;
    return 1;
  }
  char c = text[i];
  if (c == '{') { *kind = 0; *newpos = i + 1; return 0; }
  if (c == '}') { *kind = 1; *newpos = i + 1; return 0; }
  if (c == '[') { *kind = 2; *newpos = i + 1; return 0; }
  if (c == ']') { *kind = 3; *newpos = i + 1; return 0; }
  if (c == 't' || c == 'f' || c == 'n') {
    const char *word = c == 't' ? "true" : c == 'f' ? "false" : "null";
    uint64_t wl = strlen(word);
    if (i + wl > n) {
      if (ended) { *kind = -1; *newpos = i; return 2; }
      *kind = 100;
      *newpos = i;
      return 1;
    }
    if (memcmp(text + i, word, (size_t)wl) == 0) {
      *kind = c == 't' ? 4 : c == 'f' ? 5 : 6;
      *newpos = i + wl;
      return 0;
    }
    *kind = -1;
    *newpos = i;
    return 2;
  }
  if (c == '"') {
    uint64_t endpos;
    int st = sa_cx_json_scan_string(text, n, i, slice, slice_len,
                                    &endpos);
    if (st == 1) {
      if (ended) { *kind = -1; *newpos = i; return 2; }
      *kind = 100;
      *newpos = i;
      return 1;
    }
    if (st == 2) { *kind = -1; *newpos = i; return 2; }
    *kind = 9;
    *has_slice = 1;
    *newpos = endpos;
    return 0;
  }
  if (c == '-' || (c >= '0' && c <= '9')) {
    uint64_t endpos;
    int st = sa_cx_json_scan_number(text, n, i, &endpos);
    if (st == 1) {
      if (ended) { *kind = -1; *newpos = i; return 2; }
      *kind = 100;
      *newpos = i;
      return 1;
    }
    if (st == 2) { *kind = -1; *newpos = i; return 2; }
    if (endpos >= n && !ended) {
      *kind = 100;
      *newpos = endpos;
      return 1;
    }
    *kind = 7;
    *slice = sa_cx_json_dup(text + i, endpos - i);
    *slice_len = endpos - i;
    *has_slice = 1;
    *newpos = endpos;
    return 0;
  }
  *kind = -1;
  *newpos = i;
  return 2;
}
static SA_UNUSED uint64_t sa_cx_json_stream_new(void *p, int64_t len) {
  if (len > 0 && !p) return 0;
  uint64_t n;
  char *text = sa_cx_json_bytes(p, len, &n);
  if (!text) return 0;
  sa_cx_json_streams = realloc(sa_cx_json_streams,
      (sa_cx_json_streams_n + 1) * sizeof(sa_cx_json_stream_ent));
  uint64_t h = sa_fs_alloc();
  sa_cx_json_stream_ent *e = &sa_cx_json_streams[sa_cx_json_streams_n];
  e->h = h;
  e->text = text;
  e->len = n;
  e->cap = n;
  e->pos = 0;
  e->slice = 0;
  e->slice_len = 0;
  e->has_slice = 0;
  e->ended = 1;
  e->alive = 1;
  sa_cx_json_streams_n++;
  return h;
}
static SA_UNUSED uint32_t sa_cx_json_stream_next(uint64_t h) {
  sa_cx_json_stream_ent *e = sa_cx_json_find_stream_in(
      sa_cx_json_streams, sa_cx_json_streams_n, h);
  if (!e) return 4294967295U;
  int64_t kind;
  char *slice;
  uint64_t slice_len, newpos;
  int has_slice;
  int st = sa_cx_json_scan_token(e->text, e->len, e->pos, 1, &kind,
                                 &slice, &slice_len, &has_slice,
                                 &newpos);
  if (st != 0) return 4294967295U;
  e->pos = newpos;
  e->slice = slice;
  e->slice_len = slice_len;
  e->has_slice = has_slice;
  return (uint32_t)kind;
}
static SA_UNUSED void *sa_cx_json_stream_slice_ptr(uint64_t h) {
  sa_cx_json_stream_ent *e = sa_cx_json_find_stream_in(
      sa_cx_json_streams, sa_cx_json_streams_n, h);
  if (!e || !e->has_slice) return 0;
  return e->slice;
}
static SA_UNUSED uint64_t sa_cx_json_stream_slice_len(uint64_t h) {
  sa_cx_json_stream_ent *e = sa_cx_json_find_stream_in(
      sa_cx_json_streams, sa_cx_json_streams_n, h);
  if (!e || !e->has_slice) return 0;
  return e->slice_len;
}
static SA_UNUSED int32_t sa_cx_json_stream_free_in(
    sa_cx_json_stream_ent *ents, uint64_t n, uint64_t h) {
  sa_cx_json_stream_ent *e = sa_cx_json_find_stream_in(ents, n, h);
  if (!e) return 2;
  e->alive = 0;
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_scanner_new(void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_json_scanners = realloc(sa_cx_json_scanners,
      (sa_cx_json_scanners_n + 1) * sizeof(sa_cx_json_stream_ent));
  uint64_t h = sa_fs_alloc();
  sa_cx_json_stream_ent *e = &sa_cx_json_scanners[sa_cx_json_scanners_n];
  e->h = h;
  e->text = sa_cx_json_dup("", 0);
  e->len = 0;
  e->cap = 0;
  e->pos = 0;
  e->slice = 0;
  e->slice_len = 0;
  e->has_slice = 0;
  e->ended = 0;
  e->alive = 1;
  sa_cx_json_scanners_n++;
  *(uint64_t *)out = h;
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_scanner_feed(uint64_t h, void *p,
                                                 int64_t len) {
  sa_cx_json_stream_ent *e = sa_cx_json_find_stream_in(
      sa_cx_json_scanners, sa_cx_json_scanners_n, h);
  if (!e) return 2;
  if (e->ended) return 1;
  if (len > 0 && !p) return 1;
  uint64_t n;
  char *data = sa_cx_json_bytes(p, len, &n);
  if (!data) return 1;
  if (e->len + n + 1 > e->cap) {
    e->cap = (e->len + n + 1) * 2;
    e->text = realloc(e->text, (size_t)e->cap);
  }
  memcpy(e->text + e->len, data, (size_t)n);
  e->len += n;
  e->text[e->len] = 0;
  free(data);
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_scanner_end_input(uint64_t h) {
  sa_cx_json_stream_ent *e = sa_cx_json_find_stream_in(
      sa_cx_json_scanners, sa_cx_json_scanners_n, h);
  if (!e) return 2;
  e->ended = 1;
  return 0;
}
static SA_UNUSED int32_t sa_cx_json_scanner_next(uint64_t h, void *tok) {
  if (!tok) return 1;
  *(uint32_t *)tok = 4294967295U;
  *(void **)((char *)tok + 8) = 0;
  *(uint64_t *)((char *)tok + 16) = 0;
  sa_cx_json_stream_ent *e = sa_cx_json_find_stream_in(
      sa_cx_json_scanners, sa_cx_json_scanners_n, h);
  if (!e) return 2;
  int64_t kind;
  char *slice;
  uint64_t slice_len, newpos;
  int has_slice;
  int st = sa_cx_json_scan_token(e->text, e->len, e->pos, e->ended,
                                 &kind, &slice, &slice_len, &has_slice,
                                 &newpos);
  if (st == 1) return 9;
  if (st == 2) return 1;
  e->pos = newpos;
  e->slice = slice;
  e->slice_len = slice_len;
  e->has_slice = has_slice;
  *(uint32_t *)tok = (uint32_t)kind;
  if (has_slice) {
    *(void **)((char *)tok + 8) = slice;
    *(uint64_t *)((char *)tok + 16) = slice_len;
  }
  return 0;
}
|};
  if toml_present then emit {|/* E-class toml whole-family core helpers (muse 60634, fourth
   of multipart/regex/json/toml/yaml; ts not mirrored): all 29
   sa_toml_* names mirrored from lib/interp.ml (TOML v1.0
   document model, tval kind 1 string/2 int/3 float/4 bool/
   5 datetime raw text/6 array/7 table, insertion order,
   created_as 0 implicit/1 dotted/2 header/3 inline so
   duplicate keys and table redefinitions are hard errors,
   strict scalar validation, dotted/quoted paths with explicit
   array indices, read out slots cleared before lookup with
   codes 0 ok/1 invalid/2 bad doc/3 missing, last_error text,
   set/push/remove/stringify write side).  Handles come from
   the shared next_handle counter (base 100000) that multipart
   also allocates from; the doc table is separate, so a
   multipart handle misses here and vice versa.  Free marks
   the entry dead and retains the tree and interned texts:
   the interpreter intern_text pointers from get_string/
   stringify/last_error survive free, and the intern cache
   keeps same-text pointer identity.  No dependency beyond
   libc. */
typedef struct {
  char *s;
  uint64_t n;
  uint64_t cap;
} sa_cx_tbuf;
static SA_UNUSED void sa_cx_tbuf_putn(sa_cx_tbuf *b, const char *s,
                                      uint64_t n) {
  if (b->n + n + 1 > b->cap) {
    uint64_t cap = b->cap ? b->cap : 32;
    while (cap < b->n + n + 1) cap *= 2;
    b->s = realloc(b->s, (size_t)cap);
    b->cap = cap;
  }
  if (n) memcpy(b->s + b->n, s, (size_t)n);
  b->n += n;
  b->s[b->n] = 0;
}
static SA_UNUSED void sa_cx_tbuf_putc(sa_cx_tbuf *b, char c) {
  sa_cx_tbuf_putn(b, &c, 1);
}
static SA_UNUSED void sa_cx_tbuf_puts(sa_cx_tbuf *b, const char *s) {
  sa_cx_tbuf_putn(b, s, strlen(s));
}
typedef struct sa_cx_tval {
  int tk;
  int tb;
  int64_t ti;
  double tf;
  char *ts;
  uint64_t ts_len;
  struct sa_cx_tval **ta;
  uint64_t ta_n;
  uint64_t ta_cap;
  char **tk_keys;
  uint64_t *tk_key_lens;
  struct sa_cx_tval **tk_vals;
  uint64_t tk_n;
  uint64_t tk_cap;
  int t_aot;
  int t_created;
  int t_header;
} sa_cx_tval;
typedef struct {
  uint64_t h;
  int alive;
  sa_cx_tval *root;
} sa_cx_toml_doc;
static sa_cx_toml_doc *sa_cx_toml_docs SA_UNUSED;
static uint64_t sa_cx_toml_docs_n SA_UNUSED;
static char *sa_cx_toml_err SA_UNUSED;
static uint64_t sa_cx_toml_err_len SA_UNUSED;
typedef struct {
  char *s;
  uint64_t n;
} sa_cx_toml_intern_ent;
static sa_cx_toml_intern_ent *sa_cx_toml_interns SA_UNUSED;
static uint64_t sa_cx_toml_interns_n SA_UNUSED;
static SA_UNUSED char *sa_cx_toml_dup(const char *s, uint64_t n) {
  char *copy = malloc(n ? (size_t)n : 1);
  if (n) memcpy(copy, s, (size_t)n);
  return copy;
}
static SA_UNUSED char *sa_cx_toml_intern(const char *s, uint64_t n) {
  for (uint64_t i = 0; i < sa_cx_toml_interns_n; i++)
    if (sa_cx_toml_interns[i].n == n &&
        (n == 0 || memcmp(sa_cx_toml_interns[i].s, s, (size_t)n) == 0))
      return sa_cx_toml_interns[i].s;
  sa_cx_toml_interns = realloc(
      sa_cx_toml_interns,
      (sa_cx_toml_interns_n + 1) * sizeof(sa_cx_toml_intern_ent));
  char *copy = sa_cx_toml_dup(s, n);
  sa_cx_toml_interns[sa_cx_toml_interns_n].s = copy;
  sa_cx_toml_interns[sa_cx_toml_interns_n].n = n;
  sa_cx_toml_interns_n++;
  return copy;
}
static SA_UNUSED void sa_cx_toml_out_str(void *out_ptr, void *out_len,
                                         const char *s, uint64_t n) {
  *(void **)out_ptr = sa_cx_toml_intern(s, n);
  *(uint64_t *)out_len = n;
}
static SA_UNUSED sa_cx_tval *sa_cx_tnew(int tk) {
  sa_cx_tval *v = calloc(1, sizeof(sa_cx_tval));
  v->tk = tk;
  return v;
}
static SA_UNUSED sa_cx_tval *sa_cx_ttable(int created) {
  sa_cx_tval *v = sa_cx_tnew(7);
  v->t_created = created;
  return v;
}
static SA_UNUSED int64_t sa_cx_tfind(sa_cx_tval *table, const char *key,
                                     uint64_t klen) {
  for (uint64_t i = 0; i < table->tk_n; i++)
    if (table->tk_key_lens[i] == klen &&
        (klen == 0 ||
         memcmp(table->tk_keys[i], key, (size_t)klen) == 0))
      return (int64_t)i;
  return -1;
}
static SA_UNUSED void sa_cx_tappend(sa_cx_tval *table, const char *key,
                                    uint64_t klen, sa_cx_tval *value) {
  if (table->tk_n == table->tk_cap) {
    table->tk_cap = table->tk_cap ? table->tk_cap * 2 : 8;
    table->tk_keys =
        realloc(table->tk_keys, table->tk_cap * sizeof(char *));
    table->tk_key_lens =
        realloc(table->tk_key_lens, table->tk_cap * sizeof(uint64_t));
    table->tk_vals =
        realloc(table->tk_vals, table->tk_cap * sizeof(sa_cx_tval *));
  }
  table->tk_keys[table->tk_n] = sa_cx_toml_dup(key, klen);
  table->tk_key_lens[table->tk_n] = klen;
  table->tk_vals[table->tk_n] = value;
  table->tk_n++;
}
static SA_UNUSED void sa_cx_ta_push(sa_cx_tval *arr, sa_cx_tval *value) {
  if (arr->ta_n == arr->ta_cap) {
    arr->ta_cap = arr->ta_cap ? arr->ta_cap * 2 : 8;
    arr->ta = realloc(arr->ta, arr->ta_cap * sizeof(sa_cx_tval *));
  }
  arr->ta[arr->ta_n++] = value;
}
typedef struct {
  const unsigned char *s;
  uint64_t n;
  uint64_t pos;
  int failed;
  char *err;
  uint64_t err_len;
} sa_cx_tparse;
static SA_UNUSED int sa_cx_tfail(sa_cx_tparse *p, int dup,
                                 const char *msg, uint64_t msg_len) {
  if (!p->failed) {
    uint64_t line = 1, col = 1;
    uint64_t lim = p->pos < p->n ? p->pos : p->n;
    for (uint64_t i = 0; i < lim; i++) {
      if (p->s[i] == '\n') { line++; col = 1; }
      else col++;
    }
    sa_cx_tbuf b = {0, 0, 0};
    char tmp[96];
    sa_cx_tbuf_puts(&b, "toml: ");
    sa_cx_tbuf_puts(&b, dup ? "duplicate key" : "syntax error");
    sa_cx_tbuf_puts(&b, " (");
    sa_cx_tbuf_putn(&b, msg, msg_len);
    snprintf(tmp, sizeof tmp, ") at line %llu, col %llu",
             (unsigned long long)line, (unsigned long long)col);
    sa_cx_tbuf_puts(&b, tmp);
    p->err = b.s;
    p->err_len = b.n;
    p->failed = 1;
  }
  return 0;
}
static SA_UNUSED int sa_cx_tfail_s(sa_cx_tparse *p, const char *msg) {
  return sa_cx_tfail(p, 0, msg, strlen(msg));
}
static SA_UNUSED int sa_cx_tpeek(sa_cx_tparse *p) {
  return p->pos < p->n ? p->s[p->pos] : -1;
}
static SA_UNUSED void sa_cx_tskip_inline_ws(sa_cx_tparse *p) {
  while (p->pos < p->n && (p->s[p->pos] == ' ' || p->s[p->pos] == '\t'))
    p->pos++;
}
static SA_UNUSED void sa_cx_tskip_comment(sa_cx_tparse *p) {
  if (sa_cx_tpeek(p) == '#')
    while (p->pos < p->n && p->s[p->pos] != '\n') p->pos++;
}
static SA_UNUSED void sa_cx_tskip_trivia(sa_cx_tparse *p) {
  int go = 1;
  while (go && p->pos < p->n) {
    unsigned char c = p->s[p->pos];
    if (c == ' ' || c == '\t' || c == '\n' || c == '\r') p->pos++;
    else if (c == '#') sa_cx_tskip_comment(p);
    else go = 0;
  }
}
static SA_UNUSED int sa_cx_texpect_eol(sa_cx_tparse *p) {
  sa_cx_tskip_inline_ws(p);
  sa_cx_tskip_comment(p);
  if (p->pos < p->n) {
    if (p->s[p->pos] == '\r') p->pos++;
    if (p->pos < p->n && p->s[p->pos] == '\n') p->pos++;
    else return sa_cx_tfail_s(p, "expected end of line");
  }
  return 1;
}
static SA_UNUSED void sa_cx_tadd_utf8(sa_cx_tbuf *b, uint32_t cp) {
  char tmp[4];
  if (cp < 0x80) {
    sa_cx_tbuf_putc(b, (char)cp);
  } else if (cp < 0x800) {
    tmp[0] = (char)(0xC0 | (cp >> 6));
    tmp[1] = (char)(0x80 | (cp & 0x3F));
    sa_cx_tbuf_putn(b, tmp, 2);
  } else if (cp < 0x10000) {
    tmp[0] = (char)(0xE0 | (cp >> 12));
    tmp[1] = (char)(0x80 | ((cp >> 6) & 0x3F));
    tmp[2] = (char)(0x80 | (cp & 0x3F));
    sa_cx_tbuf_putn(b, tmp, 3);
  } else {
    tmp[0] = (char)(0xF0 | (cp >> 18));
    tmp[1] = (char)(0x80 | ((cp >> 12) & 0x3F));
    tmp[2] = (char)(0x80 | ((cp >> 6) & 0x3F));
    tmp[3] = (char)(0x80 | (cp & 0x3F));
    sa_cx_tbuf_putn(b, tmp, 4);
  }
}
static SA_UNUSED int sa_cx_thexval(unsigned char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}
static SA_UNUSED int sa_cx_tparse_escape(sa_cx_tparse *p, sa_cx_tbuf *b) {
  int c = sa_cx_tpeek(p);
  if (c < 0) return sa_cx_tfail_s(p, "dangling escape");
  p->pos++;
  switch (c) {
    case 'b': sa_cx_tbuf_putc(b, '\b'); return 1;
    case 't': sa_cx_tbuf_putc(b, '\t'); return 1;
    case 'n': sa_cx_tbuf_putc(b, '\n'); return 1;
    case 'f': sa_cx_tbuf_putc(b, '\f'); return 1;
    case 'r': sa_cx_tbuf_putc(b, '\r'); return 1;
    case '"': sa_cx_tbuf_putc(b, '"'); return 1;
    case '\\': sa_cx_tbuf_putc(b, '\\'); return 1;
    case 'e': sa_cx_tbuf_putc(b, '\x1b'); return 1;
    case 'u':
    case 'U': {
      uint64_t digits = c == 'u' ? 4 : 8;
      if (p->pos + digits > p->n)
        return sa_cx_tfail_s(p, "short unicode escape");
      uint32_t cp = 0;
      for (uint64_t i = 0; i < digits; i++) {
        int d = sa_cx_thexval(p->s[p->pos + i]);
        if (d < 0) return sa_cx_tfail_s(p, "bad unicode escape");
        cp = cp * 16 + (uint32_t)d;
      }
      p->pos += digits;
      if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
        return sa_cx_tfail_s(p, "invalid unicode scalar");
      sa_cx_tadd_utf8(b, cp);
      return 1;
    }
    default: return sa_cx_tfail_s(p, "unknown escape");
  }
}
static SA_UNUSED int sa_cx_tstarts_with(sa_cx_tparse *p, const char *s) {
  uint64_t m = strlen(s);
  return p->pos + m <= p->n && memcmp(p->s + p->pos, s, (size_t)m) == 0;
}
/* pos is just past the opening quote(s); result in b (reset) */
static SA_UNUSED int sa_cx_tparse_basic_string(sa_cx_tparse *p,
                                               int multiline,
                                               sa_cx_tbuf *b) {
  b->n = 0;
  if (multiline) {
    if (sa_cx_tpeek(p) == '\r') p->pos++;
    if (sa_cx_tpeek(p) == '\n') p->pos++;
  }
  for (;;) {
    int c = sa_cx_tpeek(p);
    if (c < 0) return sa_cx_tfail_s(p, "unterminated string");
    if (multiline && sa_cx_tstarts_with(p, "\"\"\"")) {
      p->pos += 3;
      int extra = 0;
      while (extra < 2 && sa_cx_tpeek(p) == '"') {
        sa_cx_tbuf_putc(b, '"');
        p->pos++;
        extra++;
      }
      return 1;
    } else if (!multiline && c == '"') {
      p->pos++;
      return 1;
    } else if (!multiline && c == '\n') {
      return sa_cx_tfail_s(p, "newline in string");
    } else if (c == '\\') {
      p->pos++;
      int trimmed = 0;
      if (multiline) {
        uint64_t q = p->pos;
        int saw_ws = 0;
        while (q < p->n && (p->s[q] == ' ' || p->s[q] == '\t' ||
                            p->s[q] == '\n' || p->s[q] == '\r')) {
          saw_ws = 1;
          q++;
        }
        if (saw_ws) { p->pos = q; trimmed = 1; }
      }
      if (!trimmed && !sa_cx_tparse_escape(p, b)) return 0;
    } else {
      sa_cx_tbuf_putc(b, (char)c);
      p->pos++;
    }
  }
}
static SA_UNUSED int sa_cx_tparse_literal_string(sa_cx_tparse *p,
                                                 int multiline,
                                                 sa_cx_tbuf *b) {
  b->n = 0;
  if (multiline) {
    if (sa_cx_tpeek(p) == '\r') p->pos++;
    if (sa_cx_tpeek(p) == '\n') p->pos++;
  }
  for (;;) {
    int c = sa_cx_tpeek(p);
    if (c < 0) return sa_cx_tfail_s(p, "unterminated literal string");
    if (multiline && sa_cx_tstarts_with(p, "'''")) {
      p->pos += 3;
      int extra = 0;
      while (extra < 2 && sa_cx_tpeek(p) == '\'') {
        sa_cx_tbuf_putc(b, '\'');
        p->pos++;
        extra++;
      }
      return 1;
    } else if (!multiline && c == '\'') {
      p->pos++;
      return 1;
    } else if (!multiline && c == '\n') {
      return sa_cx_tfail_s(p, "newline in literal string");
    } else {
      sa_cx_tbuf_putc(b, (char)c);
      p->pos++;
    }
  }
}
typedef struct {
  char **segs;
  uint64_t *lens;
  uint64_t n;
  uint64_t cap;
} sa_cx_tsegs;
static SA_UNUSED void sa_cx_tsegs_push(sa_cx_tsegs *g, const char *s,
                                       uint64_t n) {
  if (g->n == g->cap) {
    g->cap = g->cap ? g->cap * 2 : 8;
    g->segs = realloc(g->segs, g->cap * sizeof(char *));
    g->lens = realloc(g->lens, g->cap * sizeof(uint64_t));
  }
  g->segs[g->n] = sa_cx_toml_dup(s, n);
  g->lens[g->n] = n;
  g->n++;
}
static SA_UNUSED void sa_cx_tsegs_free(sa_cx_tsegs *g) {
  for (uint64_t i = 0; i < g->n; i++) free(g->segs[i]);
  free(g->segs);
  free(g->lens);
  g->segs = 0;
  g->lens = 0;
  g->n = 0;
  g->cap = 0;
}
static SA_UNUSED int sa_cx_tparse_key_segment(sa_cx_tparse *p,
                                              sa_cx_tbuf *b) {
  sa_cx_tskip_inline_ws(p);
  int c = sa_cx_tpeek(p);
  if (c < 0) return sa_cx_tfail_s(p, "expected key");
  if (c == '"') {
    p->pos++;
    return sa_cx_tparse_basic_string(p, 0, b);
  }
  if (c == '\'') {
    p->pos++;
    return sa_cx_tparse_literal_string(p, 0, b);
  }
  uint64_t start = p->pos;
  while (p->pos < p->n) {
    unsigned char ch = p->s[p->pos];
    if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') ||
        (ch >= '0' && ch <= '9') || ch == '_' || ch == '-')
      p->pos++;
    else
      break;
  }
  if (p->pos == start) return sa_cx_tfail_s(p, "expected key");
  b->n = 0;
  sa_cx_tbuf_putn(b, (const char *)p->s + start, p->pos - start);
  return 1;
}
static SA_UNUSED int sa_cx_tparse_dotted_key(sa_cx_tparse *p,
                                             sa_cx_tsegs *g) {
  sa_cx_tbuf b = {0, 0, 0};
  for (;;) {
    if (!sa_cx_tparse_key_segment(p, &b)) { free(b.s); return 0; }
    sa_cx_tsegs_push(g, b.s ? b.s : "", b.n);
    sa_cx_tskip_inline_ws(p);
    if (sa_cx_tpeek(p) == '.') p->pos++;
    else break;
  }
  free(b.s);
  return 1;
}
static SA_UNUSED sa_cx_tval *sa_cx_tdescend(sa_cx_tparse *p,
                                            sa_cx_tval *v) {
  if (v->tk == 7) {
    if (v->t_created == 3) {
      sa_cx_tfail_s(p, "cannot extend an inline table");
      return 0;
    }
    return v;
  }
  if (v->tk == 6 && v->t_aot) {
    if (v->ta_n > 0 && v->ta[v->ta_n - 1]->tk == 7)
      return v->ta[v->ta_n - 1];
    sa_cx_tfail_s(p, "empty array of tables");
    return 0;
  }
  sa_cx_tfail_s(p, "key conflicts with an existing value");
  return 0;
}
static SA_UNUSED sa_cx_tval *sa_cx_tnavigate(sa_cx_tparse *p,
                                             sa_cx_tval *root,
                                             sa_cx_tsegs *g,
                                             uint64_t count, int flavor) {
  sa_cx_tval *current = root;
  for (uint64_t i = 0; i < count; i++) {
    int64_t idx = sa_cx_tfind(current, g->segs[i], g->lens[i]);
    if (idx >= 0) {
      current = sa_cx_tdescend(p, current->tk_vals[idx]);
      if (!current) return 0;
    } else {
      sa_cx_tval *t = sa_cx_ttable(flavor);
      sa_cx_tappend(current, g->segs[i], g->lens[i], t);
      current = t;
    }
  }
  return current;
}
static SA_UNUSED int sa_cx_tinsert_value(sa_cx_tparse *p,
                                         sa_cx_tval *table,
                                         const char *key, uint64_t klen,
                                         sa_cx_tval *value) {
  if (sa_cx_tfind(table, key, klen) >= 0)
    return sa_cx_tfail(p, 1, key, klen);
  sa_cx_tappend(table, key, klen, value);
  return 1;
}
static SA_UNUSED int sa_cx_tis_digit(unsigned char c) {
  return c >= '0' && c <= '9';
}
static SA_UNUSED int sa_cx_tlooks_like_datetime(const unsigned char *t,
                                                uint64_t m) {
  return (m >= 5 && sa_cx_tis_digit(t[0]) && sa_cx_tis_digit(t[1]) &&
          sa_cx_tis_digit(t[2]) && sa_cx_tis_digit(t[3]) && t[4] == '-') ||
         (m >= 5 && sa_cx_tis_digit(t[0]) && sa_cx_tis_digit(t[1]) &&
          t[2] == ':');
}
static SA_UNUSED int sa_cx_tparse_int_token(const unsigned char *t,
                                            uint64_t m, int64_t *out) {
  if (m == 0) return 0;
  uint64_t i = 0;
  int neg = 0;
  if (t[0] == '+' || t[0] == '-') { neg = t[0] == '-'; i = 1; }
  int base = 10;
  if (i + 1 < m && t[i] == '0') {
    if (t[i + 1] == 'x') { base = 16; i += 2; }
    else if (t[i + 1] == 'o') { base = 8; i += 2; }
    else if (t[i + 1] == 'b') { base = 2; i += 2; }
  }
  if (i >= m) return 0;
  uint64_t limit = neg ? 0x8000000000000000ULL : 0x7FFFFFFFFFFFFFFFULL;
  uint64_t acc = 0;
  for (; i < m; i++) {
    unsigned char c = t[i];
    int d;
    if (sa_cx_tis_digit(c)) d = c - '0';
    else if (c >= 'a' && c <= 'f') d = c - 'a' + 10;
    else if (c >= 'A' && c <= 'F') d = c - 'A' + 10;
    else return 0;
    if (d >= base) return 0;
    if (acc > (limit - (uint64_t)d) / (uint64_t)base) return 0;
    acc = acc * (uint64_t)base + (uint64_t)d;
  }
  *out = neg ? (int64_t)(0 - acc) : (int64_t)acc;
  return 1;
}
static SA_UNUSED int sa_cx_tparse_float_token(const unsigned char *t,
                                              uint64_t m, double *out) {
  uint64_t i = 0;
  if (m > 0 && (t[0] == '+' || t[0] == '-')) i = 1;
  uint64_t rest_n = i < m ? m - i : 0;
  if ((rest_n == 3 && memcmp(t + i, "inf", 3) == 0) ||
      (rest_n == 3 && memcmp(t + i, "nan", 3) == 0)) {
    char tmp[8];
    memcpy(tmp, t, (size_t)m);
    tmp[m] = 0;
    *out = strtod(tmp, 0);
    return 1;
  }
  uint64_t digits = 0;
  while (i < m && sa_cx_tis_digit(t[i])) { i++; digits++; }
  uint64_t frac_digits = 0;
  if (i < m && t[i] == '.') {
    i++;
    while (i < m && sa_cx_tis_digit(t[i])) { i++; frac_digits++; }
  }
  if (digits == 0 && frac_digits == 0) return 0;
  if (i < m && (t[i] == 'e' || t[i] == 'E')) {
    i++;
    if (i < m && (t[i] == '+' || t[i] == '-')) i++;
    uint64_t edigits = 0;
    while (i < m && sa_cx_tis_digit(t[i])) { i++; edigits++; }
    if (edigits == 0) return 0;
  }
  if (i != m) return 0;
  char *tmp = malloc((size_t)m + 1);
  memcpy(tmp, t, (size_t)m);
  tmp[m] = 0;
  *out = strtod(tmp, 0);
  free(tmp);
  return 1;
}
/* Strict TOML v1.0 scalar validation mirror: categories
   1 int, 2 float, 3 datetime, 4 inf/nan, 0 invalid. */
typedef struct {
  const unsigned char *t;
  uint64_t m;
} sa_cx_tscalar;
static SA_UNUSED int sa_cx_tdigit_at(sa_cx_tscalar *s, uint64_t i) {
  return i < s->m && sa_cx_tis_digit(s->t[i]);
}
static SA_UNUSED int sa_cx_tnum(sa_cx_tscalar *s, uint64_t i, uint64_t len,
                                int *out) {
  if (i + len > s->m) return 0;
  int acc = 0;
  for (uint64_t j = i; j < i + len; j++) {
    if (!sa_cx_tis_digit(s->t[j])) return 0;
    acc = acc * 10 + (s->t[j] - '0');
  }
  *out = acc;
  return 1;
}
static SA_UNUSED void sa_cx_tdigits_us(sa_cx_tscalar *s, uint64_t i,
                                       int radix, uint64_t *count_out,
                                       uint64_t *next_out) {
  uint64_t j = i, count = 0;
  int prev_dig = 0;
  for (;;) {
    int is_dig = 0;
    if (j < s->m) {
      unsigned char c = s->t[j];
      if (radix == 16)
        is_dig = sa_cx_tis_digit(c) || (c >= 'a' && c <= 'f') ||
                 (c >= 'A' && c <= 'F');
      else if (radix == 8)
        is_dig = c >= '0' && c <= '7';
      else if (radix == 2)
        is_dig = c == '0' || c == '1';
      else
        is_dig = sa_cx_tis_digit(c);
    }
    if (is_dig) {
      j++;
      count++;
      prev_dig = 1;
    } else if (j < s->m && s->t[j] == '_' && prev_dig && j + 1 < s->m) {
      unsigned char c = s->t[j + 1];
      int next_dig;
      if (radix == 16)
        next_dig = sa_cx_tis_digit(c) || (c >= 'a' && c <= 'f') ||
                   (c >= 'A' && c <= 'F');
      else if (radix == 8)
        next_dig = c >= '0' && c <= '7';
      else if (radix == 2)
        next_dig = c == '0' || c == '1';
      else
        next_dig = sa_cx_tis_digit(c);
      if (!next_dig) break;
      j++;
      prev_dig = 0;
    } else
      break;
  }
  *count_out = count;
  *next_out = j;
}
static SA_UNUSED int sa_cx_tvalid_date(sa_cx_tscalar *s, uint64_t i,
                                       uint64_t *next_out) {
  int y, mo, d;
  if (!sa_cx_tnum(s, i, 4, &y) || !sa_cx_tnum(s, i + 5, 2, &mo) ||
      !sa_cx_tnum(s, i + 8, 2, &d))
    return 0;
  if (!(i + 10 <= s->m && s->t[i + 4] == '-' && s->t[i + 7] == '-' &&
        mo >= 1 && mo <= 12))
    return 0;
  int leap = y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);
  int dim = mo == 2 ? (leap ? 29 : 28)
            : (mo == 4 || mo == 6 || mo == 9 || mo == 11) ? 30 : 31;
  if (d < 1 || d > dim) return 0;
  *next_out = i + 10;
  return 1;
}
static SA_UNUSED int sa_cx_tvalid_time(sa_cx_tscalar *s, uint64_t i,
                                       uint64_t *next_out) {
  int h, mi, sec;
  if (!sa_cx_tnum(s, i, 2, &h) || !sa_cx_tnum(s, i + 3, 2, &mi) ||
      !sa_cx_tnum(s, i + 6, 2, &sec))
    return 0;
  if (!(i + 8 <= s->m && s->t[i + 2] == ':' && s->t[i + 5] == ':' &&
        h <= 23 && mi <= 59 && sec <= 59))
    return 0;
  uint64_t j = i + 8;
  if (j < s->m && s->t[j] == '.') {
    uint64_t k = j + 1;
    while (sa_cx_tdigit_at(s, k)) k++;
    if (k == j + 1) return 0;
    *next_out = k;
  } else
    *next_out = j;
  return 1;
}
static SA_UNUSED int sa_cx_tvalidate_scalar(const unsigned char *t,
                                            uint64_t m) {
  sa_cx_tscalar sc;
  sc.t = t;
  sc.m = m;
  int datetime_cat;
  if (m >= 10 && sa_cx_tdigit_at(&sc, 0) && !sa_cx_tdigit_at(&sc, 4) &&
      t[4] == '-') {
    uint64_t j;
    if (!sa_cx_tvalid_date(&sc, 0, &j)) {
      datetime_cat = 0;
    } else if (j == m) {
      datetime_cat = 3;
    } else if (t[j] == 'T' || t[j] == 't') {
      uint64_t k;
      if (!sa_cx_tvalid_time(&sc, j + 1, &k)) {
        datetime_cat = 0;
      } else if (k == m) {
        datetime_cat = 3;
      } else if ((t[k] == 'Z' || t[k] == 'z') && k + 1 == m) {
        datetime_cat = 3;
      } else if (t[k] == '+' || t[k] == '-') {
        int oh, om;
        if (sa_cx_tnum(&sc, k + 1, 2, &oh) &&
            sa_cx_tnum(&sc, k + 4, 2, &om) && k + 6 == m &&
            t[k + 3] == ':' && oh <= 23 && om <= 59)
          datetime_cat = 3;
        else
          datetime_cat = 0;
      } else
        datetime_cat = 0;
    } else
      datetime_cat = 0;
  } else if (m >= 8 && sa_cx_tdigit_at(&sc, 0) &&
             sa_cx_tdigit_at(&sc, 1) && t[2] == ':') {
    uint64_t k;
    datetime_cat =
        (sa_cx_tvalid_time(&sc, 0, &k) && k == m) ? 3 : 0;
  } else
    datetime_cat = -1;
  if (datetime_cat >= 0) return datetime_cat;
  uint64_t i = 0;
  int is_signed = 0;
  if (m > 0 && (t[0] == '+' || t[0] == '-')) { is_signed = 1; i = 1; }
  uint64_t rest_n = i < m ? m - i : 0;
  if (rest_n == 3 &&
      (memcmp(t + i, "inf", 3) == 0 || memcmp(t + i, "nan", 3) == 0))
    return 4;
  if (!is_signed && m >= 2 && t[0] == '0' &&
      (t[1] == 'x' || t[1] == 'o' || t[1] == 'b')) {
    int radix = t[1] == 'x' ? 16 : t[1] == 'o' ? 8 : 2;
    uint64_t count, j;
    sa_cx_tdigits_us(&sc, 2, radix, &count, &j);
    return count > 0 && j == m ? 1 : 0;
  }
  if (!sa_cx_tdigit_at(&sc, i)) return 0;
  int int_ok;
  uint64_t j;
  if (t[i] == '0') {
    int_ok = !sa_cx_tdigit_at(&sc, i + 1) &&
             !(i + 1 < m && t[i + 1] == '_');
    j = i + 1;
  } else {
    uint64_t count;
    sa_cx_tdigits_us(&sc, i, 10, &count, &j);
    int_ok = count > 0;
  }
  if (!int_ok) return 0;
  int is_float = 0, ok = 1;
  if (j < m && t[j] == '.') {
    is_float = 1;
    uint64_t count, k;
    sa_cx_tdigits_us(&sc, j + 1, 10, &count, &k);
    if (count == 0) ok = 0;
    j = k;
  }
  if (ok && j < m && (t[j] == 'e' || t[j] == 'E')) {
    is_float = 1;
    uint64_t k = j + 1;
    if (k < m && (t[k] == '+' || t[k] == '-')) k++;
    uint64_t count, k2;
    sa_cx_tdigits_us(&sc, k, 10, &count, &k2);
    if (count == 0) ok = 0;
    j = k2;
  }
  if (!ok || j != m) return 0;
  return is_float ? 2 : 1;
}
static SA_UNUSED sa_cx_tval *sa_cx_tparse_scalar_token(
    sa_cx_tparse *p, const unsigned char *t, uint64_t m) {
  if ((m == 4 && memcmp(t, "true", 4) == 0) ||
      (m == 5 && memcmp(t, "false", 5) == 0)) {
    sa_cx_tval *v = sa_cx_tnew(4);
    v->tb = m == 4;
    return v;
  }
  int cat = sa_cx_tvalidate_scalar(t, m);
  if (cat == 0) {
    sa_cx_tfail_s(p, "unrecognized value");
    return 0;
  }
  if (cat == 3) {
    sa_cx_tval *v = sa_cx_tnew(5);
    v->ts = sa_cx_toml_dup((const char *)t, m);
    v->ts_len = m;
    return v;
  }
  if (m > 128) {
    sa_cx_tfail_s(p, "unrecognized value");
    return 0;
  }
  unsigned char *cleaned = malloc(m ? (size_t)m : 1);
  uint64_t cn = 0;
  for (uint64_t i = 0; i < m; i++)
    if (t[i] != '_') cleaned[cn++] = t[i];
  sa_cx_tval *v = 0;
  if (cat == 1) {
    int64_t iv;
    if (sa_cx_tparse_int_token(cleaned, cn, &iv)) {
      v = sa_cx_tnew(2);
      v->ti = iv;
    }
  } else {
    double fv;
    if (sa_cx_tparse_float_token(cleaned, cn, &fv)) {
      v = sa_cx_tnew(3);
      v->tf = fv;
    }
  }
  free(cleaned);
  if (!v) sa_cx_tfail_s(p, "unrecognized value");
  return v;
}
static SA_UNUSED sa_cx_tval *sa_cx_tparse_value(sa_cx_tparse *p);
static SA_UNUSED int sa_cx_tparse_keyval_into(sa_cx_tparse *p,
                                              sa_cx_tval *table) {
  sa_cx_tsegs g = {0, 0, 0, 0};
  if (!sa_cx_tparse_dotted_key(p, &g)) { sa_cx_tsegs_free(&g); return 0; }
  sa_cx_tskip_inline_ws(p);
  if (sa_cx_tpeek(p) != '=') {
    sa_cx_tsegs_free(&g);
    return sa_cx_tfail_s(p, "expected '='");
  }
  p->pos++;
  sa_cx_tval *value = sa_cx_tparse_value(p);
  if (!value) { sa_cx_tsegs_free(&g); return 0; }
  sa_cx_tval *parent = sa_cx_tnavigate(p, table, &g, g.n - 1, 1);
  if (!parent) { sa_cx_tsegs_free(&g); return 0; }
  int ok = sa_cx_tinsert_value(p, parent, g.segs[g.n - 1],
                               g.lens[g.n - 1], value);
  sa_cx_tsegs_free(&g);
  return ok;
}
static SA_UNUSED sa_cx_tval *sa_cx_tparse_value(sa_cx_tparse *p) {
  sa_cx_tskip_inline_ws(p);
  int c = sa_cx_tpeek(p);
  if (c < 0) {
    sa_cx_tfail_s(p, "expected value");
    return 0;
  }
  if (c == '"' || c == '\'') {
    sa_cx_tbuf b = {0, 0, 0};
    int ok;
    if (c == '"') {
      if (sa_cx_tstarts_with(p, "\"\"\"")) {
        p->pos += 3;
        ok = sa_cx_tparse_basic_string(p, 1, &b);
      } else {
        p->pos++;
        ok = sa_cx_tparse_basic_string(p, 0, &b);
      }
    } else {
      if (sa_cx_tstarts_with(p, "'''")) {
        p->pos += 3;
        ok = sa_cx_tparse_literal_string(p, 1, &b);
      } else {
        p->pos++;
        ok = sa_cx_tparse_literal_string(p, 0, &b);
      }
    }
    if (!ok) { free(b.s); return 0; }
    sa_cx_tval *v = sa_cx_tnew(1);
    v->ts = b.s ? b.s : sa_cx_toml_dup("", 0);
    v->ts_len = b.n;
    return v;
  }
  if (c == '[') {
    p->pos++;
    sa_cx_tval *v = sa_cx_tnew(6);
    for (;;) {
      sa_cx_tskip_trivia(p);
      if (sa_cx_tpeek(p) == ']') { p->pos++; return v; }
      sa_cx_tval *item = sa_cx_tparse_value(p);
      if (!item) return 0;
      sa_cx_ta_push(v, item);
      sa_cx_tskip_trivia(p);
      if (sa_cx_tpeek(p) == ',') p->pos++;
      else if (sa_cx_tpeek(p) == ']') { p->pos++; return v; }
      else {
        sa_cx_tfail_s(p, "expected ',' or ']' in array");
        return 0;
      }
    }
  }
  if (c == '{') {
    p->pos++;
    sa_cx_tval *table = sa_cx_ttable(3);
    for (;;) {
      sa_cx_tskip_inline_ws(p);
      if (sa_cx_tpeek(p) == '}') { p->pos++; return table; }
      if (!sa_cx_tparse_keyval_into(p, table)) return 0;
      sa_cx_tskip_inline_ws(p);
      if (sa_cx_tpeek(p) == ',') p->pos++;
      else if (sa_cx_tpeek(p) == '}') { p->pos++; return table; }
      else {
        sa_cx_tfail_s(p, "expected ',' or '}' in inline table");
        return 0;
      }
    }
  }
  uint64_t start = p->pos;
  while (p->pos < p->n) {
    unsigned char ch = p->s[p->pos];
    if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' ||
        ch == ',' || ch == ']' || ch == '}' || ch == '#')
      break;
    p->pos++;
  }
  uint64_t tlen = p->pos - start;
  if (tlen == 0) {
    sa_cx_tfail_s(p, "expected value");
    return 0;
  }
  /* Offset datetime with a space instead of 'T' (unvalidated
     join, mirroring the interpreter). */
  if (sa_cx_tlooks_like_datetime(p->s + start, tlen) && tlen >= 10 &&
      sa_cx_tpeek(p) == ' ') {
    p->pos++;
    uint64_t tail_start = p->pos;
    while (p->pos < p->n) {
      unsigned char ch = p->s[p->pos];
      if (ch == ' ' || ch == '\t' || ch == '\n' || ch == ',' ||
          ch == ']' || ch == '}' || ch == '#')
        break;
      p->pos++;
    }
    uint64_t tail_len = p->pos - tail_start;
    if (tail_len >= 5 && sa_cx_tis_digit(p->s[tail_start]) &&
        sa_cx_tis_digit(p->s[tail_start + 1]) &&
        p->s[tail_start + 2] == ':') {
      sa_cx_tval *v = sa_cx_tnew(5);
      v->ts = malloc((size_t)(tlen + 1 + tail_len));
      memcpy(v->ts, p->s + start, (size_t)tlen);
      v->ts[tlen] = 'T';
      memcpy(v->ts + tlen + 1, p->s + tail_start, (size_t)tail_len);
      v->ts_len = tlen + 1 + tail_len;
      return v;
    }
    p->pos = tail_start - 1;
  }
  return sa_cx_tparse_scalar_token(p, p->s + start, tlen);
}
static SA_UNUSED sa_cx_tval *sa_cx_tparse_header(sa_cx_tparse *p,
                                                 sa_cx_tval *root) {
  p->pos++;
  int is_array = 0;
  if (sa_cx_tpeek(p) == '[') { is_array = 1; p->pos++; }
  sa_cx_tsegs g = {0, 0, 0, 0};
  if (!sa_cx_tparse_dotted_key(p, &g)) { sa_cx_tsegs_free(&g); return 0; }
  sa_cx_tskip_inline_ws(p);
  if (sa_cx_tpeek(p) != ']') {
    sa_cx_tsegs_free(&g);
    sa_cx_tfail_s(p, "expected ']'");
    return 0;
  }
  p->pos++;
  if (is_array) {
    if (sa_cx_tpeek(p) != ']') {
      sa_cx_tsegs_free(&g);
      sa_cx_tfail_s(p, "expected ']]'");
      return 0;
    }
    p->pos++;
  }
  if (!sa_cx_texpect_eol(p)) { sa_cx_tsegs_free(&g); return 0; }
  sa_cx_tval *parent = sa_cx_tnavigate(p, root, &g, g.n - 1, 0);
  if (!parent) { sa_cx_tsegs_free(&g); return 0; }
  const char *last = g.segs[g.n - 1];
  uint64_t last_len = g.lens[g.n - 1];
  sa_cx_tval *result = 0;
  int64_t idx = sa_cx_tfind(parent, last, last_len);
  if (is_array) {
    if (idx >= 0) {
      sa_cx_tval *entry = parent->tk_vals[idx];
      if (entry->tk != 6 || !entry->t_aot) {
        sa_cx_tfail_s(p, "array table conflicts with existing value");
      } else {
        sa_cx_tval *t = sa_cx_ttable(2);
        t->t_header = 1;
        sa_cx_ta_push(entry, t);
        result = t;
      }
    } else {
      sa_cx_tval *t = sa_cx_ttable(2);
      t->t_header = 1;
      sa_cx_tval *arr = sa_cx_tnew(6);
      arr->t_aot = 1;
      sa_cx_ta_push(arr, t);
      if (sa_cx_tinsert_value(p, parent, last, last_len, arr))
        result = t;
    }
  } else {
    if (idx >= 0) {
      sa_cx_tval *entry = parent->tk_vals[idx];
      if (entry->tk != 7) {
        sa_cx_tfail_s(p, "table header conflicts with existing value");
      } else if (entry->t_created != 0 || entry->t_header) {
        sa_cx_tfail(p, 1, last, last_len);
      } else {
        entry->t_created = 2;
        entry->t_header = 1;
        result = entry;
      }
    } else {
      sa_cx_tval *t = sa_cx_ttable(2);
      t->t_header = 1;
      if (sa_cx_tinsert_value(p, parent, last, last_len, t))
        result = t;
    }
  }
  sa_cx_tsegs_free(&g);
  return result;
}
static SA_UNUSED sa_cx_tval *sa_cx_tparse_document(
    const unsigned char *src, uint64_t n, char **err_out,
    uint64_t *err_len_out) {
  sa_cx_tparse p;
  p.s = src;
  p.n = n;
  p.pos = 0;
  p.failed = 0;
  p.err = 0;
  p.err_len = 0;
  sa_cx_tval *root = sa_cx_ttable(2);
  root->t_header = 1;
  sa_cx_tval *current = root;
  for (;;) {
    sa_cx_tskip_trivia(&p);
    if (p.pos >= p.n) break;
    if (sa_cx_tpeek(&p) == '[') {
      current = sa_cx_tparse_header(&p, root);
      if (!current) break;
    } else {
      if (!sa_cx_tparse_keyval_into(&p, current)) break;
      if (!sa_cx_texpect_eol(&p)) break;
    }
  }
  if (p.failed) {
    *err_out = p.err;
    *err_len_out = p.err_len;
    return 0;
  }
  return root;
}
static SA_UNUSED void sa_cx_tsplit_path(const char *path, uint64_t n,
                                        sa_cx_tsegs *g) {
  uint64_t i = 0;
  while (i < n) {
    if (path[i] == '.') {
      i++;
    } else if (path[i] == '"' || path[i] == '\'') {
      char quote = path[i];
      uint64_t start = i + 1;
      uint64_t j = start;
      while (j < n && path[j] != quote) j++;
      sa_cx_tsegs_push(g, path + start, j - start);
      i = j < n ? j + 1 : j;
    } else {
      uint64_t start = i;
      while (i < n && path[i] != '.') i++;
      sa_cx_tsegs_push(g, path + start, i - start);
    }
  }
}
static SA_UNUSED int sa_cx_tparse_index(const char *seg, uint64_t n,
                                        int64_t *out) {
  uint64_t i = 0;
  if (n > 0 && seg[0] == '+') i = 1;
  if (i >= n) return 0;
  int64_t acc = 0;
  for (; i < n; i++) {
    unsigned char c = (unsigned char)seg[i];
    if (c < '0' || c > '9') return 0;
    int64_t d = c - '0';
    if (acc > (INT64_MAX - d) / 10) return 0;
    acc = acc * 10 + d;
  }
  *out = acc;
  return 1;
}
static SA_UNUSED sa_cx_tval *sa_cx_tresolve(sa_cx_tval *root,
                                            const char *path,
                                            uint64_t plen) {
  sa_cx_tsegs g = {0, 0, 0, 0};
  sa_cx_tsplit_path(path, plen, &g);
  if (g.n == 0) { sa_cx_tsegs_free(&g); return 0; }
  sa_cx_tval *current = 0;
  sa_cx_tval *current_table = root;
  int failed = 0;
  for (uint64_t i = 0; i < g.n && !failed; i++) {
    if (current_table) {
      int64_t idx = sa_cx_tfind(current_table, g.segs[i], g.lens[i]);
      if (idx >= 0) current = current_table->tk_vals[idx];
      else failed = 1;
    } else if (current && current->tk == 6) {
      int64_t idx;
      if (sa_cx_tparse_index(g.segs[i], g.lens[i], &idx) && idx >= 0 &&
          (uint64_t)idx < current->ta_n)
        current = current->ta[idx];
      else
        failed = 1;
    } else
      failed = 1;
    if (!failed)
      current_table = current && current->tk == 7 ? current : 0;
  }
  sa_cx_tsegs_free(&g);
  return failed ? 0 : current;
}
/* walk result: 0 ok (table out), 1 not found, 2 invalid */
static SA_UNUSED int sa_cx_twalk_parent(sa_cx_tval *root, sa_cx_tsegs *g,
                                        uint64_t count, int create,
                                        sa_cx_tval **out) {
  sa_cx_tval *table = root;
  uint64_t i = 0;
  while (i < count) {
    int64_t idx = sa_cx_tfind(table, g->segs[i], g->lens[i]);
    if (idx < 0) {
      if (!create) return 1;
      sa_cx_tval *t = sa_cx_ttable(1);
      sa_cx_tappend(table, g->segs[i], g->lens[i], t);
      table = t;
      i++;
    } else {
      sa_cx_tval *entry = table->tk_vals[idx];
      if (entry->tk == 6 && i + 1 < count) {
        int64_t eidx;
        if (sa_cx_tparse_index(g->segs[i + 1], g->lens[i + 1], &eidx) &&
            eidx >= 0 && (uint64_t)eidx < entry->ta_n) {
          sa_cx_tval *elem = entry->ta[eidx];
          if (elem->tk != 7) return 2;
          table = elem;
          i += 2;
        } else
          return 2;
      } else if (entry->tk == 7) {
        table = entry;
        i++;
      } else
        return 2;
    }
  }
  *out = table;
  return 0;
}
static SA_UNUSED int32_t sa_cx_tset_value(sa_cx_tval *root,
                                          const char *path, uint64_t plen,
                                          sa_cx_tval *value) {
  sa_cx_tsegs g = {0, 0, 0, 0};
  sa_cx_tsplit_path(path, plen, &g);
  if (g.n == 0) { sa_cx_tsegs_free(&g); return 1; }
  sa_cx_tval *parent = 0;
  int r = sa_cx_twalk_parent(root, &g, g.n - 1, 0, &parent);
  if (r == 2) { sa_cx_tsegs_free(&g); return 1; }
  r = sa_cx_twalk_parent(root, &g, g.n - 1, 1, &parent);
  if (r != 0) { sa_cx_tsegs_free(&g); return 1; }
  int64_t idx = sa_cx_tfind(parent, g.segs[g.n - 1], g.lens[g.n - 1]);
  if (idx >= 0)
    parent->tk_vals[idx] = value;
  else
    sa_cx_tappend(parent, g.segs[g.n - 1], g.lens[g.n - 1], value);
  sa_cx_tsegs_free(&g);
  return 0;
}
static SA_UNUSED int32_t sa_cx_tpush_value(sa_cx_tval *root,
                                           const char *path,
                                           uint64_t plen,
                                           sa_cx_tval *value,
                                           int is_table) {
  sa_cx_tsegs g = {0, 0, 0, 0};
  sa_cx_tsplit_path(path, plen, &g);
  if (g.n == 0) { sa_cx_tsegs_free(&g); return 1; }
  sa_cx_tval *existing = sa_cx_tresolve(root, path, plen);
  if (existing &&
      (existing->tk != 6 || (existing->t_aot && !is_table))) {
    sa_cx_tsegs_free(&g);
    return 1;
  }
  sa_cx_tval *parent = 0;
  int r = sa_cx_twalk_parent(root, &g, g.n - 1, 0, &parent);
  if (r == 2) { sa_cx_tsegs_free(&g); return 1; }
  r = sa_cx_twalk_parent(root, &g, g.n - 1, 1, &parent);
  if (r != 0) { sa_cx_tsegs_free(&g); return 1; }
  int64_t idx = sa_cx_tfind(parent, g.segs[g.n - 1], g.lens[g.n - 1]);
  if (idx >= 0) {
    sa_cx_ta_push(parent->tk_vals[idx], value);
  } else {
    sa_cx_tval *arr = sa_cx_tnew(6);
    arr->t_aot = is_table;
    sa_cx_ta_push(arr, value);
    sa_cx_tappend(parent, g.segs[g.n - 1], g.lens[g.n - 1], arr);
  }
  sa_cx_tsegs_free(&g);
  return 0;
}
static SA_UNUSED int32_t sa_cx_tremove_at(sa_cx_tval *root,
                                          const char *path,
                                          uint64_t plen) {
  sa_cx_tsegs g = {0, 0, 0, 0};
  sa_cx_tsplit_path(path, plen, &g);
  if (g.n == 0) { sa_cx_tsegs_free(&g); return 1; }
  sa_cx_tval *table = root;
  uint64_t i = 0;
  int32_t result = -1;
  while (result < 0 && i + 1 < g.n) {
    int64_t idx = sa_cx_tfind(table, g.segs[i], g.lens[i]);
    if (idx < 0) {
      result = 3;
    } else {
      sa_cx_tval *entry = table->tk_vals[idx];
      if (entry->tk == 7) {
        table = entry;
        i++;
      } else if (entry->tk == 6) {
        int64_t eidx;
        if (sa_cx_tparse_index(g.segs[i + 1], g.lens[i + 1], &eidx) &&
            eidx >= 0 && (uint64_t)eidx < entry->ta_n) {
          if (i + 2 == g.n) {
            for (uint64_t k = (uint64_t)eidx; k + 1 < entry->ta_n; k++)
              entry->ta[k] = entry->ta[k + 1];
            entry->ta_n--;
            result = 0;
          } else {
            sa_cx_tval *elem = entry->ta[eidx];
            if (elem->tk != 7) result = 3;
            else { table = elem; i += 2; }
          }
        } else
          result = 3;
      } else
        result = 3;
    }
  }
  if (result < 0) {
    int64_t idx = sa_cx_tfind(table, g.segs[g.n - 1], g.lens[g.n - 1]);
    if (idx >= 0) {
      for (uint64_t k = (uint64_t)idx; k + 1 < table->tk_n; k++) {
        table->tk_keys[k] = table->tk_keys[k + 1];
        table->tk_key_lens[k] = table->tk_key_lens[k + 1];
        table->tk_vals[k] = table->tk_vals[k + 1];
      }
      table->tk_n--;
      result = 0;
    } else
      result = 3;
  }
  sa_cx_tsegs_free(&g);
  return result;
}
static SA_UNUSED int sa_cx_tis_bare_key(const char *key, uint64_t n) {
  if (n == 0) return 0;
  for (uint64_t i = 0; i < n; i++) {
    unsigned char c = (unsigned char)key[i];
    if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
          (c >= '0' && c <= '9') || c == '_' || c == '-'))
      return 0;
  }
  return 1;
}
static SA_UNUSED void sa_cx_twrite_escaped(sa_cx_tbuf *b, const char *s,
                                           uint64_t n) {
  static const char hexd[] = "0123456789ABCDEF";
  for (uint64_t i = 0; i < n; i++) {
    unsigned char c = (unsigned char)s[i];
    switch (c) {
      case '"': sa_cx_tbuf_puts(b, "\\\""); break;
      case '\\': sa_cx_tbuf_puts(b, "\\\\"); break;
      case '\b': sa_cx_tbuf_puts(b, "\\b"); break;
      case '\t': sa_cx_tbuf_puts(b, "\\t"); break;
      case '\n': sa_cx_tbuf_puts(b, "\\n"); break;
      case '\f': sa_cx_tbuf_puts(b, "\\f"); break;
      case '\r': sa_cx_tbuf_puts(b, "\\r"); break;
      default:
        if (c < 0x20 || c == 0x7F) {
          sa_cx_tbuf_puts(b, "\\u00");
          sa_cx_tbuf_putc(b, hexd[(c >> 4) & 15]);
          sa_cx_tbuf_putc(b, hexd[c & 15]);
        } else
          sa_cx_tbuf_putc(b, (char)c);
    }
  }
}
static SA_UNUSED void sa_cx_twrite_key(sa_cx_tbuf *b, const char *key,
                                       uint64_t n) {
  if (sa_cx_tis_bare_key(key, n)) {
    sa_cx_tbuf_putn(b, key, n);
  } else {
    sa_cx_tbuf_putc(b, '"');
    sa_cx_twrite_escaped(b, key, n);
    sa_cx_tbuf_putc(b, '"');
  }
}
/* json_f64_text mirror (same shortest-digit fixed form as the
   json family copy): non-finite fails. */
static SA_UNUSED int sa_cx_toml_f64_text(sa_cx_tbuf *b, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof bits);
  uint64_t mag = bits & 0x7fffffffffffffffULL;
  if (mag >= 0x7ff0000000000000ULL) return 0;
  double av;
  memcpy(&av, &mag, sizeof av);
  char etxt[64];
  int ndig = 17;
  for (int d = 1; d <= 17; d++) {
    snprintf(etxt, sizeof etxt, "%.*e", d - 1, av);
    double back = strtod(etxt, 0);
    uint64_t bb;
    memcpy(&bb, &back, sizeof bb);
    if (bb == mag) { ndig = d; break; }
  }
  if (ndig == 17) snprintf(etxt, sizeof etxt, "%.16e", av);
  char digits[24];
  int n = 0;
  const char *p = etxt;
  while (*p && *p != 'e') {
    if (*p != '.') digits[n++] = *p;
    p++;
  }
  int exp10 = atoi(p + 1);
  while (n > 1 && digits[n - 1] == '0') n--;
  if (bits >> 63) sa_cx_tbuf_putc(b, '-');
  if (exp10 >= n - 1) {
    for (int i = 0; i < n; i++) sa_cx_tbuf_putc(b, digits[i]);
    for (int i = 0; i < exp10 - (n - 1); i++) sa_cx_tbuf_putc(b, '0');
  } else if (exp10 >= 0) {
    for (int i = 0; i <= exp10; i++) sa_cx_tbuf_putc(b, digits[i]);
    sa_cx_tbuf_putc(b, '.');
    for (int i = exp10 + 1; i < n; i++) sa_cx_tbuf_putc(b, digits[i]);
  } else {
    sa_cx_tbuf_puts(b, "0.");
    for (int i = 0; i < -exp10 - 1; i++) sa_cx_tbuf_putc(b, '0');
    for (int i = 0; i < n; i++) sa_cx_tbuf_putc(b, digits[i]);
  }
  return 1;
}
static SA_UNUSED void sa_cx_twrite_float(sa_cx_tbuf *b, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof bits);
  uint64_t mag = bits & 0x7fffffffffffffffULL;
  if (mag > 0x7ff0000000000000ULL) {
    sa_cx_tbuf_puts(b, "nan");
  } else if (mag == 0x7ff0000000000000ULL) {
    sa_cx_tbuf_puts(b, bits >> 63 ? "-inf" : "inf");
  } else {
    sa_cx_tbuf text = {0, 0, 0};
    if (sa_cx_toml_f64_text(&text, v)) {
      int has_dot = 0;
      for (uint64_t i = 0; i < text.n; i++)
        if (text.s[i] == '.' || text.s[i] == 'e' || text.s[i] == 'E')
          has_dot = 1;
      sa_cx_tbuf_putn(b, text.s, text.n);
      if (!has_dot) sa_cx_tbuf_puts(b, ".0");
    } else
      sa_cx_tbuf_puts(b, "nan");
    free(text.s);
  }
}
static SA_UNUSED void sa_cx_twrite_value(sa_cx_tbuf *b, sa_cx_tval *v) {
  char tmp[32];
  switch (v->tk) {
    case 1:
      sa_cx_tbuf_putc(b, '"');
      sa_cx_twrite_escaped(b, v->ts, v->ts_len);
      sa_cx_tbuf_putc(b, '"');
      break;
    case 5:
      sa_cx_tbuf_putn(b, v->ts, v->ts_len);
      break;
    case 2:
      snprintf(tmp, sizeof tmp, "%lld", (long long)v->ti);
      sa_cx_tbuf_puts(b, tmp);
      break;
    case 3:
      sa_cx_twrite_float(b, v->tf);
      break;
    case 4:
      sa_cx_tbuf_puts(b, v->tb ? "true" : "false");
      break;
    case 6:
      sa_cx_tbuf_putc(b, '[');
      for (uint64_t i = 0; i < v->ta_n; i++) {
        if (i > 0) sa_cx_tbuf_puts(b, ", ");
        sa_cx_twrite_value(b, v->ta[i]);
      }
      sa_cx_tbuf_putc(b, ']');
      break;
    case 7:
      sa_cx_tbuf_putc(b, '{');
      for (uint64_t i = 0; i < v->tk_n; i++) {
        if (i > 0) sa_cx_tbuf_putc(b, ',');
        sa_cx_tbuf_putc(b, ' ');
        sa_cx_twrite_key(b, v->tk_keys[i], v->tk_key_lens[i]);
        sa_cx_tbuf_puts(b, " = ");
        sa_cx_twrite_value(b, v->tk_vals[i]);
      }
      if (v->tk_n > 0) sa_cx_tbuf_putc(b, ' ');
      sa_cx_tbuf_putc(b, '}');
      break;
    default:
      break;
  }
}
static SA_UNUSED void sa_cx_twrite_table(sa_cx_tbuf *b, sa_cx_tval *table,
                                         const char *prefix,
                                         uint64_t prefix_len) {
  for (uint64_t i = 0; i < table->tk_n; i++) {
    sa_cx_tval *v = table->tk_vals[i];
    if (v->tk != 7 && !(v->tk == 6 && v->t_aot)) {
      sa_cx_twrite_key(b, table->tk_keys[i], table->tk_key_lens[i]);
      sa_cx_tbuf_puts(b, " = ");
      sa_cx_twrite_value(b, v);
      sa_cx_tbuf_putc(b, '\n');
    }
  }
  for (int pass = 0; pass < 2; pass++) {
    for (uint64_t i = 0; i < table->tk_n; i++) {
      sa_cx_tval *v = table->tk_vals[i];
      int is_table = v->tk == 7;
      int is_aot = v->tk == 6 && v->t_aot;
      if (pass == 0 && !is_table) continue;
      if (pass == 1 && !is_aot) continue;
      sa_cx_tbuf child = {0, 0, 0};
      if (prefix_len > 0) {
        sa_cx_tbuf_putn(&child, prefix, prefix_len);
        sa_cx_tbuf_putc(&child, '.');
      }
      sa_cx_twrite_key(&child, table->tk_keys[i], table->tk_key_lens[i]);
      if (is_table) {
        sa_cx_tbuf_putc(b, '[');
        sa_cx_tbuf_putn(b, child.s, child.n);
        sa_cx_tbuf_puts(b, "]\n");
        sa_cx_twrite_table(b, v, child.s, child.n);
      } else {
        for (uint64_t k = 0; k < v->ta_n; k++) {
          if (v->ta[k]->tk == 7) {
            sa_cx_tbuf_puts(b, "[[");
            sa_cx_tbuf_putn(b, child.s, child.n);
            sa_cx_tbuf_puts(b, "]]\n");
            sa_cx_twrite_table(b, v->ta[k], child.s, child.n);
          }
        }
      }
      free(child.s);
    }
  }
}
static SA_UNUSED sa_cx_toml_doc *sa_cx_toml_find_doc(uint64_t h) {
  for (uint64_t i = 0; i < sa_cx_toml_docs_n; i++)
    if (sa_cx_toml_docs[i].alive && sa_cx_toml_docs[i].h == h)
      return &sa_cx_toml_docs[i];
  return 0;
}
static SA_UNUSED uint64_t sa_cx_toml_register(sa_cx_tval *root) {
  uint64_t h = sa_nh_alloc();
  sa_cx_toml_docs = realloc(sa_cx_toml_docs,
                            (sa_cx_toml_docs_n + 1) *
                                sizeof(sa_cx_toml_doc));
  sa_cx_toml_docs[sa_cx_toml_docs_n].h = h;
  sa_cx_toml_docs[sa_cx_toml_docs_n].alive = 1;
  sa_cx_toml_docs[sa_cx_toml_docs_n].root = root;
  sa_cx_toml_docs_n++;
  return h;
}
static SA_UNUSED void sa_cx_toml_set_err(const char *s, uint64_t n) {
  free(sa_cx_toml_err);
  sa_cx_toml_err = sa_cx_toml_dup(s, n);
  sa_cx_toml_err_len = n;
}
/* Input snapshot: interpreter bytes_of_ptr reads len <= 0 (as
   int64) as empty; snapshot before clearing out slots or
   mutating so aliased inputs read as the interpreter's. */
static SA_UNUSED char *sa_cx_toml_snapshot(const void *p, int64_t len,
                                           uint64_t *out_len) {
  if (len <= 0) {
    *out_len = 0;
    return sa_cx_toml_dup("", 0);
  }
  *out_len = (uint64_t)len;
  if (!p) return sa_cx_toml_dup("", 0);
  return sa_cx_toml_dup((const char *)p, (uint64_t)len);
}
static SA_UNUSED uint64_t sa_cx_toml_parse(void *bytes, uint64_t len_slot) {
  int64_t len = (int64_t)len_slot;
  sa_cx_toml_set_err("", 0);
  if (len > 0 && !bytes) {
    sa_cx_toml_set_err("toml: invalid argument (null bytes)", 35);
    return 0;
  }
  if (len < 0) {
    sa_cx_toml_set_err("toml: invalid argument (null bytes)", 35);
    return 0;
  }
  uint64_t n;
  char *copy = sa_cx_toml_snapshot(bytes, len, &n);
  char *err = 0;
  uint64_t err_len = 0;
  sa_cx_tval *root =
      sa_cx_tparse_document((const unsigned char *)copy, n, &err, &err_len);
  free(copy);
  if (!root) {
    sa_cx_toml_set_err(err ? err : "", err_len);
    free(err);
    return 0;
  }
  return sa_cx_toml_register(root);
}
static SA_UNUSED uint64_t sa_cx_toml_new(void) {
  sa_cx_tval *root = sa_cx_ttable(2);
  root->t_header = 1;
  return sa_cx_toml_register(root);
}
static SA_UNUSED int32_t sa_cx_toml_free(uint64_t h) {
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  if (!d) return 2;
  d->alive = 0;
  return 0;
}
static SA_UNUSED int32_t sa_cx_toml_last_error(void *out_ptr,
                                               void *out_len) {
  if (!out_ptr || !out_len) return 1;
  if (sa_cx_toml_err_len == 0) {
    *(void **)out_ptr = 0;
    *(uint64_t *)out_len = 0;
    return 3;
  }
  sa_cx_toml_out_str(out_ptr, out_len, sa_cx_toml_err,
                     sa_cx_toml_err_len);
  return 0;
}
static SA_UNUSED int32_t sa_cx_toml_kind(uint64_t h, void *path,
                                         uint64_t plen_slot, void *out) {
  if (!out) return 1;
  int64_t plen = (int64_t)plen_slot;
  uint64_t n;
  char *copy = sa_cx_toml_snapshot(path, plen, &n);
  *(uint32_t *)out = 0;
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  int32_t r;
  if (!d) r = 2;
  else if (plen > 0 && !path) r = 1;
  else if (n == 0) {
    *(uint32_t *)out = 7;
    r = 0;
  } else {
    sa_cx_tval *v = sa_cx_tresolve(d->root, copy, n);
    if (!v) r = 3;
    else {
      *(uint32_t *)out = (uint32_t)v->tk;
      r = 0;
    }
  }
  free(copy);
  return r;
}
static SA_UNUSED int32_t sa_cx_toml_get_text(int want, uint64_t h,
                                             void *path,
                                             uint64_t plen_slot,
                                             void *out_ptr,
                                             void *out_len) {
  if (!out_ptr || !out_len) return 1;
  int64_t plen = (int64_t)plen_slot;
  uint64_t n;
  char *copy = sa_cx_toml_snapshot(path, plen, &n);
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  int32_t r;
  if (!d) r = 2;
  else if (plen > 0 && !path) r = 1;
  else {
    sa_cx_tval *v = sa_cx_tresolve(d->root, copy, n);
    if (!v) r = 3;
    else if (v->tk != want) r = 1;
    else {
      sa_cx_toml_out_str(out_ptr, out_len, v->ts, v->ts_len);
      r = 0;
    }
  }
  free(copy);
  return r;
}
/* which: 0 get_i64, 1 get_f64, 2 get_bool, 3 array_len,
   4 table_len */
static SA_UNUSED int32_t sa_cx_toml_get_scalar(int which, uint64_t h,
                                               void *path,
                                               uint64_t plen_slot,
                                               void *out) {
  if (!out) return 1;
  int64_t plen = (int64_t)plen_slot;
  uint64_t n;
  char *copy = sa_cx_toml_snapshot(path, plen, &n);
  if (which == 1) *(double *)out = 0.0;
  else if (which == 2) *(uint32_t *)out = 0;
  else *(uint64_t *)out = 0;
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  int32_t r;
  if (!d) r = 2;
  else if (plen > 0 && !path) r = 1;
  else if (which == 4 && n == 0) {
    *(uint64_t *)out = d->root->tk_n;
    r = 0;
  } else {
    sa_cx_tval *v = sa_cx_tresolve(d->root, copy, n);
    if (!v) r = 3;
    else if (which == 0) {
      if (v->tk != 2) r = 1;
      else { *(int64_t *)out = v->ti; r = 0; }
    } else if (which == 1) {
      if (v->tk != 3) r = 1;
      else { *(double *)out = v->tf; r = 0; }
    } else if (which == 2) {
      if (v->tk != 4) r = 1;
      else { *(uint32_t *)out = v->tb ? 1 : 0; r = 0; }
    } else if (which == 3) {
      if (v->tk != 6) r = 1;
      else { *(uint64_t *)out = v->ta_n; r = 0; }
    } else {
      if (v->tk != 7) r = 1;
      else { *(uint64_t *)out = v->tk_n; r = 0; }
    }
  }
  free(copy);
  return r;
}
static SA_UNUSED int32_t sa_cx_toml_array_get_string(
    uint64_t h, void *path, uint64_t plen_slot, uint64_t idx_slot,
    void *out_ptr, void *out_len) {
  if (!out_ptr || !out_len) return 1;
  int64_t plen = (int64_t)plen_slot;
  int64_t idx = (int64_t)idx_slot;
  uint64_t n;
  char *copy = sa_cx_toml_snapshot(path, plen, &n);
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  int32_t r;
  if (!d) r = 2;
  else if (plen > 0 && !path) r = 1;
  else {
    sa_cx_tval *v = sa_cx_tresolve(d->root, copy, n);
    if (!v) r = 3;
    else if (v->tk != 6) r = 1;
    else if (idx < 0 || (uint64_t)idx >= v->ta_n) r = 3;
    else if (v->ta[idx]->tk != 1) r = 1;
    else {
      sa_cx_toml_out_str(out_ptr, out_len, v->ta[idx]->ts,
                         v->ta[idx]->ts_len);
      r = 0;
    }
  }
  free(copy);
  return r;
}
static SA_UNUSED int32_t sa_cx_toml_array_get_i64(
    uint64_t h, void *path, uint64_t plen_slot, uint64_t idx_slot,
    void *out) {
  if (!out) return 1;
  int64_t plen = (int64_t)plen_slot;
  int64_t idx = (int64_t)idx_slot;
  uint64_t n;
  char *copy = sa_cx_toml_snapshot(path, plen, &n);
  *(int64_t *)out = 0;
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  int32_t r;
  if (!d) r = 2;
  else if (plen > 0 && !path) r = 1;
  else {
    sa_cx_tval *v = sa_cx_tresolve(d->root, copy, n);
    if (!v) r = 3;
    else if (v->tk != 6) r = 1;
    else if (idx < 0 || (uint64_t)idx >= v->ta_n) r = 3;
    else if (v->ta[idx]->tk != 2) r = 1;
    else {
      *(int64_t *)out = v->ta[idx]->ti;
      r = 0;
    }
  }
  free(copy);
  return r;
}
static SA_UNUSED int32_t sa_cx_toml_table_key_at(
    uint64_t h, void *path, uint64_t plen_slot, uint64_t idx_slot,
    void *out_ptr, void *out_len) {
  if (!out_ptr || !out_len) return 1;
  int64_t plen = (int64_t)plen_slot;
  int64_t idx = (int64_t)idx_slot;
  uint64_t n;
  char *copy = sa_cx_toml_snapshot(path, plen, &n);
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  int32_t r;
  if (!d) r = 2;
  else if (plen > 0 && !path) r = 1;
  else {
    sa_cx_tval *table = 0;
    sa_cx_tval *resolved = 0;
    if (n == 0) table = d->root;
    else {
      resolved = sa_cx_tresolve(d->root, copy, n);
      if (resolved && resolved->tk == 7) table = resolved;
    }
    if (!table) r = resolved ? 1 : 3;
    else if (idx < 0 || (uint64_t)idx >= table->tk_n) r = 3;
    else {
      sa_cx_toml_out_str(out_ptr, out_len, table->tk_keys[idx],
                         table->tk_key_lens[idx]);
      r = 0;
    }
  }
  free(copy);
  return r;
}
/* mode: 0 set, 1 push; kind 1 string / 5 datetime */
static SA_UNUSED int32_t sa_cx_toml_set_text(int mode, int kind,
                                             uint64_t h, void *path,
                                             uint64_t plen_slot,
                                             void *value,
                                             uint64_t vlen_slot) {
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  int64_t vlen = (int64_t)vlen_slot;
  if (plen > 0 && !path) return 1;
  if (vlen > 0 && !value) return 1;
  uint64_t n, vn;
  char *pcopy = sa_cx_toml_snapshot(path, plen, &n);
  char *vcopy = sa_cx_toml_snapshot(value, vlen, &vn);
  sa_cx_tval *v = sa_cx_tnew(kind);
  v->ts = vcopy;
  v->ts_len = vn;
  int32_t r = mode == 0 ? sa_cx_tset_value(d->root, pcopy, n, v)
                        : sa_cx_tpush_value(d->root, pcopy, n, v, 0);
  free(pcopy);
  return r;
}
/* mode: 0 set, 1 push; which: 0 i64, 1 f64, 2 bool */
static SA_UNUSED int32_t sa_cx_toml_set_scalar(int mode, int which,
                                               uint64_t h, void *path,
                                               uint64_t plen_slot,
                                               int64_t iv, double fv) {
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen > 0 && !path) return 1;
  uint64_t n;
  char *pcopy = sa_cx_toml_snapshot(path, plen, &n);
  sa_cx_tval *v;
  if (which == 0) {
    v = sa_cx_tnew(2);
    v->ti = iv;
  } else if (which == 1) {
    v = sa_cx_tnew(3);
    v->tf = fv;
  } else {
    v = sa_cx_tnew(4);
    v->tb = ((uint64_t)iv & 0xFFFFFFFFULL) != 0;
  }
  int32_t r = mode == 0 ? sa_cx_tset_value(d->root, pcopy, n, v)
                        : sa_cx_tpush_value(d->root, pcopy, n, v, 0);
  free(pcopy);
  return r;
}
static SA_UNUSED int32_t sa_cx_toml_set_table(uint64_t h, void *path,
                                              uint64_t plen_slot) {
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen > 0 && !path) return 1;
  uint64_t n;
  char *pcopy = sa_cx_toml_snapshot(path, plen, &n);
  sa_cx_tsegs g = {0, 0, 0, 0};
  sa_cx_tsplit_path(pcopy, n, &g);
  int32_t r;
  if (g.n == 0) {
    r = 1;
  } else {
    sa_cx_tval *parent = 0;
    int w = sa_cx_twalk_parent(d->root, &g, g.n - 1, 0, &parent);
    if (w == 2) {
      r = 1;
    } else {
      w = sa_cx_twalk_parent(d->root, &g, g.n - 1, 1, &parent);
      if (w != 0) {
        r = 1;
      } else {
        int64_t idx =
            sa_cx_tfind(parent, g.segs[g.n - 1], g.lens[g.n - 1]);
        if (idx >= 0) {
          r = parent->tk_vals[idx]->tk != 7 ? 1 : 0;
        } else {
          sa_cx_tappend(parent, g.segs[g.n - 1], g.lens[g.n - 1],
                        sa_cx_ttable(1));
          r = 0;
        }
      }
    }
  }
  sa_cx_tsegs_free(&g);
  free(pcopy);
  return r;
}
static SA_UNUSED int32_t sa_cx_toml_push_table(uint64_t h, void *path,
                                               uint64_t plen_slot) {
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen > 0 && !path) return 1;
  uint64_t n;
  char *pcopy = sa_cx_toml_snapshot(path, plen, &n);
  sa_cx_tval *t = sa_cx_ttable(2);
  t->t_header = 1;
  int32_t r = sa_cx_tpush_value(d->root, pcopy, n, t, 1);
  free(pcopy);
  return r;
}
static SA_UNUSED int32_t sa_cx_toml_remove(uint64_t h, void *path,
                                           uint64_t plen_slot) {
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen > 0 && !path) return 1;
  uint64_t n;
  char *pcopy = sa_cx_toml_snapshot(path, plen, &n);
  int32_t r = sa_cx_tremove_at(d->root, pcopy, n);
  free(pcopy);
  return r;
}
static SA_UNUSED int32_t sa_cx_toml_stringify(uint64_t h, void *out_ptr,
                                              void *out_len) {
  if (!out_ptr || !out_len) return 1;
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  sa_cx_toml_doc *d = sa_cx_toml_find_doc(h);
  if (!d) return 2;
  sa_cx_tbuf b = {0, 0, 0};
  sa_cx_twrite_table(&b, d->root, "", 0);
  sa_cx_toml_out_str(out_ptr, out_len, b.s ? b.s : "", b.n);
  free(b.s);
  return 0;
}
|};
  if yaml_present then emit {|/* E-class yaml whole-family core helpers (muse 60634, fifth
   and last of multipart/regex/json/toml/yaml; ts not
   mirrored): all 31 sa_yaml_* names mirrored from
   lib/interp.ml (YAML 1.2 config subset, tval kind 1 null/
   2 bool/3 int/4 float/5 string/6 array/7 table, block and
   flow collections, plain/single/double scalars,
   literal/folded block scalars, comments, multi-document
   streams, anchors/aliases as deep copies, merge keys;
   tags, complex keys, tab indentation and duplicate keys
   are hard errors reported through sa_yaml_last_error with
   line/column; read out slots cleared before lookup with
   codes 0 ok/1 invalid/2 bad doc/3 missing; set/push/
   remove/stringify/to_json write side).  Handles come from
   the shared next_handle counter (base 100000) that
   multipart and toml also allocate from; the doc table is
   separate, so a multipart/toml handle misses here and
   vice versa.  Free marks the entry dead and retains the
   tree and interned texts: the interpreter intern_text
   pointers from get_string/stringify/last_error survive
   free, and the intern cache keeps same-text pointer
   identity.  Parser failures unwind with longjmp (code 1
   carries the formatted last_error text, code 2 is the
   unterminated-quoted signal the interpreter raises as a
   separate exception).  No dependency beyond libc. */
#include <setjmp.h>
typedef struct {
  char *s;
  uint64_t n;
  uint64_t cap;
} sa_cx_ybuf;
static SA_UNUSED void sa_cx_ybuf_putn(sa_cx_ybuf *b, const char *s,
                                      uint64_t n) {
  if (b->n + n + 1 > b->cap) {
    uint64_t cap = b->cap ? b->cap : 32;
    while (cap < b->n + n + 1) cap *= 2;
    b->s = realloc(b->s, (size_t)cap);
    b->cap = cap;
  }
  if (n) memcpy(b->s + b->n, s, (size_t)n);
  b->n += n;
  b->s[b->n] = 0;
}
static SA_UNUSED void sa_cx_ybuf_putc(sa_cx_ybuf *b, char c) {
  sa_cx_ybuf_putn(b, &c, 1);
}
static SA_UNUSED void sa_cx_ybuf_puts(sa_cx_ybuf *b, const char *s) {
  sa_cx_ybuf_putn(b, s, strlen(s));
}
static SA_UNUSED char *sa_cx_ydup(const char *s, uint64_t n) {
  char *copy = malloc((size_t)n + 1);
  if (n) memcpy(copy, s, (size_t)n);
  copy[n] = 0;
  return copy;
}
typedef struct {
  char *s;
  uint64_t n;
} sa_cx_ystr;
static SA_UNUSED sa_cx_ystr sa_cx_ystr_of(const char *s, uint64_t n) {
  sa_cx_ystr r;
  r.s = sa_cx_ydup(s, n);
  r.n = n;
  return r;
}
static SA_UNUSED sa_cx_ystr sa_cx_ystr_lit(const char *s) {
  return sa_cx_ystr_of(s, strlen(s));
}
static SA_UNUSED int sa_cx_ystr_eq(sa_cx_ystr a, const char *b) {
  uint64_t n = strlen(b);
  return a.n == n && (n == 0 || memcmp(a.s, b, (size_t)n) == 0);
}
static SA_UNUSED int sa_cx_ystr_eq2(sa_cx_ystr a, sa_cx_ystr b) {
  return a.n == b.n && (a.n == 0 || memcmp(a.s, b.s, (size_t)a.n) == 0);
}
typedef struct sa_cx_yval {
  int k;
  int b;
  int64_t i;
  double f;
  char *s;
  uint64_t s_len;
  struct sa_cx_yval **a;
  uint64_t a_n;
  uint64_t a_cap;
  char **keys;
  uint64_t *key_lens;
  struct sa_cx_yval **vals;
  uint64_t t_n;
  uint64_t t_cap;
} sa_cx_yval;
typedef struct {
  uint64_t h;
  int alive;
  sa_cx_yval *root;
} sa_cx_yaml_doc;
static sa_cx_yaml_doc *sa_cx_yaml_docs SA_UNUSED;
static uint64_t sa_cx_yaml_docs_n SA_UNUSED;
static char *sa_cx_yaml_err SA_UNUSED;
static uint64_t sa_cx_yaml_err_len SA_UNUSED;
typedef struct {
  char *s;
  uint64_t n;
} sa_cx_yaml_intern_ent;
static sa_cx_yaml_intern_ent *sa_cx_yaml_interns SA_UNUSED;
static uint64_t sa_cx_yaml_interns_n SA_UNUSED;
static SA_UNUSED char *sa_cx_yaml_intern(const char *s, uint64_t n) {
  for (uint64_t i = 0; i < sa_cx_yaml_interns_n; i++)
    if (sa_cx_yaml_interns[i].n == n &&
        (n == 0 || memcmp(sa_cx_yaml_interns[i].s, s, (size_t)n) == 0))
      return sa_cx_yaml_interns[i].s;
  sa_cx_yaml_interns = realloc(
      sa_cx_yaml_interns,
      (sa_cx_yaml_interns_n + 1) * sizeof(sa_cx_yaml_intern_ent));
  char *copy = sa_cx_ydup(s, n);
  sa_cx_yaml_interns[sa_cx_yaml_interns_n].s = copy;
  sa_cx_yaml_interns[sa_cx_yaml_interns_n].n = n;
  sa_cx_yaml_interns_n++;
  return copy;
}
static SA_UNUSED void sa_cx_yaml_out_str(void *out_ptr, void *out_len,
                                         const char *s, uint64_t n) {
  *(void **)out_ptr = sa_cx_yaml_intern(s, n);
  *(uint64_t *)out_len = n;
}
static SA_UNUSED void sa_cx_yaml_set_err(const char *s, uint64_t n) {
  free(sa_cx_yaml_err);
  sa_cx_yaml_err = sa_cx_ydup(s, n);
  sa_cx_yaml_err_len = n;
}
static SA_UNUSED sa_cx_yval *sa_cx_ynew(int k) {
  sa_cx_yval *v = calloc(1, sizeof(sa_cx_yval));
  v->k = k;
  return v;
}
static SA_UNUSED sa_cx_yval *sa_cx_ynull(void) { return sa_cx_ynew(1); }
static SA_UNUSED sa_cx_yval *sa_cx_ystring(sa_cx_ystr s) {
  sa_cx_yval *v = sa_cx_ynew(5);
  v->s = s.s;
  v->s_len = s.n;
  return v;
}
static SA_UNUSED int64_t sa_cx_yfind(sa_cx_yval *table, const char *key,
                                     uint64_t klen) {
  for (uint64_t i = 0; i < table->t_n; i++)
    if (table->key_lens[i] == klen &&
        (klen == 0 || memcmp(table->keys[i], key, (size_t)klen) == 0))
      return (int64_t)i;
  return -1;
}
static SA_UNUSED void sa_cx_ytappend(sa_cx_yval *table, const char *key,
                                     uint64_t klen, sa_cx_yval *value) {
  if (table->t_n == table->t_cap) {
    table->t_cap = table->t_cap ? table->t_cap * 2 : 8;
    table->keys = realloc(table->keys, table->t_cap * sizeof(char *));
    table->key_lens =
        realloc(table->key_lens, table->t_cap * sizeof(uint64_t));
    table->vals =
        realloc(table->vals, table->t_cap * sizeof(sa_cx_yval *));
  }
  table->keys[table->t_n] = sa_cx_ydup(key, klen);
  table->key_lens[table->t_n] = klen;
  table->vals[table->t_n] = value;
  table->t_n++;
}
static SA_UNUSED void sa_cx_ya_push(sa_cx_yval *arr, sa_cx_yval *value) {
  if (arr->a_n == arr->a_cap) {
    arr->a_cap = arr->a_cap ? arr->a_cap * 2 : 8;
    arr->a = realloc(arr->a, arr->a_cap * sizeof(sa_cx_yval *));
  }
  arr->a[arr->a_n++] = value;
}
static SA_UNUSED sa_cx_yval *sa_cx_yclone(sa_cx_yval *v) {
  sa_cx_yval *out = sa_cx_ynew(v->k);
  out->b = v->b;
  out->i = v->i;
  out->f = v->f;
  out->s = sa_cx_ydup(v->s ? v->s : "", v->s_len);
  out->s_len = v->s_len;
  for (uint64_t i = 0; i < v->a_n; i++)
    sa_cx_ya_push(out, sa_cx_yclone(v->a[i]));
  for (uint64_t i = 0; i < v->t_n; i++)
    sa_cx_ytappend(out, v->keys[i], v->key_lens[i],
                   sa_cx_yclone(v->vals[i]));
  return out;
}
/* parser state; failures longjmp to the innermost catch */
typedef struct sa_cx_yjmp {
  jmp_buf buf;
  struct sa_cx_yjmp *prev;
} sa_cx_yjmp;
typedef struct {
  int no;
  char *raw;
  uint64_t raw_len;
  int col0;
} sa_cx_yline;
typedef struct {
  int no;
  int64_t ind;
  sa_cx_ystr content;
  int col;
  int physical;
} sa_cx_yview;
typedef struct {
  sa_cx_yline *lines;
  uint64_t nlines;
  uint64_t end;
  uint64_t pos;
  char **anchor_names;
  uint64_t *anchor_lens;
  sa_cx_yval **anchor_vals;
  uint64_t anchors_n;
  uint64_t anchors_cap;
  int has_pending;
  sa_cx_yview pending;
  sa_cx_yjmp *jmp;
} sa_cx_yparser;
static sa_cx_yparser *sa_cx_y_cur SA_UNUSED;
static SA_UNUSED void sa_cx_y_throw(int code) {
  if (sa_cx_y_cur && sa_cx_y_cur->jmp)
    longjmp(sa_cx_y_cur->jmp->buf, code);
  sa_panic(100);
}
static SA_UNUSED void sa_cx_y_fail_msg(int kind, const char *key,
                                       uint64_t klen, const char *msg,
                                       int line, int col) {
  sa_cx_ybuf b = {0, 0, 0};
  char tmp[96];
  sa_cx_ybuf_puts(&b, "yaml: ");
  if (kind == 0) sa_cx_ybuf_puts(&b, "syntax error");
  else if (kind == 1) sa_cx_ybuf_puts(&b, "unsupported");
  else if (kind == 2) sa_cx_ybuf_puts(&b, "duplicate key");
  else sa_cx_ybuf_puts(&b, "unknown alias");
  sa_cx_ybuf_puts(&b, " (");
  if (key) sa_cx_ybuf_putn(&b, key, klen);
  else sa_cx_ybuf_puts(&b, msg);
  snprintf(tmp, sizeof tmp, ") at line %d, col %d", line, col);
  sa_cx_ybuf_puts(&b, tmp);
  sa_cx_yaml_set_err(b.s ? b.s : "", b.n);
  free(b.s);
  sa_cx_y_throw(1);
}
static SA_UNUSED void sa_cx_y_fail_at(int line, int col,
                                      const char *msg) {
  sa_cx_y_fail_msg(0, 0, 0, msg, line, col);
}
static SA_UNUSED void sa_cx_y_fail_unsupported(int line, int col,
                                               const char *msg) {
  sa_cx_y_fail_msg(1, 0, 0, msg, line, col);
}
static SA_UNUSED void sa_cx_y_fail_dup(sa_cx_ystr key, int line,
                                       int col) {
  sa_cx_y_fail_msg(2, key.s, key.n, 0, line, col);
}
static SA_UNUSED void sa_cx_y_fail_alias(sa_cx_ystr name, int line,
                                         int col) {
  sa_cx_y_fail_msg(3, name.s, name.n, 0, line, col);
}
static SA_UNUSED int sa_cx_y_starts(sa_cx_ystr s, const char *prefix) {
  uint64_t n = strlen(prefix);
  return s.n >= n && memcmp(s.s, prefix, (size_t)n) == 0;
}
static SA_UNUSED sa_cx_ystr sa_cx_y_rtrim(sa_cx_ystr s) {
  uint64_t e = s.n;
  while (e > 0 &&
         (s.s[e - 1] == ' ' || s.s[e - 1] == '\t' || s.s[e - 1] == '\r'))
    e--;
  return sa_cx_ystr_of(s.s, e);
}
static SA_UNUSED sa_cx_ystr sa_cx_y_trim(sa_cx_ystr s) {
  uint64_t i = 0;
  while (i < s.n && (s.s[i] == ' ' || s.s[i] == '\t')) i++;
  return sa_cx_y_rtrim(sa_cx_ystr_of(s.s + i, s.n - i));
}
static SA_UNUSED int sa_cx_y_is_blank(sa_cx_ystr s) {
  for (uint64_t i = 0; i < s.n; i++)
    if (s.s[i] != ' ' && s.s[i] != '\t') return 0;
  return 1;
}
static SA_UNUSED int sa_cx_y_is_comment(sa_cx_ystr s) {
  uint64_t i = 0;
  while (i < s.n && (s.s[i] == ' ' || s.s[i] == '\t')) i++;
  return i < s.n && s.s[i] == '#';
}
static SA_UNUSED sa_cx_ystr sa_cx_y_strip_comment(sa_cx_ystr s) {
  uint64_t n = s.n;
  uint64_t i = 0;
  int quote = 0;
  while (i < n) {
    char c = s.s[i];
    if (quote == '\'') {
      if (c == '\'') {
        if (i + 1 < n && s.s[i + 1] == '\'') i += 2;
        else { quote = 0; i++; }
      } else i++;
    } else if (quote == '"') {
      if (c == '\\') i += 2;
      else {
        if (c == '"') quote = 0;
        i++;
      }
    } else if (c == '#' && (i == 0 || s.s[i - 1] == ' ' ||
                            s.s[i - 1] == '\t')) {
      return sa_cx_y_rtrim(sa_cx_ystr_of(s.s, i));
    } else {
      if ((c == '\'' || c == '"') &&
          (i == 0 || s.s[i - 1] == ' ' || s.s[i - 1] == '\t' ||
           s.s[i - 1] == ':' || s.s[i - 1] == '[' ||
           s.s[i - 1] == '{' || s.s[i - 1] == ','))
        quote = c;
      i++;
    }
  }
  return sa_cx_y_rtrim(s);
}
typedef struct {
  char *buf;
  uint64_t n;
  uint64_t i;
  int line;
  int col;
} sa_cx_ycursor;
static SA_UNUSED int sa_cx_y_peek(sa_cx_ycursor *cur) {
  return cur->i < cur->n ? (unsigned char)cur->buf[cur->i] : -1;
}
static SA_UNUSED int sa_cx_y_peek_at(sa_cx_ycursor *cur, uint64_t off) {
  uint64_t j = cur->i + off;
  return j < cur->n ? (unsigned char)cur->buf[j] : -1;
}
static SA_UNUSED int sa_cx_y_bump(sa_cx_ycursor *cur) {
  int c = sa_cx_y_peek(cur);
  if (c < 0) return -1;
  cur->i++;
  if (c == '\n') { cur->line++; cur->col = 1; }
  else cur->col++;
  return c;
}
static SA_UNUSED int sa_cx_y_consume_newline_run(sa_cx_ycursor *cur) {
  int n = 0;
  while (sa_cx_y_peek(cur) == '\n') {
    sa_cx_y_bump(cur);
    n++;
    while (sa_cx_y_peek(cur) == ' ' || sa_cx_y_peek(cur) == '\t')
      sa_cx_y_bump(cur);
  }
  return n;
}
static SA_UNUSED void sa_cx_y_append_folded(sa_cx_ybuf *b, int newlines) {
  if (newlines <= 1) sa_cx_ybuf_putc(b, ' ');
  else
    for (int i = 1; i < newlines; i++) sa_cx_ybuf_putc(b, '\n');
}
static SA_UNUSED int sa_cx_y_spaces_before_newline(sa_cx_ycursor *cur) {
  uint64_t j = cur->i;
  while (j < cur->n && (cur->buf[j] == ' ' || cur->buf[j] == '\t')) j++;
  return j < cur->n && cur->buf[j] == '\n';
}
static SA_UNUSED sa_cx_ystr sa_cx_y_parse_single(sa_cx_ycursor *cur) {
  sa_cx_y_bump(cur);
  sa_cx_ybuf b = {0, 0, 0};
  for (;;) {
    int c = sa_cx_y_peek(cur);
    if (c < 0) sa_cx_y_throw(2);
    if (c == '\'') {
      if (sa_cx_y_peek_at(cur, 1) == '\'') {
        sa_cx_y_bump(cur);
        sa_cx_y_bump(cur);
        sa_cx_ybuf_putc(&b, '\'');
      } else {
        sa_cx_y_bump(cur);
        sa_cx_ystr r;
        r.s = b.s ? b.s : sa_cx_ydup("", 0);
        r.n = b.n;
        return r;
      }
    } else if (c == '\n') {
      int n = sa_cx_y_consume_newline_run(cur);
      int next = sa_cx_y_peek(cur);
      if (next >= 0 && next != '\'' && b.n > 0)
        sa_cx_y_append_folded(&b, n);
    } else if ((c == ' ' || c == '\t') &&
               sa_cx_y_spaces_before_newline(cur)) {
      while (sa_cx_y_peek(cur) == ' ' || sa_cx_y_peek(cur) == '\t')
        sa_cx_y_bump(cur);
    } else {
      sa_cx_ybuf_putc(&b, (char)c);
      sa_cx_y_bump(cur);
    }
  }
}
static SA_UNUSED void sa_cx_y_append_codepoint(sa_cx_ybuf *b,
                                               uint32_t cp, int line,
                                               int col) {
  if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
    sa_cx_y_fail_at(line, col,
                    "escape sequence is not a valid unicode codepoint");
  if (cp < 0x80) {
    sa_cx_ybuf_putc(b, (char)cp);
  } else if (cp < 0x800) {
    sa_cx_ybuf_putc(b, (char)(0xC0 | (cp >> 6)));
    sa_cx_ybuf_putc(b, (char)(0x80 | (cp & 0x3F)));
  } else if (cp < 0x10000) {
    sa_cx_ybuf_putc(b, (char)(0xE0 | (cp >> 12)));
    sa_cx_ybuf_putc(b, (char)(0x80 | ((cp >> 6) & 0x3F)));
    sa_cx_ybuf_putc(b, (char)(0x80 | (cp & 0x3F)));
  } else {
    sa_cx_ybuf_putc(b, (char)(0xF0 | (cp >> 18)));
    sa_cx_ybuf_putc(b, (char)(0x80 | ((cp >> 12) & 0x3F)));
    sa_cx_ybuf_putc(b, (char)(0x80 | ((cp >> 6) & 0x3F)));
    sa_cx_ybuf_putc(b, (char)(0x80 | (cp & 0x3F)));
  }
}
static SA_UNUSED sa_cx_ystr sa_cx_y_parse_double(sa_cx_ycursor *cur) {
  sa_cx_y_bump(cur);
  sa_cx_ybuf b = {0, 0, 0};
  for (;;) {
    int c = sa_cx_y_peek(cur);
    if (c < 0) sa_cx_y_throw(2);
    if (c == '"') {
      sa_cx_y_bump(cur);
      sa_cx_ystr r;
      r.s = b.s ? b.s : sa_cx_ydup("", 0);
      r.n = b.n;
      return r;
    } else if (c == '\n') {
      int n = sa_cx_y_consume_newline_run(cur);
      int next = sa_cx_y_peek(cur);
      if (next >= 0 && next != '"' && b.n > 0)
        sa_cx_y_append_folded(&b, n);
    } else if ((c == ' ' || c == '\t') &&
               sa_cx_y_spaces_before_newline(cur)) {
      while (sa_cx_y_peek(cur) == ' ' || sa_cx_y_peek(cur) == '\t')
        sa_cx_y_bump(cur);
    } else if (c == '\\') {
      int esc_line = cur->line;
      int esc_col = cur->col;
      sa_cx_y_bump(cur);
      int e = sa_cx_y_peek(cur);
      if (e < 0) sa_cx_y_throw(2);
      if (e == '\n') {
        sa_cx_y_consume_newline_run(cur);
      } else {
        sa_cx_y_bump(cur);
        switch (e) {
          case '0': sa_cx_ybuf_putc(&b, '\0'); break;
          case 'a': sa_cx_ybuf_putc(&b, '\a'); break;
          case 'b': sa_cx_ybuf_putc(&b, '\b'); break;
          case 't': case '\t': sa_cx_ybuf_putc(&b, '\t'); break;
          case 'n': sa_cx_ybuf_putc(&b, '\n'); break;
          case 'v': sa_cx_ybuf_putc(&b, '\v'); break;
          case 'f': sa_cx_ybuf_putc(&b, '\f'); break;
          case 'r': sa_cx_ybuf_putc(&b, '\r'); break;
          case 'e': sa_cx_ybuf_putc(&b, '\x1b'); break;
          case '"': sa_cx_ybuf_putc(&b, '"'); break;
          case '/': sa_cx_ybuf_putc(&b, '/'); break;
          case '\\': sa_cx_ybuf_putc(&b, '\\'); break;
          case ' ': sa_cx_ybuf_putc(&b, ' '); break;
          case 'N': sa_cx_y_append_codepoint(&b, 0x85, esc_line, esc_col); break;
          case '_': sa_cx_y_append_codepoint(&b, 0xA0, esc_line, esc_col); break;
          case 'L': sa_cx_y_append_codepoint(&b, 0x2028, esc_line, esc_col); break;
          case 'P': sa_cx_y_append_codepoint(&b, 0x2029, esc_line, esc_col); break;
          case 'x': case 'u': case 'U': {
            int digits = e == 'x' ? 2 : e == 'u' ? 4 : 8;
            uint32_t cp = 0;
            for (int i = 0; i < digits; i++) {
              int h = sa_cx_y_peek(cur);
              if (h < 0) sa_cx_y_throw(2);
              int d;
              if (h >= '0' && h <= '9') d = h - '0';
              else if (h >= 'a' && h <= 'f') d = h - 'a' + 10;
              else if (h >= 'A' && h <= 'F') d = h - 'A' + 10;
              else {
                sa_cx_y_fail_at(esc_line, esc_col,
                                "invalid hex digit in escape sequence");
                d = 0;
              }
              cp = cp * 16 + (uint32_t)d;
              sa_cx_y_bump(cur);
            }
            sa_cx_y_append_codepoint(&b, cp, esc_line, esc_col);
            break;
          }
          default:
            sa_cx_y_fail_at(esc_line, esc_col,
                            "unknown escape character in double-quoted scalar");
        }
      }
    } else {
      sa_cx_ybuf_putc(&b, (char)c);
      sa_cx_y_bump(cur);
    }
  }
}
static SA_UNUSED int sa_cx_y_is_null(sa_cx_ystr t) {
  return t.n == 0 || sa_cx_ystr_eq(t, "~") || sa_cx_ystr_eq(t, "null") ||
         sa_cx_ystr_eq(t, "Null") || sa_cx_ystr_eq(t, "NULL");
}
static SA_UNUSED int sa_cx_y_digit_val(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return 0;
}
static SA_UNUSED int sa_cx_y_is_digit_base(char c, int base) {
  int v;
  if (c >= '0' && c <= '9') v = c - '0';
  else if (c >= 'a' && c <= 'f') v = c - 'a' + 10;
  else if (c >= 'A' && c <= 'F') v = c - 'A' + 10;
  else return 0;
  return v < base;
}
static SA_UNUSED int sa_cx_y_valid_digit_run(sa_cx_ystr s, int base) {
  if (s.n == 0 || s.s[0] == '_' || s.s[s.n - 1] == '_') return 0;
  int prev_us = 0;
  int ok = 1;
  for (uint64_t i = 0; i < s.n; i++) {
    char c = s.s[i];
    if (c == '_') {
      if (prev_us) ok = 0;
      prev_us = 1;
    } else {
      if (!sa_cx_y_is_digit_base(c, base)) ok = 0;
      prev_us = 0;
    }
  }
  return ok;
}
typedef struct {
  int ok;
  int neg;
  int base;
  sa_cx_ystr digits;
} sa_cx_yintsyn;
static SA_UNUSED sa_cx_yintsyn sa_cx_y_int_syntax(sa_cx_ystr text) {
  sa_cx_yintsyn r;
  r.ok = 0;
  r.neg = 0;
  r.base = 10;
  r.digits = sa_cx_ystr_lit("");
  uint64_t start = 0;
  if (text.n > 0 && (text.s[0] == '+' || text.s[0] == '-')) {
    r.neg = text.s[0] == '-';
    start = 1;
  }
  sa_cx_ystr s = sa_cx_ystr_of(text.s + start, text.n - start);
  if (s.n == 0) return r;
  if (s.n > 2 && s.s[0] == '0' && (s.s[1] == 'x' || s.s[1] == 'X')) {
    sa_cx_ystr d = sa_cx_ystr_of(s.s + 2, s.n - 2);
    if (sa_cx_y_valid_digit_run(d, 16)) {
      r.ok = 1; r.base = 16; r.digits = d;
    }
    return r;
  }
  if (s.n > 2 && s.s[0] == '0' && (s.s[1] == 'o' || s.s[1] == 'O')) {
    sa_cx_ystr d = sa_cx_ystr_of(s.s + 2, s.n - 2);
    if (sa_cx_y_valid_digit_run(d, 8)) {
      r.ok = 1; r.base = 8; r.digits = d;
    }
    return r;
  }
  if (s.n > 2 && s.s[0] == '0' && (s.s[1] == 'b' || s.s[1] == 'B')) {
    sa_cx_ystr d = sa_cx_ystr_of(s.s + 2, s.n - 2);
    if (sa_cx_y_valid_digit_run(d, 2)) {
      r.ok = 1; r.base = 2; r.digits = d;
    }
    return r;
  }
  if (s.n > 1 && s.s[0] == '0' && sa_cx_y_valid_digit_run(s, 8)) {
    r.ok = 1; r.base = 8; r.digits = s;
    return r;
  }
  if (sa_cx_y_valid_digit_run(s, 10)) {
    r.ok = 1; r.base = 10; r.digits = s;
  }
  return r;
}
static SA_UNUSED int sa_cx_y_parse_int_exact(sa_cx_yintsyn syn,
                                             int64_t *out) {
  uint64_t mag = 0;
  int overflow = 0;
  for (uint64_t i = 0; i < syn.digits.n; i++) {
    char c = syn.digits.s[i];
    if (c != '_' && !overflow) {
      uint64_t d = (uint64_t)sa_cx_y_digit_val(c);
      uint64_t b = (uint64_t)syn.base;
      uint64_t limit = (0xFFFFFFFFFFFFFFFFULL - d) / b;
      if (mag > limit) overflow = 1;
      else mag = mag * b + d;
    }
  }
  if (overflow) return 0;
  if (syn.neg) {
    if (mag > 9223372036854775808ULL) return 0;
    if (mag == 9223372036854775808ULL) *out = INT64_MIN;
    else *out = -(int64_t)mag;
    return 1;
  }
  if (mag > 9223372036854775807ULL) return 0;
  *out = (int64_t)mag;
  return 1;
}
static SA_UNUSED double sa_cx_y_float_from_int(sa_cx_yintsyn syn) {
  double v = 0.0;
  for (uint64_t i = 0; i < syn.digits.n; i++) {
    char c = syn.digits.s[i];
    if (c != '_')
      v = v * (double)syn.base + (double)sa_cx_y_digit_val(c);
  }
  return syn.neg ? -v : v;
}
static SA_UNUSED int sa_cx_y_parse_float(sa_cx_ystr text, double *out) {
  int neg = 0;
  uint64_t start = 0;
  if (text.n > 0 && (text.s[0] == '+' || text.s[0] == '-')) {
    neg = text.s[0] == '-';
    start = 1;
  }
  sa_cx_ystr s = sa_cx_ystr_of(text.s + start, text.n - start);
  if (sa_cx_ystr_eq(s, ".inf") || sa_cx_ystr_eq(s, ".Inf") ||
      sa_cx_ystr_eq(s, ".INF")) {
    uint64_t bits = neg ? 0xFFF0000000000000ULL : 0x7FF0000000000000ULL;
    memcpy(out, &bits, sizeof bits);
    return 1;
  }
  if (sa_cx_ystr_eq(s, ".nan") || sa_cx_ystr_eq(s, ".NaN") ||
      sa_cx_ystr_eq(s, ".NAN")) {
    uint64_t bits = 0x7FF8000000000000ULL;
    memcpy(out, &bits, sizeof bits);
    return 1;
  }
  int64_t ei = -1;
  for (uint64_t i = 0; i < s.n; i++)
    if (s.s[i] == 'e' || s.s[i] == 'E') { ei = (int64_t)i; break; }
  sa_cx_ystr mant = ei >= 0 ? sa_cx_ystr_of(s.s, (uint64_t)ei) : s;
  int exp_ok = 1;
  if (ei >= 0) {
    sa_cx_ystr e = sa_cx_ystr_of(s.s + ei + 1, s.n - (uint64_t)ei - 1);
    if (e.n > 0 && (e.s[0] == '+' || e.s[0] == '-'))
      e = sa_cx_ystr_of(e.s + 1, e.n - 1);
    exp_ok = sa_cx_y_valid_digit_run(e, 10);
  }
  int64_t di = -1;
  for (uint64_t i = 0; i < mant.n; i++)
    if (mant.s[i] == '.') { di = (int64_t)i; break; }
  int mant_ok;
  if (di >= 0) {
    sa_cx_ystr a = sa_cx_ystr_of(mant.s, (uint64_t)di);
    sa_cx_ystr b =
        sa_cx_ystr_of(mant.s + di + 1, mant.n - (uint64_t)di - 1);
    mant_ok = !(a.n == 0 && b.n == 0) &&
              (a.n == 0 || sa_cx_y_valid_digit_run(a, 10)) &&
              (b.n == 0 || sa_cx_y_valid_digit_run(b, 10));
  } else {
    mant_ok = ei >= 0 && sa_cx_y_valid_digit_run(mant, 10);
  }
  if (!exp_ok || !mant_ok) return 0;
  sa_cx_ybuf buf = {0, 0, 0};
  if (neg) sa_cx_ybuf_putc(&buf, '-');
  for (uint64_t i = 0; i < s.n; i++)
    if (s.s[i] != '_') sa_cx_ybuf_putc(&buf, s.s[i]);
  if (buf.n >= 128) { free(buf.s); return 0; }
  /* insert 0 after a dot that ends the mantissa */
  int64_t dot = -1;
  for (uint64_t i = 0; i < buf.n; i++)
    if (buf.s[i] == '.') { dot = (int64_t)i; break; }
  sa_cx_ybuf cleaned = {0, 0, 0};
  if (dot >= 0 &&
      ((uint64_t)dot + 1 == buf.n || buf.s[dot + 1] == 'e' ||
       buf.s[dot + 1] == 'E')) {
    sa_cx_ybuf_putn(&cleaned, buf.s, (uint64_t)dot + 1);
    sa_cx_ybuf_putc(&cleaned, '0');
    sa_cx_ybuf_putn(&cleaned, buf.s + dot + 1,
                    buf.n - (uint64_t)dot - 1);
  } else {
    sa_cx_ybuf_putn(&cleaned, buf.s ? buf.s : "", buf.n);
  }
  free(buf.s);
  char *endp = 0;
  double v = strtod(cleaned.s ? cleaned.s : "", &endp);
  int ok = endp && *endp == 0 && endp != cleaned.s;
  free(cleaned.s);
  if (!ok) return 0;
  *out = v;
  return 1;
}
static SA_UNUSED sa_cx_yval *sa_cx_y_resolve_plain(sa_cx_ystr text) {
  if (sa_cx_y_is_null(text)) return sa_cx_ynull();
  if (sa_cx_ystr_eq(text, "true") || sa_cx_ystr_eq(text, "True") ||
      sa_cx_ystr_eq(text, "TRUE")) {
    sa_cx_yval *v = sa_cx_ynew(2);
    v->b = 1;
    return v;
  }
  if (sa_cx_ystr_eq(text, "false") || sa_cx_ystr_eq(text, "False") ||
      sa_cx_ystr_eq(text, "FALSE"))
    return sa_cx_ynew(2);
  sa_cx_yintsyn syn = sa_cx_y_int_syntax(text);
  if (syn.ok) {
    int64_t i;
    if (sa_cx_y_parse_int_exact(syn, &i)) {
      sa_cx_yval *v = sa_cx_ynew(3);
      v->i = i;
      return v;
    }
    sa_cx_yval *v = sa_cx_ynew(4);
    v->f = sa_cx_y_float_from_int(syn);
    return v;
  }
  double f;
  if (sa_cx_y_parse_float(text, &f)) {
    sa_cx_yval *v = sa_cx_ynew(4);
    v->f = f;
    return v;
  }
  return sa_cx_ystring(text);
}
static SA_UNUSED int sa_cx_y_is_indicator(char c) {
  switch (c) {
    case '!': case '&': case '*': case '[': case ']': case '{':
    case '}': case ',': case '#': case '|': case '>': case '@':
    case '%': case '`':
      return 1;
    default:
      return 0;
  }
}
/* (key, colon index); returns 0 when no block key */
static SA_UNUSED int sa_cx_y_scan_block_key(sa_cx_yparser *p,
                                            sa_cx_ystr content,
                                            int line_no,
                                            sa_cx_ystr *key_out,
                                            uint64_t *colon_out) {
  if (content.n == 0) return 0;
  char c0 = content.s[0];
  if (c0 == '\'' || c0 == '"') {
    sa_cx_ycursor cur;
    cur.buf = content.s;
    cur.n = content.n;
    cur.i = 0;
    cur.line = line_no;
    cur.col = 1;
    sa_cx_yjmp j;
    j.prev = p->jmp;
    p->jmp = &j;
    int code = setjmp(j.buf);
    if (code == 2) {
      p->jmp = j.prev;
      return 0;
    }
    if (code != 0) {
      p->jmp = j.prev;
      sa_cx_y_throw(code);
    }
    sa_cx_ystr key = c0 == '\'' ? sa_cx_y_parse_single(&cur)
                                : sa_cx_y_parse_double(&cur);
    p->jmp = j.prev;
    uint64_t jj = cur.i;
    while (jj < content.n && content.s[jj] == ' ') jj++;
    if (jj < content.n && content.s[jj] == ':' &&
        (jj + 1 == content.n || content.s[jj + 1] == ' ')) {
      *key_out = key;
      *colon_out = jj;
      return 1;
    }
    return 0;
  }
  if (sa_cx_y_is_indicator(c0)) return 0;
  uint64_t i = 0;
  while (i < content.n) {
    char c = content.s[i];
    if (c == ':' && (i + 1 == content.n || content.s[i + 1] == ' ')) {
      sa_cx_ystr key = sa_cx_y_rtrim(sa_cx_ystr_of(content.s, i));
      if (key.n != 0) {
        *key_out = key;
        *colon_out = i;
        return 1;
      }
      return 0;
    } else if (c == '#' && i > 0 && content.s[i - 1] == ' ') {
      return 0;
    } else i++;
  }
  return 0;
}
static SA_UNUSED int sa_cx_y_marker_rest(sa_cx_ystr raw,
                                         const char *marker,
                                         sa_cx_ystr *rest_out) {
  uint64_t m = strlen(marker);
  if (!sa_cx_y_starts(raw, marker)) return 0;
  if (raw.n == m) {
    *rest_out = sa_cx_ystr_lit("");
    return 1;
  }
  char c = raw.s[m];
  if (c != ' ' && c != '\t') return 0;
  *rest_out = sa_cx_ystr_of(raw.s + m + 1, raw.n - m - 1);
  return 1;
}
typedef struct {
  uint64_t start;
  uint64_t end;
} sa_cx_yrange;
/* lines array + document ranges; fails via longjmp */
static SA_UNUSED void sa_cx_y_split_documents(
    sa_cx_yparser *p, const char *src, uint64_t src_len,
    sa_cx_yline **lines_out, uint64_t *nlines_out,
    sa_cx_yrange **ranges_out, uint64_t *nranges_out) {
  sa_cx_yline *lines = 0;
  uint64_t nlines = 0, lines_cap = 0;
  sa_cx_yrange *ranges = 0;
  uint64_t nranges = 0, ranges_cap = 0;
  int doc_open = 0;
  int after_end = 0;
  uint64_t cur_start = 0;
  uint64_t pos = 0;
  int idx = 0;
  for (;;) {
    uint64_t eol = pos;
    while (eol < src_len && src[eol] != '\n') eol++;
    sa_cx_ystr raw = sa_cx_ystr_of(src + pos, eol - pos);
    int line_no = idx + 1;
    if (raw.n > 0 && raw.s[raw.n - 1] == '\r')
      raw = sa_cx_ystr_of(raw.s, raw.n - 1);
    int handled = 0;
    if (!doc_open && raw.n > 0 && raw.s[0] == '%') {
      handled = 1;
      if (sa_cx_y_starts(raw, "%YAML")) {
        sa_cx_ystr rest =
            sa_cx_y_trim(sa_cx_ystr_of(raw.s + 5, raw.n - 5));
        uint64_t tok_n = rest.n;
        for (uint64_t i = 0; i < rest.n; i++)
          if (rest.s[i] == ' ' || rest.s[i] == '\t') { tok_n = i; break; }
        sa_cx_ystr tok = sa_cx_ystr_of(rest.s, tok_n);
        int ok = 0;
        int64_t dot = -1;
        for (uint64_t i = 0; i < tok.n; i++)
          if (tok.s[i] == '.') { dot = (int64_t)i; break; }
        if (dot >= 0) {
          sa_cx_ystr major = sa_cx_ystr_of(tok.s, (uint64_t)dot);
          sa_cx_ystr minor =
              sa_cx_ystr_of(tok.s + dot + 1, tok.n - (uint64_t)dot - 1);
          int all = 1;
          for (uint64_t i = 0; i < minor.n; i++)
            if (minor.s[i] < '0' || minor.s[i] > '9') all = 0;
          ok = sa_cx_ystr_eq(major, "1") && minor.n != 0 && all;
        }
        if (!ok)
          sa_cx_y_fail_unsupported(
              line_no, 1, "only %YAML 1.x documents are supported");
      } else if (sa_cx_y_starts(raw, "%TAG")) {
        sa_cx_y_fail_unsupported(line_no, 1, "%TAG directive");
      } else {
        sa_cx_y_fail_unsupported(line_no, 1, "unknown directive");
      }
    }
    sa_cx_ystr rest;
    if (!handled && sa_cx_y_marker_rest(raw, "---", &rest)) {
      handled = 1;
      if (doc_open) {
        if (nranges == ranges_cap) {
          ranges_cap = ranges_cap ? ranges_cap * 2 : 8;
          ranges = realloc(ranges, ranges_cap * sizeof(sa_cx_yrange));
        }
        ranges[nranges].start = cur_start;
        ranges[nranges].end = nlines;
        nranges++;
      }
      doc_open = 1;
      after_end = 0;
      cur_start = nlines;
      sa_cx_ystr trimmed = sa_cx_y_trim(rest);
      if (trimmed.n != 0 && !sa_cx_y_is_comment(rest)) {
        uint64_t off = 0;
        while (off < rest.n && (rest.s[off] == ' ' || rest.s[off] == '\t'))
          off++;
        if (nlines == lines_cap) {
          lines_cap = lines_cap ? lines_cap * 2 : 16;
          lines = realloc(lines, lines_cap * sizeof(sa_cx_yline));
        }
        lines[nlines].no = line_no;
        sa_cx_ystr raw2 = sa_cx_ystr_of(rest.s + off, rest.n - off);
        lines[nlines].raw = raw2.s;
        lines[nlines].raw_len = raw2.n;
        lines[nlines].col0 = 4 + (int)off;
        nlines++;
      }
    }
    if (!handled && sa_cx_y_marker_rest(raw, "...", &rest)) {
      handled = 1;
      if (sa_cx_y_trim(rest).n != 0)
        sa_cx_y_fail_at(line_no, 5,
                        "unexpected content after document end marker");
      if (doc_open) {
        if (nranges == ranges_cap) {
          ranges_cap = ranges_cap ? ranges_cap * 2 : 8;
          ranges = realloc(ranges, ranges_cap * sizeof(sa_cx_yrange));
        }
        ranges[nranges].start = cur_start;
        ranges[nranges].end = nlines;
        nranges++;
        doc_open = 0;
      }
      after_end = 1;
    }
    if (!handled) {
      int significant =
          !sa_cx_y_is_blank(raw) && !sa_cx_y_is_comment(raw);
      if (significant && after_end)
        sa_cx_y_fail_at(line_no, 1,
                        "did not find expected <document start>");
      if (!doc_open) {
        if (significant) {
          doc_open = 1;
          after_end = 0;
          cur_start = nlines;
          if (nlines == lines_cap) {
            lines_cap = lines_cap ? lines_cap * 2 : 16;
            lines = realloc(lines, lines_cap * sizeof(sa_cx_yline));
          }
          lines[nlines].no = line_no;
          lines[nlines].raw = raw.s;
          lines[nlines].raw_len = raw.n;
          lines[nlines].col0 = 0;
          nlines++;
        }
      } else {
        if (nlines == lines_cap) {
          lines_cap = lines_cap ? lines_cap * 2 : 16;
          lines = realloc(lines, lines_cap * sizeof(sa_cx_yline));
        }
        lines[nlines].no = line_no;
        lines[nlines].raw = raw.s;
        lines[nlines].raw_len = raw.n;
        lines[nlines].col0 = 0;
        nlines++;
      }
    }
    (void)p;
    if (eol >= src_len) break;
    pos = eol + 1;
    idx++;
  }
  if (doc_open) {
    if (nranges == ranges_cap) {
      ranges_cap = ranges_cap ? ranges_cap * 2 : 8;
      ranges = realloc(ranges, ranges_cap * sizeof(sa_cx_yrange));
    }
    ranges[nranges].start = cur_start;
    ranges[nranges].end = nlines;
    nranges++;
  }
  *lines_out = lines;
  *nlines_out = nlines;
  *ranges_out = ranges;
  *nranges_out = nranges;
}
typedef struct {
  int is_merge;
  sa_cx_ystr key;
  sa_cx_yval *v;
} sa_cx_ypart;
typedef struct {
  sa_cx_ypart *parts;
  uint64_t n;
  uint64_t cap;
} sa_cx_ybuilder;
static SA_UNUSED void sa_cx_y_builder_push(sa_cx_ybuilder *b,
                                           int is_merge, sa_cx_ystr key,
                                           sa_cx_yval *v) {
  if (b->n == b->cap) {
    b->cap = b->cap ? b->cap * 2 : 8;
    b->parts = realloc(b->parts, b->cap * sizeof(sa_cx_ypart));
  }
  b->parts[b->n].is_merge = is_merge;
  b->parts[b->n].key = key;
  b->parts[b->n].v = v;
  b->n++;
}
static SA_UNUSED void sa_cx_y_builder_add(sa_cx_ybuilder *b,
                                          sa_cx_ystr key,
                                          sa_cx_yval *value, int line,
                                          int col) {
  for (uint64_t i = 0; i < b->n; i++)
    if (!b->parts[i].is_merge && sa_cx_ystr_eq2(b->parts[i].key, key))
      sa_cx_y_fail_dup(key, line, col);
  sa_cx_y_builder_push(b, 0, key, value);
}
static SA_UNUSED void sa_cx_y_builder_merge(sa_cx_ybuilder *b,
                                            sa_cx_yval *value, int line,
                                            int col) {
  if (value->k == 7) {
    sa_cx_y_builder_push(b, 1, sa_cx_ystr_lit(""), value);
  } else if (value->k == 6) {
    for (uint64_t i = 0; i < value->a_n; i++) {
      if (value->a[i]->k != 7)
        sa_cx_y_fail_at(
            line, col,
            "merge key value must be a mapping or a sequence of mappings");
      sa_cx_y_builder_push(b, 1, sa_cx_ystr_lit(""), value->a[i]);
    }
  } else {
    sa_cx_y_fail_at(
        line, col,
        "merge key value must be a mapping or a sequence of mappings");
  }
}
static SA_UNUSED sa_cx_yval *sa_cx_y_builder_finish(sa_cx_ybuilder *b) {
  sa_cx_yval *table = sa_cx_ynew(7);
  for (uint64_t i = 0; i < b->n; i++) {
    if (!b->parts[i].is_merge) {
      sa_cx_ytappend(table, b->parts[i].key.s, b->parts[i].key.n,
                     b->parts[i].v);
    } else {
      sa_cx_yval *m = b->parts[i].v;
      for (uint64_t j = 0; j < m->t_n; j++) {
        int has_explicit = 0;
        for (uint64_t x = 0; x < b->n; x++)
          if (!b->parts[x].is_merge &&
              b->parts[x].key.n == m->key_lens[j] &&
              (m->key_lens[j] == 0 ||
               memcmp(b->parts[x].key.s, m->keys[j],
                      (size_t)m->key_lens[j]) == 0))
            has_explicit = 1;
        if (sa_cx_yfind(table, m->keys[j], m->key_lens[j]) < 0 &&
            !has_explicit)
          sa_cx_ytappend(table, m->keys[j], m->key_lens[j], m->vals[j]);
      }
    }
  }
  return table;
}
static SA_UNUSED int64_t sa_cx_y_line_indent(sa_cx_yline *line) {
  uint64_t i = 0;
  int64_t first_tab = -1;
  while (i < line->raw_len &&
         (line->raw[i] == ' ' || line->raw[i] == '\t')) {
    if (line->raw[i] == '\t' && first_tab < 0) first_tab = (int64_t)i;
    i++;
  }
  if (i >= line->raw_len) return 0;
  if (first_tab >= 0)
    sa_cx_y_fail_at(line->no, line->col0 + (int)first_tab + 1,
                    "tab character used for indentation");
  return (int64_t)i;
}
static SA_UNUSED int sa_cx_y_is_seq_start(sa_cx_ystr content) {
  return (content.n == 1 && content.s[0] == '-') ||
         (content.n > 1 && content.s[0] == '-' && content.s[1] == ' ');
}
static SA_UNUSED int sa_cx_y_is_anchor_char(char c) {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
         (c >= '0' && c <= '9') || c == '_' || c == '-';
}
static SA_UNUSED int sa_cx_y_valid_anchor(sa_cx_ystr name) {
  if (name.n == 0) return 0;
  for (uint64_t i = 0; i < name.n; i++)
    if (!sa_cx_y_is_anchor_char(name.s[i])) return 0;
  return 1;
}
/* (anchor, rest, col); anchor in/out via has_anchor/anchor */
static SA_UNUSED sa_cx_ystr sa_cx_y_strip_prefixes(
    sa_cx_ystr text, int line_no, int col, int *has_anchor,
    sa_cx_ystr *anchor, int *col_out) {
  sa_cx_ystr rest = text;
  int c = col;
  for (;;) {
    uint64_t k = 0;
    while (k < rest.n && (rest.s[k] == ' ' || rest.s[k] == '\t')) k++;
    rest = sa_cx_ystr_of(rest.s + k, rest.n - k);
    c += (int)k;
    if (rest.n == 0) break;
    if (rest.s[0] == '&') {
      if (*has_anchor)
        sa_cx_y_fail_at(line_no, c, "duplicate anchor on the same node");
      uint64_t e = 1;
      while (e < rest.n && sa_cx_y_is_anchor_char(rest.s[e])) e++;
      if (e == 1) sa_cx_y_fail_at(line_no, c, "empty anchor name");
      *has_anchor = 1;
      *anchor = sa_cx_ystr_of(rest.s + 1, e - 1);
      rest = sa_cx_ystr_of(rest.s + e, rest.n - e);
      c += (int)e;
    } else if (rest.s[0] == '!') {
      sa_cx_y_fail_unsupported(line_no, c,
                               "explicit tags are not supported");
      break;
    } else break;
  }
  *col_out = c;
  return rest;
}
static SA_UNUSED void sa_cx_y_skip_blank(sa_cx_yparser *p) {
  while (p->pos < p->end) {
    sa_cx_ystr raw = sa_cx_ystr_of(p->lines[p->pos].raw,
                                   p->lines[p->pos].raw_len);
    if (!sa_cx_y_is_blank(raw) && !sa_cx_y_is_comment(raw)) break;
    p->pos++;
  }
}
static SA_UNUSED sa_cx_yview sa_cx_y_peek_view(sa_cx_yparser *p) {
  sa_cx_yline *line = &p->lines[p->pos];
  int64_t ind = sa_cx_y_line_indent(line);
  sa_cx_yview v;
  v.no = line->no;
  v.ind = ind;
  v.content =
      sa_cx_ystr_of(line->raw + ind, line->raw_len - (uint64_t)ind);
  v.col = line->col0 + (int)ind + 1;
  v.physical = 1;
  return v;
}
static SA_UNUSED void sa_cx_y_register(sa_cx_yparser *p, int has_anchor,
                                       sa_cx_ystr anchor,
                                       sa_cx_yval *value) {
  if (!has_anchor) return;
  for (uint64_t i = 0; i < p->anchors_n; i++) {
    if (p->anchor_lens[i] == anchor.n &&
        (anchor.n == 0 ||
         memcmp(p->anchor_names[i], anchor.s, (size_t)anchor.n) == 0)) {
      p->anchor_vals[i] = value;
      return;
    }
  }
  if (p->anchors_n == p->anchors_cap) {
    p->anchors_cap = p->anchors_cap ? p->anchors_cap * 2 : 8;
    p->anchor_names =
        realloc(p->anchor_names, p->anchors_cap * sizeof(char *));
    p->anchor_lens =
        realloc(p->anchor_lens, p->anchors_cap * sizeof(uint64_t));
    p->anchor_vals =
        realloc(p->anchor_vals, p->anchors_cap * sizeof(sa_cx_yval *));
  }
  p->anchor_names[p->anchors_n] = sa_cx_ydup(anchor.s, anchor.n);
  p->anchor_lens[p->anchors_n] = anchor.n;
  p->anchor_vals[p->anchors_n] = value;
  p->anchors_n++;
}
static SA_UNUSED sa_cx_yval *sa_cx_y_anchor_find(sa_cx_yparser *p,
                                                 sa_cx_ystr name) {
  for (uint64_t i = 0; i < p->anchors_n; i++)
    if (p->anchor_lens[i] == name.n &&
        (name.n == 0 ||
         memcmp(p->anchor_names[i], name.s, (size_t)name.n) == 0))
      return p->anchor_vals[i];
  return 0;
}
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_block_node(
    sa_cx_yparser *p, int64_t min_indent, int has_anchor,
    sa_cx_ystr anchor, int64_t parent_indent);
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_nested_value(
    sa_cx_yparser *p, int64_t key_indent, int has_anchor,
    sa_cx_ystr anchor, int allow_same_seq);
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_block_mapping(
    sa_cx_yparser *p, int64_t indent, int has_anchor,
    sa_cx_ystr anchor, sa_cx_yview first);
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_block_sequence(
    sa_cx_yparser *p, int64_t indent, int has_anchor,
    sa_cx_ystr anchor, sa_cx_yview first);
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_inline_node(
    sa_cx_yparser *p, sa_cx_ystr text, int line_no, int col,
    int64_t parent_indent, int has_anchor, sa_cx_ystr anchor);
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_block_node(
    sa_cx_yparser *p, int64_t min_indent, int has_anchor,
    sa_cx_ystr anchor, int64_t parent_indent) {
  int has_first = 0;
  sa_cx_yview first;
  memset(&first, 0, sizeof first);
  if (p->has_pending) {
    first = p->pending;
    p->has_pending = 0;
    has_first = 1;
  } else {
    sa_cx_y_skip_blank(p);
    if (p->pos < p->end) {
      sa_cx_yview v = sa_cx_y_peek_view(p);
      if (v.ind >= min_indent) {
        first = v;
        has_first = 1;
      }
    }
  }
  if (!has_first) return sa_cx_ynull();
  sa_cx_ystr content = sa_cx_y_strip_comment(first.content);
  int pfx_has = has_anchor;
  sa_cx_ystr pfx_anchor = anchor;
  int pfx_col;
  sa_cx_ystr rest = sa_cx_y_strip_prefixes(content, first.no, first.col,
                                           &pfx_has, &pfx_anchor,
                                           &pfx_col);
  if (rest.n == 0) {
    if (first.physical) p->pos++;
    sa_cx_y_skip_blank(p);
    if (p->pos >= p->end) {
      sa_cx_yval *nullv = sa_cx_ynull();
      sa_cx_y_register(p, pfx_has, pfx_anchor, nullv);
      return sa_cx_ynull();
    }
    sa_cx_yview nv = sa_cx_y_peek_view(p);
    if (nv.ind < first.ind) {
      sa_cx_yval *nullv = sa_cx_ynull();
      sa_cx_y_register(p, pfx_has, pfx_anchor, nullv);
      return sa_cx_ynull();
    }
    return sa_cx_y_parse_block_node(p, first.ind, pfx_has, pfx_anchor,
                                    parent_indent);
  }
  if (sa_cx_y_is_seq_start(rest)) {
    sa_cx_yview f = first;
    f.content = rest;
    f.col = pfx_col;
    return sa_cx_y_parse_block_sequence(p, first.ind, pfx_has,
                                        pfx_anchor, f);
  }
  sa_cx_ystr key;
  uint64_t colon;
  if (sa_cx_y_scan_block_key(p, rest, first.no, &key, &colon)) {
    sa_cx_yview f = first;
    f.content = rest;
    f.col = pfx_col;
    return sa_cx_y_parse_block_mapping(p, first.ind, pfx_has,
                                       pfx_anchor, f);
  }
  if (first.physical) p->pos++;
  return sa_cx_y_parse_inline_node(p, rest, first.no, pfx_col,
                                   parent_indent, pfx_has, pfx_anchor);
}
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_nested_value(
    sa_cx_yparser *p, int64_t key_indent, int has_anchor,
    sa_cx_ystr anchor, int allow_same_seq) {
  sa_cx_y_skip_blank(p);
  if (p->pos >= p->end) {
    sa_cx_yval *nullv = sa_cx_ynull();
    sa_cx_y_register(p, has_anchor, anchor, nullv);
    return sa_cx_ynull();
  }
  sa_cx_yview nv = sa_cx_y_peek_view(p);
  if (nv.ind > key_indent)
    return sa_cx_y_parse_block_node(p, key_indent + 1, has_anchor,
                                    anchor, key_indent);
  if (allow_same_seq && nv.ind == key_indent) {
    sa_cx_ystr content = sa_cx_y_strip_comment(nv.content);
    int pfx_has = has_anchor;
    sa_cx_ystr pfx_anchor = anchor;
    int pfx_col;
    sa_cx_ystr rest = sa_cx_y_strip_prefixes(content, nv.no, nv.col,
                                             &pfx_has, &pfx_anchor,
                                             &pfx_col);
    if (sa_cx_y_is_seq_start(rest)) {
      sa_cx_yview f = nv;
      f.content = rest;
      f.col = pfx_col;
      return sa_cx_y_parse_block_sequence(p, key_indent, pfx_has,
                                          pfx_anchor, f);
    }
    sa_cx_yval *nullv = sa_cx_ynull();
    sa_cx_y_register(p, has_anchor, anchor, nullv);
    return sa_cx_ynull();
  }
  sa_cx_yval *nullv = sa_cx_ynull();
  sa_cx_y_register(p, has_anchor, anchor, nullv);
  return sa_cx_ynull();
}
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_value_after_key(
    sa_cx_yparser *p, sa_cx_ystr rest_raw, int line_no, int rest_col,
    int64_t key_indent) {
  int has_anchor = 0;
  sa_cx_ystr anchor = sa_cx_ystr_lit("");
  int col;
  sa_cx_ystr rest = sa_cx_y_strip_prefixes(rest_raw, line_no, rest_col,
                                           &has_anchor, &anchor, &col);
  if (rest.n == 0)
    return sa_cx_y_parse_nested_value(p, key_indent, has_anchor, anchor,
                                      1);
  return sa_cx_y_parse_inline_node(p, rest, line_no, col, key_indent,
                                   has_anchor, anchor);
}
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_block_mapping(
    sa_cx_yparser *p, int64_t indent, int has_anchor,
    sa_cx_ystr anchor, sa_cx_yview first) {
  sa_cx_ybuilder parts;
  memset(&parts, 0, sizeof parts);
  int has_first = 1;
  for (;;) {
    int has_v = 0;
    sa_cx_yview v;
    memset(&v, 0, sizeof v);
    if (has_first) {
      v = first;
      has_first = 0;
      has_v = 1;
    } else {
      sa_cx_y_skip_blank(p);
      if (p->pos < p->end) {
        sa_cx_yview pv = sa_cx_y_peek_view(p);
        if (pv.ind == indent) {
          v = pv;
          has_v = 1;
        }
      }
    }
    if (!has_v) break;
    sa_cx_ystr content = sa_cx_y_strip_comment(v.content);
    if (content.n == 0) {
      if (v.physical) p->pos++;
    } else if (sa_cx_y_is_seq_start(content)) {
      if (!v.physical)
        sa_cx_y_fail_at(v.no, v.col,
                        "unexpected sequence entry inside a mapping");
      break;
    } else {
      if (content.n >= 2 && content.s[0] == '?' && content.s[1] == ' ')
        sa_cx_y_fail_unsupported(v.no, v.col, "explicit (complex) keys");
      sa_cx_ystr key;
      uint64_t colon;
      if (!sa_cx_y_scan_block_key(p, content, v.no, &key, &colon))
        sa_cx_y_fail_at(v.no, v.col, "could not find expected ':'");
      if (v.physical) p->pos++;
      sa_cx_ystr rest =
          sa_cx_ystr_of(content.s + colon + 1, content.n - colon - 1);
      sa_cx_yval *value = sa_cx_y_parse_value_after_key(
          p, rest, v.no, v.col + (int)colon + 1, indent);
      if (sa_cx_ystr_eq(key, "<<"))
        sa_cx_y_builder_merge(&parts, value, v.no, v.col);
      else
        sa_cx_y_builder_add(&parts, key, value, v.no, v.col);
    }
  }
  sa_cx_yval *result = sa_cx_y_builder_finish(&parts);
  sa_cx_y_register(p, has_anchor, anchor, result);
  return result;
}
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_block_sequence(
    sa_cx_yparser *p, int64_t indent, int has_anchor,
    sa_cx_ystr anchor, sa_cx_yview first) {
  sa_cx_yval *result = sa_cx_ynew(6);
  int has_first = 1;
  for (;;) {
    int has_v = 0;
    sa_cx_yview v;
    memset(&v, 0, sizeof v);
    if (has_first) {
      v = first;
      has_first = 0;
      has_v = 1;
    } else {
      sa_cx_y_skip_blank(p);
      if (p->pos < p->end) {
        sa_cx_yview pv = sa_cx_y_peek_view(p);
        if (pv.ind == indent) {
          v = pv;
          has_v = 1;
        }
      }
    }
    if (!has_v) break;
    sa_cx_ystr content = sa_cx_y_strip_comment(v.content);
    if (!sa_cx_y_is_seq_start(content)) {
      if (!v.physical)
        sa_cx_y_fail_at(v.no, v.col, "expected a sequence entry");
      break;
    }
    if (v.physical) p->pos++;
    uint64_t idx = 1;
    while (idx < content.n && content.s[idx] == ' ') idx++;
    sa_cx_ystr rest = sa_cx_ystr_of(content.s + idx, content.n - idx);
    sa_cx_yval *item;
    if (rest.n == 0) {
      item = sa_cx_y_parse_nested_value(p, indent, 0,
                                        sa_cx_ystr_lit(""), 0);
    } else {
      p->has_pending = 1;
      p->pending.no = v.no;
      p->pending.ind = indent + (int64_t)idx;
      p->pending.content = rest;
      p->pending.col = v.col + (int)idx;
      p->pending.physical = 0;
      item = sa_cx_y_parse_block_node(p, indent + (int64_t)idx, 0,
                                      sa_cx_ystr_lit(""), indent);
    }
    sa_cx_ya_push(result, item);
  }
  sa_cx_y_register(p, has_anchor, anchor, result);
  return result;
}
static SA_UNUSED sa_cx_ystr sa_cx_y_parse_quoted_gathered(
    sa_cx_yparser *p, sa_cx_ystr first_text, int line_no, int col,
    char quote) {
  sa_cx_ybuf buf = {0, 0, 0};
  sa_cx_ybuf_putn(&buf, first_text.s, first_text.n);
  for (;;) {
    sa_cx_ycursor cur;
    cur.buf = buf.s ? buf.s : (char *)"";
    cur.n = buf.n;
    cur.i = 0;
    cur.line = line_no;
    cur.col = col;
    sa_cx_yjmp j;
    j.prev = p->jmp;
    p->jmp = &j;
    int code = setjmp(j.buf);
    if (code == 2) {
      p->jmp = j.prev;
      if (p->pos >= p->end)
        sa_cx_y_fail_at(line_no, col, "unterminated quoted scalar");
      sa_cx_ybuf_putc(&buf, '\n');
      sa_cx_ybuf_putn(&buf, p->lines[p->pos].raw,
                      p->lines[p->pos].raw_len);
      p->pos++;
      continue;
    }
    if (code != 0) {
      p->jmp = j.prev;
      sa_cx_y_throw(code);
    }
    sa_cx_ystr text = quote == '\'' ? sa_cx_y_parse_single(&cur)
                                    : sa_cx_y_parse_double(&cur);
    p->jmp = j.prev;
    sa_cx_ystr rest = sa_cx_ystr_of(buf.s + cur.i, buf.n - cur.i);
    for (uint64_t i = 0; i < rest.n; i++)
      if (rest.s[i] == '\n') {
        rest = sa_cx_ystr_of(rest.s, i);
        break;
      }
    if (sa_cx_y_trim(sa_cx_y_strip_comment(rest)).n != 0)
      sa_cx_y_fail_at(cur.line, cur.col,
                      "unexpected content after quoted scalar");
    return text;
  }
}
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_plain_block(
    sa_cx_yparser *p, sa_cx_ystr first_text, int line_no, int col,
    int64_t parent_indent) {
  if (first_text.n > 1 && first_text.s[0] == '-' &&
      first_text.s[1] == ' ')
    sa_cx_y_fail_at(line_no, col,
                    "block sequence entries are not allowed in this context");
  if (first_text.n > 1 && first_text.s[0] == '?' &&
      first_text.s[1] == ' ')
    sa_cx_y_fail_unsupported(line_no, col, "explicit (complex) keys");
  int has_colon_space = 0;
  for (uint64_t i = 0; i + 1 < first_text.n; i++)
    if (first_text.s[i] == ':' && first_text.s[i + 1] == ' ')
      has_colon_space = 1;
  if (has_colon_space)
    sa_cx_y_fail_at(line_no, col, "mapping values are not allowed here");
  typedef struct {
    sa_cx_ystr text;
    int gap;
  } sa_cx_ypart2;
  sa_cx_ypart2 *parts = 0;
  uint64_t nparts = 0, parts_cap = 0;
  if (nparts == parts_cap) {
    parts_cap = 8;
    parts = realloc(parts, parts_cap * sizeof(sa_cx_ypart2));
  }
  parts[nparts].text = sa_cx_y_rtrim(first_text);
  parts[nparts].gap = 0;
  nparts++;
  uint64_t scan = p->pos;
  uint64_t consumed = p->pos;
  int pending_blanks = 0;
  while (scan < p->end) {
    sa_cx_yline *line = &p->lines[scan];
    sa_cx_ystr raw = sa_cx_ystr_of(line->raw, line->raw_len);
    if (sa_cx_y_is_blank(raw) || sa_cx_y_is_comment(raw)) {
      pending_blanks++;
      scan++;
    } else {
      int64_t ind = sa_cx_y_line_indent(line);
      if (ind <= parent_indent) break;
      sa_cx_ystr content = sa_cx_y_strip_comment(
          sa_cx_ystr_of(line->raw + ind, line->raw_len - (uint64_t)ind));
      if (content.n == 0) {
        pending_blanks++;
        scan++;
      } else if (sa_cx_y_is_seq_start(content)) {
        sa_cx_y_fail_at(line->no, line->col0 + (int)ind + 1,
                        "block sequence entries are not allowed in this context");
      } else {
        sa_cx_ystr key;
        uint64_t colon;
        if (sa_cx_y_scan_block_key(p, content, line->no, &key, &colon))
          sa_cx_y_fail_at(line->no, line->col0 + (int)ind + 1,
                          "mapping values are not allowed here");
        if (nparts == parts_cap) {
          parts_cap *= 2;
          parts = realloc(parts, parts_cap * sizeof(sa_cx_ypart2));
        }
        parts[nparts].text = content;
        parts[nparts].gap = pending_blanks + 1;
        nparts++;
        pending_blanks = 0;
        scan++;
        consumed = scan;
      }
    }
  }
  p->pos = consumed;
  sa_cx_ybuf buf = {0, 0, 0};
  for (uint64_t i = 0; i < nparts; i++) {
    if (i > 0) sa_cx_y_append_folded(&buf, parts[i].gap);
    sa_cx_ybuf_putn(&buf, parts[i].text.s, parts[i].text.n);
  }
  sa_cx_ystr text;
  text.s = buf.s ? buf.s : sa_cx_ydup("", 0);
  text.n = buf.n;
  return sa_cx_y_resolve_plain(text);
}
static SA_UNUSED uint64_t sa_cx_y_count_spaces(sa_cx_yline *line) {
  uint64_t k = 0;
  while (k < line->raw_len && line->raw[k] == ' ') k++;
  return k;
}
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_block_scalar(
    sa_cx_yparser *p, sa_cx_ystr header, int line_no, int col,
    int64_t parent_indent) {
  int folded = header.s[0] == '>';
  int chomp = 0;
  int indicator = -1;
  int seen_chomp = 0;
  int seen_ind = 0;
  uint64_t i = 1;
  while (i < header.n) {
    char c = header.s[i];
    if (c == '+' || c == '-') {
      if (seen_chomp)
        sa_cx_y_fail_at(line_no, col + (int)i,
                        "duplicate chomping indicator in block scalar header");
      seen_chomp = 1;
      chomp = c == '+' ? 2 : 1;
      i++;
    } else if (c >= '1' && c <= '9') {
      if (seen_ind)
        sa_cx_y_fail_at(line_no, col + (int)i,
                        "duplicate indent indicator in block scalar header");
      seen_ind = 1;
      indicator = c - '0';
      i++;
    } else break;
  }
  if (sa_cx_y_trim(sa_cx_ystr_of(header.s + i, header.n - i)).n != 0)
    sa_cx_y_fail_at(line_no, col + (int)i, "invalid block scalar header");
  int64_t content_indent;
  if (indicator >= 0) {
    content_indent = parent_indent + indicator;
  } else {
    int64_t detected = -1;
    uint64_t j = p->pos;
    while (detected < 0 && j < p->end) {
      sa_cx_yline *line = &p->lines[j];
      sa_cx_ystr raw = sa_cx_ystr_of(line->raw, line->raw_len);
      if (!sa_cx_y_is_blank(raw))
        detected = (int64_t)sa_cx_y_count_spaces(line);
      j++;
    }
    if (detected < 0 || detected <= parent_indent)
      return sa_cx_ystring(sa_cx_ystr_lit(""));
    content_indent = detected;
  }
  sa_cx_ystr *collected = 0;
  uint64_t ncollected = 0, collected_cap = 0;
  uint64_t j = p->pos;
  while (j < p->end) {
    sa_cx_yline *line = &p->lines[j];
    sa_cx_ystr raw = sa_cx_ystr_of(line->raw, line->raw_len);
    int take = 0;
    sa_cx_ystr piece = sa_cx_ystr_lit("");
    if (sa_cx_y_is_blank(raw)) {
      take = 1;
    } else if ((int64_t)sa_cx_y_count_spaces(line) >= content_indent) {
      take = 1;
      piece = sa_cx_ystr_of(line->raw + content_indent,
                            line->raw_len - (uint64_t)content_indent);
    }
    if (!take) break;
    if (ncollected == collected_cap) {
      collected_cap = collected_cap ? collected_cap * 2 : 16;
      collected =
          realloc(collected, collected_cap * sizeof(sa_cx_ystr));
    }
    collected[ncollected++] = piece;
    j++;
  }
  p->pos = j;
  uint64_t trailing = 0;
  uint64_t body_n = ncollected;
  while (body_n > 0 && collected[body_n - 1].n == 0) {
    trailing++;
    body_n--;
  }
  sa_cx_ybuf buf = {0, 0, 0};
  if (!folded) {
    for (uint64_t x = 0; x < body_n; x++) {
      if (x > 0) sa_cx_ybuf_putc(&buf, '\n');
      sa_cx_ybuf_putn(&buf, collected[x].s, collected[x].n);
    }
  } else {
    uint64_t idx = 0;
    while (idx < body_n && collected[idx].n == 0) {
      sa_cx_ybuf_putc(&buf, '\n');
      idx++;
    }
    int have_prev = 0;
    sa_cx_ystr prev = sa_cx_ystr_lit("");
    int gap = 0;
    while (idx < body_n) {
      sa_cx_ystr l = collected[idx];
      if (have_prev) {
        if (gap == 1) {
          if ((prev.n > 0 && prev.s[0] == ' ') ||
              (l.n > 0 && l.s[0] == ' '))
            sa_cx_ybuf_putc(&buf, '\n');
          else
            sa_cx_ybuf_putc(&buf, ' ');
        } else {
          for (int x = 1; x < gap; x++) sa_cx_ybuf_putc(&buf, '\n');
        }
      }
      sa_cx_ybuf_putn(&buf, l.s, l.n);
      prev = l;
      have_prev = 1;
      uint64_t blanks = 0;
      uint64_t nxt = idx + 1;
      while (nxt < body_n && collected[nxt].n == 0) {
        blanks++;
        nxt++;
      }
      gap = (int)blanks + 1;
      idx = nxt;
    }
  }
  if (body_n > 0) {
    for (uint64_t x = 0; x <= trailing; x++) sa_cx_ybuf_putc(&buf, '\n');
  } else {
    for (uint64_t x = 1; x <= trailing; x++) sa_cx_ybuf_putc(&buf, '\n');
  }
  sa_cx_ystr text;
  text.s = buf.s ? buf.s : sa_cx_ydup("", 0);
  text.n = buf.n;
  if (chomp == 1 || chomp == 0) {
    uint64_t e = text.n;
    while (e > 0 && text.s[e - 1] == '\n') e--;
    if (chomp == 1) {
      text = sa_cx_ystr_of(text.s, e);
    } else if (e == 0) {
      text = sa_cx_ystr_lit("");
    } else {
      sa_cx_ybuf b2 = {0, 0, 0};
      sa_cx_ybuf_putn(&b2, text.s, e);
      sa_cx_ybuf_putc(&b2, '\n');
      text.s = b2.s;
      text.n = b2.n;
    }
  }
  return sa_cx_ystring(text);
}
static SA_UNUSED int sa_cx_y_flow_balanced(sa_cx_ybuf *buf) {
  int depth = 0;
  int quote = 0;
  int comment = 0;
  uint64_t i = 0;
  uint64_t n = buf->n;
  while (i < n) {
    char c = buf->s[i];
    if (comment) {
      if (c == '\n') comment = 0;
      i++;
    } else if (quote == '\'') {
      if (c == '\'') {
        if (i + 1 < n && buf->s[i + 1] == '\'') i += 2;
        else { quote = 0; i++; }
      } else i++;
    } else if (quote == '"') {
      if (c == '\\') i += 2;
      else {
        if (c == '"') quote = 0;
        i++;
      }
    } else if (c == '#' &&
               (i == 0 || buf->s[i - 1] == ' ' || buf->s[i - 1] == '\t' ||
                buf->s[i - 1] == '\n')) {
      comment = 1;
      i++;
    } else {
      if (c == '\'' || c == '"') quote = c;
      if (c == '[' || c == '{') depth++;
      if (c == ']' || c == '}') depth--;
      i++;
    }
  }
  return depth <= 0;
}
static SA_UNUSED sa_cx_ybuf sa_cx_y_gather_flow(sa_cx_yparser *p,
                                                 sa_cx_ystr first_text,
                                                 int line_no) {
  sa_cx_ybuf buf = {0, 0, 0};
  sa_cx_ybuf_putn(&buf, first_text.s, first_text.n);
  while (!sa_cx_y_flow_balanced(&buf)) {
    if (p->pos >= p->end)
      sa_cx_y_fail_at(line_no, 1, "unterminated flow collection");
    sa_cx_ybuf_putc(&buf, '\n');
    sa_cx_ybuf_putn(&buf, p->lines[p->pos].raw,
                    p->lines[p->pos].raw_len);
    p->pos++;
  }
  return buf;
}
static SA_UNUSED void sa_cx_y_flow_skip_ws(sa_cx_ycursor *cur) {
  for (;;) {
    int c = sa_cx_y_peek(cur);
    if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
      sa_cx_y_bump(cur);
    } else if (c == '#') {
      while (sa_cx_y_peek(cur) >= 0 && sa_cx_y_peek(cur) != '\n')
        sa_cx_y_bump(cur);
    } else break;
  }
}
static SA_UNUSED sa_cx_ystr sa_cx_y_flow_read_anchor(
    sa_cx_ycursor *cur) {
  uint64_t start = cur->i;
  for (;;) {
    int c = sa_cx_y_peek(cur);
    if (c >= 0 && sa_cx_y_is_anchor_char((char)c)) sa_cx_y_bump(cur);
    else break;
  }
  if (cur->i == start)
    sa_cx_y_fail_at(cur->line, cur->col, "empty anchor name");
  return sa_cx_ystr_of(cur->buf + start, cur->i - start);
}
typedef struct {
  sa_cx_yval *v;
  int has_key;
  sa_cx_ystr key;
} sa_cx_yflow_node;
static SA_UNUSED sa_cx_yflow_node sa_cx_y_flow_parse_node_full(
    sa_cx_yparser *p, sa_cx_ycursor *cur);
static SA_UNUSED sa_cx_yval *sa_cx_y_flow_parse_node(
    sa_cx_yparser *p, sa_cx_ycursor *cur) {
  return sa_cx_y_flow_parse_node_full(p, cur).v;
}
static SA_UNUSED sa_cx_yflow_node sa_cx_y_flow_parse_atom(
    sa_cx_yparser *p, sa_cx_ycursor *cur);
static SA_UNUSED sa_cx_yflow_node sa_cx_y_flow_parse_node_full(
    sa_cx_yparser *p, sa_cx_ycursor *cur) {
  int has_anchor = 0;
  sa_cx_ystr anchor = sa_cx_ystr_lit("");
  for (;;) {
    sa_cx_y_flow_skip_ws(cur);
    int c = sa_cx_y_peek(cur);
    if (c < 0)
      sa_cx_y_fail_at(cur->line, cur->col,
                      "unexpected end of flow collection");
    if (c == '&') {
      if (has_anchor)
        sa_cx_y_fail_at(cur->line, cur->col,
                        "duplicate anchor on the same node");
      sa_cx_y_bump(cur);
      anchor = sa_cx_y_flow_read_anchor(cur);
      has_anchor = 1;
    } else if (c == '!') {
      sa_cx_y_fail_unsupported(cur->line, cur->col,
                               "explicit tags are not supported");
    } else break;
  }
  sa_cx_yflow_node node = sa_cx_y_flow_parse_atom(p, cur);
  sa_cx_y_register(p, has_anchor, anchor, node.v);
  return node;
}
static SA_UNUSED sa_cx_ystr sa_cx_y_fold_flow_plain(sa_cx_ystr raw) {
  sa_cx_ybuf buf = {0, 0, 0};
  int started = 0;
  int pending = 0;
  uint64_t pos = 0;
  for (;;) {
    uint64_t eol = pos;
    while (eol < raw.n && raw.s[eol] != '\n') eol++;
    sa_cx_ystr seg =
        sa_cx_y_trim(sa_cx_ystr_of(raw.s + pos, eol - pos));
    if (!started) {
      if (seg.n != 0) {
        sa_cx_ybuf_putn(&buf, seg.s, seg.n);
        started = 1;
      }
    } else if (seg.n == 0) {
      pending++;
    } else {
      sa_cx_y_append_folded(&buf, pending + 1);
      sa_cx_ybuf_putn(&buf, seg.s, seg.n);
      pending = 0;
    }
    if (eol >= raw.n) break;
    pos = eol + 1;
  }
  sa_cx_ystr r;
  r.s = buf.s ? buf.s : sa_cx_ydup("", 0);
  r.n = buf.n;
  return r;
}
static SA_UNUSED sa_cx_yflow_node sa_cx_y_flow_parse_plain(
    sa_cx_ycursor *cur) {
  int start_line = cur->line;
  int start_col = cur->col;
  sa_cx_ybuf raw = {0, 0, 0};
  int prev = -1;
  for (;;) {
    int c = sa_cx_y_peek(cur);
    if (c < 0) break;
    if (c == ',' || c == '[' || c == ']' || c == '{' || c == '}')
      break;
    if (c == ':') {
      int n = sa_cx_y_peek_at(cur, 1);
      if (n < 0 || n == ' ' || n == '\t' || n == '\n' || n == ',' ||
          n == ']' || n == '}' || n == '[' || n == '{')
        break;
    }
    if (c == '#' && (prev < 0 || prev == ' ' || prev == '\t' ||
                     prev == '\n'))
      break;
    sa_cx_ybuf_putc(&raw, (char)c);
    prev = c;
    sa_cx_y_bump(cur);
  }
  sa_cx_ystr raw_str;
  raw_str.s = raw.s ? raw.s : sa_cx_ydup("", 0);
  raw_str.n = raw.n;
  sa_cx_ystr text = sa_cx_y_fold_flow_plain(raw_str);
  if (text.n == 0) sa_cx_y_fail_at(start_line, start_col, "expected a value");
  sa_cx_yflow_node node;
  node.v = sa_cx_y_resolve_plain(text);
  node.has_key = 1;
  node.key = text;
  return node;
}
static SA_UNUSED sa_cx_yval *sa_cx_y_flow_parse_pair_value(
    sa_cx_yparser *p, sa_cx_ycursor *cur) {
  sa_cx_y_flow_skip_ws(cur);
  int c = sa_cx_y_peek(cur);
  if (c < 0 || c == ',' || c == '}' || c == ']') return sa_cx_ynull();
  return sa_cx_y_flow_parse_node(p, cur);
}
static SA_UNUSED sa_cx_yval *sa_cx_y_flow_parse_entry(
    sa_cx_yparser *p, sa_cx_ycursor *cur) {
  sa_cx_yflow_node first = sa_cx_y_flow_parse_node_full(p, cur);
  sa_cx_y_flow_skip_ws(cur);
  if (sa_cx_y_peek(cur) == ':') {
    if (!first.has_key)
      sa_cx_y_fail_at(cur->line, cur->col,
                      "mapping key in a flow sequence must be a scalar");
    int key_line = cur->line;
    int key_col = cur->col;
    sa_cx_y_bump(cur);
    sa_cx_ybuilder parts;
    memset(&parts, 0, sizeof parts);
    sa_cx_yval *value = sa_cx_y_flow_parse_pair_value(p, cur);
    if (sa_cx_ystr_eq(first.key, "<<"))
      sa_cx_y_builder_merge(&parts, value, key_line, key_col);
    else
      sa_cx_y_builder_add(&parts, first.key, value, key_line, key_col);
    return sa_cx_y_builder_finish(&parts);
  }
  return first.v;
}
static SA_UNUSED sa_cx_yflow_node sa_cx_y_flow_parse_sequence(
    sa_cx_yparser *p, sa_cx_ycursor *cur) {
  sa_cx_y_bump(cur);
  sa_cx_yval *result = sa_cx_ynew(6);
  sa_cx_yflow_node node;
  node.v = result;
  node.has_key = 0;
  node.key = sa_cx_ystr_lit("");
  sa_cx_y_flow_skip_ws(cur);
  if (sa_cx_y_peek(cur) == ']') {
    sa_cx_y_bump(cur);
    return node;
  }
  for (;;) {
    sa_cx_yval *entry = sa_cx_y_flow_parse_entry(p, cur);
    sa_cx_ya_push(result, entry);
    sa_cx_y_flow_skip_ws(cur);
    int c = sa_cx_y_peek(cur);
    if (c < 0)
      sa_cx_y_fail_at(cur->line, cur->col, "unterminated flow sequence");
    if (c == ',') {
      sa_cx_y_bump(cur);
      sa_cx_y_flow_skip_ws(cur);
      if (sa_cx_y_peek(cur) == ']') {
        sa_cx_y_bump(cur);
        break;
      }
    } else if (c == ']') {
      sa_cx_y_bump(cur);
      break;
    } else {
      sa_cx_y_fail_at(cur->line, cur->col,
                      "expected ',' or ']' in flow sequence");
    }
  }
  return node;
}
static SA_UNUSED sa_cx_yflow_node sa_cx_y_flow_parse_mapping(
    sa_cx_yparser *p, sa_cx_ycursor *cur) {
  sa_cx_y_bump(cur);
  sa_cx_ybuilder parts;
  memset(&parts, 0, sizeof parts);
  sa_cx_yflow_node node;
  node.has_key = 0;
  node.key = sa_cx_ystr_lit("");
  sa_cx_y_flow_skip_ws(cur);
  if (sa_cx_y_peek(cur) == '}') {
    sa_cx_y_bump(cur);
    node.v = sa_cx_y_builder_finish(&parts);
    return node;
  }
  for (;;) {
    sa_cx_y_flow_skip_ws(cur);
    if (sa_cx_y_peek(cur) == '?') {
      int n = sa_cx_y_peek_at(cur, 1);
      if (n < 0 || n == ' ' || n == '\t' || n == '\n' || n == ',' ||
          n == '}')
        sa_cx_y_fail_unsupported(cur->line, cur->col,
                                 "explicit (complex) keys");
    }
    int key_line = cur->line;
    int key_col = cur->col;
    sa_cx_yflow_node kv = sa_cx_y_flow_parse_node_full(p, cur);
    if (!kv.has_key)
      sa_cx_y_fail_at(key_line, key_col,
                      "mapping key must be a scalar (complex keys are unsupported)");
    sa_cx_y_flow_skip_ws(cur);
    sa_cx_yval *value;
    if (sa_cx_y_peek(cur) == ':') {
      sa_cx_y_bump(cur);
      value = sa_cx_y_flow_parse_pair_value(p, cur);
    } else {
      value = sa_cx_ynull();
    }
    if (sa_cx_ystr_eq(kv.key, "<<"))
      sa_cx_y_builder_merge(&parts, value, key_line, key_col);
    else
      sa_cx_y_builder_add(&parts, kv.key, value, key_line, key_col);
    sa_cx_y_flow_skip_ws(cur);
    int c = sa_cx_y_peek(cur);
    if (c < 0)
      sa_cx_y_fail_at(cur->line, cur->col, "unterminated flow mapping");
    if (c == ',') {
      sa_cx_y_bump(cur);
      sa_cx_y_flow_skip_ws(cur);
      if (sa_cx_y_peek(cur) == '}') {
        sa_cx_y_bump(cur);
        break;
      }
    } else if (c == '}') {
      sa_cx_y_bump(cur);
      break;
    } else {
      sa_cx_y_fail_at(cur->line, cur->col,
                      "expected ',' or '}' in flow mapping");
    }
  }
  node.v = sa_cx_y_builder_finish(&parts);
  return node;
}
static SA_UNUSED sa_cx_yflow_node sa_cx_y_flow_parse_atom(
    sa_cx_yparser *p, sa_cx_ycursor *cur) {
  int c = sa_cx_y_peek(cur);
  if (c < 0)
    sa_cx_y_fail_at(cur->line, cur->col,
                    "unexpected end of flow collection");
  if (c == '[') return sa_cx_y_flow_parse_sequence(p, cur);
  if (c == '{') return sa_cx_y_flow_parse_mapping(p, cur);
  if (c == '|' || c == '>')
    sa_cx_y_fail_at(cur->line, cur->col,
                    "block scalars are not allowed in flow collections");
  if (c == '\'' || c == '"') {
    sa_cx_yjmp j;
    j.prev = p->jmp;
    p->jmp = &j;
    int code = setjmp(j.buf);
    if (code == 2) {
      p->jmp = j.prev;
      sa_cx_y_fail_at(cur->line, cur->col, "unterminated quoted scalar");
    }
    if (code != 0) {
      p->jmp = j.prev;
      sa_cx_y_throw(code);
    }
    sa_cx_ystr text = c == '\'' ? sa_cx_y_parse_single(cur)
                                : sa_cx_y_parse_double(cur);
    p->jmp = j.prev;
    sa_cx_yflow_node node;
    node.v = sa_cx_ystring(text);
    node.has_key = 1;
    node.key = text;
    return node;
  }
  if (c == '*') {
    sa_cx_y_bump(cur);
    sa_cx_ystr name = sa_cx_y_flow_read_anchor(cur);
    sa_cx_yval *src = sa_cx_y_anchor_find(p, name);
    if (!src) sa_cx_y_fail_alias(name, cur->line, cur->col);
    sa_cx_yval *v = sa_cx_yclone(src);
    sa_cx_yflow_node node;
    node.v = v;
    node.has_key = v->k == 5;
    node.key = sa_cx_ystr_of(v->s ? v->s : "", v->s_len);
    return node;
  }
  return sa_cx_y_flow_parse_plain(cur);
}
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_inline_node(
    sa_cx_yparser *p, sa_cx_ystr text, int line_no, int col,
    int64_t parent_indent, int has_anchor, sa_cx_ystr anchor) {
  char c0 = text.s[0];
  sa_cx_yval *value;
  if (c0 == '|' || c0 == '>') {
    value = sa_cx_y_parse_block_scalar(p, text, line_no, col,
                                       parent_indent);
  } else if (c0 == '[' || c0 == '{') {
    sa_cx_ybuf buf = sa_cx_y_gather_flow(p, text, line_no);
    sa_cx_ycursor cur;
    cur.buf = buf.s ? buf.s : (char *)"";
    cur.n = buf.n;
    cur.i = 0;
    cur.line = line_no;
    cur.col = col;
    value = sa_cx_y_flow_parse_node(p, &cur);
    sa_cx_y_flow_skip_ws(&cur);
    if (cur.i != buf.n)
      sa_cx_y_fail_at(cur.line, cur.col,
                      "unexpected content after flow collection");
  } else if (c0 == '\'' || c0 == '"') {
    value = sa_cx_ystring(
        sa_cx_y_parse_quoted_gathered(p, text, line_no, col, c0));
  } else if (c0 == '*') {
    sa_cx_ystr name =
        sa_cx_y_trim(sa_cx_ystr_of(text.s + 1, text.n - 1));
    if (!sa_cx_y_valid_anchor(name))
      sa_cx_y_fail_at(line_no, col, "invalid alias name");
    sa_cx_yval *src = sa_cx_y_anchor_find(p, name);
    if (!src) sa_cx_y_fail_alias(name, line_no, col + 1);
    value = sa_cx_yclone(src);
  } else {
    value = sa_cx_y_parse_plain_block(p, text, line_no, col,
                                      parent_indent);
  }
  sa_cx_y_register(p, has_anchor, anchor, value);
  return value;
}
static SA_UNUSED sa_cx_yval *sa_cx_y_parse_root(sa_cx_yparser *p) {
  sa_cx_y_skip_blank(p);
  if (p->pos >= p->end) return sa_cx_ynull();
  sa_cx_yval *v =
      sa_cx_y_parse_block_node(p, 0, 0, sa_cx_ystr_lit(""), 0);
  sa_cx_y_skip_blank(p);
  if (p->pos < p->end) {
    sa_cx_yline *line = &p->lines[p->pos];
    sa_cx_y_fail_at(line->no, 1,
                    "unexpected content after the document's root node");
  }
  return v;
}
/* ---- path resolution and write side ---- */
static SA_UNUSED int sa_cx_yaml_parse_index(sa_cx_ystr seg,
                                            int64_t *out) {
  if (seg.n == 0) return 0;
  for (uint64_t i = 0; i < seg.n; i++)
    if (seg.s[i] < '0' || seg.s[i] > '9') return 0;
  uint64_t v = 0;
  for (uint64_t i = 0; i < seg.n; i++) {
    uint64_t d = (uint64_t)(seg.s[i] - '0');
    if (v > (9223372036854775807ULL - d) / 10) return 0;
    v = v * 10 + d;
  }
  *out = (int64_t)v;
  return 1;
}
typedef struct {
  sa_cx_ystr *segs;
  uint64_t n;
} sa_cx_ysegs;
static SA_UNUSED sa_cx_ysegs sa_cx_yaml_split_path(const char *path,
                                                   uint64_t plen) {
  sa_cx_ysegs g;
  g.segs = 0;
  g.n = 0;
  uint64_t cap = 0;
  uint64_t pos = 0;
  for (;;) {
    uint64_t e = pos;
    while (e < plen && path[e] != '.') e++;
    if (g.n == cap) {
      cap = cap ? cap * 2 : 8;
      g.segs = realloc(g.segs, cap * sizeof(sa_cx_ystr));
    }
    g.segs[g.n++] = sa_cx_ystr_of(path + pos, e - pos);
    if (e >= plen) break;
    pos = e + 1;
  }
  return g;
}
static SA_UNUSED sa_cx_yval *sa_cx_yaml_resolve(sa_cx_yval *root,
                                                const char *path,
                                                uint64_t plen) {
  if (plen == 0) return root;
  sa_cx_ysegs g = sa_cx_yaml_split_path(path, plen);
  sa_cx_yval *cursor = root;
  for (uint64_t i = 0; i < g.n && cursor; i++) {
    if (cursor->k == 7) {
      int64_t at = sa_cx_yfind(cursor, g.segs[i].s, g.segs[i].n);
      cursor = at >= 0 ? cursor->vals[at] : 0;
    } else if (cursor->k == 6) {
      int64_t idx;
      if (sa_cx_yaml_parse_index(g.segs[i], &idx) &&
          idx < (int64_t)cursor->a_n)
        cursor = cursor->a[idx];
      else
        cursor = 0;
    } else {
      cursor = 0;
    }
  }
  return cursor;
}
/* walk parent segments creating tables; 0 ok (parent in out),
   else error code 1/3 */
static SA_UNUSED int32_t sa_cx_yaml_walk_parent(sa_cx_yval *root,
                                                sa_cx_ysegs g,
                                                uint64_t nsegs,
                                                sa_cx_yval **out) {
  sa_cx_yval *cursor = root;
  for (uint64_t i = 0; i < nsegs; i++) {
    if (cursor->k == 7) {
      int64_t at = sa_cx_yfind(cursor, g.segs[i].s, g.segs[i].n);
      if (at >= 0) {
        cursor = cursor->vals[at];
      } else {
        sa_cx_yval *t = sa_cx_ynew(7);
        sa_cx_ytappend(cursor, g.segs[i].s, g.segs[i].n, t);
        cursor = t;
      }
    } else if (cursor->k == 6) {
      int64_t idx;
      if (!sa_cx_yaml_parse_index(g.segs[i], &idx)) return 1;
      if (idx >= (int64_t)cursor->a_n) return 3;
      cursor = cursor->a[idx];
    } else {
      return 1;
    }
  }
  if (cursor->k != 7) return 1;
  *out = cursor;
  return 0;
}
static SA_UNUSED int32_t sa_cx_yaml_set_value(sa_cx_yval *root,
                                              const char *path,
                                              uint64_t plen,
                                              sa_cx_yval *value) {
  if (plen == 0) return 1;
  sa_cx_ysegs g = sa_cx_yaml_split_path(path, plen);
  sa_cx_yval *parent;
  int32_t st = sa_cx_yaml_walk_parent(root, g, g.n - 1, &parent);
  if (st != 0) return st;
  sa_cx_ystr key = g.segs[g.n - 1];
  int64_t at = sa_cx_yfind(parent, key.s, key.n);
  if (at >= 0) parent->vals[at] = value;
  else sa_cx_ytappend(parent, key.s, key.n, value);
  return 0;
}
static SA_UNUSED int32_t sa_cx_yaml_push_value(sa_cx_yval *root,
                                               const char *path,
                                               uint64_t plen,
                                               sa_cx_yval *value) {
  if (plen == 0) return 1;
  sa_cx_yval *existing = sa_cx_yaml_resolve(root, path, plen);
  if (existing && existing->k != 6) return 1;
  sa_cx_ysegs g = sa_cx_yaml_split_path(path, plen);
  sa_cx_yval *parent;
  int32_t st = sa_cx_yaml_walk_parent(root, g, g.n - 1, &parent);
  if (st != 0) return st;
  sa_cx_ystr key = g.segs[g.n - 1];
  int64_t at = sa_cx_yfind(parent, key.s, key.n);
  if (at >= 0) {
    sa_cx_ya_push(parent->vals[at], value);
  } else {
    sa_cx_yval *arr = sa_cx_ynew(6);
    sa_cx_ya_push(arr, value);
    sa_cx_ytappend(parent, key.s, key.n, arr);
  }
  return 0;
}
static SA_UNUSED int32_t sa_cx_yaml_remove_at(sa_cx_yval *root,
                                              const char *path,
                                              uint64_t plen) {
  if (plen == 0) return 1;
  sa_cx_ysegs g = sa_cx_yaml_split_path(path, plen);
  sa_cx_yval *cursor = root;
  for (uint64_t i = 0; i + 1 < g.n; i++) {
    if (cursor->k == 7) {
      int64_t at = sa_cx_yfind(cursor, g.segs[i].s, g.segs[i].n);
      if (at < 0) return 3;
      cursor = cursor->vals[at];
    } else if (cursor->k == 6) {
      int64_t idx;
      if (!sa_cx_yaml_parse_index(g.segs[i], &idx)) return 1;
      if (idx >= (int64_t)cursor->a_n) return 3;
      cursor = cursor->a[idx];
    } else {
      return 1;
    }
  }
  sa_cx_ystr last = g.segs[g.n - 1];
  if (cursor->k == 7) {
    int64_t at = sa_cx_yfind(cursor, last.s, last.n);
    if (at < 0) return 3;
    for (uint64_t i = (uint64_t)at + 1; i < cursor->t_n; i++) {
      cursor->keys[i - 1] = cursor->keys[i];
      cursor->key_lens[i - 1] = cursor->key_lens[i];
      cursor->vals[i - 1] = cursor->vals[i];
    }
    cursor->t_n--;
    return 0;
  }
  if (cursor->k == 6) {
    int64_t idx;
    if (!sa_cx_yaml_parse_index(last, &idx)) return 1;
    if (idx >= (int64_t)cursor->a_n) return 3;
    for (uint64_t i = (uint64_t)idx + 1; i < cursor->a_n; i++)
      cursor->a[i - 1] = cursor->a[i];
    cursor->a_n--;
    return 0;
  }
  return 1;
}
/* ---- stringify / to_json ---- */
static SA_UNUSED int sa_cx_yaml_plain_safe(const char *s, uint64_t n,
                                           int is_key) {
  sa_cx_ystr t = sa_cx_ystr_of(s, n);
  if (n == 0) return 0;
  if (sa_cx_y_is_null(t)) return 0;
  if (sa_cx_ystr_eq(t, "true") || sa_cx_ystr_eq(t, "True") ||
      sa_cx_ystr_eq(t, "TRUE") || sa_cx_ystr_eq(t, "false") ||
      sa_cx_ystr_eq(t, "False") || sa_cx_ystr_eq(t, "FALSE"))
    return 0;
  if (sa_cx_y_int_syntax(t).ok) return 0;
  double f;
  if (sa_cx_y_parse_float(t, &f)) return 0;
  if (is_key && sa_cx_ystr_eq(t, "<<")) return 0;
  char c0 = s[0];
  if (sa_cx_y_is_indicator(c0) || c0 == '\'' || c0 == '"') return 0;
  if ((c0 == '-' || c0 == '?') && (n == 1 || s[1] == ' ')) return 0;
  if (c0 == ':') return 0;
  if (s[0] == ' ' || s[n - 1] == ' ' || s[n - 1] == ':') return 0;
  for (uint64_t i = 0; i < n; i++) {
    unsigned char code = (unsigned char)s[i];
    if (code < 0x20 || code == 0x7F || s[i] == '\t') return 0;
  }
  for (uint64_t i = 0; i + 1 < n; i++) {
    if (s[i] == ':' && s[i + 1] == ' ') return 0;
    if (s[i] == ' ' && s[i + 1] == '#') return 0;
  }
  if (is_key) {
    for (uint64_t i = 0; i < n; i++)
      if (s[i] == ':') return 0;
  }
  return 1;
}
static SA_UNUSED void sa_cx_yaml_write_string(sa_cx_ybuf *b,
                                              const char *s, uint64_t n,
                                              int is_key) {
  if (sa_cx_yaml_plain_safe(s, n, is_key)) {
    sa_cx_ybuf_putn(b, s, n);
    return;
  }
  sa_cx_ybuf_putc(b, '"');
  for (uint64_t i = 0; i < n; i++) {
    char c = s[i];
    unsigned char code = (unsigned char)c;
    if (c == '"') sa_cx_ybuf_puts(b, "\\\"");
    else if (c == '\\') sa_cx_ybuf_puts(b, "\\\\");
    else if (c == '\n') sa_cx_ybuf_puts(b, "\\n");
    else if (c == '\r') sa_cx_ybuf_puts(b, "\\r");
    else if (c == '\t') sa_cx_ybuf_puts(b, "\\t");
    else if (c == '\0') sa_cx_ybuf_puts(b, "\\0");
    else if (code < 0x20 || code == 0x7F) {
      char tmp[8];
      snprintf(tmp, sizeof tmp, "\\x%02X", code);
      sa_cx_ybuf_puts(b, tmp);
    } else sa_cx_ybuf_putc(b, c);
  }
  sa_cx_ybuf_putc(b, '"');
}
static SA_UNUSED int sa_cx_yaml_f64_text(sa_cx_ybuf *b, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof bits);
  uint64_t mag = bits & 0x7fffffffffffffffULL;
  if (mag >= 0x7ff0000000000000ULL) return 0;
  double av;
  memcpy(&av, &mag, sizeof av);
  char etxt[64];
  int ndig = 17;
  for (int d = 1; d <= 17; d++) {
    snprintf(etxt, sizeof etxt, "%.*e", d - 1, av);
    double back = strtod(etxt, 0);
    uint64_t bb;
    memcpy(&bb, &back, sizeof bb);
    if (bb == mag) { ndig = d; break; }
  }
  if (ndig == 17) snprintf(etxt, sizeof etxt, "%.16e", av);
  char digits[24];
  int n = 0;
  const char *p = etxt;
  while (*p && *p != 'e') {
    if (*p != '.') digits[n++] = *p;
    p++;
  }
  int exp10 = atoi(p + 1);
  while (n > 1 && digits[n - 1] == '0') n--;
  if (bits >> 63) sa_cx_ybuf_putc(b, '-');
  if (exp10 >= n - 1) {
    for (int i = 0; i < n; i++) sa_cx_ybuf_putc(b, digits[i]);
    for (int i = 0; i < exp10 - (n - 1); i++) sa_cx_ybuf_putc(b, '0');
  } else if (exp10 >= 0) {
    for (int i = 0; i <= exp10; i++) sa_cx_ybuf_putc(b, digits[i]);
    sa_cx_ybuf_putc(b, '.');
    for (int i = exp10 + 1; i < n; i++) sa_cx_ybuf_putc(b, digits[i]);
  } else {
    sa_cx_ybuf_puts(b, "0.");
    for (int i = 0; i < -exp10 - 1; i++) sa_cx_ybuf_putc(b, '0');
    for (int i = 0; i < n; i++) sa_cx_ybuf_putc(b, digits[i]);
  }
  return 1;
}
static SA_UNUSED void sa_cx_yaml_write_float(sa_cx_ybuf *b, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof bits);
  uint64_t mag = bits & 0x7fffffffffffffffULL;
  if (mag > 0x7ff0000000000000ULL) {
    sa_cx_ybuf_puts(b, ".nan");
  } else if (mag == 0x7ff0000000000000ULL) {
    sa_cx_ybuf_puts(b, bits >> 63 ? "-.inf" : ".inf");
  } else {
    sa_cx_ybuf text = {0, 0, 0};
    if (sa_cx_yaml_f64_text(&text, v)) {
      int has_dot = 0;
      for (uint64_t i = 0; i < text.n; i++)
        if (text.s[i] == '.' || text.s[i] == 'e' || text.s[i] == 'E')
          has_dot = 1;
      sa_cx_ybuf_putn(b, text.s, text.n);
      if (!has_dot) sa_cx_ybuf_puts(b, ".0");
    } else {
      sa_cx_ybuf_puts(b, ".nan");
    }
    free(text.s);
  }
}
static SA_UNUSED void sa_cx_yaml_write_scalar(sa_cx_ybuf *b,
                                              sa_cx_yval *v) {
  char tmp[32];
  switch (v->k) {
    case 2: sa_cx_ybuf_puts(b, v->b ? "true" : "false"); break;
    case 3:
      snprintf(tmp, sizeof tmp, "%lld", (long long)v->i);
      sa_cx_ybuf_puts(b, tmp);
      break;
    case 4: sa_cx_yaml_write_float(b, v->f); break;
    case 5: sa_cx_yaml_write_string(b, v->s, v->s_len, 0); break;
    case 6: sa_cx_ybuf_puts(b, "[]"); break;
    case 7: sa_cx_ybuf_puts(b, "{}"); break;
    default: sa_cx_ybuf_puts(b, "null"); break;
  }
}
static SA_UNUSED void sa_cx_yaml_emit_mapping(sa_cx_ybuf *b,
                                              sa_cx_yval *table,
                                              int indent);
static SA_UNUSED void sa_cx_yaml_emit_sequence(sa_cx_ybuf *b,
                                               sa_cx_yval *arr,
                                               int indent) {
  for (uint64_t i = 0; i < arr->a_n; i++) {
    sa_cx_yval *item = arr->a[i];
    for (int x = 0; x < indent; x++) sa_cx_ybuf_putc(b, ' ');
    if (item->k == 7) {
      if (item->t_n == 0) {
        sa_cx_ybuf_puts(b, "- {}\n");
      } else {
        sa_cx_ybuf_puts(b, "-\n");
        sa_cx_yaml_emit_mapping(b, item, indent + 2);
      }
    } else if (item->k == 6) {
      if (item->a_n == 0) {
        sa_cx_ybuf_puts(b, "- []\n");
      } else {
        sa_cx_ybuf_puts(b, "-\n");
        sa_cx_yaml_emit_sequence(b, item, indent + 2);
      }
    } else {
      sa_cx_ybuf_puts(b, "- ");
      sa_cx_yaml_write_scalar(b, item);
      sa_cx_ybuf_putc(b, '\n');
    }
  }
}
static SA_UNUSED void sa_cx_yaml_emit_mapping(sa_cx_ybuf *b,
                                              sa_cx_yval *table,
                                              int indent) {
  for (uint64_t i = 0; i < table->t_n; i++) {
    sa_cx_yval *v = table->vals[i];
    for (int x = 0; x < indent; x++) sa_cx_ybuf_putc(b, ' ');
    sa_cx_yaml_write_string(b, table->keys[i], table->key_lens[i], 1);
    sa_cx_ybuf_putc(b, ':');
    if (v->k == 7) {
      if (v->t_n == 0) {
        sa_cx_ybuf_puts(b, " {}\n");
      } else {
        sa_cx_ybuf_putc(b, '\n');
        sa_cx_yaml_emit_mapping(b, v, indent + 2);
      }
    } else if (v->k == 6) {
      if (v->a_n == 0) {
        sa_cx_ybuf_puts(b, " []\n");
      } else {
        sa_cx_ybuf_putc(b, '\n');
        sa_cx_yaml_emit_sequence(b, v, indent + 2);
      }
    } else {
      sa_cx_ybuf_putc(b, ' ');
      sa_cx_yaml_write_scalar(b, v);
      sa_cx_ybuf_putc(b, '\n');
    }
  }
}
static SA_UNUSED sa_cx_ybuf sa_cx_yaml_stringify_doc(sa_cx_yval *root) {
  sa_cx_ybuf b = {0, 0, 0};
  if (root->k == 7) {
    if (root->t_n == 0) sa_cx_ybuf_puts(&b, "{}\n");
    else sa_cx_yaml_emit_mapping(&b, root, 0);
  } else if (root->k == 6) {
    if (root->a_n == 0) sa_cx_ybuf_puts(&b, "[]\n");
    else sa_cx_yaml_emit_sequence(&b, root, 0);
  } else {
    sa_cx_yaml_write_scalar(&b, root);
    sa_cx_ybuf_putc(&b, '\n');
  }
  return b;
}
static SA_UNUSED void sa_cx_yaml_write_json_string(sa_cx_ybuf *b,
                                                   const char *s,
                                                   uint64_t n) {
  sa_cx_ybuf_putc(b, '"');
  for (uint64_t i = 0; i < n; i++) {
    char c = s[i];
    unsigned char code = (unsigned char)c;
    if (c == '"') sa_cx_ybuf_puts(b, "\\\"");
    else if (c == '\\') sa_cx_ybuf_puts(b, "\\\\");
    else if (c == '\n') sa_cx_ybuf_puts(b, "\\n");
    else if (c == '\r') sa_cx_ybuf_puts(b, "\\r");
    else if (c == '\t') sa_cx_ybuf_puts(b, "\\t");
    else if (c == '\b') sa_cx_ybuf_puts(b, "\\b");
    else if (c == '\f') sa_cx_ybuf_puts(b, "\\f");
    else if (code < 0x20) {
      char tmp[8];
      snprintf(tmp, sizeof tmp, "\\u%04X", code);
      sa_cx_ybuf_puts(b, tmp);
    } else sa_cx_ybuf_putc(b, c);
  }
  sa_cx_ybuf_putc(b, '"');
}
/* returns 0 on non-finite float */
static SA_UNUSED int sa_cx_yaml_emit_json(sa_cx_ybuf *b,
                                          sa_cx_yval *v) {
  char tmp[32];
  switch (v->k) {
    case 1: sa_cx_ybuf_puts(b, "null"); return 1;
    case 2: sa_cx_ybuf_puts(b, v->b ? "true" : "false"); return 1;
    case 3:
      snprintf(tmp, sizeof tmp, "%lld", (long long)v->i);
      sa_cx_ybuf_puts(b, tmp);
      return 1;
    case 4: {
      uint64_t bits;
      memcpy(&bits, &v->f, sizeof bits);
      if ((bits & 0x7fffffffffffffffULL) >= 0x7ff0000000000000ULL)
        return 0;
      sa_cx_yaml_write_float(b, v->f);
      return 1;
    }
    case 5:
      sa_cx_yaml_write_json_string(b, v->s, v->s_len);
      return 1;
    case 6:
      sa_cx_ybuf_putc(b, '[');
      for (uint64_t i = 0; i < v->a_n; i++) {
        if (i > 0) sa_cx_ybuf_putc(b, ',');
        if (!sa_cx_yaml_emit_json(b, v->a[i])) return 0;
      }
      sa_cx_ybuf_putc(b, ']');
      return 1;
    case 7:
      sa_cx_ybuf_putc(b, '{');
      for (uint64_t i = 0; i < v->t_n; i++) {
        if (i > 0) sa_cx_ybuf_putc(b, ',');
        sa_cx_yaml_write_json_string(b, v->keys[i], v->key_lens[i]);
        sa_cx_ybuf_putc(b, ':');
        if (!sa_cx_yaml_emit_json(b, v->vals[i])) return 0;
      }
      sa_cx_ybuf_putc(b, '}');
      return 1;
    default:
      return 0;
  }
}
/* ---- dispatch entry points ---- */
static SA_UNUSED sa_cx_yaml_doc *sa_cx_yaml_find_doc(uint64_t h) {
  for (uint64_t i = 0; i < sa_cx_yaml_docs_n; i++)
    if (sa_cx_yaml_docs[i].alive && sa_cx_yaml_docs[i].h == h)
      return &sa_cx_yaml_docs[i];
  return 0;
}
static SA_UNUSED uint64_t sa_cx_yaml_register(sa_cx_yval *root) {
  sa_cx_yaml_docs = realloc(
      sa_cx_yaml_docs, (sa_cx_yaml_docs_n + 1) * sizeof(sa_cx_yaml_doc));
  uint64_t h = sa_nh_alloc();
  sa_cx_yaml_docs[sa_cx_yaml_docs_n].h = h;
  sa_cx_yaml_docs[sa_cx_yaml_docs_n].alive = 1;
  sa_cx_yaml_docs[sa_cx_yaml_docs_n].root = root;
  sa_cx_yaml_docs_n++;
  return h;
}
static SA_UNUSED char *sa_cx_yaml_snapshot(void *ptr, int64_t len,
                                           uint64_t *n_out) {
  uint64_t n = len > 0 ? (uint64_t)len : 0;
  *n_out = n;
  return sa_cx_ydup(ptr ? (const char *)ptr : "", n);
}
/* parse one document; index_flag/index for parse_at.  Returns the
   handle or 0 with sa_cx_yaml_err set (or cleared for the
   negative-index exception path the interpreter swallows). */
static SA_UNUSED uint64_t sa_cx_yaml_parse_common(void *bytes,
                                                  uint64_t len_slot,
                                                  int index_flag,
                                                  int64_t index) {
  sa_cx_yaml_set_err("", 0);
  int64_t len = (int64_t)len_slot;
  if (len < 0 || (len > 0 && !bytes)) {
    sa_cx_yaml_set_err("yaml: invalid argument (null bytes)", 35);
    return 0;
  }
  uint64_t n;
  char *data = sa_cx_yaml_snapshot(bytes, len, &n);
  sa_cx_yparser p;
  memset(&p, 0, sizeof p);
  sa_cx_yparser *saved = sa_cx_y_cur;
  sa_cx_y_cur = &p;
  sa_cx_yjmp j;
  j.prev = 0;
  p.jmp = &j;
  int code = setjmp(j.buf);
  if (code != 0) {
    sa_cx_y_cur = saved;
    if (code == 2) sa_cx_yaml_set_err("", 0);
    free(data);
    return 0;
  }
  sa_cx_yline *lines;
  uint64_t nlines;
  sa_cx_yrange *ranges;
  uint64_t nranges;
  sa_cx_y_split_documents(&p, data, n, &lines, &nlines, &ranges,
                          &nranges);
  if (index_flag && index >= (int64_t)nranges) {
    char tmp[128];
    int m = snprintf(
        tmp, sizeof tmp,
        "yaml: document index %lld out of range (%llu document(s) in stream)",
        (long long)index, (unsigned long long)nranges);
    sa_cx_yaml_set_err(tmp, (uint64_t)m);
    sa_cx_y_cur = saved;
    free(data);
    return 0;
  }
  sa_cx_yval *root;
  if (nranges == 0) {
    root = sa_cx_ynull();
  } else if (index_flag && index < 0) {
    /* interpreter List.nth raises, dispatch swallows: 0, err "" */
    sa_cx_y_cur = saved;
    free(data);
    return 0;
  } else {
    uint64_t which = index_flag ? (uint64_t)index : 0;
    p.lines = lines;
    p.nlines = nlines;
    p.end = ranges[which].end;
    p.pos = ranges[which].start;
    root = sa_cx_y_parse_root(&p);
  }
  sa_cx_y_cur = saved;
  free(data);
  return sa_cx_yaml_register(root);
}
static SA_UNUSED uint64_t sa_cx_yaml_parse(void *bytes,
                                           uint64_t len_slot) {
  return sa_cx_yaml_parse_common(bytes, len_slot, 0, 0);
}
static SA_UNUSED uint64_t sa_cx_yaml_parse_at(void *bytes,
                                              uint64_t len_slot,
                                              uint64_t index_slot) {
  return sa_cx_yaml_parse_common(bytes, len_slot, 1,
                                 (int64_t)index_slot);
}
static SA_UNUSED int32_t sa_cx_yaml_count_documents(void *bytes,
                                                    uint64_t len_slot,
                                                    void *out) {
  sa_cx_yaml_set_err("", 0);
  if (!out) return 1;
  *(uint64_t *)out = 0;
  int64_t len = (int64_t)len_slot;
  if (len < 0 || (len > 0 && !bytes)) return 1;
  uint64_t n;
  char *data = sa_cx_yaml_snapshot(bytes, len, &n);
  sa_cx_yparser p;
  memset(&p, 0, sizeof p);
  sa_cx_yparser *saved = sa_cx_y_cur;
  sa_cx_y_cur = &p;
  sa_cx_yjmp j;
  j.prev = 0;
  p.jmp = &j;
  int code = setjmp(j.buf);
  if (code != 0) {
    sa_cx_y_cur = saved;
    if (code == 2) sa_cx_yaml_set_err("", 0);
    free(data);
    return 1;
  }
  sa_cx_yline *lines;
  uint64_t nlines;
  sa_cx_yrange *ranges;
  uint64_t nranges;
  sa_cx_y_split_documents(&p, data, n, &lines, &nlines, &ranges,
                          &nranges);
  sa_cx_y_cur = saved;
  free(data);
  *(uint64_t *)out = nranges;
  return 0;
}
static SA_UNUSED int32_t sa_cx_yaml_free_doc(uint64_t h) {
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  d->alive = 0;
  return 0;
}
static SA_UNUSED int32_t sa_cx_yaml_last_error(void *out_ptr,
                                               void *out_len) {
  if (!out_ptr || !out_len) return 1;
  if (sa_cx_yaml_err_len == 0) {
    *(void **)out_ptr = 0;
    *(uint64_t *)out_len = 0;
    return 3;
  }
  sa_cx_yaml_out_str(out_ptr, out_len, sa_cx_yaml_err,
                     sa_cx_yaml_err_len);
  return 0;
}
static SA_UNUSED int32_t sa_cx_yaml_kind(uint64_t h, void *path,
                                         uint64_t plen_slot,
                                         void *out) {
  if (!out) return 1;
  uint32_t zero32 = 0;
  memcpy(out, &zero32, 4);
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen < 0 || (plen > 0 && !path)) return 1;
  uint64_t n;
  char *pcopy = sa_cx_yaml_snapshot(path, plen, &n);
  sa_cx_yval *v = sa_cx_yaml_resolve(d->root, pcopy, n);
  free(pcopy);
  if (!v) return 3;
  uint32_t kind = (uint32_t)v->k;
  memcpy(out, &kind, 4);
  return 0;
}
static SA_UNUSED int32_t sa_cx_yaml_get_string(uint64_t h, void *path,
                                               uint64_t plen_slot,
                                               void *out_ptr,
                                               void *out_len) {
  if (!out_ptr || !out_len) return 1;
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen < 0 || (plen > 0 && !path)) return 1;
  uint64_t n;
  char *pcopy = sa_cx_yaml_snapshot(path, plen, &n);
  sa_cx_yval *v = sa_cx_yaml_resolve(d->root, pcopy, n);
  free(pcopy);
  if (!v) return 3;
  if (v->k != 5) return 1;
  sa_cx_yaml_out_str(out_ptr, out_len, v->s, v->s_len);
  return 0;
}
/* which: 0 get_i64, 1 get_f64, 2 get_bool, 3 array_len,
   4 table_len */
static SA_UNUSED int32_t sa_cx_yaml_get_scalar(int which, uint64_t h,
                                               void *path,
                                               uint64_t plen_slot,
                                               void *out) {
  if (!out) return 1;
  if (which == 1) {
    double z = 0.0;
    memcpy(out, &z, 8);
  } else if (which == 2) {
    uint32_t z = 0;
    memcpy(out, &z, 4);
  } else {
    *(uint64_t *)out = 0;
  }
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen < 0 || (plen > 0 && !path)) return 1;
  uint64_t n;
  char *pcopy = sa_cx_yaml_snapshot(path, plen, &n);
  sa_cx_yval *v = sa_cx_yaml_resolve(d->root, pcopy, n);
  free(pcopy);
  if (!v) return 3;
  switch (which) {
    case 0:
      if (v->k != 3) return 1;
      *(int64_t *)out = v->i;
      return 0;
    case 1:
      if (v->k != 4) return 1;
      memcpy(out, &v->f, 8);
      return 0;
    case 2: {
      if (v->k != 2) return 1;
      uint32_t b = v->b ? 1 : 0;
      memcpy(out, &b, 4);
      return 0;
    }
    case 3:
      if (v->k != 6) return 1;
      *(uint64_t *)out = v->a_n;
      return 0;
    default:
      if (v->k != 7) return 1;
      *(uint64_t *)out = v->t_n;
      return 0;
  }
}
/* which: 0 array_get_string, 1 table_key_at */
static SA_UNUSED int32_t sa_cx_yaml_array_get_string(
    int which, uint64_t h, void *path, uint64_t plen_slot,
    uint64_t index_slot, void *out_ptr, void *out_len) {
  if (!out_ptr || !out_len) return 1;
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen < 0 || (plen > 0 && !path)) return 1;
  uint64_t n;
  char *pcopy = sa_cx_yaml_snapshot(path, plen, &n);
  sa_cx_yval *v = sa_cx_yaml_resolve(d->root, pcopy, n);
  free(pcopy);
  if (!v) return 3;
  int64_t idx = (int64_t)index_slot;
  if (which == 1) {
    if (v->k != 7) return 1;
    if (idx < 0 || idx >= (int64_t)v->t_n) return 3;
    sa_cx_yaml_out_str(out_ptr, out_len, v->keys[idx],
                       v->key_lens[idx]);
    return 0;
  }
  if (v->k != 6) return 1;
  if (idx < 0 || idx >= (int64_t)v->a_n) return 3;
  sa_cx_yval *item = v->a[idx];
  if (item->k != 5) return 1;
  sa_cx_yaml_out_str(out_ptr, out_len, item->s, item->s_len);
  return 0;
}
static SA_UNUSED int32_t sa_cx_yaml_array_get_i64(uint64_t h, void *path,
                                                  uint64_t plen_slot,
                                                  uint64_t index_slot,
                                                  void *out) {
  if (!out) return 1;
  *(int64_t *)out = 0;
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen < 0 || (plen > 0 && !path)) return 1;
  uint64_t n;
  char *pcopy = sa_cx_yaml_snapshot(path, plen, &n);
  sa_cx_yval *v = sa_cx_yaml_resolve(d->root, pcopy, n);
  free(pcopy);
  if (!v) return 3;
  if (v->k != 6) return 1;
  int64_t idx = (int64_t)index_slot;
  if (idx < 0 || idx >= (int64_t)v->a_n) return 3;
  sa_cx_yval *item = v->a[idx];
  if (item->k != 3) return 1;
  *(int64_t *)out = item->i;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_yaml_new_doc(void) {
  sa_cx_yaml_set_err("", 0);
  return sa_cx_yaml_register(sa_cx_ynew(7));
}
/* push: 0 set, 1 array_push */
static SA_UNUSED int32_t sa_cx_yaml_set_text(int push, uint64_t h,
                                             void *path,
                                             uint64_t plen_slot,
                                             void *value,
                                             uint64_t vlen_slot) {
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  int64_t vlen = (int64_t)vlen_slot;
  if (plen < 0 || (plen > 0 && !path)) return 1;
  if (vlen < 0 || (vlen > 0 && !value)) return 1;
  uint64_t n, vn;
  char *pcopy = sa_cx_yaml_snapshot(path, plen, &n);
  char *vcopy = sa_cx_yaml_snapshot(value, vlen, &vn);
  sa_cx_yval *v = sa_cx_ynew(5);
  v->s = vcopy;
  v->s_len = vn;
  int32_t r = push ? sa_cx_yaml_push_value(d->root, pcopy, n, v)
                   : sa_cx_yaml_set_value(d->root, pcopy, n, v);
  free(pcopy);
  return r;
}
/* which: 0 i64, 1 f64, 2 bool, 3 null, 4 table */
static SA_UNUSED int32_t sa_cx_yaml_set_scalar(int push, int which,
                                               uint64_t h, void *path,
                                               uint64_t plen_slot,
                                               int64_t iv, double fv) {
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen < 0 || (plen > 0 && !path)) return 1;
  uint64_t n;
  char *pcopy = sa_cx_yaml_snapshot(path, plen, &n);
  sa_cx_yval *v;
  switch (which) {
    case 0: v = sa_cx_ynew(3); v->i = iv; break;
    case 1: v = sa_cx_ynew(4); v->f = fv; break;
    case 2:
      v = sa_cx_ynew(2);
      v->b = ((uint64_t)iv & 0xFFFFFFFFULL) != 0;
      break;
    case 4: v = sa_cx_ynew(7); break;
    default: v = sa_cx_ynew(1); break;
  }
  int32_t r = push ? sa_cx_yaml_push_value(d->root, pcopy, n, v)
                   : sa_cx_yaml_set_value(d->root, pcopy, n, v);
  free(pcopy);
  return r;
}
static SA_UNUSED int32_t sa_cx_yaml_remove(uint64_t h, void *path,
                                           uint64_t plen_slot) {
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  int64_t plen = (int64_t)plen_slot;
  if (plen < 0 || (plen > 0 && !path)) return 1;
  uint64_t n;
  char *pcopy = sa_cx_yaml_snapshot(path, plen, &n);
  int32_t r = sa_cx_yaml_remove_at(d->root, pcopy, n);
  free(pcopy);
  return r;
}
/* which: 0 stringify, 1 to_json */
static SA_UNUSED int32_t sa_cx_yaml_stringify(int which, uint64_t h,
                                              void *out_ptr,
                                              void *out_len) {
  if (!out_ptr || !out_len) return 1;
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  sa_cx_yaml_doc *d = sa_cx_yaml_find_doc(h);
  if (!d) return 2;
  if (which == 0) {
    sa_cx_ybuf b = sa_cx_yaml_stringify_doc(d->root);
    sa_cx_yaml_out_str(out_ptr, out_len, b.s ? b.s : "", b.n);
    free(b.s);
    return 0;
  }
  sa_cx_ybuf b = {0, 0, 0};
  if (!sa_cx_yaml_emit_json(&b, d->root)) {
    free(b.s);
    sa_cx_yaml_set_err(
        "yaml: non-finite number cannot be represented in JSON", 53);
    return 1;
  }
  sa_cx_yaml_out_str(out_ptr, out_len, b.s ? b.s : "", b.n);
  free(b.s);
  return 0;
}
|};
  if compress_present then emit {|/* F-class compress whole-family core helpers (inventory order 1):
   all 6 sa_std_compress_* names mirrored from lib/interp.ml
   stored-block gzip/zlib/deflate (fmt 1/2/3, fmt 4 returns 8,
   other fmt 1; no -lz, the byte form differs from zlib).
   Buffer handles come from the shared next_handle counter
   (base 100000, append-only, never reused) shared with
   multipart/toml/yaml.  Free marks the entry dead and retains
   its bytes (interpreter intern_text pointers survive free);
   buffer_data on a miss or dead handle is null, buffer_len 0,
   buffer_free 2.  The decoder mirrors the interpreter
   leniency exactly: NLEN unchecked, header bits above BTYPE
   ignored, trailing bytes after the final block ignored, zlib
   header and adler unchecked, gzip crc/isize unchecked, and
   Huffman (BTYPE != 0) streams rejected with 1. */
typedef struct {
  uint64_t h;
  char *data;
  uint64_t len;
  int alive;
} sa_cx_comp_buf;
static sa_cx_comp_buf *sa_cx_comp_bufs SA_UNUSED;
static uint64_t sa_cx_comp_bufs_n SA_UNUSED;
static SA_UNUSED sa_cx_comp_buf *sa_cx_comp_find(uint64_t h) {
  for (uint64_t i = 0; i < sa_cx_comp_bufs_n; i++)
    if (sa_cx_comp_bufs[i].alive && sa_cx_comp_bufs[i].h == h)
      return &sa_cx_comp_bufs[i];
  return 0;
}
static SA_UNUSED uint64_t sa_cx_comp_new(const char *data, uint64_t len) {
  sa_cx_comp_bufs = realloc(sa_cx_comp_bufs,
                            (size_t)(sa_cx_comp_bufs_n + 1) *
                                sizeof *sa_cx_comp_bufs);
  sa_cx_comp_buf *b = &sa_cx_comp_bufs[sa_cx_comp_bufs_n++];
  b->h = sa_nh_alloc();
  b->data = malloc((size_t)(len + 1));
  if (len) memcpy(b->data, data, (size_t)len);
  b->data[len] = 0;
  b->len = len;
  b->alive = 1;
  return b->h;
}
static SA_UNUSED uint32_t sa_cx_comp_crc32(const unsigned char *data,
                                           uint64_t len) {
  uint32_t crc = 0xFFFFFFFFu;
  for (uint64_t i = 0; i < len; i++) {
    crc ^= data[i];
    for (int k = 0; k < 8; k++)
      crc = (crc >> 1) ^ (0xEDB88320u & (uint32_t)(-(int32_t)(crc & 1u)));
  }
  return crc ^ 0xFFFFFFFFu;
}
static SA_UNUSED uint32_t sa_cx_comp_adler32(const unsigned char *data,
                                             uint64_t len) {
  uint32_t a = 1, b = 0;
  for (uint64_t i = 0; i < len; i++) {
    a = (a + data[i]) % 65521u;
    b = (b + a) % 65521u;
  }
  return (b << 16) | a;
}
/* stored-block deflate; returns malloc'd bytes, length via out_len */
static SA_UNUSED char *sa_cx_comp_stored(const char *data, uint64_t len,
                                         uint64_t *out_len) {
  uint64_t cap = len + 5 * (len / 65535 + 1);
  char *buf = malloc((size_t)cap);
  uint64_t pos = 0, o = 0;
  for (;;) {
    uint64_t chunk = len - pos > 65535 ? 65535 : len - pos;
    int last = pos + chunk >= len;
    buf[o++] = (char)(last ? 1 : 0);
    buf[o++] = (char)(chunk & 0xFF);
    buf[o++] = (char)((chunk >> 8) & 0xFF);
    uint64_t nchunk = ~chunk;
    buf[o++] = (char)(nchunk & 0xFF);
    buf[o++] = (char)((nchunk >> 8) & 0xFF);
    if (chunk) memcpy(buf + o, data + pos, (size_t)chunk);
    o += chunk;
    pos += chunk;
    if (last) break;
  }
  *out_len = o;
  return buf;
}
/* stored-block deflate decode from start; 0 ok (malloc'd bytes via
   out/out_len), -1 on the interpreter Deflate_error conditions */
static SA_UNUSED int sa_cx_comp_unstored(const unsigned char *data,
                                         uint64_t len, uint64_t start,
                                         char **out, uint64_t *out_len) {
  uint64_t cap = len ? len : 1, o = 0, pos = start;
  char *buf = malloc((size_t)cap);
  for (;;) {
    if (pos + 5 > len) { free(buf); return -1; }
    unsigned hdr = data[pos];
    if (((hdr >> 1) & 3) != 0) { free(buf); return -1; }
    uint64_t blen = data[pos + 1] | ((uint64_t)data[pos + 2] << 8);
    if (pos + 5 + blen > len) { free(buf); return -1; }
    if (o + blen > cap) {
      cap = (o + blen) * 2;
      buf = realloc(buf, (size_t)cap);
    }
    if (blen) memcpy(buf + o, data + pos + 5, (size_t)blen);
    o += blen;
    pos += 5 + blen;
    if (hdr & 1) break;
  }
  *out = buf;
  *out_len = o;
  return 0;
}
static SA_UNUSED int32_t sa_cx_comp_supported(void *out) {
  if (!out) return 1;
  *(uint32_t *)out = 1;
  return 0;
}
static SA_UNUSED int32_t sa_cx_comp_encode(int64_t fmt, void *data,
                                           int64_t len, void *out) {
  if (fmt == 4) return 8;
  if (fmt < 1 || fmt > 3) return 1;
  if (!out) return 1;
  /* interpreter bytes_of_ptr: len <= 0 (as int64) is empty */
  uint64_t n = len > 0 ? (uint64_t)len : 0;
  if (n && !data) return 1;
  const char *src = n ? (const char *)data : "";
  uint64_t body_len;
  char *body = sa_cx_comp_stored(src, n, &body_len);
  char *full;
  uint64_t full_len;
  if (fmt == 3) {
    full = body;
    full_len = body_len;
  } else if (fmt == 1) {
    static const unsigned char hdr[10] = {0x1F, 0x8B, 8, 0, 0,
                                          0,    0,    0, 0, 0xFF};
    uint32_t crc = sa_cx_comp_crc32((const unsigned char *)src, n);
    uint32_t isize = (uint32_t)n;
    full_len = 10 + body_len + 8;
    full = malloc((size_t)full_len);
    memcpy(full, hdr, 10);
    memcpy(full + 10, body, (size_t)body_len);
    for (int i = 0; i < 4; i++) {
      full[10 + body_len + i] = (char)((crc >> (8 * i)) & 0xFF);
      full[10 + body_len + 4 + i] = (char)((isize >> (8 * i)) & 0xFF);
    }
    free(body);
  } else {
    uint32_t adler = sa_cx_comp_adler32((const unsigned char *)src, n);
    full_len = 2 + body_len + 4;
    full = malloc((size_t)full_len);
    full[0] = 0x78;
    full[1] = 0x01;
    memcpy(full + 2, body, (size_t)body_len);
    for (int i = 0; i < 4; i++)
      full[2 + body_len + i] = (char)((adler >> (8 * (3 - i))) & 0xFF);
    free(body);
  }
  *(uint64_t *)out = sa_cx_comp_new(full, full_len);
  free(full);
  return 0;
}
static SA_UNUSED int32_t sa_cx_comp_decode(int64_t fmt, void *data,
                                           int64_t len, void *out) {
  if (fmt == 4) return 8;
  if (fmt < 1 || fmt > 3) return 1;
  if (!out) return 1;
  uint64_t n = len > 0 ? (uint64_t)len : 0;
  if (n && !data) return 1;
  const unsigned char *src = (const unsigned char *)data;
  char *plain = 0;
  uint64_t plain_len = 0;
  int rc;
  if (fmt == 3) {
    rc = sa_cx_comp_unstored(src, n, 0, &plain, &plain_len);
  } else if (fmt == 2) {
    if (n < 2) return 1;
    rc = sa_cx_comp_unstored(src, n, 2, &plain, &plain_len);
  } else {
    if (n < 18 || src[0] != 0x1F || src[1] != 0x8B || src[2] != 8)
      return 1;
    unsigned flg = src[3];
    uint64_t pos = 10;
    if (flg & 4) {
      if (pos + 2 > n) return 1;
      uint64_t xlen = src[pos] | ((uint64_t)src[pos + 1] << 8);
      pos += 2 + xlen;
    }
    if (flg & 8) {
      while (pos < n && src[pos] != 0) pos++;
      pos++;
    }
    if (flg & 16) {
      while (pos < n && src[pos] != 0) pos++;
      pos++;
    }
    if (flg & 2) pos += 2;
    if (pos > n) return 1;
    rc = sa_cx_comp_unstored(src, n, pos, &plain, &plain_len);
  }
  if (rc != 0) return 1;
  *(uint64_t *)out = sa_cx_comp_new(plain, plain_len);
  free(plain);
  return 0;
}
static SA_UNUSED void *sa_cx_comp_buffer_data(uint64_t h) {
  sa_cx_comp_buf *b = sa_cx_comp_find(h);
  return b ? (void *)b->data : (void *)0;
}
static SA_UNUSED uint64_t sa_cx_comp_buffer_len(uint64_t h) {
  sa_cx_comp_buf *b = sa_cx_comp_find(h);
  return b ? b->len : 0;
}
static SA_UNUSED int32_t sa_cx_comp_buffer_free(uint64_t h) {
  sa_cx_comp_buf *b = sa_cx_comp_find(h);
  if (!b) return 2;
  b->alive = 0;
  return 0;
}
|};
  if cookie_present then emit {|/* F-class cookie whole-family core helpers (muse 61117 order 2):
   all 43 sa_cookie_* names mirrored from lib/interp.ml (RFC 6265
   value layer + jar storage model).  Handles come from the
   shared next_handle counter (base 100000, append-only, never
   reused) shared with multipart/toml/yaml/compress; the cookie
   and jar tables are separate, so a handle from one misses in
   the other.  Free marks the entry dead and retains its bytes:
   the interpreter intern_text pointers from the string readings
   survive free, and the intern cache keeps same-text pointer
   identity within the family.  jar_save/jar_load do real file
   IO like the interpreter (Netscape format, strict atomic load,
   16 MiB cap); jar_request_header/jar_store_response read the
   wall clock.  No dependency beyond libc. */
#include <time.h>
typedef struct {
  char *s;
  uint64_t n;
  uint64_t cap;
} sa_cx_ckbuf;
static SA_UNUSED void sa_cx_ckbuf_putn(sa_cx_ckbuf *b, const char *s,
                                       uint64_t n) {
  if (b->n + n + 1 > b->cap) {
    uint64_t cap = b->cap ? b->cap : 32;
    while (cap < b->n + n + 1) cap *= 2;
    b->s = realloc(b->s, (size_t)cap);
    b->cap = cap;
  }
  if (n) memcpy(b->s + b->n, s, (size_t)n);
  b->n += n;
  b->s[b->n] = 0;
}
static SA_UNUSED void sa_cx_ckbuf_putc(sa_cx_ckbuf *b, char c) {
  sa_cx_ckbuf_putn(b, &c, 1);
}
static SA_UNUSED void sa_cx_ckbuf_puts(sa_cx_ckbuf *b, const char *s) {
  sa_cx_ckbuf_putn(b, s, strlen(s));
}
typedef struct {
  char *name;
  uint64_t name_len;
  char *value;
  uint64_t value_len;
  char *domain;
  uint64_t domain_len;
  int has_domain;
  char *path;
  uint64_t path_len;
  int has_path;
  int64_t expires;
  int has_expires;
  int64_t max_age;
  int has_max_age;
  int secure;
  int http_only;
  int partitioned;
  int same_site;
  int host_only;
} sa_cx_cookie;
typedef struct {
  uint64_t h;
  int alive;
  sa_cx_cookie *c;
} sa_cx_cookie_ent;
static sa_cx_cookie_ent *sa_cx_cookies SA_UNUSED;
static uint64_t sa_cx_cookies_n SA_UNUSED;
typedef struct {
  sa_cx_cookie *c;
  uint64_t seq;
} sa_cx_jar_entry;
typedef struct {
  uint64_t h;
  int alive;
  int policy;
  sa_cx_jar_entry *entries;
  uint64_t entries_n;
  uint64_t entries_cap;
  uint64_t next_seq;
} sa_cx_jar;
static sa_cx_jar *sa_cx_jars SA_UNUSED;
static uint64_t sa_cx_jars_n SA_UNUSED;
static char *sa_cx_cookie_err SA_UNUSED;
static uint64_t sa_cx_cookie_err_len SA_UNUSED;
typedef struct {
  char *s;
  uint64_t n;
} sa_cx_cookie_intern_ent;
static sa_cx_cookie_intern_ent *sa_cx_cookie_interns SA_UNUSED;
static uint64_t sa_cx_cookie_interns_n SA_UNUSED;
static SA_UNUSED char *sa_cx_ck_dup(const char *s, uint64_t n) {
  char *copy = malloc((size_t)(n + 1));
  if (n) memcpy(copy, s, (size_t)n);
  copy[n] = 0;
  return copy;
}
static SA_UNUSED char *sa_cx_ck_intern(const char *s, uint64_t n) {
  for (uint64_t i = 0; i < sa_cx_cookie_interns_n; i++)
    if (sa_cx_cookie_interns[i].n == n &&
        (n == 0 || memcmp(sa_cx_cookie_interns[i].s, s, (size_t)n) == 0))
      return sa_cx_cookie_interns[i].s;
  sa_cx_cookie_interns = realloc(
      sa_cx_cookie_interns,
      (size_t)(sa_cx_cookie_interns_n + 1) * sizeof(sa_cx_cookie_intern_ent));
  char *copy = sa_cx_ck_dup(s, n);
  sa_cx_cookie_interns[sa_cx_cookie_interns_n].s = copy;
  sa_cx_cookie_interns[sa_cx_cookie_interns_n].n = n;
  sa_cx_cookie_interns_n++;
  return copy;
}
static SA_UNUSED void sa_cx_ck_set_err(const char *s) {
  free(sa_cx_cookie_err);
  sa_cx_cookie_err_len = strlen(s);
  sa_cx_cookie_err = sa_cx_ck_dup(s, sa_cx_cookie_err_len);
}
static SA_UNUSED void sa_cx_ck_clear_err(void) {
  free(sa_cx_cookie_err);
  sa_cx_cookie_err = 0;
  sa_cx_cookie_err_len = 0;
}
static SA_UNUSED sa_cx_cookie *sa_cx_ck_new(const char *name, uint64_t nlen,
                                            const char *value, uint64_t vlen) {
  sa_cx_cookie *c = calloc(1, sizeof(sa_cx_cookie));
  c->name = sa_cx_ck_dup(name, nlen);
  c->name_len = nlen;
  c->value = sa_cx_ck_dup(value, vlen);
  c->value_len = vlen;
  c->host_only = 1;
  return c;
}
static SA_UNUSED sa_cx_cookie *sa_cx_ck_copy(sa_cx_cookie *c) {
  sa_cx_cookie *d = sa_cx_ck_new(c->name, c->name_len, c->value, c->value_len);
  if (c->has_domain) {
    d->domain = sa_cx_ck_dup(c->domain, c->domain_len);
    d->domain_len = c->domain_len;
    d->has_domain = 1;
  }
  if (c->has_path) {
    d->path = sa_cx_ck_dup(c->path, c->path_len);
    d->path_len = c->path_len;
    d->has_path = 1;
  }
  d->expires = c->expires;
  d->has_expires = c->has_expires;
  d->max_age = c->max_age;
  d->has_max_age = c->has_max_age;
  d->secure = c->secure;
  d->http_only = c->http_only;
  d->partitioned = c->partitioned;
  d->same_site = c->same_site;
  d->host_only = c->host_only;
  return d;
}
static SA_UNUSED uint64_t sa_cx_ck_register(sa_cx_cookie *c) {
  sa_cx_cookies = realloc(sa_cx_cookies,
                          (size_t)(sa_cx_cookies_n + 1) * sizeof(sa_cx_cookie_ent));
  sa_cx_cookie_ent *e = &sa_cx_cookies[sa_cx_cookies_n++];
  e->h = sa_nh_alloc();
  e->alive = 1;
  e->c = c;
  return e->h;
}
static SA_UNUSED sa_cx_cookie_ent *sa_cx_ck_find(uint64_t h) {
  for (uint64_t i = 0; i < sa_cx_cookies_n; i++)
    if (sa_cx_cookies[i].alive && sa_cx_cookies[i].h == h)
      return &sa_cx_cookies[i];
  return 0;
}
static SA_UNUSED sa_cx_jar *sa_cx_jar_find(uint64_t h) {
  for (uint64_t i = 0; i < sa_cx_jars_n; i++)
    if (sa_cx_jars[i].alive && sa_cx_jars[i].h == h) return &sa_cx_jars[i];
  return 0;
}
/* interpreter bytes_of_ptr: len <= 0 (as int64) is empty; the
   null-with-nonzero-length check is the caller's, on the same
   truncated length.  Returns 1 when the argument is usable. */
static SA_UNUSED int sa_cx_ck_bytes(void *ptr, int64_t len, const char **out,
                                    uint64_t *out_len) {
  if (len > 0 && !ptr) return 0;
  *out = len > 0 ? (const char *)ptr : "";
  *out_len = len > 0 ? (uint64_t)len : 0;
  return 1;
}
static SA_UNUSED int sa_cx_ck_is_token_char(unsigned char c) {
  if ((c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z') ||
      (c >= 'a' && c <= 'z'))
    return 1;
  switch (c) {
    case '!': case '#': case '$': case '%': case '&': case '\'':
    case '*': case '+': case '-': case '.': case '^': case '_':
    case '`': case '|': case '~':
      return 1;
    default:
      return 0;
  }
}
static SA_UNUSED int sa_cx_ck_valid_name(const char *s, uint64_t n) {
  if (n == 0) return 0;
  for (uint64_t i = 0; i < n; i++)
    if (!sa_cx_ck_is_token_char((unsigned char)s[i])) return 0;
  return 1;
}
static SA_UNUSED int sa_cx_ck_valid_value(const char *s, uint64_t n) {
  for (uint64_t i = 0; i < n; i++) {
    unsigned int c = (unsigned char)s[i];
    if (!(c == 0x21 || (c >= 0x23 && c <= 0x2b) || (c >= 0x2d && c <= 0x3a) ||
          (c >= 0x3c && c <= 0x5b) || (c >= 0x5d && c <= 0x7e)))
      return 0;
  }
  return 1;
}
/* trim OWS in place by adjusting start/length */
static SA_UNUSED void sa_cx_ck_trim(const char **s, uint64_t *n) {
  while (*n > 0 && ((*s)[0] == ' ' || (*s)[0] == '\t')) {
    (*s)++;
    (*n)--;
  }
  while (*n > 0 && ((*s)[*n - 1] == ' ' || (*s)[*n - 1] == '\t')) (*n)--;
}
static SA_UNUSED unsigned char sa_cx_ck_lower(unsigned char c) {
  return (c >= 'A' && c <= 'Z') ? (unsigned char)(c + 32) : c;
}
static SA_UNUSED int sa_cx_ck_eq_fold(const char *a, uint64_t an,
                                      const char *b, uint64_t bn) {
  if (an != bn) return 0;
  for (uint64_t i = 0; i < an; i++)
    if (sa_cx_ck_lower((unsigned char)a[i]) !=
        sa_cx_ck_lower((unsigned char)b[i]))
      return 0;
  return 1;
}
static SA_UNUSED int sa_cx_ck_is_ctl(unsigned char c) {
  return c < 0x20 || c == 0x7f;
}
static SA_UNUSED int sa_cx_ck_valid_domain(const char *s, uint64_t n) {
  if (n == 0) return 0;
  for (uint64_t i = 0; i < n; i++) {
    unsigned char c = (unsigned char)s[i];
    int alnum = (c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z') ||
                (c >= 'a' && c <= 'z');
    if (!alnum && c != '-' && c != '.' && c != '_') return 0;
  }
  return 1;
}
/* normalize domain: strip one leading dot, validate, lowercase.
   On success returns malloc'd text via out/out_len. */
static SA_UNUSED int sa_cx_ck_normalize_domain(const char *s, uint64_t n,
                                               char **out, uint64_t *out_len) {
  if (n > 0 && s[0] == '.') {
    s++;
    n--;
  }
  if (!sa_cx_ck_valid_domain(s, n)) return 0;
  char *d = sa_cx_ck_dup(s, n);
  for (uint64_t i = 0; i < n; i++) d[i] = (char)sa_cx_ck_lower((unsigned char)d[i]);
  *out = d;
  *out_len = n;
  return 1;
}
static SA_UNUSED int64_t sa_cx_ck_days_from_civil(int64_t y0, int m, int d) {
  int64_t y = m <= 2 ? y0 - 1 : y0;
  int64_t era = y >= 0 ? y / 400 : (y - 399) / 400;
  int64_t yoe = y - era * 400;
  int64_t mp = m > 2 ? m - 3 : m + 9;
  int64_t doy = (153 * mp + 2) / 5 + (d - 1);
  int64_t doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
  return era * 146097 + doe - 719468;
}
static SA_UNUSED void sa_cx_ck_civil_from_days(int64_t z0, int64_t *yy,
                                               int *mm, int *dd) {
  int64_t z = z0 + 719468;
  int64_t era = z >= 0 ? z / 146097 : (z - 146096) / 146097;
  int64_t doe = z - era * 146097;
  int64_t yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  int64_t y = yoe + era * 400;
  int64_t doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
  int64_t mp = (5 * doy + 2) / 153;
  int d = (int)(doy - (153 * mp + 2) / 5 + 1);
  int m = (int)(mp < 10 ? mp + 3 : mp - 9);
  *yy = m <= 2 ? y + 1 : y;
  *mm = m;
  *dd = d;
}
static const char *sa_cx_ck_month_names[12] SA_UNUSED = {
    "jan", "feb", "mar", "apr", "may", "jun",
    "jul", "aug", "sep", "oct", "nov", "dec"};
static SA_UNUSED int sa_cx_ck_is_date_delim(unsigned char c) {
  return c == 0x09 || (c >= 0x20 && c <= 0x2f) || (c >= 0x3b && c <= 0x40) ||
         (c >= 0x5b && c <= 0x60) || (c >= 0x7b && c <= 0x7e);
}
static SA_UNUSED int sa_cx_ck_leading_uint(const char *tok, uint64_t n,
                                           int max_digits, int *value,
                                           uint64_t *digits) {
  int v = 0;
  uint64_t i = 0;
  while (i < n && i < (uint64_t)max_digits && tok[i] >= '0' && tok[i] <= '9') {
    v = v * 10 + (tok[i] - '0');
    i++;
  }
  if (i == 0) return 0;
  *value = v;
  *digits = i;
  return 1;
}
static SA_UNUSED int sa_cx_ck_token_time(const char *tok, uint64_t n, int *h,
                                         int *mi, int *sec) {
  int v;
  uint64_t d;
  if (!sa_cx_ck_leading_uint(tok, n, 2, &v, &d)) return 0;
  *h = v;
  tok += d;
  n -= d;
  if (n == 0 || tok[0] != ':') return 0;
  tok++;
  n--;
  if (!sa_cx_ck_leading_uint(tok, n, 2, &v, &d)) return 0;
  *mi = v;
  tok += d;
  n -= d;
  if (n == 0 || tok[0] != ':') return 0;
  tok++;
  n--;
  if (!sa_cx_ck_leading_uint(tok, n, 2, &v, &d)) return 0;
  *sec = v;
  return 1;
}
/* RFC 6265 5.1.1 cookie-date parser; 0 = not a cookie date */
static SA_UNUSED int sa_cx_ck_parse_date(const char *s, uint64_t n,
                                         int64_t *out) {
  int have_time = 0, have_day = 0, have_month = 0, have_year = 0;
  int th = 0, tmi = 0, tsec = 0, day = 0, month = 0;
  int64_t year = 0;
  uint64_t i = 0;
  while (i < n) {
    while (i < n && sa_cx_ck_is_date_delim((unsigned char)s[i])) i++;
    if (i < n) {
      uint64_t start = i;
      while (i < n && !sa_cx_ck_is_date_delim((unsigned char)s[i])) i++;
      const char *tok = s + start;
      uint64_t tn = i - start;
      int consumed = 0;
      if (!have_time && sa_cx_ck_token_time(tok, tn, &th, &tmi, &tsec)) {
        have_time = 1;
        consumed = 1;
      }
      if (!consumed && !have_day) {
        int v;
        uint64_t d;
        if (sa_cx_ck_leading_uint(tok, tn, 2, &v, &d) &&
            (d == tn || !(tok[d] >= '0' && tok[d] <= '9'))) {
          day = v;
          have_day = 1;
          consumed = 1;
        }
      }
      if (!consumed && !have_month && tn >= 3) {
        for (int k = 0; k < 12; k++) {
          if (sa_cx_ck_eq_fold(tok, 3, sa_cx_ck_month_names[k], 3)) {
            month = k + 1;
            have_month = 1;
            consumed = 1;
            break;
          }
        }
      }
      if (!consumed && !have_year) {
        int v;
        uint64_t d;
        if (sa_cx_ck_leading_uint(tok, tn, 4, &v, &d) && d >= 2 &&
            (d == tn || !(tok[d] >= '0' && tok[d] <= '9'))) {
          int64_t yv = v;
          if (d == 2) yv = v >= 70 ? v + 1900 : v + 2000;
          year = yv;
          have_year = 1;
        }
      }
    }
  }
  if (!have_time || !have_day || !have_month || !have_year) return 0;
  if (day < 1 || day > 31 || year < 1601 || th > 23 || tmi > 59 || tsec > 59)
    return 0;
  *out = sa_cx_ck_days_from_civil(year, month, day) * 86400 +
         (th * 3600 + tmi * 60 + tsec);
  return 1;
}
static const char *sa_cx_ck_weekday_names[7] SA_UNUSED = {
    "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"};
static const char *sa_cx_ck_month_names_full[12] SA_UNUSED = {
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"};
static SA_UNUSED void sa_cx_ck_format_imf(sa_cx_ckbuf *b, int64_t unix_ts) {
  int64_t days = unix_ts >= 0 ? unix_ts / 86400 : (unix_ts - 86399) / 86400;
  int64_t rem = unix_ts - days * 86400;
  int64_t y;
  int mo, d;
  sa_cx_ck_civil_from_days(days, &y, &mo, &d);
  int64_t r = (days + 4) % 7;
  int wd = (int)(r < 0 ? r + 7 : r);
  int hh = (int)(rem / 3600);
  rem -= (int64_t)hh * 3600;
  int mi = (int)(rem / 60);
  int sec = (int)(rem - (int64_t)mi * 60);
  char tmp[96];
  if (y >= 0 && y <= 9999)
    snprintf(tmp, sizeof tmp, "%s, %02d %s %04lld %02d:%02d:%02d GMT",
             sa_cx_ck_weekday_names[wd], d, sa_cx_ck_month_names_full[mo - 1],
             (long long)y, hh, mi, sec);
  else
    snprintf(tmp, sizeof tmp, "%s, %02d %s %lld %02d:%02d:%02d GMT",
             sa_cx_ck_weekday_names[wd], d, sa_cx_ck_month_names_full[mo - 1],
             (long long)y, hh, mi, sec);
  sa_cx_ckbuf_puts(b, tmp);
}
static SA_UNUSED int sa_cx_ck_parse_max_age(const char *s, uint64_t n,
                                            int64_t *out) {
  if (n == 0) return 0;
  int neg = s[0] == '-';
  uint64_t start = neg ? 1 : 0;
  if (start >= n) return 0;
  int64_t cap = (int64_t)1 << 62;
  int64_t v = 0;
  int ok = 1;
  for (uint64_t i = start; i < n; i++) {
    char c = s[i];
    if (c < '0' || c > '9')
      ok = 0;
    else if (ok) {
      int64_t digit = c - '0';
      if (v >= (cap - 9) / 10)
        v = cap;
      else
        v = v * 10 + digit;
    }
  }
  if (!ok) return 0;
  *out = neg ? -v : v;
  return 1;
}
/* strict name=value pair; NULL = invalid */
static SA_UNUSED sa_cx_cookie *sa_cx_ck_parse_pair(const char *seg,
                                                   uint64_t n) {
  uint64_t eq = 0;
  int found = 0;
  for (uint64_t i = 0; i < n; i++)
    if (seg[i] == '=') {
      eq = i;
      found = 1;
      break;
    }
  if (!found) return 0;
  const char *name = seg;
  uint64_t nlen = eq;
  sa_cx_ck_trim(&name, &nlen);
  if (!sa_cx_ck_valid_name(name, nlen)) return 0;
  const char *value = seg + eq + 1;
  uint64_t vlen = n - eq - 1;
  sa_cx_ck_trim(&value, &vlen);
  if (vlen >= 2 && value[0] == '"' && value[vlen - 1] == '"') {
    value++;
    vlen -= 2;
  }
  if (!sa_cx_ck_valid_value(value, vlen)) return 0;
  return sa_cx_ck_new(name, nlen, value, vlen);
}
static SA_UNUSED void sa_cx_ck_free_cookie(sa_cx_cookie *c) {
  free(c->name);
  free(c->value);
  free(c->domain);
  free(c->path);
  free(c);
}
/* one Set-Cookie header value; NULL = bad name-value pair */
static SA_UNUSED sa_cx_cookie *sa_cx_ck_parse_set_cookie(const char *raw,
                                                         uint64_t n) {
  uint64_t first_semi = n;
  for (uint64_t i = 0; i < n; i++)
    if (raw[i] == ';') {
      first_semi = i;
      break;
    }
  const char *pair = raw;
  uint64_t plen = first_semi;
  sa_cx_ck_trim(&pair, &plen);
  sa_cx_cookie *cookie = sa_cx_ck_parse_pair(pair, plen);
  if (!cookie) return 0;
  if (first_semi < n) {
    uint64_t pos = first_semi + 1;
    for (;;) {
      uint64_t end = pos;
      while (end < n && raw[end] != ';') end++;
      const char *attr = raw + pos;
      uint64_t alen = end - pos;
      sa_cx_ck_trim(&attr, &alen);
      if (alen > 0) {
        const char *aname = attr;
        uint64_t anlen = alen;
        const char *avalue = attr + alen;
        uint64_t avlen = 0;
        for (uint64_t i = 0; i < alen; i++)
          if (attr[i] == '=') {
            anlen = i;
            avalue = attr + i + 1;
            avlen = alen - i - 1;
            break;
          }
        sa_cx_ck_trim(&aname, &anlen);
        sa_cx_ck_trim(&avalue, &avlen);
        if (sa_cx_ck_eq_fold(aname, anlen, "expires", 7)) {
          int64_t ts;
          if (sa_cx_ck_parse_date(avalue, avlen, &ts)) {
            cookie->expires = ts;
            cookie->has_expires = 1;
          }
        } else if (sa_cx_ck_eq_fold(aname, anlen, "max-age", 7)) {
          int64_t ma;
          if (sa_cx_ck_parse_max_age(avalue, avlen, &ma)) {
            cookie->max_age = ma;
            cookie->has_max_age = 1;
          }
        } else if (sa_cx_ck_eq_fold(aname, anlen, "domain", 6)) {
          char *d;
          uint64_t dlen;
          if (sa_cx_ck_normalize_domain(avalue, avlen, &d, &dlen)) {
            free(cookie->domain);
            cookie->domain = d;
            cookie->domain_len = dlen;
            cookie->has_domain = 1;
            cookie->host_only = 0;
          }
        } else if (sa_cx_ck_eq_fold(aname, anlen, "path", 4)) {
          if (avlen > 0 && avalue[0] == '/') {
            int bad = 0;
            for (uint64_t i = 0; i < avlen; i++)
              if (sa_cx_ck_is_ctl((unsigned char)avalue[i])) bad = 1;
            if (!bad) {
              free(cookie->path);
              cookie->path = sa_cx_ck_dup(avalue, avlen);
              cookie->path_len = avlen;
              cookie->has_path = 1;
            }
          }
        } else if (sa_cx_ck_eq_fold(aname, anlen, "secure", 6)) {
          cookie->secure = 1;
        } else if (sa_cx_ck_eq_fold(aname, anlen, "httponly", 8)) {
          cookie->http_only = 1;
        } else if (sa_cx_ck_eq_fold(aname, anlen, "partitioned", 11)) {
          cookie->partitioned = 1;
        } else if (sa_cx_ck_eq_fold(aname, anlen, "samesite", 8)) {
          if (sa_cx_ck_eq_fold(avalue, avlen, "lax", 3))
            cookie->same_site = 1;
          else if (sa_cx_ck_eq_fold(avalue, avlen, "strict", 6))
            cookie->same_site = 2;
          else if (sa_cx_ck_eq_fold(avalue, avlen, "none", 4))
            cookie->same_site = 3;
        }
      }
      if (end >= n) break;
      pos = end + 1;
    }
  }
  return cookie;
}
static SA_UNUSED void sa_cx_ck_serialize(sa_cx_ckbuf *b, sa_cx_cookie *c,
                                         int pair_only) {
  sa_cx_ckbuf_putn(b, c->name, c->name_len);
  sa_cx_ckbuf_putc(b, '=');
  sa_cx_ckbuf_putn(b, c->value, c->value_len);
  if (!pair_only) {
    if (c->has_domain) {
      sa_cx_ckbuf_puts(b, "; Domain=");
      sa_cx_ckbuf_putn(b, c->domain, c->domain_len);
    }
    if (c->has_path) {
      sa_cx_ckbuf_puts(b, "; Path=");
      sa_cx_ckbuf_putn(b, c->path, c->path_len);
    }
    if (c->has_expires) {
      sa_cx_ckbuf_puts(b, "; Expires=");
      sa_cx_ck_format_imf(b, c->expires);
    }
    if (c->has_max_age) {
      char tmp[40];
      snprintf(tmp, sizeof tmp, "; Max-Age=%lld", (long long)c->max_age);
      sa_cx_ckbuf_puts(b, tmp);
    }
    if (c->secure) sa_cx_ckbuf_puts(b, "; Secure");
    if (c->http_only) sa_cx_ckbuf_puts(b, "; HttpOnly");
    if (c->same_site == 1)
      sa_cx_ckbuf_puts(b, "; SameSite=Lax");
    else if (c->same_site == 2)
      sa_cx_ckbuf_puts(b, "; SameSite=Strict");
    else if (c->same_site == 3)
      sa_cx_ckbuf_puts(b, "; SameSite=None");
    if (c->partitioned) sa_cx_ckbuf_puts(b, "; Partitioned");
  }
}
static SA_UNUSED int sa_cx_ck_host_is_ip(const char *host, uint64_t n) {
  if (n == 0) return 0;
  for (uint64_t i = 0; i < n; i++)
    if (host[i] == ':') return 1;
  int parts = 0;
  uint64_t start = 0;
  for (uint64_t i = 0; i <= n; i++) {
    if (i == n || host[i] == '.') {
      uint64_t pl = i - start;
      if (pl < 1 || pl > 3) return 0;
      for (uint64_t k = start; k < i; k++)
        if (host[k] < '0' || host[k] > '9') return 0;
      parts++;
      start = i + 1;
    }
  }
  return parts == 4;
}
static SA_UNUSED int sa_cx_ck_domain_match(const char *domain, uint64_t dn,
                                           const char *host, uint64_t hn) {
  if (dn == 0 || hn == 0) return 0;
  if (sa_cx_ck_eq_fold(domain, dn, host, hn)) return 1;
  if (sa_cx_ck_host_is_ip(host, hn)) return 0;
  return hn > dn && host[hn - dn - 1] == '.' &&
         sa_cx_ck_eq_fold(host + hn - dn, dn, domain, dn);
}
static SA_UNUSED int sa_cx_ck_path_match(const char *cp, uint64_t cn,
                                         const char *rp, uint64_t rn) {
  if (cn == 0) return 0;
  if (rn == 0) {
    rp = "/";
    rn = 1;
  }
  if (cn == rn && memcmp(cp, rp, (size_t)cn) == 0) return 1;
  return rn > cn && memcmp(rp, cp, (size_t)cn) == 0 &&
         (cp[cn - 1] == '/' || rp[cn] == '/');
}
static SA_UNUSED void sa_cx_ck_default_path(const char *uri, uint64_t n,
                                            const char **out, uint64_t *out_len) {
  if (n == 0 || uri[0] != '/') {
    *out = "/";
    *out_len = 1;
    return;
  }
  int64_t last = -1;
  for (uint64_t i = 0; i < n; i++)
    if (uri[i] == '/') last = (int64_t)i;
  if (last <= 0) {
    *out = "/";
    *out_len = 1;
  } else {
    *out = uri;
    *out_len = (uint64_t)last;
  }
}
typedef struct {
  const char *scheme;
  uint64_t scheme_len;
  const char *host;
  uint64_t host_len;
  const char *path;
  uint64_t path_len;
} sa_cx_ck_url;
static SA_UNUSED int sa_cx_ck_split_url(const char *url, uint64_t n,
                                        sa_cx_ck_url *out) {
  uint64_t scheme_end = 0;
  int found = 0;
  for (uint64_t i = 0; i + 3 <= n; i++)
    if (memcmp(url + i, "://", 3) == 0) {
      scheme_end = i;
      found = 1;
      break;
    }
  if (!found) return 0;
  if (scheme_end == 0) return 0;
  for (uint64_t i = 0; i < scheme_end; i++) {
    unsigned char c = (unsigned char)url[i];
    if (sa_cx_ck_is_ctl(c) || c == ' ' || c == '/') return 0;
  }
  const char *rest = url + scheme_end + 3;
  uint64_t rest_n = n - scheme_end - 3;
  uint64_t auth_end = rest_n;
  for (uint64_t i = 0; i < rest_n; i++)
    if ((rest[i] == '/' || rest[i] == '?' || rest[i] == '#') && i < auth_end)
      auth_end = i;
  const char *authority = rest;
  uint64_t auth_n = auth_end;
  const char *tail = rest + auth_end;
  uint64_t tail_n = rest_n - auth_end;
  int64_t last_at = -1;
  for (uint64_t i = 0; i < auth_n; i++)
    if (authority[i] == '@') last_at = (int64_t)i;
  if (last_at >= 0) {
    authority += last_at + 1;
    auth_n -= (uint64_t)(last_at + 1);
  }
  const char *host;
  uint64_t host_n;
  if (auth_n > 0 && authority[0] == '[') {
    uint64_t close = 0;
    int has_close = 0;
    for (uint64_t i = 0; i < auth_n; i++)
      if (authority[i] == ']') {
        close = i;
        has_close = 1;
        break;
      }
    if (!has_close) return 0;
    host = authority + 1;
    host_n = close - 1;
  } else {
    uint64_t colon = auth_n;
    for (uint64_t i = 0; i < auth_n; i++)
      if (authority[i] == ':') {
        colon = i;
        break;
      }
    host = authority;
    host_n = colon;
  }
  if (host_n == 0) return 0;
  const char *path = tail;
  uint64_t path_n = 0;
  if (tail_n > 0 && tail[0] == '/') {
    path_n = tail_n;
    for (uint64_t i = 0; i < tail_n; i++)
      if ((tail[i] == '?' || tail[i] == '#') && i < path_n) path_n = i;
  }
  out->scheme = url;
  out->scheme_len = scheme_end;
  out->host = host;
  out->host_len = host_n;
  out->path = path;
  out->path_len = path_n;
  return 1;
}
static SA_UNUSED int sa_cx_ck_ends_with_fold(const char *s, uint64_t n,
                                             const char *suffix, uint64_t mn) {
  return n >= mn && sa_cx_ck_eq_fold(s + n - mn, mn, suffix, mn);
}
static SA_UNUSED int sa_cx_ck_origin_trustworthy(const char *scheme,
                                                 uint64_t sn,
                                                 const char *host,
                                                 uint64_t hn) {
  return sa_cx_ck_eq_fold(scheme, sn, "https", 5) ||
         sa_cx_ck_eq_fold(scheme, sn, "wss", 3) ||
         sa_cx_ck_eq_fold(host, hn, "localhost", 9) ||
         sa_cx_ck_ends_with_fold(host, hn, ".localhost", 10) ||
         (hn == 9 && memcmp(host, "127.0.0.1", 9) == 0) ||
         (hn == 3 && memcmp(host, "::1", 3) == 0);
}
static SA_UNUSED int64_t sa_cx_jar_find_entry(sa_cx_jar *jar,
                                              const char *name, uint64_t nlen,
                                              const char *domain, uint64_t dlen,
                                              const char *path, uint64_t plen) {
  for (uint64_t i = 0; i < jar->entries_n; i++) {
    sa_cx_cookie *c = jar->entries[i].c;
    if (c->name_len == nlen && memcmp(c->name, name, (size_t)nlen) == 0 &&
        c->has_domain && c->domain_len == dlen &&
        memcmp(c->domain, domain, (size_t)dlen) == 0 && c->has_path &&
        c->path_len == plen && memcmp(c->path, path, (size_t)plen) == 0)
      return (int64_t)i;
  }
  return -1;
}
/* insert fully-formed entry; 1 = replaced (keeps seq/position),
   0 = stored */
static SA_UNUSED int sa_cx_jar_insert(sa_cx_jar *jar, sa_cx_cookie *entry) {
  const char *domain = entry->has_domain ? entry->domain : "";
  uint64_t dlen = entry->has_domain ? entry->domain_len : 0;
  const char *path = entry->has_path ? entry->path : "";
  uint64_t plen = entry->has_path ? entry->path_len : 0;
  int64_t old = sa_cx_jar_find_entry(jar, entry->name, entry->name_len, domain,
                                     dlen, path, plen);
  if (old >= 0) {
    jar->entries[old].c = entry;
    return 1;
  }
  if (jar->entries_n == jar->entries_cap) {
    jar->entries_cap = jar->entries_cap ? jar->entries_cap * 2 : 8;
    jar->entries = realloc(jar->entries,
                           (size_t)jar->entries_cap * sizeof(sa_cx_jar_entry));
  }
  jar->entries[jar->entries_n].c = entry;
  jar->entries[jar->entries_n].seq = jar->next_seq++;
  jar->entries_n++;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_jar_evict_expired(sa_cx_jar *jar,
                                                  int64_t now) {
  uint64_t before = jar->entries_n;
  uint64_t w = 0;
  for (uint64_t i = 0; i < jar->entries_n; i++) {
    sa_cx_cookie *c = jar->entries[i].c;
    if (!c->has_expires || c->expires > now) jar->entries[w++] = jar->entries[i];
  }
  jar->entries_n = w;
  return before - w;
}
/* SA_COOKIE_STORE_* outcome */
static SA_UNUSED int sa_cx_jar_store_parsed(sa_cx_jar *jar, sa_cx_ck_url *url,
                                            sa_cx_cookie *parsed,
                                            int64_t now) {
  if (jar->policy == 1) return 4;
  char *host_lower = sa_cx_ck_dup(url->host, url->host_len);
  for (uint64_t i = 0; i < url->host_len; i++)
    host_lower[i] = (char)sa_cx_ck_lower((unsigned char)host_lower[i]);
  const char *domain;
  uint64_t domain_len;
  int host_only;
  char *domain_owned = 0;
  if (parsed->has_domain && jar->policy != 2) {
    if (!sa_cx_ck_domain_match(parsed->domain, parsed->domain_len, host_lower,
                               url->host_len)) {
      free(host_lower);
      return 4;
    }
    domain = parsed->domain;
    domain_len = parsed->domain_len;
    host_only = 0;
  } else {
    domain = host_lower;
    domain_len = url->host_len;
    host_only = 1;
  }
  if (parsed->secure &&
      !sa_cx_ck_origin_trustworthy(url->scheme, url->scheme_len, host_lower,
                                   url->host_len)) {
    free(host_lower);
    return 4;
  }
  const char *path;
  uint64_t path_len;
  if (parsed->has_path) {
    path = parsed->path;
    path_len = parsed->path_len;
  } else {
    sa_cx_ck_default_path(url->path, url->path_len, &path, &path_len);
  }
  int has_expires;
  int64_t expires = 0;
  if (parsed->has_max_age) {
    has_expires = 1;
    if (parsed->max_age <= 0) {
      expires = now;
    } else {
      uint64_t sum = (uint64_t)now + (uint64_t)parsed->max_age;
      expires = (int64_t)sum < now ? INT64_MAX : (int64_t)sum;
    }
  } else {
    has_expires = parsed->has_expires;
    expires = parsed->expires;
  }
  sa_cx_cookie *entry = sa_cx_ck_copy(parsed);
  free(entry->domain);
  entry->domain = sa_cx_ck_dup(domain, domain_len);
  entry->domain_len = domain_len;
  entry->has_domain = 1;
  entry->host_only = host_only;
  free(entry->path);
  entry->path = sa_cx_ck_dup(path, path_len);
  entry->path_len = path_len;
  entry->has_path = 1;
  entry->expires = expires;
  entry->has_expires = has_expires;
  entry->has_max_age = 0;
  free(domain_owned);
  free(host_lower);
  if (has_expires && expires <= now) {
    int64_t old = sa_cx_jar_find_entry(jar, entry->name, entry->name_len,
                                       entry->domain, entry->domain_len,
                                       entry->path, entry->path_len);
    if (old >= 0) {
      for (uint64_t i = (uint64_t)old + 1; i < jar->entries_n; i++)
        jar->entries[i - 1] = jar->entries[i];
      jar->entries_n--;
      return 2;
    }
    return 3;
  }
  return sa_cx_jar_insert(jar, entry) ? 1 : 0;
}
/* Cookie header value; 0 = nothing matches.  Evicts expired
   entries first (lazy sweep).  Result in buf (caller frees). */
static SA_UNUSED int sa_cx_jar_header_value(sa_cx_jar *jar, sa_cx_ck_url *url,
                                            int64_t now, sa_cx_ckbuf *buf) {
  sa_cx_jar_evict_expired(jar, now);
  uint64_t *match = 0;
  uint64_t match_n = 0, match_cap = 0;
  for (uint64_t i = 0; i < jar->entries_n; i++) {
    sa_cx_cookie *c = jar->entries[i].c;
    const char *domain = c->has_domain ? c->domain : "";
    uint64_t dlen = c->has_domain ? c->domain_len : 0;
    const char *path = c->has_path ? c->path : "";
    uint64_t plen = c->has_path ? c->path_len : 0;
    int domain_ok = c->host_only
                        ? sa_cx_ck_eq_fold(domain, dlen, url->host, url->host_len)
                        : sa_cx_ck_domain_match(domain, dlen, url->host,
                                                url->host_len);
    if (domain_ok && sa_cx_ck_path_match(path, plen, url->path, url->path_len) &&
        (!c->secure || sa_cx_ck_origin_trustworthy(url->scheme, url->scheme_len,
                                                   url->host, url->host_len))) {
      if (match_n == match_cap) {
        match_cap = match_cap ? match_cap * 2 : 8;
        match = realloc(match, (size_t)match_cap * sizeof(uint64_t));
      }
      match[match_n++] = i;
    }
  }
  if (match_n == 0) {
    free(match);
    return 0;
  }
  /* sort by path length desc, then creation seq asc (insertion
     sort; seq is unique so the order is total) */
  for (uint64_t i = 1; i < match_n; i++) {
    uint64_t key = match[i];
    uint64_t kplen = jar->entries[key].c->has_path
                         ? jar->entries[key].c->path_len
                         : 0;
    uint64_t j = i;
    while (j > 0) {
      uint64_t prev = match[j - 1];
      uint64_t pplen = jar->entries[prev].c->has_path
                           ? jar->entries[prev].c->path_len
                           : 0;
      int prev_first = pplen != kplen
                           ? pplen > kplen
                           : jar->entries[prev].seq < jar->entries[key].seq;
      if (prev_first) break;
      match[j] = prev;
      j--;
    }
    match[j] = key;
  }
  for (uint64_t i = 0; i < match_n; i++) {
    if (i) sa_cx_ckbuf_puts(buf, "; ");
    sa_cx_ck_serialize(buf, jar->entries[match[i]].c, 1);
  }
  free(match);
  return 1;
}
static SA_UNUSED void sa_cx_jar_save_text(sa_cx_jar *jar, sa_cx_ckbuf *b) {
  sa_cx_ckbuf_puts(b, "# Netscape HTTP Cookie File\n"
                      "# Written by sa_std (sa_cookie_jar_save). HttpOnly "
                      "cookies carry the #HttpOnly_ prefix.\n\n");
  for (uint64_t i = 0; i < jar->entries_n; i++) {
    sa_cx_cookie *c = jar->entries[i].c;
    if (c->http_only) sa_cx_ckbuf_puts(b, "#HttpOnly_");
    if (!c->host_only) sa_cx_ckbuf_putc(b, '.');
    if (c->has_domain) sa_cx_ckbuf_putn(b, c->domain, c->domain_len);
    sa_cx_ckbuf_putc(b, '\t');
    sa_cx_ckbuf_puts(b, c->host_only ? "FALSE" : "TRUE");
    sa_cx_ckbuf_putc(b, '\t');
    if (c->has_path) sa_cx_ckbuf_putn(b, c->path, c->path_len);
    sa_cx_ckbuf_putc(b, '\t');
    sa_cx_ckbuf_puts(b, c->secure ? "TRUE" : "FALSE");
    sa_cx_ckbuf_putc(b, '\t');
    char tmp[32];
    snprintf(tmp, sizeof tmp, "%lld",
             (long long)(c->has_expires ? c->expires : 0));
    sa_cx_ckbuf_puts(b, tmp);
    sa_cx_ckbuf_putc(b, '\t');
    sa_cx_ckbuf_putn(b, c->name, c->name_len);
    sa_cx_ckbuf_putc(b, '\t');
    sa_cx_ckbuf_putn(b, c->value, c->value_len);
    sa_cx_ckbuf_putc(b, '\n');
  }
}
static SA_UNUSED int sa_cx_ck_parse_bool_word(const char *s, uint64_t n,
                                              int *out) {
  if (n == 4 && memcmp(s, "TRUE", 4) == 0) {
    *out = 1;
    return 1;
  }
  if (n == 5 && memcmp(s, "FALSE", 5) == 0) {
    *out = 0;
    return 1;
  }
  return 0;
}
static SA_UNUSED int sa_cx_ck_parse_i64_strict(const char *s, uint64_t n,
                                               int64_t *out) {
  if (n == 0) return 0;
  int neg = 0;
  uint64_t start = 0;
  if (s[0] == '-') {
    neg = 1;
    start = 1;
  } else if (s[0] == '+') {
    start = 1;
  }
  if (start >= n) return 0;
  uint64_t limit = neg ? (uint64_t)1 << 63 : (uint64_t)INT64_MAX;
  uint64_t v = 0;
  int ok = 1;
  for (uint64_t i = start; i < n; i++) {
    char c = s[i];
    if (c < '0' || c > '9')
      ok = 0;
    else if (ok) {
      uint64_t digit = (uint64_t)(c - '0');
      if (v > (limit - digit) / 10)
        ok = 0;
      else
        v = v * 10 + digit;
    }
  }
  if (!ok) return 0;
  if (neg)
    *out = v == (uint64_t)1 << 63 ? INT64_MIN : -(int64_t)v;
  else
    *out = (int64_t)v;
  return 1;
}
/* parse a whole Netscape cookie file into pending entries (not
   yet inserted); 0 = error, detail in sa_cx_cookie_err */
static SA_UNUSED int sa_cx_ck_parse_netscape(const char *data, uint64_t n,
                                             sa_cx_cookie ***out_entries,
                                             uint64_t *out_n) {
  sa_cx_cookie **pending = 0;
  uint64_t pending_n = 0, pending_cap = 0;
  uint64_t line_no = 0;
  uint64_t pos = 0;
  char msg[128];
  for (;;) {
    uint64_t end = pos;
    while (end < n && data[end] != '\n') end++;
    const char *line = data + pos;
    uint64_t ln = end - pos;
    line_no++;
    if (ln > 0 && line[ln - 1] == '\r') ln--;
    if (ln > 0) {
      int http_only = 0;
      int skip = 0;
      if (ln >= 10 && memcmp(line, "#HttpOnly_", 10) == 0) {
        http_only = 1;
        line += 10;
        ln -= 10;
      } else if (line[0] == '#') {
        skip = 1;
      }
      if (!skip) {
        const char *fields[8];
        uint64_t flens[8];
        uint64_t nf = 0;
        uint64_t fstart = 0;
        for (uint64_t i = 0; i <= ln; i++) {
          if (i == ln || line[i] == '\t') {
            if (nf < 8) {
              fields[nf] = line + fstart;
              flens[nf] = i - fstart;
            }
            nf++;
            fstart = i + 1;
          }
        }
        const char *err = 0;
        if (nf > 7) {
          snprintf(msg, sizeof msg,
                   "cookie: netscape line %llu has too many fields",
                   (unsigned long long)line_no);
          err = msg;
        } else if (nf != 7) {
          snprintf(msg, sizeof msg,
                   "cookie: netscape line %llu has %llu fields, want 7",
                   (unsigned long long)line_no, (unsigned long long)nf);
          err = msg;
        } else {
          int flag_all, secure;
          int64_t expires_raw;
          if (!sa_cx_ck_parse_bool_word(fields[1], flens[1], &flag_all)) {
            snprintf(msg, sizeof msg,
                     "cookie: netscape line %llu has a bad domain flag",
                     (unsigned long long)line_no);
            err = msg;
          } else if (!sa_cx_ck_parse_bool_word(fields[3], flens[3], &secure)) {
            snprintf(msg, sizeof msg,
                     "cookie: netscape line %llu has a bad secure flag",
                     (unsigned long long)line_no);
            err = msg;
          } else if (!sa_cx_ck_parse_i64_strict(fields[4], flens[4],
                                                &expires_raw)) {
            snprintf(msg, sizeof msg,
                     "cookie: netscape line %llu has a bad expiry",
                     (unsigned long long)line_no);
            err = msg;
          } else {
            const char *domain = fields[0];
            uint64_t dlen = flens[0];
            if (dlen > 0 && domain[0] == '.') {
              domain++;
              dlen--;
            }
            if (!sa_cx_ck_valid_domain(domain, dlen)) {
              snprintf(msg, sizeof msg,
                       "cookie: netscape line %llu has a bad domain",
                       (unsigned long long)line_no);
              err = msg;
            } else if (!sa_cx_ck_valid_name(fields[5], flens[5])) {
              snprintf(msg, sizeof msg,
                       "cookie: netscape line %llu has a bad name",
                       (unsigned long long)line_no);
              err = msg;
            } else if (!sa_cx_ck_valid_value(fields[6], flens[6])) {
              snprintf(msg, sizeof msg,
                       "cookie: netscape line %llu has a bad value",
                       (unsigned long long)line_no);
              err = msg;
            } else if (flens[2] == 0 || fields[2][0] != '/') {
              snprintf(msg, sizeof msg,
                       "cookie: netscape line %llu has a bad path",
                       (unsigned long long)line_no);
              err = msg;
            } else {
              sa_cx_cookie *entry =
                  sa_cx_ck_new(fields[5], flens[5], fields[6], flens[6]);
              entry->domain = sa_cx_ck_dup(domain, dlen);
              for (uint64_t i = 0; i < dlen; i++)
                entry->domain[i] =
                    (char)sa_cx_ck_lower((unsigned char)entry->domain[i]);
              entry->domain_len = dlen;
              entry->has_domain = 1;
              entry->host_only = !flag_all;
              entry->path = sa_cx_ck_dup(fields[2], flens[2]);
              entry->path_len = flens[2];
              entry->has_path = 1;
              if (expires_raw != 0) {
                entry->expires = expires_raw;
                entry->has_expires = 1;
              }
              entry->secure = secure;
              entry->http_only = http_only;
              if (pending_n == pending_cap) {
                pending_cap = pending_cap ? pending_cap * 2 : 8;
                pending = realloc(pending,
                                  (size_t)pending_cap * sizeof(sa_cx_cookie *));
              }
              pending[pending_n++] = entry;
            }
          }
        }
        if (err) {
          sa_cx_ck_set_err(err);
          for (uint64_t i = 0; i < pending_n; i++)
            sa_cx_ck_free_cookie(pending[i]);
          free(pending);
          return 0;
        }
      }
    }
    if (end >= n) break;
    pos = end + 1;
  }
  *out_entries = pending;
  *out_n = pending_n;
  return 1;
}
/* ck_out_string: out slots cleared first; None -> 3; empty text
   leaves the pointer null */
static SA_UNUSED int32_t sa_cx_ck_out_string(void *out_ptr, void *out_len,
                                             const char *s, uint64_t n,
                                             int present) {
  if (!out_ptr || !out_len) return 1;
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  if (!present) return 3;
  if (n > 0) *(void **)out_ptr = sa_cx_ck_intern(s, n);
  *(uint64_t *)out_len = n;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_last_error(void *out_ptr, void *out_len) {
  if (!out_ptr || !out_len) return 1;
  if (sa_cx_cookie_err_len == 0) {
    *(void **)out_ptr = 0;
    *(uint64_t *)out_len = 0;
    return 3;
  }
  *(void **)out_ptr = sa_cx_ck_intern(sa_cx_cookie_err, sa_cx_cookie_err_len);
  *(uint64_t *)out_len = sa_cx_cookie_err_len;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_cookie_parse_set_cookie(void *ptr, int64_t len) {
  sa_cx_ck_clear_err();
  const char *raw;
  uint64_t n;
  if (!sa_cx_ck_bytes(ptr, len, &raw, &n)) {
    sa_cx_ck_set_err("cookie: null bytes with nonzero length");
    return 0;
  }
  sa_cx_cookie *c = sa_cx_ck_parse_set_cookie(raw, n);
  if (!c) {
    sa_cx_ck_set_err("cookie: invalid Set-Cookie value");
    return 0;
  }
  return sa_cx_ck_register(c);
}
static SA_UNUSED uint64_t sa_cx_cookie_new(void *name_ptr, int64_t name_len,
                                           void *value_ptr, int64_t value_len) {
  sa_cx_ck_clear_err();
  const char *name, *value;
  uint64_t nlen, vlen;
  if (!sa_cx_ck_bytes(name_ptr, name_len, &name, &nlen) ||
      !sa_cx_ck_bytes(value_ptr, value_len, &value, &vlen))
    return 0;
  if (!sa_cx_ck_valid_name(name, nlen)) {
    sa_cx_ck_set_err("cookie: invalid cookie name");
    return 0;
  }
  if (!sa_cx_ck_valid_value(value, vlen)) {
    sa_cx_ck_set_err("cookie: invalid cookie value");
    return 0;
  }
  return sa_cx_ck_register(sa_cx_ck_new(name, nlen, value, vlen));
}
static SA_UNUSED int32_t sa_cx_cookie_free(uint64_t h) {
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  e->alive = 0;
  return 0;
}
/* which: 0 name, 1 value, 2 domain, 3 path, 4 serialize,
   5 serialize_pair */
static SA_UNUSED int32_t sa_cx_cookie_read_string(uint64_t h, void *out_ptr,
                                                  void *out_len, int which) {
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  sa_cx_cookie *c = e->c;
  switch (which) {
    case 0:
      return sa_cx_ck_out_string(out_ptr, out_len, c->name, c->name_len, 1);
    case 1:
      return sa_cx_ck_out_string(out_ptr, out_len, c->value, c->value_len, 1);
    case 2:
      return sa_cx_ck_out_string(out_ptr, out_len, c->domain, c->domain_len,
                                 c->has_domain);
    case 3:
      return sa_cx_ck_out_string(out_ptr, out_len, c->path, c->path_len,
                                 c->has_path);
    default: {
      sa_cx_ckbuf b = {0, 0, 0};
      sa_cx_ck_serialize(&b, c, which == 5);
      int32_t r = sa_cx_ck_out_string(out_ptr, out_len, b.s ? b.s : "", b.n, 1);
      free(b.s);
      return r;
    }
  }
}
/* which: 0 expires, 1 max_age */
static SA_UNUSED int32_t sa_cx_cookie_read_expiry(uint64_t h, void *out,
                                                  int which) {
  if (!out) return 1;
  *(int64_t *)out = 0;
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  sa_cx_cookie *c = e->c;
  if (which == 0 ? !c->has_expires : !c->has_max_age) return 3;
  *(int64_t *)out = which == 0 ? c->expires : c->max_age;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_flags(uint64_t h, void *out_secure,
                                            void *out_http_only,
                                            void *out_partitioned) {
  if (!out_secure || !out_http_only || !out_partitioned) return 1;
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  *(int32_t *)out_secure = e->c->secure ? 1 : 0;
  *(int32_t *)out_http_only = e->c->http_only ? 1 : 0;
  *(int32_t *)out_partitioned = e->c->partitioned ? 1 : 0;
  return 0;
}
/* which: 0 same_site, 1 is_host_only */
static SA_UNUSED int32_t sa_cx_cookie_read_flag(uint64_t h, void *out,
                                                int which) {
  if (!out) return 1;
  *(int32_t *)out = 0;
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  *(int32_t *)out =
      which == 0 ? e->c->same_site : (e->c->host_only ? 1 : 0);
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_set_domain(uint64_t h, void *ptr,
                                                 int64_t len) {
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  const char *raw;
  uint64_t n;
  if (!sa_cx_ck_bytes(ptr, len, &raw, &n)) return 1;
  char *d;
  uint64_t dlen;
  if (!sa_cx_ck_normalize_domain(raw, n, &d, &dlen)) return 1;
  free(e->c->domain);
  e->c->domain = d;
  e->c->domain_len = dlen;
  e->c->has_domain = 1;
  e->c->host_only = 0;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_set_path(uint64_t h, void *ptr,
                                               int64_t len) {
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  const char *raw;
  uint64_t n;
  if (!sa_cx_ck_bytes(ptr, len, &raw, &n)) return 1;
  if (n == 0 || raw[0] != '/') return 1;
  for (uint64_t i = 0; i < n; i++)
    if (sa_cx_ck_is_ctl((unsigned char)raw[i])) return 1;
  free(e->c->path);
  e->c->path = sa_cx_ck_dup(raw, n);
  e->c->path_len = n;
  e->c->has_path = 1;
  return 0;
}
/* which: 0 set_expires, 1 set_max_age, 2 clear_expiry */
static SA_UNUSED int32_t sa_cx_cookie_set_expiry(uint64_t h, int64_t v,
                                                 int which) {
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  if (which == 0) {
    e->c->expires = v;
    e->c->has_expires = 1;
  } else if (which == 1) {
    e->c->max_age = v;
    e->c->has_max_age = 1;
  } else {
    e->c->has_expires = 0;
    e->c->has_max_age = 0;
  }
  return 0;
}
/* which: 0 secure, 1 http_only, 2 partitioned */
static SA_UNUSED int32_t sa_cx_cookie_set_flag(uint64_t h, int64_t on,
                                               int which) {
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  if (which == 0)
    e->c->secure = on != 0;
  else if (which == 1)
    e->c->http_only = on != 0;
  else
    e->c->partitioned = on != 0;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_set_same_site(uint64_t h, uint64_t mode) {
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  mode &= 0xFFFFFFFFULL;
  if (mode > 3) return 1;
  e->c->same_site = (int)mode;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_is_expired(uint64_t h, int64_t now,
                                                 void *out) {
  if (!out) return 1;
  *(int32_t *)out = 0;
  sa_cx_cookie_ent *e = sa_cx_ck_find(h);
  if (!e) return 2;
  if (e->c->has_expires && e->c->expires <= now) *(int32_t *)out = 1;
  return 0;
}
/* which: 0 domain_match, 1 path_match */
static SA_UNUSED int32_t sa_cx_cookie_match(void *a_ptr, int64_t a_len,
                                            void *b_ptr, int64_t b_len,
                                            void *out, int which) {
  if (!out) return 1;
  *(int32_t *)out = 0;
  const char *a, *b;
  uint64_t an, bn;
  if (!sa_cx_ck_bytes(a_ptr, a_len, &a, &an) ||
      !sa_cx_ck_bytes(b_ptr, b_len, &b, &bn))
    return 1;
  int flag;
  if (which == 0) {
    if (an > 0 && a[0] == '.') {
      a++;
      an--;
    }
    flag = sa_cx_ck_domain_match(a, an, b, bn);
  } else {
    flag = sa_cx_ck_path_match(a, an, b, bn);
  }
  *(int32_t *)out = flag ? 1 : 0;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_header_pair_count(void *ptr, int64_t len,
                                                        void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  const char *raw;
  uint64_t n;
  if (!sa_cx_ck_bytes(ptr, len, &raw, &n)) return 1;
  uint64_t count = 0;
  uint64_t pos = 0;
  for (;;) {
    uint64_t end = pos;
    while (end < n && raw[end] != ';') end++;
    const char *seg = raw + pos;
    uint64_t sn = end - pos;
    sa_cx_ck_trim(&seg, &sn);
    if (sn > 0) {
      sa_cx_cookie *c = sa_cx_ck_parse_pair(seg, sn);
      if (!c) return 1;
      sa_cx_ck_free_cookie(c);
      count++;
    }
    if (end >= n) break;
    pos = end + 1;
  }
  *(uint64_t *)out = count;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_cookie_header_pair_at(void *ptr, int64_t len,
                                                      int64_t want) {
  sa_cx_ck_clear_err();
  const char *raw;
  uint64_t n;
  if (!sa_cx_ck_bytes(ptr, len, &raw, &n)) return 0;
  int64_t idx = 0;
  uint64_t pos = 0;
  for (;;) {
    uint64_t end = pos;
    while (end < n && raw[end] != ';') end++;
    const char *seg = raw + pos;
    uint64_t sn = end - pos;
    sa_cx_ck_trim(&seg, &sn);
    if (sn > 0) {
      if (idx == want) {
        sa_cx_cookie *c = sa_cx_ck_parse_pair(seg, sn);
        if (!c) {
          sa_cx_ck_set_err("cookie: invalid Cookie header pair");
          return 0;
        }
        return sa_cx_ck_register(c);
      }
      idx++;
    }
    if (end >= n) break;
    pos = end + 1;
  }
  return 0;
}
static SA_UNUSED uint64_t sa_cx_cookie_jar_new(void) {
  sa_cx_jars = realloc(sa_cx_jars,
                       (size_t)(sa_cx_jars_n + 1) * sizeof(sa_cx_jar));
  sa_cx_jar *jar = &sa_cx_jars[sa_cx_jars_n++];
  memset(jar, 0, sizeof *jar);
  jar->h = sa_nh_alloc();
  jar->alive = 1;
  jar->next_seq = 1;
  return jar->h;
}
static SA_UNUSED int32_t sa_cx_cookie_jar_free(uint64_t h) {
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  jar->alive = 0;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_jar_set_policy(uint64_t h,
                                                     uint64_t policy) {
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  policy &= 0xFFFFFFFFULL;
  if (policy > 2) return 1;
  jar->policy = (int)policy;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_jar_policy(uint64_t h, void *out) {
  if (!out) return 1;
  *(int32_t *)out = 0;
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  *(int32_t *)out = jar->policy;
  return 0;
}
static SA_UNUSED int32_t sa_cx_jar_store_at(uint64_t h, void *url_ptr,
                                            int64_t url_len, void *sc_ptr,
                                            int64_t sc_len, int64_t now,
                                            void *out) {
  if (!out) return 1;
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  const char *url_raw, *sc_raw;
  uint64_t ulen, sclen;
  if (!sa_cx_ck_bytes(url_ptr, url_len, &url_raw, &ulen) ||
      !sa_cx_ck_bytes(sc_ptr, sc_len, &sc_raw, &sclen))
    return 1;
  sa_cx_ck_url url;
  if (!sa_cx_ck_split_url(url_raw, ulen, &url)) return 1;
  sa_cx_cookie *parsed = sa_cx_ck_parse_set_cookie(sc_raw, sclen);
  if (!parsed) return 1;
  int result = sa_cx_jar_store_parsed(jar, &url, parsed, now);
  *(int32_t *)out = result;
  return 0;
}
static SA_UNUSED int32_t sa_cx_jar_header_at(uint64_t h, void *url_ptr,
                                             int64_t url_len, int64_t now,
                                             void *out_ptr, void *out_len) {
  if (!out_ptr || !out_len) return 1;
  *(void **)out_ptr = 0;
  *(uint64_t *)out_len = 0;
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  const char *url_raw;
  uint64_t ulen;
  if (!sa_cx_ck_bytes(url_ptr, url_len, &url_raw, &ulen)) return 1;
  sa_cx_ck_url url;
  if (!sa_cx_ck_split_url(url_raw, ulen, &url)) return 1;
  sa_cx_ckbuf b = {0, 0, 0};
  if (!sa_cx_jar_header_value(jar, &url, now, &b)) {
    free(b.s);
    return 3;
  }
  int32_t r = sa_cx_ck_out_string(out_ptr, out_len, b.s ? b.s : "", b.n, 1);
  free(b.s);
  return r;
}
static SA_UNUSED int32_t sa_cx_cookie_jar_count(uint64_t h, void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  *(uint64_t *)out = jar->entries_n;
  return 0;
}
static SA_UNUSED uint64_t sa_cx_cookie_jar_at(uint64_t h, int64_t index) {
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 0;
  if (index < 0 || (uint64_t)index >= jar->entries_n) return 0;
  sa_cx_cookie *copy = sa_cx_ck_copy(jar->entries[index].c);
  copy->has_max_age = 0;
  return sa_cx_ck_register(copy);
}
static SA_UNUSED int32_t sa_cx_cookie_jar_clear(uint64_t h) {
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  jar->entries_n = 0;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_jar_evict_expired(uint64_t h, int64_t now,
                                                        void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  *(uint64_t *)out = sa_cx_jar_evict_expired(jar, now);
  return 0;
}
/* path argument shared by save/load: 0 usable (malloc'd,
   NUL-terminated), else the interpreter return code */
static SA_UNUSED int sa_cx_ck_path_arg(void *ptr, int64_t len, char **out) {
  if (len > 0 && !ptr) return 1;
  if (len == 0) return 1;
  if (len < 0) return 6;
  const char *raw = (const char *)ptr;
  if (memchr(raw, 0, (size_t)len)) return 6;
  *out = sa_cx_ck_dup(raw, (uint64_t)len);
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_jar_save(uint64_t h, void *ptr,
                                               int64_t len) {
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  char *path;
  int bad = sa_cx_ck_path_arg(ptr, len, &path);
  if (bad) return bad;
  FILE *f = fopen(path, "wb");
  free(path);
  if (!f) return 6;
  sa_cx_ckbuf b = {0, 0, 0};
  sa_cx_jar_save_text(jar, &b);
  size_t wrote = b.n ? fwrite(b.s, 1, (size_t)b.n, f) : 0;
  int ok = wrote == (size_t)b.n;
  free(b.s);
  if (fclose(f) != 0) ok = 0;
  return ok ? 0 : 6;
}
static SA_UNUSED int32_t sa_cx_cookie_jar_load(uint64_t h, void *ptr,
                                               int64_t len, void *out) {
  if (!out) return 1;
  *(uint64_t *)out = 0;
  sa_cx_jar *jar = sa_cx_jar_find(h);
  if (!jar) return 2;
  char *path;
  int bad = sa_cx_ck_path_arg(ptr, len, &path);
  if (bad) return bad;
  FILE *f = fopen(path, "rb");
  free(path);
  if (!f) return 6;
  uint64_t cap = 65536, n = 0;
  char *data = malloc((size_t)cap);
  int io_err = 0;
  for (;;) {
    if (n == cap) {
      if (cap > 16 * 1024 * 1024) {
        io_err = 1;
        break;
      }
      cap *= 2;
      data = realloc(data, (size_t)cap);
    }
    size_t got = fread(data + n, 1, (size_t)(cap - n), f);
    n += got;
    if (got == 0) {
      if (ferror(f)) io_err = 1;
      break;
    }
    if (n > 16 * 1024 * 1024) {
      io_err = 1;
      break;
    }
  }
  fclose(f);
  if (io_err) {
    free(data);
    return 6;
  }
  sa_cx_cookie **pending;
  uint64_t pending_n;
  if (!sa_cx_ck_parse_netscape(data, n, &pending, &pending_n)) {
    free(data);
    return 1;
  }
  free(data);
  for (uint64_t i = 0; i < pending_n; i++) sa_cx_jar_insert(jar, pending[i]);
  free(pending);
  *(uint64_t *)out = pending_n;
  return 0;
}
static SA_UNUSED int32_t sa_cx_cookie_jar_request_header(uint64_t h,
                                                         void *url_ptr,
                                                         int64_t url_len,
                                                         void *out_ptr,
                                                         void *out_len) {
  return sa_cx_jar_header_at(h, url_ptr, url_len, (int64_t)time(0), out_ptr,
                             out_len);
}
static SA_UNUSED int32_t sa_cx_cookie_jar_store_response(uint64_t h,
                                                         void *url_ptr,
                                                         int64_t url_len,
                                                         void *sc_ptr,
                                                         int64_t sc_len) {
  int32_t scratch = 0;
  return sa_cx_jar_store_at(h, url_ptr, url_len, sc_ptr, sc_len,
                            (int64_t)time(0), &scratch);
}
|};
  if crypto_present then emit {|/* F-class crypto_rest whole-family core helpers (muse 61117
   order 3): all 23 names mirrored from lib/interp.ml --
   md5/sha1/sha256/sha384/sha512 one-shot digests, hmac
   sha1/256/512 plus lowercase-hex forms, pbkdf2-hmac-sha256,
   hkdf-sha256, crypto_random_bytes (/dev/urandom, failure 6),
   crypto_timing_safe_equal (u32 out slot), pem_decode
   (label markers, colon header lines skipped, strict base64),
   x509_validity (UTCTime/GeneralizedTime to unix seconds),
   ecdsa signature DER<->raw, rsa_oaep_sha256_decrypt
   (MGF1-SHA256, every post-parse failure 4) and
   rsa_generate_keypair (1024..4096 even bits, e=65537, SPKI
   + PKCS#8, Miller-Rabin over the first 12 prime bases after
   small-prime trial division, exactly as the interpreter),
   plus hash_new/hash_update/hash_digest/buf_length over a
   string-handle table on the shared next_handle counter
   (base 100000).  DER parsing and the 30-bit-limb bignum
   modexp come from the B-class DER and bignum blocks.
   Lengths are int64: len <= 0 reads as empty (bytes_of_ptr),
   null with positive length fails 1 where the interpreter
   checks it.  No dependency beyond libc. */
static SA_UNUSED uint32_t sa_cx_cr_rotr32(uint32_t x, int n) {
  return (x >> n) | (x << (32 - n));
}
static SA_UNUSED uint32_t sa_cx_cr_rotl32(uint32_t x, int n) {
  return (x << n) | (x >> (32 - n));
}
static SA_UNUSED uint64_t sa_cx_cr_rotr64(uint64_t x, int n) {
  return (x >> n) | (x << (64 - n));
}
static SA_UNUSED const uint32_t sa_cx_cr_sha256_k[64] = {
  0x428a2f98U,0x71374491U,0xb5c0fbcfU,0xe9b5dba5U,0x3956c25bU,0x59f111f1U,
  0x923f82a4U,0xab1c5ed5U,0xd807aa98U,0x12835b01U,0x243185beU,0x550c7dc3U,
  0x72be5d74U,0x80deb1feU,0x9bdc06a7U,0xc19bf174U,0xe49b69c1U,0xefbe4786U,
  0x0fc19dc6U,0x240ca1ccU,0x2de92c6fU,0x4a7484aaU,0x5cb0a9dcU,0x76f988daU,
  0x983e5152U,0xa831c66dU,0xb00327c8U,0xbf597fc7U,0xc6e00bf3U,0xd5a79147U,
  0x06ca6351U,0x14292967U,0x27b70a85U,0x2e1b2138U,0x4d2c6dfcU,0x53380d13U,
  0x650a7354U,0x766a0abbU,0x81c2c92eU,0x92722c85U,0xa2bfe8a1U,0xa81a664bU,
  0xc24b8b70U,0xc76c51a3U,0xd192e819U,0xd6990624U,0xf40e3585U,0x106aa070U,
  0x19a4c116U,0x1e376c08U,0x2748774cU,0x34b0bcb5U,0x391c0cb3U,0x4ed8aa4aU,
  0x5b9cca4fU,0x682e6ff3U,0x748f82eeU,0x78a5636fU,0x84c87814U,0x8cc70208U,
  0x90befffaU,0xa4506cebU,0xbef9a3f7U,0xc67178f2U };
static SA_UNUSED void sa_cx_cr_sha256(const unsigned char *data,
                                      int64_t len, unsigned char *out) {
  uint32_t h[8] = { 0x6a09e667U,0xbb67ae85U,0x3c6ef372U,0xa54ff53aU,
                    0x510e527fU,0x9b05688cU,0x1f83d9abU,0x5be0cd19U };
  int64_t total = ((len + 9 + 63) / 64) * 64;
  unsigned char *msg = (unsigned char *)calloc((size_t)total, 1);
  uint64_t bitlen = (uint64_t)len * 8U;
  int64_t off;
  int i, t;
  if (len > 0) memcpy(msg, data, (size_t)len);
  msg[len] = 0x80;
  for (i = 0; i < 8; i++)
    msg[total - 8 + i] = (unsigned char)(bitlen >> (8 * (7 - i)));
  for (off = 0; off < total; off += 64) {
    uint32_t w[64];
    uint32_t a,b,c,d,e,f,g,hh;
    for (t = 0; t < 16; t++)
      w[t] = ((uint32_t)msg[off+t*4] << 24) | ((uint32_t)msg[off+t*4+1] << 16)
           | ((uint32_t)msg[off+t*4+2] << 8) | (uint32_t)msg[off+t*4+3];
    for (t = 16; t < 64; t++) {
      uint32_t s0 = sa_cx_cr_rotr32(w[t-15],7) ^ sa_cx_cr_rotr32(w[t-15],18)
                  ^ (w[t-15] >> 3);
      uint32_t s1 = sa_cx_cr_rotr32(w[t-2],17) ^ sa_cx_cr_rotr32(w[t-2],19)
                  ^ (w[t-2] >> 10);
      w[t] = w[t-16] + s0 + w[t-7] + s1;
    }
    a=h[0];b=h[1];c=h[2];d=h[3];e=h[4];f=h[5];g=h[6];hh=h[7];
    for (t = 0; t < 64; t++) {
      uint32_t s1 = sa_cx_cr_rotr32(e,6) ^ sa_cx_cr_rotr32(e,11)
                  ^ sa_cx_cr_rotr32(e,25);
      uint32_t ch = (e & f) ^ (~e & g);
      uint32_t t1 = hh + s1 + ch + sa_cx_cr_sha256_k[t] + w[t];
      uint32_t s0 = sa_cx_cr_rotr32(a,2) ^ sa_cx_cr_rotr32(a,13)
                  ^ sa_cx_cr_rotr32(a,22);
      uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
      uint32_t t2 = s0 + maj;
      hh=g;g=f;f=e;e=d+t1;d=c;c=b;b=a;a=t1+t2;
    }
    h[0]+=a;h[1]+=b;h[2]+=c;h[3]+=d;h[4]+=e;h[5]+=f;h[6]+=g;h[7]+=hh;
  }
  free(msg);
  for (i = 0; i < 8; i++)
    for (t = 0; t < 4; t++)
      out[i*4+t] = (unsigned char)(h[i] >> (8 * (3 - t)));
}
static SA_UNUSED const uint64_t sa_cx_cr_sha512_k[80] = {
  0x428a2f98d728ae22ULL,0x7137449123ef65cdULL,0xb5c0fbcfec4d3b2fULL,
  0xe9b5dba58189dbbcULL,0x3956c25bf348b538ULL,0x59f111f1b605d019ULL,
  0x923f82a4af194f9bULL,0xab1c5ed5da6d8118ULL,0xd807aa98a3030242ULL,
  0x12835b0145706fbeULL,0x243185be4ee4b28cULL,0x550c7dc3d5ffb4e2ULL,
  0x72be5d74f27b896fULL,0x80deb1fe3b1696b1ULL,0x9bdc06a725c71235ULL,
  0xc19bf174cf692694ULL,0xe49b69c19ef14ad2ULL,0xefbe4786384f25e3ULL,
  0x0fc19dc68b8cd5b5ULL,0x240ca1cc77ac9c65ULL,0x2de92c6f592b0275ULL,
  0x4a7484aa6ea6e483ULL,0x5cb0a9dcbd41fbd4ULL,0x76f988da831153b5ULL,
  0x983e5152ee66dfabULL,0xa831c66d2db43210ULL,0xb00327c898fb213fULL,
  0xbf597fc7beef0ee4ULL,0xc6e00bf33da88fc2ULL,0xd5a79147930aa725ULL,
  0x06ca6351e003826fULL,0x142929670a0e6e70ULL,0x27b70a8546d22ffcULL,
  0x2e1b21385c26c926ULL,0x4d2c6dfc5ac42aedULL,0x53380d139d95b3dfULL,
  0x650a73548baf63deULL,0x766a0abb3c77b2a8ULL,0x81c2c92e47edaee6ULL,
  0x92722c851482353bULL,0xa2bfe8a14cf10364ULL,0xa81a664bbc423001ULL,
  0xc24b8b70d0f89791ULL,0xc76c51a30654be30ULL,0xd192e819d6ef5218ULL,
  0xd69906245565a910ULL,0xf40e35855771202aULL,0x106aa07032bbd1b8ULL,
  0x19a4c116b8d2d0c8ULL,0x1e376c085141ab53ULL,0x2748774cdf8eeb99ULL,
  0x34b0bcb5e19b48a8ULL,0x391c0cb3c5c95a63ULL,0x4ed8aa4ae3418acbULL,
  0x5b9cca4f7763e373ULL,0x682e6ff3d6b2b8a3ULL,0x748f82ee5defb2fcULL,
  0x78a5636f43172f60ULL,0x84c87814a1f0ab72ULL,0x8cc702081a6439ecULL,
  0x90befffa23631e28ULL,0xa4506cebde82bde9ULL,0xbef9a3f7b2c67915ULL,
  0xc67178f2e372532bULL,0xca273eceea26619cULL,0xd186b8c721c0c207ULL,
  0xeada7dd6cde0eb1eULL,0xf57d4f7fee6ed178ULL,0x06f067aa72176fbaULL,
  0x0a637dc5a2c898a6ULL,0x113f9804bef90daeULL,0x1b710b35131c471bULL,
  0x28db77f523047d84ULL,0x32caab7b40c72493ULL,0x3c9ebe0a15c9bebcULL,
  0x431d67c49c100d4cULL,0x4cc5d4becb3e42b6ULL,0x597f299cfc657e2aULL,
  0x5fcb6fab3ad6faecULL,0x6c44198c4a475817ULL };
static SA_UNUSED void sa_cx_cr_sha512_gen(const uint64_t *h0, int words,
                                          const unsigned char *data,
                                          int64_t len, unsigned char *out) {
  uint64_t h[8];
  int64_t total = ((len + 17 + 127) / 128) * 128;
  unsigned char *msg = (unsigned char *)calloc((size_t)total, 1);
  uint64_t bitlen = (uint64_t)len * 8U;
  int64_t off;
  int i, t;
  for (i = 0; i < 8; i++) h[i] = h0[i];
  if (len > 0) memcpy(msg, data, (size_t)len);
  msg[len] = 0x80;
  for (i = 0; i < 8; i++)
    msg[total - 8 + i] = (unsigned char)(bitlen >> (8 * (7 - i)));
  for (off = 0; off < total; off += 128) {
    uint64_t w[80];
    uint64_t a,b,c,d,e,f,g,hh;
    for (t = 0; t < 16; t++) {
      uint64_t v = 0;
      for (i = 0; i < 8; i++) v = (v << 8) | msg[off + t*8 + i];
      w[t] = v;
    }
    for (t = 16; t < 80; t++) {
      uint64_t s0 = sa_cx_cr_rotr64(w[t-15],1) ^ sa_cx_cr_rotr64(w[t-15],8)
                  ^ (w[t-15] >> 7);
      uint64_t s1 = sa_cx_cr_rotr64(w[t-2],19) ^ sa_cx_cr_rotr64(w[t-2],61)
                  ^ (w[t-2] >> 6);
      w[t] = w[t-16] + s0 + w[t-7] + s1;
    }
    a=h[0];b=h[1];c=h[2];d=h[3];e=h[4];f=h[5];g=h[6];hh=h[7];
    for (t = 0; t < 80; t++) {
      uint64_t s1 = sa_cx_cr_rotr64(e,14) ^ sa_cx_cr_rotr64(e,18)
                  ^ sa_cx_cr_rotr64(e,41);
      uint64_t ch = (e & f) ^ (~e & g);
      uint64_t t1 = hh + s1 + ch + sa_cx_cr_sha512_k[t] + w[t];
      uint64_t s0 = sa_cx_cr_rotr64(a,28) ^ sa_cx_cr_rotr64(a,34)
                  ^ sa_cx_cr_rotr64(a,39);
      uint64_t maj = (a & b) ^ (a & c) ^ (b & c);
      uint64_t t2 = s0 + maj;
      hh=g;g=f;f=e;e=d+t1;d=c;c=b;b=a;a=t1+t2;
    }
    h[0]+=a;h[1]+=b;h[2]+=c;h[3]+=d;h[4]+=e;h[5]+=f;h[6]+=g;h[7]+=hh;
  }
  free(msg);
  for (i = 0; i < words; i++)
    for (t = 0; t < 8; t++)
      out[i*8+t] = (unsigned char)(h[i] >> (8 * (7 - t)));
}
static SA_UNUSED void sa_cx_cr_sha512(const unsigned char *data,
                                      int64_t len, unsigned char *out) {
  static const uint64_t h0[8] = {
    0x6a09e667f3bcc908ULL,0xbb67ae8584caa73bULL,0x3c6ef372fe94f82bULL,
    0xa54ff53a5f1d36f1ULL,0x510e527fade682d1ULL,0x9b05688c2b3e6c1fULL,
    0x1f83d9abfb41bd6bULL,0x5be0cd19137e2179ULL };
  sa_cx_cr_sha512_gen(h0, 8, data, len, out);
}
static SA_UNUSED void sa_cx_cr_sha384(const unsigned char *data,
                                      int64_t len, unsigned char *out) {
  static const uint64_t h0[8] = {
    0xcbbb9d5dc1059ed8ULL,0x629a292a367cd507ULL,0x9159015a3070dd17ULL,
    0x152fecd8f70e5939ULL,0x67332667ffc00b31ULL,0x8eb44a8768581511ULL,
    0xdb0c2e0d64f98fa7ULL,0x47b5481dbefa4fa4ULL };
  sa_cx_cr_sha512_gen(h0, 6, data, len, out);
}
static SA_UNUSED void sa_cx_cr_sha1(const unsigned char *data,
                                    int64_t len, unsigned char *out) {
  uint32_t h[5] = { 0x67452301U,0xefcdab89U,0x98badcfeU,0x10325476U,
                    0xc3d2e1f0U };
  int64_t total = ((len + 9 + 63) / 64) * 64;
  unsigned char *msg = (unsigned char *)calloc((size_t)total, 1);
  uint64_t bitlen = (uint64_t)len * 8U;
  int64_t off;
  int i, t;
  if (len > 0) memcpy(msg, data, (size_t)len);
  msg[len] = 0x80;
  for (i = 0; i < 8; i++)
    msg[total - 8 + i] = (unsigned char)(bitlen >> (8 * (7 - i)));
  for (off = 0; off < total; off += 64) {
    uint32_t w[80];
    uint32_t a,b,c,d,e;
    for (t = 0; t < 16; t++)
      w[t] = ((uint32_t)msg[off+t*4] << 24) | ((uint32_t)msg[off+t*4+1] << 16)
           | ((uint32_t)msg[off+t*4+2] << 8) | (uint32_t)msg[off+t*4+3];
    for (t = 16; t < 80; t++)
      w[t] = sa_cx_cr_rotl32(w[t-3] ^ w[t-8] ^ w[t-14] ^ w[t-16], 1);
    a=h[0];b=h[1];c=h[2];d=h[3];e=h[4];
    for (t = 0; t < 80; t++) {
      uint32_t f, k, tmp;
      if (t < 20) { f = (b & c) | (~b & d); k = 0x5a827999U; }
      else if (t < 40) { f = b ^ c ^ d; k = 0x6ed9eba1U; }
      else if (t < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8f1bbcdcU; }
      else { f = b ^ c ^ d; k = 0xca62c1d6U; }
      tmp = sa_cx_cr_rotl32(a,5) + f + e + k + w[t];
      e=d;d=c;c=sa_cx_cr_rotl32(b,30);b=a;a=tmp;
    }
    h[0]+=a;h[1]+=b;h[2]+=c;h[3]+=d;h[4]+=e;
  }
  free(msg);
  for (i = 0; i < 5; i++)
    for (t = 0; t < 4; t++)
      out[i*4+t] = (unsigned char)(h[i] >> (8 * (3 - t)));
}
static SA_UNUSED const uint32_t sa_cx_cr_md5_k[64] = {
  0xd76aa478U,0xe8c7b756U,0x242070dbU,0xc1bdceeeU,0xf57c0fafU,0x4787c62aU,
  0xa8304613U,0xfd469501U,0x698098d8U,0x8b44f7afU,0xffff5bb1U,0x895cd7beU,
  0x6b901122U,0xfd987193U,0xa679438eU,0x49b40821U,0xf61e2562U,0xc040b340U,
  0x265e5a51U,0xe9b6c7aaU,0xd62f105dU,0x02441453U,0xd8a1e681U,0xe7d3fbc8U,
  0x21e1cde6U,0xc33707d6U,0xf4d50d87U,0x455a14edU,0xa9e3e905U,0xfcefa3f8U,
  0x676f02d9U,0x8d2a4c8aU,0xfffa3942U,0x8771f681U,0x6d9d6122U,0xfde5380cU,
  0xa4beea44U,0x4bdecfa9U,0xf6bb4b60U,0xbebfbc70U,0x289b7ec6U,0xeaa127faU,
  0xd4ef3085U,0x04881d05U,0xd9d4d039U,0xe6db99e5U,0x1fa27cf8U,0xc4ac5665U,
  0xf4292244U,0x432aff97U,0xab9423a7U,0xfc93a039U,0x655b59c3U,0x8f0ccc92U,
  0xffeff47dU,0x85845dd1U,0x6fa87e4fU,0xfe2ce6e0U,0xa3014314U,0x4e0811a1U,
  0xf7537e82U,0xbd3af235U,0x2ad7d2bbU,0xeb86d391U };
static SA_UNUSED void sa_cx_cr_md5(const unsigned char *data,
                                   int64_t len, unsigned char *out) {
  static const int s_shifts[64] = {
    7,12,17,22,7,12,17,22,7,12,17,22,7,12,17,22,
    5,9,14,20,5,9,14,20,5,9,14,20,5,9,14,20,
    4,11,16,23,4,11,16,23,4,11,16,23,4,11,16,23,
    6,10,15,21,6,10,15,21,6,10,15,21,6,10,15,21 };
  uint32_t a0=0x67452301U, b0=0xefcdab89U, c0=0x98badcfeU, d0=0x10325476U;
  int64_t total = ((len + 9 + 63) / 64) * 64;
  unsigned char *msg = (unsigned char *)calloc((size_t)total, 1);
  uint64_t bitlen = (uint64_t)len * 8U;
  int64_t off;
  int i;
  if (len > 0) memcpy(msg, data, (size_t)len);
  msg[len] = 0x80;
  for (i = 0; i < 8; i++)
    msg[total - 8 + i] = (unsigned char)(bitlen >> (8 * i));
  for (off = 0; off < total; off += 64) {
    uint32_t m[16], a=a0, b=b0, c=c0, d=d0;
    for (i = 0; i < 16; i++)
      m[i] = (uint32_t)msg[off+i*4] | ((uint32_t)msg[off+i*4+1] << 8)
           | ((uint32_t)msg[off+i*4+2] << 16) | ((uint32_t)msg[off+i*4+3] << 24);
    for (i = 0; i < 64; i++) {
      uint32_t f, tmp;
      int g;
      if (i < 16) { f = (b & c) | (~b & d); g = i; }
      else if (i < 32) { f = (d & b) | (~d & c); g = (5*i + 1) % 16; }
      else if (i < 48) { f = b ^ c ^ d; g = (3*i + 5) % 16; }
      else { f = c ^ (b | ~d); g = (7*i) % 16; }
      tmp = a + f + sa_cx_cr_md5_k[i] + m[g];
      a = d; d = c; c = b;
      b = b + sa_cx_cr_rotl32(tmp, s_shifts[i]);
    }
    a0+=a; b0+=b; c0+=c; d0+=d;
  }
  free(msg);
  {
    uint32_t hs[4];
    int j;
    hs[0]=a0; hs[1]=b0; hs[2]=c0; hs[3]=d0;
    for (i = 0; i < 4; i++)
      for (j = 0; j < 4; j++)
        out[i*4+j] = (unsigned char)(hs[i] >> (8 * j));
  }
}
/* digest selector: 0 md5/16, 1 sha1/20, 2 sha256/32, 3 sha384/48,
   4 sha512/64 */
static SA_UNUSED int64_t sa_cx_cr_digest_len(int alg) {
  static const int lens[5] = { 16, 20, 32, 48, 64 };
  return lens[alg];
}
static SA_UNUSED void sa_cx_cr_digest(int alg, const unsigned char *data,
                                      int64_t len, unsigned char *out) {
  if (len < 0) len = 0;
  switch (alg) {
    case 0: sa_cx_cr_md5(data, len, out); break;
    case 1: sa_cx_cr_sha1(data, len, out); break;
    case 2: sa_cx_cr_sha256(data, len, out); break;
    case 3: sa_cx_cr_sha384(data, len, out); break;
    default: sa_cx_cr_sha512(data, len, out); break;
  }
}
static SA_UNUSED int32_t sa_cx_cr_hash(int alg, void *data, int64_t dlen,
                                       void *out) {
  if (!out) return 1;
  if (dlen > 0 && !data) return 1;
  sa_cx_cr_digest(alg, (const unsigned char *)data, dlen,
                  (unsigned char *)out);
  return 0;
}
static SA_UNUSED void sa_cx_cr_hmac(int alg, int64_t block,
                                    const unsigned char *key, int64_t klen,
                                    const unsigned char *msg, int64_t mlen,
                                    unsigned char *out) {
  unsigned char k0[128];
  unsigned char *buf;
  int64_t i;
  if (klen < 0) klen = 0;
  if (mlen < 0) mlen = 0;
  memset(k0, 0, sizeof k0);
  if (klen > block) sa_cx_cr_digest(alg, key, klen, k0);
  else if (klen > 0) memcpy(k0, key, (size_t)klen);
  buf = (unsigned char *)malloc((size_t)(block + mlen));
  for (i = 0; i < block; i++) buf[i] = (unsigned char)(k0[i] ^ 0x36);
  if (mlen > 0) memcpy(buf + block, msg, (size_t)mlen);
  sa_cx_cr_digest(alg, buf, block + mlen, out);
  free(buf);
  buf = (unsigned char *)malloc((size_t)(block + sa_cx_cr_digest_len(alg)));
  for (i = 0; i < block; i++) buf[i] = (unsigned char)(k0[i] ^ 0x5c);
  memcpy(buf + block, out, (size_t)sa_cx_cr_digest_len(alg));
  sa_cx_cr_digest(alg, buf, block + sa_cx_cr_digest_len(alg), out);
  free(buf);
}
static SA_UNUSED int32_t sa_cx_cr_hmac_entry(int alg, int64_t block,
                                             void *key, int64_t klen,
                                             void *msg, int64_t mlen,
                                             void *out) {
  if (!out) return 1;
  if ((klen > 0 && !key) || (mlen > 0 && !msg)) return 1;
  sa_cx_cr_hmac(alg, block, (const unsigned char *)key, klen,
                (const unsigned char *)msg, mlen, (unsigned char *)out);
  return 0;
}
static SA_UNUSED int32_t sa_cx_cr_hmac_hex(int alg, void *key, int64_t klen,
                                           void *msg, int64_t mlen,
                                           void *out, int64_t cap,
                                           void *out_len) {
  static const char tbl[] = "0123456789abcdef";
  unsigned char dig[32];
  int64_t need = alg == 1 ? 40 : 64;
  int64_t i;
  if (!out_len) return 1;
  *(uint64_t *)out_len = (uint64_t)need;
  if (cap < need) return 9;
  if ((klen > 0 && !key) || (mlen > 0 && !msg) || !out) return 1;
  sa_cx_cr_hmac(alg, 64, (const unsigned char *)key, klen,
                (const unsigned char *)msg, mlen, dig);
  for (i = 0; i < need / 2; i++) {
    ((char *)out)[2*i] = tbl[dig[i] >> 4];
    ((char *)out)[2*i+1] = tbl[dig[i] & 15];
  }
  return 0;
}
static SA_UNUSED int32_t sa_cx_cr_pbkdf2(void *pw, int64_t pwlen,
                                         void *salt, int64_t slen,
                                         int64_t iterations, void *out,
                                         int64_t out_len) {
  int64_t done = 0;
  uint32_t block = 1;
  if (iterations < 1 || out_len < 0) return 1;
  if (out_len > 0 && !out) return 1;
  if ((pwlen > 0 && !pw) || (slen > 0 && !salt)) return 1;
  if (pwlen < 0) pwlen = 0;
  if (slen < 0) slen = 0;
  while (done < out_len) {
    unsigned char *sbuf = (unsigned char *)malloc((size_t)(slen + 4));
    unsigned char u[32], t[32];
    int64_t it, take;
    int i;
    if (slen > 0) memcpy(sbuf, salt, (size_t)slen);
    sbuf[slen] = (unsigned char)(block >> 24);
    sbuf[slen+1] = (unsigned char)(block >> 16);
    sbuf[slen+2] = (unsigned char)(block >> 8);
    sbuf[slen+3] = (unsigned char)block;
    sa_cx_cr_hmac(2, 64, (const unsigned char *)pw, pwlen, sbuf, slen + 4, u);
    free(sbuf);
    memcpy(t, u, 32);
    for (it = 2; it <= iterations; it++) {
      sa_cx_cr_hmac(2, 64, (const unsigned char *)pw, pwlen, u, 32, u);
      for (i = 0; i < 32; i++) t[i] = (unsigned char)(t[i] ^ u[i]);
    }
    take = out_len - done < 32 ? out_len - done : 32;
    memcpy((unsigned char *)out + done, t, (size_t)take);
    done += take;
    block++;
  }
  return 0;
}
static SA_UNUSED int32_t sa_cx_cr_hkdf(void *salt, int64_t slen,
                                       void *ikm, int64_t ilen,
                                       void *info, int64_t flen,
                                       void *out, int64_t out_len) {
  unsigned char prk[32], prev[32];
  int64_t done = 0, prev_len = 0;
  int counter = 1;
  if (out_len < 0 || out_len > 255 * 32) return 1;
  if (out_len > 0 && !out) return 1;
  if ((slen > 0 && !salt) || (ilen > 0 && !ikm) || (flen > 0 && !info))
    return 1;
  if (slen <= 0) {
    unsigned char zeros[32];
    memset(zeros, 0, sizeof zeros);
    sa_cx_cr_hmac(2, 64, zeros, 32, (const unsigned char *)ikm,
                  ilen < 0 ? 0 : ilen, prk);
  } else {
    sa_cx_cr_hmac(2, 64, (const unsigned char *)salt, slen,
                  (const unsigned char *)ikm, ilen < 0 ? 0 : ilen, prk);
  }
  if (flen < 0) flen = 0;
  while (done < out_len) {
    unsigned char *buf =
      (unsigned char *)malloc((size_t)(prev_len + flen + 1));
    int64_t take;
    if (prev_len > 0) memcpy(buf, prev, (size_t)prev_len);
    if (flen > 0) memcpy(buf + prev_len, info, (size_t)flen);
    buf[prev_len + flen] = (unsigned char)counter;
    sa_cx_cr_hmac(2, 64, prk, 32, buf, prev_len + flen + 1, prev);
    free(buf);
    prev_len = 32;
    take = out_len - done < 32 ? out_len - done : 32;
    memcpy((unsigned char *)out + done, prev, (size_t)take);
    done += take;
    counter++;
  }
  return 0;
}
static SA_UNUSED int32_t sa_cx_cr_random(void *out, int64_t len) {
  FILE *f;
  size_t got;
  if (len == 0) return 0;
  if (!out) return 1;
  if (len < 0) return 6;
  f = fopen("/dev/urandom", "rb");
  if (!f) return 6;
  got = fread(out, 1, (size_t)len, f);
  fclose(f);
  return got == (size_t)len ? 0 : 6;
}
static SA_UNUSED int32_t sa_cx_cr_timing_equal(void *a, int64_t alen,
                                               void *b, int64_t blen,
                                               void *out) {
  int64_t i;
  unsigned diff = 0;
  if (!out) return 1;
  *(uint32_t *)out = 0;
  if ((alen > 0 && !a) || (blen > 0 && !b)) return 1;
  if (alen != blen) return 0;
  if (alen < 0) alen = 0;
  for (i = 0; i < alen; i++)
    diff |= (unsigned)(((const unsigned char *)a)[i]
                       ^ ((const unsigned char *)b)[i]);
  if (diff == 0) *(uint32_t *)out = 1;
  return 0;
}
/* pem_decode mirror: first begin/end marker pair for the label,
   body lines trimmed, empty and colon-bearing lines skipped,
   strict base64 (groups of 4, '=' only as group tail). */
static SA_UNUSED int sa_cx_cr_b64_val(unsigned char c) {
  if (c >= 'A' && c <= 'Z') return c - 'A';
  if (c >= 'a' && c <= 'z') return c - 'a' + 26;
  if (c >= '0' && c <= '9') return c - '0' + 52;
  if (c == '+') return 62;
  if (c == '/') return 63;
  return -1;
}
static SA_UNUSED int64_t sa_cx_cr_find_sub(const unsigned char *hay,
                                           int64_t n,
                                           const unsigned char *needle,
                                           int64_t m, int64_t start) {
  int64_t i;
  for (i = start; i + m <= n; i++)
    if (memcmp(hay + i, needle, (size_t)m) == 0) return i;
  return -1;
}
static SA_UNUSED int32_t sa_cx_cr_pem_decode(void *pem, int64_t pem_len,
                                             void *label, int64_t label_len,
                                             void *out, int64_t cap,
                                             void *out_len) {
  unsigned char *begin_m, *end_m, *b64, *dec;
  int64_t mlen, bpos, epos, body_start, blen = 0, dlen = 0, i;
  if (!out_len) return 1;
  if ((pem_len > 0 && !pem) || (label_len > 0 && !label)) return 1;
  if (pem_len < 0) pem_len = 0;
  if (label_len < 0) label_len = 0;
  mlen = label_len + 16;
  begin_m = (unsigned char *)malloc((size_t)mlen);
  end_m = (unsigned char *)malloc((size_t)mlen);
  memcpy(begin_m, "-----BEGIN ", 11);
  if (label_len > 0) memcpy(begin_m + 11, label, (size_t)label_len);
  memcpy(begin_m + 11 + label_len, "-----", 5);
  memcpy(end_m, "-----END ", 9);
  if (label_len > 0) memcpy(end_m + 9, label, (size_t)label_len);
  memcpy(end_m + 9 + label_len, "-----", 5);
  bpos = sa_cx_cr_find_sub((const unsigned char *)pem, pem_len,
                           begin_m, 11 + label_len + 5, 0);
  if (bpos < 0) {
    free(begin_m); free(end_m);
    *(uint64_t *)out_len = 0;
    return 3;
  }
  body_start = bpos + 11 + label_len + 5;
  epos = sa_cx_cr_find_sub((const unsigned char *)pem, pem_len,
                           end_m, 9 + label_len + 5, body_start);
  free(begin_m); free(end_m);
  if (epos < 0) {
    *(uint64_t *)out_len = 0;
    return 3;
  }
  b64 = (unsigned char *)malloc((size_t)(epos - body_start + 1));
  i = body_start;
  while (i < epos) {
    int64_t ls = i, le, ts, te, j;
    int colon = 0;
    while (i < epos && ((const unsigned char *)pem)[i] != '\n') i++;
    le = i;
    if (i < epos) i++;
    ts = ls; te = le;
    while (ts < te && (((const unsigned char *)pem)[ts] == ' '
                       || ((const unsigned char *)pem)[ts] == '\t'
                       || ((const unsigned char *)pem)[ts] == '\r'
                       || ((const unsigned char *)pem)[ts] == '\n'
                       || ((const unsigned char *)pem)[ts] == '\v'
                       || ((const unsigned char *)pem)[ts] == '\f')) ts++;
    while (te > ts && (((const unsigned char *)pem)[te-1] == ' '
                       || ((const unsigned char *)pem)[te-1] == '\t'
                       || ((const unsigned char *)pem)[te-1] == '\r'
                       || ((const unsigned char *)pem)[te-1] == '\n'
                       || ((const unsigned char *)pem)[te-1] == '\v'
                       || ((const unsigned char *)pem)[te-1] == '\f')) te--;
    if (ts == te) continue;
    for (j = ts; j < te; j++)
      if (((const unsigned char *)pem)[j] == ':') colon = 1;
    if (colon) continue;
    memcpy(b64 + blen, (const unsigned char *)pem + ts, (size_t)(te - ts));
    blen += te - ts;
  }
  dec = (unsigned char *)malloc((size_t)(blen * 3 / 4 + 3));
  i = 0;
  while (i < blen) {
    int v0, v1, v2, v3;
    if (blen - i < 4) { free(b64); free(dec); return 1; }
    v0 = sa_cx_cr_b64_val(b64[i]);
    v1 = sa_cx_cr_b64_val(b64[i+1]);
    v2 = b64[i+2] == '=' ? 0 : sa_cx_cr_b64_val(b64[i+2]);
    v3 = b64[i+3] == '=' ? 0 : sa_cx_cr_b64_val(b64[i+3]);
    if (v0 < 0 || v1 < 0 || v2 < 0 || v3 < 0) {
      free(b64); free(dec); return 1;
    }
    dec[dlen++] = (unsigned char)((v0 << 2) | (v1 >> 4));
    if (b64[i+2] != '=')
      dec[dlen++] = (unsigned char)(((v1 & 15) << 4) | (v2 >> 2));
    if (b64[i+3] != '=')
      dec[dlen++] = (unsigned char)(((v2 & 3) << 6) | v3);
    i += 4;
  }
  free(b64);
  *(uint64_t *)out_len = (uint64_t)dlen;
  if (dlen > cap) { free(dec); return 9; }
  if (!out) { free(dec); return 1; }
  if (dlen > 0) memcpy(out, dec, (size_t)dlen);
  free(dec);
  return 0;
}
/* x509_validity mirror over the sa_cx_der_* block */
static SA_UNUSED int64_t sa_cx_cr_days_from_civil(int64_t y0, int64_t m,
                                                  int64_t d) {
  int64_t y = m <= 2 ? y0 - 1 : y0;
  int64_t era = y >= 0 ? y / 400 : -((-y + 399) / 400);
  int64_t yoe = y - era * 400;
  int64_t mp = m > 2 ? m - 3 : m + 9;
  int64_t doy = (153 * mp + 2) / 5 + d - 1;
  int64_t doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
  return era * 146097 + doe - 719468;
}
static SA_UNUSED int sa_cx_cr_parse_uint(const unsigned char *b, int64_t n,
                                         int64_t *out) {
  int64_t v = 0, i;
  if (n <= 0) return 0;
  for (i = 0; i < n; i++) {
    if (b[i] < '0' || b[i] > '9') return 0;
    v = v * 10 + b[i] - '0';
  }
  *out = v;
  return 1;
}
static SA_UNUSED int sa_cx_cr_parse_time(const sa_cx_der_elem *e,
                                         int64_t *out) {
  const unsigned char *b = e->content;
  int64_t year, mo, dy, hh, mi, ss;
  const unsigned char *rest;
  if (e->tag == 0x17) {
    int64_t yy;
    if (e->clen != 13 || b[12] != 'Z') return 0;
    if (!sa_cx_cr_parse_uint(b, 2, &yy)) return 0;
    year = yy < 50 ? 2000 + yy : 1900 + yy;
    rest = b + 2;
  } else if (e->tag == 0x18) {
    if (e->clen != 15 || b[14] != 'Z') return 0;
    if (!sa_cx_cr_parse_uint(b, 4, &year)) return 0;
    rest = b + 4;
  } else return 0;
  if (!sa_cx_cr_parse_uint(rest, 2, &mo)
      || !sa_cx_cr_parse_uint(rest + 2, 2, &dy)
      || !sa_cx_cr_parse_uint(rest + 4, 2, &hh)
      || !sa_cx_cr_parse_uint(rest + 6, 2, &mi)
      || !sa_cx_cr_parse_uint(rest + 8, 2, &ss)) return 0;
  if (mo < 1 || mo > 12 || dy < 1 || dy > 31 || hh > 23 || mi > 59 || ss > 60)
    return 0;
  *out = sa_cx_cr_days_from_civil(year, mo, dy) * 86400
       + hh * 3600 + mi * 60 + ss;
  return 1;
}
static SA_UNUSED int32_t sa_cx_cr_x509_validity(void *cert, int64_t clen,
                                                void *out_nb, void *out_na) {
  sa_cx_der_elem outer, okids[1], kids[8], vkids[2];
  int cnt, kcnt, base, vcnt;
  int64_t nb, na;
  if (!out_nb || !out_na) return 1;
  if (clen < 0 || (clen > 0 && !cert)) return 1;
  if (!sa_cx_der_top((const unsigned char *)cert, clen, 0x30, &outer))
    return 1;
  if (!sa_cx_der_children(&outer, okids, 1, &cnt) || cnt < 1) return 1;
  if (!sa_cx_der_children(&okids[0], kids, 8, &kcnt)) return 1;
  base = (kcnt >= 1 && kids[0].tag == 0xa0) ? 1 : 0;
  if (kcnt - base < 6) return 1;
  if (!sa_cx_der_children(&kids[base + 3], vkids, 2, &vcnt) || vcnt < 2)
    return 1;
  if (!sa_cx_cr_parse_time(&vkids[0], &nb)
      || !sa_cx_cr_parse_time(&vkids[1], &na)) return 1;
  *(int64_t *)out_nb = nb;
  *(int64_t *)out_na = na;
  return 0;
}
/* ecdsa signature DER<->raw mirror */
static SA_UNUSED int sa_cx_cr_ecdsa_der_int(const sa_cx_der_elem *e,
                                            unsigned char *out32) {
  const unsigned char *b = e->content;
  int64_t n = e->clen, start = 0, mag_len;
  const unsigned char *mag;
  if (e->tag != 0x02 || n == 0) return 0;
  if (b[0] & 0x80) return 0;
  while (start < n - 1 && b[start] == 0 && (b[start+1] & 0x80) == 0)
    start++;
  if (start > 0 || (n > 1 && b[0] == 0 && (b[1] & 0x80) == 0)) return 0;
  mag = b[0] == 0 ? b + 1 : b;
  mag_len = b[0] == 0 ? n - 1 : n;
  if (mag_len > 32) return 0;
  memset(out32, 0, 32);
  memcpy(out32 + 32 - mag_len, mag, (size_t)mag_len);
  return 1;
}
static SA_UNUSED int32_t sa_cx_cr_ecdsa_der_to_raw(void *der, int64_t dlen,
                                                   void *out) {
  sa_cx_der_elem outer, kids[2];
  int cnt;
  unsigned char raw[64];
  if (!out) return 1;
  if (dlen < 0 || (dlen > 0 && !der)) return 1;
  if (!sa_cx_der_top((const unsigned char *)der, dlen, 0x30, &outer))
    return 1;
  if (!sa_cx_der_children(&outer, kids, 2, &cnt) || cnt != 2) return 1;
  if (!sa_cx_cr_ecdsa_der_int(&kids[0], raw)
      || !sa_cx_cr_ecdsa_der_int(&kids[1], raw + 32)) return 1;
  memcpy(out, raw, 64);
  return 0;
}
static SA_UNUSED int32_t sa_cx_cr_ecdsa_raw_to_der(void *raw, void *out,
                                                   int64_t cap,
                                                   void *out_len) {
  unsigned char der[72];
  int64_t dlen = 0;
  int comp;
  if (!raw) return 1;
  for (comp = 0; comp < 2; comp++) {
    const unsigned char *b = (const unsigned char *)raw + comp * 32;
    int start = 0, mag_len, body_len;
    while (start < 31 && b[start] == 0) start++;
    mag_len = 32 - start;
    if (mag_len == 1 && b[start] == 0) return 1;
    body_len = mag_len + ((b[start] & 0x80) ? 1 : 0);
    der[2 + dlen] = 0x02;
    der[3 + dlen] = (unsigned char)body_len;
    if (b[start] & 0x80) der[4 + dlen] = 0;
    memcpy(der + 4 + dlen + ((b[start] & 0x80) ? 1 : 0), b + start,
           (size_t)mag_len);
    dlen += 2 + body_len;
  }
  der[0] = 0x30;
  der[1] = (unsigned char)dlen;
  return sa_cx_der_write_out(out, cap, out_len, der, dlen + 2);
}
/* rsa OAEP-SHA256 decrypt mirror over sa_cx_bn_* modexp */
static SA_UNUSED void sa_cx_cr_mgf1(const unsigned char *seed,
                                    int64_t seed_len, unsigned char *out,
                                    int64_t out_len) {
  int64_t done = 0;
  uint32_t counter = 0;
  while (done < out_len) {
    unsigned char *buf = (unsigned char *)malloc((size_t)(seed_len + 4));
    unsigned char dig[32];
    int64_t take;
    memcpy(buf, seed, (size_t)seed_len);
    buf[seed_len] = (unsigned char)(counter >> 24);
    buf[seed_len+1] = (unsigned char)(counter >> 16);
    buf[seed_len+2] = (unsigned char)(counter >> 8);
    buf[seed_len+3] = (unsigned char)counter;
    sa_cx_cr_sha256(buf, seed_len + 4, dig);
    free(buf);
    take = out_len - done < 32 ? out_len - done : 32;
    memcpy(out + done, dig, (size_t)take);
    done += take;
    counter++;
  }
}
static SA_UNUSED int32_t sa_cx_cr_rsa_oaep_decrypt(
    void *key, int64_t klen, void *label, int64_t llen, void *ct,
    int64_t clen, void *out, int64_t cap, void *out_len) {
  const unsigned char *n_bytes, *d_bytes;
  int64_t nlen, dlen, k, i, sep;
  uint32_t n[SA_CX_BN_LIMBS], c[SA_CX_BN_LIMBS], m[SA_CX_BN_LIMBS];
  int l;
  unsigned char em[512], seed[32], db[512], mask[512], lhash[32];
  int bad = 0;
  if (!out_len) return 1;
  *(uint64_t *)out_len = 0;
  if (klen < 0 || llen < 0 || clen < 0
      || (klen > 0 && !key) || (llen > 0 && !label)
      || (clen > 0 && !ct)) return 1;
  if (!sa_cx_der_rsa_private((const unsigned char *)key, klen,
                             &n_bytes, &nlen, &d_bytes, &dlen)) return 1;
  k = nlen;
  if (clen != k || k < 66 || k > 512) return 4;
  l = sa_cx_bn_limbs(k);
  sa_cx_bn_of_bytes(n_bytes, nlen, n, l);
  sa_cx_bn_of_bytes((const unsigned char *)ct, clen, c, l);
  if (sa_cx_bn_cmp(c, l, n, l) >= 0) return 4;
  sa_cx_bn_modexp(c, d_bytes, dlen, n, l, m);
  sa_cx_bn_to_bytes(m, l, em, k);
  if (em[0] != 0) return 4;
  sa_cx_cr_mgf1(em + 33, k - 33, mask, 32);
  for (i = 0; i < 32; i++) seed[i] = (unsigned char)(em[1 + i] ^ mask[i]);
  sa_cx_cr_mgf1(seed, 32, mask, k - 33);
  for (i = 0; i < k - 33; i++) db[i] = (unsigned char)(em[33 + i] ^ mask[i]);
  sa_cx_cr_sha256((const unsigned char *)label, llen, lhash);
  if (memcmp(db, lhash, 32) != 0) return 4;
  sep = -1;
  for (i = 32; i < k - 33; i++) {
    if (sep < 0) {
      if (db[i] == 0x01) sep = i;
      else if (db[i] != 0) bad = 1;
    }
  }
  if (bad || sep < 0) return 4;
  *(uint64_t *)out_len = (uint64_t)(k - 33 - sep - 1);
  if (k - 33 - sep - 1 > cap) return 9;
  if (!out) return 1;
  if (k - 33 - sep - 1 > 0)
    memcpy(out, db + sep + 1, (size_t)(k - 33 - sep - 1));
  return 0;
}
/* rsa keygen mirror: 30-bit-limb arithmetic beyond the modexp
   core (add/sub/mul/divmod/gcd/small ops), Miller-Rabin with
   the interpreter's bases, DER encode of SPKI + PKCS#8.  Limb
   arrays are fixed SA_CX_BN_LIMBS (138) with explicit lengths;
   4096-bit values fit. */
static SA_UNUSED int sa_cx_cr_bn_bitlen(const uint32_t *a, int l) {
  int i, bits;
  for (i = l - 1; i >= 0; i--) {
    if (a[i] != 0) {
      bits = i * 30;
      {
        uint32_t v = a[i];
        while (v) { bits++; v >>= 1; }
      }
      return bits;
    }
  }
  return 0;
}
static SA_UNUSED int sa_cx_cr_bn_is_zero(const uint32_t *a, int l) {
  int i;
  for (i = 0; i < l; i++) if (a[i]) return 0;
  return 1;
}
static SA_UNUSED void sa_cx_cr_bn_zero(uint32_t *a, int l) {
  int i;
  for (i = 0; i < l; i++) a[i] = 0;
}
static SA_UNUSED void sa_cx_cr_bn_copy(uint32_t *dst, const uint32_t *src,
                                       int l) {
  int i;
  for (i = 0; i < l; i++) dst[i] = src[i];
}
static SA_UNUSED void sa_cx_cr_bn_add(const uint32_t *a, int la,
                                      const uint32_t *b, int lb,
                                      uint32_t *out, int *lout) {
  int l = (la > lb ? la : lb) + 1;
  uint64_t carry = 0;
  int i;
  for (i = 0; i < l; i++) {
    uint64_t v = carry + (i < la ? a[i] : 0) + (i < lb ? b[i] : 0);
    out[i] = (uint32_t)(v & 0x3fffffffU);
    carry = v >> 30;
  }
  *lout = l;
}
static SA_UNUSED void sa_cx_cr_bn_sub(const uint32_t *a, int la,
                                      const uint32_t *b, int lb,
                                      uint32_t *out) {
  int i;
  for (i = 0; i < la; i++) out[i] = a[i];
  sa_cx_bn_sub_inplace(out, la, b, lb);
}
static SA_UNUSED void sa_cx_cr_bn_mul(const uint32_t *a, int la,
                                      const uint32_t *b, int lb,
                                      uint32_t *out, int *lout) {
  int i, j;
  for (i = 0; i < la + lb; i++) out[i] = 0;
  for (i = 0; i < la; i++) {
    if (a[i] != 0) {
      uint64_t carry = 0;
      for (j = 0; j < lb; j++) {
        int idx = i + j;
        uint64_t cur = (uint64_t)a[i] * (uint64_t)b[j]
                     + (uint64_t)out[idx] + carry;
        out[idx] = (uint32_t)(cur & 0x3fffffffULL);
        carry = cur >> 30;
      }
      {
        int idx = i + lb;
        uint64_t cur = (uint64_t)out[idx] + carry;
        out[idx] = (uint32_t)(cur & 0x3fffffffULL);
        if (idx + 1 < la + lb)
          out[idx + 1] += (uint32_t)(cur >> 30);
      }
    }
  }
  *lout = la + lb;
}
/* bitwise long division, quotient/remainder resized to dividend
   length, as interp bn_divmod */
static SA_UNUSED void sa_cx_cr_bn_divmod(const uint32_t *a, int la,
                                         const uint32_t *b, int lb,
                                         uint32_t *quot, uint32_t *rem) {
  uint32_t bb[SA_CX_BN_LIMBS];
  uint32_t r[SA_CX_BN_LIMBS + 1];
  int i, bit;
  sa_cx_cr_bn_zero(bb, la);
  sa_cx_cr_bn_copy(bb, b, lb < la ? lb : la);
  sa_cx_cr_bn_zero(quot, la);
  for (i = 0; i <= la; i++) r[i] = 0;
  for (bit = sa_cx_cr_bn_bitlen(a, la) - 1; bit >= 0; bit--) {
    uint32_t carry = 0;
    for (i = 0; i <= la; i++) {
      uint32_t v = (r[i] << 1) | carry;
      r[i] = v & 0x3fffffffU;
      carry = v >> 30;
    }
    if ((a[bit / 30] >> (bit % 30)) & 1U) r[0] |= 1U;
    if (sa_cx_bn_cmp(r, la + 1, bb, la) >= 0) {
      sa_cx_bn_sub_inplace(r, la + 1, bb, la);
      quot[bit / 30] |= 1U << (bit % 30);
    }
  }
  for (i = 0; i < la; i++) rem[i] = r[i];
}
static SA_UNUSED void sa_cx_cr_bn_mod(const uint32_t *a, int la,
                                      const uint32_t *b, int lb,
                                      uint32_t *out, int *lout) {
  uint32_t quot[SA_CX_BN_LIMBS];
  sa_cx_cr_bn_divmod(a, la, b, lb, quot, out);
  *lout = la;
}
static SA_UNUSED void sa_cx_cr_bn_gcd(const uint32_t *a0, int la0,
                                      const uint32_t *b0, int lb0,
                                      uint32_t *out, int *lout) {
  uint32_t a[SA_CX_BN_LIMBS], b[SA_CX_BN_LIMBS], r[SA_CX_BN_LIMBS];
  int la = la0, lb = lb0, lr;
  sa_cx_cr_bn_copy(a, a0, la);
  sa_cx_cr_bn_copy(b, b0, lb);
  while (!sa_cx_cr_bn_is_zero(b, lb)) {
    sa_cx_cr_bn_mod(a, la, b, lb, r, &lr);
    sa_cx_cr_bn_copy(a, b, lb);
    la = lb;
    sa_cx_cr_bn_copy(b, r, lr);
    lb = lr;
  }
  sa_cx_cr_bn_copy(out, a, la);
  *lout = la;
}
static SA_UNUSED int64_t sa_cx_cr_bn_mod_small(const uint32_t *a, int la,
                                               int64_t m) {
  int64_t rem = 0;
  int i;
  for (i = la - 1; i >= 0; i--)
    rem = (rem * 0x40000000LL + (int64_t)a[i]) % m;
  return rem;
}
static SA_UNUSED void sa_cx_cr_bn_div_small(const uint32_t *a, int la,
                                            int64_t m, uint32_t *out) {
  int64_t rem = 0;
  int i;
  for (i = la - 1; i >= 0; i--) {
    int64_t cur = rem * 0x40000000LL + (int64_t)a[i];
    out[i] = (uint32_t)(cur / m);
    rem = cur % m;
  }
}
static SA_UNUSED void sa_cx_cr_bn_mul_small(const uint32_t *a, int la,
                                            int64_t m, uint32_t *out,
                                            int *lout) {
  uint64_t carry = 0;
  int i;
  for (i = 0; i < la; i++) {
    uint64_t cur = (uint64_t)a[i] * (uint64_t)m + carry;
    out[i] = (uint32_t)(cur & 0x3fffffffULL);
    carry = cur >> 30;
  }
  out[la] = (uint32_t)carry;
  *lout = la + 1;
}
static SA_UNUSED int sa_cx_cr_bn_probable_prime(const uint32_t *n, int l) {
  static const int small_primes[53] = {
    3,5,7,11,13,17,19,23,29,31,37,41,43,47,53,59,61,67,71,73,79,83,89,97,
    101,103,107,109,113,127,131,137,139,149,151,157,163,167,173,179,181,
    191,193,197,199,211,223,227,229,233,239,241,251 };
  static const int bases[12] = { 2,3,5,7,11,13,17,19,23,29,31,37 };
  uint32_t one[SA_CX_BN_LIMBS], nm1[SA_CX_BN_LIMBS], d[SA_CX_BN_LIMBS];
  unsigned char d_bytes[520];
  int i, s = 0, dlen;
  for (i = 0; i < 53; i++)
    if (sa_cx_cr_bn_mod_small(n, l, small_primes[i]) == 0) return 0;
  sa_cx_cr_bn_zero(one, l);
  one[0] = 1;
  sa_cx_cr_bn_sub(n, l, one, l, nm1);
  sa_cx_cr_bn_copy(d, nm1, l);
  while ((d[0] & 1U) == 0) {
    uint32_t carry = 0;
    for (i = l - 1; i >= 0; i--) {
      uint32_t v = d[i];
      d[i] = (v >> 1) | (carry << 29);
      carry = v & 1U;
    }
    s++;
  }
  dlen = (sa_cx_cr_bn_bitlen(d, l) + 7) / 8;
  if (dlen < 1) dlen = 1;
  sa_cx_bn_to_bytes(d, l, d_bytes, dlen);
  for (i = 0; i < 12; i++) {
    uint32_t base[SA_CX_BN_LIMBS], x[SA_CX_BN_LIMBS], tmp[SA_CX_BN_LIMBS];
    int j, passed = 0;
    sa_cx_cr_bn_zero(base, l);
    base[0] = (uint32_t)bases[i];
    sa_cx_bn_modexp(base, d_bytes, dlen, n, l, x);
    if (sa_cx_bn_cmp(x, l, one, l) == 0
        || sa_cx_bn_cmp(x, l, nm1, l) == 0) continue;
    for (j = 1; j < s && !passed; j++) {
      sa_cx_bn_mulmod(x, x, n, l, tmp);
      sa_cx_cr_bn_copy(x, tmp, l);
      if (sa_cx_bn_cmp(x, l, nm1, l) == 0) passed = 1;
    }
    if (!passed) return 0;
  }
  return 1;
}
static SA_UNUSED int sa_cx_cr_random_fill(unsigned char *buf, int64_t n) {
  FILE *f = fopen("/dev/urandom", "rb");
  size_t got;
  if (!f) return 0;
  got = fread(buf, 1, (size_t)n, f);
  fclose(f);
  return got == (size_t)n;
}
static SA_UNUSED int sa_cx_cr_gen_prime(int half_bits, uint32_t *out,
                                        int *lout) {
  int nbytes = (half_bits + 7) / 8;
  int excess = nbytes * 8 - half_bits;
  int l = (half_bits + 29) / 30 + 1;
  unsigned char buf[260];
  for (;;) {
    if (!sa_cx_cr_random_fill(buf, nbytes)) return 0;
    buf[0] = (unsigned char)((buf[0] & (0xff >> excess)) | (0xc0 >> excess));
    buf[nbytes - 1] = (unsigned char)(buf[nbytes - 1] | 1);
    sa_cx_bn_of_bytes(buf, nbytes, out, l);
    if (sa_cx_cr_bn_probable_prime(out, l)) {
      *lout = l;
      return 1;
    }
  }
}
static SA_UNUSED int64_t sa_cx_cr_der_len_size(int64_t n) {
  if (n < 128) return 1;
  if (n < 256) return 2;
  return 3;
}
static SA_UNUSED int64_t sa_cx_cr_der_put_len(unsigned char *out, int64_t n) {
  if (n < 128) { out[0] = (unsigned char)n; return 1; }
  if (n < 256) {
    out[0] = 0x81; out[1] = (unsigned char)n; return 2;
  }
  out[0] = 0x82; out[1] = (unsigned char)(n >> 8);
  out[2] = (unsigned char)n; return 3;
}
/* DER INTEGER tlv of a bignum magnitude, returns total length */
static SA_UNUSED int64_t sa_cx_cr_der_int_tlv(const uint32_t *v, int l,
                                              unsigned char *out) {
  int64_t k = (sa_cx_cr_bn_bitlen(v, l) + 7) / 8;
  unsigned char mag[520];
  int64_t i = 0, body_len, pos;
  if (k < 1) k = 1;
  sa_cx_bn_to_bytes(v, l, mag, k);
  while (i + 1 < k && mag[i] == 0) i++;
  body_len = (k - i) + ((mag[i] & 0x80) ? 1 : 0);
  out[0] = 0x02;
  pos = 1 + sa_cx_cr_der_put_len(out + 1, body_len);
  if (mag[i] & 0x80) out[pos++] = 0;
  memcpy(out + pos, mag + i, (size_t)(k - i));
  return pos + (k - i);
}
static SA_UNUSED int64_t sa_cx_cr_der_wrap(unsigned char tag,
                                           const unsigned char *body,
                                           int64_t blen, unsigned char *out) {
  int64_t pos;
  out[0] = tag;
  pos = 1 + sa_cx_cr_der_put_len(out + 1, blen);
  memcpy(out + pos, body, (size_t)blen);
  return pos + blen;
}
static SA_UNUSED int32_t sa_cx_cr_rsa_keygen(int64_t bits, void *pub_out,
                                             int64_t pub_cap, void *pub_len,
                                             void *priv_out, int64_t priv_cap,
                                             void *priv_len) {
  static const unsigned char alg_body[] = {
    0x06,0x09,0x2a,0x86,0x48,0x86,0xf7,0x0d,0x01,0x01,0x01,0x05,0x00 };
  unsigned char alg[16];
  int64_t alg_len;
  if (!pub_len || !priv_len) return 1;
  *(uint64_t *)pub_len = 0;
  *(uint64_t *)priv_len = 0;
  if (bits < 1024 || bits > 4096 || bits % 2 != 0) return 1;
  alg_len = sa_cx_cr_der_wrap(0x30, alg_body, 13, alg);
  for (;;) {
    uint32_t p[SA_CX_BN_LIMBS], q[SA_CX_BN_LIMBS], n[SA_CX_BN_LIMBS];
    uint32_t pm1[SA_CX_BN_LIMBS], qm1[SA_CX_BN_LIMBS], g[SA_CX_BN_LIMBS];
    uint32_t lam[SA_CX_BN_LIMBS], d[SA_CX_BN_LIMBS];
    uint32_t dp[SA_CX_BN_LIMBS], dq[SA_CX_BN_LIMBS], qinv[SA_CX_BN_LIMBS];
    uint32_t tmp[SA_CX_BN_LIMBS], tmp2[SA_CX_BN_LIMBS], one[SA_CX_BN_LIMBS];
    int lp, lq, ln, lg, llam, ltmp, ltmp2, half = (int)(bits / 2);
    int64_t lam_mod_e, inv, kk;
    unsigned char body[4200], pkcs1_priv[4400], pkcs8[4600];
    unsigned char pkcs1_pub[600], spki[700], oct[4500], bits_wrap[700];
    int64_t blen = 0, priv_len_v, pub_len_v, t;
    if (!sa_cx_cr_gen_prime(half, p, &lp)) return 5;
    if (!sa_cx_cr_gen_prime((int)bits - half, q, &lq)) return 5;
    if (sa_cx_bn_cmp(p, lp, q, lq) == 0) continue;
    sa_cx_cr_bn_mul(p, lp, q, lq, n, &ln);
    if (sa_cx_cr_bn_bitlen(n, ln) != bits) continue;
    sa_cx_cr_bn_zero(one, SA_CX_BN_LIMBS);
    one[0] = 1;
    sa_cx_cr_bn_sub(p, lp, one, lp, pm1);
    sa_cx_cr_bn_sub(q, lq, one, lq, qm1);
    sa_cx_cr_bn_gcd(pm1, lp, qm1, lq, g, &lg);
    sa_cx_cr_bn_divmod(pm1, lp, g, lg, tmp, tmp2);
    sa_cx_cr_bn_mul(tmp, lp, qm1, lq, lam, &llam);
    lam_mod_e = sa_cx_cr_bn_mod_small(lam, llam, 65537);
    if (lam_mod_e == 0) continue;
    {
      /* egcd(lam_mod_e, 65537) inverse, as interp */
      int64_t a = lam_mod_e, b = 65537;
      int64_t x0 = 1, x1 = 0;
      while (b != 0) {
        int64_t qq = a / b, tt = b;
        b = a % b; a = tt;
        tt = x1; x1 = x0 - qq * x1; x0 = tt;
      }
      inv = ((x0 % 65537) + 65537) % 65537;
    }
    kk = (65537 - inv) % 65537;
    sa_cx_cr_bn_mul_small(lam, llam, kk, tmp, &ltmp);
    sa_cx_cr_bn_add(tmp, ltmp, one, ltmp, tmp2, &ltmp2);
    sa_cx_cr_bn_div_small(tmp2, ltmp2, 65537, d);
    sa_cx_cr_bn_mod(d, ltmp2, pm1, lp, dp, &ltmp);
    sa_cx_cr_bn_mod(d, ltmp2, qm1, lq, dq, &ltmp);
    {
      uint32_t pm2[SA_CX_BN_LIMBS], qresized[SA_CX_BN_LIMBS];
      unsigned char exp_bytes[260];
      int64_t elen;
      sa_cx_cr_bn_zero(tmp, lp);
      tmp[0] = 2;
      sa_cx_cr_bn_sub(p, lp, tmp, lp, pm2);
      elen = (sa_cx_cr_bn_bitlen(pm2, lp) + 7) / 8;
      if (elen < 1) elen = 1;
      sa_cx_bn_to_bytes(pm2, lp, exp_bytes, elen);
      sa_cx_cr_bn_zero(qresized, lp);
      sa_cx_cr_bn_copy(qresized, q, lq < lp ? lq : lp);
      sa_cx_bn_modexp(qresized, exp_bytes, elen, p, lp, qinv);
    }
    /* pkcs1_priv = SEQ(ver, n, e, d, p, q, dp, dq, qinv) */
    memcpy(body + blen, "\x02\x01\x00", 3); blen += 3;
    blen += sa_cx_cr_der_int_tlv(n, ln, body + blen);
    memcpy(body + blen, "\x02\x03\x01\x00\x01", 5); blen += 5;
    blen += sa_cx_cr_der_int_tlv(d, ltmp2, body + blen);
    blen += sa_cx_cr_der_int_tlv(p, lp, body + blen);
    blen += sa_cx_cr_der_int_tlv(q, lq, body + blen);
    blen += sa_cx_cr_der_int_tlv(dp, lp, body + blen);
    blen += sa_cx_cr_der_int_tlv(dq, lq, body + blen);
    blen += sa_cx_cr_der_int_tlv(qinv, lp, body + blen);
    t = sa_cx_cr_der_wrap(0x30, body, blen, pkcs1_priv);
    /* pkcs8 = SEQ(ver, alg, OCTET(pkcs1_priv)) */
    blen = 0;
    memcpy(body + blen, "\x02\x01\x00", 3); blen += 3;
    memcpy(body + blen, alg, (size_t)alg_len); blen += alg_len;
    t = sa_cx_cr_der_wrap(0x04, pkcs1_priv, t, oct);
    memcpy(body + blen, oct, (size_t)t);
    blen += t;
    priv_len_v = sa_cx_cr_der_wrap(0x30, body, blen, pkcs8);
    /* spki = SEQ(alg, BITSTRING(0x00 || SEQ(n, e))) */
    blen = 0;
    blen += sa_cx_cr_der_int_tlv(n, ln, body + blen);
    memcpy(body + blen, "\x02\x03\x01\x00\x01", 5); blen += 5;
    t = sa_cx_cr_der_wrap(0x30, body, blen, pkcs1_pub);
    bits_wrap[0] = 0;
    memcpy(bits_wrap + 1, pkcs1_pub, (size_t)t);
    blen = 0;
    memcpy(body + blen, alg, (size_t)alg_len); blen += alg_len;
    t = sa_cx_cr_der_wrap(0x03, bits_wrap, t + 1, oct);
    memcpy(body + blen, oct, (size_t)t);
    blen += t;
    pub_len_v = sa_cx_cr_der_wrap(0x30, body, blen, spki);
    *(uint64_t *)pub_len = (uint64_t)pub_len_v;
    *(uint64_t *)priv_len = (uint64_t)priv_len_v;
    if (pub_len_v > pub_cap || priv_len_v > priv_cap) return 9;
    if (!pub_out || !priv_out) return 1;
    memcpy(pub_out, spki, (size_t)pub_len_v);
    memcpy(priv_out, pkcs8, (size_t)priv_len_v);
    return 0;
  }
}
/* hash handle trio + buf_length over a string table on the
   shared next_handle counter; entries append-only, never freed
   (the interpreter handles table has no removal for these) */
typedef struct {
  uint64_t h;
  char *data;
  int64_t len;
} sa_cx_cr_hash_ent;
static sa_cx_cr_hash_ent *sa_cx_cr_hashes SA_UNUSED;
static uint64_t sa_cx_cr_hashes_n SA_UNUSED;
static SA_UNUSED const sa_cx_cr_hash_ent *sa_cx_cr_hash_find(uint64_t h) {
  uint64_t i;
  for (i = 0; i < sa_cx_cr_hashes_n; i++)
    if (sa_cx_cr_hashes[i].h == h) return &sa_cx_cr_hashes[i];
  return (const sa_cx_cr_hash_ent *)0;
}
static SA_UNUSED uint64_t sa_cx_cr_hash_new_ent(const char *data,
                                                int64_t len) {
  uint64_t h = sa_nh_alloc();
  sa_cx_cr_hash_ent *e;
  sa_cx_cr_hashes = (sa_cx_cr_hash_ent *)realloc(
      sa_cx_cr_hashes, (size_t)(sa_cx_cr_hashes_n + 1)
                           * sizeof(sa_cx_cr_hash_ent));
  e = &sa_cx_cr_hashes[sa_cx_cr_hashes_n++];
  e->h = h;
  e->len = len;
  e->data = (char *)malloc((size_t)(len > 0 ? len : 1));
  if (len > 0) memcpy(e->data, data, (size_t)len);
  return h;
}
static SA_UNUSED uint64_t sa_cx_cr_hash_new(void) {
  return sa_cx_cr_hash_new_ent("", 0);
}
static SA_UNUSED uint64_t sa_cx_cr_hash_update(uint64_t h, void *data,
                                               int64_t len) {
  const sa_cx_cr_hash_ent *cur = sa_cx_cr_hash_find(h);
  int64_t cur_len = cur ? cur->len : 0;
  char *buf;
  uint64_t nh;
  if (len < 0) len = 0;
  buf = (char *)malloc((size_t)(cur_len + len > 0 ? cur_len + len : 1));
  if (cur_len > 0) memcpy(buf, cur->data, (size_t)cur_len);
  if (len > 0 && data) memcpy(buf + cur_len, data, (size_t)len);
  nh = sa_cx_cr_hash_new_ent(buf, cur_len + len);
  free(buf);
  return nh;
}
static SA_UNUSED uint64_t sa_cx_cr_hash_digest(uint64_t h) {
  char zeros[32];
  (void)h;
  memset(zeros, 0, sizeof zeros);
  return sa_cx_cr_hash_new_ent(zeros, 32);
}
static SA_UNUSED uint64_t sa_cx_cr_buf_length(uint64_t h) {
  const sa_cx_cr_hash_ent *e = sa_cx_cr_hash_find(h);
  return e ? (uint64_t)e->len : 0;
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
      (* B-class unicode_normalize (muse 60335): helper call
         mirrors lib/interp.ml argument order and panic 1402 *)
      | "sa_unicode_normalize" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_unicode_normalize(%s, %s, %s, %s, %s)"
                (ptr_p 0) (int_p 1) (int_p 2) (ptr_p 3) (int_p 4) )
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
      (* D-class whole-family expansion (muse 60582):
         family indices quic0 dtls1 tls_server2 http2 3
         ws_client4 tls_client5 tls_shaped6 ssh7 *)
      | "sa_std_quic_capabilities_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(0, \"{\\\"module\\\":\\\"quic\\\",\\\"supported\\\":false,\\\"ngtcp2\\\":false,\\\"nghttp3\\\":false,\\\"gnutls\\\":true,\\\"openssl\\\":false,\\\"alpn\\\":[\\\"h3\\\"],\\\"protocolMachine\\\":false,\\\"reason\\\":\\\"libngtcp2, libngtcp2_crypto_gnutls, libgnutls and libnghttp3 are required for QUIC sessions\\\"}\", %s)"
                (ptr_p 0) )
      | "sa_std_quic_constants_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(0, \"{\\\"cc\\\":{\\\"RENO\\\":\\\"reno\\\",\\\"CUBIC\\\":\\\"cubic\\\",\\\"BBR\\\":\\\"bbr\\\"},\\\"DEFAULT_CIPHERS\\\":\\\"TLS_AES_128_GCM_SHA256:TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_CCM_SHA256\\\",\\\"DEFAULT_GROUPS\\\":\\\"X25519:P-256:P-384:P-521\\\",\\\"ALPN_H3\\\":\\\"h3\\\",\\\"STREAM_DIRECTION_BIDIRECTIONAL\\\":0,\\\"STREAM_DIRECTION_UNIDIRECTIONAL\\\":1}\", %s)"
                (ptr_p 0) )
      | "sa_std_http3_constants_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(0, \"{\\\"ALPN_H3\\\":\\\"h3\\\",\\\"RFC_HTTP3\\\":9114,\\\"RFC_QPACK\\\":9204,\\\"RFC_HTTP_DATAGRAM\\\":9297,\\\"RFC_WEBSOCKETS_OVER_HTTP3\\\":9220}\", %s)"
                (ptr_p 0) )
      | "sa_std_dtls_status_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(1, \"{\\\"module\\\":\\\"dtls\\\",\\\"backend\\\":\\\"native-ocaml\\\",\\\"supported\\\":true,\\\"protocolMachine\\\":true}\", %s)"
                (ptr_p 0) )
      | "sa_std_tls_server_status_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(2, \"{\\\"module\\\":\\\"tls_server\\\",\\\"backend\\\":\\\"native-ocaml\\\",\\\"supported\\\":true,\\\"protocolMachine\\\":true}\", %s)"
                (ptr_p 0) )
      | "sa_std_http2_status_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(3, \"{\\\"module\\\":\\\"http2\\\",\\\"backend\\\":\\\"libnghttp2\\\",\\\"supported\\\":true,\\\"protocolMachine\\\":true,\\\"exports\\\":[\\\"client_request\\\",\\\"supported\\\",\\\"status\\\",\\\"version\\\",\\\"getDefaultSettings\\\",\\\"getPackedSettings\\\",\\\"getUnpackedSettings\\\",\\\"performServerHandshake\\\",\\\"constants\\\",\\\"sensitiveHeaders\\\"]}\", %s)"
                (ptr_p 0) )
      | "sa_std_tls_client_status_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(5, \"{\\\"module\\\":\\\"tls_client\\\",\\\"backend\\\":\\\"std.crypto.tls\\\",\\\"supported\\\":true,\\\"protocolMachine\\\":true}\", %s)"
                (ptr_p 0) )
      | "sa_std_http2_constants_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(3, \"{\\\"NGHTTP2_NV_FLAG_NONE\\\":0,\\\"NGHTTP2_NV_FLAG_NO_INDEX\\\":1,\\\"NGHTTP2_NV_FLAG_NO_EMIT_NAME\\\":2,\\\"NGHTTP2_NV_FLAG_NO_EMIT_VALUE\\\":4,\\\"NGHTTP2_NV_FLAG_NO_NEVER_INDEX\\\":8,\\\"FRAME_SETTINGS\\\":4,\\\"FRAME_HEADERS\\\":1,\\\"FRAME_DATA\\\":0,\\\"FRAME_PING\\\":6,\\\"FRAME_GOAWAY\\\":7,\\\"FRAME_WINDOW_UPDATE\\\":8,\\\"FRAME_PRIORITY\\\":2,\\\"FRAME_RST_STREAM\\\":3,\\\"FLAG_ACK\\\":1,\\\"FLAG_END_STREAM\\\":1,\\\"FLAG_END_HEADERS\\\":4,\\\"DEFAULT_HEADER_TABLE_SIZE\\\":4096,\\\"DEFAULT_MAX_CONCURRENT_STREAMS\\\":4294967295,\\\"DEFAULT_INITIAL_WINDOW_SIZE\\\":65535,\\\"DEFAULT_MAX_FRAME_SIZE\\\":16384,\\\"NGHTTP2_SETTINGS_ENABLE_PUSH\\\":2,\\\"NGHTTP2_SETTINGS_INITIAL_WINDOW_SIZE\\\":4,\\\"HTTP_STATUS_OK\\\":200,\\\"HTTP2_HEADER_PATH\\\":\\\":path\\\",\\\"HTTP2_METHOD_GET\\\":\\\"GET\\\"}\", %s)"
                (ptr_p 0) )
      | "sa_std_http2_get_default_settings_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(3, \"{\\\"headerTableSize\\\":4096,\\\"enablePush\\\":true,\\\"initialWindowSize\\\":65535,\\\"maxFrameSize\\\":16384,\\\"maxConcurrentStreams\\\":4294967295,\\\"maxHeaderListSize\\\":65535,\\\"maxHeaderSize\\\":65535,\\\"enableConnectProtocol\\\":false}\", %s)"
                (ptr_p 0) )
      | "sa_std_http2_sensitive_headers" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(3, \"[\\\"authorization\\\",\\\"proxy-authorization\\\",\\\"cookie\\\",\\\"set-cookie\\\",\\\"x-api-key\\\",\\\"x-auth-token\\\"]\", %s)"
                (ptr_p 0) )
      | "sa_std_ws_client_status_json" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_probe_const(4, \"{\\\"module\\\":\\\"ws_client\\\",\\\"backend\\\":\\\"pure-zig-rfc6455\\\",\\\"supported\\\":true,\\\"wss\\\":true}\", %s)"
                (ptr_p 0) )
      | "sa_std_http2_nghttp2_version_json" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_probe_version(%s)" (ptr_p 0))
      | "sa_std_http2_get_packed_settings" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_packed(%s, %s, %s)"
                (ptr_p 0) (u64_p 1) (ptr_p 2) )
      | "sa_std_http2_get_unpacked_settings_json" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_unpacked(%s, %s, %s)"
                (ptr_p 0) (u64_p 1) (ptr_p 2) )
      | "sa_std_quic_buffer_data" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_data(0, %s)"
                (u64_p 0) )
      | "sa_std_dtls_buffer_data" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_data(1, %s)"
                (u64_p 0) )
      | "sa_std_tls_server_buffer_data" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_data(2, %s)"
                (u64_p 0) )
      | "sa_std_http2_buffer_data" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_data(3, %s)"
                (u64_p 0) )
      | "sa_std_ws_client_buffer_data" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_data(4, %s)"
                (u64_p 0) )
      | "sa_std_tls_client_buffer_data" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_data(5, %s)"
                (u64_p 0) )
      | "sa_std_tls_shaped_buffer_data" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_data(6, %s)"
                (u64_p 0) )
      | "sa_std_ssh_buffer_data" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_data(7, %s)"
                (u64_p 0) )
      | "sa_std_quic_buffer_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_len(0, %s)"
                (u64_p 0) )
      | "sa_std_dtls_buffer_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_len(1, %s)"
                (u64_p 0) )
      | "sa_std_tls_server_buffer_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_len(2, %s)"
                (u64_p 0) )
      | "sa_std_http2_buffer_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_len(3, %s)"
                (u64_p 0) )
      | "sa_std_ws_client_buffer_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_len(4, %s)"
                (u64_p 0) )
      | "sa_std_tls_client_buffer_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_len(5, %s)"
                (u64_p 0) )
      | "sa_std_tls_shaped_buffer_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_len(6, %s)"
                (u64_p 0) )
      | "sa_std_ssh_buffer_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_len(7, %s)"
                (u64_p 0) )
      | "sa_std_quic_buffer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_free(0, %s)"
                (u64_p 0) )
      | "sa_std_dtls_buffer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_free(1, %s)"
                (u64_p 0) )
      | "sa_std_tls_server_buffer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_free(2, %s)"
                (u64_p 0) )
      | "sa_std_http2_buffer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_free(3, %s)"
                (u64_p 0) )
      | "sa_std_ws_client_buffer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_free(4, %s)"
                (u64_p 0) )
      | "sa_std_tls_client_buffer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_free(5, %s)"
                (u64_p 0) )
      | "sa_std_tls_shaped_buffer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_free(6, %s)"
                (u64_p 0) )
      | "sa_std_ssh_buffer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_probe_free(7, %s)"
                (u64_p 0) )
      (* E-class multipart whole-family expansion (muse 60634):
         helper calls mirror lib/interp.ml argument order,
         out-slot clearing and failure codes 0/1/2/3/9/100 *)
      | "sa_std_multipart_parse" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mp_parse(%s, %s, %s, %s, %s)"
                (ptr_p 0) (u64_p 1) (ptr_p 2) (u64_p 3) (ptr_p 4) )
      | "sa_std_multipart_free" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_mp_free_doc(%s)" (u64_p 0))
      | "sa_std_multipart_count" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_mp_count(%s)" (u64_p 0))
      | "sa_std_multipart_part_name" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mp_part_field(0, %s, %s, %s, %s, %s)"
                (u64_p 0) (u64_p 1) (ptr_p 2) (u64_p 3) (ptr_p 4) )
      | "sa_std_multipart_part_filename" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mp_part_field(1, %s, %s, %s, %s, %s)"
                (u64_p 0) (u64_p 1) (ptr_p 2) (u64_p 3) (ptr_p 4) )
      | "sa_std_multipart_part_content_type" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mp_part_field(2, %s, %s, %s, %s, %s)"
                (u64_p 0) (u64_p 1) (ptr_p 2) (u64_p 3) (ptr_p 4) )
      | "sa_std_multipart_part_header" when n >= 7 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_mp_part_header(%s, %s, %s, %s, %s, %s, %s)"
                (u64_p 0) (u64_p 1) (ptr_p 2) (u64_p 3) (ptr_p 4)
                (u64_p 5) (ptr_p 6) )
      | "sa_std_multipart_part_body" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mp_part_body(%s, %s, %s, %s)"
                (u64_p 0) (u64_p 1) (ptr_p 2) (ptr_p 3) )
      | "sa_std_multipart_builder_new" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_mp_builder_new(%s)" (ptr_p 0))
      | "sa_std_multipart_builder_free" when n >= 1 ->
          Some
            ([], Printf.sprintf "sa_cx_mp_builder_free(%s)" (u64_p 0))
      | "sa_std_multipart_builder_add_field" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mp_add_field(%s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (u64_p 4) )
      | "sa_std_multipart_builder_add_file" when n >= 9 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_mp_add_file(%s, %s, %s, %s, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (u64_p 4)
                (ptr_p 5) (u64_p 6) (ptr_p 7) (u64_p 8) )
      | "sa_std_multipart_builder_boundary" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mp_builder_boundary(%s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_std_multipart_builder_content_type" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_mp_builder_content_type(%s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_std_multipart_builder_finish" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_mp_builder_finish(%s, %s)"
                (u64_p 0) (ptr_p 1) )
      | "sa_std_multipart_buffer_data" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_mp_buffer_data(%s)" (u64_p 0))
      | "sa_std_multipart_buffer_len" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_mp_buffer_len(%s)" (u64_p 0))
      | "sa_std_multipart_buffer_free" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_mp_buffer_free(%s)" (u64_p 0))
      (* E-class regex whole-family expansion (muse 60634):
         helper calls mirror lib/interp.ml argument order and
         failure codes (0 handle/no-match, 2 free miss) *)
      | "sa_regex_compile" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_compile(%s, %s, %s)"
                (ptr_p 0) (int_p 1) (int_p 2) )
      | "sa_regex_match" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_do_match(%s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) )
      | "sa_regex_group_ptr" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_group_ptr(%s, %s)"
                (u64_p 0) (int_p 1) )
      | "sa_regex_group_len" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_group_len(%s, %s)"
                (u64_p 0) (int_p 1) )
      | "sa_regex_group_start" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_group_start(%s, %s)"
                (u64_p 0) (int_p 1) )
      | "sa_regex_group_count" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_group_count(%s)" (u64_p 0))
      | "sa_regex_free" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_free_prog(%s)" (u64_p 0))
      | "sa_regex_match_free" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_free_match(%s)" (u64_p 0))
      | "sa_regex_match_all" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_match_all(%s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) )
      | "sa_regex_match_list_count" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_list_count(%s)" (u64_p 0))
      | "sa_regex_match_list_at" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_list_at(%s, %s)"
                (u64_p 0) (int_p 1) )
      | "sa_regex_match_list_free" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_free_list(%s)" (u64_p 0))
      | "sa_regex_replace" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_replace(%s, %s, %s, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) (int_p 4) )
      | "sa_regex_replace_all" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_replace(%s, %s, %s, %s, %s, 1)"
                (u64_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) (int_p 4) )
      | "sa_regex_buffer_data" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_buffer_data(%s)" (u64_p 0))
      | "sa_regex_buffer_len" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_buffer_len(%s)" (u64_p 0))
      | "sa_regex_buffer_free" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_free_buffer(%s)" (u64_p 0))
      | "sa_regex_split" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_do_split(%s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) (int_p 3) )
      | "sa_regex_split_count" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_split_count(%s)" (u64_p 0))
      | "sa_regex_split_ptr" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_split_ptr(%s, %s)"
                (u64_p 0) (int_p 1) )
      | "sa_regex_split_len" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_rx_split_len(%s, %s)"
                (u64_p 0) (int_p 1) )
      | "sa_regex_split_free" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_rx_free_split(%s)" (u64_p 0))
      (* E-class json whole-family expansion (muse 60634):
         helper calls mirror lib/interp.ml argument order and
         failure codes (0 ok, 1 bad arg/type, 2 bad handle,
         3 missing key/index, 9 scanner partial) *)
      | "sa_json_parse" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_parse(%s, %s)"
                (ptr_p 0) (int_p 1) )
      | "sa_json_kind" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_kind(%s)"
                (u64_p 0) )
      | "sa_json_object_get" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_get(%s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_json_array_get" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_array_get(%s, %s, %s)"
                (u64_p 0) (int_p 1) (ptr_p 2) )
      | "sa_json_object_key_at" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_key_at(%s, %s, %s, %s)"
                (u64_p 0) (int_p 1) (ptr_p 2) (ptr_p 3) )
      | "sa_json_object_get_string" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_get_string(%s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) (ptr_p 4) )
      | "sa_json_object_get_bool" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_get_bool(1, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_json_as_bool" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_get_bool(0, %s, 0, 0, %s)"
                (u64_p 0) (ptr_p 1) )
      | "sa_json_object_get_i64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_get_i64(1, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_json_as_i64" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_get_i64(0, %s, 0, 0, %s)"
                (u64_p 0) (ptr_p 1) )
      | "sa_json_object_get_f64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_get_f64(1, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_json_as_f64" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_get_f64(0, %s, 0, 0, %s)"
                (u64_p 0) (ptr_p 1) )
      | "sa_json_object_set_string" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_set(5, %s, %s, %s, %s, %s, 0, 0, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) (int_p 4) )
      | "sa_json_object_set_i64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_set(2, %s, %s, %s, 0, 0, %s, 0, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) (int_p 3) )
      | "sa_json_object_set_f64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_set(3, %s, %s, %s, 0, 0, 0, %s, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) (float_p 3) )
      | "sa_json_object_set_bool" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_set(1, %s, %s, %s, 0, 0, %s, 0, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) (int_p 3) )
      | "sa_json_object_set_null" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_set(0, %s, %s, %s, 0, 0, 0, 0, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) )
      | "sa_json_object_set_node" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_set(7, %s, %s, %s, 0, 0, 0, 0, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) (u64_p 3) )
      | "sa_json_object_remove" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_object_remove(%s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) )
      | "sa_json_array_push_string" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_array_push(5, %s, %s, %s, 0, 0, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) )
      | "sa_json_array_push_i64" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_array_push(2, %s, 0, 0, %s, 0, 0)"
                (u64_p 0) (int_p 1) )
      | "sa_json_array_push_f64" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_array_push(3, %s, 0, 0, 0, %s, 0)"
                (u64_p 0) (float_p 1) )
      | "sa_json_array_push_bool" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_array_push(1, %s, 0, 0, %s, 0, 0)"
                (u64_p 0) (int_p 1) )
      | "sa_json_array_push_null" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_array_push(0, %s, 0, 0, 0, 0, 0)"
                (u64_p 0) )
      | "sa_json_array_push_node" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_array_push(7, %s, 0, 0, 0, 0, %s)"
                (u64_p 0) (u64_p 1) )
      | "sa_json_string_ptr" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_string_ptr(%s)"
                (u64_p 0) )
      | "sa_json_string_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_string_len(%s)"
                (u64_p 0) )
      | "sa_json_value_count" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_value_count(%s, %s)"
                (u64_p 0) (ptr_p 1) )
      | "sa_json_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_free_node(%s)"
                (u64_p 0) )
      | "sa_json_stringify" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_stringify_node(%s, %s)"
                (u64_p 0) (ptr_p 1) )
      | "sa_json_buffer_data" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_buffer_data(%s)"
                (u64_p 0) )
      | "sa_json_buffer_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_buffer_len(%s)"
                (u64_p 0) )
      | "sa_json_buffer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_buffer_free(%s)"
                (u64_p 0) )
      | "sa_json_writer_new" when n >= 6 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_new(%s, %s, %s, %s, %s)"
                (int_p 0) (int_p 2) (int_p 3) (int_p 4) (ptr_p 5) )
      | "sa_json_writer_begin_object" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_write(0, %s, 0, 0, 0, 0, 0)"
                (u64_p 0) )
      | "sa_json_writer_begin_array" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_write(1, %s, 0, 0, 0, 0, 0)"
                (u64_p 0) )
      | "sa_json_writer_write_bool" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_write(2, %s, %s, 0, 0, 0, 0)"
                (u64_p 0) (int_p 1) )
      | "sa_json_writer_write_i64" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_write(3, %s, %s, 0, 0, 0, 0)"
                (u64_p 0) (int_p 1) )
      | "sa_json_writer_write_f64" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_write(4, %s, 0, %s, 0, 0, 0)"
                (u64_p 0) (float_p 1) )
      | "sa_json_writer_write_string" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_write(5, %s, 0, 0, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) )
      | "sa_json_writer_write_null" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_write(6, %s, 0, 0, 0, 0, 0)"
                (u64_p 0) )
      | "sa_json_writer_write_node" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_write(7, %s, 0, 0, 0, 0, %s)"
                (u64_p 0) (u64_p 1) )
      | "sa_json_writer_end_object" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_end(7, %s)"
                (u64_p 0) )
      | "sa_json_writer_end_array" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_end(6, %s)"
                (u64_p 0) )
      | "sa_json_writer_object_field" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_object_field(%s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) )
      | "sa_json_writer_field_string" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_field(5, %s, %s, %s, %s, %s, 0, 0, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) (int_p 4) )
      | "sa_json_writer_field_bool" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_field(1, %s, %s, %s, 0, 0, %s, 0, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) (int_p 3) )
      | "sa_json_writer_field_i64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_field(2, %s, %s, %s, 0, 0, %s, 0, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) (int_p 3) )
      | "sa_json_writer_field_f64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_field(3, %s, %s, %s, 0, 0, 0, %s, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) (float_p 3) )
      | "sa_json_writer_field_null" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_field(0, %s, %s, %s, 0, 0, 0, 0, 0)"
                (u64_p 0) (ptr_p 1) (int_p 2) )
      | "sa_json_writer_field_node" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_field(7, %s, %s, %s, 0, 0, 0, 0, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) (u64_p 3) )
      | "sa_json_writer_finish" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_finish(%s, %s)"
                (u64_p 0) (ptr_p 1) )
      | "sa_json_writer_finish_buffer" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_finish_buffer(%s)"
                (u64_p 0) )
      | "sa_json_writer_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_writer_free(%s)"
                (u64_p 0) )
      | "sa_json_scanner_new" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_scanner_new(%s)"
                (ptr_p 0) )
      | "sa_json_scanner_feed" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_scanner_feed(%s, %s, %s)"
                (u64_p 0) (ptr_p 1) (int_p 2) )
      | "sa_json_scanner_end_input" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_scanner_end_input(%s)"
                (u64_p 0) )
      | "sa_json_scanner_next" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_scanner_next(%s, %s)"
                (u64_p 0) (ptr_p 1) )
      | "sa_json_scanner_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_stream_free_in(sa_cx_json_scanners, sa_cx_json_scanners_n, %s)"
                (u64_p 0) )
      | "sa_json_stream_new" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_stream_new(%s, %s)"
                (ptr_p 0) (int_p 1) )
      | "sa_json_stream_next" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_stream_next(%s)"
                (u64_p 0) )
      | "sa_json_stream_get_slice_ptr" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_stream_slice_ptr(%s)"
                (u64_p 0) )
      | "sa_json_stream_get_slice_len" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_stream_slice_len(%s)"
                (u64_p 0) )
      | "sa_json_stream_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_json_stream_free_in(sa_cx_json_streams, sa_cx_json_streams_n, %s)"
                (u64_p 0) )
      (* E-class toml whole-family expansion (muse 60634):
         helper calls mirror lib/interp.ml argument order,
         out-slot clearing and failure codes 0/1/2/3 *)
      | "sa_toml_parse" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_parse(%s, %s)" (ptr_p 0)
                (u64_p 1) )
      | "sa_toml_new" when n >= 0 ->
          Some ([], "sa_cx_toml_new()")
      | "sa_toml_free" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_toml_free(%s)" (u64_p 0))
      | "sa_toml_last_error" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_last_error(%s, %s)" (ptr_p 0)
                (ptr_p 1) )
      | "sa_toml_kind" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_kind(%s, %s, %s, %s)" (u64_p 0)
                (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_toml_get_string" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_get_text(1, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (ptr_p 4) )
      | "sa_toml_get_datetime" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_get_text(5, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (ptr_p 4) )
      | "sa_toml_get_i64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_get_scalar(0, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_toml_get_f64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_get_scalar(1, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_toml_get_bool" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_get_scalar(2, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_toml_array_len" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_get_scalar(3, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_toml_table_len" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_get_scalar(4, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_toml_array_get_string" when n >= 6 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_toml_array_get_string(%s, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (u64_p 3) (ptr_p 4)
                (ptr_p 5) )
      | "sa_toml_array_get_i64" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_array_get_i64(%s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (u64_p 3) (ptr_p 4) )
      | "sa_toml_table_key_at" when n >= 6 ->
          Some
            ( [],
              Printf.sprintf
                "sa_cx_toml_table_key_at(%s, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (u64_p 3) (ptr_p 4)
                (ptr_p 5) )
      | "sa_toml_set_string" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_text(0, 1, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (u64_p 4) )
      | "sa_toml_set_datetime" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_text(0, 5, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (u64_p 4) )
      | "sa_toml_array_push_string" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_text(1, 1, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (u64_p 4) )
      | "sa_toml_array_push_datetime" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_text(1, 5, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (u64_p 4) )
      | "sa_toml_set_i64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_scalar(0, 0, %s, %s, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (int_p 3) )
      | "sa_toml_set_f64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_scalar(0, 1, %s, %s, %s, 0, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (float_p 3) )
      | "sa_toml_set_bool" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_scalar(0, 2, %s, %s, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (int_p 3) )
      | "sa_toml_array_push_i64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_scalar(1, 0, %s, %s, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (int_p 3) )
      | "sa_toml_array_push_f64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_scalar(1, 1, %s, %s, %s, 0, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (float_p 3) )
      | "sa_toml_array_push_bool" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_scalar(1, 2, %s, %s, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (int_p 3) )
      | "sa_toml_set_table" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_set_table(%s, %s, %s)" (u64_p 0)
                (ptr_p 1) (u64_p 2) )
      | "sa_toml_array_push_table" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_push_table(%s, %s, %s)" (u64_p 0)
                (ptr_p 1) (u64_p 2) )
      | "sa_toml_remove" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_remove(%s, %s, %s)" (u64_p 0)
                (ptr_p 1) (u64_p 2) )
      | "sa_toml_stringify" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_toml_stringify(%s, %s, %s)" (u64_p 0)
                (ptr_p 1) (ptr_p 2) )
      (* E-class yaml whole-family expansion (muse 60634):
         helper calls mirror lib/interp.ml argument order,
         out-slot clearing and failure codes 0/1/2/3 *)
      | "sa_yaml_parse" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_parse(%s, %s)"
                (ptr_p 0) (u64_p 1) )
      | "sa_yaml_parse_at" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_parse_at(%s, %s, %s)"
                (ptr_p 0) (u64_p 1) (u64_p 2) )
      | "sa_yaml_count_documents" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_count_documents(%s, %s, %s)"
                (ptr_p 0) (u64_p 1) (ptr_p 2) )
      | "sa_yaml_new" when n >= 0 ->
          Some ([], "sa_cx_yaml_new_doc()")
      | "sa_yaml_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_free_doc(%s)"
                (u64_p 0) )
      | "sa_yaml_last_error" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_last_error(%s, %s)"
                (ptr_p 0) (ptr_p 1) )
      | "sa_yaml_kind" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_kind(%s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_yaml_get_string" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_get_string(%s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (ptr_p 4) )
      | "sa_yaml_get_i64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_get_scalar(0, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_yaml_get_f64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_get_scalar(1, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_yaml_get_bool" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_get_scalar(2, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_yaml_array_len" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_get_scalar(3, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_yaml_table_len" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_get_scalar(4, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) )
      | "sa_yaml_array_get_string" when n >= 6 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_array_get_string(0, %s, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (u64_p 3) (ptr_p 4) (ptr_p 5) )
      | "sa_yaml_table_key_at" when n >= 6 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_array_get_string(1, %s, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (u64_p 3) (ptr_p 4) (ptr_p 5) )
      | "sa_yaml_array_get_i64" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_array_get_i64(%s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (u64_p 3) (ptr_p 4) )
      | "sa_yaml_set_string" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_text(0, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (u64_p 4) )
      | "sa_yaml_array_push_string" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_text(1, %s, %s, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (ptr_p 3) (u64_p 4) )
      | "sa_yaml_set_i64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(0, 0, %s, %s, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (int_p 3) )
      | "sa_yaml_set_f64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(0, 1, %s, %s, %s, 0, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (float_p 3) )
      | "sa_yaml_set_bool" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(0, 2, %s, %s, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (int_p 3) )
      | "sa_yaml_array_push_i64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(1, 0, %s, %s, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (int_p 3) )
      | "sa_yaml_array_push_f64" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(1, 1, %s, %s, %s, 0, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (float_p 3) )
      | "sa_yaml_array_push_bool" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(1, 2, %s, %s, %s, %s, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) (int_p 3) )
      | "sa_yaml_set_null" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(0, 3, %s, %s, %s, 0, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) )
      | "sa_yaml_set_table" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(0, 4, %s, %s, %s, 0, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) )
      | "sa_yaml_array_push_null" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(1, 3, %s, %s, %s, 0, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) )
      | "sa_yaml_array_push_table" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_set_scalar(1, 4, %s, %s, %s, 0, 0)"
                (u64_p 0) (ptr_p 1) (u64_p 2) )
      | "sa_yaml_remove" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_remove(%s, %s, %s)"
                (u64_p 0) (ptr_p 1) (u64_p 2) )
      | "sa_yaml_stringify" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_stringify(0, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (ptr_p 2) )
      | "sa_yaml_to_json" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_yaml_stringify(1, %s, %s, %s)"
                (u64_p 0) (ptr_p 1) (ptr_p 2) )
      (* F-class compress whole-family expansion (inventory
         order 1): helper calls mirror lib/interp.ml argument
         order and failure codes (0 ok, 1 invalid, 2 free
         miss, 8 fmt 4 unsupported) *)
      | "sa_std_compress_supported" when n >= 1 ->
          Some
            ([], Printf.sprintf "sa_cx_comp_supported(%s)" (ptr_p 0))
      | "sa_std_compress_encode" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_comp_encode(%s, %s, %s, %s)"
                (int_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_std_compress_decode" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_comp_decode(%s, %s, %s, %s)"
                (int_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) )
      | "sa_std_compress_buffer_data" when n >= 1 ->
          Some
            ([], Printf.sprintf "sa_cx_comp_buffer_data(%s)" (u64_p 0))
      | "sa_std_compress_buffer_len" when n >= 1 ->
          Some
            ([], Printf.sprintf "sa_cx_comp_buffer_len(%s)" (u64_p 0))
      | "sa_std_compress_buffer_free" when n >= 1 ->
          Some
            ([], Printf.sprintf "sa_cx_comp_buffer_free(%s)" (u64_p 0))
      (* F-class cookie whole-family expansion (muse 61117
         order 2): helper calls mirror lib/interp.ml argument
         order and failure codes (0 ok, 1 invalid, 2 miss,
         3 absent, 6 file IO) *)
      | "sa_cookie_last_error" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_last_error(%s, %s)"
                (ptr_p 0 ) (ptr_p 1) )
      | "sa_cookie_parse_set_cookie" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_parse_set_cookie(%s, %s)"
                (ptr_p 0 ) (int_p 1) )
      | "sa_cookie_new" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_new(%s, %s, %s, %s)"
                (ptr_p 0 ) (int_p 1 ) (ptr_p 2 ) (int_p 3) )
      | "sa_cookie_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_free(%s)"
                (u64_p 0) )
      | "sa_cookie_name" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_string(%s, %s, %s, 0)"
                (u64_p 0 ) (ptr_p 1 ) (ptr_p 2) )
      | "sa_cookie_value" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_string(%s, %s, %s, 1)"
                (u64_p 0 ) (ptr_p 1 ) (ptr_p 2) )
      | "sa_cookie_domain" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_string(%s, %s, %s, 2)"
                (u64_p 0 ) (ptr_p 1 ) (ptr_p 2) )
      | "sa_cookie_path" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_string(%s, %s, %s, 3)"
                (u64_p 0 ) (ptr_p 1 ) (ptr_p 2) )
      | "sa_cookie_serialize" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_string(%s, %s, %s, 4)"
                (u64_p 0 ) (ptr_p 1 ) (ptr_p 2) )
      | "sa_cookie_serialize_pair" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_string(%s, %s, %s, 5)"
                (u64_p 0 ) (ptr_p 1 ) (ptr_p 2) )
      | "sa_cookie_expires" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_expiry(%s, %s, 0)"
                (u64_p 0 ) (ptr_p 1) )
      | "sa_cookie_max_age" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_expiry(%s, %s, 1)"
                (u64_p 0 ) (ptr_p 1) )
      | "sa_cookie_flags" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_flags(%s, %s, %s, %s)"
                (u64_p 0 ) (ptr_p 1 ) (ptr_p 2 ) (ptr_p 3) )
      | "sa_cookie_same_site" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_flag(%s, %s, 0)"
                (u64_p 0 ) (ptr_p 1) )
      | "sa_cookie_is_host_only" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_read_flag(%s, %s, 1)"
                (u64_p 0 ) (ptr_p 1) )
      | "sa_cookie_set_domain" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_set_domain(%s, %s, %s)"
                (u64_p 0 ) (ptr_p 1 ) (int_p 2) )
      | "sa_cookie_set_path" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_set_path(%s, %s, %s)"
                (u64_p 0 ) (ptr_p 1 ) (int_p 2) )
      | "sa_cookie_set_expires" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_set_expiry(%s, %s, 0)"
                (u64_p 0 ) (int_p 1) )
      | "sa_cookie_set_max_age" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_set_expiry(%s, %s, 1)"
                (u64_p 0 ) (int_p 1) )
      | "sa_cookie_clear_expiry" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_set_expiry(%s, 0, 2)"
                (u64_p 0) )
      | "sa_cookie_set_secure" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_set_flag(%s, %s, 0)"
                (u64_p 0 ) (int_p 1) )
      | "sa_cookie_set_http_only" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_set_flag(%s, %s, 1)"
                (u64_p 0 ) (int_p 1) )
      | "sa_cookie_set_partitioned" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_set_flag(%s, %s, 2)"
                (u64_p 0 ) (int_p 1) )
      | "sa_cookie_set_same_site" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_set_same_site(%s, %s)"
                (u64_p 0 ) (u64_p 1) )
      | "sa_cookie_is_expired" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_is_expired(%s, %s, %s)"
                (u64_p 0 ) (int_p 1 ) (ptr_p 2) )
      | "sa_cookie_domain_match" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_match(%s, %s, %s, %s, %s, 0)"
                (ptr_p 0 ) (int_p 1 ) (ptr_p 2 ) (int_p 3 ) (ptr_p 4) )
      | "sa_cookie_path_match" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_match(%s, %s, %s, %s, %s, 1)"
                (ptr_p 0 ) (int_p 1 ) (ptr_p 2 ) (int_p 3 ) (ptr_p 4) )
      | "sa_cookie_header_pair_count" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_header_pair_count(%s, %s, %s)"
                (ptr_p 0 ) (int_p 1 ) (ptr_p 2) )
      | "sa_cookie_header_pair_at" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_header_pair_at(%s, %s, %s)"
                (ptr_p 0 ) (int_p 1 ) (int_p 2) )
      | "sa_cookie_jar_new" ->
          Some ([], "sa_cx_cookie_jar_new()")
      | "sa_cookie_jar_free" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_free(%s)"
                (u64_p 0) )
      | "sa_cookie_jar_set_policy" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_set_policy(%s, %s)"
                (u64_p 0 ) (u64_p 1) )
      | "sa_cookie_jar_policy" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_policy(%s, %s)"
                (u64_p 0 ) (ptr_p 1) )
      | "sa_cookie_jar_store" when n >= 7 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_jar_store_at(%s, %s, %s, %s, %s, %s, %s)"
                (u64_p 0 ) (ptr_p 1 ) (int_p 2 ) (ptr_p 3 ) (int_p 4 ) (int_p 5 ) (ptr_p 6) )
      | "sa_cookie_jar_header" when n >= 6 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_jar_header_at(%s, %s, %s, %s, %s, %s)"
                (u64_p 0 ) (ptr_p 1 ) (int_p 2 ) (int_p 3 ) (ptr_p 4 ) (ptr_p 5) )
      | "sa_cookie_jar_count" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_count(%s, %s)"
                (u64_p 0 ) (ptr_p 1) )
      | "sa_cookie_jar_at" when n >= 2 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_at(%s, %s)"
                (u64_p 0 ) (int_p 1) )
      | "sa_cookie_jar_clear" when n >= 1 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_clear(%s)"
                (u64_p 0) )
      | "sa_cookie_jar_evict_expired" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_evict_expired(%s, %s, %s)"
                (u64_p 0 ) (int_p 1 ) (ptr_p 2) )
      | "sa_cookie_jar_save" when n >= 3 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_save(%s, %s, %s)"
                (u64_p 0 ) (ptr_p 1 ) (int_p 2) )
      | "sa_cookie_jar_load" when n >= 4 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_load(%s, %s, %s, %s)"
                (u64_p 0 ) (ptr_p 1 ) (int_p 2 ) (ptr_p 3) )
      | "sa_cookie_jar_request_header" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_request_header(%s, %s, %s, %s, %s)"
                (u64_p 0 ) (ptr_p 1 ) (int_p 2 ) (ptr_p 3 ) (ptr_p 4) )
      | "sa_cookie_jar_store_response" when n >= 5 ->
          Some
            ( [],
              Printf.sprintf "sa_cx_cookie_jar_store_response(%s, %s, %s, %s, %s)"
                (u64_p 0 ) (ptr_p 1 ) (int_p 2 ) (ptr_p 3 ) (int_p 4) )
      (* F-class crypto_rest whole-family expansion (muse 61117
         order 3): helper calls mirror lib/interp.ml argument
         order and failure codes (0 ok, 1 invalid, 3 pem label
         absent, 4 oaep failure, 5 keygen urandom, 6 random
         urandom, 9 cap) *)
      | "sa_md5" when n >= 3 ->
          Some ([], Printf.sprintf "sa_cx_cr_hash(0, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2))
      | "sa_sha1" when n >= 3 ->
          Some ([], Printf.sprintf "sa_cx_cr_hash(1, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2))
      | "sa_sha256" when n >= 3 ->
          Some ([], Printf.sprintf "sa_cx_cr_hash(2, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2))
      | "sa_sha384" when n >= 3 ->
          Some ([], Printf.sprintf "sa_cx_cr_hash(3, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2))
      | "sa_sha512" when n >= 3 ->
          Some ([], Printf.sprintf "sa_cx_cr_hash(4, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2))
      | "sa_hmac_sha1" when n >= 5 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_hmac_entry(1, 64, %s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4))
      | "sa_hmac_sha256" when n >= 5 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_hmac_entry(2, 64, %s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4))
      | "sa_hmac_sha512" when n >= 5 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_hmac_entry(4, 128, %s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4))
      | "sa_hmac_sha1_hex" when n >= 7 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_hmac_hex(1, %s, %s, %s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4)
                  (int_p 5) (ptr_p 6))
      | "sa_hmac_sha256_hex" when n >= 7 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_hmac_hex(2, %s, %s, %s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4)
                  (int_p 5) (ptr_p 6))
      | "sa_pbkdf2_hmac_sha256" when n >= 7 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_pbkdf2(%s, %s, %s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (int_p 4)
                  (ptr_p 5) (int_p 6))
      | "sa_hkdf_sha256" when n >= 8 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_hkdf(%s, %s, %s, %s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4)
                  (int_p 5) (ptr_p 6) (int_p 7))
      | "sa_crypto_random_bytes" when n >= 2 ->
          Some ([], Printf.sprintf "sa_cx_cr_random(%s, %s)"
                  (ptr_p 0) (int_p 1))
      | "sa_crypto_timing_safe_equal" when n >= 5 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_timing_equal(%s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4))
      | "sa_pem_decode" when n >= 7 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_pem_decode(%s, %s, %s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4)
                  (int_p 5) (ptr_p 6))
      | "sa_x509_validity" when n >= 4 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_x509_validity(%s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (ptr_p 3))
      | "sa_ecdsa_signature_der_to_raw" when n >= 3 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_ecdsa_der_to_raw(%s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2))
      | "sa_ecdsa_signature_raw_to_der" when n >= 4 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_ecdsa_raw_to_der(%s, %s, %s, %s)"
                  (ptr_p 0) (ptr_p 1) (int_p 2) (ptr_p 3))
      | "sa_rsa_oaep_sha256_decrypt" when n >= 9 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_rsa_oaep_decrypt(%s, %s, %s, %s, %s, %s, %s, %s, %s)"
                  (ptr_p 0) (int_p 1) (ptr_p 2) (int_p 3) (ptr_p 4)
                  (int_p 5) (ptr_p 6) (int_p 7) (ptr_p 8))
      | "sa_rsa_generate_keypair" when n >= 7 ->
          Some ([], Printf.sprintf
                  "sa_cx_cr_rsa_keygen(%s, %s, %s, %s, %s, %s, %s)"
                  (int_p 0) (ptr_p 1) (int_p 2) (ptr_p 3) (ptr_p 4)
                  (int_p 5) (ptr_p 6))
      | "hash_new" when n >= 0 ->
          Some ([], "sa_cx_cr_hash_new()")
      | "hash_update" when n >= 3 ->
          Some ([], Printf.sprintf "sa_cx_cr_hash_update(%s, %s, %s)"
                  (u64_p 0) (ptr_p 1) (int_p 2))
      | "hash_digest" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_cr_hash_digest(%s)" (u64_p 0))
      | "buf_length" when n >= 1 ->
          Some ([], Printf.sprintf "sa_cx_cr_buf_length(%s)" (u64_p 0))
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
    @ (if unicode_present then
         [ "sa_cx_uni_canon_entries"; "sa_cx_uni_canon_pool";
           "sa_cx_uni_compat_entries"; "sa_cx_uni_compat_pool";
           "sa_cx_uni_ccc_entries"; "sa_cx_uni_compose_entries";
           "sa_cx_uni_bsearch"; "sa_cx_uni_ccc"; "sa_cx_uni_vec";
           "sa_cx_uni_push"; "sa_cx_uni_decompose";
           "sa_cx_uni_compose_pair"; "sa_cx_uni_encode_len";
           "sa_cx_uni_encode"; "sa_cx_unicode_normalize" ]
       else [])
    @ (if probe_present || regex_present || json_present then
         [ "sa_fs_next"; "sa_fs_alloc" ]
       else [])
    @ (if probe_present then
         [ "sa_probe_ent";
           "sa_probe_ents";
           "sa_probe_n";
           "sa_cx_probe_find";
           "sa_cx_probe_new";
           "sa_cx_probe_const";
           "sa_cx_probe_version";
           "sa_cx_probe_data";
           "sa_cx_probe_len";
           "sa_cx_probe_free";
           "sa_cx_ocaml_int";
           "sa_cx_jnumber";
           "sa_cx_probe_packed";
           "sa_cx_probe_unpacked" ]
       else [])
    @ (if probe_present || json_present then
         [ "sa_cx_jval";
           "sa_cx_jparse";
           "sa_cx_jnew";
           "sa_cx_jfree";
           "sa_cx_jpeek";
           "sa_cx_jskip_ws";
           "sa_cx_jhexval";
           "sa_cx_jread_hex4";
           "sa_cx_jbuf";
           "sa_cx_jbuf_put";
           "sa_cx_jbuf_utf8";
           "sa_cx_jparse_string";
           "sa_cx_jparse_value";
           "sa_cx_jfinish_number";
           "sa_cx_jparse_number";
           "sa_cx_jparse_document";
           "sa_cx_jassoc" ]
       else [])
    @ (if json_present then
         [ "sa_cx_json_nodes";
           "sa_cx_json_nodes_n";
           "sa_cx_json_bufs";
           "sa_cx_json_bufs_n";
           "sa_cx_json_writers";
           "sa_cx_json_writers_n";
           "sa_cx_json_streams";
           "sa_cx_json_streams_n";
           "sa_cx_json_scanners";
           "sa_cx_json_scanners_n";
           "sa_cx_json_dup";
           "sa_cx_json_find_node";
           "sa_cx_json_new_node";
           "sa_cx_json_find_buf";
           "sa_cx_json_new_buf";
           "sa_cx_json_find_writer";
           "sa_cx_json_find_stream_in";
           "sa_cx_json_bytes";
           "sa_cx_json_clone";
           "sa_cx_json_assoc_at";
           "sa_cx_json_f64_text";
           "sa_cx_jbuf_puts";
           "sa_cx_jbuf_putn";
           "sa_cx_json_escape";
           "sa_cx_json_stringify";
           "sa_cx_json_parse";
           "sa_cx_json_kind";
           "sa_cx_json_object_get";
           "sa_cx_json_array_get";
           "sa_cx_json_object_key_at";
           "sa_cx_json_obj_child";
           "sa_cx_json_object_get_string";
           "sa_cx_json_get_bool";
           "sa_cx_json_conv_i64";
           "sa_cx_json_get_i64";
           "sa_cx_json_conv_f64";
           "sa_cx_json_get_f64";
           "sa_cx_json_make_child";
           "sa_cx_json_object_set";
           "sa_cx_json_object_remove";
           "sa_cx_json_array_push";
           "sa_cx_json_string_ptr";
           "sa_cx_json_string_len";
           "sa_cx_json_value_count";
           "sa_cx_json_free_node";
           "sa_cx_json_stringify_node";
           "sa_cx_json_buffer_data";
           "sa_cx_json_buffer_len";
           "sa_cx_json_buffer_free";
           "sa_cx_json_indent_unit";
           "sa_cx_jw_indent";
           "sa_cx_jw_sep";
           "sa_cx_jw_after_value";
           "sa_cx_jw_string_text";
           "sa_cx_jw_f64_text";
           "sa_cx_json_stringify_pretty";
           "sa_cx_jw_object_field";
           "sa_cx_jw_finish_internal";
           "sa_cx_json_writer_of";
           "sa_cx_json_writer_new";
           "sa_cx_json_writer_write";
           "sa_cx_json_writer_end";
           "sa_cx_json_writer_object_field";
           "sa_cx_json_writer_field";
           "sa_cx_json_writer_finish";
           "sa_cx_json_writer_finish_buffer";
           "sa_cx_json_writer_free";
           "sa_cx_json_scan_string";
           "sa_cx_json_scan_number";
           "sa_cx_json_scan_token";
           "sa_cx_json_stream_new";
           "sa_cx_json_stream_next";
           "sa_cx_json_stream_slice_ptr";
           "sa_cx_json_stream_slice_len";
           "sa_cx_json_stream_free_in";
           "sa_cx_json_scanner_new";
           "sa_cx_json_scanner_feed";
           "sa_cx_json_scanner_end_input";
           "sa_cx_json_scanner_next";
           "sa_cx_json_node_ent";
           "sa_cx_json_buf_ent";
           "sa_cx_jwriter";
           "sa_cx_json_writer_ent";
           "sa_cx_json_stream_ent" ]
       else [])
    @ (if multipart_present || toml_present || yaml_present
          || compress_present || cookie_present || crypto_present then
         [ "sa_nh_next"; "sa_nh_alloc" ]
       else [])
    @ (if crypto_present then
         [ "sa_cx_cr_rotr32";
           "sa_cx_cr_rotl32";
           "sa_cx_cr_rotr64";
           "sa_cx_cr_sha256_k";
           "sa_cx_cr_sha256";
           "sa_cx_cr_sha512_k";
           "sa_cx_cr_sha512_gen";
           "sa_cx_cr_sha512";
           "sa_cx_cr_sha384";
           "sa_cx_cr_sha1";
           "sa_cx_cr_md5_k";
           "sa_cx_cr_md5";
           "sa_cx_cr_digest_len";
           "sa_cx_cr_digest";
           "sa_cx_cr_hash";
           "sa_cx_cr_hmac";
           "sa_cx_cr_hmac_entry";
           "sa_cx_cr_hmac_hex";
           "sa_cx_cr_pbkdf2";
           "sa_cx_cr_hkdf";
           "sa_cx_cr_random";
           "sa_cx_cr_timing_equal";
           "sa_cx_cr_b64_val";
           "sa_cx_cr_find_sub";
           "sa_cx_cr_pem_decode";
           "sa_cx_cr_days_from_civil";
           "sa_cx_cr_parse_uint";
           "sa_cx_cr_parse_time";
           "sa_cx_cr_x509_validity";
           "sa_cx_cr_ecdsa_der_int";
           "sa_cx_cr_ecdsa_der_to_raw";
           "sa_cx_cr_ecdsa_raw_to_der";
           "sa_cx_cr_mgf1";
           "sa_cx_cr_rsa_oaep_decrypt";
           "sa_cx_cr_bn_bitlen";
           "sa_cx_cr_bn_is_zero";
           "sa_cx_cr_bn_zero";
           "sa_cx_cr_bn_copy";
           "sa_cx_cr_bn_add";
           "sa_cx_cr_bn_sub";
           "sa_cx_cr_bn_mul";
           "sa_cx_cr_bn_divmod";
           "sa_cx_cr_bn_mod";
           "sa_cx_cr_bn_gcd";
           "sa_cx_cr_bn_mod_small";
           "sa_cx_cr_bn_div_small";
           "sa_cx_cr_bn_mul_small";
           "sa_cx_cr_bn_probable_prime";
           "sa_cx_cr_random_fill";
           "sa_cx_cr_gen_prime";
           "sa_cx_cr_der_len_size";
           "sa_cx_cr_der_put_len";
           "sa_cx_cr_der_int_tlv";
           "sa_cx_cr_der_wrap";
           "sa_cx_cr_rsa_keygen";
           "sa_cx_cr_hash_ent";
           "sa_cx_cr_hashes";
           "sa_cx_cr_hashes_n";
           "sa_cx_cr_hash_find";
           "sa_cx_cr_hash_new_ent";
           "sa_cx_cr_hash_new";
           "sa_cx_cr_hash_update";
           "sa_cx_cr_hash_digest";
           "sa_cx_cr_buf_length" ]
       else [])
    @ (if multipart_present then
         [ "SA_CX_MP_PID";
           "sa_cx_mp_part";
           "sa_cx_mp_doc";
           "sa_cx_mp_docs";
           "sa_cx_mp_docs_n";
           "sa_cx_mp_builder";
           "sa_cx_mp_builders";
           "sa_cx_mp_builders_n";
           "sa_cx_mp_buf";
           "sa_cx_mp_bufs";
           "sa_cx_mp_bufs_n";
           "sa_cx_mp_bnd_counter";
           "sa_cx_mp_input_len";
           "sa_cx_mp_dup";
           "sa_cx_mp_find";
           "sa_cx_mp_lower";
           "sa_cx_mp_header_value";
           "sa_cx_mp_disp_param";
           "sa_cx_mp_extract_boundary";
           "sa_cx_mp_write_out";
           "sa_cx_mp_find_doc";
           "sa_cx_mp_find_builder";
           "sa_cx_mp_find_buf";
           "sa_cx_mp_part_at";
           "sa_cx_mp_parse";
           "sa_cx_mp_free_doc";
           "sa_cx_mp_count";
           "sa_cx_mp_part_field";
           "sa_cx_mp_part_header";
           "sa_cx_mp_part_body";
           "sa_cx_mp_builder_new";
           "sa_cx_mp_builder_free";
           "sa_cx_mp_append";
           "sa_cx_mp_append_escaped";
           "sa_cx_mp_add_field";
           "sa_cx_mp_add_file";
           "sa_cx_mp_builder_boundary";
           "sa_cx_mp_builder_content_type";
           "sa_cx_mp_builder_finish";
           "sa_cx_mp_buffer_data";
           "sa_cx_mp_buffer_len";
           "sa_cx_mp_buffer_free" ]
       else [])
    @ (if toml_present then
         [ "sa_cx_tbuf";
           "sa_cx_tbuf_putn";
           "sa_cx_tbuf_putc";
           "sa_cx_tbuf_puts";
           "sa_cx_tval";
           "sa_cx_toml_doc";
           "sa_cx_toml_docs";
           "sa_cx_toml_docs_n";
           "sa_cx_toml_err";
           "sa_cx_toml_err_len";
           "sa_cx_toml_intern_ent";
           "sa_cx_toml_interns";
           "sa_cx_toml_interns_n";
           "sa_cx_toml_dup";
           "sa_cx_toml_intern";
           "sa_cx_toml_out_str";
           "sa_cx_tnew";
           "sa_cx_ttable";
           "sa_cx_tfind";
           "sa_cx_tappend";
           "sa_cx_ta_push";
           "sa_cx_tparse";
           "sa_cx_tfail";
           "sa_cx_tfail_s";
           "sa_cx_tpeek";
           "sa_cx_tskip_inline_ws";
           "sa_cx_tskip_comment";
           "sa_cx_tskip_trivia";
           "sa_cx_texpect_eol";
           "sa_cx_tadd_utf8";
           "sa_cx_thexval";
           "sa_cx_tparse_escape";
           "sa_cx_tstarts_with";
           "sa_cx_tparse_basic_string";
           "sa_cx_tparse_literal_string";
           "sa_cx_tsegs";
           "sa_cx_tsegs_push";
           "sa_cx_tsegs_free";
           "sa_cx_tparse_key_segment";
           "sa_cx_tparse_dotted_key";
           "sa_cx_tdescend";
           "sa_cx_tnavigate";
           "sa_cx_tinsert_value";
           "sa_cx_tis_digit";
           "sa_cx_tlooks_like_datetime";
           "sa_cx_tparse_int_token";
           "sa_cx_tparse_float_token";
           "sa_cx_tscalar";
           "sa_cx_tdigit_at";
           "sa_cx_tnum";
           "sa_cx_tdigits_us";
           "sa_cx_tvalid_date";
           "sa_cx_tvalid_time";
           "sa_cx_tvalidate_scalar";
           "sa_cx_tparse_scalar_token";
           "sa_cx_tparse_value";
           "sa_cx_tparse_keyval_into";
           "sa_cx_tparse_header";
           "sa_cx_tparse_document";
           "sa_cx_tsplit_path";
           "sa_cx_tparse_index";
           "sa_cx_tresolve";
           "sa_cx_twalk_parent";
           "sa_cx_tset_value";
           "sa_cx_tpush_value";
           "sa_cx_tremove_at";
           "sa_cx_tis_bare_key";
           "sa_cx_twrite_escaped";
           "sa_cx_twrite_key";
           "sa_cx_toml_f64_text";
           "sa_cx_twrite_float";
           "sa_cx_twrite_value";
           "sa_cx_twrite_table";
           "sa_cx_toml_find_doc";
           "sa_cx_toml_register";
           "sa_cx_toml_set_err";
           "sa_cx_toml_snapshot";
           "sa_cx_toml_parse";
           "sa_cx_toml_new";
           "sa_cx_toml_free";
           "sa_cx_toml_last_error";
           "sa_cx_toml_kind";
           "sa_cx_toml_get_text";
           "sa_cx_toml_get_scalar";
           "sa_cx_toml_array_get_string";
           "sa_cx_toml_array_get_i64";
           "sa_cx_toml_table_key_at";
           "sa_cx_toml_set_text";
           "sa_cx_toml_set_scalar";
           "sa_cx_toml_set_table";
           "sa_cx_toml_push_table";
           "sa_cx_toml_remove";
           "sa_cx_toml_stringify" ]
       else [])
    @ (if yaml_present then
         [ "sa_cx_y_anchor_find";
           "sa_cx_y_append_codepoint";
           "sa_cx_y_append_folded";
           "sa_cx_y_builder_add";
           "sa_cx_y_builder_finish";
           "sa_cx_y_builder_merge";
           "sa_cx_y_builder_push";
           "sa_cx_y_bump";
           "sa_cx_y_consume_newline_run";
           "sa_cx_y_count_spaces";
           "sa_cx_y_cur";
           "sa_cx_y_digit_val";
           "sa_cx_y_fail_alias";
           "sa_cx_y_fail_at";
           "sa_cx_y_fail_dup";
           "sa_cx_y_fail_msg";
           "sa_cx_y_fail_unsupported";
           "sa_cx_y_float_from_int";
           "sa_cx_y_flow_balanced";
           "sa_cx_y_flow_parse_atom";
           "sa_cx_y_flow_parse_entry";
           "sa_cx_y_flow_parse_mapping";
           "sa_cx_y_flow_parse_node";
           "sa_cx_y_flow_parse_node_full";
           "sa_cx_y_flow_parse_pair_value";
           "sa_cx_y_flow_parse_plain";
           "sa_cx_y_flow_parse_sequence";
           "sa_cx_y_flow_read_anchor";
           "sa_cx_y_flow_skip_ws";
           "sa_cx_y_fold_flow_plain";
           "sa_cx_y_gather_flow";
           "sa_cx_y_int_syntax";
           "sa_cx_y_is_anchor_char";
           "sa_cx_y_is_blank";
           "sa_cx_y_is_comment";
           "sa_cx_y_is_digit_base";
           "sa_cx_y_is_indicator";
           "sa_cx_y_is_null";
           "sa_cx_y_is_seq_start";
           "sa_cx_y_line_indent";
           "sa_cx_y_marker_rest";
           "sa_cx_y_parse_block_mapping";
           "sa_cx_y_parse_block_node";
           "sa_cx_y_parse_block_scalar";
           "sa_cx_y_parse_block_sequence";
           "sa_cx_y_parse_double";
           "sa_cx_y_parse_float";
           "sa_cx_y_parse_inline_node";
           "sa_cx_y_parse_int_exact";
           "sa_cx_y_parse_nested_value";
           "sa_cx_y_parse_plain_block";
           "sa_cx_y_parse_quoted_gathered";
           "sa_cx_y_parse_root";
           "sa_cx_y_parse_single";
           "sa_cx_y_parse_value_after_key";
           "sa_cx_y_peek";
           "sa_cx_y_peek_at";
           "sa_cx_y_peek_view";
           "sa_cx_y_register";
           "sa_cx_y_resolve_plain";
           "sa_cx_y_rtrim";
           "sa_cx_y_scan_block_key";
           "sa_cx_y_skip_blank";
           "sa_cx_y_spaces_before_newline";
           "sa_cx_y_split_documents";
           "sa_cx_y_starts";
           "sa_cx_y_strip_comment";
           "sa_cx_y_strip_prefixes";
           "sa_cx_y_throw";
           "sa_cx_y_trim";
           "sa_cx_y_valid_anchor";
           "sa_cx_y_valid_digit_run";
           "sa_cx_ya_push";
           "sa_cx_yaml_array_get_i64";
           "sa_cx_yaml_array_get_string";
           "sa_cx_yaml_count_documents";
           "sa_cx_yaml_doc";
           "sa_cx_yaml_docs";
           "sa_cx_yaml_docs_n";
           "sa_cx_yaml_emit_json";
           "sa_cx_yaml_emit_mapping";
           "sa_cx_yaml_emit_sequence";
           "sa_cx_yaml_err";
           "sa_cx_yaml_err_len";
           "sa_cx_yaml_f64_text";
           "sa_cx_yaml_find_doc";
           "sa_cx_yaml_free_doc";
           "sa_cx_yaml_get_scalar";
           "sa_cx_yaml_get_string";
           "sa_cx_yaml_intern";
           "sa_cx_yaml_intern_ent";
           "sa_cx_yaml_interns";
           "sa_cx_yaml_interns_n";
           "sa_cx_yaml_kind";
           "sa_cx_yaml_last_error";
           "sa_cx_yaml_new_doc";
           "sa_cx_yaml_out_str";
           "sa_cx_yaml_parse";
           "sa_cx_yaml_parse_at";
           "sa_cx_yaml_parse_common";
           "sa_cx_yaml_parse_index";
           "sa_cx_yaml_plain_safe";
           "sa_cx_yaml_push_value";
           "sa_cx_yaml_register";
           "sa_cx_yaml_remove";
           "sa_cx_yaml_remove_at";
           "sa_cx_yaml_resolve";
           "sa_cx_yaml_set_err";
           "sa_cx_yaml_set_scalar";
           "sa_cx_yaml_set_text";
           "sa_cx_yaml_set_value";
           "sa_cx_yaml_snapshot";
           "sa_cx_yaml_split_path";
           "sa_cx_yaml_stringify";
           "sa_cx_yaml_stringify_doc";
           "sa_cx_yaml_walk_parent";
           "sa_cx_yaml_write_float";
           "sa_cx_yaml_write_json_string";
           "sa_cx_yaml_write_scalar";
           "sa_cx_yaml_write_string";
           "sa_cx_ybuf";
           "sa_cx_ybuf_putc";
           "sa_cx_ybuf_putn";
           "sa_cx_ybuf_puts";
           "sa_cx_ybuilder";
           "sa_cx_yclone";
           "sa_cx_ycursor";
           "sa_cx_ydup";
           "sa_cx_yfind";
           "sa_cx_yflow_node";
           "sa_cx_yintsyn";
           "sa_cx_yjmp";
           "sa_cx_yline";
           "sa_cx_ynew";
           "sa_cx_ynull";
           "sa_cx_yparser";
           "sa_cx_ypart";
           "sa_cx_ypart2";
           "sa_cx_yrange";
           "sa_cx_ysegs";
           "sa_cx_ystr";
           "sa_cx_ystr_eq";
           "sa_cx_ystr_eq2";
           "sa_cx_ystr_lit";
           "sa_cx_ystr_of";
           "sa_cx_ystring";
           "sa_cx_ytappend";
           "sa_cx_yval";
           "sa_cx_yview" ]
       else [])
    @ (if regex_present then
         [ "SA_CX_RA_ALT";
           "SA_CX_RA_ANY";
           "SA_CX_RA_BACKREF";
           "SA_CX_RA_BOL";
           "SA_CX_RA_CHAR";
           "SA_CX_RA_CLASS";
           "SA_CX_RA_CONCAT";
           "SA_CX_RA_EMPTY";
           "SA_CX_RA_EOL";
           "SA_CX_RA_GROUP";
           "SA_CX_RA_REPEAT";
           "SA_CX_RA_WB";
           "SA_CX_RX_ANY";
           "SA_CX_RX_BACKREF";
           "SA_CX_RX_BOL";
           "SA_CX_RX_CHAR";
           "SA_CX_RX_CLASS";
           "SA_CX_RX_EOL";
           "SA_CX_RX_JMP";
           "SA_CX_RX_MATCH";
           "SA_CX_RX_PUSH";
           "SA_CX_RX_SAVE";
           "SA_CX_RX_SPLIT";
           "SA_CX_RX_WB";
           "sa_cx_rx_ast";
           "sa_cx_rx_push";
           "sa_cx_rx_gen_node_impl";
           "sa_cx_rx_parse_alt_impl";
           "sa_cx_rx_alt";
           "sa_cx_rx_bm_set";
           "sa_cx_rx_buf";
           "sa_cx_rx_buffer_data";
           "sa_cx_rx_buffer_len";
           "sa_cx_rx_bufs";
           "sa_cx_rx_bufs_n";
           "sa_cx_rx_bufw";
           "sa_cx_rx_bufw_put";
           "sa_cx_rx_bump";
           "sa_cx_rx_caps_groups";
           "sa_cx_rx_char_eq";
           "sa_cx_rx_class_match";
           "sa_cx_rx_class_pred";
           "sa_cx_rx_collect";
           "sa_cx_rx_compile";
           "sa_cx_rx_ctx";
           "sa_cx_rx_emit";
           "sa_cx_rx_escape_node";
           "sa_cx_rx_exec";
           "sa_cx_rx_expand";
           "sa_cx_rx_find_buf";
           "sa_cx_rx_find_list";
           "sa_cx_rx_find_match";
           "sa_cx_rx_find_prog";
           "sa_cx_rx_find_split";
           "sa_cx_rx_free_buffer";
           "sa_cx_rx_free_list";
           "sa_cx_rx_free_match";
           "sa_cx_rx_free_prog";
           "sa_cx_rx_free_split";
           "sa_cx_rx_gen";
           "sa_cx_rx_gen_node";
           "sa_cx_rx_group_count";
           "sa_cx_rx_group_len";
           "sa_cx_rx_group_ptr";
           "sa_cx_rx_group_start";
           "sa_cx_rx_input";
           "sa_cx_rx_inst";
           "sa_cx_rx_is_alt_sep";
           "sa_cx_rx_is_group_close";
           "sa_cx_rx_is_word";
           "sa_cx_rx_list";
           "sa_cx_rx_list_at";
           "sa_cx_rx_list_count";
           "sa_cx_rx_lists";
           "sa_cx_rx_lists_n";
           "sa_cx_rx_lower";
           "sa_cx_rx_do_match";
           "sa_cx_rx_match_all";
           "sa_cx_rx_matches";
           "sa_cx_rx_matches_n";
           "sa_cx_rx_new_match";
           "sa_cx_rx_node";
           "sa_cx_rx_parse_alt";
           "sa_cx_rx_parse_atom";
           "sa_cx_rx_parse_class";
           "sa_cx_rx_parse_class_item";
           "sa_cx_rx_parse_concat";
           "sa_cx_rx_parse_interval";
           "sa_cx_rx_parse_repeat";
           "sa_cx_rx_parser";
           "sa_cx_rx_peek";
           "sa_cx_rx_prog";
           "sa_cx_rx_progs";
           "sa_cx_rx_progs_n";
           "sa_cx_rx_quantifier_ahead";
           "sa_cx_rx_read_uint";
           "sa_cx_rx_replace";
           "sa_cx_rx_run";
           "sa_cx_rx_space_bm";
           "sa_cx_rx_do_split";
           "sa_cx_rx_split_count";
           "sa_cx_rx_split_len";
           "sa_cx_rx_split_ptr";
           "sa_cx_rx_splits";
           "sa_cx_rx_splits_n";
           "sa_cx_rx_upper";
           "sa_cx_rx_word_bm" ]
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
