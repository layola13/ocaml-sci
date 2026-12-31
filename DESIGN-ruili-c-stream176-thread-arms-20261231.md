# DESIGN ruili-c 段176 sa_thread_* 7 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段176，
不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg176/SPEC176.md`
（规格基线 96728b8/臂488/残余729，行号现读复核，
数字按段175后口径）。基线头 `2663681`
（段175 RESULT，登记臂517、无臂残余700名、
suite2931/0/0 分段、478 mismatch0 有效
match348/timeout7、change_log214、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交）。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay，
完工待主会话核推回读汇报。
staging 只落树内 `.tmp/stream176/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-175：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
517 名（单 helper/空 helper 形 507 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-15926 行）；**core 名无登记臂 700 名**
（1217-517），与段175 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：`sa_thread_*` 全 7 名——local_supported/
local_slot/current_id/yield_now/as_pthread_t/
into_pthread_t/raw_pthread_join（core_externs
970-976 行恰 7 名、task_externs 2234-2240 行同列
7 名、无一已登记、不留半族）。形状：单 helper value
（yield_now 为常量 `"0"`、空 helper 形，同既有
sa_net_tcp_stream_flush 空臂形）、无 prelude、
无 status 臂，与段165-175 同形。

## 消费者盘点（7 名）

- emit_core 臂：local_supported（58912，guard n>=1，
  helper sa_cx_tk_local_supported）、local_slot
  （58917，n>=1，sa_cx_tk_local_slot）、current_id
  （58920，n>=0，sa_cx_tk_current_id()）、as_pthread_t/
  into_pthread_t 共臂（58922-58927，n>=2，
  sa_cx_tk_pthread_t）、raw_pthread_join（58928，
  n>=2，sa_cx_tk_raw_join）；yield_now 在 58776-58777
  与 sa_task_deadlock_guard_arm/sa_task_yield/
  sa_coop_finish 共臂 guard n>=0 -> `"0"`，登记拆分
  只加 core_batch_refs 一臂（空 helper），不改
  emit_core 共臂、不改 C 字节。
- helper 面：5 个 helper 全已登记（Bk_func/Bk_decl
  4386-4405 行、droppable 名单 6024-6036 行、
  fam_refs 闭包 6083-6118 行），helper closure 由
  既有 task 族承载，无需新 helper、无新表面。
- provider 面：7 名不在 stream145_override_externs
  （16255-16265 行），登记臂只作用于默认模式记账。
- 登记面缺口：core_batch_refs 7 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-175 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|sa_thread_<名>||false|true` 逐名，7 名同形
aligned413/families12/declared226/named270/
unnamed143/ref_edges2440。C md5：local_supported
`23b5e7f1351266313ce9534285c7fc1c` 42051B、local_slot
`3c279a9f3f7683cfcae55ab26b2d4ede` 17143B、current_id
`5bf5d281bbb4cfb8992c8e0d14d8cffc` 17088B、yield_now
`c32c241c0be20646a69c0430af2f51f6` 16471B、as_pthread_t
`7c1755199b66babced72ff77a77ea485` 42617B、
into_pthread_t `58a4251888932bd95d799d4fcb1fa758`
42623B、raw_pthread_join
`f5ba6dbfdfd375d550ae6dc169d0d83a` 44899B。7 名合源
aligned413/uncovered1（仅 local_supported 一条
untagged：7 个 body 连续发射、细块记账只首个落
untagged 条，如实登记不按 7 冒称）/families12/
declared226/named270/unnamed143/ref_edges2440，
C 48761B md5 `197cd2d76cffa055566e5cff6bb55f19`。
hello 基线 md5 `c522e7de0392ba0f47aab8e55550d8fc`
35049B。

## 实施计划（仿段165-175 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_str 臂后加 7 臂
   （guard 镜像 emit_core，单 helper/空 helper value、
   无 prelude/status），lib/emit_c.ml 一文件。
3. pin：blocklist176 7 检（thread7_family_covers/
   thread7_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。n>=0 两名
   （current_id/yield_now）decl_conditional 以
   0 参登记、1 参仍登记核 guard 下界。
4. registry：change_log214->215 + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂517->524、无臂残余700->693。
单次测试上限 10 分钟，分段跑。
