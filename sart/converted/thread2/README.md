# thread2/8 sart 编译修复 (verify/cap)

源: ~/workspace/bear-ocaml/sart-wt/sart/thread2/ (capability.rt 80行, compile.rt 37行, referee.rt 2193行)
配方: rattle build + .rti 复用 (rt-refactor-pilot-20261231/bench.py reuse), 见 build.sh
未改 sart-wt, 未碰 bob/sci。

## 结果: capability+compile 完整转写编译通过, 探针 63 检查全过 exit 42
- capability.rt (111行): 12 mask const + mask_name + CapOp(11) + Trap(本文件引用的6变体)
  + Transition + TRUTH_TABLE[20] + lookup。源 ref/mutable/:= 全 0, 全不可变 const, 无 mut。
- compile.rt (112行): load_path/load_source/verify/阈值全逻辑。
  依赖 Util/Flattener/Sab/Referee/Syntax 不在子集内 -> 明确标注 stub (Module 带 origin tag
  供探针验路由: 0=flattener文件 1=sab 2=string)。真实模块到位后替换 stub。
  OCaml `Referee.fn_size_* := n` (2处): rattle 无 static mut (实测 not supported yet)
  -> std::sync::Mutex<i64> 全局 (lock() 直接返回 guard, 无 unwrap), 即显式可变等价物。
  默认 warn=2000 limit=5000 (源 referee.rt:2131/2133); <=0 panic (invalid_arg 等价)。
  .sab 路由走 std::fs::read 真读文件; 非 .sab 走 flattener stub。
- main.rt 探针: mask 值12 + mask_name13 + 真值表20行 round-trip/合法无trap/非法有trap
  + 3 非法 trap 精确变体 + lookup miss + 阈值默认/set/get + load_source 默认名
  "<string>"/verify 透传 + load_path .sa/.sab 路由 (真写临时 .sab 文件)。
  输出 "thread2 probe: 63 checks, 0 fails", exit 42。
- panic_probe.rt: set_fn_size_warn(0) 编译过, 运行 trap exit 132 (非 42), 守卫有效。
- 踩坑: rattle 线性类型, Module 须 #[derive(Drop)] 否则 "value that can't be dropped is lost";
  nostd 无 Clone derive, 须走 std .rti 复用配方。

## referee.rt 错误普查 (未转写, 2193行)
原样编译 (referee_raw.rt 副本): 11 parse errors 后恢复
  (expected a type x4 [type row/state/fctx 记录声明], expected a name x4,
   expected an item x1 [OCaml (* *) 注释], expected a string x1, expected `:` x1)。
  parse 层错误数低估真实工作量: 全文 OCaml 语法, 逐行转写才是主体。
构造普查 (行数): 顶层 let 91, let rec 8, type 4, open/module 5, match 108, function 21,
  begin/end 58, 管道变体行 269, Some/None 178, record-with 144, land/lor 133,
  数组下标 .( 77, ref 33, := 39, mutable 11, 字段 <- 55, incr/decr 15, float ops 6。
外部依赖 (前缀次数): Cap 181 (capability 已转, 可接), Hashtbl 106, Trap 73 (全量 Trap 未转),
  Printf 64, List 40, IntMap 33, Array 26, Unix 9 (gettimeofday), IntSet 7, Option 6,
  Util 5, Bytes 5, String 3, Sys 1 (getenv_opt), Cap_contract 1;
  另 open Syntax + Sa_types (指令/类型全集, 其他线程) 是最大前置依赖。
转写要点预判: Hashtbl->HashMap (101行), IntMap/IntSet->BTreeMap/BTreeSet 或 Vec 索引,
  ref/mutable/:=/<- 共 ~138 处须显式 mut/&mut/Mutex (全局统计 ref 须 Mutex 或状态结构体),
  Printf.sprintf 64 处 -> format!, Unix.gettimeofday -> std::time。

## 剩余
1. referee 全量转写 (2193行) 依赖 Syntax/Sa_types/Trap 全量/Cap_contract 先到位。
2. compile stub 替换: Flattener/Sab/Util/Referee 真模块 (其他线程) 接入后复验路由探针。
3. capability Trap 6 变体与全量 Trap 模块合并时去重。
