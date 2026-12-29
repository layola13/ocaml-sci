# FAM146 uncovered 分类清单（段146，relay 105510）

口径：478 语料（.tmp/corpus478/corpus.json 475 例 + examples/hello|fib|vtable）build-c 四模式，SA_EMIT_C_BLOCKLIST_REPORT dual JSON 首行，escape_rc=0 的 363 例求和；fam_uncovered = fine entry 首个非空白字节落在任一 family span 外（lib/emit_c.ml family_align，段83）；成员逐名来自段146 新增只读报告字段 fam_uncovered_list（kind|name|names|drop|root）。族键 = 名去 sa_std_/sa_ 前缀后首段。生成：python3 tools/fam146_uncovered.py baseline FAM146-UNCOVERED218-CLASSIFY-20261229.md。

fam_aligned 94388，fam_uncovered 218，分类合计 218。

| 族 | 条 | 例 | 名 | 成员（名×条） |
|---|---|---|---|---|
| ssh | 140 | 16 | 26 | sa_std_ssh_session_close×13、sa_std_ssh_client_connect×12、sa_std_ssh_buffer_free×11、sa_std_ssh_buffer_len×11、sa_std_ssh_auth_password×8、sa_std_ssh_buffer_data×7、sa_std_ssh_exec×7、sa_std_ssh_supported×6、sa_std_ssh_server_accept×5、sa_std_ssh_server_bind_close×5、sa_std_ssh_server_listen×5、sa_std_ssh_server_session_close×5、sa_std_ssh_auth_keyfile×4、sa_std_ssh_hostkey_fingerprint×4、sa_std_ssh_server_auth_accept×4、sa_std_ssh_server_auth_next×4、sa_std_ssh_channel_close×3、sa_std_ssh_channel_send_exit×3、sa_std_ssh_channel_write×3、sa_std_ssh_server_auth_deny×3、sa_std_ssh_server_channel_accept×3、sa_std_ssh_server_channel_exec×3、sa_std_ssh_sftp_read×3、sa_std_ssh_sftp_stat×3、sa_std_ssh_sftp_write×3、sa_std_ssh_channel_read×2 |
| tls | 23 | 3 | 17 | sa_std_tls_server_ctx_create×3、sa_std_tls_server_ctx_create_memory×2、sa_std_tls_server_ctx_free×2、sa_std_tls_server_ctx_set_alpn×2、sa_std_tls_server_ctx_set_version_bounds×2、sa_std_tls_server_accept×1、sa_std_tls_server_buffer_free×1、sa_std_tls_server_buffer_len×1、sa_std_tls_server_close×1、sa_std_tls_server_ctx_require_client_cert×1、sa_std_tls_server_negotiated_json×1、sa_std_tls_server_peer_cert_chain_json×1、sa_std_tls_server_read×1、sa_std_tls_server_session_verify_result×1、sa_std_tls_server_status_json×1、sa_std_tls_server_supported×1、sa_std_tls_server_write×1 |
| process | 11 | 4 | 5 | sa_std_process_child_id×3、sa_std_process_close×3、sa_std_process_spawn×3、sa_std_process_id×1、sa_std_process_send_signal×1 |
| ws | 9 | 2 | 9 | sa_std_ws_client_add_ca_file×1、sa_std_ws_client_close×1、sa_std_ws_client_connect×1、sa_std_ws_client_ping×1、sa_std_ws_client_recv×1、sa_std_ws_client_send_binary×1、sa_std_ws_client_send_text×1、sa_std_ws_client_supported×1、sa_std_ws_frame_parse×1 |
| pthread | 7 | 3 | 3 | pthread_spawn×3、sa_pthread_join×3、pthread_drop×1 |
| http2 | 5 | 1 | 5 | sa_std_http2_buffer_data×1、sa_std_http2_buffer_free×1、sa_std_http2_buffer_len×1、sa_std_http2_get_packed_settings×1、sa_std_http2_get_unpacked_settings_json×1 |
| net | 5 | 3 | 5 | sa_std_net_interface_addresses_json×1、sa_std_net_tcp_stream_write×1、sa_std_net_to_socket_addr_first×1、sa_std_net_unix_connect×1、sa_std_net_unix_listen×1 |
| fd | 3 | 3 | 1 | sa_fd_write×3 |
| signal | 3 | 3 | 1 | sa_signal_pending×3 |
| aes | 2 | 1 | 2 | sa_aes_gcm_decrypt×1、sa_aes_gcm_encrypt×1 |
| bcrypt | 2 | 1 | 2 | sa_bcrypt_hash×1、sa_bcrypt_verify×1 |
| io | 2 | 2 | 1 | sa_io_read×2 |
| last | 2 | 2 | 1 | sa_last_errno×2 |
| unicode | 1 | 1 | 1 | sa_unicode_normalize×1 |
| fs | 1 | 1 | 1 | sa_std_fs_canonicalize×1 |
| close | 1 | 1 | 1 | sa_std_close×1 |
| sha256 | 1 | 1 | 1 | sa_sha256×1 |
