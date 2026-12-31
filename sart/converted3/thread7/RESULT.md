# sart 第三轮 线程7/8 cap_contract 真转 + referee 接真 syntax（2026-12-31）

源（只读，未改）：`sart-wt/lib/cap_contract.ml` 1422 行。bob/sci 未碰。
未 push。配方：`python3 build.py` 组装 `parts/*.rtfrag` → `src/app.rt`
（7510 行），rattle build + std `.rti` 预编译复用（`--unproved`）。

## 结果：cap_contract 全量真转，referee 接真 syntax，探针全过

- **cap_contract 真实现** `parts/08_cap_contract.rtfrag` 1855 行，
  替换第二轮 thread3 的 no-op stub。机器审计：源 30/30 顶层 let
  全部有对应物（missing=[]），4 个类型 pred_edge（元组）/finfo/
  dump_row/dump_info 全转。含 check 全量（FS/NET 严格边界默认全开、
  无开关：annotated 声明集、legacy 传播不洗白、root entry policy、
  contract 注册 provenance、macro assume/register/handle/pred 全拒、
  assume/handle 非追溯、token 线性、indirect 拒绝、pred 差分约束
  Floyd 闭包、fails 声明集执法+handle 扣减+最短链诊断）与
  dump_rows/dump_has_uncovered/dump_text/dump_json（sa.cap-dump/1）。
  referee::verify 入口调用点未改，check 现在真执行。
- **真 syntax** `parts/07_syntax.rtfrag` 926 行：第二轮 thread1
  syntax.rt（916 行，syntax.ml 全转）逐字包入 `pub mod syntax`，
  替换 thread3 的 312 行 stub。referee 现用真 module_indexes 缓存、
  kind_tag、inst/op name/tag/parse 表（stub 只有线性扫描子集，
  OpKind 10/58 变体）。其余分片（sa_types/util/trap/capability/
  referee 09–13）逐字复用第二轮 thread3。
- 编译 **0 错误**（wall 0.31s），二进制 717,528B。
- 正例探针 **17/17 exit 42**：8 个 referee 回归 + cap 9 项
  （annotated 持 fs 调 FS extern+dump covered、legacy NET 传播到
  root、注册 contract assume 放行 renouncer、root entry_policy
  assume+handle_fails+pred 且 fails none 声明过、pred 寄存器界+
  写寄存器丢事实、token 传一次、dump text/json+uncovered 检出、
  extern 分类表、真 syntax 表面 kind_tag/parse_op_kind/首定义胜）。
- 负例 **31/31 trap**（`run_negatives.py`，SIGILL/shell rc=132，
  文案逐项断言，`logs/negative.log`）：9 referee 回归 + 22 cap
  （fs 拒绝、经 helper 洗 NET、forged/macro assume、macro/体内/
  重复注册、token 用两次/token 拷贝、annotated indirect、
  assert_cap 拒绝、持+弃同 cap、fails 声明逃逸、fails 经 helper、
  forged handle、handle 在调用后不追溯、assume 在调用后不追溯、
  pred assume 矛盾/assert 矛盾/ne assume/未定义寄存器、未知 cap）。
- **与 OCaml 原版差分**（`diff_check.py`，oracle 由 sart-wt/lib
  四文件拷贝到 /tmp 用 ocamlc 编，sart-wt 未动）：富模块
  dump_text+dump_json **4124B 逐字节一致**；cap_fs_denied 与
  fails_declared_escape 的 trap 文案与原版一致；covered 两边 PASS。

## 语义映射（默认不可变 + let mut）

- Hashtbl<string,finfo> → Vec<Finfo> + HashMap<String,usize> 索引
  （首定义胜、顺序=定义序）；callers_of → 对齐 Vec<Vec<usize>>；
  Queue → Vec+head，in_queue → Vec<bool>。
- OCaml cons 序（call_sites/fails_sites/fails_edges 前插）在可观察
  处保留：严格检查 trap 优先级、fails_chain BFS 均逆遭遇序迭代；
  dump 的 append 序列表保持遭遇序。callers/callees 序只影响
  fixpoint 迭代序，最终掩码不变。
- pred_closure 的 Hashtbl idx → Vec<String> 节点+线性查找；
  饱和加法、-1 impossible 边、max/min 边界逐字。
- Trap 异常 → panic（不可捕获，与 OCaml 不等价，同 referee）；
  fail 路径先 eprintln 人读报告再 panic，诊断可观察。
- fs_prefixes/net_prefixes 常量表 → 同名函数返回 Vec（rattle 无
  const Vec）；int_of_string_opt → parse::<i64>（OCaml 还接受
  0x/下划线拼写，contract 行号实际为十进制，差异已注）。
- scan_func/dump_scan_func 是 OCaml 内联闭包抽出，顺序/trap
  优先级不变。

## 剩余 / 未证

1. cap_contract 本身剩余 0 行；syntax stub 已清。整链仍缺
   flattener 后半、emit_asm 主体等（其他线程），本子集是
   sa_types+util+trap+capability+syntax+cap_contract+referee。
2. 差分只覆盖一个富模块 dump + 3 个 check 案例；探针其余为自写
   用例，未做全语料 SA 输入差分、未测大模块克隆成本
   （call_sites 存 Instruction 克隆，OCaml 共享）。
3. `--unproved` 档，无证明覆盖；单 crate 内联，未生成自有 .rti。

## 产出（本目录）

`parts/07_syntax.rtfrag`（真 syntax）、`parts/08_cap_contract.rtfrag`
（真转）、`parts/14_main_probe.rtfrag`（950 行探针）、`build.py`、
`run_negatives.py`、`diff_check.py`+`diff/ocaml_diff.ml`、
`src/app.rt`、`bin/probe_cap_referee`、`logs/{build,negative,diff}.log`、
本 RESULT。
