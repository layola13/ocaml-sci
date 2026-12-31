# DESIGN ruili-c 段174 sa_growvec_* 9 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段174，
不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg174/SPEC174.md`
（规格基线 96728b8/臂488/残余729，行号现读复核）。
基线头 `4c3c61a08b29c591d2373b30bfb822175079fe45`
（段173 RESULT，登记臂498、无臂残余719名、
suite2916 pass/1 flaky 复过 分段、478 mismatch0 有效
match348/timeout7、change_log212、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交）。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay、
不改 processed.json/memory，完工待主会话核推回读汇报。
staging 只落树内 `.tmp/stream174/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-173：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
498 名（单 helper 形 488 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-15866 行）；**core 名无登记臂 719 名**
（1217-498），与段173 RESULT 残余读数一致。其中
15 名 `sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：`sa_growvec_*` 全 9 名——new/len/reserved/
capacity/is_empty/data_ptr/push/extend_from_slice/free。
理由：完整小族（core_externs 797-805 行恰 9 名、
string_externs 2065-2073 行同列 9 名、无一已登记、
不留半族）、形状最简（单 helper value、无 prelude、
无 status 臂，与段165-173 同形，9 名各一 helper）、
容器族承段166 bytes_buffer、167 idset、173 idmap。

## 消费者盘点（9 名）

- emit_core 臂（58419-58436）：9 名九臂，单 helper
  调用、无 prelude、无 status，guard
  n>=2/1/1/1/1/1/3/3/1，helper `sa_cx_st_gv_<短名>`
  （extend_from_slice 的 helper 为 sa_cx_st_gv_extend）。
- helper 面：9 个 helper 全已登记（Bk_func
  4325-4330 行、droppable 名单 5014-5017 行、fam_refs
  闭包 5080-5089 行，含共用 sa_cx_st_gv_check），
  helper closure 由既有族承载，无需新 helper、无新表面。
- provider 面：9 名不在 stream145_override_externs
  （16195-16205 行），登记臂只作用于默认模式记账。
- 登记面缺口：core_batch_refs 9 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-173 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|sa_growvec_<名>||false|true` 逐名：
len/reserved/capacity/is_empty/data_ptr/push/
extend_from_slice 7 名 aligned342/families15/
declared248/named264/unnamed78/ref_edges1353；
new/free 2 名 aligned334/families13/declared245/
named261/unnamed73/ref_edges1345。C md5：new
`73d0549b8f6a120c476407a9eba928f1` 13624B、len
`ba92b3b0df488a587155368a82fd1ca1` 13907B、reserved
`39dbcbb780e29756e4f64c847964e5cf` 13937B、capacity
`c8e64585d4474592652f5645c7a627c7` 13937B、is_empty
`d27652e6190ffeb187981c4fcad342a4` 13941B、data_ptr
`31960356dffdaa06771f10769ea0ee82` 23733B、push
`7c03a02e595fe71ac4a57e6fc5d99ee1` 15281B、
extend_from_slice `f644d8ea55bade9ad3647416ec52bc7f`
15549B、free `e0a8b4300079a8166526314f994fe197` 19993B。
9 名合源 aligned342/uncovered1（仅 new 一条
untagged：9 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 9 冒称）/families15/
declared248/named264/unnamed78/ref_edges1353，
C 33643B md5 `8dc02bff6eb15bc84d01f66cf7036cf1`。
hello 基线 md5 `c522e7de0392ba0f47aab8e55550d8fc`
35049B。

## 实施计划（仿段165-173 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_idmap 臂后加 9 臂
   （guard 镜像 emit_core，单 helper value、无
   prelude/status），lib/emit_c.ml 一文件。
3. pin：blocklist174 7 检（growvec9_family_covers/
   growvec9_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。
4. registry：change_log212->213 + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂498->507、无臂残余719->710。
单次测试上限 10 分钟，分段跑。
