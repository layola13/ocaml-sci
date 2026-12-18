# RESULT ruili-c examples/corpus resweep18 (2026-12-19)

基线：`ruili-c` 头 `507db5719176aa7f2187e5105303add5556836dd`
（已推送远程，全量 840 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前十七次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（222 例，
resweep17 首扫 match 116 / mismatch 2）备份
`sweep-prev-resweep17.jsonl`（sweep/ 内），按程序 hash
对照。本扫 226 例：resweep17 后 merge A、repeat 上限
两段新增探针入集 4 例（见下）；残差总览评估无新程序；
本段 combo 为 `prelude ^` 形，下扫亦不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep17, 222) | 新 (226) | 说明 |
|---|---|---|---|
| match | 116 | **115** | edsign build-c timeout 转出 1 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 67 | 70 | 新增 3（见下） |
| timeout | 7 | 7 | 同集 |
| mismatch / cc_fail | 2 / 0 | **2 / 0** | pty flaky + printf 登记形 |
| buildc_fail | 0 | **2** | build-c 5s timeout 两例 |

逐 hash 转化 1 例（旧 222 例消失 0）：edsign_src
match -> buildc_fail，build-c 5s timeout；手工复跑
build-c 0.015s 完成，负载 timeout flaky，非退化。
新增 4 例：emit_reject 3（forbidden repeat count
over cap / huge、asm merge zext width conflict，
双端同拒响亮）、buildc_fail 1（repeat count at cap，
合法 1 GiB repeat，解释器 exit 0，build-c 展开
5s timeout——C 展开资源面残差实证，repeat 上限段
已登记根治待裁）。无代码面反向退化：merge A、
repeat 上限两段语料面即新增 4 例。mismatch 两例
同 resweep17：pty_src（解释器 ok exit 0 / C err
exit 1；手工同程序双端复跑 5/5 均 ok exit 0，pty
时序 flaky）、core_prelude_ondemand（解释器未知
extern printf exit 1 / C 输出 v=5050 exit 0，已登记
非 emit_c 缺陷）。timeout 7 例同旧集。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep17 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名 sa_ts_p）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep17，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep18：一程序钉
merge A 同类臂 + repeat 回读（merge div 无符号
宽度双臂、merge zext 同宽、repeat:4 字节 66、
尾 NUL 字节 0，5 检查打印 ok）；期望先手工核
双端 ok exit 0。既有各段探针钉细形，本探针补
语料形回读。

- fail-before 证据为 resweep17 首扫读数本身（match 116 /
  mismatch 2，sweep-prev-resweep17.jsonl 在盘）；探针
  在基线即 pass，checkpoint 提交入 test_sci。
- pass-after 全量 **840 passed; 1 failed; 0 skipped**，
  唯一 `tls server asm 1302 mtls openssl` 预存 flaky，
  无新失败名（总例 841 = 基线 840 + 新探针）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c/emit_asm/flattener 未动）。

## 残差

- unknown B、repeat C 展开根治、AGENTS B 待 muse
  裁；recv/read cap sentinel 待 muse 新裁不变
  （63269 不变），const recv 目标定价登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 7 例（server/m/httpfetch/httpasync/
  rsakeygen 等网络/慢）；pty 时序 flaky；edsign
  build-c 负载 timeout；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
