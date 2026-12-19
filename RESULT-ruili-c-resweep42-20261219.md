# RESULT ruili-c examples/corpus resweep42 (2026-12-19)

基线：`ruili-c` 头
`3f53d68aa1f2ac2e6dc18cf0b8aea56956966af1`
（已推送远程，全量 917 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前四十一次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（284 例，
resweep41 首扫 match 133 / mismatch 42 / timeout 8）
备份 `sweep-prev-resweep41.jsonl`（sweep/ 内），按程序
hash 对照。本扫 284 例：本段 combo 为 `prelude ^`
形不入集，无新增入集例。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep41, 284) | 新 (284) | 说明 |
|---|---|---|---|
| match | 133 | **130** | -3 flaky 转化（见下） |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 8 | **10** | +2 负载 flaky |
| mismatch / cc_fail | 42 / 0 | **43 / 0** | +1 pty flaky |
| buildc_fail | 0 | **0** | 未变 |

消失 0 例，新增 0 例。逐 hash 转化 3 例：
repeat count at cap 29755ec96b match->timeout、
def arithmetic 2f386f544b match->timeout（解释器
5s 超时、C 侧 exit 0）、pty_src 6178197065
match->mismatch（C 侧 exit 1）。三例手工单跑双端
均 exit 0、stdout 逐字一致，确认为负载/时序 flaky，
非退化。timeout 10 例 = 网络/慢 7（同旧集）+
cpu_ns_src 结构性 1（解释器忙循环超 sweep 5s
上限，常驻形登记不变）+ 本扫 flaky 2。
cc_fail/buildc_fail 归零核实成立（cc 非零 0 例、
非 emit_reject 的 buildc 非零 0 例）。

## mismatch 43 例定性

与 resweep41 逐例相同加 pty_src flaky 1 例：

- interp printf %n/unknown loud 碎片 2 例、snprintf
  loud 4 例、file model loud 3 例、file pos loud
  5 例、file rest loud 4 例、sscanf loud 7 例、
  scanf b loud 4 例、fileno loud 5 例、scanf c
  loud 5 例、remove loud 3 例：解释器响亮拒
  exit 1，C 侧真 libc segfault/abort/续跑。解释器
  严于 libc，安全侧分叉，同 resweep22-41 登记。
- pty_src 1 例时序 flaky，手工双端 exit 0 一致。

合法程序无静默错值；42 例安全侧分叉 + 1 例 flaky。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep41 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep41，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep42：一程序钉
thr mutex/cond + modstate plain/_u64 共表 +
descriptor set-empty + cpu_ns 正（mutex lock 0、
cond_wait 0 超时 110、broadcast 0、unlock 0、
plain set 42042 经 _u64 读回、env set-empty
descriptor 非空 len=0、cpu_ns >0、printf 回环、ok）；
期望 l=0 w=110 b=0 u=0 ms=42042 ene=1 elen=0
pos=1 / ok exit 0。ERR_MSG const 自带
（resweep25 教训）。

- fail-before 证据为 resweep41 首扫读数本身
  （match 133 / mismatch 42，sweep-prev-resweep41.jsonl
  在盘）。
- pass-after 全量 **917 passed; 1 failed; 0 skipped**，
  失败名 `tls server asm 1302 mtls openssl` 既往
  flaky（基线 917/0，918 = 基线 917 + 新探针；
  suite 残留已删未提交）。

提交链：checkpoint e328bcb（combo 探针入
test_sci）-> 本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；descriptor 其余 env 族跟随范围
  A/B/C 与五问待 komodo/muse 裁（68211 未裁不
  实施 A）；emit_asm 三面镜像 A/B/C 与两问待
  muse 裁；recv/read cap sentinel 已裁保不变
  （63269），const recv 目标定价登记不变。
- cpu_ns_src 语料 timeout 常驻形登记；tmpnam/tempnam
  保登记；ftell/fseek 管道 ESPIPE 形未扩登记；
  fdopen 所有权混用、freopen null path/未知 mode、
  getline cap 具体值分叉登记；asm stub 三端一致
  另段定价；各 loud 安全侧分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 10 例（网络/慢 7 + cpu_ns 结构性 1 +
  负载 flaky 2）；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话自 `3f53d68` 增量推送分支
`ruili-c` 本头并回读（本段未自行推送）。
