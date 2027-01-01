# DESIGN ruili-c 段203 regex 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段202已完工推回读
（头 be1421c3e0a7348683b8410a3c17aae46d3d6ce5、登记臂778、
无臂残余439、suite3120分段全绿、478 mismatch0、
change_log241、RESULT 224行），其后首名
sa_regex_free。本轮只收段203，不开下一段，
不发 relay（watch 负责汇报）。基线头 `be1421c`
（段202 RESULT），分支 `ruili-c-panic-residual-design`
亲核一致，tracked 干净（仅 untracked scratch），
磁盘 84G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream203/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-202：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
778 名（简单臂761 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64/
sa_json_writer_field_f64/sa_json_writer_write_f64
条件臂5 + scanner_free/stream_free 三引用臂2，
无重名，臂区 14625-16954 行）；**core 名无登记臂
439 名**（1217-778），与段202 RESULT 残余读数一致，
首名 sa_regex_free 一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_regex_free 起，跳过已登记特殊/条件/
三引用臂）——
sa_regex_free、sa_regex_group_count、
sa_regex_group_len、sa_regex_group_ptr、
sa_regex_group_start、sa_regex_match、
sa_regex_match_all、sa_regex_match_free、
sa_regex_match_list_at、sa_regex_match_list_count
（core_externs 540/539/537/536/538/535/542/541/544/
543 行），无一已登记；其后首名
sa_regex_match_list_free。
形状：10 名全单 helper Some([helper],false)
（free 经 sa_cx_rx_free_prog、
group_count 经 sa_cx_rx_group_count、
group_len 经 sa_cx_rx_group_len、
group_ptr 经 sa_cx_rx_group_ptr、
group_start 经 sa_cx_rx_group_start、
match 经 sa_cx_rx_do_match、
match_all 经 sa_cx_rx_match_all、
match_free 经 sa_cx_rx_free_match、
match_list_at 经 sa_cx_rx_list_at、
match_list_count 经 sa_cx_rx_list_count）；
无空引用、无条件引用（无 float_p）、
无 status=true（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_regex_free（58414，n>=1，
  sa_cx_rx_free_prog(u64_p 0)）；
  sa_regex_group_count（58412，n>=1，
  sa_cx_rx_group_count(u64_p 0)）；
  sa_regex_group_len（58402，n>=2，
  sa_cx_rx_group_len(u64_p 0, int_p 1)）；
  sa_regex_group_ptr（58397，n>=2，
  sa_cx_rx_group_ptr(u64_p 0, int_p 1)）；
  sa_regex_group_start（58407，n>=2，
  sa_cx_rx_group_start(u64_p 0, int_p 1)）；
  sa_regex_match（58392，n>=3，
  sa_cx_rx_do_match(u64_p 0, ptr_p 1, int_p 2)）；
  sa_regex_match_all（58418，n>=3，
  sa_cx_rx_match_all(u64_p 0, ptr_p 1, int_p 2)）；
  sa_regex_match_free（58416，n>=1，
  sa_cx_rx_free_match(u64_p 0)）；
  sa_regex_match_list_at（58425，n>=2，
  sa_cx_rx_list_at(u64_p 0, int_p 1)）；
  sa_regex_match_list_count（58423，n>=1，
  sa_cx_rx_list_count(u64_p 0)）。
- helper 面：10 个引用名全已登记（Bk 标签
  sa_cx_rx_do_match 4092、sa_cx_rx_group_ptr/
  sa_cx_rx_group_len 4093、sa_cx_rx_group_start/
  sa_cx_rx_group_count 4094、sa_cx_rx_free_match/
  sa_cx_rx_free_prog 4095、sa_cx_rx_match_all/
  sa_cx_rx_list_count 4096、sa_cx_rx_list_at 4097 行；
  fam 声明 6859-6862 行，refs 6924-6933 行），
  helper closure 由既有 regex_externs（1809 行起）
  承载，无需新 helper、无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（17283 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-202 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名；10 名同形
aligned319/families12/declared220/named238/
unnamed81/ref_edges1699。C md5：
sa_regex_free
`4cb52cbd6a9586b143b049baeab60974` 12830B、
sa_regex_group_count
`6c75847dbd19a5f4ddf5556266ea2a64` 12864B、
sa_regex_group_len
`36e78b49916eef535b5de0aa2aa0f11f` 13232B、
sa_regex_group_ptr
`f2aa8ddfd773d696c57787f2df5343b7` 23748B、
sa_regex_group_start
`69c839a8dfcb7935a46a3b9537e4234f` 13227B、
sa_regex_match
`d20008671a4477e3cda9b59b2c307c89` 40634B、
sa_regex_match_all
`7c41d16f8ec83820e64257b9bf9f6eba` 40828B、
sa_regex_match_free
`20b254c6ea0f5ed7c938281c9d8d16c4` 12867B、
sa_regex_match_list_at
`225f4607bab1d32ffbacd788664e6924` 14891B、
sa_regex_match_list_count
`e991962251cad14d5337b79cccd92907` 12844B。
10 名合源 aligned319/uncovered1（仅
sa_regex_free 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families12/declared220/
named238/unnamed81/ref_edges1699，
C 55253B md5
`cdc8f843c9f7326e359e297306fbae46`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-202 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_regex_compile
   臂后加 10 臂（guard 镜像 emit_core，10 名单 helper
   value、无空引用、无条件引用、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist203 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard1/1/2/2/2/3/3/1/2/1）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log241->242（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂778->788、
无臂残余439->429。单次测试上限 10 分钟，分段跑
（A 段拆 a1-a4 分跑）。
