# sart compile thread8/8 — CLI/test 最小子集

源 `~/workspace/bear-ocaml/sart-wt/sart/thread8/`（未改）；rattle
`rattle-compare-20261227/pkg/rattle`，std `.rti` 复用
`rt-refactor-pilot-20261231/pre/*.rti`（bench.py 的 reuse 模式，见
`build_probe.py`）。未碰 bob/sci。

## 编译到哪（探针通过）

- `probe/cli_probe.rt`（160,960B，编译 0.148s rc0）：main.rt CLI 小核心转
  rattle —— `replace_extension` + `split_options` + `opt_value`（源
  199–302 行，全部 value-opt/flag 表：`-o/--out/--format/--name/--fields/
  --target/--filter/--emit-sab/--gas/--link/--jobs/--cache-dir/--out-dir/
  --crate/--emit` 及 `--jobs=/--cache-dir=/--crate=/--link=/--emit=` 形式；
  `--dce/--rattle-float/--c-float` 双形式；shrink/constpool 变体；`--` 后全
  positional）+ `file_arg` 语义 + run() 分发分类（全局 `--json/--timing`
  任意位置剥离、`sla build` 别名剥前缀、已知命令表、version/help/unknown/
  无命令退出码 0/0/2/2）。真实 argv 入口 `std::env::args()`。
  语义保真点：opts/flags 前插逆序（`opt_value` 取最后一次出现）、positional
  保序、未知 token 与缺值 value-opt 落 positional（如尾随 `-o`）。
  8 例实跑全对：build-asm 全表、check --json+重复 --format 取后者、
  sla build 别名、尾随 -o、unknown rc2、version、无参 rc2、run --gas。
- `probe/harness_probe.rt`（130,064B，0.073s rc0，实跑 rc0）：
  test 三文件共同 harness 形状 `report/check/check_eq/check_int`，
  OCaml `passed/failed` ref → `let mut` 计数器 `&mut` 穿线（探针无全局）。
- 未转：main 全部 `do_*` 命令体、usage 全文、version_string
  （Compiler_version）、strip_fn_size_flag、strip_density_reexec、trap 打印、
  cache/batch/jobs 等（main 3703 行只转了 ~110 行核心 + 分发分类）。

## 错误普查（原样文件喂 rattle build）

四文件全 rc1，首错均 1:1 `(*` OCaml 注释 `expected an item`。rattle 解析
恢复后只报稀疏错误，**错误数不代表转换工作量**（大段 OCaml 被跳过）：

| 文件 | 行数 | parse 错误数 | 主要种类 |
|---|---:|---:|---|
| main.rt | 3703 | 16 | expected a name×5, a string×5, an item×2 |
| test_sci.rt | 39793 | 39 | a string×14, a name×6, `[`×5, `:`×5 |
| test_sla.rt | 8188 | 22 | a name×8, a string×4, `:`×3 |
| test_wasm.rt | 11385 | 18 | a name×4, `:`×4, `[`×4 |
| 合计 | 63069 | 95 | |

真实阻塞是语义层：外部模块引用 distinct 数 main 47 / test_sci 56 /
test_sla 23 / test_wasm 27（Compile/Emit_asm/Trap/Interp/Sla_*/Emit_wasm
等其它线程的库未转，test 无法独立编译）；文本计数含内嵌 SA/SLA/JS 字符串
（如 test_sci Unix.×1286、Filename.×801 多为内嵌文本，不可当宿主调用数）。

## 断言形状统计（census.py → census.json，文本口径）

具名调用点 = 行首 `check*/expect*/report "名字"` 下限计数（多行/非字面名漏计）；
occurrences 含定义与内部调用。

- test_sci（具名 768）：report occ552/具名338，expect_run 207/183，
  check 134/88，expect_trap 83/82，expect_ok 45/44，check_int 24/23，
  check_eq 9/8；assert 关键字×54（多内嵌）；try×533，Buffer.×324，
  Printf.×482，top-let×279，ref 创建×24/:=×30/incr×22。
- test_sla（具名 1232）：expect_sla_error 436/435，expect_run 432/431，
  expect_run_stdout 289/288，check 45/39，expect_tests_pass 24/23，
  expect_compile_import 9/8，expect_test_panic 5/4，expect_panic 4/3；
  形状最规整（名字+src+期望），try×19，top-let×64。
- test_wasm（具名 437）：check_glue 280/279，check_run 108/107，
  check_trap 16/15，check_shrink 9/8，check_imports 8/7，check_err 5/4，
  check_link_fail 4/3；try×222（每 check 内 try emit），top-let×15，
  依赖 Node 子进程（run_node*）与 Emit_wasm。
- main：Printf.×165，Unix.×128，List.×142，String.×192，match×199，
  try×61，ref×44/:=×119/incr×24，Hashtbl.×41（与源 NOTES 库存一致量级）。

## 剩余

1. main 其余 ~3590 行：do_* 命令体全依赖 Compile/Emit_*/Interp/Sla_cli 等
   库线程先转；CLI 壳本身已证可转。
2. test 三文件 59,366 行：harness 形状已证；主体是 expect_*/check_* 调用点
   （具名下限 2437 处）+ 内嵌 SA/SLA/JS 语料字符串，须等被测库
   （Compile/Sla_frontend/Emit_wasm）转完后逐文件转；test_sla 形状最规整
   适合先行，test_sci 最大且 Buffer/Unix 宿主面最宽。
3. 全局计数器/模式 ref（json_mode/timing_mode/passed/failed）在 sart 需
   定版：探针用穿线/局部变量绕开，未证全局 `let mut` 形态。
