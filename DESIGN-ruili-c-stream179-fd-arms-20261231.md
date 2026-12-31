# DESIGN ruili-c 段179 sa_std_fd_* 7 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段179，
不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg179/SPEC179.md`
（规格基线 96728b8/臂488/残余729，行号现读复核，
数字按段178后口径）。基线头 `cc25eb9`
（段178 RESULT，登记臂542、无臂残余675名、
suite2951/1/0 分段唯一红 core_http_client 环境
loopback 基线复现、478 mismatch0 有效
match348/timeout7、change_log217、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 88G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay，
完工待主会话核推回读汇报。
staging 只落树内 `.tmp/stream179/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-178：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
542 名（单 helper/空 helper 形 532 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-16021 行）；**core 名无登记臂 675 名**
（1217-542），与段178 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：`sa_std_fd_*` 全 7 名——as_raw/close_raw/dup/
dup_raw/from_raw/into_raw/is_terminal（core_externs
1126-1132 行，无一已登记、不留半族）。注：裸名
fd_close/fd_open/fd_read 为另一族（同在残余），
本段不混入；sa_std_pidfd_*6 名亦分开，留其后候选。
形状：单 helper value、无 prelude、无 status 臂，
与段165-178 同形（emit_core 侧 Some([],...) 单值形）。

## 消费者盘点（7 名）

- emit_core 臂：dup_raw（59662，guard n>=2，helper
  sa_cx_fd_dup_raw(int_p 0, ptr_p 1)）、from_raw
  （59667，n>=2，sa_cx_fd_from_raw(int_p 0, ptr_p 1)）、
  into_raw（59672，n>=2，sa_cx_fd_into_raw(int_p 0,
  ptr_p 1)）、close_raw（59677，n>=1，
  sa_cx_fd_close_raw(int_p 0) 单参）、is_terminal
  （59682，n>=2，sa_cx_fd_is_terminal(int_p 0,
  ptr_p 1)）、as_raw（59687，n>=2，sa_cx_fd_as_raw
  (int_p 0, ptr_p 1)）、dup（59692，n>=2，
  sa_cx_fd_dup(int_p 0, ptr_p 1)）；与 SPEC179
  guard/helper/参数形现读一致（规格行号 96728b8
  口径，当前基线如上）。
- helper 面：7 个 helper 全已登记（Bk_func
  4265-4268 行；fam_refs 闭包 5238-5240 与
  5482-5488 行），helper closure 由既有 fs 族
  承载（7 名同在 fs_externs 2401-2407 行），
  无需新 helper、无新表面。
- provider 面：7 名不在 stream145_provider_externs
  （198-210 行）；其中 dup_raw/is_terminal 在
  stream145_override_externs（16353-16354 行），
  provider 模式下 override 分支先于 core_batch_refs
  分支（63307 行起），登记臂只作用于默认模式
  记账，provider 字节不变。
- 登记面缺口：core_batch_refs 7 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-178 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|sa_std_fd_<名>||false|true` 逐名。7 名
同形 aligned769/families13/declared434/named453/
unnamed316/ref_edges6935。C md5：as_raw
`32c7bc5b5693c1c31a209ebadd84c3c3` 55596B、close_raw
`e768ce1cd96b7c70f9e6bf43cde45ffb` 26617B、dup
`4140b41d9a95d33adc787545ad962779` 56267B、dup_raw
`22d570cee8d4dbfa0ab334f278a107c3` 56854B、from_raw
`cbe39e3e91e15ca0dadf87d4f181889b` 56743B、into_raw
`f01460c23e9ad79a2cc2c1f2bd5ce038` 56273B、is_terminal
`345ecbc643ea5eac9d9adf3e68e979ae` 54752B。7 名合源
aligned769/uncovered1（仅 as_raw 一条 untagged：
7 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 7 冒称）/families13/declared434/
named453/unnamed316/ref_edges6935，C 63862B md5
`afe4185dc4e06a884747caa092fd5acf`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-178 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_std_ws 臂后加 7 臂
   （guard 镜像 emit_core，单 helper value、
   无 prelude/status），lib/emit_c.ml 一文件。
3. pin：blocklist179 7 检（fd7_family_covers/
   fd7_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （close_raw guard1：0 参未登记、1 参登记；
   其余 guard2：1 参未登记、2 参登记）。
4. registry：change_log217->218 + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂542->549、无臂残余675->668。
单次测试上限 10 分钟，分段跑。
