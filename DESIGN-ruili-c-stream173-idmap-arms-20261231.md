# DESIGN ruili-c 段173 sa_idmap_* 10 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本段只收段173，
不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg173/SPEC173.md`。
基线头 `96728b833fd3be754b68a6ec325e3b33f688f750`
（段172 RESULT，登记臂488、无臂残余729名、
suite2909 pass/1 red 分段、478 mismatch0 有效
match348/timeout7、change_log211、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交）。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay、
不改 processed.json/memory，完工待主会话核推回读汇报。
staging 只落树内 `.tmp/stream173/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-172：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
488 名（单 helper 形 478 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-15836 行）；**core 名无登记臂 729 名**
（1217-488），与段172 RESULT 残余读数一致。其中
15 名 `sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：`sa_idmap_*` 全 10 名——new/free/set/set_u64/
get/get_u64/has/remove/len/clear。理由：完整小族
（core_externs 806-815 行恰 10 名、string_externs
2074-2083 行同列 10 名、无一已登记、不留半族）、
形状最简（单 helper value、无 prelude、无 status 臂，
与段165-172 同形，10 名各一 helper）、段167
sa_idset_* 姊妹族。

## 消费者盘点（10 名）

- emit_core 臂（58407-58425）：10 名十臂，单 helper
  调用、无 prelude、无 status，guard
  n>=1/1/4/3/5/3/3/2/2/1，helper
  `sa_cx_st_idmap_<名>`。
- helper 面：10 个 helper 全已登记（Bk_func
  4334-4344 行、droppable 名单 5020-5027 行、fam_refs
  闭包 5098-5118 行），helper closure 由既有族承载，
  无需新 helper、无新表面。
- provider 面：10 名不在 stream145_override_externs
  （16165-16175 行），登记臂只作用于默认模式记账。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-172 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|sa_idmap_<名>||false|true` 逐名：
new/get/get_u64/has/len 5 名 aligned342/families15/
declared248/named264/unnamed78/ref_edges1353；
free/set/set_u64/remove/clear 5 名 aligned334/
families13/declared245/named261/unnamed73/
ref_edges1345。C md5：new
`347e1dfd67957022d3902f5f341ee392` 39527B、free
`2218c7a6cb02d13a3ce257be883e5ceb` 11347B、set
`fc8bf58e58f4168e228d5ccd78fc6cd3` 31321B、set_u64
`d040c3e9b0fa44c5b6ce62a767b60eab` 31521B、get
`2ac52b8109031758d3cc770083f484e7` 40487B、get_u64
`90f674c5f1feca97acc33ec099890a41` 39939B、has
`6269449d6d4581d57cb254f761a7c5a1` 39921B、remove
`af8fad104eda945f9d79d5aca34aee5a` 11907B、len
`1b9848ae40f1a3dc3b4479995b807f79` 39694B、clear
`a7ce883992e1440fc8423de0ee9f4a70` 11551B。
10 名合源 aligned342/uncovered1（仅 new 一条
untagged：10 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 10 冒称）/families15/
declared248/named264/unnamed78/ref_edges1353，
C 49806B md5 `8d9d3647b48c79a230489e30a9b8ec84`。
hello 基线 md5 `c522e7de0392ba0f47aab8e55550d8fc`
35049B。

## 实施计划（仿段165-172 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_chan 臂后加 10 臂
   （guard 镜像 emit_core，单 helper value、无
   prelude/status），lib/emit_c.ml 一文件。
3. pin：blocklist173 7 检（idmap10_family_covers/
   idmap10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。
4. registry：change_log211->212 + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂488->498、无臂残余729->719。
单次测试上限 10 分钟，分段跑。
