# RESULT ruili-c inventory66 2026-12-20

派单 muse relay 72303 裁序续行：同类 interp 镜像按调用面
序逐名补（strchr/strncmp 已完 inventory64/65），本段只做
下一名 getenv，其后 atoi/strtod/time/getcwd/chdir/
readlink/getlogin；合入 ruili-c 等 resweep99 放行后一起，
不单独合。隔离施工：主树 `~/workspace/ocaml-sci` ruili-c
头 ee5ca90 + 未跟踪 RESULT-resweep99 全程未触碰（收尾
复核一致）；本段在独立 worktree
`~/workspace/ocaml-sci-inventory66`、分支
`ruili-c-inventory66`、基线 inventory65 `97f0f08`
（已推 layola13/ocaml-sci 并回读，全量 982/0）上施工，
未自行推送、未合入 ruili-c，待主会话核隔离后推送回读。
仓 AGENTS.md 已读，C deferred 与派工冲突按派工走。
OCaml 5.3.0/dune 3.25.0（source
~/workspace/tools/ocaml/env.sh），TMPDIR 指 worktree 内
`.tmp66/`，单次测试上限 10 分钟（全量约 6.7 分钟），
未连 25027，未碰 SAB。

## env 模型口径（先核后定）

- setenv/unsetenv 双端不可用（实测）：interp unknown
  extern rc1，emit_c 弱桩
  `sa: unimplemented extern setenv` rc1。故钉例不能
  程序内 setenv 后 getenv，改受控环境注入（见测试）。
  本段不扩 setenv/unsetenv 新名。
- 既有 env 模型双端同构：sa_env_set_var/remove_var
  是独立 override 表（interp `env_overrides`、emit_c
  `sa_cx_env_ov`），不写真实 environ。C 侧 glibc
  getenv 因此看不到 sa_env_set_var 的覆盖；interp
  getenv 须同源只读真实进程环境（`env_opt`），不查
  override 表，否则双端分叉。此口径双端钉入。

## 真实现：interp getenv 镜像

`getenv` 在 emit_c libc 直连名内、C 侧真 glibc；解释器
此前 unknown extern 响亮拒（loud 安全侧分叉）。真实现
（lib/interp.ml strncmp 臂后新增 getenv 臂，+51 行，
不扩新名、不改 emit_c）：

- glibc 形（本机 glibc 2.39 先实测）：命中返值字符串
  指针，未命中 NULL，空值变量返非 NULL 空串（首字节
  0），名字含 '=' 返 NULL，空名返 NULL，errno 不动，
  NULL 名 glibc 段错误 rc139。
- 返回每调用一份带 NUL 结尾的拷贝块：经其 store 不
  写回 environ（glibc 借用指针写穿不镜像，登记于
  代码注释）；指针同一性不钉。
- 非法输入沿 strchr/strncmp 既有响亮口径：NULL 名
  （VInt 0）走 Runtime_error "getenv expects a
  pointer"（探针实测 rc1），野块指针走 block_bytes
  Panic 105，负偏移 Panic 105。名字跑到块尾沿 slack
  模型（@const 无尾随 NUL）。

## 测试（fail-before / pass-after）

- 环境注入：测试进程内 `Unix.putenv` 注入
  SA_INV66_HIT=hello66、SA_INV66_EMPTY=（空），
  emit_c 子进程继承、interp 进程内读，双端同值；
  SA_INV66_MISS_XYZ 不注入（唯一名）；跑后 putenv
  置空（Unix 无 unsetenv）。
- fail-before：探针（命中、未命中、空值、含 '=' 名、
  空名、预置 errno 42、sa_env 覆盖命中名后仍读真实
  值、sa_env 设置未命中名后仍 NULL、remove 后同）
  解释器 rc1
  `error[Runtime]: unknown extern 'getenv'`，C 侧 rc0
  输出两行 `hit=hello66 miss=1 enull=0 ebyte=0
  eqname=1 ename=1 e=42 / ovr_set=0 hit2=hello66
  ovr_rm=0 hit3=hello66 miss_set=0 miss2=1 miss_rm=0
  miss3=1 e=42`，与独立 glibc C 探针逐值一致，
  emit_c 无洞。
- 新增双端钉例（test/test_sci.ml +98 行，同一源码
  run_case emit_c + expect_run interp，期望逐字同上）。
- pass-after：探针双端 rc0 逐字一致（diff 空）；
  全量 suite 本段现跑 **984 passed; 0 failed;
  0 skipped**（982 + 新钉例 2）。
  `emit_c getenv`/`interp getenv` 双 ok。

## 残差与同类剩余

残差 19 逐项不变（getenv 不在残差表内，属 loud 分叉
逐名补齐）。同类剩余按 muse 裁序：atoi、strtod、
time、getcwd、chdir、readlink、getlogin（libc 直连名
解释器仍 unknown extern 响亮拒），下一名 atoi。
setenv/unsetenv 双端弱桩/unknown 登记如上，不在本段
扩面。本段未扩面。

## 提交链与产物

- checkpoint `2ea87e4`（interp getenv + 双端钉例，
  unproven）-> 本 RESULT。
- 改动文件：lib/interp.ml（+51）、test/test_sci.ml
  （+98）、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp66/`（staging，
  不入仓，收尾已删）；工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory66` 并回读；
合入 ruili-c 等 resweep99 放行后一起（72303 裁定）。
