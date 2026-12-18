(* JS backend for ocaml-sci (sunny-js segment, user order 2026-12-17:
   sa six-end paused, ocaml-sci concentrated, Sunny = js).

   Input is the existing flat IR ([Syntax.module_], "zero AST"): the
   same module the ASM backend and the interpreter consume.  No
   parallel pipeline: [bin/main.ml] [build-js] already loads, verifies
   (Referee) and hands the module here; this file only lowers it.

   Lowering model (deliberately small, loud on the rest):
   - One JS function per SA function with a body.  Labels become
     blocks of a [while]/[switch] state machine, so [jmp]/[br] keep
     their exact IR meaning without restructuring control flow.
   - Registers are JS locals.  Scalar values are JS numbers: i64/u64
     are exact up to 2^53 (disclosed limit of this first segment;
     wider exactness needs a BigInt value model).
   - Pointers are offsets into a 16 MiB linear memory ([Uint8Array]
     + [DataView], little-endian).  [@const] blobs and text literals
     are interned into it at startup; [alloc]/[stack_alloc] bump it
     (no free, mirroring the arena the ASM backend uses).  [load]/
     [store] go through the DataView at the instruction's type.
   - Ownership instructions ([borrow]/move/release/transfer) are
     no-ops: the Referee has already verified capabilities before
     emission, exactly as the interpreter treats them.
   - Externals: print/exit, [sys_argc]/[sys_argv], the [sa_math_*]
     family, the [sa_fmt_*] buffer trio and [_into] forms, the
     [sa_str_*]/[sa_string_*] string surface (utf8/trim/search/build,
     results are fmt handles exactly as in the interpreter),
     [sa_parse_float] (OCaml [float_of_string] grammar, correctly
     rounded decimal and hex), [sa_unicode_normalize] (JS
     [String.normalize], panic 1402 on bad form/UTF-8 as in the
     interpreter), the [sa_bytes_buffer_*] byte-buffer family,
     [sa_fmt_buffer_write_to] (stdout/stderr handles; other writer
     handles are unknown here and return 2, as the interpreter does
     for unknown net handles), the [sa_time_*] surface (civil/ISO
     conversion and field access exact vs the interpreter; now/
     instant/sleep are wall/monotonic shapes, not absolute values),
     [sa_std_last_error] (set by the [finish_std] externs),
     the [sa_env_*] surface (process.env plus an overrides table
     mirroring the interpreter: set/remove never mutate the host
     environment; cwd/exe/args are host shapes), the [sa_io_*]
     stdio surface (handles 1/2/3 exactly as the interpreter, no
     file handles there either: write/write_all to handle 1 goes to
     stdout and writev to handle 1 drops, mirroring interpreter
     quirks; read/read_exact/read_line read fd 0 synchronously via
     node fs, read_line results are fmt handles),
     the [sa_fs_file_*] file-handle surface and the
     [sa_fs_metadata*] family (handles from the same 1000000-based
     counter as the interpreter, error codes mirroring its
     [fs_err_code] map, [file_read] discards the byte count and
     [file_flush] always returns 0 exactly as there; seek position
     is tracked per handle because node has no lseekSync), the
     whole-file [sa_fs_read_file]/[sa_fs_read_to_string]/
     [sa_fs_read_file_base64] (fallible fmt handles; reads cap at
     [max_bytes] and silently truncate exactly as the interpreter's
     [fs_read_all_fd], negative cap is status 6), [sa_fs_write_file]/
     [sa_fs_write_file_base64] (create/truncate 0o666; base64 decode
     is the interpreter's strict multiple-of-4 form and runs before
     the file is touched), [sa_fs_read_file_view] (out ptr/len
     slots zeroed first) and the [sa_fs_read_buffer_*] trio over
     the same fmt-buffer table, the [sa_fs_read_dir_json]/
     [sa_fs_read_dir_entries] directory surface with
     [sa_fs_dir_buffer_*]/[sa_fs_dir_entries_*]/[sa_fs_dir_entry_*]
     accessors and the [sa_std_fs_read_dir_*] out-slot forms
     (readdir OS order, "."/".." skipped, max-entries cap after
     opendir so a missing dir errors even at cap 0, kind codes
     reg 1/dir 2/lnk 3/other 255, entry handles from the same
     1000000 counter, names kept as raw bytes), the
     [sa_fs_remove_file]/[sa_fs_remove_path]/[sa_fs_rename]/
     [sa_fs_make_dir]/[sa_fs_create_dir]/[sa_fs_mkdir_p]/
     [sa_fs_remove_dir]/[sa_fs_remove_dir_all]/[sa_fs_copy_file]
     mutation surface with [_mode] variants and the
     [sa_std_fs_remove] alias (make_dir/mkdir_p create parents and
     swallow EEXIST per component exactly as the interpreter's
     [fs_mkdir_p], create_dir is single-level, remove_path/
     remove_dir_all recurse on lstat so symlinks are unlinked not
     followed, copy_file reads the whole source then
     create/truncates the target 0o666), the
     [sa_fs_set_permissions]/[sa_fs_set_times_ms]/
     [sa_fs_hard_link]/[sa_fs_symlink]/[sa_fs_chown]/
     [sa_fs_lchown]/[sa_fs_fchown]/[sa_fs_mkfifo]/[sa_fs_chroot]
     ownership surface (mode masked to 0o7777 as the kernel does,
     chown and lchown both follow symlinks exactly as the
     interpreter's [Unix.chown] mapping, has_uid/has_gid clear to
     -1, negative set_times_ms goes through touch(1) because libuv
     reads negative times as "now" while the interpreter passes
     them to utimes(2) (negative fractional seconds are EINVAL 1
     there, after path lookup), mkfifo goes through mkfifo(1) with the
     umask applied because node has no mkfifoSync, chroot mirrors
     the interpreter's error paths -- ENOENT 3, ENOTDIR 6, EPERM 4
     for non-root -- and throws loudly on the success path node
     cannot perform), the [sa_fs_watch_*] stubs exactly as the
     interpreter has them ([watch_create] zeroes its out slot,
     every watch call returns 8), and the remaining [sa_std_fs_*]
     out-slot surface (open_read/open_write/open_options/
     open_create_excl/file_from_raw_fd, file_read/file_write and
     their [_at] forms, file_seek, exists/try_exists/len,
     read_file/read_to_string/read_file_base64, metadata/
     metadata_json/metadata_free, canonicalize with the
     interpreter's [SA_FS_ROOT] root check, read_link) plus
     [sa_std_close] over fs handles (out slots zeroed first where
     the interpreter zeroes them and left untouched where it does
     not; [_at] forms restore the tracked position on success and
     leave it at the failure point exactly as its lseek dance
     does; raw-fd handles read/write at the kernel position),
     the [sa_json_*] value core (parse/kind/object+array get/
     key_at/get_string/get_bool/get_i64/get_f64/as_*/object_set_*/
     object_remove/array_push_*/string_ptr/string_len/value_count/
     free/stringify/buffer_*; byte-level values mirroring the
     interpreter exactly: kinds 0-7, duplicate keys replace in
     place keeping first position, integers exact i64 via BigInt
     with overflow to f64, f64 stringify is shortest digits
     expanded without exponent, depth over 128 and lone surrogates
     fail parse, handles from the shared 1000000 counter, error
     codes 1/2/3 as there) plus the [sa_json_writer_*] surface
     (new/begin/end/write_*/object_field/field_*/finish/
     finish_buffer/free; the interpreter state machine exactly:
     ws indent units 0-6, pending-field separator handling,
     str_arr byte-array strings, esc_unicode with invalid UTF-8
     failing, nonportable quoted nan/inf, pretty node embedding
     at the current depth, finish idempotent on the same buffer
     handle, finished/unknown writers return 2) plus the
     [sa_json_scanner_*] / [sa_json_stream_*] token surfaces
     (scanner new/feed/end_input/next/free, stream new/next/
     get_slice_ptr/get_slice_len/free; the interpreter tokeniser
     exactly: separators space/tab/LF/CR/comma/colon skipped,
     kinds { 0 } 1 [ 2 ] 3 true 4 false 5 null 6 number 7
     string 9 EOF 15, decoded string slices and raw number
     slices, partial input before end_input returns 9 from
     scanner_next without advancing, invalid returns 1,
     unknown handles 2 / stream_next 4294967295, token struct
     prefilled kind 4294967295 / null slice / len 0), the
     [sa_regex_*] surface (compile/match/group_ptr/group_len/
     group_start/group_count/free/match_free/match_all/
     match_list_count/match_list_at/match_list_free/replace/
     replace_all/buffer_data/buffer_len/buffer_free/split/
     split_count/split_ptr/split_len/split_free; the interpreter's
     own backtracking engine ported line for line rather than JS
     RegExp, whose dialect differs: cflags 1=ERE (clear=BRE with
     \( \) \| \+ \? \{n,m\}), 2=icase, 4=newline (dot and
     negated classes exclude LF and ^/$ anchor at line bounds;
     without it dot matches LF), \\d is a literal d while
     \\w/\\s/\\b/\\B/\\</\\> and backrefs work, a+? is a
     stacked greedy repeat not lazy, alternation is leftmost-first
     not POSIX longest, interval bounds cap at 255, the POSIX
     class name scan skips its first letter exactly as there so
     [[:alpha:]] fails to compile while [[:aalpha:]] is the alpha
     class, pattern text truncates at the first NUL while match
     text containing NUL never matches, replacement expansion is
     $$/$&/$`/$'/$n/$nn as there, split keeps capture pieces with
     unmatched groups as null pieces, handles from the shared
     1000000 counter, invalid handles return 0 / frees return 2),
     the [sa_idmap_*]/[sa_idset_*]/[sa_global_*] surfaces
     (idmap new/free/set/set_u64/get/get_u64/has/remove/len/
     clear, idset new/free/add/has/remove/len/clear, global
     u64_add/u64_set/u64_set_once/u64_get/bytes_set/bytes_get;
     byte values with set_u64 stored little-endian 8 bytes and
     get_u64 requiring exactly 8, copy-out truncating at cap
     with status 9 and out_len always the full length, handle
     0 is status 1 and unknown handles/missing keys status 3
     exactly as the interpreter, globals keyed by raw name
     bytes with wrapping i64 add and set_once reporting
     already-present in its out slot),
     the [sa_toml_*] surface (parse/new/free/last_error/kind/
     get_string/get_datetime/get_i64/get_f64/get_bool/array_len/
     table_len/array_get_string/array_get_i64/table_key_at/
     set_string/set_datetime/set_i64/set_f64/set_bool/set_table/
     array_push_string/array_push_datetime/array_push_i64/
     array_push_f64/array_push_bool/array_push_table/remove/
     stringify; the interpreter's TOML v1.0 document model ported
     byte for byte: kinds 1 string 2 integer 3 float 4 bool
     5 datetime 6 array 7 table, insertion-ordered tables,
     created_as implicit/dotted/header/inline tracking so
     duplicate keys and table redefinitions are hard parse errors
     with the same line/col message through [last_error], strict
     scalar validation (leading zeros, misplaced underscores,
     signed radix forms, bad dates rejected; numeric tokens over
     128 bytes rejected; space-separated datetime joined with T
     unvalidated exactly as there), dotted/quoted path resolution
     with numeric array segments, write side creating intermediate
     tables and descending inline tables, stringify emitting the
     same table/array-of-tables layout that parse reads back,
     handles from the shared 1000000 counter, status codes
     1 invalid / 2 unknown handle / 3 not found as there),
     the [sa_yaml_*] surface (parse/parse_at/count_documents/new/
     free/last_error/kind/get_string/get_i64/get_f64/get_bool/
     array_len/table_len/array_get_string/array_get_i64/
     table_key_at/set_string/set_i64/set_f64/set_bool/set_null/
     set_table/array_push_string/array_push_i64/array_push_f64/
     array_push_bool/array_push_null/array_push_table/remove/
     stringify/to_json; the interpreter's configuration-grade
     YAML 1.2 subset ported byte for byte over latin1 byte
     strings: kinds 1 null 2 bool 3 integer 4 float 5 string
     6 array 7 table, block/flow collections, plain/single/double
     scalars, literal/folded block scalars, comments,
     multi-document streams, anchors/aliases as deep copies and
     merge keys, tags/complex keys/tab indentation/duplicate keys
     as hard parse errors with the same line/col message through
     [last_error], plain-scalar resolution with radix/legacy-octal
     integers (overflow widening to float) and .inf/.nan floats,
     dotted path resolution with numeric array segments, write
     side creating intermediate tables, stringify/to_json
     emitting the same layout, handles from the shared 1000000
     counter, status codes 1 invalid / 2 unknown handle /
     3 not found as there),
     the [sa_cookie_*] value surface (parse_set_cookie/new/free/
     last_error/name/value/domain/path/expires/max_age/flags/
     same_site/is_host_only/set_domain/set_path/set_expires/
     set_max_age/clear_expiry/set_secure/set_http_only/
     set_partitioned/set_same_site/serialize/serialize_pair/
     is_expired/domain_match/path_match/header_pair_count/
     header_pair_at; the interpreter's RFC 6265 value layer
     ported byte for byte over latin1 byte strings: strict
     token name / cookie-octet value, quoted value unquoting,
     bad attributes ignored, Expires via the 5.1.1 cookie-date
     parser, Max-Age capped at 2^62, Domain dot-strip +
     lowercase clearing host-only, IMF-fixdate serialization
     in Domain/Path/Expires/Max-Age/Secure/HttpOnly/SameSite/
     Partitioned order, handles from the shared 1000000
     counter, status codes 1 invalid / 2 unknown handle /
     3 absent as there) plus the [sa_cookie_jar_*] layer
     (jar_new/free/set_policy/policy/store/header/count/at/
     clear/evict_expired/save/load/request_header/
     store_response; the interpreter's RFC 6265 storage model
     ported: accept-all/none/host-only policies, domain-match
     + trustworthy-origin secure gate, default-path, Max-Age
     resolution with saturating add, expired store deleting
     the entry, replacement keeping creation order, header
     sorted by path length then creation, Netscape file
     save/load with #HttpOnly_ prefix and strict atomic load
     errors through [last_error], wall-clock hooks), the
     [sa_std_multipart_*] surface (parse/free/count/part_name/
     part_filename/part_content_type/part_header/part_body/
     builder_new/builder_free/builder_add_field/
     builder_add_file/builder_boundary/builder_content_type/
     builder_finish/buffer_data/buffer_len/buffer_free; the
     interpreter's multipart/form-data layer ported over latin1
     byte strings: boundary extraction incl. bare/quoted forms,
     disposition params, absent filename/content-type as 100,
     write-out cap overflow as 9 with the needed length stored,
     builder boundary ----sa-std-multipart-<pid>-<n> with
     quoted-string escaping, finished builder as 1, handles
     from the shared 1000000 counter), the
     [sa_std_compress_*] surface (supported/encode/decode/
     buffer_data/buffer_len/buffer_free; fmt 1 gzip, 2 zlib,
     3 raw deflate via node zlib, fmt 4 returns 8 and any
     other fmt 1 exactly as the interpreter, corrupt input
     decode returns 1 with the out slot untouched; encoded
     bytes are real deflate and need not match the
     interpreter's stored-block encoding, while decode is a
     superset that also eats those stored streams -- but it
     verifies CRC/Adler/NLEN and rejects gzip trailing junk
     where the interpreter ignores them), the crypto small
     surface ([sa_md5]/[sa_sha1]/[sa_sha256]/[sa_sha384]/
     [sa_sha512], [sa_hmac_sha1]/[sa_hmac_sha256]/
     [sa_hmac_sha512] plus the [_hex] forms,
     [sa_pbkdf2_hmac_sha256], [sa_hkdf_sha256],
     [sa_crypto_random_bytes], [sa_crypto_timing_safe_equal],
     [sa_base64url_encode]/[sa_base64url_decode],
     [sa_aes_gcm_encrypt]/[sa_aes_gcm_decrypt] (node crypto,
     128/256-bit keys, ct||tag, tag failure 4) and
     [sa_bcrypt_hash]/[sa_bcrypt_verify] (EksBlowfish hand-ported
     from lib/bcrypt.ml incl. $2x$ sign-extension, NUL-truncated
     key material, unprocessable-hash match=false) and the
     signature surface ([sa_ecdsa_p256_sign] RFC 6979 deterministic
     /[sa_ecdsa_p256_verify]/[sa_ecdsa_p256_verify_prehashed]/
     [sa_ecdsa_p256_public_key_from_spki] incl. compressed-point
     decompression, [sa_ecdsa_signature_der_to_raw]/
     [sa_ecdsa_signature_raw_to_der], [sa_ed25519_public_key]/
     [sa_ed25519_sign]/[sa_ed25519_verify]/
     [sa_ed25519_public_key_from_spki]/
     [sa_ed25519_seed_from_pkcs8], the x509 reader surface
     ([sa_x509_spki]/[sa_x509_subject]/[sa_x509_subject_cn]/
     [sa_x509_public_key]/[sa_x509_validity]; DER walk ported from
     the interpreter: [0xA0] version strip, subject/spki full TLVs,
     CN from the first matching RDN value (UTF8/Printable/IA5/
     Teletex tags, absent CN is 3 with out_len 0, malformed RDN
     walk is 1), public-key algo codes rsa 1/ec 2/ed25519 3/
     rsa-pss 4 stored before the cap check, UTCTime/GeneralizedTime
     Z-only validity as unix seconds, cap overflow 9 with needed
     length stored) and [sa_pem_decode] (first BEGIN/END label
     block, header lines with ':' and blank lines skipped, strict
     multiple-of-4 base64, absent block 3 with out_len 0, cap
     overflow 9) and the RSA surface ([sa_rsa_generate_keypair]
     1024..4096 even bits e=65537 SPKI+PKCS#8 via node crypto,
     [sa_rsa_pkcs1_sign]/[sa_rsa_pkcs1_verify] over a caller
     digest with hash_alg 0/1/2, [sa_rsa_oaep_sha256_decrypt],
     [sa_rsa_jwk_to_spki]/[sa_rsa_spki_to_jwk] no-pad base64url;
     SPKI/bare PKCS#1 public and PKCS#8/bare PKCS#1 private
     auto-detected, raw RSA BigInt modexp so bare/small keys
     match, OAEP failure 4, cap overflow 9), the keyring probe
     surface ([sa_keyring_available]/[sa_keyring_set]/
     [sa_keyring_get]/[sa_keyring_remove]: no libsecret dlopen in
     JS, so available is 0 and the rest return ERR_UNSUPPORTED 8
     after the interpreter's argument validation in sci's order,
     matching the interpreter on a host without libsecret and the
     ASM probe surface), and the growvec surface
     ([sa_growvec_new]/[sa_growvec_len]/[sa_growvec_reserved]/
     [sa_growvec_capacity]/[sa_growvec_is_empty]/
     [sa_growvec_data_ptr]/[sa_growvec_push]/
     [sa_growvec_extend_from_slice]/[sa_growvec_free]: 32-byte
     header, reservation capacity with max_elems 0 = 1048576,
     reserved rounded up to 4096, push past the reservation
     panics 1215, and the interpreter's 63-bit truncation
     overflow check panics 1216 for elem_size 1 and for any
     nonzero extend, mirrored exactly), and the small
     surfaces ([sa_assert_eq_i64]/[sa_assert_eq_i64_at]
     panicking with the caller's code on mismatch,
     [sa_esc_html], [sa_deno_btoa]/[sa_deno_atob]/
     [sa_deno_random_uuid] as fmt handles with atob strict
     multiple-of-4 and invalid input as handle 0,
     [sa_b64dec]/[sa_b64dec_simd] as the lenient
     stop-at-first-non-alphabet decoder whose partial tail
     group of 2/3 chars yields 1/2 bytes and whose null out
     pointer still returns the decoded length,
     [sa_hexdec]/[sa_hexdec_simd] stopping at the first bad
     pair, hexdec/esc_html returning 0 on null in/out with
     nonzero length, and the [sa_chan_*] channel surface:
     single-threaded queues of 16-byte value pairs, handles
     from the interpreter's shared [next_handle] counter
     starting at 100000, capacity recorded but never
     enforced, recv on an empty channel storing a zero pair
     with closed=1 whether or not it was closed, send on a
     closed channel panicking 109, unknown handles
     auto-creating on send/recv/select but reporting 3 from
     len/cap/close/destroy, select taking the first ready
     case with send cases always ready and skipping the
     closed check, a default case storing index -1, and no
     ready case without a default returning 1073741824), and
     the sync surface ([sa_sync_mutex_new]/[sa_sync_mutex_lock]/
     [sa_sync_mutex_unlock]/[sa_sync_mutex_try_lock],
     [sa_sync_rwlock_new]/[sa_sync_rwlock_rlock]/
     [sa_sync_rwlock_runlock]/[sa_sync_rwlock_lock]/
     [sa_sync_rwlock_unlock], [sa_sync_once_new]/
     [sa_sync_once_do], [sa_sync_waitgroup_new]/
     [sa_sync_waitgroup_add]/[sa_sync_waitgroup_done]/
     [sa_sync_waitgroup_wait], [sa_sync_destroy]: handles from
     the shared [next_handle] counter, mutex lock/unlock
     auto-creating unknown handles and never blocking,
     try_lock storing a u32 acquired flag, rwlock reader
     count with -1 for the writer and unknown handles
     returning 3 without creation, waitgroup counts flooring
     at 0 with add auto-creating and wait never blocking,
     once_do marking done before validating the entry so a
     bad entry returns 2 and still consumes the once, destroy
     returning 1 for handle 0 and removing the handle from
     all four tables) and substring search ([sa_mfind_u8]/
     [sa_mfind_u32]: first index or the haystack length/count
     when absent, empty needle matching at 0, null haystack
     or data returning the length/count, negative lengths
     reading as empty), the term surface
     ([sa_term_raw_enter]/[sa_term_raw_leave]/
     [sa_term_winsize]/[sa_term_epoll_create]/
     [sa_term_epoll_ctl]/[sa_term_epoll_wait]/
     [sa_term_epoll_close]: handles 1/2/3 are the standard
     streams, epoll/session handles from the shared
     [next_handle] counter, raw_enter off-tty 8 and on a
     closed fd 2 with raw mode itself only via
     [process.stdin.setRawMode] so another tty fd returns
     6, winsize from LINES/COLUMNS env like the interpreter
     rather than the ioctl, epoll_ctl op/events validated
     before handles with add-existing 11 and
     mod/del-missing 3, epoll_wait performing a real
     select through a python3 helper inheriting the target
     fds since node has no synchronous select, with a
     readiness-heuristic fallback and possibly different
     ready-entry order), the fd surface
     ([sa_std_fd_dup_raw]/[sa_std_fd_from_raw]/
     [sa_std_fd_into_raw]/[sa_std_fd_as_raw]/
     [sa_std_fd_close_raw]/[sa_std_fd_is_terminal]/
     [sa_std_fd_dup]: dup reopening [/proc/self/fd/N] with
     the fdinfo access mode since node has no dup, an
     independent open description whose logical offset is
     linked to the source entry, socket/O_PATH fds failing
     6, from_raw wrapping unchecked, into/as_raw storing
     i32 -1 first, close_raw ignoring errors), and the
     pidfd surface ([sa_std_pidfd_kill]/
     [sa_std_pidfd_send_signal]/[sa_std_pidfd_wait]/
     [sa_std_pidfd_wait_raw]/[sa_std_pidfd_try_wait]/
     [sa_std_pidfd_try_wait_raw]: pidfd handles mapping to
     process handles, unknown handles reporting 2), the
     process core surface ([sa_std_process_spawn]/
     [sa_std_process_run]/[sa_std_process_spawn_cwd]/
     [sa_std_process_run_cwd]/[sa_std_process_child_id]/
     [sa_std_process_wait]/[sa_std_process_wait_raw]/
     [sa_std_process_try_wait]/[sa_std_process_try_wait_raw]/
     [sa_std_process_kill]/[sa_std_process_send_signal]/
     [sa_std_process_send_process_group_signal]/
     [sa_std_process_kill_process_group]/
     [sa_std_process_pidfd]/[sa_std_process_into_pidfd]/
     [sa_std_process_read_stdout]/[sa_std_process_read_stderr]/
     [sa_std_process_close]/[sa_std_process_abort]/
     [sa_std_process_exit_status_code]/
     [sa_std_process_exit_status_signal]/
     [sa_std_process_exit_status_core_dumped]/
     [sa_std_process_exit_status_stopped_signal]/
     [sa_std_process_exit_status_continued]/
     [sa_std_process_id]/[sa_std_process_parent_id]/
     [sa_std_process_user_id]/[sa_std_process_group_id]/
     [sa_std_process_spawn_stream]/
     [sa_std_process_spawn_stream_cwd]/
     [sa_std_process_spawn_bidi]/
     [sa_std_process_spawn_bidi_cwd]/
     [sa_std_process_exec_capture]/
     [sa_std_process_exec_capture_cwd]/
     [sa_std_process_exec_command_ext]/
     [sa_std_process_run_command_ext]/
     [sa_std_process_spawn_command_ext]/
     [sa_std_process_spawn_stream_command_ext]/
     [sa_std_process_run_command_ext_pidfd]/
     [sa_std_process_spawn_command_ext_pidfd]/
     [sa_std_process_spawn_stream_command_ext_pidfd]/
     [sa_std_process_run_command_ext_uid_gid]/
     [sa_std_process_spawn_command_ext_uid_gid]/
     [sa_std_process_spawn_stream_command_ext_uid_gid]/
     [sa_std_process_run_command_ext_groups]/
     [sa_std_process_spawn_command_ext_groups]/
     [sa_std_process_spawn_stream_command_ext_groups]/
     [sa_std_process_run_command_ext_chroot]/
     [sa_std_process_spawn_command_ext_chroot]/
     [sa_std_process_spawn_stream_command_ext_chroot]:
     each child held by a python3 supervisor since node has
     no synchronous waitpid, spawn inheriting stdio, run
     piping stdout/stderr and waiting before storing the
     handle, exec failure reported through a close-on-exec
     error pipe with the interpreter's errno mapping and
     no handle consumed, OCaml negative signal constants
     translated, kill reaping while pidfd kill does not,
     spawn_stream/spawn_bidi handing out fs-table stream
     handles for the pipes (stdout/stderr readable through
     the fs read forms, writes failing 6, seek/at-forms 6,
     close closing just that pipe end; the bidi stdin
     handle mirrors the interpreter, which dups the
     stdin pipe's write end onto the child's stdin and
     closes both ends in the parent, so child stdin
     reads fail EBADF and stdin stream reads/writes fail
     2/6 through the fs forms and 6 through the std
     forms), exec_capture draining stdout then stderr
     into fmt buffers and storing the raw wait status),
     and
     the task surface ([sa_task_spawn]/
     [sa_task_spawn_supervised]/[sa_task_join]/
     [sa_task_detach]/[sa_task_current]/
     [sa_task_live_count]/[sa_task_deadlock_guard_arm]/
     [sa_task_trap_info]/[sa_task_monitor]/
     [sa_task_net_wait]/[sa_task_yield]/
     [sa_task_sleep_ms]/[sa_task_sleep_ns]: the
     interpreter's synchronous model -- spawn allocates the
     handle from the shared [next_handle] counter, stores it
     to the out slot, then runs the entry to completion
     before marking the task done, so writes through the
     arg block are visible on return and a monitor of the
     task from inside itself still reports 2; a non-function
     entry is 2 with the out slot untouched and no handle
     consumed, the supervised sink is ignored entirely,
     join/yield/deadlock_guard_arm always 0, detach removes
     the done entry (second detach 2), current/live_count
     store u64 0, trap_info always 2 with its out slots
     untouched, monitor of a done task creates a cap-1
     channel preloaded with the (handle, 0) pair and
     monitor of an unknown/detached handle stores 0 and
     returns 2, net_wait stores u32 0 first and returns 1
     for interest 0 or bits outside 7 else 2, sleep_ms
     over 18446744073709 unsigned is 1, and neither sleep
     sets [sa_std_last_error]), the thread/coop/modstate/
     test/js small surfaces ([sa_thread_local_supported]/
     [sa_thread_local_slot]/[sa_thread_current_id]/
     [sa_thread_yield_now]/[sa_thread_as_pthread_t]/
     [sa_thread_into_pthread_t]/[sa_thread_raw_pthread_join]
     plus the [pthread_spawn]/[pthread_spawn_detached]/
     [sa_pthread_join]/[pthread_drop] producers its join
     reads, [sa_coop_take_result]/[sa_coop_finish]/
     [sa_coop_run_main], [sa_modstate_get_u64]/
     [sa_modstate_set_u64], [sa_test_debug_i64]/
     [sa_test_fallible_i32_value], [sa_js_make_callback]/
     [sa_js_callback_poll]/[sa_js_value_release] plus the
     [ee_new]/[ee_on]/[ee_emit]/[ee_max_listeners]
     producers its poll drains: thread-local slots are
     stable 8-byte cells per key (zeroed here; the
     interpreter's are uninitialized [Bytes.create], so
     contents before the first store are unspecified
     there and the differential stores before reading), current_id is the
     process pid (shape-only across sides), as/into store
     the handle and report 2 for 0, pthread_spawn runs the
     entry synchronously and allocates its handle only
     after the entry returns (a bad entry still allocates
     with result 0, an entry panic consumes no handle),
     raw_pthread_join zeroes its optional u32 out first,
     reports 2 for 0/unknown/already-joined and removes
     the result on success while [sa_pthread_join] is a
     no-op 0 that keeps it, coop take_result stores i32 0
     and always returns 1, run_main runs a function entry
     synchronously and ignores anything else, modstate is
     a plain key/value map defaulting 0, debug_i64 records
     into a 16-entry ring swallowing bad pointers,
     fallible_i32_value is a native [0, payload] pair,
     callbacks and emitters share the [next_handle]
     counter, ee_on prepends so emit queues matching
     listeners in reverse registration order, emit counts
     only listeners whose callback is still registered,
     poll on an empty queue returns 0 with its slots
     untouched and otherwise stores the function, u64 1
     and the f64 argument, and value_release removes the
     handle from the string/listener/callback tables and
     always returns 0), the npm/os/ui/dl/fd/sqlite/signal
     canned-compat pack ([fd_open]/[fd_read] always 3,
     [fd_close] 0, [signal] the identity on its first
     argument, [sqlite3_prepare]/[sqlite3_finalize] 0 and
     [sqlite3_step] 1, [dlopen]/[dlsym] a fresh zeroed
     8-byte block and [dlclose] 0, [npm_totalmem] reading
     MemTotal from /proc/meminfo in bytes with a 1 GiB
     fallback, [npm_parallelism] counting processor lines
     in /proc/cpuinfo with fallback 1,
     [npm_isabs]/[npm_ns_isabs] testing only the first
     byte for [/] when the length is positive (a null
     pointer with a positive length throws, as in the
     interpreter), [npm_iseq]/[npm_ns_iseq] byte equality
     with unequal lengths short-circuiting unread and
     non-positive equal lengths equal, [os_user_info]
     allocating a shared-counter handle holding the login
     name -- node has no getlogin, so the name comes from
     a best-effort utmp lookup on the controlling tty and
     otherwise the interpreter's own ["user"] fallback --
     and [ui_username] storing the u64 length first,
     returning 1 when cap is below it, and copying only
     through a non-null buffer, unknown handles reading
     as ["user"] and handles sharing the string table
     [ee_new]/[sa_js_value_release] use), the pty surface
     ([sa_pty_spawn]/[sa_pty_read]/[sa_pty_write]/
     [sa_pty_poll]/[sa_pty_resize]/[sa_pty_winsize]/
     [sa_pty_pid]/[sa_pty_kill]/[sa_pty_try_wait]/
     [sa_pty_close]: each session is a python3 supervisor
     holding the ptmx master and the child pid -- node has
     no pty/ioctl and no synchronous waitpid -- serving
     commands over a socketpair made blocking by a
     one-shot fcntl helper; the child gets the slave as
     controlling terminal via setsid/TIOCSCTTY and exec
     failure exits 127, handles from the interpreter's
     own counter starting at 1, spawn validating argv
     entries before reading strings with the out slot
     zeroed first, read/write/poll/pid zeroing their out
     before the buffer/handle checks, winsize validating
     outs without zeroing, EOF read 0 with zero bytes,
     poll events 1 readable / 2 hangup, try_wait reaping
     once (second is 6), close removing without killing;
     without python3 spawn is 6), and the net ascii
     address codecs ([sa_net_ipv4_parse_ascii]/
     [sa_net_ipv6_parse_ascii]/
     [sa_net_socket_addr_v4_parse_ascii]/
     [sa_net_socket_addr_v6_parse_ascii]/
     [sa_net_ipv4_format_ascii]/
     [sa_net_ipv6_format_ascii]/
     [sa_net_socket_addr_v4_format_ascii]/
     [sa_net_socket_addr_v6_format_ascii]: the
     interpreter's parsers exactly -- ipv4 any-width
     parts with leading zeros and saturation past 255,
     ipv6 single "::", 1-4 digit hex groups, ipv4 tail
     last only, little-endian segments, "%zone" decimal
     u32 scope or interface name via
     /sys/class/net/<name>/ifindex, last-colon/last-
     bracket socket splits, any-width saturating ports;
     parse zeroing its out block first and reporting
     0/1, format zeroing out_len first, negative cap
     unbounded, cap overflow copying the truncated
     prefix with out_len left 0, ipv6 format compressing
     the longest zero run of at least two with no
     ipv4-mapped special case), the net address handles
     ([sa_net_addr_host]/[sa_net_addr_host_len]/
     [sa_net_addr_port]/[sa_net_addr_family]/
     [sa_net_addr_scope_id]/[sa_net_addr_free] as a native
     fallible pair, [sa_std_net_addr_format],
     [sa_std_net_to_socket_addr_first]/
     [sa_std_net_to_socket_addr_list] and
     [sa_std_net_addr_list_next]/
     [sa_std_net_addr_list_remaining]/
     [sa_std_net_addr_list_reset]/[sa_std_net_addr_list_free]:
     handles from the shared 1000000 counter, host text the
     dotted quad or eight uncompressed hex groups plus
     "%scope", format bracketing the v6 host text with cap
     overflow 9 and out_len left 0, unknown getters 0 with
     [sa_std_last_error] 2 and known getters leaving it
     untouched, resolution literal-first with scoped v6,
     non-literal names through a python3 helper calling the
     same libc getaddrinfo (first result, v6 scope dropped;
     list form falling back to gethostbyname ipv4s only when
     resolution fails, otherwise a one-item list), bad port
     1 with the out slot zeroed first, unresolvable 6,
     list next storing has/handle and 0/0 when exhausted,
     list free always 0, an empty host resolving as the
     local host; without python3 a non-literal name is 6),
     the net unix address handles
     ([sa_net_unix_addr_kind]/[sa_net_unix_addr_is_unnamed]/
     [sa_net_unix_addr_path_ptr]/[sa_net_unix_addr_path_len]/
     [sa_net_unix_addr_abstract_ptr]/
     [sa_net_unix_addr_abstract_len]/
     [sa_net_unix_addr_free] as a native fallible pair, plus
     the [sa_std_net_unix_addr_from_pathname]/
     [sa_std_net_unix_addr_from_abstract_name] producers:
     handles from the shared 1000000 counter, kind 0
     unnamed (empty pathname) / 1 pathname / 2 abstract
     with the name bytes as given, producers zeroing the
     out slot before reading the name, null name with
     positive length 6, negative length reading empty,
     unknown handles kind 0 / is_unnamed 1 / null ptr /
     len 0, free [0,0] known and [2,0] unknown, none of
     the family touching [sa_std_last_error]),
     the net tcp core ([sa_std_net_tcp_listen]/
     [sa_std_net_tcp_accept]/[sa_std_net_tcp_accept_addr]/
     [sa_std_net_tcp_connect]/
     [sa_std_net_tcp_stream_read]/
     [sa_std_net_tcp_stream_write]/
     [sa_std_net_tcp_listener_local_addr]/
     [sa_std_net_tcp_stream_local_addr]/
     [sa_std_net_tcp_stream_peer_addr] plus [sa_std_close]
     over listener/stream handles: handles from the
     shared 1000000 counter, out slots zeroed before the
     host read or handle lookup (null out throwing,
     except read/write reporting 6 after the transfer),
     unknown handles 2, empty/0.0.0.0 listen host the v4
     wildcard, ports wrapping modulo 65536, single
     read/write transfers with cap <= 0 storing 0 and a
     null read buffer dropping data, accept_addr
     allocating stream before peer address, errno
     through [fs_err_code] for listen/accept/connect
     and 6 for read/write/address queries, one python3
     supervisor holding all sockets since node has no
     synchronous socket I/O; without python3 the
     creating calls report 6),
     the net udp core ([sa_std_net_udp_bind]/
     [sa_std_net_udp_connect]/[sa_std_net_udp_connect_addr]/
     [sa_std_net_udp_send]/[sa_std_net_udp_send_to]/
     [sa_std_net_udp_send_to_addr]/
     [sa_std_net_udp_recv]/[sa_std_net_udp_recv_from]/
     [sa_std_net_udp_local_addr]/
     [sa_std_net_udp_peer_addr] plus [sa_std_close] over
     udp handles, in the interpreter's streams/listeners/
     udps/fs close order: no SO_REUSEADDR on bind, empty/
     0.0.0.0/negative-length bind host the v4 wildcard,
     ports wrapping modulo 65536 (sockaddr and numeric
     getaddrinfo service alike), errno through
     [fs_err_code] for
     bind and flattened to 6 elsewhere, unknown handles
     2 with send/recv out slots untouched and local/peer
     outs zeroed, recv cap <= 0 storing 0 without
     consuming while recv_from cap 0 consumes the
     datagram and negative cap is 6, null receive buffer
     dropping the data but storing the count (and peer
     address), null send/recv out 6 after the
     transfer, none touching [sa_std_last_error]),
     the rest of the net tcp family (connect_timeout/
     connect_timeout_addr/connect_timeout_all, stream
     peek/read_vectored/write_vectored/send_file,
     stream/listener try_clone/from_raw_fd/
     set_nonblocking, and every stream/listener option
     getter/setter plus take_error, completing
     [sa_std_net_tcp_*]): the options are the
     interpreter's own bookkeeping table keyed by the
     bare handle (setters always 0 and remember the
     value even for unknown handles, getters store the
     remembered value or 0 and always return 0, shared
     across the stream/listener spellings and surviving
     close; only listener take_error checks the table,
     stream take_error always stores 0), connect_timeout
     zeroing the out slot before the port > 65535 (1)
     and timeout 0 (1) checks, unresolvable hosts 6,
     unknown address handles 2, and every connect
     failure (refused or timed out) flattened to 3 with
     a successful stream left blocking, peek negative
     cap 6 with the out slot untouched and cap 0
     storing 0, vectored count 0 storing 0 and
     returning 1 even for unknown handles, negative
     counts storing 0, per-iovec single transfers
     stopping at the first short read and write_all
     per iovec, send_file null out_sent 1 before
     anything, unknown stream/file 2 after zeroing,
     chunked copy from the file offset restoring the
     file position, from_raw_fd negative 2 and
     otherwise wrapping unchecked (a real node fd is
     read/written directly with its logical position
     linked to any fs entry for it, peek/address
     queries on it 6 and accept on it 2 for a bad fd
     and 6 otherwise; a supervisor socket's raw form
     is a synthetic fd number from 1048576 that
     [sa_std_fd_as_raw]/[into_raw] hand out and
     [from_raw_fd]/[sa_std_fd_from_raw]/
     [sa_std_fs_file_from_raw_fd] rewrap onto the same
     socket, [sa_std_fd_dup]/[dup_raw] duplicating it
     into an fs handle backed by the supervisor),
     set_nonblocking real on supervisor sockets and
     raw fds alike (a nonblocking accept/read with
     nothing ready is 6, and try_clone shares the
     flag), try_clone duplicating the socket, none of
     the family touching [sa_std_last_error];
     without python3 connect_timeout reports 3 and
     supervisor-socket operations 6),
     the rest of the net udp family (peek/peek_from,
     send/send_to/recv_from vectored, recv_msg,
     recv_multi, try_clone/from_raw_fd/set_nonblocking,
     take_error, join/leave multicast always 0, and
     every option getter/setter incl. multicast
     loop/ttl/hops/if/only_v6, completing
     [sa_std_net_udp_*]): options share the tcp
     bookkeeping table, peek cap 0 waits without
     consuming, vectored count 0 stores 0 and returns
     1 even for unknown handles with per-iovec datagram
     semantics (send zero/negative lengths sending
     nothing, send_to zero sending an empty datagram,
     recv_from zero consuming), recv_msg peeking first
     for its truncation flag with peer/local handles in
     order, recv_multi blocking on the first datagram
     and ready-only after with a null buffer 6 after
     consuming, raw file fds reading/writing through
     recv/send_vectored and 6 elsewhere, none touching
     [sa_std_last_error]),
     the net unix stream/datagram family (the rest of
     [sa_std_net_unix_*]: listen/accept/connect/pair and
     _addr forms, listener/stream/datagram local/peer
     address, try_clone/from_raw_fd, passcred/mark
     bookkeeping options, peer_cred storing the own
     pid/uid/gid, datagram unbound/bind/connect/
     shutdown/send_to/recv_from/peek_from): handles in
     the tcp stream/listener and udp tables so the
     tcp/udp spellings and [sa_std_close] cross over,
     abstract names returning as kind 1 pathname bytes
     with the leading NUL, sockaddr bytes with a first
     NUL past offset 0 reporting ENOENT, errno through
     [fs_err_code] for listen/connect/bind/accept and
     6 elsewhere, recv_from cap 0 consuming and
     peek_from cap 0 waiting, none touching
     [sa_std_last_error]; without python3 the creating
     calls report 6);
     the legacy net family (the pre-std [sa_net_tcp_*]/
     [sa_net_udp_*] spellings over the same stream/
     listener/udp tables: tcp open/accept/address/read/
     write_all/read_exact/close as native fallible
     [status, payload] pairs with no out slots, peer/
     local address and udp bind returning the handle
     directly, byte-count forms returning the count or
     -2 unknown / -6 failure, flush always 0, shutdown
     how 0/1/other, option setters checking the table
     except the multicast loop/ttl bookkeeping forms,
     multicast join/leave known-0/unknown-2, host
     length <= 0 reading empty, ports wrapping modulo
     65536, udp recv cap 0 consuming and peek cap 0
     waiting, recv_from allocating the peer address
     only for a non-null out slot, none touching
     [sa_std_last_error]; without python3 the creating
     calls fail),
     the TLS client core ([sa_std_tls_client_supported],
     the config family [config_new]/[config_free]/
     [config_set_server_name]/[config_add_ca_file]/
     [config_add_ca_memory]/
     [config_set_insecure_no_verification]/
     [config_set_verify_self_signed], [connect]/
     [connect_config]/[start_tls], [read]/[write]/
     [close], the global [add_ca_file],
     [peer_cert_json], [status_json] and the
     [buffer_data]/[buffer_len]/[buffer_free] trio):
     handles from the shared 1000000 counter, negative
     error codes (-22 invalid, -5 io, -100 verification,
     -1 peer_cert_json on any nonzero handle), out slots
     zeroed before validation with a null out reporting
     -22, verify_self_signed conflicting with insecure
     or any CA at connect time, IPv4-only dial,
     read/write dead-flag semantics (dead transfers
     succeed storing 0, close_notify EOF reads 0, a
     bare FIN is -5), none touching [sa_std_last_error];
     connections live in the python3 net supervisor
     (ssl module, system trust plus config/global CA),
     start_tls upgrading a supervisor socket through
     its synthetic raw fd, without python3 connect
     reporting -5 and close sending no close_notify),
     the DTLS server core ([sa_std_dtls_supported],
     [server_ctx_create]/[server_ctx_free] files-only,
     [server_accept]/[server_read]/[server_write]/
     [server_close], [status_json] and the
     [buffer_data]/[buffer_len]/[buffer_free] trio; no
     client family): handles from the shared 1000000
     counter isolated from the TLS server tables,
     negative codes (-22 invalid, -5 io/handshake),
     out slots zeroed before validation, a cert/key
     mismatch deferred to accept which reports -5
     before any IO, accept not consuming the udp
     handle and close not closing it, read cap 0 /
     write len 0 / dead / close_notify reads all -5,
     partial-cap leftover, 8192-byte write records,
     none touching [sa_std_last_error]; sessions in
     the python3 net supervisor over libssl DTLS 1.2
     via a memory-BIO shuttle (AES-128-GCM first,
     P-256 only), no HelloVerifyRequest cookie
     exchange, accept taking a udp handle or its
     synthetic raw fd with other fds at -5, one record
     per read, without python3/libssl creation and
     accept reporting -5),
     the QUIC/HTTP3 probe surface ([sa_std_quic_*] 17
     names, [sa_std_http3_*] 11 names; no protocol
     stack linked, matching sci without
     ngtcp2/nghttp3): supported stores 0, constructors
     zero the out slot and report -1, null out -22,
     destroy/close of 0 succeed and of nonzero -22,
     server_listen endpoint/port validation -22 before
     -1, conn_poll/session_bind 0 at -22 and nonzero
     at -1, stream_open/submit out slots stored -1,
     stream_read zeroing out_read/out_fin with -11 for
     a nonzero quic conn, server_poll/handshake/
     request_field/submit_response -22 with out slots
     untouched, capabilities/constants json probe
     buffers from the shared 1000000 counter in the
     quic family, none touching [sa_std_last_error]),
     the http2/ws_client probe surface ([sa_std_http2_*]
     9 names: supported storing 1, status/constants/
     default-settings/sensitive-headers json probe
     buffers, nghttp2_version_json zeroing the out slot
     and reporting -22 without allocating; [sa_std_ws_client_*]
     4 names: status json probe buffer; buffer_data/
     len/free family-scoped for both, handles from the
     shared 1000000 counter, null out -22, free of 0
     succeeding and unknown -22, none touching
     [sa_std_last_error]),
     the http client/request construction core
     ([sa_http_client_new]/[sa_http_client_new_with_profile]/
     [sa_http_client_new_with_proxy]/
     [sa_http_client_new_with_profile_proxy]/
     [sa_http_client_req_new]/[sa_http_client_req_new_joined]/
     [sa_http_client_req_add_openai_auth]/
     [sa_http_client_req_add_header]/
     [sa_http_client_req_set_body]/[sa_http_client_free]/
     [sa_http_client_req_free] plus the v2 spellings
     [sa_http_client_new_v2]/[sa_http_client_req_new_v2]/
     [sa_http_client_req_add_header_v2]/
     [sa_http_client_req_set_body_v2]/
     [sa_http_client_req_set_timeout_v2]/
     [sa_http_client_req_set_max_response_bytes_v2]):
     handles from the shared [next_handle] counter (100000,
     with chan/sync/task), profile a JSON object whose keys
     are all known TLS profile keys, proxy an http/https or
     bare authority with a nonempty host, v1 failures 2 with
     the out slot untouched and empty url/body/header names
     accepted, joined urls following the interpreter's
     origin/base-path join (the /v1 dedup included),
     openai auth prepending x-api-key before
     authorization and skipping an empty key, v2 failures
     5 (6 for a missing CA bundle file) with the out slot
     zeroed first, header names nonempty printable ASCII
     without colon and values without CR/LF, none touching
     [sa_std_last_error]),
     the http send/response core
     ([sa_http_client_req_send]/[sa_http_client_req_send_v2]/
     [sa_http_client_resp_status]/[sa_http_client_resp_body_ptr]/
     [sa_http_client_resp_body_len]/
     [sa_http_client_resp_body_slice]/
     [sa_http_client_resp_get_header]/
     [sa_http_client_resp_header_count]/
     [sa_http_client_resp_header_at]/
     [sa_http_client_resp_free]/
     [sa_http_client_resp_body_reader]/
     [sa_http_client_resp_read_chunk]/
     [sa_http_client_body_reader_free]/[sa_http_fetch_bytes]):
     only http:// urls parse (first-colon authority split,
     unparseable port 80, empty host failing), the proxy
     form sending the full url as target with a trailing
     Proxy-Authorization Basic header for userinfo, headers
     on the wire in insertion order after Host and before
     Content-Length/Connection: close, the response header
     list every colon line of the header block with trimmed
     names/values, chunked a transfer-encoding value
     containing the letter c and winning over
     content-length, zero/unparseable content-length
     reading to connection close, v1 send retrying
     transport errors and 429/5xx five times with
     1/2/4/8/16s backoff (Retry-After capped 300s) but
     never an unparseable url and failing 2 with the out
     slot untouched, v2 send once with the out slot zeroed
     first (unknown 5, transport 6, body over max 4),
     unknown-response accessors 0/null except
     get_header/header_at/body_slice/free at 2, readers
     holding their own copy and position, fetch_bytes
     one-shot GET through the retry wrapper (1 invalid,
     6 io, 9 truncated storing the full length), none
     touching [sa_std_last_error]; sockets in the net
     supervisor, without python3 sends failing where the
     interpreter would succeed),
     the http async/sse core
     ([sa_http_client_req_send_async]/
     [sa_http_client_async_poll]/
     [sa_http_client_async_take_response]/
     [sa_http_client_async_free] plus the v2 spellings
     [sa_http_client_req_send_async_v2]/
     [sa_http_client_async_poll_v2]/
     [sa_http_client_async_take_response_v2]/
     [sa_http_client_async_cancel_v2]/
     [sa_http_client_async_free_v2] and
     [sa_http_client_sse_post]/[sa_http_client_sse_read]/
     [sa_http_client_sse_poll]/[sa_http_client_sse_status]/
     [sa_http_client_sse_free]/[sa_http_client_sse_turn]/
     [sa_http_client_sse_turn_ex]/
     [sa_http_client_sse_turn_free]/
     [sa_http_client_sse_turn_free_all]):
     the interpreter's synchronous model (send_async
     executes now, v1 through the retry wrapper and v2
     once with an over-max body yielding no response, the
     response handle allocated before the op handle, a
     transport failure a done op with no response, v1
     failures 2 with the out slot untouched and v2 zeroing
     it first at 5, poll storing u8 ready 1 with the v2
     timeout ignored, take handing the response over once
     (v1 null out 2 keeping it, failed/taken/unknown 2;
     v2 unknown 5, failed/taken 6), cancel_v2 0 for a
     known op without changing it, free 2/5 unknown),
     sse_post POSTing once with Authorization Bearer only
     for a non-null key pointer before Content-Type and
     Accept, null out/url 1 consuming no handle and every
     other outcome allocating the handle at 0 with the
     failure recorded (poll u8 2, status 0), sse_read
     pieces from the buffered body, sse_turn(_ex) through
     the retry wrapper (null slots 2 before zeroing, ex
     pairs stored only when both pointers are non-null,
     non-200 or transport failure 2) parsing the buffered
     event stream (blank-line events, trimmed data: lines
     joined, a [DONE] event discarded whole, a trailing
     partial event processed, usage captured textually,
     api_mode 0 Responses deltas/items and other modes
     chat choices, content echoed to stdout with a final
     newline, text/calls/usage/reasoning interned ptr/len
     pairs, 1 when tool calls were collected),
     turn_free/turn_free_all always 0, none touching
     [sa_std_last_error]; sockets in the net supervisor,
     without python3 sends failing where the interpreter
     would succeed),
     the http websocket client core
     ([sa_http_client_websocket_connect]/
     [sa_http_client_websocket_connect_v2]/
     [sa_http_client_websocket_connect_unix_v2]/
     [sa_http_client_req_websocket_connect_v2]/
     [sa_http_client_req_websocket_connect_unix_v2]/
     [sa_http_websocket_read]/[sa_http_websocket_write]/
     [sa_http_websocket_free] plus the v2 spellings
     [sa_http_websocket_read_v2]/[sa_http_websocket_poll_v2]/
     [sa_http_websocket_write_v2]/[sa_http_websocket_close_v2]/
     [sa_http_websocket_free_v2]):
     ws/http urls only (wss/https need the interpreter's
     TLS stack and fail where it would succeed), the
     authority splitting at the first colon with an
     unparseable port 80, the connect port wrapping modulo
     65536, the upgrade needing 101 with Upgrade/Connection/
     Sec-WebSocket-Accept all matching and a head within
     65536 bytes, leftover head bytes kept as the frame
     buffer, request headers in insertion order after the
     sec-websocket-* lines, every timeout ignored, v1
     connect failures 2 with the slot untouched before the
     attempt and zeroed for it, v2 zeroing first (5 invalid,
     6 connect failure); read reassembling fragments (ping
     answered with a pong, pong skipped, close delivered,
     RSV/masked/control/fragment/length violations failing
     2/6 with the slots untouched), write masking frames
     (v1 opcode to four bits and failures 2; v2 opcode
     validation 5, oversize ping/pong 4, negative length 6),
     poll_v2 buffered bytes readable with a zero-event
     positive-timeout wait reporting 3, close_v2 reason
     length before code validation and a -1/-2 reason
     length sending the truncated payload, free closing
     the socket (2/5 unknown), none touching
     [sa_std_last_error]; sockets in the net supervisor,
     without python3 connects failing where the interpreter
     would succeed),
     the http server core
     ([sa_http_server_new]/[sa_http_server_start]/
     [sa_http_server_accept]/[sa_http_server_req_get_method]/
     [sa_http_server_req_get_path]/
     [sa_http_server_req_get_header]/
     [sa_http_server_req_get_body]/[sa_http_server_req_free]/
     [sa_http_server_resp_new]/
     [sa_http_server_resp_stream_new]/
     [sa_http_server_resp_set_content_type]/
     [sa_http_server_resp_stream_write]/
     [sa_http_server_resp_stream_flush]/
     [sa_http_server_resp_stream_end]/
     [sa_http_server_resp_send]/[sa_http_server_resp_free]/
     [sa_http_server_resp_stream_free]/
     [sa_http_server_free]/
     [sa_http_server_set_max_body_bytes]/
     [sa_http_server_stop_serving]/
     [sa_http_server_serve_threaded] plus the v2 spellings
     [sa_http_server_new_v2]/[sa_http_server_start_v2]/
     [sa_http_server_accept_v2]/
     [sa_http_server_try_ready_v2]/
     [sa_http_server_req_get_target_v2]/
     [sa_http_server_req_get_query_v2]/
     [sa_http_server_req_free_v2]/
     [sa_http_server_resp_new_v2]/
     [sa_http_server_resp_stream_new_v2]/
     [sa_http_server_resp_add_header_v2]/
     [sa_http_server_resp_stream_add_header_v2]/
     [sa_http_server_resp_send_head_v2]/
     [sa_http_server_resp_stream_write_v2]/
     [sa_http_server_resp_stream_flush_v2]/
     [sa_http_server_resp_stream_end_v2]/
     [sa_http_server_resp_send_v2]/
     [sa_http_server_resp_free_v2]/
     [sa_http_server_resp_stream_free_v2]/
     [sa_http_server_hist_v2]/
     [sa_http_server_hist_reset_v2]/
     [sa_http_server_free_v2]/
     [sa_http_server_req_peer_addr_v2]/
     [sa_http_server_resp_send_file_v2] and the server
     websocket family [sa_http_server_websocket_upgrade]/
     [sa_http_server_websocket_read]/
     [sa_http_server_websocket_write]/
     [sa_http_server_websocket_free] plus
     [sa_http_server_websocket_upgrade_v2]/
     [sa_http_server_websocket_read_v2]/
     [sa_http_server_websocket_write_v2]/
     [sa_http_server_websocket_poll_v2]/
     [sa_http_server_websocket_close_v2]/
     [sa_http_server_websocket_free_v2]):
     start resolving an ipv4 literal or the first
     gethostbyname address with the port wrapping modulo
     65536 (v2 empty/null host 5, unknown 5/2, bind
     failure 6/2, backlog 16), accept v1 blocking and
     v2 selecting (try_ready polling once, not ready
     1/3), the request head and chunked/content-length
     body read exactly as the interpreter with leftover
     bytes discarded and max_body_bytes never enforced,
     resp/stream buffering with the exact head wire
     (content-type then added headers, chunked only for
     stream flush/end, send/send_head/send_file closing
     the socket, flush/end/send failures 2 and
     send_head/send_file 6, send_file not moving the
     raw fd offset), hist_v2 always 0, serve_threaded
     the synchronous handler loop, websocket upgrade
     validating Upgrade/Connection/key/version and
     read requiring masked frames (ping answered
     unmasked, oversize 4 v2, violations 5 v2, EOF and
     closed 2), write unmasked, poll_v2 closed events
     4 at 2, close_v2 reason length before code, none
     touching [sa_std_last_error]; sockets in the net
     supervisor, without python3 start/accept failing
     where the interpreter would succeed),
     P-256 and Ed25519 hand-ported
     over BigInt from the interpreter, so signatures are
     byte-identical and invalid-key vs bad-signature splits match:
     off-curve/undecodable key or R returns 1, out-of-range r/s
     or s >= L returns 0 with valid=0); node crypto
     for hash/hmac/kdf/random, base64url hand-ported;
     null/negative-length/cap error codes and check order
     mirror the interpreter, incl. negative digest lengths
     hashing the empty input, hex cap overflow as 9 with the
     needed length stored, base64url unsigned cap compare,
     trailing [=] stripping and valid-prefix writes on a bad
     decode group, random failure as 6),
     fallible returns ([-> ty!]) as [status, payload] pairs with
     [?] propagation and load-from-fallible at offsets 0/8, as in
     the interpreter,
     [sa_mem_copy]/[sa_mem_free]/[sa_mem_realloc], C
     [malloc]/[free]/[realloc]/[memcpy]/[memmove]/[memset]/[memcmp]/
     [strlen], and [sa_num_*_checked] are provided with interpreter
     semantics; any other extern, and any IR form
     outside the supported set, fails loudly -- unsupported forms at
     emit time ([Emit_error] naming the instruction), unknown
     externs at run time -- never a silent fallback. *)

open Sa_types
open Syntax

exception Emit_error of string

let sanitize s =
  let b = Buffer.create (String.length s + 2) in
  String.iter
    (fun c ->
      if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
         || (c >= '0' && c <= '9') || c = '_' || c = '$'
      then Buffer.add_char b c
      else Buffer.add_char b '_')
    s;
  Buffer.contents b

let reg_name r = "r_" ^ sanitize r
let fn_name f = "f_" ^ sanitize f

let js_string s =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 0x20 || Char.code c >= 0x7f ->
          Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let runtime = {js|
const __mem = new Uint8Array(16 * 1024 * 1024);
const __dv = new DataView(__mem.buffer);
let __heap = 1024;
let __alloc = function (n) {
  n = Math.max(8, (Math.trunc(n) + 7) & ~7);
  const p = __heap;
  __heap += n;
  if (__heap > __mem.length) throw new Error("sa-js: out of memory");
  return p;
};
function __intern(bytes) {
  const p = __alloc(Math.max(1, bytes.length));
  __mem.set(bytes, p);
  return p;
}
const __decoder = new TextDecoder();
function __print(ptr, len) {
  if (typeof process !== "undefined" && process.stdout)
    process.stdout.write(Buffer.from(__mem.subarray(ptr, ptr + len)));
  else console.log(__decoder.decode(__mem.subarray(ptr, ptr + len)));
}
function __exit(code) {
  if (typeof process !== "undefined" && process.exit) process.exit(code | 0);
  throw new Error("sa-js: exit " + code);
}
function __panic(code, msg) {
  throw new Error("sa-js: panic " + code + (msg ? ": " + msg : ""));
}
let __fns = [];
function __call_indirect(fn, args) {
  const f = __fns[fn - 1];
  if (!f) throw new Error("sa-js: call_indirect target is not a function pointer");
  return f(...args);
}
function __sdiv(a, b) { if (b === 0) __panic(100, "division by zero"); return Math.trunc(a / b); }
function __srem(a, b) { if (b === 0) __panic(100, "division by zero"); return a % b; }
function __u(a) { return a < 0 ? a + 18446744073709551616 : a; }
function __udiv(a, b) { if (b === 0) __panic(100, "division by zero"); return Math.trunc(__u(a) / __u(b)); }
function __urem(a, b) { if (b === 0) __panic(100, "division by zero"); return __u(a) % __u(b); }
function __band(a, b) { return Number(BigInt(Math.trunc(a)) & BigInt(Math.trunc(b))); }
function __bor(a, b) { return Number(BigInt(Math.trunc(a)) | BigInt(Math.trunc(b))); }
function __bxor(a, b) { return Number(BigInt(Math.trunc(a)) ^ BigInt(Math.trunc(b))); }
function __bnot(a) { return Number(~BigInt(Math.trunc(a))); }
function __trunc(v, bits) {
  if (bits >= 64) return v;
  const m = 2 ** bits;
  let x = Math.trunc(v) % m;
  if (x < 0) x += m;
  return x;
}
function __sext(v, bits) {
  if (bits >= 64) return v;
  const x = __trunc(v, bits);
  return x >= 2 ** (bits - 1) ? x - 2 ** bits : x;
}
function __load(ptr, ty) {
  switch (ty) {
    case "i1": case "i8": return __dv.getInt8(ptr);
    case "u8": return __dv.getUint8(ptr);
    case "i16": return __dv.getInt16(ptr, true);
    case "u16": return __dv.getUint16(ptr, true);
    case "i32": return __dv.getInt32(ptr, true);
    case "u32": return __dv.getUint32(ptr, true);
    case "i64": return Number(__dv.getBigInt64(ptr, true));
    case "u64": case "ptr": return Number(__dv.getBigUint64(ptr, true));
    case "f32": return __dv.getFloat32(ptr, true);
    case "f64": return __dv.getFloat64(ptr, true);
    default: throw new Error("sa-js: load of unsupported type " + ty);
  }
}
function __store(ptr, ty, v) {
  switch (ty) {
    case "i1": case "i8": case "u8": __dv.setUint8(ptr, v); return;
    case "i16": case "u16": __dv.setUint16(ptr, v, true); return;
    case "i32": case "u32": __dv.setUint32(ptr, v, true); return;
    case "i64": __dv.setBigInt64(ptr, BigInt(Math.trunc(v)), true); return;
    case "u64": case "ptr":
      __dv.setBigUint64(ptr, BigInt.asUintN(64, BigInt(Math.trunc(v))), true);
      return;
    case "f32": __dv.setFloat32(ptr, v, true); return;
    case "f64": __dv.setFloat64(ptr, v, true); return;
    default: throw new Error("sa-js: store of unsupported type " + ty);
  }
}
const __alloc_sizes = new Map();
const __alloc0 = __alloc;
__alloc = function (n) { const p = __alloc0(n); __alloc_sizes.set(p, Math.max(8, (Math.trunc(n) + 7) & ~7)); return p; };
function __malloc(n) {
  if (n < 0) __panic(107, "malloc size negative");
  const p = __alloc(Math.max(1, n));
  __mem.fill(0, p, p + Math.max(0, Math.trunc(n)));
  return p;
}
function __realloc(ptr, n) {
  if (n < 0) __panic(1704, "realloc size negative");
  const p = __malloc(Math.max(1, n));
  if (ptr) {
    const old = __alloc_sizes.get(ptr) || 0;
    __mem.copyWithin(p, ptr, ptr + Math.min(old, Math.trunc(n)));
  }
  return p;
}
function __memcmp(a, b, n) {
  for (let i = 0; i < n; i++) { const d = __mem[a + i] - __mem[b + i]; if (d) return d; }
  return 0;
}
function __strlen(ptr) { let n = 0; while (__mem[ptr + n]) n++; return n; }
function __checked(op, a, b) {
  const x = BigInt(Math.trunc(a)), y = BigInt(Math.trunc(b));
  const r = op === 0 ? x + y : op === 1 ? x - y : x * y;
  if (r > 9223372036854775807n || r < -9223372036854775808n)
    __panic(9001, "arithmetic overflow");
  return Number(r);
}
function __frexp(x, expPtr) {
  if (x === 0 || !Number.isFinite(x)) { __store(expPtr, "i32", 0); return x; }
  let e = Math.floor(Math.log2(Math.abs(x))) + 1;
  let m = x / 2 ** e;
  while (Math.abs(m) >= 1) { m /= 2; e++; }
  while (Math.abs(m) < 0.5) { m *= 2; e--; }
  __store(expPtr, "i32", e);
  return m;
}
const __encoder = new TextEncoder();
const __fmt_buffers = new Map();
let __fmt_next = 1;
function __fmt_new(bytes) { const h = __fmt_next++; __fmt_buffers.set(h, bytes); return h; }
function __fmt_text(s) { return __fmt_new(__encoder.encode(s)); }
function __fmt_data(h) { const b = __fmt_buffers.get(h); return b ? __intern(b) : 0; }
function __fmt_len(h) { const b = __fmt_buffers.get(h); return b ? b.length : 0; }
function __fmt_free(h) { __fmt_buffers.delete(h); return 0; }
function __fmt_i64(v, base) {
  const x = BigInt(Math.trunc(v));
  if (base === 16) return BigInt.asUintN(64, x).toString(16);
  if (base === 8) return BigInt.asUintN(64, x).toString(8);
  return x.toString();
}
function __fmt_u64(v, base) {
  const x = BigInt.asUintN(64, BigInt(Math.trunc(v)));
  return base === 16 ? x.toString(16) : x.toString();
}
function __fmt_f64(v, prec) {
  if (Number.isNaN(v)) return "nan";
  if (v === Infinity) return "inf";
  if (v === -Infinity) return "-inf";
  return v.toFixed(Math.max(0, Math.min(100, Math.trunc(prec))));
}
function __fmt_f64_shortest(v) {
  if (Number.isNaN(v)) return "nan";
  if (v === Infinity) return "inf";
  if (v === -Infinity) return "-inf";
  const neg = Object.is(v, -0) || v < 0;
  const av = Math.abs(v);
  let etxt = av.toExponential(16);
  for (let ndig = 1; ndig <= 17; ndig++) {
    const t = av.toExponential(ndig - 1);
    if (Number(t) === av) { etxt = t; break; }
  }
  const [mant, expS] = etxt.split("e");
  const exp10 = parseInt(expS, 10);
  let digits = mant.replace(".", "");
  while (digits.length > 1 && digits.endsWith("0")) digits = digits.slice(0, -1);
  const n = digits.length;
  let body;
  if (exp10 < -4 || exp10 >= 16) {
    const frac = n > 1 ? "." + digits.slice(1) : "";
    const esign = exp10 < 0 ? "-" : "+";
    const eabs = Math.abs(exp10);
    body = digits[0] + frac + "e" + esign + (eabs < 10 ? "0" + eabs : "" + eabs);
  } else if (exp10 >= n - 1) {
    body = digits + "0".repeat(exp10 - (n - 1));
  } else if (exp10 >= 0) {
    body = digits.slice(0, exp10 + 1) + "." + digits.slice(exp10 + 1);
  } else {
    body = "0." + "0".repeat(-exp10 - 1) + digits;
  }
  if (!body.includes(".") && !body.includes("e")) body += ".0";
  return (neg ? "-" : "") + body;
}
function __fmt_into(bytes, out, cap, lenPtr) {
  __store(lenPtr, "u64", bytes.length);
  const n = Math.min(Math.trunc(cap), bytes.length);
  if (n > 0) __mem.set(bytes.subarray(0, n), out);
  return 0;
}
function __bytes(ptr, len) {
  len = Math.trunc(len);
  if (len <= 0) return new Uint8Array(0);
  ptr = Math.trunc(ptr);
  if (ptr < 0 || ptr + len > __mem.length)
    throw new Error("sa-js: string pointer out of bounds");
  return __mem.slice(ptr, ptr + len);
}
function __fold(b) { return b >= 65 && b <= 90 ? b + 32 : b; }
function __utf8_scalar(s, i) {
  if (i >= s.length) return null;
  const b0 = s[i];
  if (b0 < 0x80) return [b0, 1];
  const width = b0 >= 0xc2 && b0 <= 0xdf ? 2
    : b0 >= 0xe0 && b0 <= 0xef ? 3
    : b0 >= 0xf0 && b0 <= 0xf4 ? 4 : 0;
  if (width === 0 || i + width > s.length) return null;
  const b1 = s[i + 1];
  if (b1 < 0x80 || b1 > 0xbf) return null;
  if (width === 2) return [((b0 & 0x1f) << 6) | (b1 & 0x3f), 2];
  const b2 = s[i + 2];
  if (b2 < 0x80 || b2 > 0xbf) return null;
  if (width === 3) {
    if ((b0 === 0xe0 && b1 < 0xa0) || (b0 === 0xed && b1 >= 0xa0)) return null;
    return [((b0 & 0x0f) << 12) | ((b1 & 0x3f) << 6) | (b2 & 0x3f), 3];
  }
  const b3 = s[i + 3];
  if (b3 < 0x80 || b3 > 0xbf) return null;
  if ((b0 === 0xf0 && b1 < 0x90) || (b0 === 0xf4 && b1 >= 0x90)) return null;
  return [((b0 & 0x07) << 18) | ((b1 & 0x3f) << 12) |
          ((b2 & 0x3f) << 6) | (b3 & 0x3f), 4];
}
function __utf8_lossy_width(s, i) {
  const b0 = s[i];
  const expected = b0 >= 0xc2 && b0 <= 0xdf ? 2
    : b0 >= 0xe0 && b0 <= 0xef ? 3
    : b0 >= 0xf0 && b0 <= 0xf4 ? 4 : 1;
  let w = 1;
  while (w < expected && i + w < s.length) {
    const b = s[i + w];
    if (b < 0x80 || b > 0xbf) break;
    w++;
  }
  return w;
}
function __str_is_ascii(ptr, len) {
  try { return __bytes(ptr, len).every(b => b <= 0x7f) ? 1 : 0; }
  catch (e) { return 0; }
}
function __str_eq_ignore_case(ap, al, bp, bl) {
  try {
    const a = __bytes(ap, al), b = __bytes(bp, bl);
    if (a.length !== b.length) return 0;
    for (let i = 0; i < a.length; i++)
      if (__fold(a[i]) !== __fold(b[i])) return 0;
    return 1;
  } catch (e) { return 0; }
}
function __str_utf8_char_count(ptr, len) {
  try {
    const s = __bytes(ptr, len);
    let i = 0, acc = 0;
    while (i < s.length) {
      const r = __utf8_scalar(s, i);
      if (!r) return 0;
      i += r[1]; acc++;
    }
    return acc;
  } catch (e) { return 0; }
}
function __str_utf8_validate(ptr, len) {
  try {
    const s = __bytes(ptr, len);
    let i = 0;
    while (i < s.length) {
      const r = __utf8_scalar(s, i);
      if (!r) return 1;
      i += r[1];
    }
    return 0;
  } catch (e) { return 1; }
}
function __str_utf8_char_at(ptr, len, cidx, out) {
  __store(out, "u64", 0);
  try {
    const s = __bytes(ptr, len);
    cidx = Math.trunc(cidx);
    let i = 0, cur = 0;
    while (i < s.length) {
      const r = __utf8_scalar(s, i);
      if (!r) return 3;
      if (cur === cidx) { __store(out, "u64", r[0]); return 0; }
      i += r[1]; cur++;
    }
    return 3;
  } catch (e) { return 3; }
}
function __str_utf8_char_at_byte(ptr, len, bidx, outCp, outW) {
  __store(outCp, "u64", 0);
  __store(outW, "u64", 0);
  try {
    const s = __bytes(ptr, len);
    bidx = Math.trunc(bidx);
    if (bidx < 0) throw new Error("negative byte index");
    const r = __utf8_scalar(s, bidx);
    if (r) {
      __store(outCp, "u64", r[0]);
      __store(outW, "u64", r[1]);
      return 0;
    }
    return bidx >= s.length ? 3 : 1;
  } catch (e) { return 3; }
}
function __str_utf8_lossy_next(ptr, len, bidx, outCp, outW) {
  __store(outCp, "u64", 0);
  __store(outW, "u64", 0);
  try {
    const s = __bytes(ptr, len);
    bidx = Math.trunc(bidx);
    if (bidx < 0) throw new Error("negative byte index");
    if (bidx >= s.length) return 1;
    const r = __utf8_scalar(s, bidx);
    if (r) {
      __store(outCp, "u64", r[0]);
      __store(outW, "u64", r[1]);
    } else {
      __store(outCp, "u64", 65533);
      __store(outW, "u64", __utf8_lossy_width(s, bidx));
    }
    return 0;
  } catch (e) { return 1; }
}
function __str_utf8_char_range_at(ptr, len, cidx, outStart, outW) {
  __store(outStart, "u64", 0);
  __store(outW, "u64", 0);
  try {
    const s = __bytes(ptr, len);
    cidx = Math.trunc(cidx);
    let i = 0, cur = 0;
    while (i < s.length) {
      const r = __utf8_scalar(s, i);
      if (!r) return 3;
      if (cur === cidx) {
        __store(outStart, "u64", i);
        __store(outW, "u64", r[1]);
        return 0;
      }
      i += r[1]; cur++;
    }
    return 3;
  } catch (e) { return 3; }
}
function __is_ws(b) {
  return b === 32 || b === 9 || b === 10 || b === 13 || b === 11 || b === 12;
}
function __str_trim_start(ptr, len) {
  try {
    const s = __bytes(ptr, len);
    let i = 0;
    while (i < s.length && __is_ws(s[i])) i++;
    return i;
  } catch (e) { return 0; }
}
function __str_trim_end_len(ptr, len) {
  try {
    const s = __bytes(ptr, len);
    let e = s.length;
    while (e > 0 && __is_ws(s[e - 1])) e--;
    return e;
  } catch (e) { return 0; }
}
function __index_of(hay, ndl, from, fold) {
  const hl = hay.length, nl = ndl.length;
  const start = Math.min(from, hl);
  if (nl === 0) return start;
  if (from < 0) throw new Error("negative from");
  if (nl > hl || start > hl - nl) return -1;
  for (let i = start; i <= hl - nl; i++) {
    let ok = true;
    for (let j = 0; j < nl; j++) {
      const a = fold ? __fold(hay[i + j]) : hay[i + j];
      const b = fold ? __fold(ndl[j]) : ndl[j];
      if (a !== b) { ok = false; break; }
    }
    if (ok) return i;
  }
  return -1;
}
function __str_index_of(hp, hl, np, nl, from, fold) {
  try {
    return __index_of(__bytes(hp, hl), __bytes(np, nl),
                      Math.trunc(from), fold);
  } catch (e) { return -1; }
}
function __str_index_rel(hp, hl, np, nl, from, fold) {
  from = Math.trunc(from); hl = Math.trunc(hl);
  if (from > hl) return -1;
  try {
    const r = __index_of(__bytes(hp, hl), __bytes(np, nl), from, fold);
    return r < 0 ? -1 : r - from;
  } catch (e) { return -1; }
}
function __str_last_index_of(hp, hl, np, nl, from) {
  try {
    const hay = __bytes(hp, hl), ndl = __bytes(np, nl);
    const start = Math.min(Math.trunc(from), hay.length);
    if (ndl.length === 0) return start;
    if (ndl.length > hay.length) return -1;
    for (let i = Math.min(start, hay.length - ndl.length); i >= 0; i--) {
      let ok = true;
      for (let j = 0; j < ndl.length; j++)
        if (hay[i + j] !== ndl[j]) { ok = false; break; }
      if (ok) return i;
    }
    return -1;
  } catch (e) { return -1; }
}
function __str_last_byte(hp, hl, from, byte) {
  try {
    const hay = __bytes(hp, hl);
    byte = Math.trunc(byte) & 0xff;
    const end = Math.min(Math.trunc(from), hay.length);
    for (let i = end - 1; i >= 0; i--) if (hay[i] === byte) return i;
    return -1;
  } catch (e) { return -1; }
}
function __str_index_byte(hp, hl, from, byte) {
  from = Math.trunc(from); hl = Math.trunc(hl);
  if (from > hl) return -1;
  try {
    if (from < 0) throw new Error("negative from");
    const hay = __bytes(hp, hl);
    byte = Math.trunc(byte) & 0xff;
    for (let i = from; i < hay.length; i++)
      if (hay[i] === byte) return i - from;
    return -1;
  } catch (e) { return -1; }
}
function __str_starts_ends(hp, hl, np, nl, atStart) {
  try {
    const hay = __bytes(hp, hl), ndl = __bytes(np, nl);
    if (ndl.length > hay.length) return 0;
    const off = atStart ? 0 : hay.length - ndl.length;
    for (let j = 0; j < ndl.length; j++)
      if (hay[off + j] !== ndl[j]) return 0;
    return 1;
  } catch (e) { return 0; }
}
function __concat_bytes(parts) {
  let total = 0;
  for (const p of parts) total += p.length;
  const out = new Uint8Array(total);
  let off = 0;
  for (const p of parts) { out.set(p, off); off += p.length; }
  return out;
}
function __str_concat(ap, al, bp, bl) {
  try { return __fmt_new(__concat_bytes([__bytes(ap, al), __bytes(bp, bl)])); }
  catch (e) { return 0; }
}
function __str_from_bytes(ptr, len) {
  try { return __fmt_new(__bytes(ptr, len)); } catch (e) { return 0; }
}
function __str_case(ptr, len, upper) {
  try {
    const s = __bytes(ptr, len);
    for (let i = 0; i < s.length; i++) {
      if (upper && s[i] >= 97 && s[i] <= 122) s[i] -= 32;
      else if (!upper && s[i] >= 65 && s[i] <= 90) s[i] += 32;
    }
    return __fmt_new(s);
  } catch (e) { return 0; }
}
function __str_repeat(ptr, len, count) {
  try {
    const s = __bytes(ptr, len);
    count = Math.trunc(count);
    if (count <= 0 || s.length === 0) return __fmt_new(new Uint8Array(0));
    const out = new Uint8Array(s.length * count);
    for (let i = 0; i < count; i++) out.set(s, i * s.length);
    return __fmt_new(out);
  } catch (e) { return 0; }
}
function __str_pad(ptr, len, target, pp, pl, atStart) {
  try {
    const s = __bytes(ptr, len), pad = __bytes(pp, pl);
    target = Math.trunc(target);
    if (target <= s.length || pad.length === 0) return __fmt_new(s);
    const fillLen = target - s.length;
    const fill = new Uint8Array(fillLen);
    for (let i = 0; i < fillLen; i++) fill[i] = pad[i % pad.length];
    return __fmt_new(__concat_bytes(atStart ? [fill, s] : [s, fill]));
  } catch (e) { return 0; }
}
function __str_replace(hp, hl, np, nl, rp, rl, all) {
  try {
    const hay = __bytes(hp, hl), ndl = __bytes(np, nl), rep = __bytes(rp, rl);
    if (ndl.length === 0) {
      if (!all) return __fmt_new(__concat_bytes([rep, hay]));
      const parts = [];
      for (let i = 0; i < hay.length; i++) {
        parts.push(rep, hay.subarray(i, i + 1));
      }
      parts.push(rep);
      return __fmt_new(__concat_bytes(parts));
    }
    if (ndl.length > hay.length) return __fmt_new(hay);
    const parts = [];
    let i = 0, replaced = false;
    while (i + ndl.length <= hay.length) {
      let ok = all || !replaced;
      if (ok) {
        for (let j = 0; j < ndl.length; j++)
          if (hay[i + j] !== ndl[j]) { ok = false; break; }
      }
      if (ok) {
        parts.push(rep);
        i += ndl.length;
        replaced = true;
      } else {
        parts.push(hay.subarray(i, i + 1));
        i++;
      }
    }
    if (i < hay.length) parts.push(hay.subarray(i));
    return __fmt_new(__concat_bytes(parts));
  } catch (e) { return 0; }
}
function __str_code_point_at(ptr, len, idx) {
  try {
    const s = __bytes(ptr, len);
    idx = Math.trunc(idx);
    if (idx < 0 || idx >= s.length) return -1;
    return s[idx];
  } catch (e) { return -1; }
}
function __utf8_encode(cp) {
  if (cp < 0x80) return new Uint8Array([cp]);
  if (cp < 0x800)
    return new Uint8Array([0xc0 | (cp >> 6), 0x80 | (cp & 0x3f)]);
  if (cp < 0x10000)
    return new Uint8Array([0xe0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3f),
                           0x80 | (cp & 0x3f)]);
  return new Uint8Array([0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f),
                         0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f)]);
}
function __str_from_code_point(code) {
  code = Math.trunc(code);
  const cp = code < 0 || code > 0x10ffff ||
             (code >= 0xd800 && code <= 0xdfff) ? 0xfffd : code;
  return __fmt_new(__utf8_encode(cp));
}
function __hex_float(sign, intPart, fracPart, expPart) {
  const digits = intPart + fracPart;
  let m = 0n;
  for (const ch of digits) m = m * 16n + BigInt(parseInt(ch, 16));
  if (m === 0n) return sign * 0;
  let e = (expPart ? parseInt(expPart, 10) : 0) - 4 * fracPart.length;
  if (!Number.isFinite(e)) return e > 0 ? sign * Infinity : sign * 0;
  const bits = m.toString(2).length;
  const mag = bits - 1 + e;
  if (mag > 1024) return sign * Infinity;
  if (mag < -1076) return sign * 0;
  /* Round m * 2^e to the nearest double, ties to even, exactly. */
  let shift = bits - 53;
  if (mag < -1022) shift = bits - 53 + (-1022 - mag);
  let kept, sticky = false;
  if (shift > 0) {
    const dropped = m & ((1n << BigInt(shift)) - 1n);
    kept = m >> BigInt(shift);
    const half = 1n << BigInt(shift - 1);
    sticky = dropped > half || (dropped === half && (kept & 1n) === 1n);
    if (sticky) kept += 1n;
    e += shift;
  } else {
    kept = m << BigInt(-shift);
    e += shift;
  }
  return sign * Number(kept) * 2 ** e;
}
function __parse_float(ptr, len) {
  try {
    const bytes = __bytes(ptr, len);
    let s = "";
    for (const b of bytes) {
      if (b >= 0x80) return 0;
      s += String.fromCharCode(b);
    }
    s = s.replace(/^[ \t\n\r]+|[ \t\n\r]+$/g, "").replace(/_/g, "");
    let m = /^([+-]?)(inf|infinity)$/i.exec(s);
    if (m) return (m[1] === "-" ? -1 : 1) * Infinity;
    m = /^([+-]?)nan(\([0-9a-zA-Z]*\))?$/i.exec(s);
    if (m) return m[1] === "-" ? -NaN : NaN;
    m = /^([+-]?)0[xX](?:([0-9a-fA-F]+)(?:\.([0-9a-fA-F]*))?|\.([0-9a-fA-F]+))(?:[pP]([+-]?[0-9]+))?$/.exec(s);
    if (m) {
      const sign = m[1] === "-" ? -1 : 1;
      return __hex_float(sign, m[2] || "", m[3] !== undefined ? m[3] : (m[4] || ""), m[5]);
    }
    if (/^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$/.test(s))
      return Number(s);
    return 0;
  } catch (e) { return 0; }
}
function __unicode_normalize(ptr, len, form, out, cap) {
  len = Math.trunc(len);
  if (len <= 0) return 0;
  const bytes = __bytes(ptr, len);
  form = Math.trunc(form);
  if (form < 0 || form > 3)
    __panic(1402, "sa_unicode_normalize: invalid form code");
  let s;
  try {
    s = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  } catch (e) {
    __panic(1402, "sa_unicode_normalize: invalid UTF-8 input");
  }
  const encoded = __encoder.encode(
    s.normalize(["NFC", "NFD", "NFKC", "NFKD"][form]));
  if (Math.trunc(cap) >= encoded.length && Math.trunc(out) !== 0)
    __mem.set(encoded, Math.trunc(out));
  return encoded.length;
}
const __bytes_buffers = new Map();
let __bytes_next = 1;
function __bytes_buffer_new() {
  const h = __bytes_next++;
  __bytes_buffers.set(h, new Uint8Array(0));
  return h;
}
function __bytes_buffer_append(h, ptr, len) {
  const cur = __bytes_buffers.get(Math.trunc(h));
  if (cur === undefined) return 2;
  try {
    __bytes_buffers.set(Math.trunc(h),
                        __concat_bytes([cur, __bytes(ptr, len)]));
    return 0;
  } catch (e) { return 1; }
}
function __bytes_buffer_append_byte(h, b) {
  const cur = __bytes_buffers.get(Math.trunc(h));
  if (cur === undefined) return 2;
  __bytes_buffers.set(Math.trunc(h),
                      __concat_bytes([cur, new Uint8Array([Math.trunc(b) & 0xff])]));
  return 0;
}
function __bytes_buffer_data(h) {
  const cur = __bytes_buffers.get(Math.trunc(h));
  return cur && cur.length > 0 ? __intern(cur) : 0;
}
function __bytes_buffer_len(h) {
  const cur = __bytes_buffers.get(Math.trunc(h));
  return cur ? cur.length : 0;
}
function __bytes_buffer_clear(h) {
  if (!__bytes_buffers.has(Math.trunc(h))) return 2;
  __bytes_buffers.set(Math.trunc(h), new Uint8Array(0));
  return 0;
}
function __bytes_buffer_free(h) {
  return __bytes_buffers.delete(Math.trunc(h)) ? 0 : 2;
}
let __last_error = 0;
function __finish(c) { __last_error = c; return c; }
function __fmt_write_to(h, wh) {
  const b = __fmt_buffers.get(Math.trunc(h));
  if (!b) return 2;
  if (wh === 1 || wh === 2) {
    const stream = (typeof process !== "undefined")
      ? (wh === 1 ? process.stdout : process.stderr) : null;
    if (stream) stream.write(b);
    else console.log(__decoder.decode(b));
    return 0;
  }
  return 2;
}
function __fdiv(a, b) { return Math.floor(a / b); }
function __fmod(a, b) { return a - Math.floor(a / b) * b; }
function __civil(ms) {
  ms = Math.trunc(ms);
  let days = __fdiv(ms, 86400000);
  let dayMs = __fmod(ms, 86400000);
  if (dayMs < 0) { dayMs += 86400000; days -= 1; }
  const z = days + 719468;
  const era = __fdiv(z, 146097);
  const doe = z - era * 146097;
  const yoe = __fdiv(doe - __fdiv(doe, 1460) + __fdiv(doe, 36524)
                     - __fdiv(doe, 146096), 365);
  const y = yoe + era * 400;
  const doy = doe - (365 * yoe + __fdiv(yoe, 4) - __fdiv(yoe, 100));
  const mp = __fdiv(5 * doy + 2, 153);
  const day = doy - __fdiv(153 * mp + 2, 5) + 1;
  const month = mp < 10 ? mp + 3 : mp - 9;
  const year = month <= 2 ? y + 1 : y;
  const hour = __fdiv(dayMs, 3600000);
  const minute = __fdiv(__fmod(dayMs, 3600000), 60000);
  const second = __fdiv(__fmod(dayMs, 60000), 1000);
  const milli = __fmod(dayMs, 1000);
  return [year, month, day, hour, minute, second, milli, days];
}
function __days_from_civil(yIn, mIn, d) {
  const y = mIn <= 2 ? yIn - 1 : yIn;
  const era = __fdiv(y, 400);
  const yoe = y - era * 400;
  const mp = __fmod(mIn - 3, 12);
  const doy = __fdiv(153 * mp + 2, 5) + d - 1;
  const doe = yoe * 365 + __fdiv(yoe, 4) - __fdiv(yoe, 100) + doy;
  return era * 146097 + doe - 719468;
}
function __pad_num(v, width) {
  const neg = v < 0;
  const digits = String(Math.abs(v));
  const cur = digits.length + (neg ? 1 : 0);
  const zeros = cur < width ? "0".repeat(width - cur) : "";
  return neg ? "-" + zeros + digits : zeros + digits;
}
function __iso_from_ms(ms) {
  const c = __civil(ms);
  return __pad_num(c[0], 4) + "-" + __pad_num(c[1], 2) + "-"
    + __pad_num(c[2], 2) + "T" + __pad_num(c[3], 2) + ":"
    + __pad_num(c[4], 2) + ":" + __pad_num(c[5], 2) + "."
    + __pad_num(c[6], 3) + "Z";
}
function __parse_iso(s) {
  const n = s.length;
  let pos = 0;
  function take(k) {
    if (pos + k > n) return null;
    let v = 0;
    for (let i = 0; i < k; i++) {
      const c = s[pos + i];
      if (c < "0" || c > "9") return null;
      v = v * 10 + (c.charCodeAt(0) - 48);
    }
    pos += k;
    return v;
  }
  function expect(ch) {
    if (pos < n && s[pos] === ch) { pos++; return true; }
    return false;
  }
  const year = take(4);
  const month = expect("-") ? take(2) : null;
  if (year === null || month === null) return null;
  const day = expect("-") ? take(2) : null;
  if (day === null) return null;
  let hour = 0, minute = 0, second = 0, milli = 0, offsetMin = 0;
  let bad = false;
  if (pos < n) {
    const c = s[pos];
    if (c === "Z" || c === "z" || c === "+" || c === "-") { /* offset next */ }
    else if (c !== "T" && c !== "t" && c !== " ") bad = true;
    else {
      pos++;
      const h = take(2);
      if (h !== null && expect(":")) {
        hour = h;
        const mi = take(2);
        if (mi !== null && expect(":")) {
          minute = mi;
          const sec = take(2);
          if (sec !== null) {
            second = sec;
            if (pos < n && s[pos] === ".") {
              pos++;
              const fstart = pos;
              while (pos < n && s[pos] >= "0" && s[pos] <= "9") pos++;
              const flen = pos - fstart;
              if (flen === 0 || flen > 3) bad = true;
              else {
                let f = 0;
                for (let i = fstart; i < pos; i++)
                  f = f * 10 + (s[i].charCodeAt(0) - 48);
                milli = flen === 1 ? f * 100 : flen === 2 ? f * 10 : f;
              }
            }
          } else bad = true;
        } else bad = true;
      } else bad = true;
    }
  }
  if (bad) return null;
  if (pos < n) {
    const c = s[pos];
    if (c === "Z" || c === "z") pos++;
    else if (c === "+" || c === "-") {
      const neg = c === "-";
      pos++;
      const oh = take(2);
      if (oh !== null && expect(":")) {
        const om = take(2);
        if (om !== null && oh <= 23 && om <= 59) {
          const v = oh * 60 + om;
          offsetMin = neg ? -v : v;
        } else bad = true;
      } else bad = true;
    } else bad = true;
    if (bad || pos !== n) return null;
  }
  if (month < 1 || month > 12) return null;
  const leap = __fmod(year, 4) === 0
    && (__fmod(year, 100) !== 0 || __fmod(year, 400) === 0);
  const dim = [31, leap ? 29 : 28, 31, 30, 31, 30,
               31, 31, 30, 31, 30, 31][month - 1];
  if (day < 1 || day > dim || hour > 23 || minute > 59 || second > 59)
    return null;
  const days = __days_from_civil(year, month, day);
  const total = ((days * 86400 + hour * 3600 + minute * 60 + second) * 1000)
    + milli;
  return total - offsetMin * 60000;
}
function __time_parse_iso(ptr, len, out) {
  if (!out) return __finish(1);
  __store(out, "i64", 0);
  if (!ptr && len !== 0) return __finish(1);
  const bytes = __bytes(ptr, len);
  let s = "";
  for (let i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i]);
  const ms = __parse_iso(s);
  if (ms === null) { __store(out, "i64", 0); return __finish(1); }
  __store(out, "i64", ms);
  return __finish(0);
}
function __time_set_field(ms, field, value) {
  ms = Math.trunc(ms); value = Math.trunc(value);
  const c = __civil(ms);
  let y = c[0], mo = c[1], d = c[2];
  let tod = c[3] * 3600000 + c[4] * 60000 + c[5] * 1000 + c[6];
  switch (Math.trunc(field)) {
    case 0: y = value; break;
    case 1: {
      const tm = c[0] * 12 + value;
      y = __fdiv(tm, 12); mo = __fmod(tm, 12) + 1;
      break;
    }
    case 2: d = value; break;
    case 3: tod = value * 3600000 + __fmod(tod, 3600000); break;
    case 4:
      tod = tod - __fmod(tod, 3600000) + value * 60000 + __fmod(tod, 60000);
      break;
    case 5:
      tod = tod - __fmod(tod, 60000) + value * 1000 + __fmod(tod, 1000);
      break;
    case 6: tod = tod - __fmod(tod, 1000) + value; break;
    default: return ms;
  }
  const tm = y * 12 + (mo - 1);
  const y2 = __fdiv(tm, 12);
  const m2 = __fmod(tm, 12) + 1;
  const days = __days_from_civil(y2, m2, 1) + (d - 1);
  const totalDays = days + __fdiv(tod, 86400000);
  const todNorm = tod - __fdiv(tod, 86400000) * 86400000;
  return totalDays * 86400000 + todNorm;
}
function __time_format_utc(ms, fmtId) {
  const c = __civil(ms);
  const weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                  "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const wd = weekdays[__fmod(c[7] + 4, 7)];
  const mon = months[c[1] - 1];
  const p2 = (v) => __pad_num(v, 2);
  const p4 = (v) => {
    const str = String(v);
    return str.length >= 4 ? str : "0".repeat(4 - str.length) + str;
  };
  switch (Math.trunc(fmtId)) {
    case 0:
      return wd + " " + mon + " " + p2(c[2]) + " " + p4(c[0]) + " "
        + p2(c[3]) + ":" + p2(c[4]) + ":" + p2(c[5])
        + " GMT+0000 (Coordinated Universal Time)";
    case 1:
      return wd + " " + mon + " " + p2(c[2]) + " " + p4(c[0]);
    case 2:
      return p2(c[3]) + ":" + p2(c[4]) + ":" + p2(c[5])
        + " GMT+0000 (Coordinated Universal Time)";
    case 3:
      return wd + ", " + p2(c[2]) + " " + mon + " " + p4(c[0]) + " "
        + p2(c[3]) + ":" + p2(c[4]) + ":" + p2(c[5]) + " GMT";
    default: return "";
  }
}
function __sleep_ms_total(ms) {
  let remaining = ms;
  while (remaining > 0) {
    const chunk = Math.min(remaining, 3600000);
    try {
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, chunk);
    } catch (e) {
      const end = performance.now() + chunk;
      while (performance.now() < end) { /* busy wait fallback */ }
    }
    remaining -= chunk;
  }
}
function __time_sleep_ms(v) {
  if (v < 0 || v > 18446744073709) return __finish(1);
  __sleep_ms_total(v);
  return __finish(0);
}
function __time_sleep_ns(v) {
  __sleep_ms_total(__u(v) / 1000000);
  return __finish(0);
}
function __time_utc_now(out) {
  if (!out) return __finish(1);
  const nowMs = Date.now();
  const c = __civil(nowMs);
  __store(out, "i64", nowMs);
  __dv.setBigInt64(out + 8, BigInt(nowMs) * 1000000n, true);
  __store(out + 16, "u16", c[0]);
  __store(out + 18, "u8", c[1]);
  __store(out + 19, "u8", c[2]);
  __store(out + 20, "u8", c[3]);
  __store(out + 21, "u8", c[4]);
  __store(out + 22, "u8", c[5]);
  __store(out + 24, "u16", c[6]);
  return __finish(0);
}
function __time_buffer_free(h) {
  return __finish(__fmt_buffers.delete(Math.trunc(h)) ? 0 : 2);
}
const __env_overrides = new Map();
function __env_base() {
  return (typeof process !== "undefined" && process.env) ? process.env : {};
}
function __env_lookup(k) {
  if (__env_overrides.has(k)) return __env_overrides.get(k);
  const e = __env_base();
  return Object.prototype.hasOwnProperty.call(e, k) ? String(e[k]) : null;
}
function __env_str(ptr, len) {
  const b = __bytes(ptr, len);
  let out = "";
  for (let i = 0; i < b.length; i++) out += String.fromCharCode(b[i]);
  return out;
}
function __env_key_ok(k) {
  return k !== "" && !k.includes("\0") && !k.includes("=");
}
function __env_get(ptr, len) {
  const k = __env_str(ptr, len);
  if (!__env_key_ok(k)) return 0;
  const v = __env_lookup(k);
  return v === null ? 0 : __fmt_text(v);
}
function __env_has(ptr, len) {
  const k = __env_str(ptr, len);
  if (!__env_key_ok(k)) return 1;
  return __env_lookup(k) === null ? 3 : 0;
}
function __env_set_var(kp, kl, vp, vl) {
  const k = __env_str(kp, kl);
  if (!__env_key_ok(k)) return 1;
  __env_overrides.set(k, __env_str(vp, vl));
  return 0;
}
function __env_remove_var(ptr, len) {
  const k = __env_str(ptr, len);
  if (!__env_key_ok(k)) return 1;
  __env_overrides.set(k, null);
  return 0;
}
function __env_current_dir() {
  let d = "";
  try { d = process.cwd(); } catch (e) { d = ""; }
  return __fmt_text(d);
}
function __env_set_current_dir(ptr, len) {
  try { process.chdir(__env_str(ptr, len)); return 0; }
  catch (e) { return 3; }
}
function __env_temp_dir() {
  for (const k of ["TMPDIR", "TMP", "TEMP"]) {
    const v = __env_lookup(k);
    if (v !== null && v !== "") return __fmt_text(v);
  }
  return __fmt_text("/tmp");
}
function __env_current_exe() {
  const x = (typeof process !== "undefined" && process.execPath)
    ? process.execPath : "";
  return __fmt_text(x);
}
function __env_home_dir() {
  const v = __env_lookup("HOME");
  return v === null ? 0 : __fmt_text(v);
}
function __json_escape(s) {
  let out = "\"";
  for (let i = 0; i < s.length; i++) {
    const c = s[i], code = s.charCodeAt(i);
    if (c === "\"") out += "\\\"";
    else if (c === "\\") out += "\\\\";
    else if (c === "\n") out += "\\n";
    else if (c === "\r") out += "\\r";
    else if (c === "\t") out += "\\t";
    else if (code < 0x20)
      out += "\\u" + code.toString(16).padStart(4, "0");
    else out += c;
  }
  return out + "\"";
}
function __json_str_array(parts) {
  return "[" + parts.map(__json_escape).join(",") + "]";
}
function __env_args() {
  return (typeof process !== "undefined" && process.argv)
    ? process.argv.slice() : [];
}
function __env_args_json() { return __fmt_text(__json_str_array(__env_args())); }
function __env_argc() { return __env_args().length; }
function __env_vars_json() {
  const base = [];
  const seen = new Set();
  for (const [k, raw] of Object.entries(__env_base())) {
    if (k === "") continue;
    seen.add(k);
    if (__env_overrides.has(k)) {
      const v = __env_overrides.get(k);
      if (v !== null) base.push([k, v]);
    } else base.push([k, String(raw)]);
  }
  for (const [k, v] of __env_overrides) {
    if (v !== null && !seen.has(k)) base.push([k, v]);
  }
  const body = base.map(([k, v]) =>
    "{\"key\":" + __json_escape(k) + ",\"value\":" + __json_escape(v) + "}"
  ).join(",");
  return __fmt_text("[" + body + "]");
}
function __env_split_paths(ptr, len) {
  return __fmt_text(__json_str_array(__env_str(ptr, len).split(":")));
}
function __parse_json_str_array(s) {
  const n = s.length;
  let pos = 0;
  const skipWs = () => {
    while (pos < n && " \t\n\r".includes(s[pos])) pos++;
  };
  function parseString() {
    if (pos >= n || s[pos] !== "\"") return null;
    pos++;
    let out = "";
    while (pos < n) {
      const c = s[pos];
      if (c === "\"") { pos++; return out; }
      if (c === "\\") {
        pos++;
        if (pos >= n) return null;
        const e = s[pos];
        if (e === "\"") out += "\"";
        else if (e === "\\") out += "\\";
        else if (e === "/") out += "/";
        else if (e === "b") out += "\b";
        else if (e === "f") out += "\f";
        else if (e === "n") out += "\n";
        else if (e === "r") out += "\r";
        else if (e === "t") out += "\t";
        else if (e === "u") {
          if (pos + 4 >= n) return null;
          const hex = s.slice(pos + 1, pos + 5);
          if (!/^[0-9a-fA-F]{4}$/.test(hex)) return null;
          let cp = parseInt(hex, 16);
          pos += 4;
          if (cp >= 0xd800 && cp <= 0xdbff && pos + 6 < n
              && s[pos + 1] === "\\" && s[pos + 2] === "u") {
            const hex2 = s.slice(pos + 3, pos + 7);
            const cp1 = /^[0-9a-fA-F]{4}$/.test(hex2)
              ? parseInt(hex2, 16) : -1;
            if (cp1 >= 0xdc00 && cp1 <= 0xdfff) {
              pos += 6;
              cp = 0x10000 + ((cp - 0xd800) << 10) + (cp1 - 0xdc00);
            }
          }
          out += String.fromCodePoint(cp);
        } else return null;
        pos++;
      } else { out += c; pos++; }
    }
    return null;
  }
  skipWs();
  if (pos >= n || s[pos] !== "[") return null;
  pos++;
  skipWs();
  const acc = [];
  for (;;) {
    if (pos < n && s[pos] === "]") { pos++; return acc; }
    const item = parseString();
    if (item === null) return null;
    acc.push(item);
    skipWs();
    if (pos < n && s[pos] === ",") { pos++; skipWs(); }
    else if (pos < n && s[pos] === "]") { pos++; return acc; }
    else return null;
  }
}
function __env_join_paths(ptr, len) {
  const parts = __parse_json_str_array(__env_str(ptr, len));
  if (parts === null) return 0;
  if (parts.some(x => x.includes("\0"))) return 0;
  return __fmt_text(parts.join(":"));
}
function __env_xdg_home(key, subdir) {
  const v = __env_lookup(key);
  if (v !== null && v !== "") return __fmt_text(v);
  const home = __env_lookup("HOME");
  if (home === null) return 0;
  const h = home === "" ? "/" : home;
  return __fmt_text(h.endsWith("/") ? h + subdir : h + "/" + subdir);
}
function __env_xdg_dirs(key, dflt) {
  const v = __env_lookup(key);
  return __fmt_text(v !== null && v !== "" ? v : dflt);
}
function __env_buffer_free(h) {
  __fmt_buffers.delete(Math.trunc(h));
  return 0;
}
let __fs = undefined;
function __node_fs() {
  if (__fs !== undefined) return __fs;
  __fs = null;
  try {
    if (typeof process !== "undefined" && process.getBuiltinModule)
      __fs = process.getBuiltinModule("node:fs");
    else if (typeof require !== "undefined") __fs = require("node:fs");
  } catch (e) { __fs = null; }
  return __fs;
}
let __cp = undefined;
function __node_cp() {
  if (__cp !== undefined) return __cp;
  __cp = null;
  try {
    if (typeof process !== "undefined" && process.getBuiltinModule)
      __cp = process.getBuiltinModule("node:child_process");
    else if (typeof require !== "undefined")
      __cp = require("node:child_process");
  } catch (e) { __cp = null; }
  return __cp;
}
function __io_stream_write(h, bytes) {
  if (typeof process !== "undefined" && process.stdout) {
    (h === 3 ? process.stderr : process.stdout).write(bytes);
  } else console.log(__decoder.decode(bytes));
}
function __io_write(h, ptr, len, outPtr, all) {
  h = Math.trunc(h);
  const data = __bytes(ptr, len);
  if (h < 1 || h > 3) return 2;
  __io_stream_write(h, data);
  if (!all && outPtr >= 0) __store(outPtr, "u64", Math.trunc(len));
  return 0;
}
function __io_read_some(cap) {
  const fs = __node_fs();
  if (!fs) throw new Error("sa-js: sa_io_read needs node fs (stdin)");
  const buf = Buffer.alloc(cap);
  let n = 0;
  try { n = fs.readSync(0, buf, 0, cap, null); } catch (e) { n = 0; }
  return buf.subarray(0, n);
}
function __io_read(h, ptr, cap, outPtr) {
  if (Math.trunc(h) !== 1) return 2;
  cap = Math.trunc(cap);
  if (cap < 0) throw new Error("sa-js: sa_io_read negative capacity");
  const data = cap === 0 ? new Uint8Array(0) : __io_read_some(cap);
  if (data.length > 0) __mem.set(data, Math.trunc(ptr));
  if (outPtr >= 0) __store(outPtr, "u64", data.length);
  return 0;
}
function __io_read_exact(h, ptr, len) {
  if (Math.trunc(h) !== 1) return 2;
  len = Math.trunc(len);
  const parts = [];
  let got = 0;
  while (got < len) {
    const data = __io_read_some(len - got);
    if (data.length <= 0) return 6;
    parts.push(data);
    got += data.length;
  }
  let off = Math.trunc(ptr);
  for (const p of parts) { __mem.set(p, off); off += p.length; }
  return 0;
}
function __io_read_line(h, maxb, outPtr) {
  if (Math.trunc(h) !== 1) return 2;
  maxb = Math.trunc(maxb);
  const parts = [];
  let total = 0;
  while (total < maxb) {
    const data = __io_read_some(1);
    if (data.length <= 0) break;
    parts.push(data[0]);
    total++;
    if (data[0] === 10) break;
  }
  __store(outPtr, "u64", __fmt_new(Uint8Array.from(parts)));
  return 0;
}
function __io_close(h) {
  h = Math.trunc(h);
  return h >= 1 && h <= 3 ? 0 : 2;
}
function __io_writev_all(h, base, count, stride) {
  h = Math.trunc(h); count = Math.trunc(count); stride = Math.trunc(stride);
  if (h < 1 || h > 3 || stride < 16) return 2;
  for (let i = 0; i < count; i++) {
    const off = Math.trunc(base) + i * stride;
    const pv = __load(off, "ptr");
    const len = __load(off + 8, "u64");
    if (h === 2 || h === 3) __io_stream_write(h, __bytes(pv, len));
  }
  return 0;
}
function __io_writev_pairs(h, base, baseLen, pairs, count) {
  h = Math.trunc(h); baseLen = Math.trunc(baseLen); count = Math.trunc(count);
  if (h < 1 || h > 3) return 6;
  try {
    const data = __bytes(base, baseLen);
    for (let i = 0; i < count; i++) {
      let lo = __load(Math.trunc(pairs) + i * 16, "i64");
      let hi = __load(Math.trunc(pairs) + i * 16 + 8, "i64");
      lo = Math.max(0, lo);
      hi = Math.min(baseLen, hi);
      if (lo < hi && (h === 2 || h === 3))
        __io_stream_write(h, data.subarray(lo, hi));
    }
    return 0;
  } catch (e) { return 6; }
}
function __fallible_wrap(v) { return Array.isArray(v) ? v : [0, v]; }
function __exit_code(v) {
  if (Array.isArray(v)) return v[0] !== 0 ? v[0] : __exit_code(v[1]);
  return typeof v === "number" ? v : 0;
}
const __fs_files = new Map();
const __fs_metas = new Map();
const __fs_entries = new Map();
let __fs_next = 1000000;
function __fs_need() {
  const fs = __node_fs();
  if (!fs) throw new Error("sa-js: sa_fs_* needs node fs");
  return fs;
}
function __fs_err(e) {
  switch (e && e.code) {
    case "ENOENT": return 3;
    case "EACCES": case "EPERM": return 4;
    case "EINVAL": case "EFAULT": return 1;
    case "EBADF": return 2;
    case "ENOMEM": return 5;
    default: return 6;
  }
}
function __fs_path(ptr, len) { return __decoder.decode(__bytes(ptr, len)); }
function __fs_file_open(ptr, len, flags) {
  const fs = __fs_need();
  flags = Math.trunc(flags);
  const read = (flags & 1) !== 0;
  const write = (flags & 2) !== 0;
  const append = (flags & 16) !== 0;
  const wantsWrite = write || append;
  const c = fs.constants;
  let fl = read && wantsWrite ? c.O_RDWR : wantsWrite ? c.O_WRONLY : c.O_RDONLY;
  if (flags & 4) fl |= c.O_CREAT;
  if (flags & 8) fl |= c.O_TRUNC;
  if (append) fl |= c.O_APPEND;
  try {
    const path = __fs_path(ptr, len);
    const fd = fs.openSync(path, fl, 0o666);
    const h = __fs_next++;
    __fs_files.set(h, { fd: fd, path: path, pos: 0, append: append });
    return h;
  } catch (e) { return __fs_err(e); }
}
function __fs_file_create(ptr, len) {
  const fs = __fs_need();
  try {
    const fd = fs.openSync(__fs_path(ptr, len),
      fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_TRUNC, 0o666);
    fs.closeSync(fd);
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __fs_file_close(h) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  __fs_files.delete(Math.trunc(h));
  if (e.proc) { __proc_stream_close_entry(e); return 0; }
  if (e.netId !== undefined) { __net_cmd("close " + e.netId); return 0; }
  __fd_pos.delete(e.fd);
  try { __fs_need().closeSync(e.fd); } catch (err) {}
  return 0;
}
function __fs_file_read(h, ptr, cap) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc) return __proc_stream_read(e, ptr, cap, -1, false);
  if (e.netId !== undefined) {
    cap = Math.trunc(cap);
    if (cap <= 0) return 0;
    const data = __net_entry_read(e.netId, cap);
    if (data === null) return 6;
    if (data.length > 0) {
      try { __mem.set(data, Math.trunc(ptr)); } catch (err) { return 6; }
    }
    return 0;
  }
  cap = Math.trunc(cap);
  if (cap <= 0) return 0;
  try {
    const buf = Buffer.alloc(cap);
    const n = __fs_need().readSync(e.fd, buf, 0, cap, e.pos);
    if (n > 0) { __mem.set(buf.subarray(0, n), Math.trunc(ptr)); e.pos += n; }
    return 0;
  } catch (err) { return __fs_err(err); }
}
function __fs_file_read_exact(h, ptr, len) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc) return __proc_stream_read_exact(e, ptr, len);
  if (e.netId !== undefined) {
    len = Math.trunc(len);
    if (len < 0) return 6;
    const buf = Buffer.alloc(len);
    let got = 0;
    while (got < len) {
      const data = __net_entry_read(e.netId, len - got);
      if (data === null || data.length === 0) return 6;
      buf.set(data, got);
      got += data.length;
    }
    if (len > 0) {
      try { __mem.set(buf, Math.trunc(ptr)); } catch (err) { return 6; }
    }
    return 0;
  }
  len = Math.trunc(len);
  if (len < 0) return 6;
  try {
    const buf = Buffer.alloc(len);
    let got = 0;
    while (got < len) {
      const n = __fs_need().readSync(e.fd, buf, got, len - got, e.pos + got);
      if (n <= 0) return 6;
      got += n;
    }
    if (len > 0) __mem.set(buf, Math.trunc(ptr));
    e.pos += len;
    return 0;
  } catch (err) { return 6; }
}
function __fs_file_write(h, ptr, len) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc) return __proc_stream_write(e, ptr, len, -1, false);
  if (e.netId !== undefined) {
    len = Math.trunc(len);
    if (len < 0) return 6;
    let data;
    try { data = __bytes(ptr, len); } catch (err) { return 6; }
    return __net_entry_write_all(e.netId, data) === null ? 6 : 0;
  }
  len = Math.trunc(len);
  if (len < 0) return 6;
  try {
    const data = __bytes(ptr, len);
    let sent = 0;
    while (sent < len) {
      const n = e.append
        ? __fs_need().writeSync(e.fd, data, sent, len - sent, null)
        : __fs_need().writeSync(e.fd, data, sent, len - sent, e.pos + sent);
      if (n <= 0) return 6;
      sent += n;
    }
    e.pos = e.append ? __fs_need().fstatSync(e.fd).size : e.pos + len;
    return 0;
  } catch (err) { return 6; }
}
function __fs_file_sync(h) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc || e.netId !== undefined) return 6;
  try { __fs_need().fsyncSync(e.fd); return 0; } catch (err) { return 6; }
}
function __fs_file_truncate(h, size) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.path === "") return 6;
  try { __fs_need().truncateSync(e.path, Math.trunc(size)); return 0; }
  catch (err) { return __fs_err(err); }
}
function __fs_file_seek(h, whence, offset) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc || e.netId !== undefined) {
    whence = Math.trunc(whence);
    return whence >= 0 && whence <= 2 ? 6 : 1;
  }
  whence = Math.trunc(whence); offset = Math.trunc(offset);
  let base;
  if (whence === 0) base = 0;
  else if (whence === 1) base = e.pos;
  else if (whence === 2) {
    try { base = __fs_need().fstatSync(e.fd).size; }
    catch (err) { return __fs_err(err); }
  } else return 1;
  const np = base + offset;
  if (np < 0) return 1;
  e.pos = np;
  return 0;
}
function __fs_meta_of(path) {
  const st = __fs_need().lstatSync(path, { bigint: true });
  const mode = Number(st.mode);
  return {
    size: Number(st.size), perm: mode & 0o7777,
    uid: Number(st.uid), gid: Number(st.gid),
    ino: Number(st.ino), nlink: Number(st.nlink),
    dev: Number(st.dev), rdev: 0,
    blksize: Number(st.blksize), blocks: Number(st.blocks),
    atimeNs: st.atimeNs, mtimeNs: st.mtimeNs, ctimeNs: st.ctimeNs,
    isFile: st.isFile(), isDir: st.isDirectory(),
    isSymlink: st.isSymbolicLink(), isFifo: st.isFIFO(),
    isSocket: st.isSocket(), isBlock: st.isBlockDevice(),
    isChar: st.isCharacterDevice()
  };
}
function __fs_metadata(ptr, len) {
  try {
    const m = __fs_meta_of(__fs_path(ptr, len));
    const h = __fs_next++;
    __fs_metas.set(h, m);
    return [0, h];
  } catch (e) { return [__fs_err(e), 0]; }
}
function __fs_metadata_json(ptr, len) {
  try {
    const m = __fs_meta_of(__fs_path(ptr, len));
    const ms = function (ns) { return Number(ns / 1000000n); };
    const json = "{\"createdAtMs\":" + ms(m.ctimeNs)
      + ",\"isDirectory\":" + m.isDir
      + ",\"isFile\":" + m.isFile
      + ",\"isSymlink\":" + m.isSymlink
      + ",\"modifiedAtMs\":" + ms(m.mtimeNs)
      + ",\"accessedAtMs\":" + ms(m.atimeNs)
      + ",\"changedAtMs\":" + ms(m.ctimeNs)
      + ",\"size\":" + m.size
      + ",\"mode\":" + m.perm
      + ",\"uid\":" + m.uid
      + ",\"gid\":" + m.gid
      + ",\"dev\":" + m.dev
      + ",\"ino\":" + m.ino
      + ",\"nlink\":" + m.nlink
      + ",\"rdev\":" + m.rdev
      + ",\"blksize\":" + m.blksize
      + ",\"blocks\":" + m.blocks + "}";
    return [0, __fmt_text(json)];
  } catch (e) { return [__fs_err(e), 0]; }
}
function __ns_sec(ns) {
  const q = ns / 1000000000n;
  return Number(ns % 1000000000n < 0n ? q - 1n : q);
}
function __ns_nsec(ns) {
  const r = ns % 1000000000n;
  return Number(r < 0n ? r + 1000000000n : r);
}
function __fs_meta_field(h, field) {
  const m = __fs_metas.get(Math.trunc(h));
  if (!m) return 0;
  switch (field) {
    case "is_file": return m.isFile ? 1 : 0;
    case "is_directory": return m.isDir ? 1 : 0;
    case "is_symlink": return m.isSymlink ? 1 : 0;
    case "is_block_device": return m.isBlock ? 1 : 0;
    case "is_char_device": return m.isChar ? 1 : 0;
    case "is_fifo": return m.isFifo ? 1 : 0;
    case "is_socket": return m.isSocket ? 1 : 0;
    case "len": return m.size;
    case "mode": return m.perm;
    case "uid": return m.uid;
    case "gid": return m.gid;
    case "ino": return m.ino;
    case "dev": return m.dev;
    case "nlink": return m.nlink;
    case "rdev": return m.rdev;
    case "blksize": return m.blksize;
    case "blocks": return m.blocks;
    case "modified_ms": return Number(m.mtimeNs / 1000000n);
    case "created_ms": case "changed_ms": return Number(m.ctimeNs / 1000000n);
    case "accessed_ms": return Number(m.atimeNs / 1000000n);
    case "st_atime": return __ns_sec(m.atimeNs);
    case "st_atime_nsec": return __ns_nsec(m.atimeNs);
    case "st_mtime": return __ns_sec(m.mtimeNs);
    case "st_mtime_nsec": return __ns_nsec(m.mtimeNs);
    case "st_ctime": return __ns_sec(m.ctimeNs);
    case "st_ctime_nsec": return __ns_nsec(m.ctimeNs);
    default: return 0;
  }
}
function __fs_metadata_free(h) {
  __fs_metas.delete(Math.trunc(h));
  return 0;
}
function __fs_read_capped(ptr, len, maxb) {
  const fs = __fs_need();
  maxb = Math.trunc(maxb);
  const fd = fs.openSync(__fs_path(ptr, len), fs.constants.O_RDONLY, 0);
  try {
    const parts = [];
    let total = 0;
    while (total < maxb) {
      const want = Math.min(8192, maxb - total);
      const buf = Buffer.alloc(want);
      const n = fs.readSync(fd, buf, 0, want, null);
      if (n <= 0) break;
      parts.push(buf.subarray(0, n));
      total += n;
    }
    const out = new Uint8Array(total);
    let off = 0;
    for (const p of parts) { out.set(p, off); off += p.length; }
    return out;
  } finally { try { fs.closeSync(fd); } catch (e) {} }
}
function __fs_read_file(ptr, len, maxb, kind) {
  try {
    const content = __fs_read_capped(ptr, len, maxb);
    if (content.length > Math.trunc(maxb)) return [6, 0];
    if (kind === 1) {
      try { new TextDecoder("utf-8", { fatal: true }).decode(content); }
      catch (e) { return [1, 0]; }
      return [0, __fmt_new(content)];
    }
    if (kind === 2)
      return [0, __fmt_text(Buffer.from(content).toString("base64"))];
    return [0, __fmt_new(content)];
  } catch (e) { return [__fs_err(e), 0]; }
}
function __b64_decode_strict(bytes) {
  const val = function (c) {
    if (c >= 65 && c <= 90) return c - 65;
    if (c >= 97 && c <= 122) return c - 71;
    if (c >= 48 && c <= 57) return c + 4;
    if (c === 43) return 62;
    if (c === 47) return 63;
    throw new Error("base64");
  };
  const n = bytes.length;
  const out = [];
  for (let i = 0; i < n; i += 4) {
    if (n - i < 4) throw new Error("base64");
    const c2 = bytes[i + 2], c3 = bytes[i + 3];
    const v0 = val(bytes[i]), v1 = val(bytes[i + 1]);
    const v2 = c2 === 61 ? 0 : val(c2);
    const v3 = c3 === 61 ? 0 : val(c3);
    out.push(((v0 << 2) | (v1 >> 4)) & 255);
    if (c2 !== 61) out.push((((v1 & 15) << 4) | (v2 >> 2)) & 255);
    if (c3 !== 61) out.push((((v2 & 3) << 6) | v3) & 255);
  }
  return Uint8Array.from(out);
}
function __fs_write_file(ptr, len, dataPtr, dataLen, b64) {
  const fs = __fs_need();
  try {
    let data = __bytes(dataPtr, dataLen);
    if (b64) data = __b64_decode_strict(data);
    const fd = fs.openSync(__fs_path(ptr, len),
      fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_TRUNC,
      0o666);
    try {
      let sent = 0;
      while (sent < data.length) {
        const n = fs.writeSync(fd, data, sent, data.length - sent, null);
        if (n <= 0) return 6;
        sent += n;
      }
      return 0;
    } catch (e) { return 6; }
    finally { try { fs.closeSync(fd); } catch (e) {} }
  } catch (e) { return __fs_err(e); }
}
function __fs_read_file_view(ptr, len, maxb, outPtr, outLen) {
  __store(outPtr, "ptr", 0);
  __store(outLen, "u64", 0);
  try {
    const content = __fs_read_capped(ptr, len, maxb);
    if (content.length > Math.trunc(maxb)) return 6;
    __store(outPtr, "ptr", __intern(content));
    __store(outLen, "u64", content.length);
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __fs_dir_names(ptr, len, maxe) {
  /* Interpreter: opendir first (missing dir errors even at maxe 0),
     then readdir in OS order skipping "." and "..", capped at
     maxe.  Names stay raw bytes (buffer encoding) so non-UTF-8
     names survive exactly as in the interpreter. */
  const fs = __fs_need();
  const path = Buffer.from(__bytes(ptr, len));
  /* opendirSync/readSync, not readdirSync: the latter sorts by
     name, the interpreter's Unix.readdir is raw OS order. */
  const dh = fs.opendirSync(path, { encoding: "buffer" });
  const names = [];
  try {
    while (names.length < maxe) {
      const ent = dh.readSync();
      if (!ent) break;
      const s = ent.name.toString("latin1");
      if (s !== "." && s !== "..") names.push(ent.name);
    }
  } finally { try { dh.closeSync(); } catch (e) {} }
  return { path: path, names: names };
}
function __fs_entry_stat(path, name) {
  try {
    const full = Buffer.concat([path, Buffer.from("/"), name]);
    const st = __fs_need().lstatSync(full, { bigint: true });
    const kind = st.isFile() ? 1 : st.isDirectory() ? 2
      : st.isSymbolicLink() ? 3 : 255;
    return { kind: kind, ino: Number(st.ino),
             isDir: st.isDirectory(), isFile: st.isFile() };
  } catch (e) {
    return { kind: 255, ino: 0, isDir: false, isFile: false };
  }
}
function __fs_json_escape_bytes(name) {
  const out = [34];
  for (const c of name) {
    if (c === 34) out.push(92, 34);
    else if (c === 92) out.push(92, 92);
    else if (c === 10) out.push(92, 110);
    else if (c === 13) out.push(92, 114);
    else if (c === 9) out.push(92, 116);
    else if (c < 0x20) {
      const hex = c.toString(16).padStart(4, "0");
      out.push(92, 117);
      for (const h of hex) out.push(h.charCodeAt(0));
    } else out.push(c);
  }
  out.push(34);
  return Uint8Array.from(out);
}
function __fs_dir_json_bytes(ptr, len, maxe) {
  const d = __fs_dir_names(ptr, len, Math.trunc(maxe));
  const parts = [__encoder.encode("{\"entries\":[")];
  d.names.forEach(function (n, i) {
    const st = __fs_entry_stat(d.path, n);
    if (i > 0) parts.push(__encoder.encode(","));
    parts.push(__encoder.encode("{\"name\":"));
    parts.push(__fs_json_escape_bytes(n));
    parts.push(__encoder.encode(
      ",\"isDirectory\":" + st.isDir + ",\"isFile\":" + st.isFile + "}"));
  });
  parts.push(__encoder.encode("]}"));
  let total = 0;
  for (const p of parts) total += p.length;
  const out = new Uint8Array(total);
  let off = 0;
  for (const p of parts) { out.set(p, off); off += p.length; }
  return out;
}
function __fs_read_dir_json(ptr, len, maxe) {
  try { return [0, __fmt_new(__fs_dir_json_bytes(ptr, len, maxe))]; }
  catch (e) { return [__fs_err(e), 0]; }
}
function __fs_read_dir_entries(ptr, len, maxe) {
  try {
    const d = __fs_dir_names(ptr, len, Math.trunc(maxe));
    const entries = d.names.map(function (n) {
      const st = __fs_entry_stat(d.path, n);
      return { name: Uint8Array.from(n), kind: st.kind, ino: st.ino };
    });
    const h = __fs_next++;
    __fs_entries.set(h, entries);
    return [0, h];
  } catch (e) { return [__fs_err(e), 0]; }
}
function __fs_dir_entries_len(h) {
  const es = __fs_entries.get(Math.trunc(h));
  return es ? es.length : 0;
}
function __fs_dir_entries_entry(eh, idx, nameSlot, lenSlot, kindSlot) {
  const es = __fs_entries.get(Math.trunc(eh));
  if (!es) return 2;
  idx = Math.trunc(idx);
  if (idx < 0 || idx >= es.length) return 3;
  const e = es[idx];
  __store(nameSlot, "ptr", __intern(e.name));
  __store(lenSlot, "u64", e.name.length);
  __store(kindSlot, "u32", e.kind);
  return 0;
}
function __fs_dir_entries_free(h) {
  __fs_entries.delete(Math.trunc(h));
  return 0;
}
function __fs_dir_entries_bulk(h, out, cap) {
  cap = Math.trunc(cap);
  if (cap <= 0 || Math.trunc(out) === 0) return 0;
  const es = __fs_entries.get(Math.trunc(h));
  if (!es) return 0;
  const n = Math.min(cap, es.length);
  for (let i = 0; i < n; i++) {
    const e = es[i];
    const str = __alloc(16);
    __store(str, "ptr", __intern(e.name));
    __store(str + 8, "u64", e.name.length);
    const rec = __alloc(24);
    __store(rec, "ptr", str);
    __store(rec + 8, "u64", e.kind === 2 ? 1 : 0);
    __store(rec + 16, "i64", e.kind);
    __store(Math.trunc(out) + i * 8, "ptr", rec);
  }
  return n;
}
function __fs_dir_entry_field(h, field) {
  const es = __fs_entries.get(Math.trunc(h));
  if (!es || es.length === 0) return 0;
  const e = es[0];
  if (field === 0) return __intern(e.name);
  if (field === 1) return e.name.length;
  if (field === 2) return e.kind;
  return e.ino;
}
function __std_fs_read_dir_json(ptr, len, maxe, out) {
  __store(out, "u64", 0);
  try {
    __store(out, "u64", __fmt_new(__fs_dir_json_bytes(ptr, len, maxe)));
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __std_fs_read_dir_entries(ptr, len, maxe, out) {
  __store(out, "u64", 0);
  const r = __fs_read_dir_entries(ptr, len, maxe);
  if (r[0] !== 0) return r[0];
  __store(out, "u64", r[1]);
  return 0;
}
function __std_fs_dir_entries_get(eh, idx, out) {
  const es = __fs_entries.get(Math.trunc(eh));
  if (!es) return 2;
  idx = Math.trunc(idx);
  if (idx < 0 || idx >= es.length) return 3;
  const h = __fs_next++;
  __fs_entries.set(h, [es[idx]]);
  __store(out, "u64", h);
  return 0;
}
function __fs_path_buf(ptr, len) { return Buffer.from(__bytes(ptr, len)); }
function __fs_unlink(ptr, len) {
  try { __fs_need().unlinkSync(__fs_path_buf(ptr, len)); return 0; }
  catch (e) { return __fs_err(e); }
}
function __fs_rm_tree(p) {
  const fs = __fs_need();
  const st = fs.lstatSync(p);
  if (!st.isDirectory()) { fs.unlinkSync(p); return; }
  const dh = fs.opendirSync(p, { encoding: "buffer" });
  try {
    let ent;
    while ((ent = dh.readSync()) !== null) {
      const s = ent.name.toString("latin1");
      if (s !== "." && s !== "..")
        __fs_rm_tree(Buffer.concat([p, Buffer.from("/"), ent.name]));
    }
  } finally { try { dh.closeSync(); } catch (e) {} }
  fs.rmdirSync(p);
}
function __fs_remove_tree(ptr, len) {
  try { __fs_rm_tree(__fs_path_buf(ptr, len)); return 0; }
  catch (e) { return __fs_err(e); }
}
function __fs_rename(fromPtr, fromLen, toPtr, toLen) {
  try {
    __fs_need().renameSync(__fs_path_buf(fromPtr, fromLen),
      __fs_path_buf(toPtr, toLen));
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __fs_mkdir_p_buf(path, mode) {
  /* Interpreter fs_mkdir_p: split on '/', skip "" and ".", mkdir
     each prefix swallowing only EEXIST (an existing file at the
     final component is therefore success; a file mid-path fails
     ENOTDIR on the next component).  Empty/"." /"/" succeed. */
  const fs = __fs_need();
  let cur = (path.length > 0 && path[0] === 47) ? Buffer.from("/") : null;
  let start = 0;
  for (let i = 0; i <= path.length; i++) {
    if (i !== path.length && path[i] !== 47) continue;
    const part = path.subarray(start, i);
    start = i + 1;
    if (part.length === 0) continue;
    if (part.length === 1 && part[0] === 46) continue;
    cur = cur === null ? Buffer.from(part)
      : Buffer.concat([cur, Buffer.from("/"), part]);
    try { fs.mkdirSync(cur, { mode: mode }); }
    catch (e) { if (!e || e.code !== "EEXIST") throw e; }
  }
}
function __fs_make_dir(ptr, len, mode) {
  try {
    __fs_mkdir_p_buf(__fs_path_buf(ptr, len), Math.trunc(mode) >>> 0);
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __fs_create_dir(ptr, len, mode) {
  try {
    __fs_need().mkdirSync(__fs_path_buf(ptr, len),
      { mode: Math.trunc(mode) >>> 0 });
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __fs_remove_dir(ptr, len) {
  try { __fs_need().rmdirSync(__fs_path_buf(ptr, len)); return 0; }
  catch (e) { return __fs_err(e); }
}
function __fs_copy_file(fromPtr, fromLen, toPtr, toLen) {
  const fs = __fs_need();
  try {
    const ifd = fs.openSync(__fs_path_buf(fromPtr, fromLen),
      fs.constants.O_RDONLY, 0);
    let data;
    try {
      const parts = [];
      let total = 0;
      while (total < 268435456) {
        const want = Math.min(8192, 268435456 - total);
        const buf = Buffer.alloc(want);
        const n = fs.readSync(ifd, buf, 0, want, null);
        if (n <= 0) break;
        parts.push(buf.subarray(0, n));
        total += n;
      }
      data = Buffer.concat(parts, total);
    } finally { try { fs.closeSync(ifd); } catch (e) {} }
    const ofd = fs.openSync(__fs_path_buf(toPtr, toLen),
      fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_TRUNC,
      0o666);
    try {
      let sent = 0;
      while (sent < data.length) {
        const n = fs.writeSync(ofd, data, sent, data.length - sent, null);
        if (n <= 0) return 6;
        sent += n;
      }
      return 0;
    } catch (e) { return 6; }
    finally { try { fs.closeSync(ofd); } catch (e) {} }
  } catch (e) { return __fs_err(e); }
}
function __fs_set_permissions(ptr, len, mode) {
  try {
    __fs_need().chmodSync(__fs_path_buf(ptr, len),
      Math.trunc(mode) & 0o7777);
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __fs_set_times_ms(ptr, len, accessedMs, modifiedMs) {
  const fs = __fs_need();
  const p = __fs_path_buf(ptr, len);
  accessedMs = Math.trunc(accessedMs);
  modifiedMs = Math.trunc(modifiedMs);
  if (accessedMs >= 0 && modifiedMs >= 0) {
    try {
      fs.utimesSync(p, accessedMs / 1000, modifiedMs / 1000);
      return 0;
    } catch (e) { return __fs_err(e); }
  }
  /* libuv reads negative times as "now"; the interpreter passes
     them to utimes(2), landing pre-epoch.  Keep exact ms via
     touch(1) per side; the path goes through utf8 decode here, so
     non-utf8 paths are lossy on this branch only.  Negative
     fractional seconds are EINVAL (1) there -- OCaml's timespec
     conversion yields a negative tv_nsec -- checked after the
     path lookup, mirroring utimensat error order. */
  let st;
  try { st = fs.statSync(p); } catch (e) { return __fs_err(e); }
  if ((accessedMs < 0 && accessedMs % 1000 !== 0) ||
      (modifiedMs < 0 && modifiedMs % 1000 !== 0))
    return 1;
  const cp = __node_cp();
  if (!cp)
    throw new Error(
      "sa-js: sa_fs_set_times_ms negative time needs node child_process");
  const path = __fs_path(ptr, len);
  const sides = [["-a", accessedMs], ["-m", modifiedMs]];
  for (const side of sides) {
    try {
      cp.execFileSync("touch",
        [side[0], "-d", "@" + (side[1] / 1000), "--", path],
        { stdio: "ignore" });
    } catch (e) {
      const uid = (typeof process !== "undefined" && process.getuid)
        ? process.getuid() : 0;
      if (uid !== 0 && st.uid !== uid) return 4;
      return 6;
    }
  }
  return 0;
}
function __fs_hard_link(fromPtr, fromLen, toPtr, toLen) {
  try {
    __fs_need().linkSync(__fs_path_buf(fromPtr, fromLen),
      __fs_path_buf(toPtr, toLen));
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __fs_symlink(targetPtr, targetLen, linkPtr, linkLen) {
  try {
    __fs_need().symlinkSync(__fs_path_buf(targetPtr, targetLen),
      __fs_path_buf(linkPtr, linkLen));
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __fs_chown(ptr, len, uid, gid, hasUid, hasGid) {
  /* The interpreter maps both sa_fs_chown and sa_fs_lchown to
     Unix.chown (follows symlinks); mirror that quirk.  uid/gid
     truncate to uid_t/gid_t as the C cast there does. */
  try {
    __fs_need().chownSync(__fs_path_buf(ptr, len),
      hasUid ? (Math.trunc(uid) === -1 ? -1 : Math.trunc(uid) >>> 0) : -1,
      hasGid ? (Math.trunc(gid) === -1 ? -1 : Math.trunc(gid) >>> 0) : -1);
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __fs_fchown(h, uid, gid, hasUid, hasGid) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc) return __proc_stream_dead(e) ? 2 : 0;
  try {
    __fs_need().fchownSync(e.fd,
      hasUid ? (Math.trunc(uid) === -1 ? -1 : Math.trunc(uid) >>> 0) : -1,
      hasGid ? (Math.trunc(gid) === -1 ? -1 : Math.trunc(gid) >>> 0) : -1);
    return 0;
  } catch (err) { return __fs_err(err); }
}
function __fs_chroot(ptr, len) {
  /* Node cannot chroot the host process.  Mirror the
     interpreter's error paths (path lookup first: ENOENT 3,
     ENOTDIR 6; then EPERM 4 without privilege) and fail loudly
     where the interpreter would succeed. */
  const fs = __fs_need();
  let st;
  try { st = fs.statSync(__fs_path_buf(ptr, len)); }
  catch (e) { return __fs_err(e); }
  if (!st.isDirectory()) return 6;
  const uid = (typeof process !== "undefined" && process.getuid)
    ? process.getuid() : 0;
  if (uid !== 0) return 4;
  throw new Error(
    "sa-js: sa_fs_chroot success path unsupported " +
    "(node cannot chroot the host process)");
}
function __fs_mkfifo(ptr, len, mode) {
  /* Node has no mkfifoSync; go through mkfifo(1).  The
     interpreter's Unix.mkfifo applies the umask, GNU mkfifo -m
     does not, so pass the effective mode (and chmod after for
     special bits, which -m rejects).  Path is utf8-decoded for
     the child, so non-utf8 paths are lossy here. */
  const fs = __fs_need();
  const p = __fs_path_buf(ptr, len);
  try { fs.lstatSync(p); return 6; }
  catch (e) { if (!e || e.code !== "ENOENT") return __fs_err(e); }
  const cp = __node_cp();
  if (!cp)
    throw new Error(
      "sa-js: sa_fs_mkfifo needs node child_process (no fs.mkfifoSync)");
  const umask = (typeof process !== "undefined" && process.umask)
    ? process.umask() : 0;
  const eff = (Math.trunc(mode) & 0o7777) & ~umask;
  try {
    cp.execFileSync("mkfifo",
      ["-m", (eff & 0o777).toString(8), "--", __fs_path(ptr, len)],
      { stdio: "ignore" });
  } catch (e) {
    try { fs.lstatSync(p); return 6; } catch (_) {}
    const slash = p.lastIndexOf(47);
    const dir = slash < 0 ? Buffer.from(".")
      : slash === 0 ? Buffer.from("/") : p.subarray(0, slash);
    try {
      const dst = fs.lstatSync(dir);
      if (!dst.isDirectory()) return 6;
    } catch (e2) { return __fs_err(e2); }
    try { fs.accessSync(dir, fs.constants.W_OK | fs.constants.X_OK); }
    catch (e3) { return __fs_err(e3); }
    return 6;
  }
  if (eff & 0o7000) {
    try { fs.chmodSync(p, eff); } catch (e) { return __fs_err(e); }
  }
  return 0;
}
function __fs_watch_create(out) {
  /* Interpreter stub: zero the out slot, always 8 (unsupported). */
  __store(out, "u64", 0);
  return 8;
}
function __std_fs_open(ptr, len, flags, cmode, custom, out) {
  __store(out, "u64", 0);
  const fs = __fs_need();
  flags = Math.trunc(flags); custom = Math.trunc(custom);
  const read = (flags & 1) !== 0;
  const write = (flags & 2) !== 0;
  const append = (flags & 16) !== 0;
  const wantsWrite = write || append;
  const c = fs.constants;
  let fl = read && wantsWrite ? c.O_RDWR : wantsWrite ? c.O_WRONLY : c.O_RDONLY;
  if (flags & 4) fl |= c.O_CREAT;
  if (flags & 8) fl |= c.O_TRUNC;
  if (append) fl |= c.O_APPEND;
  if (custom & 128) fl |= c.O_EXCL;
  try {
    const path = __fs_path(ptr, len);
    if (custom & 131072) {
      /* Interpreter fs_do_open nofollow pre-check: lstat first
         (missing is ENOENT 3), symlink is ELOOP (default 6). */
      if (fs.lstatSync(path).isSymbolicLink()) {
        const e = new Error("ELOOP"); e.code = "ELOOP"; throw e;
      }
    }
    if (custom & 65536) {
      if (!fs.statSync(path).isDirectory()) {
        const e = new Error("ENOTDIR"); e.code = "ENOTDIR"; throw e;
      }
    }
    const fd = fs.openSync(path, fl, Math.trunc(cmode) & 0o7777);
    const h = __fs_next++;
    __fs_files.set(h, { fd: fd, path: path, pos: 0, append: append });
    __store(out, "u64", h);
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __std_fs_open_read(ptr, len, out) {
  __store(out, "u64", 0);
  const fs = __fs_need();
  try {
    const path = __fs_path(ptr, len);
    const fd = fs.openSync(path, fs.constants.O_RDONLY, 0);
    const h = __fs_next++;
    __fs_files.set(h, { fd: fd, path: path, pos: 0, append: false });
    __store(out, "u64", h);
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __std_fs_open_write(ptr, len, trunc, out) {
  __store(out, "u64", 0);
  const fs = __fs_need();
  const c = fs.constants;
  let fl = c.O_RDWR | c.O_CREAT;
  if (Math.trunc(trunc) !== 0) fl |= c.O_TRUNC;
  try {
    const path = __fs_path(ptr, len);
    const fd = fs.openSync(path, fl, 0o666);
    const h = __fs_next++;
    __fs_files.set(h, { fd: fd, path: path, pos: 0, append: false });
    __store(out, "u64", h);
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __std_fs_file_from_raw_fd(fdnum, out) {
  __store(out, "u64", 0);
  fdnum = Math.trunc(fdnum);
  if (fdnum < 0) return 1;
  const h = __fs_next++;
  if (__net_synth.has(fdnum)) {
    __fs_files.set(h, { fd: fdnum, netId: __net_synth.get(fdnum),
                        path: "", pos: 0, append: false });
  } else {
    __fs_files.set(h, { fd: fdnum, path: "", pos: 0, append: false, raw: true });
  }
  __store(out, "u64", h);
  return 0;
}
function __std_fs_file_read(h, ptr, cap, out) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc) return __proc_stream_read(e, ptr, cap, out, true);
  if (e.netId !== undefined) {
    cap = Math.trunc(cap);
    let n = 0;
    if (cap > 0) {
      const data = __net_entry_read(e.netId, cap);
      if (data === null) return 6;
      n = data.length;
      if (n > 0) {
        try { __mem.set(data, Math.trunc(ptr)); } catch (err) { return 6; }
      }
    }
    if (out >= 0) __store(out, "u64", n);
    return 0;
  }
  cap = Math.trunc(cap);
  try {
    let n = 0;
    if (cap > 0) {
      const buf = Buffer.alloc(cap);
      n = __fs_need().readSync(e.fd, buf, 0, cap, e.raw ? null : e.pos);
      if (n > 0) { __mem.set(buf.subarray(0, n), Math.trunc(ptr)); e.pos += n; }
    }
    if (out >= 0) __store(out, "u64", n);
    return 0;
  } catch (err) { return 6; }
}
function __std_fs_file_read_at(h, ptr, cap, offset, out) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc || e.netId !== undefined) return 6;
  cap = Math.trunc(cap); offset = Math.trunc(offset);
  /* Interpreter lseeks to offset first (negative fails 6, position
     untouched), reads, restores. */
  if (offset < 0) return 6;
  try {
    let n = 0;
    if (cap > 0) {
      const buf = Buffer.alloc(cap);
      n = __fs_need().readSync(e.fd, buf, 0, cap, offset);
      if (n > 0) __mem.set(buf.subarray(0, n), Math.trunc(ptr));
    }
    if (out >= 0) __store(out, "u64", n);
    return 0;
  } catch (err) { return 6; }
}
function __std_fs_file_read_exact_at(h, ptr, len, offset) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc || e.netId !== undefined) return 6;
  len = Math.trunc(len); offset = Math.trunc(offset);
  if (offset < 0) return 6;
  if (len < 0) { e.pos = offset; return 6; }
  try {
    const buf = Buffer.alloc(len);
    let got = 0;
    while (got < len) {
      const n = __fs_need().readSync(e.fd, buf, got, len - got, offset + got);
      if (n <= 0) { e.pos = offset + got; return 6; }
      got += n;
    }
    if (len > 0) __mem.set(buf, Math.trunc(ptr));
    return 0;
  } catch (err) { return 6; }
}
function __std_fs_file_write(h, ptr, len, out) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc) return __proc_stream_write(e, ptr, len, out, true);
  if (e.netId !== undefined) {
    len = Math.trunc(len);
    let n = 0;
    if (len > 0) {
      let data;
      try { data = __bytes(ptr, len); } catch (err) { return 6; }
      n = __net_entry_write(e.netId, data);
      if (n === null) return 6;
    }
    if (out >= 0) __store(out, "u64", n);
    return 0;
  }
  len = Math.trunc(len);
  try {
    let n = 0;
    if (len > 0) {
      const data = __bytes(ptr, len);
      n = (e.append || e.raw)
        ? __fs_need().writeSync(e.fd, data, 0, len, null)
        : __fs_need().writeSync(e.fd, data, 0, len, e.pos);
      e.pos = e.append ? __fs_need().fstatSync(e.fd).size : e.pos + n;
    }
    if (out >= 0) __store(out, "u64", n);
    return 0;
  } catch (err) { return 6; }
}
function __std_fs_file_write_at(h, ptr, len, offset, out) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc || e.netId !== undefined) return 6;
  len = Math.trunc(len); offset = Math.trunc(offset);
  if (offset < 0) return 6;
  try {
    let n = 0;
    if (len > 0) {
      const data = __bytes(ptr, len);
      n = __fs_need().writeSync(e.fd, data, 0, len, offset);
    }
    if (out >= 0) __store(out, "u64", n);
    return 0;
  } catch (err) { e.pos = offset; return 6; }
}
function __std_fs_file_write_all_at(h, ptr, len, offset) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc || e.netId !== undefined) return 6;
  len = Math.trunc(len); offset = Math.trunc(offset);
  if (offset < 0) return 6;
  let sent = 0;
  try {
    if (len > 0) {
      const data = __bytes(ptr, len);
      while (sent < len) {
        const n = __fs_need().writeSync(e.fd, data, sent, len - sent,
          offset + sent);
        if (n <= 0) { e.pos = offset + sent; return 6; }
        sent += n;
      }
    }
    return 0;
  } catch (err) { e.pos = offset + sent; return 6; }
}
function __std_fs_file_seek(h, whence, offset, out) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  if (e.proc || e.netId !== undefined) {
    whence = Math.trunc(whence);
    return whence >= 0 && whence <= 2 ? 6 : 1;
  }
  whence = Math.trunc(whence); offset = Math.trunc(offset);
  let base;
  if (whence === 0) base = 0;
  else if (whence === 1) base = e.pos;
  else if (whence === 2) {
    try { base = __fs_need().fstatSync(e.fd).size; }
    catch (err) { return __fs_err(err); }
  } else return 1;
  const np = base + offset;
  if (np < 0) return 1;
  if (e.raw) {
    /* No lseekSync: probe the fd (EBADF maps as the interpreter's
       lseek error does; pipes/sockets are ESPIPE there, 6 here),
       then track the position explicitly from here on. */
    let st;
    try { st = __fs_need().fstatSync(e.fd); }
    catch (err) { return __fs_err(err); }
    if (st.isFIFO() || st.isSocket()) return 6;
    e.raw = false;
  }
  e.pos = np;
  if (out >= 0) __store(out, "u64", np);
  return 0;
}
function __std_close(h) {
  h = Math.trunc(h);
  /* interpreter order: net streams, net listeners, net
     udp sockets, then fs files */
  if (__net_streams.has(h)) {
    const id = __net_streams.get(h);
    __net_streams.delete(h);
    __net_entry_close(id);
    return 0;
  }
  if (__net_listeners.has(h)) {
    const id = __net_listeners.get(h);
    __net_listeners.delete(h);
    __net_entry_close(id);
    return 0;
  }
  if (__net_udps.has(h)) {
    const id = __net_udps.get(h);
    __net_udps.delete(h);
    __net_entry_close(id);
    return 0;
  }
  const e = __fs_files.get(h);
  if (e) {
    __fs_files.delete(h);
    if (e.proc) { __proc_stream_close_entry(e); return 0; }
    if (e.netId !== undefined) { __net_cmd("close " + e.netId); return 0; }
    __fd_pos.delete(e.fd);
    try { __fs_need().closeSync(e.fd); } catch (err) {}
    return 0;
  }
  return h >= 1 && h <= 3 ? 0 : 2;
}
function __std_fs_exists(ptr, len) {
  try {
    __fs_need().accessSync(__fs_path_buf(ptr, len),
      __fs_need().constants.F_OK);
    return 0;
  } catch (e) { return 3; }
}
function __std_fs_try_exists(ptr, len, out) {
  try {
    __fs_need().accessSync(__fs_path_buf(ptr, len),
      __fs_need().constants.F_OK);
    __store(out, "u64", 1);
  } catch (e) { __store(out, "u64", 0); }
  return 0;
}
function __std_fs_len(ptr, len, out) {
  try {
    const st = __fs_need().statSync(__fs_path_buf(ptr, len));
    __store(out, "u64", st.size);
    return 0;
  } catch (e) { return __fs_err(e); }
}
function __std_fs_read_file(ptr, len, maxb, kind, out) {
  __store(out, "u64", 0);
  const r = __fs_read_file(ptr, len, maxb, kind);
  if (r[0] !== 0) return r[0];
  __store(out, "u64", r[1]);
  return 0;
}
function __std_fs_metadata(ptr, len, out) {
  __store(out, "u64", 0);
  const r = __fs_metadata(ptr, len);
  if (r[0] !== 0) return r[0];
  __store(out, "u64", r[1]);
  return 0;
}
function __std_fs_metadata_json(ptr, len, out) {
  __store(out, "u64", 0);
  const r = __fs_metadata_json(ptr, len);
  if (r[0] !== 0) return r[0];
  __store(out, "u64", r[1]);
  return 0;
}
function __std_fs_canonicalize(ptr, len, out) {
  __store(out, "u64", 0);
  const fs = __fs_need();
  let p;
  try { p = __fs_path_buf(ptr, len); } catch (e) { return 6; }
  const rootsEnv = (typeof process !== "undefined" && process.env)
    ? process.env.SA_FS_ROOT : undefined;
  if (rootsEnv === undefined || rootsEnv === "") {
    /* Legacy unrestricted: realpath, echoing the input on failure. */
    let canon;
    try { canon = fs.realpathSync(p, { encoding: "buffer" }); }
    catch (e) { canon = p; }
    __store(out, "u64", __fmt_new(canon));
    return 0;
  }
  /* Root check configured: no echo fallback (it would defeat the
     check); escape is EACCES 4 with the out slot left 0, a
     set-but-all-invalid root list fails closed. */
  let canon;
  try { canon = fs.realpathSync(p, { encoding: "buffer" }); }
  catch (e) { return __fs_err(e); }
  const canonStr = canon.toString("utf8");
  const roots = rootsEnv.split(":").filter(function (r) { return r !== ""; });
  const allowed = roots.some(function (root) {
    let r;
    try { r = fs.realpathSync(root); } catch (e) { return false; }
    return canonStr === r
      || (r === "/" && canonStr.startsWith("/"))
      || canonStr.startsWith(r + "/");
  });
  if (!allowed) return 4;
  __store(out, "u64", __fmt_new(canon));
  return 0;
}
function __std_fs_read_link(ptr, len, out) {
  __store(out, "u64", 0);
  try {
    const target = __fs_need().readlinkSync(__fs_path_buf(ptr, len),
      { encoding: "buffer" });
    __store(out, "u64", __fmt_new(target));
    return 0;
  } catch (e) { return __fs_err(e); }
}
const __json_nodes = new Map();
const __json_buffers = new Map();
function __jval(k) {
  return { k: k, b: false, i: 0n, f: 0, s: new Uint8Array(0), a: [], o: [] };
}
function __jclone(v) {
  const c = __jval(v.k);
  c.b = v.b; c.i = v.i; c.f = v.f; c.s = v.s.slice();
  c.a = v.a.map(__jclone);
  c.o = v.o.map(function (kv) { return [kv[0].slice(), __jclone(kv[1])]; });
  return c;
}
function __jkey_eq(a, b) {
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
  return true;
}
function __jfind(v, key) {
  for (let i = 0; i < v.o.length; i++)
    if (__jkey_eq(v.o[i][0], key)) return v.o[i][1];
  return null;
}
function __jparse_doc(s) {
  const n = s.length;
  let i = 0;
  function peek() { return i < n ? s[i] : -1; }
  function skip_ws() {
    while (i < n && (s[i] === 32 || s[i] === 9 || s[i] === 10 || s[i] === 13)) i++;
  }
  function parse_string() {
    if (peek() !== 34) return null;
    i++;
    const out = [];
    function hexval(ch) {
      if (ch >= 48 && ch <= 57) return ch - 48;
      if (ch >= 97 && ch <= 102) return ch - 87;
      if (ch >= 65 && ch <= 70) return ch - 55;
      return -1;
    }
    function read_hex4() {
      if (i + 4 > n) return -1;
      let v = 0;
      for (let k = 0; k < 4; k++) {
        const h = hexval(s[i + k]);
        if (h < 0) return -1;
        v = v * 16 + h;
      }
      i += 4;
      return v;
    }
    function add_utf8(cp) {
      if (cp < 128) out.push(cp);
      else if (cp < 2048) out.push(192 | (cp >> 6), 128 | (cp & 63));
      else if (cp < 65536)
        out.push(224 | (cp >> 12), 128 | ((cp >> 6) & 63), 128 | (cp & 63));
      else
        out.push(240 | (cp >> 18), 128 | ((cp >> 12) & 63),
                 128 | ((cp >> 6) & 63), 128 | (cp & 63));
    }
    while (true) {
      if (i >= n) return null;
      const c = s[i];
      if (c === 34) { i++; return new Uint8Array(out); }
      if (c === 92) {
        i++;
        if (i >= n) return null;
        const e = s[i];
        i++;
        if (e === 34) out.push(34);
        else if (e === 92) out.push(92);
        else if (e === 47) out.push(47);
        else if (e === 98) out.push(8);
        else if (e === 102) out.push(12);
        else if (e === 110) out.push(10);
        else if (e === 114) out.push(13);
        else if (e === 116) out.push(9);
        else if (e === 117) {
          const cp = read_hex4();
          if (cp < 0) return null;
          if (cp >= 55296 && cp <= 56319) {
            if (i + 1 < n && s[i] === 92 && s[i + 1] === 117) {
              i += 2;
              const lo = read_hex4();
              if (lo >= 56320 && lo <= 57343)
                add_utf8(65536 + ((cp - 55296) << 10) + (lo - 56320));
              else return null;
            } else return null;
          } else if (cp >= 56320 && cp <= 57343) return null;
          else add_utf8(cp);
        } else return null;
      }
      else if (c < 32) return null;
      else { out.push(c); i++; }
    }
  }
  function parse_number() {
    const start = i;
    if (peek() === 45) i++;
    if (i >= n || s[i] < 48 || s[i] > 57) return null;
    if (s[i] === 48) i++;
    else while (i < n && s[i] >= 48 && s[i] <= 57) i++;
    let is_float = false;
    if (i < n && s[i] === 46) {
      is_float = true;
      i++;
      if (i >= n || s[i] < 48 || s[i] > 57) return null;
      while (i < n && s[i] >= 48 && s[i] <= 57) i++;
    }
    if (i < n && (s[i] === 101 || s[i] === 69)) {
      is_float = true;
      i++;
      if (i < n && (s[i] === 43 || s[i] === 45)) i++;
      if (i >= n || s[i] < 48 || s[i] > 57) return null;
      while (i < n && s[i] >= 48 && s[i] <= 57) i++;
    }
    const txt = __decoder.decode(s.subarray(start, i));
    if (!is_float) {
      const bi = BigInt(txt);
      if (bi >= -9223372036854775808n && bi <= 9223372036854775807n) {
        const v = __jval(2); v.i = bi; return v;
      }
    }
    const f = Number(txt);
    if (f === Infinity || f === -Infinity) return null;
    const v = __jval(3); v.f = f; return v;
  }
  function parse_value(depth) {
    if (depth > 128) return null;
    skip_ws();
    if (i >= n) return null;
    const c = s[i];
    if (c === 123) {
      i++;
      const v = __jval(7);
      skip_ws();
      if (i < n && s[i] === 125) { i++; return v; }
      while (true) {
        skip_ws();
        const key = parse_string();
        if (key === null) return null;
        skip_ws();
        if (i >= n || s[i] !== 58) return null;
        i++;
        const el = parse_value(depth + 1);
        if (el === null) return null;
        let replaced = false;
        for (let j = 0; j < v.o.length; j++)
          if (__jkey_eq(v.o[j][0], key)) { v.o[j][1] = el; replaced = true; }
        if (!replaced) v.o.push([key, el]);
        skip_ws();
        if (i < n && s[i] === 44) { i++; continue; }
        if (i < n && s[i] === 125) { i++; return v; }
        return null;
      }
    }
    if (c === 91) {
      i++;
      const v = __jval(6);
      skip_ws();
      if (i < n && s[i] === 93) { i++; return v; }
      while (true) {
        const el = parse_value(depth + 1);
        if (el === null) return null;
        v.a.push(el);
        skip_ws();
        if (i < n && s[i] === 44) { i++; continue; }
        if (i < n && s[i] === 93) { i++; return v; }
        return null;
      }
    }
    if (c === 34) {
      const txt = parse_string();
      if (txt === null) return null;
      const v = __jval(5); v.s = txt; return v;
    }
    if (c === 116) {
      if (i + 4 <= n && __decoder.decode(s.subarray(i, i + 4)) === "true") {
        i += 4; const v = __jval(1); v.b = true; return v;
      }
      return null;
    }
    if (c === 102) {
      if (i + 5 <= n && __decoder.decode(s.subarray(i, i + 5)) === "false") {
        i += 5; return __jval(1);
      }
      return null;
    }
    if (c === 110) {
      if (i + 4 <= n && __decoder.decode(s.subarray(i, i + 4)) === "null") {
        i += 4; return __jval(0);
      }
      return null;
    }
    if (c === 45 || (c >= 48 && c <= 57)) return parse_number();
    return null;
  }
  const v = parse_value(0);
  if (v === null) return null;
  skip_ws();
  return i === n ? v : null;
}
function __json_parse(ptr, len) {
  try {
    if (Math.trunc(len) < 0) return 0;
    const v = __jparse_doc(__bytes(ptr, len));
    if (v === null) return 0;
    const h = __fs_next++;
    __json_nodes.set(h, v);
    return h;
  } catch (e) { return 0; }
}
function __json_kind(h) {
  const v = __json_nodes.get(Math.trunc(h));
  return v === undefined ? 4294967295 : v.k;
}
function __json_get(is_obj, h, a1, a2, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  const v = __json_nodes.get(Math.trunc(h));
  if (v === undefined) return 2;
  if (is_obj) {
    if (v.k !== 7) return 2;
    try {
      if (Math.trunc(a2) === 0) return 1;
      if (Math.trunc(a2) < 0) return 1;
      const child = __jfind(v, __bytes(a1, a2));
      if (child === null) return 3;
      const nh = __fs_next++;
      __json_nodes.set(nh, child);
      __store(out, "u64", nh);
      return 0;
    } catch (e) { return 1; }
  }
  if (v.k !== 6) return 2;
  const idx = Math.trunc(a1);
  if (idx < 0 || idx >= v.a.length) return 3;
  const nh = __fs_next++;
  __json_nodes.set(nh, v.a[idx]);
  __store(out, "u64", nh);
  return 0;
}
function __json_key_at(h, idx, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  const v = __json_nodes.get(Math.trunc(h));
  if (v === undefined || v.k !== 7) return 2;
  const j = Math.trunc(idx);
  if (j < 0 || j >= v.o.length) return 3;
  __store(out_ptr, "u64", __intern(v.o[j][0]));
  __store(out_len, "u64", v.o[j][0].length);
  return 0;
}
function __json_get_string(h, kptr, klen, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  try {
    if (Math.trunc(klen) === 0 || Math.trunc(klen) < 0) return 1;
    const key = __bytes(kptr, klen);
    const v = __json_nodes.get(Math.trunc(h));
    if (v === undefined || v.k !== 7) return 2;
    const child = __jfind(v, key);
    if (child === null) return 3;
    if (child.k === 5 || child.k === 4) {
      __store(out_ptr, "u64", __intern(child.s));
      __store(out_len, "u64", child.s.length);
      return 0;
    }
    return 1;
  } catch (e) { return 1; }
}
function __jchild(is_obj, root, kptr, klen) {
  if (!is_obj) return root;
  if (root.k !== 7) return null;
  try {
    if (Math.trunc(klen) === 0 || Math.trunc(klen) < 0) return null;
    return __jfind(root, __bytes(kptr, klen));
  } catch (e) { return null; }
}
function __json_as(is_obj, which, h, kptr, klen, out) {
  if (Math.trunc(out) === 0) return 1;
  if (which === 0) __store(out, "u8", 0);
  else if (which === 1) __store(out, "u64", 0);
  else __store(out, "f64", 0);
  const root = __json_nodes.get(Math.trunc(h));
  if (root === undefined) return 2;
  const c = __jchild(is_obj, root, kptr, klen);
  if (c === null) return is_obj && root.k === 7 ? 3 : 2;
  if (which === 0) {
    if (c.k !== 1) return 1;
    __store(out, "u8", c.b ? 1 : 0);
    return 0;
  }
  if (which === 1) {
    let iv = null;
    if (c.k === 2) iv = c.i;
    else if (c.k === 3) {
      if (Number.isFinite(c.f) && Math.round(c.f) === c.f &&
          c.f <= 9223372036854775807 && c.f >= -9223372036854775808)
        iv = c.f >= 9223372036854775807 ? 9223372036854775807n : BigInt(c.f);
    } else if (c.k === 4) {
      try { iv = BigInt(__decoder.decode(c.s)); } catch (e) { iv = null; }
      if (iv !== null && (iv > 9223372036854775807n ||
          iv < -9223372036854775808n)) iv = null;
    }
    if (iv === null) return 1;
    __dv.setBigInt64(Math.trunc(out), iv, true);
    return 0;
  }
  let fv = null;
  if (c.k === 2) fv = Number(c.i);
  else if (c.k === 3) { if (Number.isFinite(c.f)) fv = c.f; }
  else if (c.k === 4) {
    const f = Number(__decoder.decode(c.s));
    if (Number.isFinite(f)) fv = f;
  }
  if (fv === null) return 1;
  __store(out, "f64", fv);
  return 0;
}
function __jmake(which, a, b) {
  const v = __jval(which === 0 ? 5 : which === 1 ? 2 : which === 2 ? 3 :
                     which === 3 ? 1 : which === 4 ? 0 : -1);
  if (which === 0) { if (Math.trunc(b) < 0) throw new Error("neg len"); v.s = __bytes(a, b); }
  else if (which === 1) v.i = BigInt(Math.trunc(a));
  else if (which === 2) v.f = a;
  else if (which === 3) v.b = Math.trunc(a) !== 0;
  else if (which === 5) {
    const cv = __json_nodes.get(Math.trunc(a));
    if (cv === undefined) return null;
    return __jclone(cv);
  }
  return v;
}
function __json_set(which, h, kptr, klen, a, b) {
  try {
    if (Math.trunc(klen) === 0 || Math.trunc(klen) < 0) return 1;
    const key = __bytes(kptr, klen);
    const root = __json_nodes.get(Math.trunc(h));
    if (root === undefined || root.k !== 7) return 2;
    const child = __jmake(which, a, b);
    if (child === null) return 2;
    for (let j = 0; j < root.o.length; j++)
      if (__jkey_eq(root.o[j][0], key)) { root.o[j][1] = child; return 0; }
    root.o.push([key, child]);
    return 0;
  } catch (e) { return 1; }
}
function __json_remove(h, kptr, klen) {
  try {
    if (Math.trunc(klen) === 0 || Math.trunc(klen) < 0) return 1;
    const key = __bytes(kptr, klen);
    const root = __json_nodes.get(Math.trunc(h));
    if (root === undefined || root.k !== 7) return 2;
    for (let j = 0; j < root.o.length; j++)
      if (__jkey_eq(root.o[j][0], key)) { root.o.splice(j, 1); return 0; }
    return 3;
  } catch (e) { return 1; }
}
function __json_push(which, h, a, b) {
  try {
    const root = __json_nodes.get(Math.trunc(h));
    if (root === undefined || root.k !== 6) return 2;
    const child = __jmake(which, a, b);
    if (child === null) return 2;
    root.a.push(child);
    return 0;
  } catch (e) { return 1; }
}
function __json_string_ptr(h) {
  const v = __json_nodes.get(Math.trunc(h));
  return v !== undefined && (v.k === 5 || v.k === 4) ? __intern(v.s) : 0;
}
function __json_string_len(h) {
  const v = __json_nodes.get(Math.trunc(h));
  return v !== undefined && (v.k === 5 || v.k === 4) ? v.s.length : 0;
}
function __json_value_count(h, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  const v = __json_nodes.get(Math.trunc(h));
  if (v === undefined) return 2;
  if (v.k === 6) { __store(out, "u64", v.a.length); return 0; }
  if (v.k === 7) { __store(out, "u64", v.o.length); return 0; }
  return 1;
}
function __json_free(h) {
  return __json_nodes.delete(Math.trunc(h)) ? 0 : 2;
}
function __jf64_text(v) {
  if (!Number.isFinite(v)) return null;
  const neg = Object.is(v, -0) || v < 0;
  const av = Math.abs(v);
  let etxt = av.toExponential(16);
  for (let ndig = 1; ndig <= 17; ndig++) {
    const t = av.toExponential(ndig - 1);
    if (Number(t) === av) { etxt = t; break; }
  }
  const parts = etxt.split("e");
  const exp10 = parseInt(parts[1], 10);
  let digits = parts[0].replace(".", "");
  while (digits.length > 1 && digits.endsWith("0"))
    digits = digits.slice(0, -1);
  const n = digits.length;
  let body;
  if (exp10 >= n - 1) body = digits + "0".repeat(exp10 - (n - 1));
  else if (exp10 >= 0)
    body = digits.slice(0, exp10 + 1) + "." + digits.slice(exp10 + 1);
  else body = "0." + "0".repeat(-exp10 - 1) + digits;
  return (neg ? "-" : "") + body;
}
function __jescape(out, s) {
  const hexd = "0123456789abcdef";
  out.push(34);
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (c === 34) out.push(92, 34);
    else if (c === 92) out.push(92, 92);
    else if (c === 10) out.push(92, 110);
    else if (c === 13) out.push(92, 114);
    else if (c === 9) out.push(92, 116);
    else if (c === 8) out.push(92, 98);
    else if (c === 12) out.push(92, 102);
    else if (c < 32) {
      out.push(92, 117, 48, 48,
               hexd.charCodeAt((c >> 4) & 15), hexd.charCodeAt(c & 15));
    } else out.push(c);
  }
  out.push(34);
}
function __jstringify(out, v) {
  if (v.k === 0) { out.push(110, 117, 108, 108); return true; }
  if (v.k === 1) {
    const t = v.b ? "true" : "false";
    for (let i = 0; i < t.length; i++) out.push(t.charCodeAt(i));
    return true;
  }
  if (v.k === 2) {
    const t = v.i.toString();
    for (let i = 0; i < t.length; i++) out.push(t.charCodeAt(i));
    return true;
  }
  if (v.k === 3) {
    const t = __jf64_text(v.f);
    if (t === null) return false;
    for (let i = 0; i < t.length; i++) out.push(t.charCodeAt(i));
    return true;
  }
  if (v.k === 4) { for (let i = 0; i < v.s.length; i++) out.push(v.s[i]); return true; }
  if (v.k === 5) { __jescape(out, v.s); return true; }
  if (v.k === 6) {
    out.push(91);
    for (let j = 0; j < v.a.length; j++) {
      if (j > 0) out.push(44);
      if (!__jstringify(out, v.a[j])) return false;
    }
    out.push(93);
    return true;
  }
  if (v.k === 7) {
    out.push(123);
    for (let j = 0; j < v.o.length; j++) {
      if (j > 0) out.push(44);
      __jescape(out, v.o[j][0]);
      out.push(58);
      if (!__jstringify(out, v.o[j][1])) return false;
    }
    out.push(125);
    return true;
  }
  return false;
}
function __json_stringify(h, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  const v = __json_nodes.get(Math.trunc(h));
  if (v === undefined) return 2;
  const bytes = [];
  if (!__jstringify(bytes, v)) return 1;
  const bh = __fs_next++;
  __json_buffers.set(bh, new Uint8Array(bytes));
  __store(out, "u64", bh);
  return 0;
}
function __json_buffer_data(h) {
  const b = __json_buffers.get(Math.trunc(h));
  return b === undefined ? 0 : __intern(b);
}
function __json_buffer_len(h) {
  const b = __json_buffers.get(Math.trunc(h));
  return b === undefined ? 0 : b.length;
}
function __json_buffer_free(h) {
  return __json_buffers.delete(Math.trunc(h)) ? 0 : 2;
}
const __json_writers = new Map();
function __jw_indent(ws) {
  return ws === 1 ? " " : ws === 2 ? "  " : ws === 3 ? "   " :
         ws === 4 ? "    " : ws === 5 ? "        " : ws === 6 ? "\t" : "";
}
function __jw_push_text(out, t) {
  for (let i = 0; i < t.length; i++) out.push(t.charCodeAt(i));
}
function __jw_escape(out, s, esc_unicode) {
  const hexd = "0123456789abcdef";
  function add_u(cp) {
    out.push(92, 117, hexd.charCodeAt((cp >> 12) & 15),
             hexd.charCodeAt((cp >> 8) & 15),
             hexd.charCodeAt((cp >> 4) & 15), hexd.charCodeAt(cp & 15));
  }
  out.push(34);
  let i = 0;
  while (i < s.length) {
    const c = s[i];
    if (c === 34) { out.push(92, 34); i++; }
    else if (c === 92) { out.push(92, 92); i++; }
    else if (c === 10) { out.push(92, 110); i++; }
    else if (c === 13) { out.push(92, 114); i++; }
    else if (c === 9) { out.push(92, 116); i++; }
    else if (c === 8) { out.push(92, 98); i++; }
    else if (c === 12) { out.push(92, 102); i++; }
    else if (c < 32) { add_u(c); i++; }
    else if (esc_unicode && c >= 128) {
      if (c >= 240 && i + 3 < s.length) {
        const c1 = s[i + 1], c2 = s[i + 2], c3 = s[i + 3];
        if ((c1 & 192) === 128 && (c2 & 192) === 128 && (c3 & 192) === 128) {
          const cp = ((c & 7) << 18) | ((c1 & 63) << 12) |
                     ((c2 & 63) << 6) | (c3 & 63);
          if (cp > 65535) {
            const v = cp - 65536;
            add_u(55296 | (v >> 10));
            add_u(56320 | (v & 1023));
          } else add_u(cp);
          i += 4;
        } else { out.push(34); return false; }
      } else if (c >= 224 && i + 2 < s.length) {
        const c1 = s[i + 1], c2 = s[i + 2];
        if ((c1 & 192) === 128 && (c2 & 192) === 128) {
          add_u(((c & 15) << 12) | ((c1 & 63) << 6) | (c2 & 63));
          i += 3;
        } else { out.push(34); return false; }
      } else if (c >= 192 && i + 1 < s.length) {
        const c1 = s[i + 1];
        if ((c1 & 192) === 128) {
          add_u(((c & 31) << 6) | (c1 & 63));
          i += 2;
        } else { out.push(34); return false; }
      } else { out.push(34); return false; }
    }
    else { out.push(c); i++; }
  }
  out.push(34);
  return true;
}
function __jw_string_text(w, data) {
  const out = [];
  if (w.strArr) {
    out.push(91);
    for (let i = 0; i < data.length; i++) {
      if (i > 0) out.push(44);
      __jw_push_text(out, String(data[i]));
    }
    out.push(93);
    return out;
  }
  return __jw_escape(out, data, w.esc) ? out : null;
}
function __jw_f64_text(w, v) {
  const t = __jf64_text(v);
  if (t !== null) { const out = []; __jw_push_text(out, t); return out; }
  if (!w.nonport) return null;
  const out = [];
  const s = v !== v ? "nan" : v === Infinity ? "inf" : "-inf";
  __jw_escape(out, __encoder.encode(s), false);
  return out;
}
function __jw_pretty(w, out, v, depth) {
  if (v.k === 0) { __jw_push_text(out, "null"); return true; }
  if (v.k === 1) { __jw_push_text(out, v.b ? "true" : "false"); return true; }
  if (v.k === 2) { __jw_push_text(out, v.i.toString()); return true; }
  if (v.k === 3) {
    const t = __jw_f64_text(w, v.f);
    if (t === null) return false;
    for (let i = 0; i < t.length; i++) out.push(t[i]);
    return true;
  }
  if (v.k === 4) { for (let i = 0; i < v.s.length; i++) out.push(v.s[i]); return true; }
  if (v.k === 5) return __jw_escape(out, v.s, w.esc);
  if (v.k === 6 || v.k === 7) {
    const is_obj = v.k === 7;
    out.push(is_obj ? 123 : 91);
    let ok = true, first = true;
    const items = is_obj ? v.o : v.a;
    for (let j = 0; j < items.length && ok; j++) {
      if (w.ws !== 0) {
        if (!first) out.push(44);
        out.push(10);
        __jw_push_text(out, __jw_indent(w.ws).repeat(depth + 1));
      } else if (!first) out.push(44);
      first = false;
      if (is_obj) {
        if (!__jw_escape(out, items[j][0], w.esc)) { ok = false; break; }
        __jw_push_text(out, w.ws !== 0 ? ": " : ":");
        if (!__jw_pretty(w, out, items[j][1], depth + 1)) ok = false;
      } else if (!__jw_pretty(w, out, items[j], depth + 1)) ok = false;
    }
    if (w.ws !== 0 && !first) {
      out.push(10);
      __jw_push_text(out, __jw_indent(w.ws).repeat(depth));
    }
    out.push(is_obj ? 125 : 93);
    return ok;
  }
  return false;
}
function __jw_value_text(w, which, a, b) {
  try {
    if (which === 0) {
      const out = [];
      __jw_push_text(out, Math.trunc(a) !== 0 ? "true" : "false");
      return out;
    }
    if (which === 1) {
      const out = [];
      __jw_push_text(out, BigInt(Math.trunc(a)).toString());
      return out;
    }
    if (which === 2) return __jw_f64_text(w, a);
    if (which === 4) { const out = []; __jw_push_text(out, "null"); return out; }
    if (which === 3) {
      if (Math.trunc(b) < 0) return null;
      return __jw_string_text(w, __bytes(a, b));
    }
    const v = __json_nodes.get(Math.trunc(a));
    if (v === undefined) return null;
    const out = [];
    return __jw_pretty(w, out, v, w.stack.length) ? out : null;
  } catch (e) { return null; }
}
function __jw_of(h) {
  const w = __json_writers.get(Math.trunc(h));
  return w !== undefined && w.result === 0 ? w : null;
}
function __jw_sep(w) {
  if (w.stack.length === 0) return true;
  if (w.stack[0] === 7 && w.pending) { w.pending = false; return false; }
  if (w.counts.length > 0 && w.counts[0] > 0) w.buf.push(44);
  if (w.ws !== 0) {
    w.buf.push(10);
    __jw_push_text(w.buf, __jw_indent(w.ws).repeat(w.stack.length));
  }
  return true;
}
function __jw_after(w, consumed) {
  w.started = true;
  if (w.stack.length === 0) w.complete = true;
  else if (consumed && w.counts.length > 0) w.counts[0]++;
}
function __jw_object_field(w, key) {
  if (w.stack.length === 0 || w.stack[0] !== 7) return false;
  if (w.counts.length > 0 && w.counts[0] > 0) w.buf.push(44);
  if (w.ws !== 0) {
    w.buf.push(10);
    __jw_push_text(w.buf, __jw_indent(w.ws).repeat(w.stack.length));
  }
  const qt = __jw_string_text(w, key);
  if (qt === null) return false;
  for (let i = 0; i < qt.length; i++) w.buf.push(qt[i]);
  __jw_push_text(w.buf, w.ws !== 0 ? ": " : ":");
  w.pending = true;
  if (w.counts.length > 0) w.counts[0]++;
  return true;
}
function __json_writer_new(ws, emit_null, str_arr, esc, nonport, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  ws = Math.trunc(ws);
  if (ws < 0 || ws > 6) return 1;
  const h = __fs_next++;
  __json_writers.set(h, {
    buf: [], ws: ws, esc: Math.trunc(esc) !== 0,
    nonport: Math.trunc(nonport) !== 0, strArr: Math.trunc(str_arr) !== 0,
    stack: [], counts: [], started: false, complete: false,
    pending: false, result: 0
  });
  __store(out, "u64", h);
  return 0;
}
function __json_writer_begin(h, kind) {
  const w = __jw_of(h);
  if (w === null) return 2;
  if (w.complete && w.stack.length === 0) return 1;
  const has_parent = w.stack.length > 0;
  const consumed = __jw_sep(w);
  w.buf.push(kind === 7 ? 123 : 91);
  w.stack.unshift(kind);
  w.counts.unshift(0);
  w.started = true;
  w.complete = false;
  if (has_parent && consumed && w.counts.length > 1) w.counts[1]++;
  return 0;
}
function __json_writer_write(h, which, a, b) {
  const w = __jw_of(h);
  if (w === null) return 2;
  if (w.complete && w.stack.length === 0) return 1;
  const t = __jw_value_text(w, which, a, b);
  if (t === null) return 1;
  const consumed = __jw_sep(w);
  for (let i = 0; i < t.length; i++) w.buf.push(t[i]);
  __jw_after(w, consumed);
  return 0;
}
function __json_writer_end(h, want) {
  const w = __jw_of(h);
  if (w === null) return 2;
  if (w.stack.length === 0 || w.stack[0] !== want) return 1;
  const count = w.counts.length > 0 ? w.counts[0] : 0;
  w.stack.shift();
  w.counts.shift();
  if (w.ws !== 0 && count > 0) {
    w.buf.push(10);
    __jw_push_text(w.buf, __jw_indent(w.ws).repeat(w.stack.length));
  }
  w.buf.push(want === 7 ? 125 : 93);
  if (w.stack.length === 0) w.complete = true;
  return 0;
}
function __json_writer_object_field(h, kptr, klen) {
  const w = __jw_of(h);
  if (w === null) return 2;
  if (w.complete && w.stack.length === 0) return 1;
  try {
    if (Math.trunc(klen) < 0) return 1;
    return __jw_object_field(w, __bytes(kptr, klen)) ? 0 : 1;
  } catch (e) { return 1; }
}
function __json_writer_field(h, which, kptr, klen, a, b) {
  const w = __jw_of(h);
  if (w === null) return 2;
  if (w.complete && w.stack.length === 0) return 1;
  try {
    if (Math.trunc(klen) < 0) return 1;
    const key = __bytes(kptr, klen);
    const t = __jw_value_text(w, which, a, b);
    if (t === null) return 1;
    if (!__jw_object_field(w, key)) return 1;
    for (let i = 0; i < t.length; i++) w.buf.push(t[i]);
    w.pending = false;
    w.started = true;
    if (w.stack.length === 0) w.complete = true;
    return 0;
  } catch (e) { return 1; }
}
function __jw_finish_internal(w) {
  if (w.result !== 0) return w.result;
  if (!w.started || !w.complete || w.stack.length > 0) return null;
  const bh = __fs_next++;
  __json_buffers.set(bh, new Uint8Array(w.buf));
  w.result = bh;
  return bh;
}
function __json_writer_finish(h, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  const w = __json_writers.get(Math.trunc(h));
  if (w === undefined) return 2;
  const bh = __jw_finish_internal(w);
  if (bh === null) return 1;
  __store(out, "u64", bh);
  return 0;
}
function __json_writer_finish_buffer(h) {
  const w = __json_writers.get(Math.trunc(h));
  if (w === undefined) return 0;
  const bh = __jw_finish_internal(w);
  return bh === null ? 0 : bh;
}
function __json_writer_free(h) {
  return __json_writers.delete(Math.trunc(h)) ? 0 : 2;
}
const __json_scanners = new Map();
const __json_streams = new Map();
function __jscan_string(s, start) {
  const n = s.length;
  let i = start + 1;
  const out = [];
  function hexval(ch) {
    if (ch >= 48 && ch <= 57) return ch - 48;
    if (ch >= 97 && ch <= 102) return ch - 87;
    if (ch >= 65 && ch <= 70) return ch - 55;
    return -1;
  }
  function read_hex4() {
    if (i + 4 > n) throw "eof";
    let v = 0;
    for (let k = 0; k < 4; k++) {
      const h = hexval(s[i]);
      if (h < 0) throw "invalid";
      v = v * 16 + h;
      i++;
    }
    return v;
  }
  function add_utf8(cp) {
    if (cp < 128) out.push(cp);
    else if (cp < 2048) out.push(192 | (cp >> 6), 128 | (cp & 63));
    else if (cp < 65536)
      out.push(224 | (cp >> 12), 128 | ((cp >> 6) & 63), 128 | (cp & 63));
    else
      out.push(240 | (cp >> 18), 128 | ((cp >> 12) & 63),
               128 | ((cp >> 6) & 63), 128 | (cp & 63));
  }
  while (true) {
    if (i >= n) throw "eof";
    const c = s[i];
    if (c === 34) { i++; return [new Uint8Array(out), i]; }
    if (c === 92) {
      i++;
      if (i >= n) throw "eof";
      const e = s[i];
      i++;
      if (e === 34) out.push(34);
      else if (e === 92) out.push(92);
      else if (e === 47) out.push(47);
      else if (e === 98) out.push(8);
      else if (e === 102) out.push(12);
      else if (e === 110) out.push(10);
      else if (e === 114) out.push(13);
      else if (e === 116) out.push(9);
      else if (e === 117) {
        const cp = read_hex4();
        if (cp >= 55296 && cp <= 56319) {
          if (i + 1 < n && s[i] === 92 && s[i + 1] === 117) {
            i += 2;
            const lo = read_hex4();
            if (lo >= 56320 && lo <= 57343)
              add_utf8(65536 + ((cp - 55296) << 10) + (lo - 56320));
            else throw "invalid";
          } else throw "invalid";
        } else if (cp >= 56320 && cp <= 57343) throw "invalid";
        else add_utf8(cp);
      } else throw "invalid";
    }
    else if (c < 32) throw "invalid";
    else { out.push(c); i++; }
  }
}
function __jscan_number(s, start) {
  const n = s.length;
  let i = start;
  function digit() { return i < n && s[i] >= 48 && s[i] <= 57; }
  if (i < n && s[i] === 45) i++;
  if (!digit()) throw (i >= n ? "eof" : "invalid");
  if (s[i] === 48) i++;
  else while (digit()) i++;
  if (i < n && s[i] === 46) {
    i++;
    if (!digit()) throw (i >= n ? "eof" : "invalid");
    while (digit()) i++;
  }
  if (i < n && (s[i] === 101 || s[i] === 69)) {
    i++;
    if (i < n && (s[i] === 43 || s[i] === 45)) i++;
    if (!digit()) throw (i >= n ? "eof" : "invalid");
    while (digit()) i++;
  }
  return i;
}
function __jscan_token(s, start, ended) {
  const n = s.length;
  let i = start;
  while (i < n && (s[i] === 32 || s[i] === 9 || s[i] === 10 ||
                   s[i] === 13 || s[i] === 44 || s[i] === 58)) i++;
  if (i >= n) return ended ? [15, null, n, 0] : [100, null, n, 1];
  const c = s[i];
  function lit(word, kind) {
    const wl = word.length;
    if (i + wl > n) return ended ? [-1, null, i, 2] : [100, null, i, 1];
    for (let k = 0; k < wl; k++)
      if (s[i + k] !== word.charCodeAt(k)) return [-1, null, i, 2];
    return [kind, null, i + wl, 0];
  }
  if (c === 123) return [0, null, i + 1, 0];
  if (c === 125) return [1, null, i + 1, 0];
  if (c === 91) return [2, null, i + 1, 0];
  if (c === 93) return [3, null, i + 1, 0];
  if (c === 116) return lit("true", 4);
  if (c === 102) return lit("false", 5);
  if (c === 110) return lit("null", 6);
  if (c === 34) {
    try {
      const r = __jscan_string(s, i);
      return [9, r[0], r[1], 0];
    } catch (e) {
      if (e === "eof")
        return ended ? [-1, null, i, 2] : [100, null, i, 1];
      return [-1, null, i, 2];
    }
  }
  if (c === 45 || (c >= 48 && c <= 57)) {
    try {
      const endpos = __jscan_number(s, i);
      if (endpos >= n && !ended) return [100, null, endpos, 1];
      return [7, s.slice(i, endpos), endpos, 0];
    } catch (e) {
      if (e === "eof")
        return ended ? [-1, null, i, 2] : [100, null, i, 1];
      return [-1, null, i, 2];
    }
  }
  return [-1, null, i, 2];
}
function __json_scanner_new(out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  const h = __fs_next++;
  __json_scanners.set(h,
    { text: new Uint8Array(0), pos: 0, slice: null, ended: false });
  __store(out, "u64", h);
  return 0;
}
function __json_scanner_feed(h, ptr, len) {
  const sc = __json_scanners.get(Math.trunc(h));
  if (sc === undefined) return 2;
  if (sc.ended) return 1;
  try {
    if (Math.trunc(len) > 0 && Math.trunc(ptr) === 0) return 1;
    const add = __bytes(ptr, len);
    if (add.length > 0) {
      const text = new Uint8Array(sc.text.length + add.length);
      text.set(sc.text, 0);
      text.set(add, sc.text.length);
      sc.text = text;
    }
    return 0;
  } catch (e) { return 1; }
}
function __json_scanner_end_input(h) {
  const sc = __json_scanners.get(Math.trunc(h));
  if (sc === undefined) return 2;
  sc.ended = true;
  return 0;
}
function __json_scanner_next(h, tok) {
  if (Math.trunc(tok) === 0) return 1;
  tok = Math.trunc(tok);
  __store(tok, "u32", 4294967295);
  __store(tok + 8, "ptr", 0);
  __store(tok + 16, "u64", 0);
  const sc = __json_scanners.get(Math.trunc(h));
  if (sc === undefined) return 2;
  const r = __jscan_token(sc.text, sc.pos, sc.ended);
  if (r[3] === 1) return 9;
  if (r[3] === 2) return 1;
  sc.pos = r[2];
  sc.slice = r[1];
  __store(tok, "u32", r[0]);
  if (r[1] !== null) {
    __store(tok + 8, "ptr", __intern(r[1]));
    __store(tok + 16, "u64", r[1].length);
  }
  return 0;
}
function __json_scanner_free(h) {
  return __json_scanners.delete(Math.trunc(h)) ? 0 : 2;
}
function __json_stream_new(ptr, len) {
  try {
    if (Math.trunc(len) > 0 && Math.trunc(ptr) === 0) return 0;
    const text = __bytes(ptr, len);
    const h = __fs_next++;
    __json_streams.set(h, { text: text, pos: 0, slice: null, ended: true });
    return h;
  } catch (e) { return 0; }
}
function __json_stream_next(h) {
  const sc = __json_streams.get(Math.trunc(h));
  if (sc === undefined) return 4294967295;
  const r = __jscan_token(sc.text, sc.pos, true);
  if (r[3] !== 0) return 4294967295;
  sc.pos = r[2];
  sc.slice = r[1];
  return r[0];
}
function __json_stream_get_slice_ptr(h) {
  const sc = __json_streams.get(Math.trunc(h));
  return sc !== undefined && sc.slice !== null ? __intern(sc.slice) : 0;
}
function __json_stream_get_slice_len(h) {
  const sc = __json_streams.get(Math.trunc(h));
  return sc !== undefined && sc.slice !== null ? sc.slice.length : 0;
}
function __json_stream_free(h) {
  return __json_streams.delete(Math.trunc(h)) ? 0 : 2;
}
const __regexes = new Map();
const __regex_matches = new Map();
const __regex_lists = new Map();
const __regex_buffers = new Map();
const __regex_splits = new Map();
function __rx_class_pred(name, code) {
  const az = code >= 97 && code <= 122, AZ = code >= 65 && code <= 90;
  const dg = code >= 48 && code <= 57;
  switch (name) {
    case "alpha": return az || AZ;
    case "digit": return dg;
    case "alnum": return az || AZ || dg;
    case "upper": return AZ;
    case "lower": return az;
    case "space": return code === 32 || code === 9 || code === 10 ||
      code === 12 || code === 13;
    case "blank": return code === 32 || code === 9;
    case "punct": return (code >= 33 && code <= 47) ||
      (code >= 58 && code <= 64) || (code >= 91 && code <= 96) ||
      (code >= 123 && code <= 126);
    case "cntrl": return code < 32 || code === 127;
    case "xdigit": return dg || (code >= 97 && code <= 102) ||
      (code >= 65 && code <= 70);
    case "graph": return code >= 33 && code <= 126;
    case "print": return code >= 32 && code <= 126;
    default: throw new Error("rx compile");
  }
}
function __rx_bitmap(pred) {
  const bm = new Uint8Array(32);
  for (let code = 0; code < 256; code++)
    if (pred(code)) bm[code >> 3] |= 1 << (code & 7);
  return bm;
}
function __rx_word_bitmap(neg) {
  return __rx_bitmap(code => {
    const is = (code >= 97 && code <= 122) || (code >= 65 && code <= 90) ||
      (code >= 48 && code <= 57) || code === 95;
    return is !== neg;
  });
}
function __rx_space_bitmap(neg) {
  return __rx_bitmap(code => {
    const is = code === 32 || code === 9 || code === 10 || code === 11 ||
      code === 12 || code === 13;
    return is !== neg;
  });
}
/* Parser: a line-for-line port of the interpreter's rx_parse_pattern
   (BRE when cflags&1 is clear, ERE when set; icase cflags&2, newline
   cflags&4).  Quirks are mirrored, not fixed: \d is a literal d,
   dot matches newline unless the newline flag is set, a+? is a
   stacked repeat (greedy, not lazy), and the POSIX class name scan
   skips its first letter exactly as there ([[:alpha:]] fails to
   compile, [[:aalpha:]] is the alpha class). */
function __rx_parse(s, extended, newline) {
  const n = s.length;
  let pos = 0, ngroups = 0;
  const err = () => { throw new Error("rx compile"); };
  const peek = () => pos < n ? s[pos] : -1;
  const peek2 = () => pos + 1 < n ? s[pos + 1] : -1;
  const bump = () => pos < n ? s[pos++] : -1;
  const isAltSep = () => extended ? peek() === 124
    : peek() === 92 && peek2() === 124;
  const isGroupClose = () => extended ? peek() === 41
    : peek() === 92 && peek2() === 41;
  function parseAlt() {
    const first = parseConcat();
    if (isAltSep()) {
      pos += extended ? 1 : 2;
      return ["alt", first, parseAlt()];
    }
    return first;
  }
  function parseConcat() {
    let accAny = false, last = ["empty"];
    while (pos < n && !isAltSep() && !isGroupClose()) {
      const item = parseRepeat(!accAny);
      accAny = true;
      last = last[0] === "empty" ? item : ["concat", last, item];
    }
    return last;
  }
  function parseRepeat(firstInConcat) {
    let node = parseAtom(firstInConcat);
    const quantAhead = () => {
      const c = peek();
      if (c === 42) return true;
      if (extended) return c === 43 || c === 63 || c === 123;
      return c === 92 && (peek2() === 43 || peek2() === 63 || peek2() === 123);
    };
    while (quantAhead()) {
      const c = peek();
      if (c === 42) { pos++; node = ["repeat", node, 0, -1]; }
      else if (c === 43) { pos++; node = ["repeat", node, 1, -1]; }
      else if (c === 63) { pos++; node = ["repeat", node, 0, 1]; }
      else if (c === 123) { pos++; node = parseInterval(node); }
      else {
        pos++;
        const c2 = bump();
        if (c2 === 43) node = ["repeat", node, 1, -1];
        else if (c2 === 63) node = ["repeat", node, 0, 1];
        else if (c2 === 123) node = parseInterval(node);
        else err();
      }
    }
    return node;
  }
  function parseInterval(node) {
    const readUint = () => {
      let acc = 0n, any = false;
      while (pos < n && s[pos] >= 48 && s[pos] <= 57) {
        acc = BigInt.asIntN(63, acc * 10n + BigInt(s[pos] - 48));
        any = true;
        pos++;
      }
      return any ? Number(acc) : null;
    };
    const lo = readUint();
    if (lo === null) err();
    let hi;
    if (peek() === 44) {
      pos++;
      const v = readUint();
      hi = v === null ? -1 : v;
    } else hi = lo;
    const closeOk = extended ? peek() === 125
      : peek() === 92 && peek2() === 125;
    if (!closeOk) err();
    pos += extended ? 1 : 2;
    if (lo > 255 || hi > 255 || (hi >= 0 && hi < lo)) err();
    return ["repeat", node, lo, hi];
  }
  function parseEscape() {
    const c2 = bump();
    if (c2 < 0) err();
    if (c2 >= 49 && c2 <= 57) {
      const g = c2 - 48;
      if (g > ngroups) err();
      return ["backref", g];
    }
    if (c2 === 98) return ["wb", 0];
    if (c2 === 66) return ["wb", 1];
    if (c2 === 60) return ["wb", 2];
    if (c2 === 62) return ["wb", 3];
    if (c2 === 119) return ["class", __rx_word_bitmap(false)];
    if (c2 === 87) return ["class", __rx_word_bitmap(true)];
    if (c2 === 115) return ["class", __rx_space_bitmap(false)];
    if (c2 === 83) return ["class", __rx_space_bitmap(true)];
    return ["char", c2];
  }
  function parseAtom(first) {
    const c = bump();
    if (c < 0) return ["empty"];
    if (c === 40 && extended) {
      const slot = ++ngroups;
      const body = parseAlt();
      if (isGroupClose()) { pos++; return ["group", slot, body]; }
      err();
    }
    if (c === 92 && !extended && peek() === 40) {
      pos++;
      const slot = ++ngroups;
      const body = parseAlt();
      if (isGroupClose()) { pos += 2; return ["group", slot, body]; }
      err();
    }
    if (c === 92) return parseEscape();
    if (c === 46) return ["any", !newline];
    if (c === 91) return ["class", parseClass()];
    if (c === 94) return extended || first ? ["bol"] : ["char", 94];
    if (c === 36) {
      const atEnd = pos >= n || isAltSep() || isGroupClose();
      return extended || atEnd ? ["eol"] : ["char", 36];
    }
    if (extended && (c === 42 || c === 43 || c === 63)) err();
    return ["char", c];
  }
  function parseClass() {
    const bm = new Uint8Array(32);
    let negate = false;
    if (peek() === 94) { negate = true; pos++; }
    let first = true;
    const setChar = code => { bm[code >> 3] |= 1 << (code & 7); };
    for (;;) {
      const c = peek();
      if (c < 0) err();
      if (c === 93 && !first) { pos++; break; }
      first = false;
      parseClassItem(setChar);
    }
    if (negate) {
      for (let i = 0; i < 32; i++) bm[i] = 255 - bm[i];
      if (newline) bm[10 >> 3] &= 255 - (1 << (10 & 7));
    }
    return bm;
  }
  function parseClassItem(setChar) {
    const c1 = bump();
    if (c1 < 0) err();
    if (c1 === 91 && peek() === 58) {
      pos += 2;
      const start = pos;
      let e = start;
      for (;;) {
        if (e + 1 >= n) err();
        if (s[e] === 58 && s[e + 1] === 93) break;
        e++;
      }
      let name = "";
      for (let i = start; i < e; i++) name += String.fromCharCode(s[i]);
      pos = e + 2;
      for (let code = 0; code < 256; code++)
        if (__rx_class_pred(name, code)) setChar(code);
    } else if (c1 === 91 && (peek() === 46 || peek() === 61)) {
      pos++;
      const x = bump();
      if (x < 0) err();
      setChar(x);
      if (bump() < 0 || bump() < 0) err();
    } else if (peek() === 45) {
      pos++;
      const c2 = peek();
      if (c2 === 93) { setChar(c1); setChar(45); }
      else if (c2 >= 0) {
        pos++;
        if (c2 < c1) err();
        for (let code = c1; code <= c2; code++) setChar(code);
      } else err();
    } else setChar(c1);
  }
  const ast = parseAlt();
  if (pos < n) err();
  return [ast, ngroups];
}
function __rx_compile_ast(ast, ngroups, icase, newline) {
  const prog = [];
  const emit = inst => { prog.push(inst); return prog.length - 1; };
  function gen(node) {
    switch (node[0]) {
      case "empty": break;
      case "char": emit(["char", node[1]]); break;
      case "any": emit(["any", node[1]]); break;
      case "class": emit(["class", node[1]]); break;
      case "bol": emit(["bol"]); break;
      case "eol": emit(["eol"]); break;
      case "group":
        emit(["save", node[1] * 2]);
        gen(node[2]);
        emit(["save", node[1] * 2 + 1]);
        break;
      case "concat": gen(node[1]); gen(node[2]); break;
      case "alt": {
        const splitAt = emit(["split", 0, 0]);
        const branchA = prog.length;
        gen(node[1]);
        const jmpAt = emit(["jmp", 0]);
        const branchB = prog.length;
        prog[splitAt] = ["split", branchA, branchB];
        gen(node[2]);
        prog[jmpAt] = ["jmp", prog.length];
        break;
      }
      case "repeat": {
        const body = node[1], lo = node[2], hi = node[3];
        if (hi < 0) {
          if (lo === 0) {
            const splitAt = emit(["split", 0, 0]);
            const bodyPc = prog.length;
            gen(body);
            emit(["jmp", splitAt]);
            prog[splitAt] = ["split", bodyPc, prog.length];
          } else {
            for (let i = 2; i <= lo; i++) gen(body);
            const bodyPc = prog.length;
            gen(body);
            const splitAt = emit(["split", bodyPc, 0]);
            prog[splitAt] = ["split", bodyPc, prog.length];
          }
        } else {
          for (let i = 1; i <= lo; i++) gen(body);
          const patches = [];
          for (let i = 0; i < hi - lo; i++) {
            const splitAt = emit(["split", 0, 0]);
            patches.push(splitAt);
            prog[splitAt] = ["split", prog.length, 0];
            gen(body);
          }
          const after = prog.length;
          for (const p of patches) prog[p] = ["split", prog[p][1], after];
        }
        break;
      }
      case "backref": emit(["backref", node[1]]); break;
      case "wb": emit(["wb", node[1]]); break;
    }
  }
  emit(["save", 0]);
  gen(ast);
  emit(["save", 1]);
  emit(["match"]);
  return { insts: prog, ngroups: ngroups, icase: icase, newline: newline };
}
function __rx_lower(c) { return c >= 65 && c <= 90 ? c + 32 : c; }
function __rx_upper(c) { return c >= 97 && c <= 122 ? c - 32 : c; }
function __rx_char_eq(icase, a, b) {
  return icase ? __rx_lower(a) === __rx_lower(b) : a === b;
}
function __rx_is_word(c) {
  return (c >= 97 && c <= 122) || (c >= 65 && c <= 90) ||
    (c >= 48 && c <= 57) || c === 95;
}
/* Backtracking VM ported from rx_exec, including the 2000000-step
   cap per start position (a capped start simply fails, then the
   next start is tried) and leftmost-first alternation. */
function __rx_exec(prog, text, rangeStart, rangeEnd) {
  const insts = prog.insts, ntext = text.length;
  const caps = new Array(2 * (prog.ngroups + 1)).fill(-1);
  let steps = 0;
  const bolOk = sp => sp === rangeStart ||
    (prog.newline && sp > 0 && sp <= ntext && text[sp - 1] === 10);
  const eolOk = sp => sp === rangeEnd ||
    (prog.newline && sp < rangeEnd && text[sp] === 10);
  const wordAt = sp => sp >= 0 && sp < ntext && __rx_is_word(text[sp]);
  function run(pc, sp) {
    if (++steps > 2000000) return false;
    const inst = insts[pc];
    switch (inst[0]) {
      case "char":
        return sp < rangeEnd &&
          __rx_char_eq(prog.icase, text[sp], inst[1]) && run(pc + 1, sp + 1);
      case "any":
        return sp < rangeEnd && (inst[1] || text[sp] !== 10) &&
          run(pc + 1, sp + 1);
      case "class": {
        if (sp >= rangeEnd) return false;
        const bm = inst[1], c = text[sp];
        const test = ch => (bm[ch >> 3] & (1 << (ch & 7))) !== 0;
        const ok = test(c) || (prog.icase &&
          (test(__rx_upper(c)) || test(__rx_lower(c))));
        return ok && run(pc + 1, sp + 1);
      }
      case "bol": return bolOk(sp) && run(pc + 1, sp);
      case "eol": return eolOk(sp) && run(pc + 1, sp);
      case "save": {
        const old = caps[inst[1]];
        caps[inst[1]] = sp;
        if (run(pc + 1, sp)) return true;
        caps[inst[1]] = old;
        return false;
      }
      case "split": return run(inst[1], sp) || run(inst[2], sp);
      case "jmp": return run(inst[1], sp);
      case "match": return true;
      case "backref": {
        const gs = caps[inst[1] * 2], ge = caps[inst[1] * 2 + 1];
        if (gs < 0 || ge < 0) return false;
        const len = ge - gs;
        if (sp + len > rangeEnd) return false;
        for (let i = 0; i < len; i++)
          if (!__rx_char_eq(prog.icase, text[sp + i], text[gs + i]))
            return false;
        return run(pc + 1, sp + len);
      }
      case "wb": {
        const before = wordAt(sp - 1), after = wordAt(sp);
        const ok = inst[1] === 0 ? before !== after
          : inst[1] === 1 ? before === after
          : inst[1] === 2 ? !before && after
          : before && !after;
        return ok && run(pc + 1, sp);
      }
    }
    return false;
  }
  for (let start = rangeStart; start <= rangeEnd; start++) {
    caps.fill(-1);
    steps = 0;
    if (run(0, start)) return caps.slice();
  }
  return null;
}
function __rx_groups(caps, ngroups) {
  const groups = [];
  for (let i = 0; i <= ngroups; i++) {
    const so = caps[i * 2], eo = caps[i * 2 + 1];
    groups.push(so < 0 || eo < 0 ? null : [so, eo]);
  }
  return groups;
}
function __rx_collect(prog, text) {
  const n = text.length, acc = [];
  let pos = 0;
  while (pos <= n) {
    const caps = __rx_exec(prog, text, pos, n);
    if (caps === null) break;
    const groups = __rx_groups(caps, prog.ngroups);
    const ms = groups[0] ? groups[0][0] : pos;
    const me = groups[0] ? groups[0][1] : pos;
    acc.push(groups);
    pos = me === ms ? me + 1 : me;
  }
  return acc;
}
function __rx_expand(parts, text, groups, replacement) {
  const total = groups.length - 1;
  const appendGroup = idx => {
    if (idx < groups.length && groups[idx] !== null)
      parts.push(text.subarray(groups[idx][0], groups[idx][1]));
  };
  const n = replacement.length;
  let i = 0;
  while (i < n) {
    const c = replacement[i];
    if (c !== 36 || i + 1 >= n) {
      parts.push(replacement.subarray(i, i + 1));
      i++;
      continue;
    }
    const next = replacement[i + 1];
    if (next === 36) { parts.push(replacement.subarray(i, i + 1)); i += 2; }
    else if (next === 38) { appendGroup(0); i += 2; }
    else if (next === 96) {
      if (groups[0] !== null) parts.push(text.subarray(0, groups[0][0]));
      i += 2;
    } else if (next === 39) {
      if (groups[0] !== null)
        parts.push(text.subarray(groups[0][1], text.length));
      i += 2;
    } else if (next >= 49 && next <= 57) {
      const d1 = next - 48;
      let consumed = 0;
      if (i + 2 < n && replacement[i + 2] >= 48 && replacement[i + 2] <= 57) {
        const nn = d1 * 10 + (replacement[i + 2] - 48);
        if (nn >= 1 && nn <= total) { appendGroup(nn); consumed = 3; }
      }
      if (consumed === 0 && d1 <= total) { appendGroup(d1); consumed = 2; }
      if (consumed === 0) { parts.push(replacement.subarray(i, i + 1)); i++; }
      else i += consumed;
    } else {
      parts.push(replacement.subarray(i, i + 1));
      i++;
    }
  }
}
function __rx_concat(parts) {
  let total = 0;
  for (const p of parts) total += p.length;
  const out = new Uint8Array(total);
  let off = 0;
  for (const p of parts) { out.set(p, off); off += p.length; }
  return out;
}
function __rx_build_replace(prog, text, replacement, global) {
  const parts = [];
  if (!global) {
    const caps = __rx_exec(prog, text, 0, text.length);
    if (caps === null) parts.push(text);
    else {
      const groups = __rx_groups(caps, prog.ngroups);
      const ms = groups[0] ? groups[0][0] : 0;
      const me = groups[0] ? groups[0][1] : 0;
      parts.push(text.subarray(0, ms));
      __rx_expand(parts, text, groups, replacement);
      parts.push(text.subarray(me, text.length));
    }
  } else {
    let last = 0;
    for (const groups of __rx_collect(prog, text)) {
      const ms = groups[0] ? groups[0][0] : last;
      const me = groups[0] ? groups[0][1] : last;
      parts.push(text.subarray(last, ms));
      __rx_expand(parts, text, groups, replacement);
      last = me;
    }
    parts.push(text.subarray(last, text.length));
  }
  return __rx_concat(parts);
}
function __rx_build_split(prog, text, limit) {
  const n = text.length;
  const limitN = limit === 0 ? Infinity : limit;
  const pieces = [];
  let count = 0, done = false;
  const push = o => { pieces.push(o); count++; };
  if (n === 0) {
    if (__rx_exec(prog, text, 0, 0) === null) push([0, 0]);
  } else {
    let p = 0, q = 0;
    while (!done && q <= n) {
      const caps = __rx_exec(prog, text, q, n);
      if (caps === null) { q = n + 1; break; }
      const groups = __rx_groups(caps, prog.ngroups);
      const ms = groups[0] ? groups[0][0] : q;
      const me = groups[0] ? groups[0][1] : q;
      if (me === p) {
        q = me + 1;
      } else {
        push([p, ms]);
        if (count >= limitN) done = true;
        else {
          for (let gi = 1; gi < groups.length && !done; gi++) {
            push(groups[gi]);
            if (count >= limitN) done = true;
          }
          if (!done) { p = me; q = me; }
        }
      }
    }
    if (!done) push([p, n]);
  }
  return pieces;
}
function __rx_text(ptr, len) {
  if (Math.trunc(len) > 0 && Math.trunc(ptr) === 0) return null;
  const text = __bytes(ptr, len);
  return text.includes(0) ? null : text;
}
function __regex_compile(ptr, len, flags) {
  try {
    if (Math.trunc(len) > 0 && Math.trunc(ptr) === 0) return 0;
    let pat = __bytes(ptr, len);
    const zi = pat.indexOf(0);
    if (zi >= 0) pat = pat.subarray(0, zi);
    const cflags = Math.trunc(flags);
    const parsed = __rx_parse(pat, (cflags & 1) !== 0, (cflags & 4) !== 0);
    const prog = __rx_compile_ast(parsed[0], parsed[1],
      (cflags & 2) !== 0, (cflags & 4) !== 0);
    const h = __fs_next++;
    __regexes.set(h, prog);
    return h;
  } catch (e) { return 0; }
}
function __regex_match(re, ptr, len) {
  const prog = __regexes.get(Math.trunc(re));
  if (prog === undefined) return 0;
  try {
    const text = __rx_text(ptr, len);
    if (text === null) return 0;
    const caps = __rx_exec(prog, text, 0, text.length);
    if (caps === null) return 0;
    const h = __fs_next++;
    __regex_matches.set(h,
      { text: text, groups: __rx_groups(caps, prog.ngroups) });
    return h;
  } catch (e) { return 0; }
}
function __regex_group(re, idx, what) {
  const md = __regex_matches.get(Math.trunc(re));
  const gi = Math.trunc(idx);
  if (md === undefined || gi < 0 || gi >= md.groups.length) return 0;
  const g = md.groups[gi];
  if (g === null) return 0;
  if (what === 0) return __intern(md.text.subarray(g[0], g[1]));
  if (what === 1) return g[1] - g[0];
  return g[0];
}
function __regex_group_count(re) {
  const prog = __regexes.get(Math.trunc(re));
  return prog === undefined ? 0 : prog.ngroups + 1;
}
function __regex_match_all(re, ptr, len) {
  const prog = __regexes.get(Math.trunc(re));
  if (prog === undefined) return 0;
  try {
    const text = __rx_text(ptr, len);
    if (text === null) return 0;
    const h = __fs_next++;
    __regex_lists.set(h, { text: text, matches: __rx_collect(prog, text) });
    return h;
  } catch (e) { return 0; }
}
function __regex_match_list_count(l) {
  const ld = __regex_lists.get(Math.trunc(l));
  return ld === undefined ? 0 : ld.matches.length;
}
function __regex_match_list_at(l, idx) {
  const ld = __regex_lists.get(Math.trunc(l));
  const i = Math.trunc(idx);
  if (ld === undefined || i < 0 || i >= ld.matches.length) return 0;
  const h = __fs_next++;
  __regex_matches.set(h, { text: ld.text, groups: ld.matches[i] });
  return h;
}
function __regex_replace(re, ptr, len, rptr, rlen, global) {
  const prog = __regexes.get(Math.trunc(re));
  if (prog === undefined) return 0;
  try {
    if ((Math.trunc(len) > 0 && Math.trunc(ptr) === 0) ||
        (Math.trunc(rlen) > 0 && Math.trunc(rptr) === 0)) return 0;
    const text = __bytes(ptr, len);
    if (text.includes(0)) return 0;
    const repl = __bytes(rptr, rlen);
    const out = __rx_build_replace(prog, text, repl, global);
    const h = __fs_next++;
    __regex_buffers.set(h, out);
    return h;
  } catch (e) { return 0; }
}
function __regex_buffer_data(b) {
  const buf = __regex_buffers.get(Math.trunc(b));
  return buf === undefined ? 0 : __intern(buf);
}
function __regex_buffer_len(b) {
  const buf = __regex_buffers.get(Math.trunc(b));
  return buf === undefined ? 0 : buf.length;
}
function __regex_split(re, ptr, len, limit) {
  const prog = __regexes.get(Math.trunc(re));
  if (prog === undefined) return 0;
  try {
    const text = __rx_text(ptr, len);
    if (text === null) return 0;
    const h = __fs_next++;
    __regex_splits.set(h,
      { text: text, pieces: __rx_build_split(prog, text, Math.trunc(limit)) });
    return h;
  } catch (e) { return 0; }
}
function __regex_split_count(l) {
  const sd = __regex_splits.get(Math.trunc(l));
  return sd === undefined ? 0 : sd.pieces.length;
}
function __regex_split_piece(l, idx, what) {
  const sd = __regex_splits.get(Math.trunc(l));
  const i = Math.trunc(idx);
  if (sd === undefined || i < 0 || i >= sd.pieces.length) return 0;
  const piece = sd.pieces[i];
  if (piece === null) return 0;
  return what === 0
    ? __intern(sd.text.subarray(piece[0], piece[1]))
    : piece[1] - piece[0];
}
const __idmaps = new Map();
const __idsets = new Map();
const __globals_u64 = new Map();
const __globals_bytes = new Map();
function __id_key(k) { return BigInt(Math.trunc(k)).toString(); }
function __bytes_key(bytes) {
  let s = "";
  for (let i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i]);
  return s;
}
function __idmap_new(out) {
  const h = __fs_next++;
  __idmaps.set(h, new Map());
  __store(out, "u64", h);
  return 0;
}
function __idset_new(out) {
  const h = __fs_next++;
  __idsets.set(h, new Set());
  __store(out, "u64", h);
  return 0;
}
function __idmap_of(h) {
  h = Math.trunc(h);
  if (h === 0) return 1;
  const m = __idmaps.get(h);
  return m === undefined ? 3 : m;
}
function __idset_of(h) {
  h = Math.trunc(h);
  if (h === 0) return 1;
  const m = __idsets.get(h);
  return m === undefined ? 3 : m;
}
function __idmap_set(is_u64, h, key, a, b) {
  const m = __idmap_of(h);
  if (typeof m === "number") return m;
  let v;
  if (is_u64) {
    v = new Uint8Array(8);
    new DataView(v.buffer).setBigInt64(0, BigInt(Math.trunc(a)), true);
  } else v = __bytes(a, b);
  m.set(__id_key(key), v);
  return 0;
}
function __copy_out(v, buf, cap, out_len) {
  cap = Math.trunc(cap);
  __store(out_len, "u64", v.length);
  const to_copy = Math.min(cap, v.length);
  if (to_copy > 0 && Math.trunc(buf) !== 0)
    __mem.set(v.subarray(0, to_copy), Math.trunc(buf));
  return cap < v.length ? 9 : 0;
}
function __idmap_get(h, key, buf, cap, out_len) {
  const m = __idmap_of(h);
  if (typeof m === "number") return m;
  const v = m.get(__id_key(key));
  if (v === undefined) {
    __store(out_len, "u64", 0);
    return 3;
  }
  return __copy_out(v, buf, cap, out_len);
}
function __idmap_get_u64(h, key, out) {
  const m = __idmap_of(h);
  if (typeof m === "number") return m;
  const v = m.get(__id_key(key));
  if (v === undefined) return 3;
  if (v.length !== 8) return 1;
  __dv.setBigInt64(Math.trunc(out),
    new DataView(v.buffer, v.byteOffset, 8).getBigInt64(0, true), true);
  return 0;
}
function __idmap_has(h, key, out) {
  const m = __idmap_of(h);
  if (typeof m === "number") return m;
  __store(out, "u64", m.has(__id_key(key)) ? 1 : 0);
  return 0;
}
function __idmap_remove(h, key) {
  const m = __idmap_of(h);
  if (typeof m === "number") return m;
  return m.delete(__id_key(key)) ? 0 : 3;
}
function __idmap_len(h, out) {
  const m = __idmap_of(h);
  if (typeof m === "number") return m;
  __store(out, "u64", m.size);
  return 0;
}
function __idmap_clear(h) {
  const m = __idmap_of(h);
  if (typeof m === "number") return m;
  m.clear();
  return 0;
}
function __idset_add(h, key) {
  const m = __idset_of(h);
  if (typeof m === "number") return m;
  m.add(__id_key(key));
  return 0;
}
function __idset_has(h, key, out) {
  const m = __idset_of(h);
  if (typeof m === "number") return m;
  __store(out, "u64", m.has(__id_key(key)) ? 1 : 0);
  return 0;
}
function __idset_remove(h, key) {
  const m = __idset_of(h);
  if (typeof m === "number") return m;
  return m.delete(__id_key(key)) ? 0 : 3;
}
function __idset_len(h, out) {
  const m = __idset_of(h);
  if (typeof m === "number") return m;
  __store(out, "u64", m.size);
  return 0;
}
function __idset_clear(h) {
  const m = __idset_of(h);
  if (typeof m === "number") return m;
  m.clear();
  return 0;
}
function __global_u64_add(nptr, nlen, delta, out) {
  const key = __bytes_key(__bytes(nptr, nlen));
  const cur = __globals_u64.get(key);
  const nv = BigInt.asIntN(64,
    (cur === undefined ? 0n : cur) + BigInt(Math.trunc(delta)));
  __globals_u64.set(key, nv);
  __dv.setBigUint64(Math.trunc(out), BigInt.asUintN(64, nv), true);
  return 0;
}
function __global_u64_set(nptr, nlen, value) {
  const key = __bytes_key(__bytes(nptr, nlen));
  __globals_u64.set(key, BigInt.asIntN(64, BigInt(Math.trunc(value))));
  return 0;
}
function __global_u64_set_once(nptr, nlen, value, out) {
  const key = __bytes_key(__bytes(nptr, nlen));
  const already = __globals_u64.has(key);
  if (!already)
    __globals_u64.set(key, BigInt.asIntN(64, BigInt(Math.trunc(value))));
  __store(out, "u64", already ? 1 : 0);
  return 0;
}
function __global_bytes_set(nptr, nlen, vptr, vlen) {
  const key = __bytes_key(__bytes(nptr, nlen));
  __globals_bytes.set(key, __bytes(vptr, vlen));
  return 0;
}
function __global_bytes_get(nptr, nlen, buf, cap, out_len) {
  const key = __bytes_key(__bytes(nptr, nlen));
  const v = __globals_bytes.get(key);
  if (v === undefined) {
    __store(out_len, "u64", 0);
    return 3;
  }
  return __copy_out(v, buf, cap, out_len);
}
function __global_u64_get(nptr, nlen, out) {
  const key = __bytes_key(__bytes(nptr, nlen));
  const cur = __globals_u64.get(key);
  if (cur === undefined) {
    __store(out, "u64", 0);
    return 3;
  }
  __dv.setBigUint64(Math.trunc(out), BigInt.asUintN(64, cur), true);
  return 0;
}
const __toml_docs = new Map();
let __toml_err = "";
function __tval(k) {
  return { k: k, b: false, i: 0n, f: 0, s: new Uint8Array(0), a: [],
           o: [], aot: false, created: 0, header: false };
}
function __toml_table(created) {
  const v = __tval(7);
  v.created = created;
  return v;
}
function __toml_parse_doc(src) {
  const n = src.length;
  let pos = 0;
  function fail(dup, msg) {
    let line = 1, col = 1;
    const upto = Math.min(pos, n);
    for (let i = 0; i < upto; i++) {
      if (src[i] === 10) { line++; col = 1; } else col++;
    }
    throw { toml: "toml: " + (dup ? "duplicate key" : "syntax error") +
                  " (" + msg + ") at line " + line + ", col " + col };
  }
  function peek() { return pos < n ? src[pos] : -1; }
  function skip_inline_ws() {
    while (pos < n && (src[pos] === 32 || src[pos] === 9)) pos++;
  }
  function skip_comment() {
    if (peek() === 35) while (pos < n && src[pos] !== 10) pos++;
  }
  function skip_trivia() {
    while (pos < n) {
      const c = src[pos];
      if (c === 32 || c === 9 || c === 10 || c === 13) pos++;
      else if (c === 35) skip_comment();
      else break;
    }
  }
  function expect_eol() {
    skip_inline_ws();
    skip_comment();
    if (pos < n) {
      if (src[pos] === 13) pos++;
      if (pos < n && src[pos] === 10) pos++;
      else fail(false, "expected end of line");
    }
  }
  function add_utf8(out, cp) {
    if (cp < 128) out.push(cp);
    else if (cp < 2048) out.push(192 | (cp >> 6), 128 | (cp & 63));
    else if (cp < 65536)
      out.push(224 | (cp >> 12), 128 | ((cp >> 6) & 63), 128 | (cp & 63));
    else
      out.push(240 | (cp >> 18), 128 | ((cp >> 12) & 63),
               128 | ((cp >> 6) & 63), 128 | (cp & 63));
  }
  function parse_escape(out) {
    const c = peek();
    if (c < 0) fail(false, "dangling escape");
    pos++;
    if (c === 98) out.push(8);
    else if (c === 116) out.push(9);
    else if (c === 110) out.push(10);
    else if (c === 102) out.push(12);
    else if (c === 114) out.push(13);
    else if (c === 34) out.push(34);
    else if (c === 92) out.push(92);
    else if (c === 101) out.push(27);
    else if (c === 117 || c === 85) {
      const digits = c === 117 ? 4 : 8;
      if (pos + digits > n) fail(false, "short unicode escape");
      const hex = __decoder.decode(src.subarray(pos, pos + digits));
      if (!/^_?[0-9a-fA-F](_?[0-9a-fA-F])*$/.test(hex))
        fail(false, "bad unicode escape");
      const cp = parseInt(hex.replace(/_/g, ""), 16);
      pos += digits;
      if (cp > 1114111 || (cp >= 55296 && cp <= 57343))
        fail(false, "invalid unicode scalar");
      add_utf8(out, cp);
    } else fail(false, "unknown escape");
  }
  function starts_with(s) {
    if (pos + s.length > n) return false;
    for (let i = 0; i < s.length; i++)
      if (src[pos + i] !== s.charCodeAt(i)) return false;
    return true;
  }
  function parse_basic_string(multiline) {
    const out = [];
    if (multiline) {
      if (peek() === 13) pos++;
      if (peek() === 10) pos++;
    }
    while (true) {
      const c = peek();
      if (c < 0) fail(false, "unterminated string");
      if (multiline && starts_with("\"\"\"")) {
        pos += 3;
        let extra = 0;
        while (extra < 2 && peek() === 34) { out.push(34); pos++; extra++; }
        break;
      } else if (!multiline && c === 34) { pos++; break; }
      else if (!multiline && c === 10) fail(false, "newline in string");
      else if (c === 92) {
        pos++;
        let trimmed = false;
        if (multiline) {
          let p = pos, saw = false;
          while (p < n && (src[p] === 32 || src[p] === 9 ||
                           src[p] === 10 || src[p] === 13)) {
            saw = true; p++;
          }
          if (saw) { pos = p; trimmed = true; }
        }
        if (!trimmed) parse_escape(out);
      } else { out.push(c); pos++; }
    }
    return new Uint8Array(out);
  }
  function parse_literal_string(multiline) {
    const out = [];
    if (multiline) {
      if (peek() === 13) pos++;
      if (peek() === 10) pos++;
    }
    while (true) {
      const c = peek();
      if (c < 0) fail(false, "unterminated literal string");
      if (multiline && starts_with("'''")) {
        pos += 3;
        let extra = 0;
        while (extra < 2 && peek() === 39) { out.push(39); pos++; extra++; }
        break;
      } else if (!multiline && c === 39) { pos++; break; }
      else if (!multiline && c === 10)
        fail(false, "newline in literal string");
      else { out.push(c); pos++; }
    }
    return new Uint8Array(out);
  }
  function is_bare(c) {
    return (c >= 65 && c <= 90) || (c >= 97 && c <= 122) ||
           (c >= 48 && c <= 57) || c === 95 || c === 45;
  }
  function parse_key_segment() {
    skip_inline_ws();
    const c = peek();
    if (c < 0) fail(false, "expected key");
    if (c === 34) { pos++; return parse_basic_string(false); }
    if (c === 39) { pos++; return parse_literal_string(false); }
    const start = pos;
    while (pos < n && is_bare(src[pos])) pos++;
    if (pos === start) fail(false, "expected key");
    return src.slice(start, pos);
  }
  function parse_dotted_key() {
    const segs = [];
    while (true) {
      segs.push(parse_key_segment());
      skip_inline_ws();
      if (peek() === 46) pos++; else break;
    }
    return segs;
  }
  function find_entry(table, key) {
    for (let i = 0; i < table.o.length; i++)
      if (__jkey_eq(table.o[i][0], key)) return table.o[i][1];
    return null;
  }
  function descend(v) {
    if (v.k === 7) {
      if (v.created === 3) fail(false, "cannot extend an inline table");
      return v;
    }
    if (v.k === 6 && v.aot) {
      const last = v.a[v.a.length - 1];
      if (last !== undefined && last.k === 7) return last;
      fail(false, "empty array of tables");
    }
    fail(false, "key conflicts with an existing value");
  }
  function navigate(root, segs, flavor) {
    let current = root;
    for (const seg of segs) {
      const entry = find_entry(current, seg);
      if (entry !== null) current = descend(entry);
      else {
        const t = __toml_table(flavor);
        current.o.push([seg, t]);
        current = t;
      }
    }
    return current;
  }
  function insert_value(table, key, value) {
    if (find_entry(table, key) !== null)
      fail(true, __decoder.decode(key));
    table.o.push([key, value]);
  }
  function parse_bare_token() {
    const start = pos;
    while (pos < n) {
      const c = src[pos];
      if (c === 32 || c === 9 || c === 10 || c === 13 || c === 44 ||
          c === 93 || c === 125 || c === 35) break;
      pos++;
    }
    return src.slice(start, pos);
  }
  function is_digit(c) { return c >= 48 && c <= 57; }
  function looks_like_datetime(tok) {
    const m = tok.length;
    return (m >= 5 && is_digit(tok[0]) && is_digit(tok[1]) &&
            is_digit(tok[2]) && is_digit(tok[3]) && tok[4] === 45) ||
           (m >= 5 && is_digit(tok[0]) && is_digit(tok[1]) && tok[2] === 58);
  }
  function parse_int_token(cleaned) {
    const m = cleaned.length;
    if (m === 0) return null;
    let i = 0, neg = false;
    if (cleaned[0] === 43 || cleaned[0] === 45) {
      neg = cleaned[0] === 45; i = 1;
    }
    let base = 10n;
    if (i + 1 < m && cleaned[i] === 48) {
      if (cleaned[i + 1] === 120) { base = 16n; i += 2; }
      else if (cleaned[i + 1] === 111) { base = 8n; i += 2; }
      else if (cleaned[i + 1] === 98) { base = 2n; i += 2; }
    }
    if (i >= m) return null;
    const limit = neg ? 9223372036854775808n : 9223372036854775807n;
    let acc = 0n;
    for (; i < m; i++) {
      const c = cleaned[i];
      let d;
      if (is_digit(c)) d = c - 48;
      else if (c >= 97 && c <= 102) d = c - 87;
      else if (c >= 65 && c <= 70) d = c - 55;
      else return null;
      if (BigInt(d) >= base) return null;
      if (acc > (limit - BigInt(d)) / base) return null;
      acc = acc * base + BigInt(d);
    }
    return neg ? -acc : acc;
  }
  function parse_float_token(cleaned) {
    const txt = __decoder.decode(cleaned);
    const m = cleaned.length;
    let i = 0;
    if (m > 0 && (cleaned[0] === 43 || cleaned[0] === 45)) i = 1;
    const rest = txt.slice(i);
    if (rest === "inf") return cleaned[0] === 45 ? -Infinity : Infinity;
    if (rest === "nan") return NaN;
    let digits = 0;
    while (i < m && is_digit(cleaned[i])) { i++; digits++; }
    let frac = 0;
    if (i < m && cleaned[i] === 46) {
      i++;
      while (i < m && is_digit(cleaned[i])) { i++; frac++; }
    }
    if (digits === 0 && frac === 0) return null;
    if (i < m && (cleaned[i] === 101 || cleaned[i] === 69)) {
      i++;
      if (i < m && (cleaned[i] === 43 || cleaned[i] === 45)) i++;
      let ed = 0;
      while (i < m && is_digit(cleaned[i])) { i++; ed++; }
      if (ed === 0) i = -1;
    }
    if (i !== m) return null;
    return Number(txt);
  }
  function validate_scalar(tok) {
    const m = tok.length;
    function digit_at(i) { return i < m && is_digit(tok[i]); }
    function num(i, len) {
      if (i + len > m) return null;
      let acc = 0;
      for (let j = i; j < i + len; j++) {
        if (!is_digit(tok[j])) return null;
        acc = acc * 10 + (tok[j] - 48);
      }
      return acc;
    }
    function digits_us(i, is_dig) {
      let j = i, count = 0, prev = false;
      while (true) {
        if (j < m && is_dig(tok[j])) { j++; count++; prev = true; }
        else if (j < m && tok[j] === 95 && prev && j + 1 < m &&
                 is_dig(tok[j + 1])) { j++; prev = false; }
        else break;
      }
      return [count, j];
    }
    function valid_date(i) {
      const y = num(i, 4), mo = num(i + 5, 2), d = num(i + 8, 2);
      if (y === null || mo === null || d === null) return null;
      if (!(i + 10 <= m && tok[i + 4] === 45 && tok[i + 7] === 45 &&
            mo >= 1 && mo <= 12)) return null;
      const leap = y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0);
      const dim = mo === 2 ? (leap ? 29 : 28)
        : (mo === 4 || mo === 6 || mo === 9 || mo === 11) ? 30 : 31;
      return d >= 1 && d <= dim ? i + 10 : null;
    }
    function valid_time(i) {
      const h = num(i, 2), mi = num(i + 3, 2), sec = num(i + 6, 2);
      if (h === null || mi === null || sec === null) return null;
      if (!(i + 8 <= m && tok[i + 2] === 58 && tok[i + 5] === 58 &&
            h <= 23 && mi <= 59 && sec <= 59)) return null;
      const j = i + 8;
      if (j < m && tok[j] === 46) {
        let k = j + 1;
        while (digit_at(k)) k++;
        return k === j + 1 ? null : k;
      }
      return j;
    }
    let datetime_cat;
    if (m >= 10 && digit_at(0) && !digit_at(4) && tok[4] === 45) {
      const j = valid_date(0);
      if (j === null) datetime_cat = 0;
      else if (j === m) datetime_cat = 3;
      else if (tok[j] === 84 || tok[j] === 116) {
        const k = valid_time(j + 1);
        if (k === null) datetime_cat = 0;
        else if (k === m) datetime_cat = 3;
        else if ((tok[k] === 90 || tok[k] === 122) && k + 1 === m)
          datetime_cat = 3;
        else if (tok[k] === 43 || tok[k] === 45) {
          const oh = num(k + 1, 2), om = num(k + 4, 2);
          datetime_cat = (oh !== null && om !== null && k + 6 === m &&
                          tok[k + 3] === 58 && oh <= 23 && om <= 59) ? 3 : 0;
        } else datetime_cat = 0;
      } else datetime_cat = 0;
    } else if (m >= 8 && digit_at(0) && digit_at(1) && tok[2] === 58) {
      const k = valid_time(0);
      datetime_cat = (k !== null && k === m) ? 3 : 0;
    } else datetime_cat = -1;
    if (datetime_cat >= 0) return datetime_cat;
    let i = 0, signed = false;
    if (m > 0 && (tok[0] === 43 || tok[0] === 45)) { signed = true; i = 1; }
    const rest = __decoder.decode(tok.subarray(i));
    if (rest === "inf" || rest === "nan") return 4;
    if (!signed && m >= 2 && tok[0] === 48 &&
        (tok[1] === 120 || tok[1] === 111 || tok[1] === 98)) {
      const is_dig = tok[1] === 120
        ? function (c) {
            return is_digit(c) || (c >= 97 && c <= 102) ||
                   (c >= 65 && c <= 70);
          }
        : tok[1] === 111
          ? function (c) { return c >= 48 && c <= 55; }
          : function (c) { return c === 48 || c === 49; };
      const r = digits_us(2, is_dig);
      return r[0] > 0 && r[1] === m ? 1 : 0;
    }
    if (digit_at(i)) {
      let int_ok, j;
      if (tok[i] === 48) {
        int_ok = !digit_at(i + 1) && !(i + 1 < m && tok[i + 1] === 95);
        j = i + 1;
      } else {
        const r = digits_us(i, is_digit);
        int_ok = r[0] > 0; j = r[1];
      }
      if (!int_ok) return 0;
      let is_float = false, ok = true;
      if (j < m && tok[j] === 46) {
        is_float = true;
        const r = digits_us(j + 1, is_digit);
        if (r[0] === 0) ok = false;
        j = r[1];
      }
      if (ok && j < m && (tok[j] === 101 || tok[j] === 69)) {
        is_float = true;
        let k = j + 1;
        if (k < m && (tok[k] === 43 || tok[k] === 45)) k++;
        const r = digits_us(k, is_digit);
        if (r[0] === 0) ok = false;
        j = r[1];
      }
      if (!ok || j !== m) return 0;
      return is_float ? 2 : 1;
    }
    return 0;
  }
  function parse_scalar_token(tok) {
    const txt = __decoder.decode(tok);
    if (txt === "true" || txt === "false") {
      const v = __tval(4);
      v.b = txt === "true";
      return v;
    }
    const cat = validate_scalar(tok);
    if (cat === 0) fail(false, "unrecognized value");
    if (cat === 3) {
      const v = __tval(5);
      v.s = tok.slice();
      return v;
    }
    if (tok.length > 128) fail(false, "unrecognized value");
    const cleaned = tok.filter(function (c) { return c !== 95; });
    if (cat === 1) {
      const iv = parse_int_token(cleaned);
      if (iv === null) fail(false, "unrecognized value");
      const v = __tval(2);
      v.i = iv;
      return v;
    }
    const fv = parse_float_token(cleaned);
    if (fv === null) fail(false, "unrecognized value");
    const v = __tval(3);
    v.f = fv;
    return v;
  }
  function parse_value() {
    skip_inline_ws();
    const c = peek();
    if (c < 0) fail(false, "expected value");
    if (c === 34) {
      let s;
      if (starts_with("\"\"\"")) { pos += 3; s = parse_basic_string(true); }
      else { pos++; s = parse_basic_string(false); }
      const v = __tval(1);
      v.s = s;
      return v;
    }
    if (c === 39) {
      let s;
      if (starts_with("'''")) { pos += 3; s = parse_literal_string(true); }
      else { pos++; s = parse_literal_string(false); }
      const v = __tval(1);
      v.s = s;
      return v;
    }
    if (c === 91) {
      pos++;
      const items = [];
      while (true) {
        skip_trivia();
        if (peek() === 93) { pos++; break; }
        items.push(parse_value());
        skip_trivia();
        if (peek() === 44) pos++;
        else if (peek() === 93) { pos++; break; }
        else fail(false, "expected ',' or ']' in array");
      }
      const v = __tval(6);
      v.a = items;
      return v;
    }
    if (c === 123) {
      pos++;
      const table = __toml_table(3);
      while (true) {
        skip_inline_ws();
        if (peek() === 125) { pos++; break; }
        parse_keyval_into(table);
        skip_inline_ws();
        if (peek() === 44) pos++;
        else if (peek() === 125) { pos++; break; }
        else fail(false, "expected ',' or '}' in inline table");
      }
      return table;
    }
    const token = parse_bare_token();
    if (token.length === 0) fail(false, "expected value");
    let joined = null;
    if (looks_like_datetime(token) && token.length >= 10 && peek() === 32) {
      pos++;
      const tail_start = pos;
      while (pos < n) {
        const ch = src[pos];
        if (ch === 32 || ch === 9 || ch === 10 || ch === 44 ||
            ch === 93 || ch === 125 || ch === 35) break;
        pos++;
      }
      const tail = src.slice(tail_start, pos);
      if (tail.length >= 5 && is_digit(tail[0]) && is_digit(tail[1]) &&
          tail[2] === 58) {
        joined = new Uint8Array(token.length + 1 + tail.length);
        joined.set(token, 0);
        joined[token.length] = 84;
        joined.set(tail, token.length + 1);
      } else pos = tail_start - 1;
    }
    if (joined !== null) {
      const v = __tval(5);
      v.s = joined;
      return v;
    }
    return parse_scalar_token(token);
  }
  function parse_keyval_into(table) {
    const segs = parse_dotted_key();
    skip_inline_ws();
    if (peek() !== 61) fail(false, "expected '='");
    pos++;
    const value = parse_value();
    const parent = navigate(table, segs.slice(0, -1), 1);
    insert_value(parent, segs[segs.length - 1], value);
  }
  function parse_header(root) {
    pos++;
    let is_array = false;
    if (peek() === 91) { is_array = true; pos++; }
    const segs = parse_dotted_key();
    skip_inline_ws();
    if (peek() !== 93) fail(false, "expected ']'");
    pos++;
    if (is_array) {
      if (peek() !== 93) fail(false, "expected ']]'");
      pos++;
    }
    expect_eol();
    const parent = navigate(root, segs.slice(0, -1), 0);
    const last = segs[segs.length - 1];
    if (is_array) {
      const entry = find_entry(parent, last);
      if (entry !== null) {
        if (entry.k !== 6 || !entry.aot)
          fail(false, "array table conflicts with existing value");
        const t = __toml_table(2);
        t.header = true;
        entry.a.push(t);
        return t;
      }
      const t = __toml_table(2);
      t.header = true;
      const arr = __tval(6);
      arr.aot = true;
      arr.a = [t];
      insert_value(parent, last, arr);
      return t;
    }
    const entry = find_entry(parent, last);
    if (entry !== null) {
      if (entry.k !== 7)
        fail(false, "table header conflicts with existing value");
      if (entry.created !== 0 || entry.header)
        fail(true, __decoder.decode(last));
      entry.created = 2;
      entry.header = true;
      return entry;
    }
    const t = __toml_table(2);
    t.header = true;
    insert_value(parent, last, t);
    return t;
  }
  const root = __toml_table(2);
  root.header = true;
  let current = root;
  while (true) {
    skip_trivia();
    if (pos >= n) break;
    if (peek() === 91) current = parse_header(root);
    else {
      parse_keyval_into(current);
      expect_eol();
    }
  }
  return root;
}
function __toml_split_path(path) {
  const n = path.length;
  const segs = [];
  let i = 0;
  while (i < n) {
    if (path[i] === 46) i++;
    else if (path[i] === 34 || path[i] === 39) {
      const quote = path[i];
      const start = i + 1;
      let j = start;
      while (j < n && path[j] !== quote) j++;
      segs.push(path.slice(start, j));
      i = j < n ? j + 1 : j;
    } else {
      const start = i;
      while (i < n && path[i] !== 46) i++;
      segs.push(path.slice(start, i));
    }
  }
  return segs;
}
function __toml_parse_index(seg) {
  const n = seg.length;
  let i = 0;
  if (n > 0 && seg[0] === 43) i = 1;
  if (i >= n) return null;
  let acc = 0n;
  for (; i < n; i++) {
    const c = seg[i];
    if (c < 48 || c > 57) return null;
    const d = BigInt(c - 48);
    if (acc > (9223372036854775807n - d) / 10n) return null;
    acc = acc * 10n + d;
  }
  return acc;
}
function __toml_resolve(root, path) {
  const segs = __toml_split_path(path);
  if (segs.length === 0) return null;
  let current_table = root;
  let current = null;
  for (const seg of segs) {
    if (current_table !== null) {
      let found = null;
      for (const kv of current_table.o)
        if (__jkey_eq(kv[0], seg)) { found = kv[1]; break; }
      if (found === null) return null;
      current = found;
    } else if (current !== null && current.k === 6) {
      const idx = __toml_parse_index(seg);
      if (idx === null || idx < 0n || idx >= BigInt(current.a.length))
        return null;
      current = current.a[Number(idx)];
    } else return null;
    current_table = current.k === 7 ? current : null;
  }
  return current;
}
function __toml_walk_parent(root, segs, create) {
  let table = root;
  let i = 0;
  const n = segs.length;
  while (i < n) {
    const seg = segs[i];
    let entry = null;
    for (const kv of table.o)
      if (__jkey_eq(kv[0], seg)) { entry = kv[1]; break; }
    if (entry === null) {
      if (!create) return { st: 1 };
      const t = __toml_table(1);
      table.o.push([seg, t]);
      table = t;
      i++;
    } else if (entry.k === 6 && i + 1 < n) {
      const idx = __toml_parse_index(segs[i + 1]);
      if (idx === null || idx < 0n || idx >= BigInt(entry.a.length))
        return { st: 2 };
      const elem = entry.a[Number(idx)];
      if (elem.k !== 7) return { st: 2 };
      table = elem;
      i += 2;
    } else if (entry.k === 7) {
      table = entry;
      i++;
    } else return { st: 2 };
  }
  return { st: 0, table: table };
}
function __toml_set_value(doc, path, value) {
  const segs = __toml_split_path(path);
  if (segs.length === 0) return 1;
  const parent_segs = segs.slice(0, -1);
  const w = __toml_walk_parent(doc.root, parent_segs, false);
  if (w.st === 2) return 1;
  const w2 = __toml_walk_parent(doc.root, parent_segs, true);
  if (w2.st !== 0) return 1;
  const parent = w2.table;
  const key = segs[segs.length - 1];
  let replaced = false;
  for (let i = 0; i < parent.o.length; i++)
    if (__jkey_eq(parent.o[i][0], key)) {
      parent.o[i][1] = value;
      replaced = true;
    }
  if (!replaced) parent.o.push([key, value]);
  doc.ser = "";
  return 0;
}
function __toml_push_value(doc, path, value, is_table) {
  const segs = __toml_split_path(path);
  if (segs.length === 0) return 1;
  const existing = __toml_resolve(doc.root, path);
  if (existing !== null &&
      (existing.k !== 6 || (existing.aot && !is_table))) return 1;
  const parent_segs = segs.slice(0, -1);
  const w = __toml_walk_parent(doc.root, parent_segs, false);
  if (w.st === 2) return 1;
  const w2 = __toml_walk_parent(doc.root, parent_segs, true);
  if (w2.st !== 0) return 1;
  const parent = w2.table;
  const key = segs[segs.length - 1];
  let arr = null;
  for (const kv of parent.o)
    if (__jkey_eq(kv[0], key)) { arr = kv[1]; break; }
  if (arr !== null) arr.a.push(value);
  else {
    const na = __tval(6);
    na.aot = is_table;
    na.a = [value];
    parent.o.push([key, na]);
  }
  doc.ser = "";
  return 0;
}
function __toml_remove_at(doc, path) {
  const segs = __toml_split_path(path);
  if (segs.length === 0) return 1;
  const n = segs.length;
  let table = doc.root;
  let i = 0;
  while (i + 1 < n) {
    const seg = segs[i];
    let entry = null;
    for (const kv of table.o)
      if (__jkey_eq(kv[0], seg)) { entry = kv[1]; break; }
    if (entry === null) return 3;
    if (entry.k === 7) { table = entry; i++; }
    else if (entry.k === 6) {
      const idx = __toml_parse_index(segs[i + 1]);
      if (idx === null || idx < 0n || idx >= BigInt(entry.a.length))
        return 3;
      if (i + 2 === n) {
        entry.a.splice(Number(idx), 1);
        doc.ser = "";
        return 0;
      }
      const elem = entry.a[Number(idx)];
      if (elem.k !== 7) return 3;
      table = elem;
      i += 2;
    } else return 3;
  }
  const key = segs[segs.length - 1];
  const before = table.o.length;
  table.o = table.o.filter(function (kv) { return !__jkey_eq(kv[0], key); });
  if (table.o.length !== before) {
    doc.ser = "";
    return 0;
  }
  return 3;
}
function __toml_is_bare_key(key) {
  if (key.length === 0) return false;
  for (const c of key) {
    if (!((c >= 65 && c <= 90) || (c >= 97 && c <= 122) ||
          (c >= 48 && c <= 57) || c === 95 || c === 45)) return false;
  }
  return true;
}
function __toml_write_escaped(out, s) {
  const hexd = "0123456789ABCDEF";
  for (const c of s) {
    if (c === 34) out.push(92, 34);
    else if (c === 92) out.push(92, 92);
    else if (c === 8) out.push(92, 98);
    else if (c === 9) out.push(92, 116);
    else if (c === 10) out.push(92, 110);
    else if (c === 12) out.push(92, 102);
    else if (c === 13) out.push(92, 114);
    else if (c < 32 || c === 127)
      out.push(92, 117, 48, 48,
               hexd.charCodeAt((c >> 4) & 15), hexd.charCodeAt(c & 15));
    else out.push(c);
  }
}
function __toml_write_key(out, key) {
  if (__toml_is_bare_key(key)) {
    for (const c of key) out.push(c);
  } else {
    out.push(34);
    __toml_write_escaped(out, key);
    out.push(34);
  }
}
function __toml_push_text(out, t) {
  for (let i = 0; i < t.length; i++) out.push(t.charCodeAt(i));
}
function __toml_write_float(out, v) {
  if (Number.isNaN(v)) { __toml_push_text(out, "nan"); return; }
  if (v === Infinity) { __toml_push_text(out, "inf"); return; }
  if (v === -Infinity) { __toml_push_text(out, "-inf"); return; }
  const text = __jf64_text(v);
  if (text === null) { __toml_push_text(out, "nan"); return; }
  __toml_push_text(out, text);
  if (!text.includes(".") && !text.includes("e") && !text.includes("E"))
    __toml_push_text(out, ".0");
}
function __toml_write_value(out, v) {
  if (v.k === 1) {
    out.push(34);
    __toml_write_escaped(out, v.s);
    out.push(34);
  } else if (v.k === 5) {
    for (const c of v.s) out.push(c);
  } else if (v.k === 2) __toml_push_text(out, v.i.toString());
  else if (v.k === 3) __toml_write_float(out, v.f);
  else if (v.k === 4) __toml_push_text(out, v.b ? "true" : "false");
  else if (v.k === 6) {
    out.push(91);
    v.a.forEach(function (item, idx) {
      if (idx > 0) __toml_push_text(out, ", ");
      __toml_write_value(out, item);
    });
    out.push(93);
  } else if (v.k === 7) {
    out.push(123);
    v.o.forEach(function (kv, idx) {
      if (idx > 0) out.push(44);
      out.push(32);
      __toml_write_key(out, kv[0]);
      __toml_push_text(out, " = ");
      __toml_write_value(out, kv[1]);
    });
    if (v.o.length !== 0) out.push(32);
    out.push(125);
  }
}
function __toml_child_prefix(prefix, key) {
  const out = [];
  __toml_write_key(out, key);
  const seg = new Uint8Array(out);
  if (prefix.length === 0) return seg;
  const r = new Uint8Array(prefix.length + 1 + seg.length);
  r.set(prefix, 0);
  r[prefix.length] = 46;
  r.set(seg, prefix.length + 1);
  return r;
}
function __toml_write_table(out, table, prefix) {
  for (const kv of table.o) {
    const v = kv[1];
    if (v.k !== 7 && !(v.k === 6 && v.aot)) {
      __toml_write_key(out, kv[0]);
      __toml_push_text(out, " = ");
      __toml_write_value(out, v);
      out.push(10);
    }
  }
  for (const kv of table.o) {
    const v = kv[1];
    if (v.k === 7) {
      const p = __toml_child_prefix(prefix, kv[0]);
      out.push(91);
      for (const c of p) out.push(c);
      __toml_push_text(out, "]\n");
      __toml_write_table(out, v, p);
    }
  }
  for (const kv of table.o) {
    const v = kv[1];
    if (v.k === 6 && v.aot) {
      const p = __toml_child_prefix(prefix, kv[0]);
      for (const elem of v.a) {
        if (elem.k === 7) {
          __toml_push_text(out, "[[");
          for (const c of p) out.push(c);
          __toml_push_text(out, "]]\n");
          __toml_write_table(out, elem, p);
        }
      }
    }
  }
}
function __toml_stringify_doc(doc) {
  const out = [];
  __toml_write_table(out, doc.root, new Uint8Array(0));
  return new Uint8Array(out);
}
function __toml_register(root) {
  const h = __fs_next++;
  __toml_docs.set(h, { root: root, ser: "" });
  return h;
}
function __toml_out_str(out_ptr, out_len, bytes) {
  __store(out_ptr, "u64", __intern(bytes));
  __store(out_len, "u64", bytes.length);
}
function __toml_parse(ptr, len) {
  __toml_err = "";
  len = Math.trunc(len);
  if ((len > 0 && Math.trunc(ptr) === 0) || len < 0) {
    __toml_err = "toml: invalid argument (null bytes)";
    return 0;
  }
  try {
    const root = __toml_parse_doc(__bytes(ptr, len));
    return __toml_register(root);
  } catch (e) {
    if (e && e.toml) __toml_err = e.toml;
    return 0;
  }
}
function __toml_new() {
  const root = __toml_table(2);
  root.header = true;
  return __toml_register(root);
}
function __toml_last_error(out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  if (__toml_err === "") {
    __store(out_ptr, "u64", 0);
    __store(out_len, "u64", 0);
    return 3;
  }
  __toml_out_str(out_ptr, out_len, __encoder.encode(__toml_err));
  return 0;
}
function __toml_path_arg(ptr, len) {
  if (Math.trunc(len) > 0 && Math.trunc(ptr) === 0) return null;
  return __bytes(ptr, len);
}
function __toml_kind(h, pptr, plen, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u32", 0);
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __toml_path_arg(pptr, plen);
    if (path === null) return 1;
    if (path.length === 0) {
      __store(out, "u32", 7);
      return 0;
    }
    const v = __toml_resolve(doc.root, path);
    if (v === null) return 3;
    __store(out, "u32", v.k);
    return 0;
  } catch (e) { return 1; }
}
function __toml_get_str(which, h, pptr, plen, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __toml_path_arg(pptr, plen);
    if (path === null) return 1;
    const v = __toml_resolve(doc.root, path);
    if (v === null) return 3;
    if (v.k !== which) return 1;
    __toml_out_str(out_ptr, out_len, v.s);
    return 0;
  } catch (e) { return 1; }
}
function __toml_get_num(which, h, pptr, plen, out) {
  if (Math.trunc(out) === 0) return 1;
  if (which === 1) __store(out, "f64", 0);
  else if (which === 2) __store(out, "u32", 0);
  else __store(out, "u64", 0);
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __toml_path_arg(pptr, plen);
    if (path === null) return 1;
    if (which === 4 && path.length === 0) {
      __store(out, "u64", doc.root.o.length);
      return 0;
    }
    const v = __toml_resolve(doc.root, path);
    if (v === null) return 3;
    if (which === 0) {
      if (v.k !== 2) return 1;
      __dv.setBigInt64(Math.trunc(out), v.i, true);
      return 0;
    }
    if (which === 1) {
      if (v.k !== 3) return 1;
      __store(out, "f64", v.f);
      return 0;
    }
    if (which === 2) {
      if (v.k !== 4) return 1;
      __store(out, "u32", v.b ? 1 : 0);
      return 0;
    }
    if (which === 3) {
      if (v.k !== 6) return 1;
      __store(out, "u64", v.a.length);
      return 0;
    }
    if (v.k !== 7) return 1;
    __store(out, "u64", v.o.length);
    return 0;
  } catch (e) { return 1; }
}
function __toml_array_get(which, h, pptr, plen, idx, out, out_len) {
  if (which === 0) {
    if (Math.trunc(out) === 0 || Math.trunc(out_len) === 0) return 1;
    __store(out, "u64", 0);
    __store(out_len, "u64", 0);
  } else {
    if (Math.trunc(out) === 0) return 1;
    __store(out, "i64", 0);
  }
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __toml_path_arg(pptr, plen);
    if (path === null) return 1;
    const v = __toml_resolve(doc.root, path);
    if (v === null) return 3;
    if (v.k !== 6) return 1;
    const i = Math.trunc(idx);
    if (i < 0 || i >= v.a.length) return 3;
    const item = v.a[i];
    if (which === 0) {
      if (item.k !== 1) return 1;
      __toml_out_str(out, out_len, item.s);
      return 0;
    }
    if (item.k !== 2) return 1;
    __dv.setBigInt64(Math.trunc(out), item.i, true);
    return 0;
  } catch (e) { return 1; }
}
function __toml_table_key_at(h, pptr, plen, idx, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __toml_path_arg(pptr, plen);
    if (path === null) return 1;
    let table = null;
    if (path.length === 0) table = doc.root;
    else {
      const v = __toml_resolve(doc.root, path);
      if (v !== null && v.k === 7) table = v;
      else return v !== null ? 1 : 3;
    }
    const i = Math.trunc(idx);
    if (i < 0 || i >= table.o.length) return 3;
    __toml_out_str(out_ptr, out_len, table.o[i][0]);
    return 0;
  } catch (e) { return 1; }
}
function __toml_set_str(which, is_set, h, pptr, plen, vptr, vlen) {
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __toml_path_arg(pptr, plen);
    if (path === null) return 1;
    if (Math.trunc(vlen) > 0 && Math.trunc(vptr) === 0) return 1;
    const raw = __bytes(vptr, vlen);
    const v = __tval(which);
    v.s = raw;
    return is_set ? __toml_set_value(doc, path, v)
                  : __toml_push_value(doc, path, v, false);
  } catch (e) { return 1; }
}
function __toml_set_num(which, is_set, h, pptr, plen, val) {
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __toml_path_arg(pptr, plen);
    if (path === null) return 1;
    let v;
    if (which === 0) {
      v = __tval(2);
      v.i = BigInt(Math.trunc(val));
    } else if (which === 1) {
      v = __tval(3);
      v.f = val;
    } else {
      v = __tval(4);
      v.b = (Math.trunc(val) >>> 0) !== 0;
    }
    return is_set ? __toml_set_value(doc, path, v)
                  : __toml_push_value(doc, path, v, false);
  } catch (e) { return 1; }
}
function __toml_set_table(is_push, h, pptr, plen) {
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __toml_path_arg(pptr, plen);
    if (path === null) return 1;
    if (is_push) {
      const t = __toml_table(2);
      t.header = true;
      return __toml_push_value(doc, path, t, true);
    }
    const segs = __toml_split_path(path);
    if (segs.length === 0) return 1;
    const parent_segs = segs.slice(0, -1);
    const w = __toml_walk_parent(doc.root, parent_segs, false);
    if (w.st === 2) return 1;
    const w2 = __toml_walk_parent(doc.root, parent_segs, true);
    if (w2.st !== 0) return 1;
    const parent = w2.table;
    const key = segs[segs.length - 1];
    for (const kv of parent.o) {
      if (__jkey_eq(kv[0], key)) {
        if (kv[1].k !== 7) return 1;
        doc.ser = "";
        return 0;
      }
    }
    parent.o.push([key, __toml_table(1)]);
    doc.ser = "";
    return 0;
  } catch (e) { return 1; }
}
function __toml_remove(h, pptr, plen) {
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __toml_path_arg(pptr, plen);
    if (path === null) return 1;
    return __toml_remove_at(doc, path);
  } catch (e) { return 1; }
}
function __toml_stringify(h, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  const doc = __toml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  const bytes = __toml_stringify_doc(doc);
  doc.ser = bytes;
  __toml_out_str(out_ptr, out_len, bytes);
  return 0;
}
const __yaml_docs = new Map();
let __yaml_err = "";
function __yval(k) {
  return { k: k, b: false, i: 0n, f: 0, s: "", a: [], o: [] };
}
function __y_latin1(bytes) {
  let s = "";
  for (let i = 0; i < bytes.length; i += 8192)
    s += String.fromCharCode.apply(null, bytes.subarray(i, i + 8192));
  return s;
}
function __y_bytes(s) {
  const b = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) b[i] = s.charCodeAt(i) & 255;
  return b;
}
function __y_fail_at(line, col, msg) {
  throw { yaml: "yaml: syntax error (" + msg + ") at line " + line +
                ", col " + col };
}
function __y_fail_unsupported(line, col, msg) {
  throw { yaml: "yaml: unsupported (" + msg + ") at line " + line +
                ", col " + col };
}
function __y_fail_dup(key, line, col) {
  throw { yaml: "yaml: duplicate key (" + key + ") at line " + line +
                ", col " + col };
}
function __y_fail_alias(name, line, col) {
  throw { yaml: "yaml: unknown alias (" + name + ") at line " + line +
                ", col " + col };
}
function __y_starts(s, prefix) {
  return s.length >= prefix.length && s.slice(0, prefix.length) === prefix;
}
function __y_rtrim(s) {
  let e = s.length;
  while (e > 0 && (s[e - 1] === " " || s[e - 1] === "\t" || s[e - 1] === "\r"))
    e--;
  return s.slice(0, e);
}
function __y_trim(s) {
  let i = 0;
  while (i < s.length && (s[i] === " " || s[i] === "\t")) i++;
  return __y_rtrim(s.slice(i));
}
function __y_is_blank(s) {
  for (let i = 0; i < s.length; i++)
    if (s[i] !== " " && s[i] !== "\t") return false;
  return true;
}
function __y_is_comment(s) {
  let i = 0;
  while (i < s.length && (s[i] === " " || s[i] === "\t")) i++;
  return i < s.length && s[i] === "#";
}
function __y_strip_comment(s) {
  const n = s.length;
  let i = 0;
  let quote = "";
  while (i < n) {
    const c = s[i];
    if (quote === "'") {
      if (c === "'") {
        if (i + 1 < n && s[i + 1] === "'") i += 2;
        else { quote = ""; i++; }
      } else i++;
    } else if (quote === "\"") {
      if (c === "\\") i += 2;
      else {
        if (c === "\"") quote = "";
        i++;
      }
    } else if (c === "#" && (i === 0 || s[i - 1] === " " || s[i - 1] === "\t")) {
      return __y_rtrim(s.slice(0, i));
    } else {
      if ((c === "'" || c === "\"") &&
          (i === 0 || s[i - 1] === " " || s[i - 1] === "\t" ||
           s[i - 1] === ":" || s[i - 1] === "[" || s[i - 1] === "{" ||
           s[i - 1] === ","))
        quote = c;
      i++;
    }
  }
  return __y_rtrim(s);
}
function __y_peek(cur) {
  return cur.i < cur.buf.length ? cur.buf[cur.i] : null;
}
function __y_peek_at(cur, off) {
  const j = cur.i + off;
  return j < cur.buf.length ? cur.buf[j] : null;
}
function __y_bump(cur) {
  const c = __y_peek(cur);
  if (c === null) return null;
  cur.i++;
  if (c === "\n") { cur.line++; cur.col = 1; }
  else cur.col++;
  return c;
}
function __y_consume_newline_run(cur) {
  let n = 0;
  while (__y_peek(cur) === "\n") {
    __y_bump(cur);
    n++;
    while (__y_peek(cur) === " " || __y_peek(cur) === "\t") __y_bump(cur);
  }
  return n;
}
function __y_append_folded(out, newlines) {
  if (newlines <= 1) out.push(" ");
  else for (let i = 0; i < newlines - 1; i++) out.push("\n");
}
function __y_spaces_before_newline(cur) {
  let j = cur.i;
  const n = cur.buf.length;
  while (j < n && (cur.buf[j] === " " || cur.buf[j] === "\t")) j++;
  return j < n && cur.buf[j] === "\n";
}
function __y_parse_single(cur) {
  __y_bump(cur);
  const buf = [];
  for (;;) {
    const c = __y_peek(cur);
    if (c === null) throw { yunterminated: true };
    if (c === "'") {
      if (__y_peek_at(cur, 1) === "'") {
        __y_bump(cur); __y_bump(cur); buf.push("'");
      } else {
        __y_bump(cur);
        return buf.join("");
      }
    } else if (c === "\n") {
      const n = __y_consume_newline_run(cur);
      const next = __y_peek(cur);
      if (next !== null && next !== "'" && buf.length > 0)
        __y_append_folded(buf, n);
    } else if ((c === " " || c === "\t") && __y_spaces_before_newline(cur)) {
      while (__y_peek(cur) === " " || __y_peek(cur) === "\t") __y_bump(cur);
    } else {
      buf.push(c);
      __y_bump(cur);
    }
  }
}
function __y_append_codepoint(buf, cp, line, col) {
  if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
    __y_fail_at(line, col, "escape sequence is not a valid unicode codepoint");
  if (cp < 0x80) buf.push(String.fromCharCode(cp));
  else if (cp < 0x800) {
    buf.push(String.fromCharCode(0xC0 | (cp >> 6)));
    buf.push(String.fromCharCode(0x80 | (cp & 0x3F)));
  } else if (cp < 0x10000) {
    buf.push(String.fromCharCode(0xE0 | (cp >> 12)));
    buf.push(String.fromCharCode(0x80 | ((cp >> 6) & 0x3F)));
    buf.push(String.fromCharCode(0x80 | (cp & 0x3F)));
  } else {
    buf.push(String.fromCharCode(0xF0 | (cp >> 18)));
    buf.push(String.fromCharCode(0x80 | ((cp >> 12) & 0x3F)));
    buf.push(String.fromCharCode(0x80 | ((cp >> 6) & 0x3F)));
    buf.push(String.fromCharCode(0x80 | (cp & 0x3F)));
  }
}
function __y_parse_double(cur) {
  __y_bump(cur);
  const buf = [];
  for (;;) {
    const c = __y_peek(cur);
    if (c === null) throw { yunterminated: true };
    if (c === "\"") {
      __y_bump(cur);
      return buf.join("");
    } else if (c === "\n") {
      const n = __y_consume_newline_run(cur);
      const next = __y_peek(cur);
      if (next !== null && next !== "\"" && buf.length > 0)
        __y_append_folded(buf, n);
    } else if ((c === " " || c === "\t") && __y_spaces_before_newline(cur)) {
      while (__y_peek(cur) === " " || __y_peek(cur) === "\t") __y_bump(cur);
    } else if (c === "\\") {
      const esc_line = cur.line, esc_col = cur.col;
      __y_bump(cur);
      const e = __y_peek(cur);
      if (e === null) throw { yunterminated: true };
      if (e === "\n") {
        __y_consume_newline_run(cur);
      } else {
        __y_bump(cur);
        if (e === "0") buf.push("\0");
        else if (e === "a") buf.push("\x07");
        else if (e === "b") buf.push("\b");
        else if (e === "t" || e === "\t") buf.push("\t");
        else if (e === "n") buf.push("\n");
        else if (e === "v") buf.push("\x0b");
        else if (e === "f") buf.push("\x0c");
        else if (e === "r") buf.push("\r");
        else if (e === "e") buf.push("\x1b");
        else if (e === "\"") buf.push("\"");
        else if (e === "/") buf.push("/");
        else if (e === "\\") buf.push("\\");
        else if (e === " ") buf.push(" ");
        else if (e === "N") __y_append_codepoint(buf, 0x85, esc_line, esc_col);
        else if (e === "_") __y_append_codepoint(buf, 0xA0, esc_line, esc_col);
        else if (e === "L") __y_append_codepoint(buf, 0x2028, esc_line, esc_col);
        else if (e === "P") __y_append_codepoint(buf, 0x2029, esc_line, esc_col);
        else if (e === "x" || e === "u" || e === "U") {
          const digits = e === "x" ? 2 : e === "u" ? 4 : 8;
          let cp = 0;
          for (let k = 0; k < digits; k++) {
            const h = __y_peek(cur);
            if (h === null) throw { yunterminated: true };
            let d;
            if (h >= "0" && h <= "9") d = h.charCodeAt(0) - 48;
            else if (h >= "a" && h <= "f") d = h.charCodeAt(0) - 87;
            else if (h >= "A" && h <= "F") d = h.charCodeAt(0) - 55;
            else __y_fail_at(esc_line, esc_col,
                             "invalid hex digit in escape sequence");
            cp = cp * 16 + d;
            __y_bump(cur);
          }
          __y_append_codepoint(buf, cp, esc_line, esc_col);
        } else {
          __y_fail_at(esc_line, esc_col,
                      "unknown escape character in double-quoted scalar");
        }
      }
    } else {
      buf.push(c);
      __y_bump(cur);
    }
  }
}
function __y_is_null(t) {
  return t === "" || t === "~" || t === "null" || t === "Null" || t === "NULL";
}
function __y_digit_val(c) {
  if (c >= "0" && c <= "9") return c.charCodeAt(0) - 48;
  if (c >= "a" && c <= "f") return c.charCodeAt(0) - 87;
  if (c >= "A" && c <= "F") return c.charCodeAt(0) - 55;
  return 0;
}
function __y_is_digit_base(c, base) {
  let v = null;
  if (c >= "0" && c <= "9") v = c.charCodeAt(0) - 48;
  else if (c >= "a" && c <= "f") v = c.charCodeAt(0) - 87;
  else if (c >= "A" && c <= "F") v = c.charCodeAt(0) - 55;
  return v !== null && v < base;
}
function __y_valid_digit_run(s, base) {
  const n = s.length;
  if (n === 0 || s[0] === "_" || s[n - 1] === "_") return false;
  let prev_us = false;
  for (let i = 0; i < n; i++) {
    const c = s[i];
    if (c === "_") {
      if (prev_us) return false;
      prev_us = true;
    } else {
      if (!__y_is_digit_base(c, base)) return false;
      prev_us = false;
    }
  }
  return true;
}
function __y_int_syntax(text) {
  const n = text.length;
  let neg = false, start = 0;
  if (n > 0 && (text[0] === "+" || text[0] === "-")) {
    neg = text[0] === "-";
    start = 1;
  }
  const s = text.slice(start);
  const m = s.length;
  if (m === 0) return null;
  if (m > 2 && s[0] === "0" && (s[1] === "x" || s[1] === "X"))
    return __y_valid_digit_run(s.slice(2), 16) ? [neg, 16, s.slice(2)] : null;
  if (m > 2 && s[0] === "0" && (s[1] === "o" || s[1] === "O"))
    return __y_valid_digit_run(s.slice(2), 8) ? [neg, 8, s.slice(2)] : null;
  if (m > 2 && s[0] === "0" && (s[1] === "b" || s[1] === "B"))
    return __y_valid_digit_run(s.slice(2), 2) ? [neg, 2, s.slice(2)] : null;
  if (m > 1 && s[0] === "0" && __y_valid_digit_run(s, 8))
    return [neg, 8, s];
  if (__y_valid_digit_run(s, 10)) return [neg, 10, s];
  return null;
}
function __y_parse_int_exact(syn) {
  const neg = syn[0], base = BigInt(syn[1]), digits = syn[2];
  let mag = 0n;
  const umax = (1n << 64n) - 1n;
  for (let i = 0; i < digits.length; i++) {
    const c = digits[i];
    if (c === "_") continue;
    const d = BigInt(__y_digit_val(c));
    if (mag > (umax - d) / base) return null;
    mag = mag * base + d;
  }
  if (neg) {
    if (mag > (1n << 63n)) return null;
    return -mag;
  }
  if (mag > (1n << 63n) - 1n) return null;
  return mag;
}
function __y_float_from_int(syn) {
  let v = 0;
  const digits = syn[2];
  for (let i = 0; i < digits.length; i++)
    if (digits[i] !== "_") v = v * syn[1] + __y_digit_val(digits[i]);
  return syn[0] ? -v : v;
}
function __y_parse_float(text) {
  const n = text.length;
  let neg = false, start = 0;
  if (n > 0 && (text[0] === "+" || text[0] === "-")) {
    neg = text[0] === "-";
    start = 1;
  }
  const s = text.slice(start);
  if (s === ".inf" || s === ".Inf" || s === ".INF")
    return neg ? -Infinity : Infinity;
  if (s === ".nan" || s === ".NaN" || s === ".NAN") return NaN;
  const ei1 = s.indexOf("e"), ei2 = s.indexOf("E");
  let mant, exp = null;
  if (ei1 >= 0 && ei2 >= 0) {
    const ei = Math.min(ei1, ei2);
    mant = s.slice(0, ei); exp = s.slice(ei + 1);
  } else if (ei1 >= 0) { mant = s.slice(0, ei1); exp = s.slice(ei1 + 1); }
  else if (ei2 >= 0) { mant = s.slice(0, ei2); exp = s.slice(ei2 + 1); }
  else mant = s;
  let exp_ok = true;
  if (exp !== null) {
    let ed = exp;
    if (ed.length > 0 && (ed[0] === "+" || ed[0] === "-")) ed = ed.slice(1);
    exp_ok = __y_valid_digit_run(ed, 10);
  }
  let mant_ok;
  const di = mant.indexOf(".");
  if (di >= 0) {
    const a = mant.slice(0, di), b = mant.slice(di + 1);
    mant_ok = !(a === "" && b === "") &&
      (a === "" || __y_valid_digit_run(a, 10)) &&
      (b === "" || __y_valid_digit_run(b, 10));
  } else {
    mant_ok = exp !== null && __y_valid_digit_run(mant, 10);
  }
  if (!exp_ok || !mant_ok) return null;
  let cleaned = (neg ? "-" : "") + s.replace(/_/g, "");
  if (cleaned.length >= 128) return null;
  const cdi = cleaned.indexOf(".");
  if (cdi >= 0 && (cdi + 1 === cleaned.length ||
                   cleaned[cdi + 1] === "e" || cleaned[cdi + 1] === "E"))
    cleaned = cleaned.slice(0, cdi + 1) + "0" + cleaned.slice(cdi + 1);
  const v = Number(cleaned);
  return Number.isNaN(v) ? null : v;
}
function __y_null() { return __yval(1); }
function __y_string(s) {
  const v = __yval(5);
  v.s = s;
  return v;
}
function __y_resolve_plain(text) {
  if (__y_is_null(text)) return __y_null();
  if (text === "true" || text === "True" || text === "TRUE") {
    const v = __yval(2);
    v.b = true;
    return v;
  }
  if (text === "false" || text === "False" || text === "FALSE")
    return __yval(2);
  const syn = __y_int_syntax(text);
  if (syn !== null) {
    const i = __y_parse_int_exact(syn);
    if (i !== null) {
      const v = __yval(3);
      v.i = i;
      return v;
    }
    const v = __yval(4);
    v.f = __y_float_from_int(syn);
    return v;
  }
  const f = __y_parse_float(text);
  if (f !== null) {
    const v = __yval(4);
    v.f = f;
    return v;
  }
  return __y_string(text);
}
function __y_clone(v) {
  const out = __yval(v.k);
  out.b = v.b; out.i = v.i; out.f = v.f; out.s = v.s;
  out.a = v.a.map(__y_clone);
  out.o = v.o.map(function (kv) { return [kv[0], __y_clone(kv[1])]; });
  return out;
}
function __y_is_indicator(c) {
  return "!&*[]{},#|>@%`".indexOf(c) >= 0;
}
function __y_scan_block_key(content, line_no) {
  const n = content.length;
  if (n === 0) return null;
  const c0 = content[0];
  if (c0 === "'" || c0 === "\"") {
    const cur = { buf: content, i: 0, line: line_no, col: 1 };
    try {
      const key = c0 === "'" ? __y_parse_single(cur) : __y_parse_double(cur);
      let j = cur.i;
      while (j < n && content[j] === " ") j++;
      if (j < n && content[j] === ":" && (j + 1 === n || content[j + 1] === " "))
        return [key, j];
      return null;
    } catch (e) {
      if (e && e.yunterminated) return null;
      throw e;
    }
  }
  if (__y_is_indicator(c0)) return null;
  for (let i = 0; i < n; i++) {
    const c = content[i];
    if (c === ":" && (i + 1 === n || content[i + 1] === " ")) {
      const key = __y_rtrim(content.slice(0, i));
      if (key !== "") return [key, i];
      return null;
    }
    if (c === "#" && i > 0 && content[i - 1] === " ") return null;
  }
  return null;
}
function __y_marker_rest(raw, marker) {
  if (!__y_starts(raw, marker)) return null;
  if (raw.length === marker.length) return "";
  const c = raw[marker.length];
  if (c !== " " && c !== "\t") return null;
  return raw.slice(marker.length + 1);
}
function __y_split_documents(src) {
  const lines = [];
  const ranges = [];
  let doc_open = false, after_end = false, cur_start = 0;
  const phys = src.split("\n");
  for (let idx = 0; idx < phys.length; idx++) {
    const line_no = idx + 1;
    let raw = phys[idx];
    if (raw.length > 0 && raw[raw.length - 1] === "\r")
      raw = raw.slice(0, raw.length - 1);
    let handled = false;
    if (!doc_open && raw.length > 0 && raw[0] === "%") {
      handled = true;
      if (__y_starts(raw, "%YAML")) {
        const rest = __y_trim(raw.slice(5));
        const si = rest.indexOf(" "), ti = rest.indexOf("\t");
        let tok;
        if (si >= 0 && ti >= 0) tok = rest.slice(0, Math.min(si, ti));
        else if (si >= 0) tok = rest.slice(0, si);
        else if (ti >= 0) tok = rest.slice(0, ti);
        else tok = rest;
        let ok = false;
        const dot = tok.indexOf(".");
        if (dot >= 0) {
          const major = tok.slice(0, dot), minor = tok.slice(dot + 1);
          ok = major === "1" && minor !== "" && /^[0-9]+$/.test(minor);
        }
        if (!ok)
          __y_fail_unsupported(line_no, 1,
                               "only %YAML 1.x documents are supported");
      } else if (__y_starts(raw, "%TAG")) {
        __y_fail_unsupported(line_no, 1, "%TAG directive");
      } else {
        __y_fail_unsupported(line_no, 1, "unknown directive");
      }
    }
    if (!handled) {
      const rest = __y_marker_rest(raw, "---");
      if (rest !== null) {
        handled = true;
        if (doc_open) ranges.push([cur_start, lines.length]);
        doc_open = true;
        after_end = false;
        cur_start = lines.length;
        const trimmed = __y_trim(rest);
        if (trimmed !== "" && !__y_is_comment(rest)) {
          let off = 0;
          while (off < rest.length && (rest[off] === " " || rest[off] === "\t"))
            off++;
          lines.push({ no: line_no, raw: rest.slice(off), col0: 4 + off });
        }
      }
    }
    if (!handled) {
      const rest = __y_marker_rest(raw, "...");
      if (rest !== null) {
        handled = true;
        if (__y_trim(rest) !== "")
          __y_fail_at(line_no, 5, "unexpected content after document end marker");
        if (doc_open) {
          ranges.push([cur_start, lines.length]);
          doc_open = false;
        }
        after_end = true;
      }
    }
    if (!handled) {
      const significant = !__y_is_blank(raw) && !__y_is_comment(raw);
      if (significant && after_end)
        __y_fail_at(line_no, 1, "did not find expected <document start>");
      if (!doc_open) {
        if (significant) {
          doc_open = true;
          after_end = false;
          cur_start = lines.length;
          lines.push({ no: line_no, raw: raw, col0: 0 });
        }
      } else {
        lines.push({ no: line_no, raw: raw, col0: 0 });
      }
    }
  }
  if (doc_open) ranges.push([cur_start, lines.length]);
  return [lines, ranges];
}
function __y_builder_add(parts, key, value, line, col) {
  for (const part of parts)
    if (part[0] === 0 && part[1] === key) __y_fail_dup(key, line, col);
  parts.push([0, key, value]);
}
function __y_builder_merge(parts, value, line, col) {
  if (value.k === 7) {
    parts.push([1, value]);
  } else if (value.k === 6) {
    for (const item of value.a) {
      if (item.k !== 7)
        __y_fail_at(line, col,
                    "merge key value must be a mapping or a sequence of mappings");
      parts.push([1, item]);
    }
  } else {
    __y_fail_at(line, col,
                "merge key value must be a mapping or a sequence of mappings");
  }
}
function __y_builder_finish(parts) {
  const table = __yval(7);
  const has_explicit = function (key) {
    return parts.some(function (p) { return p[0] === 0 && p[1] === key; });
  };
  for (const part of parts) {
    if (part[0] === 0) {
      table.o.push([part[1], part[2]]);
    } else {
      for (const kv of part[1].o) {
        if (!table.o.some(function (e) { return e[0] === kv[0]; }) &&
            !has_explicit(kv[0]))
          table.o.push([kv[0], kv[1]]);
      }
    }
  }
  return table;
}
function __y_line_indent(line) {
  const n = line.raw.length;
  let i = 0, first_tab = -1;
  while (i < n && (line.raw[i] === " " || line.raw[i] === "\t")) {
    if (line.raw[i] === "\t" && first_tab < 0) first_tab = i;
    i++;
  }
  if (i >= n) return 0;
  if (first_tab >= 0)
    __y_fail_at(line.no, line.col0 + first_tab + 1,
                "tab character used for indentation");
  return i;
}
function __y_is_seq_start(content) {
  return (content.length === 1 && content[0] === "-") ||
    (content.length > 1 && content[0] === "-" && content[1] === " ");
}
function __y_is_anchor_char(c) {
  return (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") ||
    (c >= "0" && c <= "9") || c === "_" || c === "-";
}
function __y_valid_anchor(name) {
  if (name === "") return false;
  for (let i = 0; i < name.length; i++)
    if (!__y_is_anchor_char(name[i])) return false;
  return true;
}
function __y_strip_prefixes(text, line_no, col, existing) {
  let rest = text, c = col, anchor = existing;
  for (;;) {
    let k = 0;
    while (k < rest.length && (rest[k] === " " || rest[k] === "\t")) k++;
    rest = rest.slice(k);
    c += k;
    if (rest === "") break;
    if (rest[0] === "&") {
      if (anchor !== null)
        __y_fail_at(line_no, c, "duplicate anchor on the same node");
      let e = 1;
      while (e < rest.length && __y_is_anchor_char(rest[e])) e++;
      if (e === 1) __y_fail_at(line_no, c, "empty anchor name");
      anchor = rest.slice(1, e);
      rest = rest.slice(e);
      c += e;
    } else if (rest[0] === "!") {
      __y_fail_unsupported(line_no, c, "explicit tags are not supported");
    } else break;
  }
  return [anchor, rest, c];
}
function __y_skip_blank(p) {
  while (p.pos < p.end &&
         (__y_is_blank(p.lines[p.pos].raw) ||
          __y_is_comment(p.lines[p.pos].raw)))
    p.pos++;
}
function __y_peek_view(p) {
  const line = p.lines[p.pos];
  const ind = __y_line_indent(line);
  return { no: line.no, ind: ind, content: line.raw.slice(ind),
           col: line.col0 + ind + 1, physical: true };
}
function __y_register(p, anchor, value) {
  if (anchor !== null) p.anchors.set(anchor, value);
}
function __y_parse_block_node(p, min_indent, anchor, parent_indent) {
  let first = null;
  if (p.pending !== null) {
    first = p.pending;
    p.pending = null;
  } else {
    __y_skip_blank(p);
    if (p.pos < p.end) {
      const v = __y_peek_view(p);
      if (v.ind >= min_indent) first = v;
    }
  }
  if (first === null) return __y_null();
  const content = __y_strip_comment(first.content);
  const pfx = __y_strip_prefixes(content, first.no, first.col, anchor);
  const pfx_anchor = pfx[0], rest = pfx[1], pfx_col = pfx[2];
  if (rest === "") {
    if (first.physical) p.pos++;
    __y_skip_blank(p);
    if (p.pos >= p.end) {
      __y_register(p, pfx_anchor, __y_null());
      return __y_null();
    }
    const nv = __y_peek_view(p);
    if (nv.ind < first.ind) {
      __y_register(p, pfx_anchor, __y_null());
      return __y_null();
    }
    return __y_parse_block_node(p, first.ind, pfx_anchor, parent_indent);
  }
  if (__y_is_seq_start(rest))
    return __y_parse_block_sequence(p, first.ind, pfx_anchor,
      { no: first.no, ind: first.ind, content: rest, col: pfx_col,
        physical: first.physical });
  if (__y_scan_block_key(rest, first.no) !== null)
    return __y_parse_block_mapping(p, first.ind, pfx_anchor,
      { no: first.no, ind: first.ind, content: rest, col: pfx_col,
        physical: first.physical });
  if (first.physical) p.pos++;
  return __y_parse_inline_node(p, rest, first.no, pfx_col, parent_indent,
                               pfx_anchor);
}
function __y_parse_nested_value(p, key_indent, anchor, allow_same_seq) {
  __y_skip_blank(p);
  if (p.pos >= p.end) {
    __y_register(p, anchor, __y_null());
    return __y_null();
  }
  const nv = __y_peek_view(p);
  if (nv.ind > key_indent)
    return __y_parse_block_node(p, key_indent + 1, anchor, key_indent);
  if (allow_same_seq && nv.ind === key_indent) {
    const content = __y_strip_comment(nv.content);
    const pfx = __y_strip_prefixes(content, nv.no, nv.col, anchor);
    if (__y_is_seq_start(pfx[1]))
      return __y_parse_block_sequence(p, key_indent, pfx[0],
        { no: nv.no, ind: nv.ind, content: pfx[1], col: pfx[2],
          physical: nv.physical });
    __y_register(p, anchor, __y_null());
    return __y_null();
  }
  __y_register(p, anchor, __y_null());
  return __y_null();
}
function __y_parse_value_after_key(p, rest_raw, line_no, rest_col, key_indent) {
  const pfx = __y_strip_prefixes(rest_raw, line_no, rest_col, null);
  if (pfx[1] === "") return __y_parse_nested_value(p, key_indent, pfx[0], true);
  return __y_parse_inline_node(p, pfx[1], line_no, pfx[2], key_indent, pfx[0]);
}
function __y_parse_block_mapping(p, indent, anchor, first) {
  const parts = [];
  let first_pending = first;
  for (;;) {
    let v = null;
    if (first_pending !== null) {
      v = first_pending;
      first_pending = null;
    } else {
      __y_skip_blank(p);
      if (p.pos < p.end) {
        const pv = __y_peek_view(p);
        if (pv.ind === indent) v = pv;
      }
    }
    if (v === null) break;
    const content = __y_strip_comment(v.content);
    if (content === "") {
      if (v.physical) p.pos++;
    } else if (__y_is_seq_start(content)) {
      if (!v.physical)
        __y_fail_at(v.no, v.col, "unexpected sequence entry inside a mapping");
      break;
    } else {
      if (content.length >= 2 && content[0] === "?" && content[1] === " ")
        __y_fail_unsupported(v.no, v.col, "explicit (complex) keys");
      const scanned = __y_scan_block_key(content, v.no);
      if (scanned === null)
        __y_fail_at(v.no, v.col, "could not find expected ':'");
      const key = scanned[0], colon = scanned[1];
      if (v.physical) p.pos++;
      const rest = content.slice(colon + 1);
      const value = __y_parse_value_after_key(p, rest, v.no,
                                              v.col + colon + 1, indent);
      if (key === "<<") __y_builder_merge(parts, value, v.no, v.col);
      else __y_builder_add(parts, key, value, v.no, v.col);
    }
  }
  const result = __y_builder_finish(parts);
  __y_register(p, anchor, result);
  return result;
}
function __y_parse_block_sequence(p, indent, anchor, first) {
  const items = [];
  let first_pending = first;
  for (;;) {
    let v = null;
    if (first_pending !== null) {
      v = first_pending;
      first_pending = null;
    } else {
      __y_skip_blank(p);
      if (p.pos < p.end) {
        const pv = __y_peek_view(p);
        if (pv.ind === indent) v = pv;
      }
    }
    if (v === null) break;
    const content = __y_strip_comment(v.content);
    if (!__y_is_seq_start(content)) {
      if (!v.physical)
        __y_fail_at(v.no, v.col, "expected a sequence entry");
      break;
    }
    if (v.physical) p.pos++;
    let idx = 1;
    while (idx < content.length && content[idx] === " ") idx++;
    const rest = content.slice(idx);
    let item;
    if (rest === "") {
      item = __y_parse_nested_value(p, indent, null, false);
    } else {
      p.pending = { no: v.no, ind: indent + idx, content: rest,
                    col: v.col + idx, physical: false };
      item = __y_parse_block_node(p, indent + idx, null, indent);
    }
    items.push(item);
  }
  const result = __yval(6);
  result.a = items;
  __y_register(p, anchor, result);
  return result;
}
function __y_parse_inline_node(p, text, line_no, col, parent_indent, anchor) {
  const c0 = text[0];
  let value;
  if (c0 === "|" || c0 === ">") {
    value = __y_parse_block_scalar(p, text, line_no, col, parent_indent);
  } else if (c0 === "[" || c0 === "{") {
    const buf = __y_gather_flow(p, text, line_no);
    const cur = { buf: buf, i: 0, line: line_no, col: col };
    value = __y_flow_parse_node(p, cur);
    __y_flow_skip_ws(cur);
    if (cur.i !== buf.length)
      __y_fail_at(cur.line, cur.col, "unexpected content after flow collection");
  } else if (c0 === "'" || c0 === "\"") {
    value = __y_string(__y_parse_quoted_gathered(p, text, line_no, col, c0));
  } else if (c0 === "*") {
    const name = __y_trim(text.slice(1));
    if (!__y_valid_anchor(name))
      __y_fail_at(line_no, col, "invalid alias name");
    const src = p.anchors.get(name);
    if (src === undefined) __y_fail_alias(name, line_no, col + 1);
    value = __y_clone(src);
  } else {
    value = __y_parse_plain_block(p, text, line_no, col, parent_indent);
  }
  __y_register(p, anchor, value);
  return value;
}
function __y_parse_quoted_gathered(p, first_text, line_no, col, quote) {
  let buf = first_text;
  for (;;) {
    const cur = { buf: buf, i: 0, line: line_no, col: col };
    try {
      const text = quote === "'" ? __y_parse_single(cur)
                                 : __y_parse_double(cur);
      let rest = buf.slice(cur.i);
      const nl = rest.indexOf("\n");
      if (nl >= 0) rest = rest.slice(0, nl);
      if (__y_trim(__y_strip_comment(rest)) !== "")
        __y_fail_at(cur.line, cur.col, "unexpected content after quoted scalar");
      return text;
    } catch (e) {
      if (!(e && e.yunterminated)) throw e;
      if (p.pos >= p.end)
        __y_fail_at(line_no, col, "unterminated quoted scalar");
      buf = buf + "\n" + p.lines[p.pos].raw;
      p.pos++;
    }
  }
}
function __y_parse_plain_block(p, first_text, line_no, col, parent_indent) {
  if (first_text.length > 1 && first_text[0] === "-" && first_text[1] === " ")
    __y_fail_at(line_no, col,
                "block sequence entries are not allowed in this context");
  if (first_text.length > 1 && first_text[0] === "?" && first_text[1] === " ")
    __y_fail_unsupported(line_no, col, "explicit (complex) keys");
  let has_colon_space = false;
  for (let i = 0; i + 1 < first_text.length; i++)
    if (first_text[i] === ":" && first_text[i + 1] === " ")
      has_colon_space = true;
  if (has_colon_space)
    __y_fail_at(line_no, col, "mapping values are not allowed here");
  const parts = [[__y_rtrim(first_text), 0]];
  let scan = p.pos, consumed = p.pos, pending_blanks = 0;
  while (scan < p.end) {
    const line = p.lines[scan];
    if (__y_is_blank(line.raw) || __y_is_comment(line.raw)) {
      pending_blanks++;
      scan++;
    } else {
      const ind = __y_line_indent(line);
      if (ind <= parent_indent) break;
      const content = __y_strip_comment(line.raw.slice(ind));
      if (content === "") {
        pending_blanks++;
        scan++;
      } else if (__y_is_seq_start(content)) {
        __y_fail_at(line.no, line.col0 + ind + 1,
                    "block sequence entries are not allowed in this context");
      } else if (__y_scan_block_key(content, line.no) !== null) {
        __y_fail_at(line.no, line.col0 + ind + 1,
                    "mapping values are not allowed here");
      } else {
        parts.push([content, pending_blanks + 1]);
        pending_blanks = 0;
        scan++;
        consumed = scan;
      }
    }
  }
  p.pos = consumed;
  const buf = [];
  parts.forEach(function (part, idx) {
    if (idx > 0) __y_append_folded(buf, part[1]);
    buf.push(part[0]);
  });
  return __y_resolve_plain(buf.join(""));
}
function __y_parse_block_scalar(p, header, line_no, col, parent_indent) {
  const folded = header[0] === ">";
  let chomp = 0, indicator = null, seen_chomp = false, seen_ind = false;
  let i = 1;
  while (i < header.length) {
    const c = header[i];
    if (c === "+" || c === "-") {
      if (seen_chomp)
        __y_fail_at(line_no, col + i,
                    "duplicate chomping indicator in block scalar header");
      seen_chomp = true;
      chomp = c === "+" ? 2 : 1;
      i++;
    } else if (c >= "1" && c <= "9") {
      if (seen_ind)
        __y_fail_at(line_no, col + i,
                    "duplicate indent indicator in block scalar header");
      seen_ind = true;
      indicator = c.charCodeAt(0) - 48;
      i++;
    } else break;
  }
  if (__y_trim(header.slice(i)) !== "")
    __y_fail_at(line_no, col + i, "invalid block scalar header");
  const count_spaces = function (s) {
    let k = 0;
    while (k < s.length && s[k] === " ") k++;
    return k;
  };
  let content_indent = null;
  if (indicator !== null) {
    content_indent = parent_indent + indicator;
  } else {
    let detected = null;
    for (let j = p.pos; j < p.end && detected === null; j++)
      if (!__y_is_blank(p.lines[j].raw))
        detected = count_spaces(p.lines[j].raw);
    if (detected !== null && detected > parent_indent)
      content_indent = detected;
  }
  if (content_indent === null) return __y_string("");
  const collected = [];
  let j = p.pos;
  while (j < p.end) {
    const line = p.lines[j];
    if (__y_is_blank(line.raw)) {
      collected.push("");
      j++;
    } else if (count_spaces(line.raw) < content_indent) {
      break;
    } else {
      collected.push(line.raw.slice(content_indent));
      j++;
    }
  }
  p.pos = j;
  let trailing = 0;
  const body = collected.slice();
  while (body.length > 0 && body[body.length - 1] === "") {
    trailing++;
    body.pop();
  }
  const buf = [];
  if (!folded) {
    body.forEach(function (l, idx) {
      if (idx > 0) buf.push("\n");
      buf.push(l);
    });
  } else {
    let idx = 0;
    while (idx < body.length && body[idx] === "") {
      buf.push("\n");
      idx++;
    }
    let have_prev = false, prev = "", gap = 0;
    while (idx < body.length) {
      const l = body[idx];
      if (have_prev) {
        if (gap === 1) {
          if ((prev !== "" && prev[0] === " ") || (l !== "" && l[0] === " "))
            buf.push("\n");
          else buf.push(" ");
        } else {
          for (let k = 0; k < gap - 1; k++) buf.push("\n");
        }
      }
      buf.push(l);
      prev = l;
      have_prev = true;
      let blanks = 0, nxt = idx + 1;
      while (nxt < body.length && body[nxt] === "") {
        blanks++;
        nxt++;
      }
      gap = blanks + 1;
      idx = nxt;
    }
  }
  if (body.length > 0) {
    for (let k = 0; k <= trailing; k++) buf.push("\n");
  } else {
    for (let k = 0; k < trailing; k++) buf.push("\n");
  }
  let text = buf.join("");
  const strip_nl = function (s) {
    let e = s.length;
    while (e > 0 && s[e - 1] === "\n") e--;
    return s.slice(0, e);
  };
  if (chomp === 1) text = strip_nl(text);
  else if (chomp === 0) {
    const s = strip_nl(text);
    text = s === "" ? "" : s + "\n";
  }
  return __y_string(text);
}
function __y_gather_flow(p, first_text, line_no) {
  let buf = first_text;
  while (!__y_flow_balanced(buf)) {
    if (p.pos >= p.end)
      __y_fail_at(line_no, 1, "unterminated flow collection");
    buf = buf + "\n" + p.lines[p.pos].raw;
    p.pos++;
  }
  return buf;
}
function __y_flow_balanced(buf) {
  let depth = 0, quote = "", comment = false;
  const n = buf.length;
  let i = 0;
  while (i < n) {
    const c = buf[i];
    if (comment) {
      if (c === "\n") comment = false;
      i++;
    } else if (quote === "'") {
      if (c === "'") {
        if (i + 1 < n && buf[i + 1] === "'") i += 2;
        else { quote = ""; i++; }
      } else i++;
    } else if (quote === "\"") {
      if (c === "\\") i += 2;
      else {
        if (c === "\"") quote = "";
        i++;
      }
    } else if (c === "#" &&
               (i === 0 || buf[i - 1] === " " || buf[i - 1] === "\t" ||
                buf[i - 1] === "\n")) {
      comment = true;
      i++;
    } else {
      if (c === "'" || c === "\"") quote = c;
      if (c === "[" || c === "{") depth++;
      if (c === "]" || c === "}") depth--;
      i++;
    }
  }
  return depth <= 0;
}
function __y_flow_skip_ws(cur) {
  for (;;) {
    const c = __y_peek(cur);
    if (c === " " || c === "\t" || c === "\n" || c === "\r") {
      __y_bump(cur);
    } else if (c === "#") {
      while (__y_peek(cur) !== null && __y_peek(cur) !== "\n") __y_bump(cur);
    } else return;
  }
}
function __y_flow_read_anchor(cur) {
  const start = cur.i;
  for (;;) {
    const c = __y_peek(cur);
    if (c !== null && __y_is_anchor_char(c)) __y_bump(cur);
    else break;
  }
  if (cur.i === start) __y_fail_at(cur.line, cur.col, "empty anchor name");
  return cur.buf.slice(start, cur.i);
}
function __y_flow_parse_node_full(p, cur) {
  let anchor = null;
  for (;;) {
    __y_flow_skip_ws(cur);
    const c = __y_peek(cur);
    if (c === null)
      __y_fail_at(cur.line, cur.col, "unexpected end of flow collection");
    if (c === "&") {
      if (anchor !== null)
        __y_fail_at(cur.line, cur.col, "duplicate anchor on the same node");
      __y_bump(cur);
      anchor = __y_flow_read_anchor(cur);
    } else if (c === "!") {
      __y_fail_unsupported(cur.line, cur.col, "explicit tags are not supported");
    } else break;
  }
  const node = __y_flow_parse_atom(p, cur);
  __y_register(p, anchor, node[0]);
  return node;
}
function __y_flow_parse_node(p, cur) {
  return __y_flow_parse_node_full(p, cur)[0];
}
function __y_flow_parse_atom(p, cur) {
  const c = __y_peek(cur);
  if (c === null)
    __y_fail_at(cur.line, cur.col, "unexpected end of flow collection");
  if (c === "[") return __y_flow_parse_sequence(p, cur);
  if (c === "{") return __y_flow_parse_mapping(p, cur);
  if (c === "|" || c === ">")
    __y_fail_at(cur.line, cur.col,
                "block scalars are not allowed in flow collections");
  if (c === "'" || c === "\"") {
    let text;
    try {
      text = c === "'" ? __y_parse_single(cur) : __y_parse_double(cur);
    } catch (e) {
      if (e && e.yunterminated)
        __y_fail_at(cur.line, cur.col, "unterminated quoted scalar");
      throw e;
    }
    return [__y_string(text), text];
  }
  if (c === "*") {
    __y_bump(cur);
    const name = __y_flow_read_anchor(cur);
    const src = p.anchors.get(name);
    if (src === undefined) __y_fail_alias(name, cur.line, cur.col);
    const v = __y_clone(src);
    return [v, v.k === 5 ? v.s : null];
  }
  return __y_flow_parse_plain(p, cur);
}
function __y_flow_parse_plain(p, cur) {
  const start_line = cur.line, start_col = cur.col;
  const raw = [];
  let prev = null;
  for (;;) {
    const c = __y_peek(cur);
    if (c === null) break;
    if (c === "," || c === "[" || c === "]" || c === "{" || c === "}") break;
    if (c === ":") {
      const nxt = __y_peek_at(cur, 1);
      if (nxt === null || nxt === " " || nxt === "\t" || nxt === "\n" ||
          nxt === "," || nxt === "]" || nxt === "}" || nxt === "[" ||
          nxt === "{")
        break;
    }
    if (c === "#" &&
        (prev === null || prev === " " || prev === "\t" || prev === "\n"))
      break;
    raw.push(c);
    prev = c;
    __y_bump(cur);
  }
  const text = __y_fold_flow_plain(raw.join(""));
  if (text === "") __y_fail_at(start_line, start_col, "expected a value");
  return [__y_resolve_plain(text), text];
}
function __y_fold_flow_plain(raw) {
  const buf = [];
  let started = false, pending = 0;
  for (const seg0 of raw.split("\n")) {
    const seg = __y_trim(seg0);
    if (!started) {
      if (seg !== "") {
        buf.push(seg);
        started = true;
      }
    } else if (seg === "") {
      pending++;
    } else {
      __y_append_folded(buf, pending + 1);
      buf.push(seg);
      pending = 0;
    }
  }
  return buf.join("");
}
function __y_flow_parse_pair_value(p, cur) {
  __y_flow_skip_ws(cur);
  const c = __y_peek(cur);
  if (c === null || c === "," || c === "}" || c === "]") return __y_null();
  return __y_flow_parse_node(p, cur);
}
function __y_flow_parse_sequence(p, cur) {
  __y_bump(cur);
  const items = [];
  __y_flow_skip_ws(cur);
  if (__y_peek(cur) === "]") {
    __y_bump(cur);
    return [__yval(6), null];
  }
  for (;;) {
    items.push(__y_flow_parse_entry(p, cur));
    __y_flow_skip_ws(cur);
    const c = __y_peek(cur);
    if (c === null)
      __y_fail_at(cur.line, cur.col, "unterminated flow sequence");
    if (c === ",") {
      __y_bump(cur);
      __y_flow_skip_ws(cur);
      if (__y_peek(cur) === "]") {
        __y_bump(cur);
        break;
      }
    } else if (c === "]") {
      __y_bump(cur);
      break;
    } else {
      __y_fail_at(cur.line, cur.col, "expected ',' or ']' in flow sequence");
    }
  }
  const v = __yval(6);
  v.a = items;
  return [v, null];
}
function __y_flow_parse_entry(p, cur) {
  const first = __y_flow_parse_node_full(p, cur);
  __y_flow_skip_ws(cur);
  if (__y_peek(cur) === ":") {
    if (first[1] === null)
      __y_fail_at(cur.line, cur.col,
                  "mapping key in a flow sequence must be a scalar");
    const key = first[1];
    const key_line = cur.line, key_col = cur.col;
    __y_bump(cur);
    const parts = [];
    const value = __y_flow_parse_pair_value(p, cur);
    if (key === "<<") __y_builder_merge(parts, value, key_line, key_col);
    else __y_builder_add(parts, key, value, key_line, key_col);
    return __y_builder_finish(parts);
  }
  return first[0];
}
function __y_flow_parse_mapping(p, cur) {
  __y_bump(cur);
  const parts = [];
  __y_flow_skip_ws(cur);
  if (__y_peek(cur) === "}") {
    __y_bump(cur);
    return [__y_builder_finish(parts), null];
  }
  for (;;) {
    __y_flow_skip_ws(cur);
    if (__y_peek(cur) === "?") {
      const nxt = __y_peek_at(cur, 1);
      if (nxt === null || nxt === " " || nxt === "\t" || nxt === "\n" ||
          nxt === "," || nxt === "}")
        __y_fail_unsupported(cur.line, cur.col, "explicit (complex) keys");
    }
    const key_line = cur.line, key_col = cur.col;
    const kv = __y_flow_parse_node_full(p, cur);
    if (kv[1] === null)
      __y_fail_at(key_line, key_col,
                  "mapping key must be a scalar (complex keys are unsupported)");
    const key = kv[1];
    __y_flow_skip_ws(cur);
    let value;
    if (__y_peek(cur) === ":") {
      __y_bump(cur);
      value = __y_flow_parse_pair_value(p, cur);
    } else {
      value = __y_null();
    }
    if (key === "<<") __y_builder_merge(parts, value, key_line, key_col);
    else __y_builder_add(parts, key, value, key_line, key_col);
    __y_flow_skip_ws(cur);
    const c = __y_peek(cur);
    if (c === null)
      __y_fail_at(cur.line, cur.col, "unterminated flow mapping");
    if (c === ",") {
      __y_bump(cur);
      __y_flow_skip_ws(cur);
      if (__y_peek(cur) === "}") {
        __y_bump(cur);
        break;
      }
    } else if (c === "}") {
      __y_bump(cur);
      break;
    } else {
      __y_fail_at(cur.line, cur.col, "expected ',' or '}' in flow mapping");
    }
  }
  return [__y_builder_finish(parts), null];
}
function __y_parse_root(p) {
  __y_skip_blank(p);
  if (p.pos >= p.end) return __y_null();
  const v = __y_parse_block_node(p, 0, null, 0);
  __y_skip_blank(p);
  if (p.pos < p.end)
    __y_fail_at(p.lines[p.pos].no, 1,
                "unexpected content after the document's root node");
  return v;
}
function __yaml_parse_document(src, index) {
  const split = __y_split_documents(src);
  const lines = split[0], ranges = split[1];
  if (index !== null && index >= ranges.length)
    throw { yaml: "yaml: document index " + index + " out of range (" +
                  ranges.length + " document(s) in stream)" };
  if (ranges.length === 0) return __y_null();
  const range = ranges[index === null ? 0 : index];
  const p = { lines: lines, end: range[1], pos: range[0],
              anchors: new Map(), pending: null };
  return __y_parse_root(p);
}
function __yaml_count_documents(src) {
  return __y_split_documents(src)[1].length;
}
function __yaml_parse_index(seg) {
  if (seg === "" || !/^[0-9]+$/.test(seg)) return null;
  try {
    const v = BigInt(seg);
    return v < 0n ? null : v;
  } catch (e) { return null; }
}
function __yaml_resolve(root, path) {
  if (path === "") return root;
  let cursor = root;
  for (const seg of path.split(".")) {
    if (cursor === null) return null;
    if (cursor.k === 7) {
      const found = cursor.o.find(function (kv) { return kv[0] === seg; });
      cursor = found === undefined ? null : found[1];
    } else if (cursor.k === 6) {
      const idx = __yaml_parse_index(seg);
      if (idx !== null && idx < BigInt(cursor.a.length))
        cursor = cursor.a[Number(idx)];
      else cursor = null;
    } else cursor = null;
  }
  return cursor;
}
function __yaml_walk_parent(root, segs) {
  let cursor = root, status = 0;
  for (const seg of segs) {
    if (status !== 0) break;
    if (cursor.k === 7) {
      const found = cursor.o.find(function (kv) { return kv[0] === seg; });
      if (found !== undefined) {
        cursor = found[1];
      } else {
        const t = __yval(7);
        cursor.o.push([seg, t]);
        cursor = t;
      }
    } else if (cursor.k === 6) {
      const idx = __yaml_parse_index(seg);
      if (idx === null) status = 1;
      else if (idx >= BigInt(cursor.a.length)) status = 3;
      else cursor = cursor.a[Number(idx)];
    } else status = 1;
  }
  if (status !== 0) return [status, null];
  if (cursor.k !== 7) return [1, null];
  return [0, cursor];
}
function __yaml_set_value(doc, path, value) {
  if (path === "") return 1;
  const segs = path.split(".");
  const w = __yaml_walk_parent(doc.root, segs.slice(0, -1));
  if (w[0] !== 0) return w[0];
  const parent = w[1], key = segs[segs.length - 1];
  const at = parent.o.findIndex(function (kv) { return kv[0] === key; });
  if (at >= 0) parent.o[at] = [key, value];
  else parent.o.push([key, value]);
  doc.ser = "";
  return 0;
}
function __yaml_push_value(doc, path, value) {
  if (path === "") return 1;
  const existing = __yaml_resolve(doc.root, path);
  if (existing !== null && existing.k !== 6) return 1;
  const segs = path.split(".");
  const w = __yaml_walk_parent(doc.root, segs.slice(0, -1));
  if (w[0] !== 0) return w[0];
  const parent = w[1], key = segs[segs.length - 1];
  const found = parent.o.find(function (kv) { return kv[0] === key; });
  if (found !== undefined) {
    found[1].a.push(value);
  } else {
    const arr = __yval(6);
    arr.a = [value];
    parent.o.push([key, arr]);
  }
  doc.ser = "";
  return 0;
}
function __yaml_remove_at(doc, path) {
  if (path === "") return 1;
  const segs = path.split(".");
  let cursor = doc.root, status = 0;
  for (const seg of segs.slice(0, -1)) {
    if (status !== 0) break;
    if (cursor.k === 7) {
      const found = cursor.o.find(function (kv) { return kv[0] === seg; });
      if (found !== undefined) cursor = found[1];
      else status = 3;
    } else if (cursor.k === 6) {
      const idx = __yaml_parse_index(seg);
      if (idx === null) status = 1;
      else if (idx >= BigInt(cursor.a.length)) status = 3;
      else cursor = cursor.a[Number(idx)];
    } else status = 1;
  }
  if (status !== 0) return status;
  const last = segs[segs.length - 1];
  if (cursor.k === 7) {
    if (cursor.o.some(function (kv) { return kv[0] === last; })) {
      cursor.o = cursor.o.filter(function (kv) { return kv[0] !== last; });
      doc.ser = "";
      return 0;
    }
    return 3;
  }
  if (cursor.k === 6) {
    const idx = __yaml_parse_index(last);
    if (idx === null) return 1;
    if (idx >= BigInt(cursor.a.length)) return 3;
    cursor.a = cursor.a.filter(function (_, k) { return k !== Number(idx); });
    doc.ser = "";
    return 0;
  }
  return 1;
}
function __yaml_plain_safe(s, is_key) {
  const n = s.length;
  if (n === 0) return false;
  if (__y_is_null(s)) return false;
  if (["true", "True", "TRUE", "false", "False", "FALSE"].indexOf(s) >= 0)
    return false;
  if (__y_int_syntax(s) !== null) return false;
  if (__y_parse_float(s) !== null) return false;
  if (is_key && s === "<<") return false;
  const c0 = s[0];
  if (__y_is_indicator(c0) || c0 === "'" || c0 === "\"") return false;
  if ((c0 === "-" || c0 === "?") && (n === 1 || s[1] === " ")) return false;
  if (c0 === ":") return false;
  if (s[0] === " " || s[n - 1] === " " || s[n - 1] === ":") return false;
  for (let i = 0; i < n; i++) {
    const code = s.charCodeAt(i);
    if (code < 0x20 || code === 0x7F || s[i] === "\t") return false;
  }
  for (let i = 0; i + 1 < n; i++) {
    if (s[i] === ":" && s[i + 1] === " ") return false;
    if (s[i] === " " && s[i + 1] === "#") return false;
  }
  if (is_key && s.indexOf(":") >= 0) return false;
  return true;
}
function __yaml_write_string(out, s, is_key) {
  if (__yaml_plain_safe(s, is_key)) {
    out.push(s);
    return;
  }
  out.push("\"");
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (c === "\"") out.push("\\\"");
    else if (c === "\\") out.push("\\\\");
    else if (c === "\n") out.push("\\n");
    else if (c === "\r") out.push("\\r");
    else if (c === "\t") out.push("\\t");
    else if (c === "\0") out.push("\\0");
    else {
      const code = s.charCodeAt(i);
      if (code < 0x20 || code === 0x7F)
        out.push("\\x" + code.toString(16).toUpperCase().padStart(2, "0"));
      else out.push(c);
    }
  }
  out.push("\"");
}
function __yaml_write_float(out, v) {
  if (Number.isNaN(v)) { out.push(".nan"); return; }
  if (v === Infinity) { out.push(".inf"); return; }
  if (v === -Infinity) { out.push("-.inf"); return; }
  const text = __jf64_text(v);
  if (text === null) { out.push(".nan"); return; }
  out.push(text);
  if (text.indexOf(".") < 0 && text.indexOf("e") < 0 &&
      text.indexOf("E") < 0)
    out.push(".0");
}
function __yaml_write_scalar(out, v) {
  if (v.k === 2) out.push(v.b ? "true" : "false");
  else if (v.k === 3) out.push(v.i.toString());
  else if (v.k === 4) __yaml_write_float(out, v.f);
  else if (v.k === 5) __yaml_write_string(out, v.s, false);
  else if (v.k === 6) out.push("[]");
  else if (v.k === 7) out.push("{}");
  else out.push("null");
}
function __yaml_emit_mapping(out, table, indent) {
  for (const kv of table.o) {
    out.push(" ".repeat(indent));
    __yaml_write_string(out, kv[0], true);
    out.push(":");
    const v = kv[1];
    if (v.k === 7) {
      if (v.o.length === 0) out.push(" {}\n");
      else {
        out.push("\n");
        __yaml_emit_mapping(out, v, indent + 2);
      }
    } else if (v.k === 6) {
      if (v.a.length === 0) out.push(" []\n");
      else {
        out.push("\n");
        __yaml_emit_sequence(out, v, indent + 2);
      }
    } else {
      out.push(" ");
      __yaml_write_scalar(out, v);
      out.push("\n");
    }
  }
}
function __yaml_emit_sequence(out, arr, indent) {
  for (const item of arr.a) {
    out.push(" ".repeat(indent));
    if (item.k === 7) {
      if (item.o.length === 0) out.push("- {}\n");
      else {
        out.push("-\n");
        __yaml_emit_mapping(out, item, indent + 2);
      }
    } else if (item.k === 6) {
      if (item.a.length === 0) out.push("- []\n");
      else {
        out.push("-\n");
        __yaml_emit_sequence(out, item, indent + 2);
      }
    } else {
      out.push("- ");
      __yaml_write_scalar(out, item);
      out.push("\n");
    }
  }
}
function __yaml_stringify_doc(doc) {
  const out = [];
  const root = doc.root;
  if (root.k === 7) {
    if (root.o.length === 0) out.push("{}\n");
    else __yaml_emit_mapping(out, root, 0);
  } else if (root.k === 6) {
    if (root.a.length === 0) out.push("[]\n");
    else __yaml_emit_sequence(out, root, 0);
  } else {
    __yaml_write_scalar(out, root);
    out.push("\n");
  }
  return out.join("");
}
function __yaml_write_json_string(out, s) {
  out.push("\"");
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (c === "\"") out.push("\\\"");
    else if (c === "\\") out.push("\\\\");
    else if (c === "\n") out.push("\\n");
    else if (c === "\r") out.push("\\r");
    else if (c === "\t") out.push("\\t");
    else if (c === "\b") out.push("\\b");
    else if (c === "\f") out.push("\\f");
    else {
      const code = s.charCodeAt(i);
      if (code < 0x20)
        out.push("\\u" + code.toString(16).toUpperCase().padStart(4, "0"));
      else out.push(c);
    }
  }
  out.push("\"");
}
function __yaml_emit_json(out, v) {
  if (v.k === 1) out.push("null");
  else if (v.k === 2) out.push(v.b ? "true" : "false");
  else if (v.k === 3) out.push(v.i.toString());
  else if (v.k === 4) {
    if (!Number.isFinite(v.f)) throw { ynonfinite: true };
    __yaml_write_float(out, v.f);
  } else if (v.k === 5) {
    __yaml_write_json_string(out, v.s);
  } else if (v.k === 6) {
    out.push("[");
    v.a.forEach(function (item, idx) {
      if (idx > 0) out.push(",");
      __yaml_emit_json(out, item);
    });
    out.push("]");
  } else if (v.k === 7) {
    out.push("{");
    v.o.forEach(function (kv, idx) {
      if (idx > 0) out.push(",");
      __yaml_write_json_string(out, kv[0]);
      out.push(":");
      __yaml_emit_json(out, kv[1]);
    });
    out.push("}");
  } else {
    throw { ynonfinite: true };
  }
}
function __yaml_register(root) {
  const h = __fs_next++;
  __yaml_docs.set(h, { root: root, ser: "" });
  return h;
}
function __yaml_out_str(out_ptr, out_len, s) {
  const bytes = __y_bytes(s);
  __store(out_ptr, "u64", __intern(bytes));
  __store(out_len, "u64", bytes.length);
}
function __yaml_parse(ptr, len, index) {
  __yaml_err = "";
  len = Math.trunc(len);
  if (len < 0 || (len > 0 && Math.trunc(ptr) === 0)) {
    __yaml_err = "yaml: invalid argument (null bytes)";
    return 0;
  }
  try {
    const data = __y_latin1(__bytes(ptr, len));
    if (index !== null && index < 0) return 0;
    const root = __yaml_parse_document(data, index);
    return __yaml_register(root);
  } catch (e) {
    if (e && e.yaml) __yaml_err = e.yaml;
    return 0;
  }
}
function __yaml_count(ptr, len, out) {
  __yaml_err = "";
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  len = Math.trunc(len);
  if (len < 0 || (len > 0 && Math.trunc(ptr) === 0)) return 1;
  try {
    const n = __yaml_count_documents(__y_latin1(__bytes(ptr, len)));
    __store(out, "u64", n);
    return 0;
  } catch (e) {
    if (e && e.yaml) __yaml_err = e.yaml;
    return 1;
  }
}
function __yaml_new() {
  __yaml_err = "";
  return __yaml_register(__yval(7));
}
function __yaml_last_error(out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  if (__yaml_err === "") {
    __store(out_ptr, "u64", 0);
    __store(out_len, "u64", 0);
    return 3;
  }
  __yaml_out_str(out_ptr, out_len, __yaml_err);
  return 0;
}
function __yaml_path_arg(ptr, len) {
  len = Math.trunc(len);
  if (len < 0 || (len > 0 && Math.trunc(ptr) === 0)) return null;
  return __y_latin1(__bytes(ptr, len));
}
function __yaml_kind(h, pptr, plen, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u32", 0);
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    const v = __yaml_resolve(doc.root, path);
    if (v === null) return 3;
    __store(out, "u32", v.k);
    return 0;
  } catch (e) { return 1; }
}
function __yaml_get_string(h, pptr, plen, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    const v = __yaml_resolve(doc.root, path);
    if (v === null) return 3;
    if (v.k !== 5) return 1;
    __yaml_out_str(out_ptr, out_len, v.s);
    return 0;
  } catch (e) { return 1; }
}
function __yaml_get_num(which, h, pptr, plen, out) {
  if (Math.trunc(out) === 0) return 1;
  if (which === 1) __store(out, "f64", 0);
  else if (which === 2) __store(out, "u32", 0);
  else __store(out, "u64", 0);
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    const v = __yaml_resolve(doc.root, path);
    if (v === null) return 3;
    if (which === 0) {
      if (v.k !== 3) return 1;
      __dv.setBigInt64(Math.trunc(out), v.i, true);
      return 0;
    }
    if (which === 1) {
      if (v.k !== 4) return 1;
      __store(out, "f64", v.f);
      return 0;
    }
    if (which === 2) {
      if (v.k !== 2) return 1;
      __store(out, "u32", v.b ? 1 : 0);
      return 0;
    }
    if (which === 3) {
      if (v.k !== 6) return 1;
      __store(out, "u64", v.a.length);
      return 0;
    }
    if (v.k !== 7) return 1;
    __store(out, "u64", v.o.length);
    return 0;
  } catch (e) { return 1; }
}
function __yaml_array_get_string(h, pptr, plen, idx, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    const v = __yaml_resolve(doc.root, path);
    if (v === null) return 3;
    if (v.k !== 6) return 1;
    const i = Math.trunc(idx);
    if (i < 0 || i >= v.a.length) return 3;
    const item = v.a[i];
    if (item.k !== 5) return 1;
    __yaml_out_str(out_ptr, out_len, item.s);
    return 0;
  } catch (e) { return 1; }
}
function __yaml_table_key_at(h, pptr, plen, idx, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    const v = __yaml_resolve(doc.root, path);
    if (v === null) return 3;
    if (v.k !== 7) return 1;
    const i = Math.trunc(idx);
    if (i < 0 || i >= v.o.length) return 3;
    __yaml_out_str(out_ptr, out_len, v.o[i][0]);
    return 0;
  } catch (e) { return 1; }
}
function __yaml_array_get_i64(h, pptr, plen, idx, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "i64", 0);
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    const v = __yaml_resolve(doc.root, path);
    if (v === null) return 3;
    if (v.k !== 6) return 1;
    const i = Math.trunc(idx);
    if (i < 0 || i >= v.a.length) return 3;
    const item = v.a[i];
    if (item.k !== 3) return 1;
    __dv.setBigInt64(Math.trunc(out), item.i, true);
    return 0;
  } catch (e) { return 1; }
}
function __yaml_set_str(is_set, h, pptr, plen, vptr, vlen) {
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    vlen = Math.trunc(vlen);
    if (vlen < 0 || (vlen > 0 && Math.trunc(vptr) === 0)) return 1;
    const v = __y_string(__y_latin1(__bytes(vptr, vlen)));
    return is_set ? __yaml_set_value(doc, path, v)
                  : __yaml_push_value(doc, path, v);
  } catch (e) { return 1; }
}
function __yaml_set_num(which, is_set, h, pptr, plen, val) {
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    let v;
    if (which === 0) {
      v = __yval(3);
      v.i = BigInt(Math.trunc(val));
    } else if (which === 1) {
      v = __yval(4);
      v.f = val;
    } else {
      v = __yval(2);
      v.b = (Math.trunc(val) >>> 0) !== 0;
    }
    return is_set ? __yaml_set_value(doc, path, v)
                  : __yaml_push_value(doc, path, v);
  } catch (e) { return 1; }
}
function __yaml_set_kind(kind, is_set, h, pptr, plen) {
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    const v = __yval(kind);
    return is_set ? __yaml_set_value(doc, path, v)
                  : __yaml_push_value(doc, path, v);
  } catch (e) { return 1; }
}
function __yaml_remove(h, pptr, plen) {
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  try {
    const path = __yaml_path_arg(pptr, plen);
    if (path === null) return 1;
    return __yaml_remove_at(doc, path);
  } catch (e) { return 1; }
}
function __yaml_stringify(is_json, h, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  const doc = __yaml_docs.get(Math.trunc(h));
  if (doc === undefined) return 2;
  if (!is_json) {
    const text = __yaml_stringify_doc(doc);
    doc.ser = text;
    __yaml_out_str(out_ptr, out_len, text);
    return 0;
  }
  try {
    const out = [];
    __yaml_emit_json(out, doc.root);
    const text = out.join("");
    doc.ser = text;
    __yaml_out_str(out_ptr, out_len, text);
    return 0;
  } catch (e) {
    __yaml_err = "yaml: non-finite number cannot be represented in JSON";
    return 1;
  }
}
const __cookies = new Map();
const __cookie_jars = new Map();
let __cookie_err = "";
function __ck_str(ptr, len) {
  const bytes = __bytes(ptr, len);
  let s = "";
  for (let i = 0; i < bytes.length; i += 8192)
    s += String.fromCharCode.apply(null, bytes.subarray(i, i + 8192));
  return s;
}
function __ck_bytes(s) {
  const b = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) b[i] = s.charCodeAt(i) & 255;
  return b;
}
function __ck_is_token(c) {
  const n = c.charCodeAt(0);
  return (n >= 48 && n <= 57) || (n >= 65 && n <= 90) ||
    (n >= 97 && n <= 122) || "!#$%&'*+-.^_`|~".indexOf(c) >= 0;
}
function __ck_valid_name(s) {
  if (s.length === 0) return false;
  for (let i = 0; i < s.length; i++) if (!__ck_is_token(s[i])) return false;
  return true;
}
function __ck_valid_value(s) {
  for (let i = 0; i < s.length; i++) {
    const n = s.charCodeAt(i);
    if (!(n === 0x21 || (n >= 0x23 && n <= 0x2b) ||
          (n >= 0x2d && n <= 0x3a) || (n >= 0x3c && n <= 0x5b) ||
          (n >= 0x5d && n <= 0x7e))) return false;
  }
  return true;
}
function __ck_trim(s) {
  let i = 0, j = s.length;
  while (i < j && (s[i] === " " || s[i] === "\t")) i++;
  while (j > i && (s[j - 1] === " " || s[j - 1] === "\t")) j--;
  return s.slice(i, j);
}
function __ck_fold(s) {
  let r = "";
  for (let i = 0; i < s.length; i++) {
    const n = s.charCodeAt(i);
    r += String.fromCharCode(n >= 65 && n <= 90 ? n + 32 : n);
  }
  return r;
}
function __ck_eq_fold(a, b) {
  return a.length === b.length && __ck_fold(a) === __ck_fold(b);
}
function __ck_is_ctl(c) {
  const n = c.charCodeAt(0);
  return n < 0x20 || n === 0x7f;
}
function __ck_normalize_domain(s) {
  const d = s.length > 0 && s[0] === "." ? s.slice(1) : s;
  if (d.length === 0) return null;
  for (let i = 0; i < d.length; i++) {
    const n = d.charCodeAt(i);
    const alnum = (n >= 48 && n <= 57) || (n >= 65 && n <= 90) ||
      (n >= 97 && n <= 122);
    if (!alnum && d[i] !== "-" && d[i] !== "." && d[i] !== "_") return null;
  }
  return __ck_fold(d);
}
function __ck_days_from_civil(y0, m, d) {
  const y = m <= 2 ? y0 - 1 : y0;
  const era = Math.trunc((y >= 0 ? y : y - 399) / 400);
  const yoe = y - era * 400;
  const mp = m > 2 ? m - 3 : m + 9;
  const doy = Math.trunc((153 * mp + 2) / 5) + d - 1;
  const doe = yoe * 365 + Math.trunc(yoe / 4) + doy - Math.trunc(yoe / 100);
  return era * 146097 + doe - 719468;
}
function __ck_civil_from_days(z0) {
  const z = z0 + 719468;
  const era = Math.trunc((z >= 0 ? z : z - 146096) / 146097);
  const doe = z - era * 146097;
  const yoe = Math.trunc((doe - Math.trunc(doe / 1460) +
    Math.trunc(doe / 36524) - Math.trunc(doe / 146096)) / 365);
  const y = yoe + era * 400;
  const doy = doe - (365 * yoe + Math.trunc(yoe / 4) - Math.trunc(yoe / 100));
  const mp = Math.trunc((5 * doy + 2) / 153);
  const d = doy - Math.trunc((153 * mp + 2) / 5) + 1;
  const m = mp < 10 ? mp + 3 : mp - 9;
  return [m <= 2 ? y + 1 : y, m, d];
}
const __ck_months = ["jan", "feb", "mar", "apr", "may", "jun", "jul",
  "aug", "sep", "oct", "nov", "dec"];
function __ck_is_date_delim(c) {
  const n = c.charCodeAt(0);
  return n === 0x09 || (n >= 0x20 && n <= 0x2f) ||
    (n >= 0x3b && n <= 0x40) || (n >= 0x5b && n <= 0x60) ||
    (n >= 0x7b && n <= 0x7e);
}
function __ck_leading_uint(tok, maxd) {
  let v = 0, i = 0;
  while (i < tok.length && i < maxd && tok[i] >= "0" && tok[i] <= "9") {
    v = v * 10 + (tok.charCodeAt(i) - 48);
    i++;
  }
  return i === 0 ? null : [v, i];
}
function __ck_token_time(tok) {
  const h = __ck_leading_uint(tok, 2);
  if (h === null) return null;
  let rest = tok.slice(h[1]);
  if (rest.length === 0 || rest[0] !== ":") return null;
  rest = rest.slice(1);
  const mi = __ck_leading_uint(rest, 2);
  if (mi === null) return null;
  rest = rest.slice(mi[1]);
  if (rest.length === 0 || rest[0] !== ":") return null;
  rest = rest.slice(1);
  const sec = __ck_leading_uint(rest, 2);
  if (sec === null) return null;
  return [h[0], mi[0], sec[0]];
}
function __ck_parse_date(s) {
  let time = null, day = null, month = null, year = null;
  const n = s.length;
  let i = 0;
  while (i < n) {
    while (i < n && __ck_is_date_delim(s[i])) i++;
    if (i < n) {
      const start = i;
      while (i < n && !__ck_is_date_delim(s[i])) i++;
      const tok = s.slice(start, i);
      let consumed = false;
      if (time === null) {
        const t = __ck_token_time(tok);
        if (t !== null) { time = t; consumed = true; }
      }
      if (!consumed && day === null) {
        const r = __ck_leading_uint(tok, 2);
        if (r !== null && (r[1] === tok.length ||
            !(tok[r[1]] >= "0" && tok[r[1]] <= "9"))) {
          day = r[0]; consumed = true;
        }
      }
      if (!consumed && month === null && tok.length >= 3) {
        const head = __ck_fold(tok.slice(0, 3));
        const idx = __ck_months.indexOf(head);
        if (idx >= 0) { month = idx + 1; consumed = true; }
      }
      if (!consumed && year === null) {
        const r = __ck_leading_uint(tok, 4);
        if (r !== null && r[1] >= 2 && (r[1] === tok.length ||
            !(tok[r[1]] >= "0" && tok[r[1]] <= "9"))) {
          year = r[1] === 2 ? (r[0] >= 70 ? r[0] + 1900 : r[0] + 2000)
                             : r[0];
        }
      }
    }
  }
  if (time === null || day === null || month === null || year === null)
    return null;
  if (day < 1 || day > 31 || year < 1601 || time[0] > 23 ||
      time[1] > 59 || time[2] > 59) return null;
  return __ck_days_from_civil(year, month, day) * 86400 +
    time[0] * 3600 + time[1] * 60 + time[2];
}
const __ck_wd = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const __ck_mfull = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul",
  "Aug", "Sep", "Oct", "Nov", "Dec"];
function __ck_pad2(v) { return (v < 10 ? "0" : "") + v; }
function __ck_format_imf(unix) {
  unix = Math.trunc(unix);
  const days = unix >= 0 ? Math.trunc(unix / 86400)
                          : Math.trunc((unix - 86399) / 86400);
  let rem = unix - days * 86400;
  const c = __ck_civil_from_days(days);
  let wd = (days + 4) % 7;
  if (wd < 0) wd += 7;
  const hh = Math.trunc(rem / 3600);
  rem -= hh * 3600;
  const mi = Math.trunc(rem / 60);
  const sec = rem - mi * 60;
  const ys = c[0] >= 0 && c[0] <= 9999
    ? String(c[0]).padStart(4, "0") : String(c[0]);
  return __ck_wd[wd] + ", " + __ck_pad2(c[2]) + " " + __ck_mfull[c[1] - 1] +
    " " + ys + " " + __ck_pad2(hh) + ":" + __ck_pad2(mi) + ":" +
    __ck_pad2(sec) + " GMT";
}
function __ck_parse_max_age(s) {
  const n = s.length;
  if (n === 0) return null;
  const neg = s[0] === "-";
  const start = neg ? 1 : 0;
  if (start >= n) return null;
  const cap = 1n << 62n;
  let v = 0n;
  for (let i = start; i < n; i++) {
    const c = s[i];
    if (c < "0" || c > "9") return null;
    const digit = BigInt(s.charCodeAt(i) - 48);
    if (v >= (cap - 9n) / 10n) v = cap;
    else v = v * 10n + digit;
  }
  return Number(neg ? -v : v);
}
function __ck_new_cookie(name, value) {
  return { name: name, value: value, domain: null, path: null,
    expires: null, max_age: null, secure: false, http_only: false,
    partitioned: false, same_site: 0, host_only: true };
}
function __ck_parse_pair(segment) {
  const eq = segment.indexOf("=");
  if (eq < 0) return null;
  const name = __ck_trim(segment.slice(0, eq));
  if (!__ck_valid_name(name)) return null;
  let value = __ck_trim(segment.slice(eq + 1));
  if (value.length >= 2 && value[0] === "\"" &&
      value[value.length - 1] === "\"")
    value = value.slice(1, value.length - 1);
  if (!__ck_valid_value(value)) return null;
  return __ck_new_cookie(name, value);
}
function __ck_parse_set_cookie(raw) {
  let semi = raw.indexOf(";");
  if (semi < 0) semi = raw.length;
  const cookie = __ck_parse_pair(__ck_trim(raw.slice(0, semi)));
  if (cookie === null) return null;
  if (semi < raw.length) {
    const segs = raw.slice(semi + 1).split(";");
    for (let k = 0; k < segs.length; k++) {
      const attr = __ck_trim(segs[k]);
      if (attr === "") continue;
      const e = attr.indexOf("=");
      const aname = e >= 0 ? __ck_trim(attr.slice(0, e)) : attr;
      const avalue = e >= 0 ? __ck_trim(attr.slice(e + 1)) : "";
      if (__ck_eq_fold(aname, "expires")) {
        const ts = __ck_parse_date(avalue);
        if (ts !== null) cookie.expires = ts;
      } else if (__ck_eq_fold(aname, "max-age")) {
        const ma = __ck_parse_max_age(avalue);
        if (ma !== null) cookie.max_age = ma;
      } else if (__ck_eq_fold(aname, "domain")) {
        const d = __ck_normalize_domain(avalue);
        if (d !== null) { cookie.domain = d; cookie.host_only = false; }
      } else if (__ck_eq_fold(aname, "path")) {
        if (avalue.length > 0 && avalue[0] === "/") {
          let bad = false;
          for (let i = 0; i < avalue.length; i++)
            if (__ck_is_ctl(avalue[i])) bad = true;
          if (!bad) cookie.path = avalue;
        }
      } else if (__ck_eq_fold(aname, "secure")) cookie.secure = true;
      else if (__ck_eq_fold(aname, "httponly")) cookie.http_only = true;
      else if (__ck_eq_fold(aname, "partitioned"))
        cookie.partitioned = true;
      else if (__ck_eq_fold(aname, "samesite")) {
        if (__ck_eq_fold(avalue, "lax")) cookie.same_site = 1;
        else if (__ck_eq_fold(avalue, "strict")) cookie.same_site = 2;
        else if (__ck_eq_fold(avalue, "none")) cookie.same_site = 3;
      }
    }
  }
  return cookie;
}
function __ck_serialize(c, pair_only) {
  let out = c.name + "=" + c.value;
  if (!pair_only) {
    if (c.domain !== null) out += "; Domain=" + c.domain;
    if (c.path !== null) out += "; Path=" + c.path;
    if (c.expires !== null)
      out += "; Expires=" + __ck_format_imf(c.expires);
    if (c.max_age !== null)
      out += "; Max-Age=" + BigInt(Math.trunc(c.max_age)).toString();
    if (c.secure) out += "; Secure";
    if (c.http_only) out += "; HttpOnly";
    if (c.same_site === 1) out += "; SameSite=Lax";
    else if (c.same_site === 2) out += "; SameSite=Strict";
    else if (c.same_site === 3) out += "; SameSite=None";
    if (c.partitioned) out += "; Partitioned";
  }
  return out;
}
function __ck_host_is_ip(host) {
  if (host === "") return false;
  if (host.indexOf(":") >= 0) return true;
  const parts = host.split(".");
  if (parts.length !== 4) return false;
  for (let k = 0; k < 4; k++) {
    const p = parts[k];
    if (p.length < 1 || p.length > 3) return false;
    for (let i = 0; i < p.length; i++)
      if (p[i] < "0" || p[i] > "9") return false;
  }
  return true;
}
function __ck_domain_match(domain, host) {
  if (domain === "" || host === "") return false;
  if (__ck_eq_fold(domain, host)) return true;
  if (__ck_host_is_ip(host)) return false;
  const dl = domain.length, hl = host.length;
  return hl > dl && host[hl - dl - 1] === "." &&
    __ck_eq_fold(host.slice(hl - dl), domain);
}
function __ck_path_match(cookie_path, request_path) {
  if (cookie_path === "") return false;
  const rp = request_path === "" ? "/" : request_path;
  if (cookie_path === rp) return true;
  const cl = cookie_path.length, rl = rp.length;
  return rl > cl && rp.slice(0, cl) === cookie_path &&
    (cookie_path[cl - 1] === "/" || rp[cl] === "/");
}
function __ck_register(c) {
  const h = __fs_next++;
  __cookies.set(h, c);
  return h;
}
function __ck_out_string(out_ptr, out_len, v) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  if (v === null) return 3;
  if (v.length > 0) __store(out_ptr, "u64", __intern(__ck_bytes(v)));
  __store(out_len, "u64", v.length);
  return 0;
}
function __cookie_last_error(out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  if (__cookie_err === "") {
    __store(out_ptr, "u64", 0);
    __store(out_len, "u64", 0);
    return 3;
  }
  __store(out_ptr, "u64", __intern(__ck_bytes(__cookie_err)));
  __store(out_len, "u64", __cookie_err.length);
  return 0;
}
function __cookie_parse(ptr, len) {
  __cookie_err = "";
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0) {
    __cookie_err = "cookie: null bytes with nonzero length";
    return 0;
  }
  try {
    const c = __ck_parse_set_cookie(__ck_str(ptr, len));
    if (c === null) {
      __cookie_err = "cookie: invalid Set-Cookie value";
      return 0;
    }
    return __ck_register(c);
  } catch (e) {
    __cookie_err = "cookie: invalid Set-Cookie value";
    return 0;
  }
}
function __cookie_new(nptr, nlen, vptr, vlen) {
  __cookie_err = "";
  nlen = Math.trunc(nlen); vlen = Math.trunc(vlen);
  if ((nlen > 0 && Math.trunc(nptr) === 0) ||
      (vlen > 0 && Math.trunc(vptr) === 0)) return 0;
  try {
    const name = __ck_str(nptr, nlen);
    const value = __ck_str(vptr, vlen);
    if (!__ck_valid_name(name)) {
      __cookie_err = "cookie: invalid cookie name";
      return 0;
    }
    if (!__ck_valid_value(value)) {
      __cookie_err = "cookie: invalid cookie value";
      return 0;
    }
    return __ck_register(__ck_new_cookie(name, value));
  } catch (e) { return 0; }
}
function __cookie_get_str(which, h, out_ptr, out_len) {
  const c = __cookies.get(Math.trunc(h));
  if (c === undefined) return 2;
  let v;
  if (which === 0) v = c.name;
  else if (which === 1) v = c.value;
  else if (which === 2) v = c.domain;
  else if (which === 3) v = c.path;
  else if (which === 4) v = __ck_serialize(c, false);
  else v = __ck_serialize(c, true);
  return __ck_out_string(out_ptr, out_len, v);
}
function __cookie_get_expiry(which, h, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "i64", 0);
  const c = __cookies.get(Math.trunc(h));
  if (c === undefined) return 2;
  const v = which === 0 ? c.expires : c.max_age;
  if (v === null) return 3;
  __store(out, "i64", v);
  return 0;
}
function __cookie_flags(h, o1, o2, o3) {
  if (Math.trunc(o1) === 0 || Math.trunc(o2) === 0 ||
      Math.trunc(o3) === 0) return 1;
  const c = __cookies.get(Math.trunc(h));
  if (c === undefined) return 2;
  __store(o1, "i32", c.secure ? 1 : 0);
  __store(o2, "i32", c.http_only ? 1 : 0);
  __store(o3, "i32", c.partitioned ? 1 : 0);
  return 0;
}
function __cookie_get_flag(which, h, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "i32", 0);
  const c = __cookies.get(Math.trunc(h));
  if (c === undefined) return 2;
  __store(out, "i32",
    which === 0 ? c.same_site : (c.host_only ? 1 : 0));
  return 0;
}
function __cookie_set_domain(h, ptr, len) {
  const c = __cookies.get(Math.trunc(h));
  if (c === undefined) return 2;
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0) return 1;
  try {
    const d = __ck_normalize_domain(__ck_str(ptr, len));
    if (d === null) return 1;
    c.domain = d;
    c.host_only = false;
    return 0;
  } catch (e) { return 1; }
}
function __cookie_set_path(h, ptr, len) {
  const c = __cookies.get(Math.trunc(h));
  if (c === undefined) return 2;
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0) return 1;
  try {
    const raw = __ck_str(ptr, len);
    let bad = false;
    for (let i = 0; i < raw.length; i++)
      if (__ck_is_ctl(raw[i])) bad = true;
    if (len === 0 || raw[0] !== "/" || bad) return 1;
    c.path = raw;
    return 0;
  } catch (e) { return 1; }
}
function __cookie_set_num(which, h, v) {
  const c = __cookies.get(Math.trunc(h));
  if (c === undefined) return 2;
  if (which === 0) c.expires = Math.trunc(v);
  else if (which === 1) c.max_age = Math.trunc(v);
  else if (which === 2) { c.expires = null; c.max_age = null; }
  else if (which === 3) c.secure = Math.trunc(v) !== 0;
  else if (which === 4) c.http_only = Math.trunc(v) !== 0;
  else if (which === 5) c.partitioned = Math.trunc(v) !== 0;
  else {
    const mode = Math.trunc(v) >>> 0;
    if (mode > 3) return 1;
    c.same_site = mode;
  }
  return 0;
}
function __cookie_is_expired(h, now, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "i32", 0);
  const c = __cookies.get(Math.trunc(h));
  if (c === undefined) return 2;
  if (c.expires !== null && c.expires <= Math.trunc(now))
    __store(out, "i32", 1);
  return 0;
}
function __cookie_match(which, aptr, alen, bptr, blen, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "i32", 0);
  alen = Math.trunc(alen); blen = Math.trunc(blen);
  if ((alen > 0 && Math.trunc(aptr) === 0) ||
      (blen > 0 && Math.trunc(bptr) === 0)) return 1;
  try {
    const a = __ck_str(aptr, alen);
    const b = __ck_str(bptr, blen);
    let flag;
    if (which === 0) {
      const d = a.length > 0 && a[0] === "." ? a.slice(1) : a;
      flag = __ck_domain_match(d, b);
    } else flag = __ck_path_match(a, b);
    __store(out, "i32", flag ? 1 : 0);
    return 0;
  } catch (e) { return 1; }
}
function __cookie_header_count(ptr, len, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0) return 1;
  try {
    const raw = __ck_str(ptr, len);
    const segs = raw.split(";");
    let count = 0;
    for (let k = 0; k < segs.length; k++) {
      const seg = __ck_trim(segs[k]);
      if (seg !== "") {
        if (__ck_parse_pair(seg) === null) return 1;
        count++;
      }
    }
    __store(out, "u64", count);
    return 0;
  } catch (e) { return 1; }
}
function __cookie_header_at(ptr, len, index) {
  __cookie_err = "";
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0) return 0;
  try {
    const raw = __ck_str(ptr, len);
    const want = Math.trunc(index);
    const segs = raw.split(";");
    let idx = 0;
    for (let k = 0; k < segs.length; k++) {
      const seg = __ck_trim(segs[k]);
      if (seg !== "") {
        if (idx === want) {
          const c = __ck_parse_pair(seg);
          if (c !== null) return __ck_register(c);
          __cookie_err = "cookie: invalid Cookie header pair";
          return 0;
        }
        idx++;
      }
    }
    return 0;
  } catch (e) { return 0; }
}
function __ck_valid_domain(s) {
  if (s.length === 0) return false;
  for (let i = 0; i < s.length; i++) {
    const n = s.charCodeAt(i);
    const alnum = (n >= 48 && n <= 57) || (n >= 65 && n <= 90) ||
      (n >= 97 && n <= 122);
    if (!alnum && s[i] !== "-" && s[i] !== "." && s[i] !== "_")
      return false;
  }
  return true;
}
function __ck_default_path(uri_path) {
  const n = uri_path.length;
  if (n === 0 || uri_path[0] !== "/") return "/";
  let last = -1;
  for (let i = 0; i < n; i++) if (uri_path[i] === "/") last = i;
  return last <= 0 ? "/" : uri_path.slice(0, last);
}
function __ck_split_url(url) {
  const scheme_end = url.indexOf("://");
  if (scheme_end < 0) return null;
  const scheme = url.slice(0, scheme_end);
  let bad_scheme = scheme === "";
  for (let i = 0; i < scheme.length; i++)
    if (__ck_is_ctl(scheme[i]) || scheme[i] === " " || scheme[i] === "/")
      bad_scheme = true;
  if (bad_scheme) return null;
  const rest = url.slice(scheme_end + 3);
  let auth_end = rest.length;
  for (let i = 0; i < rest.length; i++)
    if ((rest[i] === "/" || rest[i] === "?" || rest[i] === "#") &&
        i < auth_end) auth_end = i;
  let authority = rest.slice(0, auth_end);
  const tail = rest.slice(auth_end);
  let last_at = -1;
  for (let i = 0; i < authority.length; i++)
    if (authority[i] === "@") last_at = i;
  if (last_at >= 0) authority = authority.slice(last_at + 1);
  let host = null;
  if (authority.length > 0 && authority[0] === "[") {
    const close = authority.indexOf("]");
    if (close >= 0) host = authority.slice(1, close);
  } else {
    const colon = authority.indexOf(":");
    host = colon >= 0 ? authority.slice(0, colon) : authority;
  }
  if (host === null || host === "") return null;
  let path = "";
  if (tail.length > 0 && tail[0] === "/") {
    let path_end = tail.length;
    for (let i = 0; i < tail.length; i++)
      if ((tail[i] === "?" || tail[i] === "#") && i < path_end)
        path_end = i;
    path = tail.slice(0, path_end);
  }
  return { scheme: scheme, host: host, path: path };
}
function __ck_ends_with_fold(s, suffix) {
  return s.length >= suffix.length &&
    __ck_eq_fold(s.slice(s.length - suffix.length), suffix);
}
function __ck_origin_trustworthy(scheme, host) {
  return __ck_eq_fold(scheme, "https") || __ck_eq_fold(scheme, "wss") ||
    __ck_eq_fold(host, "localhost") ||
    __ck_ends_with_fold(host, ".localhost") ||
    host === "127.0.0.1" || host === "::1";
}
function __ck_copy_cookie(c) {
  return { name: c.name, value: c.value, domain: c.domain, path: c.path,
    expires: c.expires, max_age: c.max_age, secure: c.secure,
    http_only: c.http_only, partitioned: c.partitioned,
    same_site: c.same_site, host_only: c.host_only };
}
function __ck_jar_find_entry(jar, name, domain, path) {
  for (let i = 0; i < jar.entries.length; i++) {
    const e = jar.entries[i];
    if (e.cookie.name === name && e.cookie.domain === domain &&
        e.cookie.path === path) return e;
  }
  return null;
}
function __ck_jar_insert(jar, c) {
  const domain = c.domain === null ? "" : c.domain;
  const path = c.path === null ? "" : c.path;
  const old = __ck_jar_find_entry(jar, c.name, domain, path);
  if (old !== null) {
    old.cookie = c;
    return 1;
  }
  jar.entries.push({ cookie: c, seq: jar.next_seq++ });
  return 0;
}
function __ck_jar_evict_expired(jar, now) {
  const before = jar.entries.length;
  jar.entries = jar.entries.filter(function (e) {
    return e.cookie.expires === null || e.cookie.expires > now;
  });
  return before - jar.entries.length;
}
function __ck_jar_store_parsed(jar, url, parsed, now) {
  if (jar.policy === 1) return 4;
  const host_lower = __ck_fold(url.host);
  let domain = null, host_only = true;
  if (parsed.domain !== null && jar.policy !== 2) {
    if (!__ck_domain_match(parsed.domain, host_lower)) return 4;
    domain = parsed.domain;
    host_only = false;
  } else {
    domain = host_lower;
    host_only = true;
  }
  if (parsed.secure &&
      !__ck_origin_trustworthy(url.scheme, host_lower)) return 4;
  const path = parsed.path !== null ? parsed.path
                                    : __ck_default_path(url.path);
  let expires;
  if (parsed.max_age !== null) {
    if (parsed.max_age <= 0) expires = now;
    else {
      const sum = now + parsed.max_age;
      expires = sum < now ? 9223372036854775807 : sum;
    }
  } else expires = parsed.expires;
  const entry = __ck_copy_cookie(parsed);
  entry.domain = domain;
  entry.host_only = host_only;
  entry.path = path;
  entry.expires = expires;
  entry.max_age = null;
  if (expires !== null && expires <= now) {
    const old = __ck_jar_find_entry(jar, entry.name, domain, path);
    if (old !== null) {
      jar.entries = jar.entries.filter(function (e) { return e !== old; });
      return 2;
    }
    return 3;
  }
  return __ck_jar_insert(jar, entry);
}
function __ck_jar_header_value(jar, url, now) {
  __ck_jar_evict_expired(jar, now);
  const matches = jar.entries.filter(function (e) {
    const c = e.cookie;
    const domain = c.domain === null ? "" : c.domain;
    const path = c.path === null ? "" : c.path;
    return (c.host_only ? __ck_eq_fold(domain, url.host)
                        : __ck_domain_match(domain, url.host)) &&
      __ck_path_match(path, url.path) &&
      (!c.secure || __ck_origin_trustworthy(url.scheme, url.host));
  });
  if (matches.length === 0) return null;
  matches.sort(function (a, b) {
    const pa = a.cookie.path === null ? 0 : a.cookie.path.length;
    const pb = b.cookie.path === null ? 0 : b.cookie.path.length;
    if (pa !== pb) return pb - pa;
    return a.seq - b.seq;
  });
  return matches.map(function (e) {
    return __ck_serialize(e.cookie, true);
  }).join("; ");
}
function __ck_bool_word(b) { return b ? "TRUE" : "FALSE"; }
function __ck_jar_save_text(jar) {
  let out = "# Netscape HTTP Cookie File\n" +
    "# Written by sa_std (sa_cookie_jar_save). " +
    "HttpOnly cookies carry the #HttpOnly_ prefix.\n\n";
  for (let i = 0; i < jar.entries.length; i++) {
    const c = jar.entries[i].cookie;
    if (c.http_only) out += "#HttpOnly_";
    if (!c.host_only) out += ".";
    out += (c.domain === null ? "" : c.domain) + "\t" +
      __ck_bool_word(!c.host_only) + "\t" +
      (c.path === null ? "" : c.path) + "\t" +
      __ck_bool_word(c.secure) + "\t" +
      (c.expires === null ? "0"
                          : BigInt(Math.trunc(c.expires)).toString()) +
      "\t" + c.name + "\t" + c.value + "\n";
  }
  return out;
}
function __ck_parse_bool_word(s) {
  if (s === "TRUE") return true;
  if (s === "FALSE") return false;
  return null;
}
function __ck_parse_i64_strict(s) {
  const n = s.length;
  if (n === 0) return null;
  let neg = false, start = 0;
  if (s[0] === "-") { neg = true; start = 1; }
  else if (s[0] === "+") start = 1;
  if (start >= n) return null;
  let v = 0n;
  for (let i = start; i < n; i++) {
    if (s[i] < "0" || s[i] > "9") return null;
    v = v * 10n + BigInt(s.charCodeAt(i) - 48);
  }
  if (neg) {
    if (v > (1n << 63n)) return null;
    return Number(-v);
  }
  if (v > 9223372036854775807n) return null;
  return Number(v);
}
function __ck_parse_netscape(data) {
  const pending = [];
  const lines = data.split("\n");
  for (let li = 0; li < lines.length; li++) {
    const line_no = li + 1;
    let line = lines[li];
    if (line.length > 0 && line[line.length - 1] === "\r")
      line = line.slice(0, line.length - 1);
    if (line === "") continue;
    let http_only = false, skip = false;
    if (line.length >= 10 && line.slice(0, 10) === "#HttpOnly_") {
      http_only = true;
      line = line.slice(10);
    } else if (line[0] === "#") skip = true;
    if (skip) continue;
    const fields = line.split("\t");
    const nf = fields.length;
    if (nf > 7)
      return { error: "cookie: netscape line " + line_no +
                      " has too many fields" };
    if (nf !== 7)
      return { error: "cookie: netscape line " + line_no + " has " + nf +
                      " fields, want 7" };
    const flag_all = __ck_parse_bool_word(fields[1]);
    const secure = __ck_parse_bool_word(fields[3]);
    const expires_raw = __ck_parse_i64_strict(fields[4]);
    if (flag_all === null)
      return { error: "cookie: netscape line " + line_no +
                      " has a bad domain flag" };
    if (secure === null)
      return { error: "cookie: netscape line " + line_no +
                      " has a bad secure flag" };
    if (expires_raw === null)
      return { error: "cookie: netscape line " + line_no +
                      " has a bad expiry" };
    let domain = fields[0];
    if (domain.length > 0 && domain[0] === ".") domain = domain.slice(1);
    if (!__ck_valid_domain(domain))
      return { error: "cookie: netscape line " + line_no +
                      " has a bad domain" };
    if (!__ck_valid_name(fields[5]))
      return { error: "cookie: netscape line " + line_no +
                      " has a bad name" };
    if (!__ck_valid_value(fields[6]))
      return { error: "cookie: netscape line " + line_no +
                      " has a bad value" };
    if (fields[2].length === 0 || fields[2][0] !== "/")
      return { error: "cookie: netscape line " + line_no +
                      " has a bad path" };
    const entry = __ck_new_cookie(fields[5], fields[6]);
    entry.domain = __ck_fold(domain);
    entry.host_only = !flag_all;
    entry.path = fields[2];
    entry.expires = expires_raw === 0 ? null : expires_raw;
    entry.secure = secure;
    entry.http_only = http_only;
    pending.push(entry);
  }
  return { entries: pending };
}
function __ck_jar_store_at(h, url_ptr, url_len, sc_ptr, sc_len, now, out) {
  if (out !== null && Math.trunc(out) === 0) return 1;
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 2;
  url_len = Math.trunc(url_len);
  sc_len = Math.trunc(sc_len);
  if ((url_len > 0 && Math.trunc(url_ptr) === 0) ||
      (sc_len > 0 && Math.trunc(sc_ptr) === 0)) return 1;
  if (url_len < 0 || sc_len < 0) return 1;
  try {
    const url = __ck_split_url(__ck_str(url_ptr, url_len));
    if (url === null) return 1;
    const parsed = __ck_parse_set_cookie(__ck_str(sc_ptr, sc_len));
    if (parsed === null) return 1;
    const result = __ck_jar_store_parsed(jar, url, parsed, Math.trunc(now));
    if (out !== null) __store(out, "i32", result);
    return 0;
  } catch (e) { return 1; }
}
function __ck_jar_header_at(h, url_ptr, url_len, now, out_ptr, out_len) {
  if (Math.trunc(out_ptr) === 0 || Math.trunc(out_len) === 0) return 1;
  __store(out_ptr, "u64", 0);
  __store(out_len, "u64", 0);
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 2;
  url_len = Math.trunc(url_len);
  if (url_len > 0 && Math.trunc(url_ptr) === 0) return 1;
  if (url_len < 0) return 1;
  try {
    const url = __ck_split_url(__ck_str(url_ptr, url_len));
    if (url === null) return 1;
    const header = __ck_jar_header_value(jar, url, Math.trunc(now));
    if (header === null) return 3;
    return __ck_out_string(out_ptr, out_len, header);
  } catch (e) { return 1; }
}
function __cookie_jar_new() {
  const h = __fs_next++;
  __cookie_jars.set(h, { policy: 0, entries: [], next_seq: 1 });
  return h;
}
function __cookie_jar_set_policy(h, policy) {
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 2;
  policy = Math.trunc(policy) >>> 0;
  if (policy > 2) return 1;
  jar.policy = policy;
  return 0;
}
function __cookie_jar_policy(h, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "i32", 0);
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 2;
  __store(out, "i32", jar.policy);
  return 0;
}
function __cookie_jar_count(h, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 2;
  __store(out, "u64", jar.entries.length);
  return 0;
}
function __cookie_jar_at(h, index) {
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 0;
  index = Math.trunc(index);
  if (index < 0 || index >= jar.entries.length) return 0;
  const copy = __ck_copy_cookie(jar.entries[index].cookie);
  copy.max_age = null;
  return __ck_register(copy);
}
function __cookie_jar_clear(h) {
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 2;
  jar.entries = [];
  return 0;
}
function __cookie_jar_evict(h, now, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 2;
  __store(out, "u64", __ck_jar_evict_expired(jar, Math.trunc(now)));
  return 0;
}
function __cookie_jar_save(h, ptr, len) {
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 2;
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0) return 1;
  if (len === 0) return 1;
  try {
    if (len < 0) return 6;
    const fs = __node_fs();
    if (!fs) return 6;
    fs.writeFileSync(__ck_str(ptr, len), __ck_jar_save_text(jar), "latin1");
    return 0;
  } catch (e) { return 6; }
}
function __cookie_jar_load(h, ptr, len, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(out, "u64", 0);
  const jar = __cookie_jars.get(Math.trunc(h));
  if (jar === undefined) return 2;
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0) return 1;
  if (len === 0) return 1;
  try {
    if (len < 0) return 6;
    const fs = __node_fs();
    if (!fs) return 6;
    const data = fs.readFileSync(__ck_str(ptr, len));
    if (data.length > 16 * 1024 * 1024) return 6;
    const parsed = __ck_parse_netscape(data.toString("latin1"));
    if (parsed.error !== undefined) {
      __cookie_err = parsed.error;
      return 1;
    }
    for (let i = 0; i < parsed.entries.length; i++)
      __ck_jar_insert(jar, parsed.entries[i]);
    __store(out, "u64", parsed.entries.length);
    return 0;
  } catch (e) { return 6; }
}
function __cookie_jar_request_header(h, url_ptr, url_len, out_ptr, out_len) {
  return __ck_jar_header_at(h, url_ptr, url_len,
    Math.trunc(Date.now() / 1000), out_ptr, out_len);
}
function __cookie_jar_store_response(h, url_ptr, url_len, sc_ptr, sc_len) {
  return __ck_jar_store_at(h, url_ptr, url_len, sc_ptr, sc_len,
    Math.trunc(Date.now() / 1000), null);
}
const __mp_parsed = new Map();
const __mp_builders = new Map();
const __mp_buffers = new Map();
let __mp_bnd_counter = 0;
function __mp_trim_t(s) {
  let lo = 0, hi = s.length;
  while (lo < hi && (s[lo] === " " || s[lo] === "\t")) lo++;
  while (hi > lo && (s[hi - 1] === " " || s[hi - 1] === "\t")) hi--;
  return s.slice(lo, hi);
}
function __mp_header_value(headers, name) {
  const lines = headers.split("\n");
  for (let i = 0; i < lines.length; i++) {
    let line = lines[i];
    if (line.length > 0 && line[line.length - 1] === "\r")
      line = line.slice(0, line.length - 1);
    const ci = line.indexOf(":");
    if (ci < 0) continue;
    const hn = __mp_trim_t(line.slice(0, ci));
    if (hn.toLowerCase() === name.toLowerCase())
      return __mp_trim_t(line.slice(ci + 1));
  }
  return null;
}
function __mp_disposition_param(disp, param) {
  const n = disp.length, plen = param.length;
  let start = 0;
  while (start + plen <= n) {
    const i = disp.indexOf(param, start);
    if (i < 0) return null;
    if (i > 0 && disp[i - 1] !== ";" && disp[i - 1] !== " " &&
        disp[i - 1] !== "\t") { start = i + plen; continue; }
    let j = i + plen;
    while (j < n && (disp[j] === " " || disp[j] === "\t")) j++;
    if (j >= n || disp[j] !== "=") { start = i + plen; continue; }
    j++;
    while (j < n && (disp[j] === " " || disp[j] === "\t")) j++;
    if (j < n && disp[j] === "\"") {
      let k = j + 1;
      while (k < n && disp[k] !== "\"") k++;
      if (k >= n) return null;
      return disp.slice(j + 1, k);
    }
    let k = j;
    while (k < n && disp[k] !== ";" && disp[k] !== " " && disp[k] !== "\t") k++;
    return disp.slice(j, k);
  }
  return null;
}
function __mp_extract_boundary(ct) {
  const i = ct.indexOf("boundary=");
  if (i < 0) {
    if (ct.indexOf("/") >= 0 || ct.indexOf(";") >= 0) return null;
    let lo = 0, hi = ct.length;
    const isTrim = function (c) {
      return c === " " || c === "\t" || c === "\r" || c === "\n";
    };
    while (lo < hi && isTrim(ct[lo])) lo++;
    while (hi > lo && isTrim(ct[hi - 1])) hi--;
    const t = ct.slice(lo, hi);
    return t.length > 0 ? t : null;
  }
  const rest = __mp_trim_t(ct.slice(i + 9));
  if (rest.length > 0 && rest[0] === "\"") {
    const j = rest.indexOf("\"", 1);
    if (j < 0) return null;
    return rest.slice(1, j);
  }
  let k = 0;
  while (k < rest.length && "; \t\r\n".indexOf(rest[k]) < 0) k++;
  return rest.slice(0, k);
}
function __mp_parse_body(body, boundary) {
  const delim = "--" + boundary;
  const n = body.length;
  const first = body.indexOf(delim);
  if (first < 0) throw new Error("mp_invalid");
  let cursor = first + delim.length;
  const parts = [];
  while (true) {
    if (cursor + 2 <= n && body.slice(cursor, cursor + 2) === "--") break;
    if (cursor + 2 > n || body.slice(cursor, cursor + 2) !== "\r\n")
      throw new Error("mp_invalid");
    cursor += 2;
    const hend = body.indexOf("\r\n\r\n", cursor);
    if (hend < 0) throw new Error("mp_invalid");
    const headers = body.slice(cursor, hend);
    const cstart = hend + 4;
    const ndelim = body.indexOf(delim, cstart);
    if (ndelim < 0) throw new Error("mp_invalid");
    const cend = (ndelim >= cstart + 2 &&
      body.slice(ndelim - 2, ndelim) === "\r\n") ? ndelim - 2 : ndelim;
    const disp = __mp_header_value(headers, "content-disposition");
    if (disp === null) throw new Error("mp_invalid");
    const name = __mp_disposition_param(disp, "name");
    if (name === null) throw new Error("mp_invalid");
    parts.push({
      name: name,
      filename: __mp_disposition_param(disp, "filename"),
      ct: __mp_header_value(headers, "content-type"),
      headers: headers,
      body: body.slice(cstart, cend)
    });
    cursor = ndelim + delim.length;
  }
  return parts;
}
function __mp_escape_quoted(v) {
  let out = "";
  for (let i = 0; i < v.length; i++) {
    const c = v[i];
    if (c === "\"" || c === "\\") out += "\\";
    if (c !== "\r" && c !== "\n") out += c;
  }
  return out;
}
function __mp_write_out(value, out, cap, lenPtr) {
  __store(lenPtr, "u64", value.length);
  if (Math.trunc(cap) < value.length) return 9;
  if (value.length > 0 && Math.trunc(out) !== 0)
    __mem.set(__ck_bytes(value), Math.trunc(out));
  return 0;
}
function __mp_parse(bodyPtr, bodyLen, ctPtr, ctLen, out) {
  const body = __ck_str(bodyPtr, bodyLen);
  const ct = __ck_str(ctPtr, ctLen);
  __store(out, "u64", 0);
  const boundary = __mp_extract_boundary(ct);
  if (boundary === null || boundary.length === 0 || boundary.length > 200)
    return 1;
  let parts;
  try { parts = __mp_parse_body(body, boundary); }
  catch (e) { return 1; }
  const h = __fs_next++;
  __mp_parsed.set(h, parts);
  __store(out, "u64", h);
  return 0;
}
function __mp_part(h, idx) {
  const parts = __mp_parsed.get(Math.trunc(h));
  idx = Math.trunc(idx);
  if (!parts || idx < 0 || idx >= parts.length) return null;
  return parts[idx];
}
function __mp_part_field(kind, h, idx, out, cap, lenPtr) {
  const p = __mp_part(h, idx);
  if (p === null) return 3;
  if (kind === 0) return __mp_write_out(p.name, out, cap, lenPtr);
  const v = kind === 1 ? p.filename : p.ct;
  if (v === null) { __store(lenPtr, "u64", 0); return 100; }
  return __mp_write_out(v, out, cap, lenPtr);
}
function __mp_part_header(h, idx, namePtr, nameLen, out, cap, lenPtr) {
  const p = __mp_part(h, idx);
  if (p === null) return 3;
  const v = __mp_header_value(p.headers, __ck_str(namePtr, nameLen));
  if (v === null) return 3;
  return __mp_write_out(v, out, cap, lenPtr);
}
function __mp_part_body(h, idx, outPtr, outLen) {
  const p = __mp_part(h, idx);
  if (p === null) return 3;
  __store(outPtr, "u64", __intern(__ck_bytes(p.body)));
  __store(outLen, "u64", p.body.length);
  return 0;
}
function __mp_builder_new(out) {
  const pid = (typeof process !== "undefined" && process.pid)
    ? process.pid : 0;
  const boundary = "----sa-std-multipart-" + pid + "-" +
    (__mp_bnd_counter++);
  const h = __fs_next++;
  __mp_builders.set(h, { boundary: boundary, body: "", finished: false });
  __store(out, "u64", h);
  return 0;
}
function __mp_builder_add_field(h, namePtr, nameLen, valPtr, valLen) {
  const b = __mp_builders.get(Math.trunc(h));
  if (!b) return 2;
  if (b.finished) return 1;
  b.body += "--" + b.boundary +
    "\r\nContent-Disposition: form-data; name=\"" +
    __mp_escape_quoted(__ck_str(namePtr, nameLen)) + "\"\r\n\r\n" +
    __ck_str(valPtr, valLen) + "\r\n";
  return 0;
}
function __mp_builder_add_file(h, namePtr, nameLen, filePtr, fileLen,
    ctPtr, ctLen, dataPtr, dataLen) {
  const b = __mp_builders.get(Math.trunc(h));
  if (!b) return 2;
  if (b.finished) return 1;
  b.body += "--" + b.boundary +
    "\r\nContent-Disposition: form-data; name=\"" +
    __mp_escape_quoted(__ck_str(namePtr, nameLen)) + "\"; filename=\"" +
    __mp_escape_quoted(__ck_str(filePtr, fileLen)) +
    "\"\r\nContent-Type: " + __ck_str(ctPtr, ctLen) + "\r\n\r\n" +
    __ck_str(dataPtr, dataLen) + "\r\n";
  return 0;
}
function __mp_builder_boundary(kind, h, out, cap, lenPtr) {
  const b = __mp_builders.get(Math.trunc(h));
  if (!b) return 2;
  const v = kind === 0 ? b.boundary
    : "multipart/form-data; boundary=" + b.boundary;
  return __mp_write_out(v, out, cap, lenPtr);
}
function __mp_builder_finish(h, out) {
  __store(out, "u64", 0);
  const b = __mp_builders.get(Math.trunc(h));
  if (!b) return 2;
  if (b.finished) return 1;
  b.finished = true;
  const bh = __fs_next++;
  __mp_buffers.set(bh, b.body + "--" + b.boundary + "--\r\n");
  __store(out, "u64", bh);
  return 0;
}
let __zlib = undefined;
function __node_zlib() {
  if (__zlib !== undefined) return __zlib;
  __zlib = null;
  try {
    if (typeof process !== "undefined" && process.getBuiltinModule)
      __zlib = process.getBuiltinModule("node:zlib");
    else if (typeof require !== "undefined") __zlib = require("node:zlib");
  } catch (e) { __zlib = null; }
  return __zlib;
}
const __comp_buffers = new Map();
function __comp_supported(out) {
  __store(Math.trunc(out), "u32", 1);
  return 0;
}
function __comp_encode(fmt, ptr, len, out) {
  fmt = Math.trunc(fmt);
  if (fmt === 4) return 8;
  if (fmt < 1 || fmt > 3) return 1;
  const data = __bytes(ptr, len);
  const zlib = __node_zlib();
  if (!zlib)
    throw new Error("sa-js: sa_std_compress_encode needs node zlib");
  let enc;
  try {
    enc = fmt === 1 ? zlib.gzipSync(data)
      : fmt === 2 ? zlib.deflateSync(data)
      : zlib.deflateRawSync(data);
  } catch (e) { return 1; }
  const h = __fs_next++;
  __comp_buffers.set(h, new Uint8Array(enc));
  __store(Math.trunc(out), "u64", h);
  return 0;
}
function __comp_decode(fmt, ptr, len, out) {
  fmt = Math.trunc(fmt);
  if (fmt === 4) return 8;
  if (fmt < 1 || fmt > 3) return 1;
  const data = __bytes(ptr, len);
  const zlib = __node_zlib();
  if (!zlib)
    throw new Error("sa-js: sa_std_compress_decode needs node zlib");
  let dec;
  try {
    dec = fmt === 1 ? zlib.gunzipSync(data)
      : fmt === 2 ? zlib.inflateSync(data)
      : zlib.inflateRawSync(data);
  } catch (e) { return 1; }
  const h = __fs_next++;
  __comp_buffers.set(h, new Uint8Array(dec));
  __store(Math.trunc(out), "u64", h);
  return 0;
}
let __crypto = undefined;
function __node_crypto() {
  if (__crypto !== undefined) return __crypto;
  __crypto = null;
  try {
    if (typeof process !== "undefined" && process.getBuiltinModule)
      __crypto = process.getBuiltinModule("node:crypto");
    else if (typeof require !== "undefined") __crypto = require("node:crypto");
  } catch (e) { __crypto = null; }
  return __crypto;
}
function __crypto_bytes(ptr, len) {
  len = Math.trunc(len);
  if (len <= 0) return new Uint8Array(0);
  if (Math.trunc(ptr) === 0) throw new Error("sa-js: null data pointer");
  return __bytes(ptr, len);
}
function __crypto_write(ptr, bytes) {
  __mem.set(bytes, Math.trunc(ptr));
}
function __digest(algo, ptr, len, out) {
  len = Math.trunc(len);
  if (Math.trunc(out) === 0) return 1;
  if (len > 0 && Math.trunc(ptr) === 0) return 1;
  const crypto = __node_crypto();
  if (!crypto) throw new Error("sa-js: sa_" + algo + " needs node crypto");
  try {
    const d = crypto.createHash(algo).update(__crypto_bytes(ptr, len)).digest();
    __crypto_write(out, d);
    return 0;
  } catch (e) { return 1; }
}
function __hmac(algo, kptr, klen, mptr, mlen, out) {
  klen = Math.trunc(klen); mlen = Math.trunc(mlen);
  if (Math.trunc(out) === 0) return 1;
  if ((klen > 0 && Math.trunc(kptr) === 0)
      || (mlen > 0 && Math.trunc(mptr) === 0)) return 1;
  const crypto = __node_crypto();
  if (!crypto) throw new Error("sa-js: sa_hmac_" + algo + " needs node crypto");
  try {
    const d = crypto.createHmac(algo, __crypto_bytes(kptr, klen))
      .update(__crypto_bytes(mptr, mlen)).digest();
    __crypto_write(out, d);
    return 0;
  } catch (e) { return 1; }
}
function __hmac_hex(algo, need, kptr, klen, mptr, mlen, out, cap, outlen) {
  klen = Math.trunc(klen); mlen = Math.trunc(mlen); cap = Math.trunc(cap);
  if (Math.trunc(outlen) === 0) return 1;
  __store(Math.trunc(outlen), "u64", need);
  if (cap < need) return 9;
  if ((klen > 0 && Math.trunc(kptr) === 0)
      || (mlen > 0 && Math.trunc(mptr) === 0)
      || Math.trunc(out) === 0) return 1;
  const crypto = __node_crypto();
  if (!crypto)
    throw new Error("sa-js: sa_hmac_" + algo + "_hex needs node crypto");
  try {
    const hex = crypto.createHmac(algo, __crypto_bytes(kptr, klen))
      .update(__crypto_bytes(mptr, mlen)).digest("hex");
    __crypto_write(out, __encoder.encode(hex));
    return 0;
  } catch (e) { return 1; }
}
function __pbkdf2(pptr, plen, sptr, slen, iterations, out, outlen) {
  plen = Math.trunc(plen); slen = Math.trunc(slen);
  iterations = Math.trunc(iterations); outlen = Math.trunc(outlen);
  if (iterations < 1 || outlen < 0) return 1;
  if (outlen > 0 && Math.trunc(out) === 0) return 1;
  if ((plen > 0 && Math.trunc(pptr) === 0)
      || (slen > 0 && Math.trunc(sptr) === 0)) return 1;
  const crypto = __node_crypto();
  if (!crypto) throw new Error("sa-js: sa_pbkdf2_hmac_sha256 needs node crypto");
  try {
    const pw = __crypto_bytes(pptr, plen);
    const salt = __crypto_bytes(sptr, slen);
    if (outlen > 0)
      __crypto_write(out,
        crypto.pbkdf2Sync(pw, salt, iterations, outlen, "sha256"));
    return 0;
  } catch (e) { return 1; }
}
function __hkdf(sptr, slen, iptr, ilen, fptr, flen, out, outlen) {
  slen = Math.trunc(slen); ilen = Math.trunc(ilen);
  flen = Math.trunc(flen); outlen = Math.trunc(outlen);
  if (outlen < 0 || outlen > 255 * 32) return 1;
  if (outlen > 0 && Math.trunc(out) === 0) return 1;
  if ((slen > 0 && Math.trunc(sptr) === 0)
      || (ilen > 0 && Math.trunc(iptr) === 0)
      || (flen > 0 && Math.trunc(fptr) === 0)) return 1;
  const crypto = __node_crypto();
  if (!crypto) throw new Error("sa-js: sa_hkdf_sha256 needs node crypto");
  try {
    const salt = __crypto_bytes(sptr, slen);
    const ikm = __crypto_bytes(iptr, ilen);
    const info = __crypto_bytes(fptr, flen);
    if (outlen > 0)
      __crypto_write(out, new Uint8Array(
        crypto.hkdfSync("sha256", ikm, salt, info, outlen)));
    return 0;
  } catch (e) { return 1; }
}
function __crypto_random(ptr, len) {
  len = Math.trunc(len);
  if (len === 0) return 0;
  if (Math.trunc(ptr) === 0) return 1;
  const crypto = __node_crypto();
  if (!crypto)
    throw new Error("sa-js: sa_crypto_random_bytes needs node crypto");
  try {
    __crypto_write(ptr, crypto.randomBytes(len));
    return 0;
  } catch (e) { return 6; }
}
function __timing_safe_equal(aptr, alen, bptr, blen, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(Math.trunc(out), "u32", 0);
  alen = Math.trunc(alen); blen = Math.trunc(blen);
  try {
    const a = __crypto_bytes(aptr, alen);
    const b = __crypto_bytes(bptr, blen);
    if (alen === blen && a.length === b.length) {
      let diff = 0;
      for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
      if (diff === 0) __store(Math.trunc(out), "u32", 1);
    }
    return 0;
  } catch (e) { return 1; }
}
const __b64url_tbl =
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
function __b64url_encode(ptr, len, out, cap, outlen) {
  len = Math.trunc(len);
  if (len < 0 || (len > 0 && Math.trunc(ptr) === 0)) return 1;
  if (Math.trunc(outlen) === 0) return 1;
  try {
    const data = __crypto_bytes(ptr, len);
    let enc = "";
    let i = 0;
    while (i + 3 <= data.length) {
      const b0 = data[i], b1 = data[i + 1], b2 = data[i + 2];
      enc += __b64url_tbl[b0 >> 2]
        + __b64url_tbl[((b0 & 3) << 4) | (b1 >> 4)]
        + __b64url_tbl[((b1 & 15) << 2) | (b2 >> 6)]
        + __b64url_tbl[b2 & 63];
      i += 3;
    }
    const rem = data.length - i;
    if (rem === 1) {
      const b0 = data[i];
      enc += __b64url_tbl[b0 >> 2] + __b64url_tbl[(b0 & 3) << 4];
    } else if (rem === 2) {
      const b0 = data[i], b1 = data[i + 1];
      enc += __b64url_tbl[b0 >> 2]
        + __b64url_tbl[((b0 & 3) << 4) | (b1 >> 4)]
        + __b64url_tbl[(b1 & 15) << 2];
    }
    const encb = __encoder.encode(enc);
    __store(Math.trunc(outlen), "u64", encb.length);
    if (encb.length > __u(Math.trunc(cap))) return 9;
    if (Math.trunc(out) === 0) return 1;
    __crypto_write(out, encb);
    return 0;
  } catch (e) { return 1; }
}
function __b64url_val(c) {
  if (c >= 65 && c <= 90) return c - 65;
  if (c >= 97 && c <= 122) return c - 71;
  if (c >= 48 && c <= 57) return c + 4;
  if (c === 45) return 62;
  if (c === 95) return 63;
  return -1;
}
function __b64url_decode(ptr, len, out, cap, outlen) {
  len = Math.trunc(len);
  if (len < 0 || (len > 0 && Math.trunc(ptr) === 0)) return 1;
  try {
    const raw = __crypto_bytes(ptr, len);
    let n = raw.length;
    while (n > 0 && raw[n - 1] === 61) n--;
    if (Math.trunc(outlen) === 0) return 1;
    if (n % 4 === 1) return 1;
    const need = Math.floor(n / 4) * 3 + (n % 4 === 2 ? 1 : n % 4 === 3 ? 2 : 0);
    __store(Math.trunc(outlen), "u64", need);
    if (need > __u(Math.trunc(cap))) return 9;
    if (Math.trunc(out) === 0) return 1;
    const dec = [];
    let bad = false;
    let i = 0;
    while (i < n && !bad) {
      const take = Math.min(4, n - i);
      const v = [];
      for (let j = 0; j < take; j++) v.push(__b64url_val(raw[i + j]));
      if (v.some((x) => x < 0)) bad = true;
      else if (take === 4) {
        dec.push((v[0] << 2) | (v[1] >> 4),
                 ((v[1] & 15) << 4) | (v[2] >> 2),
                 ((v[2] & 3) << 6) | v[3]);
      } else if (take === 3) {
        dec.push((v[0] << 2) | (v[1] >> 4), ((v[1] & 15) << 4) | (v[2] >> 2));
      } else if (take === 2) {
        dec.push((v[0] << 2) | (v[1] >> 4));
      }
      i += take;
    }
    __crypto_write(out, new Uint8Array(dec));
    return bad ? 1 : 0;
  } catch (e) { return 1; }
}
function __aes_gcm(encrypt, kptr, klen, nonce, aptr, alen, dptr, dlen, out, cap, outlen) {
  klen = Math.trunc(klen); alen = Math.trunc(alen);
  dlen = Math.trunc(dlen); cap = Math.trunc(cap);
  if ((klen > 0 && Math.trunc(kptr) === 0) || Math.trunc(nonce) === 0
      || alen < 0 || (alen > 0 && Math.trunc(aptr) === 0)
      || dlen < 0 || (dlen > 0 && Math.trunc(dptr) === 0)
      || Math.trunc(outlen) === 0) return 1;
  if (!encrypt && dlen < 16) return 1;
  const olen = encrypt ? dlen + 16 : dlen - 16;
  __store(Math.trunc(outlen), "u64", olen);
  if (olen > cap) return 9;
  if (Math.trunc(out) === 0) return 1;
  if (klen !== 16 && klen !== 32) return 1;
  const crypto = __node_crypto();
  if (!crypto)
    throw new Error("sa-js: sa_aes_gcm_" + (encrypt ? "encrypt" : "decrypt")
                    + " needs node crypto");
  try {
    const key = __crypto_bytes(kptr, klen);
    const iv = __crypto_bytes(nonce, 12);
    const aad = __crypto_bytes(aptr, alen);
    const data = __crypto_bytes(dptr, dlen);
    const algo = klen === 16 ? "aes-128-gcm" : "aes-256-gcm";
    if (encrypt) {
      const c = crypto.createCipheriv(algo, key, iv);
      if (alen > 0) c.setAAD(aad);
      const ct = Buffer.concat([c.update(data), c.final()]);
      __crypto_write(out, Buffer.concat([ct, c.getAuthTag()]));
      return 0;
    }
    const d = crypto.createDecipheriv(algo, key, iv);
    if (alen > 0) d.setAAD(aad);
    d.setAuthTag(data.subarray(dlen - 16));
    let pt;
    try {
      pt = Buffer.concat([d.update(data.subarray(0, dlen - 16)), d.final()]);
    } catch (e) { return 4; }
    __crypto_write(out, pt);
    return 0;
  } catch (e) { return 1; }
}
let __bcrypt_pi = null;
function __bcrypt_state() {
  if (__bcrypt_pi === null) {
    const hex = "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89452821e638d01377be5466cf34e90c6cc0ac29b7c97c50dd3f84d5b5b54709179216d5d98979fb1bd1310ba698dfb5ac2ffd72dbd01adfb7b8e1afed6a267e96ba7c9045f12c7f9924a19947b3916cf70801f2e2858efc16636920d871574e69a458fea3f4933d7e0d95748f728eb658718bcd5882154aee7b54a41dc25a59b59c30d5392af26013c5d1b023286085f0ca417918b8db38ef8e79dcb0603a180e6c9e0e8bb01e8a3ed71577c1bd314b2778af2fda55605c60e65525f3aa55ab945748986263e8144055ca396a2aab10b6b4cc5c341141e8cea15486af7c72e993b3ee1411636fbc2a2ba9c55d741831f6ce5c3e169b87931eafd6ba336c24cf5c7a325381289586773b8f48986b4bb9afc4bfe81b6628219361d809ccfb21a991487cac605dec8032ef845d5de98575b1dc262302eb651b8823893e81d396acc50f6d6ff383f442392e0b4482a484200469c8f04a9e1f9b5e21c66842f6e96c9a670c9c61abd388f06a51a0d2d8542f68960fa728ab5133a36eef0b6c137a3be4ba3bf0507efb2a98a1f1651d39af017666ca593e82430e888cee8619456f9fb47d84a5c33b8b5ebee06f75d885c12073401a449f56c16aa64ed3aa62363f77061bfedf72429b023d37d0d724d00a1248db0fead349f1c09b075372c980991b7b25d479d8f6e8def7e3fe501ab6794c3b976ce0bd04c006bac1a94fb6409f60c45e5c9ec2196a246368fb6faf3e6c53b51339b2eb3b52ec6f6dfc511f9b30952ccc814544af5ebd09bee3d004de334afd660f2807192e4bb3c0cba85745c8740fd20b5f39b9d3fbdb5579c0bd1a60320ad6a100c6402c7279679f25fefb1fa3cc8ea5e9f8db3222f83c7516dffd616b152f501ec8ad0552ab323db5fafd23876053317b483e00df829e5c57bbca6f8ca01a87562edf1769dbd542a8f6287effc3ac6732c68c4f5573695b27b0bbca58c8e1ffa35db8f011a010fa3d98fd2183b84afcb56c2dd1d35b9a53e479b6f84565d28e49bc4bfb9790e1ddf2daa4cb7e3362fb1341cee4c6e8ef20cada36774c01d07e9efe2bf11fb495dbda4dae909198eaad8e716b93d5a0d08ed1d0afc725e08e3c5b2f8e7594b78ff6e2fbf2122b648888b812900df01c4fad5ea0688fc31cd1cff191b3a8c1ad2f2f2218be0e1777ea752dfe8b021fa1e5a0cc0fb56f74e818acf3d6ce89e299b4a84fe0fd13e0b77cc43b81d2ada8d9165fa2668095770593cc7314211a1477e6ad206577b5fa86c75442f5fb9d35cfebcdaf0c7b3e89a0d6411bd3ae1e7e4900250e2d2071b35e226800bb57b8e0af2464369bf009b91e5563911d59dfa6aa78c14389d95a537f207d5ba202e5b9c5832603766295cfa911c819684e734a41b3472dca7b14a94a1b5100529a532915d60f573fbc9bc6e42b60a47681e6740008ba6fb5571be91ff296ec6b2a0dd915b6636521e7b9f9b6ff34052ec585566453b02d5da99f8fa108ba47996e85076a4b7a70e9b5b32944db75092ec4192623ad6ea6b049a7df7d9cee60b88fedb266ecaa8c71699a17ff5664526cc2b19ee1193602a575094c29a0591340e4183a3e3f54989a5b429d656b8fe4d699f73fd6a1d29c07efe830f54d2d38e6f0255dc14cdd20868470eb266382e9c6021ecc5e09686b3f3ebaefc93c9718146b6a70a1687f358452a0e286b79c5305aa5007373e07841c7fdeae5c8e7d44ec5716f2b8b03ada37f0500c0df01c1f040200b3ffae0cf51a3cb574b225837a58dc0921bdd19113f97ca92ff69432477322f547013ae5e58137c2dadcc8b576349af3dda7a94461460fd0030eecc8c73ea4751e41e238cd993bea0e2f3280bba1183eb3314e548b384f6db9086f420d03f60a04bf2cb8129024977c795679b072bcaf89afde9a771fd9930810b38bae12dccf3f2e5512721f2e6b7124501adde69f84cd877a5847187408da17bc9f9abce94b7d8cec7aec3adb851dfa63094366c464c3d2ef1c18473215d908dd433b3724c2ba1612a14d432a65c45150940002133ae4dd71dff89e10314e5581ac77d65f11199b043556f1d7a3c76b3c11183b5924a509f28fe6ed97f1fbfa9ebabf2c1e153c6e86e34570eae96fb1860e5e0a5a3e2ab3771fe71c4e3d06fa2965dcb999e71d0f803e89d65266c8252e4cc9789c10b36ac6150eba94e2ea78a5fc3c531e0a2df4f2f74ea7361d2b3d1939260f19c279605223a708f71312b6ebadfe6eeac31f66e3bc4595a67bc883b17f37d1018cff28c332ddefbe6c5aa56558218568ab9802eecea50fdb2f953b2aef7dad5b6e2f841521b62829076170ecdd4775619f151013cca830eb61bd960334fe1eaa0363cfb5735c904c70a239d59e9e0bcbaade14eecc86bc60622ca79cab5cabb2f3846e648b1eaf19bdf0caa02369b9655abb5040685a323c2ab4b3319ee9d5c021b8f79b540b19875fa09995f7997e623d7da8f837889a97e32d7711ed935f166812810e358829c7e61fd696dedfa17858ba9957f584a51b2272639b83c3ff1ac24696cdb30aeb532e30548fd948e46dbc312858ebf2ef34c6ffeafe28ed61ee7c3c735d4a14d9e864b7e342105d14203e13e045eee2b6a3aaabeadb6c4f15facb4fd0c742f442ef6abbb5654f3b1d41cd2105d81e799e86854dc7e44b476a3d816250cf62a1f25b8d2646fc8883a0c1c7b6a37f1524c369cb749247848a0b5692b285095bbf00ad19489d1462b17423820e0058428d2a0c55f5ea1dadf43e233f70613372f0928d937e41d65fecf16c223bdb7cde3759cbee74604085f2a7ce77326ea607808419f8509ee8efd85561d99735a969a7aac50c06c25a04abfc800bcadc9e447a2ec3453484fdd567050e1e9ec9db73dbd3105588cd675fda79e3674340c5c43465713e38d83d28f89ef16dff20153e21e78fb03d4ae6e39f2bdb83adf7e93d5a68948140f7f64c261c94692934411520f77602d4f7bcf46b2ed4a20068d40824713320f46a43b7d4b7500061af1e39f62e9724454614214f74bf8b88404d95fc1d96b591af70f4ddd366a02f45bfbc09ec03bd97857fac6dd031cb850496eb27b355fd3941da2547e6abca0a9a28507825530429f40a2c86dae9b66dfb68dc1462d7486900680ec0a427a18dee4f3ffea2e887ad8cb58ce0067af4d6b6aace1e7cd3375fecce78a399406b2a4220fe9e35d9f385b9ee39d7ab3b124e8b1dc9faf74b6d185626a36631eae397b23a6efa74dd5b43326841e7f7ca7820fbfb0af54ed8feb397454056acba48952755533a3a20838d87fe6ba9b7d096954b55a867bca1159a58cca9296399e1db33a62a4a563f3125f95ef47e1c9029317cfdf8e80204272f7080bb155c05282ce395c11548e4c66d2248c1133fc70f86dc07f9c9ee41041f0f404779a45d886e17325f51ebd59bc0d1f2bcc18f41113564257b7834602a9c60dff8e8a31f636c1b0e12b4c202e1329eaf664fd1cad181156b2395e0333e92e13b240b62eebeb92285b2a20ee6ba0d99de720c8c2da2f728d012784595b794fd647d0862e7ccf5f05449a36f877d48fac39dfd27f33e8d1e0a476341992eff743a6f6eabf4f8fd37a812dc60a1ebddf8991be14cdb6e6b0dc67b55106d672c372765d43bdcd0e804f1290dc7cc00ffa3b5390f92690fed0b667b9ffbcedb7d9ca091cf0bd9155ea3bb132f88515bad247b9479bf763bd6eb37392eb3cc1159798026e297f42e312d6842ada7c66a2b3b12754ccc782ef11c6a124237b79251e706a1bbe64bfb63501a6b101811caedfa3d25bdd8e2e1c3c9444216590a121386d90cec6ed5abea2a64af674eda86a85fbebfe98864e4c3fe9dbc8057f0f7c08660787bf86003604dd1fd8346f6381fb07745ae04d736fccc83426b33f01eab71b08041873c005e5f77a057bebde8ae2455464299bf582e614e58f48ff2ddfda2f474ef388789bdc25366f9c3c8b38e74b475f25546fcd9b97aeb26618b1ddf84846a0e79915f95e2466e598e20b457708cd55591c902de4cb90bace1bb8205d011a862487574a99eb77f19b6e0a9dc09662d09a1c4324633e85a1f0209f0be8c4a99a0251d6efe101ab93d1d0ba5a4dfa186f20f2868f169dcb7da83573906fea1e2ce9b4fcd7f5250115e01a70683faa002b5c40de6d0279af88c27773f8641c3604c0661a806b5f0177a28c0f586e0006058aa30dc7d6211e69ed72338ea6353c2dd94c2c21634bbcbee5690bcb6deebfc7da1ce591d766f05e4094b7c018839720a3d7c927c2486e3725f724d9db91ac15bb4d39eb8fced54557808fca5b5d83d7cd34dad0fc41e50ef5eb161e6f8a28514d96c51133c6fd5c7e756e14ec4362abfceddc6c837d79a323492638212670efa8e406000e03a39ce37d3faf5cfabc277375ac52d1b5cb0679e4fa33742d382274099bc9bbed5118e9dbf0f7315d62d1c7ec700c47bb78c1b6b21a19045b26eb1be6a366eb45748ab2fbc946e79c6a376d26549c2c8530ff8ee468dde7dd5730a1d4cd04dc62939bbdba9ba4650ac9526e8be5ee304a1fad5f06a2d519a63ef8ce29a86ee22c089c2b843242ef6a51e03aa9cf2d0a483c061ba9be96a4d8fe51550ba645bd62826a2f9a73a3ae14ba99586ef5562e9c72fefd3f752f7da3f046f6977fa0a5980e4a91587b086019b09e6ad3b3ee593e990fd5a9e34d7972cf0b7d9022b8b5196d5ac3a017da67dd1cf3ed67c7d2d281f9f25cfadf2b89b5ad6b4725a88f54ce029ac71e019a5e647b0acfded93fa9be8d3c48d283b57ccf8d5662979132e28785f0191ed756055f7960e44e3d35e8c15056dd488f46dba03a161250564f0bdc3eb9e153c9057a297271aeca93a072a1b3f6d9b1e6321f5f59c66fb26dcf3197533d928b155fdf5035634828aba3cbb28517711c20ad9f8abcc5167ccad925f4de817513830dc8e379d58629320f991ea7a90c2fb3e7bce5121ce64774fbe32a8b6e37ec3293d4648de53696413e680a2ae0810dd6db22469852dfd09072166b39a460a6445c0dd586cdecf1c20c8ae5bbef7dd1b588d40ccd2017f6bb4e3bbdda26a7e3a59ff453e350a44bcb4cdd572eacea8fa6484bb8d6612aebf3c6f47d29be463542f5d9eaec2771bf64e6370740e0d8de75b1357f8721671af537d5d4040cb084eb4e2cc34d2466a0115af84e1b0042895983a1d06b89fb4ce6ea0486f3f3b823520ab82011a1d4b277227f8611560b1e7933fdcbb3a792b344525bda08839e151ce794b2f32c9b7a01fbac9e01cc87ebcc7d1f6cf0111c3a1e8aac71a908749d44fbd9ad0dadecbd50ada380339c32ac69136678df9317ce0b12b4ff79e59b743f5bb3af2d519ff27d9459cbf97222c15e6fc2a0f91fc719b941525fae59361ceb69cebc2a8645912baa8d1b6c1075ee3056a0c10d25065cb03a442e0ec6e0e1698db3b4c98a0be3278e9649f1f9532e0d392dfd3a0342b8971f21e1b0a74414ba3348cc5be7120c37632d8df359f8d9b992f2ee60b6f470fe3f11de54cda541edad891ce6279cfcd3e7e6f1618b166fd2c1d05848fd2c5f6fb2299f523f357a632762393a8353156cccd02acf081625a75ebb56e16369788d273ccde96629281b949d04c50901b71c65614e6c6c7bd327a140a45e1d006c3f27b9ac9aa53fd62a80f00bb25bfe235bdd2f671126905b2040222b6cbcf7ccd769c2b53113ec01640e3d338abbd602547adf0ba38209cf746ce7677afa1c52075606085cbfe4e8ae88dd87aaaf9b04cf9aa7e1948c25c02fb8a8c01c36ae4d6ebe1f990d4f869a65cdea03f09252dc208e69fb74e6132ce77e25b578fdfe33ac372e6";
    __bcrypt_pi = new Uint32Array(1042);
    for (let i = 0; i < 1042; i++)
      __bcrypt_pi[i] = parseInt(hex.substr(i * 8, 8), 16);
  }
  return { p: __bcrypt_pi.slice(0, 18), s: __bcrypt_pi.slice(18) };
}
function __bf_f(st, x) {
  const s = st.s;
  return ((((s[(x >>> 24) & 255] + s[256 + ((x >>> 16) & 255)]) >>> 0)
           ^ s[512 + ((x >>> 8) & 255)]) + s[768 + (x & 255)]) >>> 0;
}
function __bf_encrypt(st, blk) {
  let l = blk[0] >>> 0, r = blk[1] >>> 0;
  for (let i = 0; i < 16; i++) {
    l = (l ^ st.p[i]) >>> 0;
    r = (r ^ __bf_f(st, l)) >>> 0;
    const t = l; l = r; r = t;
  }
  const t = l; l = r; r = t;
  r = (r ^ st.p[16]) >>> 0;
  l = (l ^ st.p[17]) >>> 0;
  blk[0] = l; blk[1] = r;
}
function __bf_stream(data, pos, signExtend) {
  let w = 0;
  for (let i = 0; i < 4; i++) {
    let b = data[pos[0]];
    pos[0] = (pos[0] + 1) % data.length;
    if (signExtend && b >= 128) b = (0xffffff00 | b) >>> 0;
    w = ((w << 8) | b) >>> 0;
  }
  return w;
}
function __bf_expand_salt(st, key, salt, signExtend) {
  const kpos = [0];
  for (let i = 0; i < 18; i++)
    st.p[i] = (st.p[i] ^ __bf_stream(key, kpos, signExtend)) >>> 0;
  const spos = [0];
  const blk = [0, 0];
  const step = (arr, i) => {
    blk[0] = (blk[0] ^ __bf_stream(salt, spos, false)) >>> 0;
    blk[1] = (blk[1] ^ __bf_stream(salt, spos, false)) >>> 0;
    __bf_encrypt(st, blk);
    arr[i] = blk[0]; arr[i + 1] = blk[1];
  };
  for (let i = 0; i < 9; i++) step(st.p, 2 * i);
  for (let i = 0; i < 512; i++) step(st.s, 2 * i);
}
function __bf_expand_zero(st, key, signExtend) {
  const kpos = [0];
  for (let i = 0; i < 18; i++)
    st.p[i] = (st.p[i] ^ __bf_stream(key, kpos, signExtend)) >>> 0;
  const blk = [0, 0];
  const step = (arr, i) => {
    __bf_encrypt(st, blk);
    arr[i] = blk[0]; arr[i + 1] = blk[1];
  };
  for (let i = 0; i < 9; i++) step(st.p, 2 * i);
  for (let i = 0; i < 512; i++) step(st.s, 2 * i);
}
const __bcrypt_alpha =
  "./ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
function __bcrypt_encode(data, len) {
  let out = "";
  let i = 0;
  while (i < len) {
    let c1 = data[i++];
    out += __bcrypt_alpha[c1 >> 2];
    c1 = (c1 & 3) << 4;
    if (i >= len) { out += __bcrypt_alpha[c1]; break; }
    let c2 = data[i++];
    out += __bcrypt_alpha[c1 | (c2 >> 4)];
    c1 = (c2 & 15) << 2;
    if (i >= len) { out += __bcrypt_alpha[c1]; break; }
    c2 = data[i++];
    out += __bcrypt_alpha[c1 | (c2 >> 6)];
    out += __bcrypt_alpha[c2 & 63];
  }
  return out;
}
function __bcrypt_decode(text, len) {
  const out = [];
  let i = 0;
  const val = (ch) => __bcrypt_alpha.indexOf(ch);
  while (out.length < len) {
    if (i + 1 >= text.length) return null;
    const c1 = val(text[i]), c2 = val(text[i + 1]);
    i += 2;
    if (c1 < 0 || c2 < 0) return null;
    out.push(((c1 << 2) | (c2 >> 4)) & 255);
    if (out.length < len) {
      if (i >= text.length) return null;
      const c3 = val(text[i++]);
      if (c3 < 0) return null;
      out.push((((c2 & 15) << 4) | (c3 >> 2)) & 255);
      if (out.length < len) {
        if (i >= text.length) return null;
        const c4 = val(text[i++]);
        if (c4 < 0) return null;
        out.push((((c3 & 3) << 6) | c4) & 255);
      }
    }
  }
  return new Uint8Array(out);
}
function __bcrypt_ciphertext(pw, salt, cost, signExtend) {
  let stop = pw.indexOf(0);
  if (stop < 0) stop = pw.length;
  const key = new Uint8Array(stop + 1);
  key.set(pw.subarray(0, stop));
  const st = __bcrypt_state();
  __bf_expand_salt(st, key, salt, signExtend);
  const rounds = Math.pow(2, cost);
  for (let i = 0; i < rounds; i++) {
    __bf_expand_zero(st, key, signExtend);
    __bf_expand_zero(st, salt, false);
  }
  const magic = "OrpheanBeholderScryDoubt";
  const cdata = new Uint32Array(6);
  for (let i = 0; i < 6; i++) {
    let w = 0;
    for (let j = 0; j < 4; j++)
      w = ((w << 8) | magic.charCodeAt(4 * i + j)) >>> 0;
    cdata[i] = w;
  }
  for (let n = 0; n < 64; n++)
    for (let i = 0; i < 3; i++) {
      const blk = [cdata[2 * i], cdata[2 * i + 1]];
      __bf_encrypt(st, blk);
      cdata[2 * i] = blk[0]; cdata[2 * i + 1] = blk[1];
    }
  const out = new Uint8Array(23);
  for (let i = 0; i < 6; i++)
    for (let j = 0; j < 4 && 4 * i + j < 23; j++)
      out[4 * i + j] = (cdata[i] >>> (24 - 8 * j)) & 255;
  return out;
}
function __bcrypt_format(minor, cost, salt, ciphertext) {
  return "$2" + minor + "$" + (cost < 10 ? "0" : "") + cost + "$"
    + __bcrypt_encode(salt, 16) + __bcrypt_encode(ciphertext, 23);
}
function __bcrypt_hash(pptr, plen, cost, out, cap, outlen) {
  plen = Math.trunc(plen); cap = Math.trunc(cap);
  if (Math.trunc(outlen) === 0) return 1;
  __store(Math.trunc(outlen), "u64", 0);
  const c = Math.trunc(cost) >>> 0;
  if (Math.trunc(pptr) === 0 || plen <= 0) return 1;
  if (c < 4 || c > 31) return 1;
  let salt;
  const crypto = __node_crypto();
  try {
    if (crypto) salt = new Uint8Array(crypto.randomBytes(16));
    else {
      salt = new Uint8Array(16);
      globalThis.crypto.getRandomValues(salt);
    }
  } catch (e) { return 6; }
  const pw = __crypto_bytes(pptr, plen);
  const text = __bcrypt_format("b", c, salt,
                               __bcrypt_ciphertext(pw, salt, c, false));
  __store(Math.trunc(outlen), "u64", 60);
  if (cap < 60) return 9;
  if (Math.trunc(out) === 0) return 1;
  __crypto_write(out, __encoder.encode(text));
  return 0;
}
function __bcrypt_verify(pptr, plen, hptr, hlen, out) {
  plen = Math.trunc(plen); hlen = Math.trunc(hlen);
  if (Math.trunc(out) === 0) return 1;
  __store(Math.trunc(out), "u32", 0);
  if (Math.trunc(pptr) === 0 || Math.trunc(hptr) === 0) return 1;
  const pw = __crypto_bytes(pptr, plen);
  const hashBytes = __crypto_bytes(hptr, hlen);
  let hash = "";
  for (let i = 0; i < hashBytes.length; i++)
    hash += String.fromCharCode(hashBytes[i]);
  if (hash.length !== 60 || hash.substr(0, 2) !== "$2") return 1;
  const digit = (ch) => ch >= "0" && ch <= "9";
  if (hash[3] !== "$" || hash[6] !== "$") return 0;
  const minor = hash[2];
  if (minor !== "a" && minor !== "b" && minor !== "x" && minor !== "y")
    return 0;
  if (!digit(hash[4]) || !digit(hash[5])) return 0;
  const cost = 10 * (hash.charCodeAt(4) - 48) + (hash.charCodeAt(5) - 48);
  if (cost < 4 || cost > 31) return 0;
  const salt = __bcrypt_decode(hash.substr(7, 22), 16);
  if (salt === null) return 0;
  const candidate = __bcrypt_format(
    minor, cost, salt,
    __bcrypt_ciphertext(pw, salt, cost, minor === "x"));
  let diff = 0;
  for (let i = 0; i < 60; i++)
    diff |= candidate.charCodeAt(i) ^ hash.charCodeAt(i);
  __store(Math.trunc(out), "u32", diff === 0 ? 1 : 0);
  return 0;
}
function __sig_cat() {
  let n = 0;
  for (let i = 0; i < arguments.length; i++) n += arguments[i].length;
  const o = new Uint8Array(n);
  let p = 0;
  for (let i = 0; i < arguments.length; i++) {
    o.set(arguments[i], p); p += arguments[i].length;
  }
  return o;
}
function __bi_be(b) {
  let x = 0n;
  for (let i = 0; i < b.length; i++) x = (x << 8n) | BigInt(b[i]);
  return x;
}
function __bi_le(b) {
  let x = 0n;
  for (let i = b.length - 1; i >= 0; i--) x = (x << 8n) | BigInt(b[i]);
  return x;
}
function __be32(x) {
  const o = new Uint8Array(32);
  for (let i = 31; i >= 0; i--) { o[i] = Number(x & 255n); x >>= 8n; }
  return o;
}
function __le32(x) {
  const o = new Uint8Array(32);
  for (let i = 0; i < 32; i++) { o[i] = Number(x & 255n); x >>= 8n; }
  return o;
}
function __mmod(a, m) { const r = a % m; return r < 0n ? r + m : r; }
function __modpow(a, e, m) {
  let r = 1n;
  a = __mmod(a, m);
  while (e > 0n) {
    if (e & 1n) r = r * a % m;
    a = a * a % m; e >>= 1n;
  }
  return r;
}
function __sig_crypto(name) {
  const crypto = __node_crypto();
  if (!crypto) throw new Error("sa-js: " + name + " needs node crypto");
  return crypto;
}
function __sha_digest(crypto, algo, data) {
  return new Uint8Array(crypto.createHash(algo).update(data).digest());
}
/* Minimal DER reader mirroring the interpreter: single-byte tags,
   definite lengths with up to two long-form bytes (non-minimal
   long form accepted), top element must consume the input. */
function __der_read(bytes, st) {
  const n = bytes.length, start = st.pos;
  if (start + 2 > n) return null;
  const tag = bytes[start], lb = bytes[start + 1];
  let hdr = start + 2, len = -1;
  if ((lb & 0x80) === 0) len = lb;
  else {
    const cnt = lb & 0x7f;
    if (cnt !== 0 && cnt <= 2 && hdr + cnt <= n) {
      let v = 0;
      for (let i = 0; i < cnt; i++) v = (v << 8) | bytes[hdr + i];
      hdr += cnt; len = v;
    }
  }
  if (len < 0 || hdr + len > n) return null;
  st.pos = hdr + len;
  return { tag: tag, content: bytes.subarray(hdr, hdr + len),
           full: bytes.subarray(start, hdr + len) };
}
function __der_top(bytes, tag) {
  const st = { pos: 0 };
  const e = __der_read(bytes, st);
  return e && e.tag === tag && st.pos === bytes.length ? e : null;
}
function __der_children(e) {
  if (!e || e.tag !== 0x30) return null;
  const st = { pos: 0 }, acc = [];
  while (st.pos < e.content.length) {
    const c = __der_read(e.content, st);
    if (!c) return null;
    acc.push(c);
  }
  return acc;
}
function __der_oid_is(e, oid) {
  if (!e || e.tag !== 0x06 || e.content.length !== oid.length) return false;
  for (let i = 0; i < oid.length; i++)
    if (e.content[i] !== oid[i]) return false;
  return true;
}
const __oid_ec = [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01];
const __oid_p256 = [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07];
const __oid_ed25519 = [0x2b, 0x65, 0x70];
/* ECDSA signature DER <-> raw r||s: DER integers must be positive,
   minimal, and fit 32 bytes of magnitude (zero is one 0x00 byte;
   a zero component has no raw->DER form). */
function __ecdsa_der_int(e) {
  if (e.tag !== 0x02 || e.content.length === 0) return null;
  const b = e.content;
  if ((b[0] & 0x80) !== 0) return null;
  let start = 0;
  while (start < b.length - 1 && b[start] === 0 && (b[start + 1] & 0x80) === 0)
    start++;
  if (start > 0
      || (b.length > 1 && b[0] === 0 && (b[1] & 0x80) === 0)) return null;
  const mag = b[0] === 0 ? b.subarray(1) : b;
  if (mag.length > 32) return null;
  const out = new Uint8Array(32);
  out.set(mag, 32 - mag.length);
  return out;
}
function __ecdsa_der_to_raw(der) {
  const outer = __der_top(der, 0x30);
  const kids = outer ? __der_children(outer) : null;
  if (!kids || kids.length !== 2) return null;
  const r = __ecdsa_der_int(kids[0]), s = __ecdsa_der_int(kids[1]);
  return r && s ? __sig_cat(r, s) : null;
}
function __ecdsa_raw_to_der(raw) {
  if (raw.length !== 64) return null;
  const comp = (off) => {
    let start = 0;
    while (start < 31 && raw[off + start] === 0) start++;
    const mag = raw.subarray(off + start, off + 32);
    if (mag.length === 1 && mag[0] === 0) return null;
    const body = (mag[0] & 0x80) !== 0
      ? __sig_cat(Uint8Array.of(0), mag) : mag;
    return __sig_cat(Uint8Array.of(0x02, body.length), body);
  };
  const r = comp(0), s = comp(32);
  if (!r || !s) return null;
  const body = __sig_cat(r, s);
  return __sig_cat(Uint8Array.of(0x30, body.length), body);
}
/* P-256 in Jacobian coordinates over BigInt, ported from the
   interpreter (same formulas, same invalid-key vs bad-signature
   split); signing is RFC 6979 deterministic, so signatures are
   byte-identical to the interpreter's. */
const __p256_p =
  BigInt("0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff");
const __p256_b =
  BigInt("0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b");
const __p256_n =
  BigInt("0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551");
const __p256_gx =
  BigInt("0x6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296");
const __p256_gy =
  BigInt("0x4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5");
function __fp(a) { return __mmod(a, __p256_p); }
function __p256_rhs(x) { return __fp(x * x * x - 3n * x + __p256_b); }
function __p256_point_xy(point) {
  if (point.length === 65 && point[0] === 4) {
    const x = __bi_be(point.subarray(1, 33));
    const y = __bi_be(point.subarray(33, 65));
    if (x >= __p256_p || y >= __p256_p) return null;
    if (__fp(y * y) !== __p256_rhs(x)) return null;
    return point.slice(1, 65);
  }
  if (point.length === 33 && (point[0] === 2 || point[0] === 3)) {
    const x = __bi_be(point.subarray(1, 33));
    if (x >= __p256_p) return null;
    const alpha = __p256_rhs(x);
    const y = __modpow(alpha, (__p256_p + 1n) / 4n, __p256_p);
    if (__fp(y * y) !== alpha) return null;
    const wantOdd = point[0] & 1;
    if (Number(y & 1n) === wantOdd)
      return __sig_cat(point.subarray(1, 33), __be32(y));
    if (y === 0n) return null;
    return __sig_cat(point.subarray(1, 33), __be32(__fp(-y)));
  }
  return null;
}
function __p256_double(pt) {
  const x = pt[0], y = pt[1], z = pt[2];
  if (z === 0n || y === 0n) return [1n, 1n, 0n];
  const delta = __fp(z * z), gamma = __fp(y * y), beta = __fp(x * gamma);
  const alpha = __fp(3n * __fp(x - delta) * __fp(x + delta));
  const x3 = __fp(alpha * alpha - 8n * beta);
  const z3 = __fp(__fp((y + z) * (y + z)) - gamma - delta);
  const y3 = __fp(alpha * __fp(4n * beta - x3) - 8n * gamma * gamma);
  return [x3, y3, z3];
}
function __p256_add(a, b) {
  if (a[2] === 0n) return b;
  if (b[2] === 0n) return a;
  const z1z1 = __fp(a[2] * a[2]), z2z2 = __fp(b[2] * b[2]);
  const u1 = __fp(a[0] * z2z2), u2 = __fp(b[0] * z1z1);
  const s1 = __fp(a[1] * b[2] * z2z2), s2 = __fp(b[1] * a[2] * z1z1);
  const h = __fp(u2 - u1);
  if (h === 0n) return s1 === s2 ? __p256_double(a) : [1n, 1n, 0n];
  const r = __fp(2n * (s2 - s1)), h2 = __fp(2n * h);
  const i = __fp(h2 * h2), j = __fp(h * i), v = __fp(u1 * i);
  const x3 = __fp(r * r - j - 2n * v);
  const y3 = __fp(r * __fp(v - x3) - 2n * s1 * j);
  const z3 = __fp(__fp(__fp((a[2] + b[2]) * (a[2] + b[2])) - z1z1 - z2z2) * h);
  return [x3, y3, z3];
}
function __p256_mul(k, pt) {
  let r = [1n, 1n, 0n];
  for (let i = 255; i >= 0; i--) {
    r = __p256_double(r);
    if (((k >> BigInt(i)) & 1n) === 1n) r = __p256_add(r, pt);
  }
  return r;
}
function __p256_affine(pt) {
  if (pt[2] === 0n) return null;
  const zi = __modpow(pt[2], __p256_p - 2n, __p256_p);
  return [__fp(pt[0] * zi * zi), __fp(pt[1] * zi * zi * zi)];
}
/* null = invalid public key; true/false = verification outcome. */
function __p256_verify(pk, digest, sig) {
  const qx = __bi_be(pk.subarray(0, 32)), qy = __bi_be(pk.subarray(32, 64));
  if (qx >= __p256_p || qy >= __p256_p
      || __fp(qy * qy) !== __p256_rhs(qx)) return null;
  const r = __bi_be(sig.subarray(0, 32)), s = __bi_be(sig.subarray(32, 64));
  if (r === 0n || r >= __p256_n || s === 0n || s >= __p256_n) return false;
  let e = __bi_be(digest);
  if (e >= __p256_n) e -= __p256_n;
  const w = __modpow(s, __p256_n - 2n, __p256_n);
  const u1 = __mmod(e * w, __p256_n), u2 = __mmod(r * w, __p256_n);
  const aff = __p256_affine(__p256_add(
    __p256_mul(u1, [__p256_gx, __p256_gy, 1n]),
    __p256_mul(u2, [qx, qy, 1n])));
  if (!aff) return false;
  let v = aff[0];
  if (v >= __p256_n) v -= __p256_n;
  return v === r;
}
function __ecdsa_sign_bytes(crypto, privBytes, msg) {
  const priv = __bi_be(privBytes);
  if (priv === 0n || priv >= __p256_n) return null;
  let e = __bi_be(__sha_digest(crypto, "sha256", msg));
  if (e >= __p256_n) e -= __p256_n;
  const h1 = __be32(e);
  const hmac = (key, data) => new Uint8Array(
    crypto.createHmac("sha256", key).update(data).digest());
  let v = new Uint8Array(32).fill(1), k = new Uint8Array(32);
  k = hmac(k, __sig_cat(v, Uint8Array.of(0), privBytes, h1)); v = hmac(k, v);
  k = hmac(k, __sig_cat(v, Uint8Array.of(1), privBytes, h1)); v = hmac(k, v);
  for (;;) {
    v = hmac(k, v);
    const nonce = __bi_be(v);
    let sig = null;
    if (nonce !== 0n && nonce < __p256_n) {
      const aff = __p256_affine(
        __p256_mul(nonce, [__p256_gx, __p256_gy, 1n]));
      if (aff) {
        let r = aff[0];
        if (r >= __p256_n) r -= __p256_n;
        if (r !== 0n) {
          const s = __mmod(
            __modpow(nonce, __p256_n - 2n, __p256_n)
              * __mmod(e + r * priv, __p256_n), __p256_n);
          if (s !== 0n) sig = __sig_cat(__be32(r), __be32(s));
        }
      }
    }
    if (sig) return sig;
    k = hmac(k, __sig_cat(v, Uint8Array.of(0))); v = hmac(k, v);
  }
}
/* Ed25519 (RFC 8032) in extended coordinates over BigInt, ported
   from the interpreter incl. decode rejection (y >= p, no square
   root, x = 0 with sign bit) and s >= L as valid=false. */
const __ed_p = (1n << 255n) - 19n;
const __ed_d =
  BigInt("0x52036cee2b6ffe738cc740797779e89800700a4d4141d8ab75eb4dca135978a3");
const __ed_i =
  BigInt("0x2b8324804fc1df0b2b4d00993dfbd7a72f431806ad2fe478c4ee1b274a0ea0b0");
const __ed_l =
  BigInt("0x1000000000000000000000000000000014def9dea2f79cd65812631a5cf5d3ed");
const __ed_bx =
  BigInt("0x216936d3cd6e53fec0a4e231fdd6dc5c692cc7609525a7b2c9562d608f25d51a");
const __ed_by =
  BigInt("0x6666666666666666666666666666666666666666666666666666666666666658");
function __fe(a) { return __mmod(a, __ed_p); }
function __ed_add(a, b) {
  const aa = __fe((a[1] - a[0]) * (b[1] - b[0]));
  const bb = __fe((a[1] + a[0]) * (b[1] + b[0]));
  const c = __fe(2n * __ed_d * a[3] * b[3]);
  const d = __fe(2n * a[2] * b[2]);
  const e = __fe(bb - aa), f = __fe(d - c), g = __fe(d + c), h = __fe(bb + aa);
  return [__fe(e * f), __fe(g * h), __fe(f * g), __fe(e * h)];
}
function __ed_mul(k, pt) {
  let r = [0n, 1n, 1n, 0n];
  for (let i = 255; i >= 0; i--) {
    r = __ed_add(r, r);
    if (((k >> BigInt(i)) & 1n) === 1n) r = __ed_add(r, pt);
  }
  return r;
}
const __ed_base = [__ed_bx, __ed_by, 1n, __fe(__ed_bx * __ed_by)];
function __ed_encode(pt) {
  const zi = __modpow(pt[2], __ed_p - 2n, __ed_p);
  const xa = __fe(pt[0] * zi), ya = __fe(pt[1] * zi);
  const o = __le32(ya);
  if ((xa & 1n) === 1n) o[31] |= 0x80;
  return o;
}
function __ed_decode(bytes) {
  const sign = bytes[31] >> 7;
  const yb = Uint8Array.from(bytes.subarray(0, 32));
  yb[31] &= 0x7f;
  const y = __bi_le(yb);
  if (y >= __ed_p) return null;
  const y2 = __fe(y * y);
  const u = __fe(y2 - 1n), v = __fe(__ed_d * y2 + 1n);
  const xx = __fe(u * __modpow(v, __ed_p - 2n, __ed_p));
  let x = __modpow(xx, (__ed_p + 3n) / 8n, __ed_p);
  if (__fe(x * x) !== xx) {
    x = __fe(x * __ed_i);
    if (__fe(x * x) !== xx) return null;
  }
  if (x === 0n && sign === 1) return null;
  if (Number(x & 1n) !== sign) x = __fe(-x);
  return [x, y, 1n, __fe(x * y)];
}
function __ed_clamp(hash) {
  const b = Uint8Array.from(hash.subarray(0, 32));
  b[0] &= 248;
  b[31] = (b[31] & 127) | 64;
  return __bi_le(b);
}
function __ed_public_key_bytes(crypto, seed) {
  return __ed_encode(
    __ed_mul(__ed_clamp(__sha_digest(crypto, "sha512", seed)), __ed_base));
}
function __ed_sign_bytes(crypto, seed, msg) {
  const h = __sha_digest(crypto, "sha512", seed);
  const a = __ed_clamp(h);
  const pk = __ed_encode(__ed_mul(a, __ed_base));
  const r = __bi_le(__sha_digest(crypto, "sha512",
    __sig_cat(h.subarray(32, 64), msg))) % __ed_l;
  const rEnc = __ed_encode(__ed_mul(r, __ed_base));
  const k = __bi_le(__sha_digest(crypto, "sha512",
    __sig_cat(rEnc, pk, msg))) % __ed_l;
  return __sig_cat(rEnc, __le32(__mmod(r + k * a, __ed_l)));
}
/* null = undecodable key/R; true/false = verification outcome. */
function __ed_verify_bytes(crypto, pk, msg, sig) {
  const aPt = __ed_decode(pk), rPt = __ed_decode(sig.subarray(0, 32));
  if (!aPt || !rPt) return null;
  const s = __bi_le(sig.subarray(32, 64));
  if (s >= __ed_l) return false;
  const k = __bi_le(__sha_digest(crypto, "sha512",
    __sig_cat(sig.subarray(0, 32), pk, msg))) % __ed_l;
  const lhs = __ed_encode(__ed_mul(s, __ed_base));
  const rhs = __ed_encode(__ed_add(rPt, __ed_mul(k, aPt)));
  for (let i = 0; i < 32; i++) if (lhs[i] !== rhs[i]) return false;
  return true;
}
function __ecdsa_p256_verify(pk, msg, mlen, sig, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(Math.trunc(out), "u32", 0);
  mlen = Math.trunc(mlen);
  if (Math.trunc(pk) === 0 || Math.trunc(sig) === 0 || mlen < 0
      || (mlen > 0 && Math.trunc(msg) === 0)) return 1;
  const crypto = __sig_crypto("sa_ecdsa_p256_verify");
  try {
    const valid = __p256_verify(__bytes(pk, 64),
      __sha_digest(crypto, "sha256", __bytes(msg, mlen)),
      __bytes(sig, 64));
    if (valid === null) return 1;
    if (valid) __store(Math.trunc(out), "u32", 1);
    return 0;
  } catch (e) { return 1; }
}
function __ecdsa_p256_verify_prehashed(pk, digest, sig, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(Math.trunc(out), "u32", 0);
  if (Math.trunc(pk) === 0 || Math.trunc(digest) === 0
      || Math.trunc(sig) === 0) return 1;
  try {
    const valid = __p256_verify(__bytes(pk, 64), __bytes(digest, 32),
      __bytes(sig, 64));
    if (valid === null) return 1;
    if (valid) __store(Math.trunc(out), "u32", 1);
    return 0;
  } catch (e) { return 1; }
}
function __ecdsa_p256_sign(priv, msg, mlen, out) {
  mlen = Math.trunc(mlen);
  if (Math.trunc(priv) === 0 || Math.trunc(out) === 0 || mlen < 0
      || (mlen > 0 && Math.trunc(msg) === 0)) return 1;
  let privBytes, msgBytes;
  try {
    privBytes = __bytes(priv, 32);
    msgBytes = __bytes(msg, mlen);
  } catch (e) { return 1; }
  const d = __bi_be(privBytes);
  if (d === 0n || d >= __p256_n) return 1;
  const crypto = __sig_crypto("sa_ecdsa_p256_sign");
  try {
    const sig = __ecdsa_sign_bytes(crypto, privBytes, msgBytes);
    if (!sig) return 1;
    __crypto_write(out, sig);
    return 0;
  } catch (e) { return 1; }
}
function __ed25519_public_key(seed, out) {
  if (Math.trunc(seed) === 0 || Math.trunc(out) === 0) return 1;
  let seedBytes;
  try { seedBytes = __bytes(seed, 32); } catch (e) { return 1; }
  const crypto = __sig_crypto("sa_ed25519_public_key");
  try {
    __crypto_write(out, __ed_public_key_bytes(crypto, seedBytes));
    return 0;
  } catch (e) { return 1; }
}
function __ed25519_sign(seed, msg, mlen, out) {
  mlen = Math.trunc(mlen);
  if (Math.trunc(seed) === 0 || Math.trunc(out) === 0 || mlen < 0
      || (mlen > 0 && Math.trunc(msg) === 0)) return 1;
  let seedBytes, msgBytes;
  try {
    seedBytes = __bytes(seed, 32);
    msgBytes = __bytes(msg, mlen);
  } catch (e) { return 1; }
  const crypto = __sig_crypto("sa_ed25519_sign");
  try {
    __crypto_write(out, __ed_sign_bytes(crypto, seedBytes, msgBytes));
    return 0;
  } catch (e) { return 1; }
}
function __ed25519_verify(pk, msg, mlen, sig, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(Math.trunc(out), "u32", 0);
  mlen = Math.trunc(mlen);
  if (Math.trunc(pk) === 0 || Math.trunc(sig) === 0 || mlen < 0
      || (mlen > 0 && Math.trunc(msg) === 0)) return 1;
  const crypto = __sig_crypto("sa_ed25519_verify");
  try {
    const valid = __ed_verify_bytes(crypto, __bytes(pk, 32),
      __bytes(msg, mlen), __bytes(sig, 64));
    if (valid === null) return 1;
    if (valid) __store(Math.trunc(out), "u32", 1);
    return 0;
  } catch (e) { return 1; }
}
function __ecdsa_p256_pk_from_spki(der, dlen, out) {
  if (Math.trunc(out) === 0) return 1;
  dlen = Math.trunc(dlen);
  if (dlen < 0 || (dlen > 0 && Math.trunc(der) === 0)) return 1;
  try {
    const outer = __der_top(__bytes(der, dlen), 0x30);
    const kids = outer ? __der_children(outer) : null;
    if (!kids || kids.length < 2) return 1;
    const alg = __der_children(kids[0]);
    if (!alg || alg.length < 2) return 1;
    if (!__der_oid_is(alg[0], __oid_ec)
        || !__der_oid_is(alg[1], __oid_p256)) return 1;
    const bits = kids[1];
    if (bits.tag !== 0x03 || bits.content.length === 0
        || bits.content[0] !== 0) return 1;
    const xy = __p256_point_xy(bits.content.subarray(1));
    if (!xy) return 1;
    __crypto_write(out, xy);
    return 0;
  } catch (e) { return 1; }
}
function __ed25519_pk_from_spki(der, dlen, out) {
  if (Math.trunc(out) === 0) return 1;
  dlen = Math.trunc(dlen);
  if (dlen < 0 || (dlen > 0 && Math.trunc(der) === 0)) return 1;
  try {
    const outer = __der_top(__bytes(der, dlen), 0x30);
    const kids = outer ? __der_children(outer) : null;
    if (!kids || kids.length < 2) return 1;
    const alg = __der_children(kids[0]);
    if (!alg || alg.length < 1) return 1;
    if (!__der_oid_is(alg[0], __oid_ed25519)) return 1;
    const bits = kids[1];
    if (bits.tag !== 0x03 || bits.content.length !== 33
        || bits.content[0] !== 0) return 1;
    __crypto_write(out, bits.content.subarray(1, 33));
    return 0;
  } catch (e) { return 1; }
}
function __ed25519_seed_from_pkcs8(der, dlen, out) {
  if (Math.trunc(out) === 0) return 1;
  dlen = Math.trunc(dlen);
  if (dlen < 0 || (dlen > 0 && Math.trunc(der) === 0)) return 1;
  try {
    const outer = __der_top(__bytes(der, dlen), 0x30);
    const kids = outer ? __der_children(outer) : null;
    if (!kids || kids.length < 3) return 1;
    const alg = __der_children(kids[1]);
    if (!alg || alg.length < 1) return 1;
    if (!__der_oid_is(alg[0], __oid_ed25519)) return 1;
    if (kids[2].tag !== 0x04) return 1;
    const inner = __der_top(kids[2].content, 0x04);
    if (!inner || inner.content.length !== 32) return 1;
    __crypto_write(out, inner.content);
    return 0;
  } catch (e) { return 1; }
}
function __ecdsa_sig_der_to_raw(der, dlen, out) {
  if (Math.trunc(out) === 0) return 1;
  dlen = Math.trunc(dlen);
  if (dlen < 0 || (dlen > 0 && Math.trunc(der) === 0)) return 1;
  try {
    const raw = __ecdsa_der_to_raw(__bytes(der, dlen));
    if (!raw) return 1;
    __crypto_write(out, raw);
    return 0;
  } catch (e) { return 1; }
}
function __ecdsa_sig_raw_to_der(raw, out, cap, outlen) {
  if (Math.trunc(raw) === 0) return 1;
  let der;
  try { der = __ecdsa_raw_to_der(__bytes(raw, 64)); }
  catch (e) { return 1; }
  if (!der) return 1;
  if (Math.trunc(outlen) === 0) return 1;
  __store(Math.trunc(outlen), "u64", der.length);
  if (der.length > Math.trunc(cap)) return 9;
  if (Math.trunc(out) === 0) return 1;
  try {
    __crypto_write(out, der);
    return 0;
  } catch (e) { return 1; }
}
const __oid_rsa = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01];
const __oid_rsa_pss = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x0a];
const __oid_cn = [0x55, 0x04, 0x03];
/* x509 reader ported from the interpreter: outer SEQ -> tbs SEQ,
   optional [0] version, then serial/sigalg/issuer/validity/
   subject/spki. */
function __x509_parts(cert) {
  const outer = __der_top(cert, 0x30);
  const top = outer ? __der_children(outer) : null;
  if (!top || top.length < 1) return null;
  let kids = __der_children(top[0]);
  if (!kids) return null;
  if (kids.length > 0 && kids[0].tag === 0xa0) kids = kids.slice(1);
  if (kids.length < 6) return null;
  return { validity: kids[3], subject: kids[4], spki: kids[5] };
}
function __x509_write_out(out, cap, outlen, data) {
  if (Math.trunc(outlen) === 0) return 1;
  __store(Math.trunc(outlen), "u64", data.length);
  if (data.length > Math.trunc(cap)) return 9;
  if (Math.trunc(out) === 0) return 1;
  __crypto_write(out, data);
  return 0;
}
function __x509_subject_cn(subject) {
  const st = { pos: 0 };
  while (st.pos < subject.content.length) {
    const rdn = __der_read(subject.content, st);
    if (!rdn || rdn.tag !== 0x31) return { err: true };
    const st2 = { pos: 0 };
    while (st2.pos < rdn.content.length) {
      const atv = __der_read(rdn.content, st2);
      if (!atv) return { err: true };
      const kids = __der_children(atv);
      if (!kids || kids.length < 2) return { err: true };
      if (__der_oid_is(kids[0], __oid_cn)) {
        const v = kids[1];
        if (v.tag === 0x0c || v.tag === 0x13 || v.tag === 0x16
            || v.tag === 0x14) return { cn: v.content };
        return { err: true };
      }
    }
  }
  return {};
}
function __x509_days_from_civil(y0, m, d) {
  const y = m <= 2 ? y0 - 1 : y0;
  const era = y >= 0 ? Math.trunc(y / 400) : -Math.trunc((-y + 399) / 400);
  const yoe = y - era * 400;
  const mp = m > 2 ? m - 3 : m + 9;
  const doy = Math.trunc((153 * mp + 2) / 5) + d - 1;
  const doe = yoe * 365 + Math.trunc(yoe / 4) - Math.trunc(yoe / 100) + doy;
  return era * 146097 + doe - 719468;
}
function __x509_parse_uint(b) {
  if (b.length === 0) return null;
  let v = 0;
  for (let i = 0; i < b.length; i++) {
    const c = b.charCodeAt(i);
    if (c < 48 || c > 57) return null;
    v = v * 10 + c - 48;
  }
  return v;
}
function __x509_parse_time(e) {
  let s = "";
  for (let i = 0; i < e.content.length; i++)
    s += String.fromCharCode(e.content[i]);
  let year, rest;
  if (e.tag === 0x17) {
    if (s.length !== 13 || s[12] !== "Z") return null;
    const yy = __x509_parse_uint(s.slice(0, 2));
    if (yy === null) return null;
    year = yy < 50 ? 2000 + yy : 1900 + yy;
    rest = s.slice(2, 12);
  } else if (e.tag === 0x18) {
    if (s.length !== 15 || s[14] !== "Z") return null;
    year = __x509_parse_uint(s.slice(0, 4));
    if (year === null) return null;
    rest = s.slice(4, 14);
  } else return null;
  const mo = __x509_parse_uint(rest.slice(0, 2));
  const dy = __x509_parse_uint(rest.slice(2, 4));
  const hh = __x509_parse_uint(rest.slice(4, 6));
  const mi = __x509_parse_uint(rest.slice(6, 8));
  const ss = __x509_parse_uint(rest.slice(8, 10));
  if (mo === null || dy === null || hh === null || mi === null
      || ss === null) return null;
  if (mo < 1 || mo > 12 || dy < 1 || dy > 31 || hh > 23 || mi > 59
      || ss > 60) return null;
  return __x509_days_from_civil(year, mo, dy) * 86400
    + hh * 3600 + mi * 60 + ss;
}
function __x509_field(kind, cert, clen, out, cap, outlen) {
  clen = Math.trunc(clen);
  if (clen < 0 || (clen > 0 && Math.trunc(cert) === 0)) return 1;
  try {
    const parts = __x509_parts(__bytes(cert, clen));
    if (!parts) return 1;
    if (kind === 0) return __x509_write_out(out, cap, outlen, parts.spki.full);
    if (kind === 1)
      return __x509_write_out(out, cap, outlen, parts.subject.full);
    const r = __x509_subject_cn(parts.subject);
    if (r.cn) return __x509_write_out(out, cap, outlen, r.cn);
    if (r.err) return 1;
    if (Math.trunc(outlen) === 0) return 1;
    __store(Math.trunc(outlen), "u64", 0);
    return 3;
  } catch (e) { return 1; }
}
function __x509_public_key(cert, clen, out, cap, outlen, outAlgo) {
  if (Math.trunc(outAlgo) === 0) return 1;
  clen = Math.trunc(clen);
  if (clen < 0 || (clen > 0 && Math.trunc(cert) === 0)) return 1;
  try {
    const parts = __x509_parts(__bytes(cert, clen));
    if (!parts) return 1;
    const kids = __der_children(parts.spki);
    if (!kids || kids.length < 2) return 1;
    const alg = __der_children(kids[0]);
    if (!alg || alg.length < 1) return 1;
    const algo = __der_oid_is(alg[0], __oid_rsa) ? 1
      : __der_oid_is(alg[0], __oid_ec) ? 2
      : __der_oid_is(alg[0], __oid_ed25519) ? 3
      : __der_oid_is(alg[0], __oid_rsa_pss) ? 4 : 0;
    if (algo === 0) return 1;
    const bits = kids[1];
    if (bits.tag !== 0x03 || bits.content.length === 0
        || bits.content[0] !== 0) return 1;
    __store(Math.trunc(outAlgo), "u32", algo);
    return __x509_write_out(out, cap, outlen, bits.content.subarray(1));
  } catch (e) { return 1; }
}
function __x509_validity(cert, clen, outNb, outNa) {
  if (Math.trunc(outNb) === 0 || Math.trunc(outNa) === 0) return 1;
  clen = Math.trunc(clen);
  if (clen < 0 || (clen > 0 && Math.trunc(cert) === 0)) return 1;
  try {
    const parts = __x509_parts(__bytes(cert, clen));
    if (!parts) return 1;
    const kids = __der_children(parts.validity);
    if (!kids || kids.length < 2) return 1;
    const nb = __x509_parse_time(kids[0]);
    const na = __x509_parse_time(kids[1]);
    if (nb === null || na === null) return 1;
    __store(Math.trunc(outNb), "i64", nb);
    __store(Math.trunc(outNa), "i64", na);
    return 0;
  } catch (e) { return 1; }
}
/* PEM decode ported from the interpreter: first BEGIN/END block
   for the label, blank and ':' header lines skipped, strict
   multiple-of-4 base64 (negative lengths read as empty). */
function __pem_decode(pem, pemLen, label, labelLen, out, cap, outlen) {
  if (Math.trunc(outlen) === 0) return 1;
  try {
    const latin1 = (ptr, len) => {
      const b = __crypto_bytes(ptr, len);
      let s = "";
      for (let i = 0; i < b.length; i++) s += String.fromCharCode(b[i]);
      return s;
    };
    const text = latin1(pem, pemLen);
    const lab = latin1(label, labelLen);
    const begin = "-----BEGIN " + lab + "-----";
    const end = "-----END " + lab + "-----";
    const bpos = text.indexOf(begin);
    if (bpos < 0) { __store(Math.trunc(outlen), "u64", 0); return 3; }
    const bodyStart = bpos + begin.length;
    const epos = text.indexOf(end, bodyStart);
    if (epos < 0) { __store(Math.trunc(outlen), "u64", 0); return 3; }
    let b64 = "";
    for (const rawLine of text.slice(bodyStart, epos).split("\n")) {
      const line = rawLine.replace(/^[ \t\n\r\f]+|[ \t\n\r\f]+$/g, "");
      if (line === "" || line.includes(":")) continue;
      b64 += line;
    }
    const codes = new Uint8Array(b64.length);
    for (let i = 0; i < b64.length; i++) codes[i] = b64.charCodeAt(i) & 255;
    if (b64.length !== codes.length) return 1;
    for (let i = 0; i < b64.length; i++)
      if (b64.charCodeAt(i) > 255) return 1;
    const decoded = __b64_decode_strict(codes);
    __store(Math.trunc(outlen), "u64", decoded.length);
    if (decoded.length > Math.trunc(cap)) return 9;
    if (Math.trunc(out) === 0) return 1;
    __crypto_write(out, decoded);
    return 0;
  } catch (e) { return 1; }
}
/* RSA surface (sa_rsa_*) mirroring the interpreter: SPKI or bare
   PKCS#1 public, PKCS#8 or bare PKCS#1 private (auto-detected by
   child tags, rsaEncryption OID required in the wrapped forms),
   hash_alg 0/1/2 = SHA-256/384/512 DigestInfo prefixes over a
   caller-supplied digest, modulus byte length k bounded by
   prefix+digest+11 <= k <= 512 for sign/verify and 66 <= k <= 512
   for OAEP.  Raw RSA is BigInt modexp (node crypto sign/verify
   would reject bare/small keys and needs the message, not a
   digest); node crypto provides key generation (1024..4096 even
   bits, e = 65537, SPKI + PKCS#8 DER out, generation failure 5)
   and SHA-256 for OAEP MGF1.  Error codes and check order match
   the interpreter: invalid argument/key/hash 1, OAEP decryption
   failure past key parsing 4, cap overflow 9 with the needed
   length stored; verify stores valid=0 first and a wrong-length
   or >= n signature is 0 with valid=0, not an error. */
function __rsa_der_len(len) {
  if (len < 128) return Uint8Array.of(len);
  if (len < 256) return Uint8Array.of(0x81, len);
  return Uint8Array.of(0x82, len >> 8, len & 0xff);
}
function __rsa_der_tlv(tag, content) {
  return __sig_cat(Uint8Array.of(tag), __rsa_der_len(content.length),
                   content);
}
function __rsa_der_int_content(mag) {
  let i = 0;
  while (i + 1 < mag.length && mag[i] === 0) i++;
  const body = mag.subarray(i);
  return body.length > 0 && (body[0] & 0x80) !== 0
    ? __sig_cat(Uint8Array.of(0), body) : body;
}
function __rsa_int_magnitude(e) {
  if (!e || e.tag !== 0x02 || e.content.length === 0) return null;
  if ((e.content[0] & 0x80) !== 0) return null;
  let i = 0;
  while (i + 1 < e.content.length && e.content[i] === 0) i++;
  return e.content.subarray(i);
}
function __rsa_parse_public(der) {
  const outer = __der_top(der, 0x30);
  const kids = outer ? __der_children(outer) : null;
  if (!kids || kids.length < 1) return null;
  const first = kids[0], rest = kids.slice(1);
  if (first.tag === 0x30) {
    if (rest.length < 1) return null;
    const alg = __der_children(first), bits = rest[0];
    if (!alg || alg.length < 1 || !__der_oid_is(alg[0], __oid_rsa)
        || bits.tag !== 0x03 || bits.content.length === 0
        || bits.content[0] !== 0) return null;
    return __rsa_parse_public(bits.content.subarray(1));
  }
  if (rest.length < 1) return null;
  const n = __rsa_int_magnitude(first), e = __rsa_int_magnitude(rest[0]);
  return n && e ? [n, e] : null;
}
function __rsa_parse_private(der) {
  const outer = __der_top(der, 0x30);
  const kids = outer ? __der_children(outer) : null;
  if (!kids || kids.length < 2) return null;
  const second = kids[1], rest = kids.slice(2);
  if (second.tag === 0x30) {
    if (rest.length < 1) return null;
    const alg = __der_children(second), oct = rest[0];
    if (!alg || alg.length < 1 || !__der_oid_is(alg[0], __oid_rsa)
        || oct.tag !== 0x04) return null;
    return __rsa_parse_private(oct.content);
  }
  if (rest.length < 2) return null;
  const n = __rsa_int_magnitude(second), d = __rsa_int_magnitude(rest[1]);
  return n && d ? [n, d] : null;
}
function __rsa_hash_alg(code) {
  if (code === 0) return { dlen: 32, prefix: Uint8Array.of(
    0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65,
    0x03, 0x04, 0x02, 0x01, 0x05, 0x00, 0x04, 0x20) };
  if (code === 1) return { dlen: 48, prefix: Uint8Array.of(
    0x30, 0x41, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65,
    0x03, 0x04, 0x02, 0x02, 0x05, 0x00, 0x04, 0x30) };
  if (code === 2) return { dlen: 64, prefix: Uint8Array.of(
    0x30, 0x51, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65,
    0x03, 0x04, 0x02, 0x03, 0x05, 0x00, 0x04, 0x40) };
  return null;
}
function __rsa_emsa(k, prefix, digest) {
  const em = new Uint8Array(k).fill(0xff);
  em[0] = 0; em[1] = 1;
  em[k - prefix.length - digest.length - 1] = 0;
  em.set(prefix, k - prefix.length - digest.length);
  em.set(digest, k - digest.length);
  return em;
}
function __rsa_be(x, k) {
  const o = new Uint8Array(k);
  for (let i = k - 1; i >= 0 && x > 0n; i--) {
    o[i] = Number(x & 255n); x >>= 8n;
  }
  return o;
}
function __rsa_eq(a, b) {
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
  return true;
}
function __rsa_b64url_enc(data) {
  let enc = "", i = 0;
  while (i + 3 <= data.length) {
    const b0 = data[i], b1 = data[i + 1], b2 = data[i + 2];
    enc += __b64url_tbl[b0 >> 2]
      + __b64url_tbl[((b0 & 3) << 4) | (b1 >> 4)]
      + __b64url_tbl[((b1 & 15) << 2) | (b2 >> 6)]
      + __b64url_tbl[b2 & 63];
    i += 3;
  }
  const rem = data.length - i;
  if (rem === 1) {
    enc += __b64url_tbl[data[i] >> 2]
      + __b64url_tbl[(data[i] & 3) << 4];
  } else if (rem === 2) {
    enc += __b64url_tbl[data[i] >> 2]
      + __b64url_tbl[((data[i] & 3) << 4) | (data[i + 1] >> 4)]
      + __b64url_tbl[(data[i + 1] & 15) << 2];
  }
  return enc;
}
/* No-pad base64url decode as in the interpreter: '=' and any
   non-alphabet byte are invalid, length % 4 == 1 is invalid. */
function __rsa_b64url_dec(raw) {
  const n = raw.length;
  if (n % 4 === 1) return null;
  const dec = [];
  let i = 0;
  while (i < n) {
    const take = Math.min(4, n - i), v = [];
    for (let j = 0; j < take; j++) v.push(__b64url_val(raw[i + j]));
    if (v.some((x) => x < 0)) return null;
    if (take === 4) {
      dec.push((v[0] << 2) | (v[1] >> 4),
               ((v[1] & 15) << 4) | (v[2] >> 2),
               ((v[2] & 3) << 6) | v[3]);
    } else if (take === 3) {
      dec.push((v[0] << 2) | (v[1] >> 4),
               ((v[1] & 15) << 4) | (v[2] >> 2));
    } else if (take === 2) {
      dec.push((v[0] << 2) | (v[1] >> 4));
    }
    i += take;
  }
  return new Uint8Array(dec);
}
function __rsa_pkcs1_verify(key, klen, alg, digest, dlen, sig, slen,
                            outValid) {
  if (Math.trunc(outValid) === 0) return 1;
  __store(Math.trunc(outValid), "u32", 0);
  klen = Math.trunc(klen); dlen = Math.trunc(dlen); slen = Math.trunc(slen);
  if (klen < 0 || dlen < 0 || slen < 0
      || (klen > 0 && Math.trunc(key) === 0)
      || (dlen > 0 && Math.trunc(digest) === 0)
      || (slen > 0 && Math.trunc(sig) === 0)) return 1;
  try {
    const ha = __rsa_hash_alg(Math.trunc(alg));
    if (!ha || dlen !== ha.dlen) return 1;
    const parsed = __rsa_parse_public(__bytes(key, klen));
    if (!parsed) return 1;
    const k = parsed[0].length;
    if (k < ha.prefix.length + ha.dlen + 11 || k > 512) return 1;
    if (slen !== k) return 0;
    const n = __bi_be(parsed[0]), s = __bi_be(__bytes(sig, slen));
    if (s >= n) return 0;
    const em = __rsa_be(__modpow(s, __bi_be(parsed[1]), n), k);
    if (__rsa_eq(em, __rsa_emsa(k, ha.prefix, __bytes(digest, dlen))))
      __store(Math.trunc(outValid), "u32", 1);
    return 0;
  } catch (e) { return 1; }
}
function __rsa_pkcs1_sign(key, klen, alg, digest, dlen, out, cap, outlen) {
  klen = Math.trunc(klen); dlen = Math.trunc(dlen);
  if (klen < 0 || dlen < 0
      || (klen > 0 && Math.trunc(key) === 0)
      || (dlen > 0 && Math.trunc(digest) === 0)
      || Math.trunc(outlen) === 0) return 1;
  try {
    const ha = __rsa_hash_alg(Math.trunc(alg));
    if (!ha || dlen !== ha.dlen) return 1;
    const parsed = __rsa_parse_private(__bytes(key, klen));
    if (!parsed) return 1;
    const k = parsed[0].length;
    if (k < ha.prefix.length + ha.dlen + 11 || k > 512) return 1;
    const em = __rsa_emsa(k, ha.prefix, __bytes(digest, dlen));
    const s = __modpow(__bi_be(em), __bi_be(parsed[1]),
                       __bi_be(parsed[0]));
    return __x509_write_out(out, cap, outlen, __rsa_be(s, k));
  } catch (e) { return 1; }
}
function __rsa_oaep_decrypt(key, klen, label, llen, ct, clen, out, cap,
                            outlen) {
  if (Math.trunc(outlen) === 0) return 1;
  __store(Math.trunc(outlen), "u64", 0);
  klen = Math.trunc(klen); llen = Math.trunc(llen); clen = Math.trunc(clen);
  if (klen < 0 || llen < 0 || clen < 0
      || (klen > 0 && Math.trunc(key) === 0)
      || (llen > 0 && Math.trunc(label) === 0)
      || (clen > 0 && Math.trunc(ct) === 0)) return 1;
  const crypto = __sig_crypto("sa_rsa_oaep_sha256_decrypt");
  try {
    const parsed = __rsa_parse_private(__bytes(key, klen));
    if (!parsed) return 1;
    const k = parsed[0].length;
    if (clen !== k || k < 66 || k > 512) return 4;
    const n = __bi_be(parsed[0]), c = __bi_be(__bytes(ct, clen));
    if (c >= n) return 4;
    const em = __rsa_be(__modpow(c, __bi_be(parsed[1]), n), k);
    if (em[0] !== 0) return 4;
    const mgf1 = (seed, outLen) => {
      const parts = [];
      let got = 0, counter = 0;
      while (got < outLen) {
        const cbe = Uint8Array.of(counter >>> 24, counter >>> 16,
                                  counter >>> 8, counter);
        const h = __sha_digest(crypto, "sha256", __sig_cat(seed, cbe));
        parts.push(h); got += h.length; counter++;
      }
      return __sig_cat.apply(null, parts).subarray(0, outLen);
    };
    const xor = (a, b) => {
      const o = new Uint8Array(a.length);
      for (let i = 0; i < a.length; i++) o[i] = a[i] ^ b[i];
      return o;
    };
    const maskedSeed = em.subarray(1, 33);
    const maskedDb = em.subarray(33);
    const seed = xor(maskedSeed, mgf1(maskedDb, 32));
    const db = xor(maskedDb, mgf1(seed, k - 33));
    if (!__rsa_eq(db.subarray(0, 32),
                  __sha_digest(crypto, "sha256", __bytes(label, llen))))
      return 4;
    let sep = -1, bad = false;
    for (let i = 32; i < db.length; i++) {
      if (sep < 0) {
        if (db[i] === 1) sep = i;
        else if (db[i] !== 0) bad = true;
      }
    }
    if (bad || sep < 0) return 4;
    return __x509_write_out(out, cap, outlen, db.subarray(sep + 1));
  } catch (e) { return 1; }
}
function __rsa_generate_keypair(bits, pubOut, pubCap, pubLen, privOut,
                                privCap, privLen) {
  if (Math.trunc(pubLen) === 0 || Math.trunc(privLen) === 0) return 1;
  __store(Math.trunc(pubLen), "u64", 0);
  __store(Math.trunc(privLen), "u64", 0);
  bits = Math.trunc(bits);
  if (bits < 1024 || bits > 4096 || bits % 2 !== 0) return 1;
  const crypto = __sig_crypto("sa_rsa_generate_keypair");
  try {
    const kp = crypto.generateKeyPairSync("rsa",
      { modulusLength: bits, publicExponent: 65537 });
    const spki = new Uint8Array(
      kp.publicKey.export({ type: "spki", format: "der" }));
    const pkcs8 = new Uint8Array(
      kp.privateKey.export({ type: "pkcs8", format: "der" }));
    __store(Math.trunc(pubLen), "u64", spki.length);
    __store(Math.trunc(privLen), "u64", pkcs8.length);
    if (spki.length > Math.trunc(pubCap)
        || pkcs8.length > Math.trunc(privCap)) return 9;
    if (Math.trunc(pubOut) === 0 || Math.trunc(privOut) === 0) return 1;
    __crypto_write(pubOut, spki);
    __crypto_write(privOut, pkcs8);
    return 0;
  } catch (e) { return 5; }
}
function __rsa_jwk_to_spki(nPtr, nLen, ePtr, eLen, out, cap, outlen) {
  nLen = Math.trunc(nLen); eLen = Math.trunc(eLen);
  if (nLen < 0 || eLen < 0
      || (nLen > 0 && Math.trunc(nPtr) === 0)
      || (eLen > 0 && Math.trunc(ePtr) === 0)
      || Math.trunc(outlen) === 0) return 1;
  try {
    const nRaw = __rsa_b64url_dec(__bytes(nPtr, nLen));
    const eRaw = __rsa_b64url_dec(__bytes(ePtr, eLen));
    if (!nRaw || !eRaw || nRaw.length === 0 || eRaw.length === 0)
      return 1;
    const pkcs1 = __rsa_der_tlv(0x30, __sig_cat(
      __rsa_der_tlv(0x02, __rsa_der_int_content(nRaw)),
      __rsa_der_tlv(0x02, __rsa_der_int_content(eRaw))));
    const alg = __rsa_der_tlv(0x30, __sig_cat(
      __rsa_der_tlv(0x06, new Uint8Array(__oid_rsa)),
      __rsa_der_tlv(0x05, new Uint8Array(0))));
    const spki = __rsa_der_tlv(0x30, __sig_cat(alg,
      __rsa_der_tlv(0x03, __sig_cat(Uint8Array.of(0), pkcs1))));
    return __x509_write_out(out, cap, outlen, spki);
  } catch (e) { return 1; }
}
function __rsa_spki_to_jwk(der, dlen, out, cap, outlen) {
  dlen = Math.trunc(dlen);
  if (dlen < 0 || (dlen > 0 && Math.trunc(der) === 0)
      || Math.trunc(outlen) === 0) return 1;
  try {
    const parsed = __rsa_parse_public(__bytes(der, dlen));
    if (!parsed) return 1;
    const json = "{\"kty\":\"RSA\",\"n\":\""
      + __rsa_b64url_enc(parsed[0]) + "\",\"e\":\""
      + __rsa_b64url_enc(parsed[1]) + "\"}";
    return __x509_write_out(out, cap, outlen, __encoder.encode(json));
  } catch (e) { return 1; }
}
/* Keyring surface (sa_keyring_*): the honest probe surface, like
   the ASM backend -- JS has no libsecret dlopen, so available is
   0 and set/get/remove return ERR_UNSUPPORTED 8 after the
   interpreter's argument validation in sci's order (set: key or
   secret null or key_len 0 is 1 before the availability probe;
   get: out_len null is 1, out_len zeroed, then key null/len 0
   is 1; remove: key null/len 0 is 1).  On a host without
   libsecret the interpreter returns exactly these codes. */
function __keyring_available() { return 0; }
function __keyring_set(col, colLen, key, keyLen, secret, secretLen) {
  if (Math.trunc(key) === 0 || Math.trunc(secret) === 0
      || Math.trunc(keyLen) === 0) return 1;
  return 8;
}
function __keyring_get(key, keyLen, out, cap, outLen) {
  if (Math.trunc(outLen) === 0) return 1;
  __store(Math.trunc(outLen), "u64", 0);
  if (Math.trunc(key) === 0 || Math.trunc(keyLen) === 0) return 1;
  return 8;
}
function __keyring_remove(key, keyLen) {
  if (Math.trunc(key) === 0 || Math.trunc(keyLen) === 0) return 1;
  return 8;
}
/* Growvec surface (sa_growvec_*), mirroring the interpreter:
   32-byte header [data_ptr, len, capacity, reserved_bytes];
   capacity is the reservation in elements (max_elems 0 means
   1048576), reserved is the reservation rounded up to 4096
   (4096 minimum); push/extend past the reservation panic 1215,
   reservation overflow panics 1216. */
function __growvec_new(elemSize, maxElems) {
  elemSize = Math.trunc(elemSize); maxElems = Math.trunc(maxElems);
  const effMax = maxElems === 0 ? 1048576 : maxElems;
  /* The interpreter compares against OCaml's 63-bit
     Int64.to_int (Int64.max_int / elem_size), which wraps to -1
     for elem_size 1, so new(1, _) always panics 1216 there;
     mirror that exactly. */
  const lim = elemSize === 1 ? -1
    : Math.floor(9223372036854775807 / elemSize);
  if (elemSize > 0 && effMax > lim)
    __panic(1216, "growvec reservation overflow");
  const raw = effMax * elemSize;
  let rsv = Math.ceil(raw / 4096) * 4096;
  if (rsv === 0) rsv = 4096;
  const data = __alloc(Math.max(1, rsv));
  __mem.fill(0, data, data + Math.max(0, rsv));
  const gv = __alloc(32);
  __store(gv, "ptr", data);
  __store(gv + 8, "u64", 0);
  __store(gv + 16, "u64", effMax);
  __store(gv + 24, "u64", rsv);
  return gv;
}
function __growvec_len(gv) { return __load(Math.trunc(gv) + 8, "u64"); }
function __growvec_reserved(gv) { return __load(Math.trunc(gv) + 24, "u64"); }
function __growvec_capacity(gv) { return __load(Math.trunc(gv) + 16, "u64"); }
function __growvec_is_empty(gv) {
  return __load(Math.trunc(gv) + 8, "u64") === 0 ? 1 : 0;
}
function __growvec_data_ptr(gv) { return __load(Math.trunc(gv), "ptr"); }
function __growvec_push(gv, value, elemSize) {
  gv = Math.trunc(gv); elemSize = Math.trunc(elemSize);
  const len = __load(gv + 8, "u64");
  const cap = __load(gv + 16, "u64");
  if (len >= cap) __panic(1215, "growvec push exceeds reservation");
  const base = __load(gv, "ptr");
  const ty = elemSize === 1 ? "u8" : elemSize === 2 ? "u16"
    : elemSize === 4 ? "u32" : "u64";
  __store(base + len * elemSize, ty, value);
  __store(gv + 8, "u64", len + 1);
  return gv;
}
function __growvec_extend(gv, slice, elemSize) {
  gv = Math.trunc(gv); slice = Math.trunc(slice);
  elemSize = Math.trunc(elemSize);
  const addLen = __load(slice + 8, "u64");
  if (addLen !== 0) {
    const len = __load(gv + 8, "u64");
    const cap = __load(gv + 16, "u64");
    /* Interpreter: len > Int64.to_int Int64.max_int - add_len,
       and Int64.to_int Int64.max_int is -1 in OCaml's 63-bit
       int, so any nonzero add_len panics 1216 there; mirror. */
    if (addLen < 0 || len > -1 - addLen)
      __panic(1216, "growvec extend overflow");
    const needed = len + addLen;
    if (needed > cap)
      __panic(1215, "growvec extend exceeds reservation");
    const base = __load(gv, "ptr");
    const src = __load(slice, "ptr");
    const count = addLen * elemSize;
    if (count > 0)
      __mem.copyWithin(base + len * elemSize, src, src + count);
    __store(gv + 8, "u64", needed);
  }
  return gv;
}
function __growvec_free(gv) { return 0; }
/* Small surfaces: sa_assert_eq_i64[_at], sa_esc_html,
   sa_deno_btoa/atob/random_uuid, sa_b64dec[_simd],
   sa_hexdec[_simd], and the sa_chan_* channel surface.
   All mirror the interpreter exactly, quirks included:
   b64dec is the lenient stop-at-first-non-alphabet decoder
   (partial tail group of 2/3 chars yields 1/2 bytes, a null
   out pointer still returns the decoded length), hexdec and
   esc_html return 0 on null in/out with nonzero length,
   deno atob is the strict multiple-of-4 decoder (invalid
   input is handle 0), random_uuid is a v4 uuid fmt handle.
   Channels are single-threaded queues of 16-byte value pairs
   with handles from the interpreter's shared next_handle
   counter (starting at 100000): capacity is recorded but
   never enforced, recv on an empty channel stores a zero
   pair with closed=1 whether or not it was closed, send on
   a closed channel panics 109, unknown handles auto-create
   on send/recv/select (chan_of) but report 3 from len/cap/
   close/destroy, select takes the first ready case (send
   cases are always ready and skip the closed check), a
   default case stores index -1, and no ready case without
   a default returns 1073741824. */
function __assert_eq(actual, expected, code) {
  if (Math.trunc(actual) !== Math.trunc(expected))
    __panic(Math.trunc(code), "assert_eq");
  return 0;
}
function __b64_encode(bytes) {
  const table =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  let out = "";
  for (let i = 0; i < bytes.length; i += 3) {
    const b0 = bytes[i];
    const b1 = i + 1 < bytes.length ? bytes[i + 1] : 0;
    const b2 = i + 2 < bytes.length ? bytes[i + 2] : 0;
    out += table[b0 >> 2];
    out += table[((b0 & 3) << 4) | (b1 >> 4)];
    out += i + 1 < bytes.length
      ? table[((b1 & 15) << 2) | (b2 >> 6)] : "=";
    out += i + 2 < bytes.length ? table[b2 & 63] : "=";
  }
  return out;
}
function __deno_btoa(ptr, len) {
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0)
    throw new Error("sa-js: sa_deno_btoa null pointer");
  return __fmt_text(__b64_encode(__bytes(ptr, len)));
}
function __deno_atob(ptr, len) {
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0)
    throw new Error("sa-js: sa_deno_atob null pointer");
  try { return __fmt_new(__b64_decode_strict(__bytes(ptr, len))); }
  catch (e) { return 0; }
}
function __deno_random_uuid() {
  try {
    const raw = new Uint8Array(16);
    const crypto = __node_crypto();
    if (crypto) raw.set(crypto.randomBytes(16));
    else globalThis.crypto.getRandomValues(raw);
    raw[6] = (raw[6] & 0x0f) | 0x40;
    raw[8] = (raw[8] & 0x3f) | 0x80;
    let hex = "";
    for (let i = 0; i < 16; i++)
      hex += raw[i].toString(16).padStart(2, "0");
    return __fmt_text(hex.slice(0, 8) + "-" + hex.slice(8, 12)
      + "-" + hex.slice(12, 16) + "-" + hex.slice(16, 20)
      + "-" + hex.slice(20, 32));
  } catch (e) { return 0; }
}
function __b64dec(ptr, len, out) {
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0)
    throw new Error("sa-js: sa_b64dec null pointer");
  const data = __bytes(ptr, len);
  const val = function (c) {
    if (c >= 65 && c <= 90) return c - 65;
    if (c >= 97 && c <= 122) return c - 71;
    if (c >= 48 && c <= 57) return c + 4;
    if (c === 43) return 62;
    if (c === 47) return 63;
    return -1;
  };
  const bytes = [];
  let acc = 0, nch = 0;
  for (let i = 0; i < data.length; i++) {
    const v = val(data[i]);
    if (v < 0) break;
    acc = (acc << 6) | v;
    nch++;
    if (nch === 4) {
      bytes.push((acc >> 16) & 255, (acc >> 8) & 255, acc & 255);
      acc = 0; nch = 0;
    }
  }
  if (nch === 2) bytes.push((acc >> 4) & 255);
  else if (nch === 3)
    bytes.push((acc >> 10) & 255, (acc >> 2) & 255);
  if (Math.trunc(out) !== 0 && bytes.length > 0)
    __mem.set(Uint8Array.from(bytes), Math.trunc(out));
  return bytes.length;
}
function __hexdec(ptr, len, out) {
  try {
    len = Math.trunc(len);
    if (len > 0 && Math.trunc(ptr) === 0) return 0;
    if (len > 0 && Math.trunc(out) === 0) return 0;
    const data = __bytes(ptr, len);
    const nib = function (c) {
      if (c >= 48 && c <= 57) return c - 48;
      if (c >= 97 && c <= 102) return c - 87;
      if (c >= 65 && c <= 70) return c - 55;
      return -1;
    };
    const bytes = [];
    for (let i = 0; i + 2 <= data.length; i += 2) {
      const hi = nib(data[i]), lo = nib(data[i + 1]);
      if (hi < 0 || lo < 0) break;
      bytes.push((hi << 4) | lo);
    }
    if (bytes.length > 0)
      __mem.set(Uint8Array.from(bytes), Math.trunc(out));
    return bytes.length;
  } catch (e) { return 0; }
}
function __esc_html(ptr, len, out) {
  try {
    len = Math.trunc(len);
    if (len > 0 && Math.trunc(ptr) === 0) return 0;
    if (len > 0 && Math.trunc(out) === 0) return 0;
    const data = __bytes(ptr, len);
    const parts = [];
    let total = 0;
    for (let i = 0; i < data.length; i++) {
      const c = data[i];
      const esc = c === 60 ? "&lt;" : c === 62 ? "&gt;"
        : c === 38 ? "&amp;" : c === 34 ? "&quot;"
        : c === 39 ? "&#39;" : null;
      if (esc) {
        const b = __encoder.encode(esc);
        parts.push(b); total += b.length;
      } else { parts.push(Uint8Array.of(c)); total += 1; }
    }
    if (total > 0) {
      let p = Math.trunc(out);
      for (const b of parts) { __mem.set(b, p); p += b.length; }
    }
    return total;
  } catch (e) { return 0; }
}
let __next_handle = 100000;
const __chans = new Map();
const __chan_caps = new Map();
const __chan_closed = new Set();
function __chan_of(h) {
  let q = __chans.get(h);
  if (!q) { q = []; __chans.set(h, q); }
  return q;
}
function __chan_make(cap, out) {
  const h = __next_handle++;
  __chans.set(h, []);
  __chan_closed.delete(h);
  __chan_caps.set(h, Math.trunc(cap));
  __store(Math.trunc(out), "u64", h);
  return 0;
}
function __chan_send(h, vp) {
  h = Math.trunc(h); vp = Math.trunc(vp);
  if (__chan_closed.has(h))
    __panic(109, "sa_task: send on closed channel");
  const v = __load(vp, "u64");
  const second = __load(vp + 8, "u64");
  __chan_of(h).push([v, second]);
  return 0;
}
function __chan_recv(h, outv, outc) {
  h = Math.trunc(h); outv = Math.trunc(outv); outc = Math.trunc(outc);
  const q = __chan_of(h);
  if (q.length === 0) {
    __store(outv, "u64", 0);
    __store(outv + 8, "u64", 0);
    __store(outc, "u64", 1);
  } else {
    const pair = q.shift();
    __store(outv, "u64", pair[0]);
    __store(outv + 8, "u64", pair[1]);
    __store(outc, "u64", 0);
  }
  return 0;
}
function __chan_len(h, out) {
  const q = __chans.get(Math.trunc(h));
  if (!q) return 3;
  __store(Math.trunc(out), "u64", q.length);
  return 0;
}
function __chan_cap(h, out) {
  h = Math.trunc(h);
  if (!__chan_caps.has(h)) return 3;
  __store(Math.trunc(out), "u64", __chan_caps.get(h));
  return 0;
}
function __chan_destroy(h) {
  h = Math.trunc(h);
  if (h === 0) return 1;
  if (!__chans.has(h)) return 3;
  __chans.delete(h);
  __chan_caps.delete(h);
  __chan_closed.delete(h);
  return 0;
}
function __chan_close(h) {
  h = Math.trunc(h);
  if (h === 0) return 1;
  if (!__chans.has(h)) return 3;
  __chan_closed.add(h);
  return 0;
}
function __chan_select(cases, ops, slots, count, hasDefault, unused,
                       outIndex, outClosed) {
  cases = Math.trunc(cases); ops = Math.trunc(ops);
  slots = Math.trunc(slots); count = Math.trunc(count);
  let chosen = -1;
  for (let i = 0; i < count; i++) {
    const ch = Math.trunc(__load(cases + i * 8, "u64"));
    const op = __load(ops + i * 4, "u32");
    const q = __chan_of(ch);
    if (op === 0) {
      if (q.length > 0) {
        const pair = q.shift();
        __store(slots + i * 16, "u64", pair[0]);
        __store(slots + i * 16 + 8, "u64", pair[1]);
        chosen = i;
        break;
      }
    } else {
      const v = __load(slots + i * 16, "u64");
      const second = __load(slots + i * 16 + 8, "u64");
      q.push([v, second]);
      chosen = i;
      break;
    }
  }
  if (chosen >= 0) {
    __store(Math.trunc(outIndex), "i64", chosen);
    __store(Math.trunc(outClosed), "u64", 0);
    return 0;
  }
  if (Math.trunc(hasDefault) !== 0) {
    __store(Math.trunc(outIndex), "i64", -1);
    return 0;
  }
  return 1073741824;
}
/* Sync surface (sa_sync_*) and substring search
   (sa_mfind_u8/u32), mirroring the interpreter's
   single-threaded semantics.  Handles come from the same
   shared next_handle counter as channels.  Mutex lock/unlock
   auto-create unknown handles and always return 0 (locking a
   locked mutex is a no-op set, never a block); try_lock
   stores a u32 acquired flag.  Rwlock state is a reader
   count with -1 for the writer: rlock is a no-op under the
   writer, runlock a no-op at 0 or under the writer, lock
   forces -1 even with readers, unlock forces 0, and every
   op on an unknown handle returns 3 without creating it.
   Waitgroup counts floor at 0, add auto-creates an unknown
   handle, done/wait on an unknown handle are no-ops (done
   does not create), and wait never blocks.  Once_do marks
   the once done before validating the entry, so a bad entry
   returns 2 and still consumes the once; an unknown handle
   returns 3 and an already-done once returns 0 without
   looking at the entry.  Destroy returns 1 for handle 0
   (even if an auto-created entry exists for it), removes
   the handle from all four tables, and returns 3 when no
   table holds it.  mfind_u8 returns the first index or the
   haystack length when absent: an empty needle matches at
   0, a needle longer than the haystack or a null needle
   returns the haystack length, a null haystack with nonzero
   length returns that length, and negative lengths read as
   empty.  mfind_u32 is the same over little-endian u32
   words with the needle masked to 32 bits; a null data
   pointer with nonzero count returns the count and a
   negative count returns itself. */
const __mutexes = new Map();
const __rwlocks = new Map();
const __onces = new Map();
const __waitgroups = new Map();
function __sync_mutex_new(out) {
  const h = __next_handle++;
  __mutexes.set(h, false);
  __store(Math.trunc(out), "u64", h);
  return 0;
}
function __sync_mutex_lock(h) {
  __mutexes.set(Math.trunc(h), true);
  return 0;
}
function __sync_mutex_unlock(h) {
  __mutexes.set(Math.trunc(h), false);
  return 0;
}
function __sync_mutex_try_lock(h, out) {
  h = Math.trunc(h);
  if (__mutexes.get(h)) {
    __store(Math.trunc(out), "u32", 0);
    return 0;
  }
  __mutexes.set(h, true);
  __store(Math.trunc(out), "u32", 1);
  return 0;
}
function __sync_rwlock_new(out) {
  const h = __next_handle++;
  __rwlocks.set(h, 0);
  __store(Math.trunc(out), "u64", h);
  return 0;
}
function __sync_rwlock_rlock(h) {
  h = Math.trunc(h);
  if (!__rwlocks.has(h)) return 3;
  const r = __rwlocks.get(h);
  if (r >= 0) __rwlocks.set(h, r + 1);
  return 0;
}
function __sync_rwlock_runlock(h) {
  h = Math.trunc(h);
  if (!__rwlocks.has(h)) return 3;
  const r = __rwlocks.get(h);
  if (r > 0) __rwlocks.set(h, r - 1);
  return 0;
}
function __sync_rwlock_lock(h) {
  h = Math.trunc(h);
  if (!__rwlocks.has(h)) return 3;
  __rwlocks.set(h, -1);
  return 0;
}
function __sync_rwlock_unlock(h) {
  h = Math.trunc(h);
  if (!__rwlocks.has(h)) return 3;
  __rwlocks.set(h, 0);
  return 0;
}
function __sync_once_new(out) {
  const h = __next_handle++;
  __onces.set(h, false);
  __store(Math.trunc(out), "u64", h);
  return 0;
}
function __sync_once_do(h, entry, arg) {
  h = Math.trunc(h);
  if (!__onces.has(h)) return 3;
  if (__onces.get(h)) return 0;
  __onces.set(h, true);
  const f = __fns[Math.trunc(entry) - 1];
  if (!f) return 2;
  f(arg);
  return 0;
}
function __sync_waitgroup_new(out) {
  const h = __next_handle++;
  __waitgroups.set(h, 0);
  __store(Math.trunc(out), "u64", h);
  return 0;
}
function __sync_waitgroup_add(h, delta) {
  h = Math.trunc(h);
  const cur = __waitgroups.has(h) ? __waitgroups.get(h) : 0;
  __waitgroups.set(h, Math.max(0, cur + Math.trunc(delta)));
  return 0;
}
function __sync_waitgroup_done(h) {
  h = Math.trunc(h);
  if (__waitgroups.has(h))
    __waitgroups.set(h, Math.max(0, __waitgroups.get(h) - 1));
  return 0;
}
function __sync_waitgroup_wait(h) { return 0; }
function __sync_destroy(h) {
  h = Math.trunc(h);
  if (h === 0) return 1;
  if (__mutexes.has(h) || __rwlocks.has(h) || __onces.has(h)
      || __waitgroups.has(h)) {
    __mutexes.delete(h);
    __rwlocks.delete(h);
    __onces.delete(h);
    __waitgroups.delete(h);
    return 0;
  }
  return 3;
}
function __mfind_u8(hay, hlen, ndl, nlen) {
  hlen = Math.trunc(hlen);
  nlen = Math.trunc(nlen);
  try {
    if (hlen > 0 && Math.trunc(hay) === 0) return hlen;
    const h = __bytes(hay, hlen);
    if (nlen === 0) return 0;
    if (nlen > h.length) return h.length;
    if (nlen > 0 && Math.trunc(ndl) === 0) return h.length;
    const n = __bytes(ndl, nlen);
    if (n.length === 0) return 0;
    for (let i = 0; i + n.length <= h.length; i++) {
      let ok = true;
      for (let j = 0; j < n.length; j++)
        if (h[i + j] !== n[j]) { ok = false; break; }
      if (ok) return i;
    }
    return h.length;
  } catch (e) { return hlen; }
}
function __mfind_u32(data, cnt, needle) {
  cnt = Math.trunc(cnt);
  needle = Math.trunc(needle) >>> 0;
  try {
    if (cnt > 0 && Math.trunc(data) === 0) return cnt;
    const bytes = __bytes(data, cnt * 4);
    for (let i = 0; i < cnt; i++) {
      const w = (bytes[i * 4] | (bytes[i * 4 + 1] << 8)
        | (bytes[i * 4 + 2] << 16) | (bytes[i * 4 + 3] << 24)) >>> 0;
      if (w === needle) return i;
    }
    return cnt;
  } catch (e) { return cnt; }
}
/* Task surface (sa_task_*), mirroring the interpreter's
   synchronous model exactly: spawn allocates the handle
   from the shared next_handle counter, stores it to the
   out slot, runs the entry to completion, and only then
   marks the task done -- so arg-block writes are visible
   on return, a nested spawn takes the next handle, and
   monitoring the task from inside itself still reports 2
   (not done yet).  A non-function entry returns 2 with
   the out slot untouched and no handle consumed; the
   supervised sink/sink_ctx are ignored entirely, and an
   entry panic propagates with the handle consumed, the
   out slot stored, and the task never marked done.
   join/yield/deadlock_guard_arm always return 0 (join
   does not remove the done entry); detach removes it and
   a second detach (or an unknown handle) returns 2;
   current/live_count store u64 0; trap_info always
   returns 2 with its out slots untouched; monitor of a
   done task creates a cap-1 channel preloaded with the
   (handle, 0) pair, monitor of an unknown or detached
   handle stores 0 and returns 2; net_wait stores u32 0
   to the out slot first, then returns 1 for interest 0
   or bits outside 7 and 2 otherwise; sleep_ms over
   18446744073709 unsigned returns 1 without sleeping.
   Neither sleep sets sa_std_last_error, unlike the
   sa_time_* sleeps. */
const __tasks_done = new Set();
function __task_spawn(entry, arg, out) {
  const f = __fns[Math.trunc(entry) - 1];
  if (!f) return 2;
  const h = __next_handle++;
  __store(Math.trunc(out), "u64", h);
  f(arg);
  __tasks_done.add(h);
  return 0;
}
function __task_detach(h) {
  return __tasks_done.delete(Math.trunc(h)) ? 0 : 2;
}
function __task_store_zero(out) {
  __store(Math.trunc(out), "u64", 0);
  return 0;
}
function __task_monitor(h, out) {
  h = Math.trunc(h);
  out = Math.trunc(out);
  if (__tasks_done.has(h)) {
    const ch = __next_handle++;
    __chans.set(ch, [[h, 0]]);
    __chan_caps.set(ch, 1);
    __store(out, "u64", ch);
    return 0;
  }
  __store(out, "u64", 0);
  return 2;
}
function __task_net_wait(h, interest, timeout, out) {
  __store(Math.trunc(out), "u32", 0);
  interest = Math.trunc(interest);
  if (interest === 0 || (interest & ~7) !== 0) return 1;
  return 2;
}
function __task_sleep_ms(v) {
  if (v < 0 || v > 18446744073709) return 1;
  __sleep_ms_total(v);
  return 0;
}
function __task_sleep_ns(v) {
  __sleep_ms_total(__u(v) / 1000000);
  return 0;
}
/* Thread/coop/modstate/test/js small surfaces
   (sa_thread_*, pthread_spawn family, sa_coop_*,
   sa_modstate_*, sa_test_*, sa_js_*, ee_*), mirroring
   the interpreter.  Thread-local slots are stable 8-byte cells keyed by
   the i64 key (zeroed here; uninitialized in the
   interpreter); current_id is the
   pid.  pthread_spawn runs the entry synchronously and
   allocates the handle only after it returns, storing
   the entry's integer result (0 for a non-function
   entry, which still allocates; an entry panic
   propagates and consumes no handle).
   raw_pthread_join zeroes its optional u32 out slot
   first, then reports 2 for a zero/unknown/already
   joined handle and removes the result on success;
   sa_pthread_join is a no-op 0 that keeps the result.
   as/into_pthread_t store the handle as u64 and report
   2 for handle 0.  coop take_result stores i32 0 and
   always returns 1; run_main runs a function entry
   synchronously, ignoring a non-function; finish is 0.
   modstate is a plain map defaulting to 0.  debug_i64
   records (name, value) into a 16-entry ring and
   swallows bad pointers.  Callbacks and event emitters
   share the next_handle counter: ee_on prepends, so
   ee_emit queues matching listeners in reverse
   registration order and counts only those whose
   callback is still registered; callback_poll on an
   empty queue returns 0 with its slots untouched,
   otherwise it stores the queued function, u64 1 and
   the f64 argument; value_release removes the handle
   from the string/listener/callback tables and always
   returns 0.  A null out slot where the interpreter
   would store through it throws, like its
   store-to-non-pointer error. */
const __modstate = new Map();
const __tl_cells = new Map();
const __thread_results = new Map();
const __cb_handles = new Map();
const __cb_queue = [];
const __ee_listeners = new Map();
const __str_handles = new Map();
let __td_scalars = [];
function __store_out(out, ty, v) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, ty, v);
}
function __thread_local_supported(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u32", 1);
  return 0;
}
function __thread_local_slot(key) {
  key = Math.trunc(key);
  let p = __tl_cells.get(key);
  if (p === undefined) {
    p = __alloc(8);
    __mem.fill(0, p, p + 8);
    __tl_cells.set(key, p);
  }
  return p;
}
function __thread_current_id() {
  return (typeof process !== "undefined" && process.pid)
    ? process.pid : 1;
}
function __thread_pthread_t(h, out) {
  h = Math.trunc(h);
  __store_out(out, "u64", h);
  return h === 0 ? 2 : 0;
}
function __entry_result(r) {
  if (Array.isArray(r)) r = r[1];
  return typeof r === "number" ? Math.trunc(r) : 0;
}
function __pthread_spawn(entry, arg) {
  const f = __fns[Math.trunc(entry) - 1];
  const result = f ? __entry_result(f(arg)) : 0;
  const h = __next_handle++;
  __thread_results.set(h, result);
  return h;
}
function __pthread_spawn_detached(entry, arg) {
  const f = __fns[Math.trunc(entry) - 1];
  if (f) f(arg);
  return 0;
}
function __thread_raw_join(raw, out, hasOut) {
  raw = Math.trunc(raw);
  if (hasOut) __store_out(out, "u32", 0);
  if (raw === 0) return 2;
  if (!__thread_results.has(raw)) return 2;
  const result = __thread_results.get(raw);
  if (hasOut) __store_out(out, "u32", result);
  __thread_results.delete(raw);
  return 0;
}
function __coop_take_result(out) {
  __store_out(out, "i32", 0);
  return 1;
}
function __coop_run_main(entry, arg) {
  const f = __fns[Math.trunc(entry) - 1];
  if (f) f(arg);
  return 0;
}
function __modstate_get(key) {
  const v = __modstate.get(Math.trunc(key));
  return v === undefined ? 0 : v;
}
function __modstate_set(key, v) {
  __modstate.set(Math.trunc(key), Math.trunc(v));
  return 0;
}
function __test_debug_i64(ptr, len, v) {
  try {
    len = Math.trunc(len);
    if (len > 0 && Math.trunc(ptr) === 0)
      throw new Error("sa-js: expected pointer");
    const name = __decoder.decode(__bytes(ptr, len));
    __td_scalars.unshift([name, Math.trunc(v)]);
    if (__td_scalars.length > 16) __td_scalars.length = 16;
  } catch (e) { /* swallowed, as in the interpreter */ }
  return 0;
}
function __event_name(ptr, len) {
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0)
    throw new Error("sa-js: expected pointer");
  const b = __bytes(ptr, len);
  let s = "";
  for (let i = 0; i < b.length; i += 8192)
    s += String.fromCharCode.apply(null, b.subarray(i, i + 8192));
  return s;
}
function __ee_new() {
  const h = __next_handle++;
  __str_handles.set(h, "");
  __ee_listeners.set(h, []);
  return h;
}
function __ee_on(self, ptr, len, cb) {
  self = Math.trunc(self);
  const ev = __event_name(ptr, len);
  let cur = __ee_listeners.get(self);
  if (!cur) { cur = []; __ee_listeners.set(self, cur); }
  cur.unshift([ev, Math.trunc(cb)]);
  return self;
}
function __ee_emit(self, ptr, len, arg) {
  const ev = __event_name(ptr, len);
  const listeners = __ee_listeners.get(Math.trunc(self)) || [];
  let fired = 0;
  for (const pair of listeners) {
    if (pair[0] !== ev) continue;
    if (__cb_handles.has(pair[1])) {
      __cb_queue.push([__cb_handles.get(pair[1]), arg]);
      fired++;
    }
  }
  return fired;
}
function __js_make_callback(entry) {
  const h = __next_handle++;
  __cb_handles.set(h, Math.trunc(entry));
  return h;
}
function __js_callback_poll(outFn, outFlag, outArg) {
  if (__cb_queue.length === 0) return 0;
  const pair = __cb_queue.shift();
  __store_out(outFn, "ptr", pair[0]);
  __store_out(outFlag, "u64", 1);
  __store_out(outArg, "f64", pair[1]);
  return 1;
}
function __js_value_release(h) {
  h = Math.trunc(h);
  __str_handles.delete(h);
  __ee_listeners.delete(h);
  __cb_handles.delete(h);
  return 0;
}

/* npm/os/ui/dl/fd/sqlite/signal canned-compat pack,
   mirroring the interpreter's stub externs.  fd_open and
   fd_read always report 3, fd_close 0, signal is the
   identity on its first argument, sqlite3_prepare and
   sqlite3_finalize report 0 and sqlite3_step 1, dlopen
   and dlsym hand out a fresh zeroed 8-byte block (the
   interpreter allocates a new block per call) and
   dlclose reports 0.  npm_totalmem reads MemTotal from
   /proc/meminfo and converts kB to bytes, falling back
   to 1 GiB on any failure exactly as the interpreter;
   npm_parallelism counts "processor" lines in
   /proc/cpuinfo, falling back to 1.  npm_isabs (and the
   _ns_ twin) looks only at the first byte when the
   length is positive; a null pointer with a positive
   length throws like the interpreter's expected-pointer
   error.  npm_iseq (and twin) short-circuits unequal
   lengths without reading either side, and equal
   non-positive lengths are equal without reading.
   os_user_info allocates from the shared next_handle
   counter and stores the login name in the shared
   string table; node has no getlogin, so the name is a
   best-effort utmp lookup for the controlling tty and
   otherwise "user", the interpreter's own fallback when
   getlogin fails (no tty/utmp entry).  ui_username
   stores the u64 length before the cap check (a null
   out slot throws), returns 1 when cap is below the
   length, copies only through a non-null buffer (the
   interpreter silently skips an undecodable buffer),
   and reads unknown handles as "user". */
function __dl_block() {
  const p = __alloc(8);
  __mem.fill(0, p, p + 8);
  return p;
}
function __npm_totalmem() {
  try {
    const fs = __node_fs();
    if (fs) {
      const txt = fs.readFileSync("/proc/meminfo", "utf8");
      for (const line of txt.split("\n")) {
        if (line.startsWith("MemTotal:")) {
          const parts = line.split(" ").filter(x => x !== "");
          const kb = parts.length >= 2 ? parseInt(parts[1], 10) : NaN;
          if (!Number.isFinite(kb)) return 1073741824;
          return kb * 1024;
        }
      }
    }
  } catch (e) { /* fall through to the 1 GiB fallback */ }
  return 1073741824;
}
function __npm_parallelism() {
  try {
    const fs = __node_fs();
    if (fs) {
      const txt = fs.readFileSync("/proc/cpuinfo", "utf8");
      let n = 0;
      for (const line of txt.split("\n"))
        if (line.startsWith("processor")) n++;
      return n > 0 ? n : 1;
    }
  } catch (e) { /* fall through */ }
  return 1;
}
function __npm_bytes(ptr, len) {
  len = Math.trunc(len);
  if (len <= 0) return new Uint8Array(0);
  if (Math.trunc(ptr) === 0)
    throw new Error("sa-js: expected pointer");
  return __bytes(ptr, len);
}
function __npm_isabs(ptr, len) {
  if (Math.trunc(len) <= 0) return 0;
  return __npm_bytes(ptr, 1)[0] === 47 ? 1 : 0;
}
function __npm_iseq(a, alen, b, blen) {
  alen = Math.trunc(alen);
  blen = Math.trunc(blen);
  if (alen !== blen) return 0;
  const x = __npm_bytes(a, alen);
  const y = __npm_bytes(b, blen);
  for (let i = 0; i < x.length; i++)
    if (x[i] !== y[i]) return 0;
  return 1;
}
function __login_name() {
  try {
    const fs = __node_fs();
    if (fs && typeof process !== "undefined" && process.stdin
        && process.stdin.isTTY) {
      const tty = fs.readlinkSync("/proc/self/fd/0")
        .replace(/^\/dev\//, "");
      const utmp = fs.readFileSync("/run/utmp");
      const field = (off, width) => {
        let end = off;
        while (end < off + width && utmp[end] !== 0) end++;
        return utmp.toString("utf8", off, end);
      };
      for (let off = 0; off + 384 <= utmp.length; off += 384) {
        if (utmp.readInt32LE(off) === 7
            && field(off + 8, 32) === tty) {
          const user = field(off + 44, 32);
          if (user) return user;
        }
      }
    }
  } catch (e) { /* fall through to the fallback */ }
  return "user";
}
function __os_user_info() {
  const h = __next_handle++;
  __str_handles.set(h, __login_name());
  return h;
}
function __ui_username(self, buf, cap, outLen) {
  const uname = __str_handles.has(Math.trunc(self))
    ? __str_handles.get(Math.trunc(self)) : "user";
  const bytes = __encoder.encode(uname);
  __store_out(outLen, "u64", bytes.length);
  if (Math.trunc(cap) < bytes.length) return 1;
  if (Math.trunc(buf) > 0) __mem.set(bytes, Math.trunc(buf));
  return 0;
}
/* Term/fd/pidfd surfaces (sa_term_*, sa_std_fd_*,
   sa_std_pidfd_*), mirroring the interpreter.  Term handles
   1/2/3 name stdin/stdout/stderr, other handles resolve
   through the fs file table; epoll and raw-mode session
   handles come from the shared next_handle counter.
   raw_enter on a non-tty returns 8, on a closed fd 2, with
   a null out pointer 1 (out zeroed before the handle
   check); raw mode itself is only reachable through
   process.stdin.setRawMode, so a tty on any other fd
   returns 6 where the interpreter would succeed.
   winsize reads LINES/COLUMNS from the environment exactly
   like the interpreter (not the ioctl), defaulting to
   24x80, stores u16 rows/cols, and returns 8 off-tty.
   epoll_ctl validates op/events before the epoll handle,
   then the target fd: add-existing 11, mod/del-missing 3.
   epoll_wait zeroes out_count before the max_events and
   handle checks, writes 16-byte {u32 events, u32 pad,
   u64 data} entries capped at max_events, and performs a
   real select(2) via a python3 helper inheriting the
   target fds (node has no synchronous select); a select
   error yields zero ready entries, as in the interpreter,
   and without python3 it falls back to a regular-file/
   character-device readiness heuristic plus a sleep.
   Ready-entry order is table order, which may differ from
   the interpreter's hash order when several are ready.
   Fd dup has no node equivalent either: it reopens
   /proc/self/fd/N with the access mode and append flag
   from fdinfo, so the new fd is an independent open file
   description (socket fds and O_PATH fds fail with 6
   where the interpreter's dup succeeds); the logical
   offset is linked to the source entry so reads/writes
   through either handle advance both, mirroring the
   shared offset.  from_raw wraps the raw fd unchecked
   (negative is 2), into_raw/as_raw store i32 -1 first and
   report 2 for unknown handles, close_raw ignores close
   errors and returns 1 only for a negative fd, and
   is_terminal looks in the fs table only.  Pidfd handles
   map to process handles (fd dup/from_raw propagate pidfd
   entries); the process surface below fills the tables. */
const __term_sessions = new Map();
const __epolls = new Map();
const __pidfds = new Map();
const __procs = new Map();
const __fd_pos = new Map();
let __tty = undefined;
function __node_tty() {
  if (__tty !== undefined) return __tty;
  __tty = null;
  try {
    if (typeof process !== "undefined" && process.getBuiltinModule)
      __tty = process.getBuiltinModule("node:tty");
    else if (typeof require !== "undefined")
      __tty = require("node:tty");
  } catch (e) { __tty = null; }
  return __tty;
}
function __isatty(fd) {
  const tty = __node_tty();
  try { return !!(tty && tty.isatty(fd)); } catch (e) { return false; }
}
function __fdinfo(fd) {
  const fs = __node_fs();
  if (!fs) return null;
  try {
    const txt = fs.readFileSync("/proc/self/fdinfo/" + fd, "utf8");
    let pos = 0, flags = 0;
    for (const line of txt.split("\n")) {
      const m = /^(pos|flags):\s+([0-9]+)$/.exec(line.trim());
      if (m && m[1] === "pos") pos = Number(m[2]);
      if (m && m[1] === "flags") flags = parseInt(m[2], 8);
    }
    return { pos: pos, flags: flags };
  } catch (e) { return null; }
}
function __dup_fd(fd) {
  const fs = __node_fs();
  if (!fs) return -1;
  const info = __fdinfo(fd);
  let mode = fs.constants.O_RDWR;
  if (info) {
    mode = info.flags & 3;
    if (info.flags & 1024) mode |= fs.constants.O_APPEND;
  }
  try { return fs.openSync("/proc/self/fd/" + fd, mode); }
  catch (e) { return -1; }
}
function __entry_for_fd(fd) {
  /* latest entry wins: an fd number can be reused after
     an earlier entry's fd was closed under it */
  let found = null;
  for (const e of __fs_files.values()) if (e.fd === fd) found = e;
  return found;
}
function __alloc_fd_entry(fd, src) {
  const h = __fs_next++;
  const e = { fd: fd, path: "", pos: 0, append: false };
  const link = function (holder) {
    Object.defineProperty(e, "pos", {
      get: function () { return holder.pos; },
      set: function (v) { holder.pos = v; },
      enumerable: true, configurable: true });
  };
  if (src) {
    e.append = src.append;
    link(src);
  } else {
    const info = __fdinfo(fd);
    if (info) {
      e.pos = info.pos;
      e.append = (info.flags & 1024) !== 0;
    }
    const held = __fd_pos.get(fd);
    if (held) link(held);
  }
  __fs_files.set(h, e);
  return h;
}
function __fd_dup_raw(fdnum, out) {
  fdnum = Math.trunc(fdnum);
  __store(Math.trunc(out), "u64", 0);
  if (fdnum < 0) return 2;
  if (__net_synth.has(fdnum)) {
    const resp = __net_cmd("dup " + __net_synth.get(fdnum));
    if (!resp || !resp.startsWith("ok ")) return 6;
    const id2 = parseInt(resp.split(" ")[1], 10);
    const h = __fs_next++;
    __fs_files.set(h, { fd: __net_synth_fd(id2), netId: id2,
                        path: "", pos: 0, append: false });
    __store(Math.trunc(out), "u64", h);
    return 0;
  }
  if (__pidfds.has(fdnum) || __procs.has(fdnum)) {
    const ph = __pidfds.has(fdnum) ? __pidfds.get(fdnum) : fdnum;
    const pf = __fs_next++;
    __pidfds.set(pf, ph);
    __store(Math.trunc(out), "u64", pf);
    return 0;
  }
  const src = __entry_for_fd(fdnum);
  const fd2 = __dup_fd(fdnum);
  if (fd2 < 0) return 6;
  __store(Math.trunc(out), "u64", __alloc_fd_entry(fd2, src));
  return 0;
}
function __fd_from_raw(fdnum, out) {
  fdnum = Math.trunc(fdnum);
  __store(Math.trunc(out), "u64", 0);
  if (fdnum < 0) return 2;
  if (__net_synth.has(fdnum)) {
    const h = __fs_next++;
    __fs_files.set(h, { fd: fdnum, netId: __net_synth.get(fdnum),
                        path: "", pos: 0, append: false });
    __store(Math.trunc(out), "u64", h);
    return 0;
  }
  const h = __alloc_fd_entry(fdnum, __entry_for_fd(fdnum));
  if (__pidfds.has(fdnum)) __pidfds.set(h, __pidfds.get(fdnum));
  else if (__procs.has(fdnum)) __pidfds.set(h, fdnum);
  __store(Math.trunc(out), "u64", h);
  return 0;
}
function __fd_raw_common(h, out, remove) {
  h = Math.trunc(h);
  __store(Math.trunc(out), "i32", -1);
  if (__pidfds.has(h)) {
    __store(Math.trunc(out), "i32", __pidfds.get(h));
    return 0;
  }
  const e = __fs_files.get(h);
  if (e) {
    if (remove) {
      __fs_files.delete(h);
      __net_streams.delete(h);
      __net_listeners.delete(h);
      __net_udps.delete(h);
      if (e.netId === undefined) __fd_pos.set(e.fd, { pos: e.pos });
    }
    __store(Math.trunc(out), "i32", e.fd);
    return 0;
  }
  for (const table of [__net_streams, __net_listeners, __net_udps]) {
    if (table.has(h)) {
      const entry = table.get(h);
      if (remove) {
        __fs_files.delete(h);
        __net_streams.delete(h);
        __net_listeners.delete(h);
        __net_udps.delete(h);
      }
      __store(Math.trunc(out), "i32",
              typeof entry === "number"
                ? __net_synth_fd(entry) : entry.raw);
      return 0;
    }
  }
  return 2;
}
function __fd_close_raw(fdnum) {
  fdnum = Math.trunc(fdnum);
  if (fdnum < 0) return 1;
  if (__net_synth.has(fdnum)) {
    __net_cmd("close " + __net_synth.get(fdnum));
    return 0;
  }
  __fd_pos.delete(fdnum);
  const fs = __node_fs();
  if (fs) { try { fs.closeSync(fdnum); } catch (e) {} }
  return 0;
}
function __fd_is_terminal(h, out) {
  const e = __fs_files.get(Math.trunc(h));
  if (!e) return 2;
  __store(Math.trunc(out), "u64", __isatty(e.fd) ? 1 : 0);
  return 0;
}
function __fd_dup(h, out) {
  __store(Math.trunc(out), "u64", 0);
  const e = __fs_files.get(Math.trunc(h));
  if (!e) {
    for (const table of [__net_streams, __net_listeners, __net_udps]) {
      if (table.has(Math.trunc(h))) {
        const entry = table.get(Math.trunc(h));
        if (typeof entry === "number") {
          const resp = __net_cmd("dup " + entry);
          if (!resp || !resp.startsWith("ok ")) return 6;
          const id2 = parseInt(resp.split(" ")[1], 10);
          const h2 = __fs_next++;
          __fs_files.set(h2, { fd: __net_synth_fd(id2), netId: id2,
                               path: "", pos: 0, append: false });
          __store(Math.trunc(out), "u64", h2);
          return 0;
        }
        const fd2 = __dup_fd(entry.raw);
        if (fd2 < 0) return 6;
        __store(Math.trunc(out), "u64", __alloc_fd_entry(fd2, null));
        return 0;
      }
    }
    return 2;
  }
  if (e.netId !== undefined) {
    const resp = __net_cmd("dup " + e.netId);
    if (!resp || !resp.startsWith("ok ")) return 6;
    const id2 = parseInt(resp.split(" ")[1], 10);
    const h2 = __fs_next++;
    __fs_files.set(h2, { fd: __net_synth_fd(id2), netId: id2,
                         path: "", pos: 0, append: false });
    __store(Math.trunc(out), "u64", h2);
    return 0;
  }
  if (e.proc) {
    if (__proc_stream_dead(e)) return 6;
    __store(Math.trunc(out), "u64",
      __proc_stream_alloc(e.proc, e.which));
    return 0;
  }
  const fd2 = __dup_fd(e.fd);
  if (fd2 < 0) return 6;
  __store(Math.trunc(out), "u64", __alloc_fd_entry(fd2, e));
  return 0;
}
function __term_fd(h) {
  h = Math.trunc(h);
  if (h === 1) return 0;
  if (h === 2) return 1;
  if (h === 3) return 2;
  const e = __fs_files.get(h);
  return e ? e.fd : -1;
}
function __term_raw_enter(h, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(Math.trunc(out), "u64", 0);
  const fd = __term_fd(h);
  if (fd < 0) return 2;
  const fs = __node_fs();
  if (fs) {
    try { fs.fstatSync(fd); }
    catch (e) { return e && e.code === "EBADF" ? 2 : 6; }
  }
  if (!__isatty(fd)) return 8;
  if (fd === 0 && typeof process !== "undefined" && process.stdin
      && process.stdin.setRawMode) {
    try { process.stdin.setRawMode(true); } catch (e) { return 6; }
    const s = __next_handle++;
    __term_sessions.set(s, fd);
    __store(Math.trunc(out), "u64", s);
    return 0;
  }
  return 6;
}
function __term_raw_leave(h) {
  h = Math.trunc(h);
  if (!__term_sessions.has(h)) return 2;
  const fd = __term_sessions.get(h);
  __term_sessions.delete(h);
  if (fd === 0 && typeof process !== "undefined" && process.stdin
      && process.stdin.setRawMode) {
    try { process.stdin.setRawMode(false); } catch (e) { return 6; }
  }
  return 0;
}
function __ocaml_int_env(name, dflt) {
  const v = (typeof process !== "undefined" && process.env)
    ? process.env[name] : undefined;
  if (v === undefined) return dflt;
  const m = /^([+-]?)(0[xX][0-9a-fA-F_]+|0[oO][0-7_]+|0[bB][01_]+|[0-9][0-9_]*)$/
    .exec(v);
  if (!m) return dflt;
  const n = Number(m[2].replace(/_/g, ""));
  if (!isFinite(n)) return dflt;
  return m[1] === "-" ? -n : n;
}
function __term_winsize(h, out) {
  out = Math.trunc(out);
  if (out === 0) return 1;
  __store(out, "u64", 0);
  const fd = __term_fd(h);
  if (fd < 0) return 2;
  if (!__isatty(fd)) return 8;
  __store(out, "u16", __ocaml_int_env("LINES", 24));
  __store(out + 2, "u16", __ocaml_int_env("COLUMNS", 80));
  return 0;
}
function __term_epoll_create(flags, out) {
  if (Math.trunc(out) === 0) return 1;
  __store(Math.trunc(out), "u64", 0);
  if ((Math.trunc(flags) & ~524288) !== 0) return 1;
  const h = __next_handle++;
  __epolls.set(h, new Map());
  __store(Math.trunc(out), "u64", h);
  return 0;
}
function __term_epoll_ctl(ep, op, target, events, data) {
  ep = Math.trunc(ep);
  op = Math.trunc(op);
  target = Math.trunc(target);
  events = Math.trunc(events);
  if (op < 1 || op > 3) return 1;
  if (op !== 2 && events === 0) return 1;
  const tbl = __epolls.get(ep);
  if (!tbl) return 2;
  const fd = __term_fd(target);
  if (fd < 0) return 2;
  if (op === 1) {
    if (tbl.has(target)) return 11;
    tbl.set(target, { fd: fd, events: events, data: data });
    return 0;
  }
  if (op === 3) {
    if (!tbl.has(target)) return 3;
    tbl.set(target, { fd: fd, events: events, data: data });
    return 0;
  }
  if (!tbl.has(target)) return 3;
  tbl.delete(target);
  return 0;
}
function __select_fallback(rdFds, wrFds, timeoutMs) {
  const fs = __node_fs();
  const ready = function (fd) {
    if (!fs) return false;
    try {
      const st = fs.fstatSync(fd);
      return st.isFile() || st.isCharacterDevice() || st.isDirectory();
    } catch (e) { return false; }
  };
  const r = new Set(), w = new Set();
  rdFds.forEach(function (fd) { if (ready(fd)) r.add(fd); });
  wrFds.forEach(function (fd) { if (ready(fd)) w.add(fd); });
  if (r.size === 0 && w.size === 0 && timeoutMs !== 0) {
    const sab = new SharedArrayBuffer(4);
    const ia = new Int32Array(sab);
    if (timeoutMs < 0) {
      for (;;) Atomics.wait(ia, 0, 0, 3600000);
    } else {
      Atomics.wait(ia, 0, 0, timeoutMs);
    }
  }
  return { r: r, w: w };
}
function __select_ready(rdFds, wrFds, timeoutMs) {
  const cp = __node_cp();
  if (!cp || !cp.spawnSync)
    return __select_fallback(rdFds, wrFds, timeoutMs);
  const uniq = Array.from(new Set(rdFds.concat(wrFds)));
  const idx = new Map();
  uniq.forEach(function (fd, i) { idx.set(fd, i + 3); });
  const rd = rdFds.map(function (fd) { return idx.get(fd); });
  const wr = wrFds.map(function (fd) { return idx.get(fd); });
  const t = timeoutMs < 0 ? "None" : String(timeoutMs / 1000);
  const script = "import select,sys\nr,w,x=select.select("
    + JSON.stringify(rd) + "," + JSON.stringify(wr) + ",[]," + t
    + ")\nsys.stdout.write(repr(r)+' '+repr(w))\n";
  const opts = { stdio: ["ignore", "pipe", "ignore"].concat(uniq),
                 encoding: "utf8" };
  if (timeoutMs >= 0) opts.timeout = timeoutMs + 10000;
  let res;
  try { res = cp.spawnSync("python3", ["-c", script], opts); }
  catch (e) { return { r: new Set(), w: new Set() }; }
  if (res.error && res.error.code === "ENOENT")
    return __select_fallback(rdFds, wrFds, timeoutMs);
  if (res.error || res.status !== 0 || typeof res.stdout !== "string")
    return { r: new Set(), w: new Set() };
  const m = /^\[([0-9, ]*)\] \[([0-9, ]*)\]$/.exec(res.stdout.trim());
  if (!m) return { r: new Set(), w: new Set() };
  const parse = function (s) {
    return new Set(s.split(",")
      .map(function (x) { return x.trim(); })
      .filter(function (x) { return x !== ""; })
      .map(function (x) { return uniq[Number(x) - 3]; }));
  };
  return { r: parse(m[1]), w: parse(m[2]) };
}
function __term_epoll_wait(ep, outEvents, maxEvents, timeoutMs, outCount) {
  ep = Math.trunc(ep);
  outEvents = Math.trunc(outEvents);
  maxEvents = Math.trunc(maxEvents);
  timeoutMs = Math.trunc(timeoutMs);
  if (outEvents === 0 || Math.trunc(outCount) === 0) return 1;
  __store(Math.trunc(outCount), "u64", 0);
  if (maxEvents <= 0) return 1;
  const tbl = __epolls.get(ep);
  if (!tbl) return 2;
  const entries = Array.from(tbl.values());
  const rd = entries.filter(function (e) { return (e.events & 1) !== 0; })
    .map(function (e) { return e.fd; });
  const wr = entries.filter(function (e) { return (e.events & 4) !== 0; })
    .map(function (e) { return e.fd; });
  const sel = __select_ready(rd, wr, timeoutMs);
  const ready = [];
  for (const e of entries) {
    const got = ((e.events & 1) !== 0 && sel.r.has(e.fd) ? 1 : 0)
      | ((e.events & 4) !== 0 && sel.w.has(e.fd) ? 4 : 0);
    if (got !== 0) ready.push({ got: got, data: e.data });
  }
  const capped = ready.slice(0, maxEvents);
  capped.forEach(function (r, i) {
    const base = outEvents + 16 * i;
    __store(base, "u32", r.got);
    __store(base + 4, "u32", 0);
    __store(base + 8, "u64", r.data);
  });
  __store(Math.trunc(outCount), "u64", capped.length);
  return 0;
}
function __term_epoll_close(h) {
  h = Math.trunc(h);
  if (!__epolls.has(h)) return 2;
  __epolls.delete(h);
  return 0;
}
function __pidfd_proc(pf) {
  pf = Math.trunc(pf);
  if (!__pidfds.has(pf)) return null;
  return __procs.get(__pidfds.get(pf)) || null;
}
/* Process core surface (sa_std_process_spawn/run and the
   _cwd forms, child_id, wait/wait_raw, try_wait/
   try_wait_raw, kill, send_signal, the process-group
   signals, pidfd/into_pidfd, read_stdout/read_stderr,
   close, abort, the exit_status decoders and the id
   getters), mirroring the interpreter.  Node has no
   synchronous waitpid (the exit event needs the event
   loop the synchronous SA program never yields to), so
   each child is held by a python3 supervisor process
   (the pty pattern): it forks, wires stdio (spawn
   inherits, run pipes stdout/stderr), chdirs, execvpes
   with a close-on-exec error pipe reporting the exec
   errno exactly as the interpreter's spawn does, and
   then serves wait/trywait/read/close commands over
   fd 3.  Without python3 spawn reports 6 where the
   interpreter would succeed.  Handles come from the
   shared fs_next counter starting at 1000000 and are
   only consumed on successful spawn; the out slot is
   zeroed before argv is parsed (a null out throws like
   the interpreter's store-to-non-pointer), an empty
   argv is 1, unparseable argv/cwd pointers are 6, exec
   failure maps ENOENT 3 / EACCES|EPERM 4 / EINVAL 1 /
   anything else 6, and argv/cwd strings truncate at
   the first NUL as the interpreter's C strings do.
   run waits for the child before storing the handle
   (its stdout/stderr pipes are not drained while
   waiting, as in the interpreter).  wait caches the
   raw status (core-dump bit masked off, as the
   interpreter's WSIGNALED decoding drops it), stores
   the exit code (128+signal, 130 stopped, 127
   continued) or the raw status as i32, and a null out
   slot is 6 after the wait; try_wait stores u32 ready
   first and only stores the code when ready, unknown
   handles are 2 with slots untouched.  kill sends
   SIGKILL (ESRCH swallowed) and reaps; pidfd kill
   does not reap and reports ESRCH as 6.  send_signal
   translates the OCaml negative signal constants
   (Sys.sigterm is -11 and friends), passes positive
   numbers through as OS signals, and maps EINVAL 1 /
   EPERM 4 / ESRCH 6.  Process-group signals are 2
   while no group is recorded (pgid -1); the
   command_ext pgid option records the group (the
   child's pid for pgid 0, which also setsids, the
   given value otherwise with no setpgid call, exactly
   as in the interpreter) and group signals then kill
   the recorded group (ESRCH 6, swallowed with a reap
   for kill_process_group).  pidfd reuses the existing
   pidfd handle, into_pidfd detaches it so the next
   pidfd call allocates a fresh one while the old
   mapping stays live; close on a pidfd handle removes
   just the mapping, close on a process closes its
   pipes and its pidfd mapping without killing or
   reaping the child.  read_stdout/read_stderr are 2
   for unknown handles and for spawn's inherited
   stdio, cap <= 0 stores u64 0, and a null out slot
   is 6 after the read.  abort panics 134.
   spawn_stream (mode 1) and spawn_bidi (mode 2) also
   store fs-table stream handles for the pipe ends,
   allocated after the process handle in stdin/stdout/
   stderr order; the cwd forms read the cwd string
   before zeroing the out slots and outside the error
   mapping, so a null cwd pointer with positive length
   throws instead of reporting 6.  Stream handles read
   through sa_fs_file_read/read_exact and
   sa_std_fs_file_read (a null std out slot is 6 after
   the read), writes fail 6 (zero length succeeds),
   seek and the _at forms fail 6, sync fails 6, dup
   allocates a second stream handle for the same pipe
   end, and closing a stream handle closes that pipe
   end once its last dup is gone; process close closes
   the pipes under any live stream handles, whose reads
   then fail like a closed fd (2 fs form, 6 std form).
   The bidi stdin handle mirrors the interpreter bug:
   the stdin pipe's write end is dup'd onto the child's
   stdin (its reads fail EBADF, so cat exits 1) and the
   parent closes both ends, so the stdin stream handle
   is dead (reads 2/6, writes 6, dup 6).  Closing the
   original stdout/stderr stream handle also kills
   read_stdout/read_stderr (6), which share that fd in
   the interpreter, while a dup keeps stream reads
   alive until the last close.
   exec_capture drains stdout fully, then stderr (the
   interpreter's order, with its pipe-buffer deadlock
   profile), waits, stores the raw status as i32 and
   the two outputs as fmt buffer handles, and removes
   the process handle (still consumed).
   The command_ext family (exec/run/spawn/spawn_stream
   with cwd/arg0/pgid/setsid options, plus the pidfd,
   uid_gid, groups and chroot variants; exec takes all
   options at once) mirrors the interpreter: out slots
   zeroed before argv is parsed (exec has none), empty
   argv 1 before any option pointer is read, option
   strings read only when their has flag is set (null
   with positive length 6), and the supervisor child
   applies setsid (or pgid 0), setgroups, setgid,
   setuid, chroot + chdir /, chdir cwd in that order
   before execvpe with arg0 substituted, setup errors
   reporting through the same error pipe.  exec waits,
   removes the process handle and returns the exit
   code; run pipes and waits before storing the
   handle; spawn inherits; spawn_stream stores the
   stdout/stderr stream handles after the process
   handle (the pidfd variant allocates its pidfd
   handle in between).  An empty arg0 (or any empty
   argv element) execs through ctypes, since python's
   execvpe rejects empty elements where the
   interpreter's execve accepts them. */
const __PROC_HELPER = [
  "import base64,errno,os",
  "def send(s):",
  "    data=(s+'\\n').encode()",
  "    while data:",
  "        data=data[os.write(3,data):]",
  "def readcmd():",
  "    line=b''",
  "    while not line.endswith(b'\\n'):",
  "        chunk=os.read(3,65536)",
  "        if not chunk:",
  "            return None",
  "        line+=chunk",
  "    return line.decode().strip().split(' ')",
  "def unb64(tok):",
  "    return b'' if tok=='-' else base64.b64decode(tok)",
  "def fscode(eno):",
  "    if eno==2:",
  "        return 3",
  "    if eno in (13,1):",
  "        return 4",
  "    if eno==22:",
  "        return 1",
  "    return 6",
  "def execvpe_ct(prog,argv):",
  "    import ctypes",
  "    libc=ctypes.CDLL(None,use_errno=True)",
  "    cargv=(ctypes.c_char_p*(len(argv)+1))(*argv,None)",
  "    envb=[k+b'='+v for k,v in os.environb.items()]",
  "    cenvp=(ctypes.c_char_p*(len(envb)+1))(*envb,None)",
  "    libc.execvpe(prog,cargv,cenvp)",
  "    eno=ctypes.get_errno()",
  "    raise OSError(eno,os.strerror(eno))",
  "pid=-1",
  "in_r=-1",
  "out_r=-1",
  "err_r=-1",
  "status=-1",
  "while True:",
  "    parts=readcmd()",
  "    if parts is None:",
  "        break",
  "    cmd=parts[0]",
  "    try:",
  "        if cmd=='spawn' or cmd=='spawnx':",
  "            mode=int(parts[1])",
  "            cwd=None if parts[2]=='-' else (b'' if parts[2]=='+' else unb64(parts[2]))",
  "            if cmd=='spawn':",
  "                arg0=None",
  "                pgid=None",
  "                setsid=False",
  "                uid=None",
  "                gid=None",
  "                groups=None",
  "                chroot=None",
  "                argv=[unb64(x) for x in parts[3:]]",
  "            else:",
  "                arg0=None if parts[3]=='-' else (b'' if parts[3]=='+' else unb64(parts[3]))",
  "                pgid=None if parts[4]=='-' else int(parts[4])",
  "                setsid=parts[5]=='1'",
  "                uid=None if parts[6]=='-' else int(parts[6])",
  "                gid=None if parts[7]=='-' else int(parts[7])",
  "                groups=None if parts[8]=='-' else ([] if parts[8]=='+' else [int(x) for x in parts[8].split(',')])",
  "                chroot=None if parts[9]=='-' else (b'' if parts[9]=='+' else unb64(parts[9]))",
  "                argv=[unb64(x) for x in parts[10:]]",
  "            if mode==2:",
  "                in_r,in_w=os.pipe()",
  "            if mode>=1:",
  "                out_r,out_w=os.pipe()",
  "                err_r,err_w=os.pipe()",
  "            xerr_r,xerr_w=os.pipe()",
  "            os.set_inheritable(xerr_w,False)",
  "            pid=os.fork()",
  "            if pid==0:",
  "                try:",
  "                    os.close(3)",
  "                    os.close(xerr_r)",
  "                    if mode==2:",
  "                        os.close(in_r)",
  "                        os.dup2(in_w,0)",
  "                        if in_w>2:",
  "                            os.close(in_w)",
  "                    if mode>=1:",
  "                        os.close(out_r)",
  "                        os.close(err_r)",
  "                        os.dup2(out_w,1)",
  "                        os.dup2(err_w,2)",
  "                        if out_w>2:",
  "                            os.close(out_w)",
  "                        if err_w>2:",
  "                            os.close(err_w)",
  "                    if setsid or (pgid is not None and pgid==0):",
  "                        os.setsid()",
  "                    if groups is not None:",
  "                        os.setgroups(groups)",
  "                    if gid is not None:",
  "                        os.setgid(gid)",
  "                    if uid is not None:",
  "                        os.setuid(uid)",
  "                    if chroot is not None:",
  "                        os.chroot(chroot)",
  "                        os.chdir(b'/')",
  "                    if cwd is not None:",
  "                        if cwd==b'':",
  "                            raise OSError(2,'empty cwd')",
  "                        os.chdir(cwd)",
  "                    if argv[0]==b'':",
  "                        raise OSError(2,'empty argv0')",
  "                    child_argv=argv if arg0 is None else [arg0]+argv[1:]",
  "                    try:",
  "                        os.execvpe(argv[0],child_argv,os.environ)",
  "                    except ValueError:",
  "                        execvpe_ct(argv[0],child_argv)",
  "                except OSError as e:",
  "                    try:",
  "                        os.write(xerr_w,bytes([e.errno&0xff]))",
  "                    except OSError:",
  "                        pass",
  "                except BaseException:",
  "                    try:",
  "                        os.write(xerr_w,bytes([5]))",
  "                    except OSError:",
  "                        pass",
  "                os._exit(127)",
  "            if mode==2:",
  "                os.close(in_r)",
  "                os.close(in_w)",
  "                in_r=-1",
  "            if mode>=1:",
  "                os.close(out_w)",
  "                os.close(err_w)",
  "            os.close(xerr_w)",
  "            xerr=os.read(xerr_r,4)",
  "            os.close(xerr_r)",
  "            if xerr:",
  "                try:",
  "                    os.waitpid(pid,0)",
  "                except OSError:",
  "                    pass",
  "                send('err %d'%fscode(xerr[0]))",
  "            else:",
  "                send('ok %d'%pid)",
  "        elif cmd=='wait':",
  "            if status<0:",
  "                while True:",
  "                    try:",
  "                        _wp,st=os.waitpid(pid,0)",
  "                        break",
  "                    except InterruptedError:",
  "                        continue",
  "                if os.WIFSIGNALED(st):",
  "                    st=st&~0x80",
  "                status=st",
  "            send('ok %d'%status)",
  "        elif cmd=='trywait':",
  "            if status>=0:",
  "                send('ok 1 %d'%status)",
  "            else:",
  "                wp,st=os.waitpid(pid,os.WNOHANG)",
  "                if wp==0:",
  "                    send('ok 0 0')",
  "                else:",
  "                    if os.WIFSIGNALED(st):",
  "                        st=st&~0x80",
  "                    status=st",
  "                    send('ok 1 %d'%status)",
  "        elif cmd=='read':",
  "            fd=out_r if parts[1]=='0' else err_r",
  "            if fd<0:",
  "                send('err')",
  "            else:",
  "                try:",
  "                    data=os.read(fd,int(parts[2]))",
  "                    send('ok %d %s'%(len(data),base64.b64encode(data).decode()))",
  "                except OSError:",
  "                    send('err')",
  "        elif cmd=='closefd':",
  "            fd=out_r if parts[1]=='0' else err_r",
  "            if fd>=0:",
  "                try:",
  "                    os.close(fd)",
  "                except OSError:",
  "                    pass",
  "            if parts[1]=='0':",
  "                out_r=-1",
  "            else:",
  "                err_r=-1",
  "            send('ok')",
  "        elif cmd=='close':",
  "            for fd in (in_r,out_r,err_r):",
  "                if fd>=0:",
  "                    try:",
  "                        os.close(fd)",
  "                    except OSError:",
  "                        pass",
  "            send('ok')",
  "            break",
  "        else:",
  "            send('err')",
  "    except Exception:",
  "        try:",
  "            send('err')",
  "        except Exception:",
  "            break",
].join("\n");
function __proc_cmd(st, line) {
  const fs = __node_fs();
  if (!fs || !st.sess) return null;
  const sess = st.sess;
  try { fs.writeSync(sess.fd, line + "\n"); }
  catch (e) { return null; }
  for (;;) {
    const idx = sess.buf.indexOf("\n");
    if (idx >= 0) {
      const resp = sess.buf.slice(0, idx);
      sess.buf = sess.buf.slice(idx + 1);
      return resp;
    }
    const chunk = Buffer.alloc(65536);
    let n;
    try { n = fs.readSync(sess.fd, chunk, 0, 65536, null); }
    catch (e) {
      if (e && e.code === "EAGAIN") {
        Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 1);
        continue;
      }
      return null;
    }
    if (n === 0) return null;
    sess.buf += chunk.toString("utf8", 0, n);
  }
}
function __proc_b64(bytes) {
  return bytes.length === 0 ? "-"
    : Buffer.from(bytes).toString("base64");
}
function __proc_cstr(bytes) {
  const z = bytes.indexOf(0);
  return z < 0 ? bytes : bytes.subarray(0, z);
}
function __proc_parse_argv(argv, alen) {
  argv = Math.trunc(argv);
  alen = Math.trunc(alen);
  if (alen <= 0) return [];
  if (argv === 0) throw new Error("sa-js: argv is null");
  const out = [];
  for (let i = 0; i < alen; i++) {
    const sp = Math.trunc(__load(argv + i * 16, "ptr"));
    const slen = Math.trunc(__load(argv + i * 16 + 8, "i64"));
    if (slen <= 0) { out.push(new Uint8Array(0)); continue; }
    if (sp === 0) throw new Error("sa-js: argv entry is null");
    out.push(__proc_cstr(__bytes(sp, slen)));
  }
  return out;
}
function __proc_parse_cwd(cwdPtr, cwdLen) {
  cwdLen = Math.trunc(cwdLen);
  if (cwdLen <= 0) return new Uint8Array(0);
  if (Math.trunc(cwdPtr) === 0)
    throw new Error("sa-js: cwd is null");
  return __proc_cstr(__bytes(cwdPtr, cwdLen));
}
function __proc_tok(bytes) {
  if (bytes === null) return "-";
  return bytes.length === 0 ? "+" : __proc_b64(bytes);
}
function __proc_spawn_core(argvB, cwdB, hasCwd, mode, opts) {
  const cp = __node_cp();
  if (!cp || !cp.spawn || !__node_fs()) return { rc: 6 };
  let child;
  try {
    child = cp.spawn("python3", ["-c", __PROC_HELPER],
      { stdio: ["inherit", "inherit", "inherit", "pipe"] });
  } catch (e) { return { rc: 6 }; }
  child.on("error", function () {});
  const sock = child.stdio && child.stdio[3];
  const fd = sock && sock._handle && sock._handle.fd;
  if (typeof fd !== "number" || !__make_blocking(fd)) {
    try { child.kill(); } catch (e) {}
    return { rc: 6 };
  }
  if (child.unref) child.unref();
  if (sock.unref) sock.unref();
  const st = { pid: 0, pgid: -1, pidfd: -1, status: -1, mode: mode,
               pipesClosed: false, streamRefs: [0, 0, 0],
               origClosed: [false, false, false],
               sess: { child: child, fd: fd, buf: "" } };
  const resp = __proc_cmd(st, opts
    ? "spawnx " + mode + " "
      + (hasCwd ? (cwdB.length === 0 ? "+" : __proc_b64(cwdB)) : "-") + " "
      + __proc_tok(opts.arg0) + " "
      + (opts.pgid === null ? "-" : String(opts.pgid)) + " "
      + (opts.setsid ? "1" : "0") + " "
      + (opts.uid === null ? "-" : String(opts.uid >>> 0)) + " "
      + (opts.gid === null ? "-" : String(opts.gid >>> 0)) + " "
      + (opts.groups === null ? "-"
         : opts.groups.length === 0 ? "+"
         : opts.groups.join(",")) + " "
      + __proc_tok(opts.chroot) + " "
      + argvB.map(__proc_b64).join(" ")
    : "spawn " + mode + " "
      + (hasCwd ? (cwdB.length === 0 ? "+" : __proc_b64(cwdB)) : "-") + " "
      + argvB.map(__proc_b64).join(" "));
  if (!resp || resp === "err") {
    try { child.kill(); } catch (e) {}
    return { rc: 6 };
  }
  const parts = resp.split(" ");
  if (parts[0] === "err") {
    try { child.kill(); } catch (e) {}
    return { rc: parseInt(parts[1], 10) || 6 };
  }
  st.pid = parseInt(parts[1], 10);
  if (opts && opts.pgid !== null)
    st.pgid = opts.pgid === 0 ? st.pid : opts.pgid;
  const h = __fs_next++;
  __procs.set(h, st);
  if (opts && opts.pidfd) {
    const pf = __fs_next++;
    __pidfds.set(pf, h);
    st.pidfd = pf;
  }
  return { rc: 0, h: h, st: st };
}
function __proc_spawn(argv, alen, cwdPtr, cwdLen, hasCwd, mode, out, runWait) {
  __store_out(out, "u64", 0);
  let argvB, cwdB = null;
  try {
    argvB = __proc_parse_argv(argv, alen);
    if (hasCwd) cwdB = __proc_parse_cwd(cwdPtr, cwdLen);
  } catch (e) { return 6; }
  if (argvB.length === 0) return 1;
  const r = __proc_spawn_core(argvB, cwdB, hasCwd, mode);
  if (r.rc !== 0) return r.rc;
  if (runWait) __proc_do_wait(r.st);
  __store_out(out, "u64", r.h);
  return 0;
}
function __proc_stream_alloc(st, which, orig) {
  const h = __fs_next++;
  st.streamRefs[which]++;
  __fs_files.set(h, { fd: -1, path: "", pos: 0, append: false,
                      raw: true, proc: st, which: which,
                      orig: !!orig });
  return h;
}
function __proc_spawn_stream(argv, alen, cwdPtr, cwdLen, hasCwd, mode,
                             outP, outI, outO, outE) {
  let cwdB = null;
  if (hasCwd) cwdB = __proc_parse_cwd(cwdPtr, cwdLen);
  __store_out(outP, "u64", 0);
  if (mode === 2) __store_out(outI, "u64", 0);
  __store_out(outO, "u64", 0);
  __store_out(outE, "u64", 0);
  let argvB;
  try { argvB = __proc_parse_argv(argv, alen); }
  catch (e) { return 6; }
  if (argvB.length === 0) return 1;
  const r = __proc_spawn_core(argvB, cwdB, hasCwd, mode);
  if (r.rc !== 0) return r.rc;
  __store_out(outP, "u64", r.h);
  if (mode === 2)
    __store_out(outI, "u64", __proc_stream_alloc(r.st, 2, true));
  __store_out(outO, "u64", __proc_stream_alloc(r.st, 0, true));
  __store_out(outE, "u64", __proc_stream_alloc(r.st, 1, true));
  return 0;
}
function __proc_read_all(st, which) {
  const chunks = [];
  let total = 0;
  for (;;) {
    const resp = __proc_cmd(st, "read " + which + " 65536");
    if (!resp || resp === "err") break;
    const parts = resp.split(" ");
    const n = parseInt(parts[1], 10) || 0;
    if (n <= 0) break;
    const data = Buffer.from(parts[2] || "", "base64");
    chunks.push(data);
    total += data.length;
  }
  return Buffer.concat(chunks, total);
}
function __proc_exec_capture(argv, alen, cwdPtr, cwdLen, hasCwd,
                             outCode, outO, outE) {
  let cwdB = null;
  if (hasCwd) cwdB = __proc_parse_cwd(cwdPtr, cwdLen);
  __store_out(outCode, "i32", 0);
  __store_out(outO, "u64", 0);
  __store_out(outE, "u64", 0);
  let argvB;
  try { argvB = __proc_parse_argv(argv, alen); }
  catch (e) { return 6; }
  if (argvB.length === 0) return 1;
  const r = __proc_spawn_core(argvB, cwdB, hasCwd, 1);
  if (r.rc !== 0) return r.rc;
  const outB = __proc_read_all(r.st, 0);
  const errB = __proc_read_all(r.st, 1);
  const raw = __proc_do_wait(r.st);
  if (raw < 0) return 6;
  __store_out(outCode, "i32", raw);
  __store_out(outO, "u64", __fmt_new(new Uint8Array(outB)));
  __store_out(outE, "u64", __fmt_new(new Uint8Array(errB)));
  __procs.delete(r.h);
  r.st.pipesClosed = true;
  __proc_cmd(r.st, "close");
  if (r.st.sess) {
    const fs = __node_fs();
    if (fs) { try { fs.closeSync(r.st.sess.fd); } catch (e) {} }
    r.st.sess = null;
  }
  return 0;
}
function __proc_parse_groups(gptr, gcount) {
  gcount = Math.trunc(gcount);
  if (gcount <= 0) return [];
  gptr = Math.trunc(gptr);
  if (gptr === 0) throw new Error("sa-js: groups is null");
  const out = [];
  for (let i = 0; i < gcount; i++)
    out.push(Math.trunc(__load(gptr + i * 4, "u32")) >>> 0);
  return out;
}
function __proc_command_ext(kind, variant, ...a) {
  const outBase = variant === 1 ? 12
    : variant === 2 ? 15
    : variant === 3 || variant === 4 ? 14 : 11;
  if (kind !== "exec") {
    __store_out(a[outBase], "u64", 0);
    if (kind === "stream") {
      __store_out(a[outBase + 1], "u64", 0);
      __store_out(a[outBase + 2], "u64", 0);
    }
  }
  let argvB;
  try { argvB = __proc_parse_argv(a[0], a[1]); }
  catch (e) { return 6; }
  if (argvB.length === 0) return 1;
  const opts = { arg0: null, pgid: null, setsid: false,
                 uid: null, gid: null, groups: null,
                 chroot: null, pidfd: false };
  let cwdB = null, hasCwd = false;
  try {
    if (Math.trunc(a[4]) !== 0) {
      hasCwd = true;
      cwdB = __proc_parse_cwd(a[2], a[3]);
    }
    if (Math.trunc(a[7]) !== 0)
      opts.arg0 = __proc_parse_cwd(a[5], a[6]);
    if (Math.trunc(a[9]) !== 0)
      opts.pgid = Math.trunc(a[8]);
    opts.setsid = Math.trunc(a[10]) !== 0;
    if (variant === 1) {
      opts.pidfd = Math.trunc(a[11]) !== 0;
    } else if (variant === 2) {
      if (Math.trunc(a[12]) !== 0) opts.uid = Math.trunc(a[11]);
      if (Math.trunc(a[14]) !== 0) opts.gid = Math.trunc(a[13]);
    } else if (variant === 3) {
      if (Math.trunc(a[13]) !== 0)
        opts.groups = __proc_parse_groups(a[11], a[12]);
    } else if (variant === 4) {
      if (Math.trunc(a[13]) !== 0)
        opts.chroot = __proc_parse_cwd(a[11], a[12]);
    } else if (variant === 5) {
      if (Math.trunc(a[12]) !== 0) opts.uid = Math.trunc(a[11]);
      if (Math.trunc(a[14]) !== 0) opts.gid = Math.trunc(a[13]);
      if (Math.trunc(a[17]) !== 0)
        opts.groups = __proc_parse_groups(a[15], a[16]);
      if (Math.trunc(a[20]) !== 0)
        opts.chroot = __proc_parse_cwd(a[18], a[19]);
    }
  } catch (e) { return 6; }
  const mode = kind === "run" || kind === "stream" ? 1 : 0;
  const r = __proc_spawn_core(argvB, cwdB, hasCwd, mode, opts);
  if (r.rc !== 0) return r.rc;
  if (kind === "exec") {
    const raw = __proc_do_wait(r.st);
    __procs.delete(r.h);
    r.st.pipesClosed = true;
    __proc_cmd(r.st, "close");
    if (r.st.sess) {
      const fs = __node_fs();
      if (fs) { try { fs.closeSync(r.st.sess.fd); } catch (e) {} }
      r.st.sess = null;
    }
    if (raw < 0) return 6;
    return __proc_exit_code(raw);
  }
  if (kind === "run" && __proc_do_wait(r.st) < 0) return 6;
  __store_out(a[outBase], "u64", r.h);
  if (kind === "stream") {
    __store_out(a[outBase + 1], "u64",
      __proc_stream_alloc(r.st, 0, true));
    __store_out(a[outBase + 2], "u64",
      __proc_stream_alloc(r.st, 1, true));
  }
  return 0;
}
function __proc_stream_dead(e) {
  return e.which === 2 || e.proc.pipesClosed || !e.proc.sess;
}
function __proc_stream_read(e, ptr, cap, out, stdForm) {
  cap = Math.trunc(cap);
  if (cap > 0 && !__proc_stream_dead(e)) {
    const resp = __proc_cmd(e.proc,
      "read " + e.which + " " + Math.min(cap, 65536));
    if (!resp || resp === "err") return stdForm ? 6 : 2;
    const parts = resp.split(" ");
    const data = Buffer.from(parts[2] || "", "base64");
    const n = parseInt(parts[1], 10) || 0;
    if (data.length > 0 && Math.trunc(ptr) !== 0) {
      try { __mem.set(data, Math.trunc(ptr)); }
      catch (err) { return 6; }
    }
    if (stdForm) {
      if (Math.trunc(out) === 0) return 6;
      if (out > 0) __store(out, "u64", n);
    }
    return 0;
  }
  if (cap > 0) return stdForm ? 6 : 2;
  if (stdForm) {
    if (Math.trunc(out) === 0) return 6;
    if (out > 0) __store(out, "u64", 0);
  }
  return 0;
}
function __proc_stream_read_exact(e, ptr, len) {
  len = Math.trunc(len);
  if (len < 0) return 6;
  const chunks = [];
  let got = 0;
  while (got < len) {
    if (__proc_stream_dead(e)) return 6;
    const resp = __proc_cmd(e.proc,
      "read " + e.which + " " + Math.min(len - got, 65536));
    if (!resp || resp === "err") return 6;
    const parts = resp.split(" ");
    const n = parseInt(parts[1], 10) || 0;
    if (n <= 0) return 6;
    chunks.push(Buffer.from(parts[2] || "", "base64"));
    got += n;
  }
  if (len > 0 && Math.trunc(ptr) !== 0) {
    try { __mem.set(Buffer.concat(chunks, got), Math.trunc(ptr)); }
    catch (err) { return 6; }
  }
  return 0;
}
function __proc_stream_write(e, ptr, len, out, stdForm) {
  len = Math.trunc(len);
  if (len < 0) return 6;
  if (len === 0) {
    if (stdForm) {
      if (Math.trunc(out) === 0) return 6;
      if (out > 0) __store(out, "u64", 0);
    }
    return 0;
  }
  return 6;
}
function __proc_stream_close_entry(e) {
  const st = e.proc;
  if (e.orig) st.origClosed[e.which] = true;
  if (--st.streamRefs[e.which] <= 0 && e.which !== 2
      && !st.pipesClosed && st.sess)
    __proc_cmd(st, "closefd " + e.which);
}
function __proc_exit_code(raw) {
  raw = Math.trunc(raw);
  const lo = raw & 0x7F;
  if (lo === 0) return (raw >> 8) & 0xFF;
  if (lo === 0x7F) return (raw & 0xFF) === 0x7F ? 130 : 127;
  return 128 + lo;
}
function __proc_do_wait(st) {
  if (st.status >= 0) return st.status;
  const resp = __proc_cmd(st, "wait");
  if (!resp || resp === "err") return -1;
  st.status = parseInt(resp.split(" ")[1], 10);
  return st.status;
}
function __proc_wait_common(st, rawMode, out) {
  const raw = __proc_do_wait(st);
  if (raw < 0) return 6;
  try {
    __store_out(out, "i32", rawMode ? raw : __proc_exit_code(raw));
  } catch (e) { return 6; }
  return 0;
}
function __proc_wait(h, out, rawMode) {
  const st = __procs.get(Math.trunc(h));
  if (!st) return 2;
  return __proc_wait_common(st, rawMode, out);
}
function __proc_try_wait_common(st, rawMode, ready, out) {
  let isReady, raw;
  if (st.status >= 0) { isReady = true; raw = st.status; }
  else {
    const resp = __proc_cmd(st, "trywait");
    if (!resp || resp === "err") return 6;
    const parts = resp.split(" ");
    isReady = parts[1] === "1";
    raw = parseInt(parts[2], 10) || 0;
    if (isReady) st.status = raw;
  }
  try {
    __store_out(ready, "u32", isReady ? 1 : 0);
    if (isReady)
      __store_out(out, "i32", rawMode ? raw : __proc_exit_code(raw));
  } catch (e) { return 6; }
  return 0;
}
function __proc_try_wait(h, ready, out, rawMode) {
  const st = __procs.get(Math.trunc(h));
  if (!st) return 2;
  return __proc_try_wait_common(st, rawMode, ready, out);
}
const __OCAML_SIG = { "-1": 6, "-2": 14, "-3": 8, "-4": 1, "-5": 4,
  "-6": 2, "-7": 9, "-8": 13, "-9": 3, "-10": 11, "-11": 15,
  "-12": 10, "-13": 12, "-14": 17, "-15": 18, "-16": 19,
  "-17": 20, "-18": 21, "-19": 22, "-20": 26, "-21": 27,
  "-22": 7, "-23": 29, "-24": 31, "-25": 5, "-26": 23,
  "-27": 24, "-28": 25 };
function __proc_signal(st, signum) {
  signum = Math.trunc(signum);
  const osSig = signum < 0 ? __OCAML_SIG[String(signum)] : signum;
  if (osSig === undefined) return 1;
  try {
    process.kill(st.pid, osSig);
    return 0;
  } catch (e) {
    if (e && e.code === "EINVAL") return 1;
    if (e && e.code === "EPERM") return 4;
    return 6;
  }
}
function __proc_kill(h) {
  const st = __procs.get(Math.trunc(h));
  if (!st) return 2;
  const rc = __proc_signal(st, 9);
  if (rc !== 0 && rc !== 6) return rc;
  __proc_do_wait(st);
  return 0;
}
function __proc_send_signal(h, signum) {
  const st = __procs.get(Math.trunc(h));
  if (!st) return 2;
  return __proc_signal(st, signum);
}
function __proc_group_signal(h, signum, killGroup) {
  const st = __procs.get(Math.trunc(h));
  if (!st) return 2;
  if (st.pgid < 0) return 2;
  signum = Math.trunc(signum);
  const osSig = signum < 0 ? __OCAML_SIG[String(signum)] : signum;
  if (osSig === undefined) return 1;
  try {
    process.kill(-st.pgid, osSig);
  } catch (e) {
    if (killGroup && e && e.code === "ESRCH") {
      __proc_do_wait(st);
      return 0;
    }
    if (e && e.code === "EINVAL") return 1;
    if (e && e.code === "EPERM") return 4;
    return 6;
  }
  if (killGroup) __proc_do_wait(st);
  return 0;
}
function __proc_child_id(h, out) {
  __store_out(out, "u32", 0);
  const st = __procs.get(Math.trunc(h));
  if (!st) return 2;
  __store_out(out, "u32", st.pid);
  return 0;
}
function __proc_pidfd(h, out, into) {
  __store_out(out, "u64", 0);
  h = Math.trunc(h);
  const st = __procs.get(h);
  if (!st) return 2;
  let pf = st.pidfd;
  if (pf < 0) {
    pf = __fs_next++;
    __pidfds.set(pf, h);
    st.pidfd = pf;
  }
  if (into) st.pidfd = -1;
  __store_out(out, "u64", pf);
  return 0;
}
function __pidfd_signal(pf, signum) {
  const st = __pidfd_proc(pf);
  if (!st) return 2;
  return __proc_signal(st, signum);
}
function __pidfd_wait(pf, out, rawMode) {
  const st = __pidfd_proc(pf);
  if (!st) return 2;
  return __proc_wait_common(st, rawMode, out);
}
function __pidfd_try_wait(pf, ready, out, rawMode) {
  const st = __pidfd_proc(pf);
  if (!st) return 2;
  return __proc_try_wait_common(st, rawMode, ready, out);
}
function __proc_read_pipe(h, which, buf, cap, out) {
  const st = __procs.get(Math.trunc(h));
  if (!st) return 2;
  if (st.mode < 1) return 2;
  cap = Math.trunc(cap);
  if (cap <= 0) {
    try { __store_out(out, "u64", 0); } catch (e) { return 6; }
    return 0;
  }
  if (st.origClosed && st.origClosed[which]) return 6;
  const resp = __proc_cmd(st, "read " + which + " " + Math.min(cap, 65536));
  if (!resp || resp === "err") return 6;
  const parts = resp.split(" ");
  const data = Buffer.from(parts[2] || "", "base64");
  try {
    if (data.length > 0 && Math.trunc(buf) !== 0)
      __mem.set(data, Math.trunc(buf));
    __store_out(out, "u64", parseInt(parts[1], 10) || 0);
  } catch (e) { return 6; }
  return 0;
}
function __proc_close(h) {
  h = Math.trunc(h);
  if (__pidfds.has(h)) {
    __pidfds.delete(h);
    return 0;
  }
  const st = __procs.get(h);
  if (!st) return 2;
  st.pipesClosed = true;
  __proc_cmd(st, "close");
  if (st.sess) {
    const fs = __node_fs();
    if (fs) { try { fs.closeSync(st.sess.fd); } catch (e) {} }
    st.sess = null;
  }
  if (st.pidfd >= 0) __pidfds.delete(st.pidfd);
  __procs.delete(h);
  return 0;
}
function __proc_abort() { __panic(134, "abort"); return 0; }
function __proc_status_signal(raw) {
  raw = Math.trunc(raw);
  const lo = raw & 0x7F;
  return lo !== 0 && lo !== 0x7F ? lo : -1;
}
function __proc_status_core(raw) {
  raw = Math.trunc(raw);
  const lo = raw & 0x7F;
  return lo !== 0 && lo !== 0x7F && (raw & 0x80) !== 0 ? 1 : 0;
}
function __proc_status_stopped(raw) {
  raw = Math.trunc(raw);
  return (raw & 0xFF) === 0x7F ? (raw >> 8) & 0xFF : -1;
}
/* PTY sessions (sa_pty_*) and net ascii address codecs
   (sa_net_ipv4/ipv6/socket_addr_v4/v6 parse/format_ascii),
   mirroring the interpreter.  Node has no pty, no ioctl and
   no synchronous waitpid (the exit event needs the event
   loop the synchronous SA program never yields to), so each
   session is a python3 supervisor process: it opens
   /dev/ptmx, unlocks the slave, sets the window size,
   forks the child onto the slave as controlling terminal
   (setsid + TIOCSCTTY, execvpe, failure exits 127 exactly
   as in the interpreter) and then serves read/write/poll/
   resize/winsize/kill/try_wait/close commands over fd 3,
   a socketpair whose node end is made blocking through a
   one-shot python3 fcntl (node sets pipe ends O_NONBLOCK
   and has no fcntl of its own).  Without python3 spawn
   reports 6 where the interpreter would succeed.
   Handles come from the interpreter's own pty counter
   starting at 1, never reused.  Status codes and check
   order mirror the interpreter: spawn zeroes the out slot
   before validating file/argv (null out 1 with no store,
   argv entries validated before any string is read, a
   negative entry length 1), read/write/poll/pid zero
   their out before the null-buffer and handle checks,
   winsize validates both outs without zeroing them,
   try_wait zeroes ready/status first and a second
   try_wait after reaping is 6, master read at EOF (EIO)
   is 0 with zero bytes, poll events are 1 readable /
   2 hangup-or-error with EINTR as ok-zero, kill masks
   the signal to u32, and close removes the session
   (second close 2) without killing or reaping the child.
   The ascii codecs are the interpreter's parsers exactly:
   ipv4 parts any width with leading zeros allowed and
   per-digit saturation past 255, ipv6 with at most one
   "::" (a second is invalid even inside the tail), hex
   groups 1-4 digits, an ipv4 tail only as the last group,
   segments stored little-endian, "%zone" scope with
   decimal u32 (overflow invalid) or an interface name
   resolved through /sys/class/net/<name>/ifindex (the
   if_nametoindex value), socket forms splitting at the
   last colon / last bracket, ports any width saturating
   past 65535.  Parse zeroes the out block before reading
   the text and reports 0/1 (null out 0, null text with a
   positive length 0); format zeroes out_len first,
   reports 0 for null addr/buffer/out_len, treats a
   negative cap as unbounded, and on cap overflow copies
   the truncated prefix, leaves out_len 0 and reports 0.
   Ipv6 format compresses the longest run of at least two
   zero segments (first on ties) with no ipv4-mapped
   special case. */
const __ptys = new Map();
let __pty_next = 1;
const __PTY_HELPER = [
  "import base64,errno,fcntl,os,select,struct",
  "def send(s):",
  "    data=(s+'\\n').encode()",
  "    while data:",
  "        data=data[os.write(3,data):]",
  "def readcmd():",
  "    line=b''",
  "    while not line.endswith(b'\\n'):",
  "        chunk=os.read(3,65536)",
  "        if not chunk:",
  "            return None",
  "        line+=chunk",
  "    return line.decode().strip().split(' ')",
  "def unb64(tok):",
  "    return b'' if tok=='-' else base64.b64decode(tok)",
  "master=-1",
  "pid=-1",
  "while True:",
  "    parts=readcmd()",
  "    if parts is None:",
  "        break",
  "    cmd=parts[0]",
  "    try:",
  "        if cmd=='spawn':",
  "            cols=int(parts[1]); rows=int(parts[2])",
  "            file=unb64(parts[3])",
  "            argv=[unb64(x) for x in parts[4:]]",
  "            master=os.open('/dev/ptmx',os.O_RDWR|os.O_NOCTTY)",
  "            num=struct.unpack('I',fcntl.ioctl(master,0x80045430,struct.pack('I',0)))[0]",
  "            fcntl.ioctl(master,0x40045431,struct.pack('i',0))",
  "            slave=os.open('/dev/pts/%d'%num,os.O_RDWR|os.O_NOCTTY)",
  "            fcntl.ioctl(master,0x5414,struct.pack('HHHH',rows,cols,0,0))",
  "            pid=os.fork()",
  "            if pid==0:",
  "                try:",
  "                    os.close(master)",
  "                    os.close(3)",
  "                    os.setsid()",
  "                    os.dup2(slave,0)",
  "                    os.dup2(slave,1)",
  "                    os.dup2(slave,2)",
  "                    if slave>2:",
  "                        os.close(slave)",
  "                    try:",
  "                        fcntl.ioctl(0,0x540E,0)",
  "                    except OSError:",
  "                        pass",
  "                    os.execvpe(file,argv,os.environ)",
  "                except BaseException:",
  "                    pass",
  "                os._exit(127)",
  "            os.close(slave)",
  "            send('ok %d'%pid)",
  "        elif cmd=='read':",
  "            try:",
  "                data=os.read(master,int(parts[1]))",
  "                send('ok %d %s'%(len(data),base64.b64encode(data).decode()))",
  "            except OSError as e:",
  "                if e.errno in (errno.EIO,errno.EINTR):",
  "                    send('ok 0 -')",
  "                else:",
  "                    send('err')",
  "        elif cmd=='write':",
  "            data=unb64(parts[1])",
  "            written=0",
  "            failed=0",
  "            while written<len(data):",
  "                try:",
  "                    n=os.write(master,data[written:])",
  "                except OSError:",
  "                    failed=1",
  "                    break",
  "                if n<=0:",
  "                    failed=1",
  "                    break",
  "                written+=n",
  "            send(('err ' if failed else 'ok ')+str(written))",
  "        elif cmd=='poll':",
  "            timeout=int(parts[1])",
  "            poller=select.poll()",
  "            poller.register(master,select.POLLIN)",
  "            try:",
  "                ev=poller.poll(timeout if timeout>=0 else None)",
  "            except InterruptedError:",
  "                ev=[]",
  "            events=0",
  "            for _fd,revents in ev:",
  "                if revents&select.POLLIN:",
  "                    events|=1",
  "                if revents&(select.POLLHUP|select.POLLERR):",
  "                    events|=2",
  "            send('ok %d'%events)",
  "        elif cmd=='resize':",
  "            fcntl.ioctl(master,0x5414,struct.pack('HHHH',int(parts[2]),int(parts[1]),0,0))",
  "            send('ok')",
  "        elif cmd=='winsize':",
  "            rows,cols=struct.unpack('HHHH',fcntl.ioctl(master,0x5413,struct.pack('HHHH',0,0,0,0)))[:2]",
  "            send('ok %d %d'%(cols,rows))",
  "        elif cmd=='kill':",
  "            os.kill(pid,int(parts[1]))",
  "            send('ok')",
  "        elif cmd=='trywait':",
  "            wpid,status=os.waitpid(pid,os.WNOHANG)",
  "            if wpid==0:",
  "                send('ok 0 0')",
  "            elif os.WIFEXITED(status):",
  "                send('ok 1 %d'%os.WEXITSTATUS(status))",
  "            elif os.WIFSIGNALED(status):",
  "                send('ok 1 %d'%(128+os.WTERMSIG(status)))",
  "            elif os.WIFSTOPPED(status):",
  "                send('ok 1 %d'%(0x7f|(os.WSTOPSIG(status)<<8)))",
  "            else:",
  "                send('ok 1 0')",
  "        elif cmd=='close':",
  "            try:",
  "                os.close(master)",
  "            except OSError:",
  "                pass",
  "            send('ok')",
  "            break",
  "        else:",
  "            send('err')",
  "    except Exception:",
  "        try:",
  "            send('err')",
  "        except Exception:",
  "            break",
].join("\n");
function __make_blocking(fd) {
  const cp = __node_cp();
  if (!cp || !cp.spawnSync) return false;
  const script = "import fcntl,os\n"
    + "fl=fcntl.fcntl(3,fcntl.F_GETFL)\n"
    + "fcntl.fcntl(3,fcntl.F_SETFL,fl&~os.O_NONBLOCK)\n";
  try {
    const r = cp.spawnSync("python3", ["-c", script],
      { stdio: ["ignore", "ignore", "ignore", fd] });
    return !r.error && r.status === 0;
  } catch (e) { return false; }
}
function __pty_cmd(sess, line) {
  const fs = __node_fs();
  if (!fs) return null;
  try { fs.writeSync(sess.fd, line + "\n"); }
  catch (e) { return null; }
  for (;;) {
    const idx = sess.buf.indexOf("\n");
    if (idx >= 0) {
      const resp = sess.buf.slice(0, idx);
      sess.buf = sess.buf.slice(idx + 1);
      return resp;
    }
    const chunk = Buffer.alloc(65536);
    let n;
    try { n = fs.readSync(sess.fd, chunk, 0, 65536, null); }
    catch (e) {
      if (e && e.code === "EAGAIN") {
        Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 1);
        continue;
      }
      return null;
    }
    if (n === 0) return null;
    sess.buf += chunk.toString("utf8", 0, n);
  }
}
function __pty_b64(bytes) {
  return bytes.length === 0 ? "-"
    : Buffer.from(bytes).toString("base64");
}
function __pty_spawn(file, fileLen, argv, argvLen, cols, rows, out) {
  out = Math.trunc(out);
  if (out === 0) return 1;
  __store(out, "u64", 0);
  file = Math.trunc(file);
  argv = Math.trunc(argv);
  fileLen = Math.trunc(fileLen);
  argvLen = Math.trunc(argvLen);
  if (file === 0 || fileLen <= 0 || argv === 0 || argvLen <= 0)
    return 1;
  const entries = [];
  try {
    for (let i = 0; i < argvLen; i++) {
      const sp = __load(argv + i * 16, "ptr");
      const slen = __load(argv + i * 16 + 8, "i64");
      if (Math.trunc(sp) === 0 || slen < 0) return 1;
      entries.push([sp, slen]);
    }
  } catch (e) { return 1; }
  let fileB, argvB;
  try {
    fileB = __bytes(file, fileLen);
    argvB = entries.map(function (e) { return __bytes(e[0], e[1]); });
  } catch (e) { return 6; }
  const cp = __node_cp();
  if (!cp || !cp.spawn || !__node_fs()) return 6;
  let child;
  try {
    child = cp.spawn("python3", ["-c", __PTY_HELPER],
      { stdio: ["ignore", "ignore", "inherit", "pipe"] });
  } catch (e) { return 6; }
  child.on("error", function () {});
  const sock = child.stdio && child.stdio[3];
  const fd = sock && sock._handle && sock._handle.fd;
  if (typeof fd !== "number" || !__make_blocking(fd)) {
    try { child.kill(); } catch (e) {}
    return 6;
  }
  if (child.unref) child.unref();
  if (sock.unref) sock.unref();
  const sess = { child: child, fd: fd, pid: 0, buf: "" };
  const resp = __pty_cmd(sess,
    "spawn " + (Math.trunc(cols) & 0xFFFF) + " "
    + (Math.trunc(rows) & 0xFFFF) + " " + __pty_b64(fileB) + " "
    + argvB.map(__pty_b64).join(" "));
  if (!resp || !resp.startsWith("ok ")) {
    try { child.kill(); } catch (e) {}
    return 6;
  }
  sess.pid = parseInt(resp.slice(3), 10);
  const h = __pty_next++;
  __ptys.set(h, sess);
  __store(out, "u64", h);
  return 0;
}
function __pty_read(h, buf, cap, out) {
  out = Math.trunc(out);
  if (out === 0) return 1;
  __store(out, "u64", 0);
  buf = Math.trunc(buf);
  if (buf === 0) return 1;
  const sess = __ptys.get(Math.trunc(h));
  if (!sess) return 2;
  cap = Math.trunc(cap);
  if (cap <= 0) return 0;
  const resp = __pty_cmd(sess, "read " + Math.min(cap, 65536));
  if (!resp || resp === "err") return 6;
  const parts = resp.split(" ");
  const data = Buffer.from(parts[2] || "", "base64");
  try { if (data.length > 0) __mem.set(data, buf); }
  catch (e) { return 6; }
  __store(out, "u64", parseInt(parts[1], 10));
  return 0;
}
function __pty_write(h, buf, len, out) {
  out = Math.trunc(out);
  if (out === 0) return 1;
  __store(out, "u64", 0);
  buf = Math.trunc(buf);
  if (buf === 0) return 1;
  const sess = __ptys.get(Math.trunc(h));
  if (!sess) return 2;
  len = Math.trunc(len);
  if (len < 0) return 6;
  if (len === 0) return 0;
  let data;
  try { data = __bytes(buf, len); } catch (e) { return 6; }
  const resp = __pty_cmd(sess, "write " + __pty_b64(data));
  if (!resp) return 6;
  const parts = resp.split(" ");
  __store(out, "u64", parseInt(parts[1], 10) || 0);
  return parts[0] === "ok" ? 0 : 6;
}
function __pty_poll(h, timeoutMs, out) {
  out = Math.trunc(out);
  if (out === 0) return 1;
  __store(out, "u32", 0);
  const sess = __ptys.get(Math.trunc(h));
  if (!sess) return 2;
  const resp = __pty_cmd(sess, "poll " + (Math.trunc(timeoutMs) | 0));
  if (!resp || resp === "err") return 6;
  __store(out, "u32", parseInt(resp.split(" ")[1], 10));
  return 0;
}
function __pty_resize(h, cols, rows) {
  const sess = __ptys.get(Math.trunc(h));
  if (!sess) return 2;
  const resp = __pty_cmd(sess,
    "resize " + (Math.trunc(cols) & 0xFFFF) + " "
    + (Math.trunc(rows) & 0xFFFF));
  return resp === "ok" ? 0 : 6;
}
function __pty_winsize(h, outCols, outRows) {
  outCols = Math.trunc(outCols);
  outRows = Math.trunc(outRows);
  if (outCols === 0 || outRows === 0) return 1;
  const sess = __ptys.get(Math.trunc(h));
  if (!sess) return 2;
  const resp = __pty_cmd(sess, "winsize");
  if (!resp || resp === "err") return 6;
  const parts = resp.split(" ");
  __store(outCols, "u16", parseInt(parts[1], 10));
  __store(outRows, "u16", parseInt(parts[2], 10));
  return 0;
}
function __pty_pid(h, out) {
  out = Math.trunc(out);
  if (out === 0) return 1;
  __store(out, "i32", 0);
  const sess = __ptys.get(Math.trunc(h));
  if (!sess) return 2;
  __store(out, "i32", sess.pid);
  return 0;
}
function __pty_kill(h, sig) {
  const sess = __ptys.get(Math.trunc(h));
  if (!sess) return 2;
  const resp = __pty_cmd(sess, "kill " + (Math.trunc(sig) >>> 0));
  return resp === "ok" ? 0 : 6;
}
function __pty_try_wait(h, outReady, outCode) {
  outReady = Math.trunc(outReady);
  outCode = Math.trunc(outCode);
  if (outReady === 0 || outCode === 0) return 1;
  __store(outReady, "u32", 0);
  __store(outCode, "i32", 0);
  const sess = __ptys.get(Math.trunc(h));
  if (!sess) return 2;
  const resp = __pty_cmd(sess, "trywait");
  if (!resp || resp === "err") return 6;
  const parts = resp.split(" ");
  __store(outReady, "u32", parseInt(parts[1], 10));
  __store(outCode, "i32", parseInt(parts[2], 10));
  return 0;
}
function __pty_close(h) {
  h = Math.trunc(h);
  const sess = __ptys.get(h);
  if (!sess) return 2;
  __ptys.delete(h);
  __pty_cmd(sess, "close");
  const fs = __node_fs();
  if (fs) { try { fs.closeSync(sess.fd); } catch (e) {} }
  try { sess.child.kill(); } catch (e) {}
  return 0;
}
function __latin1(bytes) {
  let s = "";
  for (let i = 0; i < bytes.length; i++)
    s += String.fromCharCode(bytes[i]);
  return s;
}
function __parse_ipv4(s) {
  const parts = s.split(".");
  if (parts.length !== 4) return null;
  const out = new Uint8Array(4);
  for (let i = 0; i < 4; i++) {
    const p = parts[i];
    if (p.length === 0) return null;
    let v = 0;
    for (let j = 0; j < p.length; j++) {
      const c = p.charCodeAt(j);
      if (c < 48 || c > 57) return null;
      v = Math.min(256, v * 10 + (c - 48));
    }
    if (v > 255) return null;
    out[i] = v;
  }
  return out;
}
function __hex_group(p) {
  if (p.length === 0 || p.length > 4) return null;
  let v = 0;
  for (let j = 0; j < p.length; j++) {
    const c = p.charCodeAt(j);
    let d;
    if (c >= 48 && c <= 57) d = c - 48;
    else if (c >= 97 && c <= 102) d = c - 87;
    else if (c >= 65 && c <= 70) d = c - 55;
    else return null;
    v = v * 16 + d;
  }
  return v;
}
function __ipv6_groups(parts, allowV4) {
  if (parts.length === 0) return [];
  const last = parts[parts.length - 1];
  let head = parts;
  let tail = [];
  if (allowV4 && last.indexOf(".") >= 0) {
    const ip4 = __parse_ipv4(last);
    if (!ip4) return null;
    tail = [(ip4[0] << 8) | ip4[1], (ip4[2] << 8) | ip4[3]];
    head = parts.slice(0, parts.length - 1);
  }
  const groups = [];
  for (const p of head) {
    const v = __hex_group(p);
    if (v === null) return null;
    groups.push(v);
  }
  return groups.concat(tail);
}
function __parse_ipv6(s) {
  const dbl = s.indexOf("::");
  let groups;
  if (dbl >= 0 && s.indexOf("::", dbl + 2) >= 0) return null;
  if (dbl >= 0) {
    const left = dbl === 0 ? [] : s.slice(0, dbl).split(":");
    const rightStr = s.slice(dbl + 2);
    const right = rightStr === "" ? [] : rightStr.split(":");
    const lg = __ipv6_groups(left, false);
    const rg = __ipv6_groups(right, true);
    if (!lg || !rg) return null;
    const total = lg.length + rg.length;
    if (total > 7) return null;
    groups = lg.concat(new Array(8 - total).fill(0), rg);
  } else {
    groups = __ipv6_groups(s.split(":"), true);
    if (!groups || groups.length !== 8) return null;
  }
  const out = new Uint8Array(16);
  for (let i = 0; i < 8; i++) {
    out[2 * i] = groups[i] & 0xFF;
    out[2 * i + 1] = groups[i] >> 8;
  }
  return out;
}
function __parse_scope_zone(zone) {
  if (zone.length === 0) return null;
  let digits = true;
  for (let j = 0; j < zone.length; j++) {
    const c = zone.charCodeAt(j);
    if (c < 48 || c > 57) { digits = false; break; }
  }
  if (digits) {
    let v = 0;
    for (let j = 0; j < zone.length; j++) {
      v = v * 10 + (zone.charCodeAt(j) - 48);
      if (v > 4294967295) return null;
    }
    return v;
  }
  if (zone.length >= 16 || zone.indexOf("\0") >= 0
      || zone.indexOf("/") >= 0)
    return null;
  const fs = __node_fs();
  if (!fs) return null;
  try {
    const idx = parseInt(
      fs.readFileSync("/sys/class/net/" + zone + "/ifindex", "utf8"),
      10);
    return idx > 0 ? idx : null;
  } catch (e) { return null; }
}
function __parse_ipv6_scoped(s) {
  const si = s.indexOf("%");
  if (si < 0) {
    const b = __parse_ipv6(s);
    return b ? [b, 0] : null;
  }
  const b = __parse_ipv6(s.slice(0, si));
  const scope = __parse_scope_zone(s.slice(si + 1));
  return b && scope !== null ? [b, scope] : null;
}
function __parse_port(s) {
  if (s.length === 0) return null;
  let v = 0;
  for (let j = 0; j < s.length; j++) {
    const c = s.charCodeAt(j);
    if (c < 48 || c > 57) return null;
    v = Math.min(65536, v * 10 + (c - 48));
  }
  return v <= 65535 ? v : null;
}
function __format_ipv6(bytes16) {
  const segs = [];
  for (let i = 0; i < 8; i++)
    segs.push((bytes16[2 * i + 1] << 8) | bytes16[2 * i]);
  let bestStart = -1, bestLen = 0, curStart = -1, curLen = 0;
  for (let i = 0; i < 8; i++) {
    if (segs[i] === 0) {
      if (curStart < 0) { curStart = i; curLen = 1; }
      else curLen++;
      if (curLen > bestLen) { bestLen = curLen; bestStart = curStart; }
    } else { curStart = -1; curLen = 0; }
  }
  const hex = function (v) { return v.toString(16); };
  if (bestLen < 2) return segs.map(hex).join(":");
  const left = segs.slice(0, bestStart).map(hex).join(":");
  const right = segs.slice(bestStart + bestLen).map(hex).join(":");
  return left + "::" + right;
}
function __net_ascii_parse(kind, ptr, len, out) {
  out = Math.trunc(out);
  if (out === 0) return 0;
  const size = kind === 0 ? 4 : kind === 1 ? 16 : kind === 2 ? 8 : 32;
  __mem.fill(0, out, out + size);
  ptr = Math.trunc(ptr);
  len = Math.trunc(len);
  if (ptr === 0 && len > 0) return 0;
  let text;
  try { text = __latin1(__bytes(ptr, len)); }
  catch (e) { return 0; }
  let bytes = null;
  if (kind === 0) {
    bytes = __parse_ipv4(text);
  } else if (kind === 1) {
    const r = __parse_ipv6_scoped(text);
    bytes = r ? r[0] : null;
  } else if (kind === 2) {
    const ci = text.lastIndexOf(":");
    if (ci >= 0) {
      const ip4 = __parse_ipv4(text.slice(0, ci));
      const port = __parse_port(text.slice(ci + 1));
      if (ip4 && port !== null) {
        bytes = new Uint8Array(8);
        bytes.set(ip4, 0);
        bytes[4] = port & 0xFF;
        bytes[5] = port >> 8;
      }
    }
  } else {
    if (text.length >= 4 && text[0] === "[") {
      const close = text.lastIndexOf("]");
      if (close > 0 && close + 1 < text.length
          && text[close + 1] === ":") {
        const ipFull = text.slice(1, close);
        if (ipFull !== "") {
          const r = __parse_ipv6_scoped(ipFull);
          const port = __parse_port(text.slice(close + 2));
          if (r && port !== null) {
            bytes = new Uint8Array(32);
            bytes.set(r[0], 0);
            bytes[16] = port & 0xFF;
            bytes[17] = port >> 8;
            const scope = r[1];
            bytes[24] = scope & 0xFF;
            bytes[25] = (scope >> 8) & 0xFF;
            bytes[26] = (scope >> 16) & 0xFF;
            bytes[27] = (scope >> 24) & 0xFF;
          }
        }
      }
    }
  }
  if (!bytes) return 0;
  __mem.set(bytes, out);
  return 1;
}
function __net_ascii_format(kind, addr, buf, cap, outLen) {
  outLen = Math.trunc(outLen);
  if (outLen === 0) return 0;
  __store(outLen, "u64", 0);
  addr = Math.trunc(addr);
  buf = Math.trunc(buf);
  if (addr === 0 || buf === 0) return 0;
  const need = kind === 0 ? 4 : kind === 2 ? 6 : 16;
  const bytes = __bytes(addr, need);
  let text;
  if (kind === 0) {
    text = bytes[0] + "." + bytes[1] + "." + bytes[2] + "." + bytes[3];
  } else if (kind === 1) {
    text = __format_ipv6(bytes);
  } else if (kind === 2) {
    const port = bytes[4] | (bytes[5] << 8);
    text = bytes[0] + "." + bytes[1] + "." + bytes[2] + "."
      + bytes[3] + ":" + port;
  } else {
    const portB = __bytes(addr + 16, 2);
    const scopeB = __bytes(addr + 24, 4);
    const port = portB[0] | (portB[1] << 8);
    const scope = (scopeB[0] | (scopeB[1] << 8) | (scopeB[2] << 16)
      | (scopeB[3] << 24)) >>> 0;
    text = "[" + __format_ipv6(bytes)
      + (scope !== 0 ? "%" + scope : "") + "]:" + port;
  }
  const capN = Math.trunc(cap) < 0 ? Infinity : Math.trunc(cap);
  const enc = __encoder.encode(text);
  if (enc.length > capN) {
    if (capN > 0) __mem.set(enc.subarray(0, capN), buf);
    return 0;
  }
  __mem.set(enc, buf);
  __store(outLen, "u64", enc.length);
  return 1;
}
/* Net address handles (sa_net_addr_* / sa_std_net_addr_format /
   sa_std_net_to_socket_addr_first/list / sa_std_net_addr_list_*),
   mirroring the interpreter: handles from the shared 1000000
   counter, host text is the dotted quad or the eight uncompressed
   hex groups plus "%scope", format brackets the v6 host text.
   Resolution is literal-first (the ascii parsers above, scoped
   v6 included); a non-literal name goes through a python3 helper
   calling the same libc getaddrinfo the interpreter uses (first
   result only, v6 scope dropped), and the list form falls back
   to gethostbyname's ipv4 list only when that fails -- node has
   no synchronous DNS.  Without python3 a non-literal name is 6.
   The host bytes truncate at the first NUL for the resolver,
   as the interpreter's C-string call does, and an empty host
   resolves like a null node name (the interpreter passes
   NULL), i.e. the local host. */
const __net_addrs = new Map();
const __net_addr_lists = new Map();
function __net_host_text(na) {
  if (!na.v6)
    return na.ip[0] + "." + na.ip[1] + "." + na.ip[2] + "." + na.ip[3];
  const groups = [];
  for (let i = 0; i < 8; i++)
    groups.push(((na.ip[2 * i + 1] << 8) | na.ip[2 * i]).toString(16));
  return groups.join(":") + (na.scope !== 0 ? "%" + na.scope : "");
}
function __net_alloc_addr(na) {
  const h = __fs_next++;
  __net_addrs.set(h, na);
  return h;
}
function __net_dns(mode, hostBytes, port) {
  const cp = __node_cp();
  if (!cp || !cp.spawnSync) return null;
  let b64 = "";
  const CH = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  for (let i = 0; i < hostBytes.length; i += 3) {
    const a = hostBytes[i];
    const b = i + 1 < hostBytes.length ? hostBytes[i + 1] : 0;
    const c = i + 2 < hostBytes.length ? hostBytes[i + 2] : 0;
    b64 += CH[a >> 2] + CH[((a & 3) << 4) | (b >> 4)]
      + (i + 1 < hostBytes.length ? CH[((b & 15) << 2) | (c >> 6)] : "=")
      + (i + 2 < hostBytes.length ? CH[c & 63] : "=");
  }
  const script = "import socket,sys,base64\n"
    + "host=base64.b64decode(sys.argv[2]).split(b'\\0')[0]\n"
    + "host=host if host else None\n"
    + "try:\n"
    + (mode === 0
       ? " infos=socket.getaddrinfo(host,int(sys.argv[3]))\n"
         + " fam,sa=infos[0][0],infos[0][4]\n"
         + " sys.stdout.write(str(int(fam))+' '+str(sa[0]))\n"
       : " sys.stdout.write(' '.join(socket.gethostbyname_ex(host)[2]))\n")
    + "except Exception:\n pass\n";
  let res;
  try {
    res = cp.spawnSync("python3", ["-c", script, "x", b64, String(port)],
                       { encoding: "utf8", timeout: 60000 });
  } catch (e) { return null; }
  if (res.error || res.status !== 0 || typeof res.stdout !== "string"
      || res.stdout === "")
    return null;
  return res.stdout;
}
function __net_resolve(hostBytes, port) {
  const host = __latin1(hostBytes);
  const ip4 = __parse_ipv4(host);
  if (ip4) return { ip: ip4, port: port, v6: false, scope: 0 };
  const scoped = __parse_ipv6_scoped(host);
  if (scoped) return { ip: scoped[0], port: port, v6: true, scope: scoped[1] };
  const out = __net_dns(0, hostBytes, port);
  if (out === null) return null;
  const sp = out.indexOf(" ");
  if (sp < 0) return null;
  const fam = parseInt(out.slice(0, sp), 10);
  let ipText = out.slice(sp + 1);
  const pct = ipText.indexOf("%");
  if (pct >= 0) ipText = ipText.slice(0, pct);
  if (fam === 10) {
    const b16 = __parse_ipv6(ipText);
    return b16 ? { ip: b16, port: port, v6: true, scope: 0 } : null;
  }
  const b4 = __parse_ipv4(ipText);
  return b4 ? { ip: b4, port: port, v6: false, scope: 0 } : null;
}
function __net_addr_get(h) {
  const na = __net_addrs.get(Math.trunc(h));
  if (!na) { __last_error = 2; return null; }
  return na;
}
function __net_addr_host(h) {
  const na = __net_addr_get(h);
  return na ? __intern(__encoder.encode(__net_host_text(na))) : 0;
}
function __net_addr_host_len(h) {
  const na = __net_addr_get(h);
  return na ? __net_host_text(na).length : 0;
}
function __net_addr_port(h) {
  const na = __net_addr_get(h);
  return na ? na.port : 0;
}
function __net_addr_family(h) {
  const na = __net_addr_get(h);
  return na ? (na.v6 ? 10 : 2) : 0;
}
function __net_addr_scope_id(h) {
  const na = __net_addr_get(h);
  return na && na.v6 ? na.scope : 0;
}
function __net_addr_free(h) {
  if (__net_addrs.delete(Math.trunc(h))) {
    __last_error = 0;
    return [0, 0];
  }
  __last_error = 2;
  return [2, 0];
}
function __net_addr_format(h, buf, cap, outLen) {
  outLen = Math.trunc(outLen);
  if (outLen === 0) return __finish(1);
  __store(outLen, "u64", 0);
  buf = Math.trunc(buf);
  cap = Math.trunc(cap);
  if (buf === 0 && cap !== 0) return __finish(1);
  const na = __net_addrs.get(Math.trunc(h));
  if (!na) return __finish(2);
  const text = na.v6
    ? "[" + __net_host_text(na) + "]:" + na.port
    : __net_host_text(na) + ":" + na.port;
  const enc = __encoder.encode(text);
  if (enc.length > cap) return __finish(9);
  __mem.set(enc, buf);
  __store(outLen, "u64", enc.length);
  return __finish(0);
}
function __net_to_addr(hostPtr, hostLen, port, out, list) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  port = Math.trunc(port);
  if (port < 0 || port > 65535) return 1;
  hostPtr = Math.trunc(hostPtr);
  hostLen = Math.trunc(hostLen);
  if (hostPtr === 0 && hostLen > 0) return 6;
  let hostBytes;
  try { hostBytes = __bytes(hostPtr, hostLen); }
  catch (e) { return 6; }
  if (!list) {
    const na = __net_resolve(hostBytes, port);
    if (!na) return 6;
    __store(out, "u64", __net_alloc_addr(na));
    return 0;
  }
  let addrs = null;
  const na = __net_resolve(hostBytes, port);
  if (na) addrs = [na];
  else {
    const out2 = __net_dns(1, hostBytes, port);
    if (out2 !== null) {
      addrs = [];
      for (const ipText of out2.split(" ")) {
        const b4 = __parse_ipv4(ipText);
        if (b4) addrs.push({ ip: b4, port: port, v6: false, scope: 0 });
      }
    }
  }
  if (!addrs || addrs.length === 0) return 6;
  const h = __fs_next++;
  __net_addr_lists.set(h, { addrs: addrs, idx: 0 });
  __store(out, "u64", h);
  return 0;
}
function __net_addr_list_next(lh, outHas, outHandle) {
  const lst = __net_addr_lists.get(Math.trunc(lh));
  if (!lst) return 2;
  outHas = Math.trunc(outHas);
  outHandle = Math.trunc(outHandle);
  if (outHas === 0 || outHandle === 0)
    throw new Error("sa-js: store to non-pointer");
  if (lst.idx >= lst.addrs.length) {
    __store(outHas, "u64", 0);
    __store(outHandle, "u64", 0);
    return 0;
  }
  const na = lst.addrs[lst.idx++];
  __store(outHas, "u64", 1);
  __store(outHandle, "u64", __net_alloc_addr(na));
  return 0;
}
function __net_addr_list_remaining(lh, out) {
  const lst = __net_addr_lists.get(Math.trunc(lh));
  if (!lst) return 2;
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", lst.addrs.length - lst.idx);
  return 0;
}
function __net_addr_list_reset(lh) {
  const lst = __net_addr_lists.get(Math.trunc(lh));
  if (!lst) return 2;
  lst.idx = 0;
  return 0;
}
function __net_addr_list_free(lh) {
  __net_addr_lists.delete(Math.trunc(lh));
  return 0;
}
/* Net unix address handles (sa_net_unix_addr_* plus the
   sa_std_net_unix_addr_from_pathname/from_abstract_name
   producers), mirroring the interpreter: handles from the
   shared 1000000 counter, kind 0 unnamed (empty pathname),
   1 pathname, 2 abstract (the name bytes as given, without
   the leading NUL the sockaddr form adds); the producers
   zero the out slot before reading the name bytes, a null
   name pointer with positive length is 6, a negative
   length reads as empty; unknown handles report kind 0 /
   is_unnamed 1 / null ptr / len 0, free is a native
   fallible pair ([0,0] known, [2,0] unknown), and none of
   the family touches sa_std_last_error. */
const __net_unix_addrs = new Map();
function __net_unix_from(ptr, len, out, abstract) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  ptr = Math.trunc(ptr);
  len = Math.trunc(len);
  if (ptr === 0 && len > 0) return 6;
  let bytes;
  try { bytes = __bytes(ptr, len); }
  catch (e) { return 6; }
  const kind = abstract ? 2 : (bytes.length === 0 ? 0 : 1);
  const h = __fs_next++;
  __net_unix_addrs.set(h, { kind: kind, bytes: bytes });
  __store(out, "u64", h);
  return 0;
}
function __net_unix_kind(h) {
  const e = __net_unix_addrs.get(Math.trunc(h));
  return e ? e.kind : 0;
}
function __net_unix_is_unnamed(h) {
  const e = __net_unix_addrs.get(Math.trunc(h));
  return !e || e.kind === 0 ? 1 : 0;
}
function __net_unix_ptr(h, kind) {
  const e = __net_unix_addrs.get(Math.trunc(h));
  return e && e.kind === kind ? __intern(e.bytes) : 0;
}
function __net_unix_len(h, kind) {
  const e = __net_unix_addrs.get(Math.trunc(h));
  return e && e.kind === kind ? e.bytes.length : 0;
}
function __net_unix_free(h) {
  return __net_unix_addrs.delete(Math.trunc(h)) ? [0, 0] : [2, 0];
}
/* Net tcp core (sa_std_net_tcp_listen/accept/accept_addr/
   connect, sa_std_net_tcp_stream_read/write,
   sa_std_net_tcp_listener_local_addr,
   sa_std_net_tcp_stream_local_addr/peer_addr, plus
   sa_std_close over listener/stream handles), mirroring
   the interpreter: handles from the shared 1000000
   counter, out slots zeroed before the host is read or
   the handle is looked up (null out throws like the
   interpreter's store-to-non-pointer, except read/write
   whose out store sits inside the error mapping so a
   null out reports 6 after the transfer), unknown
   handles 2 with read/write leaving the out slot
   untouched, listen treating an empty or 0.0.0.0 host
   as the v4 wildcard and resolving anything else
   literal-first like the address handles, ports
   wrapping modulo 65536 in bind/connect exactly as
   the interpreter's sockaddr port does (a non-literal
   name with an out-of-range port fails resolution
   first and reports 6), SO_REUSEADDR and backlog 128,
   single read/write transfers (cap <= 0 reads nothing
   and stores 0, a null read buffer drops the data but
   still stores the count, write length 0 stores 0 and
   a negative length is 6), accept_addr allocating the
   stream handle before the peer address handle, local/
   peer address handles carrying scope 0, errno mapped
   through the interpreter's fs_err_code for listen/
   accept/connect and flattened to 6 for read/write/
   address queries, none of the family touching
   sa_std_last_error.  Node has no synchronous socket
   accept/read/write, so one python3 supervisor process
   holds every listener/stream socket and serves
   blocking commands over fd 3 exactly like the pty
   sessions; without python3 the creating calls
   report 6 where the interpreter would succeed. */
const __net_listeners = new Map();
const __net_streams = new Map();
const __net_udps = new Map();
const __NET_HELPER = [
  "import base64,errno,json,os,select,socket,ssl,struct,subprocess,tempfile",
  "def send(s):",
  "    data=(s+'\\n').encode()",
  "    while data:",
  "        data=data[os.write(3,data):]",
  "def readcmd():",
  "    line=b''",
  "    while not line.endswith(b'\\n'):",
  "        chunk=os.read(3,65536)",
  "        if not chunk:",
  "            return None",
  "        line+=chunk",
  "    return line.decode().strip().split(' ')",
  "def unb64(tok):",
  "    return b'' if tok=='-' else base64.b64decode(tok)",
  "def b64(data):",
  "    return base64.b64encode(data).decode() if data else '-'",
  "socks={}",
  "nextid=[1]",
  "def alloc(s):",
  "    i=nextid[0]; nextid[0]+=1; socks[i]=s; return i",
  "def unix_bytes(sa):",
  "    if sa is None:",
  "        return b''",
  "    if isinstance(sa,bytes):",
  "        return sa",
  "    if isinstance(sa,str):",
  "        return os.fsencode(sa)",
  "    return None",
  "def addr_of(sa):",
  "    if unix_bytes(sa) is not None:",
  "        return '4 %s 0'%b64(b'0.0.0.0')",
  "    fam=6 if len(sa)>2 else 4",
  "    return '%d %s %d'%(fam,b64(sa[0].encode()),sa[1])",
  "def tls_ctx(mode,cafiles,capem):",
  "    ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)",
  "    if mode in (1,2):",
  "        ctx.check_hostname=False",
  "        ctx.verify_mode=ssl.CERT_NONE",
  "    else:",
  "        ctx.load_default_certs()",
  "        for path in cafiles:",
  "            try:",
  "                ctx.load_verify_locations(cafile=path)",
  "            except ssl.SSLError:",
  "                pass",
  "        if capem:",
  "            try:",
  "                ctx.load_verify_locations(cadata=capem.decode())",
  "            except Exception:",
  "                pass",
  "    return ctx",
  "def tls_verify_ss(ss,sni):",
  "    der=ss.getpeercert(binary_form=True)",
  "    if not der:",
  "        return False",
  "    pem=ssl.DER_cert_to_PEM_cert(der)",
  "    fd,path=tempfile.mkstemp()",
  "    try:",
  "        os.write(fd,pem.encode()); os.close(fd)",
  "        info=ssl._ssl._test_decode_cert(path)",
  "    finally:",
  "        try: os.unlink(path)",
  "        except OSError: pass",
  "    if info.get('subject')!=info.get('issuer'):",
  "        return False",
  "    names=[v for k,v in info.get('subjectAltName',())]",
  "    if not names:",
  "        names=[v for rdn in info.get('subject',()) for k,v in rdn if k=='commonName']",
  "    return sni in names",
  "def tls_wrap(sock,sni,mode,cafiles,capem):",
  "    ctx=tls_ctx(mode,cafiles,capem)",
  "    sock.settimeout(15)",
  "    ss=ctx.wrap_socket(sock,server_hostname=sni if sni else None)",
  "    if mode==2 and not tls_verify_ss(ss,sni):",
  "        ss.close()",
  "        raise ssl.SSLCertVerificationError('verify self-signed failed')",
  "    return ss",
  "def tls_args(parts,base):",
  "    sni=unb64(parts[base]).decode()",
  "    mode=int(parts[base+1])",
  "    cafiles=unb64(parts[base+2]).decode().split(chr(10)) if parts[base+2]!='-' else []",
  "    capem=unb64(parts[base+3])",
  "    return sni,mode,cafiles,capem",
  "class ShapedErr(Exception):",
  "    def __init__(self,code):",
  "        self.code=code",
  "_shaped_lib=[None]",
  "def shaped_lib():",
  "    if _shaped_lib[0] is not None:",
  "        return _shaped_lib[0]",
  "    import ctypes,ctypes.util",
  "    lib=ctypes.CDLL(ctypes.util.find_library('ssl') or 'libssl.so.3')",
  "    cry=ctypes.CDLL(ctypes.util.find_library('crypto') or 'libcrypto.so.3')",
  "    VP=ctypes.c_void_p",
  "    def sig(f,rest,args):",
  "        f.restype=rest; f.argtypes=args",
  "    sig(lib.TLS_client_method,VP,[])",
  "    sig(lib.SSL_CTX_new,VP,[VP])",
  "    sig(lib.SSL_CTX_ctrl,ctypes.c_long,[VP,ctypes.c_int,ctypes.c_long,VP])",
  "    sig(lib.SSL_ctrl,ctypes.c_long,[VP,ctypes.c_int,ctypes.c_long,VP])",
  "    sig(lib.SSL_CTX_set_ciphersuites,ctypes.c_int,[VP,ctypes.c_char_p])",
  "    sig(lib.SSL_CTX_set_alpn_protos,ctypes.c_int,[VP,VP,ctypes.c_uint])",
  "    sig(lib.SSL_CTX_set_verify,None,[VP,ctypes.c_int,VP])",
  "    sig(lib.SSL_CTX_load_verify_locations,ctypes.c_int,[VP,ctypes.c_char_p,ctypes.c_char_p])",
  "    sig(lib.SSL_CTX_set_default_verify_paths,ctypes.c_int,[VP])",
  "    sig(lib.SSL_CTX_use_certificate_chain_file,ctypes.c_int,[VP,ctypes.c_char_p])",
  "    sig(lib.SSL_CTX_use_PrivateKey_file,ctypes.c_int,[VP,ctypes.c_char_p,ctypes.c_int])",
  "    sig(lib.SSL_CTX_check_private_key,ctypes.c_int,[VP])",
  "    sig(lib.SSL_new,VP,[VP])",
  "    sig(lib.SSL_set_fd,ctypes.c_int,[VP,ctypes.c_int])",
  "    sig(lib.SSL_connect,ctypes.c_int,[VP])",
  "    sig(lib.DTLS_server_method,VP,[])",
  "    sig(lib.SSL_CTX_set_cipher_list,ctypes.c_int,[VP,ctypes.c_char_p])",
  "    sig(lib.BIO_new,VP,[VP])",
  "    sig(lib.BIO_s_mem,VP,[])",
  "    sig(lib.BIO_read,ctypes.c_int,[VP,VP,ctypes.c_int])",
  "    sig(lib.BIO_write,ctypes.c_int,[VP,VP,ctypes.c_int])",
  "    sig(lib.BIO_ctrl,ctypes.c_long,[VP,ctypes.c_int,ctypes.c_long,VP])",
  "    sig(lib.SSL_set_bio,None,[VP,VP,VP])",
  "    sig(lib.SSL_accept,ctypes.c_int,[VP])",
  "    sig(lib.SSL_read,ctypes.c_int,[VP,VP,ctypes.c_int])",
  "    sig(lib.SSL_write,ctypes.c_int,[VP,VP,ctypes.c_int])",
  "    sig(lib.SSL_shutdown,ctypes.c_int,[VP])",
  "    sig(lib.SSL_get_error,ctypes.c_int,[VP,ctypes.c_int])",
  "    sig(lib.SSL_get_verify_result,ctypes.c_long,[VP])",
  "    sig(lib.SSL_get1_peer_certificate,VP,[VP])",
  "    sig(lib.SSL_get_current_cipher,VP,[VP])",
  "    sig(lib.SSL_CIPHER_get_name,ctypes.c_char_p,[VP])",
  "    sig(lib.SSL_get0_alpn_selected,None,[VP,ctypes.POINTER(VP),ctypes.POINTER(ctypes.c_uint)])",
  "    sig(lib.SSL_free,None,[VP])",
  "    sig(lib.SSL_CTX_free,None,[VP])",
  "    sig(cry.i2d_X509,ctypes.c_int,[VP,ctypes.POINTER(VP)])",
  "    sig(cry.X509_free,None,[VP])",
  "    sig(cry.CRYPTO_free,None,[VP,VP,ctypes.c_int])",
  "    sig(cry.ERR_peek_error,ctypes.c_ulong,[])",
  "    sig(cry.ERR_reason_error_string,ctypes.c_char_p,[ctypes.c_ulong])",
  "    sig(cry.ERR_clear_error,None,[])",
  "    _shaped_lib[0]=(lib,cry,ctypes)",
  "    return _shaped_lib[0]",
  "class ShapedConn:",
  "    def __init__(self,sock,ctx,sslobj):",
  "        self.sock=sock; self.ctx=ctx; self.ssl=sslobj; self.closed=False",
  "    def recv(self,n,flags=0):",
  "        if n<=0:",
  "            return b''",
  "        lib,cry,ctypes=shaped_lib()",
  "        buf=ctypes.create_string_buffer(n)",
  "        r=lib.SSL_read(self.ssl,buf,n)",
  "        if r>0:",
  "            return buf.raw[:r]",
  "        if lib.SSL_get_error(self.ssl,r)==6:",
  "            raise ssl.SSLZeroReturnError('close notify')",
  "        reason=cry.ERR_reason_error_string(cry.ERR_peek_error()) or b''",
  "        if b'alert' in reason.lower():",
  "            cry.ERR_clear_error()",
  "            raise ssl.SSLZeroReturnError('alert')",
  "        raise OSError('ssl read failed')",
  "    def sendall(self,data):",
  "        lib,cry,ctypes=shaped_lib()",
  "        off=0",
  "        while off<len(data):",
  "            r=lib.SSL_write(self.ssl,data[off:],len(data)-off)",
  "            if r<=0:",
  "                raise OSError('ssl write failed')",
  "            off+=r",
  "    def settimeout(self,t):",
  "        self.sock.setblocking(True)",
  "        if t is None:",
  "            tv=struct.pack('ll',0,0)",
  "        else:",
  "            tv=struct.pack('ll',int(t),int((t-int(t))*1000000))",
  "        self.sock.setsockopt(socket.SOL_SOCKET,socket.SO_RCVTIMEO,tv)",
  "        self.sock.setsockopt(socket.SOL_SOCKET,socket.SO_SNDTIMEO,tv)",
  "    def unwrap(self):",
  "        lib,cry,ctypes=shaped_lib()",
  "        return lib.SSL_shutdown(self.ssl)",
  "    def close(self):",
  "        if self.closed:",
  "            return",
  "        self.closed=True",
  "        lib,cry,ctypes=shaped_lib()",
  "        try:",
  "            lib.SSL_free(self.ssl)",
  "        except Exception:",
  "            pass",
  "        try:",
  "            lib.SSL_CTX_free(self.ctx)",
  "        except Exception:",
  "            pass",
  "        try:",
  "            self.sock.close()",
  "        except Exception:",
  "            pass",
  "    def getpeername(self):",
  "        return self.sock.getpeername()",
  "    def getsockname(self):",
  "        return self.sock.getsockname()",
  "    def fileno(self):",
  "        return self.sock.fileno()",
  "def shaped_pem_certs(pem):",
  "    out=[];pos=0",
  "    begin=b'-----BEGIN CERTIFICATE-----'",
  "    end=b'-----END CERTIFICATE-----'",
  "    alpha=b'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/='",
  "    while True:",
  "        i=pem.find(begin,pos)",
  "        if i<0:",
  "            break",
  "        start=i+len(begin)",
  "        j=pem.find(end,start)",
  "        if j<0:",
  "            break",
  "        body=bytes(c for c in pem[start:j] if c in alpha)",
  "        pos=j+len(end)",
  "        if len(body)%4!=0:",
  "            continue",
  "        ok=True;der=b''",
  "        for g in range(0,len(body),4):",
  "            grp=body[g:g+4]",
  "            if grp[0]==61 or grp[1]==61:",
  "                ok=False;break",
  "            try:",
  "                raw=base64.b64decode(grp.replace(b'=',b'A'))",
  "            except Exception:",
  "                ok=False;break",
  "            if grp[2]==61:",
  "                raw=raw[:1]",
  "            elif grp[3]==61:",
  "                raw=raw[:2]",
  "            der+=raw",
  "        if ok:",
  "            out.append(der)",
  "    return out",
  "def shaped_ca_filtered(pem,err):",
  "    kept=[d for d in shaped_pem_certs(pem)",
  "          if d and ossl_ok(['x509','-inform','DER','-noout'],d)]",
  "    if not kept:",
  "        raise ShapedErr(err)",
  "    return b''.join(pem_wrap(b'CERTIFICATE',d) for d in kept)",
  "def shaped_name_match(pat,host):",
  "    pat=pat.lower();host=host.lower()",
  "    if pat.startswith('*.'):",
  "        suffix=pat[1:]",
  "        return (len(host)>len(suffix) and host.endswith(suffix)",
  "                and '.' not in host[:len(host)-len(suffix)])",
  "    return pat==host",
  "def shaped_host_ok(peer,spec):",
  "    if not peer:",
  "        return False",
  "    pem=ssl.DER_cert_to_PEM_cert(peer)",
  "    fd,path=tempfile.mkstemp()",
  "    try:",
  "        os.write(fd,pem.encode());os.close(fd)",
  "        info=ssl._ssl._test_decode_cert(path)",
  "    except Exception:",
  "        return False",
  "    finally:",
  "        try:",
  "            os.unlink(path)",
  "        except OSError:",
  "            pass",
  "    san=info.get('subjectAltName',())",
  "    if spec.get('verify_ip'):",
  "        return spec['verify_ip'] in [v for k,v in san if k=='IP Address']",
  "    host=spec.get('verify_host') or ''",
  "    dns=[v for k,v in san if k=='DNS']",
  "    if dns:",
  "        return any(shaped_name_match(p,host) for p in dns)",
  "    cns=[v for rdn in info.get('subject',()) for k,v in rdn",
  "         if k=='commonName']",
  "    return bool(cns) and shaped_name_match(cns[-1],host)",
  "def shaped_tmp(data,paths):",
  "    fd,path=tempfile.mkstemp()",
  "    os.write(fd,data);os.close(fd);paths.append(path)",
  "    return path",
  "def shaped_wrap(sock,spec):",
  "    lib,cry,ctypes=shaped_lib()",
  "    ctx=lib.SSL_CTX_new(lib.TLS_client_method())",
  "    if not ctx:",
  "        raise ShapedErr(-5)",
  "    sslobj=None;paths=[]",
  "    try:",
  "        lib.SSL_CTX_ctrl(ctx,123,0x0304,None)",
  "        lib.SSL_CTX_ctrl(ctx,124,0x0304,None)",
  "        if spec.get('suites'):",
  "            lib.SSL_CTX_set_ciphersuites(",
  "                ctx,':'.join(spec['suites']).encode())",
  "        for code,key in ((92,'groups'),(98,'sigalgs')):",
  "            kept=[]",
  "            for nm in spec.get(key) or []:",
  "                trial=kept+[nm]",
  "                if lib.SSL_CTX_ctrl(ctx,code,0,",
  "                                    ':'.join(trial).encode()):",
  "                    kept=trial",
  "        if spec.get('alpn'):",
  "            wire=b''.join(",
  "                bytes([len(a.encode('latin1'))])+a.encode('latin1')",
  "                for a in spec['alpn'])",
  "            lib.SSL_CTX_set_alpn_protos(ctx,wire,len(wire))",
  "        if spec.get('insecure'):",
  "            lib.SSL_CTX_set_verify(ctx,0,None)",
  "        else:",
  "            lib.SSL_CTX_set_verify(ctx,1,None)",
  "            if spec.get('ca_mode')=='replace':",
  "                pem=shaped_ca_filtered(",
  "                    spec['ca_pem'].encode('latin1'),",
  "                    spec.get('ca_err',-5))",
  "                path=shaped_tmp(pem,paths)",
  "                if not lib.SSL_CTX_load_verify_locations(",
  "                        ctx,path.encode(),None):",
  "                    raise ShapedErr(spec.get('ca_err',-5))",
  "            else:",
  "                lib.SSL_CTX_set_default_verify_paths(ctx)",
  "                for gpem in spec.get('global_pems') or []:",
  "                    try:",
  "                        pem=shaped_ca_filtered(",
  "                            gpem.encode('latin1'),-5)",
  "                    except ShapedErr:",
  "                        continue",
  "                    path=shaped_tmp(pem,paths)",
  "                    lib.SSL_CTX_load_verify_locations(",
  "                        ctx,path.encode(),None)",
  "        if spec.get('cert_pem'):",
  "            cpath=shaped_tmp(spec['cert_pem'].encode('latin1'),paths)",
  "            kpath=shaped_tmp(spec['key_pem'].encode('latin1'),paths)",
  "            if not lib.SSL_CTX_use_certificate_chain_file(",
  "                    ctx,cpath.encode()):",
  "                raise ShapedErr(-5)",
  "            if not lib.SSL_CTX_use_PrivateKey_file(",
  "                    ctx,kpath.encode(),1):",
  "                raise ShapedErr(-5)",
  "            if not lib.SSL_CTX_check_private_key(ctx):",
  "                raise ShapedErr(-5)",
  "        sslobj=lib.SSL_new(ctx)",
  "        if not sslobj:",
  "            raise ShapedErr(-5)",
  "        if spec.get('sni_send'):",
  "            lib.SSL_ctrl(sslobj,55,0,spec['sni'].encode('latin1'))",
  "        conn=ShapedConn(sock,ctx,sslobj)",
  "        conn.settimeout(15)",
  "        if not lib.SSL_set_fd(sslobj,sock.fileno()):",
  "            raise ShapedErr(-5)",
  "        r=lib.SSL_connect(sslobj)",
  "        if r!=1:",
  "            if (not spec.get('insecure')",
  "                    and lib.SSL_get_verify_result(sslobj)!=0):",
  "                raise ShapedErr(-100)",
  "            raise ShapedErr(-5)",
  "        cipher=lib.SSL_CIPHER_get_name(",
  "            lib.SSL_get_current_cipher(sslobj)) or b''",
  "        data=ctypes.c_void_p();ln=ctypes.c_uint()",
  "        lib.SSL_get0_alpn_selected(sslobj,ctypes.byref(data),",
  "                                   ctypes.byref(ln))",
  "        alpn=(ctypes.string_at(data.value,ln.value)",
  "              if ln.value else b'')",
  "        peer=b''",
  "        x=lib.SSL_get1_peer_certificate(sslobj)",
  "        if x:",
  "            out=ctypes.c_void_p()",
  "            n=cry.i2d_X509(x,ctypes.byref(out))",
  "            if n>0 and out.value:",
  "                peer=ctypes.string_at(out.value,n)",
  "                cry.CRYPTO_free(out,None,0)",
  "            cry.X509_free(x)",
  "        if not spec.get('insecure') and not shaped_host_ok(peer,spec):",
  "            raise ShapedErr(-100)",
  "        return conn,cipher,alpn,peer",
  "    except BaseException:",
  "        if sslobj:",
  "            try:",
  "                lib.SSL_free(sslobj)",
  "            except Exception:",
  "                pass",
  "        try:",
  "            lib.SSL_CTX_free(ctx)",
  "        except Exception:",
  "            pass",
  "        raise",
  "    finally:",
  "        for path in paths:",
  "            try:",
  "                os.unlink(path)",
  "            except OSError:",
  "                pass",
  "def b64_strict(s):",
  "    clean=bytes(c for c in s if c not in (32,9,13,10))",
  "    n=len(clean)",
  "    if n%4==1:",
  "        return None",
  "    pad=0",
  "    if n>=2 and clean[-1]==61 and clean[-2]==61:",
  "        pad=2",
  "    elif n>=1 and clean[-1]==61:",
  "        pad=1",
  "    if 61 in clean[:n-pad] or (pad>0 and n%4!=0):",
  "        return None",
  "    body=clean[:n-pad]",
  "    alpha=b'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'",
  "    if any(c not in alpha for c in body):",
  "        return None",
  "    try:",
  "        return base64.b64decode(body+b'='*((-len(body))%4))",
  "    except Exception:",
  "        return None",
  "def pem_blocks(label,pem):",
  "    begin=b'-----BEGIN '+label+b'-----'",
  "    end=b'-----END '+label+b'-----'",
  "    out=[];start=0",
  "    while True:",
  "        bs=pem.find(begin,start)",
  "        if bs<0:",
  "            return out",
  "        cs=bs+len(begin)",
  "        es=pem.find(end,cs)",
  "        if es<0:",
  "            return None",
  "        der=b64_strict(pem[cs:es])",
  "        if der is None:",
  "            return None",
  "        out.append(der);start=es+len(end)",
  "def pem_wrap(label,der):",
  "    return (b'-----BEGIN '+label+b'-----\\n'+base64.encodebytes(der)",
  "            +b'-----END '+label+b'-----\\n')",
  "def ossl_ok(args,data):",
  "    try:",
  "        r=subprocess.run(['openssl']+args,input=data,",
  "                         stdout=subprocess.DEVNULL,",
  "                         stderr=subprocess.DEVNULL,timeout=10)",
  "        return r.returncode==0",
  "    except Exception:",
  "        return False",
  "def der_kids(content):",
  "    out=[];pos=0",
  "    while pos<len(content):",
  "        if pos+2>len(content):",
  "            return None",
  "        tag=content[pos];lb=content[pos+1];hdr=pos+2",
  "        if lb<128:",
  "            ln=lb",
  "        else:",
  "            cnt=lb&127",
  "            if cnt==0 or cnt>2 or hdr+cnt>len(content):",
  "                return None",
  "            ln=int.from_bytes(content[hdr:hdr+cnt],'big');hdr+=cnt",
  "        if hdr+ln>len(content):",
  "            return None",
  "        out.append((tag,content[hdr:hdr+ln]));pos=hdr+ln",
  "    return out",
  "def der_top_kids(der):",
  "    kids=der_kids(der)",
  "    if not kids or len(kids)!=1 or kids[0][0]!=0x30:",
  "        return None",
  "    return der_kids(kids[0][1])",
  "def oid_str(content):",
  "    if not content:",
  "        return ''",
  "    parts=[str(content[0]//40),str(content[0]%40)];v=0",
  "    for c in content[1:]:",
  "        v=(v<<7)|(c&127)",
  "        if not c&128:",
  "            parts.append(str(v));v=0",
  "    return '.'.join(parts)",
  "def key_type_ok(label,der):",
  "    kids=der_top_kids(der)",
  "    if kids is None:",
  "        return False",
  "    curves=('1.2.840.10045.3.1.7','1.3.132.0.34')",
  "    if label==b'RSA PRIVATE KEY':",
  "        return True",
  "    if label==b'EC PRIVATE KEY':",
  "        for tag,content in kids[2:]:",
  "            if tag==0xa0:",
  "                inner=der_kids(content)",
  "                if inner and len(inner)==1 and inner[0][0]==6:",
  "                    return oid_str(inner[0][1]) in curves",
  "        return False",
  "    if len(kids)<3 or kids[2][0]!=4:",
  "        return False",
  "    alg=der_kids(kids[1][1]) if kids[1][0]==0x30 else None",
  "    if not alg or alg[0][0]!=6:",
  "        return False",
  "    oid=oid_str(alg[0][1])",
  "    if oid in ('1.2.840.113549.1.1.1','1.2.840.113549.1.1.10',",
  "               '1.3.101.112'):",
  "        return True",
  "    if oid=='1.2.840.10045.2.1':",
  "        return (len(alg)>1 and alg[1][0]==6",
  "                and oid_str(alg[1][1]) in curves)",
  "    return False",
  "def load_chain_ok(certpem,keypem):",
  "    paths=[]",
  "    try:",
  "        for data in (certpem,keypem):",
  "            fd,path=tempfile.mkstemp()",
  "            os.write(fd,data);os.close(fd);paths.append(path)",
  "        ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)",
  "        ctx.load_cert_chain(paths[0],paths[1])",
  "        return True",
  "    except Exception:",
  "        return False",
  "    finally:",
  "        for path in paths:",
  "            try:",
  "                os.unlink(path)",
  "            except OSError:",
  "                pass",
  "def server_ctx(certpem,keypem,alpn,require,ca):",
  "    ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)",
  "    ctx.minimum_version=ssl.TLSVersion.TLSv1_3",
  "    ctx.maximum_version=ssl.TLSVersion.TLSv1_3",
  "    paths=[]",
  "    try:",
  "        for data in (certpem,keypem):",
  "            fd,path=tempfile.mkstemp()",
  "            os.write(fd,data);os.close(fd);paths.append(path)",
  "        ctx.load_cert_chain(paths[0],paths[1])",
  "    finally:",
  "        for path in paths:",
  "            try:",
  "                os.unlink(path)",
  "            except OSError:",
  "                pass",
  "    if alpn:",
  "        ctx.set_alpn_protocols(alpn)",
  "    if require:",
  "        ctx.verify_mode=ssl.CERT_REQUIRED",
  "        if ca==b'default':",
  "            for path in ('/etc/ssl/certs/ca-certificates.crt',",
  "                         '/etc/pki/tls/certs/ca-bundle.crt',",
  "                         '/etc/ssl/cert.pem','/etc/pki/tls/cert.pem'):",
  "                if os.path.exists(path):",
  "                    ctx.load_verify_locations(cafile=path);break",
  "        else:",
  "            ctx.load_verify_locations(cadata=ca.decode('latin1'))",
  "    return ctx",
  "def recv_exact(sock,n):",
  "    data=b''",
  "    while len(data)<n:",
  "        chunk=sock.recv(n-len(data))",
  "        if not chunk:",
  "            break",
  "        data+=chunk",
  "    return data",
  "def hello_alert(sock,code):",
  "    sock.settimeout(15)",
  "    hdr=recv_exact(sock,5)",
  "    if len(hdr)<5 or hdr[0]!=22:",
  "        return False",
  "    payload=recv_exact(sock,(hdr[3]<<8)|hdr[4])",
  "    if len(payload)<4 or payload[0]!=1:",
  "        return False",
  "    sock.sendall(bytes([21,3,3,0,2,2,code]))",
  "    return True",
  "dtls_sess={}",
  "class DtlsSess:",
  "    def __init__(self,sock,ctx,sslobj,rbio,wbio):",
  "        self.sock=sock;self.ctx=ctx;self.ssl=sslobj",
  "        self.rbio=rbio;self.wbio=wbio",
  "        self.peer=False;self.dead=False",
  "    def drain(self):",
  "        lib,cry,ctypes=shaped_lib()",
  "        while True:",
  "            buf=ctypes.create_string_buffer(65536)",
  "            n=lib.BIO_read(self.wbio,buf,65536)",
  "            if n<=0:",
  "                break",
  "            if self.peer:",
  "                try:",
  "                    self.sock.send(buf.raw[:n])",
  "                except OSError:",
  "                    pass",
  "    def feed(self,timeout):",
  "        lib,cry,ctypes=shaped_lib()",
  "        r,_,_=select.select([self.sock],[],[],timeout)",
  "        if not r:",
  "            return False",
  "        data,addr=self.sock.recvfrom(65536)",
  "        if not self.peer:",
  "            self.peer=True",
  "            try:",
  "                self.sock.connect(addr)",
  "            except OSError:",
  "                pass",
  "        if data:",
  "            lib.BIO_write(self.rbio,data,len(data))",
  "        return True",
  "    def free(self):",
  "        lib,cry,ctypes=shaped_lib()",
  "        lib.SSL_free(self.ssl)",
  "        lib.SSL_CTX_free(self.ctx)",
  "def dtls_accept(sock,certpem,keypem):",
  "    lib,cry,ctypes=shaped_lib()",
  "    ctx=lib.SSL_CTX_new(lib.DTLS_server_method())",
  "    if not ctx:",
  "        raise ShapedErr(-5)",
  "    sess=None;paths=[]",
  "    try:",
  "        lib.SSL_CTX_ctrl(ctx,123,0xfefd,None)",
  "        lib.SSL_CTX_ctrl(ctx,124,0xfefd,None)",
  "        lib.SSL_CTX_set_cipher_list(ctx,",
  "            b'ECDHE-RSA-AES128-GCM-SHA256:'",
  "            b'ECDHE-ECDSA-AES128-GCM-SHA256:'",
  "            b'ECDHE-RSA-AES256-GCM-SHA384:'",
  "            b'ECDHE-ECDSA-AES256-GCM-SHA384')",
  "        lib.SSL_CTX_ctrl(ctx,92,0,b'P-256')",
  "        cpath=shaped_tmp(certpem,paths)",
  "        kpath=shaped_tmp(keypem,paths)",
  "        if not lib.SSL_CTX_use_certificate_chain_file(ctx,cpath.encode()):",
  "            raise ShapedErr(-5)",
  "        if not lib.SSL_CTX_use_PrivateKey_file(ctx,kpath.encode(),1):",
  "            raise ShapedErr(-5)",
  "        if not lib.SSL_CTX_check_private_key(ctx):",
  "            raise ShapedErr(-5)",
  "        sslobj=lib.SSL_new(ctx)",
  "        if not sslobj:",
  "            raise ShapedErr(-5)",
  "        rbio=lib.BIO_new(lib.BIO_s_mem())",
  "        wbio=lib.BIO_new(lib.BIO_s_mem())",
  "        lib.BIO_ctrl(rbio,130,-1,None)",
  "        lib.SSL_set_bio(sslobj,rbio,wbio)",
  "        sess=DtlsSess(sock,ctx,sslobj,rbio,wbio)",
  "        for _ in range(60):",
  "            r=lib.SSL_accept(sslobj)",
  "            sess.drain()",
  "            if r==1:",
  "                return sess",
  "            if lib.SSL_get_error(sslobj,r) not in (2,3):",
  "                raise ShapedErr(-5)",
  "            if not sess.feed(2):",
  "                lib.SSL_ctrl(sslobj,74,0,None)",
  "                sess.drain()",
  "        raise ShapedErr(-5)",
  "    except BaseException:",
  "        if sess is not None:",
  "            sess.free()",
  "        else:",
  "            lib.SSL_CTX_free(ctx)",
  "        raise",
  "    finally:",
  "        for path in paths:",
  "            try:",
  "                os.unlink(path)",
  "            except OSError:",
  "                pass",
  "def dtls_read(sess,cap):",
  "    lib,cry,ctypes=shaped_lib()",
  "    while True:",
  "        buf=ctypes.create_string_buffer(cap)",
  "        n=lib.SSL_read(sess.ssl,buf,cap)",
  "        sess.drain()",
  "        if n>0:",
  "            return buf.raw[:n]",
  "        if lib.SSL_get_error(sess.ssl,n) not in (2,3):",
  "            sess.dead=True",
  "            raise ShapedErr(-5)",
  "        if not sess.feed(30):",
  "            lib.SSL_ctrl(sess.ssl,74,0,None)",
  "            sess.drain()",
  "def dtls_write(sess,data):",
  "    lib,cry,ctypes=shaped_lib()",
  "    off=0",
  "    while off<len(data):",
  "        chunk=data[off:off+8192]",
  "        n=lib.SSL_write(sess.ssl,chunk,len(chunk))",
  "        sess.drain()",
  "        if n<=0:",
  "            sess.dead=True",
  "            raise ShapedErr(-5)",
  "        off+=n",
  "    return len(data)",
  "while True:",
  "    parts=readcmd()",
  "    if parts is None:",
  "        break",
  "    cmd=parts[0]",
  "    try:",
  "        if cmd in ('accept','read','write','uconnect','usendto','usend','urecvfrom','urecvfromnb','upeekfrom','urecv','addr','peek','nonblock','dup','xaccept','xdconnect','xsendto','xrecvfrom','xaddr','xshutdown','poll','tlsstart','tlsshapedstart','tlsread','tlswrite','tlsaccept','tlsclose','dtlsaccept','dtlsread','dtlswrite','dtlsclose') and int(parts[1]) not in socks:",
  "            raise OSError(9,'bad id')",
  "        if cmd=='listen' or cmd=='connect':",
  "            fam=socket.AF_INET6 if parts[1]=='6' else socket.AF_INET",
  "            ip=unb64(parts[2]).decode()",
  "            port=int(parts[3]); scope=int(parts[4])",
  "            addr=(ip,port,0,scope) if fam==socket.AF_INET6 else (ip,port)",
  "            s=socket.socket(fam,socket.SOCK_STREAM)",
  "            try:",
  "                if cmd=='listen':",
  "                    s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)",
  "                    s.bind(addr)",
  "                    s.listen(int(parts[5]) if len(parts)>5 else 128)",
  "                    send('ok %d %d'%(alloc(s),s.getsockname()[1]))",
  "                else:",
  "                    s.connect(addr)",
  "                    send('ok %d'%alloc(s))",
  "            except BaseException:",
  "                s.close()",
  "                raise",
  "        elif cmd=='accept':",
  "            c,peer=socks[int(parts[1])].accept()",
  "            send('ok %d %s'%(alloc(c),addr_of(peer)))",
  "        elif cmd=='read':",
  "            data=socks[int(parts[1])].recv(int(parts[2]))",
  "            send('ok %d %s'%(len(data),b64(data)))",
  "        elif cmd=='write':",
  "            data=unb64(parts[2])",
  "            send('ok %d'%socks[int(parts[1])].send(data))",
  "        elif cmd=='ubind' or cmd=='uconnect' or cmd=='usendto':",
  "            fam=socket.AF_INET6 if parts[2 if cmd!='ubind' else 1]=='6' else socket.AF_INET",
  "            base=1 if cmd=='ubind' else 2",
  "            ip=unb64(parts[base+1]).decode()",
  "            port=int(parts[base+2]); scope=int(parts[base+3])",
  "            addr=(ip,port,0,scope) if fam==socket.AF_INET6 else (ip,port)",
  "            if cmd=='ubind':",
  "                s=socket.socket(fam,socket.SOCK_DGRAM)",
  "                try:",
  "                    s.bind(addr)",
  "                    send('ok %d'%alloc(s))",
  "                except BaseException:",
  "                    s.close()",
  "                    raise",
  "            elif cmd=='uconnect':",
  "                socks[int(parts[1])].connect(addr)",
  "                send('ok')",
  "            else:",
  "                data=unb64(parts[6])",
  "                send('ok %d'%socks[int(parts[1])].sendto(data,addr))",
  "        elif cmd=='usend':",
  "            data=unb64(parts[2])",
  "            send('ok %d'%socks[int(parts[1])].send(data))",
  "        elif cmd=='urecvfrom':",
  "            data,peer=socks[int(parts[1])].recvfrom(int(parts[2]))",
  "            send('ok %d %s %s'%(len(data),b64(data),addr_of(peer)))",
  "        elif cmd=='upeekfrom':",
  "            data,peer=socks[int(parts[1])].recvfrom(int(parts[2]),socket.MSG_PEEK)",
  "            send('ok %d %s %s'%(len(data),b64(data),addr_of(peer)))",
  "        elif cmd=='urecvfromnb':",
  "            data,peer=socks[int(parts[1])].recvfrom(int(parts[2]),socket.MSG_DONTWAIT)",
  "            send('ok %d %s %s'%(len(data),b64(data),addr_of(peer)))",
  "        elif cmd=='urecv':",
  "            data=socks[int(parts[1])].recv(int(parts[2]))",
  "            send('ok %d %s'%(len(data),b64(data)))",
  "        elif cmd=='addr':",
  "            s=socks[int(parts[1])]",
  "            sa=s.getpeername() if parts[2]=='1' else s.getsockname()",
  "            send('ok '+addr_of(sa))",
  "        elif cmd=='peek':",
  "            data=socks[int(parts[1])].recv(int(parts[2]),socket.MSG_PEEK)",
  "            send('ok %d %s'%(len(data),b64(data)))",
  "        elif cmd=='nonblock':",
  "            socks[int(parts[1])].setblocking(parts[2]=='0')",
  "            send('ok')",
  "        elif cmd=='dup':",
  "            send('ok %d'%alloc(socks[int(parts[1])].dup()))",
  "        elif cmd=='connect_timeout':",
  "            fam=socket.AF_INET6 if parts[1]=='6' else socket.AF_INET",
  "            ip=unb64(parts[2]).decode()",
  "            port=int(parts[3]); scope=int(parts[4]); tns=int(parts[5])",
  "            addr=(ip,port,0,scope) if fam==socket.AF_INET6 else (ip,port)",
  "            s=socket.socket(fam,socket.SOCK_STREAM)",
  "            ok=False",
  "            try:",
  "                s.setblocking(False)",
  "                err=s.connect_ex(addr)",
  "                if err==0:",
  "                    ok=True",
  "                elif err in (errno.EINPROGRESS,errno.EALREADY,errno.EWOULDBLOCK):",
  "                    t=tns/1000000000.0 if tns>0 else 0.0",
  "                    _r,w,_x=select.select([],[s],[],t)",
  "                    ok=bool(w) and s.getsockopt(socket.SOL_SOCKET,socket.SO_ERROR)==0",
  "            except Exception:",
  "                ok=False",
  "            if ok:",
  "                s.setblocking(True)",
  "                send('ok %d'%alloc(s))",
  "            else:",
  "                s.close()",
  "                send('fail')",
  "        elif cmd in ('xlisten','xconnect','xbind'):",
  "            typ=socket.SOCK_DGRAM if cmd=='xbind' else socket.SOCK_STREAM",
  "            s=socket.socket(socket.AF_UNIX,typ)",
  "            try:",
  "                if cmd=='xlisten':",
  "                    s.bind(unb64(parts[1]))",
  "                    s.listen(128)",
  "                elif cmd=='xconnect':",
  "                    s.connect(unb64(parts[1]))",
  "                else:",
  "                    s.bind(unb64(parts[1]))",
  "                send('ok %d'%alloc(s))",
  "            except BaseException:",
  "                s.close()",
  "                raise",
  "        elif cmd=='xaccept':",
  "            c,peer=socks[int(parts[1])].accept()",
  "            pb=unix_bytes(peer)",
  "            send('ok %d %s'%(alloc(c),b64(pb if pb is not None else b'')))",
  "        elif cmd=='xpair':",
  "            typ=socket.SOCK_DGRAM if parts[1]=='2' else socket.SOCK_STREAM",
  "            a,b=socket.socketpair(socket.AF_UNIX,typ)",
  "            send('ok %d %d'%(alloc(a),alloc(b)))",
  "        elif cmd=='xdgram':",
  "            send('ok %d'%alloc(socket.socket(socket.AF_UNIX,socket.SOCK_DGRAM)))",
  "        elif cmd=='xdconnect':",
  "            socks[int(parts[1])].connect(unb64(parts[2]))",
  "            send('ok')",
  "        elif cmd=='xsendto':",
  "            send('ok %d'%socks[int(parts[1])].sendto(unb64(parts[3]),unb64(parts[2])))",
  "        elif cmd=='xrecvfrom':",
  "            flags=socket.MSG_PEEK if parts[3]=='1' else 0",
  "            data,peer=socks[int(parts[1])].recvfrom(int(parts[2]),flags)",
  "            pb=unix_bytes(peer)",
  "            send('ok %d %s %s'%(len(data),b64(data),b64(pb if pb is not None else b'')))",
  "        elif cmd=='xaddr':",
  "            s=socks[int(parts[1])]",
  "            sa=s.getpeername() if parts[2]=='1' else s.getsockname()",
  "            pb=unix_bytes(sa)",
  "            send('ok '+b64(pb if pb is not None else b''))",
  "        elif cmd=='xshutdown':",
  "            socks[int(parts[1])].shutdown(int(parts[2]))",
  "            send('ok')",
  "        elif cmd=='tlsconnect':",
  "            host=unb64(parts[1]).decode(); port=int(parts[2])",
  "            sni,mode,cafiles,capem=tls_args(parts,3)",
  "            sock=socket.socket(socket.AF_INET,socket.SOCK_STREAM)",
  "            try:",
  "                sock.settimeout(15)",
  "                sock.connect((socket.gethostbyname(host),port))",
  "                ss=tls_wrap(sock,sni,mode,cafiles,capem)",
  "                cipher=(ss.cipher() or ('',))[0].encode()",
  "                sel=(ss.selected_alpn_protocol() or '').encode()",
  "                peer=ss.getpeercert(binary_form=True) or b''",
  "                send('ok %d %s %s %s'%(alloc(ss),b64(cipher),b64(sel),b64(peer)))",
  "            except ssl.SSLCertVerificationError:",
  "                sock.close(); send('tlserr -100')",
  "            except BaseException:",
  "                sock.close(); send('tlserr -5')",
  "        elif cmd=='tlsstart':",
  "            sid=int(parts[1])",
  "            sni,mode,cafiles,capem=tls_args(parts,2)",
  "            sock=socks[sid]",
  "            try:",
  "                ss=tls_wrap(sock,sni,mode,cafiles,capem)",
  "                socks[sid]=ss",
  "                cipher=(ss.cipher() or ('',))[0].encode()",
  "                sel=(ss.selected_alpn_protocol() or '').encode()",
  "                peer=ss.getpeercert(binary_form=True) or b''",
  "                send('ok %s %s %s'%(b64(cipher),b64(sel),b64(peer)))",
  "            except ssl.SSLCertVerificationError:",
  "                socks.pop(sid,None); sock.close(); send('tlserr -100')",
  "            except BaseException:",
  "                socks.pop(sid,None); sock.close(); send('tlserr -5')",
  "        elif cmd=='tlsshaped':",
  "            host=unb64(parts[1]).decode('latin1'); port=int(parts[2])",
  "            spec=json.loads(unb64(parts[3]).decode('latin1'))",
  "            sock=socket.socket(socket.AF_INET,socket.SOCK_STREAM)",
  "            try:",
  "                sock.settimeout(15)",
  "                sock.connect((socket.gethostbyname(host),port))",
  "                conn,cipher,alpn,peer=shaped_wrap(sock,spec)",
  "                send('ok %d %s %s %s'%(alloc(conn),b64(cipher),b64(alpn),b64(peer)))",
  "            except ShapedErr as e:",
  "                sock.close(); send('tlserr %d'%e.code)",
  "            except BaseException:",
  "                sock.close(); send('tlserr -5')",
  "        elif cmd=='tlsshapedstart':",
  "            sid=int(parts[1])",
  "            spec=json.loads(unb64(parts[2]).decode('latin1'))",
  "            sock=socks[sid]",
  "            try:",
  "                conn,cipher,alpn,peer=shaped_wrap(sock,spec)",
  "                socks[sid]=conn",
  "                send('ok %s %s %s'%(b64(cipher),b64(alpn),b64(peer)))",
  "            except ShapedErr as e:",
  "                socks.pop(sid,None)",
  "                try:",
  "                    sock.close()",
  "                except Exception:",
  "                    pass",
  "                send('tlserr %d'%e.code)",
  "            except BaseException:",
  "                socks.pop(sid,None)",
  "                try:",
  "                    sock.close()",
  "                except Exception:",
  "                    pass",
  "                send('tlserr -5')",
  "        elif cmd=='tlsread':",
  "            try:",
  "                data=socks[int(parts[1])].recv(int(parts[2]))",
  "                send('ok %d %s'%(len(data),b64(data)) if data else 'eof')",
  "            except ssl.SSLZeroReturnError:",
  "                send('eof')",
  "            except BaseException:",
  "                send('tlserr -5')",
  "        elif cmd=='tlswrite':",
  "            try:",
  "                data=unb64(parts[2])",
  "                socks[int(parts[1])].sendall(data)",
  "                send('ok %d'%len(data))",
  "            except BaseException:",
  "                send('tlserr -5')",
  "        elif cmd=='tlsctxcheck':",
  "            mode=int(parts[1])",
  "            certpem=unb64(parts[2]);keypem=unb64(parts[3])",
  "            pemerr=-22 if mode==0 else -5",
  "            code=None;broken=0;certout=b'';keyout=b''",
  "            if not certpem or not keypem:",
  "                code=pemerr",
  "            else:",
  "                certders=pem_blocks(b'CERTIFICATE',certpem)",
  "                if certders is None or not certders:",
  "                    code=pemerr",
  "                else:",
  "                    keyfound=None",
  "                    for label in (b'PRIVATE KEY',b'RSA PRIVATE KEY',",
  "                                  b'EC PRIVATE KEY'):",
  "                        ders=pem_blocks(label,keypem)",
  "                        if ders is None:",
  "                            code=pemerr;break",
  "                        if ders:",
  "                            keyfound=(label,ders[0]);break",
  "                    if code is None and keyfound is None:",
  "                        code=pemerr",
  "                    if code is None:",
  "                        label,kder=keyfound",
  "                        keyout=pem_wrap(label,kder)",
  "                        kept=certders if mode==0 else certders[:1]",
  "                        if (not ossl_ok(['pkey','-noout'],keyout)",
  "                                or not key_type_ok(label,kder)):",
  "                            code=-5",
  "                        elif not all(d and ossl_ok(",
  "                                ['x509','-inform','DER','-noout'],d)",
  "                                for d in kept):",
  "                            code=-5",
  "                        else:",
  "                            certout=b''.join(",
  "                                pem_wrap(b'CERTIFICATE',d) for d in kept)",
  "                            if not load_chain_ok(certout,keyout):",
  "                                if mode==0:",
  "                                    code=-5",
  "                                else:",
  "                                    broken=1",
  "            if code is not None:",
  "                send('tlserr %d'%code)",
  "            else:",
  "                send('ok %s %s %d'%(b64(certout),b64(keyout),broken))",
  "        elif cmd=='tlsaccept':",
  "            sid=int(parts[1]);sock=socks[sid]",
  "            certpem=unb64(parts[2]);keypem=unb64(parts[3])",
  "            alpn=(unb64(parts[4]).decode('latin1').split(chr(10))",
  "                  if parts[4]!='-' else [])",
  "            maxv=int(parts[5]);require=int(parts[6])",
  "            ca=parts[7].encode() if parts[7]=='default' else unb64(parts[7])",
  "            broken=int(parts[8])",
  "            if broken or maxv==2:",
  "                try:",
  "                    ok=hello_alert(sock,70 if maxv==2 else 80)",
  "                except Exception:",
  "                    ok=False",
  "                send('tlserr %d'%(-1 if maxv==2 and ok else -5))",
  "            else:",
  "                try:",
  "                    ctx=server_ctx(certpem,keypem,alpn,require,ca)",
  "                    sock.settimeout(15)",
  "                    ss=ctx.wrap_socket(sock,server_side=True)",
  "                    socks[sid]=ss",
  "                    cipher=ss.cipher()[0].encode()",
  "                    sel=(ss.selected_alpn_protocol() or '').encode()",
  "                    peer=ss.getpeercert(binary_form=True) or b''",
  "                    send('ok %s %s %s'%(b64(cipher),b64(sel),b64(peer)))",
  "                except ssl.SSLError as e:",
  "                    socks.pop(sid,None)",
  "                    try:",
  "                        sock.close()",
  "                    except Exception:",
  "                        pass",
  "                    msg=str(e).lower()",
  "                    certish=any(t in msg for t in (",
  "                        'certificate required','peer did not return',",
  "                        'unknown ca','bad certificate',",
  "                        'certificate verify','self signed',",
  "                        'self-signed','unable to get local issuer',",
  "                        'certificate expired','certificate revoked'))",
  "                    send('tlserr %d'%(-100 if require and certish else -5))",
  "                except BaseException:",
  "                    socks.pop(sid,None)",
  "                    try:",
  "                        sock.close()",
  "                    except Exception:",
  "                        pass",
  "                    send('tlserr -5')",
  "        elif cmd=='dtlsaccept':",
  "            sid=int(parts[1])",
  "            try:",
  "                old=dtls_sess.pop(sid,None)",
  "                if old is not None:",
  "                    old.free()",
  "                dtls_sess[sid]=dtls_accept(socks[sid],",
  "                    unb64(parts[2]),unb64(parts[3]))",
  "                send('ok')",
  "            except BaseException:",
  "                send('tlserr -5')",
  "        elif cmd=='dtlsread':",
  "            sess=dtls_sess.get(int(parts[1]))",
  "            if sess is None or sess.dead:",
  "                send('tlserr -5')",
  "            else:",
  "                try:",
  "                    data=dtls_read(sess,int(parts[2]))",
  "                    send('ok %d %s'%(len(data),b64(data)))",
  "                except BaseException:",
  "                    send('tlserr -5')",
  "        elif cmd=='dtlswrite':",
  "            sess=dtls_sess.get(int(parts[1]))",
  "            if sess is None or sess.dead:",
  "                send('tlserr -5')",
  "            else:",
  "                try:",
  "                    send('ok %d'%dtls_write(sess,unb64(parts[2])))",
  "                except BaseException:",
  "                    send('tlserr -5')",
  "        elif cmd=='dtlsclose':",
  "            sess=dtls_sess.pop(int(parts[1]),None)",
  "            if sess is not None:",
  "                try:",
  "                    if not sess.dead:",
  "                        lib,cry,ctypes=shaped_lib()",
  "                        lib.SSL_shutdown(sess.ssl)",
  "                        sess.drain()",
  "                except Exception:",
  "                    pass",
  "                sess.free()",
  "            send('ok')",
  "        elif cmd=='tlsclose':",
  "            s=socks.pop(int(parts[1]),None)",
  "            if s is not None:",
  "                try:",
  "                    s.settimeout(0.3)",
  "                    s.unwrap()",
  "                except Exception:",
  "                    pass",
  "                try:",
  "                    s.close()",
  "                except Exception:",
  "                    pass",
  "            send('ok')",
  "        elif cmd=='poll':",
  "            interests=int(parts[2])",
  "            rlist,wlist,_x=select.select([socks[int(parts[1])]] if interests&1 else [],[socks[int(parts[1])]] if interests&2 else [],[],int(parts[3])/1000.0)",
  "            send('ok %d'%((1 if rlist else 0)|(2 if wlist else 0)))",
  "        elif cmd=='close':",
  "            s=socks.pop(int(parts[1]),None)",
  "            if s is not None:",
  "                try:",
  "                    s.close()",
  "                except OSError:",
  "                    pass",
  "            send('ok')",
  "        else:",
  "            send('err 0')",
  "    except OSError as e:",
  "        try:",
  "            send('err %d'%(e.errno or 0))",
  "        except Exception:",
  "            break",
  "    except Exception:",
  "        try:",
  "            send('err 0')",
  "        except Exception:",
  "            break",
].join("\n");
let __net_sess = null;
let __net_sess_dead = false;
function __net_supervisor() {
  if (__net_sess) return __net_sess;
  if (__net_sess_dead) return null;
  const cp = __node_cp();
  if (!cp || !cp.spawn || !__node_fs()) { __net_sess_dead = true; return null; }
  let child;
  try {
    child = cp.spawn("python3", ["-c", __NET_HELPER],
      { stdio: ["ignore", "ignore", "inherit", "pipe"] });
  } catch (e) { __net_sess_dead = true; return null; }
  child.on("error", function () {});
  const sock = child.stdio && child.stdio[3];
  const fd = sock && sock._handle && sock._handle.fd;
  if (typeof fd !== "number" || !__make_blocking(fd)) {
    try { child.kill(); } catch (e) {}
    __net_sess_dead = true;
    return null;
  }
  if (child.unref) child.unref();
  if (sock.unref) sock.unref();
  __net_sess = { child: child, fd: fd, buf: "" };
  return __net_sess;
}
function __net_cmd(line) {
  const sess = __net_supervisor();
  if (!sess) return null;
  const resp = __pty_cmd(sess, line);
  if (resp === null) { __net_sess = null; __net_sess_dead = true; }
  return resp;
}
function __net_errno_code(n) {
  switch (n) {
    case 2: return 3;
    case 1: case 13: return 4;
    case 22: case 14: return 1;
    case 9: return 2;
    case 12: return 5;
    default: return 6;
  }
}
function __net_err_resp(resp) {
  if (!resp) return 6;
  const p = resp.split(" ");
  return p[0] === "err" ? __net_errno_code(parseInt(p[1], 10) || 0) : 6;
}
function __net_na_from(fam, ipB64, port) {
  const ipText = __latin1(Buffer.from(ipB64 || "", "base64"));
  if (fam === 6) {
    const b16 = __parse_ipv6(ipText);
    return { ip: b16 || new Uint8Array(16), port: port, v6: true, scope: 0 };
  }
  const b4 = __parse_ipv4(ipText);
  return { ip: b4 || new Uint8Array(4), port: port, v6: false, scope: 0 };
}
function __net_tcp_open(hostPtr, hostLen, port, out, outPort, listen) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  if (listen) {
    outPort = Math.trunc(outPort);
    if (outPort === 0) throw new Error("sa-js: store to non-pointer");
    __store(outPort, "u32", 0);
  }
  port = Math.trunc(port);
  hostPtr = Math.trunc(hostPtr);
  hostLen = Math.trunc(hostLen);
  if (hostPtr === 0 && hostLen > 0) return 6;
  let hostBytes;
  try { hostBytes = __bytes(hostPtr, hostLen); }
  catch (e) { return 6; }
  const host = __latin1(hostBytes);
  let na;
  if (listen && (host === "" || host === "0.0.0.0")) {
    na = { ip: new Uint8Array(4), port: port, v6: false, scope: 0 };
  } else {
    na = __net_resolve(hostBytes, port);
    if (!na) return 6;
  }
  const ipText = __net_host_text(na).split("%")[0];
  const resp = __net_cmd((listen ? "listen " : "connect ")
    + (na.v6 ? 6 : 4) + " " + __pty_b64(__encoder.encode(ipText))
    + " " + (port & 0xFFFF) + " " + ((na.scope || 0) >>> 0));
  if (!resp || !resp.startsWith("ok ")) return __net_err_resp(resp);
  const parts = resp.split(" ");
  const h = __fs_next++;
  (listen ? __net_listeners : __net_streams).set(h, parseInt(parts[1], 10));
  __store(out, "u64", h);
  if (listen) __store(outPort, "u32", parseInt(parts[2], 10));
  return 0;
}
function __net_tcp_accept(lh, out, addrOut) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  if (addrOut >= 0) {
    addrOut = Math.trunc(addrOut);
    if (addrOut === 0) throw new Error("sa-js: store to non-pointer");
    __store(addrOut, "u64", 0);
  }
  const id = __net_listeners.get(Math.trunc(lh));
  if (id === undefined) return 2;
  if (typeof id !== "number") {
    /* raw fd listener: accept on a bad fd is EBADF (2),
       on a non-socket ENOTSOCK (6); a socket fd owned by
       node cannot be accepted synchronously (6) */
    const fs = __node_fs();
    if (fs) {
      try { fs.fstatSync(id.raw); }
      catch (e) { return e && e.code === "EBADF" ? 2 : 6; }
    }
    return 6;
  }
  const resp = __net_cmd("accept " + id);
  if (!resp || !resp.startsWith("ok ")) return __net_err_resp(resp);
  const parts = resp.split(" ");
  const h = __fs_next++;
  __net_streams.set(h, parseInt(parts[1], 10));
  __store(out, "u64", h);
  if (addrOut >= 0) {
    const na = __net_na_from(parseInt(parts[2], 10), parts[3],
                             parseInt(parts[4], 10));
    __store(addrOut, "u64", __net_alloc_addr(na));
  }
  return 0;
}
function __net_tcp_addr(table, h, out, which) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  const id = table.get(Math.trunc(h));
  if (id === undefined) return 2;
  if (typeof id !== "number") return 6;
  const resp = __net_cmd("addr " + id + " " + which);
  if (!resp || !resp.startsWith("ok ")) return 6;
  const parts = resp.split(" ");
  const na = __net_na_from(parseInt(parts[1], 10), parts[2],
                           parseInt(parts[3], 10));
  __store(out, "u64", __net_alloc_addr(na));
  return 0;
}
function __net_tcp_read(sh, buf, cap, out) {
  const id = __net_streams.get(Math.trunc(sh));
  if (id === undefined) return 2;
  cap = Math.trunc(cap);
  out = Math.trunc(out);
  if (cap <= 0) {
    if (out === 0) return 6;
    __store(out, "u64", 0);
    return 0;
  }
  const data = __net_entry_read(id, cap);
  if (data === null) return 6;
  buf = Math.trunc(buf);
  if (buf !== 0 && data.length > 0) {
    try { __mem.set(data, buf); } catch (e) { return 6; }
  }
  if (out === 0) return 6;
  __store(out, "u64", data.length);
  return 0;
}
function __net_tcp_write(sh, buf, len, out) {
  const id = __net_streams.get(Math.trunc(sh));
  if (id === undefined) return 2;
  len = Math.trunc(len);
  out = Math.trunc(out);
  if (len < 0) return 6;
  if (len === 0) {
    if (out === 0) return 6;
    __store(out, "u64", 0);
    return 0;
  }
  buf = Math.trunc(buf);
  if (buf === 0) return 6;
  let data;
  try { data = __bytes(buf, len); } catch (e) { return 6; }
  const n = __net_entry_write(id, data);
  if (n === null) return 6;
  if (out === 0) return 6;
  __store(out, "u64", n);
  return 0;
}

/* Net udp core (sa_std_net_udp_bind/connect/connect_addr/
   send/send_to/send_to_addr/recv/recv_from/local_addr/
   peer_addr, plus sa_std_close over udp handles),
   mirroring the interpreter: handles from the shared
   1000000 counter, bind zeroing the out slot before the
   host is read (null out throws), an empty, 0.0.0.0 or
   negative-length bind host the v4 wildcard and no
   SO_REUSEADDR, other hosts resolved literal-first,
   ports wrapping modulo 65536 in the sockaddr and in
   net_addr_unix's numeric getaddrinfo service alike,
   bind errno through
   fs_err_code and every other failure flattened to 6,
   unknown handles 2 with send/recv-family out slots
   untouched and local/peer outs zeroed first, host
   resolution before the payload is read in send_to,
   negative send length 6, recv cap <= 0 storing 0
   without consuming (fs_read_into) while recv_from
   cap 0 consumes the datagram, allocates the peer
   address and stores 0 and a negative cap is 6
   (Bytes.create), a null receive buffer dropping the
   data but storing the count and peer address
   (mem_copy_in is a no-op on a non-pointer), a null
   send/recv out reporting 6 after
   the transfer (recv_from still consuming the address
   handle when only the address out is null), none of
   the family touching sa_std_last_error.  Sockets live
   in the same python3 supervisor as tcp; without
   python3 bind reports 6 where the interpreter would
   succeed. */
function __net_na_wire(na) {
  const ipText = __net_host_text(na).split("%")[0];
  return (na.v6 ? 6 : 4) + " " + __pty_b64(__encoder.encode(ipText))
    + " " + (Math.trunc(na.port) & 0xFFFF)
    + " " + ((na.scope || 0) >>> 0);
}
function __net_udp_resolve(hostPtr, hostLen, port) {
  hostPtr = Math.trunc(hostPtr);
  hostLen = Math.trunc(hostLen);
  if (hostLen <= 0) return __net_resolve(new Uint8Array(0), port);
  if (hostPtr === 0) return null;
  let hostBytes;
  try { hostBytes = __bytes(hostPtr, hostLen); }
  catch (e) { return null; }
  return __net_resolve(hostBytes, port);
}
function __net_udp_bind(hostPtr, hostLen, port, out) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  port = Math.trunc(port);
  hostPtr = Math.trunc(hostPtr);
  hostLen = Math.trunc(hostLen);
  let na;
  if (hostLen <= 0) {
    na = { ip: new Uint8Array(4), port: port, v6: false, scope: 0 };
  } else {
    if (hostPtr === 0) return 6;
    let hostBytes;
    try { hostBytes = __bytes(hostPtr, hostLen); }
    catch (e) { return 6; }
    const host = __latin1(hostBytes);
    if (host === "" || host === "0.0.0.0") {
      na = { ip: new Uint8Array(4), port: port, v6: false, scope: 0 };
    } else {
      na = __net_resolve(hostBytes, port);
      if (!na) return 6;
    }
  }
  const wire = __net_na_wire(na);
  if (wire === null) return 6;
  const resp = __net_cmd("ubind " + wire);
  if (!resp || !resp.startsWith("ok ")) return __net_err_resp(resp);
  const h = __fs_next++;
  __net_udps.set(h, parseInt(resp.split(" ")[1], 10));
  __store(out, "u64", h);
  return 0;
}
function __net_udp_connect_na(id, na) {
  if (typeof id !== "number") return 6;
  const wire = __net_na_wire(na);
  if (wire === null) return 6;
  const resp = __net_cmd("uconnect " + id + " " + wire);
  return resp && resp.startsWith("ok") ? 0 : 6;
}
function __net_udp_connect(sh, hostPtr, hostLen, port) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  const na = __net_udp_resolve(hostPtr, hostLen, Math.trunc(port));
  if (!na) return 6;
  return __net_udp_connect_na(id, na);
}
function __net_udp_connect_addr(sh, ah) {
  const id = __net_udps.get(Math.trunc(sh));
  const na = __net_addrs.get(Math.trunc(ah));
  if (id === undefined || !na) return 2;
  return __net_udp_connect_na(id, na);
}
function __net_udp_payload(buf, len) {
  len = Math.trunc(len);
  if (len < 0) return null;
  if (len === 0) return new Uint8Array(0);
  buf = Math.trunc(buf);
  if (buf === 0) return null;
  try { return __bytes(buf, len); } catch (e) { return null; }
}
function __net_udp_send_resp(resp, out) {
  if (!resp || !resp.startsWith("ok ")) return 6;
  out = Math.trunc(out);
  if (out === 0) return 6;
  __store(out, "u64", parseInt(resp.split(" ")[1], 10));
  return 0;
}
function __net_udp_send(sh, buf, len, out) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  if (typeof id !== "number") return 6;
  const data = __net_udp_payload(buf, len);
  if (data === null) return 6;
  return __net_udp_send_resp(__net_cmd("usend " + id + " "
                                       + __pty_b64(data)), out);
}
function __net_udp_send_to(sh, buf, len, hostPtr, hostLen, port, out) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  const na = __net_udp_resolve(hostPtr, hostLen, Math.trunc(port));
  if (!na) return 6;
  if (typeof id !== "number") return 6;
  const wire = __net_na_wire(na);
  if (wire === null) return 6;
  const data = __net_udp_payload(buf, len);
  if (data === null) return 6;
  return __net_udp_send_resp(
    __net_cmd("usendto " + id + " " + wire + " " + __pty_b64(data)), out);
}
function __net_udp_send_to_addr(sh, buf, len, ah, out) {
  const id = __net_udps.get(Math.trunc(sh));
  const na = __net_addrs.get(Math.trunc(ah));
  if (id === undefined || !na) return 2;
  if (typeof id !== "number") return 6;
  const wire = __net_na_wire(na);
  if (wire === null) return 6;
  const data = __net_udp_payload(buf, len);
  if (data === null) return 6;
  return __net_udp_send_resp(
    __net_cmd("usendto " + id + " " + wire + " " + __pty_b64(data)), out);
}
function __net_udp_recv_copy(parts, buf) {
  const data = Buffer.from(parts[2] || "", "base64");
  buf = Math.trunc(buf);
  if (data.length > 0 && buf !== 0) {
    try { __mem.set(data, buf); } catch (e) { return false; }
  }
  return true;
}
function __net_udp_recv(sh, buf, cap, out) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  cap = Math.trunc(cap);
  out = Math.trunc(out);
  if (cap <= 0) {
    if (out === 0) return 6;
    __store(out, "u64", 0);
    return 0;
  }
  if (typeof id !== "number") {
    /* from_raw_fd file entry: recv is fs_read_into */
    const data = __net_entry_read(id, cap);
    if (data === null) return 6;
    buf = Math.trunc(buf);
    if (buf !== 0 && data.length > 0) {
      try { __mem.set(data, buf); } catch (e) { return 6; }
    }
    if (out === 0) return 6;
    __store(out, "u64", data.length);
    return 0;
  }
  const resp = __net_cmd("urecv " + id + " " + cap);
  if (!resp || !resp.startsWith("ok ")) return 6;
  const parts = resp.split(" ");
  if (!__net_udp_recv_copy(parts, buf)) return 6;
  if (out === 0) return 6;
  __store(out, "u64", parseInt(parts[1], 10));
  return 0;
}
function __net_udp_recv_from(sh, buf, cap, out, addrOut) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  cap = Math.trunc(cap);
  if (cap < 0) return 6;
  if (typeof id !== "number") return 6;
  const resp = __net_cmd("urecvfrom " + id + " " + cap);
  if (!resp || !resp.startsWith("ok ")) return 6;
  const parts = resp.split(" ");
  if (!__net_udp_recv_copy(parts, buf)) return 6;
  out = Math.trunc(out);
  if (out === 0) return 6;
  __store(out, "u64", parseInt(parts[1], 10));
  const na = __net_na_from(parseInt(parts[3], 10), parts[4],
                           parseInt(parts[5], 10));
  const ah = __net_alloc_addr(na);
  addrOut = Math.trunc(addrOut);
  if (addrOut === 0) return 6;
  __store(addrOut, "u64", ah);
  return 0;
}
/* Legacy net family (sa_net_tcp_* and sa_net_udp_*, the
   pre-std spellings over the same stream/listener/udp
   tables, so handles cross over with the std forms and
   sa_std_close), mirroring the interpreter: the tcp
   open/accept/address/read/write_all/read_exact/close
   forms are native fallible [status, payload] pairs
   with no out slots, stream peer address and udp
   bind/local address return the handle directly (bind
   failures the bare fs_err_code or 6), the byte-count
   forms (tcp peek/write, udp send/recv/peek/send_to/
   recv_from/peek_from) return the count or a negative
   -2 unknown / -6 failure, flush always 0, shutdown
   how 0/1/other = receive/send/all, option setters
   check the table first (unknown 2) except the udp
   multicast loop/ttl setters which share the std
   bookkeeping form and always return 0, multicast
   join/leave are 0 for a known udp handle and 2
   otherwise with the arguments ignored, a host length
   <= 0 reading empty (bind wildcard, connect/send_to
   resolving the empty host) and a null host with
   positive length failing, ports wrapping modulo
   65536 in the sockaddr, read cap <= 0 and write_all/
   read_exact length 0 succeeding without touching the
   buffer, read_exact leaving the buffer untouched on
   a short EOF, negative peek/recv caps -6, udp recv
   cap 0 consuming the datagram and peek cap 0 waiting
   without consuming (both routed through the
   recvfrom supervisor commands, since python recv(0)
   short-circuits), recv_from allocating the peer
   address handle only for a non-null out slot, raw
   from_raw_fd file entries reading/writing through
   the tcp forms and failing the udp/shutdown/peek/
   address forms, none of the family touching
   sa_std_last_error.  Sockets live in the same
   python3 supervisor; without python3 the creating
   calls fail where the interpreter would succeed. */
function __legacy_host_bytes(ptr, len) {
  len = Math.trunc(len);
  if (len <= 0) return new Uint8Array(0);
  ptr = Math.trunc(ptr);
  if (ptr === 0) return null;
  try { return __bytes(ptr, len); } catch (e) { return null; }
}
function __legacy_na(ptr, len, port, wildcard) {
  const hb = __legacy_host_bytes(ptr, len);
  if (!hb) return null;
  const host = __latin1(hb);
  if (wildcard && (host === "" || host === "0.0.0.0"))
    return { ip: new Uint8Array(4), port: port, v6: false, scope: 0 };
  return __net_resolve(hb, port);
}
function __legacy_tcp_open(ptr, len, port, listen) {
  port = Math.trunc(port);
  const na = __legacy_na(ptr, len, port, listen);
  if (!na) return [6, 0];
  const wire = __net_na_wire(na);
  if (wire === null) return [6, 0];
  const resp = __net_cmd((listen ? "listen " : "connect ") + wire);
  if (!resp || !resp.startsWith("ok ")) return [__net_err_resp(resp), 0];
  const h = __fs_next++;
  (listen ? __net_listeners : __net_streams)
    .set(h, parseInt(resp.split(" ")[1], 10));
  return [0, h];
}
function __legacy_tcp_accept(lh) {
  const id = __net_listeners.get(Math.trunc(lh));
  if (id === undefined) return [2, 0];
  if (typeof id !== "number") {
    const fs = __node_fs();
    if (fs) {
      try { fs.fstatSync(id.raw); }
      catch (e) { return [e && e.code === "EBADF" ? 2 : 6, 0]; }
    }
    return [6, 0];
  }
  const resp = __net_cmd("accept " + id);
  if (!resp || !resp.startsWith("ok ")) return [__net_err_resp(resp), 0];
  const h = __fs_next++;
  __net_streams.set(h, parseInt(resp.split(" ")[1], 10));
  return [0, h];
}
function __legacy_addr_pair(table, h, which) {
  const id = table.get(Math.trunc(h));
  if (id === undefined) return [2, 0];
  if (typeof id !== "number") return [6, 0];
  const resp = __net_cmd("addr " + id + " " + which);
  if (!resp || !resp.startsWith("ok ")) return [6, 0];
  const parts = resp.split(" ");
  const na = __net_na_from(parseInt(parts[1], 10), parts[2],
                           parseInt(parts[3], 10));
  return [0, __net_alloc_addr(na)];
}
function __legacy_addr_handle(table, h, which) {
  const r = __legacy_addr_pair(table, h, which);
  return r[0] === 0 ? r[1] : r[0];
}
function __legacy_close_pair(table, h) {
  h = Math.trunc(h);
  const id = table.get(h);
  if (id === undefined) return [2, 0];
  table.delete(h);
  __net_entry_close(id);
  return [0, 0];
}
function __legacy_copy(buf, data) {
  buf = Math.trunc(buf);
  if (buf !== 0 && data.length > 0) {
    try { __mem.set(data, buf); } catch (e) { return false; }
  }
  return true;
}
function __legacy_tcp_read(sh, buf, cap) {
  const id = __net_streams.get(Math.trunc(sh));
  if (id === undefined) return [2, 0];
  cap = Math.trunc(cap);
  if (cap <= 0) return [0, 0];
  const data = __net_entry_read(id, cap);
  if (data === null) return [6, 0];
  if (!__legacy_copy(buf, data)) return [6, 0];
  return [0, data.length];
}
function __legacy_tcp_write_all(sh, buf, len) {
  const id = __net_streams.get(Math.trunc(sh));
  if (id === undefined) return [2, 0];
  len = Math.trunc(len);
  if (len <= 0) return [0, 0];
  buf = Math.trunc(buf);
  if (buf === 0) return [6, 0];
  let data;
  try { data = __bytes(buf, len); } catch (e) { return [6, 0]; }
  return __net_entry_write_all(id, data) === null ? [6, 0] : [0, 0];
}
function __legacy_tcp_read_exact(sh, buf, len) {
  const id = __net_streams.get(Math.trunc(sh));
  if (id === undefined) return [2, 0];
  len = Math.trunc(len);
  if (len < 0) return [6, 0];
  if (len === 0) return [0, 0];
  const acc = new Uint8Array(len);
  let got = 0;
  while (got < len) {
    const data = __net_entry_read(id, len - got);
    if (data === null || data.length === 0) return [6, 0];
    acc.set(data, got);
    got += data.length;
  }
  if (!__legacy_copy(buf, acc)) return [6, 0];
  return [0, 0];
}
function __legacy_tcp_peek(sh, buf, cap) {
  const id = __net_streams.get(Math.trunc(sh));
  if (id === undefined) return -2;
  cap = Math.trunc(cap);
  if (cap < 0) return -6;
  if (typeof id !== "number") return -6;
  if (cap === 0) {
    /* recv(MSG_PEEK) with a zero cap waits for data or
       EOF and returns 0 without consuming; python
       recv(0) short-circuits, so poll first */
    const pr = __net_cmd("poll " + id + " 1 86400000");
    return pr && pr.startsWith("ok ") ? 0 : -6;
  }
  const resp = __net_cmd("peek " + id + " " + cap);
  if (!resp || !resp.startsWith("ok ")) return -6;
  const parts = resp.split(" ");
  const data = Buffer.from(parts[2] || "", "base64");
  if (!__legacy_copy(buf, data)) return -6;
  return parseInt(parts[1], 10);
}
function __legacy_tcp_write(sh, buf, len) {
  const id = __net_streams.get(Math.trunc(sh));
  if (id === undefined) return -2;
  len = Math.trunc(len);
  if (len < 0) return -6;
  if (len === 0) return 0;
  buf = Math.trunc(buf);
  if (buf === 0) return -6;
  let data;
  try { data = __bytes(buf, len); } catch (e) { return -6; }
  const n = __net_entry_write(id, data);
  return n === null ? -6 : n;
}
function __legacy_tcp_shutdown(sh, how) {
  const id = __net_streams.get(Math.trunc(sh));
  if (id === undefined) return 2;
  if (typeof id !== "number") return 6;
  how = Math.trunc(how);
  const sd = how === 0 ? 0 : how === 1 ? 1 : 2;
  const resp = __net_cmd("xshutdown " + id + " " + sd);
  return resp && resp.startsWith("ok") ? 0 : 6;
}
function __legacy_opt_set(table, h, key, v) {
  if (!table.has(Math.trunc(h))) return 2;
  return __net_opt_set(h, key, v);
}
function __legacy_udp_bind(ptr, len, port) {
  port = Math.trunc(port);
  const na = __legacy_na(ptr, len, port, true);
  if (!na) return 6;
  const wire = __net_na_wire(na);
  if (wire === null) return 6;
  const resp = __net_cmd("ubind " + wire);
  if (!resp || !resp.startsWith("ok ")) return __net_err_resp(resp);
  const h = __fs_next++;
  __net_udps.set(h, parseInt(resp.split(" ")[1], 10));
  return h;
}
function __legacy_udp_connect(sh, ptr, len, port) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  const na = __legacy_na(ptr, len, Math.trunc(port), false);
  if (!na) return 6;
  if (typeof id !== "number") return 6;
  const wire = __net_na_wire(na);
  if (wire === null) return 6;
  const resp = __net_cmd("uconnect " + id + " " + wire);
  return resp && resp.startsWith("ok") ? 0 : 6;
}
function __legacy_udp_payload(buf, len) {
  len = Math.trunc(len);
  if (len < 0) return null;
  if (len === 0) return new Uint8Array(0);
  buf = Math.trunc(buf);
  if (buf === 0) return null;
  try { return __bytes(buf, len); } catch (e) { return null; }
}
function __legacy_udp_send(sh, buf, len) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return -2;
  const data = __legacy_udp_payload(buf, len);
  if (data === null) return -6;
  if (typeof id !== "number") return -6;
  const resp = __net_cmd("usend " + id + " " + __pty_b64(data));
  if (!resp || !resp.startsWith("ok ")) return -6;
  return parseInt(resp.split(" ")[1], 10);
}
function __legacy_udp_send_to(sh, buf, len, ptr, hlen, port) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return -2;
  const na = __legacy_na(ptr, hlen, Math.trunc(port), false);
  if (!na) return -6;
  const data = __legacy_udp_payload(buf, len);
  if (data === null) return -6;
  if (typeof id !== "number") return -6;
  const wire = __net_na_wire(na);
  if (wire === null) return -6;
  const resp = __net_cmd("usendto " + id + " " + wire + " "
                         + __pty_b64(data));
  if (!resp || !resp.startsWith("ok ")) return -6;
  return parseInt(resp.split(" ")[1], 10);
}
function __legacy_udp_recv_from(sh, buf, cap, outAddr, peek) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return -2;
  cap = Math.trunc(cap);
  if (cap < 0) return -6;
  if (typeof id !== "number") return -6;
  const resp = __net_cmd((peek ? "upeekfrom " : "urecvfrom ")
                         + id + " " + cap);
  if (!resp || !resp.startsWith("ok ")) return -6;
  const parts = resp.split(" ");
  const data = Buffer.from(parts[2] || "", "base64");
  if (!__legacy_copy(buf, data)) return -6;
  outAddr = Math.trunc(outAddr);
  if (outAddr !== 0) {
    const na = __net_na_from(parseInt(parts[3], 10), parts[4],
                             parseInt(parts[5], 10));
    const ah = __net_alloc_addr(na);
    try { __store(outAddr, "u64", ah); } catch (e) { return -6; }
  }
  return parseInt(parts[1], 10);
}
function __legacy_udp_member(sh) {
  return __net_udps.has(Math.trunc(sh)) ? 0 : 2;
}
/* TLS client core (sa_std_tls_client_supported,
   config_new/free/set_server_name/add_ca_file/
   add_ca_memory/set_insecure_no_verification/
   set_verify_self_signed, connect/connect_config/
   start_tls, read/write/close, add_ca_file,
   peer_cert_json, status_json, buffer_data/len/free),
   mirroring the interpreter: handles from the shared
   1000000 counter, negative error codes (-22 invalid,
   -5 io, -100 verification, -1 peer_cert_json on any
   nonzero handle), out slots zeroed before validation
   with a null out reporting -22 rather than throwing,
   config setters unknown-handle -22 (config_free
   always 0), add_ca_file on a config only requiring
   an absolute path while the global form reads the
   file and requires a certificate block, add_ca_memory
   validating PEM block structure, verify_self_signed
   conflicting with insecure or any CA at connect time
   (-22), dial resolving IPv4 only (gethostbyname,
   first address) with port 1..65535, server name
   defaulting to the host, read/write checking the
   handle then a null buffer then the dead flag (dead
   reads/writes succeed storing 0, a close_notify EOF
   reads 0 and a bare FIN is -5, both marking dead),
   close of 0 succeeding and unknown -22, none of the
   family touching sa_std_last_error.  Connections live
   in the python3 net supervisor (ssl module, system
   trust store plus config/global CA files and PEM,
   15s timeouts); start_tls upgrades a supervisor
   socket reached through its synthetic raw fd (the
   interpreter takes a real fd there).  Without
   python3 connect/start_tls report -5 where the
   interpreter would succeed, and close does not send
   a close_notify. */
const __tls_cfgs = new Map();
const __tls_conns = new Map();
const __tls_probe = new Map();
let __tls_global_ca = [];
function __tls_pem_validate(pem) {
  const text = __latin1(pem);
  const begin = "-----BEGIN CERTIFICATE-----";
  const end = "-----END CERTIFICATE-----";
  const b64val = function (c) {
    const k = c.charCodeAt(0);
    if (k >= 65 && k <= 90) return k - 65;
    if (k >= 97 && k <= 122) return k - 71;
    if (k >= 48 && k <= 57) return k + 4;
    if (c === "+") return 62;
    if (c === "/") return 63;
    return -1;
  };
  const validateBlock = function (body) {
    const clean = body.replace(/[ \t\r\n]/g, "");
    const cn = clean.length;
    if (cn === 0) return false;
    let pad = 0;
    for (let i = 0; i < cn; i++) {
      const c = clean[i];
      if (c === "=") pad++;
      else if (pad > 0 || b64val(c) < 0) return false;
    }
    if (pad > 2 || cn % 4 === 1) return false;
    const meaningful = cn - pad;
    const groups = Math.floor(meaningful / 4);
    const rem = meaningful % 4;
    const deg = rem === 0 ? groups * 3
      : rem === 2 ? groups * 3 + 1
      : rem === 3 ? groups * 3 + 2 : -1;
    if (deg <= 0) return false;
    const byteAt = function (idx) {
      const vAt = function (k) { return k >= cn ? 0 : b64val(clean[k]); };
      return (vAt(idx * 4) << 18) | (vAt(idx * 4 + 1) << 12)
        | (vAt(idx * 4 + 2) << 6) | vAt(idx * 4 + 3);
    };
    const getByte = function (i) {
      return (byteAt(Math.floor(i / 3)) >> (16 - 8 * (i % 3))) & 255;
    };
    if (getByte(0) !== 0x30) return false;
    const lb = getByte(1);
    if (lb < 128) return deg === 2 + lb;
    const nb = lb & 127;
    if (nb < 1 || nb > 4 || deg < 2 + nb) return false;
    let v = 0;
    for (let i = 0; i < nb; i++) v = (v << 8) | getByte(2 + i);
    return deg === 2 + nb + v;
  };
  let start = 0;
  let count = 0;
  while (true) {
    const b = text.indexOf(begin, start);
    if (b < 0) return count > 0;
    const contentStart = b + begin.length;
    const e = text.indexOf(end, contentStart);
    if (e < 0) return false;
    if (!validateBlock(text.slice(contentStart, e))) return false;
    count++;
    start = e + end.length;
  }
}
function __tls_supported(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u32", 1);
  return 0;
}
function __tls_config_new(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const h = __fs_next++;
  __tls_cfgs.set(h, { name: null, caFiles: [], caPem: [],
                      insecure: false, verifySs: false });
  __store(out, "u64", h);
  return 0;
}
function __tls_config_free(h) {
  h = Math.trunc(h);
  if (h !== 0) __tls_cfgs.delete(h);
  return 0;
}
function __tls_cfg_text(h, ptr, len, apply) {
  const cfg = __tls_cfgs.get(Math.trunc(h));
  if (!cfg) return -22;
  ptr = Math.trunc(ptr);
  len = Math.trunc(len);
  return apply(cfg, ptr, len);
}
function __tls_config_set_server_name(h, ptr, len) {
  return __tls_cfg_text(h, ptr, len, function (cfg, ptr, len) {
    if (len === 0) { cfg.name = null; return 0; }
    if (ptr === 0 || len < 0) return -22;
    try { cfg.name = __latin1(__bytes(ptr, len)); }
    catch (e) { return -22; }
    return 0;
  });
}
function __tls_config_add_ca_file(h, ptr, len) {
  return __tls_cfg_text(h, ptr, len, function (cfg, ptr, len) {
    if (len === 0 || ptr === 0 || len < 0) return -22;
    let path;
    try { path = __latin1(__bytes(ptr, len)); }
    catch (e) { return -22; }
    if (path.length === 0 || path[0] !== "/") return -22;
    cfg.caFiles.push(path);
    return 0;
  });
}
function __tls_config_add_ca_memory(h, ptr, len) {
  return __tls_cfg_text(h, ptr, len, function (cfg, ptr, len) {
    if (len === 0 || ptr === 0 || len < 0) return -22;
    let pem;
    try { pem = __bytes(ptr, len); }
    catch (e) { return -22; }
    if (!__tls_pem_validate(pem)) return -22;
    cfg.caPem.push(__latin1(pem));
    return 0;
  });
}
function __tls_config_set_flag(h, v, key) {
  const cfg = __tls_cfgs.get(Math.trunc(h));
  if (!cfg) return -22;
  cfg[key] = Math.trunc(v) !== 0;
  return 0;
}
function __tls_effective(host, cfgH) {
  let cfg = null;
  if (cfgH !== 0) {
    cfg = __tls_cfgs.get(cfgH);
    if (!cfg) return null;
  }
  const insecure = cfg ? cfg.insecure : false;
  const verifySs = cfg ? cfg.verifySs : false;
  const caFiles = cfg ? cfg.caFiles : [];
  const caPem = cfg ? cfg.caPem : [];
  if (verifySs && (insecure || caFiles.length > 0 || caPem.length > 0))
    return null;
  const mode = insecure ? 1 : verifySs ? 2 : 0;
  return {
    sni: cfg && cfg.name !== null ? cfg.name : host,
    mode: mode,
    caFiles: mode === 0 ? __tls_global_ca.concat(caFiles) : [],
    caPem: mode === 0 ? caPem.join("\n") : ""
  };
}
function __tls_wire_args(eff) {
  return __pty_b64(__encoder.encode(eff.sni)) + " " + eff.mode + " "
    + (eff.caFiles.length > 0
        ? __pty_b64(__encoder.encode(eff.caFiles.join("\n"))) : "-")
    + " " + (eff.caPem !== ""
        ? __pty_b64(__encoder.encode(eff.caPem)) : "-");
}
function __tls_connect(hostPtr, hostLen, port, cfgH, out, startFd) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  hostPtr = Math.trunc(hostPtr);
  hostLen = Math.trunc(hostLen);
  if (hostLen <= 0 || hostPtr === 0) return -22;
  let host;
  try { host = __latin1(__bytes(hostPtr, hostLen)); }
  catch (e) { return -5; }
  cfgH = Math.trunc(cfgH);
  const eff = __tls_effective(host, cfgH);
  if (!eff) return -22;
  let resp;
  let startId = -1;
  if (startFd !== null) {
    startFd = Math.trunc(startFd);
    if (startFd < 0) return -22;
    const id = __net_synth.get(startFd);
    if (id === undefined) return -22;
    startId = id;
    resp = __net_cmd("tlsstart " + id + " " + __tls_wire_args(eff));
    if (!resp || !resp.startsWith("ok ")) {
      __net_synth.delete(startFd);
      __net_synth_by_id.delete(id);
      if (resp && resp.startsWith("tlserr "))
        return parseInt(resp.split(" ")[1], 10);
      return -5;
    }
  } else {
    port = Math.trunc(port);
    if (port <= 0 || port > 65535) return -22;
    resp = __net_cmd("tlsconnect "
      + __pty_b64(__encoder.encode(host)) + " " + port + " "
      + __tls_wire_args(eff));
    if (!resp || !resp.startsWith("ok ")) {
      if (resp && resp.startsWith("tlserr "))
        return parseInt(resp.split(" ")[1], 10);
      return -5;
    }
    startId = parseInt(resp.split(" ")[1], 10);
  }
  const rparts = resp.split(" ");
  const rbase = startFd !== null ? 1 : 2;
  const rcipher = rparts[rbase] && rparts[rbase] !== "-"
    ? __latin1(Buffer.from(rparts[rbase], "base64")) : "";
  const ralpn = rparts[rbase + 1] && rparts[rbase + 1] !== "-"
    ? __latin1(Buffer.from(rparts[rbase + 1], "base64")) : "";
  const rpeer = rparts[rbase + 2] && rparts[rbase + 2] !== "-"
    ? new Uint8Array(Buffer.from(rparts[rbase + 2], "base64"))
    : null;
  const h = __fs_next++;
  __tls_conns.set(h, {
    id: startId, dead: false, cipher: rcipher, alpn: ralpn,
    peer: rpeer,
    hello: __tls_hello_info(
      [0x1301, 0x1302, 0x1303], [0x001d],
      [0x0403, 0x0503, 0x0804, 0x0401, 0x0807, 0x0808],
      [], false, eff.sni)
  });
  __store(out, "u64", h);
  return 0;
}
function __tls_read(h, buf, cap, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const conn = __tls_conns.get(Math.trunc(h));
  if (!conn) return -22;
  buf = Math.trunc(buf);
  if (buf === 0) return -22;
  if (conn.dead) return 0;
  cap = Math.trunc(cap);
  if (cap < 0) return -22;
  if (cap === 0) return 0;
  const resp = __net_cmd("tlsread " + conn.id + " " + cap);
  if (resp === "eof") { conn.dead = true; return 0; }
  if (!resp || !resp.startsWith("ok ")) {
    conn.dead = true;
    if (resp && resp.startsWith("tlserr "))
      return parseInt(resp.split(" ")[1], 10);
    return -5;
  }
  const parts = resp.split(" ");
  const data = Buffer.from(parts[2] || "", "base64");
  try { __mem.set(data, buf); }
  catch (e) { conn.dead = true; return -5; }
  __store(out, "u64", data.length);
  return 0;
}
function __tls_write(h, buf, len, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const conn = __tls_conns.get(Math.trunc(h));
  if (!conn) return -22;
  buf = Math.trunc(buf);
  if (buf === 0) return -22;
  if (conn.dead) return 0;
  len = Math.trunc(len);
  if (len < 0) return -22;
  let data;
  try { data = len === 0 ? new Uint8Array(0) : __bytes(buf, len); }
  catch (e) { conn.dead = true; return -5; }
  const resp = __net_cmd("tlswrite " + conn.id + " " + __pty_b64(data));
  if (!resp || !resp.startsWith("ok ")) {
    conn.dead = true;
    if (resp && resp.startsWith("tlserr "))
      return parseInt(resp.split(" ")[1], 10);
    return -5;
  }
  __store(out, "u64", parseInt(resp.split(" ")[1], 10));
  return 0;
}
function __tls_close(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  const conn = __tls_conns.get(h);
  if (!conn) return -22;
  __tls_conns.delete(h);
  __net_cmd("close " + conn.id);
  return 0;
}
function __tls_add_ca_file(ptr, len) {
  ptr = Math.trunc(ptr);
  len = Math.trunc(len);
  if (ptr === 0 || len <= 0) return -22;
  let path;
  try { path = __latin1(__bytes(ptr, len)); }
  catch (e) { return -22; }
  if (path.length === 0 || path[0] !== "/") return -22;
  const fs = __node_fs();
  if (!fs) return -5;
  let pem;
  try { pem = fs.readFileSync(path); }
  catch (e) { return -5; }
  if (!__tls_pem_validate(new Uint8Array(pem))) return -5;
  __tls_global_ca.push(path);
  return 0;
}
function __tls_peer_cert_json(h, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  return Math.trunc(h) === 0 ? -22 : -1;
}
function __tls_status_json(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const h = __fs_next++;
  __tls_probe.set(h,
    "{\"module\":\"tls_client\",\"backend\":\"std.crypto.tls\","
    + "\"supported\":true,\"protocolMachine\":true}");
  __store(out, "u64", h);
  return 0;
}
function __tls_buffer_data(h) {
  const text = __tls_probe.get(Math.trunc(h));
  return text === undefined ? 0 : __intern(__encoder.encode(text));
}
function __tls_buffer_len(h) {
  const text = __tls_probe.get(Math.trunc(h));
  return text === undefined ? 0 : text.length;
}
function __tls_buffer_free(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  if (!__tls_probe.has(h)) return -22;
  __tls_probe.delete(h);
  return 0;
}
/* TLS shaped core (sa_std_tls_shaped_supported/connect/
   start_tls/read/write/close/negotiated_json/
   peer_cert_chain_json/session_blob/hello_ja3/
   hello_ja3_string/hello_ja4/buffer_data/len/free),
   mirroring the interpreter: profile descriptor parsed
   with shaped_profile strictness (unknown keys and
   wrong types -22, grease -1 before unknown preset,
   preset/explicit merge, session base64 validated then
   -1 at connect, version bounds, ALPN wire limits,
   colon-list name mapping for ciphersuites/groups/
   sigalgs, ciphers names unvalidated), fault order
   profile -> client cert/key (-5) -> session (-1) ->
   versions -> ALPN -> suites/ciphers/groups/sigalgs ->
   CA anchors (ca_file replaces, missing/junk -5;
   ca_pem replaces, junk -22; otherwise system plus
   global CA files, unreadable global -5; anchors are
   loaded even when insecure) -> port/fd, connections
   sharing the client family's table and handle counter
   (shaped read/write/close/accessors work on client
   handles and vice versa), negotiated_json exact text,
   session_blob -1 on a known handle, JA3/JA4 computed
   from the effective profile hello shape (legacy 771,
   bun BoringSSL cipher/extension order, IP/empty SNI
   omitted) with cap truncation reporting 9 and the
   out_len slot untouched on every failure, probe
   buffers family-scoped to tls_shaped, none of the
   family touching sa_std_last_error.  The wire
   connection runs in the python3 net supervisor over
   libssl via ctypes (TLS1.3 only, ciphersuites/groups/
   sigalgs/ALPN/SNI applied, client cert chain, manual
   verify_host matching with the interpreter's wildcard
   and CN-fallback rules, verification failure -100,
   close sending close_notify); the actual ClientHello
   on the wire is OpenSSL's, not the interpreter's
   native hello, so a server fingerprinting the wire
   sees OpenSSL while hello_ja3/ja4 report the profile
   shape, X25519MLKEM768 and ecdsa_sha1 are filtered
   from the wire groups/sigalgs lists (OpenSSL 3.0
   rejects them) while still counting in the reported
   fingerprint, peer_cert_chain_json lists the leaf
   only, exotic CA/cert acceptance follows OpenSSL,
   start_tls takes a stream handle or synthetic raw fd
   (other raw fds -22), and without python3/libssl
   connect/start_tls report -5. */
const __tls_shaped_probe = new Map();
function __shaped_throw(code) {
  const e = new Error("sa-js: shaped " + code);
  e.shapedCode = code;
  throw e;
}
const __shaped_tls13_suites =
  "TLS_AES_128_GCM_SHA256:TLS_AES_256_GCM_SHA384"
  + ":TLS_CHACHA20_POLY1305_SHA256";
const __shaped_browser_sigalgs =
  "ecdsa_secp256r1_sha256:rsa_pss_rsae_sha256:rsa_pkcs1_sha256"
  + ":ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:rsa_pkcs1_sha384"
  + ":rsa_pss_rsae_sha512:rsa_pkcs1_sha512";
function __shaped_default_eff() {
  return { alpn: [], ciphersuites: null, ciphers: null,
           groups: null, sigalgs: null, minVersion: null,
           maxVersion: null, caFile: null, caPem: null,
           sni: null, verifyHost: null, certFile: null,
           keyFile: null, insecure: false, session: false,
           bun: false };
}
function __shaped_preset(name) {
  const eff = __shaped_default_eff();
  switch (name) {
    case "chrome":
      eff.alpn = ["h2", "http/1.1"];
      eff.ciphersuites = __shaped_tls13_suites;
      eff.ciphers = "ECDHE-ECDSA-AES128-GCM-SHA256"
        + ":ECDHE-RSA-AES128-GCM-SHA256"
        + ":ECDHE-ECDSA-AES256-GCM-SHA384"
        + ":ECDHE-RSA-AES256-GCM-SHA384"
        + ":ECDHE-ECDSA-CHACHA20-POLY1305"
        + ":ECDHE-RSA-CHACHA20-POLY1305"
        + ":ECDHE-RSA-AES128-SHA:ECDHE-RSA-AES256-SHA"
        + ":AES128-GCM-SHA256:AES256-GCM-SHA384"
        + ":AES128-SHA:AES256-SHA";
      eff.groups = "X25519:P-256:P-384";
      eff.sigalgs = __shaped_browser_sigalgs;
      return eff;
    case "firefox":
      eff.alpn = ["h2", "http/1.1"];
      eff.ciphersuites = __shaped_tls13_suites;
      eff.ciphers = "ECDHE-ECDSA-AES128-GCM-SHA256"
        + ":ECDHE-RSA-AES128-GCM-SHA256"
        + ":ECDHE-ECDSA-CHACHA20-POLY1305"
        + ":ECDHE-RSA-CHACHA20-POLY1305"
        + ":ECDHE-ECDSA-AES256-GCM-SHA384"
        + ":ECDHE-RSA-AES256-GCM-SHA384"
        + ":ECDHE-ECDSA-AES256-SHA:ECDHE-RSA-AES256-SHA"
        + ":ECDHE-ECDSA-AES128-SHA:ECDHE-RSA-AES128-SHA";
      eff.groups = "X25519:P-256:P-384:P-521:ffdhe2048:ffdhe3072";
      eff.sigalgs = __shaped_browser_sigalgs;
      return eff;
    case "safari":
      eff.alpn = ["h2", "http/1.1"];
      eff.ciphersuites = __shaped_tls13_suites;
      eff.ciphers = "ECDHE-ECDSA-AES256-GCM-SHA384"
        + ":ECDHE-ECDSA-AES128-GCM-SHA256"
        + ":ECDHE-RSA-AES256-GCM-SHA384"
        + ":ECDHE-RSA-AES128-GCM-SHA256"
        + ":ECDHE-ECDSA-CHACHA20-POLY1305"
        + ":ECDHE-RSA-CHACHA20-POLY1305"
        + ":ECDHE-RSA-AES256-SHA:ECDHE-RSA-AES128-SHA"
        + ":ECDHE-ECDSA-AES256-SHA:ECDHE-ECDSA-AES128-SHA"
        + ":AES256-GCM-SHA384:AES128-GCM-SHA256"
        + ":AES256-SHA:AES128-SHA";
      eff.groups = "X25519:P-256:P-384:P-521";
      eff.sigalgs = __shaped_browser_sigalgs;
      return eff;
    case "go":
      eff.alpn = [];
      eff.ciphersuites = __shaped_tls13_suites;
      eff.ciphers = "ECDHE-ECDSA-AES128-GCM-SHA256"
        + ":ECDHE-RSA-AES128-GCM-SHA256"
        + ":ECDHE-ECDSA-AES256-GCM-SHA384"
        + ":ECDHE-RSA-AES256-GCM-SHA384"
        + ":ECDHE-ECDSA-CHACHA20-POLY1305"
        + ":ECDHE-RSA-CHACHA20-POLY1305"
        + ":ECDHE-RSA-AES128-SHA256:ECDHE-ECDSA-AES128-SHA256"
        + ":ECDHE-RSA-AES128-SHA:ECDHE-ECDSA-AES128-SHA"
        + ":ECDHE-RSA-AES256-SHA:ECDHE-ECDSA-AES256-SHA";
      eff.groups = "X25519:P-256:P-384:P-521";
      eff.sigalgs = "ecdsa_secp256r1_sha256"
        + ":ecdsa_secp384r1_sha384:ecdsa_secp521r1_sha512"
        + ":rsa_pss_rsae_sha256:rsa_pss_rsae_sha384"
        + ":rsa_pss_rsae_sha512:rsa_pkcs1_sha256"
        + ":rsa_pkcs1_sha384:rsa_pkcs1_sha512";
      return eff;
    case "bun":
      eff.alpn = ["http/1.1"];
      eff.ciphersuites = __shaped_tls13_suites;
      eff.ciphers = "ECDHE-ECDSA-AES128-GCM-SHA256"
        + ":ECDHE-RSA-AES128-GCM-SHA256"
        + ":ECDHE-ECDSA-AES256-GCM-SHA384"
        + ":ECDHE-RSA-AES256-GCM-SHA384"
        + ":ECDHE-ECDSA-CHACHA20-POLY1305"
        + ":ECDHE-RSA-CHACHA20-POLY1305"
        + ":ECDHE-ECDSA-AES128-SHA:ECDHE-RSA-AES128-SHA"
        + ":ECDHE-ECDSA-AES256-SHA:ECDHE-RSA-AES256-SHA"
        + ":AES128-GCM-SHA256:AES256-GCM-SHA384"
        + ":AES128-SHA:AES256-SHA";
      eff.groups = "X25519MLKEM768:X25519:P-256:P-384";
      eff.sigalgs = "ecdsa_secp256r1_sha256"
        + ":rsa_pss_rsae_sha256:rsa_pkcs1_sha256"
        + ":ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384"
        + ":rsa_pkcs1_sha384:rsa_pss_rsae_sha512"
        + ":rsa_pkcs1_sha512:ed25519:ecdsa_secp521r1_sha512"
        + ":rsa_pkcs1_sha1";
      eff.bun = true;
      return eff;
    case "default":
      return eff;
    default:
      return null;
  }
}
/* Strict profile JSON parser, a port of shaped_profile's:
   grammar-complete, depth cap 128, raw UTF-8 validated,
   surrogate pairs required, numbers kept uninterpreted.
   Input is a latin1 byte string; string values come out
   as latin1 byte strings. */
function __shaped_parse_json(s) {
  const n = s.length;
  let i = 0;
  const bad = function () { throw new Error("bad json"); };
  const peek = function () { return i < n ? s[i] : "\0"; };
  const skipWs = function () {
    while (i < n && (s[i] === " " || s[i] === "\t"
                     || s[i] === "\n" || s[i] === "\r")) i++;
  };
  const expect = function (c) {
    if (peek() === c) i++; else bad();
  };
  const literal = function (lit, v) {
    if (s.startsWith(lit, i)) { i += lit.length; return v; }
    bad();
  };
  const addUtf8 = function (buf, cp) {
    if (cp < 0x80) buf.push(String.fromCharCode(cp));
    else if (cp < 0x800) {
      buf.push(String.fromCharCode(0xc0 | (cp >> 6),
                                   0x80 | (cp & 0x3f)));
    } else if (cp < 0x10000) {
      buf.push(String.fromCharCode(0xe0 | (cp >> 12),
                                   0x80 | ((cp >> 6) & 0x3f),
                                   0x80 | (cp & 0x3f)));
    } else {
      buf.push(String.fromCharCode(0xf0 | (cp >> 18),
                                   0x80 | ((cp >> 12) & 0x3f),
                                   0x80 | ((cp >> 6) & 0x3f),
                                   0x80 | (cp & 0x3f)));
    }
  };
  const copyUtf8 = function (buf) {
    const b0 = s.charCodeAt(i);
    const cont = function (k) {
      if (i + k >= n) bad();
      const b = s.charCodeAt(i + k);
      if ((b & 0xc0) !== 0x80) bad();
      return b & 0x3f;
    };
    let len, cp;
    if (b0 >= 0xc2 && b0 <= 0xdf) {
      len = 2; cp = ((b0 & 0x1f) << 6) | cont(1);
    } else if (b0 >= 0xe0 && b0 <= 0xef) {
      len = 3; cp = ((b0 & 0x0f) << 12) | (cont(1) << 6) | cont(2);
    } else if (b0 >= 0xf0 && b0 <= 0xf4) {
      len = 4;
      cp = ((b0 & 0x07) << 18) | (cont(1) << 12)
        | (cont(2) << 6) | cont(3);
    } else bad();
    if ((len === 3 && cp < 0x800) || (len === 4 && cp < 0x10000)
        || (cp >= 0xd800 && cp <= 0xdfff) || cp > 0x10ffff) bad();
    buf.push(s.slice(i, i + len));
    i += len;
  };
  const parseString = function () {
    expect("\"");
    const buf = [];
    const hex4 = function () {
      if (i + 4 > n) bad();
      let v = 0;
      for (let k = 0; k < 4; k++) {
        const c = s.charCodeAt(i + k);
        let d;
        if (c >= 48 && c <= 57) d = c - 48;
        else if (c >= 97 && c <= 102) d = c - 87;
        else if (c >= 65 && c <= 70) d = c - 55;
        else bad();
        v = v * 16 + d;
      }
      i += 4;
      return v;
    };
    while (true) {
      if (i >= n) bad();
      const c = s[i];
      if (c === "\"") { i++; break; }
      if (c === "\\") {
        i++;
        if (i >= n) bad();
        const e = s[i];
        i++;
        switch (e) {
          case "\"": buf.push("\""); break;
          case "\\": buf.push("\\"); break;
          case "/": buf.push("/"); break;
          case "b": buf.push("\b"); break;
          case "f": buf.push("\f"); break;
          case "n": buf.push("\n"); break;
          case "r": buf.push("\r"); break;
          case "t": buf.push("\t"); break;
          case "u": {
            const cp = hex4();
            if (cp >= 0xd800 && cp <= 0xdbff) {
              if (i + 1 < n && s[i] === "\\" && s[i + 1] === "u") {
                i += 2;
                const lo = hex4();
                if (lo >= 0xdc00 && lo <= 0xdfff)
                  addUtf8(buf,
                    0x10000 + ((cp - 0xd800) << 10) + (lo - 0xdc00));
                else bad();
              } else bad();
            } else if (cp >= 0xdc00 && cp <= 0xdfff) bad();
            else addUtf8(buf, cp);
            break;
          }
          default: bad();
        }
      } else if (s.charCodeAt(i) < 0x20) bad();
      else if (s.charCodeAt(i) < 0x80) { buf.push(c); i++; }
      else copyUtf8(buf);
    }
    return buf.join("");
  };
  const parseNumber = function () {
    if (peek() === "-") i++;
    if (peek() === "0") i++;
    else if (peek() >= "1" && peek() <= "9") {
      while (peek() >= "0" && peek() <= "9") i++;
    } else bad();
    if (peek() === ".") {
      i++;
      if (!(peek() >= "0" && peek() <= "9")) bad();
      while (peek() >= "0" && peek() <= "9") i++;
    }
    if (peek() === "e" || peek() === "E") {
      i++;
      if (peek() === "+" || peek() === "-") i++;
      if (!(peek() >= "0" && peek() <= "9")) bad();
      while (peek() >= "0" && peek() <= "9") i++;
    }
    return { t: "num" };
  };
  const value = function (depth) {
    if (depth > 128) bad();
    skipWs();
    const c = peek();
    if (c === "{") {
      i++;
      skipWs();
      const members = [];
      if (peek() === "}") { i++; return { t: "obj", v: members }; }
      while (true) {
        skipWs();
        const k = parseString();
        skipWs();
        expect(":");
        members.push([k, value(depth + 1)]);
        skipWs();
        if (peek() === ",") { i++; continue; }
        if (peek() === "}") { i++; break; }
        bad();
      }
      return { t: "obj", v: members };
    }
    if (c === "[") {
      i++;
      skipWs();
      const elems = [];
      if (peek() === "]") { i++; return { t: "arr", v: elems }; }
      while (true) {
        elems.push(value(depth + 1));
        skipWs();
        if (peek() === ",") { i++; continue; }
        if (peek() === "]") { i++; break; }
        bad();
      }
      return { t: "arr", v: elems };
    }
    if (c === "\"") return { t: "str", v: parseString() };
    if (c === "t") return literal("true", { t: "bool", v: true });
    if (c === "f") return literal("false", { t: "bool", v: false });
    if (c === "n") return literal("null", { t: "null" });
    if (c === "-" || (c >= "0" && c <= "9")) return parseNumber();
    bad();
  };
  try {
    const v = value(0);
    skipWs();
    return i === n ? v : null;
  } catch (e) {
    return null;
  }
}
const __shaped_known_keys = [
  "preset", "alpn", "ciphersuites", "ciphers", "groups",
  "sigalgs", "min_version", "max_version", "ca_file",
  "ca_pem", "sni", "verify_host", "cert_file", "key_file",
  "insecure_skip_verify", "session", "grease"
];
function __shaped_decode_session(v) {
  const kept = v.replace(/[ \t\r\n]/g, "");
  const m = kept.length;
  if (m === 0 || m % 4 !== 0) return false;
  const sextet = function (c) {
    const k = c.charCodeAt(0);
    if (k >= 65 && k <= 90) return k - 65;
    if (k >= 97 && k <= 122) return k - 71;
    if (k >= 48 && k <= 57) return k + 4;
    if (c === "+") return 62;
    if (c === "/") return 63;
    return -1;
  };
  const pad = kept[m - 1] === "="
    ? (kept[m - 2] === "=" ? 2 : 1) : 0;
  let outLen = 0;
  for (let g = 0; g < m; g += 4) {
    const last = g + 4 === m;
    for (let k = 0; k < 4; k++) {
      const c = kept[g + k];
      if (c === "=") {
        if (!(last && k >= 4 - pad)) return false;
      } else if (sextet(c) < 0) return false;
    }
    outLen += last ? 3 - pad : 3;
  }
  return outLen > 0;
}
function __shaped_resolve(doc) {
  if (doc === "") return __shaped_default_eff();
  const parsed = __shaped_parse_json(doc);
  if (!parsed || parsed.t !== "obj") __shaped_throw(-22);
  const members = parsed.v;
  for (const kv of members)
    if (__shaped_known_keys.indexOf(kv[0]) < 0) __shaped_throw(-22);
  const get = function (k) {
    let found = null;
    for (const kv of members) if (kv[0] === k) found = kv[1];
    return found;
  };
  let badType = false;
  const strOpt = function (k) {
    const v = get(k);
    if (v === null || v.t === "null") return null;
    if (v.t === "str") return v.v;
    badType = true;
    return null;
  };
  const boolReq = function (k) {
    const v = get(k);
    if (v === null) return false;
    if (v.t === "bool") return v.v;
    badType = true;
    return false;
  };
  let alpn = null;
  const alpnV = get("alpn");
  if (alpnV !== null && alpnV.t !== "null") {
    if (alpnV.t === "arr") {
      alpn = alpnV.v.map(function (e) {
        if (e.t === "str") return e.v;
        badType = true;
        return "";
      });
    } else badType = true;
  }
  const p = {
    preset: strOpt("preset"), alpn: alpn,
    ciphersuites: strOpt("ciphersuites"),
    ciphers: strOpt("ciphers"), groups: strOpt("groups"),
    sigalgs: strOpt("sigalgs"),
    minVersion: strOpt("min_version"),
    maxVersion: strOpt("max_version"),
    caFile: strOpt("ca_file"), caPem: strOpt("ca_pem"),
    sni: strOpt("sni"), verifyHost: strOpt("verify_host"),
    certFile: strOpt("cert_file"), keyFile: strOpt("key_file"),
    insecure: boolReq("insecure_skip_verify"),
    session: strOpt("session"), grease: boolReq("grease")
  };
  if (badType) __shaped_throw(-22);
  if (p.grease) __shaped_throw(-1);
  let eff;
  if (p.preset === null) eff = __shaped_default_eff();
  else {
    eff = __shaped_preset(p.preset);
    if (eff === null) __shaped_throw(-22);
  }
  if (p.alpn !== null) eff.alpn = p.alpn;
  if (p.ciphersuites !== null) eff.ciphersuites = p.ciphersuites;
  if (p.ciphers !== null) eff.ciphers = p.ciphers;
  if (p.groups !== null) eff.groups = p.groups;
  if (p.sigalgs !== null) eff.sigalgs = p.sigalgs;
  const versionOk = function (v) {
    return v === null || v === "1.0" || v === "1.1"
      || v === "1.2" || v === "1.3";
  };
  if (!versionOk(p.minVersion)) __shaped_throw(-22);
  if (!versionOk(p.maxVersion)) __shaped_throw(-22);
  if (p.minVersion !== null) eff.minVersion = p.minVersion;
  if (p.maxVersion !== null) eff.maxVersion = p.maxVersion;
  if (p.caFile !== null) eff.caFile = p.caFile;
  if (p.caPem !== null) eff.caPem = p.caPem;
  if (eff.caFile !== null && eff.caPem !== null) __shaped_throw(-22);
  if (p.sni === "" || p.verifyHost === "") __shaped_throw(-22);
  if (p.sni !== null) eff.sni = p.sni;
  if (p.verifyHost !== null) eff.verifyHost = p.verifyHost;
  if (p.certFile !== null) eff.certFile = p.certFile;
  if (p.keyFile !== null) eff.keyFile = p.keyFile;
  if ((eff.certFile === null) !== (eff.keyFile === null))
    __shaped_throw(-22);
  eff.insecure = p.insecure;
  if (p.session !== null) {
    if (!__shaped_decode_session(p.session)) __shaped_throw(-22);
    eff.session = true;
  }
  return eff;
}
function __shaped_read_file(path) {
  const fs = __node_fs();
  if (!fs) return null;
  try { return __latin1(new Uint8Array(fs.readFileSync(path))); }
  catch (e) { return null; }
}
/* Lenient PEM certificate extraction mirroring the
   interpreter's tls_pem_certs plus a cert-shape check
   standing in for tls_parse_cert. */
function __shaped_pem_has_cert(text) {
  const begin = "-----BEGIN CERTIFICATE-----";
  const end = "-----END CERTIFICATE-----";
  const valOf = function (c) {
    const k = c.charCodeAt(0);
    if (k >= 65 && k <= 90) return k - 65;
    if (k >= 97 && k <= 122) return k - 71;
    if (k >= 48 && k <= 57) return k + 4;
    if (c === "+") return 62;
    if (c === "/") return 63;
    return -1;
  };
  let pos = 0;
  while (true) {
    const i = text.indexOf(begin, pos);
    if (i < 0) return false;
    const start = i + begin.length;
    const j = text.indexOf(end, start);
    if (j < 0) return false;
    const body = text.slice(start, j)
      .replace(/[^A-Za-z0-9+/=]/g, "");
    pos = j + end.length;
    if (body.length % 4 !== 0) continue;
    const der = [];
    let ok = true;
    for (let g = 0; g < body.length && ok; g += 4) {
      const c0 = body[g], c1 = body[g + 1];
      const c2 = body[g + 2], c3 = body[g + 3];
      const v0 = valOf(c0), v1 = valOf(c1);
      const v2 = c2 === "=" ? 0 : valOf(c2);
      const v3 = c3 === "=" ? 0 : valOf(c3);
      if (v0 < 0 || v1 < 0 || v2 < 0 || v3 < 0) { ok = false; break; }
      der.push((v0 << 2) | (v1 >> 4));
      if (c2 !== "=") der.push(((v1 & 15) << 4) | (v2 >> 2));
      if (c3 !== "=") der.push(((v2 & 3) << 6) | v3);
    }
    if (!ok) continue;
    const bytes = new Uint8Array(der);
    const outer = __der_top(bytes, 0x30);
    if (!outer) continue;
    const kids = __der_children(outer);
    if (kids && kids.length === 3 && kids[0].tag === 0x30)
      return true;
  }
}
const __shaped_suite_codes = {
  "TLS_AES_128_GCM_SHA256": 0x1301,
  "TLS_AES_256_GCM_SHA384": 0x1302,
  "TLS_CHACHA20_POLY1305_SHA256": 0x1303
};
const __shaped_group_codes = {
  "X25519MLKEM768": 0x11ec, "x25519": 0x001d, "X25519": 0x001d,
  "secp256r1": 0x0017, "P-256": 0x0017, "prime256v1": 0x0017,
  "secp384r1": 0x0018, "P-384": 0x0018,
  "secp521r1": 0x0019, "P-521": 0x0019,
  "x448": 0x001e, "X448": 0x001e,
  "ffdhe2048": 0x0100, "ffdhe3072": 0x0101,
  "ffdhe4096": 0x0102, "ffdhe6144": 0x0103,
  "ffdhe8192": 0x0104
};
const __shaped_group_wire = {
  0x11ec: "X25519MLKEM768", 0x001d: "X25519",
  0x0017: "P-256", 0x0018: "P-384", 0x0019: "P-521",
  0x001e: "X448", 0x0100: "ffdhe2048", 0x0101: "ffdhe3072",
  0x0102: "ffdhe4096", 0x0103: "ffdhe6144",
  0x0104: "ffdhe8192"
};
const __shaped_sigalg_codes = {
  "ecdsa_secp256r1_sha256": 0x0403,
  "ecdsa_secp384r1_sha384": 0x0503,
  "ecdsa_secp521r1_sha512": 0x0603,
  "rsa_pss_rsae_sha256": 0x0804,
  "rsa_pss_rsae_sha384": 0x0805,
  "rsa_pss_rsae_sha512": 0x0806,
  "ed25519": 0x0807, "ed448": 0x0808,
  "rsa_pss_pss_sha256": 0x0809,
  "rsa_pss_pss_sha384": 0x080a,
  "rsa_pss_pss_sha512": 0x080b,
  "rsa_pkcs1_sha256": 0x0401,
  "rsa_pkcs1_sha384": 0x0501,
  "rsa_pkcs1_sha512": 0x0601,
  "ecdsa_sha1": 0x0203,
  "rsa_pkcs1_sha1": 0x0201
};
function __shaped_is_ipv4(host) {
  const parts = host.split(".");
  if (parts.length !== 4) return null;
  const nums = [];
  for (const p of parts) {
    if (p.length === 0 || p.length > 3) return null;
    if (!/^[+-]?[0-9][0-9_]*$/.test(p)) return null;
    const v = parseInt(p.replace(/_/g, ""), 10);
    if (!(v >= 0 && v <= 255)) return null;
    nums.push(v);
  }
  return nums.join(".");
}
function __shaped_cfg(host, profile) {
  const eff = __shaped_resolve(profile);
  let certPem = null, keyPem = null;
  if (eff.certFile !== null) {
    const certText = __shaped_read_file(eff.certFile);
    const keyText = __shaped_read_file(eff.keyFile);
    if (certText === null || keyText === null) __shaped_throw(-5);
    const resp = __net_cmd("tlsctxcheck 0 "
      + __pty_b64(Buffer.from(certText, "latin1")) + " "
      + __pty_b64(Buffer.from(keyText, "latin1")));
    const parts = resp ? resp.split(" ") : [];
    if (parts[0] !== "ok" || parts.length < 4) __shaped_throw(-5);
    certPem = __latin1(Buffer.from(parts[1], "base64"));
    keyPem = __latin1(Buffer.from(parts[2], "base64"));
  }
  if (eff.session) __shaped_throw(-1);
  const versionConst = function (v) {
    if (v === null) return null;
    return { "1.0": 0x0301, "1.1": 0x0302,
             "1.2": 0x0303, "1.3": 0x0304 }[v];
  };
  const minV = versionConst(eff.minVersion);
  const maxV = versionConst(eff.maxVersion);
  if (minV !== null && maxV !== null && minV > maxV)
    __shaped_throw(-22);
  if (maxV !== null && maxV < 0x0304) __shaped_throw(-1);
  let alpnTotal = 0;
  for (const a of eff.alpn) {
    if (a.length === 0 || a.length > 255) __shaped_throw(-22);
    alpnTotal += 1 + a.length;
  }
  if (alpnTotal > 512) __shaped_throw(-22);
  const colonNames = function (v) {
    if (v === null) return null;
    const names = v.split(":").filter(function (x) {
      return x !== "";
    });
    if (names.length === 0) __shaped_throw(-22);
    return names;
  };
  let suiteNames = colonNames(eff.ciphersuites);
  if (suiteNames === null)
    suiteNames = ["TLS_AES_128_GCM_SHA256",
                  "TLS_AES_256_GCM_SHA384",
                  "TLS_CHACHA20_POLY1305_SHA256"];
  const suites = suiteNames.map(function (nm) {
    const code = __shaped_suite_codes[nm];
    if (code === undefined) __shaped_throw(-22);
    return code;
  });
  colonNames(eff.ciphers);
  const groupNames = colonNames(eff.groups);
  const groups = groupNames === null ? [0x001d]
    : groupNames.map(function (nm) {
        const code = __shaped_group_codes[nm];
        if (code === undefined) __shaped_throw(-22);
        return code;
      });
  let sigalgNames = colonNames(eff.sigalgs);
  if (sigalgNames === null)
    sigalgNames = ["ecdsa_secp256r1_sha256",
                   "ecdsa_secp384r1_sha384",
                   "rsa_pss_rsae_sha256", "rsa_pkcs1_sha256",
                   "ed25519", "ed448"];
  const sigalgs = sigalgNames.map(function (nm) {
    const code = __shaped_sigalg_codes[nm];
    if (code === undefined) __shaped_throw(-22);
    return code;
  });
  let caMode, caPem = null, caErr = -5, globalPems = [];
  if (eff.caFile !== null) {
    const text = __shaped_read_file(eff.caFile);
    if (text === null) __shaped_throw(-5);
    if (!__shaped_pem_has_cert(text)) __shaped_throw(-5);
    caMode = "replace"; caPem = text; caErr = -5;
  } else if (eff.caPem !== null) {
    if (!__shaped_pem_has_cert(eff.caPem)) __shaped_throw(-22);
    caMode = "replace"; caPem = eff.caPem; caErr = -22;
  } else {
    caMode = "default";
    for (const path of __tls_global_ca) {
      const text = __shaped_read_file(path);
      if (text === null) __shaped_throw(-5);
      globalPems.push(text);
    }
  }
  const sni = eff.sni !== null ? eff.sni : host;
  const verifyHost = eff.verifyHost !== null ? eff.verifyHost : sni;
  const helloCiphers =
    eff.bun && eff.ciphersuites === __shaped_tls13_suites
      ? [0x1301, 0x1302, 0x1303, 0xc02b, 0xc02f, 0xc02c,
         0xc030, 0xcca9, 0xcca8, 0xc009, 0xc013, 0xc00a,
         0xc014, 0x009c, 0x009d, 0x002f, 0x0035]
      : suites;
  return {
    eff: eff, sni: sni, verifyHost: verifyHost,
    insecure: eff.insecure, alpn: eff.alpn,
    suiteNames: suiteNames, suites: suites,
    groups: groups, sigalgNames: sigalgNames,
    sigalgs: sigalgs, caMode: caMode, caPem: caPem,
    caErr: caErr, globalPems: globalPems,
    certPem: certPem, keyPem: keyPem,
    hello: __tls_hello_info(helloCiphers, groups, sigalgs,
                            eff.alpn, eff.bun, sni)
  };
}
function __tls_hello_info(ciphers, groups, sigalgs, alpn,
                          bun, sni) {
  const hasSni = sni !== "" && __shaped_is_ipv4(sni) === null;
  const curves = groups.indexOf(0x001d) >= 0
    ? groups.slice() : groups.concat([0x001d]);
  let extensions;
  if (bun) {
    extensions = [];
    if (hasSni) extensions.push(0);
    extensions.push(23, 65281, 10, 11, 35);
    if (alpn.length > 0) extensions.push(16);
    extensions.push(5, 13, 18, 51, 45, 43);
  } else {
    extensions = [];
    if (hasSni) extensions.push(0);
    if (alpn.length > 0) extensions.push(16);
    extensions.push(43, 10, 13, 51, 45);
  }
  let alpnFirst = 0, alpnLast = 0, seen = false;
  for (const a of alpn) {
    if (a.length === 0) continue;
    if (!seen) { alpnFirst = a.charCodeAt(0); seen = true; }
    alpnLast = a.charCodeAt(a.length - 1);
  }
  return { ciphers: ciphers, extensions: extensions,
           curves: curves,
           pointFormats: bun ? [0] : [],
           sigalgs: sigalgs, hasSni: hasSni,
           alpnFirst: alpnFirst, alpnLast: alpnLast };
}
function __shaped_is_grease(v) {
  return (v & 0xff) === (v >> 8) && (v & 0x0f) === 0x0a;
}
function __shaped_capped(vals, cap, grease) {
  const out = [];
  for (const v of vals) {
    if (grease && __shaped_is_grease(v)) continue;
    if (out.length < cap) out.push(v);
  }
  return out;
}
function __shaped_ja3_string(info) {
  const join = function (vals) { return vals.join("-"); };
  return "771,"
    + join(__shaped_capped(info.ciphers, 128, true)) + ","
    + join(__shaped_capped(info.extensions, 128, true)) + ","
    + join(__shaped_capped(info.curves, 64, true)) + ","
    + join(__shaped_capped(info.pointFormats, 32, false));
}
function __shaped_hex_digest(algo, text) {
  const crypto = __node_crypto();
  if (!crypto) throw new Error("sa-js: shaped needs node crypto");
  return crypto.createHash(algo)
    .update(Buffer.from(text, "latin1")).digest("hex");
}
function __shaped_ja4(info) {
  const hex4 = function (v) {
    return v.toString(16).padStart(4, "0");
  };
  const ciphers = __shaped_capped(info.ciphers, 128, true);
  const extensions = __shaped_capped(info.extensions, 128, true);
  const sigalgs = __shaped_capped(info.sigalgs, 64, false);
  const cipherPart = ciphers.length === 0
    ? "000000000000"
    : __shaped_hex_digest("sha256",
        ciphers.slice().sort(function (a, b) { return a - b; })
          .map(hex4).join(",")).slice(0, 12);
  const exts = extensions.filter(function (e) {
    return e !== 0 && e !== 16;
  });
  let extPart;
  if (exts.length === 0 && sigalgs.length === 0)
    extPart = "000000000000";
  else {
    let input = exts.slice().sort(function (a, b) {
      return a - b;
    }).map(hex4).join(",");
    if (sigalgs.length > 0)
      input += "_" + sigalgs.map(hex4).join(",");
    extPart = __shaped_hex_digest("sha256", input).slice(0, 12);
  }
  const cc = Math.min(ciphers.length, 99);
  const ec = Math.min(extensions.length, 99);
  const a = info.alpnFirst !== 0
    ? String.fromCharCode(info.alpnFirst) : "0";
  const l = info.alpnLast !== 0
    ? String.fromCharCode(info.alpnLast) : "0";
  return "t13" + (info.hasSni ? "d" : "i")
    + String(cc).padStart(2, "0")
    + String(ec).padStart(2, "0") + a + l
    + "_" + cipherPart + "_" + extPart;
}
function __tls_shaped_connect(hostPtr, hostLen, port, profPtr,
                              profLen, out, startFd) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  hostPtr = Math.trunc(hostPtr);
  hostLen = Math.trunc(hostLen);
  profPtr = Math.trunc(profPtr);
  profLen = Math.trunc(profLen);
  if (hostPtr === 0 || hostLen <= 0 || profLen < 0
      || (profPtr === 0 && profLen > 0)) return -22;
  let host, profile;
  try {
    host = __latin1(__bytes(hostPtr, hostLen));
    profile = profLen === 0 ? ""
      : __latin1(__bytes(profPtr, profLen));
  } catch (e) { return -5; }
  let cfg;
  try { cfg = __shaped_cfg(host, profile); }
  catch (e) {
    return e && e.shapedCode !== undefined ? e.shapedCode : -5;
  }
  const spec = {
    sni: cfg.sni,
    sni_send: cfg.sni !== ""
      && __shaped_is_ipv4(cfg.sni) === null,
    verify_host: cfg.verifyHost,
    verify_ip: __shaped_is_ipv4(cfg.verifyHost),
    insecure: cfg.insecure,
    ca_mode: cfg.caMode, ca_pem: cfg.caPem,
    ca_err: cfg.caErr, global_pems: cfg.globalPems,
    alpn: cfg.alpn, suites: cfg.suiteNames,
    groups: cfg.hello.curves.map(function (g) {
      return __shaped_group_wire[g];
    }),
    sigalgs: cfg.sigalgNames,
    cert_pem: cfg.certPem, key_pem: cfg.keyPem
  };
  const specArg = __pty_b64(
    Buffer.from(JSON.stringify(spec), "latin1"));
  let resp, id;
  if (startFd !== null) {
    startFd = Math.trunc(startFd);
    if (startFd < 0) return -22;
    if (__net_streams.has(startFd)) {
      id = __net_streams.get(startFd);
      __net_streams.delete(startFd);
    } else if (__net_synth.has(startFd)) {
      id = __net_synth.get(startFd);
      __net_synth.delete(startFd);
      __net_synth_by_id.delete(id);
    } else return -22;
    resp = __net_cmd("tlsshapedstart " + id + " " + specArg);
    if (!resp || !resp.startsWith("ok ")) {
      if (resp && resp.startsWith("tlserr "))
        return parseInt(resp.split(" ")[1], 10);
      return -5;
    }
  } else {
    port = Math.trunc(port);
    if (port <= 0 || port > 65535) return -22;
    resp = __net_cmd("tlsshaped "
      + __pty_b64(Buffer.from(host, "latin1")) + " " + port
      + " " + specArg);
    if (!resp || !resp.startsWith("ok ")) {
      if (resp && resp.startsWith("tlserr "))
        return parseInt(resp.split(" ")[1], 10);
      return -5;
    }
    id = parseInt(resp.split(" ")[1], 10);
  }
  const parts = resp.split(" ");
  const base = startFd !== null ? 1 : 2;
  const cipher = parts[base] && parts[base] !== "-"
    ? __latin1(Buffer.from(parts[base], "base64")) : "";
  const alpn = parts[base + 1] && parts[base + 1] !== "-"
    ? __latin1(Buffer.from(parts[base + 1], "base64")) : "";
  const peer = parts[base + 2] && parts[base + 2] !== "-"
    ? new Uint8Array(Buffer.from(parts[base + 2], "base64"))
    : null;
  const h = __fs_next++;
  __tls_conns.set(h, { id: id, dead: false, cipher: cipher,
                       alpn: alpn, peer: peer,
                       hello: cfg.hello });
  __store(out, "u64", h);
  return 0;
}
function __tls_shaped_close(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  const conn = __tls_conns.get(h);
  if (!conn) return -22;
  __tls_conns.delete(h);
  __net_cmd(conn.dead ? "close " + conn.id
                      : "tlsclose " + conn.id);
  return 0;
}
function __tls_shaped_probe_new(out, bytes) {
  const h = __fs_next++;
  __tls_shaped_probe.set(h, bytes);
  __store(out, "u64", h);
  return 0;
}
function __tls_shaped_negotiated_json(h, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const conn = __tls_conns.get(Math.trunc(h));
  if (!conn) return -22;
  const cipher = conn.cipher === "TLS_AES_256_GCM_SHA384"
      || conn.cipher === "TLS_CHACHA20_POLY1305_SHA256"
    ? conn.cipher : "TLS_AES_128_GCM_SHA256";
  const text = "{\"version\":\"TLSv1.3\",\"cipher\":\"" + cipher
    + "\",\"alpn\":\"" + (conn.alpn || "")
    + "\",\"session_reused\":false}";
  return __tls_shaped_probe_new(
    out, Buffer.from(text, "latin1"));
}
function __tls_shaped_peer_cert_chain_json(h, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const conn = __tls_conns.get(Math.trunc(h));
  if (!conn) return -22;
  return __tls_shaped_probe_new(out, Buffer.from(
    __tlssrv_peer_chain(conn.peer || null), "latin1"));
}
function __tls_shaped_session_blob(h, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  if (!__tls_conns.has(Math.trunc(h))) return -22;
  return -1;
}
function __tls_shaped_hello(h, out, cap, outLen, kind) {
  outLen = Math.trunc(outLen);
  if (outLen === 0) return -22;
  const conn = __tls_conns.get(Math.trunc(h));
  if (!conn || !conn.hello) return -22;
  let text;
  try {
    text = kind === 0
      ? __shaped_hex_digest("md5",
          __shaped_ja3_string(conn.hello))
      : kind === 1 ? __shaped_ja3_string(conn.hello)
      : __shaped_ja4(conn.hello);
  } catch (e) { return -22; }
  cap = Math.trunc(cap);
  out = Math.trunc(out);
  if (cap < 0) return -22;
  if (cap > 0 && out === 0) return -22;
  __store(outLen, "u64", text.length);
  const n = Math.min(cap, text.length);
  if (n > 0) __mem.set(Buffer.from(text, "latin1").subarray(0, n), out);
  return cap > 0 && cap < text.length ? 9 : 0;
}
function __tls_shaped_buffer_data(h) {
  const bytes = __tls_shaped_probe.get(Math.trunc(h));
  return bytes === undefined ? 0 : __intern(bytes);
}
function __tls_shaped_buffer_len(h) {
  const bytes = __tls_shaped_probe.get(Math.trunc(h));
  return bytes === undefined ? 0 : bytes.length;
}
function __tls_shaped_buffer_free(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  if (!__tls_shaped_probe.has(h)) return -22;
  __tls_shaped_probe.delete(h);
  return 0;
}
/* TLS server core (sa_std_tls_server_supported,
   ctx_create/ctx_create_memory/ctx_free,
   ctx_set_alpn/ctx_require_client_cert/
   ctx_set_version_bounds, accept/read/write/close,
   negotiated_json/peer_cert_chain_json/
   session_verify_result, status_json,
   buffer_data/len/free), mirroring the interpreter:
   handles from the shared 1000000 counter, negative
   codes (-22 invalid, -5 io/handshake, -1 accept
   when max version excludes TLS 1.3, -100 required
   client certificate missing/unverified), out slots
   zeroed before validation with a null out reporting
   -22, create_memory PEM-structural failures -22
   while the file form reports -5 and defers a
   cert/key mismatch to accept, memory form keeping
   extra chain certificates while the file form
   keeps only the leaf, ALPN csv trimmed with an
   empty string clearing, version bounds applying
   min before validating max, accept consuming a
   std_net stream handle even on handshake failure,
   read/write cap/len 0 and close_notify/bare-FIN
   reads all -5 (unlike the client family), close
   of 0 succeeding and unknown -22, probe buffers
   family-scoped away from the client trio, none of
   the family touching sa_std_last_error.  Sessions
   live in the python3 net supervisor (ssl module,
   TLS 1.3 only, 15s handshake timeout); context
   validation runs there too (PEM block/base64
   structure ported, certificate/key parse and
   match via openssl, EC curves limited to
   P-256/P-384).  Disclosed divergences: OpenSSL
   cipher preference differs from the interpreter's
   AES-128-first order; peer_cert_chain_json lists
   only the leaf (python exposes no presented
   chain); accept takes a std_net stream handle or
   its synthetic raw fd, other raw fds report -5;
   exotic DER acceptance follows openssl, not the
   native parser; non-ASCII ALPN bytes are
   re-encoded; close sends close_notify via a
   short-timeout unwrap; without python3 context
   creation and accept report -5 where the
   interpreter would succeed. */
const __tlssrv_ctxs = new Map();
const __tlssrv_sessions = new Map();
const __tlssrv_probe = new Map();
function __tlssrv_supported(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u32", 1);
  return 0;
}
function __tlssrv_ctx_create(aPtr, aLen, bPtr, bLen, out, files) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  aPtr = Math.trunc(aPtr);
  bPtr = Math.trunc(bPtr);
  aLen = Math.trunc(aLen);
  bLen = Math.trunc(bLen);
  if (aPtr === 0 || bPtr === 0 || aLen < 0 || bLen < 0) return -22;
  let a, b;
  try {
    a = __bytes(aPtr, aLen);
    b = __bytes(bPtr, bLen);
  } catch (e) { return -22; }
  let certPem = a, keyPem = b;
  if (files) {
    if (aLen >= 4096 || bLen >= 4096) return -22;
    const fs = __node_fs();
    if (!fs) return -5;
    try {
      certPem = new Uint8Array(fs.readFileSync(__latin1(a)));
      keyPem = new Uint8Array(fs.readFileSync(__latin1(b)));
    } catch (e) { return -5; }
  }
  const resp = __net_cmd("tlsctxcheck " + (files ? 1 : 0) + " "
    + __pty_b64(certPem) + " " + __pty_b64(keyPem));
  if (!resp) return -5;
  if (resp.startsWith("tlserr "))
    return parseInt(resp.split(" ")[1], 10);
  const parts = resp.split(" ");
  if (parts[0] !== "ok" || parts.length < 4) return -5;
  const h = __fs_next++;
  __tlssrv_ctxs.set(h, {
    cert: __latin1(Buffer.from(parts[1], "base64")),
    key: __latin1(Buffer.from(parts[2], "base64")),
    broken: parts[3] === "1",
    alpn: [], minV: 0, maxV: 0, require: false, ca: null
  });
  __store(out, "u64", h);
  return 0;
}
function __tlssrv_ctx_free(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  if (!__tlssrv_ctxs.has(h)) return -22;
  __tlssrv_ctxs.delete(h);
  return 0;
}
function __tlssrv_ctx_set_alpn(h, ptr, len) {
  const ctx = __tlssrv_ctxs.get(Math.trunc(h));
  if (!ctx) return -22;
  len = Math.trunc(len);
  if (len < 0) return -22;
  ptr = Math.trunc(ptr);
  if (ptr === 0) return -22;
  let text;
  try { text = len === 0 ? "" : __latin1(__bytes(ptr, len)); }
  catch (e) { return -22; }
  if (text === "") { ctx.alpn = []; return 0; }
  const pieces = text.split(",").map(function (p) {
    return p.replace(/^[ \t]+/, "").replace(/[ \t]+$/, "");
  });
  for (const p of pieces)
    if (p === "" || p.length > 255) return -22;
  ctx.alpn = pieces;
  return 0;
}
function __tlssrv_ctx_require_client_cert(h, ptr, len) {
  const ctx = __tlssrv_ctxs.get(Math.trunc(h));
  if (!ctx) return -22;
  len = Math.trunc(len);
  if (len < 0) return -22;
  const fs = __node_fs();
  if (len === 0) {
    if (!fs) return -5;
    const paths = ["/etc/ssl/certs/ca-certificates.crt",
      "/etc/pki/tls/certs/ca-bundle.crt", "/etc/ssl/cert.pem",
      "/etc/pki/tls/cert.pem"];
    for (const path of paths) {
      let pem;
      try { pem = fs.readFileSync(path); }
      catch (e) { continue; }
      if (!__tls_pem_validate(new Uint8Array(pem))) return -5;
      ctx.require = true;
      ctx.ca = "default";
      return 0;
    }
    return -5;
  }
  ptr = Math.trunc(ptr);
  if (ptr === 0 || len >= 4096) return -22;
  let path;
  try { path = __latin1(__bytes(ptr, len)); }
  catch (e) { return -22; }
  if (!fs) return -5;
  let pem;
  try { pem = fs.readFileSync(path); }
  catch (e) { return -5; }
  if (!__tls_pem_validate(new Uint8Array(pem))) return -5;
  ctx.require = true;
  ctx.ca = __latin1(new Uint8Array(pem));
  return 0;
}
function __tlssrv_ctx_set_version_bounds(h, mn, mx) {
  const ctx = __tlssrv_ctxs.get(Math.trunc(h));
  if (!ctx) return -22;
  mn = Math.trunc(mn);
  mx = Math.trunc(mx);
  const valid = function (v) { return v === 0 || v === 2 || v === 3; };
  if (!valid(mn)) return -22;
  ctx.minV = mn;
  if (!valid(mx)) return -22;
  ctx.maxV = mx;
  return 0;
}
function __tlssrv_json_escape(s) {
  let out = "";
  for (let i = 0; i < s.length; i++) {
    const c = s[i], k = s.charCodeAt(i);
    if (c === "\"") out += "\\\"";
    else if (c === "\\") out += "\\\\";
    else if (c === "\n") out += "\\n";
    else if (c === "\r") out += "\\r";
    else if (c === "\t") out += "\\t";
    else if (k < 0x20)
      out += "\\u" + k.toString(16).padStart(4, "0");
    else out += c;
  }
  return out;
}
function __tlssrv_accept(ctxH, fd, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const ctx = __tlssrv_ctxs.get(Math.trunc(ctxH));
  if (!ctx) return -22;
  fd = Math.trunc(fd);
  if (fd < 0) return -22;
  let id;
  if (__net_streams.has(fd)) {
    id = __net_streams.get(fd);
    __net_streams.delete(fd);
  } else if (__net_synth.has(fd)) {
    id = __net_synth.get(fd);
    __net_synth.delete(fd);
    __net_synth_by_id.delete(id);
  } else return -5;
  const caArg = !ctx.require ? "-"
    : ctx.ca === "default" ? "default"
    : __pty_b64(Buffer.from(ctx.ca, "latin1"));
  const resp = __net_cmd("tlsaccept " + id + " "
    + __pty_b64(Buffer.from(ctx.cert, "latin1")) + " "
    + __pty_b64(Buffer.from(ctx.key, "latin1")) + " "
    + (ctx.alpn.length > 0
        ? __pty_b64(Buffer.from(ctx.alpn.join("\n"), "latin1")) : "-")
    + " " + ctx.maxV + " " + (ctx.require ? 1 : 0) + " " + caArg
    + " " + (ctx.broken ? 1 : 0));
  if (!resp) return -5;
  if (resp.startsWith("tlserr "))
    return parseInt(resp.split(" ")[1], 10);
  const parts = resp.split(" ");
  if (parts[0] !== "ok" || parts.length < 4) return -5;
  const cipher = __latin1(Buffer.from(parts[1], "base64"));
  const alpn = parts[2] === "-" ? ""
    : __latin1(Buffer.from(parts[2], "base64"));
  const peer = parts[3] === "-" ? null
    : new Uint8Array(Buffer.from(parts[3], "base64"));
  const h = __fs_next++;
  __tlssrv_sessions.set(h, {
    id: id, dead: false, peer: peer,
    negotiated: "{\"version\":\"TLSv1.3\",\"cipher\":\""
      + __tlssrv_json_escape(cipher) + "\",\"alpn\":\""
      + __tlssrv_json_escape(alpn) + "\"}"
  });
  __store(out, "u64", h);
  return 0;
}
function __tlssrv_read(h, buf, cap, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const sess = __tlssrv_sessions.get(Math.trunc(h));
  if (!sess) return -22;
  buf = Math.trunc(buf);
  if (buf === 0) return -22;
  cap = Math.trunc(cap);
  if (cap < 0) return -22;
  if (cap === 0 || sess.dead) return -5;
  const resp = __net_cmd("tlsread " + sess.id + " " + cap);
  if (!resp || resp === "eof" || !resp.startsWith("ok ")) {
    sess.dead = true;
    return -5;
  }
  const data = Buffer.from(resp.split(" ")[2] || "", "base64");
  try { __mem.set(data, buf); }
  catch (e) { sess.dead = true; return -5; }
  __store(out, "u64", data.length);
  return 0;
}
function __tlssrv_write(h, buf, len, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const sess = __tlssrv_sessions.get(Math.trunc(h));
  if (!sess) return -22;
  buf = Math.trunc(buf);
  if (buf === 0) return -22;
  len = Math.trunc(len);
  if (len < 0) return -22;
  if (len === 0) return -5;
  let data;
  try { data = __bytes(buf, len); }
  catch (e) { return -22; }
  if (sess.dead) return -5;
  const resp = __net_cmd("tlswrite " + sess.id + " " + __pty_b64(data));
  if (!resp || !resp.startsWith("ok ")) {
    sess.dead = true;
    return -5;
  }
  __store(out, "u64", parseInt(resp.split(" ")[1], 10));
  return 0;
}
function __tlssrv_close(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  const sess = __tlssrv_sessions.get(h);
  if (!sess) return -22;
  __tlssrv_sessions.delete(h);
  __net_cmd("tlsclose " + sess.id);
  return 0;
}
function __tlssrv_probe_new(out, bytes) {
  const h = __fs_next++;
  __tlssrv_probe.set(h, bytes);
  __store(out, "u64", h);
  return 0;
}
function __tlssrv_children(content) {
  const st = { pos: 0 }, acc = [];
  while (st.pos < content.length) {
    const c = __der_read(content, st);
    if (!c) return null;
    acc.push(c);
  }
  return acc;
}
function __tlssrv_oid_str(e) {
  if (!e || e.tag !== 0x06 || e.content.length === 0) return "";
  const b = e.content;
  const parts = [Math.floor(b[0] / 40), b[0] % 40];
  let v = 0;
  for (let i = 1; i < b.length; i++) {
    v = v * 128 + (b[i] & 127);
    if (!(b[i] & 128)) { parts.push(v); v = 0; }
  }
  return parts.join(".");
}
function __tlssrv_dir_string(e) {
  const b = e.content;
  if (e.tag === 0x1e) {
    let out = "";
    const n = Math.floor(b.length / 2);
    for (let i = 0; i < n; i++) {
      const u = (b[2 * i] << 8) | b[2 * i + 1];
      if (u >= 0xd800 && u <= 0xdbff && i + 1 < n) {
        const u2 = (b[2 * i + 2] << 8) | b[2 * i + 3];
        if (u2 >= 0xdc00 && u2 <= 0xdfff) {
          out += String.fromCodePoint(
            0x10000 + ((u - 0xd800) << 10) + (u2 - 0xdc00));
          i++;
          continue;
        }
      }
      out += String.fromCharCode(u);
    }
    return out;
  }
  if (e.tag === 0x1c) {
    let out = "";
    for (let i = 0; i + 4 <= b.length; i += 4) {
      const cp = b[i] * 16777216 + (b[i + 1] << 16)
        + (b[i + 2] << 8) + b[i + 3];
      try { out += String.fromCodePoint(cp); }
      catch (err) { out += "�"; }
    }
    return out;
  }
  return __latin1(b);
}
const __tlssrv_name_attrs = {
  "2.5.4.3": "CN", "2.5.4.4": "SN", "2.5.4.5": "serialNumber",
  "2.5.4.6": "C", "2.5.4.7": "L", "2.5.4.8": "ST",
  "2.5.4.9": "street", "2.5.4.10": "O", "2.5.4.11": "OU",
  "2.5.4.12": "title", "2.5.4.17": "postalCode", "2.5.4.42": "GN",
  "2.5.4.97": "organizationIdentifier",
  "1.2.840.113549.1.9.1": "emailAddress",
  "0.9.2342.19200300.100.1.25": "DC",
  "0.9.2342.19200300.100.1.1": "UID"
};
function __tlssrv_render_name(nameEl) {
  if (!nameEl || nameEl.tag !== 0x30) return "";
  const rdns = __tlssrv_children(nameEl.content);
  if (!rdns) return "";
  const escapeValue = function (v) {
    let out = "";
    for (let i = 0; i < v.length; i++) {
      const c = v[i], k = v.charCodeAt(i);
      if (",+\"\\<>;".indexOf(c) >= 0) out += "\\" + c;
      else if (c === "#" && i === 0) out += "\\#";
      else if (c === " " && (i === 0 || i === v.length - 1))
        out += "\\ ";
      else if (k < 0x20)
        out += "\\" + k.toString(16).toUpperCase().padStart(2, "0");
      else out += c;
    }
    return out;
  };
  return rdns.map(function (rdn) {
    const atvs = __tlssrv_children(rdn.content);
    if (!atvs) return "";
    const parts = [];
    for (const atv of atvs) {
      const kids = __tlssrv_children(atv.content);
      if (kids && kids.length === 2 && kids[0].tag === 0x06) {
        const oid = __tlssrv_oid_str(kids[0]);
        parts.push((__tlssrv_name_attrs[oid] || oid) + " = "
          + escapeValue(__tlssrv_dir_string(kids[1])));
      }
    }
    return parts.join(" + ");
  }).join(", ");
}
function __tlssrv_common_name(nameEl) {
  if (!nameEl || nameEl.tag !== 0x30) return "";
  const rdns = __tlssrv_children(nameEl.content);
  if (!rdns) return "";
  let found = "";
  for (const rdn of rdns) {
    const atvs = __tlssrv_children(rdn.content);
    if (!atvs) continue;
    for (const atv of atvs) {
      const kids = __tlssrv_children(atv.content);
      if (kids && kids.length === 2 && kids[0].tag === 0x06
          && __tlssrv_oid_str(kids[0]) === "2.5.4.3" && found === "")
        found = __tlssrv_dir_string(kids[1]);
    }
  }
  return found;
}
function __tlssrv_x509_time(e) {
  const yd = e.tag === 0x17 ? 2 : e.tag === 0x18 ? 4 : 0;
  if (yd === 0) return null;
  const s = __latin1(e.content);
  const digits = function (i, len) {
    if (i + len > s.length) return null;
    let v = 0;
    for (let j = 0; j < len; j++) {
      const c = s.charCodeAt(i + j);
      if (c < 48 || c > 57) return null;
      v = v * 10 + c - 48;
    }
    return v;
  };
  let year = digits(0, yd);
  const mon = digits(yd, 2), day = digits(yd + 2, 2);
  const hour = digits(yd + 4, 2), min = digits(yd + 6, 2);
  if (year === null || mon === null || day === null
      || hour === null || min === null) return null;
  if (yd === 2) year = year < 50 ? 2000 + year : 1900 + year;
  let rest = yd + 8;
  let sec = digits(rest, 2);
  if (sec === null) sec = 0; else rest += 2;
  if (rest < s.length && (s[rest] === "." || s[rest] === ",")) {
    rest++;
    while (rest < s.length && s[rest] >= "0" && s[rest] <= "9")
      rest++;
  }
  let offset = 0;
  if (rest < s.length && s[rest] !== "Z") {
    if (s[rest] !== "+" && s[rest] !== "-") return null;
    const hh = digits(rest + 1, 2), mm = digits(rest + 3, 2);
    if (hh === null || mm === null) return null;
    offset = (hh * 60 + mm) * (s[rest] === "+" ? 1 : -1);
  }
  return __x509_days_from_civil(year, mon, day) * 86400
    + hour * 3600 + min * 60 + sec - offset * 60;
}
function __tlssrv_hex(bytes, colon) {
  const parts = [];
  for (const b of bytes)
    parts.push(b.toString(16).toUpperCase().padStart(2, "0"));
  return parts.join(colon ? ":" : "");
}
function __tlssrv_peer_chain(peer) {
  if (!peer || peer.length === 0) return "{\"certificates\":[]}";
  let fp = "";
  try {
    const crypto = __node_crypto();
    fp = __tlssrv_hex(__sha_digest(crypto, "sha256", peer), true);
  } catch (e) {
    fp = __tlssrv_hex(new Uint8Array(32), true);
  }
  const defensive = "{\"certificates\":[{\"subject\":\"\","
    + "\"issuer\":\"\",\"sha256_fingerprint\":\"" + fp
    + "\",\"fields_parsed\":false}]}";
  try {
    const outer = __der_top(peer, 0x30);
    const top = outer ? __der_children(outer) : null;
    if (!top || top.length !== 3) return defensive;
    const tbs = top[0], alg = top[1], sigbits = top[2];
    if (sigbits.tag !== 0x03 || sigbits.content.length === 0
        || sigbits.content[0] !== 0) return defensive;
    const algKids = __der_children(alg);
    if (!algKids || algKids.length < 1 || algKids[0].tag !== 0x06)
      return defensive;
    let kids = __der_children(tbs);
    if (!kids) return defensive;
    if (kids.length > 0 && kids[0].tag === 0xa0) kids = kids.slice(1);
    if (kids.length < 6) return defensive;
    const serial = kids[0], issuer = kids[2], validity = kids[3];
    const subject = kids[4], spki = kids[5], rest = kids.slice(6);
    const valKids = __der_children(validity);
    const spkiKids = __der_children(spki);
    if (!valKids || valKids.length !== 2
        || !spkiKids || spkiKids.length !== 2) return defensive;
    const spkiAlg = __der_children(spkiKids[0]);
    if (!spkiAlg || spkiAlg.length < 1 || spkiAlg[0].tag !== 0x06
        || spkiKids[1].tag !== 0x03
        || spkiKids[1].content.length === 0
        || spkiKids[1].content[0] !== 0) return defensive;
    const nb = __tlssrv_x509_time(valKids[0]);
    const na = __tlssrv_x509_time(valKids[1]);
    if (nb === null || na === null) return defensive;
    const sanDns = [], sanIp = [];
    for (const e of rest) {
      if (e.tag !== 0xa3) continue;
      const wrapped = __tlssrv_children(e.content);
      if (!wrapped || wrapped.length !== 1) continue;
      const exts = __der_children(wrapped[0]);
      if (!exts) continue;
      for (const ext of exts) {
        const ek = __der_children(ext);
        if (!ek || ek.length < 2) continue;
        const val = ek.slice(1).find(function (v) {
          return v.tag === 0x04;
        });
        if (!val || __tlssrv_oid_str(ek[0]) !== "2.5.29.17")
          continue;
        const namesSeq = __der_top(val.content, 0x30);
        const names = namesSeq ? __der_children(namesSeq) : null;
        if (!names) continue;
        for (const gn of names) {
          if (gn.tag === 0x82) sanDns.push(__latin1(gn.content));
          else if (gn.tag === 0x87) sanIp.push(gn.content);
        }
      }
    }
    const esc = __tlssrv_json_escape;
    return "{\"certificates\":[{\"subject\":\""
      + esc(__tlssrv_render_name(subject)) + "\",\"issuer\":\""
      + esc(__tlssrv_render_name(issuer))
      + "\",\"sha256_fingerprint\":\"" + fp
      + "\",\"common_name\":\""
      + esc(__tlssrv_common_name(subject)) + "\",\"san_dns\":["
      + sanDns.map(function (n) { return "\"" + esc(n) + "\""; })
          .join(",")
      + "],\"san_ip\":["
      + sanIp.map(function (ip) {
          return "\"" + (ip.length === 4
            ? Array.from(ip).join(".") : __tlssrv_hex(ip, true))
            + "\"";
        }).join(",")
      + "],\"not_before\":" + nb + ",\"not_after\":" + na
      + ",\"serial_hex\":\"" + __tlssrv_hex(serial.content, false)
      + "\"}]}";
  } catch (e) { return defensive; }
}
function __tlssrv_negotiated_json(h, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const sess = __tlssrv_sessions.get(Math.trunc(h));
  if (!sess) return -22;
  return __tlssrv_probe_new(out, __encoder.encode(sess.negotiated));
}
function __tlssrv_peer_cert_chain_json(h, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const sess = __tlssrv_sessions.get(Math.trunc(h));
  if (!sess) return -22;
  return __tlssrv_probe_new(out,
    __encoder.encode(__tlssrv_peer_chain(sess.peer)));
}
function __tlssrv_session_verify_result(h, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u32", 0);
  if (!__tlssrv_sessions.has(Math.trunc(h))) return -22;
  __store(out, "u32", 0);
  return 0;
}
function __tlssrv_status_json(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  return __tlssrv_probe_new(out, __encoder.encode(
    "{\"module\":\"tls_server\",\"backend\":\"native-ocaml\","
    + "\"supported\":true,\"protocolMachine\":true}"));
}
function __tlssrv_buffer_data(h) {
  const bytes = __tlssrv_probe.get(Math.trunc(h));
  return bytes === undefined ? 0 : __intern(bytes);
}
function __tlssrv_buffer_len(h) {
  const bytes = __tlssrv_probe.get(Math.trunc(h));
  return bytes === undefined ? 0 : bytes.length;
}
function __tlssrv_buffer_free(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  if (!__tlssrv_probe.has(h)) return -22;
  __tlssrv_probe.delete(h);
  return 0;
}
/* DTLS server core (sa_std_dtls_supported,
   server_ctx_create/server_ctx_free, server_accept/
   server_read/server_write/server_close, status_json,
   buffer_data/len/free; there is no client family),
   mirroring the interpreter: handles from the shared
   1000000 counter in tables isolated from the TLS
   server family, negative codes (-22 invalid, -5 io/
   handshake), out slots zeroed before validation with
   a null out reporting -22, ctx_create files-only
   with path lengths capped below 4096 and a cert/key
   mismatch deferred to accept (which then reports -5
   before any IO and does not consume the fd), accept
   not consuming the udp handle and close not closing
   it (caller keeps ownership, as in the interpreter),
   read cap 0 / write len 0 / dead session / alert
   including close_notify all -5, partial-cap reads
   keeping the record leftover, writes chunked into
   8192-byte records, probe buffers family-scoped,
   none of the family touching sa_std_last_error.
   Sessions live in the python3 net supervisor over
   libssl DTLS 1.2 (memory-BIO shuttle onto the udp
   socket, since BIO dgram recvmsg is blocked in some
   sandboxes; AES-128-GCM first, P-256 only, like the
   interpreter).  Disclosed divergences: no
   HelloVerifyRequest cookie exchange (the ClientHello
   is accepted directly, so a garbage first datagram
   fails fast instead of after the interpreter's
   cookie-phase timeouts); accept takes a std_net udp
   handle or its synthetic raw fd, stream handles and
   other raw fds report -5; a read returns at most one
   record where the interpreter concatenates every
   record in the datagram; the peer is fixed at accept
   (later datagrams from another address are filtered
   by the connected socket, the interpreter would
   switch peer); without python3 or libssl context
   creation and accept report -5 where the interpreter
   would succeed. */
const __dtls_ctxs = new Map();
const __dtls_sessions = new Map();
const __dtls_probe = new Map();
function __dtls_supported(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u32", 1);
  return 0;
}
function __dtls_ctx_create(certPtr, certLen, keyPtr, keyLen, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  certPtr = Math.trunc(certPtr);
  keyPtr = Math.trunc(keyPtr);
  certLen = Math.trunc(certLen);
  keyLen = Math.trunc(keyLen);
  if (certPtr === 0 || keyPtr === 0 || certLen < 0 || keyLen < 0
      || certLen >= 4096 || keyLen >= 4096) return -22;
  let certPath, keyPath;
  try {
    certPath = __bytes(certPtr, certLen);
    keyPath = __bytes(keyPtr, keyLen);
  } catch (e) { return -22; }
  const fs = __node_fs();
  if (!fs) return -5;
  let certPem, keyPem;
  try {
    certPem = new Uint8Array(fs.readFileSync(__latin1(certPath)));
    keyPem = new Uint8Array(fs.readFileSync(__latin1(keyPath)));
  } catch (e) { return -5; }
  const resp = __net_cmd("tlsctxcheck 1 "
    + __pty_b64(certPem) + " " + __pty_b64(keyPem));
  if (!resp) return -5;
  if (resp.startsWith("tlserr "))
    return parseInt(resp.split(" ")[1], 10);
  const parts = resp.split(" ");
  if (parts[0] !== "ok" || parts.length < 4) return -5;
  const h = __fs_next++;
  __dtls_ctxs.set(h, {
    cert: __latin1(Buffer.from(parts[1], "base64")),
    key: __latin1(Buffer.from(parts[2], "base64")),
    broken: parts[3] === "1"
  });
  __store(out, "u64", h);
  return 0;
}
function __dtls_ctx_free(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  if (!__dtls_ctxs.has(h)) return -22;
  __dtls_ctxs.delete(h);
  return 0;
}
function __dtls_accept(ctxH, fd, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const ctx = __dtls_ctxs.get(Math.trunc(ctxH));
  if (!ctx) return -22;
  fd = Math.trunc(fd);
  if (fd < 0) return -22;
  if (ctx.broken) return -5;
  let id;
  if (__net_udps.has(fd)) id = __net_udps.get(fd);
  else if (__net_synth.has(fd)) id = __net_synth.get(fd);
  else return -5;
  const resp = __net_cmd("dtlsaccept " + id + " "
    + __pty_b64(Buffer.from(ctx.cert, "latin1")) + " "
    + __pty_b64(Buffer.from(ctx.key, "latin1")));
  if (!resp) return -5;
  if (resp.startsWith("tlserr "))
    return parseInt(resp.split(" ")[1], 10);
  if (resp !== "ok") return -5;
  const h = __fs_next++;
  __dtls_sessions.set(h, { id: id, dead: false });
  __store(out, "u64", h);
  return 0;
}
function __dtls_read(h, buf, cap, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const sess = __dtls_sessions.get(Math.trunc(h));
  if (!sess) return -22;
  buf = Math.trunc(buf);
  if (buf === 0) return -22;
  cap = Math.trunc(cap);
  if (cap < 0) return -22;
  if (cap === 0 || sess.dead) return -5;
  const resp = __net_cmd("dtlsread " + sess.id + " " + cap);
  if (!resp || !resp.startsWith("ok ")) {
    sess.dead = true;
    return -5;
  }
  const data = Buffer.from(resp.split(" ")[2] || "", "base64");
  try { __mem.set(data, buf); }
  catch (e) { sess.dead = true; return -5; }
  __store(out, "u64", data.length);
  return 0;
}
function __dtls_write(h, buf, len, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const sess = __dtls_sessions.get(Math.trunc(h));
  if (!sess) return -22;
  buf = Math.trunc(buf);
  if (buf === 0) return -22;
  len = Math.trunc(len);
  if (len < 0) return -22;
  if (len === 0) return -5;
  let data;
  try { data = __bytes(buf, len); }
  catch (e) { return -22; }
  if (sess.dead) return -5;
  const resp = __net_cmd("dtlswrite " + sess.id + " " + __pty_b64(data));
  if (!resp || !resp.startsWith("ok ")) {
    sess.dead = true;
    return -5;
  }
  __store(out, "u64", parseInt(resp.split(" ")[1], 10));
  return 0;
}
function __dtls_close(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  const sess = __dtls_sessions.get(h);
  if (!sess) return -22;
  __dtls_sessions.delete(h);
  __net_cmd("dtlsclose " + sess.id);
  return 0;
}
function __dtls_status_json(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const h = __fs_next++;
  __dtls_probe.set(h, __encoder.encode(
    "{\"module\":\"dtls\",\"backend\":\"native-ocaml\","
    + "\"supported\":true,\"protocolMachine\":true}"));
  __store(out, "u64", h);
  return 0;
}
function __dtls_buffer_data(h) {
  const bytes = __dtls_probe.get(Math.trunc(h));
  return bytes === undefined ? 0 : __intern(bytes);
}
function __dtls_buffer_len(h) {
  const bytes = __dtls_probe.get(Math.trunc(h));
  return bytes === undefined ? 0 : bytes.length;
}
function __dtls_buffer_free(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  if (!__dtls_probe.has(h)) return -22;
  __dtls_probe.delete(h);
  return 0;
}
/* QUIC/HTTP3 probe surface (sa_std_quic_* 17 names,
   sa_std_http3_* 11 names), mirroring the interpreter:
   no protocol stack is linked, matching sci without
   ngtcp2/nghttp3, so supported stores 0, constructors
   (endpoint_create, client_connect, session_create)
   zero the out slot and report -1 (UNSUPPORTED), a
   null out slot reports -22, destroy/close of handle
   0 succeed and of any nonzero handle report -22 (no
   valid handle can ever be created), server_listen
   validates endpoint/port (-22) before -1, conn_poll
   and session_bind split 0 (-22) from nonzero (-1),
   stream_open/submit_request/server_next_request
   store -1 in the out slot, stream_read zeroes
   out_read and out_fin (when non-null) and reports
   -11 for a nonzero quic conn, -22 otherwise,
   server_accept/stream_write/response_status zero
   their out slot and report -22, server_poll/
   conn_handshake_completed/request_field/
   submit_response report -22 without touching any
   out slot.  capabilities_json/constants_json and
   http3 constants_json hand out probe buffers from
   the shared 1000000 counter in the "quic" family
   (buffer_data/len/free family-scoped, free of 0
   succeeding, unknown -22); none of the surface
   touches sa_std_last_error. */
const __quic_probe = new Map();
function __quic_supported(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u32", 0);
  return 0;
}
function __quic_create(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  return -1;
}
function __quic_destroy(h) {
  return Math.trunc(h) === 0 ? 0 : -22;
}
function __quic_server_accept(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  return -22;
}
function __quic_server_listen(ep, port) {
  ep = Math.trunc(ep);
  port = Math.trunc(port);
  if (ep === 0 || port === 0 || port < 0 || port > 65535)
    return -22;
  return -1;
}
function __quic_conn_poll(conn) {
  return Math.trunc(conn) === 0 ? -22 : -1;
}
function __quic_stream_open(conn, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "i64", -1);
  return Math.trunc(conn) === 0 ? -22 : -1;
}
function __quic_stream_write(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  return -22;
}
function __quic_stream_read(conn, outRead, outFin, isQuic) {
  outRead = Math.trunc(outRead);
  if (outRead === 0) return -22;
  __store(outRead, "u64", 0);
  outFin = Math.trunc(outFin);
  if (outFin !== 0) __store(outFin, "u32", 0);
  if (Math.trunc(conn) === 0) return -22;
  return isQuic ? -11 : -22;
}
function __http3_session_bind(sess, conn) {
  if (Math.trunc(sess) === 0 || Math.trunc(conn) === 0)
    return -22;
  return -1;
}
function __http3_submit(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "i64", -1);
  return -22;
}
function __http3_response_status(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u32", 0);
  return -22;
}
function __quic_json(out, text) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const h = __fs_next++;
  __quic_probe.set(h, __encoder.encode(text));
  __store(out, "u64", h);
  return 0;
}
function __quic_buffer_data(h) {
  const bytes = __quic_probe.get(Math.trunc(h));
  return bytes === undefined ? 0 : __intern(bytes);
}
function __quic_buffer_len(h) {
  const bytes = __quic_probe.get(Math.trunc(h));
  return bytes === undefined ? 0 : bytes.length;
}
function __quic_buffer_free(h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  if (!__quic_probe.has(h)) return -22;
  __quic_probe.delete(h);
  return 0;
}
/* HTTP2/WS_CLIENT probe surface (sa_std_http2_* 9
   names, sa_std_ws_client_* 4 names), mirroring the
   interpreter: http2 supported stores 1 (null out
   -22), status/constants/get_default_settings/
   sensitive_headers and ws_client status hand out
   json probe buffers from the shared 1000000 counter
   in their own families (buffer_data/len/free
   family-scoped, free of 0 succeeding, unknown
   -22), nghttp2_version_json zeroes the out slot
   and reports -22 without allocating a handle;
   none of the surface touches sa_std_last_error.
   The real http2 client/server-handshake and
   ws_client connect/send/recv names are not part of
   this probe unit. */
const __http2_probe = new Map();
const __ws_client_probe = new Map();
function __http2_supported(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u32", 1);
  return 0;
}
function __h2ws_json(map, out, text) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  const h = __fs_next++;
  map.set(h, __encoder.encode(text));
  __store(out, "u64", h);
  return 0;
}
function __http2_version_json(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  return -22;
}
function __h2ws_buffer_data(map, h) {
  const bytes = map.get(Math.trunc(h));
  return bytes === undefined ? 0 : __intern(bytes);
}
function __h2ws_buffer_len(map, h) {
  const bytes = map.get(Math.trunc(h));
  return bytes === undefined ? 0 : bytes.length;
}
function __h2ws_buffer_free(map, h) {
  h = Math.trunc(h);
  if (h === 0) return 0;
  if (!map.has(h)) return -22;
  map.delete(h);
  return 0;
}
/* Net tcp step3: the rest of sa_std_net_tcp_* (connect
   timeout forms, peek, vectored read/write, send_file,
   try_clone, from_raw_fd, set_nonblocking and every
   option getter/setter plus take_error), mirroring the
   interpreter.  The options are its bookkeeping table
   keyed by the bare handle: setters always return 0 and
   remember the value even for unknown handles, getters
   store the remembered value or 0 and always return 0,
   the stream/listener spellings share keys, and entries
   survive close; listener take_error alone checks the
   listener table (unknown 2, slot untouched) while
   stream take_error always stores 0.  connect_timeout
   zeroes the out slot before the port > 65535 (1) and
   timeout 0 (1) checks, an unresolvable host is 6, an
   unknown address handle 2, and every connect failure
   (refused or timed out, negative timeout polling
   once) is flattened to 3; a successful stream is left
   blocking.  peek with a negative cap is 6 with the
   out slot untouched, cap 0 stores 0, a null buffer
   drops the peeked bytes and a null out is 6 after the
   peek.  Vectored count 0 stores 0 and returns 1 even
   for unknown handles (a null out there throws),
   negative counts store 0 and return 0, reads are one
   transfer per iovec stopping at the first short read,
   writes write_all per iovec, a null iovec buffer
   drops read data but fails a write with 6 after the
   earlier iovecs went out.  send_file with a null
   out_sent is 1 before anything, unknown stream/file
   is 2 after zeroing out_sent and storing the offset,
   the copy runs in chunks from the file offset
   without moving the file position, EOF ends it
   short, a negative offset is 1 and a nonpositive
   count succeeds sending 0.  from_raw_fd wraps
   unchecked (negative 2): a real node fd is read and
   written directly, its logical position linked to
   any fs entry for the same fd, peek/address queries
   on it are 6 and accept on it is 2 for a bad fd and
   6 otherwise; a supervisor socket's raw form is a
   synthetic fd number from 1048576, handed out by
   sa_std_fd_as_raw/into_raw and rewrapped by
   from_raw_fd (and the fd/fs from_raw forms) onto the
   same socket, with sa_std_fd_dup/dup_raw duplicating
   it into a supervisor-backed fs handle.
   set_nonblocking is real (a nonblocking accept/read
   with nothing ready is 6, try_clone shares the flag)
   and try_clone duplicates the socket; none of the
   family touches sa_std_last_error.  Without python3
   connect_timeout reports 3 and supervisor-socket
   operations 6 where the interpreter would succeed. */
const __net_opts = new Map();
const __net_synth = new Map();
const __net_synth_by_id = new Map();
let __net_synth_next = 1048576;
function __net_synth_fd(id) {
  let fd = __net_synth_by_id.get(id);
  if (fd === undefined) {
    fd = __net_synth_next++;
    __net_synth.set(fd, id);
    __net_synth_by_id.set(id, fd);
  }
  return fd;
}
function __net_opt_set(h, key, v) {
  h = Math.trunc(h);
  let m = __net_opts.get(h);
  if (!m) { m = new Map(); __net_opts.set(h, m); }
  m.set(key, Math.trunc(v));
  return 0;
}
function __net_opt_get(h, key, out) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  const m = __net_opts.get(Math.trunc(h));
  __store(out, "u64", m && m.has(key) ? m.get(key) : 0);
  return 0;
}
function __net_listener_take_error(lh, out) {
  if (!__net_listeners.has(Math.trunc(lh))) return 2;
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  return 0;
}
function __net_stream_take_error(sh, out) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  return 0;
}
function __net_entry_close(entry) {
  if (typeof entry === "number") { __net_cmd("close " + entry); return; }
  __fd_pos.delete(entry.raw);
  const fs = __node_fs();
  if (fs) { try { fs.closeSync(entry.raw); } catch (e) {} }
}
function __net_entry_read(entry, cap) {
  if (typeof entry === "number") {
    const resp = __net_cmd("read " + entry + " " + cap);
    if (!resp || !resp.startsWith("ok ")) return null;
    return Buffer.from(resp.split(" ")[2] || "", "base64");
  }
  const fs = __node_fs();
  if (!fs) return null;
  try {
    const buf = Buffer.alloc(cap);
    const n = fs.readSync(entry.raw, buf, 0, cap,
                          entry.isFile ? entry.posRef.pos : null);
    if (entry.isFile && n > 0) entry.posRef.pos += n;
    return buf.subarray(0, n);
  } catch (e) { return null; }
}
function __net_entry_write(entry, data) {
  if (typeof entry === "number") {
    const resp = __net_cmd("write " + entry + " " + __pty_b64(data));
    if (!resp || !resp.startsWith("ok ")) return null;
    return parseInt(resp.split(" ")[1], 10);
  }
  const fs = __node_fs();
  if (!fs) return null;
  try {
    const n = fs.writeSync(entry.raw, data, 0, data.length,
                           entry.isFile && !entry.append
                             ? entry.posRef.pos : null);
    if (entry.isFile && n > 0) entry.posRef.pos += n;
    return n;
  } catch (e) { return null; }
}
function __net_entry_write_all(entry, data) {
  let sent = 0;
  while (sent < data.length) {
    const n = __net_entry_write(entry, data.subarray(sent));
    if (n === null || n <= 0) return null;
    sent += n;
  }
  return sent;
}
function __net_connect_timeout_na(na, timeoutNs, out) {
  const wire = __net_na_wire(na);
  if (wire === null) return 3;
  const resp = __net_cmd("connect_timeout " + wire + " "
                         + Math.trunc(timeoutNs));
  if (!resp || !resp.startsWith("ok ")) return 3;
  const h = __fs_next++;
  __net_streams.set(h, parseInt(resp.split(" ")[1], 10));
  __store(out, "u64", h);
  return 0;
}
function __net_tcp_connect_timeout(hostPtr, hostLen, port, timeoutNs, out) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  port = Math.trunc(port);
  if (port > 65535) return 1;
  if (Math.trunc(timeoutNs) === 0) return 1;
  hostPtr = Math.trunc(hostPtr);
  hostLen = Math.trunc(hostLen);
  let hostBytes;
  if (hostLen <= 0) hostBytes = new Uint8Array(0);
  else {
    if (hostPtr === 0) return 6;
    try { hostBytes = __bytes(hostPtr, hostLen); }
    catch (e) { return 6; }
  }
  const na = __net_resolve(hostBytes, port);
  if (!na) return 6;
  return __net_connect_timeout_na(na, timeoutNs, out);
}
function __net_tcp_connect_timeout_addr(ah, timeoutNs, out) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  if (Math.trunc(timeoutNs) === 0) return 1;
  const na = __net_addrs.get(Math.trunc(ah));
  if (!na) return 2;
  return __net_connect_timeout_na(na, timeoutNs, out);
}
function __net_tcp_peek(sh, buf, cap, out) {
  const entry = __net_streams.get(Math.trunc(sh));
  if (entry === undefined) return 2;
  cap = Math.trunc(cap);
  out = Math.trunc(out);
  if (cap < 0) return 6;
  if (cap === 0) {
    if (out === 0) return 6;
    __store(out, "u64", 0);
    return 0;
  }
  if (typeof entry !== "number") return 6;
  const resp = __net_cmd("peek " + entry + " " + cap);
  if (!resp || !resp.startsWith("ok ")) return 6;
  const parts = resp.split(" ");
  const data = Buffer.from(parts[2] || "", "base64");
  buf = Math.trunc(buf);
  if (buf !== 0 && data.length > 0) {
    try { __mem.set(data, buf); } catch (e) { return 6; }
  }
  if (out === 0) return 6;
  __store(out, "u64", parseInt(parts[1], 10));
  return 0;
}
function __net_tcp_read_vectored(sh, iovs, count, out) {
  count = Math.trunc(count);
  out = Math.trunc(out);
  if (count === 0) {
    if (out === 0) throw new Error("sa-js: store to non-pointer");
    __store(out, "u64", 0);
    return 1;
  }
  const entry = __net_streams.get(Math.trunc(sh));
  if (entry === undefined) return 2;
  if (count < 0) {
    if (out === 0) return 6;
    __store(out, "u64", 0);
    return 0;
  }
  iovs = Math.trunc(iovs);
  if (iovs === 0) return 6;
  let total = 0;
  for (let i = 0; i < count; i++) {
    let buf, blen;
    try {
      buf = Math.trunc(__load(iovs + i * 16, "ptr"));
      blen = Math.trunc(__load(iovs + i * 16 + 8, "i64"));
    } catch (e) { return 6; }
    if (blen <= 0) continue;
    const data = __net_entry_read(entry, blen);
    if (data === null) return 6;
    if (buf !== 0 && data.length > 0) {
      try { __mem.set(data, buf); } catch (e) { return 6; }
    }
    total += data.length;
    if (data.length < blen) break;
  }
  if (out === 0) return 6;
  __store(out, "u64", total);
  return 0;
}
function __net_tcp_write_vectored(sh, iovs, count, out) {
  count = Math.trunc(count);
  out = Math.trunc(out);
  if (count === 0) {
    if (out === 0) throw new Error("sa-js: store to non-pointer");
    __store(out, "u64", 0);
    return 1;
  }
  const entry = __net_streams.get(Math.trunc(sh));
  if (entry === undefined) return 2;
  if (count < 0) {
    if (out === 0) return 6;
    __store(out, "u64", 0);
    return 0;
  }
  iovs = Math.trunc(iovs);
  if (iovs === 0) return 6;
  let total = 0;
  for (let i = 0; i < count; i++) {
    let buf, blen;
    try {
      buf = Math.trunc(__load(iovs + i * 16, "ptr"));
      blen = Math.trunc(__load(iovs + i * 16 + 8, "i64"));
    } catch (e) { return 6; }
    if (blen <= 0) continue;
    if (buf === 0) return 6;
    let data;
    try { data = __bytes(buf, blen); } catch (e) { return 6; }
    const n = __net_entry_write_all(entry, data);
    if (n === null) return 6;
    total += n;
  }
  if (out === 0) return 6;
  __store(out, "u64", total);
  return 0;
}
function __net_tcp_try_clone(table, h, out) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  const entry = table.get(Math.trunc(h));
  if (entry === undefined) return 2;
  let entry2;
  if (typeof entry === "number") {
    const resp = __net_cmd("dup " + entry);
    if (!resp || !resp.startsWith("ok ")) return 6;
    entry2 = parseInt(resp.split(" ")[1], 10);
  } else {
    const fd2 = __dup_fd(entry.raw);
    if (fd2 < 0) return 6;
    entry2 = { raw: fd2, posRef: entry.posRef,
               isFile: entry.isFile, append: entry.append };
  }
  const h2 = __fs_next++;
  table.set(h2, entry2);
  __store(out, "u64", h2);
  return 0;
}
function __net_raw_entry(fdnum) {
  const fs = __node_fs();
  let isFile = false;
  let append = false;
  if (fs) {
    try { isFile = fs.fstatSync(fdnum).isFile(); } catch (e) {}
  }
  const info = __fdinfo(fdnum);
  if (info) append = (info.flags & 1024) !== 0;
  const src = __entry_for_fd(fdnum);
  let posRef;
  if (src && src.netId === undefined && !src.proc) {
    posRef = {};
    Object.defineProperty(posRef, "pos", {
      get: function () { return src.pos; },
      set: function (v) { src.pos = v; },
      enumerable: true, configurable: true });
  } else {
    const held = __fd_pos.get(fdnum);
    posRef = { pos: held ? held.pos : info ? info.pos : 0 };
  }
  return { raw: fdnum, posRef: posRef, isFile: isFile, append: append };
}
function __net_tcp_from_raw_fd(table, fdnum, out) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  fdnum = Math.trunc(fdnum);
  if (fdnum < 0) return 2;
  const entry = __net_synth.has(fdnum)
    ? __net_synth.get(fdnum) : __net_raw_entry(fdnum);
  const h = __fs_next++;
  table.set(h, entry);
  __store(out, "u64", h);
  return 0;
}
function __set_nonblock_fd(fd, enabled) {
  const cp = __node_cp();
  if (!cp || !cp.spawnSync) return false;
  const script = "import fcntl,os\n"
    + "fl=fcntl.fcntl(3,fcntl.F_GETFL)\n"
    + (enabled
       ? "fcntl.fcntl(3,fcntl.F_SETFL,fl|os.O_NONBLOCK)\n"
       : "fcntl.fcntl(3,fcntl.F_SETFL,fl&~os.O_NONBLOCK)\n");
  try {
    const r = cp.spawnSync("python3", ["-c", script],
      { stdio: ["ignore", "ignore", "ignore", fd] });
    return !r.error && r.status === 0;
  } catch (e) { return false; }
}
function __net_set_nonblocking(table, h, enabled) {
  const entry = table.get(Math.trunc(h));
  if (entry === undefined) return 2;
  const en = Math.trunc(enabled) !== 0;
  if (typeof entry === "number") {
    const resp = __net_cmd("nonblock " + entry + " " + (en ? 1 : 0));
    return resp && resp.startsWith("ok") ? 0 : 6;
  }
  return __set_nonblock_fd(entry.raw, en) ? 0 : 6;
}
function __net_tcp_send_file(sh, fh, offset, count, outSent, outOffset) {
  outSent = Math.trunc(outSent);
  if (outSent === 0) return 1;
  __store(outSent, "u64", 0);
  offset = Math.trunc(offset);
  count = Math.trunc(count);
  outOffset = Math.trunc(outOffset);
  if (outOffset !== 0) __store(outOffset, "u64", offset);
  const entry = __net_streams.get(Math.trunc(sh));
  const e = __fs_files.get(Math.trunc(fh));
  if (entry === undefined || !e) return 2;
  let sent = 0;
  const finish = function (code) {
    __store(outSent, "u64", sent);
    if (outOffset !== 0) __store(outOffset, "u64", offset + sent);
    return code;
  };
  if (e.proc || e.netId !== undefined) return finish(6);
  if (offset < 0) return finish(1);
  const fs = __node_fs();
  if (!fs) return finish(6);
  while (sent < count) {
    const want = Math.min(8192, count - sent);
    const buf = Buffer.alloc(want);
    let n;
    try { n = fs.readSync(e.fd, buf, 0, want, offset + sent); }
    catch (err) { return finish(__fs_err(err)); }
    if (n === 0) break;
    const w = __net_entry_write_all(entry, buf.subarray(0, n));
    if (w === null) return finish(6);
    sent += n;
  }
  return finish(0);
}

/* Net udp step4: the rest of sa_std_net_udp_* (peek/
   peek_from, send/send_to/recv_from vectored, recv_msg,
   recv_multi, try_clone, from_raw_fd, set_nonblocking,
   take_error, join/leave multicast, and every option
   getter/setter), mirroring the interpreter.  Options
   are the same bookkeeping table as tcp, keyed by the
   bare handle (setters always 0 even for unknown
   handles, getters store the remembered value or 0,
   ttl sharing the tcp key, entries surviving close);
   multicast_if_v4 packs four address bytes little-
   endian (a null set pointer is 6, a null get pointer
   drops the bytes), multicast_if_v6 stores a u32, and
   join/leave multicast always return 0 ignoring every
   argument.  take_error checks the udp table (unknown
   2, slot untouched).  peek cap 0 stores 0 at once
   without waiting or consuming while peek_from cap 0
   waits and allocates the peer address; a negative
   cap is 6 with slots untouched, a null buffer drops
   the peeked bytes, a null out is 6 after the peek
   (peek_from then allocating no address) and a null
   address out is 6 after allocating it.  Vectored
   count 0 stores 0 and returns 1 even for unknown
   handles (a null out there throws); negative counts
   store 0 and return 0 (send_to still resolving the
   host first, a bad host 6); send_vectored is one
   write per iovec so zero/negative iovec lengths send
   no datagram, send_to_vectored one sendto per iovec
   so a zero length sends an empty datagram and a
   negative length is 6 after the earlier ones,
   recv_from_vectored one recvfrom per iovec stopping
   at the first short datagram, a zero length
   consuming a datagram and a negative length 6 after
   the earlier ones; a null iovec buffer drops read
   data and fails a send with 6 after the earlier
   iovecs.  recv_msg with a null out_len is 1 before
   anything, else the out_len and the nonzero
   control/flags slots are zeroed before the handle
   check (unknown 2), it peeks the whole datagram
   first (so a negative cap is 6 only after a datagram
   arrives, unconsumed), cap 0 consumes nothing, the
   flags slot gets 8 when the datagram was truncated,
   and the peer then local address handles allocate in
   that order only for nonzero outs.  recv_multi with
   a null out_count is 1, else it is zeroed before the
   null-lens / max_msgs outside 1..64 / slot <= 0 /
   buf_cap < slot*max_msgs checks (all 1) and the
   unknown check (2); the first datagram blocks, later
   ones only while ready, each truncated to slot,
   lens and (for a nonzero addrs) peer handles stored
   per message, a null buffer reporting 6 after
   consuming a nonempty datagram (the interpreter's
   ptr_add on null raises) with that message's lens
   and address unstored and out_count still 0.
   from_raw_fd wraps unchecked (negative 2) like tcp:
   a supervisor socket's synthetic fd rewraps the same
   socket, a real file fd reads through recv and
   writes through send_vectored with its position
   shared with the fs handle and its clone, and every
   other operation on a raw entry is 6; try_clone
   duplicates the socket (sharing the nonblocking
   flag) or the raw fd, set_nonblocking is real.
   None of the family touches sa_std_last_error.
   Without python3 supervisor-socket operations are 6
   where the interpreter would succeed. */
function __net_opt_get_u32(h, key, out) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  const m = __net_opts.get(Math.trunc(h));
  __store(out, "u32", m && m.has(key) ? m.get(key) : 0);
  return 0;
}
function __net_udp_take_error(sh, out) {
  if (!__net_udps.has(Math.trunc(sh))) return 2;
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  return 0;
}
function __net_udp_peek(sh, buf, cap, out, from, addrOut) {
  const entry = __net_udps.get(Math.trunc(sh));
  if (entry === undefined) return 2;
  cap = Math.trunc(cap);
  out = Math.trunc(out);
  if (typeof entry !== "number") return 6;
  if (cap < 0) return 6;
  /* cap 0 still waits for a datagram (Linux recv with
     MSG_PEEK); python's recv(0) short-circuits, so go
     through recvfrom and drop the peer */
  const resp = __net_cmd((from || cap === 0 ? "upeekfrom " : "peek ")
                         + entry + " " + cap);
  if (!resp || !resp.startsWith("ok ")) return 6;
  const parts = resp.split(" ");
  if (!__net_udp_recv_copy(parts, buf)) return 6;
  if (out === 0) return 6;
  __store(out, "u64", parseInt(parts[1], 10));
  if (from) {
    const na = __net_na_from(parseInt(parts[3], 10), parts[4],
                             parseInt(parts[5], 10));
    const ah = __net_alloc_addr(na);
    addrOut = Math.trunc(addrOut);
    if (addrOut === 0) return 6;
    __store(addrOut, "u64", ah);
  }
  return 0;
}
function __net_iovec(iovs, i) {
  try {
    return [Math.trunc(__load(iovs + i * 16, "ptr")),
            Math.trunc(__load(iovs + i * 16 + 8, "i64"))];
  } catch (e) { return null; }
}
function __net_udp_send_vectored(sh, iovs, count, out) {
  count = Math.trunc(count);
  out = Math.trunc(out);
  if (count === 0) {
    if (out === 0) throw new Error("sa-js: store to non-pointer");
    __store(out, "u64", 0);
    return 1;
  }
  const entry = __net_udps.get(Math.trunc(sh));
  if (entry === undefined) return 2;
  if (count < 0) {
    if (out === 0) return 6;
    __store(out, "u64", 0);
    return 0;
  }
  iovs = Math.trunc(iovs);
  if (iovs === 0) return 6;
  let total = 0;
  for (let i = 0; i < count; i++) {
    const iov = __net_iovec(iovs, i);
    if (iov === null) return 6;
    if (iov[1] <= 0) continue;
    if (iov[0] === 0) return 6;
    let data;
    try { data = __bytes(iov[0], iov[1]); } catch (e) { return 6; }
    const n = __net_entry_write_all(entry, data);
    if (n === null) return 6;
    total += n;
  }
  if (out === 0) return 6;
  __store(out, "u64", total);
  return 0;
}
function __net_udp_send_to_vectored(sh, iovs, count, hostPtr,
                                    hostLen, port, out) {
  count = Math.trunc(count);
  out = Math.trunc(out);
  if (count === 0) {
    if (out === 0) throw new Error("sa-js: store to non-pointer");
    __store(out, "u64", 0);
    return 1;
  }
  const entry = __net_udps.get(Math.trunc(sh));
  if (entry === undefined) return 2;
  const na = __net_udp_resolve(hostPtr, hostLen, Math.trunc(port));
  if (!na) return 6;
  if (count < 0) {
    if (out === 0) return 6;
    __store(out, "u64", 0);
    return 0;
  }
  if (typeof entry !== "number") return 6;
  const wire = __net_na_wire(na);
  if (wire === null) return 6;
  iovs = Math.trunc(iovs);
  if (iovs === 0) return 6;
  let total = 0;
  for (let i = 0; i < count; i++) {
    const iov = __net_iovec(iovs, i);
    if (iov === null) return 6;
    if (iov[1] < 0) return 6;
    let data = new Uint8Array(0);
    if (iov[1] > 0) {
      if (iov[0] === 0) return 6;
      try { data = __bytes(iov[0], iov[1]); } catch (e) { return 6; }
    }
    const resp = __net_cmd("usendto " + entry + " " + wire + " "
                           + __pty_b64(data));
    if (!resp || !resp.startsWith("ok ")) return 6;
    total += parseInt(resp.split(" ")[1], 10);
  }
  if (out === 0) return 6;
  __store(out, "u64", total);
  return 0;
}
function __net_udp_recv_from_vectored(sh, iovs, count, out, addrOut) {
  count = Math.trunc(count);
  out = Math.trunc(out);
  if (count === 0) {
    if (out === 0) throw new Error("sa-js: store to non-pointer");
    __store(out, "u64", 0);
    return 1;
  }
  const entry = __net_udps.get(Math.trunc(sh));
  if (entry === undefined) return 2;
  if (count < 0) {
    if (out === 0) return 6;
    __store(out, "u64", 0);
    return 0;
  }
  if (typeof entry !== "number") return 6;
  iovs = Math.trunc(iovs);
  if (iovs === 0) return 6;
  let total = 0;
  let peer = null;
  for (let i = 0; i < count; i++) {
    const iov = __net_iovec(iovs, i);
    if (iov === null) return 6;
    if (iov[1] < 0) return 6;
    const resp = __net_cmd("urecvfrom " + entry + " " + iov[1]);
    if (!resp || !resp.startsWith("ok ")) return 6;
    const parts = resp.split(" ");
    if (!__net_udp_recv_copy(parts, iov[0])) return 6;
    peer = parts;
    const n = parseInt(parts[1], 10);
    total += n;
    if (n < iov[1]) break;
  }
  if (out === 0) return 6;
  __store(out, "u64", total);
  const na = __net_na_from(parseInt(peer[3], 10), peer[4],
                           parseInt(peer[5], 10));
  const ah = __net_alloc_addr(na);
  addrOut = Math.trunc(addrOut);
  if (addrOut === 0) return 6;
  __store(addrOut, "u64", ah);
  return 0;
}
function __net_udp_recv_msg(sh, buf, cap, outLen, outPeer, outLocal,
                            arg6, arg7, arg8) {
  outLen = Math.trunc(outLen);
  if (outLen === 0) return 1;
  __store(outLen, "u64", 0);
  arg6 = Math.trunc(arg6);
  arg7 = Math.trunc(arg7);
  arg8 = Math.trunc(arg8);
  if (arg6 !== 0) __store(arg6, "u32", 0);
  if (arg7 !== 0) __store(arg7, "u64", 0);
  if (arg8 !== 0) __store(arg8, "u32", 0);
  const entry = __net_udps.get(Math.trunc(sh));
  if (entry === undefined) return 2;
  if (typeof entry !== "number") return 6;
  const resp = __net_cmd("upeekfrom " + entry + " 70000");
  if (!resp || !resp.startsWith("ok ")) return 6;
  const parts = resp.split(" ");
  const pn = parseInt(parts[1], 10);
  cap = Math.trunc(cap);
  if (cap < 0) return 6;
  const flags = pn > cap ? 8 : 0;
  let n = 0;
  if (cap > 0) {
    const resp2 = __net_cmd("urecvfrom " + entry + " " + cap);
    if (!resp2 || !resp2.startsWith("ok ")) return 6;
    const parts2 = resp2.split(" ");
    if (!__net_udp_recv_copy(parts2, buf)) return 6;
    n = parseInt(parts2[1], 10);
  }
  __store(outLen, "u64", n);
  outPeer = Math.trunc(outPeer);
  if (outPeer !== 0) {
    const na = __net_na_from(parseInt(parts[3], 10), parts[4],
                             parseInt(parts[5], 10));
    __store(outPeer, "u64", __net_alloc_addr(na));
  }
  outLocal = Math.trunc(outLocal);
  if (outLocal !== 0) {
    const resp3 = __net_cmd("addr " + entry + " 0");
    if (!resp3 || !resp3.startsWith("ok ")) return 6;
    const parts3 = resp3.split(" ");
    const na = __net_na_from(parseInt(parts3[1], 10), parts3[2],
                             parseInt(parts3[3], 10));
    __store(outLocal, "u64", __net_alloc_addr(na));
  }
  if (arg8 !== 0) __store(arg8, "u32", flags);
  return 0;
}
function __net_udp_recv_multi(sh, buf, bufCap, slot, maxMsgs,
                              outCount, lens, addrs) {
  outCount = Math.trunc(outCount);
  if (outCount === 0) return 1;
  __store(outCount, "u64", 0);
  lens = Math.trunc(lens);
  if (lens === 0) return 1;
  maxMsgs = Math.trunc(maxMsgs);
  slot = Math.trunc(slot);
  bufCap = Math.trunc(bufCap);
  if (maxMsgs <= 0 || maxMsgs > 64) return 1;
  if (slot <= 0) return 1;
  if (bufCap < slot * maxMsgs) return 1;
  const entry = __net_udps.get(Math.trunc(sh));
  if (entry === undefined) return 2;
  if (typeof entry !== "number") return 6;
  buf = Math.trunc(buf);
  addrs = Math.trunc(addrs);
  let count = 0;
  while (count < maxMsgs) {
    const resp = __net_cmd((count === 0 ? "urecvfrom " : "urecvfromnb ")
                           + entry + " " + slot);
    if (!resp || !resp.startsWith("ok ")) {
      if (count > 0 && resp === "err 11") break;
      return 6;
    }
    const parts = resp.split(" ");
    const data = Buffer.from(parts[2] || "", "base64");
    if (data.length > 0) {
      if (buf === 0) return 6;
      try { __mem.set(data, buf + count * slot); }
      catch (e) { return 6; }
    }
    const n = parseInt(parts[1], 10);
    __store(lens + count * 8, "u64", n);
    if (addrs !== 0) {
      const na = __net_na_from(parseInt(parts[3], 10), parts[4],
                               parseInt(parts[5], 10));
      __store(addrs + count * 8, "u64", __net_alloc_addr(na));
    }
    count++;
  }
  __store(outCount, "u64", count);
  return 0;
}
function __net_udp_set_mif4(sh, ptr) {
  ptr = Math.trunc(ptr);
  if (ptr === 0) return 6;
  let bytes;
  try { bytes = __bytes(ptr, 4); } catch (e) { return 6; }
  const packed = bytes[0] + bytes[1] * 256 + bytes[2] * 65536
    + bytes[3] * 16777216;
  return __net_opt_set(sh, "mif4", packed);
}
function __net_udp_mif4(sh, ptr) {
  const m = __net_opts.get(Math.trunc(sh));
  const v = m && m.has("mif4") ? m.get("mif4") : 0;
  ptr = Math.trunc(ptr);
  if (ptr !== 0) {
    try {
      __mem.set([v & 255, (v >> 8) & 255, (v >> 16) & 255,
                 Math.floor(v / 16777216) & 255], ptr);
    } catch (e) {}
  }
  return 0;
}

/* Net unix stream/datagram (the rest of
   sa_std_net_unix_*: listen/accept/accept_addr/connect/
   pair and the _addr forms, listener/stream local/peer
   address, try_clone, from_raw_fd, set_passcred/
   passcred, set_mark, peer_cred, and the datagram
   unbound/bind/bind_addr/pair/connect/connect_addr/
   try_clone/from_raw_fd/local/peer address/passcred/
   mark/shutdown/send_to/send_to_addr/recv_from/
   peek_from/peer_cred forms), mirroring the
   interpreter: stream handles live in the tcp stream
   table, listeners in the listener table and datagrams
   in the udp table (so the tcp stream read/write and
   udp send/recv spellings and sa_std_close work on
   them, and the unix spellings work on tcp/udp
   handles), all from the shared 1000000 counter, out
   slots zeroed before the path is read or the handle
   looked up (null out throws), unknown handles and
   unknown address handles 2, a null path pointer with
   positive length 6 and a negative length reading as
   the empty path (autobind on listen/bind, EINVAL on
   connect), sockaddr bytes whose first NUL is not at
   offset 0 reporting ENOENT (3, or 6 in the flattened
   send_to family) exactly as the interpreter's
   full-length sockaddr does, abstract names carrying
   the leading NUL in the sockaddr and coming back
   from local/peer/recv_from as kind 1 pathname bytes
   including that NUL (net_unix_of_sockaddr has no
   abstract case), unnamed peers kind 0, errno through
   fs_err_code for listen/connect/bind/datagram
   connect/accept and flattened to 6 for address
   queries, shutdown, send_to and recv_from, datagram
   send_to reading the path before the payload, a
   negative send length 6, a zero length sending an
   empty datagram, recv_from cap 0 consuming and
   peek_from cap 0 waiting, a negative cap 6 with
   slots untouched, a null receive buffer dropping
   the data but storing count and peer, a null out 6
   after the transfer with no address allocated and a
   null address out 6 after allocating it, passcred
   and mark the shared bookkeeping options (setters
   always 0 even for unknown handles), peer_cred
   storing the process's own pid/uid/gid whatever the
   handle, try_clone/from_raw_fd sharing the tcp
   forms (synthetic supervisor fds roundtrip, a real
   node fd's address queries 6, accept on a bad raw
   fd 2), cross-family address queries flattening an
   inet peer to unnamed here and a unix peer to
   0.0.0.0:0 in the tcp/udp forms, none of the family
   touching sa_std_last_error.  Sockets live in the
   same python3 supervisor as tcp/udp; without
   python3 the creating calls report 6 where the
   interpreter would succeed. */
function __net_unix_sa_path(ptr, len) {
  ptr = Math.trunc(ptr);
  len = Math.trunc(len);
  if (ptr === 0 && len > 0) return null;
  try { return __bytes(ptr, len); } catch (e) { return null; }
}
function __net_unix_sa_bad(sa) {
  return sa.indexOf(0) > 0;
}
function __net_unix_addr_sa(ah) {
  const e = __net_unix_addrs.get(Math.trunc(ah));
  if (!e) return null;
  if (e.kind === 2) {
    const b = new Uint8Array(e.bytes.length + 1);
    b.set(e.bytes, 1);
    return b;
  }
  return e.bytes;
}
function __net_unix_alloc_sa(bytes) {
  const h = __fs_next++;
  __net_unix_addrs.set(h, { kind: bytes.length === 0 ? 0 : 1,
                            bytes: bytes });
  return h;
}
function __net_unix_zero_out(out) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", 0);
  return out;
}
function __net_unix_open(cmd, table, sa, out) {
  if (__net_unix_sa_bad(sa)) return 3;
  const resp = __net_cmd(cmd + " " + __pty_b64(sa));
  if (!resp || !resp.startsWith("ok ")) return __net_err_resp(resp);
  const h = __fs_next++;
  table.set(h, parseInt(resp.split(" ")[1], 10));
  __store(out, "u64", h);
  return 0;
}
function __net_unix_listen(ptr, len, out) {
  out = __net_unix_zero_out(out);
  const sa = __net_unix_sa_path(ptr, len);
  if (sa === null) return 6;
  return __net_unix_open("xlisten", __net_listeners, sa, out);
}
function __net_unix_connect(ptr, len, out) {
  out = __net_unix_zero_out(out);
  const sa = __net_unix_sa_path(ptr, len);
  if (sa === null) return 6;
  return __net_unix_open("xconnect", __net_streams, sa, out);
}
function __net_unix_listen_addr(ah, out) {
  out = __net_unix_zero_out(out);
  const sa = __net_unix_addr_sa(ah);
  if (sa === null) return 2;
  return __net_unix_open("xlisten", __net_listeners, sa, out);
}
function __net_unix_connect_addr(ah, out) {
  out = __net_unix_zero_out(out);
  const sa = __net_unix_addr_sa(ah);
  if (sa === null) return 2;
  return __net_unix_open("xconnect", __net_streams, sa, out);
}
function __net_unix_accept(lh, out, addrOut) {
  out = __net_unix_zero_out(out);
  if (addrOut >= 0) addrOut = __net_unix_zero_out(addrOut);
  const id = __net_listeners.get(Math.trunc(lh));
  if (id === undefined) return 2;
  if (typeof id !== "number") {
    const fs = __node_fs();
    if (fs) {
      try { fs.fstatSync(id.raw); }
      catch (e) { return e && e.code === "EBADF" ? 2 : 6; }
    }
    return 6;
  }
  const resp = __net_cmd("xaccept " + id);
  if (!resp || !resp.startsWith("ok ")) return __net_err_resp(resp);
  const parts = resp.split(" ");
  const h = __fs_next++;
  __net_streams.set(h, parseInt(parts[1], 10));
  __store(out, "u64", h);
  if (addrOut >= 0) {
    const peer = Buffer.from(parts[2] || "", "base64");
    __store(addrOut, "u64", __net_unix_alloc_sa(peer));
  }
  return 0;
}
function __net_unix_pair(table, type, out1, out2) {
  out1 = __net_unix_zero_out(out1);
  out2 = __net_unix_zero_out(out2);
  const resp = __net_cmd("xpair " + type);
  if (!resp || !resp.startsWith("ok ")) return 6;
  const parts = resp.split(" ");
  const h1 = __fs_next++;
  table.set(h1, parseInt(parts[1], 10));
  const h2 = __fs_next++;
  table.set(h2, parseInt(parts[2], 10));
  __store(out1, "u64", h1);
  __store(out2, "u64", h2);
  return 0;
}
function __net_unix_addr(table, h, out, which) {
  out = __net_unix_zero_out(out);
  const id = table.get(Math.trunc(h));
  if (id === undefined) return 2;
  if (typeof id !== "number") return 6;
  const resp = __net_cmd("xaddr " + id + " " + which);
  if (!resp || !resp.startsWith("ok")) return 6;
  const peer = Buffer.from(resp.split(" ")[1] || "", "base64");
  __store(out, "u64", __net_unix_alloc_sa(peer));
  return 0;
}
function __net_unix_peer_cred(h, pidOut, uidOut, gidOut) {
  pidOut = Math.trunc(pidOut);
  if (pidOut === 0) throw new Error("sa-js: store to non-pointer");
  __store(pidOut, "u64",
          typeof process !== "undefined" ? process.pid : 0);
  uidOut = Math.trunc(uidOut);
  if (uidOut === 0) throw new Error("sa-js: store to non-pointer");
  __store(uidOut, "u64",
          typeof process !== "undefined" && process.getuid
            ? process.getuid() : 0);
  gidOut = Math.trunc(gidOut);
  if (gidOut === 0) throw new Error("sa-js: store to non-pointer");
  __store(gidOut, "u64",
          typeof process !== "undefined" && process.getgid
            ? process.getgid() : 0);
  return 0;
}
function __net_unix_dgram_unbound(out) {
  out = __net_unix_zero_out(out);
  const resp = __net_cmd("xdgram");
  if (!resp || !resp.startsWith("ok ")) return 6;
  const h = __fs_next++;
  __net_udps.set(h, parseInt(resp.split(" ")[1], 10));
  __store(out, "u64", h);
  return 0;
}
function __net_unix_dgram_bind(ptr, len, out) {
  out = __net_unix_zero_out(out);
  const sa = __net_unix_sa_path(ptr, len);
  if (sa === null) return 6;
  return __net_unix_open("xbind", __net_udps, sa, out);
}
function __net_unix_dgram_bind_addr(ah, out) {
  out = __net_unix_zero_out(out);
  const sa = __net_unix_addr_sa(ah);
  if (sa === null) return 2;
  return __net_unix_open("xbind", __net_udps, sa, out);
}
function __net_unix_dgram_connect_sa(id, sa) {
  if (__net_unix_sa_bad(sa)) return 3;
  if (typeof id !== "number") {
    const fs = __node_fs();
    if (fs) {
      try { fs.fstatSync(id.raw); }
      catch (e) { return e && e.code === "EBADF" ? 2 : 6; }
    }
    return 6;
  }
  const resp = __net_cmd("xdconnect " + id + " " + __pty_b64(sa));
  if (!resp || !resp.startsWith("ok")) return __net_err_resp(resp);
  return 0;
}
function __net_unix_dgram_connect(sh, ptr, len) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  const sa = __net_unix_sa_path(ptr, len);
  if (sa === null) return 6;
  return __net_unix_dgram_connect_sa(id, sa);
}
function __net_unix_dgram_connect_addr(sh, ah) {
  const id = __net_udps.get(Math.trunc(sh));
  const sa = __net_unix_addr_sa(ah);
  if (id === undefined || sa === null) return 2;
  return __net_unix_dgram_connect_sa(id, sa);
}
function __net_unix_dgram_shutdown(sh, how) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  if (typeof id !== "number") return 6;
  how = Math.trunc(how);
  const sd = how === 0 ? 0 : how === 1 ? 1 : 2;
  const resp = __net_cmd("xshutdown " + id + " " + sd);
  return resp && resp.startsWith("ok") ? 0 : 6;
}
function __net_unix_dgram_send_sa(id, buf, len, sa, out) {
  if (__net_unix_sa_bad(sa)) return 6;
  len = Math.trunc(len);
  if (len < 0) return 6;
  let data;
  if (len === 0) data = new Uint8Array(0);
  else {
    buf = Math.trunc(buf);
    if (buf === 0) return 6;
    try { data = __bytes(buf, len); } catch (e) { return 6; }
  }
  if (typeof id !== "number") return 6;
  const resp = __net_cmd("xsendto " + id + " " + __pty_b64(sa)
                         + " " + __pty_b64(data));
  if (!resp || !resp.startsWith("ok ")) return 6;
  out = Math.trunc(out);
  if (out === 0) return 6;
  __store(out, "u64", parseInt(resp.split(" ")[1], 10));
  return 0;
}
function __net_unix_dgram_send_to(sh, buf, len, ptr, plen, out) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  const sa = __net_unix_sa_path(ptr, plen);
  if (sa === null) return 6;
  return __net_unix_dgram_send_sa(id, buf, len, sa, out);
}
function __net_unix_dgram_send_to_addr(sh, buf, len, ah, out) {
  const id = __net_udps.get(Math.trunc(sh));
  const sa = __net_unix_addr_sa(ah);
  if (id === undefined || sa === null) return 2;
  return __net_unix_dgram_send_sa(id, buf, len, sa, out);
}
function __net_unix_dgram_recv_from(sh, buf, cap, out, addrOut, peek) {
  const id = __net_udps.get(Math.trunc(sh));
  if (id === undefined) return 2;
  cap = Math.trunc(cap);
  if (cap < 0) return 6;
  if (typeof id !== "number") return 6;
  const resp = __net_cmd("xrecvfrom " + id + " " + cap
                         + " " + (peek ? 1 : 0));
  if (!resp || !resp.startsWith("ok ")) return 6;
  const parts = resp.split(" ");
  const data = Buffer.from(parts[2] || "", "base64");
  buf = Math.trunc(buf);
  if (data.length > 0 && buf !== 0) {
    try { __mem.set(data, buf); } catch (e) { return 6; }
  }
  out = Math.trunc(out);
  if (out === 0) return 6;
  __store(out, "u64", parseInt(parts[1], 10));
  const peer = Buffer.from(parts[3] || "", "base64");
  const ah = __net_unix_alloc_sa(peer);
  addrOut = Math.trunc(addrOut);
  if (addrOut === 0) return 6;
  __store(addrOut, "u64", ah);
  return 0;
}

function __argv() {
  return (typeof process !== "undefined" && process.argv) ? process.argv.slice(1) : [];
}
function __sys_argv(idx) {
  const a = __argv();
  if (idx < 0 || idx >= a.length) return 0;
  return __intern(__encoder.encode(a[Math.trunc(idx)]));
}
/* Http client/request construction core (sa_http_client_new,
   _with_profile/_with_proxy/_with_profile_proxy, req_new,
   req_new_joined, req_add_openai_auth, req_add_header,
   req_set_body, client_free, req_free and the v2 spellings
   new_v2, req_new_v2, req_add_header_v2, req_set_body_v2,
   req_set_timeout_v2, req_set_max_response_bytes_v2).
   Handles come from the shared __next_handle counter (100000)
   exactly as in the interpreter; request state (method, url,
   headers prepended, body, proxy, max response bytes) is kept
   for the send step. */
const __http_clients = new Map();
const __http_reqs = new Map();
const __http_ca_files = [];
function __http_bytes(ptr, len) {
  len = Math.trunc(len);
  if (len <= 0) return new Uint8Array(0);
  ptr = Math.trunc(ptr);
  if (ptr === 0) throw new Error("sa-js: expected pointer");
  return __bytes(ptr, len);
}
function __http_latin1(bytes) {
  let out = "";
  for (let i = 0; i < bytes.length; i += 8192)
    out += String.fromCharCode.apply(
      null, bytes.subarray(i, Math.min(bytes.length, i + 8192)));
  return out;
}
function __http_store_out(out, h) {
  out = Math.trunc(out);
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", h);
}
function __http_make_client(proxy, out) {
  const h = __next_handle++;
  __http_clients.set(h, proxy);
  __http_store_out(out, h);
  return 0;
}
function __http_profile_ok(bytes) {
  const v = __jparse_doc(bytes);
  if (!v || v.k !== 7) return false;
  const known = ["preset", "alpn", "ciphersuites", "ciphers", "groups",
    "sigalgs", "min_version", "max_version", "ca_file", "ca_pem", "sni",
    "verify_host", "cert_file", "key_file", "insecure_skip_verify",
    "session", "grease"];
  for (const pair of v.o)
    if (known.indexOf(__http_latin1(pair[0])) < 0) return false;
  return true;
}
function __http_proxy_ok(bytes) {
  const purl = __http_latin1(bytes);
  const schemeEnd = purl.indexOf("://");
  let rest = purl;
  if (schemeEnd >= 0) {
    const scheme = purl.substring(0, schemeEnd);
    if (scheme !== "http" && scheme !== "https") return false;
    rest = purl.substring(schemeEnd + 3);
  }
  const slash = rest.indexOf("/");
  const authority = slash >= 0 ? rest.substring(0, slash) : rest;
  const at = authority.lastIndexOf("@");
  const hostport = at >= 0 ? authority.substring(at + 1) : authority;
  const colon = hostport.indexOf(":");
  const host = colon >= 0 ? hostport.substring(0, colon) : hostport;
  return host !== "";
}
function __http_client_new(out) {
  if (Math.trunc(out) === 0) return 2;
  return __http_make_client(null, out);
}
function __http_client_new_profile(ptr, len, out) {
  if (Math.trunc(ptr) === 0 || Math.trunc(out) === 0) return 2;
  const profile = __http_bytes(ptr, len);
  if (profile.length === 0 || !__http_profile_ok(profile)) return 2;
  return __http_make_client(null, out);
}
function __http_client_new_proxy(ptr, len, out) {
  if (Math.trunc(ptr) === 0 || Math.trunc(out) === 0) return 2;
  const purl = __http_bytes(ptr, len);
  if (purl.length === 0 || !__http_proxy_ok(purl)) return 2;
  return __http_make_client(purl, out);
}
function __http_client_new_profile_proxy(pptr, plen, xptr, xlen, out) {
  if (Math.trunc(pptr) === 0 || Math.trunc(xptr) === 0
      || Math.trunc(out) === 0) return 2;
  const profile = __http_bytes(pptr, plen);
  const purl = __http_bytes(xptr, xlen);
  if (profile.length === 0 || purl.length === 0
      || !__http_profile_ok(profile) || !__http_proxy_ok(purl)) return 2;
  return __http_make_client(purl, out);
}
function __http_make_req(client, method, url, out) {
  const h = __next_handle++;
  __http_reqs.set(h, {
    method: method, url: url, headers: [], body: new Uint8Array(0),
    proxy: __http_clients.get(client) || null, max: 16 * 1024 * 1024,
    timeout: 0
  });
  __http_store_out(out, h);
  return 0;
}
function __http_req_new(client, method, urlPtr, urlLen, out) {
  client = Math.trunc(client);
  method = Math.trunc(method);
  if (!__http_clients.has(client) || method < 1 || method > 9) return 2;
  const url = __http_bytes(urlPtr, urlLen);
  return __http_make_req(client, method, url, out);
}
function __http_req_new_joined(client, method, tPtr, tLen, pPtr, pLen,
                               preserve, out) {
  client = Math.trunc(client);
  method = Math.trunc(method);
  if (!__http_clients.has(client) || method < 1 || method > 9
      || Math.trunc(tPtr) === 0 || Math.trunc(pPtr) === 0
      || Math.trunc(out) === 0) return 2;
  const target = __http_latin1(__http_bytes(tPtr, tLen));
  const path = __http_latin1(__http_bytes(pPtr, pLen));
  const tlen = target.length;
  let authorityStart = 0;
  for (let i = 0; i + 2 < tlen; i++) {
    if (target[i] === ":" && target[i + 1] === "/" && target[i + 2] === "/") {
      authorityStart = i + 3;
      break;
    }
  }
  let originLen = tlen;
  for (let i = authorityStart; i < tlen; i++) {
    if (target[i] === "/" || target[i] === "?" || target[i] === "#") {
      originLen = i;
      break;
    }
  }
  const origin = target.substring(0, originLen);
  let url;
  if (Math.trunc(preserve) === 0) {
    url = path.length > 0 && path[0] === "/"
      ? origin + path : origin + "/" + path;
  } else {
    let base = "";
    if (originLen < tlen && target[originLen] === "/") {
      let e = originLen;
      while (e < tlen && target[e] !== "?" && target[e] !== "#") e++;
      while (e > originLen && target[e - 1] === "/") e--;
      if (e > originLen) base = target.substring(originLen, e);
    }
    let i = 0;
    while (i < path.length && path[i] === "/") i++;
    let rel = path.substring(i);
    if (base.length >= 3 && base.substring(base.length - 3) === "/v1"
        && rel.length >= 3 && rel.substring(0, 3) === "v1/")
      rel = rel.substring(3);
    url = rel === "" ? origin + base : origin + base + "/" + rel;
  }
  const urlBytes = new Uint8Array(url.length);
  for (let i = 0; i < url.length; i++) urlBytes[i] = url.charCodeAt(i) & 255;
  return __http_make_req(client, method, urlBytes, out);
}
function __http_req_add_openai_auth(h, keyPtr, keyLen) {
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 2;
  if (Math.trunc(keyPtr) === 0) return 2;
  const key = __http_bytes(keyPtr, keyLen);
  if (key.length > 0) {
    const auth = new Uint8Array(7 + key.length);
    auth.set(__encoder.encode("Bearer "), 0);
    auth.set(key, 7);
    req.headers.unshift([__encoder.encode("authorization"), auth]);
    req.headers.unshift([__encoder.encode("x-api-key"), key]);
  }
  return 0;
}
function __http_req_add_header(h, kPtr, kLen, vPtr, vLen) {
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 2;
  const key = __http_bytes(kPtr, kLen);
  const value = __http_bytes(vPtr, vLen);
  req.headers.unshift([key, value]);
  return 0;
}
function __http_req_set_body(h, bPtr, bLen) {
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 2;
  req.body = __http_bytes(bPtr, bLen);
  return 0;
}
function __http_client_free(h) {
  return __http_clients.delete(Math.trunc(h)) ? 0 : 2;
}
function __http_req_free(h) {
  return __http_reqs.delete(Math.trunc(h)) ? 0 : 2;
}
function __http_client_new_v2(caPtr, caLen, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  caLen = Math.trunc(caLen);
  if (caLen > 0 && Math.trunc(caPtr) === 0) return 5;
  if (caLen > 0) {
    const caPath = __decoder.decode(__http_bytes(caPtr, caLen));
    let exists = false;
    try {
      const fs = __node_fs();
      exists = !!fs && fs.existsSync(caPath);
    } catch (e) { exists = false; }
    if (!exists) return 6;
    if (__http_ca_files.indexOf(caPath) < 0) __http_ca_files.push(caPath);
  }
  return __http_make_client(null, out);
}
function __http_req_new_v2(client, method, urlPtr, urlLen, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  client = Math.trunc(client);
  method = Math.trunc(method);
  urlLen = Math.trunc(urlLen);
  if (!__http_clients.has(client) || method < 1 || method > 9
      || urlLen <= 0 || Math.trunc(urlPtr) === 0) return 5;
  const url = __http_bytes(urlPtr, urlLen);
  return __http_make_req(client, method, url, out);
}
function __http_req_add_header_v2(h, kPtr, kLen, vPtr, vLen) {
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 5;
  kLen = Math.trunc(kLen);
  vLen = Math.trunc(vLen);
  if ((kLen > 0 && Math.trunc(kPtr) === 0)
      || (vLen > 0 && Math.trunc(vPtr) === 0)) return 5;
  const key = kLen === 0 ? new Uint8Array(0) : __http_bytes(kPtr, kLen);
  const value = vLen === 0 ? new Uint8Array(0) : __http_bytes(vPtr, vLen);
  let nameOk = key.length > 0;
  for (const c of key) if (c <= 32 || c >= 127 || c === 58) nameOk = false;
  let valueOk = true;
  for (const c of value) if (c === 13 || c === 10) valueOk = false;
  if (!nameOk || !valueOk) return 5;
  req.headers.unshift([key, value]);
  return 0;
}
function __http_req_set_body_v2(h, bPtr, bLen) {
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 5;
  bLen = Math.trunc(bLen);
  if (bLen > 0 && Math.trunc(bPtr) === 0) return 5;
  req.body = bLen === 0 ? new Uint8Array(0) : __http_bytes(bPtr, bLen);
  return 0;
}
function __http_req_set_timeout_v2(h, ms) {
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 5;
  req.timeout = Math.trunc(ms);
  return 0;
}
function __http_req_set_max_v2(h, maxBytes) {
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 5;
  if (Math.trunc(maxBytes) <= 0) return 5;
  req.max = Math.trunc(maxBytes);
  return 0;
}

/* Http send/response core (sa_http_client_req_send,
   req_send_v2, resp_status/body_ptr/body_len/body_slice/
   get_header/header_count/header_at/free, resp_body_reader,
   resp_read_chunk, body_reader_free, sa_http_fetch_bytes),
   mirroring the interpreter: only http:// urls parse (the
   authority splits at the first colon, an unparseable port
   is 80, an empty host fails, a query without a slash lands
   in the authority), the proxy form sends the full url as
   target with a trailing Proxy-Authorization Basic header
   for userinfo and an empty proxy host falling back to a
   direct request, headers go on the wire in insertion order
   (the prepended list reversed) after the Host line and
   before Content-Length/Connection: close, the response
   header list is every colon line of the header block
   (status line included when it carries a colon) with
   space/tab-trimmed names and values, chunked is a
   transfer-encoding value containing the letter c and wins
   over content-length, an unparseable or zero content
   length reads to connection close, v1 send retries
   transport errors and 429/5xx up to 5 times with
   1/2/4/8/16s backoff (Retry-After honoured, capped 300s)
   but never an unparseable url, v1 failures 2 with the out
   slot untouched (a null out still consuming the response
   handle), v2 send once with the out slot zeroed first,
   unknown request 5, transport failure 6 and a body over
   the max response bytes 4 consuming no handle, response
   accessors reporting 0/null for unknown handles except
   get_header/header_at/body_slice/free at 2 (get_header
   reading the key before the handle lookup, header_at and
   body_slice checking null slots first), readers holding
   their own copy and position (a negative read_chunk cap
   storing the negative count, a null buffer dropping the
   data while advancing), fetch_bytes one-shot GET through
   the retry wrapper with 1 invalid / 6 io / 9 truncated
   storing the full length.  Sockets live in the net
   supervisor; without python3 sends fail (v1 after the
   retry backoff, v2 at once) where the interpreter would
   succeed. */
const __http_resps = new Map();
const __http_readers = new Map();
function __http_parse_int(s) {
  let i = 0;
  let neg = false;
  if (s[i] === "+" || s[i] === "-") { neg = s[i] === "-"; i++; }
  let base = 10;
  if (s[i] === "0" && (s[i + 1] === "x" || s[i + 1] === "X")) {
    base = 16; i += 2;
  } else if (s[i] === "0" && (s[i + 1] === "o" || s[i + 1] === "O")) {
    base = 8; i += 2;
  } else if (s[i] === "0" && (s[i + 1] === "b" || s[i + 1] === "B")) {
    base = 2; i += 2;
  }
  let v = 0;
  let any = false;
  for (; i < s.length; i++) {
    const c = s[i];
    if (c === "_") {
      if (!any && base === 10) return null;
      continue;
    }
    const d = parseInt(c, 16);
    if (isNaN(d) || d >= base) return null;
    v = v * base + d;
    any = true;
    if (v > 4611686018427387903) return null;
  }
  if (!any) return null;
  return neg ? -v : v;
}
function __http_trim(s) {
  let lo = 0;
  let hi = s.length;
  while (lo < hi && (s[lo] === " " || s[lo] === "\t")) lo++;
  while (hi > lo && (s[hi - 1] === " " || s[hi - 1] === "\t")) hi--;
  return s.substring(lo, hi);
}
function __http_latin1_bytes(s) {
  const out = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i) & 255;
  return out;
}
function __http_parse_url(url) {
  const se = url.indexOf("://");
  if (se < 0) return null;
  if (url.substring(0, se) !== "http") return null;
  const rest = url.substring(se + 3);
  let slash = rest.indexOf("/");
  if (slash < 0) slash = rest.length;
  const authority = rest.substring(0, slash);
  const path = slash < rest.length ? rest.substring(slash) : "/";
  let host;
  let port;
  const ci = authority.indexOf(":");
  if (ci >= 0) {
    host = authority.substring(0, ci);
    const p = __http_parse_int(authority.substring(ci + 1));
    port = p === null ? 80 : p;
  } else {
    host = authority;
    port = 80;
  }
  if (host === "") return null;
  return { host: host, port: port, path: path };
}
function __http_header_list(hdrText) {
  const out = [];
  for (const l0 of hdrText.split("\n")) {
    const line = l0.length > 0 && l0[l0.length - 1] === "\r"
      ? l0.substring(0, l0.length - 1) : l0;
    const ci = line.indexOf(":");
    if (ci < 0) continue;
    out.push([__http_trim(line.substring(0, ci)),
              __http_trim(line.substring(ci + 1))]);
  }
  return out;
}
function __http_lookup(headers, name) {
  const lname = name.toLowerCase();
  for (const pair of headers)
    if (pair[0].toLowerCase() === lname) return pair[1];
  return null;
}
function __http_chunked_decode(s, start) {
  const parts = [];
  let pos = start;
  for (;;) {
    const lineEnd = s.indexOf("\r\n", pos);
    if (lineEnd < 0) throw new Error("sa-js: http chunked eof");
    let sizeTxt = __http_trim(s.substring(pos, lineEnd));
    const semi = sizeTxt.indexOf(";");
    if (semi >= 0) sizeTxt = sizeTxt.substring(0, semi);
    const size = __http_parse_int("0x" + sizeTxt);
    if (size === null) throw new Error("sa-js: http chunked size");
    pos = lineEnd + 2;
    if (size === 0) break;
    if (pos + size + 2 > s.length)
      throw new Error("sa-js: http chunked eof");
    parts.push(s.substring(pos, pos + size));
    pos += size + 2;
  }
  return parts.join("");
}
const __HTTP_METHODS = ["GET", "GET", "POST", "PUT", "DELETE", "HEAD",
                        "PATCH", "OPTIONS", "TRACE", "CONNECT"];
function __http_do_once(req) {
  const url = __http_latin1(req.url);
  const parsed = __http_parse_url(url);
  if (!parsed) throw new Error("sa-js: http bad url");
  let proxy = null;
  if (req.proxy) {
    const purl = __http_latin1(req.proxy);
    const se = purl.indexOf("://");
    const rest = se >= 0 ? purl.substring(se + 3) : purl;
    let slash = rest.indexOf("/");
    if (slash < 0) slash = rest.length;
    const authority = rest.substring(0, slash);
    let userinfo = null;
    let hostport = authority;
    const at = authority.lastIndexOf("@");
    if (at >= 0) {
      userinfo = authority.substring(0, at);
      hostport = authority.substring(at + 1);
    }
    let phost;
    let pport;
    const ci = hostport.indexOf(":");
    if (ci >= 0) {
      phost = hostport.substring(0, ci);
      const p = __http_parse_int(hostport.substring(ci + 1));
      pport = p === null ? 80 : p;
    } else {
      phost = hostport;
      pport = 80;
    }
    if (phost !== "")
      proxy = { host: phost, port: pport, userinfo: userinfo };
  }
  const connectHost = proxy ? proxy.host : parsed.host;
  const connectPort = proxy ? proxy.port : parsed.port;
  const target = proxy ? url : parsed.path;
  let ip = null;
  const lit = __parse_ipv4(connectHost);
  if (lit) ip = lit.join(".");
  else {
    const out = __net_dns(1, __http_latin1_bytes(connectHost), 0);
    if (out) ip = out.split(" ")[0];
  }
  if (!ip) throw new Error("sa-js: http resolve");
  const cresp = __net_cmd("connect 4 "
    + __pty_b64(__encoder.encode(ip)) + " " + connectPort + " 0");
  if (!cresp || !cresp.startsWith("ok "))
    throw new Error("sa-js: http connect");
  const id = parseInt(cresp.split(" ")[1], 10);
  try {
    const headers = req.headers.slice().reverse();
    if (proxy && proxy.userinfo !== null) {
      const ui = __http_latin1_bytes(proxy.userinfo);
      let b64 = "";
      const CH =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
      for (let i = 0; i < ui.length; i += 3) {
        const a = ui[i];
        const b = i + 1 < ui.length ? ui[i + 1] : 0;
        const c = i + 2 < ui.length ? ui[i + 2] : 0;
        b64 += CH[a >> 2] + CH[((a & 3) << 4) | (b >> 4)]
          + (i + 1 < ui.length ? CH[((b & 15) << 2) | (c >> 6)] : "=")
          + (i + 2 < ui.length ? CH[c & 63] : "=");
      }
      headers.push([__encoder.encode("Proxy-Authorization"),
                    __encoder.encode("Basic " + b64)]);
    }
    const hostHdr = parsed.port === 80
      ? parsed.host : parsed.host + ":" + parsed.port;
    const pieces = [];
    let total = 0;
    const push = function (bytes) { pieces.push(bytes); total += bytes.length; };
    push(__encoder.encode(__HTTP_METHODS[req.method] + " "));
    push(__http_latin1_bytes(target));
    push(__encoder.encode(" HTTP/1.1\r\nHost: "));
    push(__http_latin1_bytes(hostHdr));
    push(__encoder.encode("\r\n"));
    for (const pair of headers) {
      push(pair[0]);
      push(__encoder.encode(": "));
      push(pair[1]);
      push(__encoder.encode("\r\n"));
    }
    push(__encoder.encode("Content-Length: " + req.body.length
                          + "\r\nConnection: close\r\n\r\n"));
    push(req.body);
    const wire = new Uint8Array(total);
    let off = 0;
    for (const piece of pieces) { wire.set(piece, off); off += piece.length; }
    if (__net_entry_write_all(id, wire) === null)
      throw new Error("sa-js: http send");
    let acc = "";
    let hdrEnd = -1;
    while (hdrEnd < 0) {
      const chunk = __net_entry_read(id, 8192);
      if (chunk === null || chunk.length === 0)
        throw new Error("sa-js: http eof");
      acc += __http_latin1(chunk);
      hdrEnd = acc.indexOf("\r\n\r\n");
    }
    const bodyOff = hdrEnd + 4;
    const hdrText = acc.substring(0, bodyOff - 4);
    const statusLine = hdrText.split("\n")[0] || "";
    const sparts = statusLine.split(" ");
    let status = 0;
    if (sparts.length >= 2) {
      const p = __http_parse_int(sparts[1]);
      status = p === null ? 0 : p;
    }
    const hdrs = __http_header_list(hdrText);
    const te = __http_lookup(hdrs, "transfer-encoding");
    const chunked = te !== null && te.toLowerCase().indexOf("c") >= 0;
    let clen = 0;
    if (!chunked) {
      const v = __http_lookup(hdrs, "content-length");
      if (v !== null) {
        const p = __http_parse_int(__http_trim(v));
        clen = p === null ? 0 : p;
      }
    }
    let body;
    if (chunked || clen > 0) {
      for (;;) {
        let complete;
        if (chunked) {
          try {
            __http_chunked_decode(acc, bodyOff);
            complete = true;
          } catch (e) { complete = false; }
        } else {
          complete = acc.length - bodyOff >= clen;
        }
        if (complete) break;
        const chunk = __net_entry_read(id, 8192);
        if (chunk === null || chunk.length === 0)
          throw new Error("sa-js: http eof");
        acc += __http_latin1(chunk);
      }
      body = chunked
        ? __http_chunked_decode(acc, bodyOff)
        : acc.substring(bodyOff, bodyOff + clen);
    } else {
      for (;;) {
        const chunk = __net_entry_read(id, 8192);
        if (chunk === null) throw new Error("sa-js: http recv");
        if (chunk.length === 0) break;
        acc += __http_latin1(chunk);
      }
      body = acc.substring(bodyOff);
    }
    return { status: status, body: __http_latin1_bytes(body),
             headers: hdrs };
  } finally {
    __net_cmd("close " + id);
  }
}
function __http_do(req) {
  if (!__http_parse_url(__http_latin1(req.url)))
    return __http_do_once(req);
  for (let n = 0; ; n++) {
    let resp;
    try {
      resp = __http_do_once(req);
    } catch (e) {
      if (n < 5) {
        __sleep_ms_total(1000 * (1 << Math.min(n, 4)));
        continue;
      }
      throw e;
    }
    const retryable = resp.status === 429
      || (resp.status >= 500 && resp.status < 600);
    if (retryable && n < 5) {
      let ra = 0;
      const v = __http_lookup(resp.headers, "retry-after");
      if (v !== null) {
        const p = __http_parse_int(__http_trim(v));
        if (p !== null) ra = Math.min(300, Math.max(0, p));
      }
      __sleep_ms_total(1000 * Math.max(1 << Math.min(n, 4), ra));
      continue;
    }
    return resp;
  }
}
function __http_req_send(h, out) {
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 2;
  try {
    const resp = __http_do(req);
    const rh = __next_handle++;
    __http_resps.set(rh, resp);
    __http_store_out(out, rh);
    return 0;
  } catch (e) {
    return 2;
  }
}
function __http_req_send_v2(h, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 5;
  try {
    const resp = __http_do_once(req);
    if (resp.body.length > req.max) return 4;
    const rh = __next_handle++;
    __http_resps.set(rh, resp);
    __store(out, "u64", rh);
    return 0;
  } catch (e) {
    return 6;
  }
}
function __http_resp_status(h) {
  const r = __http_resps.get(Math.trunc(h));
  return r ? r.status : 0;
}
function __http_resp_body_ptr(h) {
  const r = __http_resps.get(Math.trunc(h));
  return r ? __intern(r.body) : 0;
}
function __http_resp_body_len(h) {
  const r = __http_resps.get(Math.trunc(h));
  return r ? r.body.length : 0;
}
function __http_resp_body_slice(h, outPtr, outLen) {
  if (Math.trunc(outPtr) === 0 || Math.trunc(outLen) === 0) return 2;
  const r = __http_resps.get(Math.trunc(h));
  if (!r) return 2;
  __store(Math.trunc(outPtr), "ptr", __intern(r.body));
  __store(Math.trunc(outLen), "u64", r.body.length);
  return 0;
}
function __http_resp_get_header(h, kPtr, kLen, outPtr, outLen) {
  const key = __http_latin1(__http_bytes(kPtr, kLen));
  const r = __http_resps.get(Math.trunc(h));
  if (!r) return 2;
  const v = __http_lookup(r.headers, key);
  if (v === null) return 2;
  __http_store_out(outPtr, __intern(__http_latin1_bytes(v)));
  __http_store_out(outLen, v.length);
  return 0;
}
function __http_resp_header_count(h) {
  const r = __http_resps.get(Math.trunc(h));
  return r ? r.headers.length : 0;
}
function __http_resp_header_at(h, index, namePtr, nameLen, valPtr, valLen) {
  if (Math.trunc(namePtr) === 0 || Math.trunc(nameLen) === 0
      || Math.trunc(valPtr) === 0 || Math.trunc(valLen) === 0)
    return 2;
  const r = __http_resps.get(Math.trunc(h));
  index = Math.trunc(index);
  if (!r || index < 0 || index >= r.headers.length) return 2;
  const pair = r.headers[index];
  __store(Math.trunc(namePtr), "ptr",
          __intern(__http_latin1_bytes(pair[0])));
  __store(Math.trunc(nameLen), "u64", pair[0].length);
  __store(Math.trunc(valPtr), "ptr",
          __intern(__http_latin1_bytes(pair[1])));
  __store(Math.trunc(valLen), "u64", pair[1].length);
  return 0;
}
function __http_resp_free(h) {
  return __http_resps.delete(Math.trunc(h)) ? 0 : 2;
}
function __http_resp_body_reader(h, out) {
  const r = __http_resps.get(Math.trunc(h));
  if (!r) return 2;
  const rh = __next_handle++;
  __http_readers.set(rh, { resp: r, pos: 0 });
  __http_store_out(out, rh);
  return 0;
}
function __http_resp_read_chunk(h, buf, cap, outLen) {
  const reader = __http_readers.get(Math.trunc(h));
  if (!reader) return 2;
  cap = Math.trunc(cap);
  const body = reader.resp.body;
  const avail = Math.max(0, body.length - reader.pos);
  const n = Math.min(cap, avail);
  if (n > 0) {
    buf = Math.trunc(buf);
    if (buf !== 0) __mem.set(body.subarray(reader.pos, reader.pos + n), buf);
    reader.pos += n;
  }
  __http_store_out(outLen, n);
  return 0;
}
function __http_body_reader_free(h) {
  return __http_readers.delete(Math.trunc(h)) ? 0 : 2;
}
function __http_fetch_bytes(urlPtr, urlLen, buf, cap, outLen) {
  outLen = Math.trunc(outLen);
  if (outLen === 0) return 1;
  __store(outLen, "u64", 0);
  urlLen = Math.trunc(urlLen);
  cap = Math.trunc(cap);
  if (Math.trunc(urlPtr) === 0 || urlLen <= 0 || urlLen > 8192)
    return 1;
  const urlBytes = __http_bytes(urlPtr, urlLen);
  const url = __http_latin1(urlBytes);
  if (!url.startsWith("http://") && !url.startsWith("https://"))
    return 1;
  try {
    const resp = __http_do({
      method: 1, url: urlBytes, headers: [],
      body: new Uint8Array(0), proxy: null, max: 16 * 1024 * 1024,
      timeout: 0
    });
    __store(outLen, "u64", resp.body.length);
    if (resp.body.length > cap) return 9;
    if (resp.body.length > 0 && Math.trunc(buf) === 0) return 1;
    if (resp.body.length > 0)
      __mem.set(resp.body, Math.trunc(buf));
    return 0;
  } catch (e) {
    return 6;
  }
}

/* Http async/sse core (sa_http_client_req_send_async,
   async_poll, async_take_response, async_free and the v2
   spellings req_send_async_v2, async_poll_v2,
   async_take_response_v2, async_cancel_v2, async_free_v2,
   sa_http_client_sse_post, sse_read, sse_poll, sse_status,
   sse_free, sse_turn, sse_turn_ex, sse_turn_free,
   sse_turn_free_all), mirroring the interpreter's
   synchronous model: send_async executes now (v1 through
   the retry wrapper, v2 once with a body over the max
   response bytes yielding no response) and the op is
   immediately done, the response handle allocated before
   the op handle on success and a transport failure
   yielding a done op with no response, v1 failures 2 with
   the out slot untouched (unknown request first, then a
   null out, neither executing nor consuming a handle),
   v2 zeroing the out slot first (null out and unknown
   request 5), poll storing u8 ready 1 (v1 unknown or
   null out 2 with the slot untouched, v2 zeroing the
   ready byte first and unknown 5, the timeout argument
   ignored), take_response handing the response over once
   (v1 a null out 2 keeping the response in the op, a
   failed or taken op and unknown 2 with the slot
   untouched; v2 zeroing first, unknown 5, failed or
   taken 6), cancel_v2 reporting 0 for a known op without
   changing it (take after cancel still succeeds) and 5
   unknown, free removing the op (2 v1 / 5 v2 unknown,
   the response itself not freed); sse_post POSTing once
   with Authorization Bearer (only when the key pointer
   is non-null, an empty or negative-length key still
   sending the header), Content-Type application/json and
   Accept text/event-stream on the wire in that order, a
   null out or url pointer 1 consuming no handle, every
   other outcome (transport failure, bad url, any status)
   allocating the sse handle and returning 0 with the
   failure recorded, sse_read copying pieces from the
   buffered body (unknown or null buffer/out 1, the out
   length zeroed first, cap <= 0 storing 0 without
   advancing, EOF storing 0), sse_poll storing u8 1, or
   2 for a failed post (unknown or null out 1),
   sse_status the status or 0 unknown/failed, sse_free
   0/1; sse_turn(_ex) POSTing through the retry wrapper
   (null out slots 2 before any zeroing, the four slots
   zeroed next, the ex usage/reasoning pairs zeroed and
   stored only when both pointers of a pair are non-null,
   a null url 2 after zeroing, transport failure or a
   non-200 status 2), then parsing the buffered SSE body:
   events split on blank lines (LF or CRLF), data: lines
   trimmed and joined, an event carrying [DONE] discarded
   whole and ending the stream, a trailing partial event
   still processed, usage captured textually from every
   payload before JSON parsing, api_mode 0 the Responses
   delta/item/arguments/completed events and any other
   mode the chat choices delta (content echoed to stdout
   as it arrives, reasoning/reasoning_content collected,
   tool_calls by index with a non-integer index reading
   as 0), a final newline echoed on success, text and
   the escaped calls JSON (and usage/reasoning for _ex)
   stored as interned ptr/len pairs, returning 1 when
   tool calls were collected and 0 otherwise;
   turn_free/turn_free_all always 0.  None of the family
   touches sa_std_last_error; sockets live in the net
   supervisor, without python3 sends fail where the
   interpreter would succeed. */
const __http_async_ops = new Map();
const __http_sse = new Map();
function __http_req_send_async(h, out) {
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 2;
  if (Math.trunc(out) === 0) return 2;
  let result = null;
  try {
    const resp = __http_do(req);
    const rh = __next_handle++;
    __http_resps.set(rh, resp);
    result = rh;
  } catch (e) { result = null; }
  const op = __next_handle++;
  __http_async_ops.set(op, result);
  __http_store_out(out, op);
  return 0;
}
function __http_async_poll(h, out) {
  out = Math.trunc(out);
  if (out === 0 || !__http_async_ops.has(Math.trunc(h))) return 2;
  __store(out, "u8", 1);
  return 0;
}
function __http_async_take(h, out) {
  h = Math.trunc(h);
  const result = __http_async_ops.get(h);
  if (result === undefined || result === null) return 2;
  if (Math.trunc(out) === 0) return 2;
  __http_async_ops.set(h, null);
  __http_store_out(out, result);
  return 0;
}
function __http_async_free(h) {
  return __http_async_ops.delete(Math.trunc(h)) ? 0 : 2;
}
function __http_req_send_async_v2(h, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  const req = __http_reqs.get(Math.trunc(h));
  if (!req) return 5;
  let result = null;
  try {
    const resp = __http_do_once(req);
    if (resp.body.length <= req.max) {
      const rh = __next_handle++;
      __http_resps.set(rh, resp);
      result = rh;
    }
  } catch (e) { result = null; }
  const op = __next_handle++;
  __http_async_ops.set(op, result);
  __store(out, "u64", op);
  return 0;
}
function __http_async_poll_v2(h, timeoutMs, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u8", 0);
  if (!__http_async_ops.has(Math.trunc(h))) return 5;
  __store(out, "u8", 1);
  return 0;
}
function __http_async_take_v2(h, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  h = Math.trunc(h);
  if (!__http_async_ops.has(h)) return 5;
  const result = __http_async_ops.get(h);
  if (result === null) return 6;
  __http_async_ops.set(h, null);
  __store(out, "u64", result);
  return 0;
}
function __http_async_cancel_v2(h) {
  return __http_async_ops.has(Math.trunc(h)) ? 0 : 5;
}
function __http_async_free_v2(h) {
  return __http_async_ops.delete(Math.trunc(h)) ? 0 : 5;
}
function __http_sse_req(urlPtr, urlLen, bodyPtr, bodyLen, keyPtr, keyLen) {
  const url = __http_bytes(urlPtr, urlLen);
  bodyLen = Math.trunc(bodyLen);
  const body = (bodyLen === 0 || Math.trunc(bodyPtr) === 0)
    ? new Uint8Array(0) : __http_bytes(bodyPtr, bodyLen);
  const headers = [
    [__encoder.encode("Accept"), __encoder.encode("text/event-stream")],
    [__encoder.encode("Content-Type"),
     __encoder.encode("application/json")]
  ];
  if (Math.trunc(keyPtr) !== 0) {
    const key = __http_bytes(keyPtr, keyLen);
    const auth = new Uint8Array(7 + key.length);
    auth.set(__encoder.encode("Bearer "), 0);
    auth.set(key, 7);
    headers.push([__encoder.encode("Authorization"), auth]);
  }
  return { method: 2, url: url, headers: headers, body: body,
           proxy: null, max: 16 * 1024 * 1024, timeout: 0 };
}
function __http_sse_post(urlPtr, urlLen, bodyPtr, bodyLen,
                         keyPtr, keyLen, out) {
  if (Math.trunc(out) === 0 || Math.trunc(urlPtr) === 0) return 1;
  const req = __http_sse_req(urlPtr, urlLen, bodyPtr, bodyLen,
                             keyPtr, keyLen);
  let status = 0;
  let respBody = new Uint8Array(0);
  let failed = false;
  try {
    const resp = __http_do_once(req);
    status = resp.status;
    respBody = resp.body;
  } catch (e) { failed = true; }
  const h = __next_handle++;
  __http_sse.set(h, { status: status, body: respBody, pos: 0,
                      failed: failed });
  __http_store_out(out, h);
  return 0;
}
function __http_sse_read(h, buf, cap, outLen) {
  const entry = __http_sse.get(Math.trunc(h));
  if (!entry) return 1;
  if (Math.trunc(buf) === 0 || Math.trunc(outLen) === 0) return 1;
  __store(Math.trunc(outLen), "u64", 0);
  cap = Math.trunc(cap);
  if (cap <= 0) return 0;
  const avail = Math.max(0, entry.body.length - entry.pos);
  const n = Math.min(cap, avail);
  if (n > 0) {
    __mem.set(entry.body.subarray(entry.pos, entry.pos + n),
              Math.trunc(buf));
    entry.pos += n;
  }
  __store(Math.trunc(outLen), "u64", n);
  return 0;
}
function __http_sse_poll(h, out) {
  const entry = __http_sse.get(Math.trunc(h));
  if (!entry) return 1;
  if (Math.trunc(out) === 0) return 1;
  __store(Math.trunc(out), "u8", entry.failed ? 2 : 1);
  return 0;
}
function __http_sse_status(h) {
  const entry = __http_sse.get(Math.trunc(h));
  return entry ? entry.status : 0;
}
function __http_sse_free(h) {
  return __http_sse.delete(Math.trunc(h)) ? 0 : 1;
}
function __http_stdout_bytes(bytes) {
  const fs = __node_fs();
  if (fs) {
    try { fs.writeSync(1, Buffer.from(bytes)); return; }
    catch (e) { /* fall through */ }
  }
  if (typeof process !== "undefined" && process.stdout)
    process.stdout.write(Buffer.from(bytes));
}
function __http_sse_turn(ex, urlPtr, urlLen, bodyPtr, bodyLen,
                         keyPtr, keyLen, apiMode,
                         textPtr, textLen, callsPtr, callsLen,
                         usagePtr, usageLen, reasonPtr, reasonLen) {
  if (Math.trunc(textPtr) === 0 || Math.trunc(textLen) === 0
      || Math.trunc(callsPtr) === 0 || Math.trunc(callsLen) === 0)
    return 2;
  __store(Math.trunc(textPtr), "u64", 0);
  __store(Math.trunc(textLen), "u64", 0);
  __store(Math.trunc(callsPtr), "u64", 0);
  __store(Math.trunc(callsLen), "u64", 0);
  const usagePair = ex && Math.trunc(usagePtr) !== 0
    && Math.trunc(usageLen) !== 0;
  const reasonPair = ex && Math.trunc(reasonPtr) !== 0
    && Math.trunc(reasonLen) !== 0;
  if (usagePair) {
    __store(Math.trunc(usagePtr), "u64", 0);
    __store(Math.trunc(usageLen), "u64", 0);
  }
  if (reasonPair) {
    __store(Math.trunc(reasonPtr), "u64", 0);
    __store(Math.trunc(reasonLen), "u64", 0);
  }
  if (Math.trunc(urlPtr) === 0) return 2;
  const req = __http_sse_req(urlPtr, urlLen, bodyPtr, bodyLen,
                             keyPtr, keyLen);
  let resp;
  try {
    resp = __http_do(req);
  } catch (e) { return 2; }
  if (resp.status !== 200) return 2;
  let text = "";
  let reasoning = "";
  let usage = "";
  const calls = [];
  let active = [];
  let streamDone = false;
  function jget(obj, key) {
    if (!obj || obj.k !== 7) return null;
    return __jfind(obj, __encoder.encode(key));
  }
  function jstr(v) {
    return (v && v.k === 5) ? __http_latin1(v.s) : null;
  }
  function findActive(key) {
    for (const entry of active) if (entry.key === key) return entry;
    return null;
  }
  function finalizeKey(key) {
    const entry = findActive(key);
    if (!entry) return;
    active = active.filter(function (e) { return e !== entry; });
    if (entry.nm !== "") calls.push([entry.cid, entry.nm, entry.args]);
  }
  function captureUsage(payload) {
    const key = "\"usage\"";
    const n = payload.length;
    function search(i) {
      if (i + key.length > n) return;
      if (payload.substring(i, i + key.length) === key) {
        let j = i + key.length;
        while (j < n && (payload[j] === " " || payload[j] === "\t")) j++;
        if (j < n && payload[j] === ":") {
          j++;
          while (j < n && (payload[j] === " " || payload[j] === "\t")) j++;
          if (j < n && payload[j] === "{") {
            let depth = 0;
            let inStr = false;
            let esc = false;
            let k = j;
            let found = false;
            while (k < n && !found) {
              const c = payload[k];
              if (inStr) {
                if (esc) esc = false;
                else if (c === "\\") esc = true;
                else if (c === "\"") inStr = false;
              } else if (c === "\"") inStr = true;
              else if (c === "{") depth++;
              else if (c === "}") {
                depth--;
                if (depth === 0) {
                  usage = payload.substring(j, k + 1);
                  found = true;
                }
              }
              k++;
            }
          } else search(i + key.length);
        } else search(i + key.length);
      } else search(i + 1);
    }
    search(0);
  }
  function handleEvent(payload) {
    captureUsage(payload);
    const root = __jparse_doc(__http_latin1_bytes(payload));
    if (root === null) return;
    if (Math.trunc(apiMode) === 0) {
      const type = jstr(jget(root, "type"));
      if (type === "response.output_text.delta") {
        const ds = jstr(jget(root, "delta"));
        if (ds !== null) {
          __http_stdout_bytes(__http_latin1_bytes(ds));
          text += ds;
        }
      } else if (type === "response.reasoning_summary_text.delta"
                 || type === "response.reasoning_text.delta") {
        const ds = jstr(jget(root, "delta"));
        if (ds !== null) reasoning += ds;
      } else if (type === "response.output_item.added") {
        const item = jget(root, "item");
        if (item && jstr(jget(item, "type")) === "function_call") {
          const cid = jstr(jget(item, "call_id")) || "";
          const nm = jstr(jget(item, "name")) || "";
          finalizeKey(cid);
          active.push({ key: cid, cid: cid, nm: nm, args: "" });
        }
      } else if (type === "response.function_call_arguments.delta") {
        const itemId = jstr(jget(root, "item_id"));
        let target = itemId !== null ? findActive(itemId) : null;
        if (!target && active.length > 0)
          target = active[active.length - 1];
        const ds = jstr(jget(root, "delta"));
        if (target && ds !== null) target.args += ds;
      } else if (type === "response.completed") {
        streamDone = true;
      }
    } else {
      const carr = jget(root, "choices");
      if (carr && carr.k === 6 && carr.a.length > 0) {
        const delta = jget(carr.a[0], "delta");
        if (delta) {
          const cs = jstr(jget(delta, "content"));
          if (cs !== null) {
            __http_stdout_bytes(__http_latin1_bytes(cs));
            text += cs;
          }
          const rs = jstr(jget(delta, "reasoning"));
          if (rs !== null) reasoning += rs;
          const rcs = jstr(jget(delta, "reasoning_content"));
          if (rcs !== null) reasoning += rcs;
          const tcarr = jget(delta, "tool_calls");
          if (tcarr && tcarr.k === 6) {
            for (const tc of tcarr.a) {
              const idxVal = jget(tc, "index");
              const idx = (idxVal && idxVal.k === 2)
                ? idxVal.i.toString() : "0";
              const ids = jstr(jget(tc, "id"));
              if (ids !== null) {
                finalizeKey(idx);
                const func = jget(tc, "function");
                const nm = func ? (jstr(jget(func, "name")) || "") : "";
                const ag = func
                  ? (jstr(jget(func, "arguments")) || "") : "";
                active.push({ key: idx, cid: ids, nm: nm, args: ag });
              } else {
                const entry = findActive(idx);
                const func = jget(tc, "function");
                if (entry && func) {
                  const ds = jstr(jget(func, "arguments"));
                  if (ds !== null) entry.args += ds;
                }
              }
            }
          }
        }
      }
    }
  }
  function processEvent(ev) {
    const parts = [];
    let isDone = false;
    for (const line of ev.split("\n")) {
      const trimmed = __http_trim(line);
      if (trimmed.startsWith("data:")) {
        const d = __http_trim(trimmed.substring(5));
        if (d === "[DONE]") isDone = true;
        else parts.push(d);
      }
    }
    if (isDone) streamDone = true;
    else if (parts.length > 0) handleEvent(parts.join("\n"));
  }
  let rest = __http_latin1(resp.body);
  while (!streamDone) {
    let delimPos = -1;
    let delimLen = 0;
    for (let i = 0; i + 1 < rest.length; i++) {
      if (rest[i] === "\n" && rest[i + 1] === "\n") {
        delimPos = i; delimLen = 2; break;
      }
      if (i + 3 < rest.length && rest[i] === "\r" && rest[i + 1] === "\n"
          && rest[i + 2] === "\r" && rest[i + 3] === "\n") {
        delimPos = i; delimLen = 4; break;
      }
    }
    if (delimPos < 0) {
      if (rest !== "") processEvent(rest);
      break;
    }
    processEvent(rest.substring(0, delimPos));
    rest = rest.substring(delimPos + delimLen);
  }
  for (const entry of active)
    if (entry.nm !== "") calls.push([entry.cid, entry.nm, entry.args]);
  __http_stdout_bytes(new Uint8Array([10]));
  function escape(s) {
    let out = "";
    for (let i = 0; i < s.length; i++) {
      const c = s[i];
      if (c === "\"") out += "\\\"";
      else if (c === "\\") out += "\\\\";
      else if (c === "\n") out += "\\n";
      else if (c === "\r") out += "\\r";
      else if (c === "\t") out += "\\t";
      else out += c;
    }
    return out;
  }
  const callsJson = "[" + calls.map(function (call) {
    return "{\"call_id\":\"" + escape(call[0])
      + "\",\"name\":\"" + escape(call[1])
      + "\",\"args\":\"" + escape(call[2]) + "\"}";
  }).join(",") + "]";
  __store(Math.trunc(textPtr), "ptr",
          __intern(__http_latin1_bytes(text)));
  __store(Math.trunc(textLen), "u64", text.length);
  __store(Math.trunc(callsPtr), "ptr",
          __intern(__http_latin1_bytes(callsJson)));
  __store(Math.trunc(callsLen), "u64", callsJson.length);
  if (usagePair) {
    __store(Math.trunc(usagePtr), "ptr",
            __intern(__http_latin1_bytes(usage)));
    __store(Math.trunc(usageLen), "u64", usage.length);
  }
  if (reasonPair) {
    __store(Math.trunc(reasonPtr), "ptr",
            __intern(__http_latin1_bytes(reasoning)));
    __store(Math.trunc(reasonLen), "u64", reasoning.length);
  }
  return calls.length > 0 ? 1 : 0;
}
function __http_sse_turn_free() {
  return 0;
}

/* Http websocket client core (sa_http_client_websocket_connect,
   websocket_connect_v2, websocket_connect_unix_v2,
   req_websocket_connect_v2, req_websocket_connect_unix_v2,
   sa_http_websocket_read/write/free and the v2 spellings
   read_v2/poll_v2/write_v2/close_v2/free_v2), mirroring the
   interpreter: handles from the shared __next_handle counter
   (100000), the url scheme ws/http (wss/https need the
   interpreter's TLS stack and fail here where it would
   succeed, disclosed), the authority splitting at the first
   colon with an unparseable port falling back to 80/443, an
   empty host failing, the connect port wrapping modulo
   65536 (a negative port failing), the Host header carrying
   the port unless it is 80 or 443, extra request headers on
   the wire in insertion order after the sec-websocket-*
   lines, the upgrade response needing status 101 with
   Upgrade: websocket, a Connection header containing
   upgrade and a matching Sec-WebSocket-Accept, a head over
   65536 bytes failing, leftover bytes after the head kept
   as the frame buffer; v1 connect failures 2 (unknown
   client, null url or null out first with the slot
   untouched, the slot zeroed before the connect attempt),
   v2 zeroing the out slot first (null out, unknown
   client/req, null url and, for the unix forms, a null or
   empty socket path 5, connect failure 6), every timeout
   argument ignored; read reassembling fragmented
   text/binary messages (continuation without a start, a
   new data frame mid-fragment, RSV bits, a masked server
   frame, a control frame fragmented or over 125 bytes, a
   payload over max_len and unknown opcodes all failing
   2 v1 / 6 v2 with the out slots untouched, ping answered
   with a masked pong of the same payload, pong skipped,
   close delivered as opcode 8, an empty payload storing a
   null ptr and zero length, unknown handle or null out
   slots 2/5 before any read); write masking every frame
   (v1 opcode masked to four bits, any failure 2; v2
   zeroing the written slot first, null out and unknown 5,
   opcodes other than 1/2/9/10 5, a ping/pong payload over
   125 bytes 4, a null data pointer with positive length
   5, a negative length and send failures 6); poll_v2
   zeroing the events slot first (null out and unknown 5),
   buffered frame bytes counting as readable, interests
   bit 1 read / bit 2 write, a zero-event wait with a
   positive timeout reporting 3; close_v2 validating the
   reason length (over 123 is 4) before the code (1000-
   1014 except 1004/1005/1006, or 3000-4999, else 5) and
   a null reason pointer 5, a negative reason length of
   -1/-2 sending the truncated close payload exactly as
   the interpreter's String.init does and below that 6;
   free removing the handle and closing the socket (2 v1 /
   5 v2 unknown).  None of the family touches
   sa_std_last_error; sockets live in the net supervisor,
   without python3 connects fail where the interpreter
   would succeed. */
const __http_ws = new Map();
function __http_ws_b64(bytes) {
  const CH =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  let out = "";
  for (let i = 0; i < bytes.length; i += 3) {
    const a = bytes[i];
    const b = i + 1 < bytes.length ? bytes[i + 1] : 0;
    const c = i + 2 < bytes.length ? bytes[i + 2] : 0;
    out += CH[a >> 2] + CH[((a & 3) << 4) | (b >> 4)]
      + (i + 1 < bytes.length ? CH[((b & 15) << 2) | (c >> 6)] : "=")
      + (i + 2 < bytes.length ? CH[c & 63] : "=");
  }
  return out;
}
function __http_ws_random(n) {
  const crypto = __node_crypto();
  if (crypto && crypto.randomBytes)
    return new Uint8Array(crypto.randomBytes(n));
  const out = new Uint8Array(n);
  for (let i = 0; i < n; i++) out[i] = Math.floor(Math.random() * 256);
  return out;
}
function __http_ws_connect(urlBytes, headers, unixPath) {
  const url = __http_latin1(urlBytes);
  const se = url.indexOf("://");
  if (se < 0) return null;
  const scheme = url.substring(0, se);
  if (scheme !== "ws" && scheme !== "http") return null;
  const rest = url.substring(se + 3);
  let slash = rest.indexOf("/");
  if (slash < 0) slash = rest.length;
  const authority = rest.substring(0, slash);
  const path = slash < rest.length ? rest.substring(slash) : "/";
  let host;
  let port;
  const ci = authority.indexOf(":");
  if (ci >= 0) {
    host = authority.substring(0, ci);
    const p = __http_parse_int(authority.substring(ci + 1));
    port = p === null ? 80 : p;
  } else {
    host = authority;
    port = 80;
  }
  if (host === "" || port < 0) return null;
  let id = null;
  if (unixPath !== null) {
    const resp = __net_cmd("xconnect " + __pty_b64(unixPath));
    if (!resp || !resp.startsWith("ok ")) return null;
    id = parseInt(resp.split(" ")[1], 10);
  } else {
    let ip = null;
    const lit = __parse_ipv4(host);
    if (lit) ip = lit.join(".");
    else {
      const out = __net_dns(1, __http_latin1_bytes(host), 0);
      if (out) ip = out.split(" ")[0];
    }
    if (!ip) return null;
    const resp = __net_cmd("connect 4 "
      + __pty_b64(__encoder.encode(ip)) + " " + (port & 0xFFFF) + " 0");
    if (!resp || !resp.startsWith("ok ")) return null;
    id = parseInt(resp.split(" ")[1], 10);
  }
  try {
    const key = __http_ws_b64(__http_ws_random(16));
    const hostHdr = (port === 80 || port === 443)
      ? host : host + ":" + port;
    const pieces = [];
    let total = 0;
    const push = function (bytes) {
      pieces.push(bytes); total += bytes.length;
    };
    push(__http_latin1_bytes(
      "GET " + path + " HTTP/1.1\r\nHost: " + hostHdr
      + "\r\nConnection: Upgrade\r\nUpgrade: websocket\r\n"
      + "sec-websocket-version: 13\r\nsec-websocket-key: " + key
      + "\r\n"));
    for (const pair of headers) {
      push(pair[0]);
      push(__encoder.encode(": "));
      push(pair[1]);
      push(__encoder.encode("\r\n"));
    }
    push(__encoder.encode("\r\n"));
    const wire = new Uint8Array(total);
    let off = 0;
    for (const piece of pieces) {
      wire.set(piece, off); off += piece.length;
    }
    if (__net_entry_write_all(id, wire) === null)
      throw new Error("sa-js: ws send");
    let acc = "";
    let headEnd = -1;
    while (headEnd < 0) {
      const chunk = __net_entry_read(id, 8192);
      if (chunk === null || chunk.length === 0)
        throw new Error("sa-js: ws eof");
      acc += __http_latin1(chunk);
      if (acc.length > 65536) throw new Error("sa-js: ws head");
      headEnd = acc.indexOf("\r\n\r\n");
    }
    const head = acc.substring(0, headEnd);
    const leftover = __http_latin1_bytes(acc.substring(headEnd + 4));
    const statusLine = head.split("\n")[0] || "";
    const sparts = statusLine.split(" ");
    let code = 0;
    if (sparts.length >= 2) {
      const p = __http_parse_int(sparts[1]);
      code = p === null ? 0 : p;
    }
    const hdrs = __http_header_list(head);
    const crypto = __node_crypto();
    if (!crypto) throw new Error("sa-js: ws needs node crypto");
    const expected = crypto.createHash("sha1")
      .update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
      .digest("base64");
    const upgrade = __http_lookup(hdrs, "upgrade");
    const connection = __http_lookup(hdrs, "connection");
    const accept = __http_lookup(hdrs, "sec-websocket-accept");
    const upgradeOk = upgrade !== null
      && __http_trim(upgrade).toLowerCase() === "websocket";
    const connectionOk = connection !== null
      && connection.toLowerCase().indexOf("upgrade") >= 0;
    const acceptOk = accept !== null && __http_trim(accept) === expected;
    if (code !== 101 || !upgradeOk || !connectionOk || !acceptOk)
      throw new Error("sa-js: ws upgrade");
    const h = __next_handle++;
    __http_ws.set(h, { id: id, buf: leftover });
    return h;
  } catch (e) {
    __net_cmd("close " + id);
    return null;
  }
}
function __http_ws_connect_v1(client, urlPtr, urlLen, out) {
  if (!__http_clients.has(Math.trunc(client))
      || Math.trunc(urlPtr) === 0 || Math.trunc(out) === 0)
    return 2;
  __store(Math.trunc(out), "u64", 0);
  const h = __http_ws_connect(__http_bytes(urlPtr, urlLen), [], null);
  if (h === null) return 2;
  __store(Math.trunc(out), "u64", h);
  return 0;
}
function __http_ws_connect_v2(client, urlPtr, urlLen, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  if (!__http_clients.has(Math.trunc(client))
      || Math.trunc(urlPtr) === 0)
    return 5;
  const h = __http_ws_connect(__http_bytes(urlPtr, urlLen), [], null);
  if (h === null) return 6;
  __store(out, "u64", h);
  return 0;
}
function __http_ws_connect_unix_v2(client, pathPtr, pathLen,
                                   urlPtr, urlLen, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  pathLen = Math.trunc(pathLen);
  urlLen = Math.trunc(urlLen);
  if (!__http_clients.has(Math.trunc(client))
      || Math.trunc(pathPtr) === 0 || pathLen <= 0
      || Math.trunc(urlPtr) === 0 || urlLen <= 0)
    return 5;
  const h = __http_ws_connect(__http_bytes(urlPtr, urlLen), [],
                              __http_bytes(pathPtr, pathLen));
  if (h === null) return 6;
  __store(out, "u64", h);
  return 0;
}
function __http_ws_req_connect_v2(reqH, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  const req = __http_reqs.get(Math.trunc(reqH));
  if (!req) return 5;
  const h = __http_ws_connect(req.url, req.headers.slice().reverse(),
                              null);
  if (h === null) return 6;
  __store(out, "u64", h);
  return 0;
}
function __http_ws_req_connect_unix_v2(reqH, pathPtr, pathLen, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  const req = __http_reqs.get(Math.trunc(reqH));
  if (!req) return 5;
  pathLen = Math.trunc(pathLen);
  if (Math.trunc(pathPtr) === 0 || pathLen <= 0) return 5;
  const h = __http_ws_connect(req.url, req.headers.slice().reverse(),
                              __http_bytes(pathPtr, pathLen));
  if (h === null) return 6;
  __store(out, "u64", h);
  return 0;
}
function __http_ws_send_frame(entry, opcode, payload) {
  const plen = payload.length;
  let header;
  if (plen < 126) {
    header = new Uint8Array([0x80 | opcode, 0x80 | plen]);
  } else if (plen <= 0xFFFF) {
    header = new Uint8Array([0x80 | opcode, 0x80 | 126,
                             (plen >> 8) & 255, plen & 255]);
  } else {
    header = new Uint8Array(10);
    header[0] = 0x80 | opcode;
    header[1] = 0x80 | 127;
    let v = BigInt(plen);
    for (let i = 9; i >= 2; i--) {
      header[i] = Number(v & 255n);
      v >>= 8n;
    }
  }
  const mask = __http_ws_random(4);
  const masked = new Uint8Array(plen);
  for (let i = 0; i < plen; i++) masked[i] = payload[i] ^ mask[i % 4];
  const wire = new Uint8Array(header.length + 4 + plen);
  wire.set(header, 0);
  wire.set(mask, header.length);
  wire.set(masked, header.length + 4);
  return __net_entry_write_all(entry.id, wire) !== null;
}
function __http_ws_write(h, opcode, dataPtr, dataLen) {
  const entry = __http_ws.get(Math.trunc(h));
  if (!entry) return 2;
  try {
    opcode = Math.trunc(opcode) & 0x0F;
    dataLen = Math.trunc(dataLen);
    if (dataLen < 0) return 2;
    const payload = dataLen === 0
      ? new Uint8Array(0) : __http_bytes(dataPtr, dataLen);
    return __http_ws_send_frame(entry, opcode, payload) ? 0 : 2;
  } catch (e) { return 2; }
}
function __http_ws_write_v2(h, opcode, dataPtr, dataLen, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u64", 0);
  const entry = __http_ws.get(Math.trunc(h));
  if (!entry) return 5;
  opcode = Math.trunc(opcode);
  dataLen = Math.trunc(dataLen);
  if (opcode !== 1 && opcode !== 2 && opcode !== 9 && opcode !== 10)
    return 5;
  if ((opcode === 9 || opcode === 10) && dataLen > 125) return 4;
  if (dataLen > 0 && Math.trunc(dataPtr) === 0) return 5;
  if (dataLen < 0) return 6;
  try {
    const payload = dataLen === 0
      ? new Uint8Array(0) : __http_bytes(dataPtr, dataLen);
    if (!__http_ws_send_frame(entry, opcode, payload)) return 6;
    __store(out, "u64", dataLen);
    return 0;
  } catch (e) { return 6; }
}
function __http_ws_read(h, maxLen, outOp, outPtr, outLen, v2) {
  const entry = __http_ws.get(Math.trunc(h));
  if (!entry) return v2 ? 5 : 2;
  if (Math.trunc(outOp) === 0 || Math.trunc(outPtr) === 0
      || Math.trunc(outLen) === 0)
    return v2 ? 5 : 2;
  maxLen = Math.trunc(maxLen);
  const readExact = function (n) {
    while (entry.buf.length < n) {
      const chunk = __net_entry_read(entry.id, 8192);
      if (chunk === null || chunk.length === 0)
        throw new Error("sa-js: ws eof");
      const grown = new Uint8Array(entry.buf.length + chunk.length);
      grown.set(entry.buf, 0);
      grown.set(chunk, entry.buf.length);
      entry.buf = grown;
    }
    const out = entry.buf.subarray(0, n);
    entry.buf = entry.buf.subarray(n);
    return out;
  };
  const deliver = function (op, data) {
    __store(Math.trunc(outOp), "u8", op);
    if (data.length === 0) {
      __store(Math.trunc(outPtr), "ptr", 0);
      __store(Math.trunc(outLen), "u64", 0);
    } else {
      __store(Math.trunc(outPtr), "ptr", __intern(data));
      __store(Math.trunc(outLen), "u64", data.length);
    }
    return 0;
  };
  try {
    let fragOpcode = 0;
    let frag = new Uint8Array(0);
    for (;;) {
      const hdr = readExact(2);
      const b0 = hdr[0];
      const b1 = hdr[1];
      if ((b0 & 0x70) !== 0) throw new Error("sa-js: ws rsv");
      if ((b1 & 0x80) !== 0) throw new Error("sa-js: ws masked");
      const fin = (b0 & 0x80) !== 0;
      const opcode = b0 & 0x0F;
      const plen0 = b1 & 0x7F;
      let plen;
      if (plen0 < 126) {
        plen = plen0;
      } else if (plen0 === 126) {
        const e = readExact(2);
        plen = (e[0] << 8) | e[1];
      } else {
        const e = readExact(8);
        let raw = 0n;
        for (let i = 0; i < 8; i++) raw = (raw << 8n) | BigInt(e[i]);
        if (raw >= (1n << 63n) || raw > BigInt(maxLen))
          throw new Error("sa-js: ws len");
        plen = Number(raw);
      }
      if (plen > maxLen) throw new Error("sa-js: ws len");
      if (opcode >= 8 && (!fin || plen > 125))
        throw new Error("sa-js: ws control");
      const payload = plen === 0 ? new Uint8Array(0) : readExact(plen);
      if (opcode === 9) {
        if (!__http_ws_send_frame(entry, 10, payload))
          throw new Error("sa-js: ws pong");
        continue;
      }
      if (opcode === 10) continue;
      if (opcode === 8) return deliver(opcode, payload);
      if (opcode === 1 || opcode === 2) {
        if (fragOpcode !== 0) throw new Error("sa-js: ws frag");
        if (fin) return deliver(opcode, payload);
        fragOpcode = opcode;
        frag = payload;
        continue;
      }
      if (opcode === 0) {
        if (fragOpcode === 0) throw new Error("sa-js: ws frag");
        const data = new Uint8Array(frag.length + payload.length);
        data.set(frag, 0);
        data.set(payload, frag.length);
        if (data.length > maxLen) throw new Error("sa-js: ws len");
        if (fin) return deliver(fragOpcode, data);
        frag = data;
        continue;
      }
      throw new Error("sa-js: ws opcode");
    }
  } catch (e) { return v2 ? 6 : 2; }
}
function __http_ws_poll_v2(h, interests, timeoutMs, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u32", 0);
  const entry = __http_ws.get(Math.trunc(h));
  if (!entry) return 5;
  interests = Math.trunc(interests);
  timeoutMs = Math.trunc(timeoutMs);
  const wantRead = (interests & 1) !== 0;
  const wantWrite = (interests & 2) !== 0;
  const buffered = entry.buf.length > 0;
  const timeout = (timeoutMs <= 0 || (wantRead && buffered))
    ? 0 : timeoutMs;
  let events = 0;
  if (wantRead && buffered && !wantWrite) {
    events = 1;
  } else {
    const resp = __net_cmd("poll " + entry.id + " "
      + ((wantRead && !buffered ? 1 : 0) | (wantWrite ? 2 : 0))
      + " " + timeout);
    if (!resp || !resp.startsWith("ok ")) return 6;
    const raw = parseInt(resp.split(" ")[1], 10) || 0;
    events = (wantRead && (buffered || (raw & 1) !== 0) ? 1 : 0)
      | (wantWrite && (raw & 2) !== 0 ? 2 : 0);
  }
  __store(out, "u32", events);
  return events === 0 && timeoutMs > 0 ? 3 : 0;
}
function __http_ws_close_v2(h, code, reasonPtr, reasonLen) {
  const entry = __http_ws.get(Math.trunc(h));
  if (!entry) return 5;
  code = Math.trunc(code);
  reasonLen = Math.trunc(reasonLen);
  if (reasonLen > 123) return 4;
  if (!((code >= 1000 && code <= 1014 && code !== 1004
         && code !== 1005 && code !== 1006)
        || (code >= 3000 && code <= 4999)))
    return 5;
  if (reasonLen > 0 && Math.trunc(reasonPtr) === 0) return 5;
  if (reasonLen < -2) return 6;
  try {
    const reason = reasonLen <= 0
      ? new Uint8Array(0) : __http_bytes(reasonPtr, reasonLen);
    const full = new Uint8Array(2 + reason.length);
    full[0] = (code >> 8) & 255;
    full[1] = code & 255;
    full.set(reason, 2);
    const payload = full.subarray(0, Math.max(0, 2 + reasonLen));
    return __http_ws_send_frame(entry, 8, payload) ? 0 : 6;
  } catch (e) { return 6; }
}
function __http_ws_free(h, v2) {
  h = Math.trunc(h);
  const entry = __http_ws.get(h);
  if (!entry) return v2 ? 5 : 2;
  __http_ws.delete(h);
  __net_cmd("close " + entry.id);
  return 0;
}

/* Ws_client real surface (sa_std_ws_client_supported/
   connect/add_ca_file/send_text/send_binary/ping/recv/
   close), mirroring the interpreter on the same
   __http_ws table and __next_handle counter as the http
   websocket client: supported stores 1 (null out -22);
   connect zeroes the out slot first (null out -22),
   a null url or nonpositive length -22, a scheme other
   than ws/wss -22, every connect/handshake failure -5
   (wss needs the interpreter's TLS stack and fails
   here where it would succeed, disclosed, as with the
   http websocket client); add_ca_file requires a
   non-null pointer and positive length and an existing
   path (relative paths and junk contents accepted),
   appending to the shared TLS global CA list, else
   -22; send_text/send_binary/ping report unknown
   handles -22 before argument validation, a negative
   length or a null data pointer with positive length
   -22, a ping payload over 125 bytes -22, send
   failures -5, frames always masked; recv reports a
   null out slot -22 before zeroing either slot, zeroes
   both, unknown handles -22, reassembles fragmented
   text/binary, answers ping with pong, skips pong,
   delivers close as opcode 8 with an empty buffer,
   payloads into ws_client probe buffers from the
   shared 1000000 counter, RSV bits, masked server
   frames, fragmented or oversized control frames,
   127-length payloads over 16MiB, stray continuations,
   data frames mid-fragment and unknown opcodes all
   -5; close reports unknown handles -22, masks the
   code to 16 bits, sends the close frame only when
   code+reason fits 125 bytes (a null reason pointer
   with positive length sends nothing), removes the
   handle and closes the socket, always returning 0
   for a known handle; none of the family touches
   sa_std_last_error.  Sockets live in the net
   supervisor; without python3 connects fail -5 where
   the interpreter would succeed. */
function __ws_client_supported(out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u32", 1);
  return 0;
}
function __ws_client_connect(urlPtr, urlLen, out) {
  out = Math.trunc(out);
  if (out === 0) return -22;
  __store(out, "u64", 0);
  urlLen = Math.trunc(urlLen);
  if (urlLen <= 0 || Math.trunc(urlPtr) === 0) return -22;
  let urlBytes;
  try { urlBytes = __http_bytes(urlPtr, urlLen); }
  catch (e) { return -5; }
  const url = __http_latin1(urlBytes);
  if (!url.startsWith("ws://") && !url.startsWith("wss://"))
    return -22;
  const h = __http_ws_connect(urlBytes, [], null);
  if (h === null) return -5;
  __store(out, "u64", h);
  return 0;
}
function __ws_client_add_ca_file(ptr, len) {
  ptr = Math.trunc(ptr);
  len = Math.trunc(len);
  if (len <= 0 || ptr === 0) return -22;
  let path;
  try { path = __latin1(__bytes(ptr, len)); }
  catch (e) { return -22; }
  const fs = __node_fs();
  if (!fs || !fs.existsSync(path)) return -22;
  __tls_global_ca.push(path);
  return 0;
}
function __ws_client_send(h, opcode, dataPtr, dataLen) {
  const entry = __http_ws.get(Math.trunc(h));
  if (!entry) return -22;
  dataLen = Math.trunc(dataLen);
  if (dataLen < 0 || (dataLen > 0 && Math.trunc(dataPtr) === 0))
    return -22;
  if (opcode === 9 && dataLen > 125) return -22;
  try {
    const payload = dataLen === 0
      ? new Uint8Array(0) : __http_bytes(dataPtr, dataLen);
    return __http_ws_send_frame(entry, opcode, payload) ? 0 : -5;
  } catch (e) { return -5; }
}
function __ws_client_recv(h, outOp, outBuf) {
  outOp = Math.trunc(outOp);
  outBuf = Math.trunc(outBuf);
  if (outOp === 0 || outBuf === 0) return -22;
  __store(outOp, "u32", 0);
  __store(outBuf, "u64", 0);
  const entry = __http_ws.get(Math.trunc(h));
  if (!entry) return -22;
  const readExact = function (n) {
    while (entry.buf.length < n) {
      const chunk = __net_entry_read(entry.id, 8192);
      if (chunk === null || chunk.length === 0)
        throw new Error("sa-js: ws eof");
      const grown = new Uint8Array(entry.buf.length + chunk.length);
      grown.set(entry.buf, 0);
      grown.set(chunk, entry.buf.length);
      entry.buf = grown;
    }
    const out = entry.buf.subarray(0, n);
    entry.buf = entry.buf.subarray(n);
    return out;
  };
  const deliver = function (op, data) {
    __store(outOp, "u32", op);
    const bh = __fs_next++;
    __ws_client_probe.set(bh, new Uint8Array(data));
    __store(outBuf, "u64", bh);
    return 0;
  };
  try {
    let fragOpcode = 0;
    let frag = new Uint8Array(0);
    for (;;) {
      const hdr = readExact(2);
      const b0 = hdr[0];
      const b1 = hdr[1];
      if ((b0 & 0x70) !== 0) throw new Error("sa-js: ws rsv");
      if ((b1 & 0x80) !== 0) throw new Error("sa-js: ws masked");
      const fin = (b0 & 0x80) !== 0;
      const opcode = b0 & 0x0F;
      const plen0 = b1 & 0x7F;
      let plen;
      if (plen0 < 126) {
        plen = plen0;
      } else if (plen0 === 126) {
        const e = readExact(2);
        plen = (e[0] << 8) | e[1];
      } else {
        const e = readExact(8);
        let raw = 0n;
        for (let i = 0; i < 8; i++) raw = (raw << 8n) | BigInt(e[i]);
        if (raw >= (1n << 63n) || raw > 16777216n)
          throw new Error("sa-js: ws len");
        plen = Number(raw);
      }
      if (opcode >= 8 && (!fin || plen > 125))
        throw new Error("sa-js: ws control");
      const payload = plen === 0 ? new Uint8Array(0) : readExact(plen);
      if (opcode === 9) {
        if (!__http_ws_send_frame(entry, 10, payload))
          throw new Error("sa-js: ws pong");
        continue;
      }
      if (opcode === 10) continue;
      if (opcode === 8) return deliver(8, new Uint8Array(0));
      if (opcode === 1 || opcode === 2) {
        if (fragOpcode !== 0) throw new Error("sa-js: ws frag");
        if (fin) return deliver(opcode, payload);
        fragOpcode = opcode;
        frag = payload;
        continue;
      }
      if (opcode === 0) {
        if (fragOpcode === 0) throw new Error("sa-js: ws frag");
        const data = new Uint8Array(frag.length + payload.length);
        data.set(frag, 0);
        data.set(payload, frag.length);
        if (fin) return deliver(fragOpcode, data);
        frag = data;
        continue;
      }
      throw new Error("sa-js: ws opcode");
    }
  } catch (e) { return -5; }
}
function __ws_client_close(h, code, reasonPtr, reasonLen) {
  h = Math.trunc(h);
  const entry = __http_ws.get(h);
  if (!entry) return -22;
  code = Math.trunc(code) & 0xFFFF;
  reasonLen = Math.trunc(reasonLen);
  try {
    const reason = reasonLen <= 0
      ? new Uint8Array(0) : __http_bytes(reasonPtr, reasonLen);
    const payload = new Uint8Array(2 + reason.length);
    payload[0] = (code >> 8) & 255;
    payload[1] = code & 255;
    payload.set(reason, 2);
    if (payload.length <= 125)
      __http_ws_send_frame(entry, 8, payload);
  } catch (e) {}
  __http_ws.delete(h);
  __net_cmd("close " + entry.id);
  return 0;
}

/* Http server core (sa_http_server_new/start/accept,
   req_get_method/path/header/body, req_free,
   resp_new/resp_stream_new, resp_set_content_type,
   resp_stream_write/flush/end, resp_send,
   resp_free/resp_stream_free, server_free,
   set_max_body_bytes, stop_serving, serve_threaded and
   the v2 spellings new_v2/start_v2/accept_v2/
   try_ready_v2/req_get_target_v2/req_get_query_v2/
   req_free_v2/resp_new_v2/resp_stream_new_v2/
   resp_add_header_v2/resp_stream_add_header_v2/
   resp_send_head_v2/resp_stream_write_v2/
   resp_stream_flush_v2/resp_stream_end_v2/resp_send_v2/
   resp_free_v2/resp_stream_free_v2/hist_v2/
   hist_reset_v2/free_v2/req_peer_addr_v2/
   resp_send_file_v2, plus the server websocket family
   websocket_upgrade/read/write/free and
   websocket_upgrade_v2/read_v2/write_v2/poll_v2/
   close_v2/free_v2), mirroring the interpreter:
   handles from the shared __next_handle counter
   (100000), start resolving the host as an ipv4 literal
   or the first gethostbyname address (v2 empty/null
   host 5 before the lookup, unknown server 5/2, bind
   failure 6/2, the port wrapping modulo 65536,
   SO_REUSEADDR, backlog 16, a restart replacing the
   listener and leaking the old one), accept v1 blocking
   and v2 selecting with the timeout (null out 5,
   try_ready timeout 0 is 5 and otherwise polling once,
   not ready 1 for try_ready/timeout 0 and 3 otherwise,
   unknown or unstarted 5/2, the out slot zeroed first
   for v2), the request head read to the blank line and
   the body by chunked (a transfer-encoding value
   containing c) or content-length, leftover bytes
   discarded, method/target/path split as the
   interpreter does, max_body_bytes recorded but never
   enforced; request getters 2 unknown (target/query v2
   zeroing both slots first, null slot 5), header lookup
   case-insensitive first match; resp/stream_new v2
   status outside 100..599 or null out 5 zeroing the
   slot, unknown request 5/2; add_header_v2 token/value
   validation (content-type folded into the ct slot,
   content-length/connection/transfer-encoding 5,
   sent/ended 2, unknown 5); stream_write buffering
   (v2 over 16MiB 4, null data positive length 5),
   flush sending the head (chunked transfer-encoding
   only for stream responses) and any buffered chunk,
   end/send/send_head/send_file closing the socket,
   flush/end/send failures 2 in both spellings and
   send_head/send_file 6, send_file seeking the raw fd
   first (the fd offset itself is not moved here),
   a short file 6 with the sent count stored;
   hist_v2 always 0, hist_reset_v2 0 known / 5 unknown,
   free closing the listener, stop_serving shutting it
   down, serve_threaded the synchronous accept loop
   calling the handler inline until max_requests (0
   unlimited) or stop_serving, 2 unknown/unstarted/bad
   handler/accept failure; websocket upgrade needing
   Upgrade: websocket, a Connection upgrade token, a
   24-char base64 key decoding to 16 bytes and version
   13 (failure 5/2, the request handle consumed on
   success), read requiring masked frames (ping
   answered with an unmasked pong, pong skipped, close
   delivered and marking closed, fragmentation
   reassembled, oversize 4 v2 / 2 v1, frame violations
   5 v2 / 2 v1, EOF and closed 2, v2 slots zeroed
   first), write unmasked with the opcode to four bits
   (v2 null out 5 zeroing it, oversize 4, null data 5,
   negative length and send failure 6, closed 2),
   poll_v2 closed storing events 4 at 2, interests
   validation after the closed check, buffered bytes
   readable, zero events 1 at timeout 0 and 3 above,
   close_v2 reason length before code validation with a
   negative reason length sending the bare code, free
   closing the socket (2/5 unknown).  None of the
   family touches sa_std_last_error; sockets live in
   the net supervisor, without python3 start/accept
   fail where the interpreter would succeed. */
const __hsrv_servers = new Map();
const __hsrv_reqs = new Map();
const __hsrv_resps = new Map();
const __hsrv_ws = new Map();
function __hsrv_reason(status) {
  switch (status) {
    case 200: return "OK";
    case 201: return "Created";
    case 204: return "No Content";
    case 301: return "Moved Permanently";
    case 302: return "Found";
    case 400: return "Bad Request";
    case 403: return "Forbidden";
    case 404: return "Not Found";
    case 500: return "Internal Server Error";
    default: return "";
  }
}
function __hsrv_new(out, v2) {
  out = Math.trunc(out);
  if (v2 && out === 0) return 5;
  const h = __next_handle++;
  __hsrv_servers.set(h, { id: null, maxBody: 2097152, stopped: false });
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", h);
  return 0;
}
function __hsrv_start(h, hostPtr, hostLen, port, v2) {
  hostPtr = Math.trunc(hostPtr);
  hostLen = Math.trunc(hostLen);
  const hostBytes = hostLen <= 0 ? new Uint8Array(0)
    : __http_bytes(hostPtr, hostLen);
  if (v2 && (hostLen === 0 || hostPtr === 0)) return 5;
  const srv = __hsrv_servers.get(Math.trunc(h));
  if (!srv) return v2 ? 5 : 2;
  const host = __http_latin1(hostBytes);
  let ip = null;
  const lit = __parse_ipv4(host);
  if (lit) ip = lit.join(".");
  else if (host !== "") {
    const out = __net_dns(1, hostBytes, 0);
    if (out) ip = out.split(" ")[0];
  }
  if (!ip) return v2 ? 6 : 2;
  const resp = __net_cmd("listen 4 "
    + __pty_b64(__encoder.encode(ip)) + " "
    + (Math.trunc(port) & 0xFFFF) + " 0 16");
  if (!resp || !resp.startsWith("ok ")) return v2 ? 6 : 2;
  srv.id = parseInt(resp.split(" ")[1], 10);
  return 0;
}
function __hsrv_read_request(id) {
  let acc = "";
  let hdrEnd = -1;
  while (hdrEnd < 0) {
    const chunk = __net_entry_read(id, 8192);
    if (chunk === null || chunk.length === 0)
      throw new Error("sa-js: hsrv eof");
    acc += __http_latin1(chunk);
    hdrEnd = acc.indexOf("\r\n\r\n");
  }
  const bodyOff = hdrEnd + 4;
  const hdrText = acc.substring(0, bodyOff - 4);
  const lines = hdrText.split("\n");
  const reqLine = lines.length > 0 ? lines[0] : "";
  const parts = __http_trim(reqLine).split(" ")
    .filter(function (x) { return x !== ""; });
  const method = parts.length > 0 ? parts[0] : "";
  const target = parts.length > 1 ? parts[1] : "/";
  const qi = target.indexOf("?");
  const path = qi >= 0 ? target.substring(0, qi) : target;
  const hdrs = __http_header_list(hdrText);
  const te = __http_lookup(hdrs, "transfer-encoding");
  const chunked = te !== null && te.toLowerCase().indexOf("c") >= 0;
  let clen = 0;
  if (!chunked) {
    const v = __http_lookup(hdrs, "content-length");
    if (v !== null) {
      const p = __http_parse_int(__http_trim(v));
      clen = p === null ? 0 : p;
    }
  }
  let body = "";
  if (chunked || clen > 0) {
    for (;;) {
      let complete;
      if (chunked) {
        try {
          __http_chunked_decode(acc, bodyOff);
          complete = true;
        } catch (e) { complete = false; }
      } else {
        complete = acc.length - bodyOff >= clen;
      }
      if (complete) break;
      const chunk = __net_entry_read(id, 8192);
      if (chunk === null || chunk.length === 0)
        throw new Error("sa-js: hsrv eof");
      acc += __http_latin1(chunk);
    }
    body = chunked ? __http_chunked_decode(acc, bodyOff)
      : acc.substring(bodyOff, bodyOff + clen);
  }
  const rh = __next_handle++;
  __hsrv_reqs.set(rh, {
    id: id, method: method, path: path, target: target,
    headers: hdrs, body: __http_latin1_bytes(body)
  });
  return rh;
}
function __hsrv_accept_conn(srv) {
  const resp = __net_cmd("accept " + srv.id);
  if (!resp || !resp.startsWith("ok "))
    throw new Error("sa-js: hsrv accept");
  const id = parseInt(resp.split(" ")[1], 10);
  return __hsrv_read_request(id);
}
function __hsrv_accept(h, timeoutMs, out, mode) {
  const v2 = mode !== 0;
  out = Math.trunc(out);
  timeoutMs = Math.trunc(timeoutMs);
  if (v2 && out === 0) return 5;
  if (mode === 2 && timeoutMs === 0) return 5;
  if (v2) __store(out, "u64", 0);
  const srv = __hsrv_servers.get(Math.trunc(h));
  if (!srv || srv.id === null) return v2 ? 5 : 2;
  if (v2) {
    const wait = mode === 2 ? 0 : timeoutMs;
    let ready = false;
    if (wait >= 0) {
      const resp = __net_cmd("poll " + srv.id + " 1 " + wait);
      if (resp && resp.startsWith("ok "))
        ready = (parseInt(resp.split(" ")[1], 10) & 1) !== 0;
    }
    if (!ready) return (mode === 2 || timeoutMs === 0) ? 1 : 3;
  }
  try {
    const rh = __hsrv_accept_conn(srv);
    if (out === 0) throw new Error("sa-js: store to non-pointer");
    __store(out, "u64", rh);
    return 0;
  } catch (e) {
    if (e && /store to non-pointer/.test(e.message)) throw e;
    return v2 ? 6 : 2;
  }
}
function __hsrv_req_slice(h, outPtr, outLen, pick) {
  const r = __hsrv_reqs.get(Math.trunc(h));
  if (!r) return 2;
  const bytes = pick(r);
  outPtr = Math.trunc(outPtr);
  outLen = Math.trunc(outLen);
  if (outPtr === 0 || outLen === 0)
    throw new Error("sa-js: store to non-pointer");
  __store(outPtr, "ptr", __intern(bytes));
  __store(outLen, "u64", bytes.length);
  return 0;
}
function __hsrv_req_target(h, outPtr, outLen, query) {
  outPtr = Math.trunc(outPtr);
  outLen = Math.trunc(outLen);
  if (outPtr === 0 || outLen === 0) return 5;
  __store(outPtr, "u64", 0);
  __store(outLen, "u64", 0);
  const r = __hsrv_reqs.get(Math.trunc(h));
  if (!r) return 5;
  let v = r.target;
  if (query) {
    const qi = v.indexOf("?");
    v = qi >= 0 ? v.substring(qi + 1) : "";
  }
  const bytes = __http_latin1_bytes(v);
  __store(outPtr, "ptr", __intern(bytes));
  __store(outLen, "u64", bytes.length);
  return 0;
}
function __hsrv_req_header(h, kPtr, kLen, outPtr, outLen) {
  const key = __http_latin1(__http_bytes(kPtr, kLen));
  const r = __hsrv_reqs.get(Math.trunc(h));
  if (!r) return 2;
  const v = __http_lookup(r.headers, key);
  if (v === null) return 2;
  outPtr = Math.trunc(outPtr);
  outLen = Math.trunc(outLen);
  if (outPtr === 0 || outLen === 0)
    throw new Error("sa-js: store to non-pointer");
  const bytes = __http_latin1_bytes(v);
  __store(outPtr, "ptr", __intern(bytes));
  __store(outLen, "u64", bytes.length);
  return 0;
}
function __hsrv_req_free(h, v2) {
  h = Math.trunc(h);
  if (__hsrv_reqs.has(h)) {
    __hsrv_reqs.delete(h);
    return 0;
  }
  return v2 ? 5 : 2;
}
function __hsrv_resp_new(reqH, status, out, chunked, v2) {
  status = Math.trunc(status);
  out = Math.trunc(out);
  if (v2 && (status < 100 || status > 599 || out === 0)) return 5;
  if (v2) __store(out, "u64", 0);
  const r = __hsrv_reqs.get(Math.trunc(reqH));
  if (!r) return v2 ? 5 : 2;
  const rh = __next_handle++;
  __hsrv_resps.set(rh, {
    id: r.id, status: status, chunked: chunked, sent: false,
    buf: new Uint8Array(0), ended: false, ct: null, headers: []
  });
  if (out === 0) throw new Error("sa-js: store to non-pointer");
  __store(out, "u64", rh);
  return 0;
}
function __hsrv_resp_add_header(h, nPtr, nLen, vPtr, vLen) {
  nLen = Math.trunc(nLen);
  vLen = Math.trunc(vLen);
  if (nLen === 0 || Math.trunc(nPtr) === 0
      || (vLen > 0 && Math.trunc(vPtr) === 0))
    return 5;
  const r = __hsrv_resps.get(Math.trunc(h));
  if (!r) return 5;
  if (r.sent || r.ended) return 2;
  const hn = __http_latin1(__http_bytes(nPtr, nLen));
  const hv = vLen > 0 ? __http_latin1(__http_bytes(vPtr, vLen)) : "";
  const tokenOk = hn.length > 0
    && /^[A-Za-z0-9!#$%&'*+\-.^_`|~]+$/.test(hn);
  let valueOk = true;
  for (let i = 0; i < hv.length; i++) {
    const c = hv.charCodeAt(i);
    if (!(c === 9 || (c >= 32 && c !== 127))) valueOk = false;
  }
  if (!tokenOk || !valueOk) return 5;
  const lower = hn.toLowerCase();
  if (lower === "content-type") {
    r.ct = hv;
    return 0;
  }
  if (lower === "content-length" || lower === "connection"
      || lower === "transfer-encoding")
    return 5;
  r.headers.push([hn, hv]);
  return 0;
}
function __hsrv_head(r, extra) {
  let ctLine = r.ct !== null ? "Content-Type: " + r.ct + "\r\n" : "";
  for (const pair of r.headers)
    ctLine += pair[0] + ": " + pair[1] + "\r\n";
  return __http_latin1_bytes(
    "HTTP/1.1 " + r.status + " " + __hsrv_reason(r.status)
    + "\r\n" + ctLine + extra + "Connection: close\r\n\r\n");
}
function __hsrv_close_conn(r) {
  __net_cmd("close " + r.id);
}
function __hsrv_resp_send_head(h, clen) {
  const r = __hsrv_resps.get(Math.trunc(h));
  if (!r) return 5;
  if (r.ended || r.sent) return 2;
  const head = __hsrv_head(r,
    "Content-Length: " + Math.trunc(clen) + "\r\n");
  if (__net_entry_write_all(r.id, head) === null) return 6;
  r.sent = true;
  r.ended = true;
  __hsrv_close_conn(r);
  return 0;
}
function __hsrv_resp_set_ct(h, ptr, len) {
  const r = __hsrv_resps.get(Math.trunc(h));
  if (!r) return 2;
  r.ct = __http_latin1(__http_bytes(ptr, len));
  return 0;
}
function __hsrv_resp_stream_write(h, ptr, len, v2) {
  len = Math.trunc(len);
  if (v2 && len > 16777216) return 4;
  if (v2 && len > 0 && Math.trunc(ptr) === 0) return 5;
  const r = __hsrv_resps.get(Math.trunc(h));
  if (!r) return v2 ? 5 : 2;
  if (r.ended) return 2;
  if (len > 0) {
    const data = __http_bytes(ptr, len);
    const grown = new Uint8Array(r.buf.length + data.length);
    grown.set(r.buf, 0);
    grown.set(data, r.buf.length);
    r.buf = grown;
  }
  return 0;
}
function __hsrv_resp_stream_flush(h, v2) {
  const r = __hsrv_resps.get(Math.trunc(h));
  if (!r) return v2 ? 5 : 2;
  if (r.ended) return 2;
  if (!r.sent) {
    const head = __hsrv_head(r,
      r.chunked ? "Transfer-Encoding: chunked\r\n" : "");
    if (__net_entry_write_all(r.id, head) === null) return 2;
    r.sent = true;
  }
  if (r.chunked && r.buf.length > 0) {
    const frame = __http_latin1_bytes(
      r.buf.length.toString(16) + "\r\n");
    const tail = __http_latin1_bytes("\r\n");
    if (__net_entry_write_all(r.id, frame) === null
        || __net_entry_write_all(r.id, r.buf) === null
        || __net_entry_write_all(r.id, tail) === null)
      return 2;
    r.buf = new Uint8Array(0);
  }
  return 0;
}
function __hsrv_resp_stream_end(h, v2) {
  const r = __hsrv_resps.get(Math.trunc(h));
  if (!r) return v2 ? 5 : 2;
  if (r.ended) return 2;
  if (!r.sent) {
    const head = __hsrv_head(r, r.chunked
      ? "Transfer-Encoding: chunked\r\n"
      : "Content-Length: " + r.buf.length + "\r\n");
    if (__net_entry_write_all(r.id, head) === null) return 2;
    r.sent = true;
  }
  if (r.chunked) {
    if (r.buf.length > 0) {
      const frame = __http_latin1_bytes(
        r.buf.length.toString(16) + "\r\n");
      const tail = __http_latin1_bytes("\r\n");
      if (__net_entry_write_all(r.id, frame) === null
          || __net_entry_write_all(r.id, r.buf) === null
          || __net_entry_write_all(r.id, tail) === null)
        return 2;
    }
    if (__net_entry_write_all(r.id,
          __http_latin1_bytes("0\r\n\r\n")) === null)
      return 2;
  } else if (r.buf.length > 0) {
    if (__net_entry_write_all(r.id, r.buf) === null) return 2;
  }
  r.ended = true;
  __hsrv_close_conn(r);
  return 0;
}
function __hsrv_resp_send(h, ptr, len, v2) {
  const r = __hsrv_resps.get(Math.trunc(h));
  if (!r) return v2 ? 5 : 2;
  if (r.ended) return 2;
  len = Math.trunc(len);
  if (len > 0 && Math.trunc(ptr) === 0) return 2;
  const body = len > 0 ? __http_bytes(ptr, len) : new Uint8Array(0);
  const head = __hsrv_head(r,
    "Content-Length: " + body.length + "\r\n");
  if (__net_entry_write_all(r.id, head) === null) return 2;
  if (__net_entry_write_all(r.id, body) === null) return 2;
  r.ended = true;
  __hsrv_close_conn(r);
  return 0;
}
function __hsrv_resp_free(h, v2) {
  h = Math.trunc(h);
  if (__hsrv_resps.has(h)) {
    __hsrv_resps.delete(h);
    return 0;
  }
  return v2 ? 5 : 2;
}
function __hsrv_hist_reset(h) {
  return __hsrv_servers.has(Math.trunc(h)) ? 0 : 5;
}
function __hsrv_free(h, v2) {
  h = Math.trunc(h);
  const srv = __hsrv_servers.get(h);
  if (!srv) return v2 ? 5 : 2;
  __hsrv_servers.delete(h);
  if (srv.id !== null) __net_cmd("close " + srv.id);
  return 0;
}
function __hsrv_set_max_body(h, maxBytes) {
  const srv = __hsrv_servers.get(Math.trunc(h));
  if (!srv) return 2;
  maxBytes = Math.trunc(maxBytes);
  if (maxBytes <= 0 || maxBytes > 1073741824) return 2;
  srv.maxBody = maxBytes;
  return 0;
}
function __hsrv_stop_serving(h) {
  const srv = __hsrv_servers.get(Math.trunc(h));
  if (!srv) return 2;
  srv.stopped = true;
  if (srv.id !== null) __net_cmd("xshutdown " + srv.id + " 2");
  return 0;
}
function __hsrv_serve_threaded(h, handler, ctx, maxRequests) {
  const srv = __hsrv_servers.get(Math.trunc(h));
  const fn = __fns[Math.trunc(handler) - 1];
  if (!srv || !fn) return 2;
  if (srv.id === null) return 2;
  maxRequests = Math.trunc(maxRequests);
  let served = 0;
  let failed = false;
  while (!failed && !srv.stopped
         && (maxRequests === 0 || served < maxRequests)) {
    try {
      const rh = __hsrv_accept_conn(srv);
      served++;
      fn(rh, ctx);
    } catch (e) {
      if (!srv.stopped) failed = true;
    }
  }
  return failed ? 2 : 0;
}
function __hsrv_req_peer_addr(h, buf, cap, outLen, outPort) {
  outLen = Math.trunc(outLen);
  outPort = Math.trunc(outPort);
  cap = Math.trunc(cap);
  if (outLen === 0 || outPort === 0) return 5;
  __store(outLen, "u64", 0);
  __store(outPort, "u32", 0);
  if (cap > 0 && Math.trunc(buf) === 0) return 5;
  const r = __hsrv_reqs.get(Math.trunc(h));
  if (!r) return 5;
  const resp = __net_cmd("addr " + r.id + " 1");
  if (!resp || !resp.startsWith("ok ")) return 6;
  const parts = resp.split(" ");
  const text = __http_latin1(
    Buffer.from(parts[2] || "", "base64"));
  const bytes = __http_latin1_bytes(text);
  __store(outPort, "u32", parseInt(parts[3], 10) || 0);
  __store(outLen, "u64", bytes.length);
  if (cap < bytes.length) return 4;
  if (bytes.length > 0) {
    try { __mem.set(bytes, Math.trunc(buf)); }
    catch (e) { return 6; }
  }
  return 0;
}
function __hsrv_resp_send_file(h, fileFd, offset, count, outSent) {
  outSent = Math.trunc(outSent);
  if (outSent === 0) return 5;
  __store(outSent, "u64", 0);
  fileFd = Math.trunc(fileFd);
  offset = Math.trunc(offset);
  count = Math.trunc(count);
  if (fileFd < 0 || fileFd > 2147483647) return 5;
  const r = __hsrv_resps.get(Math.trunc(h));
  if (!r) return 5;
  if (r.ended || r.sent) return 2;
  const fs = __node_fs();
  if (!fs) return 6;
  if (offset < 0) return 6;
  try { fs.fstatSync(fileFd); } catch (e) { return 6; }
  if (__net_synth.has(fileFd)) return 6;
  const head = __hsrv_head(r, "Content-Length: " + count + "\r\n");
  if (__net_entry_write_all(r.id, head) === null) return 6;
  r.sent = true;
  let remaining = count;
  let sent = 0;
  let pos = offset;
  while (remaining > 0) {
    const want = Math.min(8192, remaining);
    const buf = Buffer.alloc(want);
    let n;
    try {
      n = fs.readSync(fileFd, buf, 0, want, pos);
    } catch (e) { return 6; }
    if (n === 0) break;
    if (__net_entry_write_all(r.id, buf.subarray(0, n)) === null)
      return 6;
    sent += n;
    pos += n;
    remaining -= n;
  }
  __store(outSent, "u64", sent);
  r.ended = true;
  __hsrv_close_conn(r);
  return sent !== count ? 6 : 0;
}
function __hsrv_ws_key_ok(key) {
  if (key.length !== 24) return false;
  let bytes = 0;
  for (let i = 0; i < 24; i += 4) {
    const c0 = key[i];
    const c1 = key[i + 1];
    const c2 = key[i + 2];
    const c3 = key[i + 3];
    const val = function (c) {
      return /[A-Za-z0-9+/]/.test(c);
    };
    if (!val(c0) || !val(c1)) return false;
    if (c2 !== "=" && !val(c2)) return false;
    if (c3 !== "=" && !val(c3)) return false;
    bytes += 1;
    if (c2 !== "=") bytes += 1;
    if (c3 !== "=") bytes += 1;
  }
  return bytes === 16;
}
function __hsrv_ws_upgrade(reqH, out, v2) {
  out = Math.trunc(out);
  const fail = v2 ? 5 : 2;
  if (out === 0) return fail;
  if (v2) __store(out, "u64", 0);
  const r = __hsrv_reqs.get(Math.trunc(reqH));
  if (!r) return fail;
  const get = function (name) {
    const v = __http_lookup(r.headers, name);
    return v === null ? null : __http_trim(v);
  };
  const upgrade = get("upgrade");
  const connection = get("connection");
  const key = get("sec-websocket-key");
  const upgradeOk = upgrade !== null
    && upgrade.toLowerCase() === "websocket";
  const connOk = connection !== null && connection.split(",")
    .some(function (t) {
      return __http_trim(t).toLowerCase() === "upgrade";
    });
  const keyOk = key !== null && __hsrv_ws_key_ok(key);
  const versionOk = get("sec-websocket-version") === "13";
  if (!(upgradeOk && connOk && keyOk && versionOk)) return fail;
  const crypto = __node_crypto();
  if (!crypto) return v2 ? 6 : 2;
  const accept = crypto.createHash("sha1")
    .update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
    .digest("base64");
  const wire = __http_latin1_bytes(
    "HTTP/1.1 101 Switching Protocols\r\nupgrade: websocket\r\n"
    + "connection: Upgrade\r\nsec-websocket-accept: "
    + accept + "\r\n\r\n");
  if (__net_entry_write_all(r.id, wire) === null)
    return v2 ? 6 : 2;
  __hsrv_reqs.delete(Math.trunc(reqH));
  const wh = __next_handle++;
  __hsrv_ws.set(wh, {
    id: r.id, buf: new Uint8Array(0), closed: false
  });
  __store(out, "u64", wh);
  return 0;
}
function __hsrv_ws_send_frame(entry, opcode, payload) {
  const plen = payload.length;
  let header;
  if (plen < 126) {
    header = new Uint8Array([0x80 | opcode, plen]);
  } else if (plen <= 0xFFFF) {
    header = new Uint8Array([0x80 | opcode, 126,
                             (plen >> 8) & 255, plen & 255]);
  } else {
    header = new Uint8Array(10);
    header[0] = 0x80 | opcode;
    header[1] = 127;
    let v = BigInt(plen);
    for (let i = 9; i >= 2; i--) {
      header[i] = Number(v & 255n);
      v >>= 8n;
    }
  }
  const wire = new Uint8Array(header.length + plen);
  wire.set(header, 0);
  wire.set(payload, header.length);
  return __net_entry_write_all(entry.id, wire) !== null;
}
function __hsrv_ws_read(h, maxLen, outOp, outPtr, outLen, v2) {
  outOp = Math.trunc(outOp);
  outPtr = Math.trunc(outPtr);
  outLen = Math.trunc(outLen);
  if (outOp === 0 || outPtr === 0 || outLen === 0)
    return v2 ? 5 : 2;
  if (v2) {
    __store(outOp, "u8", 0);
    __store(outPtr, "u64", 0);
    __store(outLen, "u64", 0);
  }
  const entry = __hsrv_ws.get(Math.trunc(h));
  if (!entry) return v2 ? 5 : 2;
  if (entry.closed) return 2;
  maxLen = Math.min(Math.trunc(maxLen), 16 * 1024 * 1024);
  const readExact = function (n) {
    while (entry.buf.length < n) {
      const chunk = __net_entry_read(entry.id, 8192);
      if (chunk === null || chunk.length === 0)
        throw { hsrv: "eof" };
      const grown = new Uint8Array(entry.buf.length + chunk.length);
      grown.set(entry.buf, 0);
      grown.set(chunk, entry.buf.length);
      entry.buf = grown;
    }
    const out = entry.buf.subarray(0, n);
    entry.buf = entry.buf.subarray(n);
    return out;
  };
  const deliver = function (op, data) {
    if (op === 8) entry.closed = true;
    __store(outOp, "u8", op);
    if (data.length === 0) {
      __store(outPtr, "ptr", 0);
      __store(outLen, "u64", 0);
    } else {
      __store(outPtr, "ptr", __intern(data));
      __store(outLen, "u64", data.length);
    }
    return 0;
  };
  try {
    let fragOpcode = 0;
    let frag = new Uint8Array(0);
    for (;;) {
      const hdr = readExact(2);
      const b0 = hdr[0];
      const b1 = hdr[1];
      if ((b0 & 0x70) !== 0) throw { hsrv: "invalid" };
      if ((b1 & 0x80) === 0) throw { hsrv: "invalid" };
      const fin = (b0 & 0x80) !== 0;
      const opcode = b0 & 0x0F;
      const plen0 = b1 & 0x7F;
      let plen;
      if (plen0 < 126) {
        plen = plen0;
      } else if (plen0 === 126) {
        const e = readExact(2);
        plen = (e[0] << 8) | e[1];
      } else {
        const e = readExact(8);
        let raw = 0n;
        for (let i = 0; i < 8; i++) raw = (raw << 8n) | BigInt(e[i]);
        if (raw >= (1n << 63n) || raw > BigInt(maxLen))
          throw { hsrv: "toolarge" };
        plen = Number(raw);
      }
      if (plen > maxLen) throw { hsrv: "toolarge" };
      if (opcode >= 8 && (!fin || plen > 125))
        throw { hsrv: "invalid" };
      const mask = readExact(4);
      const masked = plen === 0 ? new Uint8Array(0) : readExact(plen);
      const payload = new Uint8Array(plen);
      for (let i = 0; i < plen; i++)
        payload[i] = masked[i] ^ mask[i % 4];
      if (opcode === 9) {
        if (!__hsrv_ws_send_frame(entry, 10, payload))
          throw { hsrv: "eof" };
        continue;
      }
      if (opcode === 10) continue;
      if (opcode === 8) return deliver(opcode, payload);
      if (opcode === 1 || opcode === 2) {
        if (fragOpcode !== 0) throw { hsrv: "invalid" };
        if (fin) return deliver(opcode, payload);
        fragOpcode = opcode;
        frag = payload;
        continue;
      }
      if (opcode === 0) {
        if (fragOpcode === 0) throw { hsrv: "invalid" };
        const data = new Uint8Array(frag.length + payload.length);
        data.set(frag, 0);
        data.set(payload, frag.length);
        if (data.length > maxLen) throw { hsrv: "toolarge" };
        if (fin) return deliver(fragOpcode, data);
        frag = data;
        continue;
      }
      throw { hsrv: "invalid" };
    }
  } catch (e) {
    entry.closed = true;
    if (e && e.hsrv === "toolarge") return v2 ? 4 : 2;
    if (e && e.hsrv === "invalid") return v2 ? 5 : 2;
    return 2;
  }
}
function __hsrv_ws_write(h, opcode, dataPtr, dataLen, out, v2) {
  dataLen = Math.trunc(dataLen);
  if (v2) {
    out = Math.trunc(out);
    if (out === 0) return 5;
    __store(out, "u64", 0);
    if (dataLen > 16 * 1024 * 1024) return 4;
  }
  if (dataLen > 0 && Math.trunc(dataPtr) === 0)
    return v2 ? 5 : 2;
  const entry = __hsrv_ws.get(Math.trunc(h));
  if (!entry) return v2 ? 5 : 2;
  if (entry.closed) return 2;
  if (dataLen < 0) return v2 ? 6 : 2;
  const payload = dataLen === 0
    ? new Uint8Array(0) : __http_bytes(dataPtr, dataLen);
  if (!__hsrv_ws_send_frame(entry, Math.trunc(opcode) & 0x0F,
                            payload))
    return v2 ? 6 : 2;
  if (v2) __store(out, "u64", dataLen);
  return 0;
}
function __hsrv_ws_poll_v2(h, interests, timeoutMs, out) {
  out = Math.trunc(out);
  if (out === 0) return 5;
  __store(out, "u32", 0);
  const entry = __hsrv_ws.get(Math.trunc(h));
  if (!entry) return 5;
  if (entry.closed) {
    __store(out, "u32", 4);
    return 2;
  }
  interests = Math.trunc(interests);
  timeoutMs = Math.trunc(timeoutMs);
  if (interests === 0 || (interests & ~3) !== 0) return 5;
  if ((interests & 1) !== 0 && entry.buf.length > 0) {
    let events = 1;
    if ((interests & 2) !== 0) {
      const resp = __net_cmd("poll " + entry.id + " 2 0");
      if (resp && resp.startsWith("ok ")
          && (parseInt(resp.split(" ")[1], 10) & 2) !== 0)
        events |= 2;
    }
    __store(out, "u32", events);
    return 0;
  }
  if (timeoutMs < 0) return 6;
  const resp = __net_cmd("poll " + entry.id + " " + interests
    + " " + timeoutMs);
  if (!resp || !resp.startsWith("ok ")) return 6;
  const events = parseInt(resp.split(" ")[1], 10) || 0;
  __store(out, "u32", events);
  if (events === 0) return timeoutMs === 0 ? 1 : 3;
  return 0;
}
function __hsrv_ws_close_v2(h, code, reasonPtr, reasonLen) {
  code = Math.trunc(code);
  reasonLen = Math.trunc(reasonLen);
  if (reasonLen > 123) return 4;
  if (reasonLen > 0 && Math.trunc(reasonPtr) === 0) return 5;
  const entry = __hsrv_ws.get(Math.trunc(h));
  if (!entry) return 5;
  if (entry.closed) return 2;
  const codeOk = (code >= 1000 && code <= 1014 && code !== 1004
                  && code !== 1005 && code !== 1006)
    || (code >= 3000 && code <= 4999);
  if (!codeOk) return 5;
  const reason = reasonLen <= 0
    ? new Uint8Array(0) : __http_bytes(reasonPtr, reasonLen);
  const payload = new Uint8Array(2 + reason.length);
  payload[0] = (code >> 8) & 255;
  payload[1] = code & 255;
  payload.set(reason, 2);
  if (!__hsrv_ws_send_frame(entry, 8, payload)) return 6;
  entry.closed = true;
  return 0;
}
function __hsrv_ws_free(h, v2) {
  h = Math.trunc(h);
  const entry = __hsrv_ws.get(h);
  if (!entry) return v2 ? 5 : 2;
  __hsrv_ws.delete(h);
  __net_cmd("close " + entry.id);
  return 0;
}
|js}

type ctx = {
  m : module_;
  const_addr : (string, string) Hashtbl.t; (* const name -> JS expr *)
  text_addr : (string, string) Hashtbl.t;
  mutable text_count : int;
  mutable cur_fallible : bool;
  out : Buffer.t;
}

let emit ctx s = Buffer.add_string ctx.out s

let value_js ctx = function
  | Reg "null" -> "0"
  | Reg r ->
      (match Hashtbl.find_opt ctx.const_addr r with
       | Some e -> e
       | None -> reg_name r)
  | Const_ref name ->
      (match Hashtbl.find_opt ctx.const_addr name with
       | Some e -> e
       | None -> raise (Emit_error ("build-js: unknown @const '" ^ name ^ "'")))
  | Imm n | Imm_u n -> Int64.to_string n
  | Float_lit f ->
      if Float.is_nan f then "NaN"
      else if Float.is_infinite f then (if f > 0.0 then "Infinity" else "-Infinity")
      else Printf.sprintf "%.17g" f
  | Text_lit s ->
      (match Hashtbl.find_opt ctx.text_addr s with
       | Some e -> e
       | None ->
           let name = Printf.sprintf "__text%d" ctx.text_count in
           ctx.text_count <- ctx.text_count + 1;
           Hashtbl.replace ctx.text_addr s name;
           name)

let need_b op = function
  | Some v -> v
  | None ->
      raise (Emit_error ("build-js: op " ^ op_kind_name op ^ " missing operand"))

let op_js ctx dst op a b c target_ty =
  let a = value_js ctx a in
  let b () = value_js ctx (need_b op b) in
  let bits =
    match target_ty with Some t -> prim_type_bits t | None -> 64
  in
  let trunc e =
    if bits >= 64 then e else Printf.sprintf "__trunc(%s, %d)" e bits
  in
  let expr =
    match op with
    | Op_add -> trunc (Printf.sprintf "(%s + %s)" a (b ()))
    | Op_sub -> trunc (Printf.sprintf "(%s - %s)" a (b ()))
    | Op_mul -> trunc (Printf.sprintf "(%s * %s)" a (b ()))
    | Op_sdiv | Op_div -> trunc (Printf.sprintf "__sdiv(%s, %s)" a (b ()))
    | Op_udiv -> trunc (Printf.sprintf "__udiv(%s, %s)" a (b ()))
    | Op_srem | Op_rem -> trunc (Printf.sprintf "__srem(%s, %s)" a (b ()))
    | Op_urem -> trunc (Printf.sprintf "__urem(%s, %s)" a (b ()))
    | Op_neg -> trunc (Printf.sprintf "(-%s)" a)
    | Op_and -> trunc (Printf.sprintf "__band(%s, %s)" a (b ()))
    | Op_or -> trunc (Printf.sprintf "__bor(%s, %s)" a (b ()))
    | Op_xor -> trunc (Printf.sprintf "__bxor(%s, %s)" a (b ()))
    | Op_not -> trunc (Printf.sprintf "__bnot(%s)" a)
    | Op_shl ->
        trunc (Printf.sprintf "(%s * 2 ** (%s & 63))" a (b ()))
    | Op_lshr ->
        Printf.sprintf "Math.floor(__u(%s) / 2 ** (%s & 63))" a (b ())
    | Op_ashr | Op_shr ->
        trunc (Printf.sprintf "Math.floor(%s / 2 ** (%s & 63))" a (b ()))
    | Op_eq -> Printf.sprintf "(%s === %s ? 1 : 0)" a (b ())
    | Op_ne -> Printf.sprintf "(%s !== %s ? 1 : 0)" a (b ())
    | Op_slt | Op_lt -> Printf.sprintf "(%s < %s ? 1 : 0)" a (b ())
    | Op_sle -> Printf.sprintf "(%s <= %s ? 1 : 0)" a (b ())
    | Op_sgt | Op_gt -> Printf.sprintf "(%s > %s ? 1 : 0)" a (b ())
    | Op_sge -> Printf.sprintf "(%s >= %s ? 1 : 0)" a (b ())
    | Op_ult -> Printf.sprintf "(__u(%s) < __u(%s) ? 1 : 0)" a (b ())
    | Op_ule -> Printf.sprintf "(__u(%s) <= __u(%s) ? 1 : 0)" a (b ())
    | Op_ugt -> Printf.sprintf "(__u(%s) > __u(%s) ? 1 : 0)" a (b ())
    | Op_uge -> Printf.sprintf "(__u(%s) >= __u(%s) ? 1 : 0)" a (b ())
    | Op_fadd -> Printf.sprintf "(%s + %s)" a (b ())
    | Op_fsub -> Printf.sprintf "(%s - %s)" a (b ())
    | Op_fmul -> Printf.sprintf "(%s * %s)" a (b ())
    | Op_fdiv -> Printf.sprintf "(%s / %s)" a (b ())
    | Op_fneg -> Printf.sprintf "(-%s)" a
    | Op_fcmp_eq -> Printf.sprintf "(%s === %s ? 1 : 0)" a (b ())
    | Op_fcmp_ne -> Printf.sprintf "(%s !== %s ? 1 : 0)" a (b ())
    | Op_fcmp_lt -> Printf.sprintf "(%s < %s ? 1 : 0)" a (b ())
    | Op_fcmp_le -> Printf.sprintf "(%s <= %s ? 1 : 0)" a (b ())
    | Op_fcmp_gt -> Printf.sprintf "(%s > %s ? 1 : 0)" a (b ())
    | Op_fcmp_ge -> Printf.sprintf "(%s >= %s ? 1 : 0)" a (b ())
    | Op_trunc ->
        let signed =
          match target_ty with
          | Some (I1 | I8 | I16 | I32 | I64) -> true
          | _ -> false
        in
        if signed then Printf.sprintf "__sext(%s, %d)" a bits
        else Printf.sprintf "__trunc(%s, %d)" a bits
    | Op_zext -> a
    | Op_sext -> Printf.sprintf "__sext(%s, %d)" a bits
    | Op_fptosi -> trunc (Printf.sprintf "Math.trunc(%s)" a)
    | Op_sitofp | Op_uitofp | Op_fpext -> a
    | Op_fptrunc ->
        if target_ty = Some F32 then Printf.sprintf "Math.fround(%s)" a else a
    | Op_bitcast -> a
    | Op_ctsel ->
        let cond = a and x = b () in
        let y = value_js ctx (need_b op c) in
        Printf.sprintf "(%s ? %s : %s)" cond x y
    | Op_add_v128 | Op_sub_v128 | Op_mul_v128 | Op_shuffle_v128
    | Op_extract_lane | Op_insert_lane | Op_ctsel_mask ->
        raise
          (Emit_error
             ("build-js: unsupported op " ^ op_kind_name op
              ^ " (SIMD not in the js first segment)"))
  in
  Printf.sprintf "%s = %s;" (reg_name dst) expr

let unsupported body =
  raise
    (Emit_error
       ("build-js: unsupported instruction "
        ^ inst_kind_name (kind_tag body)
        ^ " (not in the js first segment)"))

let call_js ctx dst func args =
  let argv = List.map (fun a -> value_js ctx a.aval) args in
  let arg i =
    match List.nth_opt argv i with
    | Some v -> v
    | None ->
        raise (Emit_error ("build-js: call to " ^ func ^ " missing argument"))
  in
  (* Fallible declarations ([-> ty!]): the value is a [status,
     payload] pair.  Externs whose interpreter form already returns
     a fallible value produce the pair directly (and are unwrapped
     to the payload when declared non-fallible, matching the
     interpreter's [to_int64] view); every other extern result is
     wrapped with status 0, as the interpreter wraps it. *)
  let native_fallible =
    func = "sa_fs_metadata" || func = "sa_fs_metadata_json"
    || func = "sa_fs_read_file" || func = "sa_fs_read_to_string"
    || func = "sa_fs_read_file_base64"
    || func = "sa_fs_read_dir_json" || func = "sa_fs_read_dir_entries"
    || func = "sa_test_fallible_i32_value"
    || func = "sa_net_addr_free"
    || func = "sa_net_unix_addr_free"
    || func = "sa_net_tcp_listener_bind"
    || func = "sa_net_tcp_listener_accept"
    || func = "sa_net_tcp_listener_local_addr"
    || func = "sa_net_tcp_connect"
    || func = "sa_net_tcp_stream_read"
    || func = "sa_net_tcp_stream_write_all"
    || func = "sa_net_tcp_stream_read_exact"
    || func = "sa_net_tcp_stream_close"
    || func = "sa_net_tcp_listener_close"
  in
  let declared_fallible =
    match find_sig ctx.m func with
    | Some s -> s.return_fallible
    | None -> false
  in
  let assign e =
    let e =
      if native_fallible && not declared_fallible then
        Printf.sprintf "(%s)[1]" e
      else if declared_fallible && not native_fallible then
        Printf.sprintf "[0, %s]" e
      else e
    in
    match dst with
    | Some d -> Printf.sprintf "%s = %s;" (reg_name d) e
    | None -> e ^ ";"
  in
  match find_sig ctx.m func with
  | Some s when has_body s ->
      (* Internal functions already return the pair when declared
         fallible (see [Return]/[Try_op] lowering). *)
      (match dst with
       | Some d ->
           Printf.sprintf "%s = %s(%s);" (reg_name d) (fn_name func)
             (String.concat ", " argv)
       | None ->
           Printf.sprintf "%s(%s);" (fn_name func)
             (String.concat ", " argv))
  | _ ->
      (match func with
       | "sa_print_bytes" | "sys_print" ->
           Printf.sprintf "__print(%s, %s);" (arg 0) (arg 1)
       | "sa_std_println" ->
           Printf.sprintf "__print(%s, %s); __print(%s, 1); %s"
             (arg 0) (arg 1)
             (value_js ctx (Text_lit "\n"))
             (assign "0")
       | "sys_exit" | "sa_sys_exit" ->
           Printf.sprintf "__exit(%s);" (arg 0)
       | "sys_argc" -> assign "__argv().length"
       | "sys_argv" -> assign (Printf.sprintf "__sys_argv(%s)" (arg 0))
       | "sa_math_floor" -> assign (Printf.sprintf "Math.floor(%s)" (arg 0))
       | "sa_math_ceil" -> assign (Printf.sprintf "Math.ceil(%s)" (arg 0))
       | "sa_math_sqrt" -> assign (Printf.sprintf "Math.sqrt(%s)" (arg 0))
       | "sa_math_sin" -> assign (Printf.sprintf "Math.sin(%s)" (arg 0))
       | "sa_math_cos" -> assign (Printf.sprintf "Math.cos(%s)" (arg 0))
       | "sa_math_tan" -> assign (Printf.sprintf "Math.tan(%s)" (arg 0))
       | "sa_math_asin" -> assign (Printf.sprintf "Math.asin(%s)" (arg 0))
       | "sa_math_acos" -> assign (Printf.sprintf "Math.acos(%s)" (arg 0))
       | "sa_math_atan" -> assign (Printf.sprintf "Math.atan(%s)" (arg 0))
       | "sa_math_atan2" ->
           assign (Printf.sprintf "Math.atan2(%s, %s)" (arg 0) (arg 1))
       | "sa_math_hypot" ->
           assign
             (Printf.sprintf "Math.sqrt(%s * %s + %s * %s)" (arg 0) (arg 0)
                (arg 1) (arg 1))
       | "sa_math_sinh" -> assign (Printf.sprintf "Math.sinh(%s)" (arg 0))
       | "sa_math_cosh" -> assign (Printf.sprintf "Math.cosh(%s)" (arg 0))
       | "sa_math_tanh" -> assign (Printf.sprintf "Math.tanh(%s)" (arg 0))
       | "sa_math_exp" -> assign (Printf.sprintf "Math.exp(%s)" (arg 0))
       | "sa_math_log" -> assign (Printf.sprintf "Math.log(%s)" (arg 0))
       | "sa_math_log10" -> assign (Printf.sprintf "Math.log10(%s)" (arg 0))
       | "sa_math_log2" ->
           assign (Printf.sprintf "(Math.log(%s) / Math.log(2))" (arg 0))
       | "sa_math_expm1" -> assign (Printf.sprintf "Math.expm1(%s)" (arg 0))
       | "sa_math_log1p" -> assign (Printf.sprintf "Math.log1p(%s)" (arg 0))
       | "sa_math_pow" ->
           assign (Printf.sprintf "Math.pow(%s, %s)" (arg 0) (arg 1))
       | "sa_math_frexp" ->
           assign (Printf.sprintf "__frexp(%s, %s)" (arg 0) (arg 1))
       | "sa_math_random" -> assign "Math.random()"
       | "sa_num_add_checked" ->
           assign (Printf.sprintf "__checked(0, %s, %s)" (arg 0) (arg 1))
       | "sa_num_sub_checked" ->
           assign (Printf.sprintf "__checked(1, %s, %s)" (arg 0) (arg 1))
       | "sa_num_mul_checked" ->
           assign (Printf.sprintf "__checked(2, %s, %s)" (arg 0) (arg 1))
       | "malloc" -> assign (Printf.sprintf "__malloc(%s)" (arg 0))
       | "free" | "sa_mem_free" -> assign "0"
       | "realloc" | "sa_mem_realloc" ->
           assign (Printf.sprintf "__realloc(%s, %s)" (arg 0) (arg 1))
       | "memcpy" | "memmove" ->
           assign
             (Printf.sprintf
                "(__mem.copyWithin(%s, %s, %s + %s), %s)" (arg 0) (arg 1)
                (arg 1) (arg 2) (arg 0))
       | "sa_mem_copy" | "sa_mem_copy_nonoverlapping" ->
           Printf.sprintf "__mem.copyWithin(%s, %s, %s + %s); %s" (arg 0)
             (arg 1) (arg 1) (arg 2) (assign "0")
       | "memset" ->
           assign
             (Printf.sprintf "(__mem.fill(%s, %s, %s + %s), %s)" (arg 1)
                (arg 0) (arg 0) (arg 2) (arg 0))
       | "memcmp" ->
           assign
             (Printf.sprintf "__memcmp(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "strlen" -> assign (Printf.sprintf "__strlen(%s)" (arg 0))
       | "sa_fmt_i64" ->
           let base = if List.length argv > 1 then arg 1 else "10" in
           assign
             (Printf.sprintf "__fmt_text(__fmt_i64(%s, %s))" (arg 0) base)
       | "sa_fmt_u64" ->
           let base = if List.length argv > 1 then arg 1 else "10" in
           assign
             (Printf.sprintf "__fmt_text(__fmt_u64(%s, %s))" (arg 0) base)
       | "sa_fmt_f64" ->
           let prec = if List.length argv > 1 then arg 1 else "6" in
           assign
             (Printf.sprintf "__fmt_text(__fmt_f64(%s, %s))" (arg 0) prec)
       | "sa_fmt_f64_shortest" ->
           assign
             (Printf.sprintf "__fmt_text(__fmt_f64_shortest(%s))" (arg 0))
       | "sa_fmt_bool" ->
           assign
             (Printf.sprintf "__fmt_text(%s ? \"true\" : \"false\")"
                (arg 0))
       | "sa_fmt_bytes" ->
           assign
             (Printf.sprintf "__fmt_new(__mem.slice(%s, %s + %s))" (arg 0)
                (arg 0) (arg 1))
       | "sa_fmt_buffer_data" ->
           assign (Printf.sprintf "__fmt_data(%s)" (arg 0))
       | "sa_fmt_buffer_len" ->
           assign (Printf.sprintf "__fmt_len(%s)" (arg 0))
       | "sa_fmt_buffer_free" ->
           assign (Printf.sprintf "__fmt_free(%s)" (arg 0))
       | "sa_fmt_i64_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(__fmt_i64(%s, %s)), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fmt_u64_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(__fmt_u64(%s, %s)), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fmt_f64_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(__fmt_f64(%s, %s)), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fmt_f64_shortest_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(__fmt_f64_shortest(%s)), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_fmt_bool_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__encoder.encode(%s ? \"true\" : \"false\"), %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_fmt_bytes_into" ->
           assign
             (Printf.sprintf
                "__fmt_into(__mem.slice(%s, %s + %s), %s, %s, %s)" (arg 0)
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_str_is_ascii" ->
           assign (Printf.sprintf "__str_is_ascii(%s, %s)" (arg 0) (arg 1))
       | "sa_str_eq_ignore_ascii_case" ->
           assign
             (Printf.sprintf "__str_eq_ignore_case(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_str_utf8_char_count" ->
           assign
             (Printf.sprintf "__str_utf8_char_count(%s, %s)" (arg 0) (arg 1))
       | "sa_str_utf8_validate" ->
           assign
             (Printf.sprintf "__str_utf8_validate(%s, %s)" (arg 0) (arg 1))
       | "sa_str_utf8_char_at" ->
           assign
             (Printf.sprintf "__str_utf8_char_at(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_str_utf8_char_at_byte" ->
           assign
             (Printf.sprintf "__str_utf8_char_at_byte(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_str_utf8_lossy_next" ->
           assign
             (Printf.sprintf "__str_utf8_lossy_next(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_str_utf8_char_range_at" ->
           assign
             (Printf.sprintf "__str_utf8_char_range_at(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_str_trim_ascii_start_index" ->
           assign (Printf.sprintf "__str_trim_start(%s, %s)" (arg 0) (arg 1))
       | "sa_str_trim_ascii_end_len" ->
           assign
             (Printf.sprintf "__str_trim_end_len(%s, %s)" (arg 0) (arg 1))
       | "sa_string_concat" ->
           assign
             (Printf.sprintf "__str_concat(%s, %s, %s, %s)" (arg 0) (arg 1)
                (arg 2) (arg 3))
       | "sa_string_from_bytes" ->
           assign (Printf.sprintf "__str_from_bytes(%s, %s)" (arg 0) (arg 1))
       | "sa_string_from_char_code" ->
           assign
             (Printf.sprintf "__fmt_new(new Uint8Array([%s & 0xff]))"
                (arg 0))
       | "sa_string_from_code_point" ->
           assign (Printf.sprintf "__str_from_code_point(%s)" (arg 0))
       | "sa_string_code_point_at" ->
           assign
             (Printf.sprintf "__str_code_point_at(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_string_index_stat" -> assign "0"
       | "sa_string_index_of" ->
           assign
             (Printf.sprintf "__str_index_of(%s, %s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_string_index_of_fold" ->
           assign
             (Printf.sprintf "__str_index_of(%s, %s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_string_index_rel" ->
           assign
             (Printf.sprintf "__str_index_rel(%s, %s, %s, %s, %s, %s !== 0)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_string_last_index_of" ->
           assign
             (Printf.sprintf "__str_last_index_of(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_string_last_byte" ->
           assign
             (Printf.sprintf "__str_last_byte(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_string_index_byte" ->
           assign
             (Printf.sprintf "__str_index_byte(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_string_starts_with" ->
           assign
             (Printf.sprintf "__str_starts_ends(%s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_string_ends_with" ->
           assign
             (Printf.sprintf "__str_starts_ends(%s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_string_to_lower_ascii" ->
           assign (Printf.sprintf "__str_case(%s, %s, false)" (arg 0) (arg 1))
       | "sa_string_to_upper_ascii" ->
           assign (Printf.sprintf "__str_case(%s, %s, true)" (arg 0) (arg 1))
       | "sa_string_repeat" ->
           assign
             (Printf.sprintf "__str_repeat(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_string_pad_start" ->
           assign
             (Printf.sprintf "__str_pad(%s, %s, %s, %s, %s, true)" (arg 0)
                (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_string_pad_end" ->
           assign
             (Printf.sprintf "__str_pad(%s, %s, %s, %s, %s, false)" (arg 0)
                (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_string_replace" ->
           assign
             (Printf.sprintf "__str_replace(%s, %s, %s, %s, %s, %s, %s !== 0)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_parse_float" ->
           assign (Printf.sprintf "__parse_float(%s, %s)" (arg 0) (arg 1))
       | "sa_unicode_normalize" ->
           assign
             (Printf.sprintf "__unicode_normalize(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_bytes_buffer_new" -> assign "__bytes_buffer_new()"
       | "sa_bytes_buffer_append" ->
           assign
             (Printf.sprintf "__bytes_buffer_append(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_bytes_buffer_append_byte" ->
           assign
             (Printf.sprintf "__bytes_buffer_append_byte(%s, %s)" (arg 0)
                (arg 1))
       | "sa_bytes_buffer_data" ->
           assign (Printf.sprintf "__bytes_buffer_data(%s)" (arg 0))
       | "sa_bytes_buffer_len" ->
           assign (Printf.sprintf "__bytes_buffer_len(%s)" (arg 0))
       | "sa_bytes_buffer_clear" ->
           assign (Printf.sprintf "__bytes_buffer_clear(%s)" (arg 0))
       | "sa_bytes_buffer_free" ->
           assign (Printf.sprintf "__bytes_buffer_free(%s)" (arg 0))
       | "sa_fmt_buffer_write_to" ->
           assign
             (Printf.sprintf "__fmt_write_to(%s, %s)" (arg 0) (arg 1))
       | "sa_std_last_error" -> assign "__last_error"
       | "sa_time_instant_ns" ->
           assign "Math.trunc(performance.now() * 1000000)"
       | "sa_time_unix_s" -> assign "Math.floor(Date.now() / 1000)"
       | "sa_time_unix_ms" -> assign "Date.now()"
       | "sa_time_unix_ns" -> assign "Date.now() * 1000000"
       | "sa_time_sleep_ns" ->
           assign (Printf.sprintf "__time_sleep_ns(%s)" (arg 0))
       | "sa_time_sleep_ms" ->
           assign (Printf.sprintf "__time_sleep_ms(%s)" (arg 0))
       | "sa_time_iso_from_unix_ms" ->
           assign (Printf.sprintf "__fmt_text(__iso_from_ms(%s))" (arg 0))
       | "sa_time_parse_iso" ->
           assign
             (Printf.sprintf "__time_parse_iso(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_time_get_full_year" ->
           assign (Printf.sprintf "__civil(%s)[0]" (arg 0))
       | "sa_time_get_month" ->
           assign (Printf.sprintf "(__civil(%s)[1] - 1)" (arg 0))
       | "sa_time_get_date" ->
           assign (Printf.sprintf "__civil(%s)[2]" (arg 0))
       | "sa_time_get_hours" ->
           assign (Printf.sprintf "__civil(%s)[3]" (arg 0))
       | "sa_time_get_minutes" ->
           assign (Printf.sprintf "__civil(%s)[4]" (arg 0))
       | "sa_time_get_seconds" ->
           assign (Printf.sprintf "__civil(%s)[5]" (arg 0))
       | "sa_time_get_milliseconds" ->
           assign (Printf.sprintf "__civil(%s)[6]" (arg 0))
       | "sa_time_get_day" ->
           assign (Printf.sprintf "__fmod(__civil(%s)[7] + 4, 7)" (arg 0))
       | "sa_time_set_field" ->
           assign
             (Printf.sprintf "__time_set_field(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_time_format_utc" ->
           assign
             (Printf.sprintf "__fmt_text(__time_format_utc(%s, %s))" (arg 0)
                (arg 1))
       | "sa_time_utc_now" ->
           assign (Printf.sprintf "__time_utc_now(%s)" (arg 0))
       | "sa_time_buffer_data" ->
           assign (Printf.sprintf "__fmt_data(%s)" (arg 0))
       | "sa_time_buffer_len" ->
           assign (Printf.sprintf "__fmt_len(%s)" (arg 0))
       | "sa_time_buffer_free" ->
           assign (Printf.sprintf "__time_buffer_free(%s)" (arg 0))
       | "sa_env_get" ->
           assign (Printf.sprintf "__env_get(%s, %s)" (arg 0) (arg 1))
       | "sa_env_has" ->
           assign (Printf.sprintf "__env_has(%s, %s)" (arg 0) (arg 1))
       | "sa_env_set_var" ->
           assign
             (Printf.sprintf "__env_set_var(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_env_remove_var" ->
           assign (Printf.sprintf "__env_remove_var(%s, %s)" (arg 0) (arg 1))
       | "sa_env_current_dir" -> assign "__env_current_dir()"
       | "sa_env_set_current_dir" ->
           assign
             (Printf.sprintf "__env_set_current_dir(%s, %s)" (arg 0) (arg 1))
       | "sa_env_temp_dir" -> assign "__env_temp_dir()"
       | "sa_env_current_exe" -> assign "__env_current_exe()"
       | "sa_env_home_dir" -> assign "__env_home_dir()"
       | "sa_env_args_json" -> assign "__env_args_json()"
       | "sa_env_argc" -> assign "__env_argc()"
       | "sa_env_vars_json" -> assign "__env_vars_json()"
       | "sa_env_split_paths_json" ->
           assign (Printf.sprintf "__env_split_paths(%s, %s)" (arg 0) (arg 1))
       | "sa_env_join_paths_json" ->
           assign (Printf.sprintf "__env_join_paths(%s, %s)" (arg 0) (arg 1))
       | "sa_env_xdg_data_home_dir" ->
           assign "__env_xdg_home(\"XDG_DATA_HOME\", \".local/share\")"
       | "sa_env_xdg_config_home_dir" ->
           assign "__env_xdg_home(\"XDG_CONFIG_HOME\", \".config\")"
       | "sa_env_xdg_state_home_dir" ->
           assign "__env_xdg_home(\"XDG_STATE_HOME\", \".local/state\")"
       | "sa_env_xdg_cache_home_dir" ->
           assign "__env_xdg_home(\"XDG_CACHE_HOME\", \".cache\")"
       | "sa_env_xdg_data_dirs" ->
           assign
             "__env_xdg_dirs(\"XDG_DATA_DIRS\", \"/usr/local/share/:/usr/share/\")"
       | "sa_env_xdg_config_dirs" ->
           assign "__env_xdg_dirs(\"XDG_CONFIG_DIRS\", \"/etc/xdg\")"
       | "sa_env_buffer_data" ->
           assign (Printf.sprintf "__fmt_data(%s)" (arg 0))
       | "sa_env_buffer_len" ->
           assign (Printf.sprintf "__fmt_len(%s)" (arg 0))
       | "sa_env_buffer_free" ->
           assign (Printf.sprintf "__env_buffer_free(%s)" (arg 0))
       | "sa_io_stdin" -> assign "1"
       | "sa_io_stdout" -> assign "2"
       | "sa_io_stderr" -> assign "3"
       | "sa_io_write" ->
           let out = if List.length argv > 3 then arg 3 else "-1" in
           assign
             (Printf.sprintf "__io_write(%s, %s, %s, %s, false)" (arg 0)
                (arg 1) (arg 2) out)
       | "sa_io_write_all" ->
           assign
             (Printf.sprintf "__io_write(%s, %s, %s, -1, true)" (arg 0)
                (arg 1) (arg 2))
       | "sa_io_read" ->
           let out = if List.length argv > 3 then arg 3 else "-1" in
           assign
             (Printf.sprintf "__io_read(%s, %s, %s, %s)" (arg 0) (arg 1)
                (arg 2) out)
       | "sa_io_read_exact" ->
           assign
             (Printf.sprintf "__io_read_exact(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_io_read_line" ->
           assign
             (Printf.sprintf "__io_read_line(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_io_buffer_data" ->
           assign (Printf.sprintf "__fmt_data(%s)" (arg 0))
       | "sa_io_buffer_len" ->
           assign (Printf.sprintf "__fmt_len(%s)" (arg 0))
       | "sa_io_buffer_free" ->
           assign (Printf.sprintf "__fmt_free(%s)" (arg 0))
       | "sa_io_close" ->
           assign (Printf.sprintf "__io_close(%s)" (arg 0))
       | "sa_io_flush" -> assign "0"
       | "sa_io_writev_all" ->
           assign
             (Printf.sprintf "__io_writev_all(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_io_writev_pairs" ->
           assign
             (Printf.sprintf "__io_writev_pairs(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fs_file_open" ->
           assign
             (Printf.sprintf "__fs_file_open(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_fs_file_create" ->
           assign (Printf.sprintf "__fs_file_create(%s, %s)" (arg 0) (arg 1))
       | "sa_fs_file_close" ->
           assign (Printf.sprintf "__fs_file_close(%s)" (arg 0))
       | "sa_fs_file_read" ->
           assign
             (Printf.sprintf "__fs_file_read(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_fs_file_read_exact" ->
           assign
             (Printf.sprintf "__fs_file_read_exact(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_file_write" | "sa_fs_file_write_all" ->
           assign
             (Printf.sprintf "__fs_file_write(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_fs_file_flush" -> assign "0"
       | "sa_fs_file_sync" | "sa_fs_file_sync_data" ->
           assign (Printf.sprintf "__fs_file_sync(%s)" (arg 0))
       | "sa_fs_file_truncate" ->
           assign
             (Printf.sprintf "__fs_file_truncate(%s, %s)" (arg 0) (arg 1))
       | "sa_fs_file_seek" ->
           assign
             (Printf.sprintf "__fs_file_seek(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_fs_metadata" ->
           assign (Printf.sprintf "__fs_metadata(%s, %s)" (arg 0) (arg 1))
       | "sa_fs_metadata_json" ->
           assign
             (Printf.sprintf "__fs_metadata_json(%s, %s)" (arg 0) (arg 1))
       | "sa_fs_metadata_is_file" | "sa_fs_metadata_is_directory"
       | "sa_fs_metadata_is_symlink" | "sa_fs_metadata_is_block_device"
       | "sa_fs_metadata_is_char_device" | "sa_fs_metadata_is_fifo"
       | "sa_fs_metadata_is_socket" | "sa_fs_metadata_len"
       | "sa_fs_metadata_st_size" | "sa_fs_metadata_mode"
       | "sa_fs_metadata_st_mode" | "sa_fs_metadata_uid"
       | "sa_fs_metadata_st_uid" | "sa_fs_metadata_gid"
       | "sa_fs_metadata_st_gid" | "sa_fs_metadata_ino"
       | "sa_fs_metadata_st_ino" | "sa_fs_metadata_dev"
       | "sa_fs_metadata_st_dev" | "sa_fs_metadata_nlink"
       | "sa_fs_metadata_st_nlink" | "sa_fs_metadata_rdev"
       | "sa_fs_metadata_st_rdev" | "sa_fs_metadata_blksize"
       | "sa_fs_metadata_st_blksize" | "sa_fs_metadata_blocks"
       | "sa_fs_metadata_st_blocks" | "sa_fs_metadata_modified_ms"
       | "sa_fs_metadata_created_ms" | "sa_fs_metadata_accessed_ms"
       | "sa_fs_metadata_changed_ms" | "sa_fs_metadata_st_atime"
       | "sa_fs_metadata_st_atime_nsec" | "sa_fs_metadata_st_mtime"
       | "sa_fs_metadata_st_mtime_nsec" | "sa_fs_metadata_st_ctime"
       | "sa_fs_metadata_st_ctime_nsec" ->
           let field =
             let n = String.length "sa_fs_metadata_" in
             let f = String.sub func n (String.length func - n) in
             (* [st_size]/[st_mode]/... aliases share the plain field *)
             match f with
             | "st_size" -> "len"
             | "st_mode" -> "mode"
             | "st_uid" -> "uid"
             | "st_gid" -> "gid"
             | "st_ino" -> "ino"
             | "st_dev" -> "dev"
             | "st_nlink" -> "nlink"
             | "st_rdev" -> "rdev"
             | "st_blksize" -> "blksize"
             | "st_blocks" -> "blocks"
             | other -> other
           in
           assign
             (Printf.sprintf "__fs_meta_field(%s, %s)" (arg 0)
                (js_string field))
       | "sa_fs_metadata_free" ->
           assign (Printf.sprintf "__fs_metadata_free(%s)" (arg 0))
       | "sa_fs_read_file" ->
           assign
             (Printf.sprintf "__fs_read_file(%s, %s, %s, 0)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_read_to_string" ->
           assign
             (Printf.sprintf "__fs_read_file(%s, %s, %s, 1)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_read_file_base64" ->
           assign
             (Printf.sprintf "__fs_read_file(%s, %s, %s, 2)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_write_file" ->
           assign
             (Printf.sprintf "__fs_write_file(%s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_fs_write_file_base64" ->
           assign
             (Printf.sprintf "__fs_write_file(%s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_fs_read_file_view" ->
           assign
             (Printf.sprintf "__fs_read_file_view(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fs_read_buffer_data" ->
           assign (Printf.sprintf "__fmt_data(Math.trunc(%s))" (arg 0))
       | "sa_fs_read_buffer_len" ->
           assign (Printf.sprintf "__fmt_len(Math.trunc(%s))" (arg 0))
       | "sa_fs_read_buffer_free" ->
           assign (Printf.sprintf "__fmt_free(Math.trunc(%s))" (arg 0))
       | "sa_fs_read_dir_json" ->
           assign
             (Printf.sprintf "__fs_read_dir_json(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_dir_buffer_data" ->
           assign (Printf.sprintf "__fmt_data(Math.trunc(%s))" (arg 0))
       | "sa_fs_dir_buffer_len" ->
           assign (Printf.sprintf "__fmt_len(Math.trunc(%s))" (arg 0))
       | "sa_fs_dir_buffer_free" ->
           assign (Printf.sprintf "__fmt_free(Math.trunc(%s))" (arg 0))
       | "sa_fs_read_dir_entries" ->
           assign
             (Printf.sprintf "__fs_read_dir_entries(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_dir_entries_len" ->
           assign (Printf.sprintf "__fs_dir_entries_len(%s)" (arg 0))
       | "sa_fs_dir_entries_entry" ->
           assign
             (Printf.sprintf
                "__fs_dir_entries_entry(%s, %s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fs_dir_entries_free" ->
           assign (Printf.sprintf "__fs_dir_entries_free(%s)" (arg 0))
       | "sa_fs_dir_entries_bulk" ->
           assign
             (Printf.sprintf "__fs_dir_entries_bulk(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_dir_entry_name_ptr" | "sa_fs_dir_entry_file_name_ptr" ->
           assign (Printf.sprintf "__fs_dir_entry_field(%s, 0)" (arg 0))
       | "sa_fs_dir_entry_name_len" | "sa_fs_dir_entry_file_name_len" ->
           assign (Printf.sprintf "__fs_dir_entry_field(%s, 1)" (arg 0))
       | "sa_fs_dir_entry_kind" ->
           assign (Printf.sprintf "__fs_dir_entry_field(%s, 2)" (arg 0))
       | "sa_fs_dir_entry_ino" ->
           assign (Printf.sprintf "__fs_dir_entry_field(%s, 3)" (arg 0))
       | "sa_fs_dir_entry_free" ->
           assign (Printf.sprintf "__fs_dir_entries_free(%s)" (arg 0))
       | "sa_std_fs_read_dir_json" ->
           assign
             (Printf.sprintf "__std_fs_read_dir_json(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_fs_read_dir_entries" ->
           assign
             (Printf.sprintf "__std_fs_read_dir_entries(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_fs_dir_entries_get" ->
           assign
             (Printf.sprintf "__std_fs_dir_entries_get(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_fs_remove_file" | "sa_std_fs_remove" ->
           assign (Printf.sprintf "__fs_unlink(%s, %s)" (arg 0) (arg 1))
       | "sa_fs_remove_path" | "sa_fs_remove_dir_all" ->
           assign
             (Printf.sprintf "__fs_remove_tree(%s, %s)" (arg 0) (arg 1))
       | "sa_fs_rename" ->
           assign
             (Printf.sprintf "__fs_rename(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_fs_make_dir" | "sa_fs_mkdir_p" ->
           assign
             (Printf.sprintf "__fs_make_dir(%s, %s, 511)" (arg 0)
                (arg 1))
       | "sa_fs_make_dir_mode" ->
           assign
             (Printf.sprintf "__fs_make_dir(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_create_dir" ->
           assign
             (Printf.sprintf "__fs_create_dir(%s, %s, 511)" (arg 0)
                (arg 1))
       | "sa_fs_create_dir_mode" ->
           assign
             (Printf.sprintf "__fs_create_dir(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_remove_dir" ->
           assign
             (Printf.sprintf "__fs_remove_dir(%s, %s)" (arg 0) (arg 1))
       | "sa_fs_copy_file" ->
           assign
             (Printf.sprintf "__fs_copy_file(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_fs_set_permissions" ->
           assign
             (Printf.sprintf "__fs_set_permissions(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_set_times_ms" ->
           assign
             (Printf.sprintf "__fs_set_times_ms(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_fs_hard_link" ->
           assign
             (Printf.sprintf "__fs_hard_link(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_fs_symlink" ->
           assign
             (Printf.sprintf "__fs_symlink(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_fs_chown" | "sa_fs_lchown" ->
           assign
             (Printf.sprintf "__fs_chown(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_fs_fchown" ->
           assign
             (Printf.sprintf "__fs_fchown(%s, %s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_fs_chroot" ->
           assign
             (Printf.sprintf "__fs_chroot(%s, %s)" (arg 0) (arg 1))
       | "sa_fs_mkfifo" ->
           assign
             (Printf.sprintf "__fs_mkfifo(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_fs_watch_create" ->
           assign (Printf.sprintf "__fs_watch_create(%s)" (arg 0))
       | "sa_fs_watch_add" | "sa_fs_watch_remove" | "sa_fs_watch_poll"
       | "sa_fs_watch_next" | "sa_fs_watch_close" ->
           assign "8"
       | "sa_std_fs_open_read" ->
           assign
             (Printf.sprintf "__std_fs_open_read(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_std_fs_open_write" ->
           assign
             (Printf.sprintf "__std_fs_open_write(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_fs_open_options" ->
           assign
             (Printf.sprintf "__std_fs_open(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_std_fs_open_create_excl" ->
           assign
             (Printf.sprintf "__std_fs_open(%s, %s, 7, 438, 128, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_fs_file_from_raw_fd" ->
           assign
             (Printf.sprintf "__std_fs_file_from_raw_fd(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_fs_file_read" ->
           let out = if List.length argv > 3 then arg 3 else "-1" in
           assign
             (Printf.sprintf "__std_fs_file_read(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) out)
       | "sa_std_fs_file_read_at" ->
           let out = if List.length argv > 4 then arg 4 else "-1" in
           assign
             (Printf.sprintf "__std_fs_file_read_at(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) out)
       | "sa_std_fs_file_read_exact_at" ->
           assign
             (Printf.sprintf "__std_fs_file_read_exact_at(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_fs_file_write" ->
           let out = if List.length argv > 3 then arg 3 else "-1" in
           assign
             (Printf.sprintf "__std_fs_file_write(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) out)
       | "sa_std_fs_file_write_at" ->
           let out = if List.length argv > 4 then arg 4 else "-1" in
           assign
             (Printf.sprintf "__std_fs_file_write_at(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) out)
       | "sa_std_fs_file_write_all_at" ->
           assign
             (Printf.sprintf "__std_fs_file_write_all_at(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_fs_file_seek" ->
           let out = if List.length argv > 3 then arg 3 else "-1" in
           assign
             (Printf.sprintf "__std_fs_file_seek(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) out)
       | "sa_std_close" ->
           assign (Printf.sprintf "__std_close(%s)" (arg 0))
       | "sa_std_fs_exists" ->
           assign
             (Printf.sprintf "__std_fs_exists(%s, %s)" (arg 0) (arg 1))
       | "sa_std_fs_try_exists" ->
           assign
             (Printf.sprintf "__std_fs_try_exists(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_std_fs_len" ->
           assign
             (Printf.sprintf "__std_fs_len(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_std_fs_read_file" ->
           assign
             (Printf.sprintf "__std_fs_read_file(%s, %s, %s, 0, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_fs_read_to_string" ->
           assign
             (Printf.sprintf "__std_fs_read_file(%s, %s, %s, 1, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_fs_read_file_base64" ->
           assign
             (Printf.sprintf "__std_fs_read_file(%s, %s, %s, 2, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_fs_metadata" ->
           assign
             (Printf.sprintf "__std_fs_metadata(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_std_fs_metadata_json" ->
           assign
             (Printf.sprintf "__std_fs_metadata_json(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_fs_metadata_free" ->
           assign (Printf.sprintf "__fs_metadata_free(%s)" (arg 0))
       | "sa_std_fs_canonicalize" ->
           assign
             (Printf.sprintf "__std_fs_canonicalize(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_fs_read_link" ->
           assign
             (Printf.sprintf "__std_fs_read_link(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_json_parse" ->
           assign (Printf.sprintf "__json_parse(%s, %s)" (arg 0) (arg 1))
       | "sa_json_kind" ->
           assign (Printf.sprintf "__json_kind(%s)" (arg 0))
       | "sa_json_object_get" ->
           assign
             (Printf.sprintf "__json_get(true, %s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_json_array_get" ->
           assign
             (Printf.sprintf "__json_get(false, %s, %s, 0, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_json_object_key_at" ->
           assign
             (Printf.sprintf "__json_key_at(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_json_object_get_string" ->
           assign
             (Printf.sprintf "__json_get_string(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_json_object_get_bool" ->
           assign
             (Printf.sprintf "__json_as(true, 0, %s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_json_as_bool" ->
           assign
             (Printf.sprintf "__json_as(false, 0, %s, 0, 0, %s)" (arg 0)
                (arg 1))
       | "sa_json_object_get_i64" ->
           assign
             (Printf.sprintf "__json_as(true, 1, %s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_json_as_i64" ->
           assign
             (Printf.sprintf "__json_as(false, 1, %s, 0, 0, %s)" (arg 0)
                (arg 1))
       | "sa_json_object_get_f64" ->
           assign
             (Printf.sprintf "__json_as(true, 2, %s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_json_as_f64" ->
           assign
             (Printf.sprintf "__json_as(false, 2, %s, 0, 0, %s)" (arg 0)
                (arg 1))
       | "sa_json_object_set_string" ->
           assign
             (Printf.sprintf "__json_set(0, %s, %s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_json_object_set_i64" ->
           assign
             (Printf.sprintf "__json_set(1, %s, %s, %s, %s, 0)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_json_object_set_f64" ->
           assign
             (Printf.sprintf "__json_set(2, %s, %s, %s, %s, 0)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_json_object_set_bool" ->
           assign
             (Printf.sprintf "__json_set(3, %s, %s, %s, %s, 0)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_json_object_set_null" ->
           assign
             (Printf.sprintf "__json_set(4, %s, %s, %s, 0, 0)" (arg 0)
                (arg 1) (arg 2))
       | "sa_json_object_set_node" ->
           assign
             (Printf.sprintf "__json_set(5, %s, %s, %s, %s, 0)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_json_object_remove" ->
           assign
             (Printf.sprintf "__json_remove(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_json_array_push_string" ->
           assign
             (Printf.sprintf "__json_push(0, %s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_json_array_push_i64" ->
           assign
             (Printf.sprintf "__json_push(1, %s, %s, 0)" (arg 0) (arg 1))
       | "sa_json_array_push_f64" ->
           assign
             (Printf.sprintf "__json_push(2, %s, %s, 0)" (arg 0) (arg 1))
       | "sa_json_array_push_bool" ->
           assign
             (Printf.sprintf "__json_push(3, %s, %s, 0)" (arg 0) (arg 1))
       | "sa_json_array_push_null" ->
           assign (Printf.sprintf "__json_push(4, %s, 0, 0)" (arg 0))
       | "sa_json_array_push_node" ->
           assign
             (Printf.sprintf "__json_push(5, %s, %s, 0)" (arg 0) (arg 1))
       | "sa_json_string_ptr" ->
           assign (Printf.sprintf "__json_string_ptr(%s)" (arg 0))
       | "sa_json_string_len" ->
           assign (Printf.sprintf "__json_string_len(%s)" (arg 0))
       | "sa_json_value_count" ->
           assign
             (Printf.sprintf "__json_value_count(%s, %s)" (arg 0) (arg 1))
       | "sa_json_free" ->
           assign (Printf.sprintf "__json_free(%s)" (arg 0))
       | "sa_json_stringify" ->
           assign
             (Printf.sprintf "__json_stringify(%s, %s)" (arg 0) (arg 1))
       | "sa_json_buffer_data" ->
           assign (Printf.sprintf "__json_buffer_data(%s)" (arg 0))
       | "sa_json_buffer_len" ->
           assign (Printf.sprintf "__json_buffer_len(%s)" (arg 0))
       | "sa_json_buffer_free" ->
           assign (Printf.sprintf "__json_buffer_free(%s)" (arg 0))
       | "sa_json_writer_new" ->
           assign
             (Printf.sprintf "__json_writer_new(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_json_writer_begin_object" ->
           assign (Printf.sprintf "__json_writer_begin(%s, 7)" (arg 0))
       | "sa_json_writer_begin_array" ->
           assign (Printf.sprintf "__json_writer_begin(%s, 6)" (arg 0))
       | "sa_json_writer_end_object" ->
           assign (Printf.sprintf "__json_writer_end(%s, 7)" (arg 0))
       | "sa_json_writer_end_array" ->
           assign (Printf.sprintf "__json_writer_end(%s, 6)" (arg 0))
       | "sa_json_writer_write_bool" ->
           assign
             (Printf.sprintf "__json_writer_write(%s, 0, %s, 0)" (arg 0)
                (arg 1))
       | "sa_json_writer_write_i64" ->
           assign
             (Printf.sprintf "__json_writer_write(%s, 1, %s, 0)" (arg 0)
                (arg 1))
       | "sa_json_writer_write_f64" ->
           assign
             (Printf.sprintf "__json_writer_write(%s, 2, %s, 0)" (arg 0)
                (arg 1))
       | "sa_json_writer_write_string" ->
           assign
             (Printf.sprintf "__json_writer_write(%s, 3, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_json_writer_write_null" ->
           assign (Printf.sprintf "__json_writer_write(%s, 4, 0, 0)" (arg 0))
       | "sa_json_writer_write_node" ->
           assign
             (Printf.sprintf "__json_writer_write(%s, 5, %s, 0)" (arg 0)
                (arg 1))
       | "sa_json_writer_object_field" ->
           assign
             (Printf.sprintf "__json_writer_object_field(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_json_writer_field_bool" ->
           assign
             (Printf.sprintf "__json_writer_field(%s, 0, %s, %s, %s, 0)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_json_writer_field_i64" ->
           assign
             (Printf.sprintf "__json_writer_field(%s, 1, %s, %s, %s, 0)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_json_writer_field_f64" ->
           assign
             (Printf.sprintf "__json_writer_field(%s, 2, %s, %s, %s, 0)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_json_writer_field_string" ->
           assign
             (Printf.sprintf "__json_writer_field(%s, 3, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_json_writer_field_null" ->
           assign
             (Printf.sprintf "__json_writer_field(%s, 4, %s, %s, 0, 0)"
                (arg 0) (arg 1) (arg 2))
       | "sa_json_writer_field_node" ->
           assign
             (Printf.sprintf "__json_writer_field(%s, 5, %s, %s, %s, 0)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_json_writer_finish" ->
           assign
             (Printf.sprintf "__json_writer_finish(%s, %s)" (arg 0) (arg 1))
       | "sa_json_writer_finish_buffer" ->
           assign (Printf.sprintf "__json_writer_finish_buffer(%s)" (arg 0))
       | "sa_json_writer_free" ->
           assign (Printf.sprintf "__json_writer_free(%s)" (arg 0))
       | "sa_json_scanner_new" ->
           assign (Printf.sprintf "__json_scanner_new(%s)" (arg 0))
       | "sa_json_scanner_feed" ->
           assign
             (Printf.sprintf "__json_scanner_feed(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_json_scanner_end_input" ->
           assign (Printf.sprintf "__json_scanner_end_input(%s)" (arg 0))
       | "sa_json_scanner_next" ->
           assign
             (Printf.sprintf "__json_scanner_next(%s, %s)" (arg 0) (arg 1))
       | "sa_json_scanner_free" ->
           assign (Printf.sprintf "__json_scanner_free(%s)" (arg 0))
       | "sa_json_stream_new" ->
           assign
             (Printf.sprintf "__json_stream_new(%s, %s)" (arg 0) (arg 1))
       | "sa_json_stream_next" ->
           assign (Printf.sprintf "__json_stream_next(%s)" (arg 0))
       | "sa_json_stream_get_slice_ptr" ->
           assign
             (Printf.sprintf "__json_stream_get_slice_ptr(%s)" (arg 0))
       | "sa_json_stream_get_slice_len" ->
           assign
             (Printf.sprintf "__json_stream_get_slice_len(%s)" (arg 0))
       | "sa_json_stream_free" ->
           assign (Printf.sprintf "__json_stream_free(%s)" (arg 0))
       | "sa_regex_compile" ->
           assign
             (Printf.sprintf "__regex_compile(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_regex_match" ->
           assign
             (Printf.sprintf "__regex_match(%s, %s, %s)" (arg 0) (arg 1)
                (arg 2))
       | "sa_regex_group_ptr" ->
           assign
             (Printf.sprintf "__regex_group(%s, %s, 0)" (arg 0) (arg 1))
       | "sa_regex_group_len" ->
           assign
             (Printf.sprintf "__regex_group(%s, %s, 1)" (arg 0) (arg 1))
       | "sa_regex_group_start" ->
           assign
             (Printf.sprintf "__regex_group(%s, %s, 2)" (arg 0) (arg 1))
       | "sa_regex_group_count" ->
           assign (Printf.sprintf "__regex_group_count(%s)" (arg 0))
       | "sa_regex_free" ->
           assign
             (Printf.sprintf "(__regexes.delete(Math.trunc(%s)) ? 0 : 2)"
                (arg 0))
       | "sa_regex_match_free" ->
           assign
             (Printf.sprintf
                "(__regex_matches.delete(Math.trunc(%s)) ? 0 : 2)" (arg 0))
       | "sa_regex_match_all" ->
           assign
             (Printf.sprintf "__regex_match_all(%s, %s, %s)" (arg 0)
                (arg 1) (arg 2))
       | "sa_regex_match_list_count" ->
           assign (Printf.sprintf "__regex_match_list_count(%s)" (arg 0))
       | "sa_regex_match_list_at" ->
           assign
             (Printf.sprintf "__regex_match_list_at(%s, %s)" (arg 0)
                (arg 1))
       | "sa_regex_match_list_free" ->
           assign
             (Printf.sprintf
                "(__regex_lists.delete(Math.trunc(%s)) ? 0 : 2)" (arg 0))
       | "sa_regex_replace" ->
           assign
             (Printf.sprintf "__regex_replace(%s, %s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_regex_replace_all" ->
           assign
             (Printf.sprintf "__regex_replace(%s, %s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_regex_buffer_data" ->
           assign (Printf.sprintf "__regex_buffer_data(%s)" (arg 0))
       | "sa_regex_buffer_len" ->
           assign (Printf.sprintf "__regex_buffer_len(%s)" (arg 0))
       | "sa_regex_buffer_free" ->
           assign
             (Printf.sprintf
                "(__regex_buffers.delete(Math.trunc(%s)) ? 0 : 2)" (arg 0))
       | "sa_regex_split" ->
           assign
             (Printf.sprintf "__regex_split(%s, %s, %s, %s)" (arg 0)
                (arg 1) (arg 2) (arg 3))
       | "sa_regex_split_count" ->
           assign (Printf.sprintf "__regex_split_count(%s)" (arg 0))
       | "sa_regex_split_ptr" ->
           assign
             (Printf.sprintf "__regex_split_piece(%s, %s, 0)" (arg 0)
                (arg 1))
       | "sa_regex_split_len" ->
           assign
             (Printf.sprintf "__regex_split_piece(%s, %s, 1)" (arg 0)
                (arg 1))
       | "sa_regex_split_free" ->
           assign
             (Printf.sprintf
                "(__regex_splits.delete(Math.trunc(%s)) ? 0 : 2)" (arg 0))
       | "sa_idmap_new" ->
           assign
             (Printf.sprintf "__idmap_new(%s)" (arg 0))
       | "sa_idmap_free" ->
           assign
             (Printf.sprintf "(Math.trunc(%s) === 0 ? 1 : __idmaps.delete(Math.trunc(%s)) ? 0 : 3)" (arg 0) (arg 0))
       | "sa_idmap_set" ->
           assign
             (Printf.sprintf "__idmap_set(false, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_idmap_set_u64" ->
           assign
             (Printf.sprintf "__idmap_set(true, %s, %s, %s, 0)" (arg 0) (arg 1) (arg 2))
       | "sa_idmap_get" ->
           assign
             (Printf.sprintf "__idmap_get(%s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_idmap_get_u64" ->
           assign
             (Printf.sprintf "__idmap_get_u64(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_idmap_has" ->
           assign
             (Printf.sprintf "__idmap_has(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_idmap_remove" ->
           assign
             (Printf.sprintf "__idmap_remove(%s, %s)" (arg 0) (arg 1))
       | "sa_idmap_len" ->
           assign
             (Printf.sprintf "__idmap_len(%s, %s)" (arg 0) (arg 1))
       | "sa_idmap_clear" ->
           assign
             (Printf.sprintf "__idmap_clear(%s)" (arg 0))
       | "sa_idset_new" ->
           assign
             (Printf.sprintf "__idset_new(%s)" (arg 0))
       | "sa_idset_free" ->
           assign
             (Printf.sprintf "(Math.trunc(%s) === 0 ? 1 : __idsets.delete(Math.trunc(%s)) ? 0 : 3)" (arg 0) (arg 0))
       | "sa_idset_add" ->
           assign
             (Printf.sprintf "__idset_add(%s, %s)" (arg 0) (arg 1))
       | "sa_idset_has" ->
           assign
             (Printf.sprintf "__idset_has(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_idset_remove" ->
           assign
             (Printf.sprintf "__idset_remove(%s, %s)" (arg 0) (arg 1))
       | "sa_idset_len" ->
           assign
             (Printf.sprintf "__idset_len(%s, %s)" (arg 0) (arg 1))
       | "sa_idset_clear" ->
           assign
             (Printf.sprintf "__idset_clear(%s)" (arg 0))
       | "sa_global_u64_add" ->
           assign
             (Printf.sprintf "__global_u64_add(%s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_global_u64_set" ->
           assign
             (Printf.sprintf "__global_u64_set(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_global_u64_set_once" ->
           assign
             (Printf.sprintf "__global_u64_set_once(%s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_global_bytes_set" ->
           assign
             (Printf.sprintf "__global_bytes_set(%s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_global_bytes_get" ->
           assign
             (Printf.sprintf "__global_bytes_get(%s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_global_u64_get" ->
           assign
             (Printf.sprintf "__global_u64_get(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_toml_parse" ->
           assign
             (Printf.sprintf "__toml_parse(%s, %s)" (arg 0) (arg 1))
       | "sa_toml_new" ->
           assign "__toml_new()"
       | "sa_toml_free" ->
           assign
             (Printf.sprintf "(__toml_docs.delete(Math.trunc(%s)) ? 0 : 2)" (arg 0))
       | "sa_toml_last_error" ->
           assign
             (Printf.sprintf "__toml_last_error(%s, %s)" (arg 0) (arg 1))
       | "sa_toml_kind" ->
           assign
             (Printf.sprintf "__toml_kind(%s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_get_string" ->
           assign
             (Printf.sprintf "__toml_get_str(1, %s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_toml_get_datetime" ->
           assign
             (Printf.sprintf "__toml_get_str(5, %s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_toml_get_i64" ->
           assign
             (Printf.sprintf "__toml_get_num(0, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_get_f64" ->
           assign
             (Printf.sprintf "__toml_get_num(1, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_get_bool" ->
           assign
             (Printf.sprintf "__toml_get_num(2, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_array_len" ->
           assign
             (Printf.sprintf "__toml_get_num(3, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_table_len" ->
           assign
             (Printf.sprintf "__toml_get_num(4, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_array_get_string" ->
           assign
             (Printf.sprintf "__toml_array_get(0, %s, %s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_toml_array_get_i64" ->
           assign
             (Printf.sprintf "__toml_array_get(1, %s, %s, %s, %s, %s, 0)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_toml_table_key_at" ->
           assign
             (Printf.sprintf "__toml_table_key_at(%s, %s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_toml_set_string" ->
           assign
             (Printf.sprintf "__toml_set_str(1, true, %s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_toml_set_datetime" ->
           assign
             (Printf.sprintf "__toml_set_str(5, true, %s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_toml_array_push_string" ->
           assign
             (Printf.sprintf "__toml_set_str(1, false, %s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_toml_array_push_datetime" ->
           assign
             (Printf.sprintf "__toml_set_str(5, false, %s, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_toml_set_i64" ->
           assign
             (Printf.sprintf "__toml_set_num(0, true, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_set_f64" ->
           assign
             (Printf.sprintf "__toml_set_num(1, true, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_set_bool" ->
           assign
             (Printf.sprintf "__toml_set_num(2, true, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_array_push_i64" ->
           assign
             (Printf.sprintf "__toml_set_num(0, false, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_array_push_f64" ->
           assign
             (Printf.sprintf "__toml_set_num(1, false, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_array_push_bool" ->
           assign
             (Printf.sprintf "__toml_set_num(2, false, %s, %s, %s, %s)" (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_toml_set_table" ->
           assign
             (Printf.sprintf "__toml_set_table(false, %s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_toml_array_push_table" ->
           assign
             (Printf.sprintf "__toml_set_table(true, %s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_toml_remove" ->
           assign
             (Printf.sprintf "__toml_remove(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_toml_stringify" ->
           assign
             (Printf.sprintf "__toml_stringify(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_yaml_parse" ->
           assign
             (Printf.sprintf "__yaml_parse(%s, %s, null)" (arg 0) (arg 1))
       | "sa_yaml_parse_at" ->
           assign
             (Printf.sprintf "__yaml_parse(%s, %s, Math.trunc(%s))"
                (arg 0) (arg 1) (arg 2))
       | "sa_yaml_count_documents" ->
           assign
             (Printf.sprintf "__yaml_count(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_yaml_free" ->
           assign
             (Printf.sprintf "(__yaml_docs.delete(Math.trunc(%s)) ? 0 : 2)" (arg 0))
       | "sa_yaml_last_error" ->
           assign
             (Printf.sprintf "__yaml_last_error(%s, %s)" (arg 0) (arg 1))
       | "sa_yaml_kind" ->
           assign
             (Printf.sprintf "__yaml_kind(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_get_string" ->
           assign
             (Printf.sprintf "__yaml_get_string(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_yaml_get_i64" ->
           assign
             (Printf.sprintf "__yaml_get_num(0, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_get_f64" ->
           assign
             (Printf.sprintf "__yaml_get_num(1, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_get_bool" ->
           assign
             (Printf.sprintf "__yaml_get_num(2, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_array_len" ->
           assign
             (Printf.sprintf "__yaml_get_num(3, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_table_len" ->
           assign
             (Printf.sprintf "__yaml_get_num(4, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_array_get_string" ->
           assign
             (Printf.sprintf "__yaml_array_get_string(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_yaml_array_get_i64" ->
           assign
             (Printf.sprintf "__yaml_array_get_i64(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_yaml_table_key_at" ->
           assign
             (Printf.sprintf "__yaml_table_key_at(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_yaml_new" ->
           assign "__yaml_new()"
       | "sa_yaml_set_string" ->
           assign
             (Printf.sprintf "__yaml_set_str(true, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_yaml_array_push_string" ->
           assign
             (Printf.sprintf "__yaml_set_str(false, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_yaml_set_i64" ->
           assign
             (Printf.sprintf "__yaml_set_num(0, true, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_set_f64" ->
           assign
             (Printf.sprintf "__yaml_set_num(1, true, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_set_bool" ->
           assign
             (Printf.sprintf "__yaml_set_num(2, true, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_array_push_i64" ->
           assign
             (Printf.sprintf "__yaml_set_num(0, false, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_array_push_f64" ->
           assign
             (Printf.sprintf "__yaml_set_num(1, false, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_array_push_bool" ->
           assign
             (Printf.sprintf "__yaml_set_num(2, false, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_yaml_set_null" ->
           assign
             (Printf.sprintf "__yaml_set_kind(1, true, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_yaml_set_table" ->
           assign
             (Printf.sprintf "__yaml_set_kind(7, true, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_yaml_array_push_null" ->
           assign
             (Printf.sprintf "__yaml_set_kind(1, false, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_yaml_array_push_table" ->
           assign
             (Printf.sprintf "__yaml_set_kind(7, false, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_yaml_remove" ->
           assign
             (Printf.sprintf "__yaml_remove(%s, %s, %s)" (arg 0) (arg 1) (arg 2))
       | "sa_yaml_stringify" ->
           assign
             (Printf.sprintf "__yaml_stringify(false, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_yaml_to_json" ->
           assign
             (Printf.sprintf "__yaml_stringify(true, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_parse_set_cookie" ->
           assign
             (Printf.sprintf "__cookie_parse(%s, %s)" (arg 0) (arg 1))
       | "sa_cookie_last_error" ->
           assign
             (Printf.sprintf "__cookie_last_error(%s, %s)" (arg 0) (arg 1))
       | "sa_cookie_free" ->
           assign
             (Printf.sprintf "(__cookies.delete(Math.trunc(%s)) ? 0 : 2)"
                (arg 0))
       | "sa_cookie_new" ->
           assign
             (Printf.sprintf "__cookie_new(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_cookie_name" ->
           assign
             (Printf.sprintf "__cookie_get_str(0, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_value" ->
           assign
             (Printf.sprintf "__cookie_get_str(1, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_domain" ->
           assign
             (Printf.sprintf "__cookie_get_str(2, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_path" ->
           assign
             (Printf.sprintf "__cookie_get_str(3, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_serialize" ->
           assign
             (Printf.sprintf "__cookie_get_str(4, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_serialize_pair" ->
           assign
             (Printf.sprintf "__cookie_get_str(5, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_expires" ->
           assign
             (Printf.sprintf "__cookie_get_expiry(0, %s, %s)"
                (arg 0) (arg 1))
       | "sa_cookie_max_age" ->
           assign
             (Printf.sprintf "__cookie_get_expiry(1, %s, %s)"
                (arg 0) (arg 1))
       | "sa_cookie_flags" ->
           assign
             (Printf.sprintf "__cookie_flags(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_cookie_same_site" ->
           assign
             (Printf.sprintf "__cookie_get_flag(0, %s, %s)" (arg 0) (arg 1))
       | "sa_cookie_is_host_only" ->
           assign
             (Printf.sprintf "__cookie_get_flag(1, %s, %s)" (arg 0) (arg 1))
       | "sa_cookie_set_domain" ->
           assign
             (Printf.sprintf "__cookie_set_domain(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_set_path" ->
           assign
             (Printf.sprintf "__cookie_set_path(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_set_expires" ->
           assign
             (Printf.sprintf "__cookie_set_num(0, %s, %s)" (arg 0) (arg 1))
       | "sa_cookie_set_max_age" ->
           assign
             (Printf.sprintf "__cookie_set_num(1, %s, %s)" (arg 0) (arg 1))
       | "sa_cookie_clear_expiry" ->
           assign
             (Printf.sprintf "__cookie_set_num(2, %s, 0)" (arg 0))
       | "sa_cookie_set_secure" ->
           assign
             (Printf.sprintf "__cookie_set_num(3, %s, %s)" (arg 0) (arg 1))
       | "sa_cookie_set_http_only" ->
           assign
             (Printf.sprintf "__cookie_set_num(4, %s, %s)" (arg 0) (arg 1))
       | "sa_cookie_set_partitioned" ->
           assign
             (Printf.sprintf "__cookie_set_num(5, %s, %s)" (arg 0) (arg 1))
       | "sa_cookie_set_same_site" ->
           assign
             (Printf.sprintf "__cookie_set_num(6, %s, %s)" (arg 0) (arg 1))
       | "sa_cookie_is_expired" ->
           assign
             (Printf.sprintf "__cookie_is_expired(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_domain_match" ->
           assign
             (Printf.sprintf "__cookie_match(0, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_cookie_path_match" ->
           assign
             (Printf.sprintf "__cookie_match(1, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_cookie_header_pair_count" ->
           assign
             (Printf.sprintf "__cookie_header_count(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_header_pair_at" ->
           assign
             (Printf.sprintf "__cookie_header_at(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_jar_new" ->
           assign "__cookie_jar_new()"
       | "sa_cookie_jar_free" ->
           assign
             (Printf.sprintf "(__cookie_jars.delete(Math.trunc(%s)) ? 0 : 2)"
                (arg 0))
       | "sa_cookie_jar_set_policy" ->
           assign
             (Printf.sprintf "__cookie_jar_set_policy(%s, %s)"
                (arg 0) (arg 1))
       | "sa_cookie_jar_policy" ->
           assign
             (Printf.sprintf "__cookie_jar_policy(%s, %s)" (arg 0) (arg 1))
       | "sa_cookie_jar_store" ->
           assign
             (Printf.sprintf
                "__ck_jar_store_at(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_cookie_jar_header" ->
           assign
             (Printf.sprintf
                "__ck_jar_header_at(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_cookie_jar_count" ->
           assign
             (Printf.sprintf "__cookie_jar_count(%s, %s)" (arg 0) (arg 1))
       | "sa_cookie_jar_at" ->
           assign
             (Printf.sprintf "__cookie_jar_at(%s, %s)" (arg 0) (arg 1))
       | "sa_cookie_jar_clear" ->
           assign (Printf.sprintf "__cookie_jar_clear(%s)" (arg 0))
       | "sa_cookie_jar_evict_expired" ->
           assign
             (Printf.sprintf "__cookie_jar_evict(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_jar_save" ->
           assign
             (Printf.sprintf "__cookie_jar_save(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_cookie_jar_load" ->
           assign
             (Printf.sprintf "__cookie_jar_load(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_cookie_jar_request_header" ->
           assign
             (Printf.sprintf
                "__cookie_jar_request_header(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_cookie_jar_store_response" ->
           assign
             (Printf.sprintf
                "__cookie_jar_store_response(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_multipart_parse" ->
           assign
             (Printf.sprintf "__mp_parse(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_multipart_free" ->
           assign
             (Printf.sprintf "(__mp_parsed.delete(Math.trunc(%s)) ? 0 : 2)"
                (arg 0))
       | "sa_std_multipart_count" ->
           assign
             (Printf.sprintf
                "(__mp_parsed.has(Math.trunc(%s)) \
                 ? __mp_parsed.get(Math.trunc(%s)).length : 0)"
                (arg 0) (arg 0))
       | "sa_std_multipart_part_name" ->
           assign
             (Printf.sprintf "__mp_part_field(0, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_multipart_part_filename" ->
           assign
             (Printf.sprintf "__mp_part_field(1, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_multipart_part_content_type" ->
           assign
             (Printf.sprintf "__mp_part_field(2, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_multipart_part_header" ->
           assign
             (Printf.sprintf
                "__mp_part_header(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_std_multipart_part_body" ->
           assign
             (Printf.sprintf "__mp_part_body(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_multipart_builder_new" ->
           assign (Printf.sprintf "__mp_builder_new(%s)" (arg 0))
       | "sa_std_multipart_builder_free" ->
           assign
             (Printf.sprintf
                "(__mp_builders.delete(Math.trunc(%s)) ? 0 : 2)" (arg 0))
       | "sa_std_multipart_builder_add_field" ->
           assign
             (Printf.sprintf
                "__mp_builder_add_field(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_multipart_builder_add_file" ->
           assign
             (Printf.sprintf
                "__mp_builder_add_file(%s, %s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7) (arg 8))
       | "sa_std_multipart_builder_boundary" ->
           assign
             (Printf.sprintf "__mp_builder_boundary(0, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_multipart_builder_content_type" ->
           assign
             (Printf.sprintf "__mp_builder_boundary(1, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_multipart_builder_finish" ->
           assign
             (Printf.sprintf "__mp_builder_finish(%s, %s)" (arg 0) (arg 1))
       | "sa_std_multipart_buffer_data" ->
           assign
             (Printf.sprintf
                "(__mp_buffers.has(Math.trunc(%s)) \
                 ? __intern(__ck_bytes(__mp_buffers.get(Math.trunc(%s)))) \
                 : 0)"
                (arg 0) (arg 0))
       | "sa_std_multipart_buffer_len" ->
           assign
             (Printf.sprintf
                "(__mp_buffers.has(Math.trunc(%s)) \
                 ? __mp_buffers.get(Math.trunc(%s)).length : 0)"
                (arg 0) (arg 0))
       | "sa_std_multipart_buffer_free" ->
           assign
             (Printf.sprintf
                "(__mp_buffers.delete(Math.trunc(%s)) ? 0 : 2)" (arg 0))
       | "sa_std_compress_supported" ->
           assign (Printf.sprintf "__comp_supported(%s)" (arg 0))
       | "sa_std_compress_encode" ->
           assign
             (Printf.sprintf "__comp_encode(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_compress_decode" ->
           assign
             (Printf.sprintf "__comp_decode(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_compress_buffer_data" ->
           assign
             (Printf.sprintf
                "(__comp_buffers.has(Math.trunc(%s)) \
                 ? __intern(__comp_buffers.get(Math.trunc(%s))) \
                 : 0)"
                (arg 0) (arg 0))
       | "sa_std_compress_buffer_len" ->
           assign
             (Printf.sprintf
                "(__comp_buffers.has(Math.trunc(%s)) \
                 ? __comp_buffers.get(Math.trunc(%s)).length : 0)"
                (arg 0) (arg 0))
       | "sa_std_compress_buffer_free" ->
           assign
             (Printf.sprintf
                "(__comp_buffers.delete(Math.trunc(%s)) ? 0 : 2)" (arg 0))
       | "sa_md5" | "sa_sha1" | "sa_sha256" | "sa_sha384" | "sa_sha512" ->
           assign
             (Printf.sprintf "__digest(%s, %s, %s, %s)"
                (js_string (String.sub func 3 (String.length func - 3)))
                (arg 0) (arg 1) (arg 2))
       | "sa_hmac_sha1" | "sa_hmac_sha256" | "sa_hmac_sha512" ->
           assign
             (Printf.sprintf "__hmac(%s, %s, %s, %s, %s, %s)"
                (js_string (String.sub func 8 (String.length func - 8)))
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_hmac_sha1_hex" | "sa_hmac_sha256_hex" ->
           assign
             (Printf.sprintf "__hmac_hex(%s, %d, %s, %s, %s, %s, %s, %s, %s)"
                (js_string
                   (if func = "sa_hmac_sha1_hex" then "sha1" else "sha256"))
                (if func = "sa_hmac_sha1_hex" then 40 else 64)
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_pbkdf2_hmac_sha256" ->
           assign
             (Printf.sprintf "__pbkdf2(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_hkdf_sha256" ->
           assign
             (Printf.sprintf "__hkdf(%s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7))
       | "sa_crypto_random_bytes" ->
           assign
             (Printf.sprintf "__crypto_random(%s, %s)" (arg 0) (arg 1))
       | "sa_crypto_timing_safe_equal" ->
           assign
             (Printf.sprintf "__timing_safe_equal(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_base64url_encode" ->
           assign
             (Printf.sprintf "__b64url_encode(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_base64url_decode" ->
           assign
             (Printf.sprintf "__b64url_decode(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_aes_gcm_encrypt" | "sa_aes_gcm_decrypt" ->
           assign
             (Printf.sprintf
                "__aes_gcm(%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)"
                (if func = "sa_aes_gcm_encrypt" then "true" else "false")
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7) (arg 8) (arg 9))
       | "sa_bcrypt_hash" ->
           assign
             (Printf.sprintf "__bcrypt_hash(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_bcrypt_verify" ->
           assign
             (Printf.sprintf "__bcrypt_verify(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_ecdsa_p256_verify" ->
           assign
             (Printf.sprintf "__ecdsa_p256_verify(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_ecdsa_p256_verify_prehashed" ->
           assign
             (Printf.sprintf
                "__ecdsa_p256_verify_prehashed(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_ecdsa_p256_sign" ->
           assign
             (Printf.sprintf "__ecdsa_p256_sign(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_ecdsa_p256_public_key_from_spki" ->
           assign
             (Printf.sprintf "__ecdsa_p256_pk_from_spki(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_ed25519_public_key" ->
           assign
             (Printf.sprintf "__ed25519_public_key(%s, %s)"
                (arg 0) (arg 1))
       | "sa_ed25519_sign" ->
           assign
             (Printf.sprintf "__ed25519_sign(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_ed25519_verify" ->
           assign
             (Printf.sprintf "__ed25519_verify(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_ed25519_public_key_from_spki" ->
           assign
             (Printf.sprintf "__ed25519_pk_from_spki(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_ed25519_seed_from_pkcs8" ->
           assign
             (Printf.sprintf "__ed25519_seed_from_pkcs8(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_ecdsa_signature_der_to_raw" ->
           assign
             (Printf.sprintf "__ecdsa_sig_der_to_raw(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_ecdsa_signature_raw_to_der" ->
           assign
             (Printf.sprintf "__ecdsa_sig_raw_to_der(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_x509_spki" | "sa_x509_subject" | "sa_x509_subject_cn" ->
           assign
             (Printf.sprintf "__x509_field(%d, %s, %s, %s, %s, %s)"
                (if func = "sa_x509_spki" then 0
                 else if func = "sa_x509_subject" then 1 else 2)
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_x509_public_key" ->
           assign
             (Printf.sprintf "__x509_public_key(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_x509_validity" ->
           assign
             (Printf.sprintf "__x509_validity(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_pem_decode" ->
           assign
             (Printf.sprintf "__pem_decode(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_rsa_pkcs1_verify" ->
           assign
             (Printf.sprintf
                "__rsa_pkcs1_verify(%s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7))
       | "sa_rsa_pkcs1_sign" ->
           assign
             (Printf.sprintf
                "__rsa_pkcs1_sign(%s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7))
       | "sa_rsa_oaep_sha256_decrypt" ->
           assign
             (Printf.sprintf
                "__rsa_oaep_decrypt(%s, %s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7) (arg 8))
       | "sa_rsa_generate_keypair" ->
           assign
             (Printf.sprintf
                "__rsa_generate_keypair(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_rsa_jwk_to_spki" ->
           assign
             (Printf.sprintf
                "__rsa_jwk_to_spki(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_rsa_spki_to_jwk" ->
           assign
             (Printf.sprintf "__rsa_spki_to_jwk(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_keyring_available" ->
           assign "__keyring_available()"
       | "sa_keyring_set" ->
           assign
             (Printf.sprintf
                "__keyring_set(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_keyring_get" ->
           assign
             (Printf.sprintf "__keyring_get(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_keyring_remove" ->
           assign
             (Printf.sprintf "__keyring_remove(%s, %s)"
                (arg 0) (arg 1))
       | "sa_growvec_new" ->
           assign
             (Printf.sprintf "__growvec_new(%s, %s)" (arg 0) (arg 1))
       | "sa_growvec_len" ->
           assign (Printf.sprintf "__growvec_len(%s)" (arg 0))
       | "sa_growvec_reserved" ->
           assign (Printf.sprintf "__growvec_reserved(%s)" (arg 0))
       | "sa_growvec_capacity" ->
           assign (Printf.sprintf "__growvec_capacity(%s)" (arg 0))
       | "sa_growvec_is_empty" ->
           assign (Printf.sprintf "__growvec_is_empty(%s)" (arg 0))
       | "sa_growvec_data_ptr" ->
           assign (Printf.sprintf "__growvec_data_ptr(%s)" (arg 0))
       | "sa_growvec_push" ->
           assign
             (Printf.sprintf "__growvec_push(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_growvec_extend_from_slice" ->
           assign
             (Printf.sprintf "__growvec_extend(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_growvec_free" ->
           assign (Printf.sprintf "__growvec_free(%s)" (arg 0))
       | "sa_assert_eq_i64" | "sa_assert_eq_i64_at" ->
           assign
             (Printf.sprintf "__assert_eq(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_esc_html" ->
           assign
             (Printf.sprintf "__esc_html(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_deno_btoa" ->
           assign (Printf.sprintf "__deno_btoa(%s, %s)" (arg 0) (arg 1))
       | "sa_deno_atob" ->
           assign (Printf.sprintf "__deno_atob(%s, %s)" (arg 0) (arg 1))
       | "sa_deno_random_uuid" -> assign "__deno_random_uuid()"
       | "sa_b64dec" | "sa_b64dec_simd" ->
           assign
             (Printf.sprintf "__b64dec(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_hexdec" | "sa_hexdec_simd" ->
           assign
             (Printf.sprintf "__hexdec(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_chan_make" ->
           assign
             (Printf.sprintf "__chan_make(%s, %s)" (arg 0) (arg 1))
       | "sa_chan_send" ->
           assign
             (Printf.sprintf "__chan_send(%s, %s)" (arg 0) (arg 1))
       | "sa_chan_recv" ->
           assign
             (Printf.sprintf "__chan_recv(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_chan_len" ->
           assign (Printf.sprintf "__chan_len(%s, %s)" (arg 0) (arg 1))
       | "sa_chan_cap" ->
           assign (Printf.sprintf "__chan_cap(%s, %s)" (arg 0) (arg 1))
       | "sa_chan_destroy" ->
           assign (Printf.sprintf "__chan_destroy(%s)" (arg 0))
       | "sa_chan_close" ->
           assign (Printf.sprintf "__chan_close(%s)" (arg 0))
       | "sa_chan_select" ->
           assign
             (Printf.sprintf
                "__chan_select(%s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5)
                (arg 6) (arg 7))
       | "sa_sync_mutex_new" ->
           assign (Printf.sprintf "__sync_mutex_new(%s)" (arg 0))
       | "sa_sync_mutex_lock" ->
           assign (Printf.sprintf "__sync_mutex_lock(%s)" (arg 0))
       | "sa_sync_mutex_unlock" ->
           assign (Printf.sprintf "__sync_mutex_unlock(%s)" (arg 0))
       | "sa_sync_mutex_try_lock" ->
           assign
             (Printf.sprintf "__sync_mutex_try_lock(%s, %s)"
                (arg 0) (arg 1))
       | "sa_sync_rwlock_new" ->
           assign (Printf.sprintf "__sync_rwlock_new(%s)" (arg 0))
       | "sa_sync_rwlock_rlock" ->
           assign (Printf.sprintf "__sync_rwlock_rlock(%s)" (arg 0))
       | "sa_sync_rwlock_runlock" ->
           assign (Printf.sprintf "__sync_rwlock_runlock(%s)" (arg 0))
       | "sa_sync_rwlock_lock" ->
           assign (Printf.sprintf "__sync_rwlock_lock(%s)" (arg 0))
       | "sa_sync_rwlock_unlock" ->
           assign (Printf.sprintf "__sync_rwlock_unlock(%s)" (arg 0))
       | "sa_sync_once_new" ->
           assign (Printf.sprintf "__sync_once_new(%s)" (arg 0))
       | "sa_sync_once_do" ->
           assign
             (Printf.sprintf "__sync_once_do(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_sync_waitgroup_new" ->
           assign (Printf.sprintf "__sync_waitgroup_new(%s)" (arg 0))
       | "sa_sync_waitgroup_add" ->
           assign
             (Printf.sprintf "__sync_waitgroup_add(%s, %s)"
                (arg 0) (arg 1))
       | "sa_sync_waitgroup_done" ->
           assign (Printf.sprintf "__sync_waitgroup_done(%s)" (arg 0))
       | "sa_sync_waitgroup_wait" ->
           assign (Printf.sprintf "__sync_waitgroup_wait(%s)" (arg 0))
       | "sa_sync_destroy" ->
           assign (Printf.sprintf "__sync_destroy(%s)" (arg 0))
       | "sa_mfind_u8" ->
           assign
             (Printf.sprintf "__mfind_u8(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_mfind_u32" ->
           assign
             (Printf.sprintf "__mfind_u32(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_term_raw_enter" ->
           assign
             (Printf.sprintf "__term_raw_enter(%s, %s)"
                (arg 0) (arg 1))
       | "sa_term_raw_leave" ->
           assign (Printf.sprintf "__term_raw_leave(%s)" (arg 0))
       | "sa_term_winsize" ->
           assign
             (Printf.sprintf "__term_winsize(%s, %s)"
                (arg 0) (arg 1))
       | "sa_term_epoll_create" ->
           assign
             (Printf.sprintf "__term_epoll_create(%s, %s)"
                (arg 0) (arg 1))
       | "sa_term_epoll_ctl" ->
           assign
             (Printf.sprintf
                "__term_epoll_ctl(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_term_epoll_wait" ->
           assign
             (Printf.sprintf
                "__term_epoll_wait(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_term_epoll_close" ->
           assign
             (Printf.sprintf "__term_epoll_close(%s)" (arg 0))
       | "sa_std_fd_dup_raw" ->
           assign
             (Printf.sprintf "__fd_dup_raw(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_fd_from_raw" ->
           assign
             (Printf.sprintf "__fd_from_raw(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_fd_into_raw" ->
           assign
             (Printf.sprintf "__fd_raw_common(%s, %s, true)"
                (arg 0) (arg 1))
       | "sa_std_fd_as_raw" ->
           assign
             (Printf.sprintf "__fd_raw_common(%s, %s, false)"
                (arg 0) (arg 1))
       | "sa_std_fd_close_raw" ->
           assign (Printf.sprintf "__fd_close_raw(%s)" (arg 0))
       | "sa_std_fd_is_terminal" ->
           assign
             (Printf.sprintf "__fd_is_terminal(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_fd_dup" ->
           assign
             (Printf.sprintf "__fd_dup(%s, %s)" (arg 0) (arg 1))
       | "sa_std_pidfd_kill" ->
           assign
             (Printf.sprintf "__pidfd_signal(%s, 9)" (arg 0))
       | "sa_std_pidfd_send_signal" ->
           assign
             (Printf.sprintf "__pidfd_signal(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_pidfd_wait" ->
           assign
             (Printf.sprintf "__pidfd_wait(%s, %s, false)"
                (arg 0) (arg 1))
       | "sa_std_pidfd_wait_raw" ->
           assign
             (Printf.sprintf "__pidfd_wait(%s, %s, true)"
                (arg 0) (arg 1))
       | "sa_std_pidfd_try_wait" ->
           assign
             (Printf.sprintf "__pidfd_try_wait(%s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_pidfd_try_wait_raw" ->
           assign
             (Printf.sprintf "__pidfd_try_wait(%s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_process_spawn" ->
           assign
             (Printf.sprintf "__proc_spawn(%s, %s, 0, 0, false, 0, %s, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_process_run" ->
           assign
             (Printf.sprintf "__proc_spawn(%s, %s, 0, 0, false, 1, %s, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_process_spawn_cwd" ->
           assign
             (Printf.sprintf
                "__proc_spawn(%s, %s, %s, %s, true, 0, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_process_run_cwd" ->
           assign
             (Printf.sprintf "__proc_spawn(%s, %s, %s, %s, true, 1, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_process_spawn_stream" ->
           assign
             (Printf.sprintf
                "__proc_spawn_stream(%s, %s, 0, 0, false, 1, %s, 0, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_process_spawn_stream_cwd" ->
           assign
             (Printf.sprintf
                "__proc_spawn_stream(%s, %s, %s, %s, true, 1, %s, 0, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_std_process_spawn_bidi" ->
           assign
             (Printf.sprintf
                "__proc_spawn_stream(%s, %s, 0, 0, false, 2, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_std_process_spawn_bidi_cwd" ->
           assign
             (Printf.sprintf
                "__proc_spawn_stream(%s, %s, %s, %s, true, 2, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7))
       | "sa_std_process_exec_capture" ->
           assign
             (Printf.sprintf
                "__proc_exec_capture(%s, %s, 0, 0, false, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_process_exec_capture_cwd" ->
           assign
             (Printf.sprintf
                "__proc_exec_capture(%s, %s, %s, %s, true, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_std_process_exec_command_ext" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"exec\", 5, %s)"
                (String.concat ", " argv))
       | "sa_std_process_run_command_ext" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"run\", 0, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_command_ext" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"spawn\", 0, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_stream_command_ext" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"stream\", 0, %s)"
                (String.concat ", " argv))
       | "sa_std_process_run_command_ext_pidfd" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"run\", 1, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_command_ext_pidfd" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"spawn\", 1, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_stream_command_ext_pidfd" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"stream\", 1, %s)"
                (String.concat ", " argv))
       | "sa_std_process_run_command_ext_uid_gid" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"run\", 2, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_command_ext_uid_gid" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"spawn\", 2, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_stream_command_ext_uid_gid" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"stream\", 2, %s)"
                (String.concat ", " argv))
       | "sa_std_process_run_command_ext_groups" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"run\", 3, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_command_ext_groups" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"spawn\", 3, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_stream_command_ext_groups" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"stream\", 3, %s)"
                (String.concat ", " argv))
       | "sa_std_process_run_command_ext_chroot" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"run\", 4, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_command_ext_chroot" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"spawn\", 4, %s)"
                (String.concat ", " argv))
       | "sa_std_process_spawn_stream_command_ext_chroot" ->
           assign
             (Printf.sprintf "__proc_command_ext(\"stream\", 4, %s)"
                (String.concat ", " argv))
       | "sa_std_process_child_id" ->
           assign
             (Printf.sprintf "__proc_child_id(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_process_wait" ->
           assign
             (Printf.sprintf "__proc_wait(%s, %s, false)"
                (arg 0) (arg 1))
       | "sa_std_process_wait_raw" ->
           assign
             (Printf.sprintf "__proc_wait(%s, %s, true)"
                (arg 0) (arg 1))
       | "sa_std_process_try_wait" ->
           assign
             (Printf.sprintf "__proc_try_wait(%s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_process_try_wait_raw" ->
           assign
             (Printf.sprintf "__proc_try_wait(%s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_process_kill" ->
           assign (Printf.sprintf "__proc_kill(%s)" (arg 0))
       | "sa_std_process_send_signal" ->
           assign
             (Printf.sprintf "__proc_send_signal(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_process_send_process_group_signal" ->
           assign
             (Printf.sprintf "__proc_group_signal(%s, %s, false)"
                (arg 0) (arg 1))
       | "sa_std_process_kill_process_group" ->
           assign
             (Printf.sprintf "__proc_group_signal(%s, 9, true)"
                (arg 0))
       | "sa_std_process_pidfd" ->
           assign
             (Printf.sprintf "__proc_pidfd(%s, %s, false)"
                (arg 0) (arg 1))
       | "sa_std_process_into_pidfd" ->
           assign
             (Printf.sprintf "__proc_pidfd(%s, %s, true)"
                (arg 0) (arg 1))
       | "sa_std_process_read_stdout" ->
           assign
             (Printf.sprintf "__proc_read_pipe(%s, 0, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_process_read_stderr" ->
           assign
             (Printf.sprintf "__proc_read_pipe(%s, 1, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_process_close" ->
           assign (Printf.sprintf "__proc_close(%s)" (arg 0))
       | "sa_std_process_abort" -> assign "__proc_abort()"
       | "sa_std_process_exit_status_code" ->
           assign (Printf.sprintf "__proc_exit_code(%s)" (arg 0))
       | "sa_std_process_exit_status_signal" ->
           assign
             (Printf.sprintf "__proc_status_signal(%s)" (arg 0))
       | "sa_std_process_exit_status_core_dumped" ->
           assign (Printf.sprintf "__proc_status_core(%s)" (arg 0))
       | "sa_std_process_exit_status_stopped_signal" ->
           assign
             (Printf.sprintf "__proc_status_stopped(%s)" (arg 0))
       | "sa_std_process_exit_status_continued" ->
           assign
             (Printf.sprintf "(Math.trunc(%s) === 65535 ? 1 : 0)"
                (arg 0))
       | "sa_std_process_id" ->
           assign "(typeof process !== \"undefined\" ? process.pid : 0)"
       | "sa_std_process_parent_id" ->
           assign "(typeof process !== \"undefined\" ? process.ppid : 0)"
       | "sa_std_process_user_id" ->
           assign
             "(typeof process !== \"undefined\" && process.getuid \
               ? process.getuid() : 0)"
       | "sa_std_process_group_id" ->
           assign
             "(typeof process !== \"undefined\" && process.getgid \
               ? process.getgid() : 0)"
       | "sa_task_spawn" ->
           assign
             (Printf.sprintf "__task_spawn(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_task_spawn_supervised" ->
           assign
             (Printf.sprintf "__task_spawn(%s, %s, %s)"
                (arg 0) (arg 1) (arg 4))
       | "sa_task_detach" ->
           assign (Printf.sprintf "__task_detach(%s)" (arg 0))
       | "sa_task_current" | "sa_task_live_count" ->
           assign (Printf.sprintf "__task_store_zero(%s)" (arg 0))
       | "sa_task_deadlock_guard_arm" | "sa_task_join"
       | "sa_task_yield" -> assign "0"
       | "sa_task_trap_info" -> assign "2"
       | "sa_task_monitor" ->
           assign
             (Printf.sprintf "__task_monitor(%s, %s)"
                (arg 0) (arg 1))
       | "sa_task_net_wait" ->
           assign
             (Printf.sprintf "__task_net_wait(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_task_sleep_ms" ->
           assign (Printf.sprintf "__task_sleep_ms(%s)" (arg 0))
       | "sa_task_sleep_ns" ->
           assign (Printf.sprintf "__task_sleep_ns(%s)" (arg 0))
       | "sa_thread_local_supported" ->
           assign
             (Printf.sprintf "__thread_local_supported(%s)" (arg 0))
       | "sa_thread_local_slot" ->
           assign (Printf.sprintf "__thread_local_slot(%s)" (arg 0))
       | "sa_thread_current_id" -> assign "__thread_current_id()"
       | "sa_thread_yield_now" -> assign "0"
       | "sa_thread_as_pthread_t" | "sa_thread_into_pthread_t" ->
           assign
             (Printf.sprintf "__thread_pthread_t(%s, %s)"
                (arg 0) (arg 1))
       | "sa_thread_raw_pthread_join" ->
           let out = if List.length argv > 1 then arg 1 else "0" in
           let has = if List.length argv > 1 then "true" else "false" in
           assign
             (Printf.sprintf "__thread_raw_join(%s, %s, %s)"
                (arg 0) out has)
       | "pthread_spawn" ->
           assign
             (Printf.sprintf "__pthread_spawn(%s, %s)"
                (arg 0) (arg 1))
       | "pthread_spawn_detached" ->
           assign
             (Printf.sprintf "__pthread_spawn_detached(%s, %s)"
                (arg 0) (arg 1))
       | "sa_pthread_join" -> assign "0"
       | "pthread_drop" -> assign "0"
       | "sa_coop_take_result" ->
           assign (Printf.sprintf "__coop_take_result(%s)" (arg 0))
       | "sa_coop_finish" -> assign "0"
       | "sa_coop_run_main" ->
           assign
             (Printf.sprintf "__coop_run_main(%s, %s)"
                (arg 0) (arg 1))
       | "sa_modstate_get_u64" ->
           assign (Printf.sprintf "__modstate_get(%s)" (arg 0))
       | "sa_modstate_set_u64" ->
           assign
             (Printf.sprintf "__modstate_set(%s, %s)"
                (arg 0) (arg 1))
       | "sa_test_debug_i64" ->
           assign
             (Printf.sprintf "__test_debug_i64(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_test_fallible_i32_value" ->
           assign (Printf.sprintf "[0, %s]" (arg 0))
       | "sa_js_make_callback" ->
           assign (Printf.sprintf "__js_make_callback(%s)" (arg 0))
       | "sa_js_callback_poll" ->
           assign
             (Printf.sprintf "__js_callback_poll(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_js_value_release" ->
           assign (Printf.sprintf "__js_value_release(%s)" (arg 0))
       | "ee_new" -> assign "__ee_new()"
       | "ee_max_listeners" -> assign "10"
       | "ee_on" ->
           assign
             (Printf.sprintf "__ee_on(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "ee_emit" ->
           assign
             (Printf.sprintf "__ee_emit(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "fd_open" | "fd_read" -> assign "3"
       | "fd_close" | "sqlite3_prepare" | "sqlite3_finalize"
       | "dlclose" -> assign "0"
       | "signal" -> assign (arg 0)
       | "sqlite3_step" -> assign "1"
       | "dlopen" | "dlsym" -> assign "__dl_block()"
       | "npm_totalmem" -> assign "__npm_totalmem()"
       | "npm_parallelism" -> assign "__npm_parallelism()"
       | "npm_isabs" | "npm_ns_isabs" ->
           assign
             (Printf.sprintf "__npm_isabs(%s, %s)" (arg 0) (arg 1))
       | "npm_iseq" | "npm_ns_iseq" ->
           assign
             (Printf.sprintf "__npm_iseq(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "os_user_info" -> assign "__os_user_info()"
       | "ui_username" ->
           assign
             (Printf.sprintf "__ui_username(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_pty_spawn" ->
           assign
             (Printf.sprintf
                "__pty_spawn(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5)
                (arg 6))
       | "sa_pty_read" ->
           assign
             (Printf.sprintf "__pty_read(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_pty_write" ->
           assign
             (Printf.sprintf "__pty_write(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_pty_poll" ->
           assign
             (Printf.sprintf "__pty_poll(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_pty_resize" ->
           assign
             (Printf.sprintf "__pty_resize(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_pty_winsize" ->
           assign
             (Printf.sprintf "__pty_winsize(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_pty_pid" ->
           assign
             (Printf.sprintf "__pty_pid(%s, %s)" (arg 0) (arg 1))
       | "sa_pty_kill" ->
           assign
             (Printf.sprintf "__pty_kill(%s, %s)" (arg 0) (arg 1))
       | "sa_pty_try_wait" ->
           assign
             (Printf.sprintf "__pty_try_wait(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_pty_close" ->
           assign (Printf.sprintf "__pty_close(%s)" (arg 0))
       | "sa_net_ipv4_parse_ascii" ->
           assign
             (Printf.sprintf "__net_ascii_parse(0, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_ipv6_parse_ascii" ->
           assign
             (Printf.sprintf "__net_ascii_parse(1, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_socket_addr_v4_parse_ascii" ->
           assign
             (Printf.sprintf "__net_ascii_parse(2, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_socket_addr_v6_parse_ascii" ->
           assign
             (Printf.sprintf "__net_ascii_parse(3, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_ipv4_format_ascii" ->
           assign
             (Printf.sprintf
                "__net_ascii_format(0, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_net_ipv6_format_ascii" ->
           assign
             (Printf.sprintf
                "__net_ascii_format(1, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_net_socket_addr_v4_format_ascii" ->
           assign
             (Printf.sprintf
                "__net_ascii_format(2, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_net_socket_addr_v6_format_ascii" ->
           assign
             (Printf.sprintf
                "__net_ascii_format(3, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_net_addr_host" ->
           assign (Printf.sprintf "__net_addr_host(%s)" (arg 0))
       | "sa_net_addr_host_len" ->
           assign (Printf.sprintf "__net_addr_host_len(%s)" (arg 0))
       | "sa_net_addr_port" ->
           assign (Printf.sprintf "__net_addr_port(%s)" (arg 0))
       | "sa_net_addr_family" ->
           assign (Printf.sprintf "__net_addr_family(%s)" (arg 0))
       | "sa_net_addr_scope_id" ->
           assign (Printf.sprintf "__net_addr_scope_id(%s)" (arg 0))
       | "sa_net_addr_free" ->
           assign (Printf.sprintf "__net_addr_free(%s)" (arg 0))
       | "sa_std_net_addr_format" ->
           assign
             (Printf.sprintf "__net_addr_format(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_to_socket_addr_first" ->
           assign
             (Printf.sprintf "__net_to_addr(%s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_to_socket_addr_list" ->
           assign
             (Printf.sprintf "__net_to_addr(%s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_addr_list_next" ->
           assign
             (Printf.sprintf "__net_addr_list_next(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_net_addr_list_remaining" ->
           assign
             (Printf.sprintf "__net_addr_list_remaining(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_addr_list_reset" ->
           assign (Printf.sprintf "__net_addr_list_reset(%s)" (arg 0))
       | "sa_std_net_addr_list_free" ->
           assign (Printf.sprintf "__net_addr_list_free(%s)" (arg 0))
       | "sa_std_net_unix_addr_from_pathname" ->
           assign
             (Printf.sprintf "__net_unix_from(%s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_net_unix_addr_from_abstract_name" ->
           assign
             (Printf.sprintf "__net_unix_from(%s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_unix_addr_kind" ->
           assign (Printf.sprintf "__net_unix_kind(%s)" (arg 0))
       | "sa_net_unix_addr_is_unnamed" ->
           assign (Printf.sprintf "__net_unix_is_unnamed(%s)" (arg 0))
       | "sa_net_unix_addr_path_ptr" ->
           assign (Printf.sprintf "__net_unix_ptr(%s, 1)" (arg 0))
       | "sa_net_unix_addr_path_len" ->
           assign (Printf.sprintf "__net_unix_len(%s, 1)" (arg 0))
       | "sa_net_unix_addr_abstract_ptr" ->
           assign (Printf.sprintf "__net_unix_ptr(%s, 2)" (arg 0))
       | "sa_net_unix_addr_abstract_len" ->
           assign (Printf.sprintf "__net_unix_len(%s, 2)" (arg 0))
       | "sa_net_unix_addr_free" ->
           assign (Printf.sprintf "__net_unix_free(%s)" (arg 0))
       | "sa_net_tcp_listener_bind" ->
           assign
             (Printf.sprintf "__legacy_tcp_open(%s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_tcp_connect" ->
           assign
             (Printf.sprintf "__legacy_tcp_open(%s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_tcp_listener_accept" ->
           assign (Printf.sprintf "__legacy_tcp_accept(%s)" (arg 0))
       | "sa_net_tcp_listener_local_addr" ->
           assign
             (Printf.sprintf "__legacy_addr_pair(__net_listeners, %s, 0)"
                (arg 0))
       | "sa_net_tcp_stream_peer_addr" ->
           assign
             (Printf.sprintf "__legacy_addr_handle(__net_streams, %s, 1)"
                (arg 0))
       | "sa_net_tcp_stream_read" ->
           assign
             (Printf.sprintf "__legacy_tcp_read(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_tcp_stream_write_all" ->
           assign
             (Printf.sprintf "__legacy_tcp_write_all(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_tcp_stream_read_exact" ->
           assign
             (Printf.sprintf "__legacy_tcp_read_exact(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_tcp_stream_peek" ->
           assign
             (Printf.sprintf "__legacy_tcp_peek(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_tcp_stream_write" ->
           assign
             (Printf.sprintf "__legacy_tcp_write(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_tcp_stream_flush" -> assign "0"
       | "sa_net_tcp_stream_shutdown" ->
           assign
             (Printf.sprintf "__legacy_tcp_shutdown(%s, %s)"
                (arg 0) (arg 1))
       | "sa_net_tcp_stream_close" ->
           assign
             (Printf.sprintf "__legacy_close_pair(__net_streams, %s)"
                (arg 0))
       | "sa_net_tcp_listener_close" ->
           assign
             (Printf.sprintf "__legacy_close_pair(__net_listeners, %s)"
                (arg 0))
       | "sa_net_tcp_stream_set_read_timeout" ->
           assign
             (Printf.sprintf
                "__legacy_opt_set(__net_streams, %s, \"rtime\", %s)"
                (arg 0) (arg 1))
       | "sa_net_tcp_stream_set_write_timeout" ->
           assign
             (Printf.sprintf
                "__legacy_opt_set(__net_streams, %s, \"wtime\", %s)"
                (arg 0) (arg 1))
       | "sa_net_tcp_stream_set_nodelay" ->
           assign
             (Printf.sprintf
                "__legacy_opt_set(__net_streams, %s, \"nodelay\", %s)"
                (arg 0) (arg 1))
       | "sa_net_tcp_stream_set_ttl" ->
           assign
             (Printf.sprintf
                "__legacy_opt_set(__net_streams, %s, \"ttl\", %s)"
                (arg 0) (arg 1))
       | "sa_net_tcp_stream_set_nonblocking" ->
           assign
             (Printf.sprintf "__net_set_nonblocking(__net_streams, %s, %s)"
                (arg 0) (arg 1))
       | "sa_net_udp_bind" ->
           assign
             (Printf.sprintf "__legacy_udp_bind(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_udp_connect" ->
           assign
             (Printf.sprintf "__legacy_udp_connect(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_net_udp_local_addr" ->
           assign
             (Printf.sprintf "__legacy_addr_handle(__net_udps, %s, 0)"
                (arg 0))
       | "sa_net_udp_send" ->
           assign
             (Printf.sprintf "__legacy_udp_send(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_udp_recv" ->
           assign
             (Printf.sprintf "__legacy_udp_recv_from(%s, %s, %s, 0, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_udp_peek" ->
           assign
             (Printf.sprintf "__legacy_udp_recv_from(%s, %s, %s, 0, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_net_udp_send_to" ->
           assign
             (Printf.sprintf
                "__legacy_udp_send_to(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_net_udp_recv_from" ->
           assign
             (Printf.sprintf
                "__legacy_udp_recv_from(%s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_net_udp_peek_from" ->
           assign
             (Printf.sprintf
                "__legacy_udp_recv_from(%s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_net_udp_set_read_timeout" ->
           assign
             (Printf.sprintf
                "__legacy_opt_set(__net_udps, %s, \"rtime\", %s)"
                (arg 0) (arg 1))
       | "sa_net_udp_set_write_timeout" ->
           assign
             (Printf.sprintf
                "__legacy_opt_set(__net_udps, %s, \"wtime\", %s)"
                (arg 0) (arg 1))
       | "sa_net_udp_set_broadcast" ->
           assign
             (Printf.sprintf
                "__legacy_opt_set(__net_udps, %s, \"bcast\", %s)"
                (arg 0) (arg 1))
       | "sa_net_udp_set_ttl" ->
           assign
             (Printf.sprintf
                "__legacy_opt_set(__net_udps, %s, \"ttl\", %s)"
                (arg 0) (arg 1))
       | "sa_net_udp_set_nonblocking" ->
           assign
             (Printf.sprintf "__net_set_nonblocking(__net_udps, %s, %s)"
                (arg 0) (arg 1))
       | "sa_net_udp_set_multicast_loop_v4" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"mloop4\", %s)"
                (arg 0) (arg 1))
       | "sa_net_udp_set_multicast_ttl_v4" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"mttl4\", %s)"
                (arg 0) (arg 1))
       | "sa_net_udp_join_multicast_v4" | "sa_net_udp_leave_multicast_v4"
       | "sa_net_udp_join_multicast_v6" | "sa_net_udp_leave_multicast_v6" ->
           assign (Printf.sprintf "__legacy_udp_member(%s)" (arg 0))
       | "sa_net_udp_close" ->
           assign
             (Printf.sprintf "__legacy_close_pair(__net_udps, %s)[0]"
                (arg 0))
       | "sa_std_tls_client_supported" ->
           assign (Printf.sprintf "__tls_supported(%s)" (arg 0))
       | "sa_std_tls_client_config_new" ->
           assign (Printf.sprintf "__tls_config_new(%s)" (arg 0))
       | "sa_std_tls_client_config_free" ->
           assign (Printf.sprintf "__tls_config_free(%s)" (arg 0))
       | "sa_std_tls_client_config_set_server_name" ->
           assign
             (Printf.sprintf "__tls_config_set_server_name(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_tls_client_config_add_ca_file" ->
           assign
             (Printf.sprintf "__tls_config_add_ca_file(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_tls_client_config_add_ca_memory" ->
           assign
             (Printf.sprintf "__tls_config_add_ca_memory(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_tls_client_config_set_insecure_no_verification" ->
           assign
             (Printf.sprintf "__tls_config_set_flag(%s, %s, \"insecure\")"
                (arg 0) (arg 1))
       | "sa_std_tls_client_config_set_verify_self_signed" ->
           assign
             (Printf.sprintf "__tls_config_set_flag(%s, %s, \"verifySs\")"
                (arg 0) (arg 1))
       | "sa_std_tls_client_connect" ->
           assign
             (Printf.sprintf "__tls_connect(%s, %s, %s, 0, %s, null)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_client_connect_config" ->
           assign
             (Printf.sprintf "__tls_connect(%s, %s, %s, %s, %s, null)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_tls_client_start_tls" ->
           assign
             (Printf.sprintf "__tls_connect(%s, %s, 0, %s, %s, %s)"
                (arg 1) (arg 2) (arg 3) (arg 4) (arg 0))
       | "sa_std_tls_client_read" ->
           assign
             (Printf.sprintf "__tls_read(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_client_write" ->
           assign
             (Printf.sprintf "__tls_write(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_client_close" ->
           assign (Printf.sprintf "__tls_close(%s)" (arg 0))
       | "sa_std_tls_client_add_ca_file" ->
           assign
             (Printf.sprintf "__tls_add_ca_file(%s, %s)" (arg 0) (arg 1))
       | "sa_std_tls_client_peer_cert_json" ->
           assign
             (Printf.sprintf "__tls_peer_cert_json(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_tls_client_status_json" ->
           assign (Printf.sprintf "__tls_status_json(%s)" (arg 0))
       | "sa_std_tls_client_buffer_data" ->
           assign (Printf.sprintf "__tls_buffer_data(%s)" (arg 0))
       | "sa_std_tls_client_buffer_len" ->
           assign (Printf.sprintf "__tls_buffer_len(%s)" (arg 0))
       | "sa_std_tls_client_buffer_free" ->
           assign (Printf.sprintf "__tls_buffer_free(%s)" (arg 0))
       | "sa_std_tls_server_supported" ->
           assign (Printf.sprintf "__tlssrv_supported(%s)" (arg 0))
       | "sa_std_tls_server_ctx_create" ->
           assign
             (Printf.sprintf
                "__tlssrv_ctx_create(%s, %s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_tls_server_ctx_create_memory" ->
           assign
             (Printf.sprintf
                "__tlssrv_ctx_create(%s, %s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_tls_server_ctx_free" ->
           assign (Printf.sprintf "__tlssrv_ctx_free(%s)" (arg 0))
       | "sa_std_tls_server_ctx_set_alpn" ->
           assign
             (Printf.sprintf "__tlssrv_ctx_set_alpn(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_tls_server_ctx_require_client_cert" ->
           assign
             (Printf.sprintf
                "__tlssrv_ctx_require_client_cert(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_tls_server_ctx_set_version_bounds" ->
           assign
             (Printf.sprintf
                "__tlssrv_ctx_set_version_bounds(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_tls_server_accept" ->
           assign
             (Printf.sprintf "__tlssrv_accept(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_tls_server_read" ->
           assign
             (Printf.sprintf "__tlssrv_read(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_server_write" ->
           assign
             (Printf.sprintf "__tlssrv_write(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_server_close" ->
           assign (Printf.sprintf "__tlssrv_close(%s)" (arg 0))
       | "sa_std_tls_server_negotiated_json" ->
           assign
             (Printf.sprintf "__tlssrv_negotiated_json(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_tls_server_peer_cert_chain_json" ->
           assign
             (Printf.sprintf "__tlssrv_peer_cert_chain_json(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_tls_server_session_verify_result" ->
           assign
             (Printf.sprintf "__tlssrv_session_verify_result(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_tls_server_status_json" ->
           assign (Printf.sprintf "__tlssrv_status_json(%s)" (arg 0))
       | "sa_std_tls_server_buffer_data" ->
           assign (Printf.sprintf "__tlssrv_buffer_data(%s)" (arg 0))
       | "sa_std_tls_server_buffer_len" ->
           assign (Printf.sprintf "__tlssrv_buffer_len(%s)" (arg 0))
       | "sa_std_tls_server_buffer_free" ->
           assign (Printf.sprintf "__tlssrv_buffer_free(%s)" (arg 0))
       | "sa_std_tls_shaped_supported" ->
           assign (Printf.sprintf "__tls_supported(%s)" (arg 0))
       | "sa_std_tls_shaped_connect" ->
           assign
             (Printf.sprintf
                "__tls_shaped_connect(%s, %s, %s, %s, %s, %s, null)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_std_tls_shaped_start_tls" ->
           assign
             (Printf.sprintf
                "__tls_shaped_connect(%s, %s, 0, %s, %s, %s, %s)"
                (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 0))
       | "sa_std_tls_shaped_read" ->
           assign
             (Printf.sprintf "__tls_read(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_shaped_write" ->
           assign
             (Printf.sprintf "__tls_write(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_shaped_close" ->
           assign (Printf.sprintf "__tls_shaped_close(%s)" (arg 0))
       | "sa_std_tls_shaped_negotiated_json" ->
           assign
             (Printf.sprintf
                "__tls_shaped_negotiated_json(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_tls_shaped_peer_cert_chain_json" ->
           assign
             (Printf.sprintf
                "__tls_shaped_peer_cert_chain_json(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_tls_shaped_session_blob" ->
           assign
             (Printf.sprintf "__tls_shaped_session_blob(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_tls_shaped_hello_ja3" ->
           assign
             (Printf.sprintf
                "__tls_shaped_hello(%s, %s, %s, %s, 0)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_shaped_hello_ja3_string" ->
           assign
             (Printf.sprintf
                "__tls_shaped_hello(%s, %s, %s, %s, 1)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_shaped_hello_ja4" ->
           assign
             (Printf.sprintf
                "__tls_shaped_hello(%s, %s, %s, %s, 2)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_tls_shaped_buffer_data" ->
           assign
             (Printf.sprintf "__tls_shaped_buffer_data(%s)" (arg 0))
       | "sa_std_tls_shaped_buffer_len" ->
           assign
             (Printf.sprintf "__tls_shaped_buffer_len(%s)" (arg 0))
       | "sa_std_tls_shaped_buffer_free" ->
           assign
             (Printf.sprintf "__tls_shaped_buffer_free(%s)" (arg 0))
       | "sa_std_dtls_supported" ->
           assign (Printf.sprintf "__dtls_supported(%s)" (arg 0))
       | "sa_std_dtls_server_ctx_create" ->
           assign
             (Printf.sprintf
                "__dtls_ctx_create(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_dtls_server_ctx_free" ->
           assign (Printf.sprintf "__dtls_ctx_free(%s)" (arg 0))
       | "sa_std_dtls_server_accept" ->
           assign
             (Printf.sprintf "__dtls_accept(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_dtls_server_read" ->
           assign
             (Printf.sprintf "__dtls_read(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_dtls_server_write" ->
           assign
             (Printf.sprintf "__dtls_write(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_dtls_server_close" ->
           assign (Printf.sprintf "__dtls_close(%s)" (arg 0))
       | "sa_std_dtls_status_json" ->
           assign (Printf.sprintf "__dtls_status_json(%s)" (arg 0))
       | "sa_std_dtls_buffer_data" ->
           assign (Printf.sprintf "__dtls_buffer_data(%s)" (arg 0))
       | "sa_std_dtls_buffer_len" ->
           assign (Printf.sprintf "__dtls_buffer_len(%s)" (arg 0))
       | "sa_std_dtls_buffer_free" ->
           assign (Printf.sprintf "__dtls_buffer_free(%s)" (arg 0))
       | "sa_std_quic_supported" | "sa_std_http3_supported" ->
           assign (Printf.sprintf "__quic_supported(%s)" (arg 0))
       | "sa_std_quic_endpoint_create"
       | "sa_std_http3_session_create" ->
           assign (Printf.sprintf "__quic_create(%s)" (arg 0))
       | "sa_std_quic_client_connect" ->
           assign (Printf.sprintf "__quic_create(%s)" (arg 10))
       | "sa_std_quic_endpoint_destroy" | "sa_std_quic_conn_close"
       | "sa_std_http3_session_destroy" ->
           assign (Printf.sprintf "__quic_destroy(%s)" (arg 0))
       | "sa_std_quic_server_accept" ->
           assign (Printf.sprintf "__quic_server_accept(%s)" (arg 1))
       | "sa_std_quic_server_listen" ->
           assign
             (Printf.sprintf "__quic_server_listen(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_quic_server_poll"
       | "sa_std_quic_conn_handshake_completed"
       | "sa_std_http3_request_field"
       | "sa_std_http3_submit_response" ->
           assign "-22"
       | "sa_std_quic_conn_poll" ->
           assign (Printf.sprintf "__quic_conn_poll(%s)" (arg 0))
       | "sa_std_quic_stream_open" ->
           assign
             (Printf.sprintf "__quic_stream_open(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_quic_stream_write" ->
           assign (Printf.sprintf "__quic_stream_write(%s)" (arg 5))
       | "sa_std_quic_stream_read" ->
           assign
             (Printf.sprintf "__quic_stream_read(%s, %s, %s, true)"
                (arg 0) (arg 4) (arg 5))
       | "sa_std_http3_stream_read" ->
           assign
             (Printf.sprintf "__quic_stream_read(%s, %s, %s, false)"
                (arg 0) (arg 4) (arg 5))
       | "sa_std_http3_session_bind" ->
           assign
             (Printf.sprintf "__http3_session_bind(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_http3_submit_request" ->
           assign (Printf.sprintf "__http3_submit(%s)" (arg 9))
       | "sa_std_http3_server_next_request" ->
           assign (Printf.sprintf "__http3_submit(%s)" (arg 1))
       | "sa_std_http3_response_status" ->
           assign
             (Printf.sprintf "__http3_response_status(%s)" (arg 2))
       | "sa_std_quic_capabilities_json" ->
           assign
             (Printf.sprintf
                "__quic_json(%s, %s)" (arg 0)
                (js_string
                   "{\"module\":\"quic\",\"supported\":false,\"ngtcp2\":false,\"nghttp3\":false,\"gnutls\":true,\"openssl\":false,\"alpn\":[\"h3\"],\"protocolMachine\":false,\"reason\":\"libngtcp2, libngtcp2_crypto_gnutls, libgnutls and libnghttp3 are required for QUIC sessions\"}"))
       | "sa_std_quic_constants_json" ->
           assign
             (Printf.sprintf
                "__quic_json(%s, %s)" (arg 0)
                (js_string
                   "{\"cc\":{\"RENO\":\"reno\",\"CUBIC\":\"cubic\",\"BBR\":\"bbr\"},\"DEFAULT_CIPHERS\":\"TLS_AES_128_GCM_SHA256:TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_CCM_SHA256\",\"DEFAULT_GROUPS\":\"X25519:P-256:P-384:P-521\",\"ALPN_H3\":\"h3\",\"STREAM_DIRECTION_BIDIRECTIONAL\":0,\"STREAM_DIRECTION_UNIDIRECTIONAL\":1}"))
       | "sa_std_http3_constants_json" ->
           assign
             (Printf.sprintf
                "__quic_json(%s, %s)" (arg 0)
                (js_string
                   "{\"ALPN_H3\":\"h3\",\"RFC_HTTP3\":9114,\"RFC_QPACK\":9204,\"RFC_HTTP_DATAGRAM\":9297,\"RFC_WEBSOCKETS_OVER_HTTP3\":9220}"))
       | "sa_std_quic_buffer_data" ->
           assign (Printf.sprintf "__quic_buffer_data(%s)" (arg 0))
       | "sa_std_quic_buffer_len" ->
           assign (Printf.sprintf "__quic_buffer_len(%s)" (arg 0))
       | "sa_std_quic_buffer_free" ->
           assign (Printf.sprintf "__quic_buffer_free(%s)" (arg 0))
       | "sa_std_http2_supported" ->
           assign (Printf.sprintf "__http2_supported(%s)" (arg 0))
       | "sa_std_http2_status_json" ->
           assign
             (Printf.sprintf
                "__h2ws_json(__http2_probe, %s, %s)" (arg 0)
                (js_string
                   "{\"module\":\"http2\",\"backend\":\"libnghttp2\",\"supported\":true,\"protocolMachine\":true,\"exports\":[\"client_request\",\"supported\",\"status\",\"version\",\"getDefaultSettings\",\"getPackedSettings\",\"getUnpackedSettings\",\"performServerHandshake\",\"constants\",\"sensitiveHeaders\"]}"))
       | "sa_std_http2_constants_json" ->
           assign
             (Printf.sprintf
                "__h2ws_json(__http2_probe, %s, %s)" (arg 0)
                (js_string
                   "{\"NGHTTP2_NV_FLAG_NONE\":0,\"NGHTTP2_NV_FLAG_NO_INDEX\":1,\"NGHTTP2_NV_FLAG_NO_EMIT_NAME\":2,\"NGHTTP2_NV_FLAG_NO_EMIT_VALUE\":4,\"NGHTTP2_NV_FLAG_NO_NEVER_INDEX\":8,\"FRAME_SETTINGS\":4,\"FRAME_HEADERS\":1,\"FRAME_DATA\":0,\"FRAME_PING\":6,\"FRAME_GOAWAY\":7,\"FRAME_WINDOW_UPDATE\":8,\"FRAME_PRIORITY\":2,\"FRAME_RST_STREAM\":3,\"FLAG_ACK\":1,\"FLAG_END_STREAM\":1,\"FLAG_END_HEADERS\":4,\"DEFAULT_HEADER_TABLE_SIZE\":4096,\"DEFAULT_MAX_CONCURRENT_STREAMS\":4294967295,\"DEFAULT_INITIAL_WINDOW_SIZE\":65535,\"DEFAULT_MAX_FRAME_SIZE\":16384,\"NGHTTP2_SETTINGS_ENABLE_PUSH\":2,\"NGHTTP2_SETTINGS_INITIAL_WINDOW_SIZE\":4,\"HTTP_STATUS_OK\":200,\"HTTP2_HEADER_PATH\":\":path\",\"HTTP2_METHOD_GET\":\"GET\"}"))
       | "sa_std_http2_get_default_settings_json" ->
           assign
             (Printf.sprintf
                "__h2ws_json(__http2_probe, %s, %s)" (arg 0)
                (js_string
                   "{\"headerTableSize\":4096,\"enablePush\":true,\"initialWindowSize\":65535,\"maxFrameSize\":16384,\"maxConcurrentStreams\":4294967295,\"maxHeaderListSize\":65535,\"maxHeaderSize\":65535,\"enableConnectProtocol\":false}"))
       | "sa_std_http2_sensitive_headers" ->
           assign
             (Printf.sprintf
                "__h2ws_json(__http2_probe, %s, %s)" (arg 0)
                (js_string
                   "[\"authorization\",\"proxy-authorization\",\"cookie\",\"set-cookie\",\"x-api-key\",\"x-auth-token\"]"))
       | "sa_std_http2_nghttp2_version_json" ->
           assign
             (Printf.sprintf "__http2_version_json(%s)" (arg 0))
       | "sa_std_http2_buffer_data" ->
           assign
             (Printf.sprintf
                "__h2ws_buffer_data(__http2_probe, %s)" (arg 0))
       | "sa_std_http2_buffer_len" ->
           assign
             (Printf.sprintf
                "__h2ws_buffer_len(__http2_probe, %s)" (arg 0))
       | "sa_std_http2_buffer_free" ->
           assign
             (Printf.sprintf
                "__h2ws_buffer_free(__http2_probe, %s)" (arg 0))
       | "sa_std_ws_client_status_json" ->
           assign
             (Printf.sprintf
                "__h2ws_json(__ws_client_probe, %s, %s)" (arg 0)
                (js_string
                   "{\"module\":\"ws_client\",\"backend\":\"pure-zig-rfc6455\",\"supported\":true,\"wss\":true}"))
       | "sa_std_ws_client_buffer_data" ->
           assign
             (Printf.sprintf
                "__h2ws_buffer_data(__ws_client_probe, %s)"
                (arg 0))
       | "sa_std_ws_client_buffer_len" ->
           assign
             (Printf.sprintf
                "__h2ws_buffer_len(__ws_client_probe, %s)"
                (arg 0))
       | "sa_std_ws_client_buffer_free" ->
           assign
             (Printf.sprintf
                "__h2ws_buffer_free(__ws_client_probe, %s)"
                (arg 0))
       | "sa_std_ws_client_supported" ->
           assign (Printf.sprintf "__ws_client_supported(%s)" (arg 0))
       | "sa_std_ws_client_connect" ->
           assign
             (Printf.sprintf "__ws_client_connect(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_ws_client_add_ca_file" ->
           assign
             (Printf.sprintf "__ws_client_add_ca_file(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_ws_client_send_text" ->
           assign
             (Printf.sprintf "__ws_client_send(%s, 1, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_ws_client_send_binary" ->
           assign
             (Printf.sprintf "__ws_client_send(%s, 2, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_ws_client_ping" ->
           assign
             (Printf.sprintf "__ws_client_send(%s, 9, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_ws_client_recv" ->
           assign
             (Printf.sprintf "__ws_client_recv(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_ws_client_close" ->
           assign
             (Printf.sprintf "__ws_client_close(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_tcp_listen" ->
           assign
             (Printf.sprintf "__net_tcp_open(%s, %s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_tcp_connect" ->
           assign
             (Printf.sprintf "__net_tcp_open(%s, %s, %s, %s, -1, false)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_tcp_accept" ->
           assign
             (Printf.sprintf "__net_tcp_accept(%s, %s, -1)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_accept_addr" ->
           assign
             (Printf.sprintf "__net_tcp_accept(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_net_tcp_listener_local_addr" ->
           assign
             (Printf.sprintf "__net_tcp_addr(__net_listeners, %s, %s, 0)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_local_addr" ->
           assign
             (Printf.sprintf "__net_tcp_addr(__net_streams, %s, %s, 0)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_peer_addr" ->
           assign
             (Printf.sprintf "__net_tcp_addr(__net_streams, %s, %s, 1)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_read" ->
           assign
             (Printf.sprintf "__net_tcp_read(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_tcp_stream_write" ->
           assign
             (Printf.sprintf "__net_tcp_write(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_tcp_connect_timeout" ->
           assign
             (Printf.sprintf "__net_tcp_connect_timeout(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_tcp_connect_timeout_all" ->
           assign
             (Printf.sprintf "__net_tcp_connect_timeout(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_tcp_connect_timeout_addr" ->
           assign
             (Printf.sprintf "__net_tcp_connect_timeout_addr(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_net_tcp_stream_peek" ->
           assign
             (Printf.sprintf "__net_tcp_peek(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_tcp_stream_read_vectored" ->
           assign
             (Printf.sprintf "__net_tcp_read_vectored(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_tcp_stream_write_vectored" ->
           assign
             (Printf.sprintf "__net_tcp_write_vectored(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_tcp_stream_send_file" ->
           assign
             (Printf.sprintf "__net_tcp_send_file(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_std_net_tcp_stream_try_clone" ->
           assign
             (Printf.sprintf "__net_tcp_try_clone(__net_streams, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_try_clone" ->
           assign
             (Printf.sprintf "__net_tcp_try_clone(__net_listeners, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_from_raw_fd" ->
           assign
             (Printf.sprintf "__net_tcp_from_raw_fd(__net_streams, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_from_raw_fd" ->
           assign
             (Printf.sprintf "__net_tcp_from_raw_fd(__net_listeners, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_nonblocking" ->
           assign
             (Printf.sprintf "__net_set_nonblocking(__net_streams, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_set_nonblocking" ->
           assign
             (Printf.sprintf "__net_set_nonblocking(__net_listeners, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_take_error" ->
           assign
             (Printf.sprintf "__net_listener_take_error(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_take_error" ->
           assign
             (Printf.sprintf "__net_stream_take_error(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_set_reuseaddr" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"reuseaddr\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_set_reuseport" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"reuseport\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_set_only_v6" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"onlyv6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_only_v6" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"onlyv6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_set_ttl" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"ttl\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_listener_ttl" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"ttl\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_read_timeout" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"rtime\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_read_timeout" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"rtime\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_write_timeout" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"wtime\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_write_timeout" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"wtime\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_nodelay" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"nodelay\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_nodelay" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"nodelay\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_ttl" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"ttl\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_ttl" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"ttl\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_recv_buffer_size" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"rcvbuf\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_recv_buffer_size" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"rcvbuf\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_send_buffer_size" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"sndbuf\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_send_buffer_size" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"sndbuf\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_quickack" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"quickack\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_quickack" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"quickack\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_deferaccept" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"deferaccept\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_deferaccept" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"deferaccept\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_keepalive" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"keepalive\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_keepalive" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"keepalive\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_tcp_stream_set_linger" ->
           assign
             (Printf.sprintf
                "(__net_opt_set(%s, \"linger_on\", %s), __net_opt_set(%s, \"linger_ns\", %s))"
                (arg 0) (arg 1) (arg 0) (arg 2))
       | "sa_std_net_tcp_stream_linger" ->
           assign
             (Printf.sprintf
                "(__net_opt_get(%s, \"linger_on\", %s), __net_opt_get(%s, \"linger_ns\", %s))"
                (arg 0) (arg 1) (arg 0) (arg 2))
       | "sa_std_net_tcp_stream_set_keepalive_params" ->
           assign
             (Printf.sprintf
                "(__net_opt_set(%s, \"ka_idle\", %s), __net_opt_set(%s, \"ka_intvl\", %s), __net_opt_set(%s, \"ka_cnt\", %s))"
                (arg 0) (arg 1) (arg 0) (arg 2) (arg 0) (arg 3))
       | "sa_std_net_udp_bind" ->
           assign
             (Printf.sprintf "__net_udp_bind(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_udp_connect" ->
           assign
             (Printf.sprintf "__net_udp_connect(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_udp_connect_addr" ->
           assign
             (Printf.sprintf "__net_udp_connect_addr(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_send" ->
           assign
             (Printf.sprintf "__net_udp_send(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_udp_send_to" ->
           assign
             (Printf.sprintf "__net_udp_send_to(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_std_net_udp_send_to_addr" ->
           assign
             (Printf.sprintf "__net_udp_send_to_addr(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_udp_recv" ->
           assign
             (Printf.sprintf "__net_udp_recv(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_udp_recv_from" ->
           assign
             (Printf.sprintf "__net_udp_recv_from(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_udp_local_addr" ->
           assign
             (Printf.sprintf "__net_tcp_addr(__net_udps, %s, %s, 0)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_peer_addr" ->
           assign
             (Printf.sprintf "__net_tcp_addr(__net_udps, %s, %s, 1)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_peek" ->
           assign
             (Printf.sprintf "__net_udp_peek(%s, %s, %s, %s, false, 0)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_udp_peek_from" ->
           assign
             (Printf.sprintf "__net_udp_peek(%s, %s, %s, %s, true, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_udp_send_vectored" ->
           assign
             (Printf.sprintf "__net_udp_send_vectored(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_udp_send_to_vectored" ->
           assign
             (Printf.sprintf "__net_udp_send_to_vectored(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_std_net_udp_recv_from_vectored" ->
           assign
             (Printf.sprintf "__net_udp_recv_from_vectored(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_udp_recv_msg" ->
           assign
             (Printf.sprintf "__net_udp_recv_msg(%s, %s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6) (arg 7) (arg 8))
       | "sa_std_net_udp_recv_multi" ->
           assign
             (Printf.sprintf "__net_udp_recv_multi(%s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6) (arg 7))
       | "sa_std_net_udp_try_clone" ->
           assign
             (Printf.sprintf "__net_tcp_try_clone(__net_udps, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_from_raw_fd" ->
           assign
             (Printf.sprintf "__net_tcp_from_raw_fd(__net_udps, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_nonblocking" ->
           assign
             (Printf.sprintf "__net_set_nonblocking(__net_udps, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_take_error" ->
           assign
             (Printf.sprintf "__net_udp_take_error(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_join_multicast_v4" -> assign "0"
       | "sa_std_net_udp_leave_multicast_v4" -> assign "0"
       | "sa_std_net_udp_join_multicast_v6" -> assign "0"
       | "sa_std_net_udp_leave_multicast_v6" -> assign "0"
       | "sa_std_net_udp_set_read_timeout" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"rtime\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_read_timeout" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"rtime\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_write_timeout" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"wtime\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_write_timeout" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"wtime\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_broadcast" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"bcast\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_broadcast" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"bcast\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_ttl" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"ttl\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_ttl" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"ttl\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_recv_buffer_size" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"rcvbuf\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_recv_buffer_size" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"rcvbuf\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_send_buffer_size" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"sndbuf\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_send_buffer_size" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"sndbuf\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_multicast_loop_v4" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"mloop4\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_multicast_loop_v4" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"mloop4\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_multicast_ttl_v4" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"mttl4\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_multicast_ttl_v4" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"mttl4\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_multicast_loop_v6" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"mloop6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_multicast_loop_v6" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"mloop6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_multicast_hops_v6" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"mhops6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_multicast_hops_v6" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"mhops6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_only_v6" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"onlyv6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_only_v6" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"onlyv6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_multicast_if_v6" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"mif6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_multicast_if_v6" ->
           assign
             (Printf.sprintf "__net_opt_get_u32(%s, \"mif6\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_set_multicast_if_v4" ->
           assign
             (Printf.sprintf "__net_udp_set_mif4(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_udp_multicast_if_v4" ->
           assign
             (Printf.sprintf "__net_udp_mif4(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_listen" ->
           assign
             (Printf.sprintf "__net_unix_listen(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_net_unix_accept" ->
           assign
             (Printf.sprintf "__net_unix_accept(%s, %s, -1)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_accept_addr" ->
           assign
             (Printf.sprintf "__net_unix_accept(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_net_unix_connect" ->
           assign
             (Printf.sprintf "__net_unix_connect(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_net_unix_pair" ->
           assign
             (Printf.sprintf "__net_unix_pair(__net_streams, 1, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_listen_addr" ->
           assign
             (Printf.sprintf "__net_unix_listen_addr(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_connect_addr" ->
           assign
             (Printf.sprintf "__net_unix_connect_addr(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_listener_local_addr" ->
           assign
             (Printf.sprintf "__net_unix_addr(__net_listeners, %s, %s, 0)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_listener_try_clone" ->
           assign
             (Printf.sprintf "__net_tcp_try_clone(__net_listeners, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_listener_from_raw_fd" ->
           assign
             (Printf.sprintf "__net_tcp_from_raw_fd(__net_listeners, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_stream_local_addr" ->
           assign
             (Printf.sprintf "__net_unix_addr(__net_streams, %s, %s, 0)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_stream_peer_addr" ->
           assign
             (Printf.sprintf "__net_unix_addr(__net_streams, %s, %s, 1)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_stream_try_clone" ->
           assign
             (Printf.sprintf "__net_tcp_try_clone(__net_streams, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_stream_from_raw_fd" ->
           assign
             (Printf.sprintf "__net_tcp_from_raw_fd(__net_streams, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_stream_set_passcred" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"passcred\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_stream_passcred" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"passcred\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_stream_set_mark" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"mark\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_stream_peer_cred" ->
           assign
             (Printf.sprintf "__net_unix_peer_cred(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_std_net_unix_datagram_unbound" ->
           assign
             (Printf.sprintf "__net_unix_dgram_unbound(%s)"
                (arg 0))
       | "sa_std_net_unix_datagram_bind" ->
           assign
             (Printf.sprintf "__net_unix_dgram_bind(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_net_unix_datagram_bind_addr" ->
           assign
             (Printf.sprintf "__net_unix_dgram_bind_addr(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_pair" ->
           assign
             (Printf.sprintf "__net_unix_pair(__net_udps, 2, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_connect" ->
           assign
             (Printf.sprintf "__net_unix_dgram_connect(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_std_net_unix_datagram_connect_addr" ->
           assign
             (Printf.sprintf "__net_unix_dgram_connect_addr(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_try_clone" ->
           assign
             (Printf.sprintf "__net_tcp_try_clone(__net_udps, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_from_raw_fd" ->
           assign
             (Printf.sprintf "__net_tcp_from_raw_fd(__net_udps, %s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_local_addr" ->
           assign
             (Printf.sprintf "__net_unix_addr(__net_udps, %s, %s, 0)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_peer_addr" ->
           assign
             (Printf.sprintf "__net_unix_addr(__net_udps, %s, %s, 1)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_set_passcred" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"passcred\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_passcred" ->
           assign
             (Printf.sprintf "__net_opt_get(%s, \"passcred\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_set_mark" ->
           assign
             (Printf.sprintf "__net_opt_set(%s, \"mark\", %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_shutdown" ->
           assign
             (Printf.sprintf "__net_unix_dgram_shutdown(%s, %s)"
                (arg 0) (arg 1))
       | "sa_std_net_unix_datagram_send_to" ->
           assign
             (Printf.sprintf "__net_unix_dgram_send_to(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_std_net_unix_datagram_send_to_addr" ->
           assign
             (Printf.sprintf "__net_unix_dgram_send_to_addr(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_unix_datagram_recv_from" ->
           assign
             (Printf.sprintf "__net_unix_dgram_recv_from(%s, %s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_unix_datagram_peek_from" ->
           assign
             (Printf.sprintf "__net_unix_dgram_recv_from(%s, %s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_std_net_unix_datagram_peer_cred" ->
           assign
             (Printf.sprintf "__net_unix_peer_cred(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_client_new" ->
           assign (Printf.sprintf "__http_client_new(%s)" (arg 1))
       | "sa_http_client_new_with_profile" ->
           assign
             (Printf.sprintf "__http_client_new_profile(%s, %s, %s)"
                (arg 1) (arg 2) (arg 3))
       | "sa_http_client_new_with_proxy" ->
           assign
             (Printf.sprintf "__http_client_new_proxy(%s, %s, %s)"
                (arg 1) (arg 2) (arg 3))
       | "sa_http_client_new_with_profile_proxy" ->
           assign
             (Printf.sprintf
                "__http_client_new_profile_proxy(%s, %s, %s, %s, %s)"
                (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_http_client_req_new" ->
           assign
             (Printf.sprintf "__http_req_new(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_client_req_new_joined" ->
           assign
             (Printf.sprintf
                "__http_req_new_joined(%s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7))
       | "sa_http_client_req_add_openai_auth" ->
           assign
             (Printf.sprintf "__http_req_add_openai_auth(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_client_req_add_header" ->
           assign
             (Printf.sprintf "__http_req_add_header(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_client_req_set_body" ->
           assign
             (Printf.sprintf "__http_req_set_body(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_client_free" ->
           assign (Printf.sprintf "__http_client_free(%s)" (arg 0))
       | "sa_http_client_req_free" ->
           assign (Printf.sprintf "__http_req_free(%s)" (arg 0))
       | "sa_http_client_new_v2" ->
           assign
             (Printf.sprintf "__http_client_new_v2(%s, %s, %s)"
                (arg 1) (arg 2) (arg 3))
       | "sa_http_client_req_new_v2" ->
           assign
             (Printf.sprintf "__http_req_new_v2(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_client_req_add_header_v2" ->
           assign
             (Printf.sprintf "__http_req_add_header_v2(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_client_req_set_body_v2" ->
           assign
             (Printf.sprintf "__http_req_set_body_v2(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_client_req_set_timeout_v2" ->
           assign
             (Printf.sprintf "__http_req_set_timeout_v2(%s, %s)"
                (arg 0) (arg 1))
       | "sa_http_client_req_set_max_response_bytes_v2" ->
           assign
             (Printf.sprintf "__http_req_set_max_v2(%s, %s)"
                (arg 0) (arg 1))
       | "sa_http_client_req_send" ->
           assign
             (Printf.sprintf "__http_req_send(%s, %s)" (arg 0) (arg 1))
       | "sa_http_client_req_send_v2" ->
           assign
             (Printf.sprintf "__http_req_send_v2(%s, %s)" (arg 0) (arg 1))
       | "sa_http_client_resp_status" ->
           assign
             (Printf.sprintf "__http_resp_status(%s)" (arg 0))
       | "sa_http_client_resp_body_ptr" ->
           assign
             (Printf.sprintf "__http_resp_body_ptr(%s)" (arg 0))
       | "sa_http_client_resp_body_len" ->
           assign
             (Printf.sprintf "__http_resp_body_len(%s)" (arg 0))
       | "sa_http_client_resp_body_slice" ->
           assign
             (Printf.sprintf "__http_resp_body_slice(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_client_resp_get_header" ->
           assign
             (Printf.sprintf "__http_resp_get_header(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_client_resp_header_count" ->
           assign
             (Printf.sprintf "__http_resp_header_count(%s)" (arg 0))
       | "sa_http_client_resp_header_at" ->
           assign
             (Printf.sprintf
                "__http_resp_header_at(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5))
       | "sa_http_client_resp_free" ->
           assign
             (Printf.sprintf "__http_resp_free(%s)" (arg 0))
       | "sa_http_client_resp_body_reader" ->
           assign
             (Printf.sprintf "__http_resp_body_reader(%s, %s)"
                (arg 0) (arg 1))
       | "sa_http_client_resp_read_chunk" ->
           assign
             (Printf.sprintf "__http_resp_read_chunk(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_client_body_reader_free" ->
           assign
             (Printf.sprintf "__http_body_reader_free(%s)" (arg 0))
       | "sa_http_fetch_bytes" ->
           assign
             (Printf.sprintf "__http_fetch_bytes(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_client_req_send_async" ->
           assign
             (Printf.sprintf "__http_req_send_async(%s, %s)"
                (arg 0) (arg 1))
       | "sa_http_client_async_poll" ->
           assign
             (Printf.sprintf "__http_async_poll(%s, %s)" (arg 0) (arg 1))
       | "sa_http_client_async_take_response" ->
           assign
             (Printf.sprintf "__http_async_take(%s, %s)" (arg 0) (arg 1))
       | "sa_http_client_async_free" ->
           assign
             (Printf.sprintf "__http_async_free(%s)" (arg 0))
       | "sa_http_client_req_send_async_v2" ->
           assign
             (Printf.sprintf "__http_req_send_async_v2(%s, %s)"
                (arg 0) (arg 1))
       | "sa_http_client_async_poll_v2" ->
           assign
             (Printf.sprintf "__http_async_poll_v2(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_client_async_take_response_v2" ->
           assign
             (Printf.sprintf "__http_async_take_v2(%s, %s)"
                (arg 0) (arg 1))
       | "sa_http_client_async_cancel_v2" ->
           assign
             (Printf.sprintf "__http_async_cancel_v2(%s)" (arg 0))
       | "sa_http_client_async_free_v2" ->
           assign
             (Printf.sprintf "__http_async_free_v2(%s)" (arg 0))
       | "sa_http_client_sse_post" ->
           assign
             (Printf.sprintf
                "__http_sse_post(%s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6))
       | "sa_http_client_sse_read" ->
           assign
             (Printf.sprintf "__http_sse_read(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_client_sse_poll" ->
           assign
             (Printf.sprintf "__http_sse_poll(%s, %s)" (arg 0) (arg 1))
       | "sa_http_client_sse_status" ->
           assign
             (Printf.sprintf "__http_sse_status(%s)" (arg 0))
       | "sa_http_client_sse_free" ->
           assign
             (Printf.sprintf "__http_sse_free(%s)" (arg 0))
       | "sa_http_client_sse_turn" ->
           assign
             (Printf.sprintf
                "__http_sse_turn(false, %s, %s, %s, %s, %s, %s, %s, \
                 %s, %s, %s, %s, 0, 0, 0, 0)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7) (arg 8) (arg 9) (arg 10))
       | "sa_http_client_sse_turn_ex" ->
           assign
             (Printf.sprintf
                "__http_sse_turn(true, %s, %s, %s, %s, %s, %s, %s, \
                 %s, %s, %s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 5) (arg 6)
                (arg 7) (arg 8) (arg 9) (arg 10) (arg 11) (arg 12)
                (arg 13) (arg 14))
       | "sa_http_client_sse_turn_free"
       | "sa_http_client_sse_turn_free_all" ->
           assign "__http_sse_turn_free()"
       | "sa_http_client_websocket_connect" ->
           assign
             (Printf.sprintf "__http_ws_connect_v1(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_client_websocket_connect_v2" ->
           assign
             (Printf.sprintf "__http_ws_connect_v2(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 4))
       | "sa_http_client_websocket_connect_unix_v2" ->
           assign
             (Printf.sprintf
                "__http_ws_connect_unix_v2(%s, %s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4) (arg 6))
       | "sa_http_client_req_websocket_connect_v2" ->
           assign
             (Printf.sprintf "__http_ws_req_connect_v2(%s, %s)"
                (arg 0) (arg 2))
       | "sa_http_client_req_websocket_connect_unix_v2" ->
           assign
             (Printf.sprintf
                "__http_ws_req_connect_unix_v2(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 4))
       | "sa_http_websocket_read" ->
           assign
             (Printf.sprintf
                "__http_ws_read(%s, %s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_websocket_read_v2" ->
           assign
             (Printf.sprintf
                "__http_ws_read(%s, %s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_websocket_write" ->
           assign
             (Printf.sprintf "__http_ws_write(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_websocket_write_v2" ->
           assign
             (Printf.sprintf "__http_ws_write_v2(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_websocket_poll_v2" ->
           assign
             (Printf.sprintf "__http_ws_poll_v2(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_websocket_close_v2" ->
           assign
             (Printf.sprintf "__http_ws_close_v2(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_websocket_free" ->
           assign
             (Printf.sprintf "__http_ws_free(%s, false)" (arg 0))
       | "sa_http_websocket_free_v2" ->
           assign
             (Printf.sprintf "__http_ws_free(%s, true)" (arg 0))
       | "sa_http_server_new" ->
           assign (Printf.sprintf "__hsrv_new(%s, false)" (arg 0))
       | "sa_http_server_new_v2" ->
           assign (Printf.sprintf "__hsrv_new(%s, true)" (arg 0))
       | "sa_http_server_start" ->
           assign
             (Printf.sprintf "__hsrv_start(%s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_server_start_v2" ->
           assign
             (Printf.sprintf "__hsrv_start(%s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_server_accept" ->
           assign
             (Printf.sprintf "__hsrv_accept(%s, 0, %s, 0)"
                (arg 0) (arg 1))
       | "sa_http_server_accept_v2" ->
           assign
             (Printf.sprintf "__hsrv_accept(%s, %s, %s, 1)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_try_ready_v2" ->
           assign
             (Printf.sprintf "__hsrv_accept(%s, %s, %s, 2)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_req_get_method" ->
           assign
             (Printf.sprintf
                "__hsrv_req_slice(%s, %s, %s, function (r) { \
                 return __http_latin1_bytes(r.method); })"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_req_get_path" ->
           assign
             (Printf.sprintf
                "__hsrv_req_slice(%s, %s, %s, function (r) { \
                 return __http_latin1_bytes(r.path); })"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_req_get_target_v2" ->
           assign
             (Printf.sprintf "__hsrv_req_target(%s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_req_get_query_v2" ->
           assign
             (Printf.sprintf "__hsrv_req_target(%s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_req_get_header" ->
           assign
             (Printf.sprintf
                "__hsrv_req_header(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_server_req_get_body" ->
           assign
             (Printf.sprintf
                "__hsrv_req_slice(%s, %s, %s, function (r) { \
                 return r.body; })"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_req_free" ->
           assign (Printf.sprintf "__hsrv_req_free(%s, false)" (arg 0))
       | "sa_http_server_req_free_v2" ->
           assign (Printf.sprintf "__hsrv_req_free(%s, true)" (arg 0))
       | "sa_http_server_resp_new" ->
           assign
             (Printf.sprintf
                "__hsrv_resp_new(%s, %s, %s, false, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_resp_new_v2" ->
           assign
             (Printf.sprintf
                "__hsrv_resp_new(%s, %s, %s, false, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_resp_stream_new" ->
           assign
             (Printf.sprintf
                "__hsrv_resp_new(%s, %s, %s, true, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_resp_stream_new_v2" ->
           assign
             (Printf.sprintf
                "__hsrv_resp_new(%s, %s, %s, true, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_resp_add_header_v2"
       | "sa_http_server_resp_stream_add_header_v2" ->
           assign
             (Printf.sprintf
                "__hsrv_resp_add_header(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_server_resp_send_head_v2" ->
           assign
             (Printf.sprintf "__hsrv_resp_send_head(%s, %s)"
                (arg 0) (arg 1))
       | "sa_http_server_resp_set_content_type" ->
           assign
             (Printf.sprintf "__hsrv_resp_set_ct(%s, %s, %s)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_resp_stream_write" ->
           assign
             (Printf.sprintf
                "__hsrv_resp_stream_write(%s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_resp_stream_write_v2" ->
           assign
             (Printf.sprintf
                "__hsrv_resp_stream_write(%s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_resp_stream_flush" ->
           assign
             (Printf.sprintf "__hsrv_resp_stream_flush(%s, false)"
                (arg 0))
       | "sa_http_server_resp_stream_flush_v2" ->
           assign
             (Printf.sprintf "__hsrv_resp_stream_flush(%s, true)"
                (arg 0))
       | "sa_http_server_resp_stream_end" ->
           assign
             (Printf.sprintf "__hsrv_resp_stream_end(%s, false)"
                (arg 0))
       | "sa_http_server_resp_stream_end_v2" ->
           assign
             (Printf.sprintf "__hsrv_resp_stream_end(%s, true)"
                (arg 0))
       | "sa_http_server_resp_send" ->
           assign
             (Printf.sprintf "__hsrv_resp_send(%s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_resp_send_v2" ->
           assign
             (Printf.sprintf "__hsrv_resp_send(%s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2))
       | "sa_http_server_resp_free"
       | "sa_http_server_resp_stream_free" ->
           assign (Printf.sprintf "__hsrv_resp_free(%s, false)" (arg 0))
       | "sa_http_server_resp_free_v2"
       | "sa_http_server_resp_stream_free_v2" ->
           assign (Printf.sprintf "__hsrv_resp_free(%s, true)" (arg 0))
       | "sa_http_server_hist_v2" -> assign "0"
       | "sa_http_server_hist_reset_v2" ->
           assign (Printf.sprintf "__hsrv_hist_reset(%s)" (arg 0))
       | "sa_http_server_free" ->
           assign (Printf.sprintf "__hsrv_free(%s, false)" (arg 0))
       | "sa_http_server_free_v2" ->
           assign (Printf.sprintf "__hsrv_free(%s, true)" (arg 0))
       | "sa_http_server_set_max_body_bytes" ->
           assign
             (Printf.sprintf "__hsrv_set_max_body(%s, %s)"
                (arg 0) (arg 1))
       | "sa_http_server_stop_serving" ->
           assign (Printf.sprintf "__hsrv_stop_serving(%s)" (arg 0))
       | "sa_http_server_serve_threaded" ->
           assign
             (Printf.sprintf
                "__hsrv_serve_threaded(%s, %s, %s, %s)"
                (arg 0) (arg 2) (arg 3) (arg 4))
       | "sa_http_server_req_peer_addr_v2" ->
           assign
             (Printf.sprintf
                "__hsrv_req_peer_addr(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_server_resp_send_file_v2" ->
           assign
             (Printf.sprintf
                "__hsrv_resp_send_file(%s, %s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 5))
       | "sa_http_server_websocket_upgrade" ->
           assign
             (Printf.sprintf "__hsrv_ws_upgrade(%s, %s, false)"
                (arg 0) (arg 1))
       | "sa_http_server_websocket_upgrade_v2" ->
           assign
             (Printf.sprintf "__hsrv_ws_upgrade(%s, %s, true)"
                (arg 0) (arg 1))
       | "sa_http_server_websocket_read" ->
           assign
             (Printf.sprintf
                "__hsrv_ws_read(%s, %s, %s, %s, %s, false)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_server_websocket_read_v2" ->
           assign
             (Printf.sprintf
                "__hsrv_ws_read(%s, %s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_server_websocket_write" ->
           assign
             (Printf.sprintf
                "__hsrv_ws_write(%s, %s, %s, %s, 0, false)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_server_websocket_write_v2" ->
           assign
             (Printf.sprintf
                "__hsrv_ws_write(%s, %s, %s, %s, %s, true)"
                (arg 0) (arg 1) (arg 2) (arg 3) (arg 4))
       | "sa_http_server_websocket_poll_v2" ->
           assign
             (Printf.sprintf "__hsrv_ws_poll_v2(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_server_websocket_close_v2" ->
           assign
             (Printf.sprintf "__hsrv_ws_close_v2(%s, %s, %s, %s)"
                (arg 0) (arg 1) (arg 2) (arg 3))
       | "sa_http_server_websocket_free" ->
           assign (Printf.sprintf "__hsrv_ws_free(%s, false)" (arg 0))
       | "sa_http_server_websocket_free_v2" ->
           assign (Printf.sprintf "__hsrv_ws_free(%s, true)" (arg 0))
       | other ->
           Printf.sprintf
             "throw new Error(%s);"
             (js_string
                ("sa-js: unsupported extern '" ^ other
                 ^ "' (js provides print/exit/argv, sa_math_*, sa_fmt_*, \
                    sa_str_*/sa_string_*, sa_parse_float, \
                    sa_unicode_normalize, sa_bytes_buffer_*, sa_time_*, sa_env_*, \
                    sa_io_*, sa_fs_file_*/sa_fs_metadata*/\
                    sa_fs_read_*/sa_fs_write_*/sa_fs_dir_*/\
                    sa_fs_remove_*/sa_fs_rename/sa_fs_make_dir*/\
                    sa_fs_create_dir*/sa_fs_mkdir_p/sa_fs_copy_file/\
                    sa_fs_set_permissions/sa_fs_set_times_ms/\
                    sa_fs_hard_link/sa_fs_symlink/sa_fs_chown/\
                    sa_fs_lchown/sa_fs_fchown/sa_fs_mkfifo/\
                    sa_fs_chroot/sa_fs_watch_*/sa_std_fs_*/sa_std_close, \
                    sa_json_parse/kind/get/set/push/stringify core, \
                    sa_json_writer_*, sa_json_scanner_*, \
                    sa_json_stream_*, sa_regex_*, \
                    sa_idmap_*, sa_idset_*, sa_global_*, \
                    sa_json_stream_*, sa_regex_*, sa_toml_*, \
                    sa_yaml_*, sa_cookie_* value+jar layers, \
                    sa_std_multipart_*, sa_std_compress_*, \
                    sa_md5/sa_sha*/sa_hmac_*/sa_pbkdf2_hmac_sha256/\
                    sa_hkdf_sha256/sa_crypto_*/sa_base64url_*/\
                    sa_aes_gcm_*/sa_bcrypt_*/sa_ecdsa_*/sa_ed25519_*/\
                    sa_x509_*/sa_pem_decode/sa_rsa_*/sa_keyring_*/\
                    sa_growvec_*/sa_assert_eq_i64*/sa_esc_html/\
                    sa_deno_*/sa_b64dec*/sa_hexdec*/sa_chan_*/\
                    sa_sync_*/sa_mfind_*/sa_term_*/sa_std_fd_*/\
                    sa_std_pidfd_*/sa_task_*/sa_thread_*/\
                    pthread_spawn*/sa_pthread_join/pthread_drop/\
                    sa_coop_*/sa_modstate_*/sa_test_*/sa_js_*/ee_*/\
                    fd_open/fd_read/fd_close/signal/sqlite3_*/\
                    dlopen/dlsym/dlclose/npm_*/os_user_info/\
                    ui_username/sa_pty_*/sa_net_ipv4_*/\
                    sa_net_ipv6_*/sa_net_socket_addr_*/\
                    sa_net_addr_*/sa_std_net_addr_*/\
                    sa_std_net_to_socket_addr_*/\
                    sa_net_unix_addr_*/\
                    sa_std_net_unix_*/\
                    sa_std_net_tcp_*/\
                    sa_std_net_udp_*, \
                    sa_http_client_new*/sa_http_client_req_new*/\
                    sa_http_client_req_add_*/sa_http_client_req_set_*/\
                    sa_http_client_req_send*/sa_http_client_resp_*/\
                    sa_http_client_body_reader_free/sa_http_fetch_bytes/\
                    sa_http_client_async_*/sa_http_client_sse_*/\
                    sa_http_client_websocket_*/\
                    sa_http_client_req_websocket_*/\
                    sa_http_websocket_*/sa_http_server_*/\
                    sa_http_client_free/sa_http_client_req_free, \
                    sa_std_last_error, sa_mem_*, \
                    malloc/memcpy family, sa_num_*_checked)")))

(* One instruction -> JS statement(s).  [jump] maps a label to the
   block index assignment; terminators return [true]. *)
let inst_js ctx jump body =
  match body with
  | Label _ -> ("", false)
  | Alloc { dst; size; stack = _ } ->
      (Printf.sprintf "%s = __alloc(%s);" (reg_name dst) (value_js ctx size),
       false)
  | Load { dst; base; offset; ty; is_take = _ } ->
      (Printf.sprintf
         "%s = Array.isArray(%s) ? (%Ld === 0 ? %s[0] : %Ld === 8 ? %s[1] : 0)           : __load(%s + %Ld, %s);"
         (reg_name dst) (reg_name base) offset (reg_name base) offset
         (reg_name base) (reg_name base) offset
         (js_string (prim_type_name ty)),
       false)
  | Store { base; offset; value; ty } ->
      let ty = match ty with Some t -> t | None -> I64 in
      (Printf.sprintf "__store(%s + %Ld, %s, %s);"
         (reg_name base) offset (js_string (prim_type_name ty))
         (value_js ctx value),
       false)
  | Borrow { dst; src; mut = _ } ->
      (* Borrowing an @const (e.g. [vt = &ONCE_VT]) yields the
         const's address, same as a Reg reference to it. *)
      (Printf.sprintf "%s = %s;" (reg_name dst) (value_js ctx (Reg src)),
       false)
  | Move_inst _ | Release _ | Transfer _ -> ("", false)
  | Assign { dst; src } ->
      (Printf.sprintf "%s = %s;" (reg_name dst) (value_js ctx src), false)
  | Op { dst; op; a; b; c; target_ty } ->
      (op_js ctx dst op a b c target_ty, false)
  | Ptr_add { dst; base; off } ->
      (Printf.sprintf "%s = %s + %s;"
         (reg_name dst) (reg_name base) (value_js ctx off),
       false)
  | Jmp label -> (jump label, true)
  | Br { cond; then_label; else_label } ->
      (Printf.sprintf "if (%s) { %s } else { %s }"
         (reg_name cond) (jump then_label) (jump else_label),
       true)
  | Br_null { reg; null_label; notnull_label } ->
      (Printf.sprintf "if (!%s) { %s } else { %s }"
         (reg_name reg) (jump null_label) (jump notnull_label),
       true)
  | Call { dst; func; args } -> (call_js ctx dst func args, false)
  | Call_indirect { dst; fn; args; carried_sig = _ } ->
      (* Function values are 1-based indices into [__fns] (0 = null),
         the same values vtable consts store in their slots. *)
      let argv =
        String.concat ", " (List.map (fun a -> value_js ctx a.aval) args)
      in
      let call =
        Printf.sprintf "__call_indirect(%s, [%s])" (value_js ctx fn) argv
      in
      (match dst with
       | Some d -> (Printf.sprintf "%s = %s;" (reg_name d) call, false)
       | None -> (call ^ ";", false))
  | Try_op { dst; src } ->
      (Printf.sprintf
         "if (!Array.isArray(%s)) throw new Error(\"sa-js: '?' on a           non-fallible value\"); if (%s[0] !== 0) return %s; %s = %s[1];"
         (reg_name src) (reg_name src) (reg_name src) (reg_name dst)
         (reg_name src),
       false)
  | Try_bare src ->
      (Printf.sprintf
         "if (!Array.isArray(%s)) throw new Error(\"sa-js: '?' on a           non-fallible value\"); if (%s[0] !== 0) return %s;"
         (reg_name src) (reg_name src) (reg_name src),
       false)
  | Early_return ->
      ((if ctx.cur_fallible then "return [1, 0];" else "return 1;"), true)
  | Panic code ->
      (Printf.sprintf "__panic(%s);" (value_js ctx code), true)
  | Panic_msg { code; msg; len } ->
      (match (msg, len) with
       | Some mv, Some lv ->
           (Printf.sprintf
              "__panic(%s, __decoder.decode(__mem.subarray(%s, %s + %s)));"
              (value_js ctx code) (value_js ctx mv) (value_js ctx mv)
              (value_js ctx lv),
            true)
       | _ -> (Printf.sprintf "__panic(%s);" (value_js ctx code), true))
  | Return None ->
      ((if ctx.cur_fallible then "return [0, 0];" else "return 0;"), true)
  | Return (Some v) ->
      if ctx.cur_fallible then
        (Printf.sprintf "return __fallible_wrap(%s);" (value_js ctx v), true)
      else (Printf.sprintf "return %s;" (value_js ctx v), true)
  | Raw_cast { dst; src } | Assume_safe { dst; src }
  | Assume_borrow { dst; src; mut = _ } ->
      (Printf.sprintf "%s = %s;" (reg_name dst) (reg_name src), false)
  | Memcpy { dst; src; n } | Memmove { dst; src; n } ->
      (Printf.sprintf "__mem.copyWithin(%s, %s, %s + %s);"
         (value_js ctx dst) (value_js ctx src) (value_js ctx src)
         (value_js ctx n),
       false)
  | Memset { dst; val_byte; n } ->
      (Printf.sprintf "__mem.fill(%s, %s, %s + %s);"
         (value_js ctx val_byte) (value_js ctx dst) (value_js ctx dst)
         (value_js ctx n),
       false)
  | Atomic_load _ | Atomic_store _ | Cmpxchg _ | Atomic_rmw _ | Fence _
  | Va_op _ | Rdtsc _ | Native _ ->
      unsupported body

let collect_regs sig_ insts =
  let seen = Hashtbl.create 64 in
  let acc = ref [] in
  let add r =
    if r <> "null" && not (Hashtbl.mem seen r) then begin
      Hashtbl.replace seen r ();
      acc := r :: !acc
    end
  in
  List.iter (fun p -> add p.pname) sig_.params;
  Array.iter
    (fun inst ->
      match inst.body with
      | Alloc { dst; _ } | Load { dst; _ } | Borrow { dst; _ }
      | Assign { dst; _ } | Op { dst; _ } | Ptr_add { dst; _ }
      | Raw_cast { dst; _ } | Assume_safe { dst; _ }
      | Assume_borrow { dst; _ } ->
          add dst
      | Call { dst = Some dst; _ } -> add dst
      | Try_op { dst; _ } -> add dst
      | Call_indirect { dst = Some dst; _ } -> add dst
      | _ -> ())
    insts;
  List.rev !acc

let emit_function ctx sig_ =
  ctx.cur_fallible <- sig_.return_fallible;
  let lo, hi = func_range ctx.m sig_ in
  let insts = Array.sub ctx.m.insts lo (hi - lo) in
  (* Split into label blocks; block 0 is the entry fallthrough. *)
  let blocks = ref [ [] ] in
  let label_block = Hashtbl.create 16 in
  Array.iter
    (fun inst ->
      match inst.body with
      | Label name ->
          blocks := [] :: !blocks;
          Hashtbl.replace label_block name (List.length !blocks - 1)
      | _ ->
          (match !blocks with
           | cur :: rest -> blocks := (inst :: cur) :: rest
           | [] -> ()))
    insts;
  let blocks =
    Array.of_list (List.rev_map List.rev !blocks)
  in
  (* Label indices were counted from the end while building; rebuild
     them against the final order by rescanning. *)
  Hashtbl.clear label_block;
  let bi = ref 0 in
  Array.iter
    (fun inst ->
      match inst.body with
      | Label name ->
          incr bi;
          Hashtbl.replace label_block name !bi
      | _ -> ())
    insts;
  let jump label =
    match Hashtbl.find_opt label_block label with
    | Some i -> Printf.sprintf "__pc = %d; break;" i
    | None ->
        raise
          (Emit_error
             ("build-js: jump to unknown label '" ^ label ^ "' in @"
              ^ sig_.fname))
  in
  let params =
    List.map (fun p -> reg_name p.pname) sig_.params
  in
  let regs =
    collect_regs sig_ insts
    |> List.filter (fun r ->
           not (List.exists (fun p -> p.pname = r) sig_.params))
  in
  emit ctx
    (Printf.sprintf "function %s(%s) {\n" (fn_name sig_.fname)
       (String.concat ", " params));
  if regs <> [] then
    emit ctx
      ("  let "
       ^ String.concat ", " (List.map (fun r -> reg_name r ^ " = 0") regs)
       ^ ";\n");
  emit ctx "  let __pc = 0;\n  for (;;) {\n    switch (__pc) {\n";
  Array.iteri
    (fun i block ->
      emit ctx (Printf.sprintf "      case %d: {\n" i);
      let terminated = ref false in
      List.iter
        (fun inst ->
          if not !terminated then begin
            let stmt, term = inst_js ctx jump inst.body in
            if stmt <> "" then emit ctx ("        " ^ stmt ^ "\n");
            if term then terminated := true
          end)
        block;
      if not !terminated then
        emit ctx (Printf.sprintf "        __pc = %d; break;\n" (i + 1));
      emit ctx "      }\n")
    blocks;
  emit ctx
    "      default: throw new Error(\"sa-js: bad pc \" + __pc);\n    }\n  }\n}\n"

let bytes_js s =
  let parts =
    List.init (String.length s) (fun i -> string_of_int (Char.code s.[i]))
  in
  "[" ^ String.concat "," parts ^ "]"

let emit_js m ~format =
  let ctx =
    {
      m;
      const_addr = Hashtbl.create 32;
      text_addr = Hashtbl.create 32;
      text_count = 0;
      cur_fallible = false;
      out = Buffer.create 8192;
    }
  in
  (* Pre-scan text literals so their interned addresses exist before
     any function body references them. *)
  Array.iter
    (fun inst ->
      let scan_value = function
        | Text_lit s -> ignore (value_js ctx (Text_lit s))
        | _ -> ()
      in
      match inst.body with
      | Assign { src; _ } -> scan_value src
      | Op { a; b; c; _ } ->
          scan_value a;
          Option.iter scan_value b;
          Option.iter scan_value c
      | Call { args; _ } -> List.iter (fun a -> scan_value a.aval) args
      | Return (Some v) -> scan_value v
      | Store { value; _ } -> scan_value value
      | _ -> ())
    m.insts;
  ignore (value_js ctx (Text_lit "\n"));
  emit ctx
    "// Generated by ocaml-sci `sa build-js` (js backend, sunny-js).\n\
     // Values are JS numbers (i64/u64 exact to 2^53); pointers are\n\
     // offsets into a 16 MiB linear memory.\n\"use strict\";\n";
  emit ctx runtime;
  List.iter
    (fun c ->
      let name = "__const_" ^ sanitize c.cname in
      Hashtbl.replace ctx.const_addr c.cname name;
      if c.ckind = VTable then
        (* Slots hold function indices; filled after [__fns] exists. *)
        emit ctx (Printf.sprintf "let %s = 0;\n" name)
      else
        match c.crepeat_count with
        | Some n ->
            let rb = match c.crepeat_byte with Some b -> b | None -> 0 in
            emit ctx
              (Printf.sprintf
                 "const %s = (() => { const p = __alloc(%d); \
                  __mem.fill(%d, p, p + %d); __mem.set(new Uint8Array(%s), p); \
                  return p; })();\n"
                 name (String.length c.cbytes + n) rb
                 (String.length c.cbytes + n) (bytes_js c.cbytes))
        | None ->
            emit ctx
              (Printf.sprintf "const %s = __intern(new Uint8Array(%s));\n"
                 name (bytes_js c.cbytes)))
    m.consts;
  Hashtbl.iter
    (fun s name ->
      emit ctx
        (Printf.sprintf
           "const %s = __intern(new TextEncoder().encode(%s));\n" name
           (js_string s)))
    ctx.text_addr;
  let bodies = List.filter has_body m.sigs in
  List.iter (emit_function ctx) bodies;
  emit ctx
    ("__fns = ["
     ^ String.concat ", " (List.map (fun s -> fn_name s.fname) bodies)
     ^ "];\n");
  List.iter
    (fun c ->
      if c.ckind = VTable then begin
        let name = "__const_" ^ sanitize c.cname in
        emit ctx
          (Printf.sprintf "%s = __alloc(%d);\n" name
             (8 * max 1 (List.length c.vtable_slots)));
        List.iteri
          (fun idx (_slot, fname) ->
            let fn_idx =
              let rec find i = function
                | [] ->
                    raise
                      (Emit_error
                         ("build-js: vtable slot names unknown function @"
                          ^ fname))
                | s :: _ when s.fname = fname -> i + 1
                | _ :: rest -> find (i + 1) rest
              in
              find 0 bodies
            in
            emit ctx
              (Printf.sprintf "__store(%s + %d, \"ptr\", %d);\n" name
                 (8 * idx) fn_idx))
          c.vtable_slots
      end)
    m.consts;
  let has_main =
    List.exists (fun s -> s.fname = "main" && has_body s) m.sigs
  in
  (match format with
   | `Esm ->
       List.iter
         (fun s ->
           if s.fkind = Exported || s.fname = "main" then
             emit ctx
               (Printf.sprintf "export { %s as %s };\n" (fn_name s.fname)
                  (sanitize s.fname)))
         bodies
   | `Cjs ->
       emit ctx "module.exports = {";
       emit ctx
         (String.concat ", "
            (List.filter_map
               (fun s ->
                 if s.fkind = Exported || s.fname = "main" then
                   Some
                     (Printf.sprintf "%s: %s" (sanitize s.fname)
                        (fn_name s.fname))
                 else None)
               bodies));
       emit ctx "};\n");
  if has_main then
    (match format with
     | `Esm ->
         emit ctx
           "if (typeof process !== \"undefined\" && process.argv && \
            process.argv[1] && \
            import.meta.url.endsWith(process.argv[1].split(\"/\").pop())) {\n\
            \  __exit(__exit_code(f_main()));\n}\n"
     | `Cjs ->
         emit ctx
           "if (typeof require !== \"undefined\" && typeof module !== \
            \"undefined\" && require.main === module) {\n\
            \  __exit(__exit_code(f_main()));\n}\n");
  Buffer.contents ctx.out
