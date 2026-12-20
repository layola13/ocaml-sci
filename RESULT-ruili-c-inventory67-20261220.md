# RESULT ruili-c inventory67 2026-12-20

派单 muse relay 72303 裁序续行：同类 interp 镜像按调用面
序逐名补（strchr/strncmp/getenv 已完 inventory64/65/66），
本段只做下一名 atoi，其后 strtod/time/getcwd/chdir/
readlink/getlogin；合入 ruili-c 等 resweep99 放行后一起，
不单独合。隔离施工：主树 `~/workspace/ocaml-sci` ruili-c
头 ee5ca90 + 未跟踪 RESULT-resweep99 全程未触碰（收尾
复核一致）；本段在独立 worktree
`~/workspace/ocaml-sci-inventory67`、分支
`ruili-c-inventory67`、基线 inventory66 `8c50b92`
（已推 layola13/ocaml-sci 并回读，全量 984/0）上施工，
未自行推送、未合入 ruili-c，待主会话核隔离后推送回读。
仓 AGENTS.md 已读，C deferred 与派工冲突按派工走。
OCaml 5.3.0/dune 3.25.0（source
~/workspace/tools/ocaml/env.sh），TMPDIR 指 worktree 内
`.tmp67/`，单次测试上限 10 分钟（全量约 6.7 分钟），
未连 25027，未碰 SAB。

## 口径核查（先核后定）

- interp 无 strtol/atol 臂（grep 实测），无既有 parse 家族
  口径可自洽，atoi 按 glibc 形直接钉。
- glibc 2.39 独立 C 探针实测：atoi = (int)strtol(s,NULL,10)。
  前导空白六字节（空格 \t \n \v \f \r）全跳，正负号，
  尾随垃圾停（"12abc"=12、"0x10"=0、"  +0012.9"=12），
  无数字/空串/全空白/仅符号/"- 5"/"++5" 均 0，NULL 段
  错误 rc139。
- 溢出分两层（实测，修正派单「errno 不动含溢出」的预期）：
  超 INT_MAX/INT_MIN 但在 long 内为截断回绕
  （2147483648=-2147483648、-2147483649=2147483647、
  4294967297=1），errno 不动；超 LONG_MAX/LONG_MIN 时
  strtol 钳位并置 errno=ERANGE(34)，截断后为 -1 / 0，
  errno 动。只钉实测一致量，双端同钉。
- SA utf8 无 \v/\f 转义（探针初版 C 侧 ws=0 暴露：
  生成字节 118/102 即字面 'v'/'f'），钉例改用
  \x0b/\x0c，生成字节复核 11/12。

## 真实现：interp atoi 镜像

`atoi` 在 emit_c libc 直连名内、C 侧真 glibc；解释器此前
unknown extern 响亮拒（loud 安全侧分叉）。真实现
（lib/interp.ml getenv 臂后新增 atoi 臂，+74 行，不扩
新名、不改 emit_c）：

- 空白/符号/十进制数字按上形解析；幅值无符号累积对
  long 上限（正 LONG_MAX、负 2^63），越限钳位并置
  errno 34（errno_set），结果截断 i32 符号扩展返回。
- 非法输入沿 strchr/strncmp/getenv 既有响亮口径：NULL
  （VInt 0）走 Runtime_error "atoi expects a pointer"
  （探针实测 rc1），野块/负偏移走 block_bytes Panic 105。
  数字串跑到块尾沿 slack 模型（@const 无尾随 NUL，
  虚拟终止符停）。

## 测试（fail-before / pass-after）

- fail-before：探针（六空白+负号尾随、正号、尾随垃圾、
  无数字、空串、全空白、仅符号、符号后空白、双符号、
  0x、前导零小数、INT 边界±1、回绕、LONG 边界、越
  LONG 两侧、预置 errno 42 分段复核）解释器 rc1
  `error[Runtime]: unknown extern 'atoi'`，C 侧 rc0 输出
  三行 `ws=-45 plus=7 trail=12 nodig=0 empty=0 blank=0
  sign=0 signws=0 dbl=0 hex=0 lead0=12 e=42 /
  imax=2147483647 imax1=-2147483648 imin=-2147483648
  imin1=2147483647 wrap=1 e=42 / lmax=-1 e1=42 lover=-1
  e2=34 lmin=0 e3=42 lunder=0 e4=34`，与独立 glibc C
  探针逐值一致，emit_c 无洞。
- 新增双端钉例（test/test_sci.ml +122 行，同一源码
  run_case emit_c + expect_run interp，期望逐字同上）。
- pass-after：探针双端 rc0 逐字一致（diff 空）；全量
  suite 本段现跑 **986 passed; 0 failed; 0 skipped**
  （984 + 新钉例 2）。`emit_c atoi`/`interp atoi` 双 ok，
  无失败名。

## 残差与同类剩余

残差 19 逐项不变（atoi 不在残差表内，属 loud 分叉逐名
补齐）。同类剩余按 muse 裁序：strtod、time、getcwd、
chdir、readlink、getlogin（libc 直连名解释器仍 unknown
extern 响亮拒），下一名 strtod。本段未扩面。

## 提交链与产物

- checkpoint `54cb8bc`（interp atoi + 双端钉例，
  unproven）-> 本 RESULT。
- 改动文件：lib/interp.ml（+74）、test/test_sci.ml
  （+122）、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp67/`（staging，
  不入仓，收尾已删）；工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory67` 并回读；
合入 ruili-c 等 resweep99 放行后一起（72303 裁定）。
