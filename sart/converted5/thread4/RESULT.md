# sart 第五轮 线程4/8 emit_function 剩余全清接 emit_call（2026-12-31）

帮助对象：我自己后端。结论：**emit_function 分派层 stub 全清**
（`panic!("STUB` 计数 0，Body 42 变体分派臂 42/42 无缺），
Call/Panic/Release/Op/Call_indirect 栈参/Sa_regalloc.areas
全部接真实现；rattle+.rti 探针 **154 项 exit 42**（round4
thread1 原 76 项 + 本轮 78 项），首编 0 错误，负控 1 字节级
变异（panic status +128→+129）被探针检出 rc72、恢复后回 42。
产出只在本目录，未 push，未改 sart-wt（git status 空），
bob/sci 未碰。默认不可变 + let mut（仅循环计数/累加器）。

## 清掉的剩余（源 lib/emit_asm.ml，基线 baf3c71）

- **Call 臂 5976-6038**：modify inline 选中（modify_inline &&
  ocaml_modify_st && dst None && 3 参）+ slow_label 合成
  （未声明→`sa_f_ocaml_modify_slow`，声明 body/@export→sa_f_，
  @extern→裸名，komodo 79183 注释原样保留）；alloc_st inline
  选中（dst Some + alloc_st_shape + callee 非 fallible/非
  F32/F64/Void + alloc_st_selected）+ census 四计数写入
  （eligible/selected/loop/small，All 只计 selected）；其余
  平 call 且 alloc_st 形状合格时 census eligible+1。
  接 round4 thread2 emit_call/emit_modify_inline/
  emit_alloc_st_inline（1509-1836）+ census 全局/访问器。
- **Op 臂 5936-5937**：接 emit_op（931-1508，round4 thread2
  op-only 尾段 trunc_op..end）。
- **Panic imm32/stub 臂 6089-6106**：imm32 开时常数 code 折
  status=(code&127)+128；panic_stub 开（默认，EmitOpts 新增
  panic_stub_on=true 对 SA_PANIC_STUB<>"0"）→ `jmp sa_pk_<st>`
  + panic_stubs 全局登记；关→内联 mov edi,status；其余通用臂。
  尾发 emit_panic_stubs（146309-146326：排序、object COMDAT
  pushsection/.globl/.hidden/popsection、发后 reset）。
- **Release_prov.extend**：lib/release_prov.ml 342 行全转
  src/release_prov.rt（560 行）——home-slot provenance、
  escape 扫描逐臂、重叠写判定、fixpoint、union-find 多重
  Release 组剪枝。alloc_roots 接真 extend（4123-4142 lazy
  语义保留：无 heap alloc dst 不建集不剪枝；roots 空 extend
  直接返回）。偏差明示：~single 闭包→恰一次定义集；
  (string*int64) 表→Vec 元组线性查；writes 顺序正序（消费者
  顺序无关）；find 迭代压缩。注：链式 home 经 store 中间
  load 时，源规则 escape_value 使中间 load 逃逸、链不成立，
  照源转（fixpoint 本身已转）。
- **Sa_regalloc.areas 写 4085-4086**：prescan 写模块全局
  （set/sa_regalloc_areas/reset 访问器，reset 对 146265）。
- **Call_indirect 栈参**：真 emit_call_args（1510-1583，
  >6 参右到左 push、dynamic 奇数 extra 对齐 pad）+ call 后
  `add rsp, cleanup`，删 >6 panic stub。

## 拼接方式（tools/splice.py，机械变换全断言）

基底 round4 thread1 emit_function.rt（4105 行，Alloc/融合已转）
+ thread2 emit_op 尾段 + emit_call 并入同模块（FnCtx/load_op/
store_op 用 emit_function 自有版，不引第二套 fnctx）。
变换：emit_op 的 load_op 34 处、emit_call 的 load_arg_op 3 处
补显式 imm32 参（thread1 显式旗约定，代 OCaml imm32_mov_on
全局读）；四入口签名加 imm32；imm_val→imm_val_op 避重名；
重复 AllocStMode/alloc_st_shape 丢弃（基底已有同形）。
dispatch/prescan/alloc_roots/EmitOpts 编辑为精确字符串替换，
每处断言恰匹配 1 次。src/emit_function.rt 5481 行。
sa_types/syntax 原样拷贝（md5 与 round4 thread1 一致）。

## 探针（src/main.rt，154 项，exit 42，二进制 782,904B）

本轮 78 项：plain/extern/fallible/F64/dst-None call、8 参栈参
push 序+cleanup、dynamic 7 参 pad、modify inline 三形
（未声明 slow/extern slow/关）、alloc_st All/Off/Hot-small/
Loop 四档 + census 四计数、bad shape(tag251)/fallible callee
回落平 call、Call_indirect 8 参/dynamic 7 参、Op add/sdiv/
fadd、Panic stub 登记+尾发+object COMDAT+reset、imm32 内联、
通用臂两形、Release heap/arena/stack/assign 别名/双重释放
剪枝/home-slot 继承/别名组双释放全剪/escaped home/仅存 0
未接地/窄重叠写取消资格、areas 全局写与空写。
构建 `python3 tools/splice.py && python3 tools/make_main.py
&& python3 build.py`，编译约 0.35s（.rti 复用 --unproved）。
非与 OCaml 差分 oracle（期望按源逐行手推 + thread2 已有
64/64 精确文本断言垫底），未冒认字节等价；--unproved 无证明。

## 剩余（不在本线 179 行分派剩余内）

- 头部 pass 3565-3630（inline/mem2reg/cse/mirror/index/
  coalesce/tmp_color/move_elide）+ constprop 4092-4122：
  恒等。它们是 inline_asm/constprop_asm/数据流模块本体，
  emit_function 内只是调用点；constprop removed_uses 减法
  随 constprop 模块（恒等时两表为空、减法为 no-op，已注）。
- emit_asm_to 侧 census 打印（146303）/panic stub 尾发调用点
  归组装线：本线已备 alloc_st_census_get/emit_panic_stubs
  访问器，组装时接。
下一步：整链组装换本版 emit_function+release_prov，
Call/modify/alloc_st 程序端到端差分。
