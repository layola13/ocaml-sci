# RESULT ruili-c examples/corpus resweep14 (2026-12-18)

基线：`ruili-c` 头 `ac2a7c5af9012f8d16d088753dc3951ac52f27d6`
（已推送远程，全量 760 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前十三次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（188 例，
resweep13 首扫 match 93 / mismatch 0）备份
`sweep-prev-resweep13.jsonl`，按程序 hash 对照。本扫
193 例：resweep13 后新增探针中 prelude 按需段 emit-text
四程序（pure_c/core_c/loadstore_c/stack_c）与
core_prelude_ondemand 入扫集（非变量拼接形）；其余新例
（malloc registry、mem/alloc/stage fastpath、shipping
flags、resweep13 combo）均为 `prelude ^` 形或 emit-text
检查，未入集；本段 combo 同形，扫描后入 test_sci，
下扫亦不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep13, 188) | 新 (193) | 说明 |
|---|---|---|---|
| match | 93 | **97** | 新增 4 例 match |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 56 | 56 | 未变 |
| timeout | 9 | 9 | 同集 |
| mismatch / cc_fail | 0 / 0 | **1 / 0** | 新增例 printf 形 |

逐 hash 转化 **0 例**（旧 188 例类全同），无反向退化：
provenance 评估、A+F malloc registry、性能基线、访存
快路径、prelude 按需、alloc 内联、staging 拆分、出货
旗八段无语料退化。新增 5 例：pure_c/core_c/loadstore_c/
stack_c match；core_prelude_ondemand mismatch（解释器
未知 extern printf exit 1 / C 输出 v=5050 exit 0，
prelude 段已登记：解释器不实现 printf、手算核期望，
非 emit_c 缺陷）。pty_src 本扫 match（时序 flaky 未
显形，登记不变）。edsign_src 仍 timeout，同
resweep4-13 负载波动。timeout 9 例与旧扫同集。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep13 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名 sa_ts_p）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep13，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_opt_combo_resweep14：一程序钉
优化期三臂回读（alloc/store/load 和 42、esc_html
len 9 字节 38/59、libc malloc 存读 7，5 检查打印
ok）；期望先手工核双端 ok exit 0（cc pedantic 仅
esc_html cap 未用参数既有警告）。既有各段探针钉细形，
本探针补语料形回读。

- fail-before 证据为 resweep13 首扫读数本身（match 93 /
  mismatch 0，sweep-prev-resweep13.jsonl 在盘）；本扫
  旧集零转化，探针在基线即 pass，checkpoint 提交入
  test_sci。
- pass-after 全量首轮被 runtime 重启打断（697 行登记
  重跑），复跑 **761 passed; 0 failed; 0 skipped**，
  无失败名（总例 761 = 基线 760 + 新探针）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c 未动）。

## 残差

- 优化五项语料面已关（零反向退化；pty_src 时序
  flaky 本扫未显形，登记不变）；recv/read cap
  sentinel 待 muse 新裁不变（63269 不变），const
  recv 目标定价登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例（edsign 负载波动 + server/m/httpfetch/
  httpasync/rsaoaep/rsakeygen 等网络/慢）；非 emit_c 缺陷。
- 未知指针洞（provenance A+F 已落、B 暂缓）、
  AGENTS.md deferred、emit_asm 分叉等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
