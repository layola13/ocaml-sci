# RESULT ruili-c inventory65 2026-12-20

派单 muse relay 72303 裁序续行：同类 interp 镜像按调用面
序逐名补（strchr 已完 inventory64），本段只做下一名
strncmp，其后 getenv/atoi/strtod/time/getcwd/chdir/
readlink/getlogin；合入 ruili-c 等 resweep99 放行后一起，
不单独合。隔离施工：主树 `~/workspace/ocaml-sci` ruili-c
头 ee5ca90 + 未跟踪 RESULT-resweep99 全程未触碰（收尾
复核一致）；本段在独立 worktree
`~/workspace/ocaml-sci-inventory65`、分支
`ruili-c-inventory65`、基线 inventory64 `9d7349c`
（已推 layola13/ocaml-sci 并回读）上施工，未自行推送、
未合入 ruili-c，待主会话核隔离后推送回读。仓 AGENTS.md
已读，C deferred 与派工冲突按派工走。OCaml 5.3.0/
dune 3.25.0（source ~/workspace/tools/ocaml/env.sh），
TMPDIR 指 worktree 内 `.tmp65/`，单次测试上限 10 分钟
（全量约 6.6 分钟），未连 25027，未碰 SAB。

## 真实现：interp strncmp 镜像

`strncmp` 在 emit_c libc 直连名内、C 侧真 glibc；解释器
此前 unknown extern 响亮拒（loud 安全侧分叉）。真实现
（lib/interp.ml strchr 臂后新增 strncmp 臂，+61 行，
不扩新名、不改 emit_c）：

- glibc 形（本机 glibc 2.39 先实测）：至多比 n 字节、
  遇 NUL 停（双 NUL 相等结束）、按 unsigned char 比较
  且返精确差值（0x80-'a'=31、0xff-0x01=254、前缀
  "abc"/"abcd"=-100、空对 'a'=-97），相等返 0，
  errno 不动。n 按 size_t 原始位无符号比较（负 i64
  为巨大上界，仍由 NUL/slack 停）。
- n=0 返 0 且不解引用任一侧：glibc 实测 NULL/NULL、
  NULL/串均返 0，故双端钉入（不发明口径）。
- 非法输入沿 strlen/strchr 既有响亮口径：n>0 时
  NULL 字面量（VInt 0）走 Runtime_error
  "strncmp expects pointers"（探针实测 rc1），野块
  指针走 block_bytes Panic 105，负偏移 Panic 105。
- 块内无 NUL 沿 slack 模型（活块外字节读 0，与 strchr
  虚拟结尾符自洽；@const 无尾随 NUL）：无 NUL 的
  "abc" 对带 NUL 的 "abc\0z" 相等，对 "abcd" 差
  0-'d'=-100；内嵌 NUL 停比（"a\0z"/"a\0y" n=3 为 0）。

## 测试（fail-before / pass-after）

- fail-before：探针（全等、前缀、n 截断内等/外不等、
  首字节符号、n=0、NULL n=0 两形、空串两形、高字节
  两形、预置 errno 42、无 NUL @const 对带 NUL 串、
  内嵌 NUL）解释器 rc1
  `error[Runtime]: unknown extern 'strncmp'`，C 侧 rc0
  输出三行 `eq=0 pref=-100 teq=0 tne=-1 neg=-1 pos=1
  e=42 / n0=0 nn0=0 nx0=0 ee=0 en=-97 ne=97 hi=31
  hi2=-31 ff=254 / nonul_vs_nul=0 nonul_vs_d=-100
  embnul=0`，与独立 glibc C 探针逐值一致，emit_c 无洞。
- 新增双端钉例（test/test_sci.ml +91 行，同一源码
  run_case emit_c + expect_run interp，期望逐字同上）。
- pass-after：探针双端 rc0 逐字一致（diff 空）；
  全量 suite 本段现跑 **982 passed; 0 failed;
  0 skipped**（inventory64 为 979/1，唯一失败
  `asm e2e pty` 本轮 ok，属残差登记 pty/tls flaky 类
  未复现；982 = 979 + pty 转 ok + 新钉例 2）。
  `emit_c strncmp`/`interp strncmp` 双 ok。

## 残差与同类剩余

残差 19 逐项不变（strncmp 不在残差表内，属 loud 分叉
逐名补齐）。同类剩余按 muse 裁序：getenv、atoi、
strtod、time、getcwd、chdir、readlink、getlogin
（libc 直连名解释器仍 unknown extern 响亮拒），下一名
getenv。本段未扩面。

## 提交链与产物

- checkpoint `6108438`（interp strncmp + 双端钉例，
  unproven）-> 本 RESULT。
- 改动文件：lib/interp.ml（+61）、test/test_sci.ml
  （+91）、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp65/`（staging，
  不入仓，收尾已删）；工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory65` 并回读；
合入 ruili-c 等 resweep99 放行后一起（72303 裁定）。
