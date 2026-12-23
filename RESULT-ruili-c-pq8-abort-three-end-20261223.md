# RESULT ruili-c PQ8 abort 三端形实施（2026-12-23）

依据 muse relay 86547「下一段PQ8开工,完工
推回读报」。基线
4a982a42b1a8a86e5d2e34651813a90b3b5e1dfe
（SQ5 头，已推回读），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）。不推送、
不发 relay、不改水位（待 watch 核推回读
汇报 muse）；不碰 SAB/残项11/166/169/
resweep99/ococ hello/27 备份。82713 只裁
101 细节、83243 留 exit 形登记等价，
86547 入段统一为新裁，无保 134 冲突。

**结论：PQ8 实施闭合，静默错值 0，闸过。**
abort 两名（libc `abort`、
`sa_std_process_abort`，仓内全入口枚举
无第三名）三端统一：stdout 前缀保留、
stderr `PANIC: code=134 abort\n` 整行
逐字、wait 信号死 -6。interp 由 exited
134 改 SIGABRT 死；emit_c proc 名由
sa_panic(134) exited 134（probe 发现的
同族异形）改整行后真 abort；ASM 不动
（AB2 已 -6）。用户 panic 134 保持
exited 134 + panic 文，未误伤。probe
17 形 before match4/fork13/静默0 →
after match15/fork2/静默0（fork2 仅
ASM fork 未实现 stub99 邻面，KF-NBR-08
登记，非 abort 族）；pin 4 名；full
suite 1544/0；KF-ABT-01/KF-NBR-02 退役
墓碑，登记 26/0/15；478 全扫 match328/
mismatch0/静默0，abort1 转 match。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 4a982a4 | SQ5 头（已推回读） |
| probe | f54ada3 | PROBE + 证据 before 17 行，match4/fork13/静默0 |
| 实施 | c558fa8 | interp Abort_exn+run_module 信号死、emit_c proc 真 abort、bin/main 顶层同形、证据 after 17 行 |
| pin | 8613c5b | pq8 pin 4 名，单跑 4/4 后提交 |
| 登记+语料 | 9c4f0e8 | KF-ABT-01/KF-NBR-02 退役 26/0/15、change_log40、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- interp（lib/interp.ml）：新增
  `Abort_exn`（独立于 Panic_exn，用户
  panic 134 不误伤）；两名 raise 之；
  run_module 捕获后 stderr 写 PANIC 整行、
  flush stdout/stderr、SIGABRT 复位默认+
  解阻塞、自发信号死，兜底 _exit 134。
  bin/main.ml 顶层同捕获（call_named/
  test 路径）。
- 宿主内嵌/套件调用面（现读明列）：
  run_module 调用方进程随 abort 死
  （C/ASM 同语义）；套件内进程内调用面
  仅原 test_sci.ml expect_run "interp
  abort" 一处，已改 fork 子进程 pin；
  core_proc_abort（emit_c 子进程）、
  asm_abort_case（ASM 子进程）不受影响。
  call_named/call_function 宿主可捕获
  Abort_exn 存活（不经 run_module 边界），
  CLI do_test 路径 Abort_exn 上抛至
  bin/main 顶层信号死。fork 子 abort：
  子进程信号死，父 wait st=6（probe
  f1/f2 interp/emit_c 同）。
- emit_c（lib/emit_c.ml）：
  sa_cx_proc_abort 内联 fprintf 整行后
  abort()（不依赖 abort 名触发的
  abort_text chunk，双声明/单 proc 名
  均验，probe b1/a2）。libc abort 名
  AB1 形不变。缓冲 stdio 丢弃/atexit
  不跑的 glibc 形保留；interp stdout
  回调无缓冲、flush 宿主通道，差异
  登记面不变。
- ASM（lib/emit_asm.ml）：只更新陈旧
  注释，发射不变。

## 读数

- probe（17 形三端 rc/wait/stdout/stderr
  逐字节，脚本 .tmp/pq8/probe.py 不入仓）：
  before match4（e1 early 先行 rc1、d1/d2
  自定义同名 42/43、p1 panic134 exited）
  /fork13/静默0；fork 全死形分叉、文逐字
  同：interp 两名 exited134、emit_c proc
  名 exited134、ASM 两名 -6、emit_c abort
  名 -6，f1/f2 fork 子 st interp34304/
  emit_c abort6/proc34304、ASM stub99。
  after match15/fork2（f1/f2 仅 ASM fork
  stub99，interp/emit_c 子 st=6 同）/静默0。
  证据 known-fork-registry-pq8-evidence-
  20261223.jsonl 34 行（before17+after17）
  md5 1c8004bfe7a4f14de39eaeef3d7abec7。
