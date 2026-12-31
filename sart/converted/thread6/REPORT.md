# sart 编译修复 线程6/8 — interp

源：`~/workspace/bear-ocaml/sart-wt/sart/thread6/interp.rt`（34219 行，1320826 B，未改动；sha256 9cde05af…fd31）
rattle：`~/workspace/bear-ocaml/rattle-compare-20261227/pkg/rattle`；`.rti` 复用按 `rt-refactor-pilot-20261231/bench.py` 的 reuse 模式（pre/*.rti + `--library-crates core,alloc,os,access,heap,global,std`）。

## 编译到哪：最小子集探针通过 ✅

`probe.rt`（155 行）抽取并转 rattle：
- 值表示 `type tvalue`（源 42–48 行）→ `enum Tvalue { VInt(i64), VFloat(f64), VPtr(i64,i64), VFn(String), VFallible(i64, Box<Tvalue>), VVoid }`，需 `#[derive(Drop)]`（rattle 值不可默默丢弃，不加报 8 错）；
- 小求值函数 `mask_for_bits / sign_extend / to_int64 / to_float / is_null`（源 ~829–880 行）逐义转写（VPtr 编码 `off + block<<40`、-0.0 非 null、VInt 作 f64 位模式）；
- `eval_op`（源 1224 行起 176 行）整数/浮点核心 23 个 op（add/sub/mul/sdiv/udiv/srem/urem/neg/and/or/xor/shl/lshr/ashr/not/eq/ne/slt/ult/fadd/fmul/fneg/trunc-sext），`target_ty/lhs_ty` 折叠为 `(width_bits, unsigned_lhs)`，`Panic_exn(100,div by zero)` → `None`（rattle 无异常）。

结果：`./build_probe.sh` 编译通过（`bin/probe` 101K，--unproved），运行 exit=42 = 16 项自检全过（null 判定、指针编码、VFallible 递归、掩码/符号扩展、f64 位模式、8 位截断 200+100=44、指针加法保 block、除零 None、fadd、sext）。
nostd 单 crate 编译只差 1 错：`String` 不在作用域（`logs/probe_nostd.log`）——即子集除 String/Box 外不依赖 std。

## 全文件错误普查

源文件是 OCaml 逐字转录（非 rattle 语法），全文件直接编译：
1. **原样编译：1 错即停（parse 前）** — `error: can't read ./n.rt`。根源：5440 行 OCaml 注释 `(* base^exp mod n; … *)` 里的 `mod n;` 被 rattle 当模块声明去读 `n.rt`（`logs/full_nostd.log`）。
2. **副本中和该 1 个 token 后**（`sed '5440s/mod n;/mod n./'`，源未动）：rattle 恢复式 parse 报 **121 个 parse 错误**（显示上限 100 个，至 14834 行；分类：expected a type 45、expected a name 32、expected an item 6、expected `{` 5、其余 12；`logs/full_census1.log`）。分 4000 行块编译合计 131 错（`logs/chunk_*.log`，块边界伪影 +9）。parse 恢复会整段跳过，所以 121 是下限、非语义错误数。
3. **静态普查**（`census.py` → `census.json`，真实剩余量）：
   - 顶层声明 668：let 554 + let rec 21、type 50（+and 32）、exception 19、external 45（C stub）、open 2（Syntax、Sa_types 未转，依赖未满足）；
   - OCaml 构造：match 1683、begin 1497、try 627、fun 335、raise 330、while 203、for 183、function 58、注释 `(*` 314 处、标签参数 `~x` 382、int64 字面量 `…L` 4777、字符串拼接 `^` 552、`.(` 251、`. [` 890；
   - 可变点：mutable 字段 91、ref 782、`: =` 1048、`< -` 307、incr 457/decr 15；
   - 模块引用 10234 处 / 50 个模块：Int64 3304、String 1568、Unix 1110、Hashtbl 1097、Char 829、Buffer 664、List 487、Bytes 377、Array 159、Int32 116、Printf 99，其余含 Ssh_transport/Ts/Tui/Tls_server/Quic 等未转依赖；
   - 最大块：`let rec exec`（13802 行起）独占 **20369 行**（全文件 60%，extern 分发主体），其次 y_parse_block_node 789、toml_parse_document 707、tls13_handshake 672 行；`type interp` 记录 130 行。

## 剩余

- 已转：值表示 + 5 个小求值函数 + eval_op 核心 ≈ 源 ~230 行（0.7%），探针编译+运行通过。
- 未转：~33990 行。顺序建议：① Syntax/Sa_types 依赖类型（open 2 处，eval_value/eval_op 全量需要）；② type interp 状态记录（130 行，Hashtbl/ref 密集，需定 HashMap/RefCell 等价物与 Drop 语义）；③ 45 个 external C stub 的 rattle extern 形态；④ exec 20369 行分发（Unix/Hashtbl/Buffer 语义层先行，否则逐函数转不动）；⑤ 19 个 exception → Result/Option 改造（try 627 处）。
- 语义错误数尚不可测：parse 层 121 错清零前，类型/借用/Drop 错误不会暴露；探针已证 Drop 需 derive、String 需 std .rti 复用。

## 产出（本目录）
`probe.rt`、`build_probe.sh`、`bin/probe`、`census.py`、`census.json`、`logs/`（full_nostd / full_census1 / chunk_* / probe_nostd / probe_reuse）。未改 sart-wt，未碰 bob/sci。
