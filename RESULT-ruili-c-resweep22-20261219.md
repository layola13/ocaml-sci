# RESULT ruili-c examples/corpus resweep22 (2026-12-19)

基线：`ruili-c` 头 `61dcf0012ddd36eee307f114d2a47640f938c7b7`
（已推送远程，全量 849 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十一次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（227 例，
resweep21 首扫 match 116 / mismatch 1 / buildc_fail 0）备份
`sweep-prev-resweep21.jsonl`（sweep/ 内），按程序 hash
对照。本扫 230 例：resweep21 后 printf 子集段新增
expect_run 探针 1 例与 check 内 loud 字符串碎片 2 例入集；
本段 combo 为 `prelude ^` 形，下扫不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep21, 227) | 新 (230) | 说明 |
|---|---|---|---|
| match | 116 | **116** | prelude/core_c 转入，panic/pty 转出 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 9 | 9 | core_c 转出、panic 转入 |
| mismatch / cc_fail | 1 / 0 | **4 / 0** | 新增 3 例 printf 形 + pty flaky |
| buildc_fail | 0 | **0** | 未变 |

旧 227 例消失 0；新增 3 例全 mismatch（下节）；
逐 hash 转化 4 例：core_prelude_ondemand mismatch ->
match（printf 子集落地，解释器未知 extern printf
exit 1 转双端 v=5050 exit 0，resweep21 唯一 mismatch
关闭）；core_c timeout -> match（负载 flaky 转回）；
panic direct form match -> timeout（C 5s 超时，手工
单跑 C rc165 panic 1701 即时，负载 flaky，非退化）；
pty_src match -> mismatch（C exit 1 err，手工单跑
3/3 ok exit 0，时序 flaky）。无其他转化。timeout
其余 8 例同旧集（含 at-cap 例）。

## 新增 3 例 mismatch 定性

- interp printf subset（94b966b8eb）：解释器 exit 0
  全输出，C segfault 无输出。手工删 fflush 调用形
  双端逐字节一致 exit 0——唯一因是探针
  `fflush(&STR)` 假指针：解释器 fflush 忽略参数
  返 0，glibc fflush(非 FILE*) 为 UB segfault。
  探针形分叉，非 emit_c 缺陷；建议后续段探针改
  fflush 空指针形或登记保形，本段不改探针。
- interp printf %n/unknown loud 碎片 2 例
  （c37f02ce62 / e5037fc6e9）：check 内 loud 字符串
  被抽为独立程序。%n 形解释器响亮拒 exit 1，C
  printf %n 写地址 0 segfault；%q 形解释器响亮拒
  exit 1，C 印 % exit 0。解释器严于 libc，安全侧
  分叉，已登记口径（%n/未知转换响亮拒）。

合法程序无静默错值；3 例均为探针形/安全侧分叉。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep21 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep21，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep22：一程序钉 printf
子集段后语料形（repeat:65536 首/中/末字节 74、尾
NUL 字节 0、小 repeat:6 字节 75、utf8 const 字节
76，6 检查后 printf v=5050 s=hi 再打印 ok）；期望
先手工核双端 v=5050 s=hi / ok exit 0。既有各段探针
钉细形，本探针补语料形回读。

- fail-before 证据为 resweep21 首扫读数本身（match 116 /
  mismatch 1，sweep-prev-resweep21.jsonl 在盘）；探针
  在基线即 pass，checkpoint 提交入 test_sci。
- pass-after 全量 **850 passed; 0 failed; 0 skipped**，
  无失败名（总例 850 = 基线 849 + 新探针；tls/pty
  flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）-> 本
RESULT。无代码改动（emit_c/emit_asm/flattener 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- printf 探针 fflush 假指针形待后续段改形或登记；
  fprintf/snprintf 子集、asm stub 三端一致另段定价。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 9 例（panic/at-cap 负载 flaky + server/m/
  httpfetch/httpasync/rsakeygen 等网络/慢）；pty
  时序 flaky；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
