# RESULT ruili-c emit_c div 符号性修复段 2026-12-19

基线 ruili-c 头 `23815033659f8a7d59c471203803a36647adaa5e`
（已推送远程，全量 798/0），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工
走）。先读 merge/unknown 评估 RESULT 全文；本段即其顺带
发现的 emit_c 通用 div 符号性直行分叉独立小段。

## 实现

`lib/emit_c.ml` op_expr（+78/-17）：通用 div/rem/shr/lt/gt
按 lhs tracked 符号类选形，镜像解释器 eval_op 与 emit_asm：
无符号 lhs（U8/U16/U32/U64）走无符号除/余/比较、逻辑 shr
并掩到 lhs 宽度；其余走有符号、算术 shr。sdiv/udiv/srem/
urem/slt/ult/sgt/ugt 等显式形不变。lshr 同掩 lhs 宽度
（解释器/asm 同口径，旧 C 不掩）。merge 时 lhs 多 tracked
类型：符号类不一致（div/rem/shr/lt/gt）或逻辑移位掩宽
不一致（shr/lshr）响亮 Emit_error，不挑路径；同符号类
不同宽度（u32/u64 div）照常。顺带同表达式修有符号
INT64_MIN/-1：旧裸 C 形 UB，变量形 -O1 实测 err；现守卫
回绕（div 保留 INT64_MIN、rem 0），与解释器/asm 一致，
除零 panic 100 不变。

## 探针与全量

新探针 9 例入 test_sci emit_c 组：generic_signedness
14 检查（u64 -7 位形 div/rem/shr/lt/gt 无符号形、i64
有符号对照、sdiv/udiv 显式对照、u8 参数 300 shr/lshr
掩宽 22）、div_overflow_c（变量 INT64_MIN sdiv/srem
回绕）、merge_div_unsigned_widths 同符号 merge 对照、
merge 符号冲突五形 + shr 掩宽冲突 emit_fails。期望先
手工核解释器 ok、C err（scratch
`~/workspace/ocaml-sci-tmp/emit-c-div-sign/`）。

- fail-before：**798 passed; 9 failed; 0 skipped**，恰九
  新探针，无 flaky。
- 手工 pass-after：probe/ovf2 C ok rc0；merge_div2
  build-c 响亮 sign conflict rc1。
- pass-after 首轮 805/2（core_pty + tls mtls 预存
  flaky），复跑一轮被 runtime 重启打断（登记），再跑
  **807 passed; 0 failed; 0 skipped**，无失败名
  （807 = 基线 798 + 九新探针）。suite 残留已删未提交。

## 残差

- merge A（emit_asm 流敏感移植）、unknown B 暂缓、
  stack_alloc+@const 小段仍待 muse 裁（评估 RESULT）。
- recv sentinel 待裁不变（63269）；AGENTS.md deferred
  未变；剩余 stub 209 名全已裁集。
