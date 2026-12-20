# RESULT ruili-c inventory72 2026-12-20

派单 muse relay 72303 裁序续行：同类 interp 镜像按调用面
序逐名补（calloc/strchr/strncmp/getenv/atoi/strtod/time/
getcwd/chdir 已完 inventory63-71），本段只做下一名
readlink，其后 getlogin；合入 ruili-c 等 resweep99 放行
后一起，不单独合。隔离施工：主树 `~/workspace/ocaml-sci`
ruili-c 头 ee5ca90 + 未跟踪 RESULT-resweep99 全程未触碰；
本段在独立 worktree `~/workspace/ocaml-sci-inventory72`、
分支 `ruili-c-inventory72`、基线 inventory71 `bbe33b7`
（已推 layola13/ocaml-sci 并回读，全量 993/1 pty flaky）
上施工，未自行推送、未合入 ruili-c，待主会话核隔离后
推送回读。仓 AGENTS.md 已读，C deferred 与派工冲突按
派工走。OCaml 5.3.0/dune 3.25.0（source
~/workspace/tools/ocaml/env.sh），TMPDIR 指 worktree 内
`.tmp72/`，单次测试上限 10 分钟（全量约 6.7 分钟），
未连 25027，未碰 SAB。

## 口径核查（先核后定）

- readlink 在 emit_c libc_externs 直连名内、C 侧真
  glibc；解释器此前 unknown extern 响亮拒（loud 安全
  侧分叉）。
- glibc 2.39 独立 C 探针实测形，核查序：内核 bufsiz
  是 int，size 先截断 int32，非正（0/负/2^31/2^32）
  在看路径之前就 -1/EINVAL（22）、buf 不动；2^32+1
  绕回 cap 1、2^32+14 绕回 cap 14。其后路径解析：
  普通文件与目录 -1/EINVAL（22）、不存在与空串
  -1/ENOENT（2）、超 PATH_MAX -1/ENAMETOOLONG
  （36），失败 buf 均不动。成功写 min(目标长, cap)
  字节、不加 NUL（写后一字节守卫不动，内点指针
  亦可），返回写字节数、errno 不动（预置 42 复
  核）；悬空链照常读。
- NULL 路径与 NULL buf（size>0）glibc -1/EFAULT
  （14，内核校验拷贝，不段错误，实测）；NULL buf
  且 size 0 先走 EINVAL。
- 顺带实测 emit_c 洞：readlink 是 POSIX 名、无 ISO C
  原型，preamble 头文件均不声明它，声明 readlink()
  的程序生成 C 是隐式声明（cc 警告实测）；env
  helper 块内自有同形声明，但只在声明 sa_env_* 名
  时才出现。

## 真实现：interp readlink 镜像 + emit_c 自声明

- lib/interp.ml chdir 臂后新增 readlink 臂（+61 行）：
  size 先截 int32，非正直接 -1/EINVAL 不看路径；
  路径经 file_cstr 取串，Unix.readlink 解析，失败
  -1 且 errno 经 unix_errno_code 映射（EINVAL/
  ENOENT/ENAMETOOLONG/EACCES/ELOOP 等），buf 不
  动；成功写 min(目标长, cap) 字节不加 NUL、返回
  字节数、errno 不动，内点指针走 check_bounds +
  clear_overlay_range 同 getcwd 落点。buf 在路径解
  析成功后才 decode，失败路径不触 buf，同 glibc。
  非法输入沿响亮口径：NULL 路径 file_cstr
  Runtime_error（实测 rc1），NULL buf Runtime_error
  （实测 rc1），野块在 block_bytes 陷阱，与 glibc
  EFAULT 为安全侧分叉。
- lib/emit_c.ml preamble 自声明组补 readlink
  （+24/-10 行含注释更新，getcwd/chdir 同组，
  !_WIN32 守卫）：`extern long readlink(const char *,
  char *, size_t);`，消隐式声明；windows 无
  readlink 保登记，不扩新名。

## 测试（fail-before / pass-after）

- fail-before：关系形探针（/bin 全读/精确长/截断/
  size1/size0/绕负/绕回 cap1/文件/目录/不存在/空
  串/内点，errno 分段）解释器 rc1
  `error[Runtime]: unknown extern 'readlink'`，C 侧
  rc0 但 cc 警告 implicit-function-declaration 实测。
- 新增双端钉例（test/test_sci.ml +210 行，同一源码
  run_case emit_c + expect_run interp，期望逐字同
  一行 `full=2 exact=3 trunc=3 size1=2 size0=2 neg=1
  wrap=2 file=2 dir=1 missing=1 empty=1 inner=3
  e=42,42,22,22,42,22,22,2,2,42`；目标串本身是环
  境形，钉例用关系形：全读长 n、精确长守卫、截断
  前缀、失败 buf 不动）。
- pass-after：探针双端 rc0 逐字一致（diff 空）；
  生成 C 以 `-Werror=implicit-function-declaration`
  编译通过、隐式声明警告归零；边角手工：自建链
  /tmp/rl72-link 目标 some/target-72 双端同
  `r=14 e=42 b=115,47,50`，不存在+size0 双端同
  -1/EINVAL（核查序），NULL 路径/NULL buf 解释器
  响亮陷阱 rc1。全量 suite 本段现跑 **996 passed;
  0 failed; 0 skipped**（993 + 新钉例 2 + pty
  flaky 本次过），`emit_c readlink`/`interp
  readlink` 双 ok。

## 残差与同类剩余

残差 19 逐项不变（readlink 不在残差表内，属 loud
分叉逐名补齐）。同类剩余按 muse 裁序：getlogin
（libc 直连名解释器仍 unknown extern 响亮拒），下
一名 getlogin。本段未扩面。

## 提交链与产物

- checkpoint `bf21230`（interp readlink + emit_c 自
  声明 + 双端钉例，unproven）-> 本 RESULT。
- 改动文件：lib/interp.ml（+61）、lib/emit_c.ml
  （+24/-10）、test/test_sci.ml（+210）、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp72/`（staging，
  不入仓，收尾已删）；suite 残留文件已删未提交，
  工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory72` 并
回读；合入 ruili-c 等 resweep99 放行后一起
（72303 裁定）。
