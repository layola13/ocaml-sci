# RESULT ruili-c examples/corpus resweep19 (2026-12-19)

基线：`ruili-c` 头 `9930dcd305653e173ba63218573a233a0743ced5`
（已推送远程，全量 842 passed; 1 failed tls flaky），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前十八次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（226 例，
resweep18 首扫 match 115 / mismatch 2 / buildc_fail 2）备份
`sweep-prev-resweep18.jsonl`（sweep/ 内），按程序 hash
对照。本扫仍 226 例：resweep18 后 repeat C 一段新增
探针为 emit 文本断言 + `prelude ^` 运行形，均不入集；
本段 combo 亦 `prelude ^` 形，下扫不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep18, 226) | 新 (226) | 说明 |
|---|---|---|---|
| match | 115 | **117** | buildc_fail 两例转回 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 70 | 70 | 未变 |
| timeout | 7 | 7 | 同集 |
| mismatch / cc_fail | 2 / 0 | **2 / 0** | pty flaky + printf 登记形 |
| buildc_fail | 2 | **0** | 两例均转 match |

逐 hash 转化 2 例（旧 226 例消失 0、新增 0）：
repeat count at cap buildc_fail -> match，合法 1 GiB
repeat 此前 build-c 展开 5s timeout，repeat C BSS
fill 根治后 build-c 即时完成、双端 exit 0——根治
语料面实证；edsign_src buildc_fail -> match，
resweep18 负载 timeout flaky 转回。无反向退化。
mismatch 两例同 resweep18：pty_src（时序 flaky）、
core_prelude_ondemand（解释器未知 extern printf
exit 1 / C 输出 v=5050 exit 0，已登记非 emit_c
缺陷）。timeout 7 例同旧集。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep18 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep18，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep19：一程序钉
repeat C 大形回读（repeat:8192 首/中/末字节 67、
尾 NUL 字节 0、小 repeat:4 字节 66，5 检查打印
ok）；期望先手工核双端 ok exit 0。既有各段探针
钉细形，本探针补语料形回读。

- fail-before 证据为 resweep18 首扫读数本身（match 115 /
  buildc_fail 2，sweep-prev-resweep18.jsonl 在盘）；探针
  在基线即 pass，checkpoint 提交入 test_sci。
- pass-after 全量 **844 passed; 0 failed; 0 skipped**，
  无失败名（总例 844 = 基线 843 + 新探针；基线
  tls mtls flaky 本轮绿）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c/emit_asm/flattener 未动）。

## 残差

- unknown B、AGENTS B 待 muse 裁；recv/read cap
  sentinel 待 muse 新裁不变（63269 不变），const
  recv 目标定价登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 7 例（server/m/httpfetch/httpasync/
  rsakeygen 等网络/慢）；pty 时序 flaky；非 emit_c
  缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
