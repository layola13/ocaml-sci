# DESIGN ruili-c abort 信号文本与 mismatch abort1 收口（2026-12-23）

muse relay 83211 派单：「PQ1-PQ10全按荐登记，
ASM rc错位优先B0。下一独立设计段：abort信号
文本与mismatch abort1收口设计加探针规格，隔离
分支推回读。——muse」
工作区 ~/workspace/ocaml-sci-abort-design、分支
ruili-c-abort-design、基线
ba43ffe7bdfa81443cfc59f6bb46edc07afc0b9d
（panic 残差设计头，开工现读核对 HEAD/分支
一致、工作树干净；已读该树 AGENTS.md）。
本稿纯静态设计：只读既有文档与源码文本
（grep/读行），不改 lib/ 与 test/、不构建、
不跑 suite、不运行探针或树内脚本、不推送、
不发 relay、不改水位；挂起树与残项11/
inventory166/169/resweep99/ococ hello 未碰。
行号/计数本头现读；静态推断标「未实测」，
与既有 RESULT 实测读数分开。

既有依据：DESIGN/PROBE-SPEC/RESULT
ruili-c-panic-residual-closure-20261223
（PQ1-PQ10，83211 全按荐登记、ASM rc 错位
优先 B0；PQ8 原荐维持残项19 P3 登记，本段
即 PQ8 的后继收口设计，不推翻其信号语义
判断，只把登记形做成可实施的分段收口）、
DESIGN-ruili-c-residual19-errno-panic-
encoding-20261223（P3 abort 形两向对齐均
不推荐、sweep 归一）、DESIGN-ruili-c-
residual18-mismatch104-classification-
20261223（abort1 例 d49c0efa46 分类 S2）、
RESULT 残项20/22/23（语料478 mismatch9
不变、静默错值0，剩余 abort1+cap响亮5+
DIR held3）。

## 结论先行（推荐总表）

abort 面不是一形，是两名三端六格加邻面。
收法按「信号语义不动、文本补齐、wait 形
登记等价类」分，与 101 等价类（PQ1）同
哲学：

| 格 | 现形（下节证据） | 推荐收法 |
|---|---|---|
| libc `abort()` interp | exit134 + PANIC 文 | 不动（规格端形） |
| libc `abort()` emit_c | SIGABRT -6、无文 | AB1：调用点改走内部 helper，先写 PANIC 整行再真 `abort()`——文齐、信号/缓冲丢弃/atexit 不跑全保留 |
| libc `abort()` ASM | 疑似响亮 stub exit99 无文（静态推断，未实测） | AB2：实现为写 PANIC 整行 + 自 kill SIGABRT（兜底 exit131），去 stub99 形 |
| `sa_std_process_abort` interp/C | 双端 exit134 + PANIC 文，已统一 | 不动 |
| `sa_std_process_abort` ASM | SIGABRT -6、无文 | AB2：kill 前先写 PANIC 整行，信号保留 |

- 剩余分叉只剩 wait-status 形（exited134
  vs signaled SIGABRT）：登记等价类 +
  sweep 归一（AB0 先行、零代码），
  mismatch 计数 9->8（abort1 转 known-
  fork 解释例），静默错值仍 0。
- 顺序：AB0 归一/pin 锁现形（可与 ASM B0
  并行不同树，不抢 B0 优先序，83211）->
  AB1 emit_c 文 -> AB2 ASM 文（依赖 P-B1/
  P-B2 的 write helper 与 rodata 整行机制，
  排其后或并入 B2 标签集）。每段独立
  checkpoint + pin，不混 iov walk/残项24。
- 拒绝两向全对齐：emit_c 改 exit(134) 丢
  信号语义（残项19 P3a）、interp 自发
  SIGABRT 杀嵌入宿主（P3b），PQ8 已裁
  维持登记，本稿不重开。

## 一、现状盘点（两名三端，证据）

### 1. libc 名 `abort()`

- interp：`lib/interp.ml:22283-22325` 臂
  （inventory147）抛 `Panic_exn (134,
  "abort")`；run_module 统一打印
  `PANIC: code=134 abort\n`、exit
  `128+(134 land 0x7F)=134`
  （lib/interp.ml:42968-42973）。注释
  :22284-22324 明记 glibc 实测形（SIGABRT
  信号死、缓冲 stdio 丢弃、atexit 不跑、
  handler 返回/忽略仍信号死、fork 子进程
  signaled）与登记分叉（宿主存活、无缓冲
  对应面、无 atexit/handler 可达、fork 子
  exited/134）。
