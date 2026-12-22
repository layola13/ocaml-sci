# PROBE-SPEC ruili-c abort 信号文本与 mismatch abort1 收口（2026-12-23）

muse relay 83211 派单独立设计段探针规格。
基线 ba43ffe7bdfa81443cfc59f6bb46edc07afc0b9d、
分支 ruili-c-abort-design。只写规格不运行：
本稿未运行任何探针、未构建、未跑 suite；
fail-before 为静态预期（依据 DESIGN
ruili-c-abort-signal-text-20261223 现状
盘点与既有 RESULT 实测登记），实施段
逐形先实测锁现形再改。lib/test 零改动。

## 判定口径（三端通用）

- 每形记四元组：wait 形（exited N /
  signaled S，不只 shell 码 128+S）、
  stdout 逐字节、stderr 逐字节、续行
  与否（abort 后 print 不得出现）。
- 目标等价类（AB0 登记）：exited134 +
  `PANIC: code=134 abort\n` =
  signaled6 + 同文（AB1/AB2 后）；
  AB0 前 signaled6 + 空文为 known-fork
  现形。stdout 须逐字节等（缓冲形 C4
  除外，登记分叉明示）。
- 构造以既有 pin 源形为准：abort_src
  （test/test_sci.ml:25803-25815）、
  core_proc_abort（:99503-99510）；
  新形只换触发行/前置行，不发明语法。
- 单次测试上限 10 分钟；信号形探针须
  子进程隔离跑（宿主不被 SIGABRT 波及），
  core dump 关闭或限额防盘耗（实施段
  环境口径随 RESULT 登记）。

## A 组 libc `abort()` 形

| 号 | 触发构造 | 目标（AB 段后） | fail-before 预期现形 |
|---|---|---|---|
| A1 | abort_src 原形（print before -> abort -> print after） | interp exited134/文整行；C signaled6/文整行；stdout `before\n` 三端等、无 after | C signaled6 空文（文先红）；interp 已等；语料 d49c0efa46 同形 |
| A2 | 无前置 print 直接 abort | 同 A1 去 stdout | 同 A1 |
| A3 | A1 的 ASM 端（build-asm + as/ld） | signaled6 + 文整行、stdout `before\n` | 静态推断 exited99 空文（stub 形，未实测，AB0 先实测锁） |
| A4 | 缓冲形：printf 无换行未 flush -> abort | C signaled6、缓冲 stdout 丢弃（保 glibc 形）；interp 登记分叉（无缓冲对应面，stdout 形实施段实测锁） | C 丢弃形现已成立，AB1 后须不变（防误 fflush） |
| A5 | fork 子 abort、父 waitpid 取 status | 子 signaled6（C/ASM）/ exited134（interp）等价类（AQ5）；父续行 rc0 | interp 子 exited134、status 形分叉登记 |
| A6 | 强符号 abort 定义（runtime 自带 abort 返 42 形）+ 调用 | AQ3 裁定形：荐登记不再覆盖（仍信号死+文）/ 保覆盖则 rc42 | 现直连名可覆盖（静态推断，未实测） |
| A7 | abort 后 unreachable 代码含 div0/panic 形 | 只出 abort 文一行，无第二文 | 现 C 空文；防 helper 续行 |
| A8 | stderr 重定向 /dev/full 或关闭后 abort | 仍 signaled6（文写失败不改死法） | 现 signaled6；AB1 fprintf 失败形锁 |

## B 组 `sa_std_process_abort()` 形

| 号 | 触发构造 | 目标 | fail-before |
|---|---|---|---|
| B1 | core_proc_abort 原形三端 | interp/C exited134+文（已等）；ASM signaled6+文 | ASM signaled6 空文（文先红） |
| B2 | print before -> sa_std abort | stdout `before\n` 三端等 + B1 形 | ASM 文缺 |
| B3 | SIGABRT 阻塞/忽略后 sa_std abort（构造以 signal 面可达性为准，不可达则登记不可构造） | AQ4：兜底 exited134+文（荐） | ASM 兜底 exit131 空文（静态读码，未实测） |
| B4 | 返回值使用形（r = call 后用 r） | 不续行、无值面 | 三端现均不续行，防 helper 改可达性 |

