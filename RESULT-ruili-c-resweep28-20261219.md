# RESULT ruili-c examples/corpus resweep28 (2026-12-19)

基线：`ruili-c` 头 `c738bc053defca69215f51d09bdea58ab3265730`
（已推送远程，全量 870 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十七次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（250 例，
resweep27 首扫 match 121 / mismatch 19 / timeout 9 /
buildc_fail 0）备份 `sweep-prev-resweep27.jsonl`（sweep/
内），按程序 hash 对照。本扫 258 例：sscanf 子集段
探针入集 8 例（interp sscanf subset 1 + loud 碎片 7；
sscanf_subset 为 `prelude ^` 形，不入集），本段 combo
亦为 `prelude ^` 形，不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep27, 250) | 新 (258) | 说明 |
|---|---|---|---|
| match | 121 | **122** | +1 入集，+2 flaky 转回，-2 负载 buildc 超时 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 9 | **8** | core_c 转回 match |
| mismatch / cc_fail | 19 / 0 | **25 / 0** | sscanf loud 碎片 7，pty 转回 -1 |
| buildc_fail | 0 | **2** | 负载 flaky，见下 |

消失 0 例；新增 8 例：interp sscanf subset
1921eb84c2（match，双端 exit 0）、interp sscanf loud
碎片 7 例（mismatch，见下）。逐 hash 转化 4 例：
core_c 2f82dfa9f3 timeout->match、pty_src 6178197065
mismatch->match（resweep27 负载/时序 flaky 转回）；
iptime_src 2bfc72a76c、def arithmetic 2f386f544b
match->buildc_fail，均为 build-c 5s 超时，手工单跑
build-c 0.019s/0.018s exit 0，负载 flaky，非退化。
timeout 8 例：repeat count at cap 29755ec96b
（手工单跑解释器 1.390s exit 0，负载 flaky）+
网络/慢 7 例同旧集（httpfetch/server x3/m/
httpasync/rsakeygen）。

## mismatch 25 例定性

- interp printf %n/unknown loud 碎片 2 例
  （c37f02ce62 / e5037fc6e9）：同 resweep22-27 登记，
  解释器响亮拒 exit 1，C 侧 segfault/续跑
  （rc -11 / 0）。解释器严于 libc，安全侧分叉。
- interp snprintf loud 碎片 4 例
  （4b5f12b7c9 / 991d3bf503 / 9b4065ca0d /
  ee6c4713d3）：同 resweep24-27 登记，解释器响亮拒
  exit 1，C 侧真 libc segfault/abort
  （rc -11 x3 / -6 x1）。安全侧分叉。
- interp file model loud 碎片 3 例
  （76b279e009 / 97ee70400b / e28d763336）：
  同 resweep25-27 登记，解释器响亮拒 exit 1，
  C 侧真 libc abort/segfault/续跑
  （rc -6 / -11 / 0）。安全侧分叉。
- interp file pos loud 碎片 5 例
  （7739b6bd23 / b5c8884e8b / bbe227aefc /
  c78e84bac5 / eb767c1465）：同 resweep26-27 登记，
  解释器响亮拒 exit 1，C 侧真 libc
  segfault/续跑（rc -11 x4 / 0）。安全侧分叉。
- interp file rest loud 碎片 4 例
  （04d963df67 / 42fe09787c / 5c1ba6ce11 /
  9326a77663）：同 resweep27 登记，解释器响亮拒
  exit 1，C 侧真 libc 全 segfault（rc -11 x4）。
  安全侧分叉。
- interp sscanf loud 碎片 7 例新增
  （234e63f585 / 4565c86155 / 49ac670e1b /
  62c7ae26d7 / 669a15a009 / b599bd1eee /
  df7568b204）：解释器响亮拒 exit 1（%p/宽 c/s/
  长双精度/未知转换/null 输入/目的地/写域越块尾），
  C 侧真 libc segfault/续跑（rc -11 x2 / 0 x5）。
  同 printf/snprintf/file loud 形，解释器严于
  libc，安全侧分叉。

合法程序无静默错值；25 例全为安全侧分叉。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep27 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep27，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep28：一程序钉
sscanf 子集段后语料形（repeat:4194304 首/中/末字节
89、尾 NUL 字节 0、小 repeat:12 字节 90、utf8 const
字节 97，6 检查后 sscanf "7 hi 2.5" %d %s %lf%n +
printf 回环、ok）；期望先手工核双端
scan r=3 a=7 s=hi d=2.50 n=8 / ok exit 0
（解释器与 build-c + cc -std=c99 -pedantic-errors
一致）。既有各段探针钉细形，本探针补语料形回读。
ERR_MSG const 自带（test_emit_c prelude 无 ERR_MSG，
resweep25 教训）。

- fail-before 证据为 resweep27 首扫读数本身
  （match 121 / mismatch 19，sweep-prev-resweep27.jsonl
  在盘）；手工双端先核 combo 期望。
- pass-after 全量 **871 passed; 0 failed; 0 skipped**，
  无失败名（总例 871 = 基线 870 + 新探针；tls/pty/
  ssh flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）->
本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- scanf 族 B（fscanf/scanf/getc/getchar/putc）、
  C（getline/getdelim feature 宏）按需另段；stdio
  余面 tmpnam/fileno 族按需另段；perror errno 建模
  范围登记；asm stub 三端一致另段定价；%n/unknown、
  snprintf loud、file model loud、file pos loud、
  file rest loud、sscanf loud 安全侧分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 8 例（网络/慢 7 同旧集 + 负载 flaky 1）；
  buildc_fail 2 例负载 flaky；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
