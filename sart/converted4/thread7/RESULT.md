# sart 第四轮 线程7/8 trap 全量 + compile 真转（CLI stub compile 替换）2026-12-31

源只读未改：`sart-wt/lib/{trap.ml 412行,trap.mli 112行,compile.ml 32行,sab.ml 19行}`。
未 push，bob/sci 未碰，样本自写。配方 `python3 build.py`（parts 组装
`src/app.rt` 12513 行，rattle + std `.rti` 复用 `--unproved`）。

## 转完

- **trap 全量接 flattener/referee**：63 变体 + all/name/code（1001–1063
  显式表）/of_name/explain（全表）/report 15 字段/make/raise_report/
  json_escape/trap_json/trap_human（parts 03–05）。此前 flattener 用
  7 变体桩、CLI 用另一份 trap；本轮整链同一份全量 trap：
  sa_types/util/trap/capability/syntax/cap_contract/referee/
  **flattener 全量（round3 thread1 包入 pub mod，5625 行）**/sab/compile
  单 crate 组装。机器审计 `audit.py`：63 变体/name/code、10 函数、
  15 字段 missing=[]。
  接线修正 3 处（均注在代码头）：① flattener `trap_at` 补
  `source_line=lineno`（全量 Report 下否则 human 定位丢行号，OCaml
  本就双设）；② flattener `read_file_content` 文案/hint 对齐
  lib 原文；③ `trap::raise_report` 集中先 eprintln human 再 panic
  （rattle panic 无文案、不可捕获），删 referee/cap 6 处重复打印，
  flattener trap 此前静默、现恰好打印一次。
- **compile 模块真转**（parts/15_compile.rtfrag 118 行，含 sab）：
  替换 CLI stub（行计数 Module/Sig/Inst + 头扫描 + verify 假 gas）。
  `load_path=Flattener.parse_file/Sab.decode(.sab)`、
  `load_source=Flattener.parse_string`、`verify=Referee.verify`
  （内含 cap_contract check）、fn-size 默认/读/设直通 referee 静态量。
  compile.ml 9/9 顶层 let + sab.ml 5/5（原版即 loud deferred，
  encode/decode/disasm/module_to_text 全转）审计 missing=[]。
  CLI stub 签名保留：`load_path(path)`、`load_source(filename,src)`、
  `verify(&m)->i64`、`has_body(&Sig)`、set_*->Result（OCaml
  invalid_arg 文案逐字、出错不改值、0 不禁用）；可选参全量版
  `load_path_full(extra,contents,root_lines,path)` /
  `load_source_opt(Option,src)` / `load_source_extra`。
  类型别名换真身：Module/Sig/Inst = syntax::Module/FuncSig/
  Instruction。CLI 合并时调用点须改：`s.kind=="test"` →
  `s.fkind==FuncKind::Test_func`（或 syntax::is_test）、
  Sig.return_ty String→PrimType；fname/ignored/should_panic 不变，
  Inst 另有 body/source_line/expanded_line/upstream/from_macro。

## 亲测（错误 0）

- 编译 0 错误 wall ~0.5s，二进制 996,328B；正例 **84/84 exit 42**
  （trap 锚点/63 往返/code 唯一、6 样本真 parse+verify gas>0、
  @test ignored/should_panic 真字段、fn-size 默认/设/错不改）。
- **差分逐字节一致**（diff_check.py，oracle 为 lib 十文件逐字拷贝
  ocamlopt 编，sart-wt 未动）：dump **16,978B / 208 行一致**——
  63 trap name/code/explain/of_name、report json/human 三形+转义、
  hello/alloc/helper/testhdr/loop load_source 与 main_import
  load_path（含 @import）及默认文件名全 sig/const/inst/gas、
  fn-size 默认/报错文案/设置。
- 负例 **8/8 trap**（run_negatives.py）：forbidden_syntax/
  duplicate_def/unknown_register/memory_leak/fn_size_limit/
  import_missing/import_unresolved 的 stderr 与 OCaml oracle 捕获
  trap_human **逐字一致**；sab_deferred 两边都响亮失败
  （OCaml Deferred 文案、rattle panic 静默，只断言 rc）。

## 剩余 / 未证

1. trap/compile/sab 本身剩余 0。整链仍缺 emit_asm/obj_encode/
   interp/CLI 本体合入（其他线程）；CLI stub 替换已备好模块与
   调用点改法，未在本目录改 CLI 本体。
2. 偏差（响亮注）：Trap_exn/Sab.Deferred/Sys_error/invalid_arg
   不可捕获，分别映射 panic+human 打印 / panic 静默 / panic 文案 /
   Result::Err；json_mode 下 CLI print_trap 仍需 CLI 侧处理，
   本链 trap 一律 human 打印。
3. 差分样本为自写 6+8 例，非全语料；`--unproved`，无证明覆盖；
   单 crate 内联，未生成自有 .rti。load_path_full 的
   contents/root_lines 穿线已接 flattener，未单独差分。

产出：parts/01–16、src/app.rt、bin/probe_trap_compile、cases/、
build.py、audit.py、diff_check.py+diff/{ocaml_diff,ocaml_neg}.ml、
run_negatives.py、logs/、本 RESULT。
