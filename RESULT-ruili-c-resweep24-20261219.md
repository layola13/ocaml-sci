# RESULT ruili-c examples/corpus resweep24 (2026-12-19)

基线：`ruili-c` 头 `1923a238d3ea11bb8944f66f384d3128d231d96b`
（已推送远程，全量 854 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十三次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（230 例，
resweep23 首扫 match 119 / mismatch 3 / timeout 7 /
buildc_fail 0）备份 `sweep-prev-resweep23.jsonl`（sweep/
内），按程序 hash 对照。本扫 235 例：snprintf 子集段
探针入集 5 例（subset 1 + loud 碎片 4），本段 combo
为 `prelude ^` 形，不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep23, 230) | 新 (235) | 说明 |
|---|---|---|---|
| match | 119 | **120** | snprintf subset 入集 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 7 | **7** | 同集 |
| mismatch / cc_fail | 3 / 0 | **7 / 0** | snprintf loud 碎片 4 入集 |
| buildc_fail | 0 | **0** | 未变 |

消失 0 例；新增 5 例：interp snprintf subset
e792e2da46（match，双端 exit 0）、interp snprintf
loud 碎片 4 例（mismatch，见下）。逐 hash 转化
0 例：旧 230 例分类全同，无反向退化。timeout 7 例
同旧集（httpfetch/server x3/m/httpasync/rsakeygen
网络/慢）。

## mismatch 7 例定性

- pty_src（6178197065）：解释器 ok exit 0，C err
  exit 1；手工双端单跑 3/3 ok exit 0，时序 flaky。
- interp printf %n/unknown loud 碎片 2 例
  （c37f02ce62 / e5037fc6e9）：同 resweep22/23 登记，
  %n 形解释器响亮拒 exit 1、C 写地址 0 segfault；
  %q 形解释器响亮拒 exit 1、C 印 % exit 0。解释器
  严于 libc，安全侧分叉。
- interp snprintf loud 碎片 4 例新增
  （4b5f12b7c9 / 991d3bf503 / 9b4065ca0d /
  ee6c4713d3）：解释器响亮拒 exit 1（空 buf 有写
  待发、写域越块尾、%n 继承拒集），C 侧真 libc
  segfault/abort（rc -11 x3 / -6 x1）。同 printf
  loud 形，解释器严于 libc，安全侧分叉。

合法程序无静默错值；7 例均为 flaky/安全侧分叉。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep23 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep23，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep24：一程序钉
snprintf 子集段后语料形（repeat:262144 首/中/末字节
80、尾 NUL 字节 0、小 repeat:8 字节 81、utf8 const
字节 82，6 检查后 snprintf 入 buf、puts 打印、
ok）；期望先手工核双端 v=5050 s=hi / ok exit 0。
既有各段探针钉细形，本探针补语料形回读。

- fail-before 证据为 resweep23 首扫读数本身（match 119 /
  mismatch 3，sweep-prev-resweep23.jsonl 在盘）；探针
  在基线即 pass，checkpoint 提交入 test_sci。
- pass-after 全量 **855 passed; 0 failed; 0 skipped**，
  无失败名（总例 855 = 基线 854 + 新探针；tls/pty
  flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c/emit_asm/flattener 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- fprintf 随文件模型另裁；asm stub 三端一致另段
  定价；%n/unknown 与 snprintf loud 安全侧分叉
  登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 7 例（server/m/httpfetch/httpasync/
  rsakeygen 等网络/慢）；pty 时序 flaky；非 emit_c
  缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
