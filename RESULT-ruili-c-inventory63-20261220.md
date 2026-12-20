# RESULT ruili-c inventory63 2026-12-20

派单 muse relay 72254（14:00 整点派单）：resweep99 收尾与
ococ hello 两项维持待用户本人放行、不动；inventory63 独立
小节真实现带测试。隔离施工：主树 `~/workspace/ocaml-sci`
ruili-c 头 ee5ca90（resweep99 checkpoint 未推送）+ 未跟踪
RESULT-resweep99 全程未触碰；本段在独立 worktree
`~/workspace/ocaml-sci-inventory63`、分支
`ruili-c-inventory63`、基线 inventory62 `f7ae4a0`
（已推，976/0）上施工，未自行推送，待主会话核隔离后
推送回读。仓 AGENTS.md 已读，C deferred 与派工冲突按
派工走。OCaml 5.3.0/dune 3.25.0，TMPDIR 指 worktree 内
目录，未连 25027，未碰 SAB。

## 选面与真实现：interp calloc 镜像

残差 19 逐项仍为待裁/已裁保/登记分叉（避开 AGENTS B、
unknown B、demos 落点、descriptor env 族、thr emit_asm、
stub 209、partial D/E、tmpnam、已裁保项），无可直接真
实现项；转已镜像面差分探针找对齐缺口。探针覆盖文件面
（fseek 负/坏 whence、fread 零、ungetc EOF、fputc 截断、
a+ 初始位、fflush 输入、getline/getdelim、读写错指示）、
scanf/printf 边缘、core 纯函数（time 解析、base64/hex、
parse_float、url、fmt base、mfind、env 空值）共约 25 例，
双端一致；唯 alloc 家族发现一处可证缺口：

- `malloc`/`free`/`realloc` 解释器已镜像、emit_c libc
  直连；`calloc` 同在 libc 直连 172 名内，C 侧真 glibc
  跑通，解释器却报 `unknown extern 'calloc'` 响亮拒——
  loud 安全侧分叉，非静默错值，但属已镜像家族未补齐。

真实现（lib/interp.ml +31 行，malloc 臂后新增 calloc 臂，
不扩新名、不改 emit_c）：glibc 形——零初始化
nmemb*size 块；零总长仍返回 distinct 非空块；size_t
乘法溢出或不可分配总长返回 NULL 并置模型 errno
ENOMEM（12）；成功不动 errno。口径先以原生 glibc
探针现测（calloc(0,8)/calloc(8,0) 非空 distinct 且
errno 不变、2^62*4 与 (size_t)-1 形溢出 NULL+errno 12），
再落码。

## 测试（fail-before / pass-after）

- fail-before：差分探针 u_alloc 解释器 rc1
  `error[Runtime]: unknown extern 'calloc'`，C 侧 rc0
  输出正常。
- 新增双端钉例（test/test_sci.ml +56 行，同一源码
  run_case emit_c + expect_run interp）：零块首尾字节、
  预置 errno 42 成功不动、零尺寸双非空 distinct、
  2^62*4 溢出 NULL+errno 12、calloc(1,2^64-1) NULL+
  errno 12；期望双端逐字
  `null=0 z0=0 z31=0 e=42 / zn=0 zs=0 distinct=1 e=42
  ov=1 e2=12 huge=1 e3=12`。
- pass-after：探针 u_alloc 双端 rc0 逐字一致；
  全量 suite 本段现跑 **977 passed; 1 failed; 0 skipped**
  （基线 976 + 新钉例 2 = 978，唯一失败名
  `tls server asm 1302 mtls openssl`，2026-12-17 起登记
  的预存 openssl mtls flaky，与本段改动无关；
  `emit_c calloc`/`interp calloc` 双 ok）。

## 残差变化

残差 19 逐项不变（calloc 不在残差表内，属 loud 分叉
类补齐一例）。同类剩余登记（本段未扩，留后续小节
逐项定价）：atoi/strtod/time/getenv/strchr/strncmp/
getcwd/chdir/readlink/getlogin 等 libc 直连名解释器仍
未知 extern 响亮拒；exit/_exit/_Exit 与 POSIX helper
内部名（read/write/socket/fork 等）同形。是否逐名补
interp 镜像请 muse 裁序，本段只补 alloc 家族最后一员。

## 提交链与产物

- checkpoint `ada6ad6`（interp calloc + 双端钉例，
  unproven 标记）-> 本 RESULT。
- 改动文件：lib/interp.ml、test/test_sci.ml、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp63/`（staging，
  不入仓，收尾已删）；工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory63` 并回读；
合入 ruili-c 时机与 resweep99 放行序请 muse 裁。
