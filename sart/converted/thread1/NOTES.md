# thread1 sart 编译修复（parse/flattener）— 2026-12-31

源（只读，未改）：`~/workspace/bear-ocaml/sart-wt/sart/thread1/`
（sa_types.rt 194 行 / syntax.rt 459 行 / flattener.rt 4801 行，OCaml 拼写逐字转写）。
bob/sci 未编译未运行。rattle：`rattle-compare-20261227/pkg/rattle`，
`.rti` 复用配方照 `rt-refactor-pilot-20261231/bench.py` 的 reuse 模式
（pre/*.rti + `--unproved` + `--library-crates core,alloc,os,access,heap,global,std`），
封装在同目录 `build.py`（绝对路径版，cwd 无关）。

## 已编译通过：sa_types（完整转换）

- `sa_types.rt`（447 行，展开式 match 故比原文长）：5 个枚举
  （PrimType/Cap/FuncKind/AtomicOrdering/AtomicRmwOp，变体名与顺序/tag 与原文一致）
  + 28 个 `pub fn`，原文全部函数无一遗漏：
  prim_type_tag/of_tag/name、parse_prim_type（string→ptr、bool→i1 别名保留）、
  prim_type_bits/bytes、is_scalar/is_integer/is_float、find_char、
  is_ident_start/char、parse_nominal_type（Fd(i32)）、cap_tag/of_tag/text、
  parse_cap_prefix、func_kind_tag/of_tag/prefix、ordering_tag/of_tag/name、
  parse_ordering、rmw_tag/of_tag/name、parse_rmw_op（smin/smax 别名保留）。
- 适配（仅拼写/类型映射，语义不变）：类型名 CamelCase、变体与函数名保留原名；
  OCaml `string` 入参→`&str`，返回新串处→owned `String`（parse_nominal_type 的
  Ok 名/Error 串、parse_cap_prefix 的剩余串）；`char`→`u8` 字节（均为 ASCII 检查）；
  `Some/None/Ok/Error`→`Some/None/Ok/Err`。默认不可变：原文 ref/mutable/:= 为 0 处，
  转换后仅 2 处 `let mut` 循环计数（find_char、parse_nominal_type 校验环）。
- `main.rt`（194 行）自写探针：`mod sa_types; use sa_types::*;`（同目录模块文件
  机制亲测可用），逐个调用全部 28 函数：15 变体 tag/of_tag/name/parse 往返、
  别名/trim/拒绝、bits/bytes/scalar/integer/float、nominal 正/反例
  （9Fd、Fd(nope)、缺右括号）、cap 四前缀+空串、func_kind 0..6 往返+prefix、
  ordering 0..4 往返、rmw 0..9 往返+smin/smax。exit 42 = 全过。
- 亲测：`python3 build.py main.rt bin/probe_sa_types` rc=0（首版即过，0 错误），
  `./bin/probe_sa_types` exit=42，二进制 111,880B。见 `compile.log`。
  注：`--unproved`，无证明覆盖；探针是自写用例，非与 OCaml 版差分。

## 错误普查（原文直接喂 rattle，reuse 配方；仅普查，未转换、未冒认）

解析器带恢复且错误数有上限迹象（4801 行只报 21 条），下表是首遍 parse 错误，
**不是**转换工作量——语义层错误（名字/类型/所有权）要 parse 全过后才暴露。

| 文件 | 行数 | 首遍错误 | 首错 | 错误类分布 |
|---|---:|---:|---|---|
| sa_types.rt（原文） | 194 | 2 | L7 `(* Primitive types...` expected an item | expected an item×1、expected a type×1 |
| syntax.rt | 459 | 11 | L7:14 `type param = {` expected a type | expected a type×9、expected a string×1、expected `;`×1 |
| flattener.rt | 4801 | 21 | L7 `(* Flattener: SA text...` expected an item | expected `[`×7、expected an item×3、expected a type×3、expected a name×3、expected `;`×2、keyword isn't supported yet×1（`macro`）、expected a string×1、expected `]`×1 |

全文见 `census_sa_types.log` / `census_syntax.log` / `census_flattener.log`。
错误数变化：sa_types 原文 2 → 转换版 0（编译+探针运行通过）；
syntax/flattener 未动，仍 11 / 21（首遍 parse 口径）。

## 剩余模块（未转换）结构普查

grep 构造计数（行命中，含注释/字符串同形词，量级参考）：

| 构造 | syntax（459 行） | flattener（4801 行） |
|---|---:|---:|
| `^type ` / `^let `（含 rec） | 12 / 40 | 5 / 127（rec 19） |
| `open` | 1（Sa_types） | 2 |
| Buffer. / Hashtbl. / List. | 30 / 11 / 13 | 77 / 130 / 81 |
| String. / Array. / Bytes. / Printf. | 2 / 5 / 0 / 0 | 285 / 32 / 3 / 77 |
| ref / mutable / `:=` | 5 / 1（文件头注释）/ 4 | 86 / 28 / 98 |
| failwith / raise | 2 / 0 | 6 / 3 |
| 跨模块引用 | Sa_types.×4 | Syntax.×1 |

转换要点预判（供协调者排期，未亲测）：syntax 依赖 sa_types（已通）+ record→struct、
variant payload（`Reg of string`、inline record variant）、Buffer→String push、
Hashtbl→HashMap、全局 ref 缓存→需定 mut 全局方案；flattener 体量最大，
String./Hashtbl./Printf. 密集，ref/mutable/:= 共 212 处命中需逐处定
`let mut`/mutable 字段/所有权重构，`macro` 是 rattle 不支持关键字需改名。

## 产出清单（本目录）

- `sa_types.rt` 转换版、`main.rt` 探针、`build.py` 构建配方
- `compile.log`（构建 rc=0 + 探针 exit=42）、`bin/probe_sa_types`
- `census_*.log` 三份原文普查全文、本 NOTES.md
