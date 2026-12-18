# RESULT-WASM-UNIT73 — 完整度续：crypto 八合

Muse DM 64830 派单 unit73
crypto 八合 sha1/sha256/
sha384/sha512/md5/
hmac_sha512/hkdf_sha256/
pbkdf2_hmac_sha256 各 1 名。
基线头 004ef834，普查
1942/1942，test_wasm 76/76，
宿主缺口 122 名。8 名清，
缺口审计 122→114。先查
动态拼名：八名宿主此前无
任何注册（非单元 58 式
误计），本单元新实现。
全入 pure 宿主。

## 73a sha1+sha256（远端 984f60bc，DM 64844）

digestRaw (data,len,out)
raw：out null→1 先验、
len>0 data null→1、len<=0
读空、坏 ptr try 内→1；
node createHash 字节等。
PURE_NAME 扩 sa_sha1$/
sa_sha256$。
examples/sha1_sha256.sa
382 检查双路 ok（FIPS
向量+边参）。缺口 122→120。

## 73b sha384+sha512（远端 508ce342，DM 64846）

同 digestRaw 形。
examples/sha384_sha512.sa
802 检查双路 ok。
缺口 120→118。

## 73c md5+hmac_sha512（远端 0936ffe9，DM 64847）

md5 同 digestRaw；
hmac_sha512 复用 hmacRaw
（66a 形，raw 64B，interp
无 _hex 臂）。
examples/md5_hmac_sha512.sa
661 检查双路 ok（RFC1321/
RFC4231 向量+边参）。
缺口 118→116。

## 73d hkdf+pbkdf2（远端 d25f4240，DM 64850）

手工 HMAC-SHA256 循环
镜像 interp：hkdf 空 salt
=32 零字节、out_len<0 或
>8160→1、校验序 out null
后 null 输入；pbkdf2
iterations<1 或 out_len<0
→1；len<=0 读空、out_len 0
不写（null out 可）。
examples/hkdf_pbkdf2.sa
541 检查双路 ok（RFC5869/
RFC6070 形向量含 8160
上限+边参）。缺口 116→114。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查复跑
**1942/1942 全 pass**
（3m46s） 无回归。
契约项未动。披露：无新增
（句柄/ptr 既有口径不涉及
本单元 raw out 形）。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余缺口 114 名（全 1 名族）

sa_b64dec, sa_b64dec_simd,
sa_base64url_decode,
sa_base64url_encode, sa_bcrypt_hash,
sa_bcrypt_verify,
sa_crypto_random_bytes,
sa_crypto_timing_safe_equal,
sa_deno_atob, sa_deno_btoa,
sa_deno_random_uuid,
sa_ed25519_seed_from_pkcs8,
sa_ed25519_sign, sa_ed25519_verify,
sa_env_argc, sa_env_args_json,
sa_env_get, sa_env_home_dir,
sa_env_join_paths_json,
sa_env_set_current_dir,
sa_env_split_paths_json,
sa_env_temp_dir, sa_env_vars_json,
sa_esc_html, sa_fd_close, sa_fd_read,
sa_fd_write, sa_fmt_bool_into,
sa_fmt_buffer_write_to,
sa_fmt_bytes_into, sa_fmt_i64_into,
sa_fmt_u64_into, sa_fs_chown,
sa_fs_chroot, sa_fs_copy_file,
sa_fs_fchown, sa_fs_hard_link,
sa_fs_lchown, sa_fs_mkdir_p,
sa_fs_mkfifo, sa_fs_rename,
sa_fs_symlink,
sa_fs_write_file_base64,
sa_growvec_capacity,
sa_growvec_data_ptr,
sa_growvec_extend_from_slice,
sa_growvec_free, sa_growvec_is_empty,
sa_growvec_len, sa_growvec_new,
sa_growvec_push, sa_growvec_reserved,
sa_hexdec, sa_hexdec_simd,
sa_host_is_bun, sa_idset_add,
sa_idset_clear, sa_idset_free,
sa_idset_has, sa_idset_len,
sa_idset_new, sa_idset_remove,
sa_if_nametoindex, sa_ifaddrs_json,
sa_io_close, sa_io_flush,
sa_io_stderr, sa_io_stdin,
sa_io_stdout, sa_last_errno,
sa_mfind_u32, sa_mfind_u8,
sa_monotonic_ns, sa_num_add_checked,
sa_num_mul_checked,
sa_num_sub_checked, sa_parse_float,
sa_pem_decode, sa_pty_kill,
sa_pty_pid, sa_pty_poll,
sa_pty_pts_number, sa_pty_read,
sa_pty_resize, sa_pty_spawn,
sa_pty_try_wait, sa_pty_write,
sa_rsa_generate_keypair,
sa_rsa_jwk_to_spki,
sa_rsa_oaep_sha256_decrypt,
sa_rsa_spki_to_jwk, sa_std_read,
sa_std_url_parse,
sa_str_eq_ignore_ascii_case,
sa_str_is_ascii,
sa_string_code_point_at,
sa_string_concat, sa_string_ends_with,
sa_string_repeat, sa_string_replace,
sa_string_starts_with,
sa_task_monitor, sa_task_net_wait,
sa_test_debug_i64,
sa_test_fallible_i32_value,
sa_thread_as_pthread_t,
sa_thread_current_id,
sa_thread_into_pthread_t,
sa_thread_raw_pthread_join,
sa_thread_yield_now,
sa_unicode_normalize,
sa_x509_public_key, sa_x509_spki,
sa_x509_validity。
