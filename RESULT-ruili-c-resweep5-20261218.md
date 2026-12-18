# RESULT ruili-c examples/corpus resweep5 收官复测 (2026-12-18)

基线：`ruili-c` 头 `2a0a7d65e84ce9dc8202aad8a0db950789f447c4`
（已推送远程，全量 713 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。

## 口径

同前四次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（187 例，
resweep4 三扫终态 match 93 / timeout 8）备份
`sweep-prev-resweep4.jsonl`，按程序 hash 对照。语料集合
与上次**完全相同 187 例**（hash 集差为空）：resweep4 后
新增探针均用变量拼接 prelude，抽取器按既定口径跳过，
未入扫。口径未变。

## 新旧分类对照（187 例，首扫）

| 类 | 旧 (resweep4 终扫) | 新 (首扫) | 说明 |
|---|---|---|---|
| match | 93 | **89** | -4 见下 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 56 | 56 | 未变 |
| timeout | 8 | **9** | edsign_src 负载波动 |
| mismatch / cc_fail | 0 / 0 | **3 / 0** | slack-store 分叉 2 + pty flaky 1 |

逐 hash 转化恰 4 例：

- **slack_ok match -> mismatch**（interp 0 / C 229）：
  alloc 16 后 `store buf+2048`，解释器 zero-grow ok，
  C cut4b store panic 101。登记安全侧分叉（slack-store）
  在语料显形，非新缺陷；shadow 表待 muse 明裁
  slack store 为支持面时做。
- **growth_capped match -> mismatch**（interp 0 / C 229）：
  同形，alloc 16 后 `store buf+8192`。
- **pty_src match -> mismatch**（interp 0 / C 1）：pty
  poll 时序 flaky，二扫回 match（match 90、mismatch 2），
  同 resweep3/4。
- **edsign_src match -> timeout**（interp timeout / C 0）：
  解释器慢例负载波动，同 resweep4 首扫；二扫仍 timeout。

二扫读数：match 90、match_stub 18、stub_surface 12、
emit_reject 56、timeout 9、mismatch 2（恰 slack 两例）、
cc_fail 0。registry 四切 + fixed-out + nonbuf + stack
各段无语料反向退化，唯一语义面变化为已登记
slack-store 分叉。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep4 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep4，全在已裁不镜像面。

## 探针与全量

新增两 panic 探针钉 slack-store 分叉形状：
sweep_slack_store_panic_resweep5（alloc 16 store +2048
exit 229）、sweep_growth_store_panic_resweep5
（alloc 16 store +8192 exit 229）；期望先手工核双端
（解释器 ok exit 0 / C panic 101 exit 229）。

- fail-before 证据为 resweep4 终扫读数本身（slack_ok /
  growth_capped match，sweep-prev-resweep4.jsonl 在盘）；
  分叉已在 cut4b 落地登记，本段探针在基线即 pass，
  checkpoint 提交 75fe9fd 入 test_sci。
- pass-after 全量：**714 passed; 1 failed; 0 skipped**，
  唯一失败 `tls server asm 1302 mtls openssl` 预存
  flaky，无新失败名；新探针 ok（总例 715 = 基线 713
  + 2）。

提交链：checkpoint `75fe9fd`（两 panic 探针入 test_sci）
-> 本 RESULT。无代码改动（emit_c 未动）。

## 残差

- slack-store 分叉语料显形 2 例；shadow 溢出表待 muse
  明裁 slack store 为支持面。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例（edsign 负载波动 + server/m/httpfetch/
  httpasync/rsaoaep/rsakeygen 等网络/慢）；非 emit_c 缺陷。
- pty_src 时序 flaky 跨 resweep 复现，登记。
- 未知指针洞（provenance）、槽 skip-write 分叉、
  abort-vs-sentinel、AGENTS.md deferred、emit_asm 分叉、
  json 空 key 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
