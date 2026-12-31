# DESIGN ruili-c 段180 sa_std_pidfd_* 6 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段180，
不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg180/SPEC180.md`
（规格基线 96728b8/臂488/残余729，行号现读复核，
数字按段179后口径）。基线头 `bc60d6b`
（段179 RESULT，登记臂549、无臂残余668名、
suite2959/0/0 分段、478 mismatch0 有效
match348/timeout7、change_log218、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 88G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay，
完工待 watch 核推回读汇报。
staging 只落树内 `.tmp/stream180/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-179：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
549 名（单 helper/空 helper 形 539 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-16050 行）；**core 名无登记臂 668 名**
（1217-549），与段179 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：`sa_std_pidfd_*` 全 6 名——kill/send_signal/
wait/wait_raw/try_wait/try_wait_raw（core_externs
1143-1148 行，无一已登记、不留半族）。注：
sa_std_process_*pidfd* 5 名（into_pidfd/pidfd/
run_command_ext_pidfd/spawn_command_ext_pidfd/
spawn_stream_command_ext_pidfd）为另一族（同在残余），
本段不混入。形状：单 helper value、无 prelude、
无 status 臂，与段165-179 同形（emit_core 侧
Some([],...) 单值形）。

## 消费者盘点（6 名）

- emit_core 臂：kill（59844，guard n>=1，helper
  sa_cx_proc_signal(int_p 0, 9, 4)）、send_signal
  （59849，n>=2，sa_cx_proc_signal(int_p 0, int_p 1,
  5)）、wait（59854，n>=2，sa_cx_proc_wait(int_p 0, 0,
  ptr_p 1, 1)）、wait_raw（59859，n>=2，
  sa_cx_proc_wait(int_p 0, 1, ptr_p 1, 1)）、try_wait
  （59864，n>=3，sa_cx_proc_try_wait_arm(int_p 0, 0,
  ptr_p 1, ptr_p 2, 1)）、try_wait_raw（59870，n>=3，
  sa_cx_proc_try_wait_arm(int_p 0, 1, ptr_p 1, ptr_p 2,
  1)）；与 SPEC180 guard/helper/参数形现读一致
  （规格行号 96728b8 口径，当前基线如上）。
- helper 面：3 个 helper 全已登记（Bk_func
  4056-4058 行；proc_decl fam_refs 6128-6130 与
  6146-6149 行），helper closure 由既有 proc 族
  承载（6 名同在 proc_externs 2419-2424 行，
  proc_present 23269 行），无需新 helper、无新表面。
- provider 面：6 名不在 stream145_provider_externs
  （198-210 行），亦不在 stream145_override_externs
  （16379-16389 行），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 6 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-179 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|sa_std_pidfd_<名>||false|true` 逐名。6 名
同形 aligned843/families14/declared458/named477/
unnamed366/ref_edges7120。C md5：kill
`87dcaa756c861093a721eed16f11a534` 30822B、send_signal
`f9c302e3e3226b1c16d87ea0485765c2` 30930B、wait
`c5d76c6e032fc7ba561ee290058aa844` 57075B、wait_raw
`72240cf248ee0097643e72c14821372f` 57087B、try_wait
`6d43cf6212dfd702f60f436116463b13` 57320B、try_wait_raw
`557674ca6a10f1153a593d67362cb4b6` 57332B。6 名合源
aligned843/uncovered1（仅 kill 一条 untagged：6 个
body 连续发射、细块记账只首个落 untagged 条，如实
登记不按 6 冒称）/families14/declared458/named477/
unnamed366/ref_edges7120，C 61711B md5
`18d50d94e558b5d9d871a79013a42c60`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-179 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_std_fd 臂后加 6 臂
   （guard 镜像 emit_core，单 helper value、
   无 prelude/status），lib/emit_c.ml 一文件。
3. pin：blocklist180 7 检（pidfd6_family_covers/
   pidfd6_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （kill guard1：0 参未登记、1 参登记；send_signal/
   wait/wait_raw guard2：1 参未登记、2 参登记；
   try_wait/try_wait_raw guard3：2 参未登记、3 参登记）。
4. registry：change_log218->219 + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂549->555、无臂残余668->662。
单次测试上限 10 分钟，分段跑。
