# RESULT ruili-c repeat A 解析期校验段 2026-12-19

基线 ruili-c 头
`b3cf8e19b09239a1e4b0f93b6b9151eb914d0821`（已推送远程，
全量 818/0），本机 `~/workspace/ocaml-sci`，工作树干净，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按
派工走）。先读 repeat 评估 RESULT 全文。scratch
`~/workspace/ocaml-sci-tmp/repeat-a/`。

## 实现

flattener repeat_info 落点前加范围校验（lib/flattener.ml
+10 行）：count<0 trap Forbidden_syntax
`repeat count must be >= 0`；byte<0 或 >255 trap
`repeat byte must be in 0..255`。覆盖十进制/0x/\x/字符
四种 byte 写法（校验在解析后统一落点）。零表面收缩：
非法形本无合法语义。count 上限/C 展开未做（评估请
muse 裁，不在本段）。

## 探针与全量

新探针 test_parser 六例：neg count、byte 300、byte -1、
byte 0x100 四形 expect_trap Forbidden_syntax；count0/
byte255、repeat:3 'A' 两对照 expect_ok。

- fail-before：**819 passed; 5 failed; 0 skipped**，恰四
  新探针（expected trap but verified）+ tls mtls 预存
  flaky（首轮被 runtime 重启打断，登记重跑）。
- 手工 pass-after：neg/b300 三路（check/build-c/
  build-asm）均 rc1 `error[ForbiddenSyntax]` 同文案；
  ok 形三路 rc0。
- pass-after：**824 passed; 0 failed; 0 skipped**，无失败
  名（824 = 基线 818 + 六新探针；suite 残留已删未提交）。

## 残差

- count 上限/C 展开根治、merge A、unknown B 待 muse 裁；
  recv sentinel 待裁不变（63269）；AGENTS.md deferred
  未变；剩余 stub 209 名全已裁集。
