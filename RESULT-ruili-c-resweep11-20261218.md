# RESULT ruili-c examples/corpus resweep11 (2026-12-18)

基线：`ruili-c` 头 `99180bd83a0aa9c40982c514954d7657daff2878`
（已推送远程，全量 736 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。

## 口径

同前十次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（188 例，
resweep10 首扫 match 93 / mismatch 0）备份
`sweep-prev-resweep10.jsonl`，按程序 hash 对照。语料集合
188 例，hash 集差为空：resweep10 combo 探针与 out_begin
段 `core_out_begin_alias` 均为 `prelude ^` 变量拼接形，
sweep 抽取规则跳过变量拼接链片段，未入扫集；本段 combo
探针同形，扫描后入 test_sci，下扫亦不入集。口径未变。

## 新旧分类对照（188 例，首扫）

| 类 | 旧 (resweep10 首扫) | 新 (首扫) | 说明 |
|---|---|---|---|
| match | 93 | **92** | pty_src 时序 flaky，见下 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 56 | 56 | 未变 |
| timeout | 9 | 9 | 同集 |
| mismatch / cc_fail | 0 / 0 | **1 / 0** | 唯一 pty_src |

逐 hash 转化 **1 例**：pty_src match→mismatch（解释器
ok exit 0 / C err exit 1）。手工复跑双端 3× 均 ok
exit 0，时序 flaky 跨 resweep 复现（resweep3/5 亦
显形），非 out_begin 别名段退化；首扫口径如实登记
mismatch 1，不以复跑改写首扫。余 187 例零转化，
无反向退化：out_begin 同块别名段（base64url enc/dec
别名快照）无语料反向退化。edsign_src 仍 timeout
（解释器超时 / C 0），同 resweep4-10 负载波动。
timeout 9 例与旧扫同集（edsign/httpasync/httpfetch/m/
rsakeygen/rsaoaep/server_src x3）。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep10 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名 sa_ts_p）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep10，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_alias_combo_resweep11：一程序
钉三臂回读（encode in==out byte0 = 97、byte15 = 104、
olen = 16；encode out_len==data out byte0 = 97、
data i64 = 16；decode in==out byte0 = 104、
byte11 = 33，10 检查打印 ok）；期望先手工核双端
（解释器 ok exit 0 / build-c + cc
`-std=c99 -pedantic-errors -Wall -Wextra` ok exit 0；
初版 cnt 期望误计 9 双端同 err，修正 10 后双端 ok，
如实登记）。既有 core_out_begin_alias 钉 30 检查，
本探针补语料形回读。

- fail-before 证据为 resweep10 首扫读数本身（match 93 /
  mismatch 0，sweep-prev-resweep10.jsonl 在盘）；本段
  无语料转化（pty flaky 除外），探针在基线即 pass，
  checkpoint 提交入 test_sci。
- pass-after 全量首跑 735 passed; 2 failed（tail 截断
  失败名未捕获，如实登记），复跑 **736 passed; 1 failed;
  0 skipped**，唯一 `tls server asm 1302 mtls openssl`
  预存 flaky，无新失败名（总例 737 = 基线 736 + 新探针）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c 未动）。

## 残差

- out_begin 别名语料面已关（零真转化；pty_src 时序
  flaky 首扫 mismatch 1，复跑双端 ok，登记不变）；
  recv/read cap sentinel 待 muse 新裁不变（63269
  不变），const recv 目标定价登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例（edsign 负载波动 + server/m/httpfetch/
  httpasync/rsaoaep/rsakeygen 等网络/慢）；非 emit_c 缺陷。
- 未知指针洞（provenance）、abort-vs-sentinel、
  AGENTS.md deferred、emit_asm 分叉等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
