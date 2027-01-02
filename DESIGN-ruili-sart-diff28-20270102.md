# DESIGN ruili-sart 段28：tracked types 5件 2027-01-02

基线 76cc0fdb（段27 match354/cc_fail0/mismatch2，
ocaml_reject_sart_run5）。5件逐件（diff27-out）：
zext u8/i64、shr u16/u8、zext u64/i8、
variadic i64/f64、zext u64/i8（循环回边合并）。

## OCaml口径（emit_c.ml 66208-67043，只读）

per-register tracked types flow-sensitive may-analysis：
env_in每指令 reg->type set，join=union，定义strong
update，params种子，worklist CFG后继（jmp/br/br_null/
return/panic）。updates_of：alloc ptr、load ty、
cmpxchg/atomic_rmw ty、borrow/assign传播、op按
float/compare/conversion/unsigned类定dst、ptr_add ptr、
call return_ty（fallible payload另表供try）、
call_indirect i64、try取payload、raw/assume ptr、
rdtsc u64。value_tys缺省 i64、const/text ptr、
float f64、imm i64。

消费者拒绝（文案逐字）：
- zext：lhs widths dedup非单值拒 mask width。
- div/rem/lt/gt：sign class（u8/16/32/64 vs 其余）
  非单值拒 signedness；shr先sign、unsigned再width
  （lshr只width）。
- variadic extra（args超params）：float与非float
  混拒 argument form；全float转sa_f64、全ptr转void*。
  注OCaml此检在extern call路径；sart variadic面在
  ec_call_expr/ec_r18 extras。

## sart现状与最小对齐

sart全槽uint64无tracked面，ec_op_expr zext按target
width mask、shr逻辑移、variadic靠ec_reg_float
flow-insensitive近似。最小对齐=只加拒绝检、不改
发码：ec_emit_function入口跑同形may-analysis，
消费者冲突返Err（caller拼 error: build-c: 前缀，
文案与OCaml逐字同，含type名序）。type名序：
OCaml join fold prepend，序依赖到达序；探针核对
5件文案，序不同登记不冒认identical。

风险：分析与OCaml updates_of有差会误杀match件；
478重跑同口径验 match354 不降、ocaml_reject 5->0
转both_reject。发码不变故hello/fib字节应不变。
