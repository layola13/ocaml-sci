# DESIGN ruili-c 残项21-P1b panic stderr 文分叉（2026-12-23）

muse relay 82669 派单第一项：残项21 树挂起登记、
不重复催放行，先转独立活。本稿只读既有
RESULT/DESIGN/语料清单与静态源码，摸清 P1b
（残项19 DESIGN 登记的 stderr 文统一候选，
DESIGN-ruili-c-residual19-errno-panic-encoding-
20261223.md:147-149、184）分叉现形、路线、
改动面与风险，推荐与待 muse 裁清单。不实施、
不动挂起树、不改 lib/ 与 test/。基线残项20 头
f6935efcfa3a97e12ebb99fdf51342f4d89ec4c4（开工
现读核对 HEAD 一致、工作树干净）。行号均为该头
现读。

## 结论先行（推荐）

- **推荐路线 B-lite：emit_c 侧对齐 interp 文形，
  sa_panic 内置 code->规范 msg 表 + 用户 panic
  分流**。即 C 端输出 `PANIC: code=<n> <msg>\n`
  与 interp 同形；内部 panic 的 msg 由码表给出
  （一处改动覆盖全部 72 处字面 sa_panic 调用点，
  不逐点改），用户 `Panic`/`Panic_msg`/
  assert_eq 走单独入口复刻 interp 的 msg 形
  （"panic" / 用户文 / "assert_eq"）。interp 零
  改动，与残项18 路线乙「C 侧镜像 interp 严形」
  及残项20 E3/P1 的对齐方向同向。
- 不能逐字全等处只有三类，须登记而非假装统一：
  (1) interp 101 msg 带动态细节
  `(block %d @ %Ld + %d)`，C 端无 block 编号，
  只能给无细节规范文；(2) 同码多 msg（107/1215/
  1216/1402 各两文）码表只能选一文，或升级为
  逐点传 msg（路线 B-full，改动面大一档）；
  (3) libc `abort` 名 C 端直连信号、无文，
  interp `PANIC: code=134 abort`，随 abort
  信号形登记（残项19 P3 已裁保持登记），P1b
  不顺带动。
- 最小备选路线 A：只改 sa_panic 一行文形为
  `PANIC: code=%llu\n`（残项19 DESIGN:147-149
  原登记形），前缀统一、msg 仍缺。零风险但
  分叉只消一半。
- 零成本备选路线 D/E：保持登记 + sweep stderr
  归一，或双端 pin 现文锁形。当前 sweep 只比
  rc/stdout（残项19 DESIGN:127-128），文分叉
  不计 mismatch，故 P1b 纯属用户可见面统一，
  不影响任何现有读数。

## 分叉现形

### 双端文形（静态现读）

- interp：`Panic_exn (code, msg)` 在 run_module
  统一打印 `PANIC: code=%d %s\n`、exit
  `128 + (code land 0x7F)`（lib/interp.ml:
  42970-42973）；bin/main.ml:443-445 同形兜底。
  msg 在抛出点逐点写死（下表）。
- emit_c：全部内部 panic 汇到一个 helper
  `sa_panic(code)`，只打印 `panic %llu\n`、exit
  `128 + (code & 127)`（lib/emit_c.ml:4189-4192）。
  无 msg 参数，故文分叉是结构性的：前缀大小写/
  形不同，且 C 端整段缺 msg。
- 用户 panic 指令：interp `Panic` 指令 msg 写死
  "panic"、`Panic_msg` msg 为用户文（读不出时
  空串），统一走上行形（lib/interp.ml:
  15521-15533）；emit_c `Panic` 只调 sa_panic，
  `Panic_msg` 先 `fwrite(msg,1,len,stderr)` 再
  sa_panic（lib/emit_c.ml:50338-50345）——用户文
  在 C 端无前缀、无补换行，与 `panic <n>` 行
  拼接顺序亦反（文在前、码在后；interp 码在前、
  文在后）。用户文不带尾换行时 C 端两段粘连
  成一行。
- assert_eq：interp `Panic_exn (code, "assert_eq")`
  动态码（lib/interp.ml:31757-31761）；emit_c
  对应形 `sa_panic((uint64_t)sa_cx_js_i63(code))`
  无文（lib/emit_c.ml:29292）。
- 相邻面已统一、不在 P1b 内：守卫响亮拒双端同为
  `error[Runtime]: <msg>\n` exit 1（emit_c
  sa_cx_guard_loud lib/emit_c.ml:6191-6194；
  interp Runtime_error 经 bin/main.ml:440-442），
  残项18 路线乙已对齐文形。
- 第三端 ASM：panic 只 exit、无任何文，
  Panic_msg 只写用户文（lib/emit_asm.ml:
  1231-1254；div0 形 372-376）。残项19 登记的
  P1b 只涉 interp/emit_c，ASM 是否入面待 muse
  裁（见待裁清单）。

