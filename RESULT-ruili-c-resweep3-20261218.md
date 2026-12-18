# RESULT ruili-c examples/corpus 重扫收口 (2026-12-18, 全族扩面后)

基线：`ruili-c` 头 `f323bf965d21f4b9edd1ae10becf927841006a47`
（已推送远程，剩余 stub 仅已裁不镜像集），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。
全量基线 666 passed; 0 failed。

## 口径

同前两次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（187 例）
备份 `sweep-prev-resweep2.jsonl`，按程序 hash 对照。

语料集合与上次**完全相同 187 例**（hash 集差为空）：F 类
九段 + IO backbone + tui/term/pty 新增探针均用变量拼接
prelude，抽取器按既定口径跳过，未入扫。口径未变。

## 新旧分类对照（187 例，修复后终扫）

| 类 | 旧 (resweep2) | 新 | 说明 |
|---|---|---|---|
| match | 59 | **90** | +28 stub_surface、+3 match_stub 转化 |
| match_stub | 21 | 18 | 3 转 match（gate/test_dns/malformed） |
| stub_surface | 42 | **13** | 28 转 match、1 转 mismatch（模板例） |
| emit_reject | 56 | 56 | 未变 |
| timeout | 9 | 9 | 同 9 例集合 |
| mismatch / cc_fail | 0 / 0 | **1 / 0** | 1 例模板碎片，见下 |

转化 31 例为 F 类纯序九段 + fs/process/net/http/tui
整族扩面的直接结果，无一例反向退化（match/match_stub
无一例跌出）。

首扫 mismatch 3 例，逐例最小复现后修 2、登记 1：

- **bogus_src（已修）**：`sa_time_parse_iso` 解释器每臂
  `finish_std` 写 std last-error 状态，C helper 只返码
  不写。finish_std 七名审计（addr_format/reverse_lookup/
  time_buffer_free/sleep_ms/sleep_ns/utc_now/parse_iso）
  仅此一名缺写。修复：arm 包 `sa_cx_finish_std(...)`，
  standalone last-error 状态块发射条件扩至 parse_iso
  声明（parse_iso 单独声明程序亦链接，手工核）。
  探针 core_time_parse_iso_last_error（9 检查）。
- **httpsrvws_src（已修，首扫 stub_surface）**：v1
  `sa_http_server_websocket_write` 为 4 参形（v2 加
  out_written），core arm 要求 n >= 5，v1 形回落弱
  stub。修复：arm 放宽 n >= 4，缺 out 参传 0（helper
  v1 臂不读 out）。探针 core_http_server_ws_write_v1。
- **pty_src（波动）**：首扫 mismatch（interp ok / C err），
  手工双端复跑均 ok，pty poll 时序波动，终扫 match。
- **missing（登记未修）**：模板碎片例，`%s`/`%d` 未替换，
  path_len 实参为字符串字面指针值（巨大长度）。
  解释器 bytes_of_ptr 越界捕获返 6；C canonicalize
  memchr/malloc 巨大长度段错误。属既有超大正长度/
  小缓冲 over-read 类 + 抽取模板伪例，登记不修。

## 剩余 stub 面

终扫 stub 诊断 distinct **58 名**（旧 167，-109；含
c_err 截断伪名 sa_ts_p、模板名 sa_std_missing_fallible）。
前缀分布：sa_std_tls 18、sa_std_ssh 17、sa_ts 6、
sa_keyring 4、sa_std_dtls 4、sa_std_ws 4、
sa_std_http2 2、sa_std_quic 1——全是 muse 已裁
强符号/不镜像集（tls/ssh/quic 组/db、ts、keyring、
C 类）。唯一例外 **sa_esc_html**（peer_src，纯函数
HTML 转义，F 盘点分区未收）登记为候选小段，未擅自
扩面。

stub_surface 13 例：tls/tlssrvctx/wsclient/h2pure/
http2settings（段错误，哨兵解引用，诊断响亮在先）/
probe×5/peer/small/src（段错误）——全在已裁不镜像面。

## 探针与全量

新增 2 例探针（期望先经解释器核实，手工 build-c
-pedantic-errors 双 ok）：core_time_parse_iso_last_error
（9 检查）、core_http_server_ws_write_v1（坏句柄返 2）。

- fail-before 全量：**666 passed; 1 failed**（新探针
  parse_iso 例；ws_write 例 checkpoint 后补入，独立
  差分 fail-before 实测弱 stub err）。
- pass-after 全量：**668 passed; 0 failed; 0 skipped**，
  无新失败名。
- 终扫复跑：match 90、mismatch 1（missing 模板例）、
  cc_fail 0。

提交链：checkpoint `3e5d9f7`（两探针入 test_sci）→
实现 `963009b`（emit_c.ml +16/-7）→ 本 RESULT。

## 残差

- missing 模板例超大长度段错误（over-read 类既有登记）。
- sa_esc_html 纯函数一名未扩面，候选小段待 muse 裁。
- 剩余 stub 58 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例同上次（server×3、m 双侧超时，
  httpfetch/httpasync/rsaoaep/rsakeygen/edsign 解释器
  等网络/慢/负载波动）；非 emit_c 缺陷。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉、json 空 key 崩溃对齐、sleep_ms strict
  C99 no-op 等前段残差未变。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
