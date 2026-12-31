# sart 编译修复 线程3/8 emit_asm（2026-12-31）

帮助对象：我自己后端。结论：**最小子集编译+运行通过（exit 42）；全文件 146,818 行仍是 OCaml 逐字转录，rattle 首错在第 18 行，剩余 146,612 行未译（99.86%）。**

## 源与口径
- 源 `~/workspace/bear-ocaml/sart-wt/sart/thread3/emit_asm.rt`：146,818 行 / 3,439,679B，未改动。文件头自述 mechanical verbatim copy of `lib/emit_asm.ml`，not compiled。
- rattle `rattle-compare-20261227/pkg/rattle`，`--unproved`；`.rti` 复用 `rt-refactor-pilot-20261231/pre/*.rti`（core/os/access/global/heap/alloc/std，依赖序同该目录 `bench.py` 的 DEPS/LIB），语法参照其 `src_rt/*.rt`。构建脚本 `build.py`（本目录）。
- 未碰 bob / sci，未改 sart-wt。

## 最小可编译子集（抽取范围）
`src_rt/emit_asm_subset.rt`（308 行，含头注抽取清单），手译 18 组小函数，覆盖源约 206 行（0.14%）：
sanitize(93-119)、heap_bytes 核心(120-131)、valid_crate_namespace(168-186)、escape_ascii(231-249)、const_sym 无别名支(375-378)、fresh_id(400-402)、emit/emit2/3/4(404-428)、add_int(430-450)、status_slot_name(504)、local_label(833)、mov_reg_prefix/suffix(651-669)、reg32_of(705-712)、emit_mov_imm(713-724)、emit_lea(726-732)、invert_cc(815-819)、mask_imm_of_bits(828-829)、width_suffix/reg_low(843-857)、mem_ref(871-876)。

翻译口径（默认不可变 + 显式 `let mut`）：
- OCaml `ref clean`/`Buffer`/`ctx.tmp_counter` → `let mut clean/out/counter`；emit 助手改 `&mut String` 入参，调用方 `let mut buf`。
- 丢弃/适配并在头注明：Hashtbl const_alias（只留 None 支）、`Sys.getenv` 环境旗（SA_IMM32_MOV/SA_HEAP_MB 的 env 读取）、Emit_error 异常（heap 越界返 -1）、`prim_type` ADT→bits:i64 码、`option`→空串、fnctx/out_sink 上下文→显式参数。语义按源逐条对（sanitize 字符集、escape 的 `\"`/`\\`/`\%03o`、mov 前后缀表、reg32 表、invert_cc 表、mem_ref 格式）。
- 自写 main 探针 33 项检查（失败返 1..33 分项码）：sanitize/namespace/escape/heap/mask/cc/reg 名/宽度/标签/mem_ref/计数器，及 emit 助手拼出的 7 行 asm 片段逐字比对。

结果（`subset_build.log`）：编译 rc=0，约 0.05s（带 std .rti 复用，单次含负载噪声），二进制 `bin/emit_asm_subset` 116,520B，运行 exit **42**（33 项全过）。中途一错已修：无借用入参的 `-> &str` 需写 lifetime，width_suffix 改返 String。

## 全文件错误普查（首错）
对原文件直跑 rattle build（nostd 口径，`full_census.log`）：rc=1，**首错 18:1 `error: expected an item`**——OCaml 块注释 `(* x86-64 GNU assembler emitter...` 不是 rattle 语法（前 17 行 `//` 头注可过）。
- rattle 报错封顶显示 100 条、尾注 `found 108 errors`，位置散布 18 → 129,486 行（错误恢复后继续扫，非真实错误总数；真实量是整文件语法体系不同）。
- 错误类：expected `;` 31、expected a name 24、expected another token 11、expected an item 8、expected a string 7、expected `[` 7、expected `:` 6、expected a type 3 等。
- OCaml 构造普查（grep 计数）：顶层 let 129 + let rec 1、type 7、exception 3、open 2；`(*` 注释 608、`match` 457、`Hashtbl.` 458、`Printf.sprintf` 430、`:=` 157、`ref` 137、字段赋值 `<-` 110、`Sys.getenv` 49、`Buffer.` 38。
- 结构量级：顶层定义 141 个；最大 `emit_builtins`（9658 行起）跨度约 135,853 行（运行时 asm 文本主体），其次 emit_function 约 2,724 行、emit_dtls_server_asm 约 2,673 行、emit_asm_to 约 1,251 行。真翻译的大头是 emit_builtins 的字符串模板与 fnctx/Hashtbl 状态机，不是小工具函数。

## 编译到哪 / 剩余
- 已编译：子集 308 行 rt（源 206 行等价物）+ 探针，rc=0 / exit 42。
- 未编译：源 146,612 行（99.86%），含全部 emit_op/emit_function/emit_builtins/emit_asm_to、Syntax/Sa_types ADT 依赖、pins/regalloc、异常与 env 旗。下一步若扩：先定 fnctx/Hashtbl 在 rattle 的等价物（ownership 下的表结构）与 Syntax/Sa_types ADT 移植，再逐函数译；emit_builtins 的 asm 模板串可机械搬运但需先有 emit 上下文。
