# RESULT ruili-c examples/corpus resweep13 (2026-12-18)

基线：`ruili-c` 头 `f327f14a63c6df81718cd0f0e430c9a7d9ccce2b`
（已推送远程，全量 746 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。

## 口径

同前十二次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（188 例，
resweep12 首扫 match 92 / mismatch 1 pty flaky）备份
`sweep-prev-resweep12.jsonl`，按程序 hash 对照。语料集合
188 例，hash 集差为空：resweep12 combo 探针与 hybrid 段
新例均为 `prelude ^` 变量拼接形，sweep 抽取规则跳过
变量拼接链片段，未入扫集；本段 combo 探针同形，扫描后
入 test_sci，下扫亦不入集。口径未变。

## 新旧分类对照（188 例，首扫）

| 类 | 旧 (resweep12 首扫) | 新 (首扫) | 说明 |
|---|---|---|---|
| match | 92 | **93** | pty_src 回 match |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 56 | 56 | 未变 |
| timeout | 9 | 9 | 同集 |
| mismatch / cc_fail | 1 / 0 | **0 / 0** | pty flaky 未显形 |

逐 hash 转化 **1 例**：pty_src mismatch→match（时序
flaky 本扫未显形，resweep3/5/11/12 显形、手工复跑
双端 ok，登记不变），无反向退化：fd/parse_float 镜像
+ abort C hybrid 两段无语料退化（未知/arity exit(1)
未使 match_stub/stub_surface 退化，已裁族 sentinel
保类）。edsign_src 仍 timeout（解释器超时 / C 0），同
resweep4-12 负载波动。timeout 9 例与旧扫同集
（edsign/httpasync/httpfetch/m/rsakeygen/rsaoaep/
server_src x3）。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep12 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名 sa_ts_p）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep12，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_hybrid_combo_resweep13：一程序
钉三臂回读（fd trio 常数 3/3/0、parse_float "1.5"
= 1.5、hybrid 已裁族哨兵和 72，5 检查打印 ok）；
期望先手工核（fd/parse 臂解释器 ok exit 0；整 combo
build-c + cc `-std=c99 -pedantic-errors -Wall -Wextra`
ok exit 0；已裁名解释器成功形，哨兵分叉是已裁强符号
路线，不声称整探针干净差分）。既有 hybrid 五例 +
core_fd_parse_float 38 检查钉细形，本探针补语料形
回读。

- fail-before 证据为 resweep12 首扫读数本身（match 92 /
  mismatch 1，sweep-prev-resweep12.jsonl 在盘）；本段
  唯一转化 pty flaky 回 match，探针在基线即 pass，
  checkpoint 提交入 test_sci。
- pass-after 全量 **746 passed; 1 failed; 0 skipped**，
  唯一 `tls server asm 1302 mtls openssl` 预存 flaky，
  无新失败名（总例 747 = 基线 746 + 新探针）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c 未动）。

## 残差

- hybrid 语料面已关（零反向退化；pty_src 时序 flaky
  本扫未显形，登记不变）；recv/read cap sentinel 待
  muse 新裁不变（63269 不变），const recv 目标定价
  登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例（edsign 负载波动 + server/m/httpfetch/
  httpasync/rsaoaep/rsakeygen 等网络/慢）；非 emit_c 缺陷。
- 未知指针洞（provenance）、AGENTS.md deferred、
  emit_asm 分叉等前段残差未变；abort-vs-sentinel 已
  按 muse 63932 C hybrid 落地。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
