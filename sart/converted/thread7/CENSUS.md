# sart 编译修复 线程7/8 C/WASM/JS（2026-12-31）

帮助对象：自己后端（ruili SA→C / 小火车 SA→WASM / sunny SA→JS 的底层）。
源（只读未改）：`sart-wt/sart/thread7/{emit_c,emit_wasm,emit_js}.rt`，即 OCaml
`lib/{emit_c,emit_wasm,emit_js}.ml` 逐字转录 + 头注。未碰 bob/sci。

## 结论：最小子集编译+运行通过；大文件仍是 OCaml，不是 rattle

| 文件 | 行 | 字节 | 顶层 let/type | 原文件 rattle 直编 | 首错 |
|---|---:|---:|---:|---|---|
| emit_js.rt | 23 | 1,750 | 1/0 | rc=1，**1 error** | 22:11 `exception Emit_error of string` |
| emit_c.rt | 71,098 | 2,856,737 | 221/20 | rc=1，**163 errors**（显示上限100） | 28:1 `(* SA -> C backend...` OCaml 注释 |
| emit_wasm.rt | 29,199 | 1,092,558 | 62/3 | rc=1，**233 errors**（显示上限100） | 32:1 `(* SA -> WebAssembly...` OCaml 注释 |

错误分类（显示的100条内）：emit_c = expected a string 32 / `;` 25 / `:` 19 /
a name 15 / a type 4 / an item 3 / `[` 2；emit_wasm = `:` 30 / an item 23 /
a name 16 / `;` 13 / a string 10 / `[` 4 / 其余4。性质：**全是 parse 级**
（OCaml 注释/语法被当 rattle 代码），还没到类型/语义层；163/233 是
parser 恢复后的计数，不代表“修163处可编”——整文件需逐函数翻译。
日志：`logs/orig_{emit_js,emit_c,emit_wasm}.log`（`build.py` 可复跑）。

## 最小子集探针：probe.rt 编译通过、运行 rc=42（40项检查全过）

构建：rattle `pkg/rattle build --unproved`，std 复用 pilot 预编译 `.rti`
（`rt-refactor-pilot-20261231/pre/{core,os,access,global,heap,alloc,std}.rti`
+ `.rtc/.rts/.rtg`，crate 依赖图与 `bench.py rt_cmd(reuse)` 一致），
app 依赖 core,std。编译 0.035s，产物 `bin/probe` 116,328B，运行 rc=42。
复跑：`python3 build.py`（同时复跑三原文件普查）。

抽取范围（手工翻译，语义保持，偏差已注）：
- **emit_js 全文件**：2行 deferred 桩 → `emit_js() -> String` 返回原
  `Emit_error` 消息（79B 逐字）；偏差：OCaml raise → 错误字符串返回，
  rattle 侧无 exception 类型抽取。
- **emit_c 小工具**（源131–323行）：`dedup_types`（含 fold_left 逆序语义）、
  `sanitize/c_keywords/reg_name/status_name/fn_name/const_name`、
  `c_type/is_signed/atomic_order/load_order/store_order/cas_fail_order`、
  `escape_c_string`（含 `\ooo` 八进制）、`builtin_externs` 成员检查。
  未抽：stream130/145 全局 ref 状态（182–258行）。
- **emit_wasm 小工具**（源217–336行，完整）：`uleb/sleb64/section/name`
  （Buffer→`Vec<u8>`）、`wty_byte/wty_of_prim/is_compare/binop_byte`
  （全表，含 ugt）、`load_op/store_op`。
- 偏差统一：OCaml variant（prim/order/wty/op）→ i64 码表（probe 头注）；
  穷尽 match 的不可达分支 → `""`/`-1` 哨兵而非 raise/err。

## 大文件剩余工作量普查（census.py → census.json，grep 级含注释/字符串）

| 构造 | emit_c | emit_wasm | 翻译含义 |
|---|---:|---:|---|
| ref / `:=` / incr-decr | 291/258/221 | 89/109/48 | → `let mut` + 显式赋值，约770/246处 |
| Hashtbl. / Buffer. | 229/176 | 268/371 | → HashMap/Vec<u8> 或 String，API 全改 |
| List. / String. / Array. | 783/248/57 | 335/136/231 | → Vec/迭代器逐处改 |
| Printf. | 1407 | 14 | emit_c 发码主力 → format/push_str 逐处 |
| match/function/fun | 349/127/438 | 280/119/232 | variant 需先定义 Syntax/Sa_types 类型 |
| raise/try | 18/23 | 162/141 | → Result/哨兵，wasm 控制流重构 |
| Some/None | 2143 | 586 | Option 语义可保留，语法改 |
| labelled `~arg` | 482 | 12 | rattle 无标签参数，签名全改 |
| `^` 拼接 | 286 | 470 | → push_str |
| Sys./Unix./Filename. | 34/36/22 | 12/0/0 | 文件 IO（stream130/131 dir 驱动）需 std 对应物 |
| Int64./Char. | 22/19 | 115/26 | → i64/u8 cast |

注：计数被内嵌 C/JS 运行时字符串污染（如 wasm 的 Number/Object/Math/JSON
是 JS glue 字符串、emit_c 的 `for` 960 含生成 C 代码），量级可信、非精确。

结构性阻塞（比语法计数更硬）：
1. **依赖类型未到**：emit_c `open Sa_types; open Syntax`、emit_wasm
   `open Syntax`（Sa_types. 192处、Cap_contract. 12、Dce. 6）。`module_/
   func_sig/const_decl/instruction/op_kind/prim_type` 等类型与构造子
   不翻译到 rattle，这两个文件一行主体都编不了——须等线程1/2（Syntax/
   Sa_types）先落地，或在本线程先抽最小类型子集。
2. **巨型单函数**：emit_c `emit_c_full_blocks_pieces` 单顶层跨 **54,558行**
   （8922起，占全文件77%）；emit_wasm `emit_glue_files_prepared` 跨
   **20,328行**（8290起，占70%），另 `thread_runtime_src` 3,268行、
   `emit_func_gen` 1,780行。不是“逐小函数翻译”，是两个巨函数内部
   分段拆解 + 内嵌 C/JS 运行时字符串搬运。
3. 入口面：emit_c `emit_c/emit_c_opt/emit_c_files_opt/
   emit_c_stream130_dir/emit_c_stream131_dir`（68585–71098行，含文件
   IO 与 constpool/shrink）；emit_wasm `emit_wasm(_stage/_try_table)/
   emit_glue*/emit_authfs_chunk`（28618–29199行）。

## 编译到哪 / 剩余

- 已编：emit_js 桩全量 + emit_c/wasm 头部小工具（约源 190+120 行等价物），
  探针 40 项断言全过。这证明 rattle+`.rti` 复用路线对纯小工具成立，
  编译 35ms 量级。
- 未编：emit_c 约 70,900 行、emit_wasm 约 29,080 行主体（99%+），
  parse 错误 163/233 只是表层；真实剩余 = Syntax/Sa_types 类型层 +
  两巨函数拆解 + ref/Hashtbl/Buffer/Printf/labelled-arg 全量改写 +
  IO 面。下一步建议：等类型线程落地后，先抽 `emit_wasm` 的
  peephole_body（511行，纯字节）与 emit_c 的 extern 名单表
  （core_externs 1,283行纯数据）作第二梯队探针，再碰巨函数。
