# RESULT ruili-c inventory71 2026-12-20

派单 muse relay 72303 裁序续行：同类 interp 镜像按调用面
序逐名补（calloc/strchr/strncmp/getenv/atoi/strtod/time/
getcwd 已完 inventory63-70），本段只做下一名 chdir，
其后 readlink/getlogin；合入 ruili-c 等 resweep99 放行后
一起，不单独合。隔离施工：主树 `~/workspace/ocaml-sci`
ruili-c 头 ee5ca90 + 未跟踪 RESULT-resweep99 全程未触碰；
本段在独立 worktree `~/workspace/ocaml-sci-inventory71`、
分支 `ruili-c-inventory71`、基线 inventory70 `df799fc`
（已推 layola13/ocaml-sci 并回读，全量 992/0）上施工，
未自行推送、未合入 ruili-c，待主会话核隔离后推送回读。
仓 AGENTS.md 已读，C deferred 与派工冲突按派工走。
OCaml 5.3.0/dune 3.25.0（source
~/workspace/tools/ocaml/env.sh），TMPDIR 指 worktree 内
`.tmp71/`，单次测试上限 10 分钟（全量约 6.8 分钟），
未连 25027，未碰 SAB。

## 口径核查（先核后定）

- chdir 在 emit_c libc_externs 直连名内、C 侧真 glibc；
  解释器此前 unknown extern 响亮拒（loud 安全侧分叉）。
- glibc 2.39 独立 C 探针实测形：成功返回 0、errno 不动
  （预置 42 复核），绝对/相对/`.`/`..`/尾斜杠均可，
  真实进程 cwd 被移动（getcwd 观察）；失败返回 -1 并
  置 errno——不存在路径与空串 ENOENT（2）、普通文件
  ENOTDIR（20）、超 PATH_MAX ENAMETOOLONG（36）、
  无 x 权限目录下 EACCES（13，手工探针）——且 cwd
  不变。
- NULL 与野指针 glibc 返回 -1/EFAULT（14，内核校验
  拷贝，不段错误，实测）。
- 顺带实测 emit_c 洞：chdir 是 POSIX 名、无 ISO C
  原型，preamble 头文件均不声明它，声明 chdir() 的
  程序生成 C 是隐式声明（cc 警告实测）；env helper
  块内自有同形声明，但只在声明 sa_env_* 名时才出现。

## 真实现：interp chdir 镜像 + emit_c 自声明

- lib/interp.ml getcwd 臂后新增 chdir 臂（+31 行）：
  路径经 file_cstr 取串，Unix.chdir 真实移动进程 cwd
  （同 sa_env_set_current_dir 的落点，任一端 chdir
  都被 getcwd 观察），成功返回 0、errno 不动；失败
  返回 -1，errno 经 unix_errno_code 映射（ENOENT/
  ENOTDIR/ENAMETOOLONG/EACCES/ELOOP 等），cwd 不变。
  非法输入沿 file_cstr 响亮口径：NULL 走 Runtime_error
  "chdir: null string"（实测 rc1），野块在 block_bytes
  陷阱，与 glibc EFAULT 为安全侧分叉。
- lib/emit_c.ml preamble 自声明组补 chdir（+15/-11
  行含注释更新，getcwd 同组，!_WIN32 守卫）：
  `extern int chdir(const char *);`，消隐式声明；
  windows 的 _chdir 形保登记，不扩新名。

## 测试（fail-before / pass-after）

- fail-before：关系形探针（存 cwd -> `/` -> 相对
  `tmp` -> `..` -> `.` -> 不存在/文件/空串三失败
  cwd 不变 -> 恢复 saved，errno 分段）解释器 rc1
  `error[Runtime]: unknown extern 'chdir'`，C 侧 rc0
  但 cc 警告 implicit-function-declaration 实测。
- 新增双端钉例（test/test_sci.ml +149 行，同一源码
  run_case emit_c + expect_run interp，期望逐字同
  一行 `root=3 tmp=2 up=2 dot=1 bad=1 file=1 empty=1
  unchanged=1 restore=2 e=42,42,42,2,20,2`；cwd 串
  本身是环境形，钉例用关系形：存/恢复自洽、移动后
  getcwd 观察、失败后 cwd 不变，钉例结束 cwd 已
  恢复，不污染 suite 后续）。
- pass-after：探针双端 rc0 逐字一致（diff 空）；
  生成 C 以 `-Werror=implicit-function-declaration`
  编译通过、隐式声明警告归零；边角手工：NULL
  解释器响亮陷阱 rc1，EACCES glibc 探针 -1/13。
  全量 suite 本段现跑 **993 passed; 1 failed;
  0 skipped**（992 + 新钉例 2 - 1 失败），唯一失败名
  `asm e2e pty` 既往 flaky 族，`emit_c chdir`/
  `interp chdir` 双 ok。

## 残差与同类剩余

残差 19 逐项不变（chdir 不在残差表内，属 loud
分叉逐名补齐）。同类剩余按 muse 裁序：readlink、
getlogin（libc 直连名解释器仍 unknown extern 响亮
拒），下一名 readlink。本段未扩面。

## 提交链与产物

- checkpoint `8f4b7d1`（interp chdir + emit_c 自
  声明 + 双端钉例，unproven）-> 本 RESULT。
- 改动文件：lib/interp.ml（+31）、lib/emit_c.ml
  （+15/-11）、test/test_sci.ml（+149）、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp71/`（staging，
  不入仓，收尾已删）；suite 残留文件已删未提交，
  工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory71` 并
回读；合入 ruili-c 等 resweep99 放行后一起
（72303 裁定）。
