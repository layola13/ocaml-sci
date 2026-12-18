# RESULT ruili-c emit_asm _into 修复段 2026-12-19

基线：ruili-c 头 `f9075b1a496deafad2d668ff462bff5730b39f0d`
（已推送远程，全量 771/0），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按 muse 65008 裁定走）。emit_asm 顺序第一段
（评估 RESULT-ruili-c-emit-asm-eval-20261219.md 第 4+7 项）。

## 提交链

- checkpoint `e6e256ae18f187134498bd03ad563a46ae64739e`
  （探针入 test_sci asm e2e cases，+96 行）
- 实现 `4cc5ca845813ad6d88863bb3fa23f344e8075f05`
  （lib/emit_asm.ml +31/-5）
- RESULT 本文件（新头，待主会话推送）

## 实现

六个 sa_fmt_*_into helper 全覆盖：

- bool_into 改规范四参布局 (v, out=rsi, cap=rdx,
  &out_len=rcx)，旧五参 dummy 布局（out 在 rdx、cap 在
  rcx、out_len 在 r8）使规范形向垃圾地址写 out_len 并
  rep movsb，实测 segfault。
- 有符号钳制：i64/u64/f64/bytes 的 cap（rcx）、
  bool/shortest 的 cap（rdx）负→0 不拷贝；bytes 的
  len 负→0，out_len 写 0。旧无符号 cmovae 取小使
  cap=-1 视为无穷忽略 cap 全量写（over-write）、
  len=-1 按 cap 拷贝且 out_len=-1（over-read）。
  与解释器 `min cap slen` + `to_copy > 0` 门一致；
  out_len 仍如实写 need（bytes 负 len 时 need=0）。
- 注释同步四参/五参布局与钳制口径。语义其余不变。

## 探针与全量

新探针 asm e2e `fmt_into` 一例 12 臂（buf memset 'X'，
打印 buf 前 5 字节 + out_len）：bool true cap64
`trueX|4`、bool false cap-1 `XXXXX|5`、bytes len-1
`XXXXX|0`、bytes cap-1 `XXXXX|5`、bytes cap2 `heXXX|5`、
i64 42 cap-1 `XXXXX|2`、i64 -7 cap64 `-7XXX|2`、
u64 42 cap-1 `XXXXX|2`、f64 1.5 prec2 cap-1 `XXXXX|4`、
f64 cap64 `1.50X|4`、shortest 1.5 cap-1 `XXXXX|3`、
shortest cap64 `1.5XX|3`。期望先手工核解释器与
build-c+cc 双端一致 ok exit 0。
scratch `~/workspace/ocaml-sci-tmp/emit-asm-into/`
（probe.sa、suite-before/after.log）。

- 手工 fail-before：解释器/C 12 行如上 rc0；
  build-asm+as/ld segfault rc139（bool 首臂）。
- fail-before 全量：771 passed; 1 failed; 0 skipped，
  恰新探针 `asm e2e fmt_into (code=139)`，无 flaky。
- 手工 pass-after：asm 12 行与解释器/C 逐行一致 rc0。
- pass-after 全量：首轮被 runtime 重启打断（日志部分、
  0 FAIL，残留已删未提交，登记重跑）；复跑
  771 passed; 1 failed; 0 skipped，唯一
  `tls server asm 1302 mtls openssl` 预存 flaky，
  无新失败名（总数 772 = 基线 771 + 新探针）。

## 残差

- emit_asm 其余五项按 muse 65008 顺序续：sdiv panic、
  zext widen、atomic 窄型+原子性、printf variadic；
  pty 已销登记。
- recv/read cap sentinel 待裁不变（63269）；
  未知指针洞 B 暂缓、AGENTS.md deferred 未变；
  剩余 stub 209 名全已裁集。
- 主会话 relay 报告文件
  hidden_files/report-ocaml-c-agents-global-eval.txt
  是否已发送未知（本段未核查、未重发）。