- emit_c：`abort` 在 libc_externs
  （lib/emit_c.ml:2635-2638，noreturn
  hijack 类，与 exit/_Exit 同列），不发
  声明/ stub、直连真 libc abort（preamble
  <stdlib.h> 声明）；生成 C 内部无
  `abort()` 调用点（grep 现读 0 处），
  sa_panic 走 exit（:5800-5825）。故 C 端
  信号死 -6、stderr 无文、缓冲丢弃。
  码表 case 134 文 "abort" 已在
  （:5818），但只服务 sa_std 形（下）。
- ASM：`abort` 不在 builtin_externs
  （lib/emit_asm.ml:1343 起名单 grep 无
  abort）、无 declared 专用实现（grep
  `"abort"` 0 处），按尾部响亮 stub 规则
  （:127493-127505：非 builtin 未 defined
  extern 发 exit99 stub）静态推断为
  **exit99 无文**——与 interp 134/emit_c
  -6 三端全异，且 99 与未知 extern 同形，
  调用者无法区分「真 abort」与「缺实现」。
  未实测，探针规格 A3 先锁现形（panic
  设计 PROBE-SPEC C21 已登记「ASM 待核」，
  本稿静态核到 stub 推断，仍须实测确认）。
- pin 现状：test/test_sci.ml:25774-25815
  双端 pin（run_case "abort" 134
  "before\n" + interp 同形；注释明记 C 端
  SIGABRT shell 码 134、登记分叉未 pin）。
  pin 只锁 shell 码与 stdout，不锁 wait
  形与 stderr——故 suite 绿而 sweep 记
  mismatch（sweep 比 wait 形 rc 134/-6）。

### 2. SA 名 `sa_std_process_abort()`

- interp：lib/interp.ml:32462-32463 同抛
  Panic 134 "abort"，形与 libc 名全同。
- emit_c：路由 sa_cx_proc_abort()
  （:46452）-> sa_panic(134)
  （:37304-37307）-> PANIC 整行 +
  exit(134)（码表 :5818）。与 interp
  逐字节等（残项19 已记双端统一）。
- ASM：lib/emit_asm.ml:70367-70379 专用
  实现：getpid(39) + kill(pid,6)(62) 自发
  SIGABRT，兜底 exit(131)(60) + ud2；
  无文。注意兜底 131 非 134：kill 失败
  （信号被阻塞/忽略时 kill 仍成功返 0，
  进程不死才落兜底）形与另两端 134 异，
  登记面（探针 B3 规格，阻塞形构造待核）。
- pin 现状：test/test_sci.ml:99503-99510
  core_proc_abort run_case 134 ""（C 端
  形；ASM 信号形无 pin，panic 设计表
  :250 已登记）。

### 3. mismatch abort1 确切形

语料478 例 d49c0efa46 abort_src（残项18
分类表 #7、S2 panic 编码簇）：interp
exit134、stdout "before\n"、stderr
`PANIC: code=134 abort`；C SIGABRT
rc -6、stdout 同 "before\n"、stderr 空。
残项20/22/23 RESULT 逐名登记不变；
残项22 stderr 附带计数 19 例中 abort 占
1（其余 cap5/DIR3/101细节1/expected-
pointer9）。静默错值 0：双端都响亮停、
stdout 同，分叉只在 wait 形与 stderr 文。
注意该例是 libc 名形（分类表 err 列为
interp PANIC 文）；sa_std 名不在 mismatch
内（双端已等），只 ASM 端分叉不在语料
口径（sweep 只比 interp/build-c）。

### 4. 邻面（同信号异源，不入本段收口）

- fortify/glbc 内部 abort：cap 守卫已把
  fgets/realpath 等 fortify abort 形前置
  响亮拒（残项23 RESULT：C 长行 fortify
  abort -6 现被守卫截）；double-free 等
  glibc abort 带 glibc 自有文（如
  `free(): ...`，interp 注释
  lib/interp.ml:26634-26645/26739-26757
  登记 fork 子进程形）。此类文是 glibc
  诊断、非 SA 规格文，不补 PANIC 行、
  不归一，守卫面既有登记不变。
- 用户 `panic(134)`：走用户形文 "panic"
  （emit_c sa_panic_user 分流 :5790-5799
  注释、r22 pin panic(105) 同理），与
  abort 文 "abort" 不同形，不混（探针
  C1 锁）。
- kill 自发 SIGABRT（kill(getpid,6)）：
  interp kill 臂 lib/interp.ml:24495 起
  真 Unix.kill 宿主进程——与 abort 臂
  Panic 形不同，信号真发、宿主真死，
  既有语义不动（探针 C4 登记形）。
