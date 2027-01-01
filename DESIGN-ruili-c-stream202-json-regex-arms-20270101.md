# DESIGN ruili-c 段202 json/regex 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段201已完工推回读
（头 3203ce03ec6f7f6ce29b514425996ba688ce797a、登记臂768、
无臂残余449、suite3113分段全绿、478 mismatch0、
change_log240、RESULT 224行），其后首名
sa_json_writer_write_bool。本轮只收段202，不开下一段，
不发 relay（watch 负责汇报）。基线头 `3203ce0`
（段201 RESULT），分支 `ruili-c-panic-residual-design`
亲核一致，tracked 干净，磁盘 84G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream202/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-201：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
768 名（简单臂752 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64 条件臂4 +
scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-16903 行）；**core 名无登记臂
449 名**（1217-768），与段201 RESULT 残余读数一致，
首名 sa_json_writer_write_bool 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_json_writer_write_bool 起，跳过已登记特殊/条件/
三引用臂）——
sa_json_writer_write_bool、sa_json_writer_write_f64、
sa_json_writer_write_i64、sa_json_writer_write_node、
sa_json_writer_write_null、sa_json_writer_write_string、
sa_regex_buffer_data、sa_regex_buffer_free、
sa_regex_buffer_len、sa_regex_compile
（core_externs 587/588/588/589/589/590/548/550/549/
534 行），无一已登记；其后首名 sa_regex_free。
形状：9 名单 helper Some([helper],false) +
write_f64 条件臂（body float_p 1，param1 非
F64/F32 时另引用 sa_f64，同段185 ee_emit/
段196 push_f64/段198 set_f64/段201 field_f64 形）
（write_* 六名经 sa_cx_json_writer_write、
buffer_data 经 sa_cx_rx_buffer_data、
buffer_free 经 sa_cx_rx_free_buffer、
buffer_len 经 sa_cx_rx_buffer_len、
compile 经 sa_cx_rx_compile）；
无空引用、无 status=true
（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_json_writer_write_bool（58600，n>=2，
  sa_cx_json_writer_write(2, u64_p 0, int_p 1, 0, 0, 0, 0)）；
  sa_json_writer_write_f64（58610，n>=2，
  sa_cx_json_writer_write(4, u64_p 0, 0, float_p 1, 0, 0, 0)）；
  sa_json_writer_write_i64（58605，n>=2，
  sa_cx_json_writer_write(3, u64_p 0, int_p 1, 0, 0, 0, 0)）；
  sa_json_writer_write_node（58625，n>=2，
  sa_cx_json_writer_write(7, u64_p 0, 0, 0, 0, 0, u64_p 1)）；
  sa_json_writer_write_null（58620，n>=1，
  sa_cx_json_writer_write(6, u64_p 0, 0, 0, 0, 0, 0)）；
  sa_json_writer_write_string（58615，n>=3，
  sa_cx_json_writer_write(5, u64_p 0, 0, 0, ptr_p 1,
  int_p 2, 0)）；
  sa_regex_buffer_data（58391，n>=1，
  sa_cx_rx_buffer_data(u64_p 0)）；
  sa_regex_buffer_free（58395，n>=1，
  sa_cx_rx_free_buffer(u64_p 0)）；
  sa_regex_buffer_len（58393，n>=1，
  sa_cx_rx_buffer_len(u64_p 0)）；
  sa_regex_compile（58336，n>=3，
  sa_cx_rx_compile(ptr_p 0, int_p 1, int_p 2)）。
- helper 面：5 个引用名全已登记（Bk 标签
  sa_cx_json_writer_write 3891、
  sa_cx_rx_compile 4091、sa_cx_rx_buffer_data 4098、
  sa_cx_rx_buffer_len/sa_cx_rx_free_buffer 4099 行；
  fam 声明 regex 6858/6863-6864、json 6969 行，
  refs rx_compile 6922、rx_buffer_data 6936、
  rx_buffer_len 6937、rx_free_buffer 6938、
  json_writer_write 7040 行），helper closure 由既有
  regex_externs（1809 行起）/json_externs（1835 行起）
  承载，无需新 helper、无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（17232 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-201 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；json 六名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353，regex 四名同形
aligned319/families12/declared220/named238/
unnamed81/ref_edges1699。C md5：
sa_json_writer_write_bool
`bdcda1745c0197e261408130712fe2ff` 43846B、
sa_json_writer_write_f64
`a9aa6344078c5bd285fc13968760a23f` 43927B、
sa_json_writer_write_i64
`73b3d6772b54183e181874bc9715267d` 43843B、
sa_json_writer_write_node
`3eb51c82bd69dfbf56fe692466ea8f84` 43847B、
sa_json_writer_write_null
`1d00733c79106f3cb0e3ab0e3b88d4ad` 43759B、
sa_json_writer_write_string
`b948a575a027b5534a8c9894ac6faff7` 43938B、
sa_regex_buffer_data
`f05fa3a3315728ff504181e7a43095a6` 23138B、
sa_regex_buffer_free
`606fc9b4a71dd2899f49b64b30dbcd92` 12844B、
sa_regex_buffer_len
`199c763a98fa4f9632e86bf553966113` 12817B、
sa_regex_compile
`0a8ac916e5d2e2737b2edbedcfc68094` 50605B。
10 名合源 aligned422/uncovered1（仅
sa_json_writer_write_bool 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families14/declared314/
named333/unnamed89/ref_edges2260，
C 78052B md5
`3e0125a5c0d7a7bb3dc740a6940ebeef`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-201 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_json_writer_object_field
   臂后加 10 臂（guard 镜像 emit_core，9 名单 helper
   value + write_f64 条件引用 sa_f64、无空引用、
   无 status），lib/emit_c.ml 一文件。
3. pin：blocklist202 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard2/2/2/2/1/3/1/1/1/3）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log240->241（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂768->778、
无臂残余449->439。单次测试上限 10 分钟，分段跑
（A 段拆 a3/a4 分跑）。
