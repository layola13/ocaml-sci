# RESULT ruili-c panic 残差三类收口设计段（2026-12-23）

muse relay 83159 派单独立设计段。工作区
~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
4548f4014c132f64beeef7919c20cd56570e4713
（开工现读核对 HEAD/分支一致、工作树干净，
已读 AGENTS.md）。纯静态设计：不改 lib/ 与
test/、不构建、不跑 suite、不运行探针或树内
脚本、不推送、不发 relay、不改水位；挂起的
residual24/residual25 树与残项11/166/169/
resweep99/hello 未碰。

WQ1-WQ7 裁定登记（83159 原文）：WQ1-WQ7 全按
荐，乙真实现终局、甲续响亮现行补 loud pin
设计，四名共建 iov walk 排残项24 后——本段
为其后派的 panic 残差设计段，不动 iov walk
与残项24 序。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 4548f40 | writev/sendmsg 设计头（含残项24 design a19e6c0 链） |
| 1 | 7910b32 | DESIGN panic 残差三类收口（muse 83159） |
| 2 | ef43282 | PROBE-SPEC panic 残差三类收口（muse 83159） |
| 3 | 本 RESULT 提交 | 读数与 PQ 摘要（muse 83159） |

## 文件

| 文件 | 行数 | md5 |
|---|---|---|
| DESIGN-ruili-c-panic-residual-closure-20261223.md | 388 | 53e579b6482ee8f21b73e5114deb3783 |
| PROBE-SPEC-ruili-c-panic-residual-closure-20261223.md | 136 | 348227565dfcf5fbbc9e7a54324e61bc |
| RESULT-ruili-c-panic-residual-closure-20261223.md | 本文件（行数/md5 以完工汇报现读为准） | — |

lib/test 零改声明：本段三提交只新增上述三份
根目录文档，lib/ 与 test/ 任何文件零改动
（git diff 基线..HEAD --stat 只含三文档，
完工汇报附核）。

## 设计结论摘要

- 101 细节：推荐登记等价类（interp 细节后缀
  为可选诊断后缀，emit_c/ASM 规范文，pin/
  sweep 按前缀+可选后缀归一），保 82713
  「101细节保interp形」；细节透传 helper 造
  第三种文形不推荐，interp 降级逐字等列 PQ1。
  现读：interp 细节文 4 处（check_bounds +
  pipe/waitpid/socketpair 宽 8/4/8）；emit_c
  101 模板点 35 处分组 checked3/derived1/
  data-cap25/内部OOM6，仅 checked 3 处有
  off/width、无一有 block 号。
- 第二文本：推荐定点传文，emit_c 新增内部
  sa_panic_msg 只改第二文 14 点（107x1/
  1215x1/1216x1/1402x11）逐字等，码表不动；
  子码扩表破 rc 拒绝。附带审计：借码文 4 点
  （1402 null/OOMx3、yaml throw 借 100x1）
  现文误导，列 PQ3。
- ASM 无文本：推荐分段全补 B0 修 rc ->
  B1 动态文（Panic/Panic_msg/assert_eq
  helper，十进制转换+write 循环）-> B2 内部
  固定码 rodata 整行（unicode 拆 form/UTF-8
  两入口、growvec 逐标签第二文）。新发现：
  ASM growvec 1215/1216 现 rc191/192（目标
  255/128）、checked 算术 9001 现 rc169
  （目标 239），不只是无文，rc 须先修；
  Panic_msg 负/超长 len 三端形分叉列 PQ6；
  null/OOB SIGSEGV、abort 信号形、Try 形
  登记另议（PQ7-PQ9）。
- 探针规格：A 组 101 九形、B 组第二文本
  十二形、C 组 ASM 二十三形、D 组边界回归
  八形，每形触发构造、目标 rc/stdout/stderr
  逐字节口径、fail-before 预期分叉形、段
  映射（P-A/P-B0/P-B1/P-B2/P-C）。

## PQ 清单摘要（详见 DESIGN，编号 PQ1-PQ10）

- PQ1 101：登记等价类（荐）/ interp 降级。
- PQ2 第二文本：定点传文 14 点（荐）/ 登记。
- PQ3 借码文 4 点：传真实文正名（荐）/ 登记。
- PQ4 ASM 补文：全补三段（荐）/ 只动态 / 登记。
- PQ5 ASM rc 修独立先行（荐是）。
- PQ6 Panic_msg 负/超长 len：对齐 interp
  空文形（荐）/ 现形登记。
- PQ7 ASM 守卫面（SIGSEGV/malloc 负/heap 帽）
  登记另议（荐）。
- PQ8 abort 信号形维持残项19 P3 登记（荐）。
- PQ9 Try_op 非 fallible 三端形登记另议（荐）。
- PQ10 sweep stderr 纳入时机：P-A/P-B 后
  纳入+known-fork 归一（荐）。

待 watch 核推回读并汇报 muse；本段未推送。
