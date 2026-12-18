# RESULT ruili-c merge/unknown/stack_alloc/@const 评估段 2026-12-19

只读评估，无代码改动。基线 ruili-c 头
`a79b39f3eefbac508f17b08ae0e08a544b3bfe7d`（已推送远程，
全量 798/0），本机 `~/workspace/ocaml-sci`，工作树干净，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工
走）。探针 scratch `~/workspace/ocaml-sci-tmp/merge-unknown-eval/`
（probe.py/probe2.py/probe3.py + .sa/.c/.s，解释器/build-c/
ASan/build-asm+真 libc 四路；printf 解释器未知 extern，
裁判缺席，以 build-c 为准）。

## 1. 文本序 merge 分叉（emit_asm）

`lib/emit_asm.ml` reg_ty 是单趟文本序扫描（约 68 行），
后定义覆盖先定义，与执行路径无关。消费者两处：
emit_op lhs（zext 掩宽、div/rem/shr/gt/lt 符号性）与
variadic extra 分类（printf xmm/GP）。emit_c 已是流敏感
may-分析（env_in/successors/updates 约 300 行），merge
冲突响亮 Emit_error。实测：

- merge_fi（float 路径，int 分支文本在后）：asm
  `f=0.000000 d=0` 静默错值；C 响亮
  `variadic extra tracked types conflict (i64/f64)`。
- merge_if（int 路径，float 分支文本在后）：asm
  `d=125760469706936 f=0.000000` 静默错值；C 同响亮。
- merge_loop（回边 merge，printf 在环内）：asm
  `f=0.000000`；C 同响亮。
- merge_zext2（i64 300 路径，u8 load 分支文本在后）：
  解释器 ok（z=300），asm err（按 8 位掩成 44），C 响亮
  `zext lhs tracked types conflict (u8/i64)`。
- merge_same 对照（i32/i64 同类）：C/asm 均 `d=7` ok。
- merge_div2（u64/i64 load merge 后通用 div）：解释器
  ok，asm err（文本末态 i64 有符号除），C 亦 err——
  但 C 是另一缺陷，见下。

顺带发现 emit_c 通用 div 符号性直行分叉：
div_u64_straight（load u64 后 `div x, 2`，x=-7 位形）
解释器 ok（无符号商）、asm ok、C err。emit_c op_expr
Op_div/Op_rem 恒有符号、Op_shr 恒逻辑、Op_gt/lt 恒
有符号，不看 lhs_tys；解释器/asm 按 lhs tracked
符号性。直行形即静默错值，非 merge 专属。

定价：
- A 移植流敏感分析到 emit_asm（镜像 emit_c env_in/
  successors/updates，emit_op/emit_call 改收 per-inst
  类型集，冲突响亮）：约 250–400 行 OCaml + 探针。
  与 C 口径一致，唯一不缩表面方案。
- B 文本序冲突响亮（同寄存器全函数出现异型定义即
  Emit_error，约 20–30 行）：误杀顺序重定型（解释器
  frame_ty 顺序更新合法）与同类 merge，表面收缩，
  不推荐。
- C 保现状登记：零成本，静默错值留存。
- emit_c 通用 op 符号性修复（op_expr 已有 lhs_tys，
  div/rem/shr/gt/lt 按符号类选形、merge 符号冲突
  响亮）：约 20–40 行，建议独立小段先行。
建议 A + emit_c 符号性小段，请 muse 裁顺序。

## 2. unknown B（derived-pointer registration）

复测旧形（A+F 已落地后）：past_store/past_funnel_out
解释器 ok、C err、ASan heap-buffer-overflow；
past_load/past_funnel_in/int_roundtrip/mem_roundtrip/
malloc_past C plain 靠堆 slack ok、ASan overflow；
before_base 解释器 panic 101 exit 229、C segfault；
freed_load 解释器 panic 105 exit 233、C err、ASan
use-after-free；wild_int 解释器 runtime exit 1、C
segfault；escape_heap 本轮三端 ok。asm 侧 16 MiB
arena slack 使 past/before/freed 多形 ok（与解释器
trap 口径分叉但不崩），wild segfault。

B 定价不变：ptr_add 改走 helper（emit_c 一处发码 +
通用 add/sub 指针形需 tracked 判定），base 命中注册
区间则插入 derived 条目（base/size/generation），
lookup 在 exact/interior 后查 derived。约 150–250 行
生成 C + 发码。硬点仍是增长与失效：环内 q=p+i 每轮
一条目无界增长；free 须 generation 校验或扫除，
地址复用防旧 provenance 复活。语料 ptr_add 仅
examples 1 处，覆盖面即手写 slack 形。before_base
可随 B 转 panic 101；int_roundtrip/wild/freed 本体/
host 指针不覆盖。
建议：past-tail 算术解引用若不裁为支持面，B 继续
暂缓（A 保登记）；若裁支持面，B 全价接受增长协议，
请 muse 裁。

## 3. stack_alloc 对齐

常规形无问题：立即数与动态尺寸均向上取整 16
（8/16/24、dyn8、8x2、环内 3 次后 printf %f 三端
一致 ok）。边角三形分叉：
- stk0（stack_alloc 0）：asm segfault（立即数路
  `max 8 sz` 只减 rsp 8，call 处错位 8，libc
  printf movaps 崩）；C ok，解释器 ok（printf
  缺席，alloc 本身合法）。
- stk_neg（stack_alloc -8）：解释器/C panic 107
  exit 235；asm segfault（同 sub 8 错位，且无
  尺寸检查）。
- stk_dyn_neg（动态 -8）：解释器/C panic 107；
  asm 静默接受（取整得 0→16）printf 正常。
修复定价：立即数路下限改 16、负尺寸发 panic 107
出口（exit 235）；动态路加 [0,1GiB] 检查同出口。
约 15–25 行 emit_asm。建议做小段。

## 4. @const NUL

emit_c 字节 const 已带尾 NUL（不计注册尺寸）；
emit_asm `.ascii` 无尾 NUL（texts 有 `.byte 0`，
consts 无）。实测：
- const_nonul（PA="AAA" 相邻 PB="BBB\0"，%s PA）：
  C `s=AAA`，asm `s=AAABBB` 读穿。
- const_fmt_nonul（格式串无 \0 相邻 ZZZ）：C `hi`，
  asm `hi\nZZZ`。
- const_empty（空 const 相邻 BBB）：C `s=[]`，
  asm `s=[BBB]`。
修复定价：字节 const（含 repeat/空）后补 `.byte 0`，
约 2–4 行；vtable 不动，SA 可见长度不变。建议做，
可与 stack_alloc 同段。

## 全量与产物

全量 **798 passed; 0 failed; 0 skipped**，无失败名，
与基线一致（suite 残留已删未提交）。
本 RESULT 单提交收尾，bundle 更新（prerequisite
30b3d93）。

## 残差

- 四项建议请 muse 裁：merge A、emit_c 符号性、
  unknown B 暂缓/支持面、stack_alloc+@const 小段。
- recv sentinel 待裁不变（63269）；AGENTS.md
  deferred 未变；剩余 stub 209 名全已裁集。
