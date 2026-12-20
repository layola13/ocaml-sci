# RESULT ruili-c inventory70 2026-12-20

派单 muse relay 72303 裁序续行：同类 interp 镜像按调用面
序逐名补（calloc/strchr/strncmp/getenv/atoi/strtod/time
已完 inventory63/64/65/66/67/68/69），本段只做下一名
getcwd，其后 chdir/readlink/getlogin；合入 ruili-c 等
resweep99 放行后一起，不单独合。隔离施工：主树
`~/workspace/ocaml-sci` ruili-c 头 ee5ca90 + 未跟踪
RESULT-resweep99 全程未触碰；本段在独立 worktree
`~/workspace/ocaml-sci-inventory70`、分支
`ruili-c-inventory70`、基线 inventory69 `cf6a8b0`
（已推 layola13/ocaml-sci 并回读，全量 990/0）上
施工，未自行推送、未合入 ruili-c，待主会话核隔离后
推送回读。仓 AGENTS.md 已读，C deferred 与派工冲突按
派工走。OCaml 5.3.0/dune 3.25.0（source
~/workspace/tools/ocaml/env.sh），TMPDIR 指 worktree 内
`.tmp70/`，单次测试上限 10 分钟（全量约 6.7 分钟，
首跑运行时重启中断后重跑全绿），未连 25027，
未碰 SAB。

## 口径核查（先核后定）

- getcwd 在 emit_c libc_externs 直连名内、C 侧真
  glibc；解释器此前 unknown extern 响亮拒（loud
  安全侧分叉）。
- glibc 2.39 独立 C 探针实测形，核查顺序：非空 buf
  size 0 先失败 NULL/EINVAL（22）；cwd 已删失败
  NULL/ENOENT（2）、buf 不动；size <= strlen(cwd)
  （size_t 无符号比较，负 i64 是巨大界）失败
  NULL/ERANGE（34）、buf 不动；其后才写入 cwd+NUL，
  NUL 后字节不动，返回 buf 本身（含内点指针），
  成功 errno 不动（预置 42 复核）。
- NULL buf 是 glibc malloc 扩展：size 0 按需分配、
  正 size 分配该量（过小同 ERANGE、不可分配
  NULL/ENOMEM 12，实测 size 2^62），调用方 free。
- 野 buf glibc 返回 NULL/EFAULT（14，内核校验拷贝，
  不段错误，实测）；size 0/过小/已删 cwd 的核查都
  在 EFAULT 之前（实测序）。
- 顺带实测 emit_c 洞：getcwd 是 POSIX 名、无 ISO C
  原型，preamble 头文件均不声明它，声明 getcwd()
  的程序生成 C 是隐式声明，返回指针被截断为 int，
  实测段错误 rc139；env helper 块内自有同形声明，
  但只在声明 sa_env_* 名时才出现。

## 真实现：interp getcwd 镜像 + emit_c 自声明

- lib/interp.ml time 臂后新增 getcwd 臂（+83 行）：
  按实测核查序 EINVAL -> Unix.getcwd 失败映射
  errno（unix_errno_code，如已删 cwd ENOENT）->
  ERANGE（无符号 size 比较）-> 写入。非空 buf 经
  check_bounds 写 cwd+NUL 并清 overlay 区间，返回
  传入的 buf 值本身，errno 不动；NULL buf 返回
  新鲜 NUL 结尾块（free 可释），size 过 1 GiB
  块上限走 ENOMEM 形，块本身按 cwd 尺寸分配
  （后续 store 靠 slack 增长）。cwd 读真实进程
  cwd（同 sa_env_current_dir），任一端 chdir 都
  可见。非法输入沿 strtod/time 响亮口径：非空非
  指针 buf 走 Runtime_error "getcwd expects a
  pointer or null"，野块/负偏移在 check_bounds
  陷阱（Panic 105/101），与 glibc EFAULT 为
  安全侧分叉。
- lib/emit_c.ml preamble 自声明组补 getcwd（+18/-5
  行，fileno/getline 同组，!_WIN32 守卫）：
  `extern char *getcwd(char *, size_t);`，消隐式
  声明；windows 的 _getcwd 形保登记，不扩新名。

## 测试（fail-before / pass-after）

- fail-before：关系形探针（成功/恰够/过小/size0/
  NULL 三形/NULL 巨大/内点+守卫/errno 分段）解释器
  rc1 `error[Runtime]: unknown extern 'getcwd'`，
  C 侧因隐式声明截断指针段错误 rc139（cc 警告
  implicit-function-declaration 实测）。
- 新增双端钉例（test/test_sci.ml +195 行，同一源码
  run_case emit_c + expect_run interp，期望逐字同
  一行 `ok=3 exact=3 short=2 size0=2 null0=3
  nullexact=2 nullshort=2 nullhuge=1 inner=3
  e=42,42,34,22,42,42,34,12,42`；cwd 串本身是
  环境形，钉例用关系形：首字节 '/'、strlen 与
  strncmp 双端自洽、守卫字节不变）。
- pass-after：探针双端 rc0 逐字一致（diff 空）；
  生成 C 以 `-Werror=implicit-function-declaration`
  编译通过、隐式声明警告归零；边角手工双端：
  size -1 成功（ret=buf、len>0 双端一致）、已删
  cwd 双端同 `del_null=1 e=2 b0=88`（buf 不动，
  不入钉例，suite cwd 不可删）；非法形解释器响亮
  陷阱（非指针 Runtime_error rc1、负偏移
  Panic 101）。全量 suite 本段现跑 **992 passed;
  0 failed; 0 skipped**（990 + 新钉例 2），
  `emit_c getcwd`/`interp getcwd` 双 ok。

## 残差与同类剩余

残差 19 逐项不变（getcwd 不在残差表内，属 loud
分叉逐名补齐）。同类剩余按 muse 裁序：chdir、
readlink、getlogin（libc 直连名解释器仍 unknown
extern 响亮拒），下一名 chdir。本段未扩面。

## 提交链与产物

- checkpoint `4b36b36`（interp getcwd + emit_c 自
  声明 + 双端钉例，unproven）-> 本 RESULT。
- 改动文件：lib/interp.ml（+83）、lib/emit_c.ml
  （+18/-5）、test/test_sci.ml（+195）、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp70/`（staging，
  不入仓，收尾已删）；suite 残留文件已删未提交，
  工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory70` 并
回读；合入 ruili-c 等 resweep99 放行后一起
（72303 裁定）。
