# RESULT ruili-c examples/corpus resweep36 (2026-12-19)

基线：`ruili-c` 头 `0a066c9bcb26c57ba7c3579fa113b6d5e419794a`
（已推送远程，全量 896 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前三十五次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（278 例，
resweep35 首扫 match 125 / mismatch 43 / timeout 9）
备份 `sweep-prev-resweep35.jsonl`（sweep/ 内），按程序
hash 对照。本扫 278 例：mkstemp A 段两探针为变量
拼接形不入集，本段 combo 为 `prelude ^` 形不入集。
口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep35, 278) | 新 (278) | 说明 |
|---|---|---|---|
| match | 125 | **128** | 3 例 flaky 转回 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 9 | **7** | -2 负载 flaky 转回 |
| mismatch / cc_fail | 43 / 0 | **42 / 0** | -1 pty flaky 转回 |
| buildc_fail | 0 | **0** | 未变 |

消失 0 例，新增 0 例。逐 hash 转化 3 例，全部
flaky 转回：edsign_src 34efef5fac 与 repeat count
at cap 29755ec96b timeout->match（resweep35 负载
flaky，本扫双端 5s 内完成）；pty_src 6178197065
mismatch->match（时序 flaky，本扫双端一致）。
timeout 余 7 例 = 网络/慢 7（httpfetch/server x3/
m/httpasync/rsakeygen），同 resweep35 旧集，无
负载 flaky 残留。无反向退化。

## mismatch 42 例定性

与 resweep35 逐例相同减 pty_src 转回：

- interp printf %n/unknown loud 碎片 2 例、snprintf
  loud 4 例、file model loud 3 例、file pos loud
  5 例、file rest loud 4 例、sscanf loud 7 例、
  scanf b loud 4 例、fileno loud 5 例、scanf c
  loud 5 例、remove loud 3 例：解释器响亮拒
  exit 1，C 侧真 libc segfault/abort/续跑。解释器
  严于 libc，安全侧分叉，同 resweep22-35 登记。

合法程序无静默错值；42 例全安全侧分叉，本扫
无 flaky mismatch。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep35 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep35，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep36：一程序钉
mkstemp A 后语料形（repeat:402653184 首/中/末字节
100、尾 NUL 字节 0、小 repeat:20 字节 89、utf8 const
字节 104，6 检查后 mkstemp 模板改写/fdopen r+/
fputs/rewind/fgetc/fclose/remove/printf 回环、ok）；
期望先手工核双端
mk fdpos=1 changed=1 len=31 c=104 rm=0 / ok
exit 0（解释器与 build-c + cc -std=c99
-pedantic-errors 逐字节 diff 一致，/tmp 无残留）。
既有各段探针钉细形，本探针补语料形回读。
ERR_MSG const 自带（test_emit_c prelude 无 ERR_MSG，
resweep25 教训）。

- fail-before 证据为 resweep35 首扫读数本身
  （match 125 / mismatch 43，sweep-prev-resweep35.jsonl
  在盘）；手工双端先核 combo 期望。
- pass-after 全量 **897 passed; 0 failed; 0 skipped**，
  无失败名（897 = 基线 896 + 新探针；tls/pty/ssh
  flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）->
本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁（inventory2/3 排序建议 AGENTS B->demos->
  unknown B）；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- scanf 族 A/B/C 全闭；errno A 扩面完，strerror
  子集完，__errno_location（strerror-eval B）按需
  另段；remove/rename 完，mkstemp 子集完，
  tmpnam/tempnam 保登记；ftell/fseek 管道 ESPIPE
  形未扩登记；scanf 与 sa_std stdin 混用 pushback
  跨界、fdopen 所有权混用、freopen null path/未知
  mode、getline cap 具体值分叉登记；asm stub 三端
  一致另段定价；各 loud 安全侧分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 7 例（网络/慢 7 同旧集）；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
