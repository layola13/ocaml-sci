# DESIGN ruili-c 段199 json 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；段198已完工推回读
（头 233c02a、登记臂738、无臂残余479、suite3092分段
全绿、478 mismatch0 有效 match348/timeout7、
change_log237、RESULT 222行 md5 910a09f2），其后首名
sa_json_parse。本轮只收段199，不开下一段，
不发 relay（watch 负责汇报）。基线头 `233c02a`
（段198 RESULT），分支 `ruili-c-panic-residual-design`
亲核一致，tracked 干净（既有 untracked scratch 不动、
不纳入提交），磁盘 85G。不碰 held（inventory166
opendir/169 recvfrom、residual11/21/24/25、resweep99、
SAB；本批 10 名逐名核不在 held 名单，残余名单中亦无
opendir/recvfrom/readv/recvmsg 形名）；47 类型差不碰
待 BEAR；process_ext 通用臂 16 名不碰；默认流式不切
（仍 shadow）；冻结面 bin/main.ml + lib/compile.ml
diff 须为 0；不合并 ruili-c。
staging 只落树内 `.tmp/stream199/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-198：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
738 名（简单臂725 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形 + ee_emit/
sa_json_array_push_f64/sa_json_object_set_f64
条件臂3，无重名，臂区
14625-16757 行）；**core 名无登记臂 479 名**
（1217-738），与段198 RESULT 残余读数一致。
其中 `sa_std_process_*_command_ext*` 通用臂 16 名
本段不碰。478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1。

选族：residual 字母序前 10 名（承
sa_json_parse 起，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit/push_f64/set_f64）——
sa_json_parse、sa_json_scanner_end_input、
sa_json_scanner_feed、sa_json_scanner_free、
sa_json_scanner_new、sa_json_scanner_next、
sa_json_stream_free、sa_json_stream_get_slice_len、
sa_json_stream_get_slice_ptr、sa_json_stream_new
（core_externs 573/574/574/575/575/575/576/576/577/
577 行），无一已登记；其后首名 sa_json_stream_next。
形状：8 名单 helper Some([helper],false)
（parse 经 sa_cx_json_parse、scanner_end_input 经
sa_cx_json_scanner_end_input、scanner_feed 经
sa_cx_json_scanner_feed、scanner_new 经
sa_cx_json_scanner_new、scanner_next 经
sa_cx_json_scanner_next、get_slice_len 经
sa_cx_json_stream_slice_len、get_slice_ptr 经
sa_cx_json_stream_slice_ptr、stream_new 经
sa_cx_json_stream_new）；2 名三引用
（scanner_free 体
sa_cx_json_stream_free_in(sa_cx_json_scanners,
sa_cx_json_scanners_n, ...)、stream_free 体
sa_cx_json_stream_free_in(sa_cx_json_streams,
sa_cx_json_streams_n, ...)，臂逐体引用三名）；
无空引用、无条件引用、无 status=true
（无 sa_fr 真状态）。

## 消费者盘点（10 名）

- emit_core 臂：sa_json_parse（58274，n>=2，
  sa_cx_json_parse(ptr_p 0, int_p 1)）；
  sa_json_scanner_end_input（58554，n>=1，
  sa_cx_json_scanner_end_input(u64_p 0)）；
  sa_json_scanner_feed（58549，n>=3，
  sa_cx_json_scanner_feed(u64_p 0, ptr_p 1,
  int_p 2)）；sa_json_scanner_free（58564，
  n>=1，sa_cx_json_stream_free_in(
  sa_cx_json_scanners, sa_cx_json_scanners_n,
  u64_p 0)）；sa_json_scanner_new（58544，n>=1，
  sa_cx_json_scanner_new(ptr_p 0)）；
  sa_json_scanner_next（58559，n>=2，
  sa_cx_json_scanner_next(u64_p 0, ptr_p 1)）；
  sa_json_stream_free（58589，n>=1，
  sa_cx_json_stream_free_in(sa_cx_json_streams,
  sa_cx_json_streams_n, u64_p 0)）；
  sa_json_stream_get_slice_len（58584，n>=1，
  sa_cx_json_stream_slice_len(u64_p 0)）；
  sa_json_stream_get_slice_ptr（58579，n>=1，
  sa_cx_json_stream_slice_ptr(u64_p 0)）；
  sa_json_stream_new（58569，n>=2，
  sa_cx_json_stream_new(ptr_p 0, int_p 1)）。
- helper 面：13 个引用名全已登记（Bk 标签
  sa_cx_json_streams/streams_n 3864、
  sa_cx_json_scanners/scanners_n 3865、
  sa_cx_json_parse 3874、
  sa_cx_json_stream_slice_ptr 3897、
  sa_cx_json_stream_slice_len/free_in 3898、
  sa_cx_json_scanner_new/feed 3899、
  sa_cx_json_scanner_end_input/next 3900 行；
  fam 声明 6951-6975 行、refs 6985-7058 行），
  helper closure 由既有 json_externs（1835 行起，
  json 十名 1849-1853 行）承载，
  无需新 helper、无新表面。
- provider 面：10 名均不在
  stream145_provider_externs（198 行起）亦不在
  stream145_override_externs（17086 行起），逐名
  带引号出现恰 3 处（core_externs/族名单/
  emit_core）。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-198 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名，10 名同形
aligned331/families13/declared239/named256/
unnamed75/ref_edges1353。C md5：
sa_json_parse
`476537577832215209fe0682cf3f7549` 42679B、
sa_json_scanner_end_input
`303a230dfaf50e8165cec98de952b69d` 11824B、
sa_json_scanner_feed
`ab2d78ac18a0fa3c6c6c94467d2a0fdf` 32335B、
sa_json_scanner_free
`f8daf2010403d6903f5c551b2ca96433` 11851B、
sa_json_scanner_new
`987b024af37b01d9fb4e86a5842263fb` 39174B、
sa_json_scanner_next
`251c615799b1a577acdd0877954ed862` 46397B、
sa_json_stream_free
`4d85440038a76cae06dad4fe68a687a0` 11844B、
sa_json_stream_get_slice_len
`0a0da5b561ff70aa0fa35b236a974bdc` 11840B、
sa_json_stream_get_slice_ptr
`944175f93c5723f412330089a756150f` 22138B、
sa_json_stream_new
`b0db2f0699c528bcff86c78e343404be` 32345B。
10 名合源 aligned331/uncovered1（仅
sa_json_parse 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families13/declared239/
named256/unnamed75/ref_edges1353，
C 71211B md5
`f1c48192301a0e5f4cf84dcce3c447a3`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-198 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_json_object_set_string 臂后加
   10 臂（guard 镜像 emit_core，8 名单 helper
   value、2 名三引用、无空引用、无条件引用、
   无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist199 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard2/1/3/1/1/2/1/1/1/2）。
   如有旧 pin 源含本批名致计数漂移，明示并同步。
4. registry：change_log237->238（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、合源 uncovered0 且 C md5
同基线、hello 不变、478 corpus mismatch0、suite
分段 judge by failing names（已知环境红 emit_c
core_http_client loopback / core_pty flake 须基线
复现证明环境性才可登记）、登记臂738->748、
无臂残余479->469。单次测试上限 10 分钟，分段跑
（A 段拆 a3/a4 分跑）。
