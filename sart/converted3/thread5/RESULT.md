# sart 第三轮 线程5/8 — obj_encode encode_inst + r/m 计划

帮助对象：自己后端（SA→ASM 直出 .o 编码层）。
源（只读未改）：`sart-wt/lib/obj_encode.ml` 2811 行，
sha256 `8c2150bd53bbf505…ff74657`。未 push，未碰 bob/sci（语料自写）。
复现：`python3 build.py && python3 diff_check.py`。

## 转完：encode_inst 块 1201 行全转（src 309–1509）

`parts/obj_encode_inst.rtfrag` 2093 行，含 r/m 计划
（scale/scratch/modrm/sib/mem_plan_into/rm_plan_into）、
emit_rm/emit_packed/emit_packed_imm、cc_code_at 全别名表、
encode_alu/mov/branch、lockable/string_op/sse_binary 表、
encode_inst 全助记符表（hot arms 顺序与源一致：mov/movabs/lea/
call/jmp/jcc/alu/test/shift/imul/movzx/movsx/push/pop/ret/xchg/
movsxd/leave/nop/fence 家族/int/mul 系/inc/dec/bt 系/cmpxchg/
xadd/setcc/cmovcc/string/SSE mov/movq/movd/SSE binary/cvt 系/
round/bsf 系/bswap/x87 常量/fld 系/fadd 系）。

附带转完（接 ADT 必需）：reg/pack 前置件 src 23–67（45 行）、
encode_item 胶水 1646–1671、bucket_of_parse_why 2629–2661、
入口 encode_classified/encode/encode_string_classified/
encode_string（2703–2764）。

接 obj_parse ADT：`obj_encode.rt`（3543 行，assemble.py 由
round2 thread7 core + 本轮 fragment 组装）直接
`use obj_parse::{Reg,Mem,Operand,Directive,Item}`，无镜像类型；
round2 core 的镜像 Directive 枚举已删，encode_directive 改匹配
obj_parse::Directive 变体；State 恢复 rm_scratch/rm_* 字段
（Bytes.t 32 → Vec<u8> 定长 32，标量原样）。默认不可变，
fragment 共 22 处 `let mut`（kind ref cell、扫描标志、字节拷贝
循环等），其余经 `&mut State`；fail 文案逐字保留为
`Err(format!(...))`，bucket 不变。

语义 delta（明说）：emit 路径经小 local Vec 把指令从 scratch
拷出（scratch 与 sections 同为 State 字段，借用不能并存）；
encode_string 先 obj_parse::parse 收 items 再逐个 encode，
parse reject 优先于更早的 encode reject（源是流式
parse_fold、按文本序首错优先）；items 按索引 clone 喂
encode_item。性能未对标，不声称追平。

## 探针亲测：三路全过，exit 42，20 项检查

`python3 build.py`（rattle `--unproved` + pilot pre/*.rti）：

| 路径 | build rc | run | 编译 | 体积 |
|---|---:|---:|---:|---:|
| 多 crate 源码（obj_parse.rt+obj_encode.rt） | 0 | 42 | 0.353s | 549,448B |
| obj_parse 真 .rti 复用 + obj_encode.rt | 0 | 42 | 0.316s | 575,312B |
| 双 .rti 复用（obj_parse.rti+obj_encode.rti） | 0 | 42 | 0.051s | 587,672B |

obj_encode 真 .rti 已生成：interface 28,410B、codegen-interface
10,122B、bodies 452,526B、object 566,347B，app 对双 .rti
构建+运行通过。探针（main.rt）编码 corpus.s（321 行自写语料，
覆盖上列全族 + mem 形/rip/label/绝对/SIB/disp8/32/高字节/
r8–r15/xmm15/st(i)/lock/rep/COMDAT/数据段）产 ELF 2896B，
encode(items) 路径逐字节一致，外加直接 encode_inst/
rm_plan_into 字节与错误检查、8 条错误路径 stage/bucket/why。

## 差分：与 OCaml 原版字节一致 ✅

`python3 diff_check.py`（原版 obj_parse/obj_encode 复制到临时
目录 ocamlopt，worktree 未动）：

- corpus.s：OCaml `SA_NO_REL8=1`（relax_text 未转，见剩余）
  对 rattle `bin/probe.o` **2896B，sha256
  `f661f482…a0e86f` 两边相同，byte_identical=True**。
- relax 开（已知差）：OCaml 2792B vs rattle 2896B，差 104B，
  即 relax_text 转完要闭的量。
- 错误差分 15 条（imm 溢出/lock/high-byte/.bss 指令/无宽度
  mem/rep/shift cl/重复 label/未知助记符/movzx 32/push imm/
  fild st/mem imm/test xmm/未定义 .L）：stage|bucket|why
  **15/15 逐字一致**（diff/*.out）。
- 口径：一个宽语料场景 + 15 错误形等价，不等于全表面等价；
  relax 开的整栈等价未证。

## 剩余：obj_encode.ml 约 348 行未转

- relax_text：1704–2017，314 行（aligns/label_seq/fshort 已在
  state 备好；转完 build_elf 恢复调用，corpus 差 104B 应闭）。
- encode_feed sink 路由：2778–2811，34 行（需 obj_parse
  LineSink 队列 API 对齐 + sk_last_label 源 bug 裁定，
  见 round2 thread6 NOTES）。
- 文件头/open/exception/fail 定义与段间空行约 22 行（结构件，
  已由 Result 通道替代）。

## 产出（本目录，未 push）

`obj_encode.rt`、`parts/{obj_encode_core.rt,obj_encode_inst.rtfrag}`、
`assemble.py`、`corpus.s`、`main.rt`、`build.py`、`diff_check.py`、
`obj_parse.{rt,rti,rtc,rtg,rts}`（round2 thread6 复制）、
`obj_encode.{rti,rtc,rtg,rts}`（本轮生成）、
`bin/{probe_src,probe_parse_rti,probe_both_rti,probe_errors,probe.o}`、
`diff/{errors_main.rt,ocaml_errors.out,rattle_errors.out}`、
`logs/*.log`。
