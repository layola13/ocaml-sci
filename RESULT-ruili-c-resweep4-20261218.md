# RESULT ruili-c examples/corpus resweep4 收口复测 (2026-12-18)

基线：`ruili-c` 头 `25e811bdae9a8ced8b3f124d6e44718330cd92d4`
（已推送远程，全量 678 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。

## 口径

同前三次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（187 例，
resweep3 终扫）备份 `sweep-prev-resweep3.jsonl`，按程序
hash 对照。语料集合与上次**完全相同 187 例**（hash 集
差为空）：resweep3 后新增探针均用变量拼接 prelude，
抽取器按既定口径跳过，未入扫。口径未变。

## 新旧分类对照（187 例，首扫）

| 类 | 旧 (resweep3) | 新 (首扫) | 说明 |
|---|---|---|---|
| match | 90 | **92** | +1 stub_surface、+1 mismatch 转化 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 13 | **12** | peer_src 转 match |
| emit_reject | 56 | 56 | 未变 |
| timeout | 9 | 9 | 同 9 例集合 |
| mismatch / cc_fail | 1 / 0 | **0 / 0** | missing 转 match |

逐 hash 转化恰 2 例，无反向退化：

- **peer_src stub_surface -> match**：`sa_esc_html` 小段
  （68bf23e）core 镜像后弱桩消失，interp/C 双 ok。
- **missing mismatch -> match**：模板碎片例 path_len
  巨大长度，sleep-overread 段（3c4c1ac）fs 路径 1 MiB
  帽后 C 与解释器同返 6，不再段错误。resweep3 登记
  未修项至此消。

复跑波动登记（非缺陷）：二扫 pty_src match -> mismatch
（interp ok / C err），手工双端各复跑 3 次均 ok，pty
poll 时序 flaky，同 resweep3 首扫；三扫 edsign_src
timeout -> match（match 93、timeout 8），解释器慢例
负载波动。三扫 mismatch/cc_fail 除 pty 波动外均为 0。

## 剩余 stub 面

首扫 stub 诊断 distinct **57 名**（旧 58，-1；唯一消失
sa_esc_html，无新增）。前缀分布：sa_std_tls 18、
sa_std_ssh 17、sa_ts 6（含 c_err 截断伪名）、
sa_keyring 4、sa_std_dtls 4、sa_std_ws 4、
sa_std_http2 2、sa_std_quic 1、模板名
sa_std_missing_fallible 1——全是 muse 已裁强符号/
不镜像集（tls/ssh/quic 组/db、ts、keyring、C 类），
无例外。

stub_surface 12 例：tls/tlssrvctx/wsclient/h2pure/
http2settings/probe×5/small/src——全在已裁不镜像面
（http2settings/src 段错误，哨兵解引用，诊断响亮在先）。

## 探针与全量

新增 combo 探针 sweep_match_combo_resweep4（8 检查，
期望先经解释器核实，手工 build-c -pedantic-errors
双 ok）：一程序钉两转化——esc_html `<a&b>` 转义
15 字节逐点 + canonicalize 2^40 path_len 返 6/out 0。

- fail-before 证据为 resweep3 终扫读数本身（peer_src
  stub_surface、missing mismatch，sweep-prev-resweep3
  .jsonl 在盘）；两修复已在前段落地，本段探针在基线
  即 pass，checkpoint 提交 ab13b1c 入 test_sci。
- pass-after 全量：**678 passed; 1 failed; 0 skipped**，
  唯一失败 `tls server asm 1302 mtls openssl` 预存
  flaky，无新失败名；新探针 ok（总例 679 = 基线 678
  + 1）。

提交链：checkpoint `ab13b1c`（combo 探针入 test_sci）
-> 本 RESULT。无代码改动（emit_c 未动）。

## 残差

- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例同上次（server×3、m 双侧超时，
  httpfetch/httpasync/rsaoaep/rsakeygen/edsign 解释器
  等网络/慢/负载波动）；非 emit_c 缺陷。
- pty_src 时序 flaky 跨 resweep 复现，登记。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。
- sub-cap over-read（allocation registry）、weak stub
  哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉、json 空 key 等前段残差未变。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
