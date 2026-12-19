# RESULT ruili-c examples/corpus resweep39 (2026-12-19)

基线：`ruili-c` 头 `943b65fc23fcdd144d925a18b06eeed957c690e0`
（已推送远程，全量 912 passed; 0 failed），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。仓
AGENTS.md 已读，C deferred 与派工冲突按派工走，未碰。

## 口径

同前三十八次 resweep 口径：`~/workspace/ocaml-sci-tmp/sweep.py`
抽 `test/test_sci.ml` 内嵌含 `@main`/`@ffi_wrapper main`
程序 + `examples/` 3 例，逐例解释器 `sa run` 对
`sa build-c` + `cc -std=c99 -O1 -lm` 运行，exit/stdout
逐字比对，5s 超时，4 线程并行。旧 sweep.jsonl（282 例，
resweep38 首扫 match 130 / mismatch 43 / timeout 8）
备份 `sweep-prev-resweep38.jsonl`（sweep/ 内），按程序
hash 对照。本扫 283 例：descriptor 段新探针
descriptor_src 入集 1 例 match，本段 combo 为
`prelude ^` 形不入集。口径未变。

## 新旧分类对照（首扫）

| 类 | 旧 (resweep38, 282) | 新 (283) | 说明 |
|---|---|---|---|
| match | 130 | **132** | +1 descriptor_src、+1 repeat flaky 回归 |
| match_stub | 18 | 18 | 未变 |
| stub_surface | 12 | 12 | 未变 |
| emit_reject | 71 | 71 | 未变 |
| timeout | 8 | **7** | -1 repeat flaky 回归 match |
| mismatch / cc_fail | 43 / 0 | **43 / 0** | 未变 |
| buildc_fail | 0 | **0** | 未变 |

消失 0 例，新增 1 例 descriptor_src 2e24e7b1ec match。
逐 hash 转化 1 例：repeat count at cap 29755ec96b
timeout->match（resweep38 负载 flaky 本扫回归）。
pty_src 6178197065 本扫仍 mismatch（时序 flaky，
手工单跑双端 exit 0、stdout 同 ok）。timeout 7 例
全为网络/慢（httpfetch/server x3/m/httpasync/
rsakeygen，同旧集）。无反向退化，cc_fail/buildc_fail
归零核实成立（cc 非零 0 例、非 emit_reject 的
buildc 非零 0 例）。

## mismatch 43 例定性

与 resweep38 逐例相同（hash 集相等）：

- interp printf %n/unknown loud 碎片 2 例、snprintf
  loud 4 例、file model loud 3 例、file pos loud
  5 例、file rest loud 4 例、sscanf loud 7 例、
  scanf b loud 4 例、fileno loud 5 例、scanf c
  loud 5 例、remove loud 3 例：解释器响亮拒
  exit 1，C 侧真 libc segfault/abort/续跑。解释器
  严于 libc，安全侧分叉，同 resweep22-38 登记。
- pty_src 1 例时序 flaky，手工单跑双端一致。

合法程序无静默错值；42 例安全侧分叉 + 1 例 flaky。

## 剩余 stub 面

stub 诊断 distinct **57 名**，与 resweep38 逐名相同
（消失 0、新增 0）——全是 muse 已裁强符号/不镜像集
（tls/ssh/quic 组/db、ts、keyring、C 类），无例外。

stub_surface 12 例同 resweep38，全在已裁不镜像面。

## 探针与全量

新增 combo 探针 sweep_combo_resweep39：一程序钉
descriptor 后语料形（repeat:335544320 首/末字节
101、尾 NUL 字节 0、小 repeat:21 字节 90，4 检查后
env_set_var/env_get descriptor len=10、bytes 原地读
sweep-desc、缺键 0、current_exe/current_dir len>0、
buffer_len 10、buffer_free 0、printf 回环、ok）；
期望先手工核双端
desc len=10 s=sweep-desc miss0=1 exe_pos=1 dir_pos=1
bl=10 bf=0 / ok exit 0（解释器与 build-c + cc
-std=c99 -pedantic-errors 逐字节 diff 一致）。
ERR_MSG const 自带（test_emit_c prelude 无 ERR_MSG，
resweep25 教训；首跑全量漏带致 combo 一例
UnknownRegister 912/1，补带后复跑全绿）。

- fail-before 证据为 resweep38 首扫读数本身
  （match 130 / mismatch 43，sweep-prev-resweep38.jsonl
  在盘）；手工双端先核 combo 期望。
- pass-after 全量 **913 passed; 0 failed; 0 skipped**，
  无失败名（913 = 基线 912 passed + 新探针；suite
  残留已删未提交）。

提交链：checkpoint c6905a44（combo 探针入
test_sci）-> 本 RESULT。无代码改动
（emit_c/emit_asm/flattener/interp 未动）。

## 残差

- AGENTS B 归属、unknown B 支持面、demos 语料落点
  待 muse 裁；descriptor 其余 env 族跟随范围
  A/B/C 与五问待 komodo/muse 裁；recv/read cap
  sentinel 已裁保不变（63269），const recv 目标
  定价登记不变。
- descriptor 三名 + hello 全闭入语料；tmpnam/
  tempnam 保登记；ftell/fseek 管道 ESPIPE 形未扩
  登记；fdopen 所有权混用、freopen null path/
  未知 mode、getline cap 具体值分叉登记；asm stub
  三端一致另段定价；各 loud 安全侧分叉登记不变。
- 剩余 stub 57 名为已裁强符号/不镜像集；真 runtime
  强符号覆盖是既定路线。待镜像 0。
- timeout 7 例（网络/慢同旧集）；非 emit_c 缺陷。
- AGENTS.md deferred 等前段残差未变。
- 变量拼接内嵌程序与 sci demos 仍未入扫；sweep
  脚本/JSONL 在 `~/workspace/ocaml-sci-tmp/`（staging，
  不入仓）。

代推请求：请主会话自 `943b65f` 增量推送分支
`ruili-c` 本头并回读（本段未自行推送）。
