# RESULT ruili-c flattener C / bytes_into A 实现段 2026-12-19

## 基线与范围

- 基线：`ruili-c` 头 `5111bc65309065b33b6fa48520758f859cb48bb3`
  （已推送远程，全量 761/1 tls flaky），本机
  `~/workspace/ocaml-sci`，工作树干净，OCaml 5.3.0/dune 3.25.0，
  TMPDIR 指 workspace，未连 25027，未碰 SAB/仓 AGENTS.md
  （已读，C deferred 与派工冲突按派工走）/emit_asm。
- 裁定：muse 64836 flattener C（窄严多词 trap）+ bytes_into A
  （修解释器分组）。评估见
  `RESULT-ruili-c-flattener-bytes-eval-20261219.md`。
- 提交链：checkpoint
  `8e8220f`（探针入 test_sci）→ 实现 `17200ae`
  （lib/flattener.ml +9、lib/interp.ml +5/-1）→ 本 RESULT。
  全 hash 见完工报告。

## 实现

- flattener C：`parse_value_atom` 引号路之后、ident/int/float
  之前加多词检查——atom 含空格/tab 即
  `Trap.Forbidden_syntax`（msg `multi-word operand '...'`）。
  合法多词 value 形按构造不存在（cast/borrow 在 parse_value
  先行剥离），单 token dotted/qualified 文本面（foo.bar 等）
  与引号串保留，零表面收缩。所有 value 位置共用此路：
  assign/op operand/store value/return/alloc size 一并响亮。
- bytes_into A：解释器 `_into` 家族 out/cap/out_len 分组
  移除 `sa_fmt_bytes_into` 四参组——bytes 值占 2 槽
  (ptr, len)，改五参组 (need 2/3/4)，与 emit_c/emit_asm/
  语料声明一致；bool/shortest 仍四参。四参旧形变响亮
  missing-argument（该形 C 已 fatal、asm 已 segfault，
  兼容面为零，评估已定价）。

## 探针与全量

- 新探针 9 例：test_parser 六形 expect_trap Forbidden_syntax
  （typo op `addd a, a`、中缀 `1 + 2`、op operand
  `add a, hello world`、store value、return、alloc size）
  + 两对照 expect_ok（`foo.bar`、引号 `"hi there"`）；
  test_interp `sa_fmt_bytes_into five-arg` expect_run
  cap2 形 `heXXX|5`。
- fail-before 全量：**764 passed; 7 failed; 0 skipped**，
  恰七新探针（六形 verified、bytes_into runtime
  store to non-pointer），两对照基线 pass，无 flaky。
- 手工 pass-after：解释器 bytes5 五参 `hello|5` rc0
  （fail-before exit 1）；多词形 check 响亮
  `error[ForbiddenSyntax]: multi-word operand 'addd a, b'`
  等；`foo.bar`/引号 check OK。
- pass-after 全量首轮 770/1（唯一 `ssh server openssh
  pubkey interop` 预存 flaky），复跑
  **771 passed; 0 failed; 0 skipped**，无失败名
  （总数 771 = 基线 762 + 9 新探针）。

## 残差

- 单 token 垃圾面残留（foo.bar/1.2.3 仍吞），B 全严
  待 muse 裁单 token text 面去留（评估已登记）。
- asm 分叉未变（bool_into segfault、bytes_into 负
  len/cap 不钳制，emit_asm 归属待裁既有项）。
- recv/read cap sentinel 待裁不变（63269）；未知指针洞
  B 暂缓、AGENTS.md deferred 未变；剩余 stub 209 名
  全已裁强符号/不镜像集。
