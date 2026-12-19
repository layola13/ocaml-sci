# RESULT ruili-c examples/corpus resweep29 (2026-12-19)

基线：`ruili-c` 头 `10d7301b52e3b75fa7f64dc92d92ade80e7f30a8`
（已推送远程，全量 874 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十八次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（258 例，
resweep28 首扫 match 122 / mismatch 25 / timeout 8 /
buildc_fail 2）备份 `sweep-prev-resweep28.jsonl`（sweep/
内），按程序 hash 对照。本扫 263 例：scanf B 段
探针入集 5 例（interp scanf b 1 + loud 碎片 4；
scanf_b 为 `prelude ^` 形，不入集），本段 combo
亦为 `prelude ^` 形，不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep28, 258) | 新 (263) | 说明 |
|---|---|---|---|
| match | 122 | **126** | +1 入集，+3 flaky 转回 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 8 | **7** | repeat at cap 转回 match |
| mismatch / cc_fail | 25 / 0 | **29 / 0** | scanf b loud 碎片 4 |
| buildc_fail | 2 | **0** | 负载 flaky 转回 |

消失 0 例；新增 5 例：interp scanf b
f35e3aba7a（match，双端 exit 0）、interp scanf b loud
碎片 4 例（mismatch，见下）。逐 hash 转化 3 例：
repeat count at cap 29755ec96b timeout->match、
iptime_src 2bfc72a76c 与 def arithmetic 2f386f544b
buildc_fail->match，均为 resweep28 负载 flaky 转回；
无反向退化。timeout 7 例为网络/慢同旧集
（httpfetch/server x3/m/httpasync/rsakeygen）。

## mismatch 29 例定性

- interp printf %n/unknown loud 碎片 2 例
  （c37f02ce62 / e5037fc6e9）：同 resweep22-28 登记，
  解释器响亮拒 exit 1，C 侧 segfault/续跑
  （rc -11 / 0）。解释器严于 libc，安全侧分叉。
- interp snprintf loud 碎片 4 例
  （4b5f12b7c9 / 991d3bf503 / 9b4065ca0d /
  ee6c4713d3）：同 resweep24-28 登记，解释器响亮拒
  exit 1，C 侧真 libc segfault/abort
  （rc -11 x3 / -6 x1）。安全侧分叉。
- interp file model loud 碎片 3 例
  （76b279e009 / 97ee70400b / e28d763336）：
  同 resweep25-28 登记，解释器响亮拒 exit 1，
  C 侧真 libc abort/segfault/续跑
  （rc -6 / -11 / 0）。安全侧分叉。
- interp file pos loud 碎片 5 例
  （7739b6bd23 / b5c8884e8b / bbe227aefc /
  c78e84bac5 / eb767c1465）：同 resweep26-28 登记，
  解释器响亮拒 exit 1，C 侧真 libc
  segfault/续跑（rc -11 x4 / 0）。安全侧分叉。
- interp file rest loud 碎片 4 例
  （04d963df67 / 42fe09787c / 5c1ba6ce11 /
  9326a77663）：同 resweep27-28 登记，解释器响亮拒
  exit 1，C 侧真 libc 全 segfault（rc -11 x4）。
  安全侧分叉。
- interp sscanf loud 碎片 7 例
  （234e63f585 / 4565c86155 / 49ac670e1b /
  62c7ae26d7 / 669a15a009 / b599bd1eee /
  df7568b204）：同 resweep28 登记，解释器响亮拒
  exit 1，C 侧真 libc segfault/续跑
  （rc -11 x2 / 0 x5）。安全侧分叉。
- interp scanf b loud 碎片 4 例新增
  （170fd0b7de / 79b0623a6c / 9b3fcc9d6f /
  a115014731）：解释器响亮拒 exit 1（null/坏流、
  未知转换等），C 侧真 libc segfault/续跑
  （rc -11 x3 / 0）。同 printf/snprintf/file/sscanf
  loud 形，解释器严于 libc，安全侧分叉。

合法程序无静默错值；29 例全为安全侧分叉。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep28 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep28，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep29：一程序钉
scanf B 段后语料形（repeat:8388608 首/中/末字节
89、尾 NUL 字节 0、小 repeat:13 字节 90、utf8 const
字节 97，6 检查后 fopen w+/fputs "9 yo 3.5"/rewind/
fscanf %d %s %lf%n/getc/ftell/printf 回环、ok）；
期望先手工核双端
scan r=3 a=9 s=yo d=3.50 n=8 c=-1 t=8 / ok exit 0
（解释器与 build-c + cc -std=c99 -pedantic-errors
一致，文件内容 "9 yo 3.5" 对）。既有各段探针钉
细形，本探针补语料形回读。ERR_MSG const 自带
（test_emit_c prelude 无 ERR_MSG，resweep25 教训）。

- fail-before 证据为 resweep28 首扫读数本身
  （match 122 / mismatch 25，sweep-prev-resweep28.jsonl
  在盘）；手工双端先核 combo 期望。
- pass-after 全量 **875 passed; 0 failed; 0 skipped**，
  无失败名（总例 875 = 基线 874 + 新探针；tls/pty/
  ssh flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）->
本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- scanf C（getline/getdelim feature 宏）、stdio
  余面 tmpnam/fileno 族按需另段；perror errno 建模
  范围、scanf 与 sa_std stdin 混用 pushback 跨界
  登记；asm stub 三端一致另段定价；%n/unknown、
  snprintf loud、file model loud、file pos loud、
  file rest loud、sscanf loud、scanf b loud 安全侧
  分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 7 例（网络/慢同旧集）；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
