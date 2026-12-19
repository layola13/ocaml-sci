# RESULT ruili-c examples/corpus resweep23 (2026-12-19)

基线：`ruili-c` 头 `ee30a627ee7d11650dd5dccbe7b85c0617c5f96b`
（已推送远程，全量 851 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十二次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（230 例，
resweep22 首扫 match 116 / mismatch 4 / timeout 9 /
buildc_fail 0）备份 `sweep-prev-resweep22.jsonl`（sweep/
内），按程序 hash 对照。本扫 230 例：fflush 改形段
printf 子集探针源形变更（旧 hash 消失、新 hash 入集），
printf_fflush_null 与本段 combo 均为 `prelude ^` 形，
不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep22, 230) | 新 (230) | 说明 |
|---|---|---|---|
| match | 116 | **119** | printf 新形 + at-cap/panic 转入 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 9 | **7** | at-cap/panic 转出 |
| mismatch / cc_fail | 4 / 0 | **3 / 0** | printf 旧形消失 |
| buildc_fail | 0 | **0** | 未变 |

消失 1 例：interp printf subset 旧形 94b966b8eb
（mismatch，fflush 假指针形）；新增 1 例：同名新形
7b0e71eae0（match，fflush 空指针形双端 exit 0，
resweep22 登记的探针形分叉关闭）。逐 hash 转化 2 例：
repeat count at cap timeout -> match、panic direct
form timeout -> match（双端 exit 165），均为负载
flaky 转回，非语义变化。无反向退化。timeout 余
7 例同旧集（httpfetch/server x3/m/httpasync/
rsakeygen 网络/慢）。

## mismatch 3 例定性

- pty_src（6178197065）：解释器 ok exit 0，C err
  exit 1；手工双端单跑 3/3 ok exit 0，时序 flaky。
- interp printf %n/unknown loud 碎片 2 例
  （c37f02ce62 / e5037fc6e9）：同 resweep22 登记，
  %n 形解释器响亮拒 exit 1、C 写地址 0 segfault；
  %q 形解释器响亮拒 exit 1、C 印 % exit 0。解释器
  严于 libc，安全侧分叉。

合法程序无静默错值；3 例均为 flaky/安全侧分叉。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep22 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep22，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep23：一程序钉
fflush 改形段后语料形（repeat:131072 首/中/末字节
77、尾 NUL 字节 0、小 repeat:7 字节 78、utf8 const
字节 79，6 检查后 printf v=5050 s=hi、fflush(0)
再打印 ok）；期望先手工核双端 v=5050 s=hi / ok
exit 0。既有各段探针钉细形，本探针补语料形回读。

- fail-before 证据为 resweep22 首扫读数本身（match 116 /
  mismatch 4，sweep-prev-resweep22.jsonl 在盘）；探针
  在基线即 pass，checkpoint 提交入 test_sci。
- pass-after 全量 **852 passed; 0 failed; 0 skipped**，
  无失败名（总例 852 = 基线 851 + 新探针；tls/pty
  flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c/emit_asm/flattener 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- fprintf/snprintf 子集、asm stub 三端一致另段定价；
  %n/unknown 安全侧分叉登记不变。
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