- signal()：interp 仅返入参
  （lib/interp.ml:29911）、ASM 同
  （lib/emit_asm.ml:11821），无 handler
  注册面；故「handler 返回后仍信号死」
  形在 SA 面不可达，登记不变（探针 C5）。
- fork 子进程 abort：interp 子 exited/134
  （forked_child 路径 lib/interp.ml:
  42974-42989 Unix._exit code）、C 子
  signaled；父 wait status 形分叉
  （status 6 vs 134<<8），core-dump 位
  0x80 亦登记（:24424-24428）。归一
  口径须含此形或明示排除（AQ5）。

## 二、与 panic 三类及 PQ 裁定的关系

- PQ8（维持登记）-> 本段 AB0 即其登记
  正式化（等价类 + 归一 + pin 锁形）；
  AB1/AB2 补文是登记之上的文本收口，
  不改信号语义，不与 PQ8 冲突，仍须
  muse 裁是否入段（AQ1）。
- PQ4/PQ5（ASM 全补三段、B0 rc 先行）：
  AB2 依赖 B1 write-all helper 与 B2
  rodata 整行，排 B2 后或并入 B2 标签
  集（abort 整行与内部固定码同形）；
  AB0/AB1 不依赖 ASM 段，可先行。
  83211「ASM rc 错位优先 B0」不变，
  本段不抢序。
- PQ10（sweep stderr 纳入 + known-fork
  归一）：AB0 归一是其 abort 子集，可
  先落或随 PQ10 段落，口径须一致
  （AQ6）。
- PQ1（101 等价类）：同哲学先例——
  非确定性/形差登记等价、确定性文逐
  字节等。abort 文是确定性文（整行
  固定），故补文逐字节等；wait 形是
  形差，登记等价。
- 第二文本（PQ2）：134 无第二文本
  （interp 两名同文 "abort"、emit_c
  码表同文），不涉 14 点定点传文。

## 三、收口路线选项

| 选项 | 内容 | 改动面 | 风险/代价 |
|---|---|---|---|
| AB-A 登记+归一（AB0，推荐先行） | known-fork 等价类：exited134+PANIC 文 = signaled6+空文（AB1/2 后 = signaled6+PANIC 文）；sweep 归一计数、pin 锁三端现形（含 ASM libc 99 实测锁） | sweep 口径 + pin，零 lib 改 | mismatch 9->8 解释例；文分叉常驻待 AB1/2 |
| AB-B emit_c 补文保信号（AB1，推荐） | libc abort 调用点改走 sa_abort_libc()：fprintf(stderr,PANIC 整行) 后真 abort()；abort 留 libc_externs 防 hijack、helper 名不占 abort | emit_c 路由 1 处 + helper 1 处（复用 sa_panic 码表文或字面整行） | stderr 多一行（与 interp 等）；stdout 缓冲仍丢弃（不 fflush，保 glibc 形）；atexit/handler 形不变。体积每 TU +数十字串（估算，实施段实测） |
| AB-C ASM 补文保信号（AB2，推荐） | sa_std 标签 kill 前 write 整行；新增 libc abort 标签同形（去 stub99）；兜底 exit 改 134 与否列 AQ4 | emit_asm 标签 2 处，复用 B1/B2 helper | 依赖 B1/B2 先行；write 部分写循环同 B1 口径 |
| AB-D 全对齐 exit134 | emit_c/ASM abort 改 sa_panic(134) 形 | 小 | 丢信号语义（handler/core/wait signaled），残项19 P3a 已拒、PQ8 不重开。拒绝 |
| AB-E interp 发信号 | interp abort 臂自 kill SIGABRT | 小 | 杀嵌入宿主、破 Panic 宿主存活登记，P3b 已拒。拒绝 |
| AB-F 只归一不补文 | AB0 后停 | 零 lib | stderr 文分叉常驻，PQ10 纳入后显形；ASM libc 99 形常驻（真名与未知 extern 不分）。不推荐为终局，可作 AB1/2 裁否时终局 |

AB1 细节设计（待裁后实施段细化）：
helper 须 noreturn 形声明防调用点后代码
被 cc 当可达；fprintf 后不 fflush(stdout)
（保缓冲丢弃形，与 interp 无缓冲分叉
登记不变）；stderr 默认无缓冲、整行
一次 fprintf 形与 sa_panic_user 同；
若用户程序自带强符号 abort 定义
（runtime 覆盖形），路由改名后强符号
不再覆盖 libc 名调用点——与 weak stub
强覆盖形（abort hybrid RESULT）不同，
须探针 A6 锁并列 AQ3。
AB2 细节：整行 rodata `PANIC: code=134
abort\n` 与 B2 内部文同表维护；kill
兜底 131->134 改否不随补文自动定
（AQ4，荐改 134 与另两端等、ud2 保）。

