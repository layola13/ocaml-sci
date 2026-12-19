# RESULT ruili-c examples/corpus resweep27 (2026-12-19)

基线：`ruili-c` 头 `17eb7d66f01749d000aa7b91e237ac011dfb86aa`
（已推送远程，全量 866 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十六次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（245 例，
resweep26 首扫 match 123 / mismatch 14 / timeout 7 /
buildc_fail 0）备份 `sweep-prev-resweep26.jsonl`（sweep/
内），按程序 hash 对照。本扫 250 例：stdio 余面段
探针入集 5 例（interp file rest 1 + loud 碎片 4），
本段 combo 为 `prelude ^` 形，不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep26, 245) | 新 (250) | 说明 |
|---|---|---|---|
| match | 123 | **121** | +1 入集，-2 负载 timeout，-1 pty flaky |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 7 | **9** | +2 负载 flaky |
| mismatch / cc_fail | 14 / 0 | **19 / 0** | file rest loud 碎片 4 + pty 1 |
| buildc_fail | 0 | **0** | 未变 |

消失 0 例；新增 5 例：interp file rest
d285598241（match，双端 exit 0）、interp file rest
loud 碎片 4 例（mismatch，见下）。逐 hash 转化
3 例：repeat count at cap 29755ec96b、core_c
2f82dfa9f3 match->timeout，pty_src 6178197065
match->mismatch。手工单跑三例双端均 exit 0
（解释器 1.333s / 0.012s / 0.017s，pty 双端
stdout 均为 ok），负载/时序 flaky，非退化。
timeout 余 7 例同旧集（httpfetch/server x3/m/
httpasync/rsakeygen 网络/慢）。

## mismatch 19 例定性

- interp printf %n/unknown loud 碎片 2 例
  （c37f02ce62 / e5037fc6e9）：同 resweep22-26 登记，
  解释器响亮拒 exit 1，C 侧 segfault/续跑
  （rc -11 / 0）。解释器严于 libc，安全侧分叉。
- interp snprintf loud 碎片 4 例
  （4b5f12b7c9 / 991d3bf503 / 9b4065ca0d /
  ee6c4713d3）：同 resweep24-26 登记，解释器响亮拒
  exit 1，C 侧真 libc segfault/abort
  （rc -11 x3 / -6 x1）。安全侧分叉。
- interp file model loud 碎片 3 例
  （76b279e009 / 97ee70400b / e28d763336）：
  同 resweep25-26 登记，解释器响亮拒 exit 1，
  C 侧真 libc abort/segfault/续跑
  （rc -6 / -11 / 0）。安全侧分叉。
- interp file pos loud 碎片 5 例
  （7739b6bd23 / b5c8884e8b / bbe227aefc /
  c78e84bac5 / eb767c1465）：同 resweep26 登记，
  解释器响亮拒 exit 1，C 侧真 libc
  segfault/续跑（rc -11 x4 / 0）。安全侧分叉。
- interp file rest loud 碎片 4 例新增
  （04d963df67 / 42fe09787c / 5c1ba6ce11 /
  9326a77663）：解释器响亮拒 exit 1
  （null stream fgetpos/setvbuf/ungetc、关闭后
  ungetc），C 侧真 libc 全 segfault（rc -11 x4）。
  同 printf/snprintf/file model/file pos loud 形，
  解释器严于 libc，安全侧分叉。
- pty_src 6178197065：解释器 exit 0、C exit 1，
  手工双端 exit 0 且 stdout 均为 ok，时序 flaky。

合法程序无静默错值；18 例为安全侧分叉，
1 例 pty 时序 flaky。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep26 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep26，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep27：一程序钉
stdio 余面段后语料形（repeat:2097152 首/中/末字节
86、尾 NUL 字节 0、小 repeat:11 字节 87、utf8 const
字节 88，6 检查后 fopen w+ / fputs / fseek 3 /
fgetpos / fgetc / fsetpos / ungetc 88 / fgetc /
ftell / printf 回环、ok）；期望先手工核双端
rest gp=0 c=51 sp=0 u=88 c2=88 t=3 / ok exit 0，
文件内容 0123456789 对。既有各段探针钉细形，
本探针补语料形回读。ERR_MSG const 自带
（test_emit_c prelude 无 ERR_MSG，resweep25 教训）。

- fail-before 证据为 resweep26 首扫读数本身
  （match 123 / mismatch 14，sweep-prev-resweep26.jsonl
  在盘）；手工双端先核 combo 期望。
- pass-after 全量 **867 passed; 0 failed; 0 skipped**，
  无失败名（总例 867 = 基线 866 + 新探针；tls/pty/
  ssh flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）->
本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- stdio 余面 tmpnam/scanf 族/getline/getc 族/
  fileno 族按需另段；perror errno 建模范围登记；
  asm stub 三端一致另段定价；%n/unknown、snprintf
  loud、file model loud、file pos loud、file rest
  loud 安全侧分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 9 例（网络/慢 7 同旧集 + 负载 flaky 2）；
  pty 时序 flaky；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
