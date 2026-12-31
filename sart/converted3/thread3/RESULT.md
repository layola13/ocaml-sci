# sart 第三轮 线程3/8 emit_function 其余主体（2026-12-31）

帮助对象：我自己后端。结论：**emit_function 主体子集转完，
rattle+.rti 探针 39 项 exit 42**。产出只在本目录，未 push，
未改 sart-wt，bob/sci 未碰。默认不可变 + let mut（仅对应
OCaml ref/mutable/Hashtbl/while 计数处）。

## 转完（src/emit_function.rt 2709 行，含线程4 fnctx 定版复用）
接真 syntax ADT（线程1 syntax.rt/sa_types.rt 原样拷贝），不再用 stub 类型。
本轮新转 emit_function 内约 1484 行源：
- prescan 3675-4091：fallible_payload/set_ty/value_ty_of、loop_bonus、
  alloc_st_selected、计数器、callee/const 缓存、融合计数+类型双遍
  （含源中重复类型遍、status_cands 双推原样）、status 槽、stack 区、frame
- is_alloc_root 基础 4123-4142（Release_prov.extend 标注 stub）
- pin 选择 4143-4338（across-call、候选 rank、r15 第五 pin 门、census）
- label_dirty 数据流 4339-4476（transfer 全臂、worklist）
- SA_SLOT_SHARE 4477-4577
- ctx 构造+序言 4578-4615（dynstk 清零、参数落槽含栈参）
- next_label_mem/emit_cond_jump/clear_*/cmp_dead_after/pending 4616-4801
- 主循环头 4802-4820（scan_reload_hint、pending flush）
- 分派子集 5788-6288：Load/Store/原子/Fence/Borrow/Move/Release/
  Assign/Ptr_add/Jmp/Br/Br_null/Call_indirect(≤6参)/Try/Early_return/
  Panic 通用臂/Panic_msg/Return/强转/无操作/Assert_pred/Memcpy/
  Memmove/Memset/Rdtsc/Va_op/Label/Native + 尾声
函数外辅助约 446 行：collect_regs_in_inst、inst_reads_writes、
load_op/store_op/emit_load/emit_store 等、fn_label_in、alloc_st_shape、
scan_reload_hint。env SA_* 旗改 EmitOpts 调用方传 bool（线程4 先例）。

## 探针（src/main.rt，39 项，exit 42）
循环函数全程 emit（序言/pin/标签/尾声文本断言、pins=3）、prescan
计数/类型/loop_bonus、label_dirty 含 L、fallible status 候选双推=2
且 status 槽已分配、stack 区 100→112 与 dyn 栈登记、alloc_st/clear
谓词、cmp_dead、slot_share 两块同槽共享、第二函数覆盖
Fence/Memset/Memcpy/Rdtsc/atomic_rmw/cmpxchg/Assert_pred/Native/Br_null。
构建 python3 build.py，编译约 0.19-0.29s（.rti 复用 --unproved），
二进制 490,504B。非与 OCaml 差分，未冒认字节等价。

## 错误（实测并已修）
首编 3 错：RegInfo 字段可见性 2、emit2 借用 1；探针期望 1 处
（I64 load 为 mov rax,[rax] 无 width，与源一致，改探针）；Assert_pred
字段名 1。修后 0 错。

## 剩余（emit_function 内约 1146 行，stub 命中即 panic 不静默错发）
- 头部 pass 3565-3630（inline/mem2reg/cse/mirror/index/coalesce/
  tmp_color/move_elide）+ constprop 4092-4122：现恒等
- 融合窥孔 4821-5787（pending/word_copy/exn/bool_tag/tick/index/
  fused 主体 + Alloc 两臂 5355-5787）：约 967 行，最大块
- Call 臂 5976-6038（emit_call/modify/alloc_st inline）、Op 臂
  （emit_op 他线程）、Panic imm32/stub 臂 6090-6106
- Release_prov.extend、Sa_regalloc.areas 全局写、emit_call_args 栈参
下一步：Alloc 臂 → 融合窥孔 → Call 臂接 emit_call。
