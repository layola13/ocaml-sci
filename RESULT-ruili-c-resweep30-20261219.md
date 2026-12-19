# RESULT ruili-c examples/corpus resweep30 (2026-12-19)

基线：`ruili-c` 头 `961ec62df3879090a32e345e6b29a1640f98d006`
（已推送远程，全量 878 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十九次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（263 例，
resweep29 首扫 match 126 / mismatch 29 / timeout 7）
备份 `sweep-prev-resweep29.jsonl`（sweep/ 内），按程序
hash 对照。本扫 269 例：fileno A 段探针入集 6 例
（interp fileno family 1 + loud 碎片 5；fileno_family
为 `prelude ^` 形，不入集），本段 combo 亦为
`prelude ^` 形，不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep29, 263) | 新 (269) | 说明 |
|---|---|---|---|
| match | 126 | **124** | +1 入集，-3 flaky 转化 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 7 | **8** | repeat at cap 负载 flaky |
| mismatch / cc_fail | 29 / 0 | **35 / 0** | fileno loud 碎片 5 + pty flaky 1 |
| buildc_fail | 0 | **1** | def arithmetic 负载 flaky |

消失 0 例；新增 6 例：interp fileno family
732ba831b0（match，双端 exit 0）、interp fileno loud
碎片 5 例（mismatch，见下）。逐 hash 转化 3 例：
repeat count at cap 29755ec96b match->timeout
（手工单跑解释器 1.256s exit 0，负载 flaky）、
def arithmetic 2f386f544b match->buildc_fail
（手工 build-c+cc+run 0.013s exit 0，负载 flaky）、
pty_src 6178197065 match->mismatch（手工双端
exit 0 且 stdout 均为 ok，时序 flaky）；无反向退化。
timeout 8 例 = 网络/慢 7 同旧集
（httpfetch/server x3/m/httpasync/rsakeygen）+
repeat at cap flaky。

## mismatch 35 例定性

- interp printf %n/unknown loud 碎片 2 例
  （c37f02ce62 / e5037fc6e9）：同 resweep22-29 登记，
  解释器响亮拒 exit 1，C 侧 segfault/续跑
  （rc -11 / 0）。解释器严于 libc，安全侧分叉。
- interp snprintf loud 碎片 4 例
  （4b5f12b7c9 / 991d3bf503 / 9b4065ca0d /
  ee6c4713d3）：同 resweep24-29 登记，解释器响亮拒
  exit 1，C 侧真 libc segfault/abort
  （rc -11 x3 / -6 x1）。安全侧分叉。
- interp file model loud 碎片 3 例
  （76b279e009 / 97ee70400b / e28d763336）：
  同 resweep25-29 登记，解释器响亮拒 exit 1，
  C 侧真 libc abort/segfault/续跑
  （rc -6 / -11 / 0）。安全侧分叉。
- interp file pos loud 碎片 5 例
  （7739b6bd23 / b5c8884e8b / bbe227aefc /
  c78e84bac5 / eb767c1465）：同 resweep26-29 登记，
  解释器响亮拒 exit 1，C 侧真 libc
  segfault/续跑（rc -11 x4 / 0）。安全侧分叉。
- interp file rest loud 碎片 4 例
  （04d963df67 / 42fe09787c / 5c1ba6ce11 /
  9326a77663）：同 resweep27-29 登记，解释器响亮拒
  exit 1，C 侧真 libc 全 segfault（rc -11 x4）。
  安全侧分叉。
- interp sscanf loud 碎片 7 例
  （234e63f585 / 4565c86155 / 49ac670e1b /
  62c7ae26d7 / 669a15a009 / b599bd1eee /
  df7568b204）：同 resweep28-29 登记，解释器响亮拒
  exit 1，C 侧真 libc segfault/续跑
  （rc -11 x2 / 0 x5）。安全侧分叉。
- interp scanf b loud 碎片 4 例
  （170fd0b7de / 79b0623a6c / 9b3fcc9d6f /
  a115014731）：同 resweep29 登记，解释器响亮拒
  exit 1，C 侧真 libc segfault/续跑
  （rc -11 x3 / 0）。安全侧分叉。
- interp fileno loud 碎片 5 例新增
  （3cb58744e9 / 94f97ac974 / bfc09b32fd /
  f33093eb18 / fac642d0e3）：解释器响亮拒 exit 1
  （null/坏/已关闭流、freopen null path、未知 mode
  字母等），C 侧真 libc segfault/续跑
  （rc -11 x2 / 0 x3）。同 printf/snprintf/file/
  sscanf/scanf b loud 形，解释器严于 libc，
  安全侧分叉。
- pty_src 6178197065：时序 flaky，手工双端
  exit 0 stdout 均为 ok。

合法程序无静默错值；35 例中 34 例安全侧分叉 +
1 例 flaky。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep29 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep29，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep30：一程序钉
fileno A 段后语料形（repeat:16777216 首/中/末字节
88、尾 NUL 字节 0、小 repeat:14 字节 87、utf8 const
字节 98，6 检查后 fopen w+/fileno/fputs
"0123456789"/freopen w+/fileno/fputs "abc"/rewind/
fgetc/ftell/printf 回环、ok）；期望先手工核双端
file fdpos=1 same=1 fdsame=1 c=97 t=1 / ok exit 0
（解释器与 build-c + cc -std=c99 -pedantic-errors
一致，文件内容 "abc" 对）。既有各段探针钉细形，
本探针补语料形回读。ERR_MSG const 自带
（test_emit_c prelude 无 ERR_MSG，resweep25 教训）。

- fail-before 证据为 resweep29 首扫读数本身
  （match 126 / mismatch 29，sweep-prev-resweep29.jsonl
  在盘）；手工双端先核 combo 期望。
- pass-after 全量 **879 passed; 0 failed; 0 skipped**，
  无失败名（总例 879 = 基线 878 + 新探针；tls/pty/
  ssh flaky 本轮绿；首跑中途服务重启打断，重跑
  370s 完成；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）->
本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- scanf C（getline/getdelim，可复用 fileno A 段
  POSIX 原型形）、stdio 余面 tmpnam 按需另段；
  perror errno 建模范围、scanf 与 sa_std stdin
  混用 pushback 跨界、fdopen 所有权混用、freopen
  null path/未知 mode 分叉登记；asm stub 三端一致
  另段定价；%n/unknown、snprintf loud、file model
  loud、file pos loud、file rest loud、sscanf loud、
  scanf b loud、fileno loud 安全侧分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 8 例（网络/慢 7 同旧集 + repeat at cap
  负载 flaky）；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
