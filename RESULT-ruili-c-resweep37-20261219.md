# RESULT ruili-c examples/corpus resweep37 (2026-12-19)

基线：`ruili-c` 头 `6acd2b2b0660f7ac19b48a614e9741af36392307`
（已推送远程，全量 898 passed; 1 failed tls flaky），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前三十六次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（278 例，
resweep36 首扫 match 128 / mismatch 42 / timeout 7）
备份 `sweep-prev-resweep36.jsonl`（sweep/ 内），按程序
hash 对照。本扫 278 例：errno-location A 段两探针为
变量拼接形不入集，本段 combo 为 `prelude ^` 形不入集。
口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep36, 278) | 新 (278) | 说明 |
|---|---|---|---|
| match | 128 | **127** | -1 pty flaky |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 7 | **7** | 未变 |
| mismatch / cc_fail | 42 / 0 | **43 / 0** | +1 pty flaky |
| buildc_fail | 0 | **0** | 未变 |

消失 0 例，新增 0 例。逐 hash 转化 1 例：
pty_src 6178197065 match->mismatch（时序 flaky，
本扫解释器 exit 0 ok、C exit 1 err；手工单跑双端
exit 0、stdout 同 ok）。timeout 7 例 = 网络/慢 7
（httpfetch/server x3/m/httpasync/rsakeygen），同
resweep36 旧集，无负载 flaky 残留。无反向退化。

## mismatch 43 例定性

与 resweep36 逐例相同加 pty_src flaky 1 例：

- interp printf %n/unknown loud 碎片 2 例、snprintf
  loud 4 例、file model loud 3 例、file pos loud
  5 例、file rest loud 4 例、sscanf loud 7 例、
  scanf b loud 4 例、fileno loud 5 例、scanf c
  loud 5 例、remove loud 3 例：解释器响亮拒
  exit 1，C 侧真 libc segfault/abort/续跑。解释器
  严于 libc，安全侧分叉，同 resweep22-36 登记。
- pty_src 1 例时序 flaky，手工单跑双端一致。

合法程序无静默错值；42 例安全侧分叉 + 1 例 flaky。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep36 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep36，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep37：一程序钉
errno-location A 后语料形（repeat:335544320 首/中/末
字节 101、尾 NUL 字节 0、小 repeat:21 字节 90、utf8
const 字节 104，6 检查后 __errno_location 槽初值/
fopen 缺失置 ENOENT 2/槽写 13/strerror/printf 回环、
ok）；期望先手工核双端
el init=0 null=1 e=2 s=Permission denied / ok
exit 0（解释器与 build-c + cc -std=c99
-pedantic-errors 逐字节 diff 一致，/tmp 无残留）。
既有各段探针钉细形，本探针补语料形回读。
ERR_MSG const 自带（test_emit_c prelude 无 ERR_MSG，
resweep25 教训）。

- fail-before 证据为 resweep36 首扫读数本身
  （match 128 / mismatch 42，sweep-prev-resweep36.jsonl
  在盘）；手工双端先核 combo 期望。
- pass-after 全量 **899 passed; 1 failed; 0 skipped**，
  失败名 `tls server asm 1302 mtls openssl` 既往
  flaky（899 = 基线 898 passed + 新探针；suite
  残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）->
本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁（inventory2/3 排序建议 AGENTS B->demos->
  unknown B）；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- scanf 族 A/B/C 全闭；errno 数值面全闭（errno A
  扩面、strerror 子集、__errno_location 数值模型）；
  remove/rename 完，mkstemp 子集完，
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
