# RESULT ruili-c inventory64 2026-12-20

派单 muse relay 72303（14:23 裁定）：inventory63 fb560eb
入账；同类 interp 镜像按调用面序逐名补（strchr/strncmp/
getenv/atoi/strtod/time/getcwd/chdir/readlink/getlogin），
每名双端钉例；合入 ruili-c 等 resweep99 放行后一起，
不单独合。本段只做下一名 strchr。隔离施工：主树
`~/workspace/ocaml-sci` ruili-c 头 ee5ca90（resweep99
checkpoint 未推送）+ 未跟踪 RESULT-resweep99 全程未触碰
（收尾复核一致）；本段在独立 worktree
`~/workspace/ocaml-sci-inventory64`、分支
`ruili-c-inventory64`、基线 inventory63 `fb560eb`
（已推 layola13/ocaml-sci 并回读）上施工，未自行推送、
未合入 ruili-c，待主会话核隔离后用 fine-token 路由推送
回读。仓 AGENTS.md 已读，C deferred 与派工冲突按派工走。
OCaml 5.3.0/dune 3.25.0（source
~/workspace/tools/ocaml/env.sh），TMPDIR 指 worktree 内
`.tmp64/`，未连 25027，未碰 SAB。

## 真实现：interp strchr 镜像

`strchr` 在 emit_c libc 直连 172 名内、C 侧真 glibc；
解释器此前 unknown extern 响亮拒（loud 安全侧分叉）。
真实现（lib/interp.ml strlen 臂后新增 strchr 臂，
净 +41 行含 slack 修正，不扩新名、不改 emit_c）：

- glibc 形：int 参数先转 char（取低字节）再查找；
  结尾 `'\0'` 属字符串、查 0 命中结尾；未找到返 NULL；
  命中返指向该字节的指针（偏移可观察）；errno 不动。
- 非法输入沿 strlen 既有口径：NULL/野指针走
  block_bytes 响亮陷阱（Panic 105），非指针
  Runtime_error "strchr expects a pointer"，不发明新口径。
- 块内无 NUL 时沿解释器 slack 模型（活块外字节读 0，
  同 printf_cstr；@const 块无尾随 NUL）：查 `'\0'` 命中
  块尾虚拟结尾符，其余字符 NULL。此点由 pass-after
  探针先暴露（interp nul=0 vs C nul=6）后修正对齐，
  emit_c 侧无洞。

## 测试（fail-before / pass-after）

- fail-before：探针（"banana"/空串，命中首/中、未找到、
  查 `'\0'`、空串两查、0x100+'a' 与 -158 截断、预置
  errno 42）解释器 rc1
  `error[Runtime]: unknown extern 'strchr'`，C 侧 rc0
  输出 `first=0 mid=2 miss=1 nul=6 e=42 /
  emiss=1 enul=0 trunc=1 neg=0`。
- 新增双端钉例（test/test_sci.ml +58 行，同一源码
  run_case emit_c + expect_run interp，期望逐字同上；
  偏移以指针相减观察）。
- pass-after：探针双端 rc0 逐字一致（同上两行）；
  全量 suite 本段现跑 **979 passed; 1 failed; 0 skipped**
  （基线 977 + 新钉例 2 = 980 口径，977 为 inventory63
  passed 数）。唯一失败名 `asm e2e pty`
  （code=1 out=[err]），属残差 16 登记的 pty/tls/ssh
  时序 flaky 类，与本段 interp 改动无关（asm 后端）；
  inventory63 的 `tls server asm 1302 mtls openssl`
  本轮 ok 未复现。`emit_c strchr`/`interp strchr` 双 ok。

## 残差与同类剩余

残差 19 逐项不变（strchr 不在残差表内，属 loud 分叉
逐名补齐）。同类剩余按 muse 裁序：strncmp、getenv、
atoi、strtod、time、getcwd、chdir、readlink、getlogin
（libc 直连名解释器仍 unknown extern 响亮拒），下一名
strncmp。本段未扩面。

## 提交链与产物

- checkpoint `cd1e36f`（interp strchr + 双端钉例，
  unproven）-> `136c218`（虚拟 NUL slack 修正，
  unproven）-> 本 RESULT。
- 改动文件：lib/interp.ml、test/test_sci.ml、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp64/`（staging，
  不入仓，收尾已删）；工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory64` 并回读；
合入 ruili-c 等 resweep99 放行后一起（72303 裁定）。
