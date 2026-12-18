# RESULT-WASM-UNIT72 — 完整度续：pty 四合

Muse DM 64777 派单 unit72
pty_ioctl 2 名 + term_raw 2 名
+ 1 名族两项（自选
sa_term_winsize + sa_pty_close，
pty/term 相关）。基线头
1e65d135，普查 1942/1942，
test_wasm 76/76，宿主缺口
128 名。6 名清，缺口审计
128→122。先查动态拼名：
四族宿主此前无任何注册
（非单元 58 式误计），本单元
新实现。全入 ext 宿主
（不进 NET_NAME，免 eager
spawn）。

## 72a pty_ioctl（远端 6d236ee1，DM 64800）

sa_pty_ioctl_int/ptr_int 为
interp C stub 名（pty_stubs.c
ioctl→0/-errno）非 dispatch
臂，直呼 interp unknown
extern 已实证；宿主按 stub
fd 语义投影（同 64a winsize
get/set 先例）：坏 fd -EBADF
9、std tty 0 无操作成功、
有效非 tty -ENOTTY 25，
request/arg 忽略（通用请求
interp 可能异码，披露）。
examples/pty_ioctl.sa 8 检查
wasm ok（非 tty 环境，
interp 路 unknown extern）。
缺口 128→126。

## 72b term_raw（远端 0d85ca8a，DM 64802）

sa_term_raw_enter/leave 镜像
interp dispatch：out null→1
先验、out 先置零后查句柄；
句柄 1/2/3=std in/out/err，
非 tty→8（ENOTTY）、缺席
→2；std tty 注册 session
（stdin setRawMode，stdout/
stderr 无 node 等价无操作），
leave 恢复并删、缺席→2。
披露：interp 非 std 句柄经
net 表解析，ext 无 net 表
回 2。examples/term_raw.sa
17 检查双路 ok（非 tty
环境）。缺口 126→124。

## 72c term_winsize（远端 31f8a4ac，DM 64812）

1 名族自选。out null→1
先验、out u64 先置零、
缺席句柄→2、tty 时 rows
u16@out / cols u16@out+2 取
LINES/COLUMNS 环境
（int_of_string 形、缺省
24/80）、非 tty→8。std-only
解析披露同 72b。
examples/term_winsize.sa
12 检查双路 ok（非 tty
环境）。缺口 124→123。

## 72d pty_close（远端 ea7febc8，DM 64817）

1 名族自选。镜像 interp：
缺席句柄→2；宿主暂无 pty
表（spawn 族未补），全句柄
缺席→2，与 interp 未 spawn
时同形。examples/
pty_close.sa 6 检查双路 ok。
缺口 123→122。

## 验证

dune build -j2 rc0（dune/
ocaml 不在 PATH，apt 缓存
deb 恢复 3.14.0/4.14.1），
test_wasm 76/76，普查复跑
1942/1942 全 pass（3m38s）无回归。
契约项未动。披露：ioctl
stub 投影与 interp
unknown-extern 分叉如上；
term 族 std-only 解析；
pty 表缺席形。未跟踪
tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余缺口 122 名（全 1 名族）

sa_b64dec, sa_b64dec_simd,
sa_base64url_decode,
sa_base64url_encode,
sa_bcrypt_hash, sa_bcrypt_verify,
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
sa_esc_html, sa_fd_close,
sa_fd_read, sa_fd_write,
sa_fmt_bool_into,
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
sa_hkdf_sha256, sa_hmac_sha512,
sa_host_is_bun, sa_idset_add,
sa_idset_clear, sa_idset_free,
sa_idset_has, sa_idset_len,
sa_idset_new, sa_idset_remove,
sa_if_nametoindex, sa_ifaddrs_json,
sa_io_close, sa_io_flush,
sa_io_stderr, sa_io_stdin,
sa_io_stdout, sa_last_errno,
sa_md5, sa_mfind_u32, sa_mfind_u8,
sa_monotonic_ns, sa_num_add_checked,
sa_num_mul_checked,
sa_num_sub_checked, sa_parse_float,
sa_pbkdf2_hmac_sha256, sa_pem_decode,
sa_pty_kill, sa_pty_pid, sa_pty_poll,
sa_pty_pts_number, sa_pty_read,
sa_pty_resize, sa_pty_spawn,
sa_pty_try_wait, sa_pty_write,
sa_rsa_generate_keypair,
sa_rsa_jwk_to_spki,
sa_rsa_oaep_sha256_decrypt,
sa_rsa_spki_to_jwk, sa_sha1,
sa_sha256, sa_sha384, sa_sha512,
sa_std_read, sa_std_url_parse,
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
