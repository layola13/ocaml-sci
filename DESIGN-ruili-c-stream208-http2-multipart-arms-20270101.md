# DESIGN ruili-c 段208 http2/multipart 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段207已完工推回读
（头 ec86ffd1861549130b4684bf27df9fbc360315df、登记臂828、
无臂残余389、suite3155分段全绿0红、478 mismatch0、
change_log246、relay112557已报muse），其后首名
sa_std_http2_nghttp2_version_json。本轮只收段208，
不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
基线头 `ec86ffd`（段207 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 83G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream208/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
不用（规格至216已于段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-207：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
828 名（简单臂811 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17172 行）；**core 名无登记臂
389 名**（1217-828），与段207 RESULT 残余读数一致，
首名 sa_std_http2_nghttp2_version_json 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_http2_nghttp2_version_json 起，跳过已登记特殊/
条件/三引用臂）——
sa_std_http2_nghttp2_version_json、
sa_std_http2_sensitive_headers、
sa_std_http2_status_json、
sa_std_multipart_buffer_data、
sa_std_multipart_buffer_free、
sa_std_multipart_buffer_len、
sa_std_multipart_builder_add_field、
sa_std_multipart_builder_add_file、
sa_std_multipart_builder_boundary、
sa_std_multipart_builder_content_type
（core_externs 413/412/409/526/528/527/521/522/523/
524 行），无一已登记；其后首名
sa_std_multipart_builder_finish。
形状：10 名全单 helper Some([helper],false)
（nghttp2_version_json 经 sa_cx_probe_version、
sensitive_headers/status_json 经 sa_cx_probe_const、
buffer_data/buffer_free/buffer_len 经
sa_cx_mp_buffer_data/sa_cx_mp_buffer_free/
sa_cx_mp_buffer_len、
builder_add_field/builder_add_file 经
sa_cx_mp_add_field/sa_cx_mp_add_file、
builder_boundary/builder_content_type 经
sa_cx_mp_builder_boundary/
sa_cx_mp_builder_content_type）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_std_http2_nghttp2_version_json
  （58172，n>=1，sa_cx_probe_version(ptr_p 0)）；
  sa_std_http2_sensitive_headers（58160，n>=1，
  sa_cx_probe_const(3, 常量JSON, ptr_p 0)）；
  sa_std_http2_status_json（58136，n>=1，
  sa_cx_probe_const(3, 常量JSON, ptr_p 0)）；
  sa_std_multipart_buffer_data（58596，n>=1，
  sa_cx_mp_buffer_data(u64_p 0)）；
  sa_std_multipart_buffer_free（58600，n>=1，
  sa_cx_mp_buffer_free(u64_p 0)）；
  sa_std_multipart_buffer_len（58598，n>=1，
  sa_cx_mp_buffer_len(u64_p 0)）；
  sa_std_multipart_builder_add_field（58568，n>=5，
  sa_cx_mp_add_field(u64_p 0, ptr_p 1, u64_p 2,
  ptr_p 3, u64_p 4)）；
  sa_std_multipart_builder_add_file（58573，n>=9，
  sa_cx_mp_add_file(u64_p 0, ptr_p 1, u64_p 2,
  ptr_p 3, u64_p 4, ptr_p 5, u64_p 6, ptr_p 7,
  u64_p 8)）；
  sa_std_multipart_builder_boundary（58580，n>=4，
  sa_cx_mp_builder_boundary(u64_p 0, ptr_p 1,
  u64_p 2, ptr_p 3)）；
  sa_std_multipart_builder_content_type（58585，
  n>=4，sa_cx_mp_builder_content_type(u64_p 0,
  ptr_p 1, u64_p 2, ptr_p 3)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_probe_version/sa_cx_probe_const 4026、
  sa_cx_mp_buffer_data/sa_cx_mp_buffer_len 3932、
  sa_cx_mp_buffer_free 3933、sa_cx_mp_add_field
  3929、sa_cx_mp_add_file/sa_cx_mp_builder_boundary
  3930、sa_cx_mp_builder_content_type 3931 行；
  helper 声明 probe 4934、mp 6792-6794 行、
  refs probe 4955/4956、mp 6828-6835 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  亦不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  413/1687/58172、412/1685/58160、409/1681/58136、
  526/1803/58596、528/1805/58600、527/1804/58598、
  521/1798/58568、522/1799/58573、523/1800/58580、
  524/1801/58585）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-207 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；http2 3 名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029，multipart 7 名同形
aligned282/families12/declared183/named199/
unnamed83/ref_edges1052。C md5：
sa_std_http2_nghttp2_version_json
`a960df2990d273f2861339cab8e6bf79` 37705B、
sa_std_http2_sensitive_headers
`58e2abc1afd08cfce29cf0931ae66b05` 38997B、
sa_std_http2_status_json
`e9695a8cf622c0b1b247e7b38888c4db` 39173B、
sa_std_multipart_buffer_data
`1fedb9e999adfbe574af010624e186e2` 21378B、
sa_std_multipart_buffer_free
`db1af8170133d876813f488aee4d7ce0` 11084B、
sa_std_multipart_buffer_len
`7eee64e04f56fe392b43c0dc9384afe7` 11057B、
sa_std_multipart_builder_add_field
`a2ef354c1f874c10b465b0876376e4b8` 15646B、
sa_std_multipart_builder_add_file
`02d9df7d7d91b9a710a6e0cdd714de89` 16552B、
sa_std_multipart_builder_boundary
`8cb940554c674c65def2c7d468bd19bf` 39137B、
sa_std_multipart_builder_content_type
`2848157dc6b35d7aa90203334fb2551c` 39365B。
10 名合源 aligned347/uncovered1（仅
sa_std_http2_nghttp2_version_json 一条 untagged：
10 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared242/
named259/unnamed88/ref_edges1294，
C 59355B md5
`192fb66f4ccba4ac67de192994625444`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-207 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs
   sa_std_http2_get_default_settings_json 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist208 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/1/1/1/1/1/5/9/4/4），对照名为本批
   sa_std_http2_nghttp2_version_json。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log246->247（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂828->838、
无臂残余389->379。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。
