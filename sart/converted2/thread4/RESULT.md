# sart 第二轮 线程4/8 emit_asm 定版（2026-12-31）

帮助对象：我自己后端。结论：**fnctx/Hashtbl/ref 容器等价设计定版并实测，
emit_function 核心子集转完编译+运行全过（exit 42）。** 产出只在本目录，
未 push，未改 sart-wt（只读），bob/sci 未编译未运行。
rattle + std .rti 复用（`--unproved`），默认不可变 + `let mut`/`&mut`。

## 定版结论（全部探针实测，非推测）

| OCaml | rattle 定版 | 实测 |
|---|---|---|
| `(string,'a) Hashtbl.t` | `HashMap<String,V>`（std） | new/insert/get/get_mut/contains_key/remove/clear/len/iter/entry 全通（probe_hashmap） |
| `(string,unit)` 集合 | `HashMap<String,bool>` | dirty/stale/reload_hint 三集合在主文件跑通 |
| `(int,'a)` 表 | `HashMap<i64,V>`，`get(&k)` | probe_hashmap |
| `Hashtbl.find`+Not_found 热路径 | `get`/`get_mut` match（无异常） | slot_op/info_of |
| `info_of` 建表后返记录引用 | contains_key 守卫 + `get_mut` 返 `&mut RegInfo` | probe_fnctx+主文件 |
| `mutable` 字段（tmp_counter/rax_cache） | 普通字段，经 `&mut FnCtx` 写（rattle 无字段级 mutable） | 主文件 |
| `mutable` 表字段整表替换（reload_hint/fallible_regs） | `ctx.reload_hint = HashMap::new()` | 主文件 3 处同源 |
| `表 option ref` 懒表（const_labels） | `Option<HashMap<..>>` 字段 + is_none 建表 | 主文件 |
| `int ref`/`list ref` 闭包捕获（next_slot/slot_order/intervals） | 显式结构体 `SlotAlloc` 字段；cons+rev → `Vec::push` 发现序 | 主文件 |
| 模块级全局表（const_alias/panic_stubs/me_stats） | `LazyLock<Mutex<HashMap>>`；`lock()` 直接返 guard 无 unwrap；`HashMap::new` 非 const 不能裸 static（探针报 3 错后改定） | probe_fnctx |
| `Buffer.t`/`Bytes.t` scratch | `String` / `Vec<u8>` 定长 24，fill_digits 负累加原样 | 主文件 |
| `out_sink` ADT | `enum OutSink { Text(String), Structured(String, LineSink) }`，flush 语义原样（LineSink 为 Obj_parse stub） | 主文件 |
| pins 列表迭代中改表 | 索引循环 + clone `(name,pin)` 对（≤5 pin），不拆 FnCtx 借用 | pin 状态机全套 |
| `List.sort` 计分排序 | `Vec::sort_by`（score 降、发现序升，比较器原样） | assign_slots >16 支 |
| Hashtbl.iter 顺序 | 跨进程确定（5 次同校验和 157，FoldState 固定种子），但非插入序、与 OCaml 序不同 | probe_order |

顺序敏感处裁定：源中靠 iter 序分配偏移的 stack_areas（4077-4086）定版改
**排序键**迭代，偏移可复现；与 OCaml 现行输出可能字节不同（OCaml 该处
本就顺序未定），合入时须整栈 A/B 确认。源中已排序再用的
（panic_stubs 146309 等）照译即可。entry API 可用，但 info_of 用
contains+get_mut 两探（与 OCaml find 异常热路径同为一探的优化留待
性能轮：entry 需 owned String 键、每次分配，不如 &str 两探）。

否决方案：Vec 线性关联表——reg_info 是每操作数热路径，大函数数千
寄存器 O(n²)，与源注释的 compile-perf 设计相悖；自写开放寻址表——
std HashMap 已够且 .rti 复用，重复造轮子无收益。

## 转完（src_rt/emit_fnctx_core.rt，630 行，含 57 项探针 main）

源 emit_asm.ml 对应约 560 行：reg_info(233-245)、out_sink/flush(262-292)、
fnctx 25 字段(294-354)、const_alias/const_sym/const_ref_label(356-387)、
fresh_id/emit*/add_int*/emit_imm*(400-485)、slot_op/pin_of(487-511)、
pin 状态机 flush/invalidate/reload_stale/merge/branch_merge/label_merge/
pin_operand(532-669)、text_label(671-676)、sanitize(76-119 复用一轮)、
emit_function 核心 info_of/alloc_slot/assign_slots(3631-3675)、
set_ty/ty_of_reg/value_ty_of(3686-3694)、loop_bonus_at(3700-3736)、
frame_size+stack_area(4077-4091)、ctx 构造(4585-4588)。
桩（已标注）：FuncSig、Inst/Value 最小枚举、LineSink；env 旗由调用方传 bool。
探针验：≤16/>16 槽位分配（含热寄存器低槽）、loop bonus 深度 7/31、
frame/stack 偏移、pin 机精确 asm 文本逐字比对、label union mask、
const 懒表+全局别名、structured flush、add_int 负数/imm64 极值。

三探针：probe_hashmap.rt(42行)、probe_fnctx.rt(115行)、
probe_order.rt(15行，entry+迭代序)。构建 `python3 build.py <name>`，
编译 0.03-0.09s/个（.rti 复用），二进制 124-225KB，运行全 exit 42
（probe_order exit 157 为序校验和本身）。

## 错误（实测遇到并已修）

probe_fnctx 首编 3 错：`Mutex::new(HashMap::new())` 非 const（HashMap::new
不是 const fn）→ LazyLock；`lock().unwrap()` 无此法 → lock 直返 guard。
主文件首编 0 错。probe_hashmap 首编 1 错：main 须 `-> u8` 非 i64。

## 剩余

emit_asm 146,801 行中本轮+一轮共覆盖约 770 行源（0.5%），剩余约
146,000 行：emit_op(931-3564)、emit_function 其余约 2,100 行
（prescan 主体/pin 选择/label_dirty 数据流/主发射循环，依赖 Syntax
inst ADT 全量）、emit_builtins 约 135,853 行（asm 模板主体）、
emit_asm_to(145494-)。下一步顺序：Syntax ADT 移植（线程1）→
emit_function prescan 主体接 SlotAlloc → emit_op → emit_builtins
模板机械搬运（需先有 ctx，本轮已定版）。
