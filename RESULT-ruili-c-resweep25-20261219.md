# RESULT ruili-c examples/corpus resweep25 (2026-12-19)

基线：`ruili-c` 头 `3f7fed5c805c2c4a7a9ffb81e698ac083ae09896`
（已推送远程，全量 858 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十四次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（235 例，
resweep24 首扫 match 120 / mismatch 7 / timeout 7 /
buildc_fail 0）备份 `sweep-prev-resweep24.jsonl`（sweep/
内），按程序 hash 对照。本扫 239 例：文件模型段
探针入集 4 例（interp file model 1 + loud 碎片 3），
本段 combo 为 `prelude ^` 形，不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep24, 235) | 新 (239) | 说明 |
|---|---|---|---|
| match | 120 | **119** | +2 入集/转回，-3 负载 timeout |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 7 | **10** | +3 负载 flaky（手工核） |
| mismatch / cc_fail | 7 / 0 | **9 / 0** | file model loud 碎片 3 入集，pty 转回 |
| buildc_fail | 0 | **0** | 未变 |

消失 0 例；新增 4 例：interp file model
fc7a33c217（match，双端 exit 0）、interp file model
loud 碎片 3 例（mismatch，见下）。逐 hash 转化
4 例：pty_src 6178197065 mismatch->match（时序
flaky 本轮绿）；repeat count at cap 29755ec96b、
edsign_src 34efef5fac、bcrypt_src 35777ba082
match->timeout，手工单跑解释器 1.266s / 1.352s /
0.987s 均 exit 0，4 线程负载 flaky，非退化。
timeout 余 7 例同旧集（httpfetch/server x3/m/
httpasync/rsakeygen 网络/慢）。

## mismatch 9 例定性

- interp printf %n/unknown loud 碎片 2 例
  （c37f02ce62 / e5037fc6e9）：同 resweep22-24 登记，
  %n 形解释器响亮拒 exit 1、C 写地址 0 segfault；
  %q 形解释器响亮拒 exit 1、C 印 % exit 0。解释器
  严于 libc，安全侧分叉。
- interp snprintf loud 碎片 4 例
  （4b5f12b7c9 / 991d3bf503 / 9b4065ca0d /
  ee6c4713d3）：同 resweep24 登记，解释器响亮拒
  exit 1，C 侧真 libc segfault/abort
  （rc -11 x3 / -6 x1）。安全侧分叉。
- interp file model loud 碎片 3 例新增
  （76b279e009 / 97ee70400b / e28d763336）：
  解释器响亮拒 exit 1（双 fclose / 坏 mode /
  null stream），C 侧真 libc abort/segfault/续跑
  （rc -6 / -11 / 0）。同 printf/snprintf loud 形，
  解释器严于 libc，安全侧分叉。

合法程序无静默错值；9 例均为安全侧分叉
（pty flaky 本轮转 match）。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep24 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep24，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep25：一程序钉
文件模型段后语料形（repeat:524288 首/中/末字节
83、尾 NUL 字节 0、小 repeat:9 字节 84、utf8 const
字节 85，6 检查后 fopen w / fprintf / fclose /
fopen r / fgets / puts 回环、ok）；期望先手工核
双端 file v=7 / ok exit 0。既有各段探针钉细形，
本探针补语料形回读。

- fail-before 证据为 resweep24 首扫读数本身
  （match 120 / mismatch 7，sweep-prev-resweep24.jsonl
  在盘）；探针首版漏自带 ERR_MSG（test_emit_c
  prelude 无 ERR_MSG），全量 858/1 与 856/3 两跑
  恰 emit_c sweep_combo_resweep25 trap
  UnknownRegister（余 ssh/tls 预存 flaky），补
  ERR_MSG const 后绿。
- pass-after 全量 **859 passed; 0 failed; 0 skipped**，
  无失败名（总例 859 = 基线 858 + 新探针；tls/pty/
  ssh flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）->
ERR_MSG 修正 -> 本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- 文件模型 A+ 定位族（fseek/ftell/rewind/feof/
  ferror/clearerr）按需另段；asm stub 三端一致另段
  定价；%n/unknown、snprintf loud、file model loud
  安全侧分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 10 例（7 网络/慢同旧集 + 3 负载 flaky
  手工核绿）；pty 时序 flaky；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
