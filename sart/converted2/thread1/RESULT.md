# sart 第二轮 线程1/8 syntax 类型层 — RESULT 2026-12-31

## 结论

syntax **459 行完整转完，剩余 0 行**。转换版 `syntax.rt` 916 行
（枚举展开式写法故比原文长），rattle + pilot `pre/*.rti` 复用
（`--unproved`）**首编 0 错误**，自写探针亲测 **exit 42**，
二进制 236,184B，构建约 0.24s。原文首遍 parse 普查 11 错 → 转换版 0 错。
bob/sci 未编译未运行；sart-wt 只读未改（本地头观察为 9b40d6e、工作区干净，
任务给的远端 cd20751 未动）；未 push。

## 覆盖（机器审计对照原文）

- 12/12 类型：Param/FuncSig/Value/CallArg/InstKindTag/OpKind/Body/
  UpstreamLoc/Instruction/ConstKind/ConstDecl/Module
  （OCaml param/func_sig/value/call_arg/inst_kind_tag/op_kind/body/
  upstream_loc/instruction/const_kind/const_decl/module_）。
- 40/40 顶层 let：11 个 const/static（fails 7 位+表、inst/op_kind_list、
  sig_index_cache）+ 29 个 pub fn，无一遗漏（脚本逐名核对 missing=[]；
  syntax.mli 导出面与 .ml 一致，无额外项）。
- 枚举规模：InstKindTag 45 变体、OpKind 58 变体、Body 42 变体
  （inline-record variant 原样保留为 struct variant，亲测 rattle 支持）。
  变体顺序与 name 表由 `gen_syntax.py` 从原文机械抽取生成并断言
  list 顺序 == name 表顺序，tag 不漂移；重跑脚本可复现 syntax.rt。

## 探针（main.rt，321 行，>300 项断言，exit 42 = 全过）

fails 位/掩码名（none/io+net/io,net/全集/未知位）；write_header 8 形
（普通+nominal 参数+cap 返回+fallible+fails、extern 无冒号、test
ignored+should_panic、variadic 空/非空、export_decl、ffi_wrapper、
cap-only Void 返回、nominal 返回）；is_*/has_body；inst 45 与 op 58
tag/of_tag/name/parse 全往返+越界拒绝；op_kind_tbl 58 项；
op 分类计数 unary12/ternary4/binary42/float16/compare18/conversion9；
kind_tag 47 例覆盖 42 变体（Alloc arena/stack 三路、Load take、
Va_op 三路、Assume_cap 等六变体→Assume_safe、Rdtsc→Native）；
value_text 六形（含 Float 1.0→"1."）；is_terminator；
module_indexes entries 排序、find_sig/find_const 首定义胜+缺失 None、
func_range 四例（中间/首个/末尾截断/bodiless）、缓存切换模块再切回。

## 适配定版（语义不变处与偏差明示）

- 默认不可变：29 处 `let mut` 全对应原文 ref/Buffer/Hashtbl/while
  计数（write_header first 旗、掩码/表/索引 builder、tag 扫描、
  func_range lo/hi）；唯一全局可变 sig_index_cache → `Mutex<Option<…>>`
  （rattle 无 static mut，第一轮定版）。owned 类型 derive Clone+Drop
  （+PartialEq，Value/Body 含 f64 故无 Eq）。
- 类型映射：string→String/&str、int/int64→i64、float→f64、
  list/array→Vec、option→Option、Buffer→String push；
  关键字字段 mut→mut_、move→move_、fn→fn_；依赖第一轮 sa_types.rt
  （原样拷贝同目录，`mod sa_types; mod syntax;`，syntax 内
  `use crate::sa_types::*`）。
- Hashtbl 两处 → Vec 索引：op_kind_tbl 按 replace 语义物化为
  Vec<(String,OpKind)>（名字唯一，replace==insert）；parse_op_kind
  直接按名扫 op_kind_list 不重建表（结果同、免分配）。
  module_indexes 索引值为位置 i64，find_sig/find_const 返回 owned
  clone（OCaml 返回共享 record，下游改字段语义需注意）。
- 缓存命中：OCaml 物理同一（m' == m）rattle 无对应物，改为快照
  sigs/consts 结构相等命中——相等模块导出相同索引，结果不变，
  仅命中判定更贵；entries 排序与 func_range 二分原样。
- value_text Float_lit 按 OCaml string_of_float 拼写调整
  （1.→"1."、nan 小写、指数 e+NN）；极端指数位宽未与 OCaml 差分。
- `--unproved` 无证明覆盖；探针自写用例，非与 OCaml 版差分。

## 产出（本目录）

`syntax.rt` 转换版、`sa_types.rt`（第一轮原样拷贝）、`main.rt` 探针、
`gen_syntax.py` 生成/审计脚本、`build.py` .rti 复用配方、
`compile.log`（构建 rc=0 + 探针 exit=42）、`bin/probe_syntax`、本 RESULT。
下一步：flattener/referee 可直接 `mod syntax` 接此类型层。
