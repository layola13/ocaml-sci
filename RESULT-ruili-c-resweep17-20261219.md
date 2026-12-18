# RESULT ruili-c examples/corpus resweep17 (2026-12-19)

基线：`ruili-c` 头 `06399500977d98a26479eb00bf6c41e8bf601d93`
（已推送远程，全量 824 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前十六次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（216 例，
resweep16 首扫 match 113 / mismatch 1）备份
`sweep-prev-resweep16.jsonl`（sweep/ 内），按程序 hash
对照。本扫 222 例：resweep16 后 repeat A 段新增探针
6 例入集（count0/normal 两形 match、四形 forbidden
emit_reject）；repeat 评估 RESULT 无新程序；本段 combo
为 `prelude ^` 形，下扫亦不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep16, 216) | 新 (222) | 说明 |
|---|---|---|---|
| match | 113 | **116** | 新增 2 + timeout 转入 2 - pty 转出 1 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 63 | 67 | 新增 repeat 四形 |
| timeout | 9 | 7 | edsign/rsaoaep 转 match |
| mismatch / cc_fail | 1 / 0 | **2 / 0** | pty 时序 flaky 1 |

逐 hash 转化 3 例（旧 216 例消失 0）：edsign_src、
rsaoaep_src timeout -> match（负载波动，旧扫解释器
timeout、C exit 0；本扫双端 exit 0 同输出），pty_src
match -> mismatch（解释器 ok exit 0 / C err exit 1；
手工同程序双端复跑 5/5 均 ok exit 0，pty 时序
flaky，非 emit_c 退化）。无代码面反向退化：repeat
评估、repeat A 两段语料面即新增 6 例（match 2：
repeat count0 byte255、repeat normal；emit_reject 4：
neg count / byte 300 / byte neg / byte 0x100，
ForbiddenSyntax 双端同拒，文案 repeat count/byte
范围）。mismatch 另一例仍 core_prelude_ondemand
（解释器未知 extern printf exit 1 / C 输出 v=5050
exit 0，已登记非 emit_c 缺陷）。timeout 7 例为旧集
子集（httpfetch/httpasync/m/rsakeygen/server×3）。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep16 逐名相同
（消失 0、新增 0）：sa_std_tls 18、sa_std_ssh 17、
sa_ts 6（含 c_err 截断伪名 sa_ts_p）、sa_keyring 4、
sa_std_dtls 4、sa_std_ws 4、sa_std_http2 2、
sa_std_quic 1、模板名 sa_std_missing_fallible 1——
全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep16，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep17：一程序钉
repeat A 后 repeat const 回读（repeat:3 'A' 字节 65、
尾 NUL 字节 0、repeat:0 of 255 空 NUL 字节 0、
repeat:2 of 255 字节 255、repeat:1 of 0x41 字节
65，5 检查打印 ok）；期望先手工核双端 ok exit 0。
既有各段探针钉细形，本探针补语料形回读。

- fail-before 证据为 resweep16 首扫读数本身（match 113 /
  mismatch 1，sweep-prev-resweep16.jsonl 在盘）；探针
  在基线即 pass，checkpoint 提交入 test_sci（首轮
  全量 combo 因本地 prelude 无 ERR_MSG 漏定义
  UnknownRegister 824/1，补定义 amend 后复跑）。
- pass-after 全量 **824 passed; 1 failed; 0 skipped**，
  唯一 `tls server asm 1302 mtls openssl` 预存 flaky，
  无新失败名（总例 825 = 基线 824 + 新探针）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c/emit_asm/flattener 未动）。

## 残差

- merge A、unknown B、repeat count 上限/C 展开待
  muse 裁；recv/read cap sentinel 待 muse 新裁不变
  （63269 不变），const recv 目标定价登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。
- timeout 7 例（server/m/httpfetch/httpasync/
  rsakeygen 等网络/慢）；pty 时序 flaky；非 emit_c
  缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
