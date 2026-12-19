# RESULT ruili-c examples/corpus resweep70 (2026-12-20)

基线：`ruili-c` 头
`f02a54b5c398cbe7652f5e0c3d310421f79965e9`
（已推送远程，全量 946 passed; 1 failed sse flaky），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前六十九次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（285 例，
resweep69 首扫 match 130 / mismatch 42 / timeout 11 /
buildc_fail 1）
备份 `sweep-prev-resweep69.jsonl`（sweep/ 内），
按程序 hash 对照。本扫 285 例：无新增入集；本段 combo 为
`prelude ^` 形不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep69, 285) | 新 (285) | 说明 |
|---|---|---|---|
| match | 130 | **132** | +2 净 flaky 回归 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 11 | **9** | -2 flaky 回归 |
| mismatch / cc_fail | 42 / 0 | **43 / 0** | +1 flaky |
| buildc_fail | 1 | **0** | -1 flaky 回归 |

消失 0 例，新增 0 例，逐 hash 转化 4 例，全 flaky：
repeat count at cap、iptime_src timeout->match，
def arithmetic buildc_fail->match（本扫双端 exit 0 一致），
pty_src match->mismatch（本扫 C exit 1）；pty 手工双端
各 3/3 exit 0、stdout ok 逐字一致，确认为 flaky。

timeout 9 例 = 网络/慢 7（同旧集）+ cpu_ns_src/
asm_mirror_src 结构性 2。
cc_fail/buildc_fail 归零核实成立（cc 非零 0 例；
buildc 非零仅 emit_reject 71 例）。

## mismatch 43 例定性

43 例 = 42 例 loud 安全侧分叉 + 1 例 pty_src flaky：

- interp printf %n/unknown loud 碎片 2 例、snprintf
  loud 4 例、file model loud 3 例、file pos loud
  5 例、file rest loud 4 例、sscanf loud 7 例、
  scanf b loud 4 例、fileno loud 5 例、scanf c
  loud 5 例、remove loud 3 例：解释器响亮拒
  exit 1，C 侧真 libc segfault/abort/续跑。解释器
  严于 libc，安全侧分叉，同 resweep22-69 登记。
- pty_src 本扫 C exit 1，手工双端各 3/3 exit 0、
  stdout ok 逐字一致，flaky。

合法程序无静默错值；42 例 loud 安全侧分叉。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep69 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep69，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep70：一程序钉
thr tls 覆盖写回读 + modstate plain 覆盖写与 _u64
共表 + descriptor env_get 命中尾字节 + cpu_ns 正 +
signal_pending 0（t1=70 t2=70070、ms=mu=70070、
hlen=8 tb=122、pos=1、sig=0、printf 回环、ok）；
期望 exit 0。ERR_MSG const 自带（resweep25 教训）。
手工单跑解释器与 C 双端 exit 0、stdout 逐字一致。

- fail-before 证据为 resweep69 首扫读数本身
  （match 130 / mismatch 42 / timeout 11 /
  buildc_fail 1，sweep-prev-resweep69.jsonl 在盘）。
- pass-after 全量 **948 passed; 0 failed; 0 skipped**，
  无失败名（948 = 基线 947 项 + 新探针，探针
  emit_c sweep_combo_resweep70 ok；
  suite 残留 17 件已删未提交）。

提交链：checkpoint 44dc29e（combo 探针入
test_sci）-> 本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；descriptor 其余 env 族跟随范围
  A/B/C 与五问待 komodo/muse 裁（68211 未裁不
  实施 A）；recv/read cap sentinel 已裁保不变
  （63269），const recv 目标定价登记不变。
- cpu_ns_src / asm_mirror_src 语料 timeout 常驻形
  登记；tmpnam/tempnam 保登记；ftell/fseek 管道
  ESPIPE 形未扩登记；fdopen 所有权混用、freopen
  null path/未知 mode、getline cap 具体值分叉登记；
  thr 族+三缺口 emit_asm 缺席邻接登记（asm hello
  线未裁）；各 loud 安全侧分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 9 例（网络/慢 7 + 结构性 2）；
  非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话自 `f02a54b` 增量推送分支
`ruili-c` 本头并回读（本段未自行推送）。
