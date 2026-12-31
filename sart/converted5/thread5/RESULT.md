# sart 第五轮 线程5/8 数据流分析子集（2026-12-31）

帮助对象：我自己后端。结论：**mem2reg+coalesce 全量转完（源
2475-2892 共 418 行 → src/dataflow.rt），探针 37/37 exit 42，
首编 0 错误。** 产出只在本目录，未 push，未改 sart-wt（只读，
头 baf3c71），bob/sci 未碰。

## 选子集理由

1837-3564 共 1728 行中，collect_regs_in_inst / inst_reads_writes /
cov_* / scan_reload_hint（约 273 行）第四轮 thread1 已随
emit_function 转过，不重复计数。本轮转头部 pass 管线最前两个
真变换（emit_function 3568-3604 顺序 mem2reg → … → coalesce，
第四轮 thread1 里还是恒等 STUB）：

- mem2reg_on（2475）：SA_MEM2REG≠"0"，LazyLock 一次读（同 OCaml
  模块初始化读）。
- mem2reg（2476-2637）：8 字节 stack_alloc 标量槽提升为
  `dst#m2r` 变量（alloc→var=0、store→var=value、load→dst=var、
  release 改名）；资格判定全保留：单 def、非参数、无 Native/Va_op
  bail、仅 offset0/I64/非 take load 与 offset0/非 move/ty None|I64
  store、stored 值非 ptrish（alloc/ptr_add/borrow/cast/load-ptr，
  含一层 assign 间接）、loaded 值不被解引用（ptr_used）、逃逸
  （其余任何提及）即 bad、名字碰撞逐个加 `#`。
- coalesce（2638-2892）：距离 ≤32 拷贝链三形态全保留——(1) 单
  def/单 use 改名定义（Op/Assign/Load/Ptr_add/Borrow 才可改名，
  Alloc/Call/Cmpxchg/Try 永不改名）、(1b) 重用临时名局部形（直段
  最近 def、段内 src 读须为纯值形、dead_after 有界 CFG 可达
  ≤2048、Release/Move 读不算 use、Native 阻断）、(2) dst 单到达
  use 代入（Op 操作数/Br cond/Return 值，src 未重写、uses>1 时
  512 内 dst 再读检查）；>4096 且无分支早退、Release/Move 读不计
  uses、拷贝擦除为 dst=dst 自赋值，均同源（含 form2 `u>0` 原样）。
- 依赖 inst_reads_writes（1891-1954）随模块复制（第四轮已转，
  本轮恢复 OCaml cons 逆序，探针断言逆序）。

## 偏差（明示）

- instruction array → &Vec<Instruction> + [lo,hi)；Hashtbl →
  HashMap（cands 的 bool ref → bool 值）；返回
  Option<(Vec<Instruction>,i64,i64)>，Some 时 lo'=0、hi'=n 同源。
- OCaml Hashtbl.iter cands 顺序不定：promoted 变量名只依赖 dst 与
  固定 names 集，结果表与迭代序无关（已核）。
- OCaml 物理不等 `body != ins.body` → 结构不等/无条件替换：
  结构相等替换不可观察；coalesce form2 的 nb 在可达形状下必与
  原 body 不同（use 处必读 dst），changed 判定等价。
- --unproved 无证明覆盖；探针为自写精确渲染断言（期望按源逐行
  手推），未与 OCaml 版做差分 oracle。

## 亲测（compile.log）

rattle + pilot pre/*.rti 复用（--unproved）：构建 rc=0，
bin/probe 347,168B，37 项断言 bad=0 exit 42。覆盖
inst_reads_writes 逆序、mem2reg 基本提升+lo 偏移+输入不变、
名字碰撞、call 逃逸、ptrish 一/二层、loaded 解引用、参数槽、
I32/const_ref store、Native bail、无 alloc/alloc16、双槽一坏、
alloc+release、take/move/双 def、ty None+Imm_u8；coalesce
form1、touched 后 form2、form2 Op/Br、src 重写阻断、form1b
重用名、form1b src 活着阻断、Alloc 不改名、五形态 None、
dst 再读阻断、dst 重定义放行、距离>32、Release 不计 use；
mem2reg→coalesce 管线集成一例。SA_MEM2REG=0 复跑：两 pass
全关，正例全 None（bad=16，符合源门控）。

## 错误

首编 0 错误，无修复轮，无运行失败。

## 剩余（1837-3564 内）

本轮转 418 行；此前已转约 273 行（collect/reads_writes/cov/
scan_reload，第四轮 thread1）。**剩余 1037 行**：
compute_out_cov 2068-2112（45）、move_elide 2155-2474（320，
含 me_stats 全局与 at_exit）、tmp_color 2893-3039（147）、
cse_copy 3040-3198（159）、mirror_copy 3199-3450（252）、
index_disp 3451-3564（114）。
下一步：cse_copy/mirror_copy/index_disp（管线顺序在 coalesce
前）或 move_elide（依赖 cov_analysis，第四轮 thread1 已有）。
合入时 emit_function 头部 STUB 换 mem2reg/coalesce 真调用，
inst_reads_writes 与 thread1 版去重（注意本版逆序、thread1 版
正序，成员判定等价但须统一）。
