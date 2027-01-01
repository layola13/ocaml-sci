# DESIGN ruili-c 段205 dtls/fs 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay112308
派段205（残余字母序承 sa_std_dtls_buffer_len 起10名）；
段204已完工推回读（头
18750eba11f3cfc6d6078a731ac0a33251efa315、登记臂798、
无臂残余419、suite3134分段全绿0红、478 mismatch0
有效match348/timeout7、change_log243、RESULT225行、
生成C byte-identical、冻结面 bin/main.ml+lib/compile.ml
diff0），其后首名 sa_std_dtls_buffer_len。本轮只收
段205，不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
基线头 `18750eb`（段204 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 84G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream205/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-204：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
798 名（简单臂781 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17036 行）；**core 名无登记臂
419 名**（1217-798），与段204 RESULT 残余读数一致，
首名 sa_std_dtls_buffer_len 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_dtls_buffer_len 起，跳过已登记特殊/条件/
三引用臂）——
sa_std_dtls_buffer_len、sa_std_dtls_status_json、
sa_std_fs_dir_entries_get、sa_std_fs_exists、
sa_std_fs_file_from_raw_fd、sa_std_fs_file_read、
sa_std_fs_file_read_at、sa_std_fs_file_read_exact_at、
sa_std_fs_file_seek、sa_std_fs_file_write
（core_externs 420/408/1099/1134/1024/1025/1026/1027/
1031/1028 行），无一已登记；其后首名
sa_std_fs_file_write_all_at。
形状：10 名全单 helper Some([helper],false)
（dtls_buffer_len 经 sa_cx_probe_len、
dtls_status_json 经 sa_cx_probe_const、
fs_dir_entries_get 经 sa_cx_fs_dir_get、
fs_exists 经 sa_cx_fs_exists、
fs_file_from_raw_fd 经 sa_cx_fs_from_raw_fd、
fs_file_read 经 sa_cx_fs_std_file_read、
fs_file_read_at 经 sa_cx_fs_std_file_read_at、
fs_file_read_exact_at 经
sa_cx_fs_std_file_read_exact_at、
fs_file_seek 经 sa_cx_fs_std_file_seek、
fs_file_write 经 sa_cx_fs_std_file_write）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_std_dtls_buffer_len（58093，n>=1，
  sa_cx_probe_len(1, u64_p 0)）；
  sa_std_dtls_status_json（57988，n>=1，
  sa_cx_probe_const(1, "{...dtls...}", ptr_p 0)）；
  sa_std_fs_dir_entries_get（60565，n>=3，
  sa_cx_fs_dir_get(int_p 0, int_p 1, ptr_p 2)）；
  sa_std_fs_exists（60712，n>=2，
  sa_cx_fs_exists(ptr_p 0, int_p 1, 0, 0)）；
  sa_std_fs_file_from_raw_fd（60193，n>=2，
  sa_cx_fs_from_raw_fd(int_p 0, ptr_p 1)）；
  sa_std_fs_file_read（60198，n>=3，
  sa_cx_fs_std_file_read(int_p 0, ptr_p 1, int_p 2,
  out)，out=n>=4?ptr_p 3:(void *)1）；
  sa_std_fs_file_read_at（60204，n>=4，
  sa_cx_fs_std_file_read_at(int_p 0, ptr_p 1, int_p 2,
  int_p 3, out)，out=n>=5?ptr_p 4:(void *)1）；
  sa_std_fs_file_read_exact_at（60211，n>=4，
  sa_cx_fs_std_file_read_exact_at(int_p 0, ptr_p 1,
  int_p 2, int_p 3)）；
  sa_std_fs_file_seek（60236，n>=3，
  sa_cx_fs_std_file_seek(int_p 0, int_p 1, int_p 2,
  out)，out=n>=4?ptr_p 3:(void *)1）；
  sa_std_fs_file_write（60217，n>=3，
  sa_cx_fs_std_file_write(int_p 0, ptr_p 1, int_p 2,
  out)，out=n>=4?ptr_p 3:(void *)1）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_probe_const/sa_cx_probe_len 4026-4027、
  sa_cx_fs_from_raw_fd 4228、
  sa_cx_fs_std_file_read/_at/_exact_at 4229-4230、
  sa_cx_fs_std_file_write 4230、
  sa_cx_fs_std_file_seek 4232、
  sa_cx_fs_dir_get 4251、sa_cx_fs_exists 4263 行；
  probe fam 声明 4934-4935 行、refs 4955/4958 行，
  fs helper 声明 5219-5221/5232/5237 行、
  refs 5424-5431/5465/5478 行），helper closure
  由既有 probe_externs（1675 行起）承载，
  无需新 helper、无新表面。
- provider 面：9 名不在 stream145_provider_externs
  （198 行起）亦不在 stream145_override_externs
  （17324 行起），逐名带引号出现恰 3 处
  （core_externs/probe_externs/emit_core）；
  sa_std_fs_file_seek 在 override 名单
  （17367 行，emit_provider_override 17388 行
  sa_cx_prov_file_seek），带引号 5 处。override
  仅 provider 模式生效（stream145_provider_active
  门），默认/single 路径走 core mirror；已有先例
  11 名 override 名带 core_batch_refs 登记臂
  （sa_fs_file_sync/truncate、sa_std_fd_dup_raw/
  is_terminal、sa_term_* 六名、
  sa_net_tcp_stream_shutdown），本名同形登记，
  默认字节不变由 minim/478 实测。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-204 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；dtls 二名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029，fs 八名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5：
sa_std_dtls_buffer_len
`c35183cf22442a465ac518ee784362ea` 11355B、
sa_std_dtls_status_json
`b3ba7ad82907d437a07394d672e014e9` 38970B、
sa_std_fs_dir_entries_get
`b83b44e01cb63f859f6afaa345e565d7` 55990B、
sa_std_fs_exists
`b8cc4c5d09b2f990def67392020abeb4` 55140B、
sa_std_fs_file_from_raw_fd
`832b7a54280c83154cf01a2f418f5216` 55528B、
sa_std_fs_file_read
`c4568818c6c0e7c29de56eb5b117ff0c` 56272B、
sa_std_fs_file_read_at
`51cd645ffd2b39f45696f8137ec6b6df` 56706B、
sa_std_fs_file_read_exact_at
`7e1263766f007d29eeec592df896b505` 43448B、
sa_std_fs_file_seek
`c79d7e899358039add81483f37b77c5b` 54766B、
sa_std_fs_file_write
`b02bb7f008c3e32f24e77bbdaa6f8103` 54449B。
10 名合源 aligned832/uncovered1（仅
sa_std_dtls_buffer_len 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared491/
named511/unnamed321/ref_edges7172，
C 72520B md5
`c9f53c11efe0ca1f7b60c1b0b4cbbcdb`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-204 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_std_dtls_buffer_free
   臂后加 10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist205 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/1/3/2/2/3/4/4/3/3）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log243->244（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂798->808、
无臂残余419->409。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。
