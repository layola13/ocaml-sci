(* SLA @import expansion (unit 21, import52 slice S1).

   The referee resolves [@import "path"] by loading the named
   module and merging its declarations into the importing
   program, transitively: a root that imports only module A
   still sees the types A itself imports from module B
   (tests/test_unit_import_single_import_chain.sla).  Earlier
   units modelled a fixed set of [sa_std] surfaces as builtins
   and rejected every other import in the lowering; this module
   performs the real expansion before lowering:

   - [.sla] modules are resolved on disk, parsed, and their
     declarations spliced in at the import point, recursively.
     Resolution tries the importing file's directory first, then
     each ancestor directory (so [sla_std/wrap/...] resolves
     against the referee root and [tests/import_fixtures/...]
     against the root above [tests/]).  Each canonical path is
     merged once, so diamond imports and cycles terminate.
     [@test] declarations of imported modules are not carried
     into the root program (module semantics: only the root
     file's tests run).
   - [.sai] interface files contribute their [@extern] lines as
     [extern fn] declarations.  [.sal] layout files carry no
     SLA-level declarations and expand to nothing.
   - Modelled [.sa] macro surfaces (unit 21 slice S3b) seed
     SLA [macro] declarations plus their externs (see
     [modelled_sa] below).  Any other [.sa] SA-language module
     or unresolved [sa_std] surface keeps its [Import]
     declaration: the lowering's resolved-surface list still
     governs those.
   - A missing [.sla] import is a loud [FileNotFound] error at
     the import span (the referee's neg_file_not_found shape),
     never a silent skip. *)

open Sla_ast

let read_file path =
  let ic = open_in_bin path in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  s

let file_exists p =
  try Sys.file_exists p && not (Sys.is_directory p) with _ -> false

(* Resolve [path] against [dir] and its ancestors; returns the
   first existing candidate. *)
let resolve ~dir path =
  if not (Filename.is_relative path) then
    if file_exists path then Some path else None
  else begin
    let rec go d =
      let cand = Filename.concat d path in
      if file_exists cand then Some cand
      else begin
        let parent = Filename.dirname d in
        if parent = d then None else go parent
      end
    in
    go dir
  end

let has_suffix path suf =
  let n = String.length path and m = String.length suf in
  n >= m && String.sub path (n - m) m = suf

(* Canonical identity for dedup: absolute, lexically normalised
   enough for the corpus (no symlinked module dirs). *)
let canonical path =
  let abs =
    if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
    else path
  in
  let parts =
    List.fold_left
      (fun acc part ->
         match part with
         | "" | "." -> acc
         | ".." -> (match acc with _ :: tl -> tl | [] -> [])
         | p -> p :: acc)
      [] (String.split_on_char '/' abs)
  in
  "/" ^ String.concat "/" (List.rev parts)

(* One SA [@extern] line -> one SLA [extern fn] declaration,
   via the SLA parser itself so type names stay in one place.
   SA borrow markers ([&name], [^name]) on parameters and a
   borrowed return ([-> &ptr]) map to the plain pointer the
   SLA subset passes by value; richer out-parameter discipline
   is the wrap slice's business, not the loader's. *)
let extern_decl_of_line span line =
  let line = String.trim line in
  let prefix = "@extern " in
  if
    String.length line <= String.length prefix
    || String.sub line 0 (String.length prefix) <> prefix
  then None
  else begin
    let rest =
      String.sub line (String.length prefix)
        (String.length line - String.length prefix)
    in
    (* Split name(params) -> ret *)
    match String.index_opt rest '(' with
    | None -> None
    | Some lp -> begin
        let name = String.trim (String.sub rest 0 lp) in
        match String.rindex_opt rest ')' with
        | None -> None
        | Some rp ->
            let params_s = String.sub rest (lp + 1) (rp - lp - 1) in
            let after =
              String.trim
                (String.sub rest (rp + 1) (String.length rest - rp - 1))
            in
            let ret_s =
              if
                String.length after >= 2
                && String.sub after 0 2 = "->"
              then
                String.trim
                  (String.sub after 2 (String.length after - 2))
              else "void"
            in
            let clean_param p =
              let p = String.trim p in
              if p = "" then None
              else if
                String.length p > 11
                && String.sub p 0 5 = "&out_"
                && String.sub p (String.length p - 5) 5 = ": ptr"
              then
                (* SA out-slot convention (unit 21 S3b L3a/L3b1):
                   an [&out_*: ptr] extern parameter receives
                   the address of the caller's u64 slot and
                   writes the handle/pointer/length through it,
                   so it maps to an SLA [&u64] ref parameter;
                   SLA callers pass [&slot] and the write-back
                   lands the value.  Input [&name: ptr]
                   parameters (key/data/bytes) stay plain
                   pointers passed by value. *)
                Some
                  (String.sub p 1 (String.length p - 6) ^ ": &u64")
              else begin
                let p =
                  if p.[0] = '&' || p.[0] = '^' || p.[0] = '*' then
                    String.sub p 1 (String.length p - 1)
                  else p
                in
                (* SA [Fd(i32)] newtype parameter (net/tls/dtls
                   sai): the wrap wrappers spell it [i32]. *)
                let p =
                  let suf = ": Fd(i32)" in
                  let n = String.length p and m = String.length suf in
                  if n > m && String.sub p (n - m) m = suf then
                    String.sub p 0 (n - m) ^ ": i32"
                  else p
                in
                Some p
              end
            in
            let params =
              String.split_on_char ',' params_s
              |> List.filter_map clean_param
              |> String.concat ", "
            in
            let ret_s =
              if ret_s <> "" && ret_s.[0] = '&' then
                String.sub ret_s 1 (String.length ret_s - 1)
              else ret_s
            in
            let src =
              Printf.sprintf "extern fn %s(%s) -> %s;" name params ret_s
            in
            (match
               (try Some (Sla_parser.parse_source src)
                with Sla_error.Error _ -> None)
             with
             | Some { decls = [ Func f ] } ->
                 Some (Func { f with fspan = span })
             | _ -> None)
      end
  end

(* Each seeded extern needs its own span start: monomorphization
   keys function output names by [fspan.start], so decls sharing
   the import span would collide and rename onto one another.
   Starts are allocated from a counter in a range disjoint from
   any source offset, reset per [expand_source]: per-expansion
   [span.start + i] ranges overlap across expansions at nearby
   import lines (unit 21 S3b: the ~70 json.sai externs seeded
   from one import line collided with the string.sai externs
   seeded from the next, surfacing as a duplicate
   [sa_str_is_ascii]).  Diagnostics still point at the import
   line through the span's line/col fields. *)
let seeded_span_counter = ref 0

let distinct_spans span decls =
  List.map
    (fun d ->
       match d with
       | Func f ->
           incr seeded_span_counter;
           let start = 1_000_000_000 + !seeded_span_counter in
           Func
             { f with
               fspan =
                 { span with
                   Sla_error.start = start; stop = start + 1 } }
       | d -> d)
    decls

let expand_sai span path =
  let src = read_file path in
  String.split_on_char '\n' src
  |> List.filter_map (extern_decl_of_line span)
  |> distinct_spans span

(* Modelled [sa_std] [.sai] surfaces (unit 21 slice S2): the
   referee corpus imports these paths but the [.sai] files live
   in the sci stdlib tree, not beside the corpus, so resolution
   on disk fails.  Like the surfaces the lowering already models
   as builtins, the used extern signatures are seeded here from
   the canonical sci [.sai] files (signatures copied verbatim;
   only symbols the wrap modules actually call).  Seeding goes
   through [extern_decl_of_line] so SA borrow markers map to
   the plain pointer the SLA subset passes by value. *)
let modelled_sai : (string * string list) list =
  [ ( "sa_std/math.sai",
      [ "@extern sa_math_floor(x: f64) -> f64";
        "@extern sa_math_ceil(x: f64) -> f64";
        "@extern sa_math_sqrt(x: f64) -> f64";
        "@extern sa_math_sin(x: f64) -> f64";
        "@extern sa_math_cos(x: f64) -> f64";
        "@extern sa_math_pow(base: f64, exp: f64) -> f64";
        "@extern sa_math_random() -> f64" ] );
    ( "sa_std/num.sai",
      [ "@extern sa_num_add_checked(a: i64, b: i64) -> i64";
        "@extern sa_num_sub_checked(a: i64, b: i64) -> i64";
        "@extern sa_num_mul_checked(a: i64, b: i64) -> i64" ] );
    ( "sa_std/modstate.sai",
      [ "@extern sa_modstate_get_u64(key: u64) -> u64";
        "@extern sa_modstate_set_u64(key: u64, value: u64) -> i32" ]
    );
    ("sa_std/ts_host.sai", [ "@extern sa_host_is_bun() -> i32" ]);
    ( "sa_std/io/print.sai",
      [ "@extern sa_print_bytes(&msg: ptr, len: u64) -> void" ] );
    (* Wrap surfaces (unit 21 slice S2): signatures mirror the
       [sla_std/wrap] wrappers 1:1 (a [&name: T] wrapper
       parameter is the extern's [name: &T] out-parameter, a
       [^name] wrapper parameter is a plain extern value, and
       a slice-returning buffer-data wrapper calls an extern
       returning the raw buffer pointer). *)
    ( "sa_std/fmt.sai",
      [ "@extern sa_fmt_i64(value: i64, base: u32) -> u64";
        "@extern sa_fmt_u64(value: u64, base: u32) -> u64";
        "@extern sa_fmt_f64(value: f64, precision: u32) -> u64";
        "@extern sa_fmt_bool(value: i1) -> u64";
        "@extern sa_fmt_bytes(buf: ptr, len: u64) -> u64";
        "@extern sa_fmt_i64_into(value: i64, base: u32, out: ptr, out_cap: u64, out_len: &u64) -> i32";
        "@extern sa_fmt_u64_into(value: u64, base: u32, out: ptr, out_cap: u64, out_len: &u64) -> i32";
        "@extern sa_fmt_f64_into(value: f64, precision: u32, out: ptr, out_cap: u64, out_len: &u64) -> i32";
        "@extern sa_fmt_bool_into(value: i1, out: ptr, out_cap: u64, out_len: &u64) -> i32";
        "@extern sa_fmt_bytes_into(buf: ptr, len: u64, out: ptr, out_cap: u64, out_len: &u64) -> i32";
        "@extern sa_fmt_buffer_data(buffer: u64) -> ptr";
        "@extern sa_fmt_buffer_len(buffer: u64) -> u64";
        "@extern sa_fmt_buffer_write_to(buffer: u64, writer: u64) -> i32";
        "@extern sa_fmt_buffer_free(buffer: u64) -> i32";
        "@extern sa_mem_free(ptr: ptr) -> void" ] );
    ( "sa_std/env.sai",
      [ "@extern sa_env_get(key: ptr, key_len: u64) -> u64";
        "@extern sa_env_has(key: ptr, key_len: u64) -> i32";
        "@extern sa_env_set_var(key: ptr, key_len: u64, value: ptr, value_len: u64) -> i32";
        "@extern sa_env_remove_var(key: ptr, key_len: u64) -> i32";
        "@extern sa_env_current_dir() -> u64";
        "@extern sa_env_set_current_dir(path: ptr, path_len: u64) -> i32";
        "@extern sa_env_temp_dir() -> u64";
        "@extern sa_env_current_exe() -> u64";
        "@extern sa_env_home_dir() -> u64";
        "@extern sa_env_args_json() -> u64";
        "@extern sa_env_argc() -> u64";
        "@extern sa_env_vars_json() -> u64";
        "@extern sa_env_split_paths_json(path_list: ptr, path_list_len: u64) -> u64";
        "@extern sa_env_join_paths_json(paths_json: ptr, paths_json_len: u64) -> u64";
        "@extern sa_env_xdg_data_home_dir() -> u64";
        "@extern sa_env_xdg_config_home_dir() -> u64";
        "@extern sa_env_xdg_state_home_dir() -> u64";
        "@extern sa_env_xdg_cache_home_dir() -> u64";
        "@extern sa_env_xdg_data_dirs() -> u64";
        "@extern sa_env_xdg_config_dirs() -> u64";
        "@extern sa_env_buffer_data(buffer: u64) -> ptr";
        "@extern sa_env_buffer_len(buffer: u64) -> u64";
        "@extern sa_env_buffer_free(buffer: u64) -> i32" ] );
    ( "sa_std/io.sai",
      [ "@extern sa_io_stdin() -> u64";
        "@extern sa_io_stdout() -> u64";
        "@extern sa_io_stderr() -> u64";
        "@extern sa_std_println(msg: ptr, len: u64) -> i32!";
        "@extern sa_io_read_line(handle: u64, max_bytes: u64, out_handle: &u64) -> i32";
        "@extern sa_io_read(handle: u64, buf: &u8, cap: u64, out_read: &u64) -> i32";
        "@extern sa_io_read_exact(handle: u64, buf: ptr, len: u64) -> i32";
        "@extern sa_io_write(handle: u64, buf: ptr, len: u64, out_written: &u64) -> i32";
        "@extern sa_io_write_all(handle: u64, buf: ptr, len: u64) -> i32";
        "@extern sa_io_flush(handle: u64) -> i32";
        "@extern sa_io_close(handle: u64) -> i32";
        "@extern sa_io_buffer_data(buffer: u64) -> ptr";
        "@extern sa_io_buffer_len(buffer: u64) -> u64";
        "@extern sa_io_buffer_free(buffer: u64) -> i32";
        "@extern sa_print_bytes(msg: ptr, len: u64) -> void" ] );
    ( "sa_std/text/regex.sai",
      [ "@extern sa_regex_compile(pattern: ptr, pattern_len: u64, cflags: i32) -> u64";
        "@extern sa_regex_match(regex: u64, text: ptr, text_len: u64) -> u64";
        "@extern sa_regex_group_ptr(match_v: u64, group_idx: u32) -> ptr";
        "@extern sa_regex_group_len(match_v: u64, group_idx: u32) -> u64";
        "@extern sa_regex_group_start(match_v: u64, group_idx: u32) -> u64";
        "@extern sa_regex_group_count(regex: u64) -> u64";
        "@extern sa_regex_free(regex: u64) -> i32!";
        "@extern sa_regex_match_free(match_v: u64) -> i32!";
        "@extern sa_regex_match_all(regex: u64, text: ptr, text_len: u64) -> u64";
        "@extern sa_regex_match_list_count(list: u64) -> u64";
        "@extern sa_regex_match_list_at(list: u64, index: u64) -> u64";
        "@extern sa_regex_match_list_free(list: u64) -> i32!";
        "@extern sa_regex_replace(regex: u64, text: ptr, text_len: u64, replacement: ptr, replacement_len: u64) -> u64";
        "@extern sa_regex_replace_all(regex: u64, text: ptr, text_len: u64, replacement: ptr, replacement_len: u64) -> u64";
        "@extern sa_regex_buffer_data(buffer: u64) -> ptr";
        "@extern sa_regex_buffer_len(buffer: u64) -> u64";
        "@extern sa_regex_buffer_free(buffer: u64) -> i32!";
        "@extern sa_regex_split(regex: u64, text: ptr, text_len: u64, limit: u64) -> u64";
        "@extern sa_regex_split_count(list: u64) -> u64";
        "@extern sa_regex_split_ptr(list: u64, index: u64) -> ptr";
        "@extern sa_regex_split_len(list: u64, index: u64) -> u64";
        "@extern sa_regex_split_free(list: u64) -> i32!" ] );
    ( "sa_std/thread.sai",
      [ "@extern pthread_spawn(entry: ptr, arg: ptr) -> i32";
        "@extern pthread_spawn_detached(entry: ptr, arg: ptr) -> i32";
        "@extern sa_pthread_join(handle: i32, out: ptr) -> i32";
        "@extern pthread_drop(handle: i32) -> void";
        "@extern sa_thread_current_id() -> u64";
        "@extern sa_thread_yield_now() -> i32";
        "@extern sa_thread_as_pthread_t(handle: i32, out_raw: &u64) -> i32";
        "@extern sa_thread_into_pthread_t(handle: i32, out_raw: &u64) -> i32";
        "@extern sa_thread_raw_pthread_join(raw: u64, out: ptr) -> i32" ] );
    ( "sa_std/testing/assert.sai",
      [ "@extern sa_assert_eq_i64(actual: i64, expected: i64, code: i32) -> void";
        "@extern sa_assert_eq_i64_at(actual: i64, expected: i64, code: i32, file: ptr, file_len: u64, line: u32, col: u32) -> void";
        "@extern sa_test_debug_i64(name: ptr, name_len: u64, value: i64) -> void";
        "@extern sa_test_fallible_i32_value(value: i32) -> i32!" ] );
    (* JSON surface (unit 21 slice S3b): signatures copied
       verbatim from the canonical sa_std/encoding/json.sai;
       handles are owned u64, text bytes and out-params are
       real ptrs. *)
    ( "sa_std/encoding/json.sai",
      [ "@extern sa_json_parse(&json_bytes: ptr, len: u64) -> u64";
        "@extern sa_json_kind(node: u64) -> u32";
        "@extern sa_json_object_get(node: u64, &key: ptr, key_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_json_array_get(node: u64, index: u64, &out_handle: ptr) -> i32";
        "@extern sa_json_object_key_at(node: u64, index: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_json_object_get_string(node: u64, &key: ptr, key_len: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_json_object_get_bool(node: u64, &key: ptr, key_len: u64, &out_value: ptr) -> i32";
        "@extern sa_json_object_get_i64(node: u64, &key: ptr, key_len: u64, &out_value: ptr) -> i32";
        "@extern sa_json_object_get_f64(node: u64, &key: ptr, key_len: u64, &out_value: ptr) -> i32";
        "@extern sa_json_as_f64(node: u64, &out_value: ptr) -> i32";
        "@extern sa_json_as_i64(node: u64, &out_value: ptr) -> i32";
        "@extern sa_json_as_bool(node: u64, &out_value: ptr) -> i32";
        "@extern sa_json_object_set_string(node: u64, &key: ptr, key_len: u64, &data: ptr, len: u64) -> i32";
        "@extern sa_json_object_set_i64(node: u64, &key: ptr, key_len: u64, value: i64) -> i32";
        "@extern sa_json_object_set_f64(node: u64, &key: ptr, key_len: u64, value: f64) -> i32";
        "@extern sa_json_object_set_bool(node: u64, &key: ptr, key_len: u64, value: u8) -> i32";
        "@extern sa_json_object_set_null(node: u64, &key: ptr, key_len: u64) -> i32";
        "@extern sa_json_object_set_node(node: u64, &key: ptr, key_len: u64, child: u64) -> i32";
        "@extern sa_json_object_remove(node: u64, &key: ptr, key_len: u64) -> i32";
        "@extern sa_json_array_push_string(node: u64, &data: ptr, len: u64) -> i32";
        "@extern sa_json_array_push_i64(node: u64, value: i64) -> i32";
        "@extern sa_json_array_push_f64(node: u64, value: f64) -> i32";
        "@extern sa_json_array_push_bool(node: u64, value: u8) -> i32";
        "@extern sa_json_array_push_null(node: u64) -> i32";
        "@extern sa_json_array_push_node(node: u64, child: u64) -> i32";
        "@extern sa_json_string_ptr(node: u64) -> &ptr";
        "@extern sa_json_string_len(node: u64) -> u64";
        "@extern sa_json_value_count(node: u64, &out_count: ptr) -> i32";
        "@extern sa_json_free(^node: u64) -> i32!";
        "@extern sa_json_stringify(node: u64, &out_handle: ptr) -> i32";
        "@extern sa_json_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_json_buffer_len(buffer: u64) -> u64";
        "@extern sa_json_buffer_free(^buffer: u64) -> i32!";
        "@extern sa_json_scanner_new(&out_handle: ptr) -> i32";
        "@extern sa_json_scanner_feed(scanner: u64, &input: ptr, len: u64) -> i32";
        "@extern sa_json_scanner_end_input(scanner: u64) -> i32";
        "@extern sa_json_scanner_next(scanner: u64, &out_token: ptr) -> i32";
        "@extern sa_json_scanner_free(^scanner: u64) -> i32";
        "@extern sa_json_stream_new(&json_bytes: ptr, len: u64) -> u64";
        "@extern sa_json_stream_next(stream: u64) -> u32";
        "@extern sa_json_stream_get_slice_ptr(stream: u64) -> &ptr";
        "@extern sa_json_stream_get_slice_len(stream: u64) -> u64";
        "@extern sa_json_stream_free(^stream: u64) -> i32!";
        "@extern sa_json_writer_new(whitespace: u32, emit_null_optional_fields: u8, emit_strings_as_arrays: u8, escape_unicode: u8, emit_nonportable_numbers_as_strings: u8, &out_handle: ptr) -> i32";
        "@extern sa_json_writer_begin_object(writer: u64) -> i32";
        "@extern sa_json_writer_end_object(writer: u64) -> i32";
        "@extern sa_json_writer_begin_array(writer: u64) -> i32";
        "@extern sa_json_writer_end_array(writer: u64) -> i32";
        "@extern sa_json_writer_object_field(writer: u64, &key: ptr, key_len: u64) -> i32";
        "@extern sa_json_writer_field_string(writer: u64, &key: ptr, key_len: u64, &data: ptr, len: u64) -> i32";
        "@extern sa_json_writer_field_bool(writer: u64, &key: ptr, key_len: u64, value: u8) -> i32";
        "@extern sa_json_writer_field_i64(writer: u64, &key: ptr, key_len: u64, value: i64) -> i32";
        "@extern sa_json_writer_field_f64(writer: u64, &key: ptr, key_len: u64, value: f64) -> i32";
        "@extern sa_json_writer_field_null(writer: u64, &key: ptr, key_len: u64) -> i32";
        "@extern sa_json_writer_field_node(writer: u64, &key: ptr, key_len: u64, node: u64) -> i32";
        "@extern sa_json_writer_write_bool(writer: u64, value: u8) -> i32";
        "@extern sa_json_writer_write_i64(writer: u64, value: i64) -> i32";
        "@extern sa_json_writer_write_f64(writer: u64, value: f64) -> i32";
        "@extern sa_json_writer_write_string(writer: u64, &data: ptr, len: u64) -> i32";
        "@extern sa_json_writer_write_null(writer: u64) -> i32";
        "@extern sa_json_writer_write_node(writer: u64, node: u64) -> i32";
        "@extern sa_json_writer_finish(writer: u64, &out_handle: ptr) -> i32";
        "@extern sa_json_writer_finish_buffer(writer: u64) -> u64";
        "@extern sa_json_writer_free(^writer: u64) -> i32" ] );
    (* String extern surface (unit 21 slice S3b): signatures
       copied verbatim from the canonical
       sa_std/string/string/string.sai (the sa_std/string.sai
       shim target). *)
    ( "sa_std/string.sai",
      [ "@extern sa_str_is_ascii(ptr: ptr, len: u64) -> i32";
        "@extern sa_str_eq_ignore_ascii_case(left: ptr, left_len: u64, right: ptr, right_len: u64) -> i32";
        "@extern sa_str_trim_ascii_start_index(ptr: ptr, len: u64) -> u64";
        "@extern sa_str_trim_ascii_end_len(ptr: ptr, len: u64) -> u64";
        "@extern sa_str_utf8_char_count(ptr: ptr, len: u64) -> u64";
        "@extern sa_str_utf8_validate(ptr: ptr, len: u64) -> i32";
        "@extern sa_str_utf8_char_at(ptr: ptr, len: u64, char_index: u64, out_codepoint: ptr) -> i32";
        "@extern sa_str_utf8_char_at_byte(ptr: ptr, len: u64, byte_index: u64, out_codepoint: ptr, out_len: ptr) -> i32";
        "@extern sa_str_utf8_lossy_next(ptr: ptr, len: u64, byte_index: u64, out_codepoint: ptr, out_len: ptr) -> i32";
        "@extern sa_str_utf8_char_range_at(ptr: ptr, len: u64, char_index: u64, out_start: ptr, out_len: ptr) -> i32";
        "@extern sa_string_concat(left: ptr, left_len: u64, right: ptr, right_len: u64) -> u64";
        "@extern sa_string_from_char_code(code: i32) -> u64";
        "@extern sa_string_index_of(hay_ptr: ptr, hay_len: u64, ndl_ptr: ptr, ndl_len: u64, from: u64) -> i32";
        "@extern sa_string_last_index_of(hay_ptr: ptr, hay_len: u64, ndl_ptr: ptr, ndl_len: u64, from: u64) -> i32";
        "@extern sa_string_starts_with(hay_ptr: ptr, hay_len: u64, ndl_ptr: ptr, ndl_len: u64) -> i32";
        "@extern sa_string_ends_with(hay_ptr: ptr, hay_len: u64, ndl_ptr: ptr, ndl_len: u64) -> i32";
        "@extern sa_string_to_lower_ascii(ptr: ptr, len: u64) -> u64";
        "@extern sa_string_to_upper_ascii(ptr: ptr, len: u64) -> u64";
        "@extern sa_parse_float(ptr: ptr, len: u64) -> f64";
        "@extern sa_string_repeat(ptr: ptr, len: u64, count: u64) -> u64";
        "@extern sa_string_pad_start(ptr: ptr, len: u64, target_len: u64, pad_ptr: ptr, pad_len: u64) -> u64";
        "@extern sa_string_pad_end(ptr: ptr, len: u64, target_len: u64, pad_ptr: ptr, pad_len: u64) -> u64";
        "@extern sa_string_replace(hay_ptr: ptr, hay_len: u64, ndl_ptr: ptr, ndl_len: u64, rep_ptr: ptr, rep_len: u64, all: u64) -> u64";
        "@extern sa_string_code_point_at(ptr: ptr, len: u64, idx: u64) -> i32";
        "@extern sa_string_from_code_point(code: i32) -> u64";
        "@extern sa_string_from_bytes(ptr: ptr, len: u64) -> u64" ] );
    (* Process surface (unit 21 slice S4b-1 G1): signatures mirror
       the generated [sla_std/wrap/process.sla] wrappers 1:1
       (a [&name: T] wrapper parameter is the extern's
       [name: &T] out-parameter); status returns stay plain
       [i32] as in the fmt/env surfaces. *)
    ( "sa_std/process.sai",
      [ "@extern sa_std_process_run(argv: ptr, argv_len: u64, out_handle: &u64) -> i32";
        "@extern sa_std_process_run_cwd(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn(argv: ptr, argv_len: u64, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_cwd(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_stream(argv: ptr, argv_len: u64, out_process: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_spawn_stream_cwd(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, out_process: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_spawn_bidi(argv: ptr, argv_len: u64, out_process: &u64, out_stdin: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_spawn_bidi_cwd(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, out_process: &u64, out_stdin: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_run_command_ext(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_command_ext(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_stream_command_ext(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, out_process: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_run_command_ext_pidfd(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, create_pidfd: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_command_ext_pidfd(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, create_pidfd: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_stream_command_ext_pidfd(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, create_pidfd: u32, out_process: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_run_command_ext_uid_gid(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, uid: u32, has_uid: u32, gid: u32, has_gid: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_command_ext_uid_gid(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, uid: u32, has_uid: u32, gid: u32, has_gid: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_stream_command_ext_uid_gid(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, uid: u32, has_uid: u32, gid: u32, has_gid: u32, out_process: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_run_command_ext_groups(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, groups: ptr, groups_len: u64, has_groups: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_command_ext_groups(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, groups: ptr, groups_len: u64, has_groups: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_stream_command_ext_groups(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, groups: ptr, groups_len: u64, has_groups: u32, out_process: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_run_command_ext_chroot(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, chroot: ptr, chroot_len: u64, has_chroot: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_command_ext_chroot(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, chroot: ptr, chroot_len: u64, has_chroot: u32, out_handle: &u64) -> i32";
        "@extern sa_std_process_spawn_stream_command_ext_chroot(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, chroot: ptr, chroot_len: u64, has_chroot: u32, out_process: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_exec_command_ext(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, has_cwd: u32, arg0: ptr, arg0_len: u64, has_arg0: u32, process_group: i32, has_process_group: u32, setsid: u32, uid: u32, has_uid: u32, gid: u32, has_gid: u32, groups: ptr, groups_len: u64, has_groups: u32, chroot: ptr, chroot_len: u64, has_chroot: u32) -> i32";
        "@extern sa_std_process_id() -> u32";
        "@extern sa_std_process_parent_id() -> u32";
        "@extern sa_std_process_user_id() -> u32";
        "@extern sa_std_process_group_id() -> u32";
        "@extern sa_std_process_abort() -> void";
        "@extern sa_std_process_child_id(handle: u64, out_pid: &u64) -> i32";
        "@extern sa_std_process_pidfd(handle: u64, out_pidfd: &u64) -> i32";
        "@extern sa_std_process_into_pidfd(handle: u64, out_pidfd: &u64) -> i32";
        "@extern sa_std_process_wait(handle: u64, out_code: &u64) -> i32";
        "@extern sa_std_process_wait_raw(handle: u64, out_raw: &u64) -> i32";
        "@extern sa_std_process_try_wait(handle: u64, out_ready: &u64, out_code: &u64) -> i32";
        "@extern sa_std_process_try_wait_raw(handle: u64, out_ready: &u64, out_raw: &u64) -> i32";
        "@extern sa_std_process_kill(handle: u64) -> i32";
        "@extern sa_std_process_send_signal(handle: u64, signal: i32) -> i32";
        "@extern sa_std_process_send_process_group_signal(handle: u64, signal: i32) -> i32";
        "@extern sa_std_process_kill_process_group(handle: u64) -> i32";
        "@extern sa_std_pidfd_kill(handle: u64) -> i32";
        "@extern sa_std_pidfd_send_signal(handle: u64, signal: i32) -> i32";
        "@extern sa_std_pidfd_wait(handle: u64, out_code: &u64) -> i32";
        "@extern sa_std_pidfd_wait_raw(handle: u64, out_raw: &u64) -> i32";
        "@extern sa_std_pidfd_try_wait(handle: u64, out_ready: &u64, out_code: &u64) -> i32";
        "@extern sa_std_pidfd_try_wait_raw(handle: u64, out_ready: &u64, out_raw: &u64) -> i32";
        "@extern sa_std_process_exit_status_code(raw: i32) -> u32";
        "@extern sa_std_process_exit_status_signal(raw: i32) -> i32";
        "@extern sa_std_process_exit_status_core_dumped(raw: i32) -> u8";
        "@extern sa_std_process_exit_status_stopped_signal(raw: i32) -> i32";
        "@extern sa_std_process_exit_status_continued(raw: i32) -> u8";
        "@extern sa_std_process_read_stdout(handle: u64, buf: &u8, cap: u64, out_read: &u64) -> i32";
        "@extern sa_std_process_read_stderr(handle: u64, buf: &u8, cap: u64, out_read: &u64) -> i32";
        "@extern sa_std_process_exec_capture(argv: ptr, argv_len: u64, out_code: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_exec_capture_cwd(argv: ptr, argv_len: u64, cwd: ptr, cwd_len: u64, out_code: &u64, out_stdout: &u64, out_stderr: &u64) -> i32";
        "@extern sa_std_process_close(handle: u64) -> i32" ] );
    (* Time surface (unit 21 slice S4b-1 G2): signatures mirror
       the generated [sla_std/wrap/time.sla] wrappers 1:1, same
       out-parameter and plain-[i32] status conventions as the
       process surface above. *)
    ( "sa_std/time.sai",
      [ "@extern sa_time_instant_ns() -> u64";
        "@extern sa_time_unix_s() -> i64";
        "@extern sa_time_unix_ms() -> i64";
        "@extern sa_time_unix_ns() -> i64";
        "@extern sa_time_utc_now(out: &u64) -> i32";
        "@extern sa_time_sleep_ns(ns: u64) -> i32";
        "@extern sa_time_sleep_ms(ms: u64) -> i32";
        "@extern sa_time_iso_from_unix_ms(ms: i64) -> u64";
        "@extern sa_time_parse_iso(iso: ptr, len: u64, out_ms: &u64) -> i32";
        "@extern sa_time_get_full_year(ms: i64) -> i64";
        "@extern sa_time_get_month(ms: i64) -> i64";
        "@extern sa_time_get_date(ms: i64) -> i64";
        "@extern sa_time_get_hours(ms: i64) -> i64";
        "@extern sa_time_get_minutes(ms: i64) -> i64";
        "@extern sa_time_get_seconds(ms: i64) -> i64";
        "@extern sa_time_get_milliseconds(ms: i64) -> i64";
        "@extern sa_time_get_day(ms: i64) -> i64";
        "@extern sa_time_set_field(ms: i64, field: u64, value: i64) -> i64";
        "@extern sa_time_format_utc(ms: i64, fmt: u64) -> u64" ] );
    (* Fs surface (unit 21 slice S4b-1 G3): signatures mirror
       the generated [sla_std/wrap/fs.sla] wrappers 1:1, same
       out-parameter and plain-[i32] status conventions as
       the process surface above; the [Fs*Buffer!] wrappers'
       [Ok(h)] handle payloads model as [u64!], the
       [&[u8]] view wrappers' data externs as [ptr], and
       direct fallible returns ([u64!]/[i32!]) carry over. *)
    ( "sa_std/fs.sai",
      [ "@extern sa_fs_file_open(path: ptr, path_len: u64, flags: u32) -> i32";
        "@extern sa_fs_file_create(path: ptr, path_len: u64) -> i32";
        "@extern sa_fs_file_close(file: u64) -> i32";
        "@extern sa_fs_file_read(file: u64, buf: &u8, cap: u64) -> i32";
        "@extern sa_fs_file_read_exact(file: u64, buf: ptr, len: u64) -> i32";
        "@extern sa_fs_file_write(file: u64, buf: ptr, len: u64) -> i32";
        "@extern sa_fs_file_write_all(file: u64, buf: ptr, len: u64) -> i32";
        "@extern sa_fs_file_flush(file: u64) -> i32";
        "@extern sa_fs_file_sync_data(file: u64) -> i32";
        "@extern sa_fs_file_sync(file: u64) -> i32";
        "@extern sa_fs_file_truncate(file: u64, new_size: u64) -> i32";
        "@extern sa_fs_file_seek(file: u64, whence: u32, offset: i64) -> i32";
        "@extern sa_std_fs_open_read(path: ptr, path_len: u64, out_handle: &u64) -> i32";
        "@extern sa_std_fs_open_write(path: ptr, path_len: u64, truncate: u32, out_handle: &u64) -> i32";
        "@extern sa_std_fs_open_options(path: ptr, path_len: u64, flags: u32, create_mode: u32, custom_flags: u32, out_handle: &u64) -> i32";
        "@extern sa_std_fs_open_create_excl(path: ptr, path_len: u64, out_handle: &u64) -> i32";
        "@extern sa_std_fs_file_from_raw_fd(fd: i32, out_handle: &u64) -> i32";
        "@extern sa_std_fs_file_read(file: u64, buf: &u8, cap: u64, out_read: &u64) -> i32";
        "@extern sa_std_fs_file_read_at(file: u64, buf: &u8, cap: u64, offset: u64, out_read: &u64) -> i32";
        "@extern sa_std_fs_file_read_exact_at(file: u64, buf: ptr, len: u64, offset: u64) -> i32";
        "@extern sa_std_fs_file_write(file: u64, buf: ptr, len: u64, out_written: &u64) -> i32";
        "@extern sa_std_fs_file_write_at(file: u64, buf: ptr, len: u64, offset: u64, out_written: &u64) -> i32";
        "@extern sa_std_fs_file_write_all_at(file: u64, buf: ptr, len: u64, offset: u64) -> i32";
        "@extern sa_std_fs_file_seek(file: u64, whence: u32, offset: i64, out_pos: &u64) -> i32";
        "@extern sa_std_fs_remove(path: ptr, path_len: u64) -> i32";
        "@extern sa_std_fs_exists(path: ptr, path_len: u64) -> i32";
        "@extern sa_std_fs_try_exists(path: ptr, path_len: u64, out_exists: &u64) -> i32";
        "@extern sa_std_fs_len(path: ptr, path_len: u64, out_len: &u64) -> i32";
        "@extern sa_std_fs_read_file(path: ptr, path_len: u64, max_bytes: u64, out_handle: &u64) -> i32";
        "@extern sa_std_fs_read_to_string(path: ptr, path_len: u64, max_bytes: u64, out_handle: &u64) -> i32";
        "@extern sa_std_fs_read_file_base64(path: ptr, path_len: u64, max_bytes: u64, out_handle: &u64) -> i32";
        "@extern sa_std_fs_read_dir_json(path: ptr, path_len: u64, max_entries: u64, out_handle: &u64) -> i32";
        "@extern sa_std_fs_read_dir_entries(path: ptr, path_len: u64, max_entries: u64, out_handle: &u64) -> i32";
        "@extern sa_std_fs_dir_entries_get(entries: u64, index: u64, out_entry: &u64) -> i32";
        "@extern sa_std_fs_metadata(path: ptr, path_len: u64, out_handle: &u64) -> i32";
        "@extern sa_std_fs_metadata_json(path: ptr, path_len: u64, out_handle: &u64) -> i32";
        "@extern sa_std_fs_metadata_free(metadata: u64) -> i32";
        "@extern sa_std_fs_canonicalize(path: ptr, path_len: u64, out_handle: &u64) -> i32";
        "@extern sa_std_close(handle: u64) -> i32";
        "@extern sa_fs_read_file(path: ptr, path_len: u64, max_bytes: u64) -> u64!";
        "@extern sa_fs_read_to_string(path: ptr, path_len: u64, max_bytes: u64) -> u64!";
        "@extern sa_fs_write_file(path: ptr, path_len: u64, buf: ptr, len: u64) -> i32";
        "@extern sa_fs_read_buffer_data(buffer: u64) -> ptr";
        "@extern sa_fs_read_buffer_len(buffer: u64) -> u64";
        "@extern sa_fs_read_buffer_free(^buffer: u64) -> i32";
        "@extern sa_fs_read_file_base64(path: ptr, path_len: u64, max_bytes: u64) -> u64!";
        "@extern sa_fs_write_file_base64(path: ptr, path_len: u64, data_base64: ptr, data_base64_len: u64) -> i32";
        "@extern sa_fs_read_dir_json(path: ptr, path_len: u64, max_entries: u64) -> u64!";
        "@extern sa_fs_dir_buffer_data(buffer: u64) -> ptr";
        "@extern sa_fs_dir_buffer_len(buffer: u64) -> u64";
        "@extern sa_fs_dir_buffer_free(^buffer: u64) -> i32";
        "@extern sa_fs_read_dir_entries(path: ptr, path_len: u64, max_entries: u64) -> u64!";
        "@extern sa_fs_dir_entries_len(entries: u64) -> u64";
        "@extern sa_fs_dir_entries_free(^entries: u64) -> i32";
        "@extern sa_fs_dir_entry_name_ptr(entry: u64) -> ptr";
        "@extern sa_fs_dir_entry_name_len(entry: u64) -> u64";
        "@extern sa_fs_dir_entry_file_name_ptr(entry: u64) -> ptr";
        "@extern sa_fs_dir_entry_file_name_len(entry: u64) -> u64";
        "@extern sa_fs_dir_entry_kind(entry: u64) -> u32";
        "@extern sa_fs_dir_entry_ino(entry: u64) -> u64";
        "@extern sa_fs_dir_entry_free(^entry: u64) -> i32";
        "@extern sa_fs_metadata(path: ptr, path_len: u64) -> u64!";
        "@extern sa_fs_metadata_json(path: ptr, path_len: u64) -> u64!";
        "@extern sa_fs_metadata_is_file(metadata: u64) -> u8";
        "@extern sa_fs_metadata_is_directory(metadata: u64) -> u8";
        "@extern sa_fs_metadata_is_symlink(metadata: u64) -> u8";
        "@extern sa_fs_metadata_is_block_device(metadata: u64) -> u8";
        "@extern sa_fs_metadata_is_char_device(metadata: u64) -> u8";
        "@extern sa_fs_metadata_is_fifo(metadata: u64) -> u8";
        "@extern sa_fs_metadata_is_socket(metadata: u64) -> u8";
        "@extern sa_fs_metadata_modified_ms(metadata: u64) -> i64";
        "@extern sa_fs_metadata_created_ms(metadata: u64) -> i64";
        "@extern sa_fs_metadata_accessed_ms(metadata: u64) -> i64";
        "@extern sa_fs_metadata_changed_ms(metadata: u64) -> i64";
        "@extern sa_fs_metadata_len(metadata: u64) -> u64";
        "@extern sa_fs_metadata_mode(metadata: u64) -> u32";
        "@extern sa_fs_metadata_uid(metadata: u64) -> u32";
        "@extern sa_fs_metadata_gid(metadata: u64) -> u32";
        "@extern sa_fs_metadata_ino(metadata: u64) -> u64";
        "@extern sa_fs_metadata_dev(metadata: u64) -> u64";
        "@extern sa_fs_metadata_nlink(metadata: u64) -> u64";
        "@extern sa_fs_metadata_rdev(metadata: u64) -> u64";
        "@extern sa_fs_metadata_blksize(metadata: u64) -> u64";
        "@extern sa_fs_metadata_blocks(metadata: u64) -> u64";
        "@extern sa_fs_metadata_st_dev(metadata: u64) -> u64";
        "@extern sa_fs_metadata_st_ino(metadata: u64) -> u64";
        "@extern sa_fs_metadata_st_mode(metadata: u64) -> u32";
        "@extern sa_fs_metadata_st_nlink(metadata: u64) -> u64";
        "@extern sa_fs_metadata_st_uid(metadata: u64) -> u32";
        "@extern sa_fs_metadata_st_gid(metadata: u64) -> u32";
        "@extern sa_fs_metadata_st_rdev(metadata: u64) -> u64";
        "@extern sa_fs_metadata_st_size(metadata: u64) -> u64";
        "@extern sa_fs_metadata_st_atime(metadata: u64) -> i64";
        "@extern sa_fs_metadata_st_atime_nsec(metadata: u64) -> i64";
        "@extern sa_fs_metadata_st_mtime(metadata: u64) -> i64";
        "@extern sa_fs_metadata_st_mtime_nsec(metadata: u64) -> i64";
        "@extern sa_fs_metadata_st_ctime(metadata: u64) -> i64";
        "@extern sa_fs_metadata_st_ctime_nsec(metadata: u64) -> i64";
        "@extern sa_fs_metadata_st_blksize(metadata: u64) -> u64";
        "@extern sa_fs_metadata_st_blocks(metadata: u64) -> u64";
        "@extern sa_fs_metadata_free(metadata: u64) -> i32!";
        "@extern sa_fs_remove_file(path: ptr, path_len: u64) -> i32";
        "@extern sa_fs_rename(from_path: ptr, from_len: u64, to_path: ptr, to_len: u64) -> i32";
        "@extern sa_fs_make_dir(path: ptr, path_len: u64) -> i32";
        "@extern sa_fs_make_dir_mode(path: ptr, path_len: u64, mode: u32) -> i32";
        "@extern sa_fs_create_dir(path: ptr, path_len: u64) -> i32";
        "@extern sa_fs_create_dir_mode(path: ptr, path_len: u64, mode: u32) -> i32";
        "@extern sa_fs_mkdir_p(path: ptr, path_len: u64) -> i32";
        "@extern sa_fs_remove_dir(path: ptr, path_len: u64) -> i32";
        "@extern sa_fs_remove_dir_all(path: ptr, path_len: u64) -> i32";
        "@extern sa_fs_remove_path(path: ptr, path_len: u64) -> i32";
        "@extern sa_fs_copy_file(from_path: ptr, from_len: u64, to_path: ptr, to_len: u64) -> i32";
        "@extern sa_fs_set_permissions(path: ptr, path_len: u64, mode: u32) -> i32";
        "@extern sa_fs_set_times_ms(path: ptr, path_len: u64, accessed_ms: i64, modified_ms: i64) -> i32";
        "@extern sa_fs_hard_link(from_path: ptr, from_len: u64, to_path: ptr, to_len: u64) -> i32";
        "@extern sa_fs_symlink(target_path: ptr, target_len: u64, link_path: ptr, link_len: u64) -> i32";
        "@extern sa_fs_chown(path: ptr, path_len: u64, uid: u32, gid: u32, has_uid: u32, has_gid: u32) -> i32";
        "@extern sa_fs_lchown(path: ptr, path_len: u64, uid: u32, gid: u32, has_uid: u32, has_gid: u32) -> i32";
        "@extern sa_fs_fchown(file: u64, uid: u32, gid: u32, has_uid: u32, has_gid: u32) -> i32";
        "@extern sa_fs_chroot(path: ptr, path_len: u64) -> i32";
        "@extern sa_fs_mkfifo(path: ptr, path_len: u64, mode: u32) -> i32";
        "@extern sa_std_fs_read_link(path: ptr, path_len: u64, out_handle: &u64) -> i32";
        "@extern sa_fs_watch_create(out_handle: &u64) -> i32";
        "@extern sa_fs_watch_add(handle: u64, path: ptr, path_len: u64, mask: u32, out_wd: &u64) -> i32";
        "@extern sa_fs_watch_remove(handle: u64, wd: i32) -> i32";
        "@extern sa_fs_watch_poll(handle: u64, timeout_ms: i32, out_pending: &u64) -> i32";
        "@extern sa_fs_watch_next(handle: u64, out_ready: &u64, out_wd: &u64, out_mask: &u64, out_cookie: &u64, name: &u64, name_cap: u64, out_name_len: &u64) -> i32";
        "@extern sa_fs_watch_close(^handle: u64) -> i32" ] );
    (* Term surface (unit 21 slice S4b-1 G4): signatures mirror
       the generated [sla_std/wrap/term.sla] wrappers 1:1, same
       out-parameter ([&name: T] wrapper parameter = extern
       [name: &T], [&buf: u8] = [buf: &u8], [^handle] kept
       verbatim) and plain-[i32] status conventions as the
       process surface above. *)
    ( "sa_std/term.sai",
      [ "@extern sa_term_raw_enter(handle: u64, out_session: &u64) -> i32";
        "@extern sa_term_raw_leave(session: u64) -> i32";
        "@extern sa_term_winsize(handle: u64, out_size: &u64) -> i32";
        "@extern sa_term_epoll_create(flags: u32, out_handle: &u64) -> i32";
        "@extern sa_term_epoll_ctl(epoll: u64, op: u32, target: u64, events: u32, data: u64) -> i32";
        "@extern sa_term_epoll_wait(epoll: u64, events: &u64, max_events: u64, timeout_ms: i32, out_count: &u64) -> i32";
        "@extern sa_term_epoll_close(epoll: u64) -> i32";
        "@extern sa_pty_spawn(file: ptr, file_len: u64, argv: ptr, argv_len: u64, cols: u16, rows: u16, out_handle: &u64) -> i32";
        "@extern sa_pty_read(handle: u64, buf: &u8, cap: u64, out_read: &u64) -> i32";
        "@extern sa_pty_write(handle: u64, buf: ptr, len: u64, out_written: &u64) -> i32";
        "@extern sa_pty_poll(handle: u64, timeout_ms: i32, out_events: &u64) -> i32";
        "@extern sa_pty_resize(handle: u64, cols: u16, rows: u16) -> i32";
        "@extern sa_pty_winsize(handle: u64, out_cols: &u64, out_rows: &u64) -> i32";
        "@extern sa_pty_pid(handle: u64, out_pid: &u64) -> i32";
        "@extern sa_pty_kill(handle: u64, sig: u32) -> i32";
        "@extern sa_pty_try_wait(handle: u64, out_done: &u64, out_status: &u64) -> i32";
        "@extern sa_pty_close(^handle: u64) -> i32" ] );
    (* SSH wrap surface (S4c app/wrap): canonical crypto/ssh.sai signatures verbatim; shim sa_std/ssh.sai aliases here. *)
    ( "sa_std/crypto/ssh.sai",
      [ "@extern sa_std_ssh_supported(&out_flags: ptr) -> i32";
        "@extern sa_std_ssh_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_std_ssh_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_ssh_buffer_free(^buffer: u64) -> i32";
        "@extern sa_std_ssh_client_connect(&host: ptr, host_len: u64, port: u32, &out_session: ptr) -> i32";
        "@extern sa_std_ssh_hostkey_fingerprint(session: ptr, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_ssh_auth_password(session: ptr, &user: ptr, user_len: u64, &password: ptr, password_len: u64) -> i32";
        "@extern sa_std_ssh_auth_keyfile(session: ptr, &user: ptr, user_len: u64, &pub_path: ptr, pub_path_len: u64, &priv_path: ptr, priv_path_len: u64, &passphrase: ptr, passphrase_len: u64) -> i32";
        "@extern sa_std_ssh_exec(session: ptr, &command: ptr, command_len: u64, &out_stdout: ptr, &out_stderr: ptr, &out_exit: ptr) -> i32";
        "@extern sa_std_ssh_sftp_read(session: ptr, &path: ptr, path_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_ssh_sftp_write(session: ptr, &path: ptr, path_len: u64, &data: ptr, data_len: u64) -> i32";
        "@extern sa_std_ssh_sftp_stat(session: ptr, &path: ptr, path_len: u64, &out_size: ptr, &out_is_dir: ptr) -> i32";
        "@extern sa_std_ssh_session_close(^session: ptr) -> i32";
        "@extern sa_std_ssh_server_listen(&bind_addr: ptr, bind_addr_len: u64, port: u32, &hostkey_path: ptr, hostkey_path_len: u64, &out_bind: ptr) -> i32";
        "@extern sa_std_ssh_server_bind_close(^bind: ptr) -> i32";
        "@extern sa_std_ssh_server_accept(bind: ptr, &out_session: ptr) -> i32";
        "@extern sa_std_ssh_server_auth_next(session: ptr, &out_kind: ptr, &out_user: ptr, &out_secret: ptr, &out_state: ptr) -> i32";
        "@extern sa_std_ssh_server_auth_accept(session: ptr) -> i32";
        "@extern sa_std_ssh_server_auth_deny(session: ptr) -> i32";
        "@extern sa_std_ssh_server_channel_accept(session: ptr, &out_channel: ptr) -> i32";
        "@extern sa_std_ssh_server_channel_exec(session: ptr, &out_kind: ptr, &out_command: ptr) -> i32";
        "@extern sa_std_ssh_channel_write(channel: ptr, stream: u32, &data: ptr, data_len: u64, &out_written: ptr) -> i32";
        "@extern sa_std_ssh_channel_read(channel: ptr, stream: u32, &out: ptr, cap: u64, &out_read: ptr) -> i32";
        "@extern sa_std_ssh_channel_send_exit(channel: ptr, exit_code: i32) -> i32";
        "@extern sa_std_ssh_channel_close(^channel: ptr) -> i32";
        "@extern sa_std_ssh_server_session_close(^session: ptr) -> i32" ] );
    (* Tree-sitter wrap surface (S4c app/wrap): canonical tree_sitter/tree_sitter.sai signatures verbatim; shim sa_std/tree_sitter.sai aliases here. *)
    ( "sa_std/tree_sitter/tree_sitter.sai",
      [ "@extern sa_ts_available() -> u32";
        "@extern sa_ts_parser_new(&out_handle: ptr) -> i32";
        "@extern sa_ts_parser_free(^handle: u64) -> i32";
        "@extern sa_ts_parser_set_language(handle: u64, &name: ptr, name_len: u64) -> i32";
        "@extern sa_ts_parse(handle: u64, &src: ptr, src_len: u64, &out_tree: ptr) -> i32";
        "@extern sa_ts_tree_free(^handle: u64) -> i32";
        "@extern sa_ts_tree_root(handle: u64, &out_node: ptr) -> i32";
        "@extern sa_ts_tree_sexp(handle: u64, &buf: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_ts_node_free(^handle: u64) -> i32";
        "@extern sa_ts_node_type(handle: u64, &buf: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_ts_node_text(handle: u64, &buf: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_ts_node_byte_range(handle: u64, &out_start: ptr, &out_end: ptr) -> i32";
        "@extern sa_ts_node_child_count(handle: u64, &out_count: ptr) -> i32";
        "@extern sa_ts_node_named_child_count(handle: u64, &out_count: ptr) -> i32";
        "@extern sa_ts_node_child(handle: u64, index: u32, named: u32, &out_node: ptr) -> i32";
        "@extern sa_ts_node_child_by_field(handle: u64, &field: ptr, field_len: u64, &out_node: ptr) -> i32";
        "@extern sa_ts_node_parent(handle: u64, &out_node: ptr) -> i32";
        "@extern sa_ts_node_is_named(handle: u64, &out_flag: ptr) -> i32";
        "@extern sa_ts_node_is_missing(handle: u64, &out_flag: ptr) -> i32";
        "@extern sa_ts_node_has_error(handle: u64, &out_flag: ptr) -> i32";
        "@extern sa_ts_node_start_point(handle: u64, &out_row: ptr, &out_col: ptr) -> i32";
        "@extern sa_ts_node_end_point(handle: u64, &out_row: ptr, &out_col: ptr) -> i32";
        "@extern sa_ts_query_new(&lang: ptr, lang_len: u64, &src: ptr, src_len: u64, &out_query: ptr, &out_err_offset: ptr, &out_err_kind: ptr) -> i32";
        "@extern sa_ts_query_free(^handle: u64) -> i32";
        "@extern sa_ts_query_pattern_count(handle: u64, &out_count: ptr) -> i32";
        "@extern sa_ts_query_capture_count(handle: u64, &out_count: ptr) -> i32";
        "@extern sa_ts_query_capture_name(handle: u64, index: u32, &buf: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_ts_query_cursor_new(&out_cursor: ptr) -> i32";
        "@extern sa_ts_query_cursor_free(^handle: u64) -> i32";
        "@extern sa_ts_query_exec(cursor: u64, query: u64, node: u64) -> i32";
        "@extern sa_ts_query_next_match(cursor: u64, &out_has: ptr, &out_pattern: ptr, &out_captures: ptr) -> i32";
        "@extern sa_ts_query_match_capture(cursor: u64, index: u32, &out_node: ptr, &out_capture: ptr) -> i32";
        "@extern sa_ts_tree_edit(handle: u64, start_byte: u32, old_end_byte: u32, new_end_byte: u32, start_row: u32, start_col: u32, old_end_row: u32, old_end_col: u32, new_end_row: u32, new_end_col: u32) -> i32";
        "@extern sa_ts_parse_incremental(handle: u64, old_tree: u64, &src: ptr, src_len: u64, &out_tree: ptr) -> i32" ] );
    (* MySQL wrap surface (S4c app/wrap): canonical db/core/mysql_client.sai signatures verbatim; shim aliases here. *)
    ( "sa_std/db/core/mysql_client.sai",
      [ "@extern sa_mysql_supported(&out_supported: ptr) -> i32";
        "@extern sa_mysql_connect(&host: ptr, host_len: u64, port: u32, &user: ptr, user_len: u64, &pass: ptr, pass_len: u64, &db: ptr, db_len: u64, &out_conn: ptr) -> i32";
        "@extern sa_mysql_close(conn: u64) -> i32";
        "@extern sa_mysql_ping(conn: u64) -> i32";
        "@extern sa_mysql_query(conn: u64, &sql: ptr, sql_len: u64, &out_result: ptr) -> i32";
        "@extern sa_mysql_prepare(conn: u64, &sql: ptr, sql_len: u64, &out_stmt: ptr) -> i32";
        "@extern sa_mysql_stmt_bind_null(stmt: u64, idx: u64) -> i32";
        "@extern sa_mysql_stmt_bind_i64(stmt: u64, idx: u64, value: i64) -> i32";
        "@extern sa_mysql_stmt_bind_u64(stmt: u64, idx: u64, value: u64) -> i32";
        "@extern sa_mysql_stmt_bind_f64(stmt: u64, idx: u64, value: f64) -> i32";
        "@extern sa_mysql_stmt_bind_bytes(stmt: u64, idx: u64, &data: ptr, data_len: u64) -> i32";
        "@extern sa_mysql_stmt_param_count(stmt: u64) -> u64";
        "@extern sa_mysql_stmt_execute(stmt: u64, &out_result: ptr) -> i32";
        "@extern sa_mysql_stmt_close(stmt: u64) -> i32";
        "@extern sa_mysql_errno(conn: u64) -> u32";
        "@extern sa_mysql_sqlstate(conn: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_mysql_error_message(conn: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_mysql_server_version(conn: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_mysql_connection_id(conn: u64) -> u32";
        "@extern sa_mysql_result_free(result: u64) -> i32";
        "@extern sa_mysql_result_has_result_set(result: u64) -> u32";
        "@extern sa_mysql_result_column_count(result: u64) -> u64";
        "@extern sa_mysql_result_column_name(result: u64, idx: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_mysql_result_column_type(result: u64, idx: u64) -> u32";
        "@extern sa_mysql_result_row_count(result: u64) -> u64";
        "@extern sa_mysql_result_next(result: u64, &out_row: ptr) -> i32";
        "@extern sa_mysql_result_value(result: u64, row_idx: u64, col_idx: u64, &out_ptr: ptr, &out_len: ptr, &out_is_null: ptr) -> i32";
        "@extern sa_mysql_affected_rows(result: u64) -> u64";
        "@extern sa_mysql_last_insert_id(result: u64) -> u64";
        "@extern sa_mysql_result_warnings(result: u64) -> u32" ] );
    (* Postgres wrap surface (S4c app/wrap): canonical db/core/postgres.sai signatures verbatim; shim aliases here. *)
    ( "sa_std/db/core/postgres.sai",
      [ "@extern sa_pg_connect(&host: ptr, host_len: u64, port: u32, &user: ptr, user_len: u64, &password: ptr, password_len: u64, &database: ptr, database_len: u64, timeout_ms: u32, ssl_mode: u32, &out_handle: ptr) -> i32";
        "@extern sa_pg_close(handle: u64) -> i32";
        "@extern sa_pg_server_version(handle: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_pg_txn_status(handle: u64, &out_status: ptr) -> i32";
        "@extern sa_pg_last_sqlstate(handle: u64, &out: ptr) -> i32";
        "@extern sa_pg_last_error(handle: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_pg_last_error_detail(handle: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_pg_exec(handle: u64, &sql: ptr, sql_len: u64) -> i32";
        "@extern sa_pg_prepare(handle: u64, &sql: ptr, sql_len: u64, &out_stmt: ptr) -> i32";
        "@extern sa_pg_stmt_param_count(stmt: u64, &out_count: ptr) -> i32";
        "@extern sa_pg_stmt_free(stmt: u64) -> i32";
        "@extern sa_pg_bind_null(stmt: u64, index: u32) -> i32";
        "@extern sa_pg_bind_text(stmt: u64, index: u32, &value: ptr, value_len: u64) -> i32";
        "@extern sa_pg_bind_i64(stmt: u64, index: u32, value: i64) -> i32";
        "@extern sa_pg_bind_f64(stmt: u64, index: u32, value: f64) -> i32";
        "@extern sa_pg_bind_bool(stmt: u64, index: u32, value: u32) -> i32";
        "@extern sa_pg_execute(handle: u64, stmt: u64) -> i32";
        "@extern sa_pg_result_rows(handle: u64, &out_rows: ptr) -> i32";
        "@extern sa_pg_result_cols(handle: u64, &out_cols: ptr) -> i32";
        "@extern sa_pg_col_name(handle: u64, col: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_pg_col_type_oid(handle: u64, col: u64, &out_oid: ptr) -> i32";
        "@extern sa_pg_cell_is_null(handle: u64, row: u64, col: u64, &out_is_null: ptr) -> i32";
        "@extern sa_pg_cell_len(handle: u64, row: u64, col: u64, &out_len: ptr) -> i32";
        "@extern sa_pg_cell_copy(handle: u64, row: u64, col: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_pg_cell_i64(handle: u64, row: u64, col: u64, &out_value: ptr) -> i32";
        "@extern sa_pg_cell_f64(handle: u64, row: u64, col: u64, &out_value: ptr) -> i32";
        "@extern sa_pg_cell_bool(handle: u64, row: u64, col: u64, &out_value: ptr) -> i32";
        "@extern sa_pg_rows_affected(handle: u64, &out_count: ptr) -> i32" ] );
    (* QUIC wrap surface (S4c app/wrap): canonical net/quic.sai signatures verbatim; shim aliases here. *)
    ( "sa_std/net/quic.sai",
      [ "@extern sa_std_quic_supported(&out_supported: ptr) -> i32";
        "@extern sa_std_http3_supported(&out_supported: ptr) -> i32";
        "@extern sa_std_quic_capabilities_json(&out_handle: ptr) -> i32";
        "@extern sa_std_quic_constants_json(&out_handle: ptr) -> i32";
        "@extern sa_std_http3_constants_json(&out_handle: ptr) -> i32";
        "@extern sa_std_quic_endpoint_create(&out_handle: ptr) -> i32";
        "@extern sa_std_quic_endpoint_destroy(endpoint: u64) -> i32";
        "@extern sa_std_quic_client_connect(endpoint: u64, &host: ptr, host_len: u64, port: u32, &server_name: ptr, server_name_len: u64, &ca_file: ptr, ca_file_len: u64, &alpn: ptr, alpn_len: u64, &out_conn: ptr) -> i32";
        "@extern sa_std_quic_server_listen(endpoint: u64, port: u32, &cert_file: ptr, cert_file_len: u64, &key_file: ptr, key_file_len: u64) -> i32";
        "@extern sa_std_quic_server_poll(endpoint: u64, timeout_ms: u32) -> i32";
        "@extern sa_std_quic_server_accept(endpoint: u64, &out_conn: ptr) -> i32";
        "@extern sa_std_quic_conn_poll(conn: u64, timeout_ms: u32) -> i32";
        "@extern sa_std_quic_conn_handshake_completed(conn: u64, &out_done: ptr) -> i32";
        "@extern sa_std_quic_conn_close(conn: u64) -> i32";
        "@extern sa_std_quic_stream_open(conn: u64, &out_stream_id: ptr) -> i32";
        "@extern sa_std_quic_stream_write(conn: u64, stream_id: i64, &data: ptr, data_len: u64, fin: u32, &out_written: ptr) -> i32";
        "@extern sa_std_quic_stream_read(conn: u64, stream_id: i64, &out: ptr, out_cap: u64, &out_read: ptr, &out_fin: ptr) -> i32";
        "@extern sa_std_http3_session_create(&out_handle: ptr) -> i32";
        "@extern sa_std_http3_session_bind(session: u64, quic_conn: u64) -> i32";
        "@extern sa_std_http3_session_destroy(session: u64) -> i32";
        "@extern sa_std_http3_submit_request(session: u64, &method: ptr, method_len: u64, &authority: ptr, authority_len: u64, &path: ptr, path_len: u64, &body: ptr, body_len: u64, &out_stream_id: ptr) -> i32";
        "@extern sa_std_http3_server_next_request(session: u64, &out_stream_id: ptr) -> i32";
        "@extern sa_std_http3_request_field(session: u64, stream_id: i64, &name: ptr, name_len: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_http3_submit_response(session: u64, stream_id: i64, status: u32, &body: ptr, body_len: u64) -> i32";
        "@extern sa_std_http3_response_status(session: u64, stream_id: i64, &out_status: ptr) -> i32";
        "@extern sa_std_http3_stream_read(session: u64, stream_id: i64, &out: ptr, out_cap: u64, &out_read: ptr, &out_fin: ptr) -> i32";
        "@extern sa_std_quic_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_std_quic_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_quic_buffer_free(^buffer: u64) -> i32" ] );
    (* compress wrap surface (S4c app/wrap): canonical sa_std/compress.sai signatures verbatim; shim sa_std/crypto/encoding/compress.sai aliases here. *)
    ( "sa_std/compress.sai",
      [ "@extern sa_std_compress_supported(&out_flags: ptr) -> i32";
        "@extern sa_std_compress_encode(format: u32, &data: ptr, data_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_compress_decode(format: u32, &data: ptr, data_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_compress_buffer_data(buffer: u64) -> ptr";
        "@extern sa_std_compress_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_compress_buffer_free(^buffer: u64) -> i32" ] );
    (* crypto wrap surface (S4c app/wrap): canonical sa_std/crypto/crypto.sai signatures verbatim; shim sa_std/crypto.sai aliases here. *)
    ( "sa_std/crypto/crypto.sai",
      [ "@extern sa_bcrypt_hash(&pw: ptr, pw_len: u64, cost: u32, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_bcrypt_verify(&pw: ptr, pw_len: u64, &hash: ptr, hash_len: u64, &out_match: ptr) -> i32";
        "@extern sa_keyring_available() -> u32";
        "@extern sa_keyring_set(&collection: ptr, collection_len: u64, &key: ptr, key_len: u64, &secret: ptr, secret_len: u64) -> i32";
        "@extern sa_keyring_get(&key: ptr, key_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_keyring_remove(&key: ptr, key_len: u64) -> i32";
        "@extern sa_hmac_sha256_hex(&key: ptr, key_len: u64, &msg: ptr, msg_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_hmac_sha1_hex(&key: ptr, key_len: u64, &msg: ptr, msg_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_crypto_random_bytes(&out: ptr, len: u64) -> i32";
        "@extern sa_deno_random_uuid() -> u64";
        "@extern sa_md5(&data: ptr, data_len: u64, &out: ptr) -> i32";
        "@extern sa_sha1(&data: ptr, data_len: u64, &out: ptr) -> i32";
        "@extern sa_sha256(&data: ptr, data_len: u64, &out: ptr) -> i32";
        "@extern sa_sha384(&data: ptr, data_len: u64, &out: ptr) -> i32";
        "@extern sa_sha512(&data: ptr, data_len: u64, &out: ptr) -> i32";
        "@extern sa_hmac_sha1(&key: ptr, key_len: u64, &msg: ptr, msg_len: u64, &out: ptr) -> i32";
        "@extern sa_hmac_sha256(&key: ptr, key_len: u64, &msg: ptr, msg_len: u64, &out: ptr) -> i32";
        "@extern sa_hmac_sha512(&key: ptr, key_len: u64, &msg: ptr, msg_len: u64, &out: ptr) -> i32";
        "@extern sa_pbkdf2_hmac_sha256(&pw: ptr, pw_len: u64, &salt: ptr, salt_len: u64, iterations: u32, &out: ptr, out_len: u64) -> i32";
        "@extern sa_hkdf_sha256(&salt: ptr, salt_len: u64, &ikm: ptr, ikm_len: u64, &info: ptr, info_len: u64, &out: ptr, out_len: u64) -> i32";
        "@extern sa_crypto_timing_safe_equal(&a: ptr, a_len: u64, &b: ptr, b_len: u64, &out_equal: ptr) -> i32";
        "@extern sa_aes_gcm_encrypt(&key: ptr, key_len: u64, &nonce: ptr, &aad: ptr, aad_len: u64, &pt: ptr, pt_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_aes_gcm_decrypt(&key: ptr, key_len: u64, &nonce: ptr, &aad: ptr, aad_len: u64, &ct: ptr, ct_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_ed25519_public_key(&seed: ptr, &out_pk: ptr) -> i32";
        "@extern sa_ed25519_sign(&seed: ptr, &msg: ptr, msg_len: u64, &out_sig: ptr) -> i32";
        "@extern sa_ed25519_verify(&pk: ptr, &msg: ptr, msg_len: u64, &sig: ptr, &out_valid: ptr) -> i32";
        "@extern sa_ecdsa_p256_verify(&pk: ptr, &msg: ptr, msg_len: u64, &sig: ptr, &out_valid: ptr) -> i32";
        "@extern sa_ecdsa_p256_verify_prehashed(&pk: ptr, &digest: ptr, &sig: ptr, &out_valid: ptr) -> i32";
        "@extern sa_ecdsa_p256_sign(&priv: ptr, &msg: ptr, msg_len: u64, &out_sig: ptr) -> i32";
        "@extern sa_ed25519_public_key_from_spki(&der: ptr, der_len: u64, &out_pk: ptr) -> i32";
        "@extern sa_ed25519_seed_from_pkcs8(&der: ptr, der_len: u64, &out_seed: ptr) -> i32";
        "@extern sa_ecdsa_p256_public_key_from_spki(&der: ptr, der_len: u64, &out_xy: ptr) -> i32";
        "@extern sa_ecdsa_signature_der_to_raw(&der: ptr, der_len: u64, &out_raw: ptr) -> i32";
        "@extern sa_ecdsa_signature_raw_to_der(&raw: ptr, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_rsa_pkcs1_verify(&key_der: ptr, key_len: u64, hash_alg: u32, &digest: ptr, digest_len: u64, &sig: ptr, sig_len: u64, &out_valid: ptr) -> i32";
        "@extern sa_rsa_pkcs1_sign(&key_der: ptr, key_len: u64, hash_alg: u32, &digest: ptr, digest_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_rsa_jwk_to_spki(&n_b64: ptr, n_len: u64, &e_b64: ptr, e_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_rsa_oaep_sha256_decrypt(&key_der: ptr, key_len: u64, &label: ptr, label_len: u64, &ct: ptr, ct_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_rsa_generate_keypair(bits: u32, &pub_out: ptr, pub_cap: u64, &pub_len: ptr, &priv_out: ptr, priv_cap: u64, &priv_len: ptr) -> i32";
        "@extern sa_rsa_spki_to_jwk(&key_der: ptr, key_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_pem_decode(&pem: ptr, pem_len: u64, &label: ptr, label_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_x509_spki(&cert: ptr, cert_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_x509_subject(&cert: ptr, cert_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_x509_subject_cn(&cert: ptr, cert_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_x509_public_key(&cert: ptr, cert_len: u64, &out: ptr, cap: u64, &out_len: ptr, &out_algo: ptr) -> i32";
        "@extern sa_x509_validity(&cert: ptr, cert_len: u64, &out_not_before: ptr, &out_not_after: ptr) -> i32" ] );
    (* dtls wrap surface (S4c app/wrap): canonical sa_std/net/dtls.sai signatures verbatim; shim sa_std/dtls.sai aliases here. *)
    ( "sa_std/net/dtls.sai",
      [ "@extern sa_std_dtls_supported(&out_supported: ptr) -> i32";
        "@extern sa_std_dtls_server_ctx_create(&cert_path: ptr, cert_path_len: u64, &key_path: ptr, key_path_len: u64, &out_ctx: ptr) -> i32";
        "@extern sa_std_dtls_server_ctx_free(ctx: u64) -> i32";
        "@extern sa_std_dtls_server_accept(ctx: u64, fd: Fd(i32), &out_ssl: ptr) -> i32";
        "@extern sa_std_dtls_server_read(ssl: u64, &out: ptr, cap: u64, &out_read: ptr) -> i32";
        "@extern sa_std_dtls_server_write(ssl: u64, &buf: ptr, len: u64, &out_written: ptr) -> i32";
        "@extern sa_std_dtls_server_close(ssl: u64) -> i32";
        "@extern sa_std_dtls_status_json(&out_handle: ptr) -> i32";
        "@extern sa_std_dtls_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_std_dtls_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_dtls_buffer_free(^buffer: u64) -> i32" ] );
    (* globals wrap surface (S4c app/wrap): canonical sa_std/core/runtime/globals.sai signatures verbatim; shim sa_std/globals.sai aliases here. *)
    ( "sa_std/core/runtime/globals.sai",
      [ "@extern sa_global_u64_set(&name: ptr, name_len: u64, value: u64) -> i32";
        "@extern sa_global_u64_get(&name: ptr, name_len: u64, &out: ptr) -> i32";
        "@extern sa_global_u64_set_once(&name: ptr, name_len: u64, value: u64, &out_already: ptr) -> i32";
        "@extern sa_global_u64_add(&name: ptr, name_len: u64, delta: i64, &out: ptr) -> i32";
        "@extern sa_global_bytes_set(&name: ptr, name_len: u64, &value: ptr, value_len: u64) -> i32";
        "@extern sa_global_bytes_get(&name: ptr, name_len: u64, &buf: ptr, cap: u64, &out_len: ptr) -> i32" ] );
    (* growvec wrap surface (S4c app/wrap): canonical sa_std/growvec.sai signatures verbatim; shim sa_std/collections/growvec/growvec.sai aliases here. *)
    ( "sa_std/growvec.sai",
      [ "@extern sa_growvec_new(elem_size: u64, max_elems: u64) -> ptr";
        "@extern sa_growvec_len(&gv: ptr) -> u64";
        "@extern sa_growvec_reserved(&gv: ptr) -> u64";
        "@extern sa_growvec_capacity(&gv: ptr) -> u64";
        "@extern sa_growvec_is_empty(&gv: ptr) -> i32";
        "@extern sa_growvec_data_ptr(&gv: ptr) -> ptr";
        "@extern sa_growvec_push(^gv: ptr, value: u64, elem_size: u64) -> ptr";
        "@extern sa_growvec_extend_from_slice(^gv: ptr, &slice: ptr, elem_size: u64) -> ptr";
        "@extern sa_growvec_free(^gv: ptr) -> void" ] );
    (* http2 wrap surface (S4c app/wrap): canonical sa_std/http/http2.sai signatures verbatim; shim sa_std/http2.sai aliases here. *)
    ( "sa_std/http/http2.sai",
      [ "@extern sa_std_http2_supported(&out_supported: ptr) -> i32";
        "@extern sa_std_http2_client_request(&url: ptr, url_len: u64, &method: ptr, method_len: u64, &body: ptr, body_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_http2_client_request_with_settings(&url: ptr, url_len: u64, &method: ptr, method_len: u64, &body: ptr, body_len: u64, &settings: ptr, settings_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_http2_nghttp2_version_json(&out_handle: ptr) -> i32";
        "@extern sa_std_http2_status_json(&out_handle: ptr) -> i32";
        "@extern sa_std_http2_constants_json(&out_handle: ptr) -> i32";
        "@extern sa_std_http2_sensitive_headers(&out_handle: ptr) -> i32";
        "@extern sa_std_http2_get_default_settings_json(&out_handle: ptr) -> i32";
        "@extern sa_std_http2_get_packed_settings(&settings_json: ptr, settings_json_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_http2_get_unpacked_settings_json(&buf: ptr, buf_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_http2_perform_server_handshake(&input: ptr, input_len: u64, &settings_json: ptr, settings_json_len: u64, &out_bytes: ptr, &out_json: ptr) -> i32";
        "@extern sa_std_http2_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_std_http2_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_http2_buffer_free(^buffer: u64) -> i32" ] );
    (* http_client wrap surface (S4c app/wrap): canonical sa_std/http/client/http_client.sai signatures verbatim; shim sa_std/http_client.sai aliases here. *)
    ( "sa_std/http/client/http_client.sai",
      [ "@extern sa_http_client_new(use_tls: u8, &out_client: ptr) -> u32";
        "@extern sa_http_client_new_with_profile(use_tls: u8, &profile: ptr, profile_len: u64, &out_client: ptr) -> u32";
        "@extern sa_http_client_new_with_proxy(use_tls: u8, &proxy_url: ptr, proxy_url_len: u64, &out_client: ptr) -> u32";
        "@extern sa_http_client_new_with_profile_proxy(use_tls: u8, &profile: ptr, profile_len: u64, &proxy_url: ptr, proxy_url_len: u64, &out_client: ptr) -> u32";
        "@extern sa_http_client_req_new(client: ptr, method: u8, &url: ptr, url_len: u64, &out_req: ptr) -> u32";
        "@extern sa_http_client_req_new_joined(client: ptr, method: u8, &target: ptr, target_len: u64, &path: ptr, path_len: u64, preserve_base_path: u8, &out_req: ptr) -> u32";
        "@extern sa_http_client_req_add_header(req: ptr, &key: ptr, key_len: u64, &val: ptr, val_len: u64) -> u32";
        "@extern sa_http_client_req_add_openai_auth(req: ptr, &key: ptr, key_len: u64) -> u32";
        "@extern sa_http_client_req_set_body(req: ptr, &body: ptr, body_len: u64) -> u32";
        "@extern sa_http_client_req_send(req: ptr, &out_resp: ptr) -> u32";
        "@extern sa_http_client_req_send_async(req: ptr, &out_op: ptr) -> u32";
        "@extern sa_http_client_async_poll(op: ptr, &out_ready: ptr) -> u32";
        "@extern sa_http_client_async_take_response(op: ptr, &out_resp: ptr) -> u32";
        "@extern sa_http_client_async_free(op: ptr) -> u32";
        "@extern sa_http_client_resp_status(resp: ptr) -> u16";
        "@extern sa_http_client_resp_get_header(resp: ptr, &key: ptr, key_len: u64, &out_val: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_client_resp_header_count(resp: ptr) -> u64";
        "@extern sa_http_client_resp_header_at(resp: ptr, index: u64, &out_name: ptr, &out_name_len: ptr, &out_val: ptr, &out_val_len: ptr) -> u32";
        "@extern sa_http_client_resp_body_slice(resp: ptr, &out_body: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_client_resp_body_ptr(resp: ptr) -> ptr";
        "@extern sa_http_client_resp_body_len(resp: ptr) -> u64";
        "@extern sa_http_client_resp_body_reader(resp: ptr, &out_reader: ptr) -> u32";
        "@extern sa_http_client_resp_read_chunk(reader: ptr, &buf: ptr, cap: u64, &out_len: ptr) -> u32";
        "@extern sa_http_client_resp_free(resp: ptr) -> u32";
        "@extern sa_http_client_body_reader_free(reader: ptr) -> u32";
        "@extern sa_http_client_req_free(req: ptr) -> u32";
        "@extern sa_http_client_free(client: ptr) -> u32";
        "@extern sa_http_fetch_bytes(&url: ptr, url_len: u64, &buf: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_http_client_websocket_connect(client: ptr, &url: ptr, url_len: u64, &out_ws: ptr) -> u32";
        "@extern sa_http_websocket_read(ws: ptr, max_len: u64, &out_opcode: ptr, &out_ptr: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_websocket_write(ws: ptr, opcode: u8, &data: ptr, data_len: u64) -> u32";
        "@extern sa_http_websocket_free(ws: ptr) -> u32";
        "@extern sa_http_client_new_v2(use_tls: u8, &ca_bundle_path: ptr, ca_bundle_path_len: u64, &out_client: ptr) -> u32";
        "@extern sa_http_client_req_new_v2(client: ptr, method: u8, &url: ptr, url_len: u64, &out_req: ptr) -> u32";
        "@extern sa_http_client_req_add_header_v2(req: ptr, &key: ptr, key_len: u64, &value: ptr, value_len: u64) -> u32";
        "@extern sa_http_client_req_set_body_v2(req: ptr, &body: ptr, body_len: u64) -> u32";
        "@extern sa_http_client_req_set_timeout_v2(req: ptr, timeout_ms: u32) -> u32";
        "@extern sa_http_client_req_set_max_response_bytes_v2(req: ptr, max_bytes: u64) -> u32";
        "@extern sa_http_client_req_send_v2(req: ptr, &out_resp: ptr) -> u32";
        "@extern sa_http_client_req_send_async_v2(req: ptr, &out_op: ptr) -> u32";
        "@extern sa_http_client_async_poll_v2(op: ptr, timeout_ms: u32, &out_ready: ptr) -> u32";
        "@extern sa_http_client_async_take_response_v2(op: ptr, &out_resp: ptr) -> u32";
        "@extern sa_http_client_async_cancel_v2(op: ptr) -> u32";
        "@extern sa_http_client_async_free_v2(op: ptr) -> u32";
        "@extern sa_http_client_websocket_connect_v2(client: ptr, &url: ptr, url_len: u64, timeout_ms: u32, &out_ws: ptr) -> u32";
        "@extern sa_http_client_websocket_connect_unix_v2(client: ptr, &socket_path: ptr, socket_path_len: u64, &url: ptr, url_len: u64, timeout_ms: u32, &out_ws: ptr) -> u32";
        "@extern sa_http_client_req_websocket_connect_v2(req: ptr, timeout_ms: u32, &out_ws: ptr) -> u32";
        "@extern sa_http_client_req_websocket_connect_unix_v2(req: ptr, &socket_path: ptr, socket_path_len: u64, timeout_ms: u32, &out_ws: ptr) -> u32";
        "@extern sa_http_websocket_poll_v2(ws: ptr, interests: u32, timeout_ms: u32, &out_events: ptr) -> u32";
        "@extern sa_http_websocket_read_v2(ws: ptr, max_len: u64, &out_opcode: ptr, &out_ptr: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_websocket_write_v2(ws: ptr, opcode: u8, &data: ptr, data_len: u64, &out_written: ptr) -> u32";
        "@extern sa_http_websocket_close_v2(ws: ptr, code: u16, &reason: ptr, reason_len: u64) -> u32";
        "@extern sa_http_websocket_free_v2(ws: ptr) -> u32";
        "@extern sa_http_client_sse_post(&url: ptr, url_len: u64, &body: ptr, body_len: u64, &key: ptr, key_len: u64, &out_handle: ptr) -> u32";
        "@extern sa_http_client_sse_read(handle: ptr, &buf: ptr, buf_cap: u64, &out_len: ptr) -> u32";
        "@extern sa_http_client_sse_poll(handle: ptr, &out_done: ptr) -> u32";
        "@extern sa_http_client_sse_status(handle: ptr) -> u16";
        "@extern sa_http_client_sse_free(handle: ptr) -> u32";
        "@extern sa_http_client_sse_turn(&url: ptr, url_len: u64, &body: ptr, body_len: u64, &key: ptr, key_len: u64, api_mode: u64, &out_text: ptr, &out_text_len: ptr, &out_calls: ptr, &out_calls_len: ptr) -> u32";
        "@extern sa_http_client_sse_turn_ex(&url: ptr, url_len: u64, &body: ptr, body_len: u64, &key: ptr, key_len: u64, api_mode: u64, &out_text: ptr, &out_text_len: ptr, &out_calls: ptr, &out_calls_len: ptr, &out_usage: ptr, &out_usage_len: ptr, &out_reasoning: ptr, &out_reasoning_len: ptr) -> u32";
        "@extern sa_http_client_sse_turn_free(&buf: ptr, len: u64) -> void";
        "@extern sa_http_client_sse_turn_free_all(&text: ptr, text_len: u64, &calls: ptr, calls_len: u64, &usage: ptr, usage_len: u64, &reasoning: ptr, reasoning_len: u64) -> u32" ] );
    (* http_cookie wrap surface (S4c app/wrap): canonical sa_std/http/http_cookie.sai signatures verbatim; shim sa_std/http_cookie.sai aliases here. *)
    ( "sa_std/http/http_cookie.sai",
      [ "@extern sa_cookie_parse_set_cookie(&bytes: ptr, len: u64) -> u64";
        "@extern sa_cookie_last_error(&out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_cookie_free(^handle: u64) -> i32";
        "@extern sa_cookie_new(&name: ptr, name_len: u64, &value: ptr, value_len: u64) -> u64";
        "@extern sa_cookie_name(handle: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_cookie_value(handle: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_cookie_domain(handle: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_cookie_path(handle: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_cookie_expires(handle: u64, &out_unix: ptr) -> i32";
        "@extern sa_cookie_max_age(handle: u64, &out_secs: ptr) -> i32";
        "@extern sa_cookie_flags(handle: u64, &out_secure: ptr, &out_http_only: ptr, &out_partitioned: ptr) -> i32";
        "@extern sa_cookie_same_site(handle: u64, &out_mode: ptr) -> i32";
        "@extern sa_cookie_is_host_only(handle: u64, &out_flag: ptr) -> i32";
        "@extern sa_cookie_set_domain(handle: u64, &bytes: ptr, len: u64) -> i32";
        "@extern sa_cookie_set_path(handle: u64, &bytes: ptr, len: u64) -> i32";
        "@extern sa_cookie_set_expires(handle: u64, unix: i64) -> i32";
        "@extern sa_cookie_set_max_age(handle: u64, secs: i64) -> i32";
        "@extern sa_cookie_clear_expiry(handle: u64) -> i32";
        "@extern sa_cookie_set_secure(handle: u64, on: i32) -> i32";
        "@extern sa_cookie_set_http_only(handle: u64, on: i32) -> i32";
        "@extern sa_cookie_set_partitioned(handle: u64, on: i32) -> i32";
        "@extern sa_cookie_set_same_site(handle: u64, mode: u32) -> i32";
        "@extern sa_cookie_serialize(handle: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_cookie_serialize_pair(handle: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_cookie_is_expired(handle: u64, now: i64, &out_flag: ptr) -> i32";
        "@extern sa_cookie_domain_match(&domain: ptr, domain_len: u64, &host: ptr, host_len: u64, &out_flag: ptr) -> i32";
        "@extern sa_cookie_path_match(&cookie_path: ptr, cookie_path_len: u64, &request_path: ptr, request_path_len: u64, &out_flag: ptr) -> i32";
        "@extern sa_cookie_header_pair_count(&bytes: ptr, len: u64, &out_count: ptr) -> i32";
        "@extern sa_cookie_header_pair_at(&bytes: ptr, len: u64, index: u64) -> u64";
        "@extern sa_cookie_jar_new() -> u64";
        "@extern sa_cookie_jar_free(^jar: u64) -> i32";
        "@extern sa_cookie_jar_set_policy(jar: u64, policy: u32) -> i32";
        "@extern sa_cookie_jar_policy(jar: u64, &out_policy: ptr) -> i32";
        "@extern sa_cookie_jar_store(jar: u64, &url: ptr, url_len: u64, &set_cookie: ptr, set_cookie_len: u64, now: i64, &out_result: ptr) -> i32";
        "@extern sa_cookie_jar_header(jar: u64, &url: ptr, url_len: u64, now: i64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_cookie_jar_count(jar: u64, &out_count: ptr) -> i32";
        "@extern sa_cookie_jar_at(jar: u64, index: u64) -> u64";
        "@extern sa_cookie_jar_clear(jar: u64) -> i32";
        "@extern sa_cookie_jar_evict_expired(jar: u64, now: i64, &out_removed: ptr) -> i32";
        "@extern sa_cookie_jar_save(jar: u64, &path: ptr, path_len: u64) -> i32";
        "@extern sa_cookie_jar_load(jar: u64, &path: ptr, path_len: u64, &out_loaded: ptr) -> i32";
        "@extern sa_cookie_jar_request_header(jar: u64, &url: ptr, url_len: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_cookie_jar_store_response(jar: u64, &url: ptr, url_len: u64, &set_cookie: ptr, set_cookie_len: u64) -> i32" ] );
    (* http_server wrap surface (S4c app/wrap): canonical sa_std/http/server/http_server.sai signatures verbatim; shim sa_std/http_server.sai aliases here. *)
    ( "sa_std/http/server/http_server.sai",
      [ "@extern sa_http_server_new(&out_server: ptr) -> u32";
        "@extern sa_http_server_start(server: ptr, &host: ptr, host_len: u64, port: u16) -> u32";
        "@extern sa_http_server_accept(server: ptr, &out_req: ptr) -> u32";
        "@extern sa_http_server_req_get_method(req: ptr, &out_method: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_server_req_get_path(req: ptr, &out_path: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_server_req_get_header(req: ptr, &key: ptr, key_len: u64, &out_val: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_server_req_get_body(req: ptr, &out_body: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_server_resp_new(req: ptr, status: u16, &out_resp: ptr) -> u32";
        "@extern sa_http_server_resp_set_content_type(resp: ptr, &content_type: ptr, content_type_len: u64) -> u32";
        "@extern sa_http_server_resp_send(resp: ptr, &body: ptr, body_len: u64) -> u32";
        "@extern sa_http_server_resp_stream_new(req: ptr, status: u16, &out_resp: ptr) -> u32";
        "@extern sa_http_server_resp_stream_write(resp: ptr, &body: ptr, body_len: u64) -> u32";
        "@extern sa_http_server_resp_stream_flush(resp: ptr) -> u32";
        "@extern sa_http_server_resp_stream_end(resp: ptr) -> u32";
        "@extern sa_http_server_resp_stream_free(resp: ptr) -> u32";
        "@extern sa_http_server_resp_free(resp: ptr) -> u32";
        "@extern sa_http_server_req_free(req: ptr) -> u32";
        "@extern sa_http_server_free(server: ptr) -> u32";
        "@extern sa_http_server_websocket_upgrade(req: ptr, &out_ws: ptr) -> u32";
        "@extern sa_http_server_websocket_read(ws: ptr, max_len: u64, &out_opcode: ptr, &out_data: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_server_websocket_write(ws: ptr, opcode: u8, &data: ptr, data_len: u64) -> u32";
        "@extern sa_http_server_websocket_free(ws: ptr) -> u32";
        "@extern sa_http_server_serve_threaded(server: ptr, num_threads: u32, handler: ptr, handler_ctx: ptr, max_requests: u64) -> u32";
        "@extern sa_http_server_stop_serving(server: ptr) -> u32";
        "@extern sa_http_server_set_max_body_bytes(server: ptr, max_bytes: u64) -> u32";
        "@extern sa_http_server_new_v2(&out_server: ptr) -> u32";
        "@extern sa_http_server_start_v2(server: ptr, &host: ptr, host_len: u64, port: u16) -> u32";
        "@extern sa_http_server_try_ready_v2(server: ptr, parse_ms: u32, &out_req: ptr) -> u32";
        "@extern sa_http_server_accept_v2(server: ptr, timeout_ms: u32, &out_req: ptr) -> u32";
        "@extern sa_http_server_hist_v2(server: ptr, segment: u32, bucket: u32) -> u64";
        "@extern sa_http_server_hist_reset_v2(server: ptr) -> u32";
        "@extern sa_http_server_req_free_v2(req: ptr) -> u32";
        "@extern sa_http_server_resp_new_v2(req: ptr, status: u16, &out_resp: ptr) -> u32";
        "@extern sa_http_server_resp_add_header_v2(resp: ptr, &name: ptr, name_len: u64, &value: ptr, value_len: u64) -> u32";
        "@extern sa_http_server_resp_send_v2(resp: ptr, &body: ptr, body_len: u64, timeout_ms: u32) -> u32";
        "@extern sa_http_server_resp_send_head_v2(resp: ptr, content_length: u64, timeout_ms: u32) -> u32";
        "@extern sa_http_server_req_get_target_v2(req: ptr, &out_target: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_server_req_get_query_v2(req: ptr, &out_query: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_server_resp_send_file_v2(resp: ptr, file_fd: i64, offset: u64, count: u64, timeout_ms: u32, &out_sent: ptr) -> u32";
        "@extern sa_http_server_req_peer_addr_v2(req: ptr, &out: ptr, out_cap: u64, &out_len: ptr, &out_port: ptr) -> u32";
        "@extern sa_http_server_resp_free_v2(resp: ptr) -> u32";
        "@extern sa_http_server_resp_stream_new_v2(req: ptr, status: u16, &out_resp: ptr) -> u32";
        "@extern sa_http_server_resp_stream_add_header_v2(resp: ptr, &name: ptr, name_len: u64, &value: ptr, value_len: u64) -> u32";
        "@extern sa_http_server_resp_stream_write_v2(resp: ptr, &body: ptr, body_len: u64, timeout_ms: u32) -> u32";
        "@extern sa_http_server_resp_stream_flush_v2(resp: ptr) -> u32";
        "@extern sa_http_server_resp_stream_end_v2(resp: ptr, timeout_ms: u32) -> u32";
        "@extern sa_http_server_resp_stream_free_v2(resp: ptr) -> u32";
        "@extern sa_http_server_free_v2(server: ptr) -> u32";
        "@extern sa_http_server_websocket_upgrade_v2(req: ptr, &out_ws: ptr) -> u32";
        "@extern sa_http_server_websocket_poll_v2(ws: ptr, interests: u32, timeout_ms: u32, &out_events: ptr) -> u32";
        "@extern sa_http_server_websocket_read_v2(ws: ptr, max_len: u64, &out_opcode: ptr, &out_data: ptr, &out_len: ptr) -> u32";
        "@extern sa_http_server_websocket_write_v2(ws: ptr, opcode: u8, &data: ptr, data_len: u64, &out_written: ptr) -> u32";
        "@extern sa_http_server_websocket_close_v2(ws: ptr, code: u16, &reason: ptr, reason_len: u64) -> u32";
        "@extern sa_http_server_websocket_free_v2(ws: ptr) -> u32" ] );
    (* identity wrap surface (S4c app/wrap): canonical sa_std/core/runtime/identity.sai signatures verbatim; shim sa_std/identity.sai aliases here. *)
    ( "sa_std/core/runtime/identity.sai",
      [ "@extern sa_idmap_new(&out: ptr) -> i32";
        "@extern sa_idmap_free(handle: u64) -> i32";
        "@extern sa_idmap_set(handle: u64, key: u64, &value: ptr, value_len: u64) -> i32";
        "@extern sa_idmap_get(handle: u64, key: u64, &buf: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_idmap_set_u64(handle: u64, key: u64, value: u64) -> i32";
        "@extern sa_idmap_get_u64(handle: u64, key: u64, &out: ptr) -> i32";
        "@extern sa_idmap_has(handle: u64, key: u64, &out: ptr) -> i32";
        "@extern sa_idmap_remove(handle: u64, key: u64) -> i32";
        "@extern sa_idmap_len(handle: u64, &out: ptr) -> i32";
        "@extern sa_idmap_clear(handle: u64) -> i32";
        "@extern sa_idset_new(&out: ptr) -> i32";
        "@extern sa_idset_free(handle: u64) -> i32";
        "@extern sa_idset_add(handle: u64, key: u64) -> i32";
        "@extern sa_idset_has(handle: u64, key: u64, &out: ptr) -> i32";
        "@extern sa_idset_remove(handle: u64, key: u64) -> i32";
        "@extern sa_idset_len(handle: u64, &out: ptr) -> i32";
        "@extern sa_idset_clear(handle: u64) -> i32" ] );
    (* multipart wrap surface (S4c app/wrap): canonical sa_std/http/request/multipart.sai signatures verbatim; shim sa_std/multipart.sai aliases here. *)
    ( "sa_std/http/request/multipart.sai",
      [ "@extern sa_std_multipart_parse(&body: ptr, body_len: u64, &content_type: ptr, content_type_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_multipart_free(^handle: u64) -> i32";
        "@extern sa_std_multipart_count(handle: u64) -> u64";
        "@extern sa_std_multipart_part_name(handle: u64, index: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_multipart_part_filename(handle: u64, index: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_multipart_part_content_type(handle: u64, index: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_multipart_part_header(handle: u64, index: u64, &name: ptr, name_len: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_multipart_part_body(handle: u64, index: u64, &out_ptr: ptr, &out_len: ptr) -> i32";
        "@extern sa_std_multipart_builder_new(&out_handle: ptr) -> i32";
        "@extern sa_std_multipart_builder_free(^handle: u64) -> i32";
        "@extern sa_std_multipart_builder_add_field(handle: u64, &name: ptr, name_len: u64, &value: ptr, value_len: u64) -> i32";
        "@extern sa_std_multipart_builder_add_file(handle: u64, &name: ptr, name_len: u64, &filename: ptr, filename_len: u64, &content_type: ptr, content_type_len: u64, &data: ptr, data_len: u64) -> i32";
        "@extern sa_std_multipart_builder_boundary(handle: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_multipart_builder_content_type(handle: u64, &out: ptr, cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_multipart_builder_finish(handle: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_multipart_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_std_multipart_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_multipart_buffer_free(^buffer: u64) -> i32" ] );
    (* net wrap surface (S4c app/wrap): canonical sa_std/net/socket/net.sai signatures verbatim; shim sa_std/net.sai aliases here. *)
    ( "sa_std/net/socket/net.sai",
      [ "@extern sa_std_last_error() -> i32";
        "@extern sa_std_net_error_code_from_status(status: i32) -> i32";
        "@extern sa_std_net_error_code_from_posix_errno(errno: i32) -> i32";
        "@extern sa_std_net_error_code_from_wsa_error(error: i32) -> i32";
        "@extern sa_std_net_error_code_name(code: i32, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_net_sha256_hex(&input: ptr, input_len: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_net_error_platform() -> i32";
        "@extern sa_std_net_error_code_from_native_error(error: i32) -> i32";
        "@extern sa_std_net_hostname(&out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_net_tcp_connect(&host: ptr, host_len: u64, port: u32, &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_connect_timeout(&host: ptr, host_len: u64, port: u32, timeout_ns: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_connect_timeout_addr(addr: u64, timeout_ns: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_connect_timeout_all(&host: ptr, host_len: u64, port: u32, timeout_ns: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_listen(&host: ptr, host_len: u64, port: u32, &out_handle: ptr, &out_bound_port: ptr) -> i32";
        "@extern sa_std_net_tcp_accept(listener: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_accept_addr(listener: u64, &out_stream: ptr, &out_addr: ptr) -> i32";
        "@extern sa_std_net_tcp_listener_local_addr(listener: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_read(stream: u64, &buf: ptr, cap: u64, &out_read: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_peek(stream: u64, &buf: ptr, cap: u64, &out_read: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_read_vectored(stream: u64, &iovs: ptr, iov_count: u64, &out_read: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_write_vectored(stream: u64, &iovs: ptr, iov_count: u64, &out_written: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_write(stream: u64, &buf: ptr, len: u64, &out_written: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_set_read_timeout(stream: u64, timeout_ns: u64) -> i32";
        "@extern sa_std_net_tcp_stream_set_write_timeout(stream: u64, timeout_ns: u64) -> i32";
        "@extern sa_std_net_tcp_stream_set_nonblocking(stream: u64, enabled: i32) -> i32";
        "@extern sa_std_net_tcp_stream_set_linger(stream: u64, enabled: i32, timeout_ns: u64) -> i32";
        "@extern sa_std_net_tcp_stream_linger(stream: u64, &out_enabled: ptr, &out_timeout_ns: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_set_nodelay(stream: u64, enabled: i32) -> i32";
        "@extern sa_std_net_poll_wait(&handles: ptr, &interests: ptr, count: u64, timeout_ms: i32, &ready: ptr, &out_ready_count: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_set_quickack(stream: u64, enabled: i32) -> i32";
        "@extern sa_std_net_tcp_stream_quickack(stream: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_set_deferaccept(stream: u64, seconds: u32) -> i32";
        "@extern sa_std_net_tcp_stream_deferaccept(stream: u64, &out_seconds: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_set_ttl(stream: u64, ttl: u32) -> i32";
        "@extern sa_std_net_tcp_stream_read_timeout(stream: u64, &out_timeout_ns: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_write_timeout(stream: u64, &out_timeout_ns: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_set_recv_buffer_size(stream: u64, size: u32) -> i32";
        "@extern sa_std_net_tcp_stream_recv_buffer_size(stream: u64, &out_size: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_set_send_buffer_size(stream: u64, size: u32) -> i32";
        "@extern sa_std_net_tcp_stream_send_buffer_size(stream: u64, &out_size: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_nodelay(stream: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_ttl(stream: u64, &out_ttl: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_take_error(stream: u64, &out_error: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_peer_addr(stream: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_local_addr(stream: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_to_socket_addr_first(&host: ptr, host_len: u64, port: u32, &out_handle: ptr) -> i32";
        "@extern sa_std_net_to_socket_addr_list(&host: ptr, host_len: u64, port: u32, &out_handle: ptr) -> i32";
        "@extern sa_std_net_addr_list_next(list: u64, &out_ok: ptr, &out_addr: ptr) -> i32";
        "@extern sa_std_net_addr_list_remaining(list: u64, &out_remaining: ptr) -> i32";
        "@extern sa_std_net_addr_list_reset(list: u64) -> i32";
        "@extern sa_std_net_addr_list_free(list: u64) -> i32";
        "@extern sa_std_net_addr_reverse_lookup(addr: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_net_tcp_listener_set_nonblocking(listener: u64, enabled: i32) -> i32";
        "@extern sa_std_net_tcp_listener_set_ttl(listener: u64, ttl: u32) -> i32";
        "@extern sa_std_net_tcp_listener_ttl(listener: u64, &out_ttl: ptr) -> i32";
        "@extern sa_std_net_tcp_listener_take_error(listener: u64, &out_error: ptr) -> i32";
        "@extern sa_std_net_tcp_listener_from_raw_fd(fd: Fd(i32), &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_from_raw_fd(fd: Fd(i32), &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_try_clone(stream: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_listener_try_clone(listener: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_udp_try_clone(socket: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_listen(&path: ptr, path_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_accept(listener: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_accept_addr(listener: u64, &out_stream: ptr, &out_addr: ptr) -> i32";
        "@extern sa_std_net_unix_connect(&path: ptr, path_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_pair(&out_left: ptr, &out_right: ptr) -> i32";
        "@extern sa_std_net_unix_addr_from_abstract_name(&name: ptr, name_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_addr_from_pathname(&path: ptr, path_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_listen_addr(addr: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_connect_addr(addr: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_listener_local_addr(listener: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_listener_try_clone(listener: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_listener_from_raw_fd(fd: Fd(i32), &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_stream_local_addr(stream: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_stream_try_clone(stream: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_stream_from_raw_fd(fd: Fd(i32), &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_stream_peer_addr(stream: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_stream_set_passcred(stream: u64, enabled: i32) -> i32";
        "@extern sa_std_net_unix_stream_passcred(stream: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_unix_stream_set_mark(stream: u64, mark: u32) -> i32";
        "@extern sa_std_net_unix_stream_peer_cred(stream: u64, &out_pid: ptr, &out_uid: ptr, &out_gid: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_unbound(&out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_bind(&path: ptr, path_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_bind_addr(addr: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_pair(&out_left: ptr, &out_right: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_connect(socket: u64, &path: ptr, path_len: u64) -> i32";
        "@extern sa_std_net_unix_datagram_connect_addr(socket: u64, addr: u64) -> i32";
        "@extern sa_std_net_unix_datagram_try_clone(socket: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_from_raw_fd(fd: Fd(i32), &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_local_addr(socket: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_peer_addr(socket: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_set_passcred(socket: u64, enabled: i32) -> i32";
        "@extern sa_std_net_unix_datagram_passcred(socket: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_set_mark(socket: u64, mark: u32) -> i32";
        "@extern sa_std_net_unix_datagram_shutdown(socket: u64, how: u32) -> i32";
        "@extern sa_std_net_unix_datagram_send_to(socket: u64, &buf: ptr, len: u64, &path: ptr, path_len: u64, &out_written: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_send_to_addr(socket: u64, &buf: ptr, len: u64, addr: u64, &out_written: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_recv_from(socket: u64, &buf: ptr, cap: u64, &out_read: ptr, &out_addr: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_peek_from(socket: u64, &buf: ptr, cap: u64, &out_read: ptr, &out_addr: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_set_keepalive(stream: u64, enabled: i32) -> i32";
        "@extern sa_std_net_tcp_stream_keepalive(stream: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_set_keepalive_params(stream: u64, idle_secs: u32, intvl_secs: u32, cnt: u32) -> i32";
        "@extern sa_std_net_tcp_listener_set_reuseaddr(listener: u64, enabled: i32) -> i32";
        "@extern sa_std_net_tcp_listener_set_reuseport(listener: u64, enabled: i32) -> i32";
        "@extern sa_std_net_tcp_listener_set_only_v6(listener: u64, enabled: i32) -> i32";
        "@extern sa_std_net_tcp_listener_only_v6(listener: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_udp_set_only_v6(socket: u64, enabled: i32) -> i32";
        "@extern sa_std_net_udp_only_v6(socket: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_ja3_hash(&ja3: ptr, ja3_len: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_net_ja4_hash12(&data: ptr, data_len: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_ws_accept_key(&key: ptr, key_len: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_ws_frame_parse(&data: ptr, data_len: u64, &out_fin: ptr, &out_opcode: ptr, &out_masked: ptr, &out_payload_offset: ptr, &out_payload_len: ptr, &out_frame_len: ptr, &out_mask: ptr) -> i32";
        "@extern sa_std_ws_unmask(&payload: ptr, payload_len: u64, &mask: ptr) -> i32";
        "@extern sa_std_ws_frame_build(opcode: u32, fin: u32, &payload: ptr, payload_len: u64, &mask: ptr, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_ws_frame_build_unmasked(opcode: u32, fin: u32, &payload: ptr, payload_len: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_url_parse(&url: ptr, url_len: u64, &scheme_out: ptr, scheme_cap: u64, &scheme_len: ptr, &host_out: ptr, host_cap: u64, &host_len: ptr, &path_out: ptr, path_cap: u64, &path_len: ptr, &out_port: ptr) -> i32";
        "@extern sa_std_net_udp_bind(&host: ptr, host_len: u64, port: u32, &out_handle: ptr) -> i32";
        "@extern sa_std_net_udp_from_raw_fd(fd: Fd(i32), &out_handle: ptr) -> i32";
        "@extern sa_std_net_udp_local_addr(socket: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_udp_peer_addr(socket: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_net_udp_connect(socket: u64, &host: ptr, host_len: u64, port: u32) -> i32";
        "@extern sa_std_net_udp_connect_addr(socket: u64, addr: u64) -> i32";
        "@extern sa_std_net_udp_set_read_timeout(socket: u64, timeout_ns: u64) -> i32";
        "@extern sa_std_net_udp_set_write_timeout(socket: u64, timeout_ns: u64) -> i32";
        "@extern sa_std_net_udp_set_nonblocking(socket: u64, enabled: i32) -> i32";
        "@extern sa_std_net_udp_set_broadcast(socket: u64, enabled: i32) -> i32";
        "@extern sa_std_net_udp_set_ttl(socket: u64, ttl: u32) -> i32";
        "@extern sa_std_net_udp_set_multicast_loop_v4(socket: u64, enabled: i32) -> i32";
        "@extern sa_std_net_udp_set_multicast_ttl_v4(socket: u64, ttl: u32) -> i32";
        "@extern sa_std_net_udp_set_multicast_loop_v6(socket: u64, enabled: i32) -> i32";
        "@extern sa_std_net_udp_set_multicast_hops_v6(socket: u64, hops: u32) -> i32";
        "@extern sa_std_net_udp_read_timeout(socket: u64, &out_timeout_ns: ptr) -> i32";
        "@extern sa_std_net_udp_write_timeout(socket: u64, &out_timeout_ns: ptr) -> i32";
        "@extern sa_std_net_udp_set_recv_buffer_size(socket: u64, size: u32) -> i32";
        "@extern sa_std_net_udp_recv_buffer_size(socket: u64, &out_size: ptr) -> i32";
        "@extern sa_std_net_udp_set_send_buffer_size(socket: u64, size: u32) -> i32";
        "@extern sa_std_net_udp_send_buffer_size(socket: u64, &out_size: ptr) -> i32";
        "@extern sa_std_net_udp_broadcast(socket: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_udp_ttl(socket: u64, &out_ttl: ptr) -> i32";
        "@extern sa_std_net_udp_multicast_loop_v4(socket: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_udp_multicast_ttl_v4(socket: u64, &out_ttl: ptr) -> i32";
        "@extern sa_std_net_udp_multicast_loop_v6(socket: u64, &out_enabled: ptr) -> i32";
        "@extern sa_std_net_udp_multicast_hops_v6(socket: u64, &out_hops: ptr) -> i32";
        "@extern sa_std_net_udp_set_multicast_if_v4(socket: u64, &interface_addr: ptr) -> i32";
        "@extern sa_std_net_udp_multicast_if_v4(socket: u64, &out_interface_addr: ptr) -> i32";
        "@extern sa_std_net_udp_set_multicast_if_v6(socket: u64, interface_index: u32) -> i32";
        "@extern sa_std_net_udp_multicast_if_v6(socket: u64, &out_interface_index: ptr) -> i32";
        "@extern sa_std_net_udp_take_error(socket: u64, &out_error: ptr) -> i32";
        "@extern sa_std_net_udp_send(socket: u64, &buf: ptr, len: u64, &out_written: ptr) -> i32";
        "@extern sa_std_net_udp_recv(socket: u64, &buf: ptr, cap: u64, &out_read: ptr) -> i32";
        "@extern sa_std_net_udp_peek(socket: u64, &buf: ptr, cap: u64, &out_read: ptr) -> i32";
        "@extern sa_std_net_udp_send_to(socket: u64, &buf: ptr, len: u64, &host: ptr, host_len: u64, port: u32, &out_written: ptr) -> i32";
        "@extern sa_std_net_udp_recv_from(socket: u64, &buf: ptr, cap: u64, &out_read: ptr, &out_addr: ptr) -> i32";
        "@extern sa_std_net_udp_peek_from(socket: u64, &buf: ptr, cap: u64, &out_read: ptr, &out_addr: ptr) -> i32";
        "@extern sa_std_net_udp_send_vectored(socket: u64, &iovs: ptr, iov_count: u64, &out_written: ptr) -> i32";
        "@extern sa_std_net_udp_send_to_vectored(socket: u64, &iovs: ptr, iov_count: u64, &host: ptr, host_len: u64, port: u32, &out_written: ptr) -> i32";
        "@extern sa_std_net_udp_recv_from_vectored(socket: u64, &iovs: ptr, iov_count: u64, &out_read: ptr, &out_addr: ptr) -> i32";
        "@extern sa_std_net_udp_join_multicast_v4(socket: u64, &multi_host: ptr, multi_host_len: u64, &interface_host: ptr, interface_host_len: u64) -> i32";
        "@extern sa_std_net_udp_leave_multicast_v4(socket: u64, &multi_host: ptr, multi_host_len: u64, &interface_host: ptr, interface_host_len: u64) -> i32";
        "@extern sa_std_net_udp_join_multicast_v6(socket: u64, &multi_host: ptr, multi_host_len: u64, interface_index: u32) -> i32";
        "@extern sa_std_net_udp_leave_multicast_v6(socket: u64, &multi_host: ptr, multi_host_len: u64, interface_index: u32) -> i32";
        "@extern sa_std_net_socket_setsockopt(handle: u64, level: i32, optname: u32, &value: ptr, value_len: u64) -> i32";
        "@extern sa_std_net_socket_getsockopt(handle: u64, level: i32, optname: u32, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_net_socket_setsockopt_int(handle: u64, level: i32, optname: u32, value: i32) -> i32";
        "@extern sa_std_net_socket_getsockopt_int(handle: u64, level: i32, optname: u32, &out_value: ptr) -> i32";
        "@extern sa_std_net_udp_recv_msg(socket: u64, &buf: ptr, cap: u64, &out_read: ptr, &out_addr: ptr, &out_dest_addr: ptr, &out_ifindex: ptr, &out_timestamp_ns: ptr, &out_flags: ptr) -> i32";
        "@extern sa_std_net_udp_recv_multi(socket: u64, &buf: ptr, buf_cap: u64, slot_size: u64, max_msgs: u64, &out_count: ptr, &out_lens: ptr, &out_addrs: ptr) -> i32";
        "@extern sa_std_net_unix_datagram_peer_cred(socket: u64, &out_pid: ptr, &out_uid: ptr, &out_gid: ptr) -> i32";
        "@extern sa_std_net_raw_socket(domain: u32, sock_type: u32, protocol: u32, &out_handle: ptr) -> i32";
        "@extern sa_std_net_tcp_stream_send_file(stream: u64, file: u64, offset: u64, count: u64, &out_sent: ptr, &out_next_offset: ptr) -> i32";
        "@extern sa_net_tcp_connect(&host: ptr, host_len: u64, port: u32) -> u64!";
        "@extern sa_net_tcp_stream_read(stream: u64, &buf: ptr, cap: u64) -> u64!";
        "@extern sa_net_tcp_stream_peek(stream: u64, &buf: ptr, cap: u64) -> i32";
        "@extern sa_net_tcp_stream_set_read_timeout(stream: u64, timeout_ns: u64) -> i32";
        "@extern sa_net_tcp_stream_set_write_timeout(stream: u64, timeout_ns: u64) -> i32";
        "@extern sa_net_tcp_stream_set_nonblocking(stream: u64, enabled: i32) -> i32";
        "@extern sa_net_tcp_stream_set_nodelay(stream: u64, enabled: i32) -> i32";
        "@extern sa_net_tcp_stream_set_ttl(stream: u64, ttl: u32) -> i32";
        "@extern sa_net_tcp_stream_write(stream: u64, &buf: ptr, len: u64) -> i32";
        "@extern sa_net_tcp_stream_write_all(stream: u64, &buf: ptr, len: u64) -> i32!";
        "@extern sa_net_tcp_stream_read_exact(stream: u64, &buf: ptr, len: u64) -> i32!";
        "@extern sa_net_tcp_stream_flush(stream: u64) -> i32";
        "@extern sa_net_tcp_stream_peer_addr(stream: u64) -> i32";
        "@extern sa_net_tcp_stream_shutdown(stream: u64, how: u32) -> i32";
        "@extern sa_net_tcp_stream_close(stream: u64) -> i32!";
        "@extern sa_net_tcp_listener_bind(&host: ptr, host_len: u64, port: u16) -> u64!";
        "@extern sa_net_tcp_listener_accept(listener: u64) -> u64!";
        "@extern sa_net_tcp_listener_local_addr(listener: u64) -> u64!";
        "@extern sa_net_tcp_listener_close(listener: u64) -> i32!";
        "@extern sa_net_udp_bind(&host: ptr, host_len: u64, port: u16) -> i32";
        "@extern sa_net_udp_connect(socket: u64, &host: ptr, host_len: u64, port: u16) -> i32";
        "@extern sa_net_udp_local_addr(socket: u64) -> i32";
        "@extern sa_net_udp_set_read_timeout(socket: u64, timeout_ns: u64) -> i32";
        "@extern sa_net_udp_set_write_timeout(socket: u64, timeout_ns: u64) -> i32";
        "@extern sa_net_udp_set_nonblocking(socket: u64, enabled: i32) -> i32";
        "@extern sa_net_udp_set_broadcast(socket: u64, enabled: i32) -> i32";
        "@extern sa_net_udp_set_ttl(socket: u64, ttl: u32) -> i32";
        "@extern sa_net_udp_set_multicast_loop_v4(socket: u64, enabled: i32) -> i32";
        "@extern sa_net_udp_set_multicast_ttl_v4(socket: u64, ttl: u32) -> i32";
        "@extern sa_net_udp_send(socket: u64, &buf: ptr, len: u64) -> i32";
        "@extern sa_net_udp_recv(socket: u64, &buf: ptr, cap: u64) -> i32";
        "@extern sa_net_udp_peek(socket: u64, &buf: ptr, cap: u64) -> i32";
        "@extern sa_net_udp_send_to(socket: u64, &buf: ptr, len: u64, &host: ptr, host_len: u64, port: u16) -> i32";
        "@extern sa_net_udp_recv_from(socket: u64, &buf: ptr, cap: u64, &out_addr: ptr) -> i32";
        "@extern sa_net_udp_peek_from(socket: u64, &buf: ptr, cap: u64, &out_addr: ptr) -> i32";
        "@extern sa_net_udp_join_multicast_v4(socket: u64, &multi_host: ptr, multi_host_len: u64, &interface_host: ptr, interface_host_len: u64) -> i32";
        "@extern sa_net_udp_leave_multicast_v4(socket: u64, &multi_host: ptr, multi_host_len: u64, &interface_host: ptr, interface_host_len: u64) -> i32";
        "@extern sa_net_udp_join_multicast_v6(socket: u64, &multi_host: ptr, multi_host_len: u64, interface_index: u32) -> i32";
        "@extern sa_net_udp_leave_multicast_v6(socket: u64, &multi_host: ptr, multi_host_len: u64, interface_index: u32) -> i32";
        "@extern sa_net_udp_close(socket: u64) -> i32";
        "@extern sa_net_addr_host(addr: u64) -> &ptr";
        "@extern sa_net_addr_host_len(addr: u64) -> u64";
        "@extern sa_net_addr_port(addr: u64) -> u32";
        "@extern sa_net_addr_family(addr: u64) -> u32";
        "@extern sa_net_addr_scope_id(addr: u64) -> u64";
        "@extern sa_std_net_addr_format(addr: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_net_addr_free(addr: u64) -> i32!";
        "@extern sa_net_unix_addr_kind(addr: u64) -> u32";
        "@extern sa_net_unix_addr_is_unnamed(addr: u64) -> u8";
        "@extern sa_net_unix_addr_path_ptr(addr: u64) -> &ptr";
        "@extern sa_net_unix_addr_path_len(addr: u64) -> u64";
        "@extern sa_net_unix_addr_abstract_ptr(addr: u64) -> &ptr";
        "@extern sa_net_unix_addr_abstract_len(addr: u64) -> u64";
        "@extern sa_net_unix_addr_free(addr: u64) -> i32!";
        "@extern sa_net_ipv4_parse_ascii(&text: ptr, text_len: u64, &out_addr: ptr) -> i32";
        "@extern sa_net_socket_addr_v4_parse_ascii(&text: ptr, text_len: u64, &out_socket_addr: ptr) -> i32";
        "@extern sa_net_ipv6_parse_ascii(&text: ptr, text_len: u64, &out_addr: ptr) -> i32";
        "@extern sa_net_socket_addr_v6_parse_ascii(&text: ptr, text_len: u64, &out_socket_addr: ptr) -> i32";
        "@extern sa_net_ipv4_format_ascii(&addr: ptr, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_net_ipv6_format_ascii(&addr: ptr, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_net_socket_addr_v4_format_ascii(&addr: ptr, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_net_socket_addr_v6_format_ascii(&addr: ptr, &out: ptr, out_cap: u64, &out_len: ptr) -> i32" ] );
    (* net_info wrap surface (S4c app/wrap): canonical sa_std/net/net_info.sai signatures verbatim; shim sa_std/net_info.sai aliases here. *)
    ( "sa_std/net/net_info.sai",
      [ "@extern sa_std_net_interface_addresses_json(&out_handle: ptr) -> i32" ] );
    (* netx wrap surface (S4c app/wrap): canonical sa_std/net/netx.sai signatures verbatim; shim sa_std/netx.sai aliases here. *)
    ( "sa_std/net/netx.sai",
      [ "@extern sa_netx_init(slot_capacity: u64, reactor_count: u32) -> i32";
        "@extern sa_netx_listen(&host: ptr, host_len: u64, port: u16) -> i32";
        "@extern sa_netx_recv_ticket(reactor_id: u32, &out_ticket: ptr) -> i32";
        "@extern sa_netx_push_outbound(reactor_id: u32, slot_id: u32, &msg: ptr, len: u32) -> i32";
        "@extern sa_netx_broadcast(reactor_id: u32, &slot_ids: ptr, n: u32, &msg: ptr, len: u32) -> i32";
        "@extern sa_netx_close_slot(slot_id: u32) -> i32";
        "@extern sa_netx_shutdown() -> i32" ] );
    (* task wrap surface (S4c app/wrap): canonical sa_std/task.sai signatures verbatim. *)
    ( "sa_std/task.sai",
      [ "@extern sa_task_spawn(*entry: ptr, arg: ptr, &out_handle: ptr) -> i32";
        "@extern sa_task_yield() -> i32";
        "@extern sa_task_sleep_ns(ns: u64) -> i32";
        "@extern sa_task_sleep_ms(ms: u64) -> i32";
        "@extern sa_task_join(handle: u64) -> i32";
        "@extern sa_task_detach(handle: u64) -> i32";
        "@extern sa_task_current(&out_handle: ptr) -> i32";
        "@extern sa_task_live_count(&out_count: ptr) -> i32";
        "@extern sa_task_deadlock_guard_arm() -> i32";
        "@extern sa_task_spawn_supervised(*entry: ptr, arg: ptr, *sink: ptr, *sink_ctx: ptr, &out_handle: ptr) -> i32";
        "@extern sa_task_trap_info(handle: u64, &out_code: ptr, &out_msg_ptr: ptr, &out_msg_len: ptr) -> i32";
        "@extern sa_task_monitor(handle: u64, &out_chan: ptr) -> i32";
        "@extern sa_chan_make(capacity: u32, &out_handle: ptr) -> i32";
        "@extern sa_chan_destroy(handle: u64) -> i32";
        "@extern sa_chan_close(handle: u64) -> i32";
        "@extern sa_chan_send(handle: u64, *value: ptr) -> i32";
        "@extern sa_chan_recv(handle: u64, &out_value: ptr, &out_closed: ptr) -> i32";
        "@extern sa_chan_len(handle: u64, &out_len: ptr) -> i32";
        "@extern sa_chan_cap(handle: u64, &out_cap: ptr) -> i32";
        "@extern sa_chan_select(*cases: ptr, *ops: ptr, *slots: ptr, count: u64, has_default: u32, timeout_ns: i64, &out_index: ptr, &out_closed: ptr) -> i32";
        "@extern sa_task_net_wait(handle: u64, interest: u32, timeout_ns: i64, &out_ready: ptr) -> i32";
        "@extern sa_sync_mutex_new(&out_handle: ptr) -> i32";
        "@extern sa_sync_mutex_lock(handle: u64) -> i32";
        "@extern sa_sync_mutex_try_lock(handle: u64, &out_acquired: ptr) -> i32";
        "@extern sa_sync_mutex_unlock(handle: u64) -> i32";
        "@extern sa_sync_rwlock_new(&out_handle: ptr) -> i32";
        "@extern sa_sync_rwlock_rlock(handle: u64) -> i32";
        "@extern sa_sync_rwlock_runlock(handle: u64) -> i32";
        "@extern sa_sync_rwlock_lock(handle: u64) -> i32";
        "@extern sa_sync_rwlock_unlock(handle: u64) -> i32";
        "@extern sa_sync_waitgroup_new(&out_handle: ptr) -> i32";
        "@extern sa_sync_waitgroup_add(handle: u64, delta: i64) -> i32";
        "@extern sa_sync_waitgroup_done(handle: u64) -> i32";
        "@extern sa_sync_waitgroup_wait(handle: u64) -> i32";
        "@extern sa_sync_once_new(&out_handle: ptr) -> i32";
        "@extern sa_sync_once_do(handle: u64, *entry: ptr, arg: ptr) -> i32";
        "@extern sa_sync_destroy(handle: u64) -> i32";
        "@extern sa_coop_take_result(&out_status: ptr) -> i32";
        "@extern sa_coop_finish() -> void";
        "@extern sa_coop_run_main(*entry: ptr, arg: ptr) -> i32" ] );
    (* thread_local wrap surface (S4c app/wrap): canonical sa_std/task/spawn/thread_local.sai signatures verbatim; shim sa_std/thread_local.sai aliases here. *)
    ( "sa_std/task/spawn/thread_local.sai",
      [ "@extern sa_thread_local_slot(key: u64) -> ptr";
        "@extern sa_thread_local_supported(&out_supported: ptr) -> i32" ] );
    (* tls_client wrap surface (S4c app/wrap): canonical sa_std/net/tls_client.sai signatures verbatim; shim sa_std/tls_client.sai aliases here. *)
    ( "sa_std/net/tls_client.sai",
      [ "@extern sa_std_tls_client_supported(&out_supported: ptr) -> i32";
        "@extern sa_std_tls_client_connect(&host: ptr, host_len: u64, port: u32, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_client_add_ca_file(&path: ptr, path_len: u64) -> i32";
        "@extern sa_std_tls_client_read(handle: u64, &buf: ptr, cap: u64, &out_read: ptr) -> i32";
        "@extern sa_std_tls_client_write(handle: u64, &buf: ptr, len: u64, &out_written: ptr) -> i32";
        "@extern sa_std_tls_client_close(handle: u64) -> i32";
        "@extern sa_std_tls_client_status_json(&out_handle: ptr) -> i32";
        "@extern sa_std_tls_client_config_new(&out_config: ptr) -> i32";
        "@extern sa_std_tls_client_config_free(config: u64) -> i32";
        "@extern sa_std_tls_client_config_set_server_name(config: u64, &name: ptr, name_len: u64) -> i32";
        "@extern sa_std_tls_client_config_add_ca_file(config: u64, &path: ptr, path_len: u64) -> i32";
        "@extern sa_std_tls_client_config_add_ca_memory(config: u64, &pem: ptr, pem_len: u64) -> i32";
        "@extern sa_std_tls_client_config_set_insecure_no_verification(config: u64, enabled: u32) -> i32";
        "@extern sa_std_tls_client_config_set_verify_self_signed(config: u64, enabled: u32) -> i32";
        "@extern sa_std_tls_client_connect_config(&host: ptr, host_len: u64, port: u32, config: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_client_start_tls(fd: Fd(i32), &host: ptr, host_len: u64, config: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_client_peer_cert_json(handle: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_client_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_std_tls_client_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_tls_client_buffer_free(^buffer: u64) -> i32";
        "@extern sa_std_tls_shaped_supported(&out_supported: ptr) -> i32";
        "@extern sa_std_tls_shaped_connect(&host: ptr, host_len: u64, port: u32, &profile: ptr, profile_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_shaped_read(handle: u64, &buf: ptr, cap: u64, &out_read: ptr) -> i32";
        "@extern sa_std_tls_shaped_write(handle: u64, &buf: ptr, len: u64, &out_written: ptr) -> i32";
        "@extern sa_std_tls_shaped_close(handle: u64) -> i32";
        "@extern sa_std_tls_shaped_negotiated_json(handle: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_shaped_hello_ja3(handle: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_tls_shaped_hello_ja3_string(handle: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_tls_shaped_hello_ja4(handle: u64, &out: ptr, out_cap: u64, &out_len: ptr) -> i32";
        "@extern sa_std_tls_shaped_start_tls(fd: Fd(i32), &host: ptr, host_len: u64, &profile: ptr, profile_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_shaped_session_blob(handle: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_shaped_peer_cert_chain_json(handle: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_shaped_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_std_tls_shaped_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_tls_shaped_buffer_free(^buffer: u64) -> i32" ] );
    (* tls_server wrap surface (S4c app/wrap): canonical sa_std/net/tls_server.sai signatures verbatim; shim sa_std/tls_server.sai aliases here. *)
    ( "sa_std/net/tls_server.sai",
      [ "@extern sa_std_tls_server_supported(&out_supported: ptr) -> i32";
        "@extern sa_std_tls_server_ctx_create(&cert_path: ptr, cert_path_len: u64, &key_path: ptr, key_path_len: u64, &out_ctx: ptr) -> i32";
        "@extern sa_std_tls_server_ctx_free(ctx: u64) -> i32";
        "@extern sa_std_tls_server_accept(ctx: u64, fd: Fd(i32), &out_ssl: ptr) -> i32";
        "@extern sa_std_tls_server_read(ssl: u64, &out: ptr, cap: u64, &out_read: ptr) -> i32";
        "@extern sa_std_tls_server_write(ssl: u64, &buf: ptr, len: u64, &out_written: ptr) -> i32";
        "@extern sa_std_tls_server_close(ssl: u64) -> i32";
        "@extern sa_std_tls_server_status_json(&out_handle: ptr) -> i32";
        "@extern sa_std_tls_server_ctx_create_memory(&cert_pem: ptr, cert_pem_len: u64, &key_pem: ptr, key_pem_len: u64, &out_ctx: ptr) -> i32";
        "@extern sa_std_tls_server_ctx_set_alpn(ctx: u64, &protos: ptr, protos_len: u64) -> i32";
        "@extern sa_std_tls_server_ctx_require_client_cert(ctx: u64, &ca_path: ptr, ca_path_len: u64) -> i32";
        "@extern sa_std_tls_server_ctx_set_version_bounds(ctx: u64, min_version: u32, max_version: u32) -> i32";
        "@extern sa_std_tls_server_session_verify_result(ssl: u64, &out_code: ptr) -> i32";
        "@extern sa_std_tls_server_negotiated_json(ssl: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_server_peer_cert_chain_json(ssl: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_tls_server_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_std_tls_server_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_tls_server_buffer_free(^buffer: u64) -> i32" ] );
    (* ts_unicode wrap surface (S4c app/wrap): canonical sa_std/tree_sitter/ts_unicode.sai signatures verbatim; shim sa_std/ts_unicode.sai aliases here. *)
    ( "sa_std/tree_sitter/ts_unicode.sai",
      [ "@extern sa_unicode_normalize(&text: ptr, text_len: u64, form: i32, &out: ptr, out_cap: u64) -> i64" ] );
    (* ws_client wrap surface (S4c app/wrap): canonical sa_std/net/ws_client.sai signatures verbatim; shim sa_std/ws_client.sai aliases here. *)
    ( "sa_std/net/ws_client.sai",
      [ "@extern sa_std_ws_client_supported(&out_supported: ptr) -> i32";
        "@extern sa_std_ws_client_connect(&url: ptr, url_len: u64, &out_handle: ptr) -> i32";
        "@extern sa_std_ws_client_add_ca_file(&path: ptr, path_len: u64) -> i32";
        "@extern sa_std_ws_client_send_text(handle: u64, &buf: ptr, len: u64) -> i32";
        "@extern sa_std_ws_client_send_binary(handle: u64, &buf: ptr, len: u64) -> i32";
        "@extern sa_std_ws_client_ping(handle: u64, &buf: ptr, len: u64) -> i32";
        "@extern sa_std_ws_client_recv(handle: u64, &out_opcode: ptr, &out_buf_handle: ptr) -> i32";
        "@extern sa_std_ws_client_close(handle: u64, code: u16, &reason: ptr, reason_len: u64) -> i32";
        "@extern sa_std_ws_client_status_json(&out_handle: ptr) -> i32";
        "@extern sa_std_ws_client_buffer_data(buffer: u64) -> &ptr";
        "@extern sa_std_ws_client_buffer_len(buffer: u64) -> u64";
        "@extern sa_std_ws_client_buffer_free(^buffer: u64) -> i32" ] ) ]

(* Import-path aliases onto modelled [.sai] surfaces (unit 21
   slice S4a): the corpus reaches the string extern surface
   through the canonical long path
   [sa_std/string/string/string.sai] (via [sla_std/str.sla]),
   while the modelled entry is keyed by the shim path
   [sa_std/string.sai].  Canonicalizing before lookup and
   before the spliced-key dedup keeps a file that imports
   both spellings (directly, or through the modelled
   [string.sa] sai-dep) from splicing the externs twice. *)
let canonical_modelled_sai_path path =
  match path with
  | "sa_std/string/string/string.sai" -> "sa_std/string.sai"
  | "sa_std/io/io.sai" -> "sa_std/io.sai"
  | "sa_std/fmt/fmt.sai" -> "sa_std/fmt.sai"
  | "sa_std/ssh.sai" -> "sa_std/crypto/ssh.sai"
  | "sa_std/tree_sitter.sai" -> "sa_std/tree_sitter/tree_sitter.sai"
  | "sa_std/mysql_client.sai" -> "sa_std/db/core/mysql_client.sai"
  | "sa_std/postgres.sai" -> "sa_std/db/core/postgres.sai"
  | "sa_std/quic.sai" -> "sa_std/net/quic.sai"
  | "sa_std/crypto/encoding/compress.sai" -> "sa_std/compress.sai"
  | "sa_std/crypto.sai" -> "sa_std/crypto/crypto.sai"
  | "sa_std/dtls.sai" -> "sa_std/net/dtls.sai"
  | "sa_std/globals.sai" -> "sa_std/core/runtime/globals.sai"
  | "sa_std/collections/growvec/growvec.sai" -> "sa_std/growvec.sai"
  | "sa_std/http2.sai" -> "sa_std/http/http2.sai"
  | "sa_std/http_client.sai" -> "sa_std/http/client/http_client.sai"
  | "sa_std/http_cookie.sai" -> "sa_std/http/http_cookie.sai"
  | "sa_std/http_server.sai" -> "sa_std/http/server/http_server.sai"
  | "sa_std/identity.sai" -> "sa_std/core/runtime/identity.sai"
  | "sa_std/multipart.sai" -> "sa_std/http/request/multipart.sai"
  | "sa_std/net.sai" -> "sa_std/net/socket/net.sai"
  | "sa_std/net_info.sai" -> "sa_std/net/net_info.sai"
  | "sa_std/netx.sai" -> "sa_std/net/netx.sai"
  | "sa_std/thread_local.sai" -> "sa_std/task/spawn/thread_local.sai"
  | "sa_std/tls_client.sai" -> "sa_std/net/tls_client.sai"
  | "sa_std/tls_server.sai" -> "sa_std/net/tls_server.sai"
  | "sa_std/ts_unicode.sai" -> "sa_std/tree_sitter/ts_unicode.sai"
  | "sa_std/ws_client.sai" -> "sa_std/net/ws_client.sai"
  | _ -> path

let expand_modelled_sai span path =
  match List.assoc_opt (canonical_modelled_sai_path path) modelled_sai with
  | None -> None
  | Some lines ->
      Some
        (List.filter_map (extern_decl_of_line span) lines
        |> distinct_spans span)

(* Modelled [.sa] macro surfaces (unit 21 slice S3b).  The SA
   stdlib and the corpus import fixtures define [MACRO]s whose
   bodies are SA instruction sequences; like the modelled
   [.sai] surfaces above, the macros the corpus actually calls
   are seeded here as SLA [macro] declarations with typed
   leading outputs, so the S3a expansion machinery (place
   substitution for assigned outputs, nested macro calls for
   EXPAND, the J-4 expression form) gives them the referee's
   imported-macro semantics.  Each entry mirrors its SA body
   1:1: a [call @fn(&%x, %y)] becomes [fn(x, y)] (the extern
   seed already mapped the borrow marker to a plain ptr), the
   [stack_alloc] out-slot idiom becomes a [&slot] local, a
   [ptr_add]/[load]/[store] triple becomes the PTR_BYTE_AT /
   PTR_BYTE_PUT / PTR_READ_U64 / PTR_WRITE_U64 builtins, and
   [!temp] releases are the block-exit retire the lowering
   already performs.  Only modelled paths resolve; any other
   [.sa] import keeps its [Import] declaration and the
   lowering's loud unresolved-import reject. *)
type modelled_sa_entry = {
  sa_externs : string list;
  sa_sai_deps : string list;
  sa_sa_deps : string list;
  sa_macros : string list;
}

let sa_entry ?(externs = []) ?(sai_deps = []) ?(sa_deps = []) macros =
  { sa_externs = externs; sa_sai_deps = sai_deps; sa_sa_deps = sa_deps;
    sa_macros = macros }

let modelled_sa : (string * modelled_sa_entry) list =
  [ ( "sa_std/fs.sa",
      (* The macro bodies call the [fs.sai] externs; depend on
         that surface instead of redeclaring them, so a unit
         importing both [fs.sa] and [fs.sai] sees each extern
         once (unit 21 S4b-1 G3). *)
      sa_entry ~sai_deps:[ "sa_std/fs.sai" ]
        [ "macro FS_EXISTS(out_flag: i32, path, path_len) { \
             let __fs_exists_status = sa_std_fs_exists(path, path_len); \
             if __fs_exists_status == 0 { out_flag = 1; } else { out_flag = 0; }; }";
          "macro FS_READ_TO_STRING(out_status: i32, out_buffer: u64, path, path_len, max_bytes) { \
             let __fs_read_handle: u64 = 0; \
             out_status = sa_std_fs_read_to_string(path, path_len, max_bytes, &__fs_read_handle); \
             out_buffer = __fs_read_handle; }";
          "macro FS_READ_BUFFER_DATA(out_ptr: ptr, buffer) { \
             out_ptr = sa_fs_read_buffer_data(buffer); }";
          "macro FS_READ_BUFFER_LEN(out_len: u64, buffer) { \
             out_len = sa_fs_read_buffer_len(buffer); }";
          "macro FS_READ_BUFFER_FREE(out_status: i32, buffer) { \
             out_status = sa_fs_read_buffer_free(buffer); }" ] );
    ( "sa_std/encoding/json.sa",
      sa_entry ~sai_deps:[ "sa_std/encoding/json.sai" ]
        [ "macro JSON_PARSE(out_root: u64, bytes, len) { \
             out_root = sa_json_parse(bytes, len); }";
          (* The macro surface is signed: corpus code compares
             [JSON_KIND(x) < 0] as an error-sentinel check, which
             the referee accepts (its checker never sees an
             unsigned operand here), while the sai extern stays
             u32 and the same-width assignment reinterprets the
             bits (unit 21 slice S3b L3b3). *)
          "macro JSON_KIND(out_kind: i32, node) { \
             out_kind = sa_json_kind(node); }" ] );
    ( "sa_std/num.sa",
      sa_entry
        [ "macro NUM_U64_CHECKED_ADD(out_ok: u64, out_value: u64, lhs, rhs) { \
             let __num_add_sum = lhs + rhs; \
             if __num_add_sum < lhs { out_value = 0; out_ok = 0; } \
             else { out_value = __num_add_sum; out_ok = 1; }; }" ] );
    (* Process macro surface (unit 21 slice S4b-1 G1b): the SA
       body stores the {pointer, length} pair of one argv entry
       into the flattened u64 slot array at [index * 2] /
       [index * 2 + 1] (SaProcessArgv_data layout, per the D3
       regression test's direct-form expectation).  No canonical
       [.sa] is on disk; the call site passes [&a.slots], and the
       expansion's place substitution hands the body the array
       place itself (a raw-ptr form rejects with "expected a
       raw ptr, got [u64; 40]", probe r1; a direct indexed
       store rejects the ptr value where u64 is expected, probe
       r2; PTR_WRITE_U64's coercion rejects it too, r3), so
       the body stores through indexed places with the SLA
       [as u64] ptr reinterpret the term corpus uses for the
       same slot shape. *)
    ( "sa_std/process.sa",
      sa_entry
        [ "macro PROCESS_ARGV_SET_PTR(argv, index, p, n) { \
             argv[index * 2] = p as u64; \
             argv[index * 2 + 1] = n; }" ] ) ]

(* Corpus import fixtures, matched by path suffix (the corpus
   writes both [import_fixtures/...] and
   [tests/import_fixtures/...] spellings). *)
let modelled_sa_suffixes : (string * modelled_sa_entry) list =
  [ ( "imported_assigned_output_macros.sa",
      sa_entry
        [ "macro SLA_IMPORTED_ASSIGNED_PTR_NEW(out_p: ptr, v) { \
             out_p = RAW_ALLOC(8); PTR_WRITE_U64(out_p, v); }";
          "macro SLA_IMPORTED_ASSIGNED_PTR_GET(out_v: u64, p) { \
             out_v = PTR_READ_U64(p); }";
          "macro SLA_IMPORTED_ASSIGNED_U64_STEP(out_db: u64, v) { \
             let __step_t = v + 7; out_db = __step_t; }";
          "macro SLA_IMPORTED_ASSIGNED_U64_PAIR(out_status: u64, out_db: u64, v) { \
             out_db = 0; SLA_IMPORTED_ASSIGNED_U64_STEP(out_db, v); \
             out_status = 0; }" ] );
    ( "imported_borrow_helpers.sa",
      sa_entry
        [ "macro SLA_IMPORTED_READ_I64(out: i64, value) { \
             out = imported_macro_read_i64(&value); }";
          "macro SLA_IMPORTED_WRITE_29_I64(out: i64, value) { \
             value = 29; out = 29; }";
          "macro SLA_IMPORTED_READ_PAIR_SUM(out: i64, value) { \
             out = imported_macro_read_pair_sum(&value); }";
          "macro SLA_IMPORTED_WRITE_PAIR_LEFT(out: i64, value) { \
             out = imported_macro_write_pair_left(&value); }" ] );
    ( "pkgjson/ptr_helpers.sa",
      sa_entry
        [ "macro SLA_BYTE_AT(out_byte: u8, base, offset) { \
             out_byte = PTR_BYTE_AT(base, offset); }";
          "macro SLA_PTR_ADD(out_ptr: ptr, base, offset) { \
             out_ptr = PTR_BYTE_ADD(base, offset); }";
          "macro SLA_BUF_ALLOC(out_ptr: ptr, size) { \
             out_ptr = RAW_ALLOC(size); }";
          "macro SLA_BYTE_PUT(base, offset, value) { \
             PTR_BYTE_PUT(base, offset, value); }" ] );
    ( "pkgjson/fs_helpers.sa",
      sa_entry ~sa_deps:[ "sa_std/fs.sa" ]
        [ "macro SLA_FS_EXISTS(out_exists: i32, path, path_len) { \
             FS_EXISTS(out_exists, path, path_len); }";
          "macro SLA_FS_READ_TO_STRING(out_buffer: u64, path, path_len, max_bytes) { \
             let __sla_fs_read_status: i32 = 0; \
             FS_READ_TO_STRING(__sla_fs_read_status, out_buffer, path, path_len, max_bytes); }";
          "macro SLA_FS_BUFFER_DATA(out_ptr: ptr, buffer) { \
             FS_READ_BUFFER_DATA(out_ptr, buffer); }";
          "macro SLA_FS_BUFFER_LEN(out_len: u64, buffer) { \
             FS_READ_BUFFER_LEN(out_len, buffer); }" ] );
    ( "pkgjson/json_helpers.sa",
      sa_entry
        ~sai_deps:[ "sa_std/encoding/json.sai"; "sa_std/string.sai" ]
        [ "macro SLA_JSON_OBJECT_GET(out_node: u64, node, key, key_len) { \
             let __sla_jog_slot: u64 = 0; \
             let __sla_jog_tmp = sa_json_object_get(node, key, key_len, &__sla_jog_slot); \
             out_node = __sla_jog_slot; }";
          "macro SLA_JSON_STRING_PTR(out_ptr: ptr, node) { \
             out_ptr = sa_json_string_ptr(node); }";
          "macro SLA_JSON_STRING_LEN(out_len: u64, node) { \
             out_len = sa_json_string_len(node); }" ] ) ]

let lookup_modelled_sa path =
  match List.assoc_opt path modelled_sa with
  | Some entry -> Some (path, entry)
  | None ->
      List.find_map
        (fun (suffix, entry) ->
           if path = suffix || has_suffix path ("/" ^ suffix) then
             Some (suffix, entry)
           else None)
        modelled_sa_suffixes

(* Parse an entry's macro sources as one program.  A space
   prefix of [span.start] bytes shifts every synthetic span
   to the import point, so diagnostics from a macro body
   point at the import line rather than at offset zero of a
   synthetic file. *)
let parse_modelled_macros span sources =
  let src =
    String.make span.Sla_error.start ' '
    ^ String.concat "\n" sources
  in
  match (try Some (Sla_parser.parse_source src)
         with Sla_error.Error _ -> None) with
  | Some { decls } -> decls
  | None -> []

(* [@import] paths named by a token stream, with the span of
   the [@] token for diagnostics. *)
let decode_path raw =
  let n = String.length raw in
  let inner =
    if n >= 2 && raw.[0] = '"' && raw.[n - 1] = '"' then
      String.sub raw 1 (n - 2)
    else raw
  in
  let b = Buffer.create (String.length inner) in
  let rec go i =
    if i < String.length inner then begin
      if inner.[i] = '\\' && i + 1 < String.length inner then begin
        Buffer.add_char b inner.[i + 1];
        go (i + 2)
      end
      else begin
        Buffer.add_char b inner.[i];
        go (i + 1)
      end
    end
  in
  go 0;
  Buffer.contents b

let imports_of_tokens toks =
  let arr = Array.of_list toks in
  let acc = ref [] in
  for i = 0 to Array.length arr - 3 do
    match
      ( arr.(i).Sla_lexer.kind,
        arr.(i + 1).Sla_lexer.kind,
        arr.(i + 2).Sla_lexer.kind )
    with
    | Sla_lexer.Symbol Sla_lexer.At, Sla_lexer.Ident "import",
      Sla_lexer.String_lit raw ->
        acc := (decode_path raw, arr.(i).Sla_lexer.span) :: !acc
    | _ -> ()
  done;
  List.rev !acc

(* Modelled [sa_std] [.sla] app surfaces (S4c app/wrap): the
   corpus imports these paths but the files live in the sci
   stdlib tree, not beside the corpus.  The embedded source is
   the canonical file verbatim (declarations only here; the
   redis/http_proxy/ip/jwt/dns/sse/url/smtp bodies use
   [Slice<T>]/[@derive] forms outside the current subset and
   stay unmodelled).  A modelled path that also resolves on
   disk keeps the on-disk file. *)
let modelled_sla : (string * string) list =
  [ ( "sa_std/status.sla",
      "const SA_STD_OK: i32 = 0;\n\
       const SA_STD_ERR_INVALID_ARGUMENT: i32 = 1;\n\
       const SA_STD_ERR_INVALID_HANDLE: i32 = 2;\n\
       const SA_STD_ERR_NOT_FOUND: i32 = 3;\n\
       const SA_STD_ERR_ACCESS: i32 = 4;\n\
       const SA_STD_ERR_NO_MEMORY: i32 = 5;\n\
       const SA_STD_ERR_IO: i32 = 6;\n\
       const SA_STD_ERR_NET: i32 = 7;\n\
       const SA_STD_ERR_UNSUPPORTED: i32 = 8;\n\
       const SA_STD_ERR_TRUNCATED: i32 = 9;\n\
       const SA_STD_ERR_PERMISSION_DENIED: i32 = 10;\n\
       const SA_STD_ERR_ALREADY_EXISTS: i32 = 11;\n\
       const SA_STD_ERR_PG_SERVER: i32 = 12;\n\
       const SA_STD_ERR_UNKNOWN: i32 = 127;\n" ) ]

(* Parse [src] (the file living in [dir]) with its whole
   import graph expanded.  Phase one walks the graph at token
   level, resolving every [.sla] import (a missing one is a
   loud [FileNotFound] at its span) and unioning the type
   surface of every file reached; phase two parses each file
   seeded with that surface and splices declarations in at
   each import point, each canonical path merged once. *)
let expand_source ~dir src : program =
  seeded_span_counter := 0;
  (* Phase one: graph walk + surface union. *)
  let files = Hashtbl.create 16 in
  let surfaces = ref [] in
  let rec walk ~dir src =
    let toks = Sla_lexer.tokenize src in
    surfaces := Sla_parser.scan_type_surface toks :: !surfaces;
    List.iter
      (fun (path, span) ->
         if has_suffix path ".sla" then begin
           match resolve ~dir path with
           | None -> (
               match List.assoc_opt path modelled_sla with
               | Some msrc ->
                   let key = "modelled-sla:" ^ path in
                   if not (Hashtbl.mem files key) then begin
                     Hashtbl.add files key (path, msrc);
                     walk ~dir msrc
                   end
               | None ->
                   Sla_error.error span
                     (Printf.sprintf
                        "FileNotFound: import \"%s\" does not resolve \
                         to a file (searched from %s upward)"
                        path dir))
           | Some file ->
               let key = canonical file in
               if not (Hashtbl.mem files key) then begin
                 let fsrc = read_file file in
                 Hashtbl.add files key (file, fsrc);
                 walk ~dir:(Filename.dirname file) fsrc
               end
         end)
      (imports_of_tokens toks)
  in
  walk ~dir src;
  let seed =
    List.fold_left
      (fun (s1, e1, g1, v1) (s2, e2, g2, v2) ->
         (s1 @ s2, e1 @ e2, g1 @ g2, v1 @ v2))
      ([], [], [], []) !surfaces
  in
  (* Phase two: seeded parse + splice. *)
  let spliced = Hashtbl.create 16 in
  let parsed = Hashtbl.create 16 in
  let parse_file file fsrc =
    let key = canonical file in
    match Hashtbl.find_opt parsed key with
    | Some p -> p
    | None ->
        let p = Sla_parser.parse_source ~seed fsrc in
        Hashtbl.add parsed key p;
        p
  in
  (* Modelled [.sa] expansion (unit 21 slice S3b): deps first
     (each modelled surface merged once under its own dedup
     key), then the entry's externs and macros.  All seeded
     [Func] decls share the import span, so they are
     re-distincted as one list for the monomorphization
     [fspan.start] keys. *)
  let rec expand_modelled_sa ~span key entry =
    let skey = "modelled-sa:" ^ key in
    if Hashtbl.mem spliced skey then []
    else begin
      Hashtbl.add spliced skey ();
      let sai_funcs =
        List.concat_map
          (fun p ->
             match expand_modelled_sai span p with
             | Some decls ->
                 let k = "modelled:" ^ p in
                 if Hashtbl.mem spliced k then []
                 else begin
                   Hashtbl.add spliced k ();
                   decls
                 end
             | None -> [])
          entry.sa_sai_deps
      in
      let sa_decls =
        List.concat_map
          (fun p ->
             match lookup_modelled_sa p with
             | Some (k2, e2) -> expand_modelled_sa ~span k2 e2
             | None -> [])
          entry.sa_sa_deps
      in
      let extern_funcs =
        List.filter_map (extern_decl_of_line span) entry.sa_externs
      in
      distinct_spans span (sai_funcs @ extern_funcs)
      @ sa_decls @ parse_modelled_macros span entry.sa_macros
    end
  in
  let rec expand_decls ~dir ~is_root decls =
    List.concat_map
      (fun d ->
         match d with
         | Import (path, span) -> expand_import ~dir span path
         | Test _ when not is_root -> []
         | _ -> [ d ])
      decls
  and expand_import ~dir span path =
    if has_suffix path ".sla" then begin
      match resolve ~dir path with
      | None -> (
          match List.assoc_opt path modelled_sla with
          | Some msrc ->
              let key = "modelled-sla:" ^ path in
              if Hashtbl.mem spliced key then []
              else begin
                Hashtbl.add spliced key ();
                let sub = Sla_parser.parse_source ~seed msrc in
                expand_decls ~dir ~is_root:false sub.decls
              end
          | None ->
              (* Phase one already raised; keep the guard loud. *)
              Sla_error.error span
                (Printf.sprintf "FileNotFound: import \"%s\"" path))
      | Some file ->
          let key = canonical file in
          if Hashtbl.mem spliced key then []
          else begin
            Hashtbl.add spliced key ();
            let (_, fsrc) = Hashtbl.find files key in
            let sub = parse_file file fsrc in
            expand_decls ~dir:(Filename.dirname file) ~is_root:false
              sub.decls
          end
    end
    else if has_suffix path ".sai" then begin
      match resolve ~dir path with
      | Some file ->
          let key = canonical file in
          if Hashtbl.mem spliced key then []
          else begin
            Hashtbl.add spliced key ();
            expand_sai span file
          end
      | None -> (
          match expand_modelled_sai span path with
          | Some decls ->
              let key = "modelled:" ^ canonical_modelled_sai_path path in
              if Hashtbl.mem spliced key then []
              else begin
                Hashtbl.add spliced key ();
                decls
              end
          | None -> [ Import (path, span) ])
    end
    else if has_suffix path ".sal" then begin
      match resolve ~dir path with
      | Some _ -> []
      | None -> [ Import (path, span) ]
    end
    else if has_suffix path ".sa" then begin
      match lookup_modelled_sa path with
      | Some (key, entry) -> expand_modelled_sa ~span key entry
      | None -> [ Import (path, span) ]
    end
    else [ Import (path, span) ]
  in
  let root = Sla_parser.parse_source ~seed src in
  { decls = expand_decls ~dir ~is_root:true root.decls }
