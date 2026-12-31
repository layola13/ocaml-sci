# sart 编译修复 线程5/8 runtime（2026-12-31）

帮助对象：我自己后端。结论：**layout+util 完整转 rattle 并编译+探针运行通过，
trap 也全转（不止普查），连带 sa_types/capability 依赖全转。0 编译错误。**

## 产出与复现
- `src/app.rt`（1121 行，单 crate 五模块：sa_types/util/trap/capability/layout
  + main 探针）；`src/parts/*.rtfrag` 为分片源，`build.py` 组装后编译。
- `python3 build.py` → `app.rt lines=1121 build rc=0 errors=0 wall≈0.06-0.14s`，
  `probe run rc=42 (42=all pass) bin_size=218408`。探针 69 处 check 调用
  （分支跳过后实际执行 63 项），失败时打印 `FAIL check N` 并以失败数退出。
- rattle：`rattle-compare-20261227/pkg/rattle build --unproved`，std 走
  rt-refactor-pilot `pre/*.rti` 预编译复用（bench.py 同口径 DEPS/LIB）。
  未改 sart-wt，未碰 bob/sci。

## 覆盖（源 let 名普查，脚本核对）
| 模块 | 源行 | 转写 | 缺 |
|---|---|---|---|
| layout | 97 | align_of/size_of/align_up/layout/parse_fields/render_text/render_json 全 7 | 无 |
| util | 314 | 公开函数全（map/mapi/filter/filter_map/concat_map/map2/append/concat、starts/ends_with、split_on_char/ws/top_level(_trimmed)/once_outside_quotes、first_word、contains、sub_trimmed、strip_comment(_trim/_bounds)、trim(_fast)、drop/take、is_ident(_range)、max_source_bytes、read_file_capped） | 内部 `_go`/strip_lo/strip_hi/contains_eq 内联进循环；read_channel_capped 改名见下 |
| trap | 418 | 63 变体全表 name/code（`tools/gen_trap.py` 从源机械生成，非手抄）、explain 37 臂+26 变体走 `_`（与源一致）、of_name、report/make/raise_report、json_escape、opt_*、trap_json/trap_human | 无 |
| sa_types | 194 | prim_type/cap/func_kind/atomic_ordering/rmw 全表+parse 全 28 | 无 |
| capability | 81 | 12 mask 常量（改名 MASK_*）、mask_name、cap_op、20 行 truth_table、lookup | 无（改名） |
| trap_mli | 118 | 未转：纯接口声明，类型已由 trap 模块本体覆盖 | 接口文件本身 |

## 原文直编错误普查（logs/verbatim_*.log）
OCaml 原文直接喂 rattle：layout 2 / util 4 / trap 3 / sa_types 2 个解析错误后
即停（`(* *)` 注释、`| Variant` 等），错误数不代表工作量——真工作量是语义映射：
util 40 处 ref/:=/incr、trap 243 条 match 臂、sa_types 76 条、layout Buffer/Printf。

## 语义映射（默认不可变 + let mut）
- `ref`/`:=`/`incr` → 局部 `let mut`（app.rt 共 88 处 let mut，含 Vec/String
  累积器；其余绑定不可变）；`Buffer` → `let mut String` + push_str；
  `Printf.sprintf` → `format!`；list → `Vec<T>`；`'a option` → `Option<T>`；
  `result` → `Result<T,E>`；char → u8 字节。
- 探针实测的 rattle 约束（logs/probes/）：含 owned 字段的 struct 必须
  `#[derive(Drop)]` 否则 "can't be dropped"；泛型闭包须传 `&F`
  （by-value F 同样不能 drop）；泛型临时 `Vec<B>` 须 `B: Clone + Drop` bound；
  `std::fs` 绝对路径可用、相对路径运行失败（cwd 问题，probe_fs*）。
- 适配（非逐字等价，已在代码注释标明）：
  1. `Trap_exn` 异常 → `raise_report` panic；`layout::parse_fields` 改返
     `Result<_, Report>` 以便可测（OCaml 是 raise）。
  2. `Trap.make` 可选参数 → `make(trap,msg)` + pub 字段 `let mut r; r.line=..`。
  3. `read_channel_capped ic path` → `read_file_capped(path)`（无 in_channel）。
  4. 字符串按字节下标切片，假设 ASCII；OCaml 字节语义对非 ASCII 不等价
     （rattle &str 切片越 char 边界 panic）。
  5. 源 quirk 保留：`size_of` 不看 target_bits，32 位 ptr 仍 8B、仅 align=4
     （探针已按源行为断言 total=12）。

## 剩余
- 单 crate 内联五模块，未拆多 crate、未生成自有模块 `.rti`（std .rti 已复用）；
  拆分需先验 rattle 多 crate 依赖/接口生成口径。
- `--unproved` 档；带证明档未测。trap_mli 接口文件未转（见上）。
- 非 ASCII 字节语义、异常可捕获性、相对路径 fs 三处与 OCaml 不等价（见适配）。
