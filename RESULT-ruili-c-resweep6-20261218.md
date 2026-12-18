# RESULT ruili-c examples/corpus resweep6 (2026-12-18)

基线：`ruili-c` 头 `29d7e508118a73183ce95e411b01dd0723c7f1a5`
（已推送远程，全量 722 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。

## 口径

同前五次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（187 例，
resweep5 二扫终态 match 90 / mismatch 2）备份
`sweep-prev-resweep5.jsonl`，按程序 hash 对照。语料集合
与上次**完全相同 187 例**（hash 集差为空）：shadow 表段
新增探针均用变量拼接 prelude，抽取器按既定口径跳过，
未入扫。口径未变。

## 新旧分类对照（187 例，首扫）

| 类 | 旧 (resweep5 二扫) | 新 (首扫) | 说明 |
|---|---|---|---|
| match | 90 | **92** | +2 见下 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 56 | 56 | 未变 |
| timeout | 9 | 9 | 同集（edsign 负载波动仍在） |
| mismatch / cc_fail | 2 / 0 | **0 / 0** | slack 两例转 match |

逐 hash 转化恰 2 例，无反向退化：

- **slack_ok mismatch -> match**（interp 0 / C 0）：
  alloc 16 后 `store buf+2048`，shadow 表段后 C 不再
  panic 101，与解释器 zero-grow 一致。
- **growth_capped mismatch -> match**（interp 0 / C 0）：
  同形，alloc 16 后 `store buf+8192`。

pty_src 本扫 match（时序 flaky 未显形）；edsign_src
仍 timeout（解释器超时 / C 0），同 resweep4/5 负载
波动。timeout 9 例与旧扫同集。memo + shadow 两段
无语料反向退化，resweep5 登记的 slack-store 分叉
语料面已关。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep5 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名 sa_ts_p）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep5，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_slack_combo_resweep6：一程序
钉两臂回读（alloc 16，store +2048 = 7、store +8192
= 1，load 回读和 8 打印 ok）；期望先手工核双端
（解释器 ok exit 0 / build-c + cc
`-std=c99 -pedantic-errors -Wall -Wextra` ok exit 0）。
既有 sweep_slack_store_resweep5 /
sweep_growth_store_resweep5 只钉 store，本探针补回读。

- fail-before 证据为 resweep5 二扫读数本身（slack_ok /
  growth_capped mismatch，sweep-prev-resweep5.jsonl
  在盘）；分叉已在 shadow 表段关闭，本段探针在基线
  即 pass，checkpoint 提交入 test_sci（首版探针漏
  ERR_MSG const 声明，套件 trap UnknownRegister，
  补声明后重跑，如实登记）。
- pass-after 全量：**723 passed; 0 failed; 0 skipped**，
  无新失败名；新探针 ok（总例 723 = 基线 722 + 1）。
  中途两轮读数登记：首轮 721/2（失败名尾部未捕获），
  二轮 722/1（唯一新探针 UnknownRegister，修后三轮
  723/0）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c 未动）。

## 残差

- slack-store 分叉语料面已关（2 例转 match）；
  funnel out sentinel / 槽 skip-write 分叉不变。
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
