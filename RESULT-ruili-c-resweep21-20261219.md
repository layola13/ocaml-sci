# RESULT ruili-c examples/corpus resweep21 (2026-12-19)

基线：`ruili-c` 头 `b027263ba9236fe02c19ed7f3263c6973643da2c`
（已推送远程，全量 846 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（227 例，
resweep20 首扫 match 116 / mismatch 2 / buildc_fail 0）备份
`sweep-prev-resweep20.jsonl`（sweep/ 内），按程序 hash
对照。本扫 227 例：resweep20 后收尾盘点与 demos 入扫
评估均为 RESULT only，无代码改动；本段 combo 为
`prelude ^` 形，下扫不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep20, 227) | 新 (227) | 说明 |
|---|---|---|---|
| match | 116 | **116** | pty 转回、core_c 转出 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 8 | 9 | core_c 负载 flaky |
| mismatch / cc_fail | 2 / 0 | **1 / 0** | pty 转 match |
| buildc_fail | 0 | **0** | 未变 |

逐 hash 转化 2 例（旧 227 例消失 0、新增 0）：
pty_src mismatch -> match（双端 exit 0，时序 flaky
本轮绿）；core_c match -> timeout（解释器 5s 超时、
C exit 0；手工单跑复核解释器 0.012s exit 0、C
exit 0，系 4 线程并行负载 flaky，非退化）。无其他
转化。mismatch 余 1 例同 resweep20：
core_prelude_ondemand（解释器未知 extern printf
exit 1 / C 输出 v=5050 exit 0，已登记非 emit_c
缺陷）。timeout 其余 8 例同旧集（含 at-cap 例）。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep20 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep20，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep21：一程序钉盘点/
评估段后 const backing 回读（repeat:32768 首/中/末
字节 71、尾 NUL 字节 0、小 repeat:5 字节 72、utf8
const 字节 73，6 检查打印 ok）；期望先手工核双端
ok exit 0。既有各段探针钉细形，本探针补语料形
回读。

- fail-before 证据为 resweep20 首扫读数本身（match 116 /
  mismatch 2，sweep-prev-resweep20.jsonl 在盘）；探针
  在基线即 pass，checkpoint 提交入 test_sci。
- pass-after 全量 **846 passed; 1 failed; 0 skipped**，
  唯一 `tls server asm 1302 mtls openssl` 预存 flaky，
  无新失败名（总例 847 = 基线 846 + 新探针）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c/emit_asm/flattener 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 9 例（core_c/at-cap 负载 flaky + server/m/
  httpfetch/httpasync/rsakeygen 等网络/慢）；pty
  时序 flaky；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
