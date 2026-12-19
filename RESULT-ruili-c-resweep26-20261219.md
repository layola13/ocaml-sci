# RESULT ruili-c examples/corpus resweep26 (2026-12-19)

基线：`ruili-c` 头 `ea10d9fe836f823ef6e13e2bad323aa3984d058e`
（已推送远程，全量 862 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前二十五次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（239 例，
resweep25 首扫 match 119 / mismatch 9 / timeout 10 /
buildc_fail 0）备份 `sweep-prev-resweep25.jsonl`（sweep/
内），按程序 hash 对照。本扫 245 例：定位族段
探针入集 6 例（interp file pos 1 + loud 碎片 5），
本段 combo 为 `prelude ^` 形，不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep25, 239) | 新 (245) | 说明 |
|---|---|---|---|
| match | 119 | **123** | +1 入集，+3 负载 timeout 转回 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 10 | **7** | -3 负载 flaky 转回 match |
| mismatch / cc_fail | 9 / 0 | **14 / 0** | file pos loud 碎片 5 入集 |
| buildc_fail | 0 | **0** | 未变 |

消失 0 例；新增 6 例：interp file pos
05f95b3887（match，双端 exit 0）、interp file pos
loud 碎片 5 例（mismatch，见下）。逐 hash 转化
3 例：repeat count at cap 29755ec96b、edsign_src
34efef5fac、bcrypt_src 35777ba082
timeout->match（resweep25 手工单跑解释器
1.266s / 1.352s / 0.987s 均 exit 0，负载 flaky
本轮转回，非退化）。无反向退化。timeout 余 7 例
同旧集（httpfetch/server x3/m/httpasync/
rsakeygen 网络/慢）。

## mismatch 14 例定性

- interp printf %n/unknown loud 碎片 2 例
  （c37f02ce62 / e5037fc6e9）：同 resweep22-25 登记，
  %n 形解释器响亮拒 exit 1、C 写地址 0 segfault；
  %q 形解释器响亮拒 exit 1、C 印 % exit 0。解释器
  严于 libc，安全侧分叉。
- interp snprintf loud 碎片 4 例
  （4b5f12b7c9 / 991d3bf503 / 9b4065ca0d /
  ee6c4713d3）：同 resweep24-25 登记，解释器响亮拒
  exit 1，C 侧真 libc segfault/abort
  （rc -11 x3 / -6 x1）。安全侧分叉。
- interp file model loud 碎片 3 例
  （76b279e009 / 97ee70400b / e28d763336）：
  同 resweep25 登记，解释器响亮拒 exit 1
  （双 fclose / 坏 mode / null stream），C 侧真
  libc abort/segfault/续跑（rc -6 / -11 / 0）。
  安全侧分叉。
- interp file pos loud 碎片 5 例新增
  （7739b6bd23 / b5c8884e8b / bbe227aefc /
  c78e84bac5 / eb767c1465）：解释器响亮拒
  exit 1（null stream / 关闭后 ftell 等），C 侧
  真 libc segfault/续跑（rc -11 x4 / 0）。同
  printf/snprintf/file model loud 形，解释器严于
  libc，安全侧分叉。

合法程序无静默错值；14 例均为安全侧分叉
（pty flaky 本轮 match）。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep25 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep25，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep26：一程序钉
定位族段后语料形（repeat:1048576 首/中/末字节
83、尾 NUL 字节 0、小 repeat:10 字节 84、utf8 const
字节 85，6 检查后 fopen w+ / fputs / fseek 4 /
fgetc / ftell / feof / printf 回环、ok）；期望先手工核
双端 pos c=52 t=5 e=0 / ok exit 0，文件内容
0123456789 对。既有各段探针钉细形，本探针补
语料形回读。ERR_MSG const 自带（test_emit_c
prelude 无 ERR_MSG，resweep25 教训）。

- fail-before 证据为 resweep25 首扫读数本身
  （match 119 / mismatch 9，sweep-prev-resweep25.jsonl
  在盘）；手工双端先核 combo 期望。
- pass-after 全量 **863 passed; 0 failed; 0 skipped**，
  无失败名（总例 863 = 基线 862 + 新探针；tls/pty/
  ssh flaky 本轮绿；suite 残留已删未提交）。

提交链：checkpoint（combo 探针入 test_sci）->
本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；recv/read cap sentinel 待 muse 新裁
  不变（63269 不变），const recv 目标定价登记不变。
- stdio 余面（fgetpos/fsetpos、ungetc、
  setvbuf/setbuf、tmpfile/tmpnam、perror 等）
  按需另段；asm stub 三端一致另段定价；
  %n/unknown、snprintf loud、file model loud、
  file pos loud 安全侧分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 7 例（网络/慢同旧集）；pty 时序 flaky；
  非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
