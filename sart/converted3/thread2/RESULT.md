# sart 第三轮 线程2/8 emit_op（2026-12-31）

帮助对象：我自己后端。结论：**emit_op 全量转完并接上真 syntax/fnctx，
探针 80/80 精确 asm 文本断言 exit 42，首编 0 错误。** 产出只在本目录，
未 push，未改 sart-wt（只读），bob/sci 未碰。
背景注：任务给的 sart861f4d6 本地无此头，实际 sart 头 a4a8ac2
（round2 合入）；源行号以该头 lib/emit_asm.ml 为准。

## 转完（源 875 行 → emit_op.rt 1327 行）

- helper 634-930（297 行）：mov_reg_prefix/suffix、emit_mov_slot、
  imm32_mov_on、reg32_of、emit_mov_imm、emit_lea、load_op、load_arg_op、
  store_op、imm32_opt、compare_cc、invert_cc、is_int_compare、mask_imm、
  mask_imm_of_bits、needs_truncation、local_label、add_local_label、
  ret_label、width_suffix、reg_low、emit_extend、mem_ref、add_mem_ref、
  emit_load_mem、emit_load（含 fallible status/value 两路）、emit_store。
- emit_op 931-1508（578 行）全部 op 臂：pin-direct 与 rax 两形
  add/sub/mul/and/or/xor（lea 折叠、交换律折叠、mul 强度削减
  pow2/0/3/5/9）、div/rem 家族（pow2 强度削减含 srem 符号序列、
  idiv 除数 -1 wrap 守卫标签）、neg/not、移位（pin-direct imm 与 rax
  两形、窄类型逻辑移位掩码）、整数比较、float 四则、fneg btc、
  fcmp NaN 修正、trunc/zext/sext、fptosi（u64 路）、sitofp、uitofp
  （f32/f64）、fptrunc、fpext、bitcast 三路、ctsel、ctsel_mask。
  机器审计：58 个 OpKind 中 52 个有臂，6 个 v128
  （add/sub/mul/shuffle/extract_lane/insert_lane）与 OCaml 同走
  emit_error 不支持臂。
- 接线：emit_fnctx.rt（394 行）= round2 thread4 fnctx 定版
  （HashMap 容器、pin 状态机、SlotAlloc、make_ctx）去掉
  PrimType/FuncSig/Value 桩，改接真 sa_types/syntax（thread1 全转版
  原样拷贝）；loop_bonus/frame/stack_area 未带（emit_function 线程）。
  默认不可变：emit_op.rt 仅 3 处 let mut（pow2_k 计数等），
  其余变更全经 &mut FnCtx。

## 偏差（明示）

- Emit_error 异常 → panic!（消息文本相同）；实测 panic 为非法指令
  退出 132 且消息不打印，调用方不可捕获——合入时若需错误恢复
  须改 Result 线程化。
- imm32_mov_on 模块初始化读 env → LazyLock<bool> 一次读，
  SA_IMM32_MOV=1 判定相同；实测置位后 mov eax/ecx 32 位形生效
  （探针默认期望 3 处 diff，正是该形，见 compile.log）。
- match guard → if/else 链（求值序同源）；闭包
  trunc/b_required/pow2_k/imm_val/emit_and_mask → 普通 fn 显式传参。
- --unproved 无证明覆盖；探针为自写精确文本用例，
  未与 OCaml 版做差分（字节 oracle 待合入轮）。

## 亲测（compile.log）

rattle + pilot pre/*.rti 复用（--unproved）：构建 rc=0 约 0.19s，
bin/probe_emit_op 318,072B，80 项断言 bad=0 exit 42。覆盖 pin-direct
自加/lea/mul pow2/零/imul/交换折叠/非交换回退、rax lea/mul 强度、
截断目标、div/rem pow2 与寄存器形及 wrap 标签、移位掩码、比较 cc、
float/fcmp NaN、六类转换、bitcast 三路、ctsel 两形、load/store/
load_arg/emit_load/emit_store 全形与 helper。
负例 bin/probe_neg：v128 op 与缺第二操作数均 panic exit 132
（与 OCaml emit_error 同臂）。

## 错误

首编 0 错误，无修复轮。唯一实测意外即上 panic 消息不打印（132）。

## 剩余

emit_asm 146,801 行中本轮 875 行 + 前两轮约 770 行，剩约 145,100 行：
emit_call_args/emit_call/modify/alloc_st（1509-1836）、数据流分析
（1837-3564）、emit_function 主体（3565-）、emit_builtins 模板主体
（约 135,853 行）、emit_asm_to。下一步：emit_function 主发射循环
接本轮 emit_op + emit_load/store，prescan 接 SlotAlloc。
