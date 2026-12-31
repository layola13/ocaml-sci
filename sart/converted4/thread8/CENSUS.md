# emit_builtins 尾部形状普查 (sart round4 thread8, 2026-12-31)

源 sart-wt/lib/emit_asm.ml 只读。emit_builtins 9641..145492 共 135,852 行；
第三轮 batch1 已转 9641..15467 (5,827)；剩余 15468..145492 共 130,025 行。
尾部定义 = 135359..145492 (Dyn_loader 分发起到函数尾, 10,134 行)。
每行恰入一桶 (raw span / comment / blank / code 子形), 行账闭合 (assert)。

### 剩余 remaining (15468..145492, 130025 lines, 1055 raw literals, 2675249 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| raw:template | 123632 | 95.1 |
| raw:gate_names | 2111 | 1.6 |
| code:e_string | 926 | 0.7 |
| code:end_else | 715 | 0.5 |
| code:if_gate | 698 | 0.5 |
| code:other | 629 | 0.5 |
| comment | 475 | 0.4 |
| code:e_sprintf | 338 | 0.3 |
| code:e_expr | 193 | 0.1 |
| raw:tuple_table | 110 | 0.1 |
| code:let_def | 80 | 0.1 |
| code:iter_list | 60 | 0.0 |
| code:string_elem | 30 | 0.0 |
| blank | 16 | 0.0 |
| code:external_ref | 9 | 0.0 |
| code:sprintf | 3 | 0.0 |

### 尾部 tail (135359..145492, 10134 lines, 26 raw literals, 210221 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| raw:template | 10020 | 98.9 |
| raw:gate_names | 45 | 0.4 |
| code:other | 22 | 0.2 |
| comment | 13 | 0.1 |
| code:if_gate | 10 | 0.1 |
| code:end_else | 8 | 0.1 |
| code:external_ref | 7 | 0.1 |
| code:e_string | 4 | 0.0 |
| code:let_def | 2 | 0.0 |
| code:e_expr | 2 | 0.0 |
| code:iter_list | 1 | 0.0 |

### 尾前剩余 pre-tail (15468..135358, 119891 lines, 1029 raw literals, 2465028 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| raw:template | 113612 | 94.8 |
| raw:gate_names | 2066 | 1.7 |
| code:e_string | 922 | 0.8 |
| code:end_else | 707 | 0.6 |
| code:if_gate | 688 | 0.6 |
| code:other | 607 | 0.5 |
| comment | 462 | 0.4 |
| code:e_sprintf | 338 | 0.3 |
| code:e_expr | 191 | 0.2 |
| raw:tuple_table | 110 | 0.1 |
| code:let_def | 78 | 0.1 |
| code:iter_list | 59 | 0.0 |
| code:string_elem | 30 | 0.0 |
| blank | 16 | 0.0 |
| code:sprintf | 3 | 0.0 |
| code:external_ref | 2 | 0.0 |

### Dyn/Dlcodec 分发 (135359..135410, 52 lines, 4 raw literals, 2294 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| raw:gate_names | 40 | 76.9 |
| code:if_gate | 6 | 11.5 |
| code:external_ref | 6 | 11.5 |

### Tui+stub 尾 (145454..145492, 39 lines, 0 raw literals, 0 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| code:other | 18 | 46.2 |
| comment | 7 | 17.9 |
| code:e_string | 4 | 10.3 |
| code:if_gate | 2 | 5.1 |
| code:let_def | 2 | 5.1 |
| code:e_expr | 2 | 5.1 |
| code:end_else | 2 | 5.1 |
| code:external_ref | 1 | 2.6 |
| code:iter_list | 1 | 2.6 |

## 外部 emit 调用点 (emit_builtins 内, code only)

