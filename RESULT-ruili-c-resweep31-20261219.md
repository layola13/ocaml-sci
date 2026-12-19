# RESULT ruili-c examples/corpus resweep31 (2026-12-19)

基线：`ruili-c` 头 `b1d4e93a58c646adb0914d10e77e0fe89bdff225`
（已推送远程，全量 882 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前三十次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（269 例，
resweep30 首扫 match 124 / mismatch 35 / timeout 8 /
buildc_fail 1）备份 `sweep-prev-resweep30.jsonl`（sweep/
内），按程序 hash 对照。本扫 275 例：scanf C 段探针
入集 6 例（interp scanf c 1 + loud 碎片 5；scanf_c 为
`prelude ^` 形，不入集），本段 combo 亦为 `prelude ^`
形，不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep30, 269) | 新 (275) | 说明 |
|---|---|---|---|
| match | 124 | **127** | +1 入集，+2 flaky 转回 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 8 | **7** | repeat at cap 转回 match |
| mismatch / cc_fail | 35 / 0 | **40 / 0** | scanf c loud 碎片 5 |
| buildc_fail | 1 | **0** | def arithmetic 转回 match |

消失 0 例；新增 6 例：interp scanf c 446265cfa5
（match，双端 exit 0）、interp scanf c loud 碎片 5 例
（mismatch，见下）。逐 hash 转化 2 例：repeat count
at cap 29755ec96b timeout->match、def arithmetic
2f386f544b buildc_fail->match，均为 resweep30 负载
flaky 转回；无反向退化。timeout 7 例为网络/慢同旧集
（httpfetch/server x3/m/httpasync/rsakeygen）。

## mismatch 40 例定性

- interp printf %n/unknown loud 碎片 2 例：同
  resweep22-30 登记，解释器响亮拒 exit 1，C 侧
  segfault/续跑。解释器严于 libc，安全侧分叉。
- interp snprintf loud 碎片 4 例：同 resweep24-30
  登记，解释器响亮拒 exit 1，C 侧真 libc
  segfault/abort。安全侧分叉。
- interp file model loud 碎片 3 例：同 resweep25-30
  登记，解释器响亮拒 exit 1，C 侧真 libc
  abort/segfault/续跑。安全侧分叉。
- interp file pos loud 碎片 5 例：同 resweep26-30
  登记，解释器响亮拒 exit 1，C 侧真 libc
  segfault/续跑。安全侧分叉。
- interp file rest loud 碎片 4 例：同 resweep27-30
  登记，解释器响亮拒 exit 1，C 侧真 libc 全
  segfault。安全侧分叉。
- interp sscanf loud 碎片 7 例：同 resweep28-30
  登记，解释器响亮拒 exit 1，C 侧真 libc
  segfault/续跑。安全侧分叉。
- interp scanf b loud 碎片 4 例：同 resweep29-30
  登记，解释器响亮拒 exit 1，C 侧真 libc
  segfault/续跑。安全侧分叉。
- interp fileno loud 碎片 5 例：同 resweep30 登记，
  解释器响亮拒 exit 1，C 侧真 libc segfault/续跑。
  安全侧分叉。
- interp scanf c loud 碎片 5 例新增
  （74e90a48d6 / a24b307148 / b8ccd2a6bf /
  e28ec0b14d / e60704a1f6）：解释器响亮拒 exit 1
  （null 槽/stream、坏 cap、野缓冲等），C 侧真 libc
  segfault/续跑（rc -11 x2 / 0 x3）。同 printf/
  snprintf/file/sscanf/scanf b/fileno loud 形，
  解释器严于 libc，安全侧分叉。
- pty_src 6178197065：时序 flaky，本扫仍 mismatch
  （解释器 ok exit 0，C 侧 err exit 1），手工双端
  exit 0 stdout 均为 ok。

合法程序无静默错值；40 例中 39 例安全侧分叉 +
1 例 flaky。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep30 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep30，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep31：一程序钉
scanf C 段后语料形（repeat:33554432 首/中/末字节
89、尾 NUL 字节 0、小 repeat:15 字节 86、utf8 const
字节 99，6 检查后 fopen w+/fputs "hello\nworld;tail"/
rewind/getline/getdelim ';'/getline/feof/printf
回环、ok）；期望先手工核双端 line n1=6 n2=6 n3=4
fe=1 s=[tail] / ok exit 0（解释器与 build-c +
cc -std=c99 -pedantic-errors 逐字节 diff 一致，文件
内容 "hello\nworld;tail" 对）。既有各段探针钉细形，
本探针补语料形回读。ERR_MSG const 自带
（test_emit_c prelude 无 ERR_MSG，resweep25 教训）。

- fail-before 证据为 resweep30 首扫读数本身
  （match 124 / mismatch 35，sweep-prev-resweep30.jsonl
  在盘）；手工双端先核 combo 期望。
- pass-after 全量 **883 passed; 0 failed; 0 skipped**，
  无失败名（总例 883 = 基线 882 + 新探针；tls/pty/
  ssh flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）->
本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- scanf 族 A/B/C 全闭；stdio 余面 tmpnam 按需另段；
  perror errno 建模范围、scanf 与 sa_std stdin
  混用 pushback 跨界、fdopen 所有权混用、freopen
  null path/未知 mode、getline cap 具体值分叉登记；
  asm stub 三端一致另段定价；各 loud 安全侧分叉
  登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 7 例（网络/慢同旧集）；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
