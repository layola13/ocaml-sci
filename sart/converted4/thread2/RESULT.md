# sart 第四轮 线程2/8 emit_call/modify_slow/alloc_st（2026-12-31）

帮助对象：我自己后端。结论：**emit_call/modify/alloc_st 子集全量转完，
探针 64/64 精确 asm 文本断言 exit 42，首编 0 错误。** 产出只在本目录，
未 push，未改 sart-wt（只读），bob/sci 未碰。
源基线：sart 头 1b3f2b0（round3 合入），lib/emit_asm.ml 146,801 行。

## 转完（源 1509-1836 共 328 行 → emit_call.rt 384 行）

- arg_regs（1509）→ arg_reg(i)（rdi/rsi/rdx/rcx/r8/r9 同序）。
- emit_call_args（1510-1583）：0-6 参寄存器 a0..a5；>6 栈参右到左
  push（arg7 落 [rsp]），pin 直 push、stale/未 pin 推 qword ptr 槽、
  imm32 直 push、其余经 rax；dynamic 奇数 extra 8B 对齐 pad；
  返回 rsp cleanup（8*extra+pad，≤6 参为 0）。发射序与
  load_arg_op 副作用序同源（pad→栈参 RTL→a0..a5）。
- emit_call（1585-1613）：flush_elide&&preserve_pins 才免 flush；
  call+cleanup add rsp；preserve→reload_hint 清空、否则
  invalidate_pins；dst None 清 rax_cache、fallible
  movsxd+status 槽+rdx 值、F32/F64 movq rax,xmm0、普通 rax 存槽。
- emit_modify_inline 含 modify_slow 路径（1615-1746）：[rsi]=rdx
  先无条件存；odd/zero done；nursery [st+840,st+848) 内外与 slot
  判定；marking st+872；慢路 flush dirty 非 stale pin→
  call slow_label→全 pin reload；flush_elide 外前后 flush/invalidate；
  reload_hint 清空、rax_cache 清空。标签 modify_done/marking/slow
  fresh id 序同源（done,marking,slow）。
- alloc_st_mode（1748-1752）→ AllocStMode::Off/Loop/Hot/All
  （与 round3 thread3 emit_function 命名对齐，便于合入）；
  alloc_st_census_on/census[4] 全局（1754-1756）→
  LazyLock<Mutex<>> + get/set/incr/reset 访问器。
- alloc_st_shape（1758-1767）：4 参、n/tag/zero 常量、zero=0、
  0≤n≤256、0≤tag≤255、tag≠251，Imm/Imm_u 两形。
- emit_alloc_st_inline（1769-1836）：预检 st+232 pending、
  st+128 flags 73、信号 st+1104/倒数 st+792、nursery fit
  st+856/848（total=(n+2)land-2、bytes=total*8）；提交 bump 指针、
  倒数递减、header (n<<10)|tag、bitmap u8 RMW、计数
  st+88/144/1272；慢路 pin flush/call/reload；reload_hint 清空、
  rax 存 dst。标签 slow/fit/nodec/done fresh id 序同源。
- 机器审计：源段 69 个不同 asm 字符串字面量在本文件全部出现，
  缺失 0。默认不可变：let mut 仅 9 处（循环计数+ census 锁守卫），
  其余变更全经 &mut FnCtx。接线复用 round3 定版 sa_types/syntax/
  emit_fnctx/emit_op（原样拷贝），rattle+.rti 探针（--unproved）。

## 偏差（明示）

- OCaml 标签参数 → 位置参数；arg_regs 数组 → arg_reg(i) 函数；
  参数表长度 match → 索引遍历（发射序/副作用序不变）；
  List.iter ctx.pins → 索引循环克隆 (name,pin)（round3 fnctx 式）；
  modify/alloc_st 共用慢路 pin flush/reload 抽成两 helper
  （源为两处同文 List.iter，文本逐字同）。
- census 全局 ref/array → Mutex 访问器：源 6013-6031 写入点与
  145665/146303 读写点（emit_function/emit_asm_to 线程）合入时
  须改走 alloc_st_census_on()/incr/get/reset。
- --unproved 无证明覆盖；探针为自写精确文本用例（期望按源逐行
  手推），未与 OCaml 版做差分 oracle。

## 亲测（compile.log）

rattle + pilot pre/*.rti 复用（--unproved）：构建 rc=0 约 0.21s，
bin/probe_emit_call 289,968B，64 项断言 bad=0 exit 42。覆盖
arg_regs、call_args 0/1/3/6/7静/7动pad/8动/9参 cleanup、
栈参 pin/stale/槽/大 imm 四形、emit_call 普通/None+cleanup/
fallible/F64/F32/preserve 两档、modify elide/非 elide 全文+
慢路 stale 跳过、alloc_st_shape 接受/拒绝矩阵 10 例、
alloc_st n=3 全文/n=0 pin dst/n=256 header+bytes+census 全局+模式。

## 错误

首编 0 错误，无修复轮，无运行失败。

## 剩余

本子集剩余 0。emit_asm 全文件约 145k 未转中本轮销 328 行，
余约 144.7k（与并行线程重叠口径以合入轮为准）：数据流分析
1837-3564、emit_function 主体剩余（含 Call 臂分发 5976-6038：
modify/alloc_st 选中判定、slow_label 合成、census 写入，接本轮
emit_call/emit_modify_inline/emit_alloc_st_inline）、
emit_builtins 模板主体（约 13 万行大头）、emit_asm_to。
下一步：emit_function Call 臂接本轮三入口 + census 访问器切换。