### 码/msg 清单（静态枚举）

interp 字面 Panic_exn 共 13 码；emit_c 字面
sa_panic 共 11 码 72 处（grep 现读计数：
100x5、101x36、105x4、107x2、109x1、1215x2、
1216x3、134x1、1402x15、1704x2、9001x1）。
rc 双端同公式 128+(code&127)，下表 rc 为该式
值（134 除外见注）。

| 码 | interp msg（出处） | emit_c | rc |
|---|---|---|---|
| 100 | division by zero（interp.ml:1242 等 4 处） | panic 100 | 228 |
| 101 | memory access out of bounds (block %d @ %Ld + %d)（interp.ml:1044-1046，另 24366/24467/25005 同形） | panic 101（36 处，含 data-cap/派生等） | 229 |
| 102 | native escape ($) unsupported in interpreter（interp.ml:15608） | 无此码 | 230 |
| 105 | null or invalid pointer dereference（interp.ml:1007 等 6 处） | panic 105（4 处，残项20 P1 后） | 233 |
| 107 | allocation size out of range（15314）/ malloc size negative（21052） | panic 107（2 处） | 235 |
| 108 | call stack overflow（15254） | 无此码 | 236 |
| 109 | sa_task: send on closed channel（41615） | panic 109（1 处） | 237 |
| 1215 | growvec push/extend exceeds reservation（36278/36299） | panic 1215（2 处） | 255 |
| 1216 | growvec reservation/extend overflow（36238/36296） | panic 1216（3 处） | 128 |
| 134 | abort（22325、32463） | sa_panic(134) 1 处（36782，sa_std_process_abort）文 panic 134；libc abort 名直连 SIGABRT 无文 | 134 / -6 |
| 1402 | sa_unicode_normalize: invalid form code / invalid UTF-8 input（7559/7565） | panic 1402（15 处） | 242 |
| 1704 | realloc size negative（21101/21147） | panic 1704（2 处） | 180 |
| 9001 | arithmetic overflow（42528） | panic 9001（1 处） | 161 |
| 动态 | Panic->"panic"、Panic_msg->用户文、assert_eq->"assert_eq" | panic <n>；Panic_msg 用户文裸写在前 | 128+(n&127) |

即分叉计数：双端共有 11 码全部分叉（文形 +
msg 缺失）；interp 独有 2 码（102/108，C 端无
对应形，非文分叉而是面差，登记不扩）；动态形
3 类分叉（Panic/Panic_msg/assert_eq）。

### 语料与 pin 现形

