# RESULT ruili-c examples/corpus resweep8 (2026-12-18)

基线：`ruili-c` 头 `df61c6fab8fafb640418fe14ecef1ceaaf6a3941`
（已推送远程，全量 728 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。

## 口径

同前七次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（187 例，
resweep7 首扫 match 92 / mismatch 0）备份
`sweep-prev-resweep7.jsonl`，按程序 hash 对照。语料集合
188 例：窄声明段探针 `core_narrow_decl_builtin_len_panic`
新入扫（+1），其余 187 例 hash 集差为空。口径未变。

## 新旧分类对照（188 例，首扫）

| 类 | 旧 (resweep7 首扫) | 新 (首扫) | 说明 |
|---|---|---|---|
| match | 92 | **93** | +1 新入扫窄声明探针 match |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 56 | 56 | 未变 |
| timeout | 9 | 9 | 同集 |
| mismatch / cc_fail | 0 / 0 | **0 / 0** | 未变 |

逐 hash 转化 **0 例**，无反向退化：窄声明截断对齐段
（core/builtin 全槽）无语料反向退化，新入扫探针
双端 panic 229 match。pty_src 本扫 match（时序
flaky 未显形）；edsign_src 仍 timeout（解释器超时 /
C 0），同 resweep4-7 负载波动。timeout 9 例与旧扫
同集（edsign/httpasync/httpfetch/m/rsakeygen/rsaoaep/
server_src x3）。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep7 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名 sa_ts_p）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep7，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_narrow_combo_resweep8：一程序
钉三臂回读（fmt base i32 2^32+16 十进制字节 50、
buffer_len 返回 i8 = 200、sha256 len u16 65539
摘要字节 254，4 检查打印 ok）；期望先手工核双端
（解释器 ok exit 0 / build-c + cc
`-std=c99 -pedantic-errors -Wall -Wextra` ok exit 0）。
既有 core_narrow_decl_truncation 钉 8 检查，本
探针补语料形回读。

- fail-before 证据为 resweep7 首扫读数本身（match 92 /
  mismatch 0，sweep-prev-resweep7.jsonl 在盘）；本段
  无语料转化，探针在基线即 pass，checkpoint 提交入
  test_sci。
- pass-after 全量首跑 727 passed; 2 failed
  （`emit_c core_http_client` + `tls server asm 1302
  mtls openssl`），复跑 **728 passed; 1 failed;
  0 skipped**，唯一 tls mtls 预存 flaky，
  core_http_client 复跑 ok（flaky），无新失败名；
  新探针 ok（总例 729 = 基线 728 + 1）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c 未动）。

## 残差

- 窄声明截断分叉语料面已关（零转化、mismatch 0）；
  recv/read cap sentinel 待 muse 新裁不变（63269
  不变）。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例（edsign 负载波动 + server/m/httpfetch/
  httpasync/rsaoaep/rsakeygen 等网络/慢）；非 emit_c 缺陷。
- pty_src 时序 flaky 跨 resweep 复现，本扫未显形，
  登记不变。
- 未知指针洞（provenance）、abort-vs-sentinel、
  AGENTS.md deferred、emit_asm 分叉、json 空 key 等
  前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
