# DESIGN ruili-c 段207 fs/http2 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段206已完工推回读
（头 c3c93b6b7b5ee77f9a0c7059a5a9dd1c24a52ea6、登记臂818、
无臂残余399、suite3148分段全绿、478 mismatch0
有效match348/timeout7、change_log245、生成C
byte-identical），其后首名 sa_std_fs_read_dir_entries。
本轮只收段207，不开下一段，不发 relay（watch 负责汇报），
不改 processed.json/memory。
基线头 `c3c93b6`（段206 RESULT），分支
`ruili-c-panic-residual-design` 亲核一致，tracked
干净（仅既有 untracked scratch，不动不纳入），
磁盘 83G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream207/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。旧编号预备规格
hidden_files/seg207/SPEC207.md 不用（规格至216已于
段185用尽），本段自盘点定族。

## 盘点（基线亲核）

方法同段165-206：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
818 名（简单臂801 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-17128 行）；**core 名无登记臂
399 名**（1217-818），与段206 RESULT 残余读数一致，
首名 sa_std_fs_read_dir_entries 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_std_fs_read_dir_entries 起，跳过已登记特殊/条件/
三引用臂）——
sa_std_fs_read_dir_entries、sa_std_fs_read_dir_json、
sa_std_fs_read_file、sa_std_fs_read_file_base64、
sa_std_fs_read_link、sa_std_fs_read_to_string、
sa_std_fs_remove、sa_std_fs_try_exists、
sa_std_http2_constants_json、
sa_std_http2_get_default_settings_json
（core_externs 1097/1098/1033/1035/1137/1034/1133/
1135/410/411 行），无一已登记；其后首名
sa_std_http2_nghttp2_version_json。
形状：10 名全单 helper Some([helper],false)
（read_dir_entries/read_dir_json 经
sa_cx_fs_std_read_dir、read_file/read_file_base64/
read_to_string 经 sa_cx_fs_std_read_whole、
read_link 经 sa_cx_fs_read_link、
remove 经 sa_cx_fs_path_op、
try_exists 经 sa_cx_fs_exists、
http2_constants_json/http2_get_default_settings_json
经 sa_cx_probe_const）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_std_fs_read_dir_entries（60647，
  n>=4，sa_cx_fs_std_read_dir(ptr_p 0, int_p 1,
  int_p 2, 0, ptr_p 3)）；
  sa_std_fs_read_dir_json（60652，n>=4，
  sa_cx_fs_std_read_dir(ptr_p 0, int_p 1, int_p 2,
  1, ptr_p 3)）；
  sa_std_fs_read_file（60339，n>=4，
  sa_cx_fs_std_read_whole(ptr_p 0, int_p 1, int_p 2,
  0, ptr_p 3)）；
  sa_std_fs_read_file_base64（60351，n>=4，
  sa_cx_fs_std_read_whole(ptr_p 0, int_p 1, int_p 2,
  2, ptr_p 3)）；
  sa_std_fs_read_link（60819，n>=3，
  sa_cx_fs_read_link(ptr_p 0, int_p 1, ptr_p 2)）；
  sa_std_fs_read_to_string（60345，n>=4，
  sa_cx_fs_std_read_whole(ptr_p 0, int_p 1, int_p 2,
  1, ptr_p 3)）；
  sa_std_fs_remove（60667，n>=2，与 sa_fs_remove_file
  共臂，sa_cx_fs_path_op(ptr_p 0, int_p 1, 0, 0)）；
  sa_std_fs_try_exists（60809，n>=3，
  sa_cx_fs_exists(ptr_p 0, int_p 1, ptr_p 2, 1)）；
  sa_std_http2_constants_json（58104，n>=1，
  sa_cx_probe_const(3, 常量JSON, ptr_p 0)）；
  sa_std_http2_get_default_settings_json（58110，
  n>=1，sa_cx_probe_const(3, 常量JSON, ptr_p 0)）。
- helper 面：引用名全已登记（Bk 标签
  sa_cx_fs_std_read_dir 4250、sa_cx_fs_std_read_whole
  4234、sa_cx_fs_read_link 4264、sa_cx_fs_path_op
  4261、sa_cx_fs_exists 4263、sa_cx_probe_const
  4026 行；helper 声明 5232/5222/5237/5235/5237/
  4934 行、refs 5464/5434/5480/5473/5478/4955 行），
  helper closure 由既有 probe_externs 承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在 stream145_provider_externs
  亦不在 stream145_override_externs，逐名带引号出现
  恰 3 处（core_externs/probe_externs/emit_core：
  1097/2372/60647、1098/2373/60652、1033/2308/60339、
  1035/2310/60351、1137/2412/60819、1034/2309/60345、
  1133/2408/60667、1135/2410/60809、410/1683/58104、
  411/1684/58110）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-206 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；fs 8 名同形
aligned769/families13/declared434/named453/
unnamed316/ref_edges6935，http2 2 名同形
aligned291/families13/declared202/named219/
unnamed72/ref_edges1029。C md5：
sa_std_fs_read_dir_entries
`8ddd195bc6e1eb8ed9f805da4f0a314b` 62281B、
sa_std_fs_read_dir_json
`bcd7c544b593462f7279a62396225dc9` 62272B、
sa_std_fs_read_file
`8da4df6bc12f991305c4b9aca8250c14` 60166B、
sa_std_fs_read_file_base64
`d80b0ca390ed1a8c4422a5f9c42a9bba` 60187B、
sa_std_fs_read_link
`030ca5197ddc8bee2aa86f896b128944` 56617B、
sa_std_fs_read_to_string
`ee3e2623d161fdfad93461eb7e6ca81f` 60181B、
sa_std_fs_remove
`de2a57fd658412f6f2922f03ab3b7c33` 49345B、
sa_std_fs_try_exists
`4b0c7a0e603ca74cfba3aa4224b190ae` 55238B、
sa_std_http2_constants_json
`3fec7d7fd43ba9902f07b15e47776591` 39593B、
sa_std_http2_get_default_settings_json
`781df2e4e6a6d76d87c3bb54b4db1c5e` 39138B。
10 名合源 aligned832/uncovered1（仅
sa_std_fs_read_dir_entries 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared491/
named511/unnamed321/ref_edges7172，
C 79781B md5
`71e87b92ceab70928eb56684266bbbe0`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-206 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_std_fs_open_write 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist207 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard4/4/4/4/3/4/2/3/1/1），对照名为本批
   sa_std_fs_read_dir_entries。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log245->246（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂818->828、
无臂残余399->389。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。