## 四、分段序（待 muse 裁后）

1. 段 AB0：pin 锁现形（探针 A1-A3/B1-B2
   现形锁、ASM libc 99 实测确认）+
   sweep known-fork 归一口径落文；
   语料复扫预期 mismatch 9->8（abort
   转解释例）、静默 0 不变。可与 B0
   并行不同树。
2. 段 AB1：emit_c 补文保信号（探针 A1
   stderr 先红后绿、A4 缓冲形/A5 fork
   形/A6 强符号形锁）；suite 名集 +pin/
   -0 预期；语料 stderr 附带计数 abort
   文差消、rc 归一后 mismatch 不变。
3. 段 AB2：ASM 补文保信号（排 P-B2 后
   或并入；探针 A3/B1 ASM 文先红后绿、
   B3 兜底形）；ASM spot check 覆盖。
每段 fail-before pin 先行、单次测试上限
10 分钟、RESULT 登记读数口径（wait 形
须以 signaled/exited 分记，不只 shell 码）。

## 风险总表

- 静默错值：全段文/wait 形面，无值面；
  AB1 路由误改他名是唯一近邻风险，pin
  以 abort/sa_std/panic(134) 三形互锁。
- 信号语义漂移：AB1 若误 fflush 或改
  exit 即破 glibc 形，探针 A4/A5 专锁
  缓冲丢弃与 fork signaled。
- 强符号覆盖：AB1 改名路由破 runtime
  自带 abort 覆盖预期（AQ3），裁前不
  实施。
- 文表三处维护：134 整行 interp 抛出点/
  emit_c 码表/ASM rodata 三处，pin 逐端
  锁（同 panic 设计风险表）。
- perf/体积：冷路径；emit_c +串数十字/
  TU（估算）；ASM 整行串条件发射（仅
  含 abort 两名程序），无则零增。

## 待 muse 裁（AQ 清单，每问带推荐）

- AQ1 收口范围：AB0+AB1+AB2 全收
  （推荐）/ 只 AB0 登记归一（AB-F 终局）。
- AQ2 AB1 文形：PANIC 整行后真 abort
  （推荐，文与 interp 逐字节等）/ 不补
  文保 glibc 裸形登记。
- AQ3 强符号 abort 覆盖：路由改名后
  不再覆盖、登记明示（推荐）/ 保直连
  名放弃补文。
- AQ4 ASM 兜底 exit 131->134（推荐改，
  与另两端等）/ 保 131 登记。
- AQ5 fork 子 wait 形归一：纳入等价类
  （推荐，status signaled6 = exited134
  同类）/ 只归一顶层形、fork 形登记。
- AQ6 AB0 归一落点：独立小段先落
  （推荐）/ 随 PQ10 sweep stderr 段落。
- AQ7 AB2 排期：并入 P-B2 标签集
  （推荐，少一轮 helper 触碰）/ B2 后
  独立段。
- AQ8 ASM libc abort stub99 定性：
  按缺陷随 AB2 修（推荐）/ 登记为
  ASM 面差另议。

## 证据

- 文档：panic 残差 DESIGN/PROBE-SPEC/
  RESULT（PQ8/C20/C21、ASM 表 sa_std 行）、
  残项19 DESIGN P3 节、残项18 分类表 #7、
  RESULT 残项20/22/23 语料节、abort
  hybrid RESULT（强覆盖形先例）。
- 源码现读：lib/interp.ml:22283-22325、
  24424-24428、24495、26634-26645、
  26739-26757、29911、32462-32463、
  42968-42989；lib/emit_c.ml:2635-2638、
  5790-5825、37304-37307、46452；
  lib/emit_asm.ml:1343、11821、
  70367-70379、127493-127505；
  test/test_sci.ml:25774-25815、
  99503-99510。grep 现读：emit_c
  `abort()` 调用 0 处、emit_asm
  `"abort"` 0 处、sa_panic(134) 1 处、
  Panic_exn(134) 2 处。
- 本稿只新增本文档；lib/test 零改动。
  未构建、未跑 suite、未运行探针；ASM
  libc abort exit99 为静态推断未实测。
  未推送、未发 relay、未改水位。
