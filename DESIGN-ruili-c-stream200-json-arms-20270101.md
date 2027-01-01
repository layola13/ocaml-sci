# DESIGN ruili-c 段200 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段199已完工推回读
（头 7d867df、登记臂748、无臂残余469、suite3099分段
3098过1红 core_http_client loopback 基线复现判环境性、
478 mismatch0 有效 match348/timeout7、
change_log238、RESULT 220行），其后首名
sa_json_stream_next。本轮只收段200，不开下一段，
不发 relay（watch 负责汇报）。基线头 `7d867df`
（段199 RESULT），分支 `ruili-c-panic-residual-design`
亲核一致，tracked 干净，磁盘 84G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream200/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-199：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
748 名（简单臂733 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64
条件臂3 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-16810 行）；**core 名无登记臂
469 名**（1217-748），与段199 RESULT 残余读数一致，
首名 sa_json_stream_next 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_json_stream_next 起，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit/push_f64/set_f64/
scanner_free/stream_free）——
sa_json_stream_next、sa_json_string_len、
sa_json_string_ptr、sa_json_stringify、
sa_json_value_count、sa_json_writer_begin_array、
sa_json_writer_begin_object、sa_json_writer_end_array、
sa_json_writer_end_object、sa_json_writer_field_bool
（core_externs 578/578/578/579/579/580/580/581/581/
582 行），无一已登记；其后首名
sa_json_writer_field_f64。
形状：10 名全单 helper Some([helper],false)
（stream_next 经 sa_cx_json_stream_next、
string_len 经 sa_cx_json_string_len、
string_ptr 经 sa_cx_json_string_ptr、
stringify 经 sa_cx_json_stringify_node、
value_count 经 sa_cx_json_value_count、
writer_begin_array/begin_object 经
sa_cx_json_writer_write、writer_end_array/end_object
经 sa_cx_json_writer_end、writer_field_bool 经
sa_cx_json_writer_field）；
无空引用、无条件引用、无 status=true
（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_json_stream_next（58627，n>=1，
  sa_cx_json_stream_next(u64_p 0)）；
  sa_json_string_len（58457，n>=1，
  sa_cx_json_string_len(u64_p 0)）；
  sa_json_string_ptr（58452，n>=1，
  sa_cx_json_string_ptr(u64_p 0)）；
  sa_json_stringify（58472，n>=2，
  sa_cx_json_stringify_node(u64_p 0, ptr_p 1)）；
  sa_json_value_count（58462，n>=2，
  sa_cx_json_value_count(u64_p 0, ptr_p 1)）；
  sa_json_writer_begin_array（58502，n>=1，
  sa_cx_json_writer_write(1, u64_p 0, 0, 0, 0, 0, 0)）；
  sa_json_writer_begin_object（58497，n>=1，
  sa_cx_json_writer_write(0, u64_p 0, 0, 0, 0, 0, 0)）；
  sa_json_writer_end_array（58542，n>=1，
  sa_cx_json_writer_end(6, u64_p 0)）；
  sa_json_writer_end_object（58537，n>=1，
  sa_cx_json_writer_end(7, u64_p 0)）；
  sa_json_writer_field_bool（58557，n>=4，
  sa_cx_json_writer_field(1, u64_p 0, ptr_p 1,
  int_p 2, 0, 0, int_p 3, 0, 0)）。
- helper 面：8 个引用名全已登记（Bk 标签
  sa_cx_json_string_ptr/string_len 3882、
  sa_cx_json_value_count 3883、
  sa_cx_json_stringify_node 3884、
  sa_cx_json_writer_write 3891、
  sa_cx_json_writer_end 3892、
  sa_cx_json_writer_field 3893、
  sa_cx_json_stream_next 3897 行；
  fam 声明 6963-6973 行、refs 7021-7051 行），
  helper closure 由既有 json_externs（1835 行起，
  json 十名 1854-1858 行）承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（17139 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-199 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名，10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5：
sa_json_stream_next
`03467fa1e796b7277afdc81672d5a0ea` 19589B、
sa_json_string_len
`ee3502f0661ac698486ce58bc4e3cad1` 11735B、
sa_json_string_ptr
`9f902ec3bd84abd36c339d3fb2c9f443` 22024B、
sa_json_stringify
`6fee426f1b2507d53031aa30bf28fc01` 46297B、
sa_json_value_count
`e321e109bf8bb9448e2ae201b24bdf6a` 38675B、
sa_json_writer_begin_array
`e27c9e5e564882170bb63f3e5cf4e32c` 43762B、
sa_json_writer_begin_object
`8db77158857e6ae144352cd0e7afc34f` 43765B、
sa_json_writer_end_array
`a6e4c16dc8043d51b192a9f44542b822` 13089B、
sa_json_writer_end_object
`f0cdde2be9063055d453b5ff1f16bd53` 13092B、
sa_json_writer_field_bool
`97c9b8aaee3eed25a734e561fd8603d8` 43998B。
10 名合源 aligned331/uncovered1（仅
sa_json_stream_next 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 76294B md5
`ebe2ca6d0b63dada4810d06291c3ae29`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-199 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_json_stream_new 臂后加
   10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist200 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/1/1/2/2/1/1/1/1/4）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log238->239（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂748->758、
无臂残余469->459。单次测试上限 10 分钟，分段跑
（A 段拆 a3/a4 分跑）。
