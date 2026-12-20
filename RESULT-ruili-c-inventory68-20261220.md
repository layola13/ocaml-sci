# RESULT ruili-c inventory68 2026-12-20

派单 muse relay 72303 裁序续行：同类 interp 镜像按调用面
序逐名补（calloc/strchr/strncmp/getenv/atoi 已完
inventory63/64/65/66/67），本段只做下一名 strtod，其后
time/getcwd/chdir/readlink/getlogin；合入 ruili-c 等
resweep99 放行后一起，不单独合。隔离施工：主树
`~/workspace/ocaml-sci` ruili-c 头 ee5ca90 + 未跟踪
RESULT-resweep99 全程未触碰；本段在独立 worktree
`~/workspace/ocaml-sci-inventory68`、分支
`ruili-c-inventory68`、基线 inventory67 `e2cd6e0`
（已推 layola13/ocaml-sci 并回读，全量 986/0）上施工，
未自行推送、未合入 ruili-c，待主会话核隔离后推送回读。
仓 AGENTS.md 已读，C deferred 与派工冲突按派工走。
OCaml 5.3.0/dune 3.25.0（source
~/workspace/tools/ocaml/env.sh），TMPDIR 指 worktree 内
`.tmp68/`，单次测试上限 10 分钟（全量约 6.7 分钟），
未连 25027，未碰 SAB。

## 口径核查（先核后定）

- strtod 在 emit_c libc_externs 直连名内、C 侧真 glibc；
  解释器此前 unknown extern 响亮拒（loud 安全侧分叉）。
- glibc 2.39 独立 C 探针实测形：六空白+符号后取最长
  有效主体序列。十进制小数/指数（"1e"/"1e+" 停在 e 前，
  "5."/".5" 有效）；十六进制浮点 p 指数可省
  （"0x1.8"=1.5、裸 "0x" 按 0 停在 0 后、"0x1p" 停在
  p 前）；inf/infinity（长形完整才全吃，否则停在
  "inf" 后）；nan/nan(n-char-sequence)，payload 按
  base-0 无符号读（整串须可解析否则 0，溢出钳位并置
  errno ERANGE，位形 sign|0x7ff8|payload&2^52-1）；
  全部大小写不敏感。
- 无有效序列（"."、"-."、"  abc"、空串、全空白、仅
  符号、"e5"、".e5"）：返回 +0.0，endptr 为原始指针
  （空白之前），errno 不动。
- errno：成功不动；有限主体溢出到 +-inf 置 ERANGE
  (34)；下溢置 ERANGE 的条件是非零尾数得到零或
  subnormal 且不精确——十进制 1e-310/5e-324 置位，
  精确十进制展开（2^-1074 的 1076 字符终止展开实测）
  不置位；十六进制精确 subnormal 0x1p-1074 不置位，
  0x1.8p-1074（最低置位低于 2^-1074）置位。
- NULL endptr 不写；NULL s glibc 段错误。

## 真实现：interp strtod 镜像

lib/interp.ml atoi 臂后新增 strtod 臂（+447 行，不扩
新名、不改 emit_c）：

- 自行扫描主体序列定 endptr 与合法性，转换走
  float_of_string(主体串)——caml_float_of_string 即
  libc strtod，位形正确舍入与 glibc 逐位一致（十六
  进制、subnormal、inf/nan 均实测一致）。
- errno ERANGE 按上形：溢出 inf、零结果非零尾数、
  subnormal 不精确（十进制用 limb 比较
  D*2^1074 = m*10^n 判精确展开，十六进制用最低置位
  位置判），nan payload 溢出亦置位。
- endptr 非空写主体末端指针（mem_store Ptr），NULL
  不写。非法输入沿 atoi 响亮口径：NULL/非指针 s 走
  Runtime_error "strtod expects a pointer"，野块/负
  偏移走 block_bytes Panic 105，非空非指针 endptr
  走 Runtime_error；扫描到块尾沿 slack 模型（虚拟
  NUL 终止）。

## 测试（fail-before / pass-after）

- fail-before：40 例探针（十进制 7、无转换 8、十六
  进制 6、inf/nan 9、量程 10，另 NULL endptr 1 例；
  值位形以 i64 打印、endptr 偏移、预置 errno 42
  分段复核）解释器 rc1
  `error[Runtime]: unknown extern 'strtod'`，C 侧 rc0
  输出 41 行，与独立 glibc C 探针逐值一致，emit_c
  无洞。
- 新增双端钉例（test/test_sci.ml +305 行，同一源码
  run_case emit_c + expect_run interp，期望逐字同
  C 侧 41 行）。
- pass-after：探针双端 rc0 逐字一致（diff 空）；边角
  8 例（精确十进制 subnormal 展开、nan payload 溢
  出、"-0x"、未闭合 "nan(123"/"nan("、十六进制最大
  有限、0x1p-1074x、空白+nan(0x10)）双端逐字一致。
  全量 suite 本段现跑 **987 passed; 1 failed;
  0 skipped**（986 + 新钉例 2），唯一失败名
  `tls server asm 1302 mtls openssl` 既往 flaky 族，
  `emit_c strtod`/`interp strtod` 双 ok。

## 残差与同类剩余

残差 19 逐项不变（strtod 不在残差表内，属 loud 分叉
逐名补齐）。同类剩余按 muse 裁序：time、getcwd、
chdir、readlink、getlogin（libc 直连名解释器仍
unknown extern 响亮拒），下一名 time。本段未扩面。

## 提交链与产物

- checkpoint `a4ee439`（interp strtod + 双端钉例，
  unproven）-> 本 RESULT。
- 改动文件：lib/interp.ml（+447）、test/test_sci.ml
  （+305）、本 RESULT。
- 探针与 suite 日志在 worktree `.tmp68/`（staging，
  不入仓，收尾已删）；suite 残留文件已删未提交，
  工作树除本 RESULT 提交外干净。

代推请求：请主会话核隔离（本分支不含 ee5ca90/
resweep99 RESULT）后推送 `ruili-c-inventory68` 并回读；
合入 ruili-c 等 resweep99 放行后一起（72303 裁定）。
