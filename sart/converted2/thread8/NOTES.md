# sart 第二轮 线程8/8 — CLI do_* ASM 链接库

源只读：`sart-wt/bin/main.ml`（3692 行，远端 cd20751 口径）+ 第一轮
converted。产出只在本目录，未 push，bob/sci 未编译未运行，样本全自写。
rattle + std `.rti` 复用（`rt-refactor-pilot-20261231/pre/*.rti`，
`--unproved`），默认不可变、`let mut` 66 处（计数器/累加器/穿线）。

## 产物

- `src/cli_body.rtfrag`：本轮转的 CLI 本体 1025 行。
- `build.py`：拼装真已转库模块（第一轮 thread5 parts 原样：
  sa_types/util/trap/layout，共 942 行）+ usage 原文抽取（74 行）+
  cli_body → `probe/cli_asm.rt`（1967 行），rattle 编译。
- `probe/cli_asm`：347,160B，编译约 0.12–0.22s rc0（亲测多轮）。
- `test_probe.py`：54 例实跑全过（自写 a.sa/b.sa）。

## 转完（源行号）

- 38, 40–114 version_string/usage 全文（Compiler_version 常量转录）。
- 116–187 json/timing 全局（OCaml ref → `Mutex<bool>`，lock 直返
  guard 无 unwrap）、print_trap（接真 trap 模块 trap_json/name）、
  write/read/read_artifact_opt/load_and_verify。
- 188–357 split_options 核心（第一轮）+ sort_largest_first（真文件
  大小、降序名升序）/default_jobs（/proc/cpuinfo 上限 4）/
  batch_jobs/file_arg。
- 358–428 do_check（dump-ir/timing/emit-sab/json 与文本两种输出）、
  do_dump_cap（format 校验+退出码）、do_run（gas 解析）。
- 429–659 emit_obj/out_extension/structured 开关与 stats、
  do_build_asm_one 全决策树：out 路径、link、object/runtime 互斥、
  crate 校验（valid_crate_namespace 真转录）、dce（mode_of_string
  真转录）、structured/text/emit-obj 三路、reject fallback、timing 行。
- 1022–1142 rattle-float/c-float mode 解析（非法值 exit2）、冲突/
  static-only 校验、单文件限定。
- 1143–1578 do_build_asm 分发子集：互斥/单文件/batch 串行、
  sort/jobs/mkdir、failures 与 emit-obj fallback 聚合统计行。
- 3398–3458 do_sab_disasm/do_layout（接真 layout parse/render，
  错误走 print_trap rc1）/do_explain（接真 trap all/code/of_name）。
- 3526–3692 run 分发（--json/--timing 任意位置剥离、sla build 别名、
  version/help/unknown 退出码）、strip_fn_size_flag（阈值校验全）、
  strip_density_reexec（见偏差）、main。

合计源约 1444 行进入本轮（其中 batch 段为子集，见下）；第一轮只转
约 110 行参数核心，本轮 do_* ASM 链主体接通。

## Stub 标注（22 处 STUB 标记，响亮不冒认）

- Compile.load_path/verify：flattener/referee 未转（线程1/2），
  占位按非空行/@fn 行计数，**不是 parse 结果**。
- Emit_asm.emit_asm：线程3 未转，占位一行标记 asm（带 link/mode/
  crate/dce/insts）；Obj_encode：线程4 未转，Ok 为最小 ELF64 头，
  `SA_STUB_OBJ_REJECT=1` 强制 reject 走 fallback；Obj_parse stats 占位。
- Cap_contract dump、Interp.run_module、Sab.encode、
  Rattle_float/C_float build：占位且 stderr/输出明示 stub。
- cache_key（源 660–1021，362 行依赖清单+digest）：未转，恒 miss
  （输出不变、hits 恒 0）；fork 并行池未转，batch 串行执行。
- assemble_fallback / strip_density_reexec：rattle std 子集无
  `process::Command`、无 `env::set_var`（本轮探针亲测两者 absent；
  eprintln/Instant/create_dir/metadata/current_exe/process::exit 可用）。
  fallback 写 `<out>.fallback.s` 并 rc1，不伪造 .o；--strip 响亮警告
  后继续（密度 env 束未生效）；--timing 不设 SA_PROFILE。
- do_run 非法 --gas：源 int_of_string 未捕获崩溃，本轮 error exit2。
- main 异常映射（Trap_exn/Panic/Emit_error 等）：stub 改返回码，
  未模拟异常通道。

## 剩余（main 3692 行中）

- 660–1021 cache fingerprint/key：362 行，等 flattener 依赖闭包。
- 1579–3397 emit-runtime/build-sla/build/build-js/wasm/c/ll/sla：
  1819 行，非 ASM 链或等 SLA/其他后端线程，分发处响亮 stub rc1。
- 3459–3525 do_test：67 行，等 interp/syntax 真模块。
- test 三文件 59,366 行未动（第一轮口径）。

## 亲测

`build.py` 编译 rc0；`test_probe.py` 54/54：version/help/noarg/
unknown、check 四形态+缺文件、dump-cap 三形态、run、build-asm
单文件/默认扩展/dynamic/坏 link/crate 三校验/互斥/dce 两形态、
emit-obj ELF 头/runtime 与 dynamic 拒绝/reject fallback rc1、
float 互斥/坏值/冲突/stub build/batch 限定、batch out-dir/-o 拒绝/
坏 jobs/cache timing/emit-obj、layout 文本/json/坏字段、explain、
sab-disasm、fn-size 三形态、--strip 警告、deferred 三命令。
错误数：编译 0 错误（首轮 Mutex unwrap 8 错已修，lock 直返 guard）。
