# RESULT ruili-c repeat count 上限段 2026-12-19

基线 ruili-c 头
`4cc9f7ef720bb30c631a875cefec50ae69341431`（已推送远程，
全量 837/0），本机 `~/workspace/ocaml-sci`，工作树干净，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按
派工走）。先读 residual-overview 与 repeat 评估 RESULT。
scratch `~/workspace/ocaml-sci-tmp/repeat-cap/`。

## 实现

flattener repeat 落点 count 改 int64 域校验
（lib/flattener.ml +12/-4）：count<0 trap 原文案不变；
count>1073741824（1 GiB 注册表形）trap Forbidden_syntax
`repeat count must be <= 1073741824`，校验在 Int64.to_int
之前，超 int 范围形不截断。边界 count=1073741824 本身
合法保留。超限形此前解释器实分配、build-c 展开 OOM、
asm `.fill` 一行，资源面分叉；现三端同响亮。合法大
repeat（如 512 MiB）C 展开巨文件/OOM 根治未做
（总览请 muse 裁，不在本段）。

## 探针与全量

新探针 test_parser 三例：count 1073741825、2147483648
两形 expect_trap Forbidden_syntax；count 1073741824
边界 expect_ok（parse+verify，不实分配）。

- fail-before：**838 passed; 2 failed; 0 skipped**，恰两
  新探针（expected trap but verified），无 flaky。
- 手工 pass-after：over 形 check/build-c/build-asm 均
  rc1 同文案 ForbiddenSyntax；ok 形三路 rc0。
- pass-after：**840 passed; 0 failed; 0 skipped**，无失败
  名（840 = 基线 837 + 三新探针；suite 残留已删未提交）。

## 残差

- repeat C 展开根治、unknown B、AGENTS B 待 muse 裁；
  recv sentinel 待裁不变（63269）；剩余 stub 209 名
  全已裁集。
