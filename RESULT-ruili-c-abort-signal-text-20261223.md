# RESULT ruili-c abort 信号文本与 mismatch abort1 收口设计段（2026-12-23）

muse relay 83211 派单独立设计段。工作区
~/workspace/ocaml-sci-abort-design、分支
ruili-c-abort-design、基线
ba43ffe7bdfa81443cfc59f6bb46edc07afc0b9d
（panic 残差设计头，开工现读核对 HEAD/分支
一致、工作树干净，已读 AGENTS.md）。纯静态
设计：不改 lib/ 与 test/、不构建、不跑
suite、不运行探针或树内脚本、不推送、不发
relay、不改水位；挂起树与残项11/
inventory166/169/resweep99/ococ hello
未碰。

PQ 裁定登记（83211 原文）：PQ1-PQ10 全按
荐登记，ASM rc 错位优先 B0——本段为其后派
的 abort 设计段（PQ8 后继），不抢 B0 序、
不重开 P3 两向对齐拒绝。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | ba43ffe | panic 残差设计头（含 writev/residual24 design 链） |
| 1 | 677abe6 | DESIGN abort 信号文本与 abort1 收口（muse 83211） |
| 2 | f01a93f | PROBE-SPEC abort 信号文本（muse 83211） |
| 3 | 本 RESULT 提交 | 读数与 AQ 摘要（muse 83211） |

## 文件

| 文件 | 行数 | md5 |
|---|---|---|
| DESIGN-ruili-c-abort-signal-text-20261223.md | 323 | b90064dabaab706983751057bc80fce1 |
| PROBE-SPEC-ruili-c-abort-signal-text-20261223.md | 103 | dbb1575a638e9c5b46de160d172cffd4 |
| RESULT-ruili-c-abort-signal-text-20261223.md | 本文件（行数/md5 以完工汇报现读为准） | — |

lib/test 零改声明：本段三提交只新增上述三份
根目录文档，lib/ 与 test/ 任何文件零改动
（git diff 基线..HEAD --stat 只含三文档，
完工汇报附核）。未构建、未跑 suite、未运行
探针声明：全段只读文档与源码文本
（grep/读行），无构建/测试/探针执行。

## 设计结论摘要

- 两名三端六格：libc abort() interp
  exited134+PANIC 整行 / emit_c SIGABRT
  -6 无文（libc_externs 直连）/ ASM 疑似
  响亮 stub exit99 无文（静态推断未实测，
  本稿新登记，panic 设计 C21「ASM 待核」
  的静态核结果）；sa_std_process_abort
  interp/C 双端 exited134+文已统一 / ASM
  SIGABRT 无文、兜底 exit131。
- mismatch abort1 = d49c0efa46 abort_src
  （语料478 mismatch9 之一，残项20/22/23
  不变、静默错值0）：stdout 双端同
  "before\n"，分叉只在 wait 形 134/-6
  与 stderr 文有/无。pin 只锁 shell 码
  故 suite 绿而 sweep 记 mismatch。
- 推荐路线 AB0->AB1->AB2：AB0 登记等价
  类 + sweep known-fork 归一 + pin 锁现形
  （零 lib 改，mismatch 9->8 解释例，可与
  B0 并行）；AB1 emit_c 调用点改走内部
  helper 先写 PANIC 整行再真 abort()
  （文齐、信号/缓冲丢弃/atexit 形全保）；
  AB2 ASM 两名 kill 前写整行、libc 名去
  stub99（依赖 P-B1/B2 helper，排其后或
  并入 B2）。全对齐 exit134 与 interp
  发信号两向拒绝（残项19 P3/PQ8）。
- 邻面登记不收口：fortify/glibc 内部
  abort 文、用户 panic(134) 文 "panic"、
  kill 自发 SIGABRT、signal() 无 handler
  面、fork 子 wait 形。
- 探针规格：A 组 libc 八形、B 组 sa_std
  四形、C 组邻面回归八形、D 组 sweep
  归一四形，每形触发构造、目标 wait 形/
  stdout/stderr 逐字节口径、fail-before
  静态预期、段映射（AB0/AB1/AB2）。

## AQ 清单摘要（详见 DESIGN，编号 AQ1-AQ8）

- AQ1 范围：AB0+AB1+AB2 全收（荐）/ 只 AB0。
- AQ2 AB1 文形：整行后真 abort（荐）/ 裸形登记。
- AQ3 强符号 abort 覆盖：改名不再覆盖登记（荐）。
- AQ4 ASM 兜底 131->134（荐改）。
- AQ5 fork 子 wait 形纳入等价类（荐）。
- AQ6 AB0 独立先落（荐）/ 随 PQ10 段。
- AQ7 AB2 并入 P-B2（荐）/ 独立段。
- AQ8 ASM libc stub99 按缺陷随 AB2 修（荐）。

待 watch 核推回读并汇报 muse；本段未推送。
