# RESULT ruili-c inventory69 2026-12-20

派单 muse relay 72303 裁序续行：同类 interp 镜像按调用面
序逐名补（calloc/strchr/strncmp/getenv/atoi/strtod 已完
inventory63/64/65/66/67/68），本段只做下一名 time，其后
getcwd/chdir/readlink/getlogin；合入 ruili-c 等
resweep99 放行后一起，不单独合。隔离施工：主树
`~/workspace/ocaml-sci` ruili-c 头 ee5ca90 + 未跟踪
RESULT-resweep99 全程未触碰；本段在独立 worktree
`~/workspace/ocaml-sci-inventory69`、分支
`ruili-c-inventory69`、基线 inventory68 `a067ab5`
（已推 layola13/ocaml-sci 并回读，全量 987/1 tls
flaky）上施工，未自行推送、未合入 ruili-c，待主会话
核隔离后推送回读。仓 AGENTS.md 已读，C deferred 与
派工冲突按派工走。OCaml 5.3.0/dune 3.25.0（source
~/workspace/tools/ocaml/env.sh），TMPDIR 指 worktree 内
`.tmp69/`，单次测试上限 10 分钟（全量约 6.7 分钟），
未连 25027，未碰 SAB。

## 口径核查（先核后定）

- time 在 emit_c libc_externs 直连名内、C 侧真 glibc；
  解释器此前 unknown extern 响亮拒（loud 安全侧分叉）。
- glibc 2.39 独立 C 探针实测形：返回当前日历时间整秒
  （epoch 秒，time_t 8 字节）；非空 tloc（含内点指针）
  写入与返回值相同的值、邻字节不动；NULL tloc 只
  返回；连续调用非递减；成功 errno 不动（预置 42
  三段复核）。野 tloc 段错误（rc 139，实测）。
- 墙钟值不可字面钉，双端钉例用关系形：返回值落在
  2025–2100 窗内、存值与返回值相等、相邻调用差在
  [0,60]、守卫字节不变、errno 42 不动。
- 顺带实测 emit_c 洞：time 是 libc 直连名里唯一原型
  不在 preamble 头文件（stdlib/string/stdio）内的名字，
  声明 time() 的程序生成 C 是隐式声明（cc 警告
  implicit-function-declaration，严格 cc 可拒）；
  atoi/strtod/getenv 在 stdlib.h、strchr/strncmp 在
  string.h，均无此洞。

## 真实现：interp time 镜像 + emit_c time.h

- lib/interp.ml strtod 臂后新增 time 臂（+25 行）：
  读真实墙钟 floor 到整秒（同 sa_time_unix_s 口径），
  非空 tloc 经 mem_store I64 写入同值，NULL 只返回，
  errno 不动。非法输入沿 strtod 响亮口径：非空非
  指针 tloc 走 Runtime_error "time expects a pointer
  or null"，野块/负偏移在 mem_store 陷阱（block_bytes
  Panic 105 / bounds 101）。
- lib/emit_c.ml preamble 补 `#include <time.h>`（+5 行，
  stdio.h 后，ISO C 头，windows 亦有），消隐式声明；
  不扩新名、不改其他发码。

## 测试（fail-before / pass-after）

- fail-before：关系形探针（存值/NULL/内点+守卫/errno
  42 三段）解释器 rc1
  `error[Runtime]: unknown extern 'time'`，C 侧 rc0
  输出 `range=2 store_eq=2 mono=2 mono2=2 guard=2
  e=42,42,42`，与独立 glibc C 探针同形（其 range/
  store_eq/mono/guard 均为 1 的单项形）。
- 新增双端钉例（test/test_sci.ml +98 行，同一源码
  run_case emit_c + expect_run interp，期望逐字同
  C 侧一行）。
- pass-after：探针双端 rc0 逐字一致（diff 空）；生成
  C 以 `-Werror=implicit-function-declaration` 编译
  通过、隐式声明警告归零；边角 2 例（非指针 tloc
  Runtime_error rc1、负偏移 tloc Panic 101）响亮
  陷阱如口径。全量 suite 本段现跑 **990 passed;
  0 failed; 0 skipped**（988 + 新钉例 2，inventory68
  的 tls flaky 本次过），`emit_c time`/`interp time`
  双 ok。

## 残差与同类剩余

残差 19 逐项不变（time 不在残差表内，属 loud 分叉
逐名补齐）。同类剩余按 muse 裁序：getcwd、chdir、
readlink、getlogin（libc 直连名解释器仍 unknown
extern 响亮拒），下一名 getcwd。本段未扩面。

## 提交链与产物

- checkpoint `a0af8ba`（interp time + emit_c time.h +
  双端钉例，unproven）-> 本 RESULT。
- 改动文件：lib/interp.ml（+25）、lib/emit_c.ml（+5）、
  test/test_sci.ml（+98）、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp69/`（staging，
  不入仓，收尾已删）；suite 残留文件已删未提交，
  工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory69` 并回读；
合入 ruili-c 等 resweep99 放行后一起（72303 裁定）。
