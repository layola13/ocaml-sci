# DESIGN ruili-c 段177 sa_pty_* 10 名登记臂（2026-12-31）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段177，
不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg177/SPEC177.md`
（规格基线 96728b8/臂488/残余729，行号现读复核，
数字按段176后口径）。基线头 `c772d77`
（段176 RESULT，登记臂524、无臂残余693名、
suite2937/1/0 分段唯一红 core_http_client 基线复现
环境 loopback、478 mismatch0 有效
match348/timeout7、change_log215、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交）。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay，
完工待主会话核推回读汇报。
staging 只落树内 `.tmp/stream177/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-176：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
524 名（单 helper/空 helper 形 514 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-15955 行）；**core 名无登记臂 693 名**
（1217-524），与段176 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：`sa_pty_*` 全 10 名——spawn/read/write/poll/
resize/winsize/pid/kill/try_wait/close（core_externs
1565-1574 行恰 10 名、term_externs 2846-2855 行同列
10 名、无一已登记、不留半族）。注：sa_pty_spawn_cwd/
sa_pty_master_fd 不在 core_externs 内（provider 面
199-203 行 stream145_provider_externs、provider_arity
16058-16069、provider body 16226-16238），不在无臂
残余内，本段不混入。形状：单 helper value、无 prelude、
无 status 臂，与段165-176 同形。

## 消费者盘点（10 名）

- emit_core 臂：spawn（61020，guard n>=7，helper
  sa_cx_pty_spawn）、read（61023，n>=4，
  sa_cx_pty_read）、write（61026，n>=4，
  sa_cx_pty_write）、poll（61029，n>=3，
  sa_cx_pty_poll）、resize（61032，n>=3，
  sa_cx_pty_resize）、winsize（61035，n>=3，
  sa_cx_pty_winsize）、pid（61038，n>=2，
  sa_cx_pty_pid）、kill（61041，n>=2，
  sa_cx_pty_kill）、try_wait（61044，n>=3，
  sa_cx_pty_try_wait）、close（61047，n>=1，
  sa_cx_pty_close）；紧邻 sa_http_client_sse_turn_free
  之后、sa_term_raw_enter 之前，与 SPEC177 guard
  7/4/4/3/3/3/2/2/3/1 现读一致。
- helper 面：10 个 helper 全已登记（Bk_func
  4444-4448 行、term_decl droppable 名单
  7510-7513 行、fam_refs 闭包 7540-7549 行），
  helper closure 由既有 term 族承载，无需新
  helper、无新表面。
- provider 面：10 名不在 stream145_override_externs
  （16284-16294 行），登记臂只作用于默认模式记账。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-176 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|sa_pty_<名>||false|true` 逐名，10 名同形
aligned912/families15/declared498/named517/
unnamed395/ref_edges8050。C md5：spawn
`9bdf4fb389d1b63f1e95eafc02b34eb0` 62230B、read
`d83ae14702c0ede8ce2128e822064ffe` 59156B、write
`42b98f20eb87182b4ff2a4cf950ae3c7` 58602B、poll
`9ef0921bf0dff158554bee11bb541719` 58068B、resize
`0591a18478b226040307346cfbcb0f47` 32043B、winsize
`368aa561951f6943a083a13995a9959f` 32078B、pid
`1ea74063e61e213f63ac4693d997aa01` 57478B、kill
`d8198e186a220e57ccebff41e5c70e84` 31308B、try_wait
`462ece4e0560eba75bce085b440a349d` 58237B、close
`279728e425beef5a377e551b98b76222` 30851B。10 名合源
aligned912/uncovered1（仅 spawn 一条 untagged：
10 个 body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families15/declared498/
named517/unnamed395/ref_edges8050，C 72672B md5
`a15f5ea01518097c5da13474a4f85cd5`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-176 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_thread 臂后加 10 臂
   （guard 镜像 emit_core，单 helper value、
   无 prelude/status），lib/emit_c.ml 一文件。
3. pin：blocklist177 7 检（pty10_family_covers/
   pty10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （close guard1：0 参未登记、1 参登记）。
4. registry：change_log215->216 + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂524->534、无臂残余693->683。
单次测试上限 10 分钟，分段跑。
