# DESIGN ruili-c 段201 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段200已完工推回读
（头 a238542、登记臂758、无臂残余459、suite3106/0、
478 mismatch0 有效 match348/timeout7、
change_log239、RESULT 219行），其后首名
sa_json_writer_field_f64。本轮只收段201，不开下一段，
不发 relay（watch 负责汇报）。基线头 `a238542`
（段200 RESULT），分支 `ruili-c-panic-residual-design`
亲核一致，tracked 干净，磁盘 84G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream201/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-200：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
758 名（简单臂743 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64
条件臂3 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-16851 行）；**core 名无登记臂
459 名**（1217-758），与段200 RESULT 残余读数一致，
首名 sa_json_writer_field_f64 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_json_writer_field_f64 起，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit/push_f64/set_f64/
scanner_free/stream_free）——
sa_json_writer_field_f64、sa_json_writer_field_i64、
sa_json_writer_field_node、sa_json_writer_field_null、
sa_json_writer_field_string、sa_json_writer_finish、
sa_json_writer_finish_buffer、sa_json_writer_free、
sa_json_writer_new、sa_json_writer_object_field
（core_externs 582/583/583/584/584/585/585/586/586/
587 行），无一已登记；其后首名
sa_json_writer_write_bool。
形状：9 名单 helper Some([helper],false) +
field_f64 条件臂（body float_p 3，param3 非
F64/F32 时另引用 sa_f64，同段185 ee_emit/
段196 push_f64/段198 set_f64 形；无此引用
u64 参 body 调用未定义 sa_f64，实测 -86B）
（field_f64/field_i64/field_node/field_null/
field_string 经 sa_cx_json_writer_field、
finish 经 sa_cx_json_writer_finish、
finish_buffer 经 sa_cx_json_writer_finish_buffer、
free 经 sa_cx_json_writer_free、
new 经 sa_cx_json_writer_new、
object_field 经 sa_cx_json_writer_object_field）；
无空引用、无 status=true
（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_json_writer_field_f64（58608，n>=4，
  sa_cx_json_writer_field(3, u64_p 0, ptr_p 1, int_p 2,
  0, 0, 0, float_p 3, 0)）；
  sa_json_writer_field_i64（58603，n>=4，
  sa_cx_json_writer_field(2, u64_p 0, ptr_p 1, int_p 2,
  0, 0, int_p 3, 0, 0)）；
  sa_json_writer_field_node（58618，n>=4，
  sa_cx_json_writer_field(7, u64_p 0, ptr_p 1, int_p 2,
  0, 0, 0, 0, u64_p 3)）；
  sa_json_writer_field_null（58613，n>=3，
  sa_cx_json_writer_field(0, u64_p 0, ptr_p 1, int_p 2,
  0, 0, 0, 0, 0)）；
  sa_json_writer_field_string（58593，n>=5，
  sa_cx_json_writer_field(5, u64_p 0, ptr_p 1, int_p 2,
  ptr_p 3, int_p 4, 0, 0, 0)）；
  sa_json_writer_finish（58623，n>=2，
  sa_cx_json_writer_finish(u64_p 0, ptr_p 1)）；
  sa_json_writer_finish_buffer（58628，n>=1，
  sa_cx_json_writer_finish_buffer(u64_p 0)）；
  sa_json_writer_free（58633，n>=1，
  sa_cx_json_writer_free(u64_p 0)）；
  sa_json_writer_new（58533，n>=6，
  sa_cx_json_writer_new(int_p 0, int_p 2, int_p 3,
  int_p 4, ptr_p 5)）；
  sa_json_writer_object_field（58588，n>=3，
  sa_cx_json_writer_object_field(u64_p 0, ptr_p 1,
  int_p 2)）。
- helper 面：6 个引用名全已登记（Bk 标签
  sa_cx_json_writer_new 3891、
  sa_cx_json_writer_object_field 3892、
  sa_cx_json_writer_field/finish 3893、
  sa_cx_json_writer_finish_buffer/free 3894 行；
  fam 声明 6969-6971 行、refs 7039-7046 行），
  helper closure 由既有 json_externs（1835 行起，
  json 十名 1858-1863 行）承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（17139 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-200 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名，10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5：
sa_json_writer_field_f64
`427b9b11dd6627322d14443ea9a6dc96` 44079B、
sa_json_writer_field_i64
`ac7201ad1242b5175a853d79d00c6feb` 43995B、
sa_json_writer_field_node
`778502b21e91207d10185eaf268829af` 43999B、
sa_json_writer_field_null
`eb4761b71deebdae3874bdb55d19af52` 43911B、
sa_json_writer_field_string
`38b0aa4eee8cd9c69d11c1fca8fb4892` 44090B、
sa_json_writer_finish
`4c34f52002772d0e694a00a3009dc8bf` 40323B、
sa_json_writer_finish_buffer
`bc79bf25ae683898142da2edd1d381d5` 13469B、
sa_json_writer_free
`e949d990b8a73929af7178d523598bc7` 11599B、
sa_json_writer_new
`f19a74ba8c69e9261f609fd7a8917663` 40225B、
sa_json_writer_object_field
`75ee142e80baf13b0a16dcc95098bcb9` 37645B。
10 名合源 aligned331/uncovered1（仅
sa_json_writer_field_f64 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 60562B md5
`451ec7b8c93d891d7dc2099b739b28c5`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-200 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_json_writer_field_bool 臂后加
   10 臂（guard 镜像 emit_core，9 名单 helper
   value + field_f64 条件引用 sa_f64、无空引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist201 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard4/4/4/3/5/2/1/1/6/3）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log239->240（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂758->768、
无臂残余459->449。单次测试上限 10 分钟，分段跑
（A 段拆 a3/a4 分跑）。