- 10743: `Sa_regalloc.xmm15_zero`
- 12039: `Unicode_data.uni_ccc_entries`
- 12040: `Unicode_data.uni_canon_entries`
- 12041: `Unicode_data.uni_compat_entries`
- 12042: `Unicode_data.uni_compose_entries`
- 12608: `Unicode_data.uni_ccc_entries`
- 12609: `Unicode_data.uni_canon_entries`
- 12610: `Unicode_data.uni_canon_pool`
- 12611: `Unicode_data.uni_compat_entries`
- 12612: `Unicode_data.uni_compat_pool`
- 12613: `Unicode_data.uni_compose_entries`
- 124720: `Hpack.huff_codes`
- 124730: `Hpack.static_table`
- 135380: `Dyn_loader_asm.emit_dl_streq`
- 135383: `Dyn_loader_asm.emit_keyring_dynamic`
- 135392: `Dyn_loader_asm.emit_quic_dynamic`
- 135406: `Dyn_loader_asm.emit_ts_dynamic`
- 135407: `Dlcodec_asm.names`
- 135408: `Dlcodec_asm.emit_dynamic`
- 135409: `Dlcodec_asm.names`
- 135410: `Dlcodec_asm.emit_static`
- 145454: `Tui_asm.emit_tui_asm`
- dtls 本地函数 emit_dtls_server_asm 定义 6968..9639, 调用点 [97994]
- builtin_externs_raw 6289..6795, 1459 names (stub 循环依赖)

## 外部模块形状

### dyn_loader_asm.ml (1..5743, 5743 lines, 134 raw literals, 105839 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| raw:template | 5196 | 90.5 |
| comment | 204 | 3.6 |
| code:string_elem | 98 | 1.7 |
| code:iter_list | 76 | 1.3 |
| code:other | 57 | 1.0 |
| code:helper_call | 51 | 0.9 |
| code:let_def | 17 | 0.3 |
| code:e_string | 13 | 0.2 |
| blank | 12 | 0.2 |
| code:e_sprintf | 8 | 0.1 |
| code:list_punct | 3 | 0.1 |
| code:sprintf | 3 | 0.1 |
| code:if_gate | 2 | 0.0 |
| code:end_else | 2 | 0.0 |
| code:external_ref | 1 | 0.0 |

### tui_asm.ml (1..2234, 2234 lines, 18 raw literals, 41154 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| raw:template | 2159 | 96.6 |
| code:let_def | 22 | 1.0 |
| blank | 20 | 0.9 |
| code:helper_call | 16 | 0.7 |
| comment | 8 | 0.4 |
| code:other | 6 | 0.3 |
| code:if_gate | 3 | 0.1 |

### dlcodec_asm.ml (1..751, 751 lines, 2 raw literals, 15668 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| raw:template | 721 | 96.0 |
| comment | 22 | 2.9 |
| blank | 3 | 0.4 |
| code:let_def | 3 | 0.4 |
| code:string_elem | 1 | 0.1 |
| code:other | 1 | 0.1 |

### quic_h3_asm.ml (1..1668, 1668 lines, 49 raw literals, 30330 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| raw:template | 1549 | 92.9 |
| comment | 47 | 2.8 |
| code:iter_list | 31 | 1.9 |
| code:helper_call | 22 | 1.3 |
| code:list_punct | 6 | 0.4 |
| code:string_elem | 4 | 0.2 |
| code:let_def | 3 | 0.2 |
| code:other | 3 | 0.2 |
| blank | 1 | 0.1 |
| code:e_string | 1 | 0.1 |
| code:e_sprintf | 1 | 0.1 |

### hpack.ml (1..291, 291 lines, 0 raw literals, 0 raw bytes)

| bucket | lines | % |
|---|---:|---:|
| code:other | 176 | 60.5 |
| code:let_def | 58 | 19.9 |
| code:if_gate | 18 | 6.2 |
| comment | 16 | 5.5 |
| blank | 15 | 5.2 |
| code:end_else | 8 | 2.7 |

## 剩余顶层门 (indent=2 if)