## C 组邻面回归形（不收口、锁不变）

| 号 | 触发构造 | 期望 | 注 |
|---|---|---|---|
| C1 | 用户 panic(134) | exited134 + `PANIC: code=134 panic\n`（文 "panic" 非 "abort"） | 防 AB1 路由误伤用户形 |
| C2 | panic_msg(134,"abort",5) | exited134 + 同 abort 整行（用户文恰同） | 形同源异，登记 |
| C3 | cap 守卫形（fgets 长行，残项23 pin 形） | 响亮拒 rc1 + 守卫文，无 SIGABRT | fortify abort 已截形回归 |
| C4 | kill(getpid(),6) | 真信号死形（interp 宿主子进程 signaled6、无 PANIC 文） | 与 abort 臂 Panic 形区分锁 |
| C5 | signal(6, handler 形) 后 abort | handler 不可达登记形：仍 A1 形 | signal 仅返入参（interp/ASM 现读） |
| C6 | 未知 extern 调用 | interp rc1 文 / C 响亮形 / ASM exit99 | AB2 后 abort 名须与此形可分（A3 对照） |
| C7 | 既有 pin：abort、core_proc_abort、r22 P1b 6 名 | 原期望不变（shell 码/stdout） | 任一红即停段 |
| C8 | 无 abort 程序（return 0）体积形 | ASM/C 产物不含 abort helper/整行串（条件发射锁，emit-text pin） | helper 无条件发射时红 |

## D 组 sweep 归一形

| 号 | 构造 | 期望 | 注 |
|---|---|---|---|
| D1 | 语料478 复扫（r18/r20/r22/r23 口径）+ AB0 归一 | mismatch 9->8，abort d49c0efa46 转 known-fork 解释例；cap5/DIR3 不变；静默错值 0 | AB0 段读数门 |
| D2 | D1 + stderr 附带计数 | AB0 前 abort 文差 1 登记；AB1 后文差消、wait 形归一不变 | 与残项22 计数 19 对照 |
| D3 | 人造新 abort 变体例入语料形（sa_std 名例） | 双端等、mismatch 不增 | 防归一过宽吞真分叉 |
| D4 | 人造 exited134 无文例（exit(134) 形） | 不得归一为 abort 等价类（文缺须显形） | 归一条件须含文或明示 AQ 裁 |

## 段与探针映射

- 段 AB0（登记+归一+锁现形）：A1/A3/B1
  现形实测锁（A3 stub99 确认或推翻推断）、
  D1/D3/D4 归一口径、 C6/C7 回归。
- 段 AB1（emit_c 补文保信号）：A1/A2
  stderr 先红后绿，A4/A5/A6/A7/A8 锁
  信号语义不变，C1/C2/C7 防误伤，D2
  文差消。
- 段 AB2（ASM 补文保信号，排 P-B2 后或
  并入，AQ7）：A3/B1/B2 ASM 文先红后
  绿，B3 随 AQ4，C8 体积锁。
- 登记不锁目标：A5 fork status 细节
  （AQ5）、A6 强覆盖（AQ3）、B3 兜底
  （AQ4）、C4/C5 邻面形。

## 证据与纪律

- 构造/签名依据：test/test_sci.ml:
  25803-25815、99503-99510；源码行号见
  DESIGN 证据节；语料形 d49c0efa46 见
  残项18 分类表 #7 与 RESULT 残项23
  语料节。
- 本稿只新增本文档；未运行探针、未构建、
  未跑 suite，fail-before 全为静态预期，
  A3/A6/B3 标未实测。lib/test 零改动，
  未推送、未发 relay、未改水位。
