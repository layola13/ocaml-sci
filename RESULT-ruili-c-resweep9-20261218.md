# RESULT ruili-c examples/corpus resweep9 (2026-12-18)

基线：`ruili-c` 头 `2a9b52e43857039f9e9a6f77555522e944a5bfde`
（已推送远程，全量 729 passed; 1 failed pty flaky），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。

## 口径

同前八次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（188 例，
resweep8 首扫 match 93 / mismatch 0）备份
`sweep-prev-resweep8.jsonl`，按程序 hash 对照。语料集合
188 例，hash 集差为空（json 空 key 评估/A+ 两段探针
`core_json_empty_key_order` 与 resweep8 同集口径内，
本段 combo 探针在扫描后入 test_sci，下扫入集）。
口径未变。

## 新旧分类对照（188 例，首扫）

| 类 | 旧 (resweep8 首扫) | 新 (首扫) | 说明 |
|---|---|---|---|
| match | 93 | **93** | 未变 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 56 | 56 | 未变 |
| timeout | 9 | 9 | 同集 |
| mismatch / cc_fail | 0 / 0 | **0 / 0** | 未变 |

逐 hash 转化 **0 例**，无反向退化：json 空 key 评估段
（无代码改动）+ A+ 检查次序段（handle/kind 先查返 2、
空 key 码值保 3，muse 63522 裁 A+ 码值 3）无语料
反向退化。pty_src 本扫 match（时序 flaky 未显形）；
edsign_src 仍 timeout（解释器超时 / C 0），同
resweep4-8 负载波动。timeout 9 例与旧扫同集
（edsign/httpasync/httpfetch/m/rsakeygen/rsaoaep/
server_src x3）。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep8 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名 sa_ts_p）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep8，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_json_order_combo_resweep9：一程序
钉四臂回读（坏 handle get_bool 空 key = 2、array root
get_i64 空 key = 2、klen -1 空 key 查找 bool = 0 值 1、
正常 i64 = 42，6 检查打印 ok）；期望先手工核双端
（解释器 ok exit 0 / build-c + cc
`-std=c99 -pedantic-errors -Wall -Wextra` ok exit 0，
json get 臂预存 maybe-uninitialized 警告同前段登记）。
既有 core_json_empty_key_order 钉 12 检查，本探针补
语料形回读。

- fail-before 证据为 resweep8 首扫读数本身（match 93 /
  mismatch 0，sweep-prev-resweep8.jsonl 在盘）；本段
  无语料转化，探针在基线即 pass，checkpoint 提交入
  test_sci。
- pass-after 全量 **731 passed; 0 failed; 0 skipped**，
  无失败名（总例 731 = 基线 730 + 新探针；基线
  729/1 唯一 asm e2e pty 预存 flaky 本轮未显形）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c 未动）。

## 残差

- json 空 key 次序分叉语料面已关（零转化、mismatch 0）；
  object 空 key 解释器未捕获崩 vs C 返 3 分叉登记不变
  （muse 63522 裁 A+ 码值 3）；recv/read cap sentinel
  待 muse 新裁不变（63269 不变）。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例（edsign 负载波动 + server/m/httpfetch/
  httpasync/rsaoaep/rsakeygen 等网络/慢）；非 emit_c 缺陷。
- pty_src 时序 flaky 跨 resweep 复现，本扫未显形，
  登记不变。
- 未知指针洞（provenance）、abort-vs-sentinel、
  AGENTS.md deferred、emit_asm 分叉等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