共 544 个, by_kind={'exists_declared': 3, 'exists_undef': 48, 'declared/defined/called': 483, 'other': 9, 'dynamic/mode': 1}
全部 if 按缩进: {2: 544, 4: 125, 6: 23, 7: 48, 8: 2, 9: 21, 11: 1}
本地 helper 定义 (剩余): [[18884, 'errno_write'], [19011, 'simple'], [19118, 'install'], [20900, 'thr_stub'], [48097, 'emit_ascii'], [48100, 'go'], [99254, 'cc_qr'], [99255, 'st'], [99612, 'cc_segment'], [100993, 'cc_affine'], [127474, 'sl'], [127475, 'fe_call'], [127481, 'fe_mul'], [127482, 'fe_add'], [127483, 'fe_sub'], [127484, 'fe_mul_n'], [127485, 'fe_sub_n'], [127486, 'fe_pow'], [127487, 'fe_pow_n'], [127488, 'copy_bytes'], [127495, 'zero_bytes'], [127502, 'is_zero'], [127916, 'qsl'], [127917, 'qcall'], [127922, 'qmul'], [127923, 'qadd'], [127924, 'qsub'], [127925, 'qcopy'], [127930, 'qzero'], [127935, 'qiszero']]

## code:other 样本 (剩余, 前 40)

- 18397: `|| (declared "sa_fmt_buffer_len" && not (defined "sa_fmt_buffer_len"))`
- 18398: `|| (declared "sa_fmt_buffer_write_to"`
- 18399: `&& not (defined "sa_fmt_buffer_write_to"))`
- 18400: `then begin`
- 18474: `then begin`
- 18520: `then begin`
- 18602: `then begin`
- 18822: `else e "    mov eax, [rip + sa_last_errno_state]";`
- 18855: `|| (declared "sa_fd_write" && not (defined "sa_fd_write"))`
- 18856: `|| (declared "sa_fd_close" && not (defined "sa_fd_close")) then begin`
- 18859: `else e "    mov qword ptr [rip + sa_last_errno_state], 22";`
- 18865: `else e "    mov [rip + sa_last_errno_state], rax";`
- 18882: `in`
- 18887: `else`
- 18889: `in`
- 18893: `errno_write "rcx";`
- 19021: `in`
- 19022: `simple "sa_unix_kill" 62 [ "    movsxd rdi, edi"; "    movsxd rsi, esi" ];`
- 19023: `simple "sa_unix_setsid" 112 [];`
- 19024: `simple "sa_unix_setpgid" 109 [ "    movsxd rdi, edi"; "    movsxd rsi, esi" ];`
- 19025: `simple "sa_unix_getpgid" 121 [ "    movsxd rdi, edi" ];`
- 19026: `simple "sa_unix_getsid" 124 [ "    movsxd rdi, edi" ];`
- 19035: `then begin`
- 19124: `in`
- 19125: `install "sa_signal_watch" 0;`
- 19126: `install "sa_signal_ignore" 1;`
- 19127: `install "sa_signal_default" 2`
- 19222: `|| (declared "sa_getitimer" && not (defined "sa_getitimer")) then begin`
- 19359: `(fun req ->`
- 19362: `[0x5401; 0x5402; 0x5403; 0x5404; 0x5413; 0x5414; 0x541B;`
- 19363: `0x540F; 0x5410; 0x5429];`
- 19365: `(fun req ->`
- 19368: `[0x5409; 0x540A; 0x540B; 0x540E];`
- 19505: `errno_write "rcx";`
- 19515: `|| (declared "sa_unix_spawn" && not (defined "sa_unix_spawn"))`
- 19516: `then begin`
- 19750: `|| (declared "sa_lstat" && not (defined "sa_lstat")) then begin`
- 19810: `|| (declared "sa_chmod" && not (defined "sa_chmod")) then begin`
- 20612: `errno_write "rcx";`
- 20665: `(fun nm ->`