- pin：pq8 4 名（interp abort/proc_abort
  fork 子进程 WSIGNALED sigabrt+stdout/
  stderr 文件逐字、emit_c proc_abort
  create_process 同形、interp 用户
  panic134 exited），抽块单独编译跑
  4/4（.tmp/pq8/pin_only2）后 checkpoint，
  suite 日志内 4 名全 ok。名集变化：
  删 "interp abort"（进程内形）+新增
  pq8 4 名，净 +3。
- full suite：日志 .tmp/pq8/suite.log
  1725 行 md5 782b3287f68c0a79b00df99db
  557e665，尾行原文 `1544 passed; 0
  failed; 0 skipped`，rc0，475s <10 分钟，
  FAIL 逐名 0。基线 1541 + 净增 3 = 1544，
  逐名合（tls flaky 族本跑未现红，不冒认
  修复）。
- 登记表：KF-ABT-01（hash d49c0efa46）
  与 KF-NBR-02（panic-abort-shape）退役
  墓碑（status 已消除、closure_relay
  86547、shapes 实测 -6+整行、gaps 记旧
  分叉形再现入未解释），entries/
  candidates/tombstones 28/0/13→26/0/15，
  change_log 39→40（末条
  pq8-abort-three-end，86547），layers
  A24/B12/C5 不变（entries A15/B10/C1、
  tombstones A9/B2/C4），registry_sha256
  18e4d09a7f4152d9294b26ae8346779f1342d
  2952362a81133b06f9ecbe85180。状态分布：
  登记等价13/登记邻面6（NBR-01/04..08）/
  待实施批2/flaky 边缘4/held 随166 1。
  KF-NBR-08 gaps 记 fork 子 st=6+ASM
  fork stub99；KF-NBR-01 gaps PQ8 句
  更新。validate（--probes）violations
  []、check-view diffs []、gate --expect
  26,0,15 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/107/141；
  锚同步计数/AQ 条5/B 层 entries10/
  tombstones15/change_log40，t2/u3
  ABT-01 墓碑形判定更新）。
- 478 全扫**已跑**：同 PQ9 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发，92.7s。match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；唯一
  旧 mismatch abort1（d49c0efa46）转
  match（双端 -6、before\n、整行逐字），
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。逐名对照 PQ9
  全扫：cat/rc 差仅 abort1，stdout 差 0，
  stderr 差 2 例 timeout server_src
  stub 刷屏量（aa9be8cd9b/ca81c6fbd7），
  非 PQ8 面。证据 known-fork-registry-
  corpus478-pq8-evidence-20261223.jsonl.gz
  入仓（11 行，gz 774,598 字节 md5
  25f520eb792abddc54a07443676e2616，解压
  199,136,510 字节 md5
  d72d94b8a44714dc91ba2e5f725d88d6 一致）；
  原始 sweep.jsonl 在 .tmp/corpus478-pq8/
  （scratch 保留未清）。

## 未验/残差明列

- ASM fork 未实现 stub99（probe f1/f2
  fork2），KF-NBR-08 邻面登记维持，
  本段未扩。
- KF-NBR-04/05/06/07（fortify 文/
  panic(134) 文/kill 自发/signal 无
  handler）shapes 仍陈旧占位（emit_c
  stderr 空等），本段只探 p1 panic134
  实测三端 exited134+panic 文，未改
  登记（任务面只 ABT-01/NBR-02）。
- SIGABRT handler/ignored/blocked 形：
  interp 复位默认+解阻塞后自发（handler
  不跑，与 glibc handler 先跑形异，无
  SA 入口可达 handler，登记面不变）；
  未实测 ignored/blocked 宿主形。
- 缓冲 stdio（printf 未 flush）前缀：
  emit_c/ASM 真 abort 丢弃、interp 回调
  无缓冲保留，KF-NBR-04 邻面登记面，
  本段 probe 前缀为 sa_print_bytes
  无缓冲形（语料形）。
- 线程内 abort（sa_task/pthread 入口
  调 abort 名）未探；interp 任务同步
  模型下 Abort_exn 上抛 run_module 同
  死形，emit_c 真 abort 全进程死，未验。
- Windows/非 Linux 信号形未验。
