# MoonBit 编译器学习报告（sa-wasm 对照）2026-12-26

仓库 moonbitlang/moonbit-compiler @ d4ada10，浅克隆只读。许可证 MoonBit Public Source License v1（LICENSE.TXT，GPL 式非宽松）：学思路，不搬代码。
标注：[亲读]=亲读源码确认；[文档]=README/文档说法未核实。

## 关键前提
- 公开仓只有 Wasm 后端：basic_config.ml target 只有 Wasm_gc，parse_target_exn 只认 "wasm-gc" [亲读]；README 明说开源的是 Wasm backend，C/JS/linear 后端不在此仓 [文档+亲读一致]。问「如何出 C」在此仓无答案，只能从共享 IR 推断分叉点。
- 实现语言 OCaml 4.14.2，src 263 个 .ml 平铺单目录 [亲读]。

## 七处
1. 管线分层/共享 lowering 分叉 [亲读 driver_util.ml/moon0_main.ml]：parse→tast→Core（pass 链：stackalloc/unbox_loop/propagate_constr/lambda_lift/DCE/contify）→core_format 按包序列化→Core_link 链接→monofy（单态化）→Mcore→pass_layout→Clam（clam_of_core）→wasm_of_clam_gc→Dwarfsm_ast（wasm AST）→shrink_wasmir→dwarfsm_encode 二进制（names/source-map 可选）。后端分叉在 Clam 之后：target 类型只有一个 Wasm_gc 变体，C/JS 若存在应同挂 Clam/Mcore 之后。
2. 值表示 [亲读 ltype_gc.ml]：WasmGC。标量 i32（带 kind 区分 int/char/bool/byte/tag）、i64、f32、f64；堆值 Ref{tid}/Ref_nullable/Ref_lazy_init/Ref_extern/Ref_string/Ref_bytes/Ref_func/Ref_any。字符串走 JS builtin string（runtime_gc_js_string_api.ml，$moonbit.js_string.* imports）或 $moonbit.string GC 类型二选一（use_js_builtin_string 开关）。闭包=struct 存 code ptr，call_ref 调用 [亲读 wasm_of_clam_gc.ml]。仍保留一块线性 memory（可 import/export/shared，limits 可配）给 bytes/FFI 用。
3. 结构化控制流/异常 [亲读]：Core 有 join/loop/break/continue/switch，contify 把 join 转结构化；异常 Lcatch→try_table+catch tag，test_mode 下 import exception.tag/throw。错误处理另有 handle_error（Joinapply/Return_err/To_result）走 Result 风格不走异常。
4. FFI/imports [亲读 wasm_of_clam_gc.ml Lstub_call]：extern 三种 stub：Import{module_name,func_name}→add_import 收集后统一 compile_imports；Internal；Inline_code_sexp 只接受 language="wasm"，其他语言响亮 failwith。无 capability 标注概念——与我们 capability 契约（extern 需带 capability 声明、导入表带标注）不同，我们更严。
5. 体积 DCE 三层 [亲读]：Core 层 core_dce.ml（纯度分析 is_pure+死代码消除，包级）；monofy 只实例化用到的泛型（exported_functions 驱动）；wasm 层 shrink_wasmir.ml（模块字段可达性裁剪）+ dwarfsm_elim_equivdefn（等价定义去重，dedup_wasm 开关）。另 pass_unused_let、pass_inline_single_use_join。
6. 增量/缓存 [亲读]：此仓内无增量缓存键实现（grep 无 cache 逻辑）；增量在 moon 构建工具（Rust，另一仓）[文档]。包级 core_format 序列化是增量单位。
7. C 后端共用 IR [推断]：不在仓内；从 target 分叉点推断共用 Core/Mcore/Clam，Clam 之后各后端独立。未核实。

## 对照 sa-wasm 现状（sunny-wasm f2c6c749 Cluster①，基线 bear-clear-integrate-20261226=664bfe99）
| 面 | MoonBit | 我们 |
|---|---|---|
| 目标 | WasmGC+JS string | 线性内存（Node 跑对） |
| IR | Core→Mcore→Clam 三层 | SA 直接 emit_wasm（stub 起步） |
| DCE | 三层（Core/monofy/wasm shrink） | bear DCE 分支未带入 |
| 异常 | try_table+tag / Result 双轨 | 未定 |
| FFI | import 收集统一发射，无 capability | capability 标注契约（更严，保留） |
| 缓存 | 包级 core 序列化，工具层增量 | 缓存键含开关+版本号（BEAR 纪律） |

## 三档借鉴（收益/成本排序）
可直接借鉴：
- import 收集后统一发射（Global_ctx2 模式）→ Cluster③ extern import 簇，低成本。
- wasm 层 shrink 可达性裁剪 + 等价定义去重 → 体积，模块级后处理与 emit 解耦。
- 不支持形状响亮 failwith（extern 非 wasm 语言）→ 与我们红探针纪律一致，已在做。
- 每 pass 可 dump sexp + invariant check（core_callback）→ 调试/门禁。
思路可借但要适配：
- 三层 DCE 分工（IR 层纯度 DCE / 单态化按需实例化 / 模块层 shrink）：我们 SA 已是单态低层 IR，取第 1、3 层，monofy 不适用。
- join/contify 结构化控制流：SA CFG 任意跳转，需 relooper 类适配，成本高，Cluster 后期。
- try_table 异常：取决于 SA 异常语义与运行时支持（Node 支持），先定语义再选。
- 包级 IR 序列化做增量单位：我们缓存键纪律已覆盖，形式可借。
不适用：
- WasmGC 值表示/JS builtin string：SA 是显式内存/指针语义，宿主不只浏览器；线性内存路线不变。
- monofy 单态化：SA 输入已单态。
- 搬代码：许可证非宽松，禁止。
