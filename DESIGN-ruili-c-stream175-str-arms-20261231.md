# DESIGN ruili-c 段175 sa_str_* 10 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段175，
不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg175/SPEC175.md`
（规格基线 96728b8/臂488/残余729，行号现读复核，
数字按段174后口径）。基线头
`c636758f04797de405e235ed9a89b3501fecdef6`
（段174 RESULT，登记臂507、无臂残余710名、
suite2924/0/0 分段、478 mismatch0 有效
match348/timeout7、change_log213、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交）。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay、
不改 processed.json/memory，完工待主会话核推回读汇报。
staging 只落树内 `.tmp/stream175/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-174：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
507 名（单 helper 形 497 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-15894 行）；**core 名无登记臂 710 名**
（1217-507），与段174 RESULT 残余读数一致。其中
15 名 `sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：`sa_str_*` 全 10 名——is_ascii/
eq_ignore_ascii_case/utf8_char_count/utf8_validate/
utf8_char_at/utf8_char_at_byte/utf8_lossy_next/
utf8_char_range_at/trim_ascii_start_index/
trim_ascii_end_len，与 `sa_string_*`（20 名另族，
盘点确认 20 名仍无臂）分开不混。理由：完整小族
（core_externs 759-768 行恰 10 名、string_externs
2027-2036 行同列 10 名、无一已登记、不留半族）、
形状最简（单 helper value、无 prelude、无 status 臂，
与段165-174 同形，10 名各一 helper）。

## 消费者盘点（10 名）

- emit_core 臂（58371-58390，F-class string group，
  紧邻 sa_string_concat 之前）：10 名十臂，单 helper
  调用 `Some ([], Printf.sprintf ...)`、无 prelude、
  无 status，guard n>=2/4/2/2/4/5/5/5/2/2，helper
  `sa_cx_st_<短名>`（is_ascii/eq_fold/utf8_count/
  utf8_validate/utf8_char_at/utf8_char_at_byte/
  utf8_lossy_next/utf8_char_range_at/trim_start/
  trim_end）。
- helper 面：10 个 helper 全已登记（Bk_func
  4306-4311 行、droppable 名单 5001-5004 行、fam_refs
  闭包 5040-5050 行，含共用 sa_cx_st_in/slice/
  scalar/fold/is_ws），helper closure 由既有族承载，
  无需新 helper、无新表面。
- provider 面：10 名不在 stream145_override_externs
  （16223-16233 行），登记臂只作用于默认模式记账。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-174 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|sa_str_<名>||false|true` 逐名，10 名同形
aligned334/families13/declared245/named261/
unnamed73/ref_edges1345。C md5：is_ascii
`6cf80aeff3e455b53ba9b57d6d5c5b3f` 29940B、
eq_ignore_ascii_case `c75b151b4557c9e87965aeaca706ae07`
30449B、utf8_char_count
`49408aab4ae4ce98063a25a70db24945` 31126B、
utf8_validate `765fd92539bbddf33f5be800cf711e4c`
31093B、utf8_char_at `35aa7ed4da1923470dd36aa4b72134ea`
39475B、utf8_char_at_byte
`f28c27879e75dd61ee23f984b2ca03ca` 39650B、
utf8_lossy_next `bbf8257a98651a6ef4c4492eb28f3fb5`
40050B、utf8_char_range_at
`0b79e6255db418a430bd530d8e377fd0` 39728B、
trim_ascii_start_index
`f0e6c894522d928608a060e27efb3219` 30139B、
trim_ascii_end_len `863c3f39d2c8a34e385eef4def763b28`
30132B。10 名合源 aligned334/uncovered1（仅
is_ascii 一条 untagged：10 个 body 连续发射、细块
记账只首个落 untagged 条，如实登记不按 10 冒称）/
families13/declared245/named261/unnamed73/
ref_edges1345，C 48475B md5
`032591299866b5467a209ad42b19c8d1`。
hello 基线 md5 `c522e7de0392ba0f47aab8e55550d8fc`
35049B。

## 实施计划（仿段165-174 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_growvec 臂后加 10 臂
   （guard 镜像 emit_core，单 helper value、无
   prelude/status），lib/emit_c.ml 一文件。
3. pin：blocklist175 7 检（str10_family_covers/
   str10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。
4. registry：change_log213->214 + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂507->517、无臂残余710->700。
单次测试上限 10 分钟，分段跑。
