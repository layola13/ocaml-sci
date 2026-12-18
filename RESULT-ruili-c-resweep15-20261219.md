# RESULT ruili-c examples/corpus resweep15 (2026-12-19)

基线：`ruili-c` 头 `3c68daa19e4488ae68eb17fa824fd923946c4401`
（已推送远程，全量 797 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前十四次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（193 例，
resweep14 首扫 match 97 / mismatch 1）备份
`sweep-prev-resweep14.jsonl`，按程序 hash 对照。本扫
211 例：resweep14 后新增探针中非变量拼接形 18 例入集
（flattener 多词六形 emit_reject、单 token/引号对照、
bytes_into 五参、narrow_core_c 及 cases/m 形 match）；
其余新例（runtime override 头 emit-text、emit_asm 五段
asm e2e 形）未入集；本段 combo 为 `prelude ^` 形，
下扫亦不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep14, 193) | 新 (211) | 说明 |
|---|---|---|---|
| match | 97 | **109** | 新增 12 例 match |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 56 | 62 | 新增多词六形 |
| timeout | 9 | 9 | 同集 |
| mismatch / cc_fail | 1 / 0 | **1 / 0** | printf 形未变 |

逐 hash 转化 **0 例**（旧 193 例类全同，消失 0），无
反向退化：partial override 评估、runtime override 头、
flattener/bytes_into 评估与实现、emit_asm 分叉评估及
into/sdiv/zext/atomic/printf 五段无语料退化。新增
18 例：match 12（cases 七形、m、narrow_core_c、quoted
multiword text、sa_fmt_bytes_into five-arg、single-token
dotted text），emit_reject 6（forbidden multiword
alloc size/infix/op operand/return/store value/typo op，
flattener C 多词 trap 响亮拒绝，双端同拒）。mismatch
1 例仍 core_prelude_ondemand（解释器未知 extern printf
exit 1 / C 输出 v=5050 exit 0，已登记非 emit_c 缺陷）。
timeout 9 例与旧扫同集（edsign/httpasync/httpfetch/m/
rsakeygen/rsaoaep/server×3）。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep14 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名 sa_ts_p）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep14，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep15：一程序钉
resweep14 后三臂回读（bytes_into 五参 cap2 need 5
字节 104 守卫 88、u8 add zext widen 300、sdiv
-7/2 = -3，5 检查打印 ok）；期望先手工核双端
ok exit 0。既有各段探针钉细形，本探针补语料形回读。

- fail-before 证据为 resweep14 首扫读数本身（match 97 /
  mismatch 1，sweep-prev-resweep14.jsonl 在盘）；本扫
  旧集零转化，探针在基线即 pass，checkpoint 提交入
  test_sci。
- pass-after 全量 **798 passed; 0 failed; 0 skipped**，
  无失败名（总例 798 = 基线 797 + 新探针）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c 未动）。

## 残差

- emit_asm 五项语料面已关（零反向退化）；recv/read cap
  sentinel 待 muse 新裁不变（63269 不变），const
  recv 目标定价登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 9 例（edsign 负载波动 + server/m/httpfetch/
  httpasync/rsaoaep/rsakeygen 等网络/慢）；非 emit_c 缺陷。
- 未知指针洞（provenance A+F 已落、B 暂缓）、
  AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