- 语料 478 例中 panic 文分叉的登记例：
  2123de8233 getenv_src（DESIGN 残项18 分类表
  #6：interp 233 `PANIC: code=105 null or
  invalid pointer dereference` / C 当时 229）。
  残项20 P1 后双端 rc 同为 233、该例已消解出
  mismatch（RESULT 残项20 语料节），但 stderr
  仍 `PANIC: code=105 ...` / `panic 105` 分叉
  （RESULT 残项20:93-94 登记 P1b 未做）。
  d49c0efa46 abort_src（分类表 #7：134/-6）文
  分叉随信号形登记，残项20 后仍在剩余 9 例内。
- sweep 口径只比 exit/stdout 逐字（RESULT
  残项20 语料节；残项19 DESIGN:127-128 明记
  文分叉不计 mismatch），故其余语料例即使
  panic 文分叉也不显形；478 例中实际触发
  panic 的例数无现成登记，本稿不引记忆数，
  实施段若要计数须以 stderr 入比对的 sweep
  变体实测（见实施步骤）。
- suite pin 不锁 stderr 文：interp 侧 run_str
  把 stderr 丢弃（test/test_sci.ml:84），r18/
  r20 panic pin 只锁 rc/stdout（test_sci.ml:
  135763-135775）；全 test 无 `PANIC: code`
  字面（grep 现读）。stderr 双端逐字 pin 有
  先例可仿（errno a 双端 err 逐字比，
  test_sci.ml:132113/132163 一带）。

## 路线

- **A 前缀统一（残项19 原登记形）**：sa_panic
  一行改 `PANIC: code=%llu\n`。改动面 1 行；
  msg 仍缺、Panic_msg 顺序仍反。风险近零
  （无 pin 锁文）；收益：文形前缀与 interp
  同、grep/日志解析统一。分叉消一半。
- **B-lite 码表规范文（推荐）**：sa_panic 内
  switch(code) 给规范 msg，打印
  `PANIC: code=%llu %s\n`；用户 panic 分流到
  sa_panic_user(code,msg,len) 复刻 interp 三形
  （Panic->"panic"、Panic_msg->用户文、
  assert_eq->"assert_eq"，emit 点 50338-50345
  与 29292 改调用）。改动面：emit_c helper 一处
  + 3 个发射点，72 处字面调用点不动。残差
  登记：101 无 block 细节；107/1215/1216/1402
  码表各选一文（与 interp 另一文仍分叉，选文
  原则见待裁）；102/108 C 端无形；abort 名
  无文。风险：用户 Panic 用内部码（如 105）
  时若误走码表会给出错误 msg——分流设计即防
  此，pin 须覆盖用户 Panic 105 形；stderr
  消费者（外部 golden/日志解析）文变，仓内
  无 pin 锁文已核，仓外不可见、登记。
- **B-full 逐点传 msg**：sa_panic(code,msg)，
  72 处字面点逐点填 interp 对应文，同码多文
  亦可逐字等（101 细节除外，C 端无 block 号，
  至多填 off/width 部分细节、仍不等）。改动面
  最大：72 点审计 + 模板串全动，回归面同
  B-lite 但 diff 大一个量级；收益只比 B-lite
  多 4 码的第二文。性价比低，不推荐，除非
  muse 定「逐字全等」为规格。
- **C interp 向下对齐 C**：interp 改打印
  `panic %d\n`、丢 msg。改动面小（interp 一处
  + bin/main 兜底），但丢全部诊断文、与路线乙
  「interp 为规格端」相悖，且嵌入宿主的 stderr
  回调面被改。不推荐。
- **D 保持登记 + sweep 归一**：不动代码，sweep
  若将来纳入 stderr 则 known-fork 归一 panic
  文。零成本；用户可见分叉常驻。
- **E 双端 pin 现文**：不统一，只加 stderr
  双端 pin 锁现形，防文再漂移。可与 D 叠加；
  若 muse 裁不统一，建议至少 E（锁形后将来
  统一有 fail-before 基线）。

## 推荐实施步骤（待 muse 裁 B-lite 后，残项21 序内）

1. fail-before：新增 stderr 双端 pin 先红——
   null 解引用（105）、OOB（101）、div0（100）、
   用户 Panic/Panic_msg/assert_eq 各一形，
   interp/C stderr 逐字比（仿 errno a 先例）；
   abort 名形 pin 锁登记形（134 文 / -6 无文）
   不改。
2. emit_c：sa_panic 码表 + sa_panic_user 分流，
   3 发射点改调用；interp 零改动。
3. suite 全量名集对照（预期 +pin 名、-0；
   229/233 等 rc pin 不动）；语料复扫同口径
   （rc/stdout，预期 mismatch 不变 9），另跑
   一次 stderr 入比对的 sweep 变体计数文分叉
   残差（101 细节/同码第二文/abort 三类逐名
   登记），不冒认全等。
4. RESULT 登记残差三类与选文表。

## 待 muse 裁

1. 路线：B-lite（推荐）/ A 前缀统一 / B-full
   逐字 / D+E 登记锁形。
2. B-lite 同码多文选文：107（allocation size
   out of range vs malloc size negative）、
   1215/1216（push vs extend）、1402（invalid
   form code vs invalid UTF-8 input）各选哪文，
   或接受码表给无细节上位文（如 1402 给
   "sa_unicode_normalize: invalid input"，与
   interp 两文都不等、但双端自洽——须 interp
   同步改文才全等，那是动规格端，另裁）。
3. 101 细节：C 端规范文无细节登记，还是
   interp 同步去掉 `(block ...)` 细节使双端
   逐字等（动 interp 文、丢诊断细节）。
4. ASM 端 panic 无文是否入 P1b 面（本稿按
   残项19 登记只涉 interp/emit_c，ASM 另段）。
5. Panic_msg 用户文含尾换行/二进制时 C 端
   补换行口径：interp 恒补 `\n`（文内已有
   换行则双换行），B-lite 复刻此形是否照单。

## 证据

- 源码现读：lib/interp.ml:21、1007、1044-1046、
  1242、15254、15521-15533、15608、21052、
  21101、22325、31757-31761、36238-36299、
  41615、42528、42970-42973；lib/emit_c.ml:
  4189-4192、29292、36782、50338-50345；
  lib/emit_asm.ml:1231-1254；bin/main.ml:
  440-445；test/test_sci.ml:84、135763-135775。
  码计数为 grep 字面现读（interp 13 码、emit_c
  11 码 72 处）。
- 文档：DESIGN 残项19:125-149、184；RESULT
  残项20:93-94 与语料节；DESIGN 残项18 分类表
  #6/#7（2123de8233、d49c0efa46）。
- 本稿只新增本文档；lib/test 零改动。未推送、
  未发 relay、未更新水位；挂起树与 held 项
  未碰。
